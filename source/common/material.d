module common.material;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.stdio : printed;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, ENGINE_OWNER, PROBLEM_CAPACITY;
import plugins.api.api : MOST_MATERIALS, Material;
import plugins.api.content : ContentRef, Holder;

enum string MATERIAL_KIND = "material";
enum string FAMILY_KIND = "hidden-family";
enum uint MOST_FAMILIES = 8;
enum uint MOST_LETTERS = 4;
enum uint MOST_CLEAR_MATERIALS = 7;
enum char FIRST_LETTER = ' ';
enum char LAST_LETTER = '~';

enum string MATERIAL_SOURCE = "common/material.d";
enum string MATERIAL_DECLARATIONS = `
kind hidden-family {
}

kind material {
    color: color "the color of its faces"
    grain: number 0.. = 0 "how much its color varies from texel to texel"
    see-through: flag "light passes it, and what is behind it is drawn"
    hazy: flag "it is see-through as a mist: part of what is behind it shows through it and the rest takes its color"
    clear: flag "it is see-through as water: light crosses it and is absorbed along the way, and its surface reflects"
    transmits: color light "for a clear material, the share of each colour of light left after crossing one block of it"
    refraction: number 1.. = 1 "for a clear material, its refractive index, which sets how much its surface reflects"
    glows: flag "it is lit by itself"
    fluid: flag "its surface ripples"
    passable: flag "a body goes through it"
    climbable: flag "a body touching it holds on instead of falling, and climbs it with the keys that jump and sink"
    lettering: text = "" "at most four characters, shown on its faces"
    mark: "none" | "thin" | "thick" | "double" | "dotted" | "cored" = "none" "a line on its faces that runs on to the blocks beside it"
    ink: color "the color of its lettering or its mark"
    hidden-in: optional -> hidden-family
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

uint materialCount() {
    return cast(uint) materialNames.length;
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

struct MaterialSet {
    uint[MATERIAL_WORDS] words;
}

struct Family {
    const(char)[] name;
    MaterialSet members;
}

__gshared Array!(const(char)[]) materialNames;
__gshared Array!ByteColor materialColors;
__gshared Array!float grains;
__gshared Array!ulong nameHashes;
__gshared Array!(MaybeIndex!uint) familyOfMaterial;
__gshared Array!Family families;
__gshared MaterialSet seeThrough;
__gshared MaterialSet hazy;
__gshared MaterialSet clear;
__gshared Array!Material clearList;
__gshared Array!(float[3]) blockTransmits;
__gshared Array!float refractions;
__gshared MaterialSet glowing;
__gshared MaterialSet hidden;
__gshared MaterialSet plainSolid;
__gshared MaterialSet fluids;
__gshared MaterialSet passable;
__gshared MaterialSet climbable;
__gshared MaterialSet lettered;
__gshared Array!(const(char)[]) letterings;
__gshared Array!ByteColor inks;
__gshared Array!Mark marks;
__gshared MaterialSet marked;
__gshared MaterialSet meetingMarks;

bool has(MaterialSet set, Material material) {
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

ulong nameHashOf(Material material) {
    return nameHashes.ptr[material.id];
}

MaybeIndex!uint hiddenFamilyOf(Material material) {
    return familyOfMaterial.ptr[material.id];
}

bool isHidden(Material material) {
    return hidden.has(material);
}

bool isSameHiddenFamily(Material material, Material beside) {
    MaybeIndex!uint own = hiddenFamilyOf(material);
    MaybeIndex!uint other = hiddenFamilyOf(beside);
    return own.exists && other.exists && own.value == other.value;
}

bool isSeeThrough(Material material) {
    return material == Material.none || seeThrough.has(material) || hidden.has(material);
}

bool isShownAgainst(Material material, Material beside) {
    return material != Material.none && isSeeThrough(beside) && !(seeThrough.has(material) && material == beside) && !isSameHiddenFamily(material, beside);
}

bool isOccluding(Material material) {
    return material != Material.none && !hidden.has(material);
}

bool isGlowing(Material material) {
    return glowing.has(material);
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

void addMaterial(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    Material material = materialOfNode(graph, node);
    materialNames.append(graph.nameOf(node));
    materialColors.append(ByteColor(channelOf(graph, at, "red"), channelOf(graph, at, "green"), channelOf(graph, at, "blue")));
    grains.append(cast(float) graph.number(at, "grain"));
    nameHashes.append(murmurHash3(cast(const(ubyte)[]) graph.nameOf(node)).first);
    familyOfMaterial.append(MaybeIndex!uint.init);
    seeThrough = seeThrough.withTrait(graph, at, material, "see-through").withTrait(graph, at, material, "hazy").withTrait(graph, at, material, "clear");
    hazy = hazy.withTrait(graph, at, material, "hazy");
    clear = clear.withTrait(graph, at, material, "clear");
    blockTransmits.append(transmitsOf(graph, at));
    refractions.append(cast(float) graph.number(at, "refraction"));
    if (clear.has(material)) {
        addClear(graph, node, material);
    }
    glowing = glowing.withTrait(graph, at, material, "glows");
    fluids = fluids.withTrait(graph, at, material, "fluid");
    passable = passable.withTrait(graph, at, material, "passable");
    climbable = climbable.withTrait(graph, at, material, "climbable");
    addLettering(graph, node, material);
    Mark mark = markNamed(graph.textAt(at, "mark"));
    marks.append(mark);
    if (mark != Mark.none) {
        marked = marked.including(material);
    }
}

float[3] transmitsOf(ref const ContentGraph graph, ContentRef at) {
    if (graph.numberOf(at, "transmits-red").exists) {
        return [cast(float) graph.number(at, "transmits-red"), cast(float) graph.number(at, "transmits-green"), cast(float) graph.number(at, "transmits-blue")];
    } else {
        return [1.0f, 1.0f, 1.0f];
    }
}

void addClear(ref ContentGraph graph, uint node, Material material) {
    if (clearList.length == MOST_CLEAR_MATERIALS) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the clear material '%.*s' is one more than the %u the renderer tells apart", cast(int) name.length, name.ptr, MOST_CLEAR_MATERIALS));
    } else {
        clearList.append(material);
    }
}

uint clearSlotOf(Material material) {
    uint index = 0;
    while (index < clearList.length && clearList.ptr[index] != material) {
        index += 1;
    }
    if (index < clearList.length) {
        return index + 1;
    } else {
        return 0;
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

bool isMarkJoined(Material material, Material beside) {
    return material == beside || meetingMarks.has(beside);
}

bool isLettering(const(char)[] text) {
    size_t index = 0;
    while (index < text.length && text[index] >= FIRST_LETTER && text[index] <= LAST_LETTER) {
        index += 1;
    }
    return index == text.length && text.length <= MOST_LETTERS;
}

void addLettering(ref ContentGraph graph, uint node, Material material) {
    ContentRef at = ContentRef(node, Holder.node);
    const(char)[] text = graph.textAt(at, "lettering");
    inks.append(ByteColor(channelOf(graph, at, "ink-red"), channelOf(graph, at, "ink-green"), channelOf(graph, at, "ink-blue")));
    if (isLettering(text)) {
        letterings.append(text);
        if (text.length > 0) {
            lettered = lettered.including(material);
        }
    } else {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        letterings.append(null);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the lettering of '%.*s' is longer than %u characters or is not printable ASCII", cast(int) name.length, name.ptr, MOST_LETTERS));
    }
}

MaybeIndex!uint familyNamed(const(char)[] name) {
    uint index = 0;
    while (index < families.length && families.ptr[index].name != name) {
        index += 1;
    }
    if (index < families.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void addFamily(ref ContentGraph graph, uint node) {
    if (families.length == MOST_FAMILIES) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the hidden family '%.*s' is one more than the %u a body can sense", cast(int) name.length, name.ptr, MOST_FAMILIES));
    } else {
        families.append(Family(graph.nameOf(node), MaterialSet.init));
    }
}

void joinFamily(ref ContentGraph graph, uint node) {
    foreach (edge; graph.edgesFrom(node)) {
        uint family = graph.edges.ptr[edge].to;
        if (graph.isEdgeKind(edge, "hidden-in") && graph.isKind(family, FAMILY_KIND)) {
            MaybeIndex!uint index = familyNamed(graph.nameOf(family));
            if (index.exists) {
                Material material = materialOfNode(graph, node);
                families.ptr[index.value].members = families.ptr[index.value].members.including(material);
                familyOfMaterial.ptr[material.id] = index;
                hidden = hidden.including(material);
            }
        }
    }
}

void buildMaterials(ref ContentGraph graph) {
    uint count = graph.countOf(MATERIAL_KIND);
    if (count > MOST_MATERIALS) {
        char[PROBLEM_CAPACITY] buffer;
        graph.report(graph.intern(ENGINE_OWNER), printed(buffer[], "the mods define %u materials, and a voxel holds at most %u", count, MOST_MATERIALS));
    } else {
        foreach (index; 0 .. cast(uint) graph.nodes.length) {
            if (graph.isKind(index, MATERIAL_KIND)) {
                addMaterial(graph, index);
            } else if (graph.isKind(index, FAMILY_KIND)) {
                addFamily(graph, index);
            }
        }
        foreach (index; 0 .. cast(uint) graph.nodes.length) {
            if (graph.isKind(index, MATERIAL_KIND)) {
                joinFamily(graph, index);
            }
        }
        foreach (index; 1 .. materialCount()) {
            if (!hidden.has(Material(cast(ubyte) index))) {
                plainSolid = plainSolid.including(Material(cast(ubyte) index));
            }
        }
    }
}
