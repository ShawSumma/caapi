module plugins.skies.trellis;

import base.list : List;
import common.look : Look, Sky;
import common.material : ByteColor, Material;
import common.worldgen.api : Api;
import common.worldgen.grounds : Heights, Risen;
import common.worldgen.site : Box, Site, SitePart, Span;
import common.worldgen.tags : KindTag, kindTag;
import plugins.skies.skies : FLOOR, MOST_PALETTES, Palette, Root, Tuning, probeKept;
import plugins.turtle.turtle : Along, Turtle, at, boxOf, cornersOf, line, mixed, roll, strongestAround, upright;

struct Trellis {
}

Look trellisLook() {
    Sky sky = {glow: ByteColor.hex(0xbfe8dc), strength: 1.375f};
    return sky.look();
}

enum KindTag TRELLIS = kindTag!Trellis;
enum Heights TRELLIS_HEIGHTS = Heights(-double.infinity, 0.1, 1.0);
enum int DECK = 8;
enum int STAIR_START = 2;
enum double TRELLIS_ABOVE = DECK + 2;
enum double TRELLIS_BELOW = 1;
enum ulong PALETTE_SALT = 0x50414C45;
enum ulong PLANK_SALT = 0x504C414E;
enum ulong DECK_SALT = 0x4445434B;
enum ulong STAIR_SALT = 0x53544149;
enum ulong LANTERN_SALT = 0x4C414E54;

Palette paletteOf(ref const List!(Palette, MOST_PALETTES) palettes, Turtle face) {
    return palettes.items[mixed(strongestAround(face), PALETTE_SALT) % palettes.count];
}

Box bay(int low, int far, Span z) {
    return boxOf(Span(low, far), Span(low, far), z);
}

void catwalk(Turtle quarter, Palette palette, Along along, ulong hash, double stairOdds) {
    int far = quarter.column().high;
    if (roll(hash, STAIR_SALT) < stairOdds) {
        foreach (index; 0 .. DECK - 1) {
            quarter.paint(palette.step, line(along, at(STAIR_START + index), at(index)));
        }
        quarter.paint(palette.accent, line(along, Span(STAIR_START + DECK - 1, far), at(DECK - 1)));
    } else {
        quarter.paint(palette.accent, line(along, Span(1, far), at(DECK - 1)));
    }
}

void trellis(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    const(Tuning)* tuning = &root.skies.tuning;
    Palette palette = paletteOf(root.skies.materials.trellis, face);
    Material floor = palette.floor;
    if (roll(hash, PLANK_SALT) < tuning.plankShare) {
        floor = palette.step;
    }
    bool decked = hash != root.plain && roll(hash, DECK_SALT) < tuning.deckShare;
    foreach (corner; cornersOf(face)) {
        Turtle quarter = upright(corner);
        int far = quarter.column().high;
        ulong vertex = corner.probeHash(SitePart.vertex);
        quarter.paint(floor, bay(1, far, at(FLOOR)));
        quarter.paint(palette.accent, line(Along.x, Span(0, far), at(FLOOR)));
        quarter.paint(palette.accent, line(Along.y, Span(1, far), at(FLOOR)));
        bool taken = probeKept(corner, risen, root);
        if (!taken) {
            quarter.paint(palette.accent, boxOf(at(0), at(0), Span(0, DECK - 1)));
            if (roll(vertex, LANTERN_SALT) < tuning.lanternOdds) {
                quarter.paint(palette.light, boxOf(at(0), at(0), at(DECK)));
            }
            catwalk(quarter, palette, Along.x, corner.probeHash(SitePart.edge) ^ vertex, tuning.stairOdds);
            catwalk(quarter, palette, Along.y, corner.right().probeHash(SitePart.edge) ^ vertex, tuning.stairOdds);
            if (decked) {
                quarter.paint(palette.step, bay(1, far, at(DECK - 1)));
            }
        }
    }
}
