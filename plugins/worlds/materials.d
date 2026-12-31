module plugins.worlds.materials;

import common.material : Material;
import plugins.earth.blocks : BaseBlocks;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.session.plugin : GameContent;
import plugins.worlds.blocks : WorldsBlocks;
import plugins.worlds.finds : FindsMaterials;
import plugins.worlds.ruins : RuinMaterials, RuinStone;
import plugins.worlds.templedesign : TempleMaterials, TempleStone;
import plugins.worlds.towers : TowerMake, TowerMaterials;
import plugins.worlds.tuning : Fixtures;

Fixtures fixturesFrom(ref const GameContent game, Material ladder, ref const WorldsBlocks blocks) {
    Fixtures made = {watchLamp: blocks.watchLamp, trail: blocks.packedDirt, cairn: game.base.andesite, ladder: ladder, mazeChest: game.blocks.chest, collatingDesk: game.blocks.collatingDesk, counter: &blocks.counter, counterNotice: blocks.counterNotice};
    return made;
}

FindsMaterials findsFrom(ref const GameContent game, ref const LabBlocks labs, Material ladder, ref const WorldsBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    FindsMaterials made;
    made.wall = base.concrete;
    made.floor = base.slate;
    made.lamp = base.lightPanel;
    made.sieve = game.blocks.sieve;
    made.pamphlet = game.blocks.pamphlet;
    made.labWall = base.plaster;
    made.pane = base.glass;
    made.lab = labs.lab;
    made.catalog = labs.bookFinder;
    made.crystal = blocks.crystal;
    made.spool = game.blocks.spool;
    made.madeGround = blocks.packedDirt;
    made.ladder = ladder;
    made.chest = game.blocks.chest;
    made.bunk = base.dyedCarpet;
    made.crate = base.woodPlanks;
    made.water = base.water;
    made.press = labs.press;
    return made;
}

TowerMaterials towersFrom(ref const GameContent game, ref const WorldsBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    TowerMaterials made;
    made.makes.add(TowerMake(base.limestone, base.andesite, base.woodPlanks, base.slate));
    made.makes.add(TowerMake(base.andesite, base.limestone, base.sprucePlanks, base.clay));
    made.makes.add(TowerMake(base.sandstone, base.dolomite, base.woodPlanks, base.clay));
    made.water = base.water;
    made.chest = game.blocks.chest;
    made.lamp = blocks.watchLamp;
    return made;
}

RuinMaterials ruinsFrom(ref const BaseBlocks base, ref const WorldsBlocks blocks) {
    RuinMaterials made;
    made.stones.add(RuinStone(base.limestone, base.andesite));
    made.stones.add(RuinStone(base.dolomite, base.slate));
    made.stones.add(RuinStone(base.sandstone, base.limestone));
    made.plinth = base.slate;
    made.crystal = blocks.crystal;
    return made;
}

TempleMaterials templesFrom(ref const GameContent game, ref const WorldsBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    TempleMaterials made;
    made.stones.add(TempleStone(base.marble, base.marble));
    made.stones.add(TempleStone(base.limestone, base.clay));
    made.stones.add(TempleStone(base.dolomite, base.clay));
    made.frieze = base.slate;
    made.iron = blocks.aurum;
    made.altar = blocks.altar;
    made.offering = game.blocks.chest;
    made.flame = blocks.templeFlame;
    return made;
}
