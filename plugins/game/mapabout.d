module plugins.game.mapabout;

import core.stdc.math : fabsf;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.stdio : printed;
import plugins.game.areas : AreaId, AreaPath, Crossing, Place, PlaceKind, areaTitle, discoveryOf, foundPathOf, isCrossed, journeyStart, otherEnd, pathText, targetArea;
import plugins.game.beacons : BeaconSighting, sightingOfPosition;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.game.hud : CYAN, DIM, GOLD, Hud, LINE_CAPACITY, Panel, ROUTE_COLOR, WHITE, goalTitle;
import plugins.game.input : CAP_CAPACITY, CLOSE_LABEL, ENTER_KEY, MARK_HERE_KEY, REMOVE_KEY, RENAME_KEY, keyCap;
import plugins.game.mapgraph : HERE_TAB, Joined, WAY_CAPACITY, areaPlace, choosePlace, markHere, markName, placeCode, renameMark, showWayBack, showWayTo, toggleLead, unmark, visitHome, visitMark;
import plugins.game.marks : MARK_REACH, MOST_MARKS, markWithin;
import plugins.game.names : spanText;
import plugins.game.naming : NameOwner;
import plugins.game.overlays : inBlocks, riseOf;
import plugins.game.surroundings : surroundingRows;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : RowButton, actOn, buttonRow, heading, isNaming, typedName;

enum string STARTED_HERE = "Nothing yet. You started here.";
enum string NOT_WALKED = "Nothing yet. You have not walked between here and another place.";
enum string HIDE_WAY = "Hide the way";
enum string RENAME = "Rename";
enum string REMOVE = "Remove this mark";
enum string GO_TO_MARK = "Go there";
enum string MARK_HERE = "Add a mark here";
enum string UNMARK_HERE = "Remove the mark here";
enum string GO_HOME = "Go home";
enum string SHOW_WAY = "Show the way";
enum string WAY_SHOWN = "Showing the way";
enum string OUTSIDE = "Outside any named place";

const(char)[] timesText(uint count, char[] buffer) {
    if (count == 1) {
        return "once";
    } else {
        return printed(buffer, "%u times", count);
    }
}

const(char)[] targetTitle(ref const Game game, char[] buffer) {
    if (game.areas.target.exists && game.areas.target.value.kind == PlaceKind.mark) {
        return goalTitle(game, game.areas.target.value.index + 1, buffer);
    } else {
        return game.tables.areaKinds.slice().areaTitle(targetArea(game).value);
    }
}

const(char)[] wayLine(ref const Game game, const(AreaId)[] way, Joined joined, char[] buffer) {
    Maybe!AreaId here = game.areas.current.leaf();
    Maybe!AreaId target = targetArea(game);
    char[LINE_CAPACITY] named;
    if (!here.exists) {
        return "There is no known way from here. Follow the compass instead.";
    } else if (!target.exists) {
        const(char)[] title = targetTitle(game, named[]);
        return printed(buffer, "%.*s is outside any named place, so the map has no way to show. Follow the compass instead.", cast(int) title.length, title.ptr);
    } else if (joined == Joined.joined && way.length == 1) {
        const(char)[] title = game.tables.areaKinds.slice().areaTitle(target.value);
        return printed(buffer, "You are in %.*s now.", cast(int) title.length, title.ptr);
    } else if (joined == Joined.joined) {
        char[WAY_CAPACITY] titles;
        const(char)[] title = targetTitle(game, named[]);
        const(char)[] chain = game.tables.areaKinds.slice().pathText(way, titles[]);
        return printed(buffer, "Way to %.*s: %.*s", cast(int) title.length, title.ptr, cast(int) chain.length, chain.ptr);
    } else {
        const(char)[] from = game.tables.areaKinds.slice().areaTitle(here.value);
        const(char)[] to = game.tables.areaKinds.slice().areaTitle(target.value);
        return printed(buffer, "You have not walked between %.*s and %.*s yet, so the map has no way to show.", cast(int) from.length, from.ptr, cast(int) to.length, to.ptr);
    }
}

void withinRow(ref Hud hud, ref const Game game, ref Panel panel, AreaPath chain) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    if (chain.count > 1) {
        AreaPath outer = chain;
        outer.count -= 1;
        const(char)[] around = game.tables.areaKinds.slice().pathText(outer.slice(), buffer[]);
        hud.row(panel, printed(named[], "In: %.*s", cast(int) around.length, around.ptr), DIM);
    }
}

void crossingRow(ref Hud hud, ref const Game game, ref Panel panel, ref const Crossing crossing, AreaId beyond) {
    char[LINE_CAPACITY] counted;
    char[LINE_CAPACITY] clock;
    char[WAY_CAPACITY] named;
    const(char)[] title = game.tables.areaKinds.slice().areaTitle(beyond);
    const(char)[] times = timesText(crossing.count, counted[]);
    const(char)[] last = spanText(game.time - crossing.last, clock[]);
    const(char)[] label = printed(named[], "%.*s: %.*s, last %.*s ago", cast(int) title.length, title.ptr, cast(int) times.length, times.ptr, cast(int) last.length, last.ptr);
    if (hud.textWidth(label) > panel.width - 2 * hud.padding()) {
        label = title;
    }
    buttonRow(hud, panel, label, Maybe!UiAction.of(actOn(&choosePlace, placeCode(areaPlace(beyond)))));
}

void aboutArea(ref Hud hud, ref const Game game, ref Panel panel, AreaId shown) {
    char[WAY_CAPACITY] named;
    char[LINE_CAPACITY] clock;
    if (game.areas.current.leaf() == Maybe!AreaId.of(shown)) {
        heading(hud, panel, HERE_TAB);
        surroundingRows(hud, game, panel);
    }
    heading(hud, panel, "Reached");
    uint found = discoveryOf(game, shown).value;
    const(char)[] at = spanText(game.areas.found.ptr[found].at, clock[]);
    if (game.areas.found.ptr[found].from.exists) {
        const(char)[] from = game.tables.areaKinds.slice().areaTitle(game.areas.found.ptr[found].from.value);
        hud.row(panel, printed(named[], "%.*s into this world, coming from %.*s.", cast(int) at.length, at.ptr, cast(int) from.length, from.ptr), WHITE);
    } else {
        hud.row(panel, printed(named[], "%.*s into this world.", cast(int) at.length, at.ptr), WHITE);
    }
    if (found >= game.areas.fresh.places) {
        hud.row(panel, "New since you last opened the map.", CYAN);
    }
    heading(hud, panel, "Connected to");
    if (!isCrossed(game, shown) && journeyStart(game) == Maybe!AreaId.of(shown)) {
        hud.row(panel, STARTED_HERE, DIM);
    } else if (!isCrossed(game, shown)) {
        hud.row(panel, NOT_WALKED, DIM);
    }
    foreach (ref crossing; game.areas.crossings.slice()) {
        Maybe!AreaId beyond = otherEnd(crossing, shown);
        if (beyond.exists) {
            crossingRow(hud, game, panel, crossing, beyond.value);
        }
    }
}

void aboutMark(ref Hud hud, ref const Game game, ref Panel panel, uint mark) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    if (isNaming(game, NameOwner.mark, mark)) {
        hud.row(panel, typedName(game, named[]), GOLD);
    } else {
        heading(hud, panel, goalTitle(game, mark + 1, named[]));
    }
    Maybe!AreaId area = game.marks.ptr[mark].area;
    const(char)[] path = OUTSIDE;
    if (area.exists) {
        AreaPath chain = foundPathOf(game, area.value);
        path = game.tables.areaKinds.slice().pathText(chain.slice(), buffer[]);
    }
    if (markName(game, mark).length > 0) {
        hud.row(panel, printed(named[], "Mark %u", mark + 1), WHITE);
    }
    hud.row(panel, path, WHITE);
    BeaconSighting seen = game.sightingOfPosition(game.marks.ptr[mark].at);
    float rise = riseOf(game, seen);
    hud.row(panel, printed(named[], "%.0f blocks away, %.0f %s", game.inBlocks(seen.distance.value), game.inBlocks(fabsf(rise)), textFor(rise >= 0, "up", "down")), DIM);
    if (game.rules == Rules.creative) {
        buttonRow(hud, panel, GO_TO_MARK, Maybe!UiAction.of(actOn(&visitMark, mark)));
    }
    string leading = SHOW_WAY;
    if (game.led == MaybeIndex!uint.of(mark + 1)) {
        leading = HIDE_WAY;
    }
    buttonRow(hud, panel, leading, Maybe!UiAction.of(actOn(&toggleLead, mark)));
    buttonRow(hud, panel, RENAME, Maybe!UiAction.of(actOn(&renameMark, mark)));
    buttonRow(hud, panel, REMOVE, Maybe!UiAction.of(actOn(&unmark, mark)));
}

enum uint MOST_MAP_BUTTONS = 3;

struct MapButtons {
    RowButton[MOST_MAP_BUTTONS] buttons;
    uint count;

    void add(string label, UiAction action) {
        buttons[count] = RowButton(label, action);
        count += 1;
    }

    const(RowButton)[] slice() const return {
        return buttons[0 .. count];
    }
}

MapButtons mapButtonsOf(ref const Game game) {
    MapButtons made;
    if (game.home.exists && game.rules == Rules.creative) {
        made.add(GO_HOME, actOn(&visitHome, 0));
    }
    if (game.markWithin(MARK_REACH).exists) {
        made.add(UNMARK_HERE, actOn(&markHere, 0));
    } else if (game.marks.length < MOST_MARKS) {
        made.add(MARK_HERE, actOn(&markHere, 0));
    }
    UiAction closing = {kind: UiKind.close};
    made.add(CLOSE_LABEL, closing);
    return made;
}

const(char)[] keysHint(char[] buffer) {
    char[CAP_CAPACITY][4] caps;
    const(char)[] enter = keyCap(ENTER_KEY, caps[0][]);
    const(char)[] mark = keyCap(MARK_HERE_KEY, caps[1][]);
    const(char)[] rename = keyCap(RENAME_KEY, caps[2][]);
    const(char)[] remove = keyCap(REMOVE_KEY, caps[3][]);
    return printed(buffer, "%.*s Show the way   %.*s Add a mark here   %.*s Rename   %.*s Remove   Wheel: zoom   Drag: move the map   Arrow keys: choose", cast(int) enter.length, enter.ptr, cast(int) mark.length, mark.ptr, cast(int) rename.length, rename.ptr, cast(int) remove.length, remove.ptr);
}

void buildAbout(ref Hud hud, ref const Game game, ref Panel panel, Maybe!Place place, const(AreaId)[] way, Joined joined) {
    if (place.exists) {
        final switch (place.value.kind) {
            case PlaceKind.area:
                AreaId shown = AreaId(place.value.index);
                heading(hud, panel, game.tables.areaKinds.slice().areaTitle(shown));
                withinRow(hud, game, panel, foundPathOf(game, shown));
                wayRows(hud, game, panel, place.value, way, joined);
                aboutArea(hud, game, panel, shown);
                break;
            case PlaceKind.mark:
                aboutMark(hud, game, panel, place.value.index);
                wayRows(hud, game, panel, place.value, way, joined);
                break;
        }
    }
}

void wayRows(ref Hud hud, ref const Game game, ref Panel panel, Place place, const(AreaId)[] way, Joined joined) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    if (place.kind == PlaceKind.area && game.areas.target == Maybe!Place.of(place)) {
        buttonRow(hud, panel, WAY_SHOWN, Maybe!UiAction.init);
    } else if (place.kind == PlaceKind.area && game.areas.current.leaf() != Maybe!AreaId.of(AreaId(place.index))) {
        buttonRow(hud, panel, SHOW_WAY, Maybe!UiAction.of(actOn(&showWayTo, placeCode(place))));
    }
    Maybe!AreaId start = journeyStart(game);
    if (game.areas.target.exists && start.exists) {
        const(char)[] title = game.tables.areaKinds.slice().areaTitle(start.value);
        buttonRow(hud, panel, printed(named[], "Show the way back to %.*s", cast(int) title.length, title.ptr), Maybe!UiAction.of(actOn(&showWayBack, 0)));
    }
    uint wayColor = DIM;
    if (joined == Joined.joined) {
        wayColor = ROUTE_COLOR;
    }
    hud.row(panel, wayLine(game, way, joined, buffer[]), wayColor);
}
