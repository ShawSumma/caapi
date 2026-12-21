module plugins.game.thrown;

import core.stdc.math : ceilf, floorf;
import base.maybe : MaybeIndex;
import base.numbers : higherOf;
import base.units : Acceleration, Length, Time;
import base.vector3 : Vec3, magnitude, minus, scaled;
import common.character.controller : movedBy;
import common.character.features : CellRange, LocalFrame, gridPoint, isInsideGrid, visitCells;
import common.graph : Graph;
import common.material : MaterialSet, has;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.gravity : Gravity, gravityAt, isGravityKnown;
import geometry.honeycomb : Face, nodeToCorner;

enum Length THROWN_STEP = Length(0.02f);

struct SolidProbe {
    MaterialSet solid;
    uint solidCells;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange) {
        Vec3!float grid = gridPoint(graph.layout, slot.corner.nodeToCorner * frame.toBody.inverse());
        if (isInsideGrid(grid, graph.layout.dimension) && graph.chunks.at(slot).state == ChunkState.populated) {
            size_t cell = cellIndex(graph.layout.dimension, cast(int) floorf(grid.x), cast(int) floorf(grid.y), cast(int) floorf(grid.z));
            if (solid.has(graph.chunks.at(slot).voxels.at(cell))) {
                solidCells += 1;
            }
        }
    }
}

enum ThrownMotion : ubyte {
    flying,
    resting,
    gone,
}

ThrownMotion flown(ref const Graph graph, ref Position position, ref Vec3!float velocity, MaterialSet solid, Acceleration gravity, Time dt) {
    uint substeps = higherOf(cast(uint) ceilf(velocity.magnitude * dt.value / THROWN_STEP.value), 1u);
    float each = dt.value / substeps;
    uint step = 0;
    ThrownMotion motion = ThrownMotion.flying;
    while (step < substeps && motion == ThrownMotion.flying) {
        MaybeIndex!uint slot = graph.slotOf(position.node);
        if (!slot.exists) {
            motion = ThrownMotion.gone;
        } else {
            if (graph.isGravityKnown(slot.value)) {
                Gravity pull = graph.gravityAt(position);
                velocity = velocity.minus(pull.up.scaled(pull.strength * gravity.value * each));
            }
            Position next = graph.movedBy(position, velocity.scaled(each));
            SolidProbe probe = SolidProbe(solid);
            visitCells(graph, next, Length(0), probe);
            if (probe.solidCells > 0) {
                motion = ThrownMotion.resting;
            } else {
                position = next;
            }
        }
        step += 1;
    }
    return motion;
}
