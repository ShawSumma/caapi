module plugins.skies.plugin;

import base.array : Array;
import common.worldgen.greattree : GreatTree, LimbMade, Limbs;
import common.worldgen.grounds : HorosphereForm, RisingKind;
import common.worldgen.tags : KindTag;
import common.worldgen.world : World;
import plugins.connector.flight : footSpread;
import plugins.connector.plugin : between, sharing;
import plugins.connector.settings : Bridge, ConnectorMaterials = Materials, Ground, Style;
import plugins.earth.blocks : BaseBlocks;
import plugins.grounds.tags : WILD;
import plugins.map.areas : AreaKind, addArea;
import plugins.session.plugin : PlaceGroups;
import plugins.skies.garden : GARDEN, GARDEN_ABOVE, GARDEN_BELOW, GARDEN_HEIGHTS, garden, gardenLook;
import plugins.skies.skies : Biome, Palette, RISING_SHARE, Skies, foot, risenTile, world;
import plugins.skies.terraces : TERRACES, TERRACES_ABOVE, TERRACES_BELOW, TERRACES_HEIGHTS, terraces, terracesLook;
import plugins.skies.trellis : TRELLIS, TRELLIS_ABOVE, TRELLIS_BELOW, TRELLIS_HEIGHTS, trellis, trellisLook;

alias Plants = typeof(Biome.plants);

void connectSkies(ref ConnectorMaterials connector) {
    connector.grounds.add(Ground(TERRACES, 0, Bridge.built));
    connector.grounds.add(Ground(GARDEN, 0, Bridge.built));
    connector.grounds.add(Ground(TRELLIS, 0, Bridge.built));
    connector.pairs.add(between(WILD, TERRACES).sharing(Style.straight, 45).sharing(Style.hall, 40).sharing(Style.rainbow, 15));
    connector.pairs.add(between(WILD, GARDEN).sharing(Style.straight, 20).sharing(Style.hall, 70).sharing(Style.rainbow, 10));
    connector.pairs.add(between(WILD, TRELLIS).sharing(Style.straight, 55).sharing(Style.hall, 30).sharing(Style.rainbow, 15));
}

void skiesFrom(ref Skies into, ref const BaseBlocks base, ref const ConnectorMaterials connector) {
    into.connector = connector;
    into.materials.water = base.water;
    into.materials.terraces.add(Palette(base.marble, base.dolomite, base.limestone, base.sunlight));
    into.materials.terraces.add(Palette(base.sandstone, base.ferricSandstone, base.limestone, base.sunlight));
    into.materials.terraces.add(Palette(base.slate, base.diorite, base.marble, base.lightPanel));
    into.materials.garden.add(Biome(base.slate, base.snow, base.gravel, base.diorite, base.andesite, base.lightPanel, Plants.of(base.moss, base.moss, base.ice), bareSpruce(base)));
    into.materials.garden.add(Biome(base.basalt, base.mudGrass, base.sandyLoam, base.marble, base.olivine, base.lightPanel, Plants.of(base.fern, base.fern, base.moss, base.rockglow), capTree(base)));
    into.materials.garden.add(Biome(base.limestone, base.lushGrass, base.sandyLoam, base.marble, base.dolomite, base.sunlight, Plants.of(base.flower, base.flower, base.petals, base.fern), blossomTree(base)));
    into.materials.garden.add(Biome(base.sandstone, base.ferricSand, base.sand, base.basalt, base.ferricSandstone, base.sunlight, Plants.of(base.thornbush, base.thornbush, base.cactus), thornTree(base)));
    into.materials.trellis.add(Palette(base.glass, base.woodPlanks, base.birchLog, base.sunlight));
    into.materials.trellis.add(Palette(base.glass, base.sprucePlanks, base.oakLog, base.lightPanel));
}

GreatTree bareSpruce(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.spruceLog, leaves: base.snow, leastTrunk: 7, mostTrunk: 11, girth: 0.9};
    Limbs crown = {tip: 0.6, wander: 6, elevation: 85, steer: 2};
    Limbs boughs = {count: 7, from: 0.35, angle: 60, spread: 12, length: 0.4, shorter: 0.5, width: 0.7, tip: 0.7, wander: 9, elevation: 35, steer: 4};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree capTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.mushroomStem, leaves: base.mushroomCap, leastTrunk: 5, mostTrunk: 9, girth: 1.1};
    Limbs crown = {tip: 0.7, tipLeaves: 2.4};
    Limbs gills = {count: 7, from: 1, around: 51.4, angle: 98, length: 0.45, width: 1.8, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(gills);
    return tree;
}

GreatTree blossomTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.cherryLog, leaves: base.cherryLeaves, leastTrunk: 7, mostTrunk: 10, girth: 1, uneven: 0.2};
    Limbs crown = {tip: 0.7, wander: 9, elevation: 82, steer: 3, tipLeaves: 2.4};
    Limbs boughs = {count: 6, from: 0.6, angle: 64, spread: 10, length: 0.45, shorter: 0.3, width: 0.7, tip: 0.7, tipLeaves: 2.2};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree thornTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.acaciaLog, leaves: base.acaciaLeaves, leastTrunk: 6, mostTrunk: 9, girth: 1, uneven: 0.15};
    Limbs crown = {tip: 0.7, wander: 7, elevation: 80, steer: 2};
    Limbs boughs = {count: 5, from: 0.75, angle: 50, spread: 8, length: 0.55, width: 0.7, tip: 0.6, twigLeaves: 1, tipLeaves: 1.9};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

void addSkyArea(ref Array!AreaKind kinds, ref const PlaceGroups places, string title, KindTag ground) {
    AreaKind kind = {title: title, listed: places.higher.listed, ground: ground, sight: ground};
    addArea(kinds, kind);
}

void addSkiesAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    addSkyArea(kinds, places, "Terraces", TERRACES);
    addSkyArea(kinds, places, "Sculpture garden", GARDEN);
    addSkyArea(kinds, places, "Trellis", TRELLIS);
}

void addSkiesWorlds(ref Array!World worlds, const(Skies)* skies) {
    worlds.append(World("terraces", "Terraces", &world!(terraces, TERRACES, terracesLook), skies));
    worlds.append(World("garden", "Sculpture garden", &world!(garden, GARDEN, gardenLook), skies));
    worlds.append(World("trellis", "Trellis", &world!(trellis, TRELLIS, trellisLook), skies));
}

void addSkiesKinds(ref Array!RisingKind kinds, const(Skies)* skies) {
    RisingKind terraced = {share: RISING_SHARE, form: HorosphereForm.solid, tag: TERRACES, tile: &risenTile!terraces, look: terracesLook(), cellsAbove: TERRACES_ABOVE, cellsBelow: TERRACES_BELOW, foot: &foot, heights: TERRACES_HEIGHTS, footSpread: footSpread(), state: skies};
    kinds.append(terraced);
    RisingKind gardened = {share: RISING_SHARE, form: HorosphereForm.solid, tag: GARDEN, tile: &risenTile!garden, look: gardenLook(), cellsAbove: GARDEN_ABOVE, cellsBelow: GARDEN_BELOW, foot: &foot, heights: GARDEN_HEIGHTS, footSpread: footSpread(), state: skies};
    kinds.append(gardened);
    RisingKind trellised = {share: RISING_SHARE, form: HorosphereForm.solid, tag: TRELLIS, tile: &risenTile!trellis, look: trellisLook(), cellsAbove: TRELLIS_ABOVE, cellsBelow: TRELLIS_BELOW, foot: &foot, heights: TRELLIS_HEIGHTS, footSpread: footSpread(), state: skies};
    kinds.append(trellised);
}
