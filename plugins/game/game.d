module plugins.game.game;

import core.stdc.math : acoshf, asinhf, atan2f, atanhf, ceilf, coshf, expf, fabs, fabsf, floorf, sinhf, sqrt, tanhf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.flags : Readiness;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.units : Acceleration, Angle, AngularSpeed, Blocks, Length, Rate, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, minus, negated, plus, rejectAlong, scaled;
import client.arrivals : generateNow;
import client.camera : CAMERA_FORWARD, Camera;
import client.streaming : Pacing;
import client.world : LocalWorld, Placement;
import common.character.controller : CharacterInput, CharacterState, Footing, Jump, MovementMode, Mover, Slide, Stepped, movedBy, perpendicularTo, regionReach;
import common.character.features : CellOverlap, CellRange, Features, LocalFrame, MaterialOverlap, RequiredChunks, gridPoint, isInsideGrid, visitCells;
import common.character.sweep : Capsule, sectionCenters;
import common.content.content : fire, keptText, readApi;
import common.edits : BlockRecord, RecordTag;
import common.graph : Graph, NodeId;
import common.material : MaterialSet, families, fluids, has, including, isEmpty, isHidden, joined, materialCount, materialNames, plainSolid, within;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.worldgen.palette : oreFor;
import common.perception : Channel, Perception, Reveal, effectiveFor, leveled, presets, viewOf;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CHUNK_DIMENSION, CharacterConfig;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.generation : NodeState, Worldgen;
import common.worldgen.horospheres : ChunkPoint, Gravity, chunkPointOf, ensureGravityAt, ensureGravityKnown, gravityAt, isGravityKnown;
import common.worldgen.lineage : Lineage;
import common.worldgen.spawn : collectChunksNear, findSpawnPosition;
import common.worldgen.structure : SiteFrame, columnPoint, edgeCells, edgeLength, forwarded, moveToLevel, nodeToNode, rootSite, sitePlacement, siteToNode, spawnBefore, turnSite;
import geometry.cube : Cell;
import geometry.honeycomb : CORNER_COUNT, Corner, Face, cornerToNode, cubeToNode, nodeToCorner;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Material, Turn;
import plugins.api.binding : settingsOf;
import plugins.api.content : Happening;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : HAND, IdSet, Insight, Job, Product, Recipe, Shortfall, Station, Step, Taken, Trigger, Upgrade, canCraft, insights, jobFor, planRecipe, recipes, stationOf, stations, takeIngredients, upgrades;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, STACK_LIMIT, Section, Sorting, Stack, isAmong, isSameKind, sectionOf;
import plugins.crafting.items : Item, ItemKind, itemNamed, itemOf, placedBlock;
import plugins.game.bindings : Rules;
import plugins.game.config : ClientConfig, pitchSign;
import plugins.game.mining : breakSeconds, miningTiers, toolTiers;
import plugins.game.play : BROKE, CRAFTED, PLACED, Play;
import plugins.game.plugin : NAME;
import plugins.game.roles : beaconBlock, lensItem, spoolItem;

enum uint MOST_BODY_SECTIONS = 64;
enum float SUN_ELEVATION_COSINE = 0.82f;
enum float SUN_ELEVATION_SINE = 0.57f;
enum size_t MOST_THROWN = 8;
enum uint TRAIL_POINTS = 48;
enum Time TRAIL_EVERY_SECONDS = Time(0.05f);
enum Speed THROW_SPEED = Speed(1.4f);
enum Speed THROW_LIFT = Speed(0.5f);
enum Time THROWN_SECONDS = Time(20);
enum Length THROWN_STEP = Length(0.02f);
enum float LEAST_COMPASS_LENGTH = 1e-3f;
enum double MOST_STEP_SECONDS = 0.1;
enum size_t MOST_NOTES = 4;
enum Time NOTE_SECONDS = Time(5);
enum Time CREATIVE_BREAK = Time(0.15f);
enum Time HAND_BREAK = Time(1.5f);
enum size_t NOTE_CAPACITY = 128;
enum size_t MOST_GUESTS = 4;
enum uint FEW_CRAFTS = 3;
enum ulong RUMOR_SALT = 0x52_554D_4F52;
enum uint CORNER_SHIFT = 32;
enum uint MOST_CRAFTS_AT_ONCE = 81;

enum NoteKind : ubyte {
    revealed,
    faded,
    inventoryFull,
    crafted,
    upgraded,
    missingIngredients,
    needsTier,
    upgradeQueued,
    learned,
    told,
    written,
    marked,
    unmarked,
    marksFull,
    leading,
    needsLens,
    taping,
    echoed,
    echoesFull,
    spooled,
    echoDropped,
    worldMissing,
}

struct Note {
    Time at;
    float amount = 0;
    const(char)[] label;
    Item item;
    Material material;
    uint family;
    uint code;
    NoteKind kind;
    ubyte length;
    char[NOTE_CAPACITY] text;

    const(char)[] written() const return {
        return text[0 .. length];
    }
}

struct BodySettings {
    float noclipSpeed;
    float flySpeed;
    float walkSpeed;
    float walkResponse;
    float steering;
    float gravity;
    float upTurnRate;
    float leastTurningGravity;
    float jumpHeight;
    float stepHeight;
    float footFriction;
    float skin;
    float radius;
    float height;
    float eyeHeight;
}

CharacterConfig characterOf(BodySettings body) {
    return CharacterConfig(MaterialSet.init, Speed(body.noclipSpeed), Speed(body.flySpeed), Speed(body.walkSpeed), Rate(body.walkResponse), Acceleration(body.steering), Acceleration(body.gravity), AngularSpeed(body.upTurnRate), Ratio(body.leastTurningGravity), Length(body.jumpHeight), Blocks(body.stepHeight), Ratio(body.footFriction), Length(body.skin), Length(body.radius), Length(body.height), Length(body.eyeHeight));
}

enum Length STATION_REACH = Length(0.6f);
enum Length MARK_REACH = Length(0.2f);
enum Ratio LEAST_ZOOM = Ratio(0.08f);
enum Rate ZOOM_RATE = Rate(1.5f);
enum Length ZOOM_REACH = Length(6.0f);
enum Speed GLIDE_SPEED = Speed(2.5f);
enum Length GLIDE_DONE = Length(1e-3f);
enum float GLIDE_BLOCKED = 0.5f;
enum uint MOST_ECHOES = 9;
enum Time LEAST_HOLD = Time(8);
enum uint MOST_SOUGHT = 729;
enum Length SIGHT_REACH = Length(1.2f);
enum Time SIGHT_REFRESH = Time(0.5f);
enum uint MOST_MARKS = 27;
enum float MINING_SPEEDUP = 0.4f;

enum size_t MOST_STATIONS = 32;
enum string BARE_HANDS = "bare hands";
enum string UNKNOWN_TOOL = "a tool no recipe makes";

uint requiredTierOf(Material material) {
    return miningTiers.ptr[material.id];
}

uint highestMiningTier() {
    uint highest = 0;
    foreach (tier; toolTiers.slice()) {
        highest = higherOf(highest, tier);
    }
    return highest;
}

const(char)[] toolFor(uint tier) {
    if (tier == 0) {
        return BARE_HANDS;
    } else {
        size_t index = 0;
        while (index < toolTiers.length && toolTiers.ptr[index] != tier) {
            index += 1;
        }
        if (index < toolTiers.length) {
            return upgrades()[index].title;
        } else {
            return UNKNOWN_TOOL;
        }
    }
}

void playGive(const(Play)* play, const(char)[] item, uint count) {
    Maybe!Item found = itemNamed(item);
    if (found.exists) {
        (cast(Game*) play.host).store(Stack(found.value, count));
    }
}

void playLearn(const(Play)* play, const(char)[] insight) {
    size_t index = 0;
    while (index < insights().length && insights()[index].name != insight) {
        index += 1;
    }
    if (index < insights().length) {
        (cast(Game*) play.host).learn(Insight(cast(ubyte) index));
    }
}

void playNote(const(Play)* play, const(char)[] text) {
    Note made = {kind: NoteKind.told, label: keptText(text)};
    (cast(Game*) play.host).post(made);
}

enum CraftKind : ubyte {
    recipe,
    work,
}

struct Work {
    const(char)[] function(ref const Crafting crafting) name;
    Station function(ref const Crafting crafting) station;
    Time function(ref const Crafting crafting) time;
    void function(ref Game game, ref const Crafting crafting) finish;
    void function(ref Game game, ref const Crafting crafting) cancel;
    const(char)[] function(ref const Crafting crafting, char[] buffer) label;
}

struct Crafting {
    Taken taken;
    Time left;
    uint index;
    CraftKind kind;
    Readiness started;
    uint job;
    Step step;
    const(Work)* work;
    ulong[2] payload;
    Stack held;
    uint order;
}

Station stationOf(ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            return recipes()[crafting.index].station;
        case CraftKind.work:
            return crafting.work.station(crafting);
    }
}

bool isSameCraft(ref const Crafting a, ref const Crafting b) {
    return a.kind == b.kind && a.work is b.work && a.index == b.index && a.payload == b.payload && a.held.item == b.held.item;
}

Time timeOf(ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            return recipes()[crafting.index].time;
        case CraftKind.work:
            return crafting.work.time(crafting);
    }
}

struct Extension {
    void function(ref Game game) attach;
    void function(ref Game game) detach;
    void function(ref Game game) startOver;
    void function(ref Game game, Time dt) step;
    Perception function(ref const Game game, Perception felt) feel;
    bool function(ref Game game, ChunkId chunk, uint cell, Material broken) broke;
    void function(ref Game game, ChunkId chunk, uint cell, Stack placed) placed;
    bool function(ref Game game, Material target) use;
    void function(ref Game game, ref const GraphCastHit hit, Material target) aim;
    void function(ref Game game, ref const Stack gained) gained;
    void function(ref Game game) upgraded;
    Time function(ref const Game game) holdFor;
}

__gshared Array!Extension extensions;

uint extend(Extension extension) {
    assert(extensions.length < MOST_GUESTS);
    extensions.append(extension);
    return cast(uint) extensions.length - 1;
}

bool isCatalogued(Item item) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return false;
        case ItemKind.block:
            return !isHidden(item.block) && !fluids.has(item.block);
        case ItemKind.ware:
            return true;
    }
}

Inventory creativeInventory() {
    Inventory inventory;
    uint slot = 0;
    foreach (id; 1 .. materialCount()) {
        Item item = Item(cast(ushort) id);
        if (slot < SLOT_COUNT && isCatalogued(item)) {
            inventory.slots[slot] = Stack(item, STACK_LIMIT);
            slot += 1;
        }
    }
    return inventory;
}

enum AimKind : ubyte {
    nothing,
    block,
    usable,
    readable,
}

bool isReadIn(uint insight, Item item) {
    return insights()[insight].trigger == Trigger.read && item.isAmong(insights()[insight].noticed);
}

uint rumorsIn(Item item) {
    uint count = 0;
    foreach (index; 0 .. insights().length) {
        if (isReadIn(cast(uint) index, item)) {
            count += 1;
        }
    }
    return count;
}

Maybe!Insight rumorAt(Material held, ChunkId chunk, uint cell) {
    Item item = itemOf(held);
    uint count = rumorsIn(item);
    if (count == 0) {
        return Maybe!Insight.init;
    } else {
        ulong place = (cast(ulong) chunk.corner << CORNER_SHIFT) | cell;
        ulong left = SplitMix(chunk.node.spice() ^ RUMOR_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER)).next() % count;
        uint index = 0;
        while (!(isReadIn(index, item) && left == 0)) {
            if (isReadIn(index, item)) {
                left -= 1;
            }
            index += 1;
        }
        return Maybe!Insight.of(Insight(cast(ubyte) index));
    }
}

enum Screen : ubyte {
    none,
    character,
    machine,
    station,
    journal,
    menu,
    controls,
    newWorld,
    cheats,
    map,
}

enum Deleting : ubyte {
    idle,
    asked,
}

enum size_t WORLD_NAME_CAPACITY = 64;
enum size_t SAVE_NAME_CAPACITY = 48;

enum SaveState : ubyte {
    playable,
    otherVersion,
}

struct SaveName {
    char[SAVE_NAME_CAPACITY] text;
    ubyte length;

    static SaveName of(const(char)[] name) {
        SaveName made;
        made.length = cast(ubyte) lowerOf(name.length, SAVE_NAME_CAPACITY);
        memcpy(made.text.ptr, name.ptr, made.length);
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

struct SaveEntry {
    SaveName name;
    char[WORLD_NAME_CAPACITY] world;
    Time time;
    double savedAt = 0;
    Rules rules;
    SaveState state;

    const(char)[] worldName() const return {
        size_t length = 0;
        while (length < world.length && world[length] != 0) {
            length += 1;
        }
        return world[0 .. length];
    }
}

enum Saving : ubyte {
    enabled,
    refused,
    scene,
}

enum PickKind : ubyte {
    world,
    scene,
}

struct WorldPick {
    uint index;
    PickKind kind;
}

struct WorldMenu {
    Array!SaveEntry saves;
    MaybeIndex!uint current;
    MaybeIndex!uint pickedSave;
    Maybe!WorldPick picked;
    Rules newRules;
    Deleting deleting;
    Saving saving;
}

enum Click : ubyte {
    primary,
    secondary,
    quick,
}

uint craftsFor(Click click) {
    final switch (click) {
        case Click.primary:
            return 1;
        case Click.secondary:
            return FEW_CRAFTS;
        case Click.quick:
            return MOST_CRAFTS_AT_ONCE;
    }
}

enum UiKind : ubyte {
    slot,
    craft,
    cancelCraft,
    sheet,
    close,
    rebind,
    resetBindings,
    takeItem,
    open,
    pickSave,
    continueSave,
    askDelete,
    deleteSave,
    pickWorld,
    pickScene,
    pickRules,
    startWorld,
    act,
}

alias Act = void function(ref Game game, uint index);

struct UiAction {
    uint index;
    UiKind kind;
    Act act;
}

struct Mining {
    ChunkId chunk;
    Cell cell;
    Time spent;
}

enum Key : ubyte {
    forward,
    back,
    left,
    right,
    up,
    down,
    yawLeft,
    yawRight,
    pitchUp,
    pitchDown,
    mine,
    zoom,
}

enum uint KEY_COUNT = Key.max + 1;

enum KeyStroke : ubyte {
    first,
    repeated,
}

enum ChunkSupply : ubyte {
    streamed,
    onDemand,
}

struct FrameInput {
    Angle yaw;
    Angle pitch;
    Flags!Key held;
}

float axisValue(Flags!Key held, Key key) {
    if (held.has(key)) {
        return 1.0f;
    } else {
        return 0.0f;
    }
}

FrameInput frameInputOf(ref const ClientConfig config, Flags!Key held, double mouseDx, double mouseDy, Time dt) {
    AngularSpeed yawRate = config.keyTurnRate * (axisValue(held, Key.yawRight) - axisValue(held, Key.yawLeft));
    AngularSpeed pitchRate = config.keyTurnRate * (axisValue(held, Key.pitchDown) - axisValue(held, Key.pitchUp));
    Angle yaw = yawRate * dt + config.mouseTurnPerCount * cast(float) mouseDx;
    Angle pitch = pitchRate * dt + config.mouseTurnPerCount * cast(float) mouseDy * pitchSign(config.pitchAxis);
    return FrameInput(yaw, pitch, held);
}

struct UnloadedCount {
    uint fresh;
    uint generating;
    uint dropped;
    uint missingNodes;
    uint awaitingBuilding;

    void visitMissingNode(uint, Face) {
        missingNodes += 1;
    }

    void visitChunk(ref const Graph graph, LocalFrame, ChunkSlot slot, CellRange) {
        final switch (graph.chunks.at(slot).state) {
            case ChunkState.fresh:
                if (graph.structures.at(slot.slot).isBuildingQueued) {
                    awaitingBuilding += 1;
                } else {
                    fresh += 1;
                }
                break;
            case ChunkState.generating:
                generating += 1;
                break;
            case ChunkState.dropped:
                dropped += 1;
                break;
            case ChunkState.populated:
                break;
        }
    }
}

struct SolidProbe {
    MaterialSet solid;
    uint solidCells;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange) {
        Vec3!float grid = gridPoint(graph.layout, slot.corner.nodeToCorner * frame.toBody.inverse());
        if (isInsideGrid(grid, graph.layout.dimension) && graph.chunks.at(slot).state == ChunkState.populated) {
            size_t cell = cellIndex(graph.layout.dimension, cast(int) floorf(grid.x), cast(int) floorf(grid.y), cast(int) floorf(grid.z));
            if (solid.has(graph.chunks.at(slot).voxels.at(cell))) {
                solidCells += 1;
            }
        }
    }
}

struct SoughtCells {
    MaterialSet ores;
    Array!Position found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame, ChunkSlot slot, CellRange range) {
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
            ubyte dimension = graph.layout.dimension;
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (found.length < MOST_SOUGHT && ores.has(chunk.voxels.at(cellIndex(dimension, x, y, z)))) {
                            Vec3!float cube = graph.layout.cellCenter(Vec3!int(x, y, z));
                            Point!float inNode = (slot.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
                            found.append(Position(graph.idAt(slot.slot), Motion!float.shiftTo(inNode)));
                        }
                    }
                }
            }
        }
    }
}

Vec3!float levelMoveOf(ref const Camera camera, float moveX, float moveZ) {
    return camera.heading.rotate(Vec3!float(1, 0, 0)).scaled(moveX).plus(camera.heading.rotate(Vec3!float(0, 0, 1)).scaled(moveZ));
}

MaterialSet oreMaterials() {
    MaterialSet ores;
    foreach (id; 1 .. materialCount()) {
        Material ore = oreFor(Material(cast(ubyte) id));
        if (ore != Material.none) {
            ores = ores.including(ore);
        }
    }
    return ores;
}

enum ThrownMotion : ubyte {
    flying,
    resting,
    gone,
}

struct Thrown {
    Position position;
    Vec3!float velocity;
    MaterialSet solid;
    Position[TRAIL_POINTS] trail;
    uint trailCount;
    Time untilTrail;
    Time age;
    ThrownMotion motion;

    void remember() {
        trail[trailCount % TRAIL_POINTS] = position;
        trailCount += 1;
        untilTrail = TRAIL_EVERY_SECONDS;
    }

    void advance(ref const Graph graph, Acceleration gravity, Time dt) {
        age = age + dt;
        if (age > THROWN_SECONDS || !graph.slotOf(position.node).exists) {
            motion = ThrownMotion.gone;
        } else if (motion == ThrownMotion.flying) {
            untilTrail = untilTrail - dt;
            if (untilTrail <= Time(0)) {
                remember();
            }
            fly(graph, gravity, dt);
        }
    }

    void fly(ref const Graph graph, Acceleration gravity, Time dt) {
        uint substeps = higherOf(cast(uint) ceilf(velocity.magnitude * dt.value / THROWN_STEP.value), 1u);
        float each = dt.value / substeps;
        foreach (_; 0 .. substeps) {
            MaybeIndex!uint slot = graph.slotOf(position.node);
            if (!slot.exists) {
                motion = ThrownMotion.gone;
                return;
            } else if (graph.isGravityKnown(slot.value)) {
                Gravity pull = graph.gravityAt(position);
                velocity = velocity.minus(pull.up.scaled(pull.strength * gravity.value * each));
            }
            Position next = graph.movedBy(position, velocity.scaled(each));
            SolidProbe probe = SolidProbe(solid);
            visitCells(graph, next, Length(0), probe);
            if (probe.solidCells > 0) {
                motion = ThrownMotion.resting;
                return;
            }
            position = next;
        }
    }
}

struct Beacon {
    ChunkId chunk;
    uint cell;
}

enum RecordTag BEACON_RECORD = RecordTag(0);
enum RecordTag SPOOL_RECORD = RecordTag(4);

struct Aim {
    Material material;
    AimKind kind;
}

struct RecipePlan {
    Shortfall shortfall;
    uint steps;
}

enum Mineable : ubyte {
    yes,
    tooHard,
}

struct BeaconSighting {
    Vec3!float direction;
    Length distance;
}

struct EchoFrame {
    Time dt;
    Angle yaw;
    Angle pitch;
    Flags!Key held;
    Material placed;
    MaybeIndex!uint placedTape;
}

struct Echo {
    CharacterState start;
    Camera startCamera;
    CharacterState state;
    Camera camera;
    Array!EchoFrame frames;
    uint frame;
    Maybe!Mining mining;
    Flags!Key lastHeld;
    CharacterConfig body;
    Maybe!Beacon spool;

    static Echo from(CharacterState state, Camera camera, CharacterConfig body) {
        Echo made;
        made.body = body;
        made.start = state;
        made.startCamera = camera;
        made.state = state;
        made.camera = camera;
        return made;
    }

    void restart() {
        state = start;
        camera = startCamera;
        frame = 0;
        mining = Maybe!Mining.init;
        lastHeld = Flags!Key.init;
    }
}

enum Taping : ubyte {
    idle,
    taping,
}

enum DollyStage : ubyte {
    idle,
    zooming,
    gliding,
}

struct Dolly {
    Ratio zoom = Ratio(1);
    Length left;
    Length toTarget;
    float held = 0;
    DollyStage stage;
}

struct RouteWaypoint {
    Angle yaw;
    Length horizontal;
    Length rise;
}

struct Game {
    LocalWorld world;
    Camera camera;
    CharacterState characterState;
    CharacterConfig character;
    Perception perception;
    Reveal reveal;
    void*[MOST_GUESTS] guests;
    Time time;
    Length traveled;
    Length altitude;
    Ratio comfort = Ratio(1);
    Acceleration cameraVerticalAcceleration;
    Length cameraAltitude;
    Speed cameraVerticalVelocity;
    Array!Thrown thrown;
    Array!Beacon beacons;
    Array!Note notes;
    Array!Crafting crafts;
    Array!Job jobs;
    uint lastJob;
    uint lastQueued;
    Array!Position marks;
    Maybe!Position home;
    uint led;
    Dolly dolly;
    Array!Position sought;
    Time soughtAge;
    Array!Echo echoes;
    Echo tape;
    Taping taping;
    Time tapeLeft;
    Material pendingPlace;
    MaybeIndex!uint pendingTape;
    Array!Echo tapes;
    HashMap!(NodeId, Present) explored;
    Aim aim;
    Inventory inventory;
    Stack carried;
    Maybe!Mining mining;
    Maybe!Beacon[MOST_STATIONS] usedStations;
    ChunkId machine;
    uint machineCell;
    uint machineScreen;
    Vec3!float compass = Vec3!float(0, 0, -1);
    IdSet owned;
    IdSet noticed;
    MovementMode mode = MovementMode.walk;
    uint preset;
    Screen screen;
    uint sheet;
    WorldMenu worlds;
    Station workstation;
    Rules rules;
    ChunkSupply supply;
    Readiness cameraVelocity;
    Flags!Key lastHeld;

    static Game make(Worldgen worldgen, Length reach) {
        Game game;
        game.world = LocalWorld.make(CHUNK_DIMENSION, worldgen, tanhf(reach.value));
        game.world.graph.bindView();
        game.character = characterOf((&readApi).settingsOf!BodySettings(NAME));
        game.camera = Camera.make(game.character.eyeOffset);
        game.character.solid = plainSolid;
        foreach (ref extension; extensions.slice()) {
            extension.attach(game);
        }
        return game;
    }

    Length bodyExtent() const {
        return character.halfHeight + character.skin;
    }

    Length bodyReach() const {
        return bodyExtent() + character.radius;
    }

    Capsule bodyCapsule() const {
        return Capsule(characterState.up, character.radius.value, character.halfHeight.value, character.skin.value);
    }

    Length touchReach() const {
        return Length(atanhf(world.tanhReach));
    }

    void generateWithin(Position position, Length reach) {
        generateChunksNear(position, reach);
        generateRegion(position, reach);
    }

    void generateAroundBody(Position position, Length region) {
        generateChunksNear(position, touchReach());
        generateRegion(position, region);
    }

    void generateChunksNear(Position position, Length reach) {
        Array!ChunkSlot picked = world.graph.collectChunksNear(position, reach.value);
        foreach (chunk; picked.slice()) {
            world.graph.generateNow(chunk);
        }
        picked.release();
    }

    void generateRegion(Position position, Length reach) {
        RequiredChunks required;
        Readiness covered = generateRequired(position, reach, required);
        while (covered == Readiness.pending) {
            covered = generateRequired(position, reach, required);
        }
        required.release();
    }

    Readiness generateRequired(Position position, Length reach, ref RequiredChunks required) {
        required.clear();
        visitCells(world.graph, position, reach, required);
        foreach (missing; required.missing.slice()) {
            world.graph.ensureNeighborSlot(missing.slot, missing.side);
        }
        foreach (chunk; required.chunks.slice()) {
            world.graph.generateNow(chunk);
        }
        if (required.missing.length > 0) {
            return Readiness.pending;
        } else {
            return Readiness.ready;
        }
    }

    void placeAtSpawn() {
        Maybe!RouteStop entrance = world.graph.structures.blueprint.entrance;
        if (entrance.exists) {
            placeAt(ensureSitePosition(entrance.value.site, spawnBefore(world.graph.layout, entrance.value.spot)), bodyExtent() + character.skin);
        } else {
            Position spawn = world.graph.findSpawnPosition(bodyReach().value);
            Vec3!float up = world.graph.ensureGravityAt(spawn).up;
            characterState = CharacterState(spawn, ZERO_VECTOR, Vec3!float(0, 1, 0), up, up);
        }
        settleToGround();
        resetView();
        if (world.graph.structures.blueprint.entrance.exists) {
            camera.turn(yawToward(directionToDoor()), Angle(0));
        } else if (world.graph.worldgen.groundTiltRadians() != 0) {
            camera.turn(yawToward(uphillDirection()), Angle(0));
        }
        updateView();
        resetCompass();
        keepHome(characterState.position);
        world.settleFogColor();
    }

    void resetCompass() {
        Vec3!float level = camera.heading.rotate(CAMERA_FORWARD).rejectAlong(characterState.up);
        compass = level.scaled(1.0f / level.magnitude);
    }

    void levelCompass() {
        Vec3!float level = compass.rejectAlong(characterState.up);
        float length = level.magnitude;
        if (length > LEAST_COMPASS_LENGTH) {
            compass = level.scaled(1.0f / length);
        }
    }

    Angle compassOff() const {
        return yawToward(compass);
    }

    void throwBlock() {
        if (thrown.length == MOST_THROWN) {
            foreach (index; 1 .. thrown.length) {
                thrown.ptr[index - 1] = thrown.ptr[index];
            }
            thrown.length -= 1;
        }
        Thrown made;
        made.solid = bodySolid();
        made.position = world.cameraPosition;
        made.velocity = CAMERA_FORWARD.scaled(THROW_SPEED.value).plus(Vec3!float(0, THROW_LIFT.value, 0));
        made.remember();
        thrown.append(made);
    }

    void stepThrown(Time dt) {
        size_t index = 0;
        while (index < thrown.length) {
            thrown.ptr[index].advance(world.graph, character.gravity, dt);
            if (thrown.ptr[index].motion == ThrownMotion.gone) {
                foreach (later; index + 1 .. thrown.length) {
                    thrown.ptr[later - 1] = thrown.ptr[later];
                }
                thrown.length -= 1;
            } else {
                index += 1;
            }
        }
    }

    void settleToGround() {
        Footing footing = settleStep();
        while (footing == Footing.airborne) {
            footing = settleStep();
        }
    }

    Footing settleStep() {
        Length reach = regionReach(character) + bodyReach();
        generateAroundBody(characterState.position, reach);
        characterState.up = world.graph.ensureGravityAt(characterState.position).up;
        characterState.pull = characterState.up;
        Features features;
        features.collect(world.graph, characterState.position, reach, bodySolid());
        Slide drop = Mover.make(character, features, characterState.up, Length(0)).settle(ZERO_VECTOR, bodyReach());
        features.release();
        characterState.position = world.graph.movedBy(characterState.position, drop.position);
        if (drop.hasLanded) {
            characterState.groundNormal = drop.groundNormal;
            characterState.footing = Footing.grounded;
            return Footing.grounded;
        } else {
            return Footing.airborne;
        }
    }

    void resetView() {
        camera = Camera.make(character.eyeOffset);
        altitude = ensureAltitude();
        followBody();
        updateView();
        cameraAltitude = altitude + camera.eyeOffset;
        cameraVelocity = Readiness.pending;
    }

    Length ensureAltitude() {
        Position position = characterState.position;
        return Length(world.graph.horospheres.gravitySign() * world.graph.ensureState(world.graph.slotOf(position.node).value).surface.distanceTo(position.local * Point!float.origin()));
    }

    Vec3!float directionToDoor() const {
        RouteStop entrance = world.graph.structures.blueprint.entrance.value;
        Motion!float siteToBody = characterState.position.local.inverse() * world.graph.ownView.siteToNode(entrance.site, world.graph.slotOf(characterState.position.node).value);
        return (siteToBody * columnPoint(world.graph.layout, entrance.spot)).v.spatial();
    }

    Vec3!float uphillDirection() const {
        return world.graph.stateAt(world.graph.slotOf(characterState.position.node).value).reference.value.upAt(characterState.position.local).negated;
    }

    Angle yawToward(Vec3!float direction) const {
        Vec3!float forward = camera.heading.rotate(CAMERA_FORWARD);
        Vec3!float level = direction.rejectAlong(camera.viewUp);
        return Angle(atan2f(camera.viewUp.dot(forward.cross(level)), forward.dot(level)));
    }

    void enterStructure(Length height) {
        float edge = edgeLength(world.graph.layout).value;
        float edges = floorf(height.value / edge);
        float rest = height.value - edges * edge;
        SiteFrame tower = world.graph.view.turnSite(rootSite(world.graph.anchorSlot), Turn.pitchUp);
        SiteFrame at = world.graph.view.moveToLevel(forwarded(tower, cast(int) edges), 0);
        placeAt(ensureSitePosition(at, Point!float(Vec4!float([0, 0, sinhf(rest), coshf(rest)]))), Length(0));
    }

    Position ensureSitePosition(SiteFrame site, Point!float inSite) {
        Point!float point = sitePlacement(site, world.graph.layout) * inSite;
        return world.graph.ensureNormalized(Position(world.graph.idAt(site.node), Motion!float.shiftTo(point)));
    }

    void enterRoute(size_t index) {
        RouteStop stop = world.graph.structures.blueprint.route.ptr[index];
        placeAt(ensureSitePosition(stop.site, columnPoint(world.graph.layout, stop.spot)), bodyExtent() + character.skin);
    }

    Maybe!RouteWaypoint routeWaypoint(size_t index) const {
        if (index >= world.graph.structures.blueprint.route.length) {
            return Maybe!RouteWaypoint.init;
        } else {
            RouteStop stop = world.graph.structures.blueprint.route.ptr[index];
            Motion!float siteToBody = world.graph.ownView.siteToNode(stop.site, world.graph.slotOf(characterState.position.node).value);
            return Maybe!RouteWaypoint.of(waypointAt(siteToBody * columnPoint(world.graph.layout, stop.spot)));
        }
    }

    RouteWaypoint waypointAt(Point!float floor) const {
        Vec4!float local = (characterState.position.local.inverse() * floor).v;
        Vec3!float direction = local.spatial();
        float length = direction.magnitude;
        Vec3!float toFloor = direction.scaled(acoshf(local.c[3]) / length);
        Vec3!float fromFeet = toFloor.plus(characterState.up.scaled(bodyExtent().value));
        return RouteWaypoint(yawToward(toFloor), Length(fromFeet.rejectAlong(characterState.up).magnitude), Length(fromFeet.dot(characterState.up)));
    }

    void placeAt(Position target, Length lift) {
        Vec3!float up = world.graph.ensureGravityAt(target).up;
        Position lifted = world.graph.ensureNormalized(Position(target.node, (target.local * Motion!float.shift(up.scaled(lift.value))).orthonormalized()));
        Vec3!float liftedUp = world.graph.ensureGravityAt(lifted).up;
        characterState = CharacterState(lifted, ZERO_VECTOR, characterState.groundNormal, liftedUp, liftedUp);
        resetView();
        resetCompass();
    }

    void rebuildWorld(Worldgen worldgen) {
        ubyte dimension = world.graph.layout.dimension;
        float tanhReach = world.tanhReach;
        float renderRadius = world.renderRadius;
        uint epoch = world.epoch;
        thrown.clear();
        beacons.clear();
        marks.clear();
        home = Maybe!Position.init;
        led = 0;
        releaseEchoes();
        explored.clear();
        usedStations[] = Maybe!Beacon.init;
        closeScreen();
        mining = Maybe!Mining.init;
        reveal.touchable = MaterialSet.init;
        world.release();
        world = LocalWorld.make(dimension, worldgen, tanhReach);
        world.graph.bindView();
        world.renderRadius = renderRadius;
        world.epoch = epoch + 1;
    }

    void startOver() {
        inventory = Inventory.init;
        carried = Stack.init;
        owned = IdSet.init;
        noticed = IdSet.init;
        crafts.clear();
        jobs.clear();
        notes.clear();
        foreach (ref extension; extensions.slice()) {
            extension.startOver(this);
        }
        time = Time(0);
    }

    void release() {
        foreach (ref extension; extensions.slice()) {
            extension.detach(this);
        }
        thrown.release();
        beacons.release();
        notes.release();
        crafts.release();
        jobs.release();
        marks.release();
        sought.release();
        releaseEchoes();
        explored.release();
        worlds.saves.release();
        world.release();
    }

    void store(Stack stack) {
        uint lost = inventory.gain(stack);
        if (lost > 0) {
            Note made = {kind: NoteKind.inventoryFull, item: stack.item, amount: lost};
            post(made);
        }
        foreach (ref extension; extensions.slice()) {
            extension.gained(this, stack);
        }
    }

    uint miningTier() const {
        if (rules == Rules.creative) {
            return highestMiningTier();
        } else {
            uint tier = 0;
            foreach (index, tool; toolTiers.slice()) {
                if (owned.has(cast(uint) index)) {
                    tier = higherOf(tier, tool);
                }
            }
            return tier;
        }
    }

    Mineable mineableOf(Material material) const {
        if (requiredTierOf(material) <= miningTier()) {
            return Mineable.yes;
        } else {
            return Mineable.tooHard;
        }
    }

    Time breakTimeOf(Material material) const {
        if (rules == Rules.creative) {
            return CREATIVE_BREAK;
        } else {
            return Time(breakSeconds.ptr[material.id]) / (1 + MINING_SPEEDUP * miningTier());
        }
    }

    Ratio miningShare() const {
        if (!mining.exists) {
            return Ratio(0);
        } else {
            return Ratio(lowerOf((mining.value.spent / breakTimeOf(aim.material)).value, 1.0f));
        }
    }

    void mine(Time dt) {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material target = world.targetMaterial();
        if (!hit.exists || !target.exists) {
            mining = Maybe!Mining.init;
        } else if (mining.exists && mining.value.chunk == hit.value.chunk && mining.value.cell == hit.value.voxelCoords) {
            if (mineableOf(target.value) == Mineable.yes) {
                mining.value.spent = mining.value.spent + dt;
            }
            if (mining.value.spent >= breakTimeOf(target.value)) {
                breakBlock();
                mining = Maybe!Mining.init;
            }
        } else {
            mining = Maybe!Mining.of(Mining(hit.value.chunk, hit.value.voxelCoords, Time(0)));
            if (mineableOf(target.value) == Mineable.tooHard) {
                Note made = {kind: NoteKind.needsTier, material: target.value, label: toolFor(requiredTierOf(target.value))};
                post(made);
            }
        }
    }

    void learn(Insight insight) {
        if (!noticed.has(insight.id)) {
            noticed.set(insight.id);
            Note made = {kind: NoteKind.learned, label: insights()[insight.id].title};
            post(made);
        }
    }

    RecipePlan planOf(uint recipe) const {
        Inventory stock = inventory;
        Array!uint plan;
        Shortfall shortfall = planRecipe(stock, recipe, 1, plan, 0);
        RecipePlan made = RecipePlan(shortfall, cast(uint) plan.length);
        plan.release();
        return made;
    }

    bool hasOrQueued(Upgrade upgrade) const {
        uint index = 0;
        while (index < crafts.length && !(crafts.ptr[index].kind == CraftKind.recipe && recipes()[crafts.ptr[index].index].product == Product.upgrade && recipes()[crafts.ptr[index].index].upgrade == upgrade)) {
            index += 1;
        }
        return owned.has(upgrade.id) || index < crafts.length;
    }

    bool isRepeatedUpgrade(uint recipe) const {
        return recipes()[recipe].product == Product.upgrade && hasOrQueued(recipes()[recipe].upgrade);
    }

    bool craft(uint recipe) {
        Inventory stock = inventory;
        Array!uint plan;
        Shortfall shortfall = planRecipe(stock, recipe, 1, plan, 0);
        bool queued = !isRepeatedUpgrade(recipe) && shortfall.count == 0;
        if (isRepeatedUpgrade(recipe)) {
            Note made = {kind: NoteKind.upgradeQueued, label: upgrades()[recipes()[recipe].upgrade.id].title};
            post(made);
        } else if (shortfall.count > 0) {
            Note made = {kind: NoteKind.missingIngredients, label: shortfall.label, amount: shortfall.count};
            post(made);
        } else {
            enqueue(plan.slice());
        }
        plan.release();
        return queued;
    }

    bool canQueue(uint recipe) const {
        return !isRepeatedUpgrade(recipe) && planOf(recipe).shortfall.count == 0;
    }

    uint craftSeveral(uint recipe, uint wanted) {
        uint queued = 0;
        while (queued < wanted && canQueue(recipe)) {
            craft(recipe);
            queued += 1;
        }
        if (queued == 0) {
            craft(recipe);
        }
        return queued;
    }

    void enqueue(const(uint)[] plan) {
        lastJob += 1;
        jobs.append(jobFor(inventory, plan, lastJob));
        foreach (at, index; plan) {
            Step step = Step.last;
            if (at + 1 < plan.length) {
                step = Step.feeding;
            }
            queue(Crafting(Taken.init, recipes()[index].time, index, CraftKind.recipe, Readiness.pending, lastJob, step));
        }
    }

    void queue(Crafting crafting) {
        lastQueued += 1;
        Crafting made = crafting;
        made.order = lastQueued;
        crafts.append(made);
    }

    void requeue(Crafting crafting) {
        size_t at = crafts.length;
        while (at > 0 && crafts.ptr[at - 1].order > crafting.order) {
            at -= 1;
        }
        crafts.append(crafting);
        foreach_reverse (later; at + 1 .. crafts.length) {
            crafts.ptr[later] = crafts.ptr[later - 1];
        }
        crafts.ptr[at] = crafting;
    }

    uint jobIndexOf(uint id) const {
        uint index = 0;
        while (index < jobs.length && jobs.ptr[index].id != id) {
            index += 1;
        }
        assert(index < jobs.length);
        return index;
    }

    void closeJob(uint id) {
        uint index = jobIndexOf(id);
        Inventory left = jobs.ptr[index].held;
        foreach (later; index + 1 .. jobs.length) {
            jobs.ptr[later - 1] = jobs.ptr[later];
        }
        jobs.length -= 1;
        foreach (ref stack; left.slots) {
            if (!stack.isEmpty) {
                store(stack);
            }
        }
    }

    void cancelJob(uint id) {
        size_t index = crafts.length;
        while (index > 0) {
            index -= 1;
            Crafting step = crafts.ptr[index];
            if (step.kind == CraftKind.recipe && step.job == id) {
                if (step.started == Readiness.ready) {
                    giveBack(recipes()[step.index], step.taken);
                }
                removeCraft(index);
            }
        }
        closeJob(id);
    }

    void giveBack(ref const Recipe recipe, ref const Taken taken) {
        foreach (need, ref ingredient; recipe.needs[0 .. recipe.needed]) {
            foreach (option, item; ingredient.accepted) {
                if (taken.counts[need][option] > 0) {
                    store(Stack(item, taken.counts[need][option]));
                }
            }
        }
    }

    void cancelCraft(uint index) {
        if (index < crafts.length) {
            Crafting crafting = crafts.ptr[index];
            final switch (crafting.kind) {
                case CraftKind.recipe:
                    cancelJob(crafting.job);
                    break;
                case CraftKind.work:
                    crafting.work.cancel(this, crafting);
                    removeCraft(index);
                    break;
            }
        }
    }

    uint cancelsFor(Click click) const {
        final switch (click) {
            case Click.primary:
                return 1;
            case Click.secondary:
                return FEW_CRAFTS;
            case Click.quick:
                return cast(uint) crafts.length;
        }
    }

    MaybeIndex!uint lastLike(ref const Crafting like) const {
        size_t index = crafts.length;
        while (index > 0 && !isSameCraft(crafts.ptr[index - 1], like)) {
            index -= 1;
        }
        if (index > 0) {
            return MaybeIndex!uint.of(cast(uint) index - 1);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    uint cancelSeveral(uint index, uint wanted) {
        uint cancelled = 0;
        if (index < crafts.length) {
            Crafting like = crafts.ptr[index];
            MaybeIndex!uint next = MaybeIndex!uint.of(index);
            while (cancelled < wanted && next.exists) {
                cancelCraft(next.value);
                cancelled += 1;
                next = lastLike(like);
            }
        }
        return cancelled;
    }

    Maybe!Material materialAt(ChunkId chunk, uint cell) const {
        MaybeIndex!uint slot = world.graph.slotOf(chunk.node);
        if (!slot.exists || world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).state != ChunkState.populated) {
            return Maybe!Material.init;
        } else {
            return Maybe!Material.of(world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).voxels.at(cell));
        }
    }

    bool isNearStation(Station station) const {
        if (!usedStations[station.id].exists) {
            return false;
        } else {
            Beacon spot = usedStations[station.id].value;
            Maybe!Material there = materialAt(spot.chunk, spot.cell);
            return there.exists && there.value == stations()[station.id].block && !(sightingOf(spot).distance > STATION_REACH);
        }
    }

    bool isStationReady(Station station) const {
        return station == HAND || rules == Rules.creative || isNearStation(station);
    }

    bool canStart(ref const Crafting crafting) const {
        final switch (crafting.kind) {
            case CraftKind.recipe:
                return jobs.ptr[jobIndexOf(crafting.job)].held.canCraft(recipes()[crafting.index]);
            case CraftKind.work:
                return true;
        }
    }

    bool isWorkable(ref const Crafting crafting) const {
        return isStationReady(stationOf(crafting)) && (crafting.started == Readiness.ready || canStart(crafting));
    }

    void start(ref Crafting crafting) {
        final switch (crafting.kind) {
            case CraftKind.recipe:
                crafting.taken = jobs.ptr[jobIndexOf(crafting.job)].held.takeIngredients(recipes()[crafting.index]).value;
                break;
            case CraftKind.work:
                break;
        }
        crafting.started = Readiness.ready;
    }

    void finish(Crafting crafting) {
        noticeWorking(stationOf(crafting));
        final switch (crafting.kind) {
            case CraftKind.recipe:
                const(Recipe)* recipe = &recipes()[crafting.index];
                final switch (crafting.step) {
                    case Step.feeding:
                        jobs.ptr[jobIndexOf(crafting.job)].held.gain(Stack(recipe.made, recipe.yield));
                        break;
                    case Step.last:
                        deliver(*recipe);
                        closeJob(crafting.job);
                        break;
                }
                happen(CRAFTED, recipe.name);
                break;
            case CraftKind.work:
                crafting.work.finish(this, crafting);
                happen(CRAFTED, crafting.work.name(crafting));
                break;
        }
    }

    void deliver(ref const Recipe recipe) {
        final switch (recipe.product) {
            case Product.item:
                store(Stack(recipe.made, recipe.yield));
                Note made = {kind: NoteKind.crafted, item: recipe.made, amount: recipe.yield};
                post(made);
                break;
            case Product.upgrade:
                owned.set(recipe.upgrade.id);
                foreach (ref extension; extensions.slice()) {
                    extension.upgraded(this);
                }
                Note granted = {kind: NoteKind.upgraded, label: upgrades()[recipe.upgrade.id].title};
                post(granted);
                break;
        }
    }

    MaybeIndex!uint activeCraft() const {
        uint index = 0;
        while (index < crafts.length && !isWorkable(crafts.ptr[index])) {
            index += 1;
        }
        if (index < crafts.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void advanceCrafting(Time dt) {
        Time unspent = dt;
        MaybeIndex!uint active = activeCraft();
        while (active.exists && unspent > Time(0)) {
            uint index = active.value;
            Crafting* crafting = &crafts.ptr[index];
            if (crafting.started == Readiness.pending) {
                start(*crafting);
            }
            Time spent = lowerOf(unspent, crafting.left);
            crafting.left = crafting.left - spent;
            unspent = unspent - spent;
            if (crafting.left <= Time(0)) {
                Crafting done = *crafting;
                removeCraft(index);
                finish(done);
            }
            active = activeCraft();
        }
    }

    void removeCraft(size_t index) {
        foreach (later; index + 1 .. crafts.length) {
            crafts.ptr[later - 1] = crafts.ptr[later];
        }
        crafts.length -= 1;
    }

    void clickSlot(uint slot, Click click) {
        Stack* stack = &inventory.slots[slot];
        final switch (click) {
            case Click.primary:
                uint held = carried.count;
                if (!carried.isEmpty && !stack.isEmpty) {
                    carried.pourInto(*stack);
                }
                if (carried.count == held) {
                    Stack swapped = *stack;
                    *stack = carried;
                    carried = swapped;
                }
                break;
            case Click.secondary:
                if (carried.isEmpty && !stack.isEmpty) {
                    carried = stack.draw((stack.count + 1) / 2);
                } else if (!carried.isEmpty) {
                    Stack one = carried.draw(1);
                    one.pourInto(*stack);
                    one.pourInto(carried);
                }
                break;
            case Click.quick:
                if (!stack.isEmpty) {
                    Section other = Section.hotbar;
                    if (sectionOf(slot) == Section.hotbar) {
                        other = Section.pack;
                    }
                    Stack moving = *stack;
                    *stack = Stack.init;
                    inventory.pour(other, moving);
                    *stack = moving;
                }
                break;
        }
    }

    void takeFromCatalog(Item item, Click click) {
        uint count = STACK_LIMIT;
        if (click == Click.secondary) {
            count = 1;
        }
        if (!carried.isEmpty && !carried.isSameKind(Stack(item, count))) {
            store(carried);
        }
        carried = Stack(item, count);
    }

    void openScreen(Screen chosen) {
        closeScreen();
        screen = chosen;
        sheet = 0;
        worlds.pickedSave = MaybeIndex!uint.init;
        worlds.picked = Maybe!WorldPick.init;
        worlds.newRules = rules;
        worlds.deleting = Deleting.idle;
        mining = Maybe!Mining.init;
    }

    void toggle(Screen chosen) {
        if (screen == Screen.none) {
            openScreen(chosen);
        } else {
            closeScreen();
        }
    }

    void closeScreen() {
        if (!carried.isEmpty) {
            store(carried);
            carried = Stack.init;
        }
        screen = Screen.none;
    }

    void post(Note made) {
        if (notes.length == MOST_NOTES) {
            foreach (index; 1 .. notes.length) {
                notes.ptr[index - 1] = notes.ptr[index];
            }
            notes.length -= 1;
        }
        Note stamped = made;
        stamped.at = time;
        notes.append(stamped);
    }

    void post(NoteKind kind) {
        Note made = {kind: kind};
        post(made);
    }

    void write(uint code, const(char)[] text) {
        Note made = {kind: NoteKind.written, code: code, length: cast(ubyte) lowerOf(text.length, NOTE_CAPACITY)};
        foreach (index; 0 .. made.length) {
            made.text[index] = text[index];
        }
        post(made);
    }

    void openMachine(uint chosen) {
        openScreen(Screen.machine);
        machineScreen = chosen;
    }

    void markExplored() {
        if (explored.find(characterState.position.node) is null) {
            explored.insert(characterState.position.node, Present.init);
        }
    }

    bool isExplored(NodeId node) const {
        return explored.find(node) !is null;
    }

    Length blockLength() const {
        return Length(edgeLength(world.graph.layout).value / edgeCells(world.graph.layout.dimension));
    }

    void happen(const(char)[] event, const(char)[] subject) {
        Play play = Play(&this, &readApi, &playGive, &playLearn, &playNote);
        fire(&play, Happening(subject, event));
    }

    void noticeBreaking(Material material) {
        foreach (index, ref rule; insights()) {
            if (rule.trigger == Trigger.broke && itemOf(material).isAmong(rule.noticed)) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void noticeWorking(Station station) {
        foreach (index, ref rule; insights()) {
            if (rule.trigger == Trigger.worked && rule.station == station) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void noticeRevealing(uint family) {
        foreach (index, ref rule; insights()) {
            if (rule.trigger == Trigger.revealed && rule.family == family) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    bool breakBlock() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material broken = world.targetMaterial();
        bool done = world.breakBlock();
        if (done) {
            Cell coords = hit.value.voxelCoords;
            uint cell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
            uint yielded = 0;
            foreach (ref extension; extensions.slice()) {
                if (extension.broke(this, hit.value.chunk, cell, broken.value)) {
                    yielded += 1;
                }
            }
            BlockRecord* record = world.graph.edits.recordAt(hit.value.chunk, cell);
            if (yielded == 0 && record !is null && record.tag == SPOOL_RECORD) {
                store(Stack.ofLiving(itemOf(broken.value), 1, record.lineage, Sorting.sorted));
                world.graph.edits.dropRecord(hit.value.chunk, cell);
                dropEchoesFrom(hit.value.chunk, cell);
            } else if (yielded == 0) {
                store(Stack(itemOf(broken.value), 1));
            }
            noticeBreaking(broken.value);
            happen(BROKE, materialNames.ptr[broken.value.id]);
            if (broken.value == beaconBlock) {
                removeBeacon(hit.value.chunk, cell);
            }
        }
        return done;
    }

    void updateAim() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material target = world.targetMaterial();
        aim = Aim.init;
        if (target.exists) {
            aim.material = target.value;
            aim.kind = AimKind.block;
            Cell coords = hit.value.voxelCoords;
            if (stationOf(target.value).exists) {
                aim.kind = AimKind.usable;
            } else if (rumorAt(target.value, hit.value.chunk, cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z)).exists) {
                aim.kind = AimKind.readable;
            }
            foreach (ref extension; extensions.slice()) {
                extension.aim(this, hit.value, target.value);
            }
        }
    }

    bool interact() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material target = world.targetMaterial();
        uint used = 0;
        if (target.exists) {
            Cell coords = hit.value.voxelCoords;
            machine = hit.value.chunk;
            machineCell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
            if (stationOf(target.value).exists) {
                workstation = stationOf(target.value).value;
                usedStations[workstation.id] = Maybe!Beacon.of(Beacon(machine, machineCell));
                openScreen(Screen.station);
                used += 1;
            }
            foreach (ref extension; extensions.slice()) {
                if (used == 0 && extension.use(this, target.value)) {
                    used += 1;
                }
            }
            if (used == 0 && read(target.value, machine, machineCell)) {
                used += 1;
            }
        }
        if (used > 0) {
            return true;
        } else {
            return placeBlock();
        }
    }

    bool read(Material held, ChunkId chunk, uint cell) {
        Maybe!Insight rumor = rumorAt(held, chunk, cell);
        if (!rumor.exists) {
            return false;
        } else if (noticed.has(rumor.value.id)) {
            Note made = {kind: NoteKind.told, label: insights()[rumor.value.id].title};
            post(made);
            return true;
        } else {
            learn(rumor.value);
            return true;
        }
    }

    void apply(UiAction action, Click click) {
        final switch (action.kind) {
            case UiKind.slot:
                clickSlot(action.index, click);
                break;
            case UiKind.craft:
                craftSeveral(action.index, craftsFor(click));
                break;
            case UiKind.cancelCraft:
                cancelSeveral(action.index, cancelsFor(click));
                break;
            case UiKind.sheet:
                sheet = action.index;
                break;
            case UiKind.close:
                closeScreen();
                break;
            case UiKind.act:
                action.act(this, action.index);
                break;
            case UiKind.takeItem:
                takeFromCatalog(Item(cast(ushort) action.index), click);
                break;
            case UiKind.open:
                openScreen(cast(Screen) action.index);
                break;
            case UiKind.pickSave:
                worlds.pickedSave = MaybeIndex!uint.of(action.index);
                worlds.deleting = Deleting.idle;
                break;
            case UiKind.askDelete:
                worlds.deleting = Deleting.asked;
                break;
            case UiKind.pickWorld:
                worlds.picked = Maybe!WorldPick.of(WorldPick(action.index, PickKind.world));
                break;
            case UiKind.pickScene:
                worlds.picked = Maybe!WorldPick.of(WorldPick(action.index, PickKind.scene));
                break;
            case UiKind.pickRules:
                worlds.newRules = cast(Rules) action.index;
                if (worlds.newRules == Rules.survival && worlds.picked.exists && worlds.picked.value.kind == PickKind.scene) {
                    worlds.picked = Maybe!WorldPick.init;
                }
                break;
            case UiKind.rebind:
            case UiKind.resetBindings:
            case UiKind.continueSave:
            case UiKind.deleteSave:
            case UiKind.startWorld:
                break;
        }
    }

    void addBeacon(ChunkId chunk, uint cell) {
        world.graph.reference(world.graph.slotOf(chunk.node).value);
        beacons.append(Beacon(chunk, cell));
        world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, time, cell, BEACON_RECORD));
    }

    void removeBeacon(ChunkId chunk, uint cell) {
        size_t index = 0;
        while (index < beacons.length && !(beacons.ptr[index].chunk == chunk && beacons.ptr[index].cell == cell)) {
            index += 1;
        }
        if (index < beacons.length) {
            world.graph.unreference(world.graph.slotOf(chunk.node).value);
            beacons.ptr[index] = beacons.ptr[beacons.length - 1];
            beacons.length -= 1;
            world.graph.edits.dropRecord(chunk, cell);
        }
    }

    BeaconSighting sightingOf(Beacon beacon) const {
        ubyte dimension = world.graph.layout.dimension;
        uint slot = world.graph.slotOf(beacon.chunk.node).value;
        uint bodySlot = world.graph.slotOf(characterState.position.node).value;
        Vec3!float cube = world.graph.layout.cellCenter(Vec3!int(beacon.cell % dimension, beacon.cell / dimension % dimension, beacon.cell / (dimension * dimension)));
        Point!float inNode = (beacon.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        Vec4!float inBody = (characterState.position.local.inverse() * world.graph.ownView.nodeToNode(slot, bodySlot) * inNode).v;
        return BeaconSighting(inBody.spatial(), Length(acoshf(inBody.c[3])));
    }

    BeaconSighting sightingOfPlace(Position place) const {
        uint slot = world.graph.slotOf(place.node).value;
        uint bodySlot = world.graph.slotOf(characterState.position.node).value;
        Vec4!float inBody = (characterState.position.local.inverse() * world.graph.ownView.nodeToNode(slot, bodySlot) * place.local * Point!float.origin()).v;
        return BeaconSighting(inBody.spatial(), Length(acoshf(inBody.c[3])));
    }

    Maybe!Position placeOf(uint index) const {
        if (index == 0) {
            return home;
        } else {
            return Maybe!Position.of(marks.ptr[index - 1]);
        }
    }

    Maybe!Position ledTo() const {
        return placeOf(led);
    }

    Maybe!BeaconSighting route() const {
        Maybe!Position target = ledTo();
        if (!target.exists) {
            return Maybe!BeaconSighting.init;
        } else {
            return Maybe!BeaconSighting.of(sightingOfPlace(target.value));
        }
    }

    MaybeIndex!uint markWithin(Length reach) const {
        uint index = 0;
        while (index < marks.length && sightingOfPlace(marks.ptr[index]).distance > reach) {
            index += 1;
        }
        if (index < marks.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void removeMark(uint index) {
        world.graph.unreference(world.graph.slotOf(marks.ptr[index].node).value);
        foreach (later; index + 1 .. marks.length) {
            marks.ptr[later - 1] = marks.ptr[later];
        }
        marks.length -= 1;
        if (led == index + 1) {
            led = 0;
        } else if (led > index + 1) {
            led -= 1;
        }
        Note made = {kind: NoteKind.unmarked, amount: index + 1};
        post(made);
    }

    void toggleMark() {
        MaybeIndex!uint near = markWithin(MARK_REACH);
        if (near.exists) {
            removeMark(near.value);
        } else if (marks.length < MOST_MARKS) {
            Position here = characterState.position;
            world.graph.reference(world.graph.slotOf(here.node).value);
            marks.append(here);
            Note made = {kind: NoteKind.marked, amount: marks.length};
            post(made);
        } else {
            Note made = {kind: NoteKind.marksFull, amount: MOST_MARKS};
            post(made);
        }
    }

    void leadToNextMark() {
        led = (led + 1) % cast(uint)(marks.length + 1);
        Note made = {kind: NoteKind.leading, amount: led};
        post(made);
    }

    void keepHome(Position at) {
        if (home.exists) {
            world.graph.unreference(world.graph.slotOf(home.value.node).value);
        }
        world.graph.reference(world.graph.slotOf(at.node).value);
        home = Maybe!Position.of(at);
    }

    bool placeBlock() {
        Maybe!Placement placement = world.placementTarget();
        Stack stack = inventory.slots[inventory.selected];
        Material held = placedBlock(stack.item);
        if (placement.exists && held != Material.none && world.isEmptyAt(placement.value) && !isBodyOverlapping(ChunkSlot(world.graph.slotOf(placement.value.chunk.node).value, placement.value.chunk.corner), placement.value)) {
            bool done = world.setVoxel(placement.value.chunk, placement.value.coords, held);
            if (done) {
                inventory.spendHeld();
                pendingPlace = held;
                pendingTape = tapeOf(stack);
                if (pendingTape.exists) {
                    uint spot = cast(uint) cellIndex(world.graph.layout.dimension, placement.value.coords.x, placement.value.coords.y, placement.value.coords.z);
                    world.graph.edits.keepRecord(placement.value.chunk, BlockRecord(stack.genes.value, time, spot, SPOOL_RECORD));
                    playTapeAt(pendingTape.value, placement.value.chunk, placement.value.coords);
                }
                Cell coords = placement.value.coords;
                uint cell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
                if (held == beaconBlock) {
                    addBeacon(placement.value.chunk, cell);
                }
                foreach (ref extension; extensions.slice()) {
                    extension.placed(this, placement.value.chunk, cell, stack);
                }
                happen(PLACED, materialNames.ptr[held.id]);
            }
            return done;
        } else {
            return false;
        }
    }

    bool isBodyOverlapping(ChunkSlot slot, Placement placement) const {
        Vec3!float[MOST_BODY_SECTIONS] storage;
        CellOverlap overlap = CellOverlap(sectionCenters(bodyCapsule(), ZERO_VECTOR, storage[]), slot, placement.coords, character.radius.value);
        visitCells(world.graph, characterState.position, regionReach(character), overlap);
        return overlap.overlaps > 0;
    }

    void look(Angle yaw, Angle pitch) {
        camera.turn(-yaw, -pitch);
        updateView();
    }

    void followBody() {
        Motion!float eye = Motion!float.shift(characterState.up.scaled(camera.eyeOffset.value));
        camera.follow(characterState.position, eye, characterState.up);
    }

    void updateView() {
        world.cameraPosition = camera.orientedPosition();
        world.sunward = camera.orientation.inverted().rotate(sunInBody());
        world.cameraUp = camera.orientation.inverted().rotate(characterState.up);
        world.view = viewOf(perception, time, reveal.revealed, comfort);
        world.view.fieldTangentScale = Ratio(world.view.fieldTangentScale.value * dolly.zoom.value);
    }

    Time holdFor() const {
        Time most = LEAST_HOLD;
        foreach (ref extension; extensions.slice()) {
            most = Time(higherOf(most.value, extension.holdFor(this).value));
        }
        return most;
    }

    Position onCellCenter(Position at) const {
        ChunkPoint inChunk = chunkPointOf(at.local * Point!float.origin());
        ubyte dimension = world.graph.layout.dimension;
        Vec3!int cell;
        foreach (axis; 0 .. 3) {
            cell[axis] = clamped(cast(int) floorf(world.graph.layout.cubeToGrid(inChunk.coords[axis])), 0, dimension - 1);
        }
        Vec3!float cube = world.graph.layout.cellCenter(cell);
        Point!float inNode = (inChunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        return Position(at.node, Motion!float.shiftTo(inNode));
    }

    void snapToCell() {
        Camera kept = camera;
        placeAt(world.graph.ensureNormalized(onCellCenter(characterState.position)), Length(0));
        camera = kept;
        followBody();
        updateView();
    }

    void toggleRecording() {
        final switch (taping) {
            case Taping.idle:
                snapToCell();
                CharacterConfig body = character.effectiveFor(perception);
                body.solid = bodySolid();
                tape = Echo.from(characterState, camera, body);
                taping = Taping.taping;
                tapeLeft = holdFor();
                Note made = {kind: NoteKind.taping, amount: tapeLeft.value};
                post(made);
                break;
            case Taping.taping:
                finishTape();
                break;
        }
    }

    Stack writtenSpool(uint index) const {
        Lineage marked;
        marked.seeds[0] = index;
        return Stack.ofLiving(spoolItem, 1, marked, Sorting.sorted);
    }

    void finishTape() {
        taping = Taping.idle;
        if (tape.frames.length == 0) {
            tape.frames.release();
        } else if (inventory.countOfKind(Stack(spoolItem, 1)) > 0) {
            inventory.spendKind(Stack(spoolItem, 1));
            tapes.append(tape);
            store(writtenSpool(cast(uint) tapes.length - 1));
            Note made = {kind: NoteKind.spooled, amount: tapes.length};
            post(made);
        } else if (echoes.length < MOST_ECHOES) {
            keepEcho(tape);
            Note made = {kind: NoteKind.echoed, amount: echoes.length};
            post(made);
        } else {
            tape.frames.release();
            Note made = {kind: NoteKind.echoesFull, amount: MOST_ECHOES};
            post(made);
        }
        tape = Echo.init;
    }

    void tapeFrame(FrameInput input, Time dt) {
        if (taping == Taping.taping) {
            tape.frames.append(EchoFrame(dt, input.yaw, input.pitch, input.held, pendingPlace, pendingTape));
            tapeLeft = tapeLeft - dt;
            if (tapeLeft <= Time(0)) {
                finishTape();
            }
        }
        pendingPlace = Material.none;
        pendingTape = MaybeIndex!uint.init;
    }

    void playTapeAt(uint index, ChunkId chunk, Cell coords) {
        if (index < tapes.length && echoes.length < MOST_ECHOES) {
            const(Echo)* written = &tapes.ptr[index];
            ubyte dimension = world.graph.layout.dimension;
            Vec3!float cube = world.graph.layout.cellCenter(Vec3!int(coords.x, coords.y, coords.z));
            Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
            Position on = world.graph.ensureNormalized(Position(chunk.node, Motion!float.shiftTo(inNode)));
            Vec3!float up = world.graph.ensureGravityAt(on).up;
            Position stood = world.graph.ensureNormalized(Position(on.node, (on.local * Motion!float.shift(up.scaled(blockLength().value + bodyExtent().value))).orthonormalized()));
            Echo played = Echo.from(CharacterState(stood, ZERO_VECTOR, up, up, up), written.startCamera, written.body);
            played.frames.appendAll(written.frames.slice());
            played.spool = Maybe!Beacon.of(Beacon(chunk, cast(uint) cellIndex(dimension, coords.x, coords.y, coords.z)));
            keepEcho(played);
            Note made = {kind: NoteKind.echoed, amount: echoes.length};
            post(made);
        }
    }

    MaybeIndex!uint tapeOf(Stack stack) const {
        if (stack.item == spoolItem && stack.genes.exists) {
            return MaybeIndex!uint.of(cast(uint) stack.genes.value.seeds[0]);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void stepEchoes() {
        foreach (ref echo; echoes.slice()) {
            if (world.graph.slotOf(echo.state.position.node).exists) {
                stepEcho(echo);
            }
        }
    }

    void keepEcho(Echo echo) {
        world.graph.reference(world.graph.slotOf(echo.start.position.node).value);
        echoes.append(echo);
    }

    void stepEcho(ref Echo echo) {
        if (echo.frame == echo.frames.length) {
            echo.restart();
        }
        EchoFrame at = echo.frames.ptr[echo.frame];
        echo.camera.turn(-at.yaw, -at.pitch);
        float moveX = axisValue(at.held, Key.right) - axisValue(at.held, Key.left);
        float moveZ = axisValue(at.held, Key.back) - axisValue(at.held, Key.forward);
        Jump jump = Jump.none;
        if (at.held.has(Key.up) && !echo.lastHeld.has(Key.up)) {
            jump = Jump.pressed;
        }
        CharacterState trial = echo.state;
        Stepped stepped = trial.runStep(echo.body, world.graph, CharacterInput(levelMoveOf(echo.camera, moveX, moveZ), MovementMode.walk, jump), at.dt);
        if (!stepped.isStalled) {
            echo.state = trial;
        }
        echo.camera.follow(echo.state.position, Motion!float.shift(echo.state.up.scaled(echo.camera.eyeOffset.value)), echo.state.up);
        echoDeeds(echo, at);
        echo.lastHeld = at.held;
        echo.frame += 1;
    }

    void echoDeeds(ref Echo echo, EchoFrame at) {
        Maybe!GraphCastHit hit = world.castRayFrom(echo.camera.orientedPosition(), world.tanhReach);
        if (!hit.exists || !at.held.has(Key.mine)) {
            echo.mining = Maybe!Mining.init;
        } else {
            echoMine(echo, hit.value, at.dt);
        }
        if (hit.exists && at.placed != Material.none) {
            echoPlace(hit.value, at.placed, at.placedTape);
        }
    }

    void echoMine(ref Echo echo, GraphCastHit hit, Time dt) {
        uint cell = cast(uint) cellIndex(world.graph.layout.dimension, hit.voxelCoords.x, hit.voxelCoords.y, hit.voxelCoords.z);
        Maybe!Material target = materialAt(hit.chunk, cell);
        if (!target.exists || target.value == Material.none) {
            echo.mining = Maybe!Mining.init;
        } else if (!(echo.mining.exists && echo.mining.value.chunk == hit.chunk && echo.mining.value.cell == hit.voxelCoords)) {
            echo.mining = Maybe!Mining.of(Mining(hit.chunk, hit.voxelCoords, Time(0)));
        } else if (mineableOf(target.value) == Mineable.yes) {
            echo.mining.value.spent = echo.mining.value.spent + dt;
            if (echo.mining.value.spent >= breakTimeOf(target.value) && world.setVoxel(hit.chunk, hit.voxelCoords, Material.none)) {
                store(Stack(itemOf(target.value), 1));
                happen(BROKE, materialNames.ptr[target.value.id]);
                echo.mining = Maybe!Mining.init;
            }
        }
    }

    void echoPlace(GraphCastHit hit, Material placed, MaybeIndex!uint placedTape) {
        Maybe!Placement spot = world.placementBeside(hit);
        Stack kind = Stack(itemOf(placed), 1);
        if (placedTape.exists) {
            kind = writtenSpool(placedTape.value);
        }
        if (spot.exists && world.isEmptyAt(spot.value) && inventory.countOfKind(kind) > 0 && world.setVoxel(spot.value.chunk, spot.value.coords, placed)) {
            inventory.spendKind(kind);
            happen(PLACED, materialNames.ptr[placed.id]);
            if (placedTape.exists) {
                playTapeAt(placedTape.value, spot.value.chunk, spot.value.coords);
            }
        }
    }

    void dropEcho(size_t index) {
        world.graph.unreference(world.graph.slotOf(echoes.ptr[index].start.position.node).value);
        echoes.ptr[index].frames.release();
        foreach (later; index + 1 .. echoes.length) {
            echoes.ptr[later - 1] = echoes.ptr[later];
        }
        echoes.length -= 1;
    }

    void dropNewestEcho() {
        if (echoes.length > 0) {
            dropEcho(echoes.length - 1);
            Note made = {kind: NoteKind.echoDropped, amount: echoes.length};
            post(made);
        }
    }

    void dropEchoesFrom(ChunkId chunk, uint cell) {
        size_t index = echoes.length;
        while (index > 0) {
            index -= 1;
            Maybe!Beacon from = echoes.ptr[index].spool;
            if (from.exists && from.value.chunk == chunk && from.value.cell == cell) {
                dropEcho(index);
            }
        }
    }

    void releaseEchoes() {
        foreach (ref echo; echoes.slice()) {
            echo.frames.release();
        }
        echoes.release();
        foreach (ref written; tapes.slice()) {
            written.frames.release();
        }
        tapes.release();
        tape.frames.release();
        tape = Echo.init;
        taping = Taping.idle;
    }

    void seekOres(Time dt) {
        if (!(world.view.oreSight.value > 0)) {
            sought.clear();
            soughtAge = SIGHT_REFRESH;
        } else {
            soughtAge = soughtAge + dt;
            if (soughtAge >= SIGHT_REFRESH) {
                SoughtCells cells = SoughtCells(oreMaterials());
                visitCells(world.graph, characterState.position, SIGHT_REACH, cells);
                sought.release();
                sought = cells.found;
                soughtAge = Time(0);
            }
        }
    }

    bool hasLens() const {
        return rules == Rules.creative || inventory.countOf(lensItem) > 0;
    }

    void zoomWith(Flags!Key held, Time dt) {
        final switch (dolly.stage) {
            case DollyStage.idle:
                if (held.has(Key.zoom)) {
                    dolly.stage = DollyStage.zooming;
                }
                break;
            case DollyStage.zooming:
                if (held.has(Key.zoom)) {
                    dolly.zoom = Ratio(higherOf(LEAST_ZOOM.value, dolly.zoom.value * expf(-ZOOM_RATE.value * dt.value)));
                } else {
                    startGlide();
                }
                break;
            case DollyStage.gliding:
                break;
        }
    }

    void startGlide() {
        Maybe!GraphCastHit hit = world.castViewRay(tanhf(ZOOM_REACH.value));
        if (!hit.exists || !(dolly.zoom.value < 1)) {
            dolly = Dolly.init;
        } else if (!hasLens()) {
            dolly = Dolly.init;
            post(NoteKind.needsLens);
        } else {
            if (rules == Rules.survival) {
                inventory.spend(lensItem, 1);
            }
            float toTarget = atanhf(hit.value.tanhDistance);
            float held = sinhf(toTarget) * dolly.zoom.value;
            dolly = Dolly(dolly.zoom, Length(toTarget - asinhf(held)), Length(toTarget), held, DollyStage.gliding);
        }
    }

    Stepped glide(CharacterConfig effective, Time dt) {
        CharacterConfig gliding = effective;
        float wanted = lowerOf(GLIDE_SPEED.value * dt.value, dolly.left.value);
        gliding.flySpeed = Speed(wanted / dt.value);
        Stepped stepped = runCharacter(gliding, CharacterInput(camera.orientation.rotate(CAMERA_FORWARD), MovementMode.fly), dt);
        dolly.left = dolly.left - stepped.traveled;
        dolly.toTarget = dolly.toTarget - stepped.traveled;
        dolly.zoom = Ratio(lowerOf(1.0f, dolly.held / sinhf(dolly.toTarget.value)));
        if (!(dolly.left > GLIDE_DONE) || stepped.traveled.value < GLIDE_BLOCKED * wanted) {
            dolly = Dolly.init;
        }
        return stepped;
    }

    MaterialSet bodySolid() const {
        return character.solid.joined(reveal.touchable);
    }

    void settleReveal() {
        MaterialSet before = reveal.revealed;
        reveal.update(perception);
        foreach (index, ref family; families.slice()) {
            bool was = !family.members.within(before).isEmpty;
            bool now = !family.members.within(reveal.revealed).isEmpty;
            if (now && !was) {
                Note made = {kind: NoteKind.revealed, family: cast(uint) index};
                post(made);
                noticeRevealing(cast(uint) index);
            } else if (was && !now) {
                Note made = {kind: NoteKind.faded, family: cast(uint) index};
                post(made);
            }
        }
        foreach (ref family; families.slice()) {
            if (!family.members.within(reveal.revealed).isEmpty && family.members.within(reveal.touchable).isEmpty && !isBodyInside(family.members)) {
                reveal.touchable = reveal.touchable.joined(family.members);
            }
        }
    }

    bool isBodyInside(MaterialSet materials) const {
        Vec3!float[MOST_BODY_SECTIONS] storage;
        MaterialOverlap overlap = MaterialOverlap(sectionCenters(bodyCapsule(), ZERO_VECTOR, storage[]), materials, character.radius.value);
        visitCells(world.graph, characterState.position, regionReach(character), overlap);
        return overlap.overlaps > 0;
    }

    Perception sensed() const {
        Perception felt = presets.ptr[preset].perception;
        foreach (ref extension; extensions.slice()) {
            felt = extension.feel(this, felt);
        }
        return felt;
    }

    void perceive(uint chosen) {
        preset = chosen;
        perception = sensed();
        settleReveal();
        updateView();
    }

    void nextPreset() {
        perceive(cast(uint)((preset + 1) % presets.length));
    }

    Vec3!float sunInBody() const {
        Vec3!float up = characterState.up;
        Vec3!float side = perpendicularTo(up).rejectAlong(up);
        return up.scaled(SUN_ELEVATION_COSINE).plus(side.scaled(SUN_ELEVATION_SINE / side.magnitude));
    }

    void step(FrameInput given, Time dt) {
        world.joinAhead();
        FrameInput input = given;
        if (screen != Screen.none) {
            input = FrameInput.init;
        }
        look(input.yaw, input.pitch);
        tapeFrame(input, dt);
        float moveX = axisValue(input.held, Key.right) - axisValue(input.held, Key.left);
        float moveY = axisValue(input.held, Key.up) - axisValue(input.held, Key.down);
        float moveZ = axisValue(input.held, Key.back) - axisValue(input.held, Key.forward);
        foreach (ref extension; extensions.slice()) {
            extension.step(this, dt);
        }
        perception = sensed();
        settleReveal();
        CharacterConfig effective = character.effectiveFor(perception);
        effective.solid = bodySolid();
        Stepped stepped;
        if (dolly.stage == DollyStage.gliding) {
            stepped = glide(effective, dt);
        } else {
            stepped = runCharacter(effective, characterInput(moveX, moveY, moveZ, jumpFrom(input.held)), dt);
            zoomWith(input.held, dt);
        }
        lastHeld = input.held;
        traveled = traveled + stepped.traveled;
        world.graph.ensureGravityKnown(characterState.position);
        markExplored();
        altitude = ensureAltitude();
        followBody();
        levelCompass();
        updateView();
        stepThrown(dt);
        stepEchoes();
        seekOres(dt);
        updateAim();
        if (input.held.has(Key.mine)) {
            mine(dt);
        } else {
            mining = Maybe!Mining.init;
        }
        advanceCrafting(dt);
        world.approachFogColor(dt.value);
        trackCameraAcceleration(altitude + camera.eyeOffset, dt);
        if (supply == ChunkSupply.streamed) {
            world.update(Pacing.budgeted);
        }
        time = time + dt;
    }

    Length probeFrameDrift(Length radius) {
        NearbyScratch scratch;
        NearbyNode[] fresh = scratch.collectAll(world.graph, world.cameraPosition, radius.value);
        const(NearbyScratch)* drawn = &world.nearby[world.published];
        Motion!float fromFrame = world.cameraInNearbyFrame().inverse();
        Motion!float fromNode = world.cameraPosition.local.inverse();
        double most = 0;
        foreach (node; fresh) {
            MaybeIndex!uint index = drawn.indexOf(node.slot);
            if (index.exists) {
                Motion!float drawnToCamera = fromFrame * drawn.nodes.ptr[index.value].transform;
                Motion!float freshToCamera = fromNode * node.transform;
                foreach (corner; 0 .. CORNER_COUNT) {
                    Motion!float toNode = (cast(Corner) corner).cornerToNode;
                    Vec4!double apart = (drawnToCamera * toNode * Point!float.origin()).v.as!double() - (freshToCamera * toNode * Point!float.origin()).v.as!double();
                    most = higherOf(sqrt(fabs(apart.minkowski(apart))), most);
                }
            }
        }
        scratch.release();
        return Length(cast(float) most);
    }

    UnloadedCount unloadedWithin(Length radius) const {
        UnloadedCount counted;
        visitCells(world.graph, characterState.position, radius, counted);
        return counted;
    }

    bool isLoadedAround() const {
        Features features;
        features.collect(world.graph, characterState.position, regionReach(character), bodySolid());
        uint unloaded = features.unloaded;
        features.release();
        return unloaded == 0;
    }

    Stepped runCharacter(ref const CharacterConfig config, CharacterInput input, Time dt) {
        if (supply == ChunkSupply.onDemand) {
            return runGenerating(config, input, dt);
        } else {
            return characterState.runStep(config, world.graph, input, dt);
        }
    }

    Stepped runGenerating(ref const CharacterConfig config, CharacterInput input, Time dt) {
        generateAroundBody(characterState.position, regionReach(config));
        CharacterState trial = characterState;
        Stepped stepped = trial.runStep(config, world.graph, input, dt);
        while (stepped.isStalled) {
            generateAroundBody(trial.position, regionReach(config));
            trial = characterState;
            stepped = trial.runStep(config, world.graph, input, dt);
        }
        characterState = trial;
        return stepped;
    }

    Jump jumpFrom(Flags!Key held) const {
        if (held.has(Key.up) && !lastHeld.has(Key.up)) {
            return Jump.pressed;
        } else {
            return Jump.none;
        }
    }

    CharacterInput characterInput(float moveX, float moveY, float moveZ, Jump jump) const {
        if (mode == MovementMode.noclip) {
            return CharacterInput(camera.orientation.rotate(Vec3!float(moveX, moveY, moveZ)), mode);
        } else if (mode == MovementMode.fly) {
            return CharacterInput(levelMove(moveX, moveZ).plus(characterState.up.scaled(moveY)), mode);
        } else {
            return CharacterInput(levelMove(moveX, moveZ), mode, jump);
        }
    }

    Vec3!float levelMove(float moveX, float moveZ) const {
        return levelMoveOf(camera, moveX, moveZ);
    }

    void trackCameraAcceleration(Length newCameraAltitude, Time dt) {
        Speed verticalVelocity = (newCameraAltitude - cameraAltitude) / dt;
        if (cameraVelocity == Readiness.ready) {
            cameraVerticalAcceleration = Acceleration(fabsf(((verticalVelocity - cameraVerticalVelocity) / dt).value));
        } else {
            cameraVerticalAcceleration = Acceleration(0);
        }
        cameraAltitude = newCameraAltitude;
        cameraVerticalVelocity = verticalVelocity;
        cameraVelocity = Readiness.ready;
    }

    void toggleMode(MovementMode toggled) {
        if (mode == toggled) {
            mode = MovementMode.fly;
        } else {
            mode = toggled;
        }
    }
}
