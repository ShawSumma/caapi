module plugins.canopy.islets;

import common.material : Material;
import common.worldgen.greattree : grownTree;
import common.worldgen.site : Limb, Span;
import plugins.canopy.houses : building;
import plugins.canopy.plan : Islet, Materials, PLATEAU_SHARE, Use, cellOf, heightOf, isBuilt, raised, stretchAt;
import plugins.tree.tree : Painter;
import plugins.turtle.turtle : Drawing, FULL_TURN, HALF_TURN, QUARTER_TURN, Rows, Turtle, at, between, discRows, lowerOf, mixed, roll;

enum uint LOBES = 5;
enum double LOBE_AWAY = 0.55;
enum double LEAST_LOBE = 0.42;
enum double MOST_LOBE = 0.68;
enum double LOBE_RISE = 1.2;
enum double LOBE_WANDER = 25;
enum double SOIL_DEEP = 2;
enum double DOME_SHARE = 0.95;
enum double SPUR_SHARE = 0.4;
enum double SPUR_DEEP = 0.9;
enum double PLATEAU_MOST = 10.5;
enum int PLATEAU_SOIL = 2;
enum int PLATEAU_STONE = 5;
enum uint MOST_VINES = 4;
enum double VINE_AT = 0.8;
enum double VINE_GIRTH = 0.6;
enum double LEAST_VINE = 4;
enum double MOST_VINE = 16;
enum double PLANT_GIRTH = 0.72;
enum uint GARDEN_PLANTS = 16;
enum uint SPARSE_PLANTS = 5;
enum double PLANTED_WITHIN = 0.85;
enum double POND_SHARE = 0.5;
enum double POND_DEEP = 2;
enum double SHORE = 1;
enum double ANOTHER_KIND = 0.2;
enum double TREE_RING = 0.62;
enum ulong LOBE_SALT = 0x4C4F_4245;
enum ulong SIZE_SALT = 0x5349_5A45;
enum ulong RISE_SALT = 0x5249_5345;
enum ulong VINE_SALT = 0x5649_4E45;
enum ulong LENGTH_SALT = 0x4C45_4E47;
enum ulong PLANT_SALT = 0x504C_414E;
enum ulong FAR_SALT = 0x4641_5231;
enum ulong SPECIES_SALT = 0x5350_4543;
enum ulong TREE_SALT = 0x5452_4545;

struct Ground {
    Drawing seat;
    double surface;
    double stretch;

    Drawing over(double turn, double away) const {
        return raised(seat.turn(turn, 0).forward(away / stretch), surface);
    }
}

struct Lobe {
    double turn = 0;
    double away = 0;
    double radius = 0;
    double rise = 0;
}

Lobe lobeOf(ref const Islet islet, uint index) {
    if (index == 0) {
        return Lobe(0, 0, islet.radius * MOST_LOBE, 0);
    } else {
        double turn = index * FULL_TURN / LOBES + between(islet.hash, LOBE_SALT + index, -LOBE_WANDER, LOBE_WANDER);
        return Lobe(turn, islet.radius * LOBE_AWAY, islet.radius * between(islet.hash, SIZE_SALT + index, LEAST_LOBE, MOST_LOBE), between(islet.hash, RISE_SALT + index, -LOBE_RISE, LOBE_RISE / 2));
    }
}

void mound(Ground ground, ref const Islet islet, ref const Materials materials) {
    foreach (index; 0 .. LOBES + 1) {
        Lobe lobe = lobeOf(islet, index);
        Drawing top = ground.over(lobe.turn, lobe.away).forward(lobe.rise);
        Drawing under = top.forward(-1 - SOIL_DEEP);
        under.turn(0, HALF_TURN).dome(materials.stone, lobe.radius * DOME_SHARE, islet.deep() * lobe.radius / islet.radius, Limb.solid);
        under.disc(materials.soil, SOIL_DEEP, lobe.radius * DOME_SHARE, lobe.radius, Limb.solid);
    }
    Drawing spur = ground.over(0, 0).forward(-SOIL_DEEP - 1 - islet.radius * SPUR_SHARE);
    spur.turn(0, HALF_TURN).limb(materials.stone, islet.deep() * SPUR_DEEP, islet.radius * SPUR_SHARE, 1);
    foreach (index; 0 .. LOBES + 1) {
        Lobe lobe = lobeOf(islet, index);
        ground.over(lobe.turn, lobe.away).forward(lobe.rise - 1).disc(materials.turf, 1, lobe.radius, lobe.radius, Limb.solid);
    }
}

void vines(Ground ground, ref const Islet islet, ref const Materials materials) {
    uint count = cast(uint)(mixed(islet.hash, VINE_SALT) % (MOST_VINES + 1));
    foreach (index; 0 .. count) {
        double turn = between(islet.hash, VINE_SALT + 1 + index, 0, FULL_TURN);
        ground.over(turn, islet.radius * VINE_AT).turn(0, HALF_TURN).limbFilled(materials.vine, between(islet.hash, LENGTH_SALT + index, LEAST_VINE, MOST_VINE), VINE_GIRTH, VINE_GIRTH);
    }
}

void plateau(Turtle tower, ref const Islet islet, ref const Materials materials) {
    Rows rows = discRows(tower.column(), 0, 0, lowerOf(islet.radius * PLATEAU_SHARE, PLATEAU_MOST));
    tower.paintRows(materials.stone, rows, Span(islet.top - PLATEAU_STONE, islet.top - PLATEAU_SOIL - 1));
    tower.paintRows(materials.soil, rows, Span(islet.top - PLATEAU_SOIL, islet.top - 1));
    tower.paintRows(materials.turf, rows, at(islet.top));
}

void planted(Ground ground, ref const Islet islet, uint count, double nearest, ref const Materials materials) {
    ulong kind = mixed(islet.hash, SPECIES_SALT);
    foreach (index; 0 .. count) {
        ulong own = mixed(islet.hash, PLANT_SALT + index);
        ulong chosen = kind;
        if (roll(own, SPECIES_SALT) < ANOTHER_KIND) {
            chosen = own;
        }
        double turn = between(own, PLANT_SALT, 0, FULL_TURN);
        double away = between(own, FAR_SALT, nearest, islet.radius * PLANTED_WITHIN);
        ground.over(turn, away).forward(0.5).limbFilled(materials.plants.items[chosen % materials.plants.count], 0, PLANT_GIRTH, PLANT_GIRTH);
    }
}

void trees(Ground ground, ref const Islet islet, uint count, ref const Materials materials) {
    ulong species = mixed(islet.hash, TREE_SALT);
    foreach (index; 0 .. count) {
        double turn = index * FULL_TURN / count + between(islet.hash, TREE_SALT + index, -LOBE_WANDER, LOBE_WANDER);
        double away = islet.radius * TREE_RING;
        if (count == 1) {
            away = 0;
        }
        ulong chosen = species;
        if (roll(islet.hash, SPECIES_SALT + index) < ANOTHER_KIND) {
            chosen = species + 1;
        }
        grownTree(Painter(ground.over(turn, away)), materials.trees.items[chosen % materials.trees.count]);
    }
}

void pond(Ground ground, ref const Islet islet, ref const Materials materials) {
    double wide = islet.radius * POND_SHARE;
    Drawing bed = ground.over(0, 0).forward(-POND_DEEP - 1);
    bed.disc(materials.stone, 1, wide + SHORE, wide + SHORE, Limb.solid);
    bed.forward(1).disc(materials.soil, POND_DEEP, wide + SHORE, wide + SHORE, Limb.solid);
    bed.forward(1).disc(materials.water, POND_DEEP - 0.5, wide, wide, Limb.solid);
    bed.forward(POND_DEEP + 0.5).disc(Material.none, 0.5, wide, wide, Limb.solid);
}

void dressed(Ground ground, ref const Islet islet, ref const Materials materials) {
    final switch (islet.use) {
        case Use.landing:
            planted(ground, islet, SPARSE_PLANTS, islet.radius * PLATEAU_SHARE, materials);
            break;
        case Use.grove:
            trees(ground, islet, 1 + cast(uint)(islet.radius / 4), materials);
            planted(ground, islet, SPARSE_PLANTS, 0, materials);
            break;
        case Use.garden:
            trees(ground, islet, 1, materials);
            planted(ground, islet, GARDEN_PLANTS, 1, materials);
            break;
        case Use.pond:
            pond(ground, islet, materials);
            planted(ground, islet, SPARSE_PLANTS, islet.radius * POND_SHARE + 2 * SHORE, materials);
            break;
        case Use.cottage:
        case Use.lodge:
        case Use.lookout:
        case Use.nursery:
        case Use.workshop:
        case Use.study:
            planted(ground, islet, GARDEN_PLANTS, islet.radius * PLATEAU_SHARE, materials);
            break;
    }
}

Ground groundOf(Turtle corner, Drawing seat, ref const Islet islet) {
    double surface = heightOf(corner, islet.top + 1);
    return Ground(seat, surface, stretchAt(surface, cellOf(corner)));
}

void layIslet(Ground ground, ref const Islet islet, ref const Materials materials) {
    mound(ground, islet, materials);
    vines(ground, islet, materials);
    dressed(ground, islet, materials);
}

void layVertexIslet(Turtle tower, Ground ground, ref const Islet islet, ref const Materials materials) {
    layIslet(ground, islet, materials);
    if (islet.use != Use.pond) {
        plateau(tower, islet, materials);
    }
    if (isBuilt(islet.use)) {
        building(tower, islet, materials);
    }
}
