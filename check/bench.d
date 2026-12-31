module check.bench;

import base.maybe : Maybe, MaybeIndex;
import check.script : Script, degrees;
import check.walk : STRAIGHT_DOWN_DEGREES, spawn;
import client.world : Placement;
import common.material : Material;
import common.node : ChunkId;
import geometry.cube : Cell;
import plugins.chests.storage : blockAt, chestAt, ensureChest;
import plugins.circuits.signallang : Signal;
import plugins.circuits.signals : keepLine;
import plugins.controls.input : Controls;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.screens.hud : Hud;
import plugins.screens.naming : Label;
import plugins.screens.ui : Act, Click, UiKind;
import plugins.screens.widgets : actOn;
import plugins.tags.tags : Placer;

immutable uint[2][8] SCREEN_SIZES = [[640, 360], [1280, 720], [1920, 1080], [720, 720], [1080, 1080], [640, 480], [720, 1280], [3440, 1440]];

struct Bench {
    ChunkId chunk;

    BlockSpot set(ref Script world, Cell at, Material material) {
        Placement spot = Placement(chunk, at);
        world.check(world.game.world.setVoxel(chunk, at, material), "could not set a block on the test bench");
        world.game.settlePlaced(Stack(itemOf(material), 1), material, spot, Placer.init);
        return spotOf(world.game, spot);
    }
}

Bench benchUnder(ref Script world) {
    world.plane(degrees(0));
    spawn(world);
    world.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
    world.step();
    world.check(world.game.aim.spot.exists, "nothing lies under the start of the test bench");
    return Bench(world.game.aim.spot.value.chunk);
}

void writeLine(ref Script world, BlockSpot at, uint line, string text) {
    Label label;
    foreach (letter; text) {
        label.append(letter);
    }
    world.game.machine = at.chunk;
    world.game.machineCell = at.cell;
    keepLine(world.game, line, label);
}

Signal letterSignal(char letter) {
    return Signal(letter - 'a' + 1);
}

bool isShowing(ref Script world, BlockSpot at, Material wanted) {
    Maybe!Material shown = world.game.materialAt(at.chunk, at.cell);
    return shown.exists && shown.value == wanted;
}

Material heldAt(ref Script world, BlockSpot spot) {
    return world.game.materialAt(spot.chunk, spot.cell).value;
}

void turnAt(ref Script world, BlockSpot spot) {
    world.check(world.game.turn(spot.chunk, coordsOfBlock(world.game, spot), heldAt(world, spot)), "a block that turns would not turn");
}

void actAt(ref Script world, BlockSpot at, Act act, uint index) {
    world.game.machine = at.chunk;
    world.game.machineCell = at.cell;
    world.game.apply(actOn(act, index), Click.primary);
}

uint wireIndex(ref const Script world, Material wire) {
    const(Material)[] wires = world.game.tables.signals.wires.slice();
    uint index = 0;
    while (index < wires.length && wires[index] != wire) {
        index += 1;
    }
    assert(index < wires.length);
    return index;
}

uint countIn(ref Script world, BlockSpot chest, Item item) {
    MaybeIndex!uint found = chestAt(world.game, chest);
    if (found.exists) {
        return world.game.chests.ptr[found.value].held.countOf(item);
    } else {
        return 0;
    }
}

void fillChest(ref Script world, BlockSpot chest, Item item, uint count) {
    uint index = ensureChest(world.game, chest, blockAt(world.game, chest));
    world.game.storeInto(world.game.chests.ptr[index].held, Stack(item, count));
}

uint hotspotsOf(ref const Hud hud, UiKind kind) {
    uint count = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind) {
            count += 1;
        }
    }
    return count;
}

uint overlappingControls(ref const Hud hud) {
    uint overlapping = 0;
    foreach (first, ref one; hud.hotspots.slice()) {
        foreach (ref other; hud.hotspots.slice()[first + 1 .. $]) {
            if (one.box.x + 1 < other.box.x + other.box.w && other.box.x + 1 < one.box.x + one.box.w && one.box.y + 1 < other.box.y + other.box.h && other.box.y + 1 < one.box.y + one.box.h) {
                overlapping += 1;
            }
        }
    }
    return overlapping;
}

void measureFit(ref Script world, ref Hud hud, ref Controls controls, ref uint broken) {
    foreach (size; SCREEN_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        uint overlapping = overlappingControls(hud);
        if (hud.overruns.cuts > 0 || hud.overruns.strays > 0 || overlapping > 0 || hud.overruns.semicolons > 0) {
            broken += 1;
            world.fail("screen %u station %u at %ux%u: %u texts cut (first: %s), %u points off the window, %u controls overlapping, %u texts with a semicolon (first: %s)", cast(uint) world.game.screen, cast(uint) world.game.workstation.id, size[0], size[1], hud.overruns.cuts, hud.overruns.first.ptr, hud.overruns.strays, overlapping, hud.overruns.semicolons, hud.overruns.punctuated.ptr);
        }
    }
}
