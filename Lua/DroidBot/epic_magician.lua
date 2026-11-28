return {
    title = "Magician 1.0 / Orb of Mastery",
    reward = "Spell: Summon Orb",
    rewardAliases = {"Spell: Summon Orb", "Orb of Mastery"},
    skipWithItems = {{first = 1, next = 34, items = {{"Element of Fire"}, {"Element of Earth"}, {"Element of Water"}, {"Element of Wind"}}}, {first = 1, next = 30, items = {{"Element of Fire"}, {"Element of Earth"}, {"Element of Water"}}}, {first = 1, next = 26, items = {{"Element of Fire"}, {"Element of Earth"}}}, {first = 1, next = 17, items = {{"Element of Fire"}}}, {first = 1, next = 13, items = {{"Power of the Orb"}}}, {first = 1, next = 12, items = {{"Power of the Elements"}, {"Words of Mastery"}, {"Words of Magi'Kot"}}}},
    resumeItems = {
        {34, {"Element of Fire"}, {"Element of Earth"}, {"Element of Water"}, {"Element of Wind"}},
        {30, {"Element of Fire"}, {"Element of Earth"}, {"Element of Water"}},
        {26, {"Element of Fire"}, {"Element of Earth"}},
        {17, {"Element of Fire"}},
        {13, {"Power of the Orb"}},
        {12, {"Power of the Elements"}, {"Words of Mastery"}, {"Words of Magi'Kot"}},
    },
    steps = {
        -- 1
        {"Castle Mistmoore", "Loot Power of Wind from a gypsy dancer.",
            {"a gypsy dancer"}, {{"Power of Wind"}}},
        -- 2
        {"Solusek's Eye", "Loot Power of Fire from a blazing elemental or a lava elemental.",
            {"a blazing elemental", "a lava elemental"}, {{"Power of Fire"}}},
        -- 3
        {"Lesser Faydark", "Loot Power of Earth from a fairy guard or a faerie guard.",
            {"a fairy guard", "a faerie guard"}, {{"Power of Earth"}}},
        -- 4
        {"Kaesora", "Loot Power of Water from a ravener or a frenzied ravener or a skeletal ravener.",
            {"a ravener", "a frenzied ravener", "a skeletal ravener"}, {{"Power of Water"}}},
        -- 5
        {"Butcherblock Mountains", "Give Power of Wind, Power of Fire, Power of Earth, Power of Water to Walnan for Power of the Elements.",
            nil, {{"Power of the Elements"}},
            turnin = {npc = "Walnan", items = {{"Power of Wind", 1}, {"Power of Fire", 1}, {"Power of Earth", 1}, {"Power of Water", 1}}}},
        -- 6
        {"Najena", "Collect four Mastery pages, a broom, and a shovel in Najena.",
            {"a magician", "a goblin magician", "Ekeros", "Linara Parlone", "an injured halfling"}, {{"Torn Page of Mastery Earth", "Torn Words of Mastery Earth"}, {"Torn Page of Mastery Fire", "Torn Words of Mastery Fire"}, {"Torn Page of Mastery Water", "Torn Words of Mastery Water"}, {"Torn Page of Mastery Wind", "Torn Words of Mastery Wind"}, {"Broom"}, {"Shovel"}}},
        -- 7
        {"Najena", "Give Torn Page of Mastery Earth,Torn Words of Mastery Earth, Torn Page of Mastery Fire,Torn Words of Mastery Fire, Torn Page of Mastery Water,Torn Words of Mastery Water, Torn Page of Mastery Wind,Torn Words of Mastery Wind to Akksstaff for Words of Mastery.",
            nil, {{"Words of Mastery"}},
            turnin = {npc = "Akksstaff", items = {{{"Torn Page of Mastery Earth", "Torn Words of Mastery Earth"}, 1}, {{"Torn Page of Mastery Fire", "Torn Words of Mastery Fire"}, 1}, {{"Torn Page of Mastery Water", "Torn Words of Mastery Water"}, 1}, {{"Torn Page of Mastery Wind", "Torn Words of Mastery Wind"}, 1}}}},
        -- 8
        {"Kithicor Forest", "Loot Torn Page of Magi'kot pg. 1 from a dread wolf or a dreaded wolf or an enraged dread wolf.",
            {"a dread wolf", "a dreaded wolf", "an enraged dread wolf"}, {{"Torn Page of Magi'kot pg. 1", "Torn Page of Magi'kot Page 1"}}},
        -- 9
        {"Estate of Unrest", "Loot Torn Page of Magi'kot pg. 2 from a tentacle terror or a dark terror.",
            {"a tentacle terror", "a dark terror"}, {{"Torn Page of Magi'kot pg. 2", "Torn Page of Magi'kot Page 2"}}},
        -- 10
        {"Lower Guk", "Loot Torn Page of Magi'kot pg. 3 from a bloodthirsty ghoul.",
            {"a bloodthirsty ghoul"}, {{"Torn Page of Magi'kot pg. 3", "Torn Page of Magi'kot Page 3"}}},
        -- 11
        {"West Commonlands", "Give Torn Page of Magi'kot pg. 1,Torn Page of Magi'kot Page 1, Torn Page of Magi'kot pg. 2,Torn Page of Magi'kot Page 2, Torn Page of Magi'kot pg. 3,Torn Page of Magi'kot Page 3 to Jahsohn Aksot for Words of Magi'Kot.",
            nil, {{"Words of Magi'Kot"}},
            turnin = {npc = "Jahsohn Aksot", items = {{{"Torn Page of Magi'kot pg. 1", "Torn Page of Magi'kot Page 1"}, 1}, {{"Torn Page of Magi'kot pg. 2", "Torn Page of Magi'kot Page 2"}, 1}, {{"Torn Page of Magi'kot pg. 3", "Torn Page of Magi'kot Page 3"}, 1}}}},
        -- 12
        {"Lake Rathetear", "Give Power of the Elements, Words of Mastery, Words of Magi'Kot to Rykas for Power of the Orb.",
            nil, {{"Power of the Orb"}},
            turnin = {npc = "Rykas", items = {{"Power of the Elements", 1}, {"Words of Mastery", 1}, {"Words of Magi'Kot", 1}}}},
        -- 13
        {"Burning Woods", "Loot Burning Embers from Nezekezena or Phurzikon or Gylton.",
            {"Nezekezena", "Phurzikon", "Gylton"}, {{"Burning Embers"}},
            patrol = {{x = 1030, y = 2800, z = 0, radius = 45}, {x = -2550, y = -270, z = 0, radius = 45}},
            placeholders = {"a wurm"}},
        -- 14
        {"Kedge Keep", "Loot Blazing Wand from Undertow.",
            {"Undertow"}, {{"Blazing Wand"}}},
        -- 15
        {"City of Mist", "Loot Torch of the Elements from Neh'Ashiir or Neh'Ashirr.",
            {"Neh'Ashiir", "Neh'Ashirr"}, {{"Torch of the Elements"}},
            placeholders = {"a black reaver"}},
        -- 16
        {"Skyfire Mountains", "Give Burning Embers, Blazing Wand, Torch of the Elements, Power of the Orb to Jennus Lyklobar for Element of Fire.",
            nil, {{"Element of Fire"}},
            turnin = {npc = "Jennus Lyklobar", items = {{"Burning Embers", 1}, {"Blazing Wand", 1}, {"Torch of the Elements", 1}, {"Power of the Orb", 1}}}},
        -- 17
        {"Plane of Hate", "Loot Staff of Elemental Mastery: Earth from Magi P'Tasa or a forsaken revenant.",
            {"Magi P'Tasa", "a forsaken revenant"}, {{"Staff of Elemental Mastery: Earth"}}},
        -- 18
        {"Burning Woods", "Loot Dirt of Underfoot from Slixin Klex.",
            {"Slixin Klex"}, {{"Dirt of Underfoot"}}},
        -- 19
        {"Castle Mistmoore", "Loot Gargoyle Eye from a gargoyle or a gargoyle guard.",
            {"a gargoyle", "a gargoyle guard"}, {{"Gargoyle Eye"}}},
        -- 20
        {"Rathe Mountains", "Loot Hill Giant Toes from a hill giant.",
            {"a hill giant"}, {{"Hill Giant Toes"}}},
        -- 21
        {"Temple of Solusek Ro", "Bring a Ruby and give Vira all four components for Shovel of Ponz.",
            nil, {{"Shovel of Ponz"}},
            turnin = {npc = "Vira", items = {{"Gargoyle Eye", 1}, {"Hill Giant Toes", 1}, {"Ruby", 1}, {"Shovel", 1}}}},
        -- 22
        {"Ocean of Tears", "Loot Cyclops Toes from a cyclops or a seafury cyclops.",
            {"a cyclops", "a seafury cyclops"}, {{"Cyclops Toes"}}},
        -- 23
        {"North Karana", "Loot Griffon Feathers from a griffon or a griffenne or a griffawn.",
            {"a griffon", "a griffenne", "a griffawn"}, {{"Griffon Feathers", "Griffin Feathers"}}},
        -- 24
        {"Temple of Solusek Ro", "Bring a Star Ruby and give Vira all four components for the broom.",
            nil, {{"Broom of Trilon", "Broom of Trilion"}},
            turnin = {npc = "Vira", items = {{"Cyclops Toes", 1}, {{"Griffon Feathers", "Griffin Feathers"}, 1}, {"Star Ruby", 1}, {"Broom", 1}}}},
        -- 25
        {"Firiona Vie", "Give Staff of Elemental Mastery: Earth, Dirt of Underfoot, Shovel of Ponz, Broom of Trilon,Broom of Trilion to Tiblner Milnik for Element of Earth.",
            nil, {{"Element of Earth"}},
            turnin = {npc = "Tiblner Milnik", items = {{"Staff of Elemental Mastery: Earth", 1}, {"Dirt of Underfoot", 1}, {"Shovel of Ponz", 1}, {{"Broom of Trilon", "Broom of Trilion"}, 1}}}},
        -- 26
        {"East Karana", "Loot Rain of Karana from Tarbul Earthstrider.",
            {"Tarbul Earthstrider"}, {{"Rain of Karana"}},
            placeholders = {"a rogue lion"}},
        -- 27
        {"Kedge Keep", "Loot Staff of Elemental Mastery: Water from Phinigel Autropos.",
            {"Phinigel Autropos"}, {{"Staff of Elemental Mastery: Water"}}},
        -- 28
        {"The Overthere", "Loot Tears of Erollisi from Captain Rottgrime.",
            {"Captain Rottgrime"}, {{"Tears of Erollisi"}}},
        -- 29
        {"Dagnor's Cauldron", "Give Rain of Karana, Staff of Elemental Mastery: Water, Tears of Erollisi to Jinalis Andir for Element of Water.",
            nil, {{"Element of Water"}},
            turnin = {npc = "Jinalis Andir", items = {{"Rain of Karana", 1}, {"Staff of Elemental Mastery: Water", 1}, {"Tears of Erollisi", 1}}}},
        -- 30
        {"South Karana", "Loot Pegasus Feather Cloak from Quillmane.",
            {"Quillmane"}, {{"Pegasus Feather Cloak"}}},
        -- 31
        {"The Hole", "Loot Elemental Binder from an elemental or an elemental warrior or an elemental construct.",
            {"an elemental", "an elemental warrior", "an elemental construct"}, {{"Elemental Binder"}}},
        -- 32
        {"Plane of Sky", "Loot Crown of Elemental Mastery from island 7 mobs or obtain it through trade.",
            {"a sphinx", "a thunder spirit", "a thought stealer", "Protector of Sky"}, {{"Crown of Elemental Mastery"}}},
        -- 33
        {"Plane of Sky", "Give Crown of Elemental Mastery, Pegasus Feather Cloak, Elemental Binder to Kihun Solstin for Element of Wind.",
            nil, {{"Element of Wind"}},
            turnin = {npc = "Kihun Solstin", items = {{"Crown of Elemental Mastery", 1}, {"Pegasus Feather Cloak", 1}, {"Elemental Binder", 1}}}},
        -- 34
        {"Plane of Sky", "Give Element of Fire, Element of Earth, Element of Water, Element of Wind to Master of Elements for Spell: Summon Orb.",
            nil, {{"Spell: Summon Orb", "Orb of Mastery"}},
            turnin = {npc = "Master of Elements", items = {{"Element of Fire", 1}, {"Element of Earth", 1}, {"Element of Water", 1}, {"Element of Wind", 1}}},
            dialogue = {npc = "Kihun Solstin", phrase = "I want to see the master", skipIfPresent = "Master of Elements"}},
    },
}
