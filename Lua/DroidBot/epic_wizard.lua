local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

local boughtBreath = {"Ro's Breath", id = 14330}
local examinedBreath = {"Ro's Breath", id = 14331}
local firstRing = {"Arantir's Ring", id = 14334}
local returnedRing = {"Arantir's Ring", id = 14335}
local dargonLoc = eqLoc(354, 356, 4.3)
local caminLoc = eqLoc(-890, -210, 52)

return {
    title = 'Wizard 1.0 / Staff of the Four',
    reward = 'Staff of the Four',
    skipWithItems = {
        {first = 1, next = 13, item = 'Magically Sealed Bag'},
        {first = 1, next = 12, items = {{'Blue Crystal Staff'}, {'Gnarled Staff'}, {'Staff of Gabstik'}}},
        {first = 1, next = 10, item = 'Staff of Gabstik'},
        {first = 10, next = 11, item = 'Blue Crystal Staff'},
        {first = 11, next = 12, item = 'Gnarled Staff'},
    },
    resumeItems = {
        {13, {'Magically Sealed Bag'}},
        {12, {'Blue Crystal Staff'}, {'Gnarled Staff'}, {'Staff of Gabstik'}},
        {11, {'Blue Crystal Staff'}, {'Staff of Gabstik'}},
        {10, {'Staff of Gabstik'}},
        {9, {'Green Oil'}},
        {8, {'Gnome Sprocket', 'Golem Sprocket'}},
        {7, {'Note from Arantir'}},
        {6, returnedRing},
        {5, firstRing},
        {4, examinedBreath},
        {3, boughtBreath, {'Note to Camin', 'Torn Note'}},
        {2, {'Note to Camin', 'Torn Note'}},
    },
    steps = {
        -- 1
        {'Temple of Solusek Ro', 'Say "agree" to Solomen for Note to Camin.',
            nil, {{'Note to Camin', 'Torn Note'}},
            dialogue = {npc = 'Solomen', phrase = 'agree', loc = eqLoc(425, 80, 5)}},
        -- 2
        {'Halas', "Buy Ro's Breath from Dargon.",
            nil, {boughtBreath},
            buy = {npc = 'Dargon', items = {{"Ro's Breath", 1}}, loc = dargonLoc}},
        -- 3
        {'Erudin', "Give Camin the note, then 1000 platinum, then Ro's Breath in three separate hand-ins.",
            nil, {examinedBreath},
            orderedTurnins = true,
            turnins = {
                {npc = 'Camin', items = {{{'Note to Camin', 'Torn Note'}, 1}}, loc = caminLoc},
                {npc = 'Camin', platinum = 1000, loc = caminLoc},
                {npc = 'Camin', items = {{boughtBreath, 1}}, loc = caminLoc},
            }},
        -- 4
        {'Halas', "Give the examined Ro's Breath to Dargon, then hail Arantir for his ring.",
            nil, {firstRing},
            turnin = {npc = 'Dargon', items = {{examinedBreath, 1}}, skipIfPresent = 'Arantir Karondor', loc = dargonLoc},
            dialogue = {npc = 'Arantir Karondor', phrase = 'HAIL', loc = dargonLoc}},
        -- 5
        {'Felwithe', "Give Arantir's Ring to Challice and recover the ring she returns.",
            nil, {returnedRing},
            turnin = {npc = 'Challice', items = {{firstRing, 1}}, loc = eqLoc(-13, -261, -12.2)}},
        -- 6
        {'Halas', 'Give Challice\'s returned ring to Dargon, then say "gnome" to Arantir for his note.',
            nil, {{'Note from Arantir'}},
            turnin = {npc = 'Dargon', items = {{returnedRing, 1}}, loc = dargonLoc},
            dialogue = {npc = 'Arantir Karondor', phrase = 'gnome', loc = dargonLoc}},
        -- 7
        {'Butcherblock Mountains', 'Give Note from Arantir to Kandin Firepot and say "oil" for the sprocket.',
            nil, {{'Gnome Sprocket', 'Golem Sprocket'}},
            turnin = {npc = 'Kandin Firepot', items = {{'Note from Arantir', 1}}, phrasesAfter = {'oil'}, loc = eqLoc(-1500, 2840, 5)},
            dialogue = {npc = 'Kandin Firepot', phrase = 'oil', loc = eqLoc(-1500, 2840, 5)}},
        -- 8
        {'Plane of Fear', 'Give Golem Sprocket to a broken golem (-716, -110) in Plane of Fear to spawn an enraged golem, then defeat it and loot Green Oil.',
            {'an enraged golem'}, {{'Green Oil'}},
            turnin = {npc = 'a broken golem', items = {{{'Gnome Sprocket', 'Golem Sprocket'}, 1}}, skipIfPresent = 'an enraged golem', loc = eqLoc(-716, -110, 12)},
            camp = eqLoc(-716, -110, 12, 40)},
        -- 9
        {'Butcherblock Mountains', 'Give Green Oil to Kandin Firepot for Staff of Gabstik and Note to Arantir.',
            nil, {{'Staff of Gabstik'}},
            turnin = {npc = 'Kandin Firepot', items = {{'Green Oil', 1}}, loc = eqLoc(-1500, 2840, 5)}},
        -- 10
        {'Kedge Keep', 'Defeat Phinigel Autropos in Kedge Keep and loot Blue Crystal Staff.',
            {'Phinigel Autropos'}, {{'Blue Crystal Staff'}},
            camp = eqLoc(-50, -31, -295, 35)},
        -- 11
        {"Karnor's Castle", "Defeat Venril Sathir in Karnor's Castle and loot Gnarled Staff.",
            {'Venril Sathir'}, {{'Gnarled Staff'}},
            camp = eqLoc(-560, -20, 4, 45)},
        -- 12
        {'Halas', 'Spawn Arantir Karondor via Dargon if needed, then hand Blue Crystal Staff, Gnarled Staff, and Staff of Gabstik to Arantir Karondor for Magically Sealed Bag.',
            nil, {{'Magically Sealed Bag'}},
            turnins = {
                {npc = 'Dargon', items = {{'Note to Arantir', 1}}, skipIfPresent = 'Arantir Karondor', loc = dargonLoc},
                {
                    npc = 'Arantir Karondor',
                    items = {
                        {'Blue Crystal Staff', 1},
                        {'Gnarled Staff', 1},
                        {'Staff of Gabstik', 1},
                    },
                    loc = dargonLoc,
                },
            }},
        -- 13
        {'Temple of Solusek Ro', 'Give Magically Sealed Bag to Solomen (+425, +80) in Temple of Solusek Ro for Staff of the Four!',
            nil, {{'Staff of the Four'}},
            turnin = {npc = 'Solomen', items = {{'Magically Sealed Bag', 1}}, loc = eqLoc(425, 80, 5)}},
    },
}
