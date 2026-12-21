module app.scripts.structure_engine;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : SHIP_WEIGHT_AGREES, apartOn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import base.vector3 : Vec3, dot;
import client.growing : collectWaitingGrowth, growthProblem;
import client.hosting : probeBottom;
import client.structures : StructureProblem;
import client.growing : placeWorldStructure, worldHost;
import common.worldgen.generation : Worldgen;
import client.tilepaint : Census, FootprintCount;
import client.tilework : TileWork;
import common.character.controller : MovementMode;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph, NodeId, ROOT_NODE;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : Gravity, ensureGravityAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, rootSite, siteOf, turnSite;
import common.worldgen.strokes : PlacedStroke, StrokeForm, StrokeReached, StrokeWalk, placedStroke;
import core.stdc.math : fabs, floor;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Moved = Motion;
import contract.material : Material;
import contract.site : Turn;
import walk = app.scripts.walk;

enum uint VERTEX_MARK_CELLS = 4;

size_t loadedCellsOf(ref Script world, Material wanted) {
    const(Graph)* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    size_t count = 0;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                foreach (cell; 0 .. dimension * dimension * dimension) {
                    if (graph.chunks.at(chunk).voxels.at(cell) == wanted) {
                        count += 1;
                    }
                }
            }
        }
    }
    return count;
}

void structureVertexMarks(ref Script world) {
    Material mark = world.game.materialNamed("base:limestone");
    world.plane(degrees(0));
    walk.spawn(world);
    size_t bare = loadedCellsOf(world, mark);
    world.structure("vertexmarks");
    walk.spawn(world);
    size_t marked = loadedCellsOf(world, mark);
    world.claim(Topic.structures, "A world's vertex tile runs at the ground's vertices: a rig whose vertex tile stands a four cell column of limestone on each leaves limestone near spawn in whole columns, where the bare ground has none.", bare == 0 && marked > 0 && marked % VERTEX_MARK_CELLS == 0, Measure.of("limestone cells on bare ground", bare), Measure.of("limestone cells under the rig", marked), Measure.of("columns", marked / VERTEX_MARK_CELLS));
}

void structureFootprint(string name)(ref Script world) {
    if (name.length == 0) {
        world.defaultWorld();
    } else {
        world.structure(name);
    }
    Worldgen chosen = world.game.world.graph.worldgen;
    world.game.rebuildWorld(chosen);
    StructureProblem problem = placeWorldStructure(world.game.world.graph, world.game.plugins);
    world.check(!problem.isPresent && worldHost(world.game.world.graph) !is null, "the world placed again holds no tiles to count");
    FootprintCount count;
    if (!world.isFailed) {
        TileWork* work = &worldHost(world.game.world.graph).tiles;
        work.census = Census.counting;
        world.game.placeAtSpawn();
        walk.spawn(world);
        count = work.footprint;
        work.census = Census.off;
    }
    world.claim(Topic.structures, "Every brush a tile paints near where a world starts lies on a line through one of that tile's own vertices: an edge tile's two ends within the span of edges the brush covers, a face tile's five corners within eight edges beyond that span, a ground's foot tile its foot within the edges that ground rose.", count.brushes > 0 && count.strays == 0, Measure.of("world", name), Measure.of("brushes counted", count.brushes), Measure.of("brushes on no line through the tile's vertices", count.strays));
}

enum uint MOST_FIND_SITES = 400;
enum int FIND_SPAN_EDGES = 2;

void structureFinds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_FIND_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    while (next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        world.game.generateWithin(walk.columnPosition(world, site, 0, 0, 0), Length(FIND_SPAN_EDGES * graph.view.edgeOf()));
        if (count + 3 <= MOST_FIND_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    size_t crystal = loadedCellsOf(world, world.game.materialNamed("worlds:crystal"));
    size_t sieves = loadedCellsOf(world, world.game.materialNamed("game:sieve"));
    size_t labs = loadedCellsOf(world, world.game.materialNamed("pharmacology:lab"));
    size_t spools = loadedCellsOf(world, world.game.materialNamed("game:spool"));
    world.claim(Topic.structures, "Under the default world there are things to dig into near spawn: around the ground vertices nearest spawn lie crystal geodes, bunkers holding a sieve and a spool to tape onto, and labs.", crystal > 0 && sieves > 0 && spools > 0 && labs > 0, Measure.of("ground vertices searched", next), Measure.of("crystal cells", crystal), Measure.of("sieves", sieves), Measure.of("spools", spools), Measure.of("labs", labs));
}

enum uint MOST_REGION_SITES = 64;
enum float REGION_REACH = 0.6f;
enum float REGION_SPOT_REACH = 0.02f;
enum int REGION_STEP_CELLS = 2;
immutable float[3] REGION_SPOTS = [-8, 0, 8];
enum uint REGION_DOMINANCE = 9;
enum float REGION_LEAST_DEPTH_EDGES = 1;
enum float REGION_MOST_DEPTH_EDGES = 5;
enum int REGION_DEEPEST_EDGES = 16;
enum int REGION_GENERATED_CELLS = 8;

struct RegionCells {
    Material limb;
    Material pole;
    Material girder;
    uint limbs;
    uint lattice;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z));
                        if (held == limb) {
                            limbs += 1;
                        } else if (held == pole || held == girder) {
                            lattice += 1;
                        }
                    }
                }
            }
        }
    }
}

bool isInUpperVoid(ref Script world, Position at) {
    import app.voidsites : brokenTop;
    Graph* graph = &world.game.world.graph;
    float edge = graph.view.edgeOf();
    float top = higherOf(graph.view.ensureUndersideAt(ROOT, at), cast(float)(brokenTop(*graph) * edge));
    float under = -graph.view.ensurePlaneHeight(ROOT, at) - top;
    return under > REGION_LEAST_DEPTH_EDGES * edge && under < REGION_MOST_DEPTH_EDGES * edge;
}

RegionCells regionCellsUnder(ref Script world, SiteFrame site) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(site, Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    RegionCells counted = RegionCells(world.game.materialNamed("base:marble"), world.game.materialNamed("base:steel"), world.game.materialNamed("base:concrete"));
    int z = -REGION_STEP_CELLS;
    int generated = 1;
    while (z > -REGION_DEEPEST_EDGES * cells) {
        foreach (x; REGION_SPOTS) {
            foreach (y; REGION_SPOTS) {
                Position at = walk.columnPosition(world, up, x, y, z);
                if (isInUpperVoid(world, at)) {
                    if (generated != z / REGION_GENERATED_CELLS) {
                        world.game.generateWithin(at, Length(REGION_REACH));
                        generated = z / REGION_GENERATED_CELLS;
                    }
                    visitCells(*graph, at, Length(REGION_SPOT_REACH), counted);
                }
            }
        }
        z -= REGION_STEP_CELLS;
    }
    return counted;
}

void structureRegions(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_REGION_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint latticeSites = 0;
    uint limbSites = 0;
    uint sampled = 0;
    uint limbCells = 0;
    uint latticeCells = 0;
    while (next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        RegionCells cells = regionCellsUnder(world, site);
        if (cells.limbs + cells.lattice > 0) {
            sampled += 1;
            limbCells += cells.limbs;
            latticeCells += cells.lattice;
            if (cells.lattice > REGION_DOMINANCE * cells.limbs) {
                latticeSites += 1;
            } else if (cells.limbs > REGION_DOMINANCE * cells.lattice) {
                limbSites += 1;
            }
        }
        if (count + 3 <= MOST_REGION_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.claim(Topic.structures, "The void under the default world changes going sideways: within five edges under the top of its broken section, under some of the ground vertices nearest spawn what hangs is almost wholly a lattice of steel and concrete, under others almost wholly white marble limbs.", latticeSites > 0 && limbSites > 0, Measure.of("ground vertices under which the upper void holds either", sampled), Measure.of("ninefold more lattice than limb", latticeSites), Measure.of("ninefold more limb than lattice", limbSites), Measure.of("lattice cells", latticeCells), Measure.of("limb cells", limbCells));
}

enum uint MOST_RUIN_SITES = 160;
enum float RUIN_REACH = 0.25f;
enum float RUIN_LIFT_CELLS = 3;

struct RuinCells {
    Material wall;
    Material crystal;
    uint walls;
    uint crystals;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z));
                        if (held == wall) {
                            walls += 1;
                        } else if (held == crystal) {
                            crystals += 1;
                        }
                    }
                }
            }
        }
    }
}

struct BottomFinds {
    size_t searched;
    uint found;
    uint hearts;
}

BottomFinds findsOnBottom(ref Script world, Material shell, Material heart) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_RUIN_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    BottomFinds made;
    while (made.searched < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[made.searched], 0);
        made.searched += 1;
        double bottom = graph.view.probeBottom(siteOf(site), ROOT);
        int whole = cast(int) floor(bottom);
        SiteFrame lower = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchDown), whole), 0);
        Position above = walk.columnPosition(world, lower, 0, 0, cast(float)((bottom - whole) * cells - RUIN_LIFT_CELLS));
        world.game.generateWithin(above, Length(RUIN_REACH));
        RuinCells found = RuinCells(shell, heart);
        visitCells(*graph, above, Length(RUIN_REACH), found);
        if (found.walls > 0 && found.crystals > 0) {
            made.found += 1;
            made.hearts += found.crystals;
        }
        if (count + 3 <= MOST_RUIN_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return made;
}

void structureRuins(ref Script world) {
    world.defaultWorld();
    BottomFinds ruins = findsOnBottom(world, world.game.materialNamed("base:concrete"), world.game.materialNamed("worlds:crystal"));
    world.claim(Topic.structures, "Below the void there is something to find: on the rock at the bottom, under some of the ground vertices near spawn, stand ruins of concrete with crystal at their heart.", ruins.found > 0, Measure.of("ground vertices searched", ruins.searched), Measure.of("ruins found on the bottom rock", ruins.found), Measure.of("crystal cells in them", ruins.hearts));
}

enum string INLAY_RIG = "inlay";
enum uint INLAY_RINGS = 2;
enum float INLAY_REACH = 0.35f;
enum uint INLAY_CELLS = 4 * 4 * 3;

struct Inlaid {
    Material wanted;
    Vec3!float up;
    uint cells;
    float highest = -float.infinity;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (graph.chunks.at(slot).voxels.at(cellIndex(graph.layout.dimension, x, y, z)) == wanted) {
                            cells += 1;
                            highest = higherOf(highest, frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).center().dot(up));
                        }
                    }
                }
            }
        }
    }
}

enum string INLAID_STONE = "base:limestone";

void structureInlay(ref Script world) {
    world.structure(INLAY_RIG);
    walk.spawn(world);
    Material stone = world.game.materialNamed(INLAID_STONE);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, stone, INLAY_RINGS);
    world.check(found.exists, "no inlaid stone lies within %u hops of where the rig starts", INLAY_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        world.game.generateWithin(world.game.characterState.position, Length(INLAY_REACH));
        Inlaid inlaid = Inlaid(stone, world.game.characterState.up);
        visitCells(world.game.world.graph, world.game.characterState.position, Length(INLAY_REACH), inlaid);
        float top = world.altitude().value + inlaid.highest;
        world.claim(Topic.structures, "A structure can paint only into what is solid: of a box that straddles flat ground, the cells under the ground take the material and the cells above it stay open.", inlaid.cells == INLAY_CELLS && top < 0, Measure.of("cells that took the material", inlaid.cells), Measure.of("cells of the box under the ground", INLAY_CELLS), Measure.of("highest of them above the ground", top));
    }
}

enum string EVERY_PORT_RIG = "everyport";
enum float EDGE_TOLERANCE = 0.01f;

void structurePortRule(ref Script world) {
    world.structure(EVERY_PORT_RIG);
    walk.spawn(world);
    Maybe!Position port = walk.ensurePort(world);
    bool started = walk.probeStartPort(world);
    world.check(port.exists, "found no port near where the rig starts");
    if (!world.isFailed) {
        float away = apartOn(world, walk.ensureStartVertex(world), port.value);
        float edge = world.game.world.graph.view.edgeOf();
        world.claim(Topic.structures, "A ground's own rule decides where its ports are: under a rule that takes every vertex, the vertex next to the world's start is a port, and the start itself never is.", !started && fabs(away - edge) < EDGE_TOLERANCE, Measure.of("nearest port from the start", away), Measure.of("one edge", edge));
    }
}

enum string FACED_PORT_RIG = "facedport";
enum uint FACED_VERTICES = 81;

void structurePortFaces(ref Script world) {
    world.structure(FACED_PORT_RIG);
    walk.spawn(world);
    walk.PortCensus census = walk.censusPorts(world, FACED_VERTICES);
    world.claim(Topic.structures, "A ground's rule is handed a site that lies in the ground, whichever way the asker stands: a rule that reads the four ground faces around a vertex answers an upright asker as it answers one lying in the ground.", census.asked == FACED_VERTICES && census.agreeing == census.asked && census.ports > 0 && census.ports < census.asked, Measure.of("vertices asked both ways", census.asked), Measure.of("answered the same", census.agreeing), Measure.of("ports among them", census.ports));
}

enum string ROLLED_PORT_RIG = "rolledport";

void structurePortRoll(ref Script world) {
    world.structure(ROLLED_PORT_RIG);
    world.check(!world.isFailed, "the rig with a port rule that rolls did not start");
    walk.ensurePort(world);
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A port rule that rolls is refused: once it is asked, the world stops with a message.", refused);
}

enum string OVERREACH_RIG = "overreach";
enum float REACH_AROUND = 0.35f;

void structureOverreach(ref Script world) {
    world.structure(OVERREACH_RIG);
    world.check(!world.isFailed, "the rig whose tile paints past its reach did not start");
    world.game.generateWithin(world.game.characterState.position, Length(REACH_AROUND));
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A tile that paints farther from its ground than the reach its world gave it is refused: once it runs, the world stops with a message.", refused);
}

enum string BACKGROWTH_RIG = "backgrowth";
enum int BACKGROWTH_LOOKED = 3;

void structureBackgrowth(ref Script world) {
    world.structure(BACKGROWTH_RIG);
    world.check(!world.isFailed, "the rig whose grown structure paints behind itself did not start");
    Graph* graph = &world.game.world.graph;
    SiteFrame ahead = graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), BACKGROWTH_LOOKED), 0);
    world.game.generateWithin(walk.columnPosition(world, ahead, 0, 0, 0), Length(REACH_AROUND));
    StructureProblem problem = growthProblem(world.game.world.graph);
    world.step();
    bool refused = world.takeFailure();
    world.claim(Topic.structures, "A structure that grows when someone comes near is refused if it paints back toward the world's start from its own corner: once it runs, the world stops with a message.", refused && problem.isPresent, Measure.of("refused", cast(int) refused));
}

enum string COUSINS_RIG = "cousins";
enum int COUSINS_AWAY = 10;
enum int COUSINS_SHARED_FROM = 6;
enum int COUSINS_ELSEWHERE = 20;
enum float COUSINS_SAMPLE_ASIDE = 4.5f;
enum size_t COUSINS_SAMPLES = 4;

void structureCousins(ref Script world) {
    Material[COUSINS_SAMPLES][2] seen;
    Gravity[COUSINS_SAMPLES][2] pulls;
    foreach (run; 0 .. 2) {
        world.structure(COUSINS_RIG);
        Graph* graph = &world.game.world.graph;
        SiteFrame root = rootSite(graph.anchorSlot);
        if (run == 1) {
            Array!NodeId waiting;
            collectWaitingGrowth(*graph, waiting);
            size_t before = waiting.length;
            SiteFrame behind = graph.view.turnSite(graph.view.turnSite(root, Turn.right), Turn.right);
            graph.ensureStructureAt(graph.view.moveToLevel(forwarded(behind, COUSINS_ELSEWHERE), 0).node);
            waiting.clear();
            collectWaitingGrowth(*graph, waiting);
            world.check(waiting.length == 1, "walking away ran the structure that grows near the start, so the two orders are the same order: %zu waited before and %zu after", before, waiting.length);
            waiting.release();
        }
        SiteFrame met = graph.view.moveToLevel(forwarded(root, COUSINS_AWAY + COUSINS_SHARED_FROM), 0);
        foreach (sample; 0 .. COUSINS_SAMPLES) {
            float y = COUSINS_SAMPLE_ASIDE;
            if (sample % 2 == 1) {
                y = -COUSINS_SAMPLE_ASIDE;
            }
            float along = COUSINS_SAMPLE_ASIDE + sample / 2;
            Position at = walk.columnPosition(world, met, COUSINS_SAMPLE_ASIDE, y, along);
            world.game.generateWithin(at, Length(world.game.blockLength().value));
            Maybe!Material held = walk.generatedAt(world, at);
            if (held.exists) {
                seen[run][sample] = held.value;
            }
            pulls[run][sample] = (*graph).ensureGravityAt(at);
        }
    }
    uint painted = 0;
    uint differing = 0;
    uint differingPulls = 0;
    foreach (sample; 0 .. COUSINS_SAMPLES) {
        if (seen[0][sample] != Material.none) {
            painted += 1;
        }
        if (seen[0][sample] != seen[1][sample]) {
            differing += 1;
        }
        if (fabs(pulls[0][sample].strength - pulls[1][sample].strength) > SHIP_WEIGHT_AGREES) {
            differingPulls += 1;
        }
    }
    world.claim(Topic.structures, "Where a structure that grows when someone comes near and one placed ahead of time paint and weigh the same cells, they come out the same whichever way the player went first.", painted > 0 && differing == 0 && differingPulls == 0, Measure.of("blocks read", COUSINS_SAMPLES), Measure.of("painted", painted), Measure.of("blocks differing", differing), Measure.of("weights differing", differingPulls));
}

enum double FAR_PEN_UNITS = 9;
enum double FAR_PEN_LENGTH = 0.5;
enum float FAR_PEN_RADIUS = 0.05f;
enum double FAR_PEN_SLACK = 1e-4;
enum size_t FAR_PEN_MOST_NODES = 64;
immutable double[3] FAR_PEN_HEADING = [0.6, 0.48, 0.64];

void farPenStroke(ref Script world) {
    world.plane(degrees(0));
    Graph* graph = &world.game.world.graph;
    uint root = graph.slotOf(ROOT_NODE).value;
    Moved!double frame = Moved!double.shift(Vec3!double(FAR_PEN_UNITS * FAR_PEN_HEADING[0], FAR_PEN_UNITS * FAR_PEN_HEADING[1], FAR_PEN_UNITS * FAR_PEN_HEADING[2]));
    PlacedStroke placed = placedStroke(graph.view, root, frame, FAR_PEN_LENGTH, FAR_PEN_RADIUS, FAR_PEN_RADIUS, Material.init, StrokeForm.built);
    double square = placed.stroke.start.minkowski(placed.stroke.start);
    Array!StrokeReached reached;
    StrokeWalk walk;
    walk.reach(graph.view, placed.node, placed.stroke, reached);
    world.check(fabs(square + 1) < FAR_PEN_SLACK, "a stroke drawn from a pen %.1f units from its node starts off the hyperboloid: its start's square is %.6f", FAR_PEN_UNITS, square);
    world.check(reached.length > 0 && reached.length <= FAR_PEN_MOST_NODES, "a short thin stroke drawn from a pen %.1f units from its node reached %zu nodes", FAR_PEN_UNITS, reached.length);
    reached.release();
    walk.release();
}
