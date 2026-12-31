module plugins.arbor.plugin;

import base.array : Array;
import common.worldgen.greattree : GreatTree, Limbs;
import common.worldgen.grounds : GroundRooms, MemoKind;
import common.worldgen.world : World;
import plugins.arbor.arbor : Arbor, DECK_AREA, KeptPlans, Materials, STAIR_AREA, treeRoom, world;
import plugins.canopy.plan : Canopy;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.earth.blocks : BaseBlocks;
import plugins.grounds.tags : TREE;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.pharmacology.blocks : LabBlocks;

GreatTree greatTree(ref const BaseBlocks base) {
    GreatTree tree;
    tree.wood = base.oakLog;
    tree.leaves = base.oakLeaves;
    tree.girth = 4;
    tree.flare = 4;
    tree.flareHeight = 4;
    tree.uneven = 0.18;
    tree.splits = 0.12;
    Limbs root = {count: 7, around: 51.4, angle: 110, spread: 10, length: 5.5, width: 0.75, tip: 0.33, wander: 10, elevation: -90, steer: 5};
    tree.roots.add(root);
    tree.limbs.add(Limbs.init);
    Limbs first = {count: 10, angle: 72, spread: 14, length: 0.5, shorter: 0.5, width: 0.5, tip: 0.4, wander: 5, elevation: 8, steer: 3};
    tree.limbs.add(first);
    Limbs second = {count: 5, from: 0.3, angle: 45, spread: 10, length: 0.6, shorter: 0.5, width: 0.6, tip: 0.4, wander: 8, elevation: 15, steer: 4};
    tree.limbs.add(second);
    Limbs third = {count: 4, from: 0.2, angle: 50, spread: 10, length: 0.6, shorter: 0.5, width: 0.6, tip: 0.5, wander: 12, elevation: 20, steer: 5, tipLeaves: 4};
    tree.limbs.add(third);
    Limbs last = {count: 3, from: 0.2, angle: 55, spread: 10, length: 0.65, shorter: 0.5, width: 0.6, tip: 0.6, wander: 15, elevation: 25, steer: 5, leafFrom: 0.4, twigLeaves: 3.2, tipLeaves: 4};
    tree.limbs.add(last);
    return tree;
}

Arbor arborFrom(ref const BaseBlocks base, ref const LabBlocks labs, const(Canopy)* canopy, ref const ConnectorMaterials connector) {
    Materials materials = {step: base.sprucePlanks, deck: base.woodPlanks, post: base.spruceLog, lawn: base.grass, bench: labs.bench, vine: base.hangvine, creeper: base.willowLeaves};
    return Arbor(materials, greatTree(base), canopy, connector);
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
    return GroundRooms(TREE, &treeRoom, MemoKind.of!KeptPlans, arbor);
}
