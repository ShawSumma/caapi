module plugins.game.config;

import core.stdc.math : expf, logf;
import core.stdc.stdlib : strtof;
import core.stdc.string : strlen;
import base.array : Array;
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
    string label;
    float least;
    float most;
    SettingScale scale;
}

immutable SettingRange[Setting.max + 1] SETTING_RANGES = [
    Setting.sensitivity: SettingRange("Mouse speed", 0.0002f, 0.005f, SettingScale.logarithmic),
    Setting.menuOpacity: SettingRange("Menu opacity", 0.2f, 1.0f, SettingScale.linear),
    Setting.backdropShade: SettingRange("Darkness behind menus", 0.0f, 0.95f, SettingScale.linear),
    Setting.renderScale: SettingRange("Render scale", 1.0f, 2.0f, SettingScale.linear),
    Setting.subpixels: SettingRange("Texture pixels along a block", 0, SUBPIXEL_CHOICES.length - 1, SettingScale.linear),
    Setting.subpixelFit: SettingRange("Texture pixel shape", 0, FIT_CHOICES.length - 1, SettingScale.linear),
    Setting.blockShape: SettingRange("Block shape in new worlds", 0, SHAPE_CHOICES.length - 1, SettingScale.linear),
];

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
    BlockShape blockShape;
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
        }
    }

    string writtenChoice(Setting setting) const {
        return choicesOf(setting)[cast(size_t) valueOf(setting)].written;
    }

    void choose(Setting setting, const(char)[] written) {
        foreach (index, choice; choicesOf(setting)) {
            if (choice.written == written) {
                set(setting, index);
            }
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
        text.appendAll(printed(line[], "mouse_sensitivity = %g\n", cast(double) mouseTurnPerCount.value));
        text.appendAll(printed(line[], "turn_speed = %g\n", cast(double) keyTurnRate.value));
        text.appendAll(printed(line[], "reach = %g\n", cast(double) reach.value));
        text.appendAll(printed(line[], "comfort = %g\n", cast(double) comfort.value));
        text.appendAll(printed(line[], "menu_opacity = %g\n", cast(double) menuOpacity.value));
        text.appendAll(printed(line[], "backdrop_shade = %g\n", cast(double) backdropShade.value));
        text.appendAll(printed(line[], "render_scale = %g\n", cast(double) renderScale.value));
        text.appendAll(printed(line[], "texture_pixels = %s\n", writtenChoice(Setting.subpixels).ptr));
        text.appendAll(printed(line[], "texture_pixel_shape = %s\n", writtenChoice(Setting.subpixelFit).ptr));
        text.appendAll(printed(line[], "block_shape = %s\n", writtenChoice(Setting.blockShape).ptr));
        text.appendAll(printed(line[], "invert_y = %s\n", textFor(pitchAxis == PitchAxis.inverted, "yes", "no")));
        foreach (id; 0 .. extras.boundCount()) {
            const(char)[] action = extras.nameOf(Bound(cast(ubyte) id));
            const(char)[] key = bindings.keys[id].slice();
            text.appendAll(printed(line[], "%s%.*s = %.*s\n", BINDING_PREFIX.ptr, cast(int) action.length, action.ptr, cast(int) key.length, key.ptr));
        }
    }

    void apply(const(Extra)[] extras, ConfigEntry entry) {
        bindings.apply(extras, entry);
        if (entry.key == "mouse_sensitivity") {
            mouseTurnPerCount = Angle(strtof(entry.value.ptr, null));
        } else if (entry.key == "turn_speed") {
            keyTurnRate = AngularSpeed(strtof(entry.value.ptr, null));
        } else if (entry.key == "reach") {
            reach = Length(strtof(entry.value.ptr, null));
        } else if (entry.key == "comfort") {
            comfort = Ratio(clamped(strtof(entry.value.ptr, null), 0.0f, 1.0f));
        } else if (entry.key == "menu_opacity") {
            set(Setting.menuOpacity, strtof(entry.value.ptr, null));
        } else if (entry.key == "backdrop_shade") {
            set(Setting.backdropShade, strtof(entry.value.ptr, null));
        } else if (entry.key == "render_scale") {
            set(Setting.renderScale, strtof(entry.value.ptr, null));
        } else if (entry.key == "texture_pixels") {
            choose(Setting.subpixels, entry.value);
        } else if (entry.key == "texture_pixel_shape") {
            choose(Setting.subpixelFit, entry.value);
        } else if (entry.key == "block_shape") {
            choose(Setting.blockShape, entry.value);
        } else if (entry.key == "invert_y") {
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
