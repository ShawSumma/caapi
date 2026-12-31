module check.save;

import core.stdc.math : fabs;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : higherOf;
import base.readiness : Readiness;
import base.vector3 : Vec3, dot;
import check.bench : hotspotsOf;
import check.claims : Measure, Topic, claim, link;
import check.clone : GIVEN_BLOCKS;
import check.doses : StarterDose, starterDose;
import check.gene : SHELF_CELLS, SHELF_FRAGMENTS, ruleDoing, synthesisDoing;
import check.recipes : MINING_SLACK_SECONDS, planksRecipe, recipeAt, secondsOf;
import check.script : Script, degrees;
import check.signals : OUTRUN_SECONDS, OUTRUN_SPEED;
import walk = check.walk : AHEAD_DEGREES, apartOn;
import client.structures : StructureProblem;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import geometry.lorentz : Point, Shift = Motion;
import plugins.clones.clones : toggleRecording;
import plugins.controls.bindings : Rules;
import plugins.controls.config : ClientConfig, Setting, choicesOf;
import plugins.controls.input : Controls;
import plugins.controls.keys : FrameInput, Key;
import plugins.crafting.crafts : cancelCraft, craft;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.map.marks : leadToNextMark, toggleMark;
import plugins.map.walked : wayAhead;
import plugins.pharmacology.compounds : chooseCompound, dropsInDose, keepCompound, synthesize;
import plugins.pharmacology.doses : dosesHeld, dropsHeld;
import plugins.pharmacology.molecule : Fragment, Molecule, conjugated, withFragment;
import plugins.pharmacology.panels : acting;
import plugins.pharmacology.state : compounds, organism, pharma, pharmacy;
import plugins.pharmacology.synthesis : Reaction;
import plugins.screens.hud : Hud;
import plugins.screens.ui : Click, Screen, UiKind;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure;
import plugins.session.save : SAVE_FORMAT, SaveData, SaveHeader, Writer, applyEdits, applyState, entryOf, freshName, isSnapshot, latestOf, readGame, snapshotName, writeGame;
import plugins.session.worldmenu : SaveEntry, SaveName, SaveState;

enum uint MENU_WIDTH = 1280;
enum uint MENU_HEIGHT = 720;
enum double SAVED_YAW = 70;
enum double SAVED_PITCH = 25;
enum float SAVED_FACING_SLACK = 1e-4f;

float largestDifference(Shift!float a, Shift!float b) {
    float most = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            most = higherOf(most, cast(float) fabs(a.m.c[column][row] - b.m.c[column][row]));
        }
    }
    return most;
}

void saveOutrun(ref Script world) {
    world.defaultWorld();
    world.live();
    world.mode(MovementMode.noclip);
    world.game.character.noclipSpeed = OUTRUN_SPEED;
    world.hold(Key.forward);
    world.wait(OUTRUN_SECONDS);
    world.release(Key.forward);
    world.look(degrees(SAVED_YAW), degrees(SAVED_PITCH));
    world.step();
    Position before = world.game.characterState.position;
    Vec3!float facing = world.game.camera.forward();
    Writer writer;
    writeGame(world.game, writer);
    Worldgen worldgen = world.game.world.graph.worldgen;
    world.game.rebuildWorld(worldgen);
    world.game.startOver();
    SaveData saved;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, saved);
    world.check(problem is null, "the save written while outrunning the loading could not be read: it %s", problem);
    if (problem is null) {
        applyEdits(world.game, saved);
        StructureProblem placed = placeStructure(world.game);
        world.check(!placed.isPresent, "%s", placed.text.ptr);
        applyState(world.game, saved);
        Position after = world.game.characterState.position;
        float apart = largestDifference(before.local, after.local);
        world.link(Topic.saves, Topic.world, "A game saved while the body outruns the loading of the world comes back with the body where it was: in the same node, its frame the same.", after.node == before.node && apart < 1e-4f, Measure.of("seconds flown at full speed first", OUTRUN_SECONDS), Measure.of("same node", after.node == before.node), Measure.of("largest difference in its frame", apart));
        float turned = 1 - facing.dot(world.game.camera.forward());
        world.claim(Topic.saves, "A game comes back looking the way it looked when it was saved.", turned < SAVED_FACING_SLACK, Measure.of("one less the cosine between the views", turned));
    }
    saved.release();
    writer.bytes.release();
}

void saveSettings(ref Script world) {
    uint compared = 0;
    uint kept = 0;
    foreach (index; 0 .. Setting.max + 1) {
        Setting setting = cast(Setting) index;
        foreach (choice; 0 .. choicesOf(setting).length) {
            ClientConfig config = ClientConfig.make(world.game.linkage.extras);
            config.set(setting, choice);
            Array!char text;
            config.write(world.game.linkage.extras, text);
            ClientConfig read = ClientConfig.fromText(world.game.linkage.extras, text.slice());
            text.release();
            compared += 1;
            if (config.valueOf(setting) == choice && read.valueOf(setting) == choice) {
                kept += 1;
            }
        }
    }
    world.claim(Topic.saves, "Every choice on the settings screen is still chosen when the settings are read back.", compared > 0 && kept == compared, Measure.of("choices", compared), Measure.of("read back", kept));
}

enum uint OLDER_SAVE_FORMAT = 16;

void saveList(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(1);
    Writer writer;
    writeGame(world.game, writer);
    Maybe!SaveEntry first = entryOf("plane-1", writer.bytes.slice());
    world.check(first.exists && first.value.state == SaveState.playable, "a save just written does not list as playable");
    if (!world.isFailed) {
        world.check(first.value.worldName() == "plane" && first.value.rules == world.game.rules && first.value.time == world.game.time, "the listed save says %.*s, %s mode, %.2fs played", cast(int) first.value.worldName().length, first.value.worldName().ptr, textFor(first.value.rules == Rules.creative, "creative", "survival"), cast(double) first.value.time.value);
        Array!SaveEntry saves;
        saves.append(first.value);
        SaveName next = freshName(saves.slice(), "plane");
        world.check(next.slice() == "plane-2", "the next fresh name after plane-1 is %.*s", cast(int) next.length, next.text.ptr);
        SaveEntry newer = first.value;
        newer.name = next;
        newer.savedAt = first.value.savedAt + 1;
        saves.append(newer);
        MaybeIndex!uint latest = latestOf(saves.slice(), "plane", world.game.rules);
        world.check(latest == MaybeIndex!uint.of(1), "the latest plane save is not the newer one");
        Rules other = Rules.creative;
        if (world.game.rules == Rules.creative) {
            other = Rules.survival;
        }
        world.check(!latestOf(saves.slice(), "plane", other).exists, "a save of the other mode was taken as the latest");
        SaveEntry snapshot = newer;
        snapshot.name = snapshotName(saves.slice(), "plane");
        snapshot.savedAt = newer.savedAt + 1;
        saves.append(snapshot);
        world.check(isSnapshot(snapshot) && !isSnapshot(newer), "the snapshot %.*s is not told from the save %.*s", cast(int) snapshot.name.length, snapshot.name.text.ptr, cast(int) newer.name.length, newer.name.text.ptr);
        world.check(latestOf(saves.slice(), "plane", world.game.rules) == MaybeIndex!uint.of(1), "a snapshot was taken as the latest save to go on with");
        (cast(SaveHeader*) writer.bytes.ptr).format = OLDER_SAVE_FORMAT;
        Maybe!SaveEntry older = entryOf("plane-old", writer.bytes.slice());
        world.check(older.exists && older.value.state == SaveState.otherVersion, "a save of an older format does not list as from another version");
        world.game.worlds.saves.release();
        world.game.worlds.saves = saves;
        world.game.openScreen(Screen.menu);
        Hud hud;
        Controls controls = Controls.make(world.game.linkage.extras);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint listed = hotspotsOf(hud, UiKind.pickSave);
        world.claim(Topic.screens, "The menu lists every saved world, each as one row to pick.", listed == saves.length, Measure.of("saves", saves.length), Measure.of("rows to pick", listed));
        hud.release();
    }
    writer.bytes.release();
}

void saveOtherFormat(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Writer writer;
    writeGame(world.game, writer);
    (cast(SaveHeader*) writer.bytes.ptr).format = SAVE_FORMAT + 1;
    Maybe!SaveEntry other = entryOf("plane-other", writer.bytes.slice());
    bool another = other.exists && other.value.state == SaveState.otherVersion;
    SaveData refused;
    const(char)* refusal = readGame(writer.bytes.slice(), world.game, refused);
    refused.release();
    world.claim(Topic.saves, "A save of another save format lists as from another version and is refused when it is loaded.", another && refusal !is null, Measure.of("listed as another version", another), Measure.of("refused", refusal !is null));
    writer.bytes.release();
}

enum uint SAVED_WOOD = 2;
enum uint CARRIED_DIRT = 3;

void queuePlanksTwice(ref Script world, Item wood) {
    world.game.inventory = Inventory.init;
    world.game.store(Stack(wood, SAVED_WOOD));
    world.check(world.game.craft(planksRecipe(world)) && world.game.craft(planksRecipe(world)), "could not queue planks twice from %u wood", SAVED_WOOD);
}

void saveQueue(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Item wood = itemOf(world.base.spruceLog);
    Item planks = itemOf(world.base.woodPlanks);
    Item dirt = itemOf(world.base.dirt);
    queuePlanksTwice(world, wood);
    Molecule pressed = starterDose(world.content.pharmacy.starter.genome, StarterDose.opensMist).molecule;
    world.game.keepCompound(pressed, dropsInDose(world.game), 0);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    world.check(world.game.synthesize(synthesisDoing(world, Reaction.press)), "could not queue a pressing after the planks");
    world.step();
    size_t queued = world.game.crafts.length;
    world.check(queued == 3 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.crafts.ptr[1].started == Readiness.pending && world.game.inventory.countOf(wood) == 0 && dropsHeld(world.game, pressed) == 0, "the first planks did not start alone on the first step with all %zu steps paid for", queued);
    world.game.carried = Stack(dirt, CARRIED_DIRT);
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
    copy.supply = ChunkSupply.onDemand;
    copy.rules = Rules.creative;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save written with work queued did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        applyState(copy, data);
        size_t alike = 0;
        foreach (index, ref crafting; copy.crafts.slice()) {
            if (index < queued && crafting == world.game.crafts.ptr[index]) {
                alike += 1;
            }
        }
        uint waiting = 0;
        foreach (ref job; copy.jobs.slice()) {
            waiting += job.held.countOf(wood);
        }
        world.link(Topic.saves, Topic.crafting, "A save keeps the crafting queue: every step in its order, with what it has taken, what its job still holds and the time it has left.", copy.crafts.length == queued && alike == queued && copy.jobs.length == world.game.jobs.length && waiting == SAVED_WOOD - 1, Measure.of("steps queued", queued), Measure.of("steps loaded back the same", alike), Measure.of("wood still held by a job", waiting));
        world.claim(Topic.saves, "A stack that was being carried between slots when the game was saved is in the inventory when the save is loaded.", copy.carried.isEmpty && copy.inventory.countOf(dirt) == CARRIED_DIRT, Measure.of("carried", CARRIED_DIRT), Measure.of("in the inventory after loading", copy.inventory.countOf(dirt)));
        world.check(data.time.value == world.game.time.value && data.time.value > 0, "the save holds the clock at %.3f s, the game is at %.3f s", data.time.value, world.game.time.value);
        copy.cancelCraft(0);
        world.link(Topic.saves, Topic.crafting, "Cancelling a step that was loaded from a save gives back what it had taken.", copy.crafts.length == queued - 1 && copy.inventory.countOf(wood) == 1, Measure.of("steps left queued", copy.crafts.length), Measure.of("wood back in the inventory", copy.inventory.countOf(wood)));
        double left = secondsOf(world, planksRecipe(world)) + ruleDoing(world, Reaction.press).time.value + MINING_SLACK_SECONDS;
        while (left > 0) {
            copy.step(FrameInput.init, world.timestep);
            left -= world.timestep.value;
        }
        uint yield = recipeAt(world, planksRecipe(world)).yield;
        world.link(Topic.saves, Topic.crafting, "Work that was loaded from a save is done as it would have been.", copy.crafts.length == 0 && copy.inventory.countOf(planks) == yield && copy.compounds.length == 1 && dosesHeld(copy, pressed) == 1, Measure.of("steps left queued", copy.crafts.length), Measure.of("planks made", copy.inventory.countOf(planks)), Measure.of("predicted", yield));
    }
    data.release();
    copy.release();
    writer.bytes.release();
}

void saveLostRecipe(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item wood = itemOf(world.base.spruceLog);
    queuePlanksTwice(world, wood);
    world.step();
    world.check(world.game.crafts.length == 2 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(wood) == 0, "the first planks did not start with both woods out of the inventory");
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
    copy.supply = ChunkSupply.onDemand;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save written with planks queued did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        foreach (ref step; data.steps.slice()) {
            step.recipe = cast(uint) copy.crafting.recipes.length;
        }
        applyState(copy, data);
        world.link(Topic.saves, Topic.crafting, "A queued step whose recipe the loaded content does not define is dropped when the save is loaded, and what its job held and had taken goes back to the inventory.", copy.crafts.length == 0 && copy.jobs.length == 0 && copy.inventory.countOf(wood) == SAVED_WOOD, Measure.of("steps saved", world.game.crafts.length), Measure.of("steps loaded", copy.crafts.length), Measure.of("wood saved in the queue", SAVED_WOOD), Measure.of("wood in the inventory after loading", copy.inventory.countOf(wood)));
    }
    data.release();
    copy.release();
    writer.bytes.release();
}

enum uint MADE_MARK = 1;
enum float SAVE_WALK = 0.5f;
enum double SAVE_STROLL_SECONDS = 1;
enum float SAVE_PLACE_TOLERANCE = 1e-3f;

void saveRoundTrip(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(SAVE_WALK / walk.NOCLIP_SPEED, Key.forward);
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.press(SAVE_STROLL_SECONDS, Key.forward);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "placed a block to save");
    world.dose(StarterDose.opensMist);
    world.wait(1);
    world.game.toggleMark();
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    world.game.marks.ptr[MADE_MARK].name.append('a');
    world.game.toggleRecording();
    world.press(SAVE_STROLL_SECONDS, Key.forward);
    world.game.toggleRecording();
    world.game.storeInto(world.game.clones.ptr[0].inventory, Stack(itemOf(world.base.woodPlanks), GIVEN_BLOCKS));
    world.game.clones.ptr[0].name.append('b');
    Molecule desk = conjugated(Molecule.init).withFragment(SHELF_CELLS[1], Fragment.of(SHELF_FRAGMENTS[1]));
    world.game.pharma.catalog.molecule = desk;
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
    copy.supply = ChunkSupply.onDemand;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        applyState(copy, data);
        world.claim(Topic.saves, "A save keeps every block the player changed.", copy.world.graph.edits.cellCount == world.game.world.graph.edits.cellCount, Measure.of("blocks changed", world.game.world.graph.edits.cellCount), Measure.of("loaded back", copy.world.graph.edits.cellCount));
        world.claim(Topic.saves, "A save keeps the inventory.", copy.inventory == world.game.inventory);
        world.claim(Topic.saves, "A save keeps the shape set on the catalog desk.", copy.pharma.catalog.molecule == desk);
        world.claim(Topic.saves, "A save keeps what is in the body.", copy.organism.body.count == world.game.organism.body.count && copy.organism.body.species.ptr[0].blood == world.game.organism.body.species.ptr[0].blood, Measure.of("compounds in the body", world.game.organism.body.count));
        Position here = world.game.characterState.position;
        Position there = copy.characterState.position;
        float apart = (here.local * Point!float.origin()).distance(there.local * Point!float.origin());
        world.claim(Topic.saves, "A save keeps where the player stands.", here.node == there.node && apart < SAVE_PLACE_TOLERANCE, Measure.of("came back this far away", apart));
        float markApart = float.infinity;
        if (copy.marks.length == 2 && copy.marks.ptr[MADE_MARK].at.node == world.game.marks.ptr[MADE_MARK].at.node && copy.marks.ptr[MADE_MARK].name == world.game.marks.ptr[MADE_MARK].name) {
            markApart = (copy.marks.ptr[MADE_MARK].at.local * Point!float.origin()).distance(world.game.marks.ptr[MADE_MARK].at.local * Point!float.origin());
        }
        size_t framesKept = 0;
        uint carried = 0;
        float startApart = float.infinity;
        if (copy.clones.length == 1 && copy.clones.ptr[0].name == world.game.clones.ptr[0].name) {
            framesKept = copy.clones.ptr[0].tape.frames.length;
            carried = copy.clones.ptr[0].inventory.countOf(itemOf(world.base.woodPlanks));
            startApart = apartOn(world, world.game.clones.ptr[0].tape.start.position, copy.clones.ptr[0].tape.start.position);
        }
        world.link(Topic.saves, Topic.clones, "A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.", copy.clones.length == world.game.clones.length && framesKept == world.game.clones.ptr[0].tape.frames.length && carried == GIVEN_BLOCKS && startApart < SAVE_PLACE_TOLERANCE, Measure.of("clones loaded back", copy.clones.length), Measure.of("frames", framesKept), Measure.of("blocks it holds", carried), Measure.of("start came back this far", startApart));
        world.link(Topic.saves, Topic.navigation, "A save keeps the player's marks, their names and which one the map leads to.", markApart < SAVE_PLACE_TOLERANCE && copy.areas.target.exists && copy.areas.target == world.game.areas.target, Measure.of("marks loaded back", copy.marks.length), Measure.of("mark came back this far from where it was", markApart));
        copy.step(FrameInput.init, world.timestep);
        world.link(Topic.saves, Topic.navigation, "A save keeps where the player walked, so the way shown is as long after loading as it was before.", wayAhead(world.game).length > 0 && copy.walked.crumbs.length == world.game.walked.crumbs.length && copy.walked.links.length == world.game.walked.links.length && wayAhead(copy).length == wayAhead(world.game).length, Measure.of("steps of the way before", wayAhead(world.game).length), Measure.of("after", wayAhead(copy).length));
    }
    Game other = Game.make(Worldgen.fromWorld(&world.game.plugins.worlds.ptr[0]), config.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
    SaveData refused;
    world.claim(Topic.saves, "A save made in one world does not load into another.", readGame(writer.bytes.slice(), other, refused) !is null);
    refused.release();
    other.release();
    data.release();
    copy.release();
    writer.bytes.release();
}
