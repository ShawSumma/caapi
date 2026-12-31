const CHECK_WIDTH = 1280;
const CHECK_HEIGHT = 720;
const CHECK_FRAMES = 900;
const SHEET_COLUMNS = 6;
const SHEET_CELL_WIDTH = 320;
const SHEET_CELL_HEIGHT = 180;
const TOUR_WORLD_FRAMES = 120;
const SETTLE_FRAMES = 600;
const LOOK_DOWN_COUNTS = 500;
const ACTION_FRAMES = 150;
const LENS_CELLS = 5;
const RISING_LENS = [601, 296];
const PLACES_SECTION = [640, 228];
const CHEATS_MIDDLE = [640, 300];
const SIGNAL_CELLS = 12;
const SIGNAL_ITEMS = [[958, 231], [666, 231], [796, 231], [634, 231], [634, 263], [537, 263], [602, 263]];
const CHEST_SLOT = 3;
const PIPE_SLOTS = [6, 5, 4, CHEST_SLOT];
const SLOT_FIRST = [215, 517];
const SLOT_PITCH = 36.3;
const SIGNAL_LOOK_COUNTS = 250;
const PIPE_TURN_COUNTS = 400;
const SIGNAL_FRAMES = 30;
const PIPE_FRAMES = 4000;
const SIGNAL_TEXT = ["KeyA", "Space", "KeyP", "KeyL", "KeyU", "KeyS", "Space", "Digit4"];
const DISPLAY_LINE = [640, 106];
const OWN_STACK = [666, 278];
const FLIGHT_SHOTS = 12;
const FLIGHT_FRAMES_PER_SHOT = 400;
const LEFT_BUTTON = 1;
const RIGHT_BUTTON = 3;
const CREATIVE = 1;
const FIRST_WORLD = 0;
const MINING_FRAMES = 60;
const BYTES_PER_MEGABYTE = 1048576;
const QUIET_FRAMES = 60;
const QUIET_FRAME_MILLISECONDS = 3;
const FRAME_INTERVAL_MILLISECONDS = 1000 / 60;
const MILLISECONDS_PER_SECOND = 1000;
const MOST_LOAD_FRAMES = 20000;
const BENCH_STILL_FRAMES = 300;
const BENCH_FLIGHT_FRAMES = 900;
const PIXEL_CHANNELS = 4;
const TIMED_IMPORTS = ["web_gl_upload_faces", "web_gl_voxels", "web_gl_highlight", "web_gl_marker", "web_gl_finish"];
const PERCENTILE_MEDIAN = 0.5;
const PERCENTILE_HIGH = 0.95;
const FRAME_REPORT_WORDS = 20;
const STEP_PARTS = ["integrating", "around", "near", "facts", "covering", "scanPainting", "windows", "planning", "submitting", "tasks", "exposures"];
const STEP_PARTS_FIRST = 7;
const LATE_PARTS = ["total", "stepping", "painting", "nearby", "integrating", "around", "near", "covering", "windows", "planning", "submitting", "evicting", "updating", "tasks"];
const LATEST_SHOWN = 8;
const REPORT_BACKLOG = 0;
const REPORT_STEPPING = 1;
const REPORT_UPDATING = 2;
const REPORT_PAINTING = 3;
const REPORT_NEARBY = 4;
const REPORT_STREAMING = 5;
const REPORT_EVICTING = 6;
const REPORT_LIGHT_QUEUED = 18;
const REPORT_UNDRAWN_NEAR = 19;

const check = () => {
    const log = document.getElementById("status");
    const failures = failuresGoTo(document.getElementById("failure"));
    const notes = [];
    const note = (text) => {
        notes.push(text);
        log.textContent = notes.join("\n");
    };
    const parameters = new URLSearchParams(location.search);
    const canvas = document.getElementById("game");
    canvas.style.position = "absolute";
    canvas.style.left = "-10000px";
    const checkWidth = parseInt(parameters.get("width")) || CHECK_WIDTH;
    const checkHeight = parseInt(parameters.get("height")) || CHECK_HEIGHT;
    canvas.width = checkWidth;
    canvas.height = checkHeight;
    let lastStatus = "";
    localStorage.clear();
    const module = new WebAssembly.Module(wasmFromBase64(CAAPI_WASM));
    const game = createGame(canvas, (text) => {
        lastStatus = text;
    }, failures.show, {antialias: false, alpha: false, depth: false, stencil: false, preserveDrawingBuffer: true});

    const phase = {beforeBegin: 0, uploads: 0, uploadCount: 0, inVoxels: 0, inFinish: 0, inOthers: 0, frameStart: 0, finishEnd: 0, visible: 0};
    const timeImports = () => {
        const env = game.imports.env;
        const begin = env.web_gl_begin;
        env.web_gl_begin = (...arguments_) => {
            phase.beforeBegin = performance.now() - phase.frameStart;
            begin(...arguments_);
        };
        for (const name of TIMED_IMPORTS) {
            const inner = env[name];
            env[name] = (...arguments_) => {
                const start = performance.now();
                inner(...arguments_);
                const spent = performance.now() - start;
                if (name === "web_gl_upload_faces") {
                    phase.uploads += spent;
                    phase.uploadCount += 1;
                } else if (name === "web_gl_voxels") {
                    phase.inVoxels += spent;
                    if (arguments_[4] === CLEAR_SOLID) {
                        phase.visible = arguments_[1];
                    }
                } else if (name === "web_gl_finish") {
                    phase.inFinish += spent;
                    phase.finishEnd = performance.now();
                } else {
                    phase.inOthers += spent;
                }
            };
        }
    };
    if (parameters.get("mode") === "bench") {
        timeImports();
    }
    game.attach(new WebAssembly.Instance(module, game.imports));
    const started = performance.now();
    game.start(checkWidth, checkHeight, renderRadiusFromAddress(), CREATIVE);
    game.exports.web_enter(game.session, FIRST_WORLD);
    note("started in " + Math.round(performance.now() - started) + "ms");
    game.exports.web_capture(game.session, 1);
    const renderer = game.gl.getExtension("WEBGL_debug_renderer_info");
    if (renderer !== null) {
        note("renderer: " + game.gl.getParameter(renderer.UNMASKED_RENDERER_WEBGL));
    }

    const keyDown = (code) => game.exports.web_key_down(game.session,game.name(keyNameOf(code)), 0);
    const keyUp = (code) => game.exports.web_key_up(game.session,game.name(keyNameOf(code)));
    const click = (button) => {
        game.exports.web_button(game.session,button, 0, 0);
        game.exports.web_button_up(game.session,button);
    };

    const memoryMegabytes = () => Math.round(game.exports.memory.buffer.byteLength / BYTES_PER_MEGABYTE);

    const runFrames = (count) => {
        for (let frame = 0; frame < count; frame += 1) {
            game.exports.web_frame(game.session);
        }
    };

    const makeSheet = (cells) => {
        const sheet = document.createElement("canvas");
        sheet.width = SHEET_COLUMNS * SHEET_CELL_WIDTH;
        sheet.height = Math.ceil(cells / SHEET_COLUMNS) * SHEET_CELL_HEIGHT;
        sheet.style.display = "block";
        document.body.insertBefore(sheet, document.body.firstChild);
        return sheet.getContext("2d");
    };

    const drawCell = (context, cell, label) => {
        const x = (cell % SHEET_COLUMNS) * SHEET_CELL_WIDTH;
        const y = Math.floor(cell / SHEET_COLUMNS) * SHEET_CELL_HEIGHT;
        context.drawImage(canvas, x, y, SHEET_CELL_WIDTH, SHEET_CELL_HEIGHT);
        context.fillStyle = "#ff0";
        context.font = "12px monospace";
        context.fillText(label, x + 4, y + 14);
    };

    const pressed = (key, frames, label, context, cell) => {
        keyDown(key);
        runFrames(frames);
        keyUp(key);
        drawCell(context, cell, label);
    };

    const worldName = () => lastStatus.split(" - ")[1].replace(" ([ ])", "");

    const tour = () => {
        const worlds = parseInt(parameters.get("worlds"));
        const context = makeSheet(worlds);
        for (let world = 0; world < worlds; world += 1) {
            runFrames(TOUR_WORLD_FRAMES);
            keyDown("KeyW");
            runFrames(TOUR_WORLD_FRAMES / 2);
            keyUp("KeyW");
            click(LEFT_BUTTON);
            click(RIGHT_BUTTON);
            runFrames(2);
            drawCell(context, world, world + " " + worldName());
            keyDown("BracketRight");
            keyUp("BracketRight");
            game.exports.web_frame(game.session);
        }
        note("toured " + worlds + " worlds, memory " + memoryMegabytes() + "MB, gl error " + game.gl.getError());
    };

    const flight = () => {
        const shots = parseInt(parameters.get("shots")) || FLIGHT_SHOTS;
        const context = makeSheet(shots);
        runFrames(SETTLE_FRAMES);
        keyDown("KeyN");
        keyDown("KeyW");
        for (let shot = 0; shot < shots; shot += 1) {
            runFrames(FLIGHT_FRAMES_PER_SHOT);
            drawCell(context, shot, "flew " + (shot + 1) * FLIGHT_FRAMES_PER_SHOT + " frames");
            note("shot " + shot + ": memory " + memoryMegabytes() + "MB, gl error " + game.gl.getError());
        }
    };

    const savedTexts = () => Object.keys(localStorage).filter((key) => key.startsWith(STORAGE_PREFIX + "save:")).map((key) => key + "=" + localStorage.getItem(key));

    const save = () => {
        const frames = parseInt(parameters.get("frames")) || FLIGHT_SHOTS * FLIGHT_FRAMES_PER_SHOT;
        runFrames(SETTLE_FRAMES);
        keyDown("KeyN");
        keyDown("KeyW");
        runFrames(frames);
        keyUp("KeyW");
        game.exports.web_save(game.session);
        const written = savedTexts();
        note("flew " + frames + " frames, saved " + written.length + " world(s), " + written.map((text) => text.length).join(", ") + " chars");
        const again = createGame(document.createElement("canvas"), (text) => {
            lastStatus = text;
        }, failures.show, {antialias: false, alpha: false, depth: false, stencil: false});
        again.attach(new WebAssembly.Instance(module, again.imports));
        again.start(checkWidth, checkHeight, renderRadiusFromAddress(), CREATIVE);
        again.exports.web_enter(again.session, FIRST_WORLD);
        for (let frame = 0; frame < SETTLE_FRAMES; frame += 1) {
            again.exports.web_frame(again.session);
        }
        again.exports.web_save(again.session);
        const rewritten = savedTexts();
        note("a second game loaded it and " + (rewritten.join() !== written.join() ? "saved it again, so the save was accepted" : "did not save it again, so the save was refused"));
        note("failure: " + (failures.failed ? "yes" : "none"));
    };

    const actions = () => {
        const context = makeSheet(13);
        runFrames(SETTLE_FRAMES);
        drawCell(context, 0, "start");
        game.exports.web_motion(game.session,0, LOOK_DOWN_COUNTS);
        runFrames(30);
        drawCell(context, 1, "look down");
        game.exports.web_button(game.session,LEFT_BUTTON, 0, 0);
        runFrames(MINING_FRAMES);
        game.exports.web_button_up(game.session,LEFT_BUTTON);
        runFrames(ACTION_FRAMES);
        drawCell(context, 2, "mined a block");
        click(RIGHT_BUTTON);
        runFrames(ACTION_FRAMES);
        drawCell(context, 3, "placed one back");
        pressed("KeyE", 30, "inventory (E)", context, 12);
        keyDown("KeyE");
        keyUp("KeyE");
        game.exports.web_motion(game.session,0, -LOOK_DOWN_COUNTS);
        runFrames(30);
        pressed("KeyW", ACTION_FRAMES, "walked forward", context, 4);
        pressed("Space", 30, "jumped", context, 5);
        pressed("KeyT", 60, "threw a block", context, 6);
        keyDown("KeyV");
        keyUp("KeyV");
        pressed("Space", ACTION_FRAMES, "flew up (V)", context, 7);
        pressed("ShiftLeft", ACTION_FRAMES / 2, "sank (Shift)", context, 8);
        keyDown("KeyN");
        keyUp("KeyN");
        pressed("KeyW", ACTION_FRAMES, "noclip (N)", context, 9);
        pressed("ArrowLeft", ACTION_FRAMES / 2, "turned (arrow)", context, 10);
        keyDown("Space");
        runFrames(2 * ACTION_FRAMES);
        keyUp("Space");
        keyDown("KeyV");
        keyUp("KeyV");
        pressed("KeyS", ACTION_FRAMES, "walk mode, back", context, 11);
        note("status: " + lastStatus);
        note("gl error " + game.gl.getError());
    };

    const showCanvas = () => {
        const context = makeSheet(1);
        context.canvas.width = checkWidth;
        context.canvas.height = checkHeight;
        context.drawImage(canvas, 0, 0);
    };

    const run = () => {
        const frames = parseInt(parameters.get("frames")) || CHECK_FRAMES;
        const loopStart = performance.now();
        runFrames(frames);
        note("after " + frames + " frames in " + Math.round(performance.now() - loopStart) + "ms");
        note("status: " + lastStatus);
        note("gl error: " + game.gl.getError());
        note("memory: " + memoryMegabytes() + "MB");
        showCanvas();
    };

    const stepWorlds = () => {
        const steps = parseInt(parameters.get("index")) || 0;
        for (let step = 0; step < steps; step += 1) {
            keyDown("BracketRight");
            keyUp("BracketRight");
            game.exports.web_frame(game.session);
        }
    };

    const world = () => {
        const frames = parseInt(parameters.get("frames")) || CHECK_FRAMES;
        stepWorlds();
        game.exports.web_motion(game.session,parseFloat(parameters.get("turn")) || 0, parseFloat(parameters.get("pitch")) || 0);
        keyDown("KeyW");
        runFrames(parseInt(parameters.get("walk")) || 0);
        keyUp("KeyW");
        runFrames(frames);
        note("world: " + worldName() + ", gl error " + game.gl.getError() + ", memory " + memoryMegabytes() + "MB");
        showCanvas();
    };

    const percentile = (sorted, share) => sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * share))];

    const summary = (values) => {
        const sorted = [...values].sort((a, b) => a - b);
        const total = sorted.reduce((sum, value) => sum + value, 0);
        return "mean " + (total / sorted.length).toFixed(2) + " p50 " + percentile(sorted, PERCENTILE_MEDIAN).toFixed(2) + " p95 " + percentile(sorted, PERCENTILE_HIGH).toFixed(2);
    };

    const pixel = new Uint8Array(PIXEL_CHANNELS);

    const frameReport = () => new Float64Array(game.exports.memory.buffer, game.exports.web_frame_report(game.session), FRAME_REPORT_WORDS).slice();

    const timedFrame = (samples) => {
        phase.uploads = 0;
        phase.uploadCount = 0;
        phase.inVoxels = 0;
        phase.inFinish = 0;
        phase.inOthers = 0;
        phase.frameStart = performance.now();
        game.exports.web_frame(game.session);
        const frameEnd = performance.now();
        game.gl.readPixels(0, 0, 1, 1, game.gl.RGBA, game.gl.UNSIGNED_BYTE, pixel);
        const gpuEnd = performance.now();
        while (performance.now() - phase.frameStart < FRAME_INTERVAL_MILLISECONDS) {
        }
        samples.total.push(frameEnd - phase.frameStart);
        samples.gpu.push(gpuEnd - frameEnd);
        samples.before.push(phase.beforeBegin - phase.uploads);
        samples.uploads.push(phase.uploads);
        samples.voxels.push(phase.inVoxels);
        samples.finish.push(phase.inFinish);
        samples.others.push(phase.inOthers);
        samples.after.push(frameEnd - phase.finishEnd);
        samples.visible.push(phase.visible);
        const reported = frameReport();
        samples.stepping.push(reported[REPORT_STEPPING]);
        samples.painting.push(reported[REPORT_PAINTING]);
        samples.nearby.push(reported[REPORT_NEARBY]);
        samples.streaming.push(reported[REPORT_STREAMING]);
        samples.evicting.push(reported[REPORT_EVICTING]);
        STEP_PARTS.forEach((name, at) => samples[name].push(reported[STEP_PARTS_FIRST + at]));
        samples.updating.push(reported[REPORT_UPDATING]);
        samples.backlog.push(reported[REPORT_BACKLOG]);
        samples.lightQueued.push(reported[REPORT_LIGHT_QUEUED]);
        samples.undrawnNear.push(reported[REPORT_UNDRAWN_NEAR]);
        return phase.uploadCount;
    };

    const newSamples = () => {
        const made = {total: [], gpu: [], before: [], uploads: [], voxels: [], finish: [], others: [], after: [], visible: [], stepping: [], painting: [], nearby: [], streaming: [], evicting: []};
        for (const name of STEP_PARTS) {
            made[name] = [];
        }
        return {...made, updating: [], backlog: [], lightQueued: [], undrawnNear: []};
    };

    const report = (label, samples) => {
        const late = samples.total.filter((value) => value > FRAME_INTERVAL_MILLISECONDS).length;
        note(label + " (" + samples.total.length + " frames, " + late + " over " + FRAME_INTERVAL_MILLISECONDS.toFixed(1) + "ms, " + samples.total.reduce((sum, value) => sum + value, 0).toFixed(0) + "ms, visible " + summary(samples.visible) + ")");
        for (const name of Object.keys(samples)) {
            if (name !== "visible") {
                note("  " + name + ": " + summary(samples[name]));
            }
        }
        if (late > 0) {
            const lateOf = (name) => samples[name].filter((value, at) => samples.total[at] > FRAME_INTERVAL_MILLISECONDS);
            note("  in the late frames: " + LATE_PARTS.map((name) => name + " " + (lateOf(name).reduce((sum, value) => sum + value, 0) / late).toFixed(1)).join(", "));
            note("  the latest: " + samples.total.map((value, at) => at).sort((a, b) => samples.total[b] - samples.total[a]).slice(0, LATEST_SHOWN).map((at) => LATE_PARTS.map((name) => name + " " + samples[name][at].toFixed(0)).join(" ")).join(" | "));
        }
    };

    const bench = () => {
        note("extensions: " + game.gl.getSupportedExtensions().join(" "));
        stepWorlds();
        game.exports.web_frame(game.session);
        note("world: " + worldName());
        const loading = newSamples();
        let quiet = 0;
        const mostLoadFrames = parseInt(parameters.get("load")) || MOST_LOAD_FRAMES;
        while (quiet < QUIET_FRAMES && loading.total.length < mostLoadFrames) {
            const uploads = timedFrame(loading);
            if (uploads === 0 && loading.total[loading.total.length - 1] < QUIET_FRAME_MILLISECONDS) {
                quiet += 1;
            } else {
                quiet = 0;
            }
        }
        report("load until quiet", loading);
        const secondsOf = (totals) => (totals.reduce((sum, value) => sum + Math.max(value, FRAME_INTERVAL_MILLISECONDS), 0) / MILLISECONDS_PER_SECOND).toFixed(1) + "s";
        note("  at 60Hz this load takes " + secondsOf(loading.total));
        const undrawnAtEnd = loading.undrawnNear[loading.undrawnNear.length - 1];
        const nearDrawn = loading.undrawnNear.findLastIndex((value) => value > undrawnAtEnd) + 1;
        note("  the ground near the body is drawn after " + nearDrawn + " frames, " + secondsOf(loading.total.slice(0, nearDrawn)));
        showCanvas();
        const still = newSamples();
        for (let frame = 0; frame < BENCH_STILL_FRAMES; frame += 1) {
            timedFrame(still);
        }
        report("still", still);
        const flying = newSamples();
        keyDown("KeyN");
        keyUp("KeyN");
        keyDown("KeyW");
        for (let frame = 0; frame < BENCH_FLIGHT_FRAMES; frame += 1) {
            timedFrame(flying);
        }
        report("flight", flying);
        note("memory: " + memoryMegabytes() + "MB, gl error " + game.gl.getError());
    };

    const pointOf = (name, fallback) => [parseFloat(parameters.get(name + "x")) || fallback[0], parseFloat(parameters.get(name + "y")) || fallback[1]];

    const clickAt = (name, fallback) => {
        const [x, y] = pointOf(name, fallback);
        game.exports.web_button(game.session,LEFT_BUTTON, x, y);
        game.exports.web_button_up(game.session,LEFT_BUTTON);
        runFrames(2);
    };

    const lens = () => {
        const context = makeSheet(LENS_CELLS);
        stepWorlds();
        runFrames(SETTLE_FRAMES);
        drawCell(context, 0, "start");
        keyDown("KeyI");
        keyUp("KeyI");
        runFrames(2);
        drawCell(context, 1, "catalog (I)");
        if (parameters.get("stop") === "catalog") {
            showCanvas();
            return;
        }
        clickAt("item", RISING_LENS);
        drawCell(context, 2, "lens taken");
        keyDown("KeyI");
        keyUp("KeyI");
        game.exports.web_motion(game.session,0, parseFloat(parameters.get("pitch")) || LOOK_DOWN_COUNTS);
        runFrames(30);
        drawCell(context, 3, "looking down");
        click(RIGHT_BUTTON);
        runFrames(ACTION_FRAMES);
        drawCell(context, 4, "lens set down");
        showCanvas();
        note("status: " + lastStatus);
        note("gl error " + game.gl.getError());
    };

    const clickPoint = (point, button) => {
        game.exports.web_button(game.session,button, point[0], point[1]);
        game.exports.web_button_up(game.session,button);
        runFrames(2);
    };

    const tapped = (code) => {
        keyDown(code);
        keyUp(code);
        runFrames(2);
    };

    const placed = (slot) => {
        tapped("Digit" + (slot + 1));
        keyDown("ShiftLeft");
        runFrames(2);
        click(RIGHT_BUTTON);
        runFrames(SIGNAL_FRAMES);
        keyUp("ShiftLeft");
        runFrames(2);
    };

    const signals = () => {
        const context = makeSheet(SIGNAL_CELLS);
        const stopped = (step) => {
            const here = parameters.get("stop") === step;
            if (here) {
                showCanvas();
            }
            return here;
        };
        runFrames(SETTLE_FRAMES);
        tapped("KeyI");
        SIGNAL_ITEMS.forEach((item, slot) => {
            clickPoint(item, LEFT_BUTTON);
            clickPoint([SLOT_FIRST[0] + slot * SLOT_PITCH, SLOT_FIRST[1]], LEFT_BUTTON);
        });
        drawCell(context, 0, "blocks taken");
        tapped("KeyI");
        game.exports.web_motion(game.session,0, parseFloat(parameters.get("pitch")) || SIGNAL_LOOK_COUNTS);
        runFrames(30);
        placed(2);
        drawCell(context, 1, "lever off");
        click(RIGHT_BUTTON);
        runFrames(SIGNAL_FRAMES);
        drawCell(context, 2, "lever on");
        placed(1);
        placed(0);
        drawCell(context, 3, "display set down");
        click(RIGHT_BUTTON);
        runFrames(2);
        if (stopped("display")) {
            return;
        }
        clickPoint(pointOf("line", DISPLAY_LINE), LEFT_BUTTON);
        SIGNAL_TEXT.forEach(tapped);
        tapped("Enter");
        drawCell(context, 4, "display written");
        tapped("Escape");
        runFrames(SIGNAL_FRAMES);
        drawCell(context, 5, "a plus 4 shown");
        if (stopped("shown")) {
            return;
        }
        game.exports.web_motion(game.session,parseFloat(parameters.get("turn")) || PIPE_TURN_COUNTS, 0);
        runFrames(30);
        placed(CHEST_SLOT);
        drawCell(context, 6, "chest set down");
        click(RIGHT_BUTTON);
        runFrames(2);
        drawCell(context, 7, "chest opened");
        if (stopped("chest")) {
            return;
        }
        keyDown("ShiftLeft");
        runFrames(2);
        clickPoint(pointOf("stack", OWN_STACK), LEFT_BUTTON);
        keyUp("ShiftLeft");
        runFrames(2);
        drawCell(context, 8, "stack put in");
        tapped("Escape");
        PIPE_SLOTS.forEach(placed);
        drawCell(context, 9, "pipe laid to a second chest");
        runFrames(PIPE_FRAMES);
        click(RIGHT_BUTTON);
        runFrames(2);
        showCanvas();
        note("status: " + lastStatus);
        note("gl error " + game.gl.getError());
    };

    const sight = () => {
        runFrames(SETTLE_FRAMES);
        tapped("KeyC");
        clickPoint(PLACES_SECTION, LEFT_BUTTON);
        for (const point of parameters.getAll("click")) {
            clickPoint(point.split(",").map(parseFloat), LEFT_BUTTON);
        }
        const wheels = parseInt(parameters.get("wheel")) || 0;
        for (let turn = 0; turn < wheels; turn += 1) {
            clickPoint(CHEATS_MIDDLE, WHEEL_AHEAD);
        }
        if (parameters.get("stop") === "cheats") {
            showCanvas();
            return;
        }
        clickPoint(pointOf("sight", CHEATS_MIDDLE), LEFT_BUTTON);
        game.exports.web_motion(game.session,parseFloat(parameters.get("turn")) || 0, parseFloat(parameters.get("pitch")) || 0);
        runFrames(parseInt(parameters.get("frames")) || CHECK_FRAMES);
        keyDown("KeyW");
        runFrames(parseInt(parameters.get("walk")) || 0);
        keyUp("KeyW");
        note("status: " + lastStatus);
        note("memory " + memoryMegabytes() + "MB, gl error " + game.gl.getError());
        showCanvas();
    };

    const modes = {tour, flight, save, actions, run, world, bench, lens, signals, sight};
    modes[parameters.get("mode") || "run"]();
};

check();
