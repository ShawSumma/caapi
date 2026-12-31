module plugins.pharmacology.bodies;

import base.array : Array;
import base.maybe : Maybe;
import base.units : Time;
import base.vector3 : Vec3;
import client.world : Placement;
import common.edits : BlockRecord, ChunkEdits;
import common.material : Material;
import common.neighbors : chunkNeighborId, isInside;
import common.node : ChunkId, ChunkSlot;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.horospheres : Grounds;
import geometry.cube : AXIS_COUNT, Axis, CELL_STEPS, Cell, Direction, Sign;
import plugins.branching.branching : Body, BodyCell, Flesh, Frame, MOST_LIMBS, Tissue, bodyOf, eachCell, frameOf, generatedOf, hasChildren, hasLimb, isGenerated, placeSeedOf, placedOf, planOf;
import plugins.pharmacology.breeding : Habits, branchingPlantOf, budOf, isBodyOf;
import plugins.pharmacology.cycles : Rooted, WildBranched, WildChunk;
import plugins.pharmacology.lifecells : NodeGrounds, cellAt, coordsOf, isEditedCell, isGroundIn, isLayeredChunk, placementOf, recordAgeOf, risingAt, risingOf, upOfRising;
import plugins.pharmacology.living : GROWN_SECONDS, growthPaceAt;
import plugins.pharmacology.state : pharma, pharmacy;
import plugins.pharmacology.wild : FORM_GENE;
import plugins.session.game : Game;
import plugins.session.records : CUT_RECORD, PLANTED_RECORD;

enum uint CLAIM_BITS = 64;
enum uint OCTANTS = 8;
enum size_t CLAIM_WORDS = (OCTANTS * cast(size_t) CHUNK_DIMENSION * CHUNK_DIMENSION * CHUNK_DIMENSION + CLAIM_BITS - 1) / CLAIM_BITS;

enum Grown : ubyte {
    absent,
    standing,
    regrowing,
    sprouting,
}

struct LimbGrowth {
    Grown grown;
    Time since;
    int from;
    int span;
}

struct Octants {
    Maybe!ChunkId[OCTANTS] chunks;
}

struct BodyAt {
    ChunkId chunk;
    uint cell;
}

struct Branched {
    ChunkId chunk;
    uint cell;
    Material species;
    Frame frame;
    Body body;
    Octants octants;
    Rooted rooted;
    Time planted;
    float pace = 1;
}

struct Growths {
    LimbGrowth[MOST_LIMBS] limbs;
    Maybe!Time died;
}

struct BranchedCell {
    Branched organism;
    BodyCell cell;
}

struct Cut {
    ChunkId chunk;
    uint cell;
    Time at;
}

Frame frameAt(Vec3!int at, int rising) {
    Direction up = upOfRising(rising);
    return frameOf([at.x, at.y, at.z], cast(uint) up.axis, cast(int) up.sign);
}

Material fleshMaterialOf(ref const Habits habits, Material species, Flesh flesh) {
    final switch (flesh) {
        case Flesh.none:
            return Material.none;
        case Flesh.stalk:
            return species;
        case Flesh.bud:
            return habits.budOf(species);
    }
}

bool isInBlockOf(ubyte dimension, int[3] at) {
    return at[0] >= -cast(int) dimension && at[0] < dimension && at[1] >= -cast(int) dimension && at[1] < dimension && at[2] >= -cast(int) dimension && at[2] < dimension;
}

uint blockIndexOf(ubyte dimension, int[3] at) {
    uint side = 2 * dimension;
    return ((at[2] + dimension) * side + (at[1] + dimension)) * side + (at[0] + dimension);
}

Octants octantsOf(ref const Game game, ChunkId home) {
    Octants made;
    foreach (bits; 0 .. OCTANTS) {
        Maybe!ChunkId at = Maybe!ChunkId.of(home);
        foreach (axis; 0 .. AXIS_COUNT) {
            if (at.exists && ((bits >> axis) & 1) != 0) {
                at = chunkNeighborId(game.world.graph, at.value, Direction(cast(Axis) axis, Sign.minus));
            }
        }
        made.chunks[bits] = at;
    }
    return made;
}

Maybe!BodyAt bodyAtOf(ref const Branched organism, ubyte dimension, int[3] offset) {
    int[3] at = placedOf(organism.frame, offset);
    uint bits = 0;
    Vec3!int cell = Vec3!int(at[0], at[1], at[2]);
    foreach (axis; 0 .. AXIS_COUNT) {
        if (at[axis] < 0) {
            bits |= 1u << axis;
            cell[axis] = -1 - at[axis];
        }
    }
    if (isInside(dimension, cell) && organism.octants.chunks[bits].exists) {
        return Maybe!BodyAt.of(BodyAt(organism.octants.chunks[bits].value, cellAt(dimension, cell)));
    } else {
        return Maybe!BodyAt.init;
    }
}

bool isLaidIn(ref const Habits habits, const(Material)[] cells, uint index, BodyCell cell, Flesh flesh, Material species) {
    return cells[index] == habits.fleshMaterialOf(species, flesh) || (cell.tissue == Tissue.girth && habits.isForeign(null, index, cells[index], species));
}

bool isGeneratedIn(ref const Habits habits, ubyte dimension, const(Material)[] cells, ref const Frame frame, ref const Body body, Material species) {
    uint missing = 0;
    ulong[CLAIM_WORDS] claimed = 0;
    void check(BodyCell cell) {
        int[3] at = placedOf(frame, cell.at);
        Vec3!int spot = Vec3!int(at[0], at[1], at[2]);
        Flesh flesh = generatedOf(body, cell);
        if (!isInBlockOf(dimension, at)) {
            missing += 1;
        } else if (!isClaimed(claimed, blockIndexOf(dimension, at))) {
            claim(claimed, blockIndexOf(dimension, at));
            if (flesh != Flesh.none && isInside(dimension, spot) && !habits.isLaidIn(cells, cellAt(dimension, spot), cell, flesh, species)) {
                missing += 1;
            }
        }
    }
    eachCell!check(body);
    return missing == 0;
}

Maybe!WildBranched branchedRootAt(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, uint cell, Material species) {
    ubyte dimension = game.world.graph.layout.dimension;
    Vec3!int at = coordsOf(dimension, cell);
    Maybe!int rising = risingOf(game, grounds, slot, at);
    if (!rising.exists) {
        return Maybe!WildBranched.init;
    } else {
        Vec3!int up = CELL_STEPS[rising.value];
        Frame frame = frameAt(at, rising.value);
        Body body = bodyOf(planOf(placeSeedOf(frame)));
        if (isGroundIn(game.loaded.palette, dimension, cells, Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z), species) && game.pharmacy.habits.isGeneratedIn(dimension, cells, frame, body, species)) {
            return Maybe!WildBranched.of(WildBranched(cell, species, rising.value));
        } else {
            return Maybe!WildBranched.init;
        }
    }
}

Branched wildBranchedOf(ref const Game game, ChunkId chunk, ref const WildChunk wild, ref const WildBranched entry) {
    Frame frame = frameAt(coordsOf(game.world.graph.layout.dimension, entry.cell), entry.rising);
    return Branched(chunk, entry.cell, entry.species, frame, bodyOf(planOf(placeSeedOf(frame))), octantsOf(game, chunk), Rooted.wild, Time(0), wild.pace);
}

Maybe!Branched plantedBranchedOf(ref Game game, ref NodeGrounds known, ChunkId chunk, ref const BlockRecord record, Material species) {
    Placement at = placementOf(game, chunk, record.cell);
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists) {
        Frame frame = frameAt(Vec3!int(at.coords.x, at.coords.y, at.coords.z), rising.value);
        return Maybe!Branched.of(Branched(chunk, record.cell, species, frame, bodyOf(planOf(record.lineage.seeds[FORM_GENE])), octantsOf(game, chunk), Rooted.planted, record.placed, growthPaceAt(game, chunk, record.cell)));
    } else {
        return Maybe!Branched.init;
    }
}

Time reachedAt(int before, int span) {
    return GROWN_SECONDS * (cast(float)(before + 1) / span);
}

bool isStepGrown(ref const LimbGrowth growth, int step, Time now, float pace) {
    final switch (growth.grown) {
        case Grown.absent:
            return false;
        case Grown.standing:
            return true;
        case Grown.regrowing:
            return step < growth.from || !((now - growth.since) * pace < reachedAt(step - growth.from, growth.span));
        case Grown.sprouting:
            return !((now - growth.since) * pace < reachedAt(growth.from + step, growth.span));
    }
}

bool isBelowLimb(uint index, uint limb) {
    uint at = index;
    while (at > limb) {
        at = (at - 1) / 2;
    }
    return at == limb && index != limb;
}

bool isTerminal(ref const Body body, ref const Growths growths, uint limb) {
    return !hasChildren(body, limb) || (growths.limbs[2 * limb + 1].grown == Grown.absent && growths.limbs[2 * limb + 2].grown == Grown.absent);
}

void regrowFrom(ref const Body body, ref Growths growths, uint limb, int step, Time at) {
    foreach (index; 0 .. MOST_LIMBS) {
        if (isBelowLimb(index, limb)) {
            growths.limbs[index] = LimbGrowth.init;
        }
    }
    int remainder = body.limbs[limb].cells - step;
    int span = remainder;
    if (hasChildren(body, limb)) {
        int longer = body.limbs[2 * limb + 1].cells;
        if (body.limbs[2 * limb + 2].cells > longer) {
            longer = body.limbs[2 * limb + 2].cells;
        }
        span += longer;
        growths.limbs[2 * limb + 1] = LimbGrowth(Grown.sprouting, at, remainder, span);
        growths.limbs[2 * limb + 2] = LimbGrowth(Grown.sprouting, at, remainder, span);
    }
    growths.limbs[limb] = LimbGrowth(Grown.regrowing, at, step, span);
}

Maybe!BodyCell bodyCellAt(ref const Game game, ref const Branched organism, ChunkId chunk, uint wanted) {
    ubyte dimension = game.world.graph.layout.dimension;
    Maybe!BodyCell found;
    void visit(BodyCell cell) {
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        if (!found.exists && at.exists && at.value.chunk == chunk && at.value.cell == wanted) {
            found = Maybe!BodyCell.of(cell);
        }
    }
    eachCell!visit(organism.body);
    return found;
}

void applyCut(ref Game game, ref const Branched organism, ref Growths growths, Cut cut) {
    Maybe!BodyCell found = bodyCellAt(game, organism, cut.chunk, cut.cell);
    if (found.exists && !growths.died.exists) {
        BodyCell cell = found.value;
        final switch (cell.tissue) {
            case Tissue.root:
                growths.died = Maybe!Time.of(cut.at);
                break;
            case Tissue.girth:
                break;
            case Tissue.limb:
                if (isStepGrown(growths.limbs[cell.limb], cell.step, cut.at, organism.pace)) {
                    regrowFrom(organism.body, growths, cell.limb, cell.step, cut.at);
                }
                break;
        }
    }
}

void replayCuts(ref Game game, ref const Branched organism, ref Growths growths) {
    Array!Cut cuts;
    foreach (octant; organism.octants.chunks) {
        const(ChunkEdits)* edits = null;
        if (octant.exists) {
            edits = game.world.graph.edits.editsOf(octant.value);
        }
        if (edits !is null) {
            foreach (ref record; edits.records.slice()) {
                if (record.tag == CUT_RECORD) {
                    size_t index = cuts.length;
                    cuts.append(Cut(octant.value, record.cell, record.placed));
                    while (index > 0 && cuts.ptr[index].at < cuts.ptr[index - 1].at) {
                        Cut kept = cuts.ptr[index];
                        cuts.ptr[index] = cuts.ptr[index - 1];
                        cuts.ptr[index - 1] = kept;
                        index -= 1;
                    }
                }
            }
        }
    }
    foreach (cut; cuts.slice()) {
        applyCut(game, organism, growths, cut);
    }
    cuts.release();
}

Growths growthsOf(ref Game game, ref const Branched organism) {
    Growths growths;
    final switch (organism.rooted) {
        case Rooted.wild:
            foreach (index; 0 .. MOST_LIMBS) {
                if (hasLimb(organism.body, index) && isGenerated(organism.body, index)) {
                    growths.limbs[index] = LimbGrowth(Grown.standing);
                }
            }
            break;
        case Rooted.planted:
            growths.limbs[0] = LimbGrowth(Grown.sprouting, organism.planted, 0, organism.body.limbs[0].cells);
            break;
    }
    replayCuts(game, organism, growths);
    return growths;
}

bool isFleshCut(ref Game game, ref const Branched organism, BodyAt at) {
    Maybe!Time cut = recordAgeOf(game, at.chunk, at.cell, CUT_RECORD, organism.pace);
    return cut.exists && cut.value < GROWN_SECONDS;
}

Flesh fleshNow(ref Game game, ref const Branched organism, ref const Growths growths, BodyCell cell, BodyAt index) {
    if (growths.died.exists) {
        return Flesh.none;
    } else {
        final switch (cell.tissue) {
            case Tissue.root:
                return Flesh.stalk;
            case Tissue.girth:
                if (isFleshCut(game, organism, index) || !(cell.step == 0 || isStepGrown(growths.limbs[0], cell.step - 1, game.time, organism.pace))) {
                    return Flesh.none;
                } else {
                    return Flesh.stalk;
                }
            case Tissue.limb:
                if (!isStepGrown(growths.limbs[cell.limb], cell.step, game.time, organism.pace)) {
                    return Flesh.none;
                } else if (cell.step == organism.body.limbs[cell.limb].cells - 1 && isTerminal(organism.body, growths, cell.limb)) {
                    return Flesh.bud;
                } else {
                    return Flesh.stalk;
                }
        }
    }
}

bool isClaimed(ref const ulong[CLAIM_WORDS] claimed, uint cell) {
    return ((claimed[cell / CLAIM_BITS] >> (cell % CLAIM_BITS)) & 1) != 0;
}

void claim(ref ulong[CLAIM_WORDS] claimed, uint cell) {
    claimed[cell / CLAIM_BITS] |= 1UL << (cell % CLAIM_BITS);
}

bool isBlockedLimb(ulong blocked, uint limb) {
    return ((blocked >> limb) & 1) != 0;
}

bool isForeign(ref const Habits habits, const(ChunkEdits)* edits, uint cell, Material held, Material species) {
    return isEditedCell(edits, cell) || (held != Material.none && !habits.isBodyOf(species, held));
}

Material heldIn(ref const Game game, Maybe!BodyAt at) {
    if (at.exists && isLayeredChunk(game, at.value.chunk)) {
        ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(at.value.chunk.node).value, at.value.chunk.corner);
        return game.world.graph.chunks.at(slot).voxels.at(at.value.cell);
    } else {
        return Material.none;
    }
}

bool isLayable(ref const Game game, Maybe!BodyAt at, Material species) {
    return at.exists && isLayeredChunk(game, at.value.chunk) && !game.pharmacy.habits.isForeign(game.world.graph.edits.editsOf(at.value.chunk), at.value.cell, heldIn(game, at), species);
}

void layGrowths(ref Game game, ref const Branched organism, ref const Growths growths) {
    ubyte dimension = game.world.graph.layout.dimension;
    ulong blocked = 0;
    ulong[CLAIM_WORDS] claimed = 0;
    assert(dimension == CHUNK_DIMENSION);
    void visit(BodyCell cell) {
        if (cell.tissue == Tissue.limb && cell.step == 0 && cell.limb > 0 && isBlockedLimb(blocked, (cell.limb - 1) / 2)) {
            blocked |= 1UL << cell.limb;
        }
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        uint block = blockIndexOf(dimension, placedOf(organism.frame, cell.at));
        if (!isLayable(game, at, organism.species)) {
            if (cell.tissue == Tissue.limb) {
                blocked |= 1UL << cell.limb;
            }
        } else if (!isClaimed(claimed, block)) {
            claim(claimed, block);
            Material held = heldIn(game, at);
            Material wanted = Material.none;
            if (cell.tissue == Tissue.root || !isBlockedLimb(blocked, cell.limb)) {
                wanted = game.pharmacy.habits.fleshMaterialOf(organism.species, fleshNow(game, organism, growths, cell, at.value));
            }
            if (held != wanted) {
                ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(at.value.chunk.node).value, at.value.chunk.corner);
                Vec3!int coords = coordsOf(dimension, at.value.cell);
                game.world.layVoxel(slot, Cell(cast(ubyte) coords.x, cast(ubyte) coords.y, cast(ubyte) coords.z), wanted);
            }
        }
    }
    eachCell!visit(organism.body);
}

void layBranched(ref Game game, ref const Branched organism) {
    if (isLayeredChunk(game, organism.chunk)) {
        Growths growths = growthsOf(game, organism);
        layGrowths(game, organism, growths);
    }
}

void witherBranched(ref Game game, ref const Branched organism) {
    if (isLayeredChunk(game, organism.chunk)) {
        Growths growths;
        growths.died = Maybe!Time.of(game.time);
        layGrowths(game, organism, growths);
    }
}

Maybe!BranchedCell cellOfOrganism(ref Game game, ref const Branched organism, ChunkId chunk, uint cell) {
    Maybe!BodyCell at = bodyCellAt(game, organism, chunk, cell);
    if (at.exists) {
        return Maybe!BranchedCell.of(BranchedCell(organism, at.value));
    } else {
        return Maybe!BranchedCell.init;
    }
}

Maybe!BranchedCell branchedAt(ref Game game, ChunkId chunk, uint cell, Material material) {
    Maybe!Material species = game.pharmacy.habits.branchingPlantOf(material);
    Maybe!BranchedCell found;
    if (species.exists) {
        foreach (home; octantsOf(game, chunk).chunks) {
            if (home.exists && !found.exists) {
                found = rootedHolding(game, home.value, chunk, cell, species.value);
            }
        }
    }
    return found;
}

Maybe!BranchedCell rootedHolding(ref Game game, ChunkId home, ChunkId chunk, uint cell, Material species) {
    Maybe!BranchedCell found;
    const(WildChunk)* wild = pharma(game).wilds.find(home);
    if (wild !is null) {
        foreach (ref entry; wild.branched.slice()) {
            if (!found.exists && entry.species == species) {
                Branched organism = wildBranchedOf(game, home, *wild, entry);
                found = cellOfOrganism(game, organism, chunk, cell);
            }
        }
    }
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(home);
    if (edits !is null) {
        NodeGrounds known;
        foreach (ref record; edits.records.slice()) {
            Maybe!Material planted = game.materialAt(home, record.cell);
            if (!found.exists && record.tag == PLANTED_RECORD && planted.exists && planted.value == species) {
                Maybe!Branched organism = plantedBranchedOf(game, known, home, record, species);
                if (organism.exists) {
                    found = cellOfOrganism(game, organism.value, chunk, cell);
                }
            }
        }
    }
    return found;
}
