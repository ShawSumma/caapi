module client.calls;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix, unitOf;
import common.view : GraphView;
import common.worldgen.horospheres : HorosphereId, ROOT;
import common.worldgen.api : Structure;
import common.worldgen.grounds : ClearingRule, Heights, PortRule, RoomEdge, SowRule, Tile;
import common.worldgen.tags : KindTag;

enum ulong SOW_SALT = 0x534F_574E_5F31;

struct SowCall {
    double odds = 0;
    Heights heights;
    SowRule rule;
    Array!ubyte ruleData;
    Structure structure;
    Array!ubyte data;
    KindTag ground;

    bool isRolled(ulong vertex) const {
        return unitOf(SplitMix(vertex ^ SOW_SALT).next()) < odds;
    }

    bool isSownOn(ref const GraphView view, HorosphereId over) const {
        if (ground.exists) {
            return over != ROOT && view.horospheres.tagOf(over) == ground;
        } else {
            return over == ROOT;
        }
    }

    void release() {
        ruleData.release();
        data.release();
    }
}

struct TileCall {
    Tile tile;
    Array!ubyte data;
}

struct RoomCall {
    RoomEdge rule;
    Array!ubyte data;
}

struct ClearingCall {
    ClearingRule rule;
    Array!ubyte data;
}

struct PortCall {
    KindTag ground;
    double most;
    PortRule rule;
    Array!ubyte data;
}

struct GroundCall {
    KindTag ground;
    TileCall call;
}

MaybeIndex!uint callOver(ref const Array!GroundCall calls, KindTag ground) {
    uint index = 0;
    while (index < calls.length && calls.ptr[index].ground != ground) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, calls.length);
}

struct TileCalls {
    TileCall root;
    TileCall vertex;
    Array!TileCall edges;
    Array!TileCall kinds;
    Array!PortCall ports;
    Array!GroundCall feet;
    Array!GroundCall crowns;
    Maybe!float edgeCeiling;
    Array!SowCall sowings;
    RoomCall room;
    ClearingCall clearing;

    bool hasRoot() const {
        return root.tile !is null;
    }

    bool hasEdge() const {
        return edges.length > 0;
    }

    MaybeIndex!uint footCallOf(KindTag ground) const {
        return callOver(feet, ground);
    }

    MaybeIndex!uint crownCallOf(KindTag ground) const {
        return callOver(crowns, ground);
    }

    MaybeIndex!uint portCallOf(KindTag ground) const {
        uint index = 0;
        while (index < ports.length && ports.ptr[index].ground != ground) {
            index += 1;
        }
        if (index < ports.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void release() {
        root.data.release();
        vertex.data.release();
        foreach (ref call; edges.slice()) {
            call.data.release();
        }
        edges.release();
        foreach (ref call; kinds.slice()) {
            call.data.release();
        }
        kinds.release();
        foreach (ref call; ports.slice()) {
            call.data.release();
        }
        ports.release();
        foreach (ref foot; feet.slice()) {
            foot.call.data.release();
        }
        feet.release();
        foreach (ref crown; crowns.slice()) {
            crown.call.data.release();
        }
        crowns.release();
        foreach (ref call; sowings.slice()) {
            call.release();
        }
        sowings.release();
        room.data.release();
        clearing.data.release();
    }
}
