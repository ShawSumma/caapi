module client.arguments;

import core.stdc.stdio : FILE, fclose, fopen, fprintf, stderr, stdout;
import core.stdc.stdlib : strtof;
import core.stdc.string : strlen;
import base.maybe : Maybe;
import client.plugins : Worlds, savedAs;
import common.worldgen.generation : Worldgen, degreesToRadians;
import common.worldgen.world : Choices, World;

enum string VERSION = "0.0.3";
enum string VERSION_TEXT = "caapi " ~ VERSION ~ "\n";
enum string UNKNOWN_OPTION = "Unknown option";
enum string NOT_A_NUMBER = "needs a number, not";
enum string REPORT_UNOPENED = "Could not write the report to";
enum size_t HELP_COLUMN = 30;

enum string WORLD_WORD = "world";
enum string SCENE_WORD = "scene";
enum string PLANE_WORD = "plane";
immutable string[3] WORLDGEN_WORDS = [WORLD_WORD, SCENE_WORD, PLANE_WORD];

enum OptionSpec WORLDGEN_OPTION = OptionSpec("--worldgen", "world <name> | scene <name> [choices] | plane <degrees>", "The world to play.");
enum OptionSpec OUTPUT_OPTION = OptionSpec("--out", "<file>", "Where to write the report. Default: the terminal.");
enum OptionSpec HELP_OPTION = OptionSpec("--help", "", "Show this text.");
enum OptionSpec VERSION_OPTION = OptionSpec("--version", "", "Show the version.");

enum ExitStatus : int {
    ok = 0,
    failed = 1,
    usage = 2,
}

ExitStatus exitStatus(bool succeeded) {
    if (succeeded) {
        return ExitStatus.ok;
    } else {
        return ExitStatus.failed;
    }
}

struct StartupError {
    const(string)[] choices;
    const(char)* message;
    const(char)* argument;
    const(char)[] flag;
    const(World)[] worlds;

    bool isPresent() const {
        return message !is null;
    }

    void report(const(char)* program) const {
        fprintf(stderr, "%s: ", program);
        if (flag.length > 0) {
            fprintf(stderr, "%.*s ", cast(int) flag.length, flag.ptr);
        }
        fprintf(stderr, "%s", message);
        if (argument !is null) {
            fprintf(stderr, " '%s'", argument);
        }
        foreach (index, choice; choices) {
            fprintf(stderr, "%s%.*s", choiceSeparator(index), cast(int) choice.length, choice.ptr);
        }
        foreach (index, ref world; worlds) {
            fprintf(stderr, "%s%.*s", choiceSeparator(index), cast(int) world.saveName.length, world.saveName.ptr);
        }
        fprintf(stderr, "\n");
    }
}

immutable(char)* choiceSeparator(size_t index) {
    if (index == 0) {
        return ". Use one of: ";
    } else {
        return ", ";
    }
}

struct OptionSpec {
    string name;
    string value;
    string help;
}

string usageOf()(const(OptionSpec)[] options) {
    string text;
    foreach (option; options) {
        string line = "  " ~ option.name;
        if (option.value.length > 0) {
            line ~= " " ~ option.value;
        }
        if (line.length + 2 > HELP_COLUMN) {
            text ~= line ~ "\n";
            line = "";
        }
        while (line.length < HELP_COLUMN) {
            line ~= " ";
        }
        text ~= line ~ option.help ~ "\n";
    }
    return text;
}

Maybe!E optionNamed(E)(const(OptionSpec)[] options, const(char)[] name) {
    uint index = 0;
    while (index < options.length && options[index].name != name) {
        index += 1;
    }
    if (index < options.length) {
        return Maybe!E.of(cast(E) index);
    } else {
        return Maybe!E.init;
    }
}

const(char)[] sliceOf(const(char)* text) {
    return text[0 .. strlen(text)];
}

struct ArgumentCursor {
    char** argv;
    int count;
    int index = 1;

    bool hasMore() const {
        return index < count;
    }

    const(char)* next() {
        const(char)* argument = argv[index];
        index += 1;
        return argument;
    }

    void stop() {
        index = count;
    }
}

void parseOptions(E, A)(ref A arguments, const(OptionSpec)[] options, int argc, char** argv) {
    ArgumentCursor cursor = ArgumentCursor(argv, argc);
    while (cursor.hasMore && !arguments.error.isPresent()) {
        const(char)* argument = cursor.next();
        Maybe!E option = optionNamed!E(options, sliceOf(argument));
        if (!option.exists) {
            arguments.applyPositional(argument);
        } else if (options[option.value].value.length > 0 && !cursor.hasMore) {
            arguments.error = StartupError(null, "needs a value", null, options[option.value].name);
        } else {
            arguments.apply(option.value, cursor);
        }
    }
    if (!arguments.error.isPresent()) {
        arguments.error = arguments.usageError();
    }
}

FILE* openReport(const(char)* path) {
    if (path is null) {
        return stdout;
    } else {
        return fopen(path, "w");
    }
}

void closeReport(FILE* report) {
    if (report !is stdout) {
        fclose(report);
    }
}

Maybe!float numberIn(const(char)* text) {
    const(char)* end;
    float value = strtof(text, &end);
    if (end != text && *end == 0) {
        return Maybe!float.of(value);
    } else {
        return Maybe!float.init;
    }
}

struct WorldgenArgument {
    StartupError error;
    Worldgen worldgen;

    static WorldgenArgument from(ref ArgumentCursor cursor, ref const Worlds worlds) {
        const(char)* kindText = cursor.next();
        switch (sliceOf(kindText)) {
            case WORLD_WORD:
                return WorldgenArgument.ofWorld(cursor, worlds);
            case SCENE_WORD:
                return WorldgenArgument.ofScene(cursor, worlds);
            case PLANE_WORD:
                return WorldgenArgument.plane(cursor, worlds);
            default:
                return WorldgenArgument(StartupError(WORLDGEN_WORDS[], "Unknown world type", kindText), Worldgen.init);
        }
    }

    static WorldgenArgument plane(ref ArgumentCursor cursor, ref const Worlds worlds) {
        if (!cursor.hasMore) {
            return WorldgenArgument(StartupError(null, "Add the tilt of the plane in degrees."), Worldgen.init);
        } else {
            const(char)* text = cursor.next();
            Maybe!float tilt = numberIn(text);
            if (!tilt.exists) {
                return WorldgenArgument(StartupError(null, "The tilt of the plane must be a number, not", text), Worldgen.init);
            } else {
                return WorldgenArgument(StartupError.init, Worldgen.fromPlane(&worlds.worlds.ptr[0], degreesToRadians(tilt.value)));
            }
        }
    }

    static WorldgenArgument unknown(const(World)[] offered, const(char)* message, const(char)* text) {
        return WorldgenArgument(StartupError(null, message, text, null, offered), Worldgen.init);
    }

    static WorldgenArgument ofWorld(ref ArgumentCursor cursor, ref const Worlds worlds) {
        if (!cursor.hasMore) {
            return unknown(worlds.worlds.slice(), "Add the name of a world", null);
        } else {
            const(char)* text = cursor.next();
            const(World)* world = savedAs(worlds.worlds, sliceOf(text));
            if (world is null) {
                return unknown(worlds.worlds.slice(), "Unknown world", text);
            } else {
                return WorldgenArgument(StartupError.init, Worldgen.fromWorld(world));
            }
        }
    }

    static WorldgenArgument ofScene(ref ArgumentCursor cursor, ref const Worlds worlds) {
        if (!cursor.hasMore) {
            return unknown(worlds.scenes.slice(), "Add the name of a scene", null);
        } else {
            const(char)* text = cursor.next();
            const(World)* scene = savedAs(worlds.scenes, sliceOf(text));
            if (scene is null) {
                return unknown(worlds.scenes.slice(), "Unknown scene", text);
            } else {
                return WorldgenArgument.chosen(cursor, scene, text);
            }
        }
    }

    static WorldgenArgument chosen(ref ArgumentCursor cursor, const(World)* scene, const(char)* text) {
        Choices choices;
        StartupError refusal;
        size_t index = 0;
        while (index < scene.parameters.length && !refusal.isPresent()) {
            refusal = pick(cursor, scene.parameters[index].choices, text, choices.picked[index]);
            index += 1;
        }
        if (refusal.isPresent()) {
            return WorldgenArgument(refusal, Worldgen.init);
        } else {
            return WorldgenArgument(StartupError.init, Worldgen.fromWorld(scene, choices));
        }
    }

    static StartupError pick(ref ArgumentCursor cursor, const(string)[] choices, const(char)* text, ref ubyte picked) {
        if (!cursor.hasMore) {
            return StartupError(choices, "Add another choice for", text);
        } else {
            const(char)* choice = cursor.next();
            Maybe!ubyte found = choiceNamed(choices, sliceOf(choice));
            if (!found.exists) {
                return StartupError(choices, "Unknown choice", choice);
            } else {
                picked = found.value;
                return StartupError.init;
            }
        }
    }
}

Maybe!ubyte choiceNamed(const(string)[] choices, const(char)[] name) {
    ubyte index = 0;
    while (index < choices.length && choices[index] != name) {
        index += 1;
    }
    if (index < choices.length) {
        return Maybe!ubyte.of(index);
    } else {
        return Maybe!ubyte.init;
    }
}
