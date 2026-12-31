module plugins.pharmacology.cycles;

import core.stdc.math : floor;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix, unitOf;
import base.units : Ratio, Time;
import common.material : Material;
import common.node : ChunkId;
import geometry.cube : Direction;
import plugins.pharmacology.breeding : Habits, livesOf;
import plugins.pharmacology.lifecells : recordAgeOf;
import plugins.pharmacology.living : GROWN_SECONDS, placeHashOf;
import plugins.pharmacology.state : pharmacy;
import plugins.session.game : Game;
import plugins.session.records : CUT_RECORD;

enum Ratio ALIVE_SHARE = Ratio(0.5f);
enum uint MOST_BED_PARENTS = 4;
enum ulong LIFE_SALT = 0x4C_4946_45;
enum ulong SPROUT_SALT = 0x5350_524F_5554;

enum Life : ubyte {
    dead,
    alive,
}

enum Rooted : ubyte {
    wild,
    planted,
}

struct Shape {
    uint cells;
    uint fruits;

    bool isFruitAt(uint depth) const {
        return (fruits & (1u << depth)) != 0;
    }
}

struct WildPlant {
    uint cell;
    Material species;
    Direction support;
    Time quickened;
    Shape shape;
    uint[MOST_BED_PARENTS] parents;
    uint parentCount;
}

struct WildBed {
    uint cell;
    Material species;
    Direction support;
    uint[MOST_BED_PARENTS] parents;
    uint parentCount;
    Time quickened;
}

struct WildBranched {
    uint cell;
    Material species;
    int rising;
}

struct WildChunk {
    Array!WildPlant plants;
    Array!WildBed beds;
    Array!WildBranched branched;
    float pace = 1;
    Ratio sprouting;

    void release() {
        plants.release();
        beds.release();
        branched.release();
    }
}

struct LifeCycle {
    long round;
    double share = 0;
}

struct Growing {
    Life life;
    Time age;
}

Time cycleTimeOf(ref const Habits habits, Material species) {
    return GROWN_SECONDS * (habits.livesOf(species) / ALIVE_SHARE.value);
}

Time lifeTimeOf(ref const Habits habits, Material species) {
    return GROWN_SECONDS * habits.livesOf(species);
}

double turnsOf(ref const Habits habits, ref const WildChunk wild, Material species, Time now, Time quickened) {
    return (cast(double) now.value * wild.pace + quickened.value) / habits.cycleTimeOf(species).value;
}

double phaseOf(ChunkId chunk, uint cell) {
    return unitOf(SplitMix(placeHashOf(chunk, cell) ^ LIFE_SALT).next());
}

LifeCycle cycleAt(double turns, double phase) {
    double round = floor(turns + phase);
    return LifeCycle(cast(long) round, turns + phase - round);
}

Life lifeOf(LifeCycle at) {
    if (at.share < ALIVE_SHARE.value) {
        return Life.alive;
    } else {
        return Life.dead;
    }
}

Time ageIn(ref const Habits habits, LifeCycle at, Material species) {
    return Time(cast(float)(at.share * habits.cycleTimeOf(species).value));
}

uint liveParentsOf(ref const WildChunk wild, ChunkId chunk, uint cell, const(uint)[] parents, LifeCycle at) {
    double began = at.round - phaseOf(chunk, cell);
    uint live = 0;
    foreach (parent; parents) {
        if (lifeOf(cycleAt(began, phaseOf(chunk, wild.plants.ptr[parent].cell))) == Life.alive) {
            live += 1;
        }
    }
    return live;
}

bool isSprouted(ref const WildChunk wild, ChunkId chunk, uint cell, const(uint)[] parents, LifeCycle at) {
    double draw = unitOf(SplitMix(placeHashOf(chunk, cell) ^ SPROUT_SALT ^ (cast(ulong) at.round * FIBONACCI_MULTIPLIER)).next());
    return lifeOf(at) == Life.alive && draw < wild.sprouting.value * liveParentsOf(wild, chunk, cell, parents, at);
}

LifeCycle bedCycleOf(ref const Habits habits, ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    return cycleAt(habits.turnsOf(wild, bed.species, now, bed.quickened), phaseOf(chunk, bed.cell));
}

Life bedLifeOf(ref const Habits habits, ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    if (isSprouted(wild, chunk, bed.cell, bed.parents[0 .. bed.parentCount], habits.bedCycleOf(wild, chunk, bed, now))) {
        return Life.alive;
    } else {
        return Life.dead;
    }
}

Growing bedGrowingOf(ref const Habits habits, ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    return Growing(habits.bedLifeOf(wild, chunk, bed, now), habits.ageIn(habits.bedCycleOf(wild, chunk, bed, now), bed.species));
}

LifeCycle plantCycleOf(ref const Habits habits, ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant, Time now) {
    return cycleAt(habits.turnsOf(wild, plant.species, now, plant.quickened), phaseOf(chunk, plant.cell));
}

Life plantLifeOf(ref const Habits habits, ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant, Time now) {
    return lifeOf(habits.plantCycleOf(wild, chunk, plant, now));
}

Growing hangingGrowingOf(ref Game game, ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant) {
    const(Habits)* habits = &game.pharmacy.habits;
    LifeCycle at = (*habits).plantCycleOf(wild, chunk, plant, game.time);
    Time age = (*habits).ageIn(at, plant.species);
    Maybe!Time cut = recordAgeOf(game, chunk, plant.cell, CUT_RECORD, wild.pace);
    if (!cut.exists) {
        return Growing(lifeOf(at), age);
    } else if (cut.value < age || !isSprouted(wild, chunk, plant.cell, plant.parents[0 .. plant.parentCount], at)) {
        return Growing(Life.dead, age);
    } else {
        return Growing(Life.alive, age);
    }
}
