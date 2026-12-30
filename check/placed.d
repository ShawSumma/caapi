module check.placed;

import core.stdc.math : floor;
import core.stdc.stdio : FILE, fprintf;
import base.array : Array;
import base.maybe : Maybe;
import caapi.content : Content;
import check.reach : Reach, Tables, checkReach, checkUses, terrainMaterials;
import check.scenes : StairScene, Stairs, stairSceneOf, stairWorld;
import check.voidsites : MOST_PLACE_SAMPLES, RegionRule, Regioned, Sample, sampleVoid, seedUnderSpawn;
import check.worldhash : STRUCTURE_DUMP_RADIUS, growWaiting, printProblem;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure, worldgenAt;
import client.hosting : probeBottom;
import client.plugins : Worlds;
import client.sights : Arrival, Probed, probeSight, sightAt, sightCount;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.material : Material, MaterialSet, including, joined;
import common.node : Voxels;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.generation : GeneratedVoxels, Worldgen, generatedAt;
import common.worldgen.horospheres : Horosphere, HorosphereStage, ROOT;
import common.worldgen.palette : GroundDress;
import common.worldgen.sighting : SightKind;
import common.worldgen.site : Turn;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, forwarded, moveToLevel, rootSite, siteOf, sitePlacement, turnSite;
import common.worldgen.world : World;
import geometry.cube : AXIS_COUNT;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Motion, Point;
import plugins.connector.settings : Style;
import plugins.game.mining : highestMiningTier;
import plugins.grounds.tags : WILD;
import plugins.lattice.weave : MOST_REGIONS;

enum uint CHECKED_GROWTH_ROUNDS = 120;
enum size_t MOST_BOTTOM_SITES = 160;
enum float FOOT_SAMPLE_RADIUS = 2.5f;
enum uint FEET_PER_KIND = 2;
enum uint PLACE_VERTICES = 120;
enum uint PLACE_CORE_EDGES = 2;

MaterialSet materialsIn(const Voxels voxels, ubyte dimension) {
    MaterialSet found;
    if (voxels.isUniform()) {
        found = found.including(voxels.fill);
    } else {
        foreach (material; voxels.cells(dimension)) {
            found = found.including(material);
        }
    }
    return found;
}

MaterialSet onBottomRock(ref Graph graph) {
    MaterialSet found;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_BOTTOM_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    while (next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        double bottom = graph.view.probeBottom(siteOf(site), ROOT);
        if (bottom < double.infinity) {
            int whole = cast(int) floor(bottom);
            SiteFrame lower = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchDown), whole), 0);
            Point!float point = sitePlacement(lower, graph.layout) * columnPoint(graph.layout, ColumnSpot(0, 0, cast(float)((bottom - whole) * cells)));
            Position at = graph.ensureNormalized(Position(graph.idAt(lower.node), Motion!float.shiftTo(point)));
            uint slot = graph.slotOf(at.node).value;
            foreach (corner; 0 .. CORNER_COUNT) {
                GeneratedVoxels generated = generatedAt(graph.view, slot, cast(Corner) corner);
                found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
                generated.voxels.release();
            }
        }
        if (count + 3 <= MOST_BOTTOM_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return found;
}

MaterialSet inNodeOf(ref Graph graph, Position at) {
    MaterialSet found;
    uint slot = graph.slotOf(at.node).value;
    foreach (corner; 0 .. CORNER_COUNT) {
        GeneratedVoxels generated = generatedAt(graph.view, slot, cast(Corner) corner);
        found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
        generated.voxels.release();
    }
    return found;
}

MaterialSet atSoughtSights(ref Graph graph) {
    MaterialSet found;
    foreach (index; 0 .. sightCount(graph)) {
        if (sightAt(graph, index).kind == SightKind.sought) {
            Probed probed = probeSight(graph, index, Arrival.beside);
            if (probed.found.exists) {
                found = found.joined(inNodeOf(graph, probed.found.value.stand)).joined(inNodeOf(graph, probed.found.value.toward));
            }
        }
    }
    return found;
}

MaterialSet atDressedFeet(ref Graph graph) {
    MaterialSet found;
    size_t made = graph.horospheres.horospheres.length;
    uint[ubyte.max + 1] read;
    foreach (index; 0 .. made) {
        const(Horosphere)* ground = &graph.horospheres.horospheres.ptr[index];
        if (ground.stage != HorosphereStage.free && graph.horospheres.kinds.ptr[ground.kind].dress.exists && read[ground.kind] < FEET_PER_KIND) {
            read[ground.kind] += 1;
            NearbyScratch scratch;
            NearbyNode[] around = scratch.collectAll(graph, Position(graph.idAt(ground.footNode), Motion!float.identity()), FOOT_SAMPLE_RADIUS);
            foreach (node; around) {
                foreach (corner; 0 .. CORNER_COUNT) {
                    GeneratedVoxels generated = generatedAt(graph.view, node.slot, cast(Corner) corner);
                    found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
                    generated.voxels.release();
                }
            }
            scratch.release();
        }
    }
    return found;
}

MaterialSet placedBy(ref const Worlds worlds, const(World)* world, ubyte dimension, FILE* output) {
    MaterialSet placed;
    Graph graph = Graph.make(dimension, Worldgen.fromWorld(world), &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (problem.isPresent) {
        fprintf(output, "%.*s: ", cast(int) world.saveName.length, world.saveName.ptr);
        printProblem(output, problem);
    } else {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), STRUCTURE_DUMP_RADIUS);
        foreach (node; nearby) {
            graph.ensureStructureAt(node.slot);
        }
        graph.growWaiting(CHECKED_GROWTH_ROUNDS);
        problem = growthProblem(graph);
        printProblem(output, problem);
        foreach (material; graph.structures.blueprint.materials.slice()) {
            placed = placed.including(material);
        }
        foreach (ref tile; graph.structures.blueprint.tiles) {
            foreach (ref stroke; tile.painted.strokes.slice()) {
                placed = placed.including(stroke.material);
            }
        }
        Array!Material shellMaterials = graph.structures.blueprint.shell.materials();
        foreach (material; shellMaterials.slice()) {
            placed = placed.including(material);
        }
        shellMaterials.release();
        placed = placed.joined(onBottomRock(graph));
        placed = placed.joined(atDressedFeet(graph));
        placed = placed.joined(atSoughtSights(graph));
        foreach (ref kind; graph.horospheres.kinds.slice()) {
            if (kind.dress.exists) {
                const(GroundDress)* dress = &worlds.loaded.palette.dresses.ptr[kind.dress.value];
                placed = placed.including(dress.cover).including(dress.soil).including(dress.sea);
                foreach (ref rule; dress.covers[0 .. dress.coverCount]) {
                    if (rule.relief.low < dress.highestEver() && rule.relief.high > dress.lowestEver()) {
                        placed = placed.including(rule.material);
                    }
                }
            }
        }
        scratch.release();
    }
    graph.release();
    return placed;
}

MaterialSet aroundVertex(ref Graph graph, SiteFrame vertex) {
    MaterialSet found;
    Face[AXIS_COUNT] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    foreach (octant; 0 .. 1 << AXIS_COUNT) {
        uint node = vertex.node;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        GeneratedVoxels generated = generatedAt(graph.view, node, vertex.corner);
        found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
        generated.voxels.release();
    }
    return found;
}

MaterialSet inVoidPlaces(const(Content)* content, ubyte dimension, FILE* output) {
    MaterialSet found;
    Graph graph = Graph.make(dimension, worldgenAt(content.worlds, 0), &content.worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&content.worlds);
    printProblem(output, problem);
    if (!problem.isPresent) {
        Maybe!SiteFrame seed = seedUnderSpawn(graph);
        if (seed.exists) {
            Array!Sample samples;
            sampleVoid(graph, seed.value, MOST_PLACE_SAMPLES, samples);
            RegionRule rule = RegionRule.make(&content.places.lattice);
            uint[MOST_REGIONS + 1] read;
            foreach (ref sample; samples.slice()) {
                Regioned region = rule.regionOf(graph, sample.at, sample.vertex);
                if ((region.kind == rule.lattice.regions.kinds.count || region.distance <= PLACE_CORE_EDGES) && read[region.kind] < PLACE_VERTICES) {
                    read[region.kind] += 1;
                    found = found.joined(aroundVertex(graph, sample.up));
                }
            }
            rule.release();
            samples.release();
        }
        problem = growthProblem(graph);
        printProblem(output, problem);
    }
    graph.release();
    return found;
}

ExitStatus checkContent(const(Content)* content, FILE* output, ubyte dimension) {
    Tables tables = Tables.of(content);
    MaterialSet found = terrainMaterials(content.worlds.loaded.palette).joined(inVoidPlaces(content, dimension, output));
    foreach (ref world; content.worlds.worlds.slice()) {
        found = found.joined(placedBy(content.worlds, &world, dimension, output));
    }
    foreach (ref scene; content.worlds.scenes.slice()) {
        found = found.joined(placedBy(content.worlds, &scene, dimension, output));
    }
    StairScene rainbow = stairSceneOf(*content, Stairs(Style.rainbow, WILD, WILD));
    World bridged = stairWorld(&rainbow);
    found = found.joined(placedBy(content.worlds, &bridged, dimension, output));
    Reach reach = Reach.make(&tables, found);
    reach.settle();
    uint highest = tables.game.mining.highestMiningTier();
    uint problems = tables.checkReach(reach, output) + tables.checkUses(output);
    if (reach.tier != highest) {
        fprintf(output, "the reachable tools mine tier %u of the %u some block needs\n", reach.tier, highest);
        problems += 1;
    }
    reach.release();
    fprintf(output, "content-check: %u problems\n", problems);
    return exitStatus(problems == 0);
}
