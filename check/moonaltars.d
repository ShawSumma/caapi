module check.moonaltars;

import base.maybe : Maybe;
import base.units : Length;
import check.aiming : aimAt;
import check.claims : Measure, Place, Topic, Trip, claim, passage;
import check.mapkeys : pressKey;
import check.monu : MastPlace, mastPiece, shrinePlace;
import check.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SOUNDING_STRIDES, MoonWalker, TEMPLE_RINGS, TEMPLE_SEARCH_APART, TEMPLE_SEARCH_CELLS, ontoMoon, ontoMoonUnder, overCorner, templeCorner, walkMoon;
import check.moons : standOver;
import check.script : Script, degrees;
import check.shippaths : SHIP_LIGHT, ShipFoot, middleArmBeyond, trunkUpFrom;
import check.temples : MARK_SETTLE_SECONDS, isOffering, isSamePlace, votives;
import walk = check.walk;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.structure : SiteFrame;
import plugins.chests.storage : openedChest;
import plugins.controls.bindings : Rules;
import plugins.controls.input : Controls, ENTER_KEY;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory;
import plugins.map.marks : START_MARK;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.screens.ui : Click, UiAction, UiKind;

enum uint CRATER_SEARCH_PLACES = 48;
enum uint CRATER_SEARCH_RINGS = 3;
enum uint BESIDE_RINGS = 1;

enum MoonKind : ubyte {
    ochre,
    monu,
    toxic,
}

immutable string[MoonKind.max + 1] MOON_TITLES = [MoonKind.ochre: "Ochre", MoonKind.monu: "Monu", MoonKind.toxic: "the toxic moon"];

Maybe!Position ochreAltar(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT, ShipFoot.found);
    Maybe!Position found;
    if (!world.isFailed) {
        Maybe!SiteFrame corner = templeCorner(world, walker.moon);
        if (corner.exists) {
            found = walk.ensureNearest(world, overCorner(world, corner.value, TEMPLE_SEARCH_CELLS), world.content.laid.ship.moonAltar, TEMPLE_RINGS);
        }
    }
    return found;
}

Maybe!Position monuAltar(ref Script world) {
    MastPlace shrine = shrinePlace(world, ShipFoot.found);
    if (world.isFailed) {
        return Maybe!Position.init;
    } else {
        return mastPiece(world, shrine, world.content.laid.ship.moonAltar);
    }
}

Maybe!Position toxicAltar(ref Script world) {
    world.defaultWorld();
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.found)));
    Maybe!Position found;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        uint places = 0;
        while (!found.exists && places < CRATER_SEARCH_PLACES) {
            walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            found = walk.ensureNearest(world, walker.at, world.content.laid.ship.moonAltar, CRATER_SEARCH_RINGS);
            places += 1;
        }
    }
    return found;
}

Maybe!Position altarOn(ref Script world, MoonKind moon) {
    final switch (moon) {
        case MoonKind.ochre:
            return ochreAltar(world);
        case MoonKind.monu:
            return monuAltar(world);
        case MoonKind.toxic:
            return toxicAltar(world);
    }
}

void useFromAbove(ref Script world, Position block) {
    Maybe!BlockSpot spot = spotAt(world.game, block);
    world.check(spot.exists, "the block to use lies in no loaded chunk");
    if (spot.exists) {
        world.mode(MovementMode.walk);
        standOver(world, spot.value);
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        world.interact();
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
}

uint votiveTaken(ref Script world, Position chest) {
    useFromAbove(world, chest);
    if (!world.isFailed && openedChest(world.game).exists) {
        uint opened = openedChest(world.game).value;
        uint slot = 0;
        while (slot < HOTBAR_SLOTS && world.game.chests.ptr[opened].held.slots[slot].item != world.game.tables.roles.votiveItem) {
            slot += 1;
        }
        if (slot < HOTBAR_SLOTS) {
            UiAction take = {kind: UiKind.chestSlot, index: slot};
            world.game.apply(take, Click.quick);
        }
        world.game.closeScreen();
    }
    return votives(world);
}

void wayOut(MoonKind moon)(ref Script world) {
    Maybe!Position altar = altarOn(world, moon);
    world.check(altar.exists, "no altar found on %s", MOON_TITLES[moon].ptr);
    if (!world.isFailed) {
        Maybe!Position chest = walk.ensureNearest(world, altar.value, world.content.laid.ship.moonOffering, BESIDE_RINGS);
        world.check(chest.exists, "no chest stands beside the altar on %s", MOON_TITLES[moon].ptr);
        if (!world.isFailed) {
            world.game.rules = Rules.survival;
            world.game.inventory = Inventory.init;
            uint taken = votiveTaken(world, chest.value);
            useFromAbove(world, altar.value);
            bool offered = isOffering(world);
            Controls controls = Controls.make(world.game.linkage.extras);
            pressKey(world, controls, ENTER_KEY);
            bool home = isSamePlace(world.game.characterState.position, world.game.marks.ptr[START_MARK].at);
            world.claim(Topic.navigation, "Nobody is stuck on a moon of the Ship: in Worlds each has altars hidden on it with a chest beside them, and the votive in the chest, laid on the altar, takes a body in survival back to where the world starts.", taken == 1 && offered && home && votives(world) == 0, Measure.of("moon", MOON_TITLES[moon]), Measure.of("votives in the chest", taken), Measure.of("offered the start", offered), Measure.of("at the start", home), Measure.of("votives left", votives(world)));
            world.passage(Place.otherGround, Place.worldStart, Trip.votive, home);
        }
    }
}

enum float ALTAR_VIEW_ASIDE = 0.12f;
enum float ALTAR_VIEW_RISE = 0.2f;
enum uint ALTAR_VIEW_HEADINGS = 8;

void altarView(MoonKind moon)(ref Script view) {
    Maybe!Position altar = altarOn(view, moon);
    view.check(altar.exists, "no altar found on %s", MOON_TITLES[moon].ptr);
    if (!view.isFailed) {
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        uint tried = 0;
        while (tried < ALTAR_VIEW_HEADINGS && (tried == 0 || walk.solidCellsAt(view, view.game.characterState.position) > 0)) {
            view.game.placeAt(altar.value, Length(ALTAR_VIEW_RISE));
            view.look(degrees(360.0 / ALTAR_VIEW_HEADINGS), degrees(0));
            walk.noclip(view, ALTAR_VIEW_ASIDE, Key.back);
            tried += 1;
        }
        aimAt(view, altar.value);
        view.live();
        view.wait(MARK_SETTLE_SECONDS);
        view.step();
    }
}
