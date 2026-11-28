#version 450

#include "target.h"
#include "common.h"
#include "draw.h"
#include "face.h"
#include "clip.h"
#include "warp.h"

const uint VERTICES_PER_FACE = 6u;
const uint FIRST_SOLID_MATERIAL = 1u;
const uint BITS_PER_WORD = 32u;
const uint BITS_PER_VECTOR = 128u;
const float LEVEL_FACE = 0.85;
const float SCREEN_UP_SHARE = 0.05;
const uint WINDOWS_PER_SIDE = 16u;
const float SHADE_FACING_SUN = 1.0;
const float SHADE_AWAY = 0.5;
const float AXIS_SEED = 0.37;
const float PI = 3.14159265;
const int SHAPE_BANDS = 4;
const int COARSE_BANDS = 2;
const float SHAPE_AMPLITUDE = 0.035;
const float SHAPE_RATE = 0.35;
const float BAND_PHASE = 1.7;
const float FLATTEST = 0.85;

STAGE_LINK(0) out vec3 texcoords;
STAGE_LINK(1) out float brightness;
STAGE_LINK(2) flat out float glowing;
STAGE_LINK(3) flat out vec3 tint;
STAGE_LINK(4) flat out vec4 sight_seed;
STAGE_LINK(5) out vec2 face_uv;
STAGE_LINK(6) flat out float detail_gain;

#if defined(GL_ES)
    const uint FACE_ROW_SHIFT = 12u;
    const uint FACE_COLUMN_MASK = 4095u;

    uniform usampler2D face_texture;
    uniform DrawTransform current_draw;

    Face load_face(uint index) {
        uvec2 words = texelFetch(face_texture, ivec2(index & FACE_COLUMN_MASK, index >> FACE_ROW_SHIFT), 0).rg;
        return Face(words.x, words.y);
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

vec4 cross4(vec4 a, vec4 b, vec4 c) {
    return vec4(
        dot(a.yzw, cross(b.yzw, c.yzw)),
        -dot(a.xzw, cross(b.xzw, c.xzw)),
        dot(a.xyw, cross(b.xyw, c.xyw)),
        -dot(a.xyz, cross(b.xyz, c.xyz))
    );
}

float minkowski(vec4 a, vec4 b) {
    return dot(a.xyz, b.xyz) - a.w * b.w;
}

float facing_sun(vec4 point, vec4 along, vec4 across) {
    vec4 plane = cross4(point, along, across);
    if (dot(plane, eye) < 0.0) {
        plane = -plane;
    }
    float plane_norm = dot(plane.xyz, plane.xyz) - plane.w * plane.w;
    float point_norm = -minkowski(point, point);
    float toward = -minkowski(sun, point);
    if (plane_norm <= 0.0 || point_norm <= 0.0 || toward <= 0.0) {
        return 0.0;
    }
    return clamp(dot(plane, sun) * sqrt(point_norm / plane_norm) / toward, -1.0, 1.0);
}

vec3 band_field(vec3 cube, float frequency) {
    vec3 along = sin(frequency * cube);
    vec3 across = cos(frequency * cube);
    return vec3(along.x * across.y * across.z, across.x * along.y * across.z, across.x * across.y * along.z);
}

float band_gain(int band) {
    if (band < COARSE_BANDS) {
        return max(shape_coarse, 0.0);
    } else {
        return max(shape_fine, 0.0);
    }
}

vec3 shape_offset(vec3 cube) {
    vec3 offset = vec3(0.0);
    for (int band = 0; band < SHAPE_BANDS; band++) {
        float frequency = PI * exp2(float(band + 1));
        float swing = sin(warp_seconds * SHAPE_RATE * float(band + 1) + float(band) * BAND_PHASE);
        offset += band_gain(band) * SHAPE_AMPLITUDE * exp2(-float(band)) * swing * band_field(cube, frequency);
    }
    return offset;
}

vec4 flattened(vec4 seen) {
    float flat_share = min(max(-min(shape_fine, shape_coarse), 0.0), 1.0) * FLATTEST;
    vec3 up = vec3(up_x, up_y, up_z);
    vec3 klein = seen.xyz / seen.w;
    return vec4((klein - up * (dot(klein, up) * flat_share)) * seen.w, seen.w);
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
    uvec3 first_step = uvec3(0u);
    uvec3 second_step = uvec3(0u);
    first_step[(axis + 1u) % 3u] = 1u;
    second_step[(axis + 2u) % 3u] = 1u;
    vec3 origin = seen_at(draw, base);
    vec3 first = seen_at(draw, base + first_step) - origin;
    vec3 second = seen_at(draw, base + second_step) - origin;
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
    uint lettered_word = lettered_materials[material / BITS_PER_VECTOR][(material % BITS_PER_VECTOR) / BITS_PER_WORD];
    if (((lettered_word >> (material % BITS_PER_WORD)) & 1u) != 0u) {
        on_layer = lettering_corner(draw, grid, axis, corner);
    } else if (((framed_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) == 0u) {
        uint window = face_window(face);
        on_layer = (on_layer + vec2(window % WINDOWS_PER_SIDE, window / WINDOWS_PER_SIDE)) / float(WINDOWS_PER_SIDE);
    }
    texcoords = vec3(on_layer, float(material - FIRST_SOLID_MATERIAL));
    tint = material_tints[material].rgb;
    sight_seed = vec4(vec3(grid) + vec3(float(axis) * AXIS_SEED), sight);
    face_uv = vec2(corner);
    detail_gain = max(shape_fine, -1.0);
    grid[(axis + 1u) % 3u] += corner.x;
    grid[(axis + 2u) % 3u] += corner.y;
    vec3 cube = cube_of(grid);
    float occlusion = face_occlusion(face, corner);
    cube += shape_offset(cube);
    vec4 point = draw.transform * vec4(cube, 1.0);
    float shade = mix(SHADE_AWAY, SHADE_FACING_SUN, 0.5 + 0.5 * facing_sun(point, draw.transform[(axis + 1u) % 3u], draw.transform[(axis + 2u) % 3u]));
    brightness = occlusion * shade;
    glowing = float((glowing_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u);
    if (((unseen_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) != 0u) {
        place_clip(UNSEEN_CLIP);
    } else {
        place_clip(projection * warped(flattened(camera_inverse * point)));
    }
}
