module app.scripts.terrain;

import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : PLAIN_RELIEF, TALL_RELIEF;
import base.numbers : higherOf, lowerOf;
import base.splitmix : SplitMix;
import common.graph : Graph;
import common.worldgen.climate : Climate;
import core.stdc.math : fabs;
import geometry.honeycomb : FACE_COUNT, Face;

enum uint SHAPE_WALKS = 2000;
enum uint SHAPE_WALK_STEPS = 20;
enum ulong SHAPE_SALT = 0x53_4841_5045;
enum double LEAST_PLAIN_SHARE = 0.2;
enum double LEAST_TALL_SHARE = 0.03;

void terrainShape(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SplitMix rng = SplitMix(SHAPE_SALT);
    uint plains = 0;
    uint mountains = 0;
    uint valleys = 0;
    float highest = 0;
    float lowest = 0;
    foreach (_; 0 .. SHAPE_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. SHAPE_WALK_STEPS) {
            slot = graph.view.ensureNeighborSlot(slot, cast(Face)(rng.next() % FACE_COUNT));
        }
        float relief = graph.view.ensureState(slot).climate.climate(world.game.loaded.palette).relief;
        highest = higherOf(highest, relief);
        lowest = lowerOf(lowest, relief);
        if (fabs(relief) < PLAIN_RELIEF) {
            plains += 1;
        } else if (relief > TALL_RELIEF) {
            mountains += 1;
        } else if (relief < -TALL_RELIEF) {
            valleys += 1;
        }
    }
    double level = LEAST_PLAIN_SHARE * SHAPE_WALKS;
    double tall = LEAST_TALL_SHARE * SHAPE_WALKS;
    world.claim(Topic.climate, "The default world's ground has plains, mountains and valleys: away from where it starts much of it lies nearly level, and some stands high above that or drops deep below it.", plains > level && mountains > tall && valleys > tall, Measure.of("places sampled", SHAPE_WALKS), Measure.of("nearly level", plains), Measure.of("high", mountains), Measure.of("deep", valleys), Measure.of("highest relief", highest), Measure.of("lowest relief", lowest));
}

void terrainClimate(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SplitMix rng = SplitMix(SHAPE_SALT);
    double highWarmth = 0;
    double plainWarmth = 0;
    uint high = 0;
    uint plain = 0;
    double beside = 0;
    double apart = 0;
    Climate previous = graph.view.ensureState(graph.anchorSlot).climate.climate(world.game.loaded.palette);
    foreach (_; 0 .. SHAPE_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. SHAPE_WALK_STEPS) {
            slot = graph.view.ensureNeighborSlot(slot, cast(Face)(rng.next() % FACE_COUNT));
        }
        Climate here = graph.view.ensureState(slot).climate.climate(world.game.loaded.palette);
        Climate next = graph.view.ensureState(graph.view.ensureNeighborSlot(slot, Face.first)).climate.climate(world.game.loaded.palette);
        beside += fabs(here.wetness - next.wetness) + fabs(here.heat - next.heat);
        apart += fabs(here.wetness - previous.wetness) + fabs(here.heat - previous.heat);
        previous = here;
        if (here.relief > TALL_RELIEF) {
            highWarmth += here.warmth(world.game.loaded.palette);
            high += 1;
        } else if (fabs(here.relief) < PLAIN_RELIEF) {
            plainWarmth += here.warmth(world.game.loaded.palette);
            plain += 1;
        }
    }
    world.check(high > 0 && plain > 0, "the sample holds no high ground or no plain");
    if (!world.isFailed) {
        world.claim(Topic.climate, "It is colder on the heights: among sampled places, those standing high are colder on average than the plains.", highWarmth / high < plainWarmth / plain, Measure.of("high places", high), Measure.of("their mean warmth", highWarmth / high), Measure.of("plains", plain), Measure.of("their mean warmth", plainWarmth / plain));
        world.claim(Topic.climate, "Climate changes gradually: the heat and wetness of two cells side by side differ far less than those of two places chosen apart.", beside * 2 < apart, Measure.of("places sampled", SHAPE_WALKS), Measure.of("mean difference side by side", beside / SHAPE_WALKS), Measure.of("mean difference apart", apart / SHAPE_WALKS));
    }
}
