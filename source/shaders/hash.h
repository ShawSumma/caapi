#if !defined(HASH_H)
#define HASH_H

const uint AXIS_Y_MIX = 0x4B2E6A19u;
const uint AXIS_Z_MIX = 0x2D9C5F83u;
const uint SALT_MIX = 0x7A3D1C65u;
const int LATTICE_BIAS = 1073741824;
const uint FIRST_MIX = 0x61C8E2B7u;
const uint SECOND_MIX = 0x1F7A93D5u;
const uint VALUE_BITS = 24u;
const float VALUE_STEP = 1.0 / 16777216.0;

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

float lattice_roll(ivec3 cell, uint salt) {
    return float(lattice_hash(cell, salt) >> (32u - VALUE_BITS)) * VALUE_STEP;
}

#endif
