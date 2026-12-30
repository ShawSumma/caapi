module common.material;

import base.array : Array;
import base.flags : Flags;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import common.color : linearToSrgb, srgbToLinear;
import common.finish : DYE_SLOTS, Finish, MAKE_SLOTS, UNDYED, USUAL_MAKE;

enum uint MOST_MATERIALS = ubyte.max + 1;
enum float CHANNEL_MOST = 255;
enum uint MOST_FAMILIES = 8;
enum uint MOST_CLEAR_MATERIALS = 7;
enum uint NOT_CLEAR = 0;
enum uint BITS_PER_WORD = 32;
enum uint MATERIAL_WORDS = MOST_MATERIALS / BITS_PER_WORD;

struct Material {
    ubyte id;

    enum Material none = Material(0);
}

struct Surface {
    Material cover;
    Material soil;
}

struct ByteColor {
    ubyte red;
    ubyte green;
    ubyte blue;

    static ByteColor hex(uint digits) {
        return ByteColor(cast(ubyte)(digits >> 16), cast(ubyte)(digits >> 8), cast(ubyte) digits);
    }

    float[3] shares() const {
        return [red / CHANNEL_MOST, green / CHANNEL_MOST, blue / CHANNEL_MOST];
    }
}

enum Mark : ubyte {
    none,
    thin,
    thick,
    double_,
    dotted,
    cored,
}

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

enum uint NOISE_PATTERN_BITS = 3;
enum uint NOISE_WEIGHT_BITS = 6;
enum uint NOISE_WEIGHT_STEPS = 16;
enum uint NOISE_WEIGHTS = 4;
static assert(Pattern.max < 1 << NOISE_PATTERN_BITS);
static assert(NOISE_PATTERN_BITS + NOISE_WEIGHTS * NOISE_WEIGHT_BITS <= BITS_PER_WORD);

struct Noise {
    Pattern pattern;
    float[NOISE_WEIGHTS] weights = 1;

    uint packed() const {
        uint made = pattern;
        foreach (index, weight; weights) {
            made |= cast(uint)(weight * NOISE_WEIGHT_STEPS + 0.5) << (NOISE_PATTERN_BITS + index * NOISE_WEIGHT_BITS);
        }
        return made;
    }
}

enum Trait : ubyte {
    seeThrough,
    hazy,
    leafy,
    clear,
    glows,
    faceted,
    fluid,
    passable,
    climbable,
    writable,
    hung,
    takesMake,
    takesDye,
}

struct Substance {
    string title;
    ByteColor color;
    float grain = 0;
    Noise noise;
    Flags!Trait traits;
    float[3] transmits = 1;
    float refraction = 1;
    Mark mark;
    string lettering;
    ByteColor ink;
    MaybeIndex!uint hiddenIn;
}

struct MaterialSet {
    uint[MATERIAL_WORDS] words;

    static MaterialSet of(const(Material)[] members...) {
        MaterialSet made;
        foreach (member; members) {
            made = made.including(member);
        }
        return made;
    }
}

struct Family {
    string title;
    MaterialSet members;
}

struct Tint {
    string title;
    float[3] light = 1;
}

struct Materials {
    Array!string titles;
    Array!ByteColor colors;
    Array!float grains;
    Array!uint noises;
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
    Array!string letterings;
    MaterialSet lettered;
    MaterialSet writable;
    MaterialSet hung;
    MaterialSet takesMake;
    MaterialSet takesDye;
    Array!Finish laid;
    ubyte[MOST_MATERIALS] makeOf;
    Array!Tint makes;
    Array!Tint dyes;

    static Materials make() {
        Materials made;
        made.add(Substance("air"));
        return made;
    }

    uint addFamily(string title) {
        assert(families.length < MOST_FAMILIES);
        families.append(Family(title));
        return cast(uint) families.length - 1;
    }

    Material add(Substance given) {
        assert(titles.length < MOST_MATERIALS);
        Material material = Material(cast(ubyte) titles.length);
        titles.append(given.title);
        colors.append(given.color);
        grains.append(given.grain);
        noises.append(given.noise.packed());
        familyOfMaterial.append(given.hiddenIn);
        blockTransmits.append(given.transmits);
        refractions.append(given.refraction);
        inks.append(given.ink);
        marks.append(given.mark);
        letterings.append(given.lettering);
        laid.append(Finish.init);
        addTraits(material, given.traits);
        if (given.noise.pattern == Pattern.barked) {
            barked = barked.including(material);
        }
        if (given.mark != Mark.none) {
            marked = marked.including(material);
        }
        if (given.lettering.length > 0) {
            lettered = lettered.including(material);
        }
        if (given.hiddenIn.exists) {
            Family* family = &families.ptr[given.hiddenIn.value];
            family.members = family.members.including(material);
            hidden = hidden.including(material);
        } else if (material != Material.none) {
            plainSolid = plainSolid.including(material);
        }
        return material;
    }

    void addTraits(Material material, Flags!Trait traits) {
        seeThrough = seeThrough.includingIf(material, traits.has(Trait.seeThrough) || traits.has(Trait.hazy) || traits.has(Trait.leafy) || traits.has(Trait.clear));
        hazy = hazy.includingIf(material, traits.has(Trait.hazy));
        leafy = leafy.includingIf(material, traits.has(Trait.leafy));
        glowing = glowing.includingIf(material, traits.has(Trait.glows));
        faceted = faceted.includingIf(material, traits.has(Trait.faceted));
        fluids = fluids.includingIf(material, traits.has(Trait.fluid));
        passable = passable.includingIf(material, traits.has(Trait.passable));
        climbable = climbable.includingIf(material, traits.has(Trait.climbable));
        writable = writable.includingIf(material, traits.has(Trait.writable));
        lettered = lettered.includingIf(material, traits.has(Trait.writable));
        hung = hung.includingIf(material, traits.has(Trait.hung));
        takesMake = takesMake.includingIf(material, traits.has(Trait.takesMake));
        takesDye = takesDye.includingIf(material, traits.has(Trait.takesDye));
        if (traits.has(Trait.clear)) {
            assert(clearList.length < MOST_CLEAR_MATERIALS);
            clear = clear.including(material);
            clearList.append(material);
        }
    }

    ubyte addMake(string title, ByteColor shown, Material against, const(Material)[] sources...) {
        assert(makes.length + 1 < MAKE_SLOTS);
        float[3] tint = linearOf(shown);
        float[3] usual = linearOf(colors.ptr[against.id]);
        foreach (channel; 0 .. tint.length) {
            tint[channel] /= usual[channel];
        }
        makes.append(Tint(title, tint));
        ubyte make = cast(ubyte) makes.length;
        foreach (source; sources) {
            makeOf[source.id] = make;
        }
        return make;
    }

    ubyte addDye(string title, ByteColor reflects) {
        assert(dyes.length + 1 < DYE_SLOTS);
        dyes.append(Tint(title, reflects.shares()));
        return cast(ubyte) dyes.length;
    }

    void release() {
        static foreach (index; 0 .. Materials.tupleof.length) {
            static if (__traits(compiles, this.tupleof[index].release())) {
                this.tupleof[index].release();
            }
        }
    }
}

uint materialCount(ref const Materials materials) {
    return cast(uint) materials.titles.length;
}

pragma(inline, true) bool has(MaterialSet set, Material material) {
    return (set.words[material.id / BITS_PER_WORD] & (1u << (material.id % BITS_PER_WORD))) != 0;
}

MaterialSet including(MaterialSet set, Material material) {
    MaterialSet made = set;
    made.words[material.id / BITS_PER_WORD] |= 1u << (material.id % BITS_PER_WORD);
    return made;
}

MaterialSet includingIf(MaterialSet set, Material material, bool isWanted) {
    if (isWanted) {
        return set.including(material);
    } else {
        return set;
    }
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

MaterialSet without(MaterialSet set, MaterialSet other) {
    MaterialSet made = set;
    foreach (index; 0 .. MATERIAL_WORDS) {
        made.words[index] &= ~other.words[index];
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

float[3] linearOf(ByteColor color) {
    return [srgbToLinear(color.red / CHANNEL_MOST), srgbToLinear(color.green / CHANNEL_MOST), srgbToLinear(color.blue / CHANNEL_MOST)];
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

bool isMarkJoined(ref const Materials materials, Material material, Material beside) {
    return material == beside || materials.meetingMarks.has(beside);
}
