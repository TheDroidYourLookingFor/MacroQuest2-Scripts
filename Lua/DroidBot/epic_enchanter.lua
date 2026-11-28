local charmSpells = {"Command of Druzzil", "Beckon", "Boltran's Agacerie", "Allure", "Cajoling Whispers", "Beguile", "Charm"}

return {
    title = "Enchanter 1.0 / Staff of the Serpent",
    reward = "Staff of the Serpent",
    skipWithItems = {{first = 1, next = 35, items = {{"Bundle of Staves"}}}, {first = 1, next = 34, items = {{"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"3rd Piece of Staff", "Third Piece of Staff"}, {"4th Piece of Staff", "Fourth Piece of Staff"}}}, {first = 1, next = 29, items = {{"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"3rd Piece of Staff", "Third Piece of Staff"}, {"Jeb's Seal"}}}, {first = 1, next = 23, items = {{"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"Jeb's Seal"}}}, {first = 1, next = 18, items = {{"1st Piece of Staff", "First Piece of Staff"}, {"Jeb's Seal"}}}, {first = 1, next = 9, items = {{"Jeb's Seal"}}}, {first = 1, next = 8, items = {{"Copy of Notes"}}}},
    resumeItems = {
        {35, {"Bundle of Staves"}},
        {34, {"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"3rd Piece of Staff", "Third Piece of Staff"}, {"4th Piece of Staff", "Fourth Piece of Staff"}},
        {29, {"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"3rd Piece of Staff", "Third Piece of Staff"}, {"Jeb's Seal"}},
        {23, {"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"Jeb's Seal"}},
        {18, {"1st Piece of Staff", "First Piece of Staff"}, {"Jeb's Seal"}},
        {9, {"Jeb's Seal"}},
        {8, {"Copy of Notes"}},
    },
    steps = {
        -- 1
        {"Qeynos Catacombs", "Speak to Reania Jukle for Empty Ink Vial.",
            nil, {{"Empty Ink Vial"}},
            dialogue = {npc = "Reania Jukle", phrase = "find your own supply", loc = {x = -390, y = 390, z = 0}}},
        -- 2
        {"Lower Guk", "Charm a ghoul scribe and give it Empty Ink Vial.",
            nil, {{"Ink of the Dark"}},
            turnin = {npc = "a ghoul scribe", items = {{"Empty Ink Vial", 1}}, charmSpells = charmSpells}},
        -- 3
        {"Lower Guk", "Loot Shining Metallic Robe from the ghoul arch magus.",
            {"the ghoul arch magus"}, {{"Shining Metallic Robe", "Shining Metallic Robes"}},
            placeholders = {"a kor ghoul wizard"}},
        -- 4
        {"Ak'Anon", "Give Shining Metallic Robe,Shining Metallic Robes to Rilgor Plegnog for Mechanical Pen.",
            nil, {{"Mechanical Pen"}},
            turnin = {npc = "Rilgor Plegnog", items = {{{"Shining Metallic Robe", "Shining Metallic Robes"}, 1}}}},
        -- 5
        {"South Qeynos", "Buy a Quill and Piece of Parchment from Hanlore Escaval.",
            nil, {{"Quill"}, {"Piece of Parchment"}},
            buy = {npc = "Hanlore Escaval", items = {{"Quill", 1}, {"Piece of Parchment", 1}}, loc = {x = -570, y = 300, z = 0}}},
        -- 6
        {"West Karana", "Loot White Paper from Thrackin Griften.",
            {"Thrackin Griften"}, {{"White Paper"}},
            turnin = {npc = "Chrislin Baker", items = {{"Quill", 1}, {"Piece of Parchment", 1}}, skipIfPresent = "Thrackin Griften"},
            camp = {x = -11570, y = 860, z = 0, radius = 45}},
        -- 7
        {"Erudin", "Give Ink of the Dark, Mechanical Pen, White Paper to Stofo Olan for Copy of Notes.",
            nil, {{"Copy of Notes"}},
            turnin = {npc = "Stofo Olan", items = {{"Ink of the Dark", 1}, {"Mechanical Pen", 1}, {"White Paper", 1}}}},
        -- 8
        {"Burning Woods", "Give Copy of Notes to a sarnak imitator for Jeb's Seal.",
            nil, {{"Jeb's Seal"}},
            turnin = {npc = "a sarnak imitator", items = {{"Copy of Notes", 1}}, loc = {x = -4000, y = -1200, z = -180}}},
        -- 9
        {"East Cabilis", "Loot Xolion Rod from Vessel Drozlin.",
            {"Vessel Drozlin"}, {{"Xolion Rod"}}},
        -- 10
        {"Neriak Third Gate", "Loot Innoruuk's Word from Verina Tomb.",
            {"Verina Tomb"}, {{"Innoruuk's Word"}}},
        -- 11
        {"Chardok", "Loot Head of a Prince from Prince Selrach Di'Zok.",
            {"Prince Selrach Di'Zok"}, {{"Head of a Prince"}}},
        -- 12
        {"Southern Felwithe", "Give Head of a Prince to Joren Nobleheart for Chalice of Kings.",
            nil, {{"Chalice of Kings"}},
            turnin = {npc = "Joren Nobleheart", items = {{"Head of a Prince", 1}}}},
        -- 13
        {"Oggok", "Pick up Large Muddy Sandals.",
            nil, {{"Large Muddy Sandals"}},
            ground = {items = {"Large Muddy Sandals"}, loc = {x = 370, y = 220, z = 0}}},
        -- 14
        {"Oggok", "Give Large Muddy Sandals to Bozlum Blossom for Scribbled Parchment.",
            nil, {{"Scribbled Parchment"}},
            turnin = {npc = "Bozlum Blossom", items = {{"Large Muddy Sandals", 1}}}},
        -- 15
        {"Oggok", "Give Scribbled Parchment to Brokk Boxtripper for Gift to Bozlum.",
            nil, {{"Gift to Bozlum"}},
            turnin = {npc = "Brokk Boxtripper", items = {{"Scribbled Parchment", 1}}}},
        -- 16
        {"Oggok", "Give Gift to Bozlum to Bozlum Blossom for Snow Blossoms.",
            nil, {{"Snow Blossoms"}},
            turnin = {npc = "Bozlum Blossom", items = {{"Gift to Bozlum", 1}}}},
        -- 17
        {"The Overthere", "Obtain a sack from Modani Qu'Loni, combine its four components and hand in Sack for Modani.",
            nil, {{"1st Piece of Staff", "First Piece of Staff"}},
            turnins = {{npc = "Modani Qu'Loni", items = {{"Jeb's Seal", 1}}, reusable = true, skipIfHave = {"Enchanters Sack", "Enchanter's Sack", "Sack for Modani"}, phrasesAfter = {"I need a sack"}}, {npc = "Modani Qu'Loni", items = {{"Sack for Modani", 1}}}},
            dialogue = {npc = "Modani Qu'Loni", phrase = "I need a sack"},
            combine = {container = {"Enchanters Sack", "Enchanter's Sack"}, items = {"Xolion Rod", "Innoruuk's Word", "Chalice of Kings", "Snow Blossoms"}, skipIfHave = "Sack for Modani"}},
        -- 18
        {"South Ro", "Loot Spoon from Cazel.",
            {"Cazel"}, {{"Spoon"}}},
        -- 19
        {"The Overthere", "Pick up The One Key.",
            nil, {{"The One Key"}},
            ground = {items = {"The One Key"}, loc = {x = 3190, y = 2715, z = -48}}},
        -- 20
        {"Dalnir", "Pick up Lost Scroll.",
            nil, {{"Lost Scroll"}},
            ground = {items = {"Lost Scroll"}, loc = {x = 85, y = -120, z = -75}}},
        -- 21
        {"Plane of Sky", "Pick up Charm and Sacrifice.",
            nil, {{"Charm and Sacrifice", "Book of Charm and Sacrifice", "The Book of Charm and Sacrifice"}},
            ground = {items = {"Charm and Sacrifice", "Book of Charm and Sacrifice", "The Book of Charm and Sacrifice"}, loc = {x = 680, y = 610, z = -640}}},
        -- 22
        {"Ak'Anon", "Obtain a sack from Clockwork VIIX, combine its four components and hand in Sack for Mizzle.",
            nil, {{"2nd Piece of Staff", "Second Piece of Staff"}},
            turnins = {{npc = "Clockwork VIIX", items = {{"Jeb's Seal", 1}}, reusable = true, skipIfHave = {"Enchanters Sack", "Enchanter's Sack", "Sack for Mizzle"}, phrasesAfter = {"I need a sack"}}, {npc = "Clockwork VIIX", items = {{"Sack for Mizzle", 1}}}},
            dialogue = {npc = "Clockwork VIIX", phrase = "I need a sack"},
            combine = {container = {"Enchanters Sack", "Enchanter's Sack"}, items = {"Spoon", "The One Key", "Lost Scroll", {"Charm and Sacrifice", "Book of Charm and Sacrifice", "The Book of Charm and Sacrifice"}}, skipIfHave = "Sack for Mizzle"}},
        -- 23
        {"Firiona Vie", "Show Jeb’s Seal to Nadia and ask for four dull gems.",
            nil, {{"Dull Diamond"}, {"Dull Sapphire"}, {"Dull Emerald"}, {"Dull Ruby"}},
            turnin = {npc = "Nadia Starfeast", items = {{"Jeb's Seal", 1}}, reusable = true, phrasesAfter = {"diamond", "sapphire", "emerald", "ruby"}},
            dialogue = {npc = "Nadia Starfeast", phrases = {"diamond", "sapphire", "emerald", "ruby"}}},
        -- 24
        {"Kaesora", "Charm a spectral librarian and give it Dull Diamond.",
            nil, {{"Enchanted Diamond"}},
            turnin = {npc = "a spectral librarian", items = {{"Dull Diamond", 1}}, charmSpells = charmSpells}},
        -- 25
        {"Skyfire Mountains", "Charm Felia Goldwing and give it Dull Sapphire.",
            nil, {{"Enchanted Sapphire"}},
            turnin = {npc = "Felia Goldwing", items = {{"Dull Sapphire", 1}}, charmSpells = charmSpells}},
        -- 26
        {"The Overthere", "Charm Impaler Tzilug and give it Dull Emerald.",
            nil, {{"Enchanted Emerald"}},
            turnin = {npc = "Impaler Tzilug", items = {{"Dull Emerald", 1}}, charmSpells = charmSpells}},
        -- 27
        {"City of Mist", "Charm Wraith of Jaxion and give it Dull Ruby.",
            nil, {{"Enchanted Ruby"}},
            turnin = {npc = "Wraith of Jaxion", items = {{"Dull Ruby", 1}}, charmSpells = charmSpells}},
        -- 28
        {"Firiona Vie", "Obtain a sack from Nadia Starfeast, combine its four components and hand in Sack for Nadia.",
            nil, {{"3rd Piece of Staff", "Third Piece of Staff"}},
            turnins = {{npc = "Nadia Starfeast", items = {{"Jeb's Seal", 1}}, reusable = true, skipIfHave = {"Enchanters Sack", "Enchanter's Sack", "Sack for Nadia"}, phrasesAfter = {"I need a sack"}}, {npc = "Nadia Starfeast", items = {{"Sack for Nadia", 1}}}},
            dialogue = {npc = "Nadia Starfeast", phrase = "I need a sack"},
            combine = {container = {"Enchanters Sack", "Enchanter's Sack"}, items = {"Enchanted Diamond", "Enchanted Sapphire", "Enchanted Emerald", "Enchanted Ruby"}, skipIfHave = "Sack for Nadia"}},
        -- 29
        {"Plane of Fear", "Loot Head of the Serpent from Wraith of a Shissar or The Wraith of a Shissar.",
            {"Wraith of a Shissar", "The Wraith of a Shissar"}, {{"Head of the Serpent"}}},
        -- 30
        {"Plane of Hate", "Loot Essence of a Vampire from a forsaken revenant.",
            {"a forsaken revenant"}, {{"Essence of a Vampire"}}},
        -- 31
        {"Field of Bone", "Loot Sands of the Mystics from The Tangrin.",
            {"The Tangrin"}, {{"Sands of the Mystics"}}},
        -- 32
        {"The Hole", "Loot Essence of a Ghost from Ghost of Kindle or the Ghost of Kindle.",
            {"Ghost of Kindle", "the Ghost of Kindle"}, {{"Essence of a Ghost"}}},
        -- 33
        {"The Hole", "Obtain a sack from Polzin Mrid, combine its four components and hand in Sack for Polzin.",
            nil, {{"4th Piece of Staff", "Fourth Piece of Staff"}},
            turnins = {{npc = "Polzin Mrid", items = {{"Jeb's Seal", 1}}, reusable = true, skipIfHave = {"Enchanters Sack", "Enchanter's Sack", "Sack for Polzin"}, phrasesAfter = {"I need a sack"}}, {npc = "Polzin Mrid", items = {{"Sack for Polzin", 1}}}},
            dialogue = {npc = "Polzin Mrid", phrase = "I need a sack"},
            combine = {container = {"Enchanters Sack", "Enchanter's Sack"}, items = {"Head of the Serpent", "Essence of a Vampire", "Sands of the Mystics", "Essence of a Ghost"}, skipIfHave = "Sack for Polzin"}},
        -- 34
        {"The Hole", "Get another Enchanters Sack from Polzin and combine the four staff pieces.",
            nil, {{"Bundle of Staves"}},
            turnin = {npc = "Polzin Mrid", items = {{"Jeb's Seal", 1}}, reusable = true, skipIfHave = {"Enchanters Sack", "Enchanter's Sack"}, phrasesAfter = {"I need a sack"}},
            dialogue = {npc = "Polzin Mrid", phrase = "I need a sack"},
            combine = {container = {"Enchanters Sack", "Enchanter's Sack"}, items = {{"1st Piece of Staff", "First Piece of Staff"}, {"2nd Piece of Staff", "Second Piece of Staff"}, {"3rd Piece of Staff", "Third Piece of Staff"}, {"4th Piece of Staff", "Fourth Piece of Staff"}}, skipIfHave = "Bundle of Staves"}},
        -- 35
        {"Burning Woods", "Give Bundle of Staves to a sarnak imitator for Staff of the Serpent.",
            nil, {{"Staff of the Serpent"}},
            turnin = {npc = "a sarnak imitator", items = {{"Bundle of Staves", 1}}, loc = {x = -4000, y = -1200, z = -180}}},
    },
}
