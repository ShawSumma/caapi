module check.options;

import base.array : Array;
import base.maybe : Maybe;
import base.names : ENUM_NAMES, enumNamed;
import check.claims : isPrefixOf;
import check.images : COMPARED_IMAGES, REGION_SIDES;
import client.arguments : ArgumentCursor, HELP_OPTION, OUTPUT_OPTION, OptionSpec, StartupError, UNKNOWN_OPTION, WORLDGEN_OPTION, WorldgenArgument, numberIn, parseOptions, sliceOf, usageOf;
import client.growing : worldgenAt;
import client.plugins : Worlds;
import client.sampler : Profiling;
import client.world : RENDER_RADIUS;
import common.worldgen.generation : Worldgen;

enum uint PICTURE_WIDTH = 640;
enum uint PICTURE_HEIGHT = 360;
enum uint FLIGHT_LEGS = 6;
enum float MOST_COUNT = 1 << 14;

enum Option : ubyte {
    worldgen,
    screenshot,
    film,
    recording,
    list,
    output,
    width,
    height,
    benchLoad,
    detail,
    profile,
    flightSpeed,
    legs,
    renderScale,
    renderRadius,
    frames,
    tool,
    radius,
    samples,
    level,
    help,
}

enum Tool : ubyte {
    claims,
    wiki,
    digest,
    chunks,
    structure,
    slices,
    order,
    repaint,
    forget,
    materials,
    surfaces,
    heights,
    caves,
    grounds,
    voids,
    boulders,
    save,
    content,
    biology,
    wild,
    compare,
    region,
    shimmer,
    virtual,
    shell,
    shellImage,
    farMix,
    coarseClimate,
    coarseFootprints,
    coarseRelief,
    coarseSurface,
    coarseUnderside,
    farMap,
    farRefinement,
    farSampling,
    farLamps,
    lightModel,
    gen,
    mesh,
    drive,
    nearby,
    hashmap,
    edits,
}

immutable OptionSpec[Tool.max + 1] TOOLS = [
    Tool.claims: OptionSpec("claims", "", "Run the tests picked by prefix or topic and print each law they checked with what was measured."),
    Tool.wiki: OptionSpec("wiki", "", "Run the tests and write the laws they checked as one Markdown page."),
    Tool.digest: OptionSpec("digest", "", "Hash the world around its root, then a column under its entrance."),
    Tool.chunks: OptionSpec("chunks", "", "Print a hash of each chunk around the world's root."),
    Tool.structure: OptionSpec("structure", "", "Tell what is built around the world's anchor and how much was painted for it."),
    Tool.slices: OptionSpec("slices", "", "Draw in text the cells around the anchor at --level."),
    Tool.order: OptionSpec("order", "", "Check that places come out the same whatever order they are visited in."),
    Tool.repaint: OptionSpec("repaint", "", "Check that a dropped tile paints the same again."),
    Tool.forget: OptionSpec("forget", "", "Check that what was evicted is made the same again."),
    Tool.materials: OptionSpec("materials", "", "Count the cells of each material around the world's root."),
    Tool.surfaces: OptionSpec("surfaces", "", "Count the cells of each material that touch air."),
    Tool.heights: OptionSpec("heights", "", "Tell by the root ground's relief what covers it and which grounds rise from it."),
    Tool.caves: OptionSpec("caves", "", "Count the air spaces and walkable floors under the root's ground."),
    Tool.grounds: OptionSpec("grounds", "", "Count the ground nodes each ring outward from the anchor adds."),
    Tool.voids: OptionSpec("voids", "", "Count what is broken at --samples vertices of the open void under spawn."),
    Tool.boulders: OptionSpec("boulders", "", "Measure --samples boulders of the open void under spawn."),
    Tool.save: OptionSpec("save", "", "Write the game the named view ends in to --out as a save."),
    Tool.content: OptionSpec("content", "", "Place every world, then check that every item can be reached and has uses."),
    Tool.biology: OptionSpec("biology", "", "Print dose response and time course tables for the starter body and doses."),
    Tool.wild: OptionSpec("wild", "", "Tell how far wild genomes drift from the root's, and what meals of them do."),
    Tool.compare: OptionSpec("compare", "<png> <png>", "Compare two pictures of one size pixel by pixel."),
    Tool.region: OptionSpec("region", "<png> <x0> <y0> <x1> <y1>", "Measure the light in a rectangle of a picture."),
    Tool.shimmer: OptionSpec("shimmer", "<view>", "Turn slowly from where the named view ends and measure how much the pixels flicker."),
    Tool.virtual: OptionSpec("virtual", "", "Check that chunks made ahead on a thread's view equal those made on real nodes."),
    Tool.shell: OptionSpec("shell", "", "Check the chunks at random directions on a world's shell."),
    Tool.shellImage: OptionSpec("shellImage", "", "Write to --out a PNG of a world's shell as the far field draws it."),
    Tool.farMix: OptionSpec("farMix", "", "Check the mix of materials drawn far away on a shell against its chunks."),
    Tool.coarseClimate: OptionSpec("coarseClimate", "", "Check each ground node's climate against its coarse form."),
    Tool.coarseFootprints: OptionSpec("coarseFootprints", "", "Check the mean climate of independent footprints against the coarse mean."),
    Tool.coarseRelief: OptionSpec("coarseRelief", "", "Check relief against the relief expected from the coarse climate."),
    Tool.coarseSurface: OptionSpec("coarseSurface", "", "Check the shares of surface materials against those drawn from the coarse climate."),
    Tool.coarseUnderside: OptionSpec("coarseUnderside", "", "Check the underside's depth and rock against draws from the coarse climate."),
    Tool.farMap: OptionSpec("farMap", "", "Check each cell of the far map against the generator's nodes in it."),
    Tool.farRefinement: OptionSpec("farRefinement", "", "Count the cells of the far map drawn at a 4K pixel."),
    Tool.farSampling: OptionSpec("farSampling", "", "Check the far map's predicted relief along the ground from the anchor."),
    Tool.farLamps: OptionSpec("farLamps", "", "Check the lamps drawn far away against the glowing cells generated."),
    Tool.lightModel: OptionSpec("lightModel", "", "Solve the light from glowing air around three places and check its invariants."),
    Tool.gen: OptionSpec("gen", "", "Benchmark generating the world around its root."),
    Tool.mesh: OptionSpec("mesh", "", "Benchmark meshing."),
    Tool.drive: OptionSpec("drive", "", "Benchmark streaming the world around its root."),
    Tool.nearby: OptionSpec("nearby", "", "Benchmark collecting the nearby set."),
    Tool.hashmap: OptionSpec("hashmap", "", "Benchmark the hash map."),
    Tool.edits: OptionSpec("edits", "", "Benchmark many edits around spawn, then many clones mining and placing."),
];
enum float DEFAULT_RADIUS = 2.5f;

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.worldgen: WORLDGEN_OPTION,
    Option.screenshot: OptionSpec("--screenshot", "<png>", "Render the named view to a file and quit."),
    Option.film: OptionSpec("--film", "<folder>", "Render the films whose names start with a prefix to numbered PNG files. A film that aims at a spot measures its light and writes only the frames where it jumps."),
    Option.recording: OptionSpec("--recording", "<file>", "Write the session that capture/replay plays to a file, for caapi --replay."),
    Option.list: OptionSpec("--list", "", "Print the names of the tests, views, films and places to load."),
    Option.output: OUTPUT_OPTION,
    Option.width: OptionSpec("--width", "<pixels>", "Width of the screenshot, film or benchmark. Default: 640."),
    Option.height: OptionSpec("--height", "<pixels>", "Height of the screenshot, film or benchmark. Default: 360."),
    Option.benchLoad: OptionSpec("--bench-load", "", "Benchmark loading, standing, walking and flying, from the start or from the first place under load/ whose name starts with the prefix."),
    Option.detail: OptionSpec("--detail", "full | brief | checks", "How much the benchmark prints. Default: full."),
    Option.profile: OptionSpec("--profile", "", "Sample the threads during the benchmark."),
    Option.flightSpeed: OptionSpec("--flight-speed", "<speed>", "How fast the benchmark flies."),
    Option.legs: OptionSpec("--legs", "<count>", "How many times the benchmark flies for 5 seconds. Default: 6."),
    Option.renderScale: OptionSpec("--render-scale", "<scale>", "Render scale for the benchmark."),
    Option.renderRadius: OptionSpec("--render-radius", "<distance>", "How far the benchmark draws."),
    Option.frames: OptionSpec("--frames", "<prefix>", "Write some of the benchmark's frames to <prefix>-load<frame>.png and <prefix>-flight<frame>.png."),
    Option.tool: OptionSpec("--tool", "<name>", "Use one of the tools below."),
    Option.radius: OptionSpec("--radius", "<units>", "How far a tool reaches. Default: 2.5, or 6.5 for farLamps."),
    Option.samples: OptionSpec("--samples", "<count>", "How many places a tool samples."),
    Option.level: OptionSpec("--level", "<cells>", "How far above the ground slices are drawn. Default: 0."),
    Option.help: HELP_OPTION,
];
enum string USAGE = "Usage: check [options] [<prefix> ...]\n\nRuns the tests, views, films and places to load whose names start with a prefix, or all of them.\n\n" ~ usageOf(OPTIONS) ~ "\nTools\n" ~ usageOf(TOOLS);

enum Wish : ubyte {
    run,
    screenshot,
    film,
    recording,
    benchLoad,
    tool,
    list,
    help,
}

enum Detail : ubyte {
    full,
    brief,
    checks,
}

bool isSelected(string name, const(char*)[] prefixes) {
    size_t index = 0;
    while (index < prefixes.length && !isPrefixOf(sliceOf(prefixes[index]), name)) {
        index += 1;
    }
    return prefixes.length == 0 || index < prefixes.length;
}

struct Arguments {
    StartupError error;
    const(Worlds)* worlds;
    Worldgen worldgen;
    Array!(const(char)*) prefixes;
    const(char)* screenshotPath;
    const(char)* filmFolder;
    const(char)* recordingPath;
    const(char)* reportPath;
    const(char)* framesPrefix;
    Maybe!Tool tool;
    Maybe!float samples;
    Maybe!float radius;
    Maybe!float renderScale;
    float renderRadius = RENDER_RADIUS;
    float flightSpeed = 0;
    uint flightLegs = FLIGHT_LEGS;
    uint width = PICTURE_WIDTH;
    uint height = PICTURE_HEIGHT;
    int level;
    Profiling profiling;
    Detail detail;
    Wish wish;

    static Arguments fromArgv(const(Worlds)* worlds, int count, char** given) {
        Arguments made;
        made.worlds = worlds;
        made.worldgen = worldgenAt(*worlds, 0);
        parseOptions!Option(made, OPTIONS[], count, given);
        return made;
    }

    void applyPositional(const(char)* argument) {
        if (argument[0] == '-') {
            error = StartupError(null, UNKNOWN_OPTION, argument);
        } else {
            prefixes.append(argument);
        }
    }

    void apply(Option option, ref ArgumentCursor cursor) {
        final switch (option) {
            case Option.worldgen:
                WorldgenArgument chosen = WorldgenArgument.from(cursor, *worlds);
                error = chosen.error;
                worldgen = chosen.worldgen;
                break;
            case Option.screenshot:
                screenshotPath = cursor.next();
                wish = Wish.screenshot;
                break;
            case Option.film:
                filmFolder = cursor.next();
                wish = Wish.film;
                break;
            case Option.recording:
                recordingPath = cursor.next();
                wish = Wish.recording;
                break;
            case Option.list:
                wish = Wish.list;
                cursor.stop();
                break;
            case Option.output:
                reportPath = cursor.next();
                break;
            case Option.width:
                parseCount(width, option, cursor.next());
                break;
            case Option.height:
                parseCount(height, option, cursor.next());
                break;
            case Option.benchLoad:
                wish = Wish.benchLoad;
                break;
            case Option.detail:
                parseDetail(cursor.next());
                break;
            case Option.profile:
                profiling = Profiling.on;
                break;
            case Option.flightSpeed:
                parsePositive(flightSpeed, option, cursor.next());
                break;
            case Option.legs:
                parseCount(flightLegs, option, cursor.next());
                break;
            case Option.renderScale:
                float scale = 0;
                parsePositive(scale, option, cursor.next());
                renderScale = Maybe!float.of(scale);
                break;
            case Option.renderRadius:
                parsePositive(renderRadius, option, cursor.next());
                break;
            case Option.frames:
                framesPrefix = cursor.next();
                break;
            case Option.tool:
                parseTool(cursor.next());
                break;
            case Option.radius:
                float reach = 0;
                parsePositive(reach, option, cursor.next());
                radius = Maybe!float.of(reach);
                break;
            case Option.samples:
                float count = 0;
                parsePositive(count, option, cursor.next());
                samples = Maybe!float.of(count);
                break;
            case Option.level:
                parseLevel(cursor.next());
                break;
            case Option.help:
                wish = Wish.help;
                cursor.stop();
                break;
        }
    }

    float toolRadius() const {
        if (radius.exists) {
            return radius.value;
        } else {
            return DEFAULT_RADIUS;
        }
    }

    void parseTool(const(char)* text) {
        wish = Wish.tool;
        tool = enumNamed!Tool(sliceOf(text));
        if (!tool.exists) {
            error = StartupError(ENUM_NAMES!Tool[], "Unknown tool", text);
        }
    }

    void parseDetail(const(char)* text) {
        Maybe!Detail chosen = enumNamed!Detail(sliceOf(text));
        if (chosen.exists) {
            detail = chosen.value;
        } else {
            error = StartupError(ENUM_NAMES!Detail[], "Unknown detail", text);
        }
    }

    void parseCount(ref uint into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value >= 1 && number.value <= MOST_COUNT && cast(uint) number.value == number.value) {
            into = cast(uint) number.value;
        } else {
            error = StartupError(null, "needs a whole number from 1 to 16384, not", text, OPTIONS[option].name);
        }
    }

    void parseLevel(const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value >= -MOST_COUNT && number.value <= MOST_COUNT && cast(int) number.value == number.value) {
            level = cast(int) number.value;
        } else {
            error = StartupError(null, "needs a whole number from -16384 to 16384, not", text, OPTIONS[Option.level].name);
        }
    }

    void parsePositive(ref float into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value > 0) {
            into = number.value;
        } else {
            error = StartupError(null, "needs a number above 0, not", text, OPTIONS[option].name);
        }
    }

    bool isBenchTuned() const {
        return detail != Detail.full || (profiling == Profiling.on && wish != Wish.tool) || flightSpeed > 0 || flightLegs != FLIGHT_LEGS || renderScale.exists || renderRadius != RENDER_RADIUS || framesPrefix !is null;
    }

    StartupError usageError() const {
        if (wish == Wish.screenshot && prefixes.length != 1) {
            return StartupError(null, "needs the name of one view", null, OPTIONS[Option.screenshot].name);
        } else if (wish == Wish.film && prefixes.length == 0) {
            return StartupError(null, "needs the name of a film", null, OPTIONS[Option.film].name);
        } else if (tool == Maybe!Tool.of(Tool.save) && (prefixes.length != 1 || reportPath is null)) {
            return StartupError(null, "needs the name of one view and --out <file>", null, TOOLS[Tool.save].name);
        } else if (tool == Maybe!Tool.of(Tool.shimmer) && prefixes.length != 1) {
            return StartupError(null, "needs the name of one view", null, TOOLS[Tool.shimmer].name);
        } else if (tool == Maybe!Tool.of(Tool.shellImage) && reportPath is null) {
            return StartupError(null, "needs --out <file>", null, TOOLS[Tool.shellImage].name);
        } else if (tool == Maybe!Tool.of(Tool.compare)&& prefixes.length != COMPARED_IMAGES) {
            return StartupError(null, "needs two PNG files", null, TOOLS[Tool.compare].name);
        } else if (tool == Maybe!Tool.of(Tool.region) && prefixes.length != 1 + REGION_SIDES) {
            return StartupError(null, "needs a PNG file and x0 y0 x1 y1", null, TOOLS[Tool.region].name);
        } else if (wish != Wish.benchLoad && isBenchTuned()) {
            return StartupError(null, "Add --bench-load to use the benchmark's options.");
        } else {
            return StartupError.init;
        }
    }

    void release() {
        prefixes.release();
    }
}
