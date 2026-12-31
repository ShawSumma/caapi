module check.walls;

import core.stdc.math : ceil;
import check.script : Script, degrees;
import check.walk : FLY_SPEED, LANDING_SECONDS, STRAIGHT_DOWN_DEGREES, isOf, nameOf;
import base.maybe : Maybe;
import common.character.controller : MovementMode;
import common.material : Material;
import plugins.controls.keys : Key;

immutable int[4] HEADINGS = [0, 90, 180, 270];
enum float CONTACT_SPEED_FRACTION = 0.8f;
enum double WALL_PUSH_SECONDS = 2.5;
enum float WALL_HOVER_PER_BLOCK = 0.1f;
enum float WALL_DISTANCE = 0.15f;
enum float WALL_HALF_WIDTH = 0.075f;
enum float ROW_STEP = 0.0125f;
enum float STEP_DEPTH = 0.075f;
enum uint BUILD_LAYERS = 3;

struct BuildLayer {
    uint slot;
    Material material;
}

BuildLayer[BUILD_LAYERS] buildLayers(ref const Script world) {
    return [BuildLayer(1, world.base.woodPlanks), BuildLayer(4, world.base.firedBrick), BuildLayer(5, world.base.limeBrick)];
}

void fly(ref Script world, float distance, Key key) {
    world.press(distance / FLY_SPEED, key);
}

void strafe(ref Script world, float distance) {
    if (distance > 0) {
        fly(world, distance, Key.right);
    } else if (distance < 0) {
        fly(world, -distance, Key.left);
    }
}

Key opposite(Key key) {
    if (key == Key.forward) {
        return Key.back;
    } else if (key == Key.back) {
        return Key.forward;
    } else if (key == Key.left) {
        return Key.right;
    } else {
        return Key.left;
    }
}

void buildLayer(ref Script world, Material below, Key key, uint steps) {
    const(char)[] name = nameOf(world, Maybe!Material.of(below));
    uint step = 0;
    while (step <= steps && !world.isFailed) {
        world.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        if (isOf(world.targetMaterial(), below)) {
            bool placed = world.placeBlock();
            world.check(placed, "placed a block on %.*s %u steps along the row", cast(int) name.length, name.ptr, step);
        }
        world.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
        if (step < steps) {
            fly(world, ROW_STEP, key);
        }
        step += 1;
    }
}

void buildRow(ref Script world, uint blocks, Key key, float length) {
    uint steps = cast(uint) ceil(length / ROW_STEP);
    BuildLayer[BUILD_LAYERS] layers = buildLayers(world);
    Material below = world.base.dirt;
    foreach (layer; 0 .. blocks) {
        world.material(layers[layer].slot);
        buildLayer(world, below, key, steps);
        below = layers[layer].material;
        if (layer + 1 < blocks) {
            fly(world, steps * ROW_STEP, opposite(key));
        }
    }
    world.material(layers[0].slot);
}

void hover(ref Script world, uint blocks) {
    world.mode(MovementMode.fly);
    fly(world, WALL_HOVER_PER_BLOCK * blocks, Key.jump);
}

void land(ref Script world) {
    world.step();
    world.mode(MovementMode.walk);
    world.wait(LANDING_SECONDS);
}

void buildWall(ref Script world, uint blocks) {
    hover(world, blocks);
    fly(world, WALL_DISTANCE, Key.forward);
    strafe(world, -WALL_HALF_WIDTH);
    buildRow(world, blocks, Key.right, 2 * WALL_HALF_WIDTH);
    strafe(world, -WALL_HALF_WIDTH);
    fly(world, WALL_DISTANCE, Key.back);
    land(world);
}

void buildStep(ref Script world) {
    hover(world, 1);
    fly(world, WALL_DISTANCE, Key.forward);
    strafe(world, -WALL_HALF_WIDTH);
    Key key = Key.right;
    uint rows = cast(uint) ceil(STEP_DEPTH / ROW_STEP);
    foreach (row; 0 .. rows + 1) {
        buildRow(world, 1, key, 2 * WALL_HALF_WIDTH);
        key = opposite(key);
        if (row < rows) {
            fly(world, ROW_STEP, Key.forward);
        }
    }
    if (key == Key.right) {
        strafe(world, WALL_HALF_WIDTH);
    } else {
        strafe(world, -WALL_HALF_WIDTH);
    }
    fly(world, WALL_DISTANCE + rows * ROW_STEP, Key.back);
    land(world);
}

void buildCorner(ref Script world, uint blocks) {
    hover(world, blocks);
    fly(world, WALL_DISTANCE, Key.forward);
    strafe(world, -WALL_HALF_WIDTH);
    buildRow(world, blocks, Key.right, 2 * WALL_HALF_WIDTH);
    buildRow(world, blocks, Key.back, WALL_DISTANCE);
    strafe(world, -WALL_HALF_WIDTH);
    land(world);
}
