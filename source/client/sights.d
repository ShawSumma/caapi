module client.sights;

import core.stdc.math : floorf;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, magnitude;
import client.structures : KeptSight, StructureHost, ensureRisingTag, probeRelief;
import common.character.controller : movedBy;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.horospheres : HorosphereId, ROOT, ensureHorosphereOver, ensureHorospheresAt, ensureNeighbors;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, ensureSiteHash, ensureSiteOrigin, forwarded, frameOf, moveToLevel, rootSite, siteOf, sitePlacement, turnSite;
import geometry.honeycomb : Face;
import geometry.lorentz : Motion, Point;
import plugins.api.api : HorosphereForm, KindTag, Material, Sight, SightKind, Sighting, Site, SitePart, Spot, Turn;
import plugins.api.flags : Flags;

enum uint MOST_SOUGHT_CORNERS = 6561;
enum uint MOST_CORNERS_OF_A_GROUND = 243;
enum float BESIDE_CELLS = 10;
enum float OVER_CELLS = 3;

enum Arrival : ubyte {
    beside,
    upon,
    below,
}

struct Arrived {
    Position stand;
    Position toward;
    Site column;
    float height = 0;
}

struct Probed {
    Maybe!Arrived found;
    uint corners;
}

struct VertexHash {
    ulong bits;

    size_t toHash() const {
        return cast(size_t) bits;
    }
}

struct Corners {
    Array!SiteFrame sites;
    HashMap!(VertexHash, Present) seen;
    size_t next;

    static Corners from(ref GraphView view, SiteFrame start) {
        Corners made;
        made.keep(view, start);
        return made;
    }

    void keep(ref GraphView view, SiteFrame site) {
        SiteFrame level = view.moveToLevel(site, 0);
        VertexHash hash = VertexHash(view.ensureSiteHash(level, SitePart.vertex));
        if (seen.find(hash) is null) {
            seen.insert(hash, Present.init);
            sites.append(level);
        }
    }

    bool hasNext() const {
        return next < sites.length;
    }

    SiteFrame ensureNext(ref GraphView view) {
        SiteFrame site = sites.ptr[next];
        next += 1;
        foreach (neighbor; view.ensureNeighbors(site)) {
            keep(view, neighbor);
        }
        return site;
    }

    void release() {
        sites.release();
        seen.release();
    }
}

StructureHost* sightHostOf(ref Graph graph) {
    return cast(StructureHost*) graph.structures.grower.context;
}

uint sightCount(ref const Graph graph) {
    if (graph.structures.grower.context is null) {
        return 0;
    } else {
        return cast(uint)(cast(const(StructureHost)*) graph.structures.grower.context).sights.length;
    }
}

ref const(Sight) sightAt(ref const Graph graph, uint index) {
    return (cast(const(StructureHost)*) graph.structures.grower.context).sights.ptr[index].declared;
}

Maybe!HorosphereForm formOf(ref const Graph graph, KindTag tag) {
    size_t index = 0;
    while (index < graph.horospheres.kinds.length && KindTag.of(graph.horospheres.kinds.ptr[index].tag) != tag) {
        index += 1;
    }
    if (index < graph.horospheres.kinds.length) {
        return Maybe!HorosphereForm.of(graph.horospheres.kinds.ptr[index].form);
    } else {
        return Maybe!HorosphereForm.init;
    }
}

Flags!Arrival groundArrivals(ref const Graph graph, ref const Sight sight) {
    Maybe!HorosphereForm form = formOf(graph, sight.ground);
    Flags!Arrival offered;
    if (form.exists) {
        final switch (form.value) {
            case HorosphereForm.terrain:
            case HorosphereForm.solid:
            case HorosphereForm.bare:
                offered.set(Arrival.beside);
                offered.set(Arrival.upon);
                break;
            case HorosphereForm.upright:
            case HorosphereForm.sunken:
                offered.set(Arrival.beside);
                break;
            case HorosphereForm.hanging:
                offered.set(Arrival.upon);
                break;
            case HorosphereForm.dropped:
                break;
        }
        if (sight.below != Material.none) {
            offered.set(Arrival.below);
        }
    }
    return offered;
}

Flags!Arrival arrivalsOf(ref const Graph graph, uint index) {
    const(Sight)* sight = &sightAt(graph, index);
    final switch (sight.kind) {
        case SightKind.place:
        case SightKind.sought:
            Flags!Arrival only;
            only.set(Arrival.beside);
            return only;
        case SightKind.ground:
            return groundArrivals(graph, *sight);
    }
}

Position ensureSpot(ref Graph graph, SiteFrame site, Spot spot) {
    int cells = edgeCells(graph.layout.dimension);
    int edges = cast(int) floorf(spot.z / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(site, edges), 0);
    Point!float point = sitePlacement(near, graph.layout) * columnPoint(graph.layout, ColumnSpot(spot.x, spot.y, spot.z - edges * cells));
    return graph.ensureNormalized(Position(graph.idAt(near.node), Motion!float.shiftTo(point)));
}

Arrived ensureArrived(ref Graph graph, ref const Sighting seen) {
    SiteFrame site = frameOf(seen.site);
    return Arrived(ensureSpot(graph, site, seen.stand), ensureSpot(graph, site, seen.toward), seen.site);
}

Arrived ensureBeside(ref Graph graph, SiteFrame corner, HorosphereId over, Arrival arrival) {
    float height = cast(float) graph.view.probeRelief(siteOf(corner), over) + OVER_CELLS;
    SiteFrame up = graph.view.turnSite(corner, Turn.pitchUp);
    Spot middle = Spot(0, 0, height);
    Spot stand = Spot(BESIDE_CELLS, BESIDE_CELLS, height);
    final switch (arrival) {
        case Arrival.beside:
        case Arrival.upon:
            return Arrived(ensureSpot(graph, up, stand), ensureSpot(graph, up, middle), siteOf(up), height);
        case Arrival.below:
            return Arrived(ensureSpot(graph, up, middle), ensureSpot(graph, up, middle), siteOf(up), height);
    }
}

Arrived ensureAtGround(ref Graph graph, SiteFrame corner, HorosphereId over, Arrival arrival) {
    final switch (arrival) {
        case Arrival.beside:
        case Arrival.below:
            return ensureBeside(graph, corner, over, arrival);
        case Arrival.upon:
            SiteFrame level = graph.view.moveToLevel(corner, 0);
            HorosphereId risen = graph.view.ensureHorosphereOver(level.node, level.corner, over).value;
            return ensureBeside(graph, graph.horospheres.horosphere(risen).foot, risen, arrival);
    }
}

void searchGround(ref Graph graph, SiteFrame start, HorosphereId over, KindTag ground, Arrival arrival, uint most, ref Probed probed) {
    Corners corners = Corners.from(graph.view, start);
    uint looked = 0;
    while (!probed.found.exists && looked < most && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        looked += 1;
        probed.corners += 1;
        if (graph.view.ensureRisingTag(siteOf(corner), over) == ground) {
            probed.found = Maybe!Arrived.of(ensureAtGround(graph, corner, over, arrival));
        }
    }
    corners.release();
}

void searchOverGrounds(ref Graph graph, ref const Sight sight, Arrival arrival, ref Probed probed) {
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    while (!probed.found.exists && probed.corners < MOST_SOUGHT_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        probed.corners += 1;
        if (graph.view.ensureRisingTag(siteOf(corner), ROOT) == sight.over) {
            Maybe!HorosphereId parent = graph.view.ensureHorosphereOver(corner.node, corner.corner, ROOT);
            if (parent.exists) {
                searchGround(graph, graph.horospheres.horosphere(parent.value).foot, parent.value, sight.ground, arrival, MOST_CORNERS_OF_A_GROUND, probed);
            }
        }
    }
    corners.release();
}

void searchRule(ref Graph graph, StructureHost* host, ref const KeptSight kept, ref Probed probed) {
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    while (!probed.found.exists && probed.corners < MOST_SOUGHT_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        probed.corners += 1;
        Sighting seen;
        host.rules += 1;
        bool matched = kept.declared.rule(&host.api, siteOf(corner), &seen, kept.data.ptr);
        host.rules -= 1;
        host.takeRefusal();
        if (matched) {
            ensureGrownAlong(graph, seen);
            probed.found = Maybe!Arrived.of(ensureArrived(graph, seen));
        }
    }
    corners.release();
}

void ensureGrownAlong(ref Graph graph, ref const Sighting seen) {
    foreach (ref leg; seen.legs[0 .. seen.legCount]) {
        SiteFrame at = frameOf(leg.from);
        foreach (step; 0 .. leg.edges + 1) {
            graph.view.ensureHorospheresAt(graph.view.ensureSiteOrigin(at).key.slot);
            graph.view.ensureHorospheresAt(at.node);
            at = forwarded(at, 1);
        }
    }
}

Probed probeSight(ref Graph graph, uint index, Arrival arrival) {
    StructureHost* host = sightHostOf(graph);
    host.builder.graph = &graph;
    KeptSight* kept = &host.sights.ptr[index];
    Probed probed;
    final switch (kept.declared.kind) {
        case SightKind.place:
            probed.found = Maybe!Arrived.of(ensureArrived(graph, kept.declared.at));
            break;
        case SightKind.ground:
            if (kept.declared.over.exists) {
                searchOverGrounds(graph, kept.declared, arrival, probed);
            } else {
                searchGround(graph, rootSite(graph.anchorSlot), ROOT, kept.declared.ground, arrival, MOST_SOUGHT_CORNERS, probed);
            }
            break;
        case SightKind.sought:
            searchRule(graph, host, *kept, probed);
            break;
    }
    return probed;
}

struct NearestBlock {
    Material wanted;
    Maybe!(Vec3!float) nearest;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z)) == wanted) {
                            Vec3!float center = frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).center();
                            if (!nearest.exists || center.magnitude < nearest.value.magnitude) {
                                nearest = Maybe!(Vec3!float).of(center);
                            }
                        }
                    }
                }
            }
        }
    }
}

Maybe!Position nearestBlock(ref Graph graph, Position from, Material wanted, Length reach) {
    NearestBlock sought = NearestBlock(wanted);
    visitCells(graph, from, reach, sought);
    if (sought.nearest.exists) {
        return Maybe!Position.of(graph.movedBy(from, sought.nearest.value));
    } else {
        return Maybe!Position.init;
    }
}
