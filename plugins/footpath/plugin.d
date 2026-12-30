module plugins.footpath.plugin;

import common.worldgen.world : World;
import plugins.footpath.footpath : Trail, world;

World footpathScene(const(Trail)* trail) {
    return World("footpath", "Footpath", &world, trail);
}
