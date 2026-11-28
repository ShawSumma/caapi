module plugins.game.conditioning;

import core.stdc.math : expf, roundf;
import base.array : Array;
import base.numbers : clamped;
import base.units : Time;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND;
import plugins.api.content : ContentRef, Holder;
import plugins.game.game : Game;
import plugins.game.save : Reader, Remap, Section, Writer;

enum string CONDITIONING_SECTION = "game:conditioning";
enum uint WEIGHT_BANDS = 6;
enum float FIRST_BAND_WEIGHT = 0.2f;
enum float BAND_WIDTH = 0.4f;
enum Time CONDITIONING_BUILDS = Time(480);
enum Time CONDITIONING_DECAYS = Time(3600);
enum float HEAVY_FROM = 1.0f;
enum float HEAVIEST = 1.8f;
enum float HEAVY_MINING_SLOWING = 0.5f;
enum Time STRIP_LASTS = Time(600);
enum float STRIP_JUMP_SHARE = 0.8f;
enum string STRIP_WORN = "a motion strip is on: no turnsick, and a lower jump";

__gshared Array!float conditioningPaces;

void buildConditioning(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            conditioningPaces.append(cast(float) graph.number(ContentRef(node, Holder.node), "conditions"));
        }
    }
}

uint bandOf(float weight) {
    return cast(uint) clamped(roundf((weight - FIRST_BAND_WEIGHT) / BAND_WIDTH), 0.0f, cast(float)(WEIGHT_BANDS - 1));
}

struct Conditioning {
    float[WEIGHT_BANDS] levels = 0;
    Time stripLeft = Time(0);

    bool isStripWorn() const {
        return stripLeft > Time(0);
    }

    void wearOff(Time dt) {
        if (stripLeft > dt) {
            stripLeft = stripLeft - dt;
        } else {
            stripLeft = Time(0);
        }
    }

    float at(float weight) const {
        return levels[bandOf(weight)];
    }

    void decay(Time dt) {
        float kept = expf(-(dt / CONDITIONING_DECAYS).value);
        foreach (ref level; levels) {
            level *= kept;
        }
    }

    void build(float weight, float pace, Time dt) {
        uint band = bandOf(weight);
        float built = 1 - (1 - levels[band]) * expf(-pace * (dt / CONDITIONING_BUILDS).value);
        decay(dt);
        levels[band] = built;
    }

    float miningSlowing(float weight) const {
        return 1 + HEAVY_MINING_SLOWING * clamped((weight - HEAVY_FROM) / (HEAVIEST - HEAVY_FROM), 0.0f, 1.0f) * (1 - at(weight));
    }
}

void writeConditioning(ref const Game game, ref Writer writer) {
    writer.put(game.conditioning);
}

void readConditioning(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    Conditioning saved;
    if (reader.take(saved)) {
        game.conditioning = saved;
    }
}

immutable Section CONDITIONING = Section(CONDITIONING_SECTION, &writeConditioning, &readConditioning);
