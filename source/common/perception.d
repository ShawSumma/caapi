module common.perception;

import core.stdc.math : cosf, expf, fabsf, log2f, powf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Blocks, Length, Ratio, Time;
import common.color : COLOR_CHANNELS, Eye, SEEN_CHANNELS, Seen, SpectralFilter, Spectrum, SpectrumMap, directionOf, dotOf, spectrumOf;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MATERIAL_KIND, MOST_FAMILIES, MaterialSet, Materials, familyNamed, has, including, joined, materialCount, materialOfNode, within, without;
import common.settings : CharacterConfig;
import contract.binding : kebabOf;
import contract.content : ContentRef, Holder;
import contract.material : Material;

enum Length EYE_BACK_PER_LEVEL = Length(1.0f);
enum Time MOST_AFTERIMAGE_TIME = Time(0.2f);
enum float PLAIN_DARK_DRAWN = 0.2f;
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
enum float PLAIN_SHAPE_WIDTH = 1;
enum float PLAIN_SHAPE_REACH = 0.5f;
enum float PLAIN_DETAIL_DISTANCE = 2.5f;
enum float PLAIN_PATCH_FREQUENCY = 0.25f;
enum float PLAIN_PATCH_WIDTH = 1;
enum float PLAIN_SPECTRUM_BAND = 2;
enum float PLAIN_SPECTRUM_BANDS_WIDE = 1;
enum float PLAIN_GRAIN_FREQUENCY = 1;
enum float PLAIN_GRAIN_WIDTH = 2;
enum float PLAIN_SOUGHT_SPREAD = 4;
enum float PLAIN_SOUGHT_RATE = 0.3f;
enum float PLAIN_MARK_RIM = 0.2f;

enum uint SHAPE_OCTAVES = 3;
enum uint GRAIN_OCTAVES = 4;

immutable float[SHAPE_OCTAVES] SHAPE_FREQUENCIES = [0.5f, 0.25f, 0.125f];
immutable float[GRAIN_OCTAVES] GRAIN_FREQUENCIES = [8, 4, 2, 1];
immutable string[COLOR_CHANNELS] SPECTRUM_BAND_NAMES = ["1st color", "2nd color", "3rd color", "4th color", "5th color"];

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
    DialGroup.worldShapes: "Shape of the ground",
    DialGroup.surfaceColor: "Color patches",
    DialGroup.colorSpectrum: "The 5 basic colors",
    DialGroup.grain: "Textures",
    DialGroup.body: "Body",
    DialGroup.view: "View",
    DialGroup.warp: "Swaying",
    DialGroup.firstEye: "Your eye, receptor 1 of 3",
    DialGroup.secondEye: "Your eye, receptor 2 of 3",
    DialGroup.thirdEye: "Your eye, receptor 3 of 3",
    DialGroup.sharpening: "Sharpness",
    DialGroup.shading: "Shading",
    DialGroup.oreSight: "Ore sight",
    DialGroup.soughtMarks: "Highlight on the blocks you look for",
];

enum Reading : ubyte {
    amount,
    scale,
    eyeShare,
    cyclesPerBlock,
    octaves,
    gain,
    octaveShift,
    blocks,
    units,
    spectrumPlace,
    bandsWide,
    bandsMoved,
    huesPerUnit,
    huesPerSecond,
}

struct Dial {
    DialGroup group;
    string label;
    string raised;
    string lowered;
    float least;
    float most;
    float step;
    Reading reading = Reading.amount;
    float plain = 0;
}

immutable Dial[CHANNEL_COUNT] DIALS = [
    Channel.walkSpeed: Dial(DialGroup.body, "Walking speed", "Faster", "Slower", -2, 2, 0.2f, Reading.scale),
    Channel.gravity: Dial(DialGroup.body, "Weight", "Heavier", "Lighter", -2, 2, 0.2f, Reading.scale),
    Channel.jumpHeight: Dial(DialGroup.body, "Jump height", "Higher jumps", "Lower jumps", -2, 2, 0.2f, Reading.scale),
    Channel.fieldOfView: Dial(DialGroup.view, "Field of view", "Wider view", "Narrower view", -1, 1, 0.1f, Reading.scale),
    Channel.eyeOffset: Dial(DialGroup.view, "View from behind", "View from behind", "View from behind", 0, 2, 0.1f),
    Channel.warp: Dial(DialGroup.warp, "Strength", "Swaying", "Swaying", 0, 0.15f, 0.015f),
    Channel.warpFrequency: Dial(DialGroup.warp, "Narrowness of the waves", "Narrow waves", "Wide waves", -2, 2, 0.2f, Reading.scale),
    Channel.warpSpeed: Dial(DialGroup.warp, "Speed", "Fast swaying", "Slow swaying", -1, 3, 0.25f, Reading.gain),
    Channel.firstEyeRed: Dial(DialGroup.firstEye, "1st color", "Eye 1: more 1st color", "Eye 1: less 1st color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.firstEyeGreen: Dial(DialGroup.firstEye, "2nd color", "Eye 1: more 2nd color", "Eye 1: less 2nd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.firstEyeBlue: Dial(DialGroup.firstEye, "3rd color", "Eye 1: more 3rd color", "Eye 1: less 3rd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.firstEyeFourth: Dial(DialGroup.firstEye, "4th color", "Eye 1: more 4th color", "Eye 1: less 4th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.firstEyeFifth: Dial(DialGroup.firstEye, "5th color", "Eye 1: more 5th color", "Eye 1: less 5th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.secondEyeRed: Dial(DialGroup.secondEye, "1st color", "Eye 2: more 1st color", "Eye 2: less 1st color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.secondEyeGreen: Dial(DialGroup.secondEye, "2nd color", "Eye 2: more 2nd color", "Eye 2: less 2nd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.secondEyeBlue: Dial(DialGroup.secondEye, "3rd color", "Eye 2: more 3rd color", "Eye 2: less 3rd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.secondEyeFourth: Dial(DialGroup.secondEye, "4th color", "Eye 2: more 4th color", "Eye 2: less 4th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.secondEyeFifth: Dial(DialGroup.secondEye, "5th color", "Eye 2: more 5th color", "Eye 2: less 5th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.thirdEyeRed: Dial(DialGroup.thirdEye, "1st color", "Eye 3: more 1st color", "Eye 3: less 1st color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.thirdEyeGreen: Dial(DialGroup.thirdEye, "2nd color", "Eye 3: more 2nd color", "Eye 3: less 2nd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.thirdEyeBlue: Dial(DialGroup.thirdEye, "3rd color", "Eye 3: more 3rd color", "Eye 3: less 3rd color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.thirdEyeFourth: Dial(DialGroup.thirdEye, "4th color", "Eye 3: more 4th color", "Eye 3: less 4th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.thirdEyeFifth: Dial(DialGroup.thirdEye, "5th color", "Eye 3: more 5th color", "Eye 3: less 5th color", -2, 2, 0.1f, Reading.eyeShare),
    Channel.afterimage: Dial(DialGroup.view, "Trails", "Trails", "Trails", 0, 1, 0.1f),
    Channel.textureSharpen: Dial(DialGroup.sharpening, "Strength", "Sharp textures", "Soft textures", -1, 3, 0.25f),
    Channel.textureSharpenScale: Dial(DialGroup.sharpening, "Size", "Broad sharpening", "Fine sharpening", -1.5f, 4, 0.5f, Reading.octaves, PLAIN_SHARPEN_SCALE),
    Channel.flatten: Dial(DialGroup.view, "Flatness", "Flattened", "Flattened", 0, 0.85f, 0.1f),
    Channel.shapeFrequency: Dial(DialGroup.worldShapes, "Size of the shapes", "Smaller shapes change", "Larger shapes change", -1.5f, 1.5f, 0.5f, Reading.cyclesPerBlock, PLAIN_SHAPE_FREQUENCY),
    Channel.shapeWidth: Dial(DialGroup.worldShapes, "Range of sizes", "More shapes change", "Fewer shapes change", -0.75f, 3, 0.25f, Reading.octaves, PLAIN_SHAPE_WIDTH),
    Channel.shapeGain: Dial(DialGroup.worldShapes, "Roughness", "Rougher ground", "Smoother ground", -1, 4, 0.5f, Reading.gain),
    Channel.shapeReach: Dial(DialGroup.worldShapes, "Largest corner shift", "Shapes bend more", "Shapes bend less", -0.5f, 3.5f, 0.25f, Reading.blocks, PLAIN_SHAPE_REACH),
    Channel.shapeDistance: Dial(DialGroup.worldShapes, "Fade distance", "Bends seen farther", "Bends seen nearer", -1.5f, 1.5f, 0.5f, Reading.units, PLAIN_DETAIL_DISTANCE),
    Channel.patchFrequency: Dial(DialGroup.surfaceColor, "Size of the patches", "Smaller color patches", "Larger color patches", -1.5f, 1.5f, 0.5f, Reading.cyclesPerBlock, PLAIN_PATCH_FREQUENCY),
    Channel.patchWidth: Dial(DialGroup.surfaceColor, "Range of sizes", "More color patches", "Fewer color patches", -0.75f, 3, 0.25f, Reading.octaves, PLAIN_PATCH_WIDTH),
    Channel.patchGain: Dial(DialGroup.surfaceColor, "Contrast", "Blotchy colors", "Colors run together", -1, 4, 0.5f, Reading.gain),
    Channel.patchDistance: Dial(DialGroup.surfaceColor, "Fade distance", "Patches seen farther", "Patches seen nearer", -1.5f, 1.5f, 0.5f, Reading.units, PLAIN_DETAIL_DISTANCE),
    Channel.spectrumBand: Dial(DialGroup.colorSpectrum, "Color that changes", "Later colors change", "Earlier colors change", -1, 3, 0.5f, Reading.spectrumPlace, PLAIN_SPECTRUM_BAND),
    Channel.spectrumWidth: Dial(DialGroup.colorSpectrum, "Colors around it", "More colors change", "Fewer colors change", -0.75f, 4, 0.25f, Reading.bandsWide, PLAIN_SPECTRUM_BANDS_WIDE),
    Channel.spectrumGain: Dial(DialGroup.colorSpectrum, "Strength", "Some colors stronger", "Some colors weaker", -1, 3, 0.25f, Reading.gain),
    Channel.spectrumShift: Dial(DialGroup.colorSpectrum, "Shift", "Colors shifted up", "Colors shifted down", -4, 4, 0.5f, Reading.bandsMoved),
    Channel.grainFrequency: Dial(DialGroup.grain, "Size of the grain", "Finer grain changes", "Coarser grain changes", -2, 3, 0.5f, Reading.cyclesPerBlock, PLAIN_GRAIN_FREQUENCY),
    Channel.grainWidth: Dial(DialGroup.grain, "Range of sizes", "More grain changes", "Less grain changes", -1.75f, 5, 0.25f, Reading.octaves, PLAIN_GRAIN_WIDTH),
    Channel.grainGain: Dial(DialGroup.grain, "Roughness", "Rougher textures", "Smoother textures", -1, 4, 0.5f, Reading.gain),
    Channel.grainShift: Dial(DialGroup.grain, "Fineness", "Finer textures", "Coarser textures", -3, 3, 0.5f, Reading.octaveShift),
    Channel.cornerShading: Dial(DialGroup.shading, "Dark corners", "Darker corners", "Lighter corners", -1, 3, 0.25f, Reading.gain),
    Channel.oreSight: Dial(DialGroup.oreSight, "Strength", "Seeing ore", "Seeing ore", 0, 1, 0.1f),
    Channel.oreSightGrey: Dial(DialGroup.oreSight, "Remaining light", "Brighter ore sight", "Darker ore sight", -1, 3, 0.25f, Reading.gain),
    Channel.starCount: Dial(DialGroup.oreSight, "Number of stars", "More stars", "Fewer stars", -0.05f, 0.45f, 0.05f, Reading.units, PLAIN_STAR_ODDS),
    Channel.starSize: Dial(DialGroup.oreSight, "Star size", "Bigger stars", "Smaller stars", -2, 2, 0.2f, Reading.scale),
    Channel.soughtHueSpread: Dial(DialGroup.soughtMarks, "Number of colors", "Colorful highlights", "Plain highlights", -1, 3, 0.25f, Reading.huesPerUnit, PLAIN_SOUGHT_SPREAD),
    Channel.soughtHueRate: Dial(DialGroup.soughtMarks, "Color changes", "Flickering highlights", "Steady highlights", -1, 3, 0.25f, Reading.huesPerSecond, PLAIN_SOUGHT_RATE),
    Channel.markRim: Dial(DialGroup.soughtMarks, "Outline width", "Thick outlines", "Thin outlines", -0.75f, 3, 0.25f, Reading.gain),
    Channel.nightSight: Dial(DialGroup.view, "Night sight", "Night sight", "Night blindness", -2, 2, 0.2f, Reading.scale),
    Channel.darkColor: Dial(DialGroup.view, "Color in the dark", "Colors in the dark", "Colorless in dim light", -2, 2, 0.2f, Reading.scale),
];

double percentOf(float tuned, float plain) {
    return 100.0 * tuned / plain;
}

float eyeShareOf(ref const Perception perception, Channel channel) {
    uint index = channel - Channel.firstEyeRed;
    return perception.eyeOf().looks[index / COLOR_CHANNELS][index % COLOR_CHANNELS];
}

const(char)[] dialText(ref const Perception perception, Channel channel, char[] buffer) {
    float plain = DIALS[channel].plain;
    float level = perception.dialOf(channel);
    final switch (DIALS[channel].reading) {
        case Reading.amount:
            return printed(buffer, "%.0f%%", percentOf(level, 1));
        case Reading.scale:
            return printed(buffer, "%.0f%%", percentOf(expf(level), 1));
        case Reading.eyeShare:
            return printed(buffer, "%.0f%%", percentOf(perception.eyeShareOf(channel), 1));
        case Reading.cyclesPerBlock:
            return printed(buffer, "%.1f blocks", cast(double)(1 / (plain * powf(2, level))));
        case Reading.octaves:
        case Reading.units:
            return printed(buffer, "%.0f%%", percentOf(plain + level, plain));
        case Reading.gain:
        case Reading.huesPerUnit:
            return printed(buffer, "%.0f%%", percentOf(1 + level, 1));
        case Reading.octaveShift:
            return printed(buffer, "%.0f%%", percentOf(powf(2, level), 1));
        case Reading.blocks:
            return printed(buffer, "%.2f blocks", cast(double)(plain + level));
        case Reading.spectrumPlace:
            return printed(buffer, "%.1f of %u", cast(double)(plain + level), COLOR_CHANNELS);
        case Reading.bandsWide:
            return printed(buffer, "%.1f", cast(double)(plain + level));
        case Reading.bandsMoved:
            return printed(buffer, "%+.1f", cast(double) level);
        case Reading.huesPerSecond:
            return printed(buffer, "%.2f per second", cast(double)(plain * (1 + level)));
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
    float center = 1;
    float width = 1;
    float gain = 1;
    float shift = 0;

    float weightAt(float frequency) const {
        return bandWeight(log2f(frequency / center), width);
    }

    float gainAt(float frequency) const {
        return 1 + (gain - 1) * weightAt(frequency);
    }

    float movedTo(float frequency) const {
        return frequency * powf(2, shift * weightAt(frequency));
    }
}

float tunedOf(ref const Perception perception, Channel channel) {
    return DIALS[channel].plain + perception.dialOf(channel);
}

float tunedFrequencyOf(ref const Perception perception, Channel channel) {
    return DIALS[channel].plain * powf(2, perception.dialOf(channel));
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
    float center = perception.tunedOf(Channel.spectrumBand);
    float width = perception.tunedOf(Channel.spectrumWidth);
    float gain = 1 + perception.dialOf(Channel.spectrumGain);
    float shift = perception.dialOf(Channel.spectrumShift);
    SpectralFilter made;
    foreach (band; 0 .. COLOR_CHANNELS) {
        float weight = bandWeight(band + 1 - center, width);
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

    bool opEquals(SurfaceBands other) const {
        return added[] == other.added[];
    }

    bool isPlain() const {
        uint octave = 0;
        while (octave < SHAPE_OCTAVES && added[octave] == 0) {
            octave += 1;
        }
        return octave == SHAPE_OCTAVES;
    }
}

struct Bend {
    SurfaceBands bands;
    float reach = PLAIN_SHAPE_REACH;

    bool isPlain() const {
        return bands.isPlain();
    }

    Blocks farthest() const {
        if (isPlain()) {
            return Blocks(0);
        } else {
            return Blocks(reach);
        }
    }

    float shiftOf(ref const float[SHAPE_OCTAVES] heights) const {
        float shift = bands.added[0] * heights[0];
        foreach (octave; 1 .. SHAPE_OCTAVES) {
            shift += bands.added[octave] * (heights[octave] - heights[octave - 1]);
        }
        return clamped(shift, -reach, reach);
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
    float darkSight = 1;
    float darkDrawn = PLAIN_DARK_DRAWN;
    Length eyeBack;
    Warp warp;
    Time warpSeconds;
    Time afterimageTime;
    Eye eye;
    MaterialSet visible;
    OreSightLook oreSight;
    Sharpening sharpening;
    float flatten = 0;
    Bend bend;
    float shapeDistance = PLAIN_DETAIL_DISTANCE;
    SurfaceBands patches;
    float patchDistance = PLAIN_DETAIL_DISTANCE;
    SpectralFilter spectrum;
    GrainBands grain;
    Shading shading;
    SoughtHues sought;

    bool wantsSurfaceDetail() const {
        return !bend.isPlain() || !patches.isPlain();
    }

    float shapeSight() const {
        return shapeDistance + eyeBack.value;
    }

    float detailRange() const {
        float range = 0;
        if (!bend.isPlain()) {
            range = shapeSight();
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

    void update(ref const Perception perception, ref const Materials materials) {
        foreach (index, ref family; materials.families.slice()) {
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

struct Lenses {
    Array!NamedPreset presets;
    Array!Lens lenses;
    MaterialSet materials;
}

Lens lensOf(ref const Perception perception, ref const Materials materials) {
    Lens made;
    Eye eye = perception.eyeOf();
    SpectralFilter filter = perception.spectrumFilterOf();
    made.map = SpectrumMap.of(eye, filter);
    foreach (index, ref family; materials.families.slice()) {
        if (perception.reveal[index].value > REVEAL_ON_LEVEL) {
            made.reveals = made.reveals.joined(family.members);
        }
    }
    return made;
}

void buildLenses(ref ContentGraph graph, ref const Materials materials, ref Lenses made) {
    made.lenses.clear();
    made.lenses.resize(materials.materialCount());
    made.materials = MaterialSet.init;
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            foreach (edge; graph.edgesFrom(node)) {
                if (graph.isEdgeKind(edge, "lens")) {
                    MaybeIndex!uint preset = made.presetNamed(graph.nameOf(graph.edges.ptr[edge].to));
                    Material material = materialOfNode(graph, node);
                    made.lenses.ptr[material.id] = lensOf(made.presets.ptr[preset.value].perception, materials);
                    made.materials = made.materials.including(material);
                }
            }
        }
    }
}

bool isLens(ref const Lenses lenses, Material material) {
    return lenses.materials.has(material);
}

void declarePerception(ref ContentGraph graph) {
    declare(graph, PERCEPTION_DECLARATIONS, PERCEPTION_SOURCE);
}

Maybe!Sense senseNamed(const(char)[] name, ref const Materials materials) {
    uint index = 0;
    while (index < CHANNEL_COUNT && CHANNEL_NAMES[index] != name) {
        index += 1;
    }
    MaybeIndex!uint family = materials.familyNamed(name);
    if (index < CHANNEL_COUNT) {
        return Maybe!Sense.of(Sense.of(cast(Channel) index));
    } else if (family.exists) {
        return Maybe!Sense.of(Sense.ofFamily(family.value));
    } else {
        return Maybe!Sense.init;
    }
}

const(char)[] nameOf(Sense sense, ref const Materials materials) {
    final switch (sense.kind) {
        case SenseKind.channel:
            return CHANNEL_NAMES[sense.index];
        case SenseKind.family:
            return materials.families.ptr[sense.index].name;
    }
}

void reportUnread(ref ContentGraph graph, uint owner, const(char)[] sense) {
    char[PROBLEM_CAPACITY] buffer;
    graph.report(owner, printed(buffer[], "names an unknown sense, '%.*s'", cast(int) sense.length, sense.ptr));
}

void buildPerception(ref ContentGraph graph, ref const Materials materials, ref Lenses lenses) {
    lenses.presets.clear();
    lenses.presets.append(NamedPreset(PLAIN_PRESET, Perception.init));
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, PRESET_KIND)) {
            Perception made;
            foreach (edge; graph.edgesFrom(node)) {
                Maybe!Sense sense = senseNamed(graph.nameOf(graph.edges.ptr[edge].to), materials);
                if (!sense.exists) {
                    reportUnread(graph, graph.edges.ptr[edge].owner, graph.nameOf(graph.edges.ptr[edge].to));
                } else {
                    made = made.leveled(sense.value, Ratio(graph.number(ContentRef(edge, Holder.edge), "level")));
                }
            }
            lenses.presets.append(NamedPreset(graph.nameOf(node), made));
        }
    }
    buildLenses(graph, materials, lenses);
}

MaybeIndex!uint presetNamed(ref const Lenses lenses, const(char)[] name) {
    const(NamedPreset)[] presets = lenses.presets.slice();
    uint index = 0;
    while (index < presets.length && presets[index].name != name) {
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
    effective.bend = perception.bendOf();
    return effective;
}

Bend bendOf(ref const Perception perception) {
    return Bend(SurfaceBands.of(perception.shapeFilterOf()), perception.tunedOf(Channel.shapeReach));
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

Seen darkWeights() {
    Spectrum look = darkLook();
    Seen made;
    foreach (input; 0 .. SEEN_CHANNELS) {
        Seen alone = 0;
        alone[input] = 1;
        made[input] = dotOf(look, spectrumOf(alone));
    }
    return made;
}

OreSightLook oreSightOf(ref const Perception perception) {
    return OreSightLook(
        perception.dialOf(Channel.oreSight),
        PLAIN_SIGHT_GREY * (1 + perception.dialOf(Channel.oreSightGrey)),
        PLAIN_STAR_ODDS + perception.dialOf(Channel.starCount),
        PLAIN_STAR_CELLS * expf(-perception.dialOf(Channel.starSize)),
    );
}

ViewEffects viewOf(ref const Perception perception, Time time, MaterialSet revealed, Ratio comfort, ref const Materials materials) {
    ViewEffects made;
    made.fieldTangentScale = Ratio(expf(perception.dialOf(Channel.fieldOfView)));
    made.darkSight = expf(perception.dialOf(Channel.nightSight));
    made.darkDrawn = lowerOf(PLAIN_DARK_DRAWN * expf(-perception.dialOf(Channel.darkColor)), 1.0f);
    made.eyeBack = EYE_BACK_PER_LEVEL * perception.dialOf(Channel.eyeOffset);
    made.warp = perception.warpOf(comfort);
    made.warpSeconds = time;
    made.afterimageTime = MOST_AFTERIMAGE_TIME * (perception.dialOf(Channel.afterimage) * comfort.value);
    made.eye = perception.eyeOf();
    made.visible = materials.plainSolid.joined(revealed);
    made.oreSight = perception.oreSightOf();
    made.sharpening = Sharpening(perception.dialOf(Channel.textureSharpen), PLAIN_SHARPEN_SCALE + perception.dialOf(Channel.textureSharpenScale));
    made.flatten = perception.dialOf(Channel.flatten);
    made.bend = perception.bendOf();
    made.shapeDistance = perception.tunedOf(Channel.shapeDistance);
    made.patches = SurfaceBands.of(perception.patchFilterOf());
    made.patchDistance = perception.tunedOf(Channel.patchDistance);
    made.spectrum = perception.spectrumFilterOf();
    made.grain = GrainBands.of(perception.grainFilterOf());
    made.shading = Shading(1 + perception.dialOf(Channel.cornerShading));
    made.sought = SoughtHues(PLAIN_SOUGHT_SPREAD * (1 + perception.dialOf(Channel.soughtHueSpread)), PLAIN_SOUGHT_RATE * (1 + perception.dialOf(Channel.soughtHueRate)), PLAIN_MARK_RIM * (1 + perception.dialOf(Channel.markRim)));
    return made;
}
