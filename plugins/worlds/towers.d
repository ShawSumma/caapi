module plugins.worlds.towers;

import core.stdc.math : atan2, fabs, floor, sqrt;
import contract.binding : List, bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : Box, SitePart, Span;
import box = plugins.box.box;
import plugins.turtle.turtle : FACE_CORNERS, PI, Turtle, boxOf, clamped, cornersOf, eachPartRun, mixed, upright;
import plugins.turtle.vectors : Vec;

enum size_t MOST_TOWER_MAKES = 8;
enum ulong SPIRE_SALT = 0x5350_4952;
enum uint SECTORS = 6;
enum double EYE = 0.9;
enum double DOOR_HALF = 1;
enum double DOOR_HIGH = 4;
enum int WATCH_ACROSS = 24;
enum int GALLERY = 15;
enum double WATCH_START = -PI / 3;
enum double WATCH_RADIUS = 5.4;
enum double WATCH_TAPER = 0.08;
enum double WATCH_WALL = 1.1;
enum double WATCH_PLINTH = 5.9;
enum double GALLERY_RADIUS = 7;
enum double CORBEL = 0.8;
enum int CORBELS = 2;
enum double RAIL = 1;
enum uint POSTS = 8;
enum double POST_HALF = 0.7;
enum int EAVES = 19;
enum double WATCH_ROOF = 7.8;
enum double WATCH_ROOF_HIGH = 5.5;
enum double ROOF_THICK = 1.4;
enum double BEACON = 1.1;
enum int RING_DECK = 11;
enum double RING_START = -5 * PI / 12;
enum double RING_MIDDLE = 6;
enum double RING_RADIUS = 4.2;
enum double RING_WALL = 1;
enum double RING_EDGE = 12;
enum int RING_FOOTING = 9;
enum int LEAST_SPIRE = 15;
enum uint SPIRES = 2;
enum int KEEP_SPIRE = 17;
enum double SPIRE_HIGH = 6.5;
enum double SPIRE_WIDER = 1;
enum double CURTAIN_HALF = 1;
enum double WALK_HALF = 2;
enum double PARAPET = 3;
enum double GATE_HALF = 2.5;
enum double GATE_SPRING = 3;
enum double MOST_GATE_STEPS = 4;
enum double COURT_CLEAR = 7;
enum double WELL_RADIUS = 3;
enum double WELL_RIM = 2;
enum double WELL_POST = 0.8;
enum double WELL_POST_HIGH = 4;
enum double CHEST_AWAY = 2.2;

struct TowerMake {
    Material stone;
    Material trim;
    Material timber;
    Material roof;
}

struct TowerMaterials {
    List!(TowerMake, MOST_TOWER_MAKES) makes;
    Material water;
    Material chest;
    Material lamp;
}

TowerMaterials towersOf(const(Content)* content) {
    return content.bound!TowerMaterials("worlds:towers");
}

enum Part : ubyte {
    outside,
    room,
    footing,
    stone,
    trim,
    timber,
    roof,
    water,
    chest,
    lamp,
}

enum Climb : ubyte {
    open,
    tread,
    deck,
}

double awayFrom(double x, double y) {
    return sqrt(x * x + y * y);
}

bool isRow(double at, double from) {
    return at > from && at < from + 1;
}

Climb climbAt(Vec at, double start, int deck) {
    double turned = (atan2(at.y, at.x) - start) / (2 * PI);
    int sector = cast(int)(SECTORS * (turned - floor(turned))) % SECTORS;
    int cell = cast(int) floor(at.z);
    if (cell == deck && (sector == 1 || sector == 2 || awayFrom(at.x, at.y) < EYE)) {
        return Climb.deck;
    } else if (cell >= 1 && cell < deck && awayFrom(at.x, at.y) >= EYE && (deck - cell) % SECTORS == (SECTORS + 1 - sector) % SECTORS) {
        return Climb.tread;
    } else {
        return Climb.open;
    }
}

Part insidePart(Vec at, double start, int deck) {
    final switch (climbAt(at, start, deck)) {
        case Climb.open:
            return Part.room;
        case Climb.tread:
            return Part.trim;
        case Climb.deck:
            return Part.timber;
    }
}

Part conePart(double away, double height, double radius, double high) {
    double reach = radius * (1 - height / high);
    if (!(away < reach)) {
        return Part.outside;
    } else if (away < reach - ROOF_THICK) {
        return Part.room;
    } else {
        return Part.roof;
    }
}

bool isAtPost(Vec at, double away) {
    double turned = atan2(at.y, at.x) * POSTS / (2 * PI);
    double aside = (turned - floor(turned + 0.5)) * 2 * PI / POSTS * away;
    return fabs(aside) < POST_HALF;
}

Part galleryPart(Vec at, double away) {
    if (at.z >= EAVES) {
        return conePart(away, at.z - EAVES, WATCH_ROOF, WATCH_ROOF_HIGH);
    } else if (away >= GALLERY_RADIUS) {
        return Part.outside;
    } else if (away < BEACON && at.z < GALLERY + 2) {
        return Part.stone;
    } else if (away < BEACON && at.z < GALLERY + 3) {
        return Part.lamp;
    } else if (away >= GALLERY_RADIUS - RAIL && (at.z < GALLERY + 2 || isAtPost(at, away))) {
        return Part.timber;
    } else {
        return Part.room;
    }
}

bool isSlit(double out_, double aside, double height, int from) {
    return out_ > 0 && isRow(aside, 0) && height > from && height < from + 2;
}

bool isWatchWindow(Vec at) {
    return isSlit(at.y, at.x, at.z, 6) || isSlit(at.x, at.y, at.z, 10) || isSlit(-at.y, at.x, at.z, 4) || isSlit(-at.x, at.y, at.z, 11);
}

Part watchtowerPart(Vec at, int footing) {
    double away = awayFrom(at.x, at.y);
    double radius = WATCH_RADIUS - WATCH_TAPER * at.z;
    bool inside = away < radius - WATCH_WALL;
    if (at.z < 0) {
        if (at.z > -footing && away < WATCH_PLINTH) {
            return Part.footing;
        } else {
            return Part.outside;
        }
    } else if (at.z >= GALLERY + 1) {
        return galleryPart(at, away);
    } else if (at.x < 0 && fabs(at.y) < DOOR_HALF && at.z < DOOR_HIGH && !inside && away < WATCH_PLINTH && (at.z > 1 || at.x < box.LOW)) {
        return Part.room;
    } else if (at.z < 1 && away < WATCH_PLINTH) {
        return Part.trim;
    } else if (inside) {
        return insidePart(at, WATCH_START, GALLERY);
    } else if (at.z >= GALLERY && away < GALLERY_RADIUS) {
        return Part.timber;
    } else if (at.z >= GALLERY - CORBELS && away < radius + CORBEL * (at.z - GALLERY + CORBELS + 0.5)) {
        return Part.trim;
    } else if (away >= radius) {
        return Part.outside;
    } else if (isWatchWindow(at)) {
        return Part.room;
    } else {
        return Part.stone;
    }
}

struct Quarter {
    TowerMake make;
    int spire;
    bool isKeep;
    double nextGround = 0;
    double lastGround = 0;
}

bool isLeastCorner(ref const Turtle[FACE_CORNERS] corners) {
    ulong own = corners[0].probeHash(SitePart.vertex);
    uint index = 1;
    while (index < FACE_CORNERS && corners[index].probeHash(SitePart.vertex) > own) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

double gateGround(Turtle corner) {
    return floor(-corner.openPen().forward(RING_EDGE).overLand());
}

bool hasLevelGates(Turtle face) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint index = 0;
    while (index < FACE_CORNERS && fabs(gateGround(corners[index])) <= MOST_GATE_STEPS) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

Quarter quarterOf(Turtle corner, ref const TowerMaterials materials) {
    Turtle[FACE_CORNERS] corners = cornersOf(corner);
    ulong face = corner.probeHash(SitePart.face);
    Quarter quarter;
    quarter.make = materials.makes.items[face % materials.makes.count];
    quarter.isKeep = isLeastCorner(corners);
    quarter.nextGround = gateGround(corners[0]);
    quarter.lastGround = gateGround(corners[FACE_CORNERS - 1]);
    if (quarter.isKeep) {
        quarter.spire = KEEP_SPIRE;
    } else {
        quarter.spire = LEAST_SPIRE + cast(int)(mixed(face ^ corner.probeHash(SitePart.vertex), SPIRE_SALT) % SPIRES);
    }
    return quarter;
}

bool isThrough(double out_, double aside, double height, int floorCell) {
    return out_ > 0 && fabs(aside) < DOOR_HALF && height > floorCell && height < floorCell + DOOR_HIGH - 1;
}

Part spirePart(ref const Quarter quarter, Vec at, double away) {
    double level = sqrt(0.5);
    double inward = (at.x + at.y) * level;
    double across = (at.y - at.x) * level;
    if (at.z >= quarter.spire) {
        return conePart(away, at.z - quarter.spire, RING_RADIUS + SPIRE_WIDER, SPIRE_HIGH);
    } else if (away >= RING_RADIUS) {
        return Part.outside;
    } else if (at.z < 0) {
        return Part.footing;
    } else if (at.z < 1) {
        return Part.trim;
    } else if (quarter.isKeep && isRow(at.z, RING_DECK + 1) && isRow(at.x, floor(CHEST_AWAY * level)) && isRow(at.y, floor(CHEST_AWAY * level))) {
        return Part.chest;
    } else if (away < RING_RADIUS - RING_WALL) {
        return insidePart(at, RING_START, RING_DECK);
    } else if (isThrough(inward, across, at.z, 1) || isThrough(at.x, at.y, at.z, RING_DECK + 1) || isThrough(at.y, at.x, at.z, RING_DECK + 1)) {
        return Part.room;
    } else if (isSlit(-at.x, at.y, at.z, RING_DECK + 2) || isSlit(-at.y, at.x, at.z, RING_DECK + 2) || isSlit(-at.x, at.y, at.z, 5) || isSlit(-at.y, at.x, at.z, 7)) {
        return Part.room;
    } else {
        return Part.stone;
    }
}

Part gatePart(double outward, double height, double ground) {
    double path = clamped(ground, -floor(outward) - 1, floor(outward) + 1);
    if (isRow(height, path)) {
        return Part.trim;
    } else if (height < path) {
        return Part.footing;
    } else if (height < path + DOOR_HIGH + 1) {
        return Part.room;
    } else {
        return Part.outside;
    }
}

Part curtainPart(double out_, double aside, double height, double ground) {
    double toGate = RING_EDGE - RING_MIDDLE - out_;
    if (out_ < 0) {
        return Part.outside;
    } else if (fabs(aside) < CURTAIN_HALF && height < RING_DECK) {
        if (height < 0) {
            return Part.footing;
        } else if (height < 1) {
            return Part.trim;
        } else if (toGate < GATE_HALF && height < 1 + GATE_SPRING + sqrt(GATE_HALF * GATE_HALF - toGate * toGate)) {
            return Part.room;
        } else {
            return Part.stone;
        }
    } else if (fabs(aside) < WALK_HALF && isRow(height, RING_DECK)) {
        return Part.timber;
    } else if (fabs(aside) < WALK_HALF && isRow(height, RING_DECK - 1)) {
        return Part.trim;
    } else if (fabs(aside) >= WALK_HALF && fabs(aside) < PARAPET && (isRow(height, RING_DECK) || (isRow(height, RING_DECK + 1) && cast(int) floor(out_) % 2 == 0))) {
        return Part.trim;
    } else if (aside < -CURTAIN_HALF && toGate < GATE_HALF) {
        return gatePart(-aside - CURTAIN_HALF, height, ground);
    } else {
        return Part.outside;
    }
}

Part courtPart(Vec at) {
    double away = awayFrom(RING_EDGE - at.x, RING_EDGE - at.y);
    if (at.z < 0) {
        return Part.footing;
    } else if (away < WELL_POST && at.z < WELL_POST_HIGH) {
        return Part.stone;
    } else if (away < WELL_POST && at.z < WELL_POST_HIGH + 1) {
        return Part.lamp;
    } else if (at.z < 1) {
        return Part.trim;
    } else if (away < WELL_RIM && at.z < 2) {
        return Part.water;
    } else if (away < WELL_RADIUS && at.z < 2) {
        return Part.stone;
    } else if (at.z < COURT_CLEAR) {
        return Part.room;
    } else {
        return Part.outside;
    }
}

Part ringPart(ref const Quarter quarter, Vec at) {
    Vec own = Vec(at.x - RING_MIDDLE, at.y - RING_MIDDLE, at.z);
    Part[3] parts = [spirePart(quarter, own, awayFrom(own.x, own.y)), curtainPart(own.x, own.y, at.z, quarter.nextGround), curtainPart(own.y, own.x, at.z, quarter.lastGround)];
    uint index = 0;
    while (index < parts.length && parts[index] == Part.outside) {
        index += 1;
    }
    if (at.z < -RING_FOOTING) {
        return Part.outside;
    } else if (index < parts.length) {
        return parts[index];
    } else if (own.x > 0 && own.y > 0) {
        return courtPart(at);
    } else {
        return Part.outside;
    }
}

Material materialOf(Part part, ref const TowerMake make, ref const TowerMaterials materials) {
    final switch (part) {
        case Part.outside:
        case Part.room:
            return Material.none;
        case Part.footing:
        case Part.stone:
            return make.stone;
        case Part.trim:
            return make.trim;
        case Part.timber:
            return make.timber;
        case Part.roof:
            return make.roof;
        case Part.water:
            return materials.water;
        case Part.chest:
            return materials.chest;
        case Part.lamp:
            return materials.lamp;
    }
}

void layRuns(alias partOf)(Turtle frame, int across, Vec first, ref const TowerMake make, ref const TowerMaterials materials) {
    int left = cast(int) first.x;
    int low = cast(int) first.z;
    Part laidAt(int x, int y, int z) {
        return partOf(Vec(x + left + 0.5, y + left + 0.5, z + low + 0.5));
    }
    void layPart(Part part, Box run) {
        Box laid = boxOf(Span(run.low.x + left, run.high.x + left), Span(run.low.y + left, run.high.y + left), Span(run.low.z + low, run.high.z + low));
        if (part == Part.footing) {
            frame.fill(materialOf(part, make, materials), laid);
        } else {
            frame.paint(materialOf(part, make, materials), laid);
        }
    }
    eachPartRun!(laidAt, layPart)(across, Part.outside);
}

int watchFooting(Turtle post, ref const box.Land land) {
    return box.footingOf(post, land, box.FOUNDATION);
}

void layWatchtower(Turtle post, int lowest, ref const TowerMaterials materials) {
    box.Land land = box.landAround(post);
    int footing = watchFooting(post, land);
    TowerMake make = materials.makes.items[post.probeHash(SitePart.vertex) % materials.makes.count];
    Part partOf(Vec at) {
        return watchtowerPart(at, footing);
    }
    layRuns!partOf(post, WATCH_ACROSS, Vec(-WATCH_ACROSS / 2, 0, lowest), make, materials);
    box.approach(post, land, box.Palette(make.stone, make.timber, make.trim));
}

bool isInWatchtower(Vec at) {
    return at.z >= 0 && at.z < EAVES && watchtowerPart(at, box.FOUNDATION) == Part.room;
}

void layRing(Turtle corner, int lowest, ref const TowerMaterials materials) {
    Quarter quarter = quarterOf(corner, materials);
    Turtle frame = upright(corner);
    Part partOf(Vec at) {
        return ringPart(quarter, at);
    }
    int across = cast(int) RING_EDGE;
    foreach (half; 0 .. 2) {
        layRuns!partOf(frame, across, Vec(0, 0, lowest + half * across), quarter.make, materials);
    }
}

bool isInRing(Turtle corner, Vec at, ref const TowerMaterials materials) {
    Quarter quarter = quarterOf(corner, materials);
    return at.x >= 0 && at.x < RING_EDGE && at.y >= 0 && at.y < RING_EDGE && at.z >= 0 && at.z < LEAST_SPIRE && ringPart(quarter, at) == Part.room;
}
