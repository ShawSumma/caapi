module plugins.game.game;

import core.stdc.math : atan2f, atanhf, ceilf, coshf, expf, fabsf, floorf, sinhf, sqrtf, tanhf;
import base.array : Array;
import base.bits : Bits;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.readiness : Readiness;
import base.stdio : printed;
import base.units : Acceleration, Angle, AngularSpeed, Blocks, Length, Rate, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, negated, plus, rejectAlong, scaled;
import client.arrivals : generateNow;
import client.camera : CAMERA_FORWARD, Camera, Quaternion;
import client.growing : growthProblem;
import client.plugins : Worlds;
import client.rooms : Rooms;
import client.streaming : Pacing;
import client.world : LocalWorld, Placement;
import common.character.controller : CharacterInput, CharacterState, Footing, GravityShift, Grip, Jump, Kick, MovementMode, Mover, Shift, Slide, Stepped, movedBy, regionReach, shifted;
import common.character.features : CellOverlap, Features, MaterialOverlap, RequiredChunks, visitCells;
import common.character.sweep : Capsule, sectionCenters;
import common.chunks : Cause;
import common.content.content : contentApi, fire, keptText;
import common.content.load : Loaded;
import common.edits : BlockRecord;
import common.finish : Finish;
import common.graph : NodeId;
import common.material : MaterialSet, has, joined, without;
import common.neighbors : CellHop, hopCell, indexIn, isInside;
import common.node : ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.perception : CHANNEL_COUNT, Perception, Reveal, effectiveFor, viewOf;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CHUNK_DIMENSION, CharacterConfig;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.generation : Worldgen;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt, ensureGravityKnown;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import common.worldgen.lineage : Lineage;
import common.worldgen.spawn : collectChunksNear, findSpawnPosition;
import common.worldgen.structure : SiteFrame, columnPoint, edgeCells, edgeLength, forwarded, moveToLevel, rootSite, sitePlacement, siteToNode, spawnBefore, turnSite;
import contract.binding : settingsOf;
import contract.content : Content, Happening, Play;
import contract.flags : Flags;
import contract.material : Material;
import contract.site : Spin, Turn;
import geometry.cube : Cell, DIRECTIONS, Direction;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.crafting.crafting : CraftingTables, IdSet, Insight, InsightRule, Job, Station, Trigger;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack, isAmong;
import plugins.crafting.items : Item, ItemKind, itemNamed, itemOf, placedBlock;
import plugins.game.areas : Areas, Travel, closedMap, openedMap;
import plugins.game.around : BlockSpot, cellPointIn, spotAt;
import plugins.game.beacons : Beacon;
import plugins.game.bindings : Extra, Rules;
import plugins.game.cheats : Cheat, CheatSection;
import plugins.game.chipping : chipStep, chipTimeWith, isCutBy;
import plugins.game.clockworks : Clockwork;
import plugins.game.clones : Clone, Tape, Taping, Use, bringBack, cloneInView, cloneIndexOf, noteTool, recordFrame, releaseClones, startCloneOnSpool, stopClonesFrom, sweepClones, writtenSpool;
import plugins.game.conditioning : Conditioning, STRIP_JUMP_SHARE, STRIP_LASTS, STRIP_WORN;
import plugins.game.crafts : Crafting, advanceCrafting, cancelSeveral, cancelsFor, craftSeveral;
import plugins.game.dropping : Dropped;
import plugins.game.equipment : Power, hasPower, slotGiving;
import plugins.game.finishing : dyeStack, dyeTarget, keepFinish, looseFrom;
import plugins.game.found : foundSpool, isFoundSpool;
import plugins.game.gliding : Dolly, DollyStage, glide, zoomWith;
import plugins.game.guide : Deed, GuideShown, noticeDeed, noticeOpened, noticeUsed;
import plugins.game.hud : Display;
import plugins.game.journal : Journal, closedJournal, openedJournal;
import plugins.game.keys : FrameInput, Key, axisValue;
import plugins.game.landing : grantEarned;
import plugins.game.marks : Mark, markStart;
import plugins.game.mining : highestMiningTier, requiredTierOf, takeUp, tierInUse, tierOf, toolFor, toolInUse;
import plugins.game.naming : Label, NameOwner, Naming;
import plugins.game.needle : needleOf;
import plugins.game.notes : NOTE_CAPACITY, Note, NoteKind;
import plugins.game.pipes : PipeWork;
import plugins.game.play : BROKE, PLACED;
import plugins.game.plugin : NAME;
import plugins.game.ranging : takeRange;
import plugins.game.records : SPOOL_RECORD;
import plugins.game.restart : listStarts;
import plugins.game.riding : Ride, stepRide;
import plugins.game.rumors : rumorAt;
import plugins.game.save : Section;
import plugins.game.screens : LinkedScreen, ScreenBuild;
import plugins.game.senses : sensed, settleReveal;
import plugins.game.signals : SignalWork, adoptCircuit, isLaidInLines, isSignalBlock, keepField;
import plugins.game.signs : keepSign;
import plugins.game.slots : clickCloneSlot, clickSlot, clickTrash, refillHeld, takeFromCatalog;
import plugins.game.spinning : SpinSetting, stepSpins;
import plugins.game.storage : Chest, clickChestSlot;
import plugins.game.tables : GameTables;
import plugins.game.tags : Placer, Placing, TAG_CAPACITY, forgetPlacings, keepPlacing, tagOf, tagText;
import plugins.game.turning : isTurnable, restingForm;
import plugins.game.ui : Click, Screen, UiAction, UiKind, craftsFor;
import plugins.game.usables : USABLES, isUsable, usableOf;
import plugins.game.worldmenu : DEFAULT_WORLD, Deleting, MOST_CHOICES, MenuStage, PickKind, Unfolded, WorldMenu, WorldPick;

enum uint MOST_BODY_SECTIONS = 64;
enum float MOST_SETTLE_EDGES = 2;
enum float LEAST_COMPASS_LENGTH = 1e-3f;
enum double MOST_STEP_SECONDS = 0.1;
enum size_t MOST_NOTES = 4;
enum Time NOTE_SECONDS = Time(5);
enum Time CREATIVE_BREAK = Time(0.15f);
enum Time HAND_BREAK = Time(1.5f);
enum size_t MOST_GUESTS = 4;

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
enum size_t MOST_LEAF_BLOCKS = 81;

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

void playGive(const(Play)* play, const(char)[] item, uint count) {
    Game* game = cast(Game*) play.host;
    Maybe!Item found = game.crafting.items.itemNamed(item);
    if (found.exists) {
        game.store(Stack(found.value, count));
    }
}

void playLearn(const(Play)* play, const(char)[] insight) {
    Game* game = cast(Game*) play.host;
    const(InsightRule)[] insights = game.crafting.insights.slice();
    size_t index = 0;
    while (index < insights.length && insights[index].name != insight) {
        index += 1;
    }
    if (index < insights.length) {
        game.learn(Insight(cast(ubyte) index));
    }
}

void playNote(const(Play)* play, const(char)[] text) {
    Game* game = cast(Game*) play.host;
    Note made = {kind: NoteKind.told, label: keptText(game.loaded.graph, text)};
    game.post(made);
}

void leaveGame(ref Game game) {
}

void leaveStep(ref Game game, Time dt) {
}

Perception feelAsFelt(ref const Game game, Perception felt) {
    return felt;
}

bool leaveBroken(ref Game game, ref Inventory into, ChunkId chunk, uint cell, Material broken) {
    return false;
}

void leavePlaced(ref Game game, ChunkId chunk, uint cell, Stack placed) {
}

bool leaveUnused(ref Game game, Material target) {
    return false;
}

void leaveAim(ref Game game, ref const GraphCastHit hit, Material target) {
}

void leaveTape(ref const Game game, ref Tape tape) {
}

bool allowDosing(ref Game game, ref const Tape tape, Placer by, uint clone) {
    return true;
}

struct Extension {
    string plugin;
    void function(ref Game game) attach = &leaveGame;
    void function(ref Game game) detach = &leaveGame;
    void function(ref Game game) startOver = &leaveGame;
    void function(ref Game game, Time dt) step = &leaveStep;
    Perception function(ref const Game game, Perception felt) feel = &feelAsFelt;
    bool function(ref Game game, ref Inventory into, ChunkId chunk, uint cell, Material broken) broke = &leaveBroken;
    void function(ref Game game, ChunkId chunk, uint cell, Stack placed) placed = &leavePlaced;
    bool function(ref Game game, Material target) use = &leaveUnused;
    void function(ref Game game, ref const GraphCastHit hit, Material target) aim = &leaveAim;
    void function(ref Game game) upgraded = &leaveGame;
    void function(ref const Game game, ref Tape tape) taped = &leaveTape;
    bool function(ref Game game, ref const Tape tape, Placer by, uint clone) dosing = &allowDosing;
    bool function(ref Game game, Material target) offer = &leaveUnused;
    bool function(ref Game game) consume = &leaveUnconsumed;
    bool function(ref Game game, ref Stack onto, ref Stack held) combine = &leaveUncombined;
}

bool leaveUnconsumed(ref Game game) {
    return false;
}

bool leaveUncombined(ref Game game, ref Stack onto, ref Stack held) {
    return false;
}

void leaveBlock(ref Game game, ref Inventory into, BlockSpot at, Material broken) {
}

void leaveSet(ref Game game, BlockSpot at, Material placed) {
}

struct System {
    void function(ref Game game, Time dt) step = &leaveStep;
    void function(ref Game game, ref Inventory into, BlockSpot at, Material broken) broke = &leaveBlock;
    void function(ref Game game, BlockSpot at, Material placed) placed = &leaveSet;
}

enum Lasts : ubyte {
    world,
    run,
}

void empty(size_t field)(ref Game game) {
    static if (__traits(compiles, game.tupleof[field].clear())) {
        game.tupleof[field].clear();
    } else static if (__traits(compiles, game.tupleof[field].release())) {
        game.tupleof[field].release();
    } else {
        game.tupleof[field] = Game.init.tupleof[field];
    }
}

struct Linkage {
    const(System)[] systems;
    const(Extension*)[] extensions;
    const(Section)[] sections;
    const(Cheat)[] cheats;
    const(Extra)[] extras;
    const(Display)[] displays;
    const(LinkedScreen)[] linked;
}

bool isCatalogued(ref const Game game, Item item) {
    return (item.kind == ItemKind.ware && !item.isAmong(game.tables.filledItems.slice())) || (item.kind == ItemKind.block && game.tables.turning.restingForm(item.block) == item.block);
}

enum AimKind : ubyte {
    nothing,
    block,
    usable,
    readable,
    clone,
}

struct Mining {
    ChunkId chunk;
    Cell cell;
    Time spent;
}

enum ChunkSupply : ubyte {
    streamed,
    onDemand,
}

Vec3!float levelMoveOf(ref const Camera camera, float moveX, float moveZ) {
    return camera.heading.rotate(Vec3!float(1, 0, 0)).scaled(moveX).plus(camera.heading.rotate(Vec3!float(0, 0, 1)).scaled(moveZ));
}

struct Aim {
    Material material;
    AimKind kind;
    uint clone;
    Maybe!BlockSpot spot;
}

enum Mineable : ubyte {
    yes,
    tooHard,
    never,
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

struct Noticed {
    IdSet set;
    Array!Insight order;

    bool has(uint id) const {
        return set.has(id);
    }

    void add(Insight insight) {
        set.set(insight.id);
        order.append(insight);
    }

    uint count() const {
        return cast(uint) order.length;
    }

    const(Insight)[] slice() const return {
        return order.slice();
    }

    void clear() {
        set = IdSet.init;
        order.clear();
    }

    void release() {
        order.release();
    }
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
    @(Lasts.world) Conditioning conditioning;
    Acceleration cameraVerticalAcceleration;
    Length cameraAltitude;
    Speed cameraVerticalVelocity;
    @(Lasts.world) Array!Beacon beacons;
    @(Lasts.run) Array!Note notes;
    @(Lasts.run) Array!Note chat;
    @(Lasts.run) Array!uint reached;
    Areas areas;
    @(Lasts.run) Journal journal;
    @(Lasts.run) Array!Crafting crafts;
    @(Lasts.run) Array!Job jobs;
    uint lastJob;
    uint lastQueued;
    @(Lasts.world) Array!Mark marks;
    @(Lasts.world) MaybeIndex!uint leading;
    @(Lasts.world) Dolly dolly;
    Array!Position sought;
    Time soughtAge;
    Array!(Clone*) clones;
    uint lastClone;
    uint shownClone;
    Screen cloneOpenedFrom;
    Tape recording;
    Taping taping;
    Item pendingPlaced;
    MaybeIndex!uint pendingTape;
    Use pendingUse;
    Array!Tape tapes;
    Maybe!Naming naming;
    Label search;
    @(Lasts.world) HashMap!(NodeId, Present) explored;
    Aim aim;
    @(Lasts.run) Inventory inventory;
    Inventory aside;
    @(Lasts.run) Stack carried;
    Stack trash;
    @(Lasts.world) Maybe!Mining mining;
    Maybe!Mining chipping;
    uint chipTries;
    @(Lasts.world) Maybe!Beacon[MOST_STATIONS] usedStations;
    ChunkId machine;
    uint machineCell;
    ScreenBuild addedScreen;
    Maybe!BlockSpot offering;
    @(Lasts.world) Array!Chest chests;
    @(Lasts.world) Array!Clockwork clockworks;
    @(Lasts.world) Array!Dropped dropped;
    @(Lasts.world) SignalWork signals;
    @(Lasts.world) PipeWork pipes;
    Array!Placing placings;
    HashMap!(BlockSpot, uint) placingOf;
    Vec3!float compass = Vec3!float(0, 0, -1);
    @(Lasts.world) Vec3!float needlePull = ZERO_VECTOR;
    Time needleAge;
    @(Lasts.world) Readiness compassTrim = Readiness.pending;
    @(Lasts.world) Array!SpinSetting spins;
    @(Lasts.world) Ride ride;
    @(Lasts.run) IdSet owned;
    @(Lasts.run) Noticed noticed;
    @(Lasts.run) IdSet questsDone;
    @(Lasts.run) Bits beenCraftable;
    uint nextCraftable;
    @(Lasts.run) MaybeIndex!uint followed;
    GuideShown guideShown;
    MovementMode mode = MovementMode.walk;
    IdSet seeing;
    Ratio[CHANNEL_COUNT] dialed;
    Flags!CheatSection cheatsShown;
    Screen screen;
    WorldMenu worlds;
    Station workstation;
    Rules rules;
    ChunkSupply supply;
    Readiness cameraVelocity;
    Flags!Key lastHeld;
    Worlds* plugins;
    Loaded* loaded;
    const(GameTables)* tables;
    const(Linkage)* linkage;
    const(void)*[MOST_GUESTS] guestTables;

    static Game make(Worldgen worldgen, Length reach, Worlds* plugins, const(Linkage)* linkage, uint workers) {
        Game game;
        Loaded* loaded = &plugins.loaded;
        game.plugins = plugins;
        game.loaded = loaded;
        game.tables = cast(const(GameTables)*) loaded.stateNamed(NAME);
        game.linkage = linkage;
        foreach (index, extension; linkage.extensions) {
            game.guestTables[index] = loaded.stateNamed(extension.plugin);
        }
        game.world = LocalWorld.make(CHUNK_DIMENSION, worldgen, tanhf(reach.value), loaded, workers);
        game.world.graph.bindView();
        Content api = contentApi(loaded);
        game.character = characterOf((&api).settingsOf!BodySettings(NAME));
        game.camera = Camera.make(game.character.eyeOffset);
        game.character.solid = loaded.materials.plainSolid.without(loaded.materials.passable);
        game.character.climbable = loaded.materials.climbable;
        game.areas.rooms = Rooms.make();
        foreach (extension; linkage.extensions) {
            extension.attach(game);
        }
        return game;
    }

    ref const(CraftingTables) crafting() const return {
        return *tables.crafting;
    }

    uint guestOf(const(Extension)* extension) const {
        uint index = 0;
        while (linkage.extensions[index] !is extension) {
            index += 1;
        }
        return index;
    }

    Length bodyExtent() const {
        return character.halfHeight + character.skin;
    }

    Length bodyReach() const {
        return bodyExtent() + character.radius;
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

    Footing placeAtSpawn() {
        Maybe!RouteStop entrance = world.graph.structures.blueprint.entrance;
        if (entrance.exists) {
            placeAt(ensureSitePosition(entrance.value.site, spawnBefore(world.graph.layout, entrance.value.spot)), bodyExtent() + character.skin);
        } else {
            Position spawn = world.graph.findSpawnPosition(bodyReach().value);
            Vec3!float up = world.graph.ensureGravityAt(spawn).up;
            characterState = CharacterState(spawn, ZERO_VECTOR, Vec3!float(0, 1, 0), up, up);
        }
        Footing footing = settleToGround();
        resetView();
        if (world.graph.structures.blueprint.entrance.exists) {
            camera.turn(yawToward(directionToDoor()), Angle(0));
        } else if (world.graph.worldgen.groundTiltRadians() != 0) {
            camera.turn(yawToward(uphillDirection()), Angle(0));
        }
        updateView();
        resetCompass();
        markStart(this, characterState.position);
        return footing;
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

    Footing settleToGround() {
        float fall = MOST_SETTLE_EDGES * edgeLength(world.graph.layout).value + higherOf(ensureAltitude().value, 0.0f);
        if (world.graph.structures.blueprint.shell.exists) {
            fall = higherOf(fall, cast(float) world.graph.structures.blueprint.shell.outermost());
        }
        uint most = cast(uint) ceilf(fall / bodyReach().value);
        uint steps = 1;
        Footing footing = settleStep();
        while (footing == Footing.airborne && !growthProblem(world.graph).isPresent && steps < most) {
            footing = settleStep();
            steps += 1;
        }
        return footing;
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

    CharacterState placedState(Position target, Length lift) {
        Vec3!float up = world.graph.ensureGravityAt(target).up;
        Position lifted = world.graph.ensureNormalized(Position(target.node, (target.local * Motion!float.shift(up.scaled(lift.value))).orthonormalized()));
        Gravity there = world.graph.ensureGravityAt(lifted);
        GravityShift shift = characterState.shift;
        if (shift.kind == Shift.held) {
            shift.up = Quaternion.fromVectors(world.graph.ensureGravityAt(characterState.position).up, there.up).rotate(shift.up);
        }
        Vec3!float liftedUp = world.graph.shifted(there, shift, lifted).up;
        CharacterState placed = CharacterState(lifted, ZERO_VECTOR, characterState.groundNormal, liftedUp, liftedUp);
        placed.shift = shift;
        return placed;
    }

    void placeAt(Position target, Length lift) {
        standAs(placedState(target, lift));
    }

    void standAs(CharacterState placed) {
        characterState = placed;
        areas.travel = Travel.placed;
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
        forgetPlacings(this);
        releaseClones(this);
        areas.leave();
        closeScreen();
        forget!(Lasts.world)();
        reveal.touchable = MaterialSet.init;
        uint workers = world.streamer.workerCount;
        world.release();
        world = LocalWorld.make(dimension, worldgen, tanhReach, loaded, workers);
        world.graph.bindView();
        world.renderRadius = renderRadius;
        world.epoch = epoch + 1;
    }

    void forget(Lasts lasting)() {
        static foreach (index; 0 .. Game.tupleof.length) {
            static foreach (kept; __traits(getAttributes, Game.tupleof[index])) {
                static if (kept == lasting) {
                    empty!index(this);
                }
            }
        }
    }

    void startOver() {
        forget!(Lasts.run)();
        areas.forget();
        foreach (extension; linkage.extensions) {
            extension.startOver(this);
        }
        time = Time(0);
    }

    void release() {
        foreach (extension; linkage.extensions) {
            extension.detach(this);
        }
        releaseClones(this);
        worlds.saves.release();
        worlds.starts.release();
        static foreach (index; 0 .. Game.tupleof.length) {
            static if (is(typeof(Game.tupleof[index]) == struct) && __traits(compiles, this.tupleof[index].release())) {
                this.tupleof[index].release();
            }
        }
    }

    void store(Stack stack) {
        storeInto(inventory, stack);
    }

    void storeInto(ref Inventory into, Stack stack) {
        Stack left = stack;
        if (tables.mining.tierOf(stack.item) > 0) {
            Stack worse = tables.mining.takeUp(into, left);
            if (!worse.isEmpty) {
                storeInto(into, worse);
            }
            into.equip(left, tables.worn());
            into.pourWithin(HOTBAR_SLOTS, SLOT_COUNT, left);
        }
        uint lost = into.gain(left, tables.worn());
        if (lost > 0) {
            Note made = {kind: NoteKind.inventoryFull, item: stack.item, amount: lost};
            post(made);
        }
    }

    uint miningTierOf(ref const Inventory carrying) const {
        if (rules == Rules.creative) {
            return tables.mining.highestMiningTier();
        } else {
            return tables.mining.tierInUse(carrying);
        }
    }

    uint miningTier() const {
        return miningTierOf(inventory);
    }

    Mineable mineableOf(Material material) const {
        return mineableWith(material, miningTier());
    }

    Mineable mineableWith(Material material, uint tier) const {
        if (rules == Rules.survival && tables.mining.unbreakable.has(material)) {
            return Mineable.never;
        } else if (tables.mining.requiredTierOf(material) <= tier) {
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
            Time unhurried = Time(tables.mining.breakSeconds.ptr[material.id]) / (1 + MINING_SPEEDUP * tier);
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
            return higherOf(tables.conditioningPaces.ptr[materialAt(spot.value.chunk, spot.value.cell).value.id], 1.0f);
        } else {
            return 1;
        }
    }

    bool wearStrip() {
        if (inventory.held() != tables.roles.motionStripItem) {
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
            return Ratio(lowerOf((chipping.value.spent / chipTimeWith(miningTier())).value, 1.0f));
        } else {
            return Ratio(0);
        }
    }

    void mine(Maybe!GraphCastHit hit, Time dt) {
        if (!hit.exists) {
            mining = Maybe!Mining.init;
        } else {
            Material target = world.materialAtHit(hit.value);
            if (mining.exists && mining.value.chunk == hit.value.chunk && mining.value.cell == hit.value.voxelCoords) {
                if (mineableOf(target) == Mineable.yes) {
                    mining.value.spent = mining.value.spent + dt;
                }
                if (mining.value.spent >= breakTimeOf(target)) {
                    breakAt(hit.value);
                    mining = Maybe!Mining.init;
                }
            } else {
                mining = Maybe!Mining.of(Mining(hit.value.chunk, hit.value.voxelCoords, Time(0)));
                if (mineableOf(target) == Mineable.tooHard) {
                    Note made = {kind: NoteKind.needsTier, material: target, item: tables.mining.toolFor(tables.mining.requiredTierOf(target))};
                    post(made);
                }
            }
        }
    }

    void learn(Insight insight) {
        if (!noticed.has(insight.id)) {
            const(InsightRule)* rule = &crafting.insights.ptr[insight.id];
            noticed.add(insight);
            Note made = {kind: NoteKind.learned, label: rule.title};
            post(made);
            if (rule.earns.exists) {
                grantEarned(this, rule.earns.value);
            }
        }
    }

    Maybe!Material materialAt(ChunkId chunk, uint cell) const {
        MaybeIndex!uint slot = world.graph.slotOf(chunk.node);
        if (!slot.exists || world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).state != ChunkState.populated) {
            return Maybe!Material.init;
        } else {
            return Maybe!Material.of(world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).voxels.at(cell));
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

    void openClone(uint id) {
        cloneOpenedFrom = screen;
        openScreen(Screen.clone);
        shownClone = id;
    }

    void turnAside(Angle yaw, Angle pitch) {
        look(yaw, pitch);
        turnedAside = Turned(turnedAside.yaw + yaw, turnedAside.pitch + pitch);
    }

    void openScreen(Screen chosen) {
        closeScreen();
        screen = chosen;
        noticeOpened(this, chosen);
        worlds.pickedSave = MaybeIndex!uint.init;
        worlds.picked = Maybe!WorldPick.init;
        worlds.startAt = MaybeIndex!uint.init;
        worlds.newRules = rules;
        worlds.deleting = Deleting.idle;
        worlds.unfolded = Flags!Unfolded.init;
        mining = Maybe!Mining.init;
        if (chosen == Screen.newWorld) {
            worlds.picked = Maybe!WorldPick.of(WorldPick(DEFAULT_WORLD, PickKind.world));
            listStarts(this, DEFAULT_WORLD);
        } else if (chosen == Screen.map) {
            openedMap(this);
        } else if (chosen == Screen.journal) {
            openedJournal(this);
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
        offering = Maybe!BlockSpot.init;
        if (screen == Screen.map) {
            closedMap(this);
        } else if (screen == Screen.journal) {
            closedJournal(this);
        }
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
            case NameOwner.search:
                search = done.text;
                break;
            case NameOwner.program:
                keepField(this, done.id, done.text);
                break;
            case NameOwner.sign:
                keepSign(this, done.text);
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

    void openAdded(ScreenBuild chosen) {
        openScreen(Screen.added);
        addedScreen = chosen;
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
        Content api = contentApi(loaded);
        Play play = Play(&this, &api, &playGive, &playLearn, &playNote);
        fire(loaded.hooks.slice(), &play, Happening(subject, event));
    }

    void noticeBreaking(Material material) {
        foreach (index, ref rule; crafting.insights.slice()) {
            if (rule.trigger == Trigger.broke && itemOf(material).isAmong(rule.noticed)) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void noticeWorking(Station station) {
        foreach (index, ref rule; crafting.insights.slice()) {
            if (rule.trigger == Trigger.worked && rule.station == station) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void noticeConfirming(uint family) {
        foreach (index, ref rule; crafting.insights.slice()) {
            if (rule.trigger == Trigger.confirmed && rule.family == family) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void noticeRevealing(uint family) {
        foreach (index, ref rule; crafting.insights.slice()) {
            if (rule.trigger == Trigger.revealed && rule.family == family) {
                learn(Insight(cast(ubyte) index));
            }
        }
    }

    void collectBroken(ref Inventory into, ChunkId chunk, uint cell, Material broken) {
        uint yielded = 0;
        foreach (extension; linkage.extensions) {
            if (extension.broke(this, into, chunk, cell, broken)) {
                yielded += 1;
            }
        }
        BlockRecord* record = world.graph.edits.recordAt(chunk, cell);
        if (yielded == 0 && record !is null && record.tag == SPOOL_RECORD) {
            storeInto(into, writtenSpool(this, cast(uint) record.lineage.seeds[0]));
            world.graph.edits.dropRecord(chunk, cell);
            stopClonesFrom(this, chunk, cell);
        } else if (yielded == 0 && isFoundSpool(this, BlockSpot(chunk, cell), broken)) {
            storeInto(into, foundSpool(this, BlockSpot(chunk, cell)));
        } else if (yielded == 0) {
            storeInto(into, looseFrom(this, BlockSpot(chunk, cell), broken));
        }
        keepFinish(this, BlockSpot(chunk, cell), Finish.init);
        foreach (ref system; linkage.systems) {
            system.broke(this, into, BlockSpot(chunk, cell), broken);
        }
        noticeBreaking(broken);
        happen(BROKE, loaded.materials.names.ptr[broken.id]);
    }

    bool readTag(BlockSpot at) {
        if (inventory.held().kind != ItemKind.nothing || !inventory.isWearing(tables.roles.tagReaderItem)) {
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
        keepFinish(this, BlockSpot(spot.chunk, cell), kind.finish);
        if (kind.tape.exists) {
            Lineage written;
            written.seeds[0] = kind.tape.value;
            world.graph.edits.keepRecord(spot.chunk, BlockRecord(written, time, cell, SPOOL_RECORD));
            startCloneOnSpool(this, kind.tape.value, spot.chunk, spot.coords, by);
        }
        foreach (ref system; linkage.systems) {
            system.placed(this, BlockSpot(spot.chunk, cell), held);
        }
        foreach (extension; linkage.extensions) {
            extension.placed(this, spot.chunk, cell, kind);
        }
        happen(PLACED, loaded.materials.names.ptr[held.id]);
    }

    bool breakBlock() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        return hit.exists && breakAt(hit.value);
    }

    bool breakAt(GraphCastHit hit) {
        Material broken = world.materialAtHit(hit);
        Cell coords = hit.voxelCoords;
        bool done = world.setVoxel(hit.chunk, coords, Material.none, Cause.player);
        if (done) {
            uint cell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
            if (tables.mining.tierInUse(inventory) > 0) {
                noteTool(this, tables.mining.toolInUse(inventory));
            }
            collectBroken(inventory, hit.chunk, cell, broken);
            sweepClones(this);
        }
        return done;
    }

    void updateAim(Maybe!GraphCastHit hit) {
        aim = Aim.init;
        if (hit.exists) {
            Material target = world.materialAtHit(hit.value);
            aim.material = target;
            aim.kind = AimKind.block;
            Cell coords = hit.value.voxelCoords;
            BlockSpot spot = BlockSpot(hit.value.chunk, cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z));
            aim.spot = Maybe!BlockSpot.of(spot);
            if (isUsable(this, target)) {
                aim.kind = AimKind.usable;
            } else if (rumorAt(this, target, spot.chunk, spot.cell).exists) {
                aim.kind = AimKind.readable;
            }
            foreach (extension; linkage.extensions) {
                extension.aim(this, hit.value, target);
            }
        }
        MaybeIndex!uint seen = aimedClone(hit);
        if (seen.exists) {
            aim = Aim(aim.material, AimKind.clone, seen.value);
        }
    }

    MaybeIndex!uint aimedClone(Maybe!GraphCastHit hit) {
        float nearest = world.tanhReach;
        if (hit.exists) {
            nearest = hit.value.tanhDistance;
        }
        return cloneInView(this, nearest);
    }

    bool interact() {
        MaybeIndex!uint seen = aimedClone(world.castCenterRay());
        if (seen.exists) {
            openClone(seen.value);
            return true;
        } else {
            return interactWithBlock();
        }
    }

    bool interactWithBlock() {
        Maybe!GraphCastHit hit = world.castCenterRay();
        Maybe!Material target = world.targetMaterial();
        Cell coords;
        if (target.exists) {
            coords = hit.value.voxelCoords;
            machine = hit.value.chunk;
            machineCell = cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z);
        }
        if (target.exists && isLayingLine(target.value)) {
            return placeBlock();
        } else if ((target.exists && (offerHeld(target.value) || useTarget(target.value, coords))) || wearStrip() || consumeHeld() || takeRange(this) || (target.exists && readTag(BlockSpot(machine, machineCell)))) {
            return true;
        } else {
            return placeBlock();
        }
    }

    bool offerHeld(Material target) {
        size_t index = 0;
        while (index < linkage.extensions.length && !linkage.extensions[index].offer(this, target)) {
            index += 1;
        }
        return index < linkage.extensions.length || dyeTarget(this, target);
    }

    bool consumeHeld() {
        size_t index = 0;
        while (index < linkage.extensions.length && !linkage.extensions[index].consume(this)) {
            index += 1;
        }
        return index < linkage.extensions.length;
    }

    bool combineStacks(ref Stack onto, ref Stack held) {
        size_t index = 0;
        while (index < linkage.extensions.length && !linkage.extensions[index].combine(this, onto, held)) {
            index += 1;
        }
        return index < linkage.extensions.length || dyeStack(this, onto, held);
    }

    bool isLayingLine(Material target) const {
        Material inHand = placedBlock(inventory.held());
        return tables.signals.isLaidInLines(target) && inHand != Material.none && tables.signals.isLaidInLines(inHand);
    }

    bool useTarget(Material target, Cell coords) {
        MaybeIndex!uint usable = usableOf(this, target);
        if (usable.exists) {
            USABLES[usable.value].use(this);
            noticeUsed(this, target);
            return true;
        } else if (turn(machine, coords, target, Cause.player)) {
            pendingUse = Use.used;
            return true;
        } else {
            size_t index = 0;
            while (index < linkage.extensions.length && !linkage.extensions[index].use(this, target)) {
                index += 1;
            }
            return index < linkage.extensions.length || read(target, machine, machineCell);
        }
    }

    bool turn(ChunkId chunk, Cell coords, Material target, Cause cause = Cause.machine) {
        if (!tables.turning.isTurnable(target)) {
            return false;
        } else {
            Material into = tables.turning.turnedInto.ptr[target.id];
            Array!Placement leaf;
            leaf.append(Placement(chunk, coords));
            if (tables.turning.turningTogether.has(target)) {
                gatherLeaf(leaf, target);
            }
            bool turned = !(character.solid.has(into) && isBodyInAny(leaf.slice()));
            foreach (spot; leaf.slice()) {
                if (turned) {
                    turned = world.setVoxel(spot.chunk, spot.coords, into, cause);
                }
            }
            leaf.release();
            if (turned && tables.signals.isSignalBlock(into)) {
                adoptCircuit(this, BlockSpot(chunk, cast(uint) cellIndex(world.graph.layout.dimension, coords.x, coords.y, coords.z)));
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
        cell[direction.axis] += direction.sign;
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
        Maybe!Insight rumor = rumorAt(this, held, chunk, cell);
        if (!rumor.exists) {
            return false;
        } else if (noticed.has(rumor.value.id)) {
            char[NOTE_CAPACITY] buffer;
            const(char)[] title = crafting.insights.ptr[rumor.value.id].title;
            write(0, printed(buffer[], "Already in your journal: %.*s.", cast(int) title.length, title.ptr));
            return true;
        } else {
            learn(rumor.value);
            return true;
        }
    }

    void apply(UiAction action, Click click) {
        final switch (action.kind) {
            case UiKind.slot:
                clickSlot(this, action.index, click);
                break;
            case UiKind.cloneSlot:
                clickCloneSlot(this, action.index, click);
                break;
            case UiKind.craft:
                craftSeveral(this, action.index, craftsFor(click));
                break;
            case UiKind.cancelCraft:
                cancelSeveral(this, action.index, cancelsFor(this, click));
                break;
            case UiKind.close:
                leaveScreen();
                break;
            case UiKind.act:
                action.act(this, action.index);
                break;
            case UiKind.takeItem:
                takeFromCatalog(this, Item(cast(ushort) action.index), click);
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
                listStarts(this, action.index);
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
                clickTrash(this, click);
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

    Point!float blockCenter(ChunkId chunk, uint cell) const {
        ubyte dimension = world.graph.layout.dimension;
        return cellPointIn(world.graph, chunk.corner, Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
    }

    bool placeBlock() {
        Maybe!Placement placement = world.placementTarget();
        Stack stack = inventory.slots[inventory.selected];
        Material held = placedBlock(stack.item);
        if (placement.exists && held != Material.none && world.isEmptyAt(placement.value) && !isBodyOverlapping(ChunkSlot(world.graph.slotOf(placement.value.chunk.node).value, placement.value.chunk.corner), placement.value)) {
            bool done = world.setVoxel(placement.value.chunk, placement.value.coords, held, Cause.player);
            if (done) {
                inventory.spendHeld();
                refillHeld(this, stack);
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
        world.cameraUp = camera.orientation.inverted().rotate(characterState.up);
        world.view = viewOf(perception, time, reveal.revealed, comfort, loaded.materials);
        world.view.fieldTangentScale = Ratio(world.view.fieldTangentScale.value * dolly.zoom.value);
        float sick = turnsick.value * comfort.value;
        world.view.warp.strength += TURNSICK_WARP.value * sick;
        world.view.afterimageTime = world.view.afterimageTime + TURNSICK_TRAIL * sick;
    }

    bool isSpun() const {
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
        return Position(at.node, Motion!float.shiftTo(cellPointIn(world.graph, inChunk.corner, cell)));
    }

    MaterialSet bodySolid() const {
        return character.solid.joined(reveal.touchable);
    }

    bool isBodyInside(MaterialSet materials) const {
        return isInsideAt(characterState, materials);
    }

    bool isInsideAt(ref const CharacterState body, MaterialSet materials) const {
        Vec3!float[MOST_BODY_SECTIONS] storage;
        Capsule capsule = Capsule(body.up, character.radius.value, character.halfHeight.value, character.skin.value);
        MaterialOverlap overlap = MaterialOverlap(sectionCenters(capsule, ZERO_VECTOR, storage[]), materials, character.radius.value);
        visitCells(world.graph, body.position, regionReach(character), overlap);
        return overlap.overlaps > 0;
    }

    Grip grip() const {
        return characterState.gripOf(character, world.graph);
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
        float moveY = axisValue(input.held, Key.jump) - axisValue(input.held, Key.sink);
        float moveZ = axisValue(input.held, Key.back) - axisValue(input.held, Key.forward);
        foreach (extension; linkage.extensions) {
            extension.step(this, dt);
        }
        perception = sensed(this);
        settleReveal(this);
        CharacterConfig effective = character.effectiveFor(perception);
        effective.solid = bodySolid();
        if (conditioning.isStripWorn()) {
            effective.jumpHeight = effective.jumpHeight * STRIP_JUMP_SHARE;
        }
        Stepped stepped;
        if (dolly.stage == DollyStage.gliding) {
            stepped = glide(this, effective, dt);
        } else {
            stepped = runCharacter(effective, characterInput(moveX, moveY, moveZ, jumpFrom(input.held)), dt);
            zoomWith(this, input.held, dt);
        }
        MaybeIndex!uint kicking = tables.equipment.slotGiving(inventory, Power.kicks);
        if (stepped.kicks > 0 && kicking.exists) {
            noteTool(this, inventory.slots[kicking.value].item);
        }
        lastHeld = input.held;
        traveled = traveled + stepped.traveled;
        stepRide(this, input.held, dt);
        world.graph.ensureGravityKnown(characterState.position);
        markExplored();
        condition(dt);
        altitude = ensureAltitude();
        compass = Quaternion.fromVectors(camera.viewUp, characterState.up).rotate(compass);
        followBody();
        levelCompass();
        updateView();
        foreach (ref system; linkage.systems) {
            system.step(this, dt);
        }
        Maybe!GraphCastHit hit = world.castCenterRay();
        updateAim(hit);
        if (!input.held.has(Key.mine)) {
            mining = Maybe!Mining.init;
            chipping = Maybe!Mining.init;
        } else if (hit.exists && tables.cutters.isCutBy(inventory.held(), world.materialAtHit(hit.value))) {
            mining = Maybe!Mining.init;
            chipStep(this, inventory, chipping, hit.value.chunk, hit.value.voxelCoords, dt);
            noteTool(this, inventory.held());
            if (tables.mining.tierInUse(inventory) > 0) {
                noteTool(this, tables.mining.toolInUse(inventory));
            }
            pendingUse = Use.chipping;
        } else {
            chipping = Maybe!Mining.init;
            mine(hit, dt);
        }
        advanceCrafting(this, dt);
        trackCameraAcceleration(altitude + camera.eyeOffset, dt);
        if (supply == ChunkSupply.streamed) {
            world.update(pacing);
        }
        time = time + dt;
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
        generateAroundBody(body.position, body.collisionReach(config, world.graph.layout));
        CharacterState trial = body;
        Stepped stepped = trial.runStep(config, world.graph, input, dt);
        while (stepped.isStalled) {
            generateAroundBody(trial.position, body.collisionReach(config, world.graph.layout));
            trial = body;
            stepped = trial.runStep(config, world.graph, input, dt);
        }
        body = trial;
        return stepped;
    }

    Jump jumpFrom(Flags!Key held) const {
        if (held.has(Key.jump) && !lastHeld.has(Key.jump)) {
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
        if (rules == Rules.creative || tables.equipment.hasPower(carrying, Power.kicks)) {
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
