module check.lamps;

import core.stdc.math : cos, sin, sinh, sqrt;
import core.stdc.stdio : FILE, fflush, fprintf, stderr;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import caapi.content : Content;
import check.claims : Ledger;
import check.grounds : Beneath, ensureBelowVertex, ensureUnderGround;
import check.script : Script;
import check.walk : ensureStart;
import check.worldhash : ChunkPass, printProblem, resolveAllMaterials;
import client.arguments : ExitStatus, exitStatus;
import client.farlamps : CellKey, MOST_BATCH_VIEW_NODES, cellKeyOf, emitNodes, lampHost, releaseHost;
import client.growing : growthProblem;
import client.hosting : cellLengthOf;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import client.tilepaint : TaskEnd;
import client.tiles : LampCell, TileHost;
import common.graph : Graph, NodeId;
import base.own : Own;
import common.material : Material, Materials, isGlowing;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.traversal : MIRRORED_ORIGINS, NearbyScratch;
import common.view : Foresight, GraphView, ViewNode, ViewSet;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : ChunkPoint, ROOT, chunkPointOf, edgeOf;
import common.worldgen.store : TileKey;
import common.worldgen.structure : SiteFrame;
import common.worldgen.tags : KindTag;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, NODE_RADIUS, cornerToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.controls.config : ClientConfig;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure;

enum int SAMPLE_LEAST_EDGES = 3;
enum int SAMPLE_MOST_EDGES = 14;
enum float SAMPLE_RADIUS = 0.5f;
enum uint MOST_BLOCKED_TRIES = 4;
enum float FAR_REACH = 6.5f;
enum float MOST_FAR_REACH = 8;
enum uint FAR_SAMPLES = 32;
enum uint MOST_FAR_SAMPLES = 4096;
enum ulong FAR_SEED = 0x4641524C;
enum float BATCH_RADIUS = 2;
enum uint BATCH_POINTS = 2048;
enum uint VOLUME_POINTS = 65536;
enum double REACH_STEP = 0.25;
enum uint NEAR_SAMPLES = 64;
enum double NEAR_DEPTH = 0.5;

struct LampCount {
    uint matched;
    uint missing;
    uint extra;
    uint extraInAir;
    Own!uint missingOf;
    Own!uint extraOver;
    Own!uint extraOf;
}

struct Mismatch {
    uint missing;
    uint missingBesideAir;
    uint extra;
    Array!bool around;
}

Point!float cellPoint(ref const Graph graph, Corner corner, uint cell) {
    ubyte dimension = graph.layout.dimension;
    float[3] klein;
    uint stride = 1;
    foreach (axis; 0 .. 3) {
        klein[axis] = graph.layout.gridToKlein(cell / stride % dimension + 0.5f);
        stride *= dimension;
    }
    float scale = 1 / sqrt(1 - klein[0] * klein[0] - klein[1] * klein[1] - klein[2] * klein[2]);
    return corner.cornerToNode * Point!float(Vec4!float([klein[0] * scale, klein[1] * scale, klein[2] * scale, scale]));
}

bool isInCrust(ref Graph graph, CellKey key) {
    Position at = Position(key.chunk.node, Motion!float.shiftTo(cellPoint(graph, key.chunk.corner, key.cell)));
    return -graph.view.ensurePlaneHeight(ROOT, at) < graph.view.ensureUndersideAt(ROOT, at);
}

bool isBesideAir(const(Chunk)* chunk, ubyte dimension, uint cell) {
    uint cells = cast(uint) dimension * dimension * dimension;
    uint stride = 1;
    while (stride < cells && !isAirAlong(chunk, dimension, cell, stride)) {
        stride *= dimension;
    }
    return stride < cells;
}

bool isAirAlong(const(Chunk)* chunk, ubyte dimension, uint cell, uint stride) {
    uint along = cell / stride % dimension;
    return (along > 0 && chunk.voxels.at(cell - stride) == Material.none) || (along + 1 < dimension && chunk.voxels.at(cell + stride) == Material.none);
}

ref Mismatch mismatchAt(ref HashMap!(NodeId, Mismatch) mismatches, NodeId node) {
    Mismatch* found = mismatches.find(node);
    if (found is null) {
        mismatches.insert(node, Mismatch.init);
        found = mismatches.find(node);
    }
    return *found;
}

struct ShellSample {
    uint nodes;
    uint batches;
    uint cut;
    uint tiles;
    uint lamps;
    uint cells;
    uint blocked;
    uint failed;
    size_t viewNodes;
    size_t mostViewNodes;
    double milliseconds = 0;
    double mostMilliseconds = 0;
}

size_t countOf(K, V)(ref HashMap!(K, V) map) {
    size_t count = 0;
    foreach (ref const key, ref value; map) {
        count += 1;
    }
    return count;
}

ExitStatus checkFarLamps(FILE* output, Content* content, Worldgen worldgen, Maybe!float reach, Maybe!float samples) {
    float outer = FAR_REACH;
    if (reach.exists) {
        outer = reach.value;
    }
    uint count = FAR_SAMPLES;
    if (samples.exists) {
        count = cast(uint) samples.value;
    }
    if (count > MOST_FAR_SAMPLES || !(outer <= MOST_FAR_REACH)) {
        fprintf(output, "check-far-lamps: at most %u samples and a --radius of at most %.1f\n", MOST_FAR_SAMPLES, cast(double) MOST_FAR_REACH);
        return ExitStatus.usage;
    } else {
        return checkLampsWithin(output, content, worldgen, outer, count);
    }
}

ExitStatus checkLampsWithin(FILE* output, Content* content, Worldgen worldgen, float outer, uint count) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, &content.worlds, &content.linkage, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool fitting = false;
    if (!problem.isPresent) {
        Ledger ledger;
        Script script = Script.make(content, &game, stderr, &ledger);
        Graph* graph = &game.world.graph;
        Maybe!Position under = ensureUnderGround(script, Beneath.open);
        if (!under.exists) {
            fprintf(output, "check-far-lamps: no open void under a ground vertex near spawn\n");
        } else {
            game.world.cameraPosition = under.value;
            float inner = game.world.loadRadius();
            fitting = compareLamps(output, script, *graph, under.value, inner);
            if (!(outer > inner)) {
                fprintf(output, "check-far-lamps: --radius %.2f lies within the load radius %.2f\n", cast(double) outer, cast(double) inner);
                fitting = false;
            } else {
                sampleFar(output, *graph, under.value, inner, outer, count);
            }
        }
        problem = growthProblem(*graph);
        ledger.release();
    }
    printProblem(output, problem);
    game.release();
    return exitStatus(!problem.isPresent && fitting);
}

bool compareLamps(FILE* output, ref Script script, ref Graph graph, Position camera, double inner) {
    SiteFrame start = ensureStart(script);
    const(Materials)* materials = &graph.materials();
    const(string)[] materialNames = materials.titles.slice();
    HashMap!(NodeId, uint) sampled;
    Array!uint slots;
    NearbyScratch near;
    foreach (edges; SAMPLE_LEAST_EDGES .. SAMPLE_MOST_EDGES + 1) {
        Position center = graph.ensureBelowVertex(start, edges);
        foreach (node; near.collectAll(graph, center, SAMPLE_RADIUS)) {
            if (sampled.find(graph.idAt(node.slot)) is null) {
                sampled.insert(graph.idAt(node.slot), node.slot);
                slots.append(node.slot);
            }
        }
    }
    near.release();
    size_t column = slots.length;
    SplitMix random = SplitMix(FAR_SEED);
    uint drawn = 0;
    while (drawn < NEAR_SAMPLES) {
        double apart = inner - NEAR_DEPTH + NEAR_DEPTH * random.unit();
        Position at = graph.ensureNormalized(Position(camera.node, camera.local * shiftAlong(random, apart)));
        uint slot = graph.slotOf(at.node).value;
        if (sampled.find(at.node) is null) {
            sampled.insert(at.node, slot);
            slots.append(slot);
        }
        drawn += 1;
    }
    fprintf(output, "check-far-lamps: comparing %zu nodes, %zu under the start vertex from %d to %d edges down (within %.2f of each vertex below) and %zu drawn at %.2f to %.2f from the open void under spawn\n", slots.length, column, SAMPLE_LEAST_EDGES, SAMPLE_MOST_EDGES, cast(double) SAMPLE_RADIUS, slots.length - column, inner - NEAR_DEPTH, inner);
    fflush(output);
    double generating = nowMilliseconds();
    ChunkPass pass;
    foreach (slot; slots.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
            if (graph.chunks.at(chunk).state == ChunkState.fresh) {
                pass.generateChunk(graph, chunk);
            }
        }
    }
    graph.resolveAllMaterials();
    generating = nowMilliseconds() - generating;
    HashMap!(CellKey, Material) generated;
    uint crusted = 0;
    uint unmapped = 0;
    ubyte dimension = graph.layout.dimension;
    foreach (slot; slots.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            const(Chunk)* chunk = graph.chunks.at(ChunkSlot(slot, cast(Corner) index));
            if (chunk.state == ChunkState.populated && !(chunk.voxels.isUniform() && !(*materials).isGlowing(chunk.voxels.fill))) {
                foreach (cell; 0 .. cast(uint) dimension * dimension * dimension) {
                    Material material = chunk.voxels.at(cell);
                    CellKey key = CellKey(ChunkId(graph.idAt(slot), cast(Corner) index), cell);
                    Maybe!CellKey back = cellKeyOf(graph, key.chunk.node, cellPoint(graph, key.chunk.corner, cell));
                    if ((*materials).isGlowing(material) && !(back.exists && back.value == key)) {
                        unmapped += 1;
                    }
                    if ((*materials).isGlowing(material) && isInCrust(graph, key)) {
                        crusted += 1;
                    } else if ((*materials).isGlowing(material)) {
                        generated.insert(key, material);
                    }
                }
            }
        }
    }
    double emitting = nowMilliseconds();
    TileHost* host = lampHost(graph);
    HashMap!(TileKey, Present) done;
    graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
    GraphView* view = &graph.threadViews[0];
    bool failed = false;
    uint blocked = 0;
    foreach (slot; slots.slice()) {
        TaskEnd end = host.emitAt(graph, view, slot, done);
        uint tries = 0;
        while (end == TaskEnd.blocked && tries < MOST_BLOCKED_TRIES) {
            blocked += 1;
            graph.threadViews.finish(graph);
            graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
            end = host.emitAt(graph, view, slot, done);
            tries += 1;
        }
        if (end == TaskEnd.failed) {
            fprintf(output, "check-far-lamps: a lamp tile failed: %s\n", host.failure.ptr);
            failed = true;
        } else if (end == TaskEnd.blocked) {
            fprintf(output, "check-far-lamps: a node stayed blocked after %u tries\n", tries);
            failed = true;
        }
    }
    graph.threadViews.finish(graph);
    emitting = nowMilliseconds() - emitting;
    HashMap!(CellKey, Material) emitted;
    uint outside = 0;
    uint crustedLamps = 0;
    foreach (lamp; host.lamps.slice()) {
        Maybe!CellKey key = cellKeyOf(graph, lamp.node, lamp.at);
        if (!key.exists) {
            outside += 1;
        } else if (sampled.find(lamp.node) !is null && emitted.find(key.value) is null && isInCrust(graph, key.value)) {
            crustedLamps += 1;
        } else if (sampled.find(lamp.node) !is null && emitted.find(key.value) is null) {
            emitted.insert(key.value, lamp.material);
        }
    }
    LampCount count;
    HashMap!(NodeId, Mismatch) mismatches;
    foreach (ref const key, ref material; generated) {
        const(Material)* found = emitted.find(key);
        if (found !is null && *found == material) {
            count.matched += 1;
        } else {
            count.missing += 1;
            count.missingOf.reach(material.id) += 1;
            mismatchAt(mismatches, key.chunk.node).missing += 1;
            const(Chunk)* chunk = graph.chunks.at(ChunkSlot(*sampled.find(key.chunk.node), key.chunk.corner));
            if (isBesideAir(chunk, dimension, key.cell)) {
                mismatchAt(mismatches, key.chunk.node).missingBesideAir += 1;
            }
            Mismatch* missed = &mismatchAt(mismatches, key.chunk.node);
            missed.around.resize(materialNames.length);
            foreach (cell; 0 .. cast(uint) dimension * dimension * dimension) {
                missed.around.ptr[chunk.voxels.at(cell).id] = true;
            }
        }
    }
    foreach (ref const key, ref material; emitted) {
        const(Material)* found = generated.find(key);
        if (found is null || *found != material) {
            mismatchAt(mismatches, key.chunk.node).extra += 1;
            count.extra += 1;
            Material there = graph.chunks.at(ChunkSlot(*sampled.find(key.chunk.node), key.chunk.corner)).voxels.at(key.cell);
            count.extraOver.reach(there.id) += 1;
            count.extraOf.reach(material.id) += 1;
            if (there == Material.none) {
                count.extraInAir += 1;
            }
        }
    }
    fprintf(output, "%u chunks generated in %.0f ms\n", pass.generated, generating);
    fprintf(output, "lamp tiles run %zu in %.0f ms, cells emitted %zu (outside any chunk cell %u), blocked %u\n", countOf(done), emitting, host.lamps.length, outside, blocked);
    fprintf(output, "left out as not in the void, lying over the root ground's underside: glowing cells generated %u, lamp cells emitted %u; cells whose center does not map back to them %u\n", crusted, crustedLamps, unmapped);
    fprintf(output, "glowing cells generated %zu, emitted in the sampled nodes %zu: matched %u missing %u extra %u (of which in air %u)\n", countOf(generated), countOf(emitted), count.matched, count.missing, count.extra, count.extraInAir);
    foreach (id; 0 .. materialNames.length) {
        if (count.missingOf.at(id) > 0) {
            fprintf(output, "  missing %-28.*s %u\n", cast(int) materialNames[id].length, materialNames[id].ptr, count.missingOf.at(id));
        }
        if (count.extraOver.at(id) > 0) {
            const(char)[] name = "air";
            if (id > 0) {
                name = materialNames[id];
            }
            fprintf(output, "  extra over %-25.*s %u\n", cast(int) name.length, name.ptr, count.extraOver.at(id));
        }
        if (count.extraOf.at(id) > 0) {
            fprintf(output, "  extra of %-27.*s %u\n", cast(int) materialNames[id].length, materialNames[id].ptr, count.extraOf.at(id));
        }
    }
    foreach (ref const node, ref mismatch; mismatches) {
        float height = graph.view.ensurePlaneHeight(ROOT, Position(node, Motion!float.identity()));
        bool built = graph.structures.buildingAt(*sampled.find(node)) !is null;
        fprintf(output, "  node %.2f over the root ground: missing %u (beside air in its chunk %u), extra %u; a building there: %d\n", cast(double) height, mismatch.missing, mismatch.missingBesideAir, mismatch.extra, cast(int) built);
        if (mismatch.missing > 0) {
            fprintf(output, "    grounds:");
            foreach (near; graph.horospheres.horospheresAt(*sampled.find(node))) {
                KindTag tag = graph.horospheres.tagOf(near.horosphere);
                fprintf(output, " %u(%x)", near.horosphere.bits, tag.bits);
            }
            fprintf(output, "\n    in the missing cells' chunks:");
            foreach (id; 1 .. materialNames.length) {
                if (mismatch.around.ptr[id]) {
                    fprintf(output, " %.*s", cast(int) materialNames[id].length, materialNames[id].ptr);
                }
            }
            fprintf(output, "\n");
        }
        mismatch.around.release();
    }
    mismatches.release();
    fflush(output);
    releaseHost(host);
    done.release();
    sampled.release();
    slots.release();
    generated.release();
    emitted.release();
    return !failed && count.missing == 0 && count.extra == 0;
}

Vec3!float directionOf(ref SplitMix random) {
    double z = 2 * random.unit() - 1;
    double turn = 2 * PI * random.unit();
    double across = sqrt(1 - z * z);
    return Vec3!float(cast(float)(across * cos(turn)), cast(float)(across * sin(turn)), cast(float) z);
}

double drawnApart(ref SplitMix random, double inner, double outer) {
    double most = sinh(outer) * sinh(outer);
    double apart = inner + (outer - inner) * random.unit();
    while (!(random.unit() * most < sinh(apart) * sinh(apart))) {
        apart = inner + (outer - inner) * random.unit();
    }
    return apart;
}

double ballVolume(double radius) {
    return PI * (sinh(2 * radius) - 2 * radius);
}

double nodeVolume(ref SplitMix random) {
    uint inside = 0;
    foreach (index; 0 .. VOLUME_POINTS) {
        Point!float at = shiftAlong(random, drawnApart(random, 0, NODE_RADIUS)) * Point!float.origin();
        uint face = 0;
        while (face < FACE_COUNT && !(-at.v.minkowski(MIRRORED_ORIGINS[face]) < at.v.c[3])) {
            face += 1;
        }
        if (face == FACE_COUNT) {
            inside += 1;
        }
    }
    return ballVolume(NODE_RADIUS) * inside / VOLUME_POINTS;
}

Motion!float shiftAlong(ref SplitMix random, double apart) {
    Vec3!float direction = directionOf(random);
    return Motion!float.shift(Vec3!float(direction.x * cast(float) apart, direction.y * cast(float) apart, direction.z * cast(float) apart));
}

void sampleFar(FILE* output, ref Graph graph, Position camera, double inner, double outer, uint count) {
    NearbyScratch near;
    size_t loaded = near.collectAll(graph, camera, cast(float) inner).length;
    near.release();
    fprintf(output, "far lamps under spawn: %zu nodes within the load radius %.2f; emitting %u nodes between it and %.2f in batches: the nodes holding %u points drawn by volume within %.2f of a point drawn by volume, one thread view forgotten after each batch and a batch cut at %zu virtual nodes\n", loaded, inner, count, outer, BATCH_POINTS, cast(double) BATCH_RADIUS, MOST_BATCH_VIEW_NODES);
    fflush(output);
    ShellSample sample;
    TileHost* host = lampHost(graph);
    HashMap!(TileKey, Present) done;
    HashMap!(NodeId, Present) batch;
    HashMap!(NodeId, Present) covered;
    HashMap!(CellKey, Present) cells;
    Array!uint slots;
    SplitMix random = SplitMix(FAR_SEED);
    graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
    GraphView* view = &graph.threadViews[0];
    while (sample.nodes < count) {
        Motion!float center = shiftAlong(random, drawnApart(random, inner, outer));
        uint drawn = 0;
        while (drawn < BATCH_POINTS) {
            Motion!float placed = center * shiftAlong(random, drawnApart(random, 0, BATCH_RADIUS));
            double apart = (placed * Point!float.origin()).distanceFromOrigin();
            if (apart > inner && apart < outer) {
                Position at = view.ensureNormalized(Position(camera.node, camera.local * placed));
                if (batch.find(at.node) is null) {
                    batch.insert(at.node, Present.init);
                    slots.append(view.slotOf(at.node).value);
                }
            }
            drawn += 1;
        }
        double start = nowMilliseconds();
        TaskEnd end = TaskEnd.painted;
        const(uint)[] wanted = slots.slice()[0 .. lowerOf(slots.length, cast(size_t)(count - sample.nodes))];
        size_t index = emitNodes(graph, view, host, wanted, done, Deadline.init, end);
        foreach (slot; wanted[0 .. index]) {
            covered.insert(view.idAt(slot), Present.init);
        }
        sample.nodes += cast(uint) index;
        double spent = nowMilliseconds() - start;
        sample.milliseconds += spent;
        sample.mostMilliseconds = higherOf(sample.mostMilliseconds, spent / higherOf(1.0, cast(double) countOf(covered)));
        sample.batches += 1;
        if (index < wanted.length && end == TaskEnd.painted) {
            sample.cut += 1;
        }
        if (end == TaskEnd.blocked) {
            sample.blocked += 1;
        } else if (end == TaskEnd.failed) {
            sample.failed += 1;
            fprintf(output, "check-far-lamps: a lamp tile failed past the load radius: %s\n", host.failure.ptr);
        }
        sample.tiles += cast(uint) countOf(done);
        sample.lamps += cast(uint) host.lamps.length;
        foreach (lamp; host.lamps.slice()) {
            Maybe!CellKey key = cellKeyOf(graph, lamp.node, lamp.at);
            if (key.exists && covered.find(lamp.node) !is null && cells.find(key.value) is null) {
                cells.insert(key.value, Present.init);
                sample.cells += 1;
            }
        }
        sample.viewNodes += view.nodes.length;
        sample.mostViewNodes = higherOf(sample.mostViewNodes, view.nodes.length);
        view.forget();
        done.clear();
        batch.clear();
        covered.clear();
        cells.clear();
        slots.clear();
        host.lamps.clear();
    }
    graph.threadViews.finish(graph);
    double nodes = sample.nodes;
    fprintf(output, "%u batches (%.1f nodes each, %u cut at the cap, %u blocked, %u failed); per node: %.4f ms emitting (most in a batch %.3f), %.2f lamp tiles, %.3f lamp cells in the node (%.3f emitted before removing other nodes' and repeated cells), %.1f virtual nodes made (most in a batch %zu, %zu bytes each); a lamp cell is %zu bytes\n", sample.batches, nodes / sample.batches, sample.cut, sample.blocked, sample.failed, sample.milliseconds / nodes, sample.mostMilliseconds, sample.tiles / nodes, sample.cells / nodes, sample.lamps / nodes, sample.viewNodes / nodes, sample.mostViewNodes, ViewNode.sizeof, LampCell.sizeof);
    double volume = nodeVolume(random);
    fprintf(output, "a node's volume %.4f (%u points drawn by volume within the node radius %.4f), a cell's length %.4f; by reach R: nodes between the load radius and R, nodes entering the ball of R per unit walked (pi sinh^2 R over a node's volume), emitting ms per unit walked, lamp cells held\n", volume, VOLUME_POINTS, cast(double) NODE_RADIUS, cellLengthOf(graph.layout));
    double reach = inner + REACH_STEP;
    while (reach <= outer + REACH_STEP / 2) {
        double held = (ballVolume(reach) - ballVolume(inner)) / volume;
        double entering = PI * sinh(reach) * sinh(reach) / volume;
        fprintf(output, "  R %.2f: %.0f nodes, %.0f entering, %.1f ms, %.0f lamp cells\n", reach, held, entering, entering * sample.milliseconds / nodes, held * sample.cells / nodes);
        reach += REACH_STEP;
    }
    releaseHost(host);
    done.release();
    batch.release();
    covered.release();
    cells.release();
    slots.release();
}
