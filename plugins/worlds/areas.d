module plugins.worlds.areas;

import base.array : Array;
import common.worldgen.tags : KindTag;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.session.plugin : PlaceGroups;
import plugins.worlds.tags : BOTTOM_ROCK, BOTTOM_ROCK_AREA, BUNKER, BUNKER_AREA, BURIED_LAB, CROWN_AREA, DEEP_VOID, GEODE, GEODE_AREA, LAB_AREA, MIDDLE_VOID, PALACE, PALACE_AREA, RUIN, RUIN_AREA, TEMPLE, TEMPLE_AREA, TOWER_RING, UPPER_VOID, WATCHTOWER, WATCHTOWER_AREA;

void addVoidArea(ref Array!AreaKind kinds, ref const PlaceGroups places, string title, KindTag layer) {
    AreaKind kind = {title: title, listed: places.void_.listed, under: layer, sight: layer};
    addArea(kinds, kind);
}

void addWorldsAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    addVoidArea(kinds, places, "Upper void", UPPER_VOID);
    addVoidArea(kinds, places, "Middle void", MIDDLE_VOID);
    addVoidArea(kinds, places, "Deep void", DEEP_VOID);
    AreaKind rock = {title: "Bottom rock", listed: places.void_.listed, room: BOTTOM_ROCK_AREA, sight: BOTTOM_ROCK};
    AreaId bottom = addArea(kinds, rock);
    AreaKind geode = {title: "Geode", listed: places.buried.listed, room: GEODE_AREA, sight: GEODE};
    addArea(kinds, geode);
    AreaKind bunker = {title: "Buried bunker", listed: places.buried.listed, room: BUNKER_AREA, sight: BUNKER};
    addArea(kinds, bunker);
    AreaKind lab = {title: "Buried lab", listed: places.buried.listed, room: LAB_AREA, sight: BURIED_LAB};
    addArea(kinds, lab);
    AreaKind ruin = {title: "Ruin", within: bottom.around, room: RUIN_AREA, sight: RUIN};
    addArea(kinds, ruin);
    AreaKind watchtower = {title: "Watchtower", listed: places.ground.listed, room: WATCHTOWER_AREA, sight: WATCHTOWER};
    addArea(kinds, watchtower);
    AreaKind ring = {title: "Ring of towers", listed: places.ground.listed, room: CROWN_AREA, sight: TOWER_RING};
    addArea(kinds, ring);
    AreaKind palace = {title: "Palace", listed: places.ground.listed, room: PALACE_AREA, sight: PALACE};
    addArea(kinds, palace);
    AreaKind temple = {title: "Temple", within: bottom.around, room: TEMPLE_AREA, sight: TEMPLE};
    addArea(kinds, temple);
}
