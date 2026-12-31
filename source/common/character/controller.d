module common.character.controller;

import core.stdc.math : acosf, atanhf, ceilf, cosf, expf, fabsf, sinf, sqrtf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf;
import base.units : Blocks, Length, Ratio, Speed, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cappedTo, cross, dot, magnitude, minus, negated, plus, projectedOntoPlane, rejectAlong, scaled;
import common.character.features : CellProbe, Features, NearestCell, Overlap, Surroundings, visitCells;
import common.character.sweep : Capsule, Contact, ContactPlane, LEAST_CREASE_SINE, SectionRank, Sweep, isSameDirection, sectionCenters;
import common.graph : Graph;
import common.node : ChunkLayout;
import common.perception : Bend;
import common.position : Position;
import common.settings : CharacterConfig;
import common.worldgen.gravity : Bearing, Gravity, Hold, Standing, gravityAt, isGravityKnown;
import common.worldgen.structure : edgeCells, edgeLength, nodeToNode;
import base.flags : Flags;
import common.worldgen.site : Spin;
import geometry.lorentz : Motion, Point;

enum uint MOST_CONTACT_PLANES = 5;
enum uint MOST_SLIDE_PLANES = MOST_CONTACT_PLANES + 1;
enum float MOST_INPUT_LENGTH = 1.0f;
enum uint MOST_GRIP_SECTIONS = 64;
enum float EASED_BACK = 0.9999f;

enum Keeping : ubyte {
    none,
    holding,
    leaving,
}

enum Grip : ubyte {
    free,
    holding,
}

enum Shift : ubyte {
    none,
    held,
    toward,
    away,
}

struct GravityShift {
    Vec3!float up = Vec3!float(0, 1, 0);
    Position target;
    Shift kind;
}

Gravity shifted(ref const Graph graph, Gravity world, ref const GravityShift shift, Position position) {
    final switch (shift.kind) {
        case Shift.none:
            return world;
        case Shift.held:
            return Gravity(shift.up, world.strength, Hold.shifted);
        case Shift.toward:
        case Shift.away:
            Maybe!(Vec3!float) way = graph.wayTo(position, shift.target);
            if (!way.exists) {
                return world;
            } else if (shift.kind == Shift.toward) {
                return Gravity(way.value.negated, world.strength, Hold.shifted);
            } else {
                return Gravity(way.value, world.strength, Hold.shifted);
            }
    }
}

Maybe!(Vec3!float) wayTo(ref const Graph graph, Position from, Position to) {
    MaybeIndex!uint here = graph.slotOf(from.node);
    MaybeIndex!uint there = graph.slotOf(to.node);
    if (!here.exists || !there.exists) {
        return Maybe!(Vec3!float).init;
    } else {
        Point!float seen = from.local.inverse() * graph.ownView.nodeToNode(there.value, here.value) * to.local * Point!float.origin();
        Vec3!float toward = seen.v.spatial();
        float length = toward.magnitude;
        if (!(length > 0)) {
            return Maybe!(Vec3!float).init;
        } else {
            return Maybe!(Vec3!float).of(toward.scaled(1.0f / length));
        }
    }
}

enum MovementMode : ubyte {
    walk,
    fly,
    noclip,
}

enum Jump : ubyte {
    none,
    pressed,
}

enum Kick : ubyte {
    unable,
    able,
}

enum Footing : ubyte {
    airborne,
    grounded,
}

enum SlideKind : ubyte {
    move,
    settle,
}

enum SkinRule : ubyte {
    ignore,
    restore,
}

enum SlideMark : ubyte {
    landed,
    obstructed,
    climbing,
}

struct CharacterInput {
    Vec3!float movement = Vec3!float(0, 0, 0);
    MovementMode mode;
    Jump jump;
    float rise = 0;
    Kick kick;
}

struct Stepped {
    Length traveled;
    uint stalls;
    uint kicks;

    bool isStalled() const {
        return stalls > 0;
    }
}

Length regionReach(ref const CharacterConfig character) {
    return character.halfHeight + character.radius * 2.0f + character.skin * 2.0f;
}

Maybe!(Vec3!float) liftFrom(ref const Features features, Capsule capsule, Length most) {
    Vec3!float[MOST_GRIP_SECTIONS] storage;
    if (!features.isAnyBuried(sectionCenters(capsule, ZERO_VECTOR, storage[]))) {
        return Maybe!(Vec3!float).of(ZERO_VECTOR);
    } else {
        float feet = capsule.halfHeight + capsule.skin;
        Maybe!float ground = features.highestGround(capsule.axis, -feet, most.value - feet);
        if (!ground.exists) {
            return Maybe!(Vec3!float).init;
        } else {
            Vec3!float lift = capsule.axis.scaled(ground.value + feet);
            if (features.isAnyBuried(sectionCenters(capsule, lift, storage[]))) {
                return Maybe!(Vec3!float).init;
            } else {
                return Maybe!(Vec3!float).of(lift);
            }
        }
    }
}

struct CharacterState {
    Position position;
    Vec3!float velocity = Vec3!float(0, 0, 0);
    Vec3!float groundNormal = Vec3!float(0, 1, 0);
    Vec3!float up = Vec3!float(0, 1, 0);
    Vec3!float pull = Vec3!float(0, 1, 0);
    Footing footing;
    Hold hold;
    Spin spin;
    GravityShift shift;
    Grip grip;
    Length climbed;
    Blocks bent;
    Maybe!(Vec3!float) held;
    Keeping keeping;

    bool isOnGround() const {
        return footing == Footing.grounded;
    }

    Bearing bearing() const {
        Bearing made = Bearing(held);
        if (!held.exists) {
            made.up = Maybe!(Vec3!float).of(up);
        }
        if (isOnGround) {
            made.standing = Standing.afoot;
        }
        return made;
    }

    Gravity eased(Gravity there, ref const CharacterConfig character, Time dt) {
        Gravity made = there;
        if (there.hold == Hold.kept) {
            keeping = Keeping.holding;
        } else if (keeping != Keeping.none && up.dot(there.up) > EASED_BACK) {
            keeping = Keeping.none;
        } else if (keeping != Keeping.none) {
            keeping = Keeping.leaving;
            made.up = turnedToward(up, there.up, (character.upEaseRate * dt).value);
        }
        held = Maybe!(Vec3!float).of(made.up);
        return made;
    }

    Length mostLift(ref const CharacterConfig character, ref const ChunkLayout layout) const {
        return edgeLength(layout) * (higherOf(character.bend.farthest().value, bent.value) / edgeCells(layout.dimension));
    }

    Length collisionReach(ref const CharacterConfig character, ref const ChunkLayout layout) const {
        return regionReach(character) + mostLift(character, layout) * 2.0f;
    }

    Vec3!float freed(ref const CharacterConfig character, ref const Graph graph, ref Features features) {
        Length most = mostLift(character, graph.layout);
        if (most.value == 0) {
            return ZERO_VECTOR;
        } else {
            Maybe!(Vec3!float) lift = features.liftFrom(Capsule(up, character.radius.value, character.halfHeight.value, character.skin.value), most);
            if (lift.exists) {
                bent = character.bend.farthest();
                return lift.value;
            } else {
                bent = Blocks(0);
                features.begin(character.solid, Bend.init);
                visitCells(graph, position, regionReach(character), features);
                return ZERO_VECTOR;
            }
        }
    }

    Stepped runStep(ref const CharacterConfig character, ref const Graph graph, CharacterInput input, Time step) {
        uint substeps = higherOf(cast(uint) ceilf((speedBound(character, input.mode, step) * step / character.radius).value), 1u);
        Time dt = step / cast(float) substeps;
        Stepped stepped;
        Features features;
        Vec3!float movement = input.movement;
        foreach (_; 0 .. substeps) {
            Gravity gravity = Gravity(up, 0);
            if (graph.isGravityKnown(graph.slotOf(position.node).value)) {
                gravity = eased(graph.gravityAt(position, bearing()), character, dt);
            }
            gravity = graph.shifted(gravity, shift, position);
            Vec3!float turned = up;
            if (gravity.hold == Hold.declared || gravity.strength >= character.leastTurningGravity.value) {
                turned = turnedToward(up, gravity.up, (character.upTurnRate * dt).value);
            }
            Vec3!float pivot = turned.minus(up).scaled((character.halfHeight - character.radius).value);
            if (up.dot(gravity.up) < 0) {
                pivot = pivot.negated;
            }
            movement = rotatedBetween(movement, up, turned);
            Vec3!float halfway = turned.plus(turned.minus(up).scaled(0.5f));
            input.movement = rotatedBetween(movement, turned, halfway.scaled(1.0f / halfway.magnitude));
            if (isOnGround) {
                velocity = rotatedBetween(velocity, up, turned);
            }
            up = turned;
            pull = gravity.up.scaled(gravity.strength);
            hold = gravity.hold;
            spin = gravity.spin;
            Vec3!float offset = ZERO_VECTOR;
            if (input.mode == MovementMode.noclip) {
                offset = noclipStep(character, input, dt);
            } else {
                Vec3!float[MOST_GRIP_SECTIONS] storage;
                features.begin(character.solid, character.bend);
                Surroundings around = Surroundings(&features, vineSearch(character, storage[]));
                visitCells(graph, position, collisionReach(character, graph.layout), around);
                if (features.isLoaded) {
                    Vec3!float free = freed(character, graph, features);
                    Mover mover = Mover.make(character, features, up, stepRiseAhead(character, graph, input));
                    Vec3!float pivoted = mover.slide(free, pivot, ZERO_VECTOR, SlideKind.move, PlaneSet.init).position;
                    if (input.mode == MovementMode.fly) {
                        offset = flyStep(mover, pivoted, input, dt);
                    } else {
                        offset = walkStep(mover, pivoted, input, dt, around.vine, stepped);
                    }
                } else {
                    velocity = ZERO_VECTOR;
                    stepped.stalls += 1;
                }
            }
            input.jump = Jump.none;
            stepped.traveled = stepped.traveled + Length(offset.magnitude);
            position = graph.movedBy(position, offset);
        }
        features.release();
        return stepped;
    }

    NearestCell vineSearch(ref const CharacterConfig character, Vec3!float[] storage) const {
        Capsule capsule = Capsule(up, character.radius.value, character.halfHeight.value, character.skin.value);
        return NearestCell(sectionCenters(capsule, ZERO_VECTOR, storage), character.climbable, (character.radius + character.gripReach).value, character.radius.value);
    }

    Maybe!(Vec3!float) vineOf(ref const CharacterConfig character, ref const Graph graph) const {
        Vec3!float[MOST_GRIP_SECTIONS] storage;
        NearestCell vine = vineSearch(character, storage[]);
        visitCells(graph, position, regionReach(character), vine);
        return vine.nearest;
    }

    Grip gripOf(ref const CharacterConfig character, ref const Graph graph) const {
        if (grip == Grip.holding && vineOf(character, graph).exists) {
            return Grip.holding;
        } else {
            return Grip.free;
        }
    }

    Length stepRiseAhead(ref const CharacterConfig character, ref const Graph graph, CharacterInput input) const {
        Vec3!float level = input.movement.rejectAlong(up);
        float length = level.magnitude;
        if (input.mode != MovementMode.walk || length == 0) {
            return Length(0);
        } else {
            Vec3!float ahead = level.scaled((character.radius + character.skin).value / length).minus(up.scaled((character.halfHeight - character.radius).value));
            CellProbe probe;
            visitCells(graph, Position(position.node, position.local * Motion!float.shift(ahead)), Length(0), probe);
            if (probe.cell.exists) {
                return Length(probe.cell.value.heightAlong(up) * character.stepHeight.value) + character.skin;
            } else {
                return Length(0);
            }
        }
    }

    Speed speedBound(ref const CharacterConfig character, MovementMode mode, Time dt) const {
        if (mode == MovementMode.fly) {
            return character.flySpeed;
        } else if (mode == MovementMode.walk) {
            return Speed(velocity.magnitude) + character.walkSpeed + character.jumpSpeed + character.gravity * dt;
        } else {
            return character.noclipSpeed;
        }
    }

    Vec3!float noclipStep(ref const CharacterConfig character, CharacterInput input, Time dt) {
        velocity = input.movement.cappedTo(MOST_INPUT_LENGTH).scaled(character.noclipSpeed.value);
        footing = Footing.airborne;
        grip = Grip.free;
        return velocity.scaled(dt.value);
    }

    Vec3!float flyStep(ref const Mover mover, Vec3!float at, CharacterInput input, Time dt) {
        Vec3!float flyVelocity = input.movement.cappedTo(MOST_INPUT_LENGTH).scaled(mover.character.flySpeed.value);
        Slide moved = mover.slide(at, flyVelocity.scaled(dt.value), flyVelocity, SlideKind.move, PlaneSet.init);
        velocity = moved.velocity;
        footing = Footing.airborne;
        grip = Grip.free;
        return moved.position;
    }

    bool isFloating(ref const CharacterConfig character) const {
        return hold == Hold.declared && pull.magnitude < character.floatingBelow.value;
    }

    Vec3!float walkStep(ref const Mover mover, Vec3!float at, CharacterInput input, Time dt, ref const NearestCell vine, ref Stepped stepped) {
        Vec3!float wish = input.movement.cappedTo(MOST_INPUT_LENGTH).rejectAlong(mover.up);
        if (!isOnGround) {
            climbed = Length(0);
        }
        if (isFloating(mover.character) && (!isOnGround || input.rise > 0)) {
            grip = Grip.free;
            return floatMove(mover, at, wish.plus(mover.up.scaled(input.rise)).cappedTo(MOST_INPUT_LENGTH), dt);
        } else if (isFloating(mover.character)) {
            grip = Grip.free;
            return groundMove(mover, at, walkedOn(wish.scaled(mover.character.walkSpeed.value), groundNormal, mover.up), dt);
        } else if (isOnGround && input.jump == Jump.pressed) {
            velocity = alongGround(velocity, groundNormal).plus(mover.up.scaled(mover.character.jumpSpeed.value));
            footing = Footing.airborne;
            grip = Grip.free;
            return unsupportedMove(mover, at, wish, dt);
        } else if (grip == Grip.holding && vine.nearest.exists && input.jump == Jump.pressed) {
            velocity = velocity.rejectAlong(mover.up).plus(mover.up.scaled(mover.character.jumpSpeed.value));
            grip = Grip.free;
            return unsupportedMove(mover, at, wish, dt);
        } else if (isHeld(mover, vine, wish, input.rise) && (grip == Grip.holding || !isOnGround || input.rise > 0)) {
            grip = Grip.holding;
            return climbMove(mover, at, wish.plus(mover.up.scaled(input.rise)).cappedTo(MOST_INPUT_LENGTH), dt);
        } else if (isOnGround) {
            grip = Grip.free;
            return groundMove(mover, at, walkedOn(wish.scaled(mover.character.walkSpeed.value), groundNormal, mover.up), dt);
        } else if (input.jump == Jump.pressed && input.kick == Kick.able && input.movement.magnitude == 0) {
            grip = Grip.free;
            if (kickOff(mover, at)) {
                stepped.kicks += 1;
            }
            return unsupportedMove(mover, at, wish, dt);
        } else {
            grip = Grip.free;
            return unsupportedMove(mover, at, wish, dt);
        }
    }

    bool isHeld(ref const Mover mover, ref const NearestCell vine, Vec3!float wish, float rise) const {
        if (!vine.nearest.exists) {
            return false;
        } else if (grip == Grip.holding) {
            return true;
        } else {
            return isHoldingOn(mover, vine, wish, rise);
        }
    }

    bool kickOff(ref const Mover mover, Vec3!float at) {
        Maybe!(Vec3!float) wall = mover.wallBeside(at);
        if (wall.exists) {
            float rising = higherOf(velocity.dot(mover.up), 0.0f);
            velocity = velocity.rejectAlong(mover.up).rejectAlong(wall.value).plus(wall.value.scaled(mover.character.jumpSpeed.value)).plus(mover.up.scaled(rising));
        }
        return wall.exists;
    }

    Vec3!float floatMove(ref const Mover mover, Vec3!float at, Vec3!float wish, Time dt) {
        if (wish.magnitude > 0 && mover.isWithinGrip(at)) {
            Vec3!float wanted = wish.scaled(mover.character.walkSpeed.value);
            velocity = wanted.plus(velocity.minus(wanted).scaled(expf(-(mover.character.walkResponse * dt).value)));
        }
        Vec3!float fallen = velocity.minus(pull.scaled((mover.character.gravity * dt).value));
        return settled(mover.slide(at, velocity.plus(fallen).scaled(0.5f * dt.value), fallen, SlideKind.move, PlaneSet.init));
    }

    Vec3!float settled(Slide moved) {
        velocity = moved.velocity;
        footing = Footing.airborne;
        if (moved.hasLanded) {
            footing = Footing.grounded;
            groundNormal = moved.groundNormal;
        }
        return moved.position;
    }

    Vec3!float climbMove(ref const Mover mover, Vec3!float at, Vec3!float wish, Time dt) {
        Vec3!float wanted = wish.scaled(mover.character.walkSpeed.value);
        velocity = wanted.plus(velocity.minus(wanted).scaled(expf(-(mover.character.walkResponse * dt).value)));
        return settled(mover.slide(at, velocity.scaled(dt.value), velocity, SlideKind.move, PlaneSet.init));
    }

    Vec3!float steered(ref const Mover mover, Vec3!float wish, Time dt) const {
        Vec3!float across = velocity.rejectAlong(mover.up);
        Vec3!float pushed = across.plus(wish.scaled((mover.character.steering * dt).value));
        return velocity.minus(across).plus(pushed.cappedTo(higherOf(across.magnitude, mover.character.walkSpeed.value)));
    }

    Vec3!float groundMove(ref const Mover mover, Vec3!float at, Vec3!float walking, Time dt) {
        float decay = expf(-(mover.character.walkResponse * dt).value);
        Vec3!float lag = turnedOnto(velocity, groundNormal, mover.up).minus(walking);
        Vec3!float reached = walking.plus(lag.scaled(decay));
        Vec3!float displacement = walking.scaled(dt.value).plus(lag.scaled((Ratio(1.0f - decay) / mover.character.walkResponse).value));
        PlaneSet ground;
        ground.add(ContactPlane(groundNormal, 0));
        Slide moved = mover.steppedOver(at, displacement, reached, mover.slide(at, displacement, reached, SlideKind.move, ground), climbed);
        velocity = moved.velocity;
        if (moved.isClimbing) {
            climbed = climbed + Length(higherOf(moved.position.minus(at).dot(mover.up), mover.character.skin.value));
            return moved.position;
        } else {
            climbed = Length(0);
            Slide probe = mover.settle(moved.position, mover.character.skin);
            if (probe.hasLanded) {
                footing = Footing.grounded;
                groundNormal = probe.groundNormal;
                if (!moved.isObstructed) {
                    velocity = turnedOnto(reached, groundNormal, mover.up);
                }
                return probe.position;
            } else {
                footing = Footing.airborne;
                return moved.position;
            }
        }
    }

    Vec3!float unsupportedMove(ref const Mover mover, Vec3!float at, Vec3!float wish, Time dt) {
        velocity = steered(mover, wish, dt);
        Vec3!float fallen = velocity.minus(pull.scaled((mover.character.gravity * dt).value));
        Vec3!float displacement = velocity.plus(fallen).scaled(0.5f * dt.value);
        return settled(mover.slide(at, displacement, fallen, SlideKind.move, PlaneSet.init));
    }
}

Position movedBy(ref const Graph graph, Position start, Vec3!float klein) {
    float length = klein.magnitude;
    if (length == 0) {
        return start;
    } else {
        Motion!float step = Motion!float.shift(klein.scaled(atanhf(length) / length));
        return graph.normalized(Position(start.node, (start.local * step).orthonormalized()));
    }
}

Vec3!float turnedToward(Vec3!float from, Vec3!float to, float most) {
    float angle = acosf(clamped(from.dot(to), -1.0f, 1.0f));
    if (angle <= most) {
        return to;
    } else {
        Vec3!float axis = from.cross(to);
        if (axis.magnitude == 0) {
            axis = from.cross(perpendicularTo(from));
        }
        Vec3!float side = axis.scaled(1.0f / axis.magnitude).cross(from);
        Vec3!float rotated = from.scaled(cosf(most)).plus(side.scaled(sinf(most)));
        return rotated.scaled(1.0f / rotated.magnitude);
    }
}

Vec3!float rotatedBetween(Vec3!float v, Vec3!float from, Vec3!float to) {
    Vec3!float axis = from.cross(to);
    float sine = axis.magnitude;
    if (sine == 0) {
        return v;
    } else {
        Vec3!float unitAxis = axis.scaled(1.0f / sine);
        float cosine = from.dot(to);
        return v.scaled(cosine).plus(unitAxis.cross(v).scaled(sine)).plus(unitAxis.scaled(unitAxis.dot(v) * (1.0f - cosine)));
    }
}

Vec3!float perpendicularTo(Vec3!float direction) {
    if (fabsf(direction.x) < fabsf(direction.y)) {
        return Vec3!float(1, 0, 0);
    } else {
        return Vec3!float(0, 1, 0);
    }
}

bool isHoldingOn(ref const Mover mover, ref const NearestCell vine, Vec3!float wish, float rise) {
    if (!vine.nearest.exists) {
        return false;
    } else if (vine.overlap == Overlap.inside && rise != 0) {
        return true;
    } else if (vine.nearest.value.rejectAlong(mover.up).magnitude < mover.character.radius.value) {
        return wish.magnitude > 0 || rise != 0;
    } else {
        return wish.dot(vine.nearest.value.rejectAlong(mover.up)) > 0;
    }
}

Vec3!float alongGround(Vec3!float wish, Vec3!float normal) {
    return wish.minus(normal.scaled(wish.dot(normal)));
}

Vec3!float walkedOn(Vec3!float wish, Vec3!float normal, Vec3!float up) {
    Vec3!float along = wish.minus(up.scaled(wish.dot(normal) / normal.dot(up)));
    float length = along.magnitude;
    if (length == 0 || wish.dot(normal) >= 0) {
        return along;
    } else {
        return along.scaled(wish.magnitude / length);
    }
}

Vec3!float turnedOnto(Vec3!float velocity, Vec3!float normal, Vec3!float up) {
    Vec3!float level = velocity.rejectAlong(up);
    float length = level.magnitude;
    if (length == 0 || velocity.dot(up) <= 0) {
        return walkedOn(level, normal, up);
    } else {
        return walkedOn(level.scaled(velocity.magnitude / length), normal, up);
    }
}

struct Mover {
    const(Features)* features;
    Capsule capsule;
    CharacterConfig character;
    Vec3!float up;
    Length stepRise;

    static Mover make(ref const CharacterConfig character, ref const Features features, Vec3!float up, Length stepRise) {
        return Mover(&features, Capsule(up, character.radius.value, character.halfHeight.value, character.skin.value), character, up, stepRise);
    }

    Vec3!float[4] levelWays() const {
        Vec3!float aside = perpendicularTo(up).rejectAlong(up);
        Vec3!float first = aside.scaled(1.0f / aside.magnitude);
        Vec3!float second = up.cross(first);
        return [first, first.negated, second, second.negated];
    }

    bool isWithinGrip(Vec3!float at) const {
        Vec3!float[4] level = levelWays();
        Vec3!float[6] ways = [up, up.negated, level[0], level[1], level[2], level[3]];
        PlaneSet none;
        size_t index = 0;
        while (index < ways.length && !Sweep.fromCapsule(*features, capsule, at, ways[index].scaled(character.gripReach.value), none.slice()).contact.exists) {
            index += 1;
        }
        return index < ways.length;
    }

    Maybe!(Vec3!float) wallBeside(Vec3!float at) const {
        Vec3!float[4] ways = levelWays();
        PlaneSet none;
        Maybe!(Vec3!float) found;
        foreach (way; ways) {
            Sweep sweep = Sweep.fromCapsule(*features, capsule, at, way.scaled(character.gripReach.value), none.slice());
            if (!found.exists && sweep.contact.exists && fabsf(sweep.contact.value.normal.dot(up)) < character.leastSupportCosine) {
                Vec3!float level = sweep.contact.value.normal.rejectAlong(up);
                found = Maybe!(Vec3!float).of(level.scaled(1.0f / level.magnitude));
            }
        }
        return found;
    }

    Slide settle(Vec3!float start, Length distance) const {
        return slide(start, up.negated.scaled(distance.value), ZERO_VECTOR, SlideKind.settle, PlaneSet.init);
    }

    bool isClimbOpen(Vec3!float start, Vec3!float displacement, ref const Slide walked, Length climbed) const {
        if (climbed.value > 0) {
            return climbed.value < stepRise.value;
        } else {
            return isStepClear(start, displacement, walked);
        }
    }

    Slide steppedOver(Vec3!float start, Vec3!float displacement, Vec3!float velocity, Slide walked, Length climbed) const {
        float length = displacement.magnitude;
        if (!walked.isObstructed || stepRise.value == 0 || length == 0 || !isClimbOpen(start, displacement, walked, climbed)) {
            return walked;
        } else {
            Slide raised = slide(start, up.scaled(length), ZERO_VECTOR, SlideKind.move, PlaneSet.init);
            Vec3!float across = slide(raised.position, displacement, ZERO_VECTOR, SlideKind.move, PlaneSet.init).position;
            Slide lowered = settle(across, Length(raised.position.minus(start).dot(up)) + character.skin);
            if (lowered.hasLanded && lowered.position.minus(walked.position).dot(up) > character.skin.value) {
                return Slide(lowered.position, velocity, lowered.groundNormal, Flags!SlideMark.of(SlideMark.landed));
            } else {
                return Slide(across, velocity, ZERO_VECTOR, Flags!SlideMark.of(SlideMark.climbing));
            }
        }
    }

    bool isStepClear(Vec3!float start, Vec3!float displacement, ref const Slide walked) const {
        float length = displacement.magnitude;
        float lean = fabsf(walked.wallNormal.dot(up));
        float stride = higherOf(length, (character.radius + character.skin).value + stepRise.value * lean / sqrtf(1.0f - lean * lean));
        Slide raised = slide(start, up.scaled(stepRise.value), ZERO_VECTOR, SlideKind.move, PlaneSet.init);
        Length lift = Length(raised.position.minus(start).dot(up)) + character.skin;
        Vec3!float reach = displacement.scaled(stride / length);
        Slide across = slide(raised.position, reach, ZERO_VECTOR, SlideKind.move, PlaneSet.init);
        Slide lowered = settle(across.position, lift);
        return lowered.hasLanded && lowered.position.minus(walked.position).dot(up) > character.skin.value && lowered.position.minus(start).dot(reach) > walked.position.minus(start).dot(reach);
    }

    Slide slide(Vec3!float start, Vec3!float displacement, Vec3!float velocity, SlideKind kind, PlaneSet planes) const {
        return slideFrom(Slide(start, velocity), planes, restored(planes, displacement), kind, MOST_CONTACT_PLANES);
    }

    Vec3!float restored(ref const PlaneSet planes, Vec3!float displacement) const {
        return clipToPlanes(planes.slice(), displacement, SkinRule.restore).cappedTo(displacement.magnitude + character.radius.value);
    }

    Slide slideFrom(Slide current, PlaneSet planes, Vec3!float remaining, SlideKind kind, uint contactsLeft) const {
        if (contactsLeft == 0) {
            return current;
        } else {
            Sweep sweep = Sweep.fromCapsule(*features, capsule, current.position, remaining, planes.slice());
            Slide moved = current;
            moved.position = current.position.plus(sweep.displacement);
            if (sweep.contact.exists) {
                return slideAfterContact(moved, planes, remaining, kind, sweep, contactsLeft - 1);
            } else {
                return moved;
            }
        }
    }

    Slide slideAfterContact(Slide current, PlaneSet planes, Vec3!float remaining, SlideKind kind, ref const Sweep sweep, uint contactsLeft) const {
        Vec3!float shortened = remaining.scaled(1.0f - sweep.displacement.magnitude / remaining.magnitude);
        Slide contacted = current;
        PlaneSet clipping = planes;
        Contact contact = sweep.contact.value;
        clipping.add(ContactPlane(contact.normal, character.skin.value - contact.gap));
        Vec3!float rest = shortened;
        if (shortened.dot(up) < 0 && contact.rank == SectionRank.lowest && contact.normal.dot(up) >= character.leastSupportCosine) {
            contacted.marks.set(SlideMark.landed);
            contacted.groundNormal = contact.normal;
            contacted.velocity = clipToPlanes(clipping.slice(), current.velocity.rejectAlong(up), SkinRule.ignore);
            rest = landedRemainder(shortened, kind);
        } else {
            if (contact.normal.dot(up) < character.leastSupportCosine && !contacted.isObstructed) {
                contacted.wallNormal = contact.normal;
            }
            if (contact.normal.dot(up) < character.leastSupportCosine) {
                contacted.marks.set(SlideMark.obstructed);
            }
            contacted.velocity = clipToPlanes(clipping.slice(), current.velocity, SkinRule.ignore);
        }
        return slideFrom(contacted, clipping, restored(clipping, rest), kind, contactsLeft);
    }

    Vec3!float landedRemainder(Vec3!float remaining, SlideKind kind) const {
        if (kind == SlideKind.settle) {
            return ZERO_VECTOR;
        } else {
            return remaining.rejectAlong(up);
        }
    }
}

struct PlaneSet {
    ContactPlane[MOST_SLIDE_PLANES] planes;
    uint count;

    const(ContactPlane)[] slice() const {
        return planes[0 .. count];
    }

    size_t mergeIndex(ContactPlane plane) const {
        size_t index = 0;
        while (index < count && !isSameDirection(planes[index].normal, plane.normal)) {
            index += 1;
        }
        return index;
    }

    void add(ContactPlane plane) {
        size_t index = mergeIndex(plane);
        if (index < count) {
            planes[index] = ContactPlane(plane.normal, higherOf(planes[index].separation, plane.separation));
        } else if (count < MOST_SLIDE_PLANES) {
            planes[count] = plane;
            count += 1;
        }
    }
}

struct Slide {
    Vec3!float position = Vec3!float(0, 0, 0);
    Vec3!float velocity = Vec3!float(0, 0, 0);
    Vec3!float groundNormal = Vec3!float(0, 0, 0);
    Flags!SlideMark marks;
    Vec3!float wallNormal = Vec3!float(0, 0, 0);

    bool hasLanded() const {
        return marks.has(SlideMark.landed);
    }

    bool isObstructed() const {
        return marks.has(SlideMark.obstructed);
    }

    bool isClimbing() const {
        return marks.has(SlideMark.climbing);
    }
}

float target(ContactPlane plane, SkinRule skin) {
    if (skin == SkinRule.restore) {
        return plane.separation;
    } else {
        return 0;
    }
}

bool isSatisfyingPlanes(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin, size_t skipA, size_t skipB) {
    size_t k = 0;
    while (k < planes.length && (k == skipA || k == skipB || !(v.dot(planes[k].normal) < target(planes[k], skin)))) {
        k += 1;
    }
    return k == planes.length;
}

Vec3!float planeCandidate(ContactPlane plane, Vec3!float v, SkinRule skin) {
    return v.projectedOntoPlane(plane.normal, plane.normal, target(plane, skin));
}

bool isPlaneClip(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin, size_t i) {
    return v.dot(planes[i].normal) < target(planes[i], skin) && isSatisfyingPlanes(planes, planeCandidate(planes[i], v, skin), skin, i, i);
}

float creaseSine(const(ContactPlane)[] planes, size_t i, size_t j) {
    return planes[i].normal.cross(planes[j].normal).magnitude;
}

Vec3!float creaseCandidate(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin, size_t i, size_t j) {
    Vec3!float crease = planes[i].normal.cross(planes[j].normal);
    float sine = crease.magnitude;
    Vec3!float line = crease.scaled(1.0f / sine);
    float cosine = planes[i].normal.dot(planes[j].normal);
    float determinant = sine * sine;
    float targetI = target(planes[i], skin);
    float targetJ = target(planes[j], skin);
    float alongI = (targetI - cosine * targetJ) / determinant;
    float alongJ = (targetJ - cosine * targetI) / determinant;
    return line.scaled(v.dot(line)).plus(planes[i].normal.scaled(alongI).plus(planes[j].normal.scaled(alongJ)));
}

bool isCreaseClip(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin, size_t i, size_t j) {
    return j > i && creaseSine(planes, i, j) >= LEAST_CREASE_SINE && isSatisfyingPlanes(planes, creaseCandidate(planes, v, skin, i, j), skin, i, j);
}

Maybe!(Vec3!float) clipToCrease(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin) {
    size_t n = planes.length;
    size_t pair = 0;
    while (pair < n * n && !isCreaseClip(planes, v, skin, pair / n, pair % n)) {
        pair += 1;
    }
    if (pair < n * n) {
        return Maybe!(Vec3!float).of(creaseCandidate(planes, v, skin, pair / n, pair % n));
    } else {
        return Maybe!(Vec3!float).init;
    }
}

Maybe!(Vec3!float) clipToPlane(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin) {
    size_t index = 0;
    while (index < planes.length && !isPlaneClip(planes, v, skin, index)) {
        index += 1;
    }
    if (index < planes.length) {
        return Maybe!(Vec3!float).of(planeCandidate(planes[index], v, skin));
    } else {
        return clipToCrease(planes, v, skin);
    }
}

Vec3!float clipToPlanes(const(ContactPlane)[] planes, Vec3!float v, SkinRule skin) {
    if (isSatisfyingPlanes(planes, v, skin, planes.length, planes.length)) {
        return v;
    } else {
        Maybe!(Vec3!float) clip = clipToPlane(planes, v, skin);
        if (clip.exists) {
            return clip.value;
        } else if (skin == SkinRule.restore) {
            return clipToPlanes(planes, v, SkinRule.ignore);
        } else {
            return ZERO_VECTOR;
        }
    }
}
