module app.scripts.tests;

import common.neighbors : Lacking, Neighbourhood;
import common.node : Level;
import core.math : sqrt;
import core.stdc.math : acos, acosh, atan2, atanhf, ceil, cos, cosf, coshf, exp, fabs, fabsf, floor, fmod, log2, roundf, sin, sinf, sinh, sinhf, sqrtf, tanhf;
import app.caves : CaveBand, CaveCell, CaveCount, Cover, Ledges, UPPER_CAVES, VertexCount, WALKED_CAVES, WalkCount, WalkReach, WalkSpread, cellFloor, countCaves, countVertices, countWalks, isOpenCell, isRoofed, overOf, standingUnder, walkFrom, caveIndexOf;
import common.worldgen.blueprint : RouteStop;
import app.meals : Breadth, MealTally;
import app.script : NamedScript, ONE_SECOND, Script, StepHook, degrees, extractOf, insightNamed, materialNamed, named, recipeNamed, stationNamed, synthesisNamed;
import app.scripts.machines : cloneSpoolModes, cloneTools;
import moons = app.scripts.moons;
import tilt = app.scripts.tilt;
import escher = app.scripts.escher;
import canopy = app.scripts.canopy;
import staircases = app.scripts.staircases;
import systems = app.scripts.systems;
import truths = app.scripts.truths;
import wilds = app.scripts.wilds;
import app.scripts.claims : Measure, Place, Topic, Way, claim, link, passage, titleOf;
import common.traversal : NearbyScratch;
import common.worldgen.blueprint : Painted;
import core.stdc.math : cosh;
import common.character.controller : movedBy;
import geometry.lorentz : Moved = Motion;
import common.worldgen.strokes : Stroke, StrokeForm;
import common.worldgen.horospheres : Horosphere, HorosphereRef, columnDistanceOf, ensureHorospheresAt;
import common.content.data : loadData;
import common.content.declarations : declare;
import common.content.graph : ContentGraph;
import plugins.api.content : ContentRef, Holder;
import plugins.game.around : spotOf;
import plugins.game.storage : chestAt;
import plugins.game.tags : Placer;
import plugins.game.craftable : CRAFTABLE, Craftable, Listing, listingsAt, standingOf;
import plugins.game.pipes : PIPES, ensureChest;
import plugins.crafting.crafting : HAND;
import plugins.game.icons : Icon, iconOf;
import client.marks : MARK_SIDES, joinsOfColumn;
import client.meshing : AXIS_SHIFT, REVERSED_BIT, WINDOWS_PER_SIDE, WINDOW_SHIFT;
import geometry.cube : DIRECTIONS, boundaryOf;
import plugins.game.game : Act, Held;
import plugins.game.hud : wayTo;
import plugins.game.pipes : Parcel, parcelAt, shareMoved;
import plugins.game.signals : Reads, SETTINGS, SIGNALS, Signal, TAKES_LINE, chooseReads, isSignalBlock, keepLine, keepSignalBlock, openSignals, restingForm, setLine, signalAt, signalOfItem, turnHeard, turnSent, wires;
import plugins.game.guide : GOALS, TEXT_CAPACITY, currentGoal, guide, showItem, showPage, withKeys;
import climb = app.scripts.climb;
import walk = app.scripts.walk : Across, ClimbGoal, Motion;
import base.array : Array;
import base.flags : Readiness;
import base.splitmix : SplitMix;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped, higherOf, isNan, lowerOf;
import base.units : Angle, AngularSpeed, Length, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, minus, plus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import common.perception : presetNamed;
import client.plugins : sceneCount, sceneNameAt, sceneParametersAt, worldCount, worldNameAt;
import plugins.api.api : Choices, Parameter;
import plugins.game.game : MOST_CHOICES, MenuStage, PickKind, Unfolded, WorldPick, highestMiningTier, toolFor;
import plugins.game.restart : pickWorldName;
import plugins.game.screens : unfold;
import client.stencil : STENCIL_MARGIN, STENCIL_SIDE, Stencil;
import plugins.game.roles : airCellItem, tagReaderItem;
import plugins.game.tags : Origin, PLACED_BY_YOU, TAG_CAPACITY, Tag, tagOf, tagText;
import base.stdio : printed;
import client.structures : StructureProblem, collectWaitingGrowth, growthProblem, probeBottom;
import plugins.game.clones : COLLATING_DRAFTS, COPIES_THAT_STAY, Clone, Tape, Use, copySpool, spoolEditorScreen;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.weighing : weightAt;
import plugins.game.conditioning : Conditioning;
import plugins.game.stacking : FIELD_SIDE, Field, MOST_FRAMES, REFERENCES, PlateShift = Shift, Reference, addExposure, chooseReference, driftOfFrame, frameOfPlate, plateSeed, stackAt, stackedPlate, subjectOf, trueReference;
import plugins.game.switching : isCard, stepsDone;
import plugins.game.holding : isLookedAt;
import plugins.game.air : VAPOR_REACH_BLOCKS, airAt, ventedAt;
import plugins.game.around : BlockSearch, blocksWithin;
import client.sights : nearestBlock;
import plugins.pharmacology.synthesis : synthesisBy;
import plugins.pharmacology.wild : differingGenes;
import plugins.pharmacology.player : wildGenesAt;
import client.structures : ensureRisingTag;
import common.worldgen.horospheres : ensureHorosphereOver;
import plugins.api.api : KindTag;
import plugins.game.roles : gliderItem;
import plugins.game.dropping : DropAmount, dropHeld;
import plugins.game.game : ThrownMotion;
import plugins.game.hud : stackName;
import plugins.crafting.items : ItemKind;
import client.tiles : Census, FootprintCount, footprintCensus, footprintTotal;
import client.world : Placement;
import common.character.controller : CharacterState, Kick, MovementMode, perpendicularTo;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.content.content : hooks;
import common.graph : Graph, NodeId, ROOT_NODE;
import common.material : MaterialSet, has, isSeeThrough, lettered, letterings, materialCount, nameHashOf;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.color : COLOR_CHANNELS, ColorMatrix, SEEN_CHANNELS, Seen, SpectralFilter, Spectrum;
import common.perception : Lens, lenses;
import common.perception : CHANNEL_COUNT, CHANNEL_NAMES, Channel, DIALS, DialGroup, GRAIN_FREQUENCIES, GRAIN_OCTAVES, GrainBands, OctaveFilter, Perception, REVEAL_ON_LEVEL, SHAPE_OCTAVES, Sense, SenseKind, ViewEffects, effectiveFor, levelOf, presets, senseNamed;
import client.detail : DETAIL_CORNERS, DetailSampler, VertexDetail;
import client.meshing : CellGeometry, Mesher, Quad;
import client.airlight : AirTables, LitAirs;
import common.neighbors : needsMesh;
import plugins.game.game : DialTurn;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import common.worldgen.generation : Worldgen;
import common.worldgen.climate : reliefBound;
import common.worldgen.palette : dressNamed, palette;
import plugins.game.air : Air, BoardReading, CellReading, PLAIN_AIR, airAround, boardReadingOf, cellReadingOf;
import common.worldgen.horospheres : BOTTOM_GAP, BOTTOM_SWING, Gravity, Hold, Horosphere, HorosphereId, HorosphereRef, Horospheres, ROOT, bottomOf,edgeOf, ensureGravityAt, ensureHorosphereHeight, ensurePlaneHeight, ensureUndersideAt, loadedClimateHere;
import common.worldgen.lineage : Heft, LINEAGE_SEEDS, Lineage;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, edgeLength, edgeSitesOf, ensureSiteHash,ensureSiteOrigin, forwarded, moveToLevel, nodeToNode, pathBetween, rootSite, siteOf, sitePlacement, turnSite;
import geometry.cube : Cell;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, cubeToNode, mirror;
import geometry.lorentz : Point, Shift = Motion, Vec4;
import plugins.api.api : Material, SitePart, Turn, tagNamed;
import plugins.api.content : Happening;
import plugins.crafting.crafting : IdSet, Insight, Recipe, Station, Upgrade, insights, recipes, stationOf, stations, upgrades;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, MOST_STRAINS, SLOT_COUNT, STACK_LIMIT, Stack, isSameKind;
import plugins.crafting.items : Item, itemCount, itemNamed, itemOf;
import plugins.game.storage : CHESTS, Chest, openedChest;
import app.capture : Advance, CaptureWriter, Replay, captureHeaderOf;
import plugins.game.clicks : HudClick, Pressed, clickHud;
import plugins.pharmacology.player : LivingReading, livingReadingAt;
import plugins.pharmacology.player : FoundCompound, ShapeFilter, gatherCompounds, isFoundBy, isWithinText, mixtureText, moleculeName, takeFound;
import plugins.game.hud : LINE_CAPACITY, NAME_CAPACITY, describe;
import plugins.game.chat : CHAT;
import client.meshing : COLOR_PARTS, IRRADIANCE_BITS, IRRADIANCE_MOST;
import common.neighbors : materialNear;
import common.node : Glow;
import common.material : glowing, isOccluding;
import common.neighbors : isInside;
import geometry.cube : Direction;
import lorentz = geometry.lorentz;
import core.stdc.stdlib : abs, free, malloc;
import plugins.game.game : BeaconSighting;
import base.units : Angle;
import base.vector3 : magnitude;
import plugins.pharmacology.breeding : crossed;
import plugins.pharmacology.drives : catalystDrives;
import client.airlight : airUniformsOf, litAirsIn, luminanceOf;
import plugins.game.air : airOver, paceAt, paceOf, paceOver;
import plugins.pharmacology.player : DOSE_SIZE, LIFE_GROWINGS, PLANTED_RECORD, Planted, PlantedGatherer, blockPosition, exhaledFrom, growthPaceAt;
import plugins.pharmacology.drives : exhaledReach;
import plugins.pharmacology.pocket : Binding, HalfPocket, Pocket, PocketKind, bindingOf;
import plugins.pharmacology.genome : GeneKind, Receptor, halfOf;
import plugins.pharmacology.organism : KEY_CHOICES, keyChoice, keyFor;
import common.worldgen.climate : Climate;
import common.worldgen.horospheres : ensureUndersideAt;
import plugins.game.landing : PLACES, isReached, placeCount;
import plugins.game.game : JournalTab, MOST_NOTES;
import plugins.game.game : Label;
import plugins.game.save : Remap;
import client.sights : Arrival, Corners, MOST_CORNERS_OF_A_GROUND, arrivalsOf, sightAt, sightCount;
import plugins.api.flags : Flags;
import plugins.game.finding : goToSight, visitOf;
import plugins.game.landing : nearestGroundTag;
import plugins.game.bindings : ACTIONS, Action, Rules;
import plugins.game.config : ClientConfig;
import plugins.game.clones : Taping, deleteClone, toggleRecording, writtenSpool;
import plugins.game.game : AimKind, Beacon, BeaconSighting, ChunkSupply, Click, CraftKind, DollyStage, FEW_CRAFTS, LABEL_CAPACITY, SIGHT_REFRESH, ZOOM_REACH, oreMaterials, FrameInput, Game, Key, KeyStroke, Mineable, Note, NoteKind, RouteWaypoint, SaveEntry, SaveName, SaveState, Screen, SolidProbe, UiAction, UiKind, UnloadedCount;
import plugins.game.hud : Box, Column, FrameMeter, Growth, Hud, cloneTitle;
import plugins.game.input : Controls, ENTER_KEY, ERASE_KEY, ESCAPE_KEY, Request, typeText;
import plugins.game.play : BROKE, Play;
import plugins.game.restart : placeStructure, restartGame, worldgenOf;
import plugins.game.roles : lensItem, spoolItem;
import plugins.game.save : SaveData, SaveHeader, Writer, applyEdits, applyState, entryOf, freshName, latestOf, readGame, writeGame;
import plugins.game.screens : BUILT_IN_CHEATS, CATALOG_SHEET, INVENTORY_SHEET, actOn, cheats, clearTrash, goToPlace, machineScreens, renameClone, sheetCount, sheetNamed;
import plugins.pharmacology.air : AirMix, GAS_COUNT, airOf;
import plugins.pharmacology.breeding : expressionIn, isLiving, mixtureOf, productOf;
import plugins.pharmacology.catalog : CALL_DIGITS, callNumber;
import plugins.pharmacology.drives : felt, feltThrough, receptorDrives, shownResponse;
import plugins.pharmacology.kinetics : Body, MOST_SPECIES, Route, Species;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, ROTATION_COUNT, conjugated, rotated, withFragment;
import plugins.pharmacology.organism : DOSE_ROOM, Dose, Organism, starterDoses;
import plugins.pharmacology.panels : BODY_SHEET, CHEMISTRY_SHEET, actBreathe, actCross, actPress, actSplice, actSynthesize, actTakeDose, acting;
import plugins.pharmacology.player : COLLECTION_RATE, EAT, GROWN_SECONDS, MOST_EXTRA_YIELD, PLANT_DOSE, Ripeness, SEALED_GAIN, Sight, Told, benchScreen, breatheMachine, catalogScreen, choose, chooseCompound, chosen, chosenCompound, collectorScreen, compoundIndexOf, compounds, crossChosen, hasAssay, isKnownProduct, keepCompound, mutationOddsAt, organism, pharma, pressLiving, sealedGainAt, spliceChosen, synthesize, takeDose;
import plugins.pharmacology.pocket : Binding, TRANSDUCER_COUNT, efficacyOf;
import plugins.pharmacology.signaling : REST_TICK, SIGNAL_COUNT, Signaling;
import plugins.pharmacology.synthesis : Reaction, Synthesis, doseRoutes, syntheses, synthesized;
import plugins.pharmacology.tape : Run, ran;
import plugins.pharmacology.wild : MOST_MIXED, Mixture, cellGenes, speciesGenes;
import base.hashmap : HashMap, Present;
import client.structures : probeWorldSown, tileCallsOf;
import client.tiles : TileSpan, visitTilesAt;
import common.worldgen.blueprint : TileRecord;
import common.worldgen.store : TileKey;
import common.worldgen.horospheres : ensureNeighbors, ensureReliefAt;
import common.worldgen.structure : frameOf;
import plugins.api.api : Site;
import app.scripts.views : CAVES_DEEP_STOP, backedOut, cavesRim, hollowChest, hollowTerraceClimb, rising, shipFootView, slope, trees;

immutable NamedScript[] TESTS = [
    NamedScript("api", &api),
    NamedScript("light/continuous", &lightContinuous),
    NamedScript("mesh/grain", &meshGrain),
    NamedScript("light/corners", &lightCorners),
    NamedScript("light/eye-spawn", &lightEyeSpawn),
    NamedScript("light/eye-tree", &lightEyeTree),
    NamedScript("light/eye-valley", &lightEyeValley),
    NamedScript("light/eye-city", &lightEyeCity),
    NamedScript("light/eye-cave", &lightEyeCave),
    NamedScript("light/eye-under", &lightEyeUnder),
    NamedScript("light/eye-cave-bottom", &lightEyeCaveBottom),
    NamedScript("light/eye-hollow", &lightEyeHollow),
    NamedScript("light/eye-curve", &lightEyeCurve),
    NamedScript("light/haze-under", &lightHazeUnder),
    NamedScript("light/sky-cave-bottom", &lightSky!(caveBottom, Enclosure.enclosed)),
    NamedScript("light/sky-adit", &lightSky!(aditMiddle, Enclosure.enclosed)),
    NamedScript("light/sky-under-cave", &lightSky!(caveUnder, Enclosure.enclosed)),
    NamedScript("light/sky-city-room", &lightSky!(cityRoom, Enclosure.enclosed)),
    NamedScript("light/sky-ship-cabin", &lightSky!(shipCabin, Enclosure.enclosed)),
    NamedScript("light/sky-backrooms", &lightSky!(backroomsRoom, Enclosure.enclosed)),
    NamedScript("light/sky-valley", &lightSky!(valleyFloorPlace, Enclosure.open)),
    NamedScript("light/sky-spawn", &lightSky!(spawnGround, Enclosure.open)),
    NamedScript("light/sky-oak", &lightSky!(underOak, Enclosure.open)),
    NamedScript("light/sky-oak-east", &lightSky!(walkedFromSpawn!(90, 2), Enclosure.open)),
    NamedScript("light/sky-oak-south", &lightSky!(walkedFromSpawn!(180, 2), Enclosure.open)),
    NamedScript("light/sky-oak-west", &lightSky!(walkedFromSpawn!(270, 2), Enclosure.open)),
    NamedScript("light/sky-open-grass", &lightSky!(openGrass, Enclosure.open)),
    NamedScript("light/sky-city-street", &lightSky!(cityStreet, Enclosure.open)),
    NamedScript("light/sky-tower-foot", &lightSky!(landed!(backedOut!("tower", 0.3f, -25)), Enclosure.open)),
    NamedScript("light/sky-library-roof", &lightSky!(landed!(rising!("library", 0, 1.0f, 60)), Enclosure.open)),
    NamedScript("light/sky-slope", &lightSky!(landed!(slope), Enclosure.open)),
    NamedScript("light/sky-trees", &lightSky!(landed!(trees), Enclosure.open)),
    NamedScript("light/sky-ship-foot", &lightSky!(landed!(shipFootView), Enclosure.open)),
    NamedScript("light/sky-canopy-bridge", &lightSky!(landed!(canopy.bridgeView), Enclosure.open)),
    NamedScript("light/sky-caves-rim", &lightSky!(landed!(cavesRim), Enclosure.open)),
    NamedScript("light/caves-rim", &lightCavesRim),
    NamedScript("light/shade-wall", &lightShade!(builtSpot!(Shape.wall))),
    NamedScript("light/shade-notch", &lightShade!(builtSpot!(Shape.notch))),
    NamedScript("light/shade-crease", &lightShade!(builtSpot!(Shape.crease))),
    NamedScript("light/shade-lamp", &lightShade!(builtSpot!(Shape.lamp))),
    NamedScript("light/shade-city-room", &lightShade!(feetSpot!(cityRoom))),
    NamedScript("light/shade-city-street", &lightShade!(feetSpot!(cityStreet))),
    NamedScript("light/shade-oak", &lightShade!(feetSpot!(underOak))),
    NamedScript("light/shade-valley", &lightShade!(feetSpot!(valleyFloorPlace))),
    NamedScript("light/rays-spawn", &lightRays!(spawnGround)),
    NamedScript("light/rays-oak-west", &lightRays!(walkedFromSpawn!(270, 2))),
    NamedScript("light/rays-valley", &lightRays!(valleyFloorPlace)),
    NamedScript("light/rays-city-street", &lightRays!(cityStreet)),
    NamedScript("demo/growth", &demoGrowth),
    NamedScript("demo/holonomy", &demoHolonomy),
    NamedScript("moon/ground", &moonGround),
    NamedScript("moon/steps", &moonSteps),
    NamedScript("moon/trees", &moonTrees),
    NamedScript("moon/towns", &moonTowns),
    NamedScript("ship/gardens", &shipGardens),
    NamedScript("moon/clouds", &moonClouds),
    NamedScript("moon/sea", &moonSea),
    NamedScript("moon/oxidant", &moonOxidant),
    NamedScript("moon/metal", &moonMetal),
    NamedScript("moon/caves", &moonCaves),
    NamedScript("plant/ochre", &plantOchre),
    NamedScript("plant/ochre-heights", &plantOchreHeights),
    NamedScript("lens/placed", &lensPlaced),
    NamedScript("lens/compose", &lensCompose),
    NamedScript("movement/wall-kick", &wallKick),
    NamedScript("moon/toxic", &moonToxic),
    NamedScript("moon/blooms", &moonBlooms),
    NamedScript("moon/toxic-caves", &toxicCaves),
    NamedScript("moon/aurora", &moonRings),
    NamedScript("moon/kick-frame", &ochreKickFrame),
    NamedScript("biology/fumes", &groundFumes),
    NamedScript("structure/temples", &structureTemples),
    NamedScript("air/monu-bands", &airBands),
    NamedScript("air/trunk", &airIndoors),
    NamedScript("air/board", &airBoard),
    NamedScript("plant/weight", &plantWeight),
    NamedScript("demo/throw", &demoThrow),
    NamedScript("flat/corner", &flatCorner),
    NamedScript("flat/curve", &flatCurve),
    NamedScript("flat/hole", &flatHole),
    NamedScript("flat/items", &flatItems),
    NamedScript("flat/mining", &flatMining),
    NamedScript("flat/crafting", &flatCrafting),
    NamedScript("flat/drop", &flatDrop),
    NamedScript("clone/loop-seconds", &cloneLoopSeconds),
    NamedScript("flat/queue", &flatQueue),
    NamedScript("flat/refund", &flatRefund),
    NamedScript("flat/several", &flatSeveral),
    NamedScript("flat/cancel", &flatCancel),
    NamedScript("flat/sieve", &flatSieve),
    NamedScript("flat/chest", &flatChest),
    NamedScript("flat/chipping", &flatChipping),
    NamedScript("ui/compound-search", &uiCompoundSearch),
    NamedScript("capture/replay", &captureReplay),
    NamedScript("flat/tiers", &flatTiers),
    NamedScript("flat/jump", &flatJump),
    NamedScript("flat/near", &flatNear),
    NamedScript("flat/place", &flatPlace),
    NamedScript("flat/stair", &flatStair),
    NamedScript("flat/stepover", &flatStepover),
    NamedScript("flat/timestep", &flatTimestep),
    NamedScript("flat/walk", &flatWalk),
    NamedScript("flat/wall", &flatWall),
    NamedScript("beacon/home", &beaconHome),
    NamedScript("biology/dosed-climb", &biologyDosedClimb),
    NamedScript("biology/sober", &biologySober),
    NamedScript("biology/tide", &biologyTide),
    NamedScript("biology/rebound", &biologyRebound),
    NamedScript("biology/ember", &biologyEmber),
    NamedScript("biology/heteromer", &biologyHeteromer),
    NamedScript("biology/route", &biologyRoute),
    NamedScript("biology/shield", &biologyShield),
    NamedScript("structure/regions", &structureRegions),
    NamedScript("structure/ruins", &structureRuins),
    NamedScript("biology/every-effect", &biologyEveryEffect),
    NamedScript("biology/tape", &biologyTape),
    NamedScript("biology/keys", &biologyKeys),
    NamedScript("biology/wild-tide", &biologyWildTide),
    NamedScript("biology/wild-mist", &biologyWildMist),
    NamedScript("biology/wild-ember", &biologyWildEmber),
    NamedScript("gene/breed-splice", &geneBreedSplice),
    NamedScript("gene/grow", &geneGrow),
    NamedScript("gene/quickened", &geneQuickened),
    NamedScript("gene/spread", &geneSpread),
    NamedScript("gene/seedbed", &geneSeedbed),
    NamedScript("plant/wild-patch", &wilds.patch),
    NamedScript("plant/wild-reload", &wilds.reload),
    NamedScript("plant/wild-edits", &wilds.edits),
    NamedScript("plant/wild-ochre", &wilds.ochrePace),
    NamedScript("plant/wild-quickened", &wilds.quickened),
    NamedScript("light/open-sky", &lightOpenSky),
    NamedScript("plant/pace-smooth", &plantPaceSmooth),
    NamedScript("light/daylight", &lightDaylight),
    NamedScript("light/own-air-terraces", &lightOwnAir!(settledIn!"terraces", "the terraces")),
    NamedScript("light/own-air-garden", &lightOwnAir!(settledIn!"garden", "the garden")),
    NamedScript("light/own-air-trellis", &lightOwnAir!(settledIn!"trellis", "the trellis")),
    NamedScript("light/own-air-ochre", &lightOwnAir!(onOchre, "Ochre")),
    NamedScript("light/own-air-monu", &lightOwnAir!(onMonu, "Monu")),
    NamedScript("light/own-air-toxic", &lightOwnAir!(onToxicMoon, "the toxic moon")),
    NamedScript("light/tree-deck", &lightTreeDeck),
    NamedScript("gene/harvest", &geneHarvest),
    NamedScript("gene/kept", &geneKept),
    NamedScript("gene/ripening", &geneRipening),
    NamedScript("gene/wild", &geneWild),
    NamedScript("gene/unsorted", &geneUnsorted),
    NamedScript("flat/learning", &flatLearning),
    NamedScript("gene/synthesis", &geneSynthesis),
    NamedScript("gene/compounds", &geneCompounds),
    NamedScript("hidden/climb", &hiddenClimb),
    NamedScript("hollow/terraces", &hollowTerraceClimb),
    NamedScript("hollow/chest", &hollowChest),
    NamedScript("mesh/restored", &meshRestored),
    NamedScript("hidden/reveal-inside", &hiddenRevealInside),
    NamedScript("hidden/unrevealed", &hiddenUnrevealed),
    NamedScript("live/drift", &liveDrift),
    NamedScript("live/edit-kept", &liveEditKept),
    NamedScript("live/far", &liveFar),
    NamedScript("live/fly", &liveFly),
    NamedScript("save/round-trip", &saveRoundTrip),
    NamedScript("save/queue", &saveQueue),
    NamedScript("save/lost-recipe", &saveLostRecipe),
    NamedScript("save/outrun", &saveOutrun),
    NamedScript("save/list", &saveList),
    NamedScript("perception/body", &perceptionBody),
    NamedScript("perception/bands", &perceptionBands),
    NamedScript("perception/shape-seams", &perceptionShapeSeams),
    NamedScript("plant/collector", &plantCollector),
    NamedScript("plant/eat", &plantEat),
    NamedScript("plant/mixtures", &plantMixtures),
    NamedScript("slope/across", &slopeAcross),
    NamedScript("slope/downhill", &slopeDownhill),
    NamedScript("slope/hopping", &slopeHopping),
    NamedScript("slope/steep", &slopeSteep),
    NamedScript("slope/turning", &slopeTurning),
    NamedScript("slope/uphill", &slopeUphill),
    NamedScript("slope/wall", &slopeWall),
    NamedScript("ui/keys", &uiKeys),
    NamedScript("ui/screen-holds", &uiScreenHolds),
    NamedScript("ui/catalog", &uiCatalog),
    NamedScript("ui/trash", &uiTrash),
    NamedScript("creative/pick", &creativePick),
    NamedScript("ui/scenes", &uiScenes),
    NamedScript("ui/fits", &uiFits),
    NamedScript("ui/guide", &uiGuide),
    NamedScript("ui/craftable", &uiCraftable),
    NamedScript("flat/equipment", &flatEquipment),
    NamedScript("structure/straightreachworlds", &straightReachWorlds),
    NamedScript("content/language", &contentLanguage),
    NamedScript("signals/logic", &signalsLogic),
    NamedScript("signals/counter", &signalsCounter),
    NamedScript("signals/display", &signalsDisplay),
    NamedScript("moon/temple", &moonTemple),
    NamedScript("moon/vapor", &toxicVapor),
    NamedScript("moon/haze", &moonHaze),
    NamedScript("clone/goal", &cloneGoal),
    NamedScript("ui/chat", &uiChat),
    NamedScript("worlds/places", &worldPlaces),
    NamedScript("ui/quests", &questSignals),
    NamedScript("moon/ravines", &moonRavines),
    NamedScript("signals/colors", &signalsColors),
    NamedScript("signals/typed", &signalsTyped),
    NamedScript("signals/asleep", &signalsAsleep),
    NamedScript("signals/settings", &signalsSettings),
    NamedScript("signals/marks", &signalsMarks),
    NamedScript("pipes/faster", &pipesFaster),
    NamedScript("structure/straightworlds", &straightWorlds),
    NamedScript("pipes/carry", &pipesCarry),
    NamedScript("biology/wild-meals", &biologyWildMeals),
    NamedScript("lost/far", &lostFar),
    NamedScript("biology/water", &biologyWater),
    NamedScript("biology/sunlight", &biologySunlight),
    NamedScript("terrain/shape", &terrainShape),
    NamedScript("terrain/climate", &terrainClimate),
    NamedScript("light/lamp", &lightLamp),    NamedScript("moon/ochre-caves", &ochreCaves),
    NamedScript("moon/tower-stair", &ochreTowerStair),
    NamedScript("moon/town-walk", &moonTownWalk),
    NamedScript("plant/ochre-weight", &plantOchreWeight),
    NamedScript("air/plain", &airPlain),
    NamedScript("air/moons", &airMoons),
    NamedScript("gene/crosses", &geneCrosses),
    NamedScript("falls/worlds", &fallsWorlds),
    NamedScript("live/remade", &liveRemade),
    NamedScript("perception/eye", &perceptionEye),
    NamedScript("perception/dials", &perceptionDials),
    NamedScript("worlds/every-start",&everyWorldStarts),
    NamedScript("worlds/spawn-point", &worldsSpawnPoint),
    NamedScript("ui/cheats", &uiCheats),
    NamedScript("structure/arbor", &climbing!("arbor", 2.5f, SpawnCheck.checked)),
    NamedScript("structure/arbortop", &structureArborTop),
    NamedScript("structure/arborbench", &structureArborBench),
    NamedScript("structure/arch", &climbing!("crown", 1.8f, SpawnCheck.skipped)),
    NamedScript("structure/axis", &structureAxis),
    NamedScript("structure/babel", &climbing!("babel", 1.2f, SpawnCheck.checked)),
    NamedScript("structure/backrooms", &structureBackrooms),
    NamedScript("structure/backroomsbasement", &climbing!("basement", 0.2f, SpawnCheck.skipped)),
    NamedScript("structure/backroomsstairs", &climbing!("backroomsstairs", 0.25f, SpawnCheck.skipped)),
    NamedScript("structure/backroomsworld", &structureBackroomsWorld),
    NamedScript("structure/chain", &structureChain),
    NamedScript("structure/city", &structureCity),
    NamedScript("structure/crown", &structureCrown),
    NamedScript("structure/endless", &structureEndless),
    NamedScript("structure/hamlet", &structureHamlet),
    NamedScript("structure/inlay", &structureInlay),
    NamedScript("structure/portrule", &structurePortRule),
    NamedScript("structure/portroll", &structurePortRoll),
    NamedScript("structure/portfaces", &structurePortFaces),
    NamedScript("structure/cityport", &structureCityPort),
    NamedScript("structure/overreach", &structureOverreach),
    NamedScript("structure/backgrowth", &structureBackgrowth),
    NamedScript("structure/cousins", &structureCousins),
    NamedScript("use/turns", &useTurns),
    NamedScript("use/clone", &useClone),
    NamedScript("clone/copies", &useSpoolCopies),
    NamedScript("ship/bus-rooms", &shipBusRooms),
    NamedScript("ship/bus-card", &shipBusCard),
    NamedScript("ship/two-hands", &shipTwoHands),
    NamedScript("ship/doors", &shipDoors),
    NamedScript("tags/reader", &tagsReader),
    NamedScript("signs/lettering", &signsLettering),
    NamedScript("trunk/numbers", &trunkLandingNumbers),
    NamedScript("ship/pivot-rooms", &shipPivotRooms),
    NamedScript("structure/twoedges", &structureTwoEdges),
    NamedScript("structure/cavenetwork", &structureCaveNetwork),
    NamedScript("structure/cavewalk", &structureCaveWalk),
    NamedScript("structure/cavefloor", &structureCaveFloor),
    NamedScript("structure/mouthstair", &caveMouth!("stair", "A stair sinkhole is a way into the caves that can be walked: from outside, a body goes down its treads into a passage of the network and comes back up.")),
    NamedScript("structure/mouthpit", &caveMouth!("pit", "A collapsed pit has a ramp of rubble round its wall that can be walked: from the rim a body goes down it into a passage of the network and comes back up.")),
    NamedScript("structure/mouthgully", &caveMouth!("gully", "A gully is a slot cut into the ground whose floor slopes down one side and back down the other: a body walks down it from the open into a passage of the network and comes back up.")),
    NamedScript("structure/mouthadit", &caveMouth!("adit", "A hillside mouth is a level way into a slope: from the low ground a body walks into the hill, down the ramp inside into a passage of the network, and comes back out.")),
    NamedScript("structure/latticeconnected", &structureLatticeConnected),
    NamedScript("structure/lattice", &structureLattice),
    NamedScript("structure/library", &structureLibrary),
    NamedScript("structure/libraryendless", &structureLibraryEndless),
    NamedScript("structure/librarylive", &structureLibraryLive),
    NamedScript("structure/libraryflight", &structureLibraryFlight),
    NamedScript("structure/librarynohole", &structureLibraryNoHole),
    NamedScript("structure/librarypress", &structureLibraryPress),
    NamedScript("structure/librarybench", &structureLibraryBench),
    NamedScript("structure/librarystaff", &structureLibraryStaff),
    NamedScript("library/copy-room", &libraryCopyRoom),
    NamedScript("library/collate", &libraryCollate),
    NamedScript("structure/palace", &climbing!("palace", 0.35f, SpawnCheck.checked)),
    NamedScript("structure/risen", &risen!("stair tower plain city one-way", 1.5f, "base:concrete", "the risen city's paved lot")),
    NamedScript("structure/road", &structureRoad),
    NamedScript("structure/spiral", &risen!("stair spiral plain city one-way", 1.5f, "base:concrete", "the spiral's landing")),
    NamedScript("structure/straight", &straightFlight!(STRAIGHT_SCENE)),
    NamedScript("structure/hall", &risen!("stair hall plain city one-way", 1.5f, "base:concrete", "the stair hall's landing")),
    NamedScript("structure/paired", &risen!("stair paired plain city one-way", 1.5f, "base:concrete", "the paired connector's landing")),
    NamedScript("structure/stacked", &risen!("stair tower backrooms city one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stackedrooms", &risen!("stair tower backrooms backrooms one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stairs", &climbing!("tower", 2.5f, SpawnCheck.skipped)),
    NamedScript("structure/tower", &structureTower),
    NamedScript("structure/trail", &structureTrail),
    NamedScript("structure/tripcity", &roundTrip!("stair tower plain city round-trip", Place.risenCity)),
    NamedScript("structure/tripwild", &roundTrip!("stair tower plain wild round-trip", Place.risenWilds)),
    NamedScript("structure/triprooms", &roundTrip!("stair tower plain backrooms round-trip", Place.risenBackrooms)),
    NamedScript("structure/tripstacked", &roundTrip!("stair tower backrooms backrooms round-trip")),
    NamedScript("structure/tripcities", &roundTrip!("stair tower city city round-trip")),
    NamedScript("structure/tripwildwild", &roundTrip!("stair tower wild wild round-trip")),
    NamedScript("structure/tripspiral", &roundTrip!("stair spiral plain wild round-trip")),
    NamedScript("structure/tripstraight", &straightFlight!("stair straight plain wild round-trip")),
    NamedScript("structure/straightreach", &straightReach),
    NamedScript("structure/tripstraightcity", &straightFlight!("stair straight city city round-trip")),
    NamedScript("structure/triphall", &roundTrip!("stair hall city city round-trip")),
    NamedScript("structure/triphallwild", &roundTrip!("stair hall wild wild round-trip")),
    NamedScript("structure/tripspiralwild", &roundTrip!("stair spiral wild city round-trip")),
    NamedScript("structure/trippaired", &roundTrip!("stair paired wild backrooms round-trip")),
    NamedScript("structure/trippairedwild", &roundTrip!("stair paired wild wild round-trip")),
    NamedScript("structure/treetrunk", &structureTreetrunk),
    NamedScript("structure/wild", &risen!("stair tower plain wild one-way", 2.0f, "base:concrete", "the connector's landing")),
    NamedScript("structure/caves", &structureCaves),
    NamedScript("structure/caveskin", &cavesSkin),
    NamedScript("structure/sinkhole", &structureSinkhole),
    NamedScript("structure/well", &structureWell),
    NamedScript("structure/vaultwell", &structureVaultWell),
    NamedScript("structure/citycaves", &caveStack!("city", 2.85f, "base:water", "base:silty-loam", "Under a city the caves three edges down are a cistern: water lies on the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.")),
    NamedScript("structure/backroomscaves", &caveStack!("backrooms", 3.85f, "base:lava", "base:glass", "Under the backrooms the caves four edges down are a boiler room: lava lies in the chamber a well passes there, and none of the glass beams an open cave has at that depth.")),
    NamedScript("structure/vaultscaves", &caveStack!("vaults", 2.85f, "base:red-sandstone", "base:silty-loam", "Under the vaults the caves three edges down are a reliquary: red sandstone is laid in the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.")),
    NamedScript("structure/wellstair", &structureWellStair),
    NamedScript("structure/wellflight", &wellFlight!("backrooms", "base:concrete")),
    NamedScript("structure/vaultwellflight", &wellFlight!("vaults", "base:marble")),
    NamedScript("structure/citywellflight", &wellFlight!("city", "base:steel")),
    NamedScript("structure/wildwellflight", &wildWellFlight!("base:spruce-wood")),    NamedScript("structure/latticeflight", &structureLatticeFlight),
    NamedScript("structure/voidflight", &structureVoidFlight),
    NamedScript("structure/void", &structureVoid),
    NamedScript("structure/maze", &structureMaze),
    NamedScript("structure/window", &structureWindow),
    NamedScript("structure/shield", &structureShield),
    NamedScript("structure/waydown", &structureWayDown),
    NamedScript("structure/gallery", &structureGallery),
    NamedScript("structure/forcedroute", &structureForcedRoute),
    NamedScript("structure/vertexmarks", &structureVertexMarks),
    NamedScript("structure/footprint", &structureFootprint!("")),
    NamedScript("structure/footprintcity", &structureFootprint!("city")),
    NamedScript("structure/footprintbackrooms", &structureFootprint!("backrooms")),
    NamedScript("structure/footprintlibrary", &structureFootprint!("library")),
    NamedScript("structure/footprintvaults", &structureFootprint!("vaults")),
    NamedScript("structure/footprintcaves", &structureFootprint!("caves")),
    NamedScript("structure/footprintlattice", &structureFootprint!("lattice")),
    NamedScript("structure/footprintterraces", &structureFootprint!("terraces")),
    NamedScript("structure/footprintgarden", &structureFootprint!("garden")),
    NamedScript("structure/footprinttrellis", &structureFootprint!("trellis")),    NamedScript("structure/vaults", &climbing!("vaults", 0.35f, SpawnCheck.checked)),
    NamedScript("structure/hiddenvaults", &structureHiddenVaults),
    NamedScript("structure/citytunnel", &structureCityTunnel),
    NamedScript("structure/subwaystation", &structureSubwayStation),
    NamedScript("structure/subwaymezzanine", &structureSubwayMezzanine),
    NamedScript("structure/subwaywalk", &structureSubwayWalk),
    NamedScript("structure/subwaytransfer", &structureSubwayTransfer),
    NamedScript("structure/shallowplatform", &structureShallowPlatform),
    NamedScript("structure/subwaywell", &structureSubwayWell),
    NamedScript("structure/subwaythrough", &structureSubwayThrough),
    NamedScript("structure/subwayunder", &structureSubwayUnder),
    NamedScript("structure/subwayabandoned", &structureSubwayAbandoned),
    NamedScript("structure/streets", &structureStreets),
    NamedScript("structure/stackedstreets", &structureStackedStreets),
    NamedScript("structure/watchtower", &structureWatchtower),
    NamedScript("structure/sealedair", &structureSealedAir),
    NamedScript("structure/librarycatalog", &structureLibraryCatalog),
    NamedScript("structure/libraryrumor", &rumorIn!("library", "A pamphlet in the library holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.")),
    NamedScript("structure/babelrumor", &rumorIn!("babel", "A pamphlet lies in Babel and holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.")),
    NamedScript("gene/catalog", &catalogShelf),
    NamedScript("structure/hiddenvaultsclimb", &structureHiddenVaultsClimb),
    NamedScript("content/hooks", &contentHooks),
    NamedScript("move/dolly", &moveDolly),
    NamedScript("perception/ore-sight", &sightOre),
    NamedScript("structure/finds", &structureFinds),
    NamedScript("ship/lattice", &shipLattice),
    NamedScript("ship/slow-bands", &shipSlowBands),
    NamedScript("ship/mast", &shipMast),
    NamedScript("ship/stacking", &shipStacking),
    NamedScript("ship/connected", &shipConnected),
    NamedScript("ship/default-world", &shipDefaultWorld),
    NamedScript("ship/foot", &shipFoot),
    NamedScript("ship/endless", &shipEndless),
    NamedScript("ship/order", &shipOrder),
    NamedScript("ship/other-trunk", &shipOtherTrunk),
    NamedScript("ship/other-order", &shipOtherOrder),
    NamedScript("ship/aisles", &shipAisles),
    NamedScript("ship/side-rooms", &shipSideRooms),
    NamedScript("ship/down", &shipDown),
    NamedScript("ship/found", &shipFound),
    NamedScript("ship/default-climb", &shipDefaultClimb),
    NamedScript("ship/hike", &shipHike),
    NamedScript("ship/shops", &shipShops),
    NamedScript("ship/bays", &shipBays),
    NamedScript("trunk/weight", &trunkWeight),
    NamedScript("trunk/hull", &trunkHull),
    NamedScript("zones/jump", &zonesJump),
    NamedScript("zones/wall", &zonesWall),
    NamedScript("zones/conditioning", &bodyConditioning),
    NamedScript("zones/strip", &bodyStrip),
    NamedScript("zones/turnsick", &zonesTurnsick),
    NamedScript("zones/spool", &zonesSpool),
    NamedScript("zones/ramp", &zonesRamp),
    NamedScript("zones/clone", &zonesClone),
    NamedScript("zones/float", &zonesFloat),
    NamedScript("clone/walk", &cloneWalk),
    NamedScript("clone/inventory", &cloneInventory),
    NamedScript("clone/unlimited", &cloneUnlimited),
    NamedScript("clone/mine", &cloneMine),
    NamedScript("clone/place", &clonePlace),
    NamedScript("clone/open", &cloneOpen),
    NamedScript("clone/living", &cloneLiving),
    NamedScript("clone/spool", &cloneSpool),
    NamedScript("clone/breaks-spool", &cloneBreaksSpool),
    NamedScript("clone/tools", &cloneTools),
    NamedScript("clone/spool-modes", &cloneSpoolModes),
    NamedScript("lost/route", &lostRoute),
    NamedScript("lost/marks", &lostMarks),
    NamedScript("falls/bottom", &fallsBottom),
    NamedScript("falls/default", &fallsDefault),
    NamedScript("falls/terraces", &fallsSky!("terraces")),
    NamedScript("falls/garden", &fallsSky!("garden")),
    NamedScript("falls/trellis", &fallsSky!("trellis")),
    NamedScript("creative/sights", &creativeSights),
    NamedScript("creative/library-rarity", &libraryRarity),
    NamedScript("move/glide-ending", &glideEnding),
    NamedScript("staircases/always-up", &staircases.alwaysUp),
    NamedScript("staircases/three-downs", &staircases.threeDowns),
    NamedScript("staircases/mobius", &staircases.mobius),
    NamedScript("tilt/flip", &tilt.flip),
    NamedScript("tilt/ground", &tilt.ground),
    NamedScript("tilt/lodestone", &tilt.lodestone),
    NamedScript("tilt/repeller", &tilt.repeller),
    NamedScript("tilt/saved", &tilt.saved),
    NamedScript("tilt/plumb", &tilt.plumb),
    NamedScript("escher/descend", &escher.descend),
    NamedScript("escher/ascend", &escher.ascend),
    NamedScript("escher/axis", &escher.axisOpen),
    NamedScript("canopy/root-island", &canopy.rootIsland),
    NamedScript("canopy/islands", &canopy.islandShare),
    NamedScript("canopy/worlds", &canopy.startInWorlds),
    NamedScript("canopy/climb", &canopy.climbConnector),
    NamedScript("canopy/worlds-climb", &canopy.climbInWorlds),
    NamedScript("zones/ship-spins", &shipSpins),
    NamedScript("escher/worlds", &escher.inWorlds),
    NamedScript("escher/under-backrooms", &escher.onlyUnderBackrooms),
    NamedScript("escher/drop", &escher.dropFromBackrooms),
    NamedScript("escher/staircases", &escher.sownStaircases),
    NamedScript("escher/staircase-door", &escher.intoStaircase),
    NamedScript("escher/three-downs", &escher.threeDownsInEscher),    NamedScript("canopy/from-start", &canopy.walkFromStart),    NamedScript("canopy/stacked", &canopy.climbStackedHut),
    NamedScript("canopy/hamlet", &canopy.enterCottage),
    NamedScript("canopy/perch", &canopy.standOnPerch),
    NamedScript("canopy/riser-climb", &canopy.climbFromCanopy),
    NamedScript("arbor/balcony", &canopy.crossBalcony),
    NamedScript("arbor/vines", &canopy.deckVines),
    NamedScript("arbor/hut", &canopy.enterDeckHut),
    NamedScript("trees/census", &canopy.treeCensus),
    NamedScript("canopy/bridge", &canopy.crossBridge),    NamedScript("canopy/risers", &canopy.rareRisers),    NamedScript("systems/lens-truth", &truths.lensTruth),    NamedScript("systems/assay", &systems.assay),
    NamedScript("systems/drip", &systems.drip),
    NamedScript("systems/place-dose", &systems.placeDose),
    NamedScript("systems/lasting", &systems.lasting),
    NamedScript("systems/clone-body", &systems.cloneBody),
    NamedScript("systems/found-spools", &systems.foundSpools),
    NamedScript("systems/tags", &systems.tagArchaeology),
    NamedScript("systems/sky", &systems.sky),
    NamedScript("moons/car", &moons.car),
    NamedScript("moons/lift", &moons.lift),
    NamedScript("moons/spin", &moons.spin),
    NamedScript("moons/ring-ice", &moons.ringIce),
    NamedScript("moons/staged-ascent", &moons.stagedAscent),
    NamedScript("moons/glide", &moons.glide),
    NamedScript("moons/terraces", &moons.terraces),
    NamedScript("moons/tide", &moons.tide),
    NamedScript("moons/needle", &moons.needle),
    NamedScript("moons/vault", &moons.vault),
    NamedScript("moons/vapor", &moons.vapor),
    NamedScript("moons/blooms", &moons.blooms),
    NamedScript("moons/ladder", &moons.ladder),
    NamedScript("moons/three-moons", &moons.threeMoons),
    NamedScript("moons/three-moon-journey", &moons.threeMoonJourney),
    NamedScript("light/valley", &lightValley),
];

enum Speed OUTRUN_SPEED = Speed(3.0f);
enum double OUTRUN_SECONDS = 4;

float largestDifference(Shift!float a, Shift!float b) {
    float most = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            most = higherOf(most, fabs(a.m.c[column][row] - b.m.c[column][row]));
        }
    }
    return most;
}

void saveOutrun(ref Script world) {
    world.defaultWorld();
    world.live();
    world.mode(MovementMode.noclip);
    world.game.character.noclipSpeed = OUTRUN_SPEED;
    world.hold(Key.forward);
    world.wait(OUTRUN_SECONDS);
    world.release(Key.forward);
    Position before = world.game.characterState.position;
    Writer writer;
    writeGame(world.game, writer);
    Worldgen worldgen = world.game.world.graph.worldgen;
    world.game.rebuildWorld(worldgen);
    world.game.startOver();
    SaveData saved;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, saved);
    world.check(problem is null, "the save written while outrunning the loading could not be read: it %s", problem);
    if (problem is null) {
        applyEdits(world.game, saved);
        StructureProblem placed = placeStructure(world.game);
        world.check(!placed.isPresent, "%s", placed.text.ptr);
        applyState(world.game, saved);
        Position after = world.game.characterState.position;
        float apart = largestDifference(before.local, after.local);
        world.link(Topic.saves, Topic.world, "A game saved while the body outruns the loading of the world comes back with the body where it was: in the same node, its frame the same.", after.node == before.node && apart < 1e-4f, Measure.of("seconds flown at full speed first", OUTRUN_SECONDS), Measure.of("same node", after.node == before.node), Measure.of("largest difference in its frame", apart));
    }
    saved.release();
    writer.bytes.release();
}

enum uint OLDER_SAVE_FORMAT = 16;

void saveList(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(1);
    Writer writer;
    writeGame(world.game, writer);
    Maybe!SaveEntry first = entryOf("plane-1", writer.bytes.slice());
    world.check(first.exists && first.value.state == SaveState.playable, "a save just written does not list as playable");
    if (!world.isFailed) {
        world.check(first.value.worldName() == "plane" && first.value.rules == world.game.rules && first.value.time == world.game.time, "the listed save says %.*s, %s mode, %.2fs played", cast(int) first.value.worldName().length, first.value.worldName().ptr, textFor(first.value.rules == Rules.creative, "creative", "survival"), cast(double) first.value.time.value);
        Array!SaveEntry saves;
        saves.append(first.value);
        SaveName next = freshName(saves.slice(), "plane");
        world.check(next.slice() == "plane-2", "the next fresh name after plane-1 is %.*s", cast(int) next.length, next.text.ptr);
        SaveEntry newer = first.value;
        newer.name = next;
        newer.savedAt = first.value.savedAt + 1;
        saves.append(newer);
        MaybeIndex!uint latest = latestOf(saves.slice(), "plane", world.game.rules);
        world.check(latest == MaybeIndex!uint.of(1), "the latest plane save is not the newer one");
        Rules other = Rules.creative;
        if (world.game.rules == Rules.creative) {
            other = Rules.survival;
        }
        world.check(!latestOf(saves.slice(), "plane", other).exists, "a save of the other mode was taken as the latest");
        (cast(SaveHeader*) writer.bytes.ptr).format = OLDER_SAVE_FORMAT;
        Maybe!SaveEntry older = entryOf("plane-old", writer.bytes.slice());
        world.check(older.exists && older.value.state == SaveState.otherVersion, "a save of an older format does not list as from another version");
        world.game.worlds.saves.release();
        world.game.worlds.saves = saves;
        world.game.openScreen(Screen.menu);
        Hud hud;
        Controls controls = Controls.make();
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint listed = hotspotsOf(hud, UiKind.pickSave);
        world.claim(Topic.screens, "The menu lists every saved world, each as one row to pick.", listed == saves.length, Measure.of("saves", saves.length), Measure.of("rows to pick", listed));
        hud.release();
    }
    writer.bytes.release();
}

enum string WAY_DOWN_WOOD = "base:spruce-wood";
enum int WAY_DOWN_DECK_LOW = -6;
enum int WAY_DOWN_DECK_HIGH = 5;
enum uint WAY_DOWN_LEAST_DECK = 72;
enum uint WAY_DOWN_MOST_SITES = 600;
enum float WAY_DOWN_DEEPEST_EDGES = 5;

uint deckCellsAt(ref Script world, SiteFrame up, int z) {
    world.game.generateWithin(walk.cellPosition(world, up, 0, 0, z), Length(walk.TREAD_REACH_CELLS * 2 * world.game.blockLength().value));
    uint found = 0;
    foreach (x; WAY_DOWN_DECK_LOW .. WAY_DOWN_DECK_HIGH + 1) {
        foreach (y; WAY_DOWN_DECK_LOW .. WAY_DOWN_DECK_HIGH + 1) {
            if (walk.isMaterial(walk.generatedAt(world, walk.cellPosition(world, up, x, y, z)), WAY_DOWN_WOOD)) {
                found += 1;
            }
        }
    }
    return found;
}

void structureWayDown(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint deck = 0;
    float crust = 0;
    while (deck < WAY_DOWN_LEAST_DECK && next < count && next < WAY_DOWN_MOST_SITES) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        crust = graph.view.ensureUndersideAt(ROOT, walk.ensureVertex(*graph, site)) / graph.view.edgeOf();
        if (crust < WAY_DOWN_DEEPEST_EDGES) {
            deck = deckCellsAt(world, graph.view.turnSite(site, Turn.pitchUp), -cast(int) ceil(crust) * cells);
        }
        if (count + 3 <= walk.MOST_PORT_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.claim(Topic.structures, "Under the default world a way down from the caves, a drain or a well, comes out where the rock ends: under one of the ground vertices nearest spawn, the first vertex past the rock's underside carries a deck of their wood.", deck >= WAY_DOWN_LEAST_DECK, Measure.of("ground vertices searched", next), Measure.of("deck cells of the wood found", deck), Measure.of("rock ends this many edges down there", crust));
}

enum ulong GALLERY_SALT = 0x47_414C_4C59;
enum double GALLERY_ODDS = 0.15;
enum ulong GALLERY_MIX = 0x2545F4914F6CDD1D;
enum uint GALLERY_FOLD = 31;
enum uint GALLERY_UNIT_SHIFT = 40;
enum double GALLERY_UNIT_STEPS = 1 << 24;
enum double GALLERY_LEAST_DEPTH = 1.95;
enum double GALLERY_ROCK_MARGIN = 0.5;
enum double GALLERY_GRADE = 0.5;
enum float GALLERY_SEARCH = 1.2f;

double galleryRoll(ulong hash) {
    ulong value = (hash ^ GALLERY_SALT) * GALLERY_MIX;
    value ^= value >> GALLERY_FOLD;
    value *= GALLERY_MIX;
    value ^= value >> GALLERY_FOLD;
    return (value >> GALLERY_UNIT_SHIFT) / GALLERY_UNIT_STEPS;
}

bool isGalleryEnd(ref Graph graph, Position at) {
    float edge = graph.view.edgeOf();
    double depth = -graph.view.ensurePlaneHeight(ROOT, at) / edge;
    double crust = graph.view.ensureUndersideAt(ROOT, at) / edge;
    return depth >= GALLERY_LEAST_DEPTH && depth <= crust - GALLERY_ROCK_MARGIN;
}

void structureGallery(ref Script world) {
    world.defaultWorld();
    Maybe!Position deep = walk.ensureUnderGround(world, walk.Beneath.rock);
    world.check(deep.exists, "found no place under the default world's ground still in rock");
    if (!world.isFailed) {
        world.game.generateWithin(deep.value, Length(GALLERY_SEARCH));
        Graph* graph = &world.game.world.graph;
        float edge = graph.view.edgeOf();
        int cells = edgeCells(graph.layout.dimension);
        uint galleries = 0;
        uint hollow = 0;
        foreach (slot; 0 .. graph.slotCount) {
            if (graph.nodeAt(slot).hasState) {
                foreach (site; graph.view.edgeSitesOf(slot)) {
                    if (galleryRoll(graph.view.ensureSiteHash(site, SitePart.line)) < GALLERY_ODDS) {
                        Position near = walk.columnPosition(world, site, 0, 0, 0);
                        Position far = walk.columnPosition(world, site, 0, 0, cells);
                        float rise = graph.view.ensurePlaneHeight(ROOT, far) - graph.view.ensurePlaneHeight(ROOT, near);
                        if (fabs(rise) < GALLERY_GRADE * edge && isGalleryEnd(*graph, near) && isGalleryEnd(*graph, far)) {
                            Position middle = walk.cellPosition(world, site, 0, 0, cells / 2);
                            Maybe!Material held = walk.generatedAt(world, middle);
                            if (held.exists) {
                                galleries += 1;
                                if (held.value == Material.none) {
                                    hollow += 1;
                                }
                            }
                        }
                    }
                }
            }
        }
        world.claim(Topic.structures, "Under the default world a line of edges that rolls a gallery is a tunnel through the rock: on every such edge deep inside the rock near spawn, the cell at the middle of the edge is air.", galleries > 0 && hollow == galleries, Measure.of("gallery edges found", galleries), Measure.of("hollow at the middle", hollow));
    }
}

enum uint VERTEX_MARK_CELLS = 4;

size_t loadedCellsOf(ref Script world, Material wanted) {
    const(Graph)* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    size_t count = 0;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                foreach (cell; 0 .. dimension * dimension * dimension) {
                    if (graph.chunks.at(chunk).voxels.at(cell) == wanted) {
                        count += 1;
                    }
                }
            }
        }
    }
    return count;
}

void structureVertexMarks(ref Script world) {
    Material mark = materialNamed("base:limestone");
    world.plane(degrees(0));
    walk.spawn(world);
    size_t bare = loadedCellsOf(world, mark);
    world.structure("vertexmarks");
    walk.spawn(world);
    size_t marked = loadedCellsOf(world, mark);
    world.claim(Topic.structures, "A world's vertex tile runs at the ground's vertices: a rig whose vertex tile stands a four cell column of limestone on each leaves limestone near spawn in whole columns, where the bare ground has none.", bare == 0 && marked > 0 && marked % VERTEX_MARK_CELLS == 0, Measure.of("limestone cells on bare ground", bare), Measure.of("limestone cells under the rig", marked), Measure.of("columns", marked / VERTEX_MARK_CELLS));
}

void structureFootprint(string name)(ref Script world) {
    footprintCensus = Census.counting;
    footprintTotal = FootprintCount.init;
    if (name.length == 0) {
        world.defaultWorld();
    } else {
        world.structure(name);
    }
    walk.spawn(world);
    FootprintCount count = footprintTotal;
    footprintCensus = Census.off;
    world.claim(Topic.structures, "Every brush a tile paints near where a world starts lies on a line through one of that tile's own vertices: an edge tile's two ends within the span of edges the brush covers, a face tile's five corners within eight edges beyond that span, a ground's foot tile its foot within the edges that ground rose.", count.brushes > 0 && count.strays == 0, Measure.of("world", name), Measure.of("brushes counted", count.brushes), Measure.of("brushes on no line through the tile's vertices", count.strays));
}

enum float FORCED_ROUTE_BELOW_EDGES = 0.5f;
enum float FORCED_ROUTE_SLACK_EDGES = 0.5f;
enum size_t LEAST_FORCED_STOPS = 3;

void structureForcedRoute(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    float edge = graph.view.edgeOf();
    Array!Position path;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        Position at = walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
        if (graph.view.ensurePlaneHeight(ROOT, at) < -FORCED_ROUTE_BELOW_EDGES * edge) {
            path.append(at);
        }
    }
    world.check(path.length >= LEAST_FORCED_STOPS, "the default world's route has %zu stops under the ground, too few for a route down through its caves", path.length);
    if (!world.isFailed) {
        size_t walked = path.length - 2;
        standAt(world, path.ptr[0]);
        size_t reached = climb.followPath(world, path.slice()[0 .. walked]);
        world.claim(Topic.structures, "The drain route can be walked: from the first passage under the sinkhole the character gets to every stop short of the chute by its own steps and jumps.", reached == walked, Measure.of("stops to walk", walked), Measure.of("stops reached", reached));
        world.mode(MovementMode.noclip);
        world.game.placeAt(path.ptr[path.length - 2], Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS + walk.SETTLE_SECONDS);
        Position at = world.game.characterState.position;
        float depth = -graph.view.ensurePlaneHeight(ROOT, at);
        float underside = graph.view.ensureUndersideAt(ROOT, at);
        world.claim(Topic.structures, "Near spawn the default world lays a route from a sinkhole's chamber down through its caves to a drain: a body let go at the top of that drain's chute falls through it and stands where the rock ends, within half an edge of the underside.", world.isOnGround() && fabs(depth - underside) < FORCED_ROUTE_SLACK_EDGES * edge, Measure.of("stops under the ground", path.length), Measure.of("standing on", walk.nameOf(walk.lookBelow(world))), Measure.of("depth in edges", depth / edge), Measure.of("underside there in edges", underside / edge));
        world.passage(Place.caves, Place.underRock, Way.fell, world.isOnGround() && fabs(depth - underside) < FORCED_ROUTE_SLACK_EDGES * edge);
    }
    path.release();
}

uint placesOf(ref Script world, Position from, string material) {
    if (walk.nearestAround(world, from, materialNamed(material)).exists) {
        return 1;
    } else {
        return 0;
    }
}

void caveStack(string name, float edges, string own, string open, string law)(ref Script world) {
    world.structure(name);
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(port.value, Length(-edges * world.game.world.graph.view.edgeOf()));
        Position chamber = world.game.characterState.position;
        uint found = placesOf(world, chamber, own);
        uint other = placesOf(world, chamber, open);
        world.claim(Topic.structures, law, found == 1 && other == 0, Measure.of("edges down the well", edges), Measure.of("its own material", own), Measure.of("found within reach", found), Measure.of("the open caves' material", open), Measure.of("found within reach of it", other));
    }
}

enum string WATCH_LAMP = "worlds:watch-lamp";
enum uint WATCH_RINGS = 8;

void structureWatchtower(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(WATCH_LAMP), WATCH_RINGS);
    float above = 0;
    if (found.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        above = world.altitude().value;
    }
    world.claim(Topic.structures, "Watchtowers stand on raised ground in the default world: a watch lamp burns at one within a few hops of spawn, on the surface and not in a cave.", found.exists && above > 0, Measure.of("hops searched", WATCH_RINGS), Measure.of("lamp this far above the ground plane", above));
}

enum float SEALED_DIVE = 2.6f;
enum float SEALED_REACH = 0.1f;

float sealedGainHere(ref Script world) {
    world.game.generateWithin(world.game.characterState.position, Length(SEALED_REACH));
    Graph* graph = &world.game.world.graph;
    return sealedGainAt(*graph, graph.slotOf(world.game.characterState.position.node).value).value;
}

void structureSealedAir(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    float surface = sealedGainHere(world);
    world.mode(MovementMode.noclip);
    world.press(SEALED_DIVE / walk.NOCLIP_SPEED, Key.down);
    float sealed = sealedGainHere(world);
    world.claim(Topic.air, "Sealed means kept: under a built ground, below where its sealed caves begin, a collector gathers the air at the sealed gain, and on the street above it at none.", surface == 1 && sealed == SEALED_GAIN.value, Measure.of("gain on the street", surface), Measure.of("gain this far down", SEALED_DIVE), Measure.of("gain there", sealed), Measure.of("the sealed gain", SEALED_GAIN.value));
}

immutable ubyte[4] SHELF_FRAGMENTS = [1, 3, 5, 6];
immutable uint[4] SHELF_CELLS = [0, 5, 13, 21];

void catalogShelf(ref Script world) {
    Molecule shape = conjugated(Molecule.init);
    foreach (index, cell; SHELF_CELLS) {
        shape = shape.withFragment(cell, Fragment.of(SHELF_FRAGMENTS[index]));
    }
    char[CALL_DIGITS] call = callNumber(shape);
    uint same = 0;
    foreach (rotation; 0 .. ROTATION_COUNT) {
        if (callNumber(rotated(shape, rotation)) == call) {
            same += 1;
        }
    }
    world.claim(Topic.chemistry, "A compound's shelf in the catalog does not depend on how it is turned: all 24 turnings of a shape read the same call number.", same == ROTATION_COUNT, Measure.of("turnings with the same call number", same), Measure.of("turnings", ROTATION_COUNT));
}

enum uint CATALOG_RINGS = 12;
enum float CATALOG_FLOOR = 0.45f;
enum float CATALOG_LIFT = 0.06f;

void structureLibraryCatalog(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(CATALOG_FLOOR / walk.NOCLIP_SPEED, Key.down);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed("pharmacology:catalog"), CATALOG_RINGS);
    world.check(found.exists, "no catalog stands within %u hops of the library's start", CATALOG_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.interact();
        world.step();
        world.claim(Topic.structures, "The library's atriums hold a catalog: the nearest one opens its desk where it stands.", world.game.screen == Screen.machine && world.game.machineScreen == catalogScreen, Measure.of("hops searched", CATALOG_RINGS));
    }
}

enum string PAMPHLET = "game:pamphlet";
enum uint PAMPHLET_RINGS = 12;

uint noticedCount(ref Script world) {
    uint count = 0;
    foreach (index; 0 .. insights().length) {
        if (world.game.noticed.has(cast(uint) index)) {
            count += 1;
        }
    }
    return count;
}

void rumorIn(string name, string law)(ref Script world) {
    world.structure(name);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(PAMPHLET), PAMPHLET_RINGS);
    world.check(found.exists, "no pamphlet lies within %u hops of the start of %s", PAMPHLET_RINGS, name.ptr);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        uint before = noticedCount(world);
        world.interact();
        world.step();
        uint once = noticedCount(world);
        world.interact();
        world.step();
        uint twice = noticedCount(world);
        world.claim(Topic.learning, law, once == before + 1 && twice == once && world.game.screen == Screen.none && world.game.aim.kind == AimKind.readable, Measure.of("hops searched", PAMPHLET_RINGS), Measure.of("noticed before", before), Measure.of("after one reading", once), Measure.of("after two", twice));
    }
}

enum string MIST_FAMILY = "base:mist";
enum string TIDE_FAMILY = "base:tide";
enum string EMBER_FAMILY = "base:ember";
enum string SEEN_TIDE = "pharmacology:seen-tide";
enum uint OPENS_MIST = 0;
enum uint OPENS_SWAY = 1;
enum double DOSE_ONSET = 4;

float familyLevel(ref Script world, string family) {
    Ratio[SIGNAL_COUNT] signals = organism(world.game).signaling.signals();
    Perception made = felt(Perception.init, signals[]);
    return made.levelOf(senseNamed(family).value).value;
}

void biologyTide(ref Script world) {
    world.plane(degrees(0));
    float sober = familyLevel(world, TIDE_FAMILY);
    organism(world.game).dose(starterDoses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    float mist = familyLevel(world, MIST_FAMILY);
    float tide = familyLevel(world, TIDE_FAMILY);
    bool journaled = world.game.noticed.has(insightNamed(SEEN_TIDE).id);
    world.claim(Topic.learning, "Seeing a hidden family for the first time puts it in the journal: the dose that shows tide adds the entry about the tide.", journaled, Measure.of("insight", SEEN_TIDE));
    world.link(Topic.body, Topic.perception, "Tide shows to a body whose mist signal is held below rest: a dose that opens sway pushes mist down, and the tide family's level passes the line where a family is revealed while the mist family's stays under it.", sober < REVEAL_ON_LEVEL && tide > REVEAL_ON_LEVEL && mist < REVEAL_ON_LEVEL, Measure.of("tide level sober", sober), Measure.of("seconds after the dose", DOSE_ONSET), Measure.of("tide level", tide), Measure.of("mist level", mist), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum uint REBOUND_DOSES = 9;
enum double REBOUND_GAP = 20;
enum double REBOUND_WATCH = 300;
enum double REBOUND_TICK = 2;

void biologyRebound(ref Script world) {
    world.plane(degrees(0));
    float most = -float.infinity;
    foreach (_; 0 .. REBOUND_DOSES) {
        organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
        world.wait(REBOUND_GAP);
        most = higherOf(most, familyLevel(world, TIDE_FAMILY));
    }
    float after = -float.infinity;
    double at = 0;
    double waited = 0;
    while (waited < REBOUND_WATCH) {
        world.wait(REBOUND_TICK);
        waited += REBOUND_TICK;
        float level = familyLevel(world, TIDE_FAMILY);
        if (level > after) {
            after = level;
            at = waited;
        }
    }
    world.link(Topic.body, Topic.perception, "Withdrawal shows tide: while doses that open mist are kept up the tide family stays under the line where a family is revealed, and after they stop the mist signal falls below rest and tide passes it.", most < REVEAL_ON_LEVEL && after > REVEAL_ON_LEVEL, Measure.of("doses", REBOUND_DOSES), Measure.of("seconds apart", REBOUND_GAP), Measure.of("highest tide level while dosing", most), Measure.of("highest after", after), Measure.of("seconds after the last gap", at), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

void biologyEmber(ref Script world) {
    world.plane(degrees(0));
    organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
    world.wait(DOSE_ONSET);
    float alone = familyLevel(world, EMBER_FAMILY);
    float mist = familyLevel(world, MIST_FAMILY);
    organism(world.game).dose(starterDoses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    float both = familyLevel(world, EMBER_FAMILY);
    world.link(Topic.body, Topic.perception, "Ember does not show to a body that only has mist: the dose that reveals the mist family leaves the ember family under the line where a family is revealed.", mist > REVEAL_ON_LEVEL && alone < REVEAL_ON_LEVEL, Measure.of("mist level", mist), Measure.of("ember level", alone), Measure.of("ember level with sway opened too", both), Measure.of("revealed above", REVEAL_ON_LEVEL));
    float weakMist = levelUnder(MIST_FAMILY, WEAK_DRIVE);
    float weakEmber = levelUnder(EMBER_FAMILY, WEAK_DRIVE);
    float fullEmber = levelUnder(EMBER_FAMILY, 1);
    world.link(Topic.body, Topic.perception, "Ember asks more of a compound than mist does: with the first trigger driven part way the mist family passes the line where a family is revealed and ember does not, and with it driven fully ember passes too.", weakMist > REVEAL_ON_LEVEL && weakEmber < REVEAL_ON_LEVEL && fullEmber > REVEAL_ON_LEVEL, Measure.of("first trigger driven at", WEAK_DRIVE), Measure.of("mist level", weakMist), Measure.of("ember level", weakEmber), Measure.of("ember level driven fully", fullEmber), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum double ROUTE_WATCH = 6;
enum uint OXIDIZED_CELL = 13;
enum ubyte OXIDIZED_FRAGMENT = 3;

float reworkedAfter(ref Script world, Molecule molecule, Route route) {
    world.game.startOver();
    organism(world.game).dose(Dose(molecule, PLANT_DOSE, route));
    world.wait(ROUTE_WATCH);
    const(Body)* body = &organism(world.game).body;
    float reworked = 0;
    foreach (held; 0 .. body.count) {
        if (body.species[held].molecule != molecule) {
            reworked += body.species[held].gut.value + body.species[held].lung.value + body.species[held].blood.value;
        }
    }
    return reworked;
}

void biologyRoute(ref Script world) {
    world.plane(degrees(0));
    Molecule molecule = Molecule.init.withFragment(OXIDIZED_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    float swallowed = reworkedAfter(world, molecule, Route.ingested);
    float breathed = reworkedAfter(world, molecule, Route.inhaled);
    world.claim(Topic.body, "The route matters to what reaches you: the body's enzymes rework a compound in the gut and the blood but not in the lungs, so the same dose swallowed comes out more reworked than breathed in.", swallowed > breathed, Measure.of("seconds watched", ROUTE_WATCH), Measure.of("reworked when swallowed", swallowed), Measure.of("reworked when breathed in", breathed));
}

enum uint SHIELD_CELL = 26;

float keptAfter(ref Script world, Molecule molecule, Maybe!Molecule shield) {
    world.game.startOver();
    organism(world.game).dose(Dose(molecule, PLANT_DOSE, Route.ingested));
    if (shield.exists) {
        organism(world.game).dose(Dose(shield.value, PLANT_DOSE * SHIELD_DOSES, Route.ingested));
    }
    world.wait(ROUTE_WATCH);
    const(Species)* held = &organism(world.game).body.species[organism(world.game).body.indexOf(molecule)];
    return held.gut.value + held.blood.value;
}

enum uint SHIELD_DOSES = 3;

void biologyShield(ref Script world) {
    world.plane(degrees(0));
    Molecule molecule = Molecule.init.withFragment(OXIDIZED_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    Molecule shield = molecule.withFragment(SHIELD_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    float shieldReworked = reworkedAfter(world, shield, Route.ingested);
    float alone = keptAfter(world, molecule, Maybe!Molecule.init);
    float shielded = keptAfter(world, molecule, Maybe!Molecule.of(shield));
    world.claim(Topic.body, "The body's enzymes can be filled: a compound swallowed with three doses of another that the same enzyme reworks comes through less reworked than swallowed alone, because the enzyme is busy with the other.", shieldReworked > 0 && shielded > alone, Measure.of("seconds watched", ROUTE_WATCH), Measure.of("the other compound reworked alone", shieldReworked), Measure.of("first compound left unreworked alone", alone), Measure.of("with the other", shielded));
}

enum float HETEROMER_AGREES = 1e-4f;
enum uint HETEROMER_DOSES = 2;

void biologyHeteromer(ref Script world) {
    world.plane(degrees(0));
    foreach (_; 0 .. HETEROMER_DOSES) {
        organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
        organism(world.game).dose(starterDoses.ptr[OPENS_SWAY]);
    }
    world.wait(DOSE_ONSET);
    const(Organism)* body = &organism(world.game);
    Ratio[SIGNAL_COUNT] signals = body.signaling.signals();
    Perception bySignals = felt(Perception.init, signals[]);
    Perception both = feltThrough(bySignals, body.receptors.slice(), body.activity.slice());
    Sense view = Sense.of(Channel.fieldOfView);
    float added = both.levelOf(view).value - bySignals.levelOf(view).value;
    float predicted = 0;
    uint widening = 0;
    uint narrowing = 0;
    foreach (ref drive; receptorDrives.slice()) {
        if (drive.sense == view && drive.gain > 0) {
            widening += 1;
        }
        if (drive.sense == view && drive.gain < 0) {
            narrowing += 1;
        }
        foreach (index, ref receptor; body.receptors.slice()) {
            if (drive.sense == view && drive.isOn(receptor)) {
                predicted += shownResponse(body.activity.ptr[index].value) * drive.gain;
            }
        }
    }
    world.link(Topic.body, Topic.perception, "A receptor made of two different halves can do what neither half's own pair does, and a parametric effect has receptors that push it each way: the field of view is widened by one heteromer and narrowed by another, each by its drive's gain times how far its answer passes the least the body notices, on top of what the three signals do.", widening > 0 && narrowing > 0 && predicted != 0 && fabs(added - predicted) < HETEROMER_AGREES, Measure.of("receptors that widen the view", widening), Measure.of("that narrow it", narrowing), Measure.of("predicted from the receptors", predicted), Measure.of("view changed by", added));
}

enum float TURN_AGREES = 1e-5f;

void biologyTape(ref Script world) {
    world.plane(degrees(0));
    organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
    organism(world.game).dose(starterDoses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    Organism* body = &organism(world.game);
    uint answering = 0;
    uint rewriting = 0;
    float worst = 0;
    float[TRANSDUCER_COUNT] signalled = 0;
    foreach (index, ref receptor; body.receptors.slice()) {
        float predicted = 0;
        foreach (held; 0 .. body.body.count) {
            Molecule molecule = body.body.species[held].molecule;
            Binding binding = body.cache.bindingOf(receptor.pocket, molecule);
            Run run = ran(receptor.pocket, molecule.rotated(binding.pose));
            float full = body.bound.ptr[index][held].value;
            float whole = 0;
            foreach (transducer, efficacy; efficacyOf(receptor.pocket, run)) {
                whole += efficacy.value;
                signalled[transducer] += receptor.amount.value * full * efficacy.value;
            }
            predicted += full * clamped(whole, -1.0f, 1.0f);
            if (run.rewritten > 0 && full > 0) {
                rewriting += 1;
            }
        }
        worst = higherOf(worst, cast(float) fabs(predicted * body.reserve.ptr[index].value - body.activity.ptr[index].value));
        if (fabs(body.activity.ptr[index].value) > 0) {
            answering += 1;
        }
    }
    float signalGap = 0;
    foreach (transducer; 0 .. TRANSDUCER_COUNT) {
        signalGap = higherOf(signalGap, cast(float) fabs(signalled[transducer] - body.activation[transducer].value));
    }
    world.claim(Topic.body, "Everything a receptor does is what its pair of halves and the compound in it do when joined into one tape and run as a program whose code and data are the same bytes: it drives each signal's transducer by its amount times how full it is times the share of that transducer's trigger cells the run rewrote, less the brakes it rewrote, and its own answer is how full it is times those drives together, less what wear has taken.", worst < TURN_AGREES && signalGap < TURN_AGREES && answering > 0, Measure.of("receptors answering", answering), Measure.of("pairs whose run rewrote the pocket", rewriting), Measure.of("largest gap in the answers from the runs", worst),Measure.of("largest gap in the signals' drive from the runs", signalGap));
    uint written = 0;
    uint found = 0;
    foreach (index, ref receptor; body.receptors.slice()) {
        foreach (held; 0 .. body.body.count) {
            Molecule molecule = body.body.species[held].molecule;
            Maybe!Molecule product = body.cache.bindingOf(receptor.pocket, molecule).product;
            if (product.exists && body.bound.ptr[index][held].value > 0) {
                written += 1;
                if (body.body.indexOf(product.value) < body.body.count) {
                    found += 1;
                }
            }
        }
    }
    world.claim(Topic.body, "The same run rewrites the compound: the half of the tape that held it comes out as a new compound, and the body turns some of what a receptor holds into it, so compounds are made from compounds by the receptors they sit in, until products fill all but the room the body keeps for doses.", written > 0 && found > 0 && (found == written || body.body.count == MOST_SPECIES - DOSE_ROOM) && body.body.count <= MOST_SPECIES - DOSE_ROOM, Measure.of("held pairs whose run wrote a new compound", written), Measure.of("of those products in the blood", found), Measure.of("compounds in the body", body.body.count), Measure.of("room kept for doses", DOSE_ROOM));
}

enum float LEAST_KEY_DRIVE = 0.5f;

void biologyKeys(ref Script world) {
    world.plane(degrees(0));
    Organism* body = &organism(world.game);
    Measure[MOST_KEY_MEASURES] measures;
    uint count = 0;
    uint opened = 0;
    foreach (dose; 0 .. starterDoses.length) {
        Molecule key = starterDoses.ptr[dose].molecule;
        float most = 0;
        foreach (ref receptor; body.receptors.slice()) {
            foreach (efficacy; body.cache.bindingOf(receptor.pocket, key).efficacy) {
                most = higherOf(most, cast(float) fabs(efficacy.value));
            }
        }
        if (most >= LEAST_KEY_DRIVE) {
            opened += 1;
        }
        measures[count] = Measure.of("starter dose", cast(uint) dose);
        measures[count + 1] = Measure.of("strongest drive of a transducer", most);
        count += 2;
    }
    world.claim(Topic.body, "The starter doses are keys found by the machine: run against the receptors, each drives some receptor's transducer at least half way, by what its run rewrites in the trigger or brake cells.", opened == starterDoses.length, measures[0 .. count]);
}

enum uint MOST_KEY_MEASURES = 8;

enum int FAR_PLACE_EDGES = 150;
enum float FAR_PLACE_AGREES = 0.001f;

void lostFar(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame start = rootSite(graph.anchorSlot);
    world.game.placeAt(world.game.ensureSitePosition(start, Point!float.origin()), Length(0));
    SiteFrame end = graph.view.moveToLevel(forwarded(start, FAR_PLACE_EDGES), 0);
    Position there = world.game.ensureSitePosition(end, Point!float.origin());
    float expected = FAR_PLACE_EDGES * graph.view.edgeOf();
    BeaconSighting seen = world.game.sightingOfPlace(there);
    Vec3!float toward = seen.direction;
    bool finite = !isNan(toward.x + toward.y + toward.z) && fabs(toward.x + toward.y + toward.z) < float.infinity;
    world.claim(Topic.navigation, "A place however far off still has a true distance and a direction: one 150 edges straight ahead reads as 150 edges away.", finite && fabs(seen.distance.value - expected) < FAR_PLACE_AGREES * expected, Measure.of("shown", seen.distance.value), Measure.of("true", expected));
}

enum double TOLERANCE_WATCH = 60;

float leastReserveAfter(ref Script world, uint drinksFirst) {
    world.game.startOver();
    foreach (_; 0 .. drinksFirst) {
        world.game.inventory.slots[0] = Stack(named("base:water"), 1);
        world.material(1);
        world.check(world.eat() && world.game.inventory.slots[0].isEmpty, "holding eat with water did not drink it");
    }
    organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
    world.wait(TOLERANCE_WATCH);
    float least = 1;
    foreach (left; organism(world.game).reserve.slice()) {
        least = lowerOf(least, left.value);
    }
    return least;
}

void biologyWater(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float dry = leastReserveAfter(world, 0);
    float watered = leastReserveAfter(world, 1);
    world.claim(Topic.body, "Drinking water slows tolerance: a minute after the same dose, the most worn receptor of a body that drank first has lost less than half as much as that of one that did not.", dry < 1 && 1 - watered < (1 - dry) / 2, Measure.of("left dry", dry), Measure.of("left after drinking", watered));
}

void biologySunlight(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    organism(world.game).dose(starterDoses.ptr[OPENS_MIST]);
    organism(world.game).dose(starterDoses.ptr[OPENS_SWAY]);
    world.wait(ROUTE_WATCH);
    uint before = organism(world.game).body.count;
    world.game.inventory.slots[0] = Stack(named("base:sunlight"), 1);
    world.material(1);
    bool ate = world.eat();
    world.claim(Topic.body, "Eating sunlight clears the body of every compound in it.", ate && before > 0 && organism(world.game).body.count == 0, Measure.of("compounds before", before), Measure.of("after", organism(world.game).body.count));
}

enum string SPAWN_WORLD = "worlds";
enum string SPAWN_START = "Ochre, a moon";
enum string SPAWN_GROUND = "ship:ochre";
enum double SPAWN_SETTLE_SECONDS = 2;

void worldsSpawnPoint(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.survival;
    world.game.openScreen(Screen.newWorld);
    uint chosen = 0;
    while (chosen < worldCount() && worldNameAt(chosen) != SPAWN_WORLD) {
        chosen += 1;
    }
    UiAction pickWorld = {kind: UiKind.pickWorld, index: chosen};
    world.game.apply(pickWorld, Click.primary);
    uint start = 0;
    while (start < world.game.worlds.starts.length && world.game.worlds.starts.ptr[start].slice() != SPAWN_START) {
        start += 1;
    }
    world.check(start < world.game.worlds.starts.length, "the new-world screen offers no start called %s among %zu", SPAWN_START.ptr, world.game.worlds.starts.length);
    if (!world.isFailed) {
        UiAction pickStart = {kind: UiKind.pickStart, index: start + 1};
        world.game.apply(pickStart, Click.primary);
        StructureProblem problem = restartGame(world.game, worldgenOf(world.game.worlds.picked.value));
        world.check(!problem.isPresent, "%s", problem.text.ptr);
        if (!world.isFailed) {
            world.wait(SPAWN_SETTLE_SECONDS);
            KindTag under = nearestGroundTag(world.game);
            float fromHome = world.game.sightingOfPlace(world.game.home.value).distance.value;
            world.claim(Topic.navigation, "A new world can start somewhere other than where the world itself starts: chosen on the new-world screen, a start at Ochre puts a survival body on the Ochre moon, and home is there.", under == KindTag.of(tagNamed(SPAWN_GROUND)) && world.game.mode == MovementMode.walk && fromHome < SPAWN_HOME_REACH, Measure.of("starts offered", world.game.worlds.starts.length), Measure.of("this far from home after settling", fromHome));
        }
    }
}

enum float SPAWN_HOME_REACH = 0.5f;

enum uint MEALS_PER_SPECIES = 10;

void biologyWildMeals(ref Script world) {
    MealTally tally;
    foreach (id; 1 .. materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (isLiving(material)) {
            tally.addSpecies(material, MEALS_PER_SPECIES);
        }
    }
    uint precise = tally.breadths[Breadth.precise];
    uint dirty = tally.breadths[Breadth.dirty];
    world.claim(Topic.body, "Wild compounds differ in how much they touch: some change one thing the body feels, and some change more than three.", precise > 0 && dirty > 0, Measure.of("meals", tally.meals), Measure.of("changing one thing", precise), Measure.of("changing two or three", tally.breadths[Breadth.few]), Measure.of("changing more", dirty), Measure.of("changing nothing", tally.breadths[Breadth.inert]));
    world.claim(Topic.body, "Some compounds do nothing as eaten and act only once the body has changed them.", tally.prodrugs > 0 && tally.prodrugs < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("only once changed", tally.prodrugs));
    world.claim(Topic.body, "Some compounds wear the body out, so that a second meal does less than half as much, and most that act do not.", tally.worn > 0 && 2 * tally.worn < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("much weaker the second time", tally.worn));
    world.claim(Topic.body, "Some compounds do harm, and most that act do not.", tally.harmful > 0 && 2 * tally.harmful < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("harmful", tally.harmful));
}

void biologyEveryEffect(ref Script world) {
    world.plane(degrees(0));
    uint unheard = 0;
    uint driven = 0;
    foreach (channel; 0 .. CHANNEL_COUNT) {
        uint count = 0;
        foreach (ref drive; receptorDrives.slice()) {
            if (drive.sense == Sense.of(cast(Channel) channel)) {
                count += 1;
            }
        }
        if (count == 0) {
            unheard += 1;
        } else {
            driven += 1;
        }
    }
    const(Organism)* body = &organism(world.game);
    uint doubled = 0;
    uint astray = 0;
    foreach (ref receptor; body.receptors.slice()) {
        uint count = 0;
        Maybe!DialGroup first;
        foreach (ref drive; receptorDrives.slice()) {
            if (drive.isOn(receptor)) {
                count += 1;
                if (drive.sense.kind == SenseKind.channel) {
                    DialGroup group = DIALS[drive.sense.index].group;
                    if (first.exists && first.value != group) {
                        astray += 1;
                    }
                    first = Maybe!DialGroup.of(group);
                }
            }
        }
        if (count > 1) {
            doubled += 1;
        }
    }
    world.claim(Topic.body, "Every effect the engine reads can be reached through the starter body: each perception channel is driven by at least one receptor type, and a receptor type that drives more than one number drives numbers of one effect only.", unheard == 0 && astray == 0, Measure.of("channels", CHANNEL_COUNT), Measure.of("driven by a receptor", driven), Measure.of("receptor types in the body", body.receptors.length), Measure.of("receptors driving several numbers of one effect", doubled), Measure.of("receptors driving two effects", astray));
}

enum uint WILD_FLOWERS = 27;
enum double FLOWER_WATCH = 30;
enum double FLOWER_TICK = 0.5;
enum Time WILD_TIMESTEP = Time(0.1f);

float mostAfterEating(ref Script world, Lineage genes, Material species, string family, Route route, uint count) {
    organism(world.game).dose(Dose(productOf(species, genes), PLANT_DOSE * count, route));
    float most = -float.infinity;
    double waited = 0;
    while (waited < FLOWER_WATCH) {
        world.wait(FLOWER_TICK);
        waited += FLOWER_TICK;
        most = higherOf(most, familyLevel(world, family));
    }
    return most;
}

struct Eaten {
    uint shown;
    float best;
}

Eaten eatWild(ref Script world, string plant, string family, Route route, uint count) {
    world.setTimestep(WILD_TIMESTEP);
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    Material species = materialNamed(plant);
    Lineage genes = speciesGenes(graph.stateAt(graph.slotOf(here.node).value).lineage, nameHashOf(species));
    ulong spice = here.node.spice();
    Eaten eaten = Eaten(0, -float.infinity);
    foreach (cell; 0 .. WILD_FLOWERS) {
        world.game.startOver();
        float most = mostAfterEating(world, cellGenes(genes, spice ^ cell), species, family, route, count);
        eaten.best = higherOf(eaten.best, most);
        if (most > REVEAL_ON_LEVEL) {
            eaten.shown += 1;
        }
    }
    return eaten;
}

void biologyWildTide(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten mushroom = eatWild(world, "base:mushroom-cap", TIDE_FAMILY, Route.ingested, 1);
    Eaten thornbush = eatWild(world, "base:thornbush", TIDE_FAMILY, Route.ingested, 1);
    Eaten moss = eatWild(world, "base:moss", TIDE_FAMILY, Route.ingested, 1);
    Eaten fern = eatWild(world, "base:fern", TIDE_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of mushroom cap show tide when one is eaten, and no wild strain of thornbush, moss or fern does.", mushroom.shown > 0 && thornbush.shown == 0 && moss.shown == 0 && fern.shown == 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("mushroom caps that showed tide", mushroom.shown), Measure.of("thornbush", thornbush.shown), Measure.of("its highest tide level", thornbush.best), Measure.of("moss", moss.shown), Measure.of("fern", fern.shown));
}

void biologyWildMist(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten fern = eatWild(world, "base:fern", MIST_FAMILY, Route.ingested, 1);
    Eaten flower = eatWild(world, "base:flower", MIST_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of fern and of flower show mist when one is eaten.", fern.shown > 0 && flower.shown > 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("ferns that showed mist", fern.shown), Measure.of("flowers", flower.shown), Measure.of("highest mist level", higherOf(fern.best, flower.best)));
}

void biologyWildEmber(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten fern = eatWild(world, "base:fern", EMBER_FAMILY, Route.ingested, 1);
    Eaten flower = eatWild(world, "base:flower", EMBER_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of fern show ember when one is eaten, and no wild flower eaten alone does.", fern.shown > 0 && flower.shown == 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("ferns that showed ember", fern.shown), Measure.of("highest ember level from a flower", flower.best), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum uint DRIVEN_TICKS = 200;
enum float WEAK_DRIVE = 0.4f;

float levelUnder(string family, float first) {
    Signaling body = Signaling.atRest();
    Ratio[TRANSDUCER_COUNT] driven = [Ratio(first), Ratio(0)];
    foreach (_; 0 .. DRIVEN_TICKS) {
        body.advance(driven, REST_TICK, 1);
    }
    Ratio[SIGNAL_COUNT] signals = body.signals();
    Perception made = felt(Perception.init, signals[]);
    return made.levelOf(senseNamed(family).value).value;
}

enum float NETWORK_RADIUS = 2.5f;
enum double MOST_OF_THE_CAVES = 0.8;

void structureCaveNetwork(ref Script world) {
    world.structure("caves");
    world.game.generateWithin(Position.origin(), Length(NETWORK_RADIUS));
    CaveCount root = countCaves(world.game.world.graph, UPPER_CAVES);
    world.claim(Topic.structures, "Within 2.5 units of the caves world's root, most of the cave air in a band of rock under the ground is one connected space.", root.largestShare() > MOST_OF_THE_CAVES, Measure.of("separate spaces", root.spaces), Measure.of("cells of cave air", root.cells), Measure.of("in the largest space", root.largest), Measure.of("its share", root.largestShare()));
}

enum uint MOST_SLIPS = 12;
enum float GOAL_REACHED = 0.12f;
enum CaveBand OPEN_BAND = CaveBand(-1000, 1000);

struct WalkProof {
    size_t waypoints;
    uint slips;
    float short_ = float.infinity;
}

size_t reachedIndex(ref Script world, ref const WalkSpread spread, CaveCell goal) {
    Graph* graph = &world.game.world.graph;
    size_t wanted = caveIndexOf(*graph, goal);
    size_t index = 0;
    while (index < spread.cells.length && caveIndexOf(*graph, spread.cells.ptr[index].cell) != wanted) {
        index += 1;
    }
    return index;
}

void gatherPath(ref Script world, ref const WalkSpread spread, size_t end, ref Array!Position path) {
    Graph* graph = &world.game.world.graph;
    Array!Position backward;
    size_t at = end;
    while (at != 0) {
        backward.append((*graph).cellFloor(spread.cells.ptr[at].cell));
        at = spread.cells.ptr[at].from;
    }
    path.clear();
    foreach_reverse (stop; backward.slice()) {
        path.append(stop);
    }
    backward.release();
}

WalkProof walkAlong(ref Script world, ref WalkSpread spread, size_t end, CaveBand band) {
    Graph* graph = &world.game.world.graph;
    CaveCell goal = spread.cells.ptr[end].cell;
    Array!Position path;
    gatherPath(world, spread, end, path);
    standAt(world, (*graph).cellFloor(spread.cells.ptr[0].cell));
    WalkProof proof = WalkProof(path.length);
    size_t passed = climb.followPath(world, path.slice());
    while (!world.isFailed && passed < path.length && proof.slips < MOST_SLIPS) {
        proof.slips += 1;
        world.wait(walk.SETTLE_SECONDS);
        Maybe!CaveCell here = (*graph).standingUnder(world.game.characterState.position);
        world.check(here.exists, "after slip %u the body stands on no floor", proof.slips);
        if (here.exists) {
            walkFrom(*graph, here.value, band, Ledges.taken, spread);
            size_t again = reachedIndex(world, spread, goal);
            world.check(again < spread.cells.length, "after slip %u no way leads on to the goal", proof.slips);
            if (!world.isFailed) {
                gatherPath(world, spread, again, path);
                passed = climb.followPath(world, path.slice());
            }
        }
    }
    float away = apartOn(world, world.game.characterState.position, (*graph).cellFloor(goal));
    proof.short_ = away;
    path.release();
    return proof;
}

size_t firstBeyond(ref Script world, ref const WalkSpread spread, Position start, float away) {
    Graph* graph = &world.game.world.graph;
    size_t index = 0;
    while (index < spread.cells.length && !(apartOn(world, start, (*graph).cellFloor(spread.cells.ptr[index].cell)) > away)) {
        index += 1;
    }
    return index;
}


enum float CAVE_WALK_RADIUS = 2.5f;
enum double LEAST_JOINED_FLOOR = 0.5;
enum float LEAST_CAVE_WALK_DEPTH = 2.5f;
enum size_t LEAST_PATH_WAYPOINTS = 20;

void structureCaveWalk(ref Script world) {
    world.structure("caves");
    world.game.generateWithin(Position.origin(), Length(CAVE_WALK_RADIUS));
    Graph* graph = &world.game.world.graph;
    size_t stops = graph.structures.blueprint.route.length;
    RouteStop turn = graph.structures.blueprint.route.ptr[stops / 2 - 2];
    standAt(world, walk.columnPosition(world, turn.site, turn.spot.x, turn.spot.y, turn.spot.z));
    Maybe!CaveCell start = (*graph).standingUnder(world.game.characterState.position);
    world.check(start.exists, "no floor where the pit's route ends under the ground");
    if (!world.isFailed) {
        WalkCount all = countWalks(*graph, WALKED_CAVES, Cover.roofed);
        WalkSpread spread;
        WalkReach reach = walkFrom(*graph, start.value, WALKED_CAVES, Ledges.taken, spread);
        double share = cast(double) reach.scored / higherOf(all.cells, cast(size_t) 1);
        world.claim(Topic.structures, "By the walk measure, which steps and drops up to two cells within the jump height with two cells of headroom, the floor joined to the passage at the foot of the entrance pit is more than half of the roofed cave floor within 1.6 units of the caves world's root, and runs more than two and a half edges down.", share > LEAST_JOINED_FLOOR && reach.deepest > LEAST_CAVE_WALK_DEPTH,Measure.of("separate walkable floors", all.spaces), Measure.of("roofed cave floor cells", all.cells), Measure.of("reached on foot from the pit", reach.cells), Measure.of("its share", share), Measure.of("edges down it reaches", reach.deepest));
        spread.release();
    }
}

void structureCaveFloor(ref Script world) {
    world.defaultWorld();
    world.game.generateWithin(Position.origin(), Length(CAVE_WALK_RADIUS));
    WalkCount count = countWalks(world.game.world.graph, WALKED_CAVES, Cover.roofed);
    world.claim(Topic.structures, "By the same walk measure, one connected floor under the default world's ground holds more than half of all the roofed cave floor within 1.6 units of spawn.",count.largestShare() > LEAST_JOINED_FLOOR, Measure.of("separate walkable floors", count.spaces), Measure.of("roofed cave floor cells", count.cells), Measure.of("in the largest", count.largest), Measure.of("its share", count.largestShare()), Measure.of("edges down it reaches", count.largestDeepest));
}

enum string MOUTH_RIG = "mouth ";
enum float LEAST_MOUTH_DESCENT = 0.75f;
enum float MOUTH_HOME_TOLERANCE = 0.12f;

void caveMouth(string kind, string law)(ref Script world) {
    world.structure(MOUTH_RIG ~ kind);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing outside the entrance");
    float start = world.altitude().value;
    float lowest = start;
    world.onStep(StepHook(&lowestHook, &lowest));
    Graph* graph = &world.game.world.graph;
    Array!Position stops;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    size_t reached = climb.followPath(world, stops.slice());
    if (reached < stops.length) {
        RouteWaypoint short_ = climb.waypointTo(world, stops.ptr[reached]);
        world.fail("stopped at stop %zu of %zu, %.4f away and %.4f up, altitude %.3f", reached, stops.length, short_.horizontal.value, short_.rise.value, world.altitude().value);
    }
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    float edge = graph.view.edgeOf();
    world.claim(Topic.structures, law, reached == stops.length && world.isOnGround() && (start - lowest) / edge >= LEAST_MOUTH_DESCENT && fabs(world.altitude().value - start) < MOUTH_HOME_TOLERANCE, Measure.of("stops reached", reached), Measure.of("stops", stops.length), Measure.of("edges gone down", (start - lowest) / edge), Measure.of("came back this far off in height", fabs(world.altitude().value - start)));
    stops.release();
}

enum float LATTICE_WALK_RADIUS = 2.5f;
enum float LEAST_LATTICE_AWAY = 2;
enum double LEAST_JOINED_LEVEL = 0.9;
enum double LEAST_JOINED_BESIDE = 0.25;

void structureLatticeConnected(ref Script world) {
    world.structure("lattice");
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Position spawned = world.game.characterState.position;
    world.game.generateWithin(spawned, Length(LATTICE_WALK_RADIUS));
    Maybe!CaveCell start = (*graph).standingUnder(spawned);
    world.check(start.exists, "no floor under the lattice's spawn");
    if (!world.isFailed) {
        WalkSpread spread;
        walkFrom(*graph, start.value, OPEN_BAND, Ledges.taken, spread);
        size_t goal = firstBeyond(world, spread, spawned, LEAST_LATTICE_AWAY * graph.view.edgeOf());
        VertexCount vertices = countVertices(*graph, spread);
        world.claim(Topic.structures, "The lattice is connected where it starts: on foot from spawn a body gets to nearly every vertex near spawn on the level it starts on, goes by the pole stairs to more than a quarter of those a level above or below, and walks on to more than two edges away.", vertices.levelShare() > LEAST_JOINED_LEVEL && vertices.besideShare() > LEAST_JOINED_BESIDE && goal < spread.cells.length, Measure.of("vertices with footing on the starting level within 1.6 units", vertices.levelFooted), Measure.of("reached on foot", vertices.levelReached), Measure.of("a level away", vertices.besideFooted), Measure.of("of those reached", vertices.besideReached), Measure.of("vertices reached at any level", vertices.reached), Measure.of("vertices with footing at any level", vertices.footed));
        if (!world.isFailed) {
            WalkProof proof = walkAlong(world, spread, goal, OPEN_BAND);
            world.claim(Topic.structures, "A body really walks it: the character gets from spawn to a floor two edges away along the girders and decks, without noclip or flight.", proof.waypoints >= LEAST_PATH_WAYPOINTS && proof.short_ < GOAL_REACHED, Measure.of("waypoints on the first path", proof.waypoints), Measure.of("slips", proof.slips), Measure.of("ended this far from the goal", proof.short_));
        }
        spread.release();
    }
}

immutable string[2] EDGE_MARKS = ["base:limestone", "base:grey-brick"];

void structureTwoEdges(ref Script world) {
    world.structure("twoedges");
    world.step();
    Position here = world.game.characterState.position;
    uint found = 0;
    foreach (mark; EDGE_MARKS) {
        found += placesOf(world, here, mark);
    }
    world.claim(Topic.structures, "A world may give the engine more than one edge tile, and each of them runs: on a rig with two, each marks the start of the edges near spawn with its own stone.", found == EDGE_MARKS.length, Measure.of("edge tiles", EDGE_MARKS.length), Measure.of("marks found near spawn", found));
}

enum float ARBOR_DECK_UP = 3.2f;
enum uint ARBOR_RINGS = 3;

float oddsHere(ref Script world) {
    return world.game.mutationOddsAt(world.game.characterState.position).value;
}

void structureArborBench(ref Script world) {
    world.structure("arbor");
    world.step();
    float below = oddsHere(world);
    world.mode(MovementMode.noclip);
    world.enterStructure(Length(ARBOR_DECK_UP));
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed("pharmacology:bench"), ARBOR_RINGS);
    world.check(found.exists, "no bench lies within %u hops of the arbor's axis %.1f up", ARBOR_RINGS, ARBOR_DECK_UP);
    if (!world.isFailed) {
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        float up = world.altitude().value;
        float aloft = oddsHere(world);
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.interact();
        world.step();
        world.claim(Topic.structures, "The arbor's decks hold a breeding bench: the nearest one to a deck stands high over the ground and opens where it stands.", world.game.screen == Screen.machine && world.game.machineScreen == benchScreen && up > ARBOR_DECK_UP / 2, Measure.of("searched from this far up the axis", ARBOR_DECK_UP), Measure.of("bench this far over the ground", up), Measure.of("mutation odds at the bench", aloft), Measure.of("at the foot of the tree", below));
    }
}

enum string TUNNEL_MATERIAL = "base:gravel";
immutable string[2] TRACK_MATERIALS = ["base:gravel", "base:steel"];
enum uint TUNNEL_RINGS = 3;
enum float TUNNEL_LIFT = 0.12f;

void structureCityTunnel(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(TUNNEL_MATERIAL), TUNNEL_RINGS);
    world.check(found.exists, "no track bed lies within %u hops of the city's start", TUNNEL_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(TUNNEL_LIFT));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] floor = walk.nameOf(below);
        float under = -world.altitude().value;
        world.claim(Topic.structures, "Subway lines run under the city's streets: a body let go over a track lands on its ballast or a rail, below the street.", world.isOnGround() && walk.isOneOf(below, TRACK_MATERIALS[]) && under > 0, Measure.of("standing on", floor), Measure.of("this far under the ground", under));
    }
}

enum string PLATFORM_EDGE = "base:pollen";
enum string MEZZANINE_MATERIAL = "base:ceiling-tile";
enum uint SUBWAY_RINGS = 4;
enum float PLATFORM_LIFT = 0.05f;

float standOn(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(PLATFORM_LIFT));
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    return -world.altitude().value;
}

bool isStandingOn(ref Script world, string material) {
    return world.isOnGround() && walk.isMaterial(walk.lookBelow(world), material);
}

void structureSubwayStation(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position rim = walk.ensureNearest(world, world.game.characterState.position, materialNamed(PLATFORM_EDGE), SUBWAY_RINGS);
    world.check(rim.exists, "no platform's edge lies within %u hops of the city's start", SUBWAY_RINGS);
    if (!world.isFailed) {
        Maybe!Position track = walk.ensureNearest(world, rim.value, materialNamed(TUNNEL_MATERIAL), 0);
        float bed = -float.infinity;
        if (track.exists) {
            bed = depthAt(world, track.value);
        }
        float edge = depthAt(world, rim.value);
        float platform = standOn(world, rim.value);
        bool onPlatform = isStandingOn(world, PLATFORM_EDGE);
        world.claim(Topic.structures, "A subway station has platforms above its track: a body set down on a platform's edge stands on it below the street, and the edge lies higher than the ballast of the track beside it.", onPlatform && platform > 0 && edge < bed, Measure.of("standing this far under the street", platform), Measure.of("platform's edge this far under it", edge), Measure.of("ballast this far under it", bed));
    }
}

float depthAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    return -world.altitude().value;
}

void structureSubwayMezzanine(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position mezzanine = walk.ensureNearest(world, world.game.characterState.position, materialNamed(MEZZANINE_MATERIAL), SUBWAY_RINGS);
    world.check(mezzanine.exists, "no mezzanine lies within %u hops of the city's start", SUBWAY_RINGS);
    if (!world.isFailed) {
        Maybe!Position rim = walk.ensureNearest(world, mezzanine.value, materialNamed(PLATFORM_EDGE), 0);
        float concourse = standOn(world, mezzanine.value);
        bool onConcourse = isStandingOn(world, MEZZANINE_MATERIAL);
        float platform = -float.infinity;
        if (rim.exists) {
            platform = standOn(world, rim.value);
        }
        world.claim(Topic.structures, "A deep subway station has a mezzanine between its platforms and the street: a body set down on a mezzanine floor stands on it below the street and above the nearest platform.", onConcourse && concourse > 0 && concourse < platform, Measure.of("mezzanine this far under the street", concourse), Measure.of("platform this far under the street", platform));
    }
}

enum size_t MOST_SUBWAY_STOPS = 24;
enum int ENTRANCE_STEPS = 6;
enum int MEZZANINE_STEPS = 4;
enum int TRANSFER_STEPS = 4;
enum int TRANSFER_START_X = 8;
enum int MOST_HEADROOM = 12;
enum int LEAST_HEADROOM = 4;
enum int PLATFORM_RISE = 2;
enum float LEAST_ENTRANCE_DESCENT = 10;
enum float LEAST_TRANSFER_DESCENT = 3;
enum float SUBWAY_SKIN = 0.001f;
immutable string[2] PLATFORM_MATERIALS = ["base:concrete", "base:pollen"];
immutable string[2] DEEP_FLOORS = ["base:gravel", "base:steel"];

struct Stops {
    Position[MOST_SUBWAY_STOPS] items;
    size_t count;

    void add(Position stop) {
        assert(count < MOST_SUBWAY_STOPS);
        items[count] = stop;
        count += 1;
    }
}

float cellsDown(ref Script world, float from) {
    Graph* graph = &world.game.world.graph;
    return (from - world.altitude().value) / (graph.view.edgeOf() / edgeCells(graph.layout.dimension));
}

void standAt(ref Script world, Position floor) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(floor, Length(world.game.bodyExtent().value + SUBWAY_SKIN));
    world.mode(MovementMode.walk);
    world.wait(walk.SETTLE_SECONDS);
}

void structureSubwayWalk(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isDeepEntrance)(world);
    world.check(found.exists, "no deep station near the city's start has a street entrance");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        Stops stops;
        foreach (step; 1 .. ENTRANCE_STEPS + 1) {
            stops.add(end.spot(world, 3, 1 - step, 3.5f + step));
        }
        stops.add(end.spot(world, 3, -ENTRANCE_STEPS + 1, 4.5f + ENTRANCE_STEPS));
        stops.add(end.spot(world, 4, -ENTRANCE_STEPS + 1, 5.5f + ENTRANCE_STEPS));
        foreach (step; 1 .. MEZZANINE_STEPS + 1) {
            stops.add(end.spot(world, 4, -ENTRANCE_STEPS + 1 - step, 11.5f + step));
        }
        stops.add(end.spot(world, 4, -ENTRANCE_STEPS - MEZZANINE_STEPS, 12.5f + MEZZANINE_STEPS));
        standAt(world, end.spot(world, 3, 1, 2.5f));
        float street = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, street);
        world.claim(Topic.structures, "A deep subway station is reached on foot from the street: from the sidewalk a body walks down the street entrance's stair to the mezzanine, across it and down the mezzanine's stair onto a platform.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(below, PLATFORM_MATERIALS[]) && down >= LEAST_ENTRANCE_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(below)));
    }
}

bool isWalkableTransfer(ref Script world, walk.Sided end) {
    return walk.isTransfer(world, end) && end.holds(world, TRANSFER_START_X, walk.SUBWAY_TRANSFER_Y, 0, "base:gravel");
}

void structureSubwayTransfer(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(isWalkableTransfer)(world);
    world.check(found.exists, "no transfer from a shallow line to a deep one lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int shallow = walk.SUBWAY_TRANSFER_Y + 1;
        Stops stops;
        stops.add(end.spot(world, 4, shallow, 0.5f));
        stops.add(end.spot(world, 4, shallow, 3.5f));
        foreach (step; 1 .. TRANSFER_STEPS + 1) {
            stops.add(end.spot(world, 4, shallow - step, 3.5f + step));
        }
        stops.add(end.spot(world, 4, shallow - TRANSFER_STEPS, 5.5f + TRANSFER_STEPS));
        stops.add(end.spot(world, 0, shallow - TRANSFER_STEPS, 5.5f + TRANSFER_STEPS));
        standAt(world, end.spot(world, TRANSFER_START_X, shallow, 0.5f));
        float bore = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, bore);
        world.claim(Topic.structures, "A transfer joins a shallow subway line to the deep line it crosses: a body walks from the shallow line's track down the passage's stair and onto the deep line's track.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(below, DEEP_FLOORS[]) && down >= LEAST_TRANSFER_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(below)));
    }
}

enum double INTO_SHAFT_SECONDS = 0.15;
enum float MOST_DOOR_DROP = 1.5f;
enum string CITY_WELL_STAIR = "base:steel";

void structureSubwayWell(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isWellDoor)(world);
    world.check(found.exists, "no subway line near the city's start ends at a port with a doorway");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int door = walk.floorUp(world, end, walk.DOOR_Z);
        bool level = end.holds(world, 0, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR) || end.holds(world, -1, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR);
        Stops stops;
        foreach_reverse (z; walk.DOOR_Z .. walk.DOOR_Z + walk.DOOR_RUN) {
            stops.add(end.spot(world, 0, walk.floorUp(world, end, z), z + 0.5f));
        }
        standAt(world, end.spot(world, 0, walk.floorUp(world, end, walk.DOOR_Z + walk.DOOR_RUN), walk.DOOR_Z + walk.DOOR_RUN + 0.5f));
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        float atDoor = world.altitude().value;
        world.hold(Key.forward);
        world.wait(INTO_SHAFT_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float dropped = cellsDown(world, atDoor);
        world.claim(Topic.structures, "Where a subway line ends short of a port, a doorway leads from its track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.", started && level && reached == stops.count && world.isOnGround() && walk.isMaterial(below, CITY_WELL_STAIR) && dropped < MOST_DOOR_DROP, Measure.of("doorway's floor (cells under the road)", -door), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells dropped past the doorway", dropped), Measure.of("standing on", walk.nameOf(below)));
    }
}

int firstSolidDown(ref Script world, walk.Sided end, int x, int from, int z) {
    int y = from;
    while (y > from - MOST_HEADROOM && !end.isFilled(world, x, y, z)) {
        y -= 1;
    }
    return y;
}

void structureShallowPlatform(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isShallowStation)(world);
    world.check(found.exists, "no shallow station lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int floor = walk.SHALLOW_RIM + 1;
        int headroom = 0;
        while (headroom < MOST_HEADROOM && !end.isFilled(world, 4, floor + headroom, walk.SUBWAY_MIDDLE)) {
            headroom += 1;
        }
        int rise = firstSolidDown(world, end, 4, floor, walk.SUBWAY_MIDDLE) - firstSolidDown(world, end, 0, floor, walk.SUBWAY_MIDDLE);
        Stops stops;
        stops.add(end.spot(world, 4.5f, floor, 16.5f));
        standAt(world, end.spot(world, 4.5f, floor, 7.5f));
        bool stood = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "A shallow subway platform stands two cells over the ballast with at least four cells clear over it under the street, and a body set on it stands and walks its length.", headroom >= LEAST_HEADROOM && rise == PLATFORM_RISE && stood && reached == stops.count && world.isOnGround() && walk.isOneOf(below, PLATFORM_MATERIALS[]), Measure.of("cells clear over the platform", headroom), Measure.of("platform over the ballast (cells)", rise), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(below)));
    }
}

enum string HALL_LAMP = "base:light-panel";
enum int HALL_LOW_X = -6;
enum int HALL_HIGH_X = 5;
enum int HALL_TOP = -2;
enum int HALL_FIRST_Z = 6;
enum int HALL_LAST_Z = 17;

struct HallCount {
    uint cells;
    uint seen;
    uint lamps;
}

HallCount hallLamps(ref Script world, walk.Sided end, int bed) {
    Material lamp = materialNamed(HALL_LAMP);
    HallCount hall;
    foreach (z; HALL_FIRST_Z .. HALL_LAST_Z + 1) {
        foreach (x; HALL_LOW_X .. HALL_HIGH_X + 1) {
            foreach (y; bed .. HALL_TOP + 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, end.site, walk.mirroredCell(end.mirror, x), y, z));
                hall.cells += 1;
                if (held.exists) {
                    hall.seen += 1;
                    if (held.value == lamp) {
                        hall.lamps += 1;
                    }
                }
            }
        }
    }
    return hall;
}

void structureSubwayAbandoned(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isAbandonedStation)(world);
    world.check(found.exists, "no station of an abandoned line lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int bed = walk.SHALLOW_BALLAST;
        if (walk.isStation(world, end, walk.DEEP_RIM)) {
            bed = walk.LOWEST_BORE;
        }
        world.game.generateWithin(end.spot(world, 0, bed, walk.SUBWAY_MIDDLE), Length(walk.SIDED_REACH));
        HallCount hall = hallLamps(world, end, bed);
        uint entrances = 0;
        if (walk.isEntrance(world, end)) {
            entrances = 1;
        }
        world.claim(Topic.structures, "A station on an abandoned subway line is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.", hall.seen == hall.cells && hall.lamps == 0 && entrances == 0, Measure.of("cells of the hall seen", hall.seen), Measure.of("cells of the hall", hall.cells), Measure.of("lamps", hall.lamps), Measure.of("entrances at its end", entrances));
    }
}

enum uint SURVEYED_CITIES = 5;
enum size_t STREET_VERTICES = 96;
enum size_t RISING_VERTICES = 512;
enum size_t MOST_GATHERED = 64;
enum uint STACKED_CITIES = 6;
enum int STREET_REACH = 10;
enum float PAVED_DEPTH = 1;
enum float LEAST_UNDER_DEPTH = 2;
enum float MOST_UNDER_DEPTH = 4;
immutable float[2] STREET_OFFSETS = [6.5f, -6.5f];
enum uint CITY_GROUND = tagNamed("horospheres:city");

struct StreetSurvey {
    uint columns;
    uint paved;
    uint holed;
    uint holedVertex;
    float holedX = 0;
    float holedY = 0;
    float holedDepth = 0;
}

void surveyColumn(ref Script world, HorosphereId city, SiteFrame up, float x, float y, uint vertex, ref StreetSurvey survey) {
    Graph* graph = &world.game.world.graph;
    float cell = graph.view.edgeOf() / edgeCells(graph.layout.dimension);
    uint paved = 0;
    uint holes = 0;
    float hollow = 0;
    foreach (z; -STREET_REACH .. STREET_REACH + 1) {
        Position at = walk.columnPosition(world, up, x, y, z + 0.5f);
        world.game.generateWithin(at, Length(0));
        Maybe!Material held = walk.generatedAt(world, at);
        float depth = -graph.view.ensurePlaneHeight(city, at) / cell;
        if (held.exists && depth > 0 && depth <= PAVED_DEPTH && held.value != Material.none) {
            paved += 1;
        } else if (held.exists && depth >= LEAST_UNDER_DEPTH && depth <= MOST_UNDER_DEPTH && held.value == Material.none) {
            holes += 1;
            hollow = depth;
        }
    }
    survey.columns += 1;
    if (paved > 0) {
        survey.paved += 1;
        if (holes > 0) {
            if (survey.holed == 0) {
                survey.holedVertex = vertex;
                survey.holedX = x;
                survey.holedY = y;
                survey.holedDepth = hollow;
            }
            survey.holed += 1;
        }
    }
}

StreetSurvey surveyStreets(ref Script world, HorosphereId city, SiteFrame foot) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[STREET_VERTICES] sites;
    sites[0] = foot;
    size_t count = 1;
    size_t next = 0;
    StreetSurvey survey;
    while (next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        SiteFrame up = graph.view.turnSite(site, Turn.pitchUp);
        foreach (x; STREET_OFFSETS) {
            foreach (y; STREET_OFFSETS) {
                surveyColumn(world, city, up, x, y, cast(uint) next, survey);
            }
        }
        if (count + 3 <= STREET_VERTICES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return survey;
}

void structureStreets(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    HorosphereId[SURVEYED_CITIES] surveyed;
    uint cities = 0;
    while (cities < SURVEYED_CITIES && next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        if (graph.view.ensureRisingTag(siteOf(site), ROOT) == KindTag.of(CITY_GROUND)) {
            Maybe!HorosphereId city = graph.view.ensureHorosphereOver(site.node, site.corner, ROOT);
            if (city.exists && !isAmongGrounds(surveyed[0 .. cities], city.value)) {
                surveyed[cities] = city.value;
                SiteFrame foot = graph.horospheres.horosphere(city.value).foot;
                StreetSurvey survey = surveyStreets(world, city.value, foot);
                world.claim(Topic.structures, "Wherever a city risen over the default world's ground is paved, there is ground under the paving.", survey.paved > 0 && survey.holed == 0, Measure.of("city", cities), Measure.of("columns surveyed", survey.columns), Measure.of("paved", survey.paved), Measure.of("paved over open air", survey.holed), Measure.of("first at vertex", survey.holedVertex), Measure.of("x", survey.holedX), Measure.of("y", survey.holedY), Measure.of("open cells down", survey.holedDepth));
                cities += 1;
            }
        }
        if (count + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.check(world.isFailed || cities == SURVEYED_CITIES, "only %u cities rose among the ground vertices searched from spawn", cities);
}

uint gatherRisings(ref Script world, HorosphereId over, SiteFrame from, HorosphereId[] into, uint count, KindTag wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[RISING_VERTICES] sites;
    sites[0] = from;
    size_t held = 1;
    size_t next = 0;
    uint made = count;
    while (made < into.length && next < held) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        KindTag tag = graph.view.ensureRisingTag(siteOf(site), over);
        if (tag.exists && (!wanted.exists || tag == wanted)) {
            Maybe!HorosphereId ground = graph.view.ensureHorosphereOver(site.node, site.corner, over);
            if (ground.exists && !isAmongGrounds(into[0 .. made], ground.value)) {
                into[made] = ground.value;
                made += 1;
            }
        }
        if (held + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[held] = ahead;
            sites[held + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[held + 2] = graph.view.turnSite(ahead, Turn.right);
            held += 3;
        }
    }
    return made;
}

void structureStackedStreets(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    HorosphereId[MOST_GATHERED] first;
    HorosphereId[MOST_GATHERED] lower;
    HorosphereId[MOST_GATHERED] stacked;
    uint firsts = gatherRisings(world, ROOT, rootSite(graph.anchorSlot), first[], 0, KindTag.init);
    uint lowers = 0;
    foreach (ground; first[0 .. firsts]) {
        lowers = gatherRisings(world, ground, graph.horospheres.horosphere(ground).foot, lower[], lowers, KindTag.of(CITY_GROUND));
    }
    uint stacks = 0;
    foreach (ground; lower[0 .. lowers]) {
        stacks = gatherRisings(world, ground, graph.horospheres.horosphere(ground).foot, stacked[], stacks, KindTag.of(CITY_GROUND));
    }
    uint surveyed = lowerOf(stacks, STACKED_CITIES);
    world.check(surveyed > 0, "no city rose from another city among %u cities found", lowers);
    foreach (index, ground; stacked[0 .. surveyed]) {
        if (!world.isFailed) {
            StreetSurvey survey = surveyStreets(world, ground, graph.horospheres.horosphere(ground).foot);
            world.claim(Topic.structures, "A city that rose from another city has whole streets: no building of the city below stands up through its paving.", survey.paved > 0 && survey.holed == 0, Measure.of("city", index), Measure.of("edges above the one below", graph.horospheres.horosphere(ground).edges), Measure.of("columns surveyed", survey.columns), Measure.of("paved", survey.paved), Measure.of("paved over open air", survey.holed));
        }
    }
}

bool isAmongGrounds(const(HorosphereId)[] grounds, HorosphereId wanted) {
    size_t index = 0;
    while (index < grounds.length && grounds[index] != wanted) {
        index += 1;
    }
    return index < grounds.length;
}

enum int THROUGH_CELLS = 10;
enum int JOINT_CELLS = 4;
enum int BORE_CLEAR = 4;
enum string RAIL_MATERIAL = "base:steel";
immutable int[4] TRACK_CELLS = [-2, -1, 0, 1];
immutable int[2] RAIL_CELLS = [-2, 1];
immutable int[2] RIM_CELLS = [-3, 2];

struct Line {
    int bed;
    int rim;
}

Line lineOf(ref Script world, walk.Sided end) {
    if (end.holds(world, walk.SUBWAY_RIM_X, walk.DEEP_RIM, 1, walk.SUBWAY_RIM)) {
        return Line(walk.LOWEST_BORE, walk.DEEP_RIM);
    } else {
        return Line(walk.SHALLOW_BALLAST, walk.SHALLOW_RIM);
    }
}

bool isRailCell(ref Script world, walk.Sided end, int x, int y, int z, int bed) {
    return y == bed + 1 && (x == RAIL_CELLS[0] || x == RAIL_CELLS[1]) && end.holds(world, x, y, z, RAIL_MATERIAL);
}

uint blockedOverTrack(ref Script world, walk.Sided end, int bed, int from, int to) {
    uint blocked = 0;
    foreach (z; from .. to) {
        foreach (x; TRACK_CELLS) {
            foreach (y; bed + 1 .. bed + 1 + BORE_CLEAR) {
                if (end.isFilled(world, x, y, z) && !isRailCell(world, end, x, y, z, bed)) {
                    blocked += 1;
                }
            }
        }
    }
    return blocked;
}

uint rimsMissing(ref Script world, walk.Sided end, int rim, int from, int to) {
    uint missing = 0;
    foreach (z; from .. to) {
        foreach (x; RIM_CELLS) {
            if (!end.holds(world, x, rim, z, walk.SUBWAY_RIM)) {
                missing += 1;
            }
        }
    }
    return missing;
}

void structureSubwayThrough(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isContinuedStation)(world);
    world.check(found.exists, "no station near the city's start continues across a vertex");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        Line line = lineOf(world, end);
        int bed = line.bed;
        uint blocked = blockedOverTrack(world, end, bed, -THROUGH_CELLS, THROUGH_CELLS);
        uint missing = rimsMissing(world, end, line.rim, -JOINT_CELLS, JOINT_CELLS);
        Stops stops;
        stops.add(end.spot(world, 0, bed + 1, 0.5f));
        stops.add(end.spot(world, 0, bed + 1, 0.5f - THROUGH_CELLS));
        standAt(world, end.spot(world, 0, bed + 1, THROUGH_CELLS - 0.5f));
        bool started = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "A station that continues across a vertex is whole through the joint: for ten cells either side of it nothing but the line's own two rails stands in the four cells over the ballast, both platform edges run unbroken for the four cells either side of it, short of the entrances' stairs, and a body walks the track bed from one edge into the next.", blocked == 0 && missing == 0 && started && reached == stops.count && world.isOnGround() && walk.isOneOf(below, DEEP_FLOORS[]), Measure.of("cells blocked over the track", blocked), Measure.of("platform edge cells missing", missing), Measure.of("ballast (cells under the road)", -bed), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(below)));
    }
}

enum int UNDER_CELLS = 10;
enum int UNDER_AT = 2;

bool isDeepCrossing(ref Script world, walk.Sided end) {
    return isWalkableTransfer(world, end) && end.holds(world, 0, walk.LOWEST_BORE, -UNDER_CELLS, "base:gravel");
}

void structureSubwayUnder(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(isDeepCrossing)(world);
    world.check(found.exists, "no deep line near the city's start runs on under a shallow one");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int floor = walk.LOWEST_BORE + 1;
        int headroom = 0;
        while (headroom < MOST_HEADROOM && !end.isFilled(world, 0, floor + headroom, UNDER_AT)) {
            headroom += 1;
        }
        bool roofed = end.holds(world, 0, walk.SHALLOW_BALLAST, UNDER_AT, "base:gravel");
        Stops stops;
        stops.add(end.spot(world, 0, floor, 0.5f));
        stops.add(end.spot(world, 0, floor, 0.5f - UNDER_CELLS));
        standAt(world, end.spot(world, 0, floor, UNDER_CELLS - 0.5f));
        bool started = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "Where a deep subway line passes under a shallow one its bore stays walkable: under the shallow line's ballast a body walks the deep track bed through the crossing from one edge into the next.", roofed && started && reached == stops.count && world.isOnGround() && walk.isOneOf(below, DEEP_FLOORS[]), Measure.of("cells clear over the deep ballast at the crossing", headroom), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(below)));
    }
}

enum string HIDDEN_VAULTS_RIG = "risenvaults";
enum float VAULTS_RISE = 1.8f;
enum float HIDDEN_STAYED = 0.3f;

void structureHiddenVaults(ref Script world) {
    world.structure(HIDDEN_VAULTS_RIG);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float start = world.altitude().value;
    Maybe!Material door = walk.lookBelow(world);
    const(char)[] doorName = walk.nameOf(door);
    world.claim(Topic.structures, "Nothing plain is laid at the foot of a hidden stair: the body stands on its own ground or on mist stone.", door.exists && doorName != "base:concrete", Measure.of("under the lower door", doorName));
    climb.follow(world, Maybe!size_t.init);
    world.takeFailure();
    world.wait(walk.SETTLE_SECONDS);
    float undosed = world.altitude().value - start;
    world.claim(Topic.structures, "Without mist sight a body following the hidden stair to the vaults does not leave the ground it started on.", undosed < HIDDEN_STAYED, Measure.of("height gained", undosed));
}

void structureHiddenVaultsClimb(ref Script world) {
    float start = 0;
    world.structure(HIDDEN_VAULTS_RIG);
    world.perceive("base:mist-sight");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    start = world.altitude().value;
    climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    float dosed = world.altitude().value - start;
    const(char)[] floor = walk.nameOf(walk.lookBelow(world));
    world.claim(Topic.structures, "With mist sight a body follows the hidden stair up and stands on the vaults.", world.isOnGround() && dosed > VAULTS_RISE,Measure.of("height gained", dosed), Measure.of("standing on", floor));
    world.passage(Place.flatGround, Place.risenVaults, Way.walked, world.isOnGround() && dosed > VAULTS_RISE);
}

enum string ABYSS_RIG = "abyss";
enum float DIVE_EDGES = 1.5f;
enum float PAST_BOTTOM_EDGES = 1.5f;
enum double MOST_FALL_SECONDS = 10;
enum float LANDED_SLACK = 0.3f;

float apartOn(ref Script world, Position from, Position to) {
    const(Graph)* graph = &world.game.world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(from.node).value, graph.slotOf(to.node).value) * from.local * Point!float.origin();
    return there.distance(to.local * Point!float.origin());
}

void standAfter(ref Script world, float ahead) {
    world.mode(MovementMode.noclip);
    world.press(ahead / walk.NOCLIP_SPEED, Key.forward);
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
}

void dive(ref Script world, float edges) {
    world.mode(MovementMode.noclip);
    world.press(edges * world.game.world.graph.view.edgeOf() / walk.NOCLIP_SPEED, Key.down);
}

float bottomHere(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Position at = world.game.characterState.position;
    uint slot = graph.slotOf(at.node).value;
    return bottomOf(graph.horospheres.crustOf(ROOT), (*graph).loadedClimateHere(slot, at.local * Point!float.origin()).over(graph.horospheres.dressOf(ROOT)));
}

double fallUntilLanded(ref Script world) {
    world.mode(MovementMode.walk);
    world.step();
    double fallen = 0;
    while (!world.isFailed && !world.isOnGround() && fallen < MOST_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    return fallen;
}

void fallsBottom(ref Script world) {
    world.structure(ABYSS_RIG);
    walk.spawn(world);
    Inventory before = world.game.inventory;
    Position spawned = world.game.characterState.position;
    dive(world, DIVE_EDGES);
    float start = world.altitude().value;
    double fallen = fallUntilLanded(world);
    float landed = world.altitude().value;
    float bottom = bottomHere(world);
    float away = apartOn(world, world.game.characterState.position, spawned);
    world.claim(Topic.falls, "A world's ground does not hang over nothing: a body let go in the open under the crust falls, lands on rock where the world's bottom is, and keeps everything it held.", world.isOnGround() && landed < start && fabs(-landed - bottom) < LANDED_SLACK && world.game.inventory == before, Measure.of("let go this far under the ground", -start), Measure.of("landed this far under it", -landed), Measure.of("the bottom", bottom), Measure.of("seconds falling", fallen), Measure.of("landed this far from spawn", away));
}

enum float SKY_GROUND_EDGES = 1;

void fallsSky(string name)(ref Script world) {
    world.structure(name);
    walk.spawn(world);
    dive(world, SKY_GROUND_EDGES);
    uint solid = solidCellsAt(world, world.game.characterState.position);
    world.claim(Topic.falls, "The abstract worlds' floors are not sheets over nothing: an edge under the floor there is rock.", solid > 0, Measure.of("world", name), Measure.of("solid cells an edge under the floor", solid));
}

void fallsDefault(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!float abyss = world.game.world.graph.horospheres.abyssOf(ROOT);
    world.check(abyss.exists, "the default world names no bottom under its root");
    if (!world.isFailed) {
        float edge = world.game.world.graph.view.edgeOf();
        float depth = (abyss.value + BOTTOM_GAP + BOTTOM_SWING * reliefBound()) / edge + PAST_BOTTOM_EDGES;
        dive(world, depth);
        uint solid = solidCellsAt(world, world.game.characterState.position);
        world.claim(Topic.falls, "The open under the default world's crust is bounded below: past its deepest bottom the world is solid rock again.", solid > 0, Measure.of("bottom (edges down)", abyss.value / edge), Measure.of("placed this many edges below the ground", depth), Measure.of("solid cells where the body is", solid));
    }
}

enum double CLONE_WALK_SECONDS = 1.5;
enum float CLONE_AGREES = 1e-3f;
enum double CLONE_ASIDE_SECONDS = 0.2;
enum uint ASIDE_BLOCKS = 5;

void cloneInventory(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = named("base:wood-planks");
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(planks, ASIDE_BLOCKS));
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.game.toggleRecording();
    uint during = world.game.inventory.countOf(planks);
    bool placed = world.placeBlock();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    uint dug = world.game.inventory.countOf(ground);
    Writer writer;
    writeGame(world.game, writer);
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "a save made while recording does not read back: it %s", problem);
    world.game.toggleRecording();
    uint planksAfter = world.game.inventory.countOf(planks);
    uint dugAfter = world.game.inventory.countOf(ground);
    world.claim(Topic.clones, "A recording is made with empty hands, as its clone will start: what the player held is set aside while it is made and comes back when it ends, with whatever was gathered meanwhile.", during == 0 && !placed && dug == 1 && planksAfter == ASIDE_BLOCKS && dugAfter == 1, Measure.of("held before", ASIDE_BLOCKS), Measure.of("held while recording", during), Measure.of("held after", planksAfter), Measure.of("gathered while recording", dugAfter));
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
        world.link(Topic.saves, Topic.clones, "A game saved in the middle of a recording comes back with everything the player held, both what was set aside and what was gathered.", world.game.inventory.countOf(planks) == ASIDE_BLOCKS && world.game.inventory.countOf(ground) == 1 && world.game.taping == Taping.idle, Measure.of("held after loading", world.game.inventory.countOf(planks)), Measure.of("gathered, after loading", world.game.inventory.countOf(ground)));
    }
    data.release();
    writer.bytes.release();
}

void cloneWalk(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(CLONE_ASIDE_SECONDS, Key.left);
    world.hold(Key.forward);
    world.wait(CLONE_ASIDE_SECONDS);
    Position start = world.game.characterState.position;
    float pace = world.horizontalSpeed().value;
    world.game.toggleRecording();
    float moved = apartOn(world, start, world.game.characterState.position);
    float kept = world.horizontalSpeed().value;
    world.claim(Topic.clones, "Starting a recording does not move the body or slow it: it goes on from where it is at the speed it had.", moved == 0 && kept == pace && pace > 0, Measure.of("moved", moved), Measure.of("speed before", pace), Measure.of("speed after", kept));
    world.hold(Key.forward);
    world.step();
    Position firstFrame = world.game.characterState.position;
    world.wait(CLONE_WALK_SECONDS);
    world.release(Key.forward);
    world.game.toggleRecording();
    size_t frames = world.game.clones.ptr[0].tape.frames.length;
    foreach (_; 0 .. frames) {
        world.step();
    }
    Position walked = world.game.characterState.position;
    float apart = apartOn(world, world.game.clones.ptr[0].state.position, walked);
    world.step();
    float back = apartOn(world, world.game.clones.ptr[0].state.position, firstFrame);
    world.claim(Topic.clones, "A clone does what was recorded, through the same physics: at the end of its loop, stood out to a whole second, it stands where the player came to stand after the recording stopped, and then it starts over where the recording began, its first frame taking it where the player's first frame took the player.", world.game.clones.length == 1 && apart < CLONE_AGREES && back < CLONE_AGREES, Measure.of("frames recorded", frames), Measure.of("clone this far from where the player ended", apart), Measure.of("after starting over, this far from the player's first frame", back));
}

enum double LONG_RECORDING_SECONDS = 300;
enum double LONG_RECORDING_SLACK = 0.1;
enum uint MANY_CLONES = 27;

void cloneUnlimited(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    world.wait(LONG_RECORDING_SECONDS);
    Taping still = world.game.taping;
    world.game.toggleRecording();
    float lasted = world.game.clones.ptr[0].tape.duration().value;
    world.claim(Topic.clones, "A recording is as long as the player makes it: it goes on until the record key is pressed again, and the clone's loop is that long, stood out to the next whole second.", still == Taping.recording && fabs(lasted - ceil(lasted - LONG_RECORDING_SLACK)) < LONG_RECORDING_SLACK && lasted >= LONG_RECORDING_SECONDS && lasted < LONG_RECORDING_SECONDS + 1 + LONG_RECORDING_SLACK, Measure.of("seconds recorded", LONG_RECORDING_SECONDS), Measure.of("seconds the clone loops over", lasted));
    foreach (_; 1 .. MANY_CLONES) {
        world.game.toggleRecording();
        world.step();
        world.game.toggleRecording();
    }
    world.claim(Topic.clones, "There is no limit on how many clones there are.", world.game.clones.length == MANY_CLONES, Measure.of("recordings made", MANY_CLONES), Measure.of("clones", world.game.clones.length));
}

void cloneMine(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.game.toggleRecording();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    world.game.toggleRecording();
    uint mined = world.game.inventory.countOf(ground);
    world.wait(needed + MINING_SLACK_SECONDS);
    uint after = world.game.inventory.countOf(ground);
    uint carried = world.game.clones.ptr[0].inventory.countOf(ground);
    world.claim(Topic.clones, "A clone mines as it was recorded, and keeps what it mines: the block goes into the clone's own inventory and not the player's.", mined == 1 && after == 1 && carried == 1, Measure.of("held by the player after recording", mined), Measure.of("held by the player after one loop", after), Measure.of("held by the clone", carried));
    world.game.deleteClone(world.game.clones.ptr[0].id);
    world.claim(Topic.clones, "Deleting a clone hands the player what it held.", world.game.clones.length == 0 && world.game.inventory.countOf(ground) == 2, Measure.of("clones left", world.game.clones.length), Measure.of("held by the player", world.game.inventory.countOf(ground)));
}

enum uint CLONE_BLOCKS = 5;
enum uint GIVEN_BLOCKS = 3;
enum double PLACE_PAUSE_SECONDS = 0.5;

void clonePlace(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = named("base:wood-planks");
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(planks, CLONE_BLOCKS - 1));
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
    world.game.inventory.gain(Stack(planks, 1));
    world.check(world.placeBlock(), "could not place the block while recording");
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.check(world.breakBlock(), "could not take the recorded block back");
    double loop = world.game.clones.ptr[0].tape.duration().value;
    world.wait(2 * loop);
    uint kept = world.game.inventory.countOf(planks);
    bool empty = !(world.targetMaterial().exists && world.targetMaterial().value == planks.block);
    world.claim(Topic.clones, "A clone uses nothing of the player's: with nothing of its own to place, it places nothing, however much the player holds.", kept == CLONE_BLOCKS && empty, Measure.of("held by the player before", CLONE_BLOCKS), Measure.of("after two loops", kept));
    world.game.clones.ptr[0].inventory.gain(Stack(planks, GIVEN_BLOCKS));
    world.wait(loop);
    uint left = world.game.clones.ptr[0].inventory.countOf(planks);
    world.claim(Topic.clones, "A clone places from its own inventory.", left == GIVEN_BLOCKS - 1 && world.game.inventory.countOf(planks) == CLONE_BLOCKS, Measure.of("given to the clone", GIVEN_BLOCKS), Measure.of("left with it", left));
}

void cloneLiving(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([41, 42, 43, 44]);
    Stack kind = Stack.ofLiving(named("base:oak-leaves"), 1, genes, GROUND_BRED);
    world.game.inventory = Inventory.init;
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
    world.game.inventory.slots[0] = kind;
    world.check(world.placeBlock(), "could not place the leaves while recording");
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.check(world.breakBlock() && world.game.inventory.countOfKind(kind) == 1, "could not take the leaves back");
    world.game.inventory = Inventory.init;
    world.game.clones.ptr[0].inventory.gain(kind);
    world.wait(world.game.clones.ptr[0].tape.duration().value);
    uint left = world.game.clones.ptr[0].inventory.countOfKind(kind);
    bool broke = world.breakBlock();
    world.link(Topic.plants, Topic.clones, "A clone places living blocks with their genes: what it set down comes back the same strain.", left == 0 && broke && world.game.inventory.countOfKind(kind) == 1, Measure.of("left with the clone", left), Measure.of("of that strain taken back", world.game.inventory.countOfKind(kind)));
}

enum uint CHAT_POSTED = 10;

void uiChat(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.chat.clear();
    foreach (index; 0 .. CHAT_POSTED) {
        char[LINE_CAPACITY] buffer;
        world.game.write(0, printed(buffer[], "message %u", index));
        world.step();
    }
    size_t kept = world.game.chat.length;
    char[LINE_CAPACITY] firstBuffer;
    const(char)[] first = describe(world.game.chat.ptr[0], firstBuffer[]);
    Writer writer;
    CHAT.write(world.game, writer);
    world.game.chat.clear();
    Remap remap;
    CHAT.read(world.game, writer.bytes.slice(), remap);
    writer.bytes.release();
    char[LINE_CAPACITY] backBuffer;
    const(char)[] back = describe(world.game.chat.ptr[0], backBuffer[]);
    world.claim(Topic.screens, "Every message is kept, not only the few shown at once.", kept == CHAT_POSTED && CHAT_POSTED > MOST_NOTES, Measure.of("posted", CHAT_POSTED), Measure.of("kept", kept), Measure.of("shown at once", MOST_NOTES));
    world.link(Topic.saves, Topic.screens, "The messages are in the save: read back, the first says what it said.", world.game.chat.length == kept && back == first, Measure.of("read back", world.game.chat.length));
    foreach (tab; 0 .. JournalTab.max + 1) {
        world.game.closeScreen();
        world.game.journalTab = cast(JournalTab) tab;
        world.open(Screen.journal);
        Hud hud;
        Controls controls = Controls.make();
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "Each tab of the journal fits at every size: achievements, quests and messages.", broken == 0, Measure.of("tab", tab), Measure.of("that overran", broken));
        hud.release();
    }
    world.game.closeScreen();
}

uint goalNamed(const(char)[] name) {
    uint goal = 0;
    while (goal < guide.goals.length && guide.goals.ptr[goal].name != name) {
        goal += 1;
    }
    return goal;
}

void questSignals(ref Script world) {
    Bench bench = benchUnder(world);
    uint lever = goalNamed("game:quest-lever");
    world.check(lever < guide.goals.length, "no quest asks for a lever");
    if (!world.isFailed) {
        bool before = world.game.goalsDone.has(lever);
        bench.set(world, Cell(1, 3, 3), "game:lever");
        world.claim(Topic.learning, "Quests follow the systems of the wiki: setting a lever down meets the signals quest that asks for one.", !before && world.game.goalsDone.has(lever), Measure.of("quest", guide.goals.ptr[lever].topic));
    }
}

enum double PLACE_LANDING_SECONDS = 4;

void worldPlaces(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.reached.clear();
    world.wait(walk.SETTLE_SECONDS);
    size_t atStart = world.game.reached.length;
    uint city = sightTitled(world, "a city");
    if (!world.isFailed) {
        KindTag cityTag = sightAt(world.game.world.graph, city).ground;
        world.game.rules = Rules.creative;
        bool flown = goToSight(world.game, city, Arrival.upon);
        world.wait(walk.SETTLE_SECONDS);
        bool byFlying = isReached(world.game, cityTag);
        world.game.rules = Rules.survival;
        world.game.mode = MovementMode.walk;
        world.wait(PLACE_LANDING_SECONDS);
        bool onFoot = isReached(world.game, cityTag);
        world.claim(Topic.learning, "A place of the world is reached by standing on it in survival: the ground the body starts on counts at once, a city flown to in creative does not count, and standing on that city in survival does.", atStart == 1 && flown && !byFlying && onFoot, Measure.of("reached at the start", atStart), Measure.of("reached by flying there", byFlying), Measure.of("reached standing on it", onFoot), Measure.of("places this world has", placeCount(world.game)));
        size_t kept = world.game.reached.length;
        Writer writer;
        PLACES.write(world.game, writer);
        world.game.reached.clear();
        Remap remap;
        PLACES.read(world.game, writer.bytes.slice(), remap);
        writer.bytes.release();
        world.link(Topic.saves, Topic.learning, "The places reached are in the save.", world.game.reached.length == kept && isReached(world.game, cityTag), Measure.of("places", kept));
    }
}

void cloneGoal(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    uint goal = 0;
    while (goal < guide.goals.length && guide.goals.ptr[goal].name != "game:first-clone") {
        goal += 1;
    }
    world.check(goal < guide.goals.length, "no goal asks for a clone");
    if (!world.isFailed) {
        bool before = world.game.goalsDone.has(goal);
        world.game.toggleRecording();
        world.wait(PLACE_PAUSE_SECONDS);
        world.game.toggleRecording();
        world.claim(Topic.clones, "Making a first clone is one of the first things to do: a goal right after the first pickaxe is met when a recording becomes a clone.", !before && world.game.goalsDone.has(goal) && world.game.clones.length == 1, Measure.of("goal met before", before), Measure.of("clones made", world.game.clones.length));
    }
}

void cloneOpen(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    world.wait(PLACE_PAUSE_SECONDS);
    world.game.toggleRecording();
    world.mode(MovementMode.noclip);
    world.press(walk.WALL_DISTANCE / walk.NOCLIP_SPEED, Key.back);
    world.look(degrees(0), degrees(0));
    world.step();
    AimKind seen = world.game.aim.kind;
    world.interact();
    world.claim(Topic.clones, "Aiming at a clone and using it opens it.", seen == AimKind.clone && world.game.screen == Screen.clone && world.game.shownClone == world.game.clones.ptr[0].id);
    Item filler = world.game.inventory.slots[0].item;
    uint held = world.game.inventory.slots[0].count;
    UiAction send = {kind: UiKind.slot, index: 0};
    world.game.apply(send, Click.quick);
    world.claim(Topic.clones, "Standing by a clone, the player can hand it things.", world.game.clones.ptr[0].inventory.countOf(filler) == held && world.game.inventory.slots[0].isEmpty, Measure.of("handed over", held));
    Controls controls = Controls.make();
    UiAction rename = actOn(&renameClone, world.game.clones.ptr[0].id);
    world.game.apply(rename, Click.primary);
    foreach (typed; "dig") {
        typeText(world.game, typed);
    }
    controls.keyDown(world.game, ERASE_KEY, KeyStroke.first);
    typeText(world.game, 'g');
    controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
    char[LABEL_CAPACITY] buffer;
    const(char)[] given = cloneTitle(*world.game.clones.ptr[0], buffer[]);
    world.claim(Topic.screens, "A clone can be named: what is typed after choosing to rename it becomes its name.", given == "dig" && world.game.screen == Screen.clone, Measure.of("name", given));
}

enum uint SPOOL_SLOT = 0;
enum double SPOOL_WALK_SECONDS = 0.5;
enum double SPOOL_TURN_SECONDS = 0.1;

void recordOntoSpool(ref Script world, double seconds) {
    world.game.toggleRecording();
    world.press(seconds, Key.forward);
    world.game.toggleRecording();
}

bool placeSpool(ref Script world, Stack spool) {
    world.game.inventory.slots[SPOOL_SLOT] = spool;
    world.material(SPOOL_SLOT + 1);
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool placed = world.placeBlock();
    world.step();
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    return placed;
}

void cloneSpool(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.gain(Stack(spoolItem, 1));
    world.press(CLONE_ASIDE_SECONDS, Key.left);
    world.wait(walk.SETTLE_SECONDS);
    recordOntoSpool(world, SPOOL_WALK_SECONDS);
    size_t written = world.game.tapes.length;
    size_t idle = world.game.clones.length;
    bool placed = placeSpool(world, writtenSpool(0));
    size_t playing = world.game.clones.length;
    world.claim(Topic.clones, "A recording can be kept on a spool: recording while holding a blank spool writes it onto the spool and starts no clone, and setting that spool down starts a clone there.", written == 1 && idle == 0 && placed && playing == 1, Measure.of("recordings written", written), Measure.of("clones before the spool was set down", idle), Measure.of("after", playing));
    if (!world.isFailed) {
        CharacterState begun = world.game.clones.ptr[0].tape.start;
        Beacon spool = world.game.clones.ptr[0].spool.value;
        Graph* graph = &world.game.world.graph;
        Point!float middle = graph.ownView.nodeToNode(graph.slotOf(spool.chunk.node).value, graph.slotOf(begun.position.node).value) * world.game.blockCenter(spool.chunk, spool.cell);
        Vec3!float off = (begun.position.local.inverse() * middle).v.spatial().rejectAlong(begun.up);
        float recorded = world.game.tapes.ptr[0].offCenter.magnitude;
        world.claim(Topic.clones, "A clone started from a spool begins as far to the side of the spool's middle as the recording began from its cell's, so a path is replayed from where in the cell it was walked.", recorded > 0 && fabs(off.magnitude - recorded) < CLONE_AGREES, Measure.of("recorded this far from a cell's middle", recorded), Measure.of("begun this far from the spool's", off.magnitude));
    }
    uint held = world.game.inventory.countOfKind(writtenSpool(0));
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool broke = world.breakBlock();
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    uint kept = world.game.inventory.countOfKind(writtenSpool(0));
    world.claim(Topic.clones, "Picking a recorded spool up again stops its clone and keeps the recording: breaking one that was set down ends the clone it started and gives back the recorded spool, not a blank one.", broke && kept == held + 1 && world.game.clones.length == 0, Measure.of("recorded spools in hand before", held), Measure.of("after breaking it", kept), Measure.of("clones after", world.game.clones.length));
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(writtenSpool(0));
    uint spools = world.game.inventory.countOfKind(writtenSpool(0));
    world.claim(Topic.crafting, "A recorded spool is never used up as an ingredient: with only a recorded spool, the recipe that takes a spool cannot be made.", spools > 0 && !world.game.canQueue(recipeNamed(UNSPOOL_RECIPE)), Measure.of("recorded spools held", spools), Measure.of("recipe", UNSPOOL_RECIPE));
}

void cloneBreaksSpool(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(spoolItem, 1));
    recordOntoSpool(world, SPOOL_WALK_SECONDS);
    walk.snapToCell(world);
    world.check(placeSpool(world, writtenSpool(0)) && world.game.clones.length == 1, "could not set the recorded spool down");
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    double needed = world.game.breakTimeOf(spoolItem.block).value;
    world.game.toggleRecording();
    world.press(needed + MINING_SLACK_SECONDS, Key.mine);
    world.game.toggleRecording();
    world.check(world.game.clones.length == 1 && world.game.inventory.countOfKind(writtenSpool(0)) == 1, "breaking the spool while recording left %zu clones", world.game.clones.length);
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool placed = placeSpool(world, writtenSpool(0));
    world.wait(2 * world.game.clones.ptr[0].tape.duration().value);
    uint carried = world.game.clones.ptr[0].inventory.countOfKind(writtenSpool(0));
    world.claim(Topic.clones, "A clone that breaks a recorded spool keeps it with its recording, and the clone that spool had started stops, as when the player breaks it.", placed && carried == 1 && world.game.clones.length == 1 && world.game.inventory.countOfKind(writtenSpool(0)) == 0, Measure.of("recorded spools the clone holds", carried), Measure.of("clones left", world.game.clones.length));
}

enum string UNSPOOL_RECIPE = "game:unwind-spool";

enum float ZONE_CELLS = 24;
enum float ZONE_STAND_CELLS = 2;
enum double ZONE_SETTLE_SECONDS = 2;
enum double ZONE_JUMP_SECONDS = 1.5;
enum float ZONE_JUMP_AGREES = 0.004f;
immutable float[3] ZONE_WEIGHTS = [0.5f, 1.4f, 2.0f];

Position zonePosition(ref Script world, float x, float y, float z) {
    return walk.columnPosition(world, rootSite(world.game.world.graph.anchorSlot), x, y, z);
}

void zonesJump(ref Script world) {
    world.structure("weights");
    foreach (index, weight; ZONE_WEIGHTS) {
        world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (index + 0.5f) * ZONE_CELLS), Length(0));
        world.wait(ZONE_SETTLE_SECONDS);
        world.check(world.isOnGround(), "not standing in zone %zu", index);
        float rest = world.altitude().value;
        float highest = rest;
        world.onStep(StepHook(&highestHook, &highest));
        world.press(world.timestep.value, Key.up);
        world.wait(ZONE_JUMP_SECONDS);
        world.onStep(StepHook.init);
        float rose = highest - rest;
        float expected = world.game.character.jumpHeight.value / weight;
        world.claim(Topic.gravity, "In a zone that declares its weight, a jump clears the ordinary jump height divided by the weight.", fabs(rose - expected) < ZONE_JUMP_AGREES, Measure.of("weight", weight), Measure.of("rose", rose), Measure.of("jump height over weight", expected));
    }
}

enum uint SPUN_ZONE = 1;
enum uint STILL_ZONE = 4;
enum float STILL_ZONE_STAND = -8.5f;

void shipSpins(ref Script world) {
    import common.worldgen.blueprint : Spin;
    world.structure("ship");
    walk.spawn(world);
    world.wait(ZONE_SETTLE_SECONDS);
    uint spinning = 0;
    uint still = 0;
    foreach (ref zone; world.game.world.graph.structures.blueprint.zones.slice()) {
        if (zone.spin == Spin.spinning) {
            spinning += 1;
        } else {
            still += 1;
        }
    }
    world.claim(Topic.gravity, "Every zone of the Ship spins: its cabins, pivots, tethers and trunk declare their down as spinning, so turning fast there turns the stomach.", spinning > 0 && still == 0, Measure.of("spinning zones", spinning), Measure.of("still zones", still));
}
enum double STRIP_WAIT_SECONDS = 600;

float jumpRise(ref Script world, Position stand) {
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float rest = world.altitude().value;
    float highest = rest;
    world.onStep(StepHook(&highestHook, &highest));
    world.press(world.timestep.value, Key.up);
    world.wait(ZONE_JUMP_SECONDS);
    world.onStep(StepHook.init);
    return highest - rest;
}

void bodyStrip(ref Script world) {
    world.structure("weights");
    Position stand = zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS);
    float bare = jumpRise(world, stand);
    float sick = slidingAfter(world, SICK_FAST_SECONDS);
    world.wait(SICK_PASSES_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(named("pharmacology:motion-strip"), 1));
    world.material(1);
    bool used = world.interact();
    float steady = slidingAfter(world, SICK_FAST_SECONDS);
    float lower = jumpRise(world, stand);
    uint left = world.game.inventory.countOf(named("pharmacology:motion-strip"));
    world.wait(STRIP_WAIT_SECONDS, CONDITIONING_STEP);
    float after = jumpRise(world, stand);
    world.link(Topic.body, Topic.perception, "A motion strip put on stops turnsick and takes a fifth off the height of a jump, uses the strip up, and wears off after ten minutes.", used && left == 0 && sick > 0 && steady == 0 && fabs(lower - bare * 0.8f) < ZONE_JUMP_AGREES && fabs(after - bare) < ZONE_JUMP_AGREES, Measure.of("sliding without", sick), Measure.of("sliding with it", steady), Measure.of("jump before", bare), Measure.of("jump with it", lower), Measure.of("jump once worn off", after));
}
enum double CONDITIONING_WAIT_SECONDS = 600;
enum Time CONDITIONING_STEP = Time(0.1f);
enum double TRACK_WAIT_SECONDS = 60;
enum float SPUN_ZONE_WEIGHT = 1.4f;
enum float HEAVY_ZONE_WEIGHT = 1.8f;
enum float CONDITIONED_AGREES = 0.01f;
enum string CONDITIONING_STONE = "base:granite";

float conditionedAfter(ref Script world, double seconds) {
    world.wait(seconds, CONDITIONING_STEP);
    return world.game.conditioning.at(SPUN_ZONE_WEIGHT);
}

void bodyConditioning(ref Script world) {
    world.structure("weights");
    Position stand = zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS);
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float fresh = slidingAfter(world, SICK_FAST_SECONDS);
    Time slow = world.game.breakTimeOf(materialNamed(CONDITIONING_STONE));
    world.wait(SICK_PASSES_SECONDS);
    float used = conditionedAfter(world, CONDITIONING_WAIT_SECONDS);
    float later = slidingAfter(world, SICK_FAST_SECONDS);
    Time quicker = world.game.breakTimeOf(materialNamed(CONDITIONING_STONE));
    float expected = 1 - cast(float) exp(-world.game.time.value / 480);
    float elsewhere = world.game.conditioning.at(HEAVY_ZONE_WEIGHT);
    world.claim(Topic.perception, "Turnsick is at its worst in the first minutes at a weight and fades as the body gets used to it; another weight is still new.", used > 0.5f && later < fresh / 2 && elsewhere == 0, Measure.of("sliding at first", fresh), Measure.of("sliding ten minutes on", later), Measure.of("used to 1.4", used), Measure.of("used to 1.8", elsewhere));
    world.link(Topic.gravity, Topic.blocks,"In a spun place heavier than a ground, mining is slow until the body is used to the weight.", quicker < slow, Measure.of("seconds for granite at first", slow.value), Measure.of("ten minutes on", quicker.value));
    world.check(fabs(used - expected) < CONDITIONED_AGREES, "after %.0f seconds the body is %.3f used to the weight, and the time says %.3f", world.game.time.value, used, expected);
    float bare = gainedStanding(world, stand);
    Maybe!BlockSpot floor = spotAt(world.game, world.game.underFoot());
    world.check(floor.exists, "found no block under the standing body");
    if (!world.isFailed) {
        world.game.world.setVoxel(floor.value.chunk, coordsOfBlock(world.game, floor.value), materialNamed("ship:track"));
        float tracked = gainedStanding(world, stand);
        world.claim(Topic.gravity, "The assembly deck's track builds that sooner than a bare deck does.", tracked > bare * 2, Measure.of("share of what was left gained on bare floor", bare), Measure.of("on the track", tracked));
    }
}

float gainedStanding(ref Script world, Position stand) {
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float before = world.game.conditioning.at(SPUN_ZONE_WEIGHT);
    float after = conditionedAfter(world, TRACK_WAIT_SECONDS);
    return (after - before) / (1 - before);
}
enum double SICK_TURN_DEGREES = 90;
enum double SICK_FAST_SECONDS = 0.2;
enum double SICK_SLOW_SECONDS = 3;
enum double SICK_PASSES_SECONDS = 3;

float slidingAfter(ref Script world, double seconds) {
    world.turn(degrees(SICK_TURN_DEGREES), degrees(0), seconds);
    return world.game.world.view.afterimageTime.value;
}

void zonesTurnsick(ref Script world) {
    world.structure("weights");
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float fast = slidingAfter(world, SICK_FAST_SECONDS);
    float warped = world.game.world.view.warp.strength;
    world.wait(SICK_PASSES_SECONDS);
    float passed = world.game.world.view.afterimageTime.value;
    float slow = slidingAfter(world, SICK_SLOW_SECONDS);
    world.game.comfort = Ratio(0);
    float comforted = slidingAfter(world, SICK_FAST_SECONDS);
    world.game.comfort = Ratio(1);
    world.game.placeAt(zonePosition(world, STILL_ZONE_STAND, ZONE_STAND_CELLS, (STILL_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.wait(SICK_PASSES_SECONDS);
    float still = slidingAfter(world, SICK_FAST_SECONDS);
    bool held = world.game.characterState.hold == Hold.declared;
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, -0.5f * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float onGround = slidingAfter(world, SICK_FAST_SECONDS);
    world.claim(Topic.perception, "Only a spinning place turns the stomach: in a zone that declares a down but does not spin, as on the Escher stairs, a fast turn leaves no trail.", held && fast > 0 && still == 0, Measure.of("trail in the spinning zone", fast), Measure.of("trail in the still zone", still));
    world.claim(Topic.perception, "Turning the view fast in a place with a declared weight leaves it sliding and warped for a moment, and then it settles.", fast > 0 && warped > 0 && passed == 0, Measure.of("trail after a fast turn", fast), Measure.of("warp", warped), Measure.of("trail seconds later", passed));
    world.claim(Topic.perception, "A slow turn does not, nor does a fast one with the comfort setting at nothing, nor one on open ground.", slow == 0 && comforted == 0 && onGround == 0, Measure.of("after a slow turn", slow), Measure.of("with no comfort effects", comforted), Measure.of("on open ground", onGround));
}

enum float SPOOL_WEIGHT_AGREES = 0.002f;
enum float LEVEL_ZONE_SPUN = 1.4f;
enum string SPOOL_NAMED_AT = "made at 1.4 g";
enum size_t SPOOL_NAME_CAPACITY = 128;
enum double SPOOL_RECORD_SECONDS = 0.5;

void zonesSpool(ref Script world) {
    world.structure("weights");
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(spoolItem, 1));
    world.game.toggleRecording();
    world.wait(SPOOL_RECORD_SECONDS);
    world.game.toggleRecording();
    uint slot = 0;
    while (slot < world.game.inventory.slots.length && !world.game.inventory.slots[slot].tape.exists) {
        slot += 1;
    }
    world.check(slot < world.game.inventory.slots.length && world.game.tapes.length == 1, "recording with a blank spool in hand did not write a spool");
    if (!world.isFailed) {
        char[SPOOL_NAME_CAPACITY] buffer;
        const(char)[] name = stackName(world.game, world.game.inventory.slots[slot], buffer[]);
        float weight = world.game.tapes.ptr[0].weight.value.value;
        bool named = name.length >= SPOOL_NAMED_AT.length && name[$ - SPOOL_NAMED_AT.length .. $] == SPOOL_NAMED_AT;
        world.link(Topic.gravity, Topic.clones, "A spool says what weight its recording was made at.", fabs(weight - LEVEL_ZONE_SPUN) < SPOOL_WEIGHT_AGREES && named, Measure.of("weight kept", weight), Measure.of("name", name));
    }
}

enum float WALL_STAND_X = -6.5f;
enum float WALL_STAND_Y = 6;
enum float WALL_ALONG_SHARE = 0.25f;
enum uint SIDEWAYS_ZONE = 4;
enum float LEAST_WALL_ALTITUDE = 0.15f;
enum float MOST_WALL_ALTITUDE = 0.4f;
enum double MOST_ZONE_TILT = 3;

void zonesWall(ref Script world) {
    world.structure("weights");
    world.game.placeAt(zonePosition(world, WALL_STAND_X, WALL_STAND_Y, (SIDEWAYS_ZONE + WALL_ALONG_SHARE) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float altitude = world.altitude().value;
    double tilt = world.floorTilt().value / RADIANS_PER_DEGREE;
    world.claim(Topic.gravity, "A zone's declared down holds the body: where it points sideways, a body stands on a wall, upright to it and well above the ground below.", world.isOnGround() && altitude > LEAST_WALL_ALTITUDE && altitude < MOST_WALL_ALTITUDE && tilt < MOST_ZONE_TILT, Measure.of("above the ground", altitude), Measure.of("floor tilt in degrees", tilt));
}

enum uint RAMP_ZONE = 3;
enum uint RAMP_SAMPLES = 8;
enum float RAMP_AGREES = 0.02f;

void zonesRamp(ref Script world) {
    world.structure("weights");
    float worst = 0;
    foreach (sample; 0 .. RAMP_SAMPLES) {
        float share = (sample + 0.5f) / RAMP_SAMPLES;
        Position at = zonePosition(world, 0.5f, ZONE_STAND_CELLS, (RAMP_ZONE + share) * ZONE_CELLS);
        float strength = world.game.world.graph.ensureGravityAt(at).strength;
        worst = higherOf(worst, cast(float) fabs(strength - (1 + 0.4f * share)));
    }
    world.claim(Topic.gravity, "A zone's weight can change evenly along it, from one end to the other.", worst < RAMP_AGREES, Measure.of("farthest from an even change", worst), Measure.of("places measured", RAMP_SAMPLES));
}

enum double SECONDS_PER_MINUTE = 60;
enum int SHIP_SCENE_AHEAD = 3;
enum uint MOST_SOWN_SEARCHED = 2187;

enum ShipFoot : ubyte {
    scene,
    found,
}

enum size_t MOST_SOWN_KEPT = 16;

struct SownSearch {
    Maybe!SiteFrame first;
    uint searched;
    uint sown;
    SiteFrame[MOST_SOWN_KEPT] kept;
}

SownSearch searchSown(ref Script world, uint most, uint wanted) {
    Graph* graph = &world.game.world.graph;
    return searchSownFrom(world, rootSite(graph.anchorSlot), ROOT, most, wanted);
}

SownSearch searchSownFrom(ref Script world, SiteFrame from, HorosphereId over, uint most, uint wanted) {
    import common.worldgen.structure : rootedCorner;
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_SOWN_SEARCHED] sites;
    HashMap!(NodeKey, Present) seen;
    sites[0] = graph.view.moveToLevel(from, 0);
    seen.insert(NodeKey(graph.view.ensureSiteHash(sites[0], SitePart.vertex)), Present.init);
    size_t count = 1;
    SownSearch found;
    while (found.sown < wanted && found.searched < most && found.searched < count) {
        SiteFrame site = sites[found.searched];
        found.searched += 1;
        Site ground;
        graph.view.ensureHorospheresAt(graph.view.rootedCorner(site.node, site.corner).key.slot);
        if ((*graph).probeWorldSown(siteOf(site), over, &ground)) {
            if (!found.first.exists) {
                found.first = Maybe!SiteFrame.of(frameOf(ground));
            }
            if (found.sown < MOST_SOWN_KEPT) {
                found.kept[found.sown] = frameOf(ground);
            }
            found.sown += 1;
        }
        foreach (neighbor; graph.view.ensureNeighbors(site)) {
            SiteFrame level = graph.view.moveToLevel(neighbor, 0);
            NodeKey key = NodeKey(graph.view.ensureSiteHash(level, SitePart.vertex));
            if (count < sites.length && seen.find(key) is null) {
                seen.insert(key, Present.init);
                sites[count] = level;
                count += 1;
            }
        }
    }
    seen.release();
    return found;
}

struct NodeKey {
    ulong vertex;

    size_t toHash() const {
        return cast(size_t) vertex;
    }
}

SiteFrame shipGround(ref Script world, ShipFoot foot) {
    Graph* graph = &world.game.world.graph;
    final switch (foot) {
        case ShipFoot.scene:
            return graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), SHIP_SCENE_AHEAD), 0);
        case ShipFoot.found:
            SownSearch search = searchSown(world, MOST_SOWN_SEARCHED, 1);
            world.check(search.first.exists, "no ship's foot stands among the %u ground vertices nearest the start", search.searched);
            if (search.first.exists) {
                return search.first.value;
            } else {
                return rootSite(graph.anchorSlot);
            }
    }
}

enum Bend : ubyte {
    straight,
    down,
    up,
}

Bend shipBendAfter(int edge) {
    if (edge == 0 || edge == SHIP_LINK_EDGES - 2) {
        return Bend.down;
    } else if (edge == SHIP_FIRST_CABIN_EDGE - 1 || edge == SHIP_FIRST_CABIN_EDGE + SHIP_CABIN_EDGES - 1) {
        return Bend.up;
    } else {
        return Bend.straight;
    }
}

SiteFrame shipOnward(ref Graph graph, SiteFrame path, int edge) {
    SiteFrame next = forwarded(path, 1);
    final switch (shipBendAfter(edge)) {
        case Bend.straight:
            return next;
        case Bend.down:
            return graph.view.turnSite(next, Turn.pitchDown);
        case Bend.up:
            return graph.view.turnSite(next, Turn.pitchUp);
    }
}

SiteFrame shipBack(ref Graph graph, SiteFrame path, int edge) {
    final switch (shipBendAfter(edge - 1)) {
        case Bend.straight:
            return forwarded(path, -1);
        case Bend.down:
            return forwarded(graph.view.turnSite(path, Turn.pitchUp), -1);
        case Bend.up:
            return forwarded(graph.view.turnSite(path, Turn.pitchDown), -1);
    }
}

SiteFrame shipPath(ref Script world, SiteFrame arm, int edge) {
    Graph* graph = &world.game.world.graph;
    SiteFrame path = arm;
    foreach (walked; 0 .. edge) {
        path = shipOnward(*graph, path, walked);
    }
    return graph.view.moveToLevel(path, 0);
}

SiteFrame shipBeyond(ref Script world, SiteFrame arm) {
    return world.game.world.graph.view.moveToLevel(forwarded(shipPath(world, arm, SHIP_LINK_EDGES - 1), 1), 0);
}

SiteFrame shipHome(ref Script world, ShipFoot foot) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, foot), Turn.pitchUp);
    SiteFrame top = graph.view.moveToLevel(forwarded(up, TRUNK_LANDINGS), 0);
    SiteFrame path = graph.view.turnSite(top, Turn.pitchDown);
    foreach_reverse (edge; 1 .. SHIP_CABIN_MIDDLE + 1) {
        path = shipBack(*graph, path, edge);
    }
    return graph.view.moveToLevel(path, 0);
}

enum float MOST_WEIGHT_STEP = 0.02f;
enum double MOST_DOWN_TURN = 2;

struct GravityWatch {
    Position last;
    Vec3!float up = ZERO_VECTOR;
    float weight = 0;
    float mostWeight = 0;
    double mostTurn = 0;
    uint steps;
}

void watchGravity(ref Script world, void* context) {
    GravityWatch* watch = cast(GravityWatch*) context;
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    Gravity gravity = (*graph).ensureGravityAt(here);
    if (watch.steps > 0) {
        Shift!float carried = here.local.inverse() * graph.ownView.nodeToNode(graph.slotOf(watch.last.node).value, graph.slotOf(here.node).value) * watch.last.local;
        Vec4!float moved = carried.m * Vec4!float([watch.up.x, watch.up.y, watch.up.z, 0]);
        Vec3!float was = moved.spatial();
        double cosine = clamped(cast(double)(was.dot(gravity.up) / was.magnitude), -1.0, 1.0);
        watch.mostTurn = higherOf(watch.mostTurn, acos(cosine) / RADIANS_PER_DEGREE);
        watch.mostWeight = higherOf(watch.mostWeight, cast(float) fabs(gravity.strength - watch.weight));
    }
    watch.last = here;
    watch.up = gravity.up;
    watch.weight = gravity.strength;
    watch.steps += 1;
}

void shipConnected(ref Script world) {
    world.structure("ship");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the ground outside the trunk's door");
    float started = world.altitude().value;
    double began = world.time.value;
    GravityWatch watch;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.hook = StepHook.init;
    world.wait(walk.SETTLE_SECONDS);
    double minutes = (world.time.value - began) / SECONDS_PER_MINUTE;
    float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    world.claim(Topic.structures, "From the ground a body can walk up the trunk into the keel of a middle cabin, up through its decks and along its tether to a pivot of the Ship, without ever leaving the world.", reached == stops && world.isOnGround() && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES, Measure.of("stops reached", reached), Measure.of("started this high", started), Measure.of("ended this high", world.altitude().value), Measure.of("weight where it ended", weight), Measure.of("minutes the test walker took", minutes));
    world.claim(Topic.gravity, "The Ship's weight never cuts: all the way from the ground to a pivot it changes by less than a fiftieth of a gravity from one step to the next.", watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("largest change in one step", watch.mostWeight));
    world.claim(Topic.gravity, "Down in the Ship never swings: all the way from the ground to a pivot its direction turns by less than two degrees from one step to the next.", watch.mostTurn < MOST_DOWN_TURN, Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("steps watched", watch.steps));
    world.passage(Place.trunkFoot, Place.trunk, Way.walked, reached == stops);
    world.passage(Place.trunk, Place.shipPivot,Way.walked, reached == stops && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES);
}

enum int TREAD_CORNER_CELLS = 9;
enum float DOOR_OUTSIDE_X = -7;
enum float DOOR_STAND_LIFT = 0.06f;
enum int CLIMBED_EDGES = 4;
enum float CLIMBED_SHARE = 0.9f;
enum size_t MOST_SEEN_STOPS = 64;

Position trunkSpot(ref Script world, SiteFrame up, float x, float y, int height) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
    return walk.columnPosition(world, near, x, y, height % cells);
}

void shipDefaultClimb(ref Script world) {
    world.defaultWorld();
    Array!Material seen;
    sampleTrunk(world, ShipFoot.found, seen);
    Material tread = materialNamed("base:limestone");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    Position[MOST_SEEN_STOPS] stops;
    size_t count = 0;
    foreach (height; 0 .. TRUNK_CHECKED_CELLS) {
        uint cells = 0;
        float sumX = 0;
        float sumY = 0;
        foreach (x; 0 .. TRUNK_CROSS) {
            foreach (y; 0 .. TRUNK_CROSS) {
                if (seen.ptr[(height * TRUNK_CROSS + x) * TRUNK_CROSS + y] == tread) {
                    cells += 1;
                    sumX += TRUNK_SHELL_LOW + x + 0.5f;
                    sumY += TRUNK_SHELL_LOW + y + 0.5f;
                }
            }
        }
        if (cells == TREAD_CORNER_CELLS && count < MOST_SEEN_STOPS) {
            if (count == 0) {
                world.game.placeAt(trunkSpot(world, up, DOOR_OUTSIDE_X, sumY / cells, 0), Length(DOOR_STAND_LIFT));
            }
            stops[count] = trunkSpot(world, up, sumX / cells, sumY / cells, height + 1);
            count += 1;
        }
    }
    seen.release();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the ground outside the trunk's door in the default world");
    float started = world.altitude().value;
    size_t reached = climb.followStops(world, stops[0 .. count]);
    world.wait(walk.SETTLE_SECONDS);
    float gained = world.altitude().value - started;
    float wanted = CLIMBED_EDGES * world.game.world.graph.view.edgeOf() * CLIMBED_SHARE;
    bool climbed = count > 0 && reached == count && world.isOnGround() && gained > wanted;
    world.claim(Topic.structures, "In Worlds a body standing outside the trunk's door walks in and climbs its stair.", climbed, Measure.of("corner treads climbed", reached), Measure.of("height gained", gained));
    world.passage(Place.trunkFoot, Place.trunk, Way.walked, climbed);
}

enum double HIKE_SECONDS = 90;
enum double HIKE_STUCK_SECONDS = 2;
enum double HIKE_DODGE_SECONDS = 1.2;
enum float HIKE_PROGRESS = 0.05f;
enum float HIKE_ARRIVED = 0.2f;

void shipHike(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    Position door = trunkSpot(world, up, DOOR_OUTSIDE_X, 0, 1);
    world.wait(walk.SETTLE_SECONDS);
    float away = climb.waypointTo(world, door).horizontal.value;
    float best = away;
    double began = world.time.value;
    double progressed = began;
    uint dodges = 0;
    float left = away;
    world.hold(Key.forward);
    while (!world.isFailed && left > HIKE_ARRIVED && world.time.value - began < HIKE_SECONDS) {
        RouteWaypoint toward = climb.waypointTo(world, door);
        left = toward.horizontal.value;
        if (left < best - HIKE_PROGRESS) {
            best = left;
            progressed = world.time.value;
        }
        if (world.time.value - progressed > HIKE_STUCK_SECONDS) {
            Key side = Key.left;
            if (dodges % 4 >= 2) {
                side = Key.right;
            }
            world.press(HIKE_DODGE_SECONDS, side, Key.forward, Key.up);
            world.hold(Key.forward);
            dodges += 1;
            progressed = world.time.value;
        } else {
            world.look(toward.yaw, degrees(0));
            world.release(Key.up);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
                world.hold(Key.up);
            }
            world.step();
        }
    }
    world.releaseAll();
    bool arrived = !(left > HIKE_ARRIVED);
    world.claim(Topic.navigation, "In Worlds a body can walk from where it starts to the foot of the ship's trunk, steering straight at it, jumping what blocks it and stepping aside when stuck.", arrived, Measure.of("distance at the start", away), Measure.of("distance left", left), Measure.of("times it stepped aside", dodges), Measure.of("seconds", world.time.value - began));
    world.passage(Place.worldStart, Place.trunkFoot, Way.walked, arrived);
}

enum int TRUNK_CHECKED_CELLS = 96;
enum int TRUNK_SHELL_LOW = -5;
enum int TRUNK_SHELL_HIGH = 4;
enum int TRUNK_CROSS = TRUNK_SHELL_HIGH - TRUNK_SHELL_LOW + 1;
enum int TRUNK_KEEL_CHECKED_FROM = 996;
enum int TRUNK_KEEL_CHECKED_TO = 1020;
enum size_t TRUNK_SAMPLES = cast(size_t)(TRUNK_CHECKED_CELLS + TRUNK_KEEL_CHECKED_TO - TRUNK_KEEL_CHECKED_FROM) * TRUNK_CROSS * TRUNK_CROSS;

int trunkSampleHeight(int layer) {
    if (layer < TRUNK_CHECKED_CELLS) {
        return layer;
    } else {
        return TRUNK_KEEL_CHECKED_FROM + layer - TRUNK_CHECKED_CELLS;
    }
}

void sampleTrunk(ref Script world, ShipFoot foot, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, foot), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int layers = cast(int)(TRUNK_SAMPLES / (TRUNK_CROSS * TRUNK_CROSS));
    foreach (layer; 0 .. layers) {
        int height = trunkSampleHeight(layer);
        SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, height % cells), Length(TRUNK_CROSS * world.game.blockLength().value));
        foreach (x; TRUNK_SHELL_LOW .. TRUNK_SHELL_HIGH + 1) {
            foreach (y; TRUNK_SHELL_LOW .. TRUNK_SHELL_HIGH + 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, height % cells));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

void shipDefaultWorld(ref Script world) {
    world.structure("ship");
    Array!Material walked;
    sampleTrunk(world, ShipFoot.scene, walked);
    world.defaultWorld();
    Array!Material found;
    sampleTrunk(world, ShipFoot.found, found);
    size_t differing = 0;
    foreach (index; 0 .. walked.length) {
        if (walked.ptr[index] != found.ptr[index]) {
            differing += 1;
        }
    }
    SiteFrame home = shipHome(world, ShipFoot.found);
    Maybe!uint keel = cabinKindOf(shipGravityAt(world, home, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
    float pivot = shipGravityAt(world, home, 0, SHIP_PROBE_X).strength;
    world.claim(Topic.structures, "The trunk and the Ship are in Worlds itself: the trunk nearest where the world starts is the same block for block as the one the test walker climbs, and a middle cabin and its pivot hang over it.", differing == 0 && walked.length == TRUNK_SAMPLES && keel.exists && keel.value == 1 && fabs(pivot - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES, Measure.of("cells compared", walked.length), Measure.of("cells differing", differing), Measure.of("weight at the pivot", pivot));
    walked.release();
    found.release();
}

enum uint SOWN_SEARCHED = 2187;
enum uint LEAST_SOWN = 2;
enum uint MOST_SOWN_ONE_IN = 81;
enum float SOWN_RELIEF_SLACK = 0.001f;

void shipFound(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SownSearch search = searchSown(world, SOWN_SEARCHED, SOWN_SEARCHED);
    world.claim(Topic.structures, "In Worlds ships' trunks are found now and then: among the ground vertices nearest the start several are the foot of one, and most are not.", search.sown >= LEAST_SOWN && search.sown * MOST_SOWN_ONE_IN < search.searched, Measure.of("ground vertices searched", search.searched), Measure.of("trunk feet among them", search.sown));
    SiteFrame foot = shipGround(world, ShipFoot.found);
    if (!world.isFailed) {
        float lowest = graph.view.ensureReliefAt(foot, ROOT);
        float highest = lowest;
        foreach (neighbor; graph.view.ensureNeighbors(foot)) {
            float relief = graph.view.ensureReliefAt(neighbor, ROOT);
            lowest = lowerOf(lowest, relief);
            highest = higherOf(highest, relief);
        }
        world.claim(Topic.structures, "A ship's trunk stands only on ground of middle height: neither the ground at its foot nor at any vertex an edge from it is as high as a mountain or as deep as a valley.", lowest > -TALL_RELIEF / 2 && highest < TALL_RELIEF / 2, Measure.of("lowest of the five", lowest), Measure.of("highest", highest));
        Array!Material[2] seen;
        foreach (run; 0 .. 2) {
            world.defaultWorld();
            if (run == 1) {
                SiteFrame home = shipHome(world, ShipFoot.found);
                shipGravityAt(world, home, SHIP_CABIN_MIDDLE, SHIP_PROBE_X);
            }
            sampleTrunk(world, ShipFoot.found, seen[run]);
            StructureProblem refused = growthProblem(world.game.world.graph);
            world.check(!refused.isPresent, "%s", refused.text.ptr);
        }
        size_t differing = 0;
        size_t solid = 0;
        foreach (index; 0 .. seen[0].length) {
            if (seen[0].ptr[index] != Material.none) {
                solid += 1;
            }
            if (seen[0].ptr[index] != seen[1].ptr[index]) {
                differing += 1;
            }
        }
        world.claim(Topic.structures, "A trunk found in Worlds comes out the same whether its foot or the ship over it is looked at first.", differing == 0 && solid > 0, Measure.of("cells compared", seen[0].length), Measure.of("solid", solid), Measure.of("cells differing", differing));
        foreach (ref run; seen) {
            run.release();
        }
    }
}

enum uint TRUNK_LANDINGS = 43;
enum uint TRUNK_BANDS = 4;
enum uint TRUNK_SEAM_FIRST = 10;
enum uint TRUNK_KEEL_FIRST = 33;
enum float BAND_MOST_CHANGE = 0.1f;
enum float BAND_SLACK = 0.002f;
enum float TRUNK_STAND_X = -2.5f;

float trunkWeightAt(ref Script world, float cell) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.scene), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int edge = cast(int)(cell / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, edge), 0);
    return (*graph).ensureGravityAt(walk.columnPosition(world, near, TRUNK_STAND_X, TRUNK_STAND_X, cell - edge * cells)).strength;
}

void trunkWeight(ref Script world) {
    world.structure("ship");
    float cells = edgeCells(world.game.world.graph.layout.dimension);
    float foot = trunkWeightAt(world, cells / 2);
    float keel = trunkWeightAt(world, TRUNK_KEEL_CHECKED_FROM);
    float last = foot;
    float largest = 0;
    foreach (band; 1 .. TRUNK_BANDS + 1) {
        float cell = TRUNK_SEAM_FIRST * cells + (TRUNK_KEEL_FIRST - TRUNK_SEAM_FIRST) * cells * band / TRUNK_BANDS;
        float here = trunkWeightAt(world, cell);
        largest = higherOf(largest, cast(float) fabs(here - last));
        last = here;
    }
    world.claim(Topic.gravity, "Up a trunk from a ground, weight changes by no more than a tenth between two painted bands, from 1.0 at the foot to 1.4 at the keel.", largest <= BAND_MOST_CHANGE + BAND_SLACK && fabs(foot - 1) < BAND_SLACK && fabs(keel - 1.4f) < BAND_SLACK, Measure.of("weight at the foot", foot), Measure.of("weight at the keel", keel), Measure.of("largest change between bands", largest));
}

enum string TAGGED_BLOCK = "base:wood-planks";
enum uint TAGGED_BLOCKS = 3;
enum double TAG_RECORD_SECONDS = 0.5;
enum double TAG_CLONE_SECONDS = 3;
enum uint TAG_EMPTY_SLOT = 5;
enum string TAG_BY_YOU = "tag: set down by you";
enum string TAG_AS_MADE = "tag: part of the place as it was made";

bool isBeginning(const(char)[] text, const(char)[] start) {
    return text.length >= start.length && text[0 .. start.length] == start;
}

void tagsReader(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(named(TAGGED_BLOCK), TAGGED_BLOCKS);
    world.material(1);
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.step();
    world.material(TAG_EMPTY_SLOT);
    bool without = world.interact();
    size_t silent = world.game.notes.length;
    Tag ground = tagOf(world.game, BlockSpot(world.game.machine, world.game.machineCell));
    world.game.inventory.gain(Stack(tagReaderItem, 1));
    bool readGround = world.interact();
    char[TAG_CAPACITY] buffer;
    bool saidGround = readGround && world.game.notes.length > silent && isBeginning(world.game.notes.ptr[world.game.notes.length - 1].written(), TAG_AS_MADE);
    world.material(1);
    world.check(world.placeBlock(), "could not set a block down");
    float placedAt = world.game.time.value;
    world.step();
    world.material(TAG_EMPTY_SLOT);
    bool readOwn = world.interact();
    BlockSpot own = BlockSpot(world.game.machine, world.game.machineCell);
    bool saidOwn = readOwn && isBeginning(world.game.notes.ptr[world.game.notes.length - 1].written(), TAG_BY_YOU);
    Tag mine = tagOf(world.game, own);
    world.claim(Topic.blocks, "With a tag reader, using a block with an empty hand tells who set it down and when, and says of the ground that it was there as the place was made; without one it tells nothing.", !without && ground.origin == Origin.asMade && saidGround && saidOwn && mine.origin == Origin.placed && mine.placing.by.clone == PLACED_BY_YOU && fabs(mine.placing.when.value - placedAt) < 1, Measure.of("read without the reader", cast(int) without), Measure.of("set down at", placedAt), Measure.of("the tag says", mine.placing.when.value));
    world.material(1);
    world.game.toggleRecording();
    world.game.inventory.slots[0] = Stack(named(TAGGED_BLOCK), 1);
    world.wait(TAG_RECORD_SECONDS);
    world.check(world.placeBlock(), "could not set a block down while recording");
    world.wait(TAG_RECORD_SECONDS);
    world.game.toggleRecording();
    world.check(world.game.clones.length == 1, "recording did not set a clone going");
    if (!world.isFailed) {
        world.game.clones.ptr[0].inventory.gain(Stack(named(TAGGED_BLOCK), 1));
        size_t before = world.game.placings.length;
        world.wait(TAG_CLONE_SECONDS);
        uint byClone = 0;
        BlockSpot theirs;
        foreach (ref placing; world.game.placings.slice()) {
            if (placing.by.clone == world.game.clones.ptr[0].id) {
                byClone += 1;
                theirs = placing.at;
            }
        }
        Tag cloned = tagOf(world.game, theirs);
        const(char)[] said = tagText(cloned, buffer[]);
        world.link(Topic.clones, Topic.blocks, "A block a clone set down is tagged as that clone's.", byClone == 1 && cloned.origin == Origin.placed && !isBeginning(said, TAG_BY_YOU), Measure.of("blocks tagged to the clone", byClone), Measure.of("the tag", said));
        Writer writer;
        writeGame(world.game, writer);
        SaveData data;
        const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
        world.check(problem is null, "a save with tagged blocks does not read back: it %s", problem);
        if (!world.isFailed) {
            size_t kept = world.game.placings.length;
            Worldgen same = world.game.world.graph.worldgen;
            world.game.rebuildWorld(same);
            world.game.startOver();
            applyEdits(world.game, data);
            world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
            applyState(world.game, data);
            Tag loaded = tagOf(world.game, own);
            world.link(Topic.saves, Topic.blocks, "Who set each block down is in the save.", world.game.placings.length == kept && loaded.origin == Origin.placed && loaded.placing.by.clone == PLACED_BY_YOU, Measure.of("tags before", kept), Measure.of("tags after", world.game.placings.length));
        }
        data.release();
        writer.bytes.release();
    }
}

enum float TRUNK_WALL_X = -4.5f;
enum float TRUNK_TENS_Y = 0.5f;
enum float TRUNK_UNITS_Y = -0.5f;
enum float TRUNK_BAND_NUMBER_Y = 2.5f;
enum uint TRUNK_NUMBER_CELL = 1;
immutable string[10] TRUNK_DIGITS = ["ship:stencil-0", "ship:stencil-1", "ship:stencil-2", "ship:stencil-3", "ship:stencil-4", "ship:stencil-5", "ship:stencil-6", "ship:stencil-7", "ship:stencil-8", "ship:stencil-9"];
enum string WEIGHT_BAND = "ship:weight-band";

bool isTrunkWall(ref Script world, float cell, float across, const(char)[] material) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.scene), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int edge = cast(int)(cell / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, edge), 0);
    Position at = walk.columnPosition(world, near, TRUNK_WALL_X, across, cell - edge * cells + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && walk.nameOf(held) == material;
}

void trunkLandingNumbers(ref Script world) {
    world.structure("ship");
    uint cells = edgeCells(world.game.world.graph.layout.dimension);
    uint numbered = 0;
    foreach (landing; 1 .. TRUNK_LANDINGS + 1) {
        float cell = (landing - 1) * cells + TRUNK_NUMBER_CELL;
        if (isTrunkWall(world, cell, TRUNK_UNITS_Y, TRUNK_DIGITS[landing % 10]) && (landing < 10 || isTrunkWall(world, cell, TRUNK_TENS_Y, TRUNK_DIGITS[landing / 10]))) {
            numbered += 1;
        }
    }
    uint weighed = 0;
    foreach (band; 1 .. TRUNK_BANDS + 1) {
        uint cell = TRUNK_SEAM_FIRST * cells + (TRUNK_KEEL_FIRST - TRUNK_SEAM_FIRST) * cells * band / TRUNK_BANDS;
        if (isTrunkWall(world, cell + 1, TRUNK_BAND_NUMBER_Y, WEIGHT_BAND)) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Every one of a trunk's 43 landings has its number on the wall in digit blocks, counting up from the foot, and over each of the ground trunk's weight bands is the one weight band block that reads the weight where it stands.", numbered == TRUNK_LANDINGS && weighed == TRUNK_BANDS, Measure.of("landings numbered", numbered), Measure.of("bands with a weight band block", weighed));
}

enum uint LEAST_INKED_TEXELS = 500;
enum uint INK_THRESHOLD = 128;

uint inkedTexels(const(ubyte)[] coverage) {
    uint inked = 0;
    foreach (share; coverage) {
        if (share >= INK_THRESHOLD) {
            inked += 1;
        }
    }
    return inked;
}

bool isInkInside(const(ubyte)[] coverage) {
    size_t index = 0;
    while (index < coverage.length && (coverage[index] == 0 || isWithinMargin(cast(uint)(index % STENCIL_SIDE), cast(uint)(index / STENCIL_SIDE)))) {
        index += 1;
    }
    return index == coverage.length;
}

bool isWithinMargin(uint u, uint v) {
    return u >= STENCIL_MARGIN / 2 && u < STENCIL_SIDE - STENCIL_MARGIN / 2 && v >= STENCIL_MARGIN / 2 && v < STENCIL_SIDE - STENCIL_MARGIN / 2;
}

void signsLettering(ref Script world) {
    world.structure("ship");
    Stencil first;
    Stencil second;
    uint signs = 0;
    uint legible = 0;
    uint alike = 0;
    foreach (index; 1 .. materialCount()) {
        if (lettered.has(Material(cast(ubyte) index))) {
            signs += 1;
            const(ubyte)[] drawn = first.paint(letterings.ptr[index]);
            if (inkedTexels(drawn) >= LEAST_INKED_TEXELS && isInkInside(drawn)) {
                legible += 1;
            }
            foreach (other; 1 .. index) {
                if (lettered.has(Material(cast(ubyte) other)) && letterings.ptr[other] != letterings.ptr[index] && second.paint(letterings.ptr[other]) == first.paint(letterings.ptr[index])) {
                    alike += 1;
                }
            }
        }
    }
    first.release();
    second.release();
    world.claim(Topic.blocks, "A lettered block's face carries its letters: each one's ink fits inside the face, and different letters draw differently.", signs > 0 && legible == signs && alike == 0, Measure.of("lettered blocks", signs), Measure.of("with ink inside the face", legible), Measure.of("pairs drawn alike", alike));
}

enum int SHIP_LINK_EDGES = 28;
enum int SHIP_CABIN_MIDDLE = 14;
enum uint SHIP_PIVOTS_CHECKED = 40;
enum uint SHIP_CABIN_KINDS = 3;
enum float SHIP_PROBE_X = 2.5f;
enum float SHIP_PROBE_Y = 6.5f;
enum float SHIP_WEIGHT_AGREES = 0.002f;
enum float SHIP_PIVOT_WEIGHT = 0.02f;
enum float SHIP_PIVOT_PROBE = 12.5f;
immutable float[SHIP_CABIN_KINDS] SHIP_WEIGHTS = [1.0f, 1.4f, 1.8f];
enum double SHIP_TURN_SECONDS = 43;
enum double SHIP_SLOW_TURN_SECONDS = 45;
enum float SHIP_SLOW_SHARE = (SHIP_TURN_SECONDS / SHIP_SLOW_TURN_SECONDS) * (SHIP_TURN_SECONDS / SHIP_SLOW_TURN_SECONDS);

enum uint LOAD_NEAR_LINKS = 2;
enum uint LOAD_FAR_LINKS = 10;
enum uint LOAD_FARTHEST_LINKS = 40;
enum int LOAD_TRUNK_EDGE = 2;
enum int LOAD_AHEAD_EDGES = 3;

void loadClimbing(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, TRUNK_STAND_X, TRUNK_STAND_X, LOAD_TRUNK_EDGE * cells), Length(0));
    world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
}

void loadTrunkGround(ref Script world) {
    SiteFrame up = otherTrunkUp(world, ShipFoot.found, SHIP_HEAVY);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, 1), Length(DOOR_STAND_LIFT));
}

void loadAlong(uint links)(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.found);
    SiteFrame arm = pivot;
    foreach (link; 0 .. links) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = shipBeyond(world, arm);
        shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
    }
    SiteFrame near = shipPath(world, arm, SHIP_CABIN_MIDDLE);
    SiteFrame ahead = shipPath(world, arm, SHIP_CABIN_MIDDLE + LOAD_AHEAD_EDGES);
    world.mode(MovementMode.noclip);
    world.game.placeAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, 0), Length(0));
    world.look(climb.waypointTo(world, walk.columnPosition(world, ahead, SHIP_PROBE_X, SHIP_PROBE_Y, 0)).yaw, degrees(0));
}

void loadUnderSpawn(ref Script world) {
    Maybe!Position window = walk.ensureUnderGround(world, walk.Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", walk.BENEATH_EDGES);
    if (window.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
    }
}

enum size_t ADIT_HALVES = 2;

void loadAdit(size_t halves)(ref Script world) {
    world.structure("mouth adit");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    if (halves > 0) {
        climb.follow(world, Maybe!size_t.of((stops - 1) * halves / ADIT_HALVES));
    }
}

immutable NamedScript[9] LOAD_PLACES = [
    NamedScript("under-spawn", &loadUnderSpawn),
    NamedScript("adit-mouth", &loadAdit!0),
    NamedScript("adit-inside", &loadAdit!1),
    NamedScript("adit-end", &loadAdit!ADIT_HALVES),
    NamedScript("climbing", &loadClimbing),
    NamedScript("trunk-ground", &loadTrunkGround),
    NamedScript("links-2", &loadAlong!LOAD_NEAR_LINKS),
    NamedScript("links-10", &loadAlong!LOAD_FAR_LINKS),
    NamedScript("links-40", &loadAlong!LOAD_FARTHEST_LINKS),
];

Gravity shipGravityAt(ref Script world, SiteFrame arm, int edge, float cell) {
    SiteFrame near = shipPath(world, arm, edge);
    return world.game.world.graph.ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, cell));
}

bool isSlowCabinWeight(float strength, uint kind) {
    return fabs(strength - SHIP_WEIGHTS[kind] * SHIP_SLOW_SHARE) < SHIP_WEIGHT_AGREES;
}

Maybe!uint cabinKindOf(Gravity gravity) {
    uint kind = 0;
    while (kind < SHIP_CABIN_KINDS && !(fabs(gravity.strength - SHIP_WEIGHTS[kind]) < SHIP_WEIGHT_AGREES) && !isSlowCabinWeight(gravity.strength, kind)) {
        kind += 1;
    }
    if (gravity.hold == Hold.declared && kind < SHIP_CABIN_KINDS) {
        return Maybe!uint.of(kind);
    } else {
        return Maybe!uint.init;
    }
}

struct ShipPivot {
    SiteFrame site;
    uint hasParent;
}

void shipLattice(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    ShipPivot[SHIP_PIVOTS_CHECKED * SHIP_CABIN_KINDS] pivots;
    pivots[0] = ShipPivot(shipHome(world, ShipFoot.scene), 0);
    size_t count = 1;
    size_t next = 0;
    uint threeKinds = 0;
    uint joined = 0;
    uint cabins = 0;
    while (next < SHIP_PIVOTS_CHECKED && next < count && !world.isFailed) {
        ShipPivot pivot = pivots[next];
        next += 1;
        uint[SHIP_CABIN_KINDS] seen;
        uint arms = 0;
        SiteFrame heading = pivot.site;
        foreach (turned; 0 .. 4) {
            SiteFrame arm = heading;
            heading = graph.view.turnSite(heading, Turn.right);
            Maybe!uint kind = cabinKindOf(shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
            if (kind.exists) {
                arms += 1;
                seen[kind.value] += 1;
                if (!(pivot.hasParent == 1 && turned == 2)) {
                    SiteFrame far = shipBeyond(world, arm);
                    Gravity end = shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
                    cabins += 1;
                    if (end.hold == Hold.declared && fabs(end.strength - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES) {
                        joined += 1;
                    }
                    if (count < pivots.length) {
                        pivots[count] = ShipPivot(far, 1);
                        count += 1;
                    }
                }
            }
        }
        if (arms == SHIP_CABIN_KINDS && seen[0] == 1 && seen[1] == 1 && seen[2] == 1) {
            threeKinds += 1;
        }
    }
    world.claim(Topic.structures, "Every pivot of the Ship within four links of the one over the trunk holds one light, one middle and one heavy cabin, at weights 1.0, 1.4 and 1.8, or each of those times (43/45) squared in a cabin that turns in 45 seconds.", next == SHIP_PIVOTS_CHECKED && threeKinds == next, Measure.of("pivots visited", next), Measure.of("holding one of each", threeKinds));
    world.claim(Topic.structures, "Every cabin of the Ship hangs between two pivots, a link of 28 edges apart, and a pivot weighs a fiftieth of the ground's weight.", cabins > 0 && joined == cabins, Measure.of("links followed", cabins), Measure.of("ending in a pivot", joined));
}

struct SlowCabin {
    SiteFrame arm;
    uint kind;
}

Maybe!SlowCabin slowCabin(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    ShipPivot[SHIP_PIVOTS_CHECKED * SHIP_CABIN_KINDS] pivots;
    pivots[0] = ShipPivot(shipHome(world, ShipFoot.scene), 0);
    size_t count = 1;
    size_t next = 0;
    Maybe!SlowCabin found;
    while (next < SHIP_PIVOTS_CHECKED && next < count && !found.exists && !world.isFailed) {
        ShipPivot pivot = pivots[next];
        next += 1;
        SiteFrame heading = pivot.site;
        foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
            SiteFrame arm = heading;
            heading = graph.view.turnSite(heading, Turn.right);
            Gravity inside = shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X);
            Maybe!uint kind = cabinKindOf(inside);
            if (kind.exists && !(pivot.hasParent == 1 && turned == SHIP_BACK_TURNS)) {
                if (!found.exists && kind.value == wanted && isSlowCabinWeight(inside.strength, kind.value)) {
                    found = Maybe!SlowCabin.of(SlowCabin(arm, kind.value));
                }
                shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
                if (count < pivots.length) {
                    pivots[count] = ShipPivot(shipBeyond(world, arm), 1);
                    count += 1;
                }
            }
        }
    }
    world.check(found.exists, "no cabin of kind %u within %zu pivots turns in 45 seconds", wanted, next);
    return found;
}

enum size_t MOST_TRUNK_BANDS = 7;
immutable uint[SHIP_CABIN_KINDS] BANDS_OF_KIND = [7, 4, 1];
immutable float[MOST_TRUNK_BANDS][SHIP_CABIN_KINDS] BAND_WEIGHTS = [
    [0.3f, 0.4f, 0.5f, 0.6f, 0.7f, 0.8f, 0.9f],
    [1.1f, 1.2f, 1.3f, 1.4f, 0, 0, 0],
    [1.9f, 0, 0, 0, 0, 0, 0],
];
enum int SHIP_TRUNK_WALL = 5;
enum int SHIP_BAND_GENERATE_EVERY = 8;
enum float SHIP_BAND_PROBE = 2.5f;
enum float SHIP_BAND_MIDDLE = 0.5f;
enum float SHIP_LEAST_SHORT = 0.001f;

bool isOnTrunkWall(int x, int y) {
    return x == -SHIP_TRUNK_WALL || x == SHIP_TRUNK_WALL - 1 || y == -SHIP_TRUNK_WALL || y == SHIP_TRUNK_WALL - 1;
}

void readSlowBands(ref Script world, SlowCabin cabin) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = shipPath(world, cabin.arm, SHIP_KEEL_EDGE);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = down;
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; 1 .. TRUNK_LANDINGS + 1) {
        bottom = graph.view.moveToLevel(forwarded(down, edge), 0);
        (*graph).ensureGravityAt(walk.columnPosition(world, bottom, SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_PROBE_X));
    }
    SiteFrame up = graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
    uint expected = BANDS_OF_KIND[cabin.kind];
    uint found = 0;
    uint short_ = 0;
    float least = float.infinity;
    float apart = 0;
    Material band = materialNamed(WEIGHT_BAND);
    foreach (height; 1 .. TRUNK_LANDINGS * cells) {
        SiteFrame level = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        int z = height % cells;
        if (height % SHIP_BAND_GENERATE_EVERY == 1) {
            world.game.generateWithin(walk.cellPosition(world, level, 0, 0, z + SHIP_BAND_GENERATE_EVERY / 2), Length(SHIP_BAND_GENERATE_EVERY * world.game.blockLength().value));
        }
        foreach (x; -SHIP_TRUNK_WALL .. SHIP_TRUNK_WALL) {
            foreach (y; -SHIP_TRUNK_WALL .. SHIP_TRUNK_WALL) {
                Maybe!Material held;
                if (isOnTrunkWall(x, y)) {
                    held = walk.generatedAt(world, walk.cellPosition(world, level, x, y, z));
                }
                if (held.exists && held.value == band && found < MOST_TRUNK_BANDS) {
                    Maybe!BlockSpot spot = spotAt(world.game, walk.cellPosition(world, level, x, y, z));
                    Maybe!float reading;
                    if (spot.exists) {
                        reading = weightAt(world.game, spot.value);
                    }
                    world.check(reading.exists, "a weight band on the trunk reads nothing");
                    if (reading.exists) {
                        float weighed = (*graph).ensureGravityAt(walk.columnPosition(world, level, SHIP_BAND_PROBE, SHIP_BAND_PROBE, z + SHIP_BAND_MIDDLE)).strength;
                        float lacking = BAND_WEIGHTS[cabin.kind][found] - reading.value;
                        found += 1;
                        least = lowerOf(least, lacking);
                        apart = higherOf(apart, fabsf(reading.value - weighed));
                        if (lacking > SHIP_LEAST_SHORT) {
                            short_ += 1;
                        }
                    }
                }
            }
        }
    }
    world.claim(Topic.structures, "A weight band reads the weight where it stands, so in a 45 s ship each one reads short of the tenth it was painted at.", found == expected && short_ == found && apart < SHIP_WEIGHT_AGREES, Measure.of("kind of cabin", cabin.kind), Measure.of("bands on its trunk", expected), Measure.of("read", found), Measure.of("reading short", short_), Measure.of("by at least", least), Measure.of("farthest from the weight there", apart));
}

void shipSlowBands(ref Script world) {
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        world.structure("ship");
        Maybe!SlowCabin cabin = slowCabin(world, cast(uint) kind);
        if (cabin.exists) {
            readSlowBands(world, cabin.value);
        }
    }
}

enum string SHIP_STACK_CONSOLE = "ship:stack-console";
enum int SHIP_OBSERVATION_EDGE = 8;
enum float SHIP_CONSOLE_X = 5.5f;
enum float SHIP_CONSOLE_Z = 5.5f;
enum float MOST_SINGLE_SHOWS = 0.5f;
enum float LEAST_STACK_SHOWS = 0.85f;

float shownShare(ref const Field field, ref const Field subject) {
    uint structure = 0;
    foreach (value; subject.values) {
        if (value > 0) {
            structure += 1;
        }
    }
    uint among = 0;
    foreach (index, value; field.values) {
        uint brighter = 0;
        foreach (other; field.values) {
            if (other > value) {
                brighter += 1;
            }
        }
        if (brighter < structure && subject.values[index] > 0) {
            among += 1;
        }
    }
    return cast(float) among / structure;
}

Maybe!BlockSpot stackConsoleSpot(ref Script world) {
    world.structure("ship");
    SiteFrame arm = shipArm(world, ShipFoot.scene, 0);
    SiteFrame room = shipPath(world, arm, SHIP_OBSERVATION_EDGE);
    Maybe!Position console = walk.nearestAround(world, walk.columnPosition(world, room, SHIP_CONSOLE_X, shipDeckStand(1), SHIP_CONSOLE_Z), materialNamed(SHIP_STACK_CONSOLE));
    world.check(console.exists, "found no stacking console in the light cabin's observation section");
    Maybe!BlockSpot spot;
    if (console.exists) {
        spot = spotAt(world.game, console.value);
        world.check(spot.exists && world.game.materialAt(spot.value.chunk, spot.value.cell).value == materialNamed(SHIP_STACK_CONSOLE), "the spot found is not the console");
    }
    return spot;
}

void shipStacking(ref Script world) {
    Maybe!BlockSpot spot = stackConsoleSpot(world);
    if (!world.isFailed) {
        world.game.machine = spot.value.chunk;
        world.game.machineCell = spot.value.cell;
        ulong seed = plateSeed(spot.value.chunk, spot.value.cell);
        Field subject = subjectOf(seed);
        float bestSingle = 0;
        foreach (frame; 0 .. MOST_FRAMES) {
            Field exposed = frameOfPlate(seed, frame);
            PlateShift drift = driftOfFrame(seed, frame);
            Field upright;
            foreach (y; 0 .. FIELD_SIDE) {
                foreach (x; 0 .. FIELD_SIDE) {
                    upright.values[y * FIELD_SIDE + x] = exposed.values[(y + drift.y) % FIELD_SIDE * FIELD_SIDE + (x + drift.x) % FIELD_SIDE];
                }
            }
            bestSingle = higherOf(bestSingle, shownShare(upright, subject));
        }
        Reference right = trueReference(seed);
        chooseReference(world.game, right);
        foreach (_; 0 .. MOST_FRAMES + 1) {
            addExposure(world.game, 0);
        }
        uint kept = world.game.stacks.ptr[stackAt(world.game, spot.value.chunk, spot.value.cell).value].frames;
        Field stacked = stackedPlate(seed, kept, right);
        float aligned = shownShare(stacked, subject);
        float bestAstray = 0;
        foreach (reference; 0 .. REFERENCES) {
            if (reference != right) {
                Field astray = stackedPlate(seed, MOST_FRAMES, cast(Reference) reference);
                bestAstray = higherOf(bestAstray, shownShare(astray, subject));
            }
        }
        world.claim(Topic.structures, "A stack of aligned frames shows what no single frame shows.", kept == MOST_FRAMES && bestSingle < MOST_SINGLE_SHOWS && aligned > LEAST_STACK_SHOWS && bestAstray < MOST_SINGLE_SHOWS, Measure.of("exposures stacked", kept), Measure.of("share of the shape among the brightest, best single frame", bestSingle), Measure.of("aligned stack", aligned), Measure.of("best stack on a wrong reference", bestAstray));
    }
}

enum uint SHIP_NEAR_LINKS = 6;
enum uint SHIP_FAR_LINKS = 12;
enum double SHIP_MOST_GROWTH = 3;
enum uint SHIP_PIVOT_TURNS = 4;
enum uint SHIP_BACK_TURNS = 2;
enum uint SHIP_ORDER_LINKS = 4;
enum int SHIP_ORDER_EDGES = 6;

enum Branch : ubyte {
    first,
    last,
}

uint cabinsAround(ref Script world, SiteFrame pivot) {
    Graph* graph = &world.game.world.graph;
    uint[SHIP_CABIN_KINDS] seen;
    SiteFrame heading = pivot;
    uint arms = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        Maybe!uint kind = cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
        if (kind.exists) {
            seen[kind.value] += 1;
            arms += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    if (arms == SHIP_CABIN_KINDS && seen[0] == 1 && seen[1] == 1 && seen[2] == 1) {
        return 1;
    } else {
        return 0;
    }
}

SiteFrame onwardArm(ref Script world, SiteFrame pivot, Branch branch, uint arrived) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = pivot;
    SiteFrame chosen = pivot;
    uint found = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        bool back = arrived == 1 && turned == SHIP_BACK_TURNS;
        if (!back && cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            if (found == 0 || branch == Branch.last) {
                chosen = heading;
            }
            found += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.check(found > 0, "a pivot of the Ship has no cabin to go on by");
    return chosen;
}

void shipEndless(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    size_t before = graph.structures.blueprint.placed.brushes.length;
    size_t near = 0;
    uint whole = 0;
    foreach (link; 0 .. SHIP_FAR_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        SiteFrame arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = shipBeyond(world, arm);
        shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
        whole += cabinsAround(world, pivot);
        if (link + 1 == SHIP_NEAR_LINKS) {
            near = graph.structures.blueprint.placed.brushes.length - before;
        }
    }
    size_t far = graph.structures.blueprint.placed.brushes.length - before;
    world.claim(Topic.structures, "The Ship goes on as far as it is followed: twelve links out from the pivot over the trunk, every pivot passed still holds one cabin of each kind, and twice the way has laid less than three times as many blocks' worth of brushes, though the Ship branches at every pivot.", whole == SHIP_FAR_LINKS && near > 0 && far < SHIP_MOST_GROWTH * near, Measure.of("pivots holding one of each", whole), Measure.of("brushes laid in six links", near), Measure.of("brushes laid in twelve", far));
}

void followShip(ref Script world, Branch branch, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    SiteFrame arm = pivot;
    foreach (link; 0 .. SHIP_ORDER_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, branch, arrived);
        pivot = shipBeyond(world, arm);
    }
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; SHIP_CABIN_MIDDLE - SHIP_ORDER_EDGES / 2 .. SHIP_CABIN_MIDDLE + SHIP_ORDER_EDGES / 2) {
        SiteFrame near = shipPath(world, arm, edge);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, cells / 2), Length(cells * world.game.blockLength().value));
        foreach (x; -cells / 2 .. cells / 2) {
            foreach (y; -cells / 2 .. cells / 2) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, cells / 2));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

void shipOrder(ref Script world) {
    Array!Material[2][2] seen;
    foreach (run; 0 .. 2) {
        world.structure("ship");
        foreach (visit; 0 .. 2) {
            size_t branch = (visit + run) % 2;
            followShip(world, cast(Branch) branch, seen[run][branch]);
        }
    }
    size_t compared = 0;
    size_t differing = 0;
    size_t solid = 0;
    foreach (branch; 0 .. 2) {
        foreach (index; 0 .. seen[0][branch].length) {
            compared += 1;
            if (seen[0][branch].ptr[index] != Material.none) {
                solid += 1;
            }
            if (seen[0][branch].ptr[index] != seen[1][branch].ptr[index]) {
                differing += 1;
            }
        }
    }
    foreach (ref run; seen) {
        foreach (ref branch; run) {
            branch.release();
        }
    }
    world.claim(Topic.structures, "The Ship comes out the same in whatever order it is explored: two cabins four links out along different branches are the same block for block whichever is visited first.", differing == 0 && solid > 0, Measure.of("cells compared", compared), Measure.of("cells that are not air", solid), Measure.of("cells differing", differing));
}

enum int SHIP_KEEL_EDGE = 14;
enum uint SHIP_HEAVY = 2;
enum int SHIP_TRUNK_CELLS_UNDER = 12;
enum size_t MOST_TRUNK_STOPS = 400;
enum float SHIP_OUT_X = -22;
enum float SHIP_DOOR_Y = -2.5f;
enum double SHIP_OUT_SECONDS = 4;
enum int SHIP_GROUND_AWAY = 1;
enum int SHIP_GROUND_LOW = -28;
enum int SHIP_GROUND_HIGH = 4;
enum double SHIP_MONU_WEIGHT = 2.0;

SiteFrame otherTrunkUp(ref Script world, ShipFoot foot, uint kind) {
    return trunkUpFrom(world, shipArm(world, foot, kind));
}

enum Weighed : ubyte {
    middle,
    other,
}

bool isWeighed(uint kind, Weighed wanted) {
    final switch (wanted) {
        case Weighed.middle:
            return kind == SHIP_MIDDLE;
        case Weighed.other:
            return kind != SHIP_MIDDLE;
    }
}

SiteFrame armOfKind(ref Script world, SiteFrame pivot, Weighed wanted, uint skipped) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = pivot;
    SiteFrame chosen = pivot;
    uint found = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        Maybe!uint kind = cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
        if (turned != skipped && kind.exists && isWeighed(kind.value, wanted) && found == 0) {
            chosen = heading;
            found += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.check(found == 1, "a pivot of the Ship has no arm of the kind wanted");
    return chosen;
}

SiteFrame middleArmBeyond(ref Script world, ShipFoot foot) {
    SiteFrame pivot = shipBeyond(world, armOfKind(world, shipHome(world, foot), Weighed.other, SHIP_PIVOT_TURNS));
    return armOfKind(world, pivot, Weighed.middle, SHIP_BACK_TURNS);
}

SiteFrame trunkUpFrom(ref Script world, SiteFrame arm) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = shipPath(world, arm, SHIP_KEEL_EDGE);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = graph.view.moveToLevel(forwarded(down, TRUNK_LANDINGS), 0);
    return graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
}

void shipOtherTrunk(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    int cells = edgeCells(graph.layout.dimension);
    int top = TRUNK_LANDINGS * cells - SHIP_TRUNK_CELLS_UNDER;
    Material deck = materialNamed("base:concrete");
    Material foot = materialNamed("base:gabbro");
    Position[MOST_TRUNK_STOPS] stops;
    size_t count = 0;
    foreach_reverse (height; 0 .. top - 1) {
        SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, height % cells), Length(TRUNK_CROSS * world.game.blockLength().value));
        uint treads = 0;
        float sumX = 0;
        float sumY = 0;
        foreach (x; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
            foreach (y; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, height % cells));
                if (held.exists && (held.value == deck || held.value == foot)) {
                    treads += 1;
                    sumX += x + 0.5f;
                    sumY += y + 0.5f;
                }
            }
        }
        if (treads == TREAD_CORNER_CELLS && count < MOST_TRUNK_STOPS) {
            stops[count] = trunkSpot(world, up, sumX / treads, sumY / treads, height + 1);
            count += 1;
        }
    }
    world.check(count > 0, "found no stair in the heavy cabin's trunk");
    if (!world.isFailed) {
        world.live();
        world.game.placeAt(stops[0], Length(DOOR_STAND_LIFT));
        world.wait(walk.SETTLE_SECONDS);
        size_t reached = climb.followStops(world, stops[1 .. count]);
        world.wait(walk.SETTLE_SECONDS);
        bool down = reached == count - 1 && world.isOnGround();
        float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
        Position door = trunkSpot(world, up, DOOR_OUTSIDE_X, SHIP_DOOR_Y, 0);
        Position beyond = trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, 0);
        Position[1] leaving = [door];
        size_t left = 0;
        if (down) {
            left = climb.followStops(world, leaving[]);
            world.look(climb.waypointTo(world, beyond).yaw, degrees(0));
            world.press(SHIP_OUT_SECONDS, Key.forward);
        }
        world.wait(walk.SETTLE_SECONDS);
        const(char)[] under = walk.nameOf(walk.lookBelow(world));
        Gravity outside = (*graph).ensureGravityAt(world.game.characterState.position);
        bool offPlaza = under != "base:gabbro" && under != "ship:hull";
        bool stood = left == leaving.length && world.isOnGround() && offPlaza && outside.hold == Hold.pulled && fabs(outside.strength - SHIP_MONU_WEIGHT) < SHIP_WEIGHT_AGREES;
        world.claim(Topic.structures, "The trunk under a cabin that is not over the starting ground comes down on a ground of its own: a body walks from the top of a heavy cabin's trunk to its bottom and out of the door, and stands there on a moon that pulls twice as hard as the starting ground.",down && stood, Measure.of("stairs walked down", reached), Measure.of("stairs", count - 1), Measure.of("weight inside at the bottom", weight), Measure.of("pull outside", outside.strength), Measure.of("standing on", under));
        if (down && stood) {
            world.passage(Place.otherTrunk, Place.otherGround, Way.walked, true);
        }
    }
}

void groundSample(ref Script world, SiteFrame up, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame along = graph.view.turnSite(up, Turn.pitchDown);
    SiteFrame away = graph.view.moveToLevel(forwarded(along, SHIP_GROUND_AWAY), 0);
    SiteFrame there = graph.view.turnSite(away, Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    world.game.generateWithin(walk.cellPosition(world, there, 0, 0, 0), Length(cells * world.game.blockLength().value));
    foreach (x; -cells / 2 .. cells / 2) {
        foreach (y; -cells / 2 .. cells / 2) {
            foreach (z; SHIP_GROUND_LOW .. SHIP_GROUND_HIGH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, there, x, y, z));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

void shipOtherOrder(ref Script world) {
    Array!Material[2] seen;
    foreach (run; 0 .. 2) {
        world.structure("ship");
        SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
        if (run == 1) {
            Graph* graph = &world.game.world.graph;
            int cells = edgeCells(graph.layout.dimension);
            foreach_reverse (edge; 0 .. TRUNK_LANDINGS) {
                (*graph).ensureGravityAt(walk.columnPosition(world, graph.view.moveToLevel(forwarded(up, edge), 0), TRUNK_STAND_X, TRUNK_STAND_X, cells / 2));
            }
        }
        groundSample(world, up, seen[run]);
        StructureProblem refused = growthProblem(world.game.world.graph);
        world.check(!refused.isPresent, "%s", refused.text.ptr);
    }
    size_t differing = 0;
    size_t solid = 0;
    size_t air = 0;
    foreach (index; 0 .. seen[0].length) {
        if (seen[0].ptr[index] != Material.none) {
            solid += 1;
        } else {
            air += 1;
        }
        if (seen[0].ptr[index] != seen[1].ptr[index]) {
            differing += 1;
        }
    }
    world.claim(Topic.structures, "A ground at the bottom of a trunk comes out the same whether it is the first thing looked at or is reached by way of the trunk.", differing == 0 && solid > 0 && air > 0, Measure.of("cells compared", seen[0].length), Measure.of("solid", solid), Measure.of("air", air), Measure.of("cells differing", differing));
    foreach (ref run; seen) {
        run.release();
    }
}

enum int MAST_WINDOW_X = 4;
enum int MAST_WINDOW_Y = -1;
enum int MAST_WINDOW_FIRST_LANDING = 5;
enum int MAST_LANDINGS_LOOKED = 8;
enum int MAST_BUTTRESS_X = 5;
enum int MAST_RAIL_X = 10;
immutable int[4] MAST_RAIL_TRACKS = [-8, -5, 4, 7];

bool isBlockUp(ref Script world, SiteFrame up, int x, int y, int height, string material) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    int edge = height / cells;
    int z = height % cells;
    if (z < 0) {
        edge -= 1;
        z += cells;
    }
    SiteFrame level = graph.view.moveToLevel(forwarded(up, edge), 0);
    return isMadeOf(world, walk.cellPosition(world, level, x, y, z), material);
}

uint windowedLandings(ref Script world, SiteFrame up, int first, int past) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    uint windowed = 0;
    foreach (landing; first .. past) {
        uint glazed = 0;
        foreach (z; 0 .. cells) {
            if (isBlockUp(world, up, MAST_WINDOW_X, MAST_WINDOW_Y, (landing - 1) * cells + z, "base:glass")) {
                glazed += 1;
            }
        }
        if (glazed > 0) {
            windowed += 1;
        }
    }
    return windowed;
}

void shipMast(ref Script world) {
    world.structure("ship");
    SiteFrame monu = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    uint low = windowedLandings(world, monu, 1, MAST_WINDOW_FIRST_LANDING);
    uint high = windowedLandings(world, monu, MAST_WINDOW_FIRST_LANDING, MAST_LANDINGS_LOOKED);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    bool buttressed = isBlockUp(world, monu, MAST_BUTTRESS_X, 0, cells, "base:gabbro");
    uint rails = 0;
    foreach (track; MAST_RAIL_TRACKS) {
        if (isBlockUp(world, monu, MAST_RAIL_X, track, -1, "base:steel")) {
            rails += 1;
        }
    }
    world.structure("ship");
    SiteFrame ochre = otherTrunkUp(world, ShipFoot.scene, SHIP_LIGHT);
    uint elsewhere = windowedLandings(world, ochre, 1, MAST_WINDOW_FIRST_LANDING);
    world.claim(Topic.structures, "A Monu trunk's foot, the Mast, has no windows below landing 5, and has dark stone buttresses and four rails set in its paving.", low == 0 && high == MAST_LANDINGS_LOOKED - MAST_WINDOW_FIRST_LANDING && buttressed && rails == MAST_RAIL_TRACKS.length && elsewhere > 0, Measure.of("windowed landings under 5 on the Mast", low), Measure.of("windowed landings from 5 up", high), Measure.of("rails found", rails), Measure.of("windowed landings under 5 on an Ochre trunk", elsewhere));
}

enum uint SHIP_LIGHT = 0;
enum float MOON_OVER = 0.1f;
enum float MOON_START_ASIDE = 10;
enum int MOON_LEVELLING = 40;

struct MoonWalker {
    HorosphereId moon;
    Position at;
    Vec3!float heading;
}

void stride(ref Script world, ref MoonWalker walker, Vec3!float way) {
    Graph* graph = &world.game.world.graph;
    walker.at = (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(way)).orthonormalized()));
}

void level(ref Script world, ref MoonWalker walker) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(walker.at).up;
    float over = graph.view.ensureHorosphereHeight(walker.moon, walker.at);
    stride(world, walker, up.scaled(MOON_OVER - over));
    Vec3!float level = walker.heading.rejectAlong((*graph).ensureGravityAt(walker.at).up);
    walker.heading = level.scaled(1 / level.magnitude);
}

MoonWalker ontoMoon(ref Script world, uint kind, ShipFoot foot = ShipFoot.scene) {
    final switch (foot) {
        case ShipFoot.scene:
            world.structure("ship");
            break;
        case ShipFoot.found:
            world.defaultWorld();
            break;
    }
    return ontoMoonUnder(world, otherTrunkUp(world, foot, kind));
}

MoonWalker ontoMoonUnder(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    MoonWalker walker;
    walker.at = walk.columnPosition(world, up, MOON_START_ASIDE, MOON_START_ASIDE, 0);
    (*graph).ensureGravityAt(walker.at);
    foreach (near; graph.horospheres.horospheresAt(graph.slotOf(walker.at.node).value)) {
        if (graph.horospheres.isDropped(near.horosphere)) {
            walker.moon = near.horosphere;
        }
    }
    world.check(walker.moon != ROOT, "no ground at the foot of the light cabin's trunk");
    if (!world.isFailed) {
        walker.heading = perpendicularTo((*graph).ensureGravityAt(walker.at).up);
        foreach (_; 0 .. MOON_LEVELLING) {
            level(world, walker);
        }
    }
    return walker;
}

void walkMoon(ref Script world, ref MoonWalker walker, double distance, uint strides) {
    float length = cast(float)(distance / strides);
    foreach (_; 0 .. strides) {
        stride(world, walker, walker.heading.scaled(length));
        level(world, walker);
    }
}

enum uint MOON_SOUNDINGS = 24;
enum double MOON_CLEAR_OF_TRUNK = 1.5;
enum uint MOON_CLEAR_STRIDES = 96;
enum double MOON_SOUNDING_APART = 0.5;
enum uint MOON_SOUNDING_STRIDES = 32;
enum float MOON_SOUNDING_HIGH = 6;
enum float MOON_SOUNDING_LOW = -6;
enum float MOON_SOUNDING_REACH = 0.3f;

struct Soundings {
    uint tops;
    uint own;
    uint living;
    Maybe!Material stray;
}

Maybe!Material topUnder(ref Script world, ref MoonWalker walker) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(walker.at).up;
    float over = graph.view.ensureHorosphereHeight(walker.moon, walker.at);
    float block = world.game.blockLength().value;
    float height = MOON_SOUNDING_HIGH * block;
    Maybe!Material top;
    while (!top.exists && height > MOON_SOUNDING_LOW * block) {
        Position at = (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(up.scaled(height - over))).orthonormalized()));
        world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * block));
        Maybe!Material held = walk.generatedAt(world, at);
        if (held.exists && held.value != Material.none) {
            top = held;
        }
        height -= block / 2;
    }
    return top;
}

Soundings soundMoon(ref Script world, uint kind, const(Material)[] its) {
    Soundings found;
    MoonWalker walker = ontoMoon(world, kind);
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (_; 0 .. MOON_SOUNDINGS) {
            walkMoon(world, walker, MOON_SOUNDING_APART, MOON_SOUNDING_STRIDES);
            Maybe!Material top = topUnder(world, walker);
            if (top.exists) {
                found.tops += 1;
                size_t index = 0;
                while (index < its.length && its[index] != top.value) {
                    index += 1;
                }
                if (index < its.length) {
                    found.own += 1;
                } else {
                    found.stray = top;
                }
                if (walk.isOneOf(top, MOON_NEVER_ON_TOP[])) {
                    found.living += 1;
                }
            }
        }
    }
    return found;
}

immutable string[4] MOON_NEVER_ON_TOP = ["base:grass", "base:lush-grass", "base:tan-grass", "base:coarse-grass"];

void moonGround(ref Script world) {
    Material[27] ochre = [materialNamed("ship:haze"), materialNamed("ship:turf"), materialNamed("ship:dry-turf"), materialNamed("base:clay"), materialNamed("base:red-sand"), materialNamed("base:sand"), materialNamed("base:red-sandstone"), materialNamed("base:water"), materialNamed("base:oak-wood"), materialNamed("base:oak-leaves"), materialNamed("base:birch-wood"), materialNamed("base:birch-leaves"), materialNamed("ship:fern-stalk"), materialNamed("base:fern"), materialNamed("base:mushroom-stem"), materialNamed("base:mushroom-cap"), materialNamed("base:flower-stem"), materialNamed("base:petals"), materialNamed("base:flower"), materialNamed("base:moss"), materialNamed("base:thornbush"), materialNamed("ship:cloud"), materialNamed("ship:green-aurora"), materialNamed("base:dolomite"), materialNamed("base:glass"), materialNamed("base:light-panel"), materialNamed("ship:kick-frame")];
    Material[16] monu = [materialNamed("base:steel"), materialNamed("base:concrete"), materialNamed("base:light-panel"), materialNamed("base:sandstone"), materialNamed("base:granite"), materialNamed("base:gabbro"), materialNamed("base:andesite"), materialNamed("base:basalt"), materialNamed("base:slate"), materialNamed("base:gravel"), materialNamed("base:red-sand"), materialNamed("ship:mesa-sand"), materialNamed("ship:meteoric-iron"), materialNamed("ship:peroxide"), materialNamed("ship:green-aurora"), materialNamed("ship:red-aurora")];
    Soundings light = soundMoon(world, SHIP_LIGHT, ochre[]);
    Soundings heavy = soundMoon(world, SHIP_HEAVY, monu[]);
    bool bare = light.tops > 0 && heavy.tops > 0 && light.own == light.tops && heavy.own == heavy.tops && light.living == 0 && heavy.living == 0;
    world.claim(Topic.structures, "Each moon has ground of its own: on top, wherever it was sounded, an Ochre has turf, clay, sand or red stone, water, its plants and great plants, its haze, its clouds or the stuff of its towers, and a Monu, but for the stone of the trunk's foot and the metal and concrete of its towns, andesite, basalt, slate, gravel, rusty sand, dark sand, meteoric iron or peroxide, with aurora over either and none of the starting ground's grass on them.", bare, Measure.of("places sounded on the Ochre", light.tops), Measure.of("with its own ground on top", light.own), Measure.of("places sounded on the Monu", heavy.tops), Measure.of("with its own ground on top there", heavy.own), Measure.of("a top of neither", walk.nameOf(heavy.stray)));
}

immutable float[3] CLOUD_SEARCH_HEIGHTS = [1.3f, 2, 2.8f];
enum uint CLOUD_SEARCH_RINGS = 6;
enum float CLOUD_DROP = 0.45f;
enum double CLOUD_LANDING_SECONDS = 3;
enum float CLOUD_STANDING_SLACK = 0.12f;

void moonClouds(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position cloud;
    float found = 0;
    float rested = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (probe; CLOUD_SEARCH_HEIGHTS) {
            if (!cloud.exists) {
                cloud = nearestAtHeight(world, walker, probe, "ship:cloud", CLOUD_SEARCH_RINGS);
            }
        }
    }
    if (cloud.exists) {
        Graph* graph = &world.game.world.graph;
        found = graph.view.ensurePlaneHeight(walker.moon, cloud.value);
        world.game.rules = Rules.survival;
        world.game.mode = MovementMode.walk;
        world.game.placeAt(cloud.value, Length(CLOUD_DROP));
        world.wait(CLOUD_LANDING_SECONDS);
        rested = graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
    }
    world.claim(Topic.structures, "An Ochre's clouds are ground: a body let go just over one, far above the moon, comes to rest on it and does not fall through.", cloud.exists && rested > found - CLOUD_STANDING_SLACK && rested < found + CLOUD_DROP + CLOUD_STANDING_SLACK, Measure.of("hops searched", CLOUD_SEARCH_RINGS), Measure.of("cloud found this far over the moon", found), Measure.of("body rested this far over it", rested));
}

enum float TREE_SEARCH_EDGES = 0.75f;
enum uint TREE_SEARCH_RINGS = 6;
enum float LEAST_TREE_CELLS = 9;

void moonTrees(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position wood;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        wood = nearestAtHeight(world, walker, TREE_SEARCH_EDGES, "base:oak-leaves", TREE_SEARCH_RINGS);
    }
    float cells = 0;
    if (wood.exists) {
        Graph* graph = &world.game.world.graph;
        cells = graph.view.ensureHorosphereHeight(walker.moon, wood.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
    }
    world.claim(Topic.structures, "An Ochre grows great trees: searched from three quarters of an edge up, an oak's leaves are found more than nine cells over the ground under them, higher than the crown of any oak of the starting ground.", wood.exists && cells > LEAST_TREE_CELLS, Measure.of("hops searched", TREE_SEARCH_RINGS), Measure.of("oak leaves found", wood.exists), Measure.of("cells over their ground", cells));
}

enum float LENS_AHEAD = 2.5f;
enum float LENS_LIFT = 0.5f;
enum double LENS_PITCH = 10;
enum int LENS_WIDE = 4;
enum int LENS_HIGH = 4;

void lensScene(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(LENS_PITCH));
    world.step();
}

uint placeLensPanel(ref Script world, Material cut) {
    lensScene(world);
    return placePanel(world, cut, LENS_AHEAD);
}

uint placePanel(ref Script world, Material material, float ahead) {
    Graph* graph = &world.game.world.graph;
    Position eye = world.game.world.cameraPosition;
    float block = world.game.blockLength().value;
    Vec3!float up = Vec3!float(0, 1, 0);
    Vec3!float right = cross(CAMERA_FORWARD, up);
    ubyte dimension = graph.layout.dimension;
    BlockSpot[LENS_WIDE * LENS_HIGH] placed;
    uint count = 0;
    foreach (high; -LENS_HIGH / 2 .. LENS_HIGH / 2) {
        foreach (aside; 0 .. LENS_WIDE) {
            Vec3!float shift = CAMERA_FORWARD.scaled(ahead * block).plus(up.scaled((high + LENS_LIFT) * block)).plus(right.scaled(aside * block));
            Position at = (*graph).ensureNormalized(Position(eye.node, eye.local * Shift!float.shift(shift)));
            Maybe!BlockSpot spot = spotAt(world.game, at);
            if (spot.exists && !isAmongSpots(spot.value, placed[0 .. count])) {
                uint cell = spot.value.cell;
                if (world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), material)) {
                    placed[count] = spot.value;
                    count += 1;
                }
            }
        }
    }
    world.step();
    return count;
}

bool isAmongSpots(BlockSpot spot, const(BlockSpot)[] spots) {
    size_t index = 0;
    while (index < spots.length && spots[index] != spot) {
        index += 1;
    }
    return index < spots.length;
}

void lensPlaced(ref Script world) {
    uint placed = placeLensPanel(world, materialNamed("ship:rising-lens"));
    world.game.world.lenses.refresh(world.game.world.graph.edits);
    size_t gathered = world.game.world.lenses.placed.length;
    world.claim(Topic.perception, "A lens block set into the world is one the eye looks through: every lens cell placed is gathered for the view, by where it is and what cut it is.", placed > 0 && gathered == placed, Measure.of("lens cells placed", placed), Measure.of("gathered for the view", gathered));
}

enum float KICK_WALL_AHEAD = 1;
enum double KICK_WALK_SECONDS = 0.5;
enum double KICK_RISE_SECONDS = 0.15;
enum double KICK_AFTER_SECONDS = 0.05;

void kickWall(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(0));
    world.step();
    float block = world.game.blockLength().value;
    Graph* graph = &world.game.world.graph;
    Position eye = world.game.world.cameraPosition;
    ubyte dimension = graph.layout.dimension;
    foreach (high; -2 .. 4) {
        foreach (aside; -2 .. 3) {
            Vec3!float shift = CAMERA_FORWARD.scaled(KICK_WALL_AHEAD * block).plus(Vec3!float(0, 1, 0).scaled(high * block)).plus(cross(CAMERA_FORWARD, Vec3!float(0, 1, 0)).scaled(aside * block));
            Maybe!BlockSpot spot = spotAt(world.game, (*graph).ensureNormalized(Position(eye.node, eye.local * Shift!float.shift(shift))));
            if (spot.exists) {
                uint cell = spot.value.cell;
                world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), materialNamed("base:steel"));
            }
        }
    }
}

float kickedAway(ref Script world) {
    world.press(KICK_WALK_SECONDS, Key.forward);
    world.press(KICK_RISE_SECONDS, Key.up);
    world.wait(KICK_AFTER_SECONDS);
    Vec3!float facing = world.game.levelMove(0, -1);
    float before = world.game.characterState.velocity.dot(facing);
    world.press(KICK_AFTER_SECONDS, Key.up);
    float after = world.game.characterState.velocity.dot(facing);
    return before - after;
}

void wallKick(ref Script world) {
    kickWall(world);
    float plain = kickedAway(world);
    world.wait(walk.LANDING_SECONDS);
    world.game.store(Stack(gliderItem, 1));
    float kicked = kickedAway(world);
    float jump = world.game.character.jumpSpeed.value;
    world.wait(walk.LANDING_SECONDS);
    world.press(KICK_WALK_SECONDS, Key.forward);
    world.hold(Key.forward);
    world.press(KICK_RISE_SECONDS, Key.up);
    world.wait(KICK_AFTER_SECONDS);
    Vec3!float into = world.game.levelMove(0, -1);
    world.press(KICK_AFTER_SECONDS, Key.up);
    float away = -world.game.characterState.velocity.dot(into);
    world.release(Key.forward);
    world.claim(Topic.movement, "The glider never pushes a body off a wall it is walking into: with a movement key held, jumping again beside the wall leaves it at the wall to climb.", away < jump / 10, Measure.of("speed away from the wall with a movement key held", away), Measure.of("with none held", kicked));
    world.claim(Topic.movement, "A carried glider turns a jump in the air beside a wall into a push off it: jumping again next to a wall sends the body away from it about as fast as a jump leaves the ground, and without the glider the same jump does nothing.", kicked > jump / 2 && plain < jump / 10, Measure.of("speed away from the wall with the glider", kicked), Measure.of("without it", plain), Measure.of("speed of a jump", jump));
}

float meanBand(Spectrum light) {
    float weighted = 0;
    float total = 0;
    foreach (band; 0 .. COLOR_CHANNELS) {
        weighted += band * light[band];
        total += light[band];
    }
    return weighted / total;
}

void lensCompose(ref Script world) {
    world.plane(degrees(0));
    const(Lens)* rising = &lenses.ptr[materialNamed("ship:rising-lens").id];
    const(Lens)* falling = &lenses.ptr[materialNamed("ship:falling-lens").id];
    Spectrum green = [0, 1, 0, 0, 0];
    Spectrum once = rising.map.mapped(green);
    Spectrum twice = rising.map.mapped(once);
    Spectrum back = falling.map.mapped(once);
    world.claim(Topic.perception, "Lenses compose: green light through a rising cut moves up the five bands, through a second rising cut further up, and through a falling cut after the rising one comes back down.", meanBand(once) > meanBand(green) && meanBand(twice) > meanBand(once) && meanBand(back) < meanBand(once), Measure.of("mean band of green", meanBand(green)), Measure.of("after one rising cut", meanBand(once)), Measure.of("after two", meanBand(twice)), Measure.of("after rising then falling", meanBand(back)));
}

immutable float[3] OCHRE_MUTATION_EDGES = [0.2f, 1.5f, 3];

void plantOchreHeights(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    float[3] odds = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        foreach (index, height; OCHRE_MUTATION_EDGES) {
            float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
            world.game.placeAt(walker.at, Length(height * edge - over));
            odds[index] = world.game.mutationOddsAt(world.game.characterState.position).value;
        }
    }
    world.link(Topic.structures, Topic.plants, "On an Ochre the height sets how much crossing seeds mutates: little down in its dense air, more up its terraces, most on its heights.", odds[0] < odds[1] && odds[1] < odds[2], Measure.of("mutation near the ground", odds[0]), Measure.of("one and a half edges up", odds[1]), Measure.of("three edges up", odds[2]));
}

enum string OCHRE_PLANT = "base:fern";
enum double OCHRE_LANDING_SECONDS = 2;
enum double OCHRE_GROWTH_SLACK = 1;

void plantOchre(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
        world.game.placeAt(walker.at, Length(world.game.altitude.value - over + MOON_SEA_LIFT));
        world.wait(OCHRE_LANDING_SECONDS);
        world.game.inventory.slots[0] = Stack(named(OCHRE_PLANT), 1);
        world.material(1);
        world.look(degrees(0), degrees(35));
        world.step();
        bool planted = world.placeBlock();
        world.step();
        Maybe!GraphCastHit hit = world.game.world.castCenterRay();
        world.check(planted && hit.exists && walk.isMaterial(world.targetMaterial(), OCHRE_PLANT), "could not plant on the Ochre");
        if (!world.isFailed) {
            uint cell = cast(uint) cellIndex(world.game.world.graph.layout.dimension, hit.value.voxelCoords.x, hit.value.voxelCoords.y, hit.value.voxelCoords.z);
            float pressure = airAround(world.game).pressure;
            double ripening = GROWN_SECONDS.value / pressure;
            world.wait(ripening - OCHRE_GROWTH_SLACK);
            Maybe!LivingReading early = livingReadingAt(world.game, hit.value.chunk, cell, materialNamed(OCHRE_PLANT));
            world.wait(2 * OCHRE_GROWTH_SLACK);
            Maybe!LivingReading late = livingReadingAt(world.game, hit.value.chunk, cell, materialNamed(OCHRE_PLANT));
            world.claim(Topic.structures, "A plant ripens as many times faster as the air it grows in is denser than plain air, so in Ochre's heavy air it is ripe well before it would be on the starting ground.", pressure > 1 && early.exists && early.value.growth == Ripeness.growing && late.exists && late.value.growth == Ripeness.ripe, Measure.of("air pressure where it grew", pressure), Measure.of("seconds to ripen there", ripening), Measure.of("seconds in plain air", GROWN_SECONDS.value));
        }
    }
}

enum float MONU_HOLLOW_EDGES = -1.5f;
enum uint MONU_CAVE_RINGS = 8;

void moonCaves(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY, ShipFoot.found);
    Maybe!Position lamp;
    Maybe!Position floor;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
        world.game.placeAt(walker.at, Length(MONU_HOLLOW_EDGES * edge - over));
        Position under = world.game.characterState.position;
        lamp = walk.ensureNearest(world, under, materialNamed("base:light-panel"), MONU_CAVE_RINGS);
        floor = walk.ensureNearest(world, under, materialNamed("base:gravel"), MONU_CAVE_RINGS);
        slush = walk.ensureNearest(world, under, materialNamed("base:ice-slush"), MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "A Monu has caves of its own: searched from under its ground, they hold their lamps and the gravel floors of Monu's hollows, and none of the ice slush the starting ground's upper caves lay.", lamp.exists && floor.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("a cave lamp found", lamp.exists), Measure.of("gravel floor found", floor.exists), Measure.of("ice slush found", slush.exists));
}

enum string MONU_METAL = "ship:meteoric-iron";
enum uint MONU_METAL_RINGS = 6;
enum string MONU_STEEL = "ship:forge-meteoric-steel";

void moonMetal(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position ore;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        ore = walk.ensureNearest(world, walker.at, materialNamed(MONU_METAL), MONU_METAL_RINGS);
    }
    world.claim(Topic.structures, "A Monu is a metal world: under its basalt lies meteoric iron, which no ground of the starting world lays.", ore.exists, Measure.of("hops searched", MONU_METAL_RINGS), Measure.of("meteoric iron found", ore.exists));
    world.game.inventory = Inventory.init;
    world.game.rules = Rules.creative;
    world.game.inventory.gain(Stack(named(MONU_METAL), 3));
    bool queued = world.game.craft(recipeNamed(MONU_STEEL));
    world.wait(secondsOf(MONU_STEEL) + MINING_SLACK_SECONDS);
    uint steel = world.game.inventory.countOf(named("base:steel"));
    world.link(Topic.structures, Topic.crafting, "Three meteoric iron beat into a steel at an anvil, with no charcoal.", queued && steel == 1 && world.game.inventory.countOf(named(MONU_METAL)) == 0, Measure.of("steel made", steel));
}

enum string MOON_SEA = "ship:peroxide";
enum uint MOON_SEA_RINGS = 6;
enum float MOON_SEA_LIFT = 0.15f;
enum double MOON_SEA_LANDING_SECONDS = 2;
enum string MAKE_OXIDIZER = "pharmacology:make-oxidizer";
enum string MAKE_CLEAVER = "pharmacology:make-cleaver";
enum string LAB_OXIDIZE = "pharmacology:oxidize";

enum uint STEP_DROPS = 24;
enum double STEP_STRIDE = 2.4;
enum uint STEP_STRIDES = 4;
enum float STEP_DROP_HEIGHT = 0.4f;
enum double STEP_FALL_SECONDS = 1.5;
enum float STEP_LEVEL_SLACK = 0.25f;
enum double STEP_STILL_SECONDS = 0.5;
enum float STEP_STILL = 0.005f;
enum float STEP_MESA = 1;

bool isMonuLevel(float relief) {
    float terrace = palette.dresses.ptr[dressNamed("ship:monu-ground").value].terrace;
    float levels = relief / terrace;
    return fabsf(levels - roundf(levels)) < STEP_LEVEL_SLACK;
}

void moonSteps(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    uint held = 0;
    uint level = 0;
    float lowest = float.infinity;
    float highest = -float.infinity;
    uint high = 0;
    float fallen = 0;
    if (!world.isFailed) {
        foreach (drop; 0 .. STEP_DROPS) {
            walkMoon(world, walker, STEP_STRIDE, STEP_STRIDES);
            world.game.placeAt(walker.at, Length(STEP_DROP_HEIGHT - world.game.world.graph.view.ensureHorosphereHeight(walker.moon, walker.at)));
            world.wait(STEP_FALL_SECONDS);
            float settled = world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            world.wait(STEP_STILL_SECONDS);
            float after = world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            float ground = after - walk.STANDING_ALTITUDE;
            fallen = higherOf(fallen, settled - after);
            lowest = lowerOf(lowest, ground);
            highest = higherOf(highest, ground);
            if (fabsf(settled - after) < STEP_STILL) {
                held += 1;
            }
            if (isMonuLevel(ground)) {
                level += 1;
            }
            if (ground > STEP_MESA) {
                high += 1;
            }
        }
    }
    world.claim(Topic.structures, "A Monu's ground is stepped and holds a body: dropped over places a long walk apart, a body comes to rest every time, at most places on one of its levels, a whole number of five-block terraces over the plane, and at some on mesas more than a unit high.", held == STEP_DROPS && level * 2 > STEP_DROPS && high > 0, Measure.of("places", STEP_DROPS), Measure.of("where the body came to rest", held), Measure.of("on a level", level), Measure.of("on a mesa", high), Measure.of("lowest ground", lowest), Measure.of("highest ground", highest), Measure.of("most fallen in the last half second", fallen));
}

enum uint GARDEN_KIND = 1;
immutable int[2] GARDEN_EDGES = [17, 18];
enum float GARDEN_LAMP_X = 4.5f;
enum float GARDEN_LAMP_Y = 3.5f;
enum float GARDEN_LAMP_Z = 12.5f;
enum float GARDEN_SOIL_X = 5.5f;
enum float GARDEN_SOIL_Y = -3.5f;
enum float GARDEN_OPEN_Y = 0.5f;
enum float GARDEN_TREE_Z = 3.5f;

Maybe!Material generatedHere(ref Script world, SiteFrame along, float x, float y, float z) {
    Position at = walk.columnPosition(world, along, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

void shipGardens(ref Script world) {
    world.structure("ship");
    SiteFrame arm = shipArm(world, ShipFoot.scene, GARDEN_KIND);
    uint lit = 0;
    uint beds = 0;
    uint open = 0;
    uint trees = 0;
    if (!world.isFailed) {
        foreach (edge; GARDEN_EDGES) {
            SiteFrame along = shipPath(world, arm, edge);
            if (walk.isMaterial(generatedHere(world, along, GARDEN_LAMP_X, GARDEN_LAMP_Y, GARDEN_LAMP_Z), "base:sunlight")) {
                lit += 1;
            }
            if (walk.isMaterial(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y, GARDEN_LAMP_Z), "base:dirt")) {
                beds += 1;
            }
            if (walk.isMaterial(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_OPEN_Y, GARDEN_LAMP_Z), "engine:air")) {
                open += 1;
            }
            if (walk.isMaterial(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y + 1, GARDEN_TREE_Z), "base:birch-wood")) {
                trees += 1;
            }
        }
    }
    world.claim(Topic.structures, "The middle cabin over the trunk has a promenade two decks tall: along both of its edges the deck over it is open, skylights of sunlight hang under the ceiling and beds of soil lie in its floor, with trees standing in them.", lit == GARDEN_EDGES.length && beds == GARDEN_EDGES.length && open == GARDEN_EDGES.length && trees == GARDEN_EDGES.length, Measure.of("edges looked at", GARDEN_EDGES.length), Measure.of("with a tree", trees), Measure.of("lit", lit), Measure.of("with a bed", beds), Measure.of("open above", open));
}

enum float TOWN_SEARCH_EDGES = 0.1f;
enum uint TOWN_SEARCH_RINGS = 8;
enum float MOST_TOWN_CELLS = 14;

void moonTowns(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position wall;
    Maybe!Position roof;
    float wallCells = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        wall = nearestAtHeight(world, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
    }
    if (wall.exists) {
        Graph* graph = &world.game.world.graph;
        wallCells = graph.view.ensureHorosphereHeight(walker.moon, wall.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
        roof = walk.ensureNearest(world, wall.value, materialNamed("base:concrete"), 1);
    }
    world.claim(Topic.structures, "Towns of short metal houses stand on a Monu's valley floors: walked out from the Mast, a steel wall is found standing low on the floor, no more than three stories up, with a concrete roof beside it.", wall.exists && roof.exists && wallCells < MOST_TOWN_CELLS, Measure.of("hops searched", TOWN_SEARCH_RINGS), Measure.of("steel found", wall.exists), Measure.of("cells over its ground", wallCells), Measure.of("roof by it", roof.exists));
    Maybe!Position basin;
    uint open = 0;
    if (wall.exists) {
        basin = walk.ensureNearest(world, wall.value, materialNamed("base:water"), TOWN_BASIN_RINGS);
    }
    if (basin.exists) {
        open = openBlocksOver(world, basin.value, TOWN_OPEN_BLOCKS);
    }
    world.claim(Topic.structures, "A Monu town has courts and squares open to the sky: near its houses a basin of water lies in the floor, a courtyard's or a square's well, with nothing over it for a storey and more.", basin.exists && open == TOWN_OPEN_BLOCKS, Measure.of("hops searched", TOWN_BASIN_RINGS), Measure.of("water found", basin.exists), Measure.of("open blocks over it", open), Measure.of("of", TOWN_OPEN_BLOCKS));
}

enum float TOWN_DROP_BLOCKS = 2.5f;
enum uint TOWN_HEADINGS = 8;
enum double TOWN_WALK_SECONDS = 5;
enum float TOWN_STREET_BLOCKS = 12;
enum float TOWN_LEVEL_BLOCKS = 1.5f;

void moonTownWalk(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position basin;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        Maybe!Position wall = nearestAtHeight(world, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
        if (wall.exists) {
            basin = walk.ensureNearest(world, wall.value, materialNamed("base:water"), TOWN_BASIN_RINGS);
        }
    }
    world.check(basin.exists, "no basin of a Monu town found");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        float block = world.game.blockLength().value;
        Position start = liftedOver(world, basin.value, TOWN_DROP_BLOCKS);
        uint streets = 0;
        float farthest = 0;
        world.game.rules = Rules.survival;
        foreach (heading; 0 .. TOWN_HEADINGS) {
            world.game.placeAt(start, Length(0));
            world.mode(MovementMode.walk);
            world.wait(walk.LANDING_SECONDS);
            float level = graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            world.look(degrees(360.0 * heading / TOWN_HEADINGS), degrees(0));
            world.press(TOWN_WALK_SECONDS, Key.forward);
            world.look(degrees(-360.0 * heading / TOWN_HEADINGS), degrees(0));
            float gone = world.game.sightingOfPlace(start).distance.value / block;
            float rose = fabs(graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position) - level) / block;
            farthest = higherOf(farthest, gone);
            if (gone > TOWN_STREET_BLOCKS && rose < TOWN_LEVEL_BLOCKS && world.isOnGround()) {
                streets += 1;
            }
        }
        world.claim(Topic.structures, "A Monu town is walked on foot: from the basin of a court or square a body in survival walks out along the ground between the houses, more than twelve blocks in at least two directions, without climbing off the town's floor.", streets >= 2, Measure.of("directions tried", TOWN_HEADINGS), Measure.of("that led out along the floor", streets), Measure.of("farthest walked, in blocks", farthest));
    }
}

enum uint TOWN_BASIN_RINGS = 2;
enum uint TOWN_OPEN_BLOCKS = 6;

Maybe!Material generatedAlong(ref Script world, Position from, float shift) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(from).up;
    float block = world.game.blockLength().value;
    Position at = (*graph).ensureNormalized(Position(from.node, (from.local * Shift!float.shift(up.scaled(shift))).orthonormalized()));
    world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * block));
    return walk.generatedAt(world, at);
}

uint openBlocksOver(ref Script world, Position from, uint blocks) {
    float block = world.game.blockLength().value;
    uint open = 0;
    foreach (step; 1 .. blocks + 1) {
        if (walk.isMaterial(generatedAlong(world, from, step * block), "engine:air")) {
            open += 1;
        }
    }
    return open;
}

enum float TEMPLE_SEARCH_CELLS = 40;
enum uint TEMPLE_ROOF_BLOCKS = 12;
enum uint TEMPLE_SEARCH_RINGS = 8;
enum uint TEMPLE_SEARCH_PLACES = 16;
enum double TEMPLE_SEARCH_APART = 2;

void moonTemple(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position marble;
    float over = 0;
    bool veiled = false;
    uint places = 0;
    Maybe!Position flame;
    bool roofed = false;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float edges = TEMPLE_SEARCH_CELLS / edgeCells(world.game.world.graph.layout.dimension);
        while (!marble.exists && places < TEMPLE_SEARCH_PLACES) {
            walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            marble = nearestAtHeight(world, walker, edges, "base:marble", TEMPLE_SEARCH_RINGS);
            places += 1;
        }
    }
    if (marble.exists) {
        Graph* graph = &world.game.world.graph;
        over = graph.view.ensurePlaneHeight(walker.moon, marble.value);
        float block = world.game.blockLength().value;
        float down = block;
        while (!veiled && down < over) {
            veiled = walk.isMaterial(generatedAlong(world, marble.value, -down), "ship:cloud");
            down += block / 2;
        }
        flame = walk.ensureNearest(world, marble.value, materialNamed("base:sunlight"), 1);
    }
    if (flame.exists) {
        float block = world.game.blockLength().value;
        foreach (up; 1 .. TEMPLE_ROOF_BLOCKS + 1) {
            if (!roofed && walk.isMaterial(generatedAlong(world, flame.value, up * block), "base:marble")) {
                roofed = true;
            }
        }
    }
    world.claim(Topic.structures, "Inside a walled cloud high over an Ochre stands a marble temple that cannot be seen from the ground under it: searched for over the moon, its stone is found with a flame of sunlight by it under a roof of marble, and straight under it lies cloud.", marble.exists && veiled && flame.exists && roofed, Measure.of("flame found", flame.exists), Measure.of("roofed over", roofed), Measure.of("hops searched", TEMPLE_SEARCH_RINGS), Measure.of("places searched from, two units apart", places), Measure.of("marble found", marble.exists), Measure.of("this far over the moon's plane", over), Measure.of("cloud under it", veiled));
}

void moonSea(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Material sea = materialNamed(MOON_SEA);
    Maybe!Position shore;
    if (!world.isFailed) {
        shore = walk.ensureNearest(world, walker.at, sea, MOON_SEA_RINGS);
    }
    world.check(shore.exists, "found no sea on the Monu within %u hops of its trunk", MOON_SEA_RINGS);
    if (!world.isFailed) {
        float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, shore.value);
        float level = palette.dresses.ptr[world.game.world.graph.horospheres.dressOf(walker.moon).value].seaLevel;
        bool pooled = world.game.world.graph.view.ensureHorosphereHeight(walker.moon, shore.value) < 0;
        if (pooled) {
            world.game.placeAt(shore.value, Length(MOON_SEA_LIFT));
        } else {
            world.game.placeAt(shore.value, Length(level + MOON_SEA_LIFT - over));
        }
        world.wait(MOON_SEA_LANDING_SECONDS);
        world.game.inventory = Inventory.init;
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool facing = walk.isMaterial(world.targetMaterial(), MOON_SEA);
        double breaking = world.game.breakTimeOf(sea).value;
        world.press(breaking + MINING_SLACK_SECONDS, Key.mine);
        uint held = world.game.inventory.countOf(named(MOON_SEA));
        world.link(Topic.structures, Topic.chemistry, "The peroxide of a Monu, in its sea and in the pools of its hollows, comes away by hand: a body that has no tools breaks a block of it and holds it.", facing && held == 1 && world.game.owned == IdSet.init, Measure.of("seconds to break it", breaking), Measure.of("blocks of it held", held), Measure.of("found in a hollow", pooled), Measure.of("found this far over the moon's plane", over), Measure.of("ended this far over it", world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position)));
    }
}

void moonOxidant(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[STATION_SLOT] = Stack(named("pharmacology:lab"), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "pharmacology:lab"), "could not place the lab");
    world.interact();
    world.check(world.game.screen == Screen.station, "using the lab did not open it");
    world.game.closeScreen();
    Item sea = named(MOON_SEA);
    Item oxidizer = named("pharmacology:oxidizer");
    world.game.inventory.gain(Stack(sea, 1));
    bool queued = world.game.craft(recipeNamed(MAKE_OXIDIZER));
    world.wait(secondsOf(MAKE_OXIDIZER) + MINING_SLACK_SECONDS);
    uint made = world.game.inventory.countOf(oxidizer);
    uint left = world.game.inventory.countOf(sea);
    Molecule starter = starterDoses.ptr[0].molecule;
    world.game.keepCompound(starter, 0, 1);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    Synthesis oxidize = synthesisNamed(LAB_OXIDIZE);
    Molecule expected = synthesized(starter, oxidize).value;
    bool reacting = world.game.synthesize(oxidize);
    world.wait(syntheses()[oxidize.id].time.value + MINING_SLACK_SECONDS);
    MaybeIndex!uint product = compoundIndexOf(world.game, expected);
    world.link(Topic.structures, Topic.chemistry, "At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.", queued && made == 3 && left == 0 && reacting && expected != starter && product.exists && world.game.compounds.ptr[product.value].doses == 1 && world.game.inventory.countOf(oxidizer) == 2, Measure.of("oxidizer from one block", made), Measure.of("oxidizer after one reaction", world.game.inventory.countOf(oxidizer)), Measure.of("compound changed", expected != starter));
    world.game.inventory.gain(Stack(sea, 1));
    world.game.inventory.gain(Stack(named("game:iron-bar"), 1));
    bool cleaving = world.game.craft(recipeNamed(MAKE_CLEAVER));
    world.wait(secondsOf(MAKE_CLEAVER) + MINING_SLACK_SECONDS);
    uint cleavers = world.game.inventory.countOf(named("pharmacology:cleaver"));
    world.link(Topic.structures, Topic.crafting, "With an iron bar, one block of Monu's sea makes a cleaver at a lab.", cleaving && cleavers == 1 && world.game.inventory.countOf(sea) == 0, Measure.of("cleavers made", cleavers));
}

enum uint AIR_PLACES = 5;
immutable float[AIR_PLACES] AIR_HEIGHTS_IN_EDGES = [-3, -1, 0.5f, 1.5f, 2.5f];
immutable float[AIR_PLACES] AIR_PACES = [5, 4, 1, 0.25f, 0];
enum float AIR_ASIDE_OF_TRUNK = 1;
enum uint AIR_STRIDES = 32;
enum double AIR_SETTLING_SECONDS = 1;
enum double AIR_TICK_SECONDS = 0.05;
enum double MOST_AIR_SECONDS = 12;
enum double AIR_SECONDS_SLACK = 0.1;
enum int AIR_CELLS_UP_THE_TRUNK = 12;
enum string AIR_RECIPE = "game:smelt-copper";

Maybe!double secondsToSmelt(ref Script world) {
    Item bar = named("game:copper-bar");
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(named("base:copper-ore"), 3));
    bool queued = world.game.craft(recipeNamed(AIR_RECIPE));
    Time began = world.game.time;
    Time last = began;
    Readiness stopped = Readiness.pending;
    while (queued && stopped == Readiness.pending && (world.game.time - began).value < MOST_AIR_SECONDS && world.game.inventory.countOf(bar) == 0) {
        world.wait(AIR_TICK_SECONDS);
        if (!(world.game.time > last)) {
            stopped = Readiness.ready;
        }
        last = world.game.time;
    }
    world.check(stopped == Readiness.pending, "game time stopped while a furnace smelted, on screen %d", cast(int) world.game.screen);
    if (queued && world.game.inventory.countOf(bar) > 0) {
        return Maybe!double.of((world.game.time - began).value);
    } else {
        while (world.game.crafts.length > 0) {
            world.game.cancelCraft(0);
        }
        return Maybe!double.init;
    }
}

void airBands(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        double usual = secondsOf(AIR_RECIPE);
        float[AIR_PLACES] seconds = 0;
        uint right = 0;
        foreach (place; 0 .. AIR_PLACES) {
            float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
            world.game.placeAt(walker.at, Length(AIR_HEIGHTS_IN_EDGES[place] * edge - over));
            world.wait(AIR_SETTLING_SECONDS);
            float burn = airAround(world.game).burn;
            Maybe!double taken = secondsToSmelt(world);
            if (taken.exists) {
                seconds[place] = cast(float) taken.value;
            }
            bool asTold = !taken.exists;
            if (AIR_PACES[place] > 0) {
                asTold = taken.exists && fabs(taken.value - usual / AIR_PACES[place]) <= AIR_SECONDS_SLACK;
            }
            world.check(burn == AIR_PACES[place] && asTold, "%.1f edges over the Monu's level a furnace burned at %g and took %.2f s", cast(double) AIR_HEIGHTS_IN_EDGES[place], cast(double) burn, cast(double) seconds[place]);
            if (burn == AIR_PACES[place] && asTold) {
                right += 1;
            }
        }
        world.link(Topic.structures, Topic.crafting, "On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats it does not light.", right == AIR_PLACES, Measure.of("seconds to smelt on the ground", usual), Measure.of("deep under", seconds[0]), Measure.of("in a valley", seconds[1]), Measure.of("on a mid slope", seconds[2]), Measure.of("on a high slope", seconds[3]), Measure.of("made on the high flats", seconds[4] > 0));
    }
}

void airIndoors(ref Script world) {
    world.structure("ship");
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    Position inside = walk.columnPosition(world, up, 0, 0, AIR_CELLS_UP_THE_TRUNK);
    world.game.rules = Rules.creative;
    world.game.mode = MovementMode.noclip;
    world.game.placeAt(inside, Length(0));
    world.wait(AIR_SETTLING_SECONDS);
    Gravity held = world.game.world.graph.ensureGravityAt(world.game.characterState.position);
    float burn = airAround(world.game).burn;
    double usual = secondsOf(AIR_RECIPE);
    Maybe!double taken = secondsToSmelt(world);
    double seconds = 0;
    if (taken.exists) {
        seconds = taken.value;
    }
    world.link(Topic.structures, Topic.crafting, "In a Monu's trunk a furnace works at its usual pace, whatever the air outside.", held.hold == Hold.declared && burn == 1 && taken.exists && fabs(seconds - usual) <= AIR_SECONDS_SLACK, Measure.of("seconds to smelt on the ground", usual), Measure.of("seconds to smelt in the trunk", seconds));
}

enum uint SHIP_MIDDLE = 1;
enum double TOXIC_BREATHING_SECONDS = 60;
immutable string[3] TOXIC_GROUND = ["ship:sulfur-crust", "base:basalt", "base:lava"];
enum uint LEAST_IRRADIATED_GENES = 3;

Maybe!Molecule oxidizable(Synthesis oxidize) {
    Maybe!Molecule found;
    foreach (ref given; starterDoses.slice()) {
        Maybe!Molecule product = synthesized(given.molecule, oxidize);
        if (!found.exists && product.exists && product.value != given.molecule) {
            found = Maybe!Molecule.of(given.molecule);
        }
    }
    return found;
}

immutable string[5] TOXIC_COVERS = ["ship:sulfur-crust", "ship:salt-pan", "ship:vent-ash", "base:basalt", "base:lava"];

void moonToxic(ref Script world) {
    world.structure("ship");
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.placeAt(walker.at, Length(0));
        world.wait(walk.LANDING_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        Air air = airAround(world.game);
        float before = world.game.organism.harm.value;
        world.wait(TOXIC_BREATHING_SECONDS);
        float after = world.game.organism.harm.value;
        world.claim(Topic.structures, "Under a middle cabin's trunk hangs the toxic moon: its ground is sulfur crust, salt pan, ash, basalt and lava, and its air carries a vapor that settles in the body and harms it the longer it is breathed.", walk.isOneOf(below, TOXIC_COVERS[]) && air.vapor > 0 && after > before, Measure.of("standing on", walk.nameOf(below)), Measure.of("vapor breathed in a second", air.vapor), Measure.of("harm on landing", before), Measure.of("harm a minute later", after));
        Synthesis oxidize = Synthesis(cast(ubyte) synthesisBy(Reaction.oxidize).value);
        Maybe!Molecule molecule = oxidizable(oxidize);
        world.game.inventory = Inventory.init;
        bool started = false;
        if (molecule.exists) {
            keepCompound(world.game, molecule.value, 0, 1);
            world.game.chosenCompound = compoundIndexOf(world.game, molecule.value);
            started = synthesize(world.game, oxidize);
        }
        world.link(Topic.structures, Topic.chemistry, "The toxic moon's air stands in for a lab's reagent: there a compound is oxidized with no oxidizer in hand.", syntheses()[oxidize.id].reagent.kind != ItemKind.nothing && air.catalysis >= 1 && started, Measure.of("catalysis of the air", air.catalysis), Measure.of("oxidation started without oxidizer", started));
        Maybe!BlockSpot here = spotAt(world.game, world.game.characterState.position);
        uint differing = 0;
        if (here.exists) {
            Material fern = materialNamed("base:fern");
            differing = differingGenes(wildGenesAt(world.game, here.value.chunk, here.value.cell, fern), wildGenesAt(world.game, here.value.chunk, here.value.cell + 1, fern));
        }
        world.link(Topic.structures, Topic.plants, "Under the toxic moon's sky wild genes do not hold: a plant that takes its genes from the place differs from one a cell away in at least three of its genes.", air.radiation > 0 && differing >= LEAST_IRRADIATED_GENES, Measure.of("radiation", air.radiation), Measure.of("genes differing between neighbors", differing));
    }
}

Maybe!Position nearestAtHeight(ref Script world, ref MoonWalker walker, float edges, string material, uint rings) {
    world.game.rules = Rules.creative;
    world.game.mode = MovementMode.noclip;
    float edge = world.game.world.graph.view.edgeOf();
    float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
    world.game.placeAt(walker.at, Length(edges * edge - over));
    return walk.ensureNearest(world, world.game.characterState.position, materialNamed(material), rings);
}

enum int CUT_LOOK_BLOCKS = 24;
enum int CUT_DEEP_BLOCKS = 12;
enum int CUT_SHOULDER_BLOCKS = 8;
enum int CUT_SHOULDER_SUNK = 1;

int sunkAt(ref Script world, HorosphereId moon, Position at) {
    float block = world.game.blockLength().value;
    float over = world.game.world.graph.view.ensureHorosphereHeight(moon, at);
    int down = -1;
    int found = CUT_LOOK_BLOCKS;
    while (found == CUT_LOOK_BLOCKS && down < CUT_LOOK_BLOCKS) {
        Maybe!Material seen = generatedAlong(world, at, -over - down * block);
        if (seen.exists && seen.value != Material.none) {
            found = down;
        }
        down += 1;
    }
    return found;
}

enum float CUT_ALONG_BLOCKS = 4;
enum uint CUT_HEADINGS = 4;

Position awayOf(ref Script world, ref MoonWalker walker, double angle, float blocks) {
    Graph* graph = &world.game.world.graph;
    Vec3!float side = cross(walker.heading, (*graph).ensureGravityAt(walker.at).up);
    Vec3!float way = walker.heading.scaled(cast(float) cos(angle)).plus(side.scaled(cast(float) sin(angle)));
    return (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(way.scaled(blocks * world.game.blockLength().value))).orthonormalized()));
}

bool isLongCut(ref Script world, ref MoonWalker walker) {
    bool long_ = false;
    if (sunkAt(world, walker.moon, walker.at) >= CUT_DEEP_BLOCKS) {
        foreach (heading; 0 .. CUT_HEADINGS) {
            double angle = PI * heading / CUT_HEADINGS;
            bool along = sunkAt(world, walker.moon, awayOf(world, walker, angle, CUT_ALONG_BLOCKS)) >= CUT_DEEP_BLOCKS && sunkAt(world, walker.moon, awayOf(world, walker, angle + PI, CUT_ALONG_BLOCKS)) >= CUT_DEEP_BLOCKS;
            bool flanked = sunkAt(world, walker.moon, awayOf(world, walker, angle + PI / 2, CUT_SHOULDER_BLOCKS)) <= CUT_SHOULDER_SUNK && sunkAt(world, walker.moon, awayOf(world, walker, angle - PI / 2, CUT_SHOULDER_BLOCKS)) <= CUT_SHOULDER_SUNK;
            if (along && flanked) {
                long_ = true;
            }
        }
    }
    return long_;
}

enum uint RAVINE_SOUNDINGS = 600;
enum double RAVINE_APART = 0.25;
enum uint RAVINE_STRIDES = 8;

void moonRavines(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    uint long_ = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (_; 0 .. RAVINE_SOUNDINGS) {
            walkMoon(world, walker, RAVINE_APART, RAVINE_STRIDES);
            if (isLongCut(world, walker)) {
                long_ += 1;
            }
        }
    }
    world.claim(Topic.structures, "A Monu's ground is cut by ravines: sounded along a walk, at some places the ground lies twelve blocks or more down a cut that runs on four blocks both ways while the ground eight blocks to either side of it is at full height.", long_ > 0, Measure.of("places sounded", RAVINE_SOUNDINGS), Measure.of("in a long narrow cut", long_));
}

enum float HAZE_SEARCH_EDGES = 0.25f;
enum uint HAZE_SEARCH_RINGS = 6;

void moonHaze(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position haze;
    float over = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        haze = nearestAtHeight(world, walker, HAZE_SEARCH_EDGES, "ship:haze", HAZE_SEARCH_RINGS);
    }
    if (haze.exists) {
        Graph* graph = &world.game.world.graph;
        over = graph.view.ensureHorosphereHeight(walker.moon, haze.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
    }
    Material made = materialNamed("ship:haze");
    world.claim(Topic.structures, "Haze lies in banks low over an Ochre's ground, a mist a body walks through and sees through: found near the ground, it is passable and see-through.", haze.exists && !world.game.character.solid.has(made) && isSeeThrough(made), Measure.of("hops searched", HAZE_SEARCH_RINGS), Measure.of("haze found", haze.exists), Measure.of("cells over its ground", over));
}

enum uint VENT_SEARCH_RINGS = 6;
enum float OVER_THROAT_BLOCKS = 2;

void toxicVapor(ref Script world) {
    world.defaultWorld();
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.found)));
    Maybe!Position throat;
    float near = 0;
    float away = 0;
    float vented = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        throat = walk.ensureNearest(world, walker.at, materialNamed("ship:vent-throat"), VENT_SEARCH_RINGS);
    }
    if (throat.exists) {
        Graph* graph = &world.game.world.graph;
        float block = world.game.blockLength().value;
        Vec3!float up = (*graph).ensureGravityAt(throat.value).up;
        Position over = (*graph).ensureNormalized(Position(throat.value.node, (throat.value.local * Shift!float.shift(up.scaled(OVER_THROAT_BLOCKS * block))).orthonormalized()));
        world.game.generateWithin(over, Length(VAPOR_REACH_BLOCKS * block));
        near = airAt(world.game, over).vapor;
        vented = ventedAt(world.game, over);
        away = airAt(world.game, walker.at).vapor - ventedAt(world.game, walker.at);
    }
    world.claim(Topic.structures, "The toxic moon's vapor is strongest at its live vents: two blocks over a vent's molten throat the air carries several times the vapor of the moon's air away from any vent.", throat.exists && near > 3 * away && away > 0, Measure.of("given by vents there", vented), Measure.of("hops searched", VENT_SEARCH_RINGS), Measure.of("throat found", throat.exists), Measure.of("vapor two blocks over it", near), Measure.of("of the air away from vents", away), Measure.of("reach of a vent in blocks", VAPOR_REACH_BLOCKS));
}

enum float TOXIC_CAVE_EDGES = -1.5f;
enum float TOXIC_LAMP_EDGES = -0.5f;

void toxicCaves(ref Script world) {
    world.defaultWorld();
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.found)));
    Maybe!Position lamp;
    Maybe!Position vein;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        lamp = nearestAtHeight(world, walker, TOXIC_LAMP_EDGES, "base:light-panel", MONU_CAVE_RINGS);
        vein = nearestAtHeight(world, walker, TOXIC_CAVE_EDGES, "ship:sulfur-crust", MONU_CAVE_RINGS);
        slush = nearestAtHeight(world, walker, TOXIC_CAVE_EDGES, "base:ice-slush", MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "The toxic moon has sulfur caves of its own: under its ground they hold their lamps and floors of sulfur crust, and none of the ice slush of the starting ground's upper caves.", lamp.exists && vein.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("a cave lamp found half an edge down", lamp.exists), Measure.of("sulfur crust found an edge and a half down", vein.exists), Measure.of("ice slush found", slush.exists));
}

enum float TOWER_SEARCH_CELLS = 40;
enum uint TOWER_SEARCH_PLACES = 24;
enum int TOWER_TOP_BLOCKS = 7;
enum int TOWER_ROOF_BLOCKS = 5;
enum int TOWER_MOST_BLOCKS = 80;

Position shiftedIn(ref Script world, Position from, Vec3!float shift) {
    return world.game.world.graph.ensureNormalized(Position(from.node, (from.local * Shift!float.shift(shift)).orthonormalized()));
}

Position liftedOver(ref Script world, Position from, float blocks) {
    return shiftedIn(world, from, world.game.world.graph.ensureGravityAt(from).up.scaled(blocks * world.game.blockLength().value));
}

bool isSolidAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value != Material.none;
}

int towerFloorUnder(ref Script world, Position top, Vec3!float up) {
    float block = world.game.blockLength().value;
    int down = TOWER_TOP_BLOCKS;
    while (down < TOWER_MOST_BLOCKS && !(isSolidAt(world, shiftedIn(world, top, up.scaled(-down * block))) && isSolidAt(world, shiftedIn(world, top, up.scaled(-(down + 1) * block))) && isSolidAt(world, shiftedIn(world, top, up.scaled(-(down + 2) * block))))) {
        down += 1;
    }
    return down;
}

struct FoundTower {
    MoonWalker walker;
    Maybe!Position top;
    uint places;
    int floorDown;
}

FoundTower enterOchreTower(ref Script world) {
    FoundTower found;
    found.walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        walkMoon(world, found.walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float edges = TOWER_SEARCH_CELLS / edgeCells(world.game.world.graph.layout.dimension);
        while (!found.top.exists && found.places < TOWER_SEARCH_PLACES) {
            walkMoon(world, found.walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            found.top = nearestAtHeight(world, found.walker, edges, "ship:kick-frame", TEMPLE_SEARCH_RINGS);
            found.places += 1;
        }
    }
    world.check(found.top.exists, "no tower's kick-frame found from %u places on the Ochre", found.places);
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        Vec3!float up = world.game.world.graph.ensureGravityAt(found.top.value).up;
        found.floorDown = towerFloorUnder(world, found.top.value, up);
        world.game.rules = Rules.survival;
        world.game.placeAt(shiftedIn(world, found.top.value, up.scaled(-(found.floorDown - 2) * block)), Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
    return found;
}

enum size_t MOST_WAY_CELLS = 8192;
enum uint WAY_DROP_CELLS = 3;
enum uint WAY_STRIDES = 60;
enum uint WAY_STALE_STRIDES = 5;
enum float WAY_NEAR_BLOCKS = 0.45f;
enum double WAY_STRIDE_SECONDS = 0.1;
enum double WAY_HOP_SECONDS = 0.5;
enum float WAY_LOADED = 1.5f;
enum float WAY_ARRIVED_BLOCKS = 2;

struct WayCell {
    Placement at;
    uint from;
    float over = 0;
}

struct Ways {
    WayCell* cells;
    size_t count;

    bool has(Placement at) const {
        size_t index = 0;
        while (index < count && cells[index].at != at) {
            index += 1;
        }
        return index < count;
    }

    void add(Placement at, uint from, float over) {
        if (count < MOST_WAY_CELLS && !has(at)) {
            cells[count] = WayCell(at, from, over);
            count += 1;
        }
    }
}

Position centerOf(ref Script world, Placement at) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    return Position(at.chunk.node, lorentz.Motion!float.shiftTo(world.game.blockCenter(at.chunk, cast(uint) cellIndex(dimension, at.coords.x, at.coords.y, at.coords.z))));
}

float overOf(ref Script world, HorosphereId moon, Placement at) {
    return world.game.world.graph.view.ensurePlaneHeight(moon, centerOf(world, at));
}

bool isOpenCell(ref Script world, Placement at) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    Maybe!Material held = world.game.materialAt(at.chunk, cast(uint) cellIndex(dimension, at.coords.x, at.coords.y, at.coords.z));
    return held.exists && !isOccluding(held.value);
}

Maybe!Placement besideCell(ref Script world, Placement at, Direction direction) {
    Maybe!Held held = world.game.heldBeside(at, direction);
    if (held.exists) {
        return Maybe!Placement.of(held.value.at);
    } else {
        return Maybe!Placement.init;
    }
}

Maybe!Placement vertically(ref Script world, HorosphereId moon, Placement at, float sign) {
    Maybe!Placement best;
    float most = 0;
    foreach (direction; DIRECTIONS) {
        Maybe!Placement next = besideCell(world, at, direction);
        if (next.exists) {
            float over = sign * overOf(world, moon, next.value);
            if (!best.exists || over > most) {
                best = next;
                most = over;
            }
        }
    }
    return best;
}

bool isStandable(ref Script world, HorosphereId moon, Placement at) {
    Maybe!Placement under = vertically(world, moon, at, -1);
    Maybe!Placement over = vertically(world, moon, at, 1);
    return isOpenCell(world, at) && under.exists && !isOpenCell(world, under.value) && over.exists && isOpenCell(world, over.value);
}

Placement landedFrom(ref Script world, HorosphereId moon, Placement from) {
    Placement landed = from;
    Maybe!Placement under = vertically(world, moon, landed, -1);
    uint drops = 0;
    while (drops < WAY_DROP_CELLS && under.exists && isOpenCell(world, under.value)) {
        landed = under.value;
        under = vertically(world, moon, landed, -1);
        drops += 1;
    }
    return landed;
}

void findWays(ref Script world, HorosphereId moon, Placement start, ref Ways ways) {
    float block = world.game.blockLength().value;
    ways.add(start, 0, overOf(world, moon, start));
    size_t head = 0;
    while (head < ways.count) {
        WayCell from = ways.cells[head];
        foreach (direction; DIRECTIONS) {
            Maybe!Placement next = besideCell(world, from.at, direction);
            if (next.exists && fabs(overOf(world, moon, next.value) - from.over) < block / 2 && apartOn(world, centerOf(world, next.value), centerOf(world, start)) < WAY_LOADED) {
                if (isOpenCell(world, next.value)) {
                    Placement landed = landedFrom(world, moon, next.value);
                    if (isStandable(world, moon, landed)) {
                        ways.add(landed, cast(uint) head, overOf(world, moon, landed));
                    }
                } else {
                    Maybe!Placement raised = vertically(world, moon, next.value, 1);
                    Maybe!Placement head1 = vertically(world, moon, from.at, 1);
                    if (raised.exists && head1.exists && isStandable(world, moon, raised.value) && vertically(world, moon, head1.value, 1).exists && isOpenCell(world, vertically(world, moon, head1.value, 1).value)) {
                        ways.add(raised.value, cast(uint) head, overOf(world, moon, raised.value));
                    }
                }
            }
        }
        head += 1;
    }
}

uint hopsAlong(ref Script world, Placement toward) {
    float block = world.game.blockLength().value;
    Position target = centerOf(world, toward);
    float nearest = float.infinity;
    uint stale = 0;
    uint strides = 0;
    uint hops = 0;
    float apart = world.game.sightingOfPlace(target).direction.rejectAlong(world.game.camera.viewUp).magnitude;
    while (!world.isFailed && strides < WAY_STRIDES && apart > WAY_NEAR_BLOCKS * block) {
        world.game.camera.turn(world.game.yawToward(world.game.sightingOfPlace(target).direction.rejectAlong(world.game.camera.viewUp)), Angle(0));
        world.game.updateView();
        if (stale > WAY_STALE_STRIDES && world.isOnGround()) {
            world.hold(Key.forward);
            world.press(WAY_STRIDE_SECONDS, Key.up);
            world.wait(WAY_HOP_SECONDS);
            world.release(Key.forward);
            stale = 0;
            hops += 1;
        } else {
            world.press(WAY_STRIDE_SECONDS, Key.forward);
        }
        apart = world.game.sightingOfPlace(target).direction.rejectAlong(world.game.camera.viewUp).magnitude;
        if (apart < nearest - block / 20) {
            nearest = apart;
            stale = 0;
        } else {
            stale += 1;
        }
        strides += 1;
    }
    return hops;
}

void ochreTowerStair(ref Script world) {
    FoundTower found = enterOchreTower(world);
    HorosphereId moon = found.walker.moon;
    Maybe!BlockSpot under = spotAt(world.game, world.game.characterState.position);
    world.check(under.exists, "no cell where the body stands in the tower");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        ubyte dimension = graph.layout.dimension;
        float block = world.game.blockLength().value;
        world.game.generateWithin(world.game.characterState.position, Length(WAY_LOADED));
        uint cell = under.value.cell;
        Placement start = landedFrom(world, moon, Placement(under.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension)))));
        Ways ways;
        ways.cells = cast(WayCell*) malloc(MOST_WAY_CELLS * WayCell.sizeof);
        findWays(world, moon, start, ways);
        uint highest = 0;
        foreach (index; 0 .. ways.count) {
            if (ways.cells[index].over > ways.cells[highest].over) {
                highest = cast(uint) index;
            }
        }
        float rise = (ways.cells[highest].over - ways.cells[0].over) / block;
        float roof = found.floorDown - TOWER_ROOF_BLOCKS;
        world.claim(Topic.structures, "An Ochre tower's stair joins up: from the ground floor a way leads to the roof by cells a body can stand in, each a step sideways, one cell up or a short drop from the last.", rise > roof - WAY_ARRIVED_BLOCKS, Measure.of("places searched from", found.places), Measure.of("blocks from ground floor to roof", roof), Measure.of("blocks the way rises", rise), Measure.of("cells a body can reach", ways.count));
        uint[MOST_WAY_CELLS / 8] way;
        uint length = 0;
        uint at = highest;
        while (at != 0 && length < way.length) {
            way[length] = at;
            length += 1;
            at = ways.cells[at].from;
        }
        float started = graph.view.ensurePlaneHeight(moon, world.game.characterState.position);
        uint hops = 0;
        uint step = length;
        while (step > 0 && !world.isFailed) {
            step -= 1;
            hops += hopsAlong(world, ways.cells[way[step]].at);
        }
        world.wait(walk.SETTLE_SECONDS);
        float climbed = (graph.view.ensurePlaneHeight(moon, world.game.characterState.position) - started) / block;
        const(char)[] floor = walk.nameOf(walk.lookBelow(world));
        world.claim(Topic.structures, "A body in survival walks that way up an Ochre tower, from the ground floor to the roof.", climbed > roof - WAY_ARRIVED_BLOCKS && world.isOnGround(), Measure.of("cells on the way", length), Measure.of("blocks climbed", climbed), Measure.of("hops", hops), Measure.of("standing on", floor));
        free(ways.cells);
    }
}

enum float OCHRE_HOLLOW_EDGES = -0.5f;
enum float OCHRE_GROTTO_EDGES = -2;

void ochreCaves(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT, ShipFoot.found);
    Maybe!Position lamp;
    Maybe!Position grotto;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        lamp = nearestAtHeight(world, walker, OCHRE_HOLLOW_EDGES, "base:sunlight", MONU_CAVE_RINGS);
        grotto = nearestAtHeight(world, walker, OCHRE_GROTTO_EDGES, "base:limestone", MONU_CAVE_RINGS);
        slush = nearestAtHeight(world, walker, OCHRE_HOLLOW_EDGES, "base:ice-slush", MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "An Ochre has caves of its own: under its ground its hollows are lit by sunlight, deeper down its grottos are walled in limestone, and none of the ice slush of the starting ground's upper caves lies in them.", lamp.exists && grotto.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("sunlight found half an edge down", lamp.exists), Measure.of("limestone found two edges down", grotto.exists), Measure.of("ice slush found", slush.exists));
}

enum float RING_SEARCH_EDGES = 1;
enum uint RING_SEARCH_RINGS = 6;

enum string AURORA_LENS = "ship:cut-rising-lens";
enum double AURORA_SLACK_SECONDS = 0.5;

void anvilBeside(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Position body = world.game.characterState.position;
    float block = world.game.blockLength().value;
    Position under = (*graph).ensureNormalized(Position(body.node, body.local * Shift!float.shift(Vec3!float(0, -2 * block, 0))));
    Maybe!BlockSpot spot = spotAt(world.game, under);
    Material anvil = materialNamed("game:anvil");
    if (spot.exists) {
        uint cell = spot.value.cell;
        ubyte dimension = graph.layout.dimension;
        world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), anvil);
        world.game.usedStations[stationOf(anvil).value.id] = Maybe!Beacon.of(Beacon(spot.value.chunk, cell));
    }
}

uint lensesMadeAt(ref Script world, Position at) {
    Item lens = named("ship:rising-lens");
    world.game.mode = MovementMode.noclip;
    world.game.placeAt(at, Length(0));
    anvilBeside(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(named("base:glass"), 3));
    world.game.inventory.gain(Stack(named("game:iron-bar"), 1));
    world.game.craft(recipeNamed(AURORA_LENS));
    world.wait(secondsOf(AURORA_LENS) + AURORA_SLACK_SECONDS);
    uint made = world.game.inventory.countOf(lens);
    while (world.game.crafts.length > 0) {
        world.game.cancelCraft(0);
    }
    return made;
}

void moonRings(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position light;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        light = nearestAtHeight(world, walker, RING_SEARCH_EDGES, "ship:green-aurora", RING_SEARCH_RINGS);
    }
    float height = 0;
    uint inside = 0;
    uint outside = 0;
    if (light.exists) {
        height = world.game.world.graph.view.ensurePlaneHeight(walker.moon, light.value) / world.game.world.graph.view.edgeOf();
        world.game.rules = Rules.survival;
        inside = lensesMadeAt(world, light.value);
        outside = lensesMadeAt(world, walker.at);
    }
    world.claim(Topic.structures, "Aurora hangs in a Monu's sky: searched from an edge up, aurora is found more than an edge over the ground plane.", light.exists && height > 1, Measure.of("hops searched", RING_SEARCH_RINGS), Measure.of("aurora found", light.exists), Measure.of("its height in edges", height));
    world.link(Topic.structures, Topic.crafting, "A lens is cut from plain glass at an anvil and only inside aurora: with the body in the light and an anvil beside it, three glass and an iron bar become a lens, and with an anvil beside it on the ground under the light the same work waits and makes none.", inside == 1 && outside == 0, Measure.of("lenses made in the aurora", inside), Measure.of("made on the ground", outside));
}

immutable float[6] KICK_SEARCH_HEIGHTS = [1.2f, 1.5f, 1.8f, 2.1f, 2.4f, 2.7f];
enum float KICK_REACH = 4;
enum uint KICK_MOST_SETTLE_SECONDS = 60;

void ochreKickFrame(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position frame;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        world.game.placeAt(walker.at, Length(world.game.world.graph.view.edgeOf()));
        world.live();
        uint waited = 0;
        while (!world.game.world.isWorldgenSettled() && waited < KICK_MOST_SETTLE_SECONDS) {
            world.wait(1);
            waited += 1;
        }
        Maybe!Position wall = nearestBlock(world.game.world.graph, world.game.characterState.position, materialNamed("base:dolomite"), Length(KICK_REACH));
        world.check(wall.exists, "no tower stone found within %f of an edge over the moon, after %u seconds loading", cast(double) KICK_REACH, waited);
        if (wall.exists) {
            MoonWalker tower = walker;
            tower.at = wall.value;
            foreach (probe; KICK_SEARCH_HEIGHTS) {
                if (!frame.exists) {
                    frame = nearestAtHeight(world, tower, probe, "ship:kick-frame", 1);
                }
            }
        }
    }
    float height = 0;
    if (frame.exists) {
        height = world.game.world.graph.view.ensurePlaneHeight(walker.moon, frame.value) / world.game.world.graph.view.edgeOf();
    }
    world.claim(Topic.structures, "Kick-frames lie on the roofs of Ochre's towers: over the nearest tower, one is found more than an edge over the ground plane.", frame.exists && height > 1, Measure.of("searched for a tower this far", KICK_REACH), Measure.of("frame found", frame.exists), Measure.of("its height in edges", height));
}

enum uint BLOOM_RINGS = 4;

void moonBlooms(ref Script world) {
    world.structure("ship");
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        Material bloom = materialNamed("ship:vent-bloom");
        Maybe!Position found = walk.ensureNearest(world, walker.at, bloom, BLOOM_RINGS);
        bool exotic = false;
        if (found.exists) {
            Maybe!BlockSpot spot = spotAt(world.game, found.value);
            if (spot.exists) {
                Lineage genes = wildGenesAt(world.game, spot.value.chunk, spot.value.cell, bloom);
                Lineage beside = wildGenesAt(world.game, spot.value.chunk, spot.value.cell + 1, bloom);
                exotic = mixtureOf(bloom, genes).molecules[0] != mixtureOf(bloom, beside).molecules[0];
            }
        }
        world.link(Topic.structures, Topic.plants, "Blooms of its own grow on the toxic moon's vents, and what one makes is not what the bloom a cell away would make.", found.exists && exotic, Measure.of("hops searched", BLOOM_RINGS), Measure.of("bloom found", found.exists), Measure.of("its compound differs from a neighbor's", exotic));
    }
}

enum double FUMES_SECONDS = 60;

float harmOnBlock(ref Script world, string ground) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(walk.SETTLE_SECONDS);
    if (ground.length > 0) {
        Position at = world.game.characterState.position;
        Vec3!float down = world.game.characterState.up.scaled(-(world.game.character.halfHeight.value + world.game.blockLength().value / 2));
        Maybe!BlockSpot spot = spotAt(world.game, Position(at.node, at.local * Shift!float.shift(down)));
        if (spot.exists) {
            uint cell = spot.value.cell;
            ubyte dimension = world.game.world.graph.layout.dimension;
            world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), materialNamed(ground));
        }
    }
    world.wait(FUMES_SECONDS);
    return world.game.organism.harm.value;
}

void groundFumes(ref Script world) {
    float harmed = harmOnBlock(world, "ship:sulfur-crust");
    float vapor = airAround(world.game).vapor;
    world.claim(Topic.body, "Standing on sulfur crust harms the body through the fumes it gives off, even in air that carries no vapor.", harmed > 0 && vapor == 0, Measure.of("vapor in the air", vapor), Measure.of("harm after a minute standing on it", harmed));
}

enum string AIR_BOARD = "ship:air-board";
enum uint BOARD_SEARCH_RINGS = 2;
enum float BOARD_NITROGEN_LEAST = 0.01f;
enum float BOARD_SLACK = 1e-4f;

void airBoard(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        Maybe!Position board = walk.ensureNearest(world, walker.at, materialNamed(AIR_BOARD), BOARD_SEARCH_RINGS);
        world.check(board.exists, "found no board at the foot of the Monu's trunk");
        if (!world.isFailed) {
            world.game.rules = Rules.creative;
            world.game.mode = MovementMode.noclip;
            world.game.placeAt(board.value, Length(0));
            world.wait(AIR_SETTLING_SECONDS);
            Air air = airAround(world.game);
            BoardReading shown = boardReadingOf(air);
            CellReading cell = cellReadingOf(air);
            world.link(Topic.structures, Topic.chemistry, "A Monu board reports nitrogen where an air cell finds none: at the foot of a Monu's trunk the board splits into helium and nitrogen what the cell counts only as residual.", air != PLAIN_AIR && shown.nitrogen > BOARD_NITROGEN_LEAST && fabs(shown.helium + shown.nitrogen - cell.residual) < BOARD_SLACK, Measure.of("oxygen", cell.oxygen), Measure.of("the cell's residual", cell.residual), Measure.of("the board's helium", shown.helium), Measure.of("the board's nitrogen", shown.nitrogen));
        }
    }
}

enum int SHIP_SHOP_EDGE = 13;
enum float SHIP_SHOP_X = -3.5f;
enum float SHIP_SHOP_Y = -6.5f;
enum float SHIP_SHOP_Z = 9.5f;
enum float SHIP_BAY_X = 8.5f;
enum float SHIP_BAY_Y = 1.5f;
enum int SHIP_TETHER_EDGES = 7;
enum int SHIP_ANNEX_ABOVE = 4;
enum float SHIP_SPOKE_Y = 2.5f;

SiteFrame tetherUp(ref Script world, SiteFrame arm) {
    return world.game.world.graph.view.turnSite(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE), Turn.pitchUp);
}

int spokeFoot(ubyte dimension, int fromPivot) {
    return SHIP_HUB_FLOOR + (SHIP_TETHER_EDGES - fromPivot) * edgeCells(dimension);
}

int annexFloor(ubyte dimension, int fromPivot) {
    return spokeFoot(dimension, fromPivot) + SHIP_ANNEX_ABOVE;
}

float spokeWeight(ref Script world, SiteFrame arm, int fromPivot, float up) {
    Graph* graph = &world.game.world.graph;
    SiteFrame spoke = tetherUp(world, arm);
    int cells = edgeCells(graph.layout.dimension);
    float height = spokeFoot(graph.layout.dimension, fromPivot) + up;
    int edge = cast(int)(height / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(spoke, edge), 0);
    return (*graph).ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_SPOKE_Y, height - edge * cells)).strength;
}
enum float SHIP_BAY_NEAR_END = 0.5f;
enum float SHIP_BAY_WEIGHT = 0.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_BAY_EDGES = [4, 3, 2];
immutable string[4] SHIP_LIGHT_SHOP = ["pharmacology:press", "pharmacology:lab", "pharmacology:bench", "pharmacology:catalog"];
immutable string[3] SHIP_MIDDLE_SHOP = ["game:workbench", "game:furnace", "game:anvil"];
immutable string[4] SHIP_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

SiteFrame shipArm(ref Script world, ShipFoot foot, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, foot);
    uint turned = 0;
    while (turned < 4 && !isCabinArm(world, heading, wanted)) {
        heading = graph.view.turnSite(heading, Turn.right);
        turned += 1;
    }
    world.check(turned < 4, "the home pivot has no cabin of kind %u", wanted);
    return heading;
}

bool isCabinArm(ref Script world, SiteFrame arm, uint wanted) {
    Maybe!uint kind = cabinKindOf(shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
    return kind.exists && kind.value == wanted;
}

uint shipPiecesNear(ref Script world, SiteFrame near, float x, float y, float z, const(string)[] pieces) {
    Position at = walk.columnPosition(world, near, x, y, z);
    uint found = 0;
    foreach (piece; pieces) {
        if (walk.nearestAround(world, at, materialNamed(piece)).exists) {
            found += 1;
        }
    }
    return found;
}

void shipShops(ref Script world) {
    world.structure("ship");
    uint light = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 0), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_LIGHT_SHOP[]);
    uint middle = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_MIDDLE_SHOP[]);
    world.claim(Topic.structures, "A light cabin of the Ship has a press, a lab, a breeding bench and a catalog desk, and a middle cabin a workbench, a furnace and an anvil.", light == SHIP_LIGHT_SHOP.length && middle == SHIP_MIDDLE_SHOP.length, Measure.of("found in the light cabin", light), Measure.of("found in the middle cabin", middle));
}

void shipBays(ref Script world) {
    world.structure("ship");
    uint farmed = 0;
    uint weighed = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        int edge = SHIP_BAY_EDGES[kind];
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        float inner = spokeWeight(world, arm, edge, cells - SHIP_BAY_NEAR_END);
        float outer = spokeWeight(world, arm, edge, SHIP_BAY_NEAR_END);
        if (inner <= SHIP_BAY_WEIGHT && outer >= SHIP_BAY_WEIGHT) {
            weighed += 1;
        }
        int crops = annexFloor(world.game.world.graph.layout.dimension, edge) + 1;
        SiteFrame bay = world.game.world.graph.view.moveToLevel(forwarded(tetherUp(world, arm), crops / cells), 0);
        if (shipPiecesNear(world, bay, SHIP_BAY_X, SHIP_BAY_Y, crops % cells + 0.5f, SHIP_CROPS[]) > 0) {
            farmed += 1;
        }
    }
    world.link(Topic.structures, Topic.plants, "Each tether of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.", farmed == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("tethers with plants", farmed), Measure.of("whose bay spans weight one half", weighed));
}

enum float SHIP_FOOT_PLAZA_X = -8.5f;
enum float SHIP_FOOT_PLAZA_Y = -2.5f;
enum float SHIP_FOOT_PLAZA_Z = -0.5f;
enum float SHIP_FOOT_LEG_Z = 8.5f;
immutable float[2][3] SHIP_FOOT_LEGS = [[8.5f, 8.5f], [8.5f, -8.5f], [-8.5f, 8.5f]];

bool isMadeOf(ref Script world, Position at, string material) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value == materialNamed(material);
}

void shipFoot(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    bool paved = isMadeOf(world, walk.columnPosition(world, up, SHIP_FOOT_PLAZA_X, SHIP_FOOT_PLAZA_Y, SHIP_FOOT_PLAZA_Z), "base:granite");
    uint legs = 0;
    foreach (leg; SHIP_FOOT_LEGS) {
        if (isMadeOf(world, walk.columnPosition(world, up, leg[0], leg[1], SHIP_FOOT_LEG_Z), "base:sandstone")) {
            legs += 1;
        }
    }
    world.claim(Topic.structures, "In Worlds the trunk's foot stands in a granite plaza, with three sandstone legs outside its wall.", paved && legs == SHIP_FOOT_LEGS.length, Measure.of("legs found", legs));
}

enum int SHIP_DECKS = 5;
enum int SHIP_HUB_FLOOR = 4;
enum int SHIP_DECK_PITCH = 4;
enum int SHIP_FIRST_CABIN_EDGE = 8;
enum int SHIP_CABIN_EDGES = 12;
enum int SHIP_HATCH_FIRST = 5;
enum int SHIP_HATCH_LAST = 6;
enum float SHIP_AISLE_NEAR = 6;
enum float SHIP_AISLE_FAR = 18;
enum float SHIP_AISLE_END = 2;

float shipDeckStand(int deck) {
    return SHIP_HUB_FLOOR - (deck - 1) * SHIP_DECK_PITCH + 1;
}

bool walksAisle(ref Script world, SiteFrame arm, int deck, int from, int to) {
    Graph* graph = &world.game.world.graph;
    float y = shipDeckStand(deck);
    Position[2 * SHIP_CABIN_EDGES] stops;
    size_t count = 0;
    foreach (within; from .. to) {
        SiteFrame near = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + within);
        float first = SHIP_AISLE_NEAR;
        if (within == 0) {
            first = SHIP_AISLE_END;
        }
        if (within == from) {
            world.game.placeAt(walk.columnPosition(world, near, 0, y, first), Length(DOOR_STAND_LIFT));
        }
        stops[count] = walk.columnPosition(world, near, 0, y, first);
        count += 1;
        stops[count] = walk.columnPosition(world, near, 0, y, SHIP_AISLE_FAR);
        count += 1;
    }
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.followStops(world, stops[0 .. count]);
    return reached == count && world.isOnGround();
}

void shipAisles(ref Script world) {
    world.structure("ship");
    uint walked = 0;
    uint wanted = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        foreach (deck; 1 .. SHIP_DECKS + 1) {
            if (deck == SHIP_DECKS) {
                wanted += 2;
                walked += walksAisle(world, arm, deck, 0, SHIP_HATCH_FIRST);
                walked += walksAisle(world, arm, deck, SHIP_HATCH_LAST + 1, SHIP_CABIN_EDGES);
            } else {
                wanted += 1;
                walked += walksAisle(world, arm, deck, 0, SHIP_CABIN_EDGES);
            }
        }
    }
    world.claim(Topic.structures, "Down the middle of every deck of a light, a middle and a heavy cabin a body can walk from one end to the other, through whatever rooms are on it. A keel deck is walked on each side of the hatch into its trunk.", walked == wanted, Measure.of("stretches walked", walked), Measure.of("stretches", wanted));
}

enum int SHIP_SIDE_EDGE = 5;
enum float SHIP_SIDE_LANDING_X = 2;
enum float SHIP_SIDE_DOOR_X = 4.5f;
enum float SHIP_SIDE_INSIDE_X = 8;
enum float SHIP_SIDE_Y = 2.5f;
immutable float[SHIP_CABIN_KINDS] SHIP_SIDE_WEIGHTS = [0.7f, 0.85f, 1.2f];

bool walksIntoAnnex(ref Script world, SiteFrame arm, int fromPivot, ref GravityWatch watch) {
    SiteFrame up = tetherUp(world, arm);
    int standing = annexFloor(world.game.world.graph.layout.dimension, fromPivot) + 1;
    world.game.placeAt(trunkSpot(world, up, SHIP_SIDE_LANDING_X, SHIP_SIDE_Y, standing), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    Position[3] stops = [trunkSpot(world, up, SHIP_SIDE_DOOR_X, SHIP_SIDE_Y, standing), trunkSpot(world, up, SHIP_SIDE_INSIDE_X, SHIP_SIDE_Y, standing), trunkSpot(world, up, SHIP_SIDE_LANDING_X, SHIP_SIDE_Y, standing)];
    watch.steps = 0;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.followStops(world, stops[]);
    world.hook = StepHook.init;
    return reached == stops.length && world.isOnGround();
}

void shipSideRooms(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    uint entered = 0;
    uint bays = 0;
    uint weighed = 0;
    GravityWatch watch;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        if (walksIntoAnnex(world, arm, SHIP_SIDE_EDGE, watch)) {
            entered += 1;
        }
        if (walksIntoAnnex(world, arm, SHIP_BAY_EDGES[kind], watch)) {
            bays += 1;
        }
        int cells = edgeCells(graph.layout.dimension);
        float one = spokeWeight(world, arm, SHIP_SIDE_EDGE, SHIP_BAY_NEAR_END);
        float other = spokeWeight(world, arm, SHIP_SIDE_EDGE, cells - SHIP_BAY_NEAR_END);
        if (lowerOf(one, other) <= SHIP_SIDE_WEIGHTS[kind] && higherOf(one, other) >= SHIP_SIDE_WEIGHTS[kind]) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Each tether of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light cabin, 0.85 toward a middle one and 1.2 toward a heavy one.", entered == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("rooms walked into", entered), Measure.of("at their stated weight", weighed));
    world.claim(Topic.gravity, "Between a tether and the rooms off it down does not swing and weight does not cut: walking from the stair into a side room or a farm bay and back, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", entered == SHIP_CABIN_KINDS && bays == SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("farm bays walked into", bays), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
}

enum float SHIP_DOOR_AISLE = 0;
enum float SHIP_DOOR_ROOM = 12;
enum float SHIP_DOOR_NEAR = 2.5f;
enum float SHIP_DOOR_CELLS_IN = 2.5f;
enum int SHIP_STAIR_CELLS_SEEN = 18;
enum size_t MOST_SPOKE_STOPS = 72;
enum int SHIP_CORNER_STEPS = 3;
immutable float[2][4] SHIP_CORNER_TREADS = [[-2.5f, 2.5f], [2.5f, 2.5f], [2.5f, 7.5f], [-2.5f, 7.5f]];

struct SpokeStops {
    Position[MOST_SPOKE_STOPS] items;
    size_t count;

    void add(Position stop) {
        items[count] = stop;
        count += 1;
    }
}

float acrossAt(float x, ShipEnd end) {
    final switch (end) {
        case ShipEnd.near:
            return x;
        case ShipEnd.far:
            return -x;
    }
}

enum ShipEnd : ubyte {
    near,
    far,
}

SiteFrame spokeAt(ref Script world, SiteFrame arm, ShipEnd end) {
    Graph* graph = &world.game.world.graph;
    final switch (end) {
        case ShipEnd.near:
            return tetherUp(world, arm);
        case ShipEnd.far:
            SiteFrame last = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_CABIN_EDGES - 1);
            SiteFrame past = graph.view.moveToLevel(forwarded(last, 1), 0);
            return graph.view.turnSite(graph.view.turnSite(graph.view.turnSite(past, Turn.right), Turn.right), Turn.pitchUp);
    }
}

void addDoorStops(ref Script world, SiteFrame arm, ShipEnd end, int cellsUp, ref SpokeStops stops) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    int within = 0;
    float room = SHIP_DOOR_ROOM;
    float before = SHIP_DOOR_NEAR;
    final switch (end) {
        case ShipEnd.near:
            break;
        case ShipEnd.far:
            within = SHIP_CABIN_EDGES - 1;
            room = cells - SHIP_DOOR_ROOM;
            before = cells - SHIP_DOOR_NEAR;
            break;
    }
    SiteFrame cabin = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + within);
    float lane = acrossAt(SHIP_CORNER_TREADS[0][0], end);
    SiteFrame spoke = spokeAt(world, arm, end);
    world.game.placeAt(walk.columnPosition(world, cabin, SHIP_DOOR_AISLE, shipDeckStand(1), room), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    stops.count = 0;
    stops.add(walk.columnPosition(world, cabin, lane, shipDeckStand(1), before));
    int step = 0;
    while (step < cellsUp - 2) {
        float[2] tread = SHIP_CORNER_TREADS[step / SHIP_CORNER_STEPS % SHIP_CORNER_TREADS.length];
        int stand = SHIP_HUB_FLOOR + step + 2;
        SiteFrame level = graph.view.moveToLevel(forwarded(spoke, stand / cells), 0);
        stops.add(walk.columnPosition(world, level, tread[0], tread[1], stand % cells));
        step += SHIP_CORNER_STEPS;
    }
}

bool walksStops(ref Script world, ref SpokeStops stops, ref GravityWatch watch) {
    watch.steps = 0;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
    world.hook = StepHook.init;
    return reached == stops.count && world.isOnGround();
}

enum float SHIP_MOUTH_X = -2.5f;
enum float SHIP_BESIDE_MOUTH_X = -5.5f;
enum float SHIP_MOUTH_ALONG = 19.5f;
enum float SHIP_PAST_MOUTH_ALONG = 11.5f;
enum float SHIP_HUB_ALONG = 6;

void shipDown(ref Script world) {
    world.structure("ship");
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    uint doors = 0;
    GravityWatch watch;
    SpokeStops stops;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        foreach (end; 0 .. ShipEnd.max + 1) {
            addDoorStops(world, arm, cast(ShipEnd) end, SHIP_STAIR_CELLS_SEEN, stops);
            if (walksStops(world, stops, watch)) {
                doors += 1;
            }
        }
    }
    world.claim(Topic.gravity, "Both of a cabin's doors onto its tethers keep down where it is: walking from the top deck through either end of a light, a middle or a heavy cabin and on up the stair, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", doors == 2 * SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("doors walked through", doors), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
    SiteFrame arm = shipArm(world, ShipFoot.scene, SHIP_MIDDLE_CABIN);
    Graph* graph = &world.game.world.graph;
    addDoorStops(world, arm, ShipEnd.far, SHIP_TETHER_EDGES * cells, stops);
    SiteFrame back = graph.view.turnSite(graph.view.turnSite(shipBeyond(world, arm), Turn.right), Turn.right);
    float floor = SHIP_HUB_FLOOR + 1;
    stops.add(walk.columnPosition(world, back, SHIP_MOUTH_X, floor, SHIP_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, SHIP_BESIDE_MOUTH_X, floor, SHIP_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, SHIP_BESIDE_MOUTH_X, floor, SHIP_PAST_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, 0, floor, SHIP_HUB_ALONG));
    GravityWatch climbing;
    bool arrived = walksStops(world, stops, climbing);
    float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
    world.claim(Topic.gravity, "Up the tether at a cabin's far end, as up the near one, down never swings: all the way from the top deck into the next pivot it turns by less than two degrees from one step to the next.", arrived && fabs(weight - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES && climbing.mostTurn < MOST_DOWN_TURN && climbing.mostWeight < MOST_WEIGHT_STEP, Measure.of("stops", stops.count), Measure.of("weight where it ended", weight), Measure.of("largest turn in one step, in degrees", climbing.mostTurn), Measure.of("largest change of weight in one step", climbing.mostWeight));
}

enum float FLOAT_STAND_ALONG = 6;
enum double FLOAT_SETTLE_SECONDS = 8;
enum double FLOAT_PUSH_SECONDS = 0.5;
enum double FLOAT_STEER_SECONDS = 0.2;
enum double FLOAT_WALK_SECONDS = 0.3;
enum double FLOAT_STOP_SECONDS = 0.5;
enum float FLOAT_LEAST_RISE = 0.03f;
enum float FLOAT_STILL = 0.01f;
enum float FLOAT_SPEED_SLACK = 0.002f;
enum float FLOAT_LEAST_WALKED = 0.15f;

float driftOf(ref Script world) {
    return world.game.characterState.velocity.rejectAlong(world.game.characterState.up).magnitude;
}

void zonesFloat(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    world.game.placeAt(walk.columnPosition(world, pivot, 0, SHIP_HUB_FLOOR + 1, FLOAT_STAND_ALONG), Length(DOOR_STAND_LIFT));
    world.wait(FLOAT_SETTLE_SECONDS);
    float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
    world.check(world.isOnGround(), "not settled on the pivot's floor");
    world.hold(Key.forward);
    world.wait(FLOAT_WALK_SECONDS);
    float walked = driftOf(world);
    world.releaseAll();
    world.wait(FLOAT_STOP_SECONDS);
    float stopped = driftOf(world);
    world.claim(Topic.movement, "Where weight is under a tenth of a ground's, a body next to a surface moves at walking pace and stops when it lets go of the keys.", weight < 0.1f && walked > FLOAT_LEAST_WALKED && stopped < FLOAT_STILL, Measure.of("weight", weight), Measure.of("speed holding forward", walked), Measure.of("speed after letting go", stopped));
    Position floor = world.game.characterState.position;
    world.game.placeAt(floor, Length(0));
    world.wait(FLOAT_SETTLE_SECONDS);
    world.press(FLOAT_PUSH_SECONDS, Key.up);
    world.wait(FLOAT_STEER_SECONDS);
    float coasted = driftOf(world);
    world.game.placeAt(floor, Length(0));
    world.wait(FLOAT_SETTLE_SECONDS);
    world.press(FLOAT_PUSH_SECONDS, Key.up);
    float released = -climb.waypointTo(world, floor).rise.value;
    float rising = world.game.characterState.velocity.dot(world.game.characterState.up);
    world.press(FLOAT_STEER_SECONDS, Key.right);
    float steered = driftOf(world);
    float carried = -climb.waypointTo(world, floor).rise.value;
    world.claim(Topic.movement, "Where weight is under a tenth of a ground's, pushing up from a surface sends a body drifting: out of reach of everything it keeps going the way it left and the keys change nothing.", rising > 0 && released > world.game.character.gripReach.value && carried - released > FLOAT_LEAST_RISE && fabs(steered - coasted) < FLOAT_SPEED_SLACK, Measure.of("height when the key was let go", released), Measure.of("height after steering", carried), Measure.of("speed up when let go", rising), Measure.of("speed across with a key held", steered), Measure.of("speed across with none", coasted));
}

enum uint HEAVY_ZONE = 1;
enum uint LIGHT_ZONE = 0;
enum double JUMP_RECORD_LEAD = 0.6;
enum double JUMP_RECORD_TAIL = 1;
enum float LEAST_JUMP_GAIN = 2;

void zonesClone(ref Script world) {
    world.structure("weights");
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(spoolItem, 1));
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (HEAVY_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float ground = world.altitude().value;
    float highest = ground;
    world.game.toggleRecording();
    world.wait(JUMP_RECORD_LEAD);
    world.onStep(StepHook(&highestHook, &highest));
    world.press(world.timestep.value, Key.up);
    world.wait(JUMP_RECORD_TAIL);
    world.onStep(StepHook.init);
    world.game.toggleRecording();
    float recorded = highest - ground;
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (LIGHT_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.check(placeSpool(world, writtenSpool(0)) && world.game.clones.length == 1, "could not set the spool down in the light zone");
    if (!world.isFailed) {
        float lowest = float.infinity;
        float top = -float.infinity;
        double loop = world.game.clones.ptr[0].tape.duration().value;
        double started = world.time.value;
        while (world.time.value - started < loop - world.timestep.value && !world.isFailed) {
            world.step();
            Graph* graph = &world.game.world.graph;
            float height = graph.view.ensurePlaneHeight(ROOT, world.game.clones.ptr[0].state.position);
            if (world.time.value - started > JUMP_RECORD_LEAD / 2) {
                lowest = lowerOf(lowest, height);
                top = higherOf(top, height);
            }
        }
        float replayed = top - lowest;
        world.link(Topic.gravity, Topic.clones, "A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.", replayed > recorded * LEAST_JUMP_GAIN, Measure.of("rose while recording at 1.4", recorded), Measure.of("rose replayed at 0.5", replayed));
    }
}

enum uint HULL_TURNS = 72;
enum double HULL_TURN_DEGREES = 5;
enum double HULL_MINE_SECONDS = 12;

void trunkHull(ref Script world) {
    world.structure("ship");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(toolFor(highestMiningTier()), 1));
    uint turns = 0;
    while (turns < HULL_TURNS && !walk.isMaterial(world.targetMaterial(), "ship:hull")) {
        world.look(degrees(HULL_TURN_DEGREES), degrees(0));
        world.step();
        turns += 1;
    }
    world.check(walk.isMaterial(world.targetMaterial(), "ship:hull"), "no hull within reach of the trunk's door");
    uint tier = world.game.miningTier();
    world.press(HULL_MINE_SECONDS, Key.mine);
    world.claim(Topic.blocks, "A ship's hull cannot be broken with any tool.", walk.isMaterial(world.targetMaterial(), "ship:hull") && tier > 0 && world.game.inventory.countOf(named("ship:hull")) == 0, Measure.of("mining tier held", tier), Measure.of("seconds spent mining it", HULL_MINE_SECONDS));
}

enum uint MOST_FIND_SITES = 400;
enum int FIND_SPAN_EDGES = 2;

void structureFinds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_FIND_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    while (next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        world.game.generateWithin(walk.columnPosition(world, site, 0, 0, 0), Length(FIND_SPAN_EDGES * graph.view.edgeOf()));
        if (count + 3 <= MOST_FIND_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    size_t crystal = loadedCellsOf(world, materialNamed("worlds:crystal"));
    size_t sieves = loadedCellsOf(world, materialNamed("game:sieve"));
    size_t labs = loadedCellsOf(world, materialNamed("pharmacology:lab"));
    size_t spools = loadedCellsOf(world, materialNamed("game:spool"));
    world.claim(Topic.structures, "Under the default world there are things to dig into near spawn: around the ground vertices nearest spawn lie crystal geodes, bunkers holding a sieve and a spool to tape onto, and labs.", crystal > 0 && sieves > 0 && spools > 0 && labs > 0, Measure.of("ground vertices searched", next), Measure.of("crystal cells", crystal), Measure.of("sieves", sieves), Measure.of("spools", spools), Measure.of("labs", labs));
}

enum uint MOST_REGION_SITES = 64;
enum float REGION_REACH = 0.6f;
enum float REGION_SPOT_REACH = 0.02f;
enum int REGION_STEP_CELLS = 2;
immutable float[3] REGION_SPOTS = [-8, 0, 8];
enum uint REGION_DOMINANCE = 9;
enum float REGION_LEAST_DEPTH_EDGES = 1;
enum float REGION_MOST_DEPTH_EDGES = 2.5f;
enum int REGION_DEEPEST_EDGES = 16;

struct RegionCells {
    Material limb;
    Material pole;
    Material girder;
    uint limbs;
    uint lattice;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z));
                        if (held == limb) {
                            limbs += 1;
                        } else if (held == pole || held == girder) {
                            lattice += 1;
                        }
                    }
                }
            }
        }
    }
}

bool isInLatticeLayer(ref Script world, Position at) {
    Graph* graph = &world.game.world.graph;
    float edge = graph.view.edgeOf();
    float under = -graph.view.ensurePlaneHeight(ROOT, at) - graph.view.ensureUndersideAt(ROOT, at);
    return under > REGION_LEAST_DEPTH_EDGES * edge && under < REGION_MOST_DEPTH_EDGES * edge;
}

RegionCells regionCellsUnder(ref Script world, SiteFrame site) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(site, Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    RegionCells counted = RegionCells(materialNamed("base:marble"), materialNamed("base:steel"), materialNamed("base:concrete"));
    int z = -REGION_STEP_CELLS;
    bool generated = false;
    while (z > -REGION_DEEPEST_EDGES * cells) {
        foreach (x; REGION_SPOTS) {
            foreach (y; REGION_SPOTS) {
                Position at = walk.columnPosition(world, up, x, y, z);
                if (isInLatticeLayer(world, at)) {
                    if (!generated) {
                        world.game.generateWithin(at, Length(REGION_REACH));
                        generated = true;
                    }
                    visitCells(*graph, at, Length(REGION_SPOT_REACH), counted);
                }
            }
        }
        z -= REGION_STEP_CELLS;
    }
    return counted;
}

void structureRegions(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_REGION_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint latticeSites = 0;
    uint limbSites = 0;
    uint sampled = 0;
    uint limbCells = 0;
    uint latticeCells = 0;
    while (next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        RegionCells cells = regionCellsUnder(world, site);
        if (cells.limbs + cells.lattice > 0) {
            sampled += 1;
            limbCells += cells.limbs;
            latticeCells += cells.lattice;
            if (cells.lattice > REGION_DOMINANCE * cells.limbs) {
                latticeSites += 1;
            } else if (cells.limbs > REGION_DOMINANCE * cells.lattice) {
                limbSites += 1;
            }
        }
        if (count + 3 <= MOST_REGION_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.claim(Topic.structures, "The void under the default world changes going sideways, not only going down: in its first layer some places are filled almost wholly by the hanging lattice's steel and concrete and others almost wholly by the marble limbs of the branching void, which fills that layer in half the regions.", latticeSites > 0 && limbSites > 0, Measure.of("places where the first layer holds either", sampled), Measure.of("ninefold more lattice than limb", latticeSites), Measure.of("ninefold more limb than lattice", limbSites), Measure.of("lattice cells", latticeCells), Measure.of("limb cells", limbCells));
}

enum uint MOST_RUIN_SITES = 160;
enum float RUIN_REACH = 0.25f;
enum float RUIN_LIFT_CELLS = 3;

struct RuinCells {
    Material wall;
    Material crystal;
    uint walls;
    uint crystals;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z));
                        if (held == wall) {
                            walls += 1;
                        } else if (held == crystal) {
                            crystals += 1;
                        }
                    }
                }
            }
        }
    }
}

struct BottomFinds {
    size_t searched;
    uint found;
    uint hearts;
}

BottomFinds findsOnBottom(ref Script world, Material shell, Material heart) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_RUIN_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    BottomFinds made;
    while (made.searched < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[made.searched], 0);
        made.searched += 1;
        double bottom = graph.view.probeBottom(siteOf(site), ROOT);
        int whole = cast(int) floor(bottom);
        SiteFrame lower = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchDown), whole), 0);
        Position above = walk.columnPosition(world, lower, 0, 0, cast(float)((bottom - whole) * cells - RUIN_LIFT_CELLS));
        world.game.generateWithin(above, Length(RUIN_REACH));
        RuinCells found = RuinCells(shell, heart);
        visitCells(*graph, above, Length(RUIN_REACH), found);
        if (found.walls > 0 && found.crystals > 0) {
            made.found += 1;
            made.hearts += found.crystals;
        }
        if (count + 3 <= MOST_RUIN_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return made;
}

void structureTemples(ref Script world) {
    world.defaultWorld();
    BottomFinds temples = findsOnBottom(world, materialNamed("base:marble"), materialNamed("worlds:temple-iron"));
    world.claim(Topic.structures, "On the rock at the bottom, under some of the ground vertices near spawn, stand temples of pale marble that keep old iron on their floors.", temples.found > 0, Measure.of("ground vertices searched", temples.searched), Measure.of("temples found on the bottom rock", temples.found), Measure.of("iron cells in them", temples.hearts));
}

void structureRuins(ref Script world) {
    world.defaultWorld();
    BottomFinds ruins = findsOnBottom(world, materialNamed("base:concrete"), materialNamed("worlds:crystal"));
    world.claim(Topic.structures, "Below the void there is something to find: on the rock at the bottom, under some of the ground vertices near spawn, stand ruins of concrete with crystal at their heart.", ruins.found > 0, Measure.of("ground vertices searched", ruins.searched), Measure.of("ruins found on the bottom rock", ruins.found), Measure.of("crystal cells in them", ruins.hearts));
}

enum uint ORE_RINGS = 6;
enum string SOUGHT_ORE = "base:sulfur";
enum float ORE_LIFT = 0.3f;
enum float ORE_DIVE = 0.8f;

void sightOre(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(ORE_DIVE / walk.NOCLIP_SPEED, Key.down);
    Maybe!Position vein = walk.ensureNearest(world, world.game.characterState.position, materialNamed(SOUGHT_ORE), ORE_RINGS);
    world.check(vein.exists, "no sulfur lies within %u hops under spawn", ORE_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(vein.value, Length(ORE_LIFT));
        world.step();
        size_t blind = world.game.sought.length;
        world.perceive("base:ore-sight");
        world.wait(SIGHT_REFRESH.value);
        uint ores = 0;
        foreach (place; world.game.sought.slice()) {
            Maybe!Material held = walk.generatedAt(world, place);
            if (held.exists && oreMaterials().has(held.value)) {
                ores += 1;
            }
        }
        size_t seen = world.game.sought.length;
        world.claim(Topic.perception, "Ore sight finds ore through rock: with it, the ore cells within reach are sought, every one of them is ore, and without it none are.", blind == 0 && seen > 0 && ores == seen, Measure.of("sought without it", blind), Measure.of("sought with it", seen), Measure.of("of them ore", ores));
    }
}

enum uint DOLLY_WALL_BLOCKS = 2;
enum double DOLLY_ZOOM_SECONDS = 1;
enum double DOLLY_MOST_SECONDS = 10;
enum float DOLLY_AGREES = 0.05f;

float viewDistance(ref Script world) {
    Maybe!GraphCastHit hit = world.game.world.castViewRay(tanhf(ZOOM_REACH.value));
    if (hit.exists) {
        return atanhf(hit.value.tanhDistance);
    } else {
        return float.infinity;
    }
}

void moveDolly(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.buildWall(world, DOLLY_WALL_BLOCKS);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(lensItem, 1));
    world.look(degrees(0), degrees(0));
    world.step();
    float before = viewDistance(world);
    world.press(DOLLY_ZOOM_SECONDS, Key.zoom);
    bool still = world.game.dolly.zoom.value == 1 && world.game.dolly.stage == DollyStage.idle;
    world.claim(Topic.movement, "Without a glider carried, holding the zoom does nothing in survival.", still && world.game.rules == Rules.survival, Measure.of("zoom", world.game.dolly.zoom.value));
    world.game.inventory.gain(Stack(gliderItem, 1));
    world.press(DOLLY_ZOOM_SECONDS, Key.zoom);
    float zoom = world.game.dolly.zoom.value;
    world.step();
    double glided = 0;
    while (world.game.dolly.stage == DollyStage.gliding && glided < DOLLY_MOST_SECONDS && !world.isFailed) {
        world.step();
        glided += world.timestep.value;
    }
    float after = viewDistance(world);
    float seenBefore = sinhf(before) * zoom;
    float seenAfter = sinhf(after) * world.game.dolly.zoom.value;
    world.claim(Topic.movement, "With a glider carried, zooming in and letting go with a lens carries the body forward while the view widens, so what was zoomed on keeps its size: the sinh of the distance to it times the zoom is the same before and after, the zoom ends at one, and the lens is spent.", fabs(seenAfter - seenBefore) < DOLLY_AGREES * seenBefore && world.game.dolly.zoom.value == 1 && after < before && world.game.inventory.countOf(lensItem) == 0, Measure.of("distance before", before), Measure.of("zoom", zoom), Measure.of("distance after", after), Measure.of("size before", seenBefore), Measure.of("size after", seenAfter), Measure.of("seconds gliding", glided));
}

enum double ROUTE_LEG_SECONDS = 8;
enum double ROUTE_MOST_SECONDS = 40;
enum double ROUTE_TICK = 0.25;
enum float ROUTE_ARRIVED = 0.15f;
enum float ROUTE_AGREES = 0.01f;

float followRoute(ref Script world) {
    double followed = 0;
    while (world.game.route().value.distance.value > ROUTE_ARRIVED && followed < ROUTE_MOST_SECONDS && !world.isFailed) {
        world.look(-world.game.yawToward(world.game.route().value.direction), degrees(0));
        world.press(ROUTE_TICK, Key.forward);
        followed += ROUTE_TICK;
    }
    return cast(float) followed;
}

void lostRoute(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Position start = world.game.characterState.position;
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    float away = apartOn(world, world.game.characterState.position, start);
    world.claim(Topic.navigation, "There is no route until the player asks for one.", !world.game.led.exists && !world.game.route().exists);
    world.game.leadToNextMark();
    float said = world.game.route().value.distance.value;
    world.claim(Topic.navigation, "Asked once, the map leads to where the player started, and the distance it shows is the true distance there.", world.game.led == MaybeIndex!uint.of(0) && fabs(said - away) < ROUTE_AGREES, Measure.of("away", away), Measure.of("shown", said));
    float followed = followRoute(world);
    float home = apartOn(world, world.game.characterState.position, start);
    world.claim(Topic.navigation, "The route is worked out from where things are, not from where the player walked: a body two legs out at a right angle that walks only where the route points goes straight back to where it started, in about the time a straight line takes.", home < ROUTE_ARRIVED * 2 && followed * walk.SPEED < away * 1.25f + ROUTE_ARRIVED, Measure.of("out this far", away), Measure.of("seconds following", followed), Measure.of("seconds a straight line takes", away / walk.SPEED), Measure.of("ended this far from the start", home));
}

void lostMarks(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    Position marked = world.game.characterState.position;
    world.game.toggleMark();
    world.check(world.game.marks.length == 1, "pressing mark left %zu marks", world.game.marks.length);
    world.turn(degrees(120), degrees(0), walk.TURN_SECONDS);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    float away = apartOn(world, world.game.characterState.position, marked);
    float followed = followRoute(world);
    float there = apartOn(world, world.game.characterState.position, marked);
    world.claim(Topic.navigation, "A place the player marks can be led to: with the mark chosen, a body that walks only where the route points arrives at it.", world.game.led == MaybeIndex!uint.of(1) && there < ROUTE_ARRIVED * 2, Measure.of("out this far", away), Measure.of("seconds following", followed), Measure.of("ended this far from the mark", there));
    world.game.leadToNextMark();
    world.claim(Topic.navigation, "Stepping past the last place turns the route off.", !world.game.led.exists && !world.game.route().exists);
    world.game.toggleMark();
    world.claim(Topic.navigation, "Marking again while standing on a mark takes it away.", world.game.marks.length == 0, Measure.of("marks left", world.game.marks.length));
}

enum string HOOK_GIFT = "game:charcoal";
enum string HOOK_NOTE = "a mod heard the block break";
enum double GROUND_PITCH = 60;

void hearBreaks(const(void)* host, Happening happening) {
    const(Play)* play = cast(const(Play)*) host;
    if (happening.event == BROKE) {
        play.give(play, HOOK_GIFT, 1);
        play.learn(play, CHARRING);
        play.note(play, HOOK_NOTE);
    }
}

void contentHooks(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    hooks.append(&hearBreaks);
    world.look(degrees(0), degrees(GROUND_PITCH));
    bool broke = world.breakBlock();
    hooks.length -= 1;
    world.check(broke, "broke the ground underfoot");
    uint gifts = world.game.inventory.countOf(named(HOOK_GIFT));
    world.claim(Topic.mods, "A mod can hear a block break and give the player an item in answer.", gifts == 1, Measure.of("given", gifts), Measure.of("item", HOOK_GIFT));
    world.check(world.game.noticed.has(insightNamed(CHARRING).id), "the hook taught charring, which breaking ground does not");
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == NoteKind.told && world.game.notes.ptr[index].label == HOOK_NOTE)) {
        index += 1;
    }
    world.check(index < world.game.notes.length, "the hook's note was not posted");
}

enum Time DEFAULT_TIMESTEP = Time(0.016f);
enum Time CHOSEN_TIMESTEP = Time(0.02f);
enum float TIMESTEP_TOLERANCE = 1e-6f;
enum float CLOCK_TOLERANCE = 1e-4f;
enum float REST_TOLERANCE = 5e-5f;

enum SpawnCheck : ubyte {
    skipped,
    checked,
}

enum Launch : ubyte {
    still,
    moving,
}

struct HookCount {
    uint steps;
    uint allowed;
}

void countHook(ref Script world, void* context) {
    HookCount* count = cast(HookCount*) context;
    count.steps += 1;
    world.wait(1);
    bool refused = world.takeFailure();
    if (!refused) {
        count.allowed += 1;
    }
}

void api(ref Script world) {
    world.material(HOTBAR_SLOTS + 1);
    bool refused = world.takeFailure();
    world.check(refused, "material slots past the hotbar are an error");
    world.check(fabs(world.timestep.value - DEFAULT_TIMESTEP.value) < TIMESTEP_TOLERANCE, "default timestep is 0.016 s");
    world.setTimestep(CHOSEN_TIMESTEP);
    world.plane(degrees(0));
    world.check(world.mode() == MovementMode.walk && world.isOnGround(), "the player starts walking, standing on the ground");
    world.wait(1);
    world.check(fabs(world.time().value - 1) < CLOCK_TOLERANCE, "waited 1 s, clock reads %.4f s", world.time().value);
    world.step(Time(CHOSEN_TIMESTEP.value / 2));
    world.check(fabs(world.time().value - 1 - CHOSEN_TIMESTEP.value / 2) < CLOCK_TOLERANCE, "one half step, clock reads %.4f s", world.time().value);
    if (!world.isFailed) {
        world.defaultWorld();
        refused = world.takeFailure();
        world.check(refused, "worldgen cannot change after the first step");
    }
    if (!world.isFailed) {
        world.wait(1, Time(0));
        refused = world.takeFailure();
        world.check(refused, "a zero timestep is an error");
    }

    HookCount count;
    world.onStep(StepHook(&countHook, &count));
    world.wait(0.1);
    world.check(count.steps == 5, "the step hook ran %u times in 5 steps", count.steps);
    world.check(count.allowed == 0, "a step hook cannot advance time");
    world.onStep(StepHook.init);
    world.wait(0.1);
    world.check(count.steps == 5, "a removed step hook does not run");

    world.check(world.yawRate.value == 0 && world.pitchRate.value == 0, "turn rate starts at rest");
    world.turn(degrees(90), degrees(0), 0.5);
    world.check(world.yawRate.value == 0 && world.pitchRate.value == 0, "turn restores the previous turn rate");

    world.wait(3);
    world.check(world.isOnGround(), "standing after turning");
    world.check(fabs(world.speed().value) < REST_TOLERANCE && fabs(world.verticalSpeed().value) < REST_TOLERANCE, "at rest when no key is held");

    world.hold(Key.forward);
    world.look(degrees(0.25), degrees(-0.5));
    world.wait(0.48, DEFAULT_TIMESTEP);
    world.release(Key.forward);
    world.wait(0.48, DEFAULT_TIMESTEP);
    world.check(world.traveled().value > 0, "holding fwd moves the player");
    world.material(3);
    world.check(world.material() == 3, "material slot is set and read back");
}

enum float PENTAGON_SIDE = 1.0613f;
enum uint PENTAGON_SIDES = 5;
enum double QUARTER_TURN = 90;
enum double QUARTER_TOLERANCE = 3;
enum double STRAIGHT_TOLERANCE = 0.5;
enum float CLOSED_SHARE = 0.25f;

Vec4!float facingAt(ref Script world, Position at) {
    Vec3!float forward = world.game.camera.heading.rotate(CAMERA_FORWARD);
    return at.local * Vec4!float([forward.x, forward.y, forward.z, 0]);
}

float pentagonLap(ref Script world) {
    world.look(degrees(0), degrees(0));
    world.resetCompass();
    float before = world.compassOff().value;
    foreach (_; 0 .. PENTAGON_SIDES) {
        world.press(PENTAGON_SIDE / walk.NOCLIP_SPEED, Key.forward);
        world.look(degrees(QUARTER_TURN), degrees(0));
    }
    world.step();
    return world.compassOff().value - before;
}

void demoHolonomy(ref Script world) {
    world.plane(degrees(0));
    world.mode(MovementMode.noclip);
    world.resetCompass();
    world.press(0.2f / walk.NOCLIP_SPEED, Key.forward);
    double straight = world.compassOff().value / RADIANS_PER_DEGREE;
    world.claim(Topic.navigation, "Going straight ahead does not turn the compass.", fabs(straight) < STRAIGHT_TOLERANCE, Measure.of("compass turned by (degrees)",straight));
    Position start = world.game.characterState.position;
    Vec4!float first = facingAt(world, start);
    double off = pentagonLap(world) / RADIANS_PER_DEGREE;
    Position end = world.game.characterState.position;
    float apart = (end.local * Point!float.origin()).distance(start.local * Point!float.origin());
    double facing = acos(higherOf(lowerOf(first.minkowski(facingAt(world, end)), 1.0f), -1.0f)) / RADIANS_PER_DEGREE;
    world.claim(Topic.space, "A walk of five equal legs with a right turn after each ends where it began. In flat space it would take four.", end.node == start.node && apart < CLOSED_SHARE * PENTAGON_SIDE, Measure.of("leg length", PENTAGON_SIDE), Measure.of("ended this far from its start", apart));
    world.claim(Topic.space, "After those five legs and five right turns, a turn and a quarter in all, the walker faces the way it first faced.", end.node == start.node && facing < QUARTER_TOLERANCE, Measure.of("facing off its first direction (degrees)", facing));
    world.claim(Topic.navigation, "The compass holds the direction it was set to while the player turns: after five right turns it reads a quarter turn off.", fabs(fabs(off) - QUARTER_TURN) < QUARTER_TOLERANCE, Measure.of("compass turned by (degrees)",off));
}

void demoThrow(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.throwBlock();
    world.check(world.thrownCount() == 1, "a thrown block is flying");
    world.check(!world.isThrownResting(0), "a thrown block starts in the air");
    world.wait(4);
    world.check(world.thrownCount() == 1, "the block is still there after it lands");
    world.claim(Topic.gravity, "A thrown block falls and comes to rest where it hits something solid.", world.isThrownResting(0));
}

enum double GROWTH_SECONDS = 3;
enum uint GROWTH_FIRST_STEP = 2;
enum uint GROWTH_LAST_STEP = 5;
enum double LEAST_GROWTH = 2;

void demoGrowth(ref Script world) {
    world.structure("city");
    world.live();
    world.wait(GROWTH_SECONDS);
    Growth growth;
    growth.update(world.game.world);
    foreach (step; GROWTH_FIRST_STEP .. GROWTH_LAST_STEP + 1) {
        double rate = cast(double) growth.within[step] / growth.within[step - 1];
        world.claim(Topic.space, "Each further step through the honeycomb more than doubles the number of cells within reach.", rate > LEAST_GROWTH, Measure.of("steps", step), Measure.of("cells within them", growth.within[step]), Measure.of("cells within one step fewer", growth.within[step - 1]), Measure.of("growth", rate));
    }
    growth.release();
}

enum uint CORNER_BLOCKS = 2;
enum double ARRIVAL_MARGIN_SECONDS = 0.5;
enum double PUSH_SECONDS = 2;
enum float MOST_PUSH_TRAVEL = 0.0025f;
enum float MOST_CAMERA_ACCELERATION = 0.05f;

void shakeHook(ref Script world, void* context) {
    float* shake = cast(float*) context;
    *shake = higherOf(*shake, world.cameraVerticalAcceleration());
}

void flatCorner(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.buildCorner(world, CORNER_BLOCKS);
    walk.checkStanding(world, "back on the floor");
    double cornerYaw = atan2(walk.WALL_HALF_WIDTH, walk.WALL_DISTANCE) / RADIANS_PER_DEGREE;
    world.look(degrees(cornerYaw), degrees(0));
    world.hold(Key.forward);
    world.wait(sqrt(walk.WALL_DISTANCE * walk.WALL_DISTANCE + walk.WALL_HALF_WIDTH * walk.WALL_HALF_WIDTH) / walk.SPEED + ARRIVAL_MARGIN_SECONDS);
    float start = world.traveled().value;
    float shake = 0;
    world.onStep(StepHook(&shakeHook, &shake));
    world.wait(PUSH_SECONDS);
    world.release(Key.forward);
    world.onStep(StepHook.init);
    float pushed = world.traveled().value - start;
    world.claim(Topic.movement, "Pushing into a corner does not move the body.", pushed <= MOST_PUSH_TRAVEL, Measure.of("moved", pushed), Measure.of("seconds pushing", PUSH_SECONDS));
    world.check(shake <= MOST_CAMERA_ACCELERATION, "camera shook at %.4f/s^2 in the corner", shake);
    walk.checkStanding(world, "in the corner");
}

enum float CURVE_ALTITUDE = 1;
enum double FALL_SECONDS = 0.25;
enum double LEAST_CURVE_FRACTION = 0.75;
enum double MOST_CURVE_FRACTION = 1.25;

struct Fall {
    float vertical = 0;
    float speed = 0;
    float altitude = 0;
}

void riseTo(ref Script world, float altitude) {
    world.mode(MovementMode.fly);
    world.press((altitude - world.altitude().value) / walk.FLY_SPEED, Key.up);
    world.step();
}

Fall fall(ref Script world, Launch launch) {
    if (launch == Launch.moving) {
        world.hold(Key.forward);
        world.step();
    }
    world.mode(MovementMode.walk);
    if (launch == Launch.moving) {
        world.release(Key.forward);
    }
    float altitude = world.altitude().value;
    float speed = world.horizontalSpeed().value;
    world.wait(FALL_SECONDS);
    return Fall(world.verticalSpeed().value, speed, altitude);
}

void flatCurve(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    riseTo(world, CURVE_ALTITUDE);
    Fall still = fall(world, Launch.still);
    riseTo(world, CURVE_ALTITUDE);
    Fall moving = fall(world, Launch.moving);
    double doubled = exp(2.0 * moving.altitude);
    double predicted = moving.speed * moving.speed * (doubled - 1) / (doubled + 1) * FALL_SECONDS;
    double gained = moving.vertical - still.vertical;
    world.link(Topic.space, Topic.movement, "A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.", gained >= LEAST_CURVE_FRACTION * predicted && gained <= MOST_CURVE_FRACTION * predicted, Measure.of("speed", moving.speed), Measure.of("height", moving.altitude), Measure.of("seconds", FALL_SECONDS), Measure.of("fell slower by", gained), Measure.of("predicted", predicted));
}

enum uint HOLE_BLOCKS = 2;
enum double LOWER_BLOCK_DEGREES = 18;
enum uint MOST_BREAKS = 4;
enum double APPROACH_SECONDS = 1;
enum double SEARCH_SECONDS = 0.5;
enum double THROUGH_SECONDS = 2;
enum double FREE_SECONDS = 1;
enum float LEAST_FREE_FRACTION = 0.8f;

bool isWall(Maybe!Material target) {
    return walk.isMaterial(target, walk.BUILD_LAYERS[0].material) || walk.isMaterial(target, walk.BUILD_LAYERS[1].material);
}

void clearAhead(ref Script world, double pitch, const(char)* what) {
    world.look(degrees(0), degrees(pitch));
    uint breaks = 0;
    while (!world.isFailed && isWall(world.targetMaterial()) && breaks < MOST_BREAKS) {
        bool broke = world.breakBlock();
        world.check(broke, "broke the %s block of the hole", what);
        breaks += 1;
    }
    const(char)[] facing = walk.nameOf(world.targetMaterial());
    world.check(breaks > 0 && !isWall(world.targetMaterial()), "cleared the %s of the hole in %u breaks, facing %.*s", what, breaks, cast(int) facing.length, facing.ptr);
    world.look(degrees(0), degrees(-pitch));
}

void flatHole(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.buildWall(world, HOLE_BLOCKS);
    walk.checkStanding(world, "back on the floor");
    clearAhead(world, 0, "upper half");
    clearAhead(world, LOWER_BLOCK_DEGREES, "lower half");
    world.hold(Key.forward);
    world.wait(APPROACH_SECONDS);
    world.press(SEARCH_SECONDS, Key.left);
    world.press(2 * SEARCH_SECONDS, Key.right);
    world.wait(THROUGH_SECONDS);
    world.release(Key.forward);
    walk.checkStanding(world, "after squeezing through the hole");
    float before = world.traveled().value;
    walk.forward(world, FREE_SECONDS, LEAST_FREE_FRACTION);
    world.claim(Topic.movement, "A body fits through a hole one block wide and two high in a wall: walking at it and feeling left and right takes it through, standing, and it walks on freely beyond.", !world.isFailed, Measure.of("walked beyond it", world.traveled().value - before));
}

enum float IDEAL_RISE = 0.085f;
enum float LEAST_RISE_FRACTION = 0.97f;
enum float MOST_RISE_FRACTION = 1.001f;

struct Jump {
    float apex = 0;
    float drift = 0;
}

void jumpHook(ref Script world, void* context) {
    Jump* jump = cast(Jump*) context;
    jump.apex = higherOf(jump.apex, world.altitude().value);
    jump.drift = higherOf(jump.drift, world.horizontalSpeed().value);
}

void flatJump(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before jumping");
    float standing = world.altitude().value;
    Jump jump = Jump(standing, 0);
    world.onStep(StepHook(&jumpHook, &jump));
    world.press(0.1, Key.up);
    world.wait(1.5);
    world.onStep(StepHook.init);
    float rise = jump.apex - standing;
    world.claim(Topic.movement, "A standing jump rises to the body's jump height.", rise >= LEAST_RISE_FRACTION * IDEAL_RISE && rise <= MOST_RISE_FRACTION * IDEAL_RISE, Measure.of("rose", rise), Measure.of("expected", IDEAL_RISE), Measure.of("jump height setting", world.game.character.jumpHeight.value));
    world.claim(Topic.movement, "A standing jump does not drift sideways.", jump.drift < walk.SPEED_TOLERANCE, Measure.of("fastest sideways speed", jump.drift));
    walk.checkStanding(world, "after landing");
}

enum double AHEAD_DEGREES = 30;

void flatItems(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Item ground = itemOf(world.targetMaterial().value);
    uint before = world.game.inventory.countOf(ground);
    bool broke = world.breakBlock();
    world.claim(Topic.blocks, "Breaking a block puts one of it in the inventory.", broke && world.game.inventory.countOf(ground) == before + 1, Measure.of("held before", before), Measure.of("held after", world.game.inventory.countOf(ground)));
    Item held = world.game.inventory.held();
    uint stock = world.game.inventory.countOf(held);
    bool placed = world.placeBlock();
    world.claim(Topic.blocks, "Placing a block takes one of it out of the inventory.", placed && world.game.inventory.countOf(held) == stock - 1, Measure.of("held before", stock), Measure.of("held after", world.game.inventory.countOf(held)));
    world.breakBlock();
    world.game.inventory.slots[world.game.inventory.selected] = Stack.init;
    world.check(!world.placeBlock(), "placed a block with none held");
}

enum double MINING_SLACK_SECONDS = 0.2;

void flatMining(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.hold(Key.mine);
    world.wait(needed / 2);
    world.claim(Topic.blocks, "Half way through its break time a block is still whole and shows mining progress.", world.game.inventory.countOf(ground) == 0 && world.game.miningShare().value > 0.3f, Measure.of("break time (seconds)",needed), Measure.of("progress shown", world.game.miningShare().value));
    world.wait(needed / 2 + MINING_SLACK_SECONDS);
    world.release(Key.mine);
    world.claim(Topic.blocks, "Holding mine on a block for its break time breaks it and puts it in the inventory.", world.game.inventory.countOf(ground) == 1, Measure.of("break time (seconds)",needed), Measure.of("held after", world.game.inventory.countOf(ground)));
}

enum uint SANDSTONE_SLOT = 6;
enum string SANDSTONE = "base:sandstone";

void flatTiers(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(SANDSTONE_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), SANDSTONE), "could not place the sandstone");
    world.game.inventory = Inventory.init;
    double needed = world.game.breakTimeOf(materialNamed(SANDSTONE)).value;
    world.hold(Key.mine);
    world.wait(needed + MINING_SLACK_SECONDS);
    world.claim(Topic.blocks, "A block that needs a pickaxe cannot be mined by hand, however long the key is held.", world.game.inventory.countOf(named(SANDSTONE)) == 0 && world.game.mineableOf(materialNamed(SANDSTONE)) == Mineable.tooHard, Measure.of("block", SANDSTONE), Measure.of("seconds held", needed + MINING_SLACK_SECONDS));
    world.check(world.game.notes.length > 0 && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.needsTier, "mining sandstone by hand left no note saying what it needs");
    world.release(Key.mine);
    world.game.inventory.gain(Stack(named(WOODEN_PICKAXE), 1));
    double picked = world.game.breakTimeOf(materialNamed(SANDSTONE)).value;
    world.claim(Topic.blocks, "A pickaxe shortens a block's break time.", picked < needed, Measure.of("block", SANDSTONE), Measure.of("by hand (seconds)", needed), Measure.of("with a wooden pickaxe (seconds)", picked));
    world.hold(Key.mine);
    world.wait(picked + MINING_SLACK_SECONDS);
    world.release(Key.mine);
    world.claim(Topic.blocks, "With the pickaxe it needs, a block is mined in its shortened break time.", world.game.inventory.countOf(named(SANDSTONE)) == 1, Measure.of("block", SANDSTONE), Measure.of("seconds held", picked + MINING_SLACK_SECONDS));
}

enum uint STATION_SLOT = HOTBAR_SLOTS - 1;
enum string PLANKS_RECIPE = "game:planks";
enum string WORKBENCH_RECIPE = "game:make-workbench";
enum string WOOD_PICK_RECIPE = "game:make-wooden-pickaxe";
enum string GLASS_RECIPE = "game:smelt-glass";
enum string SIFT_SAND_RECIPE = "game:sift-sand";
enum string WOODEN_PICKAXE = "game:wooden-pickaxe";
enum string WORKBENCH_STATION = "game:workbench-station";
enum string SIFTING = "game:sifting";
enum string CHARRING = "game:charring";
enum string PRESS_DOSE = "pharmacology:press-dose";
enum string PRESS_EXTRACT = "pharmacology:press-extract";

enum string SIEVE = "game:sieve";
enum string SIEVE_STATION = "game:sieve-station";
enum uint SIEVED_ROCK = 9;

void flatSieve(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(named("base:marble"), SIEVED_ROCK));
    world.game.inventory.gain(Stack(named("base:gabbro"), SIEVED_ROCK));
    world.game.inventory.slots[STATION_SLOT] = Stack(named(SIEVE), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), SIEVE), "could not place the sieve");
    world.interact();
    world.check(world.game.screen == Screen.station && world.game.workstation == stationNamed(SIEVE_STATION), "using the sieve did not open it");
    bool queued = world.game.craft(recipeNamed("game:sieve-copper")) && world.game.craft(recipeNamed("game:sieve-deep-iron"));
    world.wait(secondsOf("game:sieve-copper") + secondsOf("game:sieve-deep-iron") + MINING_SLACK_SECONDS);
    uint copper = world.game.inventory.countOf(named("base:copper-ore"));
    uint iron = world.game.inventory.countOf(named("base:iron-ore"));
    world.claim(Topic.crafting, "Ore comes from the stone around the player: a sieve turns nine of an ore's host rock into one of that ore, and nine of the deepest rocks into two iron.", queued && copper == 1 && iron == 2, Measure.of("marble sieved", SIEVED_ROCK), Measure.of("copper ore", copper), Measure.of("gabbro sieved", SIEVED_ROCK), Measure.of("iron ore", iron));
    world.check(world.game.noticed.has(insightNamed("game:sieving").id), "working the sieve did not teach sieving");
}

enum uint CANCEL_QUEUED = 9;
enum string CANCEL_WOOD = "base:oak-wood";

void flatCancel(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item wood = named(CANCEL_WOOD);
    uint before = world.game.inventory.countOf(wood);
    uint queued = world.game.craftSeveral(recipeNamed(PLANKS_RECIPE), CANCEL_QUEUED);
    UiAction cancel = {kind: UiKind.cancelCraft, index: cast(uint) world.game.crafts.length - 1};
    world.game.apply(cancel, Click.primary);
    size_t afterOne = world.game.crafts.length;
    cancel.index = 0;
    world.game.apply(cancel, Click.secondary);
    size_t afterFew = world.game.crafts.length;
    world.game.apply(cancel, Click.quick);
    uint after = world.game.inventory.countOf(wood);
    world.claim(Topic.crafting, "A queued craft is cancelled one at a click, three at a right click and every one like it at a crouch click, and what the cancelled crafts took comes back.", queued == CANCEL_QUEUED && afterOne == CANCEL_QUEUED - 1 && afterFew == CANCEL_QUEUED - 1 - FEW_CRAFTS && world.game.crafts.length == 0 && after == before, Measure.of("queued", queued), Measure.of("left after a click", afterOne), Measure.of("after a right click", afterFew), Measure.of("after a crouch click", world.game.crafts.length), Measure.of("wood before", before), Measure.of("wood after", after));
}

double secondsOf(const(char)[] recipe) {
    return recipes()[recipeNamed(recipe)].time.value;
}

void flatCrafting(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.check(!world.game.craft(recipeNamed(WORKBENCH_RECIPE)), "made a workbench from nothing");
    const(Recipe)* sawing = &recipes()[recipeNamed(PLANKS_RECIPE)];
    uint boards = recipes()[recipeNamed(WORKBENCH_RECIPE)].needs[0].count;
    uint wood = (boards + sawing.yield - 1) / sawing.yield;
    uint spare = wood * sawing.yield - boards;
    world.game.inventory.gain(Stack(named("base:birch-wood"), wood));
    world.claim(Topic.crafting, "Queuing a recipe also queues, ahead of it, the recipes that make its missing ingredients.", world.game.craft(recipeNamed(WORKBENCH_RECIPE)) && world.game.crafts.length == wood + 1, Measure.of("wood held", wood), Measure.of("planks a workbench takes", boards), Measure.of("steps queued for a workbench", world.game.crafts.length));
    double total = wood * secondsOf(PLANKS_RECIPE) + secondsOf(WORKBENCH_RECIPE);
    world.wait(total + MINING_SLACK_SECONDS);
    Item planks = named("base:wood-planks");
    world.check(world.game.inventory.countOf(named("game:workbench")) == 1 && world.game.inventory.countOf(planks) == spare && world.game.crafts.length == 0, "%u wood made %u workbenches and left %u planks", wood, world.game.inventory.countOf(named("game:workbench")), world.game.inventory.countOf(planks));
    world.game.inventory.gain(Stack(named("base:spruce-wood"), 1));
    world.check(world.game.craft(recipeNamed(PLANKS_RECIPE)), "could not queue planks");
    world.step();
    world.check(world.game.crafts.length == 1 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(named("base:spruce-wood")) == 0, "the planks did not start on the first step");
    world.game.cancelCraft(0);
    world.claim(Topic.crafting, "Cancelling a craft that has started gives back exactly the ingredients it took.", world.game.inventory.countOf(named("base:spruce-wood")) == 1 && world.game.inventory.countOf(named("base:oak-wood")) == 0 && world.game.crafts.length == 0, Measure.of("spruce wood back", world.game.inventory.countOf(named("base:spruce-wood"))), Measure.of("oak wood back", world.game.inventory.countOf(named("base:oak-wood"))));
    world.check(world.game.craft(recipeNamed(WOOD_PICK_RECIPE)) && world.game.crafts.length == 2, "%u spare planks and a wood queued %zu steps for a wooden pickaxe, not planks and the pickaxe", spare, world.game.crafts.length);
    world.check(!world.game.craft(recipeNamed(WOOD_PICK_RECIPE)) && world.game.crafts.length == 2 && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.missingIngredients, "a second wooden pickaxe was queued with nothing left to make it from");
    world.wait(secondsOf(PLANKS_RECIPE) + secondsOf(WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Work for a station waits while the player has used no station of that kind nearby.", world.game.inventory.countOf(named(WOODEN_PICKAXE)) == 0 && world.game.crafts.length == 1, Measure.of("crafts still waiting", world.game.crafts.length));
    world.check(world.game.inventory.spend(named("game:workbench"), 1), "the workbench left the inventory");
    world.game.inventory.slots[STATION_SLOT] = Stack(named("game:workbench"), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "game:workbench"), "could not place the workbench");
    world.interact();
    world.check(world.game.screen == Screen.station && world.game.workstation == stationNamed(WORKBENCH_STATION), "using the workbench did not open it");
    world.wait(secondsOf(WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Once the player has placed and used the station, the work that waited for it is done, and a pickaxe made there is an item in the inventory.", world.game.inventory.countOf(named(WOODEN_PICKAXE)) == 1 && world.game.crafts.length == 0, Measure.of("crafts still waiting", world.game.crafts.length));
}

enum uint DROPPED_PLANKS = 3;
enum double DROP_LANDING_SECONDS = 3;

void flatDrop(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item planks = named("base:wood-planks");
    world.game.inventory.slots[0] = Stack(planks, DROPPED_PLANKS);
    world.material(1);
    world.look(degrees(0), degrees(0));
    dropHeld(world.game, DropAmount.one);
    dropHeld(world.game, DropAmount.stack);
    uint held = world.game.inventory.countOf(planks);
    size_t thrown = world.game.dropped.length;
    world.wait(DROP_LANDING_SECONDS);
    bool landed = world.game.dropped.length == thrown && world.game.dropped.ptr[0].motion == ThrownMotion.resting;
    world.claim(Topic.crafting, "Dropping puts what is held into the world: one at a time, or the whole stack, and what was dropped flies off and comes to rest out of reach.", held == 0 && thrown == 2 && landed && world.game.inventory.countOf(planks) == 0, Measure.of("held after dropping", held), Measure.of("stacks in the world", thrown), Measure.of("resting", landed));
    foreach (index; 0 .. thrown) {
        world.game.placeAt(world.game.dropped.ptr[0].position, Length(0));
        world.wait(walk.SETTLE_SECONDS);
    }
    world.claim(Topic.crafting, "A dropped stack is picked up again by walking onto it.", world.game.inventory.countOf(planks) == DROPPED_PLANKS && world.game.dropped.length == 0, Measure.of("planks back", world.game.inventory.countOf(planks)), Measure.of("stacks left in the world", world.game.dropped.length));
}

enum double RECORDED_SECONDS = 1.3;

void cloneLoopSeconds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.toggleRecording();
    world.press(RECORDED_SECONDS, Key.forward);
    world.game.toggleRecording();
    const(Clone)* clone = world.game.clones.ptr[world.game.clones.length - 1];
    double loop = clone.tape.duration().value;
    world.claim(Topic.clones, "A clone's loop lasts a whole number of seconds: a recording is stood out to the next whole second, so clones on loops of different lengths meet again.", fabs(loop - ceil(RECORDED_SECONDS)) < 1e-3, Measure.of("seconds recorded", RECORDED_SECONDS), Measure.of("loop", loop));
}

void geneRipening(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.game.inventory.slots[0] = Stack(named("base:flower"), 1);
    world.material(1);
    world.check(world.placeBlock() && world.game.inventory.slots[0].isEmpty, "could not plant the flower");
    world.check(world.breakBlock() && world.game.compounds.length == 0 && isLastTold(world, Told.unripeHarvest), "breaking an unripe flower gave %zu compounds or no note that it was unripe", world.game.compounds.length);
    Stack back = world.game.inventory.slots[0];
    world.claim(Topic.plants, "Breaking a plant before it is ripe gives back the one plant with its genes, and nothing more.", back.count == 1 && back.item == named("base:flower") && back.genes.exists, Measure.of("given back", back.count));
    world.check(world.placeBlock() && isLastTold(world, Told.planted), "the flower that came back did not replant with its own genes");
    world.wait(GROWN_SECONDS.value + 1);
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    float fit = expressionIn(materialNamed("base:flower"), world.game.world.graph.stateAt(slot).climate.climate());
    uint predicted = 1 + cast(uint) roundf(MOST_EXTRA_YIELD * fit);
    world.check(world.breakBlock(), "could not break the ripe flower");
    uint gathered = world.game.inventory.countOfKind(back);
    world.link(Topic.climate, Topic.plants, "A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.", gathered == predicted && world.game.compounds.length == 0, Measure.of("how well the climate suits it (0 to 1)", fit), Measure.of("yielded", gathered), Measure.of("predicted", predicted));
}

void flatLearning(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    uint sifting = insightNamed(SIFTING).id;
    world.game.inventory.gain(Stack(named("base:dirt"), recipes()[recipeNamed(SIFT_SAND_RECIPE)].needs[0].count));
    world.claim(Topic.learning, "No recipe waits on an insight: what an insight describes can be made before it is noticed.", !world.game.noticed.has(sifting) && world.game.planOf(recipeNamed(SIFT_SAND_RECIPE)).shortfall.count == 0, Measure.of("insight not yet noticed", SIFTING), Measure.of("recipe", SIFT_SAND_RECIPE));
    world.check(walk.isMaterial(world.targetMaterial(), "base:dirt") && world.breakBlock(), "could not break the dirt ground");
    world.claim(Topic.learning, "Breaking the right block is noticed, and the journal keeps what was noticed.", world.game.noticed.has(sifting) && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.learned, Measure.of("block broken", walk.GROUND), Measure.of("insight", SIFTING));
    world.game.rules = Rules.creative;
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(named("base:sand"), recipes()[recipeNamed(GLASS_RECIPE)].needs[0].count));
    world.check(world.game.craft(recipeNamed(GLASS_RECIPE)), "could not queue glass");
    world.wait(secondsOf(GLASS_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.learning, "Finishing work at a station can teach an insight.", world.game.noticed.has(insightNamed(CHARRING).id), Measure.of("recipe worked", GLASS_RECIPE), Measure.of("insight", CHARRING));
}

void flatRefund(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = named("base:oak-wood");
    Item filler = named("base:dirt");
    world.game.inventory.slots[0] = Stack(wood, 1);
    foreach (slot; 1 .. SLOT_COUNT) {
        world.game.inventory.slots[slot] = Stack(filler, STACK_LIMIT);
    }
    world.check(world.game.craft(recipeNamed(PLANKS_RECIPE)), "could not queue planks from one wood");
    world.step();
    world.check(world.game.crafts.length == 1 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(wood) == 0, "the planks did not start with the wood taken out of the inventory");
    world.game.inventory.slots[0] = Stack(filler, STACK_LIMIT);
    Time cancelled = world.time();
    world.game.cancelCraft(0);
    bool told = notedSince(world, NoteKind.inventoryFull, cancelled);
    world.claim(Topic.crafting, "Cancelling work whose ingredients no longer fit in the inventory says what was lost.", told && world.game.crafts.length == 0 && world.game.inventory.countOf(wood) == 0, Measure.of("steps left queued", world.game.crafts.length), Measure.of("wood held after", world.game.inventory.countOf(wood)));
}

enum uint SAVED_WOOD = 2;
enum uint CARRIED_DIRT = 3;

void queuePlanksTwice(ref Script world, Item wood) {
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(wood, SAVED_WOOD));
    world.check(world.game.craft(recipeNamed(PLANKS_RECIPE)) && world.game.craft(recipeNamed(PLANKS_RECIPE)), "could not queue planks twice from %u wood", SAVED_WOOD);
}

void saveQueue(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Item wood = named("base:spruce-wood");
    Item planks = named("base:wood-planks");
    Item dirt = named("base:dirt");
    queuePlanksTwice(world, wood);
    world.game.keepCompound(starterDoses.ptr[0].molecule, extractOf(PRESS_DOSE), 0);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    world.check(world.game.synthesize(synthesisNamed(PRESS_DOSE)), "could not queue a pressing after the planks");
    world.step();
    size_t queued = world.game.crafts.length;
    world.check(queued == 3 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.crafts.ptr[1].started == Readiness.pending && world.game.inventory.countOf(wood) == 0 && world.game.compounds.ptr[0].raw == 0, "the first planks did not start alone on the first step with all %zu steps paid for", queued);
    world.game.carried = Stack(dirt, CARRIED_DIRT);
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach);
    copy.supply = ChunkSupply.onDemand;
    copy.rules = Rules.creative;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save written with work queued did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        applyState(copy, data);
        size_t alike = 0;
        foreach (index, ref crafting; copy.crafts.slice()) {
            if (index < queued && crafting == world.game.crafts.ptr[index]) {
                alike += 1;
            }
        }
        uint waiting = 0;
        foreach (ref job; copy.jobs.slice()) {
            waiting += job.held.countOf(wood);
        }
        world.link(Topic.saves, Topic.crafting, "A save keeps the crafting queue: every step in its order, with what it has taken, what its job still holds and the time it has left.", copy.crafts.length == queued && alike == queued && copy.jobs.length == world.game.jobs.length && waiting == SAVED_WOOD - 1, Measure.of("steps queued", queued), Measure.of("steps loaded back the same", alike), Measure.of("wood still held by a job", waiting));
        world.claim(Topic.saves, "A stack that was being carried between slots when the game was saved is in the inventory when the save is loaded.", copy.carried.isEmpty && copy.inventory.countOf(dirt) == CARRIED_DIRT, Measure.of("carried", CARRIED_DIRT), Measure.of("in the inventory after loading", copy.inventory.countOf(dirt)));
        world.check(data.time.value == world.game.time.value && data.time.value > 0, "the save holds the clock at %.3f s, the game is at %.3f s", data.time.value, world.game.time.value);
        copy.cancelCraft(0);
        world.link(Topic.saves, Topic.crafting, "Cancelling a step that was loaded from a save gives back what it had taken.", copy.crafts.length == queued - 1 && copy.inventory.countOf(wood) == 1, Measure.of("steps left queued", copy.crafts.length), Measure.of("wood back in the inventory", copy.inventory.countOf(wood)));
        double left = secondsOf(PLANKS_RECIPE) + syntheses()[synthesisNamed(PRESS_DOSE).id].time.value + MINING_SLACK_SECONDS;
        while (left > 0) {
            copy.step(FrameInput.init, world.timestep);
            left -= world.timestep.value;
        }
        uint yield = recipes()[recipeNamed(PLANKS_RECIPE)].yield;
        world.link(Topic.saves, Topic.crafting, "Work that was loaded from a save is done as it would have been.", copy.crafts.length == 0 && copy.inventory.countOf(planks) == yield && copy.compounds.length == 1 && copy.compounds.ptr[0].doses == 1, Measure.of("steps left queued", copy.crafts.length), Measure.of("planks made", copy.inventory.countOf(planks)), Measure.of("predicted", yield));
    }
    data.release();
    copy.release();
    writer.bytes.release();
}

void saveLostRecipe(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item wood = named("base:spruce-wood");
    queuePlanksTwice(world, wood);
    world.step();
    world.check(world.game.crafts.length == 2 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(wood) == 0, "the first planks did not start with both woods out of the inventory");
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach);
    copy.supply = ChunkSupply.onDemand;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save written with planks queued did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        data.remap.recipes.ptr[recipeNamed(PLANKS_RECIPE)] = MaybeIndex!uint.init;
        applyState(copy, data);
        world.link(Topic.saves, Topic.crafting, "A queued step whose recipe the loaded content does not define is dropped when the save is loaded, and what its job held and had taken goes back to the inventory.", copy.crafts.length == 0 && copy.jobs.length == 0 && copy.inventory.countOf(wood) == SAVED_WOOD, Measure.of("steps saved", world.game.crafts.length), Measure.of("steps loaded", copy.crafts.length), Measure.of("wood saved in the queue", SAVED_WOOD), Measure.of("wood in the inventory after loading", copy.inventory.countOf(wood)));
    }
    data.release();
    copy.release();
    writer.bytes.release();
}

enum uint LEAVES_SLOT = 2;

enum uint PRESS_SLOT = HOTBAR_SLOTS - 1;

bool isLastTold(ref Script world, Told told) {
    const(Note)* last = &world.game.notes.ptr[world.game.notes.length - 1];
    return last.kind == NoteKind.written && last.code == told;
}

bool toldSince(ref Script world, Told told, Time since) {
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == NoteKind.written && world.game.notes.ptr[index].code == told && world.game.notes.ptr[index].at >= since)) {
        index += 1;
    }
    return index < world.game.notes.length;
}

Maybe!uint slotHolding(ref Script world, Stack kind) {
    uint slot = 0;
    while (slot < SLOT_COUNT && !(!world.game.inventory.slots[slot].isEmpty && world.game.inventory.slots[slot].isSameKind(kind))) {
        slot += 1;
    }
    if (slot < SLOT_COUNT) {
        return Maybe!uint.of(slot);
    } else {
        return Maybe!uint.init;
    }
}

enum float MIXTURE_AGREES = 1e-4f;

void geneHarvest(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    world.material(LEAVES_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "base:oak-leaves"), "could not place the leaves");
    world.step();
    world.check(world.game.pharma.sight == Sight.living, "aiming at leaves does not read them as living");
    Molecule product = world.game.pharma.living.product;
    uint leaves = world.game.inventory.countOf(named("base:oak-leaves"));
    world.check(world.breakBlock() && world.game.compounds.length == 0 && world.game.inventory.countOf(named("base:oak-leaves")) == leaves + 1, "breaking the leaves gave %zu compounds and %u leaves back", world.game.compounds.length, world.game.inventory.countOf(named("base:oak-leaves")) - leaves);
    Maybe!uint held = Maybe!uint.init;
    foreach (slot; 0 .. SLOT_COUNT) {
        if (world.game.inventory.slots[slot].genes.exists) {
            held = Maybe!uint.of(slot);
        }
    }
    world.check(held.exists && productOf(materialNamed("base:oak-leaves"), world.game.inventory.slots[held.value].genes.value) == product, "the broken leaves did not keep the genes that make the compound they read as");
    if (!world.isFailed) {
        Stack kind = world.game.inventory.slots[held.value].front();
        world.game.inventory.slots[PRESS_SLOT] = Stack(named("pharmacology:press"), 1);
        world.material(PRESS_SLOT + 1);
        world.check(world.placeBlock() && world.interact() && world.game.screen == Screen.station, "could not place and open the press");
        world.check(world.game.pressLiving(held.value), "could not queue pressing the leaves");
        world.step();
        world.check(world.game.inventory.countOfKind(kind) == 0, "pressing did not take the leaves");
        world.game.cancelCraft(0);
        world.check(world.game.inventory.countOfKind(kind) == 1, "cancelling the pressing did not give the same leaves back");
        Maybe!uint again = slotHolding(world, kind);
        world.check(again.exists && world.game.pressLiving(again.value), "could not queue pressing the leaves again");
        world.wait(syntheses()[synthesisNamed(PRESS_EXTRACT).id].time.value + MINING_SLACK_SECONDS);
        Mixture made = mixtureOf(materialNamed("base:oak-leaves"), kind.genes.value);
        uint matched = 0;
        float total = 0;
        foreach (index; 0 .. made.count) {
            MaybeIndex!uint kept = compoundIndexOf(world.game, made.molecules[index]);
            if (kept.exists && fabs(world.game.compounds.ptr[kept.value].raw - extractOf(PRESS_EXTRACT) * made.shares[index]) < MIXTURE_AGREES) {
                matched += 1;
                total += world.game.compounds.ptr[kept.value].raw;
            }
        }
        world.link(Topic.plants, Topic.chemistry, "Pressing a living block yields extract of what its genes make: the compound at the end of its pathway, and the related compounds its leaky enzymes leave behind, each by its share.", made.molecules[0] == product && world.game.compounds.length == made.count && matched == made.count && fabs(total - extractOf(PRESS_EXTRACT)) < MIXTURE_AGREES, Measure.of("compounds held", world.game.compounds.length), Measure.of("compounds in its mixture", made.count), Measure.of("extract in all", total), Measure.of("extract expected", extractOf(PRESS_EXTRACT)));
        world.check(world.game.inventory.countOfKind(kind) == 0, "the pressed leaves are still held");
    }
}

void geneKept(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([41, 42, 43, 44]);
    Stack kind = Stack.ofLiving(named("base:oak-leaves"), 1, genes, GROUND_BRED);
    world.game.inventory.slots[0] = kind;
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.inventory.countOfKind(kind) == 0, "could not place the leaves");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.product == productOf(materialNamed("base:oak-leaves"), genes), "placed leaves read as another compound than their genes make");
    world.claim(Topic.plants, "A living block that is placed and broken again comes back with the genes it had.", world.breakBlock() && world.game.inventory.countOfKind(kind) == 1);
}

void geneSynthesis(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Molecule starter = starterDoses.ptr[0].molecule;
    world.game.keepCompound(starter, 2 * extractOf(PRESS_DOSE), 0);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    Synthesis press = synthesisNamed(PRESS_DOSE);
    world.check(world.game.synthesize(press) && world.game.synthesize(press), "could not queue two pressings");
    world.wait(2 * syntheses()[press.id].time.value + MINING_SLACK_SECONDS);
    world.claim(Topic.chemistry, "A press turns extract into doses.", world.game.compounds.ptr[0].doses == 2 && world.game.compounds.ptr[0].raw == 0, Measure.of("extract before", 2 * extractOf(PRESS_DOSE)), Measure.of("doses after", world.game.compounds.ptr[0].doses), Measure.of("extract after", world.game.compounds.ptr[0].raw));
    uint changing = 0;
    while (changing < syntheses().length && (syntheses()[changing].reaction == Reaction.press || synthesized(starter, Synthesis(cast(ubyte) changing)).value == starter)) {
        changing += 1;
    }
    world.check(changing < syntheses().length, "no lab operation changes the starter compound");
    if (!world.isFailed) {
        Synthesis chosen = Synthesis(cast(ubyte) changing);
        Item reagent = syntheses()[chosen.id].reagent;
        world.claim(Topic.chemistry, "A lab reaction whose reagent is missing is not queued, and takes nothing.", !world.game.synthesize(chosen) && world.game.crafts.length == 0 && world.game.compounds.ptr[0].doses == 2, Measure.of("crafts queued", world.game.crafts.length), Measure.of("doses still held", world.game.compounds.ptr[0].doses));
        world.game.inventory.gain(Stack(reagent, 1));
        world.claim(Topic.chemistry, "Queuing a lab reaction takes its reagent and its dose at once.", world.game.synthesize(chosen) && world.game.inventory.countOf(reagent) == 0 && world.game.compounds.ptr[0].doses == 1, Measure.of("reagent left", world.game.inventory.countOf(reagent)), Measure.of("doses left", world.game.compounds.ptr[0].doses));
        world.wait(syntheses()[chosen.id].time.value + MINING_SLACK_SECONDS);
        world.check(world.game.compounds.length == 2 && world.game.compounds.ptr[1].doses == 1 && world.game.compounds.ptr[1].molecule == synthesized(starter, chosen).value, "the lab made %zu compounds", world.game.compounds.length);
        world.claim(Topic.chemistry, "A dose cannot be taken by a route whose device the player lacks.", !world.game.takeDose(routeIndexOf(Route.injected)), Measure.of("route", "injected"));
        world.link(Topic.chemistry, Topic.body, "Taking a dose puts its compound into the body.", world.game.takeDose(routeIndexOf(Route.ingested)) && world.game.organism.body.count == 1, Measure.of("compounds in the body", world.game.organism.body.count));
    }
}

void geneCompounds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    foreach (cell; 0 .. GRID_CELLS) {
        world.game.keepCompound(Molecule.init.withFragment(cell, Fragment.of(0)), 1, 0);
    }
    uint held = 0;
    foreach (cell; 0 .. GRID_CELLS) {
        MaybeIndex!uint found = world.game.compoundIndexOf(Molecule.init.withFragment(cell, Fragment.of(0)));
        if (found.exists && world.game.compounds.ptr[found.value].raw == 1) {
            held += 1;
        }
    }
    world.claim(Topic.chemistry, "Every compound the player comes to hold is kept, however many there are.", held == GRID_CELLS, Measure.of("distinct compounds kept", GRID_CELLS), Measure.of("still held with their extract", held));
}

enum uint QUEUED_BATCHES = 27;

void flatQueue(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = named("base:birch-wood");
    Item planks = named("base:wood-planks");
    uint yield = recipes()[recipeNamed(PLANKS_RECIPE)].yield;
    world.game.inventory.gain(Stack(wood, QUEUED_BATCHES));
    uint queued = 0;
    while (queued < QUEUED_BATCHES && world.game.craft(recipeNamed(PLANKS_RECIPE))) {
        queued += 1;
    }
    world.claim(Topic.crafting, "Queuing a craft takes its ingredients out of the inventory at once.", queued == QUEUED_BATCHES && world.game.inventory.countOf(wood) == 0, Measure.of("batches queued", queued), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    world.claim(Topic.crafting, "A craft whose ingredients are missing is not queued.", !world.game.craft(recipeNamed(PLANKS_RECIPE)) && world.game.crafts.length == QUEUED_BATCHES, Measure.of("crafts queued", world.game.crafts.length));
    world.wait(QUEUED_BATCHES * secondsOf(PLANKS_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "The crafting queue has no size: every batch queued is made.", world.game.crafts.length == 0 && world.game.inventory.countOf(planks) == QUEUED_BATCHES * yield, Measure.of("batches queued", QUEUED_BATCHES), Measure.of("planks made", world.game.inventory.countOf(planks)), Measure.of("predicted", QUEUED_BATCHES * yield));
}

void flatSeveral(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = named("base:birch-wood");
    world.game.inventory.gain(Stack(wood, QUEUED_BATCHES));
    UiAction make = {kind: UiKind.craft, index: recipeNamed(PLANKS_RECIPE)};
    world.game.apply(make, Click.secondary);
    world.claim(Topic.crafting, "A secondary click on a recipe queues three of it.", world.game.crafts.length == FEW_CRAFTS && world.game.inventory.countOf(wood) == QUEUED_BATCHES - FEW_CRAFTS, Measure.of("crafts queued", world.game.crafts.length), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    world.game.apply(make, Click.quick);
    world.claim(Topic.crafting, "A quick click on a recipe queues as many of it as the inventory can pay for.", world.game.crafts.length == QUEUED_BATCHES && world.game.inventory.countOf(wood) == 0, Measure.of("wood held at first", QUEUED_BATCHES), Measure.of("crafts queued", world.game.crafts.length), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    Time asked = world.time();
    world.game.apply(make, Click.quick);
    world.claim(Topic.crafting, "Asking for more of a recipe when none can be paid for queues nothing and says what is missing.", world.game.crafts.length == QUEUED_BATCHES && notedSince(world, NoteKind.missingIngredients, asked), Measure.of("crafts queued", world.game.crafts.length));
}

uint routeIndexOf(Route route) {
    uint index = 0;
    while (doseRoutes()[index].route != route) {
        index += 1;
    }
    return index;
}

void flatPlace(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    bool placed = world.placeBlock();
    world.claim(Topic.blocks, "A block cannot be placed where the body stands.", !placed);
    world.wait(0.5);
    walk.checkStanding(world, "after the refused placement");
    world.look(degrees(0), degrees(AHEAD_DEGREES - walk.STRAIGHT_DOWN_DEGREES));
    placed = world.placeBlock();
    world.check(placed, "placing a block ahead succeeds");
    world.wait(0.5);
    walk.checkStanding(world, "after placing ahead");
}

enum double STEP_WALK_SECONDS = 3;
enum float CLIMB_SPEED_TOLERANCE = 1.5f;

void flatStair(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before building");
    walk.buildStep(world);
    float standing = world.altitude().value;
    Motion motion;
    walk.trackMotion(world, &motion);
    double deadline = world.time().value + STEP_WALK_SECONDS;
    world.hold(Key.forward);
    bool onStep = walk.probeOnStep(world, standing);
    while (!world.isFailed && world.time().value < deadline && !onStep) {
        world.step();
        onStep = walk.probeOnStep(world, standing);
    }
    world.release(Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.claim(Topic.movement, "The body walks up a step one block high without leaving the ground.", motion.offGround == 0, Measure.of("steps spent off the ground", motion.offGround));
    walk.checkOnStep(world, standing, "after walking onto the step");
}

struct Stepover {
    Motion motion;
    float fastest = 0;
    float traveled = 0;
}

void stepoverHook(ref Script world, void* context) {
    Stepover* over = cast(Stepover*) context;
    over.fastest = higherOf(over.fastest, (world.traveled().value - over.traveled) / world.timestep.value);
    over.traveled = world.traveled().value;
    walk.observe(world, over.motion);
}

void flatStepover(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.buildStep(world);
    float standing = world.altitude().value;
    Stepover over = Stepover(walk.motionFrom(world), 0, world.traveled().value);
    world.onStep(StepHook(&stepoverHook, &over));
    double deadline = world.time().value + STEP_WALK_SECONDS;
    world.hold(Key.forward);
    bool onStep = walk.probeOnStep(world, standing);
    while (!world.isFailed && world.time().value < deadline && !onStep) {
        world.step();
        onStep = walk.probeOnStep(world, standing);
    }
    world.release(Key.forward);
    world.onStep(StepHook.init);
    onStep = walk.probeOnStep(world, standing);
    world.claim(Topic.movement, "Walking into a one-block step climbs it without leaving the ground, and no step carries the body faster than the stated multiple of walking speed.", onStep && over.motion.offGround == 0 && over.fastest <= walk.SPEED * CLIMB_SPEED_TOLERANCE, Measure.of("on the step", onStep), Measure.of("steps off the ground", over.motion.offGround), Measure.of("fastest while stepping up", over.fastest), Measure.of("walking speed", walk.SPEED), Measure.of("most allowed, times walking speed", CLIMB_SPEED_TOLERANCE));
}

enum float DROP_HEIGHT = 0.3f;
enum Time DROP_STEP = Time(2.0f);
enum double TIMESTEP_WALK_SECONDS = 2;
enum Time LONG_STEP = Time(0.5f);
enum double TIMESTEP_CLIMB_SECONDS = 4;
enum Time CLIMB_STEP = Time(0.25f);
enum double STOP_SECONDS = 0.5;
enum float WALK_TOLERANCE = 0.001f;

float walkFromRest(ref Script world, Time dt) {
    float start = world.traveled().value;
    world.hold(Key.forward);
    world.wait(TIMESTEP_WALK_SECONDS, dt);
    world.release(Key.forward);
    float walked = world.traveled().value - start;
    world.wait(STOP_SECONDS);
    return walked;
}

void flatTimestep(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before the drop");
    world.mode(MovementMode.fly);
    world.press(DROP_HEIGHT / walk.FLY_SPEED, Key.up);
    world.step();
    world.mode(MovementMode.walk);
    world.step(DROP_STEP);
    walk.checkStanding(world, "after one 2.0 s step falling 0.30");
    float inShortSteps = walkFromRest(world, world.timestep);
    float inLongSteps = walkFromRest(world, LONG_STEP);
    world.claim(Topic.movement, "Walking covers the same distance whether time advances in long steps or in short ones.", fabs(inLongSteps - inShortSteps) <= WALK_TOLERANCE, Measure.of("walked in long steps", inLongSteps), Measure.of("long step (seconds)", LONG_STEP.value), Measure.of("walked in short steps", inShortSteps), Measure.of("short step (seconds)", world.timestep.value));
    walk.checkStanding(world, "after walking in long steps");
    walk.buildStep(world);
    float standing = world.altitude().value;
    walk.climbForward(world, TIMESTEP_CLIMB_SECONDS, CLIMB_STEP, ClimbGoal.ontoStep, standing);
    world.wait(walk.SETTLE_SECONDS);
    walk.checkOnStep(world, standing, "after jumping onto the step in 0.25 s steps");
}

immutable int[4] HEADINGS = [0, 90, 180, 270];
immutable float[4] AXIS_HEIGHTS = [0.25f, 1.0f, 2.0f, 3.0f];
enum double LEG_SECONDS = 3;
enum float LEAST_WALKED_FRACTION = 0.95f;

void flatWalk(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "after landing");
    Motion motion;
    walk.trackMotion(world, &motion);
    foreach (heading; HEADINGS) {
        float start = world.traveled().value;
        world.press(LEG_SECONDS, Key.forward);
        world.wait(0.5);
        float walked = world.traveled().value - start;
        float free = walk.SPEED * LEG_SECONDS;
        world.claim(Topic.movement, "On level ground the body walks at its walk speed whichever way it faces.", walked >= LEAST_WALKED_FRACTION * free, Measure.of("heading (degrees)", heading), Measure.of("walked", walked), Measure.of("expected", free), Measure.of("walk speed setting", world.game.character.walkSpeed.value));
        walk.checkStanding(world, "after a heading");
        world.turn(degrees(90), degrees(0), 0.5);
    }
    world.press(LEG_SECONDS, Key.forward, Key.up);
    world.wait(1);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    walk.checkStanding(world, "after hopping");
}

enum uint WALL_BLOCKS = 2;
enum double WALL_APPROACH_SECONDS = 0.3;
enum double WALL_PUSH_SECONDS = 2.5;
enum float CONTACT_SPEED_FRACTION = 0.8f;
enum float MOST_CLIMB = 0.0025f;
enum float VERTICAL_SPEED_TOLERANCE = 0.005f;

void flatWall(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before building");
    walk.buildWall(world, WALL_BLOCKS);
    world.wait(2);
    walk.checkStanding(world, "back on the floor");
    float standing = world.altitude().value;
    Motion motion;
    walk.trackMotion(world, &motion);
    float start = world.traveled().value;
    world.hold(Key.forward);
    world.wait(WALL_APPROACH_SECONDS + WALL_PUSH_SECONDS);
    world.release(Key.forward);
    world.onStep(StepHook.init);
    float walked = world.traveled().value - start;
    float free = walk.SPEED * (WALL_APPROACH_SECONDS + WALL_PUSH_SECONDS);
    world.check(walked <= CONTACT_SPEED_FRACTION * free, "walked %.4f of a free %.4f, so the wall was not reached", walked, free);
    world.claim(Topic.movement, "The body cannot walk up a wall two blocks high.", motion.highest - standing <= MOST_CLIMB, Measure.of("climbed", motion.highest - standing));
    world.check(motion.rise <= VERTICAL_SPEED_TOLERANCE, "vertical speed reached %.4f against the wall", motion.rise);
    world.check(motion.offGround == 0, "left the ground on %u steps walking into the wall", motion.offGround);
    walk.checkSpeedLimit(world, motion);
    walk.checkStanding(world, "against the wall");
}

enum double DRIFT_CLIMB_SECONDS = 2;
enum uint DRIFT_LEGS = 6;
enum float DRIFT_LEG_DISTANCE = 1.0f;
enum Length DRIFT_RADIUS = Length(2.0f);
enum float MOST_DRIFT = 1e-3f;

void liveDrift(ref Script world) {
    world.live();
    world.mode(MovementMode.fly);
    world.press(DRIFT_CLIMB_SECONDS, Key.up);
    foreach (leg; 0 .. DRIFT_LEGS) {
        world.press(DRIFT_LEG_DISTANCE / walk.FLY_SPEED, Key.forward);
        float drift = world.probeFrameDrift(DRIFT_RADIUS).value;
        world.claim(Topic.world, "However far the player flies, cells are drawn where they are.", drift < MOST_DRIFT, Measure.of("flown", (leg + 1) * DRIFT_LEG_DISTANCE), Measure.of("largest offset", drift));
    }
}

enum uint BENCH_SLOT = 7;
enum Time RIPENING_TIMESTEP = Time(0.1f);
enum Heft GROUND_BRED = Heft(10);
enum Heft MONU_BRED = Heft(20);
enum Heft NEAR_MONU_BRED = Heft(19);
enum Heft HEAVY_CABIN_BRED = Heft(18);
enum double FIT_LANDING_SECONDS = 3;
immutable string[4] FIT_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

uint grownYield(ref Script world, Item crop, Heft bred) {
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack.ofLiving(crop, 1, genes, bred);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "could not plant on the Monu");
    world.wait(GROWN_SECONDS.value / paceAt(world.game, world.game.characterState.position) + 1, RIPENING_TIMESTEP);
    world.check(world.breakBlock(), "could not harvest on the Monu");
    uint gathered = world.game.inventory.countOf(crop);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    return gathered;
}

void plantWeight(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
        world.game.placeAt(walker.at, Length(MOON_SOUNDING_HIGH * world.game.blockLength().value));
        world.mode(MovementMode.walk);
        world.wait(FIT_LANDING_SECONDS);
        float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        string best = FIT_CROPS[0];
        foreach (crop; FIT_CROPS) {
            if (expressionIn(materialNamed(crop), world.game.world.graph.stateAt(slot).climate.climate()) > expressionIn(materialNamed(best), world.game.world.graph.stateAt(slot).climate.climate())) {
                best = crop;
            }
        }
        uint fitted = grownYield(world, named(best), MONU_BRED);
        uint near = grownYield(world, named(best), NEAR_MONU_BRED);
        uint off = grownYield(world, named(best), HEAVY_CABIN_BRED);
        uint keptWeight = 0;
        foreach (ref stack; world.game.inventory.slots) {
            if (!stack.isEmpty && stack.bred == HEAVY_CABIN_BRED) {
                keptWeight += stack.count;
            }
        }
        world.link(Topic.gravity, Topic.plants, "A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.", Heft.of(weight) == MONU_BRED && fitted > 1 && near == fitted && off == 1 && keptWeight == 1, Measure.of("weight where planted", weight), Measure.of("bred for 2.0", fitted), Measure.of("bred for 1.9", near), Measure.of("bred for 1.8", off));
    }
}

enum float OFF_WEIGHT = 0.2f;

void plantOchreWeight(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
        world.game.placeAt(walker.at, Length(MOON_SOUNDING_HIGH * world.game.blockLength().value));
        world.mode(MovementMode.walk);
        world.wait(FIT_LANDING_SECONDS);
        float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        string best = FIT_CROPS[0];
        foreach (crop; FIT_CROPS) {
            if (expressionIn(materialNamed(crop), world.game.world.graph.stateAt(slot).climate.climate()) > expressionIn(materialNamed(best), world.game.world.graph.stateAt(slot).climate.climate())) {
                best = crop;
            }
        }
        uint fitted = grownYield(world, named(best), Heft.of(weight));
        uint off = grownYield(world, named(best), Heft.of(weight + OFF_WEIGHT));
        world.link(Topic.gravity, Topic.plants, "On an Ochre too a strain yields extra only where it was bred for the weight: bred for the Ochre's own weight it gives more than itself, and bred for two tenths more it gives back only itself.", world.isOnGround() && fitted > 1 && off == 1, Measure.of("weight where planted", weight), Measure.of("bred for that weight", fitted), Measure.of("bred for two tenths more", off));
    }
}

void geneBreedSplice(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage first = Lineage([11, 12, 13, 14]);
    Lineage second = Lineage([21, 22, 23, 24]);
    Stack mother = Stack.ofLiving(named("base:flower"), 2, first, GROUND_BRED);
    Stack father = Stack.ofLiving(named("base:flower"), 1, second, GROUND_BRED);
    Stack both = mother;
    Stack poured = father;
    poured.pourInto(both);
    world.game.inventory.slots[HOTBAR_SLOTS] = both;
    world.material(BENCH_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "pharmacology:bench"), "could not place the bench");
    world.interact();
    world.check(world.game.screen == Screen.machine && world.game.machineScreen == benchScreen, "right clicking the bench did not open it");
    world.check(world.game.chosen[0] == MaybeIndex!uint.of(HOTBAR_SLOTS * MOST_STRAINS) && world.game.chosen[1] == MaybeIndex!uint.of(HOTBAR_SLOTS * MOST_STRAINS + 1), "opening the bench did not mark the two strains of the bundle");
    uint flowers = world.game.inventory.countOf(named("base:flower"));
    world.check(world.cross(), "could not cross the flowers");
    world.check(world.game.inventory.countOfKind(mother) == 1 && world.game.inventory.countOfKind(father) == 1 && world.game.inventory.countOf(named("base:flower")) == flowers, "crossing did not turn one of the first flower into the cross: %u first, %u second, %u flowers from %u", world.game.inventory.countOfKind(mother), world.game.inventory.countOfKind(father), world.game.inventory.countOf(named("base:flower")), flowers);
    Maybe!Lineage bred = Maybe!Lineage.init;
    foreach (ref stack; world.game.inventory.slots) {
        foreach (ref run; stack.strains[0 .. stack.strainCount]) {
            if (stack.item == mother.item && run.genes.seeds != first.seeds && run.genes.seeds != second.seeds) {
                bred = Maybe!Lineage.of(run.genes);
            }
        }
    }
    world.check(bred.exists, "the cross is not in the inventory");
    if (!world.isFailed) {
        Lineage child = bred.value;
        uint inherited = 0;
        foreach (index; 0 .. LINEAGE_SEEDS) {
            if (child.seeds[index] == first.seeds[index] || child.seeds[index] == second.seeds[index]) {
                inherited += 1;
            }
        }
        world.claim(Topic.breeding, "A cross takes each of its genes from one of its two parents, apart from the occasional mutation.", inherited >= LINEAGE_SEEDS - 1, Measure.of("genes taken from a parent", inherited), Measure.of("genes in all", LINEAGE_SEEDS));
        uint genes = world.game.organism.genome.count;
        world.link(Topic.breeding, Topic.body, "Splicing uses up the plant and adds one gene to the player's genome.", world.splice() && world.game.organism.genome.count == genes + 1 && world.game.inventory.countOfKind(mother) == 0, Measure.of("genes before", genes), Measure.of("genes after", world.game.organism.genome.count));
    }
}

void geneGrow(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 1, genes, GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.inventory.slots[0].isEmpty, "planting did not use the flower");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.growth == Ripeness.growing && world.game.pharma.living.product == productOf(materialNamed("base:flower"), genes), "aiming at the planted flower does not read it as a growing plant with its genes");
    world.wait(GROWN_SECONDS.value + 1);
    world.claim(Topic.plants, "A planted plant reads as growing at first, and as ripe once its growing time has passed.", world.game.pharma.living.growth == Ripeness.ripe, Measure.of("growing time (seconds)", GROWN_SECONDS.value));
}

enum double QUICKENING_REDOSE = 15;
enum uint QUICKENING_PASSES = 6;
enum float QUICKENING_AFFINITY_WEIGHT = 0.1f;

Molecule quickeningMolecule(ref const Organism body, size_t receptor) {
    Array!HalfPocket halves;
    foreach (ref gene; body.genome.slice()) {
        if (gene.kind == GeneKind.receptorHalf) {
            halves.append(halfOf(gene));
        }
    }
    const(Receptor)* turned = &body.receptors.ptr[receptor];
    HalfPocket[2] targets = [halves.ptr[turned.firstHalf], halves.ptr[turned.secondHalf]];
    halves.release();
    Molecule key = keyFor(turned.pocket, PocketKind.brake, targets[]);
    float best = turningOf(turned.pocket, key);
    foreach (pass; 0 .. QUICKENING_PASSES) {
        foreach (cell; 0 .. GRID_CELLS) {
            foreach (choice; 0 .. KEY_CHOICES) {
                Molecule tried = key.withFragment(cell, keyChoice(choice));
                float turning = turningOf(turned.pocket, tried);
                if (turning > best) {
                    best = turning;
                    key = tried;
                }
            }
        }
    }
    return key;
}

float turningOf(ref const Pocket pocket, Molecule molecule) {
    Binding binding = bindingOf(pocket, molecule);
    float efficacy = 0;
    foreach (transducer; binding.efficacy) {
        efficacy += transducer.value;
    }
    return efficacy - QUICKENING_AFFINITY_WEIGHT * binding.affinity.value;
}

void geneQuickened(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Organism* body = &organism(world.game);
    size_t receptor = 0;
    while (receptor < body.receptors.length && !catalystDrives.ptr[0].isOn(body.receptors.ptr[receptor])) {
        receptor += 1;
    }
    world.check(catalystDrives.length > 0 && receptor < body.receptors.length, "no receptor of the body drives what it breathes out");
    if (!world.isFailed) {
        Molecule quickening = quickeningMolecule(*body, receptor);
        Lineage genes = Lineage([31, 32, 33, 34]);
        world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 1, genes, GROUND_BRED);
        world.material(1);
        world.look(degrees(0), degrees(AHEAD_DEGREES));
        world.check(world.placeBlock(), "planting did not use the flower");
        world.step();
        Array!Planted found;
        PlantedGatherer gatherer = PlantedGatherer(&found, world.game.blockLength().value);
        visitCells(world.game.world.graph, world.game.characterState.position, Length(exhaledReach() * gatherer.block), gatherer);
        world.check(found.length == 1, "%zu planted plants lie within the reach of the body's breath, not the one flower", found.length);
        if (!world.isFailed) {
            Planted planted = found.ptr[0];
            float pressure = airAt(world.game, blockPosition(world.game, planted.chunk, planted.cell)).pressure;
            float pace = growthPaceAt(world.game, planted.chunk, planted.cell);
            Quickened felt;
            double waited = 0;
            double sinceDose = QUICKENING_REDOSE;
            float breathed = 0;
            float response = 0;
            while (!world.isFailed && world.game.pharma.living.growth == Ripeness.growing && waited < GROWN_SECONDS.value) {
                if (sinceDose >= QUICKENING_REDOSE) {
                    organism(world.game).dose(Dose(quickening, DOSE_SIZE, Route.injected));
                    sinceDose = 0;
                }
                double left = world.game.pharma.living.left.value;
                float before = exhaledFrom(world.game, planted.blocksAway);
                world.wait(1);
                waited += 1;
                sinceDose += 1;
                float after = exhaledFrom(world.game, planted.blocksAway);
                if (before > 0 && world.game.pharma.living.growth == Ripeness.growing) {
                    double grown = left - world.game.pharma.living.left.value;
                    felt.seconds += 1;
                    felt.grown += grown;
                    felt.predicted += 1 + pressure * (before + after) / 2 / pace;
                    felt.fastest = higherOf(felt.fastest, grown);
                }
                breathed = higherOf(breathed, exhaledFrom(world.game, 0));
                response = higherOf(response, organism(world.game).activity.ptr[receptor].value);
            }
            double ratio = felt.grown / felt.predicted;
            world.link(Topic.body, Topic.plants, "A body whose a-d receptor is turned breathes out catalysis, and a plant planted beside it grows several times as fast while the drug is felt, as fast as the catalysis breathed out at it predicts, and back at the plain air's pace once it wears off: it ripens sooner than the plain air would let it.", world.game.pharma.living.growth == Ripeness.ripe && waited < GROWN_SECONDS.value && felt.seconds > 0 && fabs(ratio - 1) < QUICKENED_AGREES && felt.fastest > SEVERAL_TIMES, Measure.of("blocks from the body", planted.blocksAway), Measure.of("seconds the drug was felt", felt.seconds), Measure.of("growth per second while felt, against the plain air's", felt.grown / felt.seconds), Measure.of("predicted from the catalysis breathed out", felt.predicted / felt.seconds), Measure.of("fastest second", felt.fastest), Measure.of("seconds to ripen beside the dosed body", waited), Measure.of("seconds in the plain air alone", GROWN_SECONDS.value), Measure.of("most catalysis breathed out", breathed), Measure.of("most response of the receptor", response));
        }
        found.release();
    }
}

enum float QUICKENED_AGREES = 0.05f;
enum double SEVERAL_TIMES = 3;

struct Quickened {
    double seconds = 0;
    double grown = 0;
    double predicted = 0;
    double fastest = 0;
}

enum float PACE_HEIGHT_STEP = 0.01f;
enum float PACE_LOWEST = -3;
enum float PACE_HIGHEST = 3;
enum float PACE_LEAST_STEP_SHARE = 0.05f;

void plantPaceSmooth(ref Script world) {
    ubyte monu = dressNamed("ship:monu-ground").value;
    float largestStep = 0;
    float largestJump = 0;
    uint unreal = 0;
    float before = paceOver(monu, PACE_LOWEST);
    float steppedBefore = paceOf(airOver(monu, PACE_LOWEST));
    for (float edges = PACE_LOWEST + PACE_HEIGHT_STEP; edges < PACE_HIGHEST; edges += PACE_HEIGHT_STEP) {
        float pace = paceOver(monu, edges);
        float stepped = paceOf(airOver(monu, edges));
        if (!(pace > 0) || isNan(pace) || pace == float.infinity) {
            unreal += 1;
        }
        largestStep = higherOf(largestStep, fabsf(pace - before));
        largestJump = higherOf(largestJump, fabsf(stepped - steppedBefore));
        before = pace;
        steppedBefore = stepped;
    }
    world.claim(Topic.plants, "On Monu the pace of growth changes smoothly with height: between neighbouring heights a hundredth of an edge apart it moves by a small share of the step one air layer takes from the next.", unreal == 0 && largestJump > 0 && largestStep < PACE_LEAST_STEP_SHARE * largestJump, Measure.of("heights with no real pace", unreal), Measure.of("largest change between neighbouring heights", largestStep), Measure.of("largest step between the layers' own air", largestJump));
}

void lightOpenSky(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.step();
    claimDaylit(world, "A body standing on open flat ground is in daylight: the probes around its eye see the sky above and the lit ground below, and its eye sees with no gain whichever way it looks.");
}

enum float DAYLIGHT_TOLERANCE = 0.1f;

void lightDaylight(ref Script world) {
    import client.airlight : AirTables, AirUniforms, LitAirs, skyAt;
    world.defaultWorld();
    world.wait(SPAWN_SETTLE_SECONDS);
    Position at = world.game.world.cameraPosition;
    Vec4!float eye = (at.local * Point!float.origin()).v;
    LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    float daylight = skyAt(lit, airs, eye.as!double(), 0);
    world.claim(Topic.world, "Under the open sky of Worlds' wild ground, a face turned up receives the light at which a surface shows its own colour, so the eye needs no gain by day.", fabsf(daylight - 1) < DAYLIGHT_TOLERANCE, Measure.of("light on a face turned up, against a surface's own colour", daylight));
}

enum float OWN_AIR_TOLERANCE = 0.08f;

void settledIn(string name)(ref Script world) {
    world.structure(name);
    world.wait(SPAWN_SETTLE_SECONDS);
}

void onOchre(ref Script world) {
    import app.scripts.views : moonView;
    moonView!0(world);
}

void onMonu(ref Script world) {
    import app.scripts.views : moonView;
    moonView!2(world);
}

void onToxicMoon(ref Script world) {
    import app.scripts.views : toxicView;
    toxicView(world);
}

void lightOwnAir(alias place, string where)(ref Script world) {
    import client.airlight : AirTables, AirUniforms, LitAirs, skyAt;
    place(world);
    if (!world.isFailed) {
        Position at = world.game.world.cameraPosition;
        Vec4!float eye = (at.local * Point!float.origin()).v;
        LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
        AirTables tables;
        AirUniforms airs = airUniformsOf(tables, lit);
        float daylight = skyAt(lit, airs, eye.as!double(), 0);
        EyeReading reading = eyeReadingOf(world);
        world.claim(Topic.world, "Under the open sky of " ~ where ~ ", the glowing air its ground puts up gives a face turned up the light at which a surface shows its own colour.", fabsf(daylight - 1) < OWN_AIR_TOLERANCE,Measure.of("light on a face turned up, against a surface's own colour", daylight), Measure.of("light the eye reads from its probes", reading.light), Measure.of("eye's gain", reading.gain), Measure.of("glowing airs lighting the eye", lit.count));
    }
}

struct EyeReading {
    float open = 0;
    float light = 0;
    float gain = 0;
    float colourful = 0;
}

EyeReading eyeReadingOf(ref Script world) {
    import client.airlight : AirUniforms, colourfulAt, eyeGain, lightAtEye, upShare;
    Position at = world.game.world.cameraPosition;
    world.game.generateWithin(at, Length(SKY_PROBE_GENERATED));
    LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    Mesher mesher;
    mesher.setup(world.game.world.graph.layout.dimension);
    Maybe!float open = upShare(world.game.world, at, mesher);
    mesher.release();
    EyeReading made;
    if (open.exists) {
        Vec4!double eye = (at.local * Point!float.origin()).v.as!double();
        made.open = open.value;
        made.light = lightAtEye(lit, airs, eye, made.open);
        made.gain = eyeGain(made.light, world.game.world.view.mostGain);
        made.colourful = colourfulAt(made.gain, world.game.world.view.mostGain);
    }
    return made;
}

struct EyeSweep {
    EyeReading least;
    EyeReading most;
}

enum uint SWEEP_PITCHES = 5;
enum uint SWEEP_TURNS = 8;
enum double SWEEP_PITCH_STEP = 45;
enum double SWEEP_TURN_STEP = 45;
enum double SWEEP_UP = -180;

EyeSweep eyeSweepOf(ref Script world) {
    EyeSweep made;
    made.least.light = float.infinity;
    world.look(degrees(0), degrees(SWEEP_UP));
    foreach (pitch; 0 .. SWEEP_PITCHES) {
        foreach (turn; 0 .. SWEEP_TURNS) {
            world.step();
            EyeReading here = eyeReadingOf(world);
            if (here.light < made.least.light) {
                made.least = here;
            }
            if (here.light > made.most.light) {
                made.most = here;
            }
            world.look(degrees(SWEEP_TURN_STEP), degrees(0));
        }
        world.look(degrees(0), degrees(SWEEP_PITCH_STEP));
    }
    return made;
}

void claimDaylit(ref Script world, string law) {
    import common.perception : DAYLIGHT_LEVEL;
    EyeSweep eye = eyeSweepOf(world);
    world.claim(Topic.world, law, eye.least.gain == 1, Measure.of("views looked", SWEEP_PITCHES * SWEEP_TURNS), Measure.of("least light at the eye", eye.least.light), Measure.of("sky share around the eye there", eye.least.open), Measure.of("most light at the eye", eye.most.light), Measure.of("daylight level", DAYLIGHT_LEVEL), Measure.of("eye's gain in the darkest view", eye.least.gain));
}

enum float EYE_OPENED_SHARE = 0.02f;

void claimDark(ref Script world, string law) {
    import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR;
    EyeSweep eye = eyeSweepOf(world);
    float most = world.game.world.view.mostGain;
    world.claim(Topic.world, law, eye.most.gain >= (1 - EYE_OPENED_SHARE) * most, Measure.of("views looked", SWEEP_PITCHES * SWEEP_TURNS), Measure.of("light floor", LIGHT_FLOOR), Measure.of("eye's most gain", most), Measure.of("most light at the eye", eye.most.light), Measure.of("sky share around the eye there", eye.most.open), Measure.of("least light at the eye", eye.least.light), Measure.of("daylight level", DAYLIGHT_LEVEL), Measure.of("eye's gain in the brightest view", eye.most.gain), Measure.of("in the darkest", eye.least.gain), Measure.of("colour kept in the brightest view", eye.most.colourful), Measure.of("in the darkest", eye.least.colourful));
}

void lightEyeSpawn(ref Script world) {
    world.defaultWorld();
    world.wait(SPAWN_SETTLE_SECONDS);
    claimDaylit(world, "Standing where Worlds starts, under a great tree's crown at the edge of open grass, the eye is in daylight whichever way it looks: it sees with no gain, so every face shows its own colour times its light.");
}

enum string CROWN_LEAVES = "base:oak-leaves";
enum uint CROWN_RINGS = 4;
enum float UNDER_CROWN = 0.13f;

void lightEyeTree(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position leaves = walk.ensureNearest(world, world.game.characterState.position, materialNamed(CROWN_LEAVES), CROWN_RINGS);
    world.check(leaves.exists, "no oak leaves lie within %u hops of spawn", CROWN_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(leaves.value, Length(-UNDER_CROWN));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        claimDaylit(world, "Under the crown of the oak nearest Worlds' start, a body let down from just under its leaves stands in daylight: its eye sees with no gain whichever way it looks.");
    }
}

void lightEyeValley(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!(walk.Valley) valley = walk.ensureValley(world);
    world.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", walk.VALLEY_GROUNDS);
    if (!world.isFailed) {
        walk.standInValley(world, valley.value);
        claimDaylit(world, "On the deepest valley floor among the grounds around Worlds' start, the eye is in daylight: it sees with no gain whichever way it looks.");
    }
}

void lightEyeCity(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    claimDaylit(world, "In the city's street where it starts, between its tall buildings, the eye is in daylight: it sees with no gain whichever way it looks.");
}

void lightEyeCave(ref Script world) {
    import app.scripts.views : underCave;
    underCave!(UNDER_CAVE_DEPTH)(world);
    if (!world.isFailed) {
        claimDark(world, "In a cave two and a half units under Worlds' start, on its grass floor, only the light floor reaches the eye: whichever way it looks the eye is fully open, its gain within 2% of its most.");
    }
}

enum float UNDER_CAVE_DEPTH = 2.5f;
enum float UNDER_GROUND_DEPTH = 3.5f;

void lightEyeUnder(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    world.press(UNDER_GROUND_DEPTH / walk.NOCLIP_SPEED, Key.down);
    claimDark(world, "Three and a half units under Worlds' start, under the ground, only the light floor reaches the eye: whichever way it looks the eye is fully open, its gain within 2% of its most.");
}

void lightEyeCaveBottom(ref Script world) {
    caveBottom(world);
    if (!world.isFailed) {
        claimDark(world, "At the bottom of the caves structure's route, deep in the cave, only the light floor reaches the eye: whichever way it looks the eye is fully open, its gain within 2% of its most.");
    }
}

void lightEyeHollow(ref Script world) {
    world.structure("hollow");
    claimDark(world, "At the centre of the hollow, whose look names no glowing air, only the light floor reaches the eye: whichever way it looks the eye is fully open, its gain within 2% of its most.");
}

void lightHazeUnder(ref Script world) {
    import client.airlight : AirUniforms, LUMA, shadeHaze, upShare;
    import common.color : srgbToLinear;
    import common.look : Color, Look;
    import common.perception : LIGHT_FLOOR;
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    world.press(UNDER_GROUND_DEPTH / walk.NOCLIP_SPEED, Key.down);
    world.game.world.settleFogColor();
    Position at = world.game.world.cameraPosition;
    world.game.generateWithin(at, Length(SKY_PROBE_GENERATED));
    LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    Mesher mesher;
    mesher.setup(world.game.world.graph.layout.dimension);
    Maybe!float open = upShare(world.game.world, at, mesher);
    mesher.release();
    world.check(open.exists, "the eye's chunk under the ground is neither generated nor predicted empty");
    if (open.exists) {
        shadeHaze(airs, open.value, world.game.world.fogColor);
        const(Look)* look = world.game.world.lookAtCamera();
        float[3] medium = [srgbToLinear(look.fog.red), srgbToLinear(look.fog.green), srgbToLinear(look.fog.blue)];
        uint off = 0;
        foreach (part; 0 .. 3) {
            if (airs.haze[part] != LIGHT_FLOOR * medium[part]) {
                off += 1;
            }
        }
        float luminance = LUMA[0] * airs.haze[0] + LUMA[1] * airs.haze[1] + LUMA[2] * airs.haze[2];
        world.claim(Topic.world, "Under the ground, where no glowing air reaches the eye, the medium is lit by the light floor alone: its own light, which distant things fade into, is the light floor times the colour the place's look gives its air.", open.value == 0 && off == 0 && luminance > 0, Measure.of("sky share around the eye", open.value), Measure.of("light floor", LIGHT_FLOOR), Measure.of("look's air colour, linear red", medium[0]), Measure.of("green", medium[1]), Measure.of("blue", medium[2]), Measure.of("medium's light, luminance", luminance), Measure.of("channels off the floor times the colour", off));
    }
}

enum uint EYE_CURVE_STEPS = 4000;
enum float EYE_CURVE_BRIGHTEST = 4;
enum float EYE_CURVE_ROUNDING = 1e-6f;

void lightEyeCurve(ref Script world) {
    import client.airlight : eyeGain;
    import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR;
    import core.stdc.math : expf, logf;
    world.defaultWorld();
    float most = world.game.world.view.mostGain;
    float low = logf(LIGHT_FLOOR);
    float span = (logf(EYE_CURVE_BRIGHTEST) - low) / EYE_CURVE_STEPS;
    uint daylitOff = 0;
    uint shadeOff = 0;
    uint dimmer = 0;
    float shownBefore = eyeGain(LIGHT_FLOOR, most) * LIGHT_FLOOR;
    foreach (step; 1 .. EYE_CURVE_STEPS + 1) {
        float light = expf(low + step * span);
        float gain = eyeGain(light, most);
        float shown = gain * light;
        if (light >= DAYLIGHT_LEVEL && gain != 1) {
            daylitOff += 1;
        }
        if (light < DAYLIGHT_LEVEL && gain != DAYLIGHT_LEVEL / light) {
            shadeOff += 1;
        }
        if (shown < shownBefore * (1 - EYE_CURVE_ROUNDING)) {
            dimmer += 1;
        }
        shownBefore = shown;
    }
    float atFloor = eyeGain(LIGHT_FLOOR, most);
    float atDaylight = eyeGain(DAYLIGHT_LEVEL, most);
    world.claim(Topic.world, "The eye's gain is exactly one at and above the daylight level and the daylight level over the light below it, down to the light floor, the darkest the world gets, where it is the eye's most gain: below the daylight level a surface shows as it would in the deepest daylight shade, and a surface never shows brighter in less light.", daylitOff == 0 && shadeOff == 0 && dimmer == 0 && fabsf(atFloor - most) <= EYE_CURVE_ROUNDING * most && atDaylight == 1, Measure.of("lights sampled from the floor up", EYE_CURVE_STEPS), Measure.of("light floor", LIGHT_FLOOR), Measure.of("daylight level", DAYLIGHT_LEVEL), Measure.of("most gain", most), Measure.of("gain at the light floor", atFloor), Measure.of("gain at the daylight level", atDaylight), Measure.of("a floor-lit surface's light times the gain", atFloor * LIGHT_FLOOR), Measure.of("lights at or over the daylight level with a gain other than one", daylitOff), Measure.of("lights under the daylight level with a gain other than the daylight level over the light", shadeOff), Measure.of("steps where more light showed a surface dimmer", dimmer));
}

enum float SKY_RAY_STEP = 0.5f;
enum float SKY_RAY_LIFT = 0.02f;
enum float SKY_RATIO_AGREES = 0.05f;
enum float SKY_PROBE_GENERATED = 3.2f;

struct SkySeen {
    float probe = 0;
    float table = 0;
    float open = 0;
    float seen = 0;
    float truth = 0;

    float game() const {
        return probe * table;
    }

    float perTrue() const {
        return probe / truth;
    }
}

struct FaceTruth {
    float open = 0;
    float seen = 0;
    float light = 0;
}

FaceTruth faceTruthAt(ref Script world, NodeId node, Vec4!double point, Vec4!double normal) {
    import client.airlight : LUMA, orthogonalTo, radianceAlong, shareAt;
    import client.meshing : albedoOf;
    LitAirs lit = litAirsIn(world.game.world, Position(node, Moved!float.identity()), Moved!double.identity());
    Vec4!double across = orthogonalTo(point, normal, Vec4!double.init);
    Vec4!double beside = orthogonalTo(point, normal, across);
    MaterialSet mask = occludingSet();
    double open = 0;
    double seen = 0;
    double albedos = 0;
    uint escaped = 0;
    uint struck = 0;
    uint buried = 0;
    foreach (ring; 0 .. TRUE_SKY_SIDE) {
        foreach (turn; 0 .. TRUE_SKY_SIDE) {
            double spread = sqrt((ring + 0.5) / TRUE_SKY_SIDE);
            double angle = 2 * PI * (turn + 0.5) / TRUE_SKY_SIDE;
            Vec4!double heading = normal * sqrt(1 - spread * spread) + across * (spread * cos(angle)) + beside * (spread * sin(angle));
            double light = 0;
            foreach (index, ref glowing; lit.airs[0 .. lit.count]) {
                double[3] radiance = radianceAlong(glowing, point, heading);
                light += shareAt(lit, index, point) * (LUMA[0] * radiance[0] + LUMA[1] * radiance[1] + LUMA[2] * radiance[2]);
            }
            open += light;
            Moved!double frame = frameAlong(point, heading);
            CastEnd end;
            Maybe!BlockSpot start = spotAt(world.game, positionAlong(world, node, frame, RAY_LEAD));
            if (start.exists && !isSeeThrough(spotMaterial(world, start.value))) {
                end.struck = Maybe!Material.of(spotMaterial(world, start.value));
            } else {
                end = castReference(world, node, frame, mask, Generating.done, RAY_REACH);
            }
            if (end.struck.exists) {
                struck += 1;
                albedos += albedoOf(end.struck.value);
            } else if (isBuriedEnd(world, positionAlong(world, node, frame, RAY_REACH))) {
                buried += 1;
            } else {
                seen += light;
                escaped += 1;
            }
        }
    }
    double rays = TRUE_SKY_SIDE * TRUE_SKY_SIDE;
    if (struck > 0) {
        albedos += buried * albedos / struck;
    }
    FaceTruth made;
    made.open = cast(float)(open / rays);
    made.seen = cast(float)(seen / rays);
    made.light = cast(float)(seen / open + albedos / rays * escaped / rays);
    return made;
}

Material spotMaterial(ref Script world, BlockSpot spot) {
    Graph* graph = &world.game.world.graph;
    return graph.chunks.at(ChunkSlot(graph.slotOf(spot.chunk.node).value, spot.chunk.corner)).voxels.at(spot.cell);
}

struct FeetCorner {
    ChunkSlot chunk;
    NodeId node;
    Vec3!int at;
    size_t axis;
    int sign;
}

Position feetOf(ref Script world) {
    Vec3!float up = world.game.characterState.up;
    return world.game.world.graph.ensureNormalized(Position(world.game.characterState.position.node, (world.game.characterState.position.local * Moved!float.shift(up.scaled(SKY_RAY_LIFT - walk.STANDING_ALTITUDE))).orthonormalized()));
}

Maybe!FeetCorner feetCornerOf(ref Script world, Position feet) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = world.game.characterState.up;
    world.game.generateWithin(feet, Length(SKY_PROBE_GENERATED));
    Position below = (*graph).ensureNormalized(Position(feet.node, (feet.local * Moved!float.shift(up.scaled(-2 * SKY_RAY_LIFT))).orthonormalized()));
    Maybe!BlockSpot air = spotAt(world.game, feet);
    Maybe!BlockSpot ground = spotAt(world.game, below);
    Maybe!FeetCorner made;
    if (air.exists && ground.exists && !isOccluding(spotMaterial(world, air.value))) {
        int dimension = graph.layout.dimension;
        Vec3!int open = Vec3!int(air.value.cell % dimension, air.value.cell / dimension % dimension, air.value.cell / (dimension * dimension));
        Vec3!int solid = Vec3!int(ground.value.cell % dimension, ground.value.cell / dimension % dimension, ground.value.cell / (dimension * dimension));
        size_t axis = 0;
        int sign = 0;
        foreach (each; 0 .. 3) {
            if (air.value.chunk == ground.value.chunk && open[each] != solid[each]) {
                axis = each;
                sign = open[each] - solid[each];
            } else if (air.value.chunk != ground.value.chunk && open[each] == 0) {
                axis = each;
                sign = 1;
            } else if (air.value.chunk != ground.value.chunk && open[each] == dimension - 1) {
                axis = each;
                sign = -1;
            }
        }
        Vec3!int corner = open;
        if (sign < 0) {
            corner[axis] += 1;
        }
        made = Maybe!FeetCorner.of(FeetCorner(ChunkSlot(graph.slotOf(air.value.chunk.node).value, air.value.chunk.corner), air.value.chunk.node, corner, axis, sign));
    }
    return made;
}

SkySeen skySeenAt(ref Script world) {
    import client.airlight : AirTables, AirUniforms, LitAirs, skyAt;
    import geometry.honeycomb : cornerToNode;
    Graph* graph = &world.game.world.graph;
    Position feet = feetOf(world);
    Vec4!float point = (feet.local * Point!float.origin()).v;
    LitAirs lit = litAirsIn(world.game.world, feet, Moved!double.identity());
    SkySeen made;
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    made.table = skyAt(lit, airs, point.as!double(), 0);
    Maybe!FeetCorner found = feetCornerOf(world, feet);
    if (found.exists) {
        int dimension = graph.layout.dimension;
        size_t axis = found.value.axis;
        int sign = found.value.sign;
        Vec3!int corner = found.value.at;
        ChunkSlot chunk = found.value.chunk;
        Mesher mesher;
        mesher.setup(graph.layout.dimension);
        mesher.mesh(*graph, chunk, Level.fine);
        Moved!double toNode = cornerToNode(chunk.corner).as!double();
        foreach (stepC; -1 .. 2) {
            foreach (stepB; -1 .. 2) {
                Vec3!int at = corner;
                at[(axis + 1) % 3] = clamped(corner[(axis + 1) % 3] + stepB, 0, dimension);
                at[(axis + 2) % 3] = clamped(corner[(axis + 2) % 3] + stepC, 0, dimension);
                made.probe += mesher.skyAt(*graph, chunk, at, axis, sign) / FEET_CORNERS;
                Vec4!double place = toNode * mesher.geometry.point(Vec3!double(at.x, at.y, at.z));
                Vec4!double normal = toNode * (mesher.geometry.plane(axis, at[axis]) * sign);
                FaceTruth truth = faceTruthAt(world, found.value.node, place, normal);
                made.open += truth.open / FEET_CORNERS;
                made.seen += truth.seen / FEET_CORNERS;
                made.truth += truth.light / FEET_CORNERS;
            }
        }
        mesher.release();
    }
    return made;
}

enum uint FEET_CORNERS = 9;

void lightValley(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    SkySeen plain = skySeenAt(world);
    Maybe!(walk.Valley) valley = walk.ensureValley(world);
    world.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", walk.VALLEY_GROUNDS);
    if (!world.isFailed) {
        walk.standInValley(world, valley.value);
        SkySeen low = skySeenAt(world);
        float apart = low.perTrue() / plain.perTrue() - 1;
        world.claim(Topic.world, "A valley floor is lit by the sky it sees as open ground is: the light on a face turned up, for each unit of the glowing air's light that reaches it, is the same within a twentieth on a valley floor among slopes and on the ground at Worlds' start among its trees, the light reaching it counted by 256 rays traced three units through the generated blocks from each of the nine face corners around the feet.", fabsf(apart) < SKY_RATIO_AGREES, Measure.of("valley floor under the plane", -valley.value.relief), Measure.of("slopes around it rise by", valley.value.depth), Measure.of("share of the air's light reaching the valley floor unblocked", low.seen / low.open), Measure.of("sky share the game stores there", low.probe), Measure.of("true", low.truth), Measure.of("sky's light on a face turned up there, unblocked", low.table), Measure.of("light on its face, against a surface's own colour", low.game()), Measure.of("share on open ground", plain.seen / plain.open), Measure.of("sky share the game stores there", plain.probe), Measure.of("true", plain.truth), Measure.of("light on its face", plain.game()), Measure.of("valley's light per light reaching it against open ground's, less one", apart));
    }
}

void lightCavesRim(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    float open = world.game.world.airRadius();
    landed!(cavesRim)(world);
    if (!world.isFailed) {
        float rim = world.game.world.airRadius();
        world.enterRoute(CAVES_DEEP_STOP);
        float cave = world.game.world.airRadius();
        world.claim(Topic.world, "Under the open sky at the rim of the caves world's sinkhole the air is as clear as on the open ground at Worlds' start, so the ground there shows its own colour; down the route in the caves under it the dark closes in.", rim == open && cave < open, Measure.of("air's reach on the ground at Worlds' start", open), Measure.of("at the sinkhole's rim", rim), Measure.of("in the caves, at the route's stop", cast(uint) CAVES_DEEP_STOP), Measure.of("air's reach there", cave));
    }
}

enum uint TRUE_SKY_SIDE = 16;
enum float TRUE_SKY_REACH = 3;
enum float EYE_LIGHT_AGREES = 0.05f;
enum float OPEN_LIGHT_AGREES = 0.08f;

struct SkyEnd {
    Maybe!Material struck;
    Position end;
}

SkyEnd skyEndFrom(ref Script world, Position from, Vec3!float toward) {
    import common.material : seeThrough, without;
    import common.raycast.graph : rayCast;
    import geometry.ray : Ray;
    Graph* graph = &world.game.world.graph;
    Ray ray = Ray(Point!float.origin(), Vec4!float([toward.x, toward.y, toward.z, 0]).toNormal());
    SkyEnd made = SkyEnd(Maybe!Material.init, from);
    float travelled = 0;
    while (!made.struck.exists && travelled < TRUE_SKY_REACH) {
        world.game.generateWithin(made.end, Length(SKY_RAY_STEP));
        Maybe!GraphCastHit hit = (*graph).rayCast(made.end, ray, tanhf(SKY_RAY_STEP), world.game.world.view.visible.without(seeThrough));
        if (hit.exists) {
            made.struck = Maybe!Material.of(world.game.world.materialAtHit(hit.value));
        } else {
            made.end = (*graph).ensureNormalized(Position(made.end.node, (made.end.local * Moved!float.shift(toward.scaled(SKY_RAY_STEP))).orthonormalized()));
            travelled += SKY_RAY_STEP;
        }
    }
    return made;
}

bool isBuriedEnd(ref Script world, Position end) {
    import common.worldgen.horospheres : GroundSurfaces, Grounds, ensureClimateHere, ensureGrounds;
    Graph* graph = &world.game.world.graph;
    uint slot = graph.slotOf(end.node).value;
    Point!float point = end.local * Point!float.origin();
    Grounds grounds = graph.view.ensureGrounds(slot);
    GroundSurfaces surfaces = GroundSurfaces.of(grounds);
    return surfaces.isUnder(surfaces.governingAt(point.v.as!double()), graph.view.ensureClimateHere(slot, point));
}

struct SkyTruth {
    float sky = 0;
    float seen = 0;
    float bounce = 0;
    float open = 0;
    float floor = 0;
    uint escaped;
    uint struck;
    uint buried;
    uint[ubyte.max + 1] hits;

    Material mostStruck() const {
        uint most = 0;
        foreach (id; 1 .. hits.length) {
            if (hits[id] > hits[most]) {
                most = cast(uint) id;
            }
        }
        return Material(cast(ubyte) most);
    }

    float light() const {
        return seen + bounce + floor;
    }
}

SkyTruth skyTruthAt(ref Script world) {
    import client.airlight : AirUniforms, LUMA, radianceAlong, shareAt, skyAt, upAt;
    import client.meshing : albedoOf;
    Position at = world.game.world.cameraPosition;
    world.game.generateWithin(at, Length(SKY_PROBE_GENERATED));
    Vec4!double eye = (at.local * Point!float.origin()).v.as!double();
    LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    SkyTruth made;
    made.floor = airs.lightFloor;
    if (lit.count > 0) {
        made.sky = skyAt(lit, airs, eye, 0);
        Vec4!double inLocal = at.local.as!double().inverse() * upAt(lit.airs[0].normal, eye);
        Vec3!float up = Vec3!float(cast(float) inLocal.c[0], cast(float) inLocal.c[1], cast(float) inLocal.c[2]);
        up = up.scaled(1 / up.magnitude);
        Vec3!float across = perpendicularTo(up).rejectAlong(up);
        across = across.scaled(1 / across.magnitude);
        Vec3!float beside = up.cross(across);
        double seen = 0;
        double albedos = 0;
        foreach (ring; 0 .. TRUE_SKY_SIDE) {
            foreach (turn; 0 .. TRUE_SKY_SIDE) {
                float spread = sqrtf((ring + 0.5f) / TRUE_SKY_SIDE);
                float angle = cast(float)(2 * PI * (turn + 0.5f) / TRUE_SKY_SIDE);
                Vec3!float toward = across.scaled(spread * cosf(angle)).plus(beside.scaled(spread * sinf(angle))).plus(up.scaled(sqrtf(1 - spread * spread)));
                SkyEnd ended = skyEndFrom(world, at, toward);
                if (ended.struck.exists) {
                    made.struck += 1;
                    made.hits[ended.struck.value.id] += 1;
                    albedos += albedoOf(ended.struck.value);
                } else if (isBuriedEnd(world, ended.end)) {
                    made.buried += 1;
                } else {
                    Vec4!double heading = (at.local * Vec4!float([toward.x, toward.y, toward.z, 0])).as!double();
                    foreach (index, ref glowing; lit.airs[0 .. lit.count]) {
                        double[3] radiance = radianceAlong(glowing, eye, heading);
                        seen += shareAt(lit, index, eye) * (LUMA[0] * radiance[0] + LUMA[1] * radiance[1] + LUMA[2] * radiance[2]);
                    }
                    made.escaped += 1;
                }
            }
        }
        double rays = TRUE_SKY_SIDE * TRUE_SKY_SIDE;
        made.seen = cast(float)(seen / rays);
        made.open = cast(float)(made.escaped / rays);
        if (made.struck > 0) {
            albedos += made.buried * albedos / made.struck;
        }
        made.bounce = cast(float)(albedos / rays * made.open * made.sky);
    }
    return made;
}

enum Enclosure : ubyte {
    open,
    enclosed,
}

void lightSky(alias place, Enclosure enclosure)(ref Script world) {
    place(world);
    if (!world.isFailed) {
        EyeReading eye = eyeReadingOf(world);
        SkyTruth truth = skyTruthAt(world);
        SkySeen feet = skySeenAt(world);
        float off = eye.light - truth.light();
        float stored = feet.probe - feet.truth;
        string law = "In a cave, a tunnel or a closed room the sky gather finds the light that reaches the eye and the ground under the feet: its 64 cosine-stratified rays, traced through the generated blocks to the near reach of one chunk's width, judged past that by the ground where they leave it and three units out, and weighted by the glowing air's radiance along each, with the bounce off the blocks they strike, give the light at the eye and the mean sky share the game stores on the nine face corners under the feet that 256 rays find, to within 0.05.";
        bool held = fabsf(off) < EYE_LIGHT_AGREES && fabsf(stored) < EYE_LIGHT_AGREES;
        final switch (enclosure) {
            case Enclosure.enclosed:
                break;
            case Enclosure.open:
                law = "Under the open sky the sky gather finds the light that reaches the eye and the ground under the feet: its 64 cosine-stratified rays, traced through the generated blocks to the near reach of one chunk's width, judged past that by the ground where they leave it and three units out, and weighted by the glowing air's radiance along each, with the bounce off the blocks they strike, give the light at the eye and the mean sky share the game stores on the nine face corners under the feet that 256 rays find, to within 0.08 either way.";
                held = fabsf(off) < OPEN_LIGHT_AGREES && fabsf(stored) < OPEN_LIGHT_AGREES;
                break;
        }
        world.claim(Topic.world, law, held, Measure.of("light the game's eye gathers", eye.light), Measure.of("mean sky share the game stores on the face corners under the feet", feet.probe), Measure.of("true there", feet.truth), Measure.of("stored less true", stored), Measure.of("gathered sky light against the unblocked sky's", eye.open), Measure.of("eye's gain", eye.gain), Measure.of("true open share", truth.open), Measure.of("sky's light on a face turned up there, unblocked", truth.sky), Measure.of("light arriving from the open sky", truth.seen), Measure.of("bounce", truth.bounce), Measure.of("floor", truth.floor), Measure.of("true light", truth.light()), Measure.of("gathered less true", off), Measure.of("rays escaped", truth.escaped), Measure.of("struck", truth.struck), Measure.of("most of them on", walk.nameOf(Maybe!Material.of(truth.mostStruck()))), Measure.of("ending under a ground", truth.buried));
    }
}

enum int SHADE_REACH = 3;
enum uint MOST_CREASED_CORNERS = 24;
enum uint MOST_OPEN_CORNERS = 8;
enum double DARKEST_SHADE = 0.05;
enum uint SHADE_LEVELS = 3;
enum int SHADE_HALF = 3;
enum int SHADE_CLEARED = 4;
enum string SHADE_BLOCK = "base:andesite";
enum string SHADE_LAMP = "base:light-panel";
enum int SHADE_LAMP_AWAY = 2;
enum int SHADE_LAMP_UP = 1;

struct ShadeSpot {
    ChunkSlot chunk;
    Vec3!int middle;
}

struct ShadeCorner {
    Vec3!int at;
    Vec3!int voxel;
    Vec3!int base;
    size_t axis;
    int sign;
    uint level;
}

struct ShadeTallies {
    ShadeTally sky;
    ShadeTally lamp;
}

struct ShadeTally {
    uint creased;
    uint open;
    double truth = 0;
    double gathered = 0;
    double shaded = 0;
    double gatherOff = 0;
    double shadedOff = 0;
    double gatherBias = 0;
    double shadedBias = 0;
    double worstGather = 0;
    double worstShaded = 0;
    double openOff = 0;
    double openBias = 0;

    void addOpen(double truthHere, double gatheredHere) {
        open += 1;
        openOff += fabs(gatheredHere - truthHere);
        openBias += gatheredHere - truthHere;
    }

    float openMean() const {
        return cast(float)(openBias / higherOf(open, 1u));
    }

    bool isCountedOnce() const {
        return creased > 0 && open > 0 && fabs(meanOf(gatherBias) - openMean()) < fabs(meanOf(shadedBias) - openMean());
    }

    void add(double truthHere, double gatheredHere, double shadedHere) {
        creased += 1;
        truth += truthHere;
        gathered += gatheredHere;
        shaded += shadedHere;
        gatherOff += fabs(gatheredHere - truthHere);
        shadedOff += fabs(shadedHere - truthHere);
        gatherBias += gatheredHere - truthHere;
        shadedBias += shadedHere - truthHere;
        worstGather = higherOf(worstGather, fabs(gatheredHere - truthHere));
        worstShaded = higherOf(worstShaded, fabs(shadedHere - truthHere));
    }

    float meanOf(double sum) const {
        return cast(float)(sum / higherOf(creased, 1u));
    }
}

enum Shape : ubyte {
    wall,
    notch,
    crease,
    lamp,
}

uint shadeLevelOf(bool edgeB, bool edgeC, bool diagonal) {
    if (edgeB && edgeC) {
        return 0;
    } else {
        uint level = SHADE_LEVELS;
        foreach (occupied; [edgeB, edgeC, diagonal]) {
            if (occupied) {
                level -= 1;
            }
        }
        return level;
    }
}

bool isInChunk(int dimension, Vec3!int cell) {
    return cell.x >= 0 && cell.y >= 0 && cell.z >= 0 && cell.x < dimension && cell.y < dimension && cell.z < dimension;
}

bool isOccludingIn(const(Chunk)* held, int dimension, Vec3!int cell) {
    return isOccluding(held.voxels.at(cellIndex(cast(ubyte) dimension, cell.x, cell.y, cell.z)));
}

Maybe!uint shadeLevelAt(const(Chunk)* held, int dimension, Vec3!int base, size_t axis, uint corner) {
    Vec3!int edgeB = base;
    edgeB[(axis + 1) % 3] += cast(int)(corner & 1) * 2 - 1;
    Vec3!int edgeC = base;
    edgeC[(axis + 2) % 3] += cast(int)(corner >> 1) * 2 - 1;
    Vec3!int diagonal = edgeB;
    diagonal[(axis + 2) % 3] = edgeC[(axis + 2) % 3];
    if (isInChunk(dimension, base) && isInChunk(dimension, edgeB) && isInChunk(dimension, edgeC) && isInChunk(dimension, diagonal)) {
        return Maybe!uint.of(shadeLevelOf(isOccludingIn(held, dimension, edgeB), isOccludingIn(held, dimension, edgeC), isOccludingIn(held, dimension, diagonal)));
    } else {
        return Maybe!uint.init;
    }
}

bool isNearShade(Vec3!int at, Vec3!int middle) {
    return abs(at.x - middle.x) <= SHADE_REACH && abs(at.y - middle.y) <= SHADE_REACH && abs(at.z - middle.z) <= SHADE_REACH;
}

bool isListedShade(const(ShadeCorner)[] found, Vec3!int at, size_t axis, int sign) {
    bool listed = false;
    foreach (ref held; found) {
        listed = listed || (held.at == at && held.axis == axis && held.sign == sign);
    }
    return listed;
}

void collectShadeCorners(ref Script world, ref Mesher mesher, ShadeSpot spot, ref Array!ShadeCorner found) {
    import client.meshing : Meshed, columnOf, signOf;
    import common.node : Chunk;
    Graph* graph = &world.game.world.graph;
    int dimension = graph.layout.dimension;
    const(Chunk)* held = graph.chunks.at(spot.chunk);
    Meshed made = mesher.mesh(*graph, spot.chunk, Level.fine);
    uint creased = 0;
    uint open = 0;
    foreach (ref quad; made.quads) {
        size_t axis = quad.axis();
        int sign = signOf(quad);
        Vec3!int voxel = quad.voxel();
        Vec3!int base = voxel;
        if (sign < 0) {
            base[axis] -= 1;
        }
        foreach (corner; 0 .. 4) {
            Vec3!int at = columnOf(voxel, axis, corner);
            Maybe!uint level = shadeLevelAt(held, dimension, base, axis, corner);
            if (level.exists && isNearShade(at, spot.middle) && !isListedShade(found.slice(), at, axis, sign)) {
                if (level.value < SHADE_LEVELS && creased < MOST_CREASED_CORNERS) {
                    found.append(ShadeCorner(at, voxel, base, axis, sign, level.value));
                    creased += 1;
                } else if (level.value == SHADE_LEVELS && open < MOST_OPEN_CORNERS) {
                    found.append(ShadeCorner(at, voxel, base, axis, sign, level.value));
                    open += 1;
                }
            }
        }
    }
}

double cornerLampAt(ref const Graph graph, ref Mesher mesher, ChunkSlot chunk, ref const ShadeCorner corner) {
    import client.meshing : COLOR_PARTS, SAME_CENTER_COSH, lampLuminanceOf, tangentToward;
    Vec4!double at = mesher.geometry.point(Vec3!double(corner.at.x, corner.at.y, corner.at.z));
    Vec4!double normal = mesher.geometry.plane(corner.axis, corner.at[corner.axis]) * corner.sign;
    double cutoff = mesher.geometry.cutoffCosh();
    double[COLOR_PARTS] sum = 0;
    foreach (ref emitter; mesher.emitters.slice()) {
        double coshApart = -at.minkowski(emitter.at);
        if (coshApart < cutoff && coshApart > SAME_CENTER_COSH) {
            double received = normal.minkowski(tangentToward(at, emitter.at));
            double sent = emitter.normal.minkowski(tangentToward(emitter.at, at));
            if (received > 0 && sent > 0 && mesher.isLitThrough(graph, chunk, mesher.geometry, at, corner.base, emitter.at)) {
                double sinhSquared = coshApart * coshApart - 1;
                foreach (part; 0 .. COLOR_PARTS) {
                    sum[part] += emitter.power[part] * received * sent / (sinhSquared * sinhSquared);
                }
            }
        }
    }
    return lampLuminanceOf(sum);
}

ShadeTallies shadeTallyOf(ref Script world, ShadeSpot spot) {
    import geometry.honeycomb : cornerToNode;
    import client.meshing : lampLuminanceOf;
    Graph* graph = &world.game.world.graph;
    Mesher mesher;
    mesher.setup(graph.layout.dimension);
    Array!ShadeCorner found;
    collectShadeCorners(world, mesher, spot, found);
    Moved!double toNode = cornerToNode(spot.chunk.corner).as!double();
    NodeId node = graph.idAt(spot.chunk.slot);
    ShadeTallies made;
    foreach (ref corner; found.slice()) {
        double share = DARKEST_SHADE + (1 - DARKEST_SHADE) * corner.level / SHADE_LEVELS;
        double gathered = mesher.gatheredSkyAt(*graph, spot.chunk, corner.at, corner.axis, corner.sign);
        Vec4!double place = toNode * mesher.geometry.point(Vec3!double(corner.at.x, corner.at.y, corner.at.z));
        Vec4!double normal = toNode * (mesher.geometry.plane(corner.axis, corner.at[corner.axis]) * corner.sign);
        double truth = faceTruthAt(world, node, place, normal).light;
        if (corner.level < SHADE_LEVELS) {
            made.sky.add(truth, gathered, gathered * share);
        } else {
            made.sky.addOpen(truth, gathered);
        }
        if (mesher.emitters.length > 0) {
            double face = lampLuminanceOf(mesher.irradianceOn(*graph, spot.chunk, corner.voxel, corner.axis, corner.sign, mesher.geometry.cutoffCosh()));
            double atCorner = cornerLampAt(*graph, mesher, spot.chunk, corner);
            if (corner.level < SHADE_LEVELS) {
                made.lamp.add(atCorner, face, face * share);
            } else {
                made.lamp.addOpen(atCorner, face);
            }
        }
    }
    found.release();
    mesher.release();
    return made;
}

Maybe!ShadeSpot feetSpot(alias place)(ref Script world) {
    place(world);
    Maybe!ShadeSpot made;
    if (!world.isFailed) {
        Maybe!FeetCorner feet = feetCornerOf(world, feetOf(world));
        world.check(feet.exists, "the feet stand on no face");
        if (feet.exists) {
            made = Maybe!ShadeSpot.of(ShadeSpot(feet.value.chunk, feet.value.at));
        }
    }
    return made;
}

bool isShapeCell(Shape shape, int b, int c, int k, int middle) {
    final switch (shape) {
        case Shape.wall:
        case Shape.lamp:
            return c == middle + 1 && abs(b - middle) <= SHADE_HALF && k < SHADE_HALF;
        case Shape.notch:
            return k == 0 && abs(b - middle) <= SHADE_HALF && abs(c - middle) <= SHADE_HALF && !(b == middle && c == middle);
        case Shape.crease:
            return abs(b - middle) <= SHADE_HALF && abs(c - middle) <= SHADE_HALF && k < abs(c - middle);
    }
}

Maybe!ShadeSpot builtSpot(Shape shape)(ref Script world) {
    import common.neighbors : neighborAxisMap;
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(90));
    world.step();
    Maybe!ShadeSpot made;
    Maybe!GraphCastHit hit = world.game.world.castCenterRay();
    world.check(hit.exists, "the ground under the body is not in reach");
    if (!world.isFailed) {
        Maybe!Placement above = world.game.world.placementBeside(hit.value);
        world.check(above.exists, "no cell lies over the ground under the body");
        if (!world.isFailed) {
            Graph* graph = &world.game.world.graph;
            int dimension = graph.layout.dimension;
            size_t up = hit.value.faceAxis;
            int sign = hit.value.faceSign;
            if (above.value.chunk != hit.value.chunk) {
                up = neighborAxisMap(hit.value.chunk.corner, Direction(hit.value.faceAxis, hit.value.faceSign)).to[hit.value.faceAxis];
                sign = -sign;
            }
            Vec3!int air = above.value.coords.as!int();
            int top = air[up] + sign * SHADE_CLEARED;
            world.check(top >= 0 && top < dimension, "the chunk over the ground has no room for the shape");
            if (!world.isFailed) {
                size_t b = (up + 1) % 3;
                size_t c = (up + 2) % 3;
                int middle = dimension / 2;
                Material block = materialNamed(SHADE_BLOCK);
                foreach (k; 0 .. SHADE_CLEARED + 1) {
                    foreach (alongC; middle - SHADE_CLEARED .. middle + SHADE_CLEARED + 1) {
                        foreach (alongB; middle - SHADE_CLEARED .. middle + SHADE_CLEARED + 1) {
                            Vec3!int cell;
                            cell[up] = air[up] + sign * k;
                            cell[b] = alongB;
                            cell[c] = alongC;
                            Material laid = Material.none;
                            if (isShapeCell(shape, alongB, alongC, k, middle)) {
                                laid = block;
                            } else if (shape == Shape.lamp && alongB == middle && alongC == middle - SHADE_LAMP_AWAY && k == SHADE_LAMP_UP) {
                                laid = materialNamed(SHADE_LAMP);
                            }
                            world.game.world.setVoxel(above.value.chunk, Cell(cast(ubyte) cell.x, cast(ubyte) cell.y, cast(ubyte) cell.z), laid);
                        }
                    }
                }
                Vec3!int point;
                point[up] = air[up];
                if (sign < 0) {
                    point[up] += 1;
                }
                point[b] = middle;
                point[c] = middle;
                if (shape == Shape.wall || shape == Shape.lamp) {
                    point[c] = middle + 1;
                }
                made = Maybe!ShadeSpot.of(ShadeSpot(ChunkSlot(graph.slotOf(above.value.chunk.node).value, above.value.chunk.corner), point));
            }
        }
    }
    return made;
}

void lightShade(alias spotted)(ref Script world) {
    Maybe!ShadeSpot spot = spotted(world);
    if (!world.isFailed && spot.exists) {
        world.game.generateWithin(world.game.world.cameraPosition, Length(SKY_PROBE_GENERATED));
        ShadeTallies tallies = shadeTallyOf(world, spot.value);
        ShadeTally tally = tallies.sky;
        world.claim(Topic.world, "At a crease, where a face meets another block along an inside edge or corner, the sky gather started at the corner already finds the shade the blocks around it cast: over the face corners within three cells of the place that touch an occluding cell, the gather's mean error against the light 256 rays traced three units find there, taken from its mean error on the open corners around them (what cover past its near reach adds to both), is smaller than that of the gather darkened again by the cells touching the corner (corner occlusion, three levels down to 0.05), so the corner's shade is counted once.", tally.isCountedOnce(), Measure.of("creased corners", tally.creased), Measure.of("true light, mean", tally.meanOf(tally.truth)), Measure.of("gathered, mean", tally.meanOf(tally.gathered)), Measure.of("gathered times corner occlusion, mean", tally.meanOf(tally.shaded)), Measure.of("gathered less true, mean of the size", tally.meanOf(tally.gatherOff)), Measure.of("gathered less true, mean", tally.meanOf(tally.gatherBias)), Measure.of("gathered less true, largest", cast(float) tally.worstGather), Measure.of("occluded less true, mean of the size", tally.meanOf(tally.shadedOff)), Measure.of("occluded less true, mean", tally.meanOf(tally.shadedBias)), Measure.of("occluded less true, largest", cast(float) tally.worstShaded), Measure.of("open corners compared", tally.open), Measure.of("gathered less true there, mean of the size", cast(float)(tally.openOff / higherOf(tally.open, 1u))), Measure.of("gathered less true there, mean", tally.openMean()));
        ShadeTally lamp = tallies.lamp;
        if (lamp.creased > 0 && lamp.gathered > 0) {
            world.claim(Topic.world, "A lamp's light on a face is kept once for the face, at its centre, with the lamp's own occlusion rays, and needs no corner term: at the face corners within three cells of a lamp-lit inside corner that touch an occluding cell, the light the face keeps lies nearer the light the same transport finds at the corner itself than that light darkened by the cells touching the corner does.", lamp.gatherOff < lamp.shadedOff, Measure.of("creased corners", lamp.creased), Measure.of("lamp light at the corner, mean luminance", lamp.meanOf(lamp.truth)), Measure.of("kept on the face, mean", lamp.meanOf(lamp.gathered)), Measure.of("kept times corner occlusion, mean", lamp.meanOf(lamp.shaded)), Measure.of("kept less corner, mean of the size", lamp.meanOf(lamp.gatherOff)), Measure.of("occluded less corner, mean of the size", lamp.meanOf(lamp.shadedOff)), Measure.of("open corners", lamp.open), Measure.of("kept less corner there, mean of the size", cast(float)(lamp.openOff / higherOf(lamp.open, 1u))));
        }
    }
}

enum double RAY_LEAD = 1e-3;
enum double RAY_REACH = 3;
enum double RAY_SEGMENT = 0.5;
enum double RAY_SAMPLE = 0.02;
enum double RAY_DISTANCE_AGREES = 1e-3;
enum double RAY_NEAR_CENTRE = 0.05;
enum double RAY_GRAZE = 1e-3;
enum double RAY_FACE_SLANT = 0.6;
enum size_t RAY_NOTE_CAPACITY = 1024;
enum uint RAY_NOTES = 4;

struct CastEnd {
    Maybe!Material struck;
    double distance = 0;
}

struct RayTally {
    uint compared;
    uint struck;
    uint started;
    uint beyond;
    uint nodeFaces;
    uint nearCentre;
    uint fromCentre;
    uint grazing;
    uint differing;
    uint tied;
    uint lacked;
    double largestApart = 0;
    char[RAY_NOTE_CAPACITY] note = 0;
    size_t noted;
}

MaterialSet occludingSet() {
    import common.material : including;
    MaterialSet made;
    foreach (id; 1 .. materialCount()) {
        if (!isSeeThrough(Material(cast(ubyte) id))) {
            made = made.including(Material(cast(ubyte) id));
        }
    }
    return made;
}

Moved!double frameAlong(Vec4!double point, Vec4!double heading) {
    import client.airlight : orthogonalTo;
    Vec4!double side = orthogonalTo(point, heading, Vec4!double.init);
    Vec4!double other = orthogonalTo(point, heading, side);
    Moved!double made;
    made.m.c[0] = heading.c;
    made.m.c[1] = side.c;
    made.m.c[2] = other.c;
    made.m.c[3] = point.c;
    return made;
}

Position positionAlong(ref Script world, NodeId node, Moved!double frame, double along) {
    return world.game.world.graph.ensureNormalized(Position(node, (frame * Moved!double.shift(Vec3!double(along, 0, 0))).as!float().orthonormalized()));
}

enum Generating : ubyte {
    along,
    done,
}

CastEnd castReference(ref Script world, NodeId node, Moved!double frame, MaterialSet mask, Generating generating, double reach) {
    import common.raycast.graph : rayCast;
    import geometry.ray : Ray;
    import core.stdc.math : atanh, tanh;
    CastEnd made;
    double along = RAY_LEAD;
    while (!made.struck.exists && along < reach) {
        Position at = positionAlong(world, node, frame, along);
        if (generating == Generating.along) {
            world.game.generateWithin(at, Length(RAY_SEGMENT));
        }
        double span = lowerOf(RAY_SEGMENT, reach - along);
        Maybe!GraphCastHit hit = world.game.world.graph.rayCast(at, Ray(Point!float.origin(), lorentz.Normal!float(Vec4!float([1, 0, 0, 0]))), cast(float) tanh(span), mask);
        if (hit.exists) {
            made.struck = Maybe!Material.of(world.game.world.materialAtHit(hit.value));
            made.distance = along + atanh(hit.value.tanhDistance);
        }
        along += span;
    }
    return made;
}

struct PathSeen {
    uint nodeFaces;
    bool beyond;
    double closest = double.infinity;
}

PathSeen pathSeenAlong(ref Script world, NodeId node, Moved!double frame, double limit, const(ChunkSlot)[] around) {
    import core.stdc.math : acosh;
    import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
    Graph* graph = &world.game.world.graph;
    PathSeen made;
    NodeId last = node;
    double along = RAY_LEAD;
    while (along < limit) {
        Position at = positionAlong(world, node, frame, along);
        if (at.node != last) {
            made.nodeFaces += 1;
            last = at.node;
        }
        made.closest = lowerOf(made.closest, cast(double) acosh(higherOf(at.local.m.c[3][3], 1.0f)));
        ChunkPoint inChunk = chunkPointOf(at.local * Point!float.origin());
        ChunkSlot chunk = ChunkSlot(graph.slotOf(at.node).value, inChunk.corner);
        bool listed = false;
        foreach (held; around) {
            listed = listed || held == chunk;
        }
        made.beyond = made.beyond || !listed;
        along += RAY_SAMPLE;
    }
    return made;
}

enum RayKind : ubyte {
    gathered,
    grazing,
}

enum double RAY_NUDGE = 1e-9;

struct WalkedEnd {
    Material struck;
    double distance = 0;
    Neighbourhood read;
}

WalkedEnd walkedFrom(ref Script world, ref Mesher mesher, ChunkSlot chunk, Vec4!double point, Vec4!double heading) {
    import core.stdc.math : acosh;
    import client.meshing : SkyEnd;
    mesher.awaited.clear();
    mesher.lacking = Lacking(&mesher.awaited, Neighbourhood.whole);
    SkyEnd end = mesher.skyEndOf(world.game.world.graph, chunk, point, heading);
    Vec4!double near = point * mesher.coshStart + heading * mesher.sinhStart;
    Vec4!double far = near * mesher.coshSkyReach + (heading * mesher.coshStart + point * mesher.sinhStart) * mesher.sinhSkyReach;
    Vec4!double reached = near + (far - near) * end.along;
    WalkedEnd made = WalkedEnd(end.struck, acosh(higherOf(-point.minkowski(reached) / sqrt(-reached.minkowski(reached)), 1.0)), mesher.lacking.read);
    return made;
}

bool isTied(ref Script world, ref Mesher mesher, ChunkSlot chunk, Vec4!double point, Vec4!double heading, CastEnd reference) {
    bool tied = false;
    foreach (axis; 0 .. 3) {
        foreach (sign; [-1.0, 1.0]) {
            Vec4!double nudge;
            nudge.c[axis] = sign * RAY_NUDGE;
            Vec4!double turned = heading + nudge + point * nudge.minkowski(point);
            turned = turned * (1 / sqrt(turned.minkowski(turned)));
            WalkedEnd walked = walkedFrom(world, mesher, chunk, point, turned);
            if (!reference.struck.exists) {
                tied = tied || walked.struck == Material.none;
            } else {
                tied = tied || (walked.struck == reference.struck.value && fabs(walked.distance - reference.distance) < RAY_DISTANCE_AGREES);
            }
        }
    }
    return tied;
}

void compareRay(ref Script world, ref Mesher mesher, ChunkSlot chunk, Vec4!double point, Vec4!double heading, RayKind kind, bool fromCentre, const(ChunkSlot)[] around, MaterialSet mask, ref RayTally tally) {
    import geometry.honeycomb : cornerToNode;
    import client.meshing : nearReach;
    Graph* graph = &world.game.world.graph;
    Moved!double toNode = cornerToNode(chunk.corner).as!double();
    NodeId node = graph.idAt(chunk.slot);
    Moved!double frame = frameAlong(toNode * point, toNode * heading);
    CastEnd reference = castReference(world, node, frame, mask, Generating.along, nearReach(mesher.geometry));
    WalkedEnd walked = walkedFrom(world, mesher, chunk, point, heading);
    if (walked.struck != Material.none && walked.distance < RAY_LEAD) {
        tally.started += 1;
    } else {
        double limit = nearReach(mesher.geometry);
        if (reference.struck.exists && walked.struck != Material.none) {
            limit = higherOf(reference.distance, walked.distance);
        }
        PathSeen seen = pathSeenAlong(world, node, frame, limit, around);
        tally.compared += 1;
        if (seen.beyond) {
            tally.beyond += 1;
        }
        if (seen.nodeFaces > 0) {
            tally.nodeFaces += 1;
        }
        if (seen.closest < RAY_NEAR_CENTRE) {
            tally.nearCentre += 1;
        }
        if (fromCentre) {
            tally.fromCentre += 1;
        }
        if (kind == RayKind.grazing) {
            tally.grazing += 1;
        }
        bool agrees = false;
        if (walked.read == Neighbourhood.partial) {
            tally.lacked += 1;
        } else if (!reference.struck.exists && walked.struck == Material.none) {
            agrees = true;
        } else if (reference.struck.exists && reference.struck.value == walked.struck) {
            tally.struck += 1;
            tally.largestApart = higherOf(tally.largestApart, fabs(reference.distance - walked.distance));
            agrees = fabs(reference.distance - walked.distance) < RAY_DISTANCE_AGREES;
        }
        if (!agrees && walked.read == Neighbourhood.whole && isTied(world, mesher, chunk, point, heading, reference)) {
            tally.tied += 1;
        } else if (!agrees && walked.read == Neighbourhood.whole) {
            tally.differing += 1;
            if (tally.differing <= RAY_NOTES) {
                Material cast_ = Material.none;
                if (reference.struck.exists) {
                    cast_ = reference.struck.value;
                }
                tally.noted += printed(tally.note[tally.noted .. $], "[cast %s at %.5f, walk %s at %.5f, node faces %u, beyond %d, kind %d, corner %d] ", walk.nameOf(Maybe!Material.of(cast_)).ptr, reference.distance, walk.nameOf(Maybe!Material.of(walked.struck)).ptr, walked.distance, seen.nodeFaces, cast(int) seen.beyond, cast(int) kind, cast(int) chunk.corner).length;
            }
        }
    }
}

Vec4!double unitOf(Vec4!double v) {
    return v * (1 / sqrt(v.minkowski(v)));
}

void compareCorner(ref Script world, ref Mesher mesher, ChunkSlot chunk, Vec3!int at, bool fromCentre, MaterialSet mask, ref RayTally tally) {
    import client.meshing : gridAxesAt, touchChunksTracing;
    Graph* graph = &world.game.world.graph;
    Vec3!double grid = Vec3!double(at.x, at.y, at.z);
    Vec4!double point = mesher.geometry.point(grid);
    Vec4!double[3] axes = gridAxesAt(mesher.geometry, grid, graph.layout.dimension);
    Array!ChunkSlot around;
    touchChunksTracing(*graph, chunk, around);
    foreach (axis; 0 .. 3) {
        size_t next = (axis + 1) % 3;
        size_t last = (axis + 2) % 3;
        Vec4!double across = unitOf(axes[next] + axes[last]);
        Vec4!double beside = unitOf(axes[next] - axes[last]);
        foreach (sign; [-1.0, 1.0]) {
            Vec4!double normal = mesher.geometry.plane(axis, grid[axis]) * sign;
            foreach (ref ray; mesher.skyRays) {
                compareRay(world, mesher, chunk, point, normal * ray.along + across * ray.across + beside * ray.beside, RayKind.gathered, fromCentre, around.slice(), mask, tally);
            }
        }
        Vec4!double edge = unitOf(axes[axis] + axes[next] * RAY_GRAZE + axes[last] * (2 * RAY_GRAZE));
        Vec4!double face = unitOf(axes[axis] + axes[next] * RAY_FACE_SLANT + axes[last] * RAY_GRAZE);
        foreach (heading; [edge, face]) {
            compareRay(world, mesher, chunk, point, heading, RayKind.grazing, fromCentre, around.slice(), mask, tally);
        }
    }
    around.release();
}

void lightRays(alias place)(ref Script world) {
    import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
    place(world);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        ubyte dimension = graph.layout.dimension;
        Position at = world.game.world.cameraPosition;
        world.game.generateWithin(at, Length(SKY_PROBE_GENERATED));
        ChunkPoint inChunk = chunkPointOf(at.local * Point!float.origin());
        ChunkSlot chunk = ChunkSlot(graph.slotOf(at.node).value, inChunk.corner);
        Vec3!int low;
        foreach (axis; 0 .. 3) {
            low[axis] = cast(int) clamped(floor(graph.layout.cubeToGrid(inChunk.coords[axis])), 0.0, dimension - 1.0);
        }
        Mesher mesher;
        mesher.setup(dimension);
        mesher.skyUp(*graph, chunk, mesher.geometry.point(Vec3!double(low.x, low.y, low.z)));
        MaterialSet mask = occludingSet();
        RayTally tally;
        foreach (corner; 0 .. 8) {
            Vec3!int point = low;
            foreach (axis; 0 .. 3) {
                point[axis] += (corner >> axis) & 1;
            }
            compareCorner(world, mesher, chunk, point, false, mask, tally);
        }
        compareCorner(world, mesher, chunk, Vec3!int(dimension, dimension, dimension), true, mask, tally);
        compareCorner(world, mesher, chunk, Vec3!int(0, dimension / 2, dimension / 2), false, mask, tally);
        mesher.release();
        world.claim(Topic.world, "A ray of the sky gather, started a millionth of a unit out from a face corner, carried chunk to chunk through the graph's neighbour maps and mirrored across every face it crosses, strikes what the engine's own ray cast strikes: from the eight corners of the eye's cell, the centre of the eye's node and a point on a node face, every ray the gather casts about each of the six facings there, and rays grazing cell edges and faces, traced to the gather's near reach of one chunk's width, meet the same material at the same distance to within a thousandth, or both meet nothing, and no ray leaves the chunks sharing a vertex with its start.", tally.differing == 0 && tally.tied == 0 && tally.lacked == 0 && tally.beyond == 0 && tally.compared > 0, Measure.of("differing only through an edge or corner the ray threads, settled by a turn of 1e-9", tally.tied), Measure.of("rays compared", tally.compared), Measure.of("struck the same material", tally.struck), Measure.of("left out, starting in a block", tally.started), Measure.of("left the chunks sharing a vertex with their start", tally.beyond), Measure.of("crossed a node face", tally.nodeFaces), Measure.of("passed within 0.05 of a node's centre", tally.nearCentre), Measure.of("started at a node's centre", tally.fromCentre), Measure.of("grazing cell edges or faces", tally.grazing), Measure.of("largest distance between the two", cast(float) tally.largestApart), Measure.of("walk lacked a chunk", tally.lacked), Measure.of("differing", tally.differing), Measure.of("first difference", tally.note[0 .. tally.noted]));
    }
}

void caveBottom(ref Script world) {
    import app.scripts.films : MOUTH_INSIDE_STOP;
    world.structure("caves");
    world.enterRoute(MOUTH_INSIDE_STOP);
    world.wait(walk.SETTLE_SECONDS);
}

void aditMiddle(ref Script world) {
    world.structure("mouth adit");
    world.enterRoute();
    world.enterRoute(world.game.world.graph.structures.blueprint.route.length / 2);
    world.wait(walk.SETTLE_SECONDS);
}

void caveUnder(ref Script world) {
    import app.scripts.views : underCave;
    underCave!(UNDER_CAVE_DEPTH)(world);
}

enum string ROOM_FLOOR = "base:wood-planks";
enum uint ROOM_RINGS = 4;
enum float ROOM_LIFT = 0.06f;

void cityRoom(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position floor = walk.ensureNearest(world, world.game.characterState.position, materialNamed(ROOM_FLOOR), ROOM_RINGS);
    world.check(floor.exists, "no %s lies within %u hops of the city's start", ROOM_FLOOR.ptr, ROOM_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(floor.value, Length(ROOM_LIFT));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
}

void shipCabin(ref Script world) {
    import app.scripts.views : shipCabinView;
    shipCabinView(world);
}

void backroomsRoom(ref Script world) {
    import app.scripts.views : looking;
    looking!("backrooms", 0, 0)(world);
}

void valleyFloorPlace(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!(walk.Valley) valley = walk.ensureValley(world);
    world.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", walk.VALLEY_GROUNDS);
    if (!world.isFailed) {
        walk.standInValley(world, valley.value);
    }
}

void spawnGround(ref Script world) {
    world.defaultWorld();
    world.wait(SPAWN_SETTLE_SECONDS);
}

void underOak(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position leaves = walk.ensureNearest(world, world.game.characterState.position, materialNamed(CROWN_LEAVES), CROWN_RINGS);
    world.check(leaves.exists, "no oak leaves lie within %u hops of spawn", CROWN_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(leaves.value, Length(-UNDER_CROWN));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
}

void landed(alias view)(ref Script world) {
    view(world);
    if (!world.isFailed) {
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
}

void walkedFromSpawn(double yaw, double seconds)(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.look(degrees(yaw), degrees(0));
    world.press(seconds, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
}

void openGrass(ref Script world) {
    import app.scripts.films : PATCH_BEYOND_BLOCKS, PATCH_TURN, patchFrom;
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position patch = patchFrom(world, PATCH_BEYOND_BLOCKS, 0, PATCH_TURN);
    world.check(patch.exists, "no grass open to the sky lies in sight around spawn");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(patch.value, Length(ROOM_LIFT));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
}

void cityStreet(ref Script world) {
    world.structure("city");
    walk.spawn(world);
}

enum float BORDER_REACH = 3;
enum float BORDER_LIFT = 1;
enum float BORDER_DROP = 2;
enum uint BORDER_HEADINGS = 8;
enum uint LEAST_BORDERS = 5;
enum double LEVEL_FACE_COSINE = 0.57735;
enum double ADJACENT_CELLS = 1.5;

struct GroundFace {
    ChunkSlot chunk;
    Cell cell;
    Vec4!double point;
    Vec4!double facing;
    uint heading;
}

struct FaceSteps {
    double largest = 0;
    double sum = 0;
    uint count;

    void add(double step) {
        largest = higherOf(largest, step);
        sum += step;
        count += 1;
    }

    double mean() const {
        return sum / higherOf(count, 1u);
    }
}

Maybe!GroundFace groundFaceBelow(ref Script world, Position above, Vec4!float down, uint heading) {
    import common.material : seeThrough, without;
    import common.raycast.graph : rayCast;
    import geometry.ray : Ray;
    Graph* graph = &world.game.world.graph;
    world.game.generateWithin(above, Length(BORDER_DROP));
    Ray ray = Ray(Point!float.origin(), down.toNormal());
    Maybe!GraphCastHit hit = (*graph).rayCast(above, ray, tanhf(BORDER_DROP), world.game.world.view.visible.without(seeThrough));
    Maybe!GroundFace made;
    if (hit.exists) {
        Corner corner = hit.value.chunk.corner;
        uint axis = hit.value.faceAxis;
        float[3] cube;
        foreach (each; 0 .. 3) {
            cube[each] = graph.layout.gridToCube(hit.value.voxelCoords[each] + 0.5f);
        }
        uint slot = graph.slotOf(hit.value.chunk.node).value;
        Vec4!double from = (graph.ownView.nodeToNode(graph.slotOf(above.node).value, slot) * (above.local * Point!float.origin())).v.as!double();
        Vec4!double point;
        foreach (side; 0 .. 2) {
            cube[axis] = graph.layout.gridToCube(hit.value.voxelCoords[axis] + side);
            Vec4!double placed = (cubeToNode(corner) * Vec4!float([cube[0], cube[1], cube[2], 1])).as!double();
            placed = placed * (1 / sqrt(-placed.minkowski(placed)));
            if (side == 0 || placed.minkowski(from) > point.minkowski(from)) {
                point = placed;
            }
        }
        Vec4!double[3] along;
        foreach (each; 0 .. 3) {
            Vec4!float unit;
            unit.c[each] = 1;
            Vec4!double toward = (cubeToNode(corner) * unit).as!double();
            along[each] = toward + point * toward.minkowski(point);
        }
        Vec4!double first = along[(axis + 1) % 3];
        Vec4!double second = along[(axis + 2) % 3];
        second = second - first * (second.minkowski(first) / first.minkowski(first));
        Vec4!double facing = along[axis] - first * (along[axis].minkowski(first) / first.minkowski(first)) - second * (along[axis].minkowski(second) / second.minkowski(second));
        facing = facing * (1 / sqrt(facing.minkowski(facing)));
        if (facing.minkowski(from) < 0) {
            facing = facing * -1.0;
        }
        made = Maybe!GroundFace.of(GroundFace(ChunkSlot(slot, corner), hit.value.voxelCoords, point, facing, heading));
    }
    return made;
}

double skyOnFace(ref const LitAirs lit, ref const AirTables tables, Vec4!double point, Vec4!double facing) {
    import client.airlight : LUMA, irradianceAt;
    double[3] light = irradianceAt(lit, tables, point, facing);
    return LUMA[0] * light[0] + LUMA[1] * light[1] + LUMA[2] * light[2];
}

void lightContinuous(ref Script world) {
    import client.airlight : AirUniforms, addGroundAirs, sortGrounds, upAt;
    import client.structures : cellLengthOf;
    import common.worldgen.horospheres : ensureGrounds;
    world.defaultWorld();
    walk.spawn(world);
    world.step();
    Graph* graph = &world.game.world.graph;
    Position start = world.game.world.cameraPosition;
    uint startSlot = graph.slotOf(start.node).value;
    LitAirs lit = litAirsIn(world.game.world, Position(start.node, Moved!float.identity()), Moved!double.identity());
    Vec4!double normal = lit.airs[0].normal;
    Vec4!double eye = (start.local * Point!float.origin()).v.as!double();
    Vec4!double foot = eye - normal * normal.minkowski(eye);
    foot = foot * (1 / sqrt(-foot.minkowski(foot)));
    Vec4!double across = Vec4!double([1, 0, 0, 0]);
    across = across + foot * across.minkowski(foot) - normal * across.minkowski(normal);
    across = across * (1 / sqrt(across.minkowski(across)));
    Vec4!double beside = Vec4!double([0, 0, 1, 0]);
    beside = beside + foot * beside.minkowski(foot) - normal * beside.minkowski(normal) - across * beside.minkowski(across);
    beside = beside * (1 / sqrt(beside.minkowski(beside)));
    double cell = cellLengthOf(graph.layout);
    Array!GroundFace faces;
    foreach (heading; 0 .. BORDER_HEADINGS) {
        double angle = 2 * PI * heading / BORDER_HEADINGS;
        Vec4!double toward = across * cos(angle) + beside * sin(angle);
        double travelled = 0;
        while (travelled < BORDER_REACH) {
            Vec4!double below = foot * cosh(travelled) + toward * sinh(travelled);
            Vec4!double lifted = below * cosh(BORDER_LIFT) + normal * sinh(BORDER_LIFT);
            Vec4!double down = (normal + lifted * normal.minkowski(lifted)) * -1.0;
            Position above = (*graph).ensureNormalized(Position(start.node, Moved!float.shiftTo(Point!float(lifted.as!float()))));
            Moved!double toAbove = graph.ownView.nodeToNode(startSlot, graph.slotOf(above.node).value).as!double();
            Vec4!float downHere = (above.local.as!double().inverse() * (toAbove * down)).as!float();
            Maybe!GroundFace found = groundFaceBelow(world, above, downHere, heading);
            if (found.exists) {
                Moved!double toStart = graph.ownView.nodeToNode(found.value.chunk.slot, startSlot).as!double();
                addGroundAirs(world.game.world.graph, world.game.world.graph.view.ensureGrounds(found.value.chunk.slot), toStart, lit);
                found.value.point = toStart * found.value.point;
                found.value.facing = toStart * found.value.facing;
                faces.append(found.value);
            }
            travelled += cell / 2;
        }
    }
    sortGrounds(lit);
    AirTables tables;
    AirUniforms airs = airUniformsOf(tables, lit);
    FaceSteps nodes;
    FaceSteps chunks;
    FaceSteps inside;
    uint found = cast(uint) faces.length;
    uint level = 0;
    foreach (index; 1 .. faces.length) {
        GroundFace* before = &faces.ptr[index - 1];
        GroundFace* after = &faces.ptr[index];
        bool isLevel = before.facing.minkowski(upAt(lit.airs[0].normal, before.point)) > LEVEL_FACE_COSINE && after.facing.minkowski(upAt(lit.airs[0].normal, after.point)) > LEVEL_FACE_COSINE;
        bool isMoved = before.chunk != after.chunk || before.cell != after.cell;
        if (isLevel) {
            level += 1;
        }
        if (before.heading == after.heading && isLevel && isMoved && acosh(-before.point.minkowski(after.point)) < ADJACENT_CELLS * cell) {
            double step = fabs(skyOnFace(lit, tables, after.point, after.facing) - skyOnFace(lit, tables, before.point, before.facing));
            if (before.chunk.slot != after.chunk.slot) {
                nodes.add(step);
            } else if (before.chunk.corner != after.chunk.corner) {
                chunks.add(step);
            } else {
                inside.add(step);
            }
        }
    }
    faces.release();
    world.claim(Topic.world, "The glowing air's light on the ground is a property of where a face is: on open ground around Worlds' start, up-facing faces a cell apart on either side of a node border, or of a chunk border, receive light that differs by no more than it does between neighbouring faces inside one chunk.", nodes.count >= LEAST_BORDERS && chunks.count >= LEAST_BORDERS && inside.count > 0 && !(nodes.largest > inside.largest) && !(chunks.largest > inside.largest), Measure.of("glowing airs gathered", lit.count), Measure.of("ground faces found", found), Measure.of("level pairs", level),Measure.of("node borders crossed", nodes.count), Measure.of("largest difference across a node border", nodes.largest), Measure.of("mean across a node border", nodes.mean()), Measure.of("chunk borders crossed", chunks.count), Measure.of("largest difference across a chunk border", chunks.largest), Measure.of("mean across a chunk border", chunks.mean()), Measure.of("neighbours inside a chunk", inside.count), Measure.of("largest difference inside a chunk", inside.largest), Measure.of("mean inside a chunk", inside.mean()));
}

enum float CORNER_REACH = 1.4f;
enum float TREE_APPROACH = 0.6f;
enum float CORNER_GENERATED = 3.2f;
enum double CORNER_QUANTUM_CELLS = 16;
enum double CORNER_APART_CELLS = 64;
enum double SAME_FACING = 1 - 1e-4;
enum uint CORNER_SKY_STEPS = 1;
enum double REGIONS_OFF_SHARE = 0.01;
enum uint LEVEL_PAIRS = 3;
enum uint MEETING_KINDS = 3;

enum Meeting : ubyte {
    chunkBorder,
    chunkCorner,
    nodeBorder,
}

struct CornerKey {
    int x;
    int y;
    int z;

    size_t toHash() const {
        return cast(size_t)(cast(uint) x * 73856093u ^ cast(uint) y * 19349663u ^ cast(uint) z * 83492791u);
    }
}

struct CornerLight {
    Vec4!double point;
    Vec4!double facing;
    ChunkSlot chunk;
    Level level;
    uint sky;
    MaybeIndex!uint next;
}

struct CornerTally {
    FaceSteps sky;
}

struct RegionLight {
    import client.meshing : CORNERS_PER_FACE, FaceCorner, SKY_BITS, SKY_MOST, SKY_REGIONS, faceCornerOf, isShared, reflectedLuminanceOf;

    double[SKY_REGIONS] sky = 0;
    double[SKY_REGIONS] lamp = 0;
    uint[SKY_REGIONS] corners;
    uint[SKY_REGIONS] unshared;

    static RegionLight of(const(Quad)[] quads, ubyte dimension) {
        RegionLight made;
        foreach (ref quad; quads) {
            double lamp = reflectedLuminanceOf(quad.light);
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                FaceCorner at = faceCornerOf(quad.posAxis, corner);
                made.sky[at.region] += (quad.sky >> (SKY_BITS * corner)) & SKY_MOST;
                made.lamp[at.region] += lamp;
                made.corners[at.region] += 1;
                if (!isShared(dimension, at.at, quad.axis())) {
                    made.unshared[at.region] += 1;
                }
            }
        }
        return made;
    }

    double skyAt(size_t region) const {
        return sky[region] / corners[region];
    }

    double lampAt(size_t region) const {
        return lamp[region] / corners[region];
    }
}

struct SharedCorners {
    Array!CornerLight corners;
    HashMap!(CornerKey, uint) heads;
    CornerTally[MEETING_KINDS * LEVEL_PAIRS] tallies;
    FaceSteps regions;
    uint regionsOff;
    const(Graph)* graph;
    double quantum;
    double apart;

    void addRegions(ref const RegionLight fine, ref const RegionLight coarse) {
        import client.meshing : SKY_REGIONS;
        foreach (region; 0 .. SKY_REGIONS) {
            if (fine.corners[region] > 0 && coarse.corners[region] > 0 && coarse.unshared[region] > 0) {
                double apart = fabs(fine.skyAt(region) - coarse.skyAt(region));
                regions.add(apart);
                if (apart > CORNER_SKY_STEPS) {
                    regionsOff += 1;
                }
            }
        }
    }

    CornerKey keyOf(Vec4!double point) const {
        return CornerKey(cast(int) floor(point.c[0] / quantum), cast(int) floor(point.c[1] / quantum), cast(int) floor(point.c[2] / quantum));
    }

    void add(CornerLight corner) {
        CornerKey key = keyOf(corner.point);
        foreach (dz; -1 .. 2) {
            foreach (dy; -1 .. 2) {
                foreach (dx; -1 .. 2) {
                    const(uint)* head = heads.find(CornerKey(key.x + dx, key.y + dy, key.z + dz));
                    if (head !is null) {
                        MaybeIndex!uint at = MaybeIndex!uint.of(*head);
                        while (at.exists) {
                            compare(corners.ptr[at.value], corner);
                            at = corners.ptr[at.value].next;
                        }
                    }
                }
            }
        }
        const(uint)* own = heads.find(key);
        if (own !is null) {
            corner.next = MaybeIndex!uint.of(*own);
        }
        heads.insert(key, cast(uint) corners.length);
        corners.append(corner);
    }

    void compare(ref const CornerLight a, ref const CornerLight b) {
        Vec4!double offset = a.point - b.point;
        if (a.chunk != b.chunk && a.facing.minkowski(b.facing) > SAME_FACING && sqrt(offset.c[0] * offset.c[0] + offset.c[1] * offset.c[1] + offset.c[2] * offset.c[2] + offset.c[3] * offset.c[3]) < apart) {
            uint pair = 0;
            if (a.level == Level.coarse) {
                pair += 1;
            }
            if (b.level == Level.coarse) {
                pair += 1;
            }
            Meeting meeting = Meeting.nodeBorder;
            if (a.chunk.slot == b.chunk.slot && isChunkNeighbor(*graph, a.chunk, b.chunk)) {
                meeting = Meeting.chunkBorder;
            } else if (a.chunk.slot == b.chunk.slot) {
                meeting = Meeting.chunkCorner;
            }
            CornerTally* tally = &tallies[meeting * LEVEL_PAIRS + pair];
            tally.sky.add(fabs(cast(double) a.sky - cast(double) b.sky));
        }
    }

    void clear() {
        corners.clear();
        heads.clear();
    }

    void release() {
        corners.release();
        heads.release();
    }
}

bool isChunkNeighbor(ref const Graph graph, ChunkSlot chunk, ChunkSlot other) {
    import common.neighbors : chunkNeighborSlot;
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot beside = graph.chunkNeighborSlot(chunk, direction);
        if (beside.exists && beside.value == other) {
            return true;
        }
    }
    return false;
}

RegionLight addChunkCorners(ref Graph graph, ref SharedCorners found, ref Mesher mesher, ChunkSlot chunk, Level level, Moved!double toBase) {
    import client.meshing : COARSE_BIT, SKY_BITS, SKY_MOST;
    import common.node : COARSE_SCALE;
    import geometry.lorentz : Mat4;
    Mat4!float shape = cubeToNode(chunk.corner);
    const(Quad)[] quads = mesher.mesh(graph, chunk, level).quads;
    foreach (ref quad; quads) {
        size_t axis = quad.axis();
        int scale = 1;
        if ((quad.posAxis >> AXIS_SHIFT & COARSE_BIT) != 0) {
            scale = COARSE_SCALE;
        }
        double sign = -1;
        if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) != 0) {
            sign = 1;
        }
        foreach (corner; 0 .. 4) {
            Vec3!int at = quad.voxel();
            at[(axis + 1) % 3] += cast(int)(corner & 1) * scale;
            at[(axis + 2) % 3] += cast(int)(corner >> 1) * scale;
            Vec4!double point = (shape * Vec4!float([graph.layout.gridToCube(at.x), graph.layout.gridToCube(at.y), graph.layout.gridToCube(at.z), 1])).as!double();
            point = point * (1 / sqrt(-point.minkowski(point)));
            Vec4!double[3] along;
            foreach (each; 0 .. 3) {
                Vec4!float unit;
                unit.c[each] = 1;
                Vec4!double toward = (shape * unit).as!double();
                along[each] = toward + point * toward.minkowski(point);
            }
            Vec4!double first = along[(axis + 1) % 3];
            Vec4!double second = along[(axis + 2) % 3];
            second = second - first * (second.minkowski(first) / first.minkowski(first));
            Vec4!double facing = along[axis] - first * (along[axis].minkowski(first) / first.minkowski(first)) - second * (along[axis].minkowski(second) / second.minkowski(second));
            facing = facing * (sign / sqrt(facing.minkowski(facing)));
            uint sky = (quad.sky >> (SKY_BITS * corner)) & SKY_MOST;
            found.add(CornerLight(toBase * point, toBase * facing, chunk, level, sky, MaybeIndex!uint.init));
        }
    }
    return RegionLight.of(quads, graph.layout.dimension);
}

uint gatherSharedCorners(ref Script world, ref SharedCorners found, float reach) {
    Graph* graph = &world.game.world.graph;
    Position start = world.game.world.cameraPosition;
    world.game.generateWithin(start, Length(CORNER_GENERATED));
    uint baseSlot = graph.slotOf(start.node).value;
    Vec4!double eye = (start.local * Point!float.origin()).v.as!double();
    Mesher mesher;
    mesher.setup(graph.layout.dimension);
    found.clear();
    uint chunks = 0;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.chunks.has(chunk.slot) && graph.chunks.at(chunk).state == ChunkState.populated && !graph.chunks.at(chunk).voxels.isOpaqueFill()) {
            Moved!double toBase = graph.ownView.nodeToNode(chunk.slot, baseSlot).as!double();
            float middle = graph.layout.gridToCube(graph.layout.dimension * 0.5f);
            Vec4!double center = toBase * (cubeToNode(chunk.corner) * Vec4!float([middle, middle, middle, 1])).as!double();
            center = center * (1 / sqrt(-center.minkowski(center)));
            if (acosh(higherOf(-center.minkowski(eye), 1.0)) < reach) {
                RegionLight fine = addChunkCorners(*graph, found, mesher, chunk, Level.fine, toBase);
                RegionLight coarse = addChunkCorners(*graph, found, mesher, chunk, Level.coarse, toBase);
                found.addRegions(fine, coarse);
                chunks += 1;
            }
        }
    }
    mesher.release();
    return chunks;
}

void lightCorners(ref Script world) {
    import app.scripts.views : valleyFloor;
    import client.structures : cellLengthOf;
    SharedCorners found;
    valleyFloor(world);
    if (!world.isFailed) {
        double cell = cellLengthOf(world.game.world.graph.layout);
        found.graph = &world.game.world.graph;
        found.quantum = cell / CORNER_QUANTUM_CELLS;
        found.apart = cell / CORNER_APART_CELLS;
        uint chunks = gatherSharedCorners(world, found, CORNER_REACH);
        walk.spawn(world);
        world.step();
        chunks += gatherSharedCorners(world, found, CORNER_REACH);
        world.mode(MovementMode.noclip);
        world.press(TREE_APPROACH / walk.NOCLIP_SPEED, Key.forward);
        world.step();
        chunks += gatherSharedCorners(world, found, CORNER_REACH);
        bool agrees = !world.isFailed;
        foreach (meeting; 0 .. MEETING_KINDS) {
            if (found.tallies[meeting * LEVEL_PAIRS].sky.count == 0) {
                agrees = false;
            }
        }
        foreach (index, ref tally; found.tallies) {
            if (index % LEVEL_PAIRS != 1 && tally.sky.largest > CORNER_SKY_STEPS) {
                agrees = false;
            }
        }
        if (found.regions.count == 0 || found.regionsOff > REGIONS_OFF_SHARE * found.regions.count) {
            agrees = false;
        }
        const(CornerTally)[] within = found.tallies[Meeting.chunkBorder * LEVEL_PAIRS .. (Meeting.chunkBorder + 1) * LEVEL_PAIRS];
        const(CornerTally)[] corners = found.tallies[Meeting.chunkCorner * LEVEL_PAIRS .. (Meeting.chunkCorner + 1) * LEVEL_PAIRS];
        const(CornerTally)[] nodes = found.tallies[Meeting.nodeBorder * LEVEL_PAIRS .. (Meeting.nodeBorder + 1) * LEVEL_PAIRS];
        world.claim(Topic.world, "Corner light is a property of the point, and a coarse mesh shows its fine surface's light: where two chunks' faces meet with one orientation, at Worlds' start, by the great tree and in a valley, both store one sky share within its 8-bit step when both are fine or both coarse; a coarse mesh's mean sky share per 6-block region and facing is its fine mesh's within that step in all but a hundredth of regions with unshared corners.", agrees, Measure.of("chunks meshed", chunks), Measure.of("regions compared, fine against coarse", found.regions.count), Measure.of("regions differing by more than a step", found.regionsOff), Measure.of("largest difference of a region's mean sky share in steps", found.regions.largest), Measure.of("mean", found.regions.mean()),
            Measure.of("chunk border fine/fine corners", within[0].sky.count), Measure.of("largest sky difference in steps", within[0].sky.largest), Measure.of("mean", within[0].sky.mean()), Measure.of("fine/coarse corners", within[1].sky.count), Measure.of("largest", within[1].sky.largest), Measure.of("mean", within[1].sky.mean()), Measure.of("coarse/coarse corners", within[2].sky.count), Measure.of("largest", within[2].sky.largest), Measure.of("mean", within[2].sky.mean()),
            Measure.of("corner-to-corner fine/fine corners", corners[0].sky.count), Measure.of("largest", corners[0].sky.largest), Measure.of("mean", corners[0].sky.mean()), Measure.of("fine/coarse corners", corners[1].sky.count), Measure.of("largest", corners[1].sky.largest), Measure.of("mean", corners[1].sky.mean()), Measure.of("coarse/coarse corners", corners[2].sky.count), Measure.of("largest", corners[2].sky.largest), Measure.of("mean", corners[2].sky.mean()),
            Measure.of("node border fine/fine corners", nodes[0].sky.count), Measure.of("largest", nodes[0].sky.largest), Measure.of("mean", nodes[0].sky.mean()), Measure.of("fine/coarse corners", nodes[1].sky.count), Measure.of("largest", nodes[1].sky.largest), Measure.of("mean", nodes[1].sky.mean()), Measure.of("coarse/coarse corners", nodes[2].sky.count), Measure.of("largest", nodes[2].sky.largest), Measure.of("mean", nodes[2].sky.mean()));
    }
    found.release();
}

enum float DECK_LIT_MOST = 0.1f;
enum float DECK_DISC_AGREES = 0.25f;
enum uint OPEN_SKY_RINGS = 4096;
enum uint OPEN_SKY_TURNS = 16;

double openSkyAbout(ref const LitAirs lit, Vec4!double eye, double turned) {
    import client.airlight : LUMA, orthogonalTo, radianceAlong, shareAt, upAt;
    double light = 0;
    foreach (index, ref glowing; lit.airs[0 .. lit.count]) {
        double share = shareAt(lit, index, eye);
        if (share > 0) {
            Vec4!double facing = upAt(glowing.normal, eye) * turned;
            Vec4!double across = orthogonalTo(eye, facing, Vec4!double.init);
            Vec4!double beside = orthogonalTo(eye, facing, across);
            double sum = 0;
            foreach (ring; 0 .. OPEN_SKY_RINGS) {
                foreach (turn; 0 .. OPEN_SKY_TURNS) {
                    double spread = sqrt((ring + 0.5) / OPEN_SKY_RINGS);
                    double angle = 2 * PI * (turn + 0.5) / OPEN_SKY_TURNS;
                    Vec4!double heading = across * (spread * cos(angle)) + beside * (spread * sin(angle)) + facing * sqrt(1 - spread * spread);
                    double[3] radiance = radianceAlong(glowing, eye, heading);
                    sum += LUMA[0] * radiance[0] + LUMA[1] * radiance[1] + LUMA[2] * radiance[2];
                }
            }
            light += share * sum / (OPEN_SKY_RINGS * OPEN_SKY_TURNS);
        }
    }
    return light;
}

void lightTreeDeck(ref Script world) {
    import client.airlight : AirTables, AirUniforms, FACING_SAMPLES, LitAirs, isGroundAir, shareAt, skyAt;
    import core.stdc.math : asinh;
    canopy.ladderView(world);
    if (!world.isFailed) {
        Position at = world.game.world.cameraPosition;
        Vec4!double eye = (at.local * Point!float.origin()).v.as!double();
        LitAirs lit = litAirsIn(world.game.world, at, Moved!double.identity());
        world.check(lit.count > 0 && lit.airs[0].ground == ROOT, "Worlds' own glowing air does not light the deck's node");
        if (!world.isFailed) {
            AirTables tables;
            AirUniforms airs = airUniformsOf(tables, lit);
            float up = skyAt(lit, airs, eye, 0);
            float down = skyAt(lit, airs, eye, FACING_SAMPLES - 1);
            double predictedUp = openSkyAbout(lit, eye, 1);
            double predictedDown = openSkyAbout(lit, eye, -1);
            LitAirs worlds;
            worlds.eye = lit.eye;
            worlds.airs[0] = lit.airs[0];
            worlds.count = 1;
            AirTables worldsTables;
            AirUniforms worldsAirs = airUniformsOf(worldsTables, worlds);
            float worldsUp = skyAt(worlds, worldsAirs, eye, 0);
            float worldsDown = skyAt(worlds, worldsAirs, eye, FACING_SAMPLES - 1);
            double worldsPredictedUp = openSkyAbout(worlds, eye, 1);
            double worldsPredictedDown = openSkyAbout(worlds, eye, -1);
            float overWorlds = cast(float) asinh(lit.airs[0].normal.minkowski(eye));
            float worldsTop = cast(float) asinh(lit.airs[0].top);
            Maybe!size_t governing;
            foreach (index, ref glowing; lit.airs[0 .. lit.count]) {
                if (isGroundAir(glowing) && shareAt(lit, index, eye) > 0) {
                    governing = Maybe!size_t.of(index);
                }
            }
            const(char)[] ground = world.game.world.graph.structures.blueprint.look.name;
            float overGround = overWorlds;
            float bottom = cast(float) asinh(lit.airs[0].bottom);
            float top = worldsTop;
            if (governing.exists) {
                const(Horospheres)* horospheres = &world.game.world.graph.horospheres;
                ground = horospheres.kinds.ptr[horospheres.horosphere(lit.airs[governing.value].ground).kind].look.name;
                overGround = cast(float) asinh(lit.airs[governing.value].normal.minkowski(eye));
                bottom = cast(float) asinh(lit.airs[governing.value].bottom);
                top = cast(float) asinh(lit.airs[governing.value].top);
            }
            bool agrees = fabs(up - predictedUp) < OWN_AIR_TOLERANCE && fabs(down - predictedDown) < OWN_AIR_TOLERANCE;
            bool aboveWorlds = overWorlds > worldsTop && !(worldsUp > 0) && !(worldsPredictedUp > 0) && worldsDown < DECK_LIT_MOST && worldsPredictedDown > 0 && fabs(worldsDown / worldsPredictedDown - 1) < DECK_DISC_AGREES;
            world.claim(Topic.world, "A great tree's deck is lit by the glowing airs that govern it: the light on a face turned up and on one turned down equals, within 0.08, the light of those airs' radiance along open rays about each face; the deck stands above Worlds' own band, which alone gives a face turned up nothing and one turned down a little from the small disc below, within a quarter of the light its radiance predicts.",agrees && aboveWorlds, Measure.of("air governing the deck", ground), Measure.of("deck over that ground's plane", overGround), Measure.of("its band from", bottom), Measure.of("to", top), Measure.of("light on a face turned up", up), Measure.of("predicted from the airs' radiance", cast(float) predictedUp), Measure.of("on a face turned down", down), Measure.of("predicted", cast(float) predictedDown), Measure.of("deck over Worlds' plane", overWorlds), Measure.of("top of Worlds' band", worldsTop), Measure.of("Worlds' band alone, on a face turned up", worldsUp), Measure.of("predicted", cast(float) worldsPredictedUp), Measure.of("on a face turned down", worldsDown), Measure.of("predicted", cast(float) worldsPredictedDown));
        }
    }
}

enum string BARREN_GROUND = "base:granite";

uint barrenAround(ref Script world, Placement plant) {
    uint turned = 0;
    Maybe!Direction down;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(plant, direction);
        if (!down.exists && beside.exists && beside.value.material != Material.none) {
            down = Maybe!Direction.of(direction);
        }
    }
    if (down.exists) {
        Maybe!Held under = world.game.heldBeside(plant, down.value);
        if (world.game.world.setVoxel(under.value.at.chunk, under.value.at.coords, materialNamed(BARREN_GROUND))) {
            turned += 1;
        }
        foreach (side; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(plant, side);
            if (side.axis != down.value.axis && beside.exists) {
                Maybe!Held below = world.game.heldBeside(beside.value.at, down.value);
                if (below.exists && world.game.world.setVoxel(below.value.at.chunk, below.value.at.coords, materialNamed(BARREN_GROUND))) {
                    turned += 1;
                }
            }
        }
    }
    return turned;
}

void geneSeedbed(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 1, Lineage([35, 36, 37, 38]), GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.placeBlock(), "planting did not use the flower");
    if (!world.isFailed) {
        uint turned = barrenAround(world, spot.value);
        world.wait(GROWN_SECONDS.value * LIFE_GROWINGS + SPREAD_MARGIN);
        ubyte dimension = world.game.world.graph.layout.dimension;
        Maybe!Material there = world.game.materialAt(spot.value.chunk, cast(uint) cellIndex(dimension, spot.value.coords.x, spot.value.coords.y, spot.value.coords.z));
        bool died = there.exists && there.value == Material.none;
        world.claim(Topic.plants, "A plant sows only the ground it grows on: a flower whose own ground and the ground beside it are granite dies at the end of its life and leaves no seedling.", turned == 5 && died && plantedCount(world) == 0, Measure.of("ground blocks turned to granite", turned), Measure.of("planted plants left after its life", plantedCount(world)));
    }
}

enum uint SPREAD_LIVES = 3;
enum double SPREAD_MARGIN = 5;

uint plantedCount(ref Script world) {
    uint count = 0;
    foreach (ref const chunk, ref edits; world.game.world.graph.edits.chunks) {
        foreach (ref record; edits.records.slice()) {
            if (record.tag == PLANTED_RECORD) {
                count += 1;
            }
        }
    }
    return count;
}

void geneSpread(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 1, genes, GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.placeBlock(), "planting did not use the flower");
    if (!world.isFailed) {
        double life = GROWN_SECONDS.value * LIFE_GROWINGS;
        world.wait(life - SPREAD_MARGIN);
        ubyte dimension = world.game.world.graph.layout.dimension;
        Maybe!Material there = world.game.materialAt(spot.value.chunk, cast(uint) cellIndex(dimension, spot.value.coords.x, spot.value.coords.y, spot.value.coords.z));
        bool standing = there.exists && there.value == materialNamed("base:flower");
        world.wait(2 * SPREAD_MARGIN);
        uint afterOne = plantedCount(world);
        world.wait(life * (SPREAD_LIVES - 1));
        uint afterMany = plantedCount(world);
        world.claim(Topic.plants, "A planted plant lives two growing times, then dies and sows the ground beside it, so a planting spreads across the ground it stands on.", standing && afterOne >= 1 && afterMany > afterOne, Measure.of("seconds of a life in plain air", life), Measure.of("planted plants after one life", afterOne), Measure.of("after three lives", afterMany));
    }
}

void geneWild(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.game.world.setVoxel(spot.value.chunk, spot.value.coords, materialNamed("base:flower")), "could not set a flower into the world");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.growth == Ripeness.wild, "a flower that nobody planted does not read as wild");
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    float fit = expressionIn(materialNamed("base:flower"), world.game.world.graph.stateAt(slot).climate.climate());
    world.check(world.breakBlock(), "could not break the wild flower");
    uint gathered = world.game.inventory.countOf(named("base:flower"));
    world.claim(Topic.plants, "Breaking a plant that nobody planted gives one of itself.", gathered == 1, Measure.of("yielded", gathered), Measure.of("a ripe planted one would yield here", 1 + cast(uint) roundf(MOST_EXTRA_YIELD * fit)));
}

enum double HALF_EAT_SECONDS = 0.5;
enum float EATEN_TOLERANCE = 0.01f;

bool notedSince(ref Script world, NoteKind kind, Time since) {
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == kind && !(world.game.notes.ptr[index].at < since))) {
        index += 1;
    }
    return index < world.game.notes.length;
}

void plantEat(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(named("base:flower"), 2);
    world.material(1);
    Time tried = world.time();
    world.check(!world.eat() && toldSince(world, Told.noGenes, tried), "ate a flower with no genes of its own");
    Lineage genes = Lineage([51, 52, 53, 54]);
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 2, genes, GROUND_BRED);
    world.pressed(EAT.name);
    world.wait(HALF_EAT_SECONDS);
    world.released(EAT.name);
    world.step();
    world.check(world.game.inventory.slots[0].count == 2 && world.game.organism.body.count == 0, "letting go of eat after %.1f s still ate", HALF_EAT_SECONDS);
    Mixture made = mixtureOf(materialNamed("base:flower"), genes);
    world.check(world.eat() && world.game.inventory.slots[0].count == 1 && world.game.organism.body.count == made.count, "holding eat did not eat one flower: %u left, %u molecules in the body, %u in its mixture", world.game.inventory.slots[0].count, world.game.organism.body.count, made.count);
    if (!world.isFailed) {
        const(Body)* body = &world.game.organism.body;
        float eaten = 0;
        uint matched = 0;
        foreach (held; 0 .. body.count) {
            float amount = body.species[held].gut.value + body.species[held].blood.value;
            eaten += amount;
            foreach (index; 0 .. made.count) {
                if (body.species[held].molecule == made.molecules[index] && fabs(amount - PLANT_DOSE.value * made.shares[index]) < EATEN_TOLERANCE) {
                    matched += 1;
                }
            }
        }
        world.link(Topic.plants, Topic.body, "Eating a living block puts one dose of what its genes make into the body: the compound at the end of its pathway and any related compounds its leaky enzymes leave, each by its share.", matched == made.count && fabs(eaten - PLANT_DOSE.value) < EATEN_TOLERANCE, Measure.of("compounds in its mixture", made.count), Measure.of("amount in the body", eaten), Measure.of("one dose", PLANT_DOSE.value));
    }
    world.game.inventory.slots[1] = Stack(named("base:basalt"), 1);
    world.material(2);
    tried = world.time();
    uint held = world.game.inventory.slots[1].count;
    world.pressed(EAT.name);
    world.step();
    bool told = toldSince(world, Told.nothingToEat, tried);
    world.released(EAT.name);
    world.check(told && world.game.inventory.slots[1].count == held, "ate something that is not living");
}

enum uint MIXTURE_GENOMES = 81;
enum ulong MIXTURE_SALT = 0x4D49_5854;

void plantMixtures(ref Script world) {
    uint[MOST_MIXED + 1] sizes;
    SplitMix draw = SplitMix(MIXTURE_SALT);
    foreach (_; 0 .. MIXTURE_GENOMES) {
        Lineage genes;
        foreach (ref seed; genes.seeds) {
            seed = draw.next();
        }
        sizes[mixtureOf(materialNamed("base:flower"), genes).count] += 1;
    }
    world.claim(Topic.plants, "A plant makes one compound or a few related ones: among wild flowers most make one, some also leave a precursor behind, and a few leave two.", sizes[1] > sizes[2] && sizes[2] > 0 && sizes[3] > 0, Measure.of("flowers", MIXTURE_GENOMES), Measure.of("making one", sizes[1]), Measure.of("making two", sizes[2]), Measure.of("making three", sizes[3]));
}

uint stacksOf(ref Script world, Item item) {
    uint held = 0;
    foreach (ref stack; world.game.inventory.slots) {
        if (!stack.isEmpty && stack.item == item) {
            held += 1;
        }
    }
    return held;
}

void geneUnsorted(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item flower = named("base:flower");
    Stack first = Stack.ofLiving(flower, 2, Lineage([61, 62, 63, 64]), GROUND_BRED);
    Stack second = Stack.ofLiving(flower, 3, Lineage([71, 72, 73, 74]), GROUND_BRED);
    world.game.store(first);
    world.game.store(second);
    world.game.keepCompound(productOf(materialNamed("base:flower"), first.strains[0].genes), extractOf(PRESS_EXTRACT), 0);
    uint together = stacksOf(world, flower);
    world.claim(Topic.plants, "Plants of one kind share a stack, identified or not, and each strain keeps its own genes inside it.", together == 1 && world.game.inventory.countOfKind(first) == 2 && world.game.inventory.countOfKind(second) == 3, Measure.of("stacks held", together), Measure.of("of the first strain", world.game.inventory.countOfKind(first)), Measure.of("of the second strain", world.game.inventory.countOfKind(second)));
    world.game.openScreen(Screen.character);
    UiAction bundle = {kind: UiKind.slot, index: 0};
    bool turned = world.game.turnBundleAt(Maybe!UiAction.of(bundle), Cycle.ahead);
    world.game.apply(bundle, Click.secondary);
    Stack lifted = world.game.carried;
    world.claim(Topic.plants, "A bundle is picked from by turning it and then lifting what is on top: turned once and right-clicked, it gives up the whole second strain and keeps the first.", turned && lifted.strainCount == 1 && lifted.count == 3 && lifted.strains[0].genes.seeds == second.strains[0].genes.seeds && world.game.inventory.slots[0].count == 2, Measure.of("lifted out", lifted.count), Measure.of("left in the bundle", world.game.inventory.slots[0].count));
}

void uiKeys(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make();
    string inventory = ACTIONS[Action.inventory].key;
    controls.keyDown(world.game, inventory, KeyStroke.first);
    UiAction shown = {kind: UiKind.sheet, index: sheetNamed(BODY_SHEET)};
    world.game.apply(shown, Click.primary);
    controls.keyDown(world.game, inventory, KeyStroke.first);
    bool closedByKey = world.game.screen == Screen.none;
    controls.keyDown(world.game, inventory, KeyStroke.first);
    bool backToInventory = world.game.screen == Screen.character && world.game.sheet == sheetNamed(INVENTORY_SHEET);
    world.claim(Topic.screens, "The key that opens the inventory closes it, and opens it again on the inventory, whatever tab was shown last.", closedByKey && backToInventory);
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    controls.keyDown(world.game, ACTIONS[Action.journal].key, KeyStroke.first);
    bool journal = world.game.screen == Screen.journal;
    Request closed = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    Request asked = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    world.claim(Topic.screens, "Escape closes an open screen, and pressed again with none open, it asks for the menu.", journal && closed == Request.nothing && world.game.screen == Screen.none && asked == Request.menu);
    world.game.openScreen(Screen.menu);
    world.game.worlds.stage = MenuStage.opening;
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    controls.keyDown(world.game, inventory, KeyStroke.first);
    UiAction closing = {kind: UiKind.close};
    world.game.apply(closing, Click.primary);
    bool kept = world.game.screen == Screen.menu;
    world.game.worlds.stage = MenuStage.playing;
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    world.claim(Topic.screens, "The opening menu, with no world behind it, does not close to nothing; the menu over a world closes with Escape.", kept && world.game.screen == Screen.none);
}

enum double SCREEN_WALK_SECONDS = 1;
enum float SCREEN_DRIFT = 1e-3f;
enum uint PACK_SLOT = HOTBAR_SLOTS + 3;

void uiScreenHolds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.open(Screen.character);
    float start = world.traveled().value;
    world.press(SCREEN_WALK_SECONDS, Key.forward);
    float walked = world.traveled().value - start;
    world.claim(Topic.screens, "The body stands still while the inventory is open, though a movement key is held.", walked < SCREEN_DRIFT, Measure.of("walked while it was open", walked));
    Stack first = world.game.inventory.slots[0];
    UiAction pick = {kind: UiKind.slot, index: 0};
    world.game.apply(pick, Click.primary);
    bool picked = world.game.inventory.slots[0].isEmpty && world.game.carried == first;
    UiAction drop = {kind: UiKind.slot, index: PACK_SLOT};
    world.game.apply(drop, Click.secondary);
    uint putOne = world.game.inventory.slots[PACK_SLOT].count;
    uint leftCarried = world.game.carried.count;
    UiAction closing = {kind: UiKind.close};
    world.game.apply(closing, Click.primary);
    world.claim(Topic.screens, "A click picks up a slot's stack, a right click puts one of what is carried into a slot, and closing the inventory puts back what is still carried.", picked && putOne == 1 && leftCarried == first.count - 1 && world.game.carried.isEmpty && world.game.inventory.countOf(first.item) == first.count, Measure.of("put by the right click", putOne), Measure.of("still carried", leftCarried), Measure.of("held after closing", world.game.inventory.countOf(first.item)), Measure.of("held before", first.count));
    walk.forward(world, SCREEN_WALK_SECONDS, LEAST_FREE_FRACTION);
}

void uiCatalog(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    world.game.inventory = Inventory.init;
    world.open(Screen.character);
    UiAction catalog = {kind: UiKind.sheet, index: sheetNamed(CATALOG_SHEET)};
    world.game.apply(catalog, Click.primary);
    Item lab = named("pharmacology:lab");
    UiAction take = {kind: UiKind.takeItem, index: lab.id};
    world.game.apply(take, Click.primary);
    world.check(world.game.sheet == sheetNamed(CATALOG_SHEET) && world.game.carried == Stack(lab, STACK_LIMIT), "the catalog gave %u of item %u, not a stack of labs", world.game.carried.count, world.game.carried.item.id);
    UiAction drop = {kind: UiKind.slot, index: PACK_SLOT};
    world.game.apply(drop, Click.primary);
    Item syringe = named("pharmacology:syringe");
    UiAction one = {kind: UiKind.takeItem, index: syringe.id};
    world.game.apply(one, Click.secondary);
    world.check(world.game.inventory.slots[PACK_SLOT] == Stack(lab, STACK_LIMIT) && world.game.carried == Stack(syringe, 1), "dropping the labs and taking one syringe left %u in the slot and %u carried", world.game.inventory.slots[PACK_SLOT].count, world.game.carried.count);
    Hud hud;
    Controls controls = Controls.make();
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint offered = hotspotsOf(hud, UiKind.takeItem);
    Item water = named("base:water");
    UiAction drink = {kind: UiKind.takeItem, index: water.id};
    world.game.apply(drink, Click.primary);
    uint states = 0;
    foreach (id; 1 .. materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (restingForm(material) != material) {
            states += 1;
        }
    }
    world.claim(Topic.screens, "The creative catalog offers every block and every ware there is, fluids and hidden blocks among them, and no block that is only a state another block is in, such as a lever that is on.", states > 0 && offered == itemCount() - 1 - states && world.game.carried == Stack(water, STACK_LIMIT), Measure.of("items offered", offered), Measure.of("items there are", itemCount() - 1), Measure.of("states among them", states), Measure.of("water taken", world.game.carried.count));
    uint unmarked = 0;
    foreach (id; 1 .. itemCount()) {
        if (iconOf(Item(cast(ushort) id)) == Icon.none) {
            unmarked += 1;
        }
    }
    world.claim(Topic.screens, "Every block and every ware has an icon that tells its kind.", unmarked == 0, Measure.of("items", itemCount() - 1), Measure.of("without one", unmarked));
    hud.release();
}

void uiTrash(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = named("base:wood-planks");
    Stack thrown = Stack(planks, STACK_LIMIT);
    UiAction slot = {kind: UiKind.slot, index: 0};
    UiAction trash = {kind: UiKind.trashSlot};
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = thrown;
    world.game.openScreen(Screen.character);
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    bool held = world.game.trash == thrown && world.game.carried.isEmpty && world.game.inventory.countOf(planks) == 0;
    world.game.apply(trash, Click.quick);
    uint back = world.game.inventory.countOf(planks);
    world.claim(Topic.screens, "What is put in the trash can be taken back out while the inventory is open.", held && back == STACK_LIMIT && world.game.trash.isEmpty, Measure.of("put in", thrown.count), Measure.of("taken back", back));
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    world.game.apply(actOn(&clearTrash, 0), Click.primary);
    bool cleared = world.game.trash.isEmpty && world.game.inventory.countOf(planks) == 0 && world.game.screen == Screen.character;
    world.game.inventory.slots[0] = thrown;
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    world.game.leaveScreen();
    bool closed = world.game.trash.isEmpty && world.game.inventory.countOf(planks) == 0;
    world.claim(Topic.screens, "What is in the trash is destroyed by the button beside it, and by closing the inventory.", cleared && closed, Measure.of("left after the button", cast(int) !cleared), Measure.of("left after closing", cast(int) !closed));
}

void creativePick(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make();
    world.game.rules = Rules.creative;
    world.look(degrees(0), degrees(PICK_PITCH));
    world.step();
    Maybe!Material ground = world.targetMaterial();
    world.check(ground.exists, "looking at the ground finds no block");
    if (!world.isFailed) {
        world.game.inventory = Inventory.init;
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        bool picked = world.game.inventory.held() == itemOf(ground.value);
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        uint stacks = 0;
        foreach (ref stack; world.game.inventory.slots) {
            if (!stack.isEmpty) {
                stacks += 1;
            }
        }
        Maybe!GraphCastHit hit = world.game.world.castCenterRay();
        world.game.world.setVoxel(hit.value.chunk, hit.value.voxelCoords, materialNamed("game:lever-on"));
        world.step();
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        bool rested = world.game.inventory.held() == named("game:lever");
        world.claim(Topic.blocks, "In creative the middle mouse button puts the block that is looked at in the hand, once however often it is pressed, and a block in a state gives the block it rests as.", picked && stacks == 1 && rested, Measure.of("stacks after picking twice", stacks), Measure.of("a lever that is on gave a lever", cast(int) rested));
        world.game.rules = Rules.survival;
        world.game.inventory = Inventory.init;
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        world.claim(Topic.blocks, "In survival the middle mouse button gives no block.", world.game.inventory.held().kind == ItemKind.nothing, Measure.of("blocks held", world.game.inventory.slots[0].count));
    }
}

enum double PICK_PITCH = 60;
enum string PICK_KEY = "button2";

enum uint LEAST_SIGHTS = 27;
enum size_t SIGHT_REPORT_CAPACITY = 900;

struct Evidence {
    string title;
    string block;
}

immutable Evidence[5] SIGHT_EVIDENCE = [Evidence("a buried bunker", "game:sieve"), Evidence("a buried lab", "pharmacology:lab"), Evidence("a crystal geode", "worlds:crystal"), Evidence("a ruin on bottom rock", "worlds:crystal"), Evidence("a watchtower", "worlds:watch-lamp")];

uint sightTitled(ref Script world, const(char)[] title) {
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != title) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "the world declares no sight called %.*s", cast(int) title.length, title.ptr);
    return index;
}

bool hasEvidence(ref Script world, const(char)[] title) {
    size_t index = 0;
    while (index < SIGHT_EVIDENCE.length && SIGHT_EVIDENCE[index].title != title) {
        index += 1;
    }
    return index == SIGHT_EVIDENCE.length || walk.nearestAround(world, world.game.characterState.position, materialNamed(SIGHT_EVIDENCE[index].block)).exists;
}

const(char)* sightShortfall(ref Script world, uint index, Arrival arrival) {
    const(char)[] title = sightAt(world.game.world.graph, index).title;
    if (!goToSight(world.game, index, arrival)) {
        return "found nothing";
    } else if (world.game.isBodyInside(world.game.character.solid)) {
        return "left the body inside rock";
    } else if (arrival == Arrival.upon && nearestGroundTag(world.game) != sightAt(world.game.world.graph, index).ground) {
        return "arrived over another ground";
    } else if (arrival == Arrival.below && !walk.nearestAround(world, world.game.characterState.position, materialNamed("game:collating-desk")).exists) {
        return "has no collating desk near";
    } else if (arrival == Arrival.beside && !hasEvidence(world, title)) {
        return "arrived without what it names";
    } else {
        return null;
    }
}

void creativeSights(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.creative;
    uint declared = sightCount(world.game.world.graph);
    uint wanted = 0;
    uint reached = 0;
    uint longest = 0;
    char[SIGHT_REPORT_CAPACITY] report = 0;
    size_t written = 0;
    foreach (index; 0 .. declared) {
        const(char)[] title = sightAt(world.game.world.graph, index).title;
        Flags!Arrival offered = arrivalsOf(world.game.world.graph, index);
        if (offered == Flags!Arrival.init) {
            written += printed(report[written .. $], "; %.*s offers no way", cast(int) title.length, title.ptr).length;
        }
        foreach (each; 0 .. Arrival.max + 1) {
            if (offered.has(cast(Arrival) each)) {
                wanted += 1;
                const(char)* short_ = sightShortfall(world, index, cast(Arrival) each);
                if (short_ is null) {
                    reached += 1;
                    longest = higherOf(longest, visitOf(world.game, index).corners);
                } else {
                    written += printed(report[written .. $], "; %.*s (way %u) %s", cast(int) title.length, title.ptr, each, short_).length;
                }
            }
        }
    }
    world.check(written == 0, "%.*s", cast(int) written, report.ptr);
    world.claim(Topic.navigation, "In creative every place, structure and kind of ground the default world declares can be gone to from the map, and the body arrives in the open.", declared >= LEAST_SIGHTS && reached == wanted, Measure.of("sights declared", declared), Measure.of("ways to go", wanted), Measure.of("arrived", reached), Measure.of("most corners searched", longest));
    if (!world.isFailed) {
        Hud hud;
        Controls controls = Controls.make();
        world.game.openScreen(Screen.map);
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.game.openScreen(Screen.cheats);
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "The map with everything in the default world listed, and the cheats that open it, fit at every size.", broken == 0, Measure.of("sizes each", SCREEN_SIZES.length), Measure.of("that overran", broken));
        hud.release();
        world.game.rules = Rules.survival;
        world.check(!goToSight(world.game, 0, Arrival.beside), "survival went to a sight");
    }
}

void checkMoon(ref Script world, const(char)[] title, const(char)[] tag) {
    world.game.rules = Rules.creative;
    bool went = goToSight(world.game, sightTitled(world, title), Arrival.beside);
    world.check(went, "could not go to %.*s", cast(int) title.length, title.ptr);
    if (went) {
        world.check(nearestGroundTag(world.game) == KindTag.of(tagNamed(tag)), "going to %.*s did not arrive over its ground", cast(int) title.length, title.ptr);
    }
}

enum double LANDFALL_SECONDS = 4;

void landOn(ref Script world) {
    world.game.rules = Rules.survival;
    world.mode(MovementMode.walk);
    world.wait(LANDFALL_SECONDS);
    world.check(world.isOnGround(), "the body did not come to stand at the foot of the moon's trunk");
}

void glideEnding(ref Script world) {
    world.defaultWorld();
    Insight ochre = insightNamed("ship:ochre-landfall");
    Insight monu = insightNamed("ship:monu-landfall");
    world.wait(1);
    world.check(!world.game.noticed.has(ochre.id) && !world.game.noticed.has(monu.id), "a landfall was learned at the start");
    checkMoon(world, "Ochre, a moon", "ship:ochre");
    if (!world.isFailed) {
        landOn(world);
        bool first = world.game.noticed.has(ochre.id);
        uint early = world.game.inventory.countOf(gliderItem);
        checkMoon(world, "Monu, a moon", "ship:monu");
        if (!world.isFailed) {
            landOn(world);
            uint gliders = world.game.inventory.countOf(gliderItem);
            world.claim(Topic.movement, "A glider is the reward for walking out onto both moons: one landfall alone does not give it, the second puts one in the inventory, and carrying it lets the body glide.", first && early == 0 && world.game.noticed.has(monu.id) && gliders == 1 && world.game.canGlide(), Measure.of("Ochre walked", first), Measure.of("gliders after one moon", early), Measure.of("gliders after both", gliders));
        }
    }
}

enum uint RARITY_CORNERS = 2187;
enum uint RARITY_LIBRARIES = 9;

void libraryRarity(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    KindTag library = KindTag.of(tagNamed("library:library"));
    KindTag stacks = KindTag.of(tagNamed("library:stacks"));
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    uint looked = 0;
    uint libraries = 0;
    uint asked = 0;
    uint over = 0;
    uint shafts = 0;
    uint shafted = 0;
    uint nearest = 0;
    while (looked < RARITY_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        looked += 1;
        if (graph.view.ensureRisingTag(siteOf(corner), ROOT) == library) {
            libraries += 1;
            if (nearest == 0) {
                nearest = looked;
            }
            Maybe!HorosphereId ground = graph.view.ensureHorosphereOver(corner.node, corner.corner, ROOT);
            if (ground.exists && asked < RARITY_LIBRARIES) {
                asked += 1;
                Corners inside = Corners.from(graph.view, graph.horospheres.horosphere(ground.value).foot);
                uint here = 0;
                uint found = 0;
                while (here < MOST_CORNERS_OF_A_GROUND && inside.hasNext()) {
                    SiteFrame on = inside.ensureNext(graph.view);
                    here += 1;
                    if (graph.view.ensureRisingTag(siteOf(on), ground.value) == stacks) {
                        found += 1;
                    }
                }
                inside.release();
                over += here;
                shafts += found;
                if (found > 0) {
                    shafted += 1;
                }
            }
        }
    }
    corners.release();
    world.claim(Topic.structures, "What makes the library's end hard to come across is finding a library: few corners of the ground by the start hold one, while every library searched has a shaft down into its stacks.", asked == RARITY_LIBRARIES && libraries * 27 < looked && shafted == asked,Measure.of("corners of ground", looked), Measure.of("libraries", libraries), Measure.of("corners until the first", nearest), Measure.of("libraries searched", asked), Measure.of("corners on them", over), Measure.of("shafts", shafts), Measure.of("libraries with a shaft", shafted));
}

enum uint MENU_WIDTH = 1280;
enum uint MENU_HEIGHT = 720;
enum string SCENE_PICKED = "tower";

uint hotspotsOf(ref const Hud hud, UiKind kind) {
    uint count = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind) {
            count += 1;
        }
    }
    return count;
}

uint scenesScrolledThrough(ref Script world, ref Hud hud, ref Controls controls) {
    IdSet seen;
    uint count = 0;
    uint below = 1;
    while (below > 0) {
        foreach (ref spot; hud.hotspots.slice()) {
            if (spot.action.kind == UiKind.pickScene && !seen.has(spot.action.index)) {
                seen.set(spot.action.index);
                count += 1;
            }
        }
        below = hud.scrolled[Column.first].below;
        Box scenes = hud.scrolled[Column.first].box;
        hud.pointAt(scenes.x + scenes.w / 2, scenes.y + scenes.h / 2);
        hud.wheel(world.game, Cycle.ahead);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    }
    return count;
}

uint sceneNamed(const(char)[] name) {
    uint index = 0;
    while (index < sceneCount() && sceneNameAt(index) != name) {
        index += 1;
    }
    return index;
}

enum string DEFAULT_WORLD_NAME = "worlds";

void uiScenes(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Hud hud;
    Controls controls = Controls.make();
    world.game.openScreen(Screen.newWorld);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool ready = world.game.worlds.picked.exists && pickWorldName(world.game.worlds.picked.value) == DEFAULT_WORLD_NAME && !world.game.worlds.startAt.exists;
    world.claim(Topic.screens, "Opened, the new-world screen already has the default world picked at its normal start, and offers to start it; other worlds are folded away.", ready && hotspotsOf(hud, UiKind.startWorld) == 1 && hotspotsOf(hud, UiKind.pickWorld) == 0, Measure.of("start buttons", hotspotsOf(hud, UiKind.startWorld)), Measure.of("worlds shown before unfolding", hotspotsOf(hud, UiKind.pickWorld)));
    world.game.apply(actOn(&unfold, Unfolded.otherWorlds), Click.primary);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint worldsListed = hotspotsOf(hud, UiKind.pickWorld);
    uint scenesListed = hotspotsOf(hud, UiKind.pickScene);
    world.claim(Topic.screens, "A new world in survival may be any world and no scene.", worldsListed == worldCount() && scenesListed == 0, Measure.of("worlds listed", worldsListed), Measure.of("worlds registered", worldCount()), Measure.of("scenes listed", scenesListed));
    UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
    world.game.apply(creative, Click.primary);
    world.game.apply(actOn(&unfold, Unfolded.scenes), Click.primary);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    worldsListed = hotspotsOf(hud, UiKind.pickWorld);
    scenesListed = scenesScrolledThrough(world, hud, controls);
    world.claim(Topic.screens, "A new world in creative may also be any debug structure, as a scene.", worldsListed == worldCount() && scenesListed == sceneCount(), Measure.of("worlds listed", worldsListed), Measure.of("scenes listed", scenesListed), Measure.of("debug structures registered", sceneCount()));
    uint scene = sceneNamed(SCENE_PICKED);
    world.check(scene < sceneCount(), "no debug structure is named %s", SCENE_PICKED.ptr);
    if (!world.isFailed) {
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint offered = hotspotsOf(hud, UiKind.startWorld);
        StructureProblem problem = restartGame(world.game, worldgenOf(world.game.worlds.picked.value));
        const(char)[] entered = world.game.world.graph.worldgen.structureName();
        world.claim(Topic.screens, "Picking a scene offers to start it, and starting it puts the player in that structure alone.", offered == 1 && !problem.isPresent && entered == SCENE_PICKED, Measure.of("buttons that start the scene", offered));
        checkSceneChoices(world, hud, controls);
    }
    hud.release();
}

enum Length START_REACH = Length(0.4f);

uint picksOf(const(Parameter)[] parameters) {
    uint picks = 1;
    foreach (ref parameter; parameters) {
        picks *= cast(uint) parameter.choices.length;
    }
    return picks;
}

Choices pickNumbered(const(Parameter)[] parameters, uint number) {
    Choices choices;
    uint left = number;
    foreach (index, ref parameter; parameters) {
        choices.picked[index] = cast(ubyte)(left % parameter.choices.length);
        left /= cast(uint) parameter.choices.length;
    }
    return choices;
}

void startAndGenerate(ref Script world, WorldPick pick, const(char)[] name, ref uint started) {
    StructureProblem problem = restartGame(world.game, worldgenOf(pick));
    if (!problem.isPresent) {
        world.game.generateWithin(world.game.characterState.position, START_REACH);
        problem = growthProblem(world.game.world.graph);
    }
    if (!problem.isPresent) {
        started += 1;
    } else {
        world.fail("%.*s with choices %u %u %u %u: %s", cast(int) name.length, name.ptr, cast(uint) pick.choices.picked[0], cast(uint) pick.choices.picked[1], cast(uint) pick.choices.picked[2], cast(uint) pick.choices.picked[3], problem.text.ptr);
    }
}

void everyWorldStarts(ref Script world) {
    uint started = 0;
    uint wanted = worldCount();
    uint index = 0;
    while (index < worldCount() && !world.isFailed) {
        startAndGenerate(world, WorldPick(index, PickKind.world), worldNameAt(index), started);
        index += 1;
    }
    uint scene = 0;
    while (scene < sceneCount() && !world.isFailed) {
        const(Parameter)[] parameters = sceneParametersAt(scene);
        uint picks = picksOf(parameters);
        wanted += picks;
        uint number = 0;
        while (number < picks && !world.isFailed) {
            startAndGenerate(world, WorldPick(scene, PickKind.scene, pickNumbered(parameters, number)), sceneNameAt(scene), started);
            number += 1;
        }
        scene += 1;
    }
    world.claim(Topic.structures, "Every world and every scene the menu offers, with every choice a scene takes, starts and generates the chunks around the body.", started == wanted, Measure.of("started", started), Measure.of("offered", wanted));
}

enum uint SHAPE_WALKS = 2000;
enum uint SHAPE_WALK_STEPS = 20;
enum ulong SHAPE_SALT = 0x53_4841_5045;
enum float PLAIN_RELIEF = 0.15f;
enum float TALL_RELIEF = 1.0f;
enum double LEAST_PLAIN_SHARE = 0.2;
enum double LEAST_TALL_SHARE = 0.03;

void terrainShape(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SplitMix rng = SplitMix(SHAPE_SALT);
    uint plains = 0;
    uint mountains = 0;
    uint valleys = 0;
    float highest = 0;
    float lowest = 0;
    foreach (_; 0 .. SHAPE_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. SHAPE_WALK_STEPS) {
            slot = graph.view.ensureNeighborSlot(slot, cast(Face)(rng.next() % FACE_COUNT));
        }
        float relief = graph.view.ensureState(slot).climate.climate().relief;
        highest = higherOf(highest, relief);
        lowest = lowerOf(lowest, relief);
        if (fabs(relief) < PLAIN_RELIEF) {
            plains += 1;
        } else if (relief > TALL_RELIEF) {
            mountains += 1;
        } else if (relief < -TALL_RELIEF) {
            valleys += 1;
        }
    }
    double level = LEAST_PLAIN_SHARE * SHAPE_WALKS;
    double tall = LEAST_TALL_SHARE * SHAPE_WALKS;
    world.claim(Topic.climate, "The default world's ground has plains, mountains and valleys: away from where it starts much of it lies nearly level, and some stands high above that or drops deep below it.", plains > level && mountains > tall && valleys > tall, Measure.of("places sampled", SHAPE_WALKS), Measure.of("nearly level", plains), Measure.of("high", mountains), Measure.of("deep", valleys), Measure.of("highest relief", highest), Measure.of("lowest relief", lowest));
}

void terrainClimate(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SplitMix rng = SplitMix(SHAPE_SALT);
    double highWarmth = 0;
    double plainWarmth = 0;
    uint high = 0;
    uint plain = 0;
    double beside = 0;
    double apart = 0;
    Climate previous = graph.view.ensureState(graph.anchorSlot).climate.climate();
    foreach (_; 0 .. SHAPE_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. SHAPE_WALK_STEPS) {
            slot = graph.view.ensureNeighborSlot(slot, cast(Face)(rng.next() % FACE_COUNT));
        }
        Climate here = graph.view.ensureState(slot).climate.climate();
        Climate next = graph.view.ensureState(graph.view.ensureNeighborSlot(slot, Face.first)).climate.climate();
        beside += fabs(here.wetness - next.wetness) + fabs(here.heat - next.heat);
        apart += fabs(here.wetness - previous.wetness) + fabs(here.heat - previous.heat);
        previous = here;
        if (here.relief > TALL_RELIEF) {
            highWarmth += here.warmth();
            high += 1;
        } else if (fabs(here.relief) < PLAIN_RELIEF) {
            plainWarmth += here.warmth();
            plain += 1;
        }
    }
    world.check(high > 0 && plain > 0, "the sample holds no high ground or no plain");
    if (!world.isFailed) {
        world.claim(Topic.climate, "It is colder on the heights: among sampled places, those standing high are colder on average than the plains.", highWarmth / high < plainWarmth / plain, Measure.of("high places", high), Measure.of("their mean warmth", highWarmth / high), Measure.of("plains", plain), Measure.of("their mean warmth", plainWarmth / plain));
        world.claim(Topic.climate, "Climate changes gradually: the heat and wetness of two cells side by side differ far less than those of two places chosen apart.", beside * 2 < apart, Measure.of("places sampled", SHAPE_WALKS), Measure.of("mean difference side by side", beside / SHAPE_WALKS), Measure.of("mean difference apart", apart / SHAPE_WALKS));
    }
}

void airPlain(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Air air = airAround(world.game);
    double usual = secondsOf(AIR_RECIPE);
    Maybe!double taken = secondsToSmelt(world);
    double seconds = 0;
    if (taken.exists) {
        seconds = taken.value;
    }
    world.claim(Topic.air, "On the starting ground the air is plain: one atmosphere, about a fifth of it oxygen, no helium and no vapor, and a furnace works at its usual pace.", air == PLAIN_AIR && taken.exists && fabs(seconds - usual) <= AIR_SECONDS_SLACK, Measure.of("pressure", air.pressure), Measure.of("oxygen", air.oxygen), Measure.of("seconds to smelt", seconds), Measure.of("the recipe's seconds", usual));
}

void airMoons(ref Script world) {
    MoonWalker light = ontoMoon(world, SHIP_LIGHT);
    Air ochre = airAt(world.game, light.at);
    MoonWalker heavy = ontoMoon(world, SHIP_HEAVY);
    Air monu = airAt(world.game, heavy.at);
    world.structure("ship");
    MoonWalker middle = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        Air toxic = airAt(world.game, middle.at);
        world.claim(Topic.air, "Each moon has air of its own: at its ground an Ochre's is denser than the starting ground's and a Monu's thinner, and only the toxic moon's carries vapor.", ochre.pressure > PLAIN_AIR.pressure && monu.pressure < PLAIN_AIR.pressure && toxic.vapor > 0 && ochre.vapor == 0 && monu.vapor == 0, Measure.of("pressure on an Ochre", ochre.pressure), Measure.of("on a Monu", monu.pressure), Measure.of("on the toxic moon", toxic.pressure), Measure.of("vapor on the toxic moon", toxic.vapor));
    }
}

enum uint CROSSES = 400;
enum ulong CROSSES_SALT = 0x43_524F_5353;
enum float CROSS_MUTATION = 0.3f;
enum double CROSS_SLACK = 0.1;

void geneCrosses(ref Script world) {
    Lineage first = Lineage([11, 12, 13, 14]);
    Lineage second = Lineage([21, 22, 23, 24]);
    uint fromFirst = 0;
    uint fromSecond = 0;
    uint changed = 0;
    foreach (cross; 0 .. CROSSES) {
        ulong salt = CROSSES_SALT * (cross + 1);
        Lineage plain = crossed(first, second, salt, 0);
        Lineage mutant = crossed(first, second, salt, CROSS_MUTATION);
        foreach (index; 0 .. LINEAGE_SEEDS) {
            if (plain.seeds[index] == first.seeds[index]) {
                fromFirst += 1;
            } else if (plain.seeds[index] == second.seeds[index]) {
                fromSecond += 1;
            }
            if (mutant.seeds[index] != first.seeds[index] && mutant.seeds[index] != second.seeds[index]) {
                changed += 1;
            }
        }
    }
    uint genes = CROSSES * LINEAGE_SEEDS;
    double share = cast(double) fromFirst / genes;
    double mutated = cast(double) changed / genes;
    world.claim(Topic.breeding, "Where nothing mutates, every gene of a cross is one parent's, and over many crosses each parent gives about half of them.", fromFirst + fromSecond == genes && fabs(share - 0.5) < CROSS_SLACK, Measure.of("crosses", CROSSES), Measure.of("genes", genes), Measure.of("share from the first parent", share));
    world.claim(Topic.breeding, "A gene of a cross mutates about as often as the place's mutation odds say.", fabs(mutated - CROSS_MUTATION) < CROSS_SLACK, Measure.of("odds", CROSS_MUTATION), Measure.of("share of genes that are neither parent's", mutated));
}

enum double WORLDS_FALL_SECONDS = 120;
enum float WORLDS_DIVE_EDGES = 0.5f;

void fallsWorlds(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Inventory before = world.game.inventory;
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    float under = graph.view.ensurePlaneHeight(ROOT, here) + graph.view.ensureUndersideAt(ROOT, here) + WORLDS_DIVE_EDGES * graph.view.edgeOf();
    world.mode(MovementMode.noclip);
    world.press(under / walk.NOCLIP_SPEED, Key.down);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.step();
    double fallen = 0;
    while (!world.isFailed && !world.isOnGround() && fallen < WORLDS_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    const(char)[] floor = walk.nameOf(walk.lookBelow(world));
    world.claim(Topic.falls, "In Worlds a body let go in the open under the crust below where the world starts comes to rest, on something that hangs there or on the bottom rock, and keeps everything it held.", world.isOnGround() && world.altitude().value < start && world.game.inventory == before, Measure.of("let go this far under the ground", -start), Measure.of("came to rest this far under it", -world.altitude().value), Measure.of("seconds falling", fallen), Measure.of("standing on", floor));
}

enum uint REMADE_CELLS = 24;

void liveRemade(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.live();
    world.mode(MovementMode.noclip);
    travel(world, Key.forward);
    Graph* graph = &world.game.world.graph;
    Position there = world.game.characterState.position;
    Vec3!float up = world.game.characterState.up;
    float block = world.game.blockLength().value;
    BlockSpot[REMADE_CELLS] spots;
    Material[REMADE_CELLS] first;
    uint kept = 0;
    foreach (index; 0 .. REMADE_CELLS) {
        Position at = (*graph).ensureNormalized(Position(there.node, (there.local * Shift!float.shift(up.scaled((cast(int) index - cast(int) REMADE_CELLS / 2) * block))).orthonormalized()));
        Maybe!BlockSpot spot = spotAt(world.game, at);
        if (spot.exists && world.game.materialAt(spot.value.chunk, spot.value.cell).exists) {
            spots[kept] = spot.value;
            first[kept] = world.game.materialAt(spot.value.chunk, spot.value.cell).value;
            kept += 1;
        }
    }
    world.check(kept > 0, "no loaded cell around the body %.0f units from the start", EDIT_AWAY);
    if (!world.isFailed) {
        travel(world, Key.back);
        double waited = 0;
        while (!world.isFailed && world.game.materialAt(spots[0].chunk, spots[0].cell).exists && waited < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            waited += ONSET_STEP_SECONDS;
        }
        bool dropped = !world.game.materialAt(spots[0].chunk, spots[0].cell).exists;
        travel(world, Key.forward);
        uint missing = 0;
        double loading = 0;
        while (!world.isFailed && !world.game.materialAt(spots[kept - 1].chunk, spots[kept - 1].cell).exists && loading < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            loading += ONSET_STEP_SECONDS;
        }
        uint differing = 0;
        uint solid = 0;
        foreach (index; 0 .. kept) {
            Maybe!Material again = world.game.materialAt(spots[index].chunk, spots[index].cell);
            if (!again.exists || again.value != first[index]) {
                differing += 1;
            }
            if (!again.exists) {
                missing += 1;
            }
            if (first[index] != Material.none) {
                solid += 1;
            }
        }
        world.claim(Topic.world, "Ground left far behind is dropped, and made again the same when the body comes back: on a flat world, every cell sampled in a column through the ground twelve units from the start is what it was.", dropped && differing == 0 && solid > 0 && solid < kept, Measure.of("not loaded again", missing), Measure.of("dropped while away", dropped), Measure.of("cells compared", kept), Measure.of("solid among them", solid), Measure.of("differing", differing));
    }
}

immutable uint[2][3] SCREEN_SIZES = [[640, 360], [1280, 720], [1920, 1080]];
immutable Screen[10] FITTED_SCREENS = [Screen.none, Screen.character, Screen.journal, Screen.menu, Screen.controls, Screen.newWorld, Screen.cheats, Screen.map, Screen.clones, Screen.senses];

enum uint TURNS_TO_ONE = 10;
enum float EYE_AGREES = 1e-4f;

bool isSeen(Seen seen, float first, float second, float third) {
    return fabs(seen[0] - first) < EYE_AGREES && fabs(seen[1] - second) < EYE_AGREES && fabs(seen[2] - third) < EYE_AGREES;
}

Seen seenThrough(ref const ViewEffects view, Seen linear) {
    return ColorMatrix.of(view.eye, view.spectrum).seen(linear);
}

void perceptionEye(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Seen red = [1, 0, 0];
    Seen plain = seenThrough(world.game.world.view, red);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeGreen, DialTurn.up);
    }
    Seen mixed = seenThrough(world.game.world.view, red);
    float halfway = 1 / sqrtf(2.0f);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeFourth, DialTurn.up);
    }
    Seen further = seenThrough(world.game.world.view, red);
    float fourth = (1 + 1.0f / SEEN_CHANNELS) / sqrtf(3.0f);
    world.claim(Topic.perception, "What the eye sees of a color is the color's dot product with each of the eye's three directions in five dimensions.", isSeen(plain, 1, 0, 0) && isSeen(mixed, halfway, 0, 0) && isSeen(further, fourth, 0, 0), Measure.of("red seen by the plain eye", plain[0]), Measure.of("with the first direction halfway to green", mixed[0]), Measure.of("and then toward the fourth part too", further[0]));
}

bool isOnlyChanged(ref const Perception before, ref const Perception after, uint channel) {
    uint other = 0;
    while (other < CHANNEL_COUNT && (other == channel || before.level[other] == after.level[other])) {
        other += 1;
    }
    return other == CHANNEL_COUNT;
}

void perceptionDials(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.feelAgain();
    Perception before = world.game.perception;
    uint dialled = 0;
    foreach (channel; 0 .. CHANNEL_COUNT) {
        world.game.dial(cast(Channel) channel, DialTurn.up);
        Perception up = world.game.perception;
        bool moved = fabs(up.level[channel].value - before.level[channel].value - DIALS[channel].step) < EYE_AGREES;
        world.game.undial(cast(Channel) channel);
        Perception back = world.game.perception;
        if (moved && isOnlyChanged(before, up, channel) && isOnlyChanged(before, back, CHANNEL_COUNT)) {
            dialled += 1;
        } else {
            world.fail("the sense %.*s did not dial by its own step and nothing else", cast(int) CHANNEL_NAMES[channel].length, CHANNEL_NAMES[channel].ptr);
        }
    }
    world.claim(Topic.perception, "Every sense that reaches the picture or the body can be dialed by itself, and dialing it back leaves what is felt as it was.", dialled == CHANNEL_COUNT, Measure.of("senses dialed", dialled), Measure.of("senses there are", CHANNEL_COUNT));
    uint alone = 0;
    foreach (index, channel; FILTER_GAINS) {
        world.game.dial(channel, DialTurn.up);
        uint moved = filtersMoved(world.game.world.view);
        world.game.undial(channel);
        if (moved == 1u << index) {
            alone += 1;
        } else {
            world.fail("dialing %.*s moved the filters %u", cast(int) CHANNEL_NAMES[channel].length, CHANNEL_NAMES[channel].ptr, moved);
        }
    }
    world.claim(Topic.perception, "The filters of world shapes, surface color, the color spectrum and texture grain, and texture sharpening, are separate: the gain of each moves it and none of the others.", alone == FILTER_GAINS.length, Measure.of("gains that moved only their own filter", alone), Measure.of("gains tried", cast(uint) FILTER_GAINS.length));
}

immutable Channel[5] FILTER_GAINS = [Channel.shapeGain, Channel.patchGain, Channel.spectrumGain, Channel.grainGain, Channel.textureSharpen];

uint filtersMoved(ref const ViewEffects view) {
    uint moved = 0;
    if (!view.shapes.isPlain()) {
        moved |= 1u << 0;
    }
    if (!view.patches.isPlain()) {
        moved |= 1u << 1;
    }
    SpectralFilter whole;
    GrainBands even;
    if (view.spectrum.gains[] != whole.gains[]) {
        moved |= 1u << 2;
    }
    if (view.grain.gains[] != even.gains[]) {
        moved |= 1u << 3;
    }
    if (view.sharpening.amount != 0) {
        moved |= 1u << 4;
    }
    return moved;
}

enum float NARROW_GRAIN_OCTAVES = 1;
enum float GRAIN_MIDDLE = 1;
enum uint GRAIN_MIDDLE_OCTAVE = 3;

void perceptionBands(ref Script world) {
    OctaveFilter muting = OctaveFilter(GRAIN_MIDDLE, NARROW_GRAIN_OCTAVES, 0, 1);
    GrainBands bands = GrainBands.of(muting);
    uint untouched = 0;
    foreach (octave, frequency; GRAIN_FREQUENCIES) {
        if (octave != GRAIN_MIDDLE_OCTAVE && bands.gains[octave] == 1 && bands.scales[octave] == 1) {
            untouched += 1;
        }
    }
    float gain = bands.gains[GRAIN_MIDDLE_OCTAVE];
    float moved = bands.scales[GRAIN_MIDDLE_OCTAVE] * GRAIN_FREQUENCIES[GRAIN_MIDDLE_OCTAVE];
    world.claim(Topic.perception, "A grain filter centred on one cycle per block and one octave wide, with no gain and a shift of one octave, mutes the octave at its centre, moves it to two cycles per block and leaves the other three as they were.", untouched == GRAIN_OCTAVES - 1 && fabs(gain) < EYE_AGREES && fabs(moved - 2 * GRAIN_MIDDLE) < EYE_AGREES, Measure.of("octaves left alone", untouched), Measure.of("gain at the centre", gain), Measure.of("cycles per block it moved to", moved));
}

enum Length SEAM_GENERATED = Length(1.0f);
enum float SEAM_NODES_WITHIN = 1.8f;
enum float SEAM_CELL = 0.001f;
enum float SEAM_SAME_VERTEX = 0.0003f;
enum float SEAM_MOST_APART_BLOCKS = 0.02f;
enum float SEAM_LEAST_MOVED_BLOCKS = 0.25f;
enum uint SEAM_LEAST_SHARED = 1000;
enum int SEAM_KEY_BITS = 21;

struct SeamKey {
    ulong packed;

    static SeamKey of(Vec3!int cell) {
        ulong mask = (1UL << SEAM_KEY_BITS) - 1;
        return SeamKey((cell.x & mask) | ((cell.y & mask) << SEAM_KEY_BITS) | ((cell.z & mask) << (2 * SEAM_KEY_BITS)));
    }

    size_t toHash() const {
        return cast(size_t) SplitMix(packed).next();
    }
}

struct SeamVertex {
    Vec3!float at;
    Vec3!float[SHAPE_OCTAVES] moved;
    ulong chunk;
    Maybe!uint next;
}

struct Seams {
    HashMap!(SeamKey, uint) cells;
    Array!SeamVertex vertices;
    uint shared_;
    uint displaced;
    float worst = 0;

    Maybe!uint matching(Vec3!float at) const {
        Maybe!uint found;
        foreach (offset; 0 .. 27) {
            Vec3!int cell = Vec3!int(cast(int) floor(at.x / SEAM_CELL) + offset % 3 - 1, cast(int) floor(at.y / SEAM_CELL) + offset / 3 % 3 - 1, cast(int) floor(at.z / SEAM_CELL) + offset / 9 - 1);
            const(uint)* head = cells.find(SeamKey.of(cell));
            if (head !is null && !found.exists) {
                Maybe!uint index = Maybe!uint.of(*head);
                while (index.exists && !(vertices.ptr[index.value].at.minus(at).magnitude < SEAM_SAME_VERTEX)) {
                    index = vertices.ptr[index.value].next;
                }
                found = index;
            }
        }
        return found;
    }

    void add(SeamVertex vertex, float block) {
        Maybe!uint found = matching(vertex.at);
        if (!found.exists) {
            SeamKey key = SeamKey.of(Vec3!int(cast(int) floor(vertex.at.x / SEAM_CELL), cast(int) floor(vertex.at.y / SEAM_CELL), cast(int) floor(vertex.at.z / SEAM_CELL)));
            uint* head = cells.find(key);
            if (head is null) {
                cells.insert(key, cast(uint) vertices.length);
            } else {
                vertex.next = Maybe!uint.of(*head);
                *head = cast(uint) vertices.length;
            }
            vertices.append(vertex);
            if (vertex.moved[SHAPE_OCTAVES - 1].minus(vertex.at).magnitude > SEAM_LEAST_MOVED_BLOCKS * block) {
                displaced += 1;
            }
        } else if (vertices.ptr[found.value].chunk != vertex.chunk) {
            shared_ += 1;
            foreach (octave; 0 .. SHAPE_OCTAVES) {
                worst = higherOf(worst, vertices.ptr[found.value].moved[octave].minus(vertex.moved[octave]).magnitude / block);
            }
        }
    }

    void release() {
        cells.release();
        vertices.release();
    }
}

struct SeamNode {
    Shift!float transform;
    uint slot;
}

Vec3!float kleinIn(ref const SeamNode node, Corner corner, Vec4!float inCube) {
    Vec4!float placed = node.transform * (corner.cubeToNode * inCube);
    return Vec3!float(placed.c[0] / placed.c[3], placed.c[1] / placed.c[3], placed.c[2] / placed.c[3]);
}

void addSeamChunk(ref Script world, ref Seams seams, ref Mesher mesher, ref DetailSampler sampler, ref const SeamNode node, Corner corner) {
    const(Graph)* graph = &world.game.world.graph;
    ChunkSlot chunk = ChunkSlot(node.slot, corner);
    if ((*graph).needsMesh(chunk)) {
        const(Quad)[] quads = mesher.mesh(*graph, chunk, Level.fine).quads;
        sampler.begin(*graph, chunk);
        float block = cast(float)(edgeLength(graph.layout).value / edgeCells(graph.layout.dimension));
        foreach (ref quad; quads) {
            foreach (index; 0 .. DETAIL_CORNERS) {
                Vec3!int at = quad.voxel();
                at[(quad.axis() + 1) % 3] += cast(int)(index & 1);
                at[(quad.axis() + 2) % 3] += cast(int)(index >> 1);
                const(VertexDetail)* detail = sampler.vertexAt(at);
                Vec4!float raw = Vec4!float([graph.layout.gridToCube(at.x), graph.layout.gridToCube(at.y), graph.layout.gridToCube(at.z), 1]);
                SeamVertex vertex;
                vertex.at = kleinIn(node, corner, raw);
                vertex.chunk = cast(ulong) node.slot * CORNER_COUNT + corner;                foreach (octave; 0 .. SHAPE_OCTAVES) {
                    vertex.moved[octave] = kleinIn(node, corner, raw - detail.normal * detail.heights[octave]);
                }
                seams.add(vertex, block);
            }
        }
    }
}

void perceptionShapeSeams(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Mesher mesher;
    DetailSampler sampler;
    mesher.setup(world.game.world.graph.layout.dimension);
    sampler.setup();
    Seams seams;
    uint nodes = 0;
    world.game.generateWithin(world.game.characterState.position, SEAM_GENERATED);
    Graph* graph = &world.game.world.graph;
    uint home = graph.slotOf(world.game.characterState.position.node).value;
    Point!float body = world.game.characterState.position.local * Point!float.origin();
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            SeamNode node = SeamNode(graph.view.nodeToNode(slot, home), slot);
            if ((node.transform * Point!float.origin()).coshDistance(body) < coshf(SEAM_NODES_WITHIN)) {
                nodes += 1;
                foreach (corner; 0 .. CORNER_COUNT) {
                    addSeamChunk(world, seams, mesher, sampler, node, cast(Corner) corner);
                }
            }
        }
    }
    world.claim(Topic.perception, "The world shape filter opens no crack: a corner of the surface that two chunks share is moved to the same place by both, at each of the three smoothing sizes it filters between.", seams.shared_ >= SEAM_LEAST_SHARED && seams.displaced > 0 && seams.worst < SEAM_MOST_APART_BLOCKS, Measure.of("nodes", nodes), Measure.of("corners shared between chunks", seams.shared_), Measure.of("corners moved more than a quarter block", seams.displaced), Measure.of("farthest apart, in blocks", seams.worst));
    seams.release();
    mesher.release();
    sampler.release();
}

enum string CHIPPED_ROCK = "base:granite";
enum string CHISEL = "game:chisel";
enum double CHIP_TRIAL_SECONDS = 270;
enum uint LEAST_CHIPS = 15;
enum uint MOST_CHIPS = 45;
enum double CLONE_CHIP_SECONDS = 6;
enum double CLONE_CHIP_LOOPS = 20;

void flatChipping(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(named(CHIPPED_ROCK), 1);
    world.game.inventory.slots[1] = Stack(named(CHISEL), 1);
    world.material(1);
    world.look(degrees(0), degrees(35));
    world.step();
    bool placed = world.placeBlock();
    world.material(2);
    world.step();
    Maybe!Material aimed = world.targetMaterial();
    world.check(placed && aimed.exists && aimed.value == materialNamed(CHIPPED_ROCK), "the rock to chip was not set down in front of the body");
    if (!world.isFailed) {
        world.hold(Key.use);
        world.wait(CHIP_TRIAL_SECONDS);
        world.release(Key.use);
        uint chipped = world.game.inventory.countOf(named(CHIPPED_ROCK));
        Maybe!Material left = world.targetMaterial();
        float miningSeconds = 3.0f / (1 + 0.4f);
        world.claim(Topic.crafting, "Holding use on bare rock with a chisel chips a piece of that rock off now and then and leaves the rock in place: about one try in nine, a try a second, so a stone takes several times as long as a wooden pickaxe.", chipped >= LEAST_CHIPS && chipped <= MOST_CHIPS && left.exists && left.value == materialNamed(CHIPPED_ROCK), Measure.of("seconds held", CHIP_TRIAL_SECONDS), Measure.of("pieces", chipped), Measure.of("seconds a piece", CHIP_TRIAL_SECONDS / higherOf(chipped, 1u)), Measure.of("seconds a stone by wooden pickaxe", miningSeconds));
        world.game.toggleRecording();
        world.game.inventory.slots[1] = Stack(named(CHISEL), 1);
        world.hold(Key.use);
        world.wait(CLONE_CHIP_SECONDS);
        world.release(Key.use);
        world.game.toggleRecording();
        world.check(world.game.clones.length == 1, "recording made no clone");
        if (!world.isFailed) {
            Clone* clone = world.game.clones.ptr[0];
            uint idle = (*clone).inventory.countOf(named(CHIPPED_ROCK));
            while ((*clone).frame + 1 < (*clone).tape.frames.length && !world.isFailed) {
                world.step();
            }
            Maybe!GraphCastHit seen = world.game.world.castRayFrom((*clone).camera.orientedPosition(), world.game.world.tanhReach);
            world.check(seen.exists, "the clone looks at nothing");
            if (!world.isFailed) {
                world.game.world.setVoxel(seen.value.chunk, seen.value.voxelCoords, materialNamed(CHIPPED_ROCK));
            }
            (*clone).inventory.gain(Stack(named(CHISEL), 1));
            world.wait(CLONE_CHIP_SECONDS * CLONE_CHIP_LOOPS);
            uint byClone = (*clone).inventory.countOf(named(CHIPPED_ROCK));
            world.claim(Topic.crafting, "A clone that carries a chisel chips rock as its recording holds use on it, and one without a chisel does not.", idle == 0 && byClone > 0, Measure.of("pieces without a chisel", idle), Measure.of("pieces with one", byClone), Measure.of("seconds", CLONE_CHIP_SECONDS * CLONE_CHIP_LOOPS));
        }
    }
}

enum double CAPTURE_WALK_SECONDS = 1.5;
enum double CAPTURE_MINE_SECONDS = 3;
enum double CAPTURE_PITCH_DEGREES = 60;

struct Capturing {
    Game* game;
    Controls controls;
    Hud hud;
    CaptureWriter capture;
    Time dt;

    void step(Angle pitch) {
        FrameInput input = FrameInput(Angle(0), pitch, controls.held);
        game.step(input, dt);
        capture.frame(*game, input, dt, MENU_WIDTH, MENU_HEIGHT);
        hud.build(*game, controls, MENU_WIDTH, MENU_HEIGHT);
    }

    void play(double seconds) {
        ulong count = cast(ulong) floor(seconds / dt.value + 0.5);
        foreach (_; 0 .. count) {
            step(Angle(0));
        }
    }

    void press(const(char)[] name) {
        capture.keyDown(name, KeyStroke.first);
        controls.keyDown(*game, name, KeyStroke.first);
    }

    void lift(const(char)[] name) {
        capture.keyUp(name);
        controls.keyUp(*game, name);
    }

    bool clickSlot(uint slot) {
        size_t spot = 0;
        while (spot < hud.hotspots.length && !(hud.hotspots.ptr[spot].action.kind == UiKind.slot && hud.hotspots.ptr[spot].action.index == slot)) {
            spot += 1;
        }
        if (spot == hud.hotspots.length) {
            return false;
        } else {
            Box over = hud.hotspots.ptr[spot].box;
            capture.pointer(over.x + over.w / 2, over.y + over.h / 2);
            hud.pointAt(over.x + over.w / 2, over.y + over.h / 2);
            HudClick clicked = HudClick(Pressed.button, Click.primary);
            capture.click(clicked);
            clickHud(*game, hud, controls, clicked);
            step(Angle(0));
            return true;
        }
    }
}

uint editedCells(ref const Game game) {
    uint total = 0;
    foreach (ref const chunk, ref const edits; game.world.graph.edits.chunks) {
        total += cast(uint) edits.cells.length;
    }
    return total;
}

struct CapturedPlay {
    uint editedBefore;
    bool clicked;
}

CapturedPlay playCaptured(ref Script world, ref Capturing session) {
    world.plane(degrees(0));
    walk.spawn(world);
    session.game = &world.game();
    session.controls = Controls.make();
    session.dt = world.timestep;
    session.capture.start(captureHeaderOf(world.game, ClientConfig.init.reach, MENU_WIDTH, MENU_HEIGHT));
    session.capture.keyframe(world.game, session.controls);
    CapturedPlay played;
    played.editedBefore = editedCells(world.game);
    session.press("w");
    session.play(CAPTURE_WALK_SECONDS);
    session.lift("w");
    session.step(degrees(CAPTURE_PITCH_DEGREES));
    session.press("button1");
    session.play(CAPTURE_MINE_SECONDS);
    session.lift("button1");
    session.press("e");
    session.step(Angle(0));
    played.clicked = session.clickSlot(0) && session.clickSlot(HOTBAR_SLOTS);
    session.press("Escape");
    session.step(Angle(0));
    return played;
}

void captureReplay(ref Script world) {
    Capturing session;
    CapturedPlay played = playCaptured(world, session);
    bool clicked = played.clicked;
    uint editedBefore = played.editedBefore;
    uint edited = editedCells(world.game);
    world.check(clicked && edited > editedBefore && world.game.inventory.slots[0].isEmpty && !world.game.inventory.slots[HOTBAR_SLOTS].isEmpty, "the captured session did no real work: clicked %d, cells edited %u, slot 0 empty %d", clicked, edited - editedBefore, world.game.inventory.slots[0].isEmpty);
    if (!world.isFailed) {
        Game replayed = Game.make(world.game.world.graph.worldgen, ClientConfig.init.reach);
        replayed.supply = ChunkSupply.onDemand;
        Replay replay = Replay.of(&replayed, session.capture.written.bytes.slice());
        Advance advanced = replay.next();
        uint frames = 0;
        while (advanced == Advance.stepped) {
            frames += 1;
            advanced = replay.next();
        }
        bool same = advanced == Advance.ended && editedCells(replayed) == edited && replayed.inventory == world.game.inventory && replayed.carried == world.game.carried && replayed.screen == world.game.screen && replayed.time == world.game.time;
        world.claim(Topic.screens, "A captured session replays to the same world and the same hands: the replay ends where the capture does with the same cells edited, the same inventory and carried stack, the same screen and the same time.", same, Measure.of("frames replayed", frames), Measure.of("replay ended cleanly", advanced == Advance.ended), Measure.of("cells edited when played", edited), Measure.of("when replayed", editedCells(replayed)), Measure.of("seconds played", world.game.time.value), Measure.of("replayed", replayed.time.value));
        if (advanced == Advance.failed) {
            world.fail("the replay failed: the capture %s", replay.problem.ptr);
        }
        replay.release();
        replayed.release();
    }
    session.hud.release();
    session.capture.release();
}

enum float SEARCH_LEAK_SHARE = 0.3f;
enum uint SEARCH_TURN = 5;

void uiCompoundSearch(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Array!FoundCompound found;
    gatherCompounds(world.game, found);
    uint living = 0;
    foreach (ref compound; found.slice()) {
        if (compound.madeBy != Material.none) {
            living += 1;
        }
    }
    world.check(living > 0, "nothing living here makes a compound the search can find");
    if (!world.isFailed) {
        FoundCompound wanted = found.ptr[found.length - 1];
        char[NAME_CAPACITY] storage;
        const(char)[] name = moleculeName(wanted.molecule, storage[]);
        foreach (letter; name[1 .. 4]) {
            world.game.search.append(letter);
        }
        uint matched = 0;
        uint wrong = 0;
        foreach (ref compound; found.slice()) {
            char[NAME_CAPACITY] other;
            bool named = isWithinText(world.game.search.slice(), moleculeName(compound.molecule, other[]));
            if (isFoundBy(world.game, compound.molecule) && named) {
                matched += 1;
            } else if (isFoundBy(world.game, compound.molecule) != named) {
                wrong += 1;
            }
        }
        world.claim(Topic.screens, "In creative the chemistry sheet finds compounds by part of their name, among those held, the gases and what each living thing makes where you stand.", isFoundBy(world.game, wanted.molecule) && wrong == 0, Measure.of("candidates", found.length), Measure.of("made by living things here", living), Measure.of("matching the name", matched), Measure.of("shown against the name", wrong));
        world.game.search = Label.init;
        pharma(world.game).catalog.molecule = wanted.molecule.rotated(SEARCH_TURN);
        pharma(world.game).shape = ShapeFilter.drawn;
        uint shaped = 0;
        foreach (ref compound; found.slice()) {
            if (isFoundBy(world.game, compound.molecule)) {
                shaped += 1;
            }
        }
        world.claim(Topic.screens, "Searching by shape finds a compound whose fragments sit where the shape drawn at a catalog has them, however the drawing is turned.", isFoundBy(world.game, wanted.molecule) && shaped <= found.length, Measure.of("candidates", found.length), Measure.of("holding the shape", shaped));
        uint before = cast(uint) world.game.compounds.length;
        takeFound(world.game, cast(uint) found.length - 1);
        MaybeIndex!uint taken = compoundIndexOf(world.game, wanted.molecule);
        world.claim(Topic.screens, "Picking a found compound in creative gives doses of it.", taken.exists && world.game.compounds.ptr[taken.value].doses >= 1, Measure.of("compounds held before", before), Measure.of("after", world.game.compounds.length));
        Mixture mixed;
        mixed.add(found.ptr[0].molecule, 1 - SEARCH_LEAK_SHARE);
        mixed.add(wanted.molecule, SEARCH_LEAK_SHARE);
        char[LINE_CAPACITY] listed;
        const(char)[] text = mixtureText(world.game, mixed, listed[]);
        world.claim(Topic.screens, "Where the assay can tell, a living thing's compounds are each named with its share of what it makes.", isWithinText("70%", text) && isWithinText("30%", text) && isWithinText(name, text), Measure.of("shares listed", mixed.count));
    }
    found.release();
}

enum string CHEST = "game:chest";
enum string CHEST_FILLING = "base:grey-brick";

void flatChest(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(named(CHEST), 1);
    world.material(1);
    world.look(degrees(0), degrees(35));
    world.step();
    bool placed = world.placeBlock();
    world.step();
    bool opened = world.interact();
    MaybeIndex!uint chest = openedChest(world.game);
    world.check(placed && opened && chest.exists, "a chest set down and used did not open: placed %d, used %d, aimed at a block %d", placed, opened, world.targetMaterial().exists);
    if (!world.isFailed) {
        uint slot = 3;
        uint before = world.game.inventory.countOf(named(CHEST_FILLING));
        world.game.clickSlot(slot, Click.quick);
        uint kept = world.game.chests.ptr[chest.value].held.countOf(named(CHEST_FILLING));
        world.claim(Topic.crafting, "A chest takes what is sent into it and keeps it, in as many stacks as an inventory holds.", kept == before && world.game.inventory.countOf(named(CHEST_FILLING)) == 0, Measure.of("sent", before), Measure.of("in the chest", kept));
        Writer writer;
        CHESTS.write(world.game, writer);
        world.game.chests.clear();
        Remap remap;
        foreach (id; 0 .. itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        CHESTS.read(world.game, writer.bytes.slice(), remap);
        uint restored = 0;
        if (world.game.chests.length == 1) {
            restored = world.game.chests.ptr[0].held.countOf(named(CHEST_FILLING));
        }
        world.claim(Topic.crafting, "What a chest holds is saved with the world and read back whole.", restored == kept, Measure.of("before saving", kept), Measure.of("read back", restored));
        writer.bytes.release();
        remap.release();
        world.game.closeScreen();
        world.game.rules = Rules.creative;
        bool broken = world.breakBlock();
        uint back = world.game.inventory.countOf(named(CHEST_FILLING));
        uint chestsBack = world.game.inventory.countOf(named(CHEST));
        world.claim(Topic.crafting, "Breaking a chest gives the breaker the chest and everything that was in it, and the chest is gone from the world.", broken && back == kept && chestsBack == 1 && world.game.chests.length == 0, Measure.of("given back", back), Measure.of("chests", chestsBack), Measure.of("chests left in the world", world.game.chests.length));
    }
}

uint overlappingControls(ref const Hud hud) {
    uint overlapping = 0;
    foreach (first, ref one; hud.hotspots.slice()) {
        foreach (ref other; hud.hotspots.slice()[first + 1 .. $]) {
            if (one.box.x + 1 < other.box.x + other.box.w && other.box.x + 1 < one.box.x + one.box.w && one.box.y + 1 < other.box.y + other.box.h && other.box.y + 1 < one.box.y + one.box.h) {
                overlapping += 1;
            }
        }
    }
    return overlapping;
}

void measureFit(ref Script world, ref Hud hud, ref Controls controls, ref uint broken) {
    foreach (size; SCREEN_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        uint overlapping = overlappingControls(hud);
        if (hud.overruns.cuts > 0 || hud.overruns.strays > 0 || overlapping > 0) {
            broken += 1;
            world.fail("screen %u sheet %u station %u machine %u at %ux%u: %u texts cut (first: %s), %u points off the window, %u controls overlapping", cast(uint) world.game.screen, world.game.sheet, cast(uint) world.game.workstation.id, world.game.machineScreen, size[0], size[1], hud.overruns.cuts, hud.overruns.first.ptr, hud.overruns.strays, overlapping);
        }
    }
}

uint measurePages(ref Script world, ref Hud hud, ref Controls controls, ref uint broken) {
    uint pages = 0;
    foreach (size; SCREEN_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        while (hud.scrolled[Column.first].below > 0 && !world.isFailed) {
            Box shown = hud.scrolled[Column.first].box;
            hud.pointAt(shown.x + shown.w / 2, shown.y + shown.h / 2);
            hud.scroll(Cycle.ahead);
            hud.build(world.game, controls, size[0], size[1]);
            pages += 1;
            if (hud.overruns.cuts > 0 || hud.overruns.strays > 0 || overlappingControls(hud) > 0) {
                broken += 1;
                world.fail("screen %u scrolled by %u rows at %ux%u: %u texts cut (first: %s), %u points off the window", cast(uint) world.game.screen, hud.scrolled[Column.first].above, size[0], size[1], hud.overruns.cuts, hud.overruns.first.ptr, hud.overruns.strays);
            }
        }
    }
    return pages;
}

void uiFits(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(1, Key.forward);
    world.game.toggleMark();
    world.game.toggleRecording();
    world.wait(1);
    world.game.toggleRecording();
    world.game.rules = Rules.creative;
    Hud hud;
    Controls controls = Controls.make();
    uint broken = 0;
    uint measured = 0;
    foreach (screen; FITTED_SCREENS) {
        if (screen == Screen.none) {
            world.game.closeScreen();
        } else {
            world.game.openScreen(screen);
        }
        uint sheets = 1;
        if (screen == Screen.character) {
            sheets = sheetCount(world.game.rules);
        }
        foreach (sheet; 0 .. sheets) {
            world.game.sheet = sheet;
            measureFit(world, hud, controls, broken);
            measured += 1;
        }
    }
    world.game.openClone(world.game.clones.ptr[0].id);
    measureFit(world, hud, controls, broken);
    measured += 1;
    world.game.openScreen(Screen.settings);
    measureFit(world, hud, controls, broken);
    measured += 1;
    world.game.chests.append(Chest(BlockSpot(world.game.machine, world.game.machineCell)));
    world.game.chests.ptr[0].held.gain(Stack(itemNamed("base:dirt").value, STACK_LIMIT));
    foreach (station; 0 .. stations().length) {
        world.game.workstation = Station(cast(ubyte) station);
        world.game.openScreen(Screen.station);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    keepSignalBlock(world.game, BlockSpot(world.game.machine, world.game.machineCell), materialNamed("game:logic-block"));
    writeLine(world, BlockSpot(world.game.machine, world.game.machineCell), 0, "sulfur is iron-ore plus 9");
    foreach (machine; 0 .. machineScreens.length) {
        world.game.machineScreen = cast(uint) machine;
        world.game.openScreen(Screen.machine);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    foreach (scene; 0 .. sceneCount()) {
        world.game.openScreen(Screen.newWorld);
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    world.game.openScreen(Screen.guide);
    foreach (page; 0 .. cast(uint) guide.pages.length) {
        showPage(world.game, page);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    foreach (id; 1 .. itemCount()) {
        showItem(world.game, id);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    world.game.openScreen(Screen.senses);
    measured += measurePages(world, hud, controls, broken);
    world.claim(Topic.screens, "Nothing on the screens runs out of its place: at every size no text is cut off, nothing is drawn outside the window and no two controls overlap.", broken == 0, Measure.of("screens measured", measured), Measure.of("sizes each", SCREEN_SIZES.length), Measure.of("that overran", broken));
    hud.release();
}

bool isTopicTitle(const(char)[] title) {
    uint index = 0;
    while (index <= Topic.max && titleOf(cast(Topic) index) != title) {
        index += 1;
    }
    return index <= Topic.max;
}

bool hasBrace(const(char)[] text) {
    size_t index = 0;
    while (index < text.length && text[index] != '{') {
        index += 1;
    }
    return index < text.length;
}

void uiGuide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Controls controls = Controls.make();
    uint unresolved = 0;
    uint titled = 0;
    foreach (ref page; guide.pages.slice()) {
        char[TEXT_CAPACITY] buffer;
        if (hasBrace(withKeys(page.text, controls, buffer[])) || (page.topic.length > 0 && !isTopicTitle(page.topic))) {
            unresolved += 1;
        }
        titled += 1;
    }
    foreach (ref goal; guide.goals.slice()) {
        char[TEXT_CAPACITY] buffer;
        if (hasBrace(withKeys(goal.text, controls, buffer[]))) {
            unresolved += 1;
        }
    }
    world.claim(Topic.screens, "Every page and goal of the guide names keys that exist, and every page that lists laws names a topic that has them.", titled > 0 && unresolved == 0, Measure.of("pages", titled), Measure.of("goals", guide.goals.length), Measure.of("with a name that is nothing", unresolved));
    controls.keyDown(world.game, "h", KeyStroke.first);
    bool opened = world.game.screen == Screen.guide;
    controls.keyDown(world.game, "h", KeyStroke.first);
    world.claim(Topic.screens, "The guide key opens the guide and closes it.", opened && world.game.screen == Screen.none);
    MaybeIndex!uint first = currentGoal(world.game);
    world.game.inventory.gain(Stack(named("base:oak-wood"), 1));
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.check(world.placeBlock(), "could not set the wood down");
    world.step();
    world.check(world.breakBlock(), "could not break the wood");
    MaybeIndex!uint second = currentGoal(world.game);
    world.claim(Topic.learning, "A player who starts is shown one thing to do, and doing it shows the next.", first == MaybeIndex!uint.of(0) && second == MaybeIndex!uint.of(1), Measure.of("goals", guide.goals.length));
    Writer writer;
    GOALS.write(world.game, writer);
    world.game.goalsDone = IdSet.init;
    Remap remap;
    GOALS.read(world.game, writer.bytes.slice(), remap);
    world.link(Topic.saves, Topic.learning, "Which of the first things to do are done is in the save.", currentGoal(world.game) == second);
    writer.bytes.release();
}

void flatEquipment(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item pickaxe = named("game:stone-pickaxe");
    world.game.inventory = Inventory.init;
    uint bare = world.game.miningTier();
    world.game.inventory.gain(Stack(pickaxe, 1));
    uint worn = world.game.miningTier();
    world.game.clickSlot(SLOT_COUNT, Click.quick);
    world.game.inventory.selected = HOTBAR_SLOTS - 1;
    uint packed = world.game.miningTier();
    world.game.inventory.selected = 0;
    uint held = world.game.miningTier();
    world.claim(Topic.crafting, "A pickaxe mines from the tool slot or from the hand, goes into an empty tool slot by itself, and does nothing in the pack.", bare == 0 && worn == 2 && packed == 0 && held == 2, Measure.of("bare", bare), Measure.of("equipped", worn), Measure.of("in the pack", packed), Measure.of("in the hand", held));
    world.game.carried = Stack(named("base:dirt"), 1);
    world.game.clickSlot(SLOT_COUNT, Click.primary);
    world.claim(Topic.crafting, "An equipment slot takes only what is worn there.", world.game.inventory.slots[SLOT_COUNT].isEmpty && world.game.carried.count == 1);
    world.game.carried = Stack.init;
    world.game.inventory.gain(Stack(named("ship:kick-frame"), 1));
    world.claim(Topic.movement, "A kick-frame by itself, equipped, gives the push off walls and not the glide.", world.game.kickOf(world.game.inventory) == Kick.able && !world.game.canGlide());
    world.claim(Topic.crafting, "What is equipped is never spent as an ingredient.", !world.game.canQueue(recipeNamed("ship:strap-glider")));
}

enum string LANGUAGE_DECLARATIONS = `
kind lamp {
    color: color
    bright: flag
    height: range 0..10 ?
    shape: "round" | "beamed" { beam: one -> lamp }
    label: text = ""
    near: many -> lamp
}
`;

ContentGraph languageGraph(string text) {
    ContentGraph graph;
    graph.ownedBy("sample");
    declare(graph, LANGUAGE_DECLARATIONS, "sample");
    loadData(graph, text, "sample");
    graph.freeze();
    return graph;
}

size_t problemsIn(string text) {
    ContentGraph graph = languageGraph(text);
    size_t count = graph.problems.length;
    graph.release();
    return count;
}

void contentLanguage(ref Script world) {
    world.plane(degrees(0));
    ContentGraph graph = languageGraph(`
let most = 4
template plain { color: #102030, shape: round }
lamp a like plain { bright, height: 2..5, label: "holds {sample:b.red}" }
table lamp [color: shape:] { b [#040506 round] }
lamp c { color: #010203, shape: beamed { beam -> a }, near -> [{ color: #000000, shape: round } a] }
extend lamp a { label += "!", near -> b }
`);
    ContentRef a = ContentRef(graph.nodeNamed("sample:a").value, Holder.node);
    foreach (ref problem; graph.problems.slice()) {
        world.check(false, "the sample content has a problem: %.*s", cast(int) problem.message.length, problem.message.ptr);
    }
    world.claim(Topic.mods, "Content names its own things without the mod's name, and templates, tables, colors, ranges, flags and guarded choices become plain attributes and links.", graph.number(a, "red") == 16 && graph.number(a, "bright") == 1 && graph.number(a, "height-above") == 2 && graph.number(a, "height-below") == 5 && graph.number(ContentRef(graph.nodeNamed("sample:b").value, Holder.node), "blue") == 6, Measure.of("problems", graph.problems.length));
    world.claim(Topic.mods, "A number of one thing written into another's text is the number that thing has, and += adds to a text.", graph.textAt(a, "label") == "holds four!");
    graph.release();
    size_t clean = problemsIn(`lamp a { color: #102030, shape: round }`);
    size_t misspelled = problemsIn(`extend lamp absent { bright }`);
    size_t twice = problemsIn(`lamp a { color: #102030, shape: round } lamp a { color: #102030, shape: round }`);
    size_t again = problemsIn(`lamp a { color: #102030, shape: round } extend lamp a { shape: round }`);
    size_t replaced = problemsIn(`lamp a { color: #102030, shape: round } extend lamp a { shape = round }`);
    size_t quoted = problemsIn(`lamp a { color: #102030, shape: "round" }`);
    size_t unguarded = problemsIn(`lamp a { color: #102030, shape: round, beam -> a }`);
    size_t unmet = problemsIn(`lamp a { color: #102030, shape: beamed }`);
    size_t unnamed = problemsIn(`lamp a { color: #102030, shape: round, label: "{sample:gone.red}" }`);
    world.claim(Topic.mods, "Content that extends what is not there, defines a thing twice, sets a field again without saying so, quotes a choice, uses a field its choice does not have, leaves out one it needs or names a number that is not there is reported.", clean == 0 && misspelled > 0 && twice > 0 && again > 0 && replaced == 0 && quoted > 0 && unguarded > 0 && unmet > 0 && unnamed > 0, Measure.of("clean", clean), Measure.of("absent", misspelled), Measure.of("twice", twice), Measure.of("again", again), Measure.of("replaced", replaced), Measure.of("quoted", quoted), Measure.of("unguarded", unguarded), Measure.of("unmet", unmet), Measure.of("unnamed", unnamed));
}

bool isInOrder(const(Listing)[] listings, Station station, ref const Hud hud) {
    uint last = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == UiKind.craft) {
            size_t index = 0;
            while (index < listings.length && listings[index].recipe != spot.action.index) {
                index += 1;
            }
            if (index == listings.length || listings[index].standing < last) {
                return false;
            }
            last = listings[index].standing;
        }
    }
    return true;
}

void uiCraftable(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make();
    uint planks = recipeNamed("game:planks");
    uint workbench = recipeNamed("game:make-workbench");
    world.game.startOver();
    Craftable before = standingOf(world.game, planks);
    world.game.inventory.gain(Stack(named("base:oak-wood"), 1));
    foreach (_; 0 .. recipes().length) {
        world.step();
    }
    Craftable having = standingOf(world.game, planks);
    Craftable other = standingOf(world.game, workbench);
    world.game.openScreen(Screen.character);
    Hud hud;
    hud.build(world.game, controls, 1920, 1080);
    Array!Listing listings = listingsAt(world.game, HAND);
    bool ordered = isInOrder(listings.slice(), HAND, hud);
    uint first = uint.max;
    uint offered = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == UiKind.craft) {
            if (offered == 0) {
                first = spot.action.index;
            }
            offered += 1;
        }
    }
    world.claim(Topic.screens, "What can be made is listed first, then what was once possible, then what never was, which is still listed.", before == Craftable.never && having == Craftable.now && other == Craftable.never && ordered && first == planks && offered > 1, Measure.of("recipes listed", offered));
    world.game.closeScreen();
    world.game.inventory = Inventory.init;
    Craftable spent = standingOf(world.game, planks);
    Writer writer;
    CRAFTABLE.write(world.game, writer);
    world.game.beenCraftable.release();
    Craftable forgotten = standingOf(world.game, planks);
    Remap remap;
    CRAFTABLE.read(world.game, writer.bytes.slice(), remap);
    world.link(Topic.saves, Topic.screens, "What was ever possible to make is remembered, and it is in the save.", spent == Craftable.lacking && forgotten == Craftable.never && standingOf(world.game, planks) == Craftable.lacking);
    writer.bytes.release();
    listings.release();
    hud.release();
}

struct Bench {
    ChunkId chunk;

    BlockSpot set(ref Script world, Cell at, string name) {
        Material material = materialNamed(name);
        Placement spot = Placement(chunk, at);
        world.check(world.game.world.setVoxel(chunk, at, material), "could not set a block on the test bench");
        world.game.settlePlaced(Stack(named(name), 1), material, spot, Placer.init);
        return spotOf(world.game, spot);
    }
}

Bench benchUnder(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    world.step();
    world.check(world.game.aim.spot.exists, "nothing lies under the start of the test bench");
    return Bench(world.game.aim.spot.value.chunk);
}

void writeLine(ref Script world, BlockSpot at, uint line, string text) {
    Label label;
    foreach (letter; text) {
        label.append(letter);
    }
    world.game.machine = at.chunk;
    world.game.machineCell = at.cell;
    keepLine(world.game, line, label);
}

Signal letterSignal(char letter) {
    return Signal(letter - 'a' + 1);
}

bool isShowing(ref Script world, BlockSpot at, string name) {
    Maybe!Material shown = world.game.materialAt(at.chunk, at.cell);
    return shown.exists && shown.value == materialNamed(name);
}

void signalsLogic(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), "game:lever");
        bench.set(world, Cell(2, 3, 3), "game:red-wire");
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), "game:logic-block");
        bench.set(world, Cell(4, 3, 3), "game:red-wire");
        BlockSpot after = bench.set(world, Cell(5, 3, 3), "game:red-wire");
        BlockSpot lamp = bench.set(world, Cell(6, 3, 3), "game:signal-lamp");
        BlockSpot door = bench.set(world, Cell(5, 4, 3), "game:signal-door");
        writeLine(world, logic, 0, "b = a + 2");
        writeLine(world, logic, 1, "c is b times b");
        writeLine(world, lamp, 0, "b > 2");
        writeLine(world, door, 0, "c equals 9");
        world.wait(0.2);
        int idle = signalAt(world.game, after, letterSignal('b'));
        bool dark = isShowing(world, lamp, "game:signal-lamp") && isShowing(world, door, "game:signal-door");
        turnAt(world, lever);
        world.wait(0.2);
        int on = signalAt(world.game, after, letterSignal('b'));
        int squared = signalAt(world.game, after, letterSignal('c'));
        bool lit = isShowing(world, lamp, "game:signal-lamp-lit") && isShowing(world, door, "game:signal-door-open");
        world.claim(Topic.signals, "A logic block makes its signals out of those on the wires touching it and puts them on the wires touching it, a line seeing what the lines above it made, and several signals share one network.", idle == 2 && on == 3 && squared == 9, Measure.of("lever off", idle), Measure.of("lever on", on), Measure.of("made from what a line made", squared));
        world.claim(Topic.signals, "A lamp lights and a door opens while the condition written on it holds.", dark && lit);
        turnAt(world, lever);
        world.wait(0.2);
        world.claim(Topic.signals, "When the condition no longer holds the lamp goes dark and the door closes.", isShowing(world, lamp, "game:signal-lamp") && isShowing(world, door, "game:signal-door"));
        bench.set(world, Cell(2, 4, 3), "game:lever-on");
        turnAt(world, lever);
        world.wait(0.2);
        int both = signalAt(world.game, after, letterSignal('b'));
        world.claim(Topic.signals, "What several blocks give a network is added up.", both == 4, Measure.of("two levers and 2", both));
        Writer writer;
        SIGNALS.write(world.game, writer);
        world.game.signals.clear();
        Remap remap;
        SIGNALS.read(world.game, writer.bytes.slice(), remap);
        writer.bytes.release();
        world.wait(0.2);
        world.link(Topic.saves, Topic.signals, "Signal blocks and what is written on them are in the save.", signalAt(world.game, after, letterSignal('b')) == both);
        world.check(world.game.world.setVoxel(after.chunk, coordsOfBlock(world.game, after), Material.none), "could not take a signal block away");
        world.wait(0.2);
        world.claim(Topic.signals, "Taking a block out of the line cuts it.", isShowing(world, lamp, "game:signal-lamp"));
    }
}

void signalsDisplay(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), "game:lever");
        BlockSpot logic = bench.set(world, Cell(2, 3, 3), "game:logic-block");
        bench.set(world, Cell(3, 3, 3), "game:red-wire");
        bench.set(world, Cell(4, 3, 3), "game:red-wire");
        BlockSpot ones = bench.set(world, Cell(3, 4, 3), "game:signal-display");
        BlockSpot tens = bench.set(world, Cell(3, 2, 3), "game:signal-display");
        BlockSpot hundreds = bench.set(world, Cell(4, 4, 3), "game:signal-display");
        writeLine(world, logic, 0, "b is a times 99");
        writeLine(world, logic, 1, "c is 42 minus b");
        foreach (display; [ones, tens, hundreds]) {
            writeLine(world, display, 0, "c");
        }
        writeLine(world, tens, 1, "1");
        writeLine(world, hundreds, 1, "2");
        world.wait(0.2);
        bool first = isShowing(world, ones, "game:display-2") && isShowing(world, tens, "game:display-4") && isShowing(world, hundreds, "game:signal-display");
        turnAt(world, lever);
        world.wait(0.2);
        bool second = isShowing(world, ones, "game:display-7") && isShowing(world, tens, "game:display-5") && isShowing(world, hundreds, "game:display-minus");
        world.claim(Topic.signals, "A display shows the digit it was told to of the number it was told to, blank before a number and a minus sign in front of one below zero.", first && second, Measure.of("first", 42), Measure.of("then", 42 - 99));
        Material broken = world.game.materialAt(ones.chunk, ones.cell).value;
        uint before = world.game.inventory.countOf(named("game:signal-display"));
        world.game.world.setVoxel(ones.chunk, coordsOfBlock(world.game, ones), Material.none);
        world.game.collectBroken(world.game.inventory, ones.chunk, ones.cell, broken);
        world.claim(Topic.signals, "A display gives back a blank display whatever it shows.", world.game.inventory.countOf(named("game:signal-display")) == before + 1);
    }
}

void signalsColors(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), "game:lever-on");
        BlockSpot red = bench.set(world, Cell(2, 3, 3), "game:red-wire");
        BlockSpot green = bench.set(world, Cell(2, 4, 3), "game:green-wire");
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), "game:logic-block");
        BlockSpot blue = bench.set(world, Cell(4, 3, 3), "game:blue-wire");
        BlockSpot second = bench.set(world, Cell(5, 3, 3), "game:lever");
        writeLine(world, logic, 0, "b = a");
        world.wait(0.2);
        Signal a = letterSignal('a');
        Signal b = letterSignal('b');
        world.claim(Topic.signals, "Wires of different colors that touch do not share signals.", signalAt(world.game, red, a) == 1 && signalAt(world.game, green, a) == 0, Measure.of("on the wire given a lever", signalAt(world.game, red, a)), Measure.of("on the other color beside it", signalAt(world.game, green, a)));
        int bothWays = signalAt(world.game, red, b) + signalAt(world.game, blue, b);
        actAt(world, logic, &turnHeard, wireIndex("game:blue-wire"));
        actAt(world, logic, &turnSent, wireIndex("game:red-wire"));
        turnAt(world, second);
        world.wait(0.2);
        int carried = signalAt(world.game, blue, b);
        int back = signalAt(world.game, red, b);
        int unheard = signalAt(world.game, red, a);
        world.claim(Topic.signals, "A logic block hears and sends on every color touching it until it is told otherwise; hearing red and sending only on blue, it carries a signal one way, and what is given on the blue wire does not reach the red one through it.", bothWays == 2 && carried == 1 && back == 0 && unheard == 1, Measure.of("on red and blue while it hears and sends on both", bothWays), Measure.of("on blue", carried), Measure.of("back on red", back), Measure.of("a on red with a second lever on blue", unheard));
        world.check(isShowing(world, lever, "game:lever-on"), "a lever turned by itself");
    }
}

void signalsTyped(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        bench.set(world, Cell(1, 3, 3), "game:lever-on");
        BlockSpot logic = bench.set(world, Cell(2, 3, 3), "game:logic-block");
        BlockSpot after = bench.set(world, Cell(3, 3, 3), "game:red-wire");
        world.game.machine = logic.chunk;
        world.game.machineCell = logic.cell;
        openSignals(world.game);
        Controls controls = Controls.make();
        Hud hud;
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "A logic block's screen, its lines, the colors it hears and sends on and how to write a line, fits at every size.", broken == 0, Measure.of("that overran", broken));
        hud.build(world.game, controls, 1920, 1080);
        UiAction wanted = actOn(&setLine, 0);
        Maybe!UiAction found;
        foreach (ref spot; hud.hotspots.slice()) {
            if (spot.action == wanted) {
                found = Maybe!UiAction.of(spot.action);
            }
        }
        world.check(found.exists, "the logic block's screen offers no line to write");
        if (found.exists) {
            immutable string[4] lines = ["b = a * 3 + 1", "c = a * 3", "d = c > 2", "e = c < 2"];
            foreach (index, line; lines) {
                world.game.apply(actOn(&setLine, cast(uint) index), Click.primary);
                foreach (typed; line) {
                    typeText(world.game, typed);
                }
                controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
            }
            world.game.closeScreen();
            world.wait(0.2);
            int wrong = signalAt(world.game, after, letterSignal('b'));
            int tripled = signalAt(world.game, after, letterSignal('c'));
            int above = signalAt(world.game, after, letterSignal('d'));
            int below = signalAt(world.game, after, letterSignal('e'));
            world.claim(Topic.signals, "Lines typed on a logic block's screen with = * > < are read as written, and a line with two ops makes nothing.", wrong == 0 && tripled == 3 && above == 1 && below == 0, Measure.of("from b = a * 3 + 1", wrong), Measure.of("from c = a * 3", tripled), Measure.of("from d = c > 2", above), Measure.of("from e = c < 2", below));
        }
        hud.release();
    }
}

enum double SLEEP_SECONDS = 4;

void signalsAsleep(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), "game:logic-block");
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), "game:red-wire");
        writeLine(world, logic, 0, "c is c plus 1");
        world.wait(1);
        Position home = world.game.characterState.position;
        int before = signalAt(world.game, ring, letterSignal('c'));
        world.live();
        world.mode(MovementMode.noclip);
        world.game.character.noclipSpeed = OUTRUN_SPEED;
        world.hold(Key.forward);
        double waited = 0;
        while (!world.isFailed && world.game.materialAt(ring.chunk, ring.cell).exists && waited < OUTRUN_SECONDS * SLEEP_SECONDS) {
            world.wait(0.1);
            waited += 0.1;
        }
        world.release(Key.forward);
        bool gone = !world.game.materialAt(ring.chunk, ring.cell).exists;
        int left = signalAt(world.game, ring, letterSignal('c'));
        world.wait(SLEEP_SECONDS);
        int asleep = signalAt(world.game, ring, letterSignal('c'));
        world.game.supply = ChunkSupply.onDemand;
        world.game.placeAt(home, Length(0));
        world.game.generateWithin(home, Length(1));
        world.wait(0.5);
        int after = signalAt(world.game, ring, letterSignal('c'));
        world.link(Topic.world, Topic.signals, "A machine whose place is not loaded stands still and forgets nothing: a counter left far behind has not counted, and goes on from where it was when its place is loaded again.", gone && left >= before && asleep == left && after > left && after < left + 60, Measure.of("when its place unloaded", left), Measure.of("after waiting away from it", asleep), Measure.of("half a second after coming back", after));
    }
}

enum uint PIPES_IN_LINE = 5;
enum double PIPE_PROBE_SECONDS = 0.01;
enum double MOST_PIPE_SECONDS = 4;
immutable string[3] PIPE_KINDS = ["game:pipe", "game:iron-pipe", "game:steel-pipe"];
immutable double[3] PIPE_CARRY_SECONDS = [0.2, 0.1, 0.05];
enum double PIPE_SLACK_SECONDS = 0.12;

void pipesFaster(ref Script world) {
    double[PIPE_KINDS.length] took = 0;
    uint right = 0;
    Bench bench = benchUnder(world);
    world.setTimestep(Time(PIPE_PROBE_SECONDS));
    foreach (kind, name; PIPE_KINDS) {
        if (!world.isFailed) {
            ubyte lane = cast(ubyte)(2 + 3 * kind);
            BlockSpot from = bench.set(world, Cell(1, lane, 6), "game:chest");
            bench.set(world, Cell(2, lane, 6), "game:pipe-inlet");
            foreach (along; 0 .. PIPES_IN_LINE) {
                bench.set(world, Cell(cast(ubyte)(3 + along), lane, 6), name);
            }
            bench.set(world, Cell(8, lane, 6), "game:pipe-outlet");
            bench.set(world, Cell(9, lane, 6), "game:chest");
            fillChest(world, from, named("base:dirt"), 1);
            double waited = 0;
            while (world.game.pipes.parcels.length == 0 && waited < MOST_PIPE_SECONDS) {
                world.step();
                waited += PIPE_PROBE_SECONDS;
            }
            while (world.game.pipes.parcels.length > 0 && took[kind] < MOST_PIPE_SECONDS) {
                world.step();
                took[kind] += PIPE_PROBE_SECONDS;
            }
            if (fabs(took[kind] - PIPES_IN_LINE * PIPE_CARRY_SECONDS[kind]) < PIPE_SLACK_SECONDS) {
                right += 1;
            }
        }
    }
    world.claim(Topic.pipes, "A better pipe carries faster: an item takes a fifth of a second through each pipe, half that through an iron pipe and a quarter through a steel one.", right == PIPE_KINDS.length, Measure.of("pipes in line", PIPES_IN_LINE), Measure.of("seconds through plain pipes", took[0]), Measure.of("through iron pipes", took[1]), Measure.of("through steel pipes", took[2]));
}

void actAt(ref Script world, BlockSpot at, Act act, uint index) {
    world.game.machine = at.chunk;
    world.game.machineCell = at.cell;
    world.game.apply(actOn(act, index), Click.primary);
}

uint wireIndex(string name) {
    uint index = 0;
    while (index < wires.length && wires.ptr[index] != materialNamed(name)) {
        index += 1;
    }
    assert(index < wires.length);
    return index;
}

void signalsSettings(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Item dirt = named("base:dirt");
        Item sand = named("base:sand");
        Signal ofDirt = signalOfItem(dirt);
        BlockSpot from = bench.set(world, Cell(1, 5, 6), "game:chest");
        bench.set(world, Cell(2, 5, 6), "game:pipe-inlet");
        bench.set(world, Cell(3, 5, 6), "game:pipe");
        BlockSpot valve = bench.set(world, Cell(4, 5, 6), "game:pipe");
        bench.set(world, Cell(5, 5, 6), "game:pipe");
        bench.set(world, Cell(6, 5, 6), "game:pipe-outlet");
        BlockSpot into = bench.set(world, Cell(7, 5, 6), "game:chest");
        BlockSpot red = bench.set(world, Cell(7, 6, 6), "game:red-wire");
        BlockSpot green = bench.set(world, Cell(7, 4, 6), "game:green-wire");
        BlockSpot gate = bench.set(world, Cell(4, 6, 6), "game:blue-wire");
        BlockSpot lever = bench.set(world, Cell(4, 7, 6), "game:lever");
        BlockSpot other = bench.set(world, Cell(4, 4, 6), "game:violet-wire");
        bench.set(world, Cell(4, 3, 6), "game:lever-on");
        BlockSpot[2] set = [into, valve];
        foreach (at; set) {
            world.game.closeScreen();
            world.game.machine = at.chunk;
            world.game.machineCell = at.cell;
            openSignals(world.game);
            Hud hud;
            Controls controls = Controls.make();
            uint broken = 0;
            measureFit(world, hud, controls, broken);
            world.claim(Topic.screens, "The circuit settings of a chest and of a pipe fit at every size.", broken == 0, Measure.of("that overran", broken));
            hud.release();
            world.game.closeScreen();
        }
        fillChest(world, into, dirt, KEPT);
        actAt(world, into, &chooseReads, Reads.contents);
        world.wait(0.2);
        world.claim(Topic.signals, "A chest told to read out what it holds gives it to the wires touching it, of every color.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == KEPT, Measure.of("held", KEPT), Measure.of("on the red wire", signalAt(world.game, red, ofDirt)), Measure.of("on the green wire", signalAt(world.game, green, ofDirt)));
        actAt(world, into, &turnSent, wireIndex("game:green-wire"));
        world.wait(0.2);
        world.claim(Topic.signals, "A block told not to send on a color of wire sends nothing on it.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the green wire", signalAt(world.game, green, ofDirt)));
        writeLine(world, valve, 0, "a above 0");
        writeLine(world, valve, 1, "dirt");
        actAt(world, valve, &turnHeard, wireIndex("game:violet-wire"));
        actAt(world, valve, &chooseReads, Reads.passing);
        actAt(world, valve, &turnSent, wireIndex("game:violet-wire"));
        fillChest(world, from, dirt, MOVED);
        fillChest(world, from, sand, MOVED);
        world.wait(3);
        uint shut = countIn(world, into, dirt);
        uint passed = 0;
        turnAt(world, lever);
        foreach (_; 0 .. 400) {
            world.step();
            passed += signalAt(world.game, gate, ofDirt);
        }
        uint open = countIn(world, into, dirt);
        world.claim(Topic.pipes, "A pipe with a condition carries nothing while it does not hold, by the colors of wire it was told to hear, and only the item it was told to let in.", shut == KEPT && open == KEPT + MOVED && countIn(world, into, sand) == 0, Measure.of("in the far chest while shut", shut), Measure.of("while open", open), Measure.of("of another item", countIn(world, into, sand)));
        world.claim(Topic.signals, "A pipe told to read out each item as it passes gives one tick of signal for each.", passed >= MOVED && signalAt(world.game, gate, ofDirt) == 0 && signalAt(world.game, other, ofDirt) == 0, Measure.of("items", MOVED), Measure.of("steps a signal was seen on", passed));
        writeLine(world, into, TAKES_LINE, "dirt below 8");
        world.wait(0.2);
        fillChest(world, from, dirt, MOVED);
        world.wait(3);
        world.claim(Topic.pipes, "A chest with a condition on taking is given nothing while it does not hold.", countIn(world, into, dirt) == open, Measure.of("held before", open), Measure.of("held after", countIn(world, into, dirt)));
        Writer blocks;
        Writer settings;
        SIGNALS.write(world.game, blocks);
        SETTINGS.write(world.game, settings);
        world.game.signals.clear();
        Remap remap;
        foreach (id; 0 .. itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        SIGNALS.read(world.game, blocks.bytes.slice(), remap);
        SETTINGS.read(world.game, settings.bytes.slice(), remap);
        world.wait(0.2);
        world.link(Topic.saves, Topic.signals, "What a block reads out and the colors of wire it hears and sends on are in the save.", signalAt(world.game, red, ofDirt) == open && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the red wire", signalAt(world.game, red, ofDirt)), Measure.of("on the green wire", signalAt(world.game, green, ofDirt)));
        blocks.bytes.release();
        settings.bytes.release();
        remap.release();
    }
}

enum float LIGHT_LOADED = 1;
enum int SECOND_LAMP_APART = 3;
enum float[4] LIGHT_BANDS = [0, 3, 6, 9];

float reflectedOf(uint light) {
    float sum = 0;
    foreach (part; 0 .. COLOR_PARTS) {
        float root = ((light >> (IRRADIANCE_BITS * part)) & IRRADIANCE_MOST) / cast(float) IRRADIANCE_MOST;
        sum += root * root;
    }
    return sum;
}

float roundingOf(uint light) {
    float sum = 0;
    foreach (part; 0 .. COLOR_PARTS) {
        float code = (light >> (IRRADIANCE_BITS * part)) & IRRADIANCE_MOST;
        sum += (code + 0.25f) / (cast(float) IRRADIANCE_MOST * IRRADIANCE_MOST);
    }
    return sum;
}

struct LightTally {
    uint faces;
    uint lit;
    uint chunks;
    float[LIGHT_BANDS.length - 1] bandLight = 0;
    uint[LIGHT_BANDS.length - 1] bandFaces;

    float meanIn(size_t band) const {
        return bandLight[band] / higherOf(bandFaces[band], 1u);
    }
}

LightTally lightAround(ref Script world, Maybe!Placement lamp) {
    LightTally tally;
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Mesher mesher;
    mesher.setup(dimension);
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.isLive(chunk.slot) && (*graph).needsMesh(chunk)) {
            uint litHere = 0;
            foreach (ref quad; mesher.mesh(*graph, chunk, Level.fine).quads) {
                Vec3!int open = quad.voxel();
                if (((quad.posAxis >> AXIS_SHIFT) & REVERSED_BIT) == 0) {
                    open[quad.axis()] -= 1;
                }
                if (!glowing.has(quad.material()) && isInside(dimension, open)) {
                    tally.faces += 1;
                    if (quad.light != 0) {
                        tally.lit += 1;
                        litHere += 1;
                    }
                    if (lamp.exists && ChunkId(graph.idAt(chunk.slot), chunk.corner) == lamp.value.chunk) {
                        Vec3!int center = lamp.value.coords.as!int();
                        int x = open.x - center.x;
                        int y = open.y - center.y;
                        int z = open.z - center.z;
                        float distance = sqrtf(x * x + y * y + z * z);
                        foreach (band; 0 .. LIGHT_BANDS.length - 1) {
                            if (distance >= LIGHT_BANDS[band] && distance < LIGHT_BANDS[band + 1]) {
                                tally.bandLight[band] += reflectedOf(quad.light);
                                tally.bandFaces[band] += 1;
                            }
                        }
                    }
                }
            }
            if (litHere > 0) {
                tally.chunks += 1;
            }
        }
    }
    mesher.release();
    return tally;
}

struct LitFace {
    uint posAxis;
    uint light;
}

Array!LitFace facesLit(ref Script world, ChunkSlot slot) {
    Array!LitFace made;
    Graph* graph = &world.game.world.graph;
    Mesher mesher;
    mesher.setup(graph.layout.dimension);
    foreach (ref quad; mesher.mesh(*graph, slot, Level.fine).quads) {
        if (!glowing.has(quad.material())) {
            made.append(LitFace(quad.posAxis, quad.light));
        }
    }
    mesher.release();
    return made;
}

Maybe!uint lightOn(ref const Array!LitFace faces, uint posAxis) {
    foreach (face; faces.slice()) {
        if (face.posAxis == posAxis) {
            return Maybe!uint.of(face.light);
        }
    }
    return Maybe!uint.init;
}

Maybe!Placement secondLampSpot(ref Script world, Placement first, ChunkSlot slot) {
    Graph* graph = &world.game.world.graph;
    foreach (direction; DIRECTIONS) {
        Vec3!int cell = first.coords.as!int();
        cell[direction.axis] += SECOND_LAMP_APART * direction.sign;
        Lacking lacking;
        if (isInside(graph.layout.dimension, cell) && (*graph).materialNear(slot, cell, lacking) == Material.none) {
            return Maybe!Placement.of(Placement(first.chunk, Cell(cast(ubyte) cell.x, cast(ubyte) cell.y, cast(ubyte) cell.z)));
        }
    }
    return Maybe!Placement.init;
}

void lampsAdd(ref Script world, Placement first, ChunkSlot slot) {
    Maybe!Placement second = secondLampSpot(world, first, slot);
    world.check(second.exists, "found no open cell for a second lamp");
    if (!world.isFailed) {
        Material lamp = materialNamed("base:light-panel");
        Array!LitFace firstAlone = facesLit(world, slot);
        world.game.world.setVoxel(second.value.chunk, second.value.coords, lamp);
        Array!LitFace both = facesLit(world, slot);
        world.game.world.setVoxel(first.chunk, first.coords, Material.none);
        Array!LitFace secondAlone = facesLit(world, slot);
        world.game.world.setVoxel(first.chunk, first.coords, lamp);
        world.game.world.setVoxel(second.value.chunk, second.value.coords, Material.none);
        uint checked = 0;
        uint summed = 0;
        uint over = 0;
        uint shadowed = 0;
        foreach (face; both.slice()) {
            Maybe!uint one = lightOn(firstAlone, face.posAxis);
            Maybe!uint other = lightOn(secondAlone, face.posAxis);
            if (one.exists && other.exists) {
                checked += 1;
                float apart = reflectedOf(face.light) - reflectedOf(one.value) - reflectedOf(other.value);
                float slack = roundingOf(face.light) + roundingOf(one.value) + roundingOf(other.value);
                if (apart > slack) {
                    over += 1;
                } else if (apart < -slack) {
                    shadowed += 1;
                } else if (one.value != 0 && other.value != 0) {
                    summed += 1;
                }
            }
        }
        world.claim(Topic.blocks, "Light from lamps adds up: with two lamps a face carries the sum of what each lamp alone gives it, and less only where one lamp's block hides the other.", over == 0 && summed > 0, Measure.of("faces checked", checked), Measure.of("lit by both, carrying the sum", summed), Measure.of("in a lamp's shadow", shadowed), Measure.of("over the sum", over));
        firstAlone.release();
        both.release();
        secondAlone.release();
    }
}

void lightLamp(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.game.world.setVoxel(spot.value.chunk, spot.value.coords, materialNamed("base:light-panel")), "could not set a lamp down");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        world.game.generateWithin(world.game.characterState.position, Length(LIGHT_LOADED));
        ChunkSlot slot = ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner);
        graph.chunks.existing(slot).glow = Glow.shown;
        graph.lamps = Glow.shown;
        LightTally open = lightAround(world, Maybe!Placement.of(spot.value));
        world.claim(Topic.blocks, "A glowing block lights the open faces around it, more the nearer they are, and its light crosses the borders between chunks.", open.lit > 0 && open.meanIn(0) > open.meanIn(1) && open.meanIn(1) > open.meanIn(2) && open.chunks > 1, Measure.of("faces checked", open.faces), Measure.of("lit", open.lit), Measure.of("mean light within 3 cells", open.meanIn(0)), Measure.of("from 3 to 6 cells", open.meanIn(1)), Measure.of("from 6 to 9 cells", open.meanIn(2)), Measure.of("chunks with lit faces", open.chunks));
        lampsAdd(world, spot.value, slot);
        foreach (direction; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(spot.value, direction);
            if (beside.exists && beside.value.material == Material.none) {
                world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, materialNamed("base:wood-planks"));
            }
        }
        LightTally walled = lightAround(world, Maybe!Placement.init);
        world.claim(Topic.blocks, "Light does not pass through blocks: a lamp walled in on every side lights no face outside.", walled.lit == 0, Measure.of("faces checked", walled.faces), Measure.of("lit", walled.lit));
    }
}

enum uint MOST_FACES = 6;

struct FaceJoins {
    uint[MOST_FACES] counts;
    uint faces;
    uint all;
}

FaceJoins joinsOn(ref Script world, Placement at) {
    FaceJoins made;
    Graph* graph = &world.game.world.graph;
    Mesher mesher;
    mesher.setup(graph.layout.dimension);
    foreach (ref quad; mesher.mesh(*graph, ChunkSlot(graph.slotOf(at.chunk.node).value, at.chunk.corner), Level.fine).quads) {
        Vec3!int solid = quad.voxel();
        if (((quad.posAxis >> AXIS_SHIFT) & REVERSED_BIT) != 0) {
            solid[quad.axis()] -= 1;
        }
        if (solid == at.coords.as!int()) {
            uint joined = joinsOfColumn(((quad.materialWindow >> WINDOW_SHIFT) & (WINDOWS_PER_SIDE * WINDOWS_PER_SIDE - 1)) % WINDOWS_PER_SIDE);
            uint count = 0;
            foreach (side; 0 .. MARK_SIDES) {
                if ((joined & (1u << side)) != 0) {
                    count += 1;
                }
            }
            made.counts[made.faces] = count;
            made.faces += 1;
            made.all += count;
        }
    }
    mesher.release();
    return made;
}

void layInAir(ref Script world, Placement at, string name) {
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(at, direction);
        if (beside.exists && !isSignalBlock(beside.value.material)) {
            world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, Material.none);
        }
    }
    world.check(world.game.world.setVoxel(at.chunk, at.coords, materialNamed(name)), "could not lay a wire");
}

void signalsMarks(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Placement middle = Placement(bench.chunk, Cell(5, 5, 5));
        layInAir(world, middle, "game:red-wire");
        uint[5] seen;
        seen[0] = joinsOn(world, middle).all;
        immutable Cell[4] arms = [Cell(4, 5, 5), Cell(6, 5, 5), Cell(5, 4, 5), Cell(5, 6, 5)];
        bool right = seen[0] == 0;
        foreach (laid, arm; arms) {
            layInAir(world, Placement(bench.chunk, arm), "game:red-wire");
            FaceJoins joins = joinsOn(world, middle);
            uint most = 0;
            foreach (count; joins.counts[0 .. joins.faces]) {
                most = higherOf(most, count);
            }
            seen[laid + 1] = most;
            right = right && most == laid + 1 && joins.faces == MOST_FACES - laid - 1;
        }
        world.claim(Topic.signals, "The mark on a wire runs to each side where a wire of its color lies beside it: none alone, then an end, a line, a T and a cross as the sides fill.", right, Measure.of("alone", seen[0]), Measure.of("one beside it", seen[1]), Measure.of("two", seen[2]), Measure.of("three", seen[3]), Measure.of("four", seen[4]));
        layInAir(world, Placement(bench.chunk, arms[3]), "game:green-wire");
        FaceJoins mixed = joinsOn(world, middle);
        world.claim(Topic.signals, "The mark on a wire does not run to a wire of another color.", mixed.counts[0] <= 3 && mixed.counts[1] <= 3, Measure.of("sides it runs to", mixed.counts[0]));
        layInAir(world, Placement(bench.chunk, arms[3]), "game:logic-block");
        FaceJoins meeting = joinsOn(world, middle);
        uint most = 0;
        foreach (count; meeting.counts[0 .. meeting.faces]) {
            most = higherOf(most, count);
        }
        world.claim(Topic.signals, "The mark on a wire runs on into a logic block touching it, which hears and sends on it.", most == 4, Measure.of("sides it runs to", most));
        ubyte last = cast(ubyte)(world.game.world.graph.layout.dimension - 1);
        uint crossed = 0;
        foreach (direction; DIRECTIONS) {
            Cell edge = Cell(9, 9, 9);
            edge[direction.axis] = boundaryOf(cast(ubyte)(last + 1), direction.sign);
            Placement near = Placement(bench.chunk, edge);
            Maybe!Held far = world.game.heldBeside(near, direction);
            if (far.exists) {
                layInAir(world, near, "game:red-wire");
                layInAir(world, far.value.at, "game:red-wire");
                FaceJoins here = joinsOn(world, near);
                FaceJoins there = joinsOn(world, far.value.at);
                if (here.faces == MOST_FACES - 1 && there.faces == MOST_FACES - 1 && here.all == MOST_FACES - 2 && there.all == MOST_FACES - 2) {
                    crossed += 1;
                }
                world.game.world.setVoxel(near.chunk, near.coords, Material.none);
                world.game.world.setVoxel(far.value.at.chunk, far.value.at.coords, Material.none);
            }
        }
        world.claim(Topic.signals, "The marks on two wires meet across the border of a chunk, on every side of it.", crossed == DIRECTIONS.length, Measure.of("borders", DIRECTIONS.length), Measure.of("crossed", crossed));
    }
}

enum uint FLIGHT_LANES = 6;
enum uint FLIGHT_MIDDLE_LANE = 2;
enum double FLIGHT_DOORSTEP = 4;
enum float FLIGHT_STOP_LIFT = 2.8f;
enum uint LEAST_WORLDS_FLIGHTS = 1;

Position strokeSpot(ref Script world, NodeId node, ref const Stroke stroke, ref const Stroke beside, float along) {
    Vec4!double first = stroke.start.as!double() * cosh(along) + stroke.along.as!double() * sinh(along);
    Vec4!double second = beside.start.as!double() * cosh(along) + beside.along.as!double() * sinh(along);
    Vec4!double sum = first + second;
    Vec4!double middle = sum * (1 / sqrt(-sum.minkowski(sum)));
    Graph* graph = &world.game.world.graph;
    Position floor = (*graph).ensureNormalized(Position(node, Moved!float.shiftTo(Point!float(middle.as!float()))));
    float lift = world.game.blockLength().value * FLIGHT_STOP_LIFT;
    return (*graph).ensureNormalized((*graph).movedBy(floor, (*graph).ensureGravityAt(floor).up.scaled(lift)));
}

Array!Position flightPath(ref Script world, uint tile) {
    const(Painted)* painted = &world.game.world.graph.structures.blueprint.tiles.ptr[tile].painted;
    Array!Stroke floors;
    float floorRadius = world.game.blockLength().value * 1.5f;
    foreach (ref stroke; painted.strokes.slice()) {
        if (stroke.form == StrokeForm.built && stroke.material != Material.none && stroke.startRadius < floorRadius) {
            floors.append(stroke);
        }
    }
    Array!Position stops;
    uint pieces = cast(uint) floors.length / FLIGHT_LANES;
    NodeId node = painted.strokeRuns.ptr[0].node;
    void add(uint piece, float along) {
        uint lane = piece * FLIGHT_LANES + FLIGHT_MIDDLE_LANE;
        stops.append(strokeSpot(world, node, floors.ptr[lane], floors.ptr[lane + 1], along));
    }
    uint doors = 0;
    uint[2] door;
    foreach (piece; 0 .. pieces) {
        if (floors.ptr[piece * FLIGHT_LANES].length > 2 * floors.ptr[0].length) {
            door[lowerOf(doors, 1u)] = piece;
            doors += 1;
        }
    }
    if (doors == 2) {
        add(door[0], cast(float)(floors.ptr[door[0] * FLIGHT_LANES].length - FLIGHT_DOORSTEP * world.game.blockLength().value));
        foreach_reverse (piece; 0 .. door[0] + 1) {
            add(piece, 0);
        }
        foreach (piece; door[0] + 1 .. door[1] + 1) {
            add(piece, 0);
        }
        add(door[1], cast(float)(floors.ptr[door[1] * FLIGHT_LANES].length - FLIGHT_DOORSTEP * world.game.blockLength().value));
    }
    floors.release();
    return stops;
}

bool walksThrough(ref Script world, const(Position)[] stops) {
    size_t reached = climb.followPath(world, stops);
    if (reached < stops.length) {
        world.wait(walk.SETTLE_SECONDS);
        RouteWaypoint over = climb.waypointTo(world, stops[reached]);
        if (world.isOnGround() && over.horizontal.value < climb.PASSED_DISTANCE && fabs(over.rise.value) < world.game.character.height.value) {
            reached += 1 + climb.followPath(world, stops[reached + 1 .. $]);
        }
    }
    return reached >= stops.length;
}

void straightWorlds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    NearbyScratch scratch;
    foreach (node; scratch.collectAll(*graph, Position(graph.idAt(graph.anchorSlot), Position.origin().local), STROKE_REACH_RADIUS)) {
        (*graph).ensureStructureAt(node.slot);
    }
    scratch.release();
    uint flights = 0;
    uint walked = 0;
    uint back = 0;
    uint open = 0;
    uint tiles = cast(uint) graph.structures.blueprint.tiles.length;
    foreach (tile; 0 .. tiles) {
        const(TileRecord)* record = &graph.structures.blueprint.tiles.ptr[tile];
        if (!world.isFailed && !record.isDropped && record.painted.strokes.length > 0 && record.horosphere != ROOT && record.painted.strokes.ptr[record.painted.strokes.length - 1].form == StrokeForm.built) {
            Array!Position stops = flightPath(world, tile);
            if (stops.length > 4) {
                flights += 1;
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                if (walksThrough(world, stops.slice())) {
                    walked += 1;
                    world.press(1, Key.forward);
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    }
                }
                foreach (index; 0 .. stops.length / 2) {
                    Position held = stops.ptr[index];
                    stops.ptr[index] = stops.ptr[stops.length - 1 - index];
                    stops.ptr[stops.length - 1 - index] = held;
                }
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                if (walksThrough(world, stops.slice())) {
                    back += 1;
                    world.press(1, Key.forward);
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    }
                }
            }
            stops.release();
        }
    }
    world.claim(Topic.structures, "Every straight flight near the start of Worlds is walked from its lower door to its upper one and back, and each door lets the body out onto its ground.", flights >= LEAST_WORLDS_FLIGHTS && walked == flights && back == flights && open == 2 * flights, Measure.of("flights", flights), Measure.of("walked up", walked), Measure.of("walked down", back), Measure.of("doors walked out of", open));
}

enum int COUNTED_SECONDS = 2;

void signalsCounter(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), "game:logic-block");
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), "game:red-wire");
        writeLine(world, logic, 0, "c = c + 1");
        world.wait(0.2);
        int before = signalAt(world.game, ring, letterSignal('c'));
        world.wait(COUNTED_SECONDS);
        int counted = signalAt(world.game, ring, letterSignal('c')) - before;
        world.claim(Topic.signals, "A name a logic block makes is its own and reads what it made the tick before, not the wire it also hears it on: adding one each time, it counts sixty a second.", counted >= 60 * COUNTED_SECONDS - 2 && counted <= 60 * COUNTED_SECONDS + 2, Measure.of("counted", counted), Measure.of("seconds", COUNTED_SECONDS));
        writeLine(world, logic, 0, "c is c pulse 1");
        world.wait(0.2);
        world.claim(Topic.signals, "A line that is not understood makes nothing.", signalAt(world.game, ring, letterSignal('c')) == 0);
    }
}

uint countIn(ref Script world, BlockSpot chest, Item item) {
    MaybeIndex!uint found = chestAt(world.game, chest);
    if (found.exists) {
        return world.game.chests.ptr[found.value].held.countOf(item);
    } else {
        return 0;
    }
}

void fillChest(ref Script world, BlockSpot chest, Item item, uint count) {
    uint index = ensureChest(world.game, chest);
    world.game.chests.ptr[index].held.gain(Stack(item, count));
}

enum uint MOVED = 5;
enum uint MORE = 20;
enum uint KEPT = 8;

void pipesCarry(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot from = bench.set(world, Cell(1, 5, 6), "game:chest");
        BlockSpot inlet = bench.set(world, Cell(2, 5, 6), "game:pipe-inlet");
        bench.set(world, Cell(3, 5, 6), "game:pipe");
        BlockSpot middle = bench.set(world, Cell(4, 5, 6), "game:pipe");
        bench.set(world, Cell(5, 5, 6), "game:pipe");
        bench.set(world, Cell(6, 5, 6), "game:pipe");
        BlockSpot outlet = bench.set(world, Cell(7, 5, 6), "game:pipe-outlet");
        BlockSpot into = bench.set(world, Cell(8, 5, 6), "game:chest");
        Item dirt = named("base:dirt");
        Item sand = named("base:sand");
        writeLine(world, inlet, 1, "dirt");
        fillChest(world, from, dirt, MOVED);
        fillChest(world, from, sand, MOVED);
        uint shown = 0;
        foreach (_; 0 .. 60) {
            world.wait(0.1);
            MaybeIndex!uint carried = parcelAt(world.game, middle);
            if (carried.exists) {
                const(Parcel)* parcel = &world.game.pipes.parcels.ptr[carried.value];
                float first = shareMoved(world.game, *parcel);
                world.step();
                MaybeIndex!uint still = parcelAt(world.game, middle);
                if (parcel.from.exists && wayTo(world.game, parcel.from.value, middle).magnitude == 1 && still.exists && shareMoved(world.game, world.game.pipes.parcels.ptr[still.value]) >= first) {
                    shown += 1;
                }
            }
        }
        uint moved = countIn(world, into, dirt);
        world.claim(Topic.pipes, "An inlet takes items out of a chest one at a time, pipes carry them and an outlet puts them into another chest, and none is lost.", moved == MOVED && countIn(world, from, dirt) == 0 && world.game.pipes.parcels.length == 0, Measure.of("put in", MOVED), Measure.of("came out", moved));
        world.claim(Topic.pipes, "An inlet told what to move moves only that.", countIn(world, from, sand) == MOVED && countIn(world, into, sand) == 0);
        world.claim(Topic.pipes, "An item in a pipe is shown on its way from the block it came out of, further along the longer it has been there.", shown > 0 && isShowing(world, middle, "game:pipe"), Measure.of("times seen on its way", shown));
        bench.set(world, Cell(7, 4, 6), "game:red-wire");
        bench.set(world, Cell(8, 4, 6), "game:tally");
        writeLine(world, outlet, 0, "dirt below 8");
        world.wait(0.2);
        fillChest(world, from, dirt, MORE);
        world.wait(8);
        uint held = countIn(world, into, dirt);
        uint waiting = 0;
        foreach (ref parcel; world.game.pipes.parcels.slice()) {
            waiting += parcel.stack.count;
        }
        uint left = countIn(world, from, dirt);
        world.link(Topic.signals, Topic.pipes, "A tally on a chest and a condition on its outlet keep the chest at a set number, and everything else waits.", held == KEPT && held + waiting + left == MOVED + MORE, Measure.of("in the chest", held), Measure.of("in the pipes", waiting), Measure.of("left behind", left));
        Writer writer;
        PIPES.write(world.game, writer);
        size_t parcels = world.game.pipes.parcels.length;
        world.game.pipes.clear();
        Remap remap;
        foreach (id; 0 .. itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        PIPES.read(world.game, writer.bytes.slice(), remap);
        writer.bytes.release();
        remap.release();
        world.link(Topic.saves, Topic.pipes, "Items on their way through pipes are in the save.", world.game.pipes.parcels.length == parcels && world.game.pipes.inlets.length == 1, Measure.of("items in the pipes", parcels));
        uint before = world.game.inventory.countOf(dirt);
        Item pipe = named("game:pipe");
        uint pipes = world.game.inventory.countOf(pipe);
        bool any = parcels > 0;
        if (any) {
            BlockSpot at = world.game.pipes.parcels.ptr[0].at;
            Material broken = world.game.materialAt(at.chunk, at.cell).value;
            world.game.world.setVoxel(at.chunk, coordsOfBlock(world.game, at), Material.none);
            world.game.collectBroken(world.game.inventory, at.chunk, at.cell, broken);
        }
        world.claim(Topic.pipes, "Breaking a pipe gives back the pipe and what was in it.", any && world.game.inventory.countOf(dirt) == before + 1 && world.game.inventory.countOf(pipe) == pipes + 1);
    }
}

enum string SCENE_WITH_CHOICES = "stair";

void checkSceneChoices(ref Script world, ref Hud hud, ref Controls controls) {
    uint scene = sceneNamed(SCENE_WITH_CHOICES);
    world.check(scene < sceneCount(), "no debug structure is named %s", SCENE_WITH_CHOICES.ptr);
    if (!world.isFailed) {
        const(Parameter)[] parameters = sceneParametersAt(scene);
        uint choices = 0;
        foreach (ref parameter; parameters) {
            choices += cast(uint) parameter.choices.length;
        }
        world.game.openScreen(Screen.newWorld);
        UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
        world.game.apply(creative, Click.primary);
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint offered = hotspotsOf(hud, UiKind.pickChoice);
        foreach (index, ref parameter; parameters) {
            UiAction last = {kind: UiKind.pickChoice, index: cast(uint)(index * MOST_CHOICES + parameter.choices.length - 1)};
            world.game.apply(last, Click.primary);
        }
        StructureProblem problem = restartGame(world.game, worldgenOf(world.game.worlds.picked.value));
        Choices started = world.game.world.graph.worldgen.choices();
        uint kept = 0;
        foreach (index, ref parameter; parameters) {
            if (started.picked[index] == parameter.choices.length - 1) {
                kept += 1;
            }
        }
        world.claim(Topic.screens, "A scene that takes choices offers every one of them on the new world screen, and the scene starts with the ones picked.", parameters.length > 0 && offered == choices && !problem.isPresent && kept == parameters.length, Measure.of("choices offered", offered), Measure.of("choices the scene has", choices), Measure.of("picks the scene started with", kept));
    }
}

enum double CHEAT_WALK_SECONDS = 2;
enum float CHEAT_HOME_TOLERANCE = 1e-3f;

void uiCheats(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Position start = world.game.home.value;
    world.press(CHEAT_WALK_SECONDS, Key.forward);
    world.game.toggleMark();
    world.game.openScreen(Screen.cheats);
    Hud hud;
    Controls controls = Controls.make();
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint offered = hotspotsOf(hud, UiKind.act);
    uint expected = cast(uint)(MovementMode.max + 1 + presets.length + BUILT_IN_CHEATS.length + cheats.length);
    world.claim(Topic.screens, "The cheats screen offers every movement mode, every perception preset and every cheat.", offered == expected, Measure.of("offered", offered), Measure.of("expected", expected));
    uint widens = presetIndexOf(world, "base:wide");
    uint lightens = presetIndexOf(world, "base:light");
    world.game.toggleSense(widens);
    world.game.toggleSense(lightens);
    float wide = world.game.perception.level[Channel.fieldOfView].value;
    float light = world.game.perception.level[Channel.gravity].value;
    world.game.toggleSense(0);
    float after = world.game.perception.level[Channel.fieldOfView].value;
    world.claim(Topic.screens, "Two ways of seeing chosen on the cheats screen act together, and plain drops them all.", wide > 0 && light < 0 && !(after > 0), Measure.of("field of view, both chosen", wide), Measure.of("gravity, both chosen", light), Measure.of("field of view after plain", after));
    world.game.openScreen(Screen.map);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint travelling = hotspotsOf(hud, UiKind.act);
    world.game.rules = Rules.survival;
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint staying = hotspotsOf(hud, UiKind.act);
    uint places = cast(uint) world.game.marks.length + 1;
    world.claim(Topic.screens, "In creative the map offers to go to home and to each mark, and in survival it does not.", travelling == staying + places, Measure.of("buttons in creative", travelling), Measure.of("buttons in survival", staying), Measure.of("places listed", places));
    world.game.apply(actOn(&goToPlace, 0), Click.primary);
    Position back = world.game.characterState.position;
    float apart = largestDifference(start.local, back.local);
    world.claim(Topic.screens, "Going home from the map puts the body back at home, where the world started it.", back.node == start.node && apart < CHEAT_HOME_TOLERANCE, Measure.of("frame off by", apart));
    hud.release();
}

uint presetIndexOf(ref Script world, string name) {
    MaybeIndex!uint found = presetNamed(name);
    world.check(found.exists, "no mod defines the perception preset %s", name.ptr);
    if (found.exists) {
        return found.value;
    } else {
        return 0;
    }
}

enum uint COLLECTOR_SLOT = 8;
enum double COLLECTING_SECONDS = 30;
enum float COLLECTED_TOLERANCE = 1e-3f;

void plantCollector(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(COLLECTOR_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "could not place the collector");
    world.wait(COLLECTING_SECONDS);
    world.interact();
    world.check(world.game.screen == Screen.machine && world.game.machineScreen == collectorScreen, "right clicking the collector did not open it");
    world.game.breatheMachine();
    const(Body)* body = &world.game.organism.body;
    world.check(body.count == GAS_COUNT, "breathing the collected air dosed %u gases", body.count);
    if (!world.isFailed) {
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        AirMix air = airOf(world.game.world.graph.stateAt(slot).climate.climate());
        float expected = air.fractions[0].value * COLLECTION_RATE.value * cast(float) COLLECTING_SECONDS;
        float held = body.species[0].lung.value + body.species[0].blood.value;
        world.link(Topic.air, Topic.body, "A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.", fabs(held - expected) < COLLECTED_TOLERANCE + expected * 0.05f, Measure.of("seconds collecting", COLLECTING_SECONDS), Measure.of("first gas breathed in", held), Measure.of("predicted", expected));
        world.game.breatheMachine();
        float again = body.species[0].lung.value + body.species[0].blood.value;
        world.check(fabs(again - held) < COLLECTED_TOLERANCE, "collecting again at once added %.4f", again - held);
    }
}

enum uint BEACON_SLOT = 9;
enum float BEACON_AWAY = 6.0f;
enum float BEACON_DISTANCE_TOLERANCE = 0.3f;
enum double BEHIND_DEGREES = 150;

void beaconHome(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(BEACON_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.beacons.length == 1, "placed no beacon");
    if (!world.isFailed) {
        world.look(degrees(0), degrees(-AHEAD_DEGREES));
        float near = world.game.sightingOf(world.game.beacons.ptr[0]).distance.value;
        world.mode(MovementMode.noclip);
        world.press(BEACON_AWAY / walk.NOCLIP_SPEED, Key.back);
        world.step();
        BeaconSighting far = world.game.sightingOf(world.game.beacons.ptr[0]);
        double toward = world.game.yawToward(far.direction).value / RADIANS_PER_DEGREE;
        world.claim(Topic.navigation, "Backing straight away from a beacon, its distance grows by the distance travelled.", fabs(far.distance.value - near - BEACON_AWAY) < BEACON_DISTANCE_TOLERANCE, Measure.of("distance at first", near), Measure.of("backed away by", BEACON_AWAY), Measure.of("distance then", far.distance.value));
        world.claim(Topic.navigation, "A beacon the player backed away from still lies ahead.", fabs(toward) < 180 - BEHIND_DEGREES, Measure.of("direction off straight ahead (degrees)", toward));
        world.press(BEACON_AWAY / walk.NOCLIP_SPEED, Key.forward);
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        world.look(degrees(0), degrees(AHEAD_DEGREES));
        world.check(world.breakBlock() && world.game.beacons.length == 0, "breaking the beacon left %zu beacons", world.game.beacons.length);
    }
}

enum float SAVE_WALK = 0.5f;
enum double SAVE_STROLL_SECONDS = 1;
enum float SAVE_PLACE_TOLERANCE = 1e-3f;

void saveRoundTrip(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(SAVE_WALK / walk.NOCLIP_SPEED, Key.forward);
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.press(SAVE_STROLL_SECONDS, Key.forward);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "placed a block to save");
    world.dose();
    world.wait(1);
    world.game.toggleMark();
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    world.game.marks.ptr[0].name.append('a');
    world.game.toggleRecording();
    world.press(SAVE_STROLL_SECONDS, Key.forward);
    world.game.toggleRecording();
    world.game.clones.ptr[0].inventory.gain(Stack(named("base:wood-planks"), GIVEN_BLOCKS));
    world.game.clones.ptr[0].name.append('b');
    Molecule desk = conjugated(Molecule.init).withFragment(SHELF_CELLS[1], Fragment.of(SHELF_FRAGMENTS[1]));
    world.game.pharma.catalog.molecule = desk;
    Writer writer;
    writeGame(world.game, writer);
    ClientConfig config;
    Game copy = Game.make(world.game.world.graph.worldgen, config.reach);
    copy.supply = ChunkSupply.onDemand;
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), copy, data);
    world.check(problem is null, "the save did not read back: it %s", problem);
    if (problem is null) {
        applyEdits(copy, data);
        StructureProblem placed = copy.placeStructure();
        world.check(!placed.isPresent, "the copy's world did not start");
        applyState(copy, data);
        world.claim(Topic.saves, "A save keeps every block the player changed.", copy.world.graph.edits.cellCount == world.game.world.graph.edits.cellCount, Measure.of("blocks changed", world.game.world.graph.edits.cellCount), Measure.of("loaded back", copy.world.graph.edits.cellCount));
        world.claim(Topic.saves, "A save keeps the inventory.", copy.inventory == world.game.inventory);
        world.claim(Topic.saves, "A save keeps the shape set on the catalog desk.", copy.pharma.catalog.molecule == desk);
        world.claim(Topic.saves, "A save keeps what is in the body.", copy.organism.body.count == world.game.organism.body.count && copy.organism.body.species[0].blood == world.game.organism.body.species[0].blood, Measure.of("compounds in the body", world.game.organism.body.count));
        Position here = world.game.characterState.position;
        Position there = copy.characterState.position;
        float apart = (here.local * Point!float.origin()).distance(there.local * Point!float.origin());
        world.claim(Topic.saves, "A save keeps where the player stands.", here.node == there.node && apart < SAVE_PLACE_TOLERANCE, Measure.of("came back this far away", apart));
        float markApart = float.infinity;
        if (copy.marks.length == 1 && copy.marks.ptr[0].at.node == world.game.marks.ptr[0].at.node && copy.marks.ptr[0].name == world.game.marks.ptr[0].name) {
            markApart = (copy.marks.ptr[0].at.local * Point!float.origin()).distance(world.game.marks.ptr[0].at.local * Point!float.origin());
        }
        size_t framesKept = 0;
        uint carried = 0;
        float startApart = float.infinity;
        if (copy.clones.length == 1 && copy.clones.ptr[0].name == world.game.clones.ptr[0].name) {
            framesKept = copy.clones.ptr[0].tape.frames.length;
            carried = copy.clones.ptr[0].inventory.countOf(named("base:wood-planks"));
            startApart = apartOn(world, world.game.clones.ptr[0].tape.start.position, copy.clones.ptr[0].tape.start.position);
        }
        world.link(Topic.saves, Topic.clones, "A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.", copy.clones.length == world.game.clones.length && framesKept == world.game.clones.ptr[0].tape.frames.length && carried == GIVEN_BLOCKS && startApart < SAVE_PLACE_TOLERANCE, Measure.of("clones loaded back", copy.clones.length), Measure.of("frames", framesKept), Measure.of("blocks it holds", carried), Measure.of("start came back this far", startApart));
        world.link(Topic.saves, Topic.navigation, "A save keeps the player's marks, their names and which one the map leads to.", markApart < SAVE_PLACE_TOLERANCE && copy.led == world.game.led, Measure.of("marks loaded back", copy.marks.length), Measure.of("mark came back this far from where it was", markApart), Measure.of("leading to mark", copy.led.value));
    }
    Game other = Game.make(Worldgen.makeDefault(), config.reach);
    SaveData refused;
    world.claim(Topic.saves, "A save made in one world does not load into another.", readGame(writer.bytes.slice(), other, refused) !is null);
    refused.release();
    other.release();
    data.release();
    copy.release();
    writer.bytes.release();
}

enum float EDIT_AWAY = 12.0f;
enum float EDIT_RISE = 0.5f;
enum double EDIT_LOAD_SECONDS = 3;
enum double EDIT_AHEAD_DEGREES = 30;
enum double MOST_EVICTION_SECONDS = 30;

void travel(ref Script world, Key along) {
    world.press(EDIT_RISE / walk.NOCLIP_SPEED, Key.up);
    world.press(EDIT_AWAY / walk.NOCLIP_SPEED, along);
    world.press(EDIT_RISE / walk.NOCLIP_SPEED, Key.down);
    world.wait(EDIT_LOAD_SECONDS);
}

Maybe!Material storedAt(ref Script world, Placement placement) {
    const(Graph)* graph = &world.game.world.graph;
    MaybeIndex!uint slot = graph.slotOf(placement.chunk.node);
    if (slot.exists && graph.chunks.at(ChunkSlot(slot.value, placement.chunk.corner)).state == ChunkState.populated) {
        return Maybe!Material.of(graph.chunks.at(ChunkSlot(slot.value, placement.chunk.corner)).voxels.at(cellIndex(graph.layout.dimension, placement.coords.x, placement.coords.y, placement.coords.z)));
    } else {
        return Maybe!Material.init;
    }
}

void liveEditKept(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.live();
    world.mode(MovementMode.noclip);
    travel(world, Key.forward);
    world.look(degrees(0), degrees(EDIT_AHEAD_DEGREES));
    Maybe!Placement target = world.game.world.placementTarget();
    world.check(target.exists && world.placeBlock(), "could not place the block to keep");
    if (!world.isFailed) {
        NodeId edited = target.value.chunk.node;
        Maybe!Material placed = world.targetMaterial();
        world.look(degrees(0), degrees(-EDIT_AHEAD_DEGREES));
        travel(world, Key.back);
        double waited = 0;
        while (!world.isFailed && world.game.world.graph.slotOf(edited).exists && waited < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            waited += ONSET_STEP_SECONDS;
        }
        world.check(!world.game.world.graph.slotOf(edited).exists, "the edited node is still loaded %.0f s after going %.0f back toward the root, so nothing was evicted", MOST_EVICTION_SECONDS, EDIT_AWAY);
        travel(world, Key.forward);
        Maybe!Material back = storedAt(world, target.value);
        const(char)[] before = walk.nameOf(placed);
        const(char)[] after = walk.nameOf(back);
        world.claim(Topic.world, "A block the player placed is still there after its cell was dropped and made again.", placed.exists && back.exists && back.value == placed.value, Measure.of("placed", before), Measure.of("found afterwards", after));
    }
}

enum double FAR_CLIMB_SECONDS = 2;
enum uint FAR_LEGS = 8;
enum float FAR_LEG_DISTANCE = 4.0f;
enum float ALTITUDE_DRIFT = 0.01f;
enum float MOST_PROBE_DEPTH = 2.0f;
enum double AWAY_FROM_TREE_DEGREES = 180;
enum Length CLOSE = Length(0.5f);

struct Probe {
    Maybe!Material below;
    float depth = 0;
}

Probe groundBelow(ref Script world) {
    uint mostSteps = cast(uint)(MOST_PROBE_DEPTH / (walk.NOCLIP_SPEED * world.timestep.value) + 0.999f);
    Maybe!Material below = walk.lookBelow(world);
    uint steps = 0;
    world.hold(Key.down);
    while (!world.isFailed && !below.exists && steps < mostSteps) {
        world.step();
        steps += 1;
        below = walk.lookBelow(world);
    }
    world.release(Key.down);
    world.hold(Key.up);
    foreach (_; 0 .. steps) {
        world.step();
    }
    world.release(Key.up);
    return Probe(below, steps * walk.NOCLIP_SPEED * world.timestep.value);
}

void liveFar(ref Script world) {
    world.live();
    world.look(degrees(AWAY_FROM_TREE_DEGREES), degrees(0));
    world.mode(MovementMode.fly);
    world.press(FAR_CLIMB_SECONDS, Key.up);
    world.mode(MovementMode.noclip);
    float start = world.altitude().value;
    foreach (leg; 0 .. FAR_LEGS) {
        world.press(FAR_LEG_DISTANCE / walk.NOCLIP_SPEED, Key.forward);
        float altitude = world.altitude().value;
        UnloadedCount unloaded = world.unloadedWithin(CLOSE);
        Probe probe = groundBelow(world);
        world.check(fabs(altitude - start) < ALTITUDE_DRIFT && probe.below.exists, "after %.0f units: altitude %.3f from %.3f, %u fresh %u generating %u nodes missing, %s below within %.2f", (leg + 1) * FAR_LEG_DISTANCE, altitude, start, unloaded.fresh, unloaded.generating, unloaded.missingNodes, textFor(probe.below.exists, "something", "nothing"), probe.depth);
    }
    world.link(Topic.movement, Topic.world, "Flying far and fast over Worlds, the body holds its height and there is always ground loaded below it.", !world.isFailed, Measure.of("legs flown", FAR_LEGS), Measure.of("each this long", FAR_LEG_DISTANCE));
}

enum uint FLY_SECONDS = 40;
enum uint NOCLIP_SECONDS = 30;
enum float LEAST_FLY_FRACTION = 0.9f;
enum double FLY_CLIMB_SECONDS = 5;

void checkClose(ref Script world, const(char)* what, uint second) {
    UnloadedCount unloaded = world.unloadedWithin(CLOSE);
    world.check(unloaded.fresh + unloaded.dropped == 0, "%s, second %u: %u fresh and %u dropped chunks right around the body (%u generating, %u waiting for a building, %u nodes missing)", what, second, unloaded.fresh, unloaded.dropped, unloaded.generating, unloaded.awaitingBuilding, unloaded.missingNodes);
}

void liveFly(ref Script world) {
    world.live();
    world.look(degrees(AWAY_FROM_TREE_DEGREES), degrees(0));
    world.mode(MovementMode.fly);
    world.press(FLY_CLIMB_SECONDS, Key.up);
    foreach (second; 1 .. FLY_SECONDS + 1) {
        float before = world.traveled().value;
        world.press(1, Key.forward);
        float flown = world.traveled().value - before;
        world.check(flown >= LEAST_FLY_FRACTION * walk.FLY_SPEED, "flew %.3f in second %u, %s at altitude %.3f", flown, second, textFor(world.isLoaded(), "loaded", "not loaded"), world.altitude().value);
        checkClose(world, "flying", second);
    }
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isLoaded(), "landed where the world is loaded");
    world.mode(MovementMode.noclip);
    foreach (second; 1 .. NOCLIP_SECONDS + 1) {
        float before = world.traveled().value;
        world.press(1, Key.forward);
        world.check(world.traveled().value - before >= LEAST_FLY_FRACTION * walk.NOCLIP_SPEED, "noclip moved %.3f in second %u", world.traveled().value - before, second);
        checkClose(world, "noclip", second);
    }
    world.link(Topic.movement, Topic.world, "Flying, and then noclipping, the world keeps up: every second the body covers nearly its full speed, and the chunks right around it are never missing.", !world.isFailed, Measure.of("seconds flown", FLY_SECONDS), Measure.of("seconds noclipped", NOCLIP_SECONDS));
}

enum double MOST_ONSET_SECONDS = 30;
enum double ONSET_STEP_SECONDS = 0.5;
enum double SOBER_SECONDS = 20;
enum float SOBER_SIGNAL = 1e-4f;

void biologyDosedClimb(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.dose();
    double waited = 0;
    while (!world.isFailed && !world.game.reveal.revealed.has(materialNamed("base:mist-stone")) && waited < MOST_ONSET_SECONDS) {
        world.wait(ONSET_STEP_SECONDS);
        waited += ONSET_STEP_SECONDS;
    }
    world.link(Topic.body, Topic.perception, "A swallowed dose of the first starter compound raises the mist signal until the hidden mist blocks are revealed.", world.game.reveal.revealed.has(materialNamed("base:mist-stone")), Measure.of("seconds until revealed", waited), Measure.of("mist signal then", world.game.organism.signaling.signalOf(0).value));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.link(Topic.perception, Topic.movement, "Blocks that a dose reveals are solid: the body can climb a stair made of them.", !world.routeWaypoint(reached + 1).exists && world.altitude().value > HIDDEN_RISE, Measure.of("climbed to", world.altitude().value), Measure.of("stops reached", reached));
}

void biologySober(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(SOBER_SECONDS);
    foreach (signal; 0 .. 3) {
        float level = world.game.organism.signaling.signalOf(signal).value;
        world.claim(Topic.body, "With nothing in the body, its signals stay at rest.", level <= SOBER_SIGNAL && level >= -SOBER_SIGNAL, Measure.of("signal", signal), Measure.of("level", level));
    }
}

enum float HIDDEN_RISE = 1.5f;
enum string HIDDEN_STAIR = "stair hidden plain city one-way";
enum size_t INSIDE_STOP = 7;
enum float SINK_INTO_TREAD = 0.03f;

void hiddenClimb(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.perceive("base:mist-sight");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the foot of the revealed stair");
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints on the revealed stair", reached);
    world.link(Topic.perception, Topic.movement, "A stair of hidden blocks can be climbed while perception reveals them.", world.isOnGround() && world.altitude().value > HIDDEN_RISE, Measure.of("climbed to", world.altitude().value));
}

void hiddenUnrevealed(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    climb.follow(world, Maybe!size_t.init);
    bool stuck = world.takeFailure();
    world.check(stuck, "walked the whole route of a stair that is not revealed");
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are not revealed do not hold the body up.", world.altitude().value < HIDDEN_RISE, Measure.of("rose to", world.altitude().value));
}

void hiddenRevealInside(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.perceive("base:mist-sight");
    world.enterRoute(INSIDE_STOP);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on a revealed tread");
    world.perceive("plain");
    world.mode(MovementMode.noclip);
    world.press(SINK_INTO_TREAD / walk.NOCLIP_SPEED, Key.down);
    world.perceive("base:mist-sight");
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are revealed while the body is inside them stay passable.", !world.game.reveal.touchable.has(materialNamed("base:mist-stone")));
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isOnGround(), "did not land after falling out of the stair");
    world.link(Topic.perception, Topic.movement, "Revealed hidden blocks turn solid once the body is no longer inside them.", world.game.reveal.touchable.has(materialNamed("base:mist-stone")));
}

enum string FELT_PRESET = "base:heavy";
enum double FELT_WALK_SECONDS = 3;
enum float MOST_WALKED_FRACTION = 1.001f;

void perceptionBody(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.perceive(FELT_PRESET);
    CharacterConfig felt = world.game.character.effectiveFor(world.game.perception);
    world.check(felt.walkSpeed.value < walk.SPEED && felt.jumpHeight.value < IDEAL_RISE, "the preset should slow walking and lower the jump, but walks at %.4f and jumps %.4f", felt.walkSpeed.value, felt.jumpHeight.value);
    float standing = world.altitude().value;
    Jump jump = Jump(standing, 0);
    world.onStep(StepHook(&jumpHook, &jump));
    world.press(0.1, Key.up);
    world.wait(1.5);
    world.onStep(StepHook.init);
    float rise = jump.apex - standing;
    world.link(Topic.perception, Topic.movement, "Perception that lowers the jump height lowers the jump by as much.", rise >= LEAST_RISE_FRACTION * felt.jumpHeight.value && rise <= MOST_RISE_FRACTION * felt.jumpHeight.value, Measure.of("rose", rise), Measure.of("felt jump height", felt.jumpHeight.value), Measure.of("jump height without it", world.game.character.jumpHeight.value));
    walk.checkStanding(world, "after the heavy jump");
    float start = world.traveled().value;
    world.press(FELT_WALK_SECONDS, Key.forward);
    float walked = world.traveled().value - start;
    float free = felt.walkSpeed.value * FELT_WALK_SECONDS;
    world.link(Topic.perception, Topic.movement, "Perception that lowers the walk speed slows the walk by as much.", walked >= LEAST_WALKED_FRACTION * free && walked <= MOST_WALKED_FRACTION * free, Measure.of("walked", walked), Measure.of("felt walk speed times the time", free), Measure.of("walk speed without it", world.game.character.walkSpeed.value));
}

enum double TILT_DEGREES = 25;
enum double SLOPE_WALK_SECONDS = 8;
enum float LEAST_SLOPE_FRACTION = 0.8f;
enum float LEAST_CLIMB_FRACTION = 0.4f;

void slopeAcross(ref Script world) {
    walk.acrossSlope(world, TILT_DEGREES, 90, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
}

void slopeDownhill(ref Script world) {
    walk.acrossSlope(world, TILT_DEGREES, 180, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
}

void slopeUphill(ref Script world) {
    Across across = walk.acrossSlope(world, TILT_DEGREES, 0, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
    double ideal = across.walked * sin(TILT_DEGREES * RADIANS_PER_DEGREE);
    world.check(across.climbed >= LEAST_CLIMB_FRACTION * ideal, "climbed %.4f walking %.4f up a 25 degree slope", across.climbed, across.walked);
}

enum uint HOPS = 6;
enum double SECONDS_BETWEEN_HOPS = 0.544;
enum double JUMP_PRESS_SECONDS = 0.096;
enum double HOP_LANDING_SECONDS = 0.96;

void slopeHopping(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    foreach (heading; 0 .. 3) {
        world.hold(Key.forward);
        foreach (_; 0 .. HOPS) {
            world.wait(SECONDS_BETWEEN_HOPS);
            world.press(JUMP_PRESS_SECONDS, Key.up);
        }
        world.release(Key.forward);
        world.wait(HOP_LANDING_SECONDS);
        world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
    }
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.isOnGround(), "on ground at the end");
}

enum double STEEP_DEGREES = 40;

void slopeSteep(ref Script world) {
    walk.onSlope(world, STEEP_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    float start = world.altitude().value;
    walk.climbForward(world, SLOPE_WALK_SECONDS, world.timestep, ClimbGoal.timed, 0);
    world.wait(walk.LANDING_SECONDS);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.altitude().value > start, "climbed some of the slope");
    world.check(world.isOnGround(), "on ground at the end");
}

enum double TURN_DEGREES_PER_SECOND = 25;
enum double TURNING_SECONDS = 14.4;

void slopeTurning(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    world.turnRate(degrees(TURN_DEGREES_PER_SECOND) / ONE_SECOND, AngularSpeed(0));
    world.press(TURNING_SECONDS, Key.forward);
    world.turnRate(AngularSpeed(0), AngularSpeed(0));
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.isOnGround(), "on ground at the end");
}

enum uint SLOPE_WALL_BLOCKS = 3;
enum double SLOPE_APPROACH_SECONDS = 0.5;
enum float MOST_RISE_SPEED = 0.1f;

struct Pushing {
    Motion motion;
    float slowest;
}

void pushingHook(ref Script world, void* context) {
    Pushing* pushing = cast(Pushing*) context;
    pushing.slowest = lowerOf(pushing.slowest, world.horizontalSpeed().value);
    walk.observe(world, pushing.motion);
}

void slopeWall(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    foreach (heading; HEADINGS) {
        if (heading != 0) {
            world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
        }
        walk.buildWall(world, SLOPE_WALL_BLOCKS);
        world.wait(2);
        world.check(world.isOnGround(), "heading %d: back on the ground after building", heading);
        Pushing pushing = Pushing(walk.motionFrom(world), world.horizontalSpeed().value);
        world.onStep(StepHook(&walk.observeHook, &pushing.motion));
        world.hold(Key.forward);
        world.wait(SLOPE_APPROACH_SECONDS);
        world.onStep(StepHook(&pushingHook, &pushing));
        world.wait(WALL_PUSH_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.check(pushing.slowest <= CONTACT_SPEED_FRACTION * walk.SPEED, "heading %d: never slowed below %.4f, so the wall was not reached", heading, pushing.slowest);
        world.check(pushing.motion.rise <= MOST_RISE_SPEED, "heading %d: rose at %.4f against the wall", heading, pushing.motion.rise);
        walk.checkSpeedLimit(world, pushing.motion);
        world.check(world.isOnGround(), "heading %d: on ground against the wall", heading);
        world.press(walk.WALL_DISTANCE / walk.SPEED, Key.back);
    }
}

void climbing(string name, float minClimb, SpawnCheck spawnCheck)(ref Script world) {
    world.structure(name);
    if (spawnCheck == SpawnCheck.checked) {
        walk.spawn(world);
    }
    climb.route(world, minClimb);
}

void structureAxis(ref Script world) {
    world.structure("tower");
    world.mode(MovementMode.noclip);
    foreach (height; AXIS_HEIGHTS) {
        world.enterStructure(Length(height));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        world.check(world.targetMaterial().exists, "%.2f up the axis: no floor within reach below", height);
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
    world.claim(Topic.structures, "Up a tower's axis there is always a floor within reach below.", !world.isFailed, Measure.of("heights tried", AXIS_HEIGHTS.length));
}

enum float RISEN_BACKROOMS_ALTITUDE = 1.5f;

void checkBackroomsAround(ref Script world) {
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    world.look(degrees(0), degrees(-2 * walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material above = world.targetMaterial();
    const(char)[] floor = walk.nameOf(below);
    const(char)[] ceiling = walk.nameOf(above);
    world.check(walk.isOneOf(below, walk.BACKROOMS_FLOORS[]), "standing on %.*s instead of the backrooms' floor", cast(int) floor.length, floor.ptr);
    world.check(walk.isOneOf(above, walk.BACKROOMS_CEILINGS[]), "under %.*s instead of the backrooms' ceiling", cast(int) ceiling.length, ceiling.ptr);
}

void structureBackrooms(ref Script world) {
    world.structure("stair tower plain backrooms one-way");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.altitude().value < RISEN_BACKROOMS_ALTITUDE, "starting on the ground, %.3f up", world.altitude().value);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the backrooms");
    world.check(world.altitude().value > RISEN_BACKROOMS_ALTITUDE, "ended only %.3f above the ground", world.altitude().value);
    checkBackroomsAround(world);
    world.claim(Topic.structures, "Backrooms risen over the land are reached by the stair tower: a body that climbs it from the ground ends standing in the backrooms, well above the ground.", !world.isFailed, Measure.of("waypoints followed", reached), Measure.of("ended this far over the ground", world.altitude().value));
}

void structureBackroomsWorld(ref Script world) {
    world.structure("backrooms");
    walk.spawn(world);
    checkBackroomsAround(world);
    world.claim(Topic.structures, "The backrooms world starts the body standing in the backrooms.", !world.isFailed);
}

enum float CHAIN_LOWER_ALTITUDE = 1.5f;
enum float LEAST_MOVED = 0.5f;

void structureChain(ref Script world) {
    world.structure("chain");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the first city outside the connector's lower door");
    float start = world.altitude().value;
    world.check(start > CHAIN_LOWER_ALTITUDE, "starting only %.3f above the ground, not on the first city", start);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the city risen from the first");
    world.check(fabs(world.altitude().value - start) > LEAST_MOVED, "ended %.3f above the ground from %.3f, still by the first city", world.altitude().value, start);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world.targetMaterial());
    world.check(walk.isMaterial(world.targetMaterial(), "base:concrete"), "standing on %.*s instead of the connector's landing", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A city can rise from a risen city: a body walks from the first up the connector and ends standing on its concrete landing in the second.", !world.isFailed, Measure.of("started this far over the ground", start), Measure.of("ended this far over it", world.altitude().value), Measure.of("standing on", below));
}

enum size_t ENTRY_STOPS = 2;
enum size_t STOPS_PER_STORY = 7;
enum size_t ROUTE_STORIES = 2;
enum float CITY_LEAST_CLIMB = 0.25f;

void structureCity(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] spawned = walk.nameOf(world.targetMaterial());
    world.check(walk.isOneOf(world.targetMaterial(), walk.STREET_MATERIALS[]), "spawned on %.*s instead of the street", cast(int) spawned.length, spawned.ptr);
    world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float ground = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(reached == ENTRY_STOPS + ROUTE_STORIES * STOPS_PER_STORY, "reached %zu stops from the street up the stairs", reached);
    world.check(world.isOnGround(), "standing upstairs");
    world.check(world.altitude().value - ground >= CITY_LEAST_CLIMB, "climbed only %.3f", world.altitude().value - ground);
    world.claim(Topic.structures, "A city world starts the body on its street, and a building's stairs can be walked up two stories.", !world.isFailed, Measure.of("started on", spawned), Measure.of("stops walked", reached), Measure.of("climbed", world.altitude().value - ground));
}

enum double CROWN_WALK_SECONDS = 6;
enum float CROWN_LEAST_WALKED = 0.9f;

void structureCrown(ref Script world) {
    world.structure("crown");
    walk.spawn(world);
    float ground = world.altitude().value;
    float start = world.traveled().value;
    world.press(CROWN_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    float walked = world.traveled().value - start;
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    const(char)[] name = walk.nameOf(below);
    world.check(world.isOnGround(), "standing in the hall");
    world.check(walked >= CROWN_LEAST_WALKED * walk.SPEED * CROWN_WALK_SECONDS, "walked only %.3f toward the hall door", walked);
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "rose %.3f, not over the door's threshold", world.altitude().value - ground);
    world.check(walk.isOneOf(below, walk.TOWER_MATERIALS[]), "standing on %.*s instead of the hall floor", cast(int) name.length, name.ptr);
    world.claim(Topic.structures, "The crown's hall is walked into from where the body starts: over its threshold and onto its floor.", !world.isFailed, Measure.of("walked", walked), Measure.of("standing on", name));
}

enum float ENDLESS_FLIGHT = 5;
enum uint ENDLESS_SAMPLES = 10;

void structureEndless(ref Script world) {
    world.structure("city");
    world.mode(MovementMode.noclip);
    foreach (sample; 1 .. ENDLESS_SAMPLES + 1) {
        world.press(ENDLESS_FLIGHT / ENDLESS_SAMPLES / walk.NOCLIP_SPEED, Key.forward);
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        Maybe!Material below = world.targetMaterial();
        const(char)[] name = walk.nameOf(below);
        world.claim(Topic.structures, "Flying over the city there is always city below, and never bare ground.", below.exists && !walk.isMaterial(below, walk.GROUND), Measure.of("flown", sample * ENDLESS_FLIGHT / ENDLESS_SAMPLES), Measure.of("below", name));
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
}

enum size_t HUTS = 5;
enum size_t STOPS_PER_HUT = 14;
enum double HAMLET_WALK_SECONDS = 6;

void structureHamlet(ref Script world) {
    world.structure("hamlet");
    world.check(world.routeWaypoint(HUTS * STOPS_PER_HUT).exists, "every hut added its stair route");
    world.check(!world.routeWaypoint(HUTS * STOPS_PER_HUT + 1).exists, "and nothing else did");
    walk.spawn(world);
    float ground = world.altitude().value;
    world.press(HAMLET_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] name = walk.nameOf(world.targetMaterial());
    world.check(walk.isMaterial(world.targetMaterial(), "base:wood-planks"), "standing on %.*s instead of the first hut's floor", cast(int) name.length, name.ptr);
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "stepped over the hut's threshold");
    world.claim(Topic.structures, "A hamlet has a stair route for each of its huts and nothing else, and its first hut is walked into from the start.", !world.isFailed, Measure.of("huts", HUTS), Measure.of("standing on", name));
}

immutable string[3] PLATFORMS = ["base:wood-planks", "base:marble", "base:grey-brick"];

void structureLattice(ref Script world) {
    world.structure("lattice");
    walk.spawn(world);
    float standing = world.altitude().value;
    world.check(standing > 0, "standing at altitude %.4f, not below the plane gravity points away from", standing);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] name = walk.nameOf(world.targetMaterial());
    world.check(walk.isOneOf(world.targetMaterial(), PLATFORMS[]), "standing on %.*s instead of the root platform", cast(int) name.length, name.ptr);
    world.press(world.timestep.value, Key.up);
    world.step();
    world.check(!world.isOnGround(), "jumped off the platform");
    world.check(world.altitude().value > standing, "jumped to %.4f from %.4f, not away from the platform", world.altitude().value, standing);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isOnGround(), "landed back on the platform");
    world.check(fabs(world.altitude().value - standing) < walk.ALTITUDE_TOLERANCE, "landed at %.4f instead of %.4f", world.altitude().value, standing);
    world.claim(Topic.structures, "The lattice world starts the body on its root platform over the plane, and a jump from it lands back on it.", !world.isFailed, Measure.of("standing this far over the plane", standing), Measure.of("standing on", name));
}

void risen(string name, float risenAltitude, string landing, string what)(ref Script world) {
    world.structure(name);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the start of the route");
    world.check(world.altitude().value < risenAltitude, "starting on the ground, %.3f up", world.altitude().value);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing at the end of the route");
    world.claim(Topic.structures, "A connector's route leads on foot from the lower ground up onto the risen one.", world.altitude().value > risenAltitude, Measure.of("ended this high", world.altitude().value));
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world.targetMaterial());
    world.check(walk.isMaterial(world.targetMaterial(), landing), "standing on %.*s instead of %.*s", cast(int) below.length, below.ptr, cast(int) what.length, what.ptr);
}

enum float TRIP_LEAST_RISE = 1.5f;
enum float TRIP_HOME_TOLERANCE = 0.1f;
enum float MOST_PULL_PER_STEP = 0.15f;

struct PullWatch {
    Vec3!float last = ZERO_VECTOR;
    float largest = 0;
    float highest = 0;
    float weakest = float.infinity;
    uint steps;
}

enum float LEAST_FLIGHT_PULL = 0.2f;

void pullWatchHook(ref Script world, void* context) {
    PullWatch* watch = cast(PullWatch*) context;
    Vec3!float pull = world.game.characterState.pull;
    watch.weakest = lowerOf(watch.weakest, pull.magnitude);
    if (watch.steps > 0) {
        watch.largest = higherOf(watch.largest, pull.minus(watch.last).magnitude);
    }
    watch.last = pull;
    watch.highest = higherOf(watch.highest, world.altitude().value);
    watch.steps += 1;
}

void roundTrip(string name, Place far = Place.flatGround)(ref Script world) {
    world.structure(name);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the start of the round trip");
    float start = world.altitude().value;
    PullWatch watch;
    world.onStep(StepHook(&pullWatchHook, &watch));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing at the end of the round trip");
    world.check(watch.highest - start > TRIP_LEAST_RISE, "rose only %.3f on the way", watch.highest - start);
    world.check(fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE, "came back to altitude %.3f from %.3f", world.altitude().value, start);
    world.claim(Topic.gravity, "On the way up to a risen ground and back down, the pull of gravity changes gradually and never jumps.", watch.largest <= MOST_PULL_PER_STEP, Measure.of("largest change in one step", watch.largest), Measure.of("rose", watch.highest - start));
    static if (far != Place.flatGround) {
        bool went = reached > 0 && watch.highest - start > TRIP_LEAST_RISE;
        world.passage(Place.flatGround, far, Way.walked, went);
        world.passage(far, Place.flatGround, Way.walked, went && fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE);
    }
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world.targetMaterial());
    world.check(walk.isMaterial(world.targetMaterial(), "base:concrete"), "ended on %.*s instead of the lower landing", cast(int) below.length, below.ptr);
}

enum string STRAIGHT_SCENE = "stair straight wild wild round-trip";

void straightFlight(string scene)(ref Script world) {
    world.structure(scene);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "not standing outside the straight flight's lower door");
    Array!Position stops;
    foreach (ref stop; world.game.world.graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    size_t up = stops.length / 2;
    if (!world.isFailed) {
        float start = world.altitude().value;
        PullWatch watch;
        world.onStep(StepHook(&pullWatchHook, &watch));
        size_t climbed = climb.followPath(world, stops.slice()[0 .. up]);
        world.wait(walk.SETTLE_SECONDS);
        float risen = world.altitude().value - start;
        bool arrived = climbed == up && world.isOnGround() && walk.isMaterial(walk.lookBelow(world), "base:concrete");
        world.look(degrees(0), degrees(0));
        size_t returned = climb.followPath(world, stops.slice()[up .. $]);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.claim(Topic.structures, "A straight flight arches off the axis between two grounds, from the lower ground over a crest onto the risen one: walked from its lower door it ends on the doorstep at the top, and walked back it ends where it began.", arrived && risen > TRIP_LEAST_RISE && returned == stops.length - up && fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE, Measure.of("stops up", up), Measure.of("reached going up", climbed), Measure.of("rose", risen), Measure.of("reached coming back", returned));
        world.claim(Topic.gravity, "Through a straight flight the pull of gravity changes gradually, never jumps and never lets go.", watch.largest <= MOST_PULL_PER_STEP && watch.weakest >= LEAST_FLIGHT_PULL, Measure.of("largest change in one step", watch.largest), Measure.of("weakest pull", watch.weakest), Measure.of("rose", watch.highest - start));
    }
    stops.release();
}

struct PlannedReach {
    uint reached;
    uint asking;
    uint unknowing;
    uint rooted;
    float farthest = 0;
    float highest = 0;
    uint rise;

    void miss(ref Script world, uint slot, HorosphereId ground) {
        Graph* graph = &world.game.world.graph;
        bool known = false;
        foreach (near; graph.view.ensureHorospheresAt(slot)) {
            if (near.horosphere == ground) {
                known = true;
                farthest = higherOf(farthest, columnDistanceOf(near, Point!float.origin()));
                highest = higherOf(highest, near.plane.height);
            }
        }
        if (!known) {
            unknowing += 1;
            const(Horosphere)* risen = &graph.horospheres.horosphere(ground);
            Array!Face path = graph.view.pathBetween(risen.footNode, slot);
            HorosphereRef near = HorosphereRef(risen.plane.carriedAlong(path.slice()), risen.column.carriedAlong(path.slice()), ground);
            path.release();
            farthest = higherOf(farthest, columnDistanceOf(near, Point!float.origin()));
            highest = higherOf(highest, near.plane.height);
        }
        rise = graph.horospheres.horosphere(ground).edges;
    }
}

bool isPlanning(ref Script world, uint slot, TileKey wanted) {
    Graph* graph = &world.game.world.graph;
    bool asks = false;
    void collectAsked(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        asks = asks || key == wanted;
    }
    visitTilesAt!collectAsked(graph.view, *tileCallsOf(*graph), slot);
    return asks;
}

bool isBuiltRun(ref const Painted painted, uint run) {
    return painted.strokes.ptr[painted.strokeRuns.ptr[run].first].form == StrokeForm.built;
}

PlannedReach tileStrokeReach(ref Script world) {
    Graph* graph = &world.game.world.graph;
    PlannedReach found;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (ref reach; graph.structures.strokes.reachesAt(graph.idAt(slot))) {
            if (reach.owner.tile.exists && isBuiltRun(graph.structures.blueprint.paintedBy(reach.owner), reach.run)) {
                const(TileRecord)* record = &graph.structures.blueprint.tiles.ptr[reach.owner.tile.value];
                found.reached += 1;
                if (isPlanning(world, slot, TileKey(record.face, record.feature))) {
                    found.asking += 1;
                } else if (record.horosphere == ROOT) {
                    found.rooted += 1;
                } else {
                    found.miss(world, slot, record.horosphere);
                }
            }
        }
    }
    return found;
}

void straightReach(ref Script world) {
    world.structure(STRAIGHT_SCENE);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    claimPlanned(world, tileStrokeReach(world));
}

enum float STROKE_REACH_RADIUS = 4.5f;

void straightReachWorlds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    NearbyScratch scratch;
    foreach (node; scratch.collectAll(*graph, Position(graph.idAt(graph.anchorSlot), Position.origin().local), STROKE_REACH_RADIUS)) {
        (*graph).ensureStructureAt(node.slot);
    }
    scratch.release();
    claimPlanned(world, tileStrokeReach(world));
}

void claimPlanned(ref Script world, PlannedReach found) {
    world.claim(Topic.structures, "Every node a straight flight's strokes reach out of its column waits for the tile that draws them: whichever way such a node is come to, it plans that tile before it is built.", found.reached > 0 && found.asking == found.reached, Measure.of("nodes and tiles the strokes reach", found.reached), Measure.of("where the node plans that tile", found.asking), Measure.of("that do not know the ground", found.unknowing), Measure.of("of the root's tiles", found.rooted), Measure.of("farthest of the others from the foot line", found.farthest), Measure.of("highest over the ground", found.highest), Measure.of("edges the ground rose", found.rise));
}

enum float SKIN_REACH = 1.6f;
enum uint SKIN_VERTICES = 243;
immutable string[2] TOP_CAVE_FLOORS = ["base:ice-slush", "base:cave-grass"];

bool isTopCaveFloor(Material held) {
    uint index = 0;
    while (index < TOP_CAVE_FLOORS.length && held != materialNamed(TOP_CAVE_FLOORS[index])) {
        index += 1;
    }
    return index < TOP_CAVE_FLOORS.length;
}

enum float MOUTH_NEAR = 1.0f;
immutable string[2] MOUTH_MATERIALS = ["base:gravel", "base:limestone"];

bool isUnderMouth(ref Script world, Position floor) {
    foreach (name; MOUTH_MATERIALS) {
        Maybe!Position found = walk.nearestAround(world, floor, materialNamed(name));
        if (found.exists && apartOn(world, floor, found.value) < MOUTH_NEAR) {
            return true;
        }
    }
    return false;
}

SiteFrame lowestGroundNear(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = graph.view.moveToLevel(rootSite(graph.anchorSlot), 0);
    size_t count = 1;
    size_t next = 0;
    Array!ulong seen;
    SiteFrame lowest = sites[0];
    float least = float.infinity;
    while (seen.length < wanted && next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        ulong hash = graph.view.ensureSiteHash(site, SitePart.vertex);
        size_t index = 0;
        while (index < seen.length && seen.ptr[index] != hash) {
            index += 1;
        }
        if (index == seen.length) {
            seen.append(hash);
            float relief = graph.view.ensureReliefAt(site, ROOT);
            if (relief < least) {
                least = relief;
                lowest = site;
            }
            if (count + 3 <= sites.length) {
                SiteFrame ahead = forwarded(site, 1);
                sites[count] = ahead;
                sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
                sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
                count += 3;
            }
        }
    }
    seen.release();
    return lowest;
}

struct OpenFloors {
    uint floors;
    uint mouthed;
    Array!Position open;

    void release() {
        open.release();
    }
}

OpenFloors exposedUnder(ref Script world, SiteFrame valley) {
    world.game.generateWithin(walk.columnPosition(world, valley, 0, 0, 0), Length(SKIN_REACH));
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    OpenFloors found;
    Array!Position exposed;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && graph.nodeAt(slot.slot).hasState && !graph.chunks.at(slot).voxels.isUniform()) {
            foreach (cell; 0 .. dimension * dimension * dimension) {
                if (isTopCaveFloor(graph.chunks.at(slot).voxels.at(cell))) {
                    CaveCell at = CaveCell(slot, Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
                    Maybe!CaveCell above = (*graph).overOf(at);
                    if (above.exists && (*graph).isOpenCell(above.value)) {
                        found.floors += 1;
                        if (!(*graph).isRoofed(above.value)) {
                            exposed.append((*graph).cellFloor(at));
                        }
                    }
                }
            }
        }
    }
    foreach (floor; exposed.slice()) {
        if (isUnderMouth(world, floor)) {
            found.mouthed += 1;
        } else {
            found.open.append(floor);
        }
    }
    exposed.release();
    return found;
}

void cavesSkin(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    SiteFrame valley = lowestGroundNear(world, SKIN_VERTICES);
    OpenFloors found = exposedUnder(world, valley);
    world.claim(Topic.structures, "Caves keep their roof under the ground: around the lowest ground near the default world's start, no floor of the upper caves lies open to the sky except under the mouth of an entrance.", found.floors > 0 && found.open.length == 0, Measure.of("relief of that ground", world.game.world.graph.view.ensureReliefAt(valley, ROOT)), Measure.of("cave floors with air over them", found.floors), Measure.of("open under a mouth", found.mouthed), Measure.of("open elsewhere", found.open.length));
    found.release();
}

void structureRoad(ref Script world) {
    world.structure("road");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the road after %zu waypoints", reached);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world.targetMaterial());
    world.check(walk.isOneOf(world.targetMaterial(), walk.STREET_MATERIALS[]), "standing on %.*s instead of the road", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A road can be walked to its end along its route, standing on its paving.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("standing on", below));
}

enum double TOWER_WALK_SECONDS = 20;
enum float TOWER_MOST_WALKED_FRACTION = 0.8f;

void highestHook(ref Script world, void* context) {
    float* highest = cast(float*) context;
    *highest = higherOf(*highest, world.altitude().value);
}

void structureTower(ref Script world) {
    world.structure("tower");
    walk.spawn(world);
    float start = world.traveled().value;
    float ground = world.altitude().value;
    float highest = ground;
    world.onStep(StepHook(&highestHook, &highest));
    world.press(TOWER_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    float walked = world.traveled().value - start;
    float free = walk.SPEED * TOWER_WALK_SECONDS;
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    const(char)[] name = walk.nameOf(below);
    world.check(world.isOnGround(), "standing inside the tower");
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "rose %.3f, not onto the ground floor through the door", world.altitude().value - ground);
    world.check(highest - ground < walk.MOST_BLOCK_EDGE, "climbed %.3f, more than the door's threshold", highest - ground);
    world.check(walked < TOWER_MOST_WALKED_FRACTION * free, "walked %.3f of %.3f without reaching the far wall", walked, free);
    world.check(walk.isOneOf(below, walk.TOWER_MATERIALS[]), "standing on %.*s instead of the ground floor", cast(int) name.length, name.ptr);
    world.claim(Topic.structures, "A tower's door is walked through onto its ground floor, over a threshold no higher than a block, and its far wall stops the walk.", !world.isFailed, Measure.of("walked", walked), Measure.of("highest over the ground", highest - ground), Measure.of("standing on", name));
}

enum size_t TRAIL_STOPS = 12;
enum float MOST_STRAIGHTNESS = 0.8f;

size_t stopCount(ref Script world) {
    size_t count = 0;
    while (world.routeWaypoint(count + 1).exists) {
        count += 1;
    }
    return count;
}

void structureTrail(ref Script world) {
    world.structure("trail");
    size_t built = stopCount(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float start = world.traveled().value;
    size_t reached = climb.follow(world, Maybe!size_t.of(TRAIL_STOPS));
    world.wait(walk.SETTLE_SECONDS);
    world.check(reached == TRAIL_STOPS, "walked %zu of %zu trail stops", reached, TRAIL_STOPS);
    world.check(stopCount(world) > built, "the trail did not grow past its first %zu stops as the world grew", built);
    float back = world.needWaypoint(1).horizontal.value;
    float walked = world.traveled().value - start;
    world.check(back < MOST_STRAIGHTNESS * walked, "the trail ran straight: %.3f back to its start after walking %.3f", back, walked);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world.targetMaterial());
    world.check(walk.isMaterial(world.targetMaterial(), "base:gravel"), "standing on %.*s instead of the trail", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A trail grows as it is walked, winds rather than running straight, and is gravel underfoot.", !world.isFailed, Measure.of("stops walked", reached), Measure.of("stops built at first", built), Measure.of("now", stopCount(world)), Measure.of("back to its start", back), Measure.of("walked", walked));
}

enum float TOP_ALTITUDE = 3.2f;
enum float TRUNK_CLIMB = 0.1f;
enum float NUDGE = 0.01f;
enum uint MOST_NUDGES = 200;

immutable string[2] TREE_MATERIALS = ["base:oak-wood", "base:oak-leaves"];

void approachBark(ref Script world) {
    uint nudges = 0;
    while (!world.isFailed && !walk.isOneOf(world.targetMaterial(), TREE_MATERIALS[]) && nudges < MOST_NUDGES) {
        world.press(NUDGE / walk.NOCLIP_SPEED, Key.forward);
        nudges += 1;
    }
    const(char)[] facing = walk.nameOf(world.targetMaterial());
    world.check(walk.isOneOf(world.targetMaterial(), TREE_MATERIALS[]), "no tree ahead at altitude %.3f, facing %.*s", world.altitude().value, cast(int) facing.length, facing.ptr);
}

immutable float[6] ENDLESS_SPOTS = [2.1f, 5.3f, 9.7f, 14.2f, 20.4f, 40.0f];
enum float LIBRARY_LEAST_DESCENT = 20.0f;
enum double MOST_FLOOR_TILT = 3;
enum double LIBRARY_LOAD_SECONDS = 3;
enum float LIBRARY_FLIGHT_DEPTH = 30.0f;
enum float LIBRARY_FLIGHT_LEG = 0.5f;
enum float LIBRARY_MOST_FALL = 0.5f;
enum double LIBRARY_FREE_SECONDS = 0.1;
enum float LIBRARY_NUDGE = 0.03f;
enum uint LIBRARY_MOST_NUDGES = 10;

enum uint ALWAYS_TRUNK = 2;

void structureArborTop(ref Script world) {
    world.structure("arbor");
    world.mode(MovementMode.noclip);
    uint present = 0;
    bool ended = false;
    bool returned = false;
    foreach (height; ENDLESS_SPOTS) {
        world.enterStructure(Length(height));
        world.step();
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool tree = walk.isOneOf(world.targetMaterial(), TREE_MATERIALS[]);
        if (tree && ended) {
            returned = true;
        } else if (tree) {
            present += 1;
        } else {
            ended = true;
        }
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
    world.claim(Topic.structures, "The arbor's tree either goes on without end or ends: looking down the line of its trunk from heights up to forty units, there is trunk or leaves at every height below where it ends and none above.", present >= ALWAYS_TRUNK && !returned, Measure.of("heights tried", ENDLESS_SPOTS.length), Measure.of("heights with trunk or leaves", present), Measure.of("ends", ended));
}

void walkDownShaft(ref Script world) {
    world.check(world.isOnGround(), "standing at the top of the shaft's stair");
    float start = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    double tilt = world.floorTilt().value / RADIANS_PER_DEGREE;
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the shaft after %zu waypoints", reached);
    world.check(start - world.altitude().value >= LIBRARY_LEAST_DESCENT, "went down only %.3f", start - world.altitude().value);
    world.check(tilt <= MOST_FLOOR_TILT, "standing still, the floor tilts %.1f degrees against gravity at altitude %.2f", tilt, world.altitude().value);
    world.claim(Topic.structures, "A library's shaft is walked down its stair to the end of its route, more than twenty units down, onto a floor that lies level with gravity.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("went down", start - world.altitude().value), Measure.of("floor tilt in degrees", tilt));
}

void structureLibraryFlight(ref Script world) {
    world.structure("library");
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    world.mode(MovementMode.noclip);
    float start = world.altitude().value;
    while (!world.isFailed && start - world.altitude().value < LIBRARY_FLIGHT_DEPTH) {
        world.press(LIBRARY_FLIGHT_LEG / walk.NOCLIP_SPEED, Key.down);
        Maybe!Material below = walk.lookBelow(world);
        world.check(below.exists, "flying down the stair's ring, no floor below after %.1f down", start - world.altitude().value);
    }
    world.claim(Topic.structures, "Flying down a library's stair well, there is always a floor below.", !world.isFailed, Measure.of("flown down", start - world.altitude().value));
}

void structureLibrary(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    walkDownShaft(world);
}

void structureLibraryLive(ref Script world) {
    world.structure("library");
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    walkDownShaft(world);
}

void structureLibraryEndless(ref Script world) {
    world.structure("library");
    world.mode(MovementMode.noclip);
    foreach (depth; ENDLESS_SPOTS) {
        world.enterStructure(Length(-depth));
        world.step();
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(below);
        world.check(walk.isMaterial(below, "base:glass"), "no glass floor over the well %.1f down, facing %.*s", depth, cast(int) name.length, name.ptr);
    }
    world.claim(Topic.structures, "A library goes on without end below: at every depth tried, down to forty units, a glass floor lies over its well.", !world.isFailed, Measure.of("depths tried", ENDLESS_SPOTS.length));
}

enum uint LIBRARY_GROUND = tagNamed("library:library");
enum uint LIBRARY_WELL = tagNamed("library:stacks");
enum int COPY_ROOM_MOST_EDGES = 12;
enum int COPY_ROOM_LEAST_EDGES = 2;
enum int DESK_CELL = -1;
enum int EDITOR_CELL = -4;
enum string COPY_DESK = "game:collating-desk";
enum string THREAD = "library:thread";
enum string WELL_NOTICE = "library:stacks-notice";
enum string WELL_NOTICE_INSIGHT = "library:the-copy-room";
immutable Cell2[4] MOUTH_CELLS = [Cell2(6, 6), Cell2(-7, 6), Cell2(6, -7), Cell2(-7, -7)];
enum uint LIBRARY_CENSUS = 243;
enum float WELL_STOP_RADIUS = 7;
enum uint COLUMN_SYMMETRIES = 8;
enum int WELL_TREADS_READ = 6;
enum uint LEAST_VERTICES_TO_A_WELL = 30;
enum uint COLLATE_BLANKS = 9;
enum double COLLATE_RECORD_SECONDS = 0.5;
enum double DESK_PITCH_STEP = 2;
enum uint MOST_DESK_PITCHES = 40;
enum string COLLATE_LAW = "A spool collated at the desk at the end of the library loses nothing: the copy keeps the weight, the placed blocks, the walk and the count of earlier copies of the spool it was read from, for three blank spools.";

struct Cell2 {
    int x;
    int y;
}

struct CopyWell {
    walk.RisenGround library;
    SiteFrame up;
}

Maybe!CopyWell ensureCopyWell(ref Script world) {
    Maybe!(walk.RisenGround) library = walk.ensureRisen(world, LIBRARY_GROUND);
    Maybe!CopyWell found;
    if (library.exists) {
        Maybe!SiteFrame well = walk.ensureRisingFrom(world, library.value.foot, library.value.ground, KindTag.of(LIBRARY_WELL));
        world.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            found = Maybe!CopyWell.of(CopyWell(library.value, world.game.world.graph.view.turnSite(well.value, Turn.pitchUp)));
        }
    }
    return found;
}

bool isHeldAt(ref Script world, SiteFrame segment, int x, int y, int z, string material) {
    Position at = walk.cellPosition(world, segment, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value == materialNamed(material);
}

Maybe!int copyRoomUnder(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    int edges = 1;
    while (edges <= COPY_ROOM_MOST_EDGES && !isHeldAt(world, graph.view.moveToLevel(forwarded(up, -edges), 0), DESK_CELL, DESK_CELL, 1, COPY_DESK)) {
        edges += 1;
    }
    if (edges <= COPY_ROOM_MOST_EDGES) {
        return Maybe!int.of(edges);
    } else {
        return Maybe!int.init;
    }
}

uint wellsAmong(ref Script world, walk.RisenGround library, uint wanted, ref uint asked) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = library.foot;
    size_t count = 1;
    size_t next = 0;
    Array!ulong seen;
    uint wells = 0;
    while (asked < wanted && next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        ulong hash = graph.view.ensureSiteHash(site, SitePart.vertex);
        size_t index = 0;
        while (index < seen.length && seen.ptr[index] != hash) {
            index += 1;
        }
        if (index == seen.length) {
            seen.append(hash);
            asked += 1;
            if (graph.view.ensureRisingTag(siteOf(site), library.ground) == KindTag.of(LIBRARY_WELL)) {
                wells += 1;
            }
            if (count + 3 <= sites.length) {
                SiteFrame ahead = forwarded(site, 1);
                sites[count] = ahead;
                sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
                sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
                count += 3;
            }
        }
    }
    seen.release();
    return wells;
}

Offset2 onColumn(uint symmetry, float x, float y) {
    float across = x;
    float along = y;
    if ((symmetry & 1) != 0) {
        across = y;
        along = x;
    }
    if ((symmetry & 2) != 0) {
        across = -across;
    }
    if ((symmetry & 4) != 0) {
        along = -along;
    }
    return Offset2(across, along);
}

struct Offset2 {
    float x;
    float y;
}

Offset2 wellStop(uint symmetry, int tread, int cells) {
    float angle = cast(float)(((cells - tread % cells) % cells + 0.5) * 2 * PI / cells);
    return onColumn(symmetry, WELL_STOP_RADIUS * cosf(angle), WELL_STOP_RADIUS * sinf(angle));
}

bool isWoundBy(ref Script world, SiteFrame under, uint symmetry, int cells) {
    int tread = 1;
    bool wound = true;
    while (wound && tread <= WELL_TREADS_READ) {
        Offset2 at = wellStop(symmetry, tread, cells);
        int x = cast(int) floor(at.x);
        int y = cast(int) floor(at.y);
        wound = isHeldAt(world, under, x, y, cells - tread, "base:marble") && walk.generatedAt(world, walk.cellPosition(world, under, x, y, cells - tread + 1)) == Maybe!Material.of(Material.none);
        tread += 1;
    }
    return wound;
}

void walkDownWell(ref Script world, CopyWell well, int depth) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame under = graph.view.moveToLevel(forwarded(well.up, -1), 0);
    uint symmetry = 0;
    while (symmetry < COLUMN_SYMMETRIES && !isWoundBy(world, under, symmetry, cells)) {
        symmetry += 1;
    }
    world.check(symmetry < COLUMN_SYMMETRIES, "the stair under the well's mouth does not wind as a library stair does, read any way round");
    Array!Position stops;
    foreach (tread; 0 .. depth * cells + 1) {
        int segment = -((tread + cells - 1) / cells);
        Offset2 at = wellStop(symmetry, tread, cells);
        SiteFrame frame = graph.view.moveToLevel(forwarded(well.up, segment), 0);
        stops.append(walk.columnPosition(world, frame, at.x, at.y, 1 - tread - segment * cells));
    }
    world.mode(MovementMode.walk);
    world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.character.skin);
    float start = graph.view.ensureHorosphereHeight(well.library.ground, world.game.characterState.position);
    size_t reached = climb.followStops(world, stops.slice()[1 .. $]) + 1;
    world.wait(walk.SETTLE_SECONDS);
    float descended = (start - graph.view.ensureHorosphereHeight(well.library.ground, world.game.characterState.position)) / graph.view.edgeOf();
    Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, materialNamed(COPY_DESK));
    world.claim(Topic.structures, "In the default world a walker goes down a library's well on foot, out under the rock, to the collating desk.", reached == stops.length && world.isOnGround() && desk.exists && descended > COPY_ROOM_LEAST_EDGES, Measure.of("stops reached", reached), Measure.of("edges descended", descended));
    stops.release();
}

void libraryCopyRoom(ref Script world) {
    world.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(world);
    Maybe!int depth;
    if (!world.isFailed) {
        depth = copyRoomUnder(world, well.value.up);
        world.check(depth.exists, "no collating desk stands under a library's well within %d edges", COPY_ROOM_MOST_EDGES);
    }
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
        float edge = graph.view.edgeOf();
        float below = -graph.view.ensureHorosphereHeight(well.value.library.ground, walk.cellPosition(world, room, DESK_CELL, DESK_CELL, 1)) / edge;
        float crust = graph.view.ensureUndersideAt(well.value.library.ground, walk.ensureVertex(*graph, well.value.up)) / edge;
        bool editor = isHeldAt(world, room, EDITOR_CELL, DESK_CELL, 1, "game:spool-editor");
        bool floored = walk.generatedAt(world, walk.cellPosition(world, room, DESK_CELL, DESK_CELL, 0)) != Maybe!Material.of(Material.none);
        world.claim(Topic.structures, "A well sunk from a library ground in the default world ends under the library's rock, in a copy room where a collating desk stands on a floor beside a spool editor.", below > crust && editor && floored, Measure.of("edges under the library ground", below), Measure.of("edges of rock under it", crust));
        walkDownWell(world, well.value, depth.value);
        SiteFrame mouth = graph.view.moveToLevel(well.value.up, 0);
        uint posts = 0;
        foreach (post; MOUTH_CELLS) {
            if (isHeldAt(world, mouth, post.x, post.y, 1, WELL_NOTICE) && isHeldAt(world, mouth, post.x, post.y, 2, "library:room-sign") && isHeldAt(world, mouth, post.x, post.y, 3, "library:copy-sign")) {
                posts += 1;
            }
        }
        world.claim(Topic.navigation, "At the mouth of a well that ends in a copy room, four posts on the library floor read COPY over ROOM, each over a notice.", posts == MOUTH_CELLS.length, Measure.of("posts standing", posts));
        Position at = walk.cellPosition(world, mouth, MOUTH_CELLS[0].x, MOUTH_CELLS[0].y, 1);
        Maybe!BlockSpot notice = spotAt(world.game, at);
        uint wanted = insightNamed(WELL_NOTICE_INSIGHT).id;
        bool unknown = !world.game.noticed.has(wanted);
        bool read = notice.exists && world.game.read(materialNamed(WELL_NOTICE), notice.value.chunk, notice.value.cell);
        world.link(Topic.navigation, Topic.learning, "Reading the notice at a well's mouth puts into the journal that the stair ends at the copy room, the end of the library.", unknown && read && world.game.noticed.has(wanted), Measure.of("insight", WELL_NOTICE_INSIGHT));
        Maybe!Position thread = walk.nearestAround(world, walk.ensureVertex(*graph, mouth), materialNamed(THREAD));
        world.claim(Topic.navigation, "A red thread is laid in the floor of the library beside a well.", thread.exists, Measure.of("searched this far from the well", walk.SEARCH_REACH));
        uint asked = 0;
        uint wells = wellsAmong(world, well.value.library, LIBRARY_CENSUS, asked);
        world.claim(Topic.navigation, "Wells down to the copy room are common on a library ground of the default world: among the vertices nearest where its stair arrives, more than one in thirty has one.", wells * LEAST_VERTICES_TO_A_WELL > asked, Measure.of("vertices asked", asked), Measure.of("wells", wells));
    }
}

uint slotOfTape(ref Script world, uint tape) {
    uint slot = 0;
    while (slot < SLOT_COUNT && world.game.inventory.slots[slot].tape != MaybeIndex!uint.of(tape)) {
        slot += 1;
    }
    world.check(slot < HOTBAR_SLOTS, "the spool holding tape %u is not in the hotbar", tape);
    return slot;
}

bool isSameRecording(ref const Tape a, ref const Tape b) {
    return a.copies == b.copies && a.weight == b.weight && a.body == b.body && a.frames.slice() == b.frames.slice();
}

void faceDesk(ref Script world, Position desk) {
    world.look(climb.waypointTo(world, desk).yaw, degrees(0));
    world.step();
    Material wanted = materialNamed(COPY_DESK);
    uint pitched = 0;
    while (pitched < MOST_DESK_PITCHES && world.targetMaterial() != Maybe!Material.of(wanted)) {
        world.look(degrees(0), degrees(DESK_PITCH_STEP));
        world.step();
        pitched += 1;
    }
    const(char)[] facing = walk.nameOf(world.targetMaterial());
    world.check(pitched < MOST_DESK_PITCHES, "could not aim at the desk from where the stair ends, facing %.*s", cast(int) facing.length, facing.ptr);
}

void libraryCollate(ref Script world) {
    world.structure("copyroom");
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(spoolItem, COLLATING_DRAFTS);
    toggleRecording(world.game);
    world.press(COLLATE_RECORD_SECONDS, Key.forward);
    toggleRecording(world.game);
    world.check(world.game.tapes.length == 1 && world.game.tapes.ptr[0].frames.length > 0 && world.game.tapes.ptr[0].weight.exists, "winding a spool at the top of the well wrote %zu tapes", world.game.tapes.length);
    if (!world.isFailed) {
        world.game.tapes.ptr[0].frames.ptr[0].placed = named("base:wood-planks");
        world.enterRoute();
        world.wait(walk.SETTLE_SECONDS);
        float start = world.altitude().value;
        size_t reached = climb.follow(world, Maybe!size_t.init);
        world.wait(walk.SETTLE_SECONDS);
        float descended = (start - world.altitude().value) / world.game.world.graph.view.edgeOf();
        Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, materialNamed(COPY_DESK));
        world.claim(Topic.structures, "The end of the library can be reached on foot: from the library floor the stair goes down its well and out under the rock to the collating desk.", !world.routeWaypoint(reached + 1).exists && world.isOnGround() && desk.exists && descended > COPY_ROOM_LEAST_EDGES, Measure.of("stops reached", reached), Measure.of("edges descended", descended));
        if (!world.isFailed) {
            faceDesk(world, desk.value);
        }
    }
    if (!world.isFailed) {
        uint written = slotOfTape(world, 0);
        world.material(written + 1);
        uint short_ = world.game.inventory.countOfKind(Stack(spoolItem, 1));
        world.interact();
        world.claim(Topic.clones, "The collating desk does nothing for fewer than three blank spools, and takes none of them.", short_ < COLLATING_DRAFTS && world.game.tapes.length == 1 && world.game.inventory.countOfKind(Stack(spoolItem, 1)) == short_ && world.game.screen == Screen.none, Measure.of("blank spools held", short_));
        world.game.inventory.gain(Stack(spoolItem, COLLATE_BLANKS - short_));
        world.material(slotOfTape(world, 0) + 1);
        world.interact();
        bool whole = world.game.tapes.length == 2 && isSameRecording(world.game.tapes.ptr[0], world.game.tapes.ptr[1]);
        uint left = world.game.inventory.countOfKind(Stack(spoolItem, 1));
        world.material(slotOfTape(world, 0) + 1);
        bool worn = copySpool(world.game) && world.game.tapes.length == 3 && !world.game.tapes.ptr[2].weight.exists;
        uint before = world.game.inventory.countOfKind(Stack(spoolItem, 1));
        if (!world.isFailed && worn) {
            world.material(slotOfTape(world, 2) + 1);
            world.interact();
        }
        bool wornKept = world.game.tapes.length == 4 && isSameRecording(world.game.tapes.ptr[2], world.game.tapes.ptr[3]);
        uint after = world.game.inventory.countOfKind(Stack(spoolItem, 1));
        bool planks = whole && world.game.tapes.ptr[1].frames.ptr[0].placed == named("base:wood-planks") && world.game.tapes.ptr[1].weight.exists;
        world.link(Topic.structures, Topic.clones, COLLATE_LAW, whole && planks && worn && wornKept && left == COLLATE_BLANKS - COLLATING_DRAFTS && before - after == COLLATING_DRAFTS, Measure.of("blank spools a collated copy took", COLLATE_BLANKS - left), Measure.of("frames kept", world.game.tapes.ptr[0].frames.length), Measure.of("earlier copies on the worn spool and on its collated copy", world.game.tapes.ptr[world.game.tapes.length - 1].copies));
    }
}

void structureLibraryNoHole(ref Script world) {
    world.structure("library");
    foreach (depth; ENDLESS_SPOTS) {
        world.mode(MovementMode.noclip);
        world.enterStructure(Length(-depth));
        float dropped = world.altitude().value;
        uint nudges = 0;
        world.mode(MovementMode.walk);
        world.wait(LIBRARY_FREE_SECONDS);
        while (!world.isFailed && world.altitude().value == dropped && nudges < LIBRARY_MOST_NUDGES) {
            world.mode(MovementMode.noclip);
            world.press(LIBRARY_NUDGE / walk.NOCLIP_SPEED, Key.up);
            dropped = world.altitude().value;
            world.mode(MovementMode.walk);
            world.wait(LIBRARY_FREE_SECONDS);
            nudges += 1;
        }
        world.check(world.altitude().value != dropped, "stuck in solid %.1f down after %u nudges", depth, nudges);
        world.wait(walk.LANDING_SECONDS);
        world.check(world.isOnGround(), "still falling down the well after %.1f from %.1f down", cast(double)(dropped - world.altitude().value), depth);
        world.check(dropped - world.altitude().value < LIBRARY_MOST_FALL, "fell %.2f down the well from %.1f down", cast(double)(dropped - world.altitude().value), depth);
    }
    world.claim(Topic.structures, "A library's well has no hole: let go in it at any depth tried, a body lands on a floor before it has fallen half a unit.", !world.isFailed, Measure.of("depths tried", ENDLESS_SPOTS.length), Measure.of("most fall allowed", LIBRARY_MOST_FALL));
}

enum float PRESS_LIFT = 0.06f;
enum uint STATION_RINGS = 3;
enum string STUDY_PRESS = "pharmacology:press";
enum string PRESSED_LEAVES = "base:oak-leaves";

void structureLibraryPress(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Material press = materialNamed(STUDY_PRESS);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, press, STATION_RINGS);
    world.check(found.exists, "no press stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.game.inventory = Inventory.init;
        Stack leaves = Stack.ofLiving(named(PRESSED_LEAVES), 1, Lineage([41, 42, 43, 44]), GROUND_BRED);
        world.game.inventory.slots[0] = leaves;
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world.targetMaterial());
        world.check(walk.isMaterial(world.targetMaterial(), STUDY_PRESS), "above the press found %.2f from the entrance, looking down at %.*s", away, cast(int) facing.length, facing.ptr);
        world.check(world.interact() && world.game.screen == Screen.station && stations()[world.game.workstation.id].block == press, "using the press in the study did not open it");
        bool queued = world.game.pressLiving(0);
        world.wait(syntheses()[synthesisNamed(PRESS_EXTRACT).id].time.value + MINING_SLACK_SECONDS);
        world.link(Topic.structures, Topic.chemistry, "A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.", queued && world.game.crafts.length == 0 && world.game.compounds.length == 1 && world.game.compounds.ptr[0].raw == extractOf(PRESS_EXTRACT), Measure.of("press found this far from the entrance", away), Measure.of("compounds held after pressing", world.game.compounds.length), Measure.of("extract expected", extractOf(PRESS_EXTRACT)));
    }
}

enum string HALL_BENCH = "pharmacology:bench";

void structureLibraryBench(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, materialNamed(HALL_BENCH), STATION_RINGS);
    world.check(found.exists, "no bench stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world.targetMaterial());
        bool opened = walk.isMaterial(world.targetMaterial(), HALL_BENCH) && world.interact();
        world.link(Topic.structures, Topic.plants, "A bench that stands at a table in one of the library's reading halls opens where it stands.", opened && world.game.screen == Screen.machine && world.game.machineScreen == benchScreen, Measure.of("bench found this far from the entrance", away), Measure.of("looking down at", facing));
    }
}

enum uint STAFF_RINGS = 6;
enum float STAFF_ROOM_WIDTH = 0.55f;
enum string STAFF_WORKBENCH = "game:workbench";
enum string STAFF_LOCKER = "base:steel";

void structureLibraryStaff(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, materialNamed(STAFF_WORKBENCH), STAFF_RINGS);
    world.check(found.exists, "no workbench stands within %u hops of the library's entrance", STAFF_RINGS);
    if (!world.isFailed) {
        Maybe!Position locker = walk.ensureNearest(world, found.value, materialNamed(STAFF_LOCKER), 0);
        float beside = float.infinity;
        if (locker.exists) {
            beside = apartOn(world, found.value, locker.value);
        }
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world.targetMaterial());
        bool opened = walk.isMaterial(world.targetMaterial(), STAFF_WORKBENCH) && world.interact();
        world.link(Topic.structures, Topic.crafting, "A workbench that stands in one of the library's staff rooms opens where it stands, and steel lockers stand within the room's width of it.", opened && world.game.screen == Screen.station && world.game.workstation == stationNamed(WORKBENCH_STATION) && beside < STAFF_ROOM_WIDTH, Measure.of("looking down at", facing), Measure.of("nearest steel to the workbench", beside), Measure.of("a room's width", STAFF_ROOM_WIDTH));
    }
}

enum string INLAY_RIG = "inlay";
enum uint INLAY_RINGS = 2;
enum float INLAY_REACH = 0.35f;
enum uint INLAY_CELLS = 4 * 4 * 3;

struct Inlaid {
    Material wanted;
    Vec3!float up;
    uint cells;
    float highest = -float.infinity;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z)) == wanted) {
                            cells += 1;
                            highest = higherOf(highest, frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).center().dot(up));
                        }
                    }
                }
            }
        }
    }
}

enum string INLAID_STONE = "base:limestone";

void structureInlay(ref Script world) {
    world.structure(INLAY_RIG);
    walk.spawn(world);
    Material stone = materialNamed(INLAID_STONE);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, stone, INLAY_RINGS);
    world.check(found.exists, "no inlaid stone lies within %u hops of where the rig starts", INLAY_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        world.game.generateWithin(world.game.characterState.position, Length(INLAY_REACH));
        Inlaid inlaid = Inlaid(stone, world.game.characterState.up);
        visitCells(world.game.world.graph, world.game.characterState.position, Length(INLAY_REACH), inlaid);
        float top = world.altitude().value + inlaid.highest;
        world.claim(Topic.structures, "A structure can paint only into what is solid: of a box that straddles flat ground, the cells under the ground take the material and the cells above it stay open.", inlaid.cells == INLAY_CELLS && top < 0, Measure.of("cells that took the material", inlaid.cells), Measure.of("cells of the box under the ground", INLAY_CELLS), Measure.of("highest of them above the ground", top));
    }
}

enum string EVERY_PORT_RIG = "everyport";
enum float EDGE_TOLERANCE = 0.01f;

void structurePortRule(ref Script world) {
    world.structure(EVERY_PORT_RIG);
    walk.spawn(world);
    Maybe!Position port = walk.ensurePort(world);
    bool started = walk.probeStartPort(world);
    world.check(port.exists, "found no port near where the rig starts");
    if (!world.isFailed) {
        float away = apartOn(world, walk.ensureStartVertex(world), port.value);
        float edge = world.game.world.graph.view.edgeOf();
        world.claim(Topic.structures, "A ground's own rule decides where its ports are: under a rule that takes every vertex, the vertex next to the world's start is a port, and the start itself never is.", !started && fabs(away - edge) < EDGE_TOLERANCE, Measure.of("nearest port from the start", away), Measure.of("one edge", edge));
    }
}

enum string PORT_FRAME = "base:steel";
enum float PIT_WIDTH = 0.36f;

void structureCityPort(ref Script world) {
    world.structure("city");
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the city's start");
    if (!world.isFailed) {
        Maybe!Position steel = walk.ensureNearest(world, port.value, materialNamed(PORT_FRAME), 0);
        float away = float.infinity;
        if (steel.exists) {
            away = apartOn(world, port.value, steel.value);
        }
        world.claim(Topic.structures, "In the city a port is dressed as a pit under a steel frame: steel stands within the pit's width of the port's vertex.", away < PIT_WIDTH, Measure.of("nearest steel to the port's vertex", away), Measure.of("the pit's width", PIT_WIDTH));
    }
}

enum string FACED_PORT_RIG = "facedport";
enum uint FACED_VERTICES = 81;

void structurePortFaces(ref Script world) {
    world.structure(FACED_PORT_RIG);
    walk.spawn(world);
    walk.PortCensus census = walk.censusPorts(world, FACED_VERTICES);
    world.claim(Topic.structures, "A ground's rule is handed a site that lies in the ground, whichever way the asker stands: a rule that reads the four ground faces around a vertex answers an upright asker as it answers one lying in the ground.", census.asked == FACED_VERTICES && census.agreeing == census.asked && census.ports > 0 && census.ports < census.asked, Measure.of("vertices asked both ways", census.asked), Measure.of("answered the same", census.agreeing), Measure.of("ports among them", census.ports));
}

enum string ROLLED_PORT_RIG = "rolledport";

void structurePortRoll(ref Script world) {
    world.structure(ROLLED_PORT_RIG);
    world.check(!world.isFailed, "the rig with a port rule that rolls did not start");
    walk.ensurePort(world);
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A port rule that rolls is refused: once it is asked, the world stops with a message.", refused);
}

enum string OVERREACH_RIG = "overreach";
enum float REACH_AROUND = 0.35f;

void structureOverreach(ref Script world) {
    world.structure(OVERREACH_RIG);
    world.check(!world.isFailed, "the rig whose tile paints past its reach did not start");
    world.game.generateWithin(world.game.characterState.position, Length(REACH_AROUND));
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A tile that paints farther from its ground than the reach its world gave it is refused: once it runs, the world stops with a message.", refused);
}

enum string BACKGROWTH_RIG = "backgrowth";
enum int BACKGROWTH_LOOKED = 3;

void structureBackgrowth(ref Script world) {
    world.structure(BACKGROWTH_RIG);
    world.check(!world.isFailed, "the rig whose grown structure paints behind itself did not start");
    Graph* graph = &world.game.world.graph;
    SiteFrame ahead = graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), BACKGROWTH_LOOKED), 0);
    world.game.generateWithin(walk.columnPosition(world, ahead, 0, 0, 0), Length(REACH_AROUND));
    StructureProblem problem = growthProblem(world.game.world.graph);
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A structure that grows when someone comes near is refused if it paints back toward the world's start from its own corner: once it runs, the world stops with a message.", refused && problem.isPresent, Measure.of("refused", cast(int) refused));
}

enum string COUSINS_RIG = "cousins";
enum int COUSINS_AWAY = 10;
enum int COUSINS_SHARED_FROM = 6;
enum int COUSINS_ELSEWHERE = 20;
enum float COUSINS_SAMPLE_ASIDE = 4.5f;
enum size_t COUSINS_SAMPLES = 4;

void structureCousins(ref Script world) {
    Material[COUSINS_SAMPLES][2] seen;
    Gravity[COUSINS_SAMPLES][2] pulls;
    foreach (run; 0 .. 2) {
        world.structure(COUSINS_RIG);
        Graph* graph = &world.game.world.graph;
        SiteFrame root = rootSite(graph.anchorSlot);
        if (run == 1) {
            Array!NodeId waiting;
            collectWaitingGrowth(*graph, waiting);
            size_t before = waiting.length;
            SiteFrame behind = graph.view.turnSite(graph.view.turnSite(root, Turn.right), Turn.right);
            graph.ensureStructureAt(graph.view.moveToLevel(forwarded(behind, COUSINS_ELSEWHERE), 0).node);
            waiting.clear();
            collectWaitingGrowth(*graph, waiting);
            world.check(waiting.length == 1, "walking away ran the structure that grows near the start, so the two orders are the same order: %zu waited before and %zu after", before, waiting.length);
            waiting.release();
        }
        SiteFrame met = graph.view.moveToLevel(forwarded(root, COUSINS_AWAY + COUSINS_SHARED_FROM), 0);
        foreach (sample; 0 .. COUSINS_SAMPLES) {
            float y = COUSINS_SAMPLE_ASIDE;
            if (sample % 2 == 1) {
                y = -COUSINS_SAMPLE_ASIDE;
            }
            float along = COUSINS_SAMPLE_ASIDE + sample / 2;
            Position at = walk.columnPosition(world, met, COUSINS_SAMPLE_ASIDE, y, along);
            world.game.generateWithin(at, Length(world.game.blockLength().value));
            Maybe!Material held = walk.generatedAt(world, at);
            if (held.exists) {
                seen[run][sample] = held.value;
            }
            pulls[run][sample] = (*graph).ensureGravityAt(at);
        }
    }
    uint painted = 0;
    uint differing = 0;
    uint differingPulls = 0;
    foreach (sample; 0 .. COUSINS_SAMPLES) {
        if (seen[0][sample] != Material.none) {
            painted += 1;
        }
        if (seen[0][sample] != seen[1][sample]) {
            differing += 1;
        }
        if (fabs(pulls[0][sample].strength - pulls[1][sample].strength) > SHIP_WEIGHT_AGREES) {
            differingPulls += 1;
        }
    }
    world.claim(Topic.structures, "Where a structure that grows when someone comes near and one placed ahead of time paint and weigh the same cells, they come out the same whichever way the player went first.", painted > 0 && differing == 0 && differingPulls == 0, Measure.of("blocks read", COUSINS_SAMPLES), Measure.of("painted", painted), Measure.of("blocks differing", differing), Measure.of("weights differing", differingPulls));
}

enum double USE_LOOK_DOWN = 45;
enum double USE_BEFORE_SECONDS = 0.2;
enum double USE_AFTER_SECONDS = 0.8;
enum uint USE_LOOPS = 4;
enum uint USE_BREAKERS = 3;
enum uint SPOOL_BLANKS = 4;
enum int SHIP_BUS_ALONG = 11;
enum float SHIP_BUS_X = 10.5f;
enum float SHIP_BUS_RISE = 2.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_BUS_DECKS = [4, 5, 5];
immutable int[SHIP_CABIN_KINDS] SHIP_BUS_WITHIN = [8, 4, 7];
immutable string[2] SHIP_BREAKERS = ["ship:breaker-closed", "ship:breaker-open"];

bool isAimedAt(ref Script world, Material wanted) {
    Maybe!Material seen = world.targetMaterial();
    return seen.exists && seen.value == wanted;
}

void placeBreaker(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory.slots[world.game.inventory.selected] = Stack(named("ship:breaker-closed"), USE_BREAKERS);
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.step();
    world.check(world.placeBlock(), "could not put the breaker down on the ground ahead");
    world.step();
    world.check(isAimedAt(world, materialNamed("ship:breaker-closed")), "after putting a breaker down, the aim is not on it");
}

void useTurns(ref Script world) {
    placeBreaker(world);
    Material closed = materialNamed("ship:breaker-closed");
    Material open = materialNamed("ship:breaker-open");
    bool used = world.interact();
    world.step();
    bool opened = isAimedAt(world, open);
    bool again = world.interact();
    world.step();
    bool back = isAimedAt(world, closed);
    world.claim(Topic.blocks, "Using a closed breaker opens it, so its flag turns from red to white, and using it again closes it.", used && opened && again && back, Measure.of("opened", cast(int) opened), Measure.of("closed again", cast(int) back));
}

uint usesIn(ref Script world) {
    uint uses = 0;
    foreach (clone; world.game.clones.slice()) {
        foreach (ref frame; (*clone).tape.frames.slice()) {
            if (frame.use == Use.used) {
                uses += 1;
            }
        }
    }
    return uses;
}

void useClone(ref Script world) {
    placeBreaker(world);
    Material open = materialNamed("ship:breaker-open");
    world.game.toggleRecording();
    world.wait(USE_BEFORE_SECONDS);
    world.interact();
    world.wait(USE_AFTER_SECONDS);
    world.game.toggleRecording();
    bool left = isAimedAt(world, open);
    uint turns = 0;
    bool wasOpen = left;
    uint steps = cast(uint)(USE_LOOPS * (USE_BEFORE_SECONDS + USE_AFTER_SECONDS) / world.timestep.value);
    foreach (_; 0 .. steps) {
        world.step();
        if (isAimedAt(world, open) != wasOpen) {
            wasOpen = !wasOpen;
            turns += 1;
        }
    }
    world.link(Topic.clones, Topic.blocks,"A clone repeats a use: a recording in which a breaker was used once turns it once each time the clone goes through it.", left && world.game.clones.length == 1 && turns >= USE_LOOPS - 1 && turns <= USE_LOOPS + 1, Measure.of("times through the recording", USE_LOOPS), Measure.of("turns seen", turns), Measure.of("open when recording ended", cast(int) left), Measure.of("clones", world.game.clones.length), Measure.of("uses in the recording", usesIn(world)));
}

struct TapeMarks {
    uint walking;
    uint jumping;
    uint placing;
}

TapeMarks marksOn(ref const Tape tape) {
    TapeMarks found;
    foreach (ref frame; tape.frames.slice()) {
        if (frame.held.has(Key.forward)) {
            found.walking += 1;
        }
        if (frame.held.has(Key.up)) {
            found.jumping += 1;
        }
        if (frame.placed.kind != ItemKind.nothing) {
            found.placing += 1;
        }
    }
    return found;
}

MaybeIndex!uint slotWithCopy(ref Script world, uint copies) {
    uint slot = 0;
    while (slot < world.game.inventory.slots.length && !(world.game.inventory.slots[slot].tape.exists && world.game.tapes.ptr[world.game.inventory.slots[slot].tape.value].copies == copies)) {
        slot += 1;
    }
    if (slot < world.game.inventory.slots.length) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

void useSpoolCopies(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.gain(Stack(spoolItem, SPOOL_BLANKS));
    world.game.inventory.gain(Stack(named("base:wood-planks"), USE_BREAKERS));
    world.game.inventory.gain(Stack(named("game:spool-editor"), 1));
    world.game.inventory.selected = 1;
    world.look(degrees(0), degrees(USE_LOOK_DOWN));
    world.game.toggleRecording();
    world.game.inventory.slots[world.game.inventory.selected] = Stack(named("base:wood-planks"), 1);
    world.press(USE_BEFORE_SECONDS, Key.forward);
    world.press(USE_BEFORE_SECONDS, Key.up);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.placeBlock(), "could not put a block down while recording");
    world.wait(USE_BEFORE_SECONDS);
    world.game.toggleRecording();
    world.wait(walk.SETTLE_SECONDS);
    world.press(USE_BEFORE_SECONDS, Key.back);
    world.wait(walk.SETTLE_SECONDS);
    walk.snapToCell(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory.selected = 2;
    world.check(world.placeBlock(), "could not put the spool editor down");
    world.step();
    world.check(isAimedAt(world, materialNamed("game:spool-editor")), "after putting the spool editor down, the aim is not on it");
    foreach (copies; 0 .. COPIES_THAT_STAY) {
        MaybeIndex!uint holding = slotWithCopy(world, copies);
        world.check(holding.exists && holding.value < HOTBAR_SLOTS, "the spool to copy is not in the hand's row");
        if (!world.isFailed) {
            world.game.inventory.selected = holding.value;
            world.check(world.interact() && world.game.screen == Screen.machine && world.game.machineScreen == spoolEditorScreen, "using the spool editor did not open it");
            world.check(copySpool(world.game), "the spool editor made no copy");
            world.game.closeScreen();
            world.step();
        }
    }
    if (!world.isFailed) {
        TapeMarks first = marksOn(world.game.tapes.ptr[0]);
        TapeMarks once = marksOn(world.game.tapes.ptr[1]);
        TapeMarks twice = marksOn(world.game.tapes.ptr[2]);
        TapeMarks thrice = marksOn(world.game.tapes.ptr[3]);
        bool original = first.walking > 0 && first.jumping > 0 && first.placing == 1 && world.game.tapes.ptr[0].weight.exists;
        world.link(Topic.clones, Topic.gravity, "A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.", original && once == first && !world.game.tapes.ptr[1].weight.exists, Measure.of("frames walking", once.walking), Measure.of("frames jumping", once.jumping), Measure.of("blocks placed", once.placing));
        world.claim(Topic.clones, "A copy of a copy places nothing, and a copy of that no longer walks, though it still jumps.", twice.walking == first.walking && twice.placing == 0 && thrice.walking == 0 && thrice.placing == 0 && thrice.jumping == first.jumping, Measure.of("second copy places", twice.placing), Measure.of("third copy walks", thrice.walking), Measure.of("third copy jumps", thrice.jumping));
    }
}

enum float SHIP_PIVOT_ROOM_X = -6.5f;
enum float SHIP_PIVOT_ROOM_Y = 5.5f;
enum float SHIP_PIVOT_ROOM_ALONG = 13.5f;
immutable string[3] SHIP_PIVOT_ROOM_MARKS = ["base:glass", "base:wood-planks", "engine:air"];

void shipPivotRooms(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, ShipFoot.scene);
    uint[SHIP_PIVOT_ROOM_MARKS.length] seen;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        if (cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            Position at = walk.columnPosition(world, heading, SHIP_PIVOT_ROOM_X, SHIP_PIVOT_ROOM_Y, SHIP_PIVOT_ROOM_ALONG);
            world.game.generateWithin(at, Length(world.game.blockLength().value));
            Maybe!Material held = walk.generatedAt(world, at);
            foreach (index, material; SHIP_PIVOT_ROOM_MARKS) {
                if (held.exists && walk.nameOf(held) == material) {
                    seen[index] += 1;
                }
            }
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.claim(Topic.structures, "Each of the three arms of the pivot over the trunk is furnished differently, as a reactor deck, a catch station and a bearing housing: at one and the same spot the first has the glass of its conversion bay, the second a wooden rack and the third nothing.", seen[0] == 1 && seen[1] == 1 && seen[2] == 1, Measure.of("arms with glass there", seen[0]), Measure.of("with a rack", seen[1]), Measure.of("with nothing", seen[2]));
}

enum int SHIP_DOOR_DECK = 2;
enum int SHIP_DOOR_EDGE = 10;
enum float SHIP_DOOR_ALONG = 4;
enum float SHIP_CORRIDOR_X = 0.5f;
enum float SHIP_COMPARTMENT_X = 7;
enum double SHIP_DOOR_PUSH_SECONDS = 1.5;
enum float SHIP_DOOR_PASSED = 0.12f;
enum double SHIP_DOOR_LOOK_DOWN = 10;

float pushToward(ref Script world, Position target) {
    world.look(climb.waypointTo(world, target).yaw, degrees(0));
    world.press(SHIP_DOOR_PUSH_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    return climb.waypointTo(world, target).horizontal.value;
}

void shipDoors(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame near = shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position corridor = walk.columnPosition(world, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG);
    Position inside = walk.columnPosition(world, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    world.game.placeAt(corridor, Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    float shut = pushToward(world, inside);
    Maybe!Material faced = world.targetMaterial();
    world.check(faced.exists && faced.value == materialNamed("ship:door"), "pushing at the compartment from the corridor does not end facing its door");
    bool used = world.interact();
    world.step();
    float opened = pushToward(world, inside);
    world.claim(Topic.movement, "A closed door stops a body, and using it opens the whole door, which a body then walks through.", used && shut > SHIP_DOOR_PASSED && opened < shut - SHIP_DOOR_PASSED / 2, Measure.of("short of the far side with it shut", shut), Measure.of("with it open", opened));
}

void shipBusRooms(ref Script world) {
    world.structure("ship");
    uint rooms = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        float y = shipDeckStand(SHIP_BUS_DECKS[kind]) - 1 + SHIP_BUS_RISE;
        if (shipPiecesNear(world, shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[kind]), SHIP_BUS_X, y, SHIP_BUS_ALONG, SHIP_BREAKERS[]) == SHIP_BREAKERS.length) {
            rooms += 1;
        }
    }
    world.claim(Topic.structures, "Each cabin of the Ship has a bus room whose panel has breakers, some closed and one open.", rooms == SHIP_CABIN_KINDS, Measure.of("cabins with such a panel", rooms));
}

enum float SHIP_CARD_ALONG = 3.5f;
enum float SHIP_HANDLE_ALONG = 5.5f;
enum float SHIP_PANEL_A_ALONG = 8.5f;
enum float SHIP_PANEL_B_ALONG = 11.5f;
enum float SHIP_PANEL_P_ALONG = 14.5f;
enum float SHIP_LAMP_RISE = 1.5f;
enum float SHIP_PLATE_RISE = 3.5f;
enum uint SHIP_MIDDLE_CABIN = 1;
enum uint BUS_CARD_STEPS = 5;

struct BusRoom {
    SiteFrame near;
    float deck;
}

BlockSpot busBlock(ref Script world, BusRoom room, float rise, float along) {
    Position at = walk.columnPosition(world, room.near, SHIP_BUS_X, room.deck + rise, along);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!BlockSpot spot = spotAt(world.game, at);
    world.check(spot.exists, "found no block where the bus panel should be");
    if (spot.exists) {
        return spot.value;
    } else {
        return BlockSpot.init;
    }
}

Material heldAt(ref Script world, BlockSpot spot) {
    return world.game.materialAt(spot.chunk, spot.cell).value;
}

void turnAt(ref Script world, BlockSpot spot) {
    world.check(world.game.turn(spot.chunk, coordsOfBlock(world.game, spot), heldAt(world, spot)), "a block that turns would not turn");
}

BusRoom busRoomOf(ref Script world) {
    SiteFrame arm = shipArm(world, ShipFoot.scene, SHIP_MIDDLE_CABIN);
    return BusRoom(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[SHIP_MIDDLE_CABIN]), shipDeckStand(SHIP_BUS_DECKS[SHIP_MIDDLE_CABIN]) - 1);
}

void shipBusCard(ref Script world) {
    uint[2] restoredWith;
    uint[2] steps;
    uint early = 0;
    foreach (run; 0 .. 2) {
        world.structure("ship");
        BusRoom room = busRoomOf(world);
        BlockSpot card = busBlock(world, room, SHIP_BUS_RISE, SHIP_CARD_ALONG);
        BlockSpot handle = busBlock(world, room, SHIP_BUS_RISE, SHIP_HANDLE_ALONG);
        BlockSpot first = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_A_ALONG);
        BlockSpot second = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_B_ALONG);
        BlockSpot feed = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_P_ALONG);
        BlockSpot plate = busBlock(world, room, SHIP_PLATE_RISE, SHIP_PANEL_A_ALONG);
        BlockSpot lamp = busBlock(world, room, SHIP_LAMP_RISE, SHIP_PANEL_A_ALONG);
        world.check(isCard(heldAt(world, card)) && heldAt(world, lamp) == materialNamed("ship:dead-lamp"), "the middle cabin's bus room has no card over dead lamps where one is looked for");
        string number = "ship:plate-a1";
        if (run == 1) {
            number = "ship:plate-a3";
        }
        world.game.world.setVoxel(plate.chunk, coordsOfBlock(world.game, plate), materialNamed(number));
        turnAt(world, second);
        early += stepsDone(world.game, card);
        turnAt(world, second);
        BlockSpot[BUS_CARD_STEPS] order = [first, handle, feed, handle, second];
        uint litEarly = 0;
        foreach (index, spot; order) {
            if (heldAt(world, lamp) != materialNamed("ship:dead-lamp")) {
                litEarly += 1;
            }
            turnAt(world, spot);
            if (!world.isFailed) {
                world.check(stepsDone(world.game, card) == index + 1, "after %zu turns in the card's order, %u of its steps count as done", index + 1, stepsDone(world.game, card));
            }
        }
        steps[run] = stepsDone(world.game, card);
        if (litEarly == 0 && heldAt(world, lamp) == materialNamed("base:light-panel")) {
            restoredWith[run] = 1;
        }
    }
    world.claim(Topic.structures, "Following the switching card in a bus room in order lights its dead lamps, which stay dark until the last step; a later step's breaker turned first counts for nothing.", restoredWith[0] == 1 && steps[0] == BUS_CARD_STEPS && early == 0, Measure.of("steps done", steps[0]), Measure.of("counted from a turn out of order", early));
    world.claim(Topic.structures, "A card step that names a missing breaker can be completed at the breaker in that position: with A-1's plate renumbered to A-3, the card still works through at that breaker.", restoredWith[1] == 1 && steps[1] == BUS_CARD_STEPS, Measure.of("steps done", steps[1]), Measure.of("lamps lit", restoredWith[1]));
}

enum float HANDLE_STAND_X = 5.5f;
enum double HANDLE_AIM_SECONDS = 0.16;
enum double HANDLE_HELD_SECONDS = 1;
enum double HANDLE_RECORDED_SECONDS = 10;
enum double HANDLE_AFTER_SECONDS = 0.5;
enum double HANDLE_CLONE_SECONDS = 2;
enum double HANDLE_STAYS_SECONDS = 12;

void aimAt(ref Script world, Position target) {
    RouteWaypoint toward = climb.waypointTo(world, target);
    float eye = world.game.bodyExtent().value + world.game.camera.eyeOffset.value;
    float down = world.game.camera.pitch.value + atan2(eye - toward.rise.value, toward.horizontal.value);
    world.turn(toward.yaw, Angle(down), HANDLE_AIM_SECONDS);
}

bool isFacing(ref Script world, BlockSpot wanted) {
    Maybe!GraphCastHit hit = world.game.world.castCenterRay();
    return isLookedAt(world.game, hit, wanted);
}

void shipTwoHands(ref Script world) {
    world.structure("ship");
    BusRoom room = busRoomOf(world);
    BlockSpot card = busBlock(world, room, SHIP_BUS_RISE, SHIP_CARD_ALONG);
    BlockSpot handle = busBlock(world, room, SHIP_BUS_RISE, SHIP_HANDLE_ALONG);
    BlockSpot first = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_A_ALONG);
    BlockSpot second = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_B_ALONG);
    BlockSpot feed = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_P_ALONG);
    BlockSpot lamp = busBlock(world, room, SHIP_LAMP_RISE, SHIP_PANEL_A_ALONG);
    world.game.placeAt(walk.columnPosition(world, room.near, HANDLE_STAND_X, room.deck + 1, SHIP_HANDLE_ALONG), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    aimAt(world, walk.columnPosition(world, room.near, SHIP_BUS_X + 0.5f, room.deck + SHIP_BUS_RISE, SHIP_HANDLE_ALONG));
    world.check(isFacing(world, handle), "standing before the handle does not face it");
    turnAt(world, first);
    Material rest = materialNamed("ship:handle-rest");
    Material detent = materialNamed("ship:handle-detent");
    world.hold(Key.use);
    world.check(world.interact(), "the handle would not lift");
    world.wait(HANDLE_HELD_SECONDS);
    bool stayed = heldAt(world, handle) == detent;
    world.release(Key.use);
    world.wait(HANDLE_AFTER_SECONDS);
    bool fell = heldAt(world, handle) == rest;
    uint alone = stepsDone(world.game, card);
    turnAt(world, feed);
    uint closedAlone = stepsDone(world.game, card);
    turnAt(world, feed);
    world.claim(Topic.movement, "A bypass handle stays at its detent only while use is held on it, and falls back the moment it is let go; closing the pivot feed while the handle is down counts for nothing on the card.", stayed && fell && alone == 2 && closedAlone == 2, Measure.of("steps counted after lifting alone", alone), Measure.of("after closing the feed with the handle down", closedAlone));
    toggleRecording(world.game);
    world.wait(walk.SETTLE_SECONDS);
    aimAt(world, walk.columnPosition(world, room.near, SHIP_BUS_X + 0.5f, room.deck + SHIP_BUS_RISE, SHIP_HANDLE_ALONG));
    world.hold(Key.use);
    world.check(isFacing(world, handle), "recording snapped the body off the handle");
    world.check(world.interact(), "the handle would not lift while recording");
    world.wait(HANDLE_RECORDED_SECONDS);
    world.check(heldAt(world, handle) == detent, "the handle did not stay up while being recorded");
    world.release(Key.use);
    world.wait(HANDLE_AFTER_SECONDS);
    toggleRecording(world.game);
    world.check(world.game.clones.length == 1, "recording the hold made no clone");
    if (!world.isFailed) {
        world.wait(HANDLE_CLONE_SECONDS);
        bool heldByClone = heldAt(world, handle) == detent;
        Clone* playing = world.game.clones.ptr[0];
        world.check(heldByClone, "clone frame %u of %zu, holding %d, facing the handle %d", playing.frame, playing.tape.frames.length, cast(int) playing.lastHeld.has(Key.use), cast(int) isLookedAt(world.game, world.game.world.castRayFrom(playing.camera.orientedPosition(), world.game.world.tanhReach), handle));
        turnAt(world, feed);
        uint closed = stepsDone(world.game, card);
        turnAt(world, handle);
        deleteClone(world.game, world.game.clones.ptr[0].id);
        world.wait(HANDLE_STAYS_SECONDS);
        bool latched = heldAt(world, handle) == materialNamed("ship:handle-full");
        turnAt(world, second);
        bool lit = heldAt(world, lamp) == materialNamed("base:light-panel");
        world.link(Topic.movement, Topic.structures, "A clone replaying a held use is a second hand: while it keeps the bypass handle at its detent, closing the pivot feed counts, and the card runs on to lit lamps.", heldByClone && closed == 3 && latched && lit && stepsDone(world.game, card) == BUS_CARD_STEPS, Measure.of("steps counted with the clone holding", closed), Measure.of("steps done at the end", stepsDone(world.game, card)));
    }
}

enum double NEAR_WALK_SECONDS = 2;
enum uint NEAR_TURNS = 64;
enum float[4] NEAR_APART = [1e-6f, 1e-5f, 1e-4f, 1e-3f];
enum float NEAR_CLIMB = 0.37f;
enum float NEAR_AGREES = 1e-5f;

void flatNear(ref Script world) {
    world.plane(degrees(0));
    world.press(NEAR_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    Position body = world.game.characterState.position;
    float extent = world.game.bodyExtent().value;
    Vec3!float up = world.game.characterState.up;
    uint asked = 0;
    uint waypoints = 0;
    uint sightings = 0;
    foreach (turn; 0 .. NEAR_TURNS) {
        float angle = cast(float)(turn * 2 * PI / NEAR_TURNS);
        Vec3!float toward = Vec3!float(cosf(angle), sinf(turn * NEAR_CLIMB), sinf(angle));
        foreach (apart; NEAR_APART) {
            Vec3!float offset = toward.scaled(apart / toward.magnitude);
            Position there = Position(body.node, body.local * Shift!float.shift(offset));
            RouteWaypoint waypoint = world.game.waypointAt(there.local * Point!float.origin());
            float below = waypoint.rise.value - extent;
            float found = sqrtf(waypoint.horizontal.value * waypoint.horizontal.value + below * below);
            asked += 1;
            if (fabs(found - apart) < NEAR_AGREES && !isNan(waypoint.yaw.value)) {
                waypoints += 1;
            }
            if (fabs(world.game.sightingOfPlace(there).distance.value - apart) < NEAR_AGREES) {
                sightings += 1;
            }
        }
    }
    world.claim(Topic.movement, "How far away a place is, and which way, comes out right however close it is: from a millionth of a unit to a thousandth, in every direction, a route's waypoint and a mark's sighting each give a heading and the true distance.", waypoints == asked && sightings == asked, Measure.of("places asked about", asked), Measure.of("waypoints right", waypoints), Measure.of("sightings right", sightings));
}

void structureTreetrunk(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    approachBark(world);
    while (!world.isFailed && world.altitude().value < TOP_ALTITUDE) {
        world.press(TRUNK_CLIMB / walk.NOCLIP_SPEED, Key.up);
        approachBark(world);
    }
    world.claim(Topic.structures, "A tree near the start of Worlds holds its trunk all the way up: rising beside it, bark or leaves are in reach at every step to more than three units up.", !world.isFailed, Measure.of("risen to", world.altitude().value));
}

enum float CAVES_LEAST_DESCENT = 0.9f;
enum float CAVES_HOME_TOLERANCE = 0.05f;

void lowestHook(ref Script world, void* context) {
    float* lowest = cast(float*) context;
    *lowest = lowerOf(*lowest, world.altitude().value);
}

void structureCaves(ref Script world) {
    world.structure("caves");
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the rim of the sinkhole");
    float start = world.altitude().value;
    float lowest = start;
    world.onStep(StepHook(&lowestHook, &lowest));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints down the sinkhole and back", reached);
    world.check(world.isOnGround(), "standing on the rim again after %zu waypoints", reached);
    world.check(start - lowest >= CAVES_LEAST_DESCENT, "went down only %.3f into the cave", start - lowest);
    world.check(fabs(world.altitude().value - start) < CAVES_HOME_TOLERANCE, "came back up to %.3f from %.3f", world.altitude().value, start);
    world.claim(Topic.structures, "A sinkhole into the caves is walked down its route and back up out of it to where the walk began.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("went down", start - lowest), Measure.of("ended this far from the start's height", fabs(world.altitude().value - start)));
}

enum float SINKHOLE_RISE = 0.1f;
enum double SINKHOLE_FALL_SECONDS = 6;

void structureSinkhole(ref Script world) {
    world.defaultWorld();
    Maybe!Position rim = walk.ensureLastFlat(world);
    world.check(rim.exists, "the default world flattened no ground, so it has no sinkhole");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(rim.value, Length(0));
        world.press(SINKHOLE_RISE / walk.NOCLIP_SPEED, Key.up);
        float start = world.altitude().value;
        world.mode(MovementMode.walk);
        world.wait(SINKHOLE_FALL_SECONDS);
        float fell = start - world.altitude().value;
        world.claim(Topic.structures, "A body dropped into the default world's sinkhole falls most of an edge below the ground before it lands.", world.isOnGround() && fell >= CAVES_LEAST_DESCENT, Measure.of("fell", fell), Measure.of("least expected", CAVES_LEAST_DESCENT));
        world.passage(Place.sinkholeRim, Place.caves, Way.fell, world.isOnGround() && fell >= CAVES_LEAST_DESCENT);
    }
}

enum float WELL_ASIDE = 0.11f;
enum float WELL_DOWN = 1.0f;
enum float WELL_TURN = 0.36f;
enum string WELL_STAIR = "base:steel";

struct WellDrop {
    float from = 0;
    float fell = 0;
}

WellDrop dropIntoWell(ref Script world, Position port) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(port, Length(0));
    world.press(WELL_ASIDE / walk.NOCLIP_SPEED, Key.forward);
    world.press(WELL_DOWN / walk.NOCLIP_SPEED, Key.down);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    return WellDrop(start, start - world.altitude().value);
}

void structureWell(ref Script world) {
    world.structure("city");
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the city's root");
    if (!world.isFailed) {
        WellDrop drop = dropIntoWell(world, port.value);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(below);
        world.claim(Topic.structures, "Under a port in the city's streets a stair well runs down through the rock: a body let go in it most of an edge below the street drops less than one turn of the stair and lands on a steel tread, the city's own.", world.isOnGround() && drop.fell > 0 && drop.fell < WELL_TURN && walk.isMaterial(below, WELL_STAIR), Measure.of("let go this far below the street", -drop.from), Measure.of("dropped", drop.fell), Measure.of("one turn of the stair", WELL_TURN), Measure.of("landed on", name));
    }
}

enum string VAULT_WELL_STAIR = "base:marble";

void structureVaultWell(ref Script world) {
    world.structure("vaults");
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the vaults' start");
    if (!world.isFailed) {
        WellDrop drop = dropIntoWell(world, port.value);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(below);
        world.claim(Topic.structures, "A well's stair is made of its ground's own stone: under the vaults a body let go in a port's well lands on a marble tread.", world.isOnGround() && drop.fell > 0 && drop.fell < WELL_TURN && walk.isMaterial(below, VAULT_WELL_STAIR), Measure.of("let go this far below the floor", -drop.from), Measure.of("dropped", drop.fell), Measure.of("landed on", name));
    }
}

enum string WELL_RIG = "wellstair";
enum int WELL_RIG_EDGES = 3;
enum float WELL_RIG_SHORT = 0.25f;

void structureWellStair(ref Script world) {
    world.structure(WELL_RIG);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the top tread of the rig's well");
    float start = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    float descended = (start - world.altitude().value) / world.game.world.graph.view.edgeOf();
    const(char)[] below = walk.nameOf(walk.lookBelow(world));
    world.claim(Topic.structures, "A well's stair can be walked down past the joints between its edges: a body follows it on foot from the mouth to its last tread three edges down.", !world.routeWaypoint(reached + 1).exists && world.isOnGround() && descended > WELL_RIG_EDGES - WELL_RIG_SHORT, Measure.of("stops reached", reached), Measure.of("edges descended", descended), Measure.of("standing on", below));
}

enum int FLIGHT_EDGES = 3;
enum double LEAST_TREAD_TURN = 15;
enum double MOST_TREAD_TURN = 60;

double turnBetween(double from, double to) {
    double turn = to - from;
    if (turn > 180) {
        return turn - 360;
    } else if (turn <= -180) {
        return turn + 360;
    } else {
        return turn;
    }
}

void checkFlight(ref Script world, string stair) {
    Maybe!SiteFrame port = walk.ensurePortSite(world);
    world.check(port.exists, "found no port among the vertices nearest the world's root");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        SiteFrame up = graph.view.turnSite(port.value, Turn.pitchUp);
        int cells = edgeCells(graph.layout.dimension);
        int deepest = FLIGHT_EDGES * cells;
        if (!graph.horospheres.crustOf(ROOT).isBottomless()) {
            float crust = graph.view.ensureUndersideAt(ROOT, walk.ensureVertex(*graph, port.value)) / graph.view.edgeOf();
            deepest = lowerOf(deepest, cast(int)(crust * cells));
        }
        Material material = materialNamed(stair);
        walk.TreadSeen above = walk.treadIn(world, up, material, -1);
        double way = 0;
        uint broken = 0;
        int firstBroken = 0;
        uint brokenCells = 0;
        Maybe!Material brokenBy;
        int z = -2;
        while (z >= -deepest) {
            walk.TreadSeen here = walk.treadIn(world, up, material, z);
            double turn = turnBetween(above.degrees, here.degrees);
            if (way == 0) {
                way = turn;
            }
            bool stepped = here.cells > 0 && above.cells > 0 && turn * way > 0 && fabs(turn) >= LEAST_TREAD_TURN && fabs(turn) <= MOST_TREAD_TURN;
            if (!stepped) {
                if (broken == 0) {
                    firstBroken = -z;
                    brokenCells = here.cells;
                    brokenBy = here.other;
                }
                broken += 1;
            }
            above = here;
            z -= 1;
        }
        world.claim(Topic.structures, "A well's stair is one flight: going down its shaft a cell at a time through the rock, the tread moves on round the shaft by one step, the same way round every time, across the joints between the edges it is painted in.", broken == 0, Measure.of("stair", stair), Measure.of("cells down the shaft read", deepest), Measure.of("steps that broke the flight", broken), Measure.of("first broken this many cells down", firstBroken), Measure.of("tread cells there", brokenCells), Measure.of("also there", walk.nameOf(brokenBy)));
    }
}

void wellFlight(string name, string stair)(ref Script world) {
    world.structure(name);
    checkFlight(world, stair);
}

void wildWellFlight(string stair)(ref Script world) {
    world.defaultWorld();
    checkFlight(world, stair);
}


enum uint POLE_FLIGHTS = 3;
enum size_t MOST_POLE_VERTICES = 512;
enum double TREAD_STEP = 45;
enum int POLE_JOINT_ROWS = 3;

struct PoleRead {
    uint rows;
    uint broken;
    int firstBroken;
}

bool isNearJoint(int z, int cells) {
    int along = (z % cells + cells) % cells;
    return along <= POLE_JOINT_ROWS || along >= cells - 1 - POLE_JOINT_ROWS;
}

PoleRead readPole(ref Script world, SiteFrame up, Material step, int from, int to, int cells) {
    PoleRead read;
    double start = 0;
    double turn = 0;
    int anchor = from;
    int z = from;
    while (z <= to) {
        walk.TreadSeen here = walk.treadIn(world, up, step, z);
        if (isNearJoint(z, cells)) {
            z += 1;
        } else if (read.rows == 0) {
            start = here.degrees;
            anchor = z;
            read.rows = 1;
            z += 1;
        } else {
            if (read.rows == 1) {
                turn = TREAD_STEP;
                if (turnBetween(start, here.degrees) < 0) {
                    turn = -TREAD_STEP;
                }
            }
            double off = turnBetween(fmod(start + turn * (z - anchor), 360), here.degrees);
            if (here.cells == 0 || fabs(off) > LEAST_TREAD_TURN) {
                if (read.broken == 0) {
                    read.firstBroken = z;
                }
                read.broken += 1;
            }
            read.rows += 1;
            z += 1;
        }
    }
    return read;
}

bool isNearAny(ref Script world, Position at, const(Position)[] seen) {
    float edge = world.game.world.graph.view.edgeOf();
    size_t index = 0;
    while (index < seen.length && !(apartOn(world, seen[index], at) < edge / 2)) {
        index += 1;
    }
    return index < seen.length;
}

void checkPoleFlights(ref Script world, Turn along, int first, int last, uint wanted) {
    Graph* graph = &world.game.world.graph;
    Material step = materialNamed(walk.POLE_STEP);
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_POLE_VERTICES] sites;
    Position[POLE_FLIGHTS] lines;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint flights = 0;
    while (flights < wanted && next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        Position vertex = walk.ensureVertex(*graph, site);
        if (!isNearAny(world, vertex, lines[0 .. flights])) {
            SiteFrame line = graph.view.turnSite(site, along);
            Maybe!int pair = walk.stairPairOn(world, line, step, cells, first, last);
            if (pair.exists) {
                SiteFrame foot = graph.view.moveToLevel(forwarded(line, pair.value), 0);
                PoleRead read = readPole(world, foot, step, 1, 2 * cells - 2, cells);
                world.claim(Topic.structures, "A pole stair in the lattice is one flight over the joint between two edges: read a cell at a time along the pole on both sides of the landing at the joint, each tread lies as many steps further round the pole, the same way round, as it lies cells further on.", read.broken == 0, Measure.of("ground vertex searched", next), Measure.of("first edge of the stair, counted along the line from the ground", pair.value), Measure.of("cells read", read.rows), Measure.of("cells off the flight", read.broken), Measure.of("first off this many cells from the stair's foot", read.firstBroken), Measure.of("joint this many cells from the stair's foot", cells));
                lines[flights] = vertex;
                flights += 1;
            }
        }
        if (count + 3 <= MOST_POLE_VERTICES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.check(flights == wanted, "found %u pole stairs of two edges along the lines through the ground's vertices, not %u", flights, wanted);
}

void structureLatticeFlight(ref Script world) {
    world.structure("lattice");
    checkPoleFlights(world, Turn.pitchUp, 0, walk.POLE_LINE_EDGES - 1, POLE_FLIGHTS);
}

enum int VOID_HIGHEST_EDGE = -3;
enum int VOID_LOWEST_EDGE = -9;
enum uint VOID_FLIGHTS = 1;

void structureVoidFlight(ref Script world) {
    world.defaultWorld();
    checkPoleFlights(world, Turn.pitchUp, VOID_LOWEST_EDGE, VOID_HIGHEST_EDGE, VOID_FLIGHTS);
}

enum float DECK_ASIDE = 1.5f;
enum float OFF_DECK_ASIDE = 6;
immutable int[6] DECK_PROBES = [6, 12, 18, 30, 36, 42];
enum int MAZE_WALK_CELLS = 47;
enum float MAZE_STOP_EVERY = 6;
enum float MAZE_STANDING = 0.12f;
enum float MAZE_FELL = 0.1f;
enum double OFF_DECK_SECONDS = 1;

bool isDeckAt(ref Script world, SiteFrame way, int z) {
    Material deck = materialNamed(walk.MAZE_DECK);
    world.game.generateWithin(walk.columnPosition(world, way, DECK_ASIDE, 0, z + 0.5f), world.game.blockLength());
    Maybe!Material over = walk.generatedAt(world, walk.columnPosition(world, way, DECK_ASIDE, 0.5f, z + 0.5f));
    Maybe!Material under = walk.generatedAt(world, walk.columnPosition(world, way, DECK_ASIDE, -0.5f, z + 0.5f));
    return (over.exists && over.value == deck) || (under.exists && under.value == deck);
}

Maybe!SiteFrame ensureMazeWalk(ref Script world, HorosphereId maze) {
    Graph* graph = &world.game.world.graph;
    SiteFrame foot = graph.horospheres.horosphere(maze).foot;
    SiteFrame[4] ways = walk.waysAt(*graph, foot);
    Maybe!SiteFrame found;
    foreach (way; ways) {
        uint decked = 0;
        foreach (z; DECK_PROBES) {
            if (isDeckAt(world, way, z)) {
                decked += 1;
            }
        }
        if (!found.exists && decked == DECK_PROBES.length) {
            found = Maybe!SiteFrame.of(way);
        }
    }
    return found;
}

float heightOver(ref Script world, HorosphereId maze) {
    return world.game.world.graph.view.ensurePlaneHeight(maze, world.game.characterState.position);
}

void structureMaze(ref Script world) {
    world.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(world);
    if (!world.isFailed) {
        Maybe!SiteFrame way = ensureMazeWalk(world, maze.value);
        world.check(way.exists, "no walkway of the maze runs two edges on from its foot");
        if (!world.isFailed) {
            Graph* graph = &world.game.world.graph;
            standAt(world, walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, 0.5f)));
            float stood = heightOver(world, maze.value);
            bool standing = world.isOnGround() && stood > 0 && stood < MAZE_STANDING;
            world.claim(Topic.structures, "The hanging maze holds a body up: set down on a walkway, it stands on the deck just over the maze's plane.", standing, Measure.of("standing this far over the plane", stood));
            Stops stops;
            float z = MAZE_STOP_EVERY;
            while (z < MAZE_WALK_CELLS) {
                stops.add(walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, z + 0.5f)));
                z += MAZE_STOP_EVERY;
            }
            stops.add(walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, MAZE_WALK_CELLS + 0.5f)));
            Motion motion;
            walk.trackMotion(world, &motion);
            float start = world.traveled().value;
            size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
            world.wait(walk.SETTLE_SECONDS);
            world.onStep(StepHook.init);
            float walked = world.traveled().value - start;
            float edges = walked / graph.view.edgeOf();
            float after = heightOver(world, maze.value);
            Maybe!Material below = walk.lookBelow(world);
            world.claim(Topic.structures, "The hanging maze's walkways run on along the honeycomb's lines: a body walks along one from beside a vertex to beside the vertex two edges on and never leaves the deck.", reached == stops.count && motion.offGround == 0 && world.isOnGround() && walk.isMaterial(below, walk.MAZE_DECK) && after > 0 && after < MAZE_STANDING, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("edges walked", edges), Measure.of("steps off the ground", motion.offGround), Measure.of("over the plane at the end", after));
            world.look(climb.waypointTo(world, walk.ensureOnMaze(*graph, way.value, ColumnSpot(OFF_DECK_ASIDE, 0, MAZE_WALK_CELLS - MAZE_STOP_EVERY))).yaw, degrees(0));
            world.press(OFF_DECK_SECONDS, Key.forward);
            world.wait(OFF_DECK_SECONDS);
            float off = heightOver(world, maze.value);
            world.claim(Topic.structures, "The hanging maze has no walls or rails: a body that walks off the side of a walkway falls below the maze's plane.", !world.isOnGround() && off < -MAZE_FELL, Measure.of("over the plane a second after stepping off", off));
        }
    }
}

enum float VOID_DEPTH = 6.6f;
enum double VOID_FALL_SECONDS = 1;
enum float VOID_LEAST_FALL = 0.2f;
immutable string[11] LATTICE_MATERIALS = ["base:steel", "base:concrete", "base:basalt", "base:wood-planks", "base:red-sandstone", "base:marble", "base:grey-brick", "base:oak-leaves", "base:grass", "base:dirt", "base:andesite"];

void structureVoid(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    world.press(VOID_DEPTH / walk.NOCLIP_SPEED, Key.down);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.wait(VOID_FALL_SECONDS);
    float fell = start - world.altitude().value;
    world.claim(Topic.structures, "The default world's ground has a bottom: a body let go far enough under it is in the open and falls.", fell >= VOID_LEAST_FALL, Measure.of("let go this far below the ground", -start), Measure.of("fell in a second", fell));
    world.wait(walk.LANDING_SECONDS);
    Maybe!Material below = walk.lookBelow(world);
    const(char)[] name = walk.nameOf(below);
    world.claim(Topic.structures, "The void under the default world's ground comes in layers, a lattice near the underside and floating islands below it: a body let go under spawn lands on one of them.", world.isOnGround() && walk.isOneOf(below, LATTICE_MATERIALS[]), Measure.of("landed this far below the ground", -world.altitude().value), Measure.of("landed on", name));
}

enum double WINDOW_FALL_SECONDS = 1;

float undersideEdges(ref Script world, Position at) {
    return world.game.world.graph.view.ensureUndersideAt(ROOT, at) / world.game.world.graph.view.edgeOf();
}

uint solidCellsAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(0));
    SolidProbe probe = SolidProbe(world.game.bodySolid());
    visitCells(world.game.world.graph, at, Length(0), probe);
    return probe.solidCells;
}

void structureWindow(ref Script world) {
    world.defaultWorld();
    Maybe!Position window = walk.ensureUnderGround(world, walk.Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", walk.BENEATH_EDGES);
    if (!world.isFailed) {
        float rock = undersideEdges(world, window.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
        uint solid = solidCellsAt(world, world.game.characterState.position);
        float start = world.altitude().value;
        world.mode(MovementMode.walk);
        world.wait(WINDOW_FALL_SECONDS);
        float fell = start - world.altitude().value;
        world.claim(Topic.structures, "Near spawn the default world's crust is thin in places: a body let go three and a half edges under the ground there is in the open and falls.", solid == 0 && fell >= VOID_LEAST_FALL, Measure.of("let go this far below the ground", -start), Measure.of("rock ends there this many edges down", rock), Measure.of("solid cells where it was let go", solid), Measure.of("fell in a second", fell));
    }
}

enum double GRAIN_WINDOW_SHADE = 0.002;
enum double GRAIN_WINDOW_SHARE = 0.01;
immutable string[4] GRAIN_CLASSES = ["base:grass", "base:andesite", "base:wood-planks", "base:oak-leaves"];

struct FaceSpread {
    double between = 0;
    double within = 0;
    bool isPlain = true;
}

FaceSpread faceSpreadOf(const(ubyte)[] layer, const(ubyte)[] grain, Material material) {
    import client.texels : CHANNEL_MOST, COLOR_CHANNELS, OCTAVES, TEXEL_BYTES, TEXTURE_CLEAR, WINDOW_TEXELS, grainOf, windowTexel;
    import common.color : srgbToLinear;
    import common.material : ByteColor, grains, materialColors;
    FaceSpread made;
    float amplitude = clamped(grains.ptr[material.id], 0.0f, 1.0f);
    ByteColor flat = materialColors.ptr[material.id];
    ubyte[COLOR_CHANNELS] flatChannels = [flat.red, flat.green, flat.blue];
    double[WINDOWS_PER_SIDE * WINDOWS_PER_SIDE] means = 0;
    double overall = 0;
    double withinSquares = 0;
    uint windows = 0;
    foreach (window; 0 .. WINDOWS_PER_SIDE * WINDOWS_PER_SIDE) {
        double sum = 0;
        double squares = 0;
        uint opaque = 0;
        foreach (texel; 0 .. WINDOW_TEXELS) {
            size_t at = windowTexel(window, texel) * TEXEL_BYTES;
            if (layer[at + COLOR_CHANNELS] != TEXTURE_CLEAR) {
                float shade = 1;
                foreach (index, octave; OCTAVES) {
                    shade += amplitude * octave.weight * grainOf(grain[at + index]);
                }
                double bright = 0;
                foreach (channel; 0 .. COLOR_CHANNELS) {
                    bright += srgbToLinear(clamped(layer[at + channel] / CHANNEL_MOST * shade, 0.0f, 1.0f));
                    if (layer[at + channel] != flatChannels[channel]) {
                        made.isPlain = false;
                    }
                }
                sum += bright;
                squares += bright * bright;
                opaque += 1;
            }
        }
        if (opaque > 0 && sum > 0) {
            double mean = sum / opaque;
            means[window] = mean;
            overall += mean;
            withinSquares += higherOf(squares / opaque - mean * mean, 0.0) / (mean * mean);
            windows += 1;
        }
    }
    if (windows > 0) {
        overall /= windows;
        made.within = sqrt(withinSquares / windows);
        foreach (mean; means) {
            if (mean > 0) {
                made.between = higherOf(made.between, fabs(mean / overall - 1));
            }
        }
    }
    return made;
}

void meshGrain(ref Script world) {
    import client.texels : OCTAVES, TEXEL_BYTES, TEXTURE_SIZE, WINDOW_TEXELS, fillGrain, fillLayer, grainOf, windowTexel;
    size_t bytes = cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE * TEXEL_BYTES;
    ubyte[] grain = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    ubyte[] layer = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    fillGrain(grain);
    double shadeOff = 0;
    foreach (window; 0 .. WINDOWS_PER_SIDE * WINDOWS_PER_SIDE) {
        double sum = 0;
        foreach (texel; 0 .. WINDOW_TEXELS) {
            foreach (index, octave; OCTAVES) {
                sum += octave.weight * grainOf(grain[windowTexel(window, texel) * TEXEL_BYTES + index]);
            }
        }
        shadeOff = higherOf(shadeOff, fabs(sum / WINDOW_TEXELS));
    }
    Stencil stencil;
    double worstPlain = 0;
    uint plain = 0;
    FaceSpread[GRAIN_CLASSES.length] classes;
    foreach (id; 1 .. materialCount()) {
        Material material = Material(cast(ubyte) id);
        fillLayer(stencil, material, layer);
        FaceSpread spread = faceSpreadOf(layer, grain, material);
        if (spread.isPlain) {
            worstPlain = higherOf(worstPlain, spread.between);
            plain += 1;
        }
        foreach (index, name; GRAIN_CLASSES) {
            if (materialNamed(name) == material) {
                classes[index] = spread;
            }
        }
    }
    stencil.release();
    free(layer.ptr);
    free(grain.ptr);
    world.claim(Topic.perception, "Texture grain is finer than a block and adds nothing to a face's mean: over every window of the grain a face can show, the grain's mean shade is 1 to within 0.002 of its amplitude.", shadeOff <= GRAIN_WINDOW_SHADE, Measure.of("windows", WINDOWS_PER_SIDE * WINDOWS_PER_SIDE), Measure.of("largest mean grain in a window", cast(float) shadeOff));
    world.claim(Topic.perception, "A face of a material without marks shows the material's mean colour whichever window it draws: no window's mean linear brightness, grain included, lies more than 1% from the mean over all windows, so no block of a material is lighter or darker than its neighbours.", plain > 0 && worstPlain <= GRAIN_WINDOW_SHARE, Measure.of("materials without marks", plain), Measure.of("largest departure of a window's mean", cast(float) worstPlain), Measure.of("grass: departure", cast(float) classes[0].between), Measure.of("grass: spread within a face", cast(float) classes[0].within), Measure.of("andesite: departure", cast(float) classes[1].between), Measure.of("andesite: spread within a face", cast(float) classes[1].within), Measure.of("planks: departure", cast(float) classes[2].between), Measure.of("planks: spread within a face", cast(float) classes[2].within), Measure.of("leaves: departure", cast(float) classes[3].between), Measure.of("leaves: spread within a face", cast(float) classes[3].within));
}

void meshRestored(ref Script world) {
    import client.arrivals : generateNow, populateChunk;
    import client.tasks : GenKind;
    import common.neighbors : chunkNeighborSlot;
    import common.worldgen.generation : ChunkParams;
    import common.node : Chunk;
    world.defaultWorld();
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Maybe!BlockSpot spot = spotAt(world.game, world.game.characterState.position);
    world.check(spot.exists, "the body stands in no loaded chunk");
    if (!world.isFailed) {
        ChunkSlot restored = ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner);
        Maybe!ChunkSlot arriving;
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot beside = (*graph).chunkNeighborSlot(restored, direction);
            if (!arriving.exists && beside.exists && graph.chunks.has(beside.value.slot) && graph.chunks.at(beside.value).state == ChunkState.populated && (*graph).needsMesh(beside.value)) {
                arriving = beside;
            }
        }
        world.check((*graph).needsMesh(restored) && arriving.exists, "the chunk the body stands in has no meshed neighbour, or needs no mesh itself");
        if (!world.isFailed) {
            Chunk* kept = graph.chunks.existing(restored);
            kept.releaseVoxels();
            kept.state = ChunkState.dropped;
            Chunk* other = graph.chunks.existing(arriving.value);
            other.releaseVoxels();
            other.state = ChunkState.fresh;
            (*graph).generateNow(arriving.value);
            world.check(graph.chunks.at(restored).state == ChunkState.generating, "a fresh neighbour arriving did not restore the dropped chunk beside it");
            if (!world.isFailed) {
                graph.chunks.existing(restored).unmarkQueued();
                ChunkParams params = ChunkParams.make(graph.view, restored.slot, restored.corner);
                (*graph).populateChunk(restored, params.generateVoxels(), GenKind.restoring);
                world.check(graph.chunks.at(restored).isQueued, "a chunk restored because a fresh neighbour arrived while it was dropped was not queued to mesh again, so it would keep faces it hid toward the missing neighbour");
            }
        }
    }
}

void structureShield(ref Script world) {
    world.defaultWorld();
    Maybe!Position shield = walk.ensureUnderGround(world, walk.Beneath.rock);
    world.check(shield.exists, "no node %d and a half edges under a ground vertex near spawn is in rock", walk.BENEATH_EDGES);
    if (!world.isFailed) {
        float rock = undersideEdges(world, shield.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(shield.value, Length(0));
        uint solid = solidCellsAt(world, world.game.characterState.position);
        world.claim(Topic.structures, "Near spawn the default world's crust is thick in places: three and a half edges under the ground there, a body is inside solid rock.", solid > 0, Measure.of("placed this far below the ground", -world.altitude().value), Measure.of("rock ends there this many edges down", rock), Measure.of("solid cells where the body is", solid));
    }
}
