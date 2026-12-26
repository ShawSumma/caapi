module client.declaring;

import core.stdc.math : ceil, sqrt;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import client.calls : ClearingCall, FootCall, PortCall, RoomCall, SowCall, TileCall;
import client.hosting : cellLengthOf, isComplete;
import client.plugins : FoundWorld;
import client.sowing : hasRolledVertex;
import client.structures : KeptSight, StructureHost, copied, mainApi;
import common.graph : Graph, NodeId;
import common.look : Look, lookNamed;
import common.worldgen.blueprint : Under;
import common.worldgen.gravity : COLUMN_GRAVITY_REACH;
import common.worldgen.horospheres : COLUMN_REACH_EDGES, Fill, GravityPull, HorosphereKind, Horospheres, LOWEST_RISE_EDGES, ROOT, Rise, TileReach, fillOfForm, openHorosphere;
import common.worldgen.measure : ensureColumnSite;
import common.worldgen.palette : dressNamed;
import common.worldgen.shell : MOST_SHELL_REGIONS, WorldShell, mazeLevelsOf, warpOctaves;
import common.worldgen.structure : SiteFrame, calmAt, edgeCells, edgeLength,frameOf, moveToLevel, siteOf, spreadCalm;
import contract.api : Declare;
import contract.grounds : Below, ClearingRule, GroundKind, Heights, HorosphereForm, PortRule, RoomEdge, Shell, ShellRegion, Sowing, Thickness, Tile;
import contract.registry : Choices, Entered;
import contract.sights : Sight, SightKind;
import contract.site : Site;
import contract.tags : KindTag;

enum string UNKNOWN_KIND = "names a kind of ground the world has not given";
enum string UNKNOWN_LOOK = "names a look that no plugin defines";
enum string BOTTOM_UNDER_CRUST = "a ground's bottom lies below the whole of its crust: give the ground a crust first, thinner than the bottom is deep";
enum string LAMP_TILE_IS_FUNCTION = "a lamp tile is a function";

ref StructureHost hostOf(const(Declare)* declare) {
    return *cast(StructureHost*) declare.api.host;
}

ref Horospheres horospheresOf(const(Declare)* declare) {
    return hostOf(declare).builder.graph.horospheres;
}

HorosphereKind* kindOrRefuse(const(Declare)* declare, KindTag tag) {
    MaybeIndex!ubyte found = horospheresOf(declare).kindTagged(tag);
    if (found.exists) {
        return &horospheresOf(declare).kinds.ptr[found.value];
    } else {
        hostOf(declare).refuse(UNKNOWN_KIND);
        return null;
    }
}

HorosphereKind* droppedOrRefuse(const(Declare)* declare, KindTag tag) {
    HorosphereKind* kind = kindOrRefuse(declare, tag);
    if (kind !is null && kind.form != HorosphereForm.dropped) {
        hostOf(declare).refuse("only a kind of the dropped form is dropped, dressed or given a weight");
        return null;
    } else {
        return kind;
    }
}

bool isUpright(HorosphereForm form) {
    return form == HorosphereForm.upright || form == HorosphereForm.sunken;
}

Site declareColumnSite(const(Declare)* declare, Site site) {
    return siteOf((*hostOf(declare).builder.graph).ensureColumnSite(frameOf(site)));
}

void declareFlatten(const(Declare)* declare, Site site) {
    Graph* graph = hostOf(declare).builder.graph;
    SiteFrame at = graph.view.moveToLevel(frameOf(site), 0);
    graph.structures.blueprint.flats.append(at);
    graph.reference(at.node);
    (*graph).spreadCalm(at);
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.nodeAt(slot).hasState) {
            graph.states.at(slot).climate.calm = graph.view.calmAt(slot);
        }
    }
    graph.climateEra += 1;
}

bool declareBuild(const(Declare)* declare, const(char)[] world, Site site) {
    FoundWorld found = hostOf(declare).worlds.find(world);
    if (found.world is null) {
        hostOf(declare).refuse("builds a world no plugin has");
        return false;
    } else {
        Entered entered = Entered(found.state, Choices.init);
        found.world(declare, site, &entered);
        return true;
    }
}

bool declareLandmark(const(Declare)* declare, uint index, Site site) {
    StructureHost* host = &hostOf(declare);
    if (index >= host.worlds.landmarks.count) {
        return false;
    } else {
        FoundWorld landmark = host.worlds.landmarkAt(index);
        Entered entered = Entered(landmark.state, Choices.init);
        landmark.world(declare, site, &entered);
        return true;
    }
}

void declareTile(const(Declare)* declare, Tile tile, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (host.calls.hasRoot) {
        host.refuse("a world tiles the ground once");
    } else {
        host.calls.root = TileCall(tile, copied(data, size));
    }
}

void declareTileEdges(const(Declare)* declare, Tile tile, const(void)* data, size_t size) {
    if (tile is null) {
        hostOf(declare).refuse("an edge tile is a function");
    } else {
        hostOf(declare).calls.edges.append(TileCall(tile, copied(data, size)));
    }
}

void declareTileVertices(const(Declare)* declare, Tile tile, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (host.calls.vertex.tile !is null) {
        host.refuse("a world tiles the vertices once");
    } else if (tile is null) {
        host.refuse("a vertex tile is a function");
    } else {
        host.calls.vertex = TileCall(tile, copied(data, size));
    }
}

void declareLampEdges(const(Declare)* declare, Tile tile, const(void)* data, size_t size) {
    if (tile is null) {
        hostOf(declare).refuse(LAMP_TILE_IS_FUNCTION);
    } else {
        hostOf(declare).lamps.edges.append(TileCall(tile, copied(data, size)));
    }
}

void declareRoomEdges(const(Declare)* declare, RoomEdge rule, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (host.calls.room.rule !is null) {
        host.refuse("a world says once which rooms its edges build");
    } else if (rule is null) {
        host.refuse("a room rule is a function");
    } else {
        host.calls.room = RoomCall(rule, copied(data, size));
    }
}

void declareEdgeCeiling(const(Declare)* declare, double cells) {
    StructureHost* host = &hostOf(declare);
    if (!(cells >= 0)) {
        host.refuse("the edge tile's ceiling is at least zero cells over a ground");
    } else {
        host.calls.edgeCeiling = Maybe!float.of(cast(float)(cells * host.cellLength()));
        host.lamps.edgeCeiling = host.calls.edgeCeiling;
    }
}

void declareHorosphere(const(Declare)* declare, const(GroundKind)* kind) {
    StructureHost* host = &hostOf(declare);
    Horospheres* horospheres = &horospheresOf(declare);
    if (!kind.tag.exists) {
        host.refuse("a kind of ground has a tag");
    } else if (horospheres.kindTagged(kind.tag).exists) {
        host.refuse("gives a kind of ground whose tag another kind has");
    } else if (!(kind.odds >= 0) || horospheres.totalOdds() + kind.odds > 1) {
        host.refuse("horosphere odds are chances per vertex, and all kinds together add up to at most 1");
    } else if (horospheres.kinds.length == ubyte.max) {
        host.refuse("too many kinds of horosphere");
    } else if (kind.form == HorosphereForm.hanging && (kind.edgesUnder < LOWEST_RISE_EDGES || kind.edgesUnder > ubyte.max)) {
        host.refuse("a ground hangs at least two edges under the ground it hangs from");
    } else if (!(kind.crownEdges >= 0) || unitsOf(declare, kind.crownEdges) + COLUMN_GRAVITY_REACH > unitsOf(declare, COLUMN_REACH_EDGES)) {
        host.refuse("a trunk's pull widens round its crown by at least zero edges and no further than the trunk is known");
    } else {
        HorosphereKind made;
        made.odds = kind.odds;
        made.form = kind.form;
        made.tag = kind.tag;
        made.under = kind.under;
        made.hang = cast(ubyte) kind.edgesUnder;
        made.crown = unitsOf(declare, kind.crownEdges);
        horospheres.kinds.append(made);
        host.calls.kinds.append(TileCall(kind.tile, copied(kind.data, kind.size)));
        host.lamps.kinds.append(TileCall.init);
    }
}

void declareRisingKinds(const(Declare)* declare, double odds) {
    StructureHost* host = &hostOf(declare);
    foreach (index, ref kind; host.worlds.kinds.all()) {
        const(void)* data = &host.worlds.states[host.worlds.kinds.owners[index]];
        size_t size = (void*).sizeof;
        GroundKind made = {tag: kind.tag, form: kind.form, odds: odds * kind.share, tile: kind.tile, data: data, size: size, under: kind.under};
        declareHorosphere(declare, &made);
        if (host.refusal is null) {
            if (kind.look.length > 0) {
                declareLook(declare, kind.tag, kind.look);
            }
            if (kind.ports !is null) {
                declarePortRule(declare, kind.tag, kind.mostPorts(data), kind.ports, data, size);
            }
            if (kind.cellsAbove < double.infinity || kind.cellsBelow < double.infinity) {
                declareTileReach(declare, kind.tag, kind.cellsAbove, kind.cellsBelow);
            }
            if (kind.foot !is null) {
                declareFoot(declare, kind.tag, kind.foot, data, size, kind.footSpread);
            }
            declareHeights(declare, kind.tag, kind.heights);
        }
    }
}

bool declareProbeKind(const(Declare)* declare, KindTag kind) {
    return horospheresOf(declare).kindTagged(kind).exists;
}

void declareRooted(const(Declare)* declare, KindTag tag) {
    StructureHost* host = &hostOf(declare);
    Horospheres* horospheres = &horospheresOf(declare);
    const(HorosphereKind)* kind = kindOrRefuse(declare, tag);
    if (kind !is null) {
        if (horospheres.rootKind.exists) {
            host.refuse("a world gives its root a kind once");
        } else if (isUpright(kind.form)) {
            host.refuse("the root is a plane, so it cannot be an upright kind");
        } else if (kind.form == HorosphereForm.hanging) {
            host.refuse("the root hangs from no ground, so it cannot be a hanging kind");
        } else {
            horospheres.rootKind = horospheres.kindTagged(tag);
        }
    }
}

void declareOpenHorosphere(const(Declare)* declare, Site site, KindTag tag, uint edges) {
    StructureHost* host = &hostOf(declare);
    const(HorosphereKind)* kind = kindOrRefuse(declare, tag);
    if (kind !is null) {
        if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            host.refuse("a horosphere rises at least two edges");
        } else {
            bool opened = (*host.builder.graph).openHorosphere(frameOf(site), Rise(horospheresOf(declare).kindTagged(tag), cast(ubyte) edges));
            if (!opened) {
                host.refuse("a horosphere beside another one would cross it");
            }
        }
    }
}

void declareDropUnder(const(Declare)* declare, KindTag ground, KindTag dropped, uint edges) {
    StructureHost* host = &hostOf(declare);
    HorosphereKind* over = kindOrRefuse(declare, ground);
    const(HorosphereKind)* under = droppedOrRefuse(declare, dropped);
    if (over !is null && under !is null) {
        if (over.form == HorosphereForm.dropped || isUpright(over.form)) {
            host.refuse("a ground is dropped under a risen ground that lies flat");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            host.refuse("a ground is dropped at least two edges");
        } else {
            over.dropsKind = horospheresOf(declare).kindTagged(dropped);
            over.dropsEdges = cast(ubyte) edges;
        }
    }
}

void declareFoot(const(Declare)* declare, KindTag tag, Tile tile, const(void)* data, size_t size, double spread) {
    StructureHost* host = &hostOf(declare);
    HorosphereKind* kind = kindOrRefuse(declare, tag);
    if (kind !is null) {
        if (tile is null) {
            host.refuse("a foot tile is a function");
        } else if (!(spread >= 0)) {
            host.refuse("a foot tile spreads from its foot line by a share of the rise of at least zero");
        } else if (host.calls.footCallOf(tag).exists) {
            host.refuse("a ground has one foot tile");
        } else {
            host.calls.feet.append(FootCall(tag, TileCall(tile, copied(data, size))));
            kind.footSpread = cast(float) spread;
        }
    }
}

void declareLampKind(const(Declare)* declare, KindTag tag, Tile tile, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (kindOrRefuse(declare, tag) !is null) {
        TileCall* lamp = &host.lamps.kinds.ptr[horospheresOf(declare).kindTagged(tag).value];
        if (lamp.tile !is null) {
            host.refuse("a kind of ground has one lamp tile");
        } else if (tile is null) {
            host.refuse(LAMP_TILE_IS_FUNCTION);
        } else {
            *lamp = TileCall(tile, copied(data, size));
        }
    }
}

Maybe!Look lookOrRefuse(const(Declare)* declare, const(char)[] name) {
    Maybe!Look chosen = lookNamed(hostOf(declare).builder.graph.loaded.graph, name);
    if (!chosen.exists) {
        hostOf(declare).refuse(UNKNOWN_LOOK);
    }
    return chosen;
}

void declareLook(const(Declare)* declare, KindTag tag, const(char)[] name) {
    HorosphereKind* kind = kindOrRefuse(declare, tag);
    Maybe!Look chosen = lookOrRefuse(declare, name);
    if (kind !is null && chosen.exists) {
        kind.look = chosen.value;
    }
}

void declareWorldLook(const(Declare)* declare, const(char)[] name) {
    Maybe!Look chosen = lookOrRefuse(declare, name);
    if (chosen.exists) {
        hostOf(declare).builder.graph.structures.blueprint.look = chosen.value;
    }
}

void declareDress(const(Declare)* declare, KindTag tag, const(char)[] name) {
    HorosphereKind* kind = droppedOrRefuse(declare, tag);
    MaybeIndex!ubyte found = hostOf(declare).builder.graph.palette.dressNamed(name);
    if (!found.exists) {
        hostOf(declare).refuse("names a ground dress that no plugin defines");
    } else if (kind !is null) {
        kind.dress = found;
    }
}

void declareWeigh(const(Declare)* declare, KindTag tag, double weight) {
    HorosphereKind* kind = droppedOrRefuse(declare, tag);
    if (!(weight > 0)) {
        hostOf(declare).refuse("a ground's weight is above zero");
    } else if (kind !is null) {
        kind.weight = cast(float) weight;
    }
}

void declareBears(const(Declare)* declare, KindTag tag, double share, uint leastEdges) {
    HorosphereKind* kind = kindOrRefuse(declare, tag);
    if (!(share >= 0) || share > 1) {
        hostOf(declare).refuse("the share of a ground's vertices that bear grounds is from 0 to 1");
    } else if (leastEdges < LOWEST_RISE_EDGES || leastEdges > horospheresOf(declare).tallestRise) {
        hostOf(declare).refuse("a ground rises at least two edges and at most as far as the tallest rise");
    } else if (kind !is null) {
        kind.bears = cast(float) share;
        kind.leastRise = cast(ubyte) leastEdges;
    }
}

void declareHeights(const(Declare)* declare, KindTag tag, Heights wanted) {
    HorosphereKind* kind = kindOrRefuse(declare, tag);
    if (!(wanted.leastPeak <= wanted.mostPeak)) {
        hostOf(declare).refuse("the least peak a ground rises over is at most the most");
    } else if (kind !is null) {
        kind.heights = wanted;
    }
}

float unitsOf(const(Declare)* declare, double edges) {
    return cast(float)(edges * edgeLength(hostOf(declare).builder.graph.layout).value);
}

void declareCrust(const(Declare)* declare, KindTag ground, Thickness thickness, double edges) {
    float units = unitsOf(declare, edges);
    if (!(edges > 0)) {
        hostOf(declare).refuse("a ground's crust is thicker than zero edges");
    } else if (!ground.exists) {
        horospheresOf(declare).rootCrust = horospheresOf(declare).rootCrust.withThickness(units, thickness);
    } else {
        HorosphereKind* kind = kindOrRefuse(declare, ground);
        if (kind !is null) {
            kind.crust = kind.crust.withThickness(units, thickness);
        }
    }
}

void declareAbyss(const(Declare)* declare, KindTag ground, double edges) {
    StructureHost* host = &hostOf(declare);
    Horospheres* horospheres = &horospheresOf(declare);
    float units = unitsOf(declare, edges);
    if (!(edges > 0)) {
        host.refuse("a ground's bottom lies deeper than zero edges");
    } else if (!ground.exists && horospheres.fillOf(ROOT) != Fill.none && !horospheres.rootCrust.isShallowerThan(units)) {
        host.refuse(BOTTOM_UNDER_CRUST);
    } else if (!ground.exists) {
        horospheres.rootAbyss = Maybe!float.of(units);
    } else {
        HorosphereKind* kind = kindOrRefuse(declare, ground);
        if (kind !is null) {
            if (fillOfForm(kind.form) != Fill.none && !kind.crust.isShallowerThan(units)) {
                host.refuse(BOTTOM_UNDER_CRUST);
            } else {
                kind.abyss = Maybe!float.of(units);
            }
        }
    }
}

void declareUnder(const(Declare)* declare, KindTag ground, const(char)[] look, Below below, double edges, double loadUnits) {
    Maybe!Look chosen = lookOrRefuse(declare, look);
    if (!(edges >= 0) || !(loadUnits > 0)) {
        hostOf(declare).refuse("a ground has a layer from at least zero edges under its surface or its crust, or over its bottom, loaded within a radius above zero");
    } else if (chosen.exists && (!ground.exists || kindOrRefuse(declare, ground) !is null)) {
        hostOf(declare).builder.graph.structures.blueprint.unders.append(Under(ground, chosen.value, unitsOf(declare, edges), cast(float) loadUnits, below));
    }
}

void declareTileReach(const(Declare)* declare, KindTag ground, double cellsAbove, double cellsBelow) {
    StructureHost* host = &hostOf(declare);
    Horospheres* horospheres = &horospheresOf(declare);
    double cells = edgeCells(host.builder.graph.layout.dimension);
    HorosphereKind* kind = &horospheres.plainRoot;
    if (ground.exists) {
        kind = kindOrRefuse(declare, ground);
    } else if (horospheres.rootKind.exists) {
        kind = &horospheres.kinds.ptr[horospheres.rootKind.value];
    }
    if (!(cellsAbove >= 0) || !(cellsBelow >= 0)) {
        host.refuse("a ground's tile reaches at least zero cells above its ground and at least zero below it");
    } else if (kind !is null && isUpright(kind.form)) {
        host.refuse("an upright horosphere's tiles follow its column, so they have no reach above a ground to give");
    } else if (kind !is null) {
        kind.reach = TileReach(unitsOf(declare, ceil(cellsAbove / cells)), unitsOf(declare, ceil(cellsBelow / cells)));
    }
}

void declarePortRule(const(Declare)* declare, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (!(most >= 0) || most > 1) {
        host.refuse("a port rule takes at most a share of the vertices from 0 to 1");
    } else if (host.calls.portCallOf(ground).exists) {
        host.refuse("a ground has one rule for its ports");
    } else if (rule is null) {
        host.refuse("a port rule is a function");
    } else if (!ground.exists || kindOrRefuse(declare, ground) !is null) {
        host.calls.ports.append(PortCall(ground, most, rule, copied(data, size)));
    }
}

void declarePorts(const(Declare)* declare, double odds) {
    if (!(odds >= 0) || odds > 1) {
        hostOf(declare).refuse("ports are a chance per vertex from 0 to 1");
    } else {
        hostOf(declare).builder.graph.structures.blueprint.portOdds = odds;
    }
}

void declareLoadRadius(const(Declare)* declare, double units) {
    if (!(units > 0)) {
        hostOf(declare).refuse("the world is loaded within a radius above zero");
    } else {
        hostOf(declare).builder.graph.structures.blueprint.loadRadius = Maybe!float.of(cast(float) units);
    }
}

void declareInvertGravity(const(Declare)* declare) {
    horospheresOf(declare).pull = GravityPull.up;
}

void declareShell(const(Declare)* declare, const(Shell)* shell) {
    StructureHost* host = &hostOf(declare);
    if (!(shell.radius > 0) || !(shell.thickness > 0) || shell.regions.length == 0 || shell.regions.length > MOST_SHELL_REGIONS) {
        host.refuse("a shell has a radius and a thickness above zero and from one to sixteen regions");
    } else if (!(shell.warp >= 0) || !(shell.warpFrequency > 0) || !(shell.warpGain >= 0) || !(shell.warpGain < 1)) {
        host.refuse("a shell's warp is at least zero, its frequency above zero and its gain from 0 to under 1");
    } else if (!(shell.maze.hedgeHeight >= 0) || !(shell.maze.pitchCells >= 2) || !(shell.maze.slope >= 0) || !(shell.maze.slopeLength > 0)) {
        host.refuse("a shell's hedges are at least zero tall, its maze at least two blocks a cell, its slope at least zero over a length above zero");
    } else {
        WorldShell* made = &host.builder.graph.structures.blueprint.shell;
        made.release();
        made.radius = shell.radius;
        made.thickness = shell.thickness;
        made.warp = shell.warp;
        made.warpFrequency = shell.warpFrequency;
        made.warpGain = shell.warpGain;
        made.cell = cellLengthOf(host.builder.graph.layout);
        made.octaves = warpOctaves(shell.warpFrequency, shell.radius, made.cell);
        made.floorMaterial = shell.floor;
        made.stone = shell.maze.stone;
        made.light = shell.maze.light;
        made.water = shell.maze.water;
        made.flower = shell.maze.flower;
        made.chest = shell.maze.chest;
        made.hedgeHeight = shell.maze.hedgeHeight;
        made.slope = shell.maze.slope;
        made.slopeLength = shell.maze.slopeLength;
        made.mazeLevels = mazeLevelsOf(shell.radius, shell.maze.pitchCells * made.cell);
        foreach (region; shell.regions) {
            double length = sqrt(region.direction[0] * region.direction[0] + region.direction[1] * region.direction[1] + region.direction[2] * region.direction[2]);
            if (!(length > 0) || !(region.share >= 0) || region.share > 1) {
                host.refuse("a shell region points somewhere and mixes its two materials by a share from 0 to 1");
            } else {
                ShellRegion kept = region;
                foreach (axis; 0 .. 3) {
                    kept.direction[axis] = region.direction[axis] / length;
                }
                made.regions.append(kept);
            }
        }
    }
}

void declareSight(const(Declare)* declare, const(Sight)* sight) {
    StructureHost* host = &hostOf(declare);
    if (sight.kind == SightKind.sought && sight.rule is null) {
        host.refuse("a sought sight has a rule that says where it is");
    } else {
        if (sight.kind == SightKind.place) {
            host.builder.graph.reference(sight.at.site.node);
        }
        KeptSight kept = KeptSight(*sight, copied(sight.data, sight.size), copied(sight.title.ptr, sight.title.length));
        kept.declared.title = cast(const(char)[]) kept.title.slice();
        host.sights.append(kept);
    }
}

void declareSow(const(Declare)* declare, const(Sowing)* sowing) {
    StructureHost* host = &hostOf(declare);
    Graph* graph = host.builder.graph;
    if (host.isSowingOn(sowing.ground)) {
        host.refuse("a world sows each ground once");
    } else if (sowing.structure is null || !(sowing.odds >= 0) || sowing.odds > 1) {
        host.refuse("sowing takes a structure and a chance per vertex from 0 to 1");
    } else if (!sowing.ground.exists || kindOrRefuse(declare, sowing.ground) !is null) {
        host.calls.sowings.append(SowCall(sowing.odds, sowing.heights, sowing.rule, copied(sowing.ruleData, sowing.ruleSize), sowing.structure, copied(sowing.data, sowing.size), sowing.ground));
        HashMap!(NodeId, Present) sown;
        sown.admitReaders(graph.limbo);
        host.seeded.append(sown);
        uint index = cast(uint) host.calls.sowings.length - 1;
        foreach (slot; 0 .. graph.slotCount) {
            if (graph.isLive(slot) && (graph.isFinished(slot) || graph.horospheres.hasHorospheresAt(slot)) && graph.view.hasRolledVertex(host.calls.sowings.ptr[index], slot)) {
                host.seeded.ptr[index].insert(graph.idAt(slot), Present.init);
            }
        }
    }
}

void declareClearings(const(Declare)* declare, ClearingRule rule, const(void)* data, size_t size) {
    StructureHost* host = &hostOf(declare);
    if (host.calls.clearing.rule !is null) {
        host.refuse("a world says once where its ground is kept clear of trees");
    } else if (rule is null) {
        host.refuse("a clearing rule is a function");
    } else {
        host.calls.clearing = ClearingCall(rule, copied(data, size));
    }
}

Declare declareApi(StructureHost* host) {
    Declare declare = {
        api: mainApi(host),
        columnSite: &declareColumnSite,
        flatten: &declareFlatten,
        build: &declareBuild,
        landmark: &declareLandmark,
        tile: &declareTile,
        tileEdges: &declareTileEdges,
        tileVertices: &declareTileVertices,
        lampEdges: &declareLampEdges,
        roomEdges: &declareRoomEdges,
        edgeCeiling: &declareEdgeCeiling,
        horosphere: &declareHorosphere,
        risingKinds: &declareRisingKinds,
        probeKind: &declareProbeKind,
        rooted: &declareRooted,
        openHorosphere: &declareOpenHorosphere,
        dropUnder: &declareDropUnder,
        foot: &declareFoot,
        lampKind: &declareLampKind,
        look: &declareLook,
        dress: &declareDress,
        weigh: &declareWeigh,
        bears: &declareBears,
        heights: &declareHeights,
        crust: &declareCrust,
        abyss: &declareAbyss,
        under: &declareUnder,
        tileReach: &declareTileReach,
        portRule: &declarePortRule,
        ports: &declarePorts,
        worldLook: &declareWorldLook,
        loadRadius: &declareLoadRadius,
        invertGravity: &declareInvertGravity,
        shell: &declareShell,
        sight: &declareSight,
        sow: &declareSow,
        clearings: &declareClearings,
    };
    return declare;
}

static assert(isComplete(declareApi(null)));

void declareWorld(ref StructureHost host, SiteFrame root) {
    host.declare = declareApi(&host);
    host.tiles.calls = &host.calls;
    FoundWorld found = host.worlds.find(host.name.name());
    if (found.world is null) {
        host.fail("no plugin has a world by this name");
    } else {
        Entered entered = Entered(found.state, host.choices);
        found.world(&host.declare, siteOf(root), &entered);
        host.takeRefusal();
    }
}
