module plugins.session.plugin;

import base.array : Array;
import common.loaded : Loaded;
import common.material : MaterialSet, materialCount;
import common.perception : Channel, Perception;
import plugins.air.air : buildAir;
import plugins.chests.storage : CHESTS, CHESTS_SYSTEM, buildStorage;
import plugins.circuits.signals : CircuitBlock, SETTINGS, SIGNALS, SIGNALS_SYSTEM, buildSignals;
import plugins.clockworks.clockworks : CLOCKWORKS, CLOCKWORKS_SYSTEM;
import plugins.clones.clones : CLONES_SYSTEM;
import plugins.clones.found : FoundTape;
import plugins.crafting.blocks : GameBlocks;
import plugins.crafting.craftable : CRAFTABLE, CRAFTABLE_SYSTEM;
import plugins.crafting.crafting : CraftingTables;
import plugins.crafting.dropping : DROPPED, DROPPED_SYSTEM;
import plugins.crafting.equipment : buildEquipment;
import plugins.crafting.facts : Facts;
import plugins.crafting.goods : AlsoCounted, GameGroups, GameStations, GameWares, addGameGroups, addGameInsights, addGameRecipes, addGameStations, addGameWares;
import plugins.crafting.items : itemOf;
import plugins.crafting.properties : describeBase, describeBlocks, describeWares;
import plugins.crafting.slots : buildFilled;
import plugins.earth.blocks : BaseBlocks;
import plugins.finishes.finishing : FINISHES;
import plugins.journal.chat : CHAT;
import plugins.journal.guide : QUESTS, QUESTS_SYSTEM, buildAbouts;
import plugins.journal.guidebook : GameQuests, GameTopics, GuideSections, addPages, addQuests, addSections, addTopics;
import plugins.journal.landing : LANDING_SYSTEM, PLACES;
import plugins.lenses.oresight : ORES_SYSTEM;
import plugins.lenses.ranging : buildRanging;
import plugins.lenses.senses : WayOfSeeing;
import plugins.map.areas : AREAS, AREAS_SYSTEM, CROSSINGS, PlaceGroup;
import plugins.map.beacons : BEACONS_SYSTEM;
import plugins.map.walked : WALKED, WALKED_SYSTEM;
import plugins.mining.chipping : buildChipping;
import plugins.mining.mining : buildMining;
import plugins.pipes.pipes : PIPES, PIPES_SYSTEM, buildPipes;
import plugins.screens.icons : buildIcons;
import plugins.session.game : System;
import plugins.session.save : Section;
import plugins.session.tables : GameTables;
import plugins.ship.riding : buildRiding;
import plugins.ship.spinning : SPINS, buildSpinning;
import plugins.signs.signs : SIGNS, SIGNS_SYSTEM;
import plugins.tags.tags : TAGS, buildTags;
import plugins.using.turning : buildTurning;
import plugins.weight.conditioning : CONDITIONING, buildConditioning;
import plugins.weight.weighing : buildWeighing;

immutable Section[18] SECTIONS = [SIGNS, FINISHES, CONDITIONING, TAGS, CHESTS, DROPPED, QUESTS, CHAT, PLACES, AREAS, CROSSINGS, SIGNALS, SETTINGS, PIPES, CLOCKWORKS, CRAFTABLE, SPINS, WALKED];

immutable System[14] SYSTEMS = [SIGNS_SYSTEM, WALKED_SYSTEM, LANDING_SYSTEM, AREAS_SYSTEM, DROPPED_SYSTEM, SIGNALS_SYSTEM, PIPES_SYSTEM, CLOCKWORKS_SYSTEM, CRAFTABLE_SYSTEM, CLONES_SYSTEM, ORES_SYSTEM, QUESTS_SYSTEM, BEACONS_SYSTEM, CHESTS_SYSTEM];

struct PlaceGroups {
    PlaceGroup ground = PlaceGroup(0, "On the ground");
    PlaceGroup buried = PlaceGroup(1, "Under the ground");
    PlaceGroup void_ = PlaceGroup(2, "In the void");
    PlaceGroup higher = PlaceGroup(3, "Higher grounds");
    PlaceGroup city = PlaceGroup(4, "City");
    PlaceGroup library = PlaceGroup(5, "Library");
    PlaceGroup rooms = PlaceGroup(6, "Backrooms and Escher");
    PlaceGroup ship = PlaceGroup(7, "The Ship and its moons");
}

struct GameContent {
    BaseBlocks base;
    GameBlocks blocks;
    GameWares wares;
    GameStations stations;
    GameGroups groups;
    GameTopics topics;
    GameQuests quests;
    GuideSections sections;
    PlaceGroups places;
}

GameContent addGame(ref CraftingTables craft, ref Facts facts, ref GameTables tables, BaseBlocks base, GameBlocks blocks, AlsoCounted also) {
    GameContent made;
    made.base = base;
    made.blocks = blocks;
    made.wares = addGameWares(craft);
    made.stations = addGameStations(craft, blocks);
    made.groups = addGameGroups(craft, base, blocks, made.wares, also);
    addGameInsights(craft, made.stations, made.groups);
    addGameRecipes(craft, base, blocks, made.wares, made.stations, made.groups);
    describeBase(facts, base);
    describeBlocks(facts, blocks);
    describeWares(facts, base, made.wares);
    made.topics = addTopics(tables.guide);
    made.quests = addQuests(tables.guide, made.topics, base, blocks, made.wares, made.groups);
    made.sections = addSections(tables.guide);
    addPages(tables.guide, made.sections);
    tables.foundTapes.append(FoundTape("recorded spool, works anywhere", 0, 0, 4, 1, 1));
    tables.foundTapes.append(FoundTape("recorded spool, made at 2 g", 2, 0, 4, 1, 1));
    tables.foundTapes.append(FoundTape("worn-out copy, its clone only jumps", 0, 3, 4, 3, 1));
    addWaysOfSeeing(tables.waysOfSeeing, base);
    fillRoles(tables, made);
    return made;
}

void fillRoles(ref GameTables tables, ref const GameContent made) {
    tables.roles.beaconBlock = made.blocks.beacon;
    tables.roles.spoolEditorBlock = made.blocks.spoolEditor;
    tables.roles.collatingDeskBlock = made.blocks.collatingDesk;
    tables.roles.lensItem = made.wares.lens;
    tables.roles.spoolItem = itemOf(made.blocks.spool);
    tables.roles.gliderItem = made.wares.glider;
    tables.roles.chiselItem = made.wares.chisel;
    tables.roles.shearsItem = made.wares.shears;
    tables.roles.tagReaderItem = made.wares.tagReader;
    tables.roles.airCellItem = made.wares.airCell;
    tables.roles.votiveItem = made.wares.votive;
    tables.roles.clockworkItem = made.wares.clockwork;
    tables.signals.circuitBlocks[CircuitBlock.wire] = made.blocks.thinWire;
    tables.signals.circuitBlocks[CircuitBlock.logic] = made.blocks.logicBlock;
    tables.signals.circuitBlocks[CircuitBlock.lever] = made.blocks.lever;
    tables.signals.circuitBlocks[CircuitBlock.display] = made.blocks.signalDisplay;
    tables.signals.circuitBlocks[CircuitBlock.lamp] = made.blocks.signalLamp;
}

void addWaysOfSeeing(ref Array!WayOfSeeing ways, ref const BaseBlocks base) {
    Perception plain;
    ways.append(WayOfSeeing("normal", plain));
    ways.append(WayOfSeeing("heavy", plain.with_(Channel.walkSpeed, -0.4f).with_(Channel.gravity, 0.7f).with_(Channel.jumpHeight, -0.7f)));
    ways.append(WayOfSeeing("light", plain.with_(Channel.gravity, -0.9f).with_(Channel.jumpHeight, 0.9f)));
    ways.append(WayOfSeeing("wide view", plain.with_(Channel.fieldOfView, 0.9f)));
    ways.append(WayOfSeeing("narrow view", plain.with_(Channel.fieldOfView, -0.6f)));
    ways.append(WayOfSeeing("view from behind", plain.with_(Channel.eyeOffset, 0.4f)));
    ways.append(WayOfSeeing("swaying view", plain.with_(Channel.warp, 0.1f)));
    ways.append(WayOfSeeing("mist sight", plain.revealing(base.families.mist)));
    ways.append(WayOfSeeing("ore sight", plain.with_(Channel.oreSight, 1)));
    ways.append(WayOfSeeing("afterimage", plain.with_(Channel.afterimage, 1)));
    ways.append(WayOfSeeing("sharp textures", plain.with_(Channel.textureSharpen, 0.9f)));
    ways.append(WayOfSeeing("smoothed shapes", plain.with_(Channel.shapeFrequency, 0.5f).with_(Channel.shapeWidth, 2).with_(Channel.shapeGain, -1)));
    ways.append(WayOfSeeing("craggy shapes", plain.with_(Channel.shapeWidth, 0.5f).with_(Channel.shapeGain, 2)));
    ways.append(WayOfSeeing("bleeding colors", plain.with_(Channel.patchWidth, 2).with_(Channel.patchGain, -1)));
    ways.append(WayOfSeeing("blotchy colors", plain.with_(Channel.patchWidth, 1).with_(Channel.patchGain, 3)));
    ways.append(WayOfSeeing("shifted colors", plain.with_(Channel.spectrumWidth, 4).with_(Channel.spectrumShift, 1)));
    ways.append(WayOfSeeing("rough textures", plain.with_(Channel.grainWidth, 1).with_(Channel.grainGain, 3)));
    ways.append(WayOfSeeing("coarse textures", plain.with_(Channel.grainFrequency, 1).with_(Channel.grainWidth, 3).with_(Channel.grainGain, 1).with_(Channel.grainShift, -2)));
    ways.append(WayOfSeeing("soft textures", plain.with_(Channel.textureSharpen, -1)));
    ways.append(WayOfSeeing("flat shading", plain.with_(Channel.flatten, 0.85f)));
}

void buildGame(ref Facts facts, const(CraftingTables)* craft, ref Loaded loaded, ref GameTables made) {
    facts.cover(loaded.materials.materialCount(), cast(uint) craft.items.wares.length);
    made.crafting = craft;
    made.materials = &loaded.materials;
    buildMining(facts, made.mining);
    buildTurning(facts, made.turning);
    buildConditioning(facts, made.conditioningPaces);
    buildAir(facts, made.atmosphere);
    buildStorage(facts, made.storage);
    buildChipping(facts, made.roles, made.cutters);
    buildWeighing(facts, made.weighing);
    buildEquipment(facts, made.equipment);
    buildSignals(facts, loaded.materials, made.signals);
    buildPipes(facts, made.pipes);
    buildIcons(facts, loaded.palette, made, made.icons);
    buildAbouts(facts, made.guide);
    buildRanging(facts, made.rangefinders);
    buildTags(facts, made.layings);
    buildRiding(facts, made.cars);
    buildSpinning(facts, made.turnSeconds);
    buildFilled(facts, made.filledItems);
}
