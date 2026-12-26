module app.check;

import base.bits : Bits;
import base.numbers : higherOf;
import base.stdio : FILE, fprintf;
import common.content.load : Loaded;
import common.material : MaterialSet, has, including, isEmpty, materialCount;
import common.perception : Sense, isLens;
import common.worldgen.palette : Palette;
import contract.material : Material;
import plugins.crafting.crafting : CraftingTables, HAND, IdSet, Insight, Product, Recipe, Station, StationInfo, Trigger;
import plugins.crafting.inventory : Wears, wearsOf;
import plugins.crafting.items : Item, ItemKind, contentNameOf, itemAt, itemCount, itemOf, wareItem;
import plugins.crafting.plugin : CRAFTING_NAME = NAME;
import plugins.game.finishing : Dyestuff;
import plugins.game.mining : tierOf;
import plugins.game.pipes : Conveys;
import plugins.game.plugin : GAME_NAME = NAME;
import plugins.game.ranging : baselineOf;
import plugins.game.roles : Roles;
import plugins.game.signals : isSignalBlock;
import plugins.game.storage : isContainer;
import plugins.game.tables : GameTables;
import plugins.game.turning : isTurnable, restingForm;
import plugins.pharmacology.breeding : isLiving;
import plugins.pharmacology.drives : SignalDrive;
import plugins.pharmacology.grounds : CompoundMark, MarkingGround;
import plugins.pharmacology.machines : Machines;
import plugins.pharmacology.plugin : PHARMACOLOGY_NAME = NAME;
import plugins.pharmacology.synthesis : DoseRoute, Reaction, SynthesisRule, actsOnCompounds, takesLiving;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.tilt.plugin : TILT_NAME = NAME;
import plugins.tilt.tilt : TiltTables;

enum uint LEAST_BLOCK_USES = 2;
enum uint LEAST_WARE_USES = 1;
enum uint LIVING_USES = 2;

struct Tables {
    const(Loaded)* loaded;
    const(CraftingTables)* crafting;
    const(GameTables)* game;
    const(PharmacologyTables)* pharmacy;
    const(TiltTables)* tilt;

    static Tables of(ref const Loaded loaded) {
        return Tables(&loaded, cast(const(CraftingTables)*) loaded.stateNamed(CRAFTING_NAME), cast(const(GameTables)*) loaded.stateNamed(GAME_NAME), cast(const(PharmacologyTables)*) loaded.stateNamed(PHARMACOLOGY_NAME), cast(const(TiltTables)*) loaded.stateNamed(TILT_NAME));
    }

    uint materials() const {
        return loaded.materials.materialCount();
    }
}

MaterialSet terrainMaterials(ref const Palette palette) {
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
    const(Tables)* tables;
    Bits items;
    Bits recipes;
    Bits worked;
    MaterialSet sources;
    IdSet known;
    uint tier;

    static Reach make(const(Tables)* tables, MaterialSet sources) {
        Reach reach;
        reach.tables = tables;
        reach.items.cover(wareItem(cast(uint) tables.crafting.items.wares.length).id);
        reach.recipes.cover(tables.crafting.recipes.length);
        reach.worked.cover(tables.crafting.stations.length);
        reach.sources = sources;
        return reach;
    }

    bool hasStation(Station station) const {
        return station == HAND || items.has(itemOf(tables.crafting.stations.ptr[station.id].block).id);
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

    bool canMake(uint index) const {
        const(Recipe)* recipe = &tables.crafting.recipes.ptr[index];
        uint need = 0;
        while (need < recipe.needed && hasAny(recipe.needs[need].accepted)) {
            need += 1;
        }
        return hasStation(recipe.station) && isFound(recipe.within) && need == recipe.needed;
    }

    bool isFound(MaterialSet within) const {
        uint count = tables.materials();
        uint id = 1;
        while (id < count && !(within.has(Material(cast(ubyte) id)) && sources.has(Material(cast(ubyte) id)))) {
            id += 1;
        }
        return within.isEmpty || id < count;
    }

    uint gather() {
        uint opened = 0;
        foreach (id; 1 .. tables.materials()) {
            Material material = Material(cast(ubyte) id);
            if (sources.has(material) && !tables.game.mining.unbreakable.has(material) && tables.game.mining.miningTiers.ptr[id] <= tier && !items.has(id)) {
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
        const(SynthesisRule)[] rules = tables.pharmacy.syntheses.rules.slice();
        size_t index = 0;
        while (index < rules.length && !(actsOnCompounds(rules[index]) && canWork(rules[index]))) {
            index += 1;
        }
        return index < rules.length;
    }

    bool canKey(uint insight) const {
        return (*tables).isKeyed(insight) && (*tables).isMarkGiven(CompoundMark.grown) && (*tables).isMarkGiven(CompoundMark.oxidized) && canFinish();
    }

    uint notice() {
        uint opened = 0;
        foreach (index, ref rule; tables.crafting.insights.slice()) {
            if (!known.has(cast(uint) index) && (canKey(cast(uint) index) || (rule.trigger == Trigger.broke && hasAny(rule.noticed)) || (rule.trigger == Trigger.worked && worked.has(rule.station.id)) || (rule.trigger == Trigger.read && isPlaced(rule.noticed)) || (rule.trigger == Trigger.revealed && (*tables).isDriven(rule.family)) || (rule.trigger == Trigger.confirmed && (*tables).isDriven(rule.family)) || rule.trigger == Trigger.landed)) {
                known.set(cast(uint) index);
                opened += 1;
            }
        }
        return opened;
    }

    uint keep(Item item) {
        if (items.has(item.id)) {
            return 0;
        } else {
            items.set(item.id);
            return 1;
        }
    }

    uint fill() {
        const(Machines)* machines = &tables.pharmacy.machines;
        uint opened = 0;
        foreach (ref rule; tables.pharmacy.syntheses.rules.slice()) {
            if (takesLiving(rule) && canWork(rule)) {
                opened += keep(machines.extractItem);
            } else if (rule.reaction == Reaction.press && canWork(rule) && items.has(machines.extractItem.id)) {
                opened += keep(machines.doseItem);
            }
        }
        foreach (ref route; tables.pharmacy.syntheses.routes.slice()) {
            if (items.has(machines.doseItem.id) && (route.device.kind == ItemKind.nothing || items.has(route.device.id))) {
                opened += keep(route.filled);
            }
        }
        return opened;
    }

    uint openChests() {
        uint opened = 0;
        foreach (ref listed; tables.game.storage.chestFinds.slice()) {
            if (sources.has(listed.chest)) {
                foreach (ref find; listed.finds.slice()) {
                    opened += keep(find.item);
                }
            }
        }
        return opened;
    }

    uint widen() {
        uint opened = gather() + notice() + fill() + openChests();
        foreach (index, ref recipe; tables.crafting.recipes.slice()) {
            if (!recipes.has(index) && canMake(cast(uint) index)) {
                recipes.set(index);
                worked.set(recipe.station.id);
                opened += 1;
                if (recipe.made.product == Product.item) {
                    items.set(recipe.made.item.id);
                    tier = higherOf(tier, tables.game.mining.tierOf(recipe.made.item));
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

bool isKeyed(ref const Tables tables, uint insight) {
    const(Insight)[] keyed =tables.pharmacy.grounds.keyedInsights.slice();
    size_t index = 0;
    while (index < keyed.length && keyed[index].id != insight) {
        index += 1;
    }
    return index < keyed.length;
}

bool isMarkGiven(ref const Tables tables, CompoundMark mark) {
    const(MarkingGround)[] grounds =tables.pharmacy.grounds.markingGrounds.slice();
    size_t index = 0;
    while (index < grounds.length && !grounds[index].gives.has(mark)) {
        index += 1;
    }
    return index < grounds.length;
}

bool isDriven(ref const Tables tables, uint family) {
    const(SignalDrive)[] drives =tables.pharmacy.drives.signals.slice();
    uint index = 0;
    while (index < drives.length && drives[index].sense != Sense.ofFamily(family)) {
        index += 1;
    }
    return index < drives.length;
}

uint usesOf(ref const Tables tables, Item item) {
    uint uses = 0;
    foreach (ref recipe; tables.crafting.recipes.slice()) {
        uint need = 0;
        while (need < recipe.needed && !item.isAmong(recipe.needs[need].accepted)) {
            need += 1;
        }
        if (need < recipe.needed || (item.kind == ItemKind.block && recipe.within.has(item.block))) {
            uses += 1;
        }
    }
    foreach (ref rule; tables.pharmacy.syntheses.rules.slice()) {
        if (rule.reagent == item || (rule.reaction == Reaction.press && item == tables.pharmacy.machines.extractItem)) {
            uses += 1;
        }
    }
    foreach (ref test; tables.pharmacy.tests.slice()) {
        if (test.reagent == item) {
            uses += 1;
        }
    }
    if (item.kind == ItemKind.block && tables.pharmacy.habits.isLiving(item.block)) {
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

bool isMachine(ref const Tables tables, Item item) {
    const(StationInfo)[] stations = tables.crafting.stations.slice();
    uint station = 0;
    while (station < stations.length && itemOf(stations[station].block) != item) {
        station += 1;
    }
    const(Roles)* roles = &tables.game.roles;
    const(Machines)* machines = &tables.pharmacy.machines;
    return item == itemOf(roles.beaconBlock) || item == itemOf(roles.spoolEditorBlock) || (item.kind == ItemKind.block && tables.game.storage.isContainer(item.block)) || (item.kind == ItemKind.block && tables.loaded.lenses.isLens(item.block)) || (item.kind == ItemKind.block && roles.altarBlocks.has(item.block)) || item == itemOf(machines.collectorBlock) || item == itemOf(machines.benchBlock) || item == itemOf(machines.catalogBlock) || item == itemOf(machines.tapBlock) || station < stations.length;
}

bool isWorkingBlock(ref const Tables tables, Item item) {
    return item.kind == ItemKind.block && (tables.loaded.materials.writable.has(item.block) || tables.isPassing(item) || tables.game.turning.isTurnable(item.block) || tables.game.weighing.has(item.block) || tables.game.signals.isSignalBlock(item.block) || tables.game.pipes.conveysOf.ptr[item.block.id] != Conveys.none);
}

bool isPassing(ref const Tables tables, Item item) {
    return item.kind == ItemKind.block && tables.game.turning.restingForm(item.block) != item.block;
}

bool isUnbreakable(ref const Tables tables, Item item) {
    return item.kind == ItemKind.block && tables.game.mining.unbreakable.has(item.block);
}

bool isDevice(ref const Tables tables, Item item) {
    const(DoseRoute)[] routes =tables.pharmacy.syntheses.routes.slice();
    uint index = 0;
    while (index < routes.length && routes[index].device != item && routes[index].filled != item) {
        index += 1;
    }
    return index < routes.length;
}

bool isDyestuff(ref const Tables tables, Item item) {
    const(Dyestuff)[] stuffs = tables.game.dyestuffs.slice();
    size_t index = 0;
    while (index < stuffs.length && stuffs[index].item != item) {
        index += 1;
    }
    return index < stuffs.length;
}

bool isHeldTool(ref const Tables tables, Item item) {
    const(Roles)* roles = &tables.game.roles;
    return isDyestuff(tables, item) || tables.game.worn().wearsOf(item) != Wears.nothing || item == roles.motionStripItem || item == roles.votiveItem || item == roles.clockworkItem || item == roles.chiselItem || item == roles.shearsItem || item == roles.gliderItem || item == tables.tilt.plumbItem || tables.game.mining.tierOf(item) > 0 || tables.game.rangefinders.slice().baselineOf(item).exists;
}

void reportName(FILE* report, const(char)* what, const(char)[] name) {
    fprintf(report, what, cast(int) name.length, name.ptr);
}

uint checkReach(ref const Tables tables, ref Reach reach, FILE* report) {
    uint problems = 0;
    foreach (index, ref recipe; tables.crafting.recipes.slice()) {
        if (!reach.recipes.has(index)) {
            reportName(report, "recipe %.*s is never reachable\n", recipe.name);
            problems += 1;
        }
    }
    foreach (index, ref rule; tables.crafting.insights.slice()) {
        if (!reach.known.has(cast(uint) index)) {
            reportName(report, "insight %.*s is never learned\n", rule.name);
            problems += 1;
        }
    }
    foreach (ref rule; tables.pharmacy.syntheses.rules.slice()) {
        if (!reach.canWork(rule)) {
            reportName(report, "synthesis %.*s cannot be worked\n", rule.name);
            problems += 1;
        }
    }
    foreach (index; 1 .. tables.crafting.items.itemCount()) {
        Item item = tables.crafting.items.itemAt(index);
        if (!reach.items.has(item.id) && !tables.isPassing(item) && !tables.isUnbreakable(item)) {
            reportName(report, "%.*s is never in hand\n", tables.crafting.items.contentNameOf(item));
            problems += 1;
        }
    }
    return problems;
}

uint checkUses(ref const Tables tables, FILE* report) {
    uint problems = 0;
    foreach (id; 1 .. tables.materials()) {
        Item item = itemOf(Material(cast(ubyte) id));
        const(char)[] name = tables.crafting.items.contentNameOf(item);
        if (!tables.isMachine(item) && !tables.isWorkingBlock(item) && !tables.isUnbreakable(item) && tables.usesOf(item) < LEAST_BLOCK_USES) {
            fprintf(report, "%.*s has %u uses\n", cast(int) name.length, name.ptr, tables.usesOf(item));
            problems += 1;
        }
    }
    foreach (ware; 0 .. cast(uint) tables.crafting.items.wares.length) {
        Item item = wareItem(ware);
        const(char)[] name = tables.crafting.items.contentNameOf(item);
        if (!tables.isDevice(item) && !tables.isHeldTool(item) && tables.usesOf(item) < LEAST_WARE_USES) {
            fprintf(report, "%.*s has %u uses\n", cast(int) name.length, name.ptr, tables.usesOf(item));
            problems += 1;
        }
    }
    return problems;
}
