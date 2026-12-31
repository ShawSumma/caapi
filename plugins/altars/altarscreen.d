module plugins.altars.altarscreen;

import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import plugins.altars.altars : Offering, goToMark, isOffered;
import plugins.controls.input : CLOSE_LABEL;
import plugins.map.areas : AreaId, Place, areaTitle;
import plugins.map.beacons : sightingOfPosition;
import plugins.map.mapgraph : WAY_CAPACITY, markPlace;
import plugins.screens.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE, markTitle;
import plugins.screens.overlays : inBlocks;
import plugins.screens.ui : UiAction, UiKind;
import plugins.screens.widgets : actOn, buttonRow, titledIn, windowOf;
import plugins.session.game : Game;

enum uint ALTAR_COLUMNS = 64;
enum string ALTAR_TITLE = "Altar: where do you want to go?";
enum string ALTAR_HINT = "Click a place to go there. This uses up 1 votive. You can always go back to where the world starts.";
enum string HAND_TITLE = "Votive: go back to the start?";
enum string HAND_HINT = "Click the start to go there. This uses up 1 votive. At a temple altar a votive also takes you to your marks.";
enum string KEEP_HINT = "Close this to keep the votive.";

const(char)[] destinationText(ref const Game game, uint mark, char[] buffer) {
    char[LINE_CAPACITY] named;
    const(char)[] title = markTitle(game, mark, named[]);
    float away = game.inBlocks(game.sightingOfPosition(game.marks.ptr[mark].at).distance.value);
    Maybe!AreaId area = game.marks.ptr[mark].area;
    if (area.exists) {
        const(char)[] around = game.tables.areaKinds.slice().areaTitle(area.value);
        return printed(buffer, "%.*s, %.0f blocks away, in: %.*s", cast(int) title.length, title.ptr, cast(double) away, cast(int) around.length, around.ptr);
    } else {
        return printed(buffer, "%.*s, %.0f blocks away", cast(int) title.length, title.ptr, cast(double) away);
    }
}

void buildAltar(ref Hud hud, ref const Game game, Box area) {
    char[WAY_CAPACITY] buffer;
    UiAction closing = {kind: UiKind.close};
    Offering offering = game.offering.value;
    string title = HAND_TITLE;
    string hint = HAND_HINT;
    if (offering.altar.exists) {
        title = ALTAR_TITLE;
        hint = ALTAR_HINT;
    }
    Box content = titledIn(hud, windowOf(hud, area, ALTAR_COLUMNS), title, CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    hud.row(panel, hint, WHITE);
    foreach (mark; 0 .. cast(uint) game.marks.length) {
        if (isOffered(offering, mark)) {
            const(char)[] label = destinationText(game, mark, buffer[]);
            size_t room = hud.charactersIn(panel.width - 2 * hud.padding());
            Panel before = panel;
            buttonRow(hud, panel, label[0 .. lowerOf(label.length, room)], Maybe!UiAction.of(actOn(&goToMark, mark)));
            if (panel.left < before.left && game.areas.chosen == Maybe!Place.of(markPlace(mark))) {
                hud.outline(Box(before.x, before.y, before.width, before.row - hud.scale), hud.scale, GOLD);
            }
        }
    }
    hud.row(panel, KEEP_HINT, DIM);
    hud.closeScroll(panel, content, Column.first);
}
