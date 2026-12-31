module check.pictures;

import core.stdc.stdio : fprintf, stderr, stdout;
import core.stdc.stdlib : free, malloc;
import base.maybe : Maybe;
import base.units : Time;
import bindings.platform : VkExtent2D;
import caapi.content : Content;
import caapi.pictures : Drawn, drawSettled, settleWorld, writePicture;
import check.claims : Ledger;
import check.options : Arguments;
import check.script : NamedScript, Script;
import client.arguments : ExitStatus, exitStatus;
import client.graphics.renderer : Renderer;
import client.structures : StructureProblem;
import client.system : makeParentDirectories;
import client.tasks : usableWorkers;
import common.settings : CHUNK_DIMENSION;
import plugins.controls.config : ClientConfig;
import plugins.controls.input : Controls;
import plugins.screens.hud : Box, Hud;
import plugins.screens.markers : buildMarkers;
import plugins.screens.ui : UiAction;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure, worldgenOf;
import plugins.session.worldmenu : WorldPick;

ExitStatus offscreen(alias work)(Content* content, VkExtent2D extent, Maybe!float scale = Maybe!float.init) {
    Renderer* renderer = cast(Renderer*) malloc(Renderer.sizeof);
    *renderer = Renderer.init;
    if (scale.exists) {
        renderer.swapchain.scaleSetting = scale.value;
    }
    const(char)* problem = renderer.setupOffscreen(extent, CHUNK_DIMENSION, content.worlds.loaded.materials);
    ExitStatus status = ExitStatus.failed;
    if (problem !is null) {
        fprintf(stderr, "%s\n", problem);
    } else {
        status = work(*renderer);
        renderer.cleanup();
    }
    free(renderer);
    return status;
}

ExitStatus playing(alias play)(Content* content) {
    Game game = Game.make(content.worlds.worldgenOf(WorldPick.init), ClientConfig.init.reach, &content.worlds, &content.linkage, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    ExitStatus status = ExitStatus.failed;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        Ledger ledger;
        Script script = Script.make(content, &game, stdout, &ledger);
        status = play(script);
        ledger.release();
    }
    game.release();
    return status;
}

ExitStatus takeView(Content* content, ref const NamedScript view, ref const Arguments arguments) {
    ExitStatus show(ref Renderer renderer) {
        ExitStatus play(ref Script script) {
            ExitStatus ran = script.run(view.run);
            if (ran == ExitStatus.ok) {
                ran = pictureOf(script, arguments, renderer);
            }
            return ran;
        }
        return playing!play(content);
    }
    return offscreen!show(content, VkExtent2D(arguments.width, arguments.height));
}

ExitStatus pictureOf(ref Script script, ref const Arguments arguments, ref Renderer renderer) {
    Hud hud;
    Controls controls = Controls.make(script.game.linkage.extras);
    settleWorld(script.game);
    hud.buildMarkers(script.game);
    hud.build(script.game, controls, arguments.width, arguments.height);
    if (script.hovered.exists) {
        pointOver(script, hud, script.hovered.value);
        hud.build(script.game, controls, arguments.width, arguments.height);
    }
    Drawn drawn = drawSettled(renderer, script.game, hud, Time(0));
    makeParentDirectories(arguments.screenshotPath);
    bool written = writePicture(renderer, arguments.screenshotPath, renderer.capture(), renderer.swapchain.extent);
    if (!written) {
        fprintf(stderr, "Could not write %s\n", arguments.screenshotPath);
    }
    hud.release();
    return exitStatus(written && drawn == Drawn.whole);
}

void pointOver(ref Script script, ref Hud hud, UiAction wanted) {
    size_t spot = 0;
    while (spot < hud.hotspots.length && !(hud.hotspots.ptr[spot].action.kind == wanted.kind && hud.hotspots.ptr[spot].action.index == wanted.index)) {
        spot += 1;
    }
    if (spot < hud.hotspots.length) {
        Box over = hud.hotspots.ptr[spot].box;
        hud.pointAt(over.x + over.w / 2, over.y + over.h / 2);
    } else {
        fprintf(stderr, "The view points at a control that is not on the screen.\n");
    }
}
