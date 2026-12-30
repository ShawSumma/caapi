module common.worldgen.strokes;

import core.stdc.math : acoshf, atanhf, cosh, coshf, fabsf, sinh, sinhf, sqrtf, tanh;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe;
import base.numbers : higherOf;
import common.graph : ALL_FACES, NodeId, farthestFaceBeyond;
import common.traversal : MIRRORED_ORIGINS;
import common.view : GraphView;
import common.worldgen.blueprint : LaidBy, PaintOwner;
import common.material : Material;
import common.worldgen.site : Profile;
import geometry.honeycomb : FACE_COUNT, Face, NODE_RADIUS, exactMirror;
import geometry.lorentz : Motion, Point, Vec4;

enum float LEAF_CORE = 0.5f;
enum float LEAF_CORE_DENSITY = 0.95f;
enum float LEAF_EDGE_DENSITY = 0.3f;
enum float FRAME_SLACK = 1e-3f;

enum StrokeForm : ubyte {
    solid,
    leafy,
    built,
    filled,
    boxed,
    overgrown,
}

enum StrokeLayer : ubyte {
    underStructure,
    overStructure,
}

StrokeLayer layerOf(StrokeForm form) {
    final switch (form) {
        case StrokeForm.solid:
        case StrokeForm.leafy:
        case StrokeForm.filled:
            return StrokeLayer.underStructure;
        case StrokeForm.built:
        case StrokeForm.boxed:
        case StrokeForm.overgrown:
            return StrokeLayer.overStructure;
    }
}

bool isIntoAir(StrokeForm form) {
    final switch (form) {
        case StrokeForm.leafy:
        case StrokeForm.overgrown:
        case StrokeForm.filled:
            return true;
        case StrokeForm.solid:
        case StrokeForm.built:
        case StrokeForm.boxed:
            return false;
    }
}

struct BoxSection {
    float acrossLow = 0;
    float acrossHigh = 0;
    float upLow = 0;
    float upHigh = 0;

    float reach() const {
        float across = higherOf(fabsf(acrossLow), fabsf(acrossHigh));
        float up = higherOf(fabsf(upLow), fabsf(upHigh));
        return acoshf(coshf(across) * coshf(up));
    }
}

struct Stroke {
    Vec4!float start;
    Vec4!float along;
    float length;
    float coshLength;
    float sinhLength;
    float tanhLength;
    float startRadius;
    float endRadius;
    float coshReach;
    Material material;
    StrokeForm form;
    Vec4!float across;
    Vec4!float up;
    float[4] sinhBox = 0;
    Profile profile;
    LaidBy by;

    static Stroke make(Motion!double frame, double length, float startRadius, float endRadius, Material material, StrokeForm form, Profile profile = Profile.round) {
        Stroke made = between(frame.m.column(3), frame.m.column(2), length, startRadius, endRadius, material, form);
        made.profile = profile;
        return made;
    }

    static Stroke between(Vec4!double start, Vec4!double heading, double length, float startRadius, float endRadius, Material material, StrokeForm form) {
        float widest = higherOf(startRadius, endRadius);
        return Stroke(start.as!float(), heading.as!float(), cast(float) length, cast(float) cosh(length), cast(float) sinh(length), cast(float) tanh(length), startRadius, endRadius, coshf(widest), material, form);
    }

    static Stroke boxed(Motion!double frame, double length, BoxSection section, Material material) {
        Stroke made = make(frame, length, section.reach(), section.reach(), material, StrokeForm.boxed);
        made.across = frame.m.column(0).as!float();
        made.up = frame.m.column(1).as!float();
        made.sinhBox = [sinhf(section.acrossLow), sinhf(section.acrossHigh), sinhf(section.upLow), sinhf(section.upHigh)];
        return made;
    }

    Stroke moved(Motion!double motion) const {
        Stroke result = this;
        result.start = (motion * start.as!double()).as!float();
        result.along = (motion * along.as!double()).as!float();
        if (form == StrokeForm.boxed) {
            result.across = (motion * across.as!double()).as!float();
            result.up = (motion * up.as!double()).as!float();
        }
        return result;
    }

    bool isInBox(Vec4!float point) const {
        float a = -point.minkowski(start);
        float b = point.minkowski(along);
        float x = point.minkowski(across);
        float y = point.minkowski(up);
        return b > 0 && b < a * tanhLength && !(x < sinhBox[0]) && !(x > sinhBox[1]) && !(y < sinhBox[2]) && !(y > sinhBox[3]);
    }

    Vec4!double middle() const {
        double half = length / 2;
        return start.as!double() * cosh(half) + along.as!double() * sinh(half);
    }

    float reach() const {
        return higherOf(startRadius, endRadius);
    }

    bool isWithin(Vec4!float point, float distance) const {
        return coshDistanceTo(point) <= coshf(distance + reach());
    }

    bool mayBeWithin(Vec4!float point, float distance) const {
        return coshDistanceTo(point) <= coshf(distance + reach()) + FRAME_SLACK;
    }

    float coshDistanceTo(Vec4!float point) const {
        float a = -point.minkowski(start);
        float b = point.minkowski(along);
        if (b <= 0) {
            return a;
        } else if (b >= a * tanhLength) {
            return a * coshLength - b * sinhLength;
        } else {
            return sqrtf(a * a - b * b);
        }
    }

    float lengthTo(Vec4!float point) const {
        float a = -point.minkowski(start);
        float b = point.minkowski(along);
        if (b <= 0) {
            return 0;
        } else if (b >= a * tanhLength) {
            return length;
        } else {
            return atanhf(b / a);
        }
    }

    float radiusBeside(Vec4!float point) const {
        if (length > 0 && startRadius != endRadius) {
            return startRadius + (endRadius - startRadius) * lengthTo(point) / length;
        } else {
            return startRadius;
        }
    }

    bool holds(Vec4!float point, float roll) const {
        if (form == StrokeForm.boxed) {
            return isInBox(point);
        } else {
            final switch (profile) {
                case Profile.round:
                    return isInTube(point, roll);
                case Profile.domed:
                    return isInCut(point) && coshAside(point) <= coshf(startRadius * domeShare(lengthTo(point) / length));
                case Profile.capped:
                    return isInCut(point) && coshAside(point) <= coshf(radiusBeside(point));
            }
        }
    }

    bool isInCut(Vec4!float point) const {
        float a = -point.minkowski(start);
        float b = point.minkowski(along);
        return b > 0 && b < a * tanhLength;
    }

    float coshAside(Vec4!float point) const {
        float a = -point.minkowski(start);
        float b = point.minkowski(along);
        return sqrtf(a * a - b * b);
    }

    bool isInTube(Vec4!float point, float roll) const {
        float coshDistance = coshDistanceTo(point);
        if (coshDistance > coshReach) {
            return false;
        } else if (form != StrokeForm.leafy && form != StrokeForm.overgrown) {
            return startRadius == endRadius || coshDistance <= coshf(radiusBeside(point));
        } else {
            float depth = acoshf(higherOf(1.0f, coshDistance)) / radiusBeside(point);
            return depth <= 1 && roll < leafDensity(depth);
        }
    }
}

float domeShare(float along) {
    return sqrtf(higherOf(1 - along * along, 0.0f));
}

float leafDensity(float depth) {
    if (depth <= LEAF_CORE) {
        return LEAF_CORE_DENSITY;
    } else {
        return LEAF_CORE_DENSITY + (LEAF_EDGE_DENSITY - LEAF_CORE_DENSITY) * (depth - LEAF_CORE) / (1 - LEAF_CORE);
    }
}

struct StrokeVisit {
    uint slot;
    Motion!double motion;
}

struct StrokeRun {
    NodeId node;
    uint first;
    uint count;
}

struct StrokeReach {
    Motion!double motion;
    PaintOwner owner;
    uint run;
}

struct StrokeReached {
    NodeId node;
    Motion!double motion;
}

struct StrokeWalk {
    Array!StrokeVisit visits;
    Array!NodeId seen;

    void reach(ref GraphView view, uint node, Stroke stroke, ref Array!StrokeReached reached) {
        visits.clear();
        seen.clear();
        visits.append(view.ensureContaining(node, stroke.middle()));
        seen.append(view.idAt(visits.ptr[0].slot));
        float within = coshf(NODE_RADIUS + stroke.reach());
        size_t next = 0;
        while (next < visits.length) {
            StrokeVisit visit = visits.ptr[next];
            next += 1;
            Stroke moved = stroke.moved(visit.motion);
            if (moved.coshDistanceTo(Vec4!float.origin()) <= within) {
                reached.append(StrokeReached(view.idAt(visit.slot), visit.motion));
                foreach (index; 0 .. FACE_COUNT) {
                    Face side = cast(Face) index;
                    if (moved.coshDistanceTo(MIRRORED_ORIGINS[index]) <= within + FRAME_SLACK) {
                        uint beside = view.ensureNeighborSlot(visit.slot, side);
                        if (!isSeen(view.idAt(beside))) {
                            seen.append(view.idAt(beside));
                            visits.append(StrokeVisit(beside, side.exactMirror * visit.motion));
                        }
                    }
                }
            }
        }
    }

    bool isSeen(NodeId id) const {
        size_t index = 0;
        while (index < seen.length && seen.ptr[index] != id) {
            index += 1;
        }
        return index < seen.length;
    }

    void release() {
        visits.release();
        seen.release();
    }
}

struct Strokes {
    HashMap!(NodeId, uint) lists;
    Array!(Array!StrokeReach) reaches;
    Array!uint freeLists;
    Array!StrokeReached found;
    StrokeWalk walk;

    const(StrokeReach)[] reachesAt(NodeId id) const {
        const(uint)* found = lists.find(id);
        if (found is null) {
            return null;
        } else {
            return reaches.ptr[*found].slice();
        }
    }

    void add(ref GraphView view, PaintOwner owner, uint run, uint node, Stroke stroke, ref Array!NodeId reached) {
        found.clear();
        walk.reach(view, node, stroke, found);
        addReached(owner, run, found.slice(), reached);
    }

    void addReached(PaintOwner owner, uint run, const(StrokeReached)[] nodes, ref Array!NodeId reached) {
        foreach (ref node; nodes) {
            note(node.node, StrokeReach(node.motion, owner, run), reached);
        }
    }

    void note(NodeId id, StrokeReach reach, ref Array!NodeId reached) {
        Array!StrokeReach* list = &ensureList(id);
        if (!hasOwner(list.slice(), reach.owner)) {
            reached.append(id);
        }
        if (!hasRun(list.slice(), reach)) {
            list.append(reach);
        }
    }

    ref Array!StrokeReach ensureList(NodeId id) {
        const(uint)* found = lists.find(id);
        if (found !is null) {
            return reaches.ptr[*found];
        } else if (freeLists.length > 0) {
            freeLists.length -= 1;
            uint index = freeLists.ptr[freeLists.length];
            lists.insert(id, index);
            return reaches.ptr[index];
        } else {
            lists.insert(id, cast(uint) reaches.length);
            reaches.append(Array!StrokeReach.init);
            return reaches.ptr[reaches.length - 1];
        }
    }

    void remove(NodeId id, PaintOwner owner) {
        const(uint)* found = lists.find(id);
        if (found !is null) {
            uint index = *found;
            Array!StrokeReach* list = &reaches.ptr[index];
            size_t kept = 0;
            foreach (reach; list.slice()) {
                if (reach.owner != owner) {
                    list.ptr[kept] = reach;
                    kept += 1;
                }
            }
            list.length = kept;
            if (kept == 0) {
                list.release();
                lists.remove(id);
                freeLists.append(index);
            }
        }
    }

    void release() {
        foreach (ref list; reaches.slice()) {
            list.release();
        }
        lists.release();
        reaches.release();
        freeLists.release();
        found.release();
        walk.release();
    }
}

bool hasOwner(const(StrokeReach)[] list, PaintOwner owner) {
    size_t index = 0;
    while (index < list.length && list[index].owner != owner) {
        index += 1;
    }
    return index < list.length;
}

bool hasRun(const(StrokeReach)[] list, ref const StrokeReach reach) {
    size_t index = 0;
    while (index < list.length && !(list[index].owner == reach.owner && list[index].run == reach.run)) {
        index += 1;
    }
    return index < list.length;
}

struct PlacedStroke {
    uint node;
    Stroke stroke;
}

PlacedStroke placedStroke(ref GraphView view, uint node, Motion!double frame, double length, float startRadius, float endRadius, Material material, StrokeForm form, Profile profile = Profile.round) {
    StrokeVisit home = homeOf(view, node, frame, length);
    return PlacedStroke(home.slot, Stroke.make((home.motion * frame).orthonormalized(), length, startRadius, endRadius, material, form, profile));
}

PlacedStroke placedBox(ref GraphView view, uint node, Motion!double frame, double length, BoxSection section, Material material) {
    StrokeVisit home = homeOf(view, node, frame, length);
    return PlacedStroke(home.slot, Stroke.boxed((home.motion * frame).orthonormalized(), length, section, material));
}

StrokeVisit homeOf(ref GraphView view, uint node, Motion!double frame, double length) {
    double half = length / 2;
    Vec4!double middle = frame.m.column(3) * cosh(half) + frame.m.column(2) * sinh(half);
    return view.ensureContaining(node, middle);
}

StrokeVisit ensureContaining(ref GraphView view, uint node, Vec4!double point) {
    StrokeVisit visit = StrokeVisit(node, Motion!double.identity());
    Maybe!Face face = farthestFaceBeyond(Point!float(point.as!float()), ALL_FACES);
    while (face.exists) {
        visit = StrokeVisit(view.ensureNeighborSlot(visit.slot, face.value), face.value.exactMirror * visit.motion);
        face = farthestFaceBeyond(Point!float((visit.motion * point).as!float()), ALL_FACES);
    }
    return visit;
}
