module app.scripts.mesh;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import base.array : Array;
import base.clock : Deadline;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.parallel : Executor, Help;
import base.units : Length;
import base.vector3 : Vec3, scaled;
import client.meshing : Mesher, Quad, WINDOW_SHIFT;
import client.meshpass : MeshBatch, MeshRecord;
import client.structures : StructureProblem;
import client.world : LocalWorld;
import common.character.controller : Footing, movedBy;
import common.neighbors : needsMesh;
import common.graph : Graph;
import common.node : BlockShape, Chunk, ChunkLayout, ChunkSlot, ChunkState, Level, cellIndex;
import common.raycast.graph : GraphCastHit;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import core.math : sqrt;
import core.stdc.math : fabs;
import core.stdc.stdlib : free, malloc;
import geometry.cube : Cell, DIRECTIONS, Direction;
import geometry.honeycomb : CORNER_COUNT, Corner;
import geometry.lorentz : Vec4;
import lorentz = geometry.lorentz;
import contract.material : Material;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.keys : Key;
import plugins.game.restart : placeStructure;
import plugins.game.save : Writer, entryOf, writeGame;
import plugins.game.worldmenu : SaveEntry;
import walk = app.scripts.walk;

enum double GRAIN_WINDOW_SHADE = 0.002;
enum double SAME_POINT = 1e-6;
enum Rim : ubyte {
    low,
    high,
    first,
    last,
}

immutable uint[2][Rim.max + 1] RIM_CORNERS = [[0, 1], [2, 3], [0, 2], [1, 3]];

enum Running : ubyte {
    along,
    against,
}

struct GrainEdge {
    Vec4!double from;
    Vec4!double to;
    uint tile;
    Rim rim;
    uint face;
    uint chunk;
    uint slot;
    size_t axis;
}

struct GrainMeet {
    uint edges;
    uint chunks;
    uint nodes;
    uint seams;
    uint turned;
    uint differing;

    void note(const(ubyte)[] grain, ref const GrainEdge a, ref const GrainEdge b, Running running) {
        edges += 1;
        if (a.chunk != b.chunk) {
            chunks += 1;
        }
        if (a.slot != b.slot) {
            nodes += 1;
        } else if (a.chunk != b.chunk) {
            seams += 1;
        }
        if (a.chunk == b.chunk && a.axis != b.axis) {
            turned += 1;
        }
        if (!isSameRim(grain, a, b, running)) {
            differing += 1;
        }
    }
}

struct KeptTiles {
    uint compared;
    uint changed;
    uint unmatched;
}

KeptTiles keptTiles(const(Quad)[] before, const(Quad)[] after) {
    KeptTiles made;
    foreach (ref quad; after) {
        size_t index = 0;
        while (index < before.length && !(before[index].posAxis == quad.posAxis && before[index].material == quad.material)) {
            index += 1;
        }
        if (index < before.length) {
            made.compared += 1;
            if (before[index].materialWindow != quad.materialWindow) {
                made.changed += 1;
            }
        } else {
            made.unmatched += 1;
        }
    }
    return made;
}

Maybe!Cell emptyBesideSolid(ref const Graph graph, ChunkSlot chunk) {
    ubyte dimension = graph.layout.dimension;
    const(Chunk)* held = graph.chunks.at(chunk);
    Maybe!Cell found;
    foreach (z; 1 .. dimension - 1) {
        foreach (y; 1 .. dimension - 1) {
            foreach (x; 1 .. dimension - 1) {
                if (!found.exists && held.voxels.at(cellIndex(dimension, x, y, z)) == Material.none && isBesideSolid(held, dimension, x, y, z)) {
                    found = Maybe!Cell.of(Cell(cast(ubyte) x, cast(ubyte) y, cast(ubyte) z));
                }
            }
        }
    }
    return found;
}

bool isBesideSolid(const(Chunk)* held, ubyte dimension, uint x, uint y, uint z) {
    return held.voxels.at(cellIndex(dimension, x - 1, y, z)) != Material.none || held.voxels.at(cellIndex(dimension, x + 1, y, z)) != Material.none || held.voxels.at(cellIndex(dimension, x, y - 1, z)) != Material.none || held.voxels.at(cellIndex(dimension, x, y + 1, z)) != Material.none || held.voxels.at(cellIndex(dimension, x, y, z - 1)) != Material.none || held.voxels.at(cellIndex(dimension, x, y, z + 1)) != Material.none;
}

enum uint MOST_CELLS_DOWN = 16;

Maybe!BlockSpot chunkWithRoom(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Position at = world.game.characterState.position;
    Vec3!float down = world.game.characterState.up.scaled(-world.game.blockLength().value);
    Maybe!BlockSpot found;
    uint dropped = 0;
    while (!found.exists && dropped < MOST_CELLS_DOWN) {
        Maybe!BlockSpot here = spotAt(world.game, at);
        if (here.exists && emptyBesideSolid(*graph, ChunkSlot(graph.slotOf(here.value.chunk.node).value, here.value.chunk.corner)).exists) {
            found = here;
        }
        at = (*graph).movedBy(at, down);
        dropped += 1;
    }
    return found;
}

bool isSamePoint(Vec4!double a, Vec4!double b) {
    Vec4!double apart = a - b;
    return apart.c[0] * apart.c[0] + apart.c[1] * apart.c[1] + apart.c[2] * apart.c[2] + apart.c[3] * apart.c[3] < SAME_POINT * SAME_POINT;
}

uint[2] rimTexel(Rim rim, uint index, uint last) {
    final switch (rim) {
        case Rim.low:
            return [index, 0];
        case Rim.high:
            return [index, last];
        case Rim.first:
            return [0, index];
        case Rim.last:
            return [last, index];
    }
}

bool isSameRim(const(ubyte)[] grain, ref const GrainEdge a, ref const GrainEdge b, Running running) {
    import client.texels : GRAIN_MIPS, GRAIN_SIDE, TEXEL_BYTES, grainTexelAt;
    uint differing = 0;
    foreach (mip; 0 .. GRAIN_MIPS) {
        uint side = GRAIN_SIDE >> mip;
        foreach (index; 0 .. side) {
            uint other = index;
            if (running == Running.against) {
                other = side - 1 - index;
            }
            uint[2] at = rimTexel(a.rim, index, side - 1);
            uint[2] onto = rimTexel(b.rim, other, side - 1);
            size_t first = grainTexelAt(mip, a.tile, at[0], at[1]) * TEXEL_BYTES;
            size_t second = grainTexelAt(mip, b.tile, onto[0], onto[1]) * TEXEL_BYTES;
            foreach (channel; 0 .. TEXEL_BYTES) {
                if (grain[first + channel] != grain[second + channel]) {
                    differing += 1;
                }
            }
        }
    }
    return differing == 0;
}

struct CellGeometry {
    double scale;
    double ratio;
    double span;
    ubyte dimension;
    double[2 * ubyte.max + 2] halves;

    static CellGeometry of(ChunkLayout layout) {
        import core.stdc.math : pow;
        import geometry.honeycomb : cubeScale;
        CellGeometry made = CellGeometry(cubeScale(), layout.cellRatio, layout.cubeSpan, layout.dimension);
        foreach (half; 0 .. 2 * layout.dimension + 1) {
            made.halves[half] = made.scale * (1 - pow(made.ratio, half * 0.5)) / made.span;
        }
        return made;
    }

    Vec4!double point(Vec3!double grid) const {
        Vec4!double made = Vec4!double([halves[cast(size_t)(grid.x * 2)], halves[cast(size_t)(grid.y * 2)], halves[cast(size_t)(grid.z * 2)], 1]);
        return made.toPoint().v;
    }
}

struct ReachedChunk {
    ChunkSlot chunk;
    lorentz.Mat4!double toOwn;
}

lorentz.Mat4!double backAcross(ref const CellGeometry geometry, Corner corner, Direction direction) {
    import common.neighbors : neighborAxisMap;
    import geometry.cube : AxisMap, Sign;
    AxisMap map = neighborAxisMap(corner, direction);
    lorentz.Mat4!double unmapped;
    foreach (axis; 0 .. 3) {
        unmapped.c[map.to[axis]][axis] = 1;
    }
    unmapped.c[3][3] = 1;
    lorentz.Mat4!double mirror = lorentz.Mat4!double.identity();
    size_t axis = direction.axis;
    if (direction.sign == Sign.minus) {
        mirror.c[axis][axis] = -1;
    } else {
        double scale = geometry.scale;
        double twice = 2 / (1 - scale * scale);
        mirror.c[axis][axis] = 1 - twice;
        mirror.c[3][axis] = twice * scale;
        mirror.c[axis][3] = -twice * scale;
        mirror.c[3][3] = 1 + twice * scale * scale;
    }
    return mirror * unmapped;
}

void reachThrough(ref const Graph graph, ref const CellGeometry geometry, ChunkSlot chunk, const(ChunkSlot)[] holders, ref Array!ReachedChunk reached) {
    import common.neighbors : chunkNeighborSlot;
    import common.traversal : isListed;
    reached.clear();
    reached.append(ReachedChunk(chunk, lorentz.Mat4!double.identity()));
    size_t next = 0;
    while (next < reached.length) {
        ReachedChunk from = reached.ptr[next];
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot beside = graph.chunkNeighborSlot(from.chunk, direction);
            if (beside.exists && isListed(holders, beside.value) && !isReached(reached.slice(), beside.value)) {
                reached.append(ReachedChunk(beside.value, from.toOwn * backAcross(geometry, from.chunk.corner, direction)));
            }
        }
        next += 1;
    }
}

bool isReached(const(ReachedChunk)[] reached, ChunkSlot chunk) {
    size_t index = 0;
    while (index < reached.length && reached[index].chunk != chunk) {
        index += 1;
    }
    return index < reached.length;
}

struct ChunkVertex {
    ChunkSlot chunk;
    Vec3!int vertex;
}

void touchChunksTracing(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot holders) {
    import common.neighbors : chunkNeighborSlot, neighborAxisMap;
    import geometry.cube : Axis, Sign;
    int dimension = graph.layout.dimension;
    foreach (corner; 0 .. 8) {
        ChunkVertex[CORNER_COUNT] found;
        uint count = 1;
        found[0].chunk = chunk;
        foreach (axis; 0 .. 3) {
            found[0].vertex[axis] = ((corner >> axis) & 1) * dimension;
        }
        uint next = 0;
        while (next < count) {
            ChunkVertex at = found[next];
            foreach (axis; 0 .. 3) {
                Sign sign = Sign.minus;
                if (at.vertex[axis] == dimension) {
                    sign = Sign.plus;
                }
                Direction direction = Direction(cast(Axis) axis, sign);
                Maybe!ChunkSlot beside = graph.chunkNeighborSlot(at.chunk, direction);
                if (beside.exists) {
                    ChunkVertex reached = ChunkVertex(beside.value, neighborAxisMap(at.chunk.corner, direction).apply(at.vertex));
                    uint index = 0;
                    while (index < count && !(found[index].chunk == reached.chunk && found[index].vertex == reached.vertex)) {
                        index += 1;
                    }
                    if (index == count) {
                        assert(count < CORNER_COUNT);
                        found[count] = reached;
                        count += 1;
                    }
                }
            }
            next += 1;
        }
        foreach (ref held; found[0 .. count]) {
            size_t index = 0;
            while (index < holders.length && holders.ptr[index] != held.chunk) {
                index += 1;
            }
            if (index == holders.length) {
                holders.append(held.chunk);
            }
        }
    }
}

void meshGrain(ref Script world) {
    import client.arrivals : generateNow;
    import client.meshing : Meshed;
    import client.texels : GRAIN_SIDE, GRAIN_TILES, OCTAVES, TEXEL_BYTES, fillGrain, grainBytes, grainOf, grainTexelAt;
    size_t bytes = grainBytes();
    ubyte[] grain = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    fillGrain(grain);
    double sum = 0;
    double squares = 0;
    foreach (tile; 0 .. GRAIN_TILES) {
        double shade = 0;
        foreach (y; 0 .. GRAIN_SIDE) {
            foreach (x; 0 .. GRAIN_SIDE) {
                size_t at = grainTexelAt(0, tile, x, y) * TEXEL_BYTES;
                foreach (index, octave; OCTAVES) {
                    shade += octave.weight * grainOf(grain[at + index]);
                }
            }
        }
        shade /= GRAIN_SIDE * GRAIN_SIDE;
        sum += shade;
        squares += shade * shade;
    }
    double shadeOff = fabs(sum / GRAIN_TILES);
    double faceSpread = sqrt(squares / GRAIN_TILES);
    world.defaultWorld();
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Maybe!BlockSpot spot = chunkWithRoom(world);
    world.check(spot.exists, "no chunk on the way down under the body has an empty cell beside a solid one");
    GrainMeet meet;
    KeptTiles kept;
    KeptTiles restored;
    uint faced = 0;
    if (!world.isFailed) {
        ChunkSlot home = ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner);
        Array!ChunkSlot tracing;
        (*graph).touchChunksTracing(home, tracing);
        Array!ChunkSlot holders;
        holders.append(home);
        foreach (chunk; tracing.slice()) {
            if (graph.chunks.at(chunk).state == ChunkState.fresh) {
                (*graph).generateNow(chunk);
            }
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                holders.append(chunk);
            }
        }
        tracing.release();
        CellGeometry geometry = CellGeometry.of(graph.layout);
        Array!ReachedChunk reached;
        reachThrough(*graph, geometry, home, holders.slice(), reached);
        Mesher mesher;
        mesher.setup(graph.layout.dimension, graph.materials());
        Array!GrainEdge edges;
        uint faces = 0;
        foreach (index, ref around; reached.slice()) {
            Meshed meshed = mesher.mesh(*graph, around.chunk, Level.fine);
            foreach (ref quad; meshed.quads) {
                Vec3!int voxel = quad.voxel();
                size_t axis = quad.axis();
                Vec4!double[4] corners;
                foreach (corner; 0 .. 4) {
                    Vec3!double at = Vec3!double(voxel.x, voxel.y, voxel.z);
                    at[(axis + 1) % 3] += corner & 1;
                    at[(axis + 2) % 3] += corner >> 1;
                    corners[corner] = around.toOwn * geometry.point(at);
                }
                uint tile = (quad.materialWindow >> WINDOW_SHIFT) & (GRAIN_TILES - 1);
                foreach (rim, ends; RIM_CORNERS) {
                    edges.append(GrainEdge(corners[ends[0]], corners[ends[1]], tile, cast(Rim) rim, faces, cast(uint) index, around.chunk.slot, axis));
                }
                faces += 1;
            }
        }
        Array!Quad before;
        before.appendAll(mesher.mesh(*graph, home, Level.fine).quads);
        faced = cast(uint) before.length;
        Maybe!Cell beside = emptyBesideSolid(*graph, home);
        world.check(beside.exists, "the chunk the body stands in has no empty cell beside a solid one");
        if (beside.exists) {
            world.game.world.setVoxel(spot.value.chunk, beside.value, world.game.materialNamed("base:fired-brick"));
            kept = keptTiles(before.slice(), mesher.mesh(*graph, home, Level.fine).quads);
            world.game.world.setVoxel(spot.value.chunk, beside.value, Material.none);
            restored = keptTiles(before.slice(), mesher.mesh(*graph, home, Level.fine).quads);
        }
        before.release();
        mesher.release();
        foreach (first; 0 .. edges.length) {
            foreach (second; first + 1 .. edges.length) {
                const(GrainEdge)* a = &edges.ptr[first];
                const(GrainEdge)* b = &edges.ptr[second];
                if (a.face != b.face && isSamePoint(a.from, b.from) && isSamePoint(a.to, b.to)) {
                    meet.note(grain, *a, *b, Running.along);
                } else if (a.face != b.face && isSamePoint(a.from, b.to) && isSamePoint(a.to, b.from)) {
                    meet.note(grain, *a, *b, Running.against);
                }
            }
        }
        edges.release();
        reached.release();
        holders.release();
    }
    free(grain.ptr);
    world.claim(Topic.perception, "Texture grain runs on across block edges: wherever two faces meet along an edge, in one plane or around a block's corner, across chunk and node borders, the grain along the edge is the same on both faces at every mip level, so no edge shows a step.", meet.edges > 0 && meet.nodes > 0 && meet.seams > 0 && meet.turned > 0 && meet.differing == 0, Measure.of("shared edges", meet.edges), Measure.of("across chunk borders", meet.chunks), Measure.of("across node borders", meet.nodes), Measure.of("across chunk borders within a node", meet.seams), Measure.of("around a block's corner", meet.turned), Measure.of("edges whose grain differs", meet.differing));
    world.claim(Topic.perception, "A face's grain is fixed by where the face lies and what it is made of: placing a block in an empty cell beside solid ones re-meshes the chunk and every face there before and after keeps its grain, and breaking the block again meshes the chunk back to the same faces with the same grain.", kept.compared > 0 && kept.changed == 0 && restored.changed == 0 && restored.unmatched == 0 && restored.compared == faced, Measure.of("faces before", faced), Measure.of("faces kept beside the placed block", kept.compared), Measure.of("of them with another grain", kept.changed), Measure.of("faces after breaking it again", restored.compared), Measure.of("of them with another grain", restored.changed), Measure.of("faces not there before", restored.unmatched));
    world.claim(Topic.perception, "Texture grain adds nothing to a material's mean colour: over all its tiles the grain's mean shade is 1 to within 0.002 of its amplitude, while one face's mean follows the grain it carries, which runs on across its edges.", shadeOff <= GRAIN_WINDOW_SHADE, Measure.of("tiles", GRAIN_TILES), Measure.of("mean grain over the tiles", cast(float) shadeOff), Measure.of("root mean square of a face's mean grain", cast(float) faceSpread), Measure.of("grass: root mean square of a face's mean shade", cast(float)(faceSpread * world.game.loaded.materials.grains.ptr[world.game.materialNamed("base:grass").id])));
}

double edgeUnevenness(BlockShape shape, ubyte dimension) {
    import core.stdc.math : acosh;
    CellGeometry geometry = CellGeometry.of(ChunkLayout.make(dimension, shape));
    double shortest = double.infinity;
    double longest = 0;
    foreach (x; 0 .. dimension) {
        foreach (y; 0 .. dimension + 1) {
            foreach (z; 0 .. dimension + 1) {
                double length = acosh(-geometry.point(Vec3!double(x, y, z)).minkowski(geometry.point(Vec3!double(x + 1, y, z))));
                shortest = lowerOf(shortest, length);
                longest = higherOf(longest, length);
            }
        }
    }
    return longest / shortest;
}

enum double SHAPE_WALK_SECONDS = 1;
enum float LEAST_SHAPE_WALK = 0.1f;

void meshShapes(ref Script world) {
    world.defaultWorld();
    Worldgen worldgen = world.game.world.graph.worldgen;
    ubyte dimension = world.game.world.graph.layout.dimension;
    double squeezed = edgeUnevenness(BlockShape.evenVolume, dimension);
    double even = edgeUnevenness(BlockShape.evenEdges, dimension);
    world.claim(Topic.world, "In a world of even edges the longest edge of a block and the shortest are nearer in length than in a world of even volume.", even < squeezed, Measure.of("longest over shortest with even volume", squeezed), Measure.of("with even edges", even));
    worldgen.shape = BlockShape.evenEdges;
    world.game.rebuildWorld(worldgen);
    world.game.startOver();
    StructureProblem placed = placeStructure(world.game);
    world.check(!placed.isPresent, "%s", placed.text.ptr);
    if (!world.isFailed) {
        Length before = world.game.traveled;
        world.press(SHAPE_WALK_SECONDS, Key.forward);
        world.wait(SHAPE_WALK_SECONDS);
        world.claim(Topic.world, "A body stands and walks in a world of even edges as in any other.", world.game.characterState.footing == Footing.grounded && (world.game.traveled - before).value > LEAST_SHAPE_WALK, Measure.of("walked", (world.game.traveled - before).value));
        Writer writer;
        writeGame(world.game, writer);
        Maybe!SaveEntry entry = entryOf("even-1", writer.bytes.slice());
        world.claim(Topic.saves, "A save keeps the block shape its world was made with.", entry.exists && entry.value.shape == BlockShape.evenEdges);
        writer.bytes.release();
    }
}

void dropChunk(ref Graph graph, ChunkSlot slot) {
    Chunk* chunk = graph.chunks.existing(slot);
    chunk.releaseVoxels();
    chunk.unmarkQueued();
    chunk.state = ChunkState.dropped;
}

void restoreChunk(ref Graph graph, ChunkSlot slot) {
    import client.arrivals : populateChunk;
    import client.tasks : GenKind;
    import common.worldgen.generation : generatedAt;
    graph.populateChunk(slot, generatedAt(graph.view, slot.slot, slot.corner), GenKind.restoring);
}

void meshRelaid(ref Script world) {
    import common.neighbors : chunkNeighborSlot;
    world.defaultWorld();
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Maybe!BlockSpot spot = spotAt(world.game, world.game.characterState.position);
    world.check(spot.exists, "the body stands in no loaded chunk");
    if (!world.isFailed) {
        ChunkSlot laid = ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner);
        Maybe!ChunkSlot beside;
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot neighbor = (*graph).chunkNeighborSlot(laid, direction);
            if (!beside.exists && neighbor.exists && (*graph).needsMesh(neighbor.value)) {
                beside = neighbor;
            }
        }
        world.check((*graph).needsMesh(laid) && beside.exists, "the chunk the body stands in has no meshed neighbour, or needs no mesh itself");
        if (!world.isFailed) {
            graph.chunks.existing(laid).markLayered();
            dropChunk(*graph, laid);
            dropChunk(*graph, beside.value);
            restoreChunk(*graph, laid);
            world.check(graph.chunks.at(laid).isQueued, "a chunk that lost its laid plants when it was dropped was restored without being queued to mesh again");
            restoreChunk(*graph, beside.value);
            world.check(graph.chunks.at(beside.value).isQueued, "a chunk restored after its neighbour lost its laid plants was not queued to mesh again");
            dropChunk(*graph, beside.value);
            world.game.world.layVoxel(laid, Cell(0, 0, 0), world.game.materialNamed("base:fired-brick"));
            restoreChunk(*graph, beside.value);
            world.check(graph.chunks.at(beside.value).isQueued, "a chunk restored after a block was laid in its neighbour was not queued to mesh again");
        }
    }
}

enum float BACKLOG_RADIUS = 3.0f;
enum double MOST_BACKLOG_SECONDS = 60;
enum uint BACKLOG_CHECKS = 8;

void meshFrame(ref Script world, ref MeshBatch batch, Deadline deadline) {
    LocalWorld* local = &world.game.world;
    batch.sort(*local);
    batch.begin(*local, 1, local.graph.layout.dimension, deadline, Help.given);
    Executor(null).run(&batch.job);
    batch.settle(local.graph, local.streamer, local.listVersion);
}

bool isRecorded(ref const MeshBatch batch, ChunkSlot chunk) {
    const(MeshRecord)[] records = batch.workers.ptr[0].records.slice();
    size_t index = 0;
    while (index < records.length && records[index].slot != chunk) {
        index += 1;
    }
    return index < records.length;
}

uint queueEverything(ref Graph graph) {
    uint queued = 0;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.needsMesh(chunk) && graph.chunks.lightAt(chunk).isLightable()) {
            graph.chunks.remeasureRoom(chunk);
            graph.markChanged(chunk);
            queued += 1;
        }
    }
    return queued;
}

void meshEdited(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.world.renderRadius = BACKLOG_RADIUS;
    world.live();
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    double waited = 0;
    world.step();
    while (!world.isFailed && !world.game.world.isWorldgenSettled() && waited < MOST_BACKLOG_SECONDS) {
        world.step();
        waited += world.timestep.value;
    }
    world.check(world.game.world.isWorldgenSettled(), "the plane around the start did not finish loading in %.0f s of play", MOST_BACKLOG_SECONDS);
    if (!world.isFailed) {
        LocalWorld* local = &world.game.world;
        MeshBatch batch;
        meshFrame(world, batch, Deadline.init);
        uint queued = queueEverything(local.graph);
        Maybe!GraphCastHit hit = local.castCenterRay();
        world.check(hit.exists && world.breakBlock(), "could not break the block under the body");
        if (!world.isFailed) {
            ChunkSlot broken = ChunkSlot(local.graph.slotOf(hit.value.chunk.node).value, hit.value.chunk.corner);
            uint lightChecks = BACKLOG_CHECKS;
            local.light.settle(local.graph, Executor(null), Deadline.counted(&lightChecks), local.vantage());
            uint meshChecks = BACKLOG_CHECKS;
            meshFrame(world, batch, Deadline.counted(&meshChecks));
            world.claim(Topic.world, "A block the player breaks is gone from the picture in the next frame, however much around it still waits to be lit and drawn.", isRecorded(batch, broken) && !local.graph.chunks.at(broken).isQueued, Measure.of("chunks waiting", queued), Measure.of("chunks drawn in that frame", cast(uint) batch.workers.ptr[0].records.length));
        }
        batch.release();
    }
}

void meshRestored(ref Script world) {
    import client.arrivals : generateNow, populateChunk;
    import client.tasks : GenKind;
    import common.neighbors : chunkNeighborSlot;
    import common.worldgen.generation : generatedAt;
    world.defaultWorld();
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Maybe!BlockSpot spot = spotAt(world.game, world.game.characterState.position);
    world.check(spot.exists, "the body stands in no loaded chunk");
    if (!world.isFailed) {
        ChunkSlot restored = ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner);
        Maybe!ChunkSlot arriving;
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot beside = (*graph).chunkNeighborSlot(restored, direction);
            if (!arriving.exists && beside.exists && graph.chunks.has(beside.value.slot) && graph.chunks.at(beside.value).state == ChunkState.populated && (*graph).needsMesh(beside.value)) {
                arriving = beside;
            }
        }
        world.check((*graph).needsMesh(restored) && arriving.exists, "the chunk the body stands in has no meshed neighbour, or needs no mesh itself");
        if (!world.isFailed) {
            Chunk* kept = graph.chunks.existing(restored);
            kept.releaseVoxels();
            kept.state = ChunkState.dropped;
            Chunk* other = graph.chunks.existing(arriving.value);
            other.releaseVoxels();
            other.state = ChunkState.fresh;
            (*graph).generateNow(arriving.value);
            world.check(graph.chunks.at(restored).state == ChunkState.generating, "a fresh neighbour arriving did not restore the dropped chunk beside it");
            if (!world.isFailed) {
                graph.chunks.existing(restored).unmarkQueued();
                (*graph).populateChunk(restored, generatedAt(graph.view, restored.slot, restored.corner), GenKind.restoring);
                world.check(graph.chunks.at(restored).isQueued, "a chunk restored because a fresh neighbour arrived while it was dropped was not queued to mesh again, so it would keep faces it hid toward the missing neighbour");
            }
        }
    }
}
