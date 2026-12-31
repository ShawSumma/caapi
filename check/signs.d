module check.signs;

import base.maybe : Maybe;
import check.claims : Measure, Topic, claim;
import check.machines : put;
import check.savecopies : loadsBack;
import check.script : Script, degrees;
import walk = check.walk;
import client.world : Placement;
import plugins.controls.input : Controls, ENTER_KEY, typeText;
import plugins.controls.keys : KeyStroke;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : itemOf;
import plugins.mining.around : BlockSpot, spotOf;
import plugins.screens.ui : Screen;
import plugins.session.save : Writer, writeGame;
import plugins.signs.signs : writtenAt;

enum string WORDS_WRITTEN = "Mind the step: iron below";
enum double SIGN_PITCH = 35;

void writeOn(ref Script world, string words) {
    Controls controls = Controls.make(world.game.linkage.extras);
    world.interact();
    foreach (letter; words) {
        typeText(world.game, letter);
    }
    controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
    controls.keyUp(world.game, ENTER_KEY);
}

Maybe!BlockSpot setSign(ref Script world) {
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(SIGN_PITCH));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && put(world, spot.value, world.blocks.sign), "the sign was not set down");
    if (world.isFailed) {
        return Maybe!BlockSpot.init;
    } else {
        world.step();
        return Maybe!BlockSpot.of(spotOf(world.game, spot.value));
    }
}

void written(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Maybe!BlockSpot at = setSign(world);
    if (at.exists) {
        writeOn(world, WORDS_WRITTEN);
        bool first = writtenAt(world.game, at.value) == WORDS_WRITTEN && world.game.screen == Screen.none;
        Writer writer;
        writeGame(world.game, writer);
        bool kept = loadsBack(world, writer) && writtenAt(world.game, at.value) == WORDS_WRITTEN;
        writer.bytes.release();
        world.step();
        bool broken = world.breakBlock();
        uint held = world.game.inventory.countOf(itemOf(world.blocks.sign));
        world.claim(Topic.crafting, "A sign holds any words written on it, keeps them in a save and gives them up when it is broken, which gives the sign back.", first && kept && broken && held == 1 && writtenAt(world.game, at.value).length == 0, Measure.of("written as typed", first), Measure.of("the same after loading", kept), Measure.of("signs in hand", held));
    }
}
