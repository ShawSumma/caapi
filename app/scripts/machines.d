module app.scripts.machines;

import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import common.character.controller : MovementMode;
import common.position : Position;
import geometry.lorentz : Motion;
import plugins.game.storage : blockAt, ensureChest;
import client.structures : StructureProblem;
import client.world : Placement;
import common.node : cellIndex;
import common.raycast.graph : GraphCastHit;
import geometry.cube : DIRECTIONS;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item, placedBlock;
import plugins.game.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.game.clones : COLLATING_DRAFTS, Clone, deleteClone, slotHolding, startCloneOnSpool, toggleRecording;
import plugins.game.game : Held;
import plugins.game.ui : Click;
import plugins.game.keys : Key;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.game.signals : Playing;
import plugins.game.signalscreen : choosePlaying;
import plugins.game.tags : Placer;
import plugins.game.widgets : actOn;
import app.script : Script, degrees, named;
import app.scripts.claims : Measure, Topic, claim, link;
import walk = app.scripts.walk;

enum double MACHINE_PITCH = 60;
enum double TOOL_MINING_SECONDS = 2;
enum double TOOL_IDLE_SECONDS = 1;
enum double SPOOL_RECORD_SECONDS = 1;
enum double SPOOL_PART_SECONDS = 0.4;
enum double SPOOL_OVER_SECONDS = 2.5;
enum string TOOL_PICKAXE = "game:stone-pickaxe";
enum string TOOL_CHISEL = "game:chisel";
enum string TOOL_FRAME = "game:glider";
enum uint TOOL_SLOT = SLOT_COUNT;
enum uint FRAME_SLOT = SLOT_COUNT + 1;

bool put(ref Script world, Placement at, string name) {
    Item item = world.game.named(name);
    Material block = placedBlock(item);
    bool done = world.game.world.setVoxel(at.chunk, at.coords, block);
    if (done) {
        world.game.settlePlaced(Stack(item, 1), block, at, Placer.init);
    }
    return done;
}

Maybe!Placement openBeside(ref Script world, Placement from) {
    Maybe!Placement found;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(from, direction);
        if (!found.exists && beside.exists && beside.value.material == Material.none) {
            found = Maybe!Placement.of(beside.value.at);
        }
    }
    return found;
}

enum float BOARD_AWAY = 0.28f;
enum uint BOARD_SIDE = 9;
enum double BOARD_SECONDS = 1.75;
immutable string[5] BOARD_WIRES = ["game:thin-wire", "game:double-wire", "game:thick-wire", "game:dotted-wire", "game:cored-wire"];
immutable string[7] BOARD_LINE = ["game:chest", "game:pipe-inlet", "game:pipe", "game:pipe", "game:iron-pipe", "game:pipe-outlet", "game:chest"];

Placement steppedBy(ref Script world, Placement from, uint side, uint steps) {
    Placement at = from;
    foreach (_; 0 .. steps) {
        Maybe!Held beside = world.game.heldBeside(at, DIRECTIONS[side]);
        if (beside.exists) {
            at = beside.value.at;
        }
    }
    return at;
}

void wiresAndPipes(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(MACHINE_PITCH / 2));
    world.step();
    Maybe!GraphCastHit hit = world.game.world.castCenterRay();
    world.check(hit.exists, "no ground lies ahead of the view");
    if (!world.isFailed) {
        uint up = hit.value.faceAxis;
        uint right = (up + 1) % 3;
        uint ahead = (up + 2) % 3;
        Placement corner = Placement(hit.value.chunk, hit.value.voxelCoords);
        corner.coords[right] = 1;
        corner.coords[ahead] = 1;
        foreach (index, name; BOARD_WIRES) {
            Placement middle = steppedBy(world, steppedBy(world, corner, right, cast(uint)(2 * index)), ahead, 1);
            put(world, middle, name);
            put(world, steppedBy(world, middle, ahead, 1), name);
            put(world, steppedBy(world, middle, ahead, 2), name);
            put(world, steppedBy(world, middle, right, 1), name);
            put(world, steppedBy(world, steppedBy(world, middle, ahead, 1), right, 1), name);
        }
        put(world, steppedBy(world, steppedBy(world, corner, right, 1), ahead, 3), BOARD_WIRES[0]);
        put(world, steppedBy(world, steppedBy(world, corner, right, 2), ahead, 2), BOARD_WIRES[0]);
        put(world, steppedBy(world, corner, ahead, 4), BOARD_WIRES[0]);
        put(world, steppedBy(world, steppedBy(world, corner, right, 1), ahead, 4), BOARD_WIRES[0]);
        foreach (index, name; BOARD_LINE) {
            put(world, steppedBy(world, steppedBy(world, corner, right, cast(uint) index), ahead, 6), name);
        }
        BlockSpot chest = spotOf(world.game, steppedBy(world, corner, ahead, 6));
        uint held = ensureChest(world.game, chest, blockAt(world.game, chest));
        world.game.storeInto(world.game.chests.ptr[held].held, Stack(world.game.named("base:lava"), BOARD_SIDE));
        Placement over = steppedBy(world, steppedBy(world, corner, right, 4), ahead, 4);
        Position at = Position(over.chunk.node, Motion!float.shiftTo(world.game.blockCenter(over.chunk, spotOf(world.game, over).cell)));
        world.wait(BOARD_SECONDS);
        world.mode(MovementMode.noclip);
        world.game.placeAt(at, Length(BOARD_AWAY));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        world.check(world.game.pipes.parcels.length > 0, "nothing is in the pipes");
    }
}

void reload(ref Script world) {
    Writer writer;
    writeGame(world.game, writer);
    world.game.rebuildWorld(world.game.world.graph.worldgen);
    world.game.startOver();
    SaveData saved;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, saved);
    world.check(problem is null, "the save could not be read: it %s", problem);
    if (problem is null) {
        applyEdits(world.game, saved);
        StructureProblem placed = placeStructure(world.game);
        world.check(!placed.isPresent, "%s", placed.text.ptr);
        applyState(world.game, saved);
    }
    saved.release();
    writer.bytes.release();
}

void equipForWork(ref Script world) {
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named("base:wood-planks"), 3);
    world.game.inventory.slots[1] = Stack(world.game.named(TOOL_CHISEL), 1);
    world.game.inventory.slots[TOOL_SLOT] = Stack(world.game.named(TOOL_PICKAXE), 1);
    world.game.inventory.slots[FRAME_SLOT] = Stack(world.game.named(TOOL_FRAME), 1);
}

void recordMining(ref Script world) {
    toggleRecording(world.game);
    world.press(TOOL_MINING_SECONDS, Key.mine);
    toggleRecording(world.game);
}

void cloneTools(ref Script world) {
    Item pickaxe = world.game.named(TOOL_PICKAXE);
    Item chisel = world.game.named(TOOL_CHISEL);
    Item glider = world.game.named(TOOL_FRAME);
    Item planks = world.game.named("base:wood-planks");
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(MACHINE_PITCH));
    equipForWork(world);
    toggleRecording(world.game);
    bool kept = world.game.inventory.slots[TOOL_SLOT].item == pickaxe && world.game.inventory.slots[FRAME_SLOT].item == glider && world.game.inventory.countOf(chisel) == 1 && world.game.inventory.countOf(planks) == 0;
    world.wait(TOOL_IDLE_SECONDS);
    toggleRecording(world.game);
    bool whole = world.game.inventory.slots[TOOL_SLOT].item == pickaxe && world.game.inventory.slots[FRAME_SLOT].item == glider && world.game.inventory.slots[1].item == chisel && world.game.inventory.slots[0] == Stack(planks, 3);
    uint given = 0;
    foreach (ref stack; world.game.clones.ptr[0].inventory.slots) {
        given += stack.count;
    }
    world.claim(Topic.clones, "A recording is made with your tools and what you wear and nothing else you carry, and if none of them is used all of it is where it was afterwards and the clone has none of it.", kept && whole && given == 0, Measure.of("given to the clone", given));
    deleteClone(world.game, world.game.clones.ptr[0].id);
    equipForWork(world);
    recordMining(world);
    Clone* digging = world.game.clones.ptr[0];
    bool handed = digging.inventory.slots[TOOL_SLOT].item == pickaxe && world.game.inventory.countOf(pickaxe) == 0;
    bool rest = world.game.inventory.slots[1].item == chisel && world.game.inventory.slots[FRAME_SLOT].item == glider && digging.inventory.countOf(chisel) == 0 && digging.inventory.countOf(glider) == 0;
    world.claim(Topic.clones, "A pickaxe that broke a block in a recording goes from you to the clone that repeats it, and the tools that did nothing stay with you.", handed && rest, Measure.of("pickaxes left with you", world.game.inventory.countOf(pickaxe)), Measure.of("pickaxes the clone has", digging.inventory.countOf(pickaxe)));
    deleteClone(world.game, digging.id);
    world.claim(Topic.clones, "A tool a clone was given comes back when the clone is deleted.", world.game.inventory.countOf(pickaxe) == 1, Measure.of("pickaxes", world.game.inventory.countOf(pickaxe)));
    equipForWork(world);
    world.game.inventory.slots[2] = Stack(world.game.tables.roles.spoolItem, COLLATING_DRAFTS);
    recordMining(world);
    bool unspent = world.game.inventory.countOf(pickaxe) == 1 && world.game.tapes.length == 1 && world.game.tapes.ptr[0].tools.length == 1;
    world.check(unspent, "recording onto a spool left %u pickaxes and %zu tapes", world.game.inventory.countOf(pickaxe), world.game.tapes.length);
    if (!world.isFailed) {
        reload(world);
        bool saved = world.game.tapes.length == 1 && world.game.tapes.ptr[0].tools.length == 1 && world.game.tapes.ptr[0].tools.ptr[0] == pickaxe;
        uint written = 0;
        while (written < SLOT_COUNT && !world.game.inventory.slots[written].tape.exists) {
            written += 1;
        }
        world.material(written + 1);
        world.look(degrees(0), degrees(MACHINE_PITCH));
        world.step();
        bool placed = world.placeBlock();
        bool moved = placed && world.game.clones.length == 1 && world.game.inventory.countOf(pickaxe) == 0 && world.game.clones.ptr[0].inventory.countOf(pickaxe) == 1;
        world.claim(Topic.clones, "A spool remembers which tools were used, through a save, and holds none itself: they go from whoever sets it down to the clone it starts.", saved && moved, Measure.of("tools remembered", world.game.tapes.ptr[0].tools.length), Measure.of("pickaxes left with you", world.game.inventory.countOf(pickaxe)));
        Placement spot = Placement(world.game.clones.ptr[0].spool.value.chunk, coordsOfBlock(world.game, BlockSpot(world.game.clones.ptr[0].spool.value.chunk, world.game.clones.ptr[0].spool.value.cell)));
        startCloneOnSpool(world.game, 0, spot.chunk, spot.coords, Placer.init);
        world.claim(Topic.clones, "Starting the same recording again without the tool it used makes no second one: the clone starts without.", world.game.clones.length == 2 && world.game.clones.ptr[1].inventory.countOf(pickaxe) == 0, Measure.of("pickaxes the second clone has", world.game.clones.ptr[1].inventory.countOf(pickaxe)));
    }
}

void turnLever(ref Script world, Placement lever) {
    uint cell = cast(uint) cellIndex(world.game.world.graph.layout.dimension, lever.coords.x, lever.coords.y, lever.coords.z);
    world.check(world.game.turn(lever.chunk, lever.coords, world.game.materialAt(lever.chunk, cell).value), "the lever would not turn");
    world.step();
    world.step();
}

void cloneSpoolModes(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.tables.roles.spoolItem, 1);
    toggleRecording(world.game);
    world.press(SPOOL_RECORD_SECONDS, Key.forward);
    toggleRecording(world.game);
    MaybeIndex!uint written = slotHolding(world.game.inventory, world.game.tables.roles.spoolItem);
    world.check(written.exists, "recording with a blank spool wrote none");
    if (!world.isFailed) {
        world.material(written.value + 1);
        world.look(degrees(0), degrees(MACHINE_PITCH));
        world.step();
        Maybe!Placement spot = world.game.world.placementTarget();
        world.check(world.placeBlock() && world.game.clones.length == 1, "setting the spool down started no clone");
        Maybe!Placement beside = openBeside(world, spot.value);
        world.check(beside.exists && put(world, beside.value, "game:lever"), "there is no room for a lever beside the spool");
        if (!world.isFailed) {
            BlockSpot spool = spotOf(world.game, spot.value);
            Clone* clone = world.game.clones.ptr[0];
            world.game.machine = spool.chunk;
            world.game.machineCell = spool.cell;
            uint before = clone.frame;
            world.wait(SPOOL_PART_SECONDS);
            bool loops = clone.frame != before;
            world.game.apply(actOn(&choosePlaying, Playing.runs), Click.primary);
            before = clone.frame;
            world.wait(SPOOL_PART_SECONDS);
            bool stopped = clone.frame == before;
            turnLever(world, beside.value);
            world.wait(SPOOL_PART_SECONDS);
            uint ran = clone.frame;
            bool going = ran != before;
            turnLever(world, beside.value);
            uint frozen = clone.frame;
            world.wait(SPOOL_OVER_SECONDS);
            bool held = clone.frame == frozen && frozen > 0;
            world.link(Topic.signals, Topic.clones, "A spool set to play only while signaled stops its clone where it is when the signal drops, and goes on from there when it returns; one set to always loop needs no signal.", loops && stopped && going && held, Measure.of("frame when the signal dropped", frozen), Measure.of("frame after waiting", clone.frame));
            world.game.apply(actOn(&choosePlaying, Playing.starts), Click.primary);
            world.wait(SPOOL_OVER_SECONDS);
            bool finished = clone.frame == 0;
            reload(world);
            clone = world.game.clones.ptr[0];
            world.wait(SPOOL_PART_SECONDS);
            bool waits = clone.frame == 0;
            turnLever(world, beside.value);
            world.wait(SPOOL_PART_SECONDS);
            turnLever(world, beside.value);
            uint started = clone.frame;
            world.wait(SPOOL_OVER_SECONDS);
            world.link(Topic.signals, Topic.clones, "A spool set to need a signal for each loop finishes the loop it is in without one, waits at the start for the next signal, through a save, and then plays that loop to its end.", finished && waits && started > 0 && clone.frame == 0, Measure.of("frames into the loop when the signal dropped", started), Measure.of("frame after it ended", clone.frame));
        }
    }
}
