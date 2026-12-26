module plugins.crafting.crafting;

import core.stdc.math : ceilf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.finish : USUAL_MAKE;
import common.material : ByteColor, MATERIAL_KIND, MaterialSet, Materials, familyNamed, has, including;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import contract.tags : tagNamed;
import plugins.crafting.inventory : Inventory, Stack, Wears, isAmong;
import plugins.crafting.items : Item, ItemKind, Items, WARE_KIND, WareInfo, itemOfNode;

enum uint MOST_INGREDIENTS = 2;
enum uint MOST_OPTIONS = 32;
enum uint MOST_PLAN_DEPTH = 4;
enum uint MOST_MAKERS = 8;
enum uint SET_WORDS = 8;
enum uint BITS_PER_SET_WORD = 32;

struct Station {
    ubyte id;
}

struct Upgrade {
    ubyte id;
}

struct Insight {
    ubyte id;
}

enum Station HAND = Station(0);
enum string HAND_NAME = "crafting:hand";
enum string STATION_KIND = "station";
enum string UPGRADE_KIND = "upgrade";

struct IdSet {
    uint[SET_WORDS] words;

    bool has(uint id) const {
        return (words[id / BITS_PER_SET_WORD] & (1u << (id % BITS_PER_SET_WORD))) != 0;
    }

    void set(uint id) {
        words[id / BITS_PER_SET_WORD] |= 1u << (id % BITS_PER_SET_WORD);
    }

    void flip(uint id) {
        words[id / BITS_PER_SET_WORD] ^= 1u << (id % BITS_PER_SET_WORD);
    }
}

enum Product : ubyte {
    item,
    upgrade,
}

enum Trigger : ubyte {
    broke,
    worked,
    read,
    revealed,
    landed,
    confirmed,
}

struct Ingredient {
    const(Item)[] options;
    const(char)[] label;
    uint count;

    const(Item)[] accepted() const return {
        return options;
    }
}

struct Reward {
    Item item;
    Upgrade upgrade;
    Product product;
}

struct Recipe {
    Ingredient[MOST_INGREDIENTS] needs;
    Time time;
    const(char)[] name;
    Reward made;
    uint needed;
    uint yield;
    Station station;
    MaterialSet within;
    const(char)[] withinLabel;
}

struct StationInfo {
    const(char)[] name;
    Material block;
}

struct UpgradeInfo {
    const(char)[] name;
    const(char)[] title;
}

struct InsightRule {
    const(char)[] name;
    const(char)[] title;
    const(char)[] notice;
    const(Item)[] noticed;
    uint family;
    Station station;
    Trigger trigger;
    uint ground;
    Maybe!Reward earns;
}

struct Pending {
    uint first;
    uint count;
}

struct CraftingTables {
    Items items;
    Array!Recipe recipes;
    Array!Item pool;
    Array!StationInfo stations;
    Array!UpgradeInfo upgrades;
    Array!InsightRule insights;
}

Maybe!Station stationOf(ref const CraftingTables tables, Material material) {
    uint index = 1;
    while (index < tables.stations.length && tables.stations.ptr[index].block != material) {
        index += 1;
    }
    if (index < tables.stations.length) {
        return Maybe!Station.of(Station(cast(ubyte) index));
    } else {
        return Maybe!Station.init;
    }
}

ContentRef nodeRef(uint node) {
    return ContentRef(node, Holder.node);
}

ContentRef edgeRef(uint edge) {
    return ContentRef(edge, Holder.edge);
}

void buildCrafting(ref ContentGraph graph, ref const Materials materials, ref CraftingTables tables) {
    tables.items.materials = &materials;
    tables.items.graph = &graph;
    buildWares(graph, tables);
    buildStations(graph, tables);
    buildUpgrades(graph, tables);
    Array!Pending pending;
    buildInsights(graph, materials, tables, pending);
    buildRecipes(graph, tables, pending);
    settlePool(tables, pending);
    pending.release();
}

void buildWares(ref ContentGraph graph, ref CraftingTables tables) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, WARE_KIND)) {
            ContentRef at = nodeRef(cast(uint) node);
            ByteColor color = ByteColor(cast(ubyte) graph.number(at, "red"), cast(ubyte) graph.number(at, "green"), cast(ubyte) graph.number(at, "blue"));
            tables.items.wares.append(WareInfo(graph.nameOf(cast(uint) node), color));
        }
    }
}

void buildStations(ref ContentGraph graph, ref CraftingTables tables) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, STATION_KIND)) {
            if (tables.stations.length == HAND.id && graph.nameOf(cast(uint) node) != HAND_NAME) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(cast(uint) node);
                graph.report(record.owner, printed(buffer[], "defines the station '%.*s' before crafting defines the hand, so it must depend on crafting", cast(int) name.length, name.ptr));
            }
            MaybeIndex!uint block = targetOf(graph, cast(uint) node, "placed-as");
            Material placed = Material.none;
            if (block.exists) {
                placed = Material(cast(ubyte) graph.ordinalOf(block.value));
            }
            tables.stations.append(StationInfo(graph.nameOf(cast(uint) node), placed));
        }
    }
}

void buildUpgrades(ref ContentGraph graph, ref CraftingTables tables) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, UPGRADE_KIND)) {
            tables.upgrades.append(UpgradeInfo(graph.nameOf(cast(uint) node), graph.textAt(nodeRef(cast(uint) node), "title")));
        }
    }
}

Pending poolMembers(ref ContentGraph graph, ref CraftingTables tables, uint target) {
    uint first = cast(uint) tables.pool.length;
    Maybe!Item single = itemOfNode(graph, target);
    if (single.exists) {
        tables.pool.append(single.value);
    } else {
        foreach (edge; graph.edgesFrom(target)) {
            if (graph.isEdgeKind(edge, "member")) {
                Maybe!Item member = itemOfNode(graph, graph.edges.ptr[edge].to);
                if (member.exists) {
                    tables.pool.append(member.value);
                }
            }
        }
    }
    uint count = cast(uint) tables.pool.length - first;
    if (count > MOST_OPTIONS) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(target);
        graph.report(graph.nodes.ptr[target].owner, printed(buffer[], "'%.*s' accepts %u items, more than the %u a recipe can take", cast(int) name.length, name.ptr, count, MOST_OPTIONS));
        count = MOST_OPTIONS;
    }
    return Pending(first, count);
}

const(char)[] labelOf(ref const ContentGraph graph, uint target) {
    const(char)[] label = graph.textAt(nodeRef(target), "label");
    if (label is null) {
        return graph.nameOf(target);
    } else {
        return label;
    }
}

void buildInsights(ref ContentGraph graph, ref const Materials materials, ref CraftingTables tables, ref Array!Pending pending) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, "insight")) {
            ContentRef at = nodeRef(cast(uint) node);
            InsightRule rule = InsightRule(graph.nameOf(cast(uint) node), graph.textAt(at, "title"), graph.textAt(at, "notice"));
            MaybeIndex!uint station = targetOf(graph, cast(uint) node, "worked");
            MaybeIndex!uint noticed = targetOf(graph, cast(uint) node, "broken");
            MaybeIndex!uint read = targetOf(graph, cast(uint) node, "read");
            MaybeIndex!uint revealing = targetOf(graph, cast(uint) node, "revealed");
            MaybeIndex!uint confirming = targetOf(graph, cast(uint) node, "confirmed");
            Pending items = Pending(0, 0);
            if (station.exists) {
                rule.station = Station(cast(ubyte) graph.ordinalOf(station.value));
                rule.trigger = Trigger.worked;
            } else if (noticed.exists) {
                items = poolMembers(graph, tables, noticed.value);
                rule.trigger = Trigger.broke;
            } else if (read.exists) {
                items = poolMembers(graph, tables, read.value);
                rule.trigger = Trigger.read;
            } else if (revealing.exists) {
                rule.family = materials.familyNamed(graph.nameOf(revealing.value)).value;
                rule.trigger = Trigger.revealed;
            } else if (confirming.exists) {
                rule.family = materials.familyNamed(graph.nameOf(confirming.value)).value;
                rule.trigger = Trigger.confirmed;
            } else if (graph.textAt(at, "landed").length > 0) {
                rule.ground = tagNamed(graph.textAt(at, "landed"));
                rule.trigger = Trigger.landed;
            }
            MaybeIndex!uint earned = targetOf(graph, cast(uint) node, "earns");
            if (earned.exists) {
                rule.earns = Maybe!Reward.of(rewardOf(graph, earned.value));
            }
            pending.append(items);
            tables.insights.append(rule);
        }
    }
}

Reward rewardOf(ref ContentGraph graph, uint target) {
    if (graph.isKind(target, UPGRADE_KIND)) {
        return Reward(Item.init, Upgrade(cast(ubyte) graph.ordinalOf(target)), Product.upgrade);
    } else {
        return Reward(itemOfNode(graph, target).value, Upgrade.init, Product.item);
    }
}

void buildRecipes(ref ContentGraph graph, ref CraftingTables tables, ref Array!Pending pending) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, "recipe")) {
            buildRecipe(graph, tables, cast(uint) node, pending);
        }
    }
}

void buildRecipe(ref ContentGraph graph, ref CraftingTables tables, uint node, ref Array!Pending pending) {
    Recipe recipe;
    recipe.name = graph.nameOf(node);
    recipe.time = Time(cast(float) graph.number(nodeRef(node), "seconds"));
    recipe.station = HAND;
    foreach (edge; graph.edgesFrom(node)) {
        uint target = graph.edges.ptr[edge].to;
        if (graph.isEdgeKind(edge, "at")) {
            recipe.station = Station(cast(ubyte) graph.ordinalOf(target));
        } else if (graph.isEdgeKind(edge, "within") && graph.isKind(target, MATERIAL_KIND)) {
            recipe.within = recipe.within.including(Material(cast(ubyte) graph.ordinalOf(target)));
            recipe.withinLabel = labelOf(graph, target);
        } else if (graph.isEdgeKind(edge, "within")) {
            recipe.withinLabel = labelOf(graph, target);
            foreach (member; graph.edgesFrom(target)) {
                uint inside = graph.edges.ptr[member].to;
                if (graph.isEdgeKind(member, "member") && graph.isKind(inside, MATERIAL_KIND)) {
                    recipe.within = recipe.within.including(Material(cast(ubyte) graph.ordinalOf(inside)));
                }
            }
        } else if (graph.isEdgeKind(edge, "produces")) {
            recipe.made = rewardOf(graph, target);
            recipe.yield = cast(uint) graph.number(edgeRef(edge), "yield");
        } else if (graph.isEdgeKind(edge, "consumes")) {
            pending.append(poolMembers(graph, tables, target));
            recipe.needs[recipe.needed] = Ingredient(null, labelOf(graph, target), cast(uint) graph.number(edgeRef(edge), "count"));
            recipe.needed += 1;
        }
    }
    tables.recipes.append(recipe);
}

void settlePool(ref CraftingTables tables, ref Array!Pending pending) {
    size_t next = 0;
    foreach (ref rule; tables.insights.slice()) {
        Pending items = pending.ptr[next];
        rule.noticed = tables.pool.slice()[items.first .. items.first + items.count];
        next += 1;
    }
    foreach (ref recipe; tables.recipes.slice()) {
        foreach (ref need; recipe.needs[0 .. recipe.needed]) {
            Pending items = pending.ptr[next];
            need.options = tables.pool.slice()[items.first .. items.first + items.count];
            next += 1;
        }
    }
}

struct Taken {
    ushort[MOST_OPTIONS][MOST_INGREDIENTS] counts;
}

enum Step : ubyte {
    last,
    feeding,
}

struct Job {
    uint id;
    Inventory held;
}

Shortfall shortOf(ref const Inventory inventory, ref const Recipe recipe) {
    uint index = 0;
    while (index < recipe.needed && inventory.countAmong(recipe.needs[index].accepted) >= recipe.needs[index].count) {
        index += 1;
    }
    if (index < recipe.needed) {
        return Shortfall(recipe.needs[index].label, recipe.needs[index].count - inventory.countAmong(recipe.needs[index].accepted));
    } else {
        return Shortfall.init;
    }
}

bool canCraft(ref const Inventory inventory, ref const Recipe recipe) {
    return inventory.shortOf(recipe).count == 0;
}

bool isConsumedBy(Item item, ref const Recipe recipe) {
    uint need = 0;
    while (need < recipe.needed && !item.isAmong(recipe.needs[need].accepted)) {
        need += 1;
    }
    return need < recipe.needed;
}

Maybe!Taken takeIngredients(ref Inventory inventory, ref const Recipe recipe) {
    if (!inventory.canCraft(recipe)) {
        return Maybe!Taken.init;
    } else {
        Taken taken;
        foreach (need, ref ingredient; recipe.needs[0 .. recipe.needed]) {
            uint left = ingredient.count;
            foreach (option, item; ingredient.accepted) {
                uint spent = lowerOf(left, inventory.countAmong(ingredient.accepted[option .. option + 1]));
                inventory.spend(item, spent);
                taken.counts[need][option] = cast(ushort) spent;
                left -= spent;
            }
        }
        return Maybe!Taken.of(taken);
    }
}

Stack madeBy(ref const CraftingTables tables, ref const Recipe recipe, ref const Taken taken) {
    const(Materials)* materials = tables.items.materials;
    Stack made = Stack(recipe.made.item, recipe.yield);
    if (made.item.kind == ItemKind.block && materials.takesMake.has(made.item.block)) {
        foreach (need, ref ingredient; recipe.needs[0 .. recipe.needed]) {
            foreach (option, item; ingredient.accepted) {
                if (taken.counts[need][option] > 0 && item.kind == ItemKind.block && materials.makeOf[item.block.id] != USUAL_MAKE) {
                    made.finish.make = materials.makeOf[item.block.id];
                }
            }
        }
    }
    return made;
}

struct Shortfall {
    const(char)[] label;
    uint count;
}

Job jobFor(ref const CraftingTables tables, ref Inventory inventory, const(uint)[] plan, uint id) {
    Job job = Job(id);
    Inventory coming;
    foreach (step, index; plan) {
        const(Recipe)* recipe = &tables.recipes.ptr[index];
        foreach (ref need; recipe.needs[0 .. recipe.needed]) {
            uint made = lowerOf(need.count, coming.countAmong(need.accepted));
            coming.spendAmong(need.accepted, made);
            inventory.moveAmong(job.held, need.accepted, need.count - made, null);
        }
        if (step + 1 < plan.length) {
            coming.gain(Stack(recipe.made.item, recipe.yield), null);
        }
    }
    return job;
}

uint makersOf(ref const CraftingTables tables, Item item, ref uint[MOST_MAKERS] makers) {
    uint count = 0;
    foreach (index, ref recipe; tables.recipes.slice()) {
        if (count < MOST_MAKERS && recipe.made.product == Product.item && recipe.made.item == item) {
            uint at = count;
            while (at > 0 && tables.recipes.ptr[makers[at - 1]].yield < recipe.yield) {
                makers[at] = makers[at - 1];
                at -= 1;
            }
            makers[at] = cast(uint) index;
            count += 1;
        }
    }
    return count;
}

Shortfall planNeed(ref const CraftingTables tables, ref Inventory stock, Item item, Shortfall missing, ref Array!uint plan, uint depth, ref const IdSet usable, const(Wears)[] worn) {
    uint[MOST_MAKERS] makers;
    uint count = 0;
    if (depth < MOST_PLAN_DEPTH) {
        count = tables.makersOf(item, makers);
    }
    Shortfall reported = missing;
    uint reportedFrom = cast(uint) tables.recipes.length;
    uint index = 0;
    while (index < count && reported.count > 0) {
        uint maker = makers[index];
        if (usable.has(tables.recipes.ptr[maker].station.id)) {
            Inventory trial = stock;
            size_t mark = plan.length;
            uint batches = cast(uint) ceilf(cast(float) missing.count / tables.recipes.ptr[maker].yield);
            Shortfall inner = tables.planRecipe(trial, maker, batches, plan, depth + 1, usable, worn);
            if (inner.count == 0) {
                stock = trial;
                reported = Shortfall.init;
            } else {
                plan.length = mark;
                if (maker < reportedFrom) {
                    reported = inner;
                    reportedFrom = maker;
                }
            }
        }
        index += 1;
    }
    return reported;
}

Shortfall planRecipe(ref const CraftingTables tables, ref Inventory stock, uint recipe, uint times, ref Array!uint plan, uint depth, ref const IdSet usable, const(Wears)[] worn) {
    const(Recipe)* chosen = &tables.recipes.ptr[recipe];
    Shortfall missing;
    uint index = 0;
    while (index < chosen.needed && missing.count == 0) {
        const(Ingredient)* need =&chosen.needs[index];
        uint wanted = need.count * times;
        uint have = stock.countAmong(need.accepted);
        if (have < wanted) {
            missing = tables.planNeed(stock, need.options[0], Shortfall(need.label, wanted - have), plan, depth, usable, worn);
        }
        index += 1;
    }
    if (missing.count == 0) {
        foreach (ref need; chosen.needs[0 .. chosen.needed]) {
            stock.spendAmong(need.accepted, need.count * times);
        }
        foreach (_; 0 .. times) {
            plan.append(recipe);
        }
        if (chosen.made.product == Product.item) {
            stock.gain(Stack(chosen.made.item, chosen.yield * times), worn);
        }
    }
    return missing;
}
