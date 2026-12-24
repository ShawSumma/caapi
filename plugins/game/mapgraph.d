module plugins.game.mapgraph;

import core.stdc.math : atan2f, fabsf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, higherOf, lowerOf;
import client.drawing : ScreenPoint;
import plugins.game.altars : travelToMark;
import plugins.game.areas : AreaId, AreaPath, Place, PlaceKind, foundPathOf, targetArea, wayBetween;
import plugins.game.bindings : ACTION_COUNT, Action, Bound, Rules, isExtra;
import plugins.game.finding : arriveAt;
import plugins.game.game : Game;
import plugins.game.marks : leadTo, removeMark, toggleMark;
import plugins.game.naming : NameOwner;
import plugins.game.ui : Screen;

enum uint FIRST_BLOCK = 9;
enum float BLOCK_ACROSS_WEIGHT = 1;
enum float ACROSS_WEIGHT = 3;
enum float CROWD_WEIGHT = 0.25f;
enum float RING_COST = 4;
enum float NAV_ACROSS = 10;
enum float NAV_DOWN = 6;
enum float NAV_CHIP_STEP = 0.25f;
enum float SIDEWAYS_WEIGHT = 2;
enum float OUTSIDE_CONE = 1000;
enum uint PLACE_KIND_STRIDE = 1 << 16;
enum size_t WAY_CAPACITY = 1024;
enum string HERE_TAB = "You are here";

enum ChoiceStep : ubyte {
    up,
    down,
    left,
    right,
}

enum Joined : ubyte {
    apart,
    joined,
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

const(char)[] markName(ref const Game game, uint mark) {
    return game.marks.ptr[mark].name.slice();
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

void stepMark(ref Game game, ChoiceStep step) {
    uint mark = game.areas.chosen.value.index;
    final switch (step) {
        case ChoiceStep.up:
        case ChoiceStep.left:
            mark -= lowerOf(mark, 1u);
            break;
        case ChoiceStep.down:
        case ChoiceStep.right:
            mark = lowerOf(mark + 1, cast(uint) game.marks.length - 1);
            break;
    }
    game.areas.chosen = Maybe!Place.of(markPlace(mark));
}

void stepChoice(ref Game game, ChoiceStep step) {
    if (game.offering.exists) {
        stepMark(game, step);
    } else {
        stepOnMap(game, step);
    }
}

void stepOnMap(ref Game game, ChoiceStep step) {
    MapGraph graph = graphOf(game);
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
    game.startNaming(NameOwner.mark, mark, game.marks.ptr[mark].name);
}

void unmark(ref Game game, uint mark) {
    Maybe!AreaId area = game.marks.ptr[mark].area;
    game.removeMark(mark);
    if (area.exists) {
        game.areas.chosen = Maybe!Place.of(areaPlace(area.value));
    }
}

void visitMark(ref Game game, uint mark) {
    if (game.rules == Rules.creative) {
        arriveAt(game, game.marks.ptr[mark].at);
        game.closeScreen();
    }
}

void visitHome(ref Game game, uint index) {
    if (game.rules == Rules.creative) {
        arriveAt(game, game.home.value);
        game.closeScreen();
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
        unmark(game, chosen.value.index);
    }
}
