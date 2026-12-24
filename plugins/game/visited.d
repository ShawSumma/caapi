module plugins.game.visited;

import core.stdc.math : ceilf, floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Time;
import client.drawing : ScreenPoint;
import plugins.game.areas : AREA_TOAST, AreaId, Place, PlaceKind, areaOfPlace, areaTitle, discoveryOf;
import plugins.game.game : Game;
import plugins.game.hud : BLACK, Box, CYAN, Column, DIM, GOLD, HOVERED, Hud, LINE_CAPACITY, NEEDLE_THICKNESS, Panel, Pointing, RAISED, RIM, ROUTE_COLOR, SOLID, WHITE, faded, placeTitle;
import plugins.game.mapabout : buildAbout, keysHint;
import plugins.game.mapgraph : Card, GridCell, HERE_TAB, Link, MapGraph, Row, WAY_CAPACITY, areaPlace, choosePlace, graphOf, isOpened, markName, markPlace, placeCode, placeOfCode, rowOfChip;
import plugins.game.maplayout : CardLine, LineKind, MOST_INDENTS, Picture, STRIP_LABEL, Shape, Sizes, chipWidth, isMeeting, isOnWay, labelLeft, overlapOf, pictureOf, shiftToShow, sizesFor, stripHeight;
import plugins.game.ui : UiAction;
import plugins.game.widgets : actOn, tooltip;

enum uint FIRST_ACROSS_LANE = 2;
enum uint FIRST_DOWN_LANE = 1;
enum uint ABOUT_COLUMNS = 33;
enum uint MOST_HINT_LINES = 2;
enum float ABOUT_SHARE = 0.42f;
enum float LINK_SHADE = 0.22f;
enum float GLOW_SHADE = 0.35f;
enum float DIMMED_SHADE = 0.35f;
enum float CARD_RIM_SHADE = 0.5f;
enum float TITLE_SHADE = 0.25f;
enum float HERE_SHADE = 0.9f;
enum uint OPAQUE = 0xFF000000;
enum uint MOST_PATH_POINTS = 6;
enum string NOTHING_YET = "No places yet. Areas you enter are added here, with the paths between them.";
enum string OFFERING_HINT = "Choose a mark and press \x01Enter\x02 to go there. Press \x01Esc\x02 to keep the votive.";

enum Side : ubyte {
    left,
    right,
}

enum Look : ubyte {
    faint,
    touching,
    way,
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

bool isWayLink(const(AreaId)[] way, AreaId one, AreaId other) {
    size_t index = 1;
    while (index < way.length && !((way[index - 1] == one && way[index] == other) || (way[index - 1] == other && way[index] == one))) {
        index += 1;
    }
    return index < way.length;
}

struct PlacesPanes {
    Box map;
    Box about;
}

PlacesPanes panesOf(ref const Hud hud, Box body) {
    float about = lowerOf(hud.columns(ABOUT_COLUMNS), floorf(body.w * ABOUT_SHARE));
    return PlacesPanes(Box(body.x, body.y, body.w - about - 2 * hud.inset(), body.h), Box(body.x + body.w - about, body.y, about, body.h));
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

void clippedLabel(ref Hud hud, Box clip, float x, float top, const(char)[] text, uint color) {
    float advance = hud.atlas.advance;
    if (top >= clip.y && top + hud.atlas.lineHeight <= clip.y + clip.h) {
        size_t first = cast(size_t) clamped(ceilf((clip.x - x) / advance), 0.0f, cast(float) text.length);
        size_t end = cast(size_t) clamped(floorf((clip.x + clip.w - x) / advance), cast(float) first, cast(float) text.length);
        if (first == 0) {
            hud.opening(x, top, text[0 .. end], color);
        } else {
            hud.text(x + first * advance, top, text[first .. end], color);
        }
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
    CardLine line = picture.lines.ptr[index];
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
    clippedLabel(hud, clip, labelLeft(hud, band.x, row.depth), band.y, game.tables.areaKinds.slice().areaTitle(row.area), color);
    if (graph.chosen == Maybe!Place.of(place)) {
        clippedOutline(hud, clip, band, 2 * hud.scale, GOLD);
    } else if (isOnWay(graph.way.slice(), row.area)) {
        clippedOutline(hud, clip, band, hud.scale, ROUTE_COLOR);
    }
    spot(hud, clip, cover, hit, actOn(&choosePlace, placeCode(place)));
}

void drawMoreLine(ref Hud hud, ref const MapGraph graph, ref const Picture picture, uint index, Maybe!Box cover) {
    CardLine line = picture.lines.ptr[index];
    Box clip = picture.area;
    Box band = Box(picture.cards.ptr[line.card].box.x, line.top, picture.sizes.cardW, picture.sizes.rowH - hud.scale);
    if (isHereLine(graph, picture, index)) {
        clippedRect(hud, clip, band, faded(CYAN, HERE_SHADE));
    } else if (hud.isUnderCursor(band) && !(cover.exists && cover.value.holds(hud.cursor))) {
        clippedRect(hud, clip, band, HOVERED);
    }
    char[LINE_CAPACITY] buffer;
    const(char)[] label = printed(buffer[], "%u more rooms", line.hidden);
    if (line.hidden == 1) {
        label = "1 more room";
    }
    clippedLabel(hud, clip, labelLeft(hud, band.x, 1), band.y, label, DIM);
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
        clippedLabel(hud, clip, x, top, label[0 .. lowerOf(fits, label.length)], BLACK);
    } else {
        clippedLabel(hud, clip, box.x + floorf((box.w - hud.textWidth(label)) / 2), top, label, BLACK);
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
                CardLine here = picture.lines.ptr[line];
                clippedLabel(hud, clip, labelLeft(hud, shape.box.x, graph.rows.ptr[here.row].depth), here.top, HERE_TAB, CYAN);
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
        clippedLabel(hud, clip, tab.x + hud.padding(), tab.y, HERE_TAB, BLACK);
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
        clippedLabel(hud, picture.strip, picture.strip.x, picture.strip.y, STRIP_LABEL, DIM);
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
    hud.rect(panes.about.x - hud.inset(), panes.about.y, hud.scale, panes.about.h, HOVERED);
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

