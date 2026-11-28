return {
    title = "Bard 1.0 / Singing Short Sword",
    reward = "Singing Short Sword",
    skipWithItems = {{first = 17, next = 29, item = "Mystical Lute"}, {first = 1, next = 29, items = {{"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute"}}}, {first = 1, next = 28, items = {{"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute Head"}, {"Mystical Lute Body"}, {"Undead Dragongut Strings"}}}, {first = 1, next = 24, items = {{"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute Head"}}}, {first = 1, next = 17, items = {{"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}}}, {first = 1, next = 13, items = {{"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}}}, {first = 1, next = 6, items = {{"Maestro's Symphony Page 24 Top"}}}},
    resumeItems = {
        {29, {"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute"}},
        {28, {"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute Head"}, {"Mystical Lute Body"}, {"Undead Dragongut Strings"}},
        {24, {"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}, {"Mystical Lute Head"}},
        {17, {"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}, {"Maestro's Symphony Page 25"}},
        {13, {"Maestro's Symphony Page 24 Top"}, {"Maestro's Symphony Page 24 Bottom"}},
        {6, {"Maestro's Symphony Page 24 Top"}},
    },
    steps = {
        -- 1
        {"West Karana", "Speak to Konia Swiftfoot for Torch of Misty.",
            nil, {{"Torch of Misty"}},
            dialogue = {npc = "Konia Swiftfoot", phrase = "ready", loc = {x = -2440, y = -520, z = 0}}},
        -- 2
        {"Misty Thicket", "Give Torch of Misty to Fajio Knejo for Torch of Ro.",
            nil, {{"Torch of Ro"}},
            turnin = {npc = "Fajio Knejo", items = {{"Torch of Misty", 1}}, loc = {x = 575, y = -90, z = 0}}},
        -- 3
        {"South Ro", "Give Torch of Ro to Andad Filla for Torch of Rathe.",
            nil, {{"Torch of Rathe"}},
            turnin = {npc = "Andad Filla", items = {{"Torch of Ro", 1}}, loc = {x = -540, y = -370, z = 0}}},
        -- 4
        {"Lake Rathetear", "Give Torch of Rathe to Misty Tekcihta for Proof of Speed.",
            nil, {{"Proof of Speed"}},
            turnin = {npc = "Misty Tekcihta", items = {{"Torch of Rathe", 1}}, loc = {x = 2600, y = 2430, z = 0}}},
        -- 5
        {"West Karana", "Give Proof of Speed to Konia Swiftfoot for Maestro's Symphony Page 24 Top.",
            nil, {{"Maestro's Symphony Page 24 Top"}},
            turnin = {npc = "Konia Swiftfoot", items = {{"Proof of Speed", 1}}, loc = {x = -2440, y = -520, z = 0}}},
        -- 6
        {"South Karana", "Speak to Baenar Swiftsong for Solusek Mining Company Invoice.",
            nil, {{"Solusek Mining Company Invoice"}},
            dialogue = {npc = "Baenar Swiftsong", phrase = "doll", loc = {x = 100, y = -20, z = 0}}},
        -- 7
        {"Solusek's Eye", "Give Solusek Mining Company Invoice to Marfen Binkdirple for Mechanical Doll.",
            nil, {{"Mechanical Doll"}},
            turnin = {npc = "Marfen Binkdirple", items = {{"Solusek Mining Company Invoice", 1}}, loc = {x = -1070, y = -300, z = 0}}},
        -- 8
        {"Estate of Unrest", "Give Mechanical Doll to Serra for Note for Baenar.",
            nil, {{"Note for Baenar"}},
            turnin = {npc = "Serra", items = {{"Mechanical Doll", 1}}, loc = {x = -284, y = 690, z = 0}}},
        -- 9
        {"South Karana", "Give Note for Baenar to Baenar Swiftsong for Note to Maligar.",
            nil, {{"Note to Maligar"}},
            turnin = {npc = "Baenar Swiftsong", items = {{"Note for Baenar", 1}}, loc = {x = 100, y = -20, z = 0}}},
        -- 10
        {"West Karana", "Loot Maligar's Head from Maligar's Enraged Doppelganger or Maligar's Enraged Doppleganger.",
            {"Maligar's Enraged Doppelganger", "Maligar's Enraged Doppleganger"}, {{"Maligar's Head"}},
            turnin = {npc = "Maligar", items = {{"Note to Maligar", 1}}, charmSpells = {"Call of the Banshee", "Solon\'s Bewitching Bravura", "Solon\'s Song of the Sirens"}, loc = {x = -10900, y = 1250, z = 0}, skipIfPresent = {"Maligar's Enraged Doppelganger", "Maligar's Enraged Doppleganger"}}},
        -- 11
        {"South Karana", "Give Maligar's Head to Baenar Swiftsong for Mahlin's Mystical Bongos.",
            nil, {{"Mahlin's Mystical Bongos"}},
            turnin = {npc = "Baenar Swiftsong", items = {{"Maligar's Head", 1}}, loc = {x = 100, y = -20, z = 0}}},
        -- 12
        {"West Karana", "Give Mahlin's Mystical Bongos to Konia Swiftfoot for Maestro's Symphony Page 24 Bottom.",
            nil, {{"Maestro's Symphony Page 24 Bottom"}},
            turnin = {npc = "Konia Swiftfoot", items = {{"Mahlin's Mystical Bongos", 1}}, loc = {x = -2440, y = -520, z = 0}}},
        -- 13
        {"Rathe Mountains", "Loot Onyx Drake Gut from Blackwing.",
            {"Blackwing"}, {{"Onyx Drake Gut"}}},
        -- 14
        {"Burning Woods", "Loot Red Wurm Gut from Nezekezena or Phurzikon.",
            {"Nezekezena", "Phurzikon"}, {{"Red Wurm Gut"}},
            placeholders = {"a wurm"},
            patrol = {{x = 1030, y = 2800, z = 0, radius = 45}, {x = -2550, y = -270, z = 0, radius = 45}}},
        -- 15
        {"Skyfire Mountains", "Loot Chromodrac Gut from Eldrig the Old.",
            {"Eldrig the Old"}, {{"Chromodrac Gut"}},
            placeholders = {"a chromodrac", "a mature chromodrac"},
            patrol = {{x = -3900, y = 1630, z = 0, radius = 45}, {x = -4090, y = 550, z = 0, radius = 45}}},
        -- 16
        {"South Karana", "Give Onyx Drake Gut, Red Wurm Gut, Chromodrac Gut to Kelkim Menkia for Maestro's Symphony Page 25.",
            nil, {{"Maestro's Symphony Page 25"}},
            turnin = {npc = "Kelkim Menkia", items = {{"Onyx Drake Gut", 1}, {"Red Wurm Gut", 1}, {"Chromodrac Gut", 1}}, loc = {x = -3660, y = -240, z = 0}}},
        -- 17
        {"Ocean of Tears", "Loot Alluring Horn from Quag Maelstrom.",
            {"Quag Maelstrom"}, {{"Alluring Horn"}},
            placeholders = {"a seafury cyclops"}},
        -- 18
        {"Butcherblock Mountains", "Give Alluring Horn to Vedico Windwisper for Note to Forpar Fizfla.",
            nil, {{"Note to Forpar Fizfla"}},
            turnin = {npc = "Vedico Windwisper", items = {{"Alluring Horn", 1}}, loc = {x = 3010, y = 1020, z = 0}}},
        -- 19
        {"Steamfont Mountains", "Give Note to Forpar Fizfla to Forpar Fizfla for Forpar's Note to Himself.",
            nil, {{"Forpar's Note to Himself"}},
            turnin = {npc = "Forpar Fizfla", items = {{"Note to Forpar Fizfla", 1}}, loc = {x = -530, y = 95, z = 0}, phrasesAfter = {"component"}},
            dialogue = {npc = "Forpar Fizfla", phrase = "component", loc = {x = -530, y = 95, z = 0}}},
        -- 20
        {"Kedge Keep", "Loot Kedge Backbone from Phinigel Autropos.",
            {"Phinigel Autropos"}, {{"Kedge Backbone"}}},
        -- 21
        {"Plane of Fear", "Loot Amygdalan Tendril from an amygdalan warrior or an amygdalan knight.",
            {"an amygdalan warrior", "an amygdalan knight"}, {{"Amygdalan Tendril"}}},
        -- 22
        {"Karnor's Castle", "Loot Petrified Werewolf Skull from a drolvarg warlord.",
            {"a drolvarg warlord"}, {{"Petrified Werewolf Skull"}},
            placeholders = {"a drolvarg bodyguard"},
            camp = {x = -615, y = 30, z = 0, radius = 40}},
        -- 23
        {"Steamfont Mountains", "Give Forpar's Note to Himself, Kedge Backbone, Amygdalan Tendril, Petrified Werewolf Skull to Forpar Fizfla for Mystical Lute Head.",
            nil, {{"Mystical Lute Head"}},
            turnin = {npc = "Forpar Fizfla", items = {{"Forpar's Note to Himself", 1}, {"Kedge Backbone", 1}, {"Amygdalan Tendril", 1}, {"Petrified Werewolf Skull", 1}}, loc = {x = -530, y = 95, z = 0}}},
        -- 24
        {"Old Sebilis", "Loot Undead Dragongut Strings from Trakanon.",
            {"Trakanon"}, {{"Undead Dragongut Strings"}}},
        -- 25
        {"Permafrost Keep", "Loot White Dragon Scales from Lady Vox.",
            {"Lady Vox"}, {{"White Dragon Scales"}}},
        -- 26
        {"Nagafen's Lair", "Loot Red Dragon Scales from Lord Nagafen.",
            {"Lord Nagafen"}, {{"Red Dragon Scales"}}},
        -- 27
        {"Steamfont Mountains", "Bring Metal Bits from a forge, then give them and both dragon scales to Forpar Fizfla for Mystical Lute Body.",
            nil, {{"Mystical Lute Body"}},
            turnin = {npc = "Forpar Fizfla", items = {{"White Dragon Scales", 1}, {"Red Dragon Scales", 1}, {"Metal Bits", 1}}, loc = {x = -530, y = 95, z = 0}}},
        -- 28
        {"Steamfont Mountains", "Give Mystical Lute Head, Mystical Lute Body, Undead Dragongut Strings to Forpar Fizfla for Mystical Lute.",
            nil, {{"Mystical Lute"}},
            turnin = {npc = "Forpar Fizfla", items = {{"Mystical Lute Head", 1}, {"Mystical Lute Body", 1}, {"Undead Dragongut Strings", 1}}, loc = {x = -530, y = 95, z = 0}}},
        -- 29
        {"Dreadlands", "Give Maestro's Symphony Page 24 Top, Maestro's Symphony Page 24 Bottom, Maestro's Symphony Page 25, Mystical Lute to Baldric Slezaf for Singing Short Sword.",
            nil, {{"Singing Short Sword"}},
            turnin = {npc = "Baldric Slezaf", items = {{"Maestro's Symphony Page 24 Top", 1}, {"Maestro's Symphony Page 24 Bottom", 1}, {"Maestro's Symphony Page 25", 1}, {"Mystical Lute", 1}}, loc = {x = 9670, y = 775, z = 1045}}},
    },
}
