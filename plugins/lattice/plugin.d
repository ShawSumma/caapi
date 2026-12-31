module plugins.lattice.plugin;

import base.array : Array;
import common.worldgen.api : Api, Declare;
import common.worldgen.grounds : GroundKind, HorosphereForm, MemoKind, VoidWorld;
import common.worldgen.site : Site, SitePart, Spot;
import common.worldgen.tags : RoomTag;
import common.worldgen.world : Entered, World;
import plugins.earth.blocks : BaseBlocks;
import plugins.lattice.lattice : edge, latticeLook, regional;
import plugins.lattice.regions : Memo;
import plugins.lattice.tags : GARDENS_AREA, GROVE_AREA, ISLANDS_AREA, LATTICE, MAZE, OPEN_AREA, REGIONS, ROCKS_AREA, WAYS_AREA, WORKS_AREA;
import plugins.lattice.weave : Lattice, Materials, Region, Root, Weave;
import plugins.map.areas : AreaKind, Occurrence, addArea;
import plugins.session.plugin : PlaceGroups;
import plugins.turtle.turtle : Lie, Pass, Turtle, upright;
import plugins.worlds.tags : HANGING_WAYS, UPPER_VOID;

immutable Spot SPAWN = Spot(19, 2, -3);

alias Weaves = typeof(Region.weaves);
alias Tufts = typeof(Region.wayTufts);

void world(const(Declare)* declare, Site at, const(Entered)* entered) {
    Turtle root = Turtle(&declare.api, at);
    const(Lattice)* tables = cast(const(Lattice)*) entered.state;
    Root lattice = Root(root.probeHash(SitePart.vertex), tables);
    GroundKind kind = {tag: LATTICE, form: HorosphereForm.bare};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, LATTICE);
    declare.invertGravity(declare);
    declare.loadRadius(declare, tables.tuning.loadRadius);
    declare.worldLook(declare, latticeLook());
    declare.tileEdges(declare, &edge, &lattice, Root.sizeof);
    upright(root).entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

World latticeWorld(const(Lattice)* lattice) {
    return World("lattice", "Lattice", &world, lattice);
}

void voidOf(Pass pass)(const(Api)* api, Site edge, double near, double far, double abyss, ulong ground, const(void)* state, void* memo) {
    regional(Turtle(api, edge), Lie(near, far), abyss, ground, cast(const(Lattice)*) state, cast(Memo*) memo, pass);
}

VoidWorld regionsVoid(const(Lattice)* lattice) {
    return VoidWorld(REGIONS, &voidOf!(Pass.paint), &voidOf!(Pass.lamps), MemoKind.of!Memo, lattice);
}

void addVoidPlace(ref Array!AreaKind kinds, ref const PlaceGroups places, string title, RoomTag room) {
    AreaKind kind = {title: title, listed: places.void_.listed, room: room, near: UPPER_VOID};
    addArea(kinds, kind);
}

void addLatticeAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    AreaKind maze = {title: "Hanging maze", listed: places.buried.listed, ground: MAZE, sight: MAZE};
    addArea(kinds, maze);
    AreaKind lattice = {title: "Lattice", under: LATTICE, occurs: Occurrence.scene};
    addArea(kinds, lattice);
    addVoidPlace(kinds, places, "Girders", WORKS_AREA);
    addVoidPlace(kinds, places, "Hanging gardens", GARDENS_AREA);
    addVoidPlace(kinds, places, "White trees", GROVE_AREA);
    addVoidPlace(kinds, places, "Floating islands", ISLANDS_AREA);
    addVoidPlace(kinds, places, "Floating rocks", ROCKS_AREA);
    addVoidPlace(kinds, places, "Open void", OPEN_AREA);
    AreaKind ways = {title: "Hanging ways", listed: places.void_.listed, room: WAYS_AREA, sight: HANGING_WAYS};
    addArea(kinds, ways);
}

void latticeFrom(ref Lattice into, ref const BaseBlocks base) {
    latticeMaterials(into.materials, base);
    into.regions.kinds.add(worksRegion(base));
    into.regions.kinds.add(gardensRegion(base));
    into.regions.kinds.add(groveRegion(base));
    into.regions.kinds.add(islandsRegion(base));
    into.regions.kinds.add(rocksRegion(base));
    into.regions.kinds.add(openRegion(base));
    into.regions.between = openRegion(base);
    into.regions.world = frameRegion(base);
}

void latticeMaterials(ref Materials into, ref const BaseBlocks base) {
    into.pole = base.diorite;
    into.girder = base.concrete;
    into.joint = base.basalt;
    into.step = base.woodPlanks;
    into.lantern = base.lightPanel;
    into.leaves = base.oakLeaves;
    into.hut = base.woodPlanks;
    into.roof = base.ferricSandstone;
    into.floors = typeof(into.floors).of(base.woodPlanks, base.marble, base.firedBrick);
    into.island = base.andesite;
    into.turf = base.grass;
    into.soil = base.dirt;
    into.bridge = base.woodPlanks;
    into.boulder = base.granite;
    into.dusts = typeof(into.dusts).of(base.regolith, base.dustyRegolith, base.ferricRegolith);
    into.growth = base.rockglow;
    into.manyhead = base.manyhead;
    into.manyheadBud = base.manyheadBud;
    into.vine = base.hangvine;
    into.fruit = base.hangfruit;
    into.tie = base.spruceLog;
    into.wayLamp = base.sunlight;
    into.ring = base.ringLamp;
    into.bead = base.beadLamp;
    into.limb = base.marble;
    into.star = base.lightPanel;
    into.beacon = base.sunlight;
    into.mazePath = base.gravel;
    into.hedge = base.oakLeaves;
    into.root = base.spruceLog;
}

Weave plainWeave() {
    Weave weave = {stairOdds: 0.5};
    return weave;
}

Region worksRegion(ref const BaseBlocks base) {
    Weave heavy = {beam: 2, platformOdds: 0.06, stairOdds: 0.1};
    Region region = {weight: 0.24, lanternOdds: 0.5, treeOdds: 0.05, hutOdds: 0.25, area: WORKS_AREA, wayFloor: base.diorite, wayLanding: 5.5, wayTurf: base.coarseGrass, waySoil: base.sandyLoam, wayRock: base.shale, wayGlow: base.beadLamp, wayHang: base.spruceLog, wayBloom: base.beadLamp};
    region.weaves = Weaves.of(plainWeave(), heavy);
    region.wayTufts = Tufts.of(base.thornbush, base.moss);
    return region;
}

Region gardensRegion(ref const BaseBlocks base) {
    Weave sparse = {keep: 0.55, platformOdds: 0.2, stairOdds: 0.3};
    Weave ruined = {broken: 0.4, keep: 0.8, platformOdds: 0.05};
    Region region = {weight: 0.18, treeOdds: 0.6, hutOdds: 0.1, strandOdds: 0.9, area: GARDENS_AREA, wayFloor: base.sandstone, wayWidth: 6, wayTurf: base.lushGrass, waySoil: base.dirt, wayRock: base.clayLoam, wayGlow: base.beadLamp, wayHang: base.hangvine, wayBloom: base.hangfruit};
    region.weaves = Weaves.of(sparse, ruined);
    region.wayTufts = Tufts.of(base.fern, base.flower, base.fern);
    return region;
}

Region groveRegion(ref const BaseBlocks base) {
    Region region = {weight: 0.18, limbOdds: 1, longLimbOdds: 0.02, ringOdds: 0.3, area: GROVE_AREA, wayFloor: base.dolomite, wayTurf: base.moss, waySoil: base.silt, wayRock: base.marble, wayGlow: base.ringLamp, wayHang: base.willowLeaves, wayBloom: base.ringLamp};
    region.wayTufts = Tufts.of(base.petals, base.flower);
    return region;
}

Region islandsRegion(ref const BaseBlocks base) {
    Region region = {weight: 0.16, islandOdds: 0.3, starOdds: 0.15, twinOdds: 0.5, star: base.beadLamp, area: ISLANDS_AREA, wayFloor: base.limestone, wayWidth: 5.5, wayTurf: base.grass, waySoil: base.dirt, wayRock: base.andesite, wayGlow: base.sunlight, wayHang: base.hangvine, wayBloom: base.hangfruit};
    region.wayTufts = Tufts.of(base.flower, base.fern, base.flower);
    return region;
}

Region rocksRegion(ref const BaseBlocks base) {
    Region region = {weight: 0.16, boulderOdds: 0.6, growthOdds: 0.7, manyheadOdds: 0.5, clusterOdds: 0.05, area: ROCKS_AREA, wayFloor: base.slate, wayTurf: base.caveGrass, waySoil: base.clayLoam, wayRock: base.granite, wayGlow: base.rockglow, wayHang: base.moss, wayBloom: base.rockglow};
    region.wayTufts = Tufts.of(base.moss, base.manyhead);
    return region;
}

Region openRegion(ref const BaseBlocks base) {
    Region region = {weight: 0.08, poleOdds: 0.01, area: OPEN_AREA, wayFloor: base.limeBrick, wayWidth: 4.5, wayTurf: base.dryGrass, waySoil: base.siltyLoam, wayRock: base.slate, wayGlow: base.manyheadBud, wayHang: base.manyhead, wayBloom: base.manyheadBud};
    region.wayTufts = Tufts.of(base.moss, base.thornbush);
    return region;
}

Region frameRegion(ref const BaseBlocks base) {
    Region region = {lanternOdds: 0.4, treeOdds: 0.3, hutOdds: 0.2, strandOdds: 0.5, ringOdds: 0.2, beadOdds: 0.15, wayFloor: base.woodPlanks, wayTurf: base.grass, waySoil: base.dirt, wayRock: base.andesite, wayGlow: base.sunlight, wayHang: base.hangvine, wayBloom: base.hangfruit};
    region.weaves = Weaves.of(plainWeave());
    return region;
}
