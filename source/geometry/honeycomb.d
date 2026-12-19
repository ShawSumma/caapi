module geometry.honeycomb;

import core.math : sqrt;
import base.numbers : acoshAtCompileTime, asinhAtCompileTime, higherOf;
import base.vector3 : Vec3;
import geometry.cube : AxisMap;
import geometry.lorentz : Mat4, Motion, Normal, Point, Vec4;

enum uint FACE_COUNT = 12;
enum uint CORNER_COUNT = 20;

enum Face : ubyte {
    first,
    last = FACE_COUNT - 1,
}

enum Corner : ubyte {
    first,
    last = CORNER_COUNT - 1,
}

enum double ORTHOGONAL_TOLERANCE = 1e-12;
enum double GOLDEN = 1.6180339887498948482;
enum float BEYOND_TOLERANCE = 1e-6f;

struct Honeycomb {
    Normal!float[FACE_COUNT] normals;
    Motion!float[FACE_COUNT] mirrors;
    Motion!double[FACE_COUNT] exactMirrors;
    Vec3!float[FACE_COUNT] directions;
    Vec3!float[FACE_COUNT] references;
    Face[FACE_COUNT] opposites;
    ushort[FACE_COUNT] adjacent;
    Face[3][CORNER_COUNT] cornerFaces;
    Corner[3][CORNER_COUNT] across;
    AxisMap[3][CORNER_COUNT] axisMaps;
    Motion!float[CORNER_COUNT] cornerToNode;
    Motion!float[CORNER_COUNT] nodeToCorner;
    Point!float[CORNER_COUNT] cubeCenters;
    float cubeScale;
    float coshNodeRadius;
    float coshCubeRadius;
    float coshCubeGridRadius;
    float sinhFaceDistance;

    static Honeycomb make() {
        Honeycomb h;
        Normal!double[FACE_COUNT] normals = faceNormals();
        foreach (face; 0 .. FACE_COUNT) {
            h.normals[face] = normals[face].as!float();
            h.exactMirrors[face] = Motion!double.reflection(normals[face]);
            h.mirrors[face] = h.exactMirrors[face].as!float();
            Vec3!double spatial = normals[face].v.spatial();
            double length = sqrt(spatial.x * spatial.x + spatial.y * spatial.y + spatial.z * spatial.z);
            h.directions[face] = Vec3!float(cast(float)(spatial.x / length), cast(float)(spatial.y / length), cast(float)(spatial.z / length));
            h.sinhFaceDistance = cast(float)(normals[face].v.c[3]);
            foreach (other; 0 .. FACE_COUNT) {
                double product = normals[face].minkowski(normals[other].v);
                if (product * product < ORTHOGONAL_TOLERANCE) {
                    h.adjacent[face] |= cast(ushort)(1u << other);
                }
            }
            h.opposites[face] = mostAntiparallel(normals, face);
        }
        uint corners = 0;
        foreach (a; 0 .. FACE_COUNT) {
            foreach (b; a + 1 .. FACE_COUNT) {
                foreach (c; b + 1 .. FACE_COUNT) {
                    if (h.isAdjacent(a, b) && h.isAdjacent(b, c) && h.isAdjacent(a, c)) {
                        h.cornerFaces[corners] = [cast(Face) a, cast(Face) b, cast(Face) c];
                        corners += 1;
                    }
                }
            }
        }
        assert(corners == CORNER_COUNT);
        Point!double[CORNER_COUNT] cornerPoints;
        Motion!double[CORNER_COUNT] frames;
        foreach (corner; 0 .. CORNER_COUNT) {
            Face[3] faces = h.cornerFaces[corner];
            frames[corner] = cornerFrame(normals[faces[0]], normals[faces[1]], normals[faces[2]]);
            cornerPoints[corner] = frames[corner] * Point!double.origin();
            h.cornerToNode[corner] = frames[corner].as!float();
            h.nodeToCorner[corner] = frames[corner].inverse().as!float();
            h.cubeCenters[corner] = cornerPoints[corner].midpoint(Point!double.origin()).as!float();
            foreach (axis; 0 .. 3) {
                h.across[corner][axis] = h.cornerAcross(faces, axis);
                h.axisMaps[corner][axis] = AxisMap.between(h.acrossFaces(faces, axis), h.cornerFaces[h.across[corner][axis]]);
            }
        }
        foreach (face; 0 .. FACE_COUNT) {
            h.references[face] = referenceIn(h.directions[face], cornerPoints[h.firstCornerOn(cast(Face) face)]);
        }
        Vec4!double centerInCorner = frames[0].inverse() * Vec4!double.origin();
        double toCube = centerInCorner.c[0] / centerInCorner.c[3];
        h.cubeScale = cast(float) toCube;
        h.coshNodeRadius = cast(float) -cornerPoints[0].minkowski(Vec4!double.origin());
        Point!double center = cornerPoints[0].midpoint(Point!double.origin());
        Point!double gridCenter = (frames[0] * Vec4!double([0.5 * toCube, 0.5 * toCube, 0.5 * toCube, 1])).toPoint();
        double farthest = 1;
        double farthestFromGrid = 1;
        foreach (cubeCorner; 0 .. 8) {
            Point!double point = (frames[0] * Vec4!double([(cubeCorner & 1) * toCube, ((cubeCorner >> 1) & 1) * toCube, ((cubeCorner >> 2) & 1) * toCube, 1])).toPoint();
            farthest = higherOf(farthest, center.coshDistance(point));
            farthestFromGrid = higherOf(farthestFromGrid, gridCenter.coshDistance(point));
        }
        h.coshCubeRadius = cast(float) farthest;
        h.coshCubeGridRadius = cast(float) farthestFromGrid;
        return h;
    }

    bool isAdjacent(size_t a, size_t b) const {
        return (adjacent[a] & (1u << b)) != 0;
    }

    Corner cornerAcross(Face[3] faces, size_t axis) const {
        Face[3] swapped = acrossFaces(faces, axis);
        uint corner = 0;
        while (corner < CORNER_COUNT && !isSameFaceSet(cornerFaces[corner], swapped)) {
            corner += 1;
        }
        assert(corner < CORNER_COUNT);
        return cast(Corner) corner;
    }

    Face[3] acrossFaces(Face[3] faces, size_t axis) const {
        uint candidate = 0;
        while (candidate < FACE_COUNT && !(candidate != faces[axis] && isAdjacent(candidate, faces[(axis + 1) % 3]) && isAdjacent(candidate, faces[(axis + 2) % 3]))) {
            candidate += 1;
        }
        assert(candidate < FACE_COUNT);
        Face[3] swapped = [faces[0], faces[1], faces[2]];
        swapped[axis] = cast(Face) candidate;
        return swapped;
    }

    uint firstCornerOn(Face face) const {
        uint corner = 0;
        while (cornerFaces[corner][0] != face && cornerFaces[corner][1] != face && cornerFaces[corner][2] != face) {
            corner += 1;
        }
        return corner;
    }
}

Normal!double[FACE_COUNT] faceNormals() {
    double rootFive = sqrt(5.0);
    double a = sqrt(1 / (1 - 1 / rootFive));
    double b = a / sqrt(rootFive);
    double length = sqrt(1 + GOLDEN * GOLDEN);
    Normal!double[FACE_COUNT] normals;
    foreach (face; 0 .. FACE_COUNT) {
        size_t placement = (5 - face % 3) % 3;
        size_t signs = face / 3;
        double first = 1;
        if ((signs & 1) != 0) {
            first = -1;
        }
        double second = GOLDEN;
        if ((signs & 2) != 0) {
            second = -GOLDEN;
        }
        Vec3!double direction = Vec3!double(0, 0, 0);
        direction[(placement + 1) % 3] = first / length;
        direction[(placement + 2) % 3] = second / length;
        normals[face] = Normal!double(Vec4!double([a * direction.x, a * direction.y, a * direction.z, b]));
    }
    return normals;
}

Face mostAntiparallel(ref const Normal!double[FACE_COUNT] normals, size_t face) {
    size_t opposite = face;
    double lowest = 0;
    foreach (other; 0 .. FACE_COUNT) {
        double product = normals[face].minkowski(normals[other].v);
        if (product < lowest) {
            lowest = product;
            opposite = other;
        }
    }
    return cast(Face) opposite;
}

Motion!double cornerFrame(Normal!double a, Normal!double b, Normal!double c) {
    double distance = a.v.c[3];
    Point!double corner = (Vec4!double.origin() + (a.v + b.v + c.v) * distance).toPoint();
    return Motion!double.fromFrame([-a, -b, -c], corner);
}

Vec3!float referenceIn(Vec3!float direction, Point!double corner) {
    Vec3!double point = corner.v.spatial();
    double along = point.x * direction.x + point.y * direction.y + point.z * direction.z;
    Vec3!double reference = Vec3!double(point.x - along * direction.x, point.y - along * direction.y, point.z - along * direction.z);
    double length = sqrt(reference.x * reference.x + reference.y * reference.y + reference.z * reference.z);
    return Vec3!float(cast(float)(reference.x / length), cast(float)(reference.y / length), cast(float)(reference.z / length));
}

bool isSameFaceSet(Face[3] a, Face[3] b) {
    uint matched = 0;
    foreach (face; a) {
        if (face == b[0] || face == b[1] || face == b[2]) {
            matched += 1;
        }
    }
    return matched == 3;
}

immutable Honeycomb HONEYCOMB = Honeycomb.make();

enum float NODE_RADIUS = cast(float) acoshAtCompileTime(HONEYCOMB.coshNodeRadius);
enum float CUBE_RADIUS = cast(float) acoshAtCompileTime(HONEYCOMB.coshCubeRadius);
enum float CUBE_GRID_RADIUS = cast(float) acoshAtCompileTime(HONEYCOMB.coshCubeGridRadius);
enum float FACE_DISTANCE = cast(float) asinhAtCompileTime(HONEYCOMB.sinhFaceDistance);

Normal!float normal(Face face) {
    return HONEYCOMB.normals[face];
}

Motion!float mirror(Face face) {
    return HONEYCOMB.mirrors[face];
}

Motion!double exactMirror(Face face) {
    return HONEYCOMB.exactMirrors[face];
}

bool isAdjacentTo(Face a, Face b) {
    return HONEYCOMB.isAdjacent(a, b);
}

ushort adjacentFaces(Face face) {
    return HONEYCOMB.adjacent[face];
}

ushort faceBit(Face face) {
    return cast(ushort)(1u << face);
}

Face opposite(Face face) {
    return HONEYCOMB.opposites[face];
}

Vec3!float direction(Face face) {
    return HONEYCOMB.directions[face];
}

Vec3!float reference(Face face) {
    return HONEYCOMB.references[face];
}

bool isBeyond(Face face, Point!float point) {
    return HONEYCOMB.normals[face].minkowski(point.v) > BEYOND_TOLERANCE * point.v.c[3];
}

Face[3] faces(Corner corner) {
    return HONEYCOMB.cornerFaces[corner];
}

bool isOnFace(Corner corner, Face face) {
    Face[3] held = HONEYCOMB.cornerFaces[corner];
    return held[0] == face || held[1] == face || held[2] == face;
}

Corner[3] across(Corner corner) {
    return HONEYCOMB.across[corner];
}

AxisMap[3] axisMaps(Corner corner) {
    return HONEYCOMB.axisMaps[corner];
}

Motion!float cornerToNode(Corner corner) {
    return HONEYCOMB.cornerToNode[corner];
}

Motion!float nodeToCorner(Corner corner) {
    return HONEYCOMB.nodeToCorner[corner];
}

Mat4!float cubeToNode(Corner corner) {
    return HONEYCOMB.cornerToNode[corner].m * Mat4!float.scaling(HONEYCOMB.cubeScale);
}

float cubeScale() {
    return HONEYCOMB.cubeScale;
}

Point!float cubeCenter(Corner corner) {
    return HONEYCOMB.cubeCenters[corner];
}
