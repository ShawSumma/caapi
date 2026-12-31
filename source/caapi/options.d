module caapi.options;

import base.maybe : Maybe;
import base.names : ENUM_NAMES, enumNamed;
import caapi.drive : Drive;
import client.arguments : ArgumentCursor, HELP_OPTION, NOT_A_NUMBER, OUTPUT_OPTION, OptionSpec, StartupError, UNKNOWN_OPTION, VERSION_OPTION, WORLDGEN_OPTION, WorldgenArgument, numberIn, parseOptions, sliceOf, usageOf;
import client.plugins : Worlds;
import client.world : RENDER_RADIUS;
import common.worldgen.generation : Worldgen;
import plugins.controls.bindings : Extra, Rules;
import plugins.controls.config : ClientConfig, ConfigEntry, PitchAxis, Setting;
import plugins.screens.menuscreen : DEFAULT_MOUSE_TURN;

enum string DEFAULT_CONFIG = "caapi.cfg";
enum uint SCREENSHOT_WIDTH = 640;
enum uint SCREENSHOT_HEIGHT = 360;
enum uint MOST_GIVEN_SETTINGS = 9;
enum float MOST_PIXELS = 1 << 14;
enum float PERCENT = 100;

enum Option : ubyte {
    save,
    creative,
    worldgen,
    config,
    sensitivity,
    invertY,
    setting,
    renderRadius,
    screenshot,
    width,
    height,
    capture,
    replay,
    film,
    drive,
    output,
    help,
    showVersion,
}

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.save: OptionSpec("--save", "<file>", "Play this save. A new world is saved there if the file does not exist."),
    Option.creative: OptionSpec("--creative", "", "Start in Creative mode. You can also pick it under New world."),
    Option.worldgen: WORLDGEN_OPTION,
    Option.config: OptionSpec("--config", "<file>", "Settings file. Default: " ~ DEFAULT_CONFIG ~ " in the current folder."),
    Option.sensitivity: OptionSpec("--sensitivity", "<percent>", "Mouse speed, in percent."),
    Option.invertY: OptionSpec("--invert-y", "", "Invert looking up and down."),
    Option.setting: OptionSpec("--set", "<name>=<value>", "Use another value for a setting, written as in the settings file. Can be given more than once."),
    Option.renderRadius: OptionSpec("--render-radius", "<distance>", "How far to draw."),
    Option.screenshot: OptionSpec("--screenshot", "<png>", "Render the start of a world and quit, or with --save the view from where the save left off."),
    Option.width: OptionSpec("--width", "<pixels>", "Width of the screenshot. Default: 640."),
    Option.height: OptionSpec("--height", "<pixels>", "Height of the screenshot. Default: 360."),
    Option.capture: OptionSpec("--capture", "<file>", "Record the session to a file."),
    Option.replay: OptionSpec("--replay", "<recording>", "Render a recorded session to numbered PNG files, 30 for each second, in the --film folder."),
    Option.film: OptionSpec("--film", "<folder>", "Where --replay writes its pictures."),
    Option.drive: OptionSpec("--drive", "walk | fly | turn | menus", "Play a scripted drive in the window and report how each frame went. The menus drive starts two new worlds and saves them."),
    Option.output: OUTPUT_OPTION,
    Option.help: HELP_OPTION,
    Option.showVersion: VERSION_OPTION,
];
enum string USAGE = "Usage: caapi [options]\n\n" ~ usageOf(OPTIONS);

enum Wish : ubyte {
    play,
    replay,
    help,
    showVersion,
}

struct Arguments {
    StartupError error;
    const(Worlds)* worlds;
    Maybe!Worldgen worldgen;
    const(char)* savePath;
    const(char)* configPath = DEFAULT_CONFIG;
    const(char)* screenshotPath;
    const(char)* capturePath;
    const(char)* replayPath;
    const(char)* filmPath;
    const(char)* reportPath;
    Maybe!Drive drive;
    Maybe!uint width;
    Maybe!uint height;
    Maybe!float sensitivity;
    float renderRadius = RENDER_RADIUS;
    const(char)*[MOST_GIVEN_SETTINGS] settings;
    uint settingCount;
    PitchAxis pitchAxis;
    Rules rules;
    Wish wish;

    static Arguments fromArgv(const(Worlds)* worlds, int count, char** given) {
        Arguments made;
        made.worlds = worlds;
        parseOptions!Option(made, OPTIONS[], count, given);
        return made;
    }

    void applyPositional(const(char)* argument) {
        error = StartupError(null, UNKNOWN_OPTION, argument);
    }

    void apply(Option option, ref ArgumentCursor cursor) {
        final switch (option) {
            case Option.save:
                savePath = cursor.next();
                break;
            case Option.creative:
                rules = Rules.creative;
                break;
            case Option.worldgen:
                WorldgenArgument chosen = WorldgenArgument.from(cursor, *worlds);
                error = chosen.error;
                worldgen = Maybe!Worldgen.of(chosen.worldgen);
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
                parseRadius(cursor.next());
                break;
            case Option.screenshot:
                screenshotPath = cursor.next();
                break;
            case Option.width:
                parsePixels(width, option, cursor.next());
                break;
            case Option.height:
                parsePixels(height, option, cursor.next());
                break;
            case Option.capture:
                capturePath = cursor.next();
                break;
            case Option.replay:
                replayPath = cursor.next();
                wish = Wish.replay;
                break;
            case Option.film:
                filmPath = cursor.next();
                break;
            case Option.drive:
                parseDrive(cursor.next());
                break;
            case Option.output:
                reportPath = cursor.next();
                break;
            case Option.help:
                wish = Wish.help;
                cursor.stop();
                break;
            case Option.showVersion:
                wish = Wish.showVersion;
                cursor.stop();
                break;
        }
    }

    void parseDrive(const(char)* text) {
        drive = enumNamed!Drive(sliceOf(text));
        if (!drive.exists) {
            error = StartupError(ENUM_NAMES!Drive[], "Unknown drive", text);
        }
    }

    void parseSensitivity(const(char)* text) {
        Maybe!float percent = numberIn(text);
        if (percent.exists) {
            sensitivity = Maybe!float.of(percent.value / PERCENT * DEFAULT_MOUSE_TURN);
        } else {
            error = StartupError(null, NOT_A_NUMBER, text, OPTIONS[Option.sensitivity].name);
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

    void parseRadius(const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value > 0) {
            renderRadius = number.value;
        } else {
            error = StartupError(null, "needs a number above 0, not", text, OPTIONS[Option.renderRadius].name);
        }
    }

    void parsePixels(ref Maybe!uint into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value >= 1 && number.value <= MOST_PIXELS && cast(uint) number.value == number.value) {
            into = Maybe!uint.of(cast(uint) number.value);
        } else {
            error = StartupError(null, "needs a whole number of pixels from 1 to 16384, not", text, OPTIONS[option].name);
        }
    }

    StartupError usageError() const {
        if (wish == Wish.play && screenshotPath is null && (width.exists || height.exists)) {
            return StartupError(null, "Add --screenshot to use --width and --height.");
        } else if (wish == Wish.replay && filmPath is null) {
            return StartupError(null, "needs --film <folder> for its pictures", null, OPTIONS[Option.replay].name);
        } else if (wish == Wish.play && filmPath !is null) {
            return StartupError(null, "works only with", OPTIONS[Option.replay].name.ptr, OPTIONS[Option.film].name);
        } else if (drive.exists && (wish == Wish.replay || screenshotPath !is null || savePath !is null)) {
            return StartupError(null, "cannot be used with --replay, --screenshot or --save", null, OPTIONS[Option.drive].name);
        } else if (reportPath !is null && !drive.exists) {
            return StartupError(null, "works only with", OPTIONS[Option.drive].name.ptr, OPTIONS[Option.output].name);
        } else if (capturePath !is null && (wish == Wish.replay || screenshotPath !is null || drive.exists)) {
            return StartupError(null, "works only for playing", null, OPTIONS[Option.capture].name);
        } else {
            return StartupError.init;
        }
    }

    ClientConfig config(const(Extra)[] extras) const {
        ClientConfig made = ClientConfig.fromFile(extras, configPath);
        foreach (text; settings[0 .. settingCount]) {
            made.apply(extras, ConfigEntry.fromLine(sliceOf(text)));
        }
        if (sensitivity.exists) {
            made.set(Setting.sensitivity, sensitivity.value);
        }
        if (pitchAxis == PitchAxis.inverted) {
            made.pitchAxis = PitchAxis.inverted;
        }
        return made;
    }
}
