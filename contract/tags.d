module contract.tags;

struct MaybeIndex(Indexed) {
    uint bits;

    static MaybeIndex of(uint value) {
        assert(value != uint.max);
        return MaybeIndex(value + 1);
    }

    bool exists() const {
        return bits != 0;
    }

    uint value() const {
        assert(exists);
        return bits - 1;
    }
}

enum ulong TAG_MIX = 0x2545F4914F6CDD1D;
enum uint TAG_FOLD = 32;

uint tagNamed(const(char)[] name) {
    ulong hash = 0;
    foreach (c; name) {
        hash = (hash ^ c) * TAG_MIX;
    }
    return cast(uint)((hash ^ (hash >> TAG_FOLD)) % uint.max);
}

struct Tagged;

alias KindTag = MaybeIndex!Tagged;

KindTag kindNamed(const(char)[] name) {
    return KindTag.of(tagNamed(name));
}

struct Roomed;

alias RoomTag = MaybeIndex!Roomed;
