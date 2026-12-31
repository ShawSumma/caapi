module plugins.screens.markers;

import core.stdc.math : sin, sqrt;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, lowerOf;
import base.units : Angle;
import base.vector3 : Vec3, ZERO_VECTOR, minus, plus, scaled;
import geometry.cube : Cell, DIRECTIONS;
import geometry.honeycomb : cubeToNode;
import geometry.lorentz : Mat4, Motion, Point, Vec4;
import common.node : ChunkLayout;
import common.position : Position;
import common.traversal : NearbyScratch;
import client.camera : CAMERA_FORWARD;
import client.drawing : Marker, MarkerLook, OPEN_CORNERS;
import client.world : LocalWorld;
import common.material : Material;
import plugins.clones.clones : Clone, figureTurn;
import plugins.clones.figure : FIGURE_TALL, FigureVoxel, visitFigure;
import plugins.map.areas : markLedTo;
import plugins.map.marks : isStartMark;
import plugins.map.walked : wayAhead;
import plugins.mining.around : BlockSpot, coordsOfBlock;
import plugins.pipes.pipes : Parcel, shareMoved, spotBeside;
import plugins.screens.hud : GOLD, Hud, ROUTE_COLOR, WHITE, rgba, swatchOf;
import plugins.session.game : Game;

enum float DROPPED_SHARE = 0.4f;
enum float PARCEL_SHARE = 0.5f;
enum float MARK_HALF = 0.03f;
enum float CRUMB_HALF = 0.008f;
enum size_t MOST_CRUMB_MARKERS = 24;
enum Angle MOST_MARKER_ANGLE = Angle(cast(float)(5 * RADIANS_PER_DEGREE));

struct FigureMarkers {
    Array!Marker* markers;
    Mat4!float standing;
    float voxel;
    float halfHeight;

    void visitVoxel(FigureVoxel made) {
        Vec3!float low = Vec3!float(made.at.x * voxel, made.at.y * voxel - halfHeight, made.at.z * voxel);
        Vec3!float high = Vec3!float(low.x + voxel, low.y + voxel, low.z + voxel);
        markers.append(Marker(standing, low, MarkerLook.block, high, rgba(made.tint.red, made.tint.green, made.tint.blue, 255), made.occlusion));
    }
}

void buildMarkers(ref Hud hud, ref const Game game) {
    hud.markers.clear();
    if (game.world.cameraNearbyIndex().exists) {
        const(NearbyScratch)* nearby = &game.world.nearby[game.world.published];
        Point!float eye = nearbyEyeOf(game.world);
        foreach (clone; game.clones.slice()) {
            addFigure(hud, game, nearby, *clone);
        }
        float cellHalf = game.blockLength().value / 2;
        foreach (ref item; game.dropped.slice()) {
            addMarker(hud, game, nearby, eye, item.position, cellHalf * DROPPED_SHARE, swatchOf(*game.tables, item.stack.item), MarkerLook.block);
        }
        foreach (ref parcel; game.pipes.parcels.slice()) {
            addParcel(hud, game, nearby, eye, parcel);
        }
        foreach (ref place; game.sought.slice()) {
            addMarker(hud, game, nearby, eye, place, cellHalf, WHITE, MarkerLook.sought);
        }
        foreach (index, ref mark; game.marks.slice()) {
            uint color = GOLD;
            if (isStartMark(cast(uint) index)) {
                color = WHITE;
            }
            if (markLedTo(game) == MaybeIndex!uint.of(cast(uint) index)) {
                color = ROUTE_COLOR;
            }
            addMarker(hud, game, nearby, eye, mark.at, MARK_HALF, color, MarkerLook.flat);
        }
        const(uint)[] ahead = wayAhead(game);
        foreach (crumb; ahead[0 .. lowerOf(ahead.length, MOST_CRUMB_MARKERS)]) {
            addMarker(hud, game, nearby, eye, game.walked.crumbs.ptr[crumb].at, CRUMB_HALF, ROUTE_COLOR, MarkerLook.flat);
        }
    }
}

void addParcel(ref Hud hud, ref const Game game, const(NearbyScratch)* nearby, Point!float eye, ref const Parcel parcel) {
    MaybeIndex!uint slot = game.world.graph.slotOf(parcel.at.chunk.node);
    if (slot.exists) {
        float moved = shareMoved(game, parcel);
        BlockSpot drawn = parcel.at;
        Vec3!float off = ZERO_VECTOR;
        if (parcel.from.exists && game.world.graph.slotOf(parcel.from.value.chunk.node).exists) {
            if (moved < 0.5f) {
                drawn = parcel.from.value;
                off = wayTo(game, drawn, parcel.at).scaled(moved);
            } else {
                off = wayTo(game, drawn, parcel.from.value).scaled(1 - moved);
            }
        }
        addWithin(hud, game, nearby, eye, drawn, off, PARCEL_SHARE, swatchOf(*game.tables, parcel.stack.item), MarkerLook.block);
    }
}

void addWithin(ref Hud hud, ref const Game game, const(NearbyScratch)* nearby, Point!float eye, BlockSpot spot, Vec3!float off, float share, uint color, MarkerLook look) {
    MaybeIndex!uint index = nearby.indexOf(game.world.graph.slotOf(spot.chunk.node).value);
    if (index.exists) {
        ChunkLayout layout = game.world.graph.layout;
        Cell cell = coordsOfBlock(game, spot);
        float inset = (1 - share) / 2;
        Vec3!float at = Vec3!float(cell.x + off.x, cell.y + off.y, cell.z + off.z);
        Vec3!float low = Vec3!float(layout.gridToCube(at.x + inset), layout.gridToCube(at.y + inset), layout.gridToCube(at.z + inset));
        Vec3!float high = Vec3!float(layout.gridToCube(at.x + 1 - inset), layout.gridToCube(at.y + 1 - inset), layout.gridToCube(at.z + 1 - inset));
        hud.markers.append(narrowed(Marker(nearby.nodes.ptr[index.value].transform.m * spot.chunk.corner.cubeToNode, low, look, high, color, OPEN_CORNERS, Material.none.id), eye));
    }
}

void addFigure(ref Hud hud, ref const Game game, const(NearbyScratch)* nearby, ref const Clone clone) {
    MaybeIndex!uint slot = game.world.graph.slotOf(clone.state.position.node);
    if (slot.exists) {
        MaybeIndex!uint index = nearby.indexOf(slot.value);
        if (index.exists) {
            Motion!float standing = nearby.nodes.ptr[index.value].transform * clone.state.position.local * figureTurn(clone);
            FigureMarkers made = FigureMarkers(&hud.markers, standing.m, clone.tape.body.height.value / FIGURE_TALL, clone.tape.body.halfHeight.value);
            visitFigure(clone.gait, clone.camera.pitch, made);
        }
    }
}

void addMarker(ref Hud hud, ref const Game game, const(NearbyScratch)* nearby, Point!float eye, Position position, float half, uint color, MarkerLook look) {
    MaybeIndex!uint slot = game.world.graph.slotOf(position.node);
    if (slot.exists) {
        MaybeIndex!uint index = nearby.indexOf(slot.value);
        if (index.exists) {
            hud.markers.append(narrowed(Marker.cube((nearby.nodes.ptr[index.value].transform * position.local).m, half, color, look), eye));
        }
    }
}

Point!float nearbyEyeOf(ref const LocalWorld world) {
    return (world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value))) * Point!float.origin();
}

double sinhApart(Vec4!float one, Vec4!float other) {
    double coshApart = one.as!double().toPoint().coshDistance(other.as!double().toPoint());
    return sqrt(coshApart * coshApart - 1);
}

Marker narrowed(Marker marker, Point!float eye) {
    Vec3!float middle = marker.low.plus(marker.high).scaled(0.5f);
    Vec4!float centre = marker.frame * Vec4!float([middle.x, middle.y, middle.z, 1]);
    double reach = sinhApart(centre, marker.frame * Vec4!float([marker.high.x, marker.high.y, marker.high.z, 1]));
    double most = sin(MOST_MARKER_ANGLE.value) * sinhApart(centre, eye.v);
    Marker made = marker;
    if (reach > most) {
        float share = cast(float)(most / reach);
        made.low = middle.plus(marker.low.minus(middle).scaled(share));
        made.high = middle.plus(marker.high.minus(middle).scaled(share));
    }
    return made;
}

Vec3!float wayTo(ref const Game game, BlockSpot from, BlockSpot to) {
    Vec3!float way = ZERO_VECTOR;
    foreach (side, direction; DIRECTIONS) {
        Maybe!BlockSpot beside = spotBeside(game, from, side);
        if (beside.exists && beside.value == to) {
            way = ZERO_VECTOR;
            way[direction.axis] = direction.sign;
        }
    }
    return way;
}
