module app.main;

import core.stdc.stdio : printf;
import core.stdc.stdlib : free, malloc;
import app.bench : BENCH_FLIGHT_LEGS, benchLoad;
import app.drive : NamedDrive;
import app.film : renderFilm;
import app.linked : LINKAGE, LINKED;
import app.script : NamedScript, named;
import app.scripts.drives : DRIVES;
import app.scripts.films : FILMS, NamedFilm;
import app.scripts.tests : LOAD_PLACES;
import app.scripts.views : VIEWS;
import app.session : Session, stopOnSignals;
import app.shots : renderReplay, renderScreenshot;
import base.crash : reportCrashes;
import base.maybe : Maybe;
import base.units : Angle;
import client.arguments : ArgumentCursor, ExitStatus, HELP_OPTION, NOT_A_NUMBER, NO_WORLDS, OUTPUT_OPTION, OptionSpec, StartupError, UNKNOWN_OPTION, VERSION_OPTION, VERSION_TEXT, WORLDGEN_OPTION, WorldgenArgument, numberIn, parseOptions, sliceOf, usageOf;
import client.plugins : Worlds, gatherWorlds;
import client.sampler : Profiling;
import client.world : RENDER_RADIUS;
import common.worldgen.generation : Worldgen;
import plugins.game.bindings : Rules;
import plugins.game.config : ClientConfig, PitchAxis;

enum uint SCREENSHOT_WIDTH = 640;
enum uint SCREENSHOT_HEIGHT = 360;
enum float MOST_COUNT = 1 << 20;
enum string DEFAULT_CONFIG = "caapi.cfg";
template PlaceNamesFrom(size_t index) {
    static if (index + 1 == LOAD_PLACES.length) {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name;
    } else {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name ~ ", " ~ PlaceNamesFrom!(index + 1);
    }
}

enum string PLACE_NAMES = PlaceNamesFrom!0;
enum string UNKNOWN_PLACE = "unknown place, the places are " ~ PLACE_NAMES ~ ", not";
enum string USAGE = "usage: caapi [options] [view or film]\n" ~ usageOf(OPTIONS[]);

enum Option : ubyte {
    worldgen,
    config,
    sensitivity,
    invertY,
    renderRadius,
    capture,
    replay,
    screenshot,
    film,
    drive,
    benchLoad,
    profile,
    from,
    brief,
    checks,
    flightSpeed,
    legs,
    width,
    height,
    renderScale,
    frames,
    output,
    save,
    creative,
    help,
    showVersion,
}

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.worldgen: WORLDGEN_OPTION,
    Option.config: OptionSpec("--config", "<file>", "settings file (default " ~ DEFAULT_CONFIG ~ " in the working directory)"),
    Option.sensitivity: OptionSpec("--sensitivity", "<number>", "mouse turn in radians per count"),
    Option.invertY: OptionSpec("--invert-y", "", "invert vertical mouse look"),
    Option.renderRadius: OptionSpec("--render-radius", "<units>", "how far to draw"),
    Option.capture: OptionSpec("--capture", "<file>", "capture the session as it is played, for --replay to render"),
    Option.replay: OptionSpec("--replay", "<capture>", "render a captured session offscreen instead of a film, a numbered PNG for each thirtieth of a second, into the --film directory"),
    Option.screenshot: OptionSpec("--screenshot", "<png>", "run the named view (app/scripts/views.d) and render it offscreen"),
    Option.film: OptionSpec("--film", "<directory>", "render every step of the named film (app/scripts/films.d) offscreen to numbered PNGs"),
    Option.drive: OptionSpec("--drive", "<name>", "play a drive (app/scripts/drives.d) in the window"),
    Option.benchLoad: OptionSpec("--bench-load", "", "load and flight benchmark"),
    Option.profile: OptionSpec("--profile", "", "sample the threads during the benchmark"),
    Option.from: OptionSpec("--from", "<place>", "start the benchmark at one of these places instead of where the world starts: " ~ PLACE_NAMES),
    Option.brief: OptionSpec("--brief", "", "print only the lines of the benchmark that two runs are compared by"),
    Option.checks: OptionSpec("--checks", "", "print only the benchmark's settle times, frames over the deadline and mesh checks"),
    Option.flightSpeed: OptionSpec("--flight-speed", "<units/s>", "how fast the benchmark flies"),
    Option.legs: OptionSpec("--legs", "<count>", "how many legs of five seconds the benchmark flies (default 6), each reported with its frame times, memory and loaded nodes"),
    Option.width: OptionSpec("--width", "<pixels>", "the benchmark's or screenshot's image width (default 640)"),
    Option.height: OptionSpec("--height", "<pixels>", "the benchmark's or screenshot's image height (default 360)"),
    Option.renderScale: OptionSpec("--render-scale", "<scale>", "the benchmark's scene pixels per image pixel along each axis (default the setting's default)"),
    Option.frames: OptionSpec("--frames", "<prefix>", "write some of the benchmark's frames as they were shown: <prefix>-load<frame>.png at each power of two of the load's frames, <prefix>-flight<frame>.png every second of flight"),
    Option.output: OUTPUT_OPTION,
    Option.save: OptionSpec("--save", "<file>", "save to this file instead of <world>-<number>.save in the user data folder; with --screenshot, render the spot and view the save holds"),
    Option.creative: OptionSpec("--creative", "", "creative mode: take any block from the catalog, mine fast, fly, noclip, change worlds, test doses"),
    Option.help: HELP_OPTION,
    Option.showVersion: VERSION_OPTION,
];

enum RunKind : ubyte {
    play,
    help,
    showVersion,
    benchLoad,
}

enum Detail : ubyte {
    full,
    brief,
    checks,
}

enum WorldChoice : ubyte {
    picked,
    given,
}

struct Arguments {
    StartupError error;
    const(char)* program;
    const(char)* configPath = DEFAULT_CONFIG;
    const(char)* capturePath;
    const(char)* replayPath;
    const(char)* screenshotPath;
    const(char)* filmPath;
    const(char)* reportPath;
    const(char)* framesPrefix;
    const(char)* savePath;
    const(char)* viewName;
    const(NamedScript)* view;
    const(NamedFilm)* film;
    const(NamedDrive)* drive;
    const(NamedScript)* from;
    Worldgen worldgen;
    Maybe!float sensitivity;
    float renderRadius = RENDER_RADIUS;
    float flightSpeed = 0;
    uint flightLegs = BENCH_FLIGHT_LEGS;
    uint benchWidth = SCREENSHOT_WIDTH;
    uint benchHeight = SCREENSHOT_HEIGHT;
    Maybe!float renderScale;
    PitchAxis pitchAxis;
    RunKind kind;
    Profiling profiling;
    Detail detail;
    Rules rules;
    WorldChoice worldChoice;
    Worlds* worlds;

    bool isWorldGiven() const {
        return worldChoice == WorldChoice.given || savePath !is null;
    }

    static Arguments fromArgv(Worlds* worlds, int argc, char** argv) {
        Arguments arguments = Arguments(StartupError.init, argv[0]);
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
            case Option.config:
                configPath = cursor.next();
                break;
            case Option.sensitivity:
                parseSensitivity(cursor.next());
                break;
            case Option.invertY:
                pitchAxis = PitchAxis.inverted;
                break;
            case Option.renderRadius:
                parsePositive(renderRadius, option, cursor.next());
                break;
            case Option.capture:
                capturePath = cursor.next();
                break;
            case Option.replay:
                replayPath = cursor.next();
                break;
            case Option.screenshot:
                screenshotPath = cursor.next();
                break;
            case Option.film:
                filmPath = cursor.next();
                break;
            case Option.drive:
                parseDrive(cursor.next());
                break;
            case Option.benchLoad:
                kind = RunKind.benchLoad;
                break;
            case Option.profile:
                profiling = Profiling.on;
                break;
            case Option.from:
                parseFrom(cursor.next());
                break;
            case Option.brief:
                detail = Detail.brief;
                break;
            case Option.checks:
                detail = Detail.checks;
                break;
            case Option.flightSpeed:
                parsePositive(flightSpeed, option, cursor.next());
                break;
            case Option.legs:
                parsePositiveCount(flightLegs, option, cursor.next());
                break;
            case Option.width:
                parsePositiveCount(benchWidth, option, cursor.next());
                break;
            case Option.height:
                parsePositiveCount(benchHeight, option, cursor.next());
                break;
            case Option.renderScale:
                float scale = 0;
                parsePositive(scale, option, cursor.next());
                renderScale = Maybe!float.of(scale);
                break;
            case Option.frames:
                framesPrefix = cursor.next();
                break;
            case Option.output:
                reportPath = cursor.next();
                break;
            case Option.save:
                savePath = cursor.next();
                break;
            case Option.creative:
                rules = Rules.creative;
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
        } else if (viewName !is null) {
            error = StartupError(null, "only one view is rendered, unexpected", argument);
        } else {
            viewName = argument;
            view = named(VIEWS, sliceOf(argument));
            film = named(FILMS, sliceOf(argument));
            if (view is null && film is null) {
                error = StartupError(null, "unknown view or film", argument);
            }
        }
    }

    void parseWorldgen(ref ArgumentCursor cursor) {
        WorldgenArgument parsed = WorldgenArgument.from(cursor, *worlds);
        worldgen = parsed.worldgen;
        error = parsed.error;
        worldChoice = WorldChoice.given;
    }

    void parseDrive(const(char)* text) {
        drive = named(DRIVES, sliceOf(text));
        if (drive is null) {
            error = StartupError(null, "unknown drive", text);
        }
    }

    void parseFrom(const(char)* text) {
        from = named(LOAD_PLACES[], sliceOf(text));
        if (from is null) {
            error = StartupError(null, UNKNOWN_PLACE.ptr, text);
        }
    }

    void parseSensitivity(const(char)* text) {
        sensitivity = numberIn(text);
        if (!sensitivity.exists) {
            error = StartupError(null, NOT_A_NUMBER, text, OPTIONS[Option.sensitivity].name);
        }
    }

    void parsePositive(ref float into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value > 0) {
            into = number.value;
        } else {
            error = StartupError(null, "needs a positive number, got", text, OPTIONS[option].name);
        }
    }

    void parsePositiveCount(ref uint into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value >= 1 && number.value <= MOST_COUNT && cast(uint) number.value == number.value) {
            into = cast(uint) number.value;
        } else {
            error = StartupError(null, "needs a positive whole number, got", text, OPTIONS[option].name);
        }
    }

    StartupError onlyFor(Option option, Option tool) const {
        return StartupError(null, "is only for", OPTIONS[tool].name.ptr, OPTIONS[option].name);
    }

    StartupError mixed(Option other) const {
        return StartupError(null, "does not mix with", OPTIONS[other].name.ptr, OPTIONS[Option.drive].name);
    }

    bool isTool() const {
        return screenshotPath !is null || filmPath !is null || drive !is null || kind == RunKind.benchLoad;
    }

    StartupError usageError() const {
        if (kind == RunKind.help || kind == RunKind.showVersion) {
            return StartupError.init;
        } else if (profiling == Profiling.on && kind != RunKind.benchLoad) {
            return onlyFor(Option.profile, Option.benchLoad);
        } else if (from !is null && kind != RunKind.benchLoad) {
            return onlyFor(Option.from, Option.benchLoad);
        } else if (detail == Detail.brief && kind != RunKind.benchLoad) {
            return onlyFor(Option.brief, Option.benchLoad);
        } else if (flightSpeed > 0 && kind != RunKind.benchLoad) {
            return onlyFor(Option.flightSpeed, Option.benchLoad);
        } else if (flightLegs != BENCH_FLIGHT_LEGS && kind != RunKind.benchLoad) {
            return onlyFor(Option.legs, Option.benchLoad);
        } else if ((benchWidth != SCREENSHOT_WIDTH || benchHeight != SCREENSHOT_HEIGHT) && kind != RunKind.benchLoad && screenshotPath is null) {
            return StartupError(null, "is only for --bench-load and --screenshot", null, OPTIONS[Option.width].name);
        } else if (renderScale.exists && kind != RunKind.benchLoad) {
            return onlyFor(Option.renderScale, Option.benchLoad);
        } else if (framesPrefix !is null && kind != RunKind.benchLoad) {
            return onlyFor(Option.frames, Option.benchLoad);
        } else if (drive !is null && screenshotPath !is null) {
            return mixed(Option.screenshot);
        } else if (drive !is null && kind == RunKind.benchLoad) {
            return mixed(Option.benchLoad);
        } else if (screenshotPath !is null && view is null && savePath is null) {
            return StartupError(null, "needs a view, or --save <file> to render the spot a save holds", null, OPTIONS[Option.screenshot].name);
        } else if (screenshotPath !is null && view !is null && savePath !is null) {
            return StartupError(null, "renders a view or a save, not both:", viewName, OPTIONS[Option.screenshot].name);
        } else if (replayPath !is null && filmPath is null) {
            return StartupError(null, "needs --film <directory> to say where its frames go", null, OPTIONS[Option.replay].name);
        } else if (replayPath !is null && film !is null) {
            return StartupError(null, "renders a capture, not a named film:", viewName, OPTIONS[Option.replay].name);
        } else if (filmPath !is null && film is null && replayPath is null) {
            return StartupError(null, "needs a film", null, OPTIONS[Option.film].name);
        } else if (screenshotPath is null && filmPath is null && viewName !is null) {
            return StartupError(null, "nothing was asked to render this view or film", viewName);
        } else if (!isTool() && reportPath !is null) {
            return StartupError(null, "is only for a tool, not for playing", null, OPTIONS[Option.output].name);
        } else if (isTool() && screenshotPath is null && savePath !is null) {
            return StartupError(null, "is only for playing or --screenshot, not for another tool", null, OPTIONS[Option.save].name);
        } else if (isTool() && capturePath !is null) {
            return StartupError(null, "is only for playing, not for a tool", null, OPTIONS[Option.capture].name);
        } else {
            return StartupError.init;
        }
    }
}

ExitStatus runWindowed(Arguments arguments) {
    stopOnSignals();
    Session* session = cast(Session*) malloc(Session.sizeof);
    *session = Session.init;
    session.config = ClientConfig.fromFile(LINKAGE.extras, arguments.configPath);
    session.configPath = arguments.configPath;
    session.controls.bindings = session.config.bindings;
    session.chosenSave = arguments.savePath;
    session.flow.rules = arguments.rules;
    if (arguments.drive !is null) {
        session.flow.rules = Rules.creative;
    }
    if (arguments.sensitivity.exists) {
        session.config.mouseTurnPerCount = Angle(arguments.sensitivity.value);
    }
    if (arguments.pitchAxis == PitchAxis.inverted) {
        session.config.pitchAxis = PitchAxis.inverted;
    }
    ExitStatus status = session.run(arguments);
    free(session);
    return status;
}

extern (C) int main(int argc, char** argv) {
    reportCrashes();
    Worlds* worlds = gatherWorlds(LINKED[]);
    Arguments arguments = Arguments.fromArgv(worlds, argc, argv);
    if (arguments.error.isPresent()) {
        arguments.error.report(argv[0]);
        return ExitStatus.usage;
    } else if (arguments.kind == RunKind.help) {
        printf("%.*s", cast(int) USAGE.length, USAGE.ptr);
        return ExitStatus.ok;
    } else if (arguments.kind == RunKind.showVersion) {
        printf("%s", VERSION_TEXT.ptr);
        return ExitStatus.ok;
    } else if (worlds.worldCount() == 0) {
        StartupError(null, NO_WORLDS).report(argv[0]);
        return ExitStatus.failed;
    } else if (arguments.kind == RunKind.benchLoad) {
        return benchLoad(arguments);
    } else if (arguments.screenshotPath !is null) {
        return renderScreenshot(arguments);
    } else if (arguments.replayPath !is null) {
        return renderReplay(arguments);
    } else if (arguments.filmPath !is null) {
        return renderFilm(arguments);
    } else {
        return runWindowed(arguments);
    }
}
