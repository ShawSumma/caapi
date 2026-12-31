module plugins.pharmacology.taps;

import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import client.world : Placement;
import common.edits : BlockRecord;
import common.material : has;
import common.node : ChunkId;
import common.worldgen.lineage : Lineage;
import geometry.cube : DIRECTIONS;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.pharmacology.breeding : productOf;
import plugins.pharmacology.compounds : keepCompound, moleculeName;
import plugins.pharmacology.harvest : wildGenesAt;
import plugins.pharmacology.life : generatedMaterialAt;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.state : NAME_CAPACITY, Told, pharmacy;
import plugins.session.game : Game, Held;
import plugins.session.records : TAP_RECORD;

enum uint TAP_HOLDS = 81;
enum Time TAP_DROP_SECONDS = Time(9);

struct Tapped {
    Molecule molecule;
    uint drops;
}

void keepTap(ref Game game, ChunkId chunk, uint cell) {
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, TAP_RECORD));
}

Maybe!Held treeBeside(ref Game game, ChunkId chunk, uint cell) {
    Placement from = Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, cell)));
    Maybe!Held found;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = game.heldBeside(from, direction);
        if (!found.exists && beside.exists && game.pharmacy.tapped.has(beside.value.material)) {
            BlockSpot at = spotOf(game, beside.value.at);
            if (generatedMaterialAt(game, at.chunk, at.cell) == beside.value.material) {
                found = beside;
            }
        }
    }
    return found;
}

Maybe!Tapped tappedAt(ref Game game, ChunkId chunk, uint cell) {
    Maybe!Held tree = treeBeside(game, chunk, cell);
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (!tree.exists || record is null || record.tag != TAP_RECORD) {
        return Maybe!Tapped.init;
    } else {
        BlockSpot at = spotOf(game, tree.value.at);
        Molecule molecule = game.pharmacy.habits.productOf(tree.value.material, wildGenesAt(game, at.chunk, at.cell, tree.value.material));
        return Maybe!Tapped.of(Tapped(molecule, lowerOf(cast(uint)((game.time - record.placed) / TAP_DROP_SECONDS).value, TAP_HOLDS)));
    }
}

void drain(ref Game game, ChunkId chunk, uint cell) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    Maybe!Tapped tapped = tappedAt(game, chunk, cell);
    if (!tapped.exists) {
        game.write(Told.tapped, "A tap fills only while it touches the trunk of a tree that grew there.");
    } else if (tapped.value.drops == 0) {
        game.write(Told.tapped, "The tap is still empty. It fills slowly.");
    } else {
        const(char)[] name = moleculeName(tapped.value.molecule, storage[]);
        BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
        keepCompound(game, tapped.value.molecule, tapped.value.drops, 0);
        record.placed = game.time;
        game.write(Told.tapped, printed(buffer[], "You took %u drops of %.*s from the tap.", tapped.value.drops, cast(int) name.length, name.ptr));
    }
}
