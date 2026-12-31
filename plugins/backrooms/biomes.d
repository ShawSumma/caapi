module plugins.backrooms.biomes;

import common.worldgen.tags : RoomTag, roomTag;
import plugins.backrooms.levels : Biome, Bounds, Hall, HallLayout, Level, LevelKind, Opening, PlanRow, Rare, Rarity, Rooms, Use, Vents;
import plugins.backrooms.plugin : BACKROOMS_LEVEL;
import plugins.earth.blocks : BaseBlocks;

struct Offices {
}

struct Houses {
}

struct Mazes {
}

struct Works {
}

enum RoomTag OFFICES_AREA = roomTag!Offices;
enum RoomTag HOUSES_AREA = roomTag!Houses;
enum RoomTag MAZES_AREA = roomTag!Mazes;
enum RoomTag WORKS_AREA = roomTag!Works;

alias Plans = typeof(Biome.plans);
alias Uses = typeof(Biome.uses);
alias RoomFloors = typeof(Biome.roomFloors);
alias Biomes = typeof(Level.biomes);
alias Rares = typeof(Level.rare);

enum Bounds LOW_HALF = Bounds(0, 0.5);
enum Bounds HIGH_HALF = Bounds(0.5, 1);

Rooms backroomsRooms(ref const BaseBlocks base) {
    Rooms rooms;
    rooms.groundLevel = BACKROOMS_LEVEL;
    rooms.vent = base.slate;
    rooms.roof = base.limeBrick;
    rooms.window = base.glass;
    rooms.sunlight = base.sunlight;
    rooms.mural = base.slate;
    rooms.muralLine = base.limeBrick;
    rooms.water = base.water;
    rooms.lawn = base.grass;
    rooms.trunk = base.oakLog;
    rooms.leaves = base.oakLeaves;
    rooms.sign = base.sunlight;
    rooms.levels.add(officesLevel(base));
    rooms.levels.add(housesLevel(base));
    rooms.levels.add(mazesLevel(base));
    rooms.levels.add(worksLevel(base));
    return rooms;
}

PlanRow plain(double weight) {
    return PlanRow(Opening.rooms, weight);
}

PlanRow pillared(double weight) {
    return PlanRow(Opening.pillars, weight);
}

PlanRow pooled(double weight) {
    return PlanRow(Opening.pool, weight);
}

Use pallets(ref const BaseBlocks base) {
    return Use(base.woodPlanks, 0.15);
}

Level officesLevel(ref const BaseBlocks base) {
    Level level = {halls: HallLayout.grid, hallWidth: 2, solid: 0.6, rings: 0.02, chapel: 0.04, stairs: 0.24, area: OFFICES_AREA};
    level.hall = Hall(base.carpet, base.ceilingTile, base.lightPanel);
    level.rare = Rares.of(Rare(Rarity.court), Rare(Rarity.pool));
    Biome office = {wall: base.wallpaper, floor: base.carpet, ceiling: base.ceilingTile, light: base.lightPanel, trim: base.woodPlanks, damp: base.dampCarpet, stair: base.carpet, boxes: base.wallpaper, vents: Vents.some, boxOdds: 0.15, boxHeight: 4, grandeur: LOW_HALF, wetness: LOW_HALF, age: LOW_HALF};
    office.uses = Uses.of(Use(base.lightPanel, 0.05));
    office.plans = Plans.of(pillared(0.08), plain(0.92));
    Biome sodden = {wall: base.wallpaper, floor: base.dampCarpet, ceiling: base.ceilingTile, light: base.lightPanel, damp: base.carpet, stair: base.carpet, boxes: base.wallpaper, vents: Vents.some, boxOdds: 0.25, boxHeight: 3, grandeur: LOW_HALF, wetness: HIGH_HALF, age: HIGH_HALF};
    sodden.plans = Plans.of(pooled(0.2), plain(0.8));
    Biome stained = {wall: base.stainedWallpaper, floor: base.carpet, ceiling: base.ceilingTile, light: base.lightPanel, damp: base.dampCarpet, stair: base.carpet, vents: Vents.some, grandeur: LOW_HALF, wetness: LOW_HALF, age: HIGH_HALF};
    Biome archive = {wall: base.concrete, floor: base.concrete, ceiling: base.ceilingTile, light: base.lightPanel, stair: base.concrete, shelf: base.sprucePlanks, boxes: base.woodPlanks, big: 0.8, boxOdds: 0.4, boxHeight: 4, grandeur: HIGH_HALF, age: HIGH_HALF, darkness: HIGH_HALF};
    archive.uses = Uses.of(Use(base.sprucePlanks, 0.08, 2), pallets(base));
    archive.plans = Plans.of(pillared(0.1), plain(0.9));
    Biome paddedRoom = {wall: base.dyedCarpet, floor: base.dyedCarpet, ceiling: base.plaster, light: base.sunlight, trim: base.sprucePlanks, stair: base.dyedCarpet, big: 0.5, open: 0.3, grandeur: HIGH_HALF, age: LOW_HALF, darkness: HIGH_HALF};
    paddedRoom.plans = Plans.of(pillared(0.35), plain(0.65));
    Biome tiled = {wall: base.limeBrick, floor: base.marble, ceiling: base.limeBrick, light: base.lightPanel, damp: base.water, stair: base.marble, big: 0.6, open: 0.6, grandeur: LOW_HALF, wetness: HIGH_HALF, age: LOW_HALF};
    tiled.plans = Plans.of(pillared(0.2), pooled(0.55), plain(0.25));
    Biome openHall = {wall: base.wallpaper, floor: base.carpet, ceiling: base.ceilingTile, light: base.lightPanel, damp: base.dampCarpet, stair: base.carpet, vents: Vents.some, big: 0.6, open: 0.5, grandeur: HIGH_HALF, wetness: LOW_HALF, darkness: LOW_HALF};
    openHall.plans = Plans.of(pillared(0.75), plain(0.25));
    Biome atrium = {wall: base.limeBrick, floor: base.woodPlanks, ceiling: base.plaster, light: base.sunlight, trim: base.sprucePlanks, stair: base.woodPlanks, big: 0.5, grandeur: HIGH_HALF, wetness: HIGH_HALF, darkness: LOW_HALF};
    atrium.plans = Plans.of(pillared(0.15), PlanRow(Opening.court, 0.7), plain(0.15));
    level.biomes = Biomes.of(office, sodden, stained, archive, paddedRoom, tiled, openHall, atrium);
    return level;
}

Level housesLevel(ref const BaseBlocks base) {
    Level level = {missing: 0.03, stairs: 0.24, area: HOUSES_AREA};
    level.rare = Rares.of(Rare(Rarity.pillars), Rare(Rarity.rings, 81));
    Biome parlor = {wall: base.plaster, floor: base.woodPlanks, ceiling: base.plaster, light: base.lightPanel, trim: base.sprucePlanks, stair: base.woodPlanks, big: 0.35, grandeur: Bounds(0, 0.4), age: LOW_HALF};
    parlor.roomFloors = RoomFloors.of(base.woodPlanks, base.woodPlanks, base.carpet);
    Biome study = {wall: base.birchPlanks, floor: base.woodPlanks, ceiling: base.plaster, light: base.lightPanel, trim: base.sprucePlanks, stair: base.sprucePlanks, shelf: base.sprucePlanks, big: 0.3, grandeur: Bounds(0.4, 1), darkness: Bounds(0.67, 1)};
    study.roomFloors = RoomFloors.of(base.woodPlanks, base.sprucePlanks);
    Biome attic = {wall: base.plaster, floor: base.sprucePlanks, ceiling: base.plaster, light: base.lightPanel, trim: base.woodPlanks, damp: base.dampCarpet, stair: base.sprucePlanks, big: 0.4, grandeur: Bounds(0, 0.4), age: HIGH_HALF};
    attic.roomFloors = RoomFloors.of(base.sprucePlanks, base.carpet, base.dampCarpet);
    attic.uses = Uses.of(pallets(base));
    Biome conservatory = {wall: base.glass, floor: base.grass, ceiling: base.glass, light: base.sunlight, trim: base.woodPlanks, stair: base.woodPlanks, big: 0.5, open: 0.4, grandeur: Bounds(0.4, 1), wetness: HIGH_HALF, darkness: Bounds(0, 0.67)};
    conservatory.roomFloors = RoomFloors.of(base.grass, base.lushGrass);
    conservatory.plans = Plans.of(pillared(0.3), plain(0.7));
    Biome gallery = {wall: base.limeBrick, floor: base.marble, ceiling: base.plaster, light: base.lightPanel, trim: base.slate, stair: base.marble, big: 0.7, open: 0.2, grandeur: Bounds(0.4, 1), wetness: LOW_HALF, darkness: Bounds(0, 0.67)};
    gallery.roomFloors = RoomFloors.of(base.marble);
    gallery.plans = Plans.of(PlanRow(Opening.pillars, 0.5, 6), plain(0.5));
    level.biomes = Biomes.of(parlor, study, attic, conservatory, gallery);
    return level;
}

Level mazesLevel(ref const BaseBlocks base) {
    Level level = {room: 3, kind: LevelKind.maze, area: MAZES_AREA};
    Biome bunker = {wall: base.concrete, floor: base.concrete, ceiling: base.concrete, light: base.lightPanel, stair: base.concrete, nowhere: 0.15, wetness: LOW_HALF, age: Bounds(0, 0.4)};
    Biome cellar = {wall: base.firedBrick, floor: base.wetConcrete, ceiling: base.concrete, light: base.lightPanel, stair: base.concrete, nowhere: 0.2, well: 0.06, wetness: HIGH_HALF, age: Bounds(0, 0.4)};
    Biome sump = {wall: base.concrete, floor: base.wetConcrete, ceiling: base.wetConcrete, stair: base.wetConcrete, nowhere: 0.25, well: 0.09, wetness: Bounds(0.67, 1), age: Bounds(0.4, 1)};
    Biome catacomb = {wall: base.limestone, floor: base.gravel, ceiling: base.limestone, light: base.sunlight, stair: base.limestone, nowhere: 0.3, wetness: Bounds(0, 0.67), age: Bounds(0.4, 1), darkness: HIGH_HALF};
    Biome hedge = {wall: base.oakLeaves, floor: base.grass, ceiling: base.oakLeaves, light: base.sunlight, stair: base.woodPlanks, nowhere: 0.1, wetness: Bounds(0, 0.67), age: Bounds(0.4, 1), darkness: LOW_HALF};
    level.biomes = Biomes.of(bunker, cellar, sump, catacomb, hedge);
    return level;
}

Level worksLevel(ref const BaseBlocks base) {
    Level level = {room: 3, kind: LevelKind.maze, area: WORKS_AREA};
    Biome boiler = {wall: base.firedBrick, floor: base.concrete, ceiling: base.concrete, light: base.sunlight, stair: base.firedBrick, nowhere: 0.15, well: 0.03, wetness: LOW_HALF};
    Biome pipeworks = {wall: base.glazedTile, floor: base.concrete, ceiling: base.plaster, light: base.lightPanel, stair: base.concrete, nowhere: 0.1, wetness: Bounds(0.5, 0.67)};
    Biome cistern = {wall: base.wetConcrete, floor: base.water, ceiling: base.wetConcrete, light: base.lightPanel, stair: base.wetConcrete, nowhere: 0.3, well: 0.09, wetness: Bounds(0.67, 1)};
    level.biomes = Biomes.of(boiler, pipeworks, cistern);
    return level;
}
