#version 450

#include "target.h"
#include "common.h"
#include "draw.h"
#include "face.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"
#include "detail.h"
#include "air.h"

const uint VERTICES_PER_FACE = 6u;
const uint WINDOWS_PER_SIDE = 16u;
const uint FIRST_SOLID_MATERIAL = 1u;
const uint BITS_PER_WORD = 32u;
const uint BITS_PER_VECTOR = 128u;
const float TURNED_GLOW = 2.0;
const float LEVEL_GLOW = 4.0;
const float SIGN_GLOW = 8.0;
const float FADE_STARTS = 0.75;
const uint FIT_SQUARE = 1u;
const uint CLEAR_SOLID = 0u;
const float SOLID_OVERLAP = 0.001;
const float WATER_DROP = 0.12;

STAGE_LINK(0) out vec3 texcoords;
STAGE_LINK(1) flat out float glowing;
STAGE_LINK(2) flat out vec4 sight_seed;
STAGE_LINK(3) out vec2 face_uv;
STAGE_LINK(4) flat out vec3 grain_tile;
STAGE_LINK(5) out vec4 recolor;
STAGE_LINK(6) centroid out vec4 world_point;
STAGE_LINK(7) flat out float clearing;
STAGE_LINK(8) flat out uint exposed;
STAGE_LINK(9) flat out uint water;
STAGE_LINK(10) flat out vec4 face_normal;
STAGE_LINK(11) flat out float water_side;
STAGE_LINK(12) centroid out vec3 light;
STAGE_LINK(13) flat out vec4 across_face;
STAGE_LINK(14) flat out vec4 along_face;

#if defined(GL_ES)
    const uint FACE_ROW_SHIFT = 12u;
    const uint FACE_COLUMN_MASK = 4095u;

    uniform usampler2D face_texture;
    uniform usampler2D exposed_texture;
    uniform DrawTransform current_draw;

    Face load_face(uint index) {
        ivec2 at = ivec2(index & FACE_COLUMN_MASK, index >> FACE_ROW_SHIFT);
        uvec4 words = texelFetch(face_texture, at, 0);
        uvec4 lit = texelFetch(exposed_texture, at, 0);
        return Face(words.x, words.y, lit.x, lit.y);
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

uvec2 face_corner(uint vertex_index, bool is_reversed) {
    uint step_index = vertex_index;
    if (vertex_index >= 3u) {
        step_index = (vertex_index - 1u) % 4u;
    }
    uvec2 corner = uvec2(step_index >> 1u, ((step_index + 1u) >> 1u) & 1u);
    if (is_reversed) {
        corner = corner.yx;
    }
    return corner;
}

float distance_from_eye(vec4 point) {
    return acosh(max(-minkowski(point, eye) / sqrt(-minkowski(point, point) * -minkowski(eye, eye)), 1.0));
}

float faded(float apart, float farthest) {
    return 1.0 - smoothstep(FADE_STARTS * farthest, farthest, apart);
}

vec3 cube_at(vec3 grid) {
    if (cell_ratio != 1.0) {
        return (1.0 - pow(vec3(cell_ratio), grid)) / (1.0 - pow(cell_ratio, float(dimension)));
    } else {
        return grid / float(dimension);
    }
}

vec4 direction_at(vec4 at, vec4 column) {
    vec4 along = column + at * minkowski(at, column);
    return along / sqrt(max(minkowski(along, along), LEAST_LEAD));
}

vec3 cube_of(uvec3 grid) {
    return cube_at(vec3(grid));
}

vec4 on_hyperboloid(vec4 point) {
    return point / sqrt(max(-minkowski(point, point), LEAST_LEAD));
}

float over_water(vec4 at, vec4 wet, bool on_surface) {
    uint sea = sea_beside(wet);
    if (sea < LAND_PLANES) {
        return over_sea(sea, at) / SEA_CELL;
    } else if (on_surface) {
        return WATER_DROP;
    } else {
        return WATER_DROP - 1.0;
    }
}

float edge_length(vec3 middle, vec3 edge) {
    float along = dot(middle, edge);
    return sqrt(dot(edge, edge) + along * along / (1.0 - dot(middle, middle)));
}

vec2 subpixels_on(uvec3 low, uvec3 across, uvec3 along, uint size) {
    float most = subpixels * float(size);
    if (subpixel_fit != FIT_SQUARE || subpixels == 0.0) {
        return vec2(most);
    } else {
        vec3 near = cube_scale * cube_of(low);
        vec3 far = cube_scale * cube_of(low + across + along);
        vec3 middle = 0.5 * (near + far);
        vec3 span = far - near;
        vec2 lengths = vec2(edge_length(middle, span * vec3(across)), edge_length(middle, span * vec3(along)));
        return max(round(most * lengths / max(lengths.x, lengths.y)), vec2(1.0));
    }
}

bool is_unseen(uint material) {
    return ((unseen_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) != 0u;
}

bool is_in_other_pass(uint material) {
    uint clear_word = word_of(clear_materials[material / BITS_PER_VECTOR], (material % BITS_PER_VECTOR) / BITS_PER_WORD);
    return (((clear_word >> (material % BITS_PER_WORD)) & 1u) != 0u) != (clear_pass != CLEAR_SOLID);
}

float turned_glow(uint lit) {
    uint plane = lit & LIT_NONE;
    if (plane == LIT_NONE) {
        return 0.0;
    } else {
        float up_across = abs(minkowski(lit_normals[plane], across_face));
        float up_along = abs(minkowski(lit_normals[plane], along_face));
        float up_out = abs(minkowski(lit_normals[plane], face_normal));
        if (up_out > up_across && up_out > up_along) {
            return LEVEL_GLOW;
        } else if (up_across > up_along) {
            return TURNED_GLOW;
        } else {
            return 0.0;
        }
    }
}

void show_face(Face face, uint material, uint vertex_index) {
    DrawTransform draw = load_draw();
    uint code = face_code(face);
    uint axis = code & AXIS_MASK;
    uvec2 corner = face_corner(vertex_index % VERTICES_PER_FACE, ((code & REVERSED_BIT) != 0u) != (draw.reversed.x != 0.0));
    uvec3 grid = face_position(face);
    vec4 beyond = draw.transform * vec4(cube_of(grid + step_along(axis) * face_size(face)), 1.0);
    vec2 on_layer = vec2(corner);
    uint window = face_window(face);
    grain_tile = vec3(subpixels_on(grid, step_along((axis + 1u) % 3u) * face_size(face), step_along((axis + 2u) % 3u) * face_size(face), face_size(face)), float(window));
    if (is_lettered(face)) {
        on_layer = letters_at(window, corner, draw.reversed.x == 0.0);
    } else if (((framed_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u) == 0u) {
        on_layer = (vec2(corner) + vec2(window % WINDOWS_PER_SIDE, window / WINDOWS_PER_SIDE)) / float(WINDOWS_PER_SIDE);
    }
    texcoords = vec3(on_layer, float(material - FIRST_SOLID_MATERIAL));
    sight_seed = vec4(vec3(grid) + vec3(float(axis) * AXIS_SEED), sight);
    face_uv = vec2(corner);
    grid += (step_along((axis + 1u) % 3u) * corner.x + step_along((axis + 2u) % 3u) * corner.y) * face_size(face);
    vec3 reached = vec3(grid);
    if (clear_pass == CLEAR_SOLID) {
        reached += SOLID_OVERLAP * (vec3(step_along((axis + 1u) % 3u)) * (2.0 * float(corner.x) - 1.0) + vec3(step_along((axis + 2u) % 3u)) * (2.0 * float(corner.y) - 1.0));
    }
    vec3 within = cube_at(reached);
    vec4 placed = vec4(within, 1.0);
    recolor = vec4(0.0);
    if (detail_shown > 0.0 && draw.reversed.y > 0.5) {
        uint detail_face = uint(draw.reversed.y) - 1u + (vertex_index / VERTICES_PER_FACE - uint(draw.reversed.z));
        CornerDetail detail = load_corner_detail(detail_face, corner.x | corner.y << 1u);
        float apart = distance_from_eye(draw.transform * placed);
        placed += detail.normal * (faded(apart, shape_distance) * clamp(dot(shape_bands.xyz, detail.shapes), -shape_bands.w, shape_bands.w));
        recolor.rgb = detail.colors * patch_bands.xyz * faded(apart, patch_bands.w);
    }
    vec4 point = draw.transform * placed;
    world_point = point;
    vec4 plane = cross4(point, column_of(draw.transform, (axis + 1u) % 3u), column_of(draw.transform, (axis + 2u) % 3u));
    water = face_water(face);
    face_normal = vec4(plane.xyz, -plane.w) / sqrt(max(dot(plane.xyz, plane.xyz) - plane.w * plane.w, LEAST_LEAD));
    water_side = sign(dot(plane, beyond)) * sign(dot(plane, eye));
    if ((code & REVERSED_BIT) != 0u) {
        water_side = -water_side;
    }
    float outside = -sign(dot(plane, beyond));
    if ((code & REVERSED_BIT) != 0u) {
        outside = -outside;
    }
    vec4 at = on_hyperboloid(point);
    vec4 lit_normal = face_normal * outside;
    uint place = corner.x | corner.y << 1u;
    if (water != 0u) {
        vec3 middle = vec3(face_position(face)) + 0.5 * float(face_size(face)) * vec3(step_along((axis + 1u) % 3u) + step_along((axis + 2u) % 3u));
        vec3 half_step = 0.5 * float(face_size(face)) * vec3(step_along(axis));
        vec4 before = draw.transform * vec4(cube_at(middle - half_step), 1.0);
        vec4 after = draw.transform * vec4(cube_at(middle + half_step), 1.0);
        vec4 open = before;
        if ((code & REVERSED_BIT) != 0u) {
            open = after;
        }
        if (clear_pass == CLEAR_SOLID) {
            recolor.w = over_water(at, open, is_on_surface(face, place));
        } else {
            float slack = SEA_SLACK;
            if (is_coarse_face(face)) {
                slack = COARSE_SEA_SLACK;
            }
            uint sea = sea_plane(after, before, slack);
            if ((code & REVERSED_BIT) != 0u) {
                sea = sea_plane(before, after, slack);
            }
            if (sea < LAND_PLANES) {
                water_side = sign(sinh(land_bands[sea].z) - minkowski(land_normals[sea], eye));
                at = laid_on_sea(sea, at);
                point = at;
                world_point = at;
            } else if (is_on_surface(face, place)) {
                at = on_hyperboloid(draw.transform * vec4(cube_at(reached - WATER_DROP * face_rise(face)), 1.0));
                point = at;
                world_point = at;
            }
            lit_normal = sea_normal(at, lit_normal);
        }
    }
    across_face = direction_at(at, column_of(draw.transform, (axis + 1u) % 3u));
    along_face = direction_at(at, column_of(draw.transform, (axis + 2u) % 3u));
    vec3 day = day_on(draw.lit.xy, at, lit_normal);
    if (water != 0u) {
        day *= exp(-clear_absorptions[water - 1u].rgb * depth_under_sea(at));
    }
    exposed = 0u;
    if (is_coarse_face(face)) {
        exposed = face.exposed;
        light = day + dark_light();
    } else {
        light = day * face_sky(face, place) + face_glow(face, place) + dark_light();
        light *= pow(1.0 - CORNER_SHADE * float(face_closed(face, place)), corner_power);
    }
    glowing = float((glowing_materials[material / BITS_PER_WORD] >> (material % BITS_PER_WORD)) & 1u);
    glowing += turned_glow(draw.lit.x);
    if (is_lettered(face)) {
        glowing += SIGN_GLOW * float(face_sign(face));
    } else {
        glowing += SIGN_GLOW * float(FINISHES_FROM + face_sign(face));
    }
    clearing = float(clear_pass);
    place_clip(projection * warped(flattened(camera_inverse * point)));
}

void main() {
    uint vertex_index = uint(VERTEX_INDEX);
    Face face = load_face(vertex_index / VERTICES_PER_FACE);
    uint material = face_material(face);
    if (is_in_other_pass(material) || is_unseen(material)) {
        place_clip(UNSEEN_CLIP);
    } else {
        show_face(face, material, vertex_index);
    }
}
