module plugins.pharmacology.blocks;

import base.flags : Flags;
import common.material : Material, Materials, Trait;
import plugins.earth.blocks : PLAIN, lit, solid;

struct LabBlocks {
    Material tap;
    Material collector;
    Material bench;
    Material bookFinder;
    Material press;
    Material lab;
    Material column;
    Material drip;
    Material dripOpen;
    Material mistLens;
    Material tideLens;
    Material emberLens;
}

LabBlocks layLabBlocks(ref Materials made) {
    enum Flags!Trait LENS = Flags!Trait.of(Trait.seeThrough);
    LabBlocks blocks;
    blocks.tap = made.solid("tap", 0xb08a54, 0.05f);
    blocks.collector = made.solid("air collector", 0xaaafbe, 0.04f);
    blocks.bench = made.solid("breeding bench", 0x966e50, 0.08f);
    blocks.bookFinder = made.solid("book finder", 0x784632, 0.06f);
    blocks.press = made.solid("extract press", 0x826446, 0.08f);
    blocks.lab = made.solid("lab", 0xcdd7dc, 0.03f);
    blocks.column = made.solid("column", 0xb8c4a0, 0.03f);
    blocks.drip = made.solid("drip", 0x7a8c9a, 0.04f);
    blocks.dripOpen = made.lit("drip", 0x9ad2e6);
    blocks.mistLens = made.solid("mist lens", 0xd8e0ea, 0.02f, PLAIN, LENS);
    blocks.tideLens = made.solid("tide lens", 0x8fd0c8, 0.02f, PLAIN, LENS);
    blocks.emberLens = made.solid("ember lens", 0xe0a08a, 0.02f, PLAIN, LENS);
    return blocks;
}
