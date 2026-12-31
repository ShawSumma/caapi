module common.worldgen.palette;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.own : Own;
import common.look : Look;
import common.material : Material, MaterialSet, Materials, has, materialCount;
import common.worldgen.greattree : GreatTree;

enum uint ROCK_BANDS = 4;
enum uint WETNESS_CLASSES = 3;
enum uint WARMTH_CLASSES = 2;
enum ulong CHOICE_SHIFT = 8;

struct Bounds {
    float low = -float.infinity;
    float high = float.infinity;

    static Bounds above(float low) {
        return Bounds(low);
    }

    static Bounds below(float high) {
        return Bounds(-float.infinity, high);
    }
}

bool holds(Bounds bounds, float value) {
    return value > bounds.low && value < bounds.high;
}

struct ClimeRule {
    Material material;
    Bounds relief;
    Bounds warmth;
    Bounds wetness;

    bool admits(float warmthHere, float wetnessHere, float reliefHere) const {
        return warmth.holds(warmthHere) && wetness.holds(wetnessHere) && relief.holds(reliefHere);
    }
}

enum Draw : ubyte {
    always,
    roll,
    choice,
}

struct TreePick {
    uint tree;
    uint weight = 1;
}

struct TreeRule {
    Bounds relief;
    Bounds warmth;
    Bounds wetness;
    Draw draw;
    uint oneIn;
    uint firstPick;
    uint pickCount;

    bool admits(float warmthHere, float wetnessHere, float reliefHere, ulong roll) const {
        return warmth.holds(warmthHere) && wetness.holds(wetnessHere) && relief.holds(reliefHere) && isDrawn(roll);
    }

    bool isDrawn(ulong roll) const {
        final switch (draw) {
            case Draw.always:
                return true;
            case Draw.roll:
                return roll % oneIn == 0;
            case Draw.choice:
                return (roll >> CHOICE_SHIFT) % oneIn == 0;
        }
    }
}

enum Part : ubyte {
    none,
    wood,
    leaves,
    heart,
}

struct Form {
    Part function(int trunk, int level, int across, int along) shape;
    int above;
}

struct Tree {
    Form form;
    ubyte minTrunk;
    ubyte trunkChoices = 1;
    ubyte reach = 1;
    Material wood;
    Material leaves;
    Material heart;
    MaterialSet ground;
}

enum Drift : ubyte {
    broad,
    local,
    heat,
    wetness,
    strata,
    ruggedness,
    shield,
}

enum uint DRIFT_COUNT = Drift.max + 1;

struct Shape {
    float[DRIFT_COUNT] keep = 0;
    float[DRIFT_COUNT] spread = 0;
    float ruggedThreshold = 0;
    float mountainHeight = 0;
    float valleyDepth = 0;
    float plainLimit = 0;
    float plainHills = 0;
    float swellRuggedThreshold = 0;
    float swellMountainHeight = 0;
    float lapseRate = 0;
    float coverDepth = 0;
    float coverRoughness = 0;
    float groundRoughness = 0;
    float roughnessSpacing = 1;
    float soilDepth = 0;
    float waterLevel = 0;
    float warmthClassLimit = 0;
    float[ROCK_BANDS - 1] rockBandDepths = 0;
    float[WETNESS_CLASSES - 1] wetnessClassLimits = 0;
    float baseTreeDensity = 0;
    float wetnessPerTreeDensity = 1;
    float leastTreeDensity = 0;
    float mostTreeDensity = 0;
    float plantDensity = 0;
    float veinOdds = 0;
    float veinFill = 0;
    int veinRadius;
}

enum float RAMP_SHOULDER = 0.25f;
enum float USUAL_RISER = 0.25f;

struct GrownRule {
    uint tree;
    uint weight = 1;
    Bounds wetness;
    Bounds relief;

    bool admits(float wetnessHere, float reliefHere) const {
        return wetness.holds(wetnessHere) && relief.holds(reliefHere);
    }
}

struct Step {
    float at = 0;
    float gives = 0;
}

struct GroundDress {
    Material cover;
    Material soil;
    Material sea;
    float seaLevel = 0;
    Own!Step steps;
    Own!ClimeRule covers;
    Own!GrownRule grows;
    uint grownTries;
    float canopy = 0;
    float spread = 0;
    Own!ClimeRule plants;
    float plantDensity = 0;
    float terrace = 0;
    float riser = USUAL_RISER;
    Ramps ramps;
    LandFrom from;

    void shape(const(Step)[] given...) {
        steps = Own!Step.of(given);
    }

    void lay(const(ClimeRule)[] given...) {
        covers = Own!ClimeRule.of(given);
    }

    void grow(uint tries, const(GrownRule)[] given...) {
        grownTries = tries;
        grows = Own!GrownRule.of(given);
    }

    void sow(float density, const(ClimeRule)[] given...) {
        plantDensity = density;
        plants = Own!ClimeRule.of(given);
    }

    float lowestEver() const {
        return shapedAt(-float.infinity, 0);
    }

    float highestEver() const {
        return higherOf(shapedAt(float.infinity, 0), mapped(float.infinity));
    }

    float terraced(float height) const {
        if (!(terrace > 0)) {
            return height;
        } else {
            float level = floorf(height / terrace);
            float within = height / terrace - level;
            return terrace * (level + easedRise((within - (1 - riser)) / riser));
        }
    }

    float rampedAt(float relief, float share) const {
        float smooth = mapped(relief);
        float stepped = terraced(smooth);
        return stepped + (smooth - stepped) * share;
    }

    float shapedAt(float relief, float strata) const {
        return rampedAt(relief, ramps.at(strata));
    }

    float lowestAt(float relief, float strataLow, float strataHigh) const {
        Interval shares = ramps.span(strataLow, strataHigh);
        return lowerOf(rampedAt(relief, shares.low), rampedAt(relief, shares.high));
    }

    float highestAt(float relief, float strataLow, float strataHigh) const {
        Interval shares = ramps.span(strataLow, strataHigh);
        return higherOf(rampedAt(relief, shares.low), rampedAt(relief, shares.high));
    }

    Material plantAt(float warmth, float wetness, float relief) const {
        const(ClimeRule)[] rules = plants.slice();
        size_t index = 0;
        while (index < rules.length && !rules[index].admits(warmth, wetness, relief)) {
            index += 1;
        }
        if (index < rules.length) {
            return rules[index].material;
        } else {
            return Material.none;
        }
    }

    MaybeIndex!uint grownAt(float wetness, float relief, ulong roll) const {
        const(GrownRule)[] rules = grows.slice();
        uint total = 0;
        foreach (ref rule; rules) {
            if (rule.admits(wetness, relief)) {
                total += rule.weight;
            }
        }
        if (total == 0) {
            return MaybeIndex!uint.init;
        } else {
            uint left = cast(uint)(roll % total);
            uint index = 0;
            while (!(rules[index].admits(wetness, relief) && left < rules[index].weight)) {
                if (rules[index].admits(wetness, relief)) {
                    left -= rules[index].weight;
                }
                index += 1;
            }
            return MaybeIndex!uint.of(rules[index].tree);
        }
    }

    float mapped(float relief) const {
        const(Step)[] given = steps.slice();
        if (given.length == 0) {
            return relief;
        } else if (!(relief > given[0].at)) {
            return given[0].gives;
        } else {
            size_t next = 1;
            while (next < given.length && relief > given[next].at) {
                next += 1;
            }
            if (next == given.length) {
                return given[$ - 1].gives;
            } else {
                float share = (relief - given[next - 1].at) / (given[next].at - given[next - 1].at);
                return given[next - 1].gives + (given[next].gives - given[next - 1].gives) * share;
            }
        }
    }

    Material coverAt(float warmth, float wetness, float relief) const {
        const(ClimeRule)[] rules = covers.slice();
        size_t index = 0;
        while (index < rules.length && !rules[index].admits(warmth, wetness, relief)) {
            index += 1;
        }
        if (index < rules.length) {
            return rules[index].material;
        } else {
            return cover;
        }
    }
}

float canopyOver(ref const Palette palette, MaybeIndex!uint dress) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].canopy;
    } else {
        return 0;
    }
}

float seaLevelBy(ref const Palette palette, MaybeIndex!uint dress) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].seaLevel;
    } else {
        return palette.shape.waterLevel;
    }
}

float shapedBy(ref const Palette palette, MaybeIndex!uint dress, float relief, float strata) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].shapedAt(relief, strata);
    } else {
        return relief;
    }
}

float lowestBy(ref const Palette palette, MaybeIndex!uint dress, float relief, float strataLow, float strataHigh) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].lowestAt(relief, strataLow, strataHigh);
    } else {
        return relief;
    }
}

float highestBy(ref const Palette palette, MaybeIndex!uint dress, float relief, float strataLow, float strataHigh) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].highestAt(relief, strataLow, strataHigh);
    } else {
        return relief;
    }
}

float easedRise(float share) {
    float clampedShare = clampedUnit(share);
    return clampedShare * clampedShare * (3 - 2 * clampedShare);
}

float clampedUnit(float value) {
    if (!(value > 0)) {
        return 0;
    } else if (value > 1) {
        return 1;
    } else {
        return value;
    }
}

struct Interval {
    float low = 0;
    float high = 0;

    Interval including(float value) const {
        Interval made = this;
        if (value < made.low) {
            made.low = value;
        }
        if (value > made.high) {
            made.high = value;
        }
        return made;
    }
}

enum LandFrom : ubyte {
    place,
    foot,
}

bool isFooted(ref const Palette palette, MaybeIndex!uint dress) {
    return dress.exists && palette.dresses.ptr[dress.value].from == LandFrom.foot;
}

struct Ramps {
    float spacing = 1;
    float share = 0;

    float profile(float phase) const {
        if (!(phase < share)) {
            return 0;
        } else {
            float edge = phase;
            if (share - phase < edge) {
                edge = share - phase;
            }
            return clampedUnit(edge / (share * RAMP_SHOULDER));
        }
    }

    float at(float strata) const {
        if (!(share > 0)) {
            return 0;
        } else {
            float turns = strata / spacing;
            return profile(turns - floorf(turns));
        }
    }

    Interval span(float strataLow, float strataHigh) const {
        if (!(share > 0)) {
            return Interval(0, 0);
        } else if (!(strataHigh - strataLow < spacing)) {
            return Interval(0, 1);
        } else {
            float first = at(strataLow);
            Interval found = Interval(first, first).including(at(strataHigh));
            immutable float[4] breaks = [0, RAMP_SHOULDER, 1 - RAMP_SHOULDER, 1];
            float period = floorf(strataLow / spacing);
            foreach (turn; 0 .. 2) {
                foreach (mark; breaks) {
                    float strata = (period + turn + share * mark) * spacing;
                    if (strata > strataLow && strata < strataHigh) {
                        found = found.including(at(strata));
                    }
                }
            }
            return found;
        }
    }
}

struct Palette {
    Array!GroundDress dresses;
    Array!GreatTree greatTrees;
    Array!ClimeRule cover;
    Array!ClimeRule soil;
    Array!ClimeRule fluids;
    Array!ClimeRule plants;
    Array!TreeRule treeRules;
    Array!uint picks;
    Array!Tree trees;
    Array!MaterialSet plantGrounds;
    Own!Material ores;
    Material[WARMTH_CLASSES][WETNESS_CLASSES][ROCK_BANDS] rocks;
    Material flatFill;
    Material standIn;
    Look sky;
    Shape shape;

    uint addTree(Tree tree) {
        trees.append(tree);
        return cast(uint) trees.length - 1;
    }

    void addTreeRule(TreeRule rule, const(TreePick)[] given...) {
        TreeRule made = rule;
        made.firstPick = cast(uint) picks.length;
        foreach (pick; given) {
            foreach (_; 0 .. pick.weight) {
                picks.append(pick.tree);
            }
        }
        made.pickCount = cast(uint) picks.length - made.firstPick;
        treeRules.append(made);
    }

    uint addGreatTree(GreatTree tree) {
        greatTrees.append(tree);
        return cast(uint) greatTrees.length - 1;
    }

    MaybeIndex!uint addDress(GroundDress dress) {
        assert(isClimbing(dress));
        assert(!(dress.terrace > 0) || dress.riser > 0);
        assert(dress.from == LandFrom.place || (dress.grownTries == 0 && dress.steps.count > 0));
        GroundDress made = dress;
        if (made.grownTries > 0) {
            foreach (ref rule; made.grows.slice()) {
                made.canopy = higherOf(made.canopy, cast(float) greatTrees.ptr[rule.tree].reach());
                made.spread = higherOf(made.spread, cast(float) greatTrees.ptr[rule.tree].spread());
            }
        }
        dresses.append(made);
        return MaybeIndex!uint.of(cast(uint) dresses.length - 1);
    }

    void addVeins(Material ore, const(Material)[] rocksHolding...) {
        foreach (rock; rocksHolding) {
            ores.reach(rock.id) = ore;
        }
    }

    void rootPlant(Material plant, MaterialSet ground) {
        if (plant.id >= plantGrounds.length) {
            plantGrounds.resize(plant.id + 1);
        }
        plantGrounds.ptr[plant.id] = ground;
    }

    void release() {
        dresses.release();
        greatTrees.release();
        cover.release();
        soil.release();
        fluids.release();
        plants.release();
        treeRules.release();
        picks.release();
        trees.release();
        plantGrounds.release();
    }
}

bool isClimbing(ref const GroundDress dress) {
    const(Step)[] steps = dress.steps.slice();
    size_t index = 1;
    while (index < steps.length && steps[index].at > steps[index - 1].at && !(steps[index].gives < steps[index - 1].gives)) {
        index += 1;
    }
    return index >= steps.length;
}

Material laidBy(const(ClimeRule)[] rules, float warmth, float wetness, float relief) {
    size_t index = 0;
    while (index < rules.length && !rules[index].admits(warmth, wetness, relief)) {
        index += 1;
    }
    if (index < rules.length) {
        return rules[index].material;
    } else if (rules.length > 0) {
        return rules[$ - 1].material;
    } else {
        return Material.none;
    }
}

bool hasTrees(ref const Palette palette) {
    return palette.treeRules.length > 0;
}

uint treeAt(ref const Palette palette, float warmth, float wetness, float relief, ulong roll) {
    const(TreeRule)[] rules = palette.treeRules.slice();
    size_t index = 0;
    while (index < rules.length && !rules[index].admits(warmth, wetness, relief, roll)) {
        index += 1;
    }
    if (index == rules.length) {
        index = rules.length - 1;
    }
    ulong choice = roll >> CHOICE_SHIFT;
    return palette.picks.ptr[rules[index].firstPick + cast(uint)(choice % rules[index].pickCount)];
}

ref const(Tree) treeOf(ref const Palette palette, uint tree) {
    return palette.trees.ptr[tree];
}

bool isGroundFor(ref const Palette palette, uint tree, Material material) {
    return palette.trees.ptr[tree].ground.has(material);
}

bool isGroundForPlant(ref const Palette palette, Material plant, Material material) {
    return plant.id < palette.plantGrounds.length && palette.plantGrounds.ptr[plant.id].has(material);
}

Material oreFor(ref const Palette palette, Material rock) {
    return palette.ores.at(rock.id);
}
