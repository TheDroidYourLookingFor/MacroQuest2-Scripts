local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = 'Rogue 1.0 / Ragebringer',
    reward = 'Ragebringer',
    skipWithItems = {
        {first = 11, next = 16, item = 'Cazic Quill'},
        {first = 11, next = 16, item = "Cazic's Quill"},
        {first = 16, next = 21, item = 'Jagged Diamond Dagger'},
    },
    resumeItems = {
        {21, {"General's Pouch", 'Generals Pouch'}, {'Cazic Quill', "Cazic's Quill"}, {'Jagged Diamond Dagger'}},
        {16, {"General's Pouch", 'Generals Pouch'}, {'Cazic Quill', "Cazic's Quill"}},
        {11, {"General's Pouch", 'Generals Pouch'}},
        {9, {'Sealed Box'}},
        {8, {'Translated Parchment'}},
        {6, {'Tattered Parchment'}},
        {6, {'Scribbled Parchment'}},
        {5, {'Combined Parchment'}},
        {4, {'Stained Parchment Top'}, {'Stained Parchment Bottom'}, {'Book of Souls'}},
        {3, {'Stained Parchment Top'}, {'Stained Parchment Bottom'}},
        {2, {'Stained Parchment Top'}},
    },
    steps = {
        -- 1
        {'North Kaladim', 'Pickpocket Founy Jestands for Stained Parchment Top.',
            nil, {{'Stained Parchment Top'}},
            pickpocket = {npc = 'Founy Jestands', loc = eqLoc(490, 224, -27)}},
        -- 2
        {'Neriak Third Gate', "Pickpocket Tani N'Mar for Stained Parchment Bottom.",
            nil, {{'Stained Parchment Bottom'}},
            pickpocket = {npc = "Tani N'Mar", loc = eqLoc(659, -1300, -52)}},
        -- 3
        {'Plane of Hate', 'Pick up Book of Souls from the dresser across from the Maestro Castle entrance (+171, -326).',
            nil, {{'Book of Souls'}},
            ground = {items = {'Book of Souls', 'IT'}, loc = eqLoc(171, -326, -50)}},
        -- 4
        {'Highpass Hold', 'Find Anson McBale through the underwater tunnel (+34, +327), spawn Stanos Herkanor, and hand Stanos both parchment halves for Combined Parchment.',
            nil, {{'Combined Parchment'}},
            dialogue = {npc = 'Anson McBale', phrase = 'I need to see Stanos', skipIfPresent = 'Stanos Herkanor', loc = eqLoc(34, 327, -11)},
            turnin = {npc = 'Stanos Herkanor', items = {{'Stained Parchment Top', 1}, {'Stained Parchment Bottom', 1}}, sneak = true, loc = eqLoc(34, 327, -11)}},
        -- 5
        {'Lake Rathetear', 'Buy two Bottles of Milk from Turga if needed, then give Eldreth the Combined Parchment, two unstacked Bottles of Milk, and 100 platinum for Scribbled Parchment.',
            nil, {{'Scribbled Parchment', 'Tattered Parchment'}},
            buy = {npc = 'Turga', items = {{'Bottle of Milk', 2}}, loc = eqLoc(3126, -1815, 50)},
            turnin = {npc = 'Eldreth', items = {{'Combined Parchment', 1}, {'Bottle of Milk', 2}}, platinum = 100, sneak = true, loc = eqLoc(2600, -550, 50)}},
        -- 6
        {'Steamfont Mountains', 'Give Scribbled Parchment to Yendar Starpyre for Tattered Parchment, then give him Tattered Parchment and Book of Souls to spawn Renux Herkanor.',
            advanceWhenPresent = 'Renux Herkanor',
            turnins = {
                {npc = 'Yendar Starpyre', items = {{'Scribbled Parchment', 1}}, skipIfHave = 'Tattered Parchment', skipIfPresent = 'Renux Herkanor'},
                {npc = 'Yendar Starpyre', items = {{'Tattered Parchment', 1}, {'Book of Souls', 1}}, skipIfPresent = 'Renux Herkanor'},
            }},
        -- 7
        {'Steamfont Mountains', 'Defeat Renux Herkanor and loot Translated Parchment (plus Jagged Diamond Dagger if it drops).',
            {'Renux Herkanor'}, {{'Translated Parchment'}},
            extraLoot = {'Jagged Diamond Dagger'}},
        -- 8
        {'Highpass Hold', 'Spawn Stanos Herkanor if needed and give him Translated Parchment for Sealed Box.',
            nil, {{'Sealed Box'}},
            dialogue = {npc = 'Anson McBale', phrase = 'I need to see Stanos', skipIfPresent = 'Stanos Herkanor', loc = eqLoc(34, 327, -11)},
            turnin = {npc = 'Stanos Herkanor', items = {{'Translated Parchment', 1}}, sneak = true, loc = eqLoc(34, 327, -11)}},
        -- 9
        {'Kithicor Forest', "At night, use Sneak behind the dark elf at the cabin and hand in Sealed Box to spawn General V'Ghera.",
            advanceWhenPresent = "General V'Ghera",
            turnin = {npc = {'Coerceditha', "T'vala", 'a dark elf'}, items = {{'Sealed Box', 1}}, sneak = true, nightOnly = true, skipIfPresent = "General V'Ghera", loc = eqLoc(2196, 825, 290)}},
        -- 10
        {'Kithicor Forest', "Defeat General V'Ghera and loot the General's Pouch (plus Cazic Quill if it drops).",
            {"General V'Ghera"}, {{"General's Pouch", 'Generals Pouch'}},
            extraLoot = {'Cazic Quill', "Cazic's Quill"},
            camp = eqLoc(2196, 825, 290, 40)},
        -- 11
        {'Kedge Keep', 'Loot Robe of the Kedge from Phinigel Autropos.',
            {'Phinigel Autropos'}, {{'Robe of the Kedge'}},
            camp = eqLoc(-50, -31, -295, 35)},
        -- 12
        {'Splitpaw', 'Loot Robe of the Ishva from Ishva Mal.',
            {'Ishva Mal', 'The Ishva Mal'}, {{'Robe of the Ishva'}},
            placeholders = {'an ishva mal', 'a gnoll High Shaman', 'a splitpaw shaman'}},
        -- 13
        {'Lower Guk', 'Loot Shining Metallic Robes from the ghoul arch magus.',
            {'the ghoul arch magus', 'a ghoul arch magus', 'a ghoul archmagus'}, {{'Shining Metallic Robes', 'Shining Metallic Robe'}},
            placeholders = {'a kor ghoul wizard', 'a dar ghoul knight'},
            camp = eqLoc(-517, -419, -85, 35)},
        -- 14
        {'Ocean of Tears', "Loot Robe of the Oracle from Oracle of K'Arnon.",
            {"Oracle of K'Arnon"}, {{'Robe of the Oracle'}},
            camp = eqLoc(-528, -8842, 60, 40)},
        -- 15
        {'West Karana', 'Give the four robes to Vilnius the Small at night for Cazic Quill.',
            nil, {{'Cazic Quill', "Cazic's Quill"}},
            turnin = {
                npc = 'Vilnius the Small',
                items = {
                    {'Robe of the Kedge', 1},
                    {'Robe of the Ishva', 1},
                    {{'Shining Metallic Robes', 'Shining Metallic Robe'}, 1},
                    {'Robe of the Oracle', 1},
                },
                sneak = true,
                nightOnly = true,
                loc = eqLoc(-3150, -7920, 40),
            }},
        -- 16
        {"Nagafen's Lair", 'Dagger branch: loot Fleshripper from the kobold king.',
            {'a kobold king', 'the kobold king'}, {{'Fleshripper'}},
            placeholders = {'a kobold noble', 'a kobold priest', 'greater kobold'},
            camp = eqLoc(-855, 205, -24, 35)},
        -- 17
        {"Nagafen's Lair", 'Dagger branch: loot Painbringer from the kobold champion.',
            {'a kobold champion', 'the kobold champion'}, {{'Painbringer'}},
            placeholders = {'a kobold noble', 'a kobold king', 'greater kobold'},
            camp = eqLoc(-855, 205, -24, 35)},
        -- 18
        {'Everfrost Peaks', 'Dagger branch: loot Gigantic Zweihander from Karg Icebear.',
            {'Karg Icebear'}, {{'A Gigantic Zweihander', 'Gigantic Zweihander'}},
            patrol = {eqLoc(2100, -4500, -60, 45), eqLoc(500, -3200, -60, 45), eqLoc(-1200, -5100, -60, 45)}},
        -- 19
        {'Lower Guk', 'Dagger branch: loot Mithril Two-Handed Sword from the froglok king on the live side.',
            {'the froglok king'}, {{'A Mithril Two-Handed Sword', 'Mithril Two-Handed Sword'}},
            placeholders = {'a bok froglok knight', 'a dar froglok knight'},
            camp = eqLoc(-698, -767, -23, 35)},
        -- 20
        {'West Karana', 'Give the four weapons to Vilnius the Small at night for Jagged Diamond Dagger.',
            nil, {{'Jagged Diamond Dagger'}},
            turnin = {
                npc = 'Vilnius the Small',
                items = {
                    {'Fleshripper', 1},
                    {'Painbringer', 1},
                    {{'A Gigantic Zweihander', 'Gigantic Zweihander'}, 1},
                    {{'A Mithril Two-Handed Sword', 'Mithril Two-Handed Sword'}, 1},
                },
                sneak = true,
                nightOnly = true,
                loc = eqLoc(-3150, -7920, 40),
            }},
        -- 21
        {'Highpass Hold', "Spawn Stanos Herkanor if needed and give him Cazic Quill, General's Pouch, and Jagged Diamond Dagger for Ragebringer.",
            dialogue = {npc = 'Anson McBale', phrase = 'I need to see Stanos', skipIfPresent = 'Stanos Herkanor', loc = eqLoc(34, 327, -11)},
            turnin = {
                npc = 'Stanos Herkanor',
                items = {
                    {{'Cazic Quill', "Cazic's Quill"}, 1},
                    {{"General's Pouch", 'Generals Pouch'}, 1},
                    {'Jagged Diamond Dagger', 1},
                },
                sneak = true,
                loc = eqLoc(34, 327, -11),
            }},
    },
}
