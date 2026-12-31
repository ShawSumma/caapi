module check.finishes;

import base.maybe : Maybe;
import check.claims : Measure, Topic, claim;
import check.recipes : MINING_SLACK_SECONDS, planksRecipe, secondsOf;
import check.savecopies : loadsBack;
import check.script : Script, degrees;
import walk = check.walk;
import client.world : Placement;
import common.finish : Finish, UNDYED, USUAL_MAKE;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafts : craft;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.finishes.finishing : finishAt, nextDye;
import plugins.mining.around : BlockSpot, spotOf;
import plugins.screens.hud : LINE_CAPACITY, stackName;
import plugins.screens.ui : Click, UiAction, UiKind;
import plugins.session.save : Writer, writeGame;

enum double FINISH_PITCH = 35;

void dyed(ref Script world) {
    Item carpet = itemOf(world.base.carpet);
    Item dye = world.wares.dye;
    Stack first = nextDye(world.game, Stack.init, 1);
    Stack second = nextDye(world.game, first, 1);
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(carpet, 1);
    world.game.inventory.slots[1] = first;
    world.game.inventory.slots[HOTBAR_SLOTS] = second;
    world.material(1);
    world.look(degrees(0), degrees(FINISH_PITCH));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.placeBlock(), "the carpet was not set down");
    if (!world.isFailed) {
        BlockSpot at = spotOf(world.game, spot.value);
        world.step();
        world.material(2);
        world.interact();
        ubyte wanted = first.finish.dye;
        bool taken = finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value).dye == wanted && world.game.inventory.countOf(dye) == 1;
        Writer writer;
        writeGame(world.game, writer);
        bool kept = loadsBack(world, writer) && finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value).dye == wanted;
        writer.bytes.release();
        world.step();
        world.check(world.breakBlock(), "the carpet was not broken");
        Stack loose = Stack.ofFinish(carpet, 1, Finish(USUAL_MAKE, wanted));
        bool held = world.game.inventory.countOfKind(loose) == 1;
        Finish left = finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value);
        uint slot = 0;
        while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != carpet) {
            slot += 1;
        }
        UiAction pick = {kind: UiKind.slot, index: HOTBAR_SLOTS};
        UiAction drop = {kind: UiKind.slot, index: slot};
        world.game.apply(pick, Click.primary);
        world.game.apply(drop, Click.primary);
        bool again = world.game.inventory.slots[slot].finish.dye == second.finish.dye && world.game.carried.isEmpty;
        world.claim(Topic.crafting, "Carpet takes any dye: used on a block of it the dye is spent and the block keeps its color in a save and in the hand, and a dye dropped on it in the inventory dyes it again.", taken && kept && held && left.dye == UNDYED && again, Measure.of("dyed where it lay", taken), Measure.of("the same after loading", kept), Measure.of("dyed in the hand", held), Measure.of("dyed again in the inventory", again));
    }
}

void made(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.game.store(Stack(itemOf(world.base.cherryLog), 1));
    bool queued = world.game.craft(planksRecipe(world));
    world.wait(secondsOf(world, planksRecipe(world)) + MINING_SLACK_SECONDS);
    uint slot = 0;
    while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != itemOf(world.base.woodPlanks)) {
        slot += 1;
    }
    world.check(slot < HOTBAR_SLOTS, "no planks were made");
    if (!world.isFailed) {
        char[LINE_CAPACITY] buffer;
        const(char)[] name = stackName(world.game, world.game.inventory.slots[slot], buffer[]);
        world.claim(Topic.crafting, "Planks take after the wood they are cut from.", queued && name == "cherry wood planks", Measure.of("made from cherry wood", name));
    }
}
