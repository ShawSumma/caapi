module app.scripts.clone;

import core.stdc.math : ceil, fabs;
import app.script : Script, degrees, materialNamed, named, recipeNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : AHEAD_DEGREES, GIVEN_BLOCKS, GROUND_BRED, MINING_SLACK_SECONDS, SPOOL_TURN_SECONDS, USE_LOOK_DOWN, apartOn, placeSpool;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.units : Time;
import base.vector3 : Vec3, magnitude, rejectAlong;
import common.character.controller : CharacterState, MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.lineage : Lineage;
import common.worldgen.structure : nodeToNode;
import geometry.lorentz : Point;
import contract.material : Material;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.crafting.items : Item, ItemKind, itemOf;
import plugins.game.beacons : Beacon;
import plugins.game.clones : COPIES_THAT_STAY, Clone, Tape, Taping, Use, copySpool, deleteClone, toggleRecording, writtenSpool;
import plugins.game.clonescreen : buildSpoolEditor, renameClone;
import plugins.game.crafts : canQueue;
import plugins.game.game : AimKind;
import plugins.game.naming : LABEL_CAPACITY;
import plugins.game.ui : Click, Screen, UiAction, UiKind;
import plugins.game.hud : cloneTitle;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.input : Controls, ENTER_KEY, ERASE_KEY, typeText;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.game.screens : isAddedShown;
import plugins.game.widgets : actOn;

enum double CLONE_WALK_SECONDS = 1.5;
enum float CLONE_AGREES = 1e-3f;
enum double CLONE_ASIDE_SECONDS = 0.2;
enum uint ASIDE_BLOCKS = 5;

void cloneInventory(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = world.game.named("base:wood-planks");
    world.game.inventory = Inventory.init;
    world.game.store(Stack(planks, ASIDE_BLOCKS));
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.game.toggleRecording();
    uint during = world.game.inventory.countOf(planks);
    bool placed = world.placeBlock();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    uint dug = world.game.inventory.countOf(ground);
    Writer writer;
    writeGame(world.game, writer);
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "a save made while recording does not read back: it %s", problem);
    world.game.toggleRecording();
    uint planksAfter = world.game.inventory.countOf(planks);
    uint dugAfter = world.game.inventory.countOf(ground);
    world.claim(Topic.clones, "A recording is made with empty hands, as its clone will start: what the player held is set aside while it is made and comes back when it ends, with whatever was gathered meanwhile.", during == 0 && !placed && dug == 1 && planksAfter == ASIDE_BLOCKS && dugAfter == 1, Measure.of("held before", ASIDE_BLOCKS), Measure.of("held while recording", during), Measure.of("held after", planksAfter), Measure.of("gathered while recording", dugAfter));
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
        world.link(Topic.saves, Topic.clones, "A game saved in the middle of a recording comes back with everything the player held, both what was set aside and what was gathered.", world.game.inventory.countOf(planks) == ASIDE_BLOCKS && world.game.inventory.countOf(ground) == 1 && world.game.taping == Taping.idle, Measure.of("held after loading", world.game.inventory.countOf(planks)), Measure.of("gathered, after loading", world.game.inventory.countOf(ground)));
    }
    data.release();
    writer.bytes.release();
}

void cloneWalk(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(CLONE_ASIDE_SECONDS, Key.left);
    world.hold(Key.forward);
    world.wait(CLONE_ASIDE_SECONDS);
    Position start = world.game.characterState.position;
    float pace = world.horizontalSpeed().value;
    world.game.toggleRecording();
    float moved = apartOn(world, start, world.game.characterState.position);
    float kept = world.horizontalSpeed().value;
    world.claim(Topic.clones, "Starting a recording does not move the body or slow it: it goes on from where it is at the speed it had.", moved == 0 && kept == pace && pace > 0, Measure.of("moved", moved), Measure.of("speed before", pace), Measure.of("speed after", kept));
    world.hold(Key.forward);
    world.step();
    Position firstFrame = world.game.characterState.position;
    world.wait(CLONE_WALK_SECONDS);
    world.release(Key.forward);
    world.game.toggleRecording();
    size_t frames = world.game.clones.ptr[0].tape.frames.length;
    foreach (_; 0 .. frames) {
        world.step();
    }
    Position walked = world.game.characterState.position;
    float apart = apartOn(world, world.game.clones.ptr[0].state.position, walked);
    world.step();
    float back = apartOn(world, world.game.clones.ptr[0].state.position, firstFrame);
    world.claim(Topic.clones, "A clone does what was recorded, through the same physics: at the end of its loop, stood out to a whole second, it stands where the player came to stand after the recording stopped, and then it starts over where the recording began, its first frame taking it where the player's first frame took the player.", world.game.clones.length == 1 && apart < CLONE_AGREES && back < CLONE_AGREES, Measure.of("frames recorded", frames), Measure.of("clone this far from where the player ended", apart), Measure.of("after starting over, this far from the player's first frame", back));
}

enum double LONG_RECORDING_SECONDS = 300;
enum double LONG_RECORDING_SLACK = 0.1;
enum uint MANY_CLONES = 27;

void cloneUnlimited(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    world.wait(LONG_RECORDING_SECONDS);
    Taping still = world.game.taping;
    world.game.toggleRecording();
    float lasted = world.game.clones.ptr[0].tape.duration().value;
    world.claim(Topic.clones, "A recording is as long as the player makes it: it goes on until the record key is pressed again, and the clone's loop is that long, stood out to the next whole second.", still == Taping.recording && fabs(lasted - ceil(lasted - LONG_RECORDING_SLACK)) < LONG_RECORDING_SLACK && lasted >= LONG_RECORDING_SECONDS && lasted < LONG_RECORDING_SECONDS + 1 + LONG_RECORDING_SLACK, Measure.of("seconds recorded", LONG_RECORDING_SECONDS), Measure.of("seconds the clone loops over", lasted));
    foreach (_; 1 .. MANY_CLONES) {
        world.game.toggleRecording();
        world.step();
        world.game.toggleRecording();
    }
    world.claim(Topic.clones, "There is no limit on how many clones there are.", world.game.clones.length == MANY_CLONES, Measure.of("recordings made", MANY_CLONES), Measure.of("clones", world.game.clones.length));
}

void cloneMine(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.game.toggleRecording();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    world.game.toggleRecording();
    uint mined = world.game.inventory.countOf(ground);
    world.wait(needed + MINING_SLACK_SECONDS);
    uint after = world.game.inventory.countOf(ground);
    uint carried = world.game.clones.ptr[0].inventory.countOf(ground);
    world.claim(Topic.clones, "A clone mines as it was recorded, and keeps what it mines: the block goes into the clone's own inventory and not the player's.", mined == 1 && after == 1 && carried == 1, Measure.of("held by the player after recording", mined), Measure.of("held by the player after one loop", after), Measure.of("held by the clone", carried));
    world.game.deleteClone(world.game.clones.ptr[0].id);
    world.claim(Topic.clones, "Deleting a clone hands the player what it held.", world.game.clones.length == 0 && world.game.inventory.countOf(ground) == 2, Measure.of("clones left", world.game.clones.length), Measure.of("held by the player", world.game.inventory.countOf(ground)));
}

enum uint CLONE_BLOCKS = 5;
enum double PLACE_PAUSE_SECONDS = 0.5;

void clonePlace(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = world.game.named("base:wood-planks");
    world.game.inventory = Inventory.init;
    world.game.store(Stack(planks, CLONE_BLOCKS - 1));
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
    world.game.store(Stack(planks, 1));
    world.check(world.placeBlock(), "could not place the block while recording");
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.check(world.breakBlock(), "could not take the recorded block back");
    double loop = world.game.clones.ptr[0].tape.duration().value;
    world.wait(2 * loop);
    uint kept = world.game.inventory.countOf(planks);
    bool empty = !(world.targetMaterial().exists && world.targetMaterial().value == planks.block);
    world.claim(Topic.clones, "A clone uses nothing of the player's: with nothing of its own to place, it places nothing, however much the player holds.", kept == CLONE_BLOCKS && empty, Measure.of("held by the player before", CLONE_BLOCKS), Measure.of("after two loops", kept));
    world.game.storeInto(world.game.clones.ptr[0].inventory,Stack(planks, GIVEN_BLOCKS));
    world.wait(loop);
    uint left = world.game.clones.ptr[0].inventory.countOf(planks);
    world.claim(Topic.clones, "A clone places from its own inventory.", left == GIVEN_BLOCKS - 1 && world.game.inventory.countOf(planks) == CLONE_BLOCKS, Measure.of("given to the clone", GIVEN_BLOCKS), Measure.of("left with it", left));
}

void cloneLiving(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([41, 42, 43, 44]);
    Stack kind = Stack.ofLiving(world.game.named("base:oak-leaves"), 1, genes, GROUND_BRED);
    world.game.inventory = Inventory.init;
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
    world.game.inventory.slots[0] = kind;
    world.check(world.placeBlock(), "could not place the leaves while recording");
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.check(world.breakBlock() && world.game.inventory.countOfKind(kind) == 1, "could not take the leaves back");
    world.game.inventory = Inventory.init;
    world.game.storeInto(world.game.clones.ptr[0].inventory,kind);
    world.wait(world.game.clones.ptr[0].tape.duration().value);
    uint left = world.game.clones.ptr[0].inventory.countOfKind(kind);
    bool broke = world.breakBlock();
    world.link(Topic.plants, Topic.clones, "A clone places living blocks with their genes: what it set down comes back the same strain.", left == 0 && broke && world.game.inventory.countOfKind(kind) == 1, Measure.of("left with the clone", left), Measure.of("of that strain taken back", world.game.inventory.countOfKind(kind)));
}

void cloneGoal(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    uint goal = 0;
    while (goal < world.game.tables.guide.goals.length && world.game.tables.guide.goals.ptr[goal].name != "game:first-clone") {
        goal += 1;
    }
    world.check(goal < world.game.tables.guide.goals.length, "no goal asks for a clone");
    if (!world.isFailed) {
        bool before = world.game.goalsDone.has(goal);
        world.game.toggleRecording();
        world.wait(PLACE_PAUSE_SECONDS);
        world.game.toggleRecording();
        world.claim(Topic.clones, "Making a first clone is one of the first things to do: a goal right after the first pickaxe is met when a recording becomes a clone.", !before && world.game.goalsDone.has(goal) && world.game.clones.length == 1, Measure.of("goal met before", before), Measure.of("clones made", world.game.clones.length));
    }
}

void cloneOpen(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.mode(MovementMode.noclip);
    world.press(walk.WALL_DISTANCE / walk.NOCLIP_SPEED, Key.back);
    world.look(degrees(0), degrees(0));
    world.step();
    AimKind seen = world.game.aim.kind;
    world.interact();
    world.claim(Topic.clones, "Aiming at a clone and using it opens it.", seen == AimKind.clone && world.game.screen == Screen.clone && world.game.shownClone == world.game.clones.ptr[0].id);
    Item filler = world.game.inventory.slots[0].item;
    uint held = world.game.inventory.slots[0].count;
    UiAction send = {kind: UiKind.slot, index: 0};
    world.game.apply(send, Click.quick);
    world.claim(Topic.clones, "Standing by a clone, the player can hand it things.", world.game.clones.ptr[0].inventory.countOf(filler) == held && world.game.inventory.slots[0].isEmpty, Measure.of("handed over", held));
    Controls controls = Controls.make(world.game.linkage.extras);
    UiAction rename = actOn(&renameClone, world.game.clones.ptr[0].id);
    world.game.apply(rename, Click.primary);
    foreach (typed; "dig") {
        typeText(world.game, typed);
    }
    controls.keyDown(world.game, ERASE_KEY, KeyStroke.first);
    typeText(world.game, 'g');
    controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
    char[LABEL_CAPACITY] buffer;
    const(char)[] given = cloneTitle(*world.game.clones.ptr[0], buffer[]);
    world.claim(Topic.screens, "A clone can be named: what is typed after choosing to rename it becomes its name.", given == "dig" && world.game.screen == Screen.clone, Measure.of("name", given));
}

enum double SPOOL_WALK_SECONDS = 0.5;

void recordOntoSpool(ref Script world, double seconds) {
    world.game.toggleRecording();
    world.press(seconds, Key.forward);
    world.game.toggleRecording();
}

void cloneSpool(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
    world.press(CLONE_ASIDE_SECONDS, Key.left);
    world.wait(walk.SETTLE_SECONDS);
    recordOntoSpool(world, SPOOL_WALK_SECONDS);
    size_t written = world.game.tapes.length;
    size_t idle = world.game.clones.length;
    bool placed = placeSpool(world, world.game.writtenSpool(0));
    size_t playing = world.game.clones.length;
    world.claim(Topic.clones, "A recording can be kept on a spool: recording while holding a blank spool writes it onto the spool and starts no clone, and setting that spool down starts a clone there.", written == 1 && idle == 0 && placed && playing == 1, Measure.of("recordings written", written), Measure.of("clones before the spool was set down", idle), Measure.of("after", playing));
    if (!world.isFailed) {
        CharacterState begun = world.game.clones.ptr[0].tape.start;
        Beacon spool = world.game.clones.ptr[0].spool.value;
        Graph* graph = &world.game.world.graph;
        Point!float middle = graph.ownView.nodeToNode(graph.slotOf(spool.chunk.node).value, graph.slotOf(begun.position.node).value) * world.game.blockCenter(spool.chunk, spool.cell);
        Vec3!float off = (begun.position.local.inverse() * middle).v.spatial().rejectAlong(begun.up);
        float recorded = world.game.tapes.ptr[0].offCenter.magnitude;
        world.claim(Topic.clones, "A clone started from a spool begins as far to the side of the spool's middle as the recording began from its cell's, so a path is replayed from where in the cell it was walked.", recorded > 0 && fabs(off.magnitude - recorded) < CLONE_AGREES, Measure.of("recorded this far from a cell's middle", recorded), Measure.of("begun this far from the spool's", off.magnitude));
    }
    uint held = world.game.inventory.countOfKind(world.game.writtenSpool(0));
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool broke = world.breakBlock();
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    uint kept = world.game.inventory.countOfKind(world.game.writtenSpool(0));
    world.claim(Topic.clones, "Picking a recorded spool up again stops its clone and keeps the recording: breaking one that was set down ends the clone it started and gives back the recorded spool, not a blank one.", broke && kept == held + 1 && world.game.clones.length == 0, Measure.of("recorded spools in hand before", held), Measure.of("after breaking it", kept), Measure.of("clones after", world.game.clones.length));
    world.game.inventory = Inventory.init;
    world.game.store(world.game.writtenSpool(0));
    uint spools = world.game.inventory.countOfKind(world.game.writtenSpool(0));
    world.claim(Topic.crafting, "A recorded spool is never used up as an ingredient: with only a recorded spool, the recipe that takes a spool cannot be made.", spools > 0 && !world.game.canQueue(world.game.recipeNamed(UNSPOOL_RECIPE)), Measure.of("recorded spools held", spools), Measure.of("recipe", UNSPOOL_RECIPE));
}

void cloneBreaksSpool(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
    recordOntoSpool(world, SPOOL_WALK_SECONDS);
    walk.snapToCell(world);
    world.check(placeSpool(world, world.game.writtenSpool(0)) && world.game.clones.length == 1, "could not set the recorded spool down");
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    double needed = world.game.breakTimeOf(world.game.tables.roles.spoolItem.block).value;
    world.game.toggleRecording();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    world.game.toggleRecording();
    world.check(world.game.clones.length == 1 && world.game.inventory.countOfKind(world.game.writtenSpool(0)) == 1, "breaking the spool while recording left %zu clones", world.game.clones.length);
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool placed = placeSpool(world, world.game.writtenSpool(0));
    world.wait(2 * world.game.clones.ptr[0].tape.duration().value);
    uint carried = world.game.clones.ptr[0].inventory.countOfKind(world.game.writtenSpool(0));
    world.claim(Topic.clones, "A clone that breaks a recorded spool keeps it with its recording, and the clone that spool had started stops, as when the player breaks it.", placed && carried == 1 && world.game.clones.length == 1 && world.game.inventory.countOfKind(world.game.writtenSpool(0)) == 0, Measure.of("recorded spools the clone holds", carried), Measure.of("clones left", world.game.clones.length));
}

enum string UNSPOOL_RECIPE = "game:unwind-spool";

enum double RECORDED_SECONDS = 1.3;

void cloneLoopSeconds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.toggleRecording();
    world.press(RECORDED_SECONDS, Key.forward);
    world.game.toggleRecording();
    const(Clone)* clone = world.game.clones.ptr[world.game.clones.length - 1];
    double loop = clone.tape.duration().value;
    world.claim(Topic.clones, "A clone's loop lasts a whole number of seconds: a recording is stood out to the next whole second, so clones on loops of different lengths meet again.", fabs(loop - ceil(RECORDED_SECONDS)) < 1e-3, Measure.of("seconds recorded", RECORDED_SECONDS), Measure.of("loop", loop));
}

enum double PACE_SECONDS = 0.5;
enum Time PACE_FINE_STEP = Time(0.008f);
enum Time PACE_COARSE_STEP = Time(0.032f);

double secondsPlayed(ref const Clone clone) {
    double played = 0;
    foreach (ref frame; clone.tape.frames.slice()[0 .. clone.frame]) {
        played += frame.dt.value;
    }
    return played;
}

double playedWhileWaiting(ref Script world, Time step) {
    world.setTimestep(step);
    double before = secondsPlayed(*world.game.clones.ptr[0]);
    world.wait(PACE_SECONDS);
    return secondsPlayed(*world.game.clones.ptr[0]) - before;
}

void clonePace(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    world.wait(CLONE_WALK_SECONDS);
    world.game.toggleRecording();
    double fine = playedWhileWaiting(world, PACE_FINE_STEP);
    double coarse = playedWhileWaiting(world, PACE_COARSE_STEP);
    double slack = 2 * PACE_COARSE_STEP.value;
    world.claim(Topic.clones, "A clone plays at the pace it was recorded at, however many frames a second the game runs at.", fabs(fine - PACE_SECONDS) < slack && fabs(coarse - PACE_SECONDS) < slack, Measure.of("seconds waited", PACE_SECONDS), Measure.of("seconds played at twice the frames", fine), Measure.of("seconds played at half the frames", coarse));
}

enum double USE_BEFORE_SECONDS = 0.2;
enum double USE_AFTER_SECONDS = 0.8;
enum uint USE_LOOPS = 4;
enum uint USE_BREAKERS = 3;
enum uint SPOOL_BLANKS = 4;

void placeBreaker(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory.slots[world.game.inventory.selected] = Stack(world.game.named("ship:breaker-closed"), USE_BREAKERS);
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.step();
    world.check(world.placeBlock(), "could not put the breaker down on the ground ahead");
    world.step();
    world.check(isAimedAt(world, world.game.materialNamed("ship:breaker-closed")), "after putting a breaker down, the aim is not on it");
}

bool isAimedAt(ref Script world, Material wanted) {
    Maybe!Material seen = world.targetMaterial();
    return seen.exists && seen.value == wanted;
}

void useTurns(ref Script world) {
    placeBreaker(world);
    Material closed = world.game.materialNamed("ship:breaker-closed");
    Material open = world.game.materialNamed("ship:breaker-open");
    bool used = world.interact();
    world.step();
    bool opened = isAimedAt(world, open);
    bool again = world.interact();
    world.step();
    bool back = isAimedAt(world, closed);
    world.claim(Topic.blocks, "Using a closed breaker opens it, so its flag turns from red to white, and using it again closes it.", used && opened && again && back, Measure.of("opened", cast(int) opened), Measure.of("closed again", cast(int) back));
}

uint usesIn(ref Script world) {
    uint uses = 0;
    foreach (clone; world.game.clones.slice()) {
        foreach (ref frame; (*clone).tape.frames.slice()) {
            if (frame.use == Use.used) {
                uses += 1;
            }
        }
    }
    return uses;
}

void useClone(ref Script world) {
    placeBreaker(world);
    Material open = world.game.materialNamed("ship:breaker-open");
    world.game.toggleRecording();
    world.wait(USE_BEFORE_SECONDS);
    world.interact();
    world.wait(USE_AFTER_SECONDS);
    world.game.toggleRecording();
    bool left = isAimedAt(world, open);
    uint turns = 0;
    bool wasOpen = left;
    uint steps = cast(uint)(USE_LOOPS * (USE_BEFORE_SECONDS + USE_AFTER_SECONDS) / world.timestep.value);
    foreach (_; 0 .. steps) {
        world.step();
        if (isAimedAt(world, open) != wasOpen) {
            wasOpen = !wasOpen;
            turns += 1;
        }
    }
    world.link(Topic.clones, Topic.blocks,"A clone repeats a use: a recording in which a breaker was used once turns it once each time the clone goes through it.", left && world.game.clones.length == 1 && turns >= USE_LOOPS - 1 && turns <= USE_LOOPS + 1, Measure.of("times through the recording", USE_LOOPS), Measure.of("turns seen", turns), Measure.of("open when recording ended", cast(int) left), Measure.of("clones", world.game.clones.length), Measure.of("uses in the recording", usesIn(world)));
}

struct TapeMarks {
    uint walking;
    uint jumping;
    uint placing;
}

TapeMarks marksOn(ref const Tape tape) {
    TapeMarks found;
    foreach (ref frame; tape.frames.slice()) {
        if (frame.held.has(Key.forward)) {
            found.walking += 1;
        }
        if (frame.held.has(Key.up)) {
            found.jumping += 1;
        }
        if (frame.placed.kind != ItemKind.nothing) {
            found.placing += 1;
        }
    }
    return found;
}

MaybeIndex!uint slotWithCopy(ref Script world, uint copies) {
    uint slot = 0;
    while (slot < world.game.inventory.slots.length && !(world.game.inventory.slots[slot].tape.exists && world.game.tapes.ptr[world.game.inventory.slots[slot].tape.value].copies == copies)) {
        slot += 1;
    }
    if (slot < world.game.inventory.slots.length) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

void useSpoolCopies(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.tables.roles.spoolItem, SPOOL_BLANKS));
    world.game.store(Stack(world.game.named("base:wood-planks"), USE_BREAKERS));
    world.game.store(Stack(world.game.named("game:spool-editor"), 1));
    world.game.inventory.selected = 1;
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.game.toggleRecording();
    world.game.inventory.slots[world.game.inventory.selected] = Stack(world.game.named("base:wood-planks"), 1);
    world.press(USE_BEFORE_SECONDS, Key.forward);
    world.press(USE_BEFORE_SECONDS, Key.up);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.placeBlock(), "could not put a block down while recording");
    world.wait(USE_BEFORE_SECONDS);
    world.game.toggleRecording();
    world.wait(walk.SETTLE_SECONDS);
    world.press(USE_BEFORE_SECONDS, Key.back);
    world.wait(walk.SETTLE_SECONDS);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory.selected = 2;
    world.check(world.placeBlock(), "could not put the spool editor down");
    world.step();
    world.check(isAimedAt(world, world.game.materialNamed("game:spool-editor")), "after putting the spool editor down, the aim is not on it");
    foreach (copies; 0 .. COPIES_THAT_STAY) {
        MaybeIndex!uint holding = slotWithCopy(world, copies);
        world.check(holding.exists && holding.value < HOTBAR_SLOTS, "the spool to copy is not in the hand's row");
        if (!world.isFailed) {
            world.game.inventory.selected = holding.value;
            world.check(world.interact() && isAddedShown(world.game, &buildSpoolEditor), "using the spool editor did not open it");
            world.check(copySpool(world.game), "the spool editor made no copy");
            world.game.closeScreen();
            world.step();
        }
    }
    if (!world.isFailed) {
        TapeMarks first = marksOn(world.game.tapes.ptr[0]);
        TapeMarks once = marksOn(world.game.tapes.ptr[1]);
        TapeMarks twice = marksOn(world.game.tapes.ptr[2]);
        TapeMarks thrice = marksOn(world.game.tapes.ptr[3]);
        bool original = first.walking > 0 && first.jumping > 0 && first.placing == 1 && world.game.tapes.ptr[0].weight.exists;
        world.link(Topic.clones, Topic.gravity, "A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.", original && once == first && !world.game.tapes.ptr[1].weight.exists, Measure.of("frames walking", once.walking), Measure.of("frames jumping", once.jumping), Measure.of("blocks placed", once.placing));
        world.claim(Topic.clones, "A copy of a copy places nothing, and a copy of that no longer walks, though it still jumps.", twice.walking == first.walking && twice.placing == 0 && thrice.walking == 0 && thrice.placing == 0 && thrice.jumping == first.jumping, Measure.of("second copy places", twice.placing), Measure.of("third copy walks", thrice.walking), Measure.of("third copy jumps", thrice.jumping));
    }
}
