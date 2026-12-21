module plugins.game.slots;

import base.maybe : Maybe, MaybeIndex;
import contract.material : Material;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Section, Stack, Wears, fitsIn, isSameKind, sectionOf;
import plugins.crafting.items : Item, itemOf;
import plugins.game.clones : canTradeWith, cloneIndexOf;
import plugins.game.game : Game;
import plugins.game.notes : Note, NoteKind;
import plugins.game.storage : openedChest;
import plugins.game.turning : restingForm;
import plugins.game.ui : Click, Screen, UiAction, UiKind;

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

void moveStack(ref Stack from, ref Inventory into, const(Wears)[] worn) {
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

void takeFromCatalog(ref Game game, Item item, Click click) {
    uint count = STACK_LIMIT;
    if (click == Click.secondary) {
        count = 1;
    }
    if (!game.carried.isEmpty && !game.carried.isSameKind(Stack(item, count))) {
        game.store(game.carried);
    }
    game.carried = Stack(item, count);
}

void pickBlock(ref Game game) {
    Maybe!Material target = game.world.targetMaterial();
    if (target.exists && target.value != Material.none) {
        Stack picked = Stack(itemOf(game.tables.turning.restingForm(target.value)), STACK_LIMIT);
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
