module client.farview;

import core.stdc.math : log, tan;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import common.graph : NodeId;
import base.parallel : ParallelJob;
import client.farfield : SurfaceColors;
import client.world : Arrival, LocalWorld;
import common.material : materialCount;
import common.worldgen.farmap : CellBatch, CellInput, CellShape, FAR_AZIMUTHS, FarMap, FarMesh, FarMoments, FarSide, Filling, GenerationVariances, GroundFrame, MOST_CELL_DEPTH, MaterialColors, Refined, Refining, apartOf, cellInputOf, cellMomentsJob, coveringCells, groundFrameOf, meshAzimuth, startFarMesh;
import common.worldgen.generation : anchorMotionOf;
import geometry.lorentz : Motion, Vec4;

enum uint FAR_VIEW_RINGS = 8;
enum uint FAR_VIEW_GENERATIONS = 3;
enum uint FAR_VIEW_SHAPE_RING = 1;
enum uint FAR_VIEW_SURFACES = 2;
enum double FAR_REBUILD_TRAVEL = 0.5;
enum double FAR_LOADING_MILLISECONDS = 10.0;
enum double FAR_MILLISECONDS = 2.0;

enum FarStage : ubyte {
    mapping,
    refining,
    gathering,
    summing,
    meshing,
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
        if (!index.exists) {
            return Maybe!(Motion!float).init;
        } else {
            return Maybe!(Motion!float).of(world.cachedNodes[index.value].transform);
        }
    }
}

double farMillisecondsFor(ref const LocalWorld world) {
    if (world.meshing == Arrival.loading) {
        return FAR_LOADING_MILLISECONDS;
    } else {
        return FAR_MILLISECONDS;
    }
}

struct FarView {
    FarMap map;
    GenerationVariances table;
    Refining refining;
    Refined refined;
    CellShape shape;
    Array!CellInput inputs;
    Array!FarMoments moments;
    Array!uint covering;
    MaterialColors colors = 0;
    FarMesh top;
    FarMesh under;
    GroundFrame frame;
    Vec4!double eye = Vec4!double.origin();
    double pixelAngle = 0;
    double nearest = 0;
    size_t summed;
    uint meshed;
    FarStage stage;

    void begin(ref LocalWorld world, uint pixelsTall, float halfVerticalField, ref const SurfaceColors surfaces) {
        foreach (id; 1 .. materialCount()) {
            colors[id][0] = surfaces.colors.ptr[id].red;
            colors[id][1] = surfaces.colors.ptr[id].green;
            colors[id][2] = surfaces.colors.ptr[id].blue;
        }
        map.begin(world.graph, FAR_VIEW_RINGS, FAR_VIEW_GENERATIONS, Filling.structure);
        world.evictor.hold(map.nodes.ptr[0].slot);
        pixelAngle = 2 * tan(halfVerticalField) / pixelsTall;
        stage = FarStage.mapping;
    }

    bool isShown() const {
        return stage == FarStage.shown;
    }

    bool hasMesh() const {
        return stage == FarStage.shown && top.vertices.length > 0;
    }

    void advance(ref LocalWorld world, Deadline deadline) {
        if (stage == FarStage.shown && hasTravelled(world)) {
            startMeshing(world);
        }
        while (stage != FarStage.shown && !deadline.hasPassed(nowMilliseconds())) {
            final switch (stage) {
                case FarStage.mapping:
                    mapFrom(world, deadline);
                    break;
                case FarStage.refining:
                    refineFrom(world, deadline);
                    break;
                case FarStage.gathering:
                    gatherFrom(world, deadline);
                    break;
                case FarStage.summing:
                    sumFrom(world, deadline);
                    break;
                case FarStage.meshing:
                    meshFrom(world, deadline);
                    break;
                case FarStage.shown:
                    break;
            }
        }
    }

    bool hasTravelled(ref const LocalWorld world) const {
        Maybe!(Motion!float) placed = meshToWorld(world, frame.node);
        if (!placed.exists) {
            return true;
        } else {
            Vec4!double camera = world.cachedNodes[world.cameraNearbyIndex().value].transform.as!double() * (world.cameraPosition.local.as!double() * Vec4!double.origin());
            return apartOf(camera, placed.value.as!double() * eye) > FAR_REBUILD_TRAVEL;
        }
    }

    void mapFrom(ref LocalWorld world, Deadline deadline) {
        Vec4!double at = farEyeOf(world);
        size_t before = map.nodes.length;
        map.grow(world.graph, deadline);
        foreach (ref node; map.nodes.slice()[before .. $]) {
            world.evictor.hold(node.slot);
        }
        if (map.isGrown()) {
            map.settle();
            table = GenerationVariances.measured(world.graph.view, map.nodes.slice());
            refining = Refining.of(map, at, pixelAngle);
            stage = FarStage.refining;
        }
    }

    void refineFrom(ref LocalWorld world, Deadline deadline) {
        refining.advance(map, world.graph.view, table, deadline);
        if (refining.isDone()) {
            refined = refining.made;
            refining.release();
            refining = Refining.init;
            shape = CellShape.measured(map, world.graph.view, FAR_VIEW_SHAPE_RING);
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
            covering = coveringCells(map, refined);
            inputs.release();
            refined.release();
            startMeshing(world);
        }
    }

    void startMeshing(ref LocalWorld world) {
        eye = world.cameraPosition.local.as!double() * Vec4!double.origin();
        nearest = world.loadRadius() - log(2.0);
        frame = groundFrameOf(world.graph, world.cameraPosition);
        top.release();
        under.release();
        top = startFarMesh(frame, nearest);
        under = startFarMesh(frame, nearest);
        meshed = 0;
        stage = FarStage.meshing;
    }

    void meshFrom(ref LocalWorld world, Deadline deadline) {
        while (meshed < 2 * FAR_AZIMUTHS && !deadline.hasPassed(nowMilliseconds())) {
            if (meshed < FAR_AZIMUTHS) {
                meshAzimuth(world.graph, map, covering.slice(), moments.slice(), FarSide.top, frame, nearest, top, meshed);
            } else {
                meshAzimuth(world.graph, map, covering.slice(), moments.slice(), FarSide.underside, frame, nearest, under, meshed - FAR_AZIMUTHS);
            }
            meshed += 1;
        }
        if (meshed == 2 * FAR_AZIMUTHS) {
            stage = FarStage.shown;
        }
    }

    FarMesh takeMesh() {
        FarMesh made = top;
        made.vertices.appendAll(under.vertices.slice());
        made.rings += under.rings;
        top = FarMesh.init;
        under.release();
        return made;
    }

    void release() {
        map.release();
        refining.release();
        refined.release();
        inputs.release();
        moments.release();
        covering.release();
        top.release();
        under.release();
    }
}
