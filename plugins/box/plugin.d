module plugins.box.plugin;

import common.material : Material;
import plugins.box.box : Palette, Palettes;
import plugins.earth.blocks : BaseBlocks;

Palettes boxPalettes(ref const BaseBlocks base, Material bench) {
    Palettes made;
    made.palettes.add(Palette(base.concrete, base.concrete, base.slate));
    made.palettes.add(Palette(base.limeBrick, base.firedBrick, base.basalt));
    made.palettes.add(Palette(base.sandstone, base.woodPlanks, base.sprucePlanks));
    made.palettes.add(Palette(base.firedBrick, base.concrete, base.marble));
    made.timber = Palette(base.sprucePlanks, base.woodPlanks, base.spruceLog);
    made.bench = bench;
    made.lamp = base.sunlight;
    return made;
}
