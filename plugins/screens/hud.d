module plugins.screens.hud;

import core.stdc.math : cosf, floorf, roundf, sinf, sqrtf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Ratio;
import client.drawing : Crosshair, HudVertex, MOST_VERTICES, Marker, ScreenPoint;
import client.text : AtlasGlyph, FIRST_CHARACTER, GlyphAtlas, LAST_CHARACTER, WHITE_TEXEL, emPixelsFor, texelOf;
import common.finish : Finish;
import common.material : ByteColor, tinted;
import common.worldgen.lineage : Heft, Lineage, TENTHS;
import plugins.cheats.cheats : isOverWorld;
import plugins.clones.clones : Clone;
import plugins.controls.bindings : Action;
import plugins.controls.config : ClientConfig, Showing;
import plugins.controls.input : CAP_CLOSES, CAP_OPENS, Controls, keyCap;
import plugins.crafting.crafting : Product, Recipe, Station, finishOf;
import plugins.crafting.crafts : CraftKind, Crafting;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Stack;
import plugins.crafting.items : Item, ItemKind, colorOf;
import plugins.crafting.slots : moveOneAt, turnBundleAt;
import plugins.finishes.finishing : finishedName;
import plugins.journal.guide : GuideShown, buildQuestPanel;
import plugins.map.disk : DiskPoint, DiskReach, buildPoincareDisk;
import plugins.map.marks : START_TITLE, isStartMark;
import plugins.map.walked : route;
import plugins.screens.icons : DRAWINGS, Drawing, ICON_SIDE, iconOf;
import plugins.screens.names : NAME_CAPACITY, itemName, rewardTitle;
import plugins.screens.overlays : buildCarried, buildCold, buildCrafting, buildEffects, buildHotbar, buildMiningRing, buildMode, buildNotes, buildRecording, buildTarget, buildToast, buildUnseen;
import plugins.screens.screens : ScreenBuild, buildScreen;
import plugins.screens.ui : Click, Screen, UiAction;
import plugins.session.game : Game, MOST_NOTES;
import plugins.session.tables : GameTables;

enum float SENSE_BLOCKS = 12;
enum float PART_SHARE = 0.4f;
enum uint QUAD_VERTICES = 6;
enum uint CIRCLE_SEGMENTS = 48;
enum uint BASE_HEIGHT = 360;
enum float LEAST_TALL_SHARE = 0.75f;
enum float MARGIN = 8;
enum float TEXT_PADDING = 3;
enum float COLUMN_SHARE = 0.5f;
enum float BAR_SHARE = 0.2f;
enum float HOTBAR_SHARE = 0.07f;
enum float SWATCH_INSET_SHARE = 0.15f;
enum char ICON_INK = '#';
enum float ICON_SHARE = 0.85f;
enum float ICON_EDGE_SHADE = 0.3f;
enum float ICON_INK_LIGHT = 0.35f;
enum size_t COUNT_LABEL_CAPACITY = 12;
enum float BAR_BACK_SHARE = 0.25f;
enum float BAR_INSET_SHARE = 0.2f;
enum size_t LINE_CAPACITY = 128;
enum size_t FINISHED_CAPACITY = 3 * NAME_CAPACITY;
enum uint MOST_NOTE_LINES = 3;
enum float NEEDLE_THICKNESS = 1.5f;
enum uint STRIP_CELLS = 16;
enum uint NIBBLES_PER_SEED_SHOWN = 4;
enum uint LETTER_COLOR_MULTIPLIER = 0x9E3779B1;
enum uint MARK_COLOR_FLOOR = 60;
enum uint MARK_COLOR_MASK = 0x7F;
enum float BUNDLE_BAND_SHARE = 0.5f;
enum uint WHITE = rgba(255, 255, 255, 255);
enum uint BLACK = rgba(0, 0, 0, 255);
enum uint PANEL = rgba(12, 16, 26, 190);
enum uint SOLID = rgba(18, 22, 32, 245);
enum uint TITLE_BAND = rgba(34, 40, 56, 245);
enum uint RAISED = rgba(48, 56, 74, 235);
enum uint HOVERED = rgba(78, 90, 118, 245);
enum uint RIM = rgba(225, 225, 215, 210);
enum uint GOLD = rgba(255, 205, 90, 255);
enum uint CYAN = rgba(120, 225, 255, 255);
enum uint RED = rgba(240, 110, 90, 255);
enum uint TRASH = rgba(150, 36, 30, 245);
enum uint DIM = rgba(170, 175, 185, 255);
enum uint ROUTE_COLOR = rgba(150, 240, 140, 255);
enum float CAP_INSET_SHARE = 0.4f;
enum float CAP_LINE_SHARE = 0.55f;
enum float STRAY_SLACK = 1.5f;

struct Display {
    Ratio function(ref const Game game) busy;
    bool function(ref Hud hud, ref const Game game, ref const Controls controls, const(char)[] name) target;
    const(char)[] function(ref const Game game, ref const Stack stack, char[] buffer) strain;
    bool function(ref Hud hud, ref const Game game, Box content, Station station) station;
    void function(ref Hud hud, ref const Game game, ref Panel panel, uint slot) surroundings;
    const(char)[] function(ulong[2] compound, char[] buffer) compoundName;
    const(char)[] function(ref const Game game, ulong[2] compound, char[] buffer) compoundTold;
}

uint rgba(uint r, uint g, uint b, uint a) {
    return r | (g << 8) | (b << 16) | (a << 24);
}

uint faded(uint color, float share) {
    return (color & 0x00FFFFFF) | (cast(uint)((color >> 24) * share) << 24);
}

uint shaded(uint color, float share) {
    uint red = cast(uint)((color & 0xFF) * share);
    uint green = cast(uint)(((color >> 8) & 0xFF) * share);
    uint blue = cast(uint)(((color >> 16) & 0xFF) * share);
    return rgba(red, green, blue, color >> 24);
}

uint lightened(uint color, float share) {
    uint red = cast(uint)((color & 0xFF) * (1 - share) + 255 * share);
    uint green = cast(uint)(((color >> 8) & 0xFF) * (1 - share) + 255 * share);
    uint blue = cast(uint)(((color >> 16) & 0xFF) * (1 - share) + 255 * share);
    return rgba(red, green, blue, color >> 24);
}

uint swatchOf(ref const GameTables tables, Item item) {
    ByteColor color = tables.crafting.items.colorOf(item);
    return rgba(color.red, color.green, color.blue, 255);
}

uint markColor(uint mixed) {
    return rgba(MARK_COLOR_FLOOR + (mixed & MARK_COLOR_MASK), MARK_COLOR_FLOOR + ((mixed >> 8) & MARK_COLOR_MASK), MARK_COLOR_FLOOR + ((mixed >> 16) & MARK_COLOR_MASK), 255);
}

uint letterColor(ushort letter) {
    return markColor(cast(uint)(letter * LETTER_COLOR_MULTIPLIER));
}

uint compoundColor(ulong[2] compound) {
    return markColor(cast(uint) SplitMix(compound[0] ^ SplitMix(compound[1]).next()).next());
}

uint strainColor(Lineage genes) {
    ulong mixed = 0;
    foreach (seed; genes.seeds) {
        mixed = SplitMix(mixed ^ seed).next();
    }
    return markColor(cast(uint) mixed);
}

void geneStrip(ref Hud hud, float x, float y, float cell, Lineage genes) {
    foreach (nibble; 0 .. STRIP_CELLS) {
        ulong value = genes.seeds[nibble / NIBBLES_PER_SEED_SHOWN] >> (4 * (nibble % NIBBLES_PER_SEED_SHOWN));
        hud.rect(x + nibble * cell, y, cell - hud.scale, hud.atlas.lineHeight, letterColor(cast(ushort)(value & 0xF)));
    }
}

const(char)[] stackName(ref const Game game, Stack stack, char[] buffer) {
    char[NAME_CAPACITY] strainStorage;
    char[FINISHED_CAPACITY] finished;
    const(char)[] name = finishedName(game.loaded.materials, itemName(game, stack.item), stack.finish, finished[]);
    const(char)[] strain;
    foreach (ref display; game.linkage.displays) {
        if (stack.strainCount > 0 && strain.length == 0) {
            strain = display.strain(game, stack, strainStorage[]);
        }
    }
    const(char)[] compound;
    foreach (ref display; game.linkage.displays) {
        if (stack.isFilled && compound.length == 0) {
            compound = display.compoundName(stack.compound, strainStorage[]);
        }
    }
    if (compound.length > 0) {
        return printed(buffer, "%.*s of %.*s", cast(int) name.length, name.ptr, cast(int) compound.length, compound.ptr);
    } else if (stack.tape.exists && game.tapes.ptr[stack.tape.value].weight.exists) {
        return printed(buffer, "Recorded %.*s, made at %.1f g", cast(int) name.length, name.ptr, cast(double) game.tapes.ptr[stack.tape.value].weight.value.value);
    } else if (stack.tape.exists && game.tapes.ptr[stack.tape.value].copies > 0) {
        return printed(buffer, "Recorded %.*s, copy %u", cast(int) name.length, name.ptr, game.tapes.ptr[stack.tape.value].copies);
    } else if (stack.tape.exists) {
        return printed(buffer, "Recorded %.*s", cast(int) name.length, name.ptr);
    } else if (stack.strainCount > 0 && stack.bred != Heft.of(1)) {
        return printed(buffer, "%.*s, bred for %.1f g gravity", cast(int) name.length, name.ptr, cast(double)(stack.bred.tenths / TENTHS));
    } else if (stack.isBundle) {
        return printed(buffer, "%.*s, %u kinds", cast(int) name.length, name.ptr, stack.strainCount);
    } else if (strain.length > 0) {
        return printed(buffer, "%.*s, %.*s", cast(int) name.length, name.ptr, cast(int) strain.length, strain.ptr);
    } else {
        return printed(buffer, "%.*s", cast(int) name.length, name.ptr);
    }
}

const(char)[] craftLabel(ref const Game game, ref const Crafting crafting, char[] buffer) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            const(Recipe)* recipe = &game.crafting.recipes.ptr[crafting.index];
            char[FINISHED_CAPACITY] finished;
            const(char)[] name = finishedName(game.loaded.materials, rewardTitle(game, recipe.made), game.crafting.finishOf(*recipe), finished[]);
            final switch (recipe.made.product) {
                case Product.item:
                    return printed(buffer, "%u %.*s", recipe.yield, cast(int) name.length, name.ptr);
                case Product.upgrade:
                    return printed(buffer, "%.*s", cast(int) name.length, name.ptr);
            }
        case CraftKind.work:
            return crafting.work.label(game, crafting, buffer);
    }
}

void craftIcon(ref Hud hud, ref const Game game, Box box, ref const Crafting crafting, float strength) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    if (crafting.kind == CraftKind.recipe && recipes[crafting.index].made.product == Product.item) {
        hud.coloredIcon(box, recipes[crafting.index].made.item, hud.finishedSwatch(recipes[crafting.index].made.item, game.crafting.finishOf(recipes[crafting.index])), strength);
    } else {
        hud.rect(box.x, box.y, box.w, box.h, faded(CYAN, strength));
    }
}

const(char)[] markTitle(ref const Game game, uint index, char[] buffer) {
    if (game.marks.ptr[index].name.length > 0) {
        return printed(buffer, "%.*s", cast(int) game.marks.ptr[index].name.length, game.marks.ptr[index].name.text.ptr);
    } else if (isStartMark(index)) {
        return START_TITLE;
    } else {
        return printed(buffer, "Mark %u", index);
    }
}

const(char)[] cloneTitle(ref const Clone clone, char[] buffer) {
    if (clone.name.length > 0) {
        return printed(buffer, "%.*s", cast(int) clone.name.length, clone.name.text.ptr);
    } else {
        return printed(buffer, "Clone %u", clone.id);
    }
}

enum Anchor : ubyte {
    topLeft,
    topRight,
    bottomLeft,
    bottomRight,
}

enum uint ANCHOR_COUNT = Anchor.max + 1;

bool isTop(Anchor anchor) {
    return anchor == Anchor.topLeft || anchor == Anchor.topRight;
}

bool isLeft(Anchor anchor) {
    return anchor == Anchor.topLeft || anchor == Anchor.bottomLeft;
}

Anchor facing(Anchor anchor) {
    final switch (anchor) {
        case Anchor.topLeft:
            return Anchor.bottomLeft;
        case Anchor.topRight:
            return Anchor.bottomRight;
        case Anchor.bottomLeft:
            return Anchor.topLeft;
        case Anchor.bottomRight:
            return Anchor.topRight;
    }
}

struct Panel {
    float x;
    float y;
    float row;
    float width;
    uint left;
    uint skip;
    uint cut;

    bool takes(uint rows) {
        if (skip > 0) {
            skip -= lowerOf(skip, rows);
            return false;
        } else if (cut == 0 && left >= rows) {
            return true;
        } else {
            cut += rows;
            return false;
        }
    }

    void advance() {
        y += row;
        left -= 1;
    }
}

struct Box {
    float x;
    float y;
    float w;
    float h;

    bool holds(ScreenPoint point) const {
        return point.x >= x && point.x < x + w && point.y >= y && point.y < y + h;
    }
}

struct Hotspot {
    Box box;
    UiAction action;
}

enum Column : ubyte {
    first,
    second,
}

enum Lettering : ubyte {
    sentence,
    exact,
}

enum Pointing : ubyte {
    unknown,
    known,
}

enum uint COLUMN_COUNT = Column.max + 1;
enum uint WHEEL_ROWS = 3;
enum float SCROLL_BAR_SCALES = 4;
enum float ZOOM_STEP = 1.2f;
enum float LEAST_MAP_ZOOM = 0.3f;
enum float MOST_MAP_ZOOM = 2;

struct Scrolled {
    Box box = Box(0, 0, 0, 0);
    uint above;
    uint below;
    uint shown;

    uint total() const {
        return above + shown + below;
    }

    void drawTo(float y) {
        uint all = total();
        if (all > shown && box.h > 0) {
            float middle = (y - box.y) / box.h * all - shown / 2.0f;
            above = cast(uint) clamped(roundf(middle), 0.0f, cast(float)(all - shown));
            below = all - shown - above;
        }
    }
}

struct Panning {
    Box box = Box(0, 0, 0, 0);
    ScreenPoint by = ScreenPoint(0, 0);
    Maybe!ScreenPoint grabbed;
    Maybe!float zoom;

    void zoomAbout(ScreenPoint at, Cycle direction) {
        float from = zoom.value;
        float to = from;
        final switch (direction) {
            case Cycle.back:
                to = lowerOf(from * ZOOM_STEP, MOST_MAP_ZOOM);
                break;
            case Cycle.ahead:
                to = higherOf(from / ZOOM_STEP, LEAST_MAP_ZOOM);
                break;
        }
        float acrossFromMiddle = at.x - box.x - box.w / 2;
        float downFromMiddle = at.y - box.y - box.h / 2;
        by = ScreenPoint(acrossFromMiddle - (acrossFromMiddle - by.x) * to / from, downFromMiddle - (downFromMiddle - by.y) * to / from);
        zoom = Maybe!float.of(to);
    }
}

struct Measures {
    float scale = 1;
    float glyphs = 1;
    uint advance;
    uint ascent;
    uint lineHeight;
}

struct Dragging {
    UiAction last;
    Click click;
}

struct Overruns {
    uint cuts;
    uint strays;
    uint semicolons;
    char[LINE_CAPACITY] first = 0;
    char[LINE_CAPACITY] punctuated = 0;

    void cut(const(char)[] line) {
        if (cuts == 0) {
            copyLine(first, line);
        }
        cuts += 1;
    }

    void punctuate(const(char)[] line) {
        if (semicolons == 0) {
            copyLine(punctuated, line);
        }
        semicolons += 1;
    }
}

void copyLine(ref char[LINE_CAPACITY] into, const(char)[] line) {
    size_t length = lowerOf(line.length, into.length - 1);
    memcpy(into.ptr, line.ptr, length);
    into[length] = 0;
}

size_t capLength(const(char)[] line) {
    size_t length = 1;
    while (length < line.length && line[length - 1] != CAP_CLOSES) {
        length += 1;
    }
    return length;
}

char raised(char letter) {
    if (letter >= 'a' && letter <= 'z') {
        return cast(char)(letter - 'a' + 'A');
    } else {
        return letter;
    }
}

bool hasSemicolon(const(char)[] line) {
    size_t index = 0;
    while (index < line.length && line[index] != ';') {
        index += 1;
    }
    return index < line.length;
}

struct Hud {
    Array!HudVertex vertices;
    Array!Marker markers;
    Array!DiskPoint disk;
    Array!Hotspot hotspots;
    Array!Box windows;
    DiskReach growth;
    GlyphAtlas atlas;
    float[ANCHOR_COUNT] used = 0;
    Scrolled[COLUMN_COUNT] scrolled;
    Panning panning;
    Maybe!Dragging dragging;
    Maybe!Column drawn;
    ScreenPoint cursor = ScreenPoint(0, 0);
    float width = 0;
    float height = 0;
    float scale = 1;
    float glyphs = 1;
    Screen shownScreen;
    ScreenBuild shownAdded;
    const(GameTables)* tables;
    GuideShown shownGuide;
    Maybe!uint shownPlace;
    Pointing pointing;
    Crosshair aimed;
    Overruns overruns;
    ClientConfig config;

    Measures zoomTo(float zoom) {
        Measures kept = Measures(scale, glyphs, atlas.advance, atlas.ascent, atlas.lineHeight);
        scale *= zoom;
        glyphs = zoom;
        atlas.advance = higherOf(cast(uint) roundf(atlas.advance * zoom), 1u);
        atlas.ascent = cast(uint) roundf(atlas.ascent * zoom);
        atlas.lineHeight = higherOf(cast(uint) roundf(atlas.lineHeight * zoom), 1u);
        return kept;
    }

    void restore(Measures kept) {
        scale = kept.scale;
        glyphs = kept.glyphs;
        atlas.advance = kept.advance;
        atlas.ascent = kept.ascent;
        atlas.lineHeight = kept.lineHeight;
    }

    void rect(float x, float y, float w, float h, uint color) {
        quad(ScreenPoint(x, y), ScreenPoint(x + w, y), ScreenPoint(x + w, y + h), ScreenPoint(x, y + h), color);
    }

    void outline(Box box, float thickness, uint color) {
        rect(box.x, box.y, box.w, thickness, color);
        rect(box.x, box.y + box.h - thickness, box.w, thickness, color);
        rect(box.x, box.y, thickness, box.h, color);
        rect(box.x + box.w - thickness, box.y, thickness, box.h, color);
    }

    void quad(ScreenPoint a, ScreenPoint b, ScreenPoint c, ScreenPoint d, uint color) {
        texturedQuad(a, b, c, d, color, [WHITE_TEXEL, WHITE_TEXEL, WHITE_TEXEL, WHITE_TEXEL]);
    }

    void texturedQuad(ScreenPoint a, ScreenPoint b, ScreenPoint c, ScreenPoint d, uint color, uint[4] texels) {
        if (vertices.length + QUAD_VERTICES <= MOST_VERTICES) {
            vertex(a, color, texels[0]);
            vertex(b, color, texels[1]);
            vertex(c, color, texels[2]);
            vertex(c, color, texels[2]);
            vertex(d, color, texels[3]);
            vertex(a, color, texels[0]);
        }
    }

    void vertex(ScreenPoint at, uint color, uint texel) {
        if (at.x < -STRAY_SLACK || at.y < -STRAY_SLACK || at.x > width + STRAY_SLACK || at.y > height + STRAY_SLACK) {
            overruns.strays += 1;
        }
        vertices.append(HudVertex(ScreenPoint(2 * at.x / width - 1, 2 * at.y / height - 1), color, texel));
    }

    void text(float x, float top, const(char)[] line, uint color) {
        float pen = floorf(x);
        float baseline = floorf(top) + atlas.ascent;
        if (hasSemicolon(line)) {
            overruns.punctuate(line);
        }
        foreach (index, character; line) {
            if (character == CAP_OPENS) {
                keyCapBehind(pen, top, capLength(line[index .. $]), color);
            } else if (character >= FIRST_CHARACTER && character <= LAST_CHARACTER) {
                AtlasGlyph glyph = atlas.glyphs[character - FIRST_CHARACTER];
                if (glyph.box.width > 0 && glyph.box.height > 0) {
                    float left = pen + glyph.box.left * glyphs;
                    float upper = baseline + glyph.box.top * glyphs;
                    float right = left + glyph.box.width * glyphs;
                    float lower = upper + glyph.box.height * glyphs;
                    uint atlasRight = glyph.atlasX + glyph.box.width;
                    uint atlasLower = glyph.atlasY + glyph.box.height;
                    texturedQuad(ScreenPoint(left, upper), ScreenPoint(right, upper), ScreenPoint(right, lower), ScreenPoint(left, lower), color, [texelOf(glyph.atlasX, glyph.atlasY), texelOf(atlasRight, glyph.atlasY), texelOf(atlasRight, atlasLower), texelOf(glyph.atlasX, atlasLower)]);
                }
            }
            pen += atlas.advance;
        }
    }

    void keyCapBehind(float pen, float top, size_t characters, uint color) {
        float inset = floorf(atlas.advance * CAP_INSET_SHARE);
        rect(pen + inset, floorf(top) + atlas.lineHeight - scale, characters * atlas.advance - 2 * inset, scale, faded(color, CAP_LINE_SHARE));
    }

    void opening(float x, float top, const(char)[] line, uint color) {
        if (line.length > 0 && raised(line[0]) != line[0]) {
            char[1] first = raised(line[0]);
            text(x, top, first[], color);
            text(floorf(x) + atlas.advance, top, line[1 .. $], color);
        } else {
            text(x, top, line, color);
        }
    }

    void clippedOpening(float x, float top, float room, const(char)[] line, uint color) {
        opening(x, top, fitting(line, room), color);
    }

    void putOpening(ref const Panel panel, float offset, const(char)[] line, uint color) {
        clippedOpening(panel.x + offset, panel.y, panel.width - offset, line, color);
    }

    void putWrapped(ref const Panel panel, float offset, const(char)[] shown, size_t start, size_t end, uint color) {
        if (start == 0) {
            putOpening(panel, offset, shown[start .. end], color);
        } else {
            put(panel, offset, shown[start .. end], color);
        }
    }

    const(char)[] fitting(const(char)[] line, float room) {
        size_t characters = cast(size_t) higherOf(floorf(room / atlas.advance), 0.0f);
        if (characters < line.length) {
            overruns.cut(line);
        }
        return line[0 .. lowerOf(line.length, characters)];
    }

    void clippedText(float x, float top, float room, const(char)[] line, uint color) {
        text(x, top, fitting(line, room), color);
    }

    void put(ref const Panel panel, float offset, const(char)[] line, uint color) {
        clippedText(panel.x + offset, panel.y, panel.width - offset, line, color);
    }

    const(char)[] capOf(Action action, char[] buffer) const {
        return keyCap(config.bindings.keys[action].slice(), buffer);
    }

    float textWidth(const(char)[] line) const {
        return cast(float) line.length * atlas.advance;
    }

    float columns(uint characters) const {
        return cast(float) characters * atlas.advance;
    }

    float margin() const {
        return MARGIN * scale;
    }

    float padding() const {
        return TEXT_PADDING * scale;
    }

    float inset() const {
        return 2 * padding();
    }

    float rowHeight() const {
        return atlas.lineHeight + padding();
    }

    float columnLimit() const {
        return width * COLUMN_SHARE - 1.5f * margin();
    }

    void line(ScreenPoint from, ScreenPoint to, float thickness, uint color) {
        float dx = to.x - from.x;
        float dy = to.y - from.y;
        float length = sqrtf(dx * dx + dy * dy);
        if (length > 0) {
            float nx = -dy / length * thickness * 0.5f;
            float ny = dx / length * thickness * 0.5f;
            quad(ScreenPoint(from.x + nx, from.y + ny), ScreenPoint(to.x + nx, to.y + ny), ScreenPoint(to.x - nx, to.y - ny), ScreenPoint(from.x - nx, from.y - ny), color);
        }
    }

    void circle(ScreenPoint center, float radius, uint fill, uint rim) {
        foreach (segment; 0 .. CIRCLE_SEGMENTS) {
            ScreenPoint a = onCircle(center, radius, segment);
            ScreenPoint b = onCircle(center, radius, segment + 1);
            if (vertices.length + 3 <= MOST_VERTICES) {
                vertex(center, fill, WHITE_TEXEL);
                vertex(a, fill, WHITE_TEXEL);
                vertex(b, fill, WHITE_TEXEL);
            }
            line(a, b, scale, rim);
        }
    }

    void arc(ScreenPoint center, float radius, float share, float thickness, uint color) {
        uint segments = cast(uint)(CIRCLE_SEGMENTS * clamped(share, 0.0f, 1.0f));
        foreach (segment; 0 .. segments) {
            line(onArc(center, radius, segment), onArc(center, radius, segment + 1), thickness, color);
        }
    }

    ScreenPoint place(Anchor anchor, float w, float h) {
        float x = width - margin() - w;
        if (anchor.isLeft) {
            x = margin();
        }
        float y = height - margin() - used[anchor] - h;
        if (anchor.isTop) {
            y = margin() + used[anchor];
        }
        used[anchor] += h + margin();
        return ScreenPoint(x, y);
    }

    uint rowsFree(Anchor anchor) const {
        float free = height - margin() - used[anchor] - used[anchor.facing] - 2 * padding();
        return cast(uint) higherOf(floorf(free / rowHeight()), 0.0f);
    }

    float panelWidth(float wanted) const {
        return lowerOf(wanted, columnLimit() - 2 * padding());
    }

    Panel openPanel(Anchor anchor, float wanted, uint rows) {
        float w = panelWidth(wanted);
        uint shown = lowerOf(rows, rowsFree(anchor));
        float h = shown * rowHeight() + padding();
        ScreenPoint at = place(anchor, w + 2 * padding(), h);
        rect(at.x, at.y, w + 2 * padding(), h, PANEL);
        return Panel(at.x + padding(), at.y + padding(), rowHeight(), w, shown);
    }

    uint linesIn(const(char)[] shown, float room) const {
        size_t characters = charactersIn(room);
        uint count = 0;
        size_t start = 0;
        while (start < shown.length) {
            start = nextLineStart(shown, lineEnd(shown, start, characters));
            count += 1;
        }
        return count;
    }

    void row(ref Panel panel, const(char)[] shown, uint color) {
        rowOver(panel, shown, color, Maybe!uint.init);
    }

    void rowOver(ref Panel panel, const(char)[] shown, uint color, Maybe!uint mark) {
        size_t characters = charactersIn(panel.width);
        size_t start = 0;
        while (start < shown.length) {
            size_t end = lineEnd(shown, start, characters);
            if (panel.takes(1)) {
                if (mark.exists) {
                    rect(panel.x - padding(), panel.y, 2 * scale, panel.row, mark.value);
                }
                putWrapped(panel, 0, shown, start, end, color);
                panel.advance();
            }
            start = nextLineStart(shown, end);
        }
    }

    void wrapTaken(ref Panel panel, float indent, const(char)[] shown, uint color) {
        size_t characters = charactersIn(panel.width - indent);
        size_t start = 0;
        while (start < shown.length) {
            size_t end = lineEnd(shown, start, characters);
            putWrapped(panel, indent, shown, start, end, color);
            panel.advance();
            start = nextLineStart(shown, end);
        }
    }

    uint rowsIn(Box box) const {
        return cast(uint) higherOf(floorf(box.h / rowHeight()), 0.0f);
    }

    float scrollBar() const {
        return SCROLL_BAR_SCALES * scale;
    }

    Box barOf(Column column) const {
        Box box = scrolled[column].box;
        return Box(box.x + box.w - scrollBar() - padding(), box.y, scrollBar() + 2 * padding(), box.h);
    }

    Panel scrollPanel(Box box, Column column) const {
        return Panel(box.x, box.y, rowHeight(), box.w - scrollBar() - padding(), rowsIn(box), scrolled[column].above);
    }

    void closeScroll(ref const Panel panel, Box box, Column column) {
        Scrolled* kept = &scrolled[column];
        kept.box = box;
        kept.above -= panel.skip;
        kept.below = panel.cut;
        uint shown = rowsIn(box);
        kept.shown = shown;
        if (shown > 0 && kept.above + kept.below > 0) {
            uint total = kept.above + shown + kept.below;
            float x = box.x + box.w - scrollBar();
            rect(x, box.y, scrollBar(), box.h, faded(WHITE, BAR_BACK_SHARE));
            rect(x, box.y + box.h * kept.above / total, scrollBar(), box.h * shown / total, RIM);
        }
    }

    void wheel(ref Game game, Cycle direction) {
        if (!game.turnBundleAt(actionAt(), direction) && !game.moveOneAt(actionAt(), direction)) {
            scroll(direction);
        }
    }

    void scroll(Cycle direction) {
        if (panning.box.holds(cursor)) {
            panning.zoomAbout(cursor, direction);
        }
        uint under = 0;
        foreach (ref kept; scrolled) {
            if (kept.box.holds(cursor)) {
                under += 1;
            }
        }
        foreach (column, ref kept; scrolled) {
            if (kept.box.holds(cursor) || (under == 0 && column == Column.first)) {
                final switch (direction) {
                    case Cycle.back:
                        kept.above -= lowerOf(kept.above, WHEEL_ROWS);
                        break;
                    case Cycle.ahead:
                        kept.above += lowerOf(kept.below, WHEEL_ROWS);
                        break;
                }
            }
        }
    }

    void fillBar(float x, float y, float w, float share, uint color) {
        float inset = floorf(atlas.lineHeight * BAR_INSET_SHARE);
        rect(x, y + inset, w, atlas.lineHeight - 2 * inset, RAISED);
        rect(x, y + inset, w * clamped(share, 0.0f, 1.0f), atlas.lineHeight - 2 * inset, color);
    }

    bool isUnderCursor(Box box) const {
        return pointing == Pointing.known && box.holds(cursor);
    }

    void hotspot(Box box, UiAction action) {
        hotspots.append(Hotspot(box, action));
    }

    void button(Box box, const(char)[] label, Maybe!UiAction action, Lettering lettering = Lettering.sentence) {
        float room = box.w - 2 * padding();
        buttonLabelledAt(box, floorf(higherOf(room - textWidth(label), 0.0f) / 2), label, action, lettering);
    }

    void listButton(Box box, const(char)[] label, Maybe!UiAction action, Lettering lettering = Lettering.sentence) {
        buttonLabelledAt(box, 0, label, action, lettering);
    }

    void buttonLabelledAt(Box box, float indent, const(char)[] label, Maybe!UiAction action, Lettering lettering) {
        uint color = DIM;
        uint fill = PANEL;
        if (action.exists) {
            color = WHITE;
            fill = RAISED;
            hotspot(box, action.value);
        }
        if (action.exists && isUnderCursor(box)) {
            fill = HOVERED;
        }
        rect(box.x, box.y, box.w, box.h, fill);
        final switch (lettering) {
            case Lettering.sentence:
                clippedOpening(box.x + padding() + indent, box.y + (box.h - atlas.lineHeight) / 2, box.w - 2 * padding() - indent, label, color);
                break;
            case Lettering.exact:
                clippedText(box.x + padding() + indent, box.y + (box.h - atlas.lineHeight) / 2, box.w - 2 * padding() - indent, label, color);
                break;
        }
    }

    void pointAt(float x, float y) {
        if (panning.grabbed.exists) {
            panning.by = ScreenPoint(panning.by.x + x - panning.grabbed.value.x, panning.by.y + y - panning.grabbed.value.y);
            panning.grabbed = Maybe!ScreenPoint.of(ScreenPoint(x, y));
        }
        if (drawn.exists) {
            scrolled[drawn.value].drawTo(y);
        }
        cursor = ScreenPoint(x, y);
        pointing = Pointing.known;
    }

    void grab() {
        if (pointing == Pointing.known && panning.box.holds(cursor)) {
            panning.grabbed = Maybe!ScreenPoint.of(cursor);
        }
        foreach (column; 0 .. COLUMN_COUNT) {
            if (pointing == Pointing.known && barOf(cast(Column) column).holds(cursor)) {
                drawn = Maybe!Column.of(cast(Column) column);
                scrolled[column].drawTo(cursor.y);
            }
        }
    }

    void letGo() {
        panning.grabbed = Maybe!ScreenPoint.init;
        drawn = Maybe!Column.init;
        dragging = Maybe!Dragging.init;
    }

    bool isOverWindow() const {
        size_t index = 0;
        while (index < windows.length && !windows.ptr[index].holds(cursor)) {
            index += 1;
        }
        return index < windows.length;
    }

    Maybe!UiAction actionAt() const {
        size_t index = hotspots.length;
        while (index > 0 && !hotspots.ptr[index - 1].box.holds(cursor)) {
            index -= 1;
        }
        if (index > 0) {
            return Maybe!UiAction.of(hotspots.ptr[index - 1].action);
        } else {
            return Maybe!UiAction.init;
        }
    }

    void build(ref const Game game, ref const Controls controls, uint pixelsWide, uint pixelsHigh) {
        tables = game.tables;
        config.bindings = controls.bindings;
        vertices.clear();
        hotspots.clear();
        windows.clear();
        overruns = Overruns.init;
        used[] = 0;
        if (game.screen != shownScreen) {
            pointing = Pointing.unknown;
        }
        if (game.screen != shownScreen || game.addedScreen != shownAdded) {
            shownPlace = Maybe!uint.init;
            panning = Panning.init;
        }
        panning.box = Box(0, 0, 0, 0);
        foreach (ref kept; scrolled) {
            kept.box = Box(0, 0, 0, 0);
            kept.below = 0;
            if (game.screen != shownScreen || game.addedScreen != shownAdded) {
                kept.above = 0;
            }
        }
        if (game.guideShown != shownGuide) {
            scrolled[Column.second].above = 0;
        }
        shownGuide = game.guideShown;
        shownScreen = game.screen;
        shownAdded = game.addedScreen;
        width = pixelsWide;
        height = pixelsHigh;
        uint tall = cast(uint) lowerOf(height, width * LEAST_TALL_SHARE);
        scale = higherOf(1u, tall / BASE_HEIGHT);
        atlas.ensure(emPixelsFor(tall));
        if (game.screen == Screen.none) {
            buildCold(this, game);
        }
        float band = 0;
        aimed = Crosshair.hidden;
        if (isWorldInView(game)) {
            aimed = Crosshair.shown;
            band = buildHotbar(this, game);
            if (config.roundMap == Showing.shown || game.route().exists) {
                buildPoincareDisk(this, game);
            }
        }
        if (game.screen == Screen.none) {
            buildUnseen(this, game, controls);
            buildMiningRing(this, game);
            buildMode(this, game);
            if (config.effects == Showing.shown) {
                buildEffects(this, game);
            }
            buildTarget(this, game, controls);
            buildRecording(this, game, controls);
            if (config.questPanel == Showing.shown) {
                buildQuestPanel(this, game, controls);
            }
            buildToast(this, game);
            buildCrafting(this, game);
            buildNotes(this, game, MOST_NOTES);
        } else {
            if (!isOverWorld(game.screen)) {
                rect(0, 0, width, height, faded(BLACK, config.backdropShade.value));
            }
            float noteRow = rowHeight() + padding() + margin();
            buildScreen(this, game, controls, Box(margin(), margin(), width - 2 * margin(), height - band - noteRow - 2 * margin()));
            buildNotes(this, game, 1);
            buildCarried(this, game);
        }
    }

    size_t charactersIn(float room) const {
        return cast(size_t) higherOf(floorf(room / atlas.advance), 1.0f);
    }

    void iconRuns(ref const Drawing drawing, ScreenPoint corner, float pixel, float spread, uint color) {
        foreach (row, line; drawing) {
            size_t column = 0;
            while (column < line.length) {
                size_t end = column;
                while (end < line.length && line[end] == ICON_INK) {
                    end += 1;
                }
                if (end > column) {
                    rect(corner.x + column * pixel - spread, corner.y + row * pixel - spread, (end - column) * pixel + 2 * spread, pixel + 2 * spread, color);
                }
                column = end + 1;
            }
        }
    }

    void drawIcon(Box box, ref const Drawing drawing, uint ink, uint edge) {
        float pixel = higherOf(floorf(box.w * ICON_SHARE / ICON_SIDE), 1.0f);
        float side = pixel * ICON_SIDE;
        ScreenPoint corner = ScreenPoint(floorf(box.x + (box.w - side) / 2), floorf(box.y + (box.h - side) / 2));
        iconRuns(drawing, corner, pixel, higherOf(floorf(pixel / 2), 1.0f), edge);
        iconRuns(drawing, corner, pixel, 0, ink);
    }

    void itemIcon(Box box, Item item, float strength) {
        coloredIcon(box, item, swatchOf(*tables, item), strength);
    }

    uint finishedSwatch(Item item, Finish finish) const {
        ByteColor own = (*tables.materials).tinted(tables.crafting.items.colorOf(item), finish);
        return rgba(own.red, own.green, own.blue, 255);
    }

    void coloredIcon(Box box, Item item, uint color, float strength) {
        if (item.kind != ItemKind.nothing) {
            rect(box.x, box.y, box.w, box.h, faded(color, strength));
            drawIcon(box, DRAWINGS[iconOf(*tables, item)], faded(lightened(color, ICON_INK_LIGHT), strength), faded(shaded(color, ICON_EDGE_SHADE), strength));
        }
    }

    void stackCell(Box box, Stack stack, uint fill) {
        rect(box.x, box.y, box.w, box.h, fill);
        if (!stack.isEmpty) {
            float inset = box.w * SWATCH_INSET_SHARE;
            uint color = finishedSwatch(stack.item, stack.finish);
            if (stack.isFilled) {
                color = compoundColor(stack.compound);
            }
            coloredIcon(Box(box.x + inset, box.y + inset, box.w - 2 * inset, box.h - 2 * inset), stack.item, color, 1);
            if (stack.isBundle) {
                float wide = (box.w - 2 * inset) / stack.strainCount;
                foreach (index, ref run; stack.strains[0 .. stack.strainCount]) {
                    rect(box.x + inset + index * wide, box.y + inset, wide - scale, (box.h - 2 * inset) * BUNDLE_BAND_SHARE, strainColor(run.genes));
                }
            }
            if (stack.count > 1) {
                char[COUNT_LABEL_CAPACITY] buffer;
                const(char)[] label = printed(buffer[], "%u", stack.count);
                rect(box.x + box.w - textWidth(label), box.y + box.h - atlas.lineHeight, textWidth(label), atlas.lineHeight, PANEL);
                text(box.x + box.w - textWidth(label), box.y + box.h - atlas.lineHeight, label, WHITE);
            }
        }
    }

    float hotbarSide() const {
        return lowerOf(HOTBAR_SHARE * height, (width - 2 * margin() - (HOTBAR_SLOTS - 1) * padding()) / HOTBAR_SLOTS);
    }

    float hotbarWidth() const {
        return HOTBAR_SLOTS * hotbarSide() + (HOTBAR_SLOTS - 1) * padding();
    }

    void release() {
        vertices.release();
        markers.release();
        disk.release();
        hotspots.release();
        windows.release();
        growth.release();
        atlas.release();
    }
}

bool isWorldInView(ref const Game game) {
    return !game.isOutsideWorld() && (game.screen == Screen.none || isOverWorld(game.screen));
}

size_t lineEnd(const(char)[] text, size_t start, size_t room) {
    size_t end = lowerOf(start + room, text.length);
    if (end == text.length) {
        return end;
    } else {
        size_t space = end;
        while (space > start && text[space] != ' ') {
            space -= 1;
        }
        if (space > start) {
            return space;
        } else {
            return end;
        }
    }
}

size_t nextLineStart(const(char)[] text, size_t end) {
    size_t start = end;
    while (start < text.length && text[start] == ' ') {
        start += 1;
    }
    return start;
}

uint wrapLines(const(char)[] text, size_t room, ref const(char)[][MOST_NOTE_LINES] lines) {
    uint count = 0;
    size_t start = 0;
    while (start < text.length && count < MOST_NOTE_LINES) {
        size_t end = lineEnd(text, start, room);
        lines[count] = text[start .. end];
        count += 1;
        start = nextLineStart(text, end);
    }
    return count;
}

ScreenPoint onCircle(ScreenPoint center, float radius, uint segment) {
    float angle = segment * 2 * PI / CIRCLE_SEGMENTS;
    return ScreenPoint(center.x + cosf(angle) * radius, center.y + sinf(angle) * radius);
}

ScreenPoint onArc(ScreenPoint center, float radius, uint segment) {
    float angle = segment * 2 * PI / CIRCLE_SEGMENTS;
    return ScreenPoint(center.x + sinf(angle) * radius, center.y - cosf(angle) * radius);
}
