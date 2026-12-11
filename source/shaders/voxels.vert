#version 450

#include "target.h"
#include "common.h"
#include "draw.h"
#include "face.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"
#include "detail.h"

const uint VERTICES_PER_FACE = 6u;
const uint WINDOWS_PER_SIDE = 16u;
const uint FIRST_SOLID_MATERIAL = 1u;
const uint BITS_PER_WORD = 32u;
const uint BITS_PER_VECTOR = 128u;
const float LEVEL_FACE = 0.85;
const float SCREEN_UP_SHARE = 0.05;
const float AXIS_SEED = 0.37;
const float FADE_STARTS = 0.75;

STAGE_LINK(0) out vec3 texcoords;
STAGE_LINK(1) out float brightness;
STAGE_LINK(2) flat out float glowing;
STAGE_LINK(3) flat out vec4 sight_seed;
STAGE_LINK(4) out vec2 face_uv;
STAGE_LINK(5) out vec2 grain_uv;
STAGE_LINK(6) out vec3 recolor;
STAGE_LINK(7) out vec4 world_point;
STAGE_LINK(8) flat out float clearing;
STAGE_LINK(9) flat out vec3 lamp_reflected;
STAGE_LINK(10) flat out uint exposed;

#if defined(GL_ES)
    const uint FACE_ROW_SHIFT = 12u;
    const uint FACE_COLUMN_MASK = 4095u;

    uniform usampler2D face_texture;
    uniform DrawTransform current_draw;

    Face load_face(uint index) {
        uvec4 words = texelFetch(face_texture, ivec2(index & FACE_COLUMN_MASK, index >> FACE_ROW_SHIFT), 0);
        return Face(words.x, words.y, words.z, words.w);
    }

    DrawTransform load_draw() {
        return current_draw;
    }
#else
    BOUND(1, 0) readonly restrict buffer Faces {
        Face faces[];
    };

    BOUND(1, 2) readonly restrict buffer Transforms {
        DrawTransform draws[];
    };

    Face load_face(uint index) {
        return faces[index];
    }

    DrawTransform load_draw() {
        return draws[gl_InstanceIndex];
    }
#endif

PUSH_BEGIN
    PUSHED uint dimension;
    PUSHED float cell_ratio;
    PUSHED uint glowing_materials[8];
    PUSHED uint unseen_materials[8];
    PUSHED uint framed_materials[8];
    PUSHED uint clear_pass;
PUSH_END

const vec4 UNSEEN_CLIP = vec4(2.0, 2.0, 2.0, 1.0);

uvec2 face_corner(uint vertex_index, bool is_reversed, bool is_flipped) {
    uint step_index = vertex_index;
    if (vertex_index >= 3u) {
        step_index = (vertex_index - 1u) % 4u;
    }
    uvec2 corner = uvec2(step_index >> 1u, ((step_index + 1u) >> 1u) & 1u);
    if (is_reversed != is_flipped) {
        corner = corner.yx;
    }
    if (is_flipped) {
        corner.y = 1u - corner.y;
    }
    return corner;
}

vec4 plane_square_to(vec4 point, vec4 tangent) {
    vec4 square = tangent - point * (minkowski(tangent, point) / minkowski(point, point));
    return vec4(square.xyz, -square.w);
}

float distance_from_eye(vec4 point) {
    return acosh(max(-minkowski(point, eye) / sqrt(-minkowski(point, point) * -minkowski(eye, eye)), 1.0));
}

float faded(float apart, float farthest) {
    return 1.0 - smoothstep(FADE_STARTS * farthest, farthest, apart);
}

vec3 cube_of(uvec3 grid) {
    if (cell_ratio != 1.0) {
        return (1.0 - pow(vec3(cell_ratio), vec3(grid))) / (1.0 - pow(cell_ratio, float(dimension)));
    }
    return vec3(grid) / float(dimension);
}

vec3 seen_at(DrawTransform draw, uvec3 grid) {
    vec4 seen = camera_inverse * (draw.transform * vec4(cube_of(grid), 1.0));
    return seen.xyz / seen.w;
}

vec3 within_face(vec3 direction, vec3 normal) {
    return direction - normal * dot(direction, normal);
}

vec2 lettering_corner(DrawTransform draw, uvec3 base, uint axis, uvec2 corner) {
    vec3 origin = seen_at(draw, base);
    vec3 first = seen_at(draw, base + step_along((axis + 1u) % 3u)) - origin;
    vec3 second = seen_at(draw, base + step_along((axis + 2u) % 3u)) - origin;
    vec3 middle = origin + 0.5 * (first + second);
    vec3 normal = normalize(cross(first, second));
    if (dot(normal, middle) > 0.0) {
        normal = -normal;
    }
    vec3 up = vec3(up_x, up_y, up_z);
    vec3 tall = within_face(up, normal);
    if (abs(dot(up, normal)) > LEVEL_FACE) {
        tall = within_face(middle, normal) + SCREEN_UP_SHARE * length(middle) * within_face(vec3(0.0, 1.0, 0.0), normal);
    }
    vec3 right = cross(tall, normal);
    vec2 at = vec2(corner);
    if (abs(dot(normalize(first), right)) >= abs(dot(normalize(second), right))) {
        if (dot(first, right) < 0.0) {
            at.x = 1.0 - at.x;
        }
        if (dot(second, tall) > 0.0) {
            at.y = 1.0 - at.y;
        }
        return at;
    }
    vec2 turned = at.yx;
    if (dot(second, right) < 0.0) {
        turned.x = 1.0 - turned.x;
    }
    if (dot(first, tall) > 0.0) {
        turned.y = 1.0 - turned.y;
    }
    return turned;
}

void main() {
    uint vertex_index = uint(VERTEX_INDEX);
    Face face = load_face(vertex_index / VERTICES_PER_FACE);
    DrawTransform draw = load_draw();
    uint code = face_code(face);
    uint axis = code & AXIS_MASK;
    uvec2 corner = face_corner(vertex_index % VERTICES_PER_FACE, ((code & REVERSED_BIT) != 0u) != (draw.reversed.x != 0.0), (code & FLIPPED_BIT) != 0u);
    uint material = face_material(face);
    uvec3 grid = face_position(face);
    vec2 on_layer = vec2(corner);
    uint window = face_window(face);
    grain_uv = (vec2(corner) + vec2(window % WINDOWS_PER_SIDE, window / WINDOWS_PER_SIDE)) / float(WINDOWS_PER_SIDE);
    uint lettered_word = word_of(lettered_materials[material / BITS_PER_VECTOR], (material % BITS_PER_VECTOR) / BITS_PER_WORD);
    if (((lettered_word >> (material % BITS_PER_WORD)) & 1u) != 0u) {
        on_layer = lettering_corner(draw, grid, axis, corner);
    } else if (((framed_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) == 0u) {
        on_layer = grain_uv;
    }
    texcoords = vec3(on_layer, float(material - FIRST_SOLID_MATERIAL));
    sight_seed = vec4(vec3(grid) + vec3(float(axis) * AXIS_SEED), sight);
    face_uv = vec2(corner);
    grid += (step_along((axis + 1u) % 3u) * corner.x + step_along((axis + 2u) % 3u) * corner.y) * face_size(face);
    vec4 placed = vec4(cube_of(grid), 1.0);
    vec4 shaped_normal = vec4(0.0);
    float smoothness = 0.0;
    recolor = vec3(0.0);
    if (detail_shown > 0.0 && draw.reversed.y > 0.5) {
        uint detail_face = uint(draw.reversed.y) - 1u + (vertex_index / VERTICES_PER_FACE - uint(draw.reversed.z));
        CornerDetail detail = load_corner_detail(detail_face, corner.x | corner.y << 1u);
        float apart = distance_from_eye(draw.transform * placed);
        float shaped = faded(apart, shape_distance);
        placed += detail.normal * (shaped * clamp(dot(shape_bands.xyz, detail.shapes), -shape_bands.w, shape_bands.w));
        recolor = detail.colors * patch_bands.xyz * faded(apart, patch_bands.w);
        if (dot(detail.normal, detail.normal) > 0.0) {
            shaped_normal = detail.normal;
            smoothness = shaped * clamp(-shape_bands.x, 0.0, 1.0);
        }
    }
    vec4 point = draw.transform * placed;
    world_point = point;
    float occlusion = mix(pow(face_occlusion(face, corner), corner_power), 1.0, smoothness);
    float shade = shade_facing(point, cross4(point, column_of(draw.transform, (axis + 1u) % 3u), column_of(draw.transform, (axis + 2u) % 3u)));
    if (smoothness > 0.0) {
        shade = mix(shade, shade_facing(point, plane_square_to(point, draw.transform * shaped_normal)), smoothness);
    }
    brightness = occlusion * shade;
    if (is_coarse_face(face)) {
        exposed = face.light;
        lamp_reflected = vec3(0.0);
    } else {
        exposed = 0u;
        lamp_reflected = face_reflected(face);
    }
    glowing = float((glowing_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u);
    clearing = float(clear_pass);
    uint clear_word = word_of(clear_materials[material / BITS_PER_VECTOR], (material % BITS_PER_VECTOR) / BITS_PER_WORD);
    bool other_pass = (((clear_word >> (material % BITS_PER_WORD)) & 1u) != 0u) != (clear_pass != 0u);
    if (other_pass || ((unseen_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) != 0u) {
        place_clip(UNSEEN_CLIP);
    } else {
        place_clip(projection * warped(flattened(camera_inverse * point)));
    }
}
