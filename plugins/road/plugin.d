module plugins.road.plugin;

import common.worldgen.world : World;
import plugins.earth.blocks : BaseBlocks;
import plugins.road.road : Materials, world;

Materials roadMaterials(ref const BaseBlocks base) {
    Materials materials = {surface: base.basalt, stripe: base.limeBrick, deck: base.firedBrick, parapet: base.concrete, masonry: base.firedBrick, ring: base.limestone};
    return materials;
}

World roadScene(const(Materials)* materials) {
    return World("road", "Road", &world, materials);
}
