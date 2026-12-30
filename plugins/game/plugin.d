module plugins.game.plugin;

import base.array : Array;
import common.loaded : Loaded;
import common.material : MaterialSet, materialCount;
import common.perception : Channel, Perception;
import plugins.base.blocks : BaseBlocks;
import plugins.crafting.crafting : CraftingTables;
import plugins.crafting.items : itemOf;
import plugins.game.air : buildAir;
import plugins.game.areas : AREAS, AREAS_SYSTEM, CROSSINGS, PlaceGroup;
import plugins.game.beacons : BEACONS_SYSTEM;
import plugins.game.blocks : GameBlocks;
import plugins.game.chat : CHAT;
import plugins.game.chipping : buildChipping;
import plugins.game.clockworks : CLOCKWORKS, CLOCKWORKS_SYSTEM;
import plugins.game.clones : CLONES_SYSTEM;
import plugins.game.conditioning : CONDITIONING, buildConditioning;
import plugins.game.craftable : CRAFTABLE, CRAFTABLE_SYSTEM;
import plugins.game.dropping : DROPPED, DROPPED_SYSTEM;
import plugins.game.equipment : buildEquipment;
import plugins.game.facts : Facts;
import plugins.game.finishing : FINISHES, buildDyestuffs;
import plugins.game.found : FoundTape;
import plugins.game.game : System;
import plugins.game.goods : AlsoCounted, GameGroups, GameStations, GameWares, addGameGroups, addGameInsights, addGameRecipes, addGameStations, addGameWares;
import plugins.game.guide : QUESTS, QUESTS_SYSTEM, buildAbouts;
import plugins.game.guidebook : GameQuests, GameTopics, GuideSections, addPages, addQuests, addSections, addTopics;
import plugins.game.icons : buildIcons;
import plugins.game.landing : LANDING_SYSTEM, PLACES;
import plugins.game.mining : buildMining;
import plugins.game.needle : COMPASS, NEEDLE_SYSTEM, buildNeedle;
import plugins.game.oresight : ORES_SYSTEM;
import plugins.game.pipes : PIPES, PIPES_SYSTEM, buildPipes;
import plugins.game.properties : describeBase, describeBlocks, describeWares;
import plugins.game.ranging : buildRanging;
import plugins.game.riding : buildRiding;
import plugins.game.save : Section;
import plugins.game.senses : WayOfSeeing;
import plugins.game.signals : CircuitBlock, SETTINGS, SIGNALS, SIGNALS_SYSTEM, buildSignals;
import plugins.game.signs : SIGNS, SIGNS_SYSTEM;
import plugins.game.slots : buildFilled;
import plugins.game.spinning : SPINS, buildSpinning;
import plugins.game.storage : CHESTS, CHESTS_SYSTEM, buildStorage;
import plugins.game.tables : GameTables;
import plugins.game.tags : TAGS, buildTags;
import plugins.game.turning : buildTurning;
import plugins.game.weighing : buildWeighing;

immutable Section[18] SECTIONS = [SIGNS, FINISHES, CONDITIONING, TAGS, CHESTS, DROPPED, QUESTS, CHAT, PLACES, AREAS, CROSSINGS, SIGNALS, SETTINGS, PIPES, CLOCKWORKS, CRAFTABLE, SPINS, COMPASS];

immutable System[14] SYSTEMS = [SIGNS_SYSTEM, NEEDLE_SYSTEM, LANDING_SYSTEM, AREAS_SYSTEM, DROPPED_SYSTEM, SIGNALS_SYSTEM, PIPES_SYSTEM, CLOCKWORKS_SYSTEM, CRAFTABLE_SYSTEM, CLONES_SYSTEM, ORES_SYSTEM, QUESTS_SYSTEM, BEACONS_SYSTEM, CHESTS_SYSTEM];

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
    buildNeedle(facts, made.iron);
    buildFilled(facts, made.filledItems);
    buildDyestuffs(facts, made.dyestuffs);
}
