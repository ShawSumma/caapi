module common.material;

import base.array : Array;
import base.flags : Flags;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.own : Own;
import common.color : BEYOND_CHANNELS, Beyond, SEEN_CHANNELS, Seen, Spectrum, grayOf, lightAround, linearToSrgb, spectrumOf, srgbToLinear;
import common.finish : Finish, UNDYED, USUAL_MAKE;

enum uint MATERIAL_NUMBERS = ushort.max + 1;enum float CHANNEL_MOST = 255;
enum uint BITS_PER_WORD = 32;

struct Material {
    ushort id;

    enum Material none = Material.init;
}

Material materialAt(size_t index) {
    assert(index < MATERIAL_NUMBERS);
    return Material(cast(ushort) index);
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
    takesMake,
    takesDye,
}

struct Substance {
    string title;
    ByteColor color;
    float grain = 0;
    Noise noise;
    Maybe!Beyond beyond;
    Flags!Trait traits;
    float[3] transmits = 1;
    float refraction = 1;
    Mark mark;
    string lettering;
    ByteColor ink;
    MaybeIndex!uint hiddenIn;
}

struct MaterialSet {
    Own!uint words;

    static MaterialSet of(const(Material)[] members...) {
        MaterialSet made;
        foreach (member; members) {
            made.include(member);
        }
        return made;
    }

    void include(Material material) {
        words.reach(material.id / BITS_PER_WORD) |= 1u << (material.id % BITS_PER_WORD);
    }
}

struct Family {
    string title;
    MaterialSet members;
}

struct Tint {
    string title;
    Spectrum light = 1;
}

Beyond beyondGray(ref const Substance given) {
    Beyond made = 0;
    if (given.beyond.exists) {
        foreach (channel; 0 .. BEYOND_CHANNELS) {
            made[channel] = given.beyond.value[channel] - grayOf(linearOf(given.color));
        }
    }
    return made;
}

struct Materials {
    Array!string titles;
    Array!ByteColor colors;
    Array!Beyond beyonds;
    Array!float grains;
    Array!uint noises;
    Array!(MaybeIndex!uint) familyOfMaterial;
    Array!Family families;
    MaterialSet seeThrough;
    MaterialSet hazy;
    MaterialSet leafy;
    MaterialSet clear;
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
    MaterialSet takesMake;
    MaterialSet takesDye;
    Array!Finish laid;
    Array!ubyte makeOf;
    Array!Tint makes;
    Array!ubyte dyeOf;
    Array!float dyePlaces;

    static Materials make() {
        Materials made;
        made.add(Substance("air"));
        return made;
    }

    uint addFamily(string title) {
        families.append(Family(title));
        return cast(uint) families.length - 1;
    }

    Material add(Substance given) {
        Material material = materialAt(titles.length);
        titles.append(given.title);
        colors.append(given.color);
        beyonds.append(beyondGray(given));
        grains.append(given.grain);
        noises.append(given.noise.packed());
        familyOfMaterial.append(given.hiddenIn);
        blockTransmits.append(given.transmits);
        refractions.append(given.refraction);
        inks.append(given.ink);
        marks.append(given.mark);
        letterings.append(given.lettering);
        laid.append(Finish.init);
        makeOf.append(USUAL_MAKE);
        dyeOf.append(UNDYED);
        addTraits(material, given.traits);
        if (given.noise.pattern == Pattern.barked) {
            barked.include(material);
        }
        if (given.mark != Mark.none) {
            marked.include(material);
        }
        if (given.lettering.length > 0) {
            lettered.include(material);
        }
        if (given.hiddenIn.exists) {
            families.ptr[given.hiddenIn.value].members.include(material);
            hidden.include(material);
        } else if (material != Material.none) {
            plainSolid.include(material);
        }
        return material;
    }

    void addTraits(Material material, Flags!Trait traits) {
        seeThrough.includeIf(material, traits.has(Trait.seeThrough) || traits.has(Trait.hazy) || traits.has(Trait.leafy) || traits.has(Trait.clear));
        hazy.includeIf(material, traits.has(Trait.hazy));
        leafy.includeIf(material, traits.has(Trait.leafy));
        clear.includeIf(material, traits.has(Trait.clear));
        glowing.includeIf(material, traits.has(Trait.glows));
        faceted.includeIf(material, traits.has(Trait.faceted));
        fluids.includeIf(material, traits.has(Trait.fluid));
        passable.includeIf(material, traits.has(Trait.passable));
        climbable.includeIf(material, traits.has(Trait.climbable));
        writable.includeIf(material, traits.has(Trait.writable));
        lettered.includeIf(material, traits.has(Trait.writable));
        takesMake.includeIf(material, traits.has(Trait.takesMake));
        takesDye.includeIf(material, traits.has(Trait.takesDye));
    }

    ubyte addMake(string title, ByteColor shown, Material against, const(Material)[] sources...) {
        assert(makes.length < ubyte.max);
        Seen tint = linearOf(shown);
        Seen usual = linearOf(colors.ptr[against.id]);
        foreach (channel; 0 .. SEEN_CHANNELS) {
            tint[channel] /= usual[channel];
        }
        makes.append(Tint(title, spectrumOf(tint)));
        ubyte make = cast(ubyte) makes.length;
        foreach (source; sources) {
            makeOf.ptr[source.id] = make;
        }
        return make;
    }

    void addDye(float place, Material source) {
        size_t index = 0;
        while (index < dyePlaces.length && dyePlaces.ptr[index] != place) {
            index += 1;
        }
        if (index == dyePlaces.length) {
            assert(dyePlaces.length < ubyte.max);
            dyePlaces.append(place);
        }
        dyeOf.ptr[source.id] = cast(ubyte)(index + 1);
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

pragma(inline, true) bool has()(auto ref const MaterialSet set, Material material) {
    return (set.words.at(material.id / BITS_PER_WORD) & (1u << (material.id % BITS_PER_WORD))) != 0;
}

MaterialSet including()(auto ref const MaterialSet set, Material material) {
    MaterialSet made = set;
    made.include(material);
    return made;
}

void includeIf(ref MaterialSet set, Material material, bool isWanted) {
    if (isWanted) {
        set.include(material);
    }
}

MaterialSet combined(alias mix)(ref const MaterialSet set, ref const MaterialSet other) {
    MaterialSet made = MaterialSet(Own!uint.sized(higherOf(set.words.count, other.words.count)));
    foreach (index; 0 .. made.words.count) {
        made.words.reach(index) = mix(set.words.at(index), other.words.at(index));
    }
    return made;
}

uint eitherOf(uint own, uint other) {
    return own | other;
}

uint bothOf(uint own, uint other) {
    return own & other;
}

uint onlyFirstOf(uint own, uint other) {
    return own & ~other;
}

MaterialSet joined()(auto ref const MaterialSet set, auto ref const MaterialSet other) {
    return combined!eitherOf(set, other);
}

MaterialSet within()(auto ref const MaterialSet set, auto ref const MaterialSet other) {
    return combined!bothOf(set, other);
}

MaterialSet without()(auto ref const MaterialSet set, auto ref const MaterialSet other) {
    return combined!onlyFirstOf(set, other);
}

bool isEmpty()(auto ref const MaterialSet set) {
    uint index = 0;
    while (index < set.words.count && set.words.at(index) == 0) {
        index += 1;
    }
    return index == set.words.count;
}

bool isFinishable(ref const Materials materials, Material material) {
    return materials.takesMake.has(material) || materials.takesDye.has(material);
}

bool isDyed(ref const Materials materials, Finish finish) {
    return finish.dye != UNDYED && finish.dye <= materials.dyePlaces.length;
}

Spectrum tintOf(ref const Materials materials, Finish finish) {
    Spectrum made = 1;
    if (finish.make != USUAL_MAKE && finish.make <= materials.makes.length) {
        made = materials.makes.ptr[finish.make - 1].light;
    }
    if (materials.isDyed(finish)) {
        Spectrum dye = lightAround(materials.dyePlaces.ptr[finish.dye - 1]);
        foreach (channel, ref light; made) {
            light *= dye[channel];
        }
    }
    return made;
}

ByteColor tinted(ref const Materials materials, ByteColor color, Finish finish) {
    Spectrum tint = materials.tintOf(finish);
    return ByteColor(tintedChannel(color.red, tint[0]), tintedChannel(color.green, tint[1]), tintedChannel(color.blue, tint[2]));
}

ubyte tintedChannel(ubyte channel, float tint) {
    return cast(ubyte)(lowerOf(linearToSrgb(srgbToLinear(channel / CHANNEL_MOST) * tint), 1.0f) * CHANNEL_MOST + 0.5f);
}

float[3] linearOf(ByteColor color) {
    return [srgbToLinear(color.red / CHANNEL_MOST), srgbToLinear(color.green / CHANNEL_MOST), srgbToLinear(color.blue / CHANNEL_MOST)];
}

ByteColor encodedOf(float[3] light) {
    ubyte[3] made;
    foreach (channel; 0 .. made.length) {
        made[channel] = cast(ubyte)(lowerOf(linearToSrgb(light[channel]), 1.0f) * CHANNEL_MOST + 0.5f);
    }
    return ByteColor(made[0], made[1], made[2]);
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

Material liquidOf(ref const Materials materials, Material material) {
    if (materials.clear.has(material)) {
        return material;
    } else {
        return Material.none;
    }
}

bool isMarkJoined(ref const Materials materials, Material material, Material beside) {
    return material == beside || materials.meetingMarks.has(beside);
}
