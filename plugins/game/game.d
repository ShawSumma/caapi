module plugins.game.game;

import core.stdc.math : asinh, asinhf, atan2f, atanhf, ceilf, coshf, expf, fabs, fabsf, floorf, log, sinh, sinhf, sqrt, sqrtf, tanhf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.flags : Bits, Readiness;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.units : Acceleration, Angle, AngularSpeed, Blocks, Length, Rate, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, minus, negated, plus, rejectAlong, scaled;
import client.arrivals : generateNow;
import client.camera : CAMERA_FORWARD, Camera, Quaternion;
import client.streaming : Pacing;
import client.sights : sightAt, sightCount;
import client.structures : StructureProblem, placeWorldStructure, worldgenAt;
import client.world : LocalWorld, Placement;
import common.character.controller : CharacterInput, CharacterState, Footing, GravityShift, Jump, Kick, MovementMode, Mover, Shift, Slide, Stepped, movedBy, perpendicularTo, regionReach, shifted;
import common.character.features : CellOverlap, CellRange, Features, LocalFrame, MaterialOverlap, RequiredChunks, gridPoint, isInsideGrid, visitCells;
import common.character.sweep : Capsule, sectionCenters;
import common.content.content : fire, keptText, readApi;
import common.edits : BlockRecord, RecordTag;
import common.graph : Graph, NodeId;
import common.material : MaterialSet, families, has, including, isEmpty, joined, materialCount, materialNames, passable, plainSolid, within, without;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.worldgen.palette : oreFor;
import common.perception : CHANNEL_COUNT, Channel, DIALS, Perception, Reveal, effectiveFor, joinedWith, leveled, presets, viewOf;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CHUNK_DIMENSION, CharacterConfig;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.generation : NodeState, Worldgen;
import common.worldgen.horospheres : ChunkPoint, Gravity, Hold, chunkPointOf, ensureGravityAt, ensureGravityKnown, gravityAt, isGravityKnown;
import common.worldgen.lineage : Lineage;
import common.worldgen.spawn : collectChunksNear, findSpawnPosition;
import common.worldgen.structure : SiteFrame, columnPoint, edgeCells, edgeLength, forwarded, moveToLevel, pathBetween, rootSite, sitePlacement, siteToNode, spawnBefore, turnSite;
import common.neighbors : CellHop, hopCell, indexIn, isInside;
import geometry.cube : Cell, DIRECTIONS, Direction, Sign;
import geometry.honeycomb : CORNER_COUNT, Corner, Face, cornerToNode, cubeToNode, mirror, nodeToCorner;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Choices, Material, SightKind, Turn;
import plugins.api.binding : settingsOf;
import plugins.api.content : Happening;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : HAND, IdSet, Insight, Job, Product, Recipe, Reward, Shortfall, Station, Step, Taken, Trigger, Upgrade, canCraft, insights, jobFor, planRecipe, recipes, stationOf, stations, takeIngredients, upgrades;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Section, Stack, fitsIn, isAmong, isSameKind, sectionOf;
import plugins.crafting.items : Item, ItemKind, itemNamed, itemOf, placedBlock, wareItem;
import plugins.game.air : airAround, airBoardScreen, isAirBoard, isUnlit, paceOf;
import plugins.game.needle : isBeacon, needleOf, stepNeedle, trimCompass;
import plugins.game.riding : Ride, stepRide;
import plugins.game.spinning : SpinSetting, isSpinControl, openSpinControl, stepSpins;
import plugins.game.stacking : KeptStack, isStackConsole, stackScreen;
import plugins.game.storage : Chest, clickChestSlot, emptyChest, isContainer, openChest, openedChest;
import plugins.game.dropping : Dropped, stepDropped;
import plugins.game.bindings : Rules;
import plugins.game.clones : Clone, Tape, Taping, Use, bringBack, canTradeWith, cloneInView, cloneIndexOf, collateSpool, noteTool, recordFrame, releaseClones, spoolEditorScreen, startCloneOnSpool, stepClones, stopClonesFrom, sweepClones, writtenSpool;
import plugins.game.config : ClientConfig, pitchSign;
import plugins.game.mining : breakSeconds, miningTiers, toolTiers, unbreakable;
import plugins.game.play : BROKE, CRAFTED, PLACED, Play;
import plugins.game.plugin : NAME;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.conditioning : Conditioning, STRIP_JUMP_SHARE, STRIP_LASTS, STRIP_WORN, conditioningPaces;
import plugins.game.switching : CardState, cardScreen, followCards, isCard;
import plugins.game.tags : Placer, Placing, TAG_CAPACITY, forgetPlacings, keepPlacing, tagOf, tagText;
import plugins.game.chipping : CHIP_SECONDS, chipStep;
import plugins.game.roles : beaconBlock, chiselItem, collatingDeskBlock, lensItem, motionStripItem, spoolEditorBlock, tagReaderItem;
import plugins.game.turning : isSprung, isTurnable, turnedInto, turningTogether;
import plugins.game.holding : keepSprung, releaseUnheld;
import plugins.game.equipment : Power, hasPower, slotGiving;
import plugins.game.craftable : noticeCraftable;
import plugins.game.pipes : PipeWork, breakPipe, keepPipe, stepPipes;
import plugins.game.ranging : takeRange;
import plugins.game.signals : SignalWork, forgetSignalBlock, isKeptWhenSet, isLaidInLines, keepLine, keepSignalBlock, openSignals, opensSignals, restingForm, stepSignals;
import plugins.game.finding : SightVisit;
import plugins.game.found : foundSpool, isFoundSpool;
import plugins.game.guide : Deed, noticeBroke, noticeDeed, noticeMade, noticeOpened, noticePlaced, noticeUsed;
import plugins.game.landing : grantEarned, noticeStanding;
import plugins.game.surveying : MarkSurvey, Progress, Survey, stepSurvey, surveyMark;

enum uint MOST_BODY_SECTIONS = 64;
enum double SIGHTING_REBASE = 1e6;
enum double MOST_DIRECTION_REACH = 30;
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
    recording,
    cloned,
    spooled,
    cloneDeleted,
    worldMissing,
    lacksTool,
    reached,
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
    float floatingBelow;
    float gripReach;
    float jumpHeight;
    float stepHeight;
    float footFriction;
    float skin;
    float radius;
    float height;
    float eyeHeight;
}

CharacterConfig characterOf(BodySettings body) {
    return CharacterConfig(MaterialSet.init, Speed(body.noclipSpeed), Speed(body.flySpeed), Speed(body.walkSpeed), Rate(body.walkResponse), Acceleration(body.steering), Acceleration(body.gravity), AngularSpeed(body.upTurnRate), Ratio(body.leastTurningGravity), Ratio(body.floatingBelow), Length(body.gripReach), Length(body.jumpHeight), Blocks(body.stepHeight), Ratio(body.footFriction), Length(body.skin), Length(body.radius), Length(body.height), Length(body.eyeHeight));
}

enum Length STATION_REACH = Length(0.6f);
enum Length MARK_REACH = Length(0.2f);
enum Ratio LEAST_ZOOM = Ratio(0.08f);
enum Rate ZOOM_RATE = Rate(1.5f);
enum Length ZOOM_REACH = Length(6.0f);
enum Length MOST_GLIDE_REACH = Length(8.0f);
enum Speed GLIDE_SPEED = Speed(2.5f);
enum Length GLIDE_DONE = Length(1e-3f);
enum float GLIDE_BLOCKED = 0.5f;
enum uint MOST_SOUGHT = 729;
enum Length SIGHT_REACH = Length(1.2f);
enum Time SIGHT_REFRESH = Time(0.5f);
enum uint MOST_MARKS = 27;
enum size_t MOST_LEAF_BLOCKS = 81;

Length glideReachIn(float pressure) {
    return lowerOf(ZOOM_REACH * pressure, MOST_GLIDE_REACH);
}

int stepOf(Sign sign) {
    if (sign == Sign.plus) {
        return 1;
    } else {
        return -1;
    }
}

bool isListed(const(Placement)[] spots, Placement wanted) {
    size_t index = 0;
    while (index < spots.length && spots[index] != wanted) {
        index += 1;
    }
    return index < spots.length;
}
struct Held {
    Placement at;
    Material material;
}

enum float FOOTING_PROBE_BLOCKS = 0.5f;
enum float SPUN_FROM_WEIGHT = 0.5f;
enum AngularSpeed TURNSICK_FROM = AngularSpeed(2.6f);
enum Time TURNSICK_FADE = Time(0.35f);
enum Ratio TURNSICK_WARP = Ratio(0.06f);
enum Time TURNSICK_TRAIL = Time(0.12f);
enum float TURNSICK_GONE = 0.02f;
enum float MINING_SPEEDUP = 0.4f;

enum size_t MOST_STATIONS = 32;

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

uint tierOf(Item item) {
    if (item.kind == ItemKind.ware) {
        return toolTiers.ptr[item.ware];
    } else {
        return 0;
    }
}

Item toolInUse(ref const Inventory inventory) {
    Item best = inventory.held();
    foreach (ref stack; inventory.slots[SLOT_COUNT .. $]) {
        if (!stack.isEmpty && tierOf(stack.item) > tierOf(best)) {
            best = stack.item;
        }
    }
    return best;
}

uint tierInUse(ref const Inventory inventory) {
    return tierOf(toolInUse(inventory));
}

Item toolFor(uint tier) {
    uint index = 0;
    while (index < toolTiers.length && toolTiers.ptr[index] != tier) {
        index += 1;
    }
    if (tier > 0 && index < toolTiers.length) {
        return wareItem(index);
    } else {
        return Item.init;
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

Station craftStationOf(ref const Crafting crafting) {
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
    bool function(ref Game game, ref Inventory into, ChunkId chunk, uint cell, Material broken) broke;
    void function(ref Game game, ChunkId chunk, uint cell, Stack placed) placed;
    bool function(ref Game game, Material target) use;
    void function(ref Game game, ref const GraphCastHit hit, Material target) aim;
    void function(ref Game game) upgraded;
    void function(ref const Game game, ref Tape tape) taped;
    bool function(ref Game game, ref const Tape tape, Placer by, uint clone) dosing;
}

__gshared Array!Extension extensions;

uint extend(Extension extension) {
    assert(extensions.length < MOST_GUESTS);
    extensions.append(extension);
    return cast(uint) extensions.length - 1;
}


bool isCatalogued(Item item) {
    return item.kind == ItemKind.ware || (item.kind == ItemKind.block && restingForm(item.block) == item.block);
}

enum AimKind : ubyte {
    nothing,
    block,
    usable,
    readable,
    clone,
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

enum JournalTab : ubyte {
    achievements,
    quests,
    messages,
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
    clones,
    clone,
    senses,
    settings,
    guide,
}

enum MenuStage : ubyte {
    playing,
    opening,
}

enum DialTurn : ubyte {
    down,
    up,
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
    Choices choices;

    bool isSameEntry(WorldPick other) const {
        return index == other.index && kind == other.kind;
    }
}

enum uint MOST_CHOICES = 256;
enum uint DEFAULT_WORLD = 0;

struct StartTitle {
    char[WORLD_NAME_CAPACITY] text;
    ubyte length;
    SightKind kind;

    static StartTitle of(const(char)[] title, SightKind kind) {
        StartTitle made;
        made.length = cast(ubyte) lowerOf(title.length, WORLD_NAME_CAPACITY);
        memcpy(made.text.ptr, title.ptr, made.length);
        made.kind = kind;
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

enum Unfolded : ubyte {
    places,
    otherWorlds,
    scenes,
}

struct WorldMenu {
    Flags!Unfolded unfolded;
    Array!SaveEntry saves;
    Array!StartTitle starts;
    MaybeIndex!uint startAt;
    MaybeIndex!uint current;
    MaybeIndex!uint pickedSave;
    Maybe!WorldPick picked;
    Rules newRules;
    Deleting deleting;
    Saving saving;
    MenuStage stage;
    StructureProblem failure;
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
    pickChoice,
    pickRules,
    pickStart,
    startWorld,
    act,
    cloneSlot,
    chestSlot,
    setting,
    trashSlot,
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
    use,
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
        motion = flown(graph, position, velocity, solid, gravity, dt);
    }
}

ThrownMotion flown(ref const Graph graph, ref Position position, ref Vec3!float velocity, MaterialSet solid, Acceleration gravity, Time dt) {
    uint substeps = higherOf(cast(uint) ceilf(velocity.magnitude * dt.value / THROWN_STEP.value), 1u);
    float each = dt.value / substeps;
    uint step = 0;
    ThrownMotion motion = ThrownMotion.flying;
    while (step < substeps && motion == ThrownMotion.flying) {
        MaybeIndex!uint slot = graph.slotOf(position.node);
        if (!slot.exists) {
            motion = ThrownMotion.gone;
        } else {
            if (graph.isGravityKnown(slot.value)) {
                Gravity pull = graph.gravityAt(position);
                velocity = velocity.minus(pull.up.scaled(pull.strength * gravity.value * each));
            }
            Position next = graph.movedBy(position, velocity.scaled(each));
            SolidProbe probe = SolidProbe(solid);
            visitCells(graph, next, Length(0), probe);
            if (probe.solidCells > 0) {
                motion = ThrownMotion.resting;
            } else {
                position = next;
            }
        }
        step += 1;
    }
    return motion;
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
    uint clone;
    Maybe!BlockSpot spot;
}

enum size_t LABEL_CAPACITY = 48;

struct Label {
    char[LABEL_CAPACITY] text = 0;
    ubyte length;

    const(char)[] slice() const return {
        return text[0 .. length];
    }

    void append(char added) {
        if (length < LABEL_CAPACITY) {
            text[length] = added;
            length += 1;
        }
    }

    void erase() {
        if (length > 0) {
            length -= 1;
            text[length] = 0;
        }
    }
}

struct Mark {
    Position at;
    Label name;
    MarkSurvey survey;
}

enum NameOwner : ubyte {
    mark,
    clone,
    cardMark,
    search,
    program,
}

struct Naming {
    Label text;
    uint id;
    NameOwner owner;
}

struct RecipePlan {
    Shortfall shortfall;
    uint steps;
}

enum Mineable : ubyte {
    yes,
    tooHard,
    never,
}

struct BeaconSighting {
    Vec3!float direction;
    Length distance;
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

struct Turned {
    Angle yaw = Angle(0);
    Angle pitch = Angle(0);
}

struct Game {
    LocalWorld world;
    Pacing pacing;
    Turned turnedAside;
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
    Ratio turnsick = Ratio(0);
    Conditioning conditioning;
    Acceleration cameraVerticalAcceleration;
    Length cameraAltitude;
    Speed cameraVerticalVelocity;
    Array!Thrown thrown;
    Array!Beacon beacons;
    Array!Note notes;
    Array!Note chat;
    Array!uint reached;
    JournalTab journalTab;
    Array!Crafting crafts;
    Array!Job jobs;
    uint lastJob;
    uint lastQueued;
    Array!Mark marks;
    Survey survey;
    Array!SightVisit visits;
    Maybe!Position home;
    MaybeIndex!uint led;
    Dolly dolly;
    Array!Position sought;
    Time soughtAge;
    Array!(Clone*) clones;
    uint lastClone;
    uint shownClone;
    Tape recording;
    Taping taping;
    Item pendingPlaced;
    MaybeIndex!uint pendingTape;
    Use pendingUse;
    Array!Tape tapes;
    Maybe!Naming naming;
    Label search;
    HashMap!(NodeId, Present) explored;
    Aim aim;
    Inventory inventory;
    Inventory aside;
    Stack carried;
    Stack trash;
    Maybe!Mining mining;
    Maybe!Mining chipping;
    uint chipTries;
    Maybe!Beacon[MOST_STATIONS] usedStations;
    ChunkId machine;
    uint machineCell;
    uint machineScreen;
    Array!CardState cardStates;
    Array!KeptStack stacks;
    Array!BlockSpot sprung;
    Array!Chest chests;
    Array!Dropped dropped;
    SignalWork signals;
    PipeWork pipes;
    Array!Placing placings;
    HashMap!(BlockSpot, uint) placingOf;
    Vec3!float compass = Vec3!float(0, 0, -1);
    Vec3!float needlePull = ZERO_VECTOR;
    Time needleAge;
    Readiness compassTrim = Readiness.pending;
    Array!SpinSetting spins;
    Ride ride;
    IdSet owned;
    IdSet noticed;
    IdSet goalsDone;
    Bits beenCraftable;
    uint nextCraftable;
    uint guidePage;
    Maybe!Item guideItem;
    MovementMode mode = MovementMode.walk;
    IdSet seeing;
    Ratio[CHANNEL_COUNT] dialed;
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
        game.character.solid = plainSolid.without(passable);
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
        return yawToward(needleOf(this));
    }

    Length glideReach() const {
        return glideReachIn(airAround(this).pressure);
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
        import client.structures : growthProblem;
        Footing footing = settleStep();
        while (footing == Footing.airborne && !growthProblem(world.graph).isPresent) {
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
            characterState.footing = Footing.grounded;
            characterState.groundNormal = drop.groundNormal;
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
        Point!float local = characterState.position.local.inverse() * floor;
        Vec3!float direction = local.v.spatial();
        float length = direction.magnitude;
        Vec3!float toFloor = ZERO_VECTOR;
        if (length > 0) {
            toFloor = direction.scaled(local.distanceFromOrigin() / length);
        }
        Vec3!float fromFeet = toFloor.plus(characterState.up.scaled(bodyExtent().value));
        return RouteWaypoint(yawToward(toFloor), Length(fromFeet.rejectAlong(characterState.up).magnitude), Length(fromFeet.dot(characterState.up)));
    }

    void placeAt(Position target, Length lift) {
        Vec3!float up = world.graph.ensureGravityAt(target).up;
        Position lifted = world.graph.ensureNormalized(Position(target.node, (target.local * Motion!float.shift(up.scaled(lift.value))).orthonormalized()));
        Gravity there = world.graph.ensureGravityAt(lifted);
        GravityShift shift = characterState.shift;
        if (shift.kind == Shift.held) {
            shift.up = Quaternion.fromVectors(world.graph.ensureGravityAt(characterState.position).up, there.up).rotate(shift.up);
        }
        Vec3!float liftedUp = world.graph.shifted(there, shift, lifted).up;
        characterState = CharacterState(lifted, ZERO_VECTOR, characterState.groundNormal, liftedUp, liftedUp);
        characterState.shift = shift;
        resetView();
        resetCompass();
    }

    void rebuildWorld(Worldgen worldgen) {
        ubyte dimension = world.graph.layout.dimension;
        float tanhReach = world.tanhReach;
        float renderRadius = world.renderRadius;
        uint epoch = world.epoch;
        bringBack(this);
        characterState.shift = GravityShift.init;
        thrown.clear();
        beacons.clear();
        conditioning = Conditioning.init;
        needlePull = ZERO_VECTOR;
        compassTrim = Readiness.pending;
        spins.clear();
        ride = Ride.init;
        cardStates.clear();
        stacks.clear();
        sprung.clear();
        chests.clear();
        dropped.clear();
        signals.clear();
        pipes.clear();
        forgetPlacings(this);
        marks.clear();
        survey.progress = Progress.init;
        visits.clear();
        home = Maybe!Position.init;
        led = MaybeIndex!uint.init;
        releaseClones(this);
        explored.clear();
        usedStations[] = Maybe!Beacon.init;
        closeScreen();
        mining = Maybe!Mining.init;
        dolly = Dolly.init;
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
        goalsDone = IdSet.init;
        beenCraftable.release();
        crafts.clear();
        jobs.clear();
        notes.clear();
        chat.clear();
        reached.clear();
        survey.footnotes.clear();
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
        chat.release();
        reached.release();
        crafts.release();
        jobs.release();
        marks.release();
        survey.footnotes.release();
        visits.release();
        spins.release();
        cardStates.release();
        stacks.release();
        sprung.release();
        chests.release();
        dropped.release();
        signals.release();
        pipes.release();
        beenCraftable.release();
        placings.release();
        placingOf.release();
        sought.release();
        releaseClones(this);
        explored.release();
        worlds.saves.release();
        worlds.starts.release();
        world.release();
    }

    void store(Stack stack) {
        storeInto(inventory, stack);
    }

    void storeInto(ref Inventory into, Stack stack) {
        uint lost = into.gain(stack);
        if (lost > 0) {
            Note made = {kind: NoteKind.inventoryFull, item: stack.item, amount: lost};
            post(made);
        }
    }

    uint miningTierOf(ref const Inventory carrying) const {
        if (rules == Rules.creative) {
            return highestMiningTier();
        } else {
            return tierInUse(carrying);
        }
    }

    uint miningTier() const {
        return miningTierOf(inventory);
    }

    Mineable mineableOf(Material material) const {
        return mineableWith(material, miningTier());
    }

    Mineable mineableWith(Material material, uint tier) const {
        if (rules == Rules.survival && unbreakable.has(material)) {
            return Mineable.never;
        } else if (requiredTierOf(material) <= tier) {
            return Mineable.yes;
        } else {
            return Mineable.tooHard;
        }
    }

    Time breakTimeOf(Material material) const {
        return breakTimeWith(material, miningTier());
    }

    Time breakTimeWith(Material material, uint tier) const {
        if (rules == Rules.creative) {
            return CREATIVE_BREAK;
        } else {
            Time unhurried = Time(breakSeconds.ptr[material.id]) / (1 + MINING_SPEEDUP * tier);
            if (isSpun()) {
                return unhurried * conditioning.miningSlowing(characterState.pull.magnitude);
            } else {
                return unhurried;
            }
        }
    }

    Position underFoot() const {
        return underFootOf(characterState);
    }

    Position underFootOf(ref const CharacterState body) const {
        return world.graph.movedBy(body.position, body.up.scaled(-(bodyExtent() + blockLength() * FOOTING_PROBE_BLOCKS).value));
    }

    float footingPace() const {
        Maybe!BlockSpot spot = spotAt(this, underFoot());
        if (spot.exists) {
            return higherOf(conditioningPaces.ptr[materialAt(spot.value.chunk, spot.value.cell).value.id], 1.0f);
        } else {
            return 1;
        }
    }

    bool wearStrip() {
        if (inventory.held() != motionStripItem) {
            return false;
        } else {
            inventory.spendHeld();
            conditioning.stripLeft = STRIP_LASTS;
            turnsick = Ratio(0);
            Note made = {kind: NoteKind.told, label: STRIP_WORN};
            post(made);
            return true;
        }
    }

    void condition(Time dt) {
        conditioning.wearOff(dt);
        if (isSpun()) {
            conditioning.build(characterState.pull.magnitude, footingPace(), dt);
        } else {
            conditioning.decay(dt);
        }
    }

    Ratio miningShare() const {
        if (mining.exists) {
            return Ratio(lowerOf((mining.value.spent / breakTimeOf(aim.material)).value, 1.0f));
        } else if (chipping.exists) {
            return Ratio(lowerOf((chipping.value.spent / CHIP_SECONDS).value, 1.0f));
        } else {
            return Ratio(0);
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
                Note made = {kind: NoteKind.needsTier, material: target.value, item: toolFor(requiredTierOf(target.value))};
                post(made);
            }
        }
    }

    void learn(Insight insight) {
        if (!noticed.has(insight.id)) {
            noticed.set(insight.id);
            Note made = {kind: NoteKind.learned, label: insights()[insight.id].title};
            post(made);
            if (insights()[insight.id].earns.exists) {
                grantEarned(this, insights()[insight.id].earns.value);
            }
        }
    }

    bool hasStation(Station station) const {
        return station == HAND || rules == Rules.creative || keptStation(station).exists;
    }

    IdSet usableStations() const {
        IdSet usable;
        foreach (index; 0 .. cast(uint) stations().length) {
            if (hasStation(Station(cast(ubyte) index))) {
                usable.set(index);
            }
        }
        return usable;
    }

    RecipePlan planOf(uint recipe) const {
        Inventory stock = inventory;
        Array!uint plan;
        IdSet usable = usableStations();
        Shortfall shortfall = planRecipe(stock, recipe, 1, plan, 0, usable);
        RecipePlan made = RecipePlan(shortfall, cast(uint) plan.length);
        plan.release();
        return made;
    }

    bool hasOrQueued(Upgrade upgrade) const {
        uint index = 0;
        while (index < crafts.length && !(crafts.ptr[index].kind == CraftKind.recipe && recipes()[crafts.ptr[index].index].made.product == Product.upgrade && recipes()[crafts.ptr[index].index].made.upgrade == upgrade)) {
            index += 1;
        }
        return owned.has(upgrade.id) || index < crafts.length;
    }

    bool isRepeatedUpgrade(uint recipe) const {
        return recipes()[recipe].made.product == Product.upgrade && hasOrQueued(recipes()[recipe].made.upgrade);
    }

    bool craft(uint recipe) {
        Inventory stock = inventory;
        Array!uint plan;
        IdSet usable = usableStations();
        Shortfall shortfall = planRecipe(stock, recipe, 1, plan, 0, usable);
        bool queued = !isRepeatedUpgrade(recipe) && shortfall.count == 0;
        if (isRepeatedUpgrade(recipe)) {
            Note made = {kind: NoteKind.upgradeQueued, label: upgrades()[recipes()[recipe].made.upgrade.id].title};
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

    Maybe!Beacon keptStation(Station station) const {
        if (!usedStations[station.id].exists) {
            return Maybe!Beacon.init;
        } else {
            Beacon spot = usedStations[station.id].value;
            Maybe!Material there = materialAt(spot.chunk, spot.cell);
            if (there.exists && there.value != stations()[station.id].block) {
                return Maybe!Beacon.init;
            } else {
                return Maybe!Beacon.of(spot);
            }
        }
    }

    bool isNearStation(Station station) const {
        Maybe!Beacon spot = keptStation(station);
        return spot.exists && materialAt(spot.value.chunk, spot.value.cell).exists && !(sightingOf(spot.value).distance > STATION_REACH);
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

    bool isBodyIn(MaterialSet blocks) const {
        Maybe!BlockSpot spot = spotAt(this, characterState.position);
        if (!spot.exists) {
            return false;
        } else {
            Maybe!Material there = materialAt(spot.value.chunk, spot.value.cell);
            return there.exists && blocks.has(there.value);
        }
    }

    bool isPlaceReady(ref const Crafting crafting) const {
        final switch (crafting.kind) {
            case CraftKind.recipe:
                MaterialSet within = recipes()[crafting.index].within;
                return within.isEmpty || rules == Rules.creative || isBodyIn(within);
            case CraftKind.work:
                return true;
        }
    }

    bool isWorkable(ref const Crafting crafting) const {
        return isStationReady(craftStationOf(crafting)) && isPlaceReady(crafting) && !isUnlit(this, craftStationOf(crafting)) && (crafting.started == Readiness.ready || canStart(crafting));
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
        noticeWorking(craftStationOf(crafting));
        final switch (crafting.kind) {
            case CraftKind.recipe:
                const(Recipe)* recipe = &recipes()[crafting.index];
                noticeMade(this, recipe.made.item);
                final switch (crafting.step) {
                    case Step.feeding:
                        jobs.ptr[jobIndexOf(crafting.job)].held.gain(Stack(recipe.made.item, recipe.yield));
                        break;
                    case Step.last:
                        grant(recipe.made, recipe.yield);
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

    void grant(Reward reward, uint count) {
        final switch (reward.product) {
            case Product.item:
                store(Stack(reward.item, count));
                Note made = {kind: NoteKind.crafted, item: reward.item, amount: count};
                post(made);
                break;
            case Product.upgrade:
                if (!owned.has(reward.upgrade.id)) {
                    owned.set(reward.upgrade.id);
                    foreach (ref extension; extensions.slice()) {
                        extension.upgraded(this);
                    }
                    Note granted = {kind: NoteKind.upgraded, label: upgrades()[reward.upgrade.id].title};
                    post(granted);
                }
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
            float pace = paceOf(this, craftStationOf(*crafting));
            Time needed = crafting.left / pace;
            Time spent = lowerOf(unspent, needed);
            if (spent < needed) {
                crafting.left = crafting.left - spent * pace;
            } else {
                crafting.left = Time(0);
            }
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

    bool turnBundleAt(Maybe!UiAction under, Cycle direction) {
        if (under.exists && under.value.kind == UiKind.slot && inventory.slots[under.value.index].isBundle) {
            inventory.slots[under.value.index].turn(direction);
            return true;
        } else if (under.exists && under.value.kind == UiKind.cloneSlot && tradingClone().exists && clones.ptr[tradingClone().value].inventory.slots[under.value.index].isBundle) {
            clones.ptr[tradingClone().value].inventory.slots[under.value.index].turn(direction);
            return true;
        } else {
            return false;
        }
    }

    void turnHeldBundle() {
        if (!carried.isEmpty) {
            carried.turn(Cycle.ahead);
        } else {
            inventory.slots[inventory.selected].turn(Cycle.ahead);
        }
    }

    void clickSlot(uint slot, Click click) {
        MaybeIndex!uint trading = tradingClone();
        MaybeIndex!uint chest = openedChest(this);
        if (click == Click.quick && trading.exists) {
            moveStack(inventory.slots[slot], clones.ptr[trading.value].inventory);
        } else if (click == Click.quick && chest.exists) {
            moveStack(inventory.slots[slot], chests.ptr[chest.value].held);
        } else {
            clickStack(inventory.slots[slot], slot, click);
        }
    }

    void clickCloneSlot(uint slot, Click click) {
        MaybeIndex!uint trading = tradingClone();
        if (!trading.exists) {
            return;
        } else if (click == Click.quick) {
            moveStack(clones.ptr[trading.value].inventory.slots[slot], inventory);
        } else {
            clickStack(clones.ptr[trading.value].inventory.slots[slot], slot, click);
        }
    }

    void clickTrash(Click click) {
        if (click == Click.quick) {
            moveStack(trash, inventory);
        } else {
            clickStack(trash, 0, click);
        }
    }

    MaybeIndex!uint tradingClone() const {
        MaybeIndex!uint shown = cloneIndexOf(this, shownClone);
        if (screen == Screen.clone && shown.exists && canTradeWith(this, *clones.ptr[shown.value])) {
            return shown;
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void moveStack(ref Stack from, ref Inventory into) {
        Stack moving = from;
        from = Stack.init;
        into.receive(moving);
        from = moving;
    }

    void openClone(uint id) {
        openScreen(Screen.clone);
        shownClone = id;
    }

    void clickEquipment(ref Stack clicked, uint slot, Click click) {
        final switch (click) {
            case Click.primary:
            case Click.secondary:
                if (carried.isEmpty) {
                    carried = clicked;
                    clicked = Stack.init;
                } else if (fitsIn(carried.item, slot) && clicked.isEmpty) {
                    clicked = carried.draw(1);
                } else if (fitsIn(carried.item, slot) && carried.count == 1) {
                    Stack swapped = clicked;
                    clicked = carried;
                    carried = swapped;
                }
                break;
            case Click.quick:
                Stack moving = clicked;
                clicked = Stack.init;
                inventory.pourWithin(0, SLOT_COUNT, moving);
                clicked = moving;
                break;
        }
    }

    void clickStack(ref Stack clicked, uint slot, Click click) {
        Stack* stack = &clicked;
        if (slot >= SLOT_COUNT) {
            clickEquipment(clicked, slot, click);
            return;
        }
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
                    carried = stack.drawTop();
                } else if (!carried.isEmpty) {
                    Stack one = carried.draw(1);
                    one.pourInto(*stack);
                    one.pourInto(carried);
                }
                break;
            case Click.quick:
                if (!stack.isEmpty) {
                    inventory.equip(*stack);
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

    void pickBlock() {
        Maybe!Material target = world.targetMaterial();
        if (target.exists && target.value != Material.none) {
            Stack picked = Stack(itemOf(restingForm(target.value)), STACK_LIMIT);
            uint slot = 0;
            while (slot < HOTBAR_SLOTS && !(inventory.slots[slot].count > 0 && inventory.slots[slot].isSameKind(picked))) {
                slot += 1;
            }
            if (slot == HOTBAR_SLOTS) {
                slot = 0;
                while (slot < HOTBAR_SLOTS && !inventory.slots[slot].isEmpty) {
                    slot += 1;
                }
                if (slot == HOTBAR_SLOTS) {
                    slot = inventory.selected;
                }
                Stack displaced = inventory.slots[slot];
                inventory.slots[slot] = picked;
                inventory.pourWithin(HOTBAR_SLOTS, SLOT_COUNT, displaced);
                if (!displaced.isEmpty) {
                    Note made = {kind: NoteKind.inventoryFull, item: displaced.item, amount: displaced.count};
                    post(made);
                }
            }
            inventory.select(slot);
        }
    }

    void turnAside(Angle yaw, Angle pitch) {
        look(yaw, pitch);
        turnedAside = Turned(turnedAside.yaw + yaw, turnedAside.pitch + pitch);
    }

    void openScreen(Screen chosen) {
        closeScreen();
        screen = chosen;
        noticeOpened(this, chosen);
        sheet = 0;
        worlds.pickedSave = MaybeIndex!uint.init;
        worlds.picked = Maybe!WorldPick.init;
        worlds.startAt = MaybeIndex!uint.init;
        worlds.newRules = rules;
        worlds.deleting = Deleting.idle;
        worlds.unfolded = Flags!Unfolded.init;
        mining = Maybe!Mining.init;
        if (chosen == Screen.newWorld) {
            worlds.picked = Maybe!WorldPick.of(WorldPick(DEFAULT_WORLD, PickKind.world));
            listStarts(DEFAULT_WORLD);
        }
    }

    void toggle(Screen chosen) {
        if (screen == Screen.none) {
            openScreen(chosen);
        } else {
            leaveScreen();
        }
    }

    bool isOutsideWorld() const {
        return worlds.stage == MenuStage.opening;
    }

    void leaveScreen() {
        if (!isOutsideWorld()) {
            closeScreen();
        } else if (screen != Screen.menu) {
            openScreen(Screen.menu);
        }
    }

    void closeScreen() {
        if (!carried.isEmpty) {
            store(carried);
            carried = Stack.init;
        }
        trash = Stack.init;
        naming = Maybe!Naming.init;
        screen = Screen.none;
    }

    void startNaming(NameOwner owner, uint id, Label current) {
        naming = Maybe!Naming.of(Naming(current, id, owner));
    }

    void finishNaming() {
        Naming done = naming.value;
        final switch (done.owner) {
            case NameOwner.mark:
                if (done.id < marks.length) {
                    marks.ptr[done.id].name = done.text;
                }
                break;
            case NameOwner.clone:
                MaybeIndex!uint found = cloneIndexOf(this, done.id);
                if (found.exists) {
                    clones.ptr[found.value].name = done.text;
                }
                break;
            case NameOwner.cardMark:
                if (done.id < cardStates.length) {
                    cardStates.ptr[done.id].mark = done.text;
                }
                break;
            case NameOwner.search:
                search = done.text;
                break;
            case NameOwner.program:
                keepLine(this, done.id, done.text);
                break;
        }
        naming = Maybe!Naming.init;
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
        chat.append(stamped);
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

    void noticeConfirming(uint family) {
        foreach (index, ref rule; insights()) {
            if (rule.trigger == Trigger.confirmed && rule.family == family) {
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

    void collectBroken(ref Inventory into, ChunkId chunk, uint cell, Material broken) {
        uint yielded = 0;
        foreach (ref extension; extensions.slice()) {
            if (extension.broke(this, into, chunk, cell, broken)) {
                yielded += 1;
            }
        }
        BlockRecord* record = world.graph.edits.recordAt(chunk, cell);
        if (yielded == 0 && record !is null && record.tag == SPOOL_RECORD) {
            storeInto(into, writtenSpool(cast(uint) record.lineage.seeds[0]));
            world.graph.edits.dropRecord(chunk, cell);
            stopClonesFrom(this, chunk, cell);
        } else if (yielded == 0 && isFoundSpool(this, BlockSpot(chunk, cell), broken)) {
            storeInto(into, foundSpool(this, BlockSpot(chunk, cell)));
        } else if (yielded == 0) {
            storeInto(into, Stack(itemOf(restingForm(broken)), 1));
        }
        breakPipe(this, into, BlockSpot(chunk, cell));
        forgetSignalBlock(this, BlockSpot(chunk, cell));
        noticeBreaking(broken);
        noticeBroke(this, broken);
        happen(BROKE, materialNames.ptr[broken.id]);
        if (broken == beaconBlock) {
            removeBeacon(chunk, cell);
        }
        if (isContainer(broken)) {
            emptyChest(this, into, BlockSpot(chunk, cell));
        }
    }

    bool readTag(BlockSpot at) {
        if (inventory.held().kind != ItemKind.nothing || !inventory.isWearing(tagReaderItem)) {
            return false;
        } else {
            char[TAG_CAPACITY] buffer;
            write(0, tagText(tagOf(this, at), buffer[]));
            noticeDeed(this, Deed.tagged);
            return true;
        }
    }

    void settlePlaced(Stack kind, Material held, Placement spot, Placer by) {
        uint cell = cast(uint) cellIndex(world.graph.layout.dimension, spot.coords.x, spot.coords.y, spot.coords.z);
        keepPlacing(this, BlockSpot(spot.chunk, cell), by);
        if (kind.tape.exists) {
            Lineage written;
            written.seeds[0] = kind.tape.value;
            world.graph.edits.keepRecord(spot.chunk, BlockRecord(written, time, cell, SPOOL_RECORD));
            startCloneOnSpool(this, kind.tape.value, spot.chunk, spot.coords, by);
        }
        if (isKeptWhenSet(held)) {
            keepSignalBlock(this, BlockSpot(spot.chunk, cell), held);
        }
        keepPipe(this, BlockSpot(spot.chunk, cell), held);
        if (held == beaconBlock) {
            addBeacon(spot.chunk, cell);
        }
        foreach (ref extension; extensions.slice()) {
            extension.placed(this, spot.chunk, cell, kind);
        }
        noticePlaced(this, held);
        happen(PLACED, materialNames.ptr[held.id]);
    }

    bool breakBlock() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material broken = world.targetMaterial();
        bool done = world.breakBlock();
        if (done) {
            Cell coords = hit.value.voxelCoords;
            uint cell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
            if (tierInUse(inventory) > 0) {
                noteTool(this, toolInUse(inventory));
            }
            collectBroken(inventory, hit.value.chunk, cell, broken.value);
            sweepClones(this);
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
            BlockSpot spot = BlockSpot(hit.value.chunk, cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z));
            aim.spot = Maybe!BlockSpot.of(spot);
            if (isUsable(target.value)) {
                aim.kind = AimKind.usable;
            } else if (rumorAt(target.value, spot.chunk, spot.cell).exists) {
                aim.kind = AimKind.readable;
            }
            foreach (ref extension; extensions.slice()) {
                extension.aim(this, hit.value, target.value);
            }
        }
        MaybeIndex!uint seen = aimedClone();
        if (seen.exists) {
            aim = Aim(aim.material, AimKind.clone, seen.value);
        }
    }

    MaybeIndex!uint aimedClone() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        float nearest = world.tanhReach;
        if (hit.exists) {
            nearest = hit.value.tanhDistance;
        }
        return cloneInView(this, nearest);
    }

    bool interact() {
        MaybeIndex!uint seen = aimedClone();
        if (seen.exists) {
            openClone(seen.value);
            return true;
        }
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material target = world.targetMaterial();
        uint used = 0;
        if (target.exists) {
            Cell coords = hit.value.voxelCoords;
            machine = hit.value.chunk;
            machineCell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
            MaybeIndex!uint usable = usableOf(target.value);
            Material inHand = placedBlock(inventory.held());
            if (isLaidInLines(target.value) && inHand != Material.none && isLaidInLines(inHand)) {
                return placeBlock();
            } else if (usable.exists) {
                USABLES[usable.value].use(this);
                noticeUsed(this, target.value);
                used += 1;
            } else if (turn(machine, coords, target.value)) {
                pendingUse = Use.used;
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
        if (used > 0 || wearStrip() || takeRange(this) || (target.exists && readTag(BlockSpot(machine, machineCell)))) {
            return true;
        } else {
            return placeBlock();
        }
    }

    bool turn(ChunkId chunk, Cell coords, Material target) {
        if (!isTurnable(target)) {
            return false;
        } else {
            Material into = turnedInto.ptr[target.id];
            Array!Placement leaf;
            leaf.append(Placement(chunk, coords));
            if (turningTogether.has(target)) {
                gatherLeaf(leaf, target);
            }
            bool turned = !(character.solid.has(into) && isBodyInAny(leaf.slice()));
            foreach (spot; leaf.slice()) {
                if (turned) {
                    turned = world.setVoxel(spot.chunk, spot.coords, into);
                }
            }
            leaf.release();
            if (turned) {
                BlockSpot spot = BlockSpot(chunk, cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z));
                if (isSprung(into)) {
                    keepSprung(this, spot);
                }
                followCards(this, spot);
            }
            return turned;
        }
    }

    bool isBodyInAny(const(Placement)[] spots) const {
        size_t index = 0;
        while (index < spots.length && !isBodyOverlapping(ChunkSlot(world.graph.slotOf(spots[index].chunk.node).value, spots[index].chunk.corner), spots[index])) {
            index += 1;
        }
        return index < spots.length;
    }

    void gatherLeaf(ref Array!Placement leaf, Material material) {
        size_t next = 0;
        while (next < leaf.length) {
            Placement from = leaf.ptr[next];
            next += 1;
            foreach (direction; DIRECTIONS) {
                Maybe!Held beside = heldBeside(from, direction);
                if (leaf.length < MOST_LEAF_BLOCKS && beside.exists && beside.value.material == material && !leaf.slice().isListed(beside.value.at)) {
                    leaf.append(beside.value.at);
                }
            }
        }
    }

    Maybe!Held heldBeside(Placement from, Direction direction) const {
        ubyte dimension = world.graph.layout.dimension;
        ChunkSlot slot = ChunkSlot(world.graph.slotOf(from.chunk.node).value, from.chunk.corner);
        Vec3!int cell = Vec3!int(from.coords.x, from.coords.y, from.coords.z);
        cell[direction.axis] += stepOf(direction.sign);
        CellHop reached = CellHop(Maybe!ChunkSlot.of(slot), cell, ChunkState.populated);
        if (!isInside(dimension, cell)) {
            reached = world.graph.hopCell(slot, cell, direction.axis);
        }
        if (reached.chunk.exists && reached.isPopulated()) {
            Placement at = Placement(ChunkId(world.graph.idAt(reached.chunk.value.slot), reached.chunk.value.corner), Cell(cast(ubyte) reached.cell.x, cast(ubyte) reached.cell.y, cast(ubyte) reached.cell.z));
            return Maybe!Held.of(Held(at, world.graph.chunks.at(reached.chunk.value).voxels.at(indexIn(dimension, reached.cell))));
        } else {
            return Maybe!Held.init;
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

    void listStarts(uint world) {
        worlds.starts.clear();
        worlds.startAt = MaybeIndex!uint.init;
        Graph scratch = Graph.make(this.world.graph.layout.dimension, worldgenAt(world));
        StructureProblem problem = placeWorldStructure(scratch);
        if (!problem.isPresent) {
            foreach (index; 0 .. sightCount(scratch)) {
                worlds.starts.append(StartTitle.of(sightAt(scratch, index).title, sightAt(scratch, index).kind));
            }
        }
        scratch.release();
    }

    void apply(UiAction action, Click click) {
        final switch (action.kind) {
            case UiKind.slot:
                clickSlot(action.index, click);
                break;
            case UiKind.cloneSlot:
                clickCloneSlot(action.index, click);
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
                leaveScreen();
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
                listStarts(action.index);
                break;
            case UiKind.pickStart:
                worlds.startAt = MaybeIndex!uint.init;
                if (action.index > 0) {
                    worlds.startAt = MaybeIndex!uint.of(action.index - 1);
                }
                break;
            case UiKind.pickScene:
                worlds.picked = Maybe!WorldPick.of(WorldPick(action.index, PickKind.scene));
                worlds.startAt = MaybeIndex!uint.init;
                break;
            case UiKind.pickChoice:
                worlds.picked.value.choices.picked[action.index / MOST_CHOICES] = cast(ubyte)(action.index % MOST_CHOICES);
                break;
            case UiKind.pickRules:
                worlds.newRules = cast(Rules) action.index;
                if (worlds.newRules == Rules.survival && worlds.picked.exists && worlds.picked.value.kind == PickKind.scene) {
                    worlds.picked = Maybe!WorldPick.init;
                }
                break;
            case UiKind.chestSlot:
                clickChestSlot(this, action.index, click);
                break;
            case UiKind.trashSlot:
                clickTrash(click);
                break;
            case UiKind.setting:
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

    Point!float blockCenter(ChunkId chunk, uint cell) const {
        ubyte dimension = world.graph.layout.dimension;
        Vec3!float cube = world.graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
        return (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
    }

    BeaconSighting sightingOf(Beacon beacon) const {
        return sightingAcross(world.graph.slotOf(beacon.chunk.node).value, blockCenter(beacon.chunk, beacon.cell));
    }

    BeaconSighting sightingOfPlace(Position place) const {
        return sightingAcross(world.graph.slotOf(place.node).value, place.local * Point!float.origin());
    }

    BeaconSighting sightingAcross(uint slot, Point!float inNode) const {
        uint bodySlot = world.graph.slotOf(characterState.position.node).value;
        Array!Face path = world.graph.ownView.pathBetween(slot, bodySlot);
        Vec4!double carried = inNode.v.as!double();
        double grown = 0;
        foreach_reverse (side; path.slice()) {
            carried = side.mirror.as!double() * carried;
            if (carried.c[3] > SIGHTING_REBASE) {
                grown += log(carried.c[3]);
                carried = carried / carried.c[3];
            }
        }
        path.release();
        Vec4!double inBody = characterState.position.local.inverse().as!double() * carried;
        double across = sqrt(inBody.c[0] * inBody.c[0] + inBody.c[1] * inBody.c[1] + inBody.c[2] * inBody.c[2]);
        double distance = asinh(across);
        if (grown > 0) {
            distance = log(2 * inBody.c[3]) + grown;
        }
        Vec3!float direction = ZERO_VECTOR;
        if (across > 0) {
            double reach = sinh(lowerOf(distance, MOST_DIRECTION_REACH));
            direction = Vec3!float(cast(float)(inBody.c[0] / across * reach), cast(float)(inBody.c[1] / across * reach), cast(float)(inBody.c[2] / across * reach));
        }
        return BeaconSighting(direction, Length(cast(float) distance));
    }

    Maybe!Position placeOf(uint index) const {
        if (index == 0) {
            return home;
        } else {
            return Maybe!Position.of(marks.ptr[index - 1].at);
        }
    }

    Maybe!Position ledTo() const {
        if (led.exists) {
            return placeOf(led.value);
        } else {
            return Maybe!Position.init;
        }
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
        while (index < marks.length && sightingOfPlace(marks.ptr[index].at).distance > reach) {
            index += 1;
        }
        if (index < marks.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void removeMark(uint index) {
        world.graph.unreference(world.graph.slotOf(marks.ptr[index].at.node).value);
        foreach (later; index + 1 .. marks.length) {
            marks.ptr[later - 1] = marks.ptr[later];
        }
        marks.length -= 1;
        if (led == MaybeIndex!uint.of(index + 1)) {
            led = MaybeIndex!uint.init;
        } else if (led.exists && led.value > index + 1) {
            led = MaybeIndex!uint.of(led.value - 1);
        }
        naming = Maybe!Naming.init;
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
            marks.append(Mark(here));
            Note made = {kind: NoteKind.marked, amount: marks.length};
            post(made);
            surveyMark(this);
        } else {
            Note made = {kind: NoteKind.marksFull, amount: MOST_MARKS};
            post(made);
        }
    }

    void leadToNextMark() {
        if (!led.exists) {
            leadTo(MaybeIndex!uint.of(0));
        } else if (led.value < marks.length) {
            leadTo(MaybeIndex!uint.of(led.value + 1));
        } else {
            leadTo(MaybeIndex!uint.init);
        }
    }

    void leadTo(MaybeIndex!uint place) {
        led = place;
        Note made = {kind: NoteKind.leading};
        if (place.exists) {
            made.amount = place.value;
            made.code = 1;
        }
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
                pendingPlaced = stack.item;
                pendingTape = stack.tape;
                settlePlaced(stack, held, placement.value, Placer.init);
            }
            return done;
        } else {
            return false;
        }
    }

    bool isBodyOverlapping(ChunkSlot slot, Placement placement) const {
        return isOverlapping(characterState, character, slot, placement);
    }

    bool isOverlapping(ref const CharacterState state, ref const CharacterConfig body, ChunkSlot slot, Placement placement) const {
        Vec3!float[MOST_BODY_SECTIONS] storage;
        Capsule capsule = Capsule(state.up, body.radius.value, body.halfHeight.value, body.skin.value);
        CellOverlap overlap = CellOverlap(sectionCenters(capsule, ZERO_VECTOR, storage[]), slot, placement.coords, body.radius.value);
        visitCells(world.graph, state.position, regionReach(body), overlap);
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
        float sick = turnsick.value * comfort.value;
        world.view.warp.strength += TURNSICK_WARP.value * sick;
        world.view.afterimageTime = world.view.afterimageTime + TURNSICK_TRAIL * sick;
    }

    bool isSpun() const {
        import common.worldgen.blueprint : Spin;
        return characterState.hold == Hold.declared && characterState.spin == Spin.spinning && !(characterState.pull.magnitude < SPUN_FROM_WEIGHT);
    }

    void feelTurn(Angle yaw, Angle pitch, Time dt) {
        turnsick = Ratio(turnsick.value * expf(-(dt / TURNSICK_FADE).value));
        if (turnsick.value < TURNSICK_GONE) {
            turnsick = Ratio(0);
        }
        if (isSpun() && !conditioning.isStripWorn() && sqrtf(yaw.value * yaw.value + pitch.value * pitch.value) > TURNSICK_FROM.value * dt.value) {
            turnsick = Ratio(1 - conditioning.at(characterState.pull.magnitude));
        }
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

    void seekOres(Time dt) {
        if (!(world.view.oreSight.strength > 0)) {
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

    bool hasGlider(ref const Inventory carrying) const {
        return rules == Rules.creative || hasPower(carrying, Power.glides);
    }

    bool canGlide() const {
        return hasGlider(inventory);
    }

    void zoomWith(Flags!Key held, Time dt) {
        final switch (dolly.stage) {
            case DollyStage.idle:
                if (held.has(Key.zoom) && canGlide() && taping == Taping.idle) {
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
        Maybe!GraphCastHit hit = world.castViewRay(tanhf(glideReach().value));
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
        gliding.upTurnRate = AngularSpeed(0);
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
        Perception felt;
        foreach (index, ref preset; presets.slice()) {
            if (seeing.has(cast(uint) index)) {
                felt = felt.joinedWith(preset.perception);
            }
        }
        foreach (ref extension; extensions.slice()) {
            felt = extension.feel(this, felt);
        }
        foreach (channel, ref level; felt.level) {
            level = level + dialed[channel];
        }
        return felt;
    }

    void dial(Channel channel, DialTurn turned) {
        float step = DIALS[channel].step;
        final switch (turned) {
            case DialTurn.down:
                dialed[channel] = Ratio(higherOf(dialed[channel].value - step, DIALS[channel].least));
                break;
            case DialTurn.up:
                dialed[channel] = Ratio(lowerOf(dialed[channel].value + step, DIALS[channel].most));
                break;
        }
        if (fabsf(dialed[channel].value) < step / 2) {
            dialed[channel] = Ratio(0);
        }
        feelAgain();
    }

    void undial(Channel channel) {
        dialed[channel] = Ratio(0);
        feelAgain();
    }

    void undialAll() {
        dialed[] = Ratio(0);
        feelAgain();
    }

    void feelAgain() {
        perception = sensed();
        settleReveal();
        updateView();
    }

    void perceive(uint chosen) {
        seeing = IdSet.init;
        if (chosen != 0) {
            seeing.set(chosen);
        }
        feelAgain();
    }

    void toggleSense(uint chosen) {
        if (chosen == 0) {
            seeing = IdSet.init;
        } else {
            seeing.flip(chosen);
        }
        feelAgain();
    }

    bool isSeeing(uint chosen) const {
        if (chosen == 0) {
            return seeing == IdSet.init;
        } else {
            return seeing.has(chosen);
        }
    }

    void nextPreset() {
        uint last = cast(uint) presets.length - 1;
        while (last > 0 && !seeing.has(last)) {
            last -= 1;
        }
        perceive(cast(uint)((last + 1) % presets.length));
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
        } else {
            worlds.stage = MenuStage.playing;
        }
        stepSpins(this);
        feelTurn(input.yaw, input.pitch, dt);
        look(input.yaw, input.pitch);
        recordFrame(this, input.yaw + turnedAside.yaw, input.pitch + turnedAside.pitch, input.held, dt);
        turnedAside = Turned.init;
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
        if (conditioning.isStripWorn()) {
            effective.jumpHeight = effective.jumpHeight * STRIP_JUMP_SHARE;
        }
        Stepped stepped;
        if (dolly.stage == DollyStage.gliding) {
            stepped = glide(effective, dt);
        } else {
            stepped = runCharacter(effective, characterInput(moveX, moveY, moveZ, jumpFrom(input.held)), dt);
            zoomWith(input.held, dt);
        }
        MaybeIndex!uint kicking = slotGiving(inventory, Power.kicks);
        if (stepped.kicks > 0 && kicking.exists) {
            noteTool(this, inventory.slots[kicking.value].item);
        }
        lastHeld = input.held;
        traveled = traveled + stepped.traveled;
        stepRide(this, input.held, dt);
        world.graph.ensureGravityKnown(characterState.position);
        stepNeedle(this, dt);
        markExplored();
        noticeStanding(this);
        stepSurvey(this);
        condition(dt);
        altitude = ensureAltitude();
        compass = Quaternion.fromVectors(camera.viewUp, characterState.up).rotate(compass);
        followBody();
        levelCompass();
        updateView();
        stepThrown(dt);
        stepDropped(this, dt);
        stepSignals(this, dt);
        stepPipes(this, dt);
        noticeCraftable(this);
        stepClones(this);
        releaseUnheld(this, input.held);
        seekOres(dt);
        updateAim();
        if (input.held.has(Key.mine)) {
            mine(dt);
        } else {
            mining = Maybe!Mining.init;
        }
        Maybe!GraphCastHit chipped = world.castCenterRay();
        if (input.held.has(Key.use) && inventory.held() == chiselItem && chipped.exists) {
            chipStep(this, inventory, chipping, chipped.value.chunk, chipped.value.voxelCoords, dt);
            if (chipping.exists) {
                noteTool(this, chiselItem);
            }
            if (pendingUse == Use.none) {
                pendingUse = Use.chipping;
            }
        } else {
            chipping = Maybe!Mining.init;
        }
        advanceCrafting(dt);
        world.approachFogColor(dt.value);
        trackCameraAcceleration(altitude + camera.eyeOffset, dt);
        if (supply == ChunkSupply.streamed) {
            world.update(pacing);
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
            return runGenerating(characterState, config, input, dt);
        } else {
            return characterState.runStep(config, world.graph, input, dt);
        }
    }

    Stepped runBody(ref CharacterState body, ref const CharacterConfig config, CharacterInput input, Time dt) {
        if (supply == ChunkSupply.onDemand) {
            return runGenerating(body, config, input, dt);
        } else {
            CharacterState trial = body;
            Stepped stepped = trial.runStep(config, world.graph, input, dt);
            if (!stepped.isStalled) {
                body = trial;
            }
            return stepped;
        }
    }

    Stepped runGenerating(ref CharacterState body, ref const CharacterConfig config, CharacterInput input, Time dt) {
        generateAroundBody(body.position, regionReach(config));
        CharacterState trial = body;
        Stepped stepped = trial.runStep(config, world.graph, input, dt);
        while (stepped.isStalled) {
            generateAroundBody(trial.position, regionReach(config));
            trial = body;
            stepped = trial.runStep(config, world.graph, input, dt);
        }
        body = trial;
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
            return CharacterInput(levelMove(moveX, moveZ), mode, jump, moveY, kickOf(inventory));
        }
    }

    Kick kickOf(ref const Inventory carrying) const {
        if (rules == Rules.creative || hasPower(carrying, Power.kicks)) {
            return Kick.able;
        } else {
            return Kick.unable;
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

struct Usable {
    bool function(Material material) matches;
    void function(ref Game game) use;
    string verb;
}

bool isSpoolEditor(Material material) {
    return material == spoolEditorBlock;
}

bool isCollatingDesk(Material material) {
    return material == collatingDeskBlock;
}

void openSpoolEditor(ref Game game) {
    game.openMachine(spoolEditorScreen);
}

void openCard(ref Game game) {
    game.openMachine(cardScreen);
}

void openAirBoard(ref Game game) {
    game.openMachine(airBoardScreen);
}

void openStackConsole(ref Game game) {
    game.openMachine(stackScreen);
}

void collating(ref Game game) {
    collateSpool(game);
}

bool isStationBlock(Material material) {
    return stationOf(material).exists;
}

void useStation(ref Game game) {
    game.workstation = stationOf(game.materialAt(game.machine, game.machineCell).value).value;
    game.usedStations[game.workstation.id] = Maybe!Beacon.of(Beacon(game.machine, game.machineCell));
    game.openScreen(Screen.station);
}

immutable Usable[10] USABLES = [
    Usable(&isSpinControl, &openSpinControl, "set"),
    Usable(&isBeacon, &trimCompass, "trim the compass against"),
    Usable(&opensSignals, &openSignals, "open"),
    Usable(&isSpoolEditor, &openSpoolEditor, "open"),
    Usable(&isCollatingDesk, &collating, "use"),
    Usable(&isCard, &openCard, "read"),
    Usable(&isAirBoard, &openAirBoard, "read"),
    Usable(&isStackConsole, &openStackConsole, "open"),
    Usable(&isContainer, &openChest, "open"),
    Usable(&isStationBlock, &useStation, "open"),
];

MaybeIndex!uint usableOf(Material material) {
    uint index = 0;
    while (index < USABLES.length && !USABLES[index].matches(material)) {
        index += 1;
    }
    if (index < USABLES.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isUsable(Material material) {
    return isTurnable(material) || usableOf(material).exists;
}
