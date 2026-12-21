module plugins.tilt.tilt;

import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe;
import base.names : enumNamed;
import base.units : Time;
import base.vector3 : Vec3, magnitude, negated, rejectAlong, scaled;
import common.character.controller : CharacterState, Footing, GravityShift, Shift;
import common.content.graph : ContentGraph;
import common.graph : NodeId;
import common.material : MATERIAL_KIND;
import common.position : Position;
import contract.content : Content, ContentRef, Holder;
import contract.material : Material;
import geometry.honeycomb : Face;
import geometry.lorentz : Motion;
import plugins.crafting.items : Item;
import plugins.crafting.roles : ROLE_KIND, fillerOf;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.game : Extension, Game;
import plugins.game.notes : Note, NoteKind;
import plugins.game.save : Reader, Remap, Section, Writer, pathFromRoot, replayed;
import plugins.tilt.plugin : NAME;

enum float LEAST_WALK = 1e-3f;

enum Tilt : ubyte {
    none,
    restore,
    flip,
    quarter,
    toward,
    away,
}

struct Stood {
    uint clone;
    Maybe!Tilt on;
}

struct Tilting {
    Maybe!Tilt player;
    Array!Stood clones;
    Array!NodeId held;
    uint epoch;
}

enum string PLUMB_ROLE = "tilt:plumb-role";
enum string PLUMBED = "down now points at the block the plumb was used on, until a grounding plate gives the world's down back";

struct TiltTables {
    Array!Tilt tilts;
    Item plumbItem;
}

void defineTilt(const(Content)* content) {
    content.node(content, ROLE_KIND, PLUMB_ROLE);
}

Tilt tiltNamed(const(char)[] name) {
    Maybe!Tilt found = enumNamed!Tilt(name);
    if (found.exists) {
        return found.value;
    } else {
        return Tilt.none;
    }
}

void buildTilt(ref ContentGraph graph, ref TiltTables made) {
    made.plumbItem = fillerOf(graph, PLUMB_ROLE);
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            made.tilts.append(tiltNamed(graph.textAt(ContentRef(node, Holder.node), "shifts")));
        }
    }
}

ref const(TiltTables) tiltTables(ref const Game game) {
    return *cast(const(TiltTables)*) game.guestTables[game.guestOf(&EXTENSION)];
}

Tilt tiltOf(ref const Game game, Material material) {
    return game.tiltTables.tilts.ptr[material.id];
}

ref Tilting tilting(ref Game game) {
    return *cast(Tilting*) game.guests[game.guestOf(&EXTENSION)];
}

void attach(ref Game game) {
    Tilting* made = cast(Tilting*) malloc(Tilting.sizeof);
    *made = Tilting.init;
    game.guests[game.guestOf(&EXTENSION)] = made;
}

void detach(ref Game game) {
    uint guest = game.guestOf(&EXTENSION);
    Tilting* kept = cast(Tilting*) game.guests[guest];
    kept.clones.release();
    kept.held.release();
    free(kept);
    game.guests[guest] = null;
}

void startOver(ref Game game) {
    game.tilting.player = Maybe!Tilt.init;
    game.tilting.clones.clear();
}

void step(ref Game game, Time dt) {
    Tilting* state = &game.tilting();
    state.player = tilted(game, game.characterState, state.player);
    Array!Stood kept;
    foreach (clone; game.clones.slice()) {
        Maybe!Tilt was;
        foreach (ref stood; state.clones.slice()) {
            if (stood.clone == (*clone).id) {
                was = stood.on;
            }
        }
        Maybe!Tilt on = was;
        if (game.world.graph.slotOf((*clone).state.position.node).exists) {
            on = tilted(game, (*clone).state, was);
        }
        kept.append(Stood((*clone).id, on));
    }
    state.clones.release();
    state.clones = kept;
    holdTargets(game);
}

void holdTargets(ref Game game) {
    Tilting* state = &game.tilting();
    Array!NodeId holding;
    holding.appendTarget(game.characterState.shift);
    holding.appendTarget(game.recording.start.shift);
    foreach (clone; game.clones.slice()) {
        holding.appendTarget((*clone).state.shift);
        holding.appendTarget((*clone).tape.start.shift);
    }
    foreach (node; holding.slice()) {
        game.world.graph.reference(game.world.graph.slotOf(node).value);
    }
    if (state.epoch == game.world.epoch) {
        foreach (node; state.held.slice()) {
            game.world.graph.unreference(game.world.graph.slotOf(node).value);
        }
    }
    state.held.release();
    state.held = holding;
    state.epoch = game.world.epoch;
}

void appendTarget(ref Array!NodeId held, GravityShift shift) {
    if (shift.kind == Shift.toward || shift.kind == Shift.away) {
        held.append(shift.target.node);
    }
}

Maybe!Tilt tilted(ref Game game, ref CharacterState body, Maybe!Tilt was) {
    if (body.footing != Footing.grounded) {
        return Maybe!Tilt.init;
    } else {
        Maybe!BlockSpot under = spotAt(game, game.underFootOf(body));
        Tilt here = tiltUnder(game, under);
        if (was.exists && was.value != here && here != Tilt.none) {
            turned(game, body, under.value);
        }
        return Maybe!Tilt.of(here);
    }
}

Tilt tiltUnder(ref const Game game, Maybe!BlockSpot under) {
    if (!under.exists) {
        return Tilt.none;
    } else {
        Maybe!Material held = game.materialAt(under.value.chunk, under.value.cell);
        if (held.exists) {
            return game.tiltOf(held.value);
        } else {
            return Tilt.none;
        }
    }
}

void turned(ref Game game, ref CharacterState body, BlockSpot spot) {
    Position block = Position(spot.chunk.node, Motion!float.shiftTo(game.blockCenter(spot.chunk, spot.cell)));
    final switch (game.tiltOf(game.materialAt(spot.chunk, spot.cell).value)) {
        case Tilt.none:
            break;
        case Tilt.restore:
            body.shift = GravityShift.init;
            break;
        case Tilt.flip:
            body.shift = GravityShift(body.up.negated, Position.init, Shift.held);
            break;
        case Tilt.quarter:
            Vec3!float level = body.velocity.rejectAlong(body.up);
            float length = level.magnitude;
            if (length > LEAST_WALK) {
                body.shift = GravityShift(level.scaled(-1 / length), Position.init, Shift.held);
            }
            break;
        case Tilt.toward:
            body.shift = GravityShift(body.up, block, Shift.toward);
            break;
        case Tilt.away:
            body.shift = GravityShift(body.up, block, Shift.away);
            break;
    }
}

bool use(ref Game game, Material target) {
    if (game.inventory.held() != game.tiltTables.plumbItem) {
        return false;
    } else {
        Position block = Position(game.machine.node, Motion!float.shiftTo(game.blockCenter(game.machine, game.machineCell)));
        game.characterState.shift = GravityShift(game.characterState.up, block, Shift.toward);
        Note told = {kind: NoteKind.told, label: PLUMBED};
        game.post(told);
        return true;
    }
}

void writeOneShift(ref const Game game, GravityShift shift, ref Writer writer) {
    writer.put(shift.kind);
    writer.put(shift.up);
    if (shift.kind == Shift.toward || shift.kind == Shift.away) {
        Array!Face path;
        pathFromRoot(game.world.graph, game.world.graph.slotOf(shift.target.node).value, path);
        uint faces = cast(uint) path.length;
        writer.put(faces);
        writer.putAll(path.slice());
        writer.put(shift.target.local);
        path.release();
    }
}

void writeShift(ref const Game game, ref Writer writer) {
    writeOneShift(game, game.characterState.shift, writer);
    uint clones = cast(uint) game.clones.length;
    writer.put(clones);
    foreach (clone; game.clones.slice()) {
        writer.put((*clone).id);
        writeOneShift(game, (*clone).state.shift, writer);
        writeOneShift(game, (*clone).tape.start.shift, writer);
    }
}

Maybe!GravityShift readOneShift(ref Game game, ref Reader reader) {
    GravityShift shift;
    if (!(reader.take(shift.kind) && reader.take(shift.up))) {
        return Maybe!GravityShift.init;
    } else if (shift.kind == Shift.toward || shift.kind == Shift.away) {
        uint faces;
        Array!Face path;
        bool whole = reader.take(faces);
        foreach (_; 0 .. faces) {
            Face side;
            whole = whole && reader.take(side);
            path.append(side);
        }
        Motion!float local;
        whole = whole && reader.take(local);
        if (whole) {
            uint slot = replayed(game.world.graph, path.slice());
            shift.target = Position(game.world.graph.idAt(slot), local);
        }
        path.release();
        if (whole) {
            return Maybe!GravityShift.of(shift);
        } else {
            return Maybe!GravityShift.init;
        }
    } else {
        return Maybe!GravityShift.of(shift);
    }
}

void readShift(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    Maybe!GravityShift own = readOneShift(game, reader);
    if (own.exists) {
        game.characterState.shift = own.value;
    }
    uint clones;
    if (reader.take(clones)) {
        foreach (_; 0 .. clones) {
            uint id;
            if (reader.take(id)) {
                Maybe!GravityShift kept = readOneShift(game, reader);
                Maybe!GravityShift start = readOneShift(game, reader);
                foreach (clone; game.clones.slice()) {
                    if ((*clone).id == id && kept.exists) {
                        (*clone).state.shift = kept.value;
                    }
                    if ((*clone).id == id && start.exists) {
                        (*clone).tape.start.shift = start.value;
                    }
                }
            }
        }
    }
    holdTargets(game);
}

immutable Section SECTION = Section("tilt:shift", &writeShift, &readShift);

immutable Extension EXTENSION = {plugin: NAME, attach: &attach, detach: &detach, startOver: &startOver, step: &step, use: &use};
