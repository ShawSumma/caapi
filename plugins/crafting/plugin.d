module plugins.crafting.plugin;

import common.content.content : graphOf, loadedOf;
import contract.content : Content, Define, FIRST_VERSION, Manifest, stateOf;
import contract.registry : Registry;
import plugins.crafting.crafting : CraftingTables, HAND_NAME, STATION_KIND, buildCrafting;

enum string NAME = "crafting";

void defineHand(const(Define)* define) {
    define.node(define, STATION_KIND, HAND_NAME);
}

void resolve(const(Content)* content, void* state) {
    buildCrafting(graphOf(content), loadedOf(content).materials, stateOf!CraftingTables(state));
}

immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, null, &defineHand,&resolve, null, null, import("plugins/crafting/crafting.decl"), null, CraftingTables.sizeof);

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
