return {
    title = "Ranger 1.0 / Swiftwind & Earthcaller",
    reward = "Earthcaller",
    skipWithItems = {{first = 1, next = 41, items = {{"Swiftwind"}, {"Refined Mithril Blade"}, {"Shattered Emerald of Corruption"}}}, {first = 1, next = 40, items = {{"Swiftwind"}, {"Refined Mithril Blade"}}}, {first = 1, next = 39, items = {{"Refined Ancient Sword"}, {"Refined Mithril Blade"}}}, {first = 1, next = 38, items = {{"Refined Ancient Sword"}, {"Small Bit of Mithril Ore"}}}, {first = 1, next = 32, items = {{"Ancient Longsword"}, {"Shiny Tin Bowl"}}}, {first = 1, next = 31, items = {{"Warmly Glowing Stone"}}}, {first = 1, next = 29, items = {{"Softly Glowing Stone"}}}, {first = 1, next = 28, items = {{"Runecrested Bowl"}, {"Hardened Mixture"}}}, {first = 1, next = 16, items = {{"Hardened Mixture"}, {"Shiny Tin Bowl"}}}, {first = 1, next = 11, items = {{"Shiny Tin Bowl"}}}, {first = 1, next = 10, items = {{"Earth Stained Note"}}}, {first = 1, next = 4, items = {{"Dark Metal Coin"}}}, {first = 1, next = 3, items = {{"Faelin's Ring"}}}, {first = 1, next = 2, items = {{"Worn Note"}}}},
    resumeItems = {
        {41, {"Swiftwind"}, {"Refined Mithril Blade"}, {"Shattered Emerald of Corruption"}},
        {40, {"Swiftwind"}, {"Refined Mithril Blade"}},
        {39, {"Refined Ancient Sword"}, {"Refined Mithril Blade"}},
        {38, {"Refined Ancient Sword"}, {"Small Bit of Mithril Ore"}},
        {32, {"Ancient Longsword"}, {"Shiny Tin Bowl"}},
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
        {"Burning Woods", "Give Warmly Glowing Stone to Telin Darkforest for Ancient Longsword.",
            nil, {{"Ancient Longsword"}},
            turnin = {npc = "Telin Darkforest", items = {{"Warmly Glowing Stone", 1}}}},
        -- 32
        {"The Hole", "Loot Soulbound Hammer from Jaeil the Insane.",
            {"Jaeil the Insane"}, {{"Soulbound Hammer"}},
            turnin = {npc = "Jaeil the Wretched", items = {{"Shiny Tin Bowl", 1}}, skipIfPresent = "Jaeil the Insane"}},
        -- 33
        {"Plane of Sky", "Loot Swirling Sphere of Color from an essence tamer.",
            {"an essence tamer"}, {{"Swirling Sphere of Color"}},
            placeholders = {"an essence carrier", "a soul carrier"}},
        -- 34
        {"Erudin Palace", "Give Soulbound Hammer to Mairee Silentone for Dwarven Smiths Hammer.",
            nil, {{"Dwarven Smiths Hammer"}},
            turnin = {npc = "Mairee Silentone", items = {{"Soulbound Hammer", 1}}}},
        -- 35
        {"Erudin Palace", "Give Dwarven Smiths Hammer, Swirling Sphere of Color to Mairee Silentone for Hammer of the Ancients.",
            nil, {{"Hammer of the Ancients"}},
            turnin = {npc = "Mairee Silentone", items = {{"Dwarven Smiths Hammer", 1}, {"Swirling Sphere of Color", 1}}}},
        -- 36
        {"North Kaladim", "Give Hammer of the Ancients to Kinlo Strongarm for Small Bit of Mithril Ore.",
            nil, {{"Small Bit of Mithril Ore"}},
            turnin = {npc = "Kinlo Strongarm", items = {{"Hammer of the Ancients", 1}}}},
        -- 37
        {"North Kaladim", "Give Ancient Longsword to Usbak the Old for Refined Ancient Sword.",
            nil, {{"Refined Ancient Sword"}},
            turnin = {npc = "Usbak the Old", items = {{"Ancient Longsword", 1}}}},
        -- 38
        {"North Kaladim", "Give Small Bit of Mithril Ore to Kinlo Strongarm for Refined Mithril Blade.",
            nil, {{"Refined Mithril Blade"}},
            turnin = {npc = "Kinlo Strongarm", items = {{"Small Bit of Mithril Ore", 1}}}},
        -- 39
        {"Burning Woods", "Give the Refined Ancient Sword to Telin, then to Faelin for Swiftwind.",
            nil, {{"Swiftwind"}},
            turnins = {{npc = "Telin Darkforest", items = {{"Refined Ancient Sword", 1}}, skipIfPresent = "Faelin Bloodbriar"}, {npc = "Faelin Bloodbriar", items = {{"Refined Ancient Sword", 1}}}}},
        -- 40
        {"Plane of Hate", "Loot Shattered Emerald of Corruption from Innoruuk or Maestro of Rancor or Master of Spite or Magi P`Tasa.",
            {"Innoruuk", "Maestro of Rancor", "Master of Spite", "Magi P`Tasa"}, {{"Shattered Emerald of Corruption"}}},
        -- 41
        {"North Karana", "Give Refined Mithril Blade, Shattered Emerald of Corruption to Xanuusus for Earthcaller.",
            nil, {{"Earthcaller"}},
            turnin = {npc = "Xanuusus", items = {{"Refined Mithril Blade", 1}, {"Shattered Emerald of Corruption", 1}}}},
    },
}
