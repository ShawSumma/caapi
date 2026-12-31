module check.limbs;

import check.areatrees : TreeColumn, treeNear;
import check.claims : Measure, Topic, claim;
import check.going : goTo;
import check.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SOUNDING_STRIDES, MoonWalker, TEMPLE_SEARCH_APART, ontoMoon, walkMoon;
import check.script : Script;
import check.shippaths : SHIP_LIGHT;
import walk = check.walk;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe;
import base.units : Length;
import client.world : Placement;
import common.material : Material, MaterialSet, has;
import common.position : Position;
import geometry.cube : DIRECTIONS;
import plugins.grounds.tags : TREE;
import plugins.mining.around : BlockSearch, BlockSpot, blocksWithin, coordsOfBlock, spotOf;
import plugins.session.game : Held;

enum float LIMBS_REACH = 1;
enum float LIMBS_BEYOND = 0.4f;
enum uint LIMB_HEIGHTS = 3;
enum uint LIMB_PLACES = 6;
enum uint TOUCHING = 3;

enum Hung : ubyte {
    adrift,
    held,
}

struct Limbs {
    uint wood;
    uint pieces;
    uint adrift;
    uint adriftBlocks;
}

struct Piece {
    Script* world;
    const(HashMap!(BlockSpot, uint))* known;
    Array!uint* queue;
    Array!Hung* seen;
    MaterialSet grown;
    Hung hung;

    void meet(Placement from, uint further) {
        foreach (direction; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(from, direction);
            if (!beside.exists) {
                hung = Hung.held;
            } else {
                const(uint)* index = known.find(spotOf(world.game, beside.value.at));
                if (index !is null && seen.ptr[*index] == Hung.adrift) {
                    seen.ptr[*index] = Hung.held;
                    queue.append(*index);
                } else if (index is null && further == TOUCHING && beside.value.material != Material.none && !grown.has(beside.value.material)) {
                    hung = Hung.held;
                } else if (index is null && isWoodBeyond(beside.value.material)) {
                    hung = Hung.held;
                }
                if (further > 1) {
                    meet(beside.value.at, further - 1);
                }
            }
        }
    }

    bool isWoodBeyond(Material material) const {
        return treeWood(*world).has(material);
    }
}

MaterialSet treeWood(ref const Script world) {
    Material[6] wood = [world.base.oakLog, world.base.birchLog, world.base.spruceLog, world.base.mushroomStem, world.base.flowerStem, world.content.laid.ship.fernStalk];
    return MaterialSet.of(wood[]);
}

MaterialSet treeStuff(ref const Script world) {
    Material[7] leaves = [world.base.oakLeaves, world.base.birchLeaves, world.base.spruceLeaves, world.base.willowLeaves, world.base.mushroomCap, world.base.petals, world.base.fern];
    return MaterialSet.of(leaves[]);
}

void limbsAround(ref Script world, Position at, ref Limbs found) {
    world.game.generateWithin(at, Length(LIMBS_REACH + LIMBS_BEYOND));
    BlockSearch wood = blocksWithin(world.game, at, Length(LIMBS_REACH), treeWood(world));
    HashMap!(BlockSpot, uint) known;
    Array!Hung seen;
    Array!uint queue;
    foreach (index, ref block; wood.found.slice()) {
        known.insert(block.at, cast(uint) index);
        seen.append(Hung.adrift);
    }
    found.wood += wood.found.length;
    foreach (first; 0 .. wood.found.length) {
        if (seen.ptr[first] == Hung.adrift) {
            seen.ptr[first] = Hung.held;
            queue.clear();
            queue.append(cast(uint) first);
            Piece piece = Piece(&world, &known, &queue, &seen, treeStuff(world));
            size_t next = 0;
            while (next < queue.length) {
                BlockSpot from = wood.found.ptr[queue.ptr[next]].at;
                piece.meet(Placement(from.chunk, coordsOfBlock(world.game, from)), TOUCHING);
                next += 1;
            }
            found.pieces += 1;
            if (piece.hung == Hung.adrift) {
                found.adrift += 1;
                found.adriftBlocks += queue.length;
            }
        }
    }
    known.release();
    seen.release();
    queue.release();
    wood.release();
}

void claimJoined(ref Script world, string where, ref const Limbs found) {
    world.claim(Topic.structures, "The limbs of trees are whole: every piece of a tree's wood touches the next, corner to corner at the least, all the way to the ground it stands on.", found.wood > 0 && found.adrift == 0, Measure.of("trees looked at", where), Measure.of("blocks of wood", found.wood), Measure.of("pieces", found.pieces), Measure.of("pieces that touch nothing", found.adrift), Measure.of("blocks in them", found.adriftBlocks));
}

void greatTreeLimbs(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    goTo(world, TREE);
    Maybe!TreeColumn tree = treeNear(world, world.game.characterState.position);
    world.check(tree.exists, "no great tree stands where the sight of one leads");
    if (!world.isFailed) {
        Limbs found;
        int cells = world.game.world.graph.layout.dimension;
        foreach (height; 0 .. LIMB_HEIGHTS) {
            limbsAround(world, walk.cellPosition(world, tree.value.base, 0, 0, tree.value.ground + cells * height), found);
        }
        claimJoined(world, "a great tree of Worlds", found);
    }
}

void ochreLimbs(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        Limbs found;
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (_; 0 .. LIMB_PLACES) {
            limbsAround(world, walker.at, found);
            walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
        }
        claimJoined(world, "Ochre's", found);
    }
}
