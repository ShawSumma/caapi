module plugins.game.plugin;

import common.content.content : graphOf;
import common.content.graph : ContentGraph;
import plugins.api.api : Registry;
import plugins.api.content : BASE, Content, Dependency, FIRST_VERSION, GAME, Manifest, dependencyOn;
import crafting = plugins.crafting.plugin;
import plugins.game.air : airBoardScreen, buildAir, buildAirBoard;
import plugins.game.areas : AREAS, PASSAGES, buildAreas;
import plugins.game.chat : CHAT;
import plugins.game.chipping : buildChipping;
import plugins.game.clockworks : CLOCKWORKS, buildClockwork, clockworkScreen;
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
import plugins.game.signals : SETTINGS, SIGNALS, buildSignalScreen, buildSignals, signalScreen;
import plugins.game.ranging : buildRanging;
import plugins.game.riding : buildRiding;
import plugins.game.roles : buildRoles, defineRoles;
import plugins.game.save : sections;
import plugins.game.clones : spoolEditorScreen;
import plugins.game.screens : addScreen, buildSpoolEditor;
import plugins.game.spinning : SPINS, buildSpinControl, buildSpinning, spinScreen;
import plugins.game.stacking : STACKS, buildStack, buildStacking, stackScreen;
import plugins.game.storage : CHESTS, buildChest, buildStorage, chestScreen;
import plugins.game.switching : SWITCHING, buildCard, buildSwitching, cardScreen;
import plugins.game.tags : TAGS, buildTags;
import plugins.game.found : buildFound;
import plugins.game.turning : buildTurning;
import plugins.game.weighing : buildWeighing;

enum string NAME = GAME;

void resolve(const(Content)* content) {
    ContentGraph* graph = &graphOf(content);
    buildMining(*graph);
    buildRoles(*graph);
    buildTurning(*graph);
    buildSwitching(*graph);
    buildConditioning(*graph);
    buildAir(*graph);
    buildStacking(*graph);
    buildStorage(*graph);
    buildChipping(*graph);
    buildWeighing(*graph);
    buildEquipment(*graph);
    buildSignals(*graph);
    buildPipes(*graph);
    buildIcons(*graph);
    buildGuide(*graph);
    buildEarnings(*graph);
    buildRanging(*graph);
    buildTags(*graph);
    buildFound(*graph);
    buildRiding(*graph);
    buildSpinning(*graph);
    buildNeedle(*graph);
    buildAreas(*graph);
}

immutable Dependency[2] NEEDS = [dependencyOn(crafting.NAME), dependencyOn(BASE)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineRoles, &resolve, null, import("plugins/game/settings.conf"), import("plugins/game/game.decl"), import("plugins/game/game.content"));

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    cardScreen = addScreen(&buildCard);
    sections.append(SWITCHING);
    sections.append(CONDITIONING);
    sections.append(TAGS);
    airBoardScreen = addScreen(&buildAirBoard);
    stackScreen = addScreen(&buildStack);
    sections.append(STACKS);
    chestScreen = addScreen(&buildChest);
    spoolEditorScreen = addScreen(&buildSpoolEditor);
    sections.append(CHESTS);
    sections.append(DROPPED);
    sections.append(GOALS);
    sections.append(CHAT);
    sections.append(PLACES);
    sections.append(AREAS);
    sections.append(PASSAGES);
    signalScreen = addScreen(&buildSignalScreen);
    sections.append(SIGNALS);
    sections.append(SETTINGS);
    sections.append(PIPES);
    clockworkScreen = addScreen(&buildClockwork);
    sections.append(CLOCKWORKS);
    sections.append(CRAFTABLE);
    spinScreen = addScreen(&buildSpinControl);
    sections.append(SPINS);
    sections.append(COMPASS);
}
