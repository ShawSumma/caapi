module plugins.escher.plugin;

import base.array : Array;
import common.material : Material, Materials;
import common.worldgen.api : Declare;
import common.worldgen.grounds : GroundKind, HorosphereForm;
import common.worldgen.site : Site, SitePart;
import common.worldgen.world : Entered, World;
import plugins.chests.storage : Find;
import plugins.connector.rainbow : RainbowBlocks;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.items : Item, itemOf;
import plugins.earth.blocks : BaseBlocks, solid;
import plugins.escher.escher : ARRIVAL, BOX_AREA, CEILING_CELLS, ESCHER, Escher, ROOM_AREA, Root, Stonework, edge, escherLook;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent, PlaceGroups;
import plugins.turtle.turtle : Turtle, upright;

struct EscherBlocks {
    Material balconyChest;
}

EscherBlocks layEscherBlocks(ref Materials materials) {
    return EscherBlocks(materials.solid("chest", 0x8a8478, 0.08f));
}

void addEscher(ref Facts known, ref const GameContent game, ref const EscherBlocks blocks, Item plumb) {
    with (known.of(blocks.balconyChest)) {
        facts.set(Fact.container);
        icon = Icon.storage;
        rests = game.blocks.chest;
    }
    known.stocks(blocks.balconyChest, 2,
        Find(game.wares.lens, 3, 3),
        Find(itemOf(game.base.steel), 3, 2),
        Find(plumb, 1, 2),
        Find(itemOf(game.blocks.spool), 1, 1));
}

Escher escherFrom(ref const BaseBlocks base, ref const EscherBlocks blocks, ref const RainbowBlocks rainbow) {
    Escher made;
    made.materials.bands = rainbow.bands;
    made.materials.chest = blocks.balconyChest;
    made.materials.light = base.lightPanel;
    made.materials.walk = base.diorite;
    made.materials.tube = base.glass;
    made.materials.tread = base.sandstone;
    made.materials.beam = base.limestone;
    made.materials.water = base.water;
    made.materials.soil = base.silt;
    made.materials.wood = base.birchLog;
    made.materials.leaves = base.willowLeaves;
    made.materials.stoneworks.add(Stonework(base.limestone, base.diorite, base.diorite, base.sandstone));
    made.materials.stoneworks.add(Stonework(base.marble, base.limestone, base.andesite, base.slate));
    made.materials.stoneworks.add(Stonework(base.plaster, base.dolomite, base.granite, base.andesite));
    made.materials.stoneworks.add(Stonework(base.andesite, base.plaster, base.limestone, base.marble));
    made.materials.stoneworks.add(Stonework(base.dolomite, base.andesite, base.diorite, base.granite));
    return made;
}

AreaId addEscherAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    AreaKind escher = {title: "Escher", listed: places.rooms.listed, ground: ESCHER, sight: ESCHER};
    AreaId whole = addArea(kinds, escher);
    AreaKind hall = {title: "Escher hall", within: whole.around, room: ROOM_AREA};
    addArea(kinds, hall);
    AreaKind hanging = {title: "Hanging hall", within: whole.around, room: BOX_AREA};
    addArea(kinds, hanging);
    return whole;
}

World escherWorld(const(Escher)* escher) {
    return World("escher", "Escher", &world, escher);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    Turtle at = Turtle(&declare.api, site);
    Root root = Root(at.probeHash(SitePart.vertex), cast(const(Escher)*) entered.state);
    GroundKind kind = {tag: ESCHER, form: HorosphereForm.solid};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, ESCHER);
    declare.worldLook(declare, escherLook());
    declare.tileEdges(declare, &edge, &root, Root.sizeof);
    declare.edgeCeiling(declare, CEILING_CELLS);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}
