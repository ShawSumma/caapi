module app.scripts.tests;

import core.math : sqrt;
import core.stdc.math : acos, acosh, atan2, atanhf, ceil, cosf, exp, fabs, floor, fmod, log2, roundf, sin, sinf, sinh, sinhf, sqrtf, tanhf;
import app.caves : CaveCount, UPPER_CAVES, countCaves;
import app.meals : Breadth, MealTally;
import app.script : NamedScript, ONE_SECOND, Script, StepHook, degrees, extractOf, insightNamed, materialNamed, named, recipeNamed, stationNamed, synthesisNamed, upgradeNamed;
import app.scripts.claims : Measure, Place, Topic, Way, claim, link, passage;
import climb = app.scripts.climb;
import walk = app.scripts.walk : Across, ClimbGoal, Motion;
import base.array : Array;
import base.flags : Readiness;
import base.splitmix : SplitMix;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped, higherOf, isNan, lowerOf;
import base.units : Angle, AngularSpeed, Length, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, dot, magnitude, minus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import common.perception : presetNamed;
import client.plugins : sceneCount, sceneNameAt, sceneParametersAt, worldCount, worldNameAt;
import plugins.api.api : Choices, Parameter;
import plugins.game.game : MOST_CHOICES, PickKind, WorldPick;
import client.laws : LawStanding, keepLaws, keptLaws, standingOf;
import client.stencil : STENCIL_MARGIN, STENCIL_SIDE, Stencil;
import plugins.game.plaques : plaqueLaws;
import plugins.game.roles : tagReaderUpgrade;
import plugins.game.tags : Origin, PLACED_BY_YOU, TAG_CAPACITY, Tag, tagOf, tagText;
import base.stdio : printed;
import client.structures : StructureProblem, collectWaitingGrowth, growthProblem, probeBottom;
import plugins.game.clones : COPIES_THAT_STAY, Clone, Tape, Use;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.conditioning : Conditioning;
import plugins.game.catches : Catches, caughtBy;
import plugins.game.stacking : FIELD_SIDE, Field, MOST_FRAMES, REFERENCES, PlateShift = Shift, Reference, addExposure, chooseReference, driftOfFrame, frameOfPlate, plateSeed, stackAt, stackedPlate, subjectOf, trueReference;
import plugins.game.switching : isCard, stepsDone;
import plugins.game.holding : isLookedAt;
import plugins.game.records : Instrument, Reading, gaugeBeside, gaugeReading, hasPartOver, instrumentOf, isLogbook, logbookScreen, noteRow, openDetail, partsInsight, pencilUpgrade, readingOf, shownValue, trimMeter, writeDown;
import plugins.game.records : LogRow, PointShape, Provenance, deriveBetween, drawPoint, fillIn, shapeOf;
import client.structures : ensureRisingTag;
import common.worldgen.horospheres : ensureHorosphereOver;
import plugins.api.api : KindTag;
import plugins.game.roles : glideUpgrade;
import plugins.game.hud : stackName;
import plugins.crafting.items : ItemKind;
import client.tiles : Census, FootprintCount, footprintCensus, footprintTotal;
import client.world : Placement;
import common.character.controller : MovementMode, perpendicularTo;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.content.content : hooks;
import common.graph : Graph, NodeId, ROOT_NODE;
import common.material : MaterialSet, has, lettered, letterings, materialCount, nameHashOf;
import common.node : ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.color : ColorMatrix, SEEN_CHANNELS, Seen;
import common.perception : CHANNEL_COUNT, CHANNEL_NAMES, Channel, DIALS, Perception, REVEAL_ON_LEVEL, Sense, effectiveFor, levelOf, presets, senseNamed;
import plugins.game.game : DialTurn;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import common.worldgen.generation : Worldgen;
import common.worldgen.climate : reliefBound;
import common.worldgen.palette : palette;
import plugins.game.air : Air, BoardReading, CellReading, PLAIN_AIR, airAround, boardReadingOf, cellReadingOf;
import common.worldgen.horospheres : BOTTOM_GAP, BOTTOM_SWING, Gravity, Hold, Horosphere, HorosphereId, HorosphereRef, Horospheres, ROOT, bottomOf,edgeOf, ensureGravityAt, ensureHorosphereHeight, ensurePlaneHeight, ensureUndersideAt, loadedClimateAt;
import common.worldgen.lineage : Heft, LINEAGE_SEEDS, Lineage;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, edgeSitesOf, ensureSiteHash, ensureSiteOrigin, forwarded, moveToLevel, nodeToNode, pathBetween, rootSite, siteOf, sitePlacement, turnSite;
import geometry.cube : Cell;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, mirror;
import geometry.lorentz : Point, Shift = Motion, Vec4;
import plugins.api.api : Material, SitePart, Turn, tagNamed;
import plugins.api.content : Happening;
import plugins.crafting.crafting : IdSet, Insight, Recipe, Station, Upgrade, insights, recipes, stations, upgrades;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Sorting, Stack, isSameKind;
import plugins.crafting.items : Item, itemOf;
import plugins.game.bindings : ACTIONS, Action, Rules;
import plugins.game.config : ClientConfig;
import plugins.game.clones : Taping, deleteClone, toggleRecording, writtenSpool;
import plugins.game.game : AimKind, BeaconSighting, ChunkSupply, Click, CraftKind, DollyStage, FEW_CRAFTS, LABEL_CAPACITY, SIGHT_REFRESH, ZOOM_REACH, oreMaterials, FrameInput, Game, Key, KeyStroke, Mineable, Note, NoteKind, RouteWaypoint, SaveEntry, SaveName, SaveState, Screen, SolidProbe, UiAction, UiKind, UnloadedCount;
import plugins.game.hud : Box, Column, FrameMeter, Growth, Hud, cloneTitle;
import plugins.game.input : Controls, ESCAPE_KEY, Request;
import plugins.game.play : BROKE, Play;
import plugins.game.restart : placeStructure, restartGame, worldgenOf;
import plugins.game.roles : lensItem, spoolItem;
import plugins.game.save : SaveData, SaveHeader, Writer, applyEdits, applyState, entryOf, freshName, latestOf, readGame, writeGame;
import plugins.game.screens : BUILT_IN_CHEATS, CATALOG_SHEET, INVENTORY_SHEET, actOn, cheats, goToPlace, machineScreens, renameClone, sheetCount, sheetNamed;
import plugins.pharmacology.air : AirMix, GAS_COUNT, airOf;
import plugins.pharmacology.breeding : expressionIn, isLiving, productOf;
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
import plugins.pharmacology.wild : cellGenes, speciesGenes;

immutable NamedScript[] TESTS = [
    NamedScript("api", &api),
    NamedScript("demo/growth", &demoGrowth),
    NamedScript("demo/holonomy", &demoHolonomy),
    NamedScript("moon/ground", &moonGround),
    NamedScript("moon/sea", &moonSea),
    NamedScript("moon/oxidant", &moonOxidant),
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
    NamedScript("flat/queue", &flatQueue),
    NamedScript("flat/refund", &flatRefund),
    NamedScript("flat/several", &flatSeveral),
    NamedScript("flat/cancel", &flatCancel),
    NamedScript("flat/sieve", &flatSieve),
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
    NamedScript("gene/harvest", &geneHarvest),
    NamedScript("gene/kept", &geneKept),
    NamedScript("gene/ripening", &geneRipening),
    NamedScript("gene/wild", &geneWild),
    NamedScript("gene/unsorted", &geneUnsorted),
    NamedScript("flat/learning", &flatLearning),
    NamedScript("gene/synthesis", &geneSynthesis),
    NamedScript("gene/compounds", &geneCompounds),
    NamedScript("hidden/climb", &hiddenClimb),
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
    NamedScript("plant/collector", &plantCollector),
    NamedScript("plant/eat", &plantEat),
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
    NamedScript("ui/scenes", &uiScenes),
    NamedScript("ui/fits", &uiFits),
    NamedScript("biology/wild-meals", &biologyWildMeals),
    NamedScript("terrain/shape", &terrainShape),
    NamedScript("perception/eye", &perceptionEye),
    NamedScript("perception/dials", &perceptionDials),
    NamedScript("worlds/every-start",&everyWorldStarts),
    NamedScript("ui/cheats", &uiCheats),
    NamedScript("structure/arbor", &climbing!("arbor", 2.5f, SpawnCheck.checked)),
    NamedScript("structure/arborendless", &structureArborEndless),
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
    NamedScript("plaques/standing", &plaquesStanding),
    NamedScript("tags/reader", &tagsReader),
    NamedScript("records/detail", &recordsDetail),
    NamedScript("records/logbook", &recordsLogbook),
    NamedScript("records/series", &recordsSeries),
    NamedScript("records/summary", &recordsSummary),
    NamedScript("records/trim", &recordsTrim),
    NamedScript("signs/lettering", &signsLettering),
    NamedScript("trunk/numbers", &trunkLandingNumbers),
    NamedScript("ship/pivot-rooms", &shipPivotRooms),
    NamedScript("structure/twoedges", &structureTwoEdges),
    NamedScript("structure/cavenetwork", &structureCaveNetwork),
    NamedScript("structure/lattice", &structureLattice),
    NamedScript("structure/library", &structureLibrary),
    NamedScript("structure/libraryendless", &structureLibraryEndless),
    NamedScript("structure/librarylive", &structureLibraryLive),
    NamedScript("structure/libraryflight", &structureLibraryFlight),
    NamedScript("structure/librarynohole", &structureLibraryNoHole),
    NamedScript("structure/librarypress", &structureLibraryPress),
    NamedScript("structure/librarybench", &structureLibraryBench),
    NamedScript("structure/librarystaff", &structureLibraryStaff),
    NamedScript("structure/palace", &climbing!("palace", 0.35f, SpawnCheck.checked)),
    NamedScript("structure/risen", &risen!("stair tower plain city one-way", 1.5f, "base:concrete", "the risen city's paved lot")),
    NamedScript("structure/road", &structureRoad),
    NamedScript("structure/spiral", &risen!("stair spiral plain city one-way", 1.5f, "base:concrete", "the spiral's landing")),
    NamedScript("structure/drift", &risen!("stair drift plain city one-way", 1.5f, "base:concrete", "the drift's landing")),
    NamedScript("structure/lantern", &risen!("stair lantern plain city one-way", 1.5f, "base:concrete", "the lantern's landing")),
    NamedScript("structure/paired", &risen!("stair paired plain city one-way", 1.5f, "base:concrete", "the paired connector's landing")),
    NamedScript("structure/stacked", &risen!("stair tower backrooms city one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stackedrooms", &risen!("stair tower backrooms backrooms one-way", 1.5f, "base:concrete", "the connector's landing")),
    NamedScript("structure/stairs", &climbing!("tower", 2.5f, SpawnCheck.skipped)),
    NamedScript("structure/grove", &climbing!("grove", 0.6f, SpawnCheck.skipped)),
    NamedScript("structure/spawngrove", &structureSpawnGrove),
    NamedScript("structure/tower", &structureTower),
    NamedScript("structure/trail", &structureTrail),
    NamedScript("structure/tripcity", &roundTrip!("stair tower plain city round-trip", Place.risenCity)),
    NamedScript("structure/tripwild", &roundTrip!("stair tower plain wild round-trip", Place.risenWilds)),
    NamedScript("structure/triprooms", &roundTrip!("stair tower plain backrooms round-trip", Place.risenBackrooms)),
    NamedScript("structure/tripstacked", &roundTrip!("stair tower backrooms backrooms round-trip")),
    NamedScript("structure/tripcities", &roundTrip!("stair tower city city round-trip")),
    NamedScript("structure/tripwildwild", &roundTrip!("stair tower wild wild round-trip")),
    NamedScript("structure/tripspiral", &roundTrip!("stair spiral plain wild round-trip")),
    NamedScript("structure/tripdrift", &roundTrip!("stair drift plain backrooms round-trip")),
    NamedScript("structure/triplantern", &roundTrip!("stair lantern city city round-trip")),
    NamedScript("structure/trippaired", &roundTrip!("stair paired wild backrooms round-trip")),
    NamedScript("structure/trippairedwild", &roundTrip!("stair paired wild wild round-trip")),
    NamedScript("structure/treetrunk", &structureTreetrunk),
    NamedScript("structure/wild", &risen!("stair tower plain wild one-way", 2.0f, "base:concrete", "the connector's landing")),
    NamedScript("structure/caves", &structureCaves),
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
    NamedScript("ship/catches", &shipCatches),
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
    NamedScript("clone/unlimited", &cloneUnlimited),
    NamedScript("clone/mine", &cloneMine),
    NamedScript("clone/place", &clonePlace),
    NamedScript("clone/open", &cloneOpen),
    NamedScript("clone/living", &cloneLiving),
    NamedScript("clone/spool", &cloneSpool),
    NamedScript("clone/breaks-spool", &cloneBreaksSpool),
    NamedScript("lost/route", &lostRoute),
    NamedScript("lost/marks", &lostMarks),
    NamedScript("falls/bottom", &fallsBottom),
    NamedScript("falls/default", &fallsDefault),
    NamedScript("falls/terraces", &fallsSky!("terraces")),
    NamedScript("falls/garden", &fallsSky!("garden")),
    NamedScript("falls/trellis", &fallsSky!("trellis")),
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
        world.check(after.node == before.node && apart < 1e-4f, "the body came back from the save %s, its frame off by %g", textFor(after.node == before.node, "in its node", "in another node"), cast(double) apart);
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
        world.mode(MovementMode.noclip);
        world.game.placeAt(path.ptr[path.length - 2], Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS + walk.SETTLE_SECONDS);
        Position at = world.game.characterState.position;
        float depth = -graph.view.ensurePlaneHeight(ROOT, at);
        float underside = graph.view.ensureUndersideAt(ROOT, at);
        world.claim(Topic.structures, "Near spawn the default world lays a route from a sinkhole's chamber down through its cave tree to a drain: a body let go at the top of that drain's chute falls through it and stands where the rock ends, within half an edge of the underside.", world.isOnGround() && fabs(depth - underside) < FORCED_ROUTE_SLACK_EDGES * edge, Measure.of("stops under the ground", path.length), Measure.of("standing on", walk.nameOf(walk.lookBelow(world))), Measure.of("depth in edges", depth / edge), Measure.of("underside there in edges", underside / edge));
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

enum string WATCH_FIRE = "base:lava";
enum uint WATCH_RINGS = 8;

void structureWatchtower(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(WATCH_FIRE), WATCH_RINGS);
    float above = 0;
    if (found.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        above = world.altitude().value;
    }
    world.claim(Topic.structures, "Watchtowers stand on raised ground in the default world: a watch fire burns at the foot of one within a few hops of spawn, on the surface and not in a cave.", found.exists && above > 0, Measure.of("hops searched", WATCH_RINGS), Measure.of("fire this far above the ground plane", above));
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
enum uint MOST_DRIVES_PER_RECEPTOR = 1;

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
    foreach (ref receptor; body.receptors.slice()) {
        uint count = 0;
        foreach (ref drive; receptorDrives.slice()) {
            if (drive.isOn(receptor)) {
                count += 1;
            }
        }
        if (count > MOST_DRIVES_PER_RECEPTOR) {
            doubled += 1;
        }
    }
    world.claim(Topic.body, "Every effect the engine reads has a receptor of its own in the starter body: each perception channel is driven by at least one receptor type, and no receptor type drives two.", unheard == 0 && doubled == 0, Measure.of("channels", CHANNEL_COUNT), Measure.of("driven by a receptor", driven), Measure.of("receptor types in the body", body.receptors.length), Measure.of("receptors driving more than one", doubled));
}

enum uint WILD_FLOWERS = 27;
enum double FLOWER_WATCH = 30;
enum double FLOWER_TICK = 0.5;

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
        body.advance(driven, REST_TICK);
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
    Graph* graph = &world.game.world.graph;
    return world.game.mutationOddsAt(graph.slotOf(world.game.characterState.position.node).value).value;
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

enum string GROVE_STEP = "base:spruce-wood";
enum uint GROVE_TREADS = 15;
enum float TREAD_BELOW = 0.5f;
enum float TREAD_REACH = 0.1f;

void structureSpawnGrove(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Material step = materialNamed(GROVE_STEP);
    size_t stops = graph.structures.blueprint.route.length;
    uint treads = 0;
    foreach (index; 0 .. stops) {
        SiteFrame site = graph.structures.blueprint.route.ptr[index].site;
        ColumnSpot spot = graph.structures.blueprint.route.ptr[index].spot;
        Position under = walk.columnPosition(world, site, spot.x, spot.y, spot.z - TREAD_BELOW);
        world.game.generateWithin(under, Length(TREAD_REACH));
        Maybe!Material held = walk.generatedAt(world, under);
        if (held.exists && held.value == step) {
            treads += 1;
        }
    }
    world.claim(Topic.structures, "The default world raises a grove of treehouses among its landmarks, and its route climbs the grove's spiral stair: at least as many of its stops stand on spruce treads as the stair has treads below the deck.", treads >= GROVE_TREADS, Measure.of("route stops", stops), Measure.of("stops on a spruce tread", treads), Measure.of("treads below the deck", GROVE_TREADS));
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
    return bottomOf(graph.horospheres.crustOf(ROOT), (*graph).loadedClimateAt(slot, at.local * Point!float.origin()));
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

void cloneWalk(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.toggleRecording();
    Position start = world.game.characterState.position;
    float offGrid = apartOn(world, world.game.onCellCenter(start), start);
    world.claim(Topic.clones, "Recording starts on the voxel grid: the body is set on the center of the cell it stood in, so every clone begins on a cell.", offGrid < CLONE_AGREES, Measure.of("start this far from its cell's center", offGrid));
    world.hold(Key.forward);
    world.step();
    Position firstFrame = world.game.characterState.position;
    world.wait(CLONE_WALK_SECONDS);
    world.release(Key.forward);
    Position walked = world.game.characterState.position;
    world.game.toggleRecording();
    size_t frames = world.game.clones.ptr[0].tape.frames.length;
    foreach (_; 0 .. frames) {
        world.step();
    }
    float apart = apartOn(world, world.game.clones.ptr[0].state.position, walked);
    world.step();
    float back = apartOn(world, world.game.clones.ptr[0].state.position, firstFrame);
    world.claim(Topic.clones, "A clone does what was recorded, through the same physics: at the end of its loop it stands where the player stood when the recording stopped, and then it starts over where the recording began, its first frame taking it where the player's first frame took the player.", world.game.clones.length == 1 && apart < CLONE_AGREES && back < CLONE_AGREES, Measure.of("frames recorded", frames), Measure.of("clone this far from where the player ended", apart), Measure.of("after starting over, this far from the player's first frame", back));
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
    world.claim(Topic.clones, "A recording is as long as the player makes it: it goes on until the record key is pressed again, and the clone's loop is that long.", still == Taping.recording && fabs(lasted - LONG_RECORDING_SECONDS) < LONG_RECORDING_SLACK, Measure.of("seconds recorded", LONG_RECORDING_SECONDS), Measure.of("seconds the clone loops over", lasted));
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
    world.game.inventory.gain(Stack(planks, CLONE_BLOCKS));
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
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
    Stack kind = Stack.ofLiving(named("base:oak-leaves"), 1, genes, Sorting.unsorted, GROUND_BRED);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = kind;
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.game.toggleRecording();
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
    foreach (key; CLONE_NAME_KEYS) {
        controls.keyDown(world.game, key, KeyStroke.first);
    }
    char[LABEL_CAPACITY] buffer;
    const(char)[] given = cloneTitle(*world.game.clones.ptr[0], buffer[]);
    world.claim(Topic.screens, "A clone can be named: what is typed after choosing to rename it becomes its name.", given == "dig" && world.game.screen == Screen.clone, Measure.of("name", given));
}

immutable string[6] CLONE_NAME_KEYS = ["d", "i", "g", "BackSpace", "g", "Return"];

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
    recordOntoSpool(world, SPOOL_WALK_SECONDS);
    size_t written = world.game.tapes.length;
    size_t idle = world.game.clones.length;
    bool placed = placeSpool(world, writtenSpool(0));
    size_t playing = world.game.clones.length;
    world.claim(Topic.clones, "A recording can be kept on a spool: recording while holding a blank spool writes it onto the spool and starts no clone, and setting that spool down starts a clone there.", written == 1 && idle == 0 && placed && playing == 1, Measure.of("recordings written", written), Measure.of("clones before the spool was set down", idle), Measure.of("after", playing));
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
    world.game.snapToCell();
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
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, -0.5f * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float onGround = slidingAfter(world, SICK_FAST_SECONDS);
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
enum uint SIDEWAYS_ZONE = 4;
enum float LEAST_WALL_ALTITUDE = 0.15f;
enum float MOST_WALL_ALTITUDE = 0.4f;
enum double MOST_ZONE_TILT = 3;

void zonesWall(ref Script world) {
    world.structure("weights");
    world.game.placeAt(zonePosition(world, WALL_STAND_X, WALL_STAND_Y, (SIDEWAYS_ZONE + 0.5f) * ZONE_CELLS), Length(0));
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
enum int SCENE_TRUNK_AHEAD = 3;
enum int DEFAULT_TRUNK_AHEAD = 12;

SiteFrame shipGround(ref Script world, int ahead) {
    Graph* graph = &world.game.world.graph;
    return graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), ahead), 0);
}

SiteFrame shipHome(ref Script world, int ahead) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ahead), Turn.pitchUp);
    SiteFrame top = graph.view.moveToLevel(forwarded(up, TRUNK_LANDINGS), 0);
    SiteFrame lattice = graph.view.turnSite(top, Turn.pitchDown);
    SiteFrame behind = graph.view.turnSite(graph.view.turnSite(lattice, Turn.left), Turn.left);
    SiteFrame pivot = graph.view.moveToLevel(forwarded(behind, SHIP_CABIN_MIDDLE), 0);
    return graph.view.turnSite(graph.view.turnSite(pivot, Turn.left), Turn.left);
}

void shipConnected(ref Script world) {
    world.structure("ship");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the ground outside the trunk's door");
    float started = world.altitude().value;
    double began = world.time.value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    double minutes = (world.time.value - began) / SECONDS_PER_MINUTE;
    float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    world.claim(Topic.structures, "From the ground a body can walk up the trunk into the keel of a middle cabin, up through its decks and along its tether to a pivot of the Ship, without ever leaving the world.", reached == stops && world.isOnGround() && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES, Measure.of("stops reached", reached), Measure.of("started this high", started), Measure.of("ended this high", world.altitude().value), Measure.of("weight where it ended", weight), Measure.of("minutes the test walker took", minutes));
    world.passage(Place.trunkFoot, Place.trunk, Way.walked, reached == stops);
    world.passage(Place.trunk, Place.shipPivot, Way.walked, reached == stops && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES);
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
    sampleTrunk(world, DEFAULT_TRUNK_AHEAD, seen);
    Material tread = materialNamed("base:limestone");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, DEFAULT_TRUNK_AHEAD), Turn.pitchUp);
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
    SiteFrame up = graph.view.turnSite(shipGround(world, DEFAULT_TRUNK_AHEAD), Turn.pitchUp);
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

void sampleTrunk(ref Script world, int ahead, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ahead), Turn.pitchUp);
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
    sampleTrunk(world, SCENE_TRUNK_AHEAD, walked);
    world.defaultWorld();
    Array!Material found;
    sampleTrunk(world, DEFAULT_TRUNK_AHEAD, found);
    size_t differing = 0;
    foreach (index; 0 .. walked.length) {
        if (walked.ptr[index] != found.ptr[index]) {
            differing += 1;
        }
    }
    SiteFrame home = shipHome(world, DEFAULT_TRUNK_AHEAD);
    Maybe!uint keel = cabinKindOf(shipGravityAt(world, home, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
    float pivot = shipGravityAt(world, home, 0, SHIP_PROBE_X).strength;
    world.claim(Topic.structures, "The trunk and the Ship are in Worlds itself: a trunk stands twelve edges from where the world starts, the same block for block as the one the test walker climbs, and a middle cabin and its pivot hang 43 edges over it.", differing == 0 && walked.length == TRUNK_SAMPLES && keel.exists && keel.value == 1 && fabs(pivot - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES, Measure.of("cells compared", walked.length), Measure.of("cells differing", differing), Measure.of("weight at the pivot", pivot));
    walked.release();
    found.release();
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
    SiteFrame up = graph.view.turnSite(shipGround(world, SCENE_TRUNK_AHEAD), Turn.pitchUp);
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

enum uint GAUGE_PLACES = 400;
immutable float[5] GAUGE_TIMES = [0, 17, 43, 101, 977];
immutable string[2] GAUGES = ["ship:conversion-gauge", "ship:pump-gauge"];

void recordsSummary(ref Script world) {
    world.structure("ship");
    uint sound = 0;
    uint failing = 0;
    uint readings = 0;
    uint greenWhileOver = 0;
    uint changedSides = 0;
    foreach (name; GAUGES) {
        const(Instrument)* instrument = instrumentOf(materialNamed(name));
        foreach (cell; 0 .. GAUGE_PLACES) {
            ChunkId place = ChunkId(ROOT_NODE, cast(Corner)(cell % CORNER_COUNT));
            uint over = 0;
            foreach (at; GAUGE_TIMES) {
                Reading reading = readingOf(*instrument, place, cell, Time(at));
                if (hasPartOver(reading, instrument.limit)) {
                    over += 1;
                    readings += 1;
                    if (!(reading.average > instrument.limit)) {
                        greenWhileOver += 1;
                    }
                }
            }
            if (over == 0) {
                sound += 1;
            } else if (over == GAUGE_TIMES.length) {
                failing += 1;
            } else {
                changedSides += 1;
            }
        }
    }
    world.claim(Topic.structures, "A summary gauge stays green while one part is over its limit: on some gauges one part always reads over, and the average on the front never does.", sound > 0 && failing > 0 && changedSides == 0 && greenWhileOver == readings, Measure.of("sound gauges", sound), Measure.of("with a part over", failing), Measure.of("readings with a part over", readings), Measure.of("of them green in front", greenWhileOver));
}

enum double LOGBOOK_LOOK_DOWN = 45;
enum double LOGBOOK_ASIDE = 22;
enum double LOGBOOK_WAIT_SECONDS = 4;
enum uint LOGBOOK_MOST_WAITS = 80;

float frontOf(ref Script world, BlockSpot spot) {
    return shownValue(gaugeReading(world.game, spot.chunk, spot.cell).value.average);
}

void openBookBesideGauge(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.snapToCell();
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(named("ship:pump-gauge"), 1);
    world.game.inventory.slots[1] = Stack(named("game:logbook"), 1);
    world.material(1);
    world.look(degrees(0), degrees(LOGBOOK_LOOK_DOWN));
    world.step();
    bool gauged = world.placeBlock();
    world.look(degrees(LOGBOOK_ASIDE), degrees(0));
    world.material(2);
    world.step();
    bool booked = world.placeBlock();
    world.step();
    world.check(gauged && booked && isAimedAt(world, materialNamed("game:logbook")), "could not put a gauge and a logbook down side by side and look at the logbook");
    world.interact();
    world.check(world.game.screen == Screen.machine && world.game.machineScreen == logbookScreen && world.game.gaugeNear.exists, "using the logbook did not open it with the gauge beside it in reach");
}

void recordsLogbook(ref Script world) {
    openBookBesideGauge(world);
    if (!world.isFailed) {
        BlockSpot spot = world.game.gaugeNear.value;
        Position book = Position(world.game.machine.node, Shift!float.shiftTo(world.game.blockCenter(world.game.machine, world.game.machineCell)));
        world.game.apply(actOn(&writeDown, 0), Click.primary);
        size_t without = world.game.logRows.length;
        world.game.owned.set(pencilUpgrade.id);
        float shown = frontOf(world, spot);
        world.game.apply(actOn(&writeDown, 0), Click.primary);
        world.check(without == 0 && world.game.logRows.length == 1, "with no pencil %zu rows were written, and with one %zu", without, world.game.logRows.length);
        if (!world.isFailed) {
            world.game.apply(actOn(&noteRow, 0), Click.primary);
            world.game.naming.value.text.append('?');
            world.game.finishNaming();
            world.game.closeScreen();
            uint waits = 0;
            while (frontOf(world, spot) == shown && waits < LOGBOOK_MOST_WAITS) {
                world.wait(LOGBOOK_WAIT_SECONDS);
                waits += 1;
            }
            float later = frontOf(world, spot);
            float kept = world.game.logRows.ptr[0].seen;
            world.claim(Topic.structures, "A logbook row keeps the value the gauge showed when it was written, however the gauge reads afterwards, and writing one takes a pencil.", without == 0 && kept == shown && later != shown, Measure.of("shown when written", shown), Measure.of("in the row later", kept), Measure.of("on the gauge later", later));
            Writer writer;
            writeGame(world.game, writer);
            SaveData data;
            const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
            world.check(problem is null, "a save with a written logbook does not read back: it %s", problem);
            if (!world.isFailed) {
                Worldgen same = world.game.world.graph.worldgen;
                world.game.rebuildWorld(same);
                world.game.startOver();
                applyEdits(world.game, data);
                world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
                applyState(world.game, data);
                world.step();
                bool back = world.game.logRows.length == 1 && world.game.logRows.ptr[0].seen == shown && world.game.logRows.ptr[0].note.slice() == "?";
                world.claim(Topic.structures, "What is written in a logbook, margin note and all, is in the save and comes back with it.", back, Measure.of("rows after loading", world.game.logRows.length));
                world.wait(walk.SETTLE_SECONDS);
                world.look(climb.waypointTo(world, book).yaw, degrees(LOGBOOK_LOOK_DOWN));
                world.step();
                world.check(isAimedAt(world, materialNamed("game:logbook")), "after loading, the body does not find the logbook where it was");
                bool broke = world.breakBlock();
                world.claim(Topic.blocks, "A broken logbook takes its pages with it.", broke && world.game.logRows.length == 0, Measure.of("rows after breaking it", world.game.logRows.length));
            }
            data.release();
            writer.bytes.release();
        }
    }
}

enum Time TRIM_LATER = Time(1200);
enum float TRIM_AGREES = 0.001f;
enum float TRIM_LEAST_DRIFT = 0.4f;

void recordsTrim(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.snapToCell();
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(named("ship:meter"), 1);
    world.game.inventory.slots[1] = Stack(named("ship:reference"), 1);
    world.material(1);
    world.look(degrees(0), degrees(LOGBOOK_LOOK_DOWN));
    world.step();
    world.check(world.placeBlock(), "could not put the meter down");
    world.step();
    world.check(isAimedAt(world, materialNamed("ship:meter")) && world.interact(), "could not open the meter just put down");
    if (!world.isFailed) {
        BlockSpot meter = BlockSpot(world.game.machine, world.game.machineCell);
        world.game.closeScreen();
        const(Instrument)* instrument = instrumentOf(materialNamed("ship:meter"));
        bool alone = !trimMeter(world.game, meter);
        float began = meterError(world, *instrument, meter);
        world.game.time = world.game.time + TRIM_LATER;
        float later = meterError(world, *instrument, meter);
        world.claim(Topic.structures, "A meter with no reference in reach cannot be trimmed, and still shows readings of its own that look in order.", alone && gaugeReading(world.game, meter.chunk, meter.cell).value.average < instrument.limit, Measure.of("refused the trim", cast(int) alone), Measure.of("reads", gaugeReading(world.game, meter.chunk, meter.cell).value.average), Measure.of("limit", instrument.limit));
        world.look(degrees(LOGBOOK_ASIDE), degrees(0));
        world.material(2);
        world.step();
        world.check(world.placeBlock(), "could not put the reference down beside the meter");
        world.step();
        float untrimmed = gaugeReading(world.game, meter.chunk, meter.cell).value.average - instrument.nominal;
        bool trimmed = trimMeter(world.game, meter);
        float agreeing = gaugeReading(world.game, meter.chunk, meter.cell).value.average - instrument.nominal;
        world.game.time = world.game.time + TRIM_LATER;
        float again = gaugeReading(world.game, meter.chunk, meter.cell).value.average - instrument.nominal;
        world.claim(Topic.structures, "A meter trimmed against a reference agrees with it. An untrimmed meter drifts.", trimmed && fabs(agreeing) < TRIM_AGREES && fabs(untrimmed) > TRIM_LEAST_DRIFT && fabs(again) > TRIM_LEAST_DRIFT && fabs(later - began) > TRIM_LEAST_DRIFT, Measure.of("off the reference untrimmed", untrimmed), Measure.of("just trimmed", agreeing), Measure.of("twenty minutes on", again), Measure.of("drift with no reference", later - began));
    }
}

float meterError(ref Script world, ref const Instrument instrument, BlockSpot meter) {
    return gaugeReading(world.game, meter.chunk, meter.cell).value.average - readingOf(instrument, meter.chunk, meter.cell, world.game.time).average;
}

enum Time SERIES_APART = Time(120);
enum float SERIES_DRAWN_SIZE = 6;
enum float SERIES_SCREEN = 100;

size_t verticesOfPoint(PointShape shape) {
    Hud hud;
    hud.width = SERIES_SCREEN;
    hud.height = SERIES_SCREEN;
    drawPoint(hud, SERIES_SCREEN / 2, SERIES_SCREEN / 2, SERIES_DRAWN_SIZE, shape);
    size_t drawn = hud.vertices.length;
    hud.release();
    return drawn;
}

void recordsSeries(ref Script world) {
    openBookBesideGauge(world);
    if (!world.isFailed) {
        world.game.owned.set(pencilUpgrade.id);
        world.game.apply(actOn(&writeDown, 0), Click.primary);
        world.game.apply(actOn(&fillIn, 0), Click.primary);
        size_t early = world.game.logRows.length;
        world.game.time = world.game.time + SERIES_APART;
        world.game.apply(actOn(&writeDown, 0), Click.primary);
        world.game.apply(actOn(&fillIn, 0), Click.primary);
        world.game.apply(actOn(&deriveBetween, 0), Click.primary);
        world.check(early == 1 && world.game.logRows.length == 4, "with one reading %zu rows stood after asking to fill a gap, and %zu at the end", early, world.game.logRows.length);
    }
    if (!world.isFailed) {
        LogRow first = world.game.logRows.ptr[0];
        LogRow second = world.game.logRows.ptr[1];
        LogRow filled = world.game.logRows.ptr[2];
        LogRow derived = world.game.logRows.ptr[3];
        float between = (first.at.value + second.at.value) / 2;
        bool placed = fabs(filled.at.value - between) < 0.01f && fabs(derived.at.value - between) < 0.01f && derived.seen == shownValue((first.seen + second.seen) / 2);
        world.claim(Topic.structures, "A logbook keeps apart what was read at the gauge, what was filled in afterwards and what was worked out from other rows, and only readings can have a gap between them filled.", first.provenance == Provenance.measured && second.provenance == Provenance.measured && filled.provenance == Provenance.filled && derived.provenance == Provenance.derived && placed, Measure.of("rows", world.game.logRows.length), Measure.of("filled at", filled.at.value), Measure.of("worked out", derived.seen));
        size_t measured = verticesOfPoint(shapeOf(Provenance.measured));
        size_t afterwards = verticesOfPoint(shapeOf(Provenance.filled));
        world.claim(Topic.screens, "A filled point is never drawn as measured: on the logbook's plot a reading is a solid square, a filled one an outline and a worked out one a bar.", shapeOf(Provenance.filled) != shapeOf(Provenance.measured) && shapeOf(Provenance.derived) != shapeOf(Provenance.measured) && afterwards > measured, Measure.of("corners drawn for a reading", measured), Measure.of("for a filled point", afterwards));
    }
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
    world.game.snapToCell();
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
    world.game.owned.set(tagReaderUpgrade.id);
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

void plaquesStanding(ref Script world) {
    world.structure("ship");
    uint plates = 0;
    uint blank = 0;
    uint verified = 0;
    uint doubted = 0;
    Array!char before;
    if (keptLaws().length > 0) {
        before.appendAll(keptLaws());
    }
    foreach (id; 1 .. materialCount()) {
        const(char)[] law = plaqueLaws.ptr[id];
        if (law.length > 0) {
            plates += 1;
            keepLaws(null);
            if (standingOf(law) == LawStanding.unverified) {
                blank += 1;
            }
            char[PLAQUE_FILE_CAPACITY] buffer;
            keepLaws(printed(buffer[], "held\t%.*s\n", cast(int) law.length, law.ptr));
            if (standingOf(law) == LawStanding.verified) {
                verified += 1;
            }
            keepLaws(printed(buffer[], "failed\t%.*s\nheld\t%.*s of another kind.\n", cast(int) law.length, law.ptr, cast(int) law.length, law.ptr));
            if (standingOf(law) == LawStanding.unverified) {
                doubted += 1;
            }
        }
    }
    keepLaws(before.slice());
    before.release();
    world.claim(Topic.screens, "A plate reads verified only when the file a test run wrote says its law held; with no file, or one that says the law failed, it reads not verified.", plates > 0 && blank == plates && verified == plates && doubted == plates, Measure.of("plates", plates), Measure.of("unverified with no file", blank), Measure.of("verified when it held", verified), Measure.of("unverified when it failed", doubted));
}

enum size_t PLAQUE_FILE_CAPACITY = 1024;

enum uint DETAIL_MOST_TRIES = 36;
enum double DETAIL_TURN = 10;

void recordsDetail(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(LOGBOOK_LOOK_DOWN));
    uint soundOpened = 0;
    uint taughtBySound = 0;
    bool taught = false;
    uint tries = 0;
    Material gauge = materialNamed("ship:pump-gauge");
    while (!taught && tries < DETAIL_MOST_TRIES && !world.isFailed) {
        world.game.inventory.slots[0] = Stack(named("ship:pump-gauge"), 1);
        world.material(1);
        world.step();
        if (world.placeBlock()) {
            world.step();
            if (isAimedAt(world, gauge) && world.interact()) {
                Reading reading = gaugeReading(world.game, world.game.machine, world.game.machineCell).value;
                bool failing = hasPartOver(reading, instrumentOf(gauge).limit);
                bool before = world.game.noticed.has(partsInsight.id);
                world.game.apply(actOn(&openDetail, 0), Click.primary);
                bool after = world.game.noticed.has(partsInsight.id);
                if (failing) {
                    taught = !before && after;
                } else {
                    soundOpened += 1;
                    if (after) {
                        taughtBySound += 1;
                    }
                }
                world.game.closeScreen();
            }
        }
        world.look(degrees(DETAIL_TURN), degrees(0));
        tries += 1;
    }
    world.claim(Topic.perception, "Opening the detail of a gauge with a part over its limit teaches that a front panel can read green over it; the detail of a sound gauge teaches nothing.", taught && soundOpened > 0 && taughtBySound == 0, Measure.of("sound gauges opened first", soundOpened), Measure.of("of them teaching it", taughtBySound), Measure.of("taught by a failing one", cast(int) taught));
}

enum float TRUNK_WALL_X = -4.5f;
enum float TRUNK_TENS_Y = 0.5f;
enum float TRUNK_UNITS_Y = -0.5f;
enum float TRUNK_BAND_NUMBER_Y = 2.5f;
enum uint TRUNK_NUMBER_CELL = 1;
immutable string[10] TRUNK_DIGITS = ["ship:stencil-0", "ship:stencil-1", "ship:stencil-2", "ship:stencil-3", "ship:stencil-4", "ship:stencil-5", "ship:stencil-6", "ship:stencil-7", "ship:stencil-8", "ship:stencil-9"];
immutable string[TRUNK_BANDS] TRUNK_BAND_NUMBERS = ["ship:band-1-1", "ship:band-1-2", "ship:band-1-3", "ship:band-1-4"];

bool isTrunkWall(ref Script world, float cell, float across, const(char)[] material) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, SCENE_TRUNK_AHEAD), Turn.pitchUp);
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
        if (isTrunkWall(world, cell + 1, TRUNK_BAND_NUMBER_Y, TRUNK_BAND_NUMBERS[band - 1])) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Every one of a trunk's 43 landings has its number on the wall in digit blocks, counting up from the foot, and each of the ground trunk's weight bands has its weight written over it.", numbered == TRUNK_LANDINGS && weighed == TRUNK_BANDS, Measure.of("landings numbered", numbered), Measure.of("bands with their weight", weighed));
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
    SiteFrame up = graph.view.turnSite(shipGround(world, DEFAULT_TRUNK_AHEAD), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, TRUNK_STAND_X, TRUNK_STAND_X, LOAD_TRUNK_EDGE * cells), Length(0));
    world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
}

void loadTrunkGround(ref Script world) {
    SiteFrame up = otherTrunkUp(world, DEFAULT_TRUNK_AHEAD, SHIP_HEAVY);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, 1), Length(DOOR_STAND_LIFT));
}

void loadAlong(uint links)(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, DEFAULT_TRUNK_AHEAD);
    SiteFrame arm = pivot;
    foreach (link; 0 .. links) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = graph.view.moveToLevel(forwarded(arm, SHIP_LINK_EDGES), 0);
        shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
    }
    SiteFrame near = graph.view.moveToLevel(forwarded(arm, SHIP_CABIN_MIDDLE), 0);
    SiteFrame ahead = graph.view.moveToLevel(forwarded(arm, SHIP_CABIN_MIDDLE + LOAD_AHEAD_EDGES), 0);
    world.mode(MovementMode.noclip);
    world.game.placeAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, 0), Length(0));
    world.look(climb.waypointTo(world, walk.columnPosition(world, ahead, SHIP_PROBE_X, SHIP_PROBE_Y, 0)).yaw, degrees(0));
}

immutable NamedScript[5] LOAD_PLACES = [
    NamedScript("climbing", &loadClimbing),
    NamedScript("trunk-ground", &loadTrunkGround),
    NamedScript("links-2", &loadAlong!LOAD_NEAR_LINKS),
    NamedScript("links-10", &loadAlong!LOAD_FAR_LINKS),
    NamedScript("links-40", &loadAlong!LOAD_FARTHEST_LINKS),
];

Gravity shipGravityAt(ref Script world, SiteFrame from, int edge, float cell) {
    Graph* graph = &world.game.world.graph;
    SiteFrame near = graph.view.moveToLevel(forwarded(from, edge), 0);
    return (*graph).ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, cell));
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
    pivots[0] = ShipPivot(shipHome(world, SCENE_TRUNK_AHEAD), 0);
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
                    SiteFrame far = graph.view.moveToLevel(forwarded(arm, SHIP_LINK_EDGES), 0);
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
    pivots[0] = ShipPivot(shipHome(world, SCENE_TRUNK_AHEAD), 0);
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
                    pivots[count] = ShipPivot(graph.view.moveToLevel(forwarded(arm, SHIP_LINK_EDGES), 0), 1);
                    count += 1;
                }
            }
        }
    }
    world.check(found.exists, "no cabin of kind %u within %zu pivots turns in 45 seconds", wanted, next);
    return found;
}

struct PaintedBand {
    string block;
    uint kind;
    float painted;
}

immutable PaintedBand[12] PAINTED_BANDS = [
    PaintedBand("ship:band-0-3", 0, 0.3f),
    PaintedBand("ship:band-0-4", 0, 0.4f),
    PaintedBand("ship:band-0-5", 0, 0.5f),
    PaintedBand("ship:band-0-6", 0, 0.6f),
    PaintedBand("ship:band-0-7", 0, 0.7f),
    PaintedBand("ship:band-0-8", 0, 0.8f),
    PaintedBand("ship:band-0-9", 0, 0.9f),
    PaintedBand("ship:band-1-1", 1, 1.1f),
    PaintedBand("ship:band-1-2", 1, 1.2f),
    PaintedBand("ship:band-1-3", 1, 1.3f),
    PaintedBand("ship:band-1-4", 1, 1.4f),
    PaintedBand("ship:band-1-9", 2, 1.9f),
];
enum int SHIP_TRUNK_WALL = 5;
enum int SHIP_BAND_GENERATE_EVERY = 8;
enum float SHIP_BAND_PROBE = 2.5f;
enum float SHIP_BAND_UNDER_NUMBER = 0.5f;
enum float SHIP_LEAST_OVERSTATEMENT = 0.002f;

bool isOnTrunkWall(int x, int y) {
    return x == -SHIP_TRUNK_WALL || x == SHIP_TRUNK_WALL - 1 || y == -SHIP_TRUNK_WALL || y == SHIP_TRUNK_WALL - 1;
}

void readSlowBands(ref Script world, SlowCabin cabin) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = graph.view.moveToLevel(forwarded(cabin.arm, SHIP_KEEL_EDGE), 0);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = down;
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; 1 .. TRUNK_LANDINGS + 1) {
        bottom = graph.view.moveToLevel(forwarded(down, edge), 0);
        shipGravityAt(world, down, edge, SHIP_PROBE_X);
    }
    SiteFrame up = graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
    bool[PAINTED_BANDS.length] read;
    uint expected = 0;
    uint found = 0;
    uint overstated = 0;
    float least = float.infinity;
    foreach (band; PAINTED_BANDS) {
        if (band.kind == cabin.kind) {
            expected += 1;
        }
    }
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
                foreach (index, band; PAINTED_BANDS) {
                    if (!read[index] && held.exists && held.value == materialNamed(band.block)) {
                        read[index] = true;
                        found += 1;
                        float weighed = (*graph).ensureGravityAt(walk.columnPosition(world, level, SHIP_BAND_PROBE, SHIP_BAND_PROBE, z - SHIP_BAND_UNDER_NUMBER)).strength;
                        least = lowerOf(least, band.painted - weighed);
                        if (band.painted - weighed > SHIP_LEAST_OVERSTATEMENT) {
                            overstated += 1;
                        }
                    }
                }
            }
        }
    }
    world.claim(Topic.structures, "In a 45 s ship every painted band overstates the weight.", expected > 0 && found == expected && overstated == found, Measure.of("kind of cabin", cabin.kind), Measure.of("bands on its trunk", expected), Measure.of("read", found), Measure.of("saying more than the weight there", overstated), Measure.of("by at least", least));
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

enum string SHIP_LOCK_SCALE = "ship:lock-scale";
enum uint LOCK_SCALE_RINGS = 2;
enum double A_LONG_PLAY_SECONDS = 1e6;
enum uint LEAST_CATCHES_WEIGHED = 6;

void shipCatches(ref Script world) {
    world.structure("ship");
    SiteFrame pivot = shipHome(world, SCENE_TRUNK_AHEAD);
    Maybe!Position scale = walk.ensureNearest(world, walk.ensureVertex(world.game.world.graph, pivot), materialNamed(SHIP_LOCK_SCALE), LOCK_SCALE_RINGS);
    world.check(scale.exists, "found no lock scale at the home pivot");
    if (!world.isFailed) {
        Maybe!BlockSpot spot = spotAt(world.game, scale.value);
        world.check(spot.exists && world.game.materialAt(spot.value.chunk, spot.value.cell).value == materialNamed(SHIP_LOCK_SCALE), "the spot found is not the lock scale");
        if (!world.isFailed) {
            Catches none = caughtBy(spot.value.chunk, spot.value.cell, Time(0));
            Catches later = caughtBy(spot.value.chunk, spot.value.cell, Time(A_LONG_PLAY_SECONDS));
            uint lighter = 0;
            uint longer = 0;
            foreach (index; 1 .. later.count) {
                if (later.items[index].kilograms < later.items[index - 1].kilograms) {
                    lighter += 1;
                }
                if (index > 1 && (later.items[index].at - later.items[index - 1].at) > (later.items[index - 1].at - later.items[index - 2].at)) {
                    longer += 1;
                }
            }
            world.claim(Topic.structures, "Each catch weighs less than the one before it.", none.count == 0 && later.count >= LEAST_CATCHES_WEIGHED && lighter == later.count - 1 && longer == later.count - 2, Measure.of("catches before any time has passed", none.count), Measure.of("catches after a long play", later.count), Measure.of("lighter than the one before", lighter), Measure.of("waits longer than the one before", longer), Measure.of("first, in kilograms", later.items[0].kilograms), Measure.of("last, in kilograms", later.items[later.count - 1].kilograms));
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
    SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, 0);
    SiteFrame room = world.game.world.graph.view.moveToLevel(forwarded(arm, SHIP_OBSERVATION_EDGE), 0);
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
    SiteFrame pivot = shipHome(world, SCENE_TRUNK_AHEAD);
    size_t before = graph.structures.blueprint.placed.brushes.length;
    size_t near = 0;
    uint whole = 0;
    foreach (link; 0 .. SHIP_FAR_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        SiteFrame arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = graph.view.moveToLevel(forwarded(arm, SHIP_LINK_EDGES), 0);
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
    SiteFrame pivot = shipHome(world, SCENE_TRUNK_AHEAD);
    SiteFrame arm = pivot;
    foreach (link; 0 .. SHIP_ORDER_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, branch, arrived);
        pivot = graph.view.moveToLevel(forwarded(arm, SHIP_LINK_EDGES), 0);
    }
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; SHIP_CABIN_MIDDLE - SHIP_ORDER_EDGES / 2 .. SHIP_CABIN_MIDDLE + SHIP_ORDER_EDGES / 2) {
        SiteFrame near = graph.view.moveToLevel(forwarded(arm, edge), 0);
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

SiteFrame otherTrunkUp(ref Script world, int ahead, uint kind) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = graph.view.moveToLevel(forwarded(shipArm(world, ahead, kind), SHIP_KEEL_EDGE), 0);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = graph.view.moveToLevel(forwarded(down, TRUNK_LANDINGS), 0);
    return graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
}

void shipOtherTrunk(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, SCENE_TRUNK_AHEAD, SHIP_HEAVY);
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
        SiteFrame up = otherTrunkUp(world, SCENE_TRUNK_AHEAD, SHIP_HEAVY);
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
    SiteFrame monu = otherTrunkUp(world, SCENE_TRUNK_AHEAD, SHIP_HEAVY);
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
    SiteFrame ochre = otherTrunkUp(world, SCENE_TRUNK_AHEAD, SHIP_LIGHT);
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

MoonWalker ontoMoon(ref Script world, uint kind) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, SCENE_TRUNK_AHEAD, kind);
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
                }
                if (walk.isOneOf(top, MOON_NEVER_ON_TOP[])) {
                    found.living += 1;
                }
            }
        }
    }
    return found;
}

immutable string[6] MOON_NEVER_ON_TOP = ["base:grass", "base:lush-grass", "base:tan-grass", "base:coarse-grass", "base:oak-leaves", "base:oak-wood"];

void moonGround(ref Script world) {
    Material[3] ochre = [materialNamed("base:sand"), materialNamed("base:red-sandstone"), materialNamed("base:water")];
    Material[3] monu = [materialNamed("base:basalt"), materialNamed("base:gabbro"), materialNamed("ship:peroxide")];
    Soundings light = soundMoon(world, SHIP_LIGHT, ochre[]);
    Soundings heavy = soundMoon(world, SHIP_HEAVY, monu[]);
    bool bare = light.tops > 0 && heavy.tops > 0 && light.own == light.tops && heavy.own == heavy.tops && light.living == 0 && heavy.living == 0;
    world.claim(Topic.structures, "Each moon has ground of its own: on top, wherever it was sounded, an Ochre has sand, red sandstone or water and a Monu basalt, gabbro or peroxide, with no grass or tree of the starting ground on either.", bare, Measure.of("places sounded on the Ochre", light.tops), Measure.of("with its own ground on top", light.own), Measure.of("places sounded on the Monu", heavy.tops), Measure.of("with its own ground on top there", heavy.own));
}

enum string MOON_SEA = "ship:peroxide";
enum uint MOON_SEA_RINGS = 6;
enum float MOON_SEA_LIFT = 0.15f;
enum double MOON_SEA_LANDING_SECONDS = 2;
enum string MAKE_OXIDIZER = "pharmacology:make-oxidizer";
enum string MAKE_CLEAVER = "pharmacology:make-cleaver";
enum string LAB_OXIDIZE = "pharmacology:oxidize";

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
        world.game.placeAt(shore.value, Length(level + MOON_SEA_LIFT - over));
        world.wait(MOON_SEA_LANDING_SECONDS);
        world.game.inventory = Inventory.init;
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool facing = walk.isMaterial(world.targetMaterial(), MOON_SEA);
        double breaking = world.game.breakTimeOf(sea).value;
        world.press(breaking + MINING_SLACK_SECONDS, Key.mine);
        uint held = world.game.inventory.countOf(named(MOON_SEA));
        world.link(Topic.structures, Topic.chemistry, "Monu's sea comes away by hand: a body that has no tools breaks a block of it and holds it.", facing && held == 1 && world.game.owned == IdSet.init, Measure.of("seconds to break it", breaking), Measure.of("blocks of it held", held));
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
    while (queued && (world.game.time - began).value < MOST_AIR_SECONDS && world.game.inventory.countOf(bar) == 0) {
        world.wait(AIR_TICK_SECONDS);
    }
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
    SiteFrame up = otherTrunkUp(world, SCENE_TRUNK_AHEAD, SHIP_HEAVY);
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
enum float SHIP_BAY_Y = 3.5f;
enum int SHIP_TETHER_END = 8;
enum int SHIP_ANNEX_ABOVE = 4;

SiteFrame tetherUp(ref Script world, SiteFrame arm) {
    Graph* graph = &world.game.world.graph;
    SiteFrame end = graph.view.moveToLevel(forwarded(arm, SHIP_TETHER_END), 0);
    return graph.view.turnSite(graph.view.turnSite(end, Turn.right), Turn.right);
}

int annexFloor(ubyte dimension, int fromPivot) {
    return (SHIP_TETHER_END - 1 - fromPivot) * edgeCells(dimension) + SHIP_ANNEX_ABOVE;
}
enum float SHIP_BAY_NEAR_END = 0.5f;
enum float SHIP_BAY_WEIGHT = 0.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_BAY_EDGES = [4, 3, 2];
immutable string[4] SHIP_LIGHT_SHOP = ["pharmacology:press", "pharmacology:lab", "pharmacology:bench", "pharmacology:catalog"];
immutable string[3] SHIP_MIDDLE_SHOP = ["game:workbench", "game:furnace", "game:anvil"];
immutable string[4] SHIP_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

SiteFrame shipArm(ref Script world, int ahead, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, ahead);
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

uint shipPiecesNear(ref Script world, SiteFrame arm, int edge, float x, float y, float z, const(string)[] pieces) {
    Graph* graph = &world.game.world.graph;
    Position at = walk.columnPosition(world, graph.view.moveToLevel(forwarded(arm, edge), 0), x, y, z);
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
    uint light = shipPiecesNear(world, shipArm(world, SCENE_TRUNK_AHEAD, 0), SHIP_SHOP_EDGE, SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_LIGHT_SHOP[]);
    uint middle = shipPiecesNear(world, shipArm(world, SCENE_TRUNK_AHEAD, 1), SHIP_SHOP_EDGE, SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_MIDDLE_SHOP[]);
    world.claim(Topic.structures, "A light cabin of the Ship has a press, a lab, a breeding bench and a catalog desk, and a middle cabin a workbench, a furnace and an anvil.", light == SHIP_LIGHT_SHOP.length && middle == SHIP_MIDDLE_SHOP.length, Measure.of("found in the light cabin", light), Measure.of("found in the middle cabin", middle));
}

void shipBays(ref Script world) {
    world.structure("ship");
    uint farmed = 0;
    uint weighed = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, cast(uint) kind);
        int edge = SHIP_BAY_EDGES[kind];
        float inner = shipGravityAt(world, arm, edge, SHIP_BAY_NEAR_END).strength;
        float outer = shipGravityAt(world, arm, edge, edgeCells(world.game.world.graph.layout.dimension) - SHIP_BAY_NEAR_END).strength;
        if (inner <= SHIP_BAY_WEIGHT && outer >= SHIP_BAY_WEIGHT) {
            weighed += 1;
        }
        int crops = annexFloor(world.game.world.graph.layout.dimension, edge) + 1;
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        if (shipPiecesNear(world, tetherUp(world, arm), crops / cells, SHIP_BAY_X, SHIP_BAY_Y, crops % cells + 0.5f, SHIP_CROPS[]) > 0) {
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
    SiteFrame up = graph.view.turnSite(shipGround(world, DEFAULT_TRUNK_AHEAD), Turn.pitchUp);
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
        SiteFrame near = graph.view.moveToLevel(forwarded(arm, SHIP_FIRST_CABIN_EDGE + within), 0);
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
        SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, cast(uint) kind);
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
enum float SHIP_SIDE_Y = 5.5f;
immutable float[SHIP_CABIN_KINDS] SHIP_SIDE_WEIGHTS = [0.7f, 0.85f, 1.2f];

void shipSideRooms(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    uint entered = 0;
    uint weighed = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, cast(uint) kind);
        SiteFrame up = tetherUp(world, arm);
        int standing = annexFloor(graph.layout.dimension, SHIP_SIDE_EDGE) + 1;
        world.game.placeAt(trunkSpot(world, up, SHIP_SIDE_LANDING_X, SHIP_SIDE_Y, standing), Length(DOOR_STAND_LIFT));
        world.wait(walk.SETTLE_SECONDS);
        Position[2] stops = [trunkSpot(world, up, SHIP_SIDE_DOOR_X, SHIP_SIDE_Y, standing), trunkSpot(world, up, SHIP_SIDE_INSIDE_X, SHIP_SIDE_Y, standing)];
        if (climb.followStops(world, stops[]) == stops.length && world.isOnGround()) {
            entered += 1;
        }
        float one = shipGravityAt(world, arm, SHIP_SIDE_EDGE, SHIP_BAY_NEAR_END).strength;
        float other = shipGravityAt(world, arm, SHIP_SIDE_EDGE, edgeCells(graph.layout.dimension) - SHIP_BAY_NEAR_END).strength;
        if (lowerOf(one, other) <= SHIP_SIDE_WEIGHTS[kind] && higherOf(one, other) >= SHIP_SIDE_WEIGHTS[kind]) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Each tether of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light cabin, 0.85 toward a middle one and 1.2 toward a heavy one.", entered == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("rooms walked into", entered), Measure.of("at their stated weight", weighed));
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
    SiteFrame pivot = shipHome(world, SCENE_TRUNK_AHEAD);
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
    world.press(FLOAT_PUSH_SECONDS, Key.up);
    float released = -climb.waypointTo(world, floor).rise.value;
    float rising = world.game.characterState.velocity.dot(world.game.characterState.up);
    float before = driftOf(world);
    world.press(FLOAT_STEER_SECONDS, Key.right);
    float after = driftOf(world);
    float carried = -climb.waypointTo(world, floor).rise.value;
    world.claim(Topic.movement, "Where weight is under a tenth of a ground's, pushing up from a surface sends a body drifting: out of reach of everything it keeps going the way it left and the keys change nothing.", rising > 0 && released > world.game.character.gripReach.value && carried - released > FLOAT_LEAST_RISE && fabs(after - before) < FLOAT_SPEED_SLACK, Measure.of("height when the key was let go", released), Measure.of("height after steering", carried), Measure.of("speed up when let go", rising), Measure.of("speed across before steering", before), Measure.of("speed across after", after));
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
    foreach (index; 0 .. upgrades().length) {
        world.game.owned.set(cast(uint) index);
    }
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

void structureRuins(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_RUIN_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint ruins = 0;
    uint crystals = 0;
    while (next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        double bottom = graph.view.probeBottom(siteOf(site), ROOT);
        int whole = cast(int) floor(bottom);
        SiteFrame lower = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchDown), whole), 0);
        Position above = walk.columnPosition(world, lower, 0, 0, cast(float)((bottom - whole) * cells - RUIN_LIFT_CELLS));
        world.game.generateWithin(above, Length(RUIN_REACH));
        RuinCells found = RuinCells(materialNamed("base:concrete"), materialNamed("worlds:crystal"));
        visitCells(*graph, above, Length(RUIN_REACH), found);
        if (found.walls > 0 && found.crystals > 0) {
            ruins += 1;
            crystals += found.crystals;
        }
        if (count + 3 <= MOST_RUIN_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.claim(Topic.structures, "Below the void there is something to find: on the rock at the bottom, under some of the ground vertices near spawn, stand ruins of concrete with crystal at their heart.", ruins > 0, Measure.of("ground vertices searched", next), Measure.of("ruins found on the bottom rock", ruins), Measure.of("crystal cells in them", crystals));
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
    world.claim(Topic.movement, "Without the glide, which only the ending of these worlds gives, holding the zoom does nothing in survival.", still && world.game.rules == Rules.survival, Measure.of("zoom", world.game.dolly.zoom.value));
    world.game.owned.set(glideUpgrade.id);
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
    world.claim(Topic.movement, "With the glide, zooming in and letting go with a lens carries the body forward while the view widens, so what was zoomed on keeps its size: the sinh of the distance to it times the zoom is the same before and after, the zoom ends at one, and the lens is spent.", fabs(seenAfter - seenBefore) < DOLLY_AGREES * seenBefore && world.game.dolly.zoom.value == 1 && after < before && world.game.inventory.countOf(lensItem) == 0, Measure.of("distance before", before), Measure.of("zoom", zoom), Measure.of("distance after", after), Measure.of("size before", seenBefore), Measure.of("size after", seenAfter), Measure.of("seconds gliding", glided));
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
    walk.forward(world, FREE_SECONDS, LEAST_FREE_FRACTION);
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
    world.game.owned.set(upgradeNamed(WOODEN_PICKAXE).id);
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
    world.check(!world.game.craft(recipeNamed(WOOD_PICK_RECIPE)) && world.game.crafts.length == 2 && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.upgradeQueued, "a second wooden pickaxe was queued while the first waits");
    world.wait(secondsOf(PLANKS_RECIPE) + secondsOf(WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Work for a station waits while the player has used no station of that kind nearby.", !world.game.owned.has(upgradeNamed(WOODEN_PICKAXE).id) && world.game.crafts.length == 1, Measure.of("crafts still waiting", world.game.crafts.length));
    world.check(world.game.inventory.spend(named("game:workbench"), 1), "the workbench left the inventory");
    world.game.inventory.slots[STATION_SLOT] = Stack(named("game:workbench"), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "game:workbench"), "could not place the workbench");
    world.interact();
    world.check(world.game.screen == Screen.station && world.game.workstation == stationNamed(WORKBENCH_STATION), "using the workbench did not open it");
    world.wait(secondsOf(WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Once the player has placed and used the station, the work that waited for it is done.", world.game.owned.has(upgradeNamed(WOODEN_PICKAXE).id) && world.game.crafts.length == 0, Measure.of("crafts still waiting", world.game.crafts.length));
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
        world.link(Topic.plants, Topic.chemistry, "Pressing a living block yields extract of the compound that its genes make.", world.game.compounds.length == 1 && world.game.compounds.ptr[0].molecule == product && world.game.compounds.ptr[0].raw == extractOf(PRESS_EXTRACT), Measure.of("compounds held", world.game.compounds.length), Measure.of("extract expected", extractOf(PRESS_EXTRACT)));
        world.check(world.game.inventory.countOfKind(kind) == 0, "the pressed leaves are still held");
    }
}

void geneKept(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([41, 42, 43, 44]);
    Stack kind = Stack.ofLiving(named("base:oak-leaves"), 1, genes, Sorting.unsorted, GROUND_BRED);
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
    world.check(onStep, "walked onto the step");
    world.check(over.motion.offGround == 0, "left the ground on %u steps walking up a one-block step", over.motion.offGround);
    world.check(over.fastest <= walk.SPEED * CLIMB_SPEED_TOLERANCE, "moved at %.4f stepping up, walking is %.4f", over.fastest, walk.SPEED);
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
enum Heft GROUND_BRED = Heft(10);
enum Heft MONU_BRED = Heft(20);
enum Heft NEAR_MONU_BRED = Heft(19);
enum Heft HEAVY_CABIN_BRED = Heft(18);
enum double FIT_LANDING_SECONDS = 3;
immutable string[4] FIT_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

uint grownYield(ref Script world, Item crop, Heft bred) {
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack.ofLiving(crop, 1, genes, Sorting.unsorted, bred);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "could not plant on the Monu");
    world.wait(GROWN_SECONDS.value + 1);
    world.check(world.breakBlock(), "could not harvest on the Monu");
    uint gathered = world.game.inventory.countOf(crop);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    return gathered;
}

void plantWeight(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
        world.game.placeAt(walker.at, Length(0));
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

void geneBreedSplice(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage first = Lineage([11, 12, 13, 14]);
    Lineage second = Lineage([21, 22, 23, 24]);
    Stack mother = Stack.ofLiving(named("base:flower"), 2, first, Sorting.sorted, GROUND_BRED);
    Stack father = Stack.ofLiving(named("base:flower"), 1, second, Sorting.sorted, GROUND_BRED);
    world.game.inventory.slots[HOTBAR_SLOTS] = mother;
    world.game.inventory.slots[HOTBAR_SLOTS + 1] = father;
    world.material(BENCH_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world.targetMaterial(), "pharmacology:bench"), "could not place the bench");
    world.interact();
    world.check(world.game.screen == Screen.machine && world.game.machineScreen == benchScreen, "right clicking the bench did not open it");
    world.check(world.game.chosen[0] == MaybeIndex!uint.of(HOTBAR_SLOTS) && world.game.chosen[1] == MaybeIndex!uint.of(HOTBAR_SLOTS + 1), "opening the bench did not mark the two flowers");
    uint flowers = world.game.inventory.countOf(named("base:flower"));
    world.check(world.cross(), "could not cross the flowers");
    world.check(world.game.inventory.countOfKind(mother) == 1 && world.game.inventory.countOfKind(father) == 1 && world.game.inventory.countOf(named("base:flower")) == flowers, "crossing did not turn one of the first flower into the cross: %u first, %u second, %u flowers from %u", world.game.inventory.countOfKind(mother), world.game.inventory.countOfKind(father), world.game.inventory.countOf(named("base:flower")), flowers);
    Maybe!uint childSlot = Maybe!uint.init;
    foreach (slot; 0 .. SLOT_COUNT) {
        Stack stack = world.game.inventory.slots[slot];
        if (!stack.isEmpty && stack.genes.exists && !stack.isSameKind(mother) && !stack.isSameKind(father)) {
            childSlot = Maybe!uint.of(slot);
        }
    }
    world.check(childSlot.exists, "the cross is not in the inventory");
    if (!world.isFailed) {
        Lineage child = world.game.inventory.slots[childSlot.value].genes.value;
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
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 1, genes, Sorting.unsorted, GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.inventory.slots[0].isEmpty, "planting did not use the flower");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.growth == Ripeness.growing && world.game.pharma.living.product == productOf(materialNamed("base:flower"), genes), "aiming at the planted flower does not read it as a growing plant with its genes");
    world.wait(GROWN_SECONDS.value + 1);
    world.claim(Topic.plants, "A planted plant reads as growing at first, and as ripe once its growing time has passed.", world.game.pharma.living.growth == Ripeness.ripe, Measure.of("growing time (seconds)", GROWN_SECONDS.value));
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
    world.game.inventory.slots[0] = Stack.ofLiving(named("base:flower"), 2, genes, Sorting.unsorted, GROUND_BRED);
    world.pressed(EAT.name);
    world.wait(HALF_EAT_SECONDS);
    world.released(EAT.name);
    world.step();
    world.check(world.game.inventory.slots[0].count == 2 && world.game.organism.body.count == 0, "letting go of eat after %.1f s still ate", HALF_EAT_SECONDS);
    world.check(world.eat() && world.game.inventory.slots[0].count == 1 && world.game.organism.body.count == 1, "holding eat did not eat one flower: %u left, %u molecules in the body", world.game.inventory.slots[0].count, world.game.organism.body.count);
    if (!world.isFailed) {
        const(Body)* body = &world.game.organism.body;
        float eaten = body.species[0].gut.value + body.species[0].blood.value;
        world.link(Topic.plants, Topic.body, "Eating a living block puts one dose of the compound its genes make into the body.", body.species[0].molecule == productOf(materialNamed("base:flower"), genes) && fabs(eaten - PLANT_DOSE.value) < EATEN_TOLERANCE, Measure.of("amount in the body", eaten), Measure.of("one dose", PLANT_DOSE.value));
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
    Stack first = Stack.ofLiving(flower, 2, Lineage([61, 62, 63, 64]), Sorting.unsorted, GROUND_BRED);
    Stack second = Stack.ofLiving(flower, 3, Lineage([71, 72, 73, 74]), Sorting.unsorted, GROUND_BRED);
    world.game.store(first);
    world.game.store(second);
    uint together = stacksOf(world, flower);
    world.claim(Topic.plants, "Plants whose compounds the player has not identified share one stack, and each keeps its own genes inside it.", together == 1 && world.game.inventory.countOfKind(first) == 2 && world.game.inventory.countOfKind(second) == 3, Measure.of("stacks held", together), Measure.of("of the first strain", world.game.inventory.countOfKind(first)), Measure.of("of the second strain", world.game.inventory.countOfKind(second)));
    world.game.keepCompound(productOf(materialNamed("base:flower"), first.strains[0].genes), extractOf(PRESS_EXTRACT), 0);
    Maybe!uint apart = slotHolding(world, first);
    world.check(apart.exists, "the first strain is no longer at the front of any stack");
    if (!world.isFailed) {
        Stack known = world.game.inventory.slots[apart.value];
        world.link(Topic.chemistry, Topic.plants, "Once the player holds a compound, the plants that make it leave the unidentified stack for a stack of their own.", known.sorting == Sorting.sorted && known.count == 2 && stacksOf(world, flower) == 2 && world.game.inventory.countOfKind(second) == 3, Measure.of("stacks held", stacksOf(world, flower)), Measure.of("in the identified stack", known.count));
    }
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
    world.check(world.game.screen == Screen.none, "the inventory key did not close the inventory");
    controls.keyDown(world.game, inventory, KeyStroke.first);
    world.check(world.game.screen == Screen.character && world.game.sheet == sheetNamed(INVENTORY_SHEET), "after the body sheet was shown, the inventory key opened sheet %u and not the inventory", world.game.sheet);
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    controls.keyDown(world.game, ACTIONS[Action.journal].key, KeyStroke.first);
    world.check(world.game.screen == Screen.journal, "the journal key did not open the journal");
    Request closed = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    Request asked = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    world.check(closed == Request.nothing && world.game.screen == Screen.none && asked == Request.menu, "Escape did not close the journal and then ask for the menu");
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
    world.check(walked < SCREEN_DRIFT, "walked %.5f while the inventory was open", walked);
    Stack first = world.game.inventory.slots[0];
    UiAction pick = {kind: UiKind.slot, index: 0};
    world.game.apply(pick, Click.primary);
    world.check(world.game.inventory.slots[0].isEmpty && world.game.carried == first, "clicking slot 1 did not pick up its stack");
    UiAction drop = {kind: UiKind.slot, index: PACK_SLOT};
    world.game.apply(drop, Click.secondary);
    world.check(world.game.inventory.slots[PACK_SLOT].count == 1 && world.game.carried.count == first.count - 1, "a right click put %u in the pack slot, leaving %u carried", world.game.inventory.slots[PACK_SLOT].count, world.game.carried.count);
    UiAction closing = {kind: UiKind.close};
    world.game.apply(closing, Click.primary);
    world.check(world.game.carried.isEmpty && world.game.inventory.countOf(first.item) == first.count, "closing the inventory lost carried blocks: %u of %u left", world.game.inventory.countOf(first.item), first.count);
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
        hud.wheel(Cycle.ahead);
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

void uiScenes(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Hud hud;
    Controls controls = Controls.make();
    world.game.openScreen(Screen.newWorld);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint worldsListed = hotspotsOf(hud, UiKind.pickWorld);
    uint scenesListed = hotspotsOf(hud, UiKind.pickScene);
    world.claim(Topic.screens, "A new world in survival may be any world and no scene.", worldsListed == worldCount() && scenesListed == 0, Measure.of("worlds listed", worldsListed), Measure.of("worlds registered", worldCount()), Measure.of("scenes listed", scenesListed));
    UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
    world.game.apply(creative, Click.primary);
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
    world.claim(Topic.structures, "The default world's ground has plains, mountains and valleys: away from where it starts much of it lies nearly level, and some stands high above that or drops deep below it.", plains > level && mountains > tall && valleys > tall, Measure.of("places sampled", SHAPE_WALKS), Measure.of("nearly level", plains), Measure.of("high", mountains), Measure.of("deep", valleys), Measure.of("highest relief", highest), Measure.of("lowest relief", lowest));
}

immutable uint[2][3] SCREEN_SIZES = [[640, 360], [1280, 720], [1920, 1080]];
immutable Screen[10] FITTED_SCREENS = [Screen.none, Screen.character, Screen.journal, Screen.menu, Screen.controls, Screen.newWorld, Screen.cheats, Screen.map, Screen.clones, Screen.senses];

enum uint TURNS_TO_ONE = 10;
enum float EYE_AGREES = 1e-4f;

bool isSeen(Seen seen, float first, float second, float third) {
    return fabs(seen[0] - first) < EYE_AGREES && fabs(seen[1] - second) < EYE_AGREES && fabs(seen[2] - third) < EYE_AGREES;
}

void perceptionEye(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Seen red = [1, 0, 0];
    Seen plain = ColorMatrix.of(world.game.world.view.eye).seen(red);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeGreen, DialTurn.up);
    }
    Seen mixed = ColorMatrix.of(world.game.world.view.eye).seen(red);
    float halfway = 1 / sqrtf(2.0f);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeFourth, DialTurn.up);
    }
    Seen further = ColorMatrix.of(world.game.world.view.eye).seen(red);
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
    world.game.dial(Channel.fractalFine, DialTurn.up);
    float amplified = world.game.world.view.fractal[Channel.fractalFine - Channel.fractalFinest];
    float sharpenedWithIt = world.game.world.view.sharpening.amount;
    world.game.undialAll();
    world.game.dial(Channel.textureSharpen, DialTurn.up);
    float sharpened = world.game.world.view.sharpening.amount;
    float amplifiedWithIt = world.game.world.view.fractal[Channel.fractalFine - Channel.fractalFinest];
    world.claim(Topic.perception, "Fractal and texture sharpening are separate: either one moves without the other.", amplified > 0 && sharpenedWithIt == 0 && sharpened > 0 && amplifiedWithIt == 0, Measure.of("fractal gain", amplified), Measure.of("sharpening with it", sharpenedWithIt), Measure.of("sharpening", sharpened), Measure.of("fractal with it", amplifiedWithIt));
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
    foreach (station; 0 .. stations().length) {
        world.game.workstation = Station(cast(ubyte) station);
        world.game.openScreen(Screen.station);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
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
    world.claim(Topic.screens, "Nothing on the screens runs out of its place: at every size no text is cut off, nothing is drawn outside the window and no two controls overlap.", broken == 0, Measure.of("screens measured", measured), Measure.of("sizes each", SCREEN_SIZES.length), Measure.of("that overran", broken));
    hud.release();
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
enum size_t INSIDE_STOP = 6;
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
}

void structureBackroomsWorld(ref Script world) {
    world.structure("backrooms");
    walk.spawn(world);
    checkBackroomsAround(world);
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
    uint steps;
}

void pullWatchHook(ref Script world, void* context) {
    PullWatch* watch = cast(PullWatch*) context;
    Vec3!float pull = world.game.characterState.pull;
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

void structureArborEndless(ref Script world) {
    world.structure("arbor");
    world.mode(MovementMode.noclip);
    foreach (height; ENDLESS_SPOTS) {
        world.enterStructure(Length(height));
        world.step();
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        const(char)[] below = walk.nameOf(world.targetMaterial());
        world.check(walk.isOneOf(world.targetMaterial(), TREE_MATERIALS[]), "standing in the trunk %.1f up, facing %.*s", height, cast(int) below.length, below.ptr);
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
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
        Stack leaves = Stack.ofLiving(named(PRESSED_LEAVES), 1, Lineage([41, 42, 43, 44]), Sorting.unsorted, GROUND_BRED);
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
    world.game.snapToCell();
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
    world.press(USE_BEFORE_SECONDS, Key.forward);
    world.press(USE_BEFORE_SECONDS, Key.up);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.placeBlock(), "could not put a block down while recording");
    world.wait(USE_BEFORE_SECONDS);
    world.game.toggleRecording();
    world.wait(walk.SETTLE_SECONDS);
    world.press(USE_BEFORE_SECONDS, Key.back);
    world.wait(walk.SETTLE_SECONDS);
    world.game.snapToCell();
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
            world.check(world.interact(), "using the spool editor made no copy");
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
enum float SHIP_LOGBOOK_X = 6.5f;
enum float SHIP_LOGBOOK_Y = 6.5f;
enum float SHIP_LOGBOOK_ALONG = 15.5f;
enum float SHIP_BOOK_GENERATED = 0.4f;

void shipPivotRooms(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, SCENE_TRUNK_AHEAD);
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
    uint booked = 0;
    uint arms = 0;
    heading = shipHome(world, SCENE_TRUNK_AHEAD);
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        if (cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            arms += 1;
            Position book = walk.columnPosition(world, heading, SHIP_LOGBOOK_X, SHIP_LOGBOOK_Y, SHIP_LOGBOOK_ALONG);
            world.game.generateWithin(book, Length(SHIP_BOOK_GENERATED));
            Maybe!Material held = walk.generatedAt(world, book);
            Maybe!BlockSpot spot = spotAt(world.game, book);
            if (held.exists && isLogbook(held.value) && spot.exists && gaugeBeside(world.game, spot.value).exists) {
                booked += 1;
            }
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.claim(Topic.structures, "In the pivot's reactor deck a logbook hangs within reach of a gauge, and neither other arm has one there.", arms == SHIP_CABIN_KINDS && booked == 1, Measure.of("arms searched", arms), Measure.of("with a book beside a gauge", booked));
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
    SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, 1);
    SiteFrame near = graph.view.moveToLevel(forwarded(arm, SHIP_DOOR_EDGE), 0);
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
        SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, cast(uint) kind);
        float y = shipDeckStand(SHIP_BUS_DECKS[kind]) - 1 + SHIP_BUS_RISE;
        if (shipPiecesNear(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[kind], SHIP_BUS_X, y, SHIP_BUS_ALONG, SHIP_BREAKERS[]) == SHIP_BREAKERS.length) {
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
    world.check(world.game.turn(spot.chunk, coordsOfBlock(world.game, spot), heldAt(world, spot)), "a part of the bus panel would not turn");
}

BusRoom busRoomOf(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame arm = shipArm(world, SCENE_TRUNK_AHEAD, SHIP_MIDDLE_CABIN);
    return BusRoom(graph.view.moveToLevel(forwarded(arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[SHIP_MIDDLE_CABIN]), 0), shipDeckStand(SHIP_BUS_DECKS[SHIP_MIDDLE_CABIN]) - 1);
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
