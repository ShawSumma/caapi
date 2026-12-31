module plugins.staircases.plugin;

import base.array : Array;
import common.worldgen.api : Declare;
import common.worldgen.site : Site;
import common.worldgen.world : Entered, World;
import plugins.earth.terrain : skyLook;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.session.plugin : GameContent;
import plugins.staircases.staircases : HALL_AREA, LOOP_AREA, MOBIUS_AREA, Materials, alwaysUp, alwaysUpRoute, mobius, mobiusRoute, threeDowns, threeDownsRoute;
import plugins.turtle.turtle : Turtle;

Materials staircaseMaterials(ref const GameContent game) {
    Materials made = {stone: game.base.limestone, tread: game.base.limeBrick, glass: game.base.glass, water: game.base.water, wire: game.blocks.thinWire, lever: game.blocks.lever, signalLamp: game.blocks.signalLamp, deck: game.base.woodPlanks};
    return made;
}

void addStaircaseAreas(ref Array!AreaKind kinds, AreaId escher) {
    AreaKind loop = {title: "Endless stairs", within: escher.around, room: LOOP_AREA};
    addArea(kinds, loop);
    AreaKind hall = {title: "Hall with 3 gravities", within: escher.around, room: HALL_AREA};
    addArea(kinds, hall);
    AreaKind mobius = {title: "Mobius walkway", within: escher.around, room: MOBIUS_AREA};
    addArea(kinds, mobius);
}

void addStaircaseScenes(ref Array!World scenes, const(Materials)* materials) {
    scenes.append(World("alwaysup", "Endless stairs", &rig!(alwaysUp, alwaysUpRoute), materials));
    scenes.append(World("threedowns", "Hall with 3 gravities", &rig!(threeDowns, threeDownsRoute), materials));
    scenes.append(World("mobius", "Mobius walkway", &rig!(mobius, mobiusRoute), materials));
}

void rig(alias build, alias route)(const(Declare)* declare, Site site, const(Entered)* entered) {
    Turtle at = Turtle(&declare.api, site);
    build(at, *cast(const(Materials)*) entered.state);
    route(at);
    declare.worldLook(declare, skyLook());
}
