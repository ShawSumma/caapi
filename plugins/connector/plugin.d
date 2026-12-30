module plugins.connector.plugin;

import common.worldgen.greattree : GreatTree, Limbs;
import common.worldgen.tags : KindTag;
import plugins.base.blocks : BaseBlocks;
import plugins.connector.rainbow : RainbowBlocks;
import plugins.connector.settings : Bridge, Dress, Ground, Materials, Pair, Palette, Sea, Style;
import plugins.grounds.tags : BACKROOMS, CITY, WILD;
import plugins.library.tags : LIBRARY;

GreatTree stairTree(ref const BaseBlocks base) {
    GreatTree tree;
    tree.wood = base.oakLog;
    tree.leaves = base.oakLeaves;
    tree.girth = 5.5;
    tree.uneven = 0.2;
    Limbs root = {count: 6, around: 60, angle: 105, spread: 12, length: 1.8, width: 0.34, tip: 0.5, wander: 10, elevation: -90, steer: 9};
    tree.roots.add(root);
    tree.limbs.add(Limbs.init);
    Limbs limb = {angle: 62, spread: 16, length: 0.5, shorter: 0.35, width: 0.36, tip: 0.5, wander: 6, elevation: 20, steer: 4};
    tree.limbs.add(limb);
    Limbs twig = {count: 3, from: 0.5, angle: 45, spread: 10, length: 0.45, width: 0.6, tip: 0.7, twigLeaves: 2, tipLeaves: 3.2};
    tree.limbs.add(twig);
    return tree;
}

Pair between(KindTag lower, KindTag upper) {
    return Pair(lower, upper);
}

Pair sharing(Pair pair, Style style, uint share) {
    Pair shared_ = pair;
    shared_.shares[style] = share;
    return shared_;
}

Pair indoors(KindTag lower, KindTag upper) {
    return between(lower, upper).sharing(Style.tower, 40).sharing(Style.paired, 60);
}

Materials connectorMaterials(ref const BaseBlocks base, ref const RainbowBlocks rainbow, double waterLevel) {
    Materials made;
    made.rainbow = Palette(base.glass, base.glass, base.glass);
    made.bands = rainbow.bandsWith(base);
    made.landing = base.concrete;
    made.window = base.glass;
    made.light = base.lightPanel;
    made.knot = base.spruceLog;
    made.tree = stairTree(base);
    made.rock = base.andesite;
    made.sea = Sea(waterLevel);
    made.palettes.add(Palette(base.limeBrick, base.limestone, base.limestone));
    made.palettes.add(Palette(base.ferricSandstone, base.limeBrick, base.sandstone));
    made.palettes.add(Palette(base.limestone, base.steel, base.concrete));
    made.palettes.add(Palette(base.firedBrick, base.limeBrick, base.concrete));
    made.hidden = Palette(base.mistStone, base.mistLight, base.mistStone);
    made.trunk = Palette(base.oakLog, base.oakLeaves, base.woodPlanks);
    made.stairwell = Palette(base.plaster, base.lightPanel, base.concrete);
    made.shelves = Palette(base.sprucePlanks, base.dyedCarpet, base.woodPlanks);
    made.grounds.add(Ground(WILD, 0, Bridge.built, Dress.trunk));
    made.pairs.add(between(WILD, WILD).sharing(Style.straight, 70).sharing(Style.hall, 10).sharing(Style.rainbow, 20));
    made.pairs.add(between(WILD, CITY).sharing(Style.spiral, 35).sharing(Style.hall, 35).sharing(Style.tower, 10).sharing(Style.paired, 20));
    made.pairs.add(indoors(WILD, BACKROOMS));
    made.pairs.add(indoors(WILD, LIBRARY));
    made.pairs.add(between(CITY, WILD).sharing(Style.spiral, 40).sharing(Style.hall, 30).sharing(Style.tower, 10).sharing(Style.paired, 20));
    made.pairs.add(between(CITY, CITY).sharing(Style.spiral, 33).sharing(Style.hall, 37).sharing(Style.tower, 15).sharing(Style.paired, 15));
    made.pairs.add(indoors(CITY, BACKROOMS));
    made.pairs.add(indoors(CITY, LIBRARY));
    made.pairs.add(indoors(BACKROOMS, WILD));
    made.pairs.add(indoors(BACKROOMS, CITY));
    made.pairs.add(indoors(BACKROOMS, BACKROOMS));
    made.pairs.add(indoors(BACKROOMS, LIBRARY));
    made.pairs.add(indoors(LIBRARY, WILD));
    made.pairs.add(indoors(LIBRARY, CITY));
    made.pairs.add(indoors(LIBRARY, BACKROOMS));
    made.pairs.add(indoors(LIBRARY, LIBRARY));
    return made;
}
