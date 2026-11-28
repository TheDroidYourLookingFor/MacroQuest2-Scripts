local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

-- Monk Epic 1.0: Celestial Fists (Item ID 10652; distinct from Lheao's intermediate book ID 18986).
-- Metal Pipe (Chardok, ID 12979) and Metal Pipe (Karnor's Castle, ID 12980) share the display name "Metal Pipe".
return {
    title = 'Monk 1.0 / Celestial Fists',
    reward = 'Celestial Fists',
    rewardId = 10652,
    skipWithItems = {
        {first = 1, next = 15, items = {{'Book of Celestial Fists'}, {'Demon Fangs', "Demon's Fang"}}},
        {first = 1, next = 9, item = 'Book of Celestial Fists'},
        {first = 1, next = 5, item = 'Robe of the Whistling Fists'},
        {first = 1, next = 2, item = 'Robe of the Lost Circle'},
    },
    resumeItems = {
        {15, {'Book of Celestial Fists'}, {'Demon Fangs', "Demon's Fang"}},
        {14, {'Book of Celestial Fists'}, {'Eye of Kaiaren'}},
        {13, {'Book of Celestial Fists'}, {"Trunt's Head"}},
        {12, {'Book of Celestial Fists'}, {'Breath of Gwan'}},
        {11, {'Book of Celestial Fists'}, {'Charred Scale'}},
        {10, {'Book of Celestial Fists'}},
        {7, {"Danl's Reference"}, {'Robe of the Whistling Fists'}},
        {5, {'Robe of the Whistling Fists'}},
        {4, {'Robe of the Lost Circle'}, {'Metal Pipe', count = 2}},
        {2, {'Robe of the Lost Circle'}},
    },
    steps = {
        -- 1
        {'South Karana', 'Defeat Brother Qwinn (roaming near Splitpaw / western plains) to loot Robe of the Lost Circle.',
            {'Brother Qwinn'}, {{'Robe of the Lost Circle'}},
            placeholders = {'a plains lion', 'an elephant calf', 'a bull elephant', 'a centaur'},
            patrol = {eqLoc(1800, 2600, 5, 60), eqLoc(-1500, 2400, 5, 60), eqLoc(-4500, 1800, 5, 60)}},
        -- 2
        {'Chardok', 'Defeat an iksar betrayer to loot Metal Pipe (Fi, ID 12979).',
            {'an iksar betrayer'}, {{'Metal Pipe', id = 12979, count = 1}},
            placeholders = {'a Di`Zok', 'an iksar', 'a sarnak'},
            camp = eqLoc(-530, 820, -140, 45)},
        -- 3
        {"Karnor's Castle", 'Defeat a drolvarg pawbuster to loot Metal Pipe (Zan, ID 12980).',
            {'a drolvarg pawbuster'}, {{'Metal Pipe', id = 12980, count = 2}},
            placeholders = {'a drolvarg warlord', 'a drolvarg bodyguard', 'a drolvarg captain', 'a drolvarg'},
            camp = eqLoc(290, -560, 4, 45)},
        -- 4
        {'Dreadlands', 'Clear the western wizard spire skeleton placeholder for Brother Balatin, then Feign/Sneak hand him Robe of the Lost Circle and both Metal Pipes for Robe of the Whistling Fists.',
            {'a mountain giant', 'a skeleton'}, {{'Robe of the Whistling Fists'}}, 'Brother Balatin',
            camp = eqLoc(2865, 9630, 1050, 40),
            turnin = {
                npc = 'Brother Balatin',
                items = {{'Robe of the Lost Circle', 1}, {'Metal Pipe', 2}},
                sneak = true,
                feign = true,
                loc = eqLoc(2865, 9630, 1050),
            }},
        -- 5
        {'Skyfire Mountains', 'Hunt Skyfire inhabitants and named wurms/drakes for Book of Immortals.',
            {'a lava walker', 'a wurm', 'a mature wurm', 'a chromodrac', 'a skyfire drake', 'Black Scar'},
            {{'Book of Immortals'}},
            placeholders = {'*'}},
        -- 6
        {'Erudin', "Give Book of Immortals to Tomekeeper Danl in the Erudin library for Danl's Reference.",
            nil, {{"Danl's Reference"}},
            turnin = {npc = 'Tomekeeper Danl', items = {{'Book of Immortals', 1}}, loc = eqLoc(-230, -1090, 52)}},
        -- 7
        {'Timorous Deep', "Give Danl's Reference and Robe of the Whistling Fists to Lheao in the hidden cove (-11600, -2200) for the Celestial Fists tome.",
            nil, {{'Celestial Fists', id = 18986}},
            turnin = {npc = 'Lheao', items = {{"Danl's Reference", 1}, {'Robe of the Whistling Fists', 1}}, loc = eqLoc(-2200, -11600, 5)}},
        -- 8
        {"Trakanon's Teeth", 'Hand the Celestial Fists tome to crazy Kaiaren near Old Sebilis to spawn sane Kaiaren, then recover or hand the tome to sane Kaiaren (+300, +2450) for Book of Celestial Fists.',
            nil, {{'Book of Celestial Fists'}},
            turnins = {
                {npc = 'Kaiaren', items = {{{'Celestial Fists', id = 18986}, 1}}, checkpoint = 'crazy', npcRadius = 350, loc = eqLoc(-3950, -1620, -430)},
                {npc = 'Kaiaren', items = {{{'Celestial Fists', id = 18986}, 1}}, checkpoint = 'sane', npcRadius = 150, loc = eqLoc(300, 2450, -90)},
            }},
        -- 9
        {'Lavastorm Mountains', 'Challenge a fire sprite ("I challenge Eejag") to spawn Eejag in the lava lake, then defeat Eejag for Charred Scale.',
            {'Eejag'}, {{'Charred Scale'}},
            dialogue = {npc = 'a fire sprite', phrase = 'I challenge Eejag', skipIfPresent = 'Eejag', loc = eqLoc(550, 950, 50)},
            camp = eqLoc(550, 950, -110, 45)},
        -- 10
        {'Plane of Sky', 'Give Charred Scale to a presence on Island 1.5 to spawn Gwan, then defeat Gwan for Breath of Gwan.',
            {'Gwan'}, {{'Breath of Gwan'}},
            turnin = {npc = 'a presence', items = {{'Charred Scale', 1}}, feign = true, skipIfPresent = 'Gwan', loc = eqLoc(665, 1310, -640)},
            camp = eqLoc(665, 1310, -640, 40)},
        -- 11
        {'Mines of Nurga', "Feign-hand Breath of Gwan to a sleeping ogre to spawn Trunt, then defeat Trunt and loot Trunt's Head.",
            {'Trunt'}, {{"Trunt's Head"}},
            turnin = {npc = 'a sleeping ogre', items = {{'Breath of Gwan', 1}}, feign = true, skipIfPresent = 'Trunt', loc = eqLoc(-1890, -1480, -200)},
            camp = eqLoc(-1890, -1480, -200, 35)},
        -- 12
        {'Lake Rathetear', "Optional/intermediate check: if Deep requires Trunt's Head or head straight to The Overthere Astral Projection.",
            skipWithItems = nil,
            advanceWhenPresent = nil,
            -- Hand Trunt's Head to Astral Projection in The Overthere in step 13; consult Deep if present.
            dialogue = {npc = 'Deep', phrases = {'HAIL'}, loc = eqLoc(1700, 120, 5)},
            -- Immediately advance when Trunt's Head is still carried so Overthere handles the turn-in.
            nil, {{"Trunt's Head"}}},
        -- 13
        {'The Overthere', "Give Trunt's Head to Astral Projection in The Overthere for Eye of Kaiaren.",
            nil, {{'Eye of Kaiaren'}},
            turnin = {npc = 'Astral Projection', items = {{"Trunt's Head", 1}}, feign = true, loc = eqLoc(2370, -1720, -48)}},
        -- 14
        {'Lake of Ill Omen', 'Give Eye of Kaiaren to Astral Projection on the central lake platform to spawn Deep and Vorash, defeat them to trigger Xenevorash, and loot Demon Fangs.',
            {'Xenevorash', 'Vorash', 'Deep'}, {{'Demon Fangs', "Demon's Fang"}},
            turnin = {npc = 'Astral Projection', items = {{'Eye of Kaiaren', 1}}, skipIfPresent = {'Xenevorash', 'Vorash', 'Deep'}, loc = eqLoc(-535, 765, 55)},
            camp = eqLoc(-535, 765, 55, 45)},
        -- 15
        {"Trakanon's Teeth", 'Give Book of Celestial Fists and Demon Fangs to Kaiaren at his hut (+300, +2450) for Celestial Fists!',
            nil, {{'Celestial Fists', id = 10652}},
            turnin = {
                npc = 'Kaiaren',
                items = {{'Book of Celestial Fists', 1}, {{'Demon Fangs', "Demon's Fang"}, 1}},
                npcRadius = 150, loc = eqLoc(300, 2450, -90),
            }},
    },
}
