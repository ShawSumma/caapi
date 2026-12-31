module plugins.canopy.huts;

import common.material : Material;
import common.worldgen.site : Limb, Section;
import plugins.canopy.plan : FLOOR_OVER, Materials, Perch, Timber, Use;
import plugins.turtle.seat : BLOCK_RADIUS, Seat, levelDisc;
import plugins.turtle.turtle : Drawing, HALF_TURN, QUARTER_TURN, mixed;

enum double HUT_AWAY = 5;
enum double HUT_OUT = 4.8;
enum double HUT_IN = 3.2;
enum double HUT_FLOOR = 4.8;
enum double STORY = 5;
enum double FLOOR_THICK = 1.4;
enum double EAVES = 5.8;
enum double RIDGE = 0.8;
enum double ROOF_TALL = 4;
enum double DOOR_HALF = 1.1;
enum double DOOR_TALL = 3.2;
enum double PANE_HALF = 1.1;
enum double PANE_LOW = 1.6;
enum double PANE_HIGH = 3.3;
enum double PANE_DEEP = 2;
enum uint POSTS = 6;
enum double POST_AWAY = 4.1;
enum double POST_GIRTH = 0.8;
enum double KEPT_AWAY = 2.3;
enum double KEPT_APART = 38;
enum double LADDER_AT = 90;
enum double LADDER_AWAY = 2.2;
enum double LADDER_GIRTH = 1;
enum double HATCH_GIRTH = 1.4;
enum ulong TIMBER_SALT = 0x5449_4D42;

struct Hut {
    Seat seat;
    Timber timber;
    double cell;
    uint stories;

    double top() const {
        return stories * STORY;
    }

    void keep(int place, Material material, double over = 0) const {
        seat.block(material, place * KEPT_APART, KEPT_AWAY, over);
    }
}

uint storiesFor(Use use) {
    if (use == Use.lookout || use == Use.study) {
        return 2;
    } else {
        return 1;
    }
}

void hut(ref const Perch perch, ref const Materials materials) {
    Hut made = Hut(Seat.upright(perch.seat.spot(perch.open, HUT_AWAY, FLOOR_OVER)), materials.timbers.at(mixed(perch.hash, TIMBER_SALT) % materials.timbers.count), perch.cell, storiesFor(perch.use));
    if (perch.use == Use.nursery) {
        made.timber.wall = materials.pane;
        made.timber.roof = materials.pane;
    }
    walls(made, materials);
    if (made.stories > 1) {
        ladder(made, materials);
    }
    furnished(made, perch.use, perch.hash, materials);
}

void walls(ref const Hut hut, ref const Materials materials) {
    Drawing floor = hut.seat.spot(0, 0, 0);
    levelDisc(floor, materials.plank, HUT_FLOOR, FLOOR_THICK, hut.cell);
    floor.disc(hut.timber.wall, hut.top(), HUT_OUT, HUT_OUT, Limb.built);
    foreach (post; 0 .. POSTS) {
        hut.seat.spot((post + 0.5) * 2 * HALF_TURN / POSTS, POST_AWAY, 0).limbBuilt(hut.timber.post, hut.top(), POST_GIRTH, POST_GIRTH);
    }
    floor.disc(Material.none, hut.top(), HUT_IN, HUT_IN, Limb.built);
    foreach (story; 0 .. hut.stories) {
        Drawing level = Seat.upright(floor.forward(story * STORY)).level;
        if (story > 0) {
            levelDisc(floor.forward(story * STORY), materials.plank, HUT_IN + 1, FLOOR_THICK, hut.cell);
        }
        foreach (side; -1 .. 2) {
            level.turn(side * QUARTER_TURN, 0).forward(HUT_IN - 0.2).limbBoxed(materials.pane, PANE_DEEP, Section(-PANE_HALF, PANE_HALF, PANE_LOW, PANE_HIGH));
        }
    }
    Seat.upright(floor).level.turn(HALF_TURN, 0).forward(HUT_IN - 0.5).limbBoxed(Material.none, HUT_OUT - HUT_IN + 1.5, Section(-DOOR_HALF, DOOR_HALF, 0, DOOR_TALL));
    floor.forward(hut.top()).disc(hut.timber.roof, ROOF_TALL, EAVES, RIDGE, Limb.built);
    floor.forward(hut.top() - 1).limbBuilt(materials.fruit, 0, BLOCK_RADIUS, BLOCK_RADIUS);
}

void ladder(ref const Hut hut, ref const Materials materials) {
    double climbs = hut.top() - STORY + 1;
    hut.seat.spot(LADDER_AT, LADDER_AWAY, STORY - FLOOR_THICK).disc(Material.none, FLOOR_THICK + 1, HATCH_GIRTH, HATCH_GIRTH, Limb.built);
    hut.seat.spot(LADDER_AT, LADDER_AWAY, 0).disc(materials.vine, climbs, LADDER_GIRTH, LADDER_GIRTH, Limb.built);
}

void furnished(ref const Hut hut, Use use, ulong hash, ref const Materials materials) {
    final switch (use) {
        case Use.fork:
        case Use.camp:
        case Use.workplace:
        case Use.reading:
        case Use.grove:
        case Use.garden:
        case Use.pond:
            break;
        case Use.cottage:
            hut.keep(-2, materials.shelf);
            hut.keep(-2, materials.seat, 1);
            hut.keep(-1, materials.bedding);
            hut.keep(0, materials.bedding);
            hut.keep(1, materials.chest);
            hut.keep(2, materials.furnace);
            break;
        case Use.workshop:
            hut.keep(-2, materials.workbench);
            hut.keep(-1, materials.furnace);
            hut.keep(0, materials.sieve);
            hut.keep(1, materials.chest);
            hut.keep(2, materials.shelf);
            break;
        case Use.nursery:
            foreach (place; -1 .. 2) {
                hut.keep(place, materials.soil);
                hut.keep(place, materials.plants.at(mixed(hash, place + 1) % materials.plants.count), 1);
            }
            hut.keep(-2, materials.bench);
            hut.keep(2, materials.press);
            break;
        case Use.study:
            hut.keep(0, materials.shelf);
            hut.keep(0, materials.books, 1);
            hut.keep(-1, materials.shelf);
            hut.keep(-1, materials.books, 1);
            hut.keep(-1, materials.shelf, STORY);
            hut.keep(-1, materials.pamphlet, STORY + 1);
            hut.keep(0, materials.chest, STORY);
            hut.keep(1, materials.seat, STORY);
            break;
        case Use.lookout:
            hut.keep(-1, materials.shelf);
            hut.keep(0, materials.seat);
            hut.keep(-1, materials.chest, STORY);
            hut.keep(0, materials.seat, STORY);
            break;
    }
}
