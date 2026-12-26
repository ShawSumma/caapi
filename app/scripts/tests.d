module app.scripts.tests;

import core.stdc.math : exp, fabs;
import app.script : NamedScript, Script, StepHook, degrees, materialNamed, named, recipeNamed;
import app.scripts.api;
import areabuildings = app.scripts.areabuildings;
import areamap = app.scripts.areamap;
import areas = app.scripts.areas;
import areatrees = app.scripts.areatrees;
import areavoid = app.scripts.areavoid;
import app.scripts.beacon;
import app.scripts.biology;
import canopy = app.scripts.canopy;
import canopyclimb = app.scripts.canopyclimb;
import app.scripts.capture;
import app.scripts.caves;
import parks = app.scripts.cityparks;
import cityservice = app.scripts.cityservice;
import app.scripts.claims : Measure, Place, Topic, claim, link;
import climb = app.scripts.climb;
import climbedtrees = app.scripts.climbedtrees;
import clockworks = app.scripts.clockworks;
import app.scripts.clone;
import app.scripts.containers : containers, drivePool;
import app.scripts.content;
import app.scripts.cover : coverFaces;
import app.scripts.creative;
import app.scripts.demo;
import escher = app.scripts.escher;
import app.scripts.falls;
import finds = app.scripts.finds;
import finishes = app.scripts.finishes;
import app.scripts.flat;
import app.scripts.gene;
import grounds = app.scripts.grounds;
import halls = app.scripts.halls;
import app.scripts.hidden;
import app.scripts.hollow;
import homesteads = app.scripts.homesteads;
import app.scripts.items;
import app.scripts.journal : uiJournal;
import app.scripts.lens;
import app.scripts.light;
import app.scripts.lightfield : lightEdits, lightOrder, lightRocks, lightShaft, lightStreamed;
import app.scripts.live;
import app.scripts.machines : cloneSpoolModes, cloneTools;
import manyhead = app.scripts.manyhead;
import mazes = app.scripts.mazes;
import app.scripts.mesh;
import app.scripts.moon;
import moons = app.scripts.moons;
import app.scripts.motion;
import app.scripts.ochre;
import app.scripts.perception;
import app.scripts.plant;
import ruins = app.scripts.ruins;
import app.scripts.save;
import app.scripts.ship;
import signs = app.scripts.signs;
import app.scripts.sky;
import app.scripts.slope;
import staircases = app.scripts.staircases;
import strands = app.scripts.strands;
import app.scripts.structure_buildings;
import app.scripts.structure_caves;
import app.scripts.structure_city;
import app.scripts.structure_climb;
import app.scripts.structure_engine;
import app.scripts.structure_lattice;
import app.scripts.structure_library;
import app.scripts.structure_straight;
import app.scripts.structure_subway;
import app.scripts.structure_tree;
import systems = app.scripts.systems;
import app.scripts.tags;
import temples = app.scripts.temples;
import app.scripts.terrain;
import tilt = app.scripts.tilt;
import app.scripts.trunk;
import truths = app.scripts.truths;
import app.scripts.ui;
import walk = app.scripts.walk;
import ways = app.scripts.ways;
import app.scripts.wells;
import wilds = app.scripts.wilds;
import app.trunks : voidClimb, voidWay;
import app.voids : voidStairs;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, higherOf, isNan, lowerOf;
import base.readiness : Readiness;
import base.units : Length, Ratio, Speed, Time;
import base.vector3 : Vec3, dot, magnitude, rejectAlong;
import client.growing : growthProblem, probeWorldSown;
import client.marks : MARK_SIDES, joinsOfColumn;
import client.meshing : AXIS_SHIFT, Mesher, REVERSED_BIT, WINDOWS_PER_SIDE, WINDOW_SHIFT;
import client.plugins : Worlds;
import client.sights : Arrival, sightAt, sightCount;
import client.structures : StructureProblem;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.character.features : visitCells;
import common.graph : Graph;
import common.node : ChunkId, ChunkSlot, Level;
import common.position : Position;
import common.worldgen.blueprint : Blueprint;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt;
import common.worldgen.horospheres : HorosphereId, ROOT, edgeOf, ensureHorospheresAt, ensureNeighbors;
import common.worldgen.lineage : Heft;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, frameOf, moveToLevel, nodeToNode, rootSite, rootedCorner, siteOf, turnSite;
import contract.material : Material;
import contract.registry : Choices, Parameter;
import contract.site : Site, SitePart, Spin, Turn;
import contract.tags : KindTag, tagNamed;
import geometry.cube : Cell, DIRECTIONS, boundaryOf;
import geometry.lorentz : Point, Shift = Motion;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack, isSameKind;
import plugins.crafting.items : Item, itemCount;
import plugins.game.air : Air, PLAIN_AIR, airAround, airAt;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.game.beacons : BeaconSighting, sightingOfPosition;
import plugins.game.bindings : Rules;
import plugins.game.clones : toggleRecording, writtenSpool;
import plugins.game.crafts : cancelCraft, craft;
import plugins.game.finding : goToSight;
import plugins.game.game : ChunkSupply, Held;
import plugins.game.hud : Hud, stackName;
import plugins.game.input : Controls, ENTER_KEY, typeText;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.landing : PLACES, isReached, nearestGroundTag, placeCount;
import plugins.game.markers : wayTo;
import plugins.game.marks : leadToNextMark, route, toggleMark;
import plugins.game.naming : Label;
import plugins.game.notes : Note, NoteKind;
import plugins.game.pipes : PIPES, Parcel, ensureChest, parcelAt, shareMoved;
import plugins.game.restart : restartGame, worldgenOf;
import plugins.game.save : Remap, Writer;
import plugins.game.signallang : Signal, signalOfItem;
import plugins.game.signals : Reads, RulePart, SETTINGS, SIGNALS, TAKES_LINE, fieldOf, isSignalBlock, keepField, keepLine, signalAt;
import plugins.game.signalscreen : addRule, chooseReads, eraseWord, openSignals, setField, turnHeard, turnSent, writeLetter;
import plugins.game.storage : chestAt;
import plugins.game.tags : Placer;
import plugins.game.thrown : SolidProbe;
import plugins.game.ui : Act, Click, Screen, UiAction, UiKind;
import plugins.game.widgets : actOn;
import plugins.game.worldmenu : PickKind, WorldPick;
import plugins.pharmacology.state : Told;

immutable NamedScript[] TESTS = [
    NamedScript("api", &api),
    NamedScript("base/containers", &containers),
    NamedScript("base/pool", &drivePool),
    NamedScript("structure/far-pen-stroke", &farPenStroke),
    NamedScript("mesh/grain", &meshGrain),
    NamedScript("terrain/cover-faces", &coverFaces),
    NamedScript("light/night-sight", &lightNightSight),
    NamedScript("light/dark-color", &lightDarkColor),
    NamedScript("light/water-clear", &lightWaterClear),
    NamedScript("light/caves-rim", &lightCavesRim),
    NamedScript("light/order", &lightOrder),
    NamedScript("light/edits", &lightEdits),
    NamedScript("light/streamed", &lightStreamed),
    NamedScript("light/rocks", &lightRocks),
    NamedScript("light/shaft", &lightShaft),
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
    NamedScript("plant/void-growth", &wilds.voidGrowth),
    NamedScript("plant/void-harvest", &wilds.voidHarvest),
    NamedScript("plant/void-fruit", &wilds.voidFruit),
    NamedScript("plant/void-crust", &strands.crustHangs),
    NamedScript("plant/void-picked", &strands.fruitRegrows),
    NamedScript("plant/void-cut", &strands.cutRegrows),
    NamedScript("plant/void-ceiling", &strands.ceilingCut),
    NamedScript("plant/void-planted", &strands.plantedGrows),
    NamedScript("plant/void-blocked", &strands.strandEdits),
    NamedScript("plant/void-kept", &strands.strandsKept),
    NamedScript("plant/void-manyhead-plans", &manyhead.manyheadPlans),
    NamedScript("plant/void-manyhead-cut", &manyhead.tipCut),
    NamedScript("plant/void-manyhead-bound", &manyhead.boundCut),
    NamedScript("plant/void-manyhead-root", &manyhead.rootCut),
    NamedScript("plant/void-manyhead-planted", &manyhead.plantedGrows),
    NamedScript("plant/void-manyhead-clone", &manyhead.cloneCut),
    NamedScript("plant/void-manyhead-kept", &manyhead.manyheadKept),
    NamedScript("ways/trodden", &ways.waysTrodden),
    NamedScript("ways/walk", &ways.waysWalked),
    NamedScript("ways/endless", &ways.waysEndless),
    NamedScript("ways/vine-kept", &ways.vineKept),
    NamedScript("lens/placed", &lensPlaced),
    NamedScript("lens/compose", &lensCompose),
    NamedScript("lens/aurora", &lensAurora),
    NamedScript("movement/wall-kick", &wallKick),
    NamedScript("movement/wedged", &wedgedInside),
    NamedScript("moon/toxic", &moonToxic),
    NamedScript("moon/blooms", &moonBlooms),
    NamedScript("moon/toxic-caves", &toxicCaves),
    NamedScript("moon/aurora", &moonRings),
    NamedScript("moon/kick-frame", &ochreKickFrame),
    NamedScript("biology/fumes", &groundFumes),
    NamedScript("structure/temples", &temples.keptAltars),
    NamedScript("air/monu-bands", &airBands),
    NamedScript("air/trunk", &airIndoors),
    NamedScript("plant/weight", &plantWeight),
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
    NamedScript("flat/spare", &flatSpare),
    NamedScript("flat/cancel", &flatCancel),
    NamedScript("flat/sieve", &flatSieve),
    NamedScript("flat/chest", &flatChest),
    NamedScript("flat/chipping", &flatChipping),
    NamedScript("ui/compound-search", &uiCompoundSearch),
    NamedScript("capture/replay", &captureReplay),
    NamedScript("ui/start-menu", &uiStartMenu),
    NamedScript("flat/tiers", &flatTiers),
    NamedScript("flat/jump", &flatJump),
    NamedScript("flat/near", &flatNear),
    NamedScript("flat/seams", &flatSeams),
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
    NamedScript("structure/ruins", &ruins.bottomBuildings),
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
    NamedScript("plant/pace-smooth", &plantPaceSmooth),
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
    NamedScript("mesh/relaid", &meshRelaid),
    NamedScript("mesh/edited", &meshEdited),
    NamedScript("mesh/shapes", &meshShapes),
    NamedScript("hidden/reveal-inside", &hiddenRevealInside),
    NamedScript("hidden/unrevealed", &hiddenUnrevealed),
    NamedScript("live/drift", &liveDrift),
    NamedScript("live/edit-kept", &liveEditKept),
    NamedScript("live/hollow", &liveHollow),
    NamedScript("live/far", &liveFar),
    NamedScript("far/rock", &farRock),
    NamedScript("live/fly", &liveFly),
    NamedScript("save/round-trip", &saveRoundTrip),
    NamedScript("save/queue", &saveQueue),
    NamedScript("save/lost-recipe", &saveLostRecipe),
    NamedScript("save/outrun", &saveOutrun),
    NamedScript("save/list", &saveList),
    NamedScript("save/settings", &saveSettings),
    NamedScript("save/interface", &saveInterface),
    NamedScript("perception/body", &perceptionBody),
    NamedScript("perception/bands", &perceptionBands),
    NamedScript("perception/shape-seams", &perceptionShapeSeams),
    NamedScript("perception/shape-body", &perceptionShapeBody),
    NamedScript("plant/collector", &plantCollector),
    NamedScript("plant/eat", &plantEat),
    NamedScript("plant/mixtures", &plantMixtures),
    NamedScript("slope/across", &slopeAcross),
    NamedScript("slope/downhill", &slopeDownhill),
    NamedScript("slope/even", &slopeEven),
    NamedScript("slope/hopping", &slopeHopping),
    NamedScript("slope/steep", &slopeSteep),
    NamedScript("slope/turning", &slopeTurning),
    NamedScript("slope/uphill", &slopeUphill),
    NamedScript("slope/wall", &slopeWall),
    NamedScript("ui/keys", &uiKeys),
    NamedScript("ui/body", &uiBody),
    NamedScript("ui/surroundings", &uiSurroundings),
    NamedScript("ui/screen-holds", &uiScreenHolds),
    NamedScript("ui/catalog", &uiCatalog),
    NamedScript("ui/trash", &uiTrash),
    NamedScript("creative/pick", &creativePick),
    NamedScript("ui/scenes", &uiScenes),
    NamedScript("ui/fits", &uiFits),
    NamedScript("ui/fits-sights", &uiFitsSights),
    NamedScript("ui/guide", &uiGuide),
    NamedScript("ui/craftable", &uiCraftable),
    NamedScript("ui/tool-names", &uiToolNames),
    NamedScript("flat/equipment", &flatEquipment),
    NamedScript("structure/straightreachworlds", &straightReachWorlds),
    NamedScript("content/language", &contentLanguage),
    NamedScript("signals/logic", &signalsLogic),
    NamedScript("signals/counter", &signalsCounter),
    NamedScript("signals/display", &signalsDisplay),
    NamedScript("moon/temple", &moonTemple),
    NamedScript("moon/vapor", &toxicVapor),
    NamedScript("moon/haze", &moonHaze),
    NamedScript("clone/quest", &cloneQuest),
    NamedScript("ui/chat", &uiChat),
    NamedScript("ui/journal", &uiJournal),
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
    NamedScript("structure/straightclear", &straightClear),
    NamedScript("pipes/carry", &pipesCarry),
    NamedScript("biology/wild-meals", &biologyWildMeals),
    NamedScript("lost/far", &lostFar),
    NamedScript("biology/water", &biologyWater),
    NamedScript("biology/sunlight", &biologySunlight),
    NamedScript("terrain/shape", &terrainShape),
    NamedScript("terrain/climate", &terrainClimate),
    NamedScript("moon/ochre-caves", &ochreCaves),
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
    NamedScript("worlds/every-start", &everyWorldStarts),
    NamedScript("worlds/spawn-point", &worldsSpawnPoint),
    NamedScript("ui/cheats", &uiCheats),
    NamedScript("structure/arbor", &climbing!("arbor", 2.5f, SpawnCheck.checked)),
    NamedScript("structure/arbortop", &structureArborTop),
    NamedScript("structure/arborbench", &structureArborBench),
    NamedScript("structure/arch", &climbing!("bastion", 1.8f, SpawnCheck.skipped)),
    NamedScript("structure/axis", &structureAxis),
    NamedScript("structure/babel", &climbing!("babel", 1.2f, SpawnCheck.checked)),
    NamedScript("structure/backrooms", &structureBackrooms),
    NamedScript("structure/backroomsbasement", &climbing!("basement", 0.2f, SpawnCheck.skipped)),
    NamedScript("structure/backroomsstairs", &climbing!("backroomsstairs", 0.25f, SpawnCheck.skipped)),
    NamedScript("structure/backroomsworld", &structureBackroomsWorld),
    NamedScript("structure/backroomsworlds", &structureBackroomsInWorlds),
    NamedScript("structure/chain", &structureChain),
    NamedScript("structure/city", &structureCity),
    NamedScript("structure/bastion", &structureBastion),
    NamedScript("structure/endless", &structureEndless),
    NamedScript("structure/park-gate", &parks.walkIn),
    NamedScript("structure/park-kinds", &parks.parkKinds),
    NamedScript("structure/service-door", &cityservice.intoRoom),
    NamedScript("structure/service-rooms", &cityservice.roomsFound),
    NamedScript("structure/service-hollow", &cityservice.outOfHollow),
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
    NamedScript("ship/power-rooms", &shipPowerRooms),
    NamedScript("ship/power-lever", &shipPowerLever),
    NamedScript("ship/doors", &shipDoors),
    NamedScript("tags/reader", &tagsReader),
    NamedScript("trunk/weight-bands", &trunkWeightBands),
    NamedScript("ship/pivot-rooms", &shipPivotRooms),
    NamedScript("structure/twoedges", &structureTwoEdges),
    NamedScript("structure/cavenetwork", &structureCaveNetwork),
    NamedScript("structure/cavewalk", &structureCaveWalk),
    NamedScript("structure/cavefloor", &structureCaveFloor),
    NamedScript("structure/mouthsinkhole", &caveMouth!("sinkhole", "A sinkhole entrance is a slot cut into the ground whose floor slopes down one side and back down the other: a body walks down it from the open into a passage of the network and comes back up.")),
    NamedScript("structure/mouthtunnel", &caveMouth!("tunnel", "A tunnel entrance is a level way into a slope: from the low ground a body walks into the hill, down the ramp inside into a passage of the network, and comes back out.")),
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
    NamedScript("structure/straight", &straightFlight!(STRAIGHT_SCENE)),
    NamedScript("structure/hall", &risen!("stair hall plain city one-way", 1.5f, "base:concrete", "the stair hall's landing")),
    NamedScript("structure/paired", &risen!("stair paired plain city one-way", 1.5f, "base:concrete", "the paired connector's landing")),
    NamedScript("structure/stacked", &risen!("stair tower backrooms city one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stackedrooms", &risen!("stair tower backrooms backrooms one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stairs", &climbing!("tower", 2.5f, SpawnCheck.skipped)),
    NamedScript("structure/tower", &structureTower),
    NamedScript("structure/footpath", &structureFootpath),
    NamedScript("structure/tripcity", &roundTrip!("stair tower plain city round-trip", Place.risenCity)),
    NamedScript("structure/tripwild", &roundTrip!("stair tower plain wild round-trip", Place.risenWilds)),
    NamedScript("structure/triprooms", &roundTrip!("stair tower plain backrooms round-trip", Place.risenBackrooms)),
    NamedScript("structure/tripstacked", &roundTrip!("stair tower backrooms backrooms round-trip")),
    NamedScript("structure/tripcities", &roundTrip!("stair tower city city round-trip")),
    NamedScript("structure/tripwildwild", &roundTrip!("stair tower wild wild round-trip")),
    NamedScript("structure/tripstraight", &straightFlight!("stair straight plain wild round-trip")),
    NamedScript("structure/straightreach", &straightReach),
    NamedScript("structure/tripstraightcity", &straightFlight!("stair straight city city round-trip")),
    NamedScript("structure/triphall", &roundTrip!("stair hall city city round-trip")),
    NamedScript("structure/triphallwild", &roundTrip!("stair hall wild wild round-trip")),
    NamedScript("structure/triphallcity", &roundTrip!("stair hall wild city round-trip")),
    NamedScript("structure/trippaired", &roundTrip!("stair paired wild backrooms round-trip")),
    NamedScript("structure/trippairedwild", &roundTrip!("stair paired wild wild round-trip")),
    NamedScript("structure/triphallcitywild", &roundTrip!("stair hall city wild round-trip")),
    NamedScript("structure/triptowerwildcity", &roundTrip!("stair tower wild city round-trip")),
    NamedScript("structure/triptowerwildrooms", &roundTrip!("stair tower wild backrooms round-trip")),
    NamedScript("structure/triptowercitywild", &roundTrip!("stair tower city wild round-trip")),
    NamedScript("structure/triptowercityrooms", &roundTrip!("stair tower city backrooms round-trip")),
    NamedScript("structure/triptowerroomswild", &roundTrip!("stair tower backrooms wild round-trip")),
    NamedScript("structure/triptowerroomscity", &roundTrip!("stair tower backrooms city round-trip")),
    NamedScript("structure/trippairedwildcity", &roundTrip!("stair paired wild city round-trip")),
    NamedScript("structure/trippairedcitywild", &roundTrip!("stair paired city wild round-trip")),
    NamedScript("structure/trippairedcities", &roundTrip!("stair paired city city round-trip")),
    NamedScript("structure/trippairedcityrooms", &roundTrip!("stair paired city backrooms round-trip")),
    NamedScript("structure/trippairedroomswild", &roundTrip!("stair paired backrooms wild round-trip")),
    NamedScript("structure/trippairedroomscity", &roundTrip!("stair paired backrooms city round-trip")),
    NamedScript("structure/trippairedrooms", &roundTrip!("stair paired backrooms backrooms round-trip")),
    NamedScript("structure/triplibrary", &roundTrip!("risenlibrary")),
    NamedScript("structure/triplibraries", &roundTrip!("stackedlibraries")),
    NamedScript("structure/treetrunk", &structureTreetrunk),
    NamedScript("structure/wild", &risen!("stair tower plain wild one-way", 2.0f, "base:concrete", "the connector's landing")),
    NamedScript("structure/caves", &structureCaves),
    NamedScript("structure/caveskin", &cavesSkin),
    NamedScript("structure/sinkhole", &structureSinkhole),
    NamedScript("structure/well", &structureWell),
    NamedScript("structure/vaultwell", &structureVaultWell),
    NamedScript("structure/citycaves", &caveStack!("city", 2.85f, "caves:fluorite", "base:silty-loam", "Under a city the caves three edges down are crystal caves: glowing fluorite lights the chamber a well passes there, and none of the loam an open cave has at that depth lies in it.")),
    NamedScript("structure/backroomscaves", &caveStack!("backrooms", 3.85f, "base:lava", "base:glass", "Under the backrooms the caves four edges down are a boiler room: lava lies in the chamber a well passes there, and none of the glass beams an open cave has at that depth.")),
    NamedScript("structure/vaultscaves", &caveStack!("vaults", 2.85f, "base:ferric-sandstone", "base:silty-loam", "Under the vaults the caves three edges down are a reliquary: ferric sandstone is laid in the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.")),
    NamedScript("structure/wellstair", &structureWellStair),
    NamedScript("structure/wellflight", &wellFlight!("backrooms", "base:concrete")),
    NamedScript("structure/vaultwellflight", &wellFlight!("vaults", "base:marble")),
    NamedScript("structure/citywellflight", &wellFlight!("city", "base:steel")),
    NamedScript("structure/wildwellflight", &wildWellFlight!("base:spruce-wood")),
    NamedScript("structure/latticeflight", &structureLatticeFlight),
    NamedScript("structure/voidflight", &structureVoidFlight),
    NamedScript("structure/voidstairs", &voidStairs),
    NamedScript("structure/voidclimb", &voidClimb),
    NamedScript("worlds/void-way", &voidWay),
    NamedScript("structure/void", &structureVoid),
    NamedScript("structure/maze", &mazes.walkMaze),
    NamedScript("structure/maze-ladder", &mazes.climbMazeLadder),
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
    NamedScript("structure/footprinttrellis", &structureFootprint!("trellis")),
    NamedScript("structure/vaults", &climbing!("vaults", 0.35f, SpawnCheck.checked)),
    NamedScript("structure/vaultshall", &halls.vaultsHall),
    NamedScript("structure/hiddenvaults", &structureHiddenVaults),
    NamedScript("structure/citytunnel", &structureCityTunnel),
    NamedScript("structure/subwaywalk", &structureSubwayWalk),
    NamedScript("structure/subwayreturn", &structureSubwayReturn),
    NamedScript("structure/subwaylines", &structureSubwayLines),
    NamedScript("structure/subwaywell", &structureSubwayWell),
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
    NamedScript("structure/finds", &finds.holdBuried),
    NamedScript("structure/finds-walk", &finds.walkBuried),
    NamedScript("ship/lattice", &shipLattice),
    NamedScript("ship/slow-bands", &shipSlowBands),
    NamedScript("ship/mast", &shipMast),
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
    NamedScript("clone/pace", &clonePace),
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
    NamedScript("creative/visits", &creativeVisits),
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
    NamedScript("tilt/unloaded-clone", &tilt.unloadedClone),
    NamedScript("tilt/unloaded-stone", &tilt.unloadedStone),
    NamedScript("tilt/unloaded-clone-stone", &tilt.unloadedCloneStone),
    NamedScript("escher/descend", &escher.descend),
    NamedScript("escher/ascend", &escher.ascend),
    NamedScript("escher/axis", &escher.axisOpen),
    NamedScript("escher/balcony", &escher.overBalcony),
    NamedScript("canopy/root-island", &canopy.rootIsland),
    NamedScript("canopy/islands", &canopy.islandShare),
    NamedScript("canopy/worlds", &canopyclimb.startInWorlds),
    NamedScript("canopy/climb", &canopyclimb.climbConnector),
    NamedScript("canopy/worlds-climb", &canopyclimb.climbInWorlds),
    NamedScript("zones/ship-spins", &shipSpins),
    NamedScript("escher/worlds", &escher.inWorlds),
    NamedScript("escher/under-backrooms", &escher.onlyUnderBackrooms),
    NamedScript("escher/drop", &escher.dropFromBackrooms),
    NamedScript("escher/staircases", &escher.sownStaircases),
    NamedScript("escher/staircase-door", &escher.intoStaircase),
    NamedScript("escher/three-downs", &escher.threeDownsInEscher),
    NamedScript("canopy/from-start", &canopyclimb.walkFromStart),
    NamedScript("canopy/buildings", &canopy.buildings),
    NamedScript("canopy/ways", &canopy.crossWays),
    NamedScript("canopy/fall", &canopy.fallBeside),
    NamedScript("canopy/trunk-climb", &canopy.climbTrunk),
    NamedScript("canopy/riser-climb", &canopyclimb.climbFromCanopy),
    NamedScript("arbor/balcony", &climbedtrees.crossBalcony),
    NamedScript("arbor/vines", &climbedtrees.deckVines),
    NamedScript("arbor/ladder", &climbedtrees.climbLadder),
    NamedScript("arbor/hut", &climbedtrees.enterDeckHut),
    NamedScript("trees/census", &climbedtrees.treeCensus),
    NamedScript("canopy/risers", &canopyclimb.rareRisers),
    NamedScript("systems/lens-truth", &truths.lensTruth),
    NamedScript("systems/assay", &systems.assay),
    NamedScript("systems/drip", &systems.drip),
    NamedScript("systems/dye", &finishes.dyed),
    NamedScript("systems/makes", &finishes.made),
    NamedScript("systems/signs", &signs.written),
    NamedScript("systems/tap", &systems.tap),
    NamedScript("systems/shears", &systems.shears),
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
    NamedScript("areas/spawn", &areas.spawn),
    NamedScript("areas/copy-room", &areas.copyRoom),
    NamedScript("areas/underground", &areas.underground),
    NamedScript("areas/saved", &areas.saved),
    NamedScript("areas/temple", &areas.temple),
    NamedScript("areas/void-places", &areavoid.voidPlaces),
    NamedScript("areas/void-border", &areavoid.voidBorder),
    NamedScript("areas/ship-walk", &areas.shipWalk),
    NamedScript("areas/city", &areabuildings.cityPlaces),
    NamedScript("areas/backrooms", &areabuildings.backroomsLevels),
    NamedScript("areas/library", &areabuildings.libraryHalls),
    NamedScript("areas/cost", &areas.areaCost),
    NamedScript("areas/finds", &areas.findsPlaces),
    NamedScript("areas/homesteads", &homesteads.homesteads),
    NamedScript("structure/palace-stair", &homesteads.palaceStair),
    NamedScript("structure/towers", &homesteads.climbTowers),
    NamedScript("areas/escher", &areas.escherRoom),
    NamedScript("areas/rising-loop", &areas.staircase!("alwaysup", "staircases:loop-area")),
    NamedScript("areas/three-downs", &areas.staircase!("threedowns", "staircases:hall-area")),
    NamedScript("areas/mobius", &areas.staircase!("mobius", "staircases:mobius-area")),
    NamedScript("areas/layout", &areamap.layout),
    NamedScript("areas/view", &areamap.view),
    NamedScript("areas/lines", &areamap.lines),
    NamedScript("areas/marks", &areamap.marksByKeys),
    NamedScript("areas/marks-mouse", &areamap.marksByMouse),
    NamedScript("areas/rename-typed", &areamap.renameTyped),
    NamedScript("areas/mark-gives-way", &areamap.markGivesWay),
    NamedScript("areas/great-tree", &areatrees.greatTree),
    NamedScript("areas/arbor", &areatrees.arborTree),
    NamedScript("areas/city-buildings", &areabuildings.cityBuildings),
    NamedScript("areas/rooms-forgotten", &areabuildings.roomsForgotten),
    NamedScript("structure/temple", &temples.walkTemples),
    NamedScript("structure/temple-altar", &temples.takenAltar),
    NamedScript("structure/temple-census", &temples.templeCensus),
    NamedScript("structure/temple-votive", &temples.templeVotives),
    NamedScript("votive/mined", &temples.minedVotive),
    NamedScript("votive/rules", &temples.votiveRules),
    NamedScript("votive/earned", &temples.votiveEarned),
    NamedScript("votive/cast", &temples.castVotive),
    NamedScript("clockwork/votive", &clockworks.madeAway),
    NamedScript("clockwork/waits", &clockworks.saysWaiting),
    NamedScript("clockwork/signal", &clockworks.setGoing),
    NamedScript("clockwork/saved", &clockworks.keptInSave),
    NamedScript("clockwork/place", &clockworks.onlyWherePlayerCould),
];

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

enum float DOOR_STAND_LIFT = 0.06f;

Position trunkSpot(ref Script world, SiteFrame up, float x, float y, int height) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
    return walk.columnPosition(world, near, x, y, height % cells);
}

enum int TRUNK_CHECKED_CELLS = 72;
enum int TRUNK_SHELL_LOW = -5;
enum int TRUNK_SHELL_HIGH = 4;
enum int TRUNK_CROSS = TRUNK_SHELL_HIGH - TRUNK_SHELL_LOW + 1;
enum int TRUNK_KEEL_CHECKED_FROM = 252;
enum int TRUNK_KEEL_CHECKED_TO = 276;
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

enum uint TRUNK_LANDINGS = 12;
enum float TRUNK_STAND_X = -2.5f;
enum string WEIGHT_BAND = "ship:weight-band";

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

enum uint SHIP_PIVOT_TURNS = 4;
enum uint SHIP_BACK_TURNS = 2;

enum Branch : ubyte {
    first,
    last,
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

enum int SHIP_KEEL_EDGE = 14;
enum uint SHIP_HEAVY = 2;
enum float SHIP_OUT_X = -22;
enum float SHIP_DOOR_Y = -3;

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

enum uint SHIP_LIGHT = 0;
enum uint SHIP_MIDDLE = 1;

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
    Maybe!Position window = grounds.ensureUnderGround(world, grounds.Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", grounds.BENEATH_EDGES);
    if (window.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
    }
}

enum size_t TUNNEL_HALVES = 2;

void loadTunnel(size_t halves)(ref Script world) {
    world.structure("mouth tunnel");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    if (halves > 0) {
        climb.follow(world, Maybe!size_t.of((stops - 1) * halves / TUNNEL_HALVES));
    }
}

immutable NamedScript[10] LOAD_PLACES = [
    NamedScript("under-spawn", &loadUnderSpawn),
    NamedScript("bottom-rock", &temples.loadBottomRock),
    NamedScript("tunnel-mouth", &loadTunnel!0),
    NamedScript("tunnel-inside", &loadTunnel!1),
    NamedScript("tunnel-end", &loadTunnel!TUNNEL_HALVES),
    NamedScript("climbing", &loadClimbing),
    NamedScript("trunk-ground", &loadTrunkGround),
    NamedScript("links-2", &loadAlong!LOAD_NEAR_LINKS),
    NamedScript("links-10", &loadAlong!LOAD_FAR_LINKS),
    NamedScript("links-40", &loadAlong!LOAD_FARTHEST_LINKS),
];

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

enum int SHIP_HUB_FLOOR = 4;
enum int SHIP_FIRST_CABIN_EDGE = 8;
enum int SHIP_CABIN_EDGES = 12;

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
    Item bar = world.game.named("game:copper-bar");
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.named("base:copper-ore"), 3));
    bool queued = world.game.craft(world.game.recipeNamed(AIR_RECIPE));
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
        double usual = secondsOf(world, AIR_RECIPE);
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
    double usual = secondsOf(world, AIR_RECIPE);
    Maybe!double taken = secondsToSmelt(world);
    double seconds = 0;
    if (taken.exists) {
        seconds = taken.value;
    }
    world.link(Topic.structures, Topic.crafting, "In a Monu's trunk a furnace works at its usual pace, whatever the air outside.", held.hold == Hold.declared && burn == 1 && taken.exists && fabs(seconds - usual) <= AIR_SECONDS_SLACK, Measure.of("seconds to smelt on the ground", usual), Measure.of("seconds to smelt in the trunk", seconds));
}

enum uint GIVEN_BLOCKS = 3;

enum float IDEAL_RISE = 0.085f;
enum double AHEAD_DEGREES = 30;
enum double MINING_SLACK_SECONDS = 0.2;
enum uint STATION_SLOT = HOTBAR_SLOTS - 1;
enum string CHARRING = "game:charring";
enum string PRESS_DOSE = "pharmacology:press-dose";
enum string PRESS_EXTRACT = "pharmacology:press-extract";
enum string WORKBENCH_STATION = "game:workbench-station";

enum uint LEAVES_SLOT = 2;

enum uint MENU_WIDTH = 1280;
enum uint MENU_HEIGHT = 720;

uint hotspotsOf(ref const Hud hud, UiKind kind) {
    uint count = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind) {
            count += 1;
        }
    }
    return count;
}

enum string PLANKS_RECIPE = "game:planks";

enum float LEAST_FREE_FRACTION = 0.8f;

immutable uint[2][5] SCREEN_SIZES = [[640, 360], [1280, 720], [1920, 1080], [720, 720], [1080, 1080]];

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
        if (hud.overruns.cuts > 0 || hud.overruns.strays > 0 || overlapping > 0 || hud.overruns.semicolons > 0) {
            broken += 1;
            world.fail("screen %u station %u added %u at %ux%u: %u texts cut (first: %s), %u points off the window, %u controls overlapping, %u texts with a semicolon (first: %s)", cast(uint) world.game.screen, cast(uint) world.game.workstation.id, world.game.addedScreen, size[0], size[1], hud.overruns.cuts, hud.overruns.first.ptr, hud.overruns.strays, overlapping, hud.overruns.semicolons, hud.overruns.punctuated.ptr);
        }
    }
}

struct Bench {
    ChunkId chunk;

    BlockSpot set(ref Script world, Cell at, string name) {
        Material material = world.game.materialNamed(name);
        Placement spot = Placement(chunk, at);
        world.check(world.game.world.setVoxel(chunk, at, material), "could not set a block on the test bench");
        world.game.settlePlaced(Stack(world.game.named(name), 1), material, spot, Placer.init);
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

enum float LEAST_RISE_FRACTION = 0.97f;
enum float LEAST_WALKED_FRACTION = 0.95f;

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

enum double WALL_PUSH_SECONDS = 2.5;

void landed(alias view)(ref Script world) {
    view(world);
    if (!world.isFailed) {
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
}

uint solidCellsAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(0));
    SolidProbe probe = SolidProbe(world.game.bodySolid());
    visitCells(world.game.world.graph, at, Length(0), probe);
    return probe.solidCells;
}

void dive(ref Script world, float edges) {
    world.mode(MovementMode.noclip);
    world.press(edges * world.game.world.graph.view.edgeOf() / walk.NOCLIP_SPEED, Key.sink);
}

SweepPath nthSweep(ref Script world, uint wanted) {
    structureNearStart(world);
    const(Blueprint)* blueprint = &world.game.world.graph.structures.blueprint;
    SweepPath found;
    uint seen = 0;
    uint tile = 0;
    while (seen <= wanted && tile < blueprint.tiles.length) {
        if (isSweepTile(blueprint.tiles[tile])) {
            found.release();
            found = flightPath(world, tile);
            if (found.stops.length >= LEAST_SWEEP_STOPS) {
                seen += 1;
            }
        }
        tile += 1;
    }
    return found;
}

void highestHook(ref Script world, void* context) {
    float* highest = cast(float*) context;
    *highest = higherOf(*highest, world.altitude().value);
}

size_t stopCount(ref Script world) {
    size_t count = 0;
    while (world.routeWaypoint(count + 1).exists) {
        count += 1;
    }
    return count;
}

bool toldSince(ref Script world, Told told, Time since) {
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == NoteKind.written && world.game.notes.ptr[index].code == told && world.game.notes.ptr[index].at >= since)) {
        index += 1;
    }
    return index < world.game.notes.length;
}

uint sightTitled(ref Script world, const(char)[] title) {
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != title) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "the world declares no sight called %.*s", cast(int) title.length, title.ptr);
    return index;
}

Signal letterSignal(char letter) {
    return Signal(letter - 'a' + 1);
}

bool isShowing(ref Script world, BlockSpot at, string name) {
    Maybe!Material shown = world.game.materialAt(at.chunk, at.cell);
    return shown.exists && shown.value == world.game.materialNamed(name);
}

void signalsLogic(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), "game:lever");
        bench.set(world, Cell(2, 3, 3), "game:thin-wire");
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), "game:logic-block");
        bench.set(world, Cell(4, 3, 3), "game:thin-wire");
        BlockSpot after = bench.set(world, Cell(5, 3, 3), "game:thin-wire");
        BlockSpot lamp = bench.set(world, Cell(6, 3, 3), "game:signal-lamp");
        BlockSpot door = bench.set(world, Cell(5, 4, 3), "game:signal-door");
        writeLine(world, logic, 0, "b = a + 2");
        writeLine(world, logic, 1, "c = b * b");
        writeLine(world, lamp, 0, "b > 2");
        writeLine(world, door, 0, "c = 9");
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
        bench.set(world, Cell(3, 3, 3), "game:thin-wire");
        bench.set(world, Cell(4, 3, 3), "game:thin-wire");
        BlockSpot ones = bench.set(world, Cell(3, 4, 3), "game:signal-display");
        BlockSpot tens = bench.set(world, Cell(3, 2, 3), "game:signal-display");
        BlockSpot hundreds = bench.set(world, Cell(4, 4, 3), "game:signal-display");
        writeLine(world, logic, 0, "b = a * 99");
        writeLine(world, logic, 1, "c = 42 - b");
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
        uint before = world.game.inventory.countOf(world.game.named("game:signal-display"));
        world.game.world.setVoxel(ones.chunk, coordsOfBlock(world.game, ones), Material.none);
        world.game.collectBroken(world.game.inventory, ones.chunk, ones.cell, broken);
        world.claim(Topic.signals, "A display gives back a blank display whatever it shows.", world.game.inventory.countOf(world.game.named("game:signal-display")) == before + 1);
    }
}

void signalsColors(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), "game:lever-on");
        BlockSpot red = bench.set(world, Cell(2, 3, 3), "game:thin-wire");
        BlockSpot green = bench.set(world, Cell(2, 4, 3), "game:thick-wire");
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), "game:logic-block");
        BlockSpot blue = bench.set(world, Cell(4, 3, 3), "game:dotted-wire");
        BlockSpot second = bench.set(world, Cell(5, 3, 3), "game:lever");
        writeLine(world, logic, 0, "b = a");
        world.wait(0.2);
        Signal a = letterSignal('a');
        Signal b = letterSignal('b');
        world.claim(Topic.signals, "Wires with different lines on them that touch do not share signals.", signalAt(world.game, red, a) == 1 && signalAt(world.game, green, a) == 0, Measure.of("on the wire given a lever", signalAt(world.game, red, a)), Measure.of("on the other wire beside it", signalAt(world.game, green, a)));
        int bothWays = signalAt(world.game, red, b) + signalAt(world.game, blue, b);
        actAt(world, logic, &turnHeard, wireIndex(world, "game:dotted-wire"));
        actAt(world, logic, &turnSent, wireIndex(world, "game:thin-wire"));
        turnAt(world, second);
        world.wait(0.2);
        int carried = signalAt(world.game, blue, b);
        int back = signalAt(world.game, red, b);
        int unheard = signalAt(world.game, red, a);
        world.claim(Topic.signals, "A logic block hears and sends on every kind of wire touching it until it is told otherwise; hearing thin and sending only on dotted, it carries a signal one way, and what is given on the dotted wire does not reach the thin one through it.", bothWays == 2 && carried == 1 && back == 0 && unheard == 1, Measure.of("on thin and dotted while it hears and sends on both", bothWays), Measure.of("on dotted", carried), Measure.of("back on thin", back), Measure.of("a on thin with a second lever on dotted", unheard));
        world.check(isShowing(world, lever, "game:lever-on"), "a lever turned by itself");
    }
}

void signalsTyped(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        bench.set(world, Cell(1, 3, 3), "game:lever-on");
        BlockSpot logic = bench.set(world, Cell(2, 3, 3), "game:logic-block");
        BlockSpot after = bench.set(world, Cell(3, 3, 3), "game:thin-wire");
        world.game.machine = logic.chunk;
        world.game.machineCell = logic.cell;
        openSignals(world.game);
        Controls controls = Controls.make(world.game.linkage.extras);
        Hud hud;
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "A logic block's screen, its lines, the wires it hears and sends on and how to write a line, fits at every size.", broken == 0, Measure.of("that overran", broken));
        hud.build(world.game, controls, 1920, 1080);
        UiAction wanted = actOn(&addRule, 0);
        Maybe!UiAction found;
        foreach (ref spot; hud.hotspots.slice()) {
            if (spot.action == wanted) {
                found = Maybe!UiAction.of(spot.action);
            }
        }
        world.check(found.exists, "the logic block's screen offers no rule to add");
        if (found.exists) {
            immutable string[5] lines = ["1 + a * 3", "(1 + a) * 3", "c > 2 and b < 2 or a", "not c > 2", "a +"];
            foreach (index, line; lines) {
                uint rule = cast(uint) index;
                world.game.apply(actOn(&addRule, 0), Click.primary);
                world.game.apply(actOn(&setField, fieldOf(rule, RulePart.sent)), Click.primary);
                measureFit(world, hud, controls, broken);
                world.game.apply(actOn(&writeLetter, rule + 1), Click.primary);
                world.game.apply(actOn(&setField, fieldOf(rule, RulePart.worth)), Click.primary);
                world.game.apply(actOn(&eraseWord, 0), Click.primary);
                foreach (typed; line) {
                    typeText(world.game, typed);
                }
                measureFit(world, hud, controls, broken);
                controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
            }
            world.game.apply(actOn(&addRule, 0), Click.primary);
            keepField(world.game, fieldOf(5, RulePart.sent), Label.of("g"));
            keepField(world.game, fieldOf(5, RulePart.worth), Label.of("a * 5"));
            keepField(world.game, fieldOf(5, RulePart.when), Label.of("c > 2"));
            world.wait(0.2);
            int met = signalAt(world.game, after, letterSignal('g'));
            keepField(world.game, fieldOf(5, RulePart.when), Label.of("c > 9"));
            world.wait(0.2);
            int unmet = signalAt(world.game, after, letterSignal('g'));
            measureFit(world, hud, controls, broken);
            world.claim(Topic.signals, "A rule sends its value only while its condition is true, and nothing otherwise.", met == 5 && unmet == 0, Measure.of("while true", met), Measure.of("while not", unmet));
            world.claim(Topic.screens, "The rules of a logic block fit at every size while each part of them is written.", broken == 0, Measure.of("that overran", broken));
            world.game.closeScreen();
            world.wait(0.2);
            int product = signalAt(world.game, after, letterSignal('b'));
            int grouped = signalAt(world.game, after, letterSignal('c'));
            int either = signalAt(world.game, after, letterSignal('d'));
            int denied = signalAt(world.game, after, letterSignal('e'));
            int unfinished = signalAt(world.game, after, letterSignal('f'));
            world.claim(Topic.signals, "Lines typed on a logic block's screen are read as arithmetic is written: * before +, brackets first, comparisons before not, and before or, and a line that is not finished makes nothing.", product == 4 && grouped == 6 && either == 1 && denied == 0 && unfinished == 0, Measure.of("from b = 1 + a * 3", product), Measure.of("from c = (1 + a) * 3", grouped), Measure.of("from d = c > 2 and b < 2 or a", either), Measure.of("from e = not c > 2", denied), Measure.of("from f = a +", unfinished));
        }
        hud.release();
    }
}

enum double SLEEP_SECONDS = 4;

void signalsAsleep(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), "game:logic-block");
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), "game:thin-wire");
        writeLine(world, logic, 0, "c = c + 1");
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

void actAt(ref Script world, BlockSpot at, Act act, uint index) {
    world.game.machine = at.chunk;
    world.game.machineCell = at.cell;
    world.game.apply(actOn(act, index), Click.primary);
}

uint wireIndex(ref const Script world, string name) {
    const(Material)[] wires = world.game.tables.signals.wires.slice();
    uint index = 0;
    while (index < wires.length && wires[index] != world.game.materialNamed(name)) {
        index += 1;
    }
    assert(index < wires.length);
    return index;
}

void signalsSettings(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Item dirt = world.game.named("base:dirt");
        Item sand = world.game.named("base:sand");
        Signal ofDirt = signalOfItem(dirt);
        BlockSpot from = bench.set(world, Cell(1, 5, 6), "game:chest");
        bench.set(world, Cell(2, 5, 6), "game:pipe-inlet");
        bench.set(world, Cell(3, 5, 6), "game:pipe");
        BlockSpot valve = bench.set(world, Cell(4, 5, 6), "game:pipe");
        bench.set(world, Cell(5, 5, 6), "game:pipe");
        bench.set(world, Cell(6, 5, 6), "game:pipe-outlet");
        BlockSpot into = bench.set(world, Cell(7, 5, 6), "game:chest");
        BlockSpot red = bench.set(world, Cell(7, 6, 6), "game:thin-wire");
        BlockSpot green = bench.set(world, Cell(7, 4, 6), "game:thick-wire");
        BlockSpot gate = bench.set(world, Cell(4, 6, 6), "game:dotted-wire");
        BlockSpot lever = bench.set(world, Cell(4, 7, 6), "game:lever");
        BlockSpot other = bench.set(world, Cell(4, 4, 6), "game:cored-wire");
        bench.set(world, Cell(4, 3, 6), "game:lever-on");
        BlockSpot[2] set = [into, valve];
        foreach (at; set) {
            world.game.closeScreen();
            world.game.machine = at.chunk;
            world.game.machineCell = at.cell;
            openSignals(world.game);
            Hud hud;
            Controls controls = Controls.make(world.game.linkage.extras);
            uint broken = 0;
            measureFit(world, hud, controls, broken);
            world.claim(Topic.screens, "The circuit settings of a chest and of a pipe fit at every size.", broken == 0, Measure.of("that overran", broken));
            hud.release();
            world.game.closeScreen();
        }
        fillChest(world, into, dirt, KEPT);
        actAt(world, into, &chooseReads, Reads.contents);
        world.wait(0.2);
        world.claim(Topic.signals, "A chest told to read out what it holds gives it to the wires touching it, of every kind.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == KEPT, Measure.of("held", KEPT), Measure.of("on the thin wire", signalAt(world.game, red, ofDirt)), Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        actAt(world, into, &turnSent, wireIndex(world, "game:thick-wire"));
        world.wait(0.2);
        world.claim(Topic.signals, "A block told not to send on a kind of wire sends nothing on it.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        writeLine(world, valve, 0, "a > 0");
        writeLine(world, valve, 1, "dirt");
        actAt(world, valve, &turnHeard, wireIndex(world, "game:cored-wire"));
        actAt(world, valve, &chooseReads, Reads.passing);
        actAt(world, valve, &turnSent, wireIndex(world, "game:cored-wire"));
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
        world.claim(Topic.pipes, "A pipe with a condition carries nothing while it does not hold, by the kinds of wire it was told to hear, and only the item it was told to let in.", shut == KEPT && open == KEPT + MOVED && countIn(world, into, sand) == 0, Measure.of("in the far chest while shut", shut), Measure.of("while open", open), Measure.of("of another item", countIn(world, into, sand)));
        world.claim(Topic.signals, "A pipe told to read out each item as it passes gives one tick of signal for each.", passed >= MOVED && signalAt(world.game, gate, ofDirt) == 0 && signalAt(world.game, other, ofDirt) == 0, Measure.of("items", MOVED), Measure.of("steps a signal was seen on", passed));
        writeLine(world, into, TAKES_LINE, "dirt < 8");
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
        foreach (id; 0 .. world.game.crafting.items.itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        SIGNALS.read(world.game, blocks.bytes.slice(), remap);
        SETTINGS.read(world.game, settings.bytes.slice(), remap);
        world.wait(0.2);
        world.link(Topic.saves, Topic.signals, "What a block reads out and the kinds of wire it hears and sends on are in the save.", signalAt(world.game, red, ofDirt) == open && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the thin wire", signalAt(world.game, red, ofDirt)), Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        blocks.bytes.release();
        settings.bytes.release();
        remap.release();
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
    mesher.setup(graph.layout.dimension, graph.materials);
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
        if (beside.exists && !world.game.tables.signals.isSignalBlock(beside.value.material)) {
            world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, Material.none);
        }
    }
    world.check(world.game.world.setVoxel(at.chunk, at.coords, world.game.materialNamed(name)), "could not lay a wire");
}

void signalsMarks(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Placement middle = Placement(bench.chunk, Cell(5, 5, 5));
        layInAir(world, middle, "game:thin-wire");
        uint[5] seen;
        seen[0] = joinsOn(world, middle).all;
        immutable Cell[4] arms = [Cell(4, 5, 5), Cell(6, 5, 5), Cell(5, 4, 5), Cell(5, 6, 5)];
        bool right = seen[0] == 0;
        foreach (laid, arm; arms) {
            layInAir(world, Placement(bench.chunk, arm), "game:thin-wire");
            FaceJoins joins = joinsOn(world, middle);
            uint most = 0;
            foreach (count; joins.counts[0 .. joins.faces]) {
                most = higherOf(most, count);
            }
            seen[laid + 1] = most;
            right = right && most == laid + 1 && joins.faces == MOST_FACES - laid - 1;
        }
        world.claim(Topic.signals, "The mark on a wire runs to each side where a wire of its kind lies beside it: none alone, then an end, a line, a T and a cross as the sides fill.", right, Measure.of("alone", seen[0]), Measure.of("one beside it", seen[1]), Measure.of("two", seen[2]), Measure.of("three", seen[3]), Measure.of("four", seen[4]));
        layInAir(world, Placement(bench.chunk, arms[3]), "game:thick-wire");
        FaceJoins mixed = joinsOn(world, middle);
        world.claim(Topic.signals, "The mark on a wire does not run to a wire of another kind.", mixed.counts[0] <= 3 && mixed.counts[1] <= 3, Measure.of("sides it runs to", mixed.counts[0]));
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
                layInAir(world, near, "game:thin-wire");
                layInAir(world, far.value.at, "game:thin-wire");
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

enum int COUNTED_SECONDS = 2;

void signalsCounter(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), "game:logic-block");
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), "game:thin-wire");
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
    world.game.storeInto(world.game.chests.ptr[index].held, Stack(item, count));
}

enum uint MOVED = 5;
enum uint MORE = 20;
enum uint KEPT = 8;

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
            fillChest(world, from, world.game.named("base:dirt"), 1);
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
        Item dirt = world.game.named("base:dirt");
        Item sand = world.game.named("base:sand");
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
        bench.set(world, Cell(7, 4, 6), "game:thin-wire");
        bench.set(world, Cell(8, 4, 6), "game:tally");
        writeLine(world, outlet, 0, "dirt < 8");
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
        foreach (id; 0 .. world.game.crafting.items.itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        PIPES.read(world.game, writer.bytes.slice(), remap);
        writer.bytes.release();
        remap.release();
        world.link(Topic.saves, Topic.pipes, "Items on their way through pipes are in the save.", world.game.pipes.parcels.length == parcels && world.game.pipes.inlets.length == 1, Measure.of("items in the pipes", parcels));
        uint before = world.game.inventory.countOf(dirt);
        Item pipe = world.game.named("game:pipe");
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
    BeaconSighting seen = world.game.sightingOfPosition(there);
    Vec3!float toward = seen.direction;
    bool finite = !isNan(toward.x + toward.y + toward.z) && fabs(toward.x + toward.y + toward.z) < float.infinity;
    world.claim(Topic.navigation, "A place however far off still has a true distance and a direction: one 150 edges straight ahead reads as 150 edges away.", finite && fabs(seen.distance.value - expected) < FAR_PLACE_AGREES * expected, Measure.of("shown", seen.distance.value), Measure.of("true", expected));
}

void airPlain(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Air air = airAround(world.game);
    double usual = secondsOf(world, AIR_RECIPE);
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
    world.press(under / walk.NOCLIP_SPEED, Key.sink);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.step();
    double fallen = 0;
    while (!world.isFailed && !world.isOnGround() && fallen < WORLDS_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    const(char)[] floor = walk.nameOf(world, walk.lookBelow(world));
    world.claim(Topic.falls, "In Worlds a body let go in the open under the crust below where the world starts comes to rest, on something that hangs there or on the bottom rock, and keeps everything it held.", world.isOnGround() && world.altitude().value < start && world.game.inventory == before, Measure.of("let go this far under the ground", -start), Measure.of("came to rest this far under it", -world.altitude().value), Measure.of("seconds falling", fallen), Measure.of("standing on", floor));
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
    StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, pick));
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
    const(Worlds)* worlds = world.game.plugins;
    uint started = 0;
    uint wanted = worlds.worldCount();
    uint index = 0;
    while (index < worlds.worldCount() && !world.isFailed) {
        startAndGenerate(world, WorldPick(index, PickKind.world), worlds.worldNameAt(index), started);
        index += 1;
    }
    uint scene = 0;
    while (scene < worlds.sceneCount() && !world.isFailed) {
        const(Parameter)[] parameters = worlds.sceneParametersAt(scene);
        uint picks = picksOf(parameters);
        wanted += picks;
        uint number = 0;
        while (number < picks && !world.isFailed) {
            startAndGenerate(world, WorldPick(scene, PickKind.scene, pickNumbered(parameters, number)), worlds.sceneNameAt(scene), started);
            number += 1;
        }
        scene += 1;
    }
    world.claim(Topic.structures, "Every world and every scene the menu offers, with every choice a scene takes, starts and generates the chunks around the body.", started == wanted, Measure.of("started", started), Measure.of("offered", wanted));
}

enum string SPAWN_WORLD = "worlds";
enum string SPAWN_START = "Ochre";
enum string SPAWN_GROUND = "ship:ochre";
enum double SPAWN_SETTLE_SECONDS = 2;

void worldsSpawnPoint(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.survival;
    world.game.openScreen(Screen.newWorld);
    uint chosen = 0;
    while (chosen < world.game.plugins.worldCount() && world.game.plugins.worldNameAt(chosen) != SPAWN_WORLD) {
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
        StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, world.game.worlds.picked.value));
        world.check(!problem.isPresent, "%s", problem.text.ptr);
        if (!world.isFailed) {
            world.wait(SPAWN_SETTLE_SECONDS);
            KindTag under = nearestGroundTag(world.game);
            float fromHome = world.game.sightingOfPosition(world.game.marks.ptr[0].at).distance.value;
            world.claim(Topic.navigation, "A new world can start somewhere other than where the world itself starts: chosen on the new-world screen, a start at Ochre puts a survival body on the Ochre moon, and the mark of the start is there.", under == KindTag.of(tagNamed(SPAWN_GROUND)) && world.game.mode == MovementMode.walk && fromHome < SPAWN_HOME_REACH, Measure.of("starts offered", world.game.worlds.starts.length), Measure.of("this far from home after settling", fromHome));
        }
    }
}

enum float SPAWN_HOME_REACH = 0.5f;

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
        world.press(world.timestep.value, Key.jump);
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
    world.claim(Topic.gravity, "Every zone of the Ship spins: its cabins, hinges, cables and trunk declare their down as spinning, so turning fast there turns the stomach.", spinning > 0 && still == 0, Measure.of("spinning zones", spinning), Measure.of("still zones", still));
}

enum double STRIP_WAIT_SECONDS = 600;

float jumpRise(ref Script world, Position stand) {
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float rest = world.altitude().value;
    float highest = rest;
    world.onStep(StepHook(&highestHook, &highest));
    world.press(world.timestep.value, Key.jump);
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
    world.game.store(Stack(world.game.named("pharmacology:motion-strip"), 1));
    world.material(1);
    bool used = world.interact();
    float steady = slidingAfter(world, SICK_FAST_SECONDS);
    float lower = jumpRise(world, stand);
    uint left = world.game.inventory.countOf(world.game.named("pharmacology:motion-strip"));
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
    Time slow = world.game.breakTimeOf(world.game.materialNamed(CONDITIONING_STONE));
    world.wait(SICK_PASSES_SECONDS);
    float used = conditionedAfter(world, CONDITIONING_WAIT_SECONDS);
    float later = slidingAfter(world, SICK_FAST_SECONDS);
    Time quicker = world.game.breakTimeOf(world.game.materialNamed(CONDITIONING_STONE));
    float expected = 1 - cast(float) exp(-world.game.time.value / 480);
    float elsewhere = world.game.conditioning.at(HEAVY_ZONE_WEIGHT);
    world.claim(Topic.perception, "Turnsick is at its worst in the first minutes at a weight and fades as the body gets used to it; another weight is still new.", used > 0.5f && later < fresh / 2 && elsewhere == 0, Measure.of("sliding at first", fresh), Measure.of("sliding ten minutes on", later), Measure.of("used to 1.4", used), Measure.of("used to 1.8", elsewhere));
    world.link(Topic.gravity, Topic.blocks, "In a spun place heavier than a ground, mining is slow until the body is used to the weight.", quicker < slow, Measure.of("seconds for granite at first", slow.value), Measure.of("ten minutes on", quicker.value));
    world.check(fabs(used - expected) < CONDITIONED_AGREES, "after %.0f seconds the body is %.3f used to the weight, and the time says %.3f", world.game.time.value, used, expected);
    float bare = gainedStanding(world, stand);
    Maybe!BlockSpot floor = spotAt(world.game, world.game.underFoot());
    world.check(floor.exists, "found no block under the standing body");
    if (!world.isFailed) {
        world.game.world.setVoxel(floor.value.chunk, coordsOfBlock(world.game, floor.value), world.game.materialNamed("ship:track"));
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
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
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
    world.press(FLOAT_PUSH_SECONDS, Key.jump);
    world.wait(FLOAT_STEER_SECONDS);
    float coasted = driftOf(world);
    world.game.placeAt(floor, Length(0));
    world.wait(FLOAT_SETTLE_SECONDS);
    world.press(FLOAT_PUSH_SECONDS, Key.jump);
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
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (HEAVY_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float ground = world.altitude().value;
    float highest = ground;
    world.game.toggleRecording();
    world.wait(JUMP_RECORD_LEAD);
    world.onStep(StepHook(&highestHook, &highest));
    world.press(world.timestep.value, Key.jump);
    world.wait(JUMP_RECORD_TAIL);
    world.onStep(StepHook.init);
    world.game.toggleRecording();
    float recorded = highest - ground;
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (LIGHT_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.check(placeSpool(world, world.game.writtenSpool(0)) && world.game.clones.length == 1, "could not set the spool down in the light zone");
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
    world.claim(Topic.navigation, "There is no route until the player asks for one.", !world.game.leading.exists && !world.game.route().exists);
    world.game.leadToNextMark();
    float said = world.game.route().value.distance.value;
    world.claim(Topic.navigation, "Asked once, the map leads to where the player started, and the distance it shows is the true distance there.", world.game.leading == MaybeIndex!uint.of(0) && fabs(said - away) < ROUTE_AGREES, Measure.of("away", away), Measure.of("shown", said));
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
    world.check(world.game.marks.length == 2, "pressing mark beside the start's own left %zu marks", world.game.marks.length);
    world.turn(degrees(120), degrees(0), walk.TURN_SECONDS);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    float away = apartOn(world, world.game.characterState.position, marked);
    float followed = followRoute(world);
    float there = apartOn(world, world.game.characterState.position, marked);
    world.claim(Topic.navigation, "A place the player marks can be led to: with the mark chosen, a body that walks only where the route points arrives at it.", world.game.leading == MaybeIndex!uint.of(1) && there < ROUTE_ARRIVED * 2, Measure.of("out this far", away), Measure.of("seconds following", followed), Measure.of("ended this far from the mark", there));
    world.game.leadToNextMark();
    world.claim(Topic.navigation, "Stepping past the last place turns the route off.", !world.game.leading.exists && !world.game.route().exists);
    world.game.toggleMark();
    world.claim(Topic.navigation, "Marking again while standing on a mark takes it away, and the mark of the start stays.", world.game.marks.length == 1, Measure.of("marks left", world.game.marks.length));
}

enum double PLACE_LANDING_SECONDS = 4;

void worldPlaces(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.reached.clear();
    world.wait(walk.SETTLE_SECONDS);
    size_t atStart = world.game.reached.length;
    uint city = sightTitled(world, "City");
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

enum double USE_LOOK_DOWN = 45;

Material heldAt(ref Script world, BlockSpot spot) {
    return world.game.materialAt(spot.chunk, spot.cell).value;
}

void turnAt(ref Script world, BlockSpot spot) {
    world.check(world.game.turn(spot.chunk, coordsOfBlock(world.game, spot), heldAt(world, spot)), "a block that turns would not turn");
}

enum double ONSET_STEP_SECONDS = 0.5;

enum float HIDDEN_RISE = 1.5f;
enum string HIDDEN_STAIR = "stair hidden plain city one-way";

enum Time DEFAULT_TIMESTEP = Time(0.016f);
enum Time CHOSEN_TIMESTEP = Time(0.02f);
enum float TIMESTEP_TOLERANCE = 1e-6f;
enum float CLOCK_TOLERANCE = 1e-4f;
enum float REST_TOLERANCE = 5e-5f;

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

immutable ubyte[4] SHELF_FRAGMENTS = [1, 3, 5, 6];
immutable uint[4] SHELF_CELLS = [0, 5, 13, 21];

enum float PLAIN_RELIEF = 0.15f;
enum float TALL_RELIEF = 1.0f;

enum uint PRESS_SLOT = HOTBAR_SLOTS - 1;

bool isLastTold(ref Script world, Told told) {
    const(Note)* last = &world.game.notes.ptr[world.game.notes.length - 1];
    return last.kind == NoteKind.written && last.code == told;
}

MaybeIndex!uint slotHolding(ref Script world, Stack kind) {
    uint slot = 0;
    while (slot < SLOT_COUNT && !(!world.game.inventory.slots[slot].isEmpty && world.game.inventory.slots[slot].isSameKind(kind))) {
        slot += 1;
    }
    return MaybeIndex!uint.within(slot, SLOT_COUNT);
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

double secondsOf(ref const Script world, const(char)[] recipe) {
    return world.game.crafting.recipes.ptr[world.game.recipeNamed(recipe)].time.value;
}

immutable int[4] HEADINGS = [0, 90, 180, 270];
enum float CONTACT_SPEED_FRACTION = 0.8f;
enum Heft GROUND_BRED = Heft(10);

enum uint SPOOL_SLOT = 0;
enum double SPOOL_TURN_SECONDS = 0.1;

bool placeSpool(ref Script world, Stack spool) {
    world.game.inventory.slots[SPOOL_SLOT] = spool;
    world.material(SPOOL_SLOT + 1);
    world.turn(degrees(0), degrees(AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    bool placed = world.placeBlock();
    world.step();
    world.turn(degrees(0), degrees(-AHEAD_DEGREES), SPOOL_TURN_SECONDS);
    return placed;
}

float apartOn(ref Script world, Position from, Position to) {
    const(Graph)* graph = &world.game.world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(from.node).value, graph.slotOf(to.node).value) * from.local * Point!float.origin();
    return there.distance(to.local * Point!float.origin());
}
