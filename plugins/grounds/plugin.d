module plugins.grounds.plugin;

import base.array : Array;
import common.worldgen.greattree : GreatTree, Limbs;
import plugins.base.blocks : BaseBlocks;
import plugins.game.areas : AreaId, AreaKind, addArea;
import plugins.game.plugin : PlaceGroups;
import plugins.grounds.tags : BACKROOMS, CITY, GREAT_TREE_AREA, TREE, TREETOP_AREA, WILD;

struct GroundAreas {
    AreaId wild;
    AreaId city;
    AreaId backrooms;
    AreaId greatTree;
    AreaId treeCrown;
}

GreatTree greatTree(ref const BaseBlocks base) {
    GreatTree tree;
    tree.wood = base.oakLog;
    tree.leaves = base.oakLeaves;
    tree.girth = 4;
    tree.flare = 4;
    tree.flareHeight = 4;
    tree.uneven = 0.18;
    tree.endless = 0.5;
    tree.splits = 0.12;
    Limbs root = {count: 7, around: 51.4, angle: 110, spread: 10, length: 5.5, width: 0.75, tip: 0.33, wander: 10, elevation: -90, steer: 5};
    tree.roots.add(root);
    tree.limbs.add(Limbs.init);
    Limbs first = {count: 4, angle: 65, spread: 25, length: 0.5, shorter: 0.5, width: 0.6, tip: 0.35, wander: 5, elevation: 8, steer: 3};
    tree.limbs.add(first);
    Limbs second = {count: 6, from: 0.3, angle: 45, spread: 10, length: 0.55, shorter: 0.5, width: 0.6, tip: 0.4, wander: 8, elevation: 15, steer: 4};
    tree.limbs.add(second);
    Limbs third = {count: 5, from: 0.2, angle: 50, spread: 10, length: 0.6, shorter: 0.5, width: 0.6, tip: 0.5, wander: 12, elevation: 20, steer: 5, tipLeaves: 4.25};
    tree.limbs.add(third);
    Limbs last = {count: 4, from: 0.2, angle: 55, spread: 10, length: 0.65, shorter: 0.5, width: 0.6, tip: 0.6, wander: 15, elevation: 25, steer: 5, leafFrom: 0.4, twigLeaves: 3.5, tipLeaves: 4.25};
    tree.limbs.add(last);
    return tree;
}

GroundAreas addGroundAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    GroundAreas areas;
    AreaKind wild = {title: "Wilderness", listed: places.higher.listed, ground: WILD, sight: WILD};
    areas.wild = addArea(kinds, wild);
    AreaKind city = {title: "City", listed: places.city.listed, ground: CITY, sight: CITY};
    areas.city = addArea(kinds, city);
    AreaKind backrooms = {title: "Backrooms", listed: places.rooms.listed, ground: BACKROOMS, sight: BACKROOMS};
    areas.backrooms = addArea(kinds, backrooms);
    AreaKind tree = {title: "Great tree", listed: places.ground.listed, room: GREAT_TREE_AREA, sight: TREE};
    areas.greatTree = addArea(kinds, tree);
    AreaKind crown = {title: "Treetop", within: areas.greatTree.around, room: TREETOP_AREA};
    areas.treeCrown = addArea(kinds, crown);
    return areas;
}
