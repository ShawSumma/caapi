module plugins.worlds.blocks;

import base.flags : Flags;
import common.material : ByteColor, Material, Materials, Substance, Trait;
import plugins.circuits.standing : StandingCircuit, layStanding;
import plugins.crafting.blocks : GameBlocks, SIGN_COLOR, SIGN_INK;
import plugins.earth.blocks : PLAIN, lit, solid;

enum string COUNTER_SOURCE = import("plugins/circuits/sources/counter.circuit");

struct WorldsBlocks {
    Material watchLamp;
    Material crystal;
    Material cuttingWheel;
    Material altar;
    Material templeFlame;
    Material packedDirt;
    Material aurum;
    StandingCircuit counter;
    Material counterNotice;
}

WorldsBlocks layWorldsBlocks(ref Materials materials, ref const GameBlocks game) {
    WorldsBlocks blocks;
    blocks.watchLamp = materials.lit("watch lamp", 0xffbc60);
    blocks.crystal = materials.solid("crystal", 0xbe78eb, 0, PLAIN, Flags!Trait.of(Trait.glows, Trait.faceted));
    blocks.cuttingWheel = materials.solid("cutting wheel", 0x7a4650, 0.06f);
    blocks.altar = materials.solid("altar", 0xe2d3ae, 0.05f);
    blocks.templeFlame = materials.lit("temple flame", 0xffd9a6);
    blocks.packedDirt = materials.solid("packed dirt", 0x866043, 0.12f);
    blocks.aurum = materials.solid("aurum",0x6c6a68, 0.12f);
    blocks.counter = layStanding(materials, game, COUNTER_SOURCE);
    Substance notice = {title: "sign", lettering: "COUNTS WHILE ON", ink: ByteColor.hex(SIGN_INK), color: ByteColor.hex(SIGN_COLOR), grain: 0.06f, traits: Flags!Trait.of(Trait.glows)};
    blocks.counterNotice = materials.add(notice);
    return blocks;
}
