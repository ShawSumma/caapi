module plugins.crafting.inventory;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import common.finish : Finish;
import common.worldgen.lineage : Heft, Lineage;
import plugins.crafting.items : Item;

enum uint HOTBAR_SLOTS = 12;
enum uint PACK_ROWS = 3;
enum uint SLOT_COUNT = HOTBAR_SLOTS * (PACK_ROWS + 1);
enum uint STACK_LIMIT = 81;
enum uint MOST_STRAINS = 8;

enum Cycle : ubyte {
    back,
    ahead,
}

enum Section : ubyte {
    hotbar,
    pack,
    equipment,
}

struct Strain {
    Lineage genes;
    uint count;
}

struct Stack {
    Item item;
    uint count;
    Strain[MOST_STRAINS] strains;
    uint strainCount;
    MaybeIndex!uint tape;
    Heft bred;
    ulong[2] compound;
    Finish finish;

    static Stack ofFinish(Item item, uint count, Finish finish) {
        Stack made = Stack(item, count);
        made.finish = finish;
        return made;
    }

    static Stack ofCompound(Item item, uint count, ulong[2] compound) {
        Stack made = Stack(item, count);
        made.compound = compound;
        return made;
    }

    bool isFilled() const {
        return compound[0] != 0 || compound[1] != 0;
    }

    static Stack ofLiving(Item item, uint count, Lineage genes, Heft bred) {
        Stack made = Stack(item, count);
        made.strains[0] = Strain(genes, count);
        made.strainCount = 1;
        made.bred = bred;
        return made;
    }

    bool isEmpty() const {
        return count == 0;
    }

    bool isBundle() const {
        return strainCount > 1;
    }

    uint room() const {
        if (count >= STACK_LIMIT) {
            return 0;
        } else {
            return STACK_LIMIT - count;
        }
    }

    Maybe!Lineage genes() const {
        if (strainCount == 0) {
            return Maybe!Lineage.init;
        } else {
            return Maybe!Lineage.of(strains[0].genes);
        }
    }

    Stack front() const {
        Stack made = Stack(item, 1);
        if (strainCount > 0) {
            made = Stack.ofLiving(item, 1, strains[0].genes, bred);
        }
        made.tape = tape;
        made.compound = compound;
        made.finish = finish;
        return made;
    }

    bool isIngredient(const(Item)[] options) const {
        return !isEmpty && !tape.exists && item.isAmong(options);
    }

    MaybeIndex!uint runOf(Lineage wanted) const {
        uint index = 0;
        while (index < strainCount && strains[index].genes.seeds != wanted.seeds) {
            index += 1;
        }
        return MaybeIndex!uint.within(index, strainCount);
    }

    MaybeIndex!uint placeFor(Lineage arriving) const {
        MaybeIndex!uint run = runOf(arriving);
        if (run.exists || strainCount == MOST_STRAINS) {
            return run;
        } else {
            return MaybeIndex!uint.of(strainCount);
        }
    }

    bool canJoin(ref const Stack other) const {
        return item == other.item && tape == other.tape && compound == other.compound && finish == other.finish && bred == other.bred && (strainCount > 0) == (other.strainCount > 0);
    }

    void turn(Cycle direction) {
        if (isBundle) {
            final switch (direction) {
                case Cycle.back:
                    bringToTop(strainCount - 1);
                    break;
                case Cycle.ahead:
                    Strain top = strains[0];
                    foreach (later; 1 .. strainCount) {
                        strains[later - 1] = strains[later];
                    }
                    strains[strainCount - 1] = top;
                    break;
            }
        }
    }

    void bringToTop(uint run) {
        Strain picked = strains[run];
        foreach_reverse (earlier; 0 .. run) {
            strains[earlier + 1] = strains[earlier];
        }
        strains[0] = picked;
    }

    Stack drawTop() {
        if (isBundle) {
            return draw(strains[0].count);
        } else {
            return draw((count + 1) / 2);
        }
    }

    uint countLike(ref const Stack kind) const {
        if (isEmpty || item != kind.item || tape != kind.tape || compound != kind.compound || finish != kind.finish || bred != kind.bred || (strainCount > 0) != (kind.strainCount > 0)) {
            return 0;
        } else if (strainCount == 0) {
            return count;
        } else {
            MaybeIndex!uint run = runOf(kind.strains[0].genes);
            if (run.exists) {
                return strains[run.value].count;
            } else {
                return 0;
            }
        }
    }

    void addToRun(uint index, Lineage arriving, uint amount) {
        if (index == strainCount) {
            strains[index] = Strain(arriving, 0);
            strainCount += 1;
        }
        strains[index].count += amount;
        count += amount;
    }

    void takeFromRun(uint index, uint amount) {
        strains[index].count -= amount;
        count -= amount;
        if (strains[index].count == 0) {
            foreach (later; index + 1 .. strainCount) {
                strains[later - 1] = strains[later];
            }
            strainCount -= 1;
            strains[strainCount] = Strain.init;
        }
        if (count == 0) {
            this = Stack.init;
        }
    }

    uint takeLike(ref const Stack kind, uint wanted) {
        uint taken = lowerOf(countLike(kind), wanted);
        if (taken > 0 && strainCount == 0) {
            draw(taken);
        } else if (taken > 0) {
            takeFromRun(runOf(kind.strains[0].genes).value, taken);
        }
        return taken;
    }

    Stack draw(uint wanted) {
        uint moved = lowerOf(wanted, count);
        Stack made = Stack(item, 0);
        made.tape = tape;
        made.bred = bred;
        made.compound = compound;
        made.finish = finish;
        if (strainCount == 0) {
            made.count = moved;
            count -= moved;
            if (count == 0) {
                this = Stack.init;
            }
        } else {
            while (made.count < moved) {
                uint part = lowerOf(moved - made.count, strains[0].count);
                made.addToRun(made.strainCount, strains[0].genes, part);
                takeFromRun(0, part);
            }
        }
        return made.emptied;
    }

    void pourInto(ref Stack target) {
        if (target.isEmpty) {
            target = draw(STACK_LIMIT);
        } else if (canJoin(target) && strainCount == 0) {
            uint moved = lowerOf(count, target.room);
            target.count += moved;
            draw(moved);
        } else if (canJoin(target)) {
            uint index = 0;
            while (index < strainCount) {
                uint moved = lowerOf(strains[index].count, target.room);
                MaybeIndex!uint place = target.placeFor(strains[index].genes);
                uint runs = strainCount;
                if (moved > 0 && place.exists) {
                    target.addToRun(place.value, strains[index].genes, moved);
                    takeFromRun(index, moved);
                }
                if (strainCount == runs) {
                    index += 1;
                }
            }
        }
    }
}

bool isSameKind(Stack a, Stack b) {
    return a.item == b.item && a.tape == b.tape && a.compound == b.compound && a.finish == b.finish && a.bred == b.bred && a.genes.exists == b.genes.exists && a.genes.stored.seeds == b.genes.stored.seeds;
}

Stack emptied(Stack stack) {
    if (stack.count == 0) {
        return Stack.init;
    } else {
        return stack;
    }
}

Section sectionOf(uint slot) {
    if (slot < HOTBAR_SLOTS) {
        return Section.hotbar;
    } else if (slot < SLOT_COUNT) {
        return Section.pack;
    } else {
        return Section.equipment;
    }
}

bool isAmong(Item item, const(Item)[] options) {
    uint index = 0;
    while (index < options.length && options[index] != item) {
        index += 1;
    }
    return index < options.length;
}

enum Wears : ubyte {
    nothing,
    tool,
    frame,
    instrument,
}

enum uint EQUIPMENT_SLOTS = 6;
enum uint ALL_SLOTS = SLOT_COUNT + EQUIPMENT_SLOTS;
immutable Wears[EQUIPMENT_SLOTS] EQUIPMENT = [Wears.tool, Wears.frame, Wears.instrument, Wears.instrument, Wears.instrument, Wears.instrument];

Wears wearsOf(const(Wears)[] worn, Item item) {
    if (item.id < worn.length) {
        return worn[item.id];
    } else {
        return Wears.nothing;
    }
}

bool fitsIn(const(Wears)[] worn, Item item, uint slot) {
    return slot < SLOT_COUNT || worn.wearsOf(item) == EQUIPMENT[slot - SLOT_COUNT];
}

struct Inventory {
    Stack[ALL_SLOTS] slots;
    uint selected;

    bool isWearing(Item item) const {
        uint slot = SLOT_COUNT;
        while (slot < ALL_SLOTS && (slots[slot].isEmpty || slots[slot].item != item)) {
            slot += 1;
        }
        return slot < ALL_SLOTS;
    }

    void equip(ref Stack stack, const(Wears)[] worn) {
        uint slot = SLOT_COUNT;
        while (slot < ALL_SLOTS && !(slots[slot].isEmpty && worn.fitsIn(stack.item, slot))) {
            slot += 1;
        }
        if (!stack.isEmpty && slot < ALL_SLOTS && !isWearing(stack.item)) {
            slots[slot] = stack.draw(1);
        }
    }

    Item held() const {
        return slots[selected].item;
    }

    uint countOf(Item item) const {
        return countCarried(item) + countWorn(item);
    }

    uint countCarried(Item item) const {
        return countWithin(item, 0, SLOT_COUNT);
    }

    uint countWorn(Item item) const {
        return countWithin(item, SLOT_COUNT, ALL_SLOTS);
    }

    uint countWithin(Item item, uint first, uint end) const {
        uint total = 0;
        foreach (ref stack; slots[first .. end]) {
            if (!stack.isEmpty && stack.item == item) {
                total += stack.count;
            }
        }
        return total;
    }

    uint countOfKind(Stack kind) const {
        uint total = 0;
        foreach (ref stack; slots[0 .. SLOT_COUNT]) {
            total += stack.countLike(kind);
        }
        return total;
    }

    bool spendKind(Stack kind, uint count = 1) {
        if (countOfKind(kind) < count) {
            return false;
        } else {
            uint left = count;
            uint slot = SLOT_COUNT;
            while (slot > 0 && left > 0) {
                slot -= 1;
                left -= slots[slot].takeLike(kind, left);
            }
            return true;
        }
    }

    uint countAmong(const(Item)[] options) const {
        uint total = 0;
        foreach (ref stack; slots[0 .. SLOT_COUNT]) {
            if (stack.isIngredient(options)) {
                total += stack.count;
            }
        }
        return total;
    }

    bool select(uint slot) {
        bool changed = slot < HOTBAR_SLOTS && slot != selected;
        if (changed) {
            selected = slot;
        }
        return changed;
    }

    void cycle(Cycle direction) {
        final switch (direction) {
            case Cycle.back:
                selected = (selected + HOTBAR_SLOTS - 1) % HOTBAR_SLOTS;
                break;
            case Cycle.ahead:
                selected = (selected + 1) % HOTBAR_SLOTS;
                break;
        }
    }

    uint gain(Stack stack, const(Wears)[] worn) {
        Stack left = stack;
        receive(left, worn);
        return left.count;
    }

    void receive(ref Stack stack, const(Wears)[] worn) {
        equip(stack, worn);
        pourWithin(0, SLOT_COUNT, stack);
    }

    void pour(Section section, ref Stack stack, const(Wears)[] worn) {
        final switch (section) {
            case Section.hotbar:
                pourWithin(0, HOTBAR_SLOTS, stack);
                break;
            case Section.pack:
                pourWithin(HOTBAR_SLOTS, SLOT_COUNT, stack);
                break;
            case Section.equipment:
                equip(stack, worn);
                break;
        }
    }

    void joinWithin(uint first, uint end, ref Stack stack) {
        foreach (ref slot; slots[first .. end]) {
            if (!stack.isEmpty && !slot.isEmpty) {
                stack.pourInto(slot);
            }
        }
    }

    void pourWithin(uint first, uint end, ref Stack stack) {
        joinWithin(first, end, stack);
        foreach (ref slot; slots[first .. end]) {
            if (!stack.isEmpty && slot.isEmpty) {
                stack.pourInto(slot);
            }
        }
    }

    bool spendFrom(uint slot) {
        if (slots[slot].isEmpty) {
            return false;
        } else {
            slots[slot].draw(1);
            return true;
        }
    }

    bool spendHeld() {
        return spendFrom(selected);
    }

    bool spend(Item item, uint count) {
        Item[1] options;
        options[0] = item;
        return spendAmong(options[], count);
    }

    void moveAmong(ref Inventory target, const(Item)[] options, uint count, const(Wears)[] worn) {
        uint left = count;
        uint slot = SLOT_COUNT;
        while (slot > 0 && left > 0) {
            slot -= 1;
            if (slots[slot].isIngredient(options)) {
                Stack drawn = slots[slot].draw(left);
                left -= drawn.count;
                target.gain(drawn, worn);
            }
        }
    }

    bool spendAmong(const(Item)[] options, uint count) {
        if (countAmong(options) < count) {
            return false;
        } else {
            uint left = count;
            uint slot = SLOT_COUNT;
            while (slot > 0 && left > 0) {
                slot -= 1;
                if (slots[slot].isIngredient(options)) {
                    left -= slots[slot].draw(left).count;
                }
            }
            return true;
        }
    }
}
