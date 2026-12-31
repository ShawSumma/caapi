module plugins.skies.terraces;

import core.stdc.math : floor;
import common.look : Look, Sky;
import common.material : ByteColor, Material;
import common.worldgen.api : Api;
import common.worldgen.grounds : Heights, Risen;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.tags : KindTag, kindTag;
import plugins.skies.skies : FLOOR, Materials, Palette, Root, Tuning, probeKept;
import plugins.turtle.patch : Chart, Patch, patchOf;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, at, boxOf, cornersOf, floorMod, mixed, roll, upright;

struct Terraces {
}

Look terracesLook() {
    Sky sky = {glow: ByteColor.hex(0xffe2bc), strength: 1.375f};
    return sky.look();
}

enum KindTag TERRACES = kindTag!Terraces;
enum Heights TERRACES_HEIGHTS = Heights(0.6, double.infinity, 1.4);
enum double RELIEF = 4;
enum double TREAD = 1.7;
enum double LUMP = 0.3;
enum int LEAST_STEPS = 3;
enum uint STEP_CHOICES = 4;
enum int LEAST_BEACON = 3;
enum uint BEACON_CHOICES = 9;
enum int ACCENT_EVERY = 4;
enum double POOL_ABOVE = 0.35;
enum int HIGHEST_STEP = cast(int) RELIEF + LEAST_STEPS + STEP_CHOICES;
enum double TERRACES_ABOVE = HIGHEST_STEP + LEAST_BEACON + BEACON_CHOICES;
enum double TERRACES_BELOW = HIGHEST_STEP + 2;
enum ulong RELIEF_SALT = 0x52454C49;
enum ulong LUMP_SALT = 0x4C554D50;
enum ulong REGION_SALT = 0x52454749;
enum ulong POOL_SALT = 0x504F4F4C;
enum ulong SHAPE_SALT = 0x53484150;
enum ulong STEPS_SALT = 0x53544550;
enum ulong BEACON_SALT = 0x42454143;

enum Shape : ubyte {
    slope,
    pit,
    mound,
}

struct Terrace {
    Shape shape;
    int steps;
    int beacon;
}

Terrace terraceOf(ulong hash, bool open, ref const Tuning tuning) {
    Terrace made;
    double chance = roll(hash, SHAPE_SALT);
    made.steps = LEAST_STEPS + cast(int)(mixed(hash, STEPS_SALT) % STEP_CHOICES);
    if (open && chance < tuning.pitShare) {
        made.shape = Shape.pit;
    } else if (open && chance < tuning.pitShare + tuning.moundShare) {
        made.shape = Shape.mound;
        if (roll(hash, BEACON_SALT) < tuning.beaconOdds) {
            made.beacon = LEAST_BEACON + cast(int)(mixed(hash, BEACON_SALT + 1) % BEACON_CHOICES);
        }
    }
    return made;
}

struct Slope {
    Terrace terrace;
    Chart chart;
    Patch relief;
    Patch lumps;
    Patch regions;
    Patch pools;
    int cells;

    int highestOf(int x, int y) const {
        int height = cast(int) floor(RELIEF * relief.atCell(x + 0.5, y + 0.5, cells) + 0.5);
        double away = chart.fromMiddle(x, y) * (1 + LUMP * lumps.atCell(x + 0.5, y + 0.5, cells));
        int steps = terrace.steps - cast(int) floor(away / TREAD);
        if (steps < 0) {
            steps = 0;
        }
        final switch (terrace.shape) {
            case Shape.slope:
                return height;
            case Shape.pit:
                return height - steps;
            case Shape.mound:
                return height + steps;
        }
    }

    bool isPooled(int x, int y) const {
        if (x == 0 || y == 0 || x == cells - 1 || y == cells - 1 || !(pools.atCell(x + 0.5, y + 0.5, cells) > POOL_ABOVE)) {
            return false;
        } else {
            int own = highestOf(x, y);
            return highestOf(x - 1, y) == own && highestOf(x + 1, y) == own && highestOf(x, y - 1) == own && highestOf(x, y + 1) == own;
        }
    }
}

Material banded(ref const Palette palette, int height) {
    if (floorMod(height, ACCENT_EVERY) == ACCENT_EVERY - 1) {
        return palette.accent;
    } else if (floorMod(height, 2) == 0) {
        return palette.floor;
    } else {
        return palette.step;
    }
}

void column(Turtle quarter, int x, int y, ref const Slope slope, ref const Materials materials) {
    const(Palette)* palette = &materials.terraces.slice()[slope.regions.choiceAt(x + 0.5, y + 0.5, slope.cells, materials.terraces.count)];
    int height = slope.highestOf(x, y);
    int top = FLOOR + height;
    if (height > 0) {
        quarter.paint(palette.step, boxOf(at(x), at(y), Span(FLOOR, top - 1)));
    } else if (height < 0) {
        quarter.paint(Material.none, boxOf(at(x), at(y), Span(top + 1, FLOOR)));
    }
    if (slope.isPooled(x, y)) {
        quarter.paint(palette.step, boxOf(at(x), at(y), at(top - 1)));
        quarter.paint(materials.water, boxOf(at(x), at(y), at(top)));
    } else {
        quarter.paint(banded(*palette, height), boxOf(at(x), at(y), at(top)));
    }
}

double unless(bool level, double value) {
    if (level) {
        return 0;
    } else {
        return value;
    }
}

void terraces(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    Turtle face = Turtle(api, site);
    const(Materials)* materials = &root.skies.materials;
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    bool[FACE_CORNERS] kept;
    bool open = true;
    foreach (index, corner; corners) {
        kept[index] = probeKept(corner, risen, root);
        open = open && !kept[index];
    }
    Terrace terrace = terraceOf(face.probeHash(SitePart.face), open, root.skies.tuning);
    Chart chart = Chart.of(upright(face));
    foreach (index; 0 .. FACE_CORNERS) {
        Turtle quarter = upright(corners[index]);
        Patch relief = patchOf(corners, index, RELIEF_SALT);
        relief.vertex = unless(kept[index], relief.vertex);
        relief.ahead = unless(kept[index] || kept[(index + 1) % FACE_CORNERS], relief.ahead);
        relief.behind = unless(kept[index] || kept[(index + FACE_CORNERS - 1) % FACE_CORNERS], relief.behind);
        relief.face = unless(!open, relief.face);
        Slope slope = Slope(terrace, chart, relief, patchOf(corners, index, LUMP_SALT), patchOf(corners, index, REGION_SALT), patchOf(corners, index, POOL_SALT), chart.cells);
        foreach (y; 0 .. slope.cells) {
            foreach (x; 0 .. slope.cells) {
                column(quarter, x, y, slope, *materials);
            }
        }
        int far = slope.cells - 1;
        int summit = FLOOR + slope.highestOf(far, far);
        const(Palette)* palette = &materials.terraces.slice()[slope.regions.choiceAt(far, far, slope.cells, materials.terraces.count)];
        if (terrace.beacon > 0) {
            quarter.paint(palette.light, boxOf(at(far), at(far), Span(summit + 1, summit + terrace.beacon)));
        } else if (terrace.shape == Shape.pit) {
            quarter.paint(palette.light, boxOf(at(far), at(far), at(summit)));
        }
    }
}
