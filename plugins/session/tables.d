module plugins.session.tables;

import base.array : Array;
import common.material : MaterialSet, Materials;
import plugins.air.air : Atmosphere;
import plugins.chests.storage : Storage;
import plugins.circuits.signals : Signals;
import plugins.clones.found : FoundTape;
import plugins.crafting.crafting : CraftingTables;
import plugins.crafting.equipment : Equipment;
import plugins.crafting.inventory : Worn;
import plugins.crafting.items : Item, PerItem;
import plugins.journal.guide : GuideTables;
import plugins.lenses.ranging : Rangefinder;
import plugins.lenses.senses : WayOfSeeing;
import plugins.map.areas : AreaKind;
import plugins.mining.chipping : Cutters;
import plugins.mining.mining : MiningRules;
import plugins.pipes.pipes : Pipes;
import plugins.screens.icons : Icon;
import plugins.session.roles : Roles;
import plugins.ship.riding : Cars;
import plugins.tags.tags : Laying;
import plugins.using.turning : Turning;

struct GameTables {
    const(CraftingTables)* crafting;
    const(Materials)* materials;
    MiningRules mining;
    Roles roles;
    Turning turning;
    Array!float conditioningPaces;
    Atmosphere atmosphere;
    Storage storage;
    Cutters cutters;
    MaterialSet weighing;
    Equipment equipment;
    Signals signals;
    Pipes pipes;
    PerItem!Icon icons;
    GuideTables guide;
    Array!Rangefinder rangefinders;
    Array!Laying layings;
    Array!FoundTape foundTapes;
    Cars cars;
    Array!float turnSeconds;
    Array!AreaKind areaKinds;
    Array!Item filledItems;
    Array!WayOfSeeing waysOfSeeing;

    const(Worn)* worn() const return {
        return &equipment.worn;
    }
}
