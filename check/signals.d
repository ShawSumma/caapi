module check.signals;

import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length, Speed;
import base.vector3 : Vec3;
import check.bench : Bench, actAt, benchUnder, countIn, fillChest, isShowing, letterSignal, measureFit, turnAt, wireIndex, writeLine;
import check.claims : Measure, Topic, claim, link;
import check.script : Script;
import client.marks : MARK_SIDES, joinsOfColumn;
import client.meshing : AXIS_SHIFT, Mesher, REVERSED_BIT, WINDOWS_PER_SIDE, WINDOW_SHIFT;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.node : ChunkSlot, Level;
import common.position : Position;
import geometry.cube : Cell, DIRECTIONS, boundaryOf;
import plugins.crafting.items : Item, itemOf;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : ChunkSupply, Held;
import plugins.game.hud : Hud;
import plugins.game.input : Controls, ENTER_KEY, typeText;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.naming : Label;
import plugins.game.save : Writer;
import plugins.game.signallang : Signal, signalOfItem;
import plugins.game.signals : Reads, RulePart, SETTINGS, SIGNALS, TAKES_LINE, fieldOf, isSignalBlock, keepField, signalAt;
import plugins.game.signalscreen : addRule, chooseReads, eraseWord, openSignals, setField, turnHeard, turnSent, writeLetter;
import plugins.game.ui : Click, UiAction;
import plugins.game.widgets : actOn;

enum uint MINUS_DIGIT = 10;
enum double SLEEP_SECONDS = 4;
enum Speed OUTRUN_SPEED = Speed(3.0f);
enum double OUTRUN_SECONDS = 4;
enum int COUNTED_SECONDS = 2;
enum uint MOVED = 5;
enum uint KEPT = 8;
enum uint MOST_FACES = 6;

void signalsLogic(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), world.blocks.lever);
        bench.set(world, Cell(2, 3, 3), world.blocks.thinWire);
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), world.blocks.logicBlock);
        bench.set(world, Cell(4, 3, 3), world.blocks.thinWire);
        BlockSpot after = bench.set(world, Cell(5, 3, 3), world.blocks.thinWire);
        BlockSpot lamp = bench.set(world, Cell(6, 3, 3), world.blocks.signalLamp);
        BlockSpot door = bench.set(world, Cell(5, 4, 3), world.blocks.signalDoor);
        writeLine(world, logic, 0, "b = a + 2");
        writeLine(world, logic, 1, "c = b * b");
        writeLine(world, lamp, 0, "b > 2");
        writeLine(world, door, 0, "c = 9");
        world.wait(0.2);
        int idle = signalAt(world.game, after, letterSignal('b'));
        bool dark = isShowing(world, lamp, world.blocks.signalLamp) && isShowing(world, door, world.blocks.signalDoor);
        turnAt(world, lever);
        world.wait(0.2);
        int on = signalAt(world.game, after, letterSignal('b'));
        int squared = signalAt(world.game, after, letterSignal('c'));
        bool lit = isShowing(world, lamp, world.blocks.signalLampLit) && isShowing(world, door, world.blocks.signalDoorOpen);
        world.claim(Topic.signals, "A logic block makes its signals out of those on the wires touching it and puts them on the wires touching it, a line seeing what the lines above it made, and several signals share one network.", idle == 2 && on == 3 && squared == 9, Measure.of("lever off", idle), Measure.of("lever on", on), Measure.of("made from what a line made", squared));
        world.claim(Topic.signals, "A lamp lights and a door opens while the condition written on it holds.", dark && lit);
        turnAt(world, lever);
        world.wait(0.2);
        world.claim(Topic.signals, "When the condition no longer holds the lamp goes dark and the door closes.", isShowing(world, lamp, world.blocks.signalLamp) && isShowing(world, door, world.blocks.signalDoor));
        bench.set(world, Cell(2, 4, 3), world.blocks.leverOn);
        turnAt(world, lever);
        world.wait(0.2);
        int both = signalAt(world.game, after, letterSignal('b'));
        world.claim(Topic.signals, "What several blocks give a network is added up.", both == 4, Measure.of("two levers and 2", both));
        Writer writer;
        SIGNALS.write(world.game, writer);
        world.game.signals.clear();
        SIGNALS.read(world.game, writer.bytes.slice());
        writer.bytes.release();
        world.wait(0.2);
        world.link(Topic.saves, Topic.signals, "Signal blocks and what is written on them are in the save.", signalAt(world.game, after, letterSignal('b')) == both);
        world.check(world.game.world.setVoxel(after.chunk, coordsOfBlock(world.game, after), Material.none), "could not take a signal block away");
        world.wait(0.2);
        world.claim(Topic.signals, "Taking a block out of the line cuts it.", isShowing(world, lamp, world.blocks.signalLamp));
    }
}

void signalsDisplay(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), world.blocks.lever);
        BlockSpot logic = bench.set(world, Cell(2, 3, 3), world.blocks.logicBlock);
        bench.set(world, Cell(3, 3, 3), world.blocks.thinWire);
        bench.set(world, Cell(4, 3, 3), world.blocks.thinWire);
        BlockSpot ones = bench.set(world, Cell(3, 4, 3), world.blocks.signalDisplay);
        BlockSpot tens = bench.set(world, Cell(3, 2, 3), world.blocks.signalDisplay);
        BlockSpot hundreds = bench.set(world, Cell(4, 4, 3), world.blocks.signalDisplay);
        writeLine(world, logic, 0, "b = a * 99");
        writeLine(world, logic, 1, "c = 42 - b");
        BlockSpot[3] displays = [ones, tens, hundreds];
        foreach (display; displays) {
            writeLine(world, display, 0, "c");
        }
        writeLine(world, tens, 1, "1");
        writeLine(world, hundreds, 1, "2");
        world.wait(0.2);
        bool first = isShowing(world, ones, world.blocks.digits[2]) && isShowing(world, tens, world.blocks.digits[4]) && isShowing(world, hundreds, world.blocks.signalDisplay);
        turnAt(world, lever);
        world.wait(0.2);
        bool second = isShowing(world, ones, world.blocks.digits[7]) && isShowing(world, tens, world.blocks.digits[5]) && isShowing(world, hundreds, world.blocks.digits[MINUS_DIGIT]);
        world.claim(Topic.signals, "A display shows the digit it was told to of the number it was told to, blank before a number and a minus sign in front of one below zero.", first && second, Measure.of("first", 42), Measure.of("then", 42 - 99));
        Item blank = itemOf(world.blocks.signalDisplay);
        Material broken = world.game.materialAt(ones.chunk, ones.cell).value;
        uint before = world.game.inventory.countOf(blank);
        world.game.world.setVoxel(ones.chunk, coordsOfBlock(world.game, ones), Material.none);
        world.game.collectBroken(world.game.inventory, ones.chunk, ones.cell, broken);
        world.claim(Topic.signals, "A display gives back a blank display whatever it shows.", world.game.inventory.countOf(blank) == before + 1);
    }
}

void signalsColors(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot lever = bench.set(world, Cell(1, 3, 3), world.blocks.leverOn);
        BlockSpot red = bench.set(world, Cell(2, 3, 3), world.blocks.thinWire);
        BlockSpot green = bench.set(world, Cell(2, 4, 3), world.blocks.thickWire);
        BlockSpot logic = bench.set(world, Cell(3, 3, 3), world.blocks.logicBlock);
        BlockSpot blue = bench.set(world, Cell(4, 3, 3), world.blocks.dottedWire);
        BlockSpot second = bench.set(world, Cell(5, 3, 3), world.blocks.lever);
        writeLine(world, logic, 0, "b = a");
        world.wait(0.2);
        Signal a = letterSignal('a');
        Signal b = letterSignal('b');
        world.claim(Topic.signals, "Wires with different lines on them that touch do not share signals.", signalAt(world.game, red, a) == 1 && signalAt(world.game, green, a) == 0, Measure.of("on the wire given a lever", signalAt(world.game, red, a)), Measure.of("on the other wire beside it", signalAt(world.game, green, a)));
        int bothWays = signalAt(world.game, red, b) + signalAt(world.game, blue, b);
        actAt(world, logic, &turnHeard, wireIndex(world, world.blocks.dottedWire));
        actAt(world, logic, &turnSent, wireIndex(world, world.blocks.thinWire));
        turnAt(world, second);
        world.wait(0.2);
        int carried = signalAt(world.game, blue, b);
        int back = signalAt(world.game, red, b);
        int unheard = signalAt(world.game, red, a);
        world.claim(Topic.signals, "A logic block hears and sends on every kind of wire touching it until it is told otherwise; hearing thin and sending only on dotted, it carries a signal one way, and what is given on the dotted wire does not reach the thin one through it.", bothWays == 2 && carried == 1 && back == 0 && unheard == 1, Measure.of("on thin and dotted while it hears and sends on both", bothWays), Measure.of("on dotted", carried), Measure.of("back on thin", back), Measure.of("a on thin with a second lever on dotted", unheard));
        world.check(isShowing(world, lever, world.blocks.leverOn), "a lever turned by itself");
    }
}

void signalsTyped(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        bench.set(world, Cell(1, 3, 3), world.blocks.leverOn);
        BlockSpot logic = bench.set(world, Cell(2, 3, 3), world.blocks.logicBlock);
        BlockSpot after = bench.set(world, Cell(3, 3, 3), world.blocks.thinWire);
        world.game.machine = logic.chunk;
        world.game.machineCell = logic.cell;
        openSignals(world.game);
        Controls controls = Controls.make(world.game.linkage.extras);
        Hud hud;
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "A logic block's screen, its lines, the wires it hears and sends on and how to write a line, fits at every size.", broken == 0, Measure.of("that overran", broken));
        hud.build(world.game, controls, 1920, 1080);
        UiAction wanted = actOn(&addRule, 0);
        Maybe!UiAction found;
        foreach (ref spot; hud.hotspots.slice()) {
            if (spot.action == wanted) {
                found = Maybe!UiAction.of(spot.action);
            }
        }
        world.check(found.exists, "the logic block's screen offers no rule to add");
        if (found.exists) {
            immutable string[5] lines = ["1 + a * 3", "(1 + a) * 3", "c > 2 and b < 2 or a", "not c > 2", "a +"];
            foreach (index, line; lines) {
                uint rule = cast(uint) index;
                world.game.apply(actOn(&addRule, 0), Click.primary);
                world.game.apply(actOn(&setField, fieldOf(rule, RulePart.sent)), Click.primary);
                measureFit(world, hud, controls, broken);
                world.game.apply(actOn(&writeLetter, rule + 1), Click.primary);
                world.game.apply(actOn(&setField, fieldOf(rule, RulePart.worth)), Click.primary);
                world.game.apply(actOn(&eraseWord, 0), Click.primary);
                foreach (typed; line) {
                    typeText(world.game, typed);
                }
                measureFit(world, hud, controls, broken);
                controls.keyDown(world.game, ENTER_KEY, KeyStroke.first);
            }
            world.game.apply(actOn(&addRule, 0), Click.primary);
            keepField(world.game, fieldOf(5, RulePart.sent), Label.of("g"));
            keepField(world.game, fieldOf(5, RulePart.worth), Label.of("a * 5"));
            keepField(world.game, fieldOf(5, RulePart.when), Label.of("c > 2"));
            world.wait(0.2);
            int met = signalAt(world.game, after, letterSignal('g'));
            keepField(world.game, fieldOf(5, RulePart.when), Label.of("c > 9"));
            world.wait(0.2);
            int unmet = signalAt(world.game, after, letterSignal('g'));
            measureFit(world, hud, controls, broken);
            world.claim(Topic.signals, "A rule sends its value only while its condition is true, and nothing otherwise.", met == 5 && unmet == 0, Measure.of("while true", met), Measure.of("while not", unmet));
            world.claim(Topic.screens, "The rules of a logic block fit at every size while each part of them is written.", broken == 0, Measure.of("that overran", broken));
            world.game.closeScreen();
            world.wait(0.2);
            int product = signalAt(world.game, after, letterSignal('b'));
            int grouped = signalAt(world.game, after, letterSignal('c'));
            int either = signalAt(world.game, after, letterSignal('d'));
            int denied = signalAt(world.game, after, letterSignal('e'));
            int unfinished = signalAt(world.game, after, letterSignal('f'));
            world.claim(Topic.signals, "Lines typed on a logic block's screen are read as arithmetic is written: * before +, brackets first, comparisons before not, and before or, and a line that is not finished makes nothing.", product == 4 && grouped == 6 && either == 1 && denied == 0 && unfinished == 0, Measure.of("from b = 1 + a * 3", product), Measure.of("from c = (1 + a) * 3", grouped), Measure.of("from d = c > 2 and b < 2 or a", either), Measure.of("from e = not c > 2", denied), Measure.of("from f = a +", unfinished));
        }
        hud.release();
    }
}

void signalsAsleep(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), world.blocks.logicBlock);
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), world.blocks.thinWire);
        writeLine(world, logic, 0, "c = c + 1");
        world.wait(1);
        Position home = world.game.characterState.position;
        int before = signalAt(world.game, ring, letterSignal('c'));
        world.live();
        world.mode(MovementMode.noclip);
        world.game.character.noclipSpeed = OUTRUN_SPEED;
        world.hold(Key.forward);
        double waited = 0;
        while (!world.isFailed && world.game.materialAt(ring.chunk, ring.cell).exists && waited < OUTRUN_SECONDS * SLEEP_SECONDS) {
            world.wait(0.1);
            waited += 0.1;
        }
        world.release(Key.forward);
        bool gone = !world.game.materialAt(ring.chunk, ring.cell).exists;
        int left = signalAt(world.game, ring, letterSignal('c'));
        world.wait(SLEEP_SECONDS);
        int asleep = signalAt(world.game, ring, letterSignal('c'));
        world.game.supply = ChunkSupply.onDemand;
        world.game.placeAt(home, Length(0));
        world.game.generateWithin(home, Length(1));
        world.wait(0.5);
        int after = signalAt(world.game, ring, letterSignal('c'));
        world.link(Topic.world, Topic.signals, "A machine whose place is not loaded stands still and forgets nothing: a counter left far behind has not counted, and goes on from where it was when its place is loaded again.", gone && left >= before && asleep == left && after > left && after < left + 60, Measure.of("when its place unloaded", left), Measure.of("after waiting away from it", asleep), Measure.of("half a second after coming back", after));
    }
}

void signalsSettings(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Item dirt = itemOf(world.base.dirt);
        Item sand = itemOf(world.base.sand);
        Signal ofDirt = signalOfItem(dirt);
        BlockSpot from = bench.set(world, Cell(1, 5, 6), world.blocks.chest);
        bench.set(world, Cell(2, 5, 6), world.blocks.pipeInlet);
        bench.set(world, Cell(3, 5, 6), world.blocks.pipe);
        BlockSpot valve = bench.set(world, Cell(4, 5, 6), world.blocks.pipe);
        bench.set(world, Cell(5, 5, 6), world.blocks.pipe);
        bench.set(world, Cell(6, 5, 6), world.blocks.pipeOutlet);
        BlockSpot into = bench.set(world, Cell(7, 5, 6), world.blocks.chest);
        BlockSpot red = bench.set(world, Cell(7, 6, 6), world.blocks.thinWire);
        BlockSpot green = bench.set(world, Cell(7, 4, 6), world.blocks.thickWire);
        BlockSpot gate = bench.set(world, Cell(4, 6, 6), world.blocks.dottedWire);
        BlockSpot lever = bench.set(world, Cell(4, 7, 6), world.blocks.lever);
        BlockSpot other = bench.set(world, Cell(4, 4, 6), world.blocks.coredWire);
        bench.set(world, Cell(4, 3, 6), world.blocks.leverOn);
        BlockSpot[2] set = [into, valve];
        foreach (at; set) {
            world.game.closeScreen();
            world.game.machine = at.chunk;
            world.game.machineCell = at.cell;
            openSignals(world.game);
            Hud hud;
            Controls controls = Controls.make(world.game.linkage.extras);
            uint broken = 0;
            measureFit(world, hud, controls, broken);
            world.claim(Topic.screens, "The circuit settings of a chest and of a pipe fit at every size.", broken == 0, Measure.of("that overran", broken));
            hud.release();
            world.game.closeScreen();
        }
        fillChest(world, into, dirt, KEPT);
        actAt(world, into, &chooseReads, Reads.contents);
        world.wait(0.2);
        world.claim(Topic.signals, "A chest told to read out what it holds gives it to the wires touching it, of every kind.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == KEPT, Measure.of("held", KEPT), Measure.of("on the thin wire", signalAt(world.game, red, ofDirt)), Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        actAt(world, into, &turnSent, wireIndex(world, world.blocks.thickWire));
        world.wait(0.2);
        world.claim(Topic.signals, "A block told not to send on a kind of wire sends nothing on it.", signalAt(world.game, red, ofDirt) == KEPT && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        writeLine(world, valve, 0, "a > 0");
        writeLine(world, valve, 1, "dirt");
        actAt(world, valve, &turnHeard, wireIndex(world, world.blocks.coredWire));
        actAt(world, valve, &chooseReads, Reads.passing);
        actAt(world, valve, &turnSent, wireIndex(world, world.blocks.coredWire));
        fillChest(world, from, dirt, MOVED);
        fillChest(world, from, sand, MOVED);
        world.wait(3);
        uint shut = countIn(world, into, dirt);
        uint passed = 0;
        turnAt(world, lever);
        foreach (_; 0 .. 400) {
            world.step();
            passed += signalAt(world.game, gate, ofDirt);
        }
        uint open = countIn(world, into, dirt);
        world.claim(Topic.pipes, "A pipe with a condition carries nothing while it does not hold, by the kinds of wire it was told to hear, and only the item it was told to let in.", shut == KEPT && open == KEPT + MOVED && countIn(world, into, sand) == 0, Measure.of("in the far chest while shut", shut), Measure.of("while open", open), Measure.of("of another item", countIn(world, into, sand)));
        world.claim(Topic.signals, "A pipe told to read out each item as it passes gives one tick of signal for each.", passed >= MOVED && signalAt(world.game, gate, ofDirt) == 0 && signalAt(world.game, other, ofDirt) == 0, Measure.of("items", MOVED), Measure.of("steps a signal was seen on", passed));
        writeLine(world, into, TAKES_LINE, "dirt < 8");
        world.wait(0.2);
        fillChest(world, from, dirt, MOVED);
        world.wait(3);
        world.claim(Topic.pipes, "A chest with a condition on taking is given nothing while it does not hold.", countIn(world, into, dirt) == open, Measure.of("held before", open), Measure.of("held after", countIn(world, into, dirt)));
        Writer blocks;
        Writer settings;
        SIGNALS.write(world.game, blocks);
        SETTINGS.write(world.game, settings);
        world.game.signals.clear();
        SIGNALS.read(world.game, blocks.bytes.slice());
        SETTINGS.read(world.game, settings.bytes.slice());
        world.wait(0.2);
        world.link(Topic.saves, Topic.signals, "What a block reads out and the kinds of wire it hears and sends on are in the save.", signalAt(world.game, red, ofDirt) == open && signalAt(world.game, green, ofDirt) == 0, Measure.of("on the thin wire", signalAt(world.game, red, ofDirt)), Measure.of("on the thick wire", signalAt(world.game, green, ofDirt)));
        blocks.bytes.release();
        settings.bytes.release();
    }
}

struct FaceJoins {
    uint[MOST_FACES] counts;
    uint faces;
    uint all;
}

FaceJoins joinsOn(ref Script world, Placement at) {
    FaceJoins made;
    Graph* graph = &world.game.world.graph;
    Mesher mesher;
    mesher.setup(graph.layout.dimension, graph.materials);
    foreach (ref quad; mesher.mesh(*graph, ChunkSlot(graph.slotOf(at.chunk.node).value, at.chunk.corner), Level.fine).quads) {
        Vec3!int solid = quad.voxel();
        if (((quad.posAxis >> AXIS_SHIFT) & REVERSED_BIT) != 0) {
            solid[quad.axis()] -= 1;
        }
        if (solid == at.coords.as!int()) {
            uint joined = joinsOfColumn(((quad.materialWindow >> WINDOW_SHIFT) & (WINDOWS_PER_SIDE * WINDOWS_PER_SIDE - 1)) % WINDOWS_PER_SIDE);
            uint count = 0;
            foreach (side; 0 .. MARK_SIDES) {
                if ((joined & (1u << side)) != 0) {
                    count += 1;
                }
            }
            made.counts[made.faces] = count;
            made.faces += 1;
            made.all += count;
        }
    }
    mesher.release();
    return made;
}

uint mostJoined(ref const FaceJoins joins) {
    uint most = 0;
    foreach (count; joins.counts[0 .. joins.faces]) {
        most = higherOf(most, count);
    }
    return most;
}

void layInAir(ref Script world, Placement at, Material material) {
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(at, direction);
        if (beside.exists && !world.game.tables.signals.isSignalBlock(beside.value.material)) {
            world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, Material.none);
        }
    }
    world.check(world.game.world.setVoxel(at.chunk, at.coords, material), "could not lay a wire");
}

void signalsMarks(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        Material wire = world.blocks.thinWire;
        Placement middle = Placement(bench.chunk, Cell(5, 5, 5));
        layInAir(world, middle, wire);
        uint[5] seen;
        seen[0] = joinsOn(world, middle).all;
        immutable Cell[4] arms = [Cell(4, 5, 5), Cell(6, 5, 5), Cell(5, 4, 5), Cell(5, 6, 5)];
        bool right = seen[0] == 0;
        foreach (laid, arm; arms) {
            layInAir(world, Placement(bench.chunk, arm), wire);
            FaceJoins joins = joinsOn(world, middle);
            seen[laid + 1] = mostJoined(joins);
            right = right && seen[laid + 1] == laid + 1 && joins.faces == MOST_FACES - laid - 1;
        }
        world.claim(Topic.signals, "The mark on a wire runs to each side where a wire of its kind lies beside it: none alone, then an end, a line, a T and a cross as the sides fill.", right, Measure.of("alone", seen[0]), Measure.of("one beside it", seen[1]), Measure.of("two", seen[2]), Measure.of("three", seen[3]), Measure.of("four", seen[4]));
        layInAir(world, Placement(bench.chunk, arms[3]), world.blocks.thickWire);
        FaceJoins mixed = joinsOn(world, middle);
        world.claim(Topic.signals, "The mark on a wire does not run to a wire of another kind.", mixed.counts[0] <= 3 && mixed.counts[1] <= 3, Measure.of("sides it runs to", mixed.counts[0]));
        layInAir(world, Placement(bench.chunk, arms[3]), world.blocks.logicBlock);
        FaceJoins meeting = joinsOn(world, middle);
        world.claim(Topic.signals, "The mark on a wire runs on into a logic block touching it, which hears and sends on it.", mostJoined(meeting) == 4, Measure.of("sides it runs to", mostJoined(meeting)));
        ubyte last = cast(ubyte)(world.game.world.graph.layout.dimension - 1);
        uint crossed = 0;
        foreach (direction; DIRECTIONS) {
            Cell edge = Cell(9, 9, 9);
            edge[direction.axis] = boundaryOf(cast(ubyte)(last + 1), direction.sign);
            Placement near = Placement(bench.chunk, edge);
            Maybe!Held far = world.game.heldBeside(near, direction);
            if (far.exists) {
                layInAir(world, near, wire);
                layInAir(world, far.value.at, wire);
                FaceJoins here = joinsOn(world, near);
                FaceJoins there = joinsOn(world, far.value.at);
                if (here.faces == MOST_FACES - 1 && there.faces == MOST_FACES - 1 && here.all == MOST_FACES - 2 && there.all == MOST_FACES - 2) {
                    crossed += 1;
                }
                world.game.world.setVoxel(near.chunk, near.coords, Material.none);
                world.game.world.setVoxel(far.value.at.chunk, far.value.at.coords, Material.none);
            }
        }
        world.claim(Topic.signals, "The marks on two wires meet across the border of a chunk, on every side of it.", crossed == DIRECTIONS.length, Measure.of("borders", DIRECTIONS.length), Measure.of("crossed", crossed));
    }
}

void signalsCounter(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot logic = bench.set(world, Cell(4, 8, 3), world.blocks.logicBlock);
        BlockSpot ring = bench.set(world, Cell(5, 8, 3), world.blocks.thinWire);
        writeLine(world, logic, 0, "c = c + 1");
        world.wait(0.2);
        int before = signalAt(world.game, ring, letterSignal('c'));
        world.wait(COUNTED_SECONDS);
        int counted = signalAt(world.game, ring, letterSignal('c')) - before;
        world.claim(Topic.signals, "A name a logic block makes is its own and reads what it made the tick before, not the wire it also hears it on: adding one each time, it counts sixty a second.", counted >= 60 * COUNTED_SECONDS - 2 && counted <= 60 * COUNTED_SECONDS + 2, Measure.of("counted", counted), Measure.of("seconds", COUNTED_SECONDS));
        writeLine(world, logic, 0, "c is c pulse 1");
        world.wait(0.2);
        world.claim(Topic.signals, "A line that is not understood makes nothing.", signalAt(world.game, ring, letterSignal('c')) == 0);
    }
}
