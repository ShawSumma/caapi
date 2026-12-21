const STROKE_FIRST = 0;
const STROKE_REPEATED = 1;
const CAPTURE_RELEASED = 0;
const CAPTURE_CAPTURED = 1;
const LOCK_REFUSED = "the browser refused to capture the mouse; click the game again";
const CLICK_TO_PLAY = "click the game to play";
const ESCAPE_NAME = "Escape";

const play = async () => {
    const canvas = document.getElementById("game");
    const status = document.getElementById("status");
    const failures = failuresGoTo(document.getElementById("failure"));
    const showStatus = (text) => {
        document.title = text;
    };
    resizeCanvas(canvas);
    const game = createGame(canvas, showStatus, failures.show, {antialias: false, alpha: false, depth: false, stencil: false, powerPreference: "high-performance"});
    if (game !== null) {
        const module = await WebAssembly.compile(wasmFromBase64(CAAPI_WASM));
        game.attach(await WebAssembly.instantiate(module, game.imports));
        resizeCanvas(canvas);
        game.start(canvas.width, canvas.height, renderRadiusFromAddress(), creativeFromAddress());
        status.hidden = true;
        const isCaptured = () => document.pointerLockElement === canvas;
        const pixelsOf = (event) => {
            const box = canvas.getBoundingClientRect();
            const scale = canvas.width / box.width;
            return [(event.clientX - box.left) * scale, (event.clientY - box.top) * scale];
        };
        const refused = () => {
            status.textContent = LOCK_REFUSED;
            status.hidden = false;
        };
        const lockIfWanted = () => {
            if (!isCaptured() && game.exports.web_wants_lock(game.session) !== 0) {
                const asked = canvas.requestPointerLock();
                if (asked instanceof Promise) {
                    asked.catch(refused);
                }
            }
        };
        document.addEventListener("pointerlockchange", () => {
            if (isCaptured()) {
                status.hidden = true;
                game.exports.web_capture(game.session,CAPTURE_CAPTURED);
            } else {
                game.exports.web_capture(game.session,CAPTURE_RELEASED);
            }
        });
        document.addEventListener("pointerlockerror", refused);
        window.addEventListener("blur", () => game.exports.web_blur(game.session));
        canvas.addEventListener("mousedown", (event) => {
            event.preventDefault();
            const button = BUTTON_NUMBERS[event.button];
            if (button !== undefined) {
                const [x, y] = pixelsOf(event);
                game.exports.web_button(game.session,button, x, y);
                lockIfWanted();
            }
        });
        document.addEventListener("mouseup", (event) => {
            const button = BUTTON_NUMBERS[event.button];
            if (button !== undefined) {
                game.exports.web_button_up(game.session,button);
            }
        });
        canvas.addEventListener("contextmenu", (event) => event.preventDefault());
        canvas.addEventListener("wheel", (event) => {
            if (event.deltaY !== 0) {
                event.preventDefault();
                const [x, y] = pixelsOf(event);
                game.exports.web_button(game.session,event.deltaY < 0 ? WHEEL_BACK : WHEEL_AHEAD, x, y);
                game.exports.web_button_up(game.session,event.deltaY < 0 ? WHEEL_BACK : WHEEL_AHEAD);
            }
        });
        document.addEventListener("mousemove", (event) => {
            if (isCaptured()) {
                game.exports.web_motion(game.session,event.movementX, event.movementY);
            } else {
                const [x, y] = pixelsOf(event);
                game.exports.web_pointer(game.session,x, y);
            }
        });
        document.addEventListener("keydown", (event) => {
            const name = keyNameOf(event.code);
            const shortcut = event.ctrlKey || event.metaKey || event.altKey;
            if (name !== undefined && !shortcut && game.exports.web_takes_keys(game.session,isCaptured() ? 1 : 0) !== 0) {
                event.preventDefault();
                if (event.key.length === 1) {
                    game.exports.web_text(game.session,event.key.charCodeAt(0));
                }
                game.exports.web_key_down(game.session,game.name(name), event.repeat ? STROKE_REPEATED : STROKE_FIRST);
                if (name !== ESCAPE_NAME) {
                    lockIfWanted();
                } else if (!isCaptured() && game.exports.web_wants_lock(game.session) !== 0) {
                    status.textContent = CLICK_TO_PLAY;
                    status.hidden = false;
                }
            }
        });
        document.addEventListener("keyup", (event) => {
            const name = keyNameOf(event.code);
            if (name !== undefined) {
                game.exports.web_key_up(game.session,game.name(name));
            }
        });
        window.addEventListener("resize", () => {
            const changed = resizeCanvas(canvas);
            if (changed) {
                game.makeTargets(canvas.width, canvas.height);
                game.exports.web_resize(game.session,canvas.width, canvas.height);
            }
        });
        window.addEventListener("pagehide", () => {
            if (!failures.failed) {
                game.exports.web_save(game.session);
            }
        });
        document.addEventListener("visibilitychange", () => {
            if (document.hidden && !failures.failed) {
                game.exports.web_save(game.session);
            }
        });
        const frame = () => {
            if (!failures.failed) {
                game.exports.web_frame(game.session);
                requestAnimationFrame(frame);
            }
        };
        requestAnimationFrame(frame);
    }
};

play();
