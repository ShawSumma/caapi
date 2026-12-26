module plugins.game.plugin;

import common.content.content : graphOf, loadedOf;
import common.content.graph : ContentGraph;
import common.content.load : Loaded;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, GAME, Manifest, dependencyOn, stateOf;
import contract.registry : Registry;
import crafting = plugins.crafting.plugin;
import plugins.crafting.crafting : CraftingTables;
import plugins.game.air : buildAir;
import plugins.game.areas : AREAS, AREAS_SYSTEM, CROSSINGS, buildAreas;
import plugins.game.beacons : BEACONS_SYSTEM;
import plugins.game.chat : CHAT;
import plugins.game.chipping : buildChipping;
import plugins.game.clockworks : CLOCKWORKS, CLOCKWORKS_SYSTEM;
import plugins.game.clones : CLONES_SYSTEM;
import plugins.game.conditioning : CONDITIONING, buildConditioning;
import plugins.game.craftable : CRAFTABLE, CRAFTABLE_SYSTEM;
import plugins.game.dropping : DROPPED, DROPPED_SYSTEM;
import plugins.game.equipment : buildEquipment;
import plugins.game.finishing : FINISHES, buildDyestuffs;
import plugins.game.found : buildFound;
import plugins.game.game : System;
import plugins.game.guide : QUESTS, QUESTS_SYSTEM, buildGuide;
import plugins.game.icons : buildIcons;
import plugins.game.landing : LANDING_SYSTEM, PLACES, buildEarnings;
import plugins.game.mining : buildMining;
import plugins.game.needle : COMPASS, NEEDLE_SYSTEM, buildNeedle;
import plugins.game.oresight : ORES_SYSTEM;
import plugins.game.pipes : PIPES, PIPES_SYSTEM, buildPipes;
import plugins.game.ranging : buildRanging;
import plugins.game.riding : buildRiding;
import plugins.game.roles : buildRoles, defineRoles;
import plugins.game.save : Section;
import plugins.game.signals : SETTINGS, SIGNALS, SIGNALS_SYSTEM, buildSignals;
import plugins.game.signs : SIGNS, SIGNS_SYSTEM;
import plugins.game.slots : buildFilled;
import plugins.game.spinning : SPINS, buildSpinning;
import plugins.game.storage : CHESTS, CHESTS_SYSTEM, buildStorage;
import plugins.game.tables : GameTables;
import plugins.game.tags : TAGS, buildTags;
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
    buildConditioning(*graph, made.conditioningPaces);
    buildAir(*graph, loaded.palette, made.atmosphere);
    buildStorage(*graph, made.storage);
    buildChipping(*graph, made.roles, made.cutters);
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
    buildFilled(*graph, made.filledItems);
    buildDyestuffs(*graph, made.dyestuffs);
}

immutable Dependency[2] NEEDS = [dependencyOn(crafting.NAME), dependencyOn(BASE)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineRoles, &resolve, null, import("plugins/game/settings.conf"), import("plugins/game/game.decl"), import("plugins/game/game.content"), GameTables.sizeof);

immutable Section[18] SECTIONS = [SIGNS, FINISHES, CONDITIONING, TAGS, CHESTS, DROPPED, QUESTS, CHAT, PLACES, AREAS, CROSSINGS, SIGNALS, SETTINGS, PIPES, CLOCKWORKS, CRAFTABLE, SPINS, COMPASS];

immutable System[14] SYSTEMS = [SIGNS_SYSTEM, NEEDLE_SYSTEM, LANDING_SYSTEM, AREAS_SYSTEM, DROPPED_SYSTEM, SIGNALS_SYSTEM, PIPES_SYSTEM, CLOCKWORKS_SYSTEM, CRAFTABLE_SYSTEM, CLONES_SYSTEM, ORES_SYSTEM, QUESTS_SYSTEM, BEACONS_SYSTEM, CHESTS_SYSTEM];

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
