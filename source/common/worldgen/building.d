module common.worldgen.building;

import core.stdc.stdlib : calloc, free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.numbers : higherOf, lowerOf;
import base.sorting : sortStable;
import base.vector3 : Vec3;
import common.graph : Graph;
import common.worldgen.blueprint : Author, Brush, BrushRank, CellBox, Cover, LaidBy, LineSpec, Paint, Painted;
import common.worldgen.strokes : Stroke, StrokeReach, StrokeRun;
import common.worldgen.structure : ColumnChunk, LineTouch, isOnTouch, isTouchInRange;
import contract.material : Material;
import geometry.honeycomb : CORNER_COUNT, Corner, NODE_RADIUS;
import geometry.lorentz : Vec4;

enum uint MOST_LINES_AT_CORNER = 3;
enum size_t NARROW_PAINTS = ubyte.max + 1;

struct NodeCells {
    ubyte dimension;

    int cellsPerChunk() const {
        return dimension * dimension * dimension;
    }

    int cellIndex(Vec3!int cell) const {
        return (cell.x * dimension + cell.y) * dimension + cell.z;
    }
}

struct PlanLine {
    LineSpec spec;
    LineTouch touch;
    uint first;
    uint count;
}

struct BuildingPlan {
    Array!PlanLine lines;
    Array!Brush brushes;
    Array!BrushRank ranks;
    Array!Material materials;
    Array!Stroke strokes;
    ubyte dimension;

    static BuildingPlan make(ref const Graph graph, uint slot) {
        BuildingPlan plan;
        plan.dimension = graph.layout.dimension;
        foreach (touch; graph.structures.touchesAt(slot)) {
            LineSpec spec = graph.structures.blueprint.lines[touch.line];
            if (isTouchInRange(touch, spec)) {
                uint first = cast(uint) plan.brushes.length;
                graph.structures.blueprint.collectBrushes(touch.line, touch.level, plan.brushes, plan.ranks);
                plan.lines.append(PlanLine(spec, touch, first, cast(uint) plan.brushes.length - first));
            }
        }
        plan.materials.appendAll(graph.structures.blueprint.materials.slice());
        graph.collectStrokes(slot, plan.strokes);
        return plan;
    }

    void release() {
        lines.release();
        brushes.release();
        ranks.release();
        materials.release();
        strokes.release();
    }
}

void collectStrokes(ref const Graph graph, uint slot, ref Array!Stroke into) {
    const(StrokeReach)[] reaches = graph.structures.strokes.reachesAt(graph.idAt(slot));
    Array!BrushRank ranks;
    Array!uint order;
    Array!uint spare;
    foreach (index, reach; reaches) {
        ranks.append(BrushRank(graph.structures.blueprint.tileRank(reach.owner), Author.init, reach.run));
        order.append(cast(uint) index);
    }
    const(BrushRank)* ranked = ranks.ptr;
    bool isRankedBefore(uint first, uint second) {
        return ranked[first].isBefore(ranked[second]);
    }
    sortStable!isRankedBefore(order, spare);
    foreach (index; order.slice()) {
        StrokeReach reach = reaches[index];
        const(Painted)* painted = &graph.structures.blueprint.paintedBy(reach.owner);
        StrokeRun run = painted.strokeRuns.ptr[reach.run];
        Vec4!float center = (reach.motion.inverse() * Vec4!double.origin()).as!float();
        foreach (stroke; painted.strokes.ptr[run.first .. run.first + run.count]) {
            if (stroke.mayBeWithin(center, NODE_RADIUS)) {
                Stroke moved = stroke.moved(reach.motion);
                moved.by = reach.owner.laidBy();
                if (moved.isWithin(Vec4!float.origin(), NODE_RADIUS)) {
                    into.append(moved);
                }
            }
        }
    }
    ranks.release();
    order.release();
    spare.release();
}

struct ChunkLines {
    ColumnChunk[MOST_LINES_AT_CORNER] columns;
    CellBox[MOST_LINES_AT_CORNER] bounds;
    uint[MOST_LINES_AT_CORNER] lines;
    uint count;

    static ChunkLines make(ref const BuildingPlan plan, Corner corner) {
        ChunkLines found;
        foreach (index, line; plan.lines.slice()) {
            if (isOnTouch(line.touch, line.spec, corner)) {
                assert(found.count < MOST_LINES_AT_CORNER);
                ColumnChunk column = ColumnChunk.fromTouch(line.touch, line.spec, corner, plan.dimension);
                found.columns[found.count] = column;
                found.bounds[found.count] = boundsOf(column, plan.dimension);
                found.lines[found.count] = cast(uint) index;
                found.count += 1;
            }
        }
        return found;
    }
}

struct BrushUse {
    uint brush;
    uint chunk;
}

enum PaintWidth : ubyte {
    narrow,
    wide,
}

struct Building {
    void** chunkCells;
    Array!Paint palette;
    Array!Material materials;
    Array!Stroke strokes;
    NodeCells cells;
    PaintWidth width;

    static Building make(ref const BuildingPlan plan) {
        Building building;
        building.cells = NodeCells(plan.dimension);
        building.materials.appendAll(plan.materials.slice());
        building.strokes.appendAll(plan.strokes.slice());
        building.palette.append(Paint.init);
        building.stamp(plan);
        return building;
    }

    void stamp(ref const BuildingPlan plan) {
        Array!BrushUse uses;
        Array!BrushUse spare;
        const(BrushRank)* ranks = plan.ranks.ptr;
        bool isUsedBefore(BrushUse first, BrushUse second) {
            return ranks[first.brush].isBefore(ranks[second.brush]);
        }
        Paint* paints = cast(Paint*) malloc(cells.cellsPerChunk() * Paint.sizeof);
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            ChunkLines found = ChunkLines.make(plan, corner);
            uses.clear();
            foreach (chunk; 0 .. found.count) {
                PlanLine line = plan.lines.ptr[found.lines[chunk]];
                foreach (brush; line.first .. line.first + line.count) {
                    if (plan.brushes.ptr[brush].box.overlaps(found.bounds[chunk])) {
                        uses.append(BrushUse(brush, chunk));
                    }
                }
            }
            if (uses.length > 0) {
                sortStable!isUsedBefore(uses, spare);
                stampChunk(paints, found, uses.slice(), plan.brushes.slice());
                keepChunk(corner, paints[0 .. cells.cellsPerChunk()]);
            }
        }
        free(paints);
        uses.release();
        spare.release();
    }

    void keepChunk(Corner corner, const(Paint)[] paints) {
        size_t cell = 0;
        while (cell < paints.length && paints[cell] == Paint.init) {
            cell += 1;
        }
        if (cell < paints.length) {
            if (chunkCells is null) {
                chunkCells = cast(void**) calloc(CORNER_COUNT, (void*).sizeof);
            }
            if (width == PaintWidth.narrow) {
                keepNarrow(corner, paints);
            }
            if (width == PaintWidth.wide) {
                Paint* kept = cast(Paint*) malloc(paints.length * Paint.sizeof);
                memcpy(kept, paints.ptr, paints.length * Paint.sizeof);
                chunkCells[corner] = kept;
            }
        }
    }

    void keepNarrow(Corner corner, const(Paint)[] paints) {
        ubyte* kept = cast(ubyte*) malloc(paints.length);
        Paint last = Paint.init;
        uint lastIndex = paletteIndex(last);
        foreach (index, paint; paints) {
            if (paint != last) {
                last = paint;
                lastIndex = paletteIndex(paint);
            }
            kept[index] = cast(ubyte) lastIndex;
        }
        if (palette.length > NARROW_PAINTS) {
            free(kept);
            widen();
        } else {
            chunkCells[corner] = kept;
        }
    }

    uint paletteIndex(Paint paint) {
        uint index = 0;
        while (index < palette.length && palette.ptr[index] != paint) {
            index += 1;
        }
        if (index == palette.length) {
            palette.append(paint);
        }
        return index;
    }

    void widen() {
        width = PaintWidth.wide;
        foreach (corner; 0 .. CORNER_COUNT) {
            const(ubyte)* narrow = cast(const(ubyte)*) chunkCells[corner];
            if (narrow !is null) {
                Paint* wide = cast(Paint*) malloc(cells.cellsPerChunk() * Paint.sizeof);
                foreach (cell; 0 .. cells.cellsPerChunk()) {
                    wide[cell] = palette.ptr[narrow[cell]];
                }
                free(chunkCells[corner]);
                chunkCells[corner] = wide;
            }
        }
    }

    Paint paintAt(Corner corner, int cell) const {
        if (chunkCells is null || chunkCells[corner] is null) {
            return Paint.init;
        } else {
            final switch (width) {
                case PaintWidth.narrow:
                    return palette.ptr[(cast(const(ubyte)*) chunkCells[corner])[cell]];
                case PaintWidth.wide:
                    return (cast(const(Paint)*) chunkCells[corner])[cell];
            }
        }
    }

    void stampChunk(Paint* paints, ref const ChunkLines found, const(BrushUse)[] uses, const(Brush)[] brushes) {
        paints[0 .. cells.cellsPerChunk()] = Paint.init;
        foreach (use; uses) {
            const(Brush)* brush = &brushes[use.brush];
            CellBox reach = clippedTo(brush.box, found.bounds[use.chunk]);
            foreach (z; reach.low.z .. reach.high.z + 1) {
                if (brush.rhythm.includes(z)) {
                    foreach (y; reach.low.y .. reach.high.y + 1) {
                        foreach (x; reach.low.x .. reach.high.x + 1) {
                            Paint* held = &paints[cells.cellIndex(found.columns[use.chunk].cellOf(Vec3!int(x, y, z)))];
                            *held = laidOver(*held, brush.paint);
                        }
                    }
                }
            }
        }
    }

    Paint laidOver(Paint under, Paint over) const {
        if (!under.material.exists || under.cover != Cover.over || over.cover == Cover.over) {
            return over;
        } else if (isCoveredBy(over.cover, materials.ptr[under.material.value])) {
            return Paint(over.material, Cover.over, over.by);
        } else {
            return under;
        }
    }

    size_t paintBytes() const {
        size_t bytes = palette.length * Paint.sizeof;
        size_t perCell = ubyte.sizeof;
        if (width == PaintWidth.wide) {
            perCell = Paint.sizeof;
        }
        if (chunkCells !is null) {
            foreach (kept; chunkCells[0 .. CORNER_COUNT]) {
                if (kept !is null) {
                    bytes += cells.cellsPerChunk() * perCell;
                }
            }
        }
        return bytes;
    }

    void release() {
        if (chunkCells !is null) {
            foreach (kept; chunkCells[0 .. CORNER_COUNT]) {
                free(kept);
            }
            free(chunkCells);
            chunkCells = null;
        }
        palette.release();
        materials.release();
        strokes.release();
    }

    bool isStructureAt(Corner corner, Vec3!int cell) const {
        Paint paint = paintAt(corner, cells.cellIndex(cell));
        return paint.material.exists && paint.by == LaidBy.structure;
    }

    Material materialAt(Corner corner, Vec3!int cell, Material existing) const {
        Paint paint = paintAt(corner, cells.cellIndex(cell));
        if (!paint.material.exists || !isCoveredBy(paint.cover, existing)) {
            return existing;
        } else {
            return materials.ptr[paint.material.value];
        }
    }
}

bool isCoveredBy(Cover cover, Material existing) {
    final switch (cover) {
        case Cover.over:
            return true;
        case Cover.intoAir:
            return existing == Material.none;
        case Cover.intoSolid:
            return existing != Material.none;
    }
}

CellBox clippedTo(ref const CellBox box, ref const CellBox bounds) {
    CellBox clipped = bounds;
    foreach (axis; 0 .. 2) {
        clipped.low[axis] = higherOf(box.low[axis], bounds.low[axis]);
        clipped.high[axis] = lowerOf(box.high[axis], bounds.high[axis]);
    }
    if (!box.isEndless) {
        clipped.low.z = higherOf(box.low.z, bounds.low.z);
        clipped.high.z = lowerOf(box.high.z, bounds.high.z);
    }
    return clipped;
}

CellBox boundsOf(ref const ColumnChunk column, ubyte dimension) {
    Vec3!int first = column.columnOf(Vec3!int(0, 0, 0));
    Vec3!int last = column.columnOf(Vec3!int(dimension - 1, dimension - 1, dimension - 1));
    CellBox bounds;
    foreach (axis; 0 .. 3) {
        bounds.low[axis] = lowerOf(first[axis], last[axis]);
        bounds.high[axis] = higherOf(first[axis], last[axis]);
    }
    return bounds;
}
