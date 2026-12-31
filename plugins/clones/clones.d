module plugins.clones.clones;

import core.stdc.math : acoshf, ceilf, sqrtf, tanhf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.flags : Flags;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import base.units : Angle, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, negated, rejectAlong, scaled, unit;
import client.camera : CAMERA_FORWARD, Camera;
import client.world : Placement;
import common.character.controller : CharacterInput, CharacterState, Jump, MovementMode, Stepped;
import common.material : Material, MaterialSet;
import common.node : ChunkId, ChunkSlot, cellIndex;
import common.perception : effectiveFor;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import common.worldgen.gravity : Bearing, ensureGravityAt;
import common.worldgen.lineage : Heft;
import common.worldgen.structure : nodeToNode;
import geometry.cube : Cell;
import geometry.honeycomb : cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.circuits.signals : isSpoolPlaying;
import plugins.clones.figure : ArmWork, Gait;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key, axisValue;
import plugins.crafting.dropping : dropStack;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack, Wears, isAmong;
import plugins.crafting.items : Item, ItemKind, placedBlock;
import plugins.journal.guide : noticeCloned;
import plugins.journal.notes : NOTE_CAPACITY, Note, NoteKind;
import plugins.map.beacons : Beacon, sightingOfPosition;
import plugins.mining.around : BlockSpot;
import plugins.mining.chipping : chipStep, isCutFrom;
import plugins.mining.mining : tierOf;
import plugins.screens.naming : Label;
import plugins.session.game : Game, Mineable, Mining, STATION_REACH, System, levelMoveOf;
import plugins.tags.tags : Placer;

enum uint COPIES_THAT_PLACE_NOTHING = 2;
enum uint COPIES_THAT_STAY = 3;
enum uint COLLATING_DRAFTS = 3;
enum int MOST_TENTHS_OFF = 1;
enum Time LOOP_UNIT = Time(1);
enum float LOOP_SLACK = 1e-3f;
enum uint LEAST_LOOP_SECONDS = 1;
enum string NO_SPOOL_HELD = "Hold a recorded spool to edit or copy it.";
enum string NO_BLANK_SPOOL = "You need a blank spool to make a copy.";
enum string COPIED = "Copied onto a blank spool.";
enum string COLLATED = "Perfect copy made.";
enum string NOT_COLLATED = "Hold a recorded spool and carry 3 blank spools to use this desk.";
immutable Key[4] WALKING_KEYS = [Key.forward, Key.back, Key.left, Key.right];

struct CloneFrame {
    Time dt;
    Angle yaw;
    Angle pitch;
    Flags!Key held;
    Item placed;
    MaybeIndex!uint placedTape;
    Use use;
}

enum Use : ubyte {
    none,
    used,
    chipping,
}

enum TapeOrigin : ubyte {
    own,
    found,
}

struct Dosage {
    ulong[2] compound;
    Ratio level;
}

struct Tape {
    CharacterState start;
    Camera startCamera;
    CharacterConfig body;
    Maybe!Ratio weight;
    uint copies;
    Vec3!float offCenter = Vec3!float(0, 0, 0);
    Array!CloneFrame frames;
    Array!Item tools;
    Array!Dosage contents;
    TapeOrigin origin;

    Tape copy() const {
        Tape made = Tape(start, startCamera, body, weight, copies, offCenter);
        made.frames.appendAll(frames.slice());
        made.tools.appendAll(tools.slice());
        made.contents.appendAll(contents.slice());
        made.origin = origin;
        return made;
    }

    bool playsAt(float strength) const {
        final switch (origin) {
            case TapeOrigin.own:
                return true;
            case TapeOrigin.found:
                if (!weight.exists) {
                    return true;
                } else {
                    int apart = cast(int) Heft.of(strength).tenths - cast(int) Heft.of(weight.value.value).tenths;
                    return apart >= -MOST_TENTHS_OFF && apart <= MOST_TENTHS_OFF;
                }
        }
    }

    void release() {
        frames.release();
        tools.release();
        contents.release();
        body.solid = MaterialSet.init;
    }

    Tape worn(CharacterConfig plain) const {
        Tape made = copy();
        made.copies += 1;
        made.weight = Maybe!Ratio.init;
        made.contents.clear();
        made.body = plain;
        foreach (ref frame; made.frames.slice()) {
            if (made.copies >= COPIES_THAT_PLACE_NOTHING) {
                frame.placed = Item.init;
                frame.placedTape = MaybeIndex!uint.init;
            }
            if (made.copies >= COPIES_THAT_STAY) {
                foreach (key; WALKING_KEYS) {
                    frame.held.clear(key);
                }
            }
        }
        return made;
    }

    Time duration() const {
        Time total;
        foreach (ref frame; frames.slice()) {
            total = total + frame.dt;
        }
        return total;
    }

    uint wholeSeconds() const {
        return cast(uint) ceilf(duration().value / LOOP_UNIT.value - LOOP_SLACK);
    }

    void retime(uint seconds) {
        Time wanted = LOOP_UNIT * cast(float) seconds;
        while (frames.length > 1 && duration() > wanted) {
            frames.length -= 1;
        }
        Time step = frames.ptr[frames.length - 1].dt;
        Time missing = wanted - duration();
        while (missing > Time(0)) {
            Time stood = lowerOf(step, missing);
            frames.append(CloneFrame(stood));
            missing = missing - stood;
        }
    }
}

enum CloneLife : ubyte {
    running,
    gone,
}

struct Clone {
    Tape tape;
    CharacterState state;
    Camera camera;
    uint frame;
    Time owed;
    Maybe!Mining mining;
    Maybe!Mining chipping;
    Flags!Key lastHeld;
    Maybe!Beacon spool;
    Inventory inventory;
    Label name;
    uint id;
    CloneLife life;
    Gait gait;

    void restart() {
        state = tape.start;
        camera = tape.startCamera;
        frame = 0;
        mining = Maybe!Mining.init;
        chipping = Maybe!Mining.init;
        lastHeld = Flags!Key.init;
        gait = Gait.init;
    }
}

enum Taping : ubyte {
    idle,
    recording,
}

Clone* keepClone(ref Game game, Tape tape, uint id) {
    Clone* made = cast(Clone*) calloc(1, Clone.sizeof);
    *made = Clone.init;
    made.tape = tape;
    made.id = id;
    made.restart();
    game.lastClone = higherOf(game.lastClone, id);
    game.world.graph.reference(game.world.graph.slotOf(tape.start.position.node).value);
    game.clones.append(made);
    return made;
}

Clone* startClone(ref Game game, Tape tape) {
    Clone* made = keepClone(game, tape, game.lastClone + 1);
    Note told = {kind: NoteKind.cloned, amount: made.id};
    game.post(told);
    noticeCloned(game);
    return made;
}

MaybeIndex!uint cloneIndexOf(ref const Game game, uint id) {
    uint index = 0;
    while (index < game.clones.length && game.clones.ptr[index].id != id) {
        index += 1;
    }
    if (index < game.clones.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void toggleRecording(ref Game game) {
    final switch (game.taping) {
        case Taping.idle:
            Ratio weight = Ratio(game.world.graph.ensureGravityAt(game.characterState.position).strength);
            CharacterConfig body = game.character.effectiveFor(game.perception);
            body.solid = game.bodySolid();
            game.recording = Tape(game.characterState, game.camera, body, Maybe!Ratio.of(weight), 0, offCellCenter(game));
            foreach (extension; game.linkage.extensions) {
                extension.taped(game, game.recording);
            }
            game.taping = Taping.recording;
            setAside(game);
            game.post(NoteKind.recording);
            break;
        case Taping.recording:
            finishRecording(game);
            break;
    }
}

Vec3!float offCellCenter(ref const Game game) {
    Position at = game.characterState.position;
    Vec3!float toward = (at.local.inverse() * game.onCellCenter(at).local * Point!float.origin()).v.spatial();
    return toward.rejectAlong(game.characterState.up).negated;
}

bool isTool(ref const Game game, Item item) {
    return game.tables.mining.tierOf(item) > 0 || game.tables.worn().at(item) != Wears.nothing || item == game.tables.roles.chiselItem || item == game.tables.roles.shearsItem;
}

void setAside(ref Game game) {
    game.aside = game.inventory;
    foreach (slot, ref stack; game.inventory.slots) {
        if (!stack.isEmpty && game.isTool(stack.item)) {
            game.aside.slots[slot] = Stack.init;
        } else {
            stack = Stack.init;
        }
    }
}

void bringTogether(ref Game game, Inventory aside) {
    Inventory gathered = game.inventory;
    game.inventory = aside;
    game.inventory.selected = gathered.selected;
    foreach (slot, ref stack; gathered.slots) {
        if (!stack.isEmpty && game.isTool(stack.item) && game.inventory.slots[slot].isEmpty) {
            game.inventory.slots[slot] = stack;
            stack = Stack.init;
        }
    }
    foreach (ref stack; gathered.slots) {
        game.inventory.pourWithin(0, SLOT_COUNT, stack);
        dropStack(game, stack);
    }
}

void noteTool(ref Game game, Item tool) {
    final switch (game.taping) {
        case Taping.idle:
            break;
        case Taping.recording:
            if (!tool.isAmong(game.recording.tools.slice())) {
                game.recording.tools.append(tool);
            }
            break;
    }
}

MaybeIndex!uint slotHolding(ref const Inventory carrying, Item item) {
    uint slot = 0;
    while (slot < carrying.slots.length && (carrying.slots[slot].isEmpty || carrying.slots[slot].item != item)) {
        slot += 1;
    }
    if (slot < carrying.slots.length) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

void handTools(ref Game game, ref Inventory giver, ref Clone clone) {
    foreach (tool; clone.tape.tools.slice()) {
        MaybeIndex!uint slot = slotHolding(giver, tool);
        if (slot.exists) {
            clone.inventory.gain(giver.slots[slot.value].draw(1), game.tables.worn());
        } else {
            Note told = {kind: NoteKind.lacksTool, item: tool, amount: clone.id};
            game.post(told);
        }
    }
}

void handToolsFrom(ref Game game, Placer by, ref Clone clone) {
    MaybeIndex!uint placing = cloneIndexOf(game, by.clone);
    if (placing.exists) {
        handTools(game, game.clones.ptr[placing.value].inventory, clone);
    } else {
        handTools(game, game.inventory, clone);
    }
}

void bringBack(ref Game game) {
    final switch (game.taping) {
        case Taping.idle:
            break;
        case Taping.recording:
            Inventory aside = game.aside;
            game.aside = Inventory.init;
            game.taping = Taping.idle;
            bringTogether(game, aside);
            break;
    }
}

void finishRecording(ref Game game) {
    bringBack(game);
    if (game.recording.frames.length > 0) {
        game.recording.retime(higherOf(game.recording.wholeSeconds(), LEAST_LOOP_SECONDS));
    }
    if (game.recording.frames.length == 0) {
        game.recording.release();
    } else if (game.inventory.spendKind(Stack(game.tables.roles.spoolItem, 1))) {
        game.tapes.append(game.recording);
        game.store(game.writtenSpool(cast(uint) game.tapes.length - 1));
        game.post(NoteKind.spooled);
    } else {
        handTools(game, game.inventory, *startClone(game, game.recording));
    }
    game.recording = Tape.init;
}

void recordFrame(ref Game game, Angle yaw, Angle pitch, Flags!Key held, Time dt) {
    final switch (game.taping) {
        case Taping.idle:
            break;
        case Taping.recording:
            game.recording.frames.append(CloneFrame(dt, yaw, pitch, held, game.pendingPlaced, game.pendingTape, game.pendingUse));
            break;
    }
    game.pendingPlaced = Item.init;
    game.pendingTape = MaybeIndex!uint.init;
    game.pendingUse = Use.none;
}

MaybeIndex!uint heldTape(ref const Game game) {
    return game.inventory.slots[game.inventory.selected].tape;
}

bool copySpool(ref Game game) {
    Stack held = game.inventory.slots[game.inventory.selected];
    if (!held.tape.exists) {
        Note told = {kind: NoteKind.told, label: NO_SPOOL_HELD};
        game.post(told);
        return false;
    } else if (game.inventory.spendKind(Stack(game.tables.roles.spoolItem, 1))) {
        CharacterConfig plain = game.character;
        plain.solid = game.bodySolid();
        Tape made = game.tapes.ptr[held.tape.value].worn(plain);
        game.tapes.append(made);
        game.store(game.writtenSpool(cast(uint) game.tapes.length - 1));
        Note told = {kind: NoteKind.told, label: COPIED};
        game.post(told);
        return true;
    } else {
        Note told = {kind: NoteKind.told, label: NO_BLANK_SPOOL};
        game.post(told);
        return false;
    }
}

void retimeHeld(ref Game game, uint seconds) {
    MaybeIndex!uint tape = heldTape(game);
    if (tape.exists) {
        game.tapes.ptr[tape.value].retime(higherOf(seconds, LEAST_LOOP_SECONDS));
    }
}

bool collateSpool(ref Game game) {
    Stack held = game.inventory.slots[game.inventory.selected];
    Stack blank = Stack(game.tables.roles.spoolItem, 1);
    if (held.tape.exists && !(game.inventory.countOfKind(blank) < COLLATING_DRAFTS)) {
        foreach (draft; 0 .. COLLATING_DRAFTS) {
            game.inventory.spendKind(blank);
        }
        Tape made = game.tapes.ptr[held.tape.value].copy();
        game.tapes.append(made);
        game.store(game.writtenSpool(cast(uint) game.tapes.length - 1));
        Note told = {kind: NoteKind.told, label: COLLATED};
        game.post(told);
        return true;
    } else {
        Note told = {kind: NoteKind.told, label: NOT_COLLATED};
        game.post(told);
        return false;
    }
}

Stack writtenSpool(ref const Game game, uint tape) {
    Stack made = Stack(game.tables.roles.spoolItem, 1);
    made.tape = MaybeIndex!uint.of(tape);
    return made;
}

CharacterState placerState(ref const Game game, Placer by) {
    MaybeIndex!uint placing = cloneIndexOf(game, by.clone);
    if (placing.exists) {
        return game.clones.ptr[placing.value].state;
    } else {
        return game.characterState;
    }
}

Bearing bearingAt(ref const Game game, CharacterState from, Position at) {
    Bearing made = from.bearing();
    Vec3!float up = made.up.value;
    Motion!float between = at.local.inverse() * game.world.graph.ownView.nodeToNode(game.world.graph.slotOf(from.position.node).value, game.world.graph.slotOf(at.node).value) * from.position.local;
    made.up = Maybe!(Vec3!float).of((between * Vec4!float([up.x, up.y, up.z, 0])).spatial().unit());
    return made;
}

void startCloneOnSpool(ref Game game, uint index, ChunkId chunk, Cell coords, Placer by) {
    if (index < game.tapes.length) {
        ubyte dimension = game.world.graph.layout.dimension;
        Vec3!float cube = game.world.graph.layout.cellCenter(Vec3!int(coords.x, coords.y, coords.z));
        Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        Position on = game.world.graph.ensureNormalized(Position(chunk.node, Motion!float.shiftTo(inNode)));
        Bearing bearing = bearingAt(game, placerState(game, by), on);
        Vec3!float up = game.world.graph.ensureGravityAt(on, bearing).up;
        float strength = game.world.graph.ensureGravityAt(on, bearing).strength;
        if (!game.tapes.ptr[index].playsAt(strength)) {
            char[NOTE_CAPACITY] buffer;
            game.write(0, printed(buffer[], "This spool was recorded at %.1f g gravity and does not work at %.1f g. Use it where gravity is the same.", cast(double) game.tapes.ptr[index].weight.value.value, cast(double) strength));
        } else {
            Position stood = game.world.graph.ensureNormalized(Position(on.node, (on.local * Motion!float.shift(up.scaled(game.blockLength().value + game.bodyExtent().value)) * Motion!float.shift(game.tapes.ptr[index].offCenter)).orthonormalized()));
            Tape played = game.tapes.ptr[index].copy();
            played.start = CharacterState(stood, played.start.velocity, up, up, up);
            if (!isDosedBy(game, played, by, game.lastClone + 1)) {
                played.body = game.character;
            }
            Clone* made = startClone(game, played);
            handToolsFrom(game, by, *made);
            made.spool = Maybe!Beacon.of(Beacon(chunk, cast(uint) cellIndex(dimension, coords.x, coords.y, coords.z)));
        }
    }
}

bool isDosedBy(ref Game game, ref const Tape tape, Placer by, uint clone) {
    uint refused = 0;
    foreach (extension; game.linkage.extensions) {
        if (!extension.dosing(game, tape, by, clone)) {
            refused += 1;
        }
    }
    return refused == 0;
}

immutable System CLONES_SYSTEM = {step: &stepClones};

void stepClones(ref Game game, Time dt) {
    size_t count = game.clones.length;
    foreach (index; 0 .. count) {
        Clone* clone = game.clones.ptr[index];
        if (clone.life == CloneLife.running && game.world.graph.slotOf(clone.state.position.node).exists) {
            if (clone.frame == clone.tape.frames.length) {
                clone.restart();
            }
            playClone(game, *clone, dt);
        }
    }
    sweepClones(game);
}

void playClone(ref Game game, ref Clone clone, Time dt) {
    clone.owed = clone.owed + dt;
    while (isFrameDue(game, clone)) {
        Time spent = clone.tape.frames.ptr[clone.frame].dt;
        Stepped stepped = stepClone(game, clone);
        if (stepped.isStalled) {
            clone.owed = Time(0);
        } else {
            clone.owed = clone.owed - spent;
        }
    }
    if (!isPlaying(game, clone)) {
        clone.owed = Time(0);
    }
}

bool isFrameDue(ref const Game game, ref const Clone clone) {
    return clone.owed > Time(0) && clone.life == CloneLife.running && clone.frame < clone.tape.frames.length && clone.owed >= clone.tape.frames.ptr[clone.frame].dt && isPlaying(game, clone);
}

bool isPlaying(ref const Game game, ref const Clone clone) {
    return !clone.spool.exists || isSpoolPlaying(game, BlockSpot(clone.spool.value.chunk, clone.spool.value.cell), clone.frame);
}

Stepped stepClone(ref Game game, ref Clone clone) {
    CloneFrame at = clone.tape.frames.ptr[clone.frame];
    clone.camera.turn(-at.yaw, -at.pitch);
    float moveX = axisValue(at.held, Key.right) - axisValue(at.held, Key.left);
    float moveY = axisValue(at.held, Key.jump) - axisValue(at.held, Key.sink);
    float moveZ = axisValue(at.held, Key.back) - axisValue(at.held, Key.forward);
    Jump jump = Jump.none;
    if (at.held.has(Key.jump) && !clone.lastHeld.has(Key.jump)) {
        jump = Jump.pressed;
    }
    Stepped stepped = game.runBody(clone.state, clone.tape.body, CharacterInput(levelMoveOf(clone.camera, moveX, moveZ), MovementMode.walk, jump, moveY, game.kickOf(clone.inventory)), at.dt);
    if (stepped.isStalled) {
        clone.camera.turn(at.yaw, at.pitch);
    } else {
        actAs(game, clone, at);
    }
    return stepped;
}

void actAs(ref Game game, ref Clone clone, CloneFrame at) {
    clone.gait.walk(Speed(clone.state.velocity.rejectAlong(clone.state.up).magnitude), clone.tape.body.walkSpeed, at.dt);
    clone.camera.follow(clone.state.position, Motion!float.shift(clone.state.up.scaled(clone.camera.eyeOffset.value)), clone.state.up);
    clone.lastHeld = at.held;
    clone.frame += 1;
    Maybe!GraphCastHit hit = game.world.castRayFrom(clone.camera.orientedPosition(), game.world.tanhReach, game.world.view.visible, clone.tape.body.bend);
    if (!hit.exists || !at.held.has(Key.mine) || at.use == Use.chipping) {
        clone.mining = Maybe!Mining.init;
    } else {
        mineAs(game, clone, hit.value, at.dt);
    }
    if (hit.exists && at.placed.kind != ItemKind.nothing) {
        placeAs(game, clone, hit.value, at);
    }
    if (hit.exists && at.use == Use.used) {
        useAs(game, hit.value);
    }
    if (hit.exists && at.use == Use.chipping && game.tables.cutters.isCutFrom(clone.inventory, game.world.materialAtHit(hit.value))) {
        chipStep(game, clone.inventory, clone.chipping, hit.value.chunk, hit.value.voxelCoords, at.dt);
    } else {
        clone.chipping = Maybe!Mining.init;
    }
    clone.gait.work(armWorkOf(clone, at), at.dt);
}

ArmWork armWorkOf(ref const Clone clone, CloneFrame at) {
    if (at.placed.kind != ItemKind.nothing || at.use == Use.used) {
        return ArmWork.reaching;
    } else if (clone.mining.exists || clone.chipping.exists) {
        return ArmWork.mining;
    } else {
        return ArmWork.resting;
    }
}

void mineAs(ref Game game, ref Clone clone, GraphCastHit hit, Time dt) {
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, hit.voxelCoords.x, hit.voxelCoords.y, hit.voxelCoords.z);
    Maybe!Material target = game.materialAt(hit.chunk, cell);
    if (!target.exists || target.value == Material.none) {
        clone.mining = Maybe!Mining.init;
    } else if (!(clone.mining.exists && clone.mining.value.chunk == hit.chunk && clone.mining.value.cell == hit.voxelCoords)) {
        clone.mining = Maybe!Mining.of(Mining(hit.chunk, hit.voxelCoords, Time(0)));
    } else if (game.mineableWith(target.value, game.miningTierOf(clone.inventory)) == Mineable.yes) {
        clone.mining.value.spent = clone.mining.value.spent + dt;
        if (clone.mining.value.spent >= game.breakTimeWith(target.value, game.miningTierOf(clone.inventory)) && game.world.setVoxel(hit.chunk, hit.voxelCoords, Material.none)) {
            game.collectBroken(clone.inventory, hit.chunk, cell, target.value);
            clone.mining = Maybe!Mining.init;
        }
    }
}

void useAs(ref Game game, GraphCastHit hit) {
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, hit.voxelCoords.x, hit.voxelCoords.y, hit.voxelCoords.z);
    Maybe!Material target = game.materialAt(hit.chunk, cell);
    if (target.exists) {
        game.turn(hit.chunk, hit.voxelCoords, target.value);
    }
}

bool isCarriedFor(ref const Stack stack, ref const CloneFrame frame) {
    return !stack.isEmpty && stack.item == frame.placed && stack.tape == frame.placedTape;
}

void placeAs(ref Game game, ref Clone clone, GraphCastHit hit, CloneFrame at) {
    uint slot = 0;
    while (slot < clone.inventory.slots.length && !isCarriedFor(clone.inventory.slots[slot], at)) {
        slot += 1;
    }
    Maybe!Placement spot = game.world.placementBeside(hit);
    Material held = placedBlock(at.placed);
    if (slot < clone.inventory.slots.length && spot.exists && game.world.isEmptyAt(spot.value) && !isAnyBodyIn(game, clone, spot.value) && game.world.setVoxel(spot.value.chunk, spot.value.coords, held)) {
        Stack kind = clone.inventory.slots[slot].front();
        clone.inventory.slots[slot].takeLike(kind, 1);
        game.settlePlaced(kind, held, spot.value, Placer(clone.id, clone.name));
    }
}

bool isAnyBodyIn(ref const Game game, ref const Clone clone, Placement spot) {
    ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(spot.chunk.node).value, spot.chunk.corner);
    return game.isBodyOverlapping(slot, spot) || game.isOverlapping(clone.state, clone.tape.body, slot, spot);
}

void stopClonesFrom(ref Game game, ChunkId chunk, uint cell) {
    foreach (clone; game.clones.slice()) {
        Maybe!Beacon from = (*clone).spool;
        if (from.exists && from.value.chunk == chunk && from.value.cell == cell) {
            (*clone).life = CloneLife.gone;
        }
    }
}

void deleteClone(ref Game game, uint id) {
    MaybeIndex!uint found = cloneIndexOf(game, id);
    if (found.exists) {
        game.clones.ptr[found.value].life = CloneLife.gone;
        sweepClones(game);
        Note told = {kind: NoteKind.cloneDeleted, amount: id};
        game.post(told);
    }
}

void sweepClones(ref Game game) {
    size_t kept = 0;
    Array!(Clone*) gone;
    foreach (index; 0 .. game.clones.length) {
        Clone* clone = game.clones.ptr[index];
        final switch (clone.life) {
            case CloneLife.running:
                game.clones.ptr[kept] = clone;
                kept += 1;
                break;
            case CloneLife.gone:
                gone.append(clone);
                break;
        }
    }
    game.clones.length = kept;
    foreach (clone; gone.slice()) {
        foreach (ref stack; clone.inventory.slots) {
            if (!stack.isEmpty) {
                game.store(stack);
            }
        }
        game.world.graph.unreference(game.world.graph.slotOf(clone.tape.start.position.node).value);
        freeClone(clone);
    }
    gone.release();
}

void freeClone(Clone* clone) {
    clone.tape.release();
    free(clone);
}

void releaseClones(ref Game game) {
    foreach (clone; game.clones.slice()) {
        freeClone(clone);
    }
    game.clones.release();
    foreach (ref tape; game.tapes.slice()) {
        tape.release();
    }
    game.tapes.release();
    game.recording.release();
    game.recording = Tape.init;
    game.taping = Taping.idle;
    game.lastClone = 0;
}

bool canTradeWith(ref const Game game, ref const Clone clone) {
    return game.world.graph.slotOf(clone.state.position.node).exists && (game.rules == Rules.creative || !(game.sightingOfPosition(clone.state.position).distance > STATION_REACH));
}

MaybeIndex!uint cloneInView(ref const Game game, float nearest) {
    MaybeIndex!uint found;
    float closest = nearest;
    uint eye = game.world.graph.slotOf(game.world.cameraPosition.node).value;
    foreach (clone; game.clones.slice()) {
        MaybeIndex!uint slot = game.world.graph.slotOf((*clone).state.position.node);
        if (slot.exists) {
            Vec4!float seen = (game.world.cameraPosition.local.inverse() * game.world.graph.ownView.nodeToNode(slot.value, eye) * (*clone).state.position.local * Point!float.origin()).v;
            Vec3!float toward = seen.spatial();
            float length = toward.magnitude;
            float along = toward.dot(CAMERA_FORWARD);
            float distance = tanhf(acoshf(higherOf(seen.c[3], 1.0f)));
            float aside = sqrtf(higherOf(length * length - along * along, 0.0f));
            if (along > 0 && distance < closest && aside < (*clone).tape.body.halfHeight.value) {
                closest = distance;
                found = MaybeIndex!uint.of((*clone).id);
            }
        }
    }
    return found;
}

Motion!float figureTurn(ref const Clone clone) {
    Vec3!float up = clone.state.up;
    Vec3!float level = clone.camera.heading.rotate(CAMERA_FORWARD).rejectAlong(up);
    Vec3!float forward = level.scaled(1 / level.magnitude);
    Vec3!float right = forward.cross(up);
    Vec3!float back = forward.negated;
    Motion!float turn = Motion!float.identity();
    foreach (row; 0 .. 3) {
        turn.m.c[0][row] = right[row];
        turn.m.c[1][row] = up[row];
        turn.m.c[2][row] = back[row];
    }
    return turn;
}
