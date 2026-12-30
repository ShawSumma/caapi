module plugins.tower.plugin;

import common.worldgen.world : World;
import plugins.box.box : Palettes;
import plugins.tower.tower : world;

World towerScene(const(Palettes)* palettes) {
    return World("tower", "Tower", &world, palettes);
}
