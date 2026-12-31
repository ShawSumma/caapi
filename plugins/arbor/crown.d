module plugins.arbor.crown;

import core.stdc.math : cosh, floor, sinh;
import base.maybe : Maybe;
import common.worldgen.api : Api;
import common.worldgen.grounds : MemoKind, Risen;
import common.worldgen.site : Site, SitePart;
import plugins.grounds.tags : TREE;
import plugins.tree.tree : rollsApart;
import plugins.turtle.seat : cellOf;
import plugins.turtle.turtle : Drawing, FULL_TURN, HALF_TURN, QUARTER_TURN, Turtle, WAYS, Way, along, between, higherOf, mixed, roll;

enum double CROWN_EDGES = 0.42;
enum double ON_AXIS = 0.5;
enum double LEAST_FALL = 2;
enum double LEAST_OVER_LAND = 18;
enum double FROM_TRUNK = 0.75;
enum double FIRST_SURVIVES = 0.95;
enum double SURVIVES = 0.74;
enum double OUTER_SURVIVES = 0.45;
enum double INNER_EDGES = 2.5;
enum int RAINBOW_STOREY = 2;
enum double RAINBOW_TURN = 90;
enum double TREADS_A_TURN = 20;
enum double STAIR_AT_RAINBOW = -110;
enum double STAIR_UNDER = 45;
enum double STAIR_HALF = 40;
enum double LEAST_LEAN = 1;
enum double MOST_LEAN = 4;
enum double TRUNK_LIMB = 3.2;
enum double FIRST_LIMB = 2.6;
enum double LIMB_THINS = 0.87;
enum double THINNEST = 1.4;
enum uint KEPT_LIVES = 1 << 11;
enum ulong LIFE_SALT = 0x4C49_4645;
enum ulong NEAR_SALT = 0x4E45_4152;
enum ulong LEAN_SALT = 0x4C45_414E;

enum Living : ubyte {
    unknown,
    dead,
    alive,
}

struct Life {
    ulong vertex;
    uint generation;
    Living living;

    bool isAlive() const {
        return living == Living.alive;
    }

    bool isTrunk() const {
        return isAlive && generation == 0;
    }

    double girth() const {
        if (generation == 0) {
            return TRUNK_LIMB;
        } else {
            double made = FIRST_LIMB;
            foreach (_; 1 .. generation) {
                made *= LIMB_THINS;
            }
            return higherOf(made, THINNEST);
        }
    }
}

struct Lives {
    Life[KEPT_LIVES] items;
}

struct Lower {
    Way way;
    ulong vertex;
}

double stairTurnAt(int storey) {
    return STAIR_AT_RAINBOW + (storey - RAINBOW_STOREY) * EDGE_TURN;
}

enum double EDGE_CELLS = 24;
enum double EDGE_TURN = EDGE_CELLS * FULL_TURN / TREADS_A_TURN - FULL_TURN;

Drawing toward(Drawing open, Way way) {
    final switch (way) {
        case Way.zPlus:
            return open;
        case Way.zMinus:
            return open.turn(HALF_TURN, 0);
        case Way.xPlus:
            return open.turn(QUARTER_TURN, 0);
        case Way.xMinus:
            return open.turn(-QUARTER_TURN, 0);
        case Way.yPlus:
            return open.turn(0, QUARTER_TURN);
        case Way.yMinus:
            return open.turn(0, -QUARTER_TURN);
    }
}

struct Knot {
    Drawing joint;
    double altitude = 0;
    Life life;
}

struct Crown {
    const(Api)* api;
    Site foot;
    int ground;
    double cell = 0;
    int edge;

    static Crown over(const(Api)* api, ref const Risen risen) {
        Turtle foot = Turtle(api, risen.foot);
        return Crown(api, risen.foot, risen.ground, cellOf(foot), foot.edgeCells());
    }

    Turtle trunkAt(int storey) const {
        return Turtle(api, foot).pitchUp().forward(storey).rebased();
    }

    int storeyOf(Drawing pen) const {
        return cast(int) floor(pen.height() / edge + 0.5);
    }

    bool isOver(Drawing pen) const {
        return sinh(pen.fromFoot() * cell) <= cosh(pen.height() * cell) * sinh(CROWN_EDGES * edge * cell);
    }

    Maybe!Lower lowerOf(Turtle at, ulong vertex) const {
        double height = at.openPen().height();
        Maybe!Lower found;
        ulong least = 0;
        foreach (way; WAYS) {
            Turtle next = along(at, way).forward(1);
            Drawing there = next.openPen();
            if (there.height() < height - LEAST_FALL && isOver(there)) {
                ulong other = next.probeHash(SitePart.vertex);
                ulong rank = mixed(vertex, other);
                if (there.fromFoot() < ON_AXIS && roll(vertex, NEAR_SALT) < FROM_TRUNK) {
                    rank = 0;
                }
                if (!found.exists || rank < least) {
                    least = rank;
                    found = Maybe!Lower.of(Lower(way, other));
                }
            }
        }
        return found;
    }

    bool hasRoomAt(int storey, ulong vertex) const {
        Turtle trunk = trunkAt(storey);
        Turtle[4] sides = [trunk.pitchDown(), trunk.right(), trunk.pitchUp(), trunk.left()];
        size_t side = 0;
        while (side < sides.length && sides[side].forward(1).probeHash(SitePart.vertex) != vertex) {
            side += 1;
        }
        if (side == sides.length) {
            return false;
        } else {
            double turn = side * QUARTER_TURN;
            double under = stairTurnAt(storey) - STAIR_UNDER;
            return rollsApart(turn, under) > STAIR_HALF && !(storey <= RAINBOW_STOREY && turn == RAINBOW_TURN) && storey * edge - ground >= LEAST_OVER_LAND;
        }
    }

    Life lifeOf(Turtle at) const {
        Lives* kept = cast(Lives*) api.memo(api, TREE, MemoKind.of!Lives);
        ulong vertex = at.probeHash(SitePart.vertex);
        Life* known = &kept.items[vertex % KEPT_LIVES];
        if (known.living != Living.unknown && known.vertex == vertex) {
            return *known;
        } else {
            Life made = grownAt(at, vertex);
            kept.items[vertex % KEPT_LIVES] = made;
            return made;
        }
    }

    double oddsAt(double aside) const {
        if (aside < edge + ON_AXIS) {
            return FIRST_SURVIVES;
        } else if (aside < INNER_EDGES * edge) {
            return SURVIVES;
        } else {
            return OUTER_SURVIVES;
        }
    }

    Life grownAt(Turtle at, ulong vertex) const {
        Life dead = Life(vertex, 0, Living.dead);
        Drawing open = at.openPen();
        if (open.fromFoot() < ON_AXIS) {
            return Life(vertex, 0, Living.alive);
        } else if (!(open.height() > 0) || !isOver(open)) {
            return dead;
        } else if (!(roll(vertex, LIFE_SALT) < oddsAt(open.fromFoot()))) {
            return dead;
        } else {
            Maybe!Lower lower = lowerOf(at, vertex);
            if (!lower.exists) {
                return dead;
            } else {
                Turtle below = along(at, lower.value.way).forward(1).rebased();
                Life bearing = lifeOf(below);
                if (!bearing.isAlive || (bearing.isTrunk && !hasRoomAt(storeyOf(below.openPen()), vertex))) {
                    return dead;
                } else {
                    return Life(vertex, bearing.generation + 1, Living.alive);
                }
            }
        }
    }

    Way leanOf(Turtle at) const {
        Way strongest = WAYS[0];
        ulong most = 0;
        foreach (way; WAYS) {
            ulong strength = mixed(along(at, way).forward(1).probeHash(SitePart.vertex), LEAN_SALT);
            if (strength > most) {
                most = strength;
                strongest = way;
            }
        }
        return strongest;
    }

    Knot knotAt(Turtle at, Drawing open, Life life) const {
        Drawing joint = open;
        if (!life.isTrunk) {
            joint = toward(open, leanOf(at)).forward(between(life.vertex, LEAN_SALT, LEAST_LEAN, MOST_LEAN));
        }
        return Knot(joint, joint.height(), life);
    }
}
