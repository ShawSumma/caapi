module plugins.worlds.blocks;

import base.flags : Flags;
import common.material : Material, Materials, Trait;
import plugins.base.blocks : PLAIN, lit, solid;

struct WorldsBlocks {
    Material watchLamp;
    Material crystal;
    Material cuttingWheel;
    Material altar;
    Material templeFlame;
    Material packedDirt;
    Material aurum;
}

WorldsBlocks layWorldsBlocks(ref Materials materials) {
    WorldsBlocks blocks;
    blocks.watchLamp = materials.lit("watch lamp", 0xffbc60);
    blocks.crystal = materials.solid("crystal", 0xbe78eb, 0, PLAIN, Flags!Trait.of(Trait.glows, Trait.faceted));
    blocks.cuttingWheel = materials.solid("cutting wheel", 0x7a4650, 0.06f);
    blocks.altar = materials.solid("altar", 0xe2d3ae, 0.05f);
    blocks.templeFlame = materials.lit("temple flame", 0xffd9a6);
    blocks.packedDirt = materials.solid("packed dirt", 0x866043, 0.12f);
    blocks.aurum = materials.solid("aurum",0x6c6a68, 0.12f);
    return blocks;
}
