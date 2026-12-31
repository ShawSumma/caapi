module check.pipes;

import core.stdc.math : fabs;
import base.maybe : MaybeIndex;
import base.units : Time;
import base.vector3 : magnitude;
import check.bench : Bench, benchUnder, countIn, fillChest, isShowing, writeLine;
import check.claims : Measure, Topic, claim, link;
import check.script : Script;
import client.world : Placement;
import common.material : Material;
import geometry.cube : Cell;
import plugins.chests.storage : chestAt;
import plugins.crafting.items : Item, itemOf;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.pipes.pipes : PIPES, Parcel, parcelAt, shareMoved;
import plugins.screens.markers : wayTo;
import plugins.session.save : Writer;

enum uint MOVED = 5;
enum uint MORE = 20;
enum uint KEPT = 8;
enum uint PIPES_IN_LINE = 5;
enum uint PIPE_KINDS = 3;
enum double PIPE_PROBE_SECONDS = 0.01;
enum double MOST_PIPE_SECONDS = 4;
immutable double[PIPE_KINDS] PIPE_CARRY_SECONDS = [0.2, 0.1, 0.05];
enum double PIPE_SLACK_SECONDS = 0.12;
enum double FOUND_CHEST_SECONDS = 4;

void pipesFaster(ref Script world) {
    Material[PIPE_KINDS] pipes = [world.blocks.pipe, world.blocks.ironPipe, world.blocks.steelPipe];
    double[PIPE_KINDS] took = 0;
    uint right = 0;
    Bench bench = benchUnder(world);
    world.setTimestep(Time(PIPE_PROBE_SECONDS));
    foreach (kind, pipe; pipes) {
        if (!world.isFailed) {
            ubyte lane = cast(ubyte)(2 + 3 * kind);
            BlockSpot from = bench.set(world, Cell(1, lane, 6), world.blocks.chest);
            bench.set(world, Cell(2, lane, 6), world.blocks.pipeInlet);
            foreach (along; 0 .. PIPES_IN_LINE) {
                bench.set(world, Cell(cast(ubyte)(3 + along), lane, 6), pipe);
            }
            bench.set(world, Cell(8, lane, 6), world.blocks.pipeOutlet);
            bench.set(world, Cell(9, lane, 6), world.blocks.chest);
            fillChest(world, from, itemOf(world.base.dirt), 1);
            double waited = 0;
            while (world.game.pipes.parcels.length == 0 && waited < MOST_PIPE_SECONDS) {
                world.step();
                waited += PIPE_PROBE_SECONDS;
            }
            while (world.game.pipes.parcels.length > 0 && took[kind] < MOST_PIPE_SECONDS) {
                world.step();
                took[kind] += PIPE_PROBE_SECONDS;
            }
            if (fabs(took[kind] - PIPES_IN_LINE * PIPE_CARRY_SECONDS[kind]) < PIPE_SLACK_SECONDS) {
                right += 1;
            }
        }
    }
    world.claim(Topic.pipes, "A better pipe carries faster: an item takes a fifth of a second through each pipe, half that through an iron pipe and a quarter through a steel one.", right == PIPE_KINDS, Measure.of("pipes in line", PIPES_IN_LINE), Measure.of("seconds through plain pipes", took[0]), Measure.of("through iron pipes", took[1]), Measure.of("through steel pipes", took[2]));
}

void pipesCarry(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot from = bench.set(world, Cell(1, 5, 6), world.blocks.chest);
        BlockSpot inlet = bench.set(world, Cell(2, 5, 6), world.blocks.pipeInlet);
        bench.set(world, Cell(3, 5, 6), world.blocks.pipe);
        BlockSpot middle = bench.set(world, Cell(4, 5, 6), world.blocks.pipe);
        bench.set(world, Cell(5, 5, 6), world.blocks.pipe);
        bench.set(world, Cell(6, 5, 6), world.blocks.pipe);
        BlockSpot outlet = bench.set(world, Cell(7, 5, 6), world.blocks.pipeOutlet);
        BlockSpot into = bench.set(world, Cell(8, 5, 6), world.blocks.chest);
        Item dirt = itemOf(world.base.dirt);
        Item sand = itemOf(world.base.sand);
        writeLine(world, inlet, 1, "dirt");
        fillChest(world, from, dirt, MOVED);
        fillChest(world, from, sand, MOVED);
        uint shown = 0;
        foreach (_; 0 .. 60) {
            world.wait(0.1);
            MaybeIndex!uint carried = parcelAt(world.game, middle);
            if (carried.exists) {
                const(Parcel)* parcel = &world.game.pipes.parcels.ptr[carried.value];
                float first = shareMoved(world.game, *parcel);
                world.step();
                MaybeIndex!uint still = parcelAt(world.game, middle);
                if (parcel.from.exists && wayTo(world.game, parcel.from.value, middle).magnitude == 1 && still.exists && shareMoved(world.game, world.game.pipes.parcels.ptr[still.value]) >= first) {
                    shown += 1;
                }
            }
        }
        uint moved = countIn(world, into, dirt);
        world.claim(Topic.pipes, "An inlet takes items out of a chest one at a time, pipes carry them and an outlet puts them into another chest, and none is lost.", moved == MOVED && countIn(world, from, dirt) == 0 && world.game.pipes.parcels.length == 0, Measure.of("put in", MOVED), Measure.of("came out", moved));
        world.claim(Topic.pipes, "An inlet told what to move moves only that.", countIn(world, from, sand) == MOVED && countIn(world, into, sand) == 0);
        world.claim(Topic.pipes, "An item in a pipe is shown on its way from the block it came out of, further along the longer it has been there.", shown > 0 && isShowing(world, middle, world.blocks.pipe), Measure.of("times seen on its way", shown));
        bench.set(world, Cell(7, 4, 6), world.blocks.thinWire);
        bench.set(world, Cell(8, 4, 6), world.blocks.tally);
        writeLine(world, outlet, 0, "dirt < 8");
        world.wait(0.2);
        fillChest(world, from, dirt, MORE);
        world.wait(8);
        uint held = countIn(world, into, dirt);
        uint waiting = 0;
        foreach (ref parcel; world.game.pipes.parcels.slice()) {
            waiting += parcel.stack.count;
        }
        uint left = countIn(world, from, dirt);
        world.link(Topic.signals, Topic.pipes, "A tally on a chest and a condition on its outlet keep the chest at a set number, and everything else waits.", held == KEPT && held + waiting + left == MOVED + MORE, Measure.of("in the chest", held), Measure.of("in the pipes", waiting), Measure.of("left behind", left));
        Writer writer;
        PIPES.write(world.game, writer);
        size_t parcels = world.game.pipes.parcels.length;
        world.game.pipes.clear();
        PIPES.read(world.game, writer.bytes.slice());
        writer.bytes.release();
        world.link(Topic.saves, Topic.pipes, "Items on their way through pipes are in the save.", world.game.pipes.parcels.length == parcels && world.game.pipes.inlets.length == 1, Measure.of("items in the pipes", parcels));
        uint before = world.game.inventory.countOf(dirt);
        Item pipe = itemOf(world.blocks.pipe);
        uint pipes = world.game.inventory.countOf(pipe);
        if (parcels > 0) {
            BlockSpot at = world.game.pipes.parcels.ptr[0].at;
            Material broken = world.game.materialAt(at.chunk, at.cell).value;
            world.game.world.setVoxel(at.chunk, coordsOfBlock(world.game, at), Material.none);
            world.game.collectBroken(world.game.inventory, at.chunk, at.cell, broken);
        }
        world.claim(Topic.pipes, "Breaking a pipe gives back the pipe and what was in it.", parcels > 0 && world.game.inventory.countOf(dirt) == before + 1 && world.game.inventory.countOf(pipe) == pipes + 1);
    }
}

void pipesFoundChest(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Placement at = Placement(bench.chunk, Cell(1, 5, 6));
        world.check(world.game.world.setVoxel(at.chunk, at.coords, world.blocks.chest), "could not lay a chest nobody placed");
        BlockSpot found = spotOf(world.game, at);
        bench.set(world, Cell(2, 5, 6), world.blocks.pipeInlet);
        bench.set(world, Cell(3, 5, 6), world.blocks.pipe);
        bench.set(world, Cell(4, 5, 6), world.blocks.pipeOutlet);
        BlockSpot into = bench.set(world, Cell(5, 5, 6), world.blocks.chest);
        bool untouched = !chestAt(world.game, found).exists;
        world.wait(FOUND_CHEST_SECONDS);
        uint moved = 0;
        MaybeIndex!uint filled = chestAt(world.game, into);
        if (filled.exists) {
            foreach (ref stack; world.game.chests.ptr[filled.value].held.slots) {
                moved += stack.count;
            }
        }
        world.claim(Topic.pipes, "An inlet beside a chest found in the world, never opened, takes out what was in it.", untouched && moved > 0, Measure.of("items carried into the other chest", moved));
    }
}
