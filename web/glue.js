const KEY_NAMES = {Space: "space", ShiftLeft: "Shift_L", ArrowLeft: "Left", ArrowRight: "Right", ArrowUp: "Up", ArrowDown: "Down", Minus: "minus", Equal: "equal", BracketLeft: "bracketleft", BracketRight: "bracketright", Backslash: "backslash", Semicolon: "semicolon", Quote: "apostrophe", Comma: "comma", Period: "period", Slash: "slash", Backquote: "grave", Escape: "Escape", Tab: "Tab", Enter: "Return", Backspace: "BackSpace", Delete: "Delete"};
const BUTTON_NUMBERS = [1, 2, 3];
const WHEEL_BACK = 4;
const WHEEL_AHEAD = 5;
const STORAGE_PREFIX = "caapi:";
const STORAGE_CHUNK = 8192;
const BASE64_BYTES = 3;
const BASE64_CHARACTERS = 4;
const GRAPHICS_FAILED = "The graphics could not start. Update your browser or graphics driver.";
const GAME_STOPPED = "The game stopped because of an error. Reload the page to continue from your last save.";

const keyNameOf = (code) => {
    if (code.startsWith("Key")) {
        return code.slice(3).toLowerCase();
    } else if (code.startsWith("Digit")) {
        return code.slice(5);
    } else {
        return KEY_NAMES[code];
    }
};
const VOXEL_UNIFORMS = ["face_texture", "exposed_texture", "textures", "sign_textures", "detail_texture", "grain_noise", "current_draw.transform", "current_draw.reversed", "current_draw.lit", "dimension", "cell_ratio", "material_texture", "scene_texture", "clear_pass"];
const PROGRAM_UNIFORMS = [VOXEL_UNIFORMS, ["corners"], ["model", "low_corner", "marker_look", "high_corner", "marker_color", "marker_occlusion", "marker_material", "material_texture", "scene_texture"], ["depth_input", "through_input", "land_map"], ["width_over_height"], ["glyph_atlas"], ["image"], ["scene", "previous", "glare_core", "glare_tail", "afterimage"], ["far_lamp_texture", "material_texture", "lamp_model", "lamp_reach", "lamp_window", "lamp_side", "lamp_least_angle"], ["glare_input", "glare_stage", "glare_cell"], ["through_input"], [...VOXEL_UNIFORMS, "through_input"]];
const PROGRAM_VOXELS = 0;
const PROGRAM_HIGHLIGHT = 1;
const PROGRAM_MARKER = 2;
const PROGRAM_FOG = 3;
const PROGRAM_CROSSHAIR = 4;
const PROGRAM_HUD = 5;
const PROGRAM_PRESENT = 6;
const PROGRAM_POST = 7;
const PROGRAM_FAR_LAMP = 8;
const PROGRAM_GLARE = 9;
const PROGRAM_VEIL = 10;
const PROGRAM_SHEEN = 11;
const GLARE_ROWS = 540;
const GLARE_GATHER = 0;
const GLARE_CORE_ACROSS = 1;
const GLARE_CORE_DOWN = 2;
const GLARE_TAIL_ACROSS = 3;
const GLARE_TAIL_DOWN = 4;
const GLARE_INPUTS = [null, GLARE_GATHER, GLARE_CORE_ACROSS, GLARE_GATHER, GLARE_TAIL_ACROSS];
const TEXELS_PER_LAMP = 2;
const VERTICES_PER_LAMP = 6;
const LAMP_PUSH_REACH_WORD = 16;
const HISTORY_COUNT = 2;
const DEFAULT_RENDER_RADIUS = 5;
const MOST_RENDER_RADIUS = 6;
const FACE_TEXTURE_WIDTH = 4096;
const WORDS_PER_FACE = 5;
const FACE_TEXEL_WORDS = 4;
const GLOW_WORD = 4;
const DETAIL_TEXELS_PER_FACE = 6;
const WORDS_PER_TEXEL = 4;
const COMMON_BINDING = 0;
const UNIT_FACES = 0;
const UNIT_TEXTURES = 1;
const UNIT_DEPTH = 2;
const UNIT_THROUGH = 3;
const UNIT_IMAGE = 4;
const UNIT_ATLAS = 5;
const UNIT_SHOWN = 6;
const UNIT_PREVIOUS = 7;
const UNIT_DETAILS = 8;
const UNIT_GRAIN = 9;
const UNIT_LAMPS = 10;
const UNIT_EXPOSED = 11;
const UNIT_GLARE_INPUT = 12;
const UNIT_GLARE_CORE = 13;
const UNIT_GLARE_TAIL = 14;
const UNIT_LAND = 15;
const UNIT_MATERIALS = 16;
const UNIT_SIGNS = 17;
const UNIT_SCENE = 18;
const CHUNK_RECORD_WORDS = 22;
const CHUNK_LIT_WORD = 20;
const VERTICES_PER_FACE = 6;
const MATRIX_WORDS = 16;
const MARKER_LOW_WORD = 16;
const MARKER_LOOK_WORD = 19;
const MARKER_HIGH_WORD = 20;
const MARKER_COLOR_WORD = 23;
const MARKER_OCCLUSION_WORD = 24;
const MARKER_MATERIAL_WORD = 26;
const CUBE_CORNER_WORDS = 32;
const CUBE_EDGE_VERTICES = 24;
const CROSSHAIR_VERTICES = 18;
const CROSSHAIR_SHOWN = 1;
const FULLSCREEN_VERTICES = 3;
const HUD_VERTEX_BYTES = 16;
const HUD_COLOR_OFFSET = 8;
const HUD_TEXEL_OFFSET = 12;
const TEXEL_BYTES = 4;
const CIOVEC_WORDS = 2;
const WASI_ERRNO_SUCCESS = 0;
const WASI_ERRNO_BADF = 8;
const NANOSECONDS_PER_MILLISECOND = 1e6;
const POST_AFTERIMAGE_WORD = 0;
const CLEAR_SOLID = 0;
const CLEAR_ABSORBING = 1;
const CLEAR_REFLECTING = 2;

const gameOn = (canvas, gl, showStatus, showFailure) => {
    let memory = null;
    let bytes = null;
    let words = null;
    let floats = null;
    const programs = [];
    const decoder = new TextDecoder();

    const refreshViews = () => {
        if (bytes === null || bytes.buffer !== memory.buffer) {
            bytes = new Uint8Array(memory.buffer);
            words = new Uint32Array(memory.buffer);
            floats = new Float32Array(memory.buffer);
        }
    };

    const textAt = (pointer, length) => {
        refreshViews();
        return decoder.decode(bytes.subarray(pointer, pointer + length));
    };

    const cString = (pointer) => {
        refreshViews();
        let end = pointer;
        while (bytes[end] !== 0) {
            end += 1;
        }
        return textAt(pointer, end - pointer);
    };

    const graphicsFailed = (detail) => {
        console.error(detail);
        showFailure(GRAPHICS_FAILED);
    };

    const compile = (type, source) => {
        const shader = gl.createShader(type);
        gl.shaderSource(shader, source);
        gl.compileShader(shader);
        return shader;
    };

    const started = [];

    const web_gl_program = (index, vertex, vertexLength, fragment, fragmentLength) => {
        const made = gl.createProgram();
        const shaders = [compile(gl.VERTEX_SHADER, textAt(vertex, vertexLength)), compile(gl.FRAGMENT_SHADER, textAt(fragment, fragmentLength))];
        for (const shader of shaders) {
            gl.attachShader(made, shader);
        }
        gl.linkProgram(made);
        started.push({index, made, shaders});
    };

    const finishProgram = ({index, made, shaders}) => {
        if (!gl.getProgramParameter(made, gl.LINK_STATUS)) {
            for (const shader of shaders) {
                if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
                    graphicsFailed("a shader failed to compile: " + gl.getShaderInfoLog(shader));
                }
            }
            graphicsFailed("shaders failed to link: " + gl.getProgramInfoLog(made));
        }
        const block = gl.getUniformBlockIndex(made, "Common");
        if (block !== gl.INVALID_INDEX) {
            gl.uniformBlockBinding(made, block, COMMON_BINDING);
        }
        const uniforms = {};
        for (const name of PROGRAM_UNIFORMS[index]) {
            uniforms[name] = gl.getUniformLocation(made, name);
        }
        programs[index] = {made, uniforms};
    };

    const emptyVertices = gl.createVertexArray();
    const hudVertices = gl.createVertexArray();
    const hudBuffer = gl.createBuffer();
    gl.bindVertexArray(hudVertices);
    gl.bindBuffer(gl.ARRAY_BUFFER, hudBuffer);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, HUD_VERTEX_BYTES, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 4, gl.UNSIGNED_BYTE, true, HUD_VERTEX_BYTES, HUD_COLOR_OFFSET);
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 2, gl.UNSIGNED_SHORT, false, HUD_VERTEX_BYTES, HUD_TEXEL_OFFSET);
    gl.bindVertexArray(emptyVertices);
    let atlasTexture = null;

    const commonBuffer = gl.createBuffer();
    let commonBytes = 0;

    let faceTexture = null;
    let exposedTexture = null;
    let faceRows = 0;
    let detailTexture = null;
    let detailRows = 0;
    let lampTexture = null;
    let lampRows = 0;
    let materialTexture = null;
    let materialRows = 0;
    let tableTexture = null;
    let sceneRows = 0;
    const copyFramebuffer = gl.createFramebuffer();
    const geometryFramebuffer = gl.createFramebuffer();
    const overlayFramebuffer = gl.createFramebuffer();
    const surfaceFramebuffer = gl.createFramebuffer();
    const postFramebuffers = [gl.createFramebuffer(), gl.createFramebuffer()];
    const shownFramebuffer = gl.createFramebuffer();
    const glareFramebuffers = GLARE_INPUTS.map(() => gl.createFramebuffer());
    let glareTextures = [];
    let glareCell = 1;
    let glareWidth = 0;
    let glareHeight = 0;
    let sceneTexture = null;
    let shownTexture = null;
    let historyTextures = [];
    let historyAt = 0;
    let historyKept = false;
    let targets = [];
    let targetWidth = 0;
    let targetHeight = 0;
    let sceneScale = 1;
    let sceneWidth = 0;
    let sceneHeight = 0;

    const makeIntegerTexture = (unit, format, rows) => {
        const texture = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + unit);
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.texStorage2D(gl.TEXTURE_2D, 1, format, FACE_TEXTURE_WIDTH, rows);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        return texture;
    };

    const grownTexture = (unit, format, old, oldRows, rows) => {
        const grown = makeIntegerTexture(unit, format, rows);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, copyFramebuffer);
        gl.framebufferTexture2D(gl.READ_FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, old, 0);
        gl.copyTexSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 0, 0, FACE_TEXTURE_WIDTH, oldRows);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
        gl.deleteTexture(old);
        return grown;
    };

    const uploadTexels = (offset, count, source, format, wordsPerTexel, type, view) => {
        let at = offset;
        let from = source;
        let left = count;
        while (left > 0) {
            const column = at % FACE_TEXTURE_WIDTH;
            let across = Math.min(left, FACE_TEXTURE_WIDTH - column);
            let down = 1;
            if (column === 0 && left >= FACE_TEXTURE_WIDTH) {
                across = FACE_TEXTURE_WIDTH;
                down = Math.floor(left / FACE_TEXTURE_WIDTH);
            }
            const run = across * down;
            gl.texSubImage2D(gl.TEXTURE_2D, 0, column, Math.floor(at / FACE_TEXTURE_WIDTH), across, down, format, type, view, from);
            at += run;
            from += run * wordsPerTexel;
            left -= run;
        }
    };

    const rowsFor = (capacity) => Math.ceil(capacity / FACE_TEXTURE_WIDTH);

    const detailRowsFor = (capacity) => rowsFor(capacity * DETAIL_TEXELS_PER_FACE);

    const makeTarget = (format, attachment, framebuffers, width, height, filter) => {
        const texture = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.texStorage2D(gl.TEXTURE_2D, 1, format, width, height);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        for (const framebuffer of framebuffers) {
            gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
            gl.framebufferTexture2D(gl.FRAMEBUFFER, attachment, gl.TEXTURE_2D, texture, 0);
        }
        targets.push(texture);
        return texture;
    };

    const makeTargets = (width, height) => {
        for (const texture of targets) {
            gl.deleteTexture(texture);
        }
        targets = [];
        targetWidth = width;
        targetHeight = height;
        sceneWidth = Math.max(1, Math.round(width * sceneScale));
        sceneHeight = Math.max(1, Math.round(height * sceneScale));
        gl.activeTexture(gl.TEXTURE0 + UNIT_IMAGE);
        sceneTexture = makeTarget(gl.RGBA16F, gl.COLOR_ATTACHMENT0, [geometryFramebuffer, overlayFramebuffer, surfaceFramebuffer], sceneWidth, sceneHeight, gl.LINEAR);
        gl.activeTexture(gl.TEXTURE0 + UNIT_SHOWN);
        shownTexture = makeTarget(gl.SRGB8_ALPHA8, gl.COLOR_ATTACHMENT0, [shownFramebuffer, ...postFramebuffers], width, height, gl.NEAREST);
        gl.activeTexture(gl.TEXTURE0 + UNIT_PREVIOUS);
        historyTextures = postFramebuffers.map((framebuffer) => makeTarget(gl.RGBA16F, gl.COLOR_ATTACHMENT1, [framebuffer], width, height, gl.NEAREST));
        for (const framebuffer of postFramebuffers) {
            gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
            gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
            if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
                graphicsFailed("a post framebuffer is incomplete");
            }
        }
        historyAt = 0;
        historyKept = false;
        glareCell = Math.max(1, Math.floor(sceneHeight / GLARE_ROWS));
        glareWidth = Math.ceil(sceneWidth / glareCell);
        glareHeight = Math.ceil(sceneHeight / glareCell);
        gl.activeTexture(gl.TEXTURE0 + UNIT_GLARE_INPUT);
        glareTextures = glareFramebuffers.map((framebuffer) => makeTarget(gl.RGBA16F, gl.COLOR_ATTACHMENT0, [framebuffer], glareWidth, glareHeight, gl.LINEAR));
        for (const framebuffer of glareFramebuffers) {
            gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
            if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
                graphicsFailed("a glare framebuffer is incomplete");
            }
        }
        gl.activeTexture(gl.TEXTURE0 + UNIT_THROUGH);
        makeTarget(gl.RGBA16F, gl.COLOR_ATTACHMENT1, [geometryFramebuffer], sceneWidth, sceneHeight, gl.NEAREST);
        gl.activeTexture(gl.TEXTURE0 + UNIT_DEPTH);
        makeTarget(gl.DEPTH_COMPONENT32F, gl.DEPTH_ATTACHMENT, [geometryFramebuffer, surfaceFramebuffer], sceneWidth, sceneHeight, gl.NEAREST);
        gl.bindFramebuffer(gl.FRAMEBUFFER, geometryFramebuffer);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
            graphicsFailed("the geometry framebuffer is incomplete");
        }
        gl.bindFramebuffer(gl.FRAMEBUFFER, surfaceFramebuffer);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0]);
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
            graphicsFailed("the surface framebuffer is incomplete");
        }
        gl.bindFramebuffer(gl.FRAMEBUFFER, overlayFramebuffer);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0]);
    };

    const uploadLayers = (pixels, size, mips, first, count) => {
        let offset = pixels;
        for (let mip = 0; mip < mips; mip += 1) {
            const side = size >> mip;
            gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, mip, 0, 0, first, side, side, count, gl.RGBA, gl.UNSIGNED_BYTE, bytes, offset);
            offset += side * side * TEXEL_BYTES * count;
        }
    };

    const web_gl_sign = (pixels, size, mips, layer) => {
        refreshViews();
        gl.activeTexture(gl.TEXTURE0 + UNIT_SIGNS);
        uploadLayers(pixels, size, mips, layer, 1);
    };

    const makeTextureArray = (unit, format, pixels, size, mips, layers, edges) => {
        const texture = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + unit);
        gl.bindTexture(gl.TEXTURE_2D_ARRAY, texture);
        gl.texStorage3D(gl.TEXTURE_2D_ARRAY, mips, format, size, size, layers);
        uploadLayers(pixels, size, mips, 0, layers);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_S, edges);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_T, edges);
        return texture;
    };

    let signTexture = null;

    const web_gl_sign_layers = (pixels, size, mips, layers) => {
        refreshViews();
        if (signTexture !== null) {
            gl.deleteTexture(signTexture);
        }
        signTexture = makeTextureArray(UNIT_SIGNS, gl.SRGB8_ALPHA8, pixels, size, mips, layers, gl.REPEAT);
    };

    const web_gl_setup = (pixels, size, mips, layers, grain, grainSize, grainMips, grainLayers, faceCapacity) => {
        refreshViews();
        started.forEach(finishProgram);
        for (const voxels of [programs[PROGRAM_VOXELS], programs[PROGRAM_SHEEN]]) {
            gl.useProgram(voxels.made);
            gl.uniform1i(voxels.uniforms.face_texture, UNIT_FACES);
            gl.uniform1i(voxels.uniforms.exposed_texture, UNIT_EXPOSED);
            gl.uniform1i(voxels.uniforms.textures, UNIT_TEXTURES);
            gl.uniform1i(voxels.uniforms.sign_textures, UNIT_SIGNS);
            gl.uniform1i(voxels.uniforms.detail_texture, UNIT_DETAILS);
            gl.uniform1i(voxels.uniforms.grain_noise, UNIT_GRAIN);
            gl.uniform1i(voxels.uniforms.material_texture, UNIT_MATERIALS);
            gl.uniform1i(voxels.uniforms.scene_texture, UNIT_SCENE);
        }
        const marker = programs[PROGRAM_MARKER];
        gl.useProgram(marker.made);
        gl.uniform1i(marker.uniforms.material_texture, UNIT_MATERIALS);
        gl.uniform1i(marker.uniforms.scene_texture, UNIT_SCENE);
        for (const reader of [programs[PROGRAM_VEIL], programs[PROGRAM_SHEEN]]) {
            gl.useProgram(reader.made);
            gl.uniform1i(reader.uniforms.through_input, UNIT_THROUGH);
        }
        const fog = programs[PROGRAM_FOG];
        gl.useProgram(fog.made);
        gl.uniform1i(fog.uniforms.depth_input, UNIT_DEPTH);
        gl.uniform1i(fog.uniforms.through_input, UNIT_THROUGH);
        gl.uniform1i(fog.uniforms.land_map, UNIT_LAND);
        landMap(0, 1, 1);
        const present = programs[PROGRAM_PRESENT];
        gl.useProgram(present.made);
        gl.uniform1i(present.uniforms.image, UNIT_SHOWN);
        const post = programs[PROGRAM_POST];
        gl.useProgram(post.made);
        gl.uniform1i(post.uniforms.scene, UNIT_IMAGE);
        gl.uniform1i(post.uniforms.previous, UNIT_PREVIOUS);
        gl.uniform1i(post.uniforms.glare_core, UNIT_GLARE_CORE);
        gl.uniform1i(post.uniforms.glare_tail, UNIT_GLARE_TAIL);
        const glare = programs[PROGRAM_GLARE];
        gl.useProgram(glare.made);
        gl.uniform1i(glare.uniforms.glare_input, UNIT_GLARE_INPUT);
        const hud = programs[PROGRAM_HUD];
        gl.useProgram(hud.made);
        gl.uniform1i(hud.uniforms.glyph_atlas, UNIT_ATLAS);
        makeTextureArray(UNIT_TEXTURES, gl.SRGB8_ALPHA8, pixels, size, mips, layers, gl.REPEAT);
        makeTextureArray(UNIT_GRAIN, gl.RGBA8, grain, grainSize, grainMips, grainLayers, gl.MIRRORED_REPEAT);
        faceRows = rowsFor(faceCapacity);
        faceTexture = makeIntegerTexture(UNIT_FACES, gl.RGBA32UI, faceRows);
        exposedTexture = makeIntegerTexture(UNIT_EXPOSED, gl.R32UI, faceRows);
        detailRows = 1;
        detailTexture = makeIntegerTexture(UNIT_DETAILS, gl.RGBA32UI, detailRows);
        makeTargets(canvas.width, canvas.height);
    };

    const web_gl_grow_faces = (capacity) => {
        const rows = rowsFor(capacity);
        faceTexture = grownTexture(UNIT_FACES, gl.RGBA32UI, faceTexture, faceRows, rows);
        exposedTexture = grownTexture(UNIT_EXPOSED, gl.R32UI, exposedTexture, faceRows, rows);
        faceRows = rows;
    };

    let main = new Uint32Array(0);
    let glow = new Uint32Array(0);

    const web_gl_upload_faces = (offset, count, faces) => {
        refreshViews();
        if (count > glow.length) {
            glow = new Uint32Array(2 * count);
            main = new Uint32Array(glow.length * FACE_TEXEL_WORDS);
        }
        let from = faces >>> 2;
        let into = 0;
        for (let face = 0; face < count; face += 1) {
            main[into] = words[from];
            main[into + 1] = words[from + 1];
            main[into + 2] = words[from + 2];
            main[into + 3] = words[from + 3];
            glow[face] = words[from + GLOW_WORD];
            from += WORDS_PER_FACE;
            into += FACE_TEXEL_WORDS;
        }
        gl.activeTexture(gl.TEXTURE0 + UNIT_FACES);
        gl.bindTexture(gl.TEXTURE_2D, faceTexture);
        uploadTexels(offset, count, 0, gl.RGBA_INTEGER, FACE_TEXEL_WORDS, gl.UNSIGNED_INT, main);
        gl.activeTexture(gl.TEXTURE0 + UNIT_EXPOSED);
        gl.bindTexture(gl.TEXTURE_2D, exposedTexture);
        uploadTexels(offset, count, 0, gl.RED_INTEGER, 1, gl.UNSIGNED_INT, glow);
    };

    const web_gl_materials = (texels, count) => {
        refreshViews();
        const rows = rowsFor(count);
        if (rows > materialRows) {
            if (materialTexture !== null) {
                gl.deleteTexture(materialTexture);
            }
            materialRows = rows;
            materialTexture = makeIntegerTexture(UNIT_MATERIALS, gl.RGBA32UI, materialRows);
        }
        gl.activeTexture(gl.TEXTURE0 + UNIT_MATERIALS);
        gl.bindTexture(gl.TEXTURE_2D, materialTexture);
        uploadTexels(0, count, texels >>> 2, gl.RGBA_INTEGER, WORDS_PER_TEXEL, gl.UNSIGNED_INT, words);
    };

    const web_gl_scene = (texels, count) => {
        refreshViews();
        const rows = rowsFor(count);
        if (rows > sceneRows) {
            if (tableTexture !== null) {
                gl.deleteTexture(tableTexture);
            }
            sceneRows = rows;
            tableTexture = makeIntegerTexture(UNIT_SCENE, gl.RGBA32UI, sceneRows);
        }
        gl.activeTexture(gl.TEXTURE0 + UNIT_SCENE);
        gl.bindTexture(gl.TEXTURE_2D, tableTexture);
        uploadTexels(0, count, texels >>> 2, gl.RGBA_INTEGER, WORDS_PER_TEXEL, gl.UNSIGNED_INT, words);
    };

    const web_gl_resize_details = (capacity) => {
        const rows = detailRowsFor(capacity);
        detailTexture = grownTexture(UNIT_DETAILS, gl.RGBA32UI, detailTexture, detailRows, rows);
        detailRows = rows;
    };

    const web_gl_upload_details = (offset, count, details) => {
        refreshViews();
        gl.activeTexture(gl.TEXTURE0 + UNIT_DETAILS);
        gl.bindTexture(gl.TEXTURE_2D, detailTexture);
        uploadTexels(offset * DETAIL_TEXELS_PER_FACE, count * DETAIL_TEXELS_PER_FACE, details >>> 2, gl.RGBA_INTEGER, WORDS_PER_TEXEL, gl.UNSIGNED_INT, words);
    };

    const web_gl_far_lamps = (lamps, from, count) => {
        refreshViews();
        const rows = rowsFor(count * TEXELS_PER_LAMP);
        let first = from;
        if (rows > lampRows) {
            if (lampTexture !== null) {
                gl.deleteTexture(lampTexture);
            }
            lampRows = Math.max(rows, 2 * lampRows);
            lampTexture = makeIntegerTexture(UNIT_LAMPS, gl.RGBA32F, lampRows);
            first = 0;
        }
        gl.activeTexture(gl.TEXTURE0 + UNIT_LAMPS);
        gl.bindTexture(gl.TEXTURE_2D, lampTexture);
        uploadTexels(first * TEXELS_PER_LAMP, (count - first) * TEXELS_PER_LAMP, (lamps >>> 2) + first * TEXELS_PER_LAMP * WORDS_PER_TEXEL, gl.RGBA, WORDS_PER_TEXEL, gl.FLOAT, floats);
    };

    let landTexture = null;
    let landWidth = 0;
    let landHeight = 0;

    const landMap = (texels, width, height) => {
        gl.activeTexture(gl.TEXTURE0 + UNIT_LAND);
        if (width !== landWidth || height !== landHeight) {
            if (landTexture !== null) {
                gl.deleteTexture(landTexture);
            }
            landTexture = gl.createTexture();
            gl.bindTexture(gl.TEXTURE_2D, landTexture);
            gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA32F, width, height);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
            landWidth = width;
            landHeight = height;
        }
        gl.bindTexture(gl.TEXTURE_2D, landTexture);
        if (texels !== 0) {
            gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, width, height, gl.RGBA, gl.FLOAT, floats, texels >>> 2);
        }
    };

    const web_gl_land_map = (texels, width, height) => {
        refreshViews();
        landMap(texels, width, height);
    };

    const web_gl_far_lamp_draw = (count, push) => {
        refreshViews();
        const lamp = programs[PROGRAM_FAR_LAMP];
        const at = push >>> 2;
        gl.useProgram(lamp.made);
        gl.activeTexture(gl.TEXTURE0 + UNIT_LAMPS);
        gl.bindTexture(gl.TEXTURE_2D, lampTexture);
        gl.uniform1i(lamp.uniforms.far_lamp_texture, UNIT_LAMPS);
        gl.uniform1i(lamp.uniforms.material_texture, UNIT_MATERIALS);
        gl.uniformMatrix4fv(lamp.uniforms.lamp_model, false, floats, at, MATRIX_WORDS);
        gl.uniform1f(lamp.uniforms.lamp_reach, floats[at + LAMP_PUSH_REACH_WORD]);
        gl.uniform1f(lamp.uniforms.lamp_window, floats[at + LAMP_PUSH_REACH_WORD + 1]);
        gl.uniform1f(lamp.uniforms.lamp_side, floats[at + LAMP_PUSH_REACH_WORD + 2]);
        gl.uniform1f(lamp.uniforms.lamp_least_angle, floats[at + LAMP_PUSH_REACH_WORD + 3]);
        gl.drawArrays(gl.TRIANGLES, 0, count * VERTICES_PER_LAMP);
    };

    const web_gl_begin = (uniforms, count) => {
        refreshViews();
        gl.bindBuffer(gl.UNIFORM_BUFFER, commonBuffer);
        if (count !== commonBytes) {
            gl.bufferData(gl.UNIFORM_BUFFER, count, gl.DYNAMIC_DRAW);
            gl.bindBufferBase(gl.UNIFORM_BUFFER, COMMON_BINDING, commonBuffer);
            commonBytes = count;
        }
        gl.bufferSubData(gl.UNIFORM_BUFFER, 0, bytes, uniforms, count);
        gl.bindFramebuffer(gl.FRAMEBUFFER, geometryFramebuffer);
        gl.viewport(0, 0, sceneWidth, sceneHeight);
        gl.depthMask(true);
        gl.colorMask(true, true, true, true);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
        gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 0]);
        gl.clearBufferfv(gl.COLOR, 1, [0, 0, 0, 0]);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.NONE]);
        gl.clearBufferfv(gl.DEPTH, 0, [0]);
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.GREATER);
        gl.disable(gl.BLEND);
        gl.bindVertexArray(emptyVertices);
    };

    const web_gl_voxels = (chunks, count, dimension, cellRatio, clearPass) => {
        refreshViews();
        let voxels = programs[PROGRAM_VOXELS];
        if (clearPass === CLEAR_REFLECTING) {
            voxels = programs[PROGRAM_SHEEN];
        }
        const uniforms = voxels.uniforms;
        const transformUniform = uniforms["current_draw.transform"];
        const reversedUniform = uniforms["current_draw.reversed"];
        const litUniform = uniforms["current_draw.lit"];
        gl.useProgram(voxels.made);
        gl.activeTexture(gl.TEXTURE0 + UNIT_FACES);
        gl.bindTexture(gl.TEXTURE_2D, faceTexture);
        gl.activeTexture(gl.TEXTURE0 + UNIT_EXPOSED);
        gl.bindTexture(gl.TEXTURE_2D, exposedTexture);
        gl.uniform1ui(uniforms.dimension, dimension);
        gl.uniform1f(uniforms.cell_ratio, cellRatio);
        gl.uniform1ui(uniforms.clear_pass, clearPass);
        if (clearPass !== CLEAR_SOLID) {
            gl.enable(gl.BLEND);
            gl.blendEquation(gl.FUNC_ADD);
            if (clearPass === CLEAR_ABSORBING) {
                gl.blendFunc(gl.ONE, gl.ONE);
                gl.drawBuffers([gl.NONE, gl.COLOR_ATTACHMENT1]);
            } else {
                gl.blendFunc(gl.ONE, gl.SRC_ALPHA);
                gl.colorMask(true, true, true, false);
            }
            gl.depthMask(false);
        }
        if (clearPass === CLEAR_SOLID) {
            gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
            gl.enable(gl.CULL_FACE);
        }
        gl.cullFace(gl.BACK);
        gl.frontFace(gl.CW);
        let reversed = -1;
        let detailStart = 0;
        let record = chunks >>> 2;
        for (let index = 0; index < count; index += 1) {
            gl.uniformMatrix4fv(transformUniform, false, floats, record, MATRIX_WORDS);
            gl.uniform4ui(litUniform, words[record + CHUNK_LIT_WORD], words[record + CHUNK_LIT_WORD + 1], 0, 0);
            const flipped = floats[record + MATRIX_WORDS + 2];
            const detail = words[record + MATRIX_WORDS + 3];
            if (flipped !== reversed || detail !== detailStart || detail !== 0) {
                gl.uniform4f(reversedUniform, flipped, detail, words[record + MATRIX_WORDS] / VERTICES_PER_FACE, 0);
                reversed = flipped;
                detailStart = detail;
            }
            gl.drawArrays(gl.TRIANGLES, words[record + MATRIX_WORDS], words[record + MATRIX_WORDS + 1]);
            record += CHUNK_RECORD_WORDS;
        }
        gl.disable(gl.CULL_FACE);
        if (clearPass !== CLEAR_SOLID) {
            gl.disable(gl.BLEND);
            gl.colorMask(true, true, true, true);
            gl.depthMask(true);
        }
        gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.NONE]);
    };

    const web_gl_compose = () => {
        gl.bindFramebuffer(gl.FRAMEBUFFER, overlayFramebuffer);
        gl.disable(gl.DEPTH_TEST);
        gl.colorMask(true, true, true, false);
        gl.enable(gl.BLEND);
        gl.blendEquation(gl.FUNC_ADD);
        gl.blendFunc(gl.ZERO, gl.SRC_COLOR);
        gl.useProgram(programs[PROGRAM_VEIL].made);
        gl.drawArrays(gl.TRIANGLES, 0, FULLSCREEN_VERTICES);
        gl.blendFunc(gl.ONE, gl.SRC_ALPHA);
        gl.useProgram(programs[PROGRAM_FOG].made);
        gl.drawArrays(gl.TRIANGLES, 0, FULLSCREEN_VERTICES);
        gl.disable(gl.BLEND);
        gl.colorMask(true, true, true, true);
        gl.enable(gl.DEPTH_TEST);
        gl.bindFramebuffer(gl.FRAMEBUFFER, surfaceFramebuffer);
    };

    const web_gl_highlight = (corners) => {
        refreshViews();
        const highlight = programs[PROGRAM_HIGHLIGHT];
        gl.useProgram(highlight.made);
        gl.depthMask(false);
        gl.uniform4fv(highlight.uniforms.corners, floats, corners >>> 2, CUBE_CORNER_WORDS);
        gl.drawArrays(gl.LINES, 0, CUBE_EDGE_VERTICES);
        gl.depthMask(true);
    };

    const web_gl_marker = (record, count) => {
        refreshViews();
        const marker = programs[PROGRAM_MARKER];
        const at = record >>> 2;
        const low = at + MARKER_LOW_WORD;
        const high = at + MARKER_HIGH_WORD;
        gl.useProgram(marker.made);
        gl.uniformMatrix4fv(marker.uniforms.model, false, floats, at, MATRIX_WORDS);
        gl.uniform3f(marker.uniforms.low_corner, floats[low], floats[low + 1], floats[low + 2]);
        gl.uniform1ui(marker.uniforms.marker_look, words[at + MARKER_LOOK_WORD]);
        gl.uniform3f(marker.uniforms.high_corner, floats[high], floats[high + 1], floats[high + 2]);
        gl.uniform1ui(marker.uniforms.marker_color, words[at + MARKER_COLOR_WORD]);
        gl.uniform2ui(marker.uniforms.marker_occlusion, words[at + MARKER_OCCLUSION_WORD], words[at + MARKER_OCCLUSION_WORD + 1]);
        gl.uniform1ui(marker.uniforms.marker_material, words[at + MARKER_MATERIAL_WORD]);
        gl.drawArrays(gl.TRIANGLES, 0, count);
    };

    const web_gl_scale = (scale) => {
        if (scale !== sceneScale) {
            sceneScale = scale;
            makeTargets(targetWidth, targetHeight);
        }
    };

    const drawGlare = () => {
        const glare = programs[PROGRAM_GLARE];
        gl.useProgram(glare.made);
        gl.viewport(0, 0, glareWidth, glareHeight);
        gl.uniform1i(glare.uniforms.glare_cell, glareCell);
        gl.activeTexture(gl.TEXTURE0 + UNIT_GLARE_INPUT);
        GLARE_INPUTS.forEach((input, stage) => {
            if (input === null) {
                gl.bindTexture(gl.TEXTURE_2D, sceneTexture);
            } else {
                gl.bindTexture(gl.TEXTURE_2D, glareTextures[input]);
            }
            gl.bindFramebuffer(gl.FRAMEBUFFER, glareFramebuffers[stage]);
            gl.uniform1i(glare.uniforms.glare_stage, stage);
            gl.drawArrays(gl.TRIANGLES, 0, FULLSCREEN_VERTICES);
        });
        gl.bindTexture(gl.TEXTURE_2D, null);
    };

    const compose = (settings) => {
        const at = settings >>> 2;
        gl.viewport(0, 0, targetWidth, targetHeight);
        gl.activeTexture(gl.TEXTURE0 + UNIT_GLARE_CORE);
        gl.bindTexture(gl.TEXTURE_2D, glareTextures[GLARE_CORE_DOWN]);
        gl.activeTexture(gl.TEXTURE0 + UNIT_GLARE_TAIL);
        gl.bindTexture(gl.TEXTURE_2D, glareTextures[GLARE_TAIL_DOWN]);
        gl.activeTexture(gl.TEXTURE0 + UNIT_IMAGE);
        gl.bindTexture(gl.TEXTURE_2D, sceneTexture);
        gl.activeTexture(gl.TEXTURE0 + UNIT_PREVIOUS);
        gl.bindTexture(gl.TEXTURE_2D, historyTextures[(historyAt + 1) % HISTORY_COUNT]);
        gl.activeTexture(gl.TEXTURE0 + UNIT_SHOWN);
        gl.bindTexture(gl.TEXTURE_2D, null);
        gl.bindFramebuffer(gl.FRAMEBUFFER, postFramebuffers[historyAt]);
        const post = programs[PROGRAM_POST];
        gl.useProgram(post.made);
        let kept = 0;
        if (historyKept) {
            kept = floats[at + POST_AFTERIMAGE_WORD];
        }
        gl.uniform1f(post.uniforms.afterimage, kept);
        gl.drawArrays(gl.TRIANGLES, 0, FULLSCREEN_VERTICES);
        historyAt = (historyAt + 1) % HISTORY_COUNT;
        historyKept = true;
    };

    const web_gl_finish = (widthOverHeight, aimed, hud, hudCount, settings) => {
        refreshViews();
        gl.disable(gl.DEPTH_TEST);
        gl.depthMask(false);
        gl.blendEquation(gl.FUNC_ADD);
        drawGlare();
        compose(settings);
        gl.bindFramebuffer(gl.FRAMEBUFFER, shownFramebuffer);
        gl.enable(gl.BLEND);
        gl.colorMask(true, true, true, false);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
        if (aimed === CROSSHAIR_SHOWN) {
            const crosshair = programs[PROGRAM_CROSSHAIR];
            gl.useProgram(crosshair.made);
            gl.uniform1f(crosshair.uniforms.width_over_height, widthOverHeight);
            gl.drawArrays(gl.TRIANGLES, 0, CROSSHAIR_VERTICES);
        }
        drawHudAndPresent(hud, hudCount);
    };

    const web_gl_hud_only = (hud, hudCount) => {
        refreshViews();
        gl.bindFramebuffer(gl.FRAMEBUFFER, shownFramebuffer);
        gl.viewport(0, 0, targetWidth, targetHeight);
        gl.disable(gl.DEPTH_TEST);
        gl.depthMask(false);
        gl.colorMask(true, true, true, true);
        gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 1]);
        gl.bindVertexArray(emptyVertices);
        gl.enable(gl.BLEND);
        gl.colorMask(true, true, true, false);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
        drawHudAndPresent(hud, hudCount);
    };

    const drawHudAndPresent = (hud, hudCount) => {
        if (hudCount > 0) {
            gl.useProgram(programs[PROGRAM_HUD].made);
            gl.bindVertexArray(hudVertices);
            gl.bindBuffer(gl.ARRAY_BUFFER, hudBuffer);
            gl.bufferData(gl.ARRAY_BUFFER, bytes, gl.DYNAMIC_DRAW, hud, hudCount * HUD_VERTEX_BYTES);
            gl.drawArrays(gl.TRIANGLES, 0, hudCount);
            gl.bindVertexArray(emptyVertices);
        }
        gl.disable(gl.BLEND);
        gl.colorMask(true, true, true, true);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.viewport(0, 0, canvas.width, canvas.height);
        gl.activeTexture(gl.TEXTURE0 + UNIT_SHOWN);
        gl.bindTexture(gl.TEXTURE_2D, shownTexture);
        gl.useProgram(programs[PROGRAM_PRESENT].made);
        gl.drawArrays(gl.TRIANGLES, 0, FULLSCREEN_VERTICES);
    };

    const web_gl_atlas = (pixels, width, height) => {
        refreshViews();
        gl.activeTexture(gl.TEXTURE0 + UNIT_ATLAS);
        if (atlasTexture === null) {
            atlasTexture = gl.createTexture();
            gl.bindTexture(gl.TEXTURE_2D, atlasTexture);
            gl.texStorage2D(gl.TEXTURE_2D, 1, gl.R8, width, height);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        }
        gl.bindTexture(gl.TEXTURE_2D, atlasTexture);
        gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, width, height, gl.RED, gl.UNSIGNED_BYTE, bytes, pixels);
    };

    const web_now = () => performance.now();
    const web_wall = () => Date.now();
    const web_status = (text) => showStatus(cString(text));
    const web_fail = (text) => showFailure(cString(text));
    const web_free_pointer = () => {
        if (document.pointerLockElement !== null) {
            document.exitPointerLock();
        }
    };

    const kept = new Set();

    const stored = (key, keyLength) => {
        const name = STORAGE_PREFIX + textAt(key, keyLength);
        try {
            const text = localStorage.getItem(name);
            if (text !== null) {
                kept.add(name);
            }
            return text;
        } catch (error) {
            return null;
        }
    };

    const web_store_size = (key, keyLength) => {
        const text = stored(key, keyLength);
        if (text === null) {
            return 0;
        } else {
            return text.length / BASE64_CHARACTERS * BASE64_BYTES - (text.length - text.replace(/=+$/, "").length);
        }
    };

    const web_store_read = (key, keyLength, into, capacity) => {
        const text = stored(key, keyLength);
        if (text === null) {
            return 0;
        } else {
            const binary = atob(text.slice(0, Math.ceil(capacity / BASE64_BYTES) * BASE64_CHARACTERS));
            const length = Math.min(binary.length, capacity);
            refreshViews();
            for (let index = 0; index < length; index += 1) {
                bytes[into + index] = binary.charCodeAt(index);
            }
            return length;
        }
    };

    const web_store_write = (key, keyLength, from, length) => {
        refreshViews();
        const parts = [];
        for (let start = 0; start < length; start += STORAGE_CHUNK) {
            parts.push(String.fromCharCode.apply(null, bytes.subarray(from + start, from + Math.min(length, start + STORAGE_CHUNK))));
        }
        const name = STORAGE_PREFIX + textAt(key, keyLength);
        try {
            if (kept.has(name) && localStorage.getItem(name) === null) {
                console.error("not saving " + name + ": it was cleared from the browser's storage while the game ran");
                return false;
            } else {
                localStorage.setItem(name, btoa(parts.join("")));
                kept.add(name);
                return true;
            }
        } catch (error) {
            console.error("could not save: " + error);
            return false;
        }
    };

    const web_store_names = (prefix, prefixLength, into, capacity) => {
        const wanted = STORAGE_PREFIX + textAt(prefix, prefixLength);
        const names = [];
        try {
            for (let index = 0; index < localStorage.length; index += 1) {
                const key = localStorage.key(index);
                if (key !== null && key.startsWith(wanted)) {
                    names.push(key.slice(wanted.length));
                }
            }
        } catch (error) {
            return 0;
        }
        const encoded = new TextEncoder().encode(names.join("\n"));
        refreshViews();
        bytes.set(encoded.subarray(0, Math.min(encoded.length, capacity)), into);
        return encoded.length;
    };

    const web_store_remove = (key, keyLength) => {
        const name = STORAGE_PREFIX + textAt(key, keyLength);
        kept.delete(name);
        try {
            localStorage.removeItem(name);
        } catch (error) {
            console.error("could not delete the save: " + error);
        }
    };

    const fd_write = (descriptor, vectors, vectorCount, written) => {
        refreshViews();
        let text = "";
        let total = 0;
        for (let index = 0; index < vectorCount; index += 1) {
            const vector = (vectors >>> 2) + index * CIOVEC_WORDS;
            text += textAt(words[vector], words[vector + 1]);
            total += words[vector + 1];
        }
        console.error(text);
        words[written >>> 2] = total;
        return WASI_ERRNO_SUCCESS;
    };
    const fd_close = (descriptor) => WASI_ERRNO_BADF;
    const fd_seek = (descriptor, offset, whence, position) => WASI_ERRNO_BADF;
    const fd_prestat_get = (descriptor, prestat) => WASI_ERRNO_BADF;
    const fd_prestat_dir_name = (descriptor, path, pathLength) => WASI_ERRNO_BADF;
    const proc_exit = (code) => {
        throw new Error("the game exited with code " + code);
    };
    const clock_time_get = (id, precision, time) => {
        const nanoseconds = BigInt(Math.round((performance.timeOrigin + performance.now()) * NANOSECONDS_PER_MILLISECOND));
        new DataView(memory.buffer).setBigUint64(time, nanoseconds, true);
        return WASI_ERRNO_SUCCESS;
    };

    const imports = {env: {web_now, web_wall, web_status, web_fail, web_free_pointer, web_store_size, web_store_read, web_store_write, web_store_remove, web_store_names, web_gl_program, web_gl_setup, web_gl_sign, web_gl_sign_layers, web_gl_materials, web_gl_scene, web_gl_grow_faces, web_gl_upload_faces, web_gl_resize_details, web_gl_upload_details, web_gl_begin, web_gl_voxels, web_gl_compose, web_gl_highlight, web_gl_marker, web_gl_finish, web_gl_hud_only, web_gl_atlas, web_gl_scale, web_gl_far_lamps, web_gl_far_lamp_draw, web_gl_land_map}, wasi_snapshot_preview1: {fd_write, fd_close, fd_seek, fd_prestat_get, fd_prestat_dir_name, proc_exit, clock_time_get}};
    const game = {gl, imports, makeTargets, exports: null, session: 0};
    game.start = (width, height, renderRadius, creative) => {
        game.session = game.exports.web_start(width, height, renderRadius, creative);
    };
    game.name = (text) => {
        refreshViews();
        const at = game.exports.web_name_buffer(game.session);
        for (let index = 0; index < text.length; index += 1) {
            bytes[at + index] = text.charCodeAt(index);
        }
        return text.length;
    };
    game.attach = (instance) => {
        memory = instance.exports.memory;
        game.exports = instance.exports;
        game.exports._initialize();
    };
    return game;
};

const createGame = (canvas, showStatus, showFailure, contextOptions) => {
    const gl = canvas.getContext("webgl2", contextOptions);
    if (gl === null) {
        showFailure("Caapi needs WebGL 2, which this browser does not offer. Update it or try another browser.");
        return null;
    } else {
        canvas.addEventListener("webglcontextlost", () => showFailure("The graphics stopped. Reload the page to continue."));
        if (gl.getExtension("EXT_color_buffer_float") === null) {
            console.error("no EXT_color_buffer_float");
            showFailure("Your graphics hardware or browser is missing a feature that Caapi needs. Try another browser.");
        }
        return gameOn(canvas, gl, showStatus, showFailure);
    }
};

const resizeCanvas = (canvas) => {
    const scale = window.devicePixelRatio;
    const width = Math.max(1, Math.floor(canvas.clientWidth * scale));
    const height = Math.max(1, Math.floor(canvas.clientHeight * scale));
    const changed = canvas.width !== width || canvas.height !== height;
    canvas.width = width;
    canvas.height = height;
    return changed;
};

const renderRadiusFromAddress = () => {
    const asked = parseFloat(new URLSearchParams(location.search).get("radius"));
    if (asked > 0) {
        return Math.min(asked, MOST_RENDER_RADIUS);
    } else {
        return DEFAULT_RENDER_RADIUS;
    }
};

const creativeFromAddress = () => {
    if (new URLSearchParams(location.search).has("creative")) {
        return 1;
    } else {
        return 0;
    }
};

const wasmFromBase64 = (text) => {
    const binary = atob(text);
    const wasmBytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) {
        wasmBytes[index] = binary.charCodeAt(index);
    }
    return wasmBytes;
};

const failuresGoTo = (failure) => {
    const state = {failed: false};
    state.show = (text) => {
        state.failed = true;
        failure.textContent = text;
        failure.hidden = false;
    };
    window.addEventListener("error", () => state.show(GAME_STOPPED));
    window.addEventListener("unhandledrejection", () => state.show(GAME_STOPPED));
    return state;
};
