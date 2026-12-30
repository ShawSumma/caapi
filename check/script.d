module check.script;

import core.stdc.math : acosf, fabsf, floor, tanhf;
import core.stdc.stdio : FILE, fprintf, snprintf;
import base.flags : Flags;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, clamped, smoothStep;
import base.units : Angle, AngularSpeed, Length, Speed, Time;
import base.vector3 : dot, magnitude, rejectAlong;
import caapi.content : Content;
import check.claims : Ledger;
import check.doses : StarterDose, starterDose;
import check.probes : UnloadedCount, isLoadedAround, probeFrameDrift, unloadedWithin;
import check.scenes : BackroomsStairs, StairScene, Stairs, backroomsStairWorld, stairSceneOf, stairWorld;
import client.arguments : ExitStatus, exitStatus;
import client.streaming : Pacing;
import client.growing : growthProblem;
import client.world : forwardRay;
import common.graph : Graph;
import common.material : Material, MaterialSet, has, including, without;
import common.node : ChunkSlot;
import common.raycast.graph : rayCast;
import plugins.game.around : BlockSpot, spotAt;
import client.structures : StructureProblem;
import common.character.controller : Footing, MovementMode;
import common.perception : Sense, levelOf;
import common.position : Position;
import common.worldgen.generation : Worldgen, WorldgenKind;
import common.worldgen.world : Choices, World;
import plugins.base.blocks : BaseBlocks;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, STACK_LIMIT, Stack;
import plugins.crafting.items : itemOf;
import plugins.game.bindings : Extra;
import plugins.game.blocks : GameBlocks;
import plugins.game.game : ChunkSupply, Game, RouteWaypoint;
import plugins.game.hud : LINE_CAPACITY, hasSemicolon;
import plugins.game.input : letGo;
import plugins.game.goods : GameWares;
import plugins.game.keys : FrameInput, Key;
import plugins.game.notes : describe;
import plugins.game.restart : restartGame;
import plugins.game.senses : WayOfSeeing, perceive;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.pharmacology.bench : crossChosen, spliceChosen;
import plugins.pharmacology.eating : EAT_TIME;
import plugins.pharmacology.player : EAT;
import plugins.pharmacology.state : organism;

enum Time DEFAULT_TIMESTEP = Time(0.016f);
enum Time ONE_SECOND = Time(1.0f);
enum size_t FAILURE_CAPACITY = 1024;
enum size_t STOCKED_SLOTS = 9;

Inventory stockedInventory(ref const Content content) {
    const(BaseBlocks)* base = &content.game.base;
    Material[STOCKED_SLOTS] stocked = [base.woodPlanks, base.oakLog, base.oakLeaves, base.firedBrick, base.limeBrick, base.sandstone, content.pharmacy.machines.benchBlock, content.pharmacy.machines.collectorBlock, content.game.blocks.beacon];
    Inventory inventory;
    foreach (slot, material; stocked) {
        inventory.slots[slot] = Stack(itemOf(material), STACK_LIMIT);
    }
    return inventory;
}

alias ScriptBody = void function(ref Script script);

enum HookState : ubyte {
    idle,
    running,
}

struct NamedScript {
    string name;
    ScriptBody run;
}

struct StepHook {
    void function(ref Script script, void* context) call;
    void* context;
}

Angle degrees(double value) {
    return Angle(cast(float)(value * RADIANS_PER_DEGREE));
}

struct Script {
    const(Content)* content;
    Game* played;
    FILE* report;
    Ledger* ledger;
    Time timestep = DEFAULT_TIMESTEP;
    AngularSpeed yawRate;
    AngularSpeed pitchRate;
    StepHook hook;
    StepHook camera;
    uint steps;
    char[FAILURE_CAPACITY] failure = 0;
    Maybe!UiAction hovered;
    Maybe!Position aimed;
    Flags!Key held;
    HookState hookState;
    StairScene stairScene;
    BackroomsStairs backroomsScene;
    World built;

    static Script make(const(Content)* content, Game* played, FILE* report, Ledger* ledger) {
        played.inventory = stockedInventory(*content);
        return Script(content, played, report, ledger);
    }

    ref const(BaseBlocks) base() const {
        return content.game.base;
    }

    ref const(GameBlocks) blocks() const {
        return content.game.blocks;
    }

    ref const(GameWares) wares() const {
        return content.game.wares;
    }

    ref inout(Game) game() inout {
        return *played;
    }

    bool isFailed() const {
        return failure[0] != 0;
    }

    ExitStatus run(ScriptBody body) {
        body(this);
        checkNotes();
        if (isFailed) {
            fprintf(report, "script error: %s\n", failure.ptr);
        }
        return exitStatus(!isFailed);
    }

    void checkNotes() {
        char[LINE_CAPACITY] buffer;
        foreach (ref note; game.chat.slice()) {
            const(char)[] told = describe(game, note, buffer[]);
            check(!hasSemicolon(told),"a note holds a semicolon: %.*s", cast(int) told.length, told.ptr);
        }
    }

    void fail(Args...)(const(char)* format, Args args) {
        if (!isFailed) {
            snprintf(failure.ptr, failure.length, format, args);
        }
    }

    bool takeFailure() {
        if (isFailed) {
            failure[0] = 0;
            return true;
        } else {
            return false;
        }
    }

    void check(Args...)(bool condition, const(char)* format, Args args) {
        if (!condition) {
            fail(format, args);
        }
    }

    void step() {
        step(timestep);
    }

    void step(Time dt) {
        if (!(dt.value > 0)) {
            fail("the timestep must be positive");
        } else if (hookState == HookState.running) {
            fail("a step hook cannot advance time");
        } else if (!isFailed) {
            game.step(FrameInput(yawRate * dt, pitchRate * dt, held), dt);
            steps += 1;
            StructureProblem grown = growthProblem(game.world.graph);
            if (grown.isPresent) {
                fail("%s", grown.text.ptr);
            } else if (hook.call !is null) {
                hookState = HookState.running;
                hook.call(this, hook.context);
                hookState = HookState.idle;
            }
        }
    }

    void wait(double seconds) {
        wait(seconds, timestep);
    }

    void wait(double seconds, Time dt) {
        if (!(seconds >= 0)) {
            fail("cannot wait a negative time");
        } else if (!(dt.value > 0)) {
            fail("the timestep must be positive");
        } else {
            ulong count = cast(ulong) floor(seconds / dt.value + 0.5);
            ulong done = 0;
            while (done < count && !isFailed) {
                step(dt);
                done += 1;
            }
        }
    }

    void setTimestep(Time chosen) {
        if (!(chosen.value > 0)) {
            fail("the timestep must be positive");
        } else {
            timestep = chosen;
        }
    }

    Time time() const {
        return game.time;
    }

    void worldgen(Worldgen chosen) {
        if (steps > 0) {
            fail("worldgen must be chosen before the first step");
        } else {
            StructureProblem problem = restartGame(game, chosen);
            if (problem.isPresent) {
                fail("%s", problem.text.ptr);
            }
        }
    }

    void defaultWorld() {
        worldgen(Worldgen.fromWorld(&game.plugins.worlds.ptr[0]));
    }

    void plane(Angle tilt) {
        worldgen(Worldgen.fromPlane(&game.plugins.worlds.ptr[0], tilt.value));
    }

    void scene(World chosen, Choices choices = Choices.init) {
        built = chosen;
        worldgen(Worldgen.fromWorld(&built, choices));
    }

    void stairs(Stairs chosen) {
        stairScene = stairSceneOf(*content, chosen);
        scene(stairWorld(&stairScene));
    }

    void backroomsStairs(uint upper) {
        backroomsScene = BackroomsStairs(&content.places.backrooms, upper);
        scene(backroomsStairWorld(&backroomsScene));
    }

    void reveal(uint family) {
        perceiveMoving(Sense.ofFamily(family), 1);
    }

    void perceiveMoving(Sense sense, float toward) {
        const(WayOfSeeing)[] ways = game.tables.waysOfSeeing.slice();
        uint way = 0;
        while (way < ways.length && !(ways[way].seen.levelOf(sense).value * toward > 0)) {
            way += 1;
        }
        check(way < ways.length, "no way of seeing moves the sense %u", cast(uint) sense.index);
        if (!isFailed) {
            game.perceive(way);
        }
    }

    void seePlainly() {
        game.perceive(0);
    }

    void onStep(StepHook chosen) {
        hook = chosen;
    }

    void hold(Key[] keys...) {
        foreach (key; keys) {
            held.set(key);
        }
    }

    void release(Key[] keys...) {
        foreach (key; keys) {
            held.clear(key);
        }
    }

    void releaseAll() {
        held = Flags!Key.init;
    }

    void press(double seconds, Key[] keys...) {
        hold(keys);
        wait(seconds);
        release(keys);
    }

    void look(Angle yaw, Angle pitch) {
        game.turnAside(yaw, pitch);
    }

    void turnRate(AngularSpeed yaw, AngularSpeed pitch) {
        yawRate = yaw;
        pitchRate = pitch;
    }

    void turn(Angle yaw, Angle pitch, double seconds) {
        Time duration = Time(cast(float) seconds);
        AngularSpeed restingYaw = yawRate;
        AngularSpeed restingPitch = pitchRate;
        yawRate = yaw / duration;
        pitchRate = pitch / duration;
        wait(seconds);
        yawRate = restingYaw;
        pitchRate = restingPitch;
    }

    void roll() {
        hook = camera;
    }

    void glide(Key key, float distance, Angle yaw, Angle pitch, double seconds) {
        ulong count = cast(ulong) floor(seconds / timestep.value + 0.5);
        Speed resting = game.character.noclipSpeed;
        float before = 0;
        hold(key);
        foreach (index; 0 .. count) {
            if (!isFailed) {
                float after = smoothStep((index + 1.0f) / count);
                float share = after - before;
                before = after;
                game.character.noclipSpeed = Speed(fabsf(distance) * share / timestep.value);
                look(yaw * share, pitch * share);
                step();
            }
        }
        release(key);
        game.character.noclipSpeed = resting;
    }

    void ease(Angle yaw, Angle pitch, double seconds) {
        ulong count = cast(ulong) floor(seconds / timestep.value + 0.5);
        float before = 0;
        foreach (index; 0 .. count) {
            if (!isFailed) {
                float after = smoothStep((index + 1.0f) / count);
                look(yaw * (after - before), pitch * (after - before));
                before = after;
                step();
            }
        }
    }

    void resetCompass() {
        game.resetCompass();
    }

    Angle compassOff() const {
        return game.compassOff();
    }

    MovementMode mode() const {
        return game.mode;
    }

    void mode(MovementMode chosen) {
        game.mode = chosen;
    }

    void dose(StarterDose which) {
        organism(game).dose(starterDose(content.pharmacy.starter.genome, which));
    }

    bool interact() {
        return game.interact();
    }

    bool cross() {
        return crossChosen(game);
    }

    bool splice() {
        return spliceChosen(game);
    }

    void open(Screen screen) {
        game.screen = screen;
    }

    void hover(UiKind kind, uint index) {
        UiAction over = {kind: kind, index: index};
        hovered = Maybe!UiAction.of(over);
    }

    void pressed(ref const Extra action) {
        action.press(game);
    }

    void released(ref const Extra action) {
        letGo(game, action);
    }

    bool eat() {
        uint slot = game.inventory.selected;
        uint before = game.inventory.slots[slot].count;
        pressed(EAT);
        wait(EAT_TIME.value + timestep.value);
        released(EAT);
        step();
        return game.inventory.slots[slot].count < before;
    }

    uint material() const {
        return game.inventory.selected + 1;
    }

    void material(uint slot) {
        if (slot < 1 || slot > HOTBAR_SLOTS) {
            fail("material slot must be 1..%d", cast(int) HOTBAR_SLOTS);
        } else {
            game.inventory.selected = slot - 1;
        }
    }

    bool breakBlock() {
        return game.breakBlock();
    }

    bool placeBlock() {
        return game.placeBlock();
    }

    Maybe!Material targetMaterial() const {
        return game.world.targetMaterial();
    }

    bool isClearAhead(Length distance) const {
        MaterialSet seen = game.world.view.visible;
        Maybe!BlockSpot spot = spotAt(game, game.world.cameraPosition);
        if (spot.exists) {
            const(Graph)* graph = &game.world.graph;
            Material around = graph.chunks.at(ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner)).voxels.at(spot.value.cell);
            if (graph.materials.seeThrough.has(around)) {
                seen = seen.without(MaterialSet.init.including(around));
            }
        }
        return !game.world.graph.rayCast(game.world.cameraPosition, forwardRay(), tanhf(distance.value), seen).exists;
    }

    void enterStructure(Length height) {
        if (game.world.graph.worldgen.kind != WorldgenKind.structure) {
            fail("enterStructure needs the structure worldgen");
        } else {
            game.enterStructure(height);
        }
    }

    void enterRoute(size_t number = 1) {
        if (number == 0 || game.world.graph.structures.blueprint.route.length < number) {
            fail("enterRoute needs a structure with a route that has stop %zu", number);
        } else {
            game.enterRoute(number - 1);
        }
    }

    Maybe!RouteWaypoint routeWaypoint(size_t number) const {
        Maybe!RouteWaypoint waypoint;
        if (number >= 1) {
            waypoint = game.routeWaypoint(number - 1);
            if (waypoint.exists) {
                waypoint.value.yaw = -waypoint.value.yaw;
            }
        }
        return waypoint;
    }

    RouteWaypoint needWaypoint(size_t number) {
        Maybe!RouteWaypoint waypoint = routeWaypoint(number);
        if (waypoint.exists) {
            return waypoint.value;
        } else {
            fail("the route has no stop %zu", number);
            return RouteWaypoint.init;
        }
    }

    Length traveled() const {
        return game.traveled;
    }

    bool isOnGround() const {
        return game.characterState.isOnGround;
    }

    Footing footing() const {
        return game.characterState.footing;
    }

    void live() {
        game.supply = ChunkSupply.streamed;
        game.pacing = Pacing.counted;
    }

    bool isLoaded() const {
        return game.isLoadedAround();
    }

    UnloadedCount unloadedWithin(Length radius) const {
        return game.unloadedWithin(radius);
    }

    Length probeFrameDrift(Length radius) {
        return game.probeFrameDrift(radius);
    }

    Length altitude() const {
        return game.altitude;
    }

    Speed speed() const {
        return Speed(game.characterState.velocity.magnitude);
    }

    Speed horizontalSpeed() const {
        return Speed(game.characterState.velocity.rejectAlong(game.characterState.up).magnitude);
    }

    Angle floorTilt() const {
        return Angle(acosf(clamped(game.characterState.groundNormal.dot(game.characterState.up), -1.0f, 1.0f)));
    }

    Speed verticalSpeed() const {
        return Speed(game.characterState.velocity.dot(game.characterState.up));
    }

    float cameraVerticalAcceleration() const {
        return game.cameraVerticalAcceleration.value;
    }
}
