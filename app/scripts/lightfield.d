module app.scripts.lightfield;

import app.script : Script, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.grounds : BENEATH_EDGES, Beneath, ensureUnderGround;
import app.scripts.mesh : emptyBesideSolid;
import walk = app.scripts.walk;
import app.voidsites : BoulderMaterials;
import base.array : Array;
import base.clock : Deadline;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.parallel : Executor;
import base.units : Length;
import base.vector3 : Vec3;
import client.lightpass : beginLight, isInOpenAir, measureFresh, takeRinged;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.lightfield : ChunkLight, GLOW_CHANNELS, LightMark, MOST_LEVEL, OPEN_LEVEL, glowIn, skyIn;
import common.neighbors : DeepCell, Lacking, deepCell, indexIn, isInside;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellCount;
import common.position : Position;
import common.worldgen.gravity : stepUpIn;
import contract.material : Material;
import geometry.cube : CELL_STEPS, Cell;
import geometry.honeycomb : CORNER_COUNT, Corner;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;

enum float LIT_REACH = 1.5f;
enum float STREAMED_RADIUS = 4.5f;
enum double MOST_STREAMING_SECONDS = 60;
enum string LAMP = "base:light-panel";
enum string WALL = "base:fired-brick";
enum uint MOST_DARK_SHARE = 20;
enum uint SHAFT_DEPTH = 12;

void settleLight(ref Script world) {
    world.game.world.light.settle(world.game.world.graph, Executor(null), Deadline.init, world.game.world.vantage());
}

void litChunks(ref const Graph graph, ref Array!ChunkSlot found) {
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.chunks.has(slot)) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
                if (graph.chunks.at(chunk).state == ChunkState.populated) {
                    found.append(chunk);
                }
            }
        }
    }
}

uint mostGlow(ushort glow) {
    uint most = 0;
    foreach (channel; 0 .. GLOW_CHANNELS) {
        most = higherOf(most, glowIn(glow, channel));
    }
    return most;
}

struct LightCopy {
    Array!ushort air;
    Array!ushort glow;

    void take(ref const Graph graph, const(ChunkSlot)[] chunks) {
        foreach (chunk; chunks) {
            const(ChunkLight)* light = graph.chunks.lightAt(chunk);
            foreach (index; 0 .. cellCount(graph.layout.dimension)) {
                air.append(light.airAt(index));
                glow.append(light.glowAt(index));
            }
        }
    }

    uint differing(ref const LightCopy other) const {
        uint count = 0;
        foreach (index; 0 .. air.length) {
            if (air.ptr[index] != other.air.ptr[index] || glow.ptr[index] != other.glow.ptr[index]) {
                count += 1;
            }
        }
        return count;
    }

    void release() {
        air.release();
        glow.release();
    }
}

struct LitCounts {
    uint open;
    uint shaded;
    uint dark;
    uint glowing;

    static LitCounts of(ref const LightCopy copy) {
        LitCounts made;
        foreach (index; 0 .. copy.air.length) {
            uint sky = skyIn(copy.air.ptr[index]);
            if (sky >= OPEN_LEVEL) {
                made.open += 1;
            } else if (sky > 0) {
                made.shaded += 1;
            } else {
                made.dark += 1;
            }
            if (copy.glow.ptr[index] != 0) {
                made.glowing += 1;
            }
        }
        return made;
    }
}

void lightOrder(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.generateWithin(world.game.characterState.position, Length(LIT_REACH));
    settleLight(world);
    Graph* graph = &world.game.world.graph;
    Array!ChunkSlot chunks;
    litChunks(*graph, chunks);
    LightCopy arrived;
    arrived.take(*graph, chunks.slice());
    foreach_reverse (chunk; chunks.slice()) {
        beginLight(*graph, chunk);
    }
    foreach_reverse (chunk; chunks.slice()) {
        if (takeRinged(*graph, chunk)) {
            graph.chunks.queueRing(chunk);
        }
        if (!isInOpenAir(*graph, chunk)) {
            measureFresh(*graph, chunk);
        }
    }
    settleLight(world);
    LightCopy remade;
    remade.take(*graph, chunks.slice());
    uint differing = arrived.differing(remade);
    LitCounts counts = LitCounts.of(arrived);
    world.claim(Topic.world, "How a cell is lit follows from the blocks around it alone: light worked out as chunks arrived is cell for cell the light worked out again from nothing over the same chunks taken in the other order.", differing == 0 && counts.open > 0 && counts.shaded > 0 && counts.dark > 0, Measure.of("chunks", cast(uint) chunks.length), Measure.of("cells in open light", counts.open), Measure.of("in shade", counts.shaded), Measure.of("with no daylight", counts.dark), Measure.of("lit by glowing blocks", counts.glowing), Measure.of("cells lit otherwise", differing));
    arrived.release();
    remade.release();
    chunks.release();
}

void knownChunks(ref const Graph graph, ref Array!ChunkSlot found) {
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.chunks.has(slot)) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
                if (graph.chunks.lightAt(chunk).marks.has(LightMark.known)) {
                    found.append(chunk);
                }
            }
        }
    }
}

uint surroundedAmong(ref const Graph graph, const(ChunkSlot)[] chunks) {
    uint count = 0;
    foreach (chunk; chunks) {
        if (graph.chunks.lightAt(chunk).marks.has(LightMark.surrounded)) {
            count += 1;
        }
    }
    return count;
}

void lightStreamed(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.world.renderRadius = STREAMED_RADIUS;
    world.live();
    double waited = 0;
    world.step();
    while (!world.isFailed && !world.game.world.isWorldgenSettled() && waited < MOST_STREAMING_SECONDS) {
        world.step();
        waited += world.timestep.value;
    }
    world.check(world.game.world.isWorldgenSettled(), "the world around the start did not finish loading in %.0f s of play", MOST_STREAMING_SECONDS);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        Array!ChunkSlot chunks;
        knownChunks(*graph, chunks);
        LightCopy streamed;
        streamed.take(*graph, chunks.slice());
        uint before = surroundedAmong(*graph, chunks.slice());
        foreach_reverse (chunk; chunks.slice()) {
            graph.chunks.existingLight(chunk).marks.clear(LightMark.surrounded);
            graph.chunks.remeasureRoom(chunk);
            graph.chunks.queueRing(chunk);
        }
        settleLight(world);
        LightCopy remade;
        remade.take(*graph, chunks.slice());
        uint differing = streamed.differing(remade);
        LitCounts counts = LitCounts.of(streamed);
        uint after = surroundedAmong(*graph, chunks.slice());
        world.claim(Topic.world, "Light spread while the world streams in is the light the same chunks get when all of it is worked out again at once.", differing == 0 && counts.open > 0 && counts.dark > 0, Measure.of("chunks", cast(uint) chunks.length), Measure.of("cells in open light", counts.open), Measure.of("in shade", counts.shaded), Measure.of("with no daylight", counts.dark), Measure.of("lit by glowing blocks", counts.glowing), Measure.of("chunks with all around them known", before), Measure.of("found again", after), Measure.of("cells lit otherwise", differing));
        streamed.release();
        remade.release();
        chunks.release();
    }
}

struct RockLight {
    uint faces;
    uint dark;
    uint unlightable;
    ulong levels;

    void addChunk(ref const Graph graph, ChunkSlot chunk, ref const BoulderMaterials rocks) {
        ubyte dimension = graph.layout.dimension;
        const(Chunk)* held = graph.chunks.at(chunk);
        const(ChunkLight)* light = graph.chunks.lightAt(chunk);
        foreach (z; 0 .. dimension) {
            foreach (y; 0 .. dimension) {
                foreach (x; 0 .. dimension) {
                    Vec3!int at = Vec3!int(x, y, z);
                    if (rocks.isBoulder(held.voxels.at(indexIn(dimension, at)))) {
                        foreach (step; CELL_STEPS) {
                            Vec3!int beside = Vec3!int(x + step.x, y + step.y, z + step.z);
                            if (isInside(dimension, beside) && held.voxels.at(indexIn(dimension, beside)) == Material.none) {
                                addFace(*light, indexIn(dimension, beside));
                            }
                        }
                    }
                }
            }
        }
    }

    void addFace(ref const ChunkLight light, size_t cell) {
        if (light.isLightable()) {
            faces += 1;
            levels += skyIn(light.airAt(cell));
            if (skyIn(light.airAt(cell)) < OPEN_LEVEL / 2) {
                dark += 1;
            }
        } else {
            unlightable += 1;
        }
    }
}

void lightRocks(ref Script world) {
    world.defaultWorld();
    Maybe!Position window = ensureUnderGround(world, Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", BENEATH_EDGES);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
        world.game.world.renderRadius = STREAMED_RADIUS;
        world.live();
        double waited = 0;
        world.step();
        while (!world.isFailed && !world.game.world.isWorldgenSettled() && waited < MOST_STREAMING_SECONDS) {
            world.step();
            waited += world.timestep.value;
        }
        settleLight(world);
        Graph* graph = &world.game.world.graph;
        BoulderMaterials rocks = BoulderMaterials.read(world.game.loaded);
        Array!ChunkSlot chunks;
        litChunks(*graph, chunks);
        RockLight lit;
        foreach (chunk; chunks.slice()) {
            if (!graph.chunks.at(chunk).voxels.isUniform()) {
                lit.addChunk(*graph, chunk, rocks);
            }
        }
        float mean = 0;
        if (lit.faces > 0) {
            mean = cast(float) lit.levels / lit.faces;
        }
        world.claim(Topic.world, "A rock afloat in the open void is lit on every side: few of its faces have less than half the daylight level of open air beside them.", lit.faces > 0 && lit.dark * MOST_DARK_SHARE < lit.faces, Measure.of("faces of rock beside open air", lit.faces), Measure.of("daylight level in open air", cast(uint) OPEN_LEVEL), Measure.of("mean level beside a face", mean), Measure.of("faces under half of open", lit.dark), Measure.of("faces whose surroundings are not loaded", lit.unlightable));
        chunks.release();
    }
}

Maybe!DeepCell cellUnder(ref const Graph graph, DeepCell at) {
    Vec3!int up = graph.stepUpIn(at.chunk);
    Lacking unrecorded;
    return graph.deepCell(at.chunk, Vec3!int(at.cell.x - up.x, at.cell.y - up.y, at.cell.z - up.z), 0, unrecorded);
}

uint daylightIn(ref const Graph graph, DeepCell at) {
    return skyIn(graph.chunks.lightAt(at.chunk).airAt(indexIn(graph.layout.dimension, at.cell)));
}

void setCell(ref Script world, DeepCell at, Material material) {
    ChunkId chunk = ChunkId(world.game.world.graph.idAt(at.chunk.slot), at.chunk.corner);
    world.game.world.setVoxel(chunk, Cell(cast(ubyte) at.cell.x, cast(ubyte) at.cell.y, cast(ubyte) at.cell.z), material);
}

void lightShaft(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.generateWithin(world.game.characterState.position, Length(LIT_REACH));
    settleLight(world);
    Graph* graph = &world.game.world.graph;
    Maybe!BlockSpot spot = spotAt(world.game, world.game.characterState.position);
    world.check(spot.exists, "the body stands in no loaded chunk");
    if (!world.isFailed) {
        Cell stood = coordsOfBlock(world.game, spot.value);
        Maybe!DeepCell at = Maybe!DeepCell.of(DeepCell(ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner), Vec3!int(stood.x, stood.y, stood.z)));
        Array!DeepCell shaft;
        while (at.exists && shaft.length < SHAFT_DEPTH) {
            if (graph.chunks.at(at.value.chunk).voxels.at(indexIn(graph.layout.dimension, at.value.cell)) != Material.none) {
                shaft.append(at.value);
            }
            at = (*graph).cellUnder(at.value);
        }
        world.check(shaft.length == SHAFT_DEPTH, "only %zu of the %u blocks under the body are loaded", shaft.length, SHAFT_DEPTH);
        if (!world.isFailed) {
            DeepCell bottom = shaft.ptr[SHAFT_DEPTH - 1];
            uint buried = daylightIn(*graph, bottom);
            foreach (cell; shaft.slice()) {
                setCell(world, cell, Material.none);
            }
            settleLight(world);
            uint open = daylightIn(*graph, bottom);
            setCell(world, shaft.ptr[0], world.game.materialNamed(WALL));
            settleLight(world);
            uint lidded = daylightIn(*graph, bottom);
            world.claim(Topic.world, "Daylight falls straight down: the floor of a shaft one block wide has the daylight of open ground, and a block laid over its mouth shuts the light out.", open == OPEN_LEVEL && buried < OPEN_LEVEL && lidded < OPEN_LEVEL / 2, Measure.of("blocks deep", cast(uint) shaft.length), Measure.of("daylight on open ground", cast(uint) OPEN_LEVEL), Measure.of("at the bottom before the shaft is dug", buried), Measure.of("at the bottom of the open shaft", open), Measure.of("with its mouth shut", lidded));
        }
        shaft.release();
    }
}

Maybe!DeepCell sunlitRoom(ref const Graph graph) {
    Array!ChunkSlot chunks;
    litChunks(graph, chunks);
    Maybe!DeepCell found;
    size_t index = 0;
    while (index < chunks.length && !found.exists) {
        ChunkSlot chunk = chunks.ptr[index];
        Maybe!Cell empty = emptyBesideSolid(graph, chunk);
        if (empty.exists && graph.chunks.lightAt(chunk).isLightable()) {
            DeepCell at = DeepCell(chunk, Vec3!int(empty.value.x, empty.value.y, empty.value.z));
            if (daylightIn(graph, at) > 0 && mostGlow(graph.chunks.lightAt(chunk).glowAt(indexIn(graph.layout.dimension, at.cell))) == 0) {
                found = Maybe!DeepCell.of(at);
            }
        }
        index += 1;
    }
    chunks.release();
    return found;
}

void lightEdits(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.generateWithin(world.game.characterState.position, Length(LIT_REACH));
    settleLight(world);
    Graph* graph = &world.game.world.graph;
    Maybe!DeepCell room = sunlitRoom(*graph);
    world.check(room.exists, "no chunk around the start has an empty cell beside a solid one with daylight and no glow");
    if (!world.isFailed) {
        ChunkSlot home = room.value.chunk;
        Vec3!int middle = room.value.cell;
        ubyte dimension = graph.layout.dimension;
        Array!ChunkSlot chunks;
        litChunks(*graph, chunks);
        LightCopy before;
        before.take(*graph, chunks.slice());
        size_t index = indexIn(dimension, middle);
        uint daylight = daylightIn(*graph, room.value);
        uint glowBefore = mostGlow(graph.chunks.lightAt(home).glowAt(index));
        setCell(world, room.value, world.game.materialNamed(LAMP));
        settleLight(world);
        uint atLamp = mostGlow(graph.chunks.lightAt(home).glowAt(index));
        uint besideLamp = 0;
        foreach (step; CELL_STEPS) {
            Vec3!int beside = Vec3!int(middle.x + step.x, middle.y + step.y, middle.z + step.z);
            besideLamp = higherOf(besideLamp, mostGlow(graph.chunks.lightAt(home).glowAt(indexIn(dimension, beside))));
        }
        setCell(world, room.value, Material.none);
        settleLight(world);
        LightCopy unlit;
        unlit.take(*graph, chunks.slice());
        uint afterLamp = before.differing(unlit);
        Material[CELL_STEPS.length] held;
        foreach (side, step; CELL_STEPS) {
            DeepCell beside = DeepCell(home, Vec3!int(middle.x + step.x, middle.y + step.y, middle.z + step.z));
            held[side] = graph.chunks.at(home).voxels.at(indexIn(dimension, beside.cell));
            setCell(world, beside, world.game.materialNamed(WALL));
        }
        settleLight(world);
        uint shutIn = daylightIn(*graph, room.value);
        foreach (side, step; CELL_STEPS) {
            setCell(world, DeepCell(home, Vec3!int(middle.x + step.x, middle.y + step.y, middle.z + step.z)), held[side]);
        }
        settleLight(world);
        LightCopy opened;
        opened.take(*graph, chunks.slice());
        uint afterWalls = before.differing(opened);
        world.claim(Topic.world, "A glowing block lights the air around it, a step less a block away, and breaking it takes the light away again; an empty cell walled in on every side has no daylight, and opening it lets the same daylight back.", atLamp > glowBefore && besideLamp + 1 == atLamp && afterLamp == 0 && daylight > 0 && shutIn == 0 && afterWalls == 0, Measure.of("brightest light level", cast(uint) MOST_LEVEL), Measure.of("glow in the cell before", glowBefore), Measure.of("with a lamp there", atLamp), Measure.of("beside it", besideLamp), Measure.of("cells lit otherwise once it is broken", afterLamp), Measure.of("daylight in the open", daylight), Measure.of("walled in", shutIn), Measure.of("cells lit otherwise once opened", afterWalls));
        before.release();
        unlit.release();
        opened.release();
        chunks.release();
    }
}
