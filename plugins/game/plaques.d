module plugins.game.plaques;

import base.array : Array;
import base.maybe : Maybe;
import client.laws : LawStanding, standingOf;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.game.game : Game, UiAction, UiKind;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, Panel, RED, WHITE;
import plugins.game.screens : titled;

__gshared Array!(const(char)[]) plaqueLaws;
__gshared uint plaqueScreen;

void buildPlaques(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            plaqueLaws.append(graph.textAt(ContentRef(node, Holder.node), "plaque"));
        }
    }
}

bool isPlaque(Material material) {
    return plaqueLaws.ptr[material.id].length > 0;
}

string readingOfStanding(LawStanding standing) {
    final switch (standing) {
        case LawStanding.unverified:
            return "not verified";
        case LawStanding.verified:
            return "verified";
    }
}

uint colorOfStanding(LawStanding standing) {
    final switch (standing) {
        case LawStanding.unverified:
            return RED;
        case LawStanding.verified:
            return CYAN;
    }
}

void wrappedRows(ref Hud hud, ref Panel panel, const(char)[] text, uint color) {
    size_t room = hud.charactersIn(panel.width);
    size_t start = 0;
    while (start < text.length) {
        size_t end = text.length;
        if (end - start > room) {
            end = start + room;
            while (end > start && text[end] != ' ') {
                end -= 1;
            }
            if (end == start) {
                end = start + room;
            }
        }
        hud.row(panel, text[start .. end], color);
        start = end;
        while (start < text.length && text[start] == ' ') {
            start += 1;
        }
    }
}

void buildPlaque(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    if (!held.exists || !isPlaque(held.value)) {
        titled(hud, area, "that plate is gone", "close", closing);
    } else {
        const(char)[] law = plaqueLaws.ptr[held.value.id];
        Box content = titled(hud, area, "a brass plate", "close", closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        wrappedRows(hud, panel, law, WHITE);
        LawStanding standing = standingOf(law);
        hud.row(panel, readingOfStanding(standing), colorOfStanding(standing));
        hud.closeScroll(panel, content, Column.first);
    }
}
