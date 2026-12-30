module check.loadmemory;

import core.stdc.math : asinf, floorf, sinhf, tanf;
import core.stdc.stdio : FILE, fclose, fopen, fprintf, fscanf;
import base.array : Array;
import base.hashmap : HashMap, HashTable;
import base.heap : WorkHeap;
import base.maybe : MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : higherOf, lowerOf;
import base.parallel : ConcurrentQueue, QueueCell;
import base.slab : RunPool, SLAB_SIZE, Slab, SlabList;
import check.loadmeshes : isSettledSolid;
import client.graphics.renderer : Renderer;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.graphics.voxels.meshes : ChunkMeshes;
import client.growing : worldHost;
import client.streaming : Streamer;
import client.tasks : TaskQueues;
import client.tilepaint : PlanOutputs, TilePainter;
import client.tiles : TileHost;
import client.tilework : TileWork;
import client.world : LocalWorld;
import common.graph : Graph, Node, NodeContent;
import common.lightfield : ChunkLight;
import common.material : Material;
import common.neighbors : touchChunksAround;
import common.node : Chunk, ChunkSlot, ChunkState, cellCount;
import common.traversal : Collected, NearbyNode, NearbyScratch;
import common.view : GraphView;
import common.worldgen.blueprint : Blueprint, Brush, RunRef, TileRecord, TileState;
import common.worldgen.building : Building;
import common.worldgen.generation : NodeState;
import common.worldgen.gravity : NearGround, isGravityKnown, nearestGround;
import common.worldgen.grounds : HorosphereForm;
import common.worldgen.horospheres : HorosphereKind, HorosphereStage, Horospheres, NodeHorospheres, NodeRises, ROOT;
import common.worldgen.store : NodeStructure, StructureStore;
import common.worldgen.structure : nodeToNode;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT;
import geometry.lorentz : Point;

struct HeapBytes {
    size_t used;
    size_t held;
}

version (Windows) {
    import core.sys.windows.psapi : GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS;
    import core.sys.windows.winbase : GetCurrentProcess;

    PROCESS_MEMORY_COUNTERS memoryCounters() {
        PROCESS_MEMORY_COUNTERS counters;
        GetProcessMemoryInfo(GetCurrentProcess(), &counters, PROCESS_MEMORY_COUNTERS.sizeof);
        return counters;
    }

    size_t residentBytes() {
        return memoryCounters().WorkingSetSize;
    }

    size_t peakResidentBytes() {
        return memoryCounters().PeakWorkingSetSize;
    }

    HeapBytes heapBytes() {
        return HeapBytes(memoryCounters().PagefileUsage, 0);
    }
} else version (OSX) {
    enum int MACH_TASK_BASIC_INFO = 20;

    struct MachTaskBasicInfo {
        ulong virtualSize;
        ulong residentSize;
        ulong residentSizeMax;
        int[2] userTime;
        int[2] systemTime;
        int policy;
        int suspendCount;
    }

    struct MallocStatistics {
        uint blocksInUse;
        size_t sizeInUse;
        size_t maxSizeInUse;
        size_t sizeAllocated;
    }

    extern (C) nothrow @nogc {
        extern __gshared uint mach_task_self_;
        int task_info(uint task, int flavor, int* info, uint* count);
        void malloc_zone_statistics(void* zone, MallocStatistics* statistics);
    }

    MachTaskBasicInfo taskInfo() {
        MachTaskBasicInfo info;
        uint count = MachTaskBasicInfo.sizeof / int.sizeof;
        task_info(mach_task_self_, MACH_TASK_BASIC_INFO, cast(int*) &info, &count);
        return info;
    }

    size_t residentBytes() {
        return cast(size_t) taskInfo().residentSize;
    }

    size_t peakResidentBytes() {
        return cast(size_t) taskInfo().residentSizeMax;
    }

    HeapBytes heapBytes() {
        MallocStatistics statistics;
        malloc_zone_statistics(null, &statistics);
        return HeapBytes(statistics.sizeInUse, statistics.sizeAllocated - statistics.sizeInUse);
    }
} else {
    import core.sys.posix.sys.resource : RUSAGE_SELF, getrusage, rusage;
    import base.pages : pageSize;
    import bindings.platform : mallinfo2;

    enum string STATM_PATH = "/proc/self/statm";
    enum size_t BYTES_PER_KILOBYTE = 1024;

    size_t residentBytes() {
        FILE* statm = fopen(STATM_PATH, "r");
        size_t total = 0;
        size_t resident = 0;
        if (statm !is null) {
            fscanf(statm, "%zu %zu", &total, &resident);
            fclose(statm);
        }
        return resident * pageSize();
    }

    size_t peakResidentBytes() {
        rusage usage;
        getrusage(RUSAGE_SELF, &usage);
        return cast(size_t) usage.ru_maxrss * BYTES_PER_KILOBYTE;
    }

    HeapBytes heapBytes() {
        auto info = mallinfo2();
        return HeapBytes(info.uordblks + info.hblkhd, info.fordblks);
    }
}

enum size_t BYTES_PER_MEGABYTE = 1024 * 1024;
enum size_t SLOT_RECORD_BYTES = Node.sizeof + NodeState.sizeof + NodeStructure.sizeof + NodeHorospheres.sizeof + NodeRises.sizeof + uint.sizeof;

void printMemory(FILE* report, ref const LocalWorld world) {
    const(Graph)* graph = &world.graph;
    size_t buildings = 0;
    size_t buildingBytes = 0;
    size_t holding = 0;
    size_t unknownHorospheres = 0;
    size_t stated = 0;
    size_t touched = 0;
    size_t referenced = 0;
    size_t parents = 0;
    size_t recent = 0;
    foreach (slot; 0 .. graph.slotCount) {
        const(Node)* node = graph.nodeAt(slot);
        const(Building)* building = graph.structures.buildingAt(slot);
        if (building !is null) {
            buildings += 1;
            buildingBytes += building.paintBytes();
        }
        if (graph.chunks.has(slot)) {
            holding += 1;
            if (!graph.horospheres.hasHorospheresAt(slot)) {
                unknownHorospheres += 1;
            }
        }
        if (node.hasState) {
            stated += 1;
        }
        if (graph.structures.touchesAt(slot).length > 0) {
            touched += 1;
        }
        if (node.references > 0) {
            referenced += 1;
        }
        if (node.liveChildren > 0) {
            parents += 1;
        }
        if (slot < world.evictor.recent.count && world.evictor.recent.has(slot)) {
            recent += 1;
        }
    }
    size_t denseBytes = denseVoxelBytes(*graph);
    size_t liveHorospheres = 0;
    size_t tiledHorospheres = 0;
    foreach (ref horosphere; graph.horospheres.horospheres.slice()) {
        if (horosphere.stage != HorosphereStage.free) {
            liveHorospheres += 1;
        }
        if (horosphere.tiles > 0) {
            tiledHorospheres += 1;
        }
    }
    fprintf(report, "horospheres live=%zu with tiles=%zu\n", liveHorospheres, tiledHorospheres);
    size_t solidBlocks = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            uint corner = 0;
            while (corner < CORNER_COUNT && isSettledSolid(graph.materials(), graph.chunks.at(ChunkSlot(slot, cast(Corner) corner)))) {
                corner += 1;
            }
            if (corner == CORNER_COUNT) {
                solidBlocks += 1;
            }
        }
    }
    fprintf(report, "chunk blocks whose chunks are all settled and filled with something opaque: %zu\n", solidBlocks);
    fprintf(report, "nodes holding chunks=%zu (horospheres never stored %zu) with state=%zu, structure-touched=%zu referenced=%zu with children=%zu recent=%zu\n", holding, unknownHorospheres, stated, touched, referenced, parents, recent);
    size_t nodeBytes = cast(size_t) graph.slotCount * SLOT_RECORD_BYTES;
    size_t chunkBytes = cast(size_t) graph.chunks.blockCount * CORNER_COUNT * Chunk.sizeof;
    HeapBytes heap = heapBytes();
    fprintf(report, "memory: rss now=%zuMB peak=%zuMB, malloc in use %zuMB and free but held %zuMB, nodes=%u of %u slots (%zuMB), %u chunk blocks (%zuMB) buildings=%zu (%zuMB) dense voxels %zuMB\n", residentBytes() / BYTES_PER_MEGABYTE, peakResidentBytes() / BYTES_PER_MEGABYTE, heap.used / BYTES_PER_MEGABYTE, heap.held / BYTES_PER_MEGABYTE, graph.liveCount, graph.slotCount, nodeBytes / BYTES_PER_MEGABYTE, graph.chunks.blockCount, chunkBytes / BYTES_PER_MEGABYTE, buildings, buildingBytes / BYTES_PER_MEGABYTE, denseBytes / BYTES_PER_MEGABYTE);
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    size_t brushBytes = bytesIn(blueprint.placed.brushes) + bytesIn(blueprint.placed.rhythms) + bytesIn(blueprint.placed.runs);
    foreach (ref tile; blueprint.tiles) {
        brushBytes += bytesIn(tile.painted.brushes) + bytesIn(tile.painted.rhythms) + bytesIn(tile.painted.runs);
    }
    size_t runBytes = 0;
    foreach (ref listed; blueprint.runsOn) {
        runBytes += listed.capacity * RunRef.sizeof;
    }
    fprintf(report, "blueprint: %zu lines (%zu free), %zu brushes (%zuMB, line runs %zuMB), %zu edges, tiles %zu live %zu dropped %zu free, %u painted again\n", blueprint.lines.length, blueprint.freeLines.length, blueprint.brushTotal(), brushBytes / BYTES_PER_MEGABYTE, runBytes / BYTES_PER_MEGABYTE, blueprint.edgeCount(), blueprint.liveTiles.length, blueprint.droppedTiles.length, blueprint.freeTiles.length, blueprint.restoredTiles);
}

size_t bytesIn(T)(ref const Array!T array) {
    return array.capacity * T.sizeof;
}

size_t bytesIn(K, V)(ref const HashMap!(K, V) map) {
    return map.current.bytes() + map.previous.bytes() + bytesIn(cast(const(HashTable!(K, V))*) map.publishedBits) + bytesIn(map.next);
}

size_t bytesIn(K, V)(const(HashTable!(K, V))* table) {
    if (table is null) {
        return 0;
    } else {
        return table.bytes();
    }
}

size_t bytesIn(T)(ref const Slab!T slab) {
    size_t blocks = 0;
    foreach (block; slab.blocks.slice()) {
        if (block !is null) {
            blocks += 1;
        }
    }
    return blocks * SLAB_SIZE * T.sizeof + bytesIn(slab.blocks) + bytesIn(slab.noted.words);
}

size_t bytesIn(T)(ref const SlabList!T list) {
    return bytesIn(list.items);
}

size_t bytesIn(T)(ref const RunPool!T pool) {
    size_t bytes = bytesIn(pool.items);
    foreach (ref list; pool.free) {
        bytes += bytesIn(list);
    }
    return bytes;
}

size_t bytesIn(T)(ref const ConcurrentQueue!T queue) {
    return (queue.mask + 1) * QueueCell!T.sizeof;
}

size_t bytesIn(T)(ref const WorkHeap!T heap) {
    return bytesIn(heap.entries) + bytesIn(heap.items) + bytesIn(heap.spare);
}

size_t bytesIn(ref const NearbyScratch scratch) {
    size_t bytes = bytesIn(scratch.nodes) + bytesIn(scratch.collected) + bytesIn(scratch.candidates) + bytesIn(scratch.kinds) + bytesIn(scratch.blocks) + bytesIn(scratch.around) + bytesIn(scratch.chain) + bytesIn(scratch.claimed) + bytesIn(scratch.rederived.words) + bytesIn(scratch.derived) + bytesIn(scratch.outputs);
    foreach (ref batch; scratch.derived.slice()) {
        bytes += bytesIn(batch);
    }
    foreach (ref output; scratch.outputs.slice()) {
        bytes += bytesIn(output.found) + bytesIn(output.unknown) + bytesIn(output.missing);
    }
    return bytes + bytesIn(scratch.serial.found) + bytesIn(scratch.serial.unknown) + bytesIn(scratch.serial.missing);
}

size_t bytesIn(ref const GraphView view) {
    return bytesIn(view.nodes) + bytesIn(view.wanted) + bytesIn(view.wantedPaths) + bytesIn(view.virtualIds) + bytesIn(view.missingChildren) + bytesIn(view.statesOfSlots) + bytesIn(view.refs) + bytesIn(view.refsOfNodes) + bytesIn(view.risingFound) + bytesIn(view.rising) + bytesIn(view.choices) + bytesIn(view.storedSlots) + bytesIn(view.risingKeys) + bytesIn(view.choiceKeys);
}

size_t bytesIn(ref const TileWork work) {
    size_t bytes = bytesIn(work.hosts) + bytesIn(work.planOf) + bytesIn(work.lineIndices) + bytesIn(work.planning) + bytesIn(work.blocked);
    foreach (ref lane; work.lanes) {
        bytes += bytesIn(lane.tasks) + bytesIn(lane.paths) + bytesIn(lane.outputOf) + bytesIn(lane.covered) + bytesIn(lane.taskOf);
        foreach (ref painter; lane.painters.slice()) {
            bytes += TilePainter.sizeof + bytesIn(painter.known) + bytesIn(painter.lines) + bytesIn(painter.brushes) + bytesIn(painter.touches) + bytesIn(painter.stops) + bytesIn(painter.strokes) + bytesIn(painter.paths) + bytesIn(painter.outputs);
        }
    }
    foreach (host; work.hosts.slice()) {
        const(PlanOutputs)* plan = &host.plan;
        bytes += TileHost.sizeof + bytesIn(plan.tiles) + bytesIn(plan.paths) + bytesIn(plan.results) + bytesIn(plan.usedRecords) + bytesIn(plan.measures);
    }
    return bytes;
}

size_t denseChunkCount(ref const Graph graph) {
    size_t dense = 0;
    foreach (index; 0 .. cast(size_t) graph.chunks.blockCount * CORNER_COUNT) {
        if (!graph.chunks.records.at(index).voxels.isUniform()) {
            dense += 1;
        }
    }
    return dense;
}

size_t denseVoxelBytes(ref const Graph graph) {
    return denseChunkCount(graph) * cellCount(graph.layout.dimension) * Material.sizeof;
}

size_t lightBytes(ref const Graph graph) {
    size_t fields = 0;
    foreach (index; 0 .. cast(size_t) graph.chunks.blockCount * CORNER_COUNT) {
        const(ChunkLight)* light = graph.chunks.lights.at(index);
        if (light.air !is null) {
            fields += 1;
        }
        if (light.glow !is null) {
            fields += 1;
        }
    }
    return fields * cellCount(graph.layout.dimension) * ushort.sizeof + bytesIn(graph.chunks.lights);
}

size_t megabytes(size_t bytes) {
    return bytes / BYTES_PER_MEGABYTE;
}

void printMemoryParts(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    const(Graph)* graph = &world.graph;
    const(StructureStore)* structures = &graph.structures;
    const(Horospheres)* horospheres = &graph.horospheres;
    const(Blueprint)* blueprint = &structures.blueprint;
    size_t perSlot = bytesIn(graph.nodes) + bytesIn(graph.states) + bytesIn(structures.nodes) + bytesIn(horospheres.nodes) + bytesIn(horospheres.rises) + bytesIn(graph.chunks.blocks);
    size_t denseBytes = denseVoxelBytes(*graph);
    fprintf(report, "memory by part (MB):\n");
    fprintf(report, "  graph: per-slot records %zu, id map %zu, free slots %zu, chunk records %zu, dense voxels %zu, chunk queues %zu\n", megabytes(perSlot), megabytes(bytesIn(graph.slots)), megabytes(bytesIn(graph.freeSlots.listed.words) + bytesIn(graph.freeSlots.summary)), megabytes(bytesIn(graph.chunks.records)), megabytes(denseBytes), megabytes(bytesIn(graph.chunks.changed) + bytesIn(graph.chunks.restores)));
    size_t reachBytes = bytesIn(structures.strokes.lists) + bytesIn(structures.strokes.reaches) + bytesIn(structures.strokes.freeLists) + bytesIn(structures.strokes.found) + bytesIn(structures.strokes.walk.visits) + bytesIn(structures.strokes.walk.seen);
    foreach (ref list; structures.strokes.reaches.slice()) {
        reachBytes += bytesIn(list);
    }
    size_t buildingBytes = bytesIn(structures.buildings) + bytesIn(structures.freeBuildings);
    size_t builtStrokeBytes = 0;
    foreach (slot; 0 .. graph.slotCount) {
        const(Building)* building = structures.buildingAt(slot);
        if (building !is null) {
            buildingBytes += building.paintBytes() + bytesIn(building.materials);
            builtStrokeBytes += bytesIn(building.strokes);
        }
    }
    size_t brushBytes = bytesIn(blueprint.placed.brushes) + bytesIn(blueprint.placed.runs);
    size_t paintedStrokeBytes = bytesIn(blueprint.placed.strokes) + bytesIn(blueprint.placed.strokeRuns) + bytesIn(blueprint.placed.reached);
    size_t recordBytes = bytesIn(blueprint.tiles) + bytesIn(blueprint.liveTiles) + bytesIn(blueprint.droppedTiles) + bytesIn(blueprint.freeTiles);
    foreach (ref tile; blueprint.tiles) {
        brushBytes += bytesIn(tile.painted.brushes) + bytesIn(tile.painted.runs);
        paintedStrokeBytes += bytesIn(tile.painted.strokes) + bytesIn(tile.painted.strokeRuns) + bytesIn(tile.painted.reached);
        recordBytes += bytesIn(tile.edges);
    }
    size_t pendingBytes = bytesIn(structures.pending) + bytesIn(structures.pendingTouches);
    fprintf(report, "  structures: touches %zu, pending touches %zu, tiled faces %zu, buildings %zu; strokes in tiles %zu, reach index %zu, in buildings %zu\n", megabytes(bytesIn(structures.touches)), megabytes(pendingBytes), megabytes(bytesIn(structures.tiledFaces)), megabytes(buildingBytes), megabytes(paintedStrokeBytes), megabytes(reachBytes), megabytes(builtStrokeBytes));
    size_t runBytes = bytesIn(blueprint.runsOn);
    foreach (ref listed; blueprint.runsOn) {
        runBytes += bytesIn(listed);
    }
    fprintf(report, "  blueprint: brushes %zu, runs on lines %zu, lines %zu, tiles %zu, line index %zu, touched edges %zu, claims %zu\n", megabytes(brushBytes), megabytes(runBytes), megabytes(bytesIn(blueprint.lines) + bytesIn(blueprint.lineStates) + bytesIn(blueprint.freeLines)), megabytes(recordBytes), megabytes(bytesIn(blueprint.lineIndex)), megabytes(bytesIn(blueprint.touchedEdges)), megabytes(bytesIn(blueprint.claims)));
    fprintf(report, "  horospheres: refs %zu, horospheres %zu, rising %zu, others %zu\n", megabytes(bytesIn(horospheres.refs)), megabytes(bytesIn(horospheres.horospheres)), megabytes(bytesIn(horospheres.risingFrom) + bytesIn(horospheres.rising)), megabytes(bytesIn(horospheres.forced) + bytesIn(horospheres.horosphereOf) + bytesIn(horospheres.freeHorospheres)));
    size_t viewBytes = bytesIn(graph.ownView);
    foreach (ref view; graph.threadViews.views.slice()) {
        viewBytes += bytesIn(view);
    }
    size_t tileBytes = 0;
    if (worldHost(*graph) !is null) {
        tileBytes = bytesIn(worldHost(*graph).tiles);
    }
    fprintf(report, "  scratch: nearby sets %zu and %zu, graph views %zu, tile painting %zu\n", megabytes(bytesIn(world.nearby[0])), megabytes(bytesIn(world.nearby[1])), megabytes(viewBytes), megabytes(tileBytes));
    const(Streamer)* streamer = &world.streamer;
    size_t streamBytes = bytesIn(streamer.buildingSlots) + bytesIn(streamer.urgentBuildingSlots) + bytesIn(streamer.planned) + bytesIn(streamer.made) + bytesIn(streamer.facts) + bytesIn(streamer.waiting) + bytesIn(streamer.nearCamera) + bytesIn(streamer.integrator.arrivals);
    const(TaskQueues)* queues = streamer.queues;
    size_t queueBytes = bytesIn(queues.generations) + bytesIn(queues.buildings) + bytesIn(queues.finished) + bytesIn(queues.made);
    fprintf(report, "  streaming: rescan marks %zu, work lists %zu, task queues %zu, eviction marks %zu\n", megabytes(bytesIn(streamer.rescanAt)), megabytes(streamBytes), megabytes(queueBytes), megabytes(bytesIn(world.evictor.recent.words) + bytesIn(world.evictor.stack)));
    const(ChunkMeshes)* meshes = &renderer.meshes;
    size_t drawBytes = bytesIn(meshes.renderBlocks) + bytesIn(meshes.freeRenderBlocks) + bytesIn(meshes.drawableChunks) + bytesIn(meshes.drawableRecords) + bytesIn(meshes.placedVersions) + bytesIn(meshes.unlisted);
    size_t allocatorBytes = bytesIn(meshes.allocator.ranges) + bytesIn(meshes.allocator.spare) + bytesIn(meshes.allocator.starts) + bytesIn(meshes.allocator.ends);
    size_t mappedBytes = cast(size_t)(meshes.faces.staging.size + meshes.cubeFrames.size + meshes.nodes.size + meshes.drawables.size);
    fprintf(report, "  rendering: chunk records %zu, draw lists %zu, face allocator %zu, mapped buffers %zu; on the device faces %zu, draw buffers %zu\n", megabytes(bytesIn(meshes.chunks)), megabytes(drawBytes), megabytes(allocatorBytes), megabytes(mappedBytes), megabytes(cast(size_t) meshes.faces.device.size), megabytes(cast(size_t)(meshes.transforms.size + meshes.commands.size)));
}

enum uint SHELL_COUNT = 14;
enum uint OUTSIDE_SHELLS = SHELL_COUNT;

struct DistanceShell {
    size_t nodes;
    size_t holding;
    size_t singleFill;
    size_t dense;
    size_t undrawn;
    size_t faces;
    size_t buildings;
    size_t buildingBytes;
    size_t tiles;
    size_t unlistedTiles;
    size_t edgeTiles;
    size_t blankTiles;
    size_t blankEdgeTiles;
    size_t brushes;
    size_t[NodeContent.max + 1] contents;
}

bool isBlank(ref const TileRecord tile) {
    return tile.painted.brushes.length == 0 && tile.painted.strokes.length == 0 && tile.edges.length == 0;
}

bool isEdgeTile(ref const TileRecord tile) {
    return tile.feature >= FACE_COUNT + CORNER_COUNT;
}

uint shellAt(Point!float eye, Point!float center) {
    return lowerOf(cast(uint) floorf(eye.distance(center)), SHELL_COUNT - 1);
}

bool isSingleFill(ref const Graph graph, uint slot) {
    const(Chunk)* first = graph.chunks.at(ChunkSlot(slot, Corner.first));
    uint corner = 0;
    while (corner < CORNER_COUNT && isFilledLike(graph.chunks.at(ChunkSlot(slot, cast(Corner) corner)), first)) {
        corner += 1;
    }
    return corner == CORNER_COUNT;
}

bool isFilledLike(const(Chunk)* chunk, const(Chunk)* first) {
    return chunk.state == ChunkState.populated && chunk.voxels.isUniform() && !chunk.isEdited && !chunk.isQueued && chunk.voxels.bits == first.voxels.bits && chunk.hasDeferredMaterials == first.hasDeferredMaterials;
}

bool hasFaces(ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk) {
    return renderer.meshes.faceCountOf(graph.chunks.blockOf(chunk.slot), chunk.corner) > 0;
}

bool isBesideFaces(ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot around) {
    around.clear();
    around.append(chunk);
    graph.touchChunksAround(chunk, around);
    size_t index = 0;
    while (index < around.length && !hasFaces(renderer, graph, around.ptr[index])) {
        index += 1;
    }
    return index < around.length;
}

void printShells(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    Array!ChunkSlot around;
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    Point!float eye = world.cameraInNearbyFrame() * Point!float.origin();
    DistanceShell[SHELL_COUNT + 1] shells;
    foreach (ref node; nearby.nodes.slice()) {
        DistanceShell* shell = &shells[shellAt(eye, node.transform * Point!float.origin())];
        shell.nodes += 1;
        shell.contents[graph.nodeAt(node.slot).content] += 1;
        if (graph.chunks.has(node.slot)) {
            shell.holding += 1;
            if (isSingleFill(*graph, node.slot)) {
                shell.singleFill += 1;
            }
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (!graph.chunks.at(ChunkSlot(node.slot, corner)).voxels.isUniform()) {
                    shell.dense += 1;
                    if (!isBesideFaces(renderer, *graph, ChunkSlot(node.slot, corner), around)) {
                        shell.undrawn += 1;
                    }
                }
                shell.faces += renderer.meshes.faceCountOf(graph.chunks.blockOf(node.slot), corner);
            }
        }
        const(Building)* building = graph.structures.buildingAt(node.slot);
        if (building !is null) {
            shell.buildings += 1;
            shell.buildingBytes += building.paintBytes();
        }
    }
    around.release();
    shells[OUTSIDE_SHELLS].nodes = graph.liveCount - nearby.nodes.length;
    uint cameraSlot = graph.slotOf(world.cameraPosition.node).value;
    Point!float cameraEye = world.cameraPosition.local * Point!float.origin();
    foreach (ref tile; graph.structures.blueprint.tiles) {
        if (!tile.isDropped) {
            MaybeIndex!uint slot = graph.slotOf(tile.face);
            uint shell = OUTSIDE_SHELLS;
            if (slot.exists) {
                shell = shellAt(cameraEye, graph.ownView.nodeToNode(slot.value, cameraSlot) * Point!float.origin());
                if (!nearby.indexOf(slot.value).exists) {
                    shells[shell].unlistedTiles += 1;
                }
            }
            shells[shell].tiles += 1;
            shells[shell].brushes += tile.painted.brushes.length;
            if (isEdgeTile(tile)) {
                shells[shell].edgeTiles += 1;
            }
            if (isBlank(tile)) {
                shells[shell].blankTiles += 1;
                if (isEdgeTile(tile)) {
                    shells[shell].blankEdgeTiles += 1;
                }
            }
        }
    }
    size_t nodeBytes = SLOT_RECORD_BYTES + 2 * (NearbyNode.sizeof + Collected.sizeof);
    float pixelAngle = 2 * tanf(HALF_VERTICAL_FOV.value) / renderer.swapchain.extent.height;
    fprintf(report, "world by distance from the camera (node bytes count slot records and both nearby sets; tiles by their face node, outside the set or gone at the end):\n");
    foreach (index, ref shell; shells) {
        size_t bytes = shell.nodes * nodeBytes + shell.holding * CORNER_COUNT * Chunk.sizeof + shell.dense * cellCount(graph.layout.dimension) + shell.buildingBytes + shell.brushes * Brush.sizeof;
        if (index == OUTSIDE_SHELLS) {
            fprintf(report, "  outside the nearby set, or no longer a node:");
        } else {
            float inner = cast(float) index;
            float chunkPixels = 2 * asinf(lowerOf(1.0f, sinhf(CUBE_RADIUS) / sinhf(higherOf(inner, CUBE_RADIUS)))) / pixelAngle;
            fprintf(report, "  %u-%u: chunk %.1fpx:", cast(uint) index, cast(uint) index + 1, cast(double) chunkPixels);
        }
        fprintf(report, " nodes %zu holding chunks %zu (one uniform fill %zu), dense chunks %zu (%zu neither drawn nor beside a drawn one), faces %zu, buildings %zu (%zuMB), tiles %zu (%zu outside the set), brushes %zu, about %zuMB\n", shell.nodes, shell.holding, shell.singleFill, shell.dense, shell.undrawn, shell.faces, shell.buildings, megabytes(shell.buildingBytes), shell.tiles, shell.unlistedTiles, shell.brushes, megabytes(bytes));
        fprintf(report, "    tiles that painted nothing %zu, edge tiles %zu of which %zu painted nothing; nodes by content:", shell.blankTiles, shell.edgeTiles, shell.blankEdgeTiles);
        foreach (kind, name; ENUM_NAMES!NodeContent) {
            fprintf(report, " %.*s %zu", cast(int) name.length, name.ptr, shell.contents[kind]);
        }
        fprintf(report, "\n");
    }
    printGrounds(report, world, renderer);
}

struct GroundShare {
    size_t nodes;
    size_t dense;
    size_t faces;
    size_t buildings;
}

void printGrounds(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    const(Graph)* graph = &world.graph;
    const(Horospheres)* horospheres = &graph.horospheres;
    Array!GroundShare shares;
    shares.resize((horospheres.kinds.length + 1) * 2);
    GroundShare unknown;
    foreach (ref node; world.nearby[world.published].nodes.slice()) {
        if (graph.chunks.has(node.slot)) {
            GroundShare* share = &unknown;
            if (world.graph.isGravityKnown(node.slot)) {
                NearGround nearest = world.graph.nearestGround(node.slot, Point!float.origin());
                size_t row = 0;
                if (nearest.horosphere != ROOT) {
                    row = horospheres.horosphere(nearest.horosphere).kind + 1;
                }
                size_t side = 0;
                if (nearest.altitude < 0) {
                    side = 1;
                }
                share = &shares.ptr[row * 2 + side];
            }
            share.nodes += 1;
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (!graph.chunks.at(ChunkSlot(node.slot, corner)).voxels.isUniform()) {
                    share.dense += 1;
                }
                share.faces += renderer.meshes.faceCountOf(graph.chunks.blockOf(node.slot), corner);
            }
            if (graph.structures.buildingAt(node.slot) !is null) {
                share.buildings += 1;
            }
        }
    }
    fprintf(report, "nodes holding chunks by the ground nearest their center (above it, then below it):\n");
    foreach (row; 0 .. horospheres.kinds.length + 1) {
        const(GroundShare)* above = &shares.ptr[row * 2];
        const(GroundShare)* below = &shares.ptr[row * 2 + 1];
        if (above.nodes + below.nodes > 0) {
            if (row == 0) {
                fprintf(report, "  the root:");
            } else {
                const(HorosphereKind)* kind = &horospheres.kinds.ptr[row - 1];
                const(char)[] form = ENUM_NAMES!HorosphereForm[kind.form];
                fprintf(report, "  kind %zu (%.*s, tag %x, crust %.1f):", row - 1, cast(int) form.length, form.ptr, kind.tag.bits, cast(double) kind.crust.thick);
            }
            fprintf(report, " nodes %zu and %zu, dense chunks %zu and %zu, faces %zu and %zu, buildings %zu and %zu\n", above.nodes, below.nodes, above.dense, below.dense, above.faces, below.faces, above.buildings, below.buildings);
        }
    }
    fprintf(report, "  grounds not known: nodes %zu, dense chunks %zu, faces %zu, buildings %zu\n", unknown.nodes, unknown.dense, unknown.faces, unknown.buildings);
    shares.release();
    printGroundTiles(report, world);
}

struct GroundTiles {
    size_t inside;
    size_t outside;
    size_t insideBrushes;
    size_t outsideBrushes;
}

void printGroundTiles(FILE* report, ref const LocalWorld world) {
    const(Graph)* graph = &world.graph;
    const(Horospheres)* horospheres = &graph.horospheres;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    Array!GroundTiles tallies;
    tallies.resize(horospheres.kinds.length + 1);
    foreach (ref tile; graph.structures.blueprint.tiles) {
        if (tile.state == TileState.live && !isEdgeTile(tile)) {
            size_t row = 0;
            if (tile.horosphere != ROOT) {
                row = horospheres.horosphere(tile.horosphere).kind + 1;
            }
            GroundTiles* tally = &tallies.ptr[row];
            MaybeIndex!uint slot = graph.slotOf(tile.face);
            if (slot.exists && nearby.indexOf(slot.value).exists) {
                tally.inside += 1;
                tally.insideBrushes += tile.painted.brushes.length;
            } else {
                tally.outside += 1;
                tally.outsideBrushes += tile.painted.brushes.length;
            }
        }
    }
    fprintf(report, "tiles laid over each ground, by whether their face's node is in the nearby set:\n");
    foreach (row, ref tally; tallies.slice()) {
        if (tally.inside + tally.outside > 0) {
            if (row == 0) {
                fprintf(report, "  the root:");
            } else {
                fprintf(report, "  kind %zu (tag %x):", row - 1, horospheres.kinds.ptr[row - 1].tag.bits);
            }
            fprintf(report, " inside %zu with %zu brushes, outside %zu with %zu brushes\n", tally.inside, tally.insideBrushes, tally.outside, tally.outsideBrushes);
        }
    }
    tallies.release();
}
