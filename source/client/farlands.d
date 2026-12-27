module client.farlands;

import core.stdc.math : asinh, cosh, exp, fabs, fabsf, sinh, sqrt;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.splitmix : SplitMix;
import client.farfield : FarColor, SurfaceColors;
import client.world : LocalWorld;
import common.graph : Graph, NodeId;
import common.look : Air;
import common.material : clearSlotOf;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.blueprint : Under;
import common.worldgen.climate : Climate, CoverRoll, NodeClimate, dressedOpenAt, roughenedBy, subsoilAt;
import common.worldgen.climatestats : ClimateSpread, drawnClimate, residualBound, surfaceOf;
import common.worldgen.climatehere : ensureBottomAt, ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : lookOfGround;
import common.worldgen.horospheres : Fill, Ground, GroundKey, Grounds, HorosphereId, HorosphereStage, ROOT, bottomOf, ensureGrounds, ensurePlaneIn, groundsIn, undersideMaterial, undersideOf;
import common.worldgen.palette : DRIFT_COUNT, Drift, GroundDress, Palette;
import common.worldgen.plane : Plane, PlaneMeasure, footOn;
import contract.material : Material;
import contract.tags : KindTag;
import geometry.honeycomb : FACE_DISTANCE;
import geometry.lorentz : Motion, Point, Vec4;

enum uint MOST_LAND_PLANES = 8;
enum uint MOST_LIT_PLANES = 64;
enum uint MOST_STAR_FRAMES = 8;
enum uint LIT_PER_CHUNK = 8;
enum uint LIT_NONE = 255;
static assert(MOST_LIT_PLANES <= LIT_NONE);
enum double PLANE_HEIGHT_SLACK = 0.5;
enum uint MOST_LAND_SEEDS = 16;
enum uint LAND_GENERATIONS = 2;
enum uint LAND_DRAWS = 64;
enum double LAND_RESCAN_TRAVEL = 0.5;
enum uint MOST_KEPT_SAMPLES = 4096;
enum ulong LAND_SALT = 0x4C41_4E44_5345_4544;
enum double ROCK_SIGHT = 7;
enum float SKY_FADE = 1;

struct LandUniforms {
    align(4 * float.sizeof) float[4][MOST_LAND_PLANES] normals = 0;
    float[4][MOST_LAND_PLANES] bottoms = 0;
    float[4][MOST_LAND_PLANES] unders = 0;
    float[16][MOST_LAND_PLANES] maps = 0;
    float[4][MOST_LAND_PLANES] mapRanges = 0;
    float[4][MOST_LAND_PLANES] airs = 0;
    float[4][MOST_LAND_PLANES] bands = 0;
    float[4][MOST_LAND_PLANES] deeps = 0;
    float[4][MOST_LAND_PLANES] deepBands = 0;
    float[4][MOST_LAND_PLANES] vapors = 0;
    float[4][MOST_LAND_PLANES] reaches = 0;
    float[16][MOST_STAR_FRAMES] starFrames = 0;
    float[MOST_STAR_FRAMES] starShares = 0;
    uint[MOST_STAR_FRAMES] starSeeds;
    uint[MOST_LAND_PLANES] waters;
    uint mapped;
    uint mapRings;
    uint mapAzimuths;
    float mapStep = 0;
    float[4][MOST_LIT_PLANES] litNormals = 0;
    float[4][MOST_LIT_PLANES] litAirs = 0;
    float[4][MOST_LIT_PLANES] litDeeps = 0;
    float[4][MOST_LIT_PLANES] litBands = 0;
}

static assert(LandUniforms.maps.offsetof % (4 * float.sizeof) == 0 && LandUniforms.sizeof % (4 * float.sizeof) == 0);
static assert(LandUniforms.litNormals.offsetof % (4 * float.sizeof) == 0);

struct LandPlane {
    Vec4!double normal;
    HorosphereId ground;
}

struct LandPlanes {
    LandPlane[MOST_LIT_PLANES] planes;
    Vec4!double eye;
    uint count;

    const(LandPlane)[] near() const return {
        return planes[0 .. lowerOf(count, MOST_LAND_PLANES)];
    }
}

Vec4!double unitPoint(Vec4!double point) {
    return point * (1 / sqrt(-point.minkowski(point)));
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

bool hasPlaneOf(ref const LandPlanes planes, HorosphereId ground) {
    bool found = false;
    foreach (ref plane; planes.planes[0 .. planes.count]) {
        found = found || plane.ground == ground;
    }
    return found;
}

void addPlane(ref LandPlanes planes, Plane surface, Motion!double toNearby, HorosphereId ground) {
    PlaneMeasure measured = surface.measure();
    if (!(fabs(PlaneMeasure(toNearby * measured.normal, measured.logScale, measured.scale).distanceAt(planes.eye)) > planeReach())) {
        LandPlane made = LandPlane(toNearby * surface.unitNormal(), ground);
        if (planes.count < MOST_LIT_PLANES) {
            planes.planes[planes.count] = made;
            planes.count += 1;
        } else {
            uint farthest = firstGroundOf(planes);
            foreach (index; farthest + 1 .. MOST_LIT_PLANES) {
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
        while (at > first && isNearer(planes.planes[at], planes.planes[at - 1], planes.eye)) {
            LandPlane moved = planes.planes[at - 1];
            planes.planes[at - 1] = planes.planes[at];
            planes.planes[at] = moved;
            at -= 1;
        }
    }
}

bool isLighting(ref const Graph graph, HorosphereId ground) {
    return ground != ROOT && !graph.horospheres.isUpright(ground) && !graph.horospheres.isHanging(ground);
}

void addGroundPlanes(ref const Graph graph, Grounds grounds, Motion!double toNearby, ref LandPlanes planes) {
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (isLighting(graph, ground.horosphere) && !hasPlaneOf(planes, ground.horosphere)) {
            addPlane(planes, ground.surface, toNearby, ground.horosphere);
        }
    }
}

void addKnownGroundPlanes(ref const Graph graph, uint slot, Motion!double toNearby, ref LandPlanes planes) {
    if (graph.nodeAt(slot).hasState && graph.horospheres.hasHorospheresAt(slot)) {
        addGroundPlanes(graph, graph.groundsIn(slot), toNearby, planes);
    }
}

void carryPlanes(ref LocalWorld world, ref const LandPlanes before, Motion!double toNearby, ref LandPlanes planes) {
    uint slot = world.graph.slotOf(world.cameraPosition.node).value;
    foreach (ref plane; before.planes[0 .. before.count]) {
        if (plane.ground != ROOT && world.graph.horospheres.horosphere(plane.ground).stage != HorosphereStage.free && isLighting(world.graph, plane.ground) && !hasPlaneOf(planes, plane.ground)) {
            addPlane(planes, world.graph.view.ensurePlaneIn(plane.ground, slot), toNearby, plane.ground);
        }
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
        addPlane(planes, world.graph.stateAt(slot).surface, toNearby, ROOT);
    }
    addGroundPlanes(world.graph, grounds, toNearby, planes);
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

Shown shownOf(ref const Palette palette, ref const Ground ground, Climate drawn, CoverRoll roll) {
    final switch (ground.fill) {
        case Fill.none:
        case Fill.flat:
            return Shown(palette.dresses.ptr[ground.dress.value].cover, 0);
        case Fill.terrain:
            return palette.terrainShownOf(ground, drawn, roll);
    }
}

bool isLookKnown(ref const Ground ground) {
    return ground.fill == Fill.terrain || ground.dress.exists;
}

Shown terrainShownOf(ref const Palette palette, ref const Ground ground, Climate drawn, CoverRoll roll) {
    if (!ground.dress.exists) {
        return Shown(palette.surfaceOf(drawn, roll), higherOf(drawn.relief, palette.shape.waterLevel));
    } else {
        const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
        Climate shaped = drawn.shaped(palette, ground.dress);
        Material sea = dressedOpenAt(*dress, shaped.relief);
        if (sea != Material.none) {
            return Shown(sea, dress.seaLevel);
        } else {
            Climate rough = shaped.roughenedBy(roll, palette);
            return Shown(dress.coverAt(rough.warmth(palette), rough.wetness, rough.relief), shaped.relief);
        }
    }
}

void addColor(ref double[3] sum, FarColor color) {
    sum[0] += color.red;
    sum[1] += color.green;
    sum[2] += color.blue;
}

LandSample landSampleOf(ref const Palette palette, ref const Ground ground, NodeClimate known, ulong seed, ref const SurfaceColors surfaces) {
    ClimateSpread spread;
    spread.mean = known;
    foreach (drift; 0 .. DRIFT_COUNT) {
        spread.variances[drift] = palette.residualBound(cast(Drift) drift, LAND_GENERATIONS);
    }
    SplitMix draws = SplitMix(seed ^ LAND_SALT);
    double[3] top = 0;
    double height = 0;
    double[3] bottom = 0;
    double depth = 0;
    uint under = 0;
    foreach (_; 0 .. LAND_DRAWS) {
        Climate drawn = palette.drawnClimate(spread, draws);
        Shown shown = palette.shownOf(ground, drawn, CoverRoll(draws.next()));
        addColor(top, surfaces.colors.ptr[shown.material.id]);
        height += shown.height;
        float roof = undersideOf(ground.crust, drawn);
        if (roof < float.infinity) {
            addColor(bottom, surfaces.colors.ptr[palette.undersideMaterial(ground.crust, drawn).id]);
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

Air airOver(ref const Graph graph, HorosphereId ground) {
    return graph.lookOfGround(ground).air;
}

Air deepAirUnder(ref const Graph graph, HorosphereId ground) {
    const(Under)[] unders = graph.structures.blueprint.unders.slice();
    KindTag tag = graph.horospheres.tagOf(ground);
    size_t index = 0;
    while (index < unders.length && !(unders[index].isOver(ground, tag) && unders[index].look.air.isGlowing())) {
        index += 1;
    }
    if (index < unders.length) {
        return unders[index].look.air;
    } else {
        return Air.init;
    }
}

float seaOver(ref const Graph graph, HorosphereId ground) {
    MaybeIndex!ubyte dress = graph.horospheres.dressOf(ground);
    if (dress.exists) {
        return graph.palette().dresses.ptr[dress.value].seaLevel;
    } else {
        return graph.palette().shape.waterLevel;
    }
}

uint waterUnder(ref const Graph graph, HorosphereId ground) {
    MaybeIndex!ubyte dress = graph.horospheres.dressOf(ground);
    if (dress.exists) {
        return graph.materials.clearSlotOf(graph.palette().dresses.ptr[dress.value].sea);
    } else {
        return graph.materials.clearSlotOf(graph.palette().fluids.slice()[$ - 1].material);
    }
}

bool isUnderCrust(ref LocalWorld world, HorosphereId ground) {
    float height = world.graph.view.ensurePlaneHeight(ground, world.cameraPosition);
    return height < 0 && height < -world.graph.view.ensureUndersideAt(ground, world.cameraPosition);
}

float skyShare(float apart, float nearest) {
    float faded = lowerOf((apart - nearest) / SKY_FADE, 1.0f);
    return 1 - faded * faded * (3 - 2 * faded);
}

void settleAir(ref LocalWorld world, ref const LandPlanes planes, ref LandUniforms made) {
    float[MOST_LAND_PLANES] apart = float.infinity;
    float[MOST_LAND_PLANES] deepApart = float.infinity;
    float[MOST_LAND_PLANES] fallenOut = 0;
    float nearest = float.infinity;
    foreach (index, ref plane; planes.near()) {
        Air air = airOver(world.graph, plane.ground);
        Air deep = deepAirUnder(world.graph, plane.ground);
        float height = world.graph.view.ensurePlaneHeight(plane.ground, world.cameraPosition);
        bool under = isUnderCrust(world, plane.ground);
        if (deep.isGlowing()) {
            made.deeps[index] = [deep.glow[0], deep.glow[1], deep.glow[2], 0];
            made.deepBands[index] = [deep.low, deep.high, 0, 0];
            if (under) {
                deepApart[index] = fabsf(height);
                fallenOut[index] = higherOf(deep.low - height, 0.0f);
            }
        }
        if (air.isGlowing()) {
            float scale = air.scaleUnder(world.graph.horospheres.weightOf(plane.ground));
            made.airs[index] = [air.glow[0], air.glow[1], air.glow[2], scale];
            made.vapors[index] = [air.depths[0], air.depths[1], air.depths[2], scale * air.vaporShare];
            made.reaches[index][0 .. 3] = air.reachesOver(scale)[];
            made.bands[index] = [air.low, air.high, 0, 0];
            if (!under) {
                apart[index] = fabsf(height);
            }
        }
        nearest = lowerOf(nearest, lowerOf(apart[index], deepApart[index]));
        made.bands[index][2] = seaOver(world.graph, plane.ground);
        made.waters[index] = waterUnder(world.graph, plane.ground);
    }
    foreach (index; 0 .. planes.near().length) {
        if (apart[index] < float.infinity) {
            made.bands[index][3] = skyShare(apart[index], nearest);
        }
        if (deepApart[index] < float.infinity) {
            made.deepBands[index][3] = skyShare(deepApart[index], nearest) * skyShare(fallenOut[index], 0);
        }
    }
}

void settleLit(ref const Graph graph, ref const LandPlanes planes, ref LandUniforms made) {
    uint lit = 0;
    foreach (ref plane; planes.planes[0 .. planes.count]) {
        Air air = airOver(graph, plane.ground);
        Air deep = deepAirUnder(graph, plane.ground);
        if (air.isGlowing() || deep.isGlowing()) {
            foreach (part; 0 .. 4) {
                made.litNormals[lit][part] = cast(float) plane.normal.c[part];
            }
            if (air.isGlowing()) {
                made.litAirs[lit][0 .. 3] = air.glow[];
                made.litBands[lit][0] = air.low;
                made.litBands[lit][1] = air.high;
            }
            if (deep.isGlowing()) {
                made.litDeeps[lit][0 .. 3] = deep.glow[];
                made.litBands[lit][2] = deep.low;
                made.litBands[lit][3] = deep.high;
            }
            lit += 1;
        }
    }
}

ulong planesKeyOf(ref const LandPlanes planes) {
    ulong made = SplitMix(planes.near().length + 1).next();
    foreach (ref plane; planes.near()) {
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
    Maybe!(float[4]) rock;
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
        settleUnder(world, planes, surfaces, made);
        settleRock(world, planes, surfaces, made);
        return made;
    }

    void settleRock(ref LocalWorld world, ref const LandPlanes planes, ref const SurfaceColors surfaces, ref LandUniforms made) {
        MaybeIndex!uint camera = world.cameraNearbyIndex();
        if (!world.graph.structures.blueprint.shell.exists && planes.count < MOST_LAND_PLANES && camera.exists) {
            double depth = -world.graph.view.ensurePlaneHeight(ROOT, world.cameraPosition);
            double underside = world.graph.view.ensureUndersideAt(ROOT, world.cameraPosition);
            double over = world.graph.view.ensureBottomAt(ROOT, world.cameraPosition) - depth;
            if (depth > underside && over > 0 && over < ROCK_SIGHT) {
                uint slot = world.graph.slotOf(world.cameraPosition.node).value;
                Vec4!double normal = world.cachedNodes[camera.value].transform.as!double() * world.graph.view.ensureState(slot).surface.unitNormal();
                Vec4!double rising = normal + planes.eye * normal.minkowski(planes.eye);
                Vec4!double up = rising * (1 / sqrt(rising.minkowski(rising)));
                Vec4!double horosphere = (planes.eye + up) * exp(-over);
                foreach (part; 0 .. 4) {
                    made.normals[planes.count][part] = cast(float) horosphere.c[part];
                }
                made.bottoms[planes.count] = rockOf(world, surfaces);
                made.unders[planes.count] = [cast(float) over, 0, 0, 1];
                made.mapped |= 1u << planes.count;
            }
        }
    }

    float[3] roofOf(ref LocalWorld world, HorosphereId ground, ref const SurfaceColors surfaces) {
        const(Palette)* palette = &world.graph.palette();
        ClimateSpread spread;
        foreach (drift; 0 .. DRIFT_COUNT) {
            spread.variances[drift] = (*palette).residualBound(cast(Drift) drift, LAND_GENERATIONS);
        }
        SplitMix draws = SplitMix(LAND_SALT);
        double[3] sum = 0;
        uint under = 0;
        foreach (_; 0 .. LAND_DRAWS) {
            Climate drawn = (*palette).drawnClimate(spread, draws);
            if (undersideOf(world.graph.horospheres.crustOf(ground), drawn) < float.infinity) {
                addColor(sum, surfaces.colors.ptr[(*palette).undersideMaterial(world.graph.horospheres.crustOf(ground), drawn).id]);
                under += 1;
            }
        }
        float[3] made = 0;
        if (under > 0) {
            foreach (part; 0 .. 3) {
                made[part] = cast(float)(sum[part] / under);
            }
        }
        return made;
    }

    float[4] rockOf(ref LocalWorld world, ref const SurfaceColors surfaces) {
        if (!rock.exists) {
            const(Palette)* palette = &world.graph.palette();
            ClimateSpread spread;
            foreach (drift; 0 .. DRIFT_COUNT) {
                spread.variances[drift] = (*palette).residualBound(cast(Drift) drift, LAND_GENERATIONS);
            }
            SplitMix draws = SplitMix(LAND_SALT);
            double[3] sum = 0;
            foreach (_; 0 .. LAND_DRAWS) {
                Climate drawn = (*palette).drawnClimate(spread, draws);
                addColor(sum, surfaces.colors.ptr[(*palette).subsoilAt(drawn.relief + bottomOf(world.graph.horospheres.crustOf(ROOT), drawn), drawn).id]);
            }
            rock = Maybe!(float[4]).of([cast(float)(sum[0] / LAND_DRAWS), cast(float)(sum[1] / LAND_DRAWS), cast(float)(sum[2] / LAND_DRAWS), 0]);
        }
        return rock.value;
    }

    void settleUnder(ref LocalWorld world, ref const LandPlanes planes, ref const SurfaceColors surfaces, ref LandUniforms made) {
        foreach (index, ref plane; planes.near()) {
            float height =world.graph.view.ensurePlaneHeight(plane.ground, world.cameraPosition);
            if (height < 0) {
                float underside = world.graph.view.ensureUndersideAt(plane.ground, world.cameraPosition);
                float bottom = world.graph.view.ensureBottomAt(plane.ground, world.cameraPosition);
                if (underside < float.infinity && height < -underside && height > -bottom) {
                    made.unders[index][0] = underside;
                    float[3] roof = roofOf(world, plane.ground, surfaces);
                    made.bottoms[index][0 .. 3] = roof[];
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
            uint quota = MOST_LAND_SEEDS / cast(uint) planes.near().length;
            foreach (ref plane; planes.near()) {
                wanted += quota;
                chooseSeeds(world, plane, planes.eye, quota, surfaces);
            }
        }
    }

    void chooseSeeds(ref LocalWorld world, ref const LandPlane plane, Vec4!double eye, uint quota, ref const SurfaceColors surfaces) {
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        double low = sinh((1 - PLANE_HEIGHT_SLACK) * FACE_DISTANCE);
        double high = sinh((1 + PLANE_HEIGHT_SLACK) * FACE_DISTANCE);
        Vec4!double eyeFoot = footOn(plane.normal, eye);
        candidates.clear();
        feet.clear();
        nearest.clear();
        foreach (at, ref node; nearby.nodes.slice()) {
            Vec4!double centre = node.transform.as!double() * Vec4!double.origin();
            double over = plane.normal.minkowski(centre);
            if (over > low && over < high) {
                Vec4!double foot = footOn(plane.normal, centre);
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
                    LandSample sample = world.graph.palette.landSampleOf(grounds.items[index.value], world.graph.stateAt(slot).climate, id.spice() ^ ground.bits, surfaces);
                    kept.insert(key, sample);
                    seeds.append(LandSeed(id, ground, sample));
                } else {
                    wanted -= 1;
                }
            }
        }
    }

    LandUniforms laid(ref const LandPlanes planes) const {
        LandUniforms made;
        foreach (index, ref plane; planes.near()) {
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
        rock = Maybe!(float[4]).init;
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
