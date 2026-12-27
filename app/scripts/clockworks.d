module app.scripts.clockworks;

import core.stdc.math : fabsf;
import app.script : Script, degrees, materialNamed, named, recipeNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.savecopies : loadsBack;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length, Time;
import base.vector3 : scaled;
import client.world : Placement;
import common.character.controller : movedBy;
import common.position : Position;
import contract.material : Material;
import geometry.cube : DIRECTIONS, Direction, Sign;
import plugins.crafting.crafting : Product, Station, isConsumedBy;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.game.beacons : Beacon, sightingOf;
import plugins.game.bindings : Rules;
import plugins.game.clockworks : Waiting, chooseRecipe, clockworkAt, listedRecipe, recipesAt, setClockwork, stateText, stationAt, toggleGoing;
import plugins.game.crafts : craft, isNearStation;
import plugins.game.game : Game, Held, STATION_REACH;
import plugins.game.hud : LINE_CAPACITY;
import plugins.game.mining : requiredTierOf, tierOf;
import plugins.game.save : Writer, writeGame;
import plugins.game.storage : blockAt, chestAt, ensureChest;
import plugins.game.tags : Placer;

enum string LAB = "pharmacology:lab";
enum string LAB_STATION = "pharmacology:lab-station";
enum string ANVIL = "game:anvil";
enum string LEVER = "game:lever";
enum string CAST_VOTIVE = "worlds:cast-votive";
enum string CUT_LENS = "ship:cut-rising-lens";
enum string RISING_LENS = "ship:rising-lens";
enum string AURORA = "ship:oxygen-aurora";
enum string TEMPLE_IRON = "worlds:temple-iron";
enum string STEEL = "base:steel";
enum string GLASS = "base:glass";
enum string IRON_BAR = "game:iron-bar";
enum string IRON_PICKAXE = "game:iron-pickaxe";
enum string LOGIC_BLOCK = "game:logic-block";
enum uint ROW_CELLS = 9;
immutable string[ROW_CELLS] ROW = ["game:chest", "game:pipe-inlet", "game:pipe", "game:pipe-outlet", "", "game:pipe-inlet", "game:pipe", "game:pipe-outlet", "game:chest"];
enum uint SOURCE_CELL = 0;
enum uint STATION_CELL = 4;
enum uint KEPT_CELL = 8;
enum size_t ROW_SIDE = 0;
enum float ROW_LIFT_BLOCKS = 12;
enum float ANVIL_LIFT_BLOCKS = 4;
enum uint CAST_COUNT = 3;
enum uint LENS_GLASS = 3;
enum double MAKING_SECONDS = 20;
enum double HALF_MADE_SECONDS = 7;
enum double LENS_SECONDS = 6;
enum float AWAY_REACHES = 2;
enum float SAME_LEFT = 1e-4f;

struct Row {
    BlockSpot[ROW_CELLS] spots;

    BlockSpot station() const {
        return spots[STATION_CELL];
    }

    bool holds(BlockSpot at) const {
        size_t index = 0;
        while (index < ROW_CELLS && spots[index] != at) {
            index += 1;
        }
        return index < ROW_CELLS;
    }
}

Direction reversed(Direction direction) {
    if (direction.sign == Sign.plus) {
        return Direction(direction.axis, Sign.minus);
    } else {
        return Direction(direction.axis, Sign.plus);
    }
}

bool isBeside(Maybe!Held beside, Placement at) {
    return beside.exists && beside.value.at == at;
}

Maybe!Held onward(ref Script world, Placement at, Maybe!Placement from) {
    if (!from.exists) {
        return world.game.heldBeside(at, DIRECTIONS[ROW_SIDE]);
    } else {
        size_t back = 0;
        while (back < DIRECTIONS.length && !isBeside(world.game.heldBeside(at, DIRECTIONS[back]), from.value)) {
            back += 1;
        }
        if (back < DIRECTIONS.length) {
            return world.game.heldBeside(at, reversed(DIRECTIONS[back]));
        } else {
            return Maybe!Held.init;
        }
    }
}

bool contains(const(char)[] text, const(char)[] part) {
    size_t at = 0;
    while (at + part.length <= text.length && text[at .. at + part.length] != part) {
        at += 1;
    }
    return at + part.length <= text.length;
}

bool isToldOf(ref const Game game, const(char)[] part) {
    size_t index = 0;
    while (index < game.chat.length && !(contains(game.chat.ptr[index].written(), "Clockwork") && contains(game.chat.ptr[index].written(), part))) {
        index += 1;
    }
    return index < game.chat.length;
}

bool lay(ref Script world, Placement at, string name) {
    Material material = world.game.materialNamed(name);
    bool laid = world.game.world.setVoxel(at.chunk, at.coords, material);
    if (laid) {
        world.game.settlePlaced(Stack(world.game.named(name), 1), material, at, Placer.init);
    }
    return laid;
}

Position liftedBy(ref Script world, float blocks) {
    return world.game.world.graph.movedBy(world.game.characterState.position, world.game.characterState.up.scaled(blocks * world.game.blockLength().value));
}

void loadAround(ref Script world) {
    world.game.generateWithin(world.game.characterState.position, world.game.blockLength() * (ROW_CELLS + 2 * ROW_LIFT_BLOCKS));
}

Maybe!Row buildRow(ref Script world, string station) {
    Position above = liftedBy(world, ROW_LIFT_BLOCKS);
    loadAround(world);
    Maybe!BlockSpot first = spotAt(world.game, above);
    world.check(first.exists, "the cell %.0f blocks over the body lies in no loaded chunk", cast(double) ROW_LIFT_BLOCKS);
    Row row;
    uint laid = 0;
    if (first.exists) {
        Placement at = Placement(first.value.chunk, coordsOfBlock(world.game, first.value));
        Maybe!Placement from;
        bool open = true;
        while (open && laid < ROW_CELLS) {
            string part = ROW[laid];
            if (laid == STATION_CELL) {
                part = station;
            }
            open = lay(world, at, part);
            row.spots[laid] = spotOf(world.game, at);
            laid += 1;
            if (open && laid < ROW_CELLS) {
                Maybe!Held next = onward(world, at, from);
                open = next.exists;
                if (next.exists) {
                    from = Maybe!Placement.of(at);
                    at = next.value.at;
                }
            }
        }
    }
    world.check(laid == ROW_CELLS, "only %u of the %u blocks of the row of chests, pipes and station were laid", laid, ROW_CELLS);
    if (world.isFailed) {
        return Maybe!Row.init;
    } else {
        return Maybe!Row.of(row);
    }
}

MaybeIndex!uint listingOf(ref Script world, BlockSpot at, uint recipe) {
    Station station = stationAt(world.game, at).value;
    MaybeIndex!uint found;
    foreach (listed; 0 .. recipesAt(world.game.crafting.recipes.slice(), station)) {
        if (listedRecipe(world.game.crafting.recipes.slice(), station, listed) == MaybeIndex!uint.of(recipe)) {
            found = MaybeIndex!uint.of(listed);
        }
    }
    return found;
}

bool setInto(ref Script world, BlockSpot station, string recipe) {
    world.game.machine = station.chunk;
    world.game.machineCell = station.cell;
    world.game.store(Stack(world.game.tables.roles.clockworkItem, 1));
    setClockwork(world.game, 0);
    MaybeIndex!uint listed = listingOf(world, station, world.game.recipeNamed(recipe));
    if (listed.exists) {
        chooseRecipe(world.game, listed.value);
    }
    MaybeIndex!uint found = clockworkAt(world.game, station);
    return found.exists && world.game.clockworks.ptr[found.value].recipe == MaybeIndex!uint.of(world.game.recipeNamed(recipe)) && world.game.inventory.countOf(world.game.tables.roles.clockworkItem) == 0;
}

void fill(ref Script world, BlockSpot at, string name, uint count) {
    uint chest = ensureChest(world.game, at, blockAt(world.game, at));
    world.game.storeInto(world.game.chests.ptr[chest].held, Stack(world.game.named(name), count));
}

uint heldIn(ref Script world, BlockSpot at, Item item) {
    MaybeIndex!uint chest = chestAt(world.game, at);
    if (chest.exists) {
        return world.game.chests.ptr[chest.value].held.countOf(item);
    } else {
        return 0;
    }
}

uint ingredientsIn(ref Script world, BlockSpot at) {
    return heldIn(world, at, world.game.named(TEMPLE_IRON)) + heldIn(world, at, world.game.named(STEEL));
}

Waiting waitingAt(ref Script world, BlockSpot at) {
    MaybeIndex!uint found = clockworkAt(world.game, at);
    if (found.exists) {
        return world.game.clockworks.ptr[found.value].waiting;
    } else {
        return Waiting.recipe;
    }
}

Time leftAt(ref Script world, BlockSpot at) {
    MaybeIndex!uint found = clockworkAt(world.game, at);
    if (found.exists) {
        return world.game.clockworks.ptr[found.value].left;
    } else {
        return Time(0);
    }
}

void standAway(ref Script world) {
    Position away = walk.hopped(world, world.game.characterState.position, 0, AWAY_REACHES * STATION_REACH.value);
    world.game.generateWithin(away, world.game.bodyReach());
    world.game.placeAt(away, Length(0));
    world.wait(walk.SETTLE_SECONDS);
}

float distanceTo(ref Script world, BlockSpot at) {
    return world.game.sightingOf(Beacon(at.chunk, at.cell)).distance.value;
}

void startSurvival(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
}

void feedVotive(ref Script world, ref const Row row) {
    fill(world, row.spots[SOURCE_CELL], TEMPLE_IRON, CAST_COUNT);
    fill(world, row.spots[SOURCE_CELL], STEEL, CAST_COUNT);
}

void madeAway(ref Script world) {
    startSurvival(world);
    Maybe!Row built = buildRow(world, LAB);
    if (built.exists) {
        Row row = built.value;
        bool set = setInto(world, row.station, CAST_VOTIVE);
        feedVotive(world, row);
        standAway(world);
        float away = distanceTo(world, row.station);
        world.wait(MAKING_SECONDS);
        bool loaded = world.game.materialAt(row.station.chunk, row.station.cell).exists;
        uint made = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
        uint left = ingredientsIn(world, row.spots[SOURCE_CELL]) + ingredientsIn(world, row.station);
        world.claim(Topic.crafting, "A lab with a clockwork set to cast votives makes one by itself: three temple iron and three steel put in a chest go by inlet, pipe and outlet into the lab's store, and with the body away from the lab but its place loaded, a votive comes out through another inlet, pipe and outlet into a second chest, the ingredients spent.", set && loaded && away > STATION_REACH.value && made == 1 && left == 0 && world.game.inventory.countOf(world.game.tables.roles.votiveItem) == 0, Measure.of("clockwork set to cast votives", set), Measure.of("body's distance from the lab", away), Measure.of("reach at which the body works a station", STATION_REACH.value), Measure.of("lab loaded", loaded), Measure.of("votives in the far chest", made), Measure.of("temple iron and steel left", left));
        lateClockwork(world);
    }
}

enum string CUTTING_STATION = "worlds:cutting-station";
enum string CUTTING_WHEEL = "worlds:cutting-wheel";

void lateClockwork(ref Script world) {
    uint makers = 0;
    uint atLab = 0;
    uint atWheel = 0;
    uint wheels = 0;
    uint steelWheels = 0;
    foreach (ref recipe; world.game.crafting.recipes.slice()) {
        bool steely = world.game.named(STEEL).isConsumedBy(recipe);
        if (recipe.made.product == Product.item && recipe.made.item == world.game.tables.roles.clockworkItem) {
            const(char)[] station = world.game.crafting.stations.ptr[recipe.station.id].name;
            bool logical = world.game.named(LOGIC_BLOCK).isConsumedBy(recipe);
            makers += 1;
            if (station == LAB_STATION && steely && logical) {
                atLab += 1;
            } else if (station == CUTTING_STATION && logical) {
                atWheel += 1;
            }
        } else if (recipe.made.product == Product.item && recipe.made.item == world.game.named(CUTTING_WHEEL)) {
            wheels += 1;
            if (steely) {
                steelWheels += 1;
            }
        }
    }
    uint steelTier = world.game.tables.mining.requiredTierOf(world.game.materialNamed(STEEL));
    uint ironTier = world.game.tables.mining.tierOf(world.game.named(IRON_PICKAXE));
    world.claim(Topic.crafting, "A clockwork comes late by what it needs: it is made from a logic block, either with steel at a lab or at a cutting wheel, which is itself made with steel, and steel is mined only with an iron pickaxe or a better one.", atLab > 0 && atLab + atWheel == makers && wheels > 0 && steelWheels == wheels && steelTier == ironTier, Measure.of("recipes that make a clockwork", makers), Measure.of("of them with steel at a lab", atLab), Measure.of("of them at a cutting wheel", atWheel), Measure.of("recipes that make a cutting wheel", wheels), Measure.of("of them with steel", steelWheels), Measure.of("tier steel needs", steelTier), Measure.of("tier of an iron pickaxe", ironTier));
}

void saysWaiting(ref Script world) {
    startSurvival(world);
    Maybe!Row built = buildRow(world, LAB);
    if (built.exists) {
        Row row = built.value;
        bool set = setInto(world, row.station, CAST_VOTIVE);
        feedVotive(world, row);
        world.wait(MAKING_SECONDS);
        uint first = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
        Waiting dry = waitingAt(world, row.station);
        char[LINE_CAPACITY] buffer;
        const(char)[] said = "";
        MaybeIndex!uint found = clockworkAt(world.game, row.station);
        if (found.exists) {
            said = stateText(world.game, world.game.clockworks.ptr[found.value], buffer[]);
        }
        bool told = isToldOf(world.game, "temple iron");
        world.claim(Topic.crafting, "A clockwork that runs out stops and says so: after casting one votive from three temple iron and three steel, the lab's clockwork waits, its screen says it waits for temple iron, and a note says the same.", set && first == 1 && dry == Waiting.ingredients && contains(said, "temple iron") && told, Measure.of("votives made", first), Measure.of("its screen says", said), Measure.of("a note said so", told));
        toggleGoing(world.game, 0);
        feedVotive(world, row);
        world.wait(MAKING_SECONDS);
        uint stopped = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
        Waiting held = waitingAt(world, row.station);
        uint stored = ingredientsIn(world, row.station);
        toggleGoing(world.game, 0);
        world.wait(MAKING_SECONDS);
        uint resumed = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
        world.claim(Topic.crafting, "A clockwork can be stopped: stopped and fed again, the lab's store fills but nothing is cast, and started again it casts the second votive.", stopped == 1 && held == Waiting.stopped && stored == 2 * CAST_COUNT && resumed == 2, Measure.of("votives while stopped", stopped), Measure.of("ingredients in the store while stopped", stored), Measure.of("votives once started again", resumed));
    }
}

Maybe!Held besideRow(ref Script world, ref const Row row) {
    Placement station = Placement(row.station.chunk, coordsOfBlock(world.game, row.station));
    Maybe!Held found;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(station, direction);
        if (!found.exists && beside.exists && !row.holds(spotOf(world.game, beside.value.at))) {
            found = beside;
        }
    }
    return found;
}

void setGoing(ref Script world) {
    startSurvival(world);
    Maybe!Row built = buildRow(world, LAB);
    if (built.exists) {
        Row row = built.value;
        bool set = setInto(world, row.station, CAST_VOTIVE);
        Maybe!Held beside = besideRow(world, row);
        world.check(beside.exists && lay(world, beside.value.at, LEVER), "no lever could be laid beside the lab");
        if (!world.isFailed) {
            feedVotive(world, row);
            world.wait(MAKING_SECONDS);
            uint idle = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
            Waiting waiting = waitingAt(world, row.station);
            bool turned = world.game.turn(beside.value.at.chunk, beside.value.at.coords, world.game.materialNamed(LEVER));
            world.wait(MAKING_SECONDS);
            uint going = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
            world.claim(Topic.crafting, "A clockwork is set going by a signal: with a lever touching the lab, fed and left with the lever off it waits for its signal and casts nothing; turned on, the lever's signal sets it going and a votive comes out.", set && idle == 0 && waiting == Waiting.signal && turned && going == 1, Measure.of("votives with the lever off", idle), Measure.of("waits for its signal", waiting == Waiting.signal), Measure.of("lever turned on", turned), Measure.of("votives with the lever on", going));
        }
    }
}

void keptInSave(ref Script world) {
    startSurvival(world);
    Maybe!Row built = buildRow(world, LAB);
    if (built.exists) {
        Row row = built.value;
        bool set = setInto(world, row.station, CAST_VOTIVE);
        feedVotive(world, row);
        world.wait(HALF_MADE_SECONDS);
        Time before = leftAt(world, row.station);
        bool midway = waitingAt(world, row.station) == Waiting.nothing && before > Time(0) && before < world.game.crafting.recipes.ptr[world.game.recipeNamed(CAST_VOTIVE)].time;
        Writer writer;
        writeGame(world.game, writer);
        if (loadsBack(world, writer)) {
            loadAround(world);
            MaybeIndex!uint found = clockworkAt(world.game, row.station);
            bool recipeKept = found.exists && world.game.clockworks.ptr[found.value].recipe == MaybeIndex!uint.of(world.game.recipeNamed(CAST_VOTIVE));
            Time after = leftAt(world, row.station);
            world.wait(MAKING_SECONDS);
            uint made = heldIn(world, row.spots[KEPT_CELL], world.game.tables.roles.votiveItem);
            uint left = ingredientsIn(world, row.spots[SOURCE_CELL]) + ingredientsIn(world, row.station);
            world.link(Topic.crafting, Topic.saves, "A clockwork's work is kept in the save: saved and loaded back halfway through casting a votive, the lab keeps its clockwork, what it is set to and how long is left, and casts the votive with nothing lost.", set && midway && recipeKept && fabsf(after.value - before.value) < SAME_LEFT && made == 1 && left == 0, Measure.of("seconds left when saved", before.value), Measure.of("seconds left when loaded", after.value), Measure.of("still set to cast votives", recipeKept), Measure.of("votives made after loading", made), Measure.of("temple iron and steel left", left));
        }
        writer.bytes.release();
    }
}

void onlyWherePlayerCould(ref Script world) {
    startSurvival(world);
    Position above = liftedBy(world, ANVIL_LIFT_BLOCKS);
    loadAround(world);
    Maybe!BlockSpot spot = spotAt(world.game, above);
    world.check(spot.exists, "the cell %.0f blocks over the body lies in no loaded chunk", cast(double) ANVIL_LIFT_BLOCKS);
    if (!world.isFailed) {
        Placement at = Placement(spot.value.chunk, coordsOfBlock(world.game, spot.value));
        world.check(lay(world, at, ANVIL), "no anvil could be laid over the body");
        if (!world.isFailed) {
            BlockSpot anvil = spotOf(world.game, at);
            Station station = stationAt(world.game, anvil).value;
            bool set = setInto(world, anvil, CUT_LENS);
            fill(world, anvil, GLASS, LENS_GLASS);
            fill(world, anvil, IRON_BAR, 1);
            world.game.usedStations[station.id] = Maybe!Beacon.of(Beacon(anvil.chunk, anvil.cell));
            world.game.store(Stack(world.game.named(GLASS), LENS_GLASS));
            world.game.store(Stack(world.game.named(IRON_BAR), 1));
            bool queued = world.game.craft(world.game.recipeNamed(CUT_LENS));
            world.wait(LENS_SECONDS);
            bool near = world.game.isNearStation(station);
            uint cutOutside = heldIn(world, anvil, world.game.named(RISING_LENS));
            uint yoursOutside = world.game.inventory.countOf(world.game.named(RISING_LENS));
            Waiting outside = waitingAt(world, anvil);
            Maybe!Held beside = world.game.heldBeside(at, DIRECTIONS[ROW_SIDE]);
            world.check(beside.exists && lay(world, beside.value.at, AURORA), "no aurora could be laid beside the anvil");
            if (!world.isFailed) {
                world.wait(LENS_SECONDS);
                uint cutInside = heldIn(world, anvil, world.game.named(RISING_LENS));
                uint yoursInside = world.game.inventory.countOf(world.game.named(RISING_LENS));
                world.claim(Topic.crafting, "A clockwork makes only what the body could make in its place: an anvil's clockwork set to cut a rising lens waits for aurora touching the anvil and cuts nothing, as the body beside the anvil, not in aurora, cuts nothing from the same recipe queued; with aurora laid against the anvil the clockwork cuts the lens and the body, still outside it, does not.", set && queued && near && cutOutside == 0 && yoursOutside == 0 && outside == Waiting.place && cutInside == 1 && yoursInside == 0, Measure.of("body near the anvil", near), Measure.of("lenses the clockwork cut without aurora", cutOutside), Measure.of("lenses the body cut", yoursOutside), Measure.of("clockwork waits for its place", outside == Waiting.place), Measure.of("lenses the clockwork cut with aurora touching", cutInside), Measure.of("lenses the body cut then", yoursInside));
            }
        }
    }
}
