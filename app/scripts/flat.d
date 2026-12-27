module app.scripts.flat;

import core.math : sqrt;
import core.stdc.math : atan2, cosf, exp, fabs, sinf, sqrtf;
import app.script : Script, StepHook, degrees, insightNamed, materialNamed, named, recipeNamed, stationNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : AHEAD_DEGREES, CHARRING, CONTACT_SPEED_FRACTION, HEADINGS, IDEAL_RISE, Jump, LEAST_FREE_FRACTION, LEAST_RISE_FRACTION, LEAST_WALKED_FRACTION, MINING_SLACK_SECONDS, MOST_RISE_FRACTION, PLANKS_RECIPE, STATION_SLOT, WALL_PUSH_SECONDS, WORKBENCH_STATION, jumpHook, secondsOf;
import walk = app.scripts.walk : ClimbGoal, Motion;
import app.scripts.walls : BUILD_LAYERS, GROUND, WALL_DISTANCE, WALL_HALF_WIDTH, buildCorner, buildStep, buildWall;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, RADIANS_PER_DEGREE, higherOf, isNan;
import base.readiness : Readiness;
import base.units : Length, Time;
import base.vector3 : Vec3, magnitude, scaled;
import common.character.controller : Kick, MovementMode;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import contract.material : Material;
import geometry.lorentz : Point, Shift = Motion;
import plugins.crafting.crafting : Recipe;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Stack;
import plugins.crafting.items : Item, itemCount, itemOf;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.bindings : Rules;
import plugins.game.chipping : chipTimeWith;
import plugins.game.clones : Clone, toggleRecording;
import plugins.game.crafts : canQueue, cancelCraft, craft, craftSeveral, planOf;
import plugins.game.dropping : DropAmount, dropHeld;
import plugins.game.game : Mineable, RouteWaypoint;
import plugins.game.gliding : canGlide;
import plugins.game.keys : Key;
import plugins.game.mining : tierOf;
import plugins.game.notes : NoteKind;
import plugins.game.save : Remap, Writer;
import plugins.game.slots : clickSlot;
import plugins.game.storage : CHESTS, openedChest;
import plugins.game.thrown : ThrownMotion;
import plugins.game.ui : Click, FEW_CRAFTS, Screen, UiAction, UiKind;

enum uint CORNER_BLOCKS = 2;
enum double ARRIVAL_MARGIN_SECONDS = 0.5;
enum double PUSH_SECONDS = 2;
enum float MOST_PUSH_TRAVEL = 0.0025f;
enum float MOST_CAMERA_ACCELERATION = 0.05f;

void shakeHook(ref Script world, void* context) {
    float* shake = cast(float*) context;
    *shake = higherOf(*shake, world.cameraVerticalAcceleration());
}

void flatCorner(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    buildCorner(world, CORNER_BLOCKS);
    walk.checkStanding(world, "back on the floor");
    double cornerYaw = atan2(WALL_HALF_WIDTH, WALL_DISTANCE) / RADIANS_PER_DEGREE;
    world.look(degrees(cornerYaw), degrees(0));
    world.hold(Key.forward);
    world.wait(sqrt(WALL_DISTANCE * WALL_DISTANCE + WALL_HALF_WIDTH * WALL_HALF_WIDTH) / walk.SPEED + ARRIVAL_MARGIN_SECONDS);
    float start = world.traveled().value;
    float shake = 0;
    world.onStep(StepHook(&shakeHook, &shake));
    world.wait(PUSH_SECONDS);
    world.release(Key.forward);
    world.onStep(StepHook.init);
    float pushed = world.traveled().value - start;
    world.claim(Topic.movement, "Pushing into a corner does not move the body.", pushed <= MOST_PUSH_TRAVEL, Measure.of("moved", pushed), Measure.of("seconds pushing", PUSH_SECONDS));
    world.check(shake <= MOST_CAMERA_ACCELERATION, "camera shook at %.4f/s^2 in the corner", shake);
    walk.checkStanding(world, "in the corner");
}

enum Launch : ubyte {
    still,
    moving,
}

enum float CURVE_ALTITUDE = 1;
enum double FALL_SECONDS = 0.25;
enum double LEAST_CURVE_FRACTION = 0.75;
enum double MOST_CURVE_FRACTION = 1.25;

struct Fall {
    float vertical = 0;
    float speed = 0;
    float altitude = 0;
}

void riseTo(ref Script world, float altitude) {
    world.mode(MovementMode.fly);
    world.press((altitude - world.altitude().value) / walk.FLY_SPEED, Key.jump);
    world.step();
}

Fall fall(ref Script world, Launch launch) {
    if (launch == Launch.moving) {
        world.hold(Key.forward);
        world.step();
    }
    world.mode(MovementMode.walk);
    if (launch == Launch.moving) {
        world.release(Key.forward);
    }
    float altitude = world.altitude().value;
    float speed = world.horizontalSpeed().value;
    world.wait(FALL_SECONDS);
    return Fall(world.verticalSpeed().value, speed, altitude);
}

void flatCurve(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    riseTo(world, CURVE_ALTITUDE);
    Fall still = fall(world, Launch.still);
    riseTo(world, CURVE_ALTITUDE);
    Fall moving = fall(world, Launch.moving);
    double doubled = exp(2.0 * moving.altitude);
    double predicted = moving.speed * moving.speed * (doubled - 1) / (doubled + 1) * FALL_SECONDS;
    double gained = moving.vertical - still.vertical;
    world.link(Topic.space, Topic.movement, "A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.", gained >= LEAST_CURVE_FRACTION * predicted && gained <= MOST_CURVE_FRACTION * predicted, Measure.of("speed", moving.speed), Measure.of("height", moving.altitude), Measure.of("seconds", FALL_SECONDS), Measure.of("fell slower by", gained), Measure.of("predicted", predicted));
}

enum uint HOLE_BLOCKS = 2;
enum double LOWER_BLOCK_DEGREES = 18;
enum uint MOST_BREAKS = 4;
enum double APPROACH_SECONDS = 1;
enum double SEARCH_SECONDS = 0.5;
enum double THROUGH_SECONDS = 2;
enum double FREE_SECONDS = 1;

bool isWall(ref Script world, Maybe!Material target) {
    return walk.isMaterial(world, target, BUILD_LAYERS[0].material) || walk.isMaterial(world, target, BUILD_LAYERS[1].material);
}

void clearAhead(ref Script world, double pitch, const(char)* what) {
    world.look(degrees(0), degrees(pitch));
    uint breaks = 0;
    while (!world.isFailed && isWall(world, world.targetMaterial()) && breaks < MOST_BREAKS) {
        bool broke = world.breakBlock();
        world.check(broke, "broke the %s block of the hole", what);
        breaks += 1;
    }
    const(char)[] facing = walk.nameOf(world, world.targetMaterial());
    world.check(breaks > 0 && !isWall(world, world.targetMaterial()), "cleared the %s of the hole in %u breaks, facing %.*s", what, breaks, cast(int) facing.length, facing.ptr);
    world.look(degrees(0), degrees(-pitch));
}

void flatHole(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    buildWall(world, HOLE_BLOCKS);
    walk.checkStanding(world, "back on the floor");
    clearAhead(world, 0, "upper half");
    clearAhead(world, LOWER_BLOCK_DEGREES, "lower half");
    world.hold(Key.forward);
    world.wait(APPROACH_SECONDS);
    world.press(SEARCH_SECONDS, Key.left);
    world.press(2 * SEARCH_SECONDS, Key.right);
    world.wait(THROUGH_SECONDS);
    world.release(Key.forward);
    walk.checkStanding(world, "after squeezing through the hole");
    float before = world.traveled().value;
    walk.forward(world, FREE_SECONDS, LEAST_FREE_FRACTION);
    world.claim(Topic.movement, "A body fits through a hole one block wide and two high in a wall: walking at it and feeling left and right takes it through, standing, and it walks on freely beyond.", !world.isFailed, Measure.of("walked beyond it", world.traveled().value - before));
}

void flatJump(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before jumping");
    float standing = world.altitude().value;
    Jump jump = Jump(standing, 0);
    world.onStep(StepHook(&jumpHook, &jump));
    world.press(0.1, Key.jump);
    world.wait(1.5);
    world.onStep(StepHook.init);
    float rise = jump.apex - standing;
    world.claim(Topic.movement, "A standing jump rises to the body's jump height.", rise >= LEAST_RISE_FRACTION * IDEAL_RISE && rise <= MOST_RISE_FRACTION * IDEAL_RISE, Measure.of("rose", rise), Measure.of("expected", IDEAL_RISE), Measure.of("jump height setting", world.game.character.jumpHeight.value));
    world.claim(Topic.movement, "A standing jump does not drift sideways.", jump.drift < walk.SPEED_TOLERANCE, Measure.of("fastest sideways speed", jump.drift));
    walk.checkStanding(world, "after landing");
}

void flatItems(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Item ground = itemOf(world.targetMaterial().value);
    uint before = world.game.inventory.countOf(ground);
    bool broke = world.breakBlock();
    world.claim(Topic.blocks, "Breaking a block puts one of it in the inventory.", broke && world.game.inventory.countOf(ground) == before + 1, Measure.of("held before", before), Measure.of("held after", world.game.inventory.countOf(ground)));
    Item held = world.game.inventory.held();
    uint stock = world.game.inventory.countOf(held);
    bool placed = world.placeBlock();
    world.claim(Topic.blocks, "Placing a block takes one of it out of the inventory.", placed && world.game.inventory.countOf(held) == stock - 1, Measure.of("held before", stock), Measure.of("held after", world.game.inventory.countOf(held)));
    world.breakBlock();
    world.game.inventory.slots[world.game.inventory.selected] = Stack.init;
    world.check(!world.placeBlock(), "placed a block with none held");
}

void flatMining(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Item ground = itemOf(world.targetMaterial().value);
    double needed = world.game.breakTimeOf(ground.block).value;
    world.hold(Key.mine);
    world.wait(needed / 2);
    world.claim(Topic.blocks, "Half way through its break time a block is still whole and shows mining progress.", world.game.inventory.countOf(ground) == 0 && world.game.miningShare().value > 0.3f, Measure.of("break time (seconds)", needed), Measure.of("progress shown", world.game.miningShare().value));
    world.wait(needed / 2 + MINING_SLACK_SECONDS);
    world.release(Key.mine);
    world.claim(Topic.blocks, "Holding mine on a block for its break time breaks it and puts it in the inventory.", world.game.inventory.countOf(ground) == 1, Measure.of("break time (seconds)", needed), Measure.of("held after", world.game.inventory.countOf(ground)));
}

enum uint SANDSTONE_SLOT = 6;
enum string SANDSTONE = "base:sandstone";

void flatTiers(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(SANDSTONE_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world, world.targetMaterial(), SANDSTONE), "could not place the sandstone");
    world.game.inventory = Inventory.init;
    double needed = world.game.breakTimeOf(world.game.materialNamed(SANDSTONE)).value;
    world.hold(Key.mine);
    world.wait(needed + MINING_SLACK_SECONDS);
    world.claim(Topic.blocks, "A block that needs a pickaxe cannot be mined by hand, however long the key is held.", world.game.inventory.countOf(world.game.named(SANDSTONE)) == 0 && world.game.mineableOf(world.game.materialNamed(SANDSTONE)) == Mineable.tooHard, Measure.of("block", SANDSTONE), Measure.of("seconds held", needed + MINING_SLACK_SECONDS));
    world.check(world.game.notes.length > 0 && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.needsTier, "mining sandstone by hand left no note saying what it needs");
    world.release(Key.mine);
    world.game.store(Stack(world.game.named(WOODEN_PICKAXE), 1));
    double picked = world.game.breakTimeOf(world.game.materialNamed(SANDSTONE)).value;
    world.claim(Topic.blocks, "A pickaxe shortens a block's break time.", picked < needed, Measure.of("block", SANDSTONE), Measure.of("by hand (seconds)", needed), Measure.of("with a wooden pickaxe (seconds)", picked));
    world.hold(Key.mine);
    world.wait(picked + MINING_SLACK_SECONDS);
    world.release(Key.mine);
    world.claim(Topic.blocks, "With the pickaxe it needs, a block is mined in its shortened break time.", world.game.inventory.countOf(world.game.named(SANDSTONE)) == 1, Measure.of("block", SANDSTONE), Measure.of("seconds held", picked + MINING_SLACK_SECONDS));
}

enum string WORKBENCH_RECIPE = "game:make-workbench";
enum string WOOD_PICK_RECIPE = "game:make-wooden-pickaxe";
enum string GLASS_RECIPE = "game:smelt-glass";
enum string SIFT_SAND_RECIPE = "game:sift-sand";
enum string WOODEN_PICKAXE = "game:wooden-pickaxe";
enum string SIFTING = "game:sifting";

enum string SIEVE = "game:sieve";
enum string SIEVE_STATION = "game:sieve-station";
enum uint SIEVED_ROCK = 9;

void flatSieve(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.named("base:marble"), SIEVED_ROCK));
    world.game.store(Stack(world.game.named("base:gabbro"), SIEVED_ROCK));
    world.game.inventory.slots[STATION_SLOT] = Stack(world.game.named(SIEVE), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world, world.targetMaterial(), SIEVE), "could not place the sieve");
    world.interact();
    world.check(world.game.screen == Screen.station && world.game.workstation == world.game.stationNamed(SIEVE_STATION), "using the sieve did not open it");
    bool queued = world.game.craft(world.game.recipeNamed("game:sieve-copper")) && world.game.craft(world.game.recipeNamed("game:sieve-deep-iron"));
    world.wait(secondsOf(world, "game:sieve-copper") + secondsOf(world, "game:sieve-deep-iron") + MINING_SLACK_SECONDS);
    uint copper = world.game.inventory.countOf(world.game.named("base:copper-ore"));
    uint iron = world.game.inventory.countOf(world.game.named("base:iron-ore"));
    world.claim(Topic.crafting, "Ore comes from the stone around the player: a sieve turns nine of an ore's host rock into one of that ore, and nine of the deepest rocks into two iron.", queued && copper == 1 && iron == 2, Measure.of("marble sieved", SIEVED_ROCK), Measure.of("copper ore", copper), Measure.of("gabbro sieved", SIEVED_ROCK), Measure.of("iron ore", iron));
    world.check(world.game.noticed.has(world.game.insightNamed("game:sieving").id), "working the sieve did not teach sieving");
}

enum uint CANCEL_QUEUED = 9;
enum string CANCEL_WOOD = "base:oak-log";

void flatCancel(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item wood = world.game.named(CANCEL_WOOD);
    uint before = world.game.inventory.countOf(wood);
    uint queued = world.game.craftSeveral(world.game.recipeNamed(PLANKS_RECIPE), CANCEL_QUEUED);
    UiAction cancel = {kind: UiKind.cancelCraft, index: cast(uint) world.game.crafts.length - 1};
    world.game.apply(cancel, Click.primary);
    size_t afterOne = world.game.crafts.length;
    cancel.index = 0;
    world.game.apply(cancel, Click.secondary);
    size_t afterFew = world.game.crafts.length;
    world.game.apply(cancel, Click.quick);
    uint after = world.game.inventory.countOf(wood);
    world.claim(Topic.crafting, "A queued craft is cancelled one at a click, three at a right click and every one like it at a crouch click, and what the cancelled crafts took comes back.", queued == CANCEL_QUEUED && afterOne == CANCEL_QUEUED - 1 && afterFew == CANCEL_QUEUED - 1 - FEW_CRAFTS && world.game.crafts.length == 0 && after == before, Measure.of("queued", queued), Measure.of("left after a click", afterOne), Measure.of("after a right click", afterFew), Measure.of("after a crouch click", world.game.crafts.length), Measure.of("wood before", before), Measure.of("wood after", after));
}

void flatCrafting(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.check(!world.game.craft(world.game.recipeNamed(WORKBENCH_RECIPE)), "made a workbench from nothing");
    const(Recipe)* sawing = &world.game.crafting.recipes.ptr[world.game.recipeNamed(PLANKS_RECIPE)];
    uint boards = world.game.crafting.recipes.ptr[world.game.recipeNamed(WORKBENCH_RECIPE)].needs[0].count;
    uint wood = (boards + sawing.yield - 1) / sawing.yield;
    uint spare = wood * sawing.yield - boards;
    world.game.store(Stack(world.game.named("base:birch-log"), wood));
    world.claim(Topic.crafting, "Queuing a recipe also queues, ahead of it, the recipes that make its missing ingredients.", world.game.craft(world.game.recipeNamed(WORKBENCH_RECIPE)) && world.game.crafts.length == wood + 1, Measure.of("wood held", wood), Measure.of("planks a workbench takes", boards), Measure.of("steps queued for a workbench", world.game.crafts.length));
    double total = wood * secondsOf(world, PLANKS_RECIPE) + secondsOf(world, WORKBENCH_RECIPE);
    world.wait(total + MINING_SLACK_SECONDS);
    Item planks = world.game.named("base:wood-planks");
    world.check(world.game.inventory.countOf(world.game.named("game:workbench")) == 1 && world.game.inventory.countOf(planks) == spare && world.game.crafts.length == 0, "%u wood made %u workbenches and left %u planks", wood, world.game.inventory.countOf(world.game.named("game:workbench")), world.game.inventory.countOf(planks));
    world.game.store(Stack(world.game.named("base:spruce-log"), 1));
    world.check(world.game.craft(world.game.recipeNamed(PLANKS_RECIPE)), "could not queue planks");
    world.step();
    world.check(world.game.crafts.length == 1 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(world.game.named("base:spruce-log")) == 0, "the planks did not start on the first step");
    world.game.cancelCraft(0);
    world.claim(Topic.crafting, "Cancelling a craft that has started gives back exactly the ingredients it took.", world.game.inventory.countOf(world.game.named("base:spruce-log")) == 1 && world.game.inventory.countOf(world.game.named("base:oak-log")) == 0 && world.game.crafts.length == 0, Measure.of("spruce wood back", world.game.inventory.countOf(world.game.named("base:spruce-log"))), Measure.of("oak wood back", world.game.inventory.countOf(world.game.named("base:oak-log"))));
    world.check(world.game.craft(world.game.recipeNamed(WOOD_PICK_RECIPE)) && world.game.crafts.length == 2, "%u spare planks and a wood queued %zu steps for a wooden pickaxe, not planks and the pickaxe", spare, world.game.crafts.length);
    world.check(!world.game.craft(world.game.recipeNamed(WOOD_PICK_RECIPE)) && world.game.crafts.length == 2 && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.missingIngredients, "a second wooden pickaxe was queued with nothing left to make it from");
    world.wait(secondsOf(world, PLANKS_RECIPE) + secondsOf(world, WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Work for a station waits while the player has used no station of that kind nearby.", world.game.inventory.countOf(world.game.named(WOODEN_PICKAXE)) == 0 && world.game.crafts.length == 1, Measure.of("crafts still waiting", world.game.crafts.length));
    world.check(world.game.inventory.spend(world.game.named("game:workbench"), 1), "the workbench left the inventory");
    world.game.inventory.slots[STATION_SLOT] = Stack(world.game.named("game:workbench"), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world, world.targetMaterial(), "game:workbench"), "could not place the workbench");
    world.interact();
    world.check(world.game.screen == Screen.station && world.game.workstation == world.game.stationNamed(WORKBENCH_STATION), "using the workbench did not open it");
    world.wait(secondsOf(world, WOOD_PICK_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "Once the player has placed and used the station, the work that waited for it is done, and a pickaxe made there is an item in the inventory.", world.game.inventory.countOf(world.game.named(WOODEN_PICKAXE)) == 1 && world.game.crafts.length == 0, Measure.of("crafts still waiting", world.game.crafts.length));
}

enum uint DROPPED_PLANKS = 3;
enum double DROP_LANDING_SECONDS = 3;

void flatDrop(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item planks = world.game.named("base:wood-planks");
    world.game.inventory.slots[0] = Stack(planks, DROPPED_PLANKS);
    world.material(1);
    world.look(degrees(0), degrees(0));
    dropHeld(world.game, DropAmount.one);
    dropHeld(world.game, DropAmount.stack);
    uint held = world.game.inventory.countOf(planks);
    size_t thrown = world.game.dropped.length;
    world.wait(DROP_LANDING_SECONDS);
    bool landed = world.game.dropped.length == thrown && world.game.dropped.ptr[0].motion == ThrownMotion.resting;
    world.claim(Topic.crafting, "Dropping puts what is held into the world: one at a time, or the whole stack, and what was dropped flies off and comes to rest out of reach.", held == 0 && thrown == 2 && landed && world.game.inventory.countOf(planks) == 0, Measure.of("held after dropping", held), Measure.of("stacks in the world", thrown), Measure.of("resting", landed));
    foreach (index; 0 .. thrown) {
        world.game.placeAt(world.game.dropped.ptr[0].position, Length(0));
        world.wait(walk.SETTLE_SECONDS);
    }
    world.claim(Topic.crafting, "A dropped stack is picked up again by walking onto it.", world.game.inventory.countOf(planks) == DROPPED_PLANKS && world.game.dropped.length == 0, Measure.of("planks back", world.game.inventory.countOf(planks)), Measure.of("stacks left in the world", world.game.dropped.length));
}

enum uint QUEUED_BATCHES = 27;

void flatQueue(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = world.game.named("base:birch-log");
    Item planks = world.game.named("base:wood-planks");
    uint yield = world.game.crafting.recipes.ptr[world.game.recipeNamed(PLANKS_RECIPE)].yield;
    world.game.store(Stack(wood, QUEUED_BATCHES));
    uint queued = 0;
    while (queued < QUEUED_BATCHES && world.game.craft(world.game.recipeNamed(PLANKS_RECIPE))) {
        queued += 1;
    }
    world.claim(Topic.crafting, "Queuing a craft takes its ingredients out of the inventory at once.", queued == QUEUED_BATCHES && world.game.inventory.countOf(wood) == 0, Measure.of("batches queued", queued), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    world.claim(Topic.crafting, "A craft whose ingredients are missing is not queued.", !world.game.craft(world.game.recipeNamed(PLANKS_RECIPE)) && world.game.crafts.length == QUEUED_BATCHES, Measure.of("crafts queued", world.game.crafts.length));
    world.wait(QUEUED_BATCHES * secondsOf(world, PLANKS_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "The crafting queue has no size: every batch queued is made.", world.game.crafts.length == 0 && world.game.inventory.countOf(planks) == QUEUED_BATCHES * yield, Measure.of("batches queued", QUEUED_BATCHES), Measure.of("planks made", world.game.inventory.countOf(planks)), Measure.of("predicted", QUEUED_BATCHES * yield));
}

void flatSeveral(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = world.game.named("base:birch-log");
    world.game.store(Stack(wood, QUEUED_BATCHES));
    UiAction make = {kind: UiKind.craft, index: world.game.recipeNamed(PLANKS_RECIPE)};
    world.game.apply(make, Click.secondary);
    world.claim(Topic.crafting, "A secondary click on a recipe queues three of it.", world.game.crafts.length == FEW_CRAFTS && world.game.inventory.countOf(wood) == QUEUED_BATCHES - FEW_CRAFTS, Measure.of("crafts queued", world.game.crafts.length), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    world.game.apply(make, Click.quick);
    world.claim(Topic.crafting, "A quick click on a recipe queues as many of it as the inventory can pay for.", world.game.crafts.length == QUEUED_BATCHES && world.game.inventory.countOf(wood) == 0, Measure.of("wood held at first", QUEUED_BATCHES), Measure.of("crafts queued", world.game.crafts.length), Measure.of("wood left in the inventory", world.game.inventory.countOf(wood)));
    Time asked = world.time();
    world.game.apply(make, Click.quick);
    world.claim(Topic.crafting, "Asking for more of a recipe when none can be paid for queues nothing and says what is missing.", world.game.crafts.length == QUEUED_BATCHES && notedSince(world, NoteKind.missingIngredients, asked), Measure.of("crafts queued", world.game.crafts.length));
}

enum string SPOOL_RECIPE = "game:make-spool";
enum uint SPOOLS_QUEUED = 3;
enum double SPARE_SECONDS = 15;

void queueSpools(ref Script world, Item wood, Item glass) {
    world.game.inventory = Inventory.init;
    world.game.store(Stack(wood, SPOOLS_QUEUED));
    world.game.store(Stack(glass, SPOOLS_QUEUED));
    foreach (_; 0 .. SPOOLS_QUEUED) {
        world.check(world.game.craft(world.game.recipeNamed(SPOOL_RECIPE)), "could not queue a spool");
    }
}

void flatSpare(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Item wood = world.game.named("base:oak-log");
    Item glass = world.game.named("base:glass");
    Item spool = world.game.named("game:spool");
    uint yield = world.game.crafting.recipes.ptr[world.game.recipeNamed(SPOOL_RECIPE)].yield;
    queueSpools(world, wood, glass);
    size_t steps = world.game.crafts.length;
    world.wait(SPARE_SECONDS);
    uint made = world.game.inventory.countOf(spool);
    world.claim(Topic.crafting, "What a queued craft makes too much of is used by the crafts queued after it: three spools, each of a plank and a lens, make planks and lenses once and not three times.", steps == SPOOLS_QUEUED + 2 && world.game.crafts.length == 0 && made == SPOOLS_QUEUED * yield && world.game.inventory.countOf(wood) == SPOOLS_QUEUED - 1 && world.game.inventory.countOf(glass) == SPOOLS_QUEUED - 1, Measure.of("steps queued", steps), Measure.of("spools made", made), Measure.of("wood left", world.game.inventory.countOf(wood)), Measure.of("glass left", world.game.inventory.countOf(glass)));
    queueSpools(world, wood, glass);
    world.game.cancelCraft(0);
    size_t left = world.game.crafts.length;
    world.wait(SPARE_SECONDS);
    uint after = world.game.inventory.countOf(spool);
    world.claim(Topic.crafting, "Cancelling a craft whose spare parts later ones were waiting for queues those parts again, and the later crafts are made.", left == SPOOLS_QUEUED - 1 + 2 && world.game.crafts.length == 0 && after == (SPOOLS_QUEUED - 1) * yield && world.game.inventory.countOf(wood) == SPOOLS_QUEUED - 1, Measure.of("steps after cancelling", left), Measure.of("spools made", after), Measure.of("wood left", world.game.inventory.countOf(wood)));
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named("ship:kick-frame"), 1);
    world.game.inventory.slots[1] = Stack(world.game.named("base:carpet"), 3);
    world.check(world.game.craft(world.game.recipeNamed("ship:strap-glider")), "could not queue a glider from a kick-frame");
    world.wait(secondsOf(world, "ship:strap-glider") + MINING_SLACK_SECONDS);
    world.claim(Topic.crafting, "A thing that can be worn is still an ingredient: a kick-frame in the pack is made into a glider.", world.game.crafts.length == 0 && world.game.inventory.countOf(world.game.named("game:glider")) == 1, Measure.of("steps left", world.game.crafts.length));
}

bool notedSince(ref Script world, NoteKind kind, Time since) {
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == kind && !(world.game.notes.ptr[index].at < since))) {
        index += 1;
    }
    return index < world.game.notes.length;
}

void flatLearning(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    uint sifting = world.game.insightNamed(SIFTING).id;
    world.game.store(Stack(world.game.named("base:dirt"), world.game.crafting.recipes.ptr[world.game.recipeNamed(SIFT_SAND_RECIPE)].needs[0].count));
    world.claim(Topic.learning, "No recipe waits on an insight: what an insight describes can be made before it is noticed.", !world.game.noticed.has(sifting) && world.game.planOf(world.game.recipeNamed(SIFT_SAND_RECIPE)).shortfall.count == 0, Measure.of("insight not yet noticed", SIFTING), Measure.of("recipe", SIFT_SAND_RECIPE));
    world.check(walk.isMaterial(world, world.targetMaterial(), "base:dirt") && world.breakBlock(), "could not break the dirt ground");
    world.claim(Topic.learning, "Breaking the right block is noticed, and the journal keeps what was noticed.", world.game.noticed.has(sifting) && world.game.notes.ptr[world.game.notes.length - 1].kind == NoteKind.learned, Measure.of("block broken", GROUND), Measure.of("insight", SIFTING));
    world.game.rules = Rules.creative;
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.named("base:sand"), world.game.crafting.recipes.ptr[world.game.recipeNamed(GLASS_RECIPE)].needs[0].count));
    world.check(world.game.craft(world.game.recipeNamed(GLASS_RECIPE)), "could not queue glass");
    world.wait(secondsOf(world, GLASS_RECIPE) + MINING_SLACK_SECONDS);
    world.claim(Topic.learning, "Finishing work at a station can teach an insight.", world.game.noticed.has(world.game.insightNamed(CHARRING).id), Measure.of("recipe worked", GLASS_RECIPE), Measure.of("insight", CHARRING));
}

void flatRefund(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item wood = world.game.named("base:oak-log");
    Item filler = world.game.named("base:dirt");
    world.game.inventory.slots[0] = Stack(wood, 1);
    foreach (slot; 1 .. SLOT_COUNT) {
        world.game.inventory.slots[slot] = Stack(filler, STACK_LIMIT);
    }
    world.check(world.game.craft(world.game.recipeNamed(PLANKS_RECIPE)), "could not queue planks from one wood");
    world.step();
    world.check(world.game.crafts.length == 1 && world.game.crafts.ptr[0].started == Readiness.ready && world.game.inventory.countOf(wood) == 0, "the planks did not start with the wood taken out of the inventory");
    world.game.inventory.slots[0] = Stack(filler, STACK_LIMIT);
    Time cancelled = world.time();
    world.game.cancelCraft(0);
    bool told = notedSince(world, NoteKind.inventoryFull, cancelled);
    world.claim(Topic.crafting, "Cancelling work whose ingredients no longer fit in the inventory says what was lost.", told && world.game.crafts.length == 0 && world.game.inventory.countOf(wood) == 0, Measure.of("steps left queued", world.game.crafts.length), Measure.of("wood held after", world.game.inventory.countOf(wood)));
}

void flatEquipment(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item pickaxe = world.game.named("game:stone-pickaxe");
    world.game.inventory = Inventory.init;
    uint bare = world.game.miningTier();
    world.game.store(Stack(pickaxe, 1));
    uint worn = world.game.miningTier();
    world.game.clickSlot(SLOT_COUNT, Click.quick);
    world.game.inventory.selected = HOTBAR_SLOTS - 1;
    uint packed = world.game.miningTier();
    world.game.inventory.selected = 0;
    uint held = world.game.miningTier();
    world.claim(Topic.crafting, "A pickaxe mines from the tool slot or from the hand, goes into an empty tool slot by itself, and does nothing in the pack.", bare == 0 && worn == 2 && packed == 0 && held == 2, Measure.of("bare", bare), Measure.of("equipped", worn), Measure.of("in the pack", packed), Measure.of("in the hand", held));
    world.game.inventory = Inventory.init;
    world.game.store(Stack(pickaxe, 1));
    world.game.store(Stack(world.game.named(IRON_PICKAXE), 1));
    uint inHotbar = 0;
    foreach (ref stack; world.game.inventory.slots[0 .. HOTBAR_SLOTS]) {
        inHotbar += stack.count;
    }
    world.claim(Topic.crafting, "A better pickaxe takes the place of a worse one in the tool slot by itself, and the worse one goes to the pack and not the hotbar.", world.game.inventory.slots[SLOT_COUNT].item == world.game.named(IRON_PICKAXE) && world.game.inventory.countCarried(pickaxe) == 1 && inHotbar == 0, Measure.of("in the hotbar", inHotbar));
    world.game.inventory = Inventory.init;
    world.game.carried = Stack(world.game.named("base:dirt"), 1);
    world.game.clickSlot(SLOT_COUNT, Click.primary);
    world.claim(Topic.crafting, "An equipment slot takes only what is worn there.", world.game.inventory.slots[SLOT_COUNT].isEmpty && world.game.carried.count == 1);
    world.game.carried = Stack.init;
    world.game.store(Stack(world.game.named("ship:kick-frame"), 1));
    world.claim(Topic.movement, "A kick-frame by itself, equipped, gives the push off walls and not the glide.", world.game.kickOf(world.game.inventory) == Kick.able && !world.game.canGlide());
    world.game.store(Stack(world.game.named("base:carpet"), 3));
    world.claim(Topic.crafting, "What is equipped is never spent as an ingredient.", !world.game.canQueue(world.game.recipeNamed("ship:strap-glider")));
}

enum string CHIPPED_ROCK = "base:granite";
enum string CHISEL = "game:chisel";
enum string IRON_PICKAXE = "game:iron-pickaxe";
enum float CHIP_SPEED_AGREES = 1e-3f;
enum double CHIP_TRIAL_SECONDS = 270;
enum uint LEAST_CHIPS = 15;
enum uint MOST_CHIPS = 45;
enum double CLONE_CHIP_SECONDS = 6;
enum double CLONE_CHIP_LOOPS = 20;

void flatChipping(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(world.game.named(CHIPPED_ROCK), 1);
    world.game.inventory.slots[1] = Stack(world.game.named(CHISEL), 1);
    world.material(1);
    world.look(degrees(0), degrees(35));
    world.step();
    bool placed = world.placeBlock();
    world.material(2);
    world.step();
    Maybe!Material aimed = world.targetMaterial();
    world.check(placed && aimed.exists && aimed.value == world.game.materialNamed(CHIPPED_ROCK), "the rock to chip was not set down in front of the body");
    if (!world.isFailed) {
        world.game.inventory.slots[SLOT_COUNT] = Stack.init;
        world.hold(Key.mine);
        world.wait(CHIP_TRIAL_SECONDS);
        world.release(Key.mine);
        uint chipped = world.game.inventory.countOf(world.game.named(CHIPPED_ROCK));
        Maybe!Material left = world.targetMaterial();
        float miningSeconds = 3.0f / (1 + 0.4f);
        world.claim(Topic.crafting, "Holding mine on bare rock with a chisel in hand chips a piece of that rock off now and then and leaves the rock in place: about one try in nine, a try a second, so a stone takes several times as long as a wooden pickaxe.", chipped >= LEAST_CHIPS && chipped <= MOST_CHIPS && left.exists && left.value == world.game.materialNamed(CHIPPED_ROCK), Measure.of("seconds held", CHIP_TRIAL_SECONDS), Measure.of("pieces", chipped), Measure.of("seconds a piece", CHIP_TRIAL_SECONDS / higherOf(chipped, 1u)), Measure.of("seconds a stone by wooden pickaxe", miningSeconds));
        uint tier = world.game.tables.mining.tierOf(world.game.named(IRON_PICKAXE));
        Material rock = world.game.materialNamed(CHIPPED_ROCK);
        float mined = (world.game.breakTimeWith(rock, 0) / world.game.breakTimeWith(rock, tier)).value;
        float chippedFaster = (chipTimeWith(0) / chipTimeWith(tier)).value;
        world.claim(Topic.crafting, "A better pickaxe worn while chiseling makes the chisel faster, by half as much as it makes mining faster.", tier > 0 && fabs((chippedFaster - 1) * 2 - (mined - 1)) < CHIP_SPEED_AGREES, Measure.of("times as fast to mine with an iron pickaxe", mined), Measure.of("times as fast to chisel", chippedFaster));
        world.game.toggleRecording();
        world.game.inventory.slots[1] = Stack(world.game.named(CHISEL), 1);
        world.hold(Key.mine);
        world.wait(CLONE_CHIP_SECONDS);
        world.release(Key.mine);
        world.game.toggleRecording();
        world.check(world.game.clones.length == 1, "recording made no clone");
        if (!world.isFailed) {
            Clone* clone = world.game.clones.ptr[0];
            uint idle = (*clone).inventory.countOf(world.game.named(CHIPPED_ROCK));
            while ((*clone).frame + 1 < (*clone).tape.frames.length && !world.isFailed) {
                world.step();
            }
            Maybe!GraphCastHit seen = world.game.world.castRayFrom((*clone).camera.orientedPosition(), world.game.world.tanhReach, world.game.world.view.visible, (*clone).tape.body.bend);
            world.check(seen.exists, "the clone looks at nothing");
            if (!world.isFailed) {
                world.game.world.setVoxel(seen.value.chunk, seen.value.voxelCoords, world.game.materialNamed(CHIPPED_ROCK));
            }
            world.game.storeInto((*clone).inventory, Stack(world.game.named(CHISEL), 1));
            world.wait(CLONE_CHIP_SECONDS * CLONE_CHIP_LOOPS);
            uint byClone = (*clone).inventory.countOf(world.game.named(CHIPPED_ROCK));
            world.claim(Topic.crafting, "A clone that carries a chisel chips rock as its recording holds mine on it, and one without a chisel does not.", idle == 0 && byClone > 0, Measure.of("pieces without a chisel", idle), Measure.of("pieces with one", byClone), Measure.of("seconds", CLONE_CHIP_SECONDS * CLONE_CHIP_LOOPS));
        }
    }
}

enum string CHEST = "game:chest";
enum string CHEST_FILLING = "base:fired-brick";

void flatChest(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(world.game.named(CHEST), 1);
    world.material(1);
    world.look(degrees(0), degrees(35));
    world.step();
    bool placed = world.placeBlock();
    world.step();
    bool opened = world.interact();
    MaybeIndex!uint chest = openedChest(world.game);
    world.check(placed && opened && chest.exists, "a chest set down and used did not open: placed %d, used %d, aimed at a block %d", placed, opened, world.targetMaterial().exists);
    if (!world.isFailed) {
        uint slot = 3;
        uint before = world.game.inventory.countOf(world.game.named(CHEST_FILLING));
        world.game.clickSlot(slot, Click.quick);
        uint kept = world.game.chests.ptr[chest.value].held.countOf(world.game.named(CHEST_FILLING));
        world.claim(Topic.crafting, "A chest takes what is sent into it and keeps it, in as many stacks as an inventory holds.", kept == before && world.game.inventory.countOf(world.game.named(CHEST_FILLING)) == 0, Measure.of("sent", before), Measure.of("in the chest", kept));
        Writer writer;
        CHESTS.write(world.game, writer);
        world.game.chests.clear();
        Remap remap;
        foreach (id; 0 .. world.game.crafting.items.itemCount()) {
            remap.items.append(cast(ushort) id);
        }
        CHESTS.read(world.game, writer.bytes.slice(), remap);
        uint restored = 0;
        if (world.game.chests.length == 1) {
            restored = world.game.chests.ptr[0].held.countOf(world.game.named(CHEST_FILLING));
        }
        world.claim(Topic.crafting, "What a chest holds is saved with the world and read back whole.", restored == kept, Measure.of("before saving", kept), Measure.of("read back", restored));
        writer.bytes.release();
        remap.release();
        world.game.closeScreen();
        world.game.rules = Rules.creative;
        bool broken = world.breakBlock();
        uint back = world.game.inventory.countOf(world.game.named(CHEST_FILLING));
        uint chestsBack = world.game.inventory.countOf(world.game.named(CHEST));
        world.claim(Topic.crafting, "Breaking a chest gives the breaker the chest and everything that was in it, and the chest is gone from the world.", broken && back == kept && chestsBack == 1 && world.game.chests.length == 0, Measure.of("given back", back), Measure.of("chests", chestsBack), Measure.of("chests left in the world", world.game.chests.length));
    }
}

void flatPlace(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    bool placed = world.placeBlock();
    world.claim(Topic.blocks, "A block cannot be placed where the body stands.", !placed);
    world.wait(0.5);
    walk.checkStanding(world, "after the refused placement");
    world.look(degrees(0), degrees(AHEAD_DEGREES - walk.STRAIGHT_DOWN_DEGREES));
    placed = world.placeBlock();
    world.check(placed, "placing a block ahead succeeds");
    world.wait(0.5);
    walk.checkStanding(world, "after placing ahead");
}

enum double STEP_WALK_SECONDS = 3;
enum float CLIMB_SPEED_TOLERANCE = 1.5f;

void flatStair(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before building");
    buildStep(world);
    float standing = world.altitude().value;
    Motion motion;
    walk.trackMotion(world, &motion);
    double deadline = world.time().value + STEP_WALK_SECONDS;
    world.hold(Key.forward);
    bool onStep = walk.probeOnStep(world, standing);
    while (!world.isFailed && world.time().value < deadline && !onStep) {
        world.step();
        onStep = walk.probeOnStep(world, standing);
    }
    world.release(Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.claim(Topic.movement, "The body walks up a step one block high without leaving the ground.", motion.offGround == 0, Measure.of("steps spent off the ground", motion.offGround));
    walk.checkOnStep(world, standing, "after walking onto the step");
}

struct Stepover {
    Motion motion;
    float fastest = 0;
    float traveled = 0;
}

void stepoverHook(ref Script world, void* context) {
    Stepover* over = cast(Stepover*) context;
    over.fastest = higherOf(over.fastest, (world.traveled().value - over.traveled) / world.timestep.value);
    over.traveled = world.traveled().value;
    walk.observe(world, over.motion);
}

void flatStepover(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    buildStep(world);
    float standing = world.altitude().value;
    Stepover over = Stepover(walk.motionFrom(world), 0, world.traveled().value);
    world.onStep(StepHook(&stepoverHook, &over));
    double deadline = world.time().value + STEP_WALK_SECONDS;
    world.hold(Key.forward);
    bool onStep = walk.probeOnStep(world, standing);
    while (!world.isFailed && world.time().value < deadline && !onStep) {
        world.step();
        onStep = walk.probeOnStep(world, standing);
    }
    world.release(Key.forward);
    world.onStep(StepHook.init);
    onStep = walk.probeOnStep(world, standing);
    world.claim(Topic.movement, "Walking into a one-block step climbs it without leaving the ground, and no step carries the body faster than the stated multiple of walking speed.", onStep && over.motion.offGround == 0 && over.fastest <= walk.SPEED * CLIMB_SPEED_TOLERANCE, Measure.of("on the step", onStep), Measure.of("steps off the ground", over.motion.offGround), Measure.of("fastest while stepping up", over.fastest), Measure.of("walking speed", walk.SPEED), Measure.of("most allowed, times walking speed", CLIMB_SPEED_TOLERANCE));
}

enum float DROP_HEIGHT = 0.3f;
enum Time DROP_STEP = Time(2.0f);
enum double TIMESTEP_WALK_SECONDS = 2;
enum Time LONG_STEP = Time(0.5f);
enum double TIMESTEP_CLIMB_SECONDS = 4;
enum Time CLIMB_STEP = Time(0.25f);
enum double STOP_SECONDS = 0.5;
enum float WALK_TOLERANCE = 0.001f;

float walkFromRest(ref Script world, Time dt) {
    float start = world.traveled().value;
    world.hold(Key.forward);
    world.wait(TIMESTEP_WALK_SECONDS, dt);
    world.release(Key.forward);
    float walked = world.traveled().value - start;
    world.wait(STOP_SECONDS);
    return walked;
}

void flatTimestep(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before the drop");
    world.mode(MovementMode.fly);
    world.press(DROP_HEIGHT / walk.FLY_SPEED, Key.jump);
    world.step();
    world.mode(MovementMode.walk);
    world.step(DROP_STEP);
    walk.checkStanding(world, "after one 2.0 s step falling 0.30");
    float inShortSteps = walkFromRest(world, world.timestep);
    float inLongSteps = walkFromRest(world, LONG_STEP);
    world.claim(Topic.movement, "Walking covers the same distance whether time advances in long steps or in short ones.", fabs(inLongSteps - inShortSteps) <= WALK_TOLERANCE, Measure.of("walked in long steps", inLongSteps), Measure.of("long step (seconds)", LONG_STEP.value), Measure.of("walked in short steps", inShortSteps), Measure.of("short step (seconds)", world.timestep.value));
    walk.checkStanding(world, "after walking in long steps");
    buildStep(world);
    float standing = world.altitude().value;
    walk.climbForward(world, TIMESTEP_CLIMB_SECONDS, CLIMB_STEP, ClimbGoal.ontoStep, standing);
    world.wait(walk.SETTLE_SECONDS);
    walk.checkOnStep(world, standing, "after jumping onto the step in 0.25 s steps");
}

enum double LEG_SECONDS = 3;

void flatWalk(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "after landing");
    Motion motion;
    walk.trackMotion(world, &motion);
    foreach (heading; HEADINGS) {
        float start = world.traveled().value;
        world.press(LEG_SECONDS, Key.forward);
        world.wait(0.5);
        float walked = world.traveled().value - start;
        float free = walk.SPEED * LEG_SECONDS;
        world.claim(Topic.movement, "On level ground the body walks at its walk speed whichever way it faces.", walked >= LEAST_WALKED_FRACTION * free, Measure.of("heading (degrees)", heading), Measure.of("walked", walked), Measure.of("expected", free), Measure.of("walk speed setting", world.game.character.walkSpeed.value));
        walk.checkStanding(world, "after a heading");
        world.turn(degrees(90), degrees(0), 0.5);
    }
    world.press(LEG_SECONDS, Key.forward, Key.jump);
    world.wait(1);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    walk.checkStanding(world, "after hopping");
}

enum uint WALL_BLOCKS = 2;
enum double WALL_APPROACH_SECONDS = 0.3;
enum float MOST_CLIMB = 0.0025f;
enum float VERTICAL_SPEED_TOLERANCE = 0.005f;

void flatWall(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    walk.checkStanding(world, "before building");
    buildWall(world, WALL_BLOCKS);
    world.wait(2);
    walk.checkStanding(world, "back on the floor");
    float standing = world.altitude().value;
    Motion motion;
    walk.trackMotion(world, &motion);
    float start = world.traveled().value;
    world.hold(Key.forward);
    world.wait(WALL_APPROACH_SECONDS + WALL_PUSH_SECONDS);
    world.release(Key.forward);
    world.onStep(StepHook.init);
    float walked = world.traveled().value - start;
    float free = walk.SPEED * (WALL_APPROACH_SECONDS + WALL_PUSH_SECONDS);
    world.check(walked <= CONTACT_SPEED_FRACTION * free, "walked %.4f of a free %.4f, so the wall was not reached", walked, free);
    world.claim(Topic.movement, "The body cannot walk up a wall two blocks high.", motion.highest - standing <= MOST_CLIMB, Measure.of("climbed", motion.highest - standing));
    world.check(motion.rise <= VERTICAL_SPEED_TOLERANCE, "vertical speed reached %.4f against the wall", motion.rise);
    world.check(motion.offGround == 0, "left the ground on %u steps walking into the wall", motion.offGround);
    walk.checkSpeedLimit(world, motion);
    walk.checkStanding(world, "against the wall");
}

enum uint SEAM_HEADINGS = 4;
enum uint SEAM_PITCHES = 60;
enum double SEAM_LEAST_PITCH = 25;
enum double SEAM_ASIDE_DEGREES = 1;
enum float SEAM_AIM_AGREES_BLOCKS = 0.01f;

void flatSeams(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float block = world.game.blockLength().value;
    uint agreeing = 0;
    foreach (_; 0 .. SEAM_HEADINGS) {
        world.look(degrees(0), degrees(SEAM_LEAST_PITCH));
        foreach (_step; 0 .. SEAM_PITCHES) {
            Maybe!GraphCastHit along = world.game.world.castCenterRay();
            world.look(degrees(SEAM_ASIDE_DEGREES), degrees(0));
            Maybe!GraphCastHit aside = world.game.world.castCenterRay();
            world.look(degrees(-SEAM_ASIDE_DEGREES), degrees(1));
            if (along.exists && aside.exists && fabs(along.value.tanhDistance - aside.value.tanhDistance) < SEAM_AIM_AGREES_BLOCKS * block) {
                agreeing += 1;
            }
        }
        world.look(degrees(360 / SEAM_HEADINGS), degrees(-SEAM_LEAST_PITCH - SEAM_PITCHES));
    }
    world.claim(Topic.blocks, "Looking exactly along the seam between blocks aims at the ground there, as near as looking a degree to the side of it.", agreeing == SEAM_HEADINGS * SEAM_PITCHES, Measure.of("looks along a seam", SEAM_HEADINGS * SEAM_PITCHES), Measure.of("aimed at the ground there", agreeing));
}

enum double NEAR_WALK_SECONDS = 2;
enum uint NEAR_TURNS = 64;
enum float[4] NEAR_APART = [1e-6f, 1e-5f, 1e-4f, 1e-3f];
enum float NEAR_CLIMB = 0.37f;
enum float NEAR_AGREES = 1e-5f;

void flatNear(ref Script world) {
    world.plane(degrees(0));
    world.press(NEAR_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    Position body = world.game.characterState.position;
    float extent = world.game.bodyExtent().value;
    Vec3!float up = world.game.characterState.up;
    uint asked = 0;
    uint waypoints = 0;
    uint sightings = 0;
    foreach (turn; 0 .. NEAR_TURNS) {
        float angle = cast(float)(turn * 2 * PI / NEAR_TURNS);
        Vec3!float toward = Vec3!float(cosf(angle), sinf(turn * NEAR_CLIMB), sinf(angle));
        foreach (apart; NEAR_APART) {
            Vec3!float offset = toward.scaled(apart / toward.magnitude);
            Position there = Position(body.node, body.local * Shift!float.shift(offset));
            RouteWaypoint waypoint = world.game.waypointAt(there.local * Point!float.origin());
            float below = waypoint.rise.value - extent;
            float found = sqrtf(waypoint.horizontal.value * waypoint.horizontal.value + below * below);
            asked += 1;
            if (fabs(found - apart) < NEAR_AGREES && !isNan(waypoint.yaw.value)) {
                waypoints += 1;
            }
            if (fabs(world.game.sightingOfPosition(there).distance.value - apart) < NEAR_AGREES) {
                sightings += 1;
            }
        }
    }
    world.claim(Topic.movement, "How far away a place is, and which way, comes out right however close it is: from a millionth of a unit to a thousandth, in every direction, a route's waypoint and a mark's sighting each give a heading and the true distance.", waypoints == asked && sightings == asked, Measure.of("places asked about", asked), Measure.of("waypoints right", waypoints), Measure.of("sightings right", sightings));
}
