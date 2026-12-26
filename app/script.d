module app.script;

import core.stdc.math : acosf, fabsf, floor, tanhf;
import core.stdc.stdio : FILE, fclose, fopen, fprintf, snprintf, stderr;
import app.probes : UnloadedCount, isLoadedAround, probeFrameDrift, unloadedWithin;
import app.scripts.claims : Ledger;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : RADIANS_PER_DEGREE, clamped, smoothStep;
import base.units : Angle, AngularSpeed, Length, Speed, Time;
import base.vector3 : dot, magnitude, rejectAlong;
import client.arguments : ExitStatus, StructureName, choiceNamed, exitStatus;
import client.streaming : Pacing;
import client.growing : growthProblem;
import client.world : forwardRay;
import common.graph : Graph;
import common.material : MaterialSet, has, including, without;
import common.node : ChunkSlot;
import common.raycast.graph : rayCast;
import plugins.game.around : BlockSpot, spotAt;
import client.structures : StructureProblem;
import common.character.controller : Footing, MovementMode;
import common.perception : presetNamed;
import common.position : Position;
import common.worldgen.generation : PlaneWorld, Worldgen, WorldgenKind;
import contract.flags : Flags;
import contract.material : Material;
import plugins.crafting.crafting : Insight, Station, Upgrade;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.crafting.items : Item, itemNamed, itemOf;
import plugins.game.bindings : Bound, boundNamed, extraOf, isExtra;
import plugins.game.game : ChunkSupply, Game, RouteWaypoint;
import plugins.game.hud : LINE_CAPACITY, hasSemicolon;
import plugins.game.input : letGo;
import plugins.game.keys : FrameInput, KEY_COUNT, Key;
import plugins.game.notes : describe;
import plugins.game.restart : restartGame;
import plugins.game.senses : perceive;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.pharmacology.bench : crossChosen, spliceChosen;
import plugins.pharmacology.eating : EAT_TIME;
import plugins.pharmacology.organism : Dose;
import plugins.pharmacology.player : EAT;
import plugins.pharmacology.state : organism, pharmacy;
import plugins.pharmacology.synthesis : Synthesis;

enum Time DEFAULT_TIMESTEP = Time(0.016f);
enum Time ONE_SECOND = Time(1.0f);
enum size_t FAILURE_CAPACITY = 1024;
enum uint STOCKED_COUNT = 999;

immutable string[9] STOCKED_HOTBAR = [
    "base:wood-planks",
    "base:oak-wood",
    "base:oak-leaves",
    "base:fired-brick",
    "base:lime-brick",
    "base:sandstone",
    "pharmacology:bench",
    "pharmacology:collector",
    "game:beacon",
];

const(char)[] takeWord(ref const(char)[] rest) {
    size_t length = 0;
    while (length < rest.length && rest[length] != ' ') {
        length += 1;
    }
    const(char)[] word = rest[0 .. length];
    if (length < rest.length) {
        length += 1;
    }
    rest = rest[length .. $];
    return word;
}

Material materialNamed(ref const Game game, const(char)[] name) {
    return game.named(name).block;
}

void reportMissing(const(char)[] name) {
    fprintf(stderr, "nothing is named '%.*s'\n", cast(int) name.length, name.ptr);
}

Item named(ref const Game game, const(char)[] name) {
    Maybe!Item found = game.crafting.items.itemNamed(name);
    if (!found.exists) {
        reportMissing(name);
    }
    assert(found.exists);
    return found.value;
}

uint indexNamed(T)(const(T)[] rows, const(char)[] name) {
    uint index = 0;
    while (index < rows.length && rows[index].name != name) {
        index += 1;
    }
    if (index == rows.length) {
        reportMissing(name);
    }
    assert(index < rows.length);
    return index;
}

uint recipeNamed(ref const Game game, const(char)[] name) {
    return indexNamed(game.crafting.recipes.slice(), name);
}

Synthesis synthesisNamed(ref const Game game, const(char)[] name) {
    return Synthesis(cast(ubyte) indexNamed(game.pharmacy.syntheses.rules.slice(), name));
}

float extractOf(ref const Game game, const(char)[] synthesis) {
    return game.pharmacy.syntheses.rules.ptr[game.synthesisNamed(synthesis).id].extract;
}

Upgrade upgradeNamed(ref const Game game, const(char)[] name) {
    return Upgrade(cast(ubyte) indexNamed(game.crafting.upgrades.slice(), name));
}

Insight insightNamed(ref const Game game, const(char)[] name) {
    return Insight(cast(ubyte) indexNamed(game.crafting.insights.slice(), name));
}

Station stationNamed(ref const Game game, const(char)[] name) {
    return Station(cast(ubyte) indexNamed(game.crafting.stations.slice(), name));
}

Inventory stockedInventory(ref const Game game) {
    Inventory inventory;
    foreach (slot, material; STOCKED_HOTBAR) {
        inventory.slots[slot] = Stack(game.named(material), STOCKED_COUNT);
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
    uint dosed;

    static Script make(Game* played, FILE* report, Ledger* ledger) {
        played.inventory = stockedInventory(*played);
        return Script(played, report, ledger);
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
        worldgen(Worldgen.makeDefault(game.loaded.palette));
    }

    void plane(Angle tilt) {
        worldgen(Worldgen.fromPlane(PlaneWorld(tilt.value)));
    }

    void structure(const(char)[] text) {
        const(char)[] rest = text;
        const(char)[] name = takeWord(rest);
        StructureName found = StructureName.fromText(name, *game.plugins);
        if (found.problem !is null) {
            fail("%s '%.*s'", found.problem, cast(int) name.length, name.ptr);
        } else {
            foreach (index, ref parameter; game.plugins.parametersOf(name)) {
                const(char)[] pick = takeWord(rest);
                Maybe!ubyte chosen = choiceNamed(parameter.choices, pick);
                check(chosen.exists, "'%.*s' has no choice '%.*s'", cast(int) text.length, text.ptr, cast(int) pick.length, pick.ptr);
                if (chosen.exists) {
                    found.world.choices.picked[index] = chosen.value;
                }
            }
            check(rest.length == 0, "'%.*s' has words left over", cast(int) text.length, text.ptr);
            if (!isFailed) {
                worldgen(Worldgen.fromStructure(found.world));
            }
        }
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

    void perceive(const(char)[] name) {
        MaybeIndex!uint chosen = game.loaded.lenses.presetNamed(name);
        if (!chosen.exists) {
            fail("no mod defines the perception preset '%.*s'", cast(int) name.length, name.ptr);
        } else {
            game.perceive(chosen.value);
        }
    }

    void dose() {
        const(Dose)[] doses = game.pharmacy.starter.doses.slice();
        organism(game).dose(doses[dosed % doses.length]);
        dosed += 1;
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

    void pressed(const(char)[] name) {
        Maybe!Bound bound = game.linkage.extras.boundNamed(name);
        if (!bound.exists || !isExtra(bound.value)) {
            fail("no plugin registers the action '%.*s'", cast(int) name.length, name.ptr);
        } else {
            game.linkage.extras.extraOf(bound.value).press(game);
        }
    }

    void released(const(char)[] name) {
        Maybe!Bound bound = game.linkage.extras.boundNamed(name);
        if (!bound.exists || !isExtra(bound.value)) {
            fail("no plugin registers the action '%.*s'", cast(int) name.length, name.ptr);
        } else {
            letGo(game, game.linkage.extras.extraOf(bound.value));
        }
    }

    bool eat() {
        uint slot = game.inventory.selected;
        uint before = game.inventory.slots[slot].count;
        pressed(EAT.name);
        wait(EAT_TIME.value + timestep.value);
        released(EAT.name);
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

const(T)* named(T)(const(T)[] items, const(char)[] name) {
    size_t index = 0;
    while (index < items.length && items[index].name != name) {
        index += 1;
    }
    if (index < items.length) {
        return &items[index];
    } else {
        return null;
    }
}

