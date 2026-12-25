module app.scripts.perception;

import core.stdc.math : coshf, fabs, fabsf, floor, sqrtf;
import app.script : Script, StepHook, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : IDEAL_RISE, Jump, LEAST_RISE_FRACTION, LEAST_WALKED_FRACTION, MOST_RISE_FRACTION, jumpHook;
import walk = app.scripts.walk;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.units : Length;
import base.vector3 : Vec3, minus, magnitude, scaled;
import client.meshing : Mesher, Quad;
import common.character.controller : MovementMode;
import common.character.features : Features, visitCells;
import common.color : ColorMatrix, SEEN_CHANNELS, Seen, SpectralFilter;
import common.detail : DETAIL_CORNERS, DetailSampler, VertexDetail;
import common.graph : Graph;
import common.material : has;
import common.neighbors : needsMesh;
import common.node : ChunkSlot, Level;
import common.perception : Bend, CHANNEL_COUNT, CHANNEL_NAMES, Channel, DIALS, GRAIN_FREQUENCIES, GRAIN_OCTAVES, GrainBands, OctaveFilter, Perception, SHAPE_OCTAVES, ViewEffects, effectiveFor;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import common.worldgen.structure : edgeCells, edgeLength, nodeToNode;
import contract.material : Material;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeToNode;
import geometry.lorentz : Point, Shift = Motion, Vec4;
import plugins.game.keys : Key;
import plugins.game.oresight : SIGHT_REFRESH, oreMaterials;
import plugins.game.senses : dial, feelAgain, undial;
import plugins.game.ui : DialTurn;

enum float EYE_AGREES = 1e-4f;
enum uint TURNS_TO_ONE = 10;

bool isSeen(Seen seen, float first, float second, float third) {
    return fabs(seen[0] - first) < EYE_AGREES && fabs(seen[1] - second) < EYE_AGREES && fabs(seen[2] - third) < EYE_AGREES;
}

Seen seenThrough(ref const ViewEffects view, Seen linear) {
    return ColorMatrix.of(view.eye, view.spectrum).seen(linear);
}

void perceptionEye(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Seen red = [1, 0, 0];
    Seen plain = seenThrough(world.game.world.view, red);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeGreen, DialTurn.up);
    }
    Seen mixed = seenThrough(world.game.world.view, red);
    float halfway = 1 / sqrtf(2.0f);
    foreach (_; 0 .. TURNS_TO_ONE) {
        world.game.dial(Channel.firstEyeFourth, DialTurn.up);
    }
    Seen further = seenThrough(world.game.world.view, red);
    float fourth = (1 + 1.0f / SEEN_CHANNELS) / sqrtf(3.0f);
    world.claim(Topic.perception, "What the eye sees of a color is the color's dot product with each of the eye's three directions in five dimensions.", isSeen(plain, 1, 0, 0) && isSeen(mixed, halfway, 0, 0) && isSeen(further, fourth, 0, 0), Measure.of("red seen by the plain eye", plain[0]), Measure.of("with the first direction halfway to green", mixed[0]), Measure.of("and then toward the fourth part too", further[0]));
}

bool isOnlyChanged(ref const Perception before, ref const Perception after, uint channel) {
    uint other = 0;
    while (other < CHANNEL_COUNT && (other == channel || before.level[other] == after.level[other])) {
        other += 1;
    }
    return other == CHANNEL_COUNT;
}

void perceptionDials(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.feelAgain();
    Perception before = world.game.perception;
    uint dialled = 0;
    foreach (channel; 0 .. CHANNEL_COUNT) {
        world.game.dial(cast(Channel) channel, DialTurn.up);
        Perception up = world.game.perception;
        bool moved = fabs(up.level[channel].value - before.level[channel].value - DIALS[channel].step) < EYE_AGREES;
        world.game.undial(cast(Channel) channel);
        Perception back = world.game.perception;
        if (moved && isOnlyChanged(before, up, channel) && isOnlyChanged(before, back, CHANNEL_COUNT)) {
            dialled += 1;
        } else {
            world.fail("the sense %.*s did not dial by its own step and nothing else", cast(int) CHANNEL_NAMES[channel].length, CHANNEL_NAMES[channel].ptr);
        }
    }
    world.claim(Topic.perception, "Every sense that reaches the picture or the body can be dialed by itself, and dialing it back leaves what is felt as it was.", dialled == CHANNEL_COUNT, Measure.of("senses dialed", dialled), Measure.of("senses there are", CHANNEL_COUNT));
    uint alone = 0;
    foreach (index, channel; FILTER_GAINS) {
        world.game.dial(channel, DialTurn.up);
        uint moved = filtersMoved(world.game.world.view);
        world.game.undial(channel);
        if (moved == 1u << index) {
            alone += 1;
        } else {
            world.fail("dialing %.*s moved the filters %u", cast(int) CHANNEL_NAMES[channel].length, CHANNEL_NAMES[channel].ptr, moved);
        }
    }
    world.claim(Topic.perception, "The filters of world shapes, surface color, the color spectrum and texture grain, and texture sharpening, are separate: the gain of each moves it and none of the others.", alone == FILTER_GAINS.length, Measure.of("gains that moved only their own filter", alone), Measure.of("gains tried", cast(uint) FILTER_GAINS.length));
}

immutable Channel[5] FILTER_GAINS = [Channel.shapeGain, Channel.patchGain, Channel.spectrumGain, Channel.grainGain, Channel.textureSharpen];

uint filtersMoved(ref const ViewEffects view) {
    uint moved = 0;
    if (!view.bend.isPlain()) {
        moved |= 1u << 0;
    }
    if (!view.patches.isPlain()) {
        moved |= 1u << 1;
    }
    SpectralFilter whole;
    GrainBands even;
    if (view.spectrum.gains[] != whole.gains[]) {
        moved |= 1u << 2;
    }
    if (view.grain.gains[] != even.gains[]) {
        moved |= 1u << 3;
    }
    if (view.sharpening.amount != 0) {
        moved |= 1u << 4;
    }
    return moved;
}

enum float NARROW_GRAIN_OCTAVES = 1;
enum float GRAIN_MIDDLE = 1;
enum uint GRAIN_MIDDLE_OCTAVE = 3;

void perceptionBands(ref Script world) {
    OctaveFilter muting = OctaveFilter(GRAIN_MIDDLE, NARROW_GRAIN_OCTAVES, 0, 1);
    GrainBands bands = GrainBands.of(muting);
    uint untouched = 0;
    foreach (octave, frequency; GRAIN_FREQUENCIES) {
        if (octave != GRAIN_MIDDLE_OCTAVE && bands.gains[octave] == 1 && bands.scales[octave] == 1) {
            untouched += 1;
        }
    }
    float gain = bands.gains[GRAIN_MIDDLE_OCTAVE];
    float moved = bands.scales[GRAIN_MIDDLE_OCTAVE] * GRAIN_FREQUENCIES[GRAIN_MIDDLE_OCTAVE];
    world.claim(Topic.perception, "A grain filter centred on one cycle per block and one octave wide, with no gain and a shift of one octave, mutes the octave at its centre, moves it to two cycles per block and leaves the other three as they were.", untouched == GRAIN_OCTAVES - 1 && fabs(gain) < EYE_AGREES && fabs(moved - 2 * GRAIN_MIDDLE) < EYE_AGREES, Measure.of("octaves left alone", untouched), Measure.of("gain at the centre", gain), Measure.of("cycles per block it moved to", moved));
}

enum Length SEAM_GENERATED = Length(1.0f);
enum float SEAM_NODES_WITHIN = 1.8f;
enum float SEAM_CELL = 0.001f;
enum float SEAM_SAME_VERTEX = 0.0003f;
enum float SEAM_MOST_APART_BLOCKS = 0.02f;
enum float SEAM_LEAST_MOVED_BLOCKS = 0.25f;
enum uint SEAM_LEAST_SHARED = 1000;
enum int SEAM_KEY_BITS = 21;

struct SeamKey {
    ulong packed;

    static SeamKey of(Vec3!int cell) {
        ulong mask = (1UL << SEAM_KEY_BITS) - 1;
        return SeamKey((cell.x & mask) | ((cell.y & mask) << SEAM_KEY_BITS) | ((cell.z & mask) << (2 * SEAM_KEY_BITS)));
    }

    size_t toHash() const {
        return cast(size_t) SplitMix(packed).next();
    }
}

struct SeamVertex {
    Vec3!float at;
    Vec3!float[SHAPE_OCTAVES] moved;
    ulong chunk;
    Maybe!uint next;
}

struct Seams {
    HashMap!(SeamKey, uint) cells;
    Array!SeamVertex vertices;
    uint shared_;
    uint displaced;
    float worst = 0;

    Maybe!uint matching(Vec3!float at) const {
        Maybe!uint found;
        foreach (offset; 0 .. 27) {
            Vec3!int cell = Vec3!int(cast(int) floor(at.x / SEAM_CELL) + offset % 3 - 1, cast(int) floor(at.y / SEAM_CELL) + offset / 3 % 3 - 1, cast(int) floor(at.z / SEAM_CELL) + offset / 9 - 1);
            const(uint)* head = cells.find(SeamKey.of(cell));
            if (head !is null && !found.exists) {
                Maybe!uint index = Maybe!uint.of(*head);
                while (index.exists && !(vertices.ptr[index.value].at.minus(at).magnitude < SEAM_SAME_VERTEX)) {
                    index = vertices.ptr[index.value].next;
                }
                found = index;
            }
        }
        return found;
    }

    void add(SeamVertex vertex, float block) {
        Maybe!uint found = matching(vertex.at);
        if (!found.exists) {
            SeamKey key = SeamKey.of(Vec3!int(cast(int) floor(vertex.at.x / SEAM_CELL), cast(int) floor(vertex.at.y / SEAM_CELL), cast(int) floor(vertex.at.z / SEAM_CELL)));
            uint* head = cells.find(key);
            if (head is null) {
                cells.insert(key, cast(uint) vertices.length);
            } else {
                vertex.next = Maybe!uint.of(*head);
                *head = cast(uint) vertices.length;
            }
            vertices.append(vertex);
            if (vertex.moved[SHAPE_OCTAVES - 1].minus(vertex.at).magnitude > SEAM_LEAST_MOVED_BLOCKS * block) {
                displaced += 1;
            }
        } else if (vertices.ptr[found.value].chunk != vertex.chunk) {
            shared_ += 1;
            foreach (octave; 0 .. SHAPE_OCTAVES) {
                worst = higherOf(worst, vertices.ptr[found.value].moved[octave].minus(vertex.moved[octave]).magnitude / block);
            }
        }
    }

    void release() {
        cells.release();
        vertices.release();
    }
}

struct SeamNode {
    Shift!float transform;
    uint slot;
}

Vec3!float kleinIn(ref const SeamNode node, Corner corner, Vec4!float inCube) {
    Vec4!float placed = node.transform * (corner.cubeToNode * inCube);
    return Vec3!float(placed.c[0] / placed.c[3], placed.c[1] / placed.c[3], placed.c[2] / placed.c[3]);
}

void addSeamChunk(ref Script world, ref Seams seams, ref Mesher mesher, ref DetailSampler sampler, ref const SeamNode node, Corner corner) {
    const(Graph)* graph = &world.game.world.graph;
    ChunkSlot chunk = ChunkSlot(node.slot, corner);
    if ((*graph).needsMesh(chunk)) {
        const(Quad)[] quads = mesher.mesh(*graph, chunk, Level.fine).quads;
        sampler.begin(*graph, chunk);
        float block = cast(float)(edgeLength(graph.layout).value / edgeCells(graph.layout.dimension));
        foreach (ref quad; quads) {
            foreach (index; 0 .. DETAIL_CORNERS) {
                Vec3!int at = quad.voxel();
                at[(quad.axis() + 1) % 3] += cast(int)(index & 1);
                at[(quad.axis() + 2) % 3] += cast(int)(index >> 1);
                const(VertexDetail)* detail = sampler.vertexAt(at);
                Vec4!float raw = Vec4!float([graph.layout.gridToCube(at.x), graph.layout.gridToCube(at.y), graph.layout.gridToCube(at.z), 1]);
                SeamVertex vertex;
                vertex.at = kleinIn(node, corner, raw);
                vertex.chunk = cast(ulong) node.slot * CORNER_COUNT + corner;
                foreach (octave; 0 .. SHAPE_OCTAVES) {
                    vertex.moved[octave] = kleinIn(node, corner, raw - detail.normal * detail.heights[octave]);
                }
                seams.add(vertex, block);
            }
        }
    }
}

void perceptionShapeSeams(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Mesher mesher;
    DetailSampler sampler;
    mesher.setup(world.game.world.graph.layout.dimension, world.game.loaded.materials);
    sampler.setup(world.game.loaded.materials);
    Seams seams;
    uint nodes = 0;
    world.game.generateWithin(world.game.characterState.position, SEAM_GENERATED);
    Graph* graph = &world.game.world.graph;
    uint home = graph.slotOf(world.game.characterState.position.node).value;
    Point!float body = world.game.characterState.position.local * Point!float.origin();
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            SeamNode node = SeamNode(graph.view.nodeToNode(slot, home), slot);
            if ((node.transform * Point!float.origin()).coshDistance(body) < coshf(SEAM_NODES_WITHIN)) {
                nodes += 1;
                foreach (corner; 0 .. CORNER_COUNT) {
                    addSeamChunk(world, seams, mesher, sampler, node, cast(Corner) corner);
                }
            }
        }
    }
    world.claim(Topic.perception, "The world shape filter opens no crack: a corner of the surface that two chunks share is moved to the same place by both, at each of the three smoothing sizes it filters between.", seams.shared_ >= SEAM_LEAST_SHARED && seams.displaced > 0 && seams.worst < SEAM_MOST_APART_BLOCKS, Measure.of("nodes", nodes), Measure.of("corners shared between chunks", seams.shared_), Measure.of("corners moved more than a quarter block", seams.displaced), Measure.of("farthest apart, in blocks", seams.worst));
    seams.release();
    mesher.release();
    sampler.release();
}

enum uint SHAPE_TURNS = 6;
enum uint SHAPE_SPOTS = 12;
enum double SHAPE_WALK_SECONDS = 0.5;
enum double SHAPE_REST_SECONDS = 1;
enum double SHAPE_TURN_DEGREES = 50;
enum double SHAPE_LOOK_DEGREES = 50;
enum float SHAPE_AIM_APART_BLOCKS = 0.1f;
enum float SHAPE_MOST_GAP_SKINS = 3;
enum float SHAPE_MOST_DRIFT_BLOCKS = 0.01f;

float gapUnderFeet(ref Script world, Bend bend) {
    CharacterConfig body = world.game.character;
    Vec3!float foot = world.game.characterState.up.scaled(-(body.halfHeight - body.radius).value);
    Features features;
    features.begin(body.solid, bend);
    visitCells(world.game.world.graph, world.game.characterState.position, world.game.characterState.collisionReach(body, world.game.world.graph.layout), features);
    float nearest = float.infinity;
    foreach (ref quad; features.quads.slice()) {
        nearest = lowerOf(nearest, quad.distanceTo(foot));
    }
    features.release();
    return nearest - body.radius.value;
}

void perceptionShapeBody(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    foreach (_; 0 .. SHAPE_TURNS) {
        world.game.dial(Channel.shapeGain, DialTurn.up);
    }
    world.wait(SHAPE_REST_SECONDS);
    float skin = world.game.character.skin.value;
    float block = world.game.blockLength().value;
    uint standing = 0;
    uint aimed = 0;
    uint apart = 0;
    uint mined = 0;
    float drift = 0;
    foreach (_; 0 .. SHAPE_SPOTS) {
        world.look(degrees(SHAPE_TURN_DEGREES), degrees(0));
        world.press(SHAPE_WALK_SECONDS, Key.forward);
        world.wait(SHAPE_REST_SECONDS);
        float rested = world.traveled().value;
        world.wait(SHAPE_REST_SECONDS);
        drift = higherOf(drift, (world.traveled().value - rested) / block);
        float gap = gapUnderFeet(world, world.game.world.view.bend);
        if (world.isOnGround() && gap > 0 && gap < SHAPE_MOST_GAP_SKINS * skin) {
            standing += 1;
        }
        world.look(degrees(0), degrees(SHAPE_LOOK_DEGREES));
        Maybe!GraphCastHit bent = world.game.world.castCenterRay();
        Maybe!GraphCastHit plain = world.game.world.castRayFrom(world.game.world.cameraPosition, world.game.world.tanhReach, world.game.world.view.visible, Bend.init);
        if (bent.exists) {
            aimed += 1;
            if (plain.exists && fabsf(bent.value.tanhDistance - plain.value.tanhDistance) > SHAPE_AIM_APART_BLOCKS * block) {
                apart += 1;
            }
            if (world.breakBlock() && world.game.world.materialAtHit(bent.value) == Material.none) {
                mined += 1;
            }
        }
        world.look(degrees(0), degrees(-SHAPE_LOOK_DEGREES));
    }
    world.claim(Topic.perception, "A body at rest on altered ground stays where it is.", drift < SHAPE_MOST_DRIFT_BLOCKS, Measure.of("farthest moved in a second at rest, in blocks", drift));
    world.claim(Topic.perception, "With the shape of the ground altered, a body stands on the ground as it is seen, and the block it aims at and mines is the one seen there.", standing == SHAPE_SPOTS && aimed == SHAPE_SPOTS && mined == SHAPE_SPOTS && apart > 0, Measure.of("spots tried", SHAPE_SPOTS), Measure.of("stood on the altered surface", standing), Measure.of("aimed at a block", aimed), Measure.of("mined it", mined), Measure.of("aimed a tenth of a block nearer or farther than on plain blocks", apart));
}

enum uint ORE_RINGS = 6;
enum string SOUGHT_ORE = "base:sulfur";
enum float ORE_LIFT = 0.3f;
enum float ORE_DIVE = 0.8f;

void sightOre(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(ORE_DIVE / walk.NOCLIP_SPEED, Key.sink);
    Maybe!Position vein = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(SOUGHT_ORE), ORE_RINGS);
    world.check(vein.exists, "no sulfur lies within %u hops under spawn", ORE_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(vein.value, Length(ORE_LIFT));
        world.step();
        size_t blind = world.game.sought.length;
        world.perceive("base:ore-sight");
        world.wait(SIGHT_REFRESH.value);
        uint ores = 0;
        foreach (place; world.game.sought.slice()) {
            Maybe!Material held = walk.generatedAt(world, place);
            if (held.exists && oreMaterials(world.game).has(held.value)) {
                ores += 1;
            }
        }
        size_t seen = world.game.sought.length;
        world.claim(Topic.perception, "Ore sight finds ore through rock: with it, the ore cells within reach are sought, every one of them is ore, and without it none are.", blind == 0 && seen > 0 && ores == seen, Measure.of("sought without it", blind), Measure.of("sought with it", seen), Measure.of("of them ore", ores));
    }
}

enum string FELT_PRESET = "base:heavy";
enum double FELT_WALK_SECONDS = 3;
enum float MOST_WALKED_FRACTION = 1.001f;

void perceptionBody(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.perceive(FELT_PRESET);
    CharacterConfig felt = world.game.character.effectiveFor(world.game.perception);
    world.check(felt.walkSpeed.value < walk.SPEED && felt.jumpHeight.value < IDEAL_RISE, "the preset should slow walking and lower the jump, but walks at %.4f and jumps %.4f", felt.walkSpeed.value, felt.jumpHeight.value);
    float standing = world.altitude().value;
    Jump jump = Jump(standing, 0);
    world.onStep(StepHook(&jumpHook, &jump));
    world.press(0.1, Key.jump);
    world.wait(1.5);
    world.onStep(StepHook.init);
    float rise = jump.apex - standing;
    world.link(Topic.perception, Topic.movement, "Perception that lowers the jump height lowers the jump by as much.", rise >= LEAST_RISE_FRACTION * felt.jumpHeight.value && rise <= MOST_RISE_FRACTION * felt.jumpHeight.value, Measure.of("rose", rise), Measure.of("felt jump height", felt.jumpHeight.value), Measure.of("jump height without it", world.game.character.jumpHeight.value));
    walk.checkStanding(world, "after the heavy jump");
    float start = world.traveled().value;
    world.press(FELT_WALK_SECONDS, Key.forward);
    float walked = world.traveled().value - start;
    float free = felt.walkSpeed.value * FELT_WALK_SECONDS;
    world.link(Topic.perception, Topic.movement, "Perception that lowers the walk speed slows the walk by as much.", walked >= LEAST_WALKED_FRACTION * free && walked <= MOST_WALKED_FRACTION * free, Measure.of("walked", walked), Measure.of("felt walk speed times the time", free), Measure.of("walk speed without it", world.game.character.walkSpeed.value));
}
