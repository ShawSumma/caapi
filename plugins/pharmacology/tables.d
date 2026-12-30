module plugins.pharmacology.tables;

import base.array : Array;
import common.material : MaterialSet;
import plugins.pharmacology.assay : ReagentTest;
import plugins.pharmacology.breeding : Habits;
import plugins.pharmacology.drips : DripRule;
import plugins.pharmacology.drives : Drives;
import plugins.pharmacology.grounds : Grounds;
import plugins.pharmacology.machines : Machines;
import plugins.pharmacology.organism : Starter;
import plugins.pharmacology.synthesis : Syntheses;

struct PharmacologyTables {
    Starter starter;
    Habits habits;
    Drives drives;
    Syntheses syntheses;
    Machines machines;
    Array!float fumes;
    Array!float quenching;
    Grounds grounds;
    Array!ReagentTest tests;
    Array!DripRule dripRules;
    MaterialSet tapped;

    void cover(uint materials) {
        habits.cover(materials);
        foreach (_; 0 .. materials) {
            fumes.append(0);
            quenching.append(0);
            dripRules.append(DripRule.init);
        }
    }

    void release() {
        habits.release();
        drives.release();
        syntheses.release();
        machines.assayItems.release();
        fumes.release();
        quenching.release();
        grounds.release();
        tests.release();
        dripRules.release();
    }
}
