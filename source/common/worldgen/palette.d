module common.worldgen.palette;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import common.content.declarations : declare;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.look : Look, lookOf;
import common.material : MaterialSet, Materials, has, including, materialCount, materialOfNode;
import contract.binding : List, kebabOf;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import contract.registry : Form, Part;
import contract.trees : GreatTree, Limbs;

enum string MATERIAL = "material";
enum string TREE = "tree";
enum string GROUP = "group";
enum uint ROCK_BANDS = 4;
enum uint WETNESS_CLASSES = 3;
enum uint WARMTH_CLASSES = 2;
enum ulong CHOICE_SHIFT = 8;

struct Bounds {
    float low = -float.infinity;
    float high = float.infinity;
}

bool holds(Bounds bounds, float value) {
    return value > bounds.low && value < bounds.high;
}

struct ClimeRule {
    Bounds warmth;
    Bounds wetness;
    Bounds relief;
    double order;
    Material material;

    bool admits(float warmthHere, float wetnessHere, float reliefHere) const {
        return warmth.holds(warmthHere) && wetness.holds(wetnessHere) && relief.holds(reliefHere);
    }
}

enum Draw : ubyte {
    always,
    roll,
    choice,
}

struct TreeRule {
    Bounds warmth;
    Bounds wetness;
    Bounds relief;
    double order;
    uint firstPick;
    uint pickCount;
    uint oneIn;
    Draw draw;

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

struct Tree {
    MaterialSet ground;
    Material wood;
    Material leaves;
    Material heart;
    Form form;
    ubyte minTrunk;
    ubyte trunkChoices;
    ubyte reach;
}

struct NamedForm {
    const(char)[] name;
    Form form;
}

Part shapeless(int trunk, int level, int across, int along) {
    return Part.none;
}

enum Layer : ubyte {
    missing,
    laid,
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
immutable string[DRIFT_COUNT] DRIFT_NAMES = ["broad", "local", "heat", "wetness", "strata", "ruggedness", "shield"];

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
    float roughnessSpacing = 0;
    float soilDepth = 0;
    float waterLevel = 0;
    float warmthClassLimit = 0;
    float[ROCK_BANDS - 1] rockBandDepths = 0;
    float[WETNESS_CLASSES - 1] wetnessClassLimits = 0;
    float baseTreeDensity = 0;
    float wetnessPerTreeDensity = 0;
    float leastTreeDensity = 0;
    float mostTreeDensity = 0;
    float plantDensity = 0;
    float veinOdds = 0;
    float veinFill = 0;
    int veinRadius;
}

enum uint MOST_STEPS = 16;
enum uint MOST_DRESS_COVERS = 8;
enum uint MOST_GROWN_RULES = 8;
enum uint MOST_DRESS_PLANTS = 8;
enum float RAMP_SHOULDER = 0.25f;

struct GrownRule {
    Bounds wetness;
    Bounds relief;
    uint tree;
    uint weight;

    bool admits(float wetnessHere, float reliefHere) const {
        return wetness.holds(wetnessHere) && relief.holds(reliefHere);
    }
}

struct Step {
    float at = 0;
    float gives = 0;
}

struct GroundDress {
    const(char)[] name;
    Material cover;
    Material soil;
    Material sea;
    float seaLevel = 0;
    Step[MOST_STEPS] steps;
    uint stepCount;
    ClimeRule[MOST_DRESS_COVERS] covers;
    uint coverCount;
    GrownRule[MOST_GROWN_RULES] grows;
    uint growCount;
    uint grownTries;
    float canopy = 0;
    float spread = 0;
    ClimeRule[MOST_DRESS_PLANTS] plants;
    uint plantCount;
    float plantDensity = 0;
    float terrace = 0;
    float riser = 0;
    Ramps ramps;
    LandFrom from;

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
        uint index = 0;
        while (index < plantCount && !plants[index].admits(warmth, wetness, relief)) {
            index += 1;
        }
        if (index < plantCount) {
            return plants[index].material;
        } else {
            return Material.none;
        }
    }

    MaybeIndex!uint grownAt(float wetness, float relief, ulong roll) const {
        uint total = 0;
        foreach (ref rule; grows[0 .. growCount]) {
            if (rule.admits(wetness, relief)) {
                total += rule.weight;
            }
        }
        if (total == 0) {
            return MaybeIndex!uint.init;
        } else {
            uint left = cast(uint)(roll % total);
            uint index = 0;
            while (!(grows[index].admits(wetness, relief) && left < grows[index].weight)) {
                if (grows[index].admits(wetness, relief)) {
                    left -= grows[index].weight;
                }
                index += 1;
            }
            return MaybeIndex!uint.of(grows[index].tree);
        }
    }

    float mapped(float relief) const {
        if (stepCount == 0) {
            return relief;
        } else if (!(relief > steps[0].at)) {
            return steps[0].gives;
        } else {
            uint next = 1;
            while (next < stepCount && relief > steps[next].at) {
                next += 1;
            }
            if (next == stepCount) {
                return steps[stepCount - 1].gives;
            } else {
                float share = (relief - steps[next - 1].at) / (steps[next].at - steps[next - 1].at);
                return steps[next - 1].gives + (steps[next].gives - steps[next - 1].gives) * share;
            }
        }
    }

    Material coverAt(float warmth, float wetness, float relief) const {
        uint index = 0;
        while (index < coverCount && !covers[index].admits(warmth, wetness, relief)) {
            index += 1;
        }
        if (index < coverCount) {
            return covers[index].material;
        } else {
            return cover;
        }
    }
}

float canopyOver(ref const Palette palette, MaybeIndex!ubyte dress) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].canopy;
    } else {
        return 0;
    }
}

float seaLevelBy(ref const Palette palette, MaybeIndex!ubyte dress) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].seaLevel;
    } else {
        return palette.shape.waterLevel;
    }
}

float shapedBy(ref const Palette palette, MaybeIndex!ubyte dress, float relief, float strata) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].shapedAt(relief, strata);
    } else {
        return relief;
    }
}

float lowestBy(ref const Palette palette, MaybeIndex!ubyte dress, float relief, float strataLow, float strataHigh) {
    if (dress.exists) {
        return palette.dresses.ptr[dress.value].lowestAt(relief, strataLow, strataHigh);
    } else {
        return relief;
    }
}

float highestBy(ref const Palette palette, MaybeIndex!ubyte dress, float relief, float strataLow, float strataHigh) {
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

bool isFooted(ref const Palette palette, MaybeIndex!ubyte dress) {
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
    Array!Material ores;
    Material[WARMTH_CLASSES][WETNESS_CLASSES][ROCK_BANDS] rocks;
    Layer[WARMTH_CLASSES][WETNESS_CLASSES][ROCK_BANDS] layers;
    Material flatFill;
    Material standIn;
    Look sky;
    const(char)[] world;
    Shape shape;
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
    return palette.plantGrounds.ptr[plant.id].has(material);
}

MaybeIndex!ubyte dressNamed(ref const Palette palette, const(char)[] name) {
    size_t index = 0;
    while (index < palette.dresses.length && palette.dresses.ptr[index].name != name) {
        index += 1;
    }
    if (index < palette.dresses.length) {
        return MaybeIndex!ubyte.of(cast(ubyte) index);
    } else {
        return MaybeIndex!ubyte.init;
    }
}

Material oreFor(ref const Palette palette, Material rock) {
    return palette.ores.ptr[rock.id];
}

enum string PALETTE_SOURCE = "common/worldgen/palette.d";
enum string CLIME_FIELDS = `
    warmth: range?
    wetness: range?
    relief: range?
    lays: one -> material
`;
enum string PALETTE_DECLARATIONS = "kind cover-rule ordered {" ~ CLIME_FIELDS ~ "}\nkind soil-rule ordered {" ~ CLIME_FIELDS ~ "}\nkind fluid-rule ordered {" ~ CLIME_FIELDS ~ "}\nkind plant-rule ordered {" ~ CLIME_FIELDS ~ "}\n" ~ `
type share = number 0..1
type spread = number 0..

kind tree-rule ordered {
    warmth: range?
    wetness: range?
    relief: range?
    one-in: integer 1..?
    draw: "roll" | "choice"?
    picks: some -> tree {
        weight: integer 1.. = 1
    }
}

kind relief-step {
    at: number "a relief the terrain would otherwise have"
    gives: number "the relief this ground has there"
}

kind ground-dress {
    sea-level: number ..0
    cover: one -> material
    soil: one -> material
    sea: one -> material
    step: many -> relief-step "the relief this ground has for the relief the terrain would have, straight between steps and level past the ends"
    covers: many -> material {
        warmth-above: number?
        warmth-below: number?
        wetness-above: number?
        wetness-below: number?
        relief-above: number?
        relief-below: number?
    } "the first whose bounds hold is laid in place of cover"
    grown-tries: integer 0..8 = 0 "how many great trees a node may root on this ground"
    grows: many -> great-tree {
        weight: integer 1.. = 1
        wetness-above: number?
        wetness-below: number?
        relief-above: number?
        relief-below: number?
    } "the great trees that root where their bounds hold"
    sows: many -> material {
        warmth-above: number?
        warmth-below: number?
        wetness-above: number?
        wetness-below: number?
        relief-above: number?
        relief-below: number?
    } "the first whose bounds hold is the small plant sown there"
    plant-density: number 0..1 = 0 "the share of cells tried for a small plant"
    terrace: number 0.. = 0 "the height of one level of a stepped ground, the most a cliff on it rises"
    riser: number 0..1 = 0.25 "the share of each level's rise taken by its cliff"
    ramp-share: number 0..1 = 0 "the share of a terraced ground whose cliffs are smooth slopes instead"
    ramp-spacing: number 0.01.. = 1 "how far apart in strata those slopes are"
    footed: flag "its land has one shape over each place of the plane, so nothing of it overhangs or floats"
}

kind great-limb {
    count: integer 1..12 = 1 "how many grow from each limb of the order before"
    from: number 0..1 = 0 "the share along that limb where they begin"
    to: number 0..1 = 1 "and where they end"
    around: number = 137.5 "degrees round that limb from one to the next"
    angle: number 0..180 = 0 "degrees away from the way that limb points"
    spread: number 0..90 = 0 "how far a limb's own angle may be from that"
    length: number 0.. = 1 "a share of that limb's length"
    shorter: number 0..1 = 0 "how much shorter the farthest one along is"
    width: number 0.. = 1 "a share of that limb's radius where they fork"
    tip: number 0.. = 1 "a share of their own radius at the end"
    wander: number 0.. = 0 "degrees they may bend in 3 cells"
    elevation: number -90..90 = 0 "degrees over level they bend toward"
    steer: number 0.. = 0 "degrees they bend toward it in 3 cells"
    leaf-from: number 0..1 = 0 "the share along them where leaves begin"
    twig-leaves: number 0.. = 0 "the radius of the leaves along them, in cells"
    tip-leaves: number 0.. = 0 "the radius of the leaves at their end, in cells"
    made: "wood" | "leaves" = "wood"
}

kind great-tree {
    wood: one -> material
    leaves: one -> material
    least-trunk: number 1.. = 1 "cells"
    most-trunk: number 1.. = 1 "cells"
    girth: number 0.5.. = 1.5 "the trunk's radius, in cells"
    flare: number 0.. = 0 "how much wider it is at the ground, in cells"
    flare-height: number 0.5.. = 4 "the height over which that is lost, in cells"
    uneven: number 0..1 = 0 "how far the size of a ball of leaves may be from its own, as a share"
    endless: number 0..1 = 0 "the share of these trees whose trunk has no end"
    splits: number 0..1 = 0 "the share of the edges a long trunk passes in which it splits"
    limbs: some -> great-limb "the trunk, then what grows from it, then what grows from that, and so on"
    roots: many -> great-limb "their length and width are shares of the trunk's radius"
}

kind rock-layer {
    band: integer 0..3
    wetness-class: integer 0..2
    warmth-class: integer 0..1
    lays: one -> material
}

kind tree {
    shape: text
    trunk: integer 0..255 = 0
    trunk-choices: integer 1..255 = 1
    reach: integer 0..255 = 1
    wood: one -> material
    leaves: optional -> material
    heart: optional -> material
    grows-on: many -> material | group
}

kind terrain {
    flat-fill: one -> material
    stand-in: one -> material
    sky: one -> look "the air over every ground that names none of its own"
    world: text?
    broad-keep: share
    broad-spread: spread
    local-keep: share
    local-spread: spread
    heat-keep: share
    heat-spread: spread
    wetness-keep: share
    wetness-spread: spread
    strata-keep: share
    strata-spread: spread
    ruggedness-keep: share
    ruggedness-spread: spread
    shield-keep: share
    shield-spread: spread
    rugged-threshold: number
    mountain-height: number 0..
    valley-depth: number 0..
    plain-limit: number 0..
    plain-hills: number 0..1
    swell-rugged-threshold: number
    swell-mountain-height: number 0..
    lapse-rate: number
    cover-depth: number 0..
    cover-roughness: number 0.. = 0 "how far a cell's heat, wetness and relief may lie from its climate's when the cover laid on it is chosen, each a smooth noise of the place that changes over roughness-spacing; where two covers meet, the border wanders in patches across the band this spans, and 0 lays the climate's own cover"
    ground-roughness: number 0.. = 0 "how far the ground's surface may lie above or below the land's smooth shape, a smooth noise of the place that changes over roughness-spacing, so contour lines wander; 0 leaves the smooth shape"
    roughness-spacing: number 0.. "the distance over which the ground's roughness and the cover's patches change, between neighbouring points of their noise; above 0"
    soil-depth: number 0..
    water-level: number
    warmth-class-limit: number
    rock-band-1: number 0..
    rock-band-2: number 0..
    rock-band-3: number 0..
    wetness-limit-1: number
    wetness-limit-2: number
    base-tree-density: number 0..1
    wetness-per-tree-density: number
    least-tree-density: number 0..1
    most-tree-density: number 0..1
    plant-density: number 0..1
    vein-odds: number 0..1
    vein-fill: number 0..1
    vein-radius: integer 0..
}

extend material {
    grows-on: many -> material | group
    vein-in: many -> material
}
`;

static assert(ROCK_BANDS == 4 && WETNESS_CLASSES == 3 && WARMTH_CLASSES == 2);

void declarePalette(ref ContentGraph graph) {
    declare(graph, PALETTE_DECLARATIONS, PALETTE_SOURCE);
}

Material materialAlong(ref const ContentGraph graph, uint node, const(char)[] kind) {
    MaybeIndex!uint target = targetOf(graph, node, kind);
    if (target.exists) {
        return materialOfNode(graph, target.value);
    } else {
        return Material.none;
    }
}

Material laidMaterial(ref const ContentGraph graph, uint node) {
    return materialAlong(graph, node, "lays");
}

Bounds boundsOf(ref const ContentGraph graph, ContentRef at, string above, string below) {
    return Bounds(cast(float) graph.numberOr(at, above, -float.infinity), cast(float) graph.numberOr(at, below, float.infinity));
}

ClimeRule climeRuleOf(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    return ClimeRule(boundsOf(graph, at, "warmth-above", "warmth-below"), boundsOf(graph, at, "wetness-above", "wetness-below"), boundsOf(graph, at, "relief-above", "relief-below"), graph.number(at, "order"), laidMaterial(graph, node));
}

void sortByOrder(T)(T[] rules) {
    foreach (index; 1 .. rules.length) {
        T rule = rules[index];
        size_t at = index;
        while (at > 0 && rules[at - 1].order > rule.order) {
            rules[at] = rules[at - 1];
            at -= 1;
        }
        rules[at] = rule;
    }
}

MaterialSet groundOf(ref const ContentGraph graph, uint node) {
    MaterialSet ground;
    foreach (edge; graph.edgesFrom(node)) {
        uint target = graph.edges.ptr[edge].to;
        if (graph.isEdgeKind(edge, "grows-on") && graph.isKind(target, MATERIAL)) {
            ground = ground.including(materialOfNode(graph, target));
        } else if (graph.isEdgeKind(edge, "grows-on") && graph.isKind(target, GROUP)) {
            foreach (member; graph.edgesFrom(target)) {
                uint inside = graph.edges.ptr[member].to;
                if (graph.isEdgeKind(member, "member") && graph.isKind(inside, MATERIAL)) {
                    ground = ground.including(materialOfNode(graph, inside));
                }
            }
        }
    }
    return ground;
}

Form formOf(ref ContentGraph graph, uint node, const(NamedForm)[] forms) {
    const(char)[] shape = graph.textAt(ContentRef(node, Holder.node), "shape");
    uint index = 0;
    while (index < forms.length && forms[index].name != shape) {
        index += 1;
    }
    if (index < forms.length) {
        return forms[index].form;
    } else {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the tree '%.*s' has the shape '%.*s', which no plugin registers", cast(int) name.length, name.ptr, cast(int) shape.length, shape.ptr));
        return Form(&shapeless, 0);
    }
}

Tree treeNodeOf(ref ContentGraph graph, uint node, const(NamedForm)[] forms) {
    ContentRef at = ContentRef(node, Holder.node);
    return Tree(groundOf(graph, node), materialAlong(graph, node, "wood"), materialAlong(graph, node, "leaves"), materialAlong(graph, node, "heart"), formOf(graph, node, forms),cast(ubyte) graph.number(at, "trunk"), cast(ubyte) graph.number(at, "trunk-choices"), cast(ubyte) graph.number(at, "reach"));
}

Draw drawOf(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    const(char)[] text = graph.textAt(at, "draw");
    bool drawn = graph.numberOf(at, "one-in").exists;
    if (!drawn && text is null) {
        return Draw.always;
    } else if (drawn && text !is null) {
        return enumNamed!Draw(text).value;
    } else {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the tree rule '%.*s' needs both one-in and draw, or neither", cast(int) name.length, name.ptr));
        return Draw.always;
    }
}

void addTreeRule(ref ContentGraph graph, uint node, ref Palette palette) {
    ContentRef at = ContentRef(node, Holder.node);
    uint first = cast(uint) palette.picks.length;
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, "picks")) {
            foreach (_; 0 .. cast(uint) graph.number(ContentRef(edge, Holder.edge), "weight")) {
                palette.picks.append(graph.ordinalOf(graph.edges.ptr[edge].to));
            }
        }
    }
    uint count = cast(uint) palette.picks.length - first;
    palette.treeRules.append(TreeRule(boundsOf(graph, at, "warmth-above", "warmth-below"), boundsOf(graph, at, "wetness-above", "wetness-below"), boundsOf(graph, at, "relief-above", "relief-below"), graph.number(at, "order"),first, count, cast(uint) graph.numberOr(at, "one-in", 0), drawOf(graph, node)));
}

void addRockLayer(ref ContentGraph graph, uint node, ref Palette palette) {
    ContentRef at = ContentRef(node, Holder.node);
    uint band = cast(uint) graph.number(at, "band");
    uint wetness = cast(uint) graph.number(at, "wetness-class");
    uint warmth = cast(uint) graph.number(at, "warmth-class");
    palette.rocks[band][wetness][warmth] = laidMaterial(graph, node);
    palette.layers[band][wetness][warmth] = Layer.laid;
}

void addMaterialTerrain(ref ContentGraph graph, uint node, ref Palette palette) {
    Material material = materialOfNode(graph, node);
    palette.plantGrounds.ptr[material.id] = groundOf(graph, node);
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, "vein-in")) {
            palette.ores.ptr[materialOfNode(graph, graph.edges.ptr[edge].to).id] = material;
        }
    }
}

float numberAt(ref const ContentGraph graph, ContentRef at, const(char)[] key) {
    return cast(float) graph.number(at, key);
}

Shape shapeOf(ref const ContentGraph graph, ContentRef at) {
    Shape shape;
    foreach (drift, name; DRIFT_NAMES) {
        char[PROBLEM_CAPACITY] buffer;
        shape.keep[drift] = numberAt(graph, at, printed(buffer[], "%.*s-keep", cast(int) name.length, name.ptr));
        shape.spread[drift] = numberAt(graph, at, printed(buffer[], "%.*s-spread", cast(int) name.length, name.ptr));
    }
    shape.ruggedThreshold = numberAt(graph, at, "rugged-threshold");
    shape.mountainHeight = numberAt(graph, at, "mountain-height");
    shape.valleyDepth = numberAt(graph, at, "valley-depth");
    shape.plainLimit = numberAt(graph, at, "plain-limit");
    shape.plainHills = numberAt(graph, at, "plain-hills");
    shape.swellRuggedThreshold = numberAt(graph, at, "swell-rugged-threshold");
    shape.swellMountainHeight = numberAt(graph, at, "swell-mountain-height");
    shape.lapseRate = numberAt(graph, at, "lapse-rate");
    shape.coverDepth = numberAt(graph, at, "cover-depth");
    shape.coverRoughness = numberAt(graph, at, "cover-roughness");
    shape.groundRoughness = numberAt(graph, at, "ground-roughness");
    shape.roughnessSpacing = numberAt(graph, at, "roughness-spacing");
    shape.soilDepth = numberAt(graph, at, "soil-depth");
    shape.waterLevel = numberAt(graph, at, "water-level");
    shape.warmthClassLimit = numberAt(graph, at, "warmth-class-limit");
    shape.rockBandDepths = [numberAt(graph, at, "rock-band-1"), numberAt(graph, at, "rock-band-2"), numberAt(graph, at, "rock-band-3")];
    shape.wetnessClassLimits = [numberAt(graph, at, "wetness-limit-1"), numberAt(graph, at, "wetness-limit-2")];
    shape.baseTreeDensity = numberAt(graph, at, "base-tree-density");
    shape.wetnessPerTreeDensity = numberAt(graph, at, "wetness-per-tree-density");
    shape.leastTreeDensity = numberAt(graph, at, "least-tree-density");
    shape.mostTreeDensity = numberAt(graph, at, "most-tree-density");
    shape.plantDensity = numberAt(graph, at, "plant-density");
    shape.veinOdds = numberAt(graph, at, "vein-odds");
    shape.veinFill = numberAt(graph, at, "vein-fill");
    shape.veinRadius = cast(int) graph.number(at, "vein-radius");
    return shape;
}

bool isClimbing(ref const GroundDress dress) {
    uint index = 1;
    while (index < dress.stepCount && dress.steps[index].at > dress.steps[index - 1].at && !(dress.steps[index].gives < dress.steps[index - 1].gives)) {
        index += 1;
    }
    return index >= dress.stepCount;
}

GroundDress dressOf(ref ContentGraph graph, uint node) {
    GroundDress dress = GroundDress(graph.nameOf(node), materialAlong(graph, node, "cover"), materialAlong(graph, node, "soil"), materialAlong(graph, node, "sea"), numberAt(graph, ContentRef(node, Holder.node), "sea-level"));
    char[PROBLEM_CAPACITY] buffer;
    foreach (edge; graph.edgesFrom(node)) {
        ContentRef at = ContentRef(edge, Holder.edge);
        uint target = graph.edges.ptr[edge].to;
        if (graph.isEdgeKind(edge, "step") && dress.stepCount < MOST_STEPS) {
            ContentRef step = ContentRef(target, Holder.node);
            dress.steps[dress.stepCount] = Step(numberAt(graph, step, "at"), numberAt(graph, step, "gives"));
            dress.stepCount += 1;
        } else if (graph.isEdgeKind(edge, "covers") && dress.coverCount < MOST_DRESS_COVERS) {
            dress.covers[dress.coverCount] = ClimeRule(boundsOf(graph, at, "warmth-above", "warmth-below"), boundsOf(graph, at, "wetness-above", "wetness-below"), boundsOf(graph, at, "relief-above", "relief-below"), 0, materialOfNode(graph, target));
            dress.coverCount += 1;
        } else if (graph.isEdgeKind(edge, "grows") && dress.growCount < MOST_GROWN_RULES) {
            dress.grows[dress.growCount] = GrownRule(boundsOf(graph, at, "wetness-above", "wetness-below"), boundsOf(graph, at, "relief-above", "relief-below"), graph.ordinalOf(target), cast(uint) graph.number(at, "weight"));
            dress.growCount += 1;
        } else if (graph.isEdgeKind(edge, "sows") && dress.plantCount < MOST_DRESS_PLANTS) {
            dress.plants[dress.plantCount] = ClimeRule(boundsOf(graph, at, "warmth-above", "warmth-below"), boundsOf(graph, at, "wetness-above", "wetness-below"), boundsOf(graph, at, "relief-above", "relief-below"), 0, materialOfNode(graph, target));
            dress.plantCount += 1;
        } else if (graph.isEdgeKind(edge, "step") || graph.isEdgeKind(edge, "covers") || graph.isEdgeKind(edge, "grows") || graph.isEdgeKind(edge, "sows")) {
            graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the ground dress '%.*s' has more than %u steps, %u covers, %u great trees or %u small plants", cast(int) dress.name.length, dress.name.ptr, MOST_STEPS, MOST_DRESS_COVERS, MOST_GROWN_RULES, MOST_DRESS_PLANTS));
        }
    }
    ContentRef own = ContentRef(node, Holder.node);
    dress.grownTries = cast(uint) graph.number(own, "grown-tries");
    dress.plantDensity = numberAt(graph, own, "plant-density");
    dress.terrace = numberAt(graph, own, "terrace");
    dress.riser = numberAt(graph, own, "riser");
    dress.ramps = Ramps(numberAt(graph, own, "ramp-spacing"), numberAt(graph, own, "ramp-share"));
    dress.from = cast(LandFrom) cast(ubyte) graph.number(own, "footed");
    if (!isClimbing(dress)) {
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the steps of the ground dress '%.*s' must go up in 'at' and never down in 'gives'", cast(int) dress.name.length, dress.name.ptr));
    }
    if (dress.terrace > 0 && !(dress.riser > 0)) {
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the ground dress '%.*s' has terraces with no riser between them", cast(int) dress.name.length, dress.name.ptr));
    }
    if (dress.from == LandFrom.foot && dress.grownTries > 0) {
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the ground dress '%.*s' is footed and grows great trees, which root only on land shaped where they stand", cast(int) dress.name.length, dress.name.ptr));
    }
    if (dress.from == LandFrom.foot && dress.stepCount == 0) {
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the ground dress '%.*s' is footed and has no steps to bound its heights", cast(int) dress.name.length, dress.name.ptr));
    }
    return dress;
}

uint addTerrain(ref ContentGraph graph, uint node, uint terrains, ref Palette palette) {
    ContentRef at = ContentRef(node, Holder.node);
    palette.flatFill = materialAlong(graph, node, "flat-fill");
    palette.standIn = materialAlong(graph, node, "stand-in");
    MaybeIndex!uint sky = targetOf(graph, node, "sky");
    if (sky.exists) {
        palette.sky = lookOf(graph, sky.value);
    }
    palette.world = graph.textAt(at, "world");
    palette.shape = shapeOf(graph, at);
    if (!(palette.shape.roughnessSpacing > 0)) {
        graph.report(graph.nodes.ptr[node].owner, "the terrain's roughness-spacing must be above 0");
    }
    return terrains + 1;
}

void readNumbers(T)(ref const ContentGraph graph, uint node, ref T into) {
    ContentRef at = ContentRef(node, Holder.node);
    static foreach (index; 0 .. T.tupleof.length) {
        static if (is(typeof(T.tupleof[index]) == enum)) {
            into.tupleof[index] = enumNamed!(typeof(T.tupleof[index]))(graph.textAt(at, kebabOf!(__traits(identifier, T.tupleof[index])))).value;
        } else static if (__traits(isArithmetic, typeof(T.tupleof[index]))) {
            into.tupleof[index] = cast(typeof(T.tupleof[index])) graph.number(at, kebabOf!(__traits(identifier, T.tupleof[index])));
        }
    }
}

void readLimbs(size_t capacity)(ref ContentGraph graph, uint node, const(char)[] kind, ref List!(Limbs, capacity) into) {
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, kind) && into.count < capacity) {
            readNumbers(graph, graph.edges.ptr[edge].to, into.items[into.count]);
            into.count += 1;
        } else if (graph.isEdgeKind(edge, kind)) {
            char[PROBLEM_CAPACITY] buffer;
            const(char)[] name = graph.nameOf(node);
            graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the great tree '%.*s' has more than %u %.*s", cast(int) name.length, name.ptr, cast(uint) capacity, cast(int) kind.length, kind.ptr));
        }
    }
}

GreatTree greatTreeOf(ref ContentGraph graph, uint node) {
    GreatTree tree;
    readNumbers(graph, node, tree);
    tree.wood = materialAlong(graph, node, "wood");
    tree.leaves = materialAlong(graph, node, "leaves");
    readLimbs(graph, node, "limbs", tree.limbs);
    readLimbs(graph, node, "roots", tree.roots);
    return tree;
}

void buildPalette(ref ContentGraph graph, uint owner, const(NamedForm)[] forms, ref const Materials materials, ref Palette palette) {
    palette.plantGrounds.resize(materials.materialCount());
    palette.ores.resize(materials.materialCount());
    foreach (index; 0 .. materials.materialCount()) {
        palette.plantGrounds.ptr[index] = MaterialSet.init;
        palette.ores.ptr[index] = Material.none;
    }
    uint terrains = 0;
    foreach (index; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(index, "cover-rule")) {
            palette.cover.append(climeRuleOf(graph, index));
        } else if (graph.isKind(index, "soil-rule")) {
            palette.soil.append(climeRuleOf(graph, index));
        } else if (graph.isKind(index, "fluid-rule")) {
            palette.fluids.append(climeRuleOf(graph, index));
        } else if (graph.isKind(index, "plant-rule")) {
            palette.plants.append(climeRuleOf(graph, index));
        } else if (graph.isKind(index, "tree-rule")) {
            addTreeRule(graph, index, palette);
        } else if (graph.isKind(index, "ground-dress")) {
            palette.dresses.append(dressOf(graph, index));
        } else if (graph.isKind(index, "great-tree")) {
            palette.greatTrees.append(greatTreeOf(graph, index));
        } else if (graph.isKind(index, "rock-layer")) {
            addRockLayer(graph, index, palette);
        } else if (graph.isKind(index, TREE)) {
            palette.trees.append(treeNodeOf(graph, index, forms));
        } else if (graph.isKind(index, MATERIAL)) {
            addMaterialTerrain(graph, index, palette);
        } else if (graph.isKind(index, "terrain")) {
            terrains = addTerrain(graph, index, terrains, palette);
        }
    }
    foreach (ref dress; palette.dresses.slice()) {
        foreach (ref rule; dress.grows[0 .. dress.growCount]) {
            if (dress.grownTries > 0 && palette.greatTrees.ptr[rule.tree].reach() > dress.canopy) {
                dress.canopy = cast(float) palette.greatTrees.ptr[rule.tree].reach();
            }
            if (dress.grownTries > 0 && palette.greatTrees.ptr[rule.tree].spread() > dress.spread) {
                dress.spread = cast(float) palette.greatTrees.ptr[rule.tree].spread();
            }
        }
    }
    sortByOrder(palette.cover.slice());
    sortByOrder(palette.soil.slice());
    sortByOrder(palette.fluids.slice());
    sortByOrder(palette.plants.slice());
    sortByOrder(palette.treeRules.slice());
    reportGaps(graph, owner, terrains, palette);
}

void reportGaps(ref ContentGraph graph, uint owner, uint terrains, ref const Palette palette) {
    char[PROBLEM_CAPACITY] buffer;
    if (terrains != 1) {
        graph.report(owner, printed(buffer[], "the mods define %u terrains, and the terrain reads exactly one", terrains));
    }
    if (palette.cover.length == 0 || palette.soil.length == 0 || palette.fluids.length == 0) {
        graph.report(owner, printed(buffer[], "the terrain needs at least one cover, soil and fluid rule"));
    }
    foreach (band; 0 .. ROCK_BANDS) {
        foreach (wetness; 0 .. WETNESS_CLASSES) {
            foreach (warmth; 0 .. WARMTH_CLASSES) {
                if (palette.layers[band][wetness][warmth] == Layer.missing) {
                    graph.report(owner, printed(buffer[], "no mod lays rock in band %u, wetness class %u, warmth class %u", band, wetness, warmth));
                }
            }
        }
    }
}
