module plugins.game.config;

import core.stdc.math : expf, logf;
import core.stdc.stdlib : strtof;
import core.stdc.string : strlen;
import base.array : Array;
import base.maybe : Maybe;
import base.names : textFor;
import base.numbers : clamped;
import base.stdio : FILE, fclose, fgets, fopen, printed;
import base.units : Angle, AngularSpeed, Length, Ratio;
import client.texels : SubpixelFit, Subpixels;
import common.node : BlockShape;
import plugins.game.bindings : BINDING_PREFIX, Bindings, Bound, Extra, boundCount, nameOf;

enum size_t CONFIG_LINE_CAPACITY = 256;

enum PitchAxis : ubyte {
    normal,
    inverted,
}

float pitchSign(PitchAxis axis) {
    if (axis == PitchAxis.inverted) {
        return -1.0f;
    } else {
        return 1.0f;
    }
}

enum Setting : ubyte {
    sensitivity,
    menuOpacity,
    backdropShade,
    renderScale,
    subpixels,
    subpixelFit,
    blockShape,
    compass,
    roundMap,
    questPanel,
    effects,
}

enum Showing : ubyte {
    hidden,
    shown,
}

struct SettingChoice {
    string label;
    string written;
}

immutable ubyte[5] SUBPIXEL_COUNTS = [0, 2, 4, 8, 16];
immutable SettingChoice[SUBPIXEL_COUNTS.length] SUBPIXEL_CHOICES = [SettingChoice("Off", "off"), SettingChoice("2", "2"), SettingChoice("4", "4"), SettingChoice("8", "8"), SettingChoice("16", "16")];
immutable SettingChoice[SubpixelFit.max + 1] FIT_CHOICES = [
    SubpixelFit.sameCount: SettingChoice("Same count both ways", "same"),
    SubpixelFit.square: SettingChoice("As square as they fit", "square"),
];
immutable SettingChoice[BlockShape.max + 1] SHAPE_CHOICES = [
    BlockShape.evenVolume: SettingChoice("Even volume", "volume"),
    BlockShape.evenEdges: SettingChoice("Even edges", "edges"),
];
immutable SettingChoice[Showing.max + 1] SHOWING_CHOICES = [
    Showing.hidden: SettingChoice("Off", "off"),
    Showing.shown: SettingChoice("On", "on"),
];

const(SettingChoice)[] choicesOf(Setting setting) {
    final switch (setting) {
        case Setting.sensitivity:
        case Setting.menuOpacity:
        case Setting.backdropShade:
        case Setting.renderScale:
            return null;
        case Setting.subpixels:
            return SUBPIXEL_CHOICES[];
        case Setting.subpixelFit:
            return FIT_CHOICES[];
        case Setting.blockShape:
            return SHAPE_CHOICES[];
        case Setting.compass:
        case Setting.roundMap:
        case Setting.questPanel:
        case Setting.effects:
            return SHOWING_CHOICES[];
    }
}

uint indexOfCount(ubyte count) {
    uint index = 0;
    while (index + 1 < SUBPIXEL_COUNTS.length && SUBPIXEL_COUNTS[index] != count) {
        index += 1;
    }
    return index;
}

enum SettingScale : ubyte {
    linear,
    logarithmic,
}

struct SettingRange {
    string key;
    string label;
    float least;
    float most;
    SettingScale scale;
}

immutable SettingRange[Setting.max + 1] SETTING_RANGES = [
    Setting.sensitivity: SettingRange("mouse_sensitivity", "Mouse speed", 0.0002f, 0.005f, SettingScale.logarithmic),
    Setting.menuOpacity: SettingRange("menu_opacity", "Menu opacity", 0.2f, 1.0f, SettingScale.linear),
    Setting.backdropShade: SettingRange("backdrop_shade", "Darkness behind menus", 0.0f, 0.95f, SettingScale.linear),
    Setting.renderScale: SettingRange("render_scale", "Render scale", 1.0f, 2.0f, SettingScale.linear),
    Setting.subpixels: SettingRange("texture_pixels", "Texture pixels along a block", 0, SUBPIXEL_CHOICES.length - 1, SettingScale.linear),
    Setting.subpixelFit: SettingRange("texture_pixel_shape", "Texture pixel shape", 0, FIT_CHOICES.length - 1, SettingScale.linear),
    Setting.blockShape: SettingRange("block_shape", "Block shape in new worlds", 0, SHAPE_CHOICES.length - 1, SettingScale.linear),
    Setting.compass: SettingRange("compass", "Compass at the bottom right", 0, SHOWING_CHOICES.length - 1, SettingScale.linear),
    Setting.roundMap: SettingRange("round_map", "Round map at the top right", 0, SHOWING_CHOICES.length - 1, SettingScale.linear),
    Setting.questPanel: SettingRange("quest_panel", "Quest at the left side", 0, SHOWING_CHOICES.length - 1, SettingScale.linear),
    Setting.effects: SettingRange("compound_effects", "What compounds do to you, at the left side", 0, SHOWING_CHOICES.length - 1, SettingScale.linear),
];

enum string TURN_SPEED_KEY = "turn_speed";
enum string REACH_KEY = "reach";
enum string COMFORT_KEY = "comfort";
enum string INVERT_KEY = "invert_y";

Maybe!Setting settingKeyed(const(char)[] key) {
    size_t index = 0;
    while (index < SETTING_RANGES.length && SETTING_RANGES[index].key != key) {
        index += 1;
    }
    if (index < SETTING_RANGES.length) {
        return Maybe!Setting.of(cast(Setting) index);
    } else {
        return Maybe!Setting.init;
    }
}

float shareOf(Setting setting, float value) {
    SettingRange range = SETTING_RANGES[setting];
    final switch (range.scale) {
        case SettingScale.linear:
            return clamped((value - range.least) / (range.most - range.least), 0.0f, 1.0f);
        case SettingScale.logarithmic:
            return clamped(logf(value / range.least) / logf(range.most / range.least), 0.0f, 1.0f);
    }
}

float valueAtShare(Setting setting, float share) {
    SettingRange range = SETTING_RANGES[setting];
    final switch (range.scale) {
        case SettingScale.linear:
            return range.least + share * (range.most - range.least);
        case SettingScale.logarithmic:
            return range.least * expf(share * logf(range.most / range.least));
    }
}

struct ClientConfig {
    Bindings bindings;
    Angle mouseTurnPerCount = Angle(0.001f);
    AngularSpeed keyTurnRate = AngularSpeed(1.5f);
    Length reach = Length(0.5f);
    Ratio comfort = Ratio(1);
    Ratio menuOpacity = Ratio(0.96f);
    Ratio backdropShade = Ratio(0.5f);
    Ratio renderScale = Ratio(2.0f);
    Subpixels subpixels;
    BlockShape blockShape = BlockShape.evenEdges;
    Showing compass = Showing.hidden;
    Showing roundMap = Showing.shown;
    Showing questPanel = Showing.shown;
    Showing effects = Showing.shown;
    PitchAxis pitchAxis;

    float valueOf(Setting setting) const {
        final switch (setting) {
            case Setting.sensitivity:
                return mouseTurnPerCount.value;
            case Setting.menuOpacity:
                return menuOpacity.value;
            case Setting.backdropShade:
                return backdropShade.value;
            case Setting.renderScale:
                return renderScale.value;
            case Setting.subpixels:
                return indexOfCount(subpixels.perEdge);
            case Setting.subpixelFit:
                return subpixels.fit;
            case Setting.blockShape:
                return blockShape;
            case Setting.compass:
                return compass;
            case Setting.roundMap:
                return roundMap;
            case Setting.questPanel:
                return questPanel;
            case Setting.effects:
                return effects;
        }
    }

    const(char)[] writtenLine(Setting setting, char[] line) const {
        string key = SETTING_RANGES[setting].key;
        if (choicesOf(setting).length > 0) {
            return printed(line, "%s = %s\n", key.ptr, choicesOf(setting)[cast(size_t) valueOf(setting)].written.ptr);
        } else {
            return printed(line, "%s = %g\n", key.ptr, cast(double) valueOf(setting));
        }
    }

    void readValue(Setting setting, const(char)[] written) {
        if (choicesOf(setting).length > 0) {
            foreach (index, choice; choicesOf(setting)) {
                if (choice.written == written) {
                    set(setting, index);
                }
            }
        } else {
            set(setting, strtof(written.ptr, null));
        }
    }

    void set(Setting setting, float value) {
        SettingRange range = SETTING_RANGES[setting];
        float kept = clamped(value, range.least, range.most);
        final switch (setting) {
            case Setting.sensitivity:
                mouseTurnPerCount = Angle(kept);
                break;
            case Setting.menuOpacity:
                menuOpacity = Ratio(kept);
                break;
            case Setting.backdropShade:
                backdropShade = Ratio(kept);
                break;
            case Setting.renderScale:
                renderScale = Ratio(kept);
                break;
            case Setting.subpixels:
                subpixels.perEdge = SUBPIXEL_COUNTS[cast(size_t) kept];
                break;
            case Setting.subpixelFit:
                subpixels.fit = cast(SubpixelFit) kept;
                break;
            case Setting.blockShape:
                blockShape = cast(BlockShape) kept;
                break;
            case Setting.compass:
                compass = cast(Showing) kept;
                break;
            case Setting.roundMap:
                roundMap = cast(Showing) kept;
                break;
            case Setting.questPanel:
                questPanel = cast(Showing) kept;
                break;
            case Setting.effects:
                effects = cast(Showing) kept;
                break;
        }
    }

    static ClientConfig make(const(Extra)[] extras) {
        ClientConfig config;
        config.bindings = Bindings.defaults(extras);
        return config;
    }

    static ClientConfig fromFile(const(Extra)[] extras, const(char)* path) {
        ClientConfig config = ClientConfig.make(extras);
        FILE* file = fopen(path, "r");
        if (file is null) {
            return config;
        } else {
            char[CONFIG_LINE_CAPACITY] line;
            const(char)* read = fgets(line.ptr, cast(int) line.length, file);
            while (read !is null) {
                config.apply(extras, ConfigEntry.fromLine(line[0 .. strlen(line.ptr)]));
                read = fgets(line.ptr, cast(int) line.length, file);
            }
            fclose(file);
            return config;
        }
    }

    static ClientConfig fromText(const(Extra)[] extras, const(char)[] text) {
        ClientConfig config = ClientConfig.make(extras);
        size_t start = 0;
        while (start < text.length) {
            size_t end = start;
            while (end < text.length && text[end] != '\n') {
                end += 1;
            }
            config.apply(extras, ConfigEntry.fromLine(text[start .. end]));
            start = end + 1;
        }
        return config;
    }

    void write(const(Extra)[] extras, ref Array!char text) const {
        char[CONFIG_LINE_CAPACITY] line;
        foreach (index; 0 .. SETTING_RANGES.length) {
            text.appendAll(writtenLine(cast(Setting) index, line[]));
        }
        text.appendAll(printed(line[], "%s = %g\n", TURN_SPEED_KEY.ptr, cast(double) keyTurnRate.value));
        text.appendAll(printed(line[], "%s = %g\n", REACH_KEY.ptr, cast(double) reach.value));
        text.appendAll(printed(line[], "%s = %g\n", COMFORT_KEY.ptr, cast(double) comfort.value));
        text.appendAll(printed(line[], "%s = %s\n", INVERT_KEY.ptr, textFor(pitchAxis == PitchAxis.inverted, "yes", "no")));
        foreach (id; 0 .. extras.boundCount()) {
            const(char)[] action = extras.nameOf(Bound(cast(ubyte) id));
            const(char)[] key = bindings.keys[id].slice();
            text.appendAll(printed(line[], "%s%.*s = %.*s\n", BINDING_PREFIX.ptr, cast(int) action.length, action.ptr, cast(int) key.length, key.ptr));
        }
    }

    void apply(const(Extra)[] extras, ConfigEntry entry) {
        bindings.apply(extras, entry);
        Maybe!Setting setting = settingKeyed(entry.key);
        if (setting.exists) {
            readValue(setting.value, entry.value);
        } else if (entry.key == TURN_SPEED_KEY) {
            keyTurnRate = AngularSpeed(strtof(entry.value.ptr, null));
        } else if (entry.key == REACH_KEY) {
            reach = Length(strtof(entry.value.ptr, null));
        } else if (entry.key == COMFORT_KEY) {
            comfort = Ratio(clamped(strtof(entry.value.ptr, null), 0.0f, 1.0f));
        } else if (entry.key == INVERT_KEY) {
            pitchAxis = PitchAxis.normal;
            if (entry.value == "1" || entry.value == "true" || entry.value == "yes" || entry.value == "on") {
                pitchAxis = PitchAxis.inverted;
            }
        }
    }
}

struct ConfigEntry {
    const(char)[] key;
    const(char)[] value;

    static ConfigEntry fromLine(const(char)[] line) {
        const(char)[] trimmed = trim(line);
        size_t equals = 0;
        while (equals < trimmed.length && trimmed[equals] != '=') {
            equals += 1;
        }
        if (equals < trimmed.length && trimmed[0] != '#') {
            return ConfigEntry(trim(trimmed[0 .. equals]), trim(trimmed[equals + 1 .. $]));
        } else {
            return ConfigEntry.init;
        }
    }
}

bool isSpace(char c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

const(char)[] trim(const(char)[] text) {
    size_t start = 0;
    size_t end = text.length;
    while (start < end && isSpace(text[start])) {
        start += 1;
    }
    while (end > start && isSpace(text[end - 1])) {
        end -= 1;
    }
    return text[start .. end];
}
