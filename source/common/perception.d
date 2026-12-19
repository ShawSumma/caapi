module common.perception;

import core.stdc.math : cosf, expf, fabsf, log2f, logf, powf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Length, Ratio, Time;
import common.color : COLOR_CHANNELS, Eye, SEEN_CHANNELS, SpectralFilter, Spectrum, SpectrumMap, directionOf;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MATERIAL_KIND, MOST_FAMILIES, MaterialSet, families, familyNamed, has, including, joined, materialCount, materialOfNode, plainSolid, within, without;
import plugins.api.api : Material;
import common.settings : CharacterConfig;
import plugins.api.binding : kebabOf;
import plugins.api.content : ContentRef, Holder;

enum Length EYE_BACK_PER_LEVEL = Length(1.0f);
enum Time MOST_AFTERIMAGE_TIME = Time(0.2f);
enum float LIGHT_FLOOR = 0.0225f;
enum float DAYLIGHT_LEVEL = 0.1f;
enum float PLAIN_MOST_GAIN = DAYLIGHT_LEVEL / LIGHT_FLOOR;
enum float COLORLESS_LIGHT = LIGHT_FLOOR / 50;
enum float DARK_LOOK_BAND = 2.5f;
enum float DARK_LOOK_BANDS_WIDE = 2;
enum float PLAIN_WARP_FREQUENCY = 6;
enum float PLAIN_WARP_RATE_UP = 1.3f;
enum float PLAIN_WARP_RATE_ACROSS = 0.9f;
enum float PLAIN_SHARPEN_SCALE = 2;
enum float PLAIN_SIGHT_GREY = 0.22f;
enum float PLAIN_STAR_ODDS = 0.05f;
enum float PLAIN_STAR_CELLS = 5;
enum float REVEAL_ON_LEVEL = 0.6f;
enum float REVEAL_OFF_LEVEL = 0.4f;
enum float PLAIN_SHAPE_FREQUENCY = 0.25f;
enum float PLAIN_SHAPE_OCTAVES = 1;
enum float PLAIN_SHAPE_REACH = 0.5f;
enum float PLAIN_DETAIL_DISTANCE = 2.5f;
enum float PLAIN_PATCH_FREQUENCY = 0.25f;
enum float PLAIN_PATCH_OCTAVES = 1;
enum float PLAIN_SPECTRUM_BAND = 2;
enum float PLAIN_SPECTRUM_BANDS_WIDE = 1;
enum float PLAIN_GRAIN_FREQUENCY = 1;
enum float PLAIN_GRAIN_OCTAVES = 2;
enum float PLAIN_SOUGHT_SPREAD = 4;
enum float PLAIN_SOUGHT_RATE = 0.3f;
enum float PLAIN_MARK_RIM = 0.2f;

enum uint SHAPE_OCTAVES = 3;
enum uint GRAIN_OCTAVES = 4;

immutable float[SHAPE_OCTAVES] SHAPE_FREQUENCIES = [0.5f, 0.25f, 0.125f];
immutable float[GRAIN_OCTAVES] GRAIN_FREQUENCIES = [8, 4, 2, 1];
immutable string[COLOR_CHANNELS] SPECTRUM_BAND_NAMES = ["red", "green", "blue", "fourth", "fifth"];

enum Channel : ubyte {
    walkSpeed,
    gravity,
    jumpHeight,
    fieldOfView,
    eyeOffset,
    warp,
    warpFrequency,
    warpSpeed,
    firstEyeRed,
    firstEyeGreen,
    firstEyeBlue,
    firstEyeFourth,
    firstEyeFifth,
    secondEyeRed,
    secondEyeGreen,
    secondEyeBlue,
    secondEyeFourth,
    secondEyeFifth,
    thirdEyeRed,
    thirdEyeGreen,
    thirdEyeBlue,
    thirdEyeFourth,
    thirdEyeFifth,
    afterimage,
    textureSharpen,
    textureSharpenScale,
    flatten,
    shapeFrequency,
    shapeWidth,
    shapeGain,
    shapeReach,
    shapeDistance,
    patchFrequency,
    patchWidth,
    patchGain,
    patchDistance,
    spectrumBand,
    spectrumWidth,
    spectrumGain,
    spectrumShift,
    grainFrequency,
    grainWidth,
    grainGain,
    grainShift,
    cornerShading,
    oreSight,
    oreSightGrey,
    starCount,
    starSize,
    soughtHueSpread,
    soughtHueRate,
    markRim,
    nightSight,
    darkColor,
}

static assert(Channel.thirdEyeFifth - Channel.firstEyeRed + 1 == SEEN_CHANNELS * COLOR_CHANNELS);

enum uint CHANNEL_COUNT = Channel.max + 1;

enum DialGroup : ubyte {
    worldShapes,
    surfaceColor,
    colorSpectrum,
    grain,
    body,
    view,
    warp,
    firstEye,
    secondEye,
    thirdEye,
    sharpening,
    shading,
    oreSight,
    soughtMarks,
}

immutable string[DialGroup.max + 1] DIAL_GROUP_TITLES = [
    DialGroup.worldShapes: "world shapes: frequencies of the surface of the world, in cycles per block",
    DialGroup.surfaceColor: "surface color: frequencies of block color across surfaces, in cycles per block",
    DialGroup.colorSpectrum: "color spectrum: the five bands a color is made of, before the eye",
    DialGroup.grain: "texture grain: frequencies of the noise on block faces, in cycles per block",
    DialGroup.body: "body",
    DialGroup.view: "view",
    DialGroup.warp: "warp",
    DialGroup.firstEye: "first direction of the eye",
    DialGroup.secondEye: "second direction of the eye",
    DialGroup.thirdEye: "third direction of the eye",
    DialGroup.sharpening: "texture sharpening",
    DialGroup.shading: "shading of faces",
    DialGroup.oreSight: "ore sight",
    DialGroup.soughtMarks: "marks on sought blocks",
];

enum Reading : ubyte {
    level,
    cyclesPerBlock,
    octaves,
    gain,
    octaveShift,
    blocks,
    units,
    spectrumPlace,
    bandsWide,
    bandsMoved,
    strength,
    huesPerUnit,
    huesPerSecond,
}

struct Dial {
    DialGroup group;
    string label;
    float least;
    float most;
    float step;
    Reading reading;
}

immutable Dial[CHANNEL_COUNT] DIALS = [
    Channel.walkSpeed: Dial(DialGroup.body, "walk speed", -2, 2, 0.2f),
    Channel.gravity: Dial(DialGroup.body, "weight", -2, 2, 0.2f),
    Channel.jumpHeight: Dial(DialGroup.body, "jump height", -2, 2, 0.2f),
    Channel.fieldOfView: Dial(DialGroup.view, "field of view", -1, 1, 0.1f),
    Channel.eyeOffset: Dial(DialGroup.view, "eye behind", 0, 2, 0.1f),
    Channel.warp: Dial(DialGroup.warp, "strength", 0, 0.15f, 0.015f),
    Channel.warpFrequency: Dial(DialGroup.warp, "frequency", -2, 2, 0.2f),
    Channel.warpSpeed: Dial(DialGroup.warp, "speed", -1, 3, 0.25f),
    Channel.firstEyeRed: Dial(DialGroup.firstEye, "red", -2, 2, 0.1f),
    Channel.firstEyeGreen: Dial(DialGroup.firstEye, "green", -2, 2, 0.1f),
    Channel.firstEyeBlue: Dial(DialGroup.firstEye, "blue", -2, 2, 0.1f),
    Channel.firstEyeFourth: Dial(DialGroup.firstEye, "fourth", -2, 2, 0.1f),
    Channel.firstEyeFifth: Dial(DialGroup.firstEye, "fifth", -2, 2, 0.1f),
    Channel.secondEyeRed: Dial(DialGroup.secondEye, "red", -2, 2, 0.1f),
    Channel.secondEyeGreen: Dial(DialGroup.secondEye, "green", -2, 2, 0.1f),
    Channel.secondEyeBlue: Dial(DialGroup.secondEye, "blue", -2, 2, 0.1f),
    Channel.secondEyeFourth: Dial(DialGroup.secondEye, "fourth", -2, 2, 0.1f),
    Channel.secondEyeFifth: Dial(DialGroup.secondEye, "fifth", -2, 2, 0.1f),
    Channel.thirdEyeRed: Dial(DialGroup.thirdEye, "red", -2, 2, 0.1f),
    Channel.thirdEyeGreen: Dial(DialGroup.thirdEye, "green", -2, 2, 0.1f),
    Channel.thirdEyeBlue: Dial(DialGroup.thirdEye, "blue", -2, 2, 0.1f),
    Channel.thirdEyeFourth: Dial(DialGroup.thirdEye, "fourth", -2, 2, 0.1f),
    Channel.thirdEyeFifth: Dial(DialGroup.thirdEye, "fifth", -2, 2, 0.1f),
    Channel.afterimage: Dial(DialGroup.view, "trails", 0, 1, 0.1f),
    Channel.textureSharpen: Dial(DialGroup.sharpening, "strength", -1, 3, 0.25f),
    Channel.textureSharpenScale: Dial(DialGroup.sharpening, "size", -1.5f, 4, 0.5f),
    Channel.flatten: Dial(DialGroup.view, "flattening", 0, 0.85f, 0.1f),
    Channel.shapeFrequency: Dial(DialGroup.worldShapes, "centre", -1.5f, 1.5f, 0.5f, Reading.cyclesPerBlock),
    Channel.shapeWidth: Dial(DialGroup.worldShapes, "width", -0.75f, 3, 0.25f, Reading.octaves),
    Channel.shapeGain: Dial(DialGroup.worldShapes, "gain", -1, 4, 0.5f, Reading.gain),
    Channel.shapeReach: Dial(DialGroup.worldShapes, "most a corner moves", -0.5f, 3.5f, 0.25f, Reading.blocks),
    Channel.shapeDistance: Dial(DialGroup.worldShapes, "fades out by", -1.5f, 1.5f, 0.5f, Reading.units),
    Channel.patchFrequency: Dial(DialGroup.surfaceColor, "centre", -1.5f, 1.5f, 0.5f, Reading.cyclesPerBlock),
    Channel.patchWidth: Dial(DialGroup.surfaceColor, "width", -0.75f, 3, 0.25f, Reading.octaves),
    Channel.patchGain: Dial(DialGroup.surfaceColor, "gain", -1, 4, 0.5f, Reading.gain),
    Channel.patchDistance: Dial(DialGroup.surfaceColor, "fades out by", -1.5f, 1.5f, 0.5f, Reading.units),
    Channel.spectrumBand: Dial(DialGroup.colorSpectrum, "centre", -1, 3, 0.5f, Reading.spectrumPlace),
    Channel.spectrumWidth: Dial(DialGroup.colorSpectrum, "width", -0.75f, 4, 0.25f, Reading.bandsWide),
    Channel.spectrumGain: Dial(DialGroup.colorSpectrum, "gain", -1, 3, 0.25f, Reading.gain),
    Channel.spectrumShift: Dial(DialGroup.colorSpectrum, "shift", -4, 4, 0.5f, Reading.bandsMoved),
    Channel.grainFrequency: Dial(DialGroup.grain, "centre", -2, 3, 0.5f, Reading.cyclesPerBlock),
    Channel.grainWidth: Dial(DialGroup.grain, "width", -1.75f, 5, 0.25f, Reading.octaves),
    Channel.grainGain: Dial(DialGroup.grain, "gain", -1, 4, 0.5f, Reading.gain),
    Channel.grainShift: Dial(DialGroup.grain, "shift", -3, 3, 0.5f, Reading.octaveShift),
    Channel.cornerShading: Dial(DialGroup.shading, "dark corners", -1, 3, 0.25f, Reading.strength),
    Channel.oreSight: Dial(DialGroup.oreSight, "strength", 0, 1, 0.1f),
    Channel.oreSightGrey: Dial(DialGroup.oreSight, "grey left", -1, 3, 0.25f),
    Channel.starCount: Dial(DialGroup.oreSight, "stars", -0.05f, 0.45f, 0.05f),
    Channel.starSize: Dial(DialGroup.oreSight, "star size", -2, 2, 0.2f),
    Channel.soughtHueSpread: Dial(DialGroup.soughtMarks, "hue change", -1, 3, 0.25f, Reading.huesPerUnit),
    Channel.soughtHueRate: Dial(DialGroup.soughtMarks, "hue turning", -1, 3, 0.25f, Reading.huesPerSecond),
    Channel.markRim: Dial(DialGroup.soughtMarks, "width of outlines", -0.75f, 3, 0.25f, Reading.strength),
    Channel.nightSight: Dial(DialGroup.view, "night sight", -2, 2, 0.2f),
    Channel.darkColor: Dial(DialGroup.view, "color in the dark", -2, 2, 0.2f),
];

float plainOf(Channel channel) {
    if (channel == Channel.shapeFrequency) {
        return PLAIN_SHAPE_FREQUENCY;
    } else if (channel == Channel.shapeWidth) {
        return PLAIN_SHAPE_OCTAVES;
    } else if (channel == Channel.shapeReach) {
        return PLAIN_SHAPE_REACH;
    } else if (channel == Channel.patchFrequency) {
        return PLAIN_PATCH_FREQUENCY;
    } else if (channel == Channel.patchWidth) {
        return PLAIN_PATCH_OCTAVES;
    } else if (channel == Channel.shapeDistance || channel == Channel.patchDistance) {
        return PLAIN_DETAIL_DISTANCE;
    } else if (channel == Channel.spectrumBand) {
        return PLAIN_SPECTRUM_BAND;
    } else if (channel == Channel.spectrumWidth) {
        return PLAIN_SPECTRUM_BANDS_WIDE;
    } else if (channel == Channel.grainFrequency) {
        return PLAIN_GRAIN_FREQUENCY;
    } else if (channel == Channel.grainWidth) {
        return PLAIN_GRAIN_OCTAVES;
    } else if (channel == Channel.soughtHueSpread) {
        return PLAIN_SOUGHT_SPREAD;
    } else if (channel == Channel.soughtHueRate) {
        return PLAIN_SOUGHT_RATE;
    } else {
        return 0;
    }
}

const(char)[] dialText(Channel channel, float level, char[] buffer) {
    float plain = plainOf(channel);
    final switch (DIALS[channel].reading) {
        case Reading.level:
            return printed(buffer, "%+.2f", cast(double) level);
        case Reading.cyclesPerBlock:
            double frequency = plain * powf(2, level);
            return printed(buffer, "%.3f /block, waves %.1f blocks", frequency, 1 / frequency);
        case Reading.octaves:
            return printed(buffer, "%.2f octaves", cast(double)(plain + level));
        case Reading.gain:
            return printed(buffer, "x%.2f", cast(double)(1 + level));
        case Reading.octaveShift:
            return printed(buffer, "frequency x%.2f", cast(double) powf(2, level));
        case Reading.blocks:
            return printed(buffer, "%.2f blocks", cast(double)(plain + level));
        case Reading.units:
            return printed(buffer, "%.2f units away", cast(double)(plain + level));
        case Reading.spectrumPlace:
            return printed(buffer, "band %.2f of %u", cast(double)(plain + level), COLOR_CHANNELS);
        case Reading.bandsWide:
            return printed(buffer, "%.2f bands", cast(double)(plain + level));
        case Reading.bandsMoved:
            return printed(buffer, "%+.2f bands", cast(double) level);
        case Reading.strength:
            return printed(buffer, "x%.2f", cast(double)(1 + level));
        case Reading.huesPerUnit:
            return printed(buffer, "%.2f hue circles per unit", cast(double)(plain * (1 + level)));
        case Reading.huesPerSecond:
            return printed(buffer, "%.2f hue circles per second", cast(double)(plain * (1 + level)));
    }
}

float bandWeight(float apart, float width) {
    if (fabsf(apart) < width) {
        return 0.5f + 0.5f * cosf(PI * apart / width);
    } else {
        return 0;
    }
}

struct OctaveFilter {
    float centre = 1;
    float width = 1;
    float gain = 1;
    float shift = 0;

    float weightAt(float frequency) const {
        return bandWeight(log2f(frequency / centre), width);
    }

    float gainAt(float frequency) const {
        return 1 + (gain - 1) * weightAt(frequency);
    }

    float movedTo(float frequency) const {
        return frequency * powf(2, shift * weightAt(frequency));
    }
}

float tunedOf(ref const Perception perception, Channel channel) {
    return plainOf(channel) + perception.dialOf(channel);
}

float tunedFrequencyOf(ref const Perception perception, Channel channel) {
    return plainOf(channel) * powf(2, perception.dialOf(channel));
}

OctaveFilter shapeFilterOf(ref const Perception perception) {
    return OctaveFilter(perception.tunedFrequencyOf(Channel.shapeFrequency), perception.tunedOf(Channel.shapeWidth), 1 + perception.dialOf(Channel.shapeGain));
}

OctaveFilter patchFilterOf(ref const Perception perception) {
    return OctaveFilter(perception.tunedFrequencyOf(Channel.patchFrequency), perception.tunedOf(Channel.patchWidth), 1 + perception.dialOf(Channel.patchGain));
}

OctaveFilter grainFilterOf(ref const Perception perception) {
    return OctaveFilter(perception.tunedFrequencyOf(Channel.grainFrequency), perception.tunedOf(Channel.grainWidth), 1 + perception.dialOf(Channel.grainGain), perception.dialOf(Channel.grainShift));
}

SpectralFilter spectrumFilterOf(ref const Perception perception) {
    float centre = perception.tunedOf(Channel.spectrumBand);
    float width = perception.tunedOf(Channel.spectrumWidth);
    float gain = 1 + perception.dialOf(Channel.spectrumGain);
    float shift = perception.dialOf(Channel.spectrumShift);
    SpectralFilter made;
    foreach (band; 0 .. COLOR_CHANNELS) {
        float weight = bandWeight(band + 1 - centre, width);
        made.gains[band] = 1 + (gain - 1) * weight;
        made.shifts[band] = shift * weight;
    }
    return made;
}

enum SenseKind : ubyte {
    channel,
    family,
}

struct Sense {
    SenseKind kind;
    ubyte index;

    static Sense of(Channel channel) {
        return Sense(SenseKind.channel, channel);
    }

    static Sense ofFamily(uint family) {
        return Sense(SenseKind.family, cast(ubyte) family);
    }
}

enum uint MOST_SENSES = CHANNEL_COUNT + MOST_FAMILIES;

string[CHANNEL_COUNT] channelNames() {
    string[CHANNEL_COUNT] names;
    static foreach (index, member; __traits(allMembers, Channel)) {
        names[index] = "engine:" ~ kebabOf!member;
    }
    return names;
}

immutable string[CHANNEL_COUNT] CHANNEL_NAMES = channelNames();

struct Perception {
    Ratio[CHANNEL_COUNT] level;
    Ratio[MOST_FAMILIES] reveal;
}

struct Warp {
    float strength = 0;
    float frequency = PLAIN_WARP_FREQUENCY;
    float rateUp = PLAIN_WARP_RATE_UP;
    float rateAcross = PLAIN_WARP_RATE_ACROSS;
}

struct OreSightLook {
    float strength = 0;
    float grey = PLAIN_SIGHT_GREY;
    float starOdds = PLAIN_STAR_ODDS;
    float starCells = PLAIN_STAR_CELLS;
}

struct Sharpening {
    float amount = 0;
    float scale = PLAIN_SHARPEN_SCALE;
}

struct SurfaceBands {
    float[SHAPE_OCTAVES] added = 0;

    static SurfaceBands of(OctaveFilter filter) {
        SurfaceBands made;
        foreach (octave, ref added; made.added) {
            added = filter.gainAt(SHAPE_FREQUENCIES[octave]) - 1;
        }
        return made;
    }

    bool isPlain() const {
        uint octave = 0;
        while (octave < SHAPE_OCTAVES && added[octave] == 0) {
            octave += 1;
        }
        return octave == SHAPE_OCTAVES;
    }
}

struct GrainBands {
    float[GRAIN_OCTAVES] gains = 1;
    float[GRAIN_OCTAVES] scales = 1;

    static GrainBands of(OctaveFilter filter) {
        GrainBands made;
        foreach (octave, frequency; GRAIN_FREQUENCIES) {
            made.gains[octave] = filter.gainAt(frequency);
            made.scales[octave] = filter.movedTo(frequency) / frequency;
        }
        return made;
    }
}

struct Shading {
    float cornerPower = 1;
}

struct SoughtHues {
    float perUnit = PLAIN_SOUGHT_SPREAD;
    float perSecond = PLAIN_SOUGHT_RATE;
    float rim = PLAIN_MARK_RIM;
}

struct ViewEffects {
    Ratio fieldTangentScale = Ratio(1);
    float mostGain = PLAIN_MOST_GAIN;
    float colorlessLight = COLORLESS_LIGHT;
    Length eyeBack;
    Warp warp;
    Time warpSeconds;
    Time afterimageTime;
    Eye eye;
    MaterialSet visible;
    OreSightLook oreSight;
    Sharpening sharpening;
    float flatten = 0;
    SurfaceBands shapes;
    float shapeReach = PLAIN_SHAPE_REACH;
    float shapeDistance = PLAIN_DETAIL_DISTANCE;
    SurfaceBands patches;
    float patchDistance = PLAIN_DETAIL_DISTANCE;
    SpectralFilter spectrum;
    GrainBands grain;
    Shading shading;
    SoughtHues sought;

    bool wantsSurfaceDetail() const {
        return !shapes.isPlain() || !patches.isPlain();
    }

    float detailRange() const {
        float range = 0;
        if (!shapes.isPlain()) {
            range = shapeDistance;
        }
        if (!patches.isPlain()) {
            range = higherOf(range, patchDistance);
        }
        return range;
    }
}

struct Reveal {
    MaterialSet revealed;
    MaterialSet touchable;

    void update(ref const Perception perception) {
        foreach (index, ref family; families.slice()) {
            float level = perception.reveal[index].value;
            if (level > REVEAL_ON_LEVEL) {
                revealed = revealed.joined(family.members);
            } else if (level < REVEAL_OFF_LEVEL) {
                revealed = revealed.without(family.members);
            }
        }
        touchable = touchable.within(revealed);
    }
}

struct NamedPreset {
    const(char)[] name;
    Perception perception;
}

enum string PLAIN_PRESET = "plain";
enum string PRESET_KIND = "perception-preset";
enum string PERCEPTION_SOURCE = "common/perception.d";
enum string PERCEPTION_DECLARATIONS = `
kind perception-preset {
    sets: many -> channel | hidden-family {
        level: number
    }
}

extend material {
    lens: optional -> perception-preset
}
`;

struct Lens {
    SpectrumMap map;
    MaterialSet reveals;
}

__gshared Array!NamedPreset presets;
__gshared Array!Lens lenses;
__gshared MaterialSet lensMaterials;

Lens lensOf(ref const Perception perception) {
    Lens made;
    Eye eye = perception.eyeOf();
    SpectralFilter filter = perception.spectrumFilterOf();
    made.map = SpectrumMap.of(eye, filter);
    foreach (index, ref family; families.slice()) {
        if (perception.reveal[index].value > REVEAL_ON_LEVEL) {
            made.reveals = made.reveals.joined(family.members);
        }
    }
    return made;
}

void buildLenses(ref ContentGraph graph) {
    lenses.clear();
    lenses.resize(materialCount());
    lensMaterials = MaterialSet.init;
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            foreach (edge; graph.edgesFrom(node)) {
                if (graph.isEdgeKind(edge, "lens")) {
                    MaybeIndex!uint preset = presetNamed(graph.nameOf(graph.edges.ptr[edge].to));
                    Material material = materialOfNode(graph, node);
                    lenses.ptr[material.id] = lensOf(presets.ptr[preset.value].perception);
                    lensMaterials = lensMaterials.including(material);
                }
            }
        }
    }
}

bool isLens(Material material) {
    return lensMaterials.has(material);
}

void declarePerception(ref ContentGraph graph) {
    declare(graph, PERCEPTION_DECLARATIONS, PERCEPTION_SOURCE);
}

Maybe!Sense senseNamed(const(char)[] name) {
    uint index = 0;
    while (index < CHANNEL_COUNT && CHANNEL_NAMES[index] != name) {
        index += 1;
    }
    MaybeIndex!uint family = familyNamed(name);
    if (index < CHANNEL_COUNT) {
        return Maybe!Sense.of(Sense.of(cast(Channel) index));
    } else if (family.exists) {
        return Maybe!Sense.of(Sense.ofFamily(family.value));
    } else {
        return Maybe!Sense.init;
    }
}

const(char)[] nameOf(Sense sense) {
    final switch (sense.kind) {
        case SenseKind.channel:
            return CHANNEL_NAMES[sense.index];
        case SenseKind.family:
            return families.ptr[sense.index].name;
    }
}

void reportUnread(ref ContentGraph graph, uint owner, const(char)[] sense) {
    char[PROBLEM_CAPACITY] buffer;
    graph.report(owner, printed(buffer[], "names the sense '%.*s', which no engine system reads", cast(int) sense.length, sense.ptr));
}

void buildPerception(ref ContentGraph graph) {
    presets.clear();
    presets.append(NamedPreset(PLAIN_PRESET, Perception.init));
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, PRESET_KIND)) {
            Perception made;
            foreach (edge; graph.edgesFrom(node)) {
                Maybe!Sense sense = senseNamed(graph.nameOf(graph.edges.ptr[edge].to));
                if (!sense.exists) {
                    reportUnread(graph, graph.edges.ptr[edge].owner, graph.nameOf(graph.edges.ptr[edge].to));
                } else {
                    made = made.leveled(sense.value, Ratio(graph.number(ContentRef(edge, Holder.edge), "level")));
                }
            }
            presets.append(NamedPreset(graph.nameOf(node), made));
        }
    }
    buildLenses(graph);
}

MaybeIndex!uint presetNamed(const(char)[] name) {
    uint index = 0;
    while (index < presets.length && presets.ptr[index].name != name) {
        index += 1;
    }
    if (index < presets.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Ratio levelOf(ref const Perception perception, Sense sense) {
    final switch (sense.kind) {
        case SenseKind.channel:
            return perception.level[sense.index];
        case SenseKind.family:
            return perception.reveal[sense.index];
    }
}

Perception leveled(Perception perception, Sense sense, Ratio level) {
    Perception made = perception;
    final switch (sense.kind) {
        case SenseKind.channel:
            made.level[sense.index] = level;
            break;
        case SenseKind.family:
            made.reveal[sense.index] = level;
            break;
    }
    return made;
}

Perception joinedWith(Perception perception, ref const Perception other) {
    Perception made = perception;
    foreach (index, ref level; made.level) {
        level = Ratio(level.value + other.level[index].value);
    }
    foreach (index, ref reveal; made.reveal) {
        reveal = Ratio(higherOf(reveal.value, other.reveal[index].value));
    }
    return made;
}

float dialOf(ref const Perception perception, Channel channel) {
    return clamped(perception.level[channel].value, DIALS[channel].least, DIALS[channel].most);
}

Ratio scaleOf(ref const Perception perception, Channel channel) {
    return Ratio(expf(perception.level[channel].value));
}

CharacterConfig effectiveFor(ref const CharacterConfig base, ref const Perception perception) {
    CharacterConfig effective = base;
    effective.walkSpeed = base.walkSpeed * perception.scaleOf(Channel.walkSpeed);
    effective.gravity = base.gravity * perception.scaleOf(Channel.gravity);
    effective.jumpHeight = base.jumpHeight * perception.scaleOf(Channel.jumpHeight);
    return effective;
}

Warp warpOf(ref const Perception perception, Ratio comfort) {
    float speed = 1 + perception.dialOf(Channel.warpSpeed);
    return Warp(
        lowerOf(perception.dialOf(Channel.warp), DIALS[Channel.warp].most * comfort.value),
        PLAIN_WARP_FREQUENCY * expf(perception.dialOf(Channel.warpFrequency)),
        PLAIN_WARP_RATE_UP * speed,
        PLAIN_WARP_RATE_ACROSS * speed,
    );
}

Eye eyeOf(ref const Perception perception) {
    Eye eye;
    foreach (receptor, ref look; eye.looks) {
        Spectrum toward = look;
        foreach (axis; 0 .. COLOR_CHANNELS) {
            toward[axis] += perception.dialOf(cast(Channel)(Channel.firstEyeRed + receptor * COLOR_CHANNELS + axis));
        }
        look = directionOf(toward);
    }
    return eye;
}

Spectrum darkLook() {
    Spectrum made = 0;
    float whole = 0;
    foreach (band; 0 .. COLOR_CHANNELS) {
        made[band] = bandWeight(band + 1 - DARK_LOOK_BAND, DARK_LOOK_BANDS_WIDE);
        whole += made[band];
    }
    foreach (ref weight; made) {
        weight /= whole;
    }
    return made;
}

float contractionAt(float light, float colorless) {
    float deep = clamped(logf(DAYLIGHT_LEVEL / light) / logf(DAYLIGHT_LEVEL / colorless), 0.0f, 1.0f);
    return deep * deep * (3 - 2 * deep);
}

OreSightLook oreSightOf(ref const Perception perception) {
    return OreSightLook(
        perception.dialOf(Channel.oreSight),
        PLAIN_SIGHT_GREY * (1 + perception.dialOf(Channel.oreSightGrey)),
        PLAIN_STAR_ODDS + perception.dialOf(Channel.starCount),
        PLAIN_STAR_CELLS * expf(-perception.dialOf(Channel.starSize)),
    );
}

ViewEffects viewOf(ref const Perception perception, Time time, MaterialSet revealed, Ratio comfort) {
    ViewEffects made;
    made.fieldTangentScale = Ratio(expf(perception.dialOf(Channel.fieldOfView)));
    made.mostGain = PLAIN_MOST_GAIN * expf(perception.dialOf(Channel.nightSight));
    made.colorlessLight = COLORLESS_LIGHT * expf(-perception.dialOf(Channel.darkColor));
    made.eyeBack = EYE_BACK_PER_LEVEL * perception.dialOf(Channel.eyeOffset);
    made.warp = perception.warpOf(comfort);
    made.warpSeconds = time;
    made.afterimageTime = MOST_AFTERIMAGE_TIME * (perception.dialOf(Channel.afterimage) * comfort.value);
    made.eye = perception.eyeOf();
    made.visible = plainSolid.joined(revealed);
    made.oreSight = perception.oreSightOf();
    made.sharpening = Sharpening(perception.dialOf(Channel.textureSharpen), PLAIN_SHARPEN_SCALE + perception.dialOf(Channel.textureSharpenScale));
    made.flatten = perception.dialOf(Channel.flatten);
    made.shapes = SurfaceBands.of(perception.shapeFilterOf());
    made.shapeReach = perception.tunedOf(Channel.shapeReach);
    made.shapeDistance = perception.tunedOf(Channel.shapeDistance);
    made.patches = SurfaceBands.of(perception.patchFilterOf());
    made.patchDistance = perception.tunedOf(Channel.patchDistance);
    made.spectrum = perception.spectrumFilterOf();
    made.grain = GrainBands.of(perception.grainFilterOf());
    made.shading = Shading(1 + perception.dialOf(Channel.cornerShading));
    made.sought = SoughtHues(PLAIN_SOUGHT_SPREAD * (1 + perception.dialOf(Channel.soughtHueSpread)), PLAIN_SOUGHT_RATE * (1 + perception.dialOf(Channel.soughtHueRate)), PLAIN_MARK_RIM * (1 + perception.dialOf(Channel.markRim)));
    return made;
}
