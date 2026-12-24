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
import plugins.game.config : ClientConfig, ConfigEntry, PitchAxis;
import plugins.game.menuscreen : DEFAULT_MOUSE_TURN;

enum uint SCREENSHOT_WIDTH = 640;
enum uint SCREENSHOT_HEIGHT = 360;
enum float MOST_COUNT = 1 << 20;
enum uint MOST_GIVEN_SETTINGS = 9;
enum string DEFAULT_CONFIG = "caapi.cfg";
template PlaceNamesFrom(size_t index) {
    static if (index + 1 == LOAD_PLACES.length) {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name;
    } else {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name ~ ", " ~ PlaceNamesFrom!(index + 1);
    }
}

enum string PLACE_NAMES = PlaceNamesFrom!0;
enum string UNKNOWN_PLACE = "The places are " ~ PLACE_NAMES ~ ". Unknown place";
enum string USAGE = "Usage: caapi [options]\n\nPlaying\n" ~ usageOf(OPTIONS[0 .. PLAY_OPTIONS]) ~ "\nDevelopment\n" ~ usageOf(OPTIONS[PLAY_OPTIONS .. $]);
enum size_t PLAY_OPTIONS = Option.replay;

enum Option : ubyte {
    save,
    creative,
    config,
    sensitivity,
    invertY,
    setting,
    renderRadius,
    worldgen,
    capture,
    help,
    showVersion,
    replay,
    list,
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
}

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.worldgen: WORLDGEN_OPTION,
    Option.config: OptionSpec("--config", "<file>", "Settings file. Default: " ~ DEFAULT_CONFIG ~ " in the current folder."),
    Option.sensitivity: OptionSpec("--sensitivity", "<percent>", "Mouse speed, in percent."),
    Option.invertY: OptionSpec("--invert-y", "", "Invert looking up and down."),
    Option.setting: OptionSpec("--set", "<name>=<value>", "Use another value for a setting, written as in the settings file. Can be given more than once."),
    Option.renderRadius: OptionSpec("--render-radius", "<distance>", "How far to draw."),
    Option.capture: OptionSpec("--capture", "<file>", "Record the session to a file."),
    Option.replay: OptionSpec("--replay", "<recording>", "Render a recorded session to numbered PNG files, 30 for each second, in the --film folder."),
    Option.list: OptionSpec("--list", "", "Print the names of the views, films and drives."),
    Option.screenshot: OptionSpec("--screenshot", "<png>", "Render a view, or with --save the view from where the save left off."),
    Option.film: OptionSpec("--film", "<folder>", "Render a film to numbered PNG files."),
    Option.drive: OptionSpec("--drive", "<name>", "Play a scripted drive in the window."),
    Option.benchLoad: OptionSpec("--bench-load", "", "Benchmark loading and flying."),
    Option.profile: OptionSpec("--profile", "", "Sample the threads during the benchmark."),
    Option.from: OptionSpec("--from", "<place>", "Where the benchmark starts: " ~ PLACE_NAMES ~ "."),
    Option.brief: OptionSpec("--brief", "", "Print a short benchmark report."),
    Option.checks: OptionSpec("--checks", "", "Print only load times, slow frames and mesh checks."),
    Option.flightSpeed: OptionSpec("--flight-speed", "<speed>", "How fast the benchmark flies."),
    Option.legs: OptionSpec("--legs", "<count>", "How many times the benchmark flies for 5 seconds. Default: 6."),
    Option.width: OptionSpec("--width", "<pixels>", "Width of the benchmark or screenshot. Default: 640."),
    Option.height: OptionSpec("--height", "<pixels>", "Height of the benchmark or screenshot. Default: 360."),
    Option.renderScale: OptionSpec("--render-scale", "<scale>", "Render scale for the benchmark. Default: the value in the settings."),
    Option.frames: OptionSpec("--frames", "<prefix>", "Write some of the benchmark's frames to <prefix>-load<frame>.png and <prefix>-flight<frame>.png."),
    Option.output: OUTPUT_OPTION,
    Option.save: OptionSpec("--save", "<file>", "Play this save. A new world is saved there if the file does not exist."),
    Option.creative: OptionSpec("--creative", "", "Start in Creative mode. You can also pick it under New world."),
    Option.help: HELP_OPTION,
    Option.showVersion: VERSION_OPTION,
];

enum RunKind : ubyte {
    play,
    help,
    showVersion,
    list,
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
    const(char)*[MOST_GIVEN_SETTINGS] settings;
    uint settingCount;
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
            case Option.setting:
                parseSetting(cursor.next());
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
            case Option.list:
                kind = RunKind.list;
                cursor.stop();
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
            error = StartupError(null, "Give only 1 view. Remove", argument);
        } else {
            viewName = argument;
            view = named(VIEWS, sliceOf(argument));
            film = named(FILMS, sliceOf(argument));
            if (view is null && film is null) {
                error = StartupError(null, "Unknown view or film", argument);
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
            error = StartupError(null, "Unknown drive", text);
        }
    }

    void parseFrom(const(char)* text) {
        from = named(LOAD_PLACES[], sliceOf(text));
        if (from is null) {
            error = StartupError(null, UNKNOWN_PLACE.ptr, text);
        }
    }

    void parseSetting(const(char)* text) {
        if (ConfigEntry.fromLine(sliceOf(text)).key.length == 0) {
            error = StartupError(null, "needs <name>=<value>, not", text, OPTIONS[Option.setting].name);
        } else if (settingCount == MOST_GIVEN_SETTINGS) {
            error = StartupError(null, "was given too many times. Remove", text, OPTIONS[Option.setting].name);
        } else {
            settings[settingCount] = text;
            settingCount += 1;
        }
    }

    void applySettings(ref ClientConfig config) const {
        foreach (text; settings[0 .. settingCount]) {
            config.apply(LINKAGE.extras, ConfigEntry.fromLine(sliceOf(text)));
        }
    }

    void parseSensitivity(const(char)* text) {
        Maybe!float percent = numberIn(text);
        if (percent.exists) {
            sensitivity = Maybe!float.of(percent.value / 100 * DEFAULT_MOUSE_TURN);
        } else {
            error = StartupError(null, NOT_A_NUMBER, text, OPTIONS[Option.sensitivity].name);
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

    void parsePositiveCount(ref uint into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value >= 1 && number.value <= MOST_COUNT && cast(uint) number.value == number.value) {
            into = cast(uint) number.value;
        } else {
            error = StartupError(null, "needs a whole number above 0, not", text, OPTIONS[option].name);
        }
    }

    StartupError onlyFor(Option option, Option tool) const {
        return StartupError(null, "works only with", OPTIONS[tool].name.ptr, OPTIONS[option].name);
    }

    StartupError mixed(Option other) const {
        return StartupError(null, "cannot be used with", OPTIONS[other].name.ptr, OPTIONS[Option.drive].name);
    }

    bool isTool() const {
        return screenshotPath !is null || filmPath !is null || drive !is null || kind == RunKind.benchLoad;
    }

    StartupError usageError() const {
        if (kind == RunKind.help || kind == RunKind.showVersion || kind == RunKind.list) {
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
            return StartupError(null, "works only with --bench-load and --screenshot", null, OPTIONS[Option.width].name);
        } else if (renderScale.exists && kind != RunKind.benchLoad) {
            return onlyFor(Option.renderScale, Option.benchLoad);
        } else if (settingCount > 0 && kind == RunKind.benchLoad) {
            return StartupError(null, "cannot be used with --bench-load", null, OPTIONS[Option.setting].name);
        } else if (framesPrefix !is null && kind != RunKind.benchLoad) {
            return onlyFor(Option.frames, Option.benchLoad);
        } else if (drive !is null && screenshotPath !is null) {
            return mixed(Option.screenshot);
        } else if (drive !is null && kind == RunKind.benchLoad) {
            return mixed(Option.benchLoad);
        } else if (screenshotPath !is null && view is null && savePath is null) {
            return StartupError(null, "needs a view or --save <file>", null, OPTIONS[Option.screenshot].name);
        } else if (screenshotPath !is null && view !is null && savePath !is null) {
            return StartupError(null, "takes a view or --save, not both. Remove", viewName, OPTIONS[Option.screenshot].name);
        } else if (replayPath !is null && filmPath is null) {
            return StartupError(null, "needs --film <folder> for its frames", null, OPTIONS[Option.replay].name);
        } else if (replayPath !is null && film !is null) {
            return StartupError(null, "takes a recording, not a film. Remove", viewName, OPTIONS[Option.replay].name);
        } else if (filmPath !is null && film is null && replayPath is null) {
            return StartupError(null, "needs a film", null, OPTIONS[Option.film].name);
        } else if (screenshotPath is null && filmPath is null && viewName !is null) {
            return StartupError(null, "Add --screenshot or --film to render", viewName);
        } else if (!isTool() && reportPath !is null) {
            return StartupError(null, "works only with --bench-load", null, OPTIONS[Option.output].name);
        } else if (isTool() && screenshotPath is null && savePath !is null) {
            return StartupError(null, "works only for playing or with --screenshot", null, OPTIONS[Option.save].name);
        } else if (isTool() && capturePath !is null) {
            return StartupError(null, "works only for playing", null, OPTIONS[Option.capture].name);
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
    arguments.applySettings(session.config);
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

void printNames(Named)(string title, const(Named)[] all) {
    printf("%.*s\n", cast(int) title.length, title.ptr);
    foreach (ref each; all) {
        printf("  %.*s\n", cast(int) each.name.length, each.name.ptr);
    }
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
    } else if (arguments.kind == RunKind.list) {
        printNames("Views", VIEWS);
        printNames("Films", FILMS);
        printNames("Drives", DRIVES);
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
