module plugins.air.surroundings;

import core.stdc.math : fabs, lround;
import base.names : textFor;
import base.stdio : printed;
import common.worldgen.climate : Climate;
import plugins.air.air : Air, CellReading, LEAST_BURN_THAT_LIGHTS, airAround, cellReadingOf, hasAirCell;
import plugins.screens.hud : DIM, Hud, LINE_CAPACITY, Panel, RED, WHITE;
import plugins.session.game : Game;

enum float WARM = 0.3f;
enum float WET = 0.3f;

string warmthWord(float warmth) {
    if (warmth > WARM) {
        return "warm";
    } else if (warmth < -WARM) {
        return "cold";
    } else {
        return "mild";
    }
}

string wetnessWord(float wetness) {
    if (wetness > WET) {
        return "wet";
    } else if (wetness < -WET) {
        return "dry";
    } else {
        return "average humidity";
    }
}

void airRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    Air air = airAround(game);
    if (hasAirCell(game)) {
        CellReading cell = cellReadingOf(air);
        hud.row(panel, printed(buffer[], "Air here: pressure %.2f, %.0f%% oxygen, %.0f%% other gas", cast(double) cell.pressure, 100.0 * cell.oxygen, 100.0 * cell.residual), WHITE);
    }
    if (air.burn < LEAST_BURN_THAT_LIGHTS) {
        hud.row(panel, "Furnaces do not work here.", RED);
    } else {
        hud.row(panel, printed(buffer[], "Furnace speed here: x%g", cast(double) air.burn), DIM);
    }
}

void surroundingRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    uint slot = game.world.graph.slotOf(game.characterState.position.node).value;
    if (game.world.graph.nodeAt(slot).hasState) {
        Climate climate = game.world.graph.stateAt(slot).climate.climate(game.loaded.palette);
        string warmth = warmthWord(climate.warmth(game.loaded.palette));
        string wetness = wetnessWord(climate.wetness);
        double cell = game.blockLength().value;
        long rise = lround(game.altitude.value / cell);
        hud.row(panel, printed(buffer[], "%.*s, %.*s. %lld blocks %s the ground.", cast(int) warmth.length, warmth.ptr, cast(int) wetness.length, wetness.ptr, cast(long) fabs(cast(double) rise), textFor(rise < 0, "below", "above")), WHITE);
        airRows(hud, game, panel);
        foreach (ref display; game.linkage.displays) {
            display.surroundings(hud, game, panel, slot);
        }
    }
}
