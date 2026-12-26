module app.scripts.signs;

import app.script : Script, degrees, named;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.machines : put;
import app.scripts.mapkeys : pressKey;
import app.scripts.savecopies : loadsBack;
import app.scripts.views : noclip;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import client.world : Placement;
import common.character.controller : MovementMode;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.game.around : BlockSpot, spotOf;
import plugins.game.input : Controls, ENTER_KEY, typeText;
import plugins.game.keys : Key;
import plugins.game.save : Writer, writeGame;
import plugins.game.signs : writtenAt;
import plugins.game.ui : Screen;

enum string SIGN = "game:sign";
enum string WORDS_WRITTEN = "Mind the step: iron below";
immutable string[2] VIEWED_WORDS = [WORDS_WRITTEN, "Closed"];
enum double SIGN_PITCH = 35;
enum double SIGN_TURN = 30;
enum float SIGN_BACK = 0.04f;

void writeOn(ref Script world, string words) {
    Controls controls = Controls.make(world.game.linkage.extras);
    world.interact();
    foreach (letter; words) {
        typeText(world.game, letter);
    }
    pressKey(world, controls, ENTER_KEY);
}

Maybe!BlockSpot setSign(ref Script world) {
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(SIGN_PITCH));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && put(world, spot.value, SIGN), "the sign was not set down");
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
        uint held = world.game.inventory.countOf(world.game.named(SIGN));
        world.claim(Topic.crafting, "A sign holds any words written on it, keeps them in a save and gives them up when it is broken, which gives the sign back.", first && kept && broken && held == 1 && writtenAt(world.game, at.value).length == 0, Measure.of("written as typed", first), Measure.of("the same after loading", kept), Measure.of("signs in hand", held));
    }
}

void signView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    foreach (words; VIEWED_WORDS) {
        if (setSign(view).exists) {
            writeOn(view, words);
        }
        view.look(degrees(SIGN_TURN), degrees(-SIGN_PITCH));
    }
    view.look(degrees(-1.5 * SIGN_TURN), degrees(SIGN_PITCH / 2));
    view.mode(MovementMode.noclip);
    noclip(view, SIGN_BACK, Key.back);
    view.wait(1);
}
