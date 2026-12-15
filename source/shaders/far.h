const float LEAST_RISING = 1e-6;
const float SLOPE_STEP = 1.0 / 16.0;
const uint WARP_COMPONENTS = 3u;
const uint AXIS_Y_MIX = 0x4B2E6A19u;
const uint AXIS_Z_MIX = 0x2D9C5F83u;
const uint SALT_MIX = 0x7A3D1C65u;
const int LATTICE_BIAS = 1073741824;
const uint FIRST_MIX = 0x61C8E2B7u;
const uint SECOND_MIX = 0x1F7A93D5u;
const uint VALUE_BITS = 24u;
const float VALUE_STEP = 1.0 / 16777216.0;
const float PI = 3.14159265358979;
const float LOGISTIC_SCALE = PI / sqrt(3.0);
const float FOOTPRINT_VARIANCE = 1.0 / 12.0;
const uint FACING_STEPS = 8u;
const uint SLOPE_SALT = 8192u;
const uint RELIEF_OCTAVES = 3u;
const float RELIEF_STEP = 0.25;
const uint MAZE_SALT = 16384u;
const uint MAZE_GAP_SALT = 32768u;
const uint MAZE_HALVES = 4u;
const uint GARDEN_SALT = 65536u;
const uint GARDEN_ODDS = 6u;
const uint GARDEN_KINDS = 9u;
const uint LEAST_GARDEN_LEVEL = 3u;
const uint MOST_GARDEN_LEVEL = 6u;
const uint GARDEN_TURNED = 2u;
const uint GARDEN_FLIPPED = 3u;
const uint GARDEN_BACK = 4u;
const uint GARDEN_PARITY = 5u;
const float HALVING_DISTANCE = log(2.0);
const uint GARDEN_SPONGE = 6u;
const uint GARDEN_PYRAMID = 7u;
const uint GARDEN_TERRACES = 8u;
const float HEDGE_CELLS = 2.0;
const float SPONGE_HALF = 13.5;
const float PYRAMID_HALF = 16.0;
const float TERRACE_HALF = 13.5;
const float SPONGE_COVER = 0.7023319615912208;
const float PYRAMID_COVER = 0.2373046875;
const uint GRAIN_OCTAVES = 7u;
const uint GRAIN_SALT = 131072u;
const float UNSEEN_SHARE = 1.0 / 510.0;
const float SATURATED_SHARE = 1.0 / 1024.0;
const float FOG_VISIBILITY_THRESHOLD = 1e-3;

float voxel_radius(float depth, vec2 slope) {
    return depth_scale / (depth + depth_scale) * sqrt(1.0 + dot(slope, slope));
}

float fog_kept(float apart) {
    return pow(FOG_VISIBILITY_THRESHOLD, pow(apart * fog_density, fog_sharpness));
}

bool is_far_shown(float radius, float hit_apart) {
    if (radius >= 1.0) {
        return true;
    }
    float apart = atanh(radius);
    return 1.0 - fog_kept(apart) > UNSEEN_SHARE || apart > hit_apart - far_relief;
}

vec3 air_through_haze(vec4 point, vec4 direction) {
    vec3 made = vec3(0.0);
    float first = AIR_NO_ENTRY;
    for (uint index = 0u; index < air_count; index++) {
        vec4 normal = air_normals[index];
        float over = minkowski(normal, point);
        float share = air_share(index, point, over);
        if (share > 0.0) {
            float rising = minkowski(normal, direction);
            float clearing = air_glows[index].w;
            float path = air_path(over, rising, air_bounds[index].x, air_bounds[index].y);
            float entry = air_entry(over, rising, air_bounds[index].x, air_bounds[index].y);
            made += share * air_glows[index].rgb * clearing * (1.0 - exp(-path / clearing)) * fog_kept(entry);
            first = min(first, entry);
        }
    }
    return made + (1.0 - fog_kept(first)) * air_haze.rgb;
}

vec3 sky_toward(vec2 slope) {
    vec3 toward = normalize(vec3(slope.x, SCREEN_Y(-slope.y), -1.0));
    return seen_color(air_through_haze(eye, motion_inverse(camera_inverse) * vec4(toward, 0.0)));
}

uint lattice_hash(ivec3 cell, uint salt) {
    uvec3 biased = uvec3(cell + LATTICE_BIAS);
    uint h = biased.x ^ (biased.y * AXIS_Y_MIX) ^ (biased.z * AXIS_Z_MIX) ^ (salt * SALT_MIX);
    h ^= h >> 15u;
    h *= FIRST_MIX;
    h ^= h >> 13u;
    h *= SECOND_MIX;
    h ^= h >> 16u;
    return h;
}

float lattice_value(ivec3 cell, uint salt) {
    return float(lattice_hash(cell, salt) >> (32u - VALUE_BITS)) * VALUE_STEP * 2.0 - 1.0;
}

uint lowest_bit(uint value) {
    uint made = 0u;
    while (made < 31u && ((value >> made) & 1u) == 0u) {
        made += 1u;
    }
    return made;
}

uint bits_set(uint value) {
    uint made = 0u;
    for (uint bit = 0u; bit < 32u; bit++) {
        made += (value >> bit) & 1u;
    }
    return made;
}

bool is_wall_at(uint face, uint along, uint boundary, uint row) {
    uint side = 1u << far_maze_levels;
    if (boundary == 0u || boundary == side) {
        return row != side / 2u;
    }
    uint level = lowest_bit(boundary);
    uint size = 2u << level;
    uvec2 block = uvec2(boundary >> (level + 1u), row / size);
    if (along == 1u) {
        block = block.yx;
    }
    uint half_index = 0u;
    if (row % size >= size / 2u) {
        half_index = 1u;
    }
    uint closed = lattice_hash(ivec3(block, face), MAZE_SALT + level) % MAZE_HALVES;
    if (closed == along * 2u + half_index) {
        return true;
    }
    uint gap = lattice_hash(ivec3(block, face), MAZE_GAP_SALT + level * MAZE_HALVES + along * 2u + half_index) % (size / 2u);
    return row % (size / 2u) != gap;
}

float garden_share(uint kind, uvec2 local, uint size, float cells) {
    if (kind > GARDEN_PARITY) {
        return 0.0;
    }
    uint last = size - 1u;
    uvec2 place = local;
    if (kind == GARDEN_TURNED) {
        place.y = last - local.y;
    } else if (kind == GARDEN_FLIPPED) {
        place.x = last - local.x;
    } else if (kind == GARDEN_BACK) {
        place = uvec2(last) - local;
    }
    uint coarse = 0u;
    while ((1u << coarse) < uint(ceil(cells)) && (2u << coarse) <= size) {
        coarse += 1u;
    }
    uint shared_bits = (place.x >> coarse) & (place.y >> coarse);
    if (kind == GARDEN_PARITY) {
        float odd = (1.0 - pow(0.5, float(coarse))) / 2.0;
        if (bits_set(shared_bits) % 2u == 1u) {
            return 1.0 - odd;
        }
        return odd;
    }
    if (shared_bits != 0u) {
        return 1.0;
    }
    return 1.0 - pow(0.75, float(coarse));
}

float strip_share(float within, float wall, float cells) {
    return clamp((wall - within) / cells + 0.5, 0.0, 1.0);
}

float hedge_share(vec3 toward, float footprint) {
    vec3 size = abs(toward);
    uint axis = 2u;
    if (size.x >= size.y && size.x >= size.z) {
        axis = 0u;
    } else if (size.y >= size.z) {
        axis = 1u;
    }
    vec3 turned = toward;
    if (axis == 1u) {
        turned = toward.yzx;
    } else if (axis == 2u) {
        turned = toward.zxy;
    }
    uint face = axis * 2u;
    if (turned.x < 0.0) {
        face += 1u;
    }
    float side = float(1u << far_maze_levels);
    vec2 at = (atan(turned.yz / abs(turned.x)) * 4.0 / PI + 1.0) / 2.0 * side;
    at = clamp(at, vec2(0.0), vec2(side - 0.001));
    uvec2 cell = uvec2(floor(at));
    vec2 within = at - floor(at);
    float cells = footprint * side / (PI / 2.0);
    uint level = MOST_GARDEN_LEVEL;
    while (level >= LEAST_GARDEN_LEVEL && level < far_maze_levels) {
        uint hash = lattice_hash(ivec3(cell >> level, face), GARDEN_SALT + level);
        if (hash % GARDEN_ODDS == 0u && float(1u << level) > cells) {
            return garden_share(1u + (hash / GARDEN_ODDS) % GARDEN_KINDS, cell & ((1u << level) - 1u), 1u << level, cells);
        }
        level -= 1u;
    }
    float closed = 1.0 - (side * side - 1.0) / (2.0 * side * (side - 1.0));
    vec2 covered = vec2(0.0);
    for (uint along = 0u; along < 2u; along++) {
        uint row = cell[1u - along];
        if (cells < 1.0) {
            if (is_wall_at(face, along, cell[along], row)) {
                covered[along] = strip_share(within[along], far_wall_share, cells);
            }
        } else {
            uint least = uint(ceil(log2(cells)));
            covered[along] = far_wall_share * closed * (1.0 - pow(0.5, float(least)));
            for (uint line = least; line < far_maze_levels; line++) {
                float spacing = float(2u << line);
                float nearest = floor((at[along] - float(1u << line)) / spacing + 0.5) * spacing + float(1u << line);
                float overlap = clamp(min(at[along] + cells / 2.0, nearest + far_wall_share) - max(at[along] - cells / 2.0, nearest), 0.0, far_wall_share);
                if (overlap > 0.0 && is_wall_at(face, along, uint(nearest), row)) {
                    covered[along] += overlap / cells;
                }
            }
        }
    }
    float posts = 0.0;
    if (cells < 1.0) {
        posts = strip_share(within.x, far_wall_share, cells) * strip_share(within.y, far_wall_share, cells);
    } else {
        posts = far_wall_share * far_wall_share * clamp(1.0 - covered.x / far_wall_share, 0.0, 1.0) * clamp(1.0 - covered.y / far_wall_share, 0.0, 1.0);
    }
    return clamp(1.0 - (1.0 - covered.x) * (1.0 - covered.y) * (1.0 - posts), 0.0, 1.0);
}

float value_noise(vec3 at, uint salt) {
    vec3 low = floor(at);
    ivec3 cell = ivec3(low);
    vec3 t = at - low;
    vec3 s = t * t * (3.0 - 2.0 * t);
    float sum = 0.0;
    for (int corner = 0; corner < 8; corner++) {
        ivec3 offset = ivec3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1);
        vec3 side = vec3(offset);
        vec3 weights = side * s + (1.0 - side) * (1.0 - s);
        sum += weights.x * weights.y * weights.z * lattice_value(cell + offset, salt);
    }
    return sum;
}

float kept_share(float frequency, float footprint) {
    return clamp(log2(1.0 / (frequency * footprint)), 0.0, 1.0);
}

float relief_at(vec3 toward, float footprint) {
    float made = 0.0;
    float amplitude = far_relief_amplitude;
    float frequency = far_relief_frequency;
    for (uint octave = 0u; octave < RELIEF_OCTAVES; octave++) {
        made += amplitude * kept_share(frequency, footprint) * value_noise(toward * frequency, SLOPE_SALT + octave);
        amplitude /= 2.0;
        frequency *= 2.0;
    }
    return made;
}

float relief_cosine(vec3 toward, float footprint) {
    vec3 helper = vec3(1.0, 0.0, 0.0);
    if (abs(toward.x) > 0.5) {
        helper = vec3(0.0, 1.0, 0.0);
    }
    vec3 first = normalize(cross(toward, helper));
    vec3 second = cross(toward, first);
    float nudge = RELIEF_STEP / far_relief_frequency;
    float across = (relief_at(normalize(toward + nudge * first), footprint) - relief_at(normalize(toward - nudge * first), footprint)) / (2.0 * nudge);
    float along = (relief_at(normalize(toward + nudge * second), footprint) - relief_at(normalize(toward - nudge * second), footprint)) / (2.0 * nudge);
    float spread = sqrt(far_cosh_radius * far_cosh_radius - 1.0);
    vec2 tilt = vec2(across, along) / spread;
    return 1.0 / sqrt(1.0 + dot(tilt, tilt));
}

vec3 far_air(float cosine) {
    float tilt = acos(clamp(cosine, -1.0, 1.0)) / PI * float(AIR_FACING_SAMPLES - 1u);
    uint below = min(uint(tilt), AIR_FACING_SAMPLES - 2u);
    uint first = AIR_SURFACE_LEVEL * AIR_FACING_SAMPLES + below;
    return mix(air_facing[first].rgb, air_facing[first + 1u].rgb, tilt - float(below)) * air_white.rgb;
}

float level_cosine(float normal, float view, float relief, float elevation) {
    float size = sqrt(max(normal * normal + view * view + 2.0 * normal * view * elevation, 0.0));
    return (normal * relief + view * elevation) / max(size, LEAST_RISING);
}

vec3 class_light(vec4 facing, float relief, float elevation) {
    return facing.z * far_air(level_cosine(facing.x, facing.y, relief, elevation)) + vec3(air_floor);
}

vec3 facing_spread(vec4 facing, float relief, float elevation) {
    float flat_mean = facing.x + facing.y * elevation;
    float mean = facing.x * relief + facing.y * elevation;
    vec3 slope = (far_air(min(mean + SLOPE_STEP, 1.0)) - far_air(max(mean - SLOPE_STEP, -1.0))) / (min(mean + SLOPE_STEP, 1.0) - max(mean - SLOPE_STEP, -1.0));
    return facing.z * facing.z * slope * slope * max(facing.w - flat_mean * flat_mean, 0.0);
}

float seen_hedge(float covered, float cosine) {
    float lean = sqrt(max(1.0 - cosine * cosine, 0.0)) / max(cosine, LEAST_RISING);
    return 1.0 - (1.0 - covered) * exp(-(2.0 / PI) * covered * far_wall_aspect * lean);
}

float stone_share(vec3 toward, float footprint) {
    vec3 size = abs(toward);
    uint axis = 2u;
    if (size.x >= size.y && size.x >= size.z) {
        axis = 0u;
    } else if (size.y >= size.z) {
        axis = 1u;
    }
    vec3 turned = toward;
    if (axis == 1u) {
        turned = toward.yzx;
    } else if (axis == 2u) {
        turned = toward.zxy;
    }
    uint face = axis * 2u;
    if (turned.x < 0.0) {
        face += 1u;
    }
    float side = float(1u << far_maze_levels);
    vec2 at = (atan(turned.yz / abs(turned.x)) * 4.0 / PI + 1.0) / 2.0 * side;
    at = clamp(at, vec2(0.0), vec2(side - 0.001));
    uvec2 cell = uvec2(floor(at));
    float cells = footprint * side / (PI / 2.0);
    float pitch = HEDGE_CELLS / far_wall_share;
    uint level = MOST_GARDEN_LEVEL;
    while (level >= LEAST_GARDEN_LEVEL && level < far_maze_levels) {
        uint hash = lattice_hash(ivec3(cell >> level, face), GARDEN_SALT + level);
        if (hash % GARDEN_ODDS == 0u && float(1u << level) > cells) {
            uint kind = 1u + (hash / GARDEN_ODDS) % GARDEN_KINDS;
            float garden = float(1u << level);
            vec2 local = vec2(cell & ((1u << level) - 1u)) + (at - floor(at));
            vec2 blocks = abs((local - garden / 2.0) * pitch);
            if (kind == GARDEN_TERRACES && max(blocks.x, blocks.y) < TERRACE_HALF) {
                return 1.0;
            } else if (kind == GARDEN_SPONGE && max(blocks.x, blocks.y) < SPONGE_HALF) {
                return SPONGE_COVER;
            } else if (kind == GARDEN_PYRAMID && max(blocks.x, blocks.y) < PYRAMID_HALF) {
                return PYRAMID_COVER;
            }
            return 0.0;
        }
        level -= 1u;
    }
    return 0.0;
}

float grain_at(vec3 toward, float footprint) {
    float cell_angle = far_cell / sqrt(far_cosh_radius * far_cosh_radius - 1.0);
    float first = max(floor(log2(max(footprint / cell_angle, 1.0))), 0.0);
    float made = 0.0;
    for (uint octave = 0u; octave < GRAIN_OCTAVES; octave++) {
        float level = first + float(octave);
        float frequency = exp2(-level) / cell_angle;
        made += kept_share(frequency, footprint) * sqrt(0.75) * exp2(-level) * value_noise(toward * frequency, GRAIN_SALT + uint(level));
    }
    return made / sqrt(far_noise_variance);
}

bool is_region_settled(vec3 warped, float reach, float decisive) {
    uint first = 0u;
    for (uint index = 1u; index < far_regions; index++) {
        if (dot(far_directions[index].xyz, warped) > dot(far_directions[first].xyz, warped)) {
            first = index;
        }
    }
    bool settled = true;
    for (uint index = 0u; index < far_regions; index++) {
        if (index != first) {
            vec3 apart = far_directions[first].xyz - far_directions[index].xyz;
            float gap = length(apart);
            if (dot(apart, warped) - gap * reach < gap * decisive) {
                settled = false;
            }
        }
    }
    return settled;
}

vec3 hedge_color(vec3 toward, float footprint, out vec3 spread) {
    float variance = footprint * footprint * FOOTPRINT_VARIANCE;
    float reach = 0.0;
    float amplitude = far_warp;
    float frequency = far_warp_frequency;
    for (uint octave = 0u; octave < far_octaves; octave++) {
        float kept = kept_share(frequency, footprint);
        float left = (1.0 - kept) * amplitude;
        variance += left * left * far_noise_variance;
        reach += kept * amplitude;
        amplitude *= far_warp_gain;
        frequency *= 2.0;
    }
    float decisive = log((1.0 - SATURATED_SHARE) / SATURATED_SHARE) / LOGISTIC_SCALE * sqrt(variance);
    vec3 warped = toward;
    amplitude = far_warp;
    frequency = far_warp_frequency;
    uint octave = 0u;
    while (octave < far_octaves && (octave % 2u == 1u || !is_region_settled(warped, sqrt(float(WARP_COMPONENTS)) * reach, decisive))) {
        float kept = kept_share(frequency, footprint);
        if (kept > 0.0) {
            for (uint component = 0u; component < WARP_COMPONENTS; component++) {
                warped[component] += amplitude * kept * value_noise(toward * frequency, octave * WARP_COMPONENTS + component);
            }
        }
        reach -= kept * amplitude;
        amplitude *= far_warp_gain;
        frequency *= 2.0;
        octave += 1u;
    }
    uint first = 0u;
    uint second = 0u;
    for (uint index = 1u; index < far_regions; index++) {
        float along = dot(far_directions[index].xyz, warped);
        if (along > dot(far_directions[first].xyz, warped)) {
            second = first;
            first = index;
        } else if (second == first || along > dot(far_directions[second].xyz, warped)) {
            second = index;
        }
    }
    float share = 1.0;
    if (second != first) {
        vec3 apart = far_directions[first].xyz - far_directions[second].xyz;
        float lead = dot(apart, warped);
        share = 1.0 / (1.0 + exp(-LOGISTIC_SCALE * lead / (length(apart) * sqrt(variance))));
    }
    spread = mix(far_spreads[second].rgb, far_spreads[first].rgb, share);
    return mix(far_colors[second].rgb, far_colors[first].rgb, share);
}

vec4 far_toward(vec2 slope, float farthest, out float hit_apart) {
    vec4 toward_camera = vec4(normalize(vec3(slope.x, SCREEN_Y(-slope.y), -1.0)), 0.0);
    vec4 start = far_from_world * eye;
    vec4 along = far_from_world * (motion_inverse(camera_inverse) * toward_camera);
    float rising = start.w + along.w;
    float discriminant = far_cosh_radius * far_cosh_radius - rising * (start.w - along.w);
    float grown = (far_cosh_radius + sqrt(max(discriminant, 0.0))) / max(rising, LEAST_RISING);
    float apart = log(max(grown, 1.0));
    hit_apart = apart;
    vec4 hit = cosh(apart) * start + sinh(apart) * along;
    vec3 direction = normalize(hit.xyz);
    float footprint = max(far_render_scale * max(length(dFdx(direction)), length(dFdy(direction))), LEAST_RISING);
    float seen = 0.0;
    vec3 lit = vec3(0.0);
    if (far_cosh_radius > 0.0 && discriminant >= 0.0 && rising > 0.0 && grown > 1.0 && is_far_shown(farthest, apart)) {
        float relief = relief_cosine(direction, footprint);
        float sinh_radius = sqrt(far_cosh_radius * far_cosh_radius - 1.0);
        float elevation = clamp((far_cosh_radius * cosh(apart) - start.w) / max(sinh_radius * sinh(apart), LEAST_RISING), 0.0, 1.0);
        float place = elevation * float(FACING_STEPS - 1u);
        uint below = min(uint(place), FACING_STEPS - 2u);
        float between = place - float(below);
        vec4 floor_facing = mix(far_floor_facings[below], far_floor_facings[below + 1u], between);
        vec4 hedge_facing = mix(far_hedge_facings[below], far_hedge_facings[below + 1u], between);
        vec3 floor_light = class_light(floor_facing, relief, elevation);
        vec3 hedge_light = class_light(hedge_facing, relief, elevation);
        vec3 floor_facing_spread = facing_spread(floor_facing, relief, elevation);
        vec3 hedge_facing_spread = facing_spread(hedge_facing, relief, elevation);
        float covered = hedge_share(direction, footprint);
        float shown = seen_hedge(covered, elevation);
        vec3 hedge_spread;
        vec3 hedge_base = hedge_color(direction, footprint, hedge_spread);
        vec3 hedge = hedge_base * hedge_light;
        vec3 ground = far_floor_color.rgb * floor_light;
        vec3 apart_classes = hedge - ground;
        vec3 variance = (1.0 - shown) * pow(far_floor_spread.rgb * floor_light, vec3(2.0)) + shown * pow(hedge_spread * hedge_light, vec3(2.0)) + shown * (1.0 - shown) * apart_classes * apart_classes + (1.0 - shown) * far_floor_color.rgb * far_floor_color.rgb * floor_facing_spread + shown * hedge_base * hedge_base * hedge_facing_spread;
        vec3 surface = mix(mix(ground, hedge, shown), far_stone_color.rgb * hedge_light, stone_share(direction, footprint)) + sqrt(variance) * grain_at(direction, footprint);
        lit = seen_color(max(surface, vec3(0.0)));
        seen = fog_kept(apart);
    }
    return vec4(lit, seen);
}

vec4 far_behind(vec2 slope, float farthest) {
    float hit_apart = 0.0;
    vec4 far = far_toward(slope, farthest, hit_apart);
    float shown_apart = 0.0;
    if (far.a > 0.0) {
        shown_apart = hit_apart;
    }
    return vec4(mix(sky_toward(slope), far.rgb, far.a), shown_apart);
}
