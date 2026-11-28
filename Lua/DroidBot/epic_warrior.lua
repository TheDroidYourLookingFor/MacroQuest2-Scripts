local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = 'Warrior 1.0 / Jagged Blade of War',
    reward = 'Jagged Blade of War',
    skipWithItems = {
        {first = 1, next = 14, item = 'Red Scabbard'},
        {first = 14, next = 16, item = 'Ancient Sword Blade'},
        {first = 16, next = 17, item = 'Ancient Blade'},
        {first = 17, next = 19, item = 'Jeweled Dragon Head Hilt'},
        {first = 19, next = 23, item = 'Finely Crafted Dragon Head Hilt'},
    },
    resumeItems = {
        {23, {'Red Scabbard'}, {'Ancient Sword Blade'}, {'Ancient Blade'}, {'Jeweled Dragon Head Hilt'}, {'Finely Crafted Dragon Head Hilt'}},
        {19, {'Red Scabbard'}, {'Ancient Sword Blade'}, {'Ancient Blade'}, {'Jeweled Dragon Head Hilt'}},
        {17, {'Red Scabbard'}, {'Ancient Sword Blade'}, {'Ancient Blade'}},
        {16, {'Red Scabbard'}, {'Ancient Sword Blade'}},
        {14, {'Red Scabbard'}},
        {13, {"Tenal's Note to Kargek"}, {'Spiroc Wingblade'}},
        {11, {'Mark of the Sword'}},
        {6, {'Totem of Fiery War'}},
        {4, {'Totem of the Freezing War'}},
        {3, {"Redblade's Legacy"}},
        {2, {'Wax Sealed Note'}},
    },
    steps = {
        -- 1
        {'East Freeport', 'Hail Kargek Redblade and ask how to help to receive Wax Sealed Note.',
            nil, {{'Wax Sealed Note'}},
            dialogue = {npc = 'Kargek Redblade', phrases = {'HAIL', 'what favor', 'I will help'}, loc = eqLoc(-1015, -245, -52)}},
        -- 2
        {'Feerrott', 'Give Wax Sealed Note to Oknoggin Stonesmacker in The Feerrott for Tiny Lute.',
            nil, {{'Tiny Lute'}},
            turnin = {npc = 'Oknoggin Stonesmacker', items = {{'Wax Sealed Note', 1}}, loc = eqLoc(950, 1520, 25)}},
        -- 3
        {'East Freeport', "Give Tiny Lute to Kargek Redblade for Redblade's Legacy.",
            nil, {{"Redblade's Legacy"}},
            turnin = {npc = 'Kargek Redblade', items = {{'Tiny Lute', 1}}, loc = eqLoc(-1015, -245, -52)}},
        -- 4
        {'East Karana', "Give Redblade's Legacy to Tenal Redblade below the Highpass gorge for Totem of the Freezing War.",
            nil, {{'Totem of the Freezing War'}},
            turnin = {npc = 'Tenal Redblade', items = {{"Redblade's Legacy", 1}}, loc = eqLoc(-1850, 3550, 10)}},
        -- 5
        {'Permafrost Keep', 'Defeat ice goblin wizards in Permafrost Keep to loot Heart of Frost.',
            {'an ice goblin wizard', 'a goblin wizard'}, {{'Heart of Frost'}},
            placeholders = {'an ice goblin', 'a goblin warrior', 'a goblin shaman'},
            camp = eqLoc(320, -180, 4, 45)},
        -- 6
        {'East Karana', 'Give Totem of the Freezing War and Heart of Frost to Tenal Redblade for Totem of Fiery War.',
            nil, {{'Totem of Fiery War'}},
            turnin = {npc = 'Tenal Redblade', items = {{'Totem of the Freezing War', 1}, {'Heart of Frost', 1}}, loc = eqLoc(-1850, 3550, 10)}},
        -- 7
        {'Emerald Jungle', 'Defeat Severilous in Emerald Jungle and loot Green Dragon Scales.',
            {'Severilous'}, {{'Green Dragon Scales'}},
            camp = eqLoc(120, 3450, -300, 50)},
        -- 8
        {"Nagafen's Lair", 'Defeat Lord Nagafen (or Zordak Ragefire / Talendor) and loot Red Dragon Scales.',
            {'Lord Nagafen'}, {{'Red Dragon Scales'}},
            camp = eqLoc(-1080, -820, 52, 50)},
        -- 9
        {'Plane of Hate', 'Defeat Maestro of Rancor in Plane of Hate and loot Hand of the Maestro.',
            {'Hand of the Maestro'}, {{'Hand of the Maestro'}},
            camp = eqLoc(-260, -320, -50, 45)},
        -- 10
        {'East Karana', 'Give Totem of Fiery War, Green Dragon Scales and Red Dragon Scales to Tenal Redblade for Mark of the Sword.',
            nil, {{'Mark of the Sword'}},
            turnin = {
                npc = 'Tenal Redblade',
                items = {
                    {'Totem of Fiery War', 1},
                    {'Green Dragon Scales', 1},
                    {'Red Dragon Scales', 1},
                },
                loc = eqLoc(-1850, 3550, 10),
            }},
        -- 11
        {'Plane of Sky', 'Defeat The Spiroc Lord on Island 5 in Plane of Sky and loot Spiroc Wingblade.',
            {'The Spiroc Lord', 'the spiroc lord'}, {{'Spiroc Wingblade'}},
            placeholders = {'a spiroc vanquisher', 'a spiroc arbiter', 'a spiroc caller'},
            camp = eqLoc(520, -890, 515, 50)},
        -- 12
        {'East Karana', "Give Mark of the Sword and Hand of the Maestro to Tenal Redblade for Tenal's Note to Kargek.",
            nil, {{"Tenal's Note to Kargek"}, {'Spiroc Wingblade'}},
            turnin = {npc = 'Tenal Redblade', items = {{'Mark of the Sword', 1}, {'Hand of the Maestro', 1}}, loc = eqLoc(-1850, 3550, 10)}},
        -- 13
        {'East Freeport', "Give Tenal's Note and Spiroc Wingblade to Kargek Redblade for Red Scabbard.",
            nil, {{'Red Scabbard'}},
            turnin = {npc = 'Kargek Redblade', items = {{"Tenal's Note to Kargek", 1}, {'Spiroc Wingblade', 1}}, loc = eqLoc(-1015, -245, -52)}},
        -- 14
        {'Ocean of Tears', 'Defeat Denkin Strongpick for Ancient Sword Blade, or obtain the blade through his alternate hand-in.',
            {'Denkin Strongpick', 'Denken Strongpick'}, {{'Ancient Sword Blade'}}},
        -- 15
        {'Ocean of Tears', 'Give Block of Permafrost, Keg of Vox Tail Ale, and two Rebreathers to Denken Strongpick on Aviak Island for Ancient Sword Blade.',
            nil, {{'Ancient Sword Blade'}},
            turnin = {
                npc = {'Denkin Strongpick', 'Denken Strongpick'},
                items = {{'Block of Permafrost', 1}, {'Keg of Vox Tail Ale', 1}, {'Rebreather', 2}},
                loc = eqLoc(-1800, 2400, 20),
            }},
        -- 16
        {'Chardok', "Defeat Queen Velazul Di'Zok in Chardok and loot Ancient Blade.",
            {"Queen Velazul Di'Zok", 'Queen Velazul Di`Zok'}, {{'Ancient Blade'}},
            camp = eqLoc(-760, -120, -230, 45)},
        -- 17
        {'Lake Rathetear', 'Pick up Unjeweled Dragon Head Hilt underwater beneath the Aviak tower in Lake Rathetear.',
            nil, {{'Unjeweled Dragon Head Hilt'}},
            ground = {items = {'Unjeweled Dragon Head Hilt', 'IT'}, loc = eqLoc(2512, 924, -198)}},
        -- 18
        {'East Freeport', 'Give Unjeweled Dragon Head Hilt, Diamond, Black Sapphire, and Jacinth to Wenden Blackhammer for Jeweled Dragon Head Hilt.',
            nil, {{'Jeweled Dragon Head Hilt'}},
            turnin = {
                npc = 'Wenden Blackhammer',
                items = {
                    {'Unjeweled Dragon Head Hilt', 1},
                    {'Diamond', 1},
                    {'Black Sapphire', 1},
                    {'Jacinth', 1},
                },
                loc = eqLoc(-1025, -260, -52),
            }},
        -- 19
        {'Timorous Deep', 'Pick up Severely Damaged Dragon Head Hilt beside the Black King on the Chessboard island in Timorous Deep.',
            nil, {{'Severely Damaged Dragon Head Hilt'}},
            ground = {items = {'Severely Damaged Dragon Head Hilt', 'IT'}, loc = eqLoc(-4250, -3420, 25)}},
        -- 20
        {'Dreadlands', 'Defeat mountain giant patriarchs in Dreadlands for Giant Sized Monocle (skip if Rejesiam Ore is already held).',
            {'a mountain giant patriarch'}, {{'Giant Sized Monocle', 'Rejesiam Ore'}},
            placeholders = {'a mountain giant', 'a mountain giant tumb'},
            camp = eqLoc(2100, 3800, 180, 55)},
        -- 21
        {'Frontier Mountains', 'Trade Giant Sized Monocle to Mentrax Mountainbone in the giant fort cave for Rejesiam Ore, then collect Ball of Everliving Golem in Plane of Fear if needed.',
            nil, {{'Rejesiam Ore'}},
            turnin = {npc = 'Mentrax Mountainbone', items = {{'Giant Sized Monocle', 1}}, loc = eqLoc(-85, -3100, 120)}},
        -- 22
        {'Plane of Fear', 'Defeat Dread, Fright, or Terror in Plane of Fear for Ball of Everliving Golem.',
            {'Dread', 'Fright', 'Terror'}, {{'Ball of Everliving Golem'}},
            camp = eqLoc(-250, -680, 15, 50)},
        -- 23
        {'East Freeport', 'Give Severely Damaged Dragon Head Hilt, Rejesiam Ore, and Ball of Everliving Golem to Wenden Blackhammer for Finely Crafted Dragon Head Hilt, then combine both hilts and both blades inside Red Scabbard for Jagged Blade of War!',
            nil, {{'Jagged Blade of War'}},
            turnin = {
                npc = 'Wenden Blackhammer',
                items = {
                    {'Severely Damaged Dragon Head Hilt', 1},
                    {'Rejesiam Ore', 1},
                    {'Ball of Everliving Golem', 1},
                },
                skipIfHave = 'Finely Crafted Dragon Head Hilt',
                loc = eqLoc(-1025, -260, -52),
            },
            combine = {
                container = 'Red Scabbard',
                skipIfHave = 'Jagged Blade of War',
                items = {
                    'Ancient Blade',
                    'Ancient Sword Blade',
                    'Jeweled Dragon Head Hilt',
                    'Finely Crafted Dragon Head Hilt',
                },
            }},
    },
}
