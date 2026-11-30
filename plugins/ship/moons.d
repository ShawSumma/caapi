module plugins.ship.moons;

import core.stdc.math : ceil, floor;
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
enum double TOWER_ODDS = 0.08;
enum int LEAST_SPIRE = 10;
enum uint SPIRE_CHOICES = 21;
enum int SPIRE_HALF = 2;
enum int TOWER_INSET = 3;
enum int STORY = 4;
enum int LEAST_STORIES = 10;
enum uint STORY_CHOICES = 13;
enum int DOOR_HEIGHT = 3;
enum Span DOOR_ALONG = Span(6, 7);

struct Moon {
}

struct Lows {
    double lowest;
    double highest;
}

bool isFootAt(Turtle corner, ref const Risen risen) {
    return risen.hasRisen && corner.probeHash(SitePart.vertex) == Turtle(corner.api, risen.foot).probeHash(SitePart.vertex);
}

bool isFootFace(Turtle face, ref const Risen risen) {
    foreach (corner; cornersOf(face)) {
        if (isFootAt(corner, risen)) {
            return true;
        }
    }
    return false;
}

Lows reliefsOf(Turtle face) {
    Lows found = Lows(double.infinity, -double.infinity);
    foreach (corner; cornersOf(face)) {
        double relief = corner.probeRelief();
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

bool isDry(Lows reliefs) {
    return reliefs.lowest > 0;
}

void monuSteps(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    foreach (corner; cornersOf(face)) {
        if (isDry(reliefs) && !isFootAt(corner, risen)) {
            Turtle quarter = upright(corner);
            int far = quarter.column().high;
            int top = steppedAbove(corner.probeRelief());
            uint tiers = cast(uint)(mixed(corner.probeHash(SitePart.vertex) ^ face.probeHash(SitePart.face), TIER_SALT) % TERRACE_TIERS);
            foreach (tier; 0 .. tiers + 1) {
                int inset = cast(int) tier * far / cast(int) TERRACE_TIERS;
                quarter.fill(materials.monuStep, bay(inset, far, Span(low, top + cast(int) tier * TERRACE_STEP - 1)));
            }
        }
    }
}

void spire(Turtle quarter, int low, int base, int tall) {
    int middle = quarter.column().high / 2;
    quarter.fill(materials.ochreSpire, boxOf(Span(middle - SPIRE_HALF, middle + SPIRE_HALF), Span(middle - SPIRE_HALF, middle + SPIRE_HALF), Span(low, base + tall / 2)));
    quarter.fill(materials.ochreSpire, boxOf(Span(middle - SPIRE_HALF + 1, middle + SPIRE_HALF - 1), Span(middle - SPIRE_HALF + 1, middle + SPIRE_HALF - 1), Span(base + tall / 2 + 1, base + tall)));
}

void towerQuarter(Turtle quarter, int low, int floorLevel, int stories) {
    int far = quarter.column().high;
    int roof = floorLevel + stories * STORY;
    Span rise = Span(floorLevel + 1, roof);
    quarter.fill(materials.deck, bay(TOWER_INSET, far, Span(low, floorLevel)));
    quarter.paint(materials.metal, bay(TOWER_INSET, far, rise));
    quarter.paint(materials.window, boxOf(Span(TOWER_INSET, TOWER_INSET), Span(TOWER_INSET + 1, far), rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 1));
    quarter.paint(materials.window, boxOf(Span(TOWER_INSET + 1, far), Span(TOWER_INSET, TOWER_INSET), rise), Rhythm(STORY, (floorLevel + 2) % STORY, STORY - 1));
    quarter.paint(Material.none, bay(TOWER_INSET + 1, far, rise));
    quarter.paint(materials.deck, bay(TOWER_INSET + 1, far, rise), Rhythm(STORY, floorLevel % STORY, 1));
    quarter.paint(materials.lamp, boxOf(Span(TOWER_INSET + 1, TOWER_INSET + 1), Span(TOWER_INSET + 1, far), rise), Rhythm(STORY, (floorLevel + STORY - 1) % STORY, 1));
    quarter.paint(materials.metal, bay(TOWER_INSET, far, Span(roof, roof)));
    quarter.paint(materials.lamp, bay(far - 1, far, Span(roof + 1, roof + 1)));
    quarter.paint(Material.none, boxOf(Span(TOWER_INSET, TOWER_INSET), DOOR_ALONG, Span(floorLevel + 1, floorLevel + DOOR_HEIGHT)));
}

void ochreHeights(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    if (isDry(reliefs) && roll(hash, TOWER_SALT) < TOWER_ODDS && !isFootFace(face, risen)) {
        int floorLevel = cast(int) ceil(reliefs.highest);
        int stories = LEAST_STORIES + cast(int)(mixed(hash, TOWER_TALL_SALT) % STORY_CHOICES);
        foreach (corner; cornersOf(face)) {
            towerQuarter(upright(corner), low, floorLevel, stories);
        }
    } else if (isDry(reliefs)) {
        foreach (corner; cornersOf(face)) {
            ulong spot = corner.probeHash(SitePart.vertex) ^ hash;
            if (!isFootAt(corner, risen) && roll(spot, SPIRE_SALT) < SPIRE_ODDS) {
                int tall = LEAST_SPIRE + cast(int)(mixed(spot, SPIRE_TALL_SALT) % SPIRE_CHOICES);
                spire(upright(corner), low, cast(int) ceil(corner.probeRelief()), tall);
            }
        }
    }
}
