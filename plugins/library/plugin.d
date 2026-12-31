module plugins.library.plugin;

import base.array : Array;
import base.flags : Flags;
import common.material : ByteColor, Material, Materials, Substance, Trait;
import common.worldgen.api : Api;
import common.worldgen.grounds : GroundRooms, HorosphereForm, MemoKind, RisingKind, VoidWorld;
import common.worldgen.site : Site;
import common.worldgen.world : World;
import plugins.connector.settings : Bridge, ConnectorMaterials = Materials, Dress, Ground;
import plugins.crafting.blocks : SIGN_COLOR, SIGN_INK;
import plugins.crafting.crafting : CraftingTables, Group, InsightRule, Making;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.goods : made;
import plugins.crafting.properties : marks, tells;
import plugins.earth.blocks : solid;
import plugins.library.bookvoid : bookVoid;
import plugins.library.library : BOTTOM, Library, RISING_HEIGHTS, ROOF, SHAFT_SHARE, copyRoomScene, foot, hallOf, libraryLook, risenLibrary, roomOf, shaft, stackedLibraries, tile, world;
import plugins.library.rooms : libraryMaterials, voidMaterials;
import plugins.library.tags : ATRIUM_AREA, BOOKS, COPY_ROOM, COPY_ROOM_AREA, ENDLESS_LIBRARY, HALL_AREA, LIBRARY, STACKS, STACKS_AREA;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.session.plugin : GameContent;
import plugins.turtle.turtle : Lie, Pass, Turtle;

enum int LIBRARY_LEVEL = 1;

struct LibraryBlocks {
    Material guideLine;
    Material clothBooks;
    Material linenBooks;
    Material leatherBooks;
    Material vellumBooks;
    Material calfskinBooks;
    Material paperBooks;
    Material buckramBooks;
    Material tallyNone;
    Material tallyOnce;
    Material tallyTwice;
    Material tallyThrice;
    Material copierPlate;
    Material stacksNotice;
}

LibraryBlocks layLibraryBlocks(ref Materials materials) {
    LibraryBlocks blocks;
    blocks.guideLine = materials.solid("guide line", 0xeb1e28);
    blocks.clothBooks = materials.solid("clothbound books", 0x802428, 0.14f);
    blocks.linenBooks = materials.solid("linen-bound books", 0x8c735f, 0.16f);
    blocks.leatherBooks = materials.solid("leather-bound books", 0x7d5f37, 0.16f);
    blocks.vellumBooks = materials.solid("vellum-bound books", 0xd7d2c3, 0.1f);
    blocks.calfskinBooks = materials.solid("calfskin-bound books", 0x694b2d, 0.16f);
    blocks.paperBooks = materials.solid("paperbound books", 0xa6945c, 0.13f);
    blocks.buckramBooks = materials.solid("buckram-bound books", 0xaa5037, 0.14f);
    blocks.tallyNone = materials.solid("counter: 0", 0xe8e0c4);
    blocks.tallyOnce = materials.solid("counter: 1", 0xd8b88c);
    blocks.tallyTwice = materials.solid("counter: 2", 0xc08050);
    blocks.tallyThrice = materials.solid("counter: 3", 0x8c3c20);
    blocks.copierPlate = materials.solid("spool copier plate", 0xa8843c, 0.04f);
    Substance notice = {title: "sign", lettering: "COPY ROOM", ink: ByteColor.hex(SIGN_INK), color: ByteColor.hex(SIGN_COLOR), grain: 0.06f, traits: Flags!Trait.of(Trait.glows)};
    blocks.stacksNotice = materials.add(notice);
    return blocks;
}

void addLibrary(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const LibraryBlocks blocks) {
    known.marks(Fact.unbreakable, blocks.guideLine, blocks.tallyNone, blocks.tallyOnce, blocks.tallyTwice, blocks.tallyThrice, blocks.copierPlate);
    foreach (books; [blocks.clothBooks, blocks.linenBooks, blocks.leatherBooks, blocks.vellumBooks, blocks.calfskinBooks, blocks.paperBooks, blocks.buckramBooks]) {
        known.of(books).breakSeconds = 0.5f;
        known.tells("Old books from the library's shelves.", books);
    }
    known.of(blocks.stacksNotice).breakSeconds = 0.5f;
    known.of(blocks.stacksNotice).rests = game.blocks.sign;
    Group books = craft.blocks("books", blocks.clothBooks, blocks.linenBooks, blocks.leatherBooks, blocks.vellumBooks, blocks.calfskinBooks, blocks.paperBooks, blocks.buckramBooks);
    craft.addRecipe(Making(game.stations.furnace, 2, made(game.wares.charcoal)), craft.need(books, 3));
    craft.addRecipe(Making(game.stations.workbench, 1, made(game.base.carpet)), craft.need(books, 3));
    craft.addInsight(InsightRule.reading("The copy room", "These stairs lead down to the copy room. At the desk there you can copy a recorded spool without wearing it out.", craft.only(blocks.stacksNotice)));
    craft.addInsight(InsightRule.reading("The guide line in the library", "Follow the guide line on a library floor. It leads to a round stairwell, and the stairs go down to the copy room. There you can copy a recorded spool without wearing it out.", game.groups.pamphlets));
}

void addLibraryAreas(ref Array!AreaKind kinds, ref const GameContent game) {
    AreaKind library = {title: "Library", listed: game.places.library.listed, ground: LIBRARY, sight: LIBRARY};
    AreaId whole = addArea(kinds, library);
    AreaKind stacks = {title: "Library stacks", within: whole.around, room: STACKS_AREA, sight: STACKS};
    AreaId sunk = addArea(kinds, stacks);
    AreaKind copyRoom = {title: "Copy room", within: sunk.around, room: COPY_ROOM_AREA, sight: COPY_ROOM};
    addArea(kinds, copyRoom);
    AreaKind hall = {title: "Reading hall", within: whole.around, room: HALL_AREA};
    addArea(kinds, hall);
    AreaKind atrium = {title: "Atrium", within: whole.around, room: ATRIUM_AREA};
    addArea(kinds, atrium);
    AreaKind endless = {title: "Endless library", listed: game.places.library.listed, ground: LIBRARY, under: ENDLESS_LIBRARY, sight: ENDLESS_LIBRARY};
    addArea(kinds, endless);
}

Ground libraryGroundRule() {
    return Ground(LIBRARY, LIBRARY_LEVEL, Bridge.built, Dress.shelves);
}

void libraryFrom(ref Library into, ref const GameContent game, ref const LabBlocks labs, ref const LibraryBlocks blocks, ref const ConnectorMaterials connector) {
    into.connector = connector;
    libraryMaterials(into.materials, game, labs, blocks);
    voidMaterials(into.books.materials, game.base, blocks);
}

World libraryWorld(const(Library)* library) {
    return World("library", "Library", &world, library);
}

void addLibraryScenes(ref Array!World scenes, const(Library)* library) {
    scenes.append(World("risenlibrary", "Library in the sky", &risenLibrary, library));
    scenes.append(World("stackedlibraries", "Library above a library", &stackedLibraries, library));
    scenes.append(World("copyroom", "Copy room", &copyRoomScene, library));
}

void addLibraryKinds(ref Array!RisingKind kinds, const(Library)* library) {
    RisingKind rising = {share: 1, form: HorosphereForm.solid, tag: LIBRARY, tile: &tile, look: libraryLook(), cellsAbove: ROOF + 1, cellsBelow: -BOTTOM, foot: &foot, heights: RISING_HEIGHTS, state: library};
    kinds.append(rising);
    RisingKind stacks = {share: SHAFT_SHARE, form: HorosphereForm.sunken, tag: STACKS, tile: &shaft, look: libraryLook(), under: LIBRARY, state: library};
    kinds.append(stacks);
}

void addLibraryRooms(ref Array!GroundRooms rooms, const(Library)* library) {
    rooms.append(GroundRooms(STACKS, &roomOf, MemoKind.init, library));
    rooms.append(GroundRooms(LIBRARY, &hallOf, MemoKind.init, library));
}

void voidOf(Pass pass)(const(Api)* api, Site edge, double near, double far, double abyss, ulong ground, const(void)* state, void* memo) {
    bookVoid(Turtle(api, edge), Lie(near, far), abyss, (cast(const(Library)*) state).books, pass);
}

VoidWorld booksVoid(const(Library)* library) {
    return VoidWorld(BOOKS, &voidOf!(Pass.paint), &voidOf!(Pass.lamps), MemoKind.init, library);
}
