module client.sights;

import core.stdc.math : floorf;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import base.vector3 : Vec3, magnitude;
import client.growing : worldHost;
import client.hosting : ensureRisingTag, probeRelief;
import client.structures : KeptSight, StructureHost;
import common.character.controller : movedBy;
import common.character.features : CellRange, LocalFrame, eachCellOf, visitCells;
import common.graph : Graph;
import common.material : Material, MaterialSet, including;
import common.node : ChunkSlot;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.horospheres : DroppedGround, Horosphere, HorosphereId, ROOT, ensureHorosphereOver, ensureHorospheresAt, ensureNeighbors, ensureSiteAside;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, ensureSiteHash, ensureSiteOrigin, forwarded, frameOf, moveToLevel, rootSite, siteOf, sitePlacement, turnSite;
import base.flags : Flags;
import common.worldgen.grounds : HorosphereForm;
import common.worldgen.sighting : Sight, SightKind, Sighting;
import common.worldgen.site : Site, SitePart, Spot, Turn;
import common.worldgen.tags : KindTag;
import geometry.lorentz : Motion, Point;

enum uint MOST_SOUGHT_CORNERS = 6561;
enum uint MOST_CORNERS_OF_A_GROUND = 243;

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
    HorosphereId over;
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

Maybe!SiteFrame firstCorner(alias matches)(ref Graph graph, SiteFrame start, size_t most) {
    Corners corners = Corners.from(graph.view, start);
    size_t looked = 0;
    Maybe!SiteFrame found;
    while (!found.exists && looked < most && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        looked += 1;
        if (matches(corner)) {
            found = Maybe!SiteFrame.of(corner);
        }
    }
    corners.release();
    return found;
}

uint sightCount(ref const Graph graph) {
    const(StructureHost)* host = worldHost(graph);
    if (host is null) {
        return 0;
    } else {
        return cast(uint) host.sights.length;
    }
}

ref const(Sight) sightAt(ref const Graph graph, uint index) {
    return worldHost(graph).sights.ptr[index].declared;
}

MaybeIndex!uint sightLeadingTo(ref const Graph graph, KindTag place) {
    uint count = sightCount(graph);
    uint index = 0;
    while (index < count && !(place.exists && sightAt(graph, index).leads == place)) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, count);
}

Maybe!HorosphereForm formOf(ref const Graph graph, KindTag tag) {
    MaybeIndex!uint kind = graph.horospheres.kindTagged(tag);
    if (kind.exists) {
        return Maybe!HorosphereForm.of(graph.horospheres.kinds.ptr[kind.value].form);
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
            case HorosphereForm.hanging:
            case HorosphereForm.dropped:
                offered.set(Arrival.upon);
                break;
            case HorosphereForm.upright:
            case HorosphereForm.sunken:
                offered.set(Arrival.beside);
                break;
        }
        if (sight.below != Material.none) {
            offered = Flags!Arrival.init;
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
    return Arrived(ensureSpot(graph, site, seen.stand), ensureSpot(graph, site, seen.toward), seen.site, seen.stand.z);
}

Arrived ensureBeside(ref Graph graph, SiteFrame corner, HorosphereId over, Arrival arrival, ref const Sighting seen) {
    float relief = cast(float) graph.view.probeRelief(siteOf(corner), over);
    SiteFrame up = graph.view.turnSite(corner, Turn.pitchUp);
    Spot stand = Spot(seen.stand.x, seen.stand.y, relief + seen.stand.z);
    Spot toward = Spot(seen.toward.x, seen.toward.y, relief + seen.toward.z);
    final switch (arrival) {
        case Arrival.beside:
        case Arrival.upon:
            return Arrived(ensureSpot(graph, up, stand), ensureSpot(graph, up, toward), siteOf(up), stand.z, over);
        case Arrival.below:
            return Arrived(ensureSpot(graph, up, toward), ensureSpot(graph, up, toward), siteOf(up), stand.z, over);
    }
}

Arrived ensureAtGround(ref Graph graph, SiteFrame corner, HorosphereId over, Arrival arrival, ref const Sighting seen) {
    final switch (arrival) {
        case Arrival.beside:
        case Arrival.below:
            return ensureBeside(graph, corner, over, arrival, seen);
        case Arrival.upon:
            SiteFrame level = graph.view.moveToLevel(corner, 0);
            HorosphereId risen = graph.view.ensureHorosphereOver(level.node, level.corner, over).value;
            return ensureBeside(graph, graph.horospheres.horosphere(risen).foot, risen, arrival, seen);
    }
}

void searchGround(ref Graph graph, SiteFrame start, HorosphereId over, ref const Sight sight, Arrival arrival, uint most, ref Probed probed) {
    Corners corners = Corners.from(graph.view, start);
    uint looked = 0;
    while (!probed.found.exists && looked < most && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        looked += 1;
        probed.corners += 1;
        if (graph.view.ensureRisingTag(siteOf(corner), over) == sight.ground) {
            probed.found = Maybe!Arrived.of(ensureAtGround(graph, corner, over, arrival, sight.at));
        }
    }
    corners.release();
}

bool isDroppingOver(ref const Graph graph, KindTag risen, MaybeIndex!uint dropped) {
    MaybeIndex!uint kind = graph.horospheres.kindTagged(risen);
    return kind.exists && dropped.exists && graph.horospheres.kinds.ptr[kind.value].dropsKind == dropped;
}

void searchDropped(ref Graph graph, ref const Sight sight, Arrival arrival, ref Probed probed) {
    MaybeIndex!uint dropped = graph.horospheres.kindTagged(sight.ground);
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    while (!probed.found.exists && probed.corners < MOST_SOUGHT_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        probed.corners += 1;
        if (isDroppingOver(graph, graph.view.ensureRisingTag(siteOf(corner), ROOT), dropped)) {
            Maybe!HorosphereId risen = graph.view.ensureHorosphereOver(corner.node, corner.corner, ROOT);
            if (risen.exists) {
                Horosphere over = graph.horospheres.horosphere(risen.value);
                SiteFrame aside = graph.view.ensureSiteAside(over.foot, over.label, graph.horospheres.kinds.ptr[over.kind].dropsAside);
                const(DroppedGround)* under = graph.horospheres.droppedAt.find(graph.idAt(aside.node));
                if (under !is null) {
                    probed.found = Maybe!Arrived.of(ensureBeside(graph, graph.horospheres.horosphere(under.horosphere).foot, under.horosphere, arrival, sight.at));
                }
            }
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
                searchGround(graph, graph.horospheres.horosphere(parent.value).foot, parent.value, sight, arrival, MOST_CORNERS_OF_A_GROUND, probed);
            }
        }
    }
    corners.release();
}

bool probeRule(StructureHost* host, ref const KeptSight kept, SiteFrame corner, ref Sighting seen) {
    host.rules += 1;
    bool matched = kept.declared.rule(&host.declare.api, siteOf(corner), &seen, kept.data.ptr);
    host.rules -= 1;
    host.takeRefusal();
    return matched;
}

void searchRule(ref Graph graph, StructureHost* host, ref const KeptSight kept, ref Probed probed) {
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    while (!probed.found.exists && probed.corners < MOST_SOUGHT_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        probed.corners += 1;
        Sighting seen;
        if (probeRule(host, kept, corner, seen)) {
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
    StructureHost* host = worldHost(graph);
    host.builder.graph = &graph;
    KeptSight* kept = &host.sights.ptr[index];
    Probed probed;
    final switch (kept.declared.kind) {
        case SightKind.place:
            probed.found = Maybe!Arrived.of(ensureArrived(graph, kept.declared.at));
            break;
        case SightKind.ground:
            Maybe!HorosphereForm form = formOf(graph, kept.declared.ground);
            if (form.exists && form.value == HorosphereForm.dropped) {
                searchDropped(graph, kept.declared, arrival, probed);
            } else if (kept.declared.over.exists) {
                searchOverGrounds(graph, kept.declared, arrival, probed);
            } else {
                searchGround(graph, rootSite(graph.anchorSlot), ROOT, kept.declared, arrival, MOST_SOUGHT_CORNERS, probed);
            }
            break;
        case SightKind.sought:
            searchRule(graph, host, *kept, probed);
            break;
    }
    return probed;
}

void searchArrivals(alias isDone)(ref Graph graph, uint index, Arrival arrival, uint most) {
    StructureHost* host = worldHost(graph);
    host.builder.graph = &graph;
    KeptSight* kept = &host.sights.ptr[index];
    final switch (kept.declared.kind) {
        case SightKind.place:
            isDone(ensureArrived(graph, kept.declared.at));
            break;
        case SightKind.ground:
            Probed probed;
            if (arrival == Arrival.beside && !kept.declared.over.exists) {
                uint standing = 0;
                bool isDoneBeside(SiteFrame corner) {
                    if (graph.view.ensureRisingTag(siteOf(corner), ROOT) != kept.declared.ground) {
                        return false;
                    } else {
                        standing += 1;
                        return isDone(ensureBeside(graph, corner, ROOT, arrival, kept.declared.at)) || standing == most;
                    }
                }
                firstCorner!isDoneBeside(graph, rootSite(graph.anchorSlot), MOST_SOUGHT_CORNERS);
            } else {
                probed = probeSight(graph, index, arrival);
            }
            if (probed.found.exists) {
                bool isDoneAt(SiteFrame corner) {
                    return isDone(ensureBeside(graph, corner, probed.found.value.over, arrival, kept.declared.at));
                }
                firstCorner!isDoneAt(graph, graph.view.turnSite(frameOf(probed.found.value.column), Turn.pitchDown), most);
            }
            break;
        case SightKind.sought:
            uint matches = 0;
            bool isDoneSeen(SiteFrame corner) {
                Sighting seen;
                if (!probeRule(host, *kept, corner, seen)) {
                    return false;
                } else {
                    matches += 1;
                    ensureGrownAlong(graph, seen);
                    return isDone(ensureArrived(graph, seen)) || matches == most;
                }
            }
            firstCorner!isDoneSeen(graph, rootSite(graph.anchorSlot), MOST_SOUGHT_CORNERS);
            break;
    }
}

struct NearestBlock {
    Material wanted;
    Maybe!(Vec3!float) nearest;

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        void keep(Vec3!int cell) {
            Vec3!float center = frame.cell(graph.layout, slot.corner, cell).center();
            if (!nearest.exists || center.magnitude < nearest.value.magnitude) {
                nearest = Maybe!(Vec3!float).of(center);
            }
        }
        eachCellOf!keep(graph, slot, range, MaterialSet.init.including(wanted));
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
