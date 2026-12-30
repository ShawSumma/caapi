module common.worldgen.plane;

import core.stdc.math : asinh, cosh, exp, fabs, fabsf, log, log1p, sinh, sqrt, tanh;
import base.vector3 : Vec3, dot, unit;
import common.chart : applied, gridJacobian;
import common.node : ChunkLayout;
import geometry.honeycomb : Corner, FACE_COUNT, FACE_DISTANCE, Face, cubeToNode, direction, mirror, nodeToCorner;
import geometry.lorentz : Mat4, Motion, Point, Vec4;

enum double LARGEST_DIRECT_SCALE = 600;
enum float SNAP_TOLERANCE = 0.05f;
enum float SNAP_ALIGNMENT = 0.99f;

struct Plane {
    Vec3!float up;
    float height;

    static Plane ofFace(Face face) {
        return Plane(face.direction, -FACE_DISTANCE);
    }

    static Plane fromNormal(Vec4!float normal) {
        return Plane(normal.spatial().as!double().unit().as!float(), cast(float) asinh(-normal.c[3]));
    }

    Plane opUnary(string op)() const if (op == "-") {
        return Plane(Vec3!float(-up.x, -up.y, -up.z), -height);
    }

    Plane reflectAcross(Face face) const {
        return transformBy(face.mirror);
    }

    Plane snappedToFaces() const {
        Plane snapped = this;
        if (fabsf(fabsf(height) - FACE_DISTANCE) < SNAP_TOLERANCE) {
            foreach (index; 0 .. FACE_COUNT) {
                Face face = cast(Face) index;
                Vec3!float outward = face.direction;
                float along = up.dot(outward);
                if (height < 0 && along > SNAP_ALIGNMENT) {
                    snapped = Plane.ofFace(face);
                } else if (height > 0 && along < -SNAP_ALIGNMENT) {
                    snapped = -Plane.ofFace(face);
                }
            }
        }
        return snapped;
    }

    Plane carriedAlong(const(Face)[] path) const {
        Plane carried = this;
        foreach_reverse (side; path) {
            carried = carried.reflectAcross(side).snappedToFaces();
        }
        return carried;
    }

    Plane transformBy(Motion!float motion) const {
        PlaneMeasure measured = measure();
        Vec4!double moved = motion.as!double() * measured.normal;
        return Plane(moved.spatial().unit().as!float(), measured.distanceTo(motion.inverse() * Point!float.origin()));
    }

    Vec4!double scaledNormal() const {
        return Vec4!double([up.x, up.y, up.z, -tanh(height)]);
    }

    Vec4!double unitNormal() const {
        double grow = cosh(height) / sqrt(cast(double) up.x * up.x + cast(double) up.y * up.y + cast(double) up.z * up.z);
        return Vec4!double([up.x * grow, up.y * grow, up.z * grow, -sinh(height)]);
    }

    PlaneMeasure measure() const {
        double logScale = logCosh(height);
        return PlaneMeasure(scaledNormal(), logScale, exp(logScale));
    }

    float distanceTo(Point!float point) const {
        return measure().distanceTo(point);
    }

    float distanceToChunk(Corner chunk, Vec3!float coord) const {
        return distanceTo(chunkPoint(chunk, coord));
    }

    Vec3!float upAt(Motion!float local) const {
        Vec4!double away = local.inverse().as!double() * scaledNormal();
        return away.spatial().unit().as!float();
    }

    int risingNeighbor(Corner chunk, ref const ChunkLayout layout, Vec3!int cell) const {
        Motion!float local = cellFrame(chunk, layout, cell);
        return neighborToward(chunk, layout, local, upAt(local));
    }
}

Motion!float cellFrame(Corner chunk, ref const ChunkLayout layout, Vec3!int cell) {
    return Motion!float.shiftTo(chunkPoint(chunk, Vec3!float(layout.gridToCube(cell.x + 0.5f), layout.gridToCube(cell.y + 0.5f), layout.gridToCube(cell.z + 0.5f))));
}

int neighborToward(Corner chunk, ref const ChunkLayout layout, Motion!float local, Vec3!float way) {
    Vec3!float toward = applied(gridJacobian(layout, chunk.nodeToCorner * local), way).unit();
    int chosen = 0;
    float steepest = 0;
    foreach (axis; 0 .. 3) {
        if (axis == 0 || fabsf(toward[axis]) > steepest) {
            steepest = fabsf(toward[axis]);
            chosen = cast(int)(2 * axis);
            if (toward[axis] > 0) {
                chosen += 1;
            }
        }
    }
    return chosen;
}

struct PlaneMeasure {
    Vec4!double normal;
    double logScale;
    double scale;

    double sinhDistanceTo(Point!float point) const {
        return sinhDistanceAt(point.v.as!double());
    }

    double sinhDistanceAt(Vec4!double point) const {
        return normal.minkowski(point) * scale;
    }

    float distanceTo(Point!float point) const {
        return cast(float) distanceAt(point.v.as!double());
    }

    double distanceAt(Vec4!double point) const {
        double value = normal.minkowski(point);
        if (logScale < LARGEST_DIRECT_SCALE) {
            return asinh(value * scale);
        } else {
            double magnitude = logScale + log(2 * fabs(value));
            if (value < 0) {
                return -magnitude;
            } else {
                return magnitude;
            }
        }
    }
}

Point!float chunkPoint(Corner chunk, Vec3!float coord) {
    return cubePoint(chunk.cubeToNode, coord);
}

pragma(inline, true) Point!float cubePoint(Mat4!float cubeToNode, Vec3!float coord) {
    return (cubeToNode * Vec4!float([coord.x, coord.y, coord.z, 1.0f])).toPoint();
}

Vec4!double footOn(Vec4!double normal, Vec4!double point) {
    double over = normal.minkowski(point);
    return (point - normal * over) * (1.0 / sqrt(1.0 + over * over));
}

double logCosh(double x) {
    double size = fabs(x);
    return size + log1p(exp(-2 * size)) - log(2.0);
}
