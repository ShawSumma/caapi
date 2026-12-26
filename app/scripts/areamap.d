module app.scripts.areamap;

import core.stdc.math : acos, fabs, sqrt;
import app.script : Script;
import app.scripts.areapaths : CAVES_AREA, COPY_ROOM_AREA, LIBRARY_AREA, SETTLED_SECONDS, STACKS_AREA, WILD_AREA, areaOf, pathOf;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.mapkeys : chosenPlace, clickAt, keysTo, pressKey, reachedByKeys, spotActing;
import app.scripts.structure_library : CopyWell, copyRoomUnder, ensureCopyWell, stopsDownWell;
import app.scripts.tests : MENU_HEIGHT, MENU_WIDTH;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import client.drawing : Marker, ScreenPoint;
import common.character.controller : MovementMode;
import common.position : Position;
import geometry.lorentz : Point, Vec4;
import plugins.game.areas : AreaId, AreaKind, AreaPath, Crossing, Place, PlaceKind, chainOf, enterArea, hasUnseen, isFound, wayBetween;
import plugins.game.bindings : ACTIONS, Action;
import plugins.game.clicks : HudClick, Pressed, clickHud;
import plugins.game.game : Game;
import plugins.game.hud : Box, Hud, Measures;
import plugins.game.input : Controls, ENTER_KEY, MARK_HERE_KEY, REMOVE_KEY, RENAME_KEY, typeText;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.mapgraph : GridCell, MapGraph, cardOf, chipOf, choosePlace, graphOf, markHere, markPlace, placeCode, placeOfCode, renameMark, rowOf, rowOfChip, toggleLead, unmark;
import plugins.game.maplayout : Picture, cardWidth, chipWidth, pictureOf;
import plugins.game.markers : MARK_HALF, MOST_MARKER_ANGLE, buildMarkers, nearbyEyeOf;
import plugins.game.marks : MOST_MARKS, START_MARK, keepMark, route, toggleMark;
import plugins.game.ui : Act, Click, Screen, UiKind;
import plugins.game.visited : Look, Path, Route, pathsOf;

void lookedAtMap(ref Game game) {
    game.openScreen(Screen.map);
    game.closeScreen();
}

void graphView(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    Maybe!int depth;
    if (!view.isFailed) {
        depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no collating desk stands under the library's well");
    }
    if (!view.isFailed) {
        Array!Position stops;
        stopsDownWell(view, well.value, depth.value, stops);
        view.mode(MovementMode.walk);
        view.game.placeAt(stops.ptr[0], view.game.bodyExtent() + view.game.character.skin);
        view.wait(SETTLED_SECONDS);
        view.game.toggleMark();
        lookedAtMap(view.game);
        climb.followStops(view, stops.slice()[1 .. $]);
        view.wait(SETTLED_SECONDS);
        view.game.openScreen(Screen.map);
        stops.release();
    }
}

enum uint FIRST_MADE = START_MARK + 1;
enum uint SECOND_MADE = START_MARK + 2;
enum string VIEW_MARK_NAME = "foot of the well";

void markView(ref Script view) {
    graphView(view);
    if (!view.isFailed) {
        foreach (character; VIEW_MARK_NAME) {
            view.game.marks.ptr[FIRST_MADE].name.append(character);
        }
        view.game.areas.chosen = Maybe!Place.of(markPlace(FIRST_MADE));
        toggleLead(view.game, FIRST_MADE);
    }
}

void longGraphView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    longHistory(view.game);
    lookedAtMap(view.game);
    journey(view.game);
    view.game.openScreen(Screen.map);
}

void journey(ref Game game) {
    enterArea(game, pathOf(game, WILD_AREA));
    enterArea(game, pathOf(game, WILD_AREA, CAVES_AREA));
    enterArea(game, pathOf(game, WILD_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA, STACKS_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
}

enum string LONG_MARK_NAME = "the stair down past the last shelves of the stacks";
enum size_t LONG_STRIDE = 5;

void longHistory(ref Game game) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    foreach (index; 0 .. kinds.length) {
        enterArea(game, kinds.chainOf(AreaId(cast(ushort) index)));
    }
    foreach (index; 0 .. kinds.length) {
        enterArea(game, kinds.chainOf(AreaId(cast(ushort)(index * LONG_STRIDE % kinds.length))));
    }
    while (game.marks.length < MOST_MARKS) {
        game.keepMark(game.characterState.position, Maybe!AreaId.of(AreaId(cast(ushort)(game.marks.length % kinds.length))));
    }
    foreach (character; LONG_MARK_NAME) {
        game.marks.ptr[0].name.append(character);
    }
}

Place placeNamed(ref const Game game, string name) {
    return Place(areaOf(game, name).value.id, PlaceKind.area);
}

Maybe!Box spotOf(ref const Hud hud, Place place) {
    Maybe!Box found;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.act is &choosePlace && spot.action.index == placeCode(place) && !found.exists) {
            found = Maybe!Box.of(spot.box);
        }
    }
    return found;
}

Maybe!AreaId unfoundRoot(ref const Game game) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    size_t index = 0;
    while (index < kinds.length && (kinds[index].within.exists || kinds[index].under.length > 0 || isFound(game, AreaId(cast(ushort) index)))) {
        index += 1;
    }
    if (index < kinds.length) {
        return Maybe!AreaId.of(AreaId(cast(ushort) index));
    } else {
        return Maybe!AreaId.init;
    }
}

immutable uint[2][2] GRAPH_SIZES = [[1280, 720], [640, 360]];

bool isNextTo(GridCell one, GridCell other) {
    int across = one.column - other.column;
    int down = one.line - other.line;
    return (across != 0 || down != 0) && across * across <= 1 && down * down <= 1;
}

Array!Box cardBoxes(ref Script world, ref Hud hud) {
    MapGraph graph = graphOf(world.game);
    Measures kept = hud.zoomTo(hud.panning.zoom.value);
    Picture picture = pictureOf(hud, world.game, graph, hud.panning.box, hud.panning.by);
    hud.restore(kept);
    Array!Box boxes;
    foreach (ref shape; picture.cards.slice()) {
        boxes.append(shape.box);
    }
    picture.release();
    graph.release();
    return boxes;
}

void layout(ref Script world) {
    world.defaultWorld();
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA));
    world.game.openScreen(Screen.map);
    hud.build(world.game, controls, GRAPH_SIZES[0][0], GRAPH_SIZES[0][1]);
    Array!Box lone = cardBoxes(world, hud);
    Box pane = hud.panning.box;
    MapGraph found = graphOf(world.game);
    float wanted = cardWidth(hud, world.game, found);
    found.release();
    float drawn = 0;
    if (lone.length > 0) {
        drawn = lone.ptr[0].w;
    }
    bool wide = lone.length == 1 && hud.panning.zoom.value == 1 && drawn == wanted && drawn <= pane.w;
    bool shown = spotOf(hud, placeNamed(world.game, STACKS_AREA)).exists && spotOf(hud, placeNamed(world.game, COPY_ROOM_AREA)).exists;
    world.claim(Topic.screens, "A map that fits opens at its full size: the library alone on the map, at 1280x720, is drawn unshrunk, as wide as its longest row, within the pane, and shows its rooms.", wide && shown, Measure.of("card width", drawn), Measure.of("its longest row", wanted), Measure.of("pane width", pane.w), Measure.of("zoom", hud.panning.zoom.value));
    lone.release();
    world.game.closeScreen();
    world.game.areas.forget();
    world.game.areas.leave();
    enterArea(world.game, pathOf(world.game, WILD_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
    MapGraph before = graphOf(world.game);
    Maybe!AreaId other = unfoundRoot(world.game);
    world.check(other.exists, "every place that is not a room or a layer was found already");
    if (!world.isFailed) {
        enterArea(world.game, pathOf(world.game, WILD_AREA, CAVES_AREA));
        enterArea(world.game, pathOf(world.game, LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
        AreaPath alone;
        alone.add(other.value);
        enterArea(world.game, alone);
        MapGraph after = graphOf(world.game);
        uint kept = 0;
        foreach (index, ref card; before.cards.slice()) {
            MaybeIndex!uint now = cardOf(after.cards.slice(), card.area);
            if (now.exists && after.cards.ptr[now.value].cell == card.cell) {
                kept += 1;
            }
        }
        MaybeIndex!uint caves = rowOf(after.rows.slice(), areaOf(world.game, CAVES_AREA).value);
        MaybeIndex!uint copy = rowOf(after.rows.slice(), areaOf(world.game, COPY_ROOM_AREA).value);
        MaybeIndex!uint library = cardOf(after.cards.slice(), areaOf(world.game, LIBRARY_AREA).value);
        MaybeIndex!uint added = cardOf(after.cards.slice(), other.value);
        bool rooms = caves.exists && after.rows.ptr[caves.value].card == cardOf(after.cards.slice(), areaOf(world.game, WILD_AREA).value).value && after.rows.ptr[caves.value].depth == 1 && copy.exists && after.rows.ptr[copy.value].card == library.value && after.rows.ptr[copy.value].depth == 2;
        bool beside = added.exists && isNextTo(after.cards.ptr[added.value].cell, after.cards.ptr[library.value].cell);
        world.claim(Topic.screens, "The map is a graph whose cards stay put: each place that holds rooms is a card, its rooms rows inside it in the order found and indented by how deep they lie, and a place found later takes a free cell beside the card of the place it was reached from, while every card already drawn keeps its cell.", rooms && beside && kept == before.cards.length && after.cards.length == before.cards.length + 1, Measure.of("cards before", before.cards.length), Measure.of("cards after", after.cards.length), Measure.of("kept their cell", kept), Measure.of("new card beside the library", beside));
        after.release();
    }
    before.release();
    hud.release();
}

size_t nodeCount(ref const Game game) {
    return game.areas.found.length + game.marks.length;
}

bool isThrough(Box box, ScreenPoint from, ScreenPoint to) {
    return higherOf(from.x, to.x) > box.x && lowerOf(from.x, to.x) < box.x + box.w && higherOf(from.y, to.y) > box.y && lowerOf(from.y, to.y) < box.y + box.h;
}

bool isOnSide(ref const Picture picture, uint line, ScreenPoint point) {
    Box card = picture.cards.ptr[picture.lines.ptr[line].card].box;
    float top = picture.lines.ptr[line].top;
    return (point.x == card.x || point.x == card.x + card.w) && point.y >= top && point.y <= top + picture.sizes.rowH;
}

bool isAtRow(ref const Picture picture, uint line, ScreenPoint point) {
    Box card = picture.cards.ptr[picture.lines.ptr[line].card].box;
    float top = picture.lines.ptr[line].top;
    return point.x > card.x && point.x < card.x + card.w && point.y >= top && point.y <= top + picture.sizes.rowH;
}

bool isEnded(ref const Picture picture, ref const Path path, uint near, uint far) {
    final switch (path.route) {
        case Route.between:
            return isOnSide(picture, near, path.points[0]) && isOnSide(picture, far, path.points[path.count - 1]);
        case Route.inside:
            ScreenPoint first = path.points[0];
            ScreenPoint last = path.points[path.count - 1];
            return (isAtRow(picture, near, first) && isAtRow(picture, far, last)) || (isAtRow(picture, far, first) && isAtRow(picture, near, last));
    }
}

struct Drawn {
    uint crossings;
    uint inside;
    uint ways;
    uint through;
    uint ended;
}

Drawn drawnOf(ref Script world, ref Hud hud) {
    MapGraph graph = graphOf(world.game);
    Measures kept = hud.zoomTo(hud.panning.zoom.value);
    Picture picture = pictureOf(hud, world.game, graph, hud.panning.box, hud.panning.by);
    Array!Path paths;
    pathsOf(hud, world.game, graph, picture, paths);
    hud.restore(kept);
    Drawn drawn;
    foreach (ref path; paths.slice()) {
        drawn.crossings += 1;
        if (path.route == Route.inside) {
            drawn.inside += 1;
        }
        if (path.look == Look.way) {
            drawn.ways += 1;
        }
        foreach (k; 1 .. path.count) {
            foreach (index, ref shape; picture.cards.slice()) {
                Box inside = Box(shape.box.x + 1, shape.box.y + 1, shape.box.w - 2, shape.box.h - 2);
                if (!(path.route == Route.inside && path.card == index) && isThrough(inside, path.points[k - 1], path.points[k])) {
                    drawn.through += 1;
                }
            }
        }
        const(Crossing)* crossing = &world.game.areas.crossings.ptr[path.crossing];
        uint near = picture.standIn.ptr[rowOf(graph.rows.slice(), crossing.near).value];
        uint far = picture.standIn.ptr[rowOf(graph.rows.slice(), crossing.far).value];
        if (isEnded(picture, path, near, far)) {
            drawn.ended += 1;
        }
    }
    paths.release();
    picture.release();
    graph.release();
    return drawn;
}

enum float DRAGGED_ACROSS = 30;
enum float DRAGGED_DOWN = 20;
enum float ZOOM_SLACK = 2;

void view(ref Script world) {
    world.defaultWorld();
    journey(world.game);
    world.game.keepMark(world.game.characterState.position, Maybe!AreaId.of(areaOf(world.game, COPY_ROOM_AREA).value));
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    bool waiting = hasUnseen(world.game);
    pressKey(world, controls, ACTIONS[Action.map].key);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool opened = world.game.screen == Screen.map && !hasUnseen(world.game) && chosenPlace(world) == placeNamed(world.game, COPY_ROOM_AREA) && spotOf(hud, placeNamed(world.game, COPY_ROOM_AREA)).exists;
    world.claim(Topic.screens, "The map key opens the map and clears the note of something new on the HUD; the place the body is in is the one chosen.", waiting && opened);
    showsCrossings(world, hud);
    choosesByKeys(world, controls);
    choosesByClicks(world, hud, controls);
    movesUnderMouse(world, hud, controls);
    pressKey(world, controls, ACTIONS[Action.map].key);
    world.claim(Topic.screens, "The map key closes the map again, and nothing new waits unseen.", world.game.screen == Screen.none && !hasUnseen(world.game));
    hud.release();
}

void showsCrossings(ref Script world, ref Hud hud) {
    MapGraph graph = graphOf(world.game);
    Drawn drawn = drawnOf(world, hud);
    MaybeIndex!uint chip = chipOf(graph, FIRST_MADE);
    bool marked = chip.exists && rowOfChip(graph, chip.value) == rowOf(graph.rows.slice(), areaOf(world.game, COPY_ROOM_AREA).value);
    world.claim(Topic.screens, "The map draws each crossing walked: between two cards as a line between the rows of its two places, leaving and entering each card at its edge and running through no other card, and between rooms of one card inside that card, from row to row in their indent; the way from the copy room back to the first place found, copy room, stacks, library, wild ground, stands out with nothing pressed; and a mark stands on the row of the place it was made in.", drawn.crossings == world.game.areas.crossings.length && drawn.ended == drawn.crossings && drawn.through == 0 && drawn.inside == 3 && drawn.ways == 3 && graph.way.length == 4 && marked, Measure.of("crossings walked", world.game.areas.crossings.length), Measure.of("lines drawn", drawn.crossings), Measure.of("inside one card", drawn.inside), Measure.of("ending on their rows", drawn.ended), Measure.of("segments through a card", drawn.through), Measure.of("lines of the way", drawn.ways), Measure.of("mark on the copy room's row", marked));
    graph.release();
}

void choosesByKeys(ref Script world, ref Controls controls) {
    pressKey(world, controls, "Up");
    bool upOne = chosenPlace(world) == placeNamed(world.game, STACKS_AREA);
    pressKey(world, controls, ACTIONS[Action.forward].key);
    bool upTwo = chosenPlace(world) == placeNamed(world.game, LIBRARY_AREA);
    pressKey(world, controls, "Down");
    bool down = chosenPlace(world) == placeNamed(world.game, STACKS_AREA);
    pressKey(world, controls, ACTIONS[Action.back].key);
    pressKey(world, controls, "Right");
    bool toMark = chosenPlace(world) == markPlace(FIRST_MADE);
    pressKey(world, controls, "Left");
    bool back = chosenPlace(world) == placeNamed(world.game, COPY_ROOM_AREA);
    size_t reached = reachedByKeys(world, controls);
    world.claim(Topic.screens, "On the map the movement and look keys move the choice to the nearest thing that way: up and down go through the rows of a card, right from a row to its mark and left back; and from the place the body is in every place and mark on the map is reached by those keys.", upOne && upTwo && down && toMark && back && reached == nodeCount(world.game), Measure.of("places and marks", nodeCount(world.game)), Measure.of("reached by keys", reached));
    pressKey(world, controls, "Up");
    pressKey(world, controls, "Up");
    pressKey(world, controls, ENTER_KEY);
    Array!AreaId way;
    bool joined = wayBetween(world.game, areaOf(world.game, COPY_ROOM_AREA).value, areaOf(world.game, LIBRARY_AREA).value, way);
    way.release();
    world.claim(Topic.screens, "Enter shows the way from the place the body is in to the chosen place: chosen the library from the copy room, the way shown leads there.", world.game.areas.target == Maybe!Place.of(placeNamed(world.game, LIBRARY_AREA)) && joined);
}

void choosesByClicks(ref Script world, ref Hud hud, ref Controls controls) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint targets = 0;
    uint matched = 0;
    Box map = hud.panning.box;
    foreach (index; 0 .. hud.hotspots.length) {
        if (hud.hotspots.ptr[index].action.act is &choosePlace && map.holds(ScreenPoint(hud.hotspots.ptr[index].box.x, hud.hotspots.ptr[index].box.y))) {
            targets += 1;
            Place meant = placeOfCode(hud.hotspots.ptr[index].action.index);
            clickAt(world, hud, controls, hud.hotspots.ptr[index].box);
            if (chosenPlace(world) == meant) {
                matched += 1;
            }
        }
    }
    world.claim(Topic.screens, "Each card, row and mark of the map is a click target where it is drawn: a click in the middle of each chooses its own place or mark.", targets == nodeCount(world.game) && matched == targets, Measure.of("places and marks", nodeCount(world.game)), Measure.of("click targets", targets), Measure.of("chose their own", matched));
}

void movesUnderMouse(ref Script world, ref Hud hud, ref Controls controls) {
    world.game.areas.chosen = Maybe!Place.of(placeNamed(world.game, WILD_AREA));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box title = spotOf(hud, placeNamed(world.game, LIBRARY_AREA)).value;
    Box area = hud.panning.box;
    hud.pointAt(area.x + 1, area.y + 1);
    bool bare = !hud.actionAt().exists;
    clickHud(world.game, hud, controls, HudClick(Pressed.button, Click.primary));
    hud.pointAt(area.x + 1 + DRAGGED_ACROSS, area.y + 1 + DRAGGED_DOWN);
    hud.letGo();
    hud.pointAt(area.x + 1, area.y + 1);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box dragged = spotOf(hud, placeNamed(world.game, LIBRARY_AREA)).value;
    clickHud(world.game, hud, controls, HudClick(Pressed.wheelBack, Click.primary));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box wheeled = spotOf(hud, placeNamed(world.game, LIBRARY_AREA)).value;
    bool moved = dragged.x == title.x + DRAGGED_ACROSS && dragged.y == title.y + DRAGGED_DOWN;
    clickHud(world.game, hud, controls, HudClick(Pressed.wheelAhead, Click.primary));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box returned = spotOf(hud, placeNamed(world.game, LIBRARY_AREA)).value;
    bool zoomed = wheeled.w > dragged.w && wheeled.h > dragged.h && fabs(returned.w - dragged.w) <= ZOOM_SLACK && fabs(returned.x - dragged.x) <= ZOOM_SLACK && fabs(returned.y - dragged.y) <= ZOOM_SLACK;
    world.claim(Topic.screens, "The map moves under the mouse: dragged from a bare spot, every card follows the pointer, and the wheel zooms: turned back it draws the cards larger, and turned ahead again it draws them as they were.", bare && moved && zoomed, Measure.of("dragged across", dragged.x - title.x), Measure.of("dragged down", dragged.y - title.y), Measure.of("row width", dragged.w), Measure.of("zoomed in", wheeled.w), Measure.of("zoomed back", returned.w));
}

Maybe!Box spotFor(ref const Hud hud, UiKind kind) {
    Maybe!Box found;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind && !found.exists) {
            found = Maybe!Box.of(spot.box);
        }
    }
    return found;
}

enum string KEYED_MARK_NAME = "the oak by the start";
enum string CLICKED_MARK_NAME = "the second oak";
enum float MARKS_APART = 0.5f;

void moveApart(ref Script world) {
    world.mode(MovementMode.noclip);
    world.press(MARKS_APART / walk.NOCLIP_SPEED, Key.forward);
    world.wait(SETTLED_SECONDS);
}

bool isMarkOnRow(ref Script world, uint mark) {
    MapGraph graph = graphOf(world.game);
    MaybeIndex!uint chip = chipOf(graph, mark);
    Maybe!AreaId area = world.game.marks.ptr[mark].area;
    bool onRow = chip.exists && area.exists && area == world.game.areas.current.leaf() && rowOfChip(graph, chip.value) == rowOf(graph.rows.slice(), area.value);
    graph.release();
    return onRow;
}

void typeMarkName(ref Script world, string name) {
    foreach (character; name) {
        typeText(world.game, character);
    }
}

bool isShownNamed(ref Script world, ref Hud hud, ref Controls controls, uint mark) {
    hud.build(world.game, controls, GRAPH_SIZES[0][0], GRAPH_SIZES[0][1]);
    Maybe!Box chip = spotOf(hud, markPlace(mark));
    return chip.exists && chip.value.w > chipWidth(hud);
}

void marksByKeys(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    pressKey(world, controls, ACTIONS[Action.map].key);
    bool opened = world.game.screen == Screen.map;
    pressKey(world, controls, MARK_HERE_KEY);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool first = world.game.marks.length == 2 && chosenPlace(world) == markPlace(FIRST_MADE) && isMarkOnRow(world, FIRST_MADE) && spotOf(hud, markPlace(FIRST_MADE)).exists;
    pressKey(world, controls, ACTIONS[Action.map].key);
    bool closed = world.game.screen == Screen.none;
    moveApart(world);
    pressKey(world, controls, ACTIONS[Action.map].key);
    pressKey(world, controls, MARK_HERE_KEY);
    bool second = world.game.marks.length == 3 && chosenPlace(world) == markPlace(SECOND_MADE) && isMarkOnRow(world, SECOND_MADE);
    world.claim(Topic.screens, "The map is where marks are made: the map key opens it, space marks where the body stands, and the new mark appears at once on the row of the place it was made in and is the one chosen; made again after walking on, a second mark does the same.", opened && first && closed && second, Measure.of("marks", world.game.marks.length));
    uint pressed = keysTo(world, controls, markPlace(FIRST_MADE));
    bool chose = chosenPlace(world) == markPlace(FIRST_MADE);
    pressKey(world, controls, ENTER_KEY);
    bool led = world.game.leading == MaybeIndex!uint.of(FIRST_MADE) && world.game.route().exists && world.game.areas.target == Maybe!Place.of(markPlace(FIRST_MADE));
    world.claim(Topic.navigation, "Enter on a chosen mark leads to it: the compass needle points at the mark and the way to its place is the one the map shows, both from one key.", chose && led, Measure.of("keys pressed to choose it", pressed), Measure.of("chosen", chose), Measure.of("led there", led));
    pressKey(world, controls, RENAME_KEY);
    bool naming = world.game.naming.exists;
    typeMarkName(world, KEYED_MARK_NAME);
    pressKey(world, controls, ENTER_KEY);
    bool named = !world.game.naming.exists && world.game.marks.ptr[FIRST_MADE].name.slice() == KEYED_MARK_NAME && world.game.screen == Screen.map;
    bool shown = isShownNamed(world, hud, controls, FIRST_MADE);
    world.claim(Topic.screens, "The rename key names the chosen mark: typed and kept with Enter, the map stays open and the mark's chip on its card shows the name.", naming && named && shown, Measure.of("name", world.game.marks.ptr[FIRST_MADE].name.slice()), Measure.of("chip shows the name", shown));
    keysTo(world, controls, markPlace(SECOND_MADE));
    pressKey(world, controls, REMOVE_KEY);
    bool removed = world.game.marks.length == 2 && world.game.marks.ptr[FIRST_MADE].name.slice() == KEYED_MARK_NAME && world.game.leading == MaybeIndex!uint.of(FIRST_MADE);
    world.claim(Topic.screens, "The remove key takes the chosen mark away: after one press the chosen one is gone and the other keeps its name and lead.", removed, Measure.of("marks after the press", world.game.marks.length));
    pressKey(world, controls, ACTIONS[Action.map].key);
    world.check(world.game.screen == Screen.none, "the map key did not close the map");
    hud.release();
}

enum string TYPED_MARK_NAME = "oak";

void typeKey(ref Script world, ref Controls controls, const(char)[] name, Maybe!char typed) {
    if (typed.exists) {
        typeText(world.game, typed.value);
    }
    controls.keyDown(world.game, name, KeyStroke.first);
    controls.keyUp(world.game, name);
}

void renameTyped(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    typeKey(world, controls, ACTIONS[Action.map].key, Maybe!char.of('m'));
    typeKey(world, controls, MARK_HERE_KEY, Maybe!char.of(' '));
    typeKey(world, controls, RENAME_KEY, Maybe!char.of('n'));
    bool opened = world.game.naming.exists;
    size_t typedFirst = 0;
    if (opened) {
        typedFirst = world.game.naming.value.text.length;
    }
    foreach (character; TYPED_MARK_NAME) {
        char[1] key = [character];
        typeKey(world, controls, key[], Maybe!char.of(character));
    }
    typeKey(world, controls, ENTER_KEY, Maybe!char.init);
    const(char)[] name = "";
    if (world.game.marks.length > FIRST_MADE) {
        name = world.game.marks.ptr[FIRST_MADE].name.slice();
    }
    world.claim(Topic.screens, "A key reaches the game with the character it types, the character first: on the map the map key, space and the rename key type nothing into a name; the rename key opens the chosen mark's name empty, the letters typed after it are the name, and Enter keeps it.", opened && typedFirst == 0 && name == TYPED_MARK_NAME && world.game.screen == Screen.map, Measure.of("name kept", name), Measure.of("characters in the name as it opened", typedFirst));
}

enum float MARK_AWAY = 2;

double seenApart(Point!double eye, Point!double one, Point!double other) {
    Vec4!double toOne = one.v + eye.v * one.v.minkowski(eye.v);
    Vec4!double toOther = other.v + eye.v * other.v.minkowski(eye.v);
    return acos(clamped(toOne.minkowski(toOther) / sqrt(toOne.minkowski(toOne) * toOther.minkowski(toOther)), -1.0, 1.0));
}

Point!double drawnPoint(ref const Marker marker, float x, float y, float z) {
    return (marker.frame * Vec4!float([x, y, z, 1])).as!double().toPoint();
}

double seenSpread(ref Script world, ref const Marker marker) {
    Point!double eye = nearbyEyeOf(world.game.world).as!double();
    Point!double center = drawnPoint(marker, (marker.low.x + marker.high.x) / 2, (marker.low.y + marker.high.y) / 2, (marker.low.z + marker.high.z) / 2);
    double widest = 0;
    foreach (x; [marker.low.x, marker.high.x]) {
        foreach (y; [marker.low.y, marker.high.y]) {
            foreach (z; [marker.low.z, marker.high.z]) {
                widest = higherOf(widest, seenApart(eye, center, drawnPoint(marker, x, y, z)));
            }
        }
    }
    return widest;
}

Maybe!Marker lastMarker(ref Script world, ref Hud hud) {
    hud.buildMarkers(world.game);
    if (hud.markers.length > 0) {
        return Maybe!Marker.of(hud.markers.ptr[hud.markers.length - 1]);
    } else {
        return Maybe!Marker.init;
    }
}

void markGivesWay(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.live();
    world.wait(SETTLED_SECONDS);
    world.check(world.game.world.cameraNearbyIndex().exists, "the camera's node is not in the nearby set after %.1f seconds", SETTLED_SECONDS);
    if (!world.isFailed) {
        Hud hud;
        world.game.toggleMark();
        Maybe!Marker standing = lastMarker(world, hud);
        double near = PI;
        if (standing.exists) {
            near = seenSpread(world, standing.value);
        }
        world.mode(MovementMode.noclip);
        world.press(MARK_AWAY / walk.NOCLIP_SPEED, Key.forward);
        world.wait(SETTLED_SECONDS);
        Maybe!Marker away = lastMarker(world, hud);
        double far = 0;
        bool whole = false;
        if (away.exists) {
            far = seenSpread(world, away.value);
            whole = away.value.high.x == MARK_HALF && away.value.low.x == -MARK_HALF;
        }
        double most = MOST_MARKER_ANGLE.value * (1 + 1e-3);
        world.claim(Topic.screens, "A marker gives way to the eye and keeps its size from afar: standing where a mark was just made, every corner of its drawn box lies within five degrees of its center as seen from the eye; two units away the mark is drawn whole.", standing.exists && near <= most && whole, Measure.of("mark stood on, degrees from center to corner", near / RADIANS_PER_DEGREE), Measure.of("mark two units away, degrees", far / RADIANS_PER_DEGREE), Measure.of("drawn whole there", whole));
        hud.release();
    }
}

bool clickActing(ref Script world, ref Hud hud, ref Controls controls, Act act, uint index) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box button = spotActing(hud, act, index);
    if (button.exists) {
        clickAt(world, hud, controls, button.value);
    }
    return button.exists;
}

bool clickChosen(ref Script world, ref Hud hud, ref Controls controls, Place place) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box chip = spotOf(hud, place);
    if (chip.exists) {
        clickAt(world, hud, controls, chip.value);
    }
    return chip.exists && chosenPlace(world) == place;
}

bool clickClose(ref Script world, ref Hud hud, ref Controls controls) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box close = spotFor(hud, UiKind.close);
    if (close.exists) {
        clickAt(world, hud, controls, close.value);
    }
    return world.game.screen == Screen.none;
}

void marksByMouse(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    pressKey(world, controls, ACTIONS[Action.map].key);
    bool clicked = clickActing(world, hud, controls, &markHere, 0);
    bool first = world.game.marks.length == 2 && chosenPlace(world) == markPlace(FIRST_MADE) && isMarkOnRow(world, FIRST_MADE);
    bool closed = clickClose(world, hud, controls);
    moveApart(world);
    pressKey(world, controls, ACTIONS[Action.map].key);
    clicked = clicked && clickActing(world, hud, controls, &markHere, 0);
    bool second = world.game.marks.length == 3 && chosenPlace(world) == markPlace(SECOND_MADE) && isMarkOnRow(world, SECOND_MADE);
    world.claim(Topic.screens, "Marks are made by mouse on the map: a click on Mark where you stand puts a mark on the row of the place the body is in and chooses it, and the close button closes the map.", clicked && first && closed && second, Measure.of("marks", world.game.marks.length));
    bool chose = clickChosen(world, hud, controls, markPlace(FIRST_MADE));
    bool lead = clickActing(world, hud, controls, &toggleLead, FIRST_MADE);
    bool led = world.game.leading == MaybeIndex!uint.of(FIRST_MADE) && world.game.areas.target == Maybe!Place.of(markPlace(FIRST_MADE));
    bool renamed = clickActing(world, hud, controls, &renameMark, FIRST_MADE) && world.game.naming.exists;
    typeMarkName(world, CLICKED_MARK_NAME);
    pressKey(world, controls, ENTER_KEY);
    bool named = world.game.marks.ptr[FIRST_MADE].name.slice() == CLICKED_MARK_NAME && isShownNamed(world, hud, controls, FIRST_MADE);
    world.claim(Topic.screens, "A mark is chosen, led to and renamed by mouse: a click on its chip chooses it, its Show the way button leads the needle and shows the way, and its Rename button takes a typed name that the chip then shows.", chose && lead && led && renamed && named, Measure.of("chosen", chose), Measure.of("led", led), Measure.of("named", named));
    bool other = clickChosen(world, hud, controls, markPlace(SECOND_MADE));
    bool removed = clickActing(world, hud, controls, &unmark, SECOND_MADE) && world.game.marks.length == 2 && world.game.marks.ptr[FIRST_MADE].name.slice() == CLICKED_MARK_NAME;
    world.claim(Topic.screens, "A mark is deleted by mouse: a click on its delete button takes it away, and the other marks stay.", other && removed, Measure.of("marks", world.game.marks.length));
    world.check(clickClose(world, hud, controls), "the close button did not close the map");
    hud.release();
}

void lines(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    longHistory(world.game);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    world.game.openScreen(Screen.map);
    uint drawnCrossings = 0;
    uint ended = 0;
    uint through = 0;
    foreach (size; GRAPH_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        Drawn drawn = drawnOf(world, hud);
        drawnCrossings += drawn.crossings;
        ended += drawn.ended;
        through += drawn.through;
    }
    size_t reached = reachedByKeys(world, controls);
    world.claim(Topic.screens, "With a long history on the map, at 1280x720 and 640x360, every line leaves and enters its cards at the edges of its rows and none runs through a card, and every place and mark is reached by the movement keys.", ended == drawnCrossings && through == 0 && drawnCrossings > 0 && reached == nodeCount(world.game), Measure.of("crossings", world.game.areas.crossings.length), Measure.of("lines drawn at both sizes", drawnCrossings), Measure.of("ending on their rows' edges", ended), Measure.of("segments through a card", through), Measure.of("places and marks", nodeCount(world.game)), Measure.of("reached by keys", reached));
    hud.release();
}
