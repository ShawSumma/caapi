module plugins.arbor.plugin;

import base.array : Array;
import common.worldgen.greattree : GreatTree, Limbs;
import common.worldgen.grounds : GroundRooms, MemoKind;
import common.worldgen.world : World;
import plugins.arbor.arbor : Arbor, DECK_AREA, Materials, STAIR_AREA, treeRoom, world;
import plugins.canopy.plan : Canopy;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.earth.blocks : BaseBlocks;
import plugins.grounds.tags : TREE;
import plugins.map.areas : AreaId, AreaKind, addArea;

GreatTree greatTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, girth: 4, flare: 4, flareHeight: 4};
    Limbs root = {count: 7, around: 51.4, angle: 110, spread: 10, length: 2.6, width: 0.75, tip: 0.33, wander: 10, elevation: -90, steer: 5};
    tree.roots.add(root);
    return tree;
}

Arbor arborFrom(ref const BaseBlocks base, const(Canopy)* canopy, ref const ConnectorMaterials connector) {
    return Arbor(Materials(base.sprucePlanks, base.grass), greatTree(base), canopy, connector);
}

void addArborAreas(ref Array!AreaKind kinds, AreaId greatTreeArea) {
    AreaKind deck = {title: "Tree deck", within: greatTreeArea.around, room: DECK_AREA, near: TREE};
    addArea(kinds, deck);
    AreaKind stairs = {title: "Tree stairs", within: greatTreeArea.around, room: STAIR_AREA, near: TREE};
    addArea(kinds, stairs);
}

World arborScene(const(Arbor)* arbor) {
    return World("great-tree", "Great tree", &world, arbor);
}

GroundRooms arborRooms(const(Arbor)* arbor) {
    return GroundRooms(TREE, null, MemoKind.init, arbor, &treeRoom);
}
