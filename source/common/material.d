module common.material;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.stdio : printed;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, ENGINE_OWNER, PROBLEM_CAPACITY;
import contract.content : ContentRef, Holder;
import contract.material : MOST_MATERIALS, Material;

enum string MATERIAL_KIND = "material";
enum string FAMILY_KIND = "hidden-family";
enum uint MOST_FAMILIES = 8;
enum uint MOST_LETTERS = 4;
enum uint MOST_CLEAR_MATERIALS = 7;
enum uint NOT_CLEAR = 0;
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
    Array!ulong nameHashes;
    Array!(MaybeIndex!uint) familyOfMaterial;
    Array!Family families;
    MaterialSet seeThrough;
    MaterialSet hazy;
    MaterialSet clear;
    Array!Material clearList;
    Array!(float[3]) blockTransmits;
    Array!float refractions;
    MaterialSet glowing;
    MaterialSet hidden;
    MaterialSet plainSolid;
    MaterialSet fluids;
    MaterialSet passable;
    MaterialSet climbable;
    MaterialSet lettered;
    Array!(const(char)[]) letterings;
    Array!ByteColor inks;
    Array!Mark marks;
    MaterialSet marked;
    MaterialSet meetingMarks;
}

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

bool isSeeThrough(ref const Materials materials, Material material) {
    return material == Material.none || materials.seeThrough.has(material) || materials.hidden.has(material);
}

bool isShownAgainst(ref const Materials materials, Material material, Material beside) {
    return material != Material.none && materials.isSeeThrough(beside) && !(materials.seeThrough.has(material) && material == beside) && !materials.isSameHiddenFamily(material, beside);
}

bool isOccluding(ref const Materials materials, Material material) {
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
    made.nameHashes.append(murmurHash3(cast(const(ubyte)[]) graph.nameOf(node)).first);
    made.familyOfMaterial.append(MaybeIndex!uint.init);
    made.seeThrough = made.seeThrough.withTrait(graph, at, material, "see-through").withTrait(graph, at, material, "hazy").withTrait(graph, at, material, "clear");
    made.hazy = made.hazy.withTrait(graph, at, material, "hazy");
    made.clear = made.clear.withTrait(graph, at, material, "clear");
    made.blockTransmits.append(transmitsOf(graph, at));
    made.refractions.append(cast(float) graph.number(at, "refraction"));
    if (made.clear.has(material)) {
        addClear(graph, node, material, made);
    }
    made.glowing = made.glowing.withTrait(graph, at, material, "glows");
    made.fluids = made.fluids.withTrait(graph, at, material, "fluid");
    made.passable = made.passable.withTrait(graph, at, material, "passable");
    made.climbable = made.climbable.withTrait(graph, at, material, "climbable");
    addLettering(graph, node, material, made);
    Mark mark = markNamed(graph.textAt(at, "mark"));
    made.marks.append(mark);
    if (mark != Mark.none) {
        made.marked = made.marked.including(material);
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

bool isLettering(const(char)[] text) {
    size_t index = 0;
    while (index < text.length && text[index] >= FIRST_LETTER && text[index] <= LAST_LETTER) {
        index += 1;
    }
    return index == text.length && text.length <= MOST_LETTERS;
}

void addLettering(ref ContentGraph graph, uint node, Material material, ref Materials made) {
    ContentRef at = ContentRef(node, Holder.node);
    const(char)[] text = graph.textAt(at, "lettering");
    made.inks.append(ByteColor(channelOf(graph, at, "ink-red"), channelOf(graph, at, "ink-green"), channelOf(graph, at, "ink-blue")));
    if (isLettering(text)) {
        made.letterings.append(text);
        if (text.length > 0) {
            made.lettered = made.lettered.including(material);
        }
    } else {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        made.letterings.append(null);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the lettering of '%.*s' is longer than %u characters or is not printable ASCII", cast(int) name.length, name.ptr, MOST_LETTERS));
    }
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
            }
        }
        foreach (index; 1 .. made.materialCount()) {
            if (!made.hidden.has(Material(cast(ubyte) index))) {
                made.plainSolid = made.plainSolid.including(Material(cast(ubyte) index));
            }
        }
    }
}
