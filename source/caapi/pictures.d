module caapi.pictures;

import base.array : Array;
import base.units : Time;
import bindings.platform : VkExtent2D;
import client.graphics.farscene : RenderPace;
import client.graphics.renderer : Renderer;
import client.images : copyAsRgba;
import client.png : writePng;
import client.streaming : Pacing;
import plugins.screens.hud : Hud;
import plugins.session.game : Game;

enum uint MOST_STALLED_RENDERS = 600;

enum Drawn : ubyte {
    whole,
    unfinished,
}

struct MeshMark {
    uint backlog;
    uint meshed;

    static MeshMark of(ref const Renderer renderer) {
        return MeshMark(renderer.meshBacklog(), renderer.meshes.meshedChunks);
    }
}

bool writePicture(ref const Renderer renderer, const(char)* path, const(ubyte)[] image, VkExtent2D extent) {
    Array!ubyte rgba;
    rgba.resize(image.length);
    copyAsRgba(rgba.slice(), image, renderer.capturedOrder());
    bool written = writePng(path, extent.width, extent.height, rgba.slice());
    rgba.release();
    return written;
}

void settleWorld(ref Game game) {
    do {
        game.world.update(Pacing.unbudgeted);
        game.world.streamer.settle(game.world.graph);
    } while (!game.world.isWorldgenSettled());
    game.world.settleArrival();
}

Drawn drawSettled(ref Renderer renderer, ref Game game, ref Hud hud, Time elapsed) {
    renderer.hudVertices = hud.vertices.slice();
    renderer.markers = hud.markers.slice();
    renderer.aimed = hud.aimed;
    renderer.atlas = &hud.atlas;
    renderer.pace = RenderPace.whole;
    settleWorld(game);
    renderer.beginFrame();
    renderer.render(game.world, game.character.walkSpeed, elapsed);
    uint stalled = 0;
    MeshMark mark = MeshMark.of(renderer);
    while (stalled < MOST_STALLED_RENDERS && renderer.meshBacklog() > 0) {
        settleWorld(game);
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(0));
        MeshMark now = MeshMark.of(renderer);
        if (now == mark) {
            stalled += 1;
        } else {
            stalled = 0;
            mark = now;
        }
    }
    game.world.joinAhead();
    if (stalled < MOST_STALLED_RENDERS) {
        return Drawn.whole;
    } else {
        return Drawn.unfinished;
    }
}
