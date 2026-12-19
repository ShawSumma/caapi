module client.farlands;

import core.stdc.math : asinh, cosh, fabs, sinh, sqrt;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.splitmix : SplitMix;
import client.farfield : FarColor, SurfaceColors;
import client.world : LocalWorld;
import common.graph : Graph, NodeId;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.climate : Climate, ClimateSpread, CoverRoll, NodeClimate, dressedOpenAt, drawnClimate, residualBound, roughenedBy, surfaceOf;
import common.worldgen.horospheres : Fill, Ground, GroundKey, Grounds, HorosphereId, ROOT, ensureBottomAt, ensureGrounds, ensurePlaneHeight, ensureUndersideAt, groundsIn, undersideMaterial, undersideOf;
import common.worldgen.palette : DRIFT_COUNT, Drift, GroundDress, palette;
import common.worldgen.plane : Plane, PlaneMeasure;
import geometry.honeycomb : FACE_DISTANCE;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Material;

enum uint MOST_LAND_PLANES = 4;
enum double PLANE_HEIGHT_SLACK = 0.5;
enum uint MOST_LAND_SEEDS = 16;
enum uint LAND_GENERATIONS = 2;
enum uint LAND_DRAWS = 64;
enum double LAND_RESCAN_TRAVEL = 0.5;
enum uint MOST_KEPT_SAMPLES = 4096;
enum ulong LAND_SALT = 0x4C41_4E44_5345_4544;

struct LandUniforms {
    align(4 * float.sizeof) float[4][MOST_LAND_PLANES] normals = 0;
    float[4][MOST_LAND_PLANES] bottoms = 0;
    float[4][MOST_LAND_PLANES] unders = 0;
    float[16][MOST_LAND_PLANES] maps = 0;
    float[4][MOST_LAND_PLANES] mapRanges = 0;
    uint mapped;
    uint mapRings;
    uint mapAzimuths;
    float mapStep = 0;
}

static assert(LandUniforms.maps.offsetof % (4 * float.sizeof) == 0 && LandUniforms.sizeof % (4 * float.sizeof) == 0);

struct LandPlane {
    Vec4!double normal;
    HorosphereId ground;
    Maybe!NodeId from;
}

struct LandPlanes {
    LandPlane[MOST_LAND_PLANES] planes;
    Vec4!double eye;
    uint count;
}

Vec4!double footOf(Vec4!double normal, Vec4!double point) {
    double over = normal.minkowski(point);
    return (point - normal * over) * (1 / sqrt(1 + over * over));
}

Vec4!double unitPoint(Vec4!double point) {
    return point * (1 / sqrt(-point.minkowski(point)));
}

Vec4!double planeNormal(Plane plane) {
    double grow = cosh(plane.height) / sqrt(cast(double) plane.up.x * plane.up.x + cast(double) plane.up.y * plane.up.y + cast(double) plane.up.z * plane.up.z);
    return Vec4!double([plane.up.x * grow, plane.up.y * grow, plane.up.z * grow, -sinh(plane.height)]);
}

double planeReach() {
    return asinh(sqrt(cast(double) float.max)) / 2;
}

bool isNearer(ref const LandPlane a, ref const LandPlane b, Vec4!double eye) {
    double first = fabs(a.normal.minkowski(eye));
    double second = fabs(b.normal.minkowski(eye));
    return first < second || (first == second && a.ground.bits < b.ground.bits);
}

uint firstGroundOf(ref const LandPlanes planes) {
    if (planes.count > 0 && planes.planes[0].ground == ROOT) {
        return 1;
    } else {
        return 0;
    }
}

bool isListed(ref const LandPlanes planes, HorosphereId ground) {
    bool found = false;
    foreach (ref plane; planes.planes[0 .. planes.count]) {
        found = found || plane.ground == ground;
    }
    return found;
}

void addPlane(ref LandPlanes planes, Plane surface, Motion!double toNearby, HorosphereId ground, Maybe!NodeId from) {
    PlaneMeasure measured = surface.measure();
    if (!(fabs(PlaneMeasure(toNearby * measured.normal, measured.logScale, measured.scale).distanceAt(planes.eye)) > planeReach())) {
        LandPlane made = LandPlane(toNearby * planeNormal(surface), ground, from);
        if (planes.count < MOST_LAND_PLANES) {
            planes.planes[planes.count] = made;
            planes.count += 1;
        } else {
            uint farthest = firstGroundOf(planes);
            foreach (index; farthest + 1 .. MOST_LAND_PLANES) {
                if (isNearer(planes.planes[farthest], planes.planes[index], planes.eye)) {
                    farthest = index;
                }
            }
            if (isNearer(made, planes.planes[farthest], planes.eye)) {
                planes.planes[farthest] = made;
            }
        }
    }
}

void sortGrounds(ref LandPlanes planes) {
    uint first = firstGroundOf(planes);
    foreach (index; first + 1 .. planes.count) {
        uint at = index;
        while (at > first && planes.planes[at - 1].ground.bits > planes.planes[at].ground.bits) {
            LandPlane moved = planes.planes[at - 1];
            planes.planes[at - 1] = planes.planes[at];
            planes.planes[at] = moved;
            at -= 1;
        }
    }
}

void addGroundPlanes(ref const Graph graph, uint slot, Grounds grounds, Motion!double toNearby, ref LandPlanes planes) {
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (ground.horosphere != ROOT && !graph.horospheres.isUpright(ground.horosphere) && !graph.horospheres.isHanging(ground.horosphere) && !isListed(planes, ground.horosphere)) {
            addPlane(planes, ground.surface, toNearby, ground.horosphere, Maybe!NodeId.of(graph.idAt(slot)));
        }
    }
}

void addKnownGroundPlanes(ref const Graph graph, uint slot, Motion!double toNearby, ref LandPlanes planes) {
    if (graph.nodeAt(slot).hasState && graph.horospheres.hasHorospheresAt(slot)) {
        addGroundPlanes(graph, slot, graph.groundsIn(slot), toNearby, planes);
    }
}

Vec4!double eyeIn(Position eye, Motion!double toNearby) {
    return unitPoint(toNearby * (eye.local * Point!float.origin()).v.as!double());
}

LandPlanes landPlanesAt(ref LocalWorld world, Position eye, Motion!double toNearby) {
    uint slot = world.graph.slotOf(eye.node).value;
    Grounds grounds = world.graph.view.ensureGrounds(slot);
    LandPlanes planes;
    planes.eye = eyeIn(eye, toNearby);
    if (!world.graph.structures.blueprint.shell.exists && world.graph.nodeAt(slot).hasState) {
        addPlane(planes, world.graph.stateAt(slot).surface, toNearby, ROOT, Maybe!NodeId.of(world.graph.idAt(slot)));
    }
    addGroundPlanes(world.graph, slot, grounds, toNearby, planes);
    return planes;
}

struct LandSample {
    float[3] top = 0;
    float height = 0;
    float[3] bottom = 0;
    float depth = 0;
}

struct LandSeed {
    NodeId node;
    HorosphereId ground;
    LandSample sample;
}

struct Shown {
    Material material;
    float height = 0;
}

Shown shownOf(ref const Ground ground, Climate drawn, CoverRoll roll) {
    final switch (ground.fill) {
        case Fill.none:
        case Fill.flat:
            return Shown(palette.dresses.ptr[ground.dress.value].cover, 0);
        case Fill.terrain:
            return terrainShownOf(ground, drawn, roll);
    }
}

bool isLookKnown(ref const Ground ground) {
    return ground.fill == Fill.terrain || ground.dress.exists;
}

Shown terrainShownOf(ref const Ground ground, Climate drawn, CoverRoll roll) {
    if (!ground.dress.exists) {
        return Shown(surfaceOf(drawn, roll), higherOf(drawn.relief, palette.shape.waterLevel));
    } else {
        const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
        Climate shaped = drawn.shaped(ground.dress);
        Material sea = dressedOpenAt(*dress, shaped.relief);
        if (sea != Material.none) {
            return Shown(sea, dress.seaLevel);
        } else {
            Climate rough = shaped.roughenedBy(roll);
            return Shown(dress.coverAt(rough.warmth(), rough.wetness, rough.relief), shaped.relief);
        }
    }
}

void addColor(ref double[3] sum, FarColor color) {
    sum[0] += color.red;
    sum[1] += color.green;
    sum[2] += color.blue;
}

LandSample landSampleOf(ref const Ground ground, NodeClimate known, ulong seed, ref const SurfaceColors surfaces) {
    ClimateSpread spread;
    spread.mean = known;
    foreach (drift; 0 .. DRIFT_COUNT) {
        spread.variances[drift] = residualBound(cast(Drift) drift, LAND_GENERATIONS);
    }
    SplitMix draws = SplitMix(seed ^ LAND_SALT);
    double[3] top = 0;
    double height = 0;
    double[3] bottom = 0;
    double depth = 0;
    uint under = 0;
    foreach (_; 0 .. LAND_DRAWS) {
        Climate drawn = drawnClimate(spread, draws);
        Shown shown = shownOf(ground, drawn, CoverRoll(draws.next()));
        addColor(top, surfaces.colors.ptr[shown.material.id]);
        height += shown.height;
        float roof = undersideOf(ground.crust, drawn);
        if (roof < float.infinity) {
            addColor(bottom, surfaces.colors.ptr[undersideMaterial(ground.crust, drawn).id]);
            depth += roof;
            under += 1;
        }
    }
    LandSample made;
    foreach (part; 0 .. 3) {
        made.top[part] = cast(float)(top[part] / LAND_DRAWS);
    }
    made.height = cast(float)(height / LAND_DRAWS);
    if (2 * under > LAND_DRAWS) {
        foreach (part; 0 .. 3) {
            made.bottom[part] = cast(float)(bottom[part] / under);
        }
        made.depth = cast(float)(depth / under);
    }
    return made;
}

MaybeIndex!uint groundIndexOf(ref const Grounds grounds, HorosphereId wanted) {
    uint index = 0;
    while (index < grounds.count && !(grounds.items[index].horosphere == wanted && grounds.items[index].fill != Fill.none)) {
        index += 1;
    }
    if (index < grounds.count) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

ulong planesKeyOf(ref const LandPlanes planes) {
    ulong made = SplitMix(planes.count + 1).next();
    foreach (ref plane; planes.planes[0 .. planes.count]) {
        made = SplitMix(made ^ plane.ground.bits).next();
    }
    return made;
}

struct LandTally {
    double[4] bottom = 0;
    uint seeds;
    uint under;

    void add(ref const LandSample sample) {
        seeds += 1;
        if (sample.depth > 0) {
            foreach (part; 0 .. 3) {
                bottom[part] += sample.bottom[part];
            }
            bottom[3] += sample.depth;
            under += 1;
        }
    }
}

float[4] meanOf(ref const double[4] sum, uint count) {
    float[4] made = 0;
    foreach (part; 0 .. 4) {
        made[part] = cast(float)(sum[part] / count);
    }
    return made;
}

struct FarLands {
    Array!LandSeed seeds;
    HashMap!(GroundKey, LandSample) kept;
    Array!uint candidates;
    Array!(Vec4!double) feet;
    Array!double nearest;
    Maybe!ulong scannedPlanes;
    double scannedTravel = 0;
    uint scannedList;
    uint wanted;

    LandUniforms uniformsOf(ref LocalWorld world, ref const LandPlanes planes, ref const SurfaceColors surfaces) {
        ulong key = planesKeyOf(planes);
        if (isScanDue(world, key)) {
            rescan(world, planes, surfaces);
            scannedPlanes = Maybe!ulong.of(key);
            scannedTravel = world.streamer.travel;
            scannedList = world.listVersion;
        }
        LandUniforms made = laid(planes);
        settleUnder(world, planes, made);
        return made;
    }

    void settleUnder(ref LocalWorld world, ref const LandPlanes planes, ref LandUniforms made) {
        foreach (index, ref plane; planes.planes[0 .. planes.count]) {
            float height = world.graph.view.ensurePlaneHeight(plane.ground, world.cameraPosition);
            if (height < 0) {
                float underside = world.graph.view.ensureUndersideAt(plane.ground, world.cameraPosition);
                float bottom = world.graph.view.ensureBottomAt(plane.ground, world.cameraPosition);
                if (underside < float.infinity && height < -underside && height > -bottom) {
                    made.unders[index][0] = underside;
                }
            }
        }
    }

    bool isScanDue(ref const LocalWorld world, ulong key) const {
        return scannedPlanes != Maybe!ulong.of(key) || fabs(world.streamer.travel - scannedTravel) > LAND_RESCAN_TRAVEL || (world.listVersion != scannedList && seeds.length < wanted);
    }

    void rescan(ref LocalWorld world, ref const LandPlanes planes, ref const SurfaceColors surfaces) {
        if (kept.current.used > MOST_KEPT_SAMPLES) {
            kept.clear();
        }
        seeds.clear();
        wanted = 0;
        if (planes.count > 0) {
            uint quota = MOST_LAND_SEEDS / planes.count;
            foreach (ref plane; planes.planes[0 .. planes.count]) {
                chooseSeeds(world, plane, planes.eye, quota, surfaces);
                wanted += quota;
            }
        }
    }

    void chooseSeeds(ref LocalWorld world, ref const LandPlane plane, Vec4!double eye, uint quota, ref const SurfaceColors surfaces) {
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        double low = sinh((1 - PLANE_HEIGHT_SLACK) * FACE_DISTANCE);
        double high = sinh((1 + PLANE_HEIGHT_SLACK) * FACE_DISTANCE);
        Vec4!double eyeFoot = footOf(plane.normal, eye);
        candidates.clear();
        feet.clear();
        nearest.clear();
        foreach (at, ref node; nearby.nodes.slice()) {
            Vec4!double centre = node.transform.as!double() * Vec4!double.origin();
            double over = plane.normal.minkowski(centre);
            if (over > low && over < high) {
                Vec4!double foot = footOf(plane.normal, centre);
                candidates.append(cast(uint) at);
                feet.append(foot);
                nearest.append(-foot.minkowski(eyeFoot));
            }
        }
        uint picked = 0;
        while (picked < quota && picked < candidates.length) {
            size_t best = 0;
            foreach (index; 1 .. candidates.length) {
                if (nearest.ptr[index] > nearest.ptr[best]) {
                    best = index;
                }
            }
            addSeed(world, nearby.nodes.ptr[candidates.ptr[best]].slot, plane.ground, surfaces);
            Vec4!double chosen = feet.ptr[best];
            foreach (index; 0 .. candidates.length) {
                double apart = -feet.ptr[index].minkowski(chosen);
                if (apart < nearest.ptr[index]) {
                    nearest.ptr[index] = apart;
                }
            }
            nearest.ptr[best] = 0;
            picked += 1;
        }
    }

    void addSeed(ref LocalWorld world, uint slot, HorosphereId ground, ref const SurfaceColors surfaces) {
        if (world.graph.nodeAt(slot).hasState) {
            NodeId id = world.graph.idAt(slot);
            GroundKey key = GroundKey(id, ground);
            const(LandSample)* found = kept.find(key);
            if (found !is null) {
                seeds.append(LandSeed(id, ground, *found));
            } else {
                Grounds grounds = world.graph.view.ensureGrounds(slot);
                MaybeIndex!uint index = groundIndexOf(grounds, ground);
                if (index.exists && isLookKnown(grounds.items[index.value])) {
                    LandSample sample = landSampleOf(grounds.items[index.value], world.graph.stateAt(slot).climate, id.spice() ^ ground.bits, surfaces);
                    kept.insert(key, sample);
                    seeds.append(LandSeed(id, ground, sample));
                }
            }
        }
    }

    LandUniforms laid(ref const LandPlanes planes) const {
        LandUniforms made;
        foreach (index, ref plane; planes.planes[0 .. planes.count]) {
            foreach (part; 0 .. 4) {
                made.normals[index][part] = cast(float) plane.normal.c[part];
            }
            LandTally tally;
            foreach (ref seed; seeds.slice()) {
                if (seed.ground == plane.ground) {
                    tally.add(seed.sample);
                }
            }
            if (2 * tally.under > tally.seeds) {
                made.bottoms[index] = meanOf(tally.bottom, tally.under);
            }
        }
        return made;
    }

    void forget() {
        seeds.clear();
        kept.clear();
        scannedPlanes = Maybe!ulong.init;
        wanted = 0;
    }

    void release() {
        seeds.release();
        kept.release();
        candidates.release();
        feet.release();
        nearest.release();
    }
}
