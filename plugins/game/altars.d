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
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY, placeTitle;
import plugins.game.mapgraph : firstMarkOn;
import plugins.game.notes : NOTE_CAPACITY, Note, NoteKind;
import plugins.game.ui : Screen;

enum string NO_VOTIVE = "the altar takes a votive, and you carry none: temples keep them in their offering chests";
enum string NO_MARKS = "a votive carries you only to a place you marked: mark one on the map first";
enum string ALTAR_GONE = "the altar is gone. The votive stays with you";

bool isAltar(ref const Game game, Material material) {
    return game.tables.roles.altarBlocks.has(material);
}

void tell(ref Game game, string text) {
    Note made = {kind: NoteKind.told, label: text};
    game.post(made);
}

void offerAtAltar(ref Game game) {
    if (game.inventory.countOf(game.tables.roles.votiveItem) == 0) {
        tell(game, NO_VOTIVE);
    } else if (game.marks.length == 0) {
        tell(game, NO_MARKS);
    } else {
        game.openScreen(Screen.map);
        game.offering = Maybe!BlockSpot.of(BlockSpot(game.machine, game.machineCell));
        game.areas.chosen = Maybe!Place.of(firstMarkOn(game));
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
    const(char)[] title = placeTitle(game, index + 1, named[]);
    if (!isAltarStanding(game, game.offering.value)) {
        tell(game, ALTAR_GONE);
        return false;
    } else {
        Position at = game.marks.ptr[index].at;
        game.world.joinAhead();
        game.generateWithin(at, game.bodyReach());
        CharacterState there = game.placedState(at, Length(0));
        if (game.isInsideAt(there, game.bodySolid())) {
            game.write(0, printed(buffer[], "blocks fill %.*s now: clear it or choose another mark. The votive stays with you", cast(int) title.length, title.ptr));
            return false;
        } else {
            game.inventory.spend(game.tables.roles.votiveItem, 1);
            game.closeScreen();
            game.standAs(there);
            game.write(0, printed(buffer[], "the votive is gone, and you stand at %.*s", cast(int) title.length, title.ptr));
            return true;
        }
    }
}
