module plugins.blocks.parks;

import core.stdc.math : fabs, floor, sin, sqrt;
import common.material : Material;
import common.worldgen.greattree : grownTree;
import common.worldgen.site : SitePart, Span;
import plugins.blocks.blocks : District, Materials, Root, SIDEWALK_WIDTH, Streets, districtAt, isOnRiver, probeRootVertex;
import plugins.blocks.subway : Five;
import plugins.tree.tree : Painter, Rooting;
import plugins.turtle.patch : Lifter, Patch, patchOf, signedUnit;
import plugins.turtle.turtle : CORNER_WAYS, FACE_CORNERS, PI, Turtle, aroundCorner, at, boxOf, clamped, higherOf, mixed, probeTaken, roll, smoothed, strongestNear, upright;

enum ulong SUNK_SALT = 0x53554E4B;
enum ulong HILL_SALT = 0x48494C4C;
enum ulong WALK_SALT = 0x57414C4B;
enum ulong BEND_SALT = 0x42454E44;
enum ulong SPUR_SALT = 0x53505552;
enum ulong FEATURE_SALT = 0x46454154;
enum ulong PARK_TREE_SALT = 0x5054_5245;
enum ulong SPOT_SALT = 0x5350_4F54;
enum ulong PLANT_SALT = 0x504C_4E54;
enum ulong VERGE_SALT = 0x5645_5247;
enum double SUNK_ODDS = 0.65;
enum int SUNK_CELLS = 2;
enum double HILL_CELLS = 3;
enum double HILL_FADES = 5;
enum double MAIN_HALF = 2;
enum double WALK_HALF = 1;
enum double WALK_LINES = 0.9;
enum double MOST_BEND = 4;
enum double SPUR_BEND = 3;
enum double SPUR_ODDS = 0.7;
enum double RING_WIDE = 1.6;
enum int TERRACE = 10;
enum int LAMP_TALL = 4;
enum int LAMP_AT = 6;
enum int SEAT_AT = 9;
enum double VERGE_AWAY = 2.6;
enum double VERGE_ODDS = 0.6;
enum double SHRUB_ODDS = 0.03;
enum double WOOD_SHRUB_ODDS = 0.12;
enum double FLOWER_ODDS = 0.18;
enum double LITTER_ABOVE = 0.15;
enum uint TREE_TRIES = 6;
enum int TREE_LOW = 2;
enum int TREE_CHOICES = 8;
enum int TREE_CLEAR = 1;
enum double LAKE_SHORE = 6.6;
enum int WATER_DEEP = 2;
enum double ROCK_REACH = 6.5;
enum double ROCK_TALL = 5;
enum double ROCK_UNEVEN = 0.5;
enum double BASIN = 3.2;
enum int JET = 3;
enum double PAVILION_FLOOR = 4.6;
enum int PAVILION_POST = 3;
enum int PAVILION_TALL = 4;
enum double BED_INNER = 2;
enum double BED_OUTER = 5;

enum Feature : ubyte {
    wood,
    meadow,
    lake,
    rocks,
    fountain,
    pavilion,
    garden,
}

enum Feature[10] FEATURES = [Feature.wood, Feature.wood, Feature.wood, Feature.meadow, Feature.lake, Feature.lake, Feature.rocks, Feature.fountain, Feature.pavilion, Feature.garden];

Feature featureAt()(ulong vertex) {
    Feature[FEATURES.length] choices = FEATURES;
    return choices[mixed(vertex, FEATURE_SALT) % choices.length];
}

enum Cover : ubyte {
    lawn,
    litter,
    path,
    rock,
    paving,
    water,
}

struct Column {
    int top;
    Cover cover;
}

double reachOf(Feature feature) {
    final switch (feature) {
        case Feature.wood:
        case Feature.meadow:
            return 0;
        case Feature.rocks:
            return ROCK_REACH;
        case Feature.lake:
        case Feature.fountain:
        case Feature.pavilion:
        case Feature.garden:
            return LAKE_SHORE;
    }
}

bool isRinged(Feature feature) {
    final switch (feature) {
        case Feature.wood:
        case Feature.meadow:
        case Feature.rocks:
            return false;
        case Feature.lake:
        case Feature.fountain:
        case Feature.pavilion:
        case Feature.garden:
            return true;
    }
}

uint treesIn(Feature feature) {
    final switch (feature) {
        case Feature.wood:
            return 3;
        case Feature.meadow:
        case Feature.lake:
        case Feature.rocks:
        case Feature.fountain:
        case Feature.pavilion:
        case Feature.garden:
            return 1;
    }
}

bool isHeld(Turtle corner, ref const Root root) {
    return corner.probePort() || probeRootVertex(corner, root) || probeTaken(corner, root.risen);
}

bool isParkland(Turtle corner, ref const Root root) {
    if (isOnRiver(corner, root.tuning) || isHeld(corner, root)) {
        return false;
    } else {
        Turtle[CORNER_WAYS] quarters = aroundCorner(corner);
        ulong park = strongestNear(quarters[0]);
        size_t index = 1;
        while (index < CORNER_WAYS && strongestNear(quarters[index]) == park) {
            index += 1;
        }
        return index == CORNER_WAYS && districtAt(corner, root.blocks.zoning).streets == Streets.paths;
    }
}

const(District)* districtBeside(ref const Turtle[CORNER_WAYS] quarters, ref const Root root) {
    size_t index = 0;
    while (index < CORNER_WAYS && districtAt(quarters[index], root.blocks.zoning).streets == Streets.paths) {
        index += 1;
    }
    return districtAt(quarters[index % CORNER_WAYS], root.blocks.zoning);
}

struct Park {
    int sunk;
    Five open;
    Five held;
    double middle = 0;

    static Park of(ref const Turtle[FACE_CORNERS] corners, ref const Root root) {
        Park made;
        uint rivers = 0;
        foreach (index, corner; corners) {
            if (isParkland(corner, root)) {
                made.open.set(cast(uint) index);
            }
            if (isHeld(corner, root)) {
                made.held.set(cast(uint) index);
            }
            if (isOnRiver(corner, root.tuning)) {
                rivers += 1;
            }
        }
        if (made.open.bits != 0 && rivers == 0) {
            made.middle = 1;
        }
        if (roll(strongestNear(corners[0]), SUNK_SALT) < SUNK_ODDS) {
            made.sunk = SUNK_CELLS;
        }
        return made;
    }

    double shareOf(uint index) const {
        if (open.has(index)) {
            return 1;
        } else {
            return 0;
        }
    }
}

struct Bend {
    double reach = 0;

    double at(double along, int cells) const {
        return reach * sin(PI * along / cells);
    }
}

struct Lie {
    Turtle corner;
    Turtle tower;
    int cells;
    int sunk;
    bool open;
    Feature feature;
    ulong hash;
    Patch share;
    Patch hills;
    Patch walks;
    Bend ahead;
    Bend behind;
    Bend spurAhead;
    Bend spurBehind;
    Five spurs;

    static Lie of(ref const Turtle[FACE_CORNERS] corners, uint index, ref const Park park) {
        Turtle corner = corners[index];
        uint after = (index + 1) % FACE_CORNERS;
        uint before = (index + FACE_CORNERS - 1) % FACE_CORNERS;
        ulong vertex = corner.probeHash(SitePart.vertex);
        ulong face = corner.probeHash(SitePart.face);
        ulong edgeAhead = corner.probeHash(SitePart.edge);
        ulong edgeBehind = corners[before].probeHash(SitePart.edge);
        Lie made;
        made.corner = corner;
        made.tower = upright(corner);
        made.cells = made.tower.column().high + 1;
        made.sunk = park.sunk;
        made.open = park.open.has(index);
        made.feature = featureAt(vertex);
        made.hash = mixed(vertex, face);
        made.hills = patchOf(corners, index, HILL_SALT);
        made.walks = patchOf(corners, index, WALK_SALT);
        made.share = Patch(park.shareOf(index), edgeShare(park, index, after), edgeShare(park, before, index), park.middle);
        if (park.open.has(index) && park.open.has(after)) {
            made.ahead = Bend(MOST_BEND * signedUnit(mixed(face, edgeAhead), BEND_SALT));
            if (roll(edgeAhead, SPUR_SALT) < SPUR_ODDS) {
                made.spurs.set(0);
                made.spurAhead = Bend(SPUR_BEND * signedUnit(edgeAhead, SPUR_SALT));
            }
        }
        if (park.open.has(index) && park.open.has(before)) {
            made.behind = Bend(-MOST_BEND * signedUnit(mixed(face, edgeBehind), BEND_SALT));
            if (roll(edgeBehind, SPUR_SALT) < SPUR_ODDS) {
                made.spurs.set(1);
                made.spurBehind = Bend(-SPUR_BEND * signedUnit(edgeBehind, SPUR_SALT));
            }
        }
        return made;
    }

    double away(int x, int y) const {
        return sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
    }

    int floorAt(int x, int y) const {
        double deep = share.atCell(x + 0.5, y + 0.5, cells);
        double flat = 1;
        if (open) {
            flat = smoothed(clamped((away(x, y) - reachOf(feature)) / HILL_FADES, 0.0, 1.0));
        }
        double hill = HILL_CELLS * higherOf(0.0, hills.atCell(x + 0.5, y + 0.5, cells)) * deep * flat;
        return cast(int) floor(hill - deep * sunk - 0.5);
    }

    bool isOnMain(int x, int y) const {
        return fabs(x + 0.5 - cells - ahead.at(y + 0.5, cells)) < MAIN_HALF || fabs(y + 0.5 - cells - behind.at(x + 0.5, cells)) < MAIN_HALF;
    }

    bool isOnSpur(int x, int y) const {
        return spurs.has(0) && fabs(y + 0.5 - spurAhead.at(x + 0.5, cells)) < WALK_HALF || spurs.has(1) && fabs(x + 0.5 - spurBehind.at(y + 0.5, cells)) < WALK_HALF;
    }

    bool isOnWalk(int x, int y) const {
        double far = away(x, y);
        if (isOnMain(x, y)) {
            return true;
        } else if (!open || far < reachOf(feature)) {
            return false;
        } else {
            return isOnSpur(x, y) || walks.linesAway(x, y, cells) < WALK_LINES || isRinged(feature) && far < reachOf(feature) + RING_WIDE;
        }
    }

    Column columnAt(int x, int y) const {
        int low = floorAt(x, y);
        double far = away(x, y);
        if (isOnWalk(x, y)) {
            return Column(low + 1, Cover.path);
        } else if (open && far < reachOf(feature)) {
            return featured(low, far, x, y);
        } else if (open && hills.atCell(x + 0.5, y + 0.5, cells) < -LITTER_ABOVE) {
            return Column(low + 1, Cover.litter);
        } else {
            return Column(low + 1, Cover.lawn);
        }
    }

    Column featured(int low, double far, int x, int y) const {
        final switch (feature) {
            case Feature.wood:
            case Feature.meadow:
            case Feature.garden:
                return Column(low + 1, Cover.lawn);
            case Feature.lake:
                return Column(-1 - sunk, Cover.water);
            case Feature.rocks:
                double lump = 1 + ROCK_UNEVEN * walks.atCell(x + 0.5, y + 0.5, cells);
                double rise = ROCK_TALL * lump * (1 - far * far / (ROCK_REACH * ROCK_REACH));
                return Column(low + 1 + cast(int) floor(rise + 0.5), Cover.rock);
            case Feature.fountain:
            case Feature.pavilion:
                return Column(low, Cover.paving);
        }
    }
}

double edgeShare(ref const Park park, uint from, uint to) {
    if (park.held.has(from) || park.held.has(to)) {
        return 0;
    } else {
        return higherOf(park.shareOf(from), park.shareOf(to));
    }
}

Material coverOf(Cover cover, ref const Materials materials) {
    final switch (cover) {
        case Cover.lawn:
            return materials.park;
        case Cover.litter:
            return materials.litter;
        case Cover.path:
            return materials.path;
        case Cover.rock:
            return materials.outcrop;
        case Cover.paving:
            return materials.plaza;
        case Cover.water:
            return materials.water;
    }
}

void layRun(Turtle tower, Span x, int y, Column column, ref const Materials materials) {
    int top = column.top;
    if (top < 0) {
        tower.paint(Material.none, boxOf(x, at(y), Span(top + 1, 0)));
    }
    if (column.cover == Cover.water) {
        tower.paint(materials.pondBed, boxOf(x, at(y), at(top - WATER_DEEP)));
        tower.paint(materials.water, boxOf(x, at(y), Span(top - WATER_DEEP + 1, top)));
    } else {
        Material under = materials.soil;
        if (column.cover == Cover.rock) {
            under = materials.outcrop;
        }
        if (top > -1) {
            tower.paint(under, boxOf(x, at(y), Span(-1, top - 1)));
        }
        tower.paint(coverOf(column.cover, materials), boxOf(x, at(y), at(top)));
    }
}

bool isOnTerrace(ref const Lie lie, int x, int y) {
    return !lie.open && x < TERRACE && y < TERRACE;
}

void land(ref const Lie lie, ref const Materials materials) {
    foreach (y; 0 .. lie.cells) {
        int from = 0;
        if (isOnTerrace(lie, 0, y)) {
            from = TERRACE;
        }
        Column open = lie.columnAt(from, y);
        foreach (x; from + 1 .. lie.cells) {
            Column column = lie.columnAt(x, y);
            if (column != open) {
                layRun(lie.tower, Span(from, x - 1), y, open, materials);
                open = column;
                from = x;
            }
        }
        layRun(lie.tower, Span(from, lie.cells - 1), y, open, materials);
    }
}

void streetTree(Turtle corner, int x, int y, ref const Materials materials) {
    grownTree(Painter(Lifter.over(corner).lifted(x + 0.5, y + 0.5, 1), Rooting.inBuilt), materials.streetTree);
}

void terrace(ref const Lie lie, ref const Materials materials) {
    Span rim = Span(TERRACE - SIDEWALK_WIDTH, TERRACE - 1);
    Span whole = Span(0, TERRACE - 1);
    Span wall = Span(-1 - lie.sunk, -2);
    lie.tower.paint(materials.sidewalk, boxOf(rim, whole, Span(-1, 0)));
    lie.tower.paint(materials.sidewalk, boxOf(whole, rim, Span(-1, 0)));
    if (wall.low <= wall.high) {
        lie.tower.paint(materials.quay, boxOf(at(TERRACE - 1), whole, wall));
        lie.tower.paint(materials.quay, boxOf(whole, at(TERRACE - 1), wall));
    }
    foreach (along; 0 .. TERRACE) {
        if (lie.floorAt(TERRACE, along) < -2) {
            lie.tower.paint(materials.frame, boxOf(at(TERRACE - 1), at(along), at(1)));
        }
        if (lie.floorAt(along, TERRACE) < -2) {
            lie.tower.paint(materials.frame, boxOf(at(along), at(TERRACE - 1), at(1)));
        }
    }
}

void terraceTrees(ref const Lie lie, double odds, ref const Materials materials) {
    int rim = TERRACE - SIDEWALK_WIDTH;
    if (roll(lie.hash, PARK_TREE_SALT) < odds) {
        streetTree(lie.corner, rim, TERRACE / 2, materials);
        streetTree(lie.corner, TERRACE / 2, rim, materials);
    }
}

struct Verge {
    int x;
    int y;
}

bool isGrassy(ref const Lie lie, Verge spot) {
    if (spot.x < 0 || spot.y < 0 || spot.x >= lie.cells || spot.y >= lie.cells) {
        return false;
    } else {
        Cover cover = lie.columnAt(spot.x, spot.y).cover;
        return cover == Cover.lawn || cover == Cover.litter;
    }
}

Verge besideAhead(ref const Lie lie, int along) {
    return Verge(cast(int) floor(lie.cells + lie.ahead.at(along + 0.5, lie.cells) - VERGE_AWAY), along);
}

Verge besideBehind(ref const Lie lie, int along) {
    return Verge(along, cast(int) floor(lie.cells + lie.behind.at(along + 0.5, lie.cells) - VERGE_AWAY));
}

void lamp(ref const Lie lie, Verge spot, ref const Materials materials) {
    if (isGrassy(lie, spot)) {
        int top = lie.columnAt(spot.x, spot.y).top;
        lie.tower.paint(materials.frame, boxOf(at(spot.x), at(spot.y), Span(top + 1, top + LAMP_TALL - 1)));
        lie.tower.paint(materials.tunnelLight, boxOf(at(spot.x), at(spot.y), at(top + LAMP_TALL)));
    }
}

void seat(ref const Lie lie, Verge spot, ref const Materials materials) {
    if (isGrassy(lie, spot)) {
        lie.tower.paint(materials.bench, boxOf(at(spot.x), at(spot.y), at(lie.columnAt(spot.x, spot.y).top + 1)));
    }
}

void verges(ref const Lie lie, ref const Materials materials) {
    if (roll(lie.hash, VERGE_SALT) < VERGE_ODDS) {
        lamp(lie, besideAhead(lie, LAMP_AT), materials);
    }
    if (roll(lie.hash, VERGE_SALT + 1) < VERGE_ODDS) {
        lamp(lie, besideBehind(lie, LAMP_AT), materials);
    }
    seat(lie, besideAhead(lie, SEAT_AT), materials);
    seat(lie, besideAhead(lie, SEAT_AT - 1), materials);
}

bool isRoomForTree(ref const Lie lie, int x, int y) {
    uint blocked = 0;
    foreach (nearX; x - TREE_CLEAR .. x + TREE_CLEAR + 1) {
        foreach (nearY; y - TREE_CLEAR .. y + TREE_CLEAR + 1) {
            if (!isGrassy(lie, Verge(nearX, nearY))) {
                blocked += 1;
            }
        }
    }
    return blocked == 0 && !(lie.feature == Feature.garden && lie.away(x, y) < LAKE_SHORE);
}

void trees(ref const Lie lie, ref const Materials materials) {
    Lifter lifter = Lifter.over(lie.corner);
    uint wanted = treesIn(lie.feature);
    uint planted = 0;
    uint tried = 0;
    while (planted < wanted && tried < TREE_TRIES) {
        ulong own = mixed(lie.hash, PARK_TREE_SALT + tried);
        int x = TREE_LOW + cast(int)(mixed(own, SPOT_SALT) % TREE_CHOICES);
        int y = TREE_LOW + cast(int)(mixed(own, SPOT_SALT + 1) % TREE_CHOICES);
        if (isRoomForTree(lie, x, y)) {
            grownTree(Painter(lifter.lifted(x + 0.5, y + 0.5, lie.columnAt(x, y).top + 1), Rooting.inBuilt), materials.parkTrees.slice()[own % materials.parkTrees.count]);
            planted += 1;
        }
        tried += 1;
    }
}

void plants(ref const Lie lie, ref const Materials materials) {
    double odds = SHRUB_ODDS;
    if (lie.feature == Feature.wood) {
        odds = WOOD_SHRUB_ODDS;
    } else if (lie.feature == Feature.meadow) {
        odds = FLOWER_ODDS;
    }
    foreach (x; 0 .. lie.cells) {
        foreach (y; 0 .. lie.cells) {
            ulong own = mixed(lie.hash, PLANT_SALT + x * lie.cells + y);
            if (roll(own, PLANT_SALT) < odds && isGrassy(lie, Verge(x, y))) {
                Material plant = materials.shrubs.slice()[mixed(own, SPOT_SALT) % materials.shrubs.count];
                if (lie.feature == Feature.meadow) {
                    plant = materials.flower;
                }
                lie.tower.fill(plant, boxOf(at(x), at(y), at(lie.columnAt(x, y).top + 1)));
            }
        }
    }
}

void paintRing(ref const Lie lie, Material material, double inner, double outer, Span z) {
    foreach (y; 0 .. lie.cells) {
        foreach (x; 0 .. lie.cells) {
            double far = lie.away(x, y);
            if (far >= inner && far < outer) {
                lie.tower.paint(material, boxOf(at(x), at(y), z));
            }
        }
    }
}

void fountain(ref const Lie lie, ref const Materials materials) {
    int floor = -lie.sunk;
    paintRing(lie, materials.basin, 0, BASIN, at(floor));
    paintRing(lie, materials.water, 0, BASIN - 1, at(floor));
    lie.tower.paint(materials.basin, boxOf(at(0), at(0), Span(floor, floor + JET - 1)));
    lie.tower.paint(materials.water, boxOf(at(0), at(0), at(floor + JET)));
    lie.tower.paint(materials.bench, boxOf(Span(3, 4), at(3), at(floor)));
}

void pavilion(ref const Lie lie, ref const Materials materials) {
    int floor = -lie.sunk;
    int eave = floor + 1 + PAVILION_TALL;
    paintRing(lie, materials.bench, 0, PAVILION_FLOOR, at(floor));
    lie.tower.paint(materials.trunk, boxOf(at(PAVILION_POST), at(PAVILION_POST - 1), Span(floor + 1, eave - 1)));
    lie.tower.paint(materials.trunk, boxOf(at(PAVILION_POST - 1), at(PAVILION_POST), Span(floor + 1, eave - 1)));
    paintRing(lie, materials.pavilionRoof, 0, PAVILION_FLOOR + 1, at(eave));
    paintRing(lie, materials.pavilionRoof, 0, PAVILION_FLOOR - 1, at(eave + 1));
    paintRing(lie, materials.pavilionRoof, 0, PAVILION_FLOOR - 3, at(eave + 2));
    lie.tower.paint(materials.tunnelLight, boxOf(at(0), at(0), at(eave)));
}

void flowerBeds(ref const Lie lie, ref const Materials materials) {
    int bed = 1 - lie.sunk;
    ulong vertex = lie.corner.probeHash(SitePart.vertex);
    paintRing(lie, materials.beds.slice()[mixed(vertex, PLANT_SALT) % materials.beds.count], BED_INNER, (BED_INNER + BED_OUTER) / 2, at(bed));
    paintRing(lie, materials.beds.slice()[mixed(vertex, PLANT_SALT + 1) % materials.beds.count], (BED_INNER + BED_OUTER) / 2, BED_OUTER, at(bed));
    lie.tower.paint(materials.basin, boxOf(at(0), at(0), Span(bed, bed + JET)));
}

void reeds(ref const Lie lie, ref const Materials materials) {
    int jetty = cast(int) LAKE_SHORE;
    if (roll(lie.hash, SPOT_SALT) < 1.0 / CORNER_WAYS) {
        lie.tower.paint(materials.bench, boxOf(Span(jetty / 2, jetty + 1), at(0), at(-lie.sunk)));
    }
}

void furnish(ref const Lie lie, ref const Materials materials) {
    final switch (lie.feature) {
        case Feature.wood:
        case Feature.meadow:
        case Feature.rocks:
            break;
        case Feature.lake:
            reeds(lie, materials);
            break;
        case Feature.fountain:
            fountain(lie, materials);
            break;
        case Feature.pavilion:
            pavilion(lie, materials);
            break;
        case Feature.garden:
            flowerBeds(lie, materials);
            break;
    }
}

void parkland(ref const Turtle[FACE_CORNERS] corners, ref const Root root) {
    Park park = Park.of(corners, root);
    foreach (index; 0 .. FACE_CORNERS) {
        Lie lie = Lie.of(corners, index, park);
        land(lie, root.materials);
        if (lie.open) {
            furnish(lie, root.materials);
            plants(lie, root.materials);
            verges(lie, root.materials);
        } else {
            terrace(lie, root.materials);
        }
    }
}

void parkTrees(ref const Turtle[FACE_CORNERS] corners, ref const District district, ref const Root root) {
    Park park = Park.of(corners, root);
    foreach (index; 0 .. FACE_CORNERS) {
        Lie lie = Lie.of(corners, index, park);
        if (lie.open) {
            trees(lie, root.materials);
        } else if (!probeTaken(corners[index], root.risen)) {
            terraceTrees(lie, district.streetTrees, root.materials);
        }
    }
}
