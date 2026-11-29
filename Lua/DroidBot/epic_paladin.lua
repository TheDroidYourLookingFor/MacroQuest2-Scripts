return {
    title = "Paladin 1.0 / Fiery Defender",
    reward = "Fiery Defender",
    ratQuestSteps = {
        [3] = {"East Commonlands", "Bring a Cloth Shirt to Altunic Jartin for Token of Generosity. Dunttas Woll in Abysmal Sea sells the shirt.",
            nil, {{"Token of Generosity"}},
            turnin = {npc = "Altunic Jartin", items = {{"Cloth Shirt", 1}}}},
        [10] = {"West Freeport", "Loot Testimony of Truth from Sir Lucan D'Lere.",
            {"Sir Lucan D'Lere", "Sir Lucan D`Lere"}, {{"Testimony of Truth"}}},
        [14] = {"Southern Felwithe", "Loot Ghoulbane from Joren Nobleheart.",
            {"Joren Nobleheart"}, {{"Ghoulbane"}}},
        [4] = {"North Freeport", "Give Spider Venom Sac to Merko Quetalis for Token of Bravery.",
            nil, {{"Token of Bravery"}},
            turnin = {npc = "Merko Quetalis", items = {{"Spider Venom Sac", 1}}, loc = {x = -140, y = 1000, z = 0}}},
        [5] = {"North Freeport", "Loot Token of Truth from Guard Willia.",
            {"Guard Willia"}, {{"Token of Truth"}},
            turnin = {npc = "Merko Quetalis", items = {{"Token of Bravery", 1}, {"Token of Generosity", 1}}, skipIfPresent = "Guard Willia", loc = {x = -140, y = 1000, z = 0}},
            camp = {x = -220, y = 850, z = 0, radius = 35}},
        [6] = {"North Freeport", "Give Token of Truth to Merko Quetalis for Testimony.",
            nil, {{"Testimony"}},
            turnin = {npc = "Merko Quetalis", items = {{"Token of Truth", 1}}, loc = {x = -140, y = 1000, z = 0}}},
        [9] = {"West Freeport", "Give Bog Juice, Edible Goo, Bunker Cell #1 to a prisoner for H.K. 102.",
            nil, {{"H.K. 102", "H. K. 102"}},
            turnin = {npc = "a prisoner", items = {{"Bog Juice", 1}, {"Edible Goo", 1}, {"Bunker Cell #1", 1}}}},
        [11] = {"North Freeport", "Give Testimony of Truth to Valeron Dushire for Brilliant Sword of Faith.",
            nil, {{"Brilliant Sword of Faith"}},
            turnin = {npc = "Valeron Dushire", items = {{"Testimony of Truth", 1}}, loc = {x = -500, y = 1120, z = 0}}},
        [12] = {"HighKeep", "Give H.K. 102 to Assistant Kiolna for Sealed Note.",
            nil, {{"Sealed Note"}},
            turnin = {npc = "Assistant Kiolna", items = {{{"H.K. 102", "H. K. 102"}, 1}}, loc = {x = -335, y = -40, z = 0}}},
        [17] = {"North Qeynos", "Give Torn, Frost-Covered Book, Torn, Burnt Book to Rineval Talyas for Book of Scale.",
            nil, {{"Book of Scale"}},
            turnin = {npc = "Rineval Talyas", items = {{"Torn, Frost-Covered Book", 1}, {"Torn, Burnt Book", 1}}, platinum = 1000, loc = {x = -345, y = 160, z = 0}}},
        [24] = {"Plane of Hate", "Loot Tainted Darksteel Breastplate from a thought destroyer or thought destroyer.",
            {"a thought destroyer", "thought destroyer"}, {{"Tainted Darksteel Breastplate"}},
            camp = {x = -102, y = 19, z = 0, radius = 45}},
        [28] = {"West Freeport", "Speak to a peasant woman for Bucket of Water.",
            nil, {{"Bucket of Water"}},
            dialogue = {npc = "a peasant woman", phrase = "I will take it to him", loc = {x = -550, y = 140, z = 0}}},
    },
    skipWithItems = {{first = 1, next = 33, items = {{"Fiery Avenger"}, {"Mark of Atonement"}}}, {first = 1, next = 32, items = {{"Fiery Avenger"}, {"Gleaming Crested Shield"}, {"Gleaming Crested Sword"}, {"Gleaming Crested Breastplate"}}}, {first = 1, next = 22, items = {{"Fiery Avenger"}}}, {first = 1, next = 21, items = {{"SoulFire"}, {"Ghoulbane"}, {"Miragul's Head"}, {"Miragul's Robe"}, {"Walk with Evil"}}}, {first = 1, next = 20, items = {{"SoulFire"}, {"Ghoulbane"}, {"Miragul's Head"}, {"Miragul's Robe"}}}, {first = 1, next = 19, items = {{"SoulFire"}, {"Ghoulbane"}, {"Miragul's Phylactery"}}}, {first = 1, next = 18, items = {{"SoulFire"}, {"Ghoulbane"}, {"Book of Scale"}}}, {first = 1, next = 15, items = {{"SoulFire"}, {"Ghoulbane"}}}, {first = 1, next = 14, items = {{"SoulFire"}}}, {first = 1, next = 13, items = {{"Sealed Note"}, {"Glowing Sword Hilt"}, {"Brilliant Sword of Faith"}, {"Testimony"}}}},
    resumeItems = {
        {33, {"Fiery Avenger"}, {"Mark of Atonement"}},
        {32, {"Fiery Avenger"}, {"Gleaming Crested Shield"}, {"Gleaming Crested Sword"}, {"Gleaming Crested Breastplate"}},
        {22, {"Fiery Avenger"}},
        {21, {"SoulFire"}, {"Ghoulbane"}, {"Miragul's Head"}, {"Miragul's Robe"}, {"Walk with Evil"}},
        {20, {"SoulFire"}, {"Ghoulbane"}, {"Miragul's Head"}, {"Miragul's Robe"}},
        {19, {"SoulFire"}, {"Ghoulbane"}, {"Miragul's Phylactery"}},
        {18, {"SoulFire"}, {"Ghoulbane"}, {"Book of Scale"}},
        {15, {"SoulFire"}, {"Ghoulbane"}},
        {14, {"SoulFire"}},
        {13, {"Sealed Note"}, {"Glowing Sword Hilt"}, {"Brilliant Sword of Faith"}, {"Testimony"}},
    },
    steps = {
        -- 1
        {"Castle Mistmoore", "Loot Glowing Sword Hilt from Xicotl.",
            {"Xicotl"}, {{"Glowing Sword Hilt"}},
            camp = {x = 95, y = -190, z = -180, radius = 35}},
        -- 2
        {"North Ro", "Loot Spider Venom Sac from a giant spider or a desert tarantula or a large tarantula.",
            {"a giant spider", "a desert tarantula", "a large tarantula"}, {{"Spider Venom Sac"}}},
        -- 3
        {"West Commonlands", "Give Cloth Shirt to Altunic Jartin for Token of Generosity.",
            nil, {{"Token of Generosity"}},
            turnin = {npc = "Altunic Jartin", items = {{"Cloth Shirt", 1}}},
            buy = {npc = "Germe Threadspinner", items = {{"Cloth Shirt", 1}}}},
        -- 4
        {"West Freeport", "Give Spider Venom Sac to Merko Quetalis for Token of Bravery.",
            nil, {{"Token of Bravery"}},
            turnin = {npc = "Merko Quetalis", items = {{"Spider Venom Sac", 1}}, loc = {x = -140, y = 1000, z = 0}}},
        -- 5
        {"West Freeport", "Loot Token of Truth from Guard Willia.",
            {"Guard Willia"}, {{"Token of Truth"}},
            turnin = {npc = "Merko Quetalis", items = {{"Token of Bravery", 1}, {"Token of Generosity", 1}}, skipIfPresent = "Guard Willia", loc = {x = -140, y = 1000, z = 0}},
            camp = {x = -220, y = 850, z = 0, radius = 35}},
        -- 6
        {"West Freeport", "Give Token of Truth to Merko Quetalis for Testimony.",
            nil, {{"Testimony"}},
            turnin = {npc = "Merko Quetalis", items = {{"Token of Truth", 1}}, loc = {x = -140, y = 1000, z = 0}}},
        -- 7
        {"East Freeport", "Make Bog Juice in a brew barrel and Edible Goo in an oven.",
            nil, {{"Bog Juice"}, {"Edible Goo"}},
            manual = "Make Bog Juice with Water Flask, Bottle and Snake Scales. Bake Edible Goo with Fire Beetle Eye and Rat Ears."},
        -- 8
        {"East Freeport", "Buy four champagnes from Gregor Nasin and give them to Tykar Renlin one at a time.",
            nil, {{"Bunker Cell #1"}},
            buy = {npc = "Gregor Nasin", beforeTurnins = true, items = {{"Drom's Champagne", 4}}},
            orderedTurnins = true,
            turnins = {{npc = "Tykar Renlin", items = {{"Drom's Champagne", 1}}, checkpoint = 1, acceptReceipt = true}, {npc = "Tykar Renlin", items = {{"Drom's Champagne", 1}}, checkpoint = 2, acceptReceipt = true}, {npc = "Tykar Renlin", items = {{"Drom's Champagne", 1}}, checkpoint = 3, acceptReceipt = true}, {npc = "Tykar Renlin", items = {{"Drom's Champagne", 1}}, checkpoint = 4, acceptReceipt = true}}},
        -- 9
        {"East Freeport", "Give Bog Juice, Edible Goo, Bunker Cell #1 to a prisoner for H.K. 102.",
            nil, {{"H.K. 102"}},
            turnin = {npc = "a prisoner", items = {{"Bog Juice", 1}, {"Edible Goo", 1}, {"Bunker Cell #1", 1}}}},
        -- 10
        {"East Freeport", "Loot Testimony of Truth from Sir Lucan D'Lere or Sir Lucan D`Lere.",
            {"Sir Lucan D'Lere", "Sir Lucan D`Lere"}, {{"Testimony of Truth"}}},
        -- 11
        {"West Freeport", "Give Testimony of Truth to Valeron Dushire for Brilliant Sword of Faith.",
            nil, {{"Brilliant Sword of Faith"}},
            turnin = {npc = "Valeron Dushire", items = {{"Testimony of Truth", 1}}, loc = {x = -500, y = 1120, z = 0}}},
        -- 12
        {"HighKeep", "Give H.K. 102 to Assistant Kiolna for Sealed Note.",
            nil, {{"Sealed Note"}},
            turnin = {npc = "Assistant Kiolna", items = {{"H.K. 102", 1}}, loc = {x = -335, y = -40, z = 0}}},
        -- 13
        {"Splitpaw", "Give Brother Hayle the sealed note, then turn in the four SoulFire components. Requires Priests of Life faction.",
            nil, {{"SoulFire"}},
            turnins = {{npc = "Brother Hayle", items = {{"Sealed Note", 1}}, skipIfHave = "Note", loc = {x = 327, y = 382, z = -75}}, {npc = "Brother Hayle", items = {{"Glowing Sword Hilt", 1}, {"Brilliant Sword of Faith", 1}, {"Testimony", 1}, {"Note", 1}}, loc = {x = 327, y = 382, z = -75}}}},
        -- 14
        {"Upper Guk", "Loot Ghoulbane from a froglok shin lord.",
            {"a froglok shin lord"}, {{"Ghoulbane"}},
            placeholders = {"a froglok ton warrior", "a froglok gaz squire"}},
        -- 15
        {"Permafrost Keep", "Loot Torn, Frost-Covered Book from Lady Vox.",
            {"Lady Vox"}, {{"Torn, Frost-Covered Book"}}},
        -- 16
        {"Nagafen's Lair", "Loot Torn, Burnt Book from Lord Nagafen.",
            {"Lord Nagafen"}, {{"Torn, Burnt Book"}}},
        -- 17
        {"North Qeynos", "Give Torn, Frost-Covered Book, Torn, Burnt Book to Rineval Talyas for Book of Scale.",
            nil, {{"Book of Scale"}},
            turnin = {npc = "Rineval Talyas", items = {{"Torn, Frost-Covered Book", 1}, {"Torn, Burnt Book", 1}}, platinum = 1000, loc = {x = -345, y = -160, z = 0}}},
        -- 18
        {"Ocean of Tears", "Give Book of Scale to Oracle of K'Arnon for Miragul's Phylactery.",
            nil, {{"Miragul's Phylactery"}},
            turnin = {npc = "Oracle of K'Arnon", items = {{"Book of Scale", 1}}}},
        -- 19
        {"Everfrost Peaks", "Loot Miragul's Head from Miragul.",
            {"Miragul"}, {{"Miragul's Head"}, {"Miragul's Robe"}},
            turnin = {npc = "Lich of Miragul", items = {{"Miragul's Phylactery", 1}}, skipIfPresent = "Miragul"}},
        -- 20
        {"Plane of Sky", "In the Plane of Sky quest room, ask Dason Goldblade for Walk with Evil.",
            nil, {{"Walk with Evil"}},
            dialogue = {npc = "Dason Goldblade", phrase = "I wish to be tested by Dirkog"}},
        -- 21
        {"Plane of Sky", "Spawn Inte Akera with Dirkog, then get both blessings and hand them in with Miragul’s head and robe.",
            nil, {{"Fiery Avenger"}},
            turnins = {{npc = "Dason Goldblade", items = {{"Walk with Evil", 1}}, skipIfPresent = "Dirkog Steelhand"}, {npc = "Dirkog Steelhand", items = {}, platinum = 500, skipIfPresent = "Inte Akera"}, {npc = "Inte Akera", items = {{"SoulFire", 1}}, skipIfHave = "Inte's First Blessing"}, {npc = "Inte Akera", items = {{"Ghoulbane", 1}}, skipIfHave = "Inte's Second Blessing"}, {npc = "Inte Akera", items = {{"Inte's First Blessing", 1}, {"Inte's Second Blessing", 1}, {"Miragul's Robe", 1}, {"Miragul's Head", 1}}}}},
        -- 22
        {"Nektulos Forest", "Loot Tainted Darksteel Shield from Kirak Vil.",
            {"Kirak Vil"}, {{"Tainted Darksteel Shield"}},
            dialogue = {npc = "Kirak Vil", phrase = "i am a paladin"}},
        -- 23
        {"The Hole", "Loot Tainted Darksteel Sword from Keeper of the Tombs.",
            {"Keeper of the Tombs"}, {{"Tainted Darksteel Sword"}}},
        -- 24
        {"Plane of Hate", "Loot Tainted Darksteel Breastplate from a thought destroyer or thought destroyer.",
            {"a thought destroyer", "thought destroyer"}, {{"Tainted Darksteel Breastplate"}},
            camp = {x = -590, y = -210, z = 0, radius = 45}},
        -- 25
        {"North Kaladim", "Ask Jark for his dinner, then ask Nella Stonebraids for the plate.",
            nil, {{"Cold Plate of Beef and Bread"}},
            dialogue = {npc = "Nella Stonebraids", phrase = "do you have jark's dinner"},
            preDialogue = {npc = "Jark", phrase = "I will get your dinner", skipIfPresent = "Nella Stonebraids"}},
        -- 26
        {"North Kaladim", "Give Cold Plate of Beef and Bread to Jark for Pure Crystal.",
            nil, {{"Pure Crystal"}},
            turnin = {npc = "Jark", items = {{"Cold Plate of Beef and Bread", 1}}}},
        -- 27
        {"Felwithe", "Give Tainted Darksteel Shield to Elia the Pure for Gleaming Crested Shield.",
            nil, {{"Gleaming Crested Shield"}},
            turnin = {npc = "Elia the Pure", items = {{"Tainted Darksteel Shield", 1}}}},
        -- 28
        {"East Freeport", "Speak to a peasant woman for Bucket of Water.",
            nil, {{"Bucket of Water"}},
            dialogue = {npc = "a peasant woman", phrase = "I will take it to him", loc = {x = -550, y = 140, z = 0}}},
        -- 29
        {"East Freeport", "Give Bucket of Water to Joshua for Bucket of Pure Water.",
            nil, {{"Bucket of Pure Water"}},
            turnin = {npc = "Joshua", items = {{"Bucket of Water", 1}}, loc = {x = -470, y = 30, z = 0}}},
        -- 30
        {"Erudin", "Give Bucket of Pure Water, Tainted Darksteel Sword to Reklon Gnallen for Gleaming Crested Sword.",
            nil, {{"Gleaming Crested Sword"}},
            turnin = {npc = "Reklon Gnallen", items = {{"Bucket of Pure Water", 1}, {"Tainted Darksteel Sword", 1}}}},
        -- 31
        {"Erudin", "Give Pure Crystal, Tainted Darksteel Breastplate to Reklon Gnallen for Gleaming Crested Breastplate.",
            nil, {{"Gleaming Crested Breastplate"}},
            turnin = {npc = "Reklon Gnallen", items = {{"Pure Crystal", 1}, {"Tainted Darksteel Breastplate", 1}}}},
        -- 32
        {"Erudin", "Give Gleaming Crested Shield, Gleaming Crested Sword, Gleaming Crested Breastplate to Reklon Gnallen for Mark of Atonement.",
            nil, {{"Mark of Atonement"}},
            turnin = {npc = "Reklon Gnallen", items = {{"Gleaming Crested Shield", 1}, {"Gleaming Crested Sword", 1}, {"Gleaming Crested Breastplate", 1}}}},
        -- 33
        {"Plane of Fear", "Give Fiery Avenger, Mark of Atonement to Irak Altil for Fiery Defender.",
            nil, {{"Fiery Defender"}},
            turnin = {npc = "Irak Altil", items = {{"Fiery Avenger", 1}, {"Mark of Atonement", 1}}}},
    },
}
