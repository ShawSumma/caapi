module plugins.ship.moons;

import core.stdc.math : ceil, floor, sqrt;
import plugins.api.api : Api, Box, Material, Rhythm, Risen, Site, SitePart, Span;
import plugins.ship.materials : materials;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, boxOf, cornersOf, higherOf, lowerOf, mixed, roll, upright;

enum int TERRACE_STEP = 3;
enum uint TERRACE_TIERS = 3;
enum int FOOTING = 2 * TERRACE_STEP;
enum ulong TIER_SALT = 0x5449_4552;
enum ulong SPIRE_SALT = 0x5350_4952;
enum ulong SPIRE_TALL_SALT = 0x5441_4C4C;
enum ulong TOWER_SALT = 0x544F_5752;
enum ulong TOWER_TALL_SALT = 0x5354_4F52;
enum double SPIRE_ODDS = 0.35;
enum double TOWER_ODDS = 0.02;
enum int LEAST_SPIRE = 10;
enum uint SPIRE_CHOICES = 21;
enum int SPIRE_HALF = 2;
enum int TOWER_INSET = 3;
enum int STORY = 4;
enum int LEAST_STORIES = 6;
enum uint STORY_CHOICES = 6;
enum int DOOR_HEIGHT = 3;
enum int HATCH_LENGTH = 3;

struct Moon {
}

struct Lows {
    double lowest;
    double highest;
}

bool isFootAt(Turtle corner, ref const Risen risen) {
    return risen.hasRisen && corner.probeHash(SitePart.vertex) == Turtle(corner.api, risen.foot).probeHash(SitePart.vertex);
}

double reliefCellsAt(Turtle corner) {
    return corner.probeRelief() * corner.edgeCells();
}

Lows reliefsOf(Turtle face) {
    Lows found = Lows(double.infinity, -double.infinity);
    foreach (corner; cornersOf(face)) {
        double relief = reliefCellsAt(corner);
        found.lowest = lowerOf(found.lowest, relief);
        found.highest = higherOf(found.highest, relief);
    }
    return found;
}

Box bay(int low, int far, Span z) {
    return boxOf(Span(low, far), Span(low, far), z);
}

int steppedAbove(double relief) {
    return cast(int) ceil(relief / TERRACE_STEP) * TERRACE_STEP;
}

enum ulong RING_SALT = 0x5249_4E47;
enum double RING_ODDS = 0.35;
enum int LEAST_RING_LIFT = 30;
enum uint RING_LIFT_CHOICES = 3;
enum int RING_LIFT_STEP = 6;
enum int LEAST_RING_RADIUS = 8;
enum int RING_THICKNESS = 2;

void ring(Turtle corner) {
    ulong hash = corner.probeHash(SitePart.vertex);
    if (roll(hash, RING_SALT) < RING_ODDS) {
        Turtle quarter = upright(corner);
        int far = quarter.column().high;
        int lift = LEAST_RING_LIFT + RING_LIFT_STEP * cast(int)(mixed(hash, RING_SALT + 1) % RING_LIFT_CHOICES);
        int height = cast(int) ceil(higherOf(reliefCellsAt(corner), 0.0)) + lift;
        double radius = LEAST_RING_RADIUS + cast(double)(mixed(hash, RING_SALT + 2) % cast(ulong)(far - LEAST_RING_RADIUS)) + 0.5;
        foreach (x; 0 .. far + 1) {
            foreach (y; 0 .. far + 1) {
                double across = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
                if (across >= radius - 0.5 && across < radius + 0.5) {
                    quarter.fill(materials.ringIce, boxOf(Span(x, x), Span(y, y), Span(height, height + RING_THICKNESS - 1)));
                }
            }
        }
    }
}

void rings(Turtle face) {
    foreach (corner; cornersOf(face)) {
        ring(corner);
    }
}

bool isDry(Lows reliefs) {
    return reliefs.lowest > 0;
}

void monuSteps(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    rings(face);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    foreach (corner; cornersOf(face)) {
        if (isDry(reliefs) && !isFootAt(corner, risen)) {
            Turtle quarter = upright(corner);
            int far = quarter.column().high;
            int top = steppedAbove(reliefCellsAt(corner));
            uint tiers = cast(uint)(mixed(corner.probeHash(SitePart.vertex) ^ face.probeHash(SitePart.face), TIER_SALT) % TERRACE_TIERS);
            foreach (tier; 0 .. tiers + 1) {
                int inset = cast(int) tier * far / cast(int) TERRACE_TIERS;
                quarter.fill(materials.monuStep, bay(inset, far, Span(low, top + cast(int) tier * TERRACE_STEP - 1)));
            }
        }
    }
}

enum ulong VENT_SALT = 0x5645_4E54;
enum ulong VENT_TALL_SALT = 0x5654_414C;
enum ulong VENT_LIVE_SALT = 0x564C_4956;
enum double VENT_ODDS = 0.3;
enum double LIVE_VENT_ODDS = 0.5;
enum int LEAST_VENT = 4;
enum uint VENT_CHOICES = 9;
enum double VENT_SLOPE = 1.5;
enum double VENT_THROAT = 1.5;
enum ulong BLOOM_SALT = 0x424C_4F4D;
enum double BLOOM_ODDS = 0.15;

void vent(Turtle corner, int low) {
    ulong hash = corner.probeHash(SitePart.vertex);
    Turtle quarter = upright(corner);
    int far = quarter.column().high;
    int base = cast(int) ceil(reliefCellsAt(corner));
    int tall = LEAST_VENT + cast(int)(mixed(hash, VENT_TALL_SALT) % VENT_CHOICES);
    bool live = roll(hash, VENT_LIVE_SALT) < LIVE_VENT_ODDS;
    foreach (x; 0 .. far + 1) {
        foreach (y; 0 .. far + 1) {
            double across = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
            int top = base + cast(int) floor(tall - across / VENT_SLOPE);
            if (top >= base) {
                quarter.fill(materials.sulfurCrust, boxOf(Span(x, x), Span(y, y), Span(low, top)));
                if (across < VENT_THROAT && live) {
                    quarter.paint(materials.ventFire, boxOf(Span(x, x), Span(y, y), Span(top - 1, top)));
                } else if (across < VENT_THROAT) {
                    quarter.paint(Material.none, boxOf(Span(x, x), Span(y, y), Span(top - 1, top)));
                } else if (roll(mixed(hash, cast(ulong)(x * (far + 1) + y)), BLOOM_SALT) < BLOOM_ODDS) {
                    quarter.fill(materials.ventBloom, boxOf(Span(x, x), Span(y, y), Span(top + 1, top + 1)));
                }
            }
        }
    }
}

void toxicVents(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    if (isDry(reliefs)) {
        foreach (corner; cornersOf(face)) {
            if (!isFootAt(corner, risen) && roll(corner.probeHash(SitePart.vertex) ^ face.probeHash(SitePart.face), VENT_SALT) < VENT_ODDS) {
                vent(corner, low);
            }
        }
    }
}

void spire(Turtle quarter, int low, int base, int tall) {
    int middle = quarter.column().high / 2;
    quarter.fill(materials.ochreSpire, boxOf(Span(middle - SPIRE_HALF, middle + SPIRE_HALF), Span(middle - SPIRE_HALF, middle + SPIRE_HALF), Span(low, base + tall / 2)));
    quarter.fill(materials.ochreSpire, boxOf(Span(middle - SPIRE_HALF + 1, middle + SPIRE_HALF - 1), Span(middle - SPIRE_HALF + 1, middle + SPIRE_HALF - 1), Span(base + tall / 2 + 1, base + tall)));
}

struct Tread {
    int x;
    int y;
}

struct Ring {
    int low;
    int high;

    int length() const {
        return 4 * (high - low);
    }

    Tread at(int index) const {
        int side = high - low;
        int along = index % length();
        if (along < side) {
            return Tread(low + along, low);
        } else if (along < 2 * side) {
            return Tread(high, low + along - side);
        } else if (along < 3 * side) {
            return Tread(high - (along - 2 * side), high);
        } else {
            return Tread(low, high - (along - 3 * side));
        }
    }
}

void tower(Turtle quarter, int low, int floorLevel, int stories) {
    int far = quarter.column().high;
    int near = TOWER_INSET;
    int edge = far - TOWER_INSET;
    int roof = floorLevel + stories * STORY;
    Span rise = Span(floorLevel + 1, roof);
    Span inside = Span(near + 1, edge - 1);
    Span across = Span(near, edge);
    quarter.fill(materials.deck, boxOf(across, across, Span(low, floorLevel)));
    quarter.paint(materials.metal, boxOf(across, across, rise));
    quarter.paint(materials.window, boxOf(Span(near, near), inside, rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 2));
    quarter.paint(materials.window, boxOf(Span(edge, edge), inside, rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 2));
    quarter.paint(materials.window, boxOf(inside, Span(near, near), rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 2));
    quarter.paint(materials.window, boxOf(inside, Span(edge, edge), rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 2));
    quarter.paint(Material.none, boxOf(inside, inside, rise));
    quarter.paint(materials.deck, boxOf(inside, inside, Span(floorLevel, floorLevel)));
    quarter.paint(materials.metal, boxOf(across, across, Span(roof, roof)));
    Ring stair = Ring(near + 1, edge - 1);
    foreach (step; 0 .. roof - floorLevel) {
        Tread tread = stair.at(step);
        quarter.paint(materials.deck, boxOf(Span(tread.x, tread.x), Span(tread.y, tread.y), Span(floorLevel + 1 + step, floorLevel + 1 + step)));
    }
    foreach (hatch; roof - floorLevel - 1 - HATCH_LENGTH .. roof - floorLevel - 1) {
        Tread open = stair.at(hatch);
        quarter.paint(Material.none, boxOf(Span(open.x, open.x), Span(open.y, open.y), Span(roof, roof)));
    }
    int middle = (near + edge) / 2;
    quarter.paint(materials.lamp, boxOf(Span(middle, middle), Span(middle, middle), Span(roof - 1, roof - 1)));
    quarter.paint(materials.kickFrame, boxOf(Span(middle, middle), Span(middle, middle), Span(roof + 1, roof + 1)));
    quarter.paint(Material.none, boxOf(Span(near, near), Span(middle - 1, middle), Span(floorLevel + 1, floorLevel + DOOR_HEIGHT)));
}

void ochreHeights(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    rings(face);
    ulong hash = face.probeHash(SitePart.face);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    foreach (corner; cornersOf(face)) {
        ulong spot = corner.probeHash(SitePart.vertex) ^ hash;
        if (!isFootAt(corner, risen) && roll(spot, TOWER_SALT) < TOWER_ODDS) {
            int stories = LEAST_STORIES + cast(int)(mixed(spot, TOWER_TALL_SALT) % STORY_CHOICES);
            tower(upright(corner), low, cast(int) ceil(higherOf(reliefCellsAt(corner), 0.0)), stories);
        } else if (isDry(reliefs) && !isFootAt(corner, risen) && roll(spot, SPIRE_SALT) < SPIRE_ODDS) {
            int tall = LEAST_SPIRE + cast(int)(mixed(spot, SPIRE_TALL_SALT) % SPIRE_CHOICES);
            spire(upright(corner), low, cast(int) ceil(reliefCellsAt(corner)), tall);
        }
    }
}
