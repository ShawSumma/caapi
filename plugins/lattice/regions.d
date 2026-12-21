module plugins.lattice.regions;

import plugins.turtle.turtle : Found, mixed;

enum int REGION_REACH = 3;
enum size_t REGION_MEMO = 1 << 9;
enum ulong SEED_SALT = 0x53454544;
enum ulong KIND_SALT = 0x4B494E44;
enum ulong MEMO_SALT = 0x4D454D4F;
enum ulong RICH_SALT = 0x52494348;
enum ulong FINE_STEPS = 1 << 20;

struct Nearest {
    ulong seed;
    uint distance;
    Found found;
}

struct Reached {
    ulong vertex;
    Nearest[REGION_REACH + 1] within;
    uint known;
}

struct Memo {
    Reached[REGION_MEMO] entries;
}

double unitRoll()(ulong hash, ulong salt) {
    return (mixed(hash, salt) % FINE_STEPS) / cast(double) FINE_STEPS;
}

bool isSeed()(ulong vertex, double odds) {
    return unitRoll(vertex, SEED_SALT) < odds;
}

bool isNearer()(Nearest candidate, Nearest best) {
    return best.found == Found.none || candidate.distance < best.distance || (candidate.distance == best.distance && candidate.seed > best.seed);
}

Nearest nearestOf(alias besideEach, Walker)(ref Memo memo, Walker at, ulong vertex, int reach, double odds) {
    size_t slot = mixed(vertex, MEMO_SALT) % REGION_MEMO;
    if (memo.entries[slot].vertex == vertex && (memo.entries[slot].known & (1u << reach)) != 0) {
        return memo.entries[slot].within[reach];
    } else {
        Nearest best;
        if (isSeed(vertex, odds)) {
            best = Nearest(vertex, 0, Found.some);
        } else if (reach > 0) {
            void consider(Walker next, ulong beside) {
                Nearest near = nearestOf!besideEach(memo, next, beside, reach - 1, odds);
                if (near.found == Found.some) {
                    Nearest through = Nearest(near.seed, near.distance + 1, Found.some);
                    if (isNearer(through, best)) {
                        best = through;
                    }
                }
            }
            besideEach!consider(at);
        }
        if (memo.entries[slot].vertex != vertex) {
            memo.entries[slot] = Reached(vertex);
        }
        memo.entries[slot].within[reach] = best;
        memo.entries[slot].known |= 1u << reach;
        return best;
    }
}

double fadedShare()(uint distance, uint core, double fade) {
    double share = 1;
    uint step = core;
    while (step < distance) {
        share *= fade;
        step += 1;
    }
    return share;
}

double shareFrom()(Nearest nearest, uint core, double fade) {
    if (nearest.found == Found.some) {
        return fadedShare(nearest.distance, core, fade);
    } else {
        return fadedShare(REGION_REACH + 1, core, fade);
    }
}

double richnessOf()(Nearest nearest, double least) {
    if (nearest.found == Found.some) {
        return least + (1 - least) * unitRoll(nearest.seed, RICH_SALT);
    } else {
        return least;
    }
}

size_t kindIndexOf(Kind)(ulong seed, const(Kind)[] kinds) {
    double total = 0;
    foreach (ref kind; kinds) {
        total += kind.weight;
    }
    double chosen = unitRoll(seed, KIND_SALT) * total;
    size_t index = 0;
    double below = kinds[0].weight;
    while (index + 1 < kinds.length && !(chosen < below)) {
        index += 1;
        below += kinds[index].weight;
    }
    return index;
}
