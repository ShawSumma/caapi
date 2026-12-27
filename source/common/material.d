module common.material;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.numbers : lowerOf;
import base.stdio : printed;
import common.color : linearToSrgb, srgbToLinear;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, ENGINE_OWNER, PROBLEM_CAPACITY, targetOf;
import common.finish : DYE_SLOTS, Finish, MAKE_SLOTS, UNDYED, USUAL_MAKE;
import contract.content : ContentRef, Holder;
import contract.material : MOST_MATERIALS, Material;

enum string MATERIAL_KIND = "material";
enum string FAMILY_KIND = "hidden-family";
enum string MAKE_KIND = "make";
enum string DYE_KIND = "dye";
enum float CHANNEL_MOST = 255;
enum uint MOST_FAMILIES = 8;
enum uint MOST_CLEAR_MATERIALS = 7;
enum uint NOT_CLEAR = 0;

enum string MATERIAL_SOURCE = "common/material.d";
enum string MATERIAL_DECLARATIONS = `
kind hidden-family {
}

kind noise {
    pattern: "cloudy" | "speckled" | "veined" | "pitted" | "layered" | "streaked" | "planked" | "barked" = "cloudy" "what its waves make: soft clouds, flecks, thin lines, small dark holes, level layers, upright streaks, level boards or streaks along the way a log grew"
    finest: number 0..3.9 = 1 "the share of waves 1/8 of a block long, against the usual"
    fine: number 0..3.9 = 1 "the share of waves 1/4 of a block long"
    broad: number 0..3.9 = 1 "the share of waves 1/2 of a block long"
    broadest: number 0..3.9 = 1 "the share of waves as long as a block"
}

kind material {
    color: color "the color of its faces"
    grain: number 0.. = 0 "how much its color varies over a face"
    noise: optional -> noise "the way it varies, soft clouds of every size if left out"
    see-through: flag "light passes it, and what is behind it is drawn"
    hazy: flag "it is see-through as a mist: part of what is behind it shows through it and the rest takes its color"
    leafy: flag "it is see-through as a mass of leaves: there are holes between them, and what is behind shows through the holes"
    clear: flag "it is see-through as water: light crosses it and is absorbed along the way, and its surface reflects"
    transmits: color light "for a clear material, the share of each colour of light left after crossing one block of it"
    refraction: number 1.. = 1 "for a clear material, its refractive index, which sets how much its surface reflects"
    glows: flag "it is lit by itself"
    faceted: flag "its faces are cut like a gem's, and its color deepens with the way light takes inside it"
    fluid: flag "its surface ripples"
    passable: flag "a body goes through it"
    climbable: flag "a body touching it holds on instead of falling, and climbs it with the keys that jump and sink"
    mark: "none" | "thin" | "thick" | "double" | "dotted" | "cored" = "none" "a line on its faces that runs on to the blocks beside it"
    lettering: text = "" "words written on its upright faces, as on a sign"
    writable: flag "words of any kind can be written on its upright faces"
    ink: color "the color of its mark or its lettering"
    hidden-in: optional -> hidden-family
    takes-make: flag "what it was made from tints it"
    takes-dye: flag "it can be dyed"
    laid-make: optional -> make "what one laid with a place was made from"
    laid-dye: optional -> dye "what one laid with a place was dyed with"
}

kind make {
    title: text "how a thing made from it is told apart"
    source: some -> material "the blocks it comes from"
    shown: color "the color of the block below when made from it"
    against: one -> material "a block made from it, whose own color is that of the usual make"
}

kind dye {
    title: text "how a thing dyed with it is told apart"
    reflects: color light "the share of each color of light that is left by it"
}

kind group {
    member: many -> material
}
`;

void declareMaterials(ref ContentGraph graph) {
    declare(graph, MATERIAL_DECLARATIONS, MATERIAL_SOURCE);
}

Material materialOfNode(ref const ContentGraph graph, uint node) {
    return Material(cast(ubyte) graph.ordinalOf(node));
}

enum uint BITS_PER_WORD = 32;
enum uint MATERIAL_WORDS = MOST_MATERIALS / BITS_PER_WORD;

uint materialCount(ref const Materials materials) {
    return cast(uint) materials.names.length;
}

struct ByteColor {
    ubyte red;
    ubyte green;
    ubyte blue;
}

enum Mark : ubyte {
    none,
    thin,
    thick,
    double_,
    dotted,
    cored,
}

immutable string[Mark.max + 1] MARK_WORDS = ["none", "thin", "thick", "double", "dotted", "cored"];

enum Pattern : ubyte {
    cloudy,
    speckled,
    veined,
    pitted,
    layered,
    streaked,
    planked,
    barked,
}

immutable string[Pattern.max + 1] PATTERN_WORDS = ["cloudy", "speckled", "veined", "pitted", "layered", "streaked", "planked", "barked"];
immutable string[4] NOISE_WEIGHTS = ["finest", "fine", "broad", "broadest"];
enum uint NOISE_PATTERN_BITS = 3;
enum uint NOISE_WEIGHT_BITS = 6;
enum uint NOISE_WEIGHT_STEPS = 16;
enum uint EVEN_WEIGHTS = NOISE_WEIGHT_STEPS * (1 | 1 << NOISE_WEIGHT_BITS | 1 << (2 * NOISE_WEIGHT_BITS) | 1 << (3 * NOISE_WEIGHT_BITS));
enum uint PLAIN_NOISE = EVEN_WEIGHTS << NOISE_PATTERN_BITS | Pattern.cloudy;
static assert(Pattern.max < 1 << NOISE_PATTERN_BITS);
static assert(NOISE_PATTERN_BITS + NOISE_WEIGHTS.length * NOISE_WEIGHT_BITS <= BITS_PER_WORD);

struct MaterialSet {
    uint[MATERIAL_WORDS] words;
}

struct Family {
    const(char)[] name;
    MaterialSet members;
}

struct Materials {
    Array!(const(char)[]) names;
    Array!ByteColor colors;
    Array!float grains;
    Array!uint noises;
    Array!ulong nameHashes;
    Array!(MaybeIndex!uint) familyOfMaterial;
    Array!Family families;
    MaterialSet seeThrough;
    MaterialSet hazy;
    MaterialSet leafy;
    MaterialSet clear;
    Array!Material clearList;
    Array!(float[3]) blockTransmits;
    Array!float refractions;
    MaterialSet glowing;
    MaterialSet faceted;
    MaterialSet hidden;
    MaterialSet plainSolid;
    MaterialSet fluids;
    MaterialSet passable;
    MaterialSet climbable;
    Array!ByteColor inks;
    Array!Mark marks;
    MaterialSet marked;
    MaterialSet barked;
    MaterialSet meetingMarks;
    Array!(const(char)[]) letterings;
    MaterialSet lettered;
    MaterialSet writable;
    MaterialSet takesMake;
    MaterialSet takesDye;
    Array!Finish laid;
    ubyte[MOST_MATERIALS] makeOf;
    Array!Tint makes;
    Array!Tint dyes;
}

struct Tint {
    const(char)[] title;
    float[3] light = 1;
}

pragma(inline, true) bool has(MaterialSet set, Material material) {
    return (set.words[material.id / BITS_PER_WORD] & (1u << (material.id % BITS_PER_WORD))) != 0;
}

MaterialSet including(MaterialSet set, Material material) {
    MaterialSet made = set;
    made.words[material.id / BITS_PER_WORD] |= 1u << (material.id % BITS_PER_WORD);
    return made;
}

MaterialSet joined(MaterialSet set, MaterialSet other) {
    MaterialSet made = set;
    foreach (index; 0 .. MATERIAL_WORDS) {
        made.words[index] |= other.words[index];
    }
    return made;
}

MaterialSet within(MaterialSet set, MaterialSet other) {
    MaterialSet made = set;
    foreach (index; 0 .. MATERIAL_WORDS) {
        made.words[index] &= other.words[index];
    }
    return made;
}

bool isFinishable(ref const Materials materials, Material material) {
    return materials.takesMake.has(material) || materials.takesDye.has(material);
}

float[3] tintOf(ref const Materials materials, Finish finish) {
    float[3] made = 1;
    foreach (channel; 0 .. made.length) {
        if (finish.make != USUAL_MAKE && finish.make <= materials.makes.length) {
            made[channel] *= materials.makes.ptr[finish.make - 1].light[channel];
        }
        if (finish.dye != UNDYED && finish.dye <= materials.dyes.length) {
            made[channel] *= materials.dyes.ptr[finish.dye - 1].light[channel];
        }
    }
    return made;
}

ByteColor tinted(ref const Materials materials, ByteColor color, Finish finish) {
    float[3] tint = materials.tintOf(finish);
    return ByteColor(tintedChannel(color.red, tint[0]), tintedChannel(color.green, tint[1]), tintedChannel(color.blue, tint[2]));
}

ubyte tintedChannel(ubyte channel, float tint) {
    return cast(ubyte)(lowerOf(linearToSrgb(srgbToLinear(channel / CHANNEL_MOST) * tint), 1.0f) * CHANNEL_MOST + 0.5f);
}

bool isEmpty(MaterialSet set) {
    uint index = 0;
    while (index < MATERIAL_WORDS && set.words[index] == 0) {
        index += 1;
    }
    return index == MATERIAL_WORDS;
}

MaterialSet without(MaterialSet set, MaterialSet other) {
    MaterialSet made = set;
    foreach (index; 0 .. MATERIAL_WORDS) {
        made.words[index] &= ~other.words[index];
    }
    return made;
}

ulong nameHashOf(ref const Materials materials, Material material) {
    return materials.nameHashes.ptr[material.id];
}

MaybeIndex!uint hiddenFamilyOf(ref const Materials materials, Material material) {
    return materials.familyOfMaterial.ptr[material.id];
}

bool isHidden(ref const Materials materials, Material material) {
    return materials.hidden.has(material);
}

bool isSameHiddenFamily(ref const Materials materials, Material material, Material beside) {
    MaybeIndex!uint own = materials.hiddenFamilyOf(material);
    MaybeIndex!uint other = materials.hiddenFamilyOf(beside);
    return own.exists && other.exists && own.value == other.value;
}

pragma(inline, true) bool isSeeThrough(ref const Materials materials, Material material) {
    return material == Material.none || materials.seeThrough.has(material) || materials.hidden.has(material);
}

bool isShownAgainst(ref const Materials materials, Material material, Material beside) {
    return material != Material.none && materials.isSeeThrough(beside) && !(materials.seeThrough.has(material) && material == beside) && !materials.isSameHiddenFamily(material, beside);
}

pragma(inline, true) bool isOccluding(ref const Materials materials, Material material) {
    return material != Material.none && !materials.hidden.has(material);
}

bool isGlowing(ref const Materials materials, Material material) {
    return materials.glowing.has(material);
}

MaterialSet withTrait(MaterialSet set, ref const ContentGraph graph, ContentRef at, Material material, string trait) {
    if (graph.number(at, trait) != 0) {
        return set.including(material);
    } else {
        return set;
    }
}

ubyte channelOf(ref const ContentGraph graph, ContentRef at, string key) {
    return cast(ubyte) graph.number(at, key);
}

void addMaterial(ref ContentGraph graph, uint node, ref Materials made) {
    ContentRef at = ContentRef(node, Holder.node);
    Material material = materialOfNode(graph, node);
    made.names.append(graph.nameOf(node));
    made.colors.append(ByteColor(channelOf(graph, at, "red"), channelOf(graph, at, "green"), channelOf(graph, at, "blue")));
    made.grains.append(cast(float) graph.number(at, "grain"));
    uint noise = noiseOf(graph, graph.targetOf(node, "noise"));
    made.noises.append(noise);
    if ((noise & ((1 << NOISE_PATTERN_BITS) - 1)) == Pattern.barked) {
        made.barked = made.barked.including(material);
    }
    made.nameHashes.append(murmurHash3(cast(const(ubyte)[]) graph.nameOf(node)).first);
    made.familyOfMaterial.append(MaybeIndex!uint.init);
    made.seeThrough = made.seeThrough.withTrait(graph, at, material, "see-through").withTrait(graph, at, material, "hazy").withTrait(graph, at, material, "leafy").withTrait(graph, at, material, "clear");
    made.hazy = made.hazy.withTrait(graph, at, material, "hazy");
    made.leafy = made.leafy.withTrait(graph, at, material, "leafy");
    made.clear = made.clear.withTrait(graph, at, material, "clear");
    made.blockTransmits.append(transmitsOf(graph, at));
    made.refractions.append(cast(float) graph.number(at, "refraction"));
    if (made.clear.has(material)) {
        addClear(graph, node, material, made);
    }
    made.glowing = made.glowing.withTrait(graph, at, material, "glows");
    made.faceted = made.faceted.withTrait(graph, at, material, "faceted");
    made.fluids = made.fluids.withTrait(graph, at, material, "fluid");
    made.passable = made.passable.withTrait(graph, at, material, "passable");
    made.climbable = made.climbable.withTrait(graph, at, material, "climbable");
    made.inks.append(ByteColor(channelOf(graph, at, "ink-red"), channelOf(graph, at, "ink-green"), channelOf(graph, at, "ink-blue")));
    Mark mark = markNamed(graph.textAt(at, "mark"));
    made.marks.append(mark);
    if (mark != Mark.none) {
        made.marked = made.marked.including(material);
    }
    made.letterings.append(graph.textAt(at, "lettering"));
    made.takesMake = made.takesMake.withTrait(graph, at, material, "takes-make");
    made.takesDye = made.takesDye.withTrait(graph, at, material, "takes-dye");
    made.laid.append(Finish(tintIndex(graph, graph.targetOf(node, "laid-make")), tintIndex(graph, graph.targetOf(node, "laid-dye"))));
    made.writable = made.writable.withTrait(graph, at, material, "writable");
    if (made.letterings.ptr[material.id].length > 0 || made.writable.has(material)) {
        made.lettered = made.lettered.including(material);
    }
}

ubyte tintIndex(ref const ContentGraph graph, MaybeIndex!uint node) {
    if (node.exists) {
        return cast(ubyte)(graph.ordinalOf(node.value) + 1);
    } else {
        return 0;
    }
}

float[3] linearOf(ByteColor color) {
    return [srgbToLinear(color.red / CHANNEL_MOST), srgbToLinear(color.green / CHANNEL_MOST), srgbToLinear(color.blue / CHANNEL_MOST)];
}

void addTint(ref ContentGraph graph, uint node, ref Array!Tint tints, Tint tint, uint slots) {
    if (tints.length + 1 == slots) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "'%.*s' is one more than the %u a block can tell apart", cast(int) name.length, name.ptr, slots - 1));
    } else {
        tints.append(tint);
    }
}

void addMake(ref ContentGraph graph, uint node, ref Materials made) {
    ContentRef at = ContentRef(node, Holder.node);
    float[3] tint = linearOf(ByteColor(channelOf(graph, at, "shown-red"), channelOf(graph, at, "shown-green"), channelOf(graph, at, "shown-blue")));
    foreach (edge; graph.edgesFrom(node)) {
        Material target = materialOfNode(graph, graph.edges.ptr[edge].to);
        if (graph.isEdgeKind(edge, "source")) {
            made.makeOf[target.id] = tintIndex(graph, MaybeIndex!uint.of(node));
        } else if (graph.isEdgeKind(edge, "against")) {
            float[3] usual = linearOf(made.colors.ptr[target.id]);
            foreach (channel; 0 .. tint.length) {
                tint[channel] /= usual[channel];
            }
        }
    }
    addTint(graph, node, made.makes, Tint(graph.textAt(at, "title"), tint), MAKE_SLOTS);
}

void addDye(ref ContentGraph graph, uint node, ref Materials made) {
    ContentRef at = ContentRef(node, Holder.node);
    float[3] light = [cast(float) graph.number(at, "reflects-red"), cast(float) graph.number(at, "reflects-green"), cast(float) graph.number(at, "reflects-blue")];
    addTint(graph, node, made.dyes, Tint(graph.textAt(at, "title"), light), DYE_SLOTS);
}

Pattern patternNamed(const(char)[] word) {
    uint index = 0;
    while (index < PATTERN_WORDS.length && PATTERN_WORDS[index] != word) {
        index += 1;
    }
    assert(index < PATTERN_WORDS.length);
    return cast(Pattern) index;
}

uint noiseOf(ref const ContentGraph graph, MaybeIndex!uint node) {
    if (!node.exists) {
        return PLAIN_NOISE;
    } else {
        ContentRef at = ContentRef(node.value, Holder.node);
        uint made = patternNamed(graph.textAt(at, "pattern"));
        foreach (index, weight; NOISE_WEIGHTS) {
            made |= cast(uint)(graph.number(at, weight) * NOISE_WEIGHT_STEPS + 0.5) << (NOISE_PATTERN_BITS + index * NOISE_WEIGHT_BITS);
        }
        return made;
    }
}

float[3] transmitsOf(ref const ContentGraph graph, ContentRef at) {
    if (graph.numberOf(at, "transmits-red").exists) {
        return [cast(float) graph.number(at, "transmits-red"), cast(float) graph.number(at, "transmits-green"), cast(float) graph.number(at, "transmits-blue")];
    } else {
        return [1.0f, 1.0f, 1.0f];
    }
}

void addClear(ref ContentGraph graph, uint node, Material material, ref Materials made) {
    if (made.clearList.length == MOST_CLEAR_MATERIALS) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the clear material '%.*s' is one more than the %u the renderer tells apart", cast(int) name.length, name.ptr, MOST_CLEAR_MATERIALS));
    } else {
        made.clearList.append(material);
    }
}

uint clearSlotOf(ref const Materials materials, Material material) {
    const(Material)[] clearList = materials.clearList.slice();
    uint index = 0;
    while (index < clearList.length && clearList[index] != material) {
        index += 1;
    }
    if (index < clearList.length) {
        return index + 1;
    } else {
        return NOT_CLEAR;
    }
}

Mark markNamed(const(char)[] word) {
    uint index = 0;
    while (index < MARK_WORDS.length && MARK_WORDS[index] != word) {
        index += 1;
    }
    assert(index < MARK_WORDS.length);
    return cast(Mark) index;
}

bool isMarkJoined(ref const Materials materials, Material material, Material beside) {
    return material == beside || materials.meetingMarks.has(beside);
}

Maybe!Material materialOfName(ref const Materials materials, const(char)[] name) {
    const(char[])[] names = materials.names.slice();
    uint index = 0;
    while (index < names.length && names[index] != name) {
        index += 1;
    }
    if (index < names.length) {
        return Maybe!Material.of(Material(cast(ubyte) index));
    } else {
        return Maybe!Material.init;
    }
}

MaybeIndex!uint familyNamed(ref const Materials materials, const(char)[] name) {
    const(Family)[] families = materials.families.slice();
    uint index = 0;
    while (index < families.length && families[index].name != name) {
        index += 1;
    }
    if (index < families.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void addFamily(ref ContentGraph graph, uint node, ref Materials made) {
    if (made.families.length == MOST_FAMILIES) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the hidden family '%.*s' is one more than the %u a body can sense", cast(int) name.length, name.ptr, MOST_FAMILIES));
    } else {
        made.families.append(Family(graph.nameOf(node), MaterialSet.init));
    }
}

void joinFamily(ref ContentGraph graph, uint node, ref Materials made) {
    foreach (edge; graph.edgesFrom(node)) {
        uint family = graph.edges.ptr[edge].to;
        if (graph.isEdgeKind(edge, "hidden-in") && graph.isKind(family, FAMILY_KIND)) {
            MaybeIndex!uint index = made.familyNamed(graph.nameOf(family));
            if (index.exists) {
                Material material = materialOfNode(graph, node);
                made.families.ptr[index.value].members = made.families.ptr[index.value].members.including(material);
                made.familyOfMaterial.ptr[material.id] = index;
                made.hidden = made.hidden.including(material);
            }
        }
    }
}

void buildMaterials(ref ContentGraph graph, ref Materials made) {
    uint count = graph.countOf(MATERIAL_KIND);
    if (count > MOST_MATERIALS) {
        char[PROBLEM_CAPACITY] buffer;
        graph.report(graph.intern(ENGINE_OWNER), printed(buffer[], "the mods define %u materials, and a voxel holds at most %u", count, MOST_MATERIALS));
    } else {
        foreach (index; 0 .. cast(uint) graph.nodes.length) {
            if (graph.isKind(index, MATERIAL_KIND)) {
                addMaterial(graph, index, made);
            } else if (graph.isKind(index, FAMILY_KIND)) {
                addFamily(graph, index, made);
            }
        }
        foreach (index; 0 .. cast(uint) graph.nodes.length) {
            if (graph.isKind(index, MATERIAL_KIND)) {
                joinFamily(graph, index, made);
            } else if (graph.isKind(index, MAKE_KIND)) {
                addMake(graph, index, made);
            } else if (graph.isKind(index, DYE_KIND)) {
                addDye(graph, index, made);
            }
        }
        foreach (index; 1 .. made.materialCount()) {
            if (!made.hidden.has(Material(cast(ubyte) index))) {
                made.plainSolid = made.plainSolid.including(Material(cast(ubyte) index));
            }
        }
    }
}
