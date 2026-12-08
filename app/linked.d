module app.linked;

import client.plugins : Linked;
import crafting = plugins.crafting.plugin;
import game = plugins.game.plugin;
import pharmacology = plugins.pharmacology.plugin;
import tilt = plugins.tilt.plugin;

immutable Linked[4] LINKED = [Linked(crafting.NAME, &crafting.plugin), Linked(game.NAME, &game.plugin), Linked(pharmacology.NAME, &pharmacology.plugin), Linked(tilt.NAME, &tilt.plugin)];
