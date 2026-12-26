module plugins.lattice.regions;

import plugins.turtle.turtle : Found, mixed;

enum int REGION_REACH = 3;
enum size_t BESIDE = 6;
enum size_t REGION_MEMO = 1 << 13;
enum size_t EDGE_MEMO = 1 << 13;
enum ulong EDGE_SALT = 0x45444745;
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
    ulong[BESIDE] beside;
    uint known;
    Found walked;
}

struct Known {
    Nearest nearest;
    Found found;
}

enum Laid : ubyte {
    unknown,
    no,
    yes,
}

struct EdgeMemo {
    ulong[EDGE_MEMO] keys;
    Laid[EDGE_MEMO] laid;

    Laid known()(ulong hash) const {
        size_t slot = mixed(hash, EDGE_SALT) % EDGE_MEMO;
        if (keys[slot] == hash) {
            return laid[slot];
        } else {
            return Laid.unknown;
        }
    }

    bool keep()(ulong hash, bool isLaid) {
        size_t slot = mixed(hash, EDGE_SALT) % EDGE_MEMO;
        keys[slot] = hash;
        if (isLaid) {
            laid[slot] = Laid.yes;
        } else {
            laid[slot] = Laid.no;
        }
        return isLaid;
    }
}

struct Memo {
    Reached[REGION_MEMO] entries;
    EdgeMemo rawWalks;
    EdgeMemo walkways;
    EdgeMemo climbs;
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

size_t slotOf()(ulong vertex) {
    return mixed(vertex, MEMO_SALT) % REGION_MEMO;
}

Known knownNearest()(ref const Memo memo, ulong vertex, int reach, double odds) {
    const(Reached)* entry = &memo.entries[slotOf(vertex)];
    if (isSeed(vertex, odds)) {
        return Known(Nearest(vertex, 0, Found.some), Found.some);
    } else if (reach == 0) {
        return Known(Nearest.init, Found.some);
    } else if (entry.vertex == vertex && (entry.known & (1u << reach)) != 0) {
        return Known(entry.within[reach], Found.some);
    } else {
        return Known.init;
    }
}

Nearest nearerThrough()(Nearest near, Nearest best) {
    Nearest through = Nearest(near.seed, near.distance + 1, Found.some);
    if (near.found == Found.some && isNearer(through, best)) {
        return through;
    } else {
        return best;
    }
}

Known knownThrough()(ref const Memo memo, ref const ulong[BESIDE] beside, int reach, double odds) {
    Nearest best;
    size_t index = 0;
    Known near = knownNearest(memo, beside[0], reach - 1, odds);
    while (index < BESIDE && near.found == Found.some) {
        best = nearerThrough(near.nearest, best);
        index += 1;
        if (index < BESIDE) {
            near = knownNearest(memo, beside[index], reach - 1, odds);
        }
    }
    if (index == BESIDE) {
        return Known(best, Found.some);
    } else {
        return Known.init;
    }
}

Nearest nearestOf(alias besideEach, Walker)(ref Memo memo, Walker at, ulong vertex, int reach, double odds) {
    Known known = knownNearest(memo, vertex, reach, odds);
    if (known.found == Found.some) {
        return known.nearest;
    } else {
        Reached* entry = &memo.entries[slotOf(vertex)];
        if (entry.vertex == vertex && entry.walked == Found.some) {
            known = knownThrough(memo, entry.beside, reach, odds);
        }
        if (known.found == Found.none) {
            Nearest best;
            ulong[BESIDE] beside;
            size_t count = 0;
            void consider(Walker next, ulong other) {
                beside[count] = other;
                count += 1;
                best = nearerThrough(nearestOf!besideEach(memo, next, other, reach - 1, odds), best);
            }
            besideEach!consider(at);
            if (entry.vertex != vertex) {
                *entry = Reached(vertex);
            }
            entry.beside = beside;
            entry.walked = Found.some;
            known.nearest = best;
        }
        entry.within[reach] = known.nearest;
        entry.known |= 1u << reach;
        return known.nearest;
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
