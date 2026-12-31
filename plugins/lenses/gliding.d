module plugins.lenses.gliding;

import core.stdc.math : asinhf, atanhf, expf, sinhf, tanhf;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : AngularSpeed, Length, Rate, Ratio, Speed, Time;
import client.camera : CAMERA_FORWARD;
import common.character.controller : CharacterInput, MovementMode, Stepped;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import base.flags : Flags;
import plugins.air.air : airAround;
import plugins.clones.clones : Taping;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.crafting.equipment : Power, hasPower;
import plugins.crafting.inventory : Inventory;
import plugins.journal.notes : NoteKind;
import plugins.session.game : Game;

enum Ratio LEAST_ZOOM = Ratio(0.08f);
enum Rate ZOOM_RATE = Rate(1.5f);
enum Length ZOOM_REACH = Length(6.0f);
enum Length MOST_GLIDE_REACH = Length(8.0f);
enum Speed GLIDE_SPEED = Speed(2.5f);
enum Length GLIDE_DONE = Length(1e-3f);
enum float GLIDE_BLOCKED = 0.5f;

enum DollyStage : ubyte {
    idle,
    zooming,
    gliding,
}

struct Dolly {
    Ratio zoom = Ratio(1);
    Length left;
    Length toTarget;
    float held = 0;
    DollyStage stage;
}

Length glideReachIn(float pressure) {
    return lowerOf(ZOOM_REACH * pressure, MOST_GLIDE_REACH);
}

Length glideReach(ref const Game game) {
    return glideReachIn(airAround(game).pressure);
}

bool hasLens(ref const Game game) {
    return game.rules == Rules.creative || game.inventory.countCarried(game.tables.roles.lensItem) > 0;
}

bool hasGlider(ref const Game game, ref const Inventory carrying) {
    return game.rules == Rules.creative || game.tables.equipment.hasPower(carrying, Power.glides);
}

bool canGlide(ref const Game game) {
    return game.hasGlider(game.inventory);
}

void zoomWith(ref Game game, Flags!Key held, Time dt) {
    final switch (game.dolly.stage) {
        case DollyStage.idle:
            if (held.has(Key.zoom) && game.canGlide() && game.taping == Taping.idle) {
                game.dolly.stage = DollyStage.zooming;
            }
            break;
        case DollyStage.zooming:
            if (held.has(Key.zoom)) {
                game.dolly.zoom = Ratio(higherOf(LEAST_ZOOM.value, game.dolly.zoom.value * expf(-ZOOM_RATE.value * dt.value)));
            } else {
                game.startGlide();
            }
            break;
        case DollyStage.gliding:
            break;
    }
}

void startGlide(ref Game game) {
    Maybe!GraphCastHit hit = game.world.castViewRay(tanhf(game.glideReach().value));
    if (!hit.exists || !(game.dolly.zoom.value < 1)) {
        game.dolly = Dolly.init;
    } else if (!game.hasLens()) {
        game.dolly = Dolly.init;
        game.post(NoteKind.needsLens);
    } else {
        if (game.rules == Rules.survival) {
            game.inventory.spend(game.tables.roles.lensItem, 1);
        }
        float toTarget = atanhf(hit.value.tanhDistance);
        float held = sinhf(toTarget) * game.dolly.zoom.value;
        game.dolly = Dolly(game.dolly.zoom, Length(toTarget - asinhf(held)), Length(toTarget), held, DollyStage.gliding);
    }
}

Stepped glide(ref Game game, CharacterConfig effective, Time dt) {
    CharacterConfig gliding = effective;
    float wanted = lowerOf(GLIDE_SPEED.value * dt.value, game.dolly.left.value);
    gliding.flySpeed = Speed(wanted / dt.value);
    gliding.upTurnRate = AngularSpeed(0);
    Stepped stepped = game.runCharacter(gliding, CharacterInput(game.camera.orientation.rotate(CAMERA_FORWARD), MovementMode.fly), dt);
    game.dolly.left = game.dolly.left - stepped.traveled;
    game.dolly.toTarget = game.dolly.toTarget - stepped.traveled;
    game.dolly.zoom = Ratio(lowerOf(1.0f, game.dolly.held / sinhf(game.dolly.toTarget.value)));
    if (!(game.dolly.left > GLIDE_DONE) || stepped.traveled.value < GLIDE_BLOCKED * wanted) {
        game.dolly = Dolly.init;
    }
    return stepped;
}
