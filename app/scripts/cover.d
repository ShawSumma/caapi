module app.scripts.cover;

import core.stdc.math : cosf, fabs, sinf, sqrt, sqrtf;
import app.script : Script;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.grounds : VALLEY_GROUNDS, Valley, ensureValley;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : PI;
import base.units : Length;
import base.vector3 : Vec3, cross, magnitude, plus, rejectAlong, scaled;
import common.character.controller : perpendicularTo;
import common.graph : Graph, NodeId;
import common.material : MaterialSet, has, including, isOccluding;
import common.neighbors : CellHop, Lacking, Neighborhood, hopCell, materialNear;
import common.node : ChunkSlot, ChunkState;
import common.position : Position;
import common.worldgen.climatehere : ensureHorosphereHeight, ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT, chunkPointOf;
import common.worldgen.palette : Palette;
import contract.material : Material;
import geometry.honeycomb : CORNER_COUNT, Corner;
import geometry.lorentz : Motion, Point;

enum float GENERATED_REACH = 1.0f;
enum uint LEAST_PAIRS = 200;
enum float MOST_EXCESS_ERRORS = 4;
immutable int[2] STEPS = [-1, 1];
enum float BEND_STEP = 0.01f;
enum uint BEND_STEPS = 300;
enum uint BEND_HEADINGS = 12;
enum uint LEAST_CROSSINGS = 50;

struct Bends {
    uint count;
    double sum = 0;
    double square = 0;

    void note(double bend) {
        count += 1;
        sum += bend;
        square += bend * bend;
    }

    double mean() const {
        if (count == 0) {
            return 0;
        } else {
            return sum / count;
        }
    }

    double meanVariance() const {
        if (count < 2) {
            return 0;
        } else {
            return (square / count - mean() * mean()) / (count - 1);
        }
    }
}

double excessErrors(ref const Bends across, ref const Bends within) {
    double error = sqrt(across.meanVariance() + within.meanVariance());
    if (!(error > 0)) {
        return 0;
    } else {
        return (across.mean() - within.mean()) / error;
    }
}

bool isNoSharper(ref const Bends across, ref const Bends within) {
    return across.count >= LEAST_CROSSINGS && within.count >= LEAST_CROSSINGS && excessErrors(across, within) <= MOST_EXCESS_ERRORS;
}

struct LandSample {
    float relief = 0;
    NodeId node;
    Corner corner;
}

LandSample landSampleAt(ref Graph graph, Position at) {
    float relief = graph.view.ensurePlaneHeight(ROOT, at) - graph.view.ensureHorosphereHeight(ROOT, at);
    return LandSample(relief, at.node, chunkPointOf(at.local * Point!float.origin()).corner);
}

void addBends(ref Graph graph, Position start, Vec3!float heading, ref Bends faces, ref Bends walls, ref Bends within) {
    Position at = start;
    LandSample[3] window;
    foreach (step; 0 .. BEND_STEPS) {
        window[0] = window[1];
        window[1] = window[2];
        window[2] = landSampleAt(graph, at);
        if (step >= 2) {
            double bend = fabs(window[2].relief - 2.0 * window[1].relief + window[0].relief) / BEND_STEP;
            if (window[0].node != window[2].node) {
                faces.note(bend);
            } else if (window[0].corner != window[2].corner) {
                walls.note(bend);
            } else {
                within.note(bend);
            }
        }
        at = graph.ensureNormalized(Position(at.node, (at.local * Motion!float.shift(heading.scaled(BEND_STEP))).orthonormalized()));
    }
}

void landBends(ref Script world) {
    Position start = world.game.characterState.position;
    Vec3!float up = world.game.world.graph.ensureGravityAt(start).up;
    Vec3!float side = perpendicularTo(up).rejectAlong(up);
    Vec3!float first = side.scaled(1 / side.magnitude);
    Vec3!float second = up.cross(first);
    Bends faces;
    Bends walls;
    Bends within;
    foreach (index; 0 .. BEND_HEADINGS) {
        float angle = 2 * PI * index / BEND_HEADINGS;
        addBends(world.game.world.graph, start, first.scaled(cosf(angle)).plus(second.scaled(sinf(angle))), faces, walls, within);
    }
    world.claim(Topic.climate, "The land bends no more where it crosses a node face than inside a chunk: along straight lines out from the start, the change of slope over one step of 0.01 is on average no larger across node faces than within chunks.", isNoSharper(faces, within), Measure.of("steps across node faces", faces.count), Measure.of("their mean change of slope", faces.mean()), Measure.of("steps within chunks", within.count), Measure.of("their mean change of slope", within.mean()), Measure.of("excess in standard errors", excessErrors(faces, within)));
    world.claim(Topic.climate, "The land bends no more where it crosses the wall between two chunks of one node than inside a chunk: along the same lines, the change of slope over one step is on average no larger across chunk walls than within chunks.", isNoSharper(walls, within), Measure.of("steps across chunk walls", walls.count), Measure.of("their mean change of slope", walls.mean()), Measure.of("steps within chunks", within.count), Measure.of("their mean change of slope", within.mean()), Measure.of("excess in standard errors", excessErrors(walls, within)));
}

struct Changes {
    uint pairs;
    uint changed;

    void note(Material first, Material second) {
        pairs += 1;
        if (first != second) {
            changed += 1;
        }
    }

    float share() const {
        if (pairs == 0) {
            return 0;
        } else {
            return cast(float) changed / pairs;
        }
    }
}

struct FaceCount {
    Changes across;
    Changes beside;

    float excessErrors() const {
        float pooled = cast(float)(across.changed + beside.changed) / (across.pairs + beside.pairs);
        float error = sqrtf(pooled * (1 - pooled) * (1.0f / across.pairs + 1.0f / beside.pairs));
        float excess = across.share() - beside.share();
        if (!(error > 0)) {
            return 0;
        } else {
            return excess / error;
        }
    }

    bool isNoMoreOften() const {
        return across.pairs >= LEAST_PAIRS && beside.pairs >= LEAST_PAIRS && excessErrors() <= MOST_EXCESS_ERRORS;
    }
}

Vec3!int cellAt(size_t axis, int along, int first, int second) {
    Vec3!int cell;
    cell[axis] = along;
    cell[(axis + 1) % 3] = first;
    cell[(axis + 2) % 3] = second;
    return cell;
}

MaterialSet groundLaid(ref const Palette palette) {
    MaterialSet ground = MaterialSet.init.including(palette.flatFill);
    foreach (ref rule; palette.cover.slice()) {
        ground = ground.including(rule.material);
    }
    foreach (ref rule; palette.soil.slice()) {
        ground = ground.including(rule.material);
    }
    foreach (ref band; palette.rocks) {
        foreach (ref wetness; band) {
            foreach (rock; wetness) {
                ground = ground.including(rock);
            }
        }
    }
    foreach (ref dress; palette.dresses.slice()) {
        ground = ground.including(dress.cover).including(dress.soil);
        foreach (ref rule; dress.covers[0 .. dress.coverCount]) {
            ground = ground.including(rule.material);
        }
    }
    return ground;
}

Maybe!Material exposedAt(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, MaterialSet ground) {
    Lacking lacking;
    Material own = graph.materialNear(chunk, cell, lacking);
    bool open = false;
    foreach (axis; 0 .. 3) {
        foreach (step; STEPS) {
            Vec3!int beside = cell;
            beside[axis] += step;
            if (!graph.materials.isOccluding(graph.materialNear(chunk, beside, lacking))) {
                open = true;
            }
        }
    }
    if (graph.materials.isOccluding(own) && ground.has(own) && open && lacking.read == Neighborhood.whole) {
        return Maybe!Material.of(own);
    } else {
        return Maybe!Material.init;
    }
}

void countBorder(ref const Graph graph, ChunkSlot chunk, size_t axis, int edge, int inward, int first, int second, MaterialSet ground, ref FaceCount count) {
    CellHop hop = graph.hopCell(chunk, cellAt(axis, edge - inward, first, second), axis);
    if (hop.isPopulated) {
        Maybe!Material here = exposedAt(graph, chunk, cellAt(axis, edge, first, second), ground);
        Maybe!Material there = exposedAt(graph, hop.chunk.value, hop.cell, ground);
        if (here.exists && there.exists) {
            count.across.note(here.value, there.value);
        }
        Maybe!Material near = exposedAt(graph, chunk, cellAt(axis, edge + inward, first, second), ground);
        Maybe!Material far = exposedAt(graph, chunk, cellAt(axis, edge + 2 * inward, first, second), ground);
        if (near.exists && far.exists) {
            count.beside.note(near.value, far.value);
        }
    }
}

void countChunk(ref const Graph graph, ChunkSlot chunk, MaterialSet ground, ref FaceCount nodes, ref FaceCount walls) {
    int last = graph.layout.dimension - 1;
    foreach (axis; 0 .. 3) {
        foreach (first; 1 .. last) {
            foreach (second; 1 .. last) {
                countBorder(graph, chunk, axis, 0, 1, first, second, ground, nodes);
                countBorder(graph, chunk, axis, last, -1, first, second, ground, walls);
            }
        }
    }
}

void coverFaces(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    landBends(world);
    world.game.generateWithin(world.game.characterState.position, Length(GENERATED_REACH));
    Maybe!Valley valley = ensureValley(world);
    world.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", VALLEY_GROUNDS);
    if (!world.isFailed) {
        world.game.generateWithin(walk.ensureVertex(world.game.world.graph, valley.value.floor), Length(GENERATED_REACH));
        const(Graph)* graph = &world.game.world.graph;
        MaterialSet ground = groundLaid(graph.palette);
        FaceCount nodes;
        FaceCount walls;
        foreach (slot; 0 .. graph.slotCount) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
                if (graph.chunks.at(chunk).state == ChunkState.populated) {
                    countChunk(*graph, chunk, ground, nodes, walls);
                }
            }
        }
        world.claim(Topic.climate, "Ground cover changes along the land, not along the nodes: over the exposed ground around the start and in the deepest valley near it, two cells side by side across a node face differ in material no more often than two side by side within a chunk.", nodes.isNoMoreOften(), Measure.of("pairs across node faces", nodes.across.pairs), Measure.of("share of them differing", nodes.across.share()), Measure.of("pairs within chunks", nodes.beside.pairs), Measure.of("share of them differing", nodes.beside.share()), Measure.of("excess in standard errors", nodes.excessErrors()));
        world.claim(Topic.climate, "Ground cover changes along the land, not along the chunks: two exposed ground cells side by side across the wall between two chunks of one node differ in material no more often than two side by side within a chunk.", walls.isNoMoreOften(), Measure.of("pairs across chunk walls", walls.across.pairs), Measure.of("share of them differing", walls.across.share()), Measure.of("pairs within chunks", walls.beside.pairs), Measure.of("share of them differing", walls.beside.share()), Measure.of("excess in standard errors", walls.excessErrors()));
    }
}
