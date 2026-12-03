module plugins.game.plugin;

import common.content.content : graphOf;
import common.content.graph : ContentGraph;
import plugins.api.api : Registry;
import plugins.api.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import crafting = plugins.crafting.plugin;
import plugins.game.air : airBoardScreen, buildAir, buildAirBoard;
import plugins.game.catches : buildCatchLog, buildCatches, catchScreen;
import plugins.game.chipping : buildChipping;
import plugins.game.conditioning : CONDITIONING, buildConditioning;
import plugins.game.craftable : CRAFTABLE;
import plugins.game.dropping : DROPPED;
import plugins.game.equipment : buildEquipment;
import plugins.game.guide : GOALS, buildGuide;
import plugins.game.icons : buildIcons;
import plugins.game.mining : buildMining;
import plugins.game.pipes : PIPES, buildPipes;
import plugins.game.signals : SETTINGS, SIGNALS, buildSignalScreen, buildSignals, signalScreen;
import plugins.game.plaques : buildPlaque, buildPlaques, plaqueScreen;
import plugins.game.records : RECORDS, buildGauge, buildLogbook, buildRecords, gaugeScreen, logbookScreen;
import plugins.game.roles : buildRoles, defineRoles;
import plugins.game.save : sections;
import plugins.game.clones : spoolEditorScreen;
import plugins.game.screens : addMachineScreen, buildSpoolEditor;
import plugins.game.stacking : STACKS, buildStack, buildStacking, stackScreen;
import plugins.game.storage : CHESTS, buildChest, buildStorage, chestScreen;
import plugins.game.switching : SWITCHING, buildCard, buildSwitching, cardScreen;
import plugins.game.tags : TAGS;
import plugins.game.turning : buildTurning;
import plugins.game.weighing : buildWeighing;

enum string NAME = "game";

void resolve(const(Content)* content) {
    ContentGraph* graph = &graphOf(content);
    buildMining(*graph);
    buildRoles(*graph);
    buildTurning(*graph);
    buildRecords(*graph);
    buildSwitching(*graph);
    buildConditioning(*graph);
    buildPlaques(*graph);
    buildAir(*graph);
    buildCatches(*graph);
    buildStacking(*graph);
    buildStorage(*graph);
    buildChipping(*graph);
    buildWeighing(*graph);
    buildEquipment(*graph);
    buildSignals(*graph);
    buildPipes(*graph);
    buildIcons(*graph);
    buildGuide(*graph);
}

immutable Dependency[2] NEEDS = [dependencyOn(crafting.NAME), dependencyOn(BASE)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineRoles, &resolve, null, import("plugins/game/settings.conf"), import("plugins/game/game.decl"), import("plugins/game/game.content"));

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    gaugeScreen = addMachineScreen(&buildGauge);
    logbookScreen = addMachineScreen(&buildLogbook);
    sections.append(RECORDS);
    cardScreen = addMachineScreen(&buildCard);
    sections.append(SWITCHING);
    sections.append(CONDITIONING);
    plaqueScreen = addMachineScreen(&buildPlaque);
    sections.append(TAGS);
    airBoardScreen = addMachineScreen(&buildAirBoard);
    catchScreen = addMachineScreen(&buildCatchLog);
    stackScreen = addMachineScreen(&buildStack);
    sections.append(STACKS);
    chestScreen = addMachineScreen(&buildChest);
    spoolEditorScreen = addMachineScreen(&buildSpoolEditor);
    sections.append(CHESTS);
    sections.append(DROPPED);
    sections.append(GOALS);
    signalScreen = addMachineScreen(&buildSignalScreen);
    sections.append(SIGNALS);
    sections.append(SETTINGS);
    sections.append(PIPES);
    sections.append(CRAFTABLE);
}
