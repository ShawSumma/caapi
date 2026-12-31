module plugins.canopy.perches;

import common.material : Material;
import common.worldgen.greattree : grownTree;
import common.worldgen.site : Section;
import plugins.canopy.huts : hut;
import plugins.canopy.plan : Built, FLOOR_OVER, Materials, Perch, Use, builtFor;
import plugins.tree.tree : Painter, Rooting, rollsApart;
import plugins.turtle.seat : BLOCK_RADIUS, WHOLE_THICK, levelDisc;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Drawing, FULL_TURN, HALF_TURN, between, mixed, roll;

enum uint SOIL_LAYERS = 4;
enum double SOIL_TAPER = 0.13;
enum uint LOBES = 5;
enum double LOBE_AWAY = 0.8;
enum double LEAST_LOBE = 2.5;
enum double MOST_LOBE = 4.2;
enum uint ROOTS = 5;
enum double LEAST_ROOT = 4;
enum double MOST_ROOT = 8;
enum double ROOT_GIRTH = 0.9;
enum double ROOT_SPLAY = 25;
enum uint GARDEN_PLANTS = 16;
enum uint SPARSE_PLANTS = 6;
enum double ANOTHER_KIND = 0.2;
enum double POND_AWAY = 4.5;
enum double POND_RADIUS = 3;
enum double TREES_AWAY = 5;
enum double TREES_APART = 65;
enum uint MOST_TREES = 3;
enum double RAIL_IN = 0.6;
enum double RAIL_TALL = 1.1;
enum double RAIL_LENGTH = 2.4;
enum double RAIL_GAP = 2.6;
enum double PLANT_GAP = 3.2;
enum uint FRUITS = 3;
enum double LEAST_FRUIT = 2;
enum double MOST_FRUIT = 5;
enum double STRING_GIRTH = 0.6;
enum double KEPT_AWAY = 2;
enum double KEPT_APART = 24;
enum ulong LOBE_SALT = 0x4C4F_4245;
enum ulong ROOT_SALT = 0x524F_4F54;
enum ulong PLANT_SALT = 0x504C_414E;
enum ulong FAR_SALT = 0x4641_5231;
enum ulong SPECIES_SALT = 0x5350_4543;
enum ulong TREE_SALT = 0x5452_4545;
enum ulong FRUIT_SALT = 0x4652_5549;

void floors(ref const Perch perch, ref const Materials materials) {
    final switch (builtFor(perch.use)) {
        case Built.fork:
        case Built.platform:
        case Built.hut:
            levelDisc(perch.seat.spot(0, 0, FLOOR_OVER), materials.plank, perch.radius, WHOLE_THICK, perch.cell);
            break;
        case Built.earth:
            earth(perch, materials);
            break;
    }
}

void earth(ref const Perch perch, ref const Materials materials) {
    Drawing top = perch.seat.spot(0, 0, FLOOR_OVER);
    foreach_reverse (layer; 1 .. SOIL_LAYERS + 1) {
        levelDisc(top.forward(-1.0 * layer), materials.soil, perch.radius * (1 - SOIL_TAPER * layer), 1, perch.cell);
    }
    foreach (lobe; 0 .. LOBES) {
        double turn = between(perch.hash, LOBE_SALT + lobe, 0, FULL_TURN);
        double radius = between(perch.hash, LOBE_SALT + LOBES + lobe, LEAST_LOBE, MOST_LOBE);
        Drawing side = perch.seat.spot(turn, perch.radius * LOBE_AWAY, FLOOR_OVER);
        levelDisc(side.forward(-1), materials.soil, radius - 1, 2, perch.cell);
        levelDisc(side, materials.turf, radius, 1, perch.cell);
    }
    levelDisc(top, materials.turf, perch.radius, 1, perch.cell);
    foreach (root; 0 .. ROOTS) {
        double turn = between(perch.hash, ROOT_SALT + root, 0, FULL_TURN);
        Drawing hung = perch.seat.spot(turn, perch.radius / 2, FLOOR_OVER - SOIL_LAYERS).turn(0, HALF_TURN - ROOT_SPLAY);
        hung.limb(materials.limb,between(perch.hash, ROOT_SALT + ROOTS + root, LEAST_ROOT, MOST_ROOT), ROOT_GIRTH, ROOT_GIRTH);
    }
}

bool isOnWay(ref const Perch perch, double turn, double away, double cells) {
    double half = cells / away * DEGREES_PER_RADIAN;
    size_t index = 0;
    while (index < perch.ways.length && rollsApart(perch.ways[index] + FULL_TURN, turn + FULL_TURN) > half) {
        index += 1;
    }
    return index < perch.ways.length;
}

void rails(ref const Perch perch, ref const Materials materials) {
    double rim = perch.radius - RAIL_IN;
    uint count = cast(uint)(FULL_TURN / (RAIL_LENGTH / rim * DEGREES_PER_RADIAN)) + 1;
    foreach (index; 0 .. count) {
        double turn = index * FULL_TURN / count;
        if (!isOnWay(perch, turn, rim, RAIL_GAP)) {
            perch.seat.spot(turn, rim, FLOOR_OVER).limbBoxed(materials.rail, RAIL_TALL, Section(-RAIL_LENGTH / 2, RAIL_LENGTH / 2, -RAIL_IN, RAIL_IN));
        }
    }
}

void fruits(ref const Perch perch, ref const Materials materials) {
    double rim = perch.radius - RAIL_IN;
    double under = FLOOR_OVER - WHOLE_THICK;
    foreach (index; 0 .. FRUITS) {
        double turn = between(perch.hash, FRUIT_SALT + index, 0, FULL_TURN);
        hangFruit(perch.seat.spot(turn, rim, under), between(perch.hash, FRUIT_SALT + FRUITS + index, LEAST_FRUIT, MOST_FRUIT), materials);
    }
}

void hangFruit(Drawing from, double length, ref const Materials materials) {
    from.turn(0, HALF_TURN).limbBuilt(materials.vine, length, STRING_GIRTH, STRING_GIRTH).limbBuilt(materials.fruit, 0, BLOCK_RADIUS, BLOCK_RADIUS);
}

void plants(ref const Perch perch, uint count, ref const Materials materials) {
    ulong kind = mixed(perch.hash, SPECIES_SALT);
    foreach (index; 0 .. count) {
        ulong own = mixed(perch.hash, PLANT_SALT + index);
        ulong chosen = kind;
        if (roll(own, SPECIES_SALT) < ANOTHER_KIND) {
            chosen = own;
        }
        double turn = between(own, PLANT_SALT, 0, FULL_TURN);
        double away = between(own, FAR_SALT, KEPT_AWAY, perch.radius - 1);
        if (!isOnWay(perch, turn, away, PLANT_GAP)) {
            perch.seat.block(materials.plants.at(chosen % materials.plants.count), turn, away, FLOOR_OVER);
        }
    }
}

void trees(ref const Perch perch, uint count, ref const Materials materials) {
    ulong species = mixed(perch.hash, TREE_SALT);
    foreach (index; 0 .. count) {
        double turn = perch.open + (index - (count - 1) / 2.0) * TREES_APART;
        Drawing foot = perch.seat.spot(turn, TREES_AWAY, FLOOR_OVER);
        grownTree(Painter(foot, Rooting.inLand),materials.trees.slice()[(species + index) % materials.trees.count]);
    }
}

void grown(ref const Perch perch, ref const Materials materials) {
    if (perch.use == Use.grove) {
        trees(perch, 1 + cast(uint)(mixed(perch.hash, TREE_SALT) % MOST_TREES), materials);
    } else if (perch.use == Use.garden) {
        trees(perch, 1, materials);
    }
}

void keep(ref const Perch perch,int place, Material material, double over = 0) {
    perch.seat.block(material, perch.open + place * KEPT_APART, perch.radius - KEPT_AWAY, FLOOR_OVER + over);
}

void campOn(ref const Perch perch, ref const Materials materials) {
    keep(perch, -2, materials.bedding);
    keep(perch, -1, materials.bedding);
    keep(perch, 0, materials.chest);
    keep(perch, 1, materials.seat);
    keep(perch, 2, materials.furnace);
}

void workOn(ref const Perch perch, ref const Materials materials) {
    keep(perch, -2, materials.workbench);
    keep(perch, -1, materials.furnace);
    keep(perch, 0, materials.sieve);
    keep(perch, 1, materials.bench);
    keep(perch, 2, materials.chest);
}

void readOn(ref const Perch perch, ref const Materials materials) {
    keep(perch, -2, materials.seat);
    keep(perch, -1, materials.shelf);
    keep(perch, -1, materials.pamphlet, 1);
    foreach (place; 0 .. 2) {
        keep(perch, place, materials.shelf);
        keep(perch, place, materials.books, 1);
    }
    keep(perch, 2, materials.chest);
}

void fitted(ref const Perch perch, ref const Materials materials) {
    final switch (perch.use) {
        case Use.fork:
            break;
        case Use.camp:
            rails(perch, materials);
            fruits(perch, materials);
            campOn(perch, materials);
            break;
        case Use.workplace:
            rails(perch, materials);
            fruits(perch, materials);
            workOn(perch, materials);
            break;
        case Use.reading:
            rails(perch, materials);
            fruits(perch, materials);
            readOn(perch, materials);
            break;
        case Use.cottage:
        case Use.workshop:
        case Use.nursery:
        case Use.study:
        case Use.lookout:
            rails(perch, materials);
            fruits(perch, materials);
            hut(perch, materials);
            break;
        case Use.grove:
            plants(perch, SPARSE_PLANTS, materials);
            break;
        case Use.garden:
            plants(perch, GARDEN_PLANTS, materials);
            break;
        case Use.pond:
            plants(perch, GARDEN_PLANTS, materials);
            levelDisc(perch.seat.spot(perch.open, POND_AWAY, FLOOR_OVER), materials.water, POND_RADIUS, 1, perch.cell);
            break;
    }
}
