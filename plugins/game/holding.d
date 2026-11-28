module plugins.game.holding;

import base.maybe : Maybe;
import common.node : cellIndex;
import common.raycast.graph : GraphCastHit;
import geometry.cube : Cell;
import plugins.api.api : Material;
import plugins.api.flags : Flags;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.clones : Clone, CloneLife;
import plugins.game.game : Game, Key;
import plugins.game.switching : followCards;
import plugins.game.turning : isSprung, sprungBack;

bool isLookedAt(ref const Game game, Maybe!GraphCastHit hit, BlockSpot spot) {
    if (!hit.exists || hit.value.chunk != spot.chunk) {
        return false;
    } else {
        Cell at = hit.value.voxelCoords;
        return cellIndex(game.world.graph.layout.dimension, at.x, at.y, at.z) == spot.cell;
    }
}

bool isHeldByClone(ref const Game game, ref const Clone clone, BlockSpot spot) {
    return clone.life == CloneLife.running && clone.lastHeld.has(Key.use) && game.world.graph.slotOf(clone.state.position.node).exists && isLookedAt(game, game.world.castRayFrom(clone.camera.orientedPosition(), game.world.tanhReach), spot);
}

bool isHeldDown(ref const Game game, Flags!Key held, BlockSpot spot) {
    if (held.has(Key.use) && isLookedAt(game, game.world.castCenterRay(), spot)) {
        return true;
    } else {
        size_t index = 0;
        while (index < game.clones.length && !isHeldByClone(game, *game.clones.ptr[index], spot)) {
            index += 1;
        }
        return index < game.clones.length;
    }
}

void keepSprung(ref Game game, BlockSpot spot) {
    size_t index = 0;
    while (index < game.sprung.length && game.sprung.ptr[index] != spot) {
        index += 1;
    }
    if (index == game.sprung.length) {
        game.sprung.append(spot);
    }
}

void releaseUnheld(ref Game game, Flags!Key held) {
    size_t kept = 0;
    foreach (index; 0 .. game.sprung.length) {
        BlockSpot spot = game.sprung.ptr[index];
        Maybe!Material shown = game.materialAt(spot.chunk, spot.cell);
        if (!shown.exists || (isSprung(shown.value) && isHeldDown(game, held, spot))) {
            game.sprung.ptr[kept] = spot;
            kept += 1;
        } else if (isSprung(shown.value) && game.world.setVoxel(spot.chunk, coordsOfBlock(game, spot), sprungBack.ptr[shown.value.id])) {
            followCards(game, spot);
        }
    }
    game.sprung.length = kept;
}
