return {
    title = "Necromancer 1.0 / Scythe of the Shadowed Soul",
    reward = "Scythe of the Shadowed Soul",
    skipWithItems = {{first = 1, next = 23, items = {{"Gkzzallk in a Box"}}}, {first = 1, next = 22, items = {{"Tome of Instruction"}}}, {first = 1, next = 21, items = {{"Prepared Reagent Box", "Prepared Reagents Box"}}}, {first = 1, next = 20, items = {{"Journal of Drendico"}}}, {first = 1, next = 17, items = {{"Cloak of Spiroc Feathers"}, {"Symbol of Insanity"}}}, {first = 1, next = 12, items = {{"Symbol of Insanity"}}}, {first = 1, next = 11, items = {{"Symbol of Testing"}}}, {first = 1, next = 10, items = {{"Refined Manisi Herb"}}}, {first = 1, next = 9, items = {{"Scaled Symbol of the Serpent"}}}, {first = 1, next = 7, items = {{"Symbol of the Serpent"}}}, {first = 1, next = 6, items = {{"Twisted Symbol of the Apprentice"}, {"Rolling Stone Moss"}}}, {first = 1, next = 5, items = {{"Twisted Symbol of the Apprentice"}}}, {first = 1, next = 3, items = {{"Symbol of the Apprentice"}}}, {first = 1, next = 2, items = {{"Head of Sir Edwin Motte"}}}},
    resumeItems = {
        {23, {"Gkzzallk in a Box"}},
        {22, {"Tome of Instruction"}},
        {21, {"Prepared Reagent Box", "Prepared Reagents Box"}},
        {20, {"Journal of Drendico"}},
        {17, {"Cloak of Spiroc Feathers"}, {"Symbol of Insanity"}},
        {12, {"Symbol of Insanity"}},
        {11, {"Symbol of Testing"}},
        {10, {"Refined Manisi Herb"}},
        {9, {"Scaled Symbol of the Serpent"}},
        {7, {"Symbol of the Serpent"}},
        {6, {"Twisted Symbol of the Apprentice"}, {"Rolling Stone Moss"}},
        {5, {"Twisted Symbol of the Apprentice"}},
        {3, {"Symbol of the Apprentice"}},
        {2, {"Head of Sir Edwin Motte"}},
    },
    steps = {
        -- 1
        {"Rathe Mountains", "Loot Head of Sir Edwin Motte from Sir Edwin Motte.",
            {"Sir Edwin Motte"}, {{"Head of Sir Edwin Motte"}}},
        -- 2
        {"Lake Rathetear", "Give Head of Sir Edwin Motte to Kazen Fecae for Symbol of the Apprentice.",
            nil, {{"Symbol of the Apprentice"}},
            turnin = {npc = "Kazen Fecae", items = {{"Head of Sir Edwin Motte", 1}}, loc = {x = -1600, y = 350, z = 52}}},
        -- 3
        {"The Overthere", "Loot Flowing Black Robe from Utandar Rizndown or Vaean the Night or Siladdarae N'Riese.",
            {"Utandar Rizndown", "Vaean the Night", "Siladdarae N'Riese"}, {{"Flowing Black Robe"}}},
        -- 4
        {"Nektulos Forest", "Give Symbol of the Apprentice to Venenzi Oberzendi for Twisted Symbol of the Apprentice.",
            nil, {{"Twisted Symbol of the Apprentice"}},
            turnin = {npc = "Venenzi Oberzendi", items = {{"Symbol of the Apprentice", 1}}, loc = {x = -260, y = -1150, z = 0}}},
        -- 5
        {"Nektulos Forest", "Give Flowing Black Robe to Venenzi Oberzendi for Rolling Stone Moss.",
            nil, {{"Rolling Stone Moss"}},
            turnin = {npc = "Venenzi Oberzendi", items = {{"Flowing Black Robe", 1}}, loc = {x = -260, y = -1150, z = 0}}},
        -- 6
        {"Lake Rathetear", "Give Twisted Symbol of the Apprentice, Rolling Stone Moss to Emkel Kabae for Symbol of the Serpent.",
            nil, {{"Symbol of the Serpent"}},
            turnin = {npc = "Emkel Kabae", items = {{"Twisted Symbol of the Apprentice", 1}, {"Rolling Stone Moss", 1}}}},
        -- 7
        {"Chardok", "Loot Manisi Herb from Grand Herbalist Mak'ha.",
            {"Grand Herbalist Mak'ha"}, {{"Manisi Herb"}},
            camp = {x = 30, y = 160, z = 0, radius = 40}},
        -- 8
        {"Swamp of No Hope", "Give Symbol of the Serpent to Ssessthrass for Scaled Symbol of the Serpent.",
            nil, {{"Scaled Symbol of the Serpent"}},
            turnin = {npc = "Ssessthrass", items = {{"Symbol of the Serpent", 1}}, loc = {x = 1600, y = 3800, z = 0}}},
        -- 9
        {"Swamp of No Hope", "Give Scaled Symbol of the Serpent, Manisi Herb to Ssessthrass for Refined Manisi Herb.",
            nil, {{"Refined Manisi Herb"}},
            turnin = {npc = "Ssessthrass", items = {{"Scaled Symbol of the Serpent", 1}, {"Manisi Herb", 1}}, loc = {x = 1600, y = 3800, z = 0}}},
        -- 10
        {"Lake Rathetear", "Give Refined Manisi Herb to Emkel Kabae for Symbol of Testing.",
            nil, {{"Symbol of Testing"}},
            turnin = {npc = "Emkel Kabae", items = {{"Refined Manisi Herb", 1}}}},
        -- 11
        {"Lake Rathetear", "Loot Symbol of Insanity from a bone golem or a failed apprentice or a tortured soul.",
            {"a bone golem", "a failed apprentice", "a tortured soul"}, {{"Symbol of Insanity"}},
            turnin = {npc = "Kazen Fecae", items = {{"Symbol of Testing", 1}}, loc = {x = -1600, y = 350, z = 52}, skipIfPresent = {"a bone golem", "a failed apprentice", "a tortured soul"}}},
        -- 12
        {"Plane of Sky", "Loot Black Silk Cape from Keeper of Souls.",
            {"Keeper of Souls"}, {{"Black Silk Cape"}}},
        -- 13
        {"Plane of Sky", "Loot Silver Disc from an azarack.",
            {"an azarack"}, {{"Silver Disc"}}},
        -- 14
        {"Plane of Sky", "Loot Spiroc Feathers from a spiroc expulser or a spiroc revolter or a spiroc banisher.",
            {"a spiroc expulser", "a spiroc revolter", "a spiroc banisher"}, {{"Spiroc Feathers"}}},
        -- 15
        {"Plane of Sky", "Speak to Drakis Bloodcaster for Shadowy Thoughts.",
            nil, {{"Shadowy Thoughts"}},
            dialogue = {npc = "Drakis Bloodcaster", phrase = "i wish to be tested by jzil"}},
        -- 16
        {"Plane of Sky", "Give Black Silk Cape, Silver Disc, Spiroc Feathers to Jzil G'Six for Cloak of Spiroc Feathers.",
            nil, {{"Cloak of Spiroc Feathers"}},
            turnins = {{npc = "Drakis Bloodcaster", items = {{"Shadowy Thoughts", 1}}, skipIfPresent = "Jzil G'Six"}, {npc = "Jzil G'Six", items = {{"Black Silk Cape", 1}, {"Silver Disc", 1}, {"Spiroc Feathers", 1}}}}},
        -- 17
        {"Plane of Fear", "Loot Slime Blood of Cazic-Thule from Cazic-Thule or Cazic Thule or Dread or Fright or Terror.",
            {"Cazic-Thule", "Cazic Thule", "Dread", "Fright", "Terror"}, {{"Slime Blood of Cazic-Thule"}}},
        -- 18
        {"Plane of Hate", "Loot Eye of Innoruuk from Innoruuk or Maestro of Rancor or Magi P`Tasa or High Priest M`kari or Master of Spite.",
            {"Innoruuk", "Maestro of Rancor", "Magi P`Tasa", "High Priest M`kari", "Master of Spite"}, {{"Eye of Innoruuk"}}},
        -- 19
        {"Timorous Deep", "Give Symbol of Insanity to Drendico Metalbones for Journal of Drendico.",
            nil, {{"Journal of Drendico"}},
            turnin = {npc = "Drendico Metalbones", items = {{"Symbol of Insanity", 1}}, loc = {x = 3850, y = 6500, z = 15}}},
        -- 20
        {"Timorous Deep", "Give Journal of Drendico, Slime Blood of Cazic-Thule, Eye of Innoruuk, Cloak of Spiroc Feathers to Drendico Metalbones for Prepared Reagent Box.",
            nil, {{"Prepared Reagent Box", "Prepared Reagents Box"}},
            turnin = {npc = "Drendico Metalbones", items = {{"Journal of Drendico", 1}, {"Slime Blood of Cazic-Thule", 1}, {"Eye of Innoruuk", 1}, {"Cloak of Spiroc Feathers", 1}}, loc = {x = 3850, y = 6500, z = 15}}},
        -- 21
        {"Lake Rathetear", "Give Prepared Reagent Box,Prepared Reagents Box to Kazen Fecae for Tome of Instruction.",
            nil, {{"Tome of Instruction"}},
            turnin = {npc = "Kazen Fecae", items = {{{"Prepared Reagent Box", "Prepared Reagents Box"}, 1}}, loc = {x = -1600, y = 350, z = 52}}},
        -- 22
        {"Plane of Sky", "Give Tome of Instruction to Gkzzallk for Gkzzallk in a Box.",
            nil, {{"Gkzzallk in a Box"}},
            turnins = {{npc = "a thunder spirit princess", items = {}, platinum = 1, skipIfPresent = "Gkzzallk"}, {npc = "Gkzzallk", items = {{"Tome of Instruction", 1}}}}},
        -- 23
        {"Lake Rathetear", "Give Gkzzallk in a Box to Kazen Fecae for Scythe of the Shadowed Soul.",
            nil, {{"Scythe of the Shadowed Soul"}},
            turnin = {npc = "Kazen Fecae", items = {{"Gkzzallk in a Box", 1}}, loc = {x = -1600, y = 350, z = 52}}},
    },
}
