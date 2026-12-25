module plugins.game.dropping;

import base.maybe : MaybeIndex;
import base.units : Length, Speed, Time;
import base.vector3 : Vec3, plus, scaled;
import client.camera : CAMERA_FORWARD;
import common.position : Position;
import plugins.crafting.inventory : SLOT_COUNT, Stack;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.game : Game, System;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.thrown : ThrownMotion, flown;

enum string DROPPED_SECTION = "game:dropped";
enum Speed DROP_SPEED = Speed(0.6f);
enum Speed DROP_LIFT = Speed(0.3f);
enum Time PICKUP_DELAY = Time(1.5f);
enum float PICKUP_BLOCKS = 1.5f;
enum uint MOST_DROPPED = 1 << 16;

enum DropAmount : ubyte {
    one,
    stack,
}

struct Dropped {
    Position position;
    Vec3!float velocity;
    Stack stack;
    Time age;
    ThrownMotion motion;
}

void dropStack(ref Game game, Stack stack) {
    if (!stack.isEmpty) {
        Vec3!float toss = CAMERA_FORWARD.scaled(DROP_SPEED.value).plus(Vec3!float(0, DROP_LIFT.value, 0));
        game.dropped.append(Dropped(game.world.cameraPosition, toss, stack, Time(0), ThrownMotion.flying));
    }
}

void dropHeld(ref Game game, DropAmount amount) {
    Stack* held = &game.inventory.slots[game.inventory.selected];
    final switch (amount) {
        case DropAmount.one:
            dropStack(game, held.draw(1));
            break;
        case DropAmount.stack:
            dropStack(game, held.draw(held.count));
            break;
    }
}

void dropCarried(ref Game game) {
    Stack carried = game.carried;
    game.carried = Stack.init;
    dropStack(game, carried);
}

void stepDropped(ref Game game, Time dt) {
    Length reach = Length(game.blockLength().value * PICKUP_BLOCKS);
    size_t kept = 0;
    foreach (index; 0 .. game.dropped.length) {
        Dropped* item = &game.dropped.ptr[index];
        MaybeIndex!uint slot = game.world.graph.slotOf(item.position.node);
        if (slot.exists) {
            item.age = item.age + dt;
            if (item.motion == ThrownMotion.flying) {
                ThrownMotion moved = flown(game.world.graph, item.position, item.velocity, game.bodySolid(), game.character.gravity, dt);
                if (moved == ThrownMotion.resting) {
                    item.motion = ThrownMotion.resting;
                }
            }
            if (item.age >= PICKUP_DELAY && !(game.sightingOfPosition(item.position).distance > reach)) {
                game.inventory.pourWithin(0, SLOT_COUNT, item.stack);
            }
        }
        if (!item.stack.isEmpty) {
            game.dropped.ptr[kept] = *item;
            kept += 1;
        }
    }
    game.dropped.length = kept;
}

void writeDropped(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.dropped.length;
    writer.put(count);
    foreach (ref item; game.dropped.slice()) {
        writer.put(item.position);
        writer.put(item.stack);
    }
}

void readDropped(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_DROPPED;
    uint taken = 0;
    while (whole && taken < count) {
        Position at;
        Stack stack;
        whole = reader.take(at) && reader.take(stack);
        Stack kept = remap.stack(stack);
        if (whole && !kept.isEmpty) {
            game.dropped.append(Dropped(at, Vec3!float(0, 0, 0), kept, PICKUP_DELAY, ThrownMotion.resting));
        }
        taken += 1;
    }
}

immutable System DROPPED_SYSTEM = {step: &stepDropped};
immutable Section DROPPED = Section(DROPPED_SECTION, &writeDropped, &readDropped);
