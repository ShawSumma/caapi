module plugins.arbor.plugin;

import base.array : Array;
import common.worldgen.grounds : GroundRooms, HorosphereForm, RisingKind;
import common.worldgen.world : World;
import plugins.arbor.arbor : ARBOR, Arbor, DECK_AREA, KeptPlans, Materials, ROOT_SHARE, STAIR_AREA, tile, treeRoom, world;
import plugins.base.blocks : BaseBlocks;
import plugins.game.areas : AreaId, AreaKind, addArea;
import plugins.grounds.plugin : greatTree;
import plugins.grounds.tags : TREE;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.tree.tree : TREE_HEIGHTS;

Arbor arborFrom(ref const BaseBlocks base, ref const LabBlocks labs) {
    Materials materials = {step: base.sprucePlanks, deck: base.woodPlanks, post: base.spruceLog, lantern: base.lightPanel, lawn: base.grass, bench: labs.bench, vine: base.willowLeaves, ladder: base.hangvine, hut: base.birchPlanks, roof: base.ferricSandstone};
    return Arbor(materials, greatTree(base));
}

void addArborAreas(ref Array!AreaKind kinds, AreaId greatTreeArea) {
    AreaKind deck = {title: "Tree deck", within: greatTreeArea.around, room: DECK_AREA, near: ARBOR};
    addArea(kinds, deck);
    AreaKind stairs = {title: "Tree stairs", within: greatTreeArea.around, room: STAIR_AREA, sight: ARBOR};
    addArea(kinds, stairs);
}

World arborScene(const(Arbor)* arbor) {
    return World("arbor", "Arbor", &world, arbor);
}

RisingKind arborKind(const(Arbor)* arbor) {
    RisingKind rising = {share: ROOT_SHARE, form: HorosphereForm.upright, tag: ARBOR, tile: &tile, heights: TREE_HEIGHTS, state: arbor};
    return rising;
}

void addArborRooms(ref Array!GroundRooms rooms, const(Arbor)* arbor) {
    rooms.append(GroundRooms(TREE, &treeRoom, KeptPlans.sizeof, arbor));
    rooms.append(GroundRooms(ARBOR, &treeRoom, KeptPlans.sizeof, arbor));
}
