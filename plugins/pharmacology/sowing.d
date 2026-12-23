module plugins.pharmacology.sowing;

import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix, unitOf;
import base.units : Length, Ratio, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.edits : BlockRecord, ChunkEdits;
import common.graph : Graph;
import common.material : has;
import common.node : ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.lineage : Heft, Lineage;
import contract.material : Material;
import geometry.cube : DIRECTIONS, Direction;
import geometry.honeycomb : Face;
import plugins.game.air : airAt;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game, Held;
import plugins.game.records : PLANTED_RECORD;
import plugins.pharmacology.air : ASH_GAS, airOf;
import plugins.pharmacology.breeding : crossed, expressionIn, isHanging, isPlant;
import plugins.pharmacology.cycles : lifeTimeOf;
import plugins.pharmacology.drives : exhaledReach;
import plugins.pharmacology.lifecells : NodeGrounds, risingAt, upOfRising;
import plugins.pharmacology.living : SPREAD_EVERY, blockPosition, gatherSeedbeds, growthPaceAt, isGroundAt, isGrowthRecord;
import plugins.pharmacology.state : Pharma, exhaledFrom, pharma, pharmacy;
import plugins.pharmacology.strands : Hung, hungAt, layStrand;

enum ulong SOWING_SALT = 0x534F_5749_4E47;
enum float BASE_BREEDING_MUTATION = 0.05f;
enum float ASH_BREEDING_MUTATION = 0.3f;
enum float RADIATION_BREEDING_MUTATION = 0.4f;

struct Planted {
    ChunkId chunk;
    uint cell;
    float blocksAway = 0;
}

struct PlantedGatherer {
    Array!Planted* found;
    float block = 0;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ChunkId chunk = ChunkId(graph.idAt(slot.slot), slot.corner);
        const(ChunkEdits)* edits = graph.edits.editsOf(chunk);
        if (edits !is null) {
            ubyte dimension = graph.layout.dimension;
            foreach (ref record; edits.records.slice()) {
                Vec3!int at = Vec3!int(cast(int)(record.cell % dimension), cast(int)(record.cell / dimension % dimension), cast(int)(record.cell / (dimension * dimension)));
                if (isGrowthRecord(record.tag) && isWithin(range, at)) {
                    found.append(Planted(chunk, record.cell, frame.cell(graph.layout, slot.corner, at).distanceTo(ZERO_VECTOR) / block));
                }
            }
        }
    }
}

bool isWithin(CellRange range, Vec3!int at) {
    return at.x >= range.low.x && at.x <= range.high.x && at.y >= range.low.y && at.y <= range.high.y && at.z >= range.low.z && at.z <= range.high.z;
}

void quicken(ref Game game, Time dt) {
    if (exhaledFrom(game, 0) > 0) {
        Array!Planted found;
        PlantedGatherer gatherer = PlantedGatherer(&found, game.blockLength().value);
        visitCells(game.world.graph, game.characterState.position, Length(game.pharmacy.drives.exhaledReach() * gatherer.block), gatherer);
        foreach (planted; found.slice()) {
            BlockRecord* record = game.world.graph.edits.recordAt(planted.chunk, planted.cell);
            float pressure = airAt(game, blockPosition(game, planted.chunk, planted.cell)).pressure;
            float pace = growthPaceAt(game, planted.chunk, planted.cell);
            record.placed = record.placed - Time(pressure * exhaledFrom(game, planted.blocksAway) * dt.value / pace);
        }
        found.release();
    }
}

Ratio placeMutationAt(ref const Game game, Position at) {
    uint slot = game.world.graph.slotOf(at.node).value;
    float odds = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * airAt(game, at).radiation;
    if (game.world.graph.nodeAt(slot).hasState) {
        odds += ASH_BREEDING_MUTATION * airOf(game.world.graph.palette, game.world.graph.stateAt(slot).climate.climate(game.world.graph.palette)).fractions[ASH_GAS].value;
    }
    return Ratio(odds);
}

struct Dying {
    ChunkId chunk;
    uint cell;
    Lineage genes;
    Heft bred;
    Time died;
    Material species;
}

bool isLoadedChunk(ref const Game game, ChunkId chunk) {
    MaybeIndex!uint slot = game.world.graph.slotOf(chunk.node);
    return slot.exists && game.world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).state == ChunkState.populated;
}

void spreadLife(ref Game game, Time dt) {
    Pharma* own = &pharma(game);
    own.spreadOwed = own.spreadOwed + dt;
    if (own.spreadOwed >= SPREAD_EVERY) {
        own.spreadOwed = Time(0);
        Array!Dying dying;
        foreach (ref const chunk, ref edits; game.world.graph.edits.chunks) {
            if (isLoadedChunk(game, chunk)) {
                foreach (ref record; edits.records.slice()) {
                    Maybe!Material species = game.materialAt(chunk, record.cell);
                    if (record.tag == PLANTED_RECORD && species.exists && game.pharmacy.habits.isPlant(species.value)) {
                        float pace = growthPaceAt(game, chunk, record.cell);
                        Time life = game.pharmacy.habits.lifeTimeOf(species.value);
                        if ((game.time - record.placed) * pace >= life) {
                            dying.append(Dying(chunk, record.cell, record.lineage, record.bred, record.placed + life / pace, species.value));
                        }
                    }
                }
            }
        }
        foreach (ref ended; dying.slice()) {
            Maybe!Hung hung = hungAt(game, ended.chunk, ended.cell, ended.species);
            if (hung.exists) {
                layStrand(game, hung.value.root);
            }
            game.world.graph.edits.dropRecord(ended.chunk, ended.cell);
            game.world.setVoxel(ended.chunk, coordsOfBlock(game, BlockSpot(ended.chunk, ended.cell)), Material.none);
            sow(game, ended);
        }
        dying.release();
    }
}

bool isSupport(ref const Game game, Maybe!Held beside) {
    return beside.exists && game.loaded.materials.plainSolid.has(beside.value.material);
}

Maybe!Direction supportOf(ref const Game game, Placement at) {
    size_t index = 0;
    while (index < DIRECTIONS.length && !isSupport(game, game.heldBeside(at, DIRECTIONS[index]))) {
        index += 1;
    }
    if (index < DIRECTIONS.length) {
        return Maybe!Direction.of(DIRECTIONS[index]);
    } else {
        return Maybe!Direction.init;
    }
}

void seedbedsAround(ref const Game game, Placement from, Direction down, Material species, ref Array!Placement beds) {
    Maybe!Held beside(Placement at, Direction way) {
        return game.heldBeside(at, way);
    }
    void keep(Placement at) {
        beds.append(at);
    }
    gatherSeedbeds!(Held, beside, keep)(game.world.graph.palette, from, down, species);
}

Maybe!Direction supportFor(ref Game game, Placement at, Material species) {
    if (!game.pharmacy.habits.isHanging(species)) {
        return supportOf(game, at);
    } else {
        NodeGrounds known;
        Maybe!int rising = risingAt(game, known, at);
        if (rising.exists && game.world.graph.palette.isGroundAt(game.heldBeside(at, upOfRising(rising.value)), species)) {
            return Maybe!Direction.of(upOfRising(rising.value));
        } else {
            return Maybe!Direction.init;
        }
    }
}

void sow(ref Game game, ref const Dying ended) {
    Placement from = Placement(ended.chunk, coordsOfBlock(game, BlockSpot(ended.chunk, ended.cell)));
    Maybe!Direction down = supportFor(game, from, ended.species);
    if (down.exists) {
        Array!Placement beds;
        seedbedsAround(game, from, down.value, ended.species, beds);
        SplitMix draws = SplitMix(ended.genes.seeds[0] ^ cast(ulong)(ended.died.value * MILLISECONDS_PER_SECOND) ^ SOWING_SALT);
        uint slot = game.world.graph.slotOf(ended.chunk.node).value;
        float fit = game.pharmacy.habits.expressionIn(game.world.graph.palette, ended.species, game.world.graph.stateAt(slot).climate.climate(game.world.graph.palette));
        uint seeds = 1;
        if (unitOf(draws.next()) < fit) {
            seeds += 1;
        }
        Position at = blockPosition(game, ended.chunk, ended.cell);
        float odds = placeMutationAt(game, at).value;
        ubyte dimension = game.world.graph.layout.dimension;
        while (seeds > 0 && beds.length > 0) {
            size_t pick = cast(size_t)(draws.next() % beds.length);
            Placement bed = beds.ptr[pick];
            beds.ptr[pick] = beds.ptr[beds.length - 1];
            beds.length -= 1;
            Lineage child = crossed(ended.genes, ended.genes, draws.next(), odds);
            uint cell = cast(uint) cellIndex(dimension, bed.coords.x, bed.coords.y, bed.coords.z);
            if (game.world.setVoxel(bed.chunk, bed.coords, ended.species)) {
                game.world.graph.edits.keepRecord(bed.chunk, BlockRecord(child, ended.died, cell, PLANTED_RECORD, ended.bred));
            }
            seeds -= 1;
        }
        beds.release();
    }
}
