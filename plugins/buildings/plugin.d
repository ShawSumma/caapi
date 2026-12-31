module plugins.buildings.plugin;

import common.finish : Finish, UNDYED, USUAL_MAKE;
import common.material : ByteColor, Material, Materials, Substance, Trait, tinted;
import base.flags : Flags;
import plugins.buildings.building : BuildingMaterials = Materials, Form, Palette, Shop, Traits;
import plugins.crafting.crafting : CraftingTables, Making;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.goods : made;
import plugins.earth.blocks : BaseBlocks;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;

enum uint AWNING_DYES = 2;

struct BuildingBlocks {
    Material awning;
    Material[AWNING_DYES] dyedAwnings;
}

struct BuildingTypes {
    Traits brownstone;
    Traits civic;
    Traits deco;
    Traits glass;
    Traits modern;
    Traits rowhouse;
    Traits tenement;
    Traits warehouse;
}

struct Buildings {
    BuildingBlocks blocks;
    BuildingMaterials materials;
    BuildingTypes types;
}

Material addAwning(ref Materials materials, ubyte dye) {
    Finish finish = Finish(USUAL_MAKE, dye);
    Substance given = {title: "awning", color: materials.tinted(ByteColor.hex(0xe6d6b0), finish), grain: 0.05f, traits: Flags!Trait.of(Trait.takesDye)};
    Material awning = materials.add(given);
    materials.laid.ptr[awning.id] = finish;
    return awning;
}

BuildingBlocks layBuildingBlocks(ref Materials materials, ref const BaseBlocks base) {
    BuildingBlocks blocks;
    blocks.awning = materials.addAwning(UNDYED);
    foreach (index, pigment; [base.berries, base.moss]) {
        blocks.dyedAwnings[index] = materials.addAwning(materials.dyeOf.ptr[pigment.id]);
    }
    return blocks;
}

void describeAwning(ref Facts known, Material material) {
    with (known.of(material)) {
        breakSeconds = 0.4f;
        icon = Icon.stone;
        facts.set(Fact.snips);
        about = "Cloth that keeps the rain off a shop window.";
    }
}

void addBuildings(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const BuildingBlocks blocks) {
    known.describeAwning(blocks.awning);
    foreach (awning; blocks.dyedAwnings) {
        known.describeAwning(awning);
        known.of(awning).rests = blocks.awning;
    }
    craft.addRecipe(Making(game.stations.workbench, 1, made(game.base.carpet)), craft.need(blocks.awning, 3));
    craft.addRecipe(Making(game.stations.workbench, 1, made(game.base.wallpaper), 3), craft.need(blocks.awning, 3), craft.need(game.base.plaster));
    craft.addRecipe(Making(game.stations.workbench, 1, made(blocks.awning), 3), craft.need(game.base.carpet), craft.need(game.base.woodPlanks));
}

Buildings buildingsFrom(ref const BaseBlocks base, BuildingBlocks blocks) {
    Buildings buildings;
    buildings.blocks = blocks;
    buildings.materials = buildingMaterials(base, blocks);
    buildings.types = buildingTypes(base);
    return buildings;
}

BuildingMaterials buildingMaterials(ref const BaseBlocks base, BuildingBlocks blocks) {
    BuildingMaterials materials;
    materials.window = base.glass;
    materials.pad = base.concrete;
    materials.marking = base.limeBrick;
    materials.tankLeg = base.steel;
    materials.tank = base.woodPlanks;
    materials.lawn = base.grass;
    materials.leaves = base.oakLeaves;
    materials.trunk = base.oakLog;
    materials.lamp = base.lightPanel;
    materials.escape = base.steel;
    materials.desk = base.woodPlanks;
    materials.shops.add(Shop(base.woodPlanks, base.oakLeaves, base.mushroomCap, blocks.dyedAwnings[1]));
    materials.shops.add(Shop(base.birchPlanks, base.petals, base.flowerStem, blocks.dyedAwnings[1]));
    materials.shops.add(Shop(base.woodPlanks, base.ferricSandstone, base.slate, blocks.dyedAwnings[0]));
    materials.shops.add(Shop(base.marble, base.clay, base.limeBrick, blocks.dyedAwnings[0]));
    materials.shops.add(Shop(base.sprucePlanks, base.gravel, base.slate, blocks.awning));
    materials.shops.add(Shop(base.cherryPlanks, base.dyedCarpet, base.carpet, blocks.dyedAwnings[0]));
    materials.shops.add(Shop(base.maplePlanks, base.maplePlanks, base.plaster, blocks.awning));
    materials.shops.add(Shop(base.plaster, base.ice, base.limeBrick, blocks.dyedAwnings[1]));
    return materials;
}

Traits traitsOf(Form form, int fewestStories, int mostStories, int story, Material roof, const(Palette)[] palettes...) {
    Traits traits;
    traits.form = form;
    traits.storiesAbove = fewestStories;
    traits.storiesBelow = mostStories;
    traits.story = story;
    traits.roof = roof;
    foreach (palette; palettes) {
        traits.palettes.add(palette);
    }
    return traits;
}

Traits sharing(Traits traits, uint halvesPercent, uint quartersPercent, uint yardPercent) {
    Traits shared_ = traits;
    shared_.halvesPercent = halvesPercent;
    shared_.quartersPercent = quartersPercent;
    shared_.yardPercent = yardPercent;
    return shared_;
}

Palette plain(Material wall, Material trim, Material floor) {
    return Palette(wall, trim, floor);
}

Palette roofed(Material wall, Material trim, Material floor, Material roof) {
    return Palette(wall, trim, floor, Material.none, roof);
}

Palette banded(Material wall, Material trim, Material floor, Material band) {
    return Palette(wall, trim, floor, band);
}

BuildingTypes buildingTypes(ref const BaseBlocks base) {
    BuildingTypes types;
    types.brownstone = traitsOf(Form.brownstone, 3, 5, 5, base.slate,
        plain(base.ferricSandstone, base.sandstone, base.woodPlanks),
        plain(base.ferricSandstone, base.limestone, base.woodPlanks),
        plain(base.shale, base.limestone, base.woodPlanks),
        plain(base.clay, base.sandstone, base.woodPlanks),
        plain(base.sprucePlanks, base.diorite, base.woodPlanks)).sharing(45, 25, 10);
    types.civic = traitsOf(Form.civic, 2, 4, 6, base.slate,
        roofed(base.marble, base.limestone, base.marble, base.slate),
        roofed(base.limestone, base.marble, base.marble, base.andesite),
        roofed(base.sandstone, base.limestone, base.woodPlanks, base.clay),
        roofed(base.granite, base.marble, base.marble, base.slate));
    types.deco = traitsOf(Form.deco, 10, 27, 5, base.slate,
        plain(base.limestone, base.granite, base.concrete),
        plain(base.sandstone, base.marble, base.concrete),
        plain(base.limeBrick, base.slate, base.concrete),
        plain(base.diorite, base.granite, base.concrete),
        plain(base.dolomite, base.slate, base.concrete));
    types.glass = traitsOf(Form.glass, 9, 30, 5, base.concrete,
        banded(base.glass, base.steel, base.concrete, base.concrete),
        banded(base.glass, base.basalt, base.concrete, base.slate),
        banded(base.glass, base.steel, base.marble, base.steel),
        banded(base.glass, base.gabbro, base.concrete, base.gabbro));
    types.modern = traitsOf(Form.modern, 5, 16, 5, base.concrete,
        plain(base.concrete, base.basalt, base.concrete),
        plain(base.limeBrick, base.glass, base.marble),
        plain(base.diorite, base.slate, base.concrete),
        plain(base.gabbro, base.glass, base.concrete)).sharing(15, 0, 20);
    types.rowhouse = traitsOf(Form.rowhouse, 2, 3, 5, base.woodPlanks,
        roofed(base.limeBrick, base.sprucePlanks, base.woodPlanks, base.slate),
        roofed(base.woodPlanks, base.limeBrick, base.woodPlanks, base.ferricSandstone),
        roofed(base.birchPlanks, base.sprucePlanks, base.woodPlanks, base.shale),
        roofed(base.sandstone, base.clay, base.woodPlanks, base.clay),
        roofed(base.limestone, base.firedBrick, base.woodPlanks, base.slate)).sharing(15, 70, 5);
    types.tenement = traitsOf(Form.tenement, 3, 7, 5, base.basalt,
        plain(base.firedBrick, base.limeBrick, base.woodPlanks),
        plain(base.limeBrick, base.firedBrick, base.woodPlanks),
        plain(base.ferricSandstone, base.limeBrick, base.woodPlanks),
        plain(base.clay, base.limestone, base.woodPlanks),
        plain(base.andesite, base.sandstone, base.woodPlanks)).sharing(45, 10, 10);
    types.warehouse = traitsOf(Form.warehouse, 2, 4, 6, base.basalt,
        plain(base.ferricSandstone, base.firedBrick, base.concrete),
        plain(base.firedBrick, base.limestone, base.concrete),
        plain(base.concrete, base.firedBrick, base.concrete),
        plain(base.clay, base.basalt, base.woodPlanks)).sharing(25, 0, 25);
    return types;
}
