module plugins.fixtures.plugin;

import common.worldgen.world : World;
import plugins.box.box : Palettes;
import plugins.buildings.plugin : Buildings;
import plugins.fixtures.fixtures : hamlet, showcase;

World showcaseScene(const(Buildings)* buildings) {
    return World("showcase", "Buildings", &showcase, buildings);
}

World hamletScene(const(Palettes)* palettes) {
    return World("hamlet", "Hamlet", &hamlet, palettes);
}
