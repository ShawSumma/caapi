module app.scripts.tags;

import core.stdc.math : fabs;
import app.script : Script, degrees, named;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : USE_LOOK_DOWN;
import walk = app.scripts.walk;
import common.worldgen.generation : Worldgen;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.game.around : BlockSpot;
import plugins.game.clones : toggleRecording;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.game.tags : Origin, PLACED_BY_YOU, TAG_CAPACITY, Tag, tagOf, tagText;

enum string TAGGED_BLOCK = "base:wood-planks";
enum uint TAGGED_BLOCKS = 3;
enum double TAG_RECORD_SECONDS = 0.5;
enum double TAG_CLONE_SECONDS = 3;
enum uint TAG_EMPTY_SLOT = 5;
enum string TAG_BY_YOU = "tag: set down by you";
enum string TAG_AS_MADE = "tag: part of the place as it was made";

bool isBeginning(const(char)[] text, const(char)[] start) {
    return text.length >= start.length && text[0 .. start.length] == start;
}

void tagsReader(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named(TAGGED_BLOCK), TAGGED_BLOCKS);
    world.material(1);
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.step();
    world.material(TAG_EMPTY_SLOT);
    bool without = world.interact();
    size_t silent = world.game.notes.length;
    Tag ground = tagOf(world.game, BlockSpot(world.game.machine, world.game.machineCell));
    world.game.store(Stack(world.game.tables.roles.tagReaderItem, 1));
    bool readGround = world.interact();
    char[TAG_CAPACITY] buffer;
    bool saidGround = readGround && world.game.notes.length > silent && isBeginning(world.game.notes.ptr[world.game.notes.length - 1].written(), TAG_AS_MADE);
    world.material(1);
    world.check(world.placeBlock(), "could not set a block down");
    float placedAt = world.game.time.value;
    world.step();
    world.material(TAG_EMPTY_SLOT);
    bool readOwn = world.interact();
    BlockSpot own = BlockSpot(world.game.machine, world.game.machineCell);
    bool saidOwn = readOwn && isBeginning(world.game.notes.ptr[world.game.notes.length - 1].written(), TAG_BY_YOU);
    Tag mine = tagOf(world.game, own);
    world.claim(Topic.blocks, "With a tag reader, using a block with an empty hand tells who set it down and when, and says of the ground that it was there as the place was made; without one it tells nothing.", !without && ground.origin == Origin.asMade && saidGround && saidOwn && mine.origin == Origin.placed && mine.placing.by.clone == PLACED_BY_YOU && fabs(mine.placing.when.value - placedAt) < 1, Measure.of("read without the reader", cast(int) without), Measure.of("set down at", placedAt), Measure.of("the tag says", mine.placing.when.value));
    world.material(1);
    world.game.toggleRecording();
    world.game.inventory.slots[0] = Stack(world.game.named(TAGGED_BLOCK), 1);
    world.wait(TAG_RECORD_SECONDS);
    world.check(world.placeBlock(), "could not set a block down while recording");
    world.wait(TAG_RECORD_SECONDS);
    world.game.toggleRecording();
    world.check(world.game.clones.length == 1, "recording did not set a clone going");
    if (!world.isFailed) {
        world.game.storeInto(world.game.clones.ptr[0].inventory, Stack(world.game.named(TAGGED_BLOCK), 1));
        size_t before = world.game.placings.length;
        world.wait(TAG_CLONE_SECONDS);
        uint byClone = 0;
        BlockSpot theirs;
        foreach (ref placing; world.game.placings.slice()) {
            if (placing.by.clone == world.game.clones.ptr[0].id) {
                byClone += 1;
                theirs = placing.at;
            }
        }
        Tag cloned = tagOf(world.game, theirs);
        const(char)[] said = tagText(cloned, buffer[]);
        world.link(Topic.clones, Topic.blocks, "A block a clone set down is tagged as that clone's.", byClone == 1 && cloned.origin == Origin.placed && !isBeginning(said, TAG_BY_YOU), Measure.of("blocks tagged to the clone", byClone), Measure.of("the tag", said));
        Writer writer;
        writeGame(world.game, writer);
        SaveData data;
        const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
        world.check(problem is null, "a save with tagged blocks does not read back: it %s", problem);
        if (!world.isFailed) {
            size_t kept = world.game.placings.length;
            Worldgen same = world.game.world.graph.worldgen;
            world.game.rebuildWorld(same);
            world.game.startOver();
            applyEdits(world.game, data);
            world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
            applyState(world.game, data);
            Tag loaded = tagOf(world.game, own);
            world.link(Topic.saves, Topic.blocks, "Who set each block down is in the save.", world.game.placings.length == kept && loaded.origin == Origin.placed && loaded.placing.by.clone == PLACED_BY_YOU, Measure.of("tags before", kept), Measure.of("tags after", world.game.placings.length));
        }
        data.release();
        writer.bytes.release();
    }
}
