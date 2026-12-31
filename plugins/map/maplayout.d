module plugins.map.maplayout;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf, lowerOf;
import client.drawing : ScreenPoint;
import plugins.map.areas : AreaId, areaTitle;
import plugins.map.mapgraph : Card, GridCell, MapGraph, Row, markName;
import plugins.map.marks : MOST_MARKS;
import plugins.screens.hud : Box, Hud;
import plugins.session.game : Game;

enum uint MOST_CARD_COLUMNS = 40;
enum uint MOST_NAME_COLUMNS = 16;
enum uint INDENT_COLUMNS = 2;
enum uint MOST_INDENTS = 2;
enum uint CHIP_COLUMNS = 3;
enum uint CHIPS_RESERVED = 1;
enum uint GAP_COLUMNS = 4;
enum float GAP_ROWS = 1.5f;
enum float LANE_STEP = 3;
enum string STRIP_LABEL = "Marks outside any named place:";

static assert(MOST_MARKS < 100, "a mark's chip holds two digits");

enum LineKind : ubyte {
    place,
    marks,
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
    float gapX;
    float gapY;
    float lane;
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
}

struct Band {
    float top = 0;
    float height = 0;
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

struct Picture {
    Sizes sizes;
    Extent extent;
    Box area;
    Box strip;
    Box span;
    ScreenPoint origin;
    Array!Band bands;
    Array!Shape cards;
    Array!CardLine lines;
    Array!uint standIn;
    Array!(Maybe!Box) chips;

    float bottomOf(int line) const {
        const(Band)* band = &bands.ptr[line - extent.first.line];
        return origin.y + band.top + band.height;
    }

    bool isFitting() const {
        return span.w <= area.w && span.h <= area.h;
    }

    void release() {
        bands.release();
        cards.release();
        lines.release();
        standIn.release();
        chips.release();
    }
}

float chipWidth(ref const Hud hud) {
    return hud.columns(CHIP_COLUMNS) + hud.padding();
}

float chipStep(ref const Hud hud) {
    return chipWidth(hud) + hud.padding();
}

float cardWidth(ref const Hud hud, ref const Game game, ref const MapGraph graph) {
    float titles = 0;
    float named = 0;
    foreach (ref row; graph.rows.slice()) {
        float title = labelLeft(hud, 0, row.depth) + hud.textWidth(game.tables.areaKinds.slice().areaTitle(row.area)) + hud.padding();
        float chips = 0;
        foreach (k; 0 .. row.chipCount) {
            chips += lowerOf(hud.textWidth(markName(game, graph.chips.ptr[row.firstChip + k])), hud.columns(MOST_NAME_COLUMNS)) + chipStep(hud);
        }
        titles = higherOf(titles, title + CHIPS_RESERVED * chipStep(hud));
        named = higherOf(named, title + chips);
    }
    return clamped(named, titles, higherOf(titles, hud.columns(MOST_CARD_COLUMNS)));
}

Sizes sizesFor(ref const Hud hud, ref const Game game, ref const MapGraph graph) {
    float rowH = hud.rowHeight();
    return Sizes(cardWidth(hud, game, graph), rowH, hud.columns(GAP_COLUMNS), GAP_ROWS * rowH, LANE_STEP * hud.scale);
}

Extent extentOf(ref const MapGraph graph) {
    Extent extent;
    foreach (ref card; graph.cards.slice()) {
        extent.first = GridCell(lowerOf(extent.first.column, card.cell.column), lowerOf(extent.first.line, card.cell.line));
        extent.last = GridCell(higherOf(extent.last.column, card.cell.column), higherOf(extent.last.line, card.cell.line));
    }
    return extent;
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

float labelLeft(ref const Hud hud, float x, ubyte depth) {
    return x + hud.padding() + hud.columns(INDENT_COLUMNS * lowerOf(cast(uint) depth, MOST_INDENTS));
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

void addPlaceLine(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref Picture picture, uint card, uint row, float x, uint first) {
    float pad = hud.padding();
    float rowH = picture.sizes.rowH;
    float step = chipStep(hud);
    float top = (picture.lines.length - first) * rowH;
    float right = x + picture.sizes.cardW - pad;
    const(Row)* shown = &graph.rows.ptr[row];
    float start = labelLeft(hud, x, shown.depth) + hud.textWidth(game.tables.areaKinds.slice().areaTitle(shown.area)) + pad;
    uint fit = cast(uint) higherOf(floorf((right - start + pad) / step), 0.0f);
    picture.standIn.ptr[row] = cast(uint) picture.lines.length;
    if (shown.chipCount <= fit) {
        float left = placeNamedChips(hud, game, graph, picture, *shown, right, right - start + pad, top);
        picture.lines.append(CardLine(LineKind.place, card, row, top, left - pad));
    } else {
        float left = right - fit * step + pad;
        picture.lines.append(CardLine(LineKind.place, card, row, top, left - pad));
        placeChips(hud, picture, shown.firstChip, fit, left, top);
        float wrapped = labelLeft(hud, x, shown.depth);
        uint across = higherOf(cast(uint) floorf((right - wrapped + pad) / step), 1u);
        uint placed = fit;
        while (placed < shown.chipCount) {
            float under = (picture.lines.length - first) * rowH;
            uint now = lowerOf(across, shown.chipCount - placed);
            picture.lines.append(CardLine(LineKind.marks, card, row, under, wrapped));
            placeChips(hud, picture, shown.firstChip + placed, now, wrapped, under);
            placed += now;
        }
    }
}

void layCard(ref const Hud hud, ref const Game game, ref const MapGraph graph, ref Picture picture, uint index) {
    const(Card)* card = &graph.cards.ptr[index];
    float x = card.cell.column * (picture.sizes.cardW + picture.sizes.gapX);
    uint first = cast(uint) picture.lines.length;
    foreach (k; 0 .. card.count) {
        addPlaceLine(hud, game, graph, picture, index, card.first + k, x, first);
    }
    uint count = cast(uint) picture.lines.length - first;
    picture.cards.append(Shape(Box(x, 0, picture.sizes.cardW, count * picture.sizes.rowH), first, count));
}

void bandCards(ref const MapGraph graph, ref Picture picture) {
    picture.bands.resize(picture.extent.lines());
    foreach (index, ref shape; picture.cards.slice()) {
        Band* band = &picture.bands.ptr[graph.cards.ptr[index].cell.line - picture.extent.first.line];
        band.height = higherOf(band.height, shape.box.h);
    }
    float top = 0;
    foreach (ref band; picture.bands.slice()) {
        band.top = top;
        top += band.height + picture.sizes.gapY;
    }
    float step = picture.sizes.cardW + picture.sizes.gapX;
    picture.span = Box(picture.extent.first.column * step, 0, picture.extent.columns() * step - picture.sizes.gapX, top - picture.sizes.gapY);
}

void moveCards(ref const MapGraph graph, ref Picture picture) {
    foreach (index, ref shape; picture.cards.slice()) {
        const(Card)* card = &graph.cards.ptr[index];
        float down = picture.origin.y + picture.bands.ptr[card.cell.line - picture.extent.first.line].top;
        shape.box.x += picture.origin.x;
        shape.box.y += down;
        foreach (ref line; picture.lines.slice()[shape.first .. shape.first + shape.count]) {
            line.top += down;
            line.end += picture.origin.x;
        }
        const(Row)* last = &graph.rows.ptr[card.first + card.count - 1];
        foreach (chip; graph.rows.ptr[card.first].firstChip .. last.firstChip + last.chipCount) {
            picture.chips.ptr[chip].value().x += picture.origin.x;
            picture.chips.ptr[chip].value().y += down;
        }
    }
}

uint stripChipsAcross(ref const Hud hud, float width, uint line) {
    float room = width;
    if (line == 0) {
        room -= hud.textWidth(STRIP_LABEL) + hud.padding();
    }
    return cast(uint) higherOf(floorf((room + hud.padding()) / chipStep(hud)), 1.0f);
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

Picture pictureOf(ref const Hud hud, ref const Game game, ref const MapGraph graph, Box area, ScreenPoint by) {
    Picture picture;
    picture.sizes = sizesFor(hud, game, graph);
    picture.extent = extentOf(graph);
    picture.area = area;
    picture.standIn.resize(graph.rows.length);
    picture.chips.resize(graph.chips.length);
    foreach (index; 0 .. cast(uint) graph.cards.length) {
        layCard(hud, game, graph, picture, index);
    }
    bandCards(graph, picture);
    picture.origin = ScreenPoint(floorf(area.x + (area.w - picture.span.w) / 2 - picture.span.x + by.x), floorf(area.y + (area.h - picture.span.h) / 2 + by.y));
    moveCards(graph, picture);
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
