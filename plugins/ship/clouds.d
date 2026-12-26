module plugins.ship.clouds;

import core.stdc.math : floor;
import contract.material : Material;
import contract.site : Limb, SitePart;
import plugins.turtle.patch : Aimed, Crossing, Lifter, Patch, aimedAt, eachContour, patchOf;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, between, cornersOf, mixed, strongestNear, unitOf;

enum ulong WEATHER_SALT = 0x5745_4154;
enum ulong COVER_SALT = 0x434F_5652;
enum ulong PUFF_SALT = 0x5055_4646;
enum ulong STREAK_SALT = 0x5354_5245;
enum ulong STREAK_REACH_SALT = 0x5354_5242;
enum ulong FLECK_SALT = 0x464C_4543;
enum ulong STORM_SALT = 0x5354_4F52;
enum double STORM_ODDS = 0.3;
enum uint ALONG_QUARTER = 3;
enum double LOW_LAYER = 36;
enum double FLECK_LAYER = 58;
enum double STREAK_LAYER = 72;
enum double SWELL = 2.5;
enum double STREAK_LEVEL = 0.15;
enum double STREAK_FROM = 0.1;
enum double STREAK_THIN = 1.2;
enum double STREAK_WIDE = 1.6;
enum double FLECKS = 0.12;
enum double STORM_FOOT = 32;
enum double STORM_STEP = 7;
enum uint STORM_STEPS = 6;
enum double STORM_WIDE = 15;
enum double STORM_NARROWS = 1.2;
enum double ANVIL_WIDE = 27;
enum double ANVIL_TALL = 5;

enum Weather : ubyte {
    deck,
    billows,
    heaps,
    streets,
    rings,
    jumble,
    storm,
}

struct Puff {
    double radius = 0;
    double height = 0;
    double lift = 0;
    Bottom bottom;
}

enum Bottom : ubyte {
    smooth,
    billowing,
}

double foldedShare(double value, double folds) {
    double turns = value * folds;
    return turns - floor(turns);
}

Puff puffOf(Weather weather, double cover, double rolled, double swell) {
    Puff made;
    made.lift = SWELL * swell;
    final switch (weather) {
        case Weather.deck:
            if (cover > -0.7) {
                made.radius = 10;
                made.height = 3 + swell;
            }
            break;
        case Weather.billows:
            if (cover > -0.45) {
                made.radius = 6 + 3 * rolled;
                made.bottom = Bottom.billowing;
            }
            break;
        case Weather.heaps:
            if (cover > 0) {
                made.radius = 5 + 8 * cover;
                made.height = 4 + 10 * cover;
            }
            break;
        case Weather.streets:
            if (foldedShare(cover, 2) < 0.5) {
                made.radius = 8;
                made.height = 5 + 3 * rolled;
            }
            break;
        case Weather.rings:
            if (foldedShare(cover, 3) < 0.4) {
                made.radius = 6;
                made.bottom = Bottom.billowing;
            }
            break;
        case Weather.jumble:
            if (rolled > 0.4) {
                made.radius = 3 + 8 * (rolled - 0.4);
                made.height = 3 + 9 * (rolled - 0.4);
                made.lift = 12 * swell;
            }
            break;
        case Weather.storm:
            if (cover > -0.3) {
                made.radius = 9;
                made.height = 5 + 4 * rolled;
            }
            break;
    }
    return made;
}

void clouds(Turtle face, Material cloud) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    int cells = face.edgeCells() / 2;
    ulong own = face.probeHash(SitePart.face);
    Weather weather = cast(Weather)(mixed(strongestNear(face), WEATHER_SALT) % (Weather.max + 1));
    foreach (index; 0 .. FACE_CORNERS) {
        Lifter lifter = Lifter.over(corners[index]);
        ulong spot = own ^ corners[index].probeHash(SitePart.vertex);
        Patch cover = patchOf(corners, index, COVER_SALT);
        Patch swell = patchOf(corners, index, PUFF_SALT);
        lowClouds(lifter, weather, cover, swell, spot, cells, cloud);
        streaks(lifter, patchOf(corners, index, STREAK_SALT), patchOf(corners, index, STREAK_REACH_SALT), cells, cloud);
    }
    if (weather == Weather.storm && unitOf(own, STORM_SALT) < STORM_ODDS) {
        stormHead(Lifter.over(corners[0]), cells, own, cloud);
    }
}

void lowClouds(ref const Lifter lifter, Weather weather, ref const Patch cover, ref const Patch swell, ulong spot, int cells, Material cloud) {
    double step = cast(double) cells / ALONG_QUARTER;
    foreach (column; 0 .. ALONG_QUARTER) {
        foreach (row; 0 .. ALONG_QUARTER) {
            double x = (column + 0.5) * step;
            double y = (row + 0.5) * step;
            ulong here = mixed(spot, PUFF_SALT + column * ALONG_QUARTER + row);
            double rolled = unitOf(here, COVER_SALT);
            Puff puff = puffOf(weather, cover.atCell(x, y, cells), rolled, swell.atCell(x, y, cells));
            if (puff.radius > 0) {
                final switch (puff.bottom) {
                    case Bottom.smooth:
                        lifter.lifted(x, y, LOW_LAYER + puff.lift).dome(cloud, puff.radius, puff.height, Limb.filled);
                        break;
                    case Bottom.billowing:
                        lifter.lifted(x, y, LOW_LAYER + puff.lift).limbFilled(cloud, 0, puff.radius, puff.radius);
                        break;
                }
            }
            if (unitOf(here, FLECK_SALT) < FLECKS) {
                double radius = between(here, FLECK_SALT + 1, 3, 6);
                lifter.lifted(x, y, FLECK_LAYER + puff.lift).dome(cloud, radius, radius / 2, Limb.filled);
            }
        }
    }
}

void streaks(ref const Lifter lifter, Patch line, Patch reach, int cells, Material cloud) {
    void draw(Crossing from, Crossing to) {
        double strength = reach.atCell((from.x + to.x) / 2, (from.y + to.y) / 2, cells) - STREAK_FROM;
        if (strength > 0) {
            Aimed run = aimedAt(lifter.leveled(from.x, from.y, STREAK_LAYER), lifter.leveled(to.x, to.y, STREAK_LAYER), lifter.cell);
            double radius = STREAK_THIN + STREAK_WIDE * strength;
            run.pen.limbFilled(cloud, run.cells, radius, radius);
        }
    }
    eachContour!draw(line, STREAK_LEVEL, cells);
}

void stormHead(Lifter lifter, int cells, ulong own, Material cloud) {
    foreach (step; 0 .. STORM_STEPS) {
        double radius = STORM_WIDE - STORM_NARROWS * step + 3 * unitOf(own, STORM_SALT + 2 + step);
        double aside = 2 * unitOf(own, STORM_SALT + 9 + step);
        lifter.lifted(cells - aside, cells, STORM_FOOT + STORM_STEP * step).limbFilled(cloud, 0, radius, radius);
    }
    lifter.lifted(cells, cells, STORM_FOOT + STORM_STEP * STORM_STEPS).dome(cloud, ANVIL_WIDE, ANVIL_TALL, Limb.filled);
}
