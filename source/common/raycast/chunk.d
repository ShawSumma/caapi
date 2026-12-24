module common.raycast.chunk;

import core.stdc.math : fabsf;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.vector3 : Vec3;
import common.material : MaterialSet, has;
import common.node : ChunkLayout, Voxels, cellIndex;
import geometry.cube : AXIS_COUNT, Axis, Cell, Sign;
import geometry.ray : Ray;

enum float PARALLEL_TOLERANCE = 1e-6f;
enum float SEAM_OVERLAP = 1e-6f;

struct ChunkRayCastHit {
    float tanhDistance;
    Cell voxelCoords;
    Axis faceAxis;
    Sign faceSign;
}

Maybe!ChunkRayCastHit castThroughChunk(const Voxels voxels, ChunkLayout layout, Ray ray, float limit, MaterialSet hits) {
    if (voxels.isUniform() && !hits.has(voxels.fill)) {
        return Maybe!ChunkRayCastHit.init;
    } else {
        GridWalk walk = GridWalk(ray, layout, hits);
        return walk.run(voxels, limit);
    }
}

struct Span {
    float entry;
    float exit;
    Maybe!uint axis;
}

struct GridWalk {
    float[4] start;
    float[4] heading;
    ChunkLayout layout;
    Vec3!int steps;
    MaterialSet hits;

    this(Ray ray, ChunkLayout chosen, MaterialSet hitting) {
        start = ray.start.v.c;
        heading = ray.heading.v.c;
        layout = chosen;
        hits = hitting;
        foreach (axis; 0 .. AXIS_COUNT) {
            float along = heading[axis] * start[3];
            float drift = start[axis] * heading[3];
            float rate = along - drift;
            if (fabsf(rate) <= PARALLEL_TOLERANCE * (fabsf(along) + fabsf(drift))) {
                steps[axis] = 0;
            } else if (rate > 0) {
                steps[axis] = 1;
            } else {
                steps[axis] = -1;
            }
        }
    }

    Maybe!float crossing(size_t axis, float wall) const {
        float t = (wall * start[3] - start[axis]) / (heading[axis] - wall * heading[3]);
        if (t >= 0 && t < 1) {
            return Maybe!float.of(t);
        } else {
            return Maybe!float.init;
        }
    }

    Maybe!float wallCrossing(size_t axis, int wall) const {
        return crossing(axis, layout.gridToKlein(wall));
    }

    Maybe!float nextWall(size_t axis, int cell, float now) const {
        if (steps[axis] == 0) {
            return Maybe!float.init;
        } else {
            int wall = cell;
            if (steps[axis] > 0) {
                wall += 1;
            }
            Maybe!float t = wallCrossing(axis, wall);
            if (t.exists && t.value >= now) {
                return t;
            } else {
                return Maybe!float.init;
            }
        }
    }

    int cellAlong(size_t axis, float t) const {
        float klein = (start[axis] + t * heading[axis]) / (start[3] + t * heading[3]);
        float grid = layout.kleinToGrid(klein);
        if (grid < 0) {
            return 0;
        } else {
            return lowerOf(cast(int) grid, layout.dimension - 1);
        }
    }

    Maybe!ChunkRayCastHit run(ref const Voxels voxels, float limit) const {
        Span span = Span(0, limit);
        float size = layout.gridToKlein(layout.dimension);
        uint crossed = 0;
        while (crossed < AXIS_COUNT && isMeeting(crossed, size, span)) {
            crossed += 1;
        }
        if (crossed < AXIS_COUNT || !(span.entry < span.exit)) {
            return Maybe!ChunkRayCastHit.init;
        } else {
            Vec3!int cell;
            foreach (axis; 0 .. AXIS_COUNT) {
                cell[axis] = cellAlong(axis, span.entry);
            }
            if (span.axis.exists && steps[span.axis.value] > 0) {
                cell[span.axis.value] = 0;
            } else if (span.axis.exists) {
                cell[span.axis.value] = layout.dimension - 1;
            }
            if (span.axis.exists && isFilled(voxels, cell)) {
                return hitAt(span.entry, cell, span.axis.value);
            } else {
                return walkFrom(voxels, cell, span.entry, span.exit);
            }
        }
    }

    bool isMeeting(uint axis, float size, ref Span span) const {
        float klein = start[axis] / start[3];
        float past = -klein;
        float ahead = klein - size;
        int nearWall = layout.dimension;
        float farWall = -SEAM_OVERLAP;
        if (steps[axis] > 0) {
            past = klein - size;
            ahead = -klein;
            nearWall = 0;
            farWall = size + SEAM_OVERLAP;
        }
        if (steps[axis] == 0) {
            return !(klein < -SEAM_OVERLAP || klein > size + SEAM_OVERLAP);
        } else if (past > SEAM_OVERLAP) {
            return false;
        } else {
            Maybe!float far = crossing(axis, farWall);
            if (far.exists) {
                span.exit = lowerOf(far.value, span.exit);
            }
            return !(ahead > 0) || isEntering(axis, nearWall, span);
        }
    }

    bool isEntering(uint axis, int wall, ref Span span) const {
        Maybe!float near = wallCrossing(axis, wall);
        if (near.exists && near.value > span.entry) {
            span.entry = near.value;
            span.axis = Maybe!uint.of(axis);
        }
        return near.exists;
    }

    Maybe!ChunkRayCastHit walkFrom(ref const Voxels voxels, Vec3!int first, float entry, float exit) const {
        Vec3!int cell = first;
        Vec3!(Maybe!float) next;
        foreach (axis; 0 .. AXIS_COUNT) {
            next[axis] = nextWall(axis, cell[axis], entry);
        }
        Maybe!ChunkRayCastHit hit;
        Maybe!uint nearest = nearestOf(next);
        while (nearest.exists) {
            uint axis = nearest.value;
            float t = next[axis].value;
            cell[axis] += steps[axis];
            if (!(t < exit)) {
                nearest = Maybe!uint.init;
            } else if (cell[axis] < 0 || cell[axis] >= layout.dimension) {
                cell[axis] -= steps[axis];
                next[axis] = Maybe!float.init;
                nearest = nearestOf(next);
            } else if (isFilled(voxels, cell)) {
                hit = hitAt(t, cell, axis);
                nearest = Maybe!uint.init;
            } else {
                next[axis] = nextWall(axis, cell[axis], t);
                nearest = nearestOf(next);
            }
        }
        return hit;
    }

    bool isFilled(ref const Voxels voxels, Vec3!int cell) const {
        return hits.has(voxels.at(cellIndex(layout.dimension, cell.x, cell.y, cell.z)));
    }

    Maybe!ChunkRayCastHit hitAt(float t, Vec3!int cell, size_t axis) const {
        Cell coords = cell.as!ubyte();
        Sign face = Sign.plus;
        if (steps[axis] > 0) {
            face = Sign.minus;
        }
        return Maybe!ChunkRayCastHit.of(ChunkRayCastHit(t, coords, cast(Axis) axis, face));
    }
}

Maybe!uint nearestOf(Vec3!(Maybe!float) crossings) {
    Maybe!uint nearest;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (crossings[axis].exists && (!nearest.exists || crossings[axis].value < crossings[nearest.value].value)) {
            nearest = Maybe!uint.of(axis);
        }
    }
    return nearest;
}
