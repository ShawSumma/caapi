module plugins.skies.garden;

import common.look : Look, Sky;
import common.material : ByteColor, Material;
import common.worldgen.api : Api;
import common.worldgen.greattree : grownTree;
import common.worldgen.grounds : Heights, Risen;
import common.worldgen.site : Section, Site, SitePart;
import common.worldgen.tags : KindTag, kindTag;
import plugins.skies.skies : Biome, FLOOR, Materials, Root, Tuning, probeHeld;
import plugins.tree.tree : Painter;
import plugins.turtle.patch : Lifter, Patch, patchOf;
import plugins.turtle.turtle : Drawing, FACE_CORNERS, FULL_TURN, Found, QUARTER_TURN, Turtle, at, between, boxOf, cornersOf, mixed, quarterHash, roll, upright;

struct SculptureGarden {
}

Look gardenLook() {
    Sky sky = {glow: ByteColor.hex(0xa09cd8), strength: 1};
    return sky.look();
}

enum KindTag GARDEN = kindTag!SculptureGarden;
enum Heights GARDEN_HEIGHTS = Heights(-double.infinity, 0.1, 1.2);
enum double GARDEN_ABOVE = 26;
enum double GARDEN_BELOW = 2;
enum double WALK_HALF = 1.5;
enum double LANE_HALF = 0.9;
enum double BED_ABOVE = -0.05;
enum double INLAY_ODDS = 0.06;
enum uint FORM_TRIES = 6;
enum int FORM_LOW = 2;
enum int FORM_CHOICES = 8;
enum int FORM_ROOM = 2;
enum double MOST_TALL = 7;
enum double MOST_LEAN = 7;
enum uint RING_PARTS = 14;
enum uint LEAST_POSTS = 4;
enum uint POST_CHOICES = 4;
enum double POSTS_SPREAD = 2.6;
enum uint CAIRN_STONES = 4;
enum ulong BIOME_SALT = 0x42494F4D;
enum ulong WALK_SALT = 0x57414C4B;
enum ulong LANE_SALT = 0x4C414E45;
enum ulong BED_SALT = 0x42454453;
enum ulong CELL_SALT = 0x43454C4C;
enum ulong PLANT_SALT = 0x504C414E;
enum ulong FORM_SALT = 0x464F524D;
enum ulong SPOT_SALT = 0x53504F54;
enum ulong TREE_SALT = 0x54524545;
enum ulong SIZE_SALT = 0x53495A45;

enum Form : ubyte {
    monolith,
    arch,
    ring,
    posts,
    spire,
    cube,
    cairn,
}

enum uint FORM_COUNT = Form.max + 1;

enum Ground : ubyte {
    paving,
    path,
    bed,
}

struct Plot {
    Turtle corner;
    Turtle quarter;
    Patch biomes;
    Patch walks;
    Patch lanes;
    Patch beds;
    ulong hash;
    int cells;
    int room;

    static Plot of(ref const Turtle[FACE_CORNERS] corners, uint index, int room) {
        Turtle corner = corners[index];
        Turtle quarter = upright(corner);
        return Plot(corner, quarter, patchOf(corners, index, BIOME_SALT), patchOf(corners, index, WALK_SALT), patchOf(corners, index, LANE_SALT), patchOf(corners, index, BED_SALT), quarterHash(corner), quarter.edgeCells() / 2, room);
    }

    bool isInside(int x, int y) const {
        return x >= 0 && y >= 0 && x < cells && y < cells;
    }

    Ground groundAt(int x, int y) const {
        if (walks.linesAway(x, y, cells) < WALK_HALF || lanes.linesAway(x, y, cells) < LANE_HALF) {
            return Ground.path;
        } else if (beds.atCell(x + 0.5, y + 0.5, cells) > BED_ABOVE && (x >= room || y >= room)) {
            return Ground.bed;
        } else {
            return Ground.paving;
        }
    }

    ref const(Biome) biomeAt(int x, int y, ref const Materials materials) const return {
        return materials.garden.slice()[biomes.choiceAt(x + 0.5, y + 0.5, cells, materials.garden.count)];
    }

    ulong hashAt(int x, int y) const {
        return mixed(hash, CELL_SALT + x * cells + y);
    }
}

void lay(ref const Plot plot, ref const Tuning tuning, ref const Materials materials) {
    foreach (x; 0 .. plot.cells) {
        foreach (y; 0 .. plot.cells) {
            const(Biome)* biome = &plot.biomeAt(x, y, materials);
            ulong own = plot.hashAt(x, y);
            final switch (plot.groundAt(x, y)) {
                case Ground.path:
                    plot.quarter.paint(biome.path, boxOf(at(x), at(y), at(FLOOR)));
                    break;
                case Ground.paving:
                    if (roll(own, CELL_SALT) < INLAY_ODDS) {
                        plot.quarter.paint(biome.accent, boxOf(at(x), at(y), at(FLOOR)));
                    } else {
                        plot.quarter.paint(biome.paving, boxOf(at(x), at(y), at(FLOOR)));
                    }
                    break;
                case Ground.bed:
                    plot.quarter.paint(biome.cover, boxOf(at(x), at(y), at(FLOOR)));
                    if (roll(own, PLANT_SALT) < tuning.plantOdds) {
                        plot.quarter.fill(biome.plants.slice()[mixed(own, SPOT_SALT) % biome.plants.count], boxOf(at(x), at(y), at(0)));
                    }
                    break;
            }
        }
    }
}

struct Place {
    int x;
    int y;
    Found found;
}

bool isRoomy(ref const Plot plot, int x, int y) {
    uint blocked = 0;
    foreach (nearX; x - FORM_ROOM .. x + FORM_ROOM + 1) {
        foreach (nearY; y - FORM_ROOM .. y + FORM_ROOM + 1) {
            if (!plot.isInside(nearX, nearY) || plot.groundAt(nearX, nearY) == Ground.path || (nearX < plot.room && nearY < plot.room)) {
                blocked += 1;
            }
        }
    }
    return blocked == 0;
}

Place placeFor(ref const Plot plot, ulong salt) {
    Place made;
    uint tried = 0;
    while (made.found == Found.none && tried < FORM_TRIES) {
        ulong own = mixed(plot.hash, salt + tried);
        int x = FORM_LOW + cast(int)(mixed(own, SPOT_SALT) % FORM_CHOICES);
        int y = FORM_LOW + cast(int)(mixed(own, SPOT_SALT + 1) % FORM_CHOICES);
        if (isRoomy(plot, x, y)) {
            made = Place(x, y, Found.some);
        }
        tried += 1;
    }
    return made;
}

Section squared(double half) {
    return Section(-half, half, -half, half);
}

Drawing shifted(Drawing up, double aside) {
    return up.turn(QUARTER_TURN, 0).forward(aside).turn(-QUARTER_TURN, 0);
}

void ringOf(Drawing up, double radius, Material material) {
    double part = FULL_TURN / RING_PARTS;
    double length = 2 * radius * 3 / RING_PARTS;
    Drawing pen = up.forward(1).turn(QUARTER_TURN, 0).forward(-length / 2);
    foreach (_; 0 .. RING_PARTS) {
        pen = pen.limb(material, length, 1, 1).turn(-part, 0);
    }
}

void sculpture(Drawing up, ulong hash, ref const Biome biome) {
    double tall = between(hash, SIZE_SALT, 0, MOST_TALL);
    Drawing leaning = up.turn(0, between(hash, SIZE_SALT + 1, 0, MOST_LEAN));
    final switch (cast(Form)(mixed(hash, FORM_SALT) % FORM_COUNT)) {
        case Form.monolith:
            leaning.limbBoxed(biome.stone, 7 + tall, Section(-1.7, 1.7, -0.8, 0.8)).limbBoxed(biome.light, 1, Section(-1.7, 1.7, -0.8, 0.8));
            break;
        case Form.arch:
            double height = 5 + tall / 2;
            shifted(up, -3).limbBoxed(biome.stone, height, squared(0.9));
            shifted(up, 3).limbBoxed(biome.stone, height, squared(0.9));
            up.forward(height + 0.8).turn(QUARTER_TURN, 0).forward(-4.5).limbBoxed(biome.accent, 9, squared(0.9));
            break;
        case Form.ring:
            ringOf(up, 3 + tall / 3, biome.stone);
            break;
        case Form.posts:
            uint count = LEAST_POSTS + cast(uint)(mixed(hash, SIZE_SALT) % POST_CHOICES);
            foreach (post; 0 .. count) {
                Drawing foot = shifted(up.roll(post * FULL_TURN / count), between(hash, POST_AWAY + post, 1, POSTS_SPREAD));
                Drawing top = foot.limb(biome.stone, between(hash, POST_TALL + post, 2, 5 + tall), 0.8, 0.7);
                if (post == 0) {
                    top.limb(biome.light, 0.5, 0.8, 0.8);
                }
            }
            break;
        case Form.spire:
            Drawing shaft = up.limb(biome.stone, 3, 2.6, 2.1).limb(biome.accent, 5 + tall, 1.6, 1);
            shaft.limb(biome.stone, 3 + tall / 2, 0.9, 0.7).limb(biome.light, 0.5, 0.8, 0.8);
            break;
        case Form.cube:
            double half = 1.5 + tall / 7;
            up.limb(biome.stone, 3 + tall / 2, 0.8, 0.7).turn(MOST_LEAN, 2 * MOST_LEAN).limbBoxed(biome.accent, 2 * half, squared(half));
            break;
        case Form.cairn:
            Drawing pile = up;
            foreach (stone; 0 .. CAIRN_STONES) {
                double size = 2.4 - 0.45 * stone;
                pile = shifted(pile, between(hash, POST_AWAY + stone, -0.4, 0.4)).forward(size * 0.8).limb(biome.stone, 0.1, size, size).forward(size * 0.7);
            }
            pile.limb(biome.light, 0.1, 0.8, 0.8);
            break;
    }
}

enum ulong POST_AWAY = 0x504F5341;
enum ulong POST_TALL = 0x504F5354;

void garden(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, site));
    const(Materials)* materials = &root.skies.materials;
    const(Tuning)* tuning = &root.skies.tuning;
    foreach (index; 0 .. FACE_CORNERS) {
        int room = 0;
        if (corners[index].probeHash(SitePart.face) == root.plain || probeHeld(corners[index], risen, root)) {
            room = corners[index].edgeCells() / 2;
        }
        Plot plot = Plot.of(corners, index, room);
        lay(plot, *tuning, *materials);
        Lifter lifter = Lifter.over(corners[index]);
        if (roll(plot.hash, FORM_SALT) < tuning.formShare) {
            Place place = placeFor(plot, FORM_SALT);
            if (place.found == Found.some) {
                ulong own = mixed(plot.hash, SPOT_SALT);
                sculpture(lifter.lifted(place.x + 0.5, place.y + 0.5, -0.5).roll(FULL_TURN * roll(own, SPOT_SALT)), own, plot.biomeAt(place.x, place.y, *materials));
            }
        } else if (roll(plot.hash, TREE_SALT) < tuning.treeOdds) {
            Place place = placeFor(plot, TREE_SALT);
            if (place.found == Found.some && plot.groundAt(place.x, place.y) == Ground.bed) {
                grownTree(Painter(lifter.lifted(place.x + 0.5, place.y + 0.5, 0)), plot.biomeAt(place.x, place.y, *materials).tree);
            }
        }
    }
}
