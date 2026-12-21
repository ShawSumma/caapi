module plugins.game.plugin;

import common.content.content : graphOf, loadedOf;
import common.content.graph : ContentGraph;
import common.content.load : Loaded;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, GAME, Manifest, dependencyOn, stateOf;
import contract.registry : Registry;
import crafting = plugins.crafting.plugin;
import plugins.crafting.crafting : CraftingTables;
import plugins.game.air : buildAir;
import plugins.game.areas : AREAS, PASSAGES, buildAreas;
import plugins.game.chat : CHAT;
import plugins.game.chipping : buildChipping;
import plugins.game.clockworks : CLOCKWORKS;
import plugins.game.conditioning : CONDITIONING, buildConditioning;
import plugins.game.craftable : CRAFTABLE;
import plugins.game.dropping : DROPPED;
import plugins.game.equipment : buildEquipment;
import plugins.game.guide : GOALS, buildGuide;
import plugins.game.icons : buildIcons;
import plugins.game.landing : PLACES, buildEarnings;
import plugins.game.mining : buildMining;
import plugins.game.needle : COMPASS, buildNeedle;
import plugins.game.pipes : PIPES, buildPipes;
import plugins.game.signals : SETTINGS, SIGNALS, buildSignals;
import plugins.game.ranging : buildRanging;
import plugins.game.riding : buildRiding;
import plugins.game.roles : buildRoles, defineRoles;
import plugins.game.save : Section;
import plugins.game.spinning : SPINS, buildSpinning;
import plugins.game.stacking : STACKS, buildStacking;
import plugins.game.storage : CHESTS, buildStorage;
import plugins.game.switching : SWITCHING, buildSwitching;
import plugins.game.tables : GameTables;
import plugins.game.tags : TAGS, buildTags;
import plugins.game.found : buildFound;
import plugins.game.turning : buildTurning;
import plugins.game.weighing : buildWeighing;

enum string NAME = GAME;

void resolve(const(Content)* content, void* state) {
    ContentGraph* graph = &graphOf(content);
    Loaded* loaded = &loadedOf(content);
    GameTables* made = &stateOf!GameTables(state);
    made.crafting = cast(const(CraftingTables)*) loaded.stateNamed(crafting.NAME);
    made.materials = &loaded.materials;
    buildMining(*graph, made.mining);
    buildRoles(*graph, made.roles);
    buildTurning(*graph, made.turning);
    buildSwitching(*graph, made.turning, made.switching);
    buildConditioning(*graph, made.conditioningPaces);
    buildAir(*graph, loaded.palette, made.atmosphere);
    buildStacking(*graph, made.stackConsoles);
    buildStorage(*graph, made.storage);
    buildChipping(*graph, made.chippable);
    buildWeighing(*graph, made.weighing);
    buildEquipment(*graph, made.equipment);
    buildSignals(*graph, loaded.materials, made.signals);
    buildPipes(*graph, made.pipes);
    buildIcons(*graph, *made, made.icons);
    buildGuide(*graph, made.guide);
    buildEarnings(*graph, made.enoughFor);
    buildRanging(*graph, made.rangefinders);
    buildTags(*graph, made.layings);
    buildFound(*graph, made.foundTapes);
    buildRiding(*graph, made.cars);
    buildSpinning(*graph, made.turnSeconds);
    buildNeedle(*graph, made.iron);
    buildAreas(*graph, made.areaKinds);
}

immutable Dependency[2] NEEDS = [dependencyOn(crafting.NAME), dependencyOn(BASE)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineRoles, &resolve, null, import("plugins/game/settings.conf"), import("plugins/game/game.decl"), import("plugins/game/game.content"), GameTables.sizeof);

immutable Section[18] SECTIONS = [SWITCHING, CONDITIONING, TAGS, STACKS, CHESTS, DROPPED, GOALS, CHAT, PLACES, AREAS, PASSAGES, SIGNALS, SETTINGS, PIPES, CLOCKWORKS, CRAFTABLE, SPINS, COMPASS];

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
