module plugins.crafting.slots;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import common.material : Material;
import plugins.chests.storage : openedChest;
import plugins.clones.clones : canTradeWith, cloneIndexOf;
import plugins.crafting.facts : Facts, Filling;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Section, Stack, Worn, fitsIn, isSameKind, sectionOf;
import plugins.crafting.items : Item, wareItem;
import plugins.finishes.finishing : looseFrom, nextDye;
import plugins.journal.notes : Note, NoteKind;
import plugins.screens.icons : iconOf;
import plugins.screens.ui : Click, Screen, UiAction, UiKind;
import plugins.session.game : Game;
import plugins.session.tables : GameTables;

void buildFilled(ref const Facts facts, ref Array!Item filled) {
    foreach (index, ref ware; facts.wares.slice()) {
        if (ware.filling == Filling.needed) {
            filled.append(wareItem(cast(uint) index));
        }
    }
}

bool turnBundleAt(ref Game game, Maybe!UiAction under, Cycle direction) {
    if (under.exists && under.value.kind == UiKind.slot && game.inventory.slots[under.value.index].isBundle) {
        game.inventory.slots[under.value.index].turn(direction);
        return true;
    } else if (under.exists && under.value.kind == UiKind.cloneSlot && game.tradingClone().exists && game.clones.ptr[game.tradingClone().value].inventory.slots[under.value.index].isBundle) {
        game.clones.ptr[game.tradingClone().value].inventory.slots[under.value.index].turn(direction);
        return true;
    } else {
        return false;
    }
}

void turnHeldBundle(ref Game game) {
    if (!game.carried.isEmpty) {
        game.carried.turn(Cycle.ahead);
    } else {
        game.inventory.slots[game.inventory.selected].turn(Cycle.ahead);
    }
}

void clickSlot(ref Game game, uint slot, Click click) {
    MaybeIndex!uint trading = game.tradingClone();
    MaybeIndex!uint chest = openedChest(game);
    if (click == Click.quick && trading.exists) {
        moveStack(game.inventory.slots[slot], game.clones.ptr[trading.value].inventory, game.tables.worn());
    } else if (click == Click.quick && chest.exists) {
        moveStack(game.inventory.slots[slot], game.chests.ptr[chest.value].held, game.tables.worn());
    } else {
        game.clickStack(game.inventory.slots[slot], slot, click);
    }
}

void clickCloneSlot(ref Game game, uint slot, Click click) {
    MaybeIndex!uint trading = game.tradingClone();
    if (trading.exists && click == Click.quick) {
        moveStack(game.clones.ptr[trading.value].inventory.slots[slot], game.inventory, game.tables.worn());
    } else if (trading.exists) {
        game.clickStack(game.clones.ptr[trading.value].inventory.slots[slot], slot, click);
    }
}

void clickTrash(ref Game game, Click click) {
    if (click == Click.quick) {
        moveStack(game.trash, game.inventory, game.tables.worn());
    } else {
        game.clickStack(game.trash, 0, click);
    }
}

MaybeIndex!uint tradingClone(ref const Game game) {
    MaybeIndex!uint shown = cloneIndexOf(game, game.shownClone);
    if (game.screen == Screen.clone && shown.exists && canTradeWith(game, *game.clones.ptr[shown.value])) {
        return shown;
    } else {
        return MaybeIndex!uint.init;
    }
}

void moveStack(ref Stack from, ref Inventory into, const(Worn)* worn) {
    Stack moving = from;
    from = Stack.init;
    into.receive(moving, worn);
    from = moving;
}

void clickEquipment(ref Game game, ref Stack clicked, uint slot, Click click) {
    final switch (click) {
        case Click.primary:
        case Click.secondary:
            if (game.carried.isEmpty) {
                game.carried = clicked;
                clicked = Stack.init;
            } else if (fitsIn(game.tables.worn(), game.carried.item, slot) && clicked.isEmpty) {
                clicked = game.carried.draw(1);
            } else if (fitsIn(game.tables.worn(), game.carried.item, slot) && game.carried.count == 1) {
                Stack swapped = clicked;
                clicked = game.carried;
                game.carried = swapped;
            }
            break;
        case Click.quick:
            Stack moving = clicked;
            clicked = Stack.init;
            game.inventory.pourWithin(0, SLOT_COUNT, moving);
            clicked = moving;
            break;
    }
}

void clickStack(ref Game game, ref Stack clicked, uint slot, Click click) {
    if (slot >= SLOT_COUNT) {
        game.clickEquipment(clicked, slot, click);
    } else {
        game.clickPack(clicked, slot, click);
    }
}

void clickPack(ref Game game, ref Stack clicked, uint slot, Click click) {
    if (click == Click.quick || clicked.isEmpty || game.carried.isEmpty || !game.combineStacks(clicked, game.carried)) {
        movePack(game, clicked, slot, click);
    }
}

void movePack(ref Game game, ref Stack clicked, uint slot, Click click) {
    Stack* stack = &clicked;
    final switch (click) {
        case Click.primary:
            uint held = game.carried.count;
            if (!game.carried.isEmpty && !stack.isEmpty) {
                game.carried.pourInto(*stack);
            }
            if (game.carried.count == held) {
                Stack swapped = *stack;
                *stack = game.carried;
                game.carried = swapped;
            }
            break;
        case Click.secondary:
            if (game.carried.isEmpty && !stack.isEmpty) {
                game.carried = stack.drawTop();
            } else if (!game.carried.isEmpty) {
                Stack one = game.carried.draw(1);
                one.pourInto(*stack);
                one.pourInto(game.carried);
            }
            break;
        case Click.quick:
            if (!stack.isEmpty) {
                game.inventory.equip(*stack, game.tables.worn());
                Section other = Section.hotbar;
                if (sectionOf(slot) == Section.hotbar) {
                    other = Section.pack;
                }
                Stack moving = *stack;
                *stack = Stack.init;
                game.inventory.pour(other, moving, game.tables.worn());
                *stack = moving;
            }
            break;
    }
}

bool isSlotKind(UiKind kind) {
    return kind == UiKind.slot || kind == UiKind.cloneSlot || kind == UiKind.chestSlot;
}

Inventory* inventoryUnder(ref Game game, UiKind kind) {
    MaybeIndex!uint trading = game.tradingClone();
    MaybeIndex!uint chest = openedChest(game);
    if (kind == UiKind.cloneSlot && trading.exists) {
        return &game.clones.ptr[trading.value].inventory;
    } else if (kind == UiKind.chestSlot && chest.exists) {
        return &game.chests.ptr[chest.value].held;
    } else if (kind == UiKind.slot) {
        return &game.inventory;
    } else {
        return null;
    }
}

struct Slots {
    Inventory* held;
    uint first;
    uint end;
}

Slots slotsAcross(ref Game game, UiAction from) {
    MaybeIndex!uint trading = game.tradingClone();
    MaybeIndex!uint chest = openedChest(game);
    if (from.kind != UiKind.slot) {
        return Slots(&game.inventory, 0, SLOT_COUNT);
    } else if (trading.exists) {
        return Slots(&game.clones.ptr[trading.value].inventory, 0, SLOT_COUNT);
    } else if (chest.exists) {
        return Slots(&game.chests.ptr[chest.value].held, 0, SLOT_COUNT);
    } else if (sectionOf(from.index) == Section.hotbar) {
        return Slots(&game.inventory, HOTBAR_SLOTS, SLOT_COUNT);
    } else {
        return Slots(&game.inventory, 0, HOTBAR_SLOTS);
    }
}

void dragOver(ref Game game, UiAction over, Click click) {
    Inventory* held = inventoryUnder(game, over.kind);
    if (held !is null) {
        final switch (click) {
            case Click.primary:
                if (!game.carried.isEmpty) {
                    held.slots[over.index].pourInto(game.carried);
                }
                break;
            case Click.secondary:
                if (!game.carried.isEmpty) {
                    game.apply(over, click);
                }
                break;
            case Click.quick:
                game.apply(over, click);
                break;
        }
    }
}

bool moveOneAt(ref Game game, Maybe!UiAction under, Cycle direction) {
    if (!under.exists || !isSlotKind(under.value.kind) || under.value.index >= SLOT_COUNT) {
        return false;
    } else {
        Inventory* held = inventoryUnder(game, under.value.kind);
        if (held is null || held.slots[under.value.index].isEmpty) {
            return false;
        } else {
            Slots across = slotsAcross(game, under.value);
            final switch (direction) {
                case Cycle.back:
                    drawOne(across, held.slots[under.value.index]);
                    break;
                case Cycle.ahead:
                    sendOne(across, held.slots[under.value.index]);
                    break;
            }
            return true;
        }
    }
}

void sendOne(Slots across, ref Stack from) {
    Stack one = from.draw(1);
    across.held.pourWithin(across.first, across.end, one);
    if (!one.isEmpty) {
        one.pourInto(from);
    }
}

void drawOne(Slots across, ref Stack into) {
    uint slot = across.end;
    while (slot > across.first && (across.held.slots[slot - 1].isEmpty || !across.held.slots[slot - 1].canJoin(into))) {
        slot -= 1;
    }
    if (slot > across.first && into.room > 0) {
        Stack one = across.held.slots[slot - 1].draw(1);
        one.pourInto(into);
        if (!one.isEmpty) {
            one.pourInto(across.held.slots[slot - 1]);
        }
    }
}

bool isSortedBefore(ref const GameTables tables, ref const Stack stack, ref const Stack other) {
    if (stack.isEmpty || other.isEmpty) {
        return !stack.isEmpty && other.isEmpty;
    } else if (iconOf(tables, stack.item) != iconOf(tables, other.item)) {
        return iconOf(tables, stack.item) < iconOf(tables, other.item);
    } else if (stack.item != other.item) {
        return stack.item.id < other.item.id;
    } else {
        return stack.count > other.count;
    }
}

void sortSlots(ref const GameTables tables, ref Inventory held, uint first, uint end) {
    foreach (slot; first .. end) {
        Stack moving = held.slots[slot];
        held.slots[slot] = Stack.init;
        held.joinWithin(first, slot, moving);
        uint at = slot;
        while (at > first && isSortedBefore(tables, moving, held.slots[at - 1])) {
            held.slots[at] = held.slots[at - 1];
            at -= 1;
        }
        held.slots[at] = moving;
    }
}

void sortUnder(ref Game game, Maybe!UiAction under) {
    if (under.exists && isSlotKind(under.value.kind)) {
        sortOf(game, under.value.kind);
    }
}

void sortOf(ref Game game, uint kind) {
    Inventory* held = inventoryUnder(game, cast(UiKind) kind);
    if (held is &game.inventory) {
        sortSlots(*game.tables, *held, HOTBAR_SLOTS, SLOT_COUNT);
    } else if (held !is null) {
        sortSlots(*game.tables, *held, 0, SLOT_COUNT);
    }
}

void refillHeld(ref Game game, Stack spent) {
    if (game.inventory.slots[game.inventory.selected].isEmpty) {
        uint slot = HOTBAR_SLOTS;
        while (slot < SLOT_COUNT && (game.inventory.slots[slot].isEmpty || !game.inventory.slots[slot].canJoin(spent))) {
            slot += 1;
        }
        if (slot < SLOT_COUNT) {
            game.inventory.slots[game.inventory.selected] = game.inventory.slots[slot];
            game.inventory.slots[slot] = Stack.init;
        }
    }
}

void takeFromCatalog(ref Game game, Item item, Click click) {
    uint count = STACK_LIMIT;
    if (click == Click.secondary) {
        count = 1;
    }
    Stack taken = Stack(item, count);
    if (item == game.crafting.dye) {
        taken = nextDye(game, game.carried, count);
    } else if (!game.carried.isEmpty && !game.carried.isSameKind(taken)) {
        game.store(game.carried);
    }
    game.carried = taken;
}

void pickBlock(ref Game game) {
    Maybe!Material target = game.world.targetMaterial();
    if (target.exists && target.value != Material.none && game.aim.spot.exists) {
        Stack picked = looseFrom(game, game.aim.spot.value, target.value);
        picked.count = STACK_LIMIT;
        uint slot = 0;
        while (slot < HOTBAR_SLOTS && !(game.inventory.slots[slot].count > 0 && game.inventory.slots[slot].isSameKind(picked))) {
            slot += 1;
        }
        if (slot == HOTBAR_SLOTS) {
            slot = 0;
            while (slot < HOTBAR_SLOTS && !game.inventory.slots[slot].isEmpty) {
                slot += 1;
            }
            if (slot == HOTBAR_SLOTS) {
                slot = game.inventory.selected;
            }
            Stack displaced = game.inventory.slots[slot];
            game.inventory.slots[slot] = picked;
            game.inventory.pourWithin(HOTBAR_SLOTS, SLOT_COUNT, displaced);
            if (!displaced.isEmpty) {
                Note made = {kind: NoteKind.inventoryFull, item: displaced.item, amount: displaced.count};
                game.post(made);
            }
        }
        game.inventory.select(slot);
    }
}
