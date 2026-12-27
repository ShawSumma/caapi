module plugins.game.altars;

import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Length;
import common.character.controller : CharacterState;
import common.material : has;
import common.position : Position;
import contract.material : Material;
import plugins.game.areas : Place;
import plugins.game.around : BlockSpot;
import plugins.game.finding : MOST_LIFT_BLOCKS;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY, markTitle;
import plugins.game.mapgraph : markPlace;
import plugins.game.marks : START_MARK, isStartMark;
import plugins.game.notes : NOTE_CAPACITY, Note, NoteKind;
import plugins.game.ui : Screen;

enum string NO_VOTIVE = "The altar needs a votive, an offering that takes you to a mark. Look in temple chests.";
enum string ALTAR_GONE = "The altar is gone. You keep the votive.";
enum string ONLY_AT_ALTAR = "Away from an altar a votive takes you only to where the world starts.";

bool isAltar(ref const Game game, Material material) {
    return game.tables.roles.altarBlocks.has(material);
}

void tell(ref Game game, string text) {
    Note made = {kind: NoteKind.told, label: text};
    game.post(made);
}

struct Offering {
    Maybe!BlockSpot altar;
}

bool isOffered(ref const Offering offering, uint mark) {
    return offering.altar.exists || isStartMark(mark);
}

void offer(ref Game game, Offering offering) {
    game.openScreen(Screen.map);
    game.offering = Maybe!Offering.of(offering);
    game.areas.chosen = Maybe!Place.of(markPlace(START_MARK));
}

void offerAtAltar(ref Game game) {
    if (game.inventory.countOf(game.tables.roles.votiveItem) == 0) {
        tell(game, NO_VOTIVE);
    } else {
        offer(game, Offering(Maybe!BlockSpot.of(BlockSpot(game.machine, game.machineCell))));
    }
}

bool offerInHand(ref Game game) {
    if (game.inventory.held() != game.tables.roles.votiveItem) {
        return false;
    } else {
        offer(game, Offering.init);
        return true;
    }
}

bool isAltarStanding(ref const Game game, BlockSpot spot) {
    Maybe!Material standing = game.materialAt(spot.chunk, spot.cell);
    return standing.exists && game.isAltar(standing.value);
}

void goToMark(ref Game game, uint index) {
    travelToMark(game, index);
}

bool travelToMark(ref Game game, uint index) {
    char[LINE_CAPACITY] named;
    char[NOTE_CAPACITY] buffer;
    const(char)[] title = markTitle(game, index, named[]);
    Offering offering = game.offering.value;
    if (offering.altar.exists && !isAltarStanding(game, offering.altar.value)) {
        tell(game, ALTAR_GONE);
        return false;
    } else if (!isOffered(offering, index)) {
        tell(game, ONLY_AT_ALTAR);
        return false;
    } else {
        Position at = game.marks.ptr[index].at;
        game.world.joinAhead();
        game.generateWithin(at, game.bodyReach());
        CharacterState there = game.placedState(at, Length(0));
        uint lifted = 0;
        while (isStartMark(index) && lifted < MOST_LIFT_BLOCKS && game.isInsideAt(there, game.bodySolid())) {
            lifted += 1;
            there = game.placedState(at, game.blockLength() * cast(float) lifted);
            game.generateWithin(there.position, game.bodyReach());
        }
        if (game.isInsideAt(there, game.bodySolid())) {
            game.write(0, printed(buffer[], "Blocks are in the way at %.*s. Clear them or choose another mark. You keep the votive.", cast(int) title.length, title.ptr));
            return false;
        } else {
            game.inventory.spend(game.tables.roles.votiveItem, 1);
            game.closeScreen();
            game.standAs(there);
            game.write(0, printed(buffer[], "The votive took you to %.*s.", cast(int) title.length, title.ptr));
            return true;
        }
    }
}
