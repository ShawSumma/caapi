module caapi.replay;

import core.stdc.stdio : fprintf, printf, snprintf, stderr;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Time;
import bindings.platform : VkExtent2D;
import caapi.capture : Advance, CaptureHeader, Replay, headerProblem;
import caapi.content : Content;
import caapi.files : Path, readFile;
import caapi.pictures : Drawn, drawSettled, writePicture;
import client.arguments : ExitStatus, exitStatus;
import client.graphics.renderer : Renderer;
import client.growing : growthProblem;
import client.system : makeDirectory, makeParentDirectories;
import client.tasks : usableWorkers;
import common.settings : CHUNK_DIMENSION;
import plugins.screens.markers : buildMarkers;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : worldgenOf;
import plugins.session.worldmenu : WorldPick;

enum double REPLAY_FRAME_SECONDS = 1.0 / 30;

ExitStatus renderReplay(Content* content, const(char)* recording, const(char)* folder) {
    Maybe!(Array!ubyte) bytes = readFile(recording);
    if (!bytes.exists) {
        fprintf(stderr, "Could not read the recording %s\n", recording);
        return ExitStatus.failed;
    } else {
        ExitStatus status = renderBytes(content, recording, folder, bytes.value.slice());
        bytes.value.release();
        return status;
    }
}

ExitStatus renderBytes(Content* content, const(char)* recording, const(char)* folder, const(ubyte)[] bytes) {
    CaptureHeader header;
    const(char)* problem = headerProblem(bytes, header);
    if (problem !is null) {
        fprintf(stderr, "The recording %s %s\n", recording, problem);
        return ExitStatus.failed;
    } else {
        Renderer* renderer = cast(Renderer*) malloc(Renderer.sizeof);
        *renderer = Renderer.init;
        const(char)* unopened = renderer.setupOffscreen(VkExtent2D(header.width, header.height), CHUNK_DIMENSION, content.worlds.loaded.materials);
        ExitStatus status = ExitStatus.failed;
        if (unopened !is null) {
            fprintf(stderr, "%s\n", unopened);
        } else {
            makeParentDirectories(folder);
            makeDirectory(folder);
            status = renderFrames(content, *renderer, header, bytes, folder);
            renderer.cleanup();
        }
        free(renderer);
        return status;
    }
}

bool renderFrame(ref Renderer renderer, ref Game game, ref Replay replay, const(char)* folder, uint number) {
    replay.hud.buildMarkers(game);
    replay.hud.build(game, replay.controls, replay.width, replay.height);
    Drawn drawn = drawSettled(renderer, game, replay.hud, Time(cast(float) REPLAY_FRAME_SECONDS));
    Path path = 0;
    snprintf(path.ptr, path.length, "%s/frame%05u.png", folder, number);
    bool written = writePicture(renderer, path.ptr, renderer.capture(), renderer.swapchain.extent);
    if (!written) {
        fprintf(stderr, "Could not write %s\n", path.ptr);
    }
    return written && drawn == Drawn.whole && !growthProblem(game.world.graph).isPresent;
}

ExitStatus renderFrames(Content* content, ref Renderer renderer, ref const CaptureHeader header, const(ubyte)[] bytes, const(char)* folder) {
    Game game = Game.make(content.worlds.worldgenOf(WorldPick.init), header.reach, &content.worlds, &content.linkage, usableWorkers());
    game.comfort = header.comfort;
    game.world.renderRadius = header.renderRadius;
    game.supply = ChunkSupply.onDemand;
    Replay replay = Replay.of(&game, bytes);
    double elapsed = 0;
    double due = 0;
    uint frames = 0;
    uint failures = 0;
    Advance advanced = replay.next();
    while (advanced == Advance.stepped) {
        elapsed += replay.dt.value;
        while (!(due > elapsed)) {
            if (!renderFrame(renderer, game, replay, folder, frames)) {
                failures += 1;
            }
            frames += 1;
            due += REPLAY_FRAME_SECONDS;
        }
        advanced = replay.next();
    }
    if (advanced == Advance.failed) {
        fprintf(stderr, "The recording %s\n", replay.problem.ptr);
        failures += 1;
    }
    printf("%u pictures in %s, %u of them not whole\n", frames, folder, failures);
    replay.release();
    game.release();
    return exitStatus(failures == 0);
}
