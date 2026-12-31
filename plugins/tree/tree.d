module plugins.tree.tree;

import core.stdc.math : fabs, fmod;
import common.material : Material;
import common.worldgen.grounds : Heights;
import common.worldgen.site : Limb, Profile;
import plugins.turtle.turtle : Drawing, FULL_TURN, clamped;

enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

enum Rooting : ubyte {
    inLand,
    inBuilt,
}

struct Painter {
    Drawing pen;
    Rooting rooting;

    double unit() const {
        return pen.rollUnit();
    }

    Painter forward(double cells) const {
        return Painter(pen.forward(cells), rooting);
    }

    Painter rolled(double degrees) const {
        return Painter(pen.roll(degrees), rooting);
    }

    Painter tilted(double degrees) const {
        return Painter(pen.turn(0, degrees), rooting);
    }

    Painter wandered(double yaw, double pitch) const {
        return Painter(pen.turn(yaw, pitch), rooting);
    }

    Painter steered(double elevation, double rate) const {
        return Painter(pen.lift(clamped(elevation - pen.rise(), -rate, rate)), rooting);
    }

    Painter limb(Material material, double cells, double from, double to) const {
        final switch (rooting) {
            case Rooting.inLand:
                return Painter(pen.limb(material, cells, from, to), rooting);
            case Rooting.inBuilt:
                return Painter(pen.limbBuilt(material, cells, from, to), rooting);
        }
    }

    void leafy(Material material, double cells, double radius) const {
        Limb leaves = Limb.leafy;
        if (rooting == Rooting.inBuilt) {
            leaves = Limb.overgrown;
        }
        pen.api.limb(pen.api, pen.pen, material, cells, radius, radius, leaves, Profile.round);
    }

    Painter begun(double length, double radius) const {
        return this;
    }

    Painter deeper() const {
        return this;
    }
}

double rollsApart(double one, double other) {
    double apart = fmod(fabs(one - other), FULL_TURN);
    if (apart > FULL_TURN / 2) {
        return FULL_TURN - apart;
    } else {
        return apart;
    }
}
