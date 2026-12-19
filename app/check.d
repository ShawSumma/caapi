module app.check;

import base.flags : Bits;
import base.numbers : higherOf;
import base.stdio : FILE, fprintf;
import common.material : MaterialSet, has, including, isEmpty, materialCount;
import common.perception : Sense, isLens;
import common.worldgen.palette : palette;
import plugins.api.api : Material;
import plugins.crafting.crafting : HAND, IdSet, Product, Station, Trigger, insights, recipes, stations;
import plugins.crafting.inventory : Wears, wearsOf;
import plugins.crafting.items : Item, ItemKind, contentNameOf, itemCount, itemOf, wareCount, wareItem;
import plugins.game.game : tierOf;
import plugins.game.mining : miningTiers, unbreakable;
import plugins.game.pipes : Conveys, conveysOf;
import plugins.game.ranging : baselineOf;
import plugins.game.roles : altarBlocks, beaconBlock, chiselItem, clockworkItem, gliderItem, motionStripItem, spoolEditorBlock, votiveItem;
import plugins.game.signals : isSignalBlock, restingForm;
import plugins.game.storage : isContainer;
import plugins.pharmacology.assay : reagentTests;
import plugins.pharmacology.breeding : isLiving;
import plugins.pharmacology.drives : drives;
import plugins.pharmacology.grounds : Mark, keyedInsights, markingGrounds;
import plugins.pharmacology.machines : benchBlock, catalogBlock, collectorBlock;
import plugins.pharmacology.synthesis : SynthesisRule, actsOnCompounds, doseRoutes, syntheses;
import plugins.tilt.tilt : plumbItem;

enum uint LEAST_BLOCK_USES = 2;
enum uint LEAST_WARE_USES = 1;
enum uint LIVING_USES = 2;

MaterialSet terrainMaterials() {
    MaterialSet laid;
    foreach (rule; palette.cover.slice()) {
        laid = laid.including(rule.material);
    }
    foreach (rule; palette.soil.slice()) {
        laid = laid.including(rule.material);
    }
    foreach (rule; palette.fluids.slice()) {
        laid = laid.including(rule.material);
    }
    foreach (rule; palette.plants.slice()) {
        laid = laid.including(rule.material);
    }
    foreach (ref band; palette.rocks) {
        foreach (ref wetness; band) {
            foreach (rock; wetness) {
                laid = laid.including(rock);
            }
        }
    }
    foreach (ore; palette.ores.slice()) {
        laid = laid.including(ore);
    }
    foreach (ref tree; palette.trees.slice()) {
        laid = laid.including(tree.wood).including(tree.leaves).including(tree.heart);
    }
    return laid.including(palette.flatFill);
}

struct Reach {
    Bits items;
    Bits recipes;
    Bits worked;
    MaterialSet sources;
    IdSet known;
    uint tier;

    static Reach make(MaterialSet sources) {
        Reach reach;
        reach.items.cover(itemCount());
        reach.recipes.cover(.recipes().length);
        reach.worked.cover(stations().length);
        reach.sources = sources;
        return reach;
    }

    bool hasStation(Station station) const {
        return station == HAND || items.has(itemOf(stations()[station.id].block).id);
    }

    bool hasAny(const(Item)[] options) const {
        uint index = 0;
        while (index < options.length && !items.has(options[index].id)) {
            index += 1;
        }
        return index < options.length;
    }

    bool isPlaced(const(Item)[] options) const {
        uint index = 0;
        while (index < options.length && !(options[index].kind == ItemKind.block && sources.has(options[index].block))) {
            index += 1;
        }
        return index < options.length;
    }

    bool canMake(uint recipe) const {
        uint need = 0;
        while (need < .recipes()[recipe].needed && hasAny(.recipes()[recipe].needs[need].accepted)) {
            need += 1;
        }
        return hasStation(.recipes()[recipe].station) && isFound(.recipes()[recipe].within) && need == .recipes()[recipe].needed;
    }

    bool isFound(MaterialSet within) const {
        uint id = 1;
        while (id < materialCount() && !(within.has(Material(cast(ubyte) id)) && sources.has(Material(cast(ubyte) id)))) {
            id += 1;
        }
        return within.isEmpty || id < materialCount();
    }

    uint gather() {
        uint opened = 0;
        foreach (id; 1 .. materialCount()) {
            Material material = Material(cast(ubyte) id);
            if (sources.has(material) && !unbreakable.has(material) && miningTiers.ptr[id] <= tier && !items.has(id)) {
                items.set(id);
                opened += 1;
            }
        }
        return opened;
    }

    bool canWork(ref const SynthesisRule rule) const {
        return hasStation(rule.station) && (rule.reagent.kind == ItemKind.nothing || items.has(rule.reagent.id));
    }

    bool canFinish() const {
        size_t index = 0;
        while (index < syntheses().length && !(actsOnCompounds(syntheses()[index]) && canWork(syntheses()[index]))) {
            index += 1;
        }
        return index < syntheses().length;
    }

    bool canKey(uint insight) const {
        return isKeyed(insight) && isMarkGiven(Mark.grown) && isMarkGiven(Mark.oxidised) && canFinish();
    }

    uint notice() {
        uint opened = 0;
        foreach (index, ref rule; insights()) {
            if (!known.has(cast(uint) index) && (canKey(cast(uint) index) || (rule.trigger == Trigger.broke && hasAny(rule.noticed)) || (rule.trigger == Trigger.worked && worked.has(rule.station.id)) || (rule.trigger == Trigger.read && isPlaced(rule.noticed)) || (rule.trigger == Trigger.revealed && isDriven(rule.family)) || (rule.trigger == Trigger.confirmed && isDriven(rule.family)) || rule.trigger == Trigger.landed)) {
                known.set(cast(uint) index);
                opened += 1;
            }
        }
        return opened;
    }

    uint widen() {
        uint opened = gather() + notice();
        foreach (index, ref recipe; .recipes()) {
            if (!recipes.has(index) && canMake(cast(uint) index)) {
                recipes.set(index);
                worked.set(recipe.station.id);
                opened += 1;
                if (recipe.made.product == Product.item) {
                    items.set(recipe.made.item.id);
                    tier = higherOf(tier, tierOf(recipe.made.item));
                }
            }
        }
        return opened;
    }

    void settle() {
        uint opened = widen();
        while (opened > 0) {
            opened = widen();
        }
    }

    void release() {
        items.release();
        recipes.release();
        worked.release();
    }
}

bool isKeyed(uint insight) {
    size_t index = 0;
    while (index < keyedInsights.length && keyedInsights.ptr[index].id != insight) {
        index += 1;
    }
    return index < keyedInsights.length;
}

bool isMarkGiven(Mark mark) {
    size_t index = 0;
    while (index < markingGrounds.length && !markingGrounds.ptr[index].gives.has(mark)) {
        index += 1;
    }
    return index < markingGrounds.length;
}

bool isDriven(uint family) {
    uint index = 0;
    while (index < drives.length && drives.ptr[index].sense != Sense.ofFamily(family)) {
        index += 1;
    }
    return index < drives.length;
}

uint usesOf(Item item) {
    uint uses = 0;
    foreach (ref recipe; recipes()) {
        uint need = 0;
        while (need < recipe.needed && !item.isAmong(recipe.needs[need].accepted)) {
            need += 1;
        }
        if (need < recipe.needed || (item.kind == ItemKind.block && recipe.within.has(item.block))) {
            uses += 1;
        }
    }
    foreach (ref rule; syntheses()) {
        if (rule.reagent == item) {
            uses += 1;
        }
    }
    foreach (ref test; reagentTests()) {
        if (test.reagent == item) {
            uses += 1;
        }
    }
    if (item.kind == ItemKind.block && isLiving(item.block)) {
        uses += LIVING_USES;
    }
    return uses;
}

bool isAmong(Item item, const(Item)[] options) {
    uint index = 0;
    while (index < options.length && options[index] != item) {
        index += 1;
    }
    return index < options.length;
}

bool isMachine(Item item) {
    uint station = 0;
    while (station < stations().length && itemOf(stations()[station].block) != item) {
        station += 1;
    }
    return item == itemOf(beaconBlock) || item == itemOf(spoolEditorBlock) || (item.kind == ItemKind.block && isContainer(item.block)) || (item.kind == ItemKind.block && isLens(item.block)) || (item.kind == ItemKind.block && altarBlocks.has(item.block)) || item == itemOf(collectorBlock) || item == itemOf(benchBlock) || item == itemOf(catalogBlock) || station < stations().length;
}

bool isWorkingBlock(Item item) {
    return item.kind == ItemKind.block && (isSignalBlock(item.block) || conveysOf.ptr[item.block.id] != Conveys.none);
}

bool isPassing(Item item) {
    return item.kind == ItemKind.block && restingForm(item.block) != item.block;
}

bool isUnbreakable(Item item) {
    return item.kind == ItemKind.block && unbreakable.has(item.block);
}

bool isDevice(Item item) {
    uint index = 0;
    while (index < doseRoutes().length && doseRoutes()[index].device != item) {
        index += 1;
    }
    return index < doseRoutes().length;
}

bool isHeldTool(Item item) {
    return wearsOf(item) != Wears.nothing || item == motionStripItem || item == votiveItem || item == clockworkItem || item == chiselItem || item == gliderItem || item == plumbItem || tierOf(item) > 0 || baselineOf(item).exists;
}

void reportName(FILE* report, const(char)* what, const(char)[] name) {
    fprintf(report, what, cast(int) name.length, name.ptr);
}

uint checkReach(ref Reach reach, FILE* report) {
    uint problems = 0;
    foreach (index, ref recipe; recipes()) {
        if (!reach.recipes.has(index)) {
            reportName(report, "recipe %.*s is never reachable\n", recipe.name);
            problems += 1;
        }
    }
    foreach (index, ref rule; insights()) {
        if (!reach.known.has(cast(uint) index)) {
            reportName(report, "insight %.*s is never learned\n", rule.name);
            problems += 1;
        }
    }
    foreach (ref rule; syntheses()) {
        if (!reach.canWork(rule)) {
            reportName(report, "synthesis %.*s cannot be worked\n", rule.name);
            problems += 1;
        }
    }
    foreach (id; 1 .. itemCount()) {
        if (!reach.items.has(id) && !isPassing(Item(cast(ushort) id)) && !isUnbreakable(Item(cast(ushort) id))) {
            reportName(report, "%.*s is never in hand\n", contentNameOf(Item(cast(ushort) id)));
            problems += 1;
        }
    }
    return problems;
}

uint checkUses(FILE* report) {
    uint problems = 0;
    foreach (id; 1 .. materialCount()) {
        Item item = itemOf(Material(cast(ubyte) id));
        if (!isMachine(item) && !isWorkingBlock(item) && !isUnbreakable(item) && usesOf(item) < LEAST_BLOCK_USES) {
            fprintf(report, "%.*s has %u uses\n", cast(int) contentNameOf(item).length, contentNameOf(item).ptr, usesOf(item));
            problems += 1;
        }
    }
    foreach (ware; 0 .. wareCount()) {
        Item item = wareItem(ware);
        if (!isDevice(item) && !isHeldTool(item) && usesOf(item) < LEAST_WARE_USES) {
            fprintf(report, "%.*s has %u uses\n", cast(int) contentNameOf(item).length, contentNameOf(item).ptr, usesOf(item));
            problems += 1;
        }
    }
    return problems;
}
