return {
    title = "Druid 1.0 / Nature Walker’s Scimitar",
    reward = "Nature Walker's Scimitar",
    rewardAliases = {"Nature Walker's Scimitar", "Nature Walkers Scimitar"},
    skipWithItems = {{first = 1, next = 47, items = {{"Cleansed Spirit of Antonica"}, {"Cleansed Spirit of Faydwer"}, {"Cleansed Spirit of Kunark"}, {"Elaborate Scimitar", "Elaborate Simitar"}}}, {first = 1, next = 42, items = {{"Cleansed Spirit of Antonica"}, {"Cleansed Spirit of Faydwer"}}}, {first = 1, next = 37, items = {{"Cleansed Spirit of Antonica"}}}, {first = 1, next = 32, items = {{"Elaborate Scimitar", "Elaborate Simitar"}}}, {first = 1, next = 31, items = {{"Warmly Glowing Stone"}}}, {first = 1, next = 29, items = {{"Softly Glowing Stone"}}}, {first = 1, next = 28, items = {{"Runecrested Bowl"}, {"Hardened Mixture"}}}, {first = 1, next = 16, items = {{"Hardened Mixture"}, {"Shiny Tin Bowl"}}}, {first = 1, next = 11, items = {{"Shiny Tin Bowl"}}}, {first = 1, next = 10, items = {{"Earth Stained Note"}}}, {first = 1, next = 4, items = {{"Dark Metal Coin"}}}, {first = 1, next = 3, items = {{"Faelin's Ring"}}}, {first = 1, next = 2, items = {{"Worn Note"}}}},
    resumeItems = {
        {47, {"Cleansed Spirit of Antonica"}, {"Cleansed Spirit of Faydwer"}, {"Cleansed Spirit of Kunark"}, {"Elaborate Scimitar", "Elaborate Simitar"}},
        {42, {"Cleansed Spirit of Antonica"}, {"Cleansed Spirit of Faydwer"}},
        {37, {"Cleansed Spirit of Antonica"}},
        {32, {"Elaborate Scimitar", "Elaborate Simitar"}},
        {31, {"Warmly Glowing Stone"}},
        {29, {"Softly Glowing Stone"}},
        {28, {"Runecrested Bowl"}, {"Hardened Mixture"}},
        {16, {"Hardened Mixture"}, {"Shiny Tin Bowl"}},
        {11, {"Shiny Tin Bowl"}},
        {10, {"Earth Stained Note"}},
        {4, {"Dark Metal Coin"}},
        {3, {"Faelin's Ring"}},
        {2, {"Worn Note"}},
    },
    steps = {
        -- 1
        {"Burning Woods", "Speak to Telin Darkforest for Worn Note.",
            nil, {{"Worn Note"}},
            dialogue = {npc = "Telin Darkforest", phrase = "action", loc = {x = 2880, y = 3240, z = -210}}},
        -- 2
        {"Greater Faydark", "Give Worn Note to Faelin Bloodbriar for Faelin's Ring.",
            {"an orc pawn"}, {{"Faelin's Ring"}},
            turnin = {npc = "Faelin Bloodbriar", items = {{"Worn Note", 1}}, loc = {x = 570, y = 1535, z = 0}},
            camp = {x = 570, y = 1535, z = 0, radius = 45}},
        -- 3
        {"Kithicor Forest", "Give Faelin's Ring to Giz X'Tin for Dark Metal Coin.",
            nil, {{"Dark Metal Coin"}},
            turnin = {npc = "Giz X'Tin", items = {{"Faelin's Ring", 1}}}},
        -- 4
        {"Burning Woods", "Give Dark Metal Coin to Telin Darkforest for Worn Dark Metal Coin.",
            nil, {{"Worn Dark Metal Coin"}},
            turnin = {npc = "Telin Darkforest", items = {{"Dark Metal Coin", 1}}}},
        -- 5
        {"East Karana", "Give Worn Dark Metal Coin to Althele for Braided Grass Amulet.",
            nil, {{"Braided Grass Amulet"}},
            turnin = {npc = "Althele", items = {{"Worn Dark Metal Coin", 1}}, loc = {x = -1590, y = -3660, z = 0}}},
        -- 6
        {"East Karana", "Give Braided Grass Amulet to Sionae for Frayed Braided Grass Amulet.",
            nil, {{"Frayed Braided Grass Amulet"}},
            turnin = {npc = "Sionae", items = {{"Braided Grass Amulet", 1}}, loc = {x = -1600, y = -2590, z = 0}}},
        -- 7
        {"East Karana", "Give the frayed amulet to Nuien to spawn Teloa.",
            nil, nil,
            advanceWhenPresent = "Teloa",
            turnin = {npc = "Nuien", items = {{"Frayed Braided Grass Amulet", 1}}, loc = {x = 300, y = -3650, z = 0}, skipIfPresent = "Teloa"}},
        -- 8
        {"East Karana", "Loot Fleshbound Tome from Dark Elf Corruptor or Dark Elf Corrupter.",
            {"Dark Elf Corruptor", "Dark Elf Corrupter"}, {{"Fleshbound Tome"}},
            turnin = {npc = "Teloa", items = {{"Frayed Braided Grass Amulet", 1}}, loc = {x = -2850, y = -3850, z = 0}, skipIfPresent = {"Dark Elf Corruptor", "Dark Elf Corrupter"}}},
        -- 9
        {"East Karana", "Give Fleshbound Tome to Althele for Earth Stained Note.",
            nil, {{"Earth Stained Note"}},
            turnin = {npc = "Althele", items = {{"Fleshbound Tome", 1}}, loc = {x = -1590, y = -3660, z = 0}}},
        -- 10
        {"Misty Thicket", "Give Earth Stained Note to Ella Foodcrafter for Shiny Tin Bowl.",
            nil, {{"Shiny Tin Bowl"}},
            turnin = {npc = "Ella Foodcrafter", items = {{"Earth Stained Note", 1}}}},
        -- 11
        {"Everfrost Peaks", "Forage Chilled Tundra Root.",
            nil, {{"Chilled Tundra Root"}},
            forage = {"Chilled Tundra Root"}},
        -- 12
        {"Greater Faydark", "Forage Ripened Heartfruit.",
            nil, {{"Ripened Heartfruit"}},
            forage = {"Ripened Heartfruit"}},
        -- 13
        {"Innothule Swamp", "Forage Speckled Molded Mushroom.",
            nil, {{"Speckled Molded Mushroom"}},
            forage = {"Speckled Molded Mushroom"}},
        -- 14
        {"Misty Thicket", "Forage Sweetened Mudroot.",
            nil, {{"Sweetened Mudroot"}},
            forage = {"Sweetened Mudroot"}},
        -- 15
        {"Misty Thicket", "Combine four foraged items in the Shiny Tin Bowl.",
            nil, {{"Hardened Mixture"}},
            combine = {container = "Shiny Tin Bowl", items = {"Chilled Tundra Root", "Ripened Heartfruit", "Speckled Molded Mushroom", "Sweetened Mudroot"}, skipIfHave = "Hardened Mixture"}},
        -- 16
        {"Timorous Deep", "Speak to Alrik Farsight for Crushed Pot.",
            nil, {{"Crushed Pot"}},
            dialogue = {npc = "Alrik Farsight", phrase = "i will take the artifact"}},
        -- 17
        {"Southern Felwithe", "Give Crushed Pot to Farios Elianos for Grocery List.",
            nil, {{"Grocery List"}},
            turnin = {npc = "Farios Elianos", items = {{"Crushed Pot", 1}}}},
        -- 18
        {"Felwithe", "Give Grocery List to Merchant Nora for Bag of Provisions.",
            nil, {{"Bag of Provisions"}},
            turnin = {npc = "Merchant Nora", items = {{"Grocery List", 1}}}},
        -- 19
        {"Southern Felwithe", "Give Bag of Provisions to Farios Elianos for Receipt.",
            nil, {{"Receipt"}},
            turnin = {npc = "Farios Elianos", items = {{"Bag of Provisions", 1}}}},
        -- 20
        {"Timorous Deep", "Give Receipt to Alrik Farsight for Ancient Pattern.",
            nil, {{"Ancient Pattern"}},
            turnin = {npc = "Alrik Farsight", items = {{"Receipt", 1}}}},
        -- 21
        {"Firiona Vie", "Forage Rose of Firiona.",
            nil, {{"Rose of Firiona"}},
            forage = {"Rose of Firiona"}},
        -- 22
        {"Surefall Glade", "Give Rose of Firiona to Merdan Fleetfoot for Wood Painting.",
            nil, {{"Wood Painting"}},
            turnin = {npc = "Merdan Fleetfoot", items = {{"Rose of Firiona", 1}}, phrasesBefore = {"Who is Niera"}}},
        -- 23
        {"Frontier Mountains", "Give Wood Painting to a human skeleton for Silver Chained Locket.",
            nil, {{"Silver Chained Locket"}},
            turnin = {npc = "a human skeleton", items = {{"Wood Painting", 1}}, loc = {x = -900, y = -820, z = 0}}},
        -- 24
        {"Surefall Glade", "Give Silver Chained Locket to Niera Farbreeze for Platinum Speckled Powder.",
            nil, {{"Platinum Speckled Powder"}},
            turnin = {npc = "Niera Farbreeze", items = {{"Silver Chained Locket", 1}}}},
        -- 25
        {"City of Mist", "Loot Jade Reaver from a black reaver.",
            {"a black reaver"}, {{"Jade Reaver"}}},
        -- 26
        {"North Kaladim", "Give Jade Reaver to Kinlo Strongarm for Enchanted Clay.",
            nil, {{"Enchanted Clay"}},
            turnin = {npc = "Kinlo Strongarm", items = {{"Jade Reaver", 1}}}},
        -- 27
        {"North Kaladim", "Use a pottery wheel with Ancient Pattern, Platinum Speckled Powder and Enchanted Clay for Runecrested Bowl.",
            nil, {{"Runecrested Bowl"}},
            manual = "Use a pottery wheel with Ancient Pattern, Platinum Speckled Powder and Enchanted Clay for Runecrested Bowl."},
        -- 28
        {"Misty Thicket", "Give Hardened Mixture, Runecrested Bowl to Ella Foodcrafter for Softly Glowing Stone.",
            nil, {{"Softly Glowing Stone"}},
            turnin = {npc = "Ella Foodcrafter", items = {{"Hardened Mixture", 1}, {"Runecrested Bowl", 1}}}},
        -- 29
        {"Karnor's Castle", "Bring Summoned: Firefly Globe and Spell: Resurrection to trigger Venril Sathir, then loot Pulsing Green Stone.",
            {"Venril Sathir"}, {{"Pulsing Green Stone"}},
            turnins = {{npc = "Venril Sathir's remains", items = {{"Summoned: Firefly Globe", 1}}, skipIfPresent = "Spirit of Venril Sathir"}, {npc = "Spirit of Venril Sathir", items = {{"Spell: Resurrection", 1}}}}},
        -- 30
        {"Firiona Vie", "Give Pulsing Green Stone, Softly Glowing Stone to Foloal Stormforest for Warmly Glowing Stone.",
            nil, {{"Warmly Glowing Stone"}},
            turnin = {npc = "Foloal Stormforest", items = {{"Pulsing Green Stone", 1}, {"Softly Glowing Stone", 1}}}},
        -- 31
        {"Misty Thicket", "Give Warmly Glowing Stone to Ella Foodcrafter for Elaborate Scimitar.",
            nil, {{"Elaborate Scimitar", "Elaborate Simitar"}},
            turnin = {npc = "Ella Foodcrafter", items = {{"Warmly Glowing Stone", 1}}}},
        -- 32
        {"Lake Rathetear", "Loot Clean Lakewater from a corrupted shaman.",
            {"a corrupted shaman"}, {{"Clean Lakewater"}},
            placeholders = {"a tainted aquagoblin", "an aquagoblin"}},
        -- 33
        {"Rathe Mountains", "Loot Ancient Rock from a corrupted hill giant.",
            {"a corrupted hill giant"}, {{"Ancient Rock"}},
            placeholders = {"a tainted hill giant", "a hill giant"}},
        -- 34
        {"Everfrost Peaks", "Loot Chunk of Tundra from a corrupted wooly mammoth.",
            {"a corrupted wooly mammoth"}, {{"Chunk of Tundra"}},
            placeholders = {"a tainted wooly mammoth", "a wooly mammoth", "a wooly mammoth calf"}},
        -- 35
        {"North Karana", "Give Clean Lakewater, Ancient Rock, Chunk of Tundra to a withered treant for Warm Pulsing Treant Heart.",
            nil, {{"Warm Pulsing Treant Heart"}},
            turnin = {npc = "a withered treant", items = {{"Clean Lakewater", 1}, {"Ancient Rock", 1}, {"Chunk of Tundra", 1}}, loc = {x = -1050, y = 1200, z = 0}}},
        -- 36
        {"South Karana", "Give Warm Pulsing Treant Heart to Yeka Las for Cleansed Spirit of Antonica.",
            nil, {{"Cleansed Spirit of Antonica"}},
            turnin = {npc = "Yeka Las", items = {{"Warm Pulsing Treant Heart", 1}}}},
        -- 37
        {"Ocean of Tears", "Loot Ocean of Tears Seavines from a corrupted seafury cyclops.",
            {"a corrupted seafury cyclops"}, {{"Ocean of Tears Seavines"}},
            placeholders = {"a tainted seafury cyclops", "a seafury cyclops"}},
        -- 38
        {"Kedge Keep", "Loot Kedge Cave Crystals from a corrupted seahorse.",
            {"a corrupted seahorse"}, {{"Kedge Cave Crystals"}},
            placeholders = {"a tainted seahorse", "a seahorse"}},
        -- 39
        {"Lesser Faydark", "Loot Green Heartwood Branch from a corrupted brownie.",
            {"a corrupted brownie"}, {{"Green Heartwood Branch"}},
            placeholders = {"a tainted brownie", "a brownie", "a brownie scout"}},
        -- 40
        {"Lesser Faydark", "Give Ocean of Tears Seavines, Kedge Cave Crystals, Green Heartwood Branch to a pained unicorn for Gleaming Unicorn Horn.",
            nil, {{"Gleaming Unicorn Horn"}},
            turnin = {npc = "a pained unicorn", items = {{"Ocean of Tears Seavines", 1}, {"Kedge Cave Crystals", 1}, {"Green Heartwood Branch", 1}}}},
        -- 41
        {"Ak'Anon", "Give Gleaming Unicorn Horn to Silox Azrix for Cleansed Spirit of Faydwer.",
            nil, {{"Cleansed Spirit of Faydwer"}},
            turnin = {npc = "Silox Azrix", items = {{"Gleaming Unicorn Horn", 1}}}},
        -- 42
        {"Emerald Jungle", "Loot Green Tree Bark from a corrupted gorilla.",
            {"a corrupted gorilla"}, {{"Green Tree Bark"}},
            placeholders = {"a tainted gorilla", "a tottering gorilla"}},
        -- 43
        {"Lake of Ill Omen", "Loot Pure Lakewater from a corrupted barracuda.",
            {"a corrupted barracuda"}, {{"Pure Lakewater"}},
            placeholders = {"a tainted barracuda", "a deepwater barracuda"}},
        -- 44
        {"Swamp of No Hope", "Loot Froglok Essence from Ulump Pujluk.",
            {"Ulump Pujluk"}, {{"Froglok Essence"}},
            dialogue = {npc = "Ulump Pujluk", phrase = "what corruption"}},
        -- 45
        {"Timorous Deep", "Loot Pod of Seawater from Faydedar.",
            {"Faydedar"}, {{"Pod of Seawater"}},
            turnin = {npc = "Dolgin Codslayer", items = {{"Froglok Essence", 1}}, skipIfPresent = "Faydedar"}},
        -- 46
        {"The Overthere", "Give Green Tree Bark, Pure Lakewater, Froglok Essence, Pod of Seawater to Nekexin Virulence for Cleansed Spirit of Kunark.",
            nil, {{"Cleansed Spirit of Kunark"}},
            turnin = {npc = "Nekexin Virulence", items = {{"Green Tree Bark", 1}, {"Pure Lakewater", 1}, {"Froglok Essence", 1}, {"Pod of Seawater", 1}}}},
        -- 47
        {"North Karana", "Give Cleansed Spirit of Antonica, Cleansed Spirit of Faydwer, Cleansed Spirit of Kunark, Elaborate Scimitar,Elaborate Simitar to Xanuusus for Nature Walker's Scimitar.",
            nil, {{"Nature Walker's Scimitar", "Nature Walkers Scimitar"}},
            turnin = {npc = "Xanuusus", items = {{"Cleansed Spirit of Antonica", 1}, {"Cleansed Spirit of Faydwer", 1}, {"Cleansed Spirit of Kunark", 1}, {{"Elaborate Scimitar", "Elaborate Simitar"}, 1}}}},
    },
}
