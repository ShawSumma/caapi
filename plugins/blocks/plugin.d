module plugins.blocks.plugin;

import base.array : Array;
import base.flags : Flags;
import common.material : Material, Materials, Trait;
import common.worldgen.greattree : GreatTree, Limbs;
import plugins.blocks.blocks : BlockMaterials = Materials, Blocks, District, StationPalette, Streets, Zoning;
import plugins.blocks.lots : APARTMENTS_AREA, HALL_AREA, HOUSE_AREA, OFFICES_AREA, PARK_AREA, SHOP_AREA, WAREHOUSE_AREA;
import plugins.blocks.service : BREAK_ROOM_AREA, HOLLOW_AREA, SERVICE_AREA;
import plugins.blocks.subway : ARCADE_AREA, PLANT_AREA, STATION_AREA, SUBWAY_AREA;
import plugins.buildings.building : Traits;
import plugins.buildings.plugin : BuildingTypes, Buildings;
import plugins.caves.plugin : CaveBlocks;
import plugins.chests.storage : Find;
import plugins.connector.settings : Bridge, ConnectorMaterials = Materials, Ground;
import plugins.crafting.crafting : CraftingTables, HAND, Making;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.goods : made;
import plugins.crafting.items : itemOf;
import plugins.earth.blocks : BaseBlocks, PLAIN, solid;
import plugins.grounds.tags : CITY;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;

enum int CITY_LEVEL = 1;

struct CityBlocks {
    Material ladder;
    Material locker;
}

CityBlocks layCityBlocks(ref Materials materials) {
    CityBlocks blocks;
    blocks.ladder = materials.solid("ladder", 0x8c7a5c, 0, PLAIN, Flags!Trait.of(Trait.seeThrough, Trait.passable, Trait.climbable));
    blocks.locker = materials.solid("chest", 0x6b7a80, 0.05f);
    return blocks;
}

void addCityBlocks(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const CityBlocks blocks) {
    with (known.of(blocks.ladder)) {
        breakSeconds = 0.5f;
        icon = Icon.made;
        about = "Walk into it to climb. It hangs wherever you put it.";
    }
    known.stocks(blocks.locker, 2, Find(game.wares.copperBar, 3, 3), Find(itemOf(game.blocks.thinWire), 9, 3), Find(game.wares.charcoal, 9, 2), Find(itemOf(game.blocks.pipe), 9, 2), Find(game.wares.ironBar, 3, 1), Find(game.wares.shears));
    with (known.of(blocks.locker)) {
        facts.set(Fact.container);
        rests = game.blocks.chest;
    }
    craft.addRecipe(Making(game.stations.workbench, 1, made(blocks.ladder), 3), craft.need(game.base.woodPlanks, 3));
    craft.addRecipe(Making(HAND, 0.5f, made(game.base.woodPlanks)), craft.need(blocks.ladder));
    craft.addRecipe(Making(game.stations.furnace, 1, made(game.wares.charcoal)), craft.need(blocks.ladder));
}

void addCityAreas(ref Array!AreaKind kinds, ref const GameContent game, AreaId city) {
    AreaKind subway = {title: "Subway", listed: game.places.city.listed, room: SUBWAY_AREA, near: CITY};
    AreaId line = addArea(kinds, subway);
    AreaKind station = {title: "Subway station", within: line.around, room: STATION_AREA};
    addArea(kinds, station);
    AreaKind service = {title: "Maintenance way", within: line.around, room: SERVICE_AREA};
    addArea(kinds, service);
    AreaKind breakRoom = {title: "Break room", within: line.around, room: BREAK_ROOM_AREA};
    addArea(kinds, breakRoom);
    AreaKind hollow = {title: "Crystal hollow", within: city.around, room: HOLLOW_AREA};
    addArea(kinds, hollow);
    AreaKind arcade = {title: "Underground arcade", within: city.around, room: ARCADE_AREA};
    addArea(kinds, arcade);
    AreaKind plant = {title: "Pump room", within: city.around, room: PLANT_AREA};
    addArea(kinds, plant);
    AreaKind house = {title: "House", within: city.around, room: HOUSE_AREA};
    addArea(kinds, house);
    AreaKind apartments = {title: "Apartments", within: city.around, room: APARTMENTS_AREA};
    addArea(kinds, apartments);
    AreaKind shop = {title: "Shop", within: city.around, room: SHOP_AREA};
    addArea(kinds, shop);
    AreaKind offices = {title: "Office building", within: city.around, room: OFFICES_AREA};
    addArea(kinds, offices);
    AreaKind hall = {title: "City hall", within: city.around, room: HALL_AREA};
    addArea(kinds, hall);
    AreaKind warehouse = {title: "Warehouse", within: city.around, room: WAREHOUSE_AREA};
    addArea(kinds, warehouse);
    AreaKind park = {title: "City park", within: city.around, room: PARK_AREA};
    addArea(kinds, park);
}

Ground cityGround() {
    return Ground(CITY, CITY_LEVEL, Bridge.built);
}

void blocksFrom(ref Blocks into, ref const GameContent game, ref const CaveBlocks caves, ref const CityBlocks blocks, ref const Buildings buildings, ref const ConnectorMaterials connector) {
    into.buildings = buildings.materials;
    into.connector = connector;
    into.zoning = zoningOf(buildings.types);
    blockMaterials(into.materials, game, caves, blocks);
}

void blockMaterials(ref BlockMaterials into, ref const GameContent game, ref const CaveBlocks caves, ref const CityBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    into.road = base.basalt;
    into.sidewalk = base.concrete;
    into.marking = base.limeBrick;
    into.trunk = base.oakLog;
    into.basin = base.marble;
    into.water = base.water;
    into.pondBed = base.sand;
    into.lot = base.concrete;
    into.plaza = base.granite;
    into.park = base.grass;
    into.kerb = base.concrete;
    into.frame = base.steel;
    into.tunnel = base.wetConcrete;
    into.tunnelLight = base.lightPanel;
    into.boreLight = base.sunlight;
    into.ballast = base.gravel;
    into.rail = base.steel;
    into.platform = base.concrete;
    into.platformEdge = base.glazedTile;
    into.entrance = base.steel;
    into.stop = base.lava;
    into.go = base.sunlight;
    into.bench = base.woodPlanks;
    into.tablet = base.slate;
    into.letter = base.limeBrick;
    into.rubble = base.gravel;
    into.quay = base.limestone;
    into.bridge = base.spruceLog;
    into.path = base.sandyLoam;
    into.outcrop = base.shale;
    into.pipe = base.clay;
    into.soil = base.dirt;
    into.litter = base.moss;
    into.flower = base.flower;
    into.pavilionRoof = base.slate;
    into.locker = blocks.locker;
    into.stove = game.blocks.furnace;
    into.workbench = game.blocks.workbench;
    into.anvil = game.blocks.anvil;
    into.bedding = base.carpet;
    into.pamphlet = game.blocks.pamphlet;
    into.lever = game.blocks.lever;
    into.wire = game.blocks.thinWire;
    into.signalLamp = game.blocks.signalLamp;
    into.ladder = blocks.ladder;
    into.crystals = typeof(into.crystals).of(caves.fluorite, caves.quartz, caves.fluorite, caves.malachite, caves.garnet, caves.fluorite, caves.pyrite);
    into.shrubs = typeof(into.shrubs).of(base.fern, base.berries, base.flower);
    into.parkTrees = typeof(into.parkTrees).of(parkOak(*base), parkMaple(*base), parkCherry(*base), parkBirch(*base));
    into.streetTree = streetOak(*base);
    into.beds = typeof(into.beds).of(base.petals, base.pollen, base.lushGrass, base.cherryLeaves);
    into.graffiti = typeof(into.graffiti).of(base.ferricSandstone, base.clay, base.slate, base.dolomite);
    into.palettes.add(StationPalette(base.limeBrick, base.ferricSandstone, base.granite));
    into.palettes.add(StationPalette(base.limeBrick, base.slate, base.andesite));
    into.palettes.add(StationPalette(base.limeBrick, base.clay, base.basalt));
    into.palettes.add(StationPalette(base.marble, base.dolomite, base.sandstone));
    into.palettes.add(StationPalette(base.limestone, base.firedBrick, base.slate));
    into.abandoned = StationPalette(base.wetConcrete, base.firedBrick, base.basalt);
}

struct Mix {
    const(Traits)* type;
    uint weight = 1;
}

void holds(ref District district, const(Mix)[] mixes...) {
    foreach (mix; mixes) {
        foreach (_; 0 .. mix.weight) {
            district.types.add(*mix.type);
        }
    }
}

Zoning zoningOf(ref const BuildingTypes types) {
    District midtown = {streetTrees: 0.3, parkPercent: 2, plazaPercent: 6, mostStories: 19};
    midtown.holds(Mix(&types.deco, 3), Mix(&types.glass, 2), Mix(&types.modern, 2), Mix(&types.tenement));
    District downtown = {streetTrees: 0.1, parkPercent: 1, plazaPercent: 10, parkingPercent: 0, mostStories: 30};
    downtown.holds(Mix(&types.deco, 2), Mix(&types.glass, 3));
    District brownstones = {streetTrees: 0.95, parkPercent: 6, plazaPercent: 0, parkingPercent: 0, mostStories: 4};
    brownstones.holds(Mix(&types.brownstone, 5), Mix(&types.tenement));
    District houses = {streetTrees: 0.8, parkPercent: 8, plazaPercent: 0, parkingPercent: 2, mostStories: 3};
    houses.holds(Mix(&types.rowhouse, 6), Mix(&types.brownstone));
    District tenements = {streetTrees: 0.35, parkPercent: 5, plazaPercent: 2, parkingPercent: 3, mostStories: 7};
    tenements.holds(Mix(&types.tenement, 5), Mix(&types.brownstone), Mix(&types.modern));
    District lofts = {streetTrees: 0.1, parkPercent: 1, plazaPercent: 3, parkingPercent: 5, mostStories: 5};
    lofts.holds(Mix(&types.warehouse, 3), Mix(&types.tenement, 2));
    District docks = {streetTrees: 0.02, ports: 0.3, parkPercent: 0, plazaPercent: 0, parkingPercent: 20, mostStories: 2};
    docks.holds(Mix(&types.warehouse));
    District civicCenter = {streetTrees: 0.5, parkPercent: 10, plazaPercent: 25, parkingPercent: 0, mostStories: 12};
    civicCenter.holds(Mix(&types.civic, 3), Mix(&types.deco), Mix(&types.modern));
    District park = {streets: Streets.paths, streetTrees: 0.7, mostStories: 4};
    park.holds(Mix(&types.civic));
    Zoning zoning;
    zoning.route = types.tenement;
    zoning.districts = typeof(zoning.districts).of(midtown, downtown, brownstones, houses, tenements, tenements, lofts, docks, civicCenter, park, park);
    return zoning;
}

GreatTree grown(Material wood, Material leaves, double leastTrunk, double mostTrunk, double girth, double uneven, Limbs crown, Limbs boughs) {
    GreatTree tree;
    tree.wood = wood;
    tree.leaves = leaves;
    tree.leastTrunk = leastTrunk;
    tree.mostTrunk = mostTrunk;
    tree.girth = girth;
    tree.uneven = uneven;
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree streetOak(ref const BaseBlocks base) {
    Limbs crown = {tip: 0.7, wander: 3, elevation: 88, steer: 3, tipLeaves: 2.1};
    Limbs boughs = {count: 4, from: 0.65, angle: 55, spread: 10, length: 0.32, shorter: 0.3, width: 0.7, tip: 0.7, tipLeaves: 1.7};
    return grown(base.oakLog, base.oakLeaves, 6, 9, 0.7, 0.2, crown, boughs);
}

GreatTree parkOak(ref const BaseBlocks base) {
    Limbs crown = {tip: 0.6, wander: 5, elevation: 88, steer: 3, tipLeaves: 3.2};
    Limbs boughs = {count: 6, from: 0.45, angle: 58, spread: 12, length: 0.45, shorter: 0.3, width: 0.6, tip: 0.6, twigLeaves: 1.8, tipLeaves: 2.8};
    return grown(base.oakLog, base.oakLeaves, 9, 13, 1.4, 0.2, crown, boughs);
}

GreatTree parkMaple(ref const BaseBlocks base) {
    Limbs crown = {tip: 0.6, tipLeaves: 2.8};
    Limbs boughs = {count: 5, from: 0.4, angle: 40, spread: 8, length: 0.5, shorter: 0.2, width: 0.6, tip: 0.6, twigLeaves: 1.7, tipLeaves: 2.4};
    return grown(base.mapleLog, base.mapleLeaves, 8, 13, 1.2, 0.2, crown, boughs);
}

GreatTree parkCherry(ref const BaseBlocks base) {
    Limbs crown = {tip: 0.7, wander: 8, elevation: 85, steer: 3, tipLeaves: 2.6};
    Limbs boughs = {count: 6, from: 0.62, angle: 66, spread: 10, length: 0.45, shorter: 0.3, width: 0.7, tip: 0.7, tipLeaves: 2.4};
    return grown(base.cherryLog, base.cherryLeaves, 7, 10, 1, 0.2, crown, boughs);
}

GreatTree parkBirch(ref const BaseBlocks base) {
    Limbs crown = {tip: 0.5, wander: 3, elevation: 88, steer: 2, tipLeaves: 2};
    Limbs boughs = {count: 8, from: 0.35, angle: 50, spread: 8, length: 0.28, shorter: 0.4, width: 0.6, tip: 0.7, tipLeaves: 1.9};
    return grown(base.birchLog, base.birchLeaves, 10, 15, 0.9, 0.15, crown, boughs);
}
