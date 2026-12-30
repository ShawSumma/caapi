module plugins.bastion.plugin;

import common.worldgen.world : World;
import plugins.bastion.bastion : world;
import plugins.box.box : Palettes;

World bastionScene(const(Palettes)* palettes) {
    return World("bastion", "Bastion", &world, palettes);
}
