module app.scripts.walls;

import core.stdc.math : ceil;
import app.script : Script, degrees;
import app.scripts.walk : FLY_SPEED, LANDING_SECONDS, STRAIGHT_DOWN_DEGREES, isMaterial;
import common.character.controller : MovementMode;
import plugins.game.keys : Key;

enum float WALL_HOVER_PER_BLOCK = 0.1f;
enum float WALL_DISTANCE = 0.15f;
enum float WALL_HALF_WIDTH = 0.075f;
enum float ROW_STEP = 0.0125f;
enum float STEP_DEPTH = 0.075f;
enum string GROUND = "base:dirt";
immutable BuildLayer[3] BUILD_LAYERS = [BuildLayer(1, "base:wood-planks"), BuildLayer(4, "base:fired-brick"), BuildLayer(5, "base:lime-brick")];

struct BuildLayer {
    uint slot;
    string material;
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

void buildLayer(ref Script world, string below, Key key, uint steps) {
    uint step = 0;
    while (step <= steps && !world.isFailed) {
        world.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        if (world.isMaterial(world.targetMaterial(), below)) {
            bool placed = world.placeBlock();
            world.check(placed, "placed a block on %.*s %u steps along the row", cast(int) below.length, below.ptr, step);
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
    string below = GROUND;
    foreach (layer; 0 .. blocks) {
        world.material(BUILD_LAYERS[layer].slot);
        buildLayer(world, below, key, steps);
        below = BUILD_LAYERS[layer].material;
        if (layer + 1 < blocks) {
            fly(world, steps * ROW_STEP, opposite(key));
        }
    }
    world.material(BUILD_LAYERS[0].slot);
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
