local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = 'Shaman 1.0 / Spear of Fate',
    reward = 'Spear of Fate',
    ratQuestSteps = {
        [1] = {'Ocean of Tears', 'Defeat Captain Surestout to spawn a lesser spirit, then say "I wish to know more" for Tiny Gem.',
            {'Captain Surestout', 'Capt Surestout'}, {{'Tiny Gem'}}, 'a lesser spirit',
            dialogue = {npc = 'a lesser spirit', phrase = 'I wish to know more'}},
        [2] = {'North Freeport', 'Give Bondl Felligan Tiny Gem, follow his escort, and speak with A Greater Spirit for Opaque Gem.',
            nil, {{'Opaque Gem'}},
            turnin = {npc = 'Bondl Felligan', items = {{'Tiny Gem', 1}}, skipIfPresent = 'a greater spirit'},
            preDialogue = {npc = 'Bondl Felligan', afterTurnin = true, whenStationary = true, phrase = 'you can buy booze', skipIfPresent = 'a greater spirit'},
            dialogue = {npc = {'a greater spirit', 'A Greater Spirit'}, phrases = {'Heyokah'}}},
        [10] = {'City of Mist', "Collect Crier's Scroll, Merchant's Letter, Personal Diary Page, Priest's Diary Page, and Written Announcement from City of Mist inhabitants.",
            {'a fog golem', 'a rambling fanatic', 'a raving lunatic', 'greater plaguebone', 'a greater plaguebone',
                'a black reaver', 'an army behemoth', 'a phantom', 'a ghostly guardian', 'a temple guardian'},
            {{"Crier's Scroll"}, {"Merchant's Letter"}, {'Personal Diary Page'}, {"Priest's Diary Page"}, {'Written Announcement'}},
            placeholders = {'*'}},
        [11] = {'City of Mist', "Defeat a spectral courier and loot Student's Log.",
            {'a spectral courier', 'spectral courier'}, {{"Student's Log"}},
            placeholders = {'a phantom', 'a temple guardian', 'a glyph covered serpent'}},
    },
    resumeItems = {
        {21, {'Iksar Scale'}},
        {19, {"Child's Tear"}},
        {18, {"Neh'Ashiir's Diary"}},
        {17, {'Engraved Ring'}},
        {15, {'Icon of the High Scale'}},
        {12, {'Completed Report'}},
        {10, {'Ancient Journal'}},
        {9, {'Black Dire Pelt'}},
        {7, {'Sparkling Gem'}},
        {4, {'Small Gem'}},
        {3, {'Opaque Gem'}},
        {2, {'Tiny Gem'}},
    },
    steps = {
        -- 1
        {'Butcherblock Mountains', 'Kill Peg Leg to spawn a lesser spirit, then say "I wish to know more" for Tiny Gem.',
            {'Peg Leg'}, {{'Tiny Gem'}}, 'a lesser spirit',
            camp = eqLoc(660, 2670, 2, 35),
            dialogue = {npc = 'a lesser spirit', phrase = 'I wish to know more', loc = eqLoc(660, 2670, 2)}},
        -- 2
        {'West Freeport', 'Give Bondl Felligan Tiny Gem, follow his escort, and speak with A Greater Spirit for Opaque Gem.',
            nil, {{'Opaque Gem'}},
            turnin = {npc = 'Bondl Felligan', items = {{'Tiny Gem', 1}}, skipIfPresent = 'a greater spirit', loc = eqLoc(62, -792, -24)},
            preDialogue = {npc = 'Bondl Felligan', afterTurnin = true, whenStationary = true, phrase = 'you can buy booze', skipIfPresent = 'a greater spirit'},
            dialogue = {npc = {'a greater spirit', 'A Greater Spirit'}, phrases = {'Heyokah'}, loc = eqLoc(-104, -525, -10)}},
        -- 3
        {"Erud's Crossing", 'Give Ooglyn Opaque Gem, follow her to (-1580, +4160), and speak to A Greater Spirit for Small Gem.',
            nil, {{'Small Gem'}},
            turnin = {npc = 'Ooglyn', items = {{'Opaque Gem', 1}}, skipIfPresent = 'a greater spirit', loc = eqLoc(-920, 1630, 3)},
            dialogue = {npc = {'a greater spirit', 'A Greater Spirit'}, phrases = {'HAIL', 'next path'}, loc = eqLoc(-1580, 4160, -145)}},
        -- 4
        {'Rathe Mountains', "Defeat Tabien the Goodly and loot Marr's Promise.",
            {'Tabien the Goodly'}, {{"Marr's Promise"}},
            camp = eqLoc(3950, 1280, 3, 40)},
        -- 5
        {'Rathe Mountains', 'Defeat Glaron the Wicked and loot Envy and Woe.',
            {'Glaron the Wicked'}, {{'Envy'}, {'Woe'}},
            camp = eqLoc(4150, 1080, 3, 40)},
        -- 6
        {'West Karana', "Give a wandering spirit Small Gem first, then give Envy, Woe, and Marr's Promise for Sparkling Gem.",
            nil, {{'Sparkling Gem'}},
            turnins = {
                {npc = 'a wandering spirit', items = {{'Small Gem', 1}}, loc = eqLoc(-2650, -3450, 10)},
                {npc = 'a wandering spirit', items = {{'Envy', 1}, {'Woe', 1}, {"Marr's Promise", 1}}, loc = eqLoc(-2650, -3450, 10)},
            }},
        -- 7
        {'Emerald Jungle', 'Give Sparkling Gem to the central Spirit Sentinel.',
            advanceWhenMissing = {'Sparkling Gem'},
            turnin = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, items = {{'Sparkling Gem', 1}}, npcRadius = 180, loc = eqLoc(1250, 280, -345)}},
        -- 8
        {'Castle Mistmoore', 'Defeat Black Dire and loot Black Dire Pelt.',
            {'Black Dire'}, {{'Black Dire Pelt'}},
            dialogue = {npc = 'Black Dire', phrase = 'i will not join you', cooldownMs = 6000, loc = eqLoc(100, -150, -180)},
            camp = eqLoc(100, -150, -180, 35)},
        -- 9
        {'Emerald Jungle', 'Give the central Spirit Sentinel Black Dire Pelt and ask how it all began for Ancient Journal.',
            nil, {{'Ancient Journal'}},
            turnin = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, items = {{'Black Dire Pelt', 1}}, phrasesAfter = {'HAIL', 'how it all began'}, npcRadius = 180, loc = eqLoc(1250, 280, -345)},
            dialogue = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, phrases = {'HAIL', 'how it all began'}, npcRadius = 180, loc = eqLoc(1250, 280, -345)}},
        -- 10
        {'City of Mist', "Collect Crier's Scroll, Merchant's Letter, Personal Diary Page, Priest's Diary Page, and Written Announcement from City of Mist inhabitants.",
            {'a black reaver', 'an army behemoth', 'a phantom', 'a ghostly guardian', 'ahadowed', 'a temple guardian'},
            {{"Crier's Scroll"}, {"Merchant's Letter"}, {'Personal Diary Page'}, {"Priest's Diary Page"}, {'Written Announcement'}},
            placeholders = {'*'}},
        -- 11
        {'City of Mist', "Defeat a spectral courier and loot Student's Log.",
            {'a spectral courier'}, {{"Student's Log"}},
            placeholders = {'a phantom', 'a temple guardian', 'a glyph covered serpent'},
            camp = eqLoc(90, -760, 4, 45)},
        -- 12
        {'Emerald Jungle', 'Combine the six pages inside Ancient Journal for Completed Report, then give Completed Report to the central Spirit Sentinel.',
            advanceWhenMissing = {"Student's Log", 'Completed Report'},
            combine = {
                container = 'Ancient Journal',
                items = {
                    "Crier's Scroll",
                    "Merchant's Letter",
                    'Personal Diary Page',
                    "Priest's Diary Page",
                    'Written Announcement',
                    "Student's Log",
                },
                skipIfHave = 'Completed Report',
            },
            turnin = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, items = {{'Completed Report', 1}}, npcRadius = 180, loc = eqLoc(1250, 280, -345)}},
        -- 13
        {'City of Mist', "Clear the black reaver behind the locked door to spawn Lord Ghiosk and loot Historic Article, Head Housekeeper's Log, and Crusades of the High Scale.",
            {'Lord Ghiosk'}, {{'Historic Article'}, {"Head Housekeeper's Log"}, {'Crusades of the High Scale'}},
            placeholders = {'a black reaver'},
            camp = eqLoc(135, -695, 80, 35)},
        -- 14
        {'City of Mist', 'Pick up Icon of the High Scale from the north temple floor (+130, -366).',
            nil, {{'Icon of the High Scale'}},
            ground = {items = {'Icon of the High Scale', 'IT'}, loc = eqLoc(130, -366, 4)}},
        -- 15
        {'Emerald Jungle', 'Give the three Ghiosk books to the underwater Spirit Sentinel in the northern lake.',
            advanceWhenMissing = {'Historic Article', "Head Housekeeper's Log", 'Crusades of the High Scale'},
            turnin = {
                npc = {'a spirit sentinel', 'Spirit Sentinel'},
                items = {{'Historic Article', 1}, {"Head Housekeeper's Log", 1}, {'Crusades of the High Scale', 1}},
                npcRadius = 180, loc = eqLoc(3740, -1935, -380),
            }},
        -- 16
        {'The Hole', 'Give Icon of the High Scale to High Scale Kirn, then defeat the hostile High Scale Kirn and loot Engraved Ring.',
            {'High Scale Kirn'}, {{'Engraved Ring'}},
            turnin = {npc = 'High Scale Kirn', items = {{'Icon of the High Scale', 1}}, loc = eqLoc(-20, 260, -255)},
            camp = eqLoc(-20, 260, -255, 35)},
        -- 17
        {'City of Mist', "Spawn Neh'Ashiir at the floating islands, hand in Engraved Ring, and defeat hostile Neh'Ashiir for Neh'Ashiir's Diary.",
            {"Neh'Ashiir"}, {{"Neh'Ashiir's Diary"}},
            placeholders = {'a black reaver'},
            turnin = {npc = "Neh'Ashiir", items = {{'Engraved Ring', 1}}, loc = eqLoc(125, -830, 290)},
            camp = eqLoc(125, -830, 290, 35)},
        -- 18
        {'Emerald Jungle', "Give Neh'Ashiir's Diary to the underwater Spirit Sentinel in the northern lake.",
            advanceWhenMissing = {"Neh'Ashiir's Diary"},
            turnin = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, items = {{"Neh'Ashiir's Diary", 1}}, npcRadius = 180, loc = eqLoc(3740, -1935, -380)}},
        -- 19
        {'Plane of Fear', "Defeat an iksar broodling (spawned via a fear golem / guardian) and loot Child's Tear.",
            {'an iksar broodling', 'iksar broodling'}, {{"Child's Tear"}},
            placeholders = {'a dread', 'a fright', 'a terror', 'a fear golem', 'a temple guardian'},
            camp = eqLoc(-850, -550, 10, 50)},
        -- 20
        {'City of Mist', "Clear to Lord Rak'Ashiir at the upper temple, hand in Child's Tear, and defeat hostile Lord Rak'Ashiir for Iksar Scale.",
            {"Lord Rak'Ashiir"}, {{'Iksar Scale'}},
            placeholders = {'a black reaver'},
            turnin = {npc = "Lord Rak'Ashiir", items = {{"Child's Tear", 1}}, loc = eqLoc(135, -750, 250)},
            protectUntilTurnin = "Child's Tear",
            camp = eqLoc(135, -750, 250, 35)},
        -- 21
        {'Emerald Jungle', 'Give Iksar Scale to the underwater Spirit Sentinel for Spear of Fate.',
            turnin = {npc = {'a spirit sentinel', 'Spirit Sentinel'}, items = {{'Iksar Scale', 1}}, npcRadius = 180, loc = eqLoc(3740, -1935, -380)}},
    },
}
