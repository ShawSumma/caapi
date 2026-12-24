module plugins.game.maplayout;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import client.drawing : ScreenPoint;
import plugins.game.areas : AreaId, areaTitle;
import plugins.game.game : Game;
import plugins.game.hud : Box, Hud;
import plugins.game.mapgraph : Card, GridCell, MapGraph, Row, isOpened, markName;
import plugins.game.marks : MOST_MARKS;

enum uint MOST_SHOWN_ROOMS = 2;
enum uint MOST_CARD_COLUMNS = 40;
enum uint INDENT_COLUMNS = 2;
enum uint MOST_INDENTS = 2;
enum uint CHIP_COLUMNS = 3;
enum uint CHIPS_RESERVED = 1;
enum uint GAP_COLUMNS = 4;
enum float GAP_ROWS = 0.75f;
enum float LANE_STEP = 3;
enum uint WAY_COVER = 4;
enum string STRIP_LABEL = "Marks outside any named place:";

static assert(MOST_MARKS < 100, "a mark's chip holds two digits or a plus and two digits");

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

bool isOnWay(const(AreaId)[] way, AreaId area) {
    size_t index = 0;
    while (index < way.length && way[index] != area) {
        index += 1;
    }
    return index < way.length;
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

struct CardLine {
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
    Array!CardLine lines;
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

float cardWidth(ref const Hud hud, ref const MapGraph graph) {
    size_t longest = 0;
    foreach (ref row; graph.rows.slice()) {
        longest = higherOf(longest, hud.tables.areaKinds.slice().areaTitle(row.area).length);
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

struct Extent {
    GridCell first;
    GridCell last;

    int columns() const {
        return last.column - first.column + 1;
    }

    int lines() const {
        return last.line - first.line + 1;
    }
}

Extent extentOf(ref const MapGraph graph) {
    Extent extent;
    foreach (ref card; graph.cards.slice()) {
        extent.first = GridCell(lowerOf(extent.first.column, card.cell.column), lowerOf(extent.first.line, card.cell.line));
        extent.last = GridCell(higherOf(extent.last.column, card.cell.column), higherOf(extent.last.line, card.cell.line));
    }
    return extent;
}

Box spanOf(Sizes sizes, Extent extent) {
    float w = extent.columns() * (sizes.cardW + sizes.gapX) - sizes.gapX;
    float h = extent.lines() * (sizes.cellH + sizes.gapY) - sizes.gapY;
    return Box(extent.first.column * (sizes.cardW + sizes.gapX), extent.first.line * (sizes.cellH + sizes.gapY), w, h);
}

Sizes sizesFor(ref const Hud hud, ref const MapGraph graph, Box area) {
    Sizes least = sizesOf(hud, Showing.full, MOST_SHOWN_ROOMS, cardWidth(hud, graph));
    if (!isFitting(graph, least, area)) {
        return sizesOf(hud, Showing.titles, 0, least.cardW);
    } else {
        Extent extent = extentOf(graph);
        float wide = floorf((area.w + least.gapX) / extent.columns() - least.gapX);
        float tall = (area.h + least.gapY) / extent.lines() - least.gapY;
        uint lines = cast(uint) higherOf(floorf(tall / least.rowH), 0.0f);
        uint rooms = MOST_SHOWN_ROOMS;
        if (lines > MOST_SHOWN_ROOMS + 2) {
            rooms = higherOf(lowerOf(lines - 2, mostRoomsOf(graph)), MOST_SHOWN_ROOMS);
        }
        float cardW = clamped(wide, least.cardW, higherOf(least.cardW, hud.columns(MOST_CARD_COLUMNS)));
        return sizesOf(hud, Showing.full, rooms, cardW);
    }
}

ScreenPoint originOf(ref const MapGraph graph, Sizes sizes, Box area, ScreenPoint by) {
    Box span = spanOf(sizes, extentOf(graph));
    return ScreenPoint(floorf(area.x + (area.w - span.w) / 2 - span.x + by.x), floorf(area.y + (area.h - span.h) / 2 - span.y + by.y));
}

Box cellBoxAt(ScreenPoint origin, Sizes sizes, GridCell cell) {
    return Box(origin.x + cell.column * (sizes.cardW + sizes.gapX), origin.y + cell.line * (sizes.cellH + sizes.gapY), sizes.cardW, sizes.cellH);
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
    Box span = spanOf(sizes, extentOf(graph));
    return span.w <= area.w && span.h <= area.h;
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
    float start = labelLeft(hud, cell.x, shown.depth) + hud.textWidth(game.tables.areaKinds.slice().areaTitle(shown.area)) + pad;
    uint fit = cast(uint) floorf((right - start + pad) / step);
    uint line = cast(uint) picture.lines.length;
    picture.standIn.ptr[row] = line;
    if (shown.chipCount <= fit) {
        float left = placeNamedChips(hud, game, graph, picture, *shown, right, right - start + pad, top);
        picture.lines.append(CardLine(LineKind.place, card, row, top, left - pad, 0));
    } else if (isOpened(graph, card)) {
        float left = right - fit * step + pad;
        picture.lines.append(CardLine(LineKind.place, card, row, top, left - pad, 0));
        placeChips(hud, picture, shown.firstChip, fit, left, top);
        float wrapped = labelLeft(hud, cell.x, shown.depth);
        uint across = cast(uint) floorf((right - wrapped + pad) / step);
        uint placed = fit;
        while (placed < shown.chipCount) {
            float under = cell.y + (picture.lines.length - first) * rowH;
            uint now = lowerOf(across, shown.chipCount - placed);
            picture.lines.append(CardLine(LineKind.marks, card, row, under, wrapped, 0));
            placeChips(hud, picture, shown.firstChip + placed, now, wrapped, under);
            placed += now;
        }
    } else {
        float left = right - fit * step + pad;
        picture.lines.append(CardLine(LineKind.place, card, row, top, left - pad, 0));
        placeChips(hud, picture, shown.firstChip, fit - 1, left, top);
        picture.overflows.append(Overflow(Box(left + (fit - 1) * step, top, chipWidth(hud), rowH - hud.scale), shown.firstChip + fit - 1, shown.chipCount - fit + 1));
    }
    if (isOpened(graph, card) && graph.here == MaybeIndex!uint.of(row)) {
        picture.lines.append(CardLine(LineKind.here, card, row, cell.y + (picture.lines.length - first) * rowH, cell.x + picture.sizes.cardW, 0));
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
            picture.lines.append(CardLine(LineKind.more, index, card.first, cell.y + (more - first) * picture.sizes.rowH, cell.x + picture.sizes.cardW, hidden));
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
    picture.origin = originOf(graph, sizes, area, by);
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
