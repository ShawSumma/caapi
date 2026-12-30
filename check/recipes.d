module check.recipes;

import check.script : Script;
import common.worldgen.tags : KindTag;
import plugins.crafting.crafting : Insight, InsightRule, Recipe, Station, Trigger, isConsumedBy;
import plugins.crafting.inventory : isAmong;
import plugins.crafting.items : Item, itemOf;

enum double MINING_SLACK_SECONDS = 0.2;

uint recipeOf(ref const Script world, Item made, Item used) {
    const(Recipe)[] recipes = world.game.crafting.recipes.slice();
    uint index = 0;
    while (index < recipes.length && !(recipes[index].made.item == made && used.isConsumedBy(recipes[index]))) {
        index += 1;
    }
    assert(index < recipes.length);
    return index;
}

ref const(Recipe) recipeAt(ref const Script world, uint recipe) {
    return world.game.crafting.recipes.ptr[recipe];
}

double secondsOf(ref const Script world, uint recipe) {
    return recipeAt(world, recipe).time.value;
}

uint planksRecipe(ref const Script world) {
    return recipeOf(world, itemOf(world.base.woodPlanks), itemOf(world.base.oakLog));
}

uint workbenchRecipe(ref const Script world) {
    return recipeOf(world, itemOf(world.blocks.workbench), itemOf(world.base.woodPlanks));
}

uint woodenPickaxeRecipe(ref const Script world) {
    return recipeOf(world, world.wares.woodenPickaxe, itemOf(world.base.woodPlanks));
}

uint spoolRecipe(ref const Script world) {
    return recipeOf(world, itemOf(world.blocks.spool), itemOf(world.base.woodPlanks));
}

uint gliderRecipe(ref const Script world) {
    return recipeOf(world, world.wares.glider, itemOf(world.base.carpet));
}

Item kickFrame(ref const Script world) {
    return recipeAt(world, gliderRecipe(world)).needs[0].options[0];
}

Insight insightWorking(ref const Script world, Station station) {
    const(InsightRule)[] insights = world.game.crafting.insights.slice();
    uint index = 0;
    while (index < insights.length && !(insights[index].trigger == Trigger.worked && insights[index].station == station)) {
        index += 1;
    }
    assert(index < insights.length);
    return Insight(cast(ubyte) index);
}

Insight insightLanding(ref const Script world, KindTag ground) {
    const(InsightRule)[] insights = world.game.crafting.insights.slice();
    uint index = 0;
    while (index < insights.length && !(insights[index].trigger == Trigger.landed && insights[index].ground == ground)) {
        index += 1;
    }
    assert(index < insights.length);
    return Insight(cast(ubyte) index);
}

Insight insightConfirming(ref const Script world, uint family) {
    const(InsightRule)[] insights = world.game.crafting.insights.slice();
    uint index = 0;
    while (index < insights.length && !(insights[index].trigger == Trigger.confirmed && insights[index].family == family)) {
        index += 1;
    }
    assert(index < insights.length);
    return Insight(cast(ubyte) index);
}

Insight insightBreaking(ref const Script world, Item broken) {
    return insightNoticing(world, Trigger.broke, broken);
}

Insight insightReading(ref const Script world, Item read) {
    return insightNoticing(world, Trigger.read, read);
}

Insight insightNoticing(ref const Script world, Trigger trigger, Item noticed) {
    const(InsightRule)[] insights = world.game.crafting.insights.slice();
    uint index = 0;
    while (index < insights.length && !(insights[index].trigger == trigger && noticed.isAmong(insights[index].noticed))) {
        index += 1;
    }
    assert(index < insights.length);
    return Insight(cast(ubyte) index);
}
