local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = "Shadow Knight 1.0 / Innoruuk's Curse",
    reward = "Innoruuk's Curse",
    skipWithItems = {
        {first = 1, next = 5, item = 'Soulcase'},
        {first = 1, next = 12, item = 'Corrupted Ghoulbane'},
        {first = 5, next = 6, item = 'Ghoulbane'},
        {first = 8, next = 11, item = 'Decrepit Sheath'},
    },
    resumeItems = {
        {21, {'Corrupted Ghoulbane'}, {'Heart of the Innocent'}, {'Head of the Valiant'}, {'Will of Innoruuk'}},
        {19, {'Corrupted Ghoulbane'}, {'Heart of the Innocent'}, {'Head of Glohnor'}, {'Glohnor Wrappings'}},
        {18, {'Corrupted Ghoulbane'}, {'Heart of the Innocent'}, {'Dark Shroud'}},
        {17, {'Corrupted Ghoulbane'}, {'Heart of Kyrenna'}, {'Blood of Kyrenna'}, {'Soulcase'}},
        {12, {'Corrupted Ghoulbane'}},
        {11, {'Ghoulbane'}, {'Blade of Abrogation'}, {'Soul Leech, Dark Sword of Blood'}, {'Decrepit Sheath'}},
        {5, {'Letter to Duriek'}, {'Cough Elixir'}, {'Dusty Tome'}},
        {2, {'Letter to Duriek'}},
    },
    steps = {
        -- 1
        {'The Overthere', 'Give Kurron Ni Darkforge Helm, Darkforge Breastplate, Darkforge Greaves, and 900 platinum, then defeat Kurron Ni for Letter to Duriek.',
            {'Kurron Ni'}, {{'Letter to Duriek'}},
            turnin = {
                npc = 'Kurron Ni',
                items = {{'Darkforge Helm', 1}, {'Darkforge Breastplate', 1}, {'Darkforge Greaves', 1}},
                platinum = 900,
                loc = eqLoc(3248, 2203, -48),
            },
            camp = eqLoc(3248, 2203, -48, 35)},
        -- 2
        {'Neriak Foreign Quarter', 'Give Smaka 1000 platinum to purchase Cough Elixir.',
            nil, {{'Cough Elixir'}},
            turnin = {npc = 'Smaka', platinum = 1000, loc = eqLoc(-45, -180, 5)}},
        -- 3
        {'The Hole', 'Loot Dusty Tome from ratman guards in The Hole.',
            {'a ratman guard', 'a ratman warrior', 'a ratman inhabitant'}, {{'Dusty Tome', 'Dusty Tome of Duriek'}},
            camp = eqLoc(420, -188, -195, 45)},
        -- 4
        {'Paineel', 'Give Letter to Duriek, Cough Elixir, and Dusty Tome to Duriek Bloodpool in Paineel.',
            advanceWhenMissing = {'Letter to Duriek', 'Cough Elixir', 'Dusty Tome', 'Dusty Tome of Duriek'},
            turnins = {
                {npc = 'Duriek Bloodpool', items = {{'Letter to Duriek', 1}}, loc = eqLoc(745, 790, -95)},
                {npc = 'Duriek Bloodpool', items = {{'Cough Elixir', 1}}, loc = eqLoc(745, 790, -95)},
                {npc = 'Duriek Bloodpool', items = {{{'Dusty Tome', 'Dusty Tome of Duriek'}, 1}}, loc = eqLoc(745, 790, -95)},
            }},
        -- 5
        {'Upper Guk', 'Defeat a froglok shin lord in Upper Guk and loot Ghoulbane.',
            {'a froglok shin lord'}, {{'Ghoulbane'}},
            placeholders = {'a froglok ton warrior', 'a froglok gaz squire'},
            camp = eqLoc(365, -245, -60, 35)},
        -- 6
        {'Plane of Sky', 'Loot Blade of Abrogation from knights/overseers in Plane of Sky.',
            {'a soul carrier', 'an essence carrier', 'a gorgon', 'Overseer of Air'}, {{'Blade of Abrogation'}},
            camp = eqLoc(-620, 410, 210, 55)},
        -- 7
        {'Plane of Fear', 'Defeat Cazic-Thule in Plane of Fear and loot Soul Leech, Dark Sword of Blood.',
            {'Cazic-Thule', 'Cazic Thule', 'Dread', 'Fright', 'Terror'}, {{'Soul Leech, Dark Sword of Blood'}},
            camp = eqLoc(-530, 260, 15, 55)},
        -- 8
        {'Rathe Mountains', 'Defeat Rharzar in Rathe Mountains and loot Drake Spine.',
            {'Rharzar'}, {{'Drake Spine'}},
            placeholders = {'a hill giant', 'a cyclops', 'Broog Bloodbeard'},
            camp = eqLoc(1950, 2650, 25, 55)},
        -- 9
        {'Plane of Hate', 'Defeat ashenbone drakes in Plane of Hate and loot Decrepit Hide.',
            {'an ashenbone drake'}, {{'Decrepit Hide'}},
            placeholders = {'a spite golem', 'a loathing lich', 'arev'},
            camp = eqLoc(-120, 150, -50, 55)},
        -- 10
        {'Qeynos Catacombs', 'Give Drake Spine, Decrepit Hide, and Enchanted Platinum Bar to Teydar in the Qeynos Aqueducts for Decrepit Sheath.',
            nil, {{'Decrepit Sheath'}},
            turnin = {
                npc = 'Teydar',
                items = {{'Drake Spine', 1}, {'Decrepit Hide', 1}, {'Enchanted Platinum Bar', 1}},
                loc = eqLoc(-265, 315, -38),
            }},
        -- 11
        {'Paineel', 'Give Ghoulbane, Blade of Abrogation, Soul Leech, Dark Sword of Blood, and Decrepit Sheath to Duriek Bloodpool for Corrupted Ghoulbane.',
            nil, {{'Corrupted Ghoulbane'}},
            turnin = {
                npc = 'Duriek Bloodpool',
                items = {
                    {'Ghoulbane', 1},
                    {'Blade of Abrogation', 1},
                    {'Soul Leech, Dark Sword of Blood', 1},
                    {'Decrepit Sheath', 1},
                },
                loc = eqLoc(745, 790, -95),
            }},
        -- 12
        {'Toxxulia Forest', 'Ask Knarthenne Skurl "what heart of an innocent" to receive Soulcase.',
            nil, {{'Soulcase', 'Soul Case'}},
            dialogue = {npc = 'Knarthenne Skurl', phrases = {'HAIL', 'what heart of an innocent'}, loc = eqLoc(-1320, 960, -50)}},
        -- 13
        {'Toxxulia Forest', 'Ask Marl Kastane "what prophecy" in Toxxulia Forest to receive Seal of Kastane.',
            nil, {{'Seal of Kastane'}},
            dialogue = {npc = 'Marl Kastane', phrases = {'HAIL', 'what prophecy'}, loc = eqLoc(-820, 415, 18)}},
        -- 14
        {'Paineel', 'Give Seal of Kastane to Gerot Kastane in Paineel for Note to Marl.',
            nil, {{'Note to Marl'}},
            turnin = {npc = 'Gerot Kastane', items = {{'Seal of Kastane', 1}}, loc = eqLoc(610, 825, -95)}},
        -- 15
        {'Toxxulia Forest', 'Give Note to Marl to Marl Kastane in Toxxulia Forest.',
            advanceWhenMissing = {'Note to Marl'},
            turnin = {npc = 'Marl Kastane', items = {{'Note to Marl', 1}}, loc = eqLoc(-820, 415, 18)}},
        -- 16
        {'The Hole', 'Loot Cell Key from mimics in The Hole, give Cell Key to Caradon (+421, -188) to spawn Kyrenna, defeat Kyrenna for Heart of Kyrenna and Blood of Kyrenna, and combine Heart of Kyrenna in Soulcase for Heart of the Innocent.',
            {'Kyrenna', 'Caradon', 'a chest', 'a mimic'}, {{'Heart of the Innocent'}, {'Blood of Kyrenna'}},
            turnin = {npc = 'Caradon', items = {{'Cell Key', 1}}, skipIfPresent = 'Kyrenna', loc = eqLoc(421, -188, -195)},
            combine = {container = {'Soulcase', 'Soul Case'}, items = {'Heart of Kyrenna'}, skipIfHave = 'Heart of the Innocent'},
            extraLoot = {'Cell Key', 'Heart of Kyrenna'},
            camp = eqLoc(421, -188, -195, 40)},
        -- 17
        {'Toxxulia Forest', 'Give Blood of Kyrenna to Marl Kastane in Toxxulia Forest for Dark Shroud.',
            nil, {{'Dark Shroud'}},
            turnin = {npc = 'Marl Kastane', items = {{'Blood of Kyrenna', 1}}, loc = eqLoc(-820, 415, 18)}},
        -- 18
        {'The Hole', 'Give Dark Shroud to Ghost of Glohnor at the revenant tower to spawn Mummy of Glohnor, then defeat it for Head of Glohnor and Glohnor Wrappings.',
            {'Mummy of Glohnor'}, {{'Head of Glohnor'}, {'Glohnor Wrappings'}},
            turnin = {npc = 'Ghost of Glohnor', items = {{'Dark Shroud', 1}}, skipIfPresent = 'Mummy of Glohnor', loc = eqLoc(-780, 480, -240)},
            camp = eqLoc(-780, 480, -240, 40)},
        -- 19
        {'Paineel', 'Give Head of Glohnor to Gerot Kastane in Paineel for Head of the Valiant.',
            nil, {{'Head of the Valiant'}},
            turnin = {npc = 'Gerot Kastane', items = {{'Head of Glohnor', 1}}, loc = eqLoc(610, 825, -95)}},
        -- 20
        {'Toxxulia Forest', 'Give Glohnor Wrappings to Marl Kastane in Toxxulia Forest for Will of Innoruuk.',
            nil, {{'Will of Innoruuk'}},
            turnin = {npc = 'Marl Kastane', items = {{'Glohnor Wrappings', 1}}, loc = eqLoc(-820, 415, 18)}},
        -- 21
        {'City of Mist', "Give Corrupted Ghoulbane, Heart of the Innocent, Head of the Valiant, and Will of Innoruuk to Lhranc, defeat hostile Lhranc, and hand Lhranc's Token/Coin to Marl Kastane for Innoruuk's Curse!",
            {'Lhranc'}, {{"Innoruuk's Curse"}}, 'Marl Kastane',
            dialogue = {npc = 'Lhranc', phrase = 'HAIL', loc = eqLoc(0, 90)},
            turnins = {
                {
                    npc = 'Lhranc',
                    items = {
                        {'Corrupted Ghoulbane', 1},
                        {'Heart of the Innocent', 1},
                        {'Head of the Valiant', 1},
                        {'Will of Innoruuk', 1},
                    },
                    loc = eqLoc(135, -750, 250),
                },
                {
                    npc = 'Marl Kastane',
                    items = {{{"Lhranc's Token", "Lhranc's Coin"}, 1}},
                    loc = eqLoc(135, -750, 250),
                },
            },
            extraLoot = {"Lhranc's Token", "Lhranc's Coin"},
            camp = eqLoc(135, -750, 250, 40)},
    },
}
