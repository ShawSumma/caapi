module plugins.pharmacology.living;

import base.maybe : Maybe;
import base.units : Time;
import common.edits : RecordTag;
import common.material : Material;
import common.node : ChunkId;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.lineage : Heft;
import common.worldgen.palette : Palette, isGroundForPlant;
import geometry.cube : DIRECTIONS, Direction;
import geometry.lorentz : Motion;
import plugins.air.air : paceAt;
import plugins.crafting.items : Item, ItemKind;
import plugins.pharmacology.breeding : isLiving, isPlant;
import plugins.pharmacology.state : pharmacy;
import plugins.session.game : Game;
import plugins.session.records : CUT_RECORD, MENDING_RECORD, PICKED_RECORD, PLANTED_RECORD;

enum uint CELL_HASH_SHIFT = 40;
enum Time GROWN_SECONDS = Time(240);
enum Time SPREAD_EVERY = Time(1);

bool isLivingItem(ref const Game game, Item item) {
    return item.kind == ItemKind.block && game.pharmacy.habits.isLiving(item.block);
}

bool isPlantItem(ref const Game game, Item item) {
    return item.kind == ItemKind.block && game.pharmacy.habits.isPlant(item.block);
}

ulong placeHashOf(ChunkId chunk, uint cell) {
    return chunk.node.spice() ^ (cast(ulong) chunk.corner << CELL_HASH_SHIFT) ^ cell;
}

Position blockPosition(ref const Game game, ChunkId chunk, uint cell) {
    return Position(chunk.node, Motion!float.shiftTo(game.blockCenter(chunk, cell)));
}

float growthPaceAt(ref const Game game, ChunkId chunk, uint cell) {
    return paceAt(game, blockPosition(game, chunk, cell));
}

Heft heftAt(ref Game game, ChunkId chunk, uint cell) {
    return Heft.of(game.world.graph.ensureGravityAt(blockPosition(game, chunk, cell)).strength);
}

bool isGrowthRecord(RecordTag tag) {
    return tag == PLANTED_RECORD || tag == CUT_RECORD || tag == PICKED_RECORD || tag == MENDING_RECORD;
}

Direction opposite(Direction direction) {
    size_t index = 0;
    while (DIRECTIONS[index].axis != direction.axis || DIRECTIONS[index].sign == direction.sign) {
        index += 1;
    }
    return DIRECTIONS[index];
}

bool isEmptyAt(Seen)(Maybe!Seen held) {
    return held.exists && held.value.material == Material.none;
}

bool isGroundAt(Seen)(ref const Palette palette, Maybe!Seen held, Material species) {
    return held.exists && palette.isGroundForPlant(species, held.value.material);
}

void addSeedbed(Seen, alias beside, alias keep)(ref const Palette palette, typeof(Seen.at) at, Direction support, Material species) {
    if (palette.isGroundAt(beside(at, support), species)) {
        keep(at);
    }
}

void gatherSeedbeds(Seen, alias beside, alias keep)(ref const Palette palette, typeof(Seen.at) from, Direction support, Material species) {
    addSeedbed!(Seen, beside, keep)(palette, from, support, species);
    foreach (side; DIRECTIONS) {
        if (side.axis != support.axis) {
            Maybe!Seen next = beside(from, side);
            if (isEmptyAt(next)) {
                Maybe!Seen toward = beside(next.value.at, support);
                if (palette.isGroundAt(toward, species)) {
                    keep(next.value.at);
                } else if (isEmptyAt(toward)) {
                    addSeedbed!(Seen, beside, keep)(palette, toward.value.at, support, species);
                }
            } else if (palette.isGroundAt(next, species)) {
                Maybe!Seen away = beside(next.value.at, opposite(support));
                if (isEmptyAt(away)) {
                    keep(away.value.at);
                }
            }
        }
    }
}
