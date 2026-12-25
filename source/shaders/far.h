const float LEAST_RISING = 1e-6;
const float LEAST_OPEN = 1e-6;
const uint WARP_COMPONENTS = 3u;
const uint AXIS_Y_MIX = 0x4B2E6A19u;
const uint AXIS_Z_MIX = 0x2D9C5F83u;
const uint SALT_MIX = 0x7A3D1C65u;
const int LATTICE_BIAS = 1073741824;
const uint FIRST_MIX = 0x61C8E2B7u;
const uint SECOND_MIX = 0x1F7A93D5u;
const uint VALUE_BITS = 24u;
const float VALUE_STEP = 1.0 / 16777216.0;
const float LOGISTIC_SCALE = PI / sqrt(3.0);
const float FOOTPRINT_VARIANCE = 1.0 / 12.0;
const uint SLOPE_SALT = 8192u;
const uint RELIEF_OCTAVES = 3u;
const uint MAZE_SALT = 16384u;
const uint MAZE_GAP_SALT = 32768u;
const uint MAZE_HALVES = 4u;
const uint GARDEN_SALT = 65536u;
const uint GARDEN_ODDS = 6u;
const uint GARDEN_KINDS = 9u;
const uint LEAST_GARDEN_LEVEL = 3u;
const uint MOST_GARDEN_LEVEL = 6u;
const int FINE_LEVELS = int(MOST_GARDEN_LEVEL);
const float HEDGE_RISE = 2.0;
const uint GARDEN_TRIANGLE = 1u;
const uint GARDEN_TURNED = 2u;
const uint GARDEN_FLIPPED = 3u;
const uint GARDEN_BACK = 4u;
const uint GARDEN_PARITY = 5u;
const float HALVING_DISTANCE = log(2.0);
const uint GARDEN_SPONGE = 6u;
const uint GARDEN_PYRAMID = 7u;
const uint GARDEN_TERRACES = 8u;
const uint GARDEN_HTREE = 9u;
const float HTREE_BRANCHES = 0.75;
const float HEDGE_CELLS = 2.0;
const float SPONGE_HALF = 13.5;
const float PYRAMID_HALF = 16.0;
const float TERRACE_HALF = 13.5;
const float SPONGE_COVER = 0.7023319615912208;
const float PYRAMID_COVER = 0.2373046875;
const uint GRAIN_OCTAVES = 7u;
const uint GRAIN_SALT = 131072u;
const float SATURATED_SHARE = 1.0 / 1024.0;
const uint RELIEF_HIT_STEPS = 2u;

float voxel_radius(float depth, vec2 slope) {
    return depth_scale / (depth + depth_scale) * sqrt(1.0 + dot(slope, slope));
}

bool is_far_shown(float radius, float hit_apart) {
    if (radius >= 1.0) {
        return true;
    } else {
        return atanh(radius) > hit_apart - far_relief;
    }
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

bool is_inner_wall_at(uint face, uint along, uint boundary, uint row) {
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
    uint gap = lattice_hash(ivec3(block, face), MAZE_GAP_SALT + level * MAZE_HALVES + along * 2u + half_index) % (size / 2u);
    return closed == along * 2u + half_index || row % (size / 2u) != gap;
}

bool is_wall_at(uint face, uint along, uint boundary, uint row) {
    uint side = 1u << far_maze_levels;
    if (boundary == 0u || boundary == side) {
        return row != side / 2u;
    } else {
        return is_inner_wall_at(face, along, boundary, row);
    }
}

float htree_share(uint size) {
    return HTREE_BRANCHES * far_wall_share * (1.0 - 2.0 / float(size));
}

float triangle_share(uint kind, uvec2 local, uint size, float cells) {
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
    float odd = (1.0 - pow(0.5, float(coarse))) / 2.0;
    if (kind == GARDEN_PARITY && bits_set(shared_bits) % 2u == 1u) {
        return 1.0 - odd;
    } else if (kind == GARDEN_PARITY) {
        return odd;
    } else if (shared_bits != 0u) {
        return 1.0;
    } else {
        return 1.0 - pow(0.75, float(coarse));
    }
}

float garden_share(uint kind, uvec2 local, uint size, float cells) {
    if (kind == GARDEN_HTREE) {
        return htree_share(size);
    } else if (kind > GARDEN_PARITY) {
        return 0.0;
    } else {
        return triangle_share(kind, local, size, cells);
    }
}

float seen_hedge(float covered, float density, float cosine) {
    float lean = sqrt(max(1.0 - cosine * cosine, 0.0)) / max(cosine, LEAST_RISING);
    float pieces = -log(max(1.0 - density, LEAST_OPEN));
    return 1.0 - (1.0 - covered) * exp(-(2.0 / PI) * pieces * far_wall_aspect * lean);
}

uint face_axis(vec3 toward) {
    vec3 size = abs(toward);
    if (size.x >= size.y && size.x >= size.z) {
        return 0u;
    } else if (size.y >= size.z) {
        return 1u;
    } else {
        return 2u;
    }
}

vec3 face_turned(vec3 toward, uint axis) {
    if (axis == 1u) {
        return toward.yzx;
    } else if (axis == 2u) {
        return toward.zxy;
    } else {
        return toward;
    }
}

vec2 heading_on_face(vec3 turned, vec3 away) {
    vec2 made = (abs(turned.x) * away.yz - turned.yz * sign(turned.x) * away.x) / (vec2(turned.x * turned.x) + turned.yz * turned.yz);
    float size = length(made);
    if (size > LEAST_RISING) {
        return made / size;
    } else {
        return vec2(0.0);
    }
}

float drawn_cover(uint face, uint along, uint level, vec2 at, uvec2 cell, float cells, float shadow, float spacing) {
    float side = float(1u << far_maze_levels);
    float low = min(shadow, 0.0);
    float high = far_wall_share + max(shadow, 0.0);
    float aim = at[along] - 0.5 * (low + high);
    float boundary = 0.0;
    if (level == far_maze_levels) {
        if (aim > side / 2.0) {
            boundary = side;
            low -= far_wall_share;
            high -= far_wall_share;
        }
    } else {
        float first = float(1u << level);
        boundary = clamp(floor((aim - first) / spacing + 0.5) * spacing + first, first, side - first);
    }
    float overlap = clamp(min(boundary + high, at[along] + cells / 2.0) - max(boundary + low, at[along] - cells / 2.0), 0.0, cells) / cells;
    if (overlap > 0.0 && is_wall_at(face, along, uint(boundary), cell[1u - along])) {
        return overlap;
    } else {
        return 0.0;
    }
}

float wall_cover(uint face, uint along, uint level, vec2 at, uvec2 cell, float cells, float octave, float shadow, out float mean_cover, out float bare_cover) {
    float side = float(1u << far_maze_levels);
    float spacing = side;
    float closed = 1.0;
    if (level < far_maze_levels) {
        spacing = float(2u << level);
        closed = 1.0 - (1.0 - 1.0 / float(MAZE_HALVES)) / float(1u << level);
    }
    float width = far_wall_share + abs(shadow);
    mean_cover = closed * min(width / spacing, 1.0);
    bare_cover = closed * min(far_wall_share / spacing, 1.0);
    float detail = clamp(float(level + 1u) - octave, 0.0, 1.0);
    if (!(detail > 0.0) || width >= spacing) {
        return mean_cover;
    } else {
        return mix(mean_cover, drawn_cover(face, along, level, at, cell, cells, shadow, spacing), detail);
    }
}

float feature_share(uint kind, vec2 local, float size, float cells) {
    float half_side = 0.0;
    float cover = 0.0;
    if (kind == GARDEN_SPONGE) {
        half_side = SPONGE_HALF;
        cover = SPONGE_COVER;
    } else if (kind == GARDEN_PYRAMID) {
        half_side = PYRAMID_HALF;
        cover = PYRAMID_COVER;
    } else if (kind == GARDEN_TERRACES) {
        half_side = TERRACE_HALF;
        cover = 1.0;
    }
    float pitch = HEDGE_CELLS / far_wall_share;
    vec2 blocks = (local - size / 2.0) * pitch;
    float window = max(cells * pitch, LEAST_RISING);
    vec2 overlap = clamp(min(vec2(half_side), blocks + window / 2.0) - max(vec2(-half_side), blocks - window / 2.0), vec2(0.0), vec2(window)) / window;
    return cover * overlap.x * overlap.y;
}

float garden_mean_open(uint level, float elevation) {
    uint size = 1u << level;
    float triangle = garden_share(GARDEN_TRIANGLE, uvec2(0u), size, float(size));
    float parity = garden_share(GARDEN_PARITY, uvec2(0u), size, float(size));
    float htree = htree_share(size);
    float hidden = float(GARDEN_PARITY - GARDEN_TRIANGLE) * seen_hedge(triangle, triangle, elevation) + seen_hedge(parity, parity, elevation) + seen_hedge(htree, htree, elevation);
    return 1.0 - hidden / float(GARDEN_KINDS);
}

float garden_mean_stone(uint level) {
    float size = float(1u << level);
    float made = 0.0;
    for (uint kind = GARDEN_SPONGE; kind <= GARDEN_TERRACES; kind++) {
        made += feature_share(kind, vec2(size / 2.0), size, size);
    }
    return made / float(GARDEN_KINDS);
}

float post_open_share(float bare_open) {
    return clamp((far_wall_share - 1.0 + bare_open) / max(bare_open, LEAST_OPEN), 0.0, 1.0);
}

vec2 post_corner(vec2 at) {
    float side = float(1u << far_maze_levels);
    return clamp(floor(at - 0.5 * far_wall_share + 0.5), vec2(0.0), vec2(side));
}

float post_overlap(float at, float corner, float cells) {
    float side = float(1u << far_maze_levels);
    float low = corner;
    if (corner == side) {
        low = side - far_wall_share;
    }
    return clamp(min(low + far_wall_share, at + cells / 2.0) - max(low, at - cells / 2.0), 0.0, cells) / cells;
}

bool is_post_bare(uint face, vec2 corner) {
    uint last = (1u << far_maze_levels) - 1u;
    uvec2 row = min(uvec2(corner), uvec2(last));
    return !is_wall_at(face, 0u, uint(corner.x), row.y) && !is_wall_at(face, 1u, uint(corner.y), row.x);
}

float hedge_cover(vec3 toward, vec3 away, float footprint, float elevation, out float stone) {
    uint axis = face_axis(toward);
    vec3 turned = face_turned(toward, axis);
    uint face = axis * 2u;
    if (turned.x < 0.0) {
        face += 1u;
    }
    float side = float(1u << far_maze_levels);
    vec2 at = (atan(turned.yz / abs(turned.x)) * 4.0 / PI + 1.0) / 2.0 * side;
    at = clamp(at, vec2(0.0), vec2(side - 0.001));
    uvec2 cell = uvec2(floor(at));
    float cells = max(footprint * side / (PI / 2.0), LEAST_RISING);
    float octave = log2(cells);
    float lean = sqrt(max(1.0 - elevation * elevation, 0.0)) / max(elevation, LEAST_RISING);
    vec2 reach = heading_on_face(turned, face_turned(away, axis)) * lean * far_wall_share / HEDGE_CELLS;
    float hedge_blocks = far_hedge_height;
    float seen_level[FINE_LEVELS];
    float mean_level[FINE_LEVELS];
    for (int level = 0; level < FINE_LEVELS; level++) {
        seen_level[level] = 1.0;
        mean_level[level] = 1.0;
    }
    float coarse = 1.0;
    vec2 bare_open = vec2(1.0);
    for (uint level = 0u; level <= far_maze_levels; level++) {
        float tall = hedge_blocks + HEDGE_RISE * float(level);
        for (uint along = 0u; along < 2u; along++) {
            float mean_cover = 0.0;
            float bare_cover = 0.0;
            float cover = wall_cover(face, along, level, at, cell, cells, octave, tall * reach[along], mean_cover, bare_cover);
            bare_open[along] *= 1.0 - bare_cover;
            if (level < MOST_GARDEN_LEVEL) {
                seen_level[int(level)] *= 1.0 - cover;
                mean_level[int(level)] *= 1.0 - mean_cover;
            } else {
                coarse *= 1.0 - cover;
            }
        }
    }
    float fine = 1.0;
    float typical = 1.0;
    for (int level = 0; level < FINE_LEVELS; level++) {
        fine *= seen_level[level];
        typical *= mean_level[level];
    }
    float post_mean = 1.0 - post_open_share(bare_open.x) * post_open_share(bare_open.y);
    vec2 corner = post_corner(at);
    float post_own = 0.0;
    if (is_post_bare(face, corner)) {
        post_own = post_overlap(at.x, corner.x, cells) * post_overlap(at.y, corner.y, cells);
    }
    typical *= post_mean;
    fine = mix(fine * post_mean, max(fine - post_own, 0.0), clamp(1.0 - octave, 0.0, 1.0));
    stone = 0.0;
    float typical_stone = 0.0;
    for (uint level = LEAST_GARDEN_LEVEL; level <= MOST_GARDEN_LEVEL && level < far_maze_levels; level++) {
        uint size = 1u << level;
        float kept = 1.0;
        float typical_kept = 1.0;
        for (uint outline = level; outline < MOST_GARDEN_LEVEL; outline++) {
            kept *= seen_level[int(outline)];
            typical_kept *= mean_level[int(outline)];
        }
        uint hash = lattice_hash(ivec3(cell >> level, face), GARDEN_SALT + level);
        if (hash % GARDEN_ODDS == 0u) {
            uint kind = 1u + (hash / GARDEN_ODDS) % GARDEN_KINDS;
            uvec2 local = cell & (size - 1u);
            float top = garden_share(kind, local, size, cells);
            float density = garden_share(kind, uvec2(0u), size, float(size));
            fine = (1.0 - seen_hedge(top, density, elevation)) * kept;
            stone = feature_share(kind, vec2(local) + (at - floor(at)), float(size), cells);
        }
        if (float(size) < cells) {
            float own = (float(size) / cells) * (float(size) / cells);
            typical = mix(typical, garden_mean_open(level, elevation) * typical_kept, 1.0 / float(GARDEN_ODDS));
            typical_stone = mix(typical_stone, garden_mean_stone(level), 1.0 / float(GARDEN_ODDS));
            fine = mix(typical, fine, own);
            stone = mix(typical_stone, stone, own);
        }
    }
    return 1.0 - coarse * fine;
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

vec4 sloped_noise(vec3 at, uint salt) {
    vec3 low = floor(at);
    ivec3 cell = ivec3(low);
    vec3 t = at - low;
    vec3 s = t * t * (3.0 - 2.0 * t);
    vec3 rate = 6.0 * t * (1.0 - t);
    vec4 sum = vec4(0.0);
    for (int corner = 0; corner < 8; corner++) {
        ivec3 offset = ivec3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1);
        vec3 side = vec3(offset);
        vec3 weights = side * s + (1.0 - side) * (1.0 - s);
        vec3 slopes = (2.0 * side - 1.0) * rate;
        float value = lattice_value(cell + offset, salt);
        sum.xyz += vec3(slopes.x * weights.y * weights.z, weights.x * slopes.y * weights.z, weights.x * weights.y * slopes.z) * value;
        sum.w += weights.x * weights.y * weights.z * value;
    }
    return sum;
}

struct Relief {
    float height;
    vec3 gradient;
};

Relief relief_of(vec3 toward, float footprint) {
    Relief made = Relief(0.0, vec3(0.0));
    float amplitude = far_relief_amplitude;
    float frequency = far_relief_frequency;
    for (uint octave = 0u; octave < RELIEF_OCTAVES; octave++) {
        float kept = kept_share(frequency, footprint);
        if (kept > 0.0) {
            vec4 noise = sloped_noise(toward * frequency, SLOPE_SALT + octave);
            made.height += amplitude * kept * noise.w;
            made.gradient += amplitude * kept * frequency * noise.xyz;
        }
        amplitude /= 2.0;
        frequency *= 2.0;
    }
    return made;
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

float sphere_apart(vec4 start, vec4 along, float cosh_radius) {
    float rising = start.w + along.w;
    float discriminant = cosh_radius * cosh_radius - rising * (start.w - along.w);
    if (!(rising > 0.0) || discriminant < 0.0) {
        return 0.0;
    } else {
        return log(max((cosh_radius + sqrt(discriminant)) / rising, 1.0));
    }
}

vec4 shell_toward(vec2 slope, float farthest, out float hit_apart) {
    vec4 start = far_from_world * eye;
    vec4 along = far_from_world * view_ray(slope);
    float apart = sphere_apart(start, along, far_cosh_radius);
    hit_apart = apart;
    vec3 direction = normalize((cosh(apart) * start + sinh(apart) * along).xyz);
    float footprint = max(far_render_scale * max(length(dFdx(direction)), length(dFdy(direction))), LEAST_RISING);
    float seen = 0.0;
    vec3 color = vec3(0.0);
    if (apart > 0.0 && is_far_shown(farthest, apart)) {
        Relief ground_relief = relief_of(direction, footprint);
        float radius = acosh(far_cosh_radius);
        float sphere_sinh = sinh(apart);
        float sphere_height = ground_relief.height;
        vec3 sphere_direction = direction;
        for (uint attempt = 0u; attempt < RELIEF_HIT_STEPS; attempt++) {
            float lifted = sphere_apart(start, along, cosh(radius + ground_relief.height));
            if (lifted > 0.0) {
                apart = lifted;
                direction = normalize((cosh(apart) * start + sinh(apart) * along).xyz);
                ground_relief.height = sphere_height + dot(ground_relief.gradient, direction - sphere_direction);
            }
        }
        hit_apart = apart;
        float ground_radius = radius + ground_relief.height;
        footprint *= sinh(apart) / sphere_sinh * sinh(radius) / sinh(ground_radius);
        float elevation = clamp((cosh(ground_radius) * cosh(apart) - start.w) / max(sinh(ground_radius) * sinh(apart), LEAST_RISING), 0.0, 1.0);
        float stone = 0.0;
        float shown = hedge_cover(direction, direction * dot(direction, start.xyz) - start.xyz, footprint, elevation, stone);
        vec3 hedge_spread;
        vec3 hedge = hedge_color(direction, footprint, hedge_spread);
        vec3 variance = (1.0 - shown) * pow(far_floor_spread.rgb, vec3(2.0)) + shown * pow(hedge_spread, vec3(2.0));
        vec3 surface = mix(mix(far_floor_color.rgb, hedge, shown), far_stone_color.rgb, stone) + sqrt(variance) * grain_at(direction, footprint);
        color = seen_color(max(surface, vec3(0.0)));
        seen = 1.0;
    }
    return vec4(color, seen);
}

vec4 far_behind(vec2 slope, float farthest, vec4 cover) {
    float hit_apart = 0.0;
    vec4 far = vec4(0.0);
    if (far_cosh_radius > 0.0) {
        far = shell_toward(slope, farthest, hit_apart);
    }
    float shown_apart = 0.0;
    if (far.a > 0.0) {
        shown_apart = hit_apart;
    }
    vec3 shown = cover.rgb;
    if (!(cover.a > 0.0)) {
        shown = far.rgb * far.a;
    }
    return vec4(shown, shown_apart);
}
