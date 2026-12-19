module plugins.game.visited;

import core.stdc.math : atan2f, ceilf, fabsf, floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Length, Time;
import client.drawing : ScreenPoint;
import plugins.game.altars : goToMark, travelToMark;
import plugins.game.areas : AREA_TOAST, AreaId, AreaPath, Place, PlaceKind, areaKinds, areaOfPlace, areaTitle, discoveryOf, foundPathOf, isCrossed, journeyStart, otherEnd, pathText, targetArea, wayBetween;
import plugins.game.bindings : ACTION_COUNT, Action, Bound, Rules, isExtra;
import plugins.game.game : BeaconSighting, Game, MARK_REACH, MOST_MARKS, NameOwner, Screen, UiAction;
import plugins.game.hud : BLACK, Box, CYAN, Column, DIM, GOLD, HOVERED, Hud, LINE_CAPACITY, NEEDLE_THICKNESS, Panel, Pointing, RAISED, RIM, ROUTE_COLOR, SOLID, WHITE, faded, placeTitle, riseOf;
import plugins.game.input : ENTER_KEY, MARK_HERE_KEY, REMOVE_KEY, RENAME_KEY, keyLabel;
import plugins.game.screens : actOn, buttonRow, heading, isNaming, surroundingRows, tooltip, typedName;

enum uint MOST_SHOWN_ROOMS = 2;
enum uint MOST_CARD_COLUMNS = 40;
enum uint INDENT_COLUMNS = 2;
enum uint MOST_INDENTS = 2;
enum uint CHIP_COLUMNS = 3;
enum uint CHIPS_RESERVED = 1;
enum uint GAP_COLUMNS = 6;
enum float GAP_ROWS = 0.75f;
enum float LANE_STEP = 3;
enum uint FIRST_ACROSS_LANE = 2;
enum uint FIRST_DOWN_LANE = 1;
enum uint FIRST_BLOCK = 9;
enum float BLOCK_ACROSS_WEIGHT = 1;
enum float ACROSS_WEIGHT = 3;
enum float CROWD_WEIGHT = 0.25f;
enum float RING_COST = 4;
enum uint ABOUT_COLUMNS = 30;
enum uint MOST_HINT_LINES = 2;
enum float ABOUT_SHARE = 0.42f;
enum float LINK_SHADE = 0.22f;
enum uint WAY_COVER = 4;
enum float GLOW_SHADE = 0.35f;
enum float DIMMED_SHADE = 0.35f;
enum float CARD_RIM_SHADE = 0.5f;
enum float TITLE_SHADE = 0.25f;
enum float HERE_SHADE = 0.9f;
enum float NAV_ACROSS = 10;
enum float NAV_DOWN = 6;
enum float NAV_CHIP_STEP = 0.25f;
enum float SIDEWAYS_WEIGHT = 2;
enum float OUTSIDE_CONE = 1000;
enum uint PLACE_KIND_STRIDE = 1 << 16;
enum uint OPAQUE = 0xFF000000;
enum uint SECONDS_PER_MINUTE = 60;
enum size_t WAY_CAPACITY = 1024;
enum uint MOST_PATH_POINTS = 6;
enum string HERE_TAB = "you are here";
enum string STRIP_LABEL = "marks in no known place:";
enum string NOTHING_YET = "no place yet: each area you enter is kept here, with the ways you walk between them";
enum string WALKED_HERE = "walked between here and:";
enum string PUT_HERE = "no way walked in or out: you were put here";
enum string OFFERING_HINT = "the votive takes you to the chosen mark: Enter or its button beside the map; Esc keeps it";
enum string GO_THERE = "lay the votive, go there";
enum string LEAD_HERE = "lead here";
enum string STOP_LEADING = "stop leading";
enum string RENAME = "rename";
enum string REMOVE = "remove";
enum string REMOVE_AGAIN = "click again to remove";
enum string GO_TO_MARK = "go to it";
enum string MARK_HERE = "mark where you stand";
enum string UNMARK_HERE = "unmark where you stand";
enum string LEAD_HOME = "lead home";
enum string STOP_LEADING_HOME = "stop leading home";
enum string GO_HOME = "go home";
enum string SHOW_WAY = "show the way here";
enum string WAY_SHOWN = "the way here is shown";

static assert(MOST_MARKS < 100, "a mark's chip holds two digits or a plus and two digits");

enum ChoiceStep : ubyte {
    up,
    down,
    left,
    right,
}

enum Showing : ubyte {
    full,
    titles,
}

enum LineKind : ubyte {
    place,
    more,
    marks,
    here,
}

enum Side : ubyte {
    left,
    right,
}

enum Look : ubyte {
    faint,
    touching,
    way,
}

enum Joined : ubyte {
    apart,
    joined,
}

enum Route : ubyte {
    between,
    inside,
}

enum Hinting : ubyte {
    below,
    beside,
}

enum Layer : ubyte {
    between,
    closedCards,
    openedCard,
}

struct GridCell {
    int column;
    int line;
}

struct Offset {
    int across;
    int down;
}

struct Card {
    AreaId area;
    GridCell cell;
    uint first;
    uint count;
}

struct Row {
    AreaId area;
    uint card;
    ubyte depth;
    uint firstChip;
    uint chipCount;
}

struct Link {
    uint crossing;
    uint near;
    uint far;
}

struct MapGraph {
    Array!Card cards;
    Array!Row rows;
    Array!ushort chips;
    uint strip;
    Array!Link links;
    Array!AreaId way;
    Joined joined;
    MaybeIndex!uint here;
    Maybe!Place chosen;
    MaybeIndex!uint opened;

    void release() {
        cards.release();
        rows.release();
        chips.release();
        links.release();
        way.release();
    }
}

uint placeCode(Place place) {
    return place.kind * PLACE_KIND_STRIDE + place.index;
}

Place placeOfCode(uint code) {
    return Place(cast(ushort)(code % PLACE_KIND_STRIDE), cast(PlaceKind)(code / PLACE_KIND_STRIDE));
}

Place areaPlace(AreaId area) {
    return Place(area.id, PlaceKind.area);
}

Place markPlace(uint mark) {
    return Place(cast(ushort) mark, PlaceKind.mark);
}

bool isMapShown(ref const Game game) {
    return game.screen == Screen.map;
}

MaybeIndex!uint rowOf(const(Row)[] rows, AreaId area) {
    uint index = 0;
    while (index < rows.length && rows[index].area != area) {
        index += 1;
    }
    if (index < rows.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint cardOf(const(Card)[] cards, AreaId area) {
    uint index = 0;
    while (index < cards.length && cards[index].area != area) {
        index += 1;
    }
    if (index < cards.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint chipOf(ref const MapGraph graph, uint mark) {
    uint index = 0;
    while (index < graph.chips.length && graph.chips.ptr[index] != mark) {
        index += 1;
    }
    if (index < graph.chips.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint rowOfChip(ref const MapGraph graph, uint chip) {
    uint index = 0;
    while (index < graph.rows.length && !(chip >= graph.rows.ptr[index].firstChip && chip < graph.rows.ptr[index].firstChip + graph.rows.ptr[index].chipCount)) {
        index += 1;
    }
    if (index < graph.rows.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isTaken(const(Card)[] cards, GridCell cell) {
    size_t index = 0;
    while (index < cards.length && cards[index].cell != cell) {
        index += 1;
    }
    return index < cards.length;
}

float turnOf(Offset offset) {
    float angle = atan2f(cast(float) offset.down, cast(float) offset.across);
    if (angle < 0) {
        angle += 2 * PI;
    }
    return angle;
}

bool isBefore(Offset one, Offset other) {
    int near = one.across * one.across + one.down * one.down;
    int far = other.across * other.across + other.down * other.down;
    if (near != far) {
        return near < far;
    } else {
        return turnOf(one) < turnOf(other);
    }
}

void ringOf(int ring, ref Array!Offset offsets) {
    offsets.clear();
    foreach (down; -ring .. ring + 1) {
        foreach (across; -ring .. ring + 1) {
            if (higherOf(across * across, down * down) == ring * ring) {
                Offset made = Offset(across, down);
                size_t at = offsets.length;
                offsets.append(made);
                while (at > 0 && isBefore(made, offsets.ptr[at - 1])) {
                    offsets.ptr[at] = offsets.ptr[at - 1];
                    at -= 1;
                }
                offsets.ptr[at] = made;
            }
        }
    }
}

float spreadOf(const(Card)[] cards, GridCell cell) {
    float across = cell.column * BLOCK_ACROSS_WEIGHT;
    if (cards.length >= FIRST_BLOCK) {
        across = cell.column * ACROSS_WEIGHT;
    }
    return across * across + cast(float)(cell.line * cell.line);
}

int signOf(int value) {
    if (value > 0) {
        return 1;
    } else if (value < 0) {
        return -1;
    } else {
        return 0;
    }
}

uint crowdOf(const(Card)[] cards, GridCell cell) {
    uint crowd = 0;
    foreach (ref card; cards) {
        if (signOf(cell.line) != 0 && signOf(card.cell.line) == signOf(cell.line)) {
            crowd += 1;
        }
        if (signOf(cell.column) != 0 && signOf(card.cell.column) == signOf(cell.column)) {
            crowd += 1;
        }
    }
    return crowd;
}

float costOf(const(Card)[] cards, GridCell cell) {
    return spreadOf(cards, cell) + CROWD_WEIGHT * crowdOf(cards, cell);
}

GridCell freeCellNear(const(Card)[] cards, GridCell around) {
    Array!Offset offsets;
    Maybe!GridCell found;
    float least = 0;
    int ring = 1;
    int last = int.max;
    while (ring <= last) {
        ringOf(ring, offsets);
        foreach (ref offset; offsets.slice()) {
            GridCell cell = GridCell(around.column + offset.across, around.line + offset.down);
            float cost = costOf(cards, cell) + RING_COST * (ring - 1);
            if (!isTaken(cards, cell) && (!found.exists || cost < least)) {
                found = Maybe!GridCell.of(cell);
                least = cost;
            }
        }
        if (found.exists && last == int.max) {
            last = ring + 1;
        }
        ring += 1;
    }
    offsets.release();
    return found.value;
}

uint anchorOf(ref const Game game, const(Card)[] cards, Maybe!AreaId from) {
    MaybeIndex!uint card;
    if (from.exists) {
        card = cardOf(cards, foundPathOf(game, from.value).areas[0]);
    }
    if (card.exists) {
        return card.value;
    } else {
        return 0;
    }
}

MapGraph graphOf(ref const Game game) {
    MapGraph graph;
    foreach (ref found; game.areas.found.slice()) {
        if (!found.within.exists) {
            GridCell cell = GridCell(0, 0);
            if (graph.cards.length > 0) {
                cell = freeCellNear(graph.cards.slice(), graph.cards.ptr[anchorOf(game, graph.cards.slice(), found.from)].cell);
            }
            graph.cards.append(Card(found.area, cell));
        }
    }
    foreach (index, ref card; graph.cards.slice()) {
        card.first = cast(uint) graph.rows.length;
        graph.rows.append(Row(card.area, cast(uint) index, 0));
        foreach (ref found; game.areas.found.slice()) {
            AreaPath path = foundPathOf(game, found.area);
            if (path.count > 1 && path.areas[0] == card.area) {
                graph.rows.append(Row(found.area, cast(uint) index, cast(ubyte)(path.count - 1)));
            }
        }
        card.count = cast(uint) graph.rows.length - card.first;
    }
    foreach (ref row; graph.rows.slice()) {
        row.firstChip = cast(uint) graph.chips.length;
        foreach (index, ref mark; game.marks.slice()) {
            if (mark.area == Maybe!AreaId.of(row.area)) {
                graph.chips.append(cast(ushort) index);
            }
        }
        row.chipCount = cast(uint) graph.chips.length - row.firstChip;
    }
    graph.strip = cast(uint) graph.chips.length;
    foreach (index, ref mark; game.marks.slice()) {
        if (!mark.area.exists || !rowOf(graph.rows.slice(), mark.area.value).exists) {
            graph.chips.append(cast(ushort) index);
        }
    }
    foreach (index, ref crossing; game.areas.crossings.slice()) {
        MaybeIndex!uint near = rowOf(graph.rows.slice(), crossing.near);
        MaybeIndex!uint far = rowOf(graph.rows.slice(), crossing.far);
        if (near.exists && far.exists) {
            graph.links.append(Link(cast(uint) index, near.value, far.value));
        }
    }
    Maybe!AreaId here = game.areas.current.leaf();
    Maybe!AreaId target = targetArea(game);
    if (here.exists && target.exists && wayBetween(game, here.value, target.value, graph.way)) {
        graph.joined = Joined.joined;
    }
    if (here.exists) {
        graph.here = rowOf(graph.rows.slice(), here.value);
    }
    graph.chosen = chosenOf(game, graph);
    graph.opened = openedOf(graph);
    return graph;
}

bool isOnMap(ref const MapGraph graph, Place place) {
    final switch (place.kind) {
        case PlaceKind.area:
            return rowOf(graph.rows.slice(), AreaId(place.index)).exists;
        case PlaceKind.mark:
            return chipOf(graph, place.index).exists;
    }
}

Maybe!Place chosenOf(ref const Game game, ref const MapGraph graph) {
    Maybe!Place chosen = game.areas.chosen;
    if (chosen.exists && isOnMap(graph, chosen.value)) {
        return chosen;
    } else if (graph.here.exists) {
        return Maybe!Place.of(areaPlace(graph.rows.ptr[graph.here.value].area));
    } else if (graph.rows.length > 0) {
        return Maybe!Place.of(areaPlace(graph.rows.ptr[0].area));
    } else if (graph.chips.length > 0) {
        return Maybe!Place.of(markPlace(graph.chips.ptr[0]));
    } else {
        return Maybe!Place.init;
    }
}

MaybeIndex!uint openedOf(ref const MapGraph graph) {
    MaybeIndex!uint row;
    if (graph.chosen.exists && graph.chosen.value.kind == PlaceKind.area) {
        row = rowOf(graph.rows.slice(), AreaId(graph.chosen.value.index));
    } else if (graph.chosen.exists) {
        row = rowOfChip(graph, chipOf(graph, graph.chosen.value.index).value);
    }
    if (row.exists) {
        return MaybeIndex!uint.of(graph.rows.ptr[row.value].card);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isOpened(ref const MapGraph graph, uint card) {
    return graph.opened == MaybeIndex!uint.of(card);
}

Place firstMarkOn(ref const Game game) {
    MapGraph graph = graphOf(game);
    Place first = markPlace(0);
    if (graph.chips.length > 0) {
        first = markPlace(graph.chips.ptr[0]);
    }
    graph.release();
    return first;
}

Maybe!Place chosenNow(ref const Game game) {
    MapGraph graph = graphOf(game);
    Maybe!Place chosen = graph.chosen;
    graph.release();
    return chosen;
}

struct Target {
    Place place;
    ScreenPoint at;
}

void targetsOf(ref const MapGraph graph, ref Array!Target targets) {
    int lowest = 0;
    int leftmost = 0;
    foreach (index, ref card; graph.cards.slice()) {
        float x = card.cell.column * NAV_ACROSS;
        float y = card.cell.line * NAV_DOWN;
        lowest = higherOf(lowest, card.cell.line);
        leftmost = lowerOf(leftmost, card.cell.column);
        if (isOpened(graph, cast(uint) index)) {
            float step = lowerOf(1.0f, (NAV_DOWN - 1) / card.count);
            foreach (k; 0 .. card.count) {
                const(Row)* row = &graph.rows.ptr[card.first + k];
                float rowY = y + k * step;
                targets.append(Target(areaPlace(row.area), ScreenPoint(x, rowY)));
                foreach (j; 0 .. row.chipCount) {
                    targets.append(Target(markPlace(graph.chips.ptr[row.firstChip + j]), ScreenPoint(x + 1 + j * NAV_CHIP_STEP, rowY)));
                }
            }
        } else {
            targets.append(Target(areaPlace(card.area), ScreenPoint(x, y)));
        }
    }
    foreach (j; graph.strip .. cast(uint) graph.chips.length) {
        targets.append(Target(markPlace(graph.chips.ptr[j]), ScreenPoint(leftmost * NAV_ACROSS + (j - graph.strip), (lowest + 1) * NAV_DOWN)));
    }
}

ScreenPoint directionOf(ChoiceStep step) {
    final switch (step) {
        case ChoiceStep.up:
            return ScreenPoint(0, -1);
        case ChoiceStep.down:
            return ScreenPoint(0, 1);
        case ChoiceStep.left:
            return ScreenPoint(-1, 0);
        case ChoiceStep.right:
            return ScreenPoint(1, 0);
    }
}

Maybe!Place nearestToward(const(Target)[] targets, ScreenPoint from, ScreenPoint toward) {
    Maybe!Place best;
    float least = 0;
    foreach (ref target; targets) {
        float dx = target.at.x - from.x;
        float dy = target.at.y - from.y;
        float along = dx * toward.x + dy * toward.y;
        float side = fabsf(dx * toward.y - dy * toward.x);
        if (along > 0) {
            float score = along + SIDEWAYS_WEIGHT * side;
            if (side > along) {
                score += OUTSIDE_CONE;
            }
            if (!best.exists || score < least) {
                best = Maybe!Place.of(target.place);
                least = score;
            }
        }
    }
    return best;
}

MaybeIndex!uint targetOf(const(Target)[] targets, Place place) {
    uint index = 0;
    while (index < targets.length && targets[index].place != place) {
        index += 1;
    }
    if (index < targets.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

immutable Maybe!ChoiceStep[ACTION_COUNT] CHOICE_STEPS = [
    Action.forward: Maybe!ChoiceStep.of(ChoiceStep.up),
    Action.lookUp: Maybe!ChoiceStep.of(ChoiceStep.up),
    Action.back: Maybe!ChoiceStep.of(ChoiceStep.down),
    Action.lookDown: Maybe!ChoiceStep.of(ChoiceStep.down),
    Action.left: Maybe!ChoiceStep.of(ChoiceStep.left),
    Action.turnLeft: Maybe!ChoiceStep.of(ChoiceStep.left),
    Action.right: Maybe!ChoiceStep.of(ChoiceStep.right),
    Action.turnRight: Maybe!ChoiceStep.of(ChoiceStep.right),
];

Maybe!ChoiceStep choiceStepOf(Bound bound) {
    if (isExtra(bound)) {
        return Maybe!ChoiceStep.init;
    } else {
        return CHOICE_STEPS[bound.id];
    }
}

void stepChoice(ref Game game, ChoiceStep step) {
    MapGraph graph = graphOf(game);
    game.areas.removing = MaybeIndex!uint.init;
    if (graph.chosen.exists) {
        Array!Target targets;
        targetsOf(graph, targets);
        ScreenPoint from = targets.ptr[targetOf(targets.slice(), graph.chosen.value).value].at;
        Maybe!Place next = nearestToward(targets.slice(), from, directionOf(step));
        if (next.exists) {
            game.areas.chosen = next;
        } else {
            game.areas.chosen = graph.chosen;
        }
        targets.release();
    }
    graph.release();
}

void confirmChosen(ref Game game) {
    Maybe!Place chosen = chosenNow(game);
    if (chosen.exists && chosen.value.kind == PlaceKind.mark && game.offering.exists) {
        travelToMark(game, chosen.value.index);
    } else if (chosen.exists && chosen.value.kind == PlaceKind.mark) {
        leadHere(game, chosen.value.index);
    } else if (chosen.exists) {
        showWayTo(game, placeCode(chosen.value));
    }
}

void choosePlace(ref Game game, uint code) {
    game.areas.chosen = Maybe!Place.of(placeOfCode(code));
    game.areas.removing = MaybeIndex!uint.init;
}

void showWayTo(ref Game game, uint code) {
    game.areas.chosen = Maybe!Place.of(placeOfCode(code));
    game.areas.target = Maybe!Place.of(placeOfCode(code));
}

void showWayBack(ref Game game, uint code) {
    game.areas.target = Maybe!Place.init;
}

void markHere(ref Game game, uint index) {
    size_t before = game.marks.length;
    game.areas.removing = MaybeIndex!uint.init;
    game.toggleMark();
    if (game.marks.length > before) {
        game.areas.chosen = Maybe!Place.of(markPlace(cast(uint) game.marks.length - 1));
    }
}

void leadHere(ref Game game, uint mark) {
    game.leadTo(MaybeIndex!uint.of(mark + 1));
    game.areas.chosen = Maybe!Place.of(markPlace(mark));
    game.areas.target = Maybe!Place.of(markPlace(mark));
}

void toggleLead(ref Game game, uint mark) {
    if (game.led == MaybeIndex!uint.of(mark + 1)) {
        game.leadTo(MaybeIndex!uint.init);
        game.areas.target = Maybe!Place.init;
    } else {
        leadHere(game, mark);
    }
}

void toggleLeadHome(ref Game game, uint index) {
    if (game.led == MaybeIndex!uint.of(0)) {
        game.leadTo(MaybeIndex!uint.init);
    } else {
        game.leadTo(MaybeIndex!uint.of(0));
    }
}

void renameMark(ref Game game, uint mark) {
    game.areas.removing = MaybeIndex!uint.init;
    game.startNaming(NameOwner.mark, mark, game.marks.ptr[mark].name);
}

void removeMarkTwice(ref Game game, uint mark) {
    if (game.areas.removing == MaybeIndex!uint.of(mark)) {
        Maybe!AreaId area = game.marks.ptr[mark].area;
        game.removeMark(mark);
        if (area.exists) {
            game.areas.chosen = Maybe!Place.of(areaPlace(area.value));
        }
    } else {
        game.areas.removing = MaybeIndex!uint.of(mark);
    }
}

void visitMark(ref Game game, uint mark) {
    if (game.rules == Rules.creative) {
        game.placeAt(game.marks.ptr[mark].at, Length(0));
    }
}

void visitHome(ref Game game, uint index) {
    if (game.rules == Rules.creative) {
        game.placeAt(game.home.value, Length(0));
    }
}

void renameChosen(ref Game game) {
    Maybe!Place chosen = chosenNow(game);
    if (chosen.exists && chosen.value.kind == PlaceKind.mark) {
        renameMark(game, chosen.value.index);
    }
}

void removeChosen(ref Game game) {
    Maybe!Place chosen = chosenNow(game);
    if (chosen.exists && chosen.value.kind == PlaceKind.mark) {
        removeMarkTwice(game, chosen.value.index);
    }
}

float glowOf(ref const Game game, AreaId area) {
    uint found = discoveryOf(game, area).value;
    if (found < game.areas.fresh.places) {
        return 0;
    } else {
        Time since = game.time - higherOf(game.areas.shownAt, game.areas.found.ptr[found].at);
        return clamped(1 - (since / AREA_TOAST).value, 0.0f, 1.0f);
    }
}

float wayGlowOf(ref const Game game, uint crossing) {
    if (crossing < game.areas.fresh.ways) {
        return 0;
    } else {
        Time since = game.time - higherOf(game.areas.shownAt, game.areas.crossings.ptr[crossing].last);
        return clamped(1 - (since / AREA_TOAST).value, 0.0f, 1.0f);
    }
}

bool isOnWay(const(AreaId)[] way, AreaId area) {
    size_t index = 0;
    while (index < way.length && way[index] != area) {
        index += 1;
    }
    return index < way.length;
}

bool isWayLink(const(AreaId)[] way, AreaId one, AreaId other) {
    size_t index = 1;
    while (index < way.length && !((way[index - 1] == one && way[index] == other) || (way[index - 1] == other && way[index] == one))) {
        index += 1;
    }
    return index < way.length;
}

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

struct PlacesPanes {
    Box map;
    Box about;
}

PlacesPanes panesOf(ref const Hud hud, Box body) {
    float pad = hud.padding();
    float about = lowerOf(hud.columns(ABOUT_COLUMNS), floorf(body.w * ABOUT_SHARE));
    return PlacesPanes(Box(body.x, body.y, body.w - about - 2 * pad, body.h), Box(body.x + body.w - about, body.y, about, body.h));
}

struct Sizes {
    float cardW;
    float rowH;
    float cellH;
    float gapX;
    float gapY;
    float lane;
    Showing showing;
    uint rooms;
}

struct Shape {
    Box box;
    uint first;
    uint count;
}

struct Line {
    LineKind kind;
    uint card;
    uint row;
    float top;
    float end;
    uint hidden;
}

struct Overflow {
    Box box;
    uint chip;
    uint count;
}

struct Picture {
    Sizes sizes;
    Box area;
    Box strip;
    ScreenPoint origin;
    Array!Shape cards;
    Array!Line lines;
    Array!uint standIn;
    Array!(Maybe!Box) chips;
    Array!Overflow overflows;

    void release() {
        cards.release();
        lines.release();
        standIn.release();
        chips.release();
        overflows.release();
    }
}

float chipWidth(ref const Hud hud) {
    return hud.columns(CHIP_COLUMNS) + hud.padding();
}

float chipStep(ref const Hud hud) {
    return chipWidth(hud) + hud.padding();
}

float cardWidth(ref const Hud hud) {
    size_t longest = 0;
    foreach (ref kind; areaKinds.slice()) {
        longest = higherOf(longest, kind.title.length);
    }
    return hud.columns(cast(uint) longest + MOST_INDENTS * INDENT_COLUMNS) + CHIPS_RESERVED * chipStep(hud) + 2 * hud.padding();
}

Sizes sizesOf(ref const Hud hud, Showing showing, uint rooms, float cardW) {
    float rowH = hud.rowHeight();
    uint lines = 1;
    final switch (showing) {
        case Showing.full:
            lines = rooms + 2;
            break;
        case Showing.titles:
            break;
    }
    return Sizes(cardW, rowH, lines * rowH, hud.columns(GAP_COLUMNS), GAP_ROWS * rowH, LANE_STEP * hud.scale, showing, rooms);
}

uint mostRoomsOf(ref const MapGraph graph) {
    uint most = 0;
    foreach (ref card; graph.cards.slice()) {
        most = higherOf(most, card.count - 1);
    }
    return most;
}

GridCell extentOf(ref const MapGraph graph) {
    GridCell extent = GridCell(0, 0);
    foreach (ref card; graph.cards.slice()) {
        extent.column = higherOf(extent.column, card.cell.column * signOf(card.cell.column));
        extent.line = higherOf(extent.line, card.cell.line * signOf(card.cell.line));
    }
    return extent;
}

Sizes sizesFor(ref const Hud hud, ref const MapGraph graph, Box area) {
    Sizes least = sizesOf(hud, Showing.full, MOST_SHOWN_ROOMS, cardWidth(hud));
    if (!isFitting(graph, least, area)) {
        return sizesOf(hud, Showing.titles, 0, least.cardW);
    } else {
        GridCell extent = extentOf(graph);
        float wide = floorf((area.w / 2 - extent.column * least.gapX) / (extent.column + 0.5f));
        float tall = (area.h / 2 - extent.line * least.gapY) / (extent.line + 0.5f);
        uint lines = cast(uint) higherOf(floorf(tall / least.rowH), 0.0f);
        uint rooms = MOST_SHOWN_ROOMS;
        if (lines > MOST_SHOWN_ROOMS + 2) {
            rooms = higherOf(lowerOf(lines - 2, mostRoomsOf(graph)), MOST_SHOWN_ROOMS);
        }
        float cardW = clamped(wide, least.cardW, higherOf(least.cardW, hud.columns(MOST_CARD_COLUMNS)));
        return sizesOf(hud, Showing.full, rooms, cardW);
    }
}

ScreenPoint originOf(Sizes sizes, Box area, ScreenPoint by) {
    return ScreenPoint(floorf(area.x + (area.w - sizes.cardW) / 2 + by.x), floorf(area.y + (area.h - sizes.cellH) / 2 + by.y));
}

Box cellBoxAt(ScreenPoint origin, Sizes sizes, GridCell cell) {
    return Box(origin.x + cell.column * (sizes.cardW + sizes.gapX), origin.y + cell.line * (sizes.cellH + sizes.gapY), sizes.cardW, sizes.cellH);
}

bool isWithin(Box outer, Box inner) {
    return inner.x >= outer.x && inner.y >= outer.y && inner.x + inner.w <= outer.x + outer.w && inner.y + inner.h <= outer.y + outer.h;
}

Box overlapOf(Box one, Box other) {
    float x = higherOf(one.x, other.x);
    float y = higherOf(one.y, other.y);
    return Box(x, y, lowerOf(one.x + one.w, other.x + other.w) - x, lowerOf(one.y + one.h, other.y + other.h) - y);
}

bool isMeeting(Box one, Box other) {
    Box both = overlapOf(one, other);
    return both.w > 0 && both.h > 0;
}

bool isFitting(ref const MapGraph graph, Sizes sizes, Box area) {
    ScreenPoint origin = originOf(sizes, area, ScreenPoint(0, 0));
    size_t index = 0;
    while (index < graph.cards.length && isWithin(area, cellBoxAt(origin, sizes, graph.cards.ptr[index].cell))) {
        index += 1;
    }
    return index == graph.cards.length;
}

float labelLeft(ref const Hud hud, float x, ubyte depth) {
    return x + hud.padding() + hud.columns(INDENT_COLUMNS * lowerOf(cast(uint) depth, MOST_INDENTS));
}

bool isHereBeyond(ref const MapGraph graph, uint card, uint shownRooms) {
    return graph.here.exists && graph.rows.ptr[graph.here.value].card == card && graph.here.value - graph.cards.ptr[card].first > shownRooms;
}

bool isRoomShown(ref const MapGraph graph, uint card, uint k, uint shownRooms) {
    uint row = graph.cards.ptr[card].first + k;
    if (shownRooms + 1 >= graph.cards.ptr[card].count) {
        return true;
    } else if (isHereBeyond(graph, card, shownRooms)) {
        return k < shownRooms || graph.here == MaybeIndex!uint.of(row);
    } else {
        return k <= shownRooms;
    }
}

const(char)[] markName(ref const Game game, uint mark) {
    return game.marks.ptr[mark].name.slice();
}

void placeChips(ref const Hud hud, ref Picture picture, uint first, uint count, float x, float top) {
    float chipW = chipWidth(hud);
    float step = chipStep(hud);
    foreach (k; 0 .. count) {
        picture.chips.ptr[first + k] = Maybe!Box.of(Box(x + k * step, top, chipW, picture.sizes.rowH - hud.scale));
    }
}

float shareLevel(const(float)[] wants, float room) {
    Array!float sorted;
    foreach (want; wants) {
        size_t at = sorted.length;
        sorted.append(want);
        while (at > 0 && sorted.ptr[at - 1] > want) {
            sorted.ptr[at] = sorted.ptr[at - 1];
            at -= 1;
        }
        sorted.ptr[at] = want;
    }
    float left = room;
    size_t index = 0;
    while (index < sorted.length && sorted.ptr[index] * (sorted.length - index) <= left) {
        left -= sorted.ptr[index];
        index += 1;
    }
    float level = float.infinity;
    if (index < sorted.length) {
        level = left / (sorted.length - index);
    }
    sorted.release();
    return level;
}

float placeNamedChips(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref Picture picture, ref const Row shown, float right, float room, float top) {
    float pad = hud.padding();
    float chipW = chipWidth(hud);
    Array!float wants;
    foreach (k; 0 .. shown.chipCount) {
        wants.append(hud.textWidth(markName(game, graph.chips.ptr[shown.firstChip + k])));
    }
    float level = shareLevel(wants.slice(), room - shown.chipCount * chipStep(hud));
    float total = 0;
    foreach (k; 0 .. shown.chipCount) {
        wants.ptr[k] = chipW + floorf(lowerOf(wants.ptr[k], level));
        total += wants.ptr[k] + pad;
    }
    float left = right - total + pad;
    float x = left;
    foreach (k; 0 .. shown.chipCount) {
        picture.chips.ptr[shown.firstChip + k] = Maybe!Box.of(Box(x, top, wants.ptr[k], picture.sizes.rowH - hud.scale));
        x += wants.ptr[k] + pad;
    }
    wants.release();
    return left;
}

void addPlaceLine(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref Picture picture, uint card, uint row, Box cell, uint first) {
    float pad = hud.padding();
    float rowH = picture.sizes.rowH;
    float step = chipStep(hud);
    float top = cell.y + (picture.lines.length - first) * rowH;
    float right = cell.x + picture.sizes.cardW - pad;
    const(Row)* shown = &graph.rows.ptr[row];
    float start = labelLeft(hud, cell.x, shown.depth) + hud.textWidth(areaTitle(shown.area)) + pad;
    uint fit = cast(uint) floorf((right - start + pad) / step);
    uint line = cast(uint) picture.lines.length;
    picture.standIn.ptr[row] = line;
    if (shown.chipCount <= fit) {
        float left = placeNamedChips(hud, game, graph, picture, *shown, right, right - start + pad, top);
        picture.lines.append(Line(LineKind.place, card, row, top, left - pad, 0));
    } else if (isOpened(graph, card)) {
        float left = right - fit * step + pad;
        picture.lines.append(Line(LineKind.place, card, row, top, left - pad, 0));
        placeChips(hud, picture, shown.firstChip, fit, left, top);
        float wrapped = labelLeft(hud, cell.x, shown.depth);
        uint across = cast(uint) floorf((right - wrapped + pad) / step);
        uint placed = fit;
        while (placed < shown.chipCount) {
            float under = cell.y + (picture.lines.length - first) * rowH;
            uint now = lowerOf(across, shown.chipCount - placed);
            picture.lines.append(Line(LineKind.marks, card, row, under, wrapped, 0));
            placeChips(hud, picture, shown.firstChip + placed, now, wrapped, under);
            placed += now;
        }
    } else {
        float left = right - fit * step + pad;
        picture.lines.append(Line(LineKind.place, card, row, top, left - pad, 0));
        placeChips(hud, picture, shown.firstChip, fit - 1, left, top);
        picture.overflows.append(Overflow(Box(left + (fit - 1) * step, top, chipWidth(hud), rowH - hud.scale), shown.firstChip + fit - 1, shown.chipCount - fit + 1));
    }
    if (isOpened(graph, card) && graph.here == MaybeIndex!uint.of(row)) {
        picture.lines.append(Line(LineKind.here, card, row, cell.y + (picture.lines.length - first) * rowH, cell.x + picture.sizes.cardW, 0));
    }
}

void layCard(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref Picture picture, uint index) {
    const(Card)* card = &graph.cards.ptr[index];
    Box cell = cellBoxAt(picture.origin, picture.sizes, card.cell);
    uint first = cast(uint) picture.lines.length;
    addPlaceLine(hud, game, graph, picture, index, card.first, cell, first);
    if (picture.sizes.showing == Showing.titles && !isOpened(graph, index)) {
        foreach (room; card.first + 1 .. card.first + card.count) {
            picture.standIn.ptr[room] = first;
        }
    } else {
        uint shownRooms = card.count - 1;
        if (!isOpened(graph, index) && card.count > picture.sizes.rooms + 2) {
            shownRooms = picture.sizes.rooms;
        }
        uint hidden = 0;
        foreach (k; 1 .. card.count) {
            if (isRoomShown(graph, index, k, shownRooms)) {
                addPlaceLine(hud, game, graph, picture, index, card.first + k, cell, first);
            } else {
                hidden += 1;
            }
        }
        if (hidden > 0) {
            uint more = cast(uint) picture.lines.length;
            picture.lines.append(Line(LineKind.more, index, card.first, cell.y + (more - first) * picture.sizes.rowH, cell.x + picture.sizes.cardW, hidden));
            foreach (k; 1 .. card.count) {
                if (!isRoomShown(graph, index, k, shownRooms)) {
                    picture.standIn.ptr[card.first + k] = more;
                }
            }
        }
    }
    uint count = cast(uint) picture.lines.length - first;
    float extra = (count - 1) * picture.sizes.rowH;
    float lift = 0;
    if (isOpened(graph, index) && coveredBy(graph, picture, index, Box(cell.x, cell.y - extra, cell.w, extra)) < coveredBy(graph, picture, index, Box(cell.x, cell.y + picture.sizes.rowH, cell.w, extra))) {
        lift = extra;
        foreach (ref line; picture.lines.slice()[first .. $]) {
            line.top -= lift;
        }
        const(Row)* last = &graph.rows.ptr[card.first + card.count - 1];
        foreach (chip; graph.rows.ptr[card.first].firstChip .. last.firstChip + last.chipCount) {
            picture.chips.ptr[chip].value().y -= lift;
        }
    }
    picture.cards.append(Shape(Box(cell.x, cell.y - lift, picture.sizes.cardW, count * picture.sizes.rowH), first, count));
}

bool isWayCard(ref const MapGraph graph, uint card) {
    uint first = graph.cards.ptr[card].first;
    uint end = first + graph.cards.ptr[card].count;
    while (first < end && !isOnWay(graph.way.slice(), graph.rows.ptr[first].area)) {
        first += 1;
    }
    return first < end;
}

uint coveredBy(ref const MapGraph graph, ref const Picture picture, uint card, Box cover) {
    uint covered = 0;
    foreach (index, ref other; graph.cards.slice()) {
        if (index != card && isMeeting(cover, cellBoxAt(picture.origin, picture.sizes, other.cell))) {
            covered += 1;
            if (isWayCard(graph, cast(uint) index)) {
                covered += WAY_COVER;
            }
        }
    }
    return covered;
}

uint stripChipsAcross(ref const Hud hud, float width, uint line) {
    float room = width;
    if (line == 0) {
        room -= hud.textWidth(STRIP_LABEL) + hud.padding();
    }
    return higherOf(cast(uint) floorf((room + hud.padding()) / chipStep(hud)), 1u);
}

float stripHeight(ref const Hud hud, ref const MapGraph graph, float width) {
    uint left = cast(uint) graph.chips.length - graph.strip;
    uint lines = 0;
    while (left > 0) {
        left -= lowerOf(left, stripChipsAcross(hud, width, lines));
        lines += 1;
    }
    return lines * hud.rowHeight();
}

void layStrip(ref const Hud hud, ref const MapGraph graph, ref Picture picture, Box strip) {
    picture.strip = strip;
    uint chip = graph.strip;
    uint line = 0;
    while (chip < graph.chips.length) {
        uint now = lowerOf(stripChipsAcross(hud, strip.w, line), cast(uint) graph.chips.length - chip);
        float x = strip.x;
        if (line == 0) {
            x += hud.textWidth(STRIP_LABEL) + hud.padding();
        }
        placeChips(hud, picture, chip, now, x, strip.y + line * hud.rowHeight());
        chip += now;
        line += 1;
    }
}

Picture pictureOf(ref const Hud hud, ref const Game game, ref const MapGraph graph, Sizes sizes, Box area, Box strip, ScreenPoint by) {
    Picture picture;
    picture.sizes = sizes;
    picture.area = area;
    picture.origin = originOf(sizes, area, by);
    picture.standIn.resize(graph.rows.length);
    picture.chips.resize(graph.chips.length);
    foreach (index; 0 .. cast(uint) graph.cards.length) {
        layCard(hud, game, graph, picture, index);
    }
    layStrip(hud, graph, picture, strip);
    return picture;
}

ScreenPoint shiftToShow(Box area, Box shown) {
    float dx = 0;
    float dy = 0;
    if (shown.x < area.x || shown.w > area.w) {
        dx = area.x - shown.x;
    } else if (shown.x + shown.w > area.x + area.w) {
        dx = area.x + area.w - shown.x - shown.w;
    }
    if (shown.y < area.y || shown.h > area.h) {
        dy = area.y - shown.y;
    } else if (shown.y + shown.h > area.y + area.h) {
        dy = area.y + area.h - shown.y - shown.h;
    }
    return ScreenPoint(dx, dy);
}

void clippedRect(ref Hud hud, Box clip, Box box, uint color) {
    Box cut = overlapOf(clip, box);
    if (cut.w > 0 && cut.h > 0) {
        hud.rect(cut.x, cut.y, cut.w, cut.h, color);
    }
}

void clippedOutline(ref Hud hud, Box clip, Box box, float thickness, uint color) {
    clippedRect(hud, clip, Box(box.x, box.y, box.w, thickness), color);
    clippedRect(hud, clip, Box(box.x, box.y + box.h - thickness, box.w, thickness), color);
    clippedRect(hud, clip, Box(box.x, box.y, thickness, box.h), color);
    clippedRect(hud, clip, Box(box.x + box.w - thickness, box.y, thickness, box.h), color);
}

void clippedText(ref Hud hud, Box clip, float x, float top, const(char)[] text, uint color) {
    float advance = hud.atlas.advance;
    if (top >= clip.y && top + hud.atlas.lineHeight <= clip.y + clip.h) {
        size_t first = cast(size_t) clamped(ceilf((clip.x - x) / advance), 0.0f, cast(float) text.length);
        size_t end = cast(size_t) clamped(floorf((clip.x + clip.w - x) / advance), cast(float) first, cast(float) text.length);
        hud.text(x + first * advance, top, text[first .. end], color);
    }
}

ScreenPoint between(ScreenPoint from, ScreenPoint to, float share) {
    return ScreenPoint(from.x + (to.x - from.x) * share, from.y + (to.y - from.y) * share);
}

void clippedLine(ref Hud hud, Box clip, ScreenPoint from, ScreenPoint to, float thickness, uint color) {
    float half = thickness / 2;
    float dx = to.x - from.x;
    float dy = to.y - from.y;
    float[4] toward = [-dx, dx, -dy, dy];
    float[4] room = [from.x - clip.x - half, clip.x + clip.w - half - from.x, from.y - clip.y - half, clip.y + clip.h - half - from.y];
    float enter = 0;
    float leave = 1;
    foreach (k; 0 .. 4) {
        if (toward[k] == 0) {
            if (room[k] < 0) {
                leave = -1;
            }
        } else if (toward[k] < 0) {
            enter = higherOf(enter, room[k] / toward[k]);
        } else {
            leave = lowerOf(leave, room[k] / toward[k]);
        }
    }
    if (enter < leave) {
        hud.line(between(from, to, enter), between(from, to, leave), thickness, color);
    }
}

void spot(ref Hud hud, Box clip, Maybe!Box cover, Box box, UiAction action) {
    Box cut = overlapOf(clip, box);
    if (cut.w > 0 && cut.h > 0 && !(cover.exists && isMeeting(cover.value, cut))) {
        hud.hotspot(cut, action);
    }
}

struct Lanes {
    int key;
    uint used;
}

uint laneOf(ref Array!Lanes lanes, int key) {
    size_t index = 0;
    while (index < lanes.length && lanes.ptr[index].key != key) {
        index += 1;
    }
    if (index == lanes.length) {
        lanes.append(Lanes(key, 0));
    }
    uint lane = lanes.ptr[index].used;
    lanes.ptr[index].used += 1;
    return lane;
}

float laneAcross(ref const Picture picture, int column, uint lane) {
    Sizes sizes = picture.sizes;
    uint lanes = higherOf(cast(uint) floorf(sizes.gapX / sizes.lane), FIRST_ACROSS_LANE + 1) - FIRST_ACROSS_LANE;
    return picture.origin.x + column * (sizes.cardW + sizes.gapX) + sizes.cardW + sizes.lane * (FIRST_ACROSS_LANE + lane % lanes);
}

float laneDown(ref const Picture picture, int line, uint lane) {
    Sizes sizes = picture.sizes;
    uint lanes = higherOf(cast(uint) floorf(sizes.gapY / sizes.lane), FIRST_DOWN_LANE + 1) - FIRST_DOWN_LANE;
    return picture.origin.y + line * (sizes.cellH + sizes.gapY) + sizes.cellH + sizes.lane * (FIRST_DOWN_LANE + lane % lanes);
}

struct Path {
    ScreenPoint[MOST_PATH_POINTS] points;
    uint count;
    Look look;
    uint crossing;
    Route route;
    uint card;

    void add(ScreenPoint point) {
        points[count] = point;
        count += 1;
    }
}

struct Ends {
    uint near;
    uint far;
    Side nearSide;
    Side farSide;
}

Ends endsOf(ref const Picture picture, ref const MapGraph graph, ref const Link link) {
    uint near = picture.standIn.ptr[link.near];
    uint far = picture.standIn.ptr[link.far];
    GridCell from = graph.cards.ptr[picture.lines.ptr[near].card].cell;
    GridCell to = graph.cards.ptr[picture.lines.ptr[far].card].cell;
    if (to.column > from.column) {
        return Ends(near, far, Side.right, Side.left);
    } else if (to.column < from.column) {
        return Ends(near, far, Side.left, Side.right);
    } else {
        return Ends(near, far, Side.right, Side.right);
    }
}

bool isInside(ref const Picture picture, Ends ends) {
    return picture.lines.ptr[ends.near].card == picture.lines.ptr[ends.far].card;
}

float sideX(ref const Picture picture, uint line, Side side) {
    Box box = picture.cards.ptr[picture.lines.ptr[line].card].box;
    final switch (side) {
        case Side.left:
            return box.x;
        case Side.right:
            return box.x + box.w;
    }
}

Look lookOf(ref const Game game, ref const MapGraph graph, ref const Link link) {
    AreaId near = graph.rows.ptr[link.near].area;
    AreaId far = graph.rows.ptr[link.far].area;
    Maybe!AreaId chosen;
    if (graph.chosen.exists) {
        chosen = areaOfPlace(game, graph.chosen.value);
    }
    if (isWayLink(graph.way.slice(), near, far)) {
        return Look.way;
    } else if (chosen.exists && (chosen.value == near || chosen.value == far)) {
        return Look.touching;
    } else {
        return Look.faint;
    }
}

ubyte shownDepth(ref const MapGraph graph, ref const Picture picture, uint line) {
    final switch (picture.lines.ptr[line].kind) {
        case LineKind.place:
            return cast(ubyte) lowerOf(cast(uint) graph.rows.ptr[picture.lines.ptr[line].row].depth, MOST_INDENTS);
        case LineKind.more:
        case LineKind.marks:
        case LineKind.here:
            return 1;
    }
}

Path insideOf(ref const Hud hud, ref const MapGraph graph, ref const Picture picture, Ends ends) {
    uint upper = ends.near;
    uint lower = ends.far;
    if (picture.lines.ptr[lower].top < picture.lines.ptr[upper].top) {
        upper = ends.far;
        lower = ends.near;
    }
    float rowH = picture.sizes.rowH;
    float card = picture.cards.ptr[picture.lines.ptr[upper].card].box.x;
    ubyte deeper = higherOf(shownDepth(graph, picture, upper), shownDepth(graph, picture, lower));
    float x = labelLeft(hud, card, deeper) - hud.columns(1);
    float upperMiddle = picture.lines.ptr[upper].top + floorf((rowH - hud.scale) / 2);
    float lowerMiddle = picture.lines.ptr[lower].top + floorf((rowH - hud.scale) / 2);
    Path path;
    path.route = Route.inside;
    path.card = picture.lines.ptr[upper].card;
    if (shownDepth(graph, picture, upper) == deeper) {
        path.add(ScreenPoint(labelLeft(hud, card, deeper) - hud.scale, upperMiddle));
        path.add(ScreenPoint(x, upperMiddle));
    } else {
        path.add(ScreenPoint(x, picture.lines.ptr[upper].top + rowH - hud.scale));
    }
    if (shownDepth(graph, picture, lower) == deeper) {
        path.add(ScreenPoint(x, lowerMiddle));
        path.add(ScreenPoint(labelLeft(hud, card, deeper) - hud.scale, lowerMiddle));
    } else {
        path.add(ScreenPoint(x, picture.lines.ptr[lower].top));
    }
    return path;
}

void pathsOf(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref const Picture picture, ref Array!Path paths) {
    Array!uint ports;
    Array!uint taken;
    ports.resize(2 * picture.lines.length);
    taken.resize(2 * picture.lines.length);
    foreach (ref link; graph.links.slice()) {
        Ends ends = endsOf(picture, graph, link);
        if (ends.near != ends.far && !isInside(picture, ends)) {
            ports.ptr[2 * ends.near + ends.nearSide] += 1;
            ports.ptr[2 * ends.far + ends.farSide] += 1;
        }
    }
    Array!Lanes across;
    Array!Lanes down;
    float band = picture.sizes.rowH;
    foreach (ref link; graph.links.slice()) {
        Ends ends = endsOf(picture, graph, link);
        if (ends.near != ends.far && isInside(picture, ends)) {
            Path path = insideOf(hud, graph, picture, ends);
            path.look = lookOf(game, graph, link);
            path.crossing = link.crossing;
            paths.append(path);
        } else if (ends.near != ends.far) {
            uint nearPort = 2 * ends.near + ends.nearSide;
            uint farPort = 2 * ends.far + ends.farSide;
            taken.ptr[nearPort] += 1;
            taken.ptr[farPort] += 1;
            float nearY = picture.lines.ptr[ends.near].top + band * taken.ptr[nearPort] / (ports.ptr[nearPort] + 1);
            float farY = picture.lines.ptr[ends.far].top + band * taken.ptr[farPort] / (ports.ptr[farPort] + 1);
            ScreenPoint start = ScreenPoint(sideX(picture, ends.near, ends.nearSide), nearY);
            ScreenPoint end = ScreenPoint(sideX(picture, ends.far, ends.farSide), farY);
            GridCell from = graph.cards.ptr[picture.lines.ptr[ends.near].card].cell;
            GridCell to = graph.cards.ptr[picture.lines.ptr[ends.far].card].cell;
            Path path;
            path.look = lookOf(game, graph, link);
            path.crossing = link.crossing;
            path.add(start);
            if (from.column == to.column || from.column + 1 == to.column || to.column + 1 == from.column) {
                int channel = lowerOf(from.column, to.column);
                if (from.column == to.column) {
                    channel = from.column;
                }
                float x = laneAcross(picture, channel, laneOf(across, channel));
                path.add(ScreenPoint(x, nearY));
                path.add(ScreenPoint(x, farY));
            } else {
                int nearChannel = from.column;
                int farChannel = to.column - 1;
                if (to.column < from.column) {
                    nearChannel = from.column - 1;
                    farChannel = to.column;
                }
                int row = from.line;
                if (to.line < from.line) {
                    row = from.line - 1;
                }
                float nearX = laneAcross(picture, nearChannel, laneOf(across, nearChannel));
                float farX = laneAcross(picture, farChannel, laneOf(across, farChannel));
                float y = laneDown(picture, row, laneOf(down, row));
                path.add(ScreenPoint(nearX, nearY));
                path.add(ScreenPoint(nearX, y));
                path.add(ScreenPoint(farX, y));
                path.add(ScreenPoint(farX, farY));
            }
            path.add(end);
            paths.append(path);
        }
    }
    ports.release();
    taken.release();
    across.release();
    down.release();
}

void drawPath(ref Hud hud, Box clip, ref const Path path, float thickness, uint color) {
    foreach (k; 1 .. path.count) {
        clippedLine(hud, clip, path.points[k - 1], path.points[k], thickness, color);
    }
    foreach (k; 1 .. path.count - 1) {
        ScreenPoint at = path.points[k];
        clippedRect(hud, clip, Box(at.x - thickness / 2, at.y - thickness / 2, thickness, thickness), color);
    }
}

bool isOnLayer(ref const MapGraph graph, ref const Path path, Layer layer) {
    final switch (layer) {
        case Layer.between:
            return path.route == Route.between;
        case Layer.closedCards:
            return path.route == Route.inside && !isOpened(graph, path.card);
        case Layer.openedCard:
            return path.route == Route.inside && isOpened(graph, path.card);
    }
}

void drawLinks(ref Hud hud, ref const Game game, ref const MapGraph graph, Box clip, const(Path)[] paths, Layer layer) {
    float thin = hud.scale;
    float thick = NEEDLE_THICKNESS * hud.scale;
    foreach (ref path; paths) {
        float glow = wayGlowOf(game, path.crossing);
        if (glow > 0 && isOnLayer(graph, path, layer)) {
            drawPath(hud, clip, path, 2 * thick, faded(GOLD, glow * GLOW_SHADE));
        }
    }
    foreach (ref path; paths) {
        if (path.look == Look.faint && isOnLayer(graph, path, layer)) {
            drawPath(hud, clip, path, thin, faded(CYAN, LINK_SHADE));
        }
    }
    foreach (ref path; paths) {
        if (path.look == Look.touching && isOnLayer(graph, path, layer)) {
            drawPath(hud, clip, path, thin, CYAN);
        }
    }
    foreach (ref path; paths) {
        if (path.look == Look.way && isOnLayer(graph, path, layer)) {
            drawPath(hud, clip, path, thick, ROUTE_COLOR);
        }
    }
}

bool isDimmed(ref const Game game, ref const Row row) {
    return game.offering.exists && row.chipCount == 0;
}

bool isCardDimmed(ref const Game game, ref const MapGraph graph, uint card) {
    uint first = graph.cards.ptr[card].first;
    uint last = first + graph.cards.ptr[card].count - 1;
    return game.offering.exists && graph.rows.ptr[last].firstChip + graph.rows.ptr[last].chipCount == graph.rows.ptr[first].firstChip;
}

bool isHereLine(ref const MapGraph graph, ref const Picture picture, uint line) {
    return graph.here.exists && picture.standIn.ptr[graph.here.value] == line;
}

void drawPlaceLine(ref Hud hud, ref const Game game, ref const MapGraph graph, ref const Picture picture, uint index, Maybe!Box cover) {
    Line line = picture.lines.ptr[index];
    Box clip = picture.area;
    const(Row)* row = &graph.rows.ptr[line.row];
    Box band = Box(picture.cards.ptr[line.card].box.x, line.top, picture.sizes.cardW, picture.sizes.rowH - hud.scale);
    Box hit = Box(band.x, band.y, line.end - band.x, band.h);
    Place place = areaPlace(row.area);
    if (row.depth == 0) {
        clippedRect(hud, clip, band, faded(BLACK, TITLE_SHADE));
    }
    float glow = glowOf(game, row.area);
    if (glow > 0) {
        clippedRect(hud, clip, band, faded(GOLD, glow * GLOW_SHADE));
    }
    uint color = WHITE;
    if (isHereLine(graph, picture, index)) {
        clippedRect(hud, clip, band, faded(CYAN, HERE_SHADE));
        color = BLACK;
    } else if (hud.isUnderCursor(hit) && !(cover.exists && cover.value.holds(hud.cursor))) {
        clippedRect(hud, clip, band, HOVERED);
    } else if (isDimmed(game, *row)) {
        color = faded(DIM, DIMMED_SHADE);
    }
    clippedText(hud, clip, labelLeft(hud, band.x, row.depth), band.y, areaTitle(row.area), color);
    if (graph.chosen == Maybe!Place.of(place)) {
        clippedOutline(hud, clip, band, 2 * hud.scale, GOLD);
    } else if (isOnWay(graph.way.slice(), row.area)) {
        clippedOutline(hud, clip, band, hud.scale, ROUTE_COLOR);
    }
    spot(hud, clip, cover, hit, actOn(&choosePlace, placeCode(place)));
}

void drawMoreLine(ref Hud hud, ref const MapGraph graph, ref const Picture picture, uint index, Maybe!Box cover) {
    Line line = picture.lines.ptr[index];
    Box clip = picture.area;
    Box band = Box(picture.cards.ptr[line.card].box.x, line.top, picture.sizes.cardW, picture.sizes.rowH - hud.scale);
    if (isHereLine(graph, picture, index)) {
        clippedRect(hud, clip, band, faded(CYAN, HERE_SHADE));
    } else if (hud.isUnderCursor(band) && !(cover.exists && cover.value.holds(hud.cursor))) {
        clippedRect(hud, clip, band, HOVERED);
    }
    char[LINE_CAPACITY] buffer;
    const(char)[] label = printed(buffer[], "+%u rooms", line.hidden);
    if (line.hidden == 1) {
        label = "+1 room";
    }
    clippedText(hud, clip, labelLeft(hud, band.x, 1), band.y, label, DIM);
    spot(hud, clip, cover, band, actOn(&choosePlace, placeCode(areaPlace(graph.cards.ptr[line.card].area))));
}

void drawChip(ref Hud hud, ref const MapGraph graph, Box clip, Box box, uint mark, const(char)[] label, uint fill, Maybe!Box cover) {
    Place place = markPlace(mark);
    if (hud.isUnderCursor(box) && !(cover.exists && cover.value.holds(hud.cursor))) {
        fill = WHITE;
    }
    clippedRect(hud, clip, box, fill);
    float top = box.y + floorf((box.h - hud.atlas.lineHeight) / 2);
    if (box.w > chipWidth(hud)) {
        float x = box.x + floorf(hud.padding() / 2);
        size_t fits = cast(size_t) higherOf(floorf((box.x + box.w - x) / hud.atlas.advance), 0.0f);
        clippedText(hud, clip, x, top, label[0 .. lowerOf(fits, label.length)], BLACK);
    } else {
        clippedText(hud, clip, box.x + floorf((box.w - hud.textWidth(label)) / 2), top, label, BLACK);
    }
    if (graph.chosen == Maybe!Place.of(place)) {
        clippedOutline(hud, clip, box, 2 * hud.scale, WHITE);
    }
    spot(hud, clip, cover, box, actOn(&choosePlace, placeCode(place)));
}

void drawChips(ref Hud hud, ref const Game game, ref const MapGraph graph, ref const Picture picture, Box clip, uint first, uint end, Maybe!Box cover) {
    foreach (chip; first .. end) {
        if (picture.chips.ptr[chip].exists) {
            char[LINE_CAPACITY] buffer;
            uint mark = graph.chips.ptr[chip];
            const(char)[] name = markName(game, mark);
            const(char)[] label = printed(buffer[], "%u", mark + 1);
            if (picture.chips.ptr[chip].value.w > chipWidth(hud)) {
                label = printed(buffer[], "%u %.*s", mark + 1, cast(int) name.length, name.ptr);
            }
            drawChip(hud, graph, clip, picture.chips.ptr[chip].value, mark, label, GOLD, cover);
        }
    }
}

void drawCard(ref Hud hud, ref const Game game, ref const MapGraph graph, ref const Picture picture, uint index, Maybe!Box cover) {
    Shape shape = picture.cards.ptr[index];
    Box clip = picture.area;
    clippedRect(hud, clip, shape.box, SOLID | OPAQUE);
    uint fill = RAISED;
    if (isCardDimmed(game, graph, index)) {
        fill = faded(RAISED, DIMMED_SHADE);
    }
    clippedRect(hud, clip, shape.box, fill);
    foreach (line; shape.first .. shape.first + shape.count) {
        final switch (picture.lines.ptr[line].kind) {
            case LineKind.place:
                drawPlaceLine(hud, game, graph, picture, line, cover);
                break;
            case LineKind.more:
                drawMoreLine(hud, graph, picture, line, cover);
                break;
            case LineKind.marks:
                break;
            case LineKind.here:
                Line here = picture.lines.ptr[line];
                clippedText(hud, clip, labelLeft(hud, shape.box.x, graph.rows.ptr[here.row].depth), here.top, HERE_TAB, CYAN);
                break;
        }
    }
    if (isOpened(graph, index)) {
        clippedOutline(hud, clip, shape.box, 2 * hud.scale, RIM);
    } else {
        clippedOutline(hud, clip, shape.box, hud.scale, faded(RIM, CARD_RIM_SHADE));
    }
    const(Card)* card = &graph.cards.ptr[index];
    const(Row)* last = &graph.rows.ptr[card.first + card.count - 1];
    drawChips(hud, game, graph, picture, clip, graph.rows.ptr[card.first].firstChip, last.firstChip + last.chipCount, cover);
    foreach (ref overflow; picture.overflows.slice()) {
        if (graph.rows.ptr[rowOfChip(graph, overflow.chip).value].card == index) {
            char[LINE_CAPACITY] buffer;
            drawChip(hud, graph, clip, overflow.box, graph.chips.ptr[overflow.chip], printed(buffer[], "+%u", overflow.count), faded(GOLD, CARD_RIM_SHADE), cover);
        }
    }
    Box tab = Box(shape.box.x, shape.box.y + shape.box.h, hud.textWidth(HERE_TAB) + 2 * hud.padding(), picture.sizes.rowH - hud.scale);
    if (!isOpened(graph, index) && graph.here.exists && picture.lines.ptr[picture.standIn.ptr[graph.here.value]].card == index && !isOverCard(picture, index, tab)) {
        clippedRect(hud, clip, tab, faded(CYAN, HERE_SHADE));
        clippedText(hud, clip, tab.x + hud.padding(), tab.y, HERE_TAB, BLACK);
    }
}

bool isOverCard(ref const Picture picture, uint card, Box box) {
    size_t index = 0;
    while (index < picture.cards.length && (index == card || !isMeeting(box, picture.cards.ptr[index].box))) {
        index += 1;
    }
    return index < picture.cards.length;
}

void drawStrip(ref Hud hud, ref const Game game, ref const MapGraph graph, ref const Picture picture) {
    if (graph.strip < graph.chips.length) {
        clippedText(hud, picture.strip, picture.strip.x, picture.strip.y, STRIP_LABEL, DIM);
        drawChips(hud, game, graph, picture, picture.strip, graph.strip, cast(uint) graph.chips.length, Maybe!Box.init);
    }
}

void markTooltip(ref Hud hud, ref const Game game) {
    Maybe!UiAction action = hud.actionAt();
    if (hud.pointing == Pointing.known && action.exists && action.value.act is &choosePlace && placeOfCode(action.value.index).kind == PlaceKind.mark) {
        char[LINE_CAPACITY] named;
        tooltip(hud, placeTitle(game, placeOfCode(action.value.index).index + 1, named[]));
    }
}

void drawGraph(ref Hud hud, ref const Game game, ref const MapGraph graph, Box pane) {
    float strip = stripHeight(hud, graph, pane.w);
    Box area = Box(pane.x, pane.y, pane.w, pane.h - strip);
    Box below = Box(pane.x, pane.y + pane.h - strip, pane.w, strip);
    hud.panning.box = area;
    Sizes sizes = sizesFor(hud, graph, area);
    Picture picture = pictureOf(hud, game, graph, sizes, area, below, hud.panning.by);
    uint code = placeCode(graph.chosen.value);
    if (hud.shownPlace != Maybe!uint.of(code)) {
        if (graph.opened.exists) {
            ScreenPoint shift = shiftToShow(area, picture.cards.ptr[graph.opened.value].box);
            hud.panning.by = ScreenPoint(hud.panning.by.x + shift.x, hud.panning.by.y + shift.y);
            picture.release();
            picture = pictureOf(hud, game, graph, sizes, area, below, hud.panning.by);
        }
        hud.shownPlace = Maybe!uint.of(code);
    }
    Array!Path paths;
    pathsOf(hud, game, graph, picture, paths);
    drawLinks(hud, game, graph, area, paths.slice(), Layer.between);
    Maybe!Box cover;
    if (graph.opened.exists) {
        cover = Maybe!Box.of(overlapOf(area, picture.cards.ptr[graph.opened.value].box));
    }
    foreach (index; 0 .. cast(uint) graph.cards.length) {
        if (!isOpened(graph, index)) {
            drawCard(hud, game, graph, picture, index, cover);
        }
    }
    drawLinks(hud, game, graph, area, paths.slice(), Layer.closedCards);
    if (graph.opened.exists) {
        drawCard(hud, game, graph, picture, graph.opened.value, Maybe!Box.init);
        drawLinks(hud, game, graph, area, paths.slice(), Layer.openedCard);
    }
    drawStrip(hud, game, graph, picture);
    markTooltip(hud, game);
    paths.release();
    picture.release();
}

void buildPlaces(ref Hud hud, ref const Game game, Box body) {
    char[WAY_CAPACITY] buffer;
    PlacesPanes panes = panesOf(hud, body);
    const(char)[] hint = keysHint(buffer[]);
    uint color = DIM;
    if (game.offering.exists) {
        hint = OFFERING_HINT;
        color = GOLD;
    }
    uint lines = hud.linesIn(hint, panes.map.w);
    Hinting hinting = Hinting.beside;
    if (lines <= MOST_HINT_LINES) {
        hinting = Hinting.below;
        panes.map.h -= lines * hud.rowHeight();
        Panel hinted = Panel(panes.map.x, panes.map.y + panes.map.h, hud.rowHeight(), panes.map.w, lines);
        hud.row(hinted, hint, color);
    }
    MapGraph graph = graphOf(game);
    if (!graph.chosen.exists) {
        Panel told = Panel(panes.map.x, panes.map.y, hud.rowHeight(), panes.map.w, hud.rowsIn(panes.map));
        hud.row(told, NOTHING_YET, DIM);
    } else {
        drawGraph(hud, game, graph, panes.map);
    }
    Panel panel = hud.scrollPanel(panes.about, Column.second);
    buildAbout(hud, game, panel, graph.chosen, graph.way.slice(), graph.joined);
    final switch (hinting) {
        case Hinting.below:
            break;
        case Hinting.beside:
            hud.row(panel, hint, color);
            break;
    }
    hud.closeScroll(panel, panes.about, Column.second);
    graph.release();
}

const(char)[] wayText(const(AreaId)[] way, char[] buffer) {
    size_t length = 0;
    foreach (index, area; way) {
        const(char)[] separator = "";
        if (index > 0) {
            separator = ", ";
        }
        const(char)[] title = areaTitle(area);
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
        const(char)[] chain = wayText(way, titles[]);
        return printed(buffer, "the way, %u passages: %.*s", cast(uint)(way.length - 1), cast(int) chain.length, chain.ptr);
    } else {
        const(char)[] from = areaTitle(here.value);
        const(char)[] to = areaTitle(target.value);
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
    heading(hud, panel, pathText(chain, buffer[]));
    if (game.areas.current.leaf() == Maybe!AreaId.of(shown)) {
        hud.row(panel, HERE_TAB, CYAN);
        surroundingRows(hud, game, panel);
    }
    uint found = discoveryOf(game, shown).value;
    const(char)[] at = clockText(game.areas.found.ptr[found].at, clock[]);
    if (game.areas.found.ptr[found].from.exists) {
        const(char)[] from = areaTitle(game.areas.found.ptr[found].from.value);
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
            const(char)[] title = areaTitle(beyond.value);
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
        path = pathText(chain, buffer[]);
    }
    if (markName(game, mark).length > 0) {
        hud.row(panel, printed(named[], "mark %u, in %.*s", mark + 1, cast(int) path.length, path.ptr), WHITE);
    } else {
        hud.row(panel, printed(named[], "in %.*s", cast(int) path.length, path.ptr), WHITE);
    }
    BeaconSighting seen = game.sightingOfPlace(game.marks.ptr[mark].at);
    float rise = riseOf(game, seen);
    hud.row(panel, printed(named[], "%.1f away, %.1f %s", cast(double) seen.distance.value, cast(double) fabsf(rise), textFor(rise >= 0, "up".ptr, "down".ptr)), DIM);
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
    if (game.home.exists) {
        string leading = LEAD_HOME;
        if (game.led == MaybeIndex!uint.of(0)) {
            leading = STOP_LEADING_HOME;
        }
        buttonRow(hud, panel, leading, Maybe!UiAction.of(actOn(&toggleLeadHome, 0)));
        if (game.rules == Rules.creative) {
            buttonRow(hud, panel, GO_HOME, Maybe!UiAction.of(actOn(&visitHome, 0)));
        }
    }
}

const(char)[] keysHint(char[] buffer) {
    const(char)[] enter = keyLabel(ENTER_KEY);
    const(char)[] mark = keyLabel(MARK_HERE_KEY);
    const(char)[] rename = keyLabel(RENAME_KEY);
    const(char)[] remove = keyLabel(REMOVE_KEY);
    return printed(buffer, "move or look keys choose; %.*s: lead or show the way; %.*s: mark here; %.*s: rename; %.*s twice: remove; drag or wheel: move the map", cast(int) enter.length, enter.ptr, cast(int) mark.length, mark.ptr, cast(int) rename.length, rename.ptr, cast(int) remove.length, remove.ptr);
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
            const(char)[] title = areaTitle(start.value);
            buttonRow(hud, panel, printed(named[], "the way back to %.*s", cast(int) title.length, title.ptr), Maybe!UiAction.of(actOn(&showWayBack, 0)));
        }
    }
}
