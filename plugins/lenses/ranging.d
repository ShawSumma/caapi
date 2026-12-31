module plugins.lenses.ranging;

import core.stdc.math : atanhf, cosh, sinh, sqrt, tanhf;
import base.array : Array;
import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Length;
import common.raycast.graph : GraphCastHit;
import plugins.crafting.facts : Facts;
import plugins.crafting.items : Item, wareItem;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.lenses.gliding : ZOOM_REACH;
import plugins.session.game : Game;

enum uint RANGING_AXES = 4;
enum string NOTHING_RANGED = "There is nothing in range.";

struct Rangefinder {
    Item item;
    Length baseline;
}

void buildRanging(ref const Facts facts, ref Array!Rangefinder rangefinders) {
    foreach (index, ref ware; facts.wares.slice()) {
        if (ware.baseline > 0) {
            rangefinders.append(Rangefinder(wareItem(cast(uint) index), Length(ware.baseline)));
        }
    }
}

Maybe!Length baselineOf(const(Rangefinder)[] rangefinders, Item item) {
    size_t index = 0;
    while (index < rangefinders.length && rangefinders[index].item != item) {
        index += 1;
    }
    if (index < rangefinders.length) {
        return Maybe!Length.of(rangefinders[index].baseline);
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
    Maybe!Length baseline = game.tables.rangefinders.slice().baselineOf(game.inventory.held());
    if (!baseline.exists) {
        return false;
    } else {
        Maybe!GraphCastHit hit = game.world.castViewRay(tanhf(ZOOM_REACH.value));
        if (!hit.exists) {
            game.write(0, NOTHING_RANGED);
        } else {
            char[NOTE_CAPACITY] buffer;
            game.write(0, printed(buffer[], "Distance: %.0f blocks, if space were flat.", cast(double)(flatRange(baseline.value, Length(atanhf(hit.value.tanhDistance))) / game.blockLength()).value));
        }
        return true;
    }
}
