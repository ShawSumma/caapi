module plugins.game.mapabout;

import core.stdc.math : fabsf;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.stdio : printed;
import base.units : Time;
import plugins.game.altars : goToMark;
import plugins.game.areas : AreaId, AreaKind, AreaPath, Place, PlaceKind, areaTitle, discoveryOf, foundPathOf, isCrossed, journeyStart, otherEnd, pathText, targetArea;
import plugins.game.beacons : BeaconSighting, sightingOfPlace;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.game.hud : CYAN, DIM, GOLD, Hud, LINE_CAPACITY, Panel, ROUTE_COLOR, WHITE, placeTitle;
import plugins.game.input : ENTER_KEY, MARK_HERE_KEY, REMOVE_KEY, RENAME_KEY, keyLabel;
import plugins.game.mapgraph : HERE_TAB, Joined, WAY_CAPACITY, markHere, markName, placeCode, removeMarkTwice, renameMark, showWayBack, showWayTo, toggleLead, visitHome, visitMark;
import plugins.game.marks : MARK_REACH, MOST_MARKS, markWithin;
import plugins.game.naming : NameOwner;
import plugins.game.overlays : riseOf;
import plugins.game.surroundings : surroundingRows;
import plugins.game.ui : UiAction;
import plugins.game.widgets : actOn, buttonRow, heading, isNaming, typedName;

enum uint SECONDS_PER_MINUTE = 60;
enum string WALKED_HERE = "walked between here and:";
enum string PUT_HERE = "no way walked in or out: you were put here";
enum string GO_THERE = "lay the votive, go there";
enum string LEAD_HERE = "lead here";
enum string STOP_LEADING = "stop leading";
enum string RENAME = "rename";
enum string REMOVE = "remove";
enum string REMOVE_AGAIN = "click again to remove";
enum string GO_TO_MARK = "go to it";
enum string MARK_HERE = "mark where you stand";
enum string UNMARK_HERE = "unmark where you stand";
enum string GO_HOME = "go home";
enum string SHOW_WAY = "show the way here";
enum string WAY_SHOWN = "the way here is shown";

const(char)[] timesText(uint count, char[] buffer) {
    if (count == 1) {
        return "once";
    } else {
        return printed(buffer, "%u times", count);
    }
}

const(char)[] clockText(Time at, char[] buffer) {
    uint seconds = cast(uint) at.value;
    return printed(buffer, "%u:%02u", seconds / SECONDS_PER_MINUTE, seconds % SECONDS_PER_MINUTE);
}

const(char)[] wayText(const(AreaKind)[] kinds, const(AreaId)[] way, char[] buffer) {
    size_t length = 0;
    foreach (index, area; way) {
        const(char)[] separator = "";
        if (index > 0) {
            separator = ", ";
        }
        const(char)[] title = kinds.areaTitle(area);
        length += printed(buffer[length .. $], "%.*s%.*s", cast(int) separator.length, separator.ptr, cast(int) title.length, title.ptr).length;
    }
    return buffer[0 .. length];
}

const(char)[] wayLine(ref const Game game, const(AreaId)[] way, Joined joined, char[] buffer) {
    Maybe!AreaId here = game.areas.current.leaf();
    Maybe!AreaId target = targetArea(game);
    if (!here.exists) {
        return "you are in no named place, so no way is shown";
    } else if (!target.exists) {
        return "that mark lies in no named place, so no way is shown";
    } else if (joined == Joined.joined && way.length == 1) {
        return "you are there";
    } else if (joined == Joined.joined) {
        char[WAY_CAPACITY] titles;
        const(char)[] chain = wayText(game.tables.areaKinds.slice(), way, titles[]);
        return printed(buffer, "the way, %u passages: %.*s", cast(uint)(way.length - 1), cast(int) chain.length, chain.ptr);
    } else {
        const(char)[] from = game.tables.areaKinds.slice().areaTitle(here.value);
        const(char)[] to = game.tables.areaKinds.slice().areaTitle(target.value);
        return printed(buffer, "no walked way joins %.*s and %.*s: one of them was reached by being put there", cast(int) from.length, from.ptr, cast(int) to.length, to.ptr);
    }
}

string reachText(ref const Game game, AreaId area) {
    if (isCrossed(game, area)) {
        return WALKED_HERE;
    } else {
        return PUT_HERE;
    }
}

void aboutArea(ref Hud hud, ref const Game game, ref Panel panel, AreaId shown) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    char[LINE_CAPACITY] clock;
    AreaPath chain = foundPathOf(game, shown);
    heading(hud, panel, game.tables.areaKinds.slice().pathText(chain, buffer[]));
    if (game.areas.current.leaf() == Maybe!AreaId.of(shown)) {
        hud.row(panel, HERE_TAB, CYAN);
        surroundingRows(hud, game, panel);
    }
    uint found = discoveryOf(game, shown).value;
    const(char)[] at = clockText(game.areas.found.ptr[found].at, clock[]);
    if (game.areas.found.ptr[found].from.exists) {
        const(char)[] from = game.tables.areaKinds.slice().areaTitle(game.areas.found.ptr[found].from.value);
        hud.row(panel, printed(named[], "first reached at %.*s, coming from %.*s", cast(int) at.length, at.ptr, cast(int) from.length, from.ptr), WHITE);
    } else {
        hud.row(panel, printed(named[], "first reached at %.*s", cast(int) at.length, at.ptr), WHITE);
    }
    if (found >= game.areas.fresh.places) {
        hud.row(panel, "new since you last looked", GOLD);
    }
    hud.row(panel, reachText(game, shown), DIM);
    foreach (ref crossing; game.areas.crossings.slice()) {
        Maybe!AreaId beyond = otherEnd(crossing, shown);
        if (beyond.exists) {
            const(char)[] title = game.tables.areaKinds.slice().areaTitle(beyond.value);
            const(char)[] last = clockText(crossing.last, clock[]);
            char[LINE_CAPACITY] counted;
            const(char)[] times = timesText(crossing.count, counted[]);
            hud.row(panel, printed(named[], "%.*s: %.*s, last at %.*s", cast(int) title.length, title.ptr, cast(int) times.length, times.ptr, cast(int) last.length, last.ptr), WHITE);
        }
    }
}

void aboutMark(ref Hud hud, ref const Game game, ref Panel panel, uint mark) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    if (isNaming(game, NameOwner.mark, mark)) {
        hud.row(panel, typedName(game, named[]), GOLD);
    } else {
        heading(hud, panel, placeTitle(game, mark + 1, named[]));
    }
    Maybe!AreaId area = game.marks.ptr[mark].area;
    const(char)[] path = "no named place";
    if (area.exists) {
        AreaPath chain = foundPathOf(game, area.value);
        path = game.tables.areaKinds.slice().pathText(chain, buffer[]);
    }
    if (markName(game, mark).length > 0) {
        hud.row(panel, printed(named[], "mark %u, in %.*s", mark + 1, cast(int) path.length, path.ptr), WHITE);
    } else {
        hud.row(panel, printed(named[], "in %.*s", cast(int) path.length, path.ptr), WHITE);
    }
    BeaconSighting seen = game.sightingOfPlace(game.marks.ptr[mark].at);
    float rise = riseOf(game, seen);
    hud.row(panel, printed(named[], "%.1f away, %.1f %s", cast(double) seen.distance.value, cast(double) fabsf(rise), textFor(rise >= 0, "up", "down")), DIM);
    if (game.offering.exists) {
        buttonRow(hud, panel, GO_THERE, Maybe!UiAction.of(actOn(&goToMark, mark)));
    }
    string leading = LEAD_HERE;
    if (game.led == MaybeIndex!uint.of(mark + 1)) {
        leading = STOP_LEADING;
    }
    buttonRow(hud, panel, leading, Maybe!UiAction.of(actOn(&toggleLead, mark)));
    buttonRow(hud, panel, RENAME, Maybe!UiAction.of(actOn(&renameMark, mark)));
    string removing = REMOVE;
    if (game.areas.removing == MaybeIndex!uint.of(mark)) {
        removing = REMOVE_AGAIN;
    }
    buttonRow(hud, panel, removing, Maybe!UiAction.of(actOn(&removeMarkTwice, mark)));
    if (game.rules == Rules.creative) {
        buttonRow(hud, panel, GO_TO_MARK, Maybe!UiAction.of(actOn(&visitMark, mark)));
    }
}

void aboutHere(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    if (game.markWithin(MARK_REACH).exists) {
        buttonRow(hud, panel, UNMARK_HERE, Maybe!UiAction.of(actOn(&markHere, 0)));
    } else if (game.marks.length < MOST_MARKS) {
        buttonRow(hud, panel, MARK_HERE, Maybe!UiAction.of(actOn(&markHere, 0)));
    } else {
        buttonRow(hud, panel, printed(buffer[], "you keep %u marks at most", MOST_MARKS), Maybe!UiAction.init);
    }
    if (game.home.exists && game.rules == Rules.creative) {
        buttonRow(hud, panel, GO_HOME, Maybe!UiAction.of(actOn(&visitHome, 0)));
    }
}

const(char)[] keysHint(char[] buffer) {
    const(char)[] enter = keyLabel(ENTER_KEY);
    const(char)[] mark = keyLabel(MARK_HERE_KEY);
    const(char)[] rename = keyLabel(RENAME_KEY);
    const(char)[] remove = keyLabel(REMOVE_KEY);
    return printed(buffer, "move or look keys choose, %.*s leads or shows the way, %.*s marks here, %.*s renames, %.*s twice removes, drag or wheel moves the map", cast(int) enter.length, enter.ptr, cast(int) mark.length, mark.ptr, cast(int) rename.length, rename.ptr, cast(int) remove.length, remove.ptr);
}

void buildAbout(ref Hud hud, ref const Game game, ref Panel panel, Maybe!Place place, const(AreaId)[] way, Joined joined) {
    char[WAY_CAPACITY] buffer;
    char[WAY_CAPACITY] named;
    aboutHere(hud, game, panel);
    if (place.exists) {
        final switch (place.value.kind) {
            case PlaceKind.area:
                aboutArea(hud, game, panel, AreaId(place.value.index));
                break;
            case PlaceKind.mark:
                aboutMark(hud, game, panel, place.value.index);
                break;
        }
        uint wayColor = DIM;
        if (joined == Joined.joined) {
            wayColor = ROUTE_COLOR;
        }
        hud.row(panel, wayLine(game, way, joined, buffer[]), wayColor);
        if (place.value.kind == PlaceKind.area && game.areas.target == place) {
            buttonRow(hud, panel, WAY_SHOWN, Maybe!UiAction.init);
        } else if (place.value.kind == PlaceKind.area) {
            buttonRow(hud, panel, SHOW_WAY, Maybe!UiAction.of(actOn(&showWayTo, placeCode(place.value))));
        }
        Maybe!AreaId start = journeyStart(game);
        if (game.areas.target.exists && start.exists) {
            const(char)[] title = game.tables.areaKinds.slice().areaTitle(start.value);
            buttonRow(hud, panel, printed(named[], "the way back to %.*s", cast(int) title.length, title.ptr), Maybe!UiAction.of(actOn(&showWayBack, 0)));
        }
    }
}
