module caapi.content;

import core.stdc.stdlib : free, malloc;
import client.plugins : Worlds;
import common.loaded : Loaded;
import common.material : Material, Materials, including;
import plugins.arbor.arbor : Arbor;
import plugins.arbor.plugin : addArborAreas, addArborRooms, arborFrom, arborKind, arborScene;
import plugins.babel.babel : BabelMaterials = Materials;
import plugins.babel.plugin : addBabel, babelMaterials, babelScene;
import plugins.backrooms.plugin : BackroomsWorld, addBackroomsAreas, backroomsAreaRooms, backroomsFrom, backroomsGround, backroomsOver, backroomsWorld;
import plugins.backrooms.rooms : Backrooms;
import plugins.base.blocks : BaseBlocks, layBase;
import plugins.base.terrain : layTerrain;
import plugins.bastion.plugin : bastionScene;
import plugins.blocks.blocks : Blocks;
import plugins.blocks.plugin : CityBlocks, addCityAreas, addCityBlocks, blocksFrom, cityGround, layCityBlocks;
import plugins.box.box : Palettes;
import plugins.box.plugin : boxPalettes;
import plugins.buildings.plugin : BuildingBlocks, Buildings, addBuildings, buildingsFrom, layBuildingBlocks;
import plugins.canopy.plan : Canopy;
import plugins.canopy.plugin : CanopyBlocks, addCanopy, addCanopyAreas, canopyFrom, canopyRooms, canopyScene, layCanopyBlocks;
import plugins.caves.plugin : CaveBlocks, addCaveAreas, addCaveScenes, cavesWorld, layCaveBlocks;
import plugins.caves.tables : Caves;
import plugins.caves.themes : cavesFrom;
import plugins.city.city : City;
import plugins.city.plugin : cityOver, cityRooms, cityWorld;
import plugins.connector.plugin : connectorMaterials;
import plugins.connector.rainbow : RainbowBlocks, addRainbow, layRainbowBlocks;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.crafting.crafting : CraftingTables, Group;
import plugins.escher.escher : Escher;
import plugins.escher.plugin : EscherBlocks, addEscher, addEscherAreas, escherFrom, escherWorld, layEscherBlocks;
import plugins.fixtures.plugin : hamletScene, showcaseScene;
import plugins.footpath.footpath : Trail;
import plugins.footpath.plugin : footpathScene;
import plugins.game.areas : AreaId;
import plugins.game.blocks : GameBlocks, layGameBlocks;
import plugins.game.facts : Facts;
import plugins.game.game : Extension, Linkage;
import plugins.game.goods : AlsoCounted;
import plugins.game.guide : QuestTopic;
import plugins.game.plugin : GameContent, SECTIONS, SYSTEMS, addGame, buildGame;
import plugins.game.save : Section;
import plugins.game.tables : GameTables;
import plugins.grounds.grounds : GroundTables;
import plugins.grounds.plugin : GroundAreas, addGroundAreas, greatTree;
import plugins.hollow.hollow : Hollow;
import plugins.hollow.plugin : HollowBlocks, addHollow, hollowFrom, hollowScene, layHollowBlocks;
import plugins.lattice.plugin : addLatticeAreas, latticeFrom, latticeWorld, regionsVoid;
import plugins.lattice.weave : Lattice;
import plugins.library.library : Library;
import plugins.library.plugin : LibraryBlocks, addLibrary, addLibraryAreas, addLibraryKinds, addLibraryRooms, addLibraryScenes, booksVoid, layLibraryBlocks, libraryFrom, libraryGroundRule, libraryWorld;
import plugins.palace.palace : PalaceMaterials = Materials;
import plugins.palace.plugin : palaceMaterials, palaceScene;
import plugins.pharmacology.blocks : LabBlocks, layLabBlocks;
import plugins.pharmacology.player : PHARMACOLOGY = EXTENSION;
import plugins.pharmacology.plugin : CHEATS, DISPLAYS, EXTRAS, LAB_SECTIONS = SECTIONS, LINKED, LabContent, addPharmacology;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.road.plugin : roadMaterials, roadScene;
import plugins.road.road : RoadMaterials = Materials;
import plugins.ship.blocks : ShipBlocks, layShipBlocks;
import plugins.ship.plugin : addShip, addShipAreas, shipScene;
import plugins.ship.tables : Ship;
import plugins.skies.plugin : addSkiesAreas, addSkiesKinds, addSkiesWorlds, connectSkies, skiesFrom;
import plugins.skies.skies : Skies;
import plugins.staircases.plugin : addStaircaseAreas, addStaircaseScenes, staircaseMaterials;
import plugins.staircases.staircases : StairMaterials = Materials;
import plugins.tilt.plugin : TiltBlocks, addTilt, layTiltBlocks;
import plugins.tilt.tilt : TILT = EXTENSION, TILT_SECTION = SECTION, TiltTables;
import plugins.tower.plugin : towerScene;
import plugins.vaults.plugin : addVaultsAreas, risenVaultsScene, vaultsFrom, vaultsGround, vaultsKind, vaultsOver, vaultsWorld;
import plugins.vaults.vaults : Vaults, VaultsWorld;
import plugins.worlds.areas : addWorldsAreas;
import plugins.worlds.blocks : WorldsBlocks, layWorldsBlocks;
import plugins.worlds.goods : WorldsStations, WorldsWares, addCrystals, addWorldsInsights, addWorldsQuests, addWorldsRecipes, addWorldsStations, addWorldsWares, describeWorlds;
import plugins.worlds.materials : findsFrom, fixturesFrom, ruinsFrom, templesFrom, towersFrom;
import plugins.worlds.plugin : worldsWorld;
import plugins.worlds.tuning : Built, Voids, WorldsTables = Worlds;

immutable Section[SECTIONS.length + LAB_SECTIONS.length + 1] ALL_SECTIONS = SECTIONS[] ~ LAB_SECTIONS[] ~ [TILT_SECTION];
immutable(Extension*)[2] EXTENSIONS = [&PHARMACOLOGY, &TILT];

struct AllBlocks {
    BaseBlocks base;
    GameBlocks game;
    LabBlocks labs;
    CaveBlocks caves;
    CityBlocks city;
    BuildingBlocks buildings;
    LibraryBlocks library;
    CanopyBlocks canopy;
    HollowBlocks hollow;
    ShipBlocks ship;
    TiltBlocks tilt;
    WorldsBlocks worlds;
    EscherBlocks escher;
    RainbowBlocks rainbow;
}

AllBlocks layBlocks(ref Materials materials) {
    AllBlocks laid;
    laid.base = layBase(materials);
    laid.game = layGameBlocks(materials);
    laid.labs = layLabBlocks(materials);
    laid.caves = layCaveBlocks(materials);
    laid.city = layCityBlocks(materials);
    laid.buildings = layBuildingBlocks(materials, laid.base);
    laid.library = layLibraryBlocks(materials);
    laid.canopy = layCanopyBlocks(materials);
    laid.hollow = layHollowBlocks(materials);
    laid.ship = layShipBlocks(materials);
    laid.tilt = layTiltBlocks(materials);
    laid.worlds = layWorldsBlocks(materials);
    laid.escher = layEscherBlocks(materials);
    laid.rainbow = layRainbowBlocks(materials);
    return laid;
}

struct Places {
    Caves caves;
    Ship ship;
    Buildings buildings;
    Blocks blocks;
    City city;
    Backrooms backrooms;
    BackroomsWorld backroomsWorld;
    Lattice lattice;
    PalaceMaterials palace;
    StairMaterials staircases;
    Escher escher;
    Library library;
    Vaults vaults;
    VaultsWorld vaultsWorld;
    Skies skies;
    Arbor arbor;
    Canopy canopy;
    Hollow hollow;
    RoadMaterials road;
    Palettes boxes;
    Trail trail;
    BabelMaterials babel;
    WorldsTables worlds;

    void fill(ref const GameContent game, ref const AllBlocks laid, double waterLevel) {
        const(BaseBlocks)* base = &game.base;
        ConnectorMaterials connector = connectorOf(*base, laid.rainbow, waterLevel);
        buildings = buildingsFrom(*base, laid.buildings);
        blocks.blocksFrom(game, laid.caves, laid.city, buildings, connector);
        city = cityOver(&blocks, &caves);
        backrooms.backroomsFrom(*base);
        backroomsWorld = backroomsOver(&backrooms, &caves);
        lattice.latticeFrom(*base);
        palace = palaceMaterials(*base);
        staircases = staircaseMaterials(game);
        escher = escherFrom(*base, laid.escher);
        library.libraryFrom(game, laid.labs, laid.library, connector);
        vaults.vaultsFrom(*base, connector);
        vaultsWorld = vaultsOver(&vaults, &caves);
        skies.skiesFrom(*base, connector);
        arbor = arborFrom(*base, laid.labs);
        canopy.canopyFrom(game, laid.labs, laid.library, laid.canopy);
        hollow.hollowFrom(*base, laid.hollow);
        road = roadMaterials(*base);
        boxes = boxPalettes(*base, game.blocks.workbench);
        trail = Trail(boxes, base.gravel);
        babel = babelMaterials(game);
        fillWorlds(game, laid);
    }

    void fillWorlds(ref const GameContent game, ref const AllBlocks laid) {
        worlds.groundTables = GroundTables(&blocks, &backrooms, greatTree(game.base));
        worlds.built = Built(&caves, &lattice, &palace, &ship, &canopy, &escher, &staircases);
        worlds.finds = findsFrom(game, laid.labs, laid.city.ladder, laid.worlds);
        worlds.ruins = ruinsFrom(game.base, laid.worlds);
        worlds.temples = templesFrom(game, laid.worlds);
        worlds.towers = towersFrom(game, laid.worlds);
        worlds.fixtures = fixturesFrom(game, laid.city.ladder, laid.worlds);
        worlds.voids = Voids(regionsVoid(&lattice), booksVoid(&library));
    }

    void list(ref Worlds into) const {
        into.worlds.append(worldsWorld(&worlds));
        into.worlds.append(cityWorld(&city));
        into.worlds.append(.backroomsWorld(&backroomsWorld));
        into.worlds.append(cavesWorld(&caves));
        into.worlds.append(latticeWorld(&lattice));
        into.worlds.append(libraryWorld(&library));
        into.worlds.append(.vaultsWorld(&vaultsWorld));
        into.worlds.append(escherWorld(&escher));
        into.worlds.addSkiesWorlds(&skies);
        into.scenes.addCaveScenes(&caves);
        into.scenes.addLibraryScenes(&library);
        into.scenes.append(risenVaultsScene(&vaults));
        into.scenes.append(palaceScene(&palace));
        into.scenes.addStaircaseScenes(&staircases);
        into.scenes.append(arborScene(&arbor));
        into.scenes.append(canopyScene(&canopy));
        into.scenes.append(hollowScene(&hollow));
        into.scenes.append(roadScene(&road));
        into.scenes.append(footpathScene(&trail));
        into.scenes.append(babelScene(&babel));
        into.scenes.append(bastionScene(&boxes));
        into.scenes.append(towerScene(&boxes));
        into.scenes.append(showcaseScene(&buildings));
        into.scenes.append(hamletScene(&boxes));
        into.scenes.append(shipScene(&ship));
        into.kinds.addLibraryKinds(&library);
        into.kinds.append(vaultsKind(&vaults));
        into.kinds.addSkiesKinds(&skies);
        into.kinds.append(arborKind(&arbor));
        into.rooms.append(cityRooms(&blocks));
        into.rooms.append(backroomsAreaRooms(&backrooms));
        into.rooms.addLibraryRooms(&library);
        into.rooms.addArborRooms(&arbor);
        into.rooms.append(canopyRooms(&canopy));
    }
}

ConnectorMaterials connectorOf(ref const BaseBlocks base, ref const RainbowBlocks rainbow, double waterLevel) {
    ConnectorMaterials made = connectorMaterials(base, rainbow, waterLevel);
    made.grounds.add(cityGround());
    made.grounds.add(backroomsGround());
    made.grounds.add(libraryGroundRule());
    made.grounds.add(vaultsGround());
    connectSkies(made);
    return made;
}

void addAreas(ref GameTables tables, ref const GameContent game) {
    GroundAreas areas = tables.areaKinds.addGroundAreas(game.places);
    tables.areaKinds.addCityAreas(game, areas.city);
    tables.areaKinds.addBackroomsAreas(areas.backrooms);
    tables.areaKinds.addArborAreas(areas.greatTree);
    tables.areaKinds.addCanopyAreas(areas.greatTree);
    tables.areaKinds.addCaveAreas(game.places);
    tables.areaKinds.addLatticeAreas(game.places);
    tables.areaKinds.addLibraryAreas(game);
    tables.areaKinds.addVaultsAreas(game.places);
    tables.areaKinds.addSkiesAreas(game.places);
    AreaId escher = tables.areaKinds.addEscherAreas(game.places);
    tables.areaKinds.addStaircaseAreas(escher);
    tables.areaKinds.addShipAreas(game.places);
    tables.areaKinds.addWorldsAreas(game.places);
}

struct Content {
    Worlds worlds;
    CraftingTables craft;
    GameTables tables;
    PharmacologyTables pharmacy;
    TiltTables tilts;
    Places places;
    AllBlocks laid;
    GameContent game;
    const(void)*[EXTENSIONS.length] guestTables;
    Linkage linkage;

    static Content* make() {
        Content* made = cast(Content*) malloc(Content.sizeof);
        *made = Content.init;
        made.gather();
        return made;
    }

    void gather() {
        Loaded* loaded = &worlds.loaded;
        loaded.materials = Materials.make();
        laid = layBlocks(loaded.materials);
        layTerrain(loaded.palette, laid.base);
        craft = CraftingTables.make(&loaded.materials);
        Facts known;
        game = addGoods(known);
        places.fill(game, laid, loaded.palette.shape.waterLevel);
        places.list(worlds);
        addAreas(tables, game);
        buildGame(known, &craft, *loaded, tables);
        known.release();
        link();
    }

    GameContent addGoods(ref Facts known) {
        Material[1] sands = [laid.ship.mesaSand];
        Material[1] waters = [laid.ship.ringIce];
        GameContent game = addGame(craft, known, tables, laid.base, laid.game, AlsoCounted(sands[], waters[]));
        Group oxidants = craft.blocks("sulfur or peroxide", laid.base.sulfur, laid.ship.peroxide);
        LabContent lab = addPharmacology(craft, known, tables.guide, pharmacy, worlds.loaded, game, laid.labs, oxidants);
        addBuildings(craft, known, game, laid.buildings);
        addCityBlocks(craft, known, game, laid.city);
        addLibrary(craft, known, game, laid.library);
        addCanopy(craft, known, game, laid.canopy);
        addHollow(known, game, laid.hollow);
        addBabel(craft, game);
        places.caves = cavesFrom(laid.base, laid.caves);
        QuestTopic built = addShip(craft, known, tables, pharmacy, worlds.loaded, places.caves.materials, places.ship, game, laid.labs, laid.ship);
        addTilt(craft, known, tilts, game, laid.tilt);
        addEscher(known, game, laid.escher, tilts.plumbItem);
        addRainbow(craft, known, game, laid.rainbow);
        addWorldsGoods(known, game, lab, built);
        return game;
    }

    void addWorldsGoods(ref Facts known, ref const GameContent game, ref const LabContent lab, QuestTopic built) {
        WorldsWares wares = addWorldsWares(craft);
        WorldsStations stations = addWorldsStations(craft, laid.worlds);
        Group crystals = addCrystals(craft, laid.caves);
        describeWorlds(known, game, laid.caves, laid.worlds, wares);
        addWorldsRecipes(craft, game, laid.caves, laid.ship, laid.worlds, wares, stations, lab.stations.lab);
        addWorldsInsights(craft, game, crystals);
        addWorldsQuests(tables.guide, game, laid.worlds, crystals, built);
        tables.roles.altarBlocks = tables.roles.altarBlocks.including(laid.worlds.altar);
    }

    void link() {
        guestTables[0] = &pharmacy;
        guestTables[1] = &tilts;
        linkage.tables = &tables;
        linkage.systems = SYSTEMS[];
        linkage.extensions = EXTENSIONS[];
        linkage.guestTables = guestTables[];
        linkage.sections = ALL_SECTIONS[];
        linkage.cheats = CHEATS[];
        linkage.extras = EXTRAS[];
        linkage.displays = DISPLAYS[];
        linkage.linked = LINKED[];
    }

    void release() {
        pharmacy.release();
        craft.release();
        worlds.release();
    }
}

void drop(Content* content) {
    content.release();
    free(content);
}
