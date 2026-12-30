module base.flags;

struct Flags(E) if (is(E == enum)) {
    enum uint BITS_PER_WORD = 32;
    enum uint WORDS = E.max / BITS_PER_WORD + 1;

    uint[WORDS] words;

    static Flags of(const(E)[] flags...) {
        Flags made;
        foreach (flag; flags) {
            made.set(flag);
        }
        return made;
    }

    bool has(E flag) const {
        return (words[flag / BITS_PER_WORD] & (1u << (flag % BITS_PER_WORD))) != 0;
    }

    void set(E flag) {
        words[flag / BITS_PER_WORD] |= 1u << (flag % BITS_PER_WORD);
    }

    void clear(E flag) {
        words[flag / BITS_PER_WORD] &= ~(1u << (flag % BITS_PER_WORD));
    }

    void put(E flag, bool isSet) {
        if (isSet) {
            set(flag);
        } else {
            clear(flag);
        }
    }
}
