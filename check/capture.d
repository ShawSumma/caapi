module check.capture;

import core.stdc.math : floor;
import core.stdc.stdio : FILE, fclose, fopen, fprintf, stderr, stdout;
import base.units : Angle, Time;
import caapi.capture : Advance, CaptureWriter, Replay, captureHeaderOf;
import caapi.content : Content;
import check.claims : Ledger, Measure, Topic, claim;
import check.save : MENU_HEIGHT, MENU_WIDTH;
import check.script : Script, degrees;
import walk = check.walk;
import client.arguments : ExitStatus, exitStatus;
import client.tasks : usableWorkers;
import plugins.controls.clicks : HudClick, Pressed, clickHud;
import plugins.controls.config : ClientConfig;
import plugins.controls.input : Controls;
import plugins.controls.keys : FrameInput, KeyStroke;
import plugins.crafting.inventory : HOTBAR_SLOTS;
import plugins.screens.hud : Box, Hud;
import plugins.screens.ui : Click, UiKind;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : worldgenOf;
import plugins.session.worldmenu : WorldPick;

enum double CAPTURE_WALK_SECONDS = 1.5;
enum double CAPTURE_MINE_SECONDS = 3;
enum double CAPTURE_PITCH_DEGREES = 60;

struct Capturing {
    Game* game;
    Controls controls;
    Hud hud;
    CaptureWriter capture;
    Time dt;

    void step(Angle pitch) {
        FrameInput input = FrameInput(Angle(0), pitch, controls.held);
        game.step(input, dt);
        capture.frame(*game, input, dt, MENU_WIDTH, MENU_HEIGHT);
        hud.build(*game, controls, MENU_WIDTH, MENU_HEIGHT);
    }

    void play(double seconds) {
        ulong count = cast(ulong) floor(seconds / dt.value + 0.5);
        foreach (_; 0 .. count) {
            step(Angle(0));
        }
    }

    void press(const(char)[] name) {
        capture.keyDown(name, KeyStroke.first);
        controls.keyDown(*game, name, KeyStroke.first);
    }

    void lift(const(char)[] name) {
        capture.keyUp(name);
        controls.keyUp(*game, name);
    }

    bool clickSlot(uint slot) {
        size_t spot = 0;
        while (spot < hud.hotspots.length && !(hud.hotspots.ptr[spot].action.kind == UiKind.slot && hud.hotspots.ptr[spot].action.index == slot)) {
            spot += 1;
        }
        if (spot == hud.hotspots.length) {
            return false;
        } else {
            Box over = hud.hotspots.ptr[spot].box;
            capture.pointer(over.x + over.w / 2, over.y + over.h / 2);
            hud.pointAt(over.x + over.w / 2, over.y + over.h / 2);
            HudClick clicked = HudClick(Pressed.button, Click.primary);
            capture.click(clicked);
            clickHud(*game, hud, controls, clicked);
            step(Angle(0));
            return true;
        }
    }
}

uint editedCells(ref const Game game) {
    uint total = 0;
    foreach (ref const chunk, ref const edits; game.world.graph.edits.chunks) {
        total += cast(uint) edits.cells.length;
    }
    return total;
}

struct CapturedPlay {
    uint editedBefore;
    bool clicked;
}

CapturedPlay playCaptured(ref Script world, ref Capturing session) {
    world.plane(degrees(0));
    walk.spawn(world);
    session.game = &world.game();
    session.controls = Controls.make(world.game.linkage.extras);
    session.dt = world.timestep;
    session.capture.start(captureHeaderOf(world.game, ClientConfig.init.reach, MENU_WIDTH, MENU_HEIGHT));
    session.capture.keyframe(world.game, session.controls);
    CapturedPlay played;
    played.editedBefore = editedCells(world.game);
    session.press("w");
    session.play(CAPTURE_WALK_SECONDS);
    session.lift("w");
    session.step(degrees(CAPTURE_PITCH_DEGREES));
    session.press("button1");
    session.play(CAPTURE_MINE_SECONDS);
    session.lift("button1");
    session.press("e");
    session.step(Angle(0));
    played.clicked = session.clickSlot(0) && session.clickSlot(HOTBAR_SLOTS);
    session.press("Escape");
    session.step(Angle(0));
    return played;
}

ExitStatus writeRecording(Content* content, const(char)* path) {
    Game game = Game.make(content.worlds.worldgenOf(WorldPick.init), ClientConfig.init.reach, &content.worlds, &content.linkage, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    Ledger ledger;
    Script script = Script.make(content, &game, stdout, &ledger);
    Capturing session;
    CapturedPlay played = playCaptured(script, session);
    FILE* file = fopen(path, "wb");
    bool written = false;
    if (script.isFailed || !played.clicked) {
        fprintf(stderr, "The session did not play through: %s\n", script.failure.ptr);
    } else if (file is null) {
        fprintf(stderr, "Could not open %s\n", path);
    } else {
        written = session.capture.flushTo(file);
    }
    if (file !is null) {
        fclose(file);
    }
    session.hud.release();
    session.capture.release();
    ledger.release();
    game.release();
    return exitStatus(written);
}

void captureReplay(ref Script world) {
    Capturing session;
    CapturedPlay played = playCaptured(world, session);
    bool clicked = played.clicked;
    uint editedBefore = played.editedBefore;
    uint edited = editedCells(world.game);
    world.check(clicked && edited > editedBefore && world.game.inventory.slots[0].isEmpty && !world.game.inventory.slots[HOTBAR_SLOTS].isEmpty, "the captured session did no real work: clicked %d, cells edited %u, slot 0 empty %d", clicked, edited - editedBefore, world.game.inventory.slots[0].isEmpty);
    if (!world.isFailed) {
        Game replayed = Game.make(world.game.world.graph.worldgen, ClientConfig.init.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
        replayed.supply = ChunkSupply.onDemand;
        Replay replay = Replay.of(&replayed, session.capture.written.bytes.slice());
        Advance advanced = replay.next();
        uint frames = 0;
        while (advanced == Advance.stepped) {
            frames += 1;
            advanced = replay.next();
        }
        bool same = advanced == Advance.ended && editedCells(replayed) == edited && replayed.inventory == world.game.inventory && replayed.carried == world.game.carried && replayed.screen == world.game.screen && replayed.time == world.game.time;
        world.claim(Topic.screens, "A captured session replays to the same world and the same hands: the replay ends where the capture does with the same cells edited, the same inventory and carried stack, the same screen and the same time.", same, Measure.of("frames replayed", frames), Measure.of("replay ended cleanly", advanced == Advance.ended), Measure.of("cells edited when played", edited), Measure.of("when replayed", editedCells(replayed)), Measure.of("seconds played", world.game.time.value), Measure.of("replayed", replayed.time.value));
        if (advanced == Advance.failed) {
            world.fail("the replay failed: the capture %s", replay.problem.ptr);
        }
        replay.release();
        replayed.release();
    }
    session.hud.release();
    session.capture.release();
}
