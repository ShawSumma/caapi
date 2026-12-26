module app.scripts.finishes;

import app.script : Script, degrees, named, recipeNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.savecopies : loadsBack;
import app.scripts.tests : MINING_SLACK_SECONDS, secondsOf;
import app.scripts.views : noclip;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.finish : Finish, UNDYED, USUAL_MAKE;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.game.around : BlockSpot, spotOf;
import plugins.game.bindings : Rules;
import plugins.game.crafts : craft;
import plugins.game.finishing : dyeOf, finishAt;
import plugins.game.hud : LINE_CAPACITY, stackName;
import plugins.game.keys : Key;
import plugins.game.save : Writer, writeGame;
import plugins.game.ui : Click, UiAction, UiKind;

enum string CARPET = "base:carpet";
enum string DYE = "game:moss-dye";
enum string OTHER_DYE = "game:rust-dye";
enum string CHERRY = "base:cherry-wood";
enum string PLANKS = "base:wood-planks";
enum string PLANKS_RECIPE = "game:planks";
enum double FINISH_PITCH = 35;

void dyed(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named(CARPET), 1);
    world.game.inventory.slots[1] = Stack(world.game.named(DYE), 1);
    world.game.inventory.slots[HOTBAR_SLOTS] = Stack(world.game.named(OTHER_DYE), 1);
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
        ubyte wanted = dyeOf(world.game, world.game.named(DYE));
        bool taken = finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value).dye == wanted && world.game.inventory.countOf(world.game.named(DYE)) == 0;
        Writer writer;
        writeGame(world.game, writer);
        bool kept = loadsBack(world, writer) && finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value).dye == wanted;
        writer.bytes.release();
        world.step();
        world.check(world.breakBlock(), "the carpet was not broken");
        Stack loose = Stack.ofFinish(world.game.named(CARPET), 1, Finish(USUAL_MAKE, wanted));
        bool held = world.game.inventory.countOfKind(loose) == 1;
        Finish left = finishAt(world.game, at, world.game.materialAt(at.chunk, at.cell).value);
        uint slot = 0;
        while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != world.game.named(CARPET)) {
            slot += 1;
        }
        UiAction pick = {kind: UiKind.slot, index: HOTBAR_SLOTS};
        UiAction drop = {kind: UiKind.slot, index: slot};
        world.game.apply(pick, Click.primary);
        world.game.apply(drop, Click.primary);
        bool again = world.game.inventory.slots[slot].finish.dye == dyeOf(world.game, world.game.named(OTHER_DYE)) && world.game.carried.isEmpty;
        world.claim(Topic.crafting, "Carpet takes any dye: used on a block of it the dye is spent and the block keeps its color in a save and in the hand, and a dye dropped on it in the inventory dyes it again.", taken && kept && held && left.dye == UNDYED && again, Measure.of("dyed where it lay", taken), Measure.of("the same after loading", kept), Measure.of("dyed in the hand", held), Measure.of("dyed again in the inventory", again));
    }
}

void made(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.named(CHERRY), 1));
    bool queued = world.game.craft(world.game.recipeNamed(PLANKS_RECIPE));
    world.wait(secondsOf(world, PLANKS_RECIPE) + MINING_SLACK_SECONDS);
    uint slot = 0;
    while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != world.game.named(PLANKS)) {
        slot += 1;
    }
    world.check(slot < HOTBAR_SLOTS, "no planks were made");
    if (!world.isFailed) {
        char[LINE_CAPACITY] buffer;
        const(char)[] name = stackName(world.game, world.game.inventory.slots[slot], buffer[]);
        world.claim(Topic.crafting, "Planks take after the wood they are cut from.", queued && name == "cherry wood planks", Measure.of("made from cherry wood", name));
    }
}

immutable Finish[4] SHOWN_FINISHES = [Finish(USUAL_MAKE, UNDYED), Finish(2, UNDYED), Finish(6, UNDYED), Finish(USUAL_MAKE, 6)];
enum double SHOWN_TURN = 26;
enum float SHOWN_BACK = 0.05f;

void finishView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.look(degrees(-SHOWN_TURN * 1.5), degrees(FINISH_PITCH));
    foreach (index, finish; SHOWN_FINISHES) {
        view.game.inventory.slots[0] = Stack.ofFinish(view.game.named(PLANKS), 1, finish);
        view.material(1);
        view.step();
        view.check(view.placeBlock(), "the block was not set down");
        view.look(degrees(SHOWN_TURN), degrees(0));
    }
    view.look(degrees(-SHOWN_TURN * 2.5), degrees(-FINISH_PITCH / 3));
    view.mode(MovementMode.noclip);
    noclip(view, SHOWN_BACK, Key.back);
    foreach (index, finish; SHOWN_FINISHES) {
        view.game.inventory.slots[index] = Stack.ofFinish(view.game.named(CARPET), 1, Finish(finish.make, cast(ubyte)(index + 1)));
    }
    view.step();
}
