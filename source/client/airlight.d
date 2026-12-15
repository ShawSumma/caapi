module client.airlight;

import core.stdc.math : acos, acosh, asinh, cos, cosh, exp, fabs, log, logf, pow, sin, sinh, sqrt;
import base.maybe : Maybe;
import base.numbers : PI, clamped, higherOf, lowerOf;
import client.world : LocalWorld;
import common.color : srgbToLinear;
import common.look : Color, Look, UpperAir;
import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR;
import common.worldgen.horospheres : ChunkPoint, Grounds, HorosphereId, ROOT, chunkPointOf, ensureGrounds;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.plane : Plane;
import common.worldgen.shell : WorldShell;
import geometry.lorentz : Motion, Point, Vec4;
import client.meshing : Mesher;
import common.graph : Graph;
import common.node : Chunk, ChunkSlot, ChunkState, Occupancy;
import common.position : Position;

enum uint MOST_LIT_AIRS = 4;
enum uint FACING_SAMPLES = 8;
enum uint ELEVATION_STEPS = 64;
enum uint MOST_CROSSINGS = 4;
enum uint AIR_LEVELS = 12;
enum float MESOPIC_SHARE = 0.5f;
enum float DARK_COLOUR_KEPT = 0.5f;
enum uint SURFACE_LEVEL = 2;

enum AirSide : ubyte {
    everywhere,
    above,
}

enum AirShape : ubyte {
    plane,
    shell,
}

enum uint SHAPE_CODE = 2;

struct LitAir {
    Vec4!double normal;
    double floor = 0;
    double bottom = 0;
    double top = 0;
    double clearing = 0;
    double[3] emission = 0;
    AirSide side;
    AirShape shape;
    HorosphereId ground;
}

struct LitAirs {
    LitAir[MOST_LIT_AIRS] airs;
    Vec4!double eye;
    uint count;
    uint turnedAway;
}

enum uint TABLE_SAMPLES = FACING_SAMPLES * AIR_LEVELS;

struct AirUniforms {
    float[4][MOST_LIT_AIRS] normals = 0;
    float[4][MOST_LIT_AIRS] glows = 0;
    float[4][MOST_LIT_AIRS] bounds = 0;
    float[4][TABLE_SAMPLES * MOST_LIT_AIRS] facing = 0;
    float[4] white = [1, 1, 1, 0];
    float[4] haze = 0;
    uint count;
    float lightFloor = LIGHT_FLOOR;
}

struct AirTables {
    LitAir[MOST_LIT_AIRS] airs;
    float[4][TABLE_SAMPLES][MOST_LIT_AIRS] facing = 0;
    uint count;

    void settle(ref const LitAirs lit) {
        foreach (index, ref air; lit.airs[0 .. lit.count]) {
            if (index >= count || !isSameTable(airs[index], air)) {
                airs[index] = air;
                facing[index] = tableOf(air);
            }
        }
        count = lit.count;
    }
}

bool isSameTable(ref const LitAir a, ref const LitAir b) {
    return a.bottom == b.bottom && a.top == b.top && a.clearing == b.clearing && a.emission[0] == b.emission[0] && a.emission[1] == b.emission[1] && a.emission[2] == b.emission[2] && a.side == b.side && a.shape == b.shape && a.floor == b.floor;
}

double levelOf(AirShape shape, double over) {
    final switch (shape) {
        case AirShape.plane:
            return asinh(over);
        case AirShape.shell:
            return -acosh(higherOf(-over, 1.0));
    }
}

struct AirLevels {
    double surface = 0;
    double low = 0;
    double step = 0;
}

AirLevels levelsOf(ref const LitAir air) {
    double surface = air.floor;
    double high = 2 * levelOf(air.shape, air.top) - levelOf(air.shape, air.bottom);
    double step = (high - surface) / (AIR_LEVELS - 1 - SURFACE_LEVEL);
    return AirLevels(surface, surface - SURFACE_LEVEL * step, step);
}

Vec4!double planeNormal(float upX, float upY, float upZ, float height) {
    double grow = cosh(height);
    return Vec4!double([upX * grow, upY * grow, upZ * grow, -sinh(height)]);
}

void addAir(ref LitAirs lit, UpperAir air, Vec4!double normal, double floor, double bottom, double top, AirSide side, AirShape shape, HorosphereId ground) {
    LitAir made;
    made.ground = ground;
    made.shape = shape;
    made.normal = normal;
    made.floor = floor;
    made.bottom = bottom;
    made.top = top;
    made.clearing = air.clearing;
    made.emission = [srgbToLinear(air.glow.red) * air.brightness, srgbToLinear(air.glow.green) * air.brightness, srgbToLinear(air.glow.blue) * air.brightness];
    made.side = side;
    if (lit.count < MOST_LIT_AIRS) {
        lit.airs[lit.count] = made;
        lit.count += 1;
    } else {
        uint farthest = 1;
        foreach (index; 2 .. MOST_LIT_AIRS) {
            if (isNearer(lit.airs[farthest], lit.airs[index], lit.eye)) {
                farthest = index;
            }
        }
        if (isNearer(made, lit.airs[farthest], lit.eye)) {
            lit.airs[farthest] = made;
        }
        lit.turnedAway += 1;
    }
}

bool isNearer(ref const LitAir a, ref const LitAir b, Vec4!double eye) {
    double first = fabs(a.normal.minkowski(eye));
    double second = fabs(b.normal.minkowski(eye));
    return first < second || (first == second && a.ground.bits < b.ground.bits);
}

void sortGrounds(ref LitAirs lit) {
    foreach (index; 2 .. lit.count) {
        uint at = index;
        while (at > 1 && lit.airs[at - 1].ground.bits > lit.airs[at].ground.bits) {
            LitAir moved = lit.airs[at - 1];
            lit.airs[at - 1] = lit.airs[at];
            lit.airs[at] = moved;
            at -= 1;
        }
    }
}

void addPlaneLook(ref LitAirs lit, ref const Look look, Vec4!double normal, AirSide side, HorosphereId ground) {
    if (look.air.exists) {
        UpperAir air = look.air.value;
        addAir(lit, air, normal, 0, sinh(air.from), sinh(air.from + air.depth), side, AirShape.plane, ground);
    }
}

void addShellLook(ref LitAirs lit, ref const Look look, Vec4!double center, double radius) {
    if (look.air.exists) {
        UpperAir air = look.air.value;
        addAir(lit, air, center, -radius, -cosh(radius - air.from), -cosh(higherOf(radius - air.from - air.depth, 0.0)), AirSide.everywhere, AirShape.shell, ROOT);
    }
}

void addGroundAirs(ref const Graph graph, Grounds grounds, Motion!double toNearby, ref LitAirs lit) {
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (ground.horosphere != ROOT && !graph.horospheres.isUpright(ground.horosphere) && !graph.horospheres.isHanging(ground.horosphere) && !isListed(lit, ground.horosphere)) {
            Vec4!double normal = toNearby * planeNormal(ground.surface.up.x, ground.surface.up.y, ground.surface.up.z, ground.surface.height);
            addPlaneLook(lit, graph.horospheres.kinds.ptr[graph.horospheres.horosphere(ground.horosphere).kind].look, normal, AirSide.above, ground.horosphere);
        }
    }
}

bool isListed(ref const LitAirs lit, HorosphereId ground) {
    bool found = false;
    foreach (ref air; lit.airs[0 .. lit.count]) {
        found = found || air.ground == ground;
    }
    return found;
}

LitAirs litAirsIn(ref LocalWorld world, Position eye, Motion!double toNearby) {
    uint slot = world.graph.slotOf(eye.node).value;
    Grounds grounds = world.graph.view.ensureGrounds(slot);
    return litAirsOf(world.graph, slot, grounds, toNearby, toNearby * (eye.local * Point!float.origin()).v.as!double());
}

LitAirs litAirsOf(ref const Graph graph, uint slot, ref const Grounds grounds, Motion!double toNearby, Vec4!double eye) {
    LitAirs lit;
    lit.eye = eye;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    if (shell.exists) {
        Vec4!double center = toNearby * (graph.ownView.anchorMotionOf(slot).inverse() * Vec4!double.origin());
        addShellLook(lit, graph.structures.blueprint.look, center, shell.radius);
    } else if (graph.nodeAt(slot).hasState) {
        Plane root = graph.stateAt(slot).surface;
        addPlaneLook(lit, graph.structures.blueprint.look, toNearby * planeNormal(root.up.x, root.up.y, root.up.z, root.height), AirSide.everywhere, ROOT);
    }
    addGroundAirs(graph, grounds, toNearby, lit);
    return lit;
}

immutable float[3] LUMA = [0.2126f, 0.7152f, 0.0722f];

float luminanceOf(float[4] light) {
    return LUMA[0] * light[0] + LUMA[1] * light[1] + LUMA[2] * light[2];
}

Maybe!float upShare(ref const LocalWorld world, Position eye, ref Mesher mesher) {
    const(Graph)* graph = &world.graph;
    uint slot = graph.slotOf(eye.node).value;
    ChunkPoint inChunk = chunkPointOf(eye.local * Point!float.origin());
    ChunkSlot chunk = ChunkSlot(slot, inChunk.corner);
    Maybe!float made;
    if (graph.chunks.has(slot) && isKnownAt(graph.chunks.at(chunk))) {
        Vec4!double point = mesher.toCorners[inChunk.corner] * (eye.local * Point!float.origin()).v.as!double();
        made = Maybe!float.of(cast(float) mesher.skyUp(*graph, chunk, point * (1 / sqrt(-point.minkowski(point)))));
    }
    return made;
}

float lightAtEye(ref const LitAirs lit, ref const AirUniforms airs, Vec4!double eye, float open) {
    return open * skyAt(lit, airs, eye, 0) + airs.lightFloor;
}

float eyeGain(float light, float mostGain) {
    return clamped(DAYLIGHT_LEVEL / light, 1.0f, mostGain);
}

float colourfulAt(float gain, float mostGain) {
    float most = logf(mostGain);
    float lit = clamped((most - logf(gain)) / (MESOPIC_SHARE * most), 0.0f, 1.0f);
    return DARK_COLOUR_KEPT + (1 - DARK_COLOUR_KEPT) * lit;
}

bool isKnownAt(const(Chunk)* chunk) {
    return chunk.state == ChunkState.populated || chunk.predicted == Occupancy.empty;
}

double heightAt(double along, double rising, double time) {
    return along * cosh(time) + rising * sinh(time);
}

uint crossingsAt(double along, double rising, double level, ref double[MOST_CROSSINGS] times, uint count) {
    double lead = along + rising;
    double trail = along - rising;
    double square = level * level - along * along + rising * rising;
    uint found = count;
    if (fabs(lead) < double.min_normal) {
        if (level != 0 && trail / (2 * level) > 1) {
            times[found] = log(trail / (2 * level));
            found += 1;
        }
    } else if (!(square < 0)) {
        double kept = level + sqrt(square);
        if (level < 0) {
            kept = level - sqrt(square);
        }
        double first = kept / lead;
        if (first > 1) {
            times[found] = log(first);
            found += 1;
        }
        if (kept != 0 && trail / kept > 1) {
            times[found] = log(trail / kept);
            found += 1;
        }
    }
    return found;
}

double pathWithin(double along, double rising, double bottom, double top) {
    double[MOST_CROSSINGS + 1] cuts = 0;
    double[MOST_CROSSINGS] found = 0;
    uint count = crossingsAt(along, rising, bottom, found, 0);
    count = crossingsAt(along, rising, top, found, count);
    foreach (index; 0 .. count) {
        uint at = index + 1;
        while (at > 1 && cuts[at - 1] > found[index]) {
            cuts[at] = cuts[at - 1];
            at -= 1;
        }
        cuts[at] = found[index];
    }
    double inside = 0;
    foreach (index; 0 .. count) {
        double middle = heightAt(along, rising, (cuts[index] + cuts[index + 1]) / 2);
        if (!(middle < bottom) && !(middle > top)) {
            inside += cuts[index + 1] - cuts[index];
        }
    }
    return inside;
}

double[3] radianceAlong(ref const LitAir air, Vec4!double point, Vec4!double direction) {
    double[3] made = 0;
    double path = pathWithin(air.normal.minkowski(point), air.normal.minkowski(direction), air.bottom, air.top);
    double share = air.clearing * (1 - exp(-path / air.clearing));
    foreach (part; 0 .. 3) {
        made[part] = air.emission[part] * share;
    }
    return made;
}

AirUniforms airUniformsOf(ref AirTables tables, ref const LitAirs lit) {
    tables.settle(lit);
    AirUniforms made;
    made.count = lit.count;
    foreach (index, ref air; lit.airs[0 .. lit.count]) {
        made.normals[index] = [cast(float) air.normal.c[0], cast(float) air.normal.c[1], cast(float) air.normal.c[2], cast(float) air.normal.c[3]];
        made.glows[index] = [cast(float) air.emission[0], cast(float) air.emission[1], cast(float) air.emission[2], cast(float) air.clearing];
        made.bounds[index] = [cast(float) air.bottom, cast(float) air.top, cast(float)(air.side + SHAPE_CODE * air.shape), cast(float) levelsOf(air).surface];
        made.facing[index * TABLE_SAMPLES .. (index + 1) * TABLE_SAMPLES] = tables.facing[index];
    }
    made.white = whiteOf(skyLightAt(lit, made, lit.eye, 0));
    made.haze = hazeAt(lit, lit.eye);
    return made;
}

void shadeHaze(ref AirUniforms airs, float open, Color medium) {
    float[3] albedo = [srgbToLinear(medium.red), srgbToLinear(medium.green), srgbToLinear(medium.blue)];
    foreach (part; 0 .. 3) {
        airs.haze[part] = airs.haze[part] * open + airs.lightFloor * albedo[part];
    }
}

float[4] hazeAt(ref const LitAirs lit, Vec4!double point) {
    double[3] sum = 0;
    foreach (index, ref air; lit.airs[0 .. lit.count]) {
        double share = shareAt(lit, index, point);
        if (share > 0) {
            Vec4!double up = upAt(air.normal, point);
            Vec4!double across = orthogonalTo(point, up, Vec4!double.init);
            foreach (rise; 0 .. ELEVATION_STEPS) {
                double polar = PI * (rise + 0.5) / ELEVATION_STEPS;
                double[3] radiance = radianceAlong(air, point, up * cos(polar) + across * sin(polar));
                foreach (part; 0 .. 3) {
                    sum[part] += share * radiance[part] * sin(polar) * PI / (2 * ELEVATION_STEPS);
                }
            }
        }
    }
    return [cast(float) sum[0], cast(float) sum[1], cast(float) sum[2], 0];
}

bool isGroundAir(ref const LitAir air) {
    return air.side == AirSide.above && air.shape == AirShape.plane;
}

double shareAt(ref const LitAirs lit, size_t index, Vec4!double point) {
    const(LitAir)* air = &lit.airs[index];
    double over = air.normal.minkowski(point);
    double made = 1;
    if (isGroundAir(*air)) {
        made = 0;
        if (!(over < 0)) {
            double height = asinh(over);
            double ceiling = double.infinity;
            bool nearest = true;
            foreach (other, ref plane; lit.airs[0 .. lit.count]) {
                if (other != index && plane.shape == AirShape.plane) {
                    double apart = asinh(plane.normal.minkowski(point));
                    nearest = nearest && fabs(apart) > height;
                    if (apart < 0) {
                        ceiling = lowerOf(ceiling, -apart);
                    }
                }
            }
            if (nearest) {
                double bottom = asinh(air.bottom);
                double top = asinh(air.top);
                made = clamped((lowerOf(top, (height + ceiling) / 2) - bottom) / (top - bottom), 0.0, 1.0);
            }
        }
    }
    return made;
}

enum LevelMix : ubyte {
    linear,
    decaying,
}

struct LevelPlace {
    uint lower;
    double between = 0;
    LevelMix mix;
}

LevelPlace levelPlaceAt(ref const LitAir air, double over) {
    AirLevels levels = levelsOf(air);
    double place = higherOf((levelOf(air.shape, over) - levels.low) / levels.step, 0.0);
    LevelPlace made;
    made.lower = lowerOf(cast(uint) place, AIR_LEVELS - 2);
    made.between = place - made.lower;
    if (air.shape == AirShape.plane && levels.low + made.lower * levels.step >= levelOf(air.shape, air.top)) {
        made.mix = LevelMix.decaying;
    } else {
        made.between = lowerOf(made.between, 1.0);
    }
    return made;
}

double betweenLevels(double under, double higher, ref const LevelPlace place) {
    if (place.mix == LevelMix.decaying && under > 0 && higher > 0) {
        return under * pow(higher / under, place.between);
    } else {
        return under * (1 - lowerOf(place.between, 1.0)) + higher * lowerOf(place.between, 1.0);
    }
}

double[3] irradianceAt(ref const LitAirs lit, ref const AirTables tables, Vec4!double point, Vec4!double facing) {
    double[3] made = 0;
    foreach (index, ref air; lit.airs[0 .. lit.count]) {
        double share = shareAt(lit, index, point);
        if (share > 0) {
            double over = air.normal.minkowski(point);
            Vec4!double up = upAt(air.normal, point);
            double tilt = acos(clamped(facing.minkowski(up), -1.0, 1.0)) / PI * (FACING_SAMPLES - 1);
            uint below = lowerOf(cast(uint) tilt, FACING_SAMPLES - 2);
            LevelPlace place = levelPlaceAt(air, over);
            size_t first = place.lower * FACING_SAMPLES + below;
            size_t second = first + FACING_SAMPLES;
            foreach (part; 0 .. 3) {
                double under = tables.facing[index][first][part] * (1 - (tilt - below)) + tables.facing[index][first + 1][part] * (tilt - below);
                double higher = tables.facing[index][second][part] * (1 - (tilt - below)) + tables.facing[index][second + 1][part] * (tilt - below);
                made[part] += share * betweenLevels(under, higher, place);
            }
        }
    }
    return made;
}

float skyAt(ref const LitAirs lit, ref const AirUniforms airs, Vec4!double point, uint tilt) {
    return luminanceOf(skyLightAt(lit, airs, point, tilt));
}

float[4] skyLightAt(ref const LitAirs lit, ref const AirUniforms airs, Vec4!double point, uint tilt) {
    float[4] made = 0;
    foreach (index, ref air; lit.airs[0 .. lit.count]) {
        double share = shareAt(lit, index, point);
        if (share > 0) {
            LevelPlace place = levelPlaceAt(air, air.normal.minkowski(point));
            size_t first = index * TABLE_SAMPLES + place.lower * FACING_SAMPLES + tilt;
            foreach (part; 0 .. 3) {
                made[part] += cast(float)(share * betweenLevels(airs.facing[first][part], airs.facing[first + FACING_SAMPLES][part], place));
            }
        }
    }
    return made;
}

float[4] whiteOf(float[4] daylight) {
    float[4] made = [1, 1, 1, 0];
    float bright = luminanceOf(daylight);
    foreach (part; 0 .. 3) {
        if (daylight[part] > 0) {
            made[part] = bright / daylight[part];
        }
    }
    return made;
}

float[4][TABLE_SAMPLES] tableOf(ref const LitAir air) {
    float[4][TABLE_SAMPLES] made = 0;
    AirLevels levels = levelsOf(air);
    LitAir placed = air;
    Vec4!double floor = Vec4!double.origin();
    Vec4!double up = Vec4!double([0, 1, 0, 0]);
    placed.normal = up;
    final switch (air.shape) {
        case AirShape.plane:
            break;
        case AirShape.shell:
            placed.normal = floor * cosh(-levels.surface) + up * sinh(-levels.surface);
            break;
    }
    double[ELEVATION_STEPS][FACING_SAMPLES] weights = facingWeights();
    foreach (level; 0 .. AIR_LEVELS) {
        double rise = levels.low - levels.surface + level * levels.step;
        made[level * FACING_SAMPLES .. (level + 1) * FACING_SAMPLES] = facingAt(placed, floor * cosh(rise) + up * sinh(rise), weights);
    }
    return made;
}

double[ELEVATION_STEPS][FACING_SAMPLES] facingWeights() {
    double[ELEVATION_STEPS][FACING_SAMPLES] made = 0;
    foreach (sample; 0 .. FACING_SAMPLES) {
        double tilt = PI * sample / (FACING_SAMPLES - 1);
        foreach (rise; 0 .. ELEVATION_STEPS) {
            double polar = PI * (rise + 0.5) / ELEVATION_STEPS;
            foreach (turn; 0 .. 2 * ELEVATION_STEPS) {
                double azimuth = PI * (turn + 0.5) / ELEVATION_STEPS;
                double facingShare = cos(tilt) * cos(polar) + sin(tilt) * sin(polar) * cos(azimuth);
                if (facingShare > 0) {
                    made[sample][rise] += facingShare * sin(polar) * (PI / ELEVATION_STEPS) * (PI / ELEVATION_STEPS);
                }
            }
        }
    }
    return made;
}

float[4][FACING_SAMPLES] facingAt(ref const LitAir air, Vec4!double at, ref const double[ELEVATION_STEPS][FACING_SAMPLES] weights) {
    float[4][FACING_SAMPLES] made = 0;
    Vec4!double up = upAt(air.normal, at);
    Vec4!double across = orthogonalTo(at, up, Vec4!double.init);
    double[3][ELEVATION_STEPS] byPolar;
    foreach (rise; 0 .. ELEVATION_STEPS) {
        double polar = PI * (rise + 0.5) / ELEVATION_STEPS;
        byPolar[rise] = radianceAlong(air, at, up * cos(polar) + across * sin(polar));
    }
    foreach (sample; 0 .. FACING_SAMPLES) {
        double[3] gathered = 0;
        foreach (rise; 0 .. ELEVATION_STEPS) {
            foreach (part; 0 .. 3) {
                gathered[part] += byPolar[rise][part] * weights[sample][rise];
            }
        }
        made[sample] = [cast(float)(gathered[0] / PI), cast(float)(gathered[1] / PI), cast(float)(gathered[2] / PI), 0];
    }
    return made;
}

Vec4!double upAt(Vec4!double normal, Vec4!double at) {
    double over = normal.minkowski(at);
    Vec4!double up = normal + at * over;
    return up * (1 / sqrt(up.minkowski(up)));
}

Vec4!double orthogonalTo(Vec4!double at, Vec4!double up, Vec4!double other) {
    Vec4!double best;
    double largest = 0;
    foreach (axis; 0 .. 3) {
        Vec4!double helper;
        helper.c[axis] = 1;
        Vec4!double left = helper + at * helper.minkowski(at) - up * helper.minkowski(up) - other * helper.minkowski(other);
        double size = left.minkowski(left);
        if (size > largest) {
            largest = size;
            best = left;
        }
    }
    return best * (1 / sqrt(largest));
}
