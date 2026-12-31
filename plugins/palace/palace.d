module plugins.palace.palace;

import base.flags : Flags;
import common.material : Material;
import common.worldgen.site : Box, SitePart, Span;
import plugins.turtle.turtle : Along, FACES_AROUND, FACE_CORNERS,Rows, Turtle, at, boxOf, cornersOf, facesAround, line, lowerOf, middle, roll, upright;

enum size_t MOST_FACES = FACES_AROUND;
enum int FLOOR = -11;
enum int CEILING = 10;
enum int ROOF = 11;
enum int GROUND = 0;
enum int DOOR_TOP = 3;
enum int LANDING = 4;
enum int TREADS = 10;
enum int TREAD_DEPTH = 2;
enum int SUNK_LANDING = 2;
enum Span STAIR_Y = Span(1, 6);
enum Span PILLAR = Span(0, 1);
enum Span DOOR_X = Span(2, 3);
enum Span APRON_X = Span(1, 4);
enum int APRON_DEPTH = 6;
enum int APRON_CLEAR = 8;
enum int MERLON_EVERY = 2;
enum int MERLON = 2;
enum int DOME_RADIUS = 9;
enum Span WINDOW_Z = Span(2, 7);
enum int WINDOW_EVERY = 4;
enum Span LAMP_Z = Span(6, 8);
enum int LAMP = 6;
enum int BASIN = 8;
enum int JET_TOP = -6;
enum double STAIR_ODDS = 0.3;
enum ulong STAIR_SALT = 0x2545F491;

struct Materials {
    Material stone;
    Material floor;
    Material tread;
    Material window;
    Material ceiling;
    Material rod;
    Material lamp;
    Material carpet;
    Material water;
    Material lawn;
}

struct FaceHashes {
    ulong[MOST_FACES] items;
    uint count;

    bool contains(ulong hash) const {
        uint index = 0;
        while (index < count && items[index] != hash) {
            index += 1;
        }
        return index < count;
    }
}

struct Footprint {
    FaceHashes hashes;
    Turtle[MOST_FACES] faces;

    void add(Turtle face) {
        ulong hash = face.probeHash(SitePart.face);
        if (!hashes.contains(hash)) {
            hashes.items[hashes.count] = hash;
            faces[hashes.count] = face;
            hashes.count += 1;
        }
    }

    const(Turtle)[] slice() const return {
        return faces[0 .. hashes.count];
    }
}

Footprint footprintOf(Turtle root) {
    Footprint footprint;
    foreach (face; facesAround(root)) {
        footprint.add(face);
    }
    return footprint;
}

bool probeExterior(ref const Footprint footprint, Turtle across) {
    ulong face = across.probeHash(SitePart.face);
    return !footprint.hashes.contains(face);
}

void outerWall(Turtle tower, Along direction, int bottom, ref const Materials materials) {
    int far = tower.column().high;
    tower.paint(materials.stone, line(direction, Span(0, far), Span(bottom, ROOF)));
    int window = 2;
    while (window < far) {
        tower.paint(materials.window, line(direction, Span(window, window + 1), WINDOW_Z));
        window += WINDOW_EVERY;
    }
    int merlon = 0;
    while (merlon <= far) {
        tower.paint(materials.stone, line(direction, at(merlon), Span(ROOF + 1, ROOF + MERLON)));
        merlon += MERLON_EVERY;
    }
}

enum Door : ubyte {
    none,
    here,
    next,
    previous,
}

immutable Along[2] WALLS = [Along.x, Along.y];

Box beside(Along wall, Span along, Span away, Span z) {
    final switch (wall) {
        case Along.x:
            return boxOf(along, away, z);
        case Along.y:
            return boxOf(away, along, z);
    }
}

void upperRoom(Turtle tower, ref const Materials materials) {
    Span whole = Span(0, tower.column().high);
    tower.paint(Material.none, boxOf(whole, whole, Span(GROUND, CEILING - 1)));
    tower.paint(materials.ceiling, boxOf(whole, whole, at(CEILING)));
    tower.paint(materials.stone, boxOf(whole, whole, at(ROOF)));
    tower.paint(materials.floor, boxOf(PILLAR, PILLAR, Span(GROUND, CEILING)));
    tower.paint(materials.rod, boxOf(at(LAMP), at(LAMP), Span(LAMP_Z.high + 1, CEILING - 1)));
    tower.paint(materials.lamp, boxOf(at(LAMP), at(LAMP), LAMP_Z));
}

void lowerRoom(Turtle tower, ref const Materials materials) {
    Span whole = Span(0, tower.column().high);
    tower.paint(Material.none, boxOf(whole, whole, Span(FLOOR + 1, GROUND - 1)));
    tower.paint(materials.floor, boxOf(whole, whole, Span(FLOOR - 1, FLOOR)));
    tower.paint(materials.floor, boxOf(PILLAR, PILLAR, Span(FLOOR, GROUND - 1)));
}

Span treadColumn(int cell, int landing) {
    if (cell < landing) {
        return Span(FLOOR, GROUND - 1);
    } else {
        return Span(FLOOR, GROUND - 2 - (cell - landing) / TREAD_DEPTH);
    }
}

void sunkFlight(Turtle tower, Along wall, Material tread) {
    foreach (cell; STAIR_Y.low .. tower.column().high + 1) {
        tower.paint(tread, beside(wall, at(cell), Span(STAIR_Y.low, lowerOf(cell, STAIR_Y.high)), treadColumn(cell, SUNK_LANDING)));
    }
}

void sunkFoot(Turtle tower, Along wall, Material tread) {
    int cells = tower.column().high + 1;
    foreach (cell; cells .. SUNK_LANDING + (TREADS - 1) * TREAD_DEPTH) {
        tower.paint(tread, beside(wall, at(2 * cells - 1 - cell), STAIR_Y, treadColumn(cell, SUNK_LANDING)));
    }
}

enum Hall : ubyte {
    middle,
    around,
}

struct Standing {
    Hall hall;
    Flags!Along outer;
    Door door;
    int land;
}

void upperQuarter(Turtle corner, Standing standing, ref const Materials materials) {
    Turtle tower = upright(corner);
    int land = standing.land;
    upperRoom(tower, materials);
    foreach (wall; WALLS) {
        if (standing.outer.has(wall)) {
            outerWall(tower, wall, GROUND, materials);
        }
    }
    if (standing.hall == Hall.middle) {
        dome(corner, materials);
    }
    final switch (standing.door) {
        case Door.none:
        case Door.next:
        case Door.previous:
            break;
        case Door.here:
            foreach (wall; WALLS) {
                if (standing.outer.has(wall)) {
                    tower.paint(Material.none, beside(wall, DOOR_X, at(0), Span(GROUND, GROUND + DOOR_TOP)));
                    foreach (away; 1 .. APRON_DEPTH + 1) {
                        int level = GROUND + lowerOf(away - 1, land);
                        tower.paint(Material.none, beside(wall, APRON_X, at(-away), Span(level, level + APRON_CLEAR)));
                    }
                }
            }
            break;
    }
}

void lowerQuarter(Turtle corner, Standing standing, ref const Materials materials) {
    Turtle tower = upright(corner);
    lowerRoom(tower, materials);
    foreach (wall; WALLS) {
        if (standing.outer.has(wall)) {
            tower.paint(materials.stone, line(wall, Span(0, tower.column().high), Span(FLOOR - 1, GROUND - 1)));
        }
    }
    if (standing.hall == Hall.middle) {
        centerPiece(corner, materials);
    }
    final switch (standing.door) {
        case Door.none:
            break;
        case Door.here:
            foreach (wall; WALLS) {
                sunkFlight(tower, wall, materials.tread);
                if (standing.outer.has(wall)) {
                    tower.paint(materials.tread, beside(wall, APRON_X, Span(-APRON_DEPTH, -1), at(GROUND - 1)));
                }
            }
            break;
        case Door.next:
            sunkFoot(tower, Along.x, materials.tread);
            break;
        case Door.previous:
            sunkFoot(tower, Along.y, materials.tread);
            break;
    }
}

void dome(Turtle corner, ref const Materials materials) {
    Turtle tower = upright(corner);
    int far = tower.column().high;
    double center = far + 1;
    foreach (rise; 1 .. DOME_RADIUS + 1) {
        double height = rise - 0.5;
        double reach = DOME_RADIUS * DOME_RADIUS - height * height;
        Rows rows;
        foreach (y; 0 .. far + 1) {
            foreach (x; 0 .. far + 1) {
                double across = center - (x + 0.5);
                double along = center - (y + 0.5);
                if (across * across + along * along < reach) {
                    rows.add(x, y);
                }
            }
        }
        tower.paintRows(materials.stone, rows, at(ROOF + rise));
    }
    tower.paint(materials.lamp, boxOf(at(far), at(far), at(ROOF + DOME_RADIUS + 1)));
}

void hall(Turtle corner, ref const Footprint footprint, ref const Materials materials) {
    Turtle tower = upright(corner);
    lowerRoom(tower, materials);
    upperRoom(tower, materials);
    bool outerX = probeExterior(footprint, corner.left());
    if (outerX) {
        outerWall(tower, Along.x, FLOOR - 1, materials);
    }
    bool outerY = probeExterior(footprint, corner.right());
    if (outerY) {
        outerWall(tower, Along.y, FLOOR - 1, materials);
    }
}

void centerPiece(Turtle corner, ref const Materials materials) {
    Turtle tower = upright(corner);
    int far = tower.column().high;
    tower.paint(materials.carpet, boxOf(Span(2, BASIN - 1), Span(2, BASIN - 1), at(FLOOR)));
    tower.paint(materials.floor, boxOf(Span(BASIN, far), Span(BASIN, far), at(FLOOR + 1)));
    tower.paint(materials.water, boxOf(Span(BASIN + 1, far), Span(BASIN + 1, far), at(FLOOR + 1)));
    tower.paint(materials.water, boxOf(at(far), at(far), Span(FLOOR + 2, JET_TOP)));
}

struct Run {
    Turtle near;
    Turtle far;
}

Turtle frameAt(ref const Run run, int cell) {
    if (cell <= run.near.column().high) {
        return run.near;
    } else {
        return run.far;
    }
}

int alongIn(ref const Run run, int cell) {
    int span = run.near.column().high + 1;
    if (cell < span) {
        return cell;
    } else {
        return cell - 2 * span;
    }
}

void grandStair(ref const Run run, Material tread) {
    run.near.paint(Material.none, boxOf(DOOR_X, at(0), Span(GROUND, GROUND + DOOR_TOP)));
    foreach (cell; 0 .. LANDING + (TREADS - 1) * TREAD_DEPTH) {
        frameAt(run, cell).paint(tread, boxOf(at(alongIn(run, cell)), STAIR_Y, treadColumn(cell, LANDING)));
    }
}

void stairRoute(ref const Run run) {
    float lane = middle(STAIR_Y);
    int floorCell = LANDING + (TREADS - 1) * TREAD_DEPTH;
    run.far.stop(alongIn(run, floorCell) + 0.5f, STAIR_Y.high + 3.5f, FLOOR + 1);
    run.far.stop(alongIn(run, floorCell) + 0.5f, lane, FLOOR + 1);
    foreach_reverse (step; 1 .. TREADS) {
        int cell = LANDING + (step - 1) * TREAD_DEPTH + 1;
        frameAt(run, cell).stop(alongIn(run, cell), lane, GROUND - step);
    }
    float door = middle(DOOR_X);
    run.near.stop(door, lane, GROUND);
    run.near.stop(door, 0.5f, GROUND);
    run.near.stop(door, -2.5f, GROUND);
}

struct Halls {
    Run entranceRun;
    Footprint footprint;
}

struct FlightsLaid {
    uint edges;

    void add(size_t edge) {
        edges |= 1u << edge;
    }

    bool isBeside(size_t edge) const {
        uint beside = (1u << (edge + 1) % FACE_CORNERS) | (1u << (edge + FACE_CORNERS - 1) % FACE_CORNERS);
        return (edges & beside) != 0;
    }
}

Halls halls(Turtle root, ref const Materials materials) {
    Footprint footprint = footprintOf(root);
    Run entranceRun;
    uint stairs = 0;
    foreach (face; footprint.slice()) {
        foreach (corner; cornersOf(face)) {
            hall(corner, footprint, materials);
            ulong hash = face.probeHash(SitePart.face);
            if (hash == footprint.hashes.items[0]) {
                centerPiece(corner, materials);
                dome(corner, materials);
            }
        }
    }
    foreach (face; footprint.slice()) {
        FlightsLaid laid;
        foreach (edge, corner; cornersOf(face)) {
            bool exterior = probeExterior(footprint, corner.left());
            if (exterior && !laid.isBeside(edge)) {
                double rolled = roll(corner.probeHash(SitePart.edge), STAIR_SALT);
                if (stairs == 0 || rolled < STAIR_ODDS) {
                    laid.add(edge);
                    Run run = Run(upright(corner), upright(corner.forward(1)));
                    grandStair(run, materials.tread);
                    if (stairs == 0) {
                        stairRoute(run);
                        entranceRun = run;
                    }
                    stairs += 1;
                }
            }
        }
    }
    return Halls(entranceRun, footprint);
}
