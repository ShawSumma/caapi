module plugins.grounds.plugin;

import base.array : Array;
import plugins.grounds.tags : BACKROOMS, CITY, GREAT_TREE_AREA, TREE, TREETOP_AREA, WILD;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.session.plugin : PlaceGroups;

struct GroundAreas {
    AreaId wild;
    AreaId city;
    AreaId backrooms;
    AreaId greatTree;
    AreaId treeCrown;
}

GroundAreas addGroundAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    GroundAreas areas;
    AreaKind wild = {title: "Earth", listed: places.higher.listed, ground: WILD, sight: WILD};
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
