module plugins.pharmacology.branching;

enum int MOST_FORKS = 4;
enum uint MOST_LIMBS = 31;
enum int TENTHS = 10;
enum int PERCENT = 100;
enum int LEAST_LIMB_TENTHS = 15;
enum int LEAST_TRUNK_TENTHS = 30;
enum int MOST_TRUNK_TENTHS = 44;
enum int LEAST_KEEP = 78;
enum int MOST_KEEP = 88;
enum int KEEP_SPREAD = 4;
enum int MOST_GIRTH = 1;
enum int TRUNK_RISE = 3;
enum uint AXES = 3;
enum uint ARMS = 4;
enum uint FOOT_ARMS = 8;
enum int BEARINGS = 16;
enum int QUARTER = BEARINGS / 4;
enum int FANNED_FORKS = 2;
enum ulong BRANCH_MIX = 0x2545F4914F6CDD1D;
enum uint BRANCH_FOLD = 31;
enum ulong TRUNK_SALT = 0x5452554E;
enum ulong KEEP_SALT = 0x4B454550;
enum ulong LEAN_SALT = 0x4C45414E;
enum ulong BEARING_SALT = 0x5455524E;
enum ulong LIFT_SALT = 0x4C494654;
enum ulong SHRINK_SALT = 0x5348524B;
enum ulong PLACE_SALT = 0x504C4143;
enum uint PLACE_SHIFT = 16;
immutable int[2][QUARTER] QUARTER_BEARINGS = [[4, 0], [4, 2], [3, 3], [2, 4]];

static assert(MOST_LIMBS == (1u << (MOST_FORKS + 1)) - 1);
static assert(MOST_KEEP + KEEP_SPREAD < PERCENT);
static assert(QUARTER_BEARINGS[1][0] == QUARTER_BEARINGS[3][1] && QUARTER_BEARINGS[1][1] == QUARTER_BEARINGS[3][0]);
static assert(LEAST_LIMB_TENTHS + TENTHS / 2 >= 2 * TENTHS);

enum Tissue : ubyte {
    root,
    girth,
    limb,
}

enum Flesh : ubyte {
    none,
    stalk,
    bud,
}

struct Plan {
    ulong seed;
    int trunk;
    int keep;
    int[2] lean;
    int bearing;
}

struct Limb {
    int[3] start;
    int[3] way;
    int tenths;
    int cells;
    int bearing;
}

struct Body {
    Limb[MOST_LIMBS] limbs;
    int girth;
}

struct Frame {
    int[3] root;
    uint[AXES] axes;
    int rise;
}

struct BodyCell {
    Tissue tissue;
    uint limb;
    int step;
    int[3] at;
}

ulong stirred()(ulong hash, ulong salt) {
    ulong value = (hash ^ salt) * BRANCH_MIX;
    value ^= value >> BRANCH_FOLD;
    value *= BRANCH_MIX;
    value ^= value >> BRANCH_FOLD;
    return value;
}

int drawn()(ulong hash, ulong salt, int least, int most) {
    return least + cast(int)(stirred(hash, salt) % cast(ulong)(most - least + 1));
}

int absolute()(int value) {
    if (value < 0) {
        return -value;
    } else {
        return value;
    }
}

int signOf()(int value) {
    if (value < 0) {
        return -1;
    } else {
        return 1;
    }
}

int cellsOf()(int tenths) {
    return (tenths + TENTHS / 2) / TENTHS;
}

int depthOf()(uint limb) {
    uint span = limb + 1;
    int depth = 0;
    while (span > 1) {
        span /= 2;
        depth += 1;
    }
    return depth;
}

Plan planOf()(ulong seed) {
    return Plan(seed, drawn(seed, TRUNK_SALT, LEAST_TRUNK_TENTHS, MOST_TRUNK_TENTHS), drawn(seed, KEEP_SALT, LEAST_KEEP, MOST_KEEP), [drawn(seed, LEAN_SALT, -1, 1), drawn(seed, LEAN_SALT + 1, -1, 1)], drawn(seed, BEARING_SALT, 0, BEARINGS - 1));
}

int[2] lateralOf()(int bearing) {
    int turn = (bearing % BEARINGS + BEARINGS) % BEARINGS;
    int[2] made = QUARTER_BEARINGS[turn % QUARTER];
    foreach (_; 0 .. turn / QUARTER) {
        int[2] turned = [-made[1], made[0]];
        made = turned;
    }
    return made;
}

int spreadOf()(int depth) {
    if (depth <= FANNED_FORKS) {
        return QUARTER;
    } else {
        int spread = QUARTER >> (depth - FANNED_FORKS);
        if (spread < 1) {
            spread = 1;
        }
        return spread;
    }
}

int liftOf()(ulong seed, int depth, uint limb) {
    return depth + drawn(seed, LIFT_SALT + limb, 0, 1);
}

uint nextAxis()(int[3] way, int[3] taken) {
    uint best = AXES;
    foreach (axis; 0 .. AXES) {
        int size = absolute(way[axis]);
        if (size > 0 && (best == AXES || (2 * taken[axis] + 1) * absolute(way[best]) < (2 * taken[best] + 1) * size)) {
            best = axis;
        }
    }
    return best;
}

uint stepAxisOf()(ref const Limb limb, int step, int[3] taken) {
    if (step == limb.cells - 1) {
        return 0;
    } else {
        return nextAxis(limb.way, taken);
    }
}

void eachStep(alias visit)(ref const Limb limb) {
    int[3] at = limb.start;
    int[3] taken = 0;
    foreach (step; 0 .. limb.cells) {
        if (step > 0) {
            uint axis = stepAxisOf(limb, step, taken);
            at[axis] += signOf(limb.way[axis]);
            taken[axis] += 1;
        }
        visit(step, at);
    }
}

int[3] endOf()(ref const Limb limb) {
    int[3] end = limb.start;
    void keep(int step, int[3] at) {
        end = at;
    }
    eachStep!keep(limb);
    return end;
}

uint asideOf()(int[2] apart, int depth) {
    if (absolute(apart[1]) > absolute(apart[0]) || (absolute(apart[1]) == absolute(apart[0]) && depth % 2 == 0)) {
        return 2;
    } else {
        return 1;
    }
}

void forkInto()(ref Body body, ref const Plan plan, uint index) {
    Limb parent = body.limbs[index];
    int depth = depthOf(index) + 1;
    int spread = spreadOf(depth);
    int[2] bearings = [parent.bearing - spread, parent.bearing + spread];
    int[2] first = lateralOf(bearings[0]);
    int[2] second = lateralOf(bearings[1]);
    int[2] apart = [second[0] - first[0], second[1] - first[1]];
    uint aside = asideOf(apart, depth);
    int[3] end = endOf(parent);
    Limb[2] children;
    foreach (child; 0 .. 2) {
        int sign = 1;
        if (child == 0) {
            sign = -1;
        }
        int[3] start = end;
        start[aside] += sign * signOf(apart[aside - 1]);
        int[2] toward = lateralOf(bearings[child]);
        uint limb = 2 * index + 1 + child;
        int keep = plan.keep + drawn(plan.seed, SHRINK_SALT + limb - 1, -KEEP_SPREAD, KEEP_SPREAD);
        int tenths = parent.tenths * keep / PERCENT;
        children[child] = Limb(start, [liftOf(plan.seed, depth, limb), toward[0], toward[1]], tenths, cellsOf(tenths), bearings[child]);
    }
    if (!(children[0].tenths < LEAST_LIMB_TENTHS) && !(children[1].tenths < LEAST_LIMB_TENTHS)) {
        body.limbs[2 * index + 1] = children[0];
        body.limbs[2 * index + 2] = children[1];
    }
}

Body bodyOf()(Plan plan) {
    Body body;
    body.limbs[0] = Limb([1, 0, 0], [TRUNK_RISE, plan.lean[0], plan.lean[1]], plan.trunk, cellsOf(plan.trunk), plan.bearing);
    body.girth = body.limbs[0].cells / 2;
    if (body.girth > MOST_GIRTH) {
        body.girth = MOST_GIRTH;
    }
    foreach (index; 0 .. MOST_LIMBS) {
        if (depthOf(index) < MOST_FORKS && body.limbs[index].cells > 0) {
            forkInto(body, plan, index);
        }
    }
    return body;
}

bool hasLimb()(ref const Body body, uint index) {
    return index < MOST_LIMBS && body.limbs[index].cells > 0;
}

bool hasChildren()(ref const Body body, uint index) {
    return hasLimb(body, 2 * index + 1);
}

bool isForkedAtFirst()(ref const Body body, uint index) {
    return hasChildren(body, index) && (hasChildren(body, 2 * index + 1) || hasChildren(body, 2 * index + 2));
}

bool isGenerated()(ref const Body body, uint index) {
    if (index == 0) {
        return true;
    } else {
        uint parent = (index - 1) / 2;
        return isGenerated(body, parent) && isForkedAtFirst(body, parent);
    }
}

bool isLaidTip()(ref const Body body, uint index) {
    return hasLimb(body, index) && isGenerated(body, index) && !isForkedAtFirst(body, index);
}

uint tipsAtBound()(ref const Body body) {
    uint tips = 0;
    foreach (index; 0 .. MOST_LIMBS) {
        if (hasLimb(body, index) && !hasChildren(body, index)) {
            tips += 1;
        }
    }
    return tips;
}

uint tipsAtFirst()(ref const Body body) {
    uint tips = 0;
    foreach (index; 0 .. MOST_LIMBS) {
        if (isLaidTip(body, index)) {
            tips += 1;
        }
    }
    return tips;
}

int[3] armOf()(uint arm) {
    if (arm == 0) {
        return [0, 1, 0];
    } else if (arm == 1) {
        return [0, -1, 0];
    } else if (arm == 2) {
        return [0, 0, 1];
    } else if (arm == 3) {
        return [0, 0, -1];
    } else if (arm == 4) {
        return [0, 1, 1];
    } else if (arm == 5) {
        return [0, 1, -1];
    } else if (arm == 6) {
        return [0, -1, 1];
    } else {
        return [0, -1, -1];
    }
}

int[3] besideOf()(int[3] at, uint arm) {
    int[3] offset = armOf(arm);
    return [at[0] + offset[0], at[1] + offset[1], at[2] + offset[2]];
}

void eachCell(alias visit)(ref const Body body) {
    visit(BodyCell(Tissue.root, 0, 0, [0, 0, 0]));
    foreach (arm; 0 .. FOOT_ARMS) {
        visit(BodyCell(Tissue.girth, 0, 0, besideOf([0, 0, 0], arm)));
    }
    foreach (index; 0 .. MOST_LIMBS) {
        if (hasLimb(body, index)) {
            void visitStep(int step, int[3] at) {
                visit(BodyCell(Tissue.limb, index, step, at));
                if (index == 0 && step < body.girth) {
                    foreach (arm; 0 .. ARMS) {
                        visit(BodyCell(Tissue.girth, 0, step + 1, besideOf(at, arm)));
                    }
                }
            }
            eachStep!visitStep(body.limbs[index]);
        }
    }
}

Flesh generatedOf()(ref const Body body, ref const BodyCell cell) {
    final switch (cell.tissue) {
        case Tissue.root:
        case Tissue.girth:
            return Flesh.stalk;
        case Tissue.limb:
            if (!isGenerated(body, cell.limb)) {
                return Flesh.none;
            } else if (cell.step == body.limbs[cell.limb].cells - 1 && !isForkedAtFirst(body, cell.limb)) {
                return Flesh.bud;
            } else {
                return Flesh.stalk;
            }
    }
}

Frame frameOf()(int[3] root, uint up, int rise) {
    uint first = (up + 1) % AXES;
    uint second = (up + 2) % AXES;
    if (second < first) {
        uint kept = first;
        first = second;
        second = kept;
    }
    if (root[second] < root[first]) {
        uint kept = first;
        first = second;
        second = kept;
    }
    return Frame(root, [up, first, second], rise);
}

bool isLevelTied()(ref const Frame frame) {
    return frame.root[frame.axes[1]] == frame.root[frame.axes[2]];
}

int[3] placedOf()(ref const Frame frame, int[3] offset) {
    int[3] at = frame.root;
    at[frame.axes[0]] += frame.rise * offset[0];
    at[frame.axes[1]] += offset[1];
    at[frame.axes[2]] += offset[2];
    return at;
}

ulong placeSeedOf()(ref const Frame frame) {
    ulong packed = cast(ulong) frame.root[frame.axes[0]] | (cast(ulong) frame.root[frame.axes[1]] << PLACE_SHIFT) | (cast(ulong) frame.root[frame.axes[2]] << (2 * PLACE_SHIFT)) | (cast(ulong)(frame.rise + 1) << (3 * PLACE_SHIFT));
    return stirred(packed, PLACE_SALT);
}
