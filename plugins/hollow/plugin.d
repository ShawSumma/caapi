module plugins.hollow.plugin;

import common.material : Material, Materials;
import common.worldgen.world : World;
import plugins.chests.storage : Find;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.items : itemOf;
import plugins.earth.blocks : BaseBlocks, solid;
import plugins.hollow.hollow : Hedge, Hollow, world;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;

struct HollowBlocks {
    Material gardenChest;
}

HollowBlocks layHollowBlocks(ref Materials materials) {
    return HollowBlocks(materials.solid("garden chest", 0x8a6a3c, 0.08f));
}

void addHollow(ref Facts known, ref const GameContent game, ref const HollowBlocks blocks) {
    with (known.of(blocks.gardenChest)) {
        facts.set(Fact.container);
        icon = Icon.storage;
        about = "A chest from the middle of a hedge garden. There is something inside the first time you open it.";
    }
    known.stocks(blocks.gardenChest, 3,
        Find(itemOf(game.base.glass), 6, 3),
        Find(game.wares.copperBar, 3, 2),
        Find(game.wares.ironBar, 2, 1),
        Find(itemOf(game.base.sunlight), 2, 1));
}

void hollowFrom(ref Hollow into, ref const BaseBlocks base, ref const HollowBlocks blocks) {
    with (into.materials) {
        floor = base.gravel;
        stone = base.marble;
        light = base.sunlight;
        water = base.water;
        flower = base.flower;
        chest = blocks.gardenChest;
        hedges = typeof(hedges).of(
            Hedge(base.oakLeaves, base.berries),
            Hedge(base.birchLeaves, base.petals),
            Hedge(base.spruceLeaves, base.mushroomCap),
            Hedge(base.cherryLeaves, base.flower),
            Hedge(base.mapleLeaves, base.petals),
            Hedge(base.willowLeaves, base.berries),
            Hedge(base.jungleLeaves, base.mushroomCap),
            Hedge(base.acaciaLeaves, base.flower));
    }
}

World hollowScene(const(Hollow)* hollow) {
    return World("hollow", "Hollow", &world, hollow);
}
