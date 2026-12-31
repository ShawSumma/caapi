module plugins.library.rooms;

import common.material : Material;
import plugins.earth.blocks : BaseBlocks;
import plugins.library.bookvoid : Choices, VoidMaterials;
import plugins.library.library : Descent, Level, Materials, Piece, Room;
import plugins.library.plugin : LibraryBlocks;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.session.plugin : GameContent;

alias Pieces = typeof(Room.pieces);

enum int SHELF_ROWS = 3;

void libraryMaterials(ref Materials into, ref const GameContent game, ref const LabBlocks labs, ref const LibraryBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    into.frame = base.sprucePlanks;
    into.ceiling = base.plaster;
    into.lamp = base.lightPanel;
    into.table = base.woodPlanks;
    into.stair = base.marble;
    into.well = base.glass;
    into.partition = base.plaster;
    into.lounge = base.carpet;
    into.press = labs.press;
    into.lab = labs.lab;
    into.bench = labs.bench;
    into.locker = base.birchPlanks;
    into.sink = base.water;
    into.workbench = game.blocks.workbench;
    into.staffFloor = base.concrete;
    into.staffCeiling = base.ceilingTile;
    into.staffWall = base.wallpaper;
    into.catalog = labs.bookFinder;
    into.pipe = base.clay;
    into.thread = blocks.guideLine;
    into.desk = game.blocks.collatingDesk;
    into.editor = game.blocks.spoolEditor;
    into.plate = blocks.copierPlate;
    into.notice = blocks.stacksNotice;
    into.trail = base.hangvine;
    into.fruit = base.hangfruit;
    into.weight = base.basalt;
    into.placed = base.ferricSandstone;
    into.tallies = typeof(into.tallies).of(blocks.tallyNone, blocks.tallyOnce, blocks.tallyTwice, blocks.tallyThrice);
    into.floors = typeof(into.floors).of(base.woodPlanks, base.sprucePlanks, base.marble, base.dyedCarpet);
    into.books = bookChoices(blocks);
    addStoreRooms(into, *base);
    addReadingRooms(into, *base, game.blocks.pamphlet);
    addBasementRooms(into, *base);
}

Choices bookChoices(ref const LibraryBlocks blocks) {
    return Choices.of(blocks.clothBooks, blocks.linenBooks, blocks.leatherBooks, blocks.vellumBooks, blocks.calfskinBooks, blocks.paperBooks, blocks.buckramBooks);
}

void voidMaterials(ref VoidMaterials into, ref const BaseBlocks base, ref const LibraryBlocks blocks) {
    into.shelf = base.sprucePlanks;
    into.step = base.woodPlanks;
    into.lamp = base.lightPanel;
    into.star = base.lightPanel;
    into.decks = Choices.of(base.woodPlanks, base.marble, base.dyedCarpet);
    into.books = bookChoices(blocks);
    into.rocks = Choices.of(base.andesite, base.basalt, base.gabbro, base.granite, base.slate, base.diorite);
}

int rowOf(int row) {
    return 2 + 2 * row;
}

Piece wholeOn(int row, Material material) {
    return Piece(material, 1, rowOf(row), 2, 6, 1, 2);
}

Piece leftOn(int row, Material material) {
    return Piece(material, 1, rowOf(row), 2, 3, 1, 2);
}

Piece rightOn(int row, Material material) {
    return Piece(material, 4, rowOf(row), 2, 3, 1, 2);
}

Room stored(Level level, double weight, Material wall, Material floor, ref const BaseBlocks base, const(Piece)[] goods...) {
    Room room = {level: level, weight: weight, wall: wall, floor: floor, light: base.lightPanel};
    foreach (row; 0 .. SHELF_ROWS) {
        room.pieces.add(Piece(base.sprucePlanks, 1, rowOf(row), 1, 6, 1, 3));
    }
    foreach (piece; goods) {
        room.pieces.add(piece);
    }
    return room;
}

void addStoreRooms(ref Materials into, ref const BaseBlocks base) {
    into.rooms.add(stored(Level.main, 1, base.plaster, base.woodPlanks, base, leftOn(0, base.oakLog), rightOn(0, base.birchLog), leftOn(1, base.spruceLog), rightOn(1, base.mapleLog), wholeOn(2, base.woodPlanks)));
    into.rooms.add(stored(Level.main, 1, base.plaster, base.woodPlanks, base, wholeOn(0, base.cherryLog), wholeOn(1, base.jungleLog), wholeOn(2, base.acaciaLog)));
    into.rooms.add(stored(Level.main, 1, base.plaster, base.lushGrass, base, leftOn(0, base.dirt), rightOn(0, base.clay), leftOn(1, base.sandyLoam), rightOn(1, base.clayLoam), leftOn(2, base.oakLeaves), rightOn(2, base.petals)));
    into.rooms.add(stored(Level.main, 1, base.sandstone, base.sand, base, leftOn(0, base.sand), rightOn(0, base.ferricSand), leftOn(1, base.sandstone), rightOn(1, base.ferricSandstone), leftOn(2, base.cactus), rightOn(2, base.glass)));
    into.rooms.add(stored(Level.main, 1, base.plaster, base.snow, base, wholeOn(0, base.snow), wholeOn(1, base.ice), leftOn(2, base.gravel), rightOn(2, base.spruceLeaves)));
    into.rooms.add(stored(Level.main, 1, base.plaster, base.concrete, base, leftOn(0, base.firedBrick), rightOn(0, base.limeBrick), leftOn(1, base.concrete), rightOn(1, base.plaster), wholeOn(2, base.glass)));
    into.rooms.add(stored(Level.basement, 1, base.firedBrick, base.concrete, base, leftOn(0, base.limestone), rightOn(0, base.marble), leftOn(1, base.slate), rightOn(1, base.dolomite), wholeOn(2, base.shale)));
    into.rooms.add(stored(Level.basement, 2, base.firedBrick, base.concrete, base, leftOn(0, base.granite), rightOn(0, base.diorite), leftOn(1, base.andesite), rightOn(1, base.gabbro), leftOn(2, base.basalt), rightOn(2, base.olivine)));
}

Pieces shelfRows(ref const BaseBlocks base) {
    Pieces pieces;
    foreach (row; 0 .. SHELF_ROWS) {
        pieces.add(Piece(base.sprucePlanks, 1, rowOf(row), 1, 6, 1, 3));
        pieces.add(Piece(Material.none, 1, rowOf(row), 2, 6));
    }
    return pieces;
}

Pieces stairPieces(ref const BaseBlocks base) {
    return Pieces.of(Piece(base.sprucePlanks, 1, 7, 1, 3, 1, 3), Piece(Material.none, 1, 7, 2, 3), Piece(base.limestone, 2, 4, 1, 4));
}

void addReadingRooms(ref Materials into, ref const BaseBlocks base, Material pamphlet) {
    Piece leaflet = Piece(pamphlet, 4, 4, 2);
    Room reading = {level: Level.main, weight: 3, wall: base.plaster, floor: base.carpet, light: base.lightPanel};
    reading.pieces = Pieces.of(Piece(base.sprucePlanks, 1, 1, 1, 7, 1, 3), Piece(Material.none, 1, 1, 2, 7), Piece(base.woodPlanks, 3, 4, 1, 3), Piece(base.dyedCarpet, 2, 4), Piece(base.dyedCarpet, 6, 4), leaflet);
    into.rooms.add(reading);
    Room children = {level: Level.main, weight: 2, wall: base.plaster, floor: base.dyedCarpet, light: base.lightPanel};
    children.pieces = Pieces.of(Piece(Material.none, 1, 1, 1, 7), Piece(Material.none, 1, 2, 1, 1, 4), Piece(base.carpet, 3, 4, 0, 3, 2), Piece(base.birchPlanks, 3, 4), Piece(base.birchPlanks, 5, 5));
    into.rooms.add(children);
    Room meeting = {level: Level.main, weight: 2, wall: base.glass, floor: base.carpet, light: base.lightPanel};
    meeting.pieces = Pieces.of(Piece(base.limeBrick, 2, 3, 1, 5, 3), Piece(base.sprucePlanks, 3, 2, 1, 3), Piece(base.sprucePlanks, 3, 6, 1, 3), leaflet);
    into.rooms.add(meeting);
    Room carrels = {level: Level.main, weight: 2, wall: base.plaster, floor: base.woodPlanks, light: base.lightPanel};
    carrels.pieces = Pieces.of(Piece(base.woodPlanks, 1, 2, 1, 1, 6), Piece(base.woodPlanks, 2, 1, 1, 6), Piece(base.sprucePlanks, 1, 4, 1, 2, 1, 2), Piece(base.sprucePlanks, 4, 1, 1, 1, 2, 2));
    into.rooms.add(carrels);
    Room office = {level: Level.main, wall: base.plaster, floor: base.carpet, light: base.lightPanel};
    office.pieces = Pieces.of(Piece(base.birchPlanks, 1, 1, 1, 3, 1, 2), Piece(base.woodPlanks, 3, 4, 1, 3), Piece(base.sprucePlanks, 4, 5), Piece(base.birchPlanks, 1, 5, 1, 1, 2, 2), leaflet);
    into.rooms.add(office);
    Room narrow = {level: Level.main, weight: 2, wall: base.plaster, light: base.lightPanel};
    narrow.pieces = shelfRows(base);
    into.rooms.add(narrow);
    Room down = {level: Level.main, wall: base.plaster, floor: base.marble, light: base.lightPanel, stair: Descent.down};
    down.pieces = stairPieces(base);
    into.rooms.add(down);
}

void addBasementRooms(ref Materials into, ref const BaseBlocks base) {
    Room storage = {level: Level.basement, weight: 3, wall: base.firedBrick, floor: base.concrete, light: base.lightPanel};
    storage.pieces = Pieces.of(Piece(base.woodPlanks, 1, 1, 1, 2, 2, 2), Piece(base.sprucePlanks, 5, 1, 1, 2), Piece(base.woodPlanks, 1, 5, 1, 1, 2, 3), Piece(base.sprucePlanks, 3, 6));
    into.rooms.add(storage);
    Room boiler = {level: Level.basement, wall: base.firedBrick, floor: base.concrete, light: base.lightPanel};
    boiler.pieces = Pieces.of(Piece(base.steel, 2, 2, 1, 3, 3, 4), Piece(base.lava, 3, 5), Piece(base.glass, 3, 6), Piece(base.steel, 5, 3, 4, 3));
    into.rooms.add(boiler);
    Room archive = {level: Level.basement, weight: 2, wall: base.concrete, floor: base.slate, light: base.lightPanel};
    foreach (row; 0 .. SHELF_ROWS) {
        archive.pieces.add(Piece(base.sprucePlanks, 1, rowOf(row), 1, 6, 1, 3));
        archive.pieces.add(wholeOn(row, Material.none));
    }
    into.rooms.add(archive);
    Room deep = {level: Level.basement, weight: 3, wall: base.plaster, light: base.lightPanel};
    deep.pieces = shelfRows(base);
    into.rooms.add(deep);
    Room deeper = {level: Level.basement, wall: base.firedBrick, floor: base.concrete, light: base.lightPanel, stair: Descent.down};
    deeper.pieces = stairPieces(base);
    into.rooms.add(deeper);
}
