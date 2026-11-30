module common.perception;

import core.stdc.math : expf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Length, Ratio, Time;
import common.color : COLOR_CHANNELS, Eye, SEEN_CHANNELS, Spectrum, directionOf;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MOST_FAMILIES, MaterialSet, families, familyNamed, joined, plainSolid, within, without;
import common.settings : CharacterConfig;
import plugins.api.binding : kebabOf;
import plugins.api.content : ContentRef, Holder;

enum Length EYE_BACK_PER_LEVEL = Length(1.0f);
enum Time MOST_AFTERIMAGE_TIME = Time(0.2f);
enum float PLAIN_FOG_SHARPNESS = 4;
enum float PLAIN_WARP_FREQUENCY = 6;
enum float PLAIN_WARP_RATE_UP = 1.3f;
enum float PLAIN_WARP_RATE_ACROSS = 0.9f;
enum float PLAIN_SHARPEN_SCALE = 2;
enum float PLAIN_SIGHT_GREY = 0.22f;
enum float PLAIN_STAR_ODDS = 0.05f;
enum float PLAIN_STAR_CELLS = 5;
enum float REVEAL_ON_LEVEL = 0.6f;
enum float REVEAL_OFF_LEVEL = 0.4f;
enum uint FRACTAL_BANDS = 6;

enum Channel : ubyte {
    walkSpeed,
    gravity,
    jumpHeight,
    fieldOfView,
    fog,
    fogSharpness,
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
    fractalFinest,
    fractalFiner,
    fractalFine,
    fractalBroad,
    fractalBroader,
    fractalBroadest,
    oreSight,
    oreSightGrey,
    starCount,
    starSize,
}

static assert(Channel.thirdEyeFifth - Channel.firstEyeRed + 1 == SEEN_CHANNELS * COLOR_CHANNELS);
static assert(Channel.fractalBroadest - Channel.fractalFinest + 1 == FRACTAL_BANDS);

enum uint CHANNEL_COUNT = Channel.max + 1;

enum DialGroup : ubyte {
    body,
    view,
    warp,
    firstEye,
    secondEye,
    thirdEye,
    texture,
    fractal,
    oreSight,
}

immutable string[DialGroup.max + 1] DIAL_GROUP_TITLES = [
    DialGroup.body: "body",
    DialGroup.view: "view",
    DialGroup.warp: "warp",
    DialGroup.firstEye: "first direction of the eye",
    DialGroup.secondEye: "second direction of the eye",
    DialGroup.thirdEye: "third direction of the eye",
    DialGroup.texture: "textures and shapes",
    DialGroup.fractal: "fractal: gain of each size of detail",
    DialGroup.oreSight: "ore sight",
];

struct Dial {
    DialGroup group;
    string label;
    float least;
    float most;
    float step;
}

immutable Dial[CHANNEL_COUNT] DIALS = [
    Channel.walkSpeed: Dial(DialGroup.body, "walk speed", -2, 2, 0.2f),
    Channel.gravity: Dial(DialGroup.body, "weight", -2, 2, 0.2f),
    Channel.jumpHeight: Dial(DialGroup.body, "jump height", -2, 2, 0.2f),
    Channel.fieldOfView: Dial(DialGroup.view, "field of view", -1, 1, 0.1f),
    Channel.fog: Dial(DialGroup.view, "haze", -1, 3, 0.2f),
    Channel.fogSharpness: Dial(DialGroup.view, "haze edge", -1.5f, 1.5f, 0.2f),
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
    Channel.textureSharpen: Dial(DialGroup.texture, "texture sharpening", -1, 3, 0.25f),
    Channel.textureSharpenScale: Dial(DialGroup.texture, "sharpening size", -1.5f, 4, 0.5f),
    Channel.flatten: Dial(DialGroup.texture, "flattening", 0, 0.85f, 0.1f),
    Channel.fractalFinest: Dial(DialGroup.fractal, "finest", -1, 4, 0.5f),
    Channel.fractalFiner: Dial(DialGroup.fractal, "finer", -1, 4, 0.5f),
    Channel.fractalFine: Dial(DialGroup.fractal, "fine", -1, 4, 0.5f),
    Channel.fractalBroad: Dial(DialGroup.fractal, "broad", -1, 4, 0.5f),
    Channel.fractalBroader: Dial(DialGroup.fractal, "broader", -1, 4, 0.5f),
    Channel.fractalBroadest: Dial(DialGroup.fractal, "broadest", -1, 4, 0.5f),
    Channel.oreSight: Dial(DialGroup.oreSight, "strength", 0, 1, 0.1f),
    Channel.oreSightGrey: Dial(DialGroup.oreSight, "grey left", -1, 3, 0.25f),
    Channel.starCount: Dial(DialGroup.oreSight, "stars", -0.05f, 0.45f, 0.05f),
    Channel.starSize: Dial(DialGroup.oreSight, "star size", -2, 2, 0.2f),
];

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

struct ViewEffects {
    Ratio fieldTangentScale = Ratio(1);
    Ratio fogShare = Ratio(1);
    float fogSharpness = PLAIN_FOG_SHARPNESS;
    Length eyeBack;
    Warp warp;
    Time warpSeconds;
    Time afterimageTime;
    Eye eye;
    MaterialSet visible;
    OreSightLook oreSight;
    Sharpening sharpening;
    float flatten = 0;
    float[FRACTAL_BANDS] fractal = 0;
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
`;

__gshared Array!NamedPreset presets;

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
    made.fogShare = Ratio(lowerOf(1.0f, expf(-perception.dialOf(Channel.fog))));
    made.fogSharpness = PLAIN_FOG_SHARPNESS * expf(perception.dialOf(Channel.fogSharpness));
    made.eyeBack = EYE_BACK_PER_LEVEL * perception.dialOf(Channel.eyeOffset);
    made.warp = perception.warpOf(comfort);
    made.warpSeconds = time;
    made.afterimageTime = MOST_AFTERIMAGE_TIME * (perception.dialOf(Channel.afterimage) * comfort.value);
    made.eye = perception.eyeOf();
    made.visible = plainSolid.joined(revealed);
    made.oreSight = perception.oreSightOf();
    made.sharpening = Sharpening(perception.dialOf(Channel.textureSharpen), PLAIN_SHARPEN_SCALE + perception.dialOf(Channel.textureSharpenScale));
    made.flatten = perception.dialOf(Channel.flatten);
    foreach (band, ref gain; made.fractal) {
        gain = perception.dialOf(cast(Channel)(Channel.fractalFinest + band));
    }
    return made;
}
