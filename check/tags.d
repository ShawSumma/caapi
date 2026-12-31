module check.tags;

import core.stdc.math : fabs;
import check.claims : Measure, Topic, claim, link;
import check.clone : USE_LOOK_DOWN;
import check.savecopies : loadsBack;
import check.script : Script, degrees;
import walk = check.walk;
import plugins.clones.clones : toggleRecording;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : itemOf;
import plugins.mining.around : BlockSpot;
import plugins.session.save : Writer, writeGame;
import plugins.tags.tags : Origin, PLACED_BY_YOU, TAG_CAPACITY, Tag, tagOf, tagText;

enum uint TAGGED_BLOCKS = 3;
enum double TAG_RECORD_SECONDS = 0.5;
enum double TAG_CLONE_SECONDS = 3;
enum uint TAG_EMPTY_SLOT = 5;
enum string TAG_BY_YOU = "Placed by you";
enum string TAG_AS_MADE = "This block has always been here.";

bool isBeginning(const(char)[] text, const(char)[] start) {
    return text.length >= start.length && text[0 .. start.length] == start;
}

void tagsReader(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(itemOf(world.base.woodPlanks), TAGGED_BLOCKS);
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
    world.game.inventory.slots[0] = Stack(itemOf(world.base.woodPlanks), 1);
    world.wait(TAG_RECORD_SECONDS);
    world.check(world.placeBlock(), "could not set a block down while recording");
    world.wait(TAG_RECORD_SECONDS);
    world.game.toggleRecording();
    world.check(world.game.clones.length == 1, "recording did not set a clone going");
    if (!world.isFailed) {
        world.game.storeInto(world.game.clones.ptr[0].inventory, Stack(itemOf(world.base.woodPlanks), 1));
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
        size_t kept = world.game.placings.length;
        if (loadsBack(world, writer)) {
            Tag loaded = tagOf(world.game, own);
            world.link(Topic.saves, Topic.blocks, "Who set each block down is in the save.", world.game.placings.length == kept && loaded.origin == Origin.placed && loaded.placing.by.clone == PLACED_BY_YOU, Measure.of("tags before", kept), Measure.of("tags after", world.game.placings.length));
        }
        writer.bytes.release();
    }
}
