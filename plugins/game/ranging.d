module plugins.game.ranging;

import core.stdc.math : atanhf, cosh, sinh, sqrt, tanhf;
import base.array : Array;
import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Length;
import common.content.graph : ContentGraph;
import common.raycast.graph : GraphCastHit;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.items : Item, WARE_KIND, itemOfNode;
import plugins.game.game : Game, NOTE_CAPACITY, ZOOM_REACH;

enum uint RANGING_AXES = 4;
enum string NOTHING_RANGED = "the rangefinder finds nothing to range on";

struct Rangefinder {
    Item item;
    Length baseline;
}

__gshared Array!Rangefinder rangefinders;

void buildRanging(ref ContentGraph graph) {
    rangefinders.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, WARE_KIND) && graph.number(ContentRef(node, Holder.node), "baseline") > 0) {
            rangefinders.append(Rangefinder(itemOfNode(node).value, Length(cast(float) graph.number(ContentRef(node, Holder.node), "baseline"))));
        }
    }
}

Maybe!Length baselineOf(Item item) {
    size_t index = 0;
    while (index < rangefinders.length && rangefinders.ptr[index].item != item) {
        index += 1;
    }
    if (index < rangefinders.length) {
        return Maybe!Length.of(rangefinders.ptr[index].baseline);
    } else {
        return Maybe!Length.init;
    }
}

double lorentzProduct(ref const double[RANGING_AXES] a, ref const double[RANGING_AXES] b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2] - a[3] * b[3];
}

double[RANGING_AXES] sightFrom(ref const double[RANGING_AXES] eye, ref const double[RANGING_AXES] seen) {
    double along = lorentzProduct(eye, seen);
    double[RANGING_AXES] sight;
    foreach (axis; 0 .. RANGING_AXES) {
        sight[axis] = seen[axis] + along * eye[axis];
    }
    return sight;
}

Length flatRange(Length baseline, Length distance) {
    double[RANGING_AXES] first = [0, 0, 0, 1];
    double[RANGING_AXES] second = [sinh(cast(double) baseline.value), 0, 0, cosh(cast(double) baseline.value)];
    double[RANGING_AXES] target = [0, 0, -sinh(cast(double) distance.value), cosh(cast(double) distance.value)];
    double[RANGING_AXES] back = sightFrom(second, first);
    double[RANGING_AXES] ahead = sightFrom(second, target);
    double cosine = lorentzProduct(back, ahead) / sqrt(lorentzProduct(back, back) * lorentzProduct(ahead, ahead));
    double tangent = sqrt(1 - cosine * cosine) / cosine;
    return Length(cast(float)(baseline.value * tangent));
}

bool takeRange(ref Game game) {
    Maybe!Length baseline = baselineOf(game.inventory.held());
    if (!baseline.exists) {
        return false;
    } else {
        Maybe!GraphCastHit hit = game.world.castViewRay(tanhf(ZOOM_REACH.value));
        if (!hit.exists) {
            game.write(0, NOTHING_RANGED);
        } else {
            char[NOTE_CAPACITY] buffer;
            game.write(0, printed(buffer[], "range %.2f, by two eyes %.2f apart and the rule for flat ground", cast(double) flatRange(baseline.value, Length(atanhf(hit.value.tanhDistance))).value, cast(double) baseline.value.value));
        }
        return true;
    }
}
