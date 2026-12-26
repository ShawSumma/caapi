module common.signs;

import base.maybe : MaybeIndex;
import common.cells : CellStore;
import common.node : ChunkId;
import contract.material : Material;

enum uint SIGN_SLOTS = 64;
enum uint NO_SIGN = 0;
enum size_t SIGN_LETTERS = 48;

struct SignText {
    char[SIGN_LETTERS] text = 0;
    ubyte length;
    Material material;

    static SignText of(Material material, const(char)[] words) {
        SignText made;
        made.material = material;
        foreach (letter; words) {
            if (made.length < SIGN_LETTERS) {
                made.text[made.length] = letter;
                made.length += 1;
            }
        }
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

struct SignSlot {
    SignText shown;
    uint uses;
    uint revision;
}

struct Sign {
    SignText written;
    MaybeIndex!uint slot;
}

struct SignStore {
    CellStore!Sign cells;
    SignSlot[SIGN_SLOTS] slots;
    uint revision;

    uint shownAt(ChunkId chunk, uint cell) const {
        const(Sign)* sign = cells.at(chunk, cell);
        if (sign is null || !sign.slot.exists) {
            return NO_SIGN;
        } else {
            return sign.slot.value + 1;
        }
    }

    void write(ChunkId chunk, uint cell, SignText written) {
        const(Sign)* before = cells.at(chunk, cell);
        if (before !is null && before.slot.exists) {
            slots[before.slot.value].uses -= 1;
        }
        if (written.length > 0) {
            cells.put(chunk, cell, Sign(written, take(written)));
        } else {
            cells.drop(chunk, cell);
        }
    }

    MaybeIndex!uint take(ref const SignText written) {
        uint index = 0;
        while (index < SIGN_SLOTS && !(slots[index].uses > 0 && slots[index].shown == written)) {
            index += 1;
        }
        if (index == SIGN_SLOTS) {
            index = 0;
            while (index < SIGN_SLOTS && slots[index].uses > 0) {
                index += 1;
            }
            if (index < SIGN_SLOTS) {
                revision += 1;
                slots[index].shown = written;
                slots[index].revision = revision;
            }
        }
        if (index < SIGN_SLOTS) {
            slots[index].uses += 1;
        }
        return MaybeIndex!uint.within(index, SIGN_SLOTS);
    }

    void release() {
        cells.release();
        slots = SignSlot.init;
    }
}
