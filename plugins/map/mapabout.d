module plugins.map.mapabout;

import core.stdc.math : fabsf;
import base.maybe : Maybe;
import base.names : textFor;
import base.stdio : printed;
import plugins.air.surroundings : surroundingRows;
import plugins.controls.bindings : Rules;
import plugins.controls.input : CAP_CAPACITY, CLOSE_LABEL, ENTER_KEY, MARK_HERE_KEY, keyCap;
import plugins.map.areas : AreaId, AreaPath, Crossing, Place, PlaceKind, areaTitle, discoveryOf, foundPathOf, isCrossed, journeyStart, otherEnd, pathText, targetArea;
import plugins.map.beacons : BeaconSighting, sightingOfPosition;
import plugins.map.mapgraph : HERE_TAB, Joined, WAY_CAPACITY, areaPlace, choosePlace, hideWay, markHere, placeCode, renameMark, showWayTo, unmark, visitMark;
import plugins.map.marks : MARK_REACH, MOST_MARKS, isStartMark, markWithin;
import plugins.map.walked : isWalkedWay;
import plugins.screens.hud : CYAN, DIM, GOLD, Hud, LINE_CAPACITY, Panel, ROUTE_COLOR, WHITE, markTitle;
import plugins.screens.names : spanText;
import plugins.screens.naming : NameOwner;
import plugins.screens.overlays : inBlocks, riseOf;
import plugins.screens.ui : UiAction, UiKind;
import plugins.screens.widgets : RowButton, actOn, buttonRow, heading, isNaming, typedName;
import plugins.session.game : Game;

enum string STARTED_HERE = "Nothing yet. You started here.";
enum string NOT_WALKED = "Nothing yet. You have not walked between here and another place.";
enum string HIDE_WAY = "Hide the way";
enum string RENAME = "Rename";
enum string REMOVE = "Delete this mark";
enum string GO_TO_MARK = "Go there";
enum string MARK_HERE = "Mark where you stand";
enum string SHOW_WAY = "Show the way";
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
        return markTitle(game, game.areas.target.value.index, buffer);
    } else {
        return game.tables.areaKinds.slice().areaTitle(targetArea(game).value);
    }
}

const(char)[] wayLine(ref const Game game, const(AreaId)[] way, Joined joined, char[] buffer) {
    char[LINE_CAPACITY] named;
    const(char)[] title = targetTitle(game, named[]);
    if (joined == Joined.joined && way.length > 1) {
        char[WAY_CAPACITY] titles;
        const(char)[] chain = game.tables.areaKinds.slice().pathText(way, titles[]);
        return printed(buffer, "The round map shows the way to %.*s: %.*s", cast(int) title.length, title.ptr, cast(int) chain.length, chain.ptr);
    } else if (isWalkedWay(game)) {
        return printed(buffer, "The round map shows the way to %.*s.", cast(int) title.length, title.ptr);
    } else {
        return printed(buffer, "You have not walked from here to %.*s, so the round map points straight at it.", cast(int) title.length, title.ptr);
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
        heading(hud, panel, markTitle(game, mark, named[]));
    }
    Maybe!AreaId area = game.marks.ptr[mark].area;
    const(char)[] path = OUTSIDE;
    if (area.exists) {
        AreaPath chain = foundPathOf(game, area.value);
        path = game.tables.areaKinds.slice().pathText(chain.slice(), buffer[]);
    }
    hud.row(panel, path, WHITE);
    BeaconSighting seen = game.sightingOfPosition(game.marks.ptr[mark].at);
    float rise = riseOf(game, seen);
    hud.row(panel, printed(named[], "%.0f blocks away, %.0f %s", game.inBlocks(seen.distance.value), game.inBlocks(fabsf(rise)), textFor(rise >= 0, "up", "down")), DIM);
    if (game.rules == Rules.creative) {
        buttonRow(hud, panel, GO_TO_MARK, Maybe!UiAction.of(actOn(&visitMark, mark)));
    }
    buttonRow(hud, panel, RENAME, Maybe!UiAction.of(actOn(&renameMark, mark)));
    if (!isStartMark(mark)) {
        buttonRow(hud, panel, REMOVE, Maybe!UiAction.of(actOn(&unmark, mark)));
    }
}

enum uint MOST_MAP_BUTTONS = 2;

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
    if (!game.markWithin(MARK_REACH).exists && game.marks.length < MOST_MARKS) {
        made.add(MARK_HERE, actOn(&markHere, 0));
    }
    UiAction closing = {kind: UiKind.close};
    made.add(CLOSE_LABEL, closing);
    return made;
}

const(char)[] keysHint(char[] buffer) {
    char[CAP_CAPACITY][2] caps;
    const(char)[] enter = keyCap(ENTER_KEY, caps[0][]);
    const(char)[] mark = keyCap(MARK_HERE_KEY, caps[1][]);
    return printed(buffer, "%.*s Show the way there   %.*s Mark where you stand", cast(int) enter.length, enter.ptr, cast(int) mark.length, mark.ptr);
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
    if (game.areas.target == Maybe!Place.of(place)) {
        buttonRow(hud, panel, HIDE_WAY, Maybe!UiAction.of(actOn(&hideWay, 0)));
    } else if (place.kind == PlaceKind.mark || game.areas.current.leaf() != Maybe!AreaId.of(AreaId(place.index))) {
        buttonRow(hud, panel, SHOW_WAY, Maybe!UiAction.of(actOn(&showWayTo, placeCode(place))));
    }
    if (game.areas.target.exists) {
        uint wayColor = DIM;
        if (isWalkedWay(game) || joined == Joined.joined) {
            wayColor = ROUTE_COLOR;
        }
        hud.row(panel, wayLine(game, way, joined, buffer[]), wayColor);
    }
}
