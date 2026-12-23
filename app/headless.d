module app.headless;

import core.stdc.math : sqrt;
import core.stdc.stdio : FILE, fflush, fprintf, fwrite, printf, stderr;
import base.array : Array;
import base.clock : nowSeconds;
import base.crash : reportCrashes, reportHangAfter;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.units : Length, Ratio, Time;
import app.linked : LINKAGE, LINKED;
import app.farlamps : checkFarLamps;
import app.lightmodel : checkLightModel;
import app.meals : Breadth, FEW_EFFECTS, MealTally, starterBody;
import app.stress : benchEdits;
import app.bouldercensus : printBoulderCensus;
import app.voids : printVoidCensus;
import app.checkchunks : checkVirtualChunks;
import app.checkcoarse : checkCoarseClimate, checkCoarseFootprints, checkCoarseRelief, checkCoarseSurface, checkCoarseUnderside;
import app.checkcontent : checkContent;
import app.checkfar : checkFarMap, checkFarRefinement, checkFarSampling, writeFarImage;
import app.checkground : printCaveCensus, printGroundCensus, printSurfaceCensus;
import app.checkheight : printHeightCensus;
import app.checkmix : checkFarMix;
import app.checkorder : checkOrder;
import app.checkshell : checkShell;
import app.exporting : writeGraphData, writeGraphDot, writeGraphJson;
import app.checkstructure : checkForget, checkRepaint, dumpStructure, printSlices;
import app.worldbench : benchDrive, benchGen, benchHashMap, benchMesh, benchNearby;
import app.worldcheck : dumpWorld, printMaterialCensus, printWorldDigest;
import client.arguments : ArgumentCursor, ExitStatus, HELP_OPTION, NOT_A_NUMBER, NO_WORLDS, OUTPUT_OPTION, OptionSpec, REPORT_UNOPENED, StartupError, UNKNOWN_OPTION, VERSION_OPTION, VERSION_TEXT, WORLDGEN_OPTION, WorldgenArgument, closeReport, exitStatus, numberIn, openReport, optionNamed, parseOptions, sliceOf, usageOf;
import client.plugins : Worlds, gatherWorlds;
import client.png : PngImage, RGB_BYTES, readPng;
import core.stdc.stdlib : abs;
import client.sampler : Profiling;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import common.color : LUMA, srgbToLinear;
import common.graph : Graph, ROOT_NODE;
import common.material : materialCount;
import common.perception : CHANNEL_COUNT, Channel, Perception, Sense, nameOf;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.generation : PlaneWorld, Worldgen, WorldgenKind;
import common.worldgen.lineage : Lineage;
import contract.material : Material;
import geometry.honeycomb : FACE_COUNT, Face;
import plugins.game.bindings : Rules;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game;
import plugins.game.restart : placeStructure;
import plugins.game.save : Writer, writeGame;
import app.running : ClaimLines, Counts, Eye, Reports, runAll;
import app.script : NamedScript, Script;
import app.scripts.claims : Ledger, Topic, isPrefixOf, isTopicName, namesTopic, writeProblems, writeTally, writeWiki;
import app.scripts.films : FILMS;
import app.scripts.capture : CapturedPlay, Capturing, playCaptured;
import app.scripts.tests : TESTS;
import app.scripts.views : VIEWS;
import plugins.pharmacology.breeding : isLiving, productOf;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.occupancy : occupanciesOf;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.plugin : PHARMACOLOGY = NAME;
import plugins.pharmacology.pocket : Binding;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.pharmacology.wild : differingGenes;

enum float DEFAULT_DUMP_RADIUS = 3.0f;
enum float DEFAULT_GEN_RADIUS = 2.5f;
enum float DEFAULT_NEARBY_RADIUS = 4.5f;
enum uint DEFAULT_NEARBY_ITERATIONS = 50;
enum int DEFAULT_SLICE_HEIGHT = 1;
enum float LEAST_TABLE_CONCENTRATION = 0.001f;
enum float MOST_TABLE_CONCENTRATION = 10;
enum float TABLE_CONCENTRATION_STEP = 10;
enum uint TABLE_ROWS = 31;
enum Time TABLE_ROW_SECONDS = Time(2);
enum uint CENSUS_DEPTH = 40;
enum size_t CENSUS_WIDTH = 2000;
enum uint CENSUS_MEALS = 100;
enum float BYTE_MOST = 255;
enum ubyte CLIPPED_BYTE = 250;
enum ubyte CRUSHED_BYTE = 5;
enum string USAGE = "usage: caapi-headless [options] <command> [name prefix ...]\noptions:\n" ~ usageOf(OPTIONS[]) ~ "commands:\n" ~ usageOf(COMMANDS[]);

enum Option : ubyte {
    worldgen,
    output,
    radius,
    iterations,
    samples,
    height,
    profile,
    brief,
    help,
    showVersion,
}

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.worldgen: WORLDGEN_OPTION,
    Option.output: OUTPUT_OPTION,
    Option.radius: OptionSpec("--radius", "<units>", "how far a census, dump or benchmark reaches"),
    Option.iterations: OptionSpec("--iterations", "<count>", "how many times bench-nearby runs"),
    Option.samples: OptionSpec("--samples", "<count>", "how many nodes past the load radius check-far-lamps samples (at most 4096)"),
    Option.height: OptionSpec("--height", "<cells>", "the height slice prints"),
    Option.profile: OptionSpec("--profile", "", "sample where bench-gen spends its time"),
    Option.brief: OptionSpec("--brief", "", "tests, views and films print only the scripts that failed, which those were, the slowest and the tally"),
    Option.help: HELP_OPTION,
    Option.showVersion: VERSION_OPTION,
];

enum Command : ubyte {
    tests,
    views,
    films,
    claims,
    wiki,
    worldDigest,
    dumpWorld,
    materialCensus,
    surfaceCensus,
    heightCensus,
    caveCensus,
    voidCensus,
    boulderCensus,
    groundCensus,
    dumpStructure,
    slice,
    checkRepaint,
    checkVirtualChunks,
    checkFarLamps,
    checkLightModel,
    checkShell,
    checkFarMix,
    checkCoarseClimate,
    checkCoarseFootprints,
    checkCoarseRelief,
    checkCoarseSurface,
    checkCoarseUnderside,
    checkFarMap,
    checkFarRefinement,
    checkFarSampling,
    farImage,
    checkForget,
    checkOrder,
    benchGen,
    benchMesh,
    benchDrive,
    benchNearby,
    benchHashMap,
    benchEdits,
    biologyTables,
    wildCensus,
    contentGraph,
    contentDot,
    contentData,
    contentCheck,
    captureSample,
    saveView,
    compareImages,
    imageRegion,
}

immutable OptionSpec[Command.max + 1] COMMANDS = [
    Command.tests: OptionSpec("tests", "", "run the behavior tests (all, or those whose names start with a prefix)"),
    Command.views: OptionSpec("views", "", "run the screenshot view scripts without rendering, to check they still run"),
    Command.films: OptionSpec("films", "", "run the film shots without rendering, to check they still run"),
    Command.claims: OptionSpec("claims", "", "run the behavior tests and print every check of a law with what was measured (all, or by test name prefix or topic)"),
    Command.wiki: OptionSpec("wiki", "", "run the behavior tests and write the laws they checked as one Markdown page: a map of the systems, then a linked section for each (all, or by test name prefix or topic)"),
    Command.worldDigest: OptionSpec("world-digest", "", "hash the world around its root, then a column under its entrance down through the crust"),
    Command.dumpWorld: OptionSpec("dump-world", "", "print the default world"),
    Command.materialCensus: OptionSpec("material-census", "", "count the cells of each material around the world's root"),
    Command.surfaceCensus: OptionSpec("surface-census", "", "count the cells of each material that touch air around the world's root"),
    Command.heightCensus: OptionSpec("height-census", "", "tell by the root ground's relief what covers it from above and which grounds rise from it"),
    Command.caveCensus: OptionSpec("cave-census", "", "count the separate air spaces in a band of rock under the root's ground, and how large the largest is"),
    Command.voidCensus: OptionSpec("void-census", "", "sample --samples vertices (default 300, at most 2000) of the open void under spawn, nearest first, and count what is broken in the structure hanging there: stair treads without headroom, stairs under a solid floor, flights that jump at a vertex, stair wells without a stair, stairs that arrive nowhere, gaps in floors, lattice cells against a boulder, loose pieces"),
    Command.boulderCensus: OptionSpec("boulder-census", "", "read the nodes of the open void under spawn, nearest first, until --samples of them (default 100, at most 200) hold a boulder, and measure each: its cells, its reach from its centre, its elongation, how much of its surface lies on the faces of a box squared to the grid of a chunk around it, and whether it touches another solid or crosses its node's faces"),
    Command.groundCensus: OptionSpec("ground-census", "", "walk the root ground's rings outward from the anchor and count the ground nodes and real nodes each ring step adds, with how far the step reaches"),
    Command.dumpStructure: OptionSpec("dump-structure", "", "print a structure world"),
    Command.slice: OptionSpec("slice", "", "print slices of a structure world"),
    Command.checkRepaint: OptionSpec("check-repaint", "", "check a dropped tile repaints identically"),
    Command.checkShell: OptionSpec("check-shell", "", "generate chunks at random directions on the world's shell and check each cell lies in the band with its region's materials, each region's mix within its binomial interval"),
    Command.checkFarMix: OptionSpec("check-far-mix", "", "aim wide footprints across the shell's region borders and check the computed mix of materials against chunks generated at random points in each footprint"),
    Command.checkCoarseClimate: OptionSpec("check-coarse-climate", "", "check each ground node's climate against its coarse form (the generator's recursion with the last generations' innovations at their mean): residuals centred on zero, their mean square within the variance bound"),
    Command.checkCoarseFootprints: OptionSpec("check-coarse-footprints", "", "check footprints of ground nodes with independent ancestry: the real mean of each climate drift against the coarse mean, scored by the exact standard deviation of the footprint's mean"),
    Command.checkCoarseRelief: OptionSpec("check-coarse-relief", "", "check each ground node's relief against its expected relief over the coarse climate's residuals, on footprints with independent ancestry: offsets centred on zero, mean squared offset equal to the predicted variance"),
    Command.checkCoarseSurface: OptionSpec("check-coarse-surface", "", "check the share of each surface material on footprints with independent ancestry against its share drawn from the coarse climate's residuals"),
    Command.checkCoarseUnderside: OptionSpec("check-coarse-underside", "", "check the base ground's underside depth and the rock at its roof on footprints with independent ancestry against draws from the coarse climate's residuals"),
    Command.checkFarMap: OptionSpec("check-far-map", "", "build the far map of the base ground around the anchor and check each cell's summed conditional moments (relief, underside depth) against the generator's nodes in the cell"),
    Command.checkFarRefinement: OptionSpec("check-far-refinement", "", "build the far map's structure and count the cells drawn when each cell is expanded while its unresolved relief would show at a 4K pixel, against nodes and pixels"),
    Command.checkFarSampling: OptionSpec("check-far-sampling", "", "walk geodesics along the base ground from the anchor, find the drawn far cell covering each point through its ground node, and check the cell's predicted relief against the node's"),
    Command.farImage: OptionSpec("far-image", "", "write to --out a PNG of the world's shell as the far field draws it, from the centre looking up"),
    Command.checkVirtualChunks: OptionSpec("check-virtual-chunks", "", "check that chunks generated on a thread view's virtual nodes equal the same chunks generated on real nodes, where no building is involved"),
    Command.checkFarLamps: OptionSpec("check-far-lamps", "", "check the lamps the world's lamp tiles emit against the glowing cells generated in nodes under the start vertex, then emit at --samples nodes drawn by volume between the load radius under spawn and --radius, one at a time, and print the cost per node"),
    Command.checkLightModel: OptionSpec("check-light-model", "", "solve the transport of light from glowing air cell by cell around the start, under it and in the open void, check its invariants, and print how much light could still arrive from beyond each reach at each clearness of the air"),
    Command.checkForget: OptionSpec("check-forget", "", "check evicted structure state regenerates identically"),
    Command.checkOrder: OptionSpec("check-order", "", "check that the same places come out the same whatever order they are visited in, with and without workers and unloading"),
    Command.benchGen: OptionSpec("bench-gen", "", "benchmark generating the world around its root"),
    Command.benchMesh: OptionSpec("bench-mesh", "", "benchmark meshing"),
    Command.benchDrive: OptionSpec("bench-drive", "", "benchmark streaming the world around its root"),
    Command.benchNearby: OptionSpec("bench-nearby", "", "benchmark the nearby traversal"),
    Command.benchHashMap: OptionSpec("bench-hashmap", "", "benchmark the hash map"),
    Command.benchEdits: OptionSpec("bench-edits", "", "benchmark many player edits around spawn, then many clones mining and placing while the game steps"),
    Command.biologyTables: OptionSpec("biology-tables", "", "print dose-response and time-course tables for the starter body and doses"),
    Command.wildCensus: OptionSpec("wild-census", "", "print how far wild genomes drift from the root's with depth, and what a meal of their products does to the starter body"),
    Command.contentGraph: OptionSpec("content-graph", "", "print the content graph of every loaded mod as JSON"),
    Command.contentDot: OptionSpec("content-dot", "", "print the content graph of every loaded mod for Graphviz"),
    Command.contentData: OptionSpec("content-data", "", "print the content of the named mods, or of every mod, in the data format"),
    Command.contentCheck: OptionSpec("content-check", "", "place every world, then check every item can be reached and has uses"),
    Command.captureSample: OptionSpec("capture-sample", "", "play the session the capture/replay test plays, through the window's capture writer, and write its capture to --out, for caapi --replay to render"),
    Command.saveView: OptionSpec("save-view", "", "run the named screenshot view and write the game it ends in to --out as a save in creative mode, for caapi --save to play"),
    Command.compareImages: OptionSpec("compare-images", "", "compare two PNG files of one size pixel by pixel: the mean absolute difference of a channel and of a pixel's three channels, the largest, and how many pixels differ"),
    Command.imageRegion: OptionSpec("image-region", "", "print the mean linear (sRGB decoded) red, green, blue, their mean and luminance over the rectangle x0 y0 x1 y1 (inclusive) of a PNG, and the shares of its pixels with a channel at 250 or more, with every channel at 250 or more and with every channel at 5 or less, and the standard deviation over its pixels of their linear luminance and of their mean byte, and the root mean square of each pixel's mean byte less the mean of its four neighbours (dot noise, apart from smooth gradients), given as: file x0 y0 x1 y1"),
];

enum RunKind : ubyte {
    command,
    help,
    showVersion,
}

struct HeadlessArguments {
    Array!(const(char)*) prefixes;
    StartupError error;
    const(char)* outputPath;
    Worldgen worldgen;
    Maybe!float radius;
    Maybe!float iterations;
    Maybe!float samples;
    Maybe!float height;
    Maybe!Command command;
    RunKind kind;
    Profiling profiling;
    Reports reports;
    const(Worlds)* worlds;

    static HeadlessArguments fromArgv(const(Worlds)* worlds, int argc, char** argv) {
        HeadlessArguments arguments;
        arguments.worlds = worlds;
        arguments.worldgen = Worldgen.makeDefault(worlds.loaded.palette);
        arguments.parseOptions!Option(OPTIONS[], argc, argv);
        return arguments;
    }

    void apply(Option option, ref ArgumentCursor cursor) {
        final switch (option) {
            case Option.worldgen:
                parseWorldgen(cursor);
                break;
            case Option.output:
                outputPath = cursor.next();
                break;
            case Option.radius:
                radius = number(option, cursor.next());
                break;
            case Option.iterations:
                iterations = number(option, cursor.next());
                break;
            case Option.samples:
                samples = number(option, cursor.next());
                break;
            case Option.height:
                height = number(option, cursor.next());
                break;
            case Option.profile:
                profiling = Profiling.on;
                break;
            case Option.brief:
                reports = Reports.failed;
                break;
            case Option.help:
                kind = RunKind.help;
                cursor.stop();
                break;
            case Option.showVersion:
                kind = RunKind.showVersion;
                cursor.stop();
                break;
        }
    }

    void applyPositional(const(char)* argument) {
        if (argument[0] == '-') {
            error = StartupError(null, UNKNOWN_OPTION, argument);
        } else if (!command.exists) {
            command = optionNamed!Command(COMMANDS[], sliceOf(argument));
            if (!command.exists) {
                error = StartupError(null, "unknown command", argument);
            }
        } else if (takesPrefixes()) {
            prefixes.append(argument);
        } else {
            error = StartupError(null, "unexpected", argument);
        }
    }

    void parseWorldgen(ref ArgumentCursor cursor) {
        WorldgenArgument parsed = WorldgenArgument.from(cursor, *worlds);
        worldgen = parsed.worldgen;
        error = parsed.error;
    }

    Maybe!float number(Option option, const(char)* text) {
        Maybe!float parsed = numberIn(text);
        if (!parsed.exists) {
            error = StartupError(null, NOT_A_NUMBER, text, OPTIONS[option].name);
        }
        return parsed;
    }

    bool takesPrefixes() const {
        return command.value == Command.tests || command.value == Command.views || command.value == Command.films || takesSelectors() || command.value == Command.contentData || command.value == Command.saveView || command.value == Command.compareImages || command.value == Command.imageRegion;
    }

    bool takesSelectors() const {
        return command.value == Command.claims || command.value == Command.wiki;
    }

    Maybe!(const(char)*) unknownSelector() const {
        size_t index = 0;
        while (index < prefixes.length && isKnownSelector(sliceOf(prefixes.ptr[index]))) {
            index += 1;
        }
        if (index < prefixes.length) {
            return Maybe!(const(char)*).of(prefixes.ptr[index]);
        } else {
            return Maybe!(const(char)*).init;
        }
    }

    bool namesOneView() const {
        return prefixes.length == 1 && viewNamed(sliceOf(prefixes.ptr[0])).exists;
    }

    bool needsStructure() const {
        return command.value == Command.dumpStructure || command.value == Command.slice || command.value == Command.checkRepaint || command.value == Command.checkForget;
    }

    StartupError usageError() const {
        if (kind != RunKind.command) {
            return StartupError.init;
        } else if (!command.exists) {
            return StartupError(null, "nothing to do: give a command");
        } else if (needsStructure() && worldgen.kind != WorldgenKind.structure) {
            return StartupError(worlds.allNames(), "needs a structure world", null, COMMANDS[command.value].name);
        } else if ((command.value == Command.captureSample || command.value == Command.saveView || command.value == Command.farImage) && outputPath is null) {
            return StartupError(null, "needs --out <file> to say where to write", null, COMMANDS[command.value].name);
        } else if (command.value == Command.saveView && !namesOneView()) {
            return StartupError(null, "needs the name of one view", null, COMMANDS[command.value].name);
        } else if (profiling == Profiling.on && command.value != Command.benchGen) {
            return StartupError(null, "is only for bench-gen", null, OPTIONS[Option.profile].name);
        } else if (takesSelectors() && unknownSelector().exists) {
            return StartupError(ENUM_NAMES!Topic[], "knows no topic by this name and no test whose name starts with it:", unknownSelector().value, COMMANDS[command.value].name);
        } else {
            return StartupError.init;
        }
    }

    float commandRadius() const {
        if (radius.exists) {
            return radius.value;
        } else if (command.value == Command.dumpWorld || command.value == Command.worldDigest || command.value == Command.materialCensus || command.value == Command.surfaceCensus) {
            return DEFAULT_DUMP_RADIUS;
        } else if (command.value == Command.benchNearby) {
            return DEFAULT_NEARBY_RADIUS;
        } else {
            return DEFAULT_GEN_RADIUS;
        }
    }

    int sliceHeight() const {
        if (height.exists) {
            return cast(int) height.value;
        } else {
            return DEFAULT_SLICE_HEIGHT;
        }
    }

    uint iterationCount() const {
        if (iterations.exists) {
            return cast(uint) iterations.value;
        } else {
            return DEFAULT_NEARBY_ITERATIONS;
        }
    }
}

MaybeIndex!uint viewNamed(const(char)[] name) {
    uint index = 0;
    while (index < VIEWS.length && VIEWS[index].name != name) {
        index += 1;
    }
    if (index < VIEWS.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isKnownSelector(const(char)[] selector) {
    size_t index = 0;
    while (index < TESTS.length && !isPrefixOf(selector, TESTS[index].name)) {
        index += 1;
    }
    return isTopicName(selector) || index < TESTS.length;
}

bool isChosen(ref const HeadlessArguments arguments, string name) {
    size_t index = 0;
    while (index < arguments.prefixes.length && !isPrefixOf(sliceOf(arguments.prefixes.ptr[index]), name)) {
        index += 1;
    }
    return arguments.prefixes.length == 0 || index < arguments.prefixes.length;
}

Array!(const(char)[]) selectorsOf(ref const HeadlessArguments arguments) {
    Array!(const(char)[]) selectors;
    foreach (name; arguments.prefixes.slice()) {
        selectors.append(sliceOf(name));
    }
    return selectors;
}

void runChosenTests(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, const(const(char)[])[] selectors, FILE* progress, ClaimLines lines) {
    Array!uint chosen;
    foreach (index, ref test; TESTS) {
        if (arguments.isChosen(test.name) || namesTopic(selectors)) {
            chosen.append(cast(uint) index);
        }
    }
    runAll(worlds, ledger, TESTS, chosen.slice(), arguments.worldgen, Eye.unchecked, progress, lines, selectors);
    chosen.release();
}

ExitStatus judge(ref const Ledger ledger, const(const(char)[])[] selectors, FILE* progress) {
    writeTally(progress, ledger, selectors);
    uint problems = writeProblems(progress, ledger);
    return exitStatus(problems == 0 && ledger.tallyOf(selectors).failedTests == 0);
}

ExitStatus runClaimLines(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, FILE* output) {
    Array!(const(char)[]) selectors = selectorsOf(arguments);
    runChosenTests(arguments, worlds, ledger, selectors.slice(), output, ClaimLines.shown);
    ExitStatus status = judge(ledger, selectors.slice(), output);
    selectors.release();
    return status;
}

ExitStatus runWiki(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, const(char)* program) {
    Array!(const(char)[]) selectors = selectorsOf(arguments);
    runChosenTests(arguments, worlds, ledger, selectors.slice(), stderr, ClaimLines.hidden);
    FILE* output = openReport(arguments.outputPath);
    ExitStatus status = ExitStatus.failed;
    if (output is null) {
        StartupError(null, REPORT_UNOPENED, arguments.outputPath).report(program);
    } else {
        writeWiki(output, ledger, selectors.slice());
        closeReport(output);
        status = judge(ledger, selectors.slice(), stderr);
    }
    selectors.release();
    return status;
}

ExitStatus runFilms(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, FILE* report) {
    ExitStatus status = ExitStatus.ok;
    foreach (ref film; FILMS) {
        ExitStatus ran = runScripts(arguments, worlds, ledger, film.shots, report, Eye.clear);
        if (ran != ExitStatus.ok) {
            status = ExitStatus.failed;
        }
    }
    return status;
}

ExitStatus runScripts(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, const(NamedScript)[] scripts, FILE* report, Eye eye) {
    Array!uint chosen;
    foreach (index, ref test; scripts) {
        if (arguments.isChosen(test.name)) {
            chosen.append(cast(uint) index);
        }
    }
    Counts counts = runAll(worlds, ledger, scripts, chosen.slice(), arguments.worldgen, eye, report, ClaimLines.hidden, null, arguments.reports);
    chosen.release();
    fprintf(report, "%u passed, %u failed\n", counts.passed, counts.failed);
    return exitStatus(counts.failed == 0);
}

ExitStatus runCommand(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, FILE* output, const(char)* program) {
    float radius = arguments.commandRadius();
    ExitStatus status = ExitStatus.ok;
    final switch (arguments.command.value) {
        case Command.tests:
            status = runScripts(arguments, worlds, ledger, TESTS, output, Eye.unchecked);
            break;
        case Command.views:
            status = runScripts(arguments, worlds, ledger, VIEWS, output, Eye.clear);
            break;
        case Command.films:
            status = runFilms(arguments, worlds, ledger, output);
            break;
        case Command.claims:
            status = runClaimLines(arguments, worlds, ledger, output);
            break;
        case Command.wiki:
            status = runWiki(arguments, worlds, ledger, program);
            break;
        case Command.benchEdits:
            status = benchEdits(output, worlds, arguments.worldgen);
            break;
        case Command.worldDigest:
            status = printWorldDigest(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.dumpWorld:
            status = dumpWorld(*worlds, output, radius, CHUNK_DIMENSION);
            break;
        case Command.materialCensus:
            status = printMaterialCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.surfaceCensus:
            status = printSurfaceCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.heightCensus:
            status = printHeightCensus(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.caveCensus:
            status = printCaveCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.voidCensus:
            status = printVoidCensus(output, worlds, arguments.worldgen, arguments.samples);
            break;
        case Command.boulderCensus:
            status = printBoulderCensus(output, worlds, arguments.worldgen, arguments.samples);
            break;
        case Command.groundCensus:
            status = printGroundCensus(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.dumpStructure:
            status = dumpStructure(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.slice:
            status = printSlices(*worlds, output, CHUNK_DIMENSION, arguments.worldgen, arguments.sliceHeight());
            break;
        case Command.checkRepaint:
            status = checkRepaint(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkShell:
            status = checkShell(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkFarMix:
            status = checkFarMix(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkCoarseClimate:
            status = checkCoarseClimate(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkCoarseFootprints:
            status = checkCoarseFootprints(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkCoarseRelief:
            status = checkCoarseRelief(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkCoarseSurface:
            status = checkCoarseSurface(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkCoarseUnderside:
            status = checkCoarseUnderside(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkFarMap:
            status = checkFarMap(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkFarRefinement:
            status = checkFarRefinement(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkFarSampling:
            status = checkFarSampling(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.farImage:
            status = writeFarImage(*worlds, stderr, arguments.outputPath, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkVirtualChunks:
            status = checkVirtualChunks(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkFarLamps:
            status = checkFarLamps(output, worlds, arguments.worldgen, arguments.radius, arguments.samples);
            break;
        case Command.checkLightModel:
            status = checkLightModel(worlds, output, arguments.worldgen);
            break;
        case Command.checkForget:
            status = checkForget(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.checkOrder:
            status = checkOrder(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.benchGen:
            status = benchGen(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen, arguments.profiling);
            break;
        case Command.benchMesh:
            status = benchMesh(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.benchDrive:
            status = benchDrive(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
            break;
        case Command.benchNearby:
            benchNearby(*worlds, output, radius, arguments.iterationCount(), CHUNK_DIMENSION);
            break;
        case Command.benchHashMap:
            benchHashMap(output);
            break;
        case Command.biologyTables:
            printBiologyTables(*worlds, output);
            break;
        case Command.wildCensus:
            printWildCensus(*worlds, output);
            break;
        case Command.contentGraph:
            writeGraphJson(output, worlds.loaded.graph);
            break;
        case Command.contentDot:
            writeGraphDot(output, worlds.loaded.graph);
            break;
        case Command.contentData:
            writeModData(arguments, *worlds, output);
            break;
        case Command.contentCheck:
            status = checkContent(worlds, output, CHUNK_DIMENSION);
            break;
        case Command.captureSample:
            status = writeCaptureSample(output, worlds, arguments.worldgen);
            break;
        case Command.saveView:
            status = writeViewSave(arguments, output, worlds);
            break;
        case Command.compareImages:
            status = compareImages(arguments, output);
            break;
        case Command.imageRegion:
            status = printImageRegion(arguments, output);
            break;
    }
    return status;
}

ExitStatus compareImages(ref const HeadlessArguments arguments, FILE* output) {
    ExitStatus status = ExitStatus.failed;
    if (arguments.prefixes.length != 2) {
        fprintf(output, "compare-images: needs two PNG files\n");
    } else {
        PngImage first = readPng(arguments.prefixes.ptr[0]);
        PngImage second = readPng(arguments.prefixes.ptr[1]);
        if (!first.isRead() || !second.isRead()) {
            fprintf(output, "compare-images: cannot read both files\n");
        } else if (first.width != second.width || first.height != second.height) {
            fprintf(output, "compare-images: the sizes differ, %ux%u against %ux%u\n", first.width, first.height, second.width, second.height);
        } else {
            const(ubyte)[] near = first.pixels();
            const(ubyte)[] far = second.pixels();
            ulong total = 0;
            int largest = 0;
            size_t differing = 0;
            size_t pixels = cast(size_t) first.width * first.height;
            foreach (pixel; 0 .. pixels) {
                int pixelApart = 0;
                foreach (channel; pixel * RGB_BYTES .. (pixel + 1) * RGB_BYTES) {
                    int apart = abs(near[channel] - far[channel]);
                    pixelApart += apart;
                    largest = higherOf(largest, apart);
                }
                total += pixelApart;
                if (pixelApart > 0) {
                    differing += 1;
                }
            }
            fprintf(output, "compare-images: %ux%u, mean absolute difference %.5f of 255 per channel, %.5f per pixel over its three channels, largest %d, %zu of %zu pixels differ\n", first.width, first.height, cast(double) total / (pixels * RGB_BYTES), cast(double) total / pixels, largest, differing, pixels);
            status = ExitStatus.ok;
        }
        first.release();
        second.release();
    }
    return status;
}

double levelAt(const(ubyte)[] pixels, uint width, uint x, uint y) {
    size_t at = (cast(size_t) y * width + x) * RGB_BYTES;
    return (pixels[at] + pixels[at + 1] + pixels[at + 2]) / cast(double) RGB_BYTES;
}

ExitStatus printImageRegion(ref const HeadlessArguments arguments, FILE* output) {
    if (arguments.prefixes.length != 5) {
        fprintf(output, "image-region: needs a PNG file and x0 y0 x1 y1\n");
        return ExitStatus.failed;
    } else {
        return measureRegion(arguments, output);
    }
}

ExitStatus measureRegion(ref const HeadlessArguments arguments, FILE* output) {
    ExitStatus status = ExitStatus.failed;
    Maybe!float[4] bounds;
    foreach (index; 0 .. 4) {
        bounds[index] = numberIn(arguments.prefixes.ptr[index + 1]);
    }
    PngImage image = readPng(arguments.prefixes.ptr[0]);
    if (!image.isRead()) {
        fprintf(output, "image-region: cannot read the file\n");
    } else if (!bounds[0].exists || !bounds[1].exists || !bounds[2].exists || !bounds[3].exists) {
        fprintf(output, "image-region: the rectangle needs four numbers\n");
    } else if (bounds[0].value < 0 || bounds[1].value < 0 || bounds[2].value >= image.width || bounds[3].value >= image.height || bounds[2].value < bounds[0].value || bounds[3].value < bounds[1].value) {
        fprintf(output, "image-region: the rectangle does not lie in the %ux%u picture\n", image.width, image.height);
    } else {
        const(ubyte)[] pixels = image.pixels();
        double[RGB_BYTES] sums = 0;
        size_t count = 0;
        size_t clipped = 0;
        size_t white = 0;
        size_t crushed = 0;
        double lightSquares = 0;
        double byteSum = 0;
        double byteSquares = 0;
        double roughSquares = 0;
        size_t roughCount = 0;
        foreach (y; cast(uint) bounds[1].value .. cast(uint) bounds[3].value + 1) {
            foreach (x; cast(uint) bounds[0].value .. cast(uint) bounds[2].value + 1) {
                size_t at = (cast(size_t) y * image.width + x) * RGB_BYTES;
                ubyte brightest = 0;
                ubyte darkest = ubyte.max;
                double light = 0;
                double level = 0;
                foreach (channel; 0 .. RGB_BYTES) {
                    double linear = srgbToLinear(pixels[at + channel] / BYTE_MOST);
                    sums[channel] += linear;
                    light += LUMA[channel] * linear;
                    level += pixels[at + channel] / cast(double) RGB_BYTES;
                    brightest = higherOf(brightest, pixels[at + channel]);
                    darkest = lowerOf(darkest, pixels[at + channel]);
                }
                lightSquares += light * light;
                byteSum += level;
                byteSquares += level * level;
                if (x > 0 && y > 0 && x + 1 < image.width && y + 1 < image.height) {
                    double around = (levelAt(pixels, image.width, x - 1, y) + levelAt(pixels, image.width, x + 1, y) + levelAt(pixels, image.width, x, y - 1) + levelAt(pixels, image.width, x, y + 1)) / 4;
                    roughSquares += (level - around) * (level - around);
                    roughCount += 1;
                }
                if (brightest >= CLIPPED_BYTE) {
                    clipped += 1;
                }
                if (darkest >= CLIPPED_BYTE) {
                    white += 1;
                }
                if (brightest <= CRUSHED_BYTE) {
                    crushed += 1;
                }
                count += 1;
            }
        }
        double mean = (sums[0] + sums[1] + sums[2]) / (count * RGB_BYTES);
        double luminance = (LUMA[0] * sums[0] + LUMA[1] * sums[1] + LUMA[2] * sums[2]) / count;
        double byteMean = byteSum / count;
        double lightSpread = sqrt(higherOf(lightSquares / count - luminance * luminance, 0.0));
        double byteSpread = sqrt(higherOf(byteSquares / count - byteMean * byteMean, 0.0));
        double roughness = sqrt(roughSquares / higherOf(roughCount, cast(size_t) 1));
        fprintf(output, "image-region: %zu pixels, linear red %.5f green %.5f blue %.5f mean %.5f luminance %.5f; a channel at %u or more %.2f%%, every channel at %u or more %.2f%%, every channel at %u or less %.2f%%; standard deviation of the pixels' linear luminance %.5f, of their mean byte %.3f around %.2f; root mean square of each mean byte less the mean of its four neighbours %.3f\n", count, sums[0] / count, sums[1] / count, sums[2] / count, mean, luminance, CLIPPED_BYTE, 100.0 * clipped / count, CLIPPED_BYTE, 100.0 * white / count, CRUSHED_BYTE, 100.0 * crushed / count, lightSpread, byteSpread, byteMean, roughness);
        status = ExitStatus.ok;
    }
    image.release();
    return status;
}

ExitStatus writeCaptureSample(FILE* output, Worlds* worlds, Worldgen worldgen) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, worlds, &LINKAGE, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool written = false;
    Ledger ledger;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        Script script = Script.make(&game, stderr, &ledger);
        Capturing session;
        CapturedPlay played = playCaptured(script, session);
        if (script.isFailed || !played.clicked) {
            fprintf(stderr, "capture-sample: the session did not play through: %s\n", script.failure.ptr);
        } else {
            written = session.capture.flushTo(output);
        }
        session.hud.release();
        session.capture.release();
    }
    ledger.release();
    game.release();
    return exitStatus(written);
}

ExitStatus writeViewSave(ref const HeadlessArguments arguments, FILE* output, Worlds* worlds) {
    ClientConfig config;
    Game game = Game.make(arguments.worldgen, config.reach, worlds, &LINKAGE, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool written = false;
    Ledger ledger;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        Script script = Script.make(&game, stderr, &ledger);
        if (script.run(VIEWS[viewNamed(sliceOf(arguments.prefixes.ptr[0])).value].run) == ExitStatus.ok) {
            game.rules = Rules.creative;
            Writer writer;
            writeGame(game, writer);
            written = fwrite(writer.bytes.ptr, 1, writer.bytes.length, output) == writer.bytes.length;
            writer.bytes.release();
        }
    }
    ledger.release();
    game.release();
    return exitStatus(written);
}

void writeModData(ref const HeadlessArguments arguments, ref const Worlds worlds, FILE* output) {
    Array!(const(char)[]) mods;
    foreach (name; arguments.prefixes.slice()) {
        mods.append(sliceOf(name));
    }
    writeGraphData(output, worlds.loaded.graph, mods.slice());
    mods.release();
}

ref const(PharmacologyTables) pharmacyOf(ref const Worlds worlds) {
    return *cast(const(PharmacologyTables)*) worlds.loaded.stateNamed(PHARMACOLOGY);
}

void printMealCensus(ref const Worlds worlds, FILE* output) {
    const(PharmacologyTables)* tables = &worlds.pharmacyOf();
    MealTally tally;
    foreach (id; 1 .. worlds.loaded.materials.materialCount()) {
        Material species = Material(cast(ubyte) id);
        if (tables.habits.isLiving(species)) {
            tally.addSpecies(*tables, species, CENSUS_MEALS);
        }
    }
    fprintf(output, "meals %u: inert %u, one effect %u, two to %u %u, more %u; with a strong effect %u; inert until the body changes them %u; much weaker the second time %u; harmful %u\n", tally.meals, tally.breadths[Breadth.inert], tally.breadths[Breadth.precise], FEW_EFFECTS, tally.breadths[Breadth.few], tally.breadths[Breadth.dirty], tally.strong, tally.prodrugs, tally.worn, tally.harmful);
    foreach (channel; 0 .. CHANNEL_COUNT) {
        const(char)[] name = nameOf(Sense.of(cast(Channel) channel), worlds.loaded.materials);
        fprintf(output, "  %.*s: raised by %u, lowered by %u\n", cast(int) name.length, name.ptr, tally.raised[channel], tally.lowered[channel]);
    }
}

void printWildCensus(ref const Worlds worlds, FILE* output) {
    Graph graph = Graph.make(CHUNK_DIMENSION, Worldgen.fromPlane(PlaneWorld(0)), &worlds.loaded);
    graph.bindView();
    uint root = graph.slotOf(ROOT_NODE).value;
    Lineage rootGenes = graph.ensureState(root).lineage;
    Array!uint frontier;
    Array!uint next;
    frontier.append(root);
    fprintf(output, "depth nodes mean_genes_differing_from_root\n");
    foreach (depth; 1 .. CENSUS_DEPTH + 1) {
        next.clear();
        foreach (slot; frontier.slice()) {
            foreach (face; 0 .. FACE_COUNT) {
                if (next.length < CENSUS_WIDTH && !graph.isParentFace(slot, cast(Face) face)) {
                    uint child = graph.ensureNeighborSlot(slot, cast(Face) face);
                    if (graph.depthOf(child) == depth) {
                        next.append(child);
                    }
                }
            }
        }
        float differing = 0;
        foreach (slot; next.slice()) {
            differing += differingGenes(graph.ensureState(slot).lineage, rootGenes);
        }
        fprintf(output, "%5u %5zu %.3f\n", cast(uint) depth, next.length, cast(double)(differing / next.length));
        Array!uint swapped = frontier;
        frontier = next;
        next = swapped;
    }
    printMealCensus(worlds, output);
    frontier.release();
    next.release();
    graph.release();
}

void printBiologyTables(ref const Worlds worlds, FILE* output) {
    const(PharmacologyTables)* tables = &worlds.pharmacyOf();
    Organism organism = starterBody(*tables);
    foreach (index, ref given; tables.starter.doses.slice()) {
        fprintf(output, "dose %zu, %s\n  concentration:", index + 1, ENUM_NAMES!Route[given.route].ptr);
        foreach (receptor; organism.receptors.slice()) {
            fprintf(output, " %c%c", cast(char)('A' + receptor.firstHalf), cast(char)('A' + receptor.secondHalf));
        }
        fprintf(output, "\n");
        float concentration = LEAST_TABLE_CONCENTRATION;
        while (concentration <= MOST_TABLE_CONCENTRATION) {
            fprintf(output, "  %10.4f:", cast(double) concentration);
            foreach (ref receptor; organism.receptors.slice()) {
                Binding binding = organism.cache.bindingOf(receptor.pocket, given.molecule);
                Ratio[1] concentrations = [Ratio(concentration)];
                Ratio[1] affinities = [binding.affinity];
                Ratio[1] occupied;
                occupanciesOf(concentrations[], affinities[], occupied[]);
                fprintf(output, " %.2f", cast(double) occupied[0].value);
            }
            fprintf(output, "\n");
            concentration *= TABLE_CONCENTRATION_STEP;
        }
        Organism dosed = starterBody(*tables);
        dosed.dose(given);
        fprintf(output, "  seconds: blood, then signals\n");
        foreach (row; 0 .. TABLE_ROWS) {
            fprintf(output, "  %7.1f: %.4f", cast(double)(row * TABLE_ROW_SECONDS.value), cast(double) dosed.body.bloodOf(given.molecule).value);
            foreach (signal; dosed.signaling.signals()) {
                fprintf(output, " %+.3f", cast(double) signal.value);
            }
            fprintf(output, "\n");
            dosed.advance(TABLE_ROW_SECONDS);
        }
        dosed.release();
    }
    organism.release();
}

ExitStatus runWithOutput(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, const(char)* program) {
    if (arguments.command.value == Command.wiki || arguments.command.value == Command.farImage) {
        return runCommand(arguments, worlds, ledger, null, program);
    } else {
        FILE* output = openReport(arguments.outputPath);
        if (output is null) {
            StartupError(null, REPORT_UNOPENED, arguments.outputPath).report(program);
            return ExitStatus.failed;
        } else {
            ExitStatus status = runCommand(arguments, worlds, ledger, output, program);
            closeReport(output);
            return status;
        }
    }
}

ExitStatus startCommand(ref const HeadlessArguments arguments, Worlds* worlds, ref Ledger ledger, const(char)* program) {
    if (arguments.error.isPresent()) {
        arguments.error.report(program);
        return ExitStatus.usage;
    } else if (arguments.kind == RunKind.help) {
        printf("%.*s", cast(int) USAGE.length, USAGE.ptr);
        return ExitStatus.ok;
    } else if (arguments.kind == RunKind.showVersion) {
        printf("%s", VERSION_TEXT.ptr);
        return ExitStatus.ok;
    } else if (worlds.worldCount() == 0) {
        StartupError(null, NO_WORLDS).report(program);
        return ExitStatus.failed;
    } else {
        return runWithOutput(arguments, worlds, ledger, program);
    }
}

extern (C) int main(int argc, char** argv) {
    reportCrashes();
    Worlds* worlds = gatherWorlds(LINKED[]);
    Ledger ledger;
    HeadlessArguments arguments = HeadlessArguments.fromArgv(worlds, argc, argv);
    ExitStatus status = startCommand(arguments, worlds, ledger, argv[0]);
    ledger.release();
    arguments.prefixes.release();
    return status;
}
