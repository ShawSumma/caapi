module check.crowns;

import core.stdc.stdlib : free;
import check.script : Script;
import base.array : Array;
import base.maybe : Maybe;
import client.growing : worldHost;
import client.hosting : PenFrame;
import client.structures : StructureHost;
import client.tilepaint : risenOf;
import client.tiles : TileHost, makeTileHost;
import common.graph : Graph;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.grounds : Risen;
import common.worldgen.horospheres : HorosphereId, ensureHorospheresAt;
import common.worldgen.measure : ensureMeasured;
import common.worldgen.structure : SiteFrame, frameOf, groundSite, moveToLevel, rootedCorner, siteOf;
import geometry.honeycomb : faces;
import plugins.arbor.arbor : Fork, firstDeck;
import plugins.arbor.crown : Crown, Life;
import plugins.canopy.plan : FLOOR_OVER, Perch;
import plugins.grounds.tags : TREE;
import plugins.turtle.turtle : Drawing, Turtle, WAYS, along;

struct Branch {
    Turtle at;
    Life life;
}

struct Grown {
    TileHost* host;
    HorosphereId tree;
    Crown crown;

    static Maybe!Grown near(ref Script world) {
        Graph* graph = &world.game.world.graph;
        uint slot = graph.slotOf(world.game.characterState.position.node).value;
        Maybe!Grown found;
        size_t count = graph.view.ensureHorospheresAt(slot).length;
        foreach (index; 0 .. count) {
            HorosphereId tree = graph.view.ensureHorospheresAt(slot)[index].horosphere;
            if (!found.exists && graph.horospheres.tagOf(tree) == TREE) {
                (*graph).ensureMeasured(tree);
                StructureHost* structures = worldHost(*graph);
                TileHost* host = makeTileHost(&structures.calls, structures.worlds);
                host.view = &graph.view();
                host.horosphere = tree;
                Risen risen = risenOf(*graph, tree, 0);
                found = Maybe!Grown.of(Grown(host, tree, Crown.over(&host.api, risen)));
            }
        }
        return found;
    }

    Turtle tiledFrom(Turtle vertex) const {
        GraphView* view = (cast(TileHost*) host).view;
        SiteFrame at = (*view).moveToLevel(frameOf(vertex.site), 0);
        uint owner = (*view).rootedCorner(at.node, at.corner).key.slot;
        return Turtle(vertex.api, siteOf(groundSite(owner, at.corner, at.corner.faces[0])));
    }

    int lowest() const {
        return firstDeck(crown);
    }

    Branch deck(int storey) const {
        Turtle at = crown.trunkAt(storey);
        return Branch(at, crown.lifeOf(at));
    }

    Fork forkOf(ref const Branch branch) const {
        return Fork.at(crown, cast(Turtle) branch.at, branch.life);
    }

    void addAbove(ref const Branch branch, ref Array!Branch found) const {
        foreach (way; WAYS) {
            Turtle there = along(cast(Turtle) branch.at, way).forward(1).rebased();
            Life life = crown.lifeOf(there);
            if (life.isAlive && !life.isTrunk && crown.lowerOf(there, life.vertex).value.vertex == branch.life.vertex) {
                found.append(Branch(tiledFrom(there), life));
            }
        }
    }

    Array!Branch branches(int storeys, uint generations) const {
        Array!Branch found;
        foreach (storey; lowest .. lowest + storeys) {
            found.append(deck(storey));
        }
        size_t index = 0;
        while (index < found.length) {
            Branch branch = found.ptr[index];
            if (branch.life.generation < generations) {
                addAbove(branch, found);
            }
            index += 1;
        }
        return found;
    }

    void release() {
        host.release();
        free(host);
    }
}

Position positionOf(ref Script world, Drawing pen) {
    PenFrame frame = PenFrame.fromPen(pen.pen);
    return world.game.world.graph.view.ensureNormalized(Position(world.game.world.graph.idAt(frame.node), frame.frame.as!float()));
}

Position overFloor(ref Script world, ref const Perch perch, double turn, double away, double over) {
    return positionOf(world, perch.seat.spot(turn, away, FLOOR_OVER + over));
}

Maybe!Branch branchWith(alias isWanted)(ref const Grown grown, int storeys, uint generations) {
    Array!Branch found = grown.branches(storeys, generations);
    Maybe!Branch wanted;
    size_t index = 0;
    while (index < found.length && !wanted.exists) {
        if (isWanted(grown, found.ptr[index])) {
            wanted = Maybe!Branch.of(found.ptr[index]);
        }
        index += 1;
    }
    found.release();
    return wanted;
}
