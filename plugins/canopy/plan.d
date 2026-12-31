module plugins.canopy.plan;

import base.own : Own;
import common.material : Material;
import common.worldgen.greattree : GreatTree;
import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;
import plugins.turtle.seat : Seat;
import plugins.turtle.turtle : between, mixed, roll;

struct PerchedTree {
}

struct OnPerch {
}

enum KindTag CANOPY = kindTag!PerchedTree;
enum RoomTag CANOPY_AREA = roomTag!OnPerch;
enum double FLOOR_OVER = 4;
enum double FORK_RADIUS = 4.5;
enum double HUT_PERCH = 9.5;
enum double LEAST_OPEN = 7;
enum double MOST_OPEN = 8.5;
enum double LEAST_EARTH = 8;
enum double MOST_EARTH = 10.5;
enum double FORK_SHARE = 0.3;
enum double OPEN_SHARE = 0.46;
enum double HUT_SHARE = 0.73;
enum ulong SHARE_SALT = 0x5348_4152;
enum ulong USE_SALT = 0x5553_4531;
enum ulong RADIUS_SALT = 0x52414449;

struct Timber {
    Material wall;
    Material post;
    Material roof;
}

struct Materials {
    Material turf;
    Material soil;
    Material limb;
    Material leaves;
    Material plank;
    Material rail;
    Material vine;
    Material fruit;
    Material water;
    Material pane;
    Material seat;
    Material bedding;
    Material chest;
    Material workbench;
    Material furnace;
    Material bench;
    Material press;
    Material sieve;
    Material shelf;
    Material books;
    Material pamphlet;
    Own!Material plants;
    Own!Timber timbers;
    Own!GreatTree trees;
    GreatTree twigs;
}

struct Canopy {
    Materials materials;
}

enum Use : ubyte {
    fork,
    camp,
    workplace,
    reading,
    cottage,
    workshop,
    nursery,
    study,
    lookout,
    grove,
    garden,
    pond,
}

enum Built : ubyte {
    fork,
    platform,
    hut,
    earth,
}

enum Use[3] OPEN_USES = [Use.camp, Use.workplace, Use.reading];
enum Use[6] HUT_USES = [Use.cottage, Use.cottage, Use.workshop, Use.nursery, Use.study, Use.lookout];
enum Use[5] EARTH_USES = [Use.grove, Use.grove, Use.garden, Use.garden, Use.pond];

Built builtFor(Use use) {
    final switch (use) {
        case Use.fork:
            return Built.fork;
        case Use.camp:
        case Use.workplace:
        case Use.reading:
            return Built.platform;
        case Use.cottage:
        case Use.workshop:
        case Use.nursery:
        case Use.study:
        case Use.lookout:
            return Built.hut;
        case Use.grove:
        case Use.garden:
        case Use.pond:
            return Built.earth;
    }
}

Use useAt()(ulong vertex) {
    double share = roll(vertex, SHARE_SALT);
    ulong picked = mixed(vertex, USE_SALT);
    if (share < FORK_SHARE) {
        return Use.fork;
    } else if (share < OPEN_SHARE) {
        return OPEN_USES[picked % OPEN_USES.length];
    } else if (share < HUT_SHARE) {
        return HUT_USES[picked % HUT_USES.length];
    } else {
        return EARTH_USES[picked % EARTH_USES.length];
    }
}

double radiusAt()(ulong vertex) {
    final switch (builtFor(useAt(vertex))) {
        case Built.fork:
            return FORK_RADIUS;
        case Built.platform:
            return between(vertex, RADIUS_SALT, LEAST_OPEN, MOST_OPEN);
        case Built.hut:
            return HUT_PERCH;
        case Built.earth:
            return between(vertex, RADIUS_SALT, LEAST_EARTH, MOST_EARTH);
    }
}

enum double HUT_ROOM = 60;

Use fittedUse(Use wanted, double room) {
    if (builtFor(wanted) == Built.hut && room < HUT_ROOM) {
        return Use.camp;
    } else {
        return wanted;
    }
}

struct Perch {
    Seat seat;
    Use use;
    double radius = 0;
    double open = 0;
    double cell = 0;
    ulong hash;
    const(double)[] ways;
}
