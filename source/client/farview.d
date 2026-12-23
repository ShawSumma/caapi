module client.farview;

import core.stdc.math : tan;
import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI;
import base.parallel : ParallelJob;
import base.vector3 : Vec3;
import client.farfield : SurfaceColors;
import client.farlands : LandPlanes, LandSample, LandUniforms, MOST_KEPT_SAMPLES, MOST_LAND_PLANES, groundIndexOf, hasPlaneOf, isLookKnown, landSampleOf;
import client.world : LocalWorld;
import common.graph : Graph, NodeId;
import common.material : materialCount;
import common.position : Position;
import common.worldgen.farmap : CellBatch, CellInput, CellShape, FarMap, FarMoments, Filling, GenerationVariances, GroundFrame, LAND_ABSENT, LAND_AZIMUTHS, LAND_MAP_REACH, LAND_RING_STEP, LandMap, MOST_CELL_DEPTH, MOST_TABLED_GENERATIONS, MaterialColors, Refined, Refining, Shaping, apartOf, cellInputOf, cellMomentsJob, coveringCells, groundFrameOf, sampleAzimuth, settleHeights, startLandMap, startRootLandMap;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.horospheres : Ground, GroundKey, Grounds, HorosphereId, ROOT, ensureGroundNode, ensureGrounds;
import geometry.lorentz : Motion, Normal, Point, Vec4, flatten;

enum uint FAR_VIEW_RINGS = 8;
enum uint FAR_VIEW_GENERATIONS = 3;
enum uint FAR_VIEW_SHAPE_RING = 1;
enum double FAR_REBUILD_TRAVEL = 0.5;
enum double FAR_REMAP_TRAVEL = 2.0;
enum double FAR_MILLISECONDS = 2.0;
enum uint LAND_RINGS = cast(uint)(LAND_MAP_REACH / LAND_RING_STEP) + 1;
enum size_t LAND_SLOT_TEXELS = cast(size_t) LAND_RINGS * LAND_AZIMUTHS;
enum size_t MOST_KEPT_LAND = 4 * LAND_SLOT_TEXELS;

enum FarStage : ubyte {
    mapping,
    settling,
    measuring,
    refining,
    shaping,
    gathering,
    summing,
    sampling,
    shown,
}

Vec4!double farEyeOf(ref LocalWorld world) {
    Motion!double nodeToAnchor = world.graph.ownView.anchorMotionOf(world.graph.slotOf(world.cameraPosition.node).value);
    return nodeToAnchor * (world.cameraPosition.local.as!double() * Vec4!double.origin());
}

Maybe!(Motion!float) meshToWorld(ref const LocalWorld world, NodeId node) {
    MaybeIndex!uint slot = world.graph.slotOf(node);
    if (!slot.exists) {
        return Maybe!(Motion!float).init;
    } else {
        MaybeIndex!uint index = world.nearby[world.published].indexOf(slot.value);
        if (index.exists) {
            return Maybe!(Motion!float).of(world.cachedNodes[index.value].transform);
        } else {
            return Maybe!(Motion!float).init;
        }
    }
}

Motion!float mapToNodeOf(ref const GroundFrame frame) {
    Normal!float[3] axes = [Normal!float(Vec4!float([cast(float) frame.first.x, cast(float) frame.first.y, cast(float) frame.first.z, 0])), Normal!float(Vec4!float([cast(float) frame.second.x, cast(float) frame.second.y, cast(float) frame.second.z, 0])), Normal!float(Vec4!float([cast(float) frame.up.x, cast(float) frame.up.y, cast(float) frame.up.z, 0]))];
    return frame.atFoot * Motion!float.fromFrame(axes, Point!float.origin());
}

bool hasTravelledFrom(ref const LocalWorld world, ref const GroundFrame frame) {
    Maybe!(Motion!float) toWorld = meshToWorld(world, frame.node);
    if (!toWorld.exists) {
        return true;
    } else {
        Vec4!double camera = world.cachedNodes[world.cameraNearbyIndex().value].transform.as!double() * (world.cameraPosition.local.as!double() * Vec4!double.origin());
        return apartOf(camera, toWorld.value.as!double() * frame.eye) > FAR_REBUILD_TRAVEL;
    }
}

struct PlacedLands {
    Array!(float[4]) texels;
    GroundFrame[MOST_LAND_PLANES] frames;
    HorosphereId[MOST_LAND_PLANES] grounds;
    float[2][MOST_LAND_PLANES] heights = 0;
    uint filled;
    uint version_;

    MaybeIndex!uint slotOf(HorosphereId ground) const {
        uint slot = 0;
        while (slot < MOST_LAND_PLANES && !(((filled >> slot) & 1) == 1 && grounds[slot] == ground)) {
            slot += 1;
        }
        if (slot < MOST_LAND_PLANES) {
            return MaybeIndex!uint.of(slot);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    bool isDue(ref const LocalWorld world, HorosphereId ground) const {
        MaybeIndex!uint slot = slotOf(ground);
        return !slot.exists || hasTravelledFrom(world, frames[slot.value]);
    }

    void put(ref LandMap land, ref const LandPlanes planes) {
        MaybeIndex!uint slot = slotOf(land.ground);
        uint free = 0;
        while (!slot.exists && free < MOST_LAND_PLANES) {
            if (((filled >> free) & 1) == 0 || !hasPlaneOf(planes, grounds[free])) {
                slot = MaybeIndex!uint.of(free);
            }
            free += 1;
        }
        if (slot.exists) {
            if (texels.length == 0) {
                texels.resize(MOST_LAND_PLANES * LAND_SLOT_TEXELS);
            }
            memcpy(texels.ptr + slot.value * LAND_SLOT_TEXELS, land.texels.ptr, LAND_SLOT_TEXELS * (float[4]).sizeof);
            frames[slot.value] = land.frame;
            grounds[slot.value] = land.ground;
            heights[slot.value] = [land.top, land.low];
            filled |= 1u << slot.value;
            version_ += 1;
        }
    }

    void place(ref LandUniforms lands, ref const LocalWorld world, ref const LandPlanes planes) const {
        lands.mapRings = LAND_RINGS;
        lands.mapAzimuths = LAND_AZIMUTHS;
        lands.mapStep = cast(float) LAND_RING_STEP;
        foreach (plane, ref listed; planes.planes[0 .. planes.count]) {
            MaybeIndex!uint slot = slotOf(listed.ground);
            if (slot.exists) {
                Maybe!(Motion!float) toWorld = meshToWorld(world, frames[slot.value].node);
                if (toWorld.exists) {
                    lands.maps[plane] = flatten((toWorld.value * mapToNodeOf(frames[slot.value])).inverse().m);
                    lands.mapRanges[plane] = [heights[slot.value][0], heights[slot.value][1], slot.value, 0];
                    lands.mapped |= 1u << plane;
                }
            }
        }
    }

    void release() {
        texels.release();
    }
}

struct FarView {
    FarMap map;
    GenerationVariances table;
    Refining refining;
    Refined refined;
    CellShape shape;
    Shaping shaping;
    uint measured;
    Array!CellInput inputs;
    Array!FarMoments moments;
    Array!uint covering;
    MaterialColors colors = 0;
    LandMap land;
    double pixelAngle = 0;
    size_t summed;
    uint sampled;
    FarStage stage;

    void begin(ref LocalWorld world, uint pixelsTall, float halfVerticalField, ref const SurfaceColors surfaces) {
        foreach (id; 1 .. world.graph.materials().materialCount()) {
            colors[id][0] = surfaces.colors.ptr[id].red;
            colors[id][1] = surfaces.colors.ptr[id].green;
            colors[id][2] = surfaces.colors.ptr[id].blue;
        }
        pixelAngle = 2 * tan(halfVerticalField) / pixelsTall;
        if (world.graph.structures.blueprint.shell.exists) {
            stage = FarStage.shown;
        } else {
            startMapping(world);
        }
    }

    void startMapping(ref LocalWorld world) {
        map.begin(world.graph, world.graph.slotOf(world.cameraPosition.node).value, FAR_VIEW_RINGS, FAR_VIEW_GENERATIONS, Filling.structure);
        world.evictor.hold(map.nodes.ptr[0].slot);
        stage = FarStage.mapping;
    }

    bool hasLeftMap(ref LocalWorld world) {
        uint ground = world.graph.view.ensureGroundNode(world.graph.slotOf(world.cameraPosition.node).value, ROOT);
        return apartOf(world.graph.ownView.anchorMotionOf(ground) * Vec4!double.origin(), map.nodes.ptr[0].at) > FAR_REMAP_TRAVEL;
    }

    bool isShown() const {
        return stage == FarStage.shown;
    }

    bool isMapped() const {
        return map.nodes.length > 0;
    }

    void advance(ref LocalWorld world, Deadline deadline, ref const LandPlanes planes, ref PlacedLands placed) {
        if (stage == FarStage.shown && isMapped() && hasLeftMap(world)) {
            startMapping(world);
        } else if (stage == FarStage.shown && isMapped() && placed.isDue(world, ROOT)) {
            startSampling(world);
        }
        while (stage != FarStage.shown && !deadline.hasPassed(nowMilliseconds())) {
            final switch (stage) {
                case FarStage.mapping:
                    mapFrom(world, deadline);
                    break;
                case FarStage.settling:
                    settleFrom(deadline);
                    break;
                case FarStage.measuring:
                    measureFrom(world, deadline);
                    break;
                case FarStage.refining:
                    refineFrom(world, deadline);
                    break;
                case FarStage.shaping:
                    shapeFrom(world, deadline);
                    break;
                case FarStage.gathering:
                    gatherFrom(world, deadline);
                    break;
                case FarStage.summing:
                    sumFrom(world, deadline);
                    break;
                case FarStage.sampling:
                    sampleFrom(world, deadline, planes, placed);
                    break;
                case FarStage.shown:
                    break;
            }
        }
    }

    void mapFrom(ref LocalWorld world, Deadline deadline) {
        size_t before = map.nodes.length;
        map.grow(world.graph, deadline);
        foreach (ref node; map.nodes.slice()[before .. $]) {
            world.evictor.hold(node.slot);
        }
        if (map.isGrown()) {
            stage = FarStage.settling;
        }
    }

    void settleFrom(Deadline deadline) {
        map.settle(deadline);
        if (map.isSettled()) {
            table = GenerationVariances.init;
            measured = 1;
            stage = FarStage.measuring;
        }
    }

    void measureFrom(ref LocalWorld world, Deadline deadline) {
        while (measured <= MOST_TABLED_GENERATIONS && !deadline.hasPassed(nowMilliseconds())) {
            table.measureGeneration(world.graph.view, map.nodes.slice(), measured);
            measured += 1;
        }
        if (measured > MOST_TABLED_GENERATIONS) {
            refining = Refining.of(map, farEyeOf(world), pixelAngle);
            stage = FarStage.refining;
        }
    }

    void refineFrom(ref LocalWorld world, Deadline deadline) {
        refining.advance(map, world.graph.view, table, deadline);
        if (refining.isDone()) {
            refined = refining.made;
            refining.release();
            refining = Refining.init;
            shaping = Shaping(FAR_VIEW_SHAPE_RING);
            stage = FarStage.shaping;
        }
    }

    void shapeFrom(ref LocalWorld world, Deadline deadline) {
        shaping.advance(map, world.graph.view, deadline);
        if (shaping.isDone(map)) {
            shape = shaping.finished();
            inputs.reserve(refined.drawn.length);
            stage = FarStage.gathering;
        }
    }

    void gatherFrom(ref LocalWorld world, Deadline deadline) {
        while (inputs.length < refined.drawn.length && !deadline.hasPassed(nowMilliseconds())) {
            uint span = refined.drawn.ptr[inputs.length].span;
            double[MOST_CELL_DEPTH] atDepth = shape.spanning(span);
            if (span == 0) {
                atDepth[] = 0;
                atDepth[0] = 1;
            }
            inputs.append(cellInputOf(world.graph.view, map.nodes.ptr[refined.drawn.ptr[inputs.length].node].slot, atDepth[]));
        }
        if (inputs.length == refined.drawn.length) {
            world.evictor.releaseHeld();
            moments.resize(inputs.length);
            summed = 0;
            stage = FarStage.summing;
        }
    }

    void sumFrom(ref LocalWorld world, Deadline deadline) {
        CellBatch batch = CellBatch(inputs.slice()[summed .. $], moments.slice()[summed .. $], &table, &colors);
        ParallelJob job = ParallelJob(&cellMomentsJob, &batch, deadline, inputs.length - summed);
        world.streamer.runParallel(&job);
        summed += job.count;
        if (summed == inputs.length) {
            covering.release();
            covering = coveringCells(map, refined);
            inputs.release();
            refined.release();
            startSampling(world);
        }
    }

    void startSampling(ref LocalWorld world) {
        GroundFrame frame = groundFrameOf(world.graph, world.cameraPosition);
        land.release();
        land = startRootLandMap(world.graph, frame);
        sampled = 0;
        stage = FarStage.sampling;
    }

    void sampleFrom(ref LocalWorld world, Deadline deadline, ref const LandPlanes planes, ref PlacedLands placed) {
        while (sampled < land.azimuths && !deadline.hasPassed(nowMilliseconds())) {
            sampleAzimuth(world.graph.palette(), map, covering.slice(), moments.slice(), land, sampled);
            sampled += 1;
        }
        if (sampled == land.azimuths) {
            settleHeights(land);
            placed.put(land, planes);
            land.release();
            land = LandMap.init;
            stage = FarStage.shown;
        }
    }

    void release() {
        map.release();
        refining.release();
        refined.release();
        inputs.release();
        moments.release();
        covering.release();
        land.release();
    }
}

struct GroundLands {
    LandMap land;
    Ground ground;
    HashMap!(GroundKey, Maybe!LandSample) kept;
    uint sampled;

    void advance(ref LocalWorld world, Deadline deadline, ref const LandPlanes planes, ref const SurfaceColors surfaces, ref PlacedLands placed) {
        if (land.texels.length == 0) {
            startNext(world, planes, placed);
        }
        while (land.texels.length > 0 && sampled < land.azimuths && !deadline.hasPassed(nowMilliseconds())) {
            sampleGroundAzimuth(world.graph, surfaces, sampled);
            sampled += 1;
        }
        if (land.texels.length > 0 && sampled == land.azimuths) {
            settleHeights(land);
            placed.put(land, planes);
            land.release();
            land = LandMap.init;
        }
    }

    void startNext(ref LocalWorld world, ref const LandPlanes planes, ref const PlacedLands placed) {
        uint slot = world.graph.slotOf(world.cameraPosition.node).value;
        Grounds grounds = world.graph.view.ensureGrounds(slot);
        foreach (ref plane; planes.planes[0 .. planes.count]) {
            if (land.texels.length == 0 && plane.ground != ROOT && placed.isDue(world, plane.ground)) {
                MaybeIndex!uint index = groundIndexOf(grounds, plane.ground);
                if (index.exists) {
                    ground = grounds.items[index.value];
                    GroundFrame frame = GroundFrame.of(ground.surface, world.cameraPosition.local.as!double() * Vec4!double.origin());
                    frame.node = world.cameraPosition.node;
                    land = startLandMap(frame, plane.ground);
                    sampled = 0;
                }
            }
        }
        if (kept.current.used > MOST_KEPT_LAND) {
            kept.clear();
        }
    }

    Maybe!LandSample sampleAt(ref Graph graph, uint slot, ref const SurfaceColors surfaces) {
        GroundKey key = GroundKey(graph.idAt(slot), land.ground);
        const(Maybe!LandSample)* found = kept.find(key);
        if (found !is null) {
            return *found;
        } else {
            Maybe!LandSample made;
            if (isLookKnown(ground)) {
                made = Maybe!LandSample.of(landSampleOf(graph.palette(), ground, graph.view.ensureState(slot).climate, graph.idAt(slot).spice() ^ land.ground.bits, surfaces));
            }
            kept.insert(key, made);
            return made;
        }
    }

    void sampleGroundAzimuth(ref Graph graph, ref const SurfaceColors surfaces, uint azimuth) {
        Vec3!double direction = land.frame.toward(2 * PI * azimuth / land.azimuths);
        Position at = graph.ensureNormalized(Position(land.frame.node, land.frame.atFoot));
        double walked = 0;
        foreach (ring; 0 .. land.rings) {
            double reach = ring * LAND_RING_STEP;
            float stride = cast(float)(reach - walked);
            at = graph.ensureNormalized(Position(at.node, (at.local * Motion!float.shift(Vec3!float(cast(float) direction.x * stride, cast(float) direction.y * stride, cast(float) direction.z * stride))).orthonormalized()));
            walked = reach;
            Maybe!LandSample sample = sampleAt(graph, graph.slotOf(at.node).value, surfaces);
            float[4] shown = [0, 0, 0, LAND_ABSENT];
            if (sample.exists) {
                shown = [sample.value.top[0], sample.value.top[1], sample.value.top[2], sample.value.height];
            }
            land.texels.ptr[cast(size_t) ring * land.azimuths + azimuth] = shown;
        }
    }

    void release() {
        land.release();
        kept.release();
    }
}
