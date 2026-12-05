module common.worldgen.grown;

import core.stdc.math : asinh, cos, cosh, fabs, sin, sinh, sqrt, tanh;
import base.array : Array;
import base.flags : Readiness;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : ALL_FACES, NodeId, farthestFaceBeyond;
import common.view : GraphView;
import common.worldgen.climate : Climate, CubeClimate, reliefSlack;
import common.worldgen.horospheres : ChunkPoint, Fill, Ground, Grounds, HorosphereId, chunkPointOf, ensureGrounds, reliefShareAmong;
import common.worldgen.palette : GreatForm, GreatTree, GroundDress, LIMB_SHARE, highestBy, lowestBy, palette;
import common.worldgen.plane : Plane, cubePoint;
import common.worldgen.strokes : Stroke, StrokeForm;
import common.worldgen.structure : edgeCells, edgeLength;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, cubeToNode, mirror;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Material;

enum uint MOST_GROWN_STROKES = 96;
enum uint MOST_NODE_STROKES = 384;
enum uint MOST_TREE_STROKES = 12;
enum uint KEPT_NODES = 64;
enum ulong GROWN_SALT = 0x4752_4F57_4E54_5245;
enum uint SURFACE_PASSES = 1;
enum float STEEPEST_ROOTED = 0.5f;
enum double ROOT_DEPTH = 2;
enum double SETTLED_CELLS = 0.5;
enum double TOP_GIRTH_SHARE = 0.5;
enum double LIMB_GIRTH_SHARE = 0.4;
enum double LIMB_TILT = 0.96;
enum double LOWEST_LIMB_SHARE = 0.55;
enum double LIMB_CROWN_SHARE = 0.75;
enum double GOLDEN_TURN = 2.399963;
enum double FULL_TURN = 6.283185307179586;
enum uint CAP_RIBS = 6;
enum double CAP_RIB_GIRTH = 1.3;
enum double CAP_DROOP = 1.75;
enum uint FRONDS = 6;
enum double FROND_TILT = 0.7;
enum double FROND_GIRTH = 1.6;
enum float UNFLATTENED = 0.999f;

struct Grown {
    Stroke[MOST_GROWN_STROKES] strokes;
    uint count;

    const(Stroke)[] slice() const return {
        return strokes[0 .. count];
    }
}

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

NodeTrees[KEPT_NODES] keptTrees;
uint nextKept;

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

Stroke strokeBetween(Vec4!double start, Vec4!double heading, double length, double startRadius, double endRadius, Material material, StrokeForm form) {
    double widest = higherOf(startRadius, endRadius);
    return Stroke(start.as!float(), heading.as!float(), cast(float) length, cast(float) cosh(length), cast(float) sinh(length), cast(float) tanh(length), cast(float) startRadius, cast(float) endRadius, cast(float) cosh(widest), material, form);
}

Vec4!double unit(Vec4!double vector) {
    return vector * (1.0 / sqrt(vector.minkowski(vector)));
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
    return unit(best);
}

Rooted rootedAt(Vec4!double at, Vec4!double normal) {
    double over = normal.minkowski(at);
    Vec4!double up = unit(normal + at * over);
    Vec4!double none = Vec4!double([0, 0, 0, 0]);
    Vec4!double across = levelAxis(at, up, none, 0);
    return Rooted(at, up, across, levelAxis(at, up, across, 1));
}

Vec4!double turned(ref const Rooted root, double angle) {
    return root.across * cos(angle) + root.along * sin(angle);
}

void growTrunk(ref NodeTrees trees, ref const Rooted root, ref const GreatTree tree, double trunk, double cell, Motion!double motion) {
    double girth = tree.girth * cell;
    trees.add(strokeBetween(motion * pointAlong(root.at, root.up, -ROOT_DEPTH * cell), motion * headingAlong(root.at, root.up, -ROOT_DEPTH * cell), trunk + ROOT_DEPTH * cell, girth, girth * TOP_GIRTH_SHARE, tree.wood, StrokeForm.solid));
}

void growLimbed(ref NodeTrees trees, ref const Rooted root, ref const GreatTree tree, double trunk, double cell, ref SplitMix draw, Motion!double motion) {
    double crown = tree.crown * cell;
    growTrunk(trees, root, tree, trunk, cell, motion);
    double phase = FULL_TURN * draw.roll();
    foreach (limb; 0 .. tree.limbs) {
        double height = trunk * (LOWEST_LIMB_SHARE + (1 - LOWEST_LIMB_SHARE) * limb / tree.limbs);
        Vec4!double from = pointAlong(root.at, root.up, height);
        Vec4!double rising = headingAlong(root.at, root.up, height);
        Vec4!double heading = rising * cos(LIMB_TILT) + turned(root, phase + limb * GOLDEN_TURN) * sin(LIMB_TILT);
        double length = crown * LIMB_SHARE;
        trees.add(strokeBetween(motion * from, motion * heading, length, tree.girth * cell * LIMB_GIRTH_SHARE, cell * 0.5, tree.wood, StrokeForm.solid));
        trees.add(strokeBetween(motion * pointAlong(from, heading, length), motion * headingAlong(from, heading, length), 0, crown * LIMB_CROWN_SHARE, crown * LIMB_CROWN_SHARE, tree.leaves, StrokeForm.leafy));
    }
    trees.add(strokeBetween(motion * pointAlong(root.at, root.up, trunk), motion * headingAlong(root.at, root.up, trunk), 0, crown, crown, tree.leaves, StrokeForm.leafy));
}

void growCap(ref NodeTrees trees, ref const Rooted root, ref const GreatTree tree, double trunk, double cell, ref SplitMix draw, Motion!double motion) {
    growTrunk(trees, root, tree, trunk, cell, motion);
    Vec4!double top = pointAlong(root.at, root.up, trunk);
    Vec4!double rising = headingAlong(root.at, root.up, trunk);
    double phase = FULL_TURN * draw.roll();
    foreach (rib; 0 .. CAP_RIBS) {
        Vec4!double heading = turned(root, phase + rib * FULL_TURN / CAP_RIBS) * sin(CAP_DROOP) + rising * cos(CAP_DROOP);
        trees.add(strokeBetween(motion * top, motion * heading, tree.crown * cell, CAP_RIB_GIRTH * cell, CAP_RIB_GIRTH * cell, tree.leaves, StrokeForm.solid));
    }
    trees.add(strokeBetween(motion * top, motion * rising, 0, 2 * CAP_RIB_GIRTH * cell, 2 * CAP_RIB_GIRTH * cell, tree.leaves, StrokeForm.solid));
}

void growFrond(ref NodeTrees trees, ref const Rooted root, ref const GreatTree tree, double trunk, double cell, ref SplitMix draw, Motion!double motion) {
    double phase = FULL_TURN * draw.roll();
    foreach (frond; 0 .. FRONDS) {
        Vec4!double heading = root.up * cos(FROND_TILT) + turned(root, phase + frond * FULL_TURN / FRONDS) * sin(FROND_TILT);
        trees.add(strokeBetween(motion * root.at, motion * heading, trunk, tree.girth * cell * LIMB_GIRTH_SHARE, cell * 0.5, tree.wood, StrokeForm.solid));
        trees.add(strokeBetween(motion * root.at, motion * heading, trunk, FROND_GIRTH * cell, tree.crown * cell * LIMB_GIRTH_SHARE, tree.leaves, StrokeForm.leafy));
    }
}

void growTree(ref NodeTrees trees, ref const Rooted root, ref const GreatTree tree, double cell, ref SplitMix draw, Motion!double motion) {
    if (trees.count + MOST_TREE_STROKES <= MOST_NODE_STROKES) {
        double trunk = cell * (tree.leastTrunk + (tree.mostTrunk - tree.leastTrunk) * draw.roll());
        final switch (tree.form) {
            case GreatForm.limbed:
                growLimbed(trees, root, tree, trunk, cell, draw, motion);
                break;
            case GreatForm.cap:
                growCap(trees, root, tree, trunk, cell, draw, motion);
                break;
            case GreatForm.frond:
                growFrond(trees, root, tree, trunk, cell, draw, motion);
                break;
        }
    }
}

Vec4!double footOn(Vec4!double normal, Vec4!double point) {
    double over = normal.minkowski(point);
    return (point - normal * over) * (1.0 / sqrt(1.0 + over * over));
}

bool mayRootIn(ref GraphView view, uint slot, ref const Ground ground, double over) {
    float relief = view.ensureState(slot).climate.climate().shaped(ground.dress).relief;
    return over - NODE_RADIUS < relief + STEEPEST_ROOTED && over + NODE_RADIUS > relief - STEEPEST_ROOTED;
}

void tryRoot(ref NodeTrees trees, ref GraphView view, uint home, ref const Visit visit, ref const Ground ground, Vec4!double normal, Vec4!double centerFoot, double within, double cell, uint attempt) {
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
        float unshaped = 0;
        foreach (pass; 0 .. SURFACE_PASSES + 1) {
            ChunkPoint spotted = chunkPointOf(Point!float(at.as!float()));
            Climate plain = CubeClimate.ensureAround(view, visit.slot, spotted.corner).at(spotted.coords);
            unshaped = plain.relief;
            here = plain.shaped(ground.dress);
            if (pass < SURFACE_PASSES) {
                at = pointAlong(foot, normal, here.relief);
            }
        }
        double settled = fabs(asinh(normal.minkowski(at)) - here.relief);
        float share = view.horospheres.reliefShareAmong(view.horospheresAt(home), Point!float((visit.motion * at).as!float()), unshaped, edgeLength(view.layout).value);
        if (settled < SETTLED_CELLS * cell && share > UNFLATTENED && here.relief > dress.seaLevel && !farthestFaceBeyond(Point!float(at.as!float()), ALL_FACES).exists) {
            MaybeIndex!uint tree = dress.grownAt(here.wetness, here.relief, draw.next());
            if (tree.exists) {
                Rooted root = rootedAt(at, normal);
                growTree(trees, root, palette.greatTrees.ptr[tree.value], cell, draw, visit.motion);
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
    const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
    double within = dress.spread * cell + NODE_RADIUS;
    Vec4!double center = Vec4!double.origin();
    Vec4!double normal = unit(ground.surface.scaledNormal().as!double());
    Vec4!double centerFoot = footOn(normal, center);
    double nodeWithin = cosh(within + NODE_RADIUS);
    double ballWithin = cosh(dress.canopy * cell + 2 * NODE_RADIUS);
    double centerOver = asinh(normal.minkowski(center));
    double highest = centerOver + 2 * NODE_RADIUS + ROOT_DEPTH * cell;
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
                tryRoot(trees, view, slot, visit, ground, normalThere, centerFoot, within, cell, attempt);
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
    NodeId node = view.idAt(slot);
    const(void)* world = view.graph;
    uint index = 0;
    while (index < KEPT_NODES && !(keptTrees[index].state == Readiness.ready && keptTrees[index].node == node && keptTrees[index].ground == ground.horosphere && keptTrees[index].world is world && keptTrees[index].surface == ground.surface)) {
        index += 1;
    }
    if (index == KEPT_NODES) {
        index = nextKept;
        nextKept = (nextKept + 1) % KEPT_NODES;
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

bool hasTrees(ref const Ground ground) {
    return ground.fill == Fill.terrain && ground.dress.exists && palette.dresses.ptr[ground.dress.value].canopy > 0;
}

bool isAmongTrees(ref const Ground ground, Corner chunk, ref const CubeClimate climate, double cell) {
    if (!hasTrees(ground)) {
        return false;
    } else {
        double over = ground.surface.distanceToChunk(chunk, Vec3!float(0.5f, 0.5f, 0.5f));
        float highest = highestBy(ground.dress, climate.highest.relief, climate.lowest.strata, climate.highest.strata);
        float lowest = lowestBy(ground.dress, climate.lowest.relief, climate.lowest.strata, climate.highest.strata);
        return over - CUBE_RADIUS < highest + palette.dresses.ptr[ground.dress.value].canopy * cell && over + CUBE_RADIUS > lowest - ROOT_DEPTH * cell;
    }
}

double cellLengthOf(ref const GraphView view) {
    return edgeLength(view.layout).value / edgeCells(view.layout.dimension);
}

Maybe!ulong grownPlantAt(ref GraphView view, uint slot, Vec4!float point) {
    Grounds grounds = view.ensureGrounds(slot);
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (hasTrees(ground)) {
            const(NodeTrees)* trees = ensureNodeTrees(view, slot, ground, view.cellLengthOf());
            foreach (index, ref stroke; trees.strokes[0 .. trees.count]) {
                if (stroke.holds(point, 0)) {
                    return Maybe!ulong.of(trees.owners[index]);
                }
            }
        }
    }
    return Maybe!ulong.init;
}

Grown grownNear(ref GraphView view, uint slot, Corner chunk, ref const Grounds grounds, ref const CubeClimate climate) {
    Grown grown;
    double cell = view.cellLengthOf();
    Vec4!float center = cubeCenter(chunk).v;
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (isAmongTrees(ground, chunk, climate, cell)) {
            const(NodeTrees)* trees = ensureNodeTrees(view, slot, ground, cell);
            foreach (ref stroke; trees.strokes[0 .. trees.count]) {
                if (grown.count < MOST_GROWN_STROKES && stroke.isWithin(center, CUBE_RADIUS)) {
                    grown.strokes[grown.count] = stroke;
                    grown.count += 1;
                }
            }
        }
    }
    return grown;
}
