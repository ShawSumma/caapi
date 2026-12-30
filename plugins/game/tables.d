module plugins.game.tables;

import base.array : Array;
import common.material : MaterialSet, Materials;
import plugins.crafting.crafting : CraftingTables;
import plugins.crafting.inventory : Wears;
import plugins.crafting.items : Item;
import plugins.game.air : Atmosphere;
import plugins.game.areas : AreaKind;
import plugins.game.chipping : Cutters;
import plugins.game.equipment : Equipment;
import plugins.game.finishing : Dyestuff;
import plugins.game.found : FoundTape;
import plugins.game.guide : GuideTables;
import plugins.game.icons : Icon;
import plugins.game.mining : MiningRules;
import plugins.game.needle : Iron;
import plugins.game.pipes : Pipes;
import plugins.game.ranging : Rangefinder;
import plugins.game.riding : Cars;
import plugins.game.roles : Roles;
import plugins.game.senses : WayOfSeeing;
import plugins.game.signals : Signals;
import plugins.game.storage : Storage;
import plugins.game.tags : Laying;
import plugins.game.turning : Turning;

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
    Array!Icon icons;
    GuideTables guide;
    Array!Rangefinder rangefinders;
    Array!Laying layings;
    Array!FoundTape foundTapes;
    Cars cars;
    Array!float turnSeconds;
    Iron iron;
    Array!AreaKind areaKinds;
    Array!Item filledItems;
    Array!Dyestuff dyestuffs;
    Array!WayOfSeeing waysOfSeeing;

    const(Wears)[] worn() const return {
        return equipment.worn.slice();
    }
}
