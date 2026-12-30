module plugins.canopy.houses;

import common.material : Material;
import common.worldgen.site : Span;
import plugins.canopy.plan : Islet, Materials, Timber, Use;
import plugins.turtle.turtle : Facing, SIDES, Turtle, at, boxOf, facingOf, higherOf, middleCell, mixed, rimBoxes, width;

enum int STORY_TALL = 5;
enum int DOOR_TALL = 3;
enum int EAVES = 1;
enum int WINDOW_LOW = 2;
enum int WINDOW_TALL = 2;
enum uint STORIES_OF_LOOKOUT = 3;
enum int LAMP_AT = 4;
enum ulong SIDE_SALT = 0x5349_4445;
enum ulong SHAPE_SALT = 0x5348_4150;
enum ulong TIMBER_SALT = 0x5449_4D42;
enum ulong ROOF_SALT = 0x524F_4F46;

enum Roof : ubyte {
    gable,
    hip,
    terrace,
}

struct Shape {
    int halfX;
    int halfY;
    int stories;
    Roof roof;
}

struct House {
    Facing facing;
    int floor;
    Shape shape;
    Timber timber;
    ulong hash;

    Turtle frame() const {
        return cast(Turtle) facing.frame;
    }

    Span xs() const {
        return facing.xs;
    }

    Span ys() const {
        return facing.ys;
    }

    Span insideX() const {
        return Span(facing.xs.low + 1, facing.xs.high - 1);
    }

    Span insideY() const {
        return Span(facing.ys.low + 1, facing.ys.high - 1);
    }

    int storyFloor(int story) const {
        return floor + story * STORY_TALL;
    }

    int top() const {
        return storyFloor(shape.stories);
    }
}

Shape shapeOf(Use use, ulong hash) {
    int longer = cast(int)(mixed(hash, SHAPE_SALT) % 2);
    Roof roof = cast(Roof)(mixed(hash, ROOF_SALT) % 2);
    final switch (use) {
        case Use.landing:
        case Use.grove:
        case Use.garden:
        case Use.pond:
            return Shape.init;
        case Use.cottage:
            return Shape(4, 3 + longer, 1, roof);
        case Use.lodge:
            return Shape(5, 4, 2, roof);
        case Use.lookout:
            return Shape(3, 3, STORIES_OF_LOOKOUT, Roof.terrace);
        case Use.nursery:
            return Shape(4 + longer, 4, 1, Roof.gable);
        case Use.workshop:
            return Shape(4 + longer, 4, 1, Roof.hip);
        case Use.study:
            return Shape(4, 4, 2, Roof.hip);
    }
}

void building(Turtle tower, ref const Islet islet, ref const Materials materials) {
    Shape shape = shapeOf(islet.use, islet.hash);
    Facing facing = facingOf(tower, Span(-shape.halfX, shape.halfX), Span(-shape.halfY, shape.halfY), SIDES[mixed(islet.hash, SIDE_SALT) % SIDES.length]);
    House house = House(facing, islet.top, shape, materials.timbers.items[mixed(islet.hash, TIMBER_SALT) % materials.timbers.count], islet.hash);
    Material wall = house.timber.wall;
    if (islet.use == Use.nursery) {
        wall = materials.pane;
        house.timber.roof = materials.pane;
    }
    shell(house, wall, materials);
    roofed(house, materials);
    foreach (story; 1 .. shape.stories) {
        upperFloor(house, story, materials);
    }
    if (shape.stories > 1 || shape.roof == Roof.terrace) {
        climb(house, materials);
    }
    furnished(house, islet.use, materials);
}

void shell(ref const House house, Material wall, ref const Materials materials) {
    Turtle frame = house.frame();
    frame.paint(materials.plank, boxOf(house.xs(), house.ys(), at(house.floor)));
    frame.paint(Material.none, boxOf(house.xs(), house.ys(), Span(house.floor + 1, house.top() + STORY_TALL)));
    foreach (box; rimBoxes(house.xs(), house.ys(), Span(house.floor + 1, house.top()))) {
        frame.paint(wall, box);
    }
    foreach (story; 0 .. house.shape.stories) {
        int low = house.storyFloor(story);
        foreach (box; rimBoxes(house.xs(), house.ys(), at(low + STORY_TALL))) {
            frame.paint(house.timber.post, box);
        }
        windows(house, low + WINDOW_LOW, materials.pane);
    }
    int[2] cornersX = [house.xs().low, house.xs().high];
    int[2] cornersY = [house.ys().low, house.ys().high];
    foreach (x; cornersX) {
        foreach (y; cornersY) {
            frame.paint(house.timber.post, boxOf(at(x), at(y), Span(house.floor + 1, house.top())));
        }
    }
    int door = middleCell(house.xs());
    frame.paint(materials.door, boxOf(at(door), at(house.ys().low), Span(house.floor + 1, house.floor + DOOR_TALL)));
    frame.paint(materials.plank, boxOf(Span(door - 1, door + 1), at(house.ys().low - 1), at(house.floor)));
    frame.paint(materials.lantern, boxOf(at(door + 1), at(house.ys().low - 1), at(house.floor + LAMP_AT)));
}

void windows(ref const House house, int sill, Material pane) {
    Turtle frame = house.frame();
    Span tall = Span(sill, sill + WINDOW_TALL - 1);
    int middleX = middleCell(house.xs());
    int middleY = middleCell(house.ys());
    frame.paint(pane, boxOf(Span(middleX - 1, middleX + 1), at(house.ys().high), tall));
    frame.paint(pane, boxOf(at(house.xs().low), Span(middleY - 1, middleY + 1), tall));
    frame.paint(pane, boxOf(at(house.xs().high), Span(middleY - 1, middleY + 1), tall));
    if (sill > house.floor + WINDOW_LOW) {
        frame.paint(pane, boxOf(Span(middleX - 1, middleX + 1), at(house.ys().low), tall));
    } else {
        frame.paint(pane, boxOf(at(house.xs().low + 1), at(house.ys().low), tall));
        frame.paint(pane, boxOf(at(house.xs().high - 1), at(house.ys().low), tall));
    }
}

void roofed(ref const House house, ref const Materials materials) {
    Turtle frame = house.frame();
    int top = house.top();
    final switch (house.shape.roof) {
        case Roof.gable:
            Span along = Span(house.xs().low - EAVES, house.xs().high + EAVES);
            int rise = 0;
            while (house.ys().low - EAVES + rise <= house.ys().high + EAVES - rise) {
                Span across = Span(house.ys().low - EAVES + rise, house.ys().high + EAVES - rise);
                frame.paint(house.timber.roof, boxOf(along, at(across.low), Span(top + rise, top + rise + 1)));
                frame.paint(house.timber.roof, boxOf(along, at(across.high), Span(top + rise, top + rise + 1)));
                if (across.low + 1 < across.high && rise > 0) {
                    frame.paint(house.timber.wall, boxOf(at(house.xs().low), Span(across.low + 1, across.high - 1), at(top + rise)));
                    frame.paint(house.timber.wall, boxOf(at(house.xs().high), Span(across.low + 1, across.high - 1), at(top + rise)));
                }
                rise += 1;
            }
            break;
        case Roof.hip:
            int rise = 0;
            while (house.ys().low - EAVES + rise <= house.ys().high + EAVES - rise && house.xs().low - EAVES + rise <= house.xs().high + EAVES - rise) {
                Span across = Span(house.ys().low - EAVES + rise, house.ys().high + EAVES - rise);
                Span along = Span(house.xs().low - EAVES + rise, house.xs().high + EAVES - rise);
                if (width(across) > 2 && width(along) > 2) {
                    foreach (box; rimBoxes(along, across, Span(top + rise, top + rise + 1))) {
                        frame.paint(house.timber.roof, box);
                    }
                } else {
                    frame.paint(house.timber.roof, boxOf(along, across, Span(top + rise, top + rise + 1)));
                }
                rise += 1;
            }
            break;
        case Roof.terrace:
            Span wideX = Span(house.xs().low - EAVES, house.xs().high + EAVES);
            Span wideY = Span(house.ys().low - EAVES, house.ys().high + EAVES);
            frame.paint(materials.plank, boxOf(wideX, wideY, at(top)));
            foreach (box; rimBoxes(wideX, wideY, at(top + 1))) {
                frame.paint(house.timber.post, box);
            }
            break;
    }
}

void upperFloor(ref const House house, int story, ref const Materials materials) {
    house.frame().paint(materials.plank, boxOf(house.insideX(), house.insideY(), at(house.storyFloor(story))));
}

void climb(ref const House house, ref const Materials materials) {
    int highest = house.top() - 1;
    if (house.shape.roof == Roof.terrace) {
        highest = house.top() + 1;
    } else {
        highest = house.storyFloor(house.shape.stories - 1) + 1;
    }
    Turtle frame = house.frame();
    int x = house.insideX().low;
    int y = house.insideY().high;
    frame.paint(Material.none, boxOf(Span(x, x + 1), Span(y - 1, y), Span(house.floor + 1, highest)));
    frame.paint(materials.vine, boxOf(at(x), at(y), Span(house.floor + 1, highest)));
}

void furnished(ref const House house, Use use, ref const Materials materials) {
    Turtle frame = house.frame();
    int right = house.insideX().high;
    int left = house.insideX().low;
    int front = house.insideY().low;
    int back = house.insideY().high;
    int low = house.floor + 1;
    final switch (use) {
        case Use.landing:
        case Use.grove:
        case Use.garden:
        case Use.pond:
            break;
        case Use.cottage:
            homely(house, low, materials);
            frame.paint(materials.chest, boxOf(at(left), at(back), at(low)));
            break;
        case Use.lodge:
            int upper = house.storyFloor(1) + 1;
            frame.paint(materials.shelf, boxOf(Span(-1, 1), Span(-1, 0), at(low)));
            frame.paint(materials.seat, boxOf(Span(-1, 1), at(-2), at(low)));
            frame.paint(materials.seat, boxOf(Span(-1, 1), at(1), at(low)));
            frame.paint(materials.furnace, boxOf(at(right), at(back), at(low)));
            frame.paint(materials.stone, boxOf(at(right), at(back), Span(low + 1, house.storyFloor(1) - 1)));
            homely(house, upper, materials);
            frame.paint(materials.chest, boxOf(at(right), at(back), at(upper)));
            break;
        case Use.lookout:
            frame.paint(materials.chest, boxOf(at(right), at(front), at(house.storyFloor(2) + 1)));
            frame.paint(materials.lantern, boxOf(at(right), at(back), at(low)));
            frame.paint(materials.seat, boxOf(at(right), Span(front, front + 1), at(house.top() + 1)));
            frame.paint(materials.lantern, boxOf(at(house.xs().high), at(house.ys().high), Span(house.top() + 1, house.top() + 2)));
            break;
        case Use.nursery:
            foreach (row; 0 .. 2) {
                Span bed = Span(front + 1 + 3 * row, front + 2 + 3 * row);
                frame.paint(materials.soil, boxOf(Span(left + 1, right), bed, at(house.floor)));
                foreach (x; left + 1 .. right + 1) {
                    frame.paint(materials.plants.items[mixed(house.hash, x + 16 * row) % materials.plants.count], boxOf(at(x), bed, at(low)));
                }
            }
            frame.paint(materials.bench, boxOf(at(left), at(back), at(low)));
            frame.paint(materials.press, boxOf(at(left), at(back - 1), at(low)));
            break;
        case Use.workshop:
            frame.paint(materials.workbench, boxOf(at(right), at(back), at(low)));
            frame.paint(materials.furnace, boxOf(at(right - 1), at(back), at(low)));
            frame.paint(materials.sieve, boxOf(at(right - 2), at(back), at(low)));
            frame.paint(materials.chest, boxOf(at(left), at(back), at(low)));
            frame.paint(house.timber.post, boxOf(at(left), Span(front, front + 1), Span(low, low + 1)));
            frame.paint(materials.lantern, boxOf(at(right), at(front), at(low)));
            break;
        case Use.study:
            foreach (story; 0 .. house.shape.stories) {
                int floor = house.storyFloor(story) + 1;
                frame.paint(materials.shelf, boxOf(Span(1, right), at(back), Span(floor, floor + 2)));
                frame.paint(materials.books, boxOf(Span(1, right), at(back), at(floor + 1)));
                frame.paint(materials.shelf, boxOf(at(right), Span(front, front + 1), Span(floor, floor + 2)));
                frame.paint(materials.books, boxOf(at(right), Span(front, front + 1), at(floor + 1)));
            }
            int upper = house.storyFloor(1) + 1;
            frame.paint(materials.shelf, boxOf(Span(-1, 0), at(0), at(upper)));
            frame.paint(materials.pamphlet, boxOf(at(0), at(0), at(upper + 1)));
            frame.paint(materials.seat, boxOf(at(0), at(-1), at(upper)));
            frame.paint(materials.lantern, boxOf(at(-1), at(0), at(upper + 1)));
            break;
    }
}

void homely(ref const House house, int low, ref const Materials materials) {
    Turtle frame = house.frame();
    int right = house.insideX().high;
    int front = house.insideY().low;
    frame.paint(materials.bedding, boxOf(at(right), Span(front, front + 1), at(low)));
    frame.paint(materials.shelf, boxOf(at(right - 1), at(front), at(low)));
    frame.paint(materials.lantern, boxOf(at(right - 1), at(front), at(low + 1)));
    frame.paint(materials.shelf, boxOf(at(higherOf(1, right - 2)), at(house.insideY().high), at(low)));
    frame.paint(materials.seat, boxOf(at(higherOf(1, right - 2) - 1), at(house.insideY().high), at(low)));
}
