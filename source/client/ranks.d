module client.ranks;

import core.stdc.math : acoshf;
import core.stdc.string : memcpy, memmove;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import common.chunks : LightRank;
import common.node : ChunkSlot;
import common.traversal : NearbyScratch;
import geometry.honeycomb : cubeCenter;
import geometry.lorentz : Point;

enum uint RANKS_PER_UNIT = 4;
enum uint DISTANCE_RANKS = 32;
enum uint PLAYER_RANK = 0;
enum uint NEAREST_RANK = PLAYER_RANK + 1;
enum uint MACHINE_RANK = NEAREST_RANK + DISTANCE_RANKS;
enum uint RANK_COUNT = MACHINE_RANK + 1;
static assert(RANK_COUNT <= ubyte.max);
static assert(LightRank.closest == LightRank.player + 1);

struct Vantage {
    const(NearbyScratch)* nearby;
    Point!float camera;
    double travel = 0;

    Maybe!float distanceTo(ChunkSlot chunk) const {
        MaybeIndex!uint index;
        if (nearby !is null) {
            index = nearby.indexOf(chunk.slot);
        }
        if (index.exists) {
            return Maybe!float.of(acoshf(higherOf(camera.coshDistance(nearby.nodes.ptr[index.value].transform * chunk.corner.cubeCenter), 1.0f)));
        } else {
            return Maybe!float.init;
        }
    }

    uint rankOf(ChunkSlot chunk) const {
        Maybe!float distance = distanceTo(chunk);
        if (distance.exists) {
            return NEAREST_RANK + lowerOf(cast(uint)(distance.value * RANKS_PER_UNIT), DISTANCE_RANKS - 1);
        } else {
            return MACHINE_RANK - 1;
        }
    }

    LightRank lightRankOf(ChunkSlot chunk) const {
        Maybe!float distance = distanceTo(chunk);
        if (distance.exists) {
            return cast(LightRank) lowerOf(LightRank.closest + cast(uint) distance.value, cast(uint) LightRank.max);
        } else {
            return LightRank.max;
        }
    }
}

struct Ranking {
    Array!ubyte ranks;
    Array!ubyte sortedRanks;
    Array!ChunkSlot sorted;

    void forget() {
        ranks.clear();
    }

    void forgetFirst(size_t count) {
        size_t left = ranks.length - lowerOf(count, ranks.length);
        memmove(ranks.ptr, ranks.ptr + ranks.length - left, left);
        ranks.length = left;
    }

    void release() {
        ranks.release();
        sortedRanks.release();
        sorted.release();
    }
}

size_t sortByRank(alias rankOf)(ref Ranking ranking, ChunkSlot[] chunks) {
    ranking.forget();
    return resortByRank!rankOf(ranking, chunks);
}

size_t resortByRank(alias rankOf)(ref Ranking ranking, ChunkSlot[] chunks) {
    foreach (chunk; chunks[ranking.ranks.length .. $]) {
        ranking.ranks.append(cast(ubyte) rankOf(chunk));
    }
    size_t[RANK_COUNT + 1] starts = 0;
    foreach (rank; ranking.ranks.slice()) {
        starts[rank + 1] += 1;
    }
    size_t firsts = starts[PLAYER_RANK + 1];
    foreach (rank; 1 .. RANK_COUNT + 1) {
        starts[rank] += starts[rank - 1];
    }
    ranking.sorted.resize(chunks.length);
    ranking.sortedRanks.resize(chunks.length);
    foreach (index, rank; ranking.ranks.slice()) {
        ranking.sorted.ptr[starts[rank]] = chunks[index];
        ranking.sortedRanks.ptr[starts[rank]] = rank;
        starts[rank] += 1;
    }
    memcpy(chunks.ptr, ranking.sorted.ptr, chunks.length * ChunkSlot.sizeof);
    memcpy(ranking.ranks.ptr, ranking.sortedRanks.ptr, chunks.length);
    return firsts;
}
