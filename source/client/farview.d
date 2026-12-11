module client.farview;

import core.stdc.math : log, tan;
import base.array : Array;
import base.clock : Deadline;
import base.parallel : ParallelJob;
import client.farfield : SurfaceColors;
import client.world : LocalWorld;
import common.material : materialCount;
import common.worldgen.farmap : CellBatch, CellInput, CellShape, FarMap, FarMesh, FarMoments, FarSide, Filling, GenerationVariances, MOST_CELL_DEPTH, MaterialColors, Refined, buildFarMesh, cellInputOf, cellMomentsJob, coveringCells;
import common.worldgen.generation : anchorMotionOf;
import geometry.lorentz : Motion, Vec4;

enum uint FAR_VIEW_RINGS = 8;
enum uint FAR_VIEW_GENERATIONS = 3;
enum uint FAR_VIEW_SHAPE_RING = 1;
enum uint FAR_VIEW_SURFACES = 2;

Vec4!double farEyeOf(ref LocalWorld world) {
    Motion!double nodeToAnchor = world.graph.ownView.anchorMotionOf(world.graph.slotOf(world.cameraPosition.node).value);
    return nodeToAnchor * (world.cameraPosition.local.as!double() * Vec4!double.origin());
}

struct FarView {
    FarMap map;
    Array!uint covering;
    Array!FarMoments moments;

    static FarView make(ref LocalWorld world, uint pixelsTall, float halfVerticalField) {
        FarView made;
        made.map.build(world.graph, FAR_VIEW_RINGS, FAR_VIEW_GENERATIONS, Filling.structure);
        GenerationVariances table = GenerationVariances.measured(world.graph.view, made.map.nodes.slice());
        double pixelAngle = 2 * tan(halfVerticalField) / pixelsTall;
        Refined refined = made.map.refine(world.graph.view, table, farEyeOf(world), pixelAngle);
        CellShape shape = CellShape.measured(made.map, world.graph.view, FAR_VIEW_SHAPE_RING);
        Array!CellInput inputs;
        foreach (cell; refined.drawn.slice()) {
            double[MOST_CELL_DEPTH] atDepth = shape.spanning(cell.span);
            if (cell.span == 0) {
                atDepth[] = 0;
                atDepth[0] = 1;
            }
            inputs.append(cellInputOf(world.graph.view, made.map.nodes.ptr[cell.node].slot, atDepth[]));
        }
        SurfaceColors surfaces = SurfaceColors.make();
        MaterialColors colors = 0;
        foreach (id; 1 .. materialCount()) {
            colors[id][0] = surfaces.colors.ptr[id].red;
            colors[id][1] = surfaces.colors.ptr[id].green;
            colors[id][2] = surfaces.colors.ptr[id].blue;
        }
        surfaces.release();
        made.moments.resize(inputs.length);
        CellBatch batch = CellBatch(inputs.slice(), made.moments.slice(), &table, &colors);
        ParallelJob job = ParallelJob(&cellMomentsJob, &batch, Deadline.init, inputs.length);
        world.streamer.runParallel(&job);
        made.covering = coveringCells(made.map, refined);
        inputs.release();
        refined.release();
        return made;
    }

    FarMesh meshAround(ref LocalWorld world, Vec4!double eye) const {
        double nearest = world.loadRadius() - log(2.0);
        FarMesh made = buildFarMesh(world.graph, map, covering.slice(), moments.slice(), FarSide.top, eye, nearest);
        FarMesh under = buildFarMesh(world.graph, map, covering.slice(), moments.slice(), FarSide.underside, eye, nearest);
        made.vertices.appendAll(under.vertices.slice());
        made.rings += under.rings;
        under.release();
        return made;
    }

    void release() {
        covering.release();
        moments.release();
        map.release();
    }
}
