module common.worldgen.grown;

import core.stdc.math : asin, asinh, cos, cosh, fabs, sin, sinh;
import core.stdc.stdlib : calloc;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, clamped;
import base.readiness : Readiness;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : ALL_FACES, NodeId, farthestFaceBeyond;
import common.view : GraphView;
import common.worldgen.climate : Climate, CubeClimate, ensureCubeClimate, reliefSlack;
import common.worldgen.horospheres : ChunkPoint, Fill, Ground, Grounds, HorosphereId, chunkPointOf, ensureGrounds;
import common.worldgen.palette : GroundDress, Palette, highestBy, lowestBy;
import common.worldgen.plane : Plane, cubePoint, footOn;
import common.worldgen.store : isCleared;
import common.worldgen.strokes : Stroke, StrokeForm;
import common.worldgen.structure : edgeCells, edgeLength;
import common.material : Material;
import common.worldgen.greattree : GreatTree, SUNK_CELLS, grownTree;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, cubeToNode, mirror;
import geometry.lorentz : Motion, Point, Vec4;

enum uint MOST_GROWN_STROKES = 96;
enum uint MOST_NODE_STROKES = 384;
enum uint KEPT_NODES = 64;
enum ulong GROWN_SALT = 0x4752_4F57_4E54_5245;
enum uint SURFACE_PASSES = 1;
enum float STEEPEST_ROOTED = 0.5f;
enum double SETTLED_CELLS = 0.5;
enum double LEAST_TURNED = 1e-9;

struct NodeTrees {
    NodeId node;
    HorosphereId ground;
    Plane surface;
    const(void)* world;
    Stroke[MOST_NODE_STROKES] strokes;
    ulong[MOST_NODE_STROKES] owners;
    uint count;
    ulong growing;
    Readiness state;

    void add(Stroke stroke) {
        if (count < MOST_NODE_STROKES) {
            strokes[count] = stroke;
            owners[count] = growing;
            count += 1;
        }
    }
}

struct KeptTrees {
    NodeTrees[KEPT_NODES] items;
    uint next;
}

struct Visit {
    uint slot;
    Motion!double motion;
}

struct Rooted {
    Vec4!double at;
    Vec4!double up;
    Vec4!double across;
    Vec4!double along;
}

struct Hand {
    NodeTrees* trees;
    SplitMix* draw;
    Motion!double motion;
    Vec4!double normal;
    double cell;
    Vec4!double at;
    Vec4!double heading;
    Vec4!double across;
    Vec4!double above;

    double unit() const {
        return (cast(SplitMix*) draw).roll();
    }

    Hand forward(double cells) const {
        Hand made = cast(Hand) this;
        made.at = pointAlong(at, heading, cells * cell);
        made.heading = headingAlong(at, heading, cells * cell);
        return made;
    }

    Hand turned(Vec4!double from, Vec4!double toward, double degrees) const {
        Hand made = cast(Hand) this;
        made.heading = rotated(heading, from, toward, degrees * RADIANS_PER_DEGREE);
        made.across = rotated(across, from, toward, degrees * RADIANS_PER_DEGREE);
        made.above = rotated(above, from, toward, degrees * RADIANS_PER_DEGREE);
        return made;
    }

    Hand rolled(double degrees) const {
        return turned(across, above, degrees);
    }

    Hand tilted(double degrees) const {
        return turned(heading, above, degrees);
    }

    Hand wandered(double yaw, double pitch) const {
        return turned(heading, across, yaw).tilted(pitch);
    }

    Hand steered(double elevation, double rate) const {
        Vec4!double up = (normal + at * normal.minkowski(at)).toNormal().v;
        double rise = up.minkowski(heading);
        Vec4!double level = up - heading * rise;
        if (!(level.minkowski(level) > LEAST_TURNED)) {
            return cast(Hand) this;
        } else {
            return turned(heading, level.toNormal().v, clamped(elevation - asin(clamped(rise, -1.0, 1.0)) / RADIANS_PER_DEGREE, -rate, rate));
        }
    }

    void stroke(Material material, double cells, double from, double to, StrokeForm form) const {
        (cast(NodeTrees*) trees).add(Stroke.between(motion * at, motion * heading, cells * cell, cast(float)(from * cell), cast(float)(to * cell), material, form));
    }

    Hand limb(Material material, double cells, double from, double to) const {
        stroke(material, cells, from, to, StrokeForm.solid);
        return forward(cells);
    }

    void leafy(Material material, double cells, double radius) const {
        stroke(material, cells, radius, radius, StrokeForm.leafy);
    }

    Hand begun(double length, double radius) const {
        return cast(Hand) this;
    }

    Hand deeper() const {
        return cast(Hand) this;
    }
}

Vec4!double rotated(Vec4!double turned, Vec4!double from, Vec4!double toward, double angle) {
    double along = turned.minkowski(from);
    double aside = turned.minkowski(toward);
    return turned + from * (along * (cos(angle) - 1) - aside * sin(angle)) + toward * (along * sin(angle) + aside * (cos(angle) - 1));
}

Vec4!double pointAlong(Vec4!double from, Vec4!double heading, double distance) {
    return from * cosh(distance) + heading * sinh(distance);
}

Vec4!double headingAlong(Vec4!double from, Vec4!double heading, double distance) {
    return from * sinh(distance) + heading * cosh(distance);
}

Vec4!double levelAxis(Vec4!double at, Vec4!double up, Vec4!double other, uint first) {
    immutable Vec4!double[3] axes = [Vec4!double([1, 0, 0, 0]), Vec4!double([0, 1, 0, 0]), Vec4!double([0, 0, 1, 0])];
    Vec4!double best = axes[first];
    double longest = 0;
    foreach (turn; 0 .. 3) {
        Vec4!double axis = axes[(first + turn) % 3];
        Vec4!double level = axis + at * axis.minkowski(at) - up * axis.minkowski(up) - other * axis.minkowski(other);
        double length = level.minkowski(level);
        if (length > longest) {
            longest = length;
            best = level;
        }
    }
    return best.toNormal().v;
}

Rooted rootedAt(Vec4!double at, Vec4!double normal) {
    double over = normal.minkowski(at);
    Vec4!double up = (normal + at * over).toNormal().v;
    Vec4!double none = Vec4!double([0, 0, 0, 0]);
    Vec4!double across = levelAxis(at, up, none, 0);
    return Rooted(at, up, across, levelAxis(at, up, across, 1));
}

void growTree(ref NodeTrees trees, ref const Rooted root, Vec4!double normal, ref const GreatTree tree, double cell, ref SplitMix draw, Motion!double motion) {
    if (trees.count + tree.strokes() <= MOST_NODE_STROKES) {
        grownTree(Hand(&trees, &draw, motion, normal, cell, root.at, root.up, root.across, root.along), tree);
    }
}

bool mayRootIn(ref GraphView view, uint slot, ref const Ground ground, double over) {
    float relief = view.ensureState(slot).climate.climate(view.palette).shaped(view.palette, ground.dress).relief;
    return over - NODE_RADIUS < relief + STEEPEST_ROOTED && over + NODE_RADIUS > relief - STEEPEST_ROOTED;
}

void tryRoot(ref NodeTrees trees, ref GraphView view, ref const Visit visit, ref const Ground ground, Vec4!double normal, Vec4!double centerFoot, double within, double cell, uint attempt) {
    const(Palette)* palette = &view.palette();
    const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
    ulong plant = view.idAt(visit.slot).spice() ^ GROWN_SALT ^ ((attempt + 1) * FIBONACCI_MULTIPLIER) ^ ground.dress.value;
    SplitMix draw = SplitMix(plant);
    trees.growing = plant;
    Corner corner = cast(Corner)(draw.next() % CORNER_COUNT);
    Vec3!float spot = Vec3!float(draw.roll(), draw.roll(), draw.roll());
    Vec4!double seed = cubePoint(corner.cubeToNode, spot).v.as!double();
    Vec4!double foot = footOn(normal, seed);
    if (-centerFoot.minkowski(visit.motion * foot) <= cosh(within)) {
        Vec4!double at = seed;
        Climate here;
        foreach (pass; 0 .. SURFACE_PASSES + 1) {
            ChunkPoint spotted = chunkPointOf(Point!float(at.as!float()));
            here = view.ensureCubeClimate(visit.slot, spotted.corner).roughAt(spotted.coords, *palette).shaped(*palette, ground.dress);
            if (pass < SURFACE_PASSES) {
                at = pointAlong(foot, normal, here.relief);
            }
        }
        double settled = fabs(asinh(normal.minkowski(at)) - here.relief);
        if (settled < SETTLED_CELLS * cell && here.relief > dress.seaLevel && !farthestFaceBeyond(Point!float(at.as!float()), ALL_FACES).exists) {
            MaybeIndex!uint tree = dress.grownAt(here.wetness, here.relief, draw.next());
            if (tree.exists && !view.isCleared(visit.slot, chunkPointOf(Point!float(at.as!float())).corner, ground.horosphere)) {
                Rooted root = rootedAt(at, normal);
                growTree(trees, root, normal, palette.greatTrees.ptr[tree.value], cell, draw, visit.motion);
            }
        }
    }
}

bool isSeen(ref const GraphView view, const(Visit)[] visits, NodeId id) {
    size_t index = 0;
    while (index < visits.length && view.idAt(visits[index].slot) != id) {
        index += 1;
    }
    return index < visits.length;
}

void rootAround(ref NodeTrees trees, ref GraphView view, uint slot, ref const Ground ground, double cell) {
    const(GroundDress)* dress = &view.palette.dresses.ptr[ground.dress.value];
    double within = dress.spread * cell + NODE_RADIUS;
    Vec4!double center = Vec4!double.origin();
    Vec4!double normal = ground.surface.unitNormal();
    Vec4!double centerFoot = footOn(normal, center);
    double nodeWithin = cosh(within + NODE_RADIUS);
    double ballWithin = cosh(dress.canopy * cell + 2 * NODE_RADIUS);
    double centerOver = asinh(normal.minkowski(center));
    double highest = centerOver + 2 * NODE_RADIUS + SUNK_CELLS * cell;
    double lowest = centerOver - dress.canopy * cell - 2 * NODE_RADIUS;
    Array!Visit visits;
    visits.append(Visit(slot, Motion!double.identity()));
    size_t next = 0;
    while (next < visits.length) {
        Visit visit = visits.ptr[next];
        next += 1;
        if (mayRootIn(view, visit.slot, ground, asinh(normal.minkowski(visit.motion * Vec4!double.origin())))) {
            Vec4!double normalThere = visit.motion.inverse() * normal;
            foreach (attempt; 0 .. dress.grownTries) {
                tryRoot(trees, view, visit, ground, normalThere, centerFoot, within, cell, attempt);
            }
        }
        foreach (index; 0 .. FACE_COUNT) {
            Face side = cast(Face) index;
            Motion!double motion = visit.motion * side.mirror.as!double();
            Vec4!double middle = motion * Vec4!double.origin();
            double over = asinh(normal.minkowski(middle));
            if (-center.minkowski(middle) <= ballWithin && -centerFoot.minkowski(footOn(normal, middle)) <= nodeWithin && over < highest && over > lowest) {
                uint beside = view.ensureNeighborSlot(visit.slot, side);
                if (!isSeen(view, visits.slice(), view.idAt(beside))) {
                    visits.append(Visit(beside, motion));
                }
            }
        }
    }
    visits.release();
}

const(NodeTrees)* ensureNodeTrees(ref GraphView view, uint slot, ref const Ground ground, double cell) {
    if (view.keptTrees is null) {
        view.keptTrees = cast(KeptTrees*) calloc(1, KeptTrees.sizeof);
    }
    NodeTrees[] keptTrees = view.keptTrees.items[];
    NodeId node = view.idAt(slot);
    const(void)* world = view.graph;
    uint index = 0;
    while (index < KEPT_NODES && !(keptTrees[index].state == Readiness.ready && keptTrees[index].node == node && keptTrees[index].ground == ground.horosphere && keptTrees[index].world is world && keptTrees[index].surface == ground.surface)) {
        index += 1;
    }
    if (index == KEPT_NODES) {
        index = view.keptTrees.next;
        view.keptTrees.next = (view.keptTrees.next + 1) % KEPT_NODES;
        NodeTrees* made = &keptTrees[index];
        made.node = node;
        made.ground = ground.horosphere;
        made.surface = ground.surface;
        made.world = world;
        made.count = 0;
        made.state = Readiness.pending;
        rootAround(*made, view, slot, ground, cell);
        if (!view.isBlocked) {
            made.state = Readiness.ready;
        }
    }
    return &keptTrees[index];
}

bool hasTrees(ref const Ground ground, ref const Palette palette) {
    return ground.fill == Fill.terrain && ground.dress.exists && palette.dresses.ptr[ground.dress.value].canopy > 0;
}

bool isAmongTrees(ref const Ground ground, Corner chunk, ref const CubeClimate climate, double cell, ref const Palette palette) {
    if (!hasTrees(ground, palette)) {
        return false;
    } else {
        double over = ground.surface.distanceToChunk(chunk, Vec3!float(0.5f, 0.5f, 0.5f));
        float highest = palette.highestBy(ground.dress, climate.highest.relief, climate.lowest.strata, climate.highest.strata);
        float lowest = palette.lowestBy(ground.dress, climate.lowest.relief, climate.lowest.strata, climate.highest.strata);
        return over - CUBE_RADIUS < highest + palette.dresses.ptr[ground.dress.value].canopy * cell && over + CUBE_RADIUS > lowest - SUNK_CELLS * cell;
    }
}

double cellLengthOf(ref const GraphView view) {
    return edgeLength(view.layout).value / edgeCells(view.layout.dimension);
}

Maybe!ulong grownPlantAt(ref GraphView view, uint slot, Vec4!float point) {
    Grounds grounds = view.ensureGrounds(slot);
    Maybe!ulong plant;
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (!plant.exists && hasTrees(ground, view.palette)) {
            const(NodeTrees)* trees = ensureNodeTrees(view, slot, ground, view.cellLengthOf());
            uint index = 0;
            while (index < trees.count && !trees.strokes[index].holds(point, 0)) {
                index += 1;
            }
            if (index < trees.count) {
                plant = Maybe!ulong.of(trees.owners[index]);
            }
        }
    }
    return plant;
}

Array!Stroke grownNear(ref GraphView view, uint slot, Corner chunk, ref const Grounds grounds, ref const CubeClimate climate) {
    Array!Stroke grown;
    double cell = view.cellLengthOf();
    Vec4!float center = cubeCenter(chunk).v;
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (isAmongTrees(ground, chunk, climate, cell, view.palette)) {
            const(NodeTrees)* trees = ensureNodeTrees(view, slot, ground, cell);
            foreach (ref stroke; trees.strokes[0 .. trees.count]) {
                if (grown.length < MOST_GROWN_STROKES && stroke.isWithin(center, CUBE_RADIUS)) {
                    grown.append(stroke);
                }
            }
        }
    }
    return grown;
}
