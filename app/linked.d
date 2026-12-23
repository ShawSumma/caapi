module app.linked;

import client.plugins : Linked;
import crafting = plugins.crafting.plugin;
import game = plugins.game.plugin;
import plugins.game.game : Extension, Linkage;
import plugins.game.save : Section;
import pharmacology = plugins.pharmacology.plugin;
import plugins.pharmacology.player : PHARMACOLOGY = EXTENSION;
import tilt = plugins.tilt.plugin;
import plugins.tilt.tilt : TILT = EXTENSION, TILT_SECTION = SECTION;

immutable Linked[4] LINKED = [Linked(crafting.NAME, &crafting.plugin), Linked(game.NAME, &game.plugin), Linked(pharmacology.NAME, &pharmacology.plugin), Linked(tilt.NAME, &tilt.plugin)];

immutable Extension*[2] EXTENSIONS = [&PHARMACOLOGY, &TILT];
immutable Section[game.SECTIONS.length + pharmacology.SECTIONS.length + 1] SECTIONS = game.SECTIONS ~ pharmacology.SECTIONS ~ [TILT_SECTION];

immutable Linkage LINKAGE = Linkage(game.SYSTEMS[], EXTENSIONS[], SECTIONS[], pharmacology.CHEATS[], pharmacology.EXTRAS[], pharmacology.DISPLAYS[], pharmacology.LINKED[]);
