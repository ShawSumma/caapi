module plugins.game.catches;

import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Time;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.node : ChunkId;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.game.game : Game, UiAction, UiKind;
import plugins.game.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.screens : titled;

enum Time FIRST_CATCH_AFTER = Time(10800);
enum float EACH_WAIT_LONGER = 1.25f;
enum float FIRST_CATCH_KILOGRAMS = 81;
enum float LEAST_SHARE_OF_THE_LAST = 0.75f;
enum float MOST_SHARE_OF_THE_LAST = 0.9f;
enum uint MOST_CATCHES = 27;
enum ulong CATCH_SALT = 0x4341_5443_48;
enum uint CATCH_CORNER_SHIFT = 32;
enum float SECONDS_PER_CATCH_HOUR = 3600;

struct Catch {
    Time at;
    float kilograms;
}

struct Catches {
    Catch[MOST_CATCHES] items;
    uint count;
}

__gshared MaterialSet catchScales;
__gshared uint catchScreen;

bool isCatchScale(Material material) {
    return catchScales.has(material);
}

void buildCatches(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND) && graph.number(ContentRef(node, Holder.node), "catch-scale") != 0) {
            catchScales = catchScales.including(graph.materialOfNode(node));
        }
    }
}

Catches caughtBy(ChunkId chunk, uint cell, Time time) {
    ulong place = (cast(ulong) chunk.corner << CATCH_CORNER_SHIFT) | cell;
    SplitMix rng = SplitMix(chunk.node.spice() ^ CATCH_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER));
    Catches made;
    Time wait = FIRST_CATCH_AFTER;
    Time at = FIRST_CATCH_AFTER;
    float kilograms = FIRST_CATCH_KILOGRAMS;
    while (made.count < MOST_CATCHES && !(at > time)) {
        made.items[made.count] = Catch(at, kilograms);
        made.count += 1;
        wait = wait * EACH_WAIT_LONGER;
        at = at + wait;
        kilograms *= LEAST_SHARE_OF_THE_LAST + (MOST_SHARE_OF_THE_LAST - LEAST_SHARE_OF_THE_LAST) * rng.roll();
    }
    return made;
}

void buildCatchLog(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "catch station: lock scale", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    Catches caught = caughtBy(game.machine, game.machineCell, game.time);
    char[LINE_CAPACITY] buffer;
    foreach (index; 0 .. caught.count) {
        hud.row(panel, printed(buffer[], "catch %u, at %.1f hours: %.1f kg", index + 1, cast(double)(caught.items[index].at.value / SECONDS_PER_CATCH_HOUR), cast(double) caught.items[index].kilograms), WHITE);
    }
    if (caught.count == 0) {
        hud.row(panel, "the cradle is empty", DIM);
    }
    hud.row(panel, "acknowledged. next package: no date given", DIM);
    hud.closeScroll(panel, content, Column.first);
}
