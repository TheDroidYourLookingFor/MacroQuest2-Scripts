local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = 'Beastlord 1.0 / Claw of the Savage Spirit',
    reward = 'Claw of the Savage Spirit',
    rewardAliases = {'Claw of the Savage Spirit', 'Claws of the Savage Spirit'},
    skipWithItems = {
        {first = 1, next = 23, items = {{"Sealed Gilded Wooden Chest"}}},
        {first = 1, next = 23, items = {{"Draz Nurakk's Head"}, {"Acrylia Gilded Box"}}},
        {first = 1, next = 22, items = {{"Khati Sha Seal of War"}, {"Acrylia Gilded Box"}}},
        {first = 1, next = 17, items = {{"Rahoul's Collection Box"}}},
        {first = 1, next = 16, items = {{"Qua's Receipt"}}},
        {first = 1, next = 15, items = {{"Note for Historian Qua"}}},
        {first = 1, next = 13, items = {{"Sack of Broken Glass"}}},
        {first = 1, next = 12, items = {{"Seal of Elder Dumul"}}},
        {first = 1, next = 11, items = {{"Sealed Box of Totems"}}},
    },
    resumeItems = {
        {23, {"Sealed Gilded Wooden Chest"}},
        {23, {"Draz Nurakk's Head"}, {"Acrylia Gilded Box"}},
        {22, {"Khati Sha Seal of War"}, {"Acrylia Gilded Box"}},
        {17, {"Rahoul's Collection Box"}},
        {16, {"Qua's Receipt"}},
        {15, {"Note for Historian Qua"}},
        {13, {"Sack of Broken Glass"}},
        {12, {"Seal of Elder Dumul"}},
        {11, {"Sealed Box of Totems"}},
        {4, {"Official Seal of the Khati Sha"}, {"Carved Wooden Chest"}},
        {3, {"Copper Medal of War"}},
    },
    steps = {
        -- 1
        {'Shar Vahl', "Hail Historian Sharar in Shar Vahl and say 'yes' to receive Historian's Book.",
            nil, {{"Historian's Book"}},
            dialogue = {npc = 'Historian Sharar', phrases = {'HAIL', 'yes'}, loc = eqLoc(210, -140, -188)}},
        -- 2
        {'Grimling Forest', "Assist Scout Husman / Captain Necin in Grimling Forest and defeat grimling officers for Copper Medal of War.",
            {'Bloodguard Kavgis', 'Arcanist Ukigit', 'a grimling officer', 'Veteran Vadrel'}, {{'Copper Medal of War'}},
            dialogue = {npc = {'Scout Husman', 'Captain Necin'}, phrases = {'HAIL', 'ready to go', 'ready to fight'}, loc = eqLoc(-1150, -950, 25)},
            camp = eqLoc(-1150, -950, 25, 55)},
        -- 3
        {'Shar Vahl', "Give Historian's Book and Copper Medal of War to Elder Animist Dumul in Shar Vahl for Official Seal of the Khati Sha and Carved Wooden Chest.",
            nil, {{'Official Seal of the Khati Sha'}, {'Carved Wooden Chest'}},
            turnins = {
                {npc = 'Elder Animist Dumul', items = {{"Historian's Book", 1}}, phrasesAfter = {'HAIL', 'spiritual realm'}, loc = eqLoc(-260, 120, -188)},
                {npc = 'Elder Animist Dumul', items = {{'Copper Medal of War', 1}}, loc = eqLoc(-260, 120, -188)},
            }},
        -- 4
        {'Emerald Jungle', 'Give Official Seal of the Khati Sha to Scout Vyrak in Emerald Jungle, defeat the Spirit of Rage, and trade Totem of the Gorilla back for Wrapped Gorilla Totem.',
            {'The Spirit of Rage', 'Totem Fiendling'}, {{'Wrapped Gorilla Totem'}},
            turnins = {
                {npc = 'Scout Vyrak', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Gorilla', skipIfPresent = {'The Spirit of Rage', 'Totem Fiendling'}, loc = eqLoc(-1450, 820, -340)},
                {npc = 'Scout Vyrak', items = {{'Totem of the Gorilla', 1}}, loc = eqLoc(-1450, 820, -340)},
            },
            extraLoot = {'Totem of the Gorilla'},
            camp = eqLoc(-1450, 820, -340, 45)},
        -- 5
        {'Permafrost Keep', 'Give Official Seal of the Khati Sha to Scout Janomin in Permafrost Keep, defeat The Icebound Spirit, and trade Totem of the Ice Bear back for Wrapped Ice Bear Totem.',
            {'The Icebound Spirit'}, {{'Wrapped Ice Bear Totem'}},
            turnins = {
                {npc = 'Scout Janomin', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Ice Bear', skipIfPresent = 'The Icebound Spirit', loc = eqLoc(120, -240, 4)},
                {npc = 'Scout Janomin', items = {{'Totem of the Ice Bear', 1}}, loc = eqLoc(120, -240, 4)},
            },
            extraLoot = {'Totem of the Ice Bear'},
            camp = eqLoc(120, -240, 4, 45)},
        -- 6
        {'Feerrott', 'Give Official Seal of the Khati Sha to Scout Ahlikal in The Feerrott, defeat The Spirit of Decay, and trade Totem of the Spider back for Wrapped Spider Totem.',
            {'The Spirit of Decay'}, {{'Wrapped Spider Totem'}},
            turnins = {
                {npc = 'Scout Ahlikal', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Spider', skipIfPresent = 'The Spirit of Decay', loc = eqLoc(-950, 620, 15)},
                {npc = 'Scout Ahlikal', items = {{'Totem of the Spider', 1}}, loc = eqLoc(-950, 620, 15)},
            },
            extraLoot = {'Totem of the Spider'},
            camp = eqLoc(-950, 620, 15, 45)},
        -- 7
        {'Lesser Faydark', 'Give Official Seal of the Khati Sha to Scout Rahjiq in Lesser Faydark, defeat The Spirit of Malevolence, and trade Totem of the Wolf back for Wrapped Wolf Totem.',
            {'The Spirit of Malevolence'}, {{'Wrapped Wolf Totem'}},
            turnins = {
                {npc = 'Scout Rahjiq', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Wolf', skipIfPresent = 'The Spirit of Malevolence', loc = eqLoc(420, -1150, 5)},
                {npc = 'Scout Rahjiq', items = {{'Totem of the Wolf', 1}}, loc = eqLoc(420, -1150, 5)},
            },
            extraLoot = {'Totem of the Wolf'},
            camp = eqLoc(420, -1150, 5, 45)},
        -- 8
        {'Swamp of No Hope', 'Give Official Seal of the Khati Sha to Scout Eyru in Swamp of No Hope, defeat The Spirit of Sorrow, and trade Totem of the Alligator back for Wrapped Alligator Totem.',
            {'The Spirit of Sorrow'}, {{'Wrapped Alligator Totem', 'Wrapped Serpent Totem'}},
            turnins = {
                {npc = 'Scout Eyru', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Alligator', skipIfPresent = 'The Spirit of Sorrow', loc = eqLoc(950, -1420, 5)},
                {npc = 'Scout Eyru', items = {{'Totem of the Alligator', 1}}, loc = eqLoc(950, -1420, 5)},
            },
            extraLoot = {'Totem of the Alligator'},
            camp = eqLoc(950, -1420, 5, 45)},
        -- 9
        {'Stonebrunt Mountains', 'Give Official Seal of the Khati Sha to Scout Malom in Stonebrunt Mountains, defeat The Spirit of Torment, and trade Totem of the Watcher back for Wrapped Watcher Totem.',
            {'The Spirit of Torment'}, {{'Wrapped Watcher Totem'}},
            turnins = {
                {npc = 'Scout Malom', items = {{'Official Seal of the Khati Sha', 1}}, reusable = true, skipIfHave = 'Totem of the Watcher', skipIfPresent = 'The Spirit of Torment', loc = eqLoc(1250, -850, 110)},
                {npc = 'Scout Malom', items = {{'Totem of the Watcher', 1}}, loc = eqLoc(1250, -850, 110)},
            },
            extraLoot = {'Totem of the Watcher'},
            camp = eqLoc(1250, -850, 110, 45)},
        -- 10
        {'Shar Vahl', 'Combine all six Wrapped Totems inside Carved Wooden Chest for Sealed Box of Totems.',
            nil, {{'Sealed Box of Totems'}},
            combine = {
                container = 'Carved Wooden Chest',
                items = {
                    'Wrapped Gorilla Totem',
                    'Wrapped Ice Bear Totem',
                    'Wrapped Spider Totem',
                    'Wrapped Wolf Totem',
                    {'Wrapped Alligator Totem', 'Wrapped Serpent Totem'},
                    'Wrapped Watcher Totem',
                },
            }},
        -- 11
        {"Shar Vahl", "Give Sealed Box of Totems to Elder Animist Dumul for Seal of Elder Dumul.",
            nil, {{"Seal of Elder Dumul"}},
            turnin = {npc = "Elder Animist Dumul", items = {{"Sealed Box of Totems", 1}}}},
        -- 12
        {"Timorous Deep", "Loot Shard of Broken Glass from an image or an image of rage or an image of sorrow or an image of decay or an image of torment or an image of malevolence or an icebound image.",
            {"an image", "an image of rage", "an image of sorrow", "an image of decay", "an image of torment", "an image of malevolence", "an icebound image"}, {{"Shard of Broken Glass", count = 6}},
            turnin = {npc = "Scout Sihmoj", items = {{"Seal of Elder Dumul", 1}}, reusable = true, skipIfHave = "Black Silk Sack"}},
        -- 13
        {"Timorous Deep", "Combine six shards in the Black Silk Sack, then give the sack to Scout Sihmoj and recover it.",
            nil, {{"Sack of Broken Glass"}},
            combine = {container = "Black Silk Sack", items = {"Shard of Broken Glass", "Shard of Broken Glass", "Shard of Broken Glass", "Shard of Broken Glass", "Shard of Broken Glass", "Shard of Broken Glass"}, skipIfHave = "Sack of Broken Glass"},
            turnin = {npc = "Scout Sihmoj", items = {{"Sack of Broken Glass", 1}}}, advanceAfterTurnin = "Scout Sihmoj"},
        -- 14
        {"Shar Vahl", "Give Sack of Broken Glass to Elder Animist Dumul for Note for Historian Qua.",
            nil, {{"Note for Historian Qua"}},
            turnin = {npc = "Elder Animist Dumul", items = {{"Sack of Broken Glass", 1}}}},
        -- 15
        {"Shar Vahl", "Give Note for Historian Qua to Arms Historian Qua for Qua's Receipt.",
            nil, {{"Qua's Receipt"}},
            turnin = {npc = "Arms Historian Qua", items = {{"Note for Historian Qua", 1}}}},
        -- 16
        {"Shar Vahl", "Give Qua's Receipt to Weapons Master Rahoul for Rahoul's Collection Box.",
            nil, {{"Rahoul's Collection Box"}},
            turnin = {npc = "Weapons Master Rahoul", items = {{"Qua's Receipt", 1}}}},
        -- 17
        {"Maiden's Eye", "Loot Gem of the Void from Xi Xaui or a reaper.",
            {"Xi Xaui", "a reaper"}, {{"Gem of the Void", count = 2}}},
        -- 18
        {"The Deep", "Loot Chunk of Dense Fungal Padding from an ancient shrieker.",
            {"an ancient shrieker"}, {{"Chunk of Dense Fungal Padding"}}},
        -- 19
        {"The Grey", "Loot Perfect Acrylia Ore from a bolder fiend or a boulder fiend.",
            {"a bolder fiend", "a boulder fiend"}, {{"Perfect Acrylia Ore"}}},
        -- 20
        {"Shar Vahl", "Combine the materials in the collection box and give it to Rahoul.",
            nil, {{"Jagged Claw of Rending", count = 2}},
            combine = {container = "Rahoul's Collection Box", items = {"Gem of the Void", "Gem of the Void", "Chunk of Dense Fungal Padding", "Perfect Acrylia Ore"}, skipIfHave = "Sealed Collection Box"},
            turnin = {npc = "Weapons Master Rahoul", items = {{"Sealed Collection Box", 1}}}},
        -- 21
        {"Shar Vahl", "Give Jagged Claw of Rending to Elder Animist Dumul for Khati Sha Seal of War.",
            nil, {{"Khati Sha Seal of War"}, {"Acrylia Gilded Box"}},
            turnin = {npc = "Elder Animist Dumul", items = {{"Jagged Claw of Rending", 2}}}},
        -- 22
        {"Fungus Grove", "Loot Draz Nurakk's Head from Draz Nurakk.",
            {"Draz Nurakk"}, {{"Draz Nurakk's Head"}},
            turnin = {npc = "Scout Halmia", items = {{"Khati Sha Seal of War", 1}}, reusable = true, skipIfPresent = "Draz Nurakk"},
            camp = {x = -10, y = 640, z = 0, radius = 45}},
        -- 23
        {"Shar Vahl", "Give Sealed Gilded Wooden Chest to Elder Animist Dumul for Claw of the Savage Spirit.",
            nil, {{"Claw of the Savage Spirit"}},
            turnin = {npc = "Elder Animist Dumul", items = {{"Sealed Gilded Wooden Chest", 1}}},
            combine = {container = "Acrylia Gilded Box", items = {"Jagged Claw of Rending", "Jagged Claw of Rending", "Khati Sha Seal of War", "Draz Nurakk's Head"}, skipIfHave = "Sealed Gilded Wooden Chest"}},
    },
}
