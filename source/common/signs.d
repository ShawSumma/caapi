module common.signs;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.cells : CellStore;
import common.material : Material;
import common.node : ChunkId;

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
    Array!SignSlot slots;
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
            slots.ptr[before.slot.value].uses -= 1;
        }
        if (written.length > 0) {
            cells.put(chunk, cell, Sign(written, MaybeIndex!uint.of(take(written))));
        } else {
            cells.drop(chunk, cell);
        }
    }

    uint take(ref const SignText written) {
        uint index = 0;
        while (index < slots.length && !(slots.ptr[index].uses > 0 && slots.ptr[index].shown == written)) {
            index += 1;
        }
        if (index == slots.length) {
            index = 0;
            while (index < slots.length && slots.ptr[index].uses > 0) {
                index += 1;
            }
            if (index == slots.length) {
                slots.append(SignSlot.init);
            }
            revision += 1;
            slots.ptr[index].shown = written;
            slots.ptr[index].revision = revision;
        }
        slots.ptr[index].uses += 1;
        return index;
    }

    void release() {
        cells.release();
        slots.release();
    }
}
