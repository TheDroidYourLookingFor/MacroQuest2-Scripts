local function eqLoc(locY, locX, locZ, radius)
    return {x = locX, y = locY, z = locZ or 0, radius = radius}
end

return {
    title = 'Cleric 1.0 / Water Sprinkler of Nem Ankh',
    reward = 'Water Sprinkler of Nem Ankh',
    skipWithItems = {
        {first = 1, next = 12, item = 'Orb of Vapor'},
        {first = 1, next = 10, item = "Zordak's Box of Bindings"},
        {first = 1, next = 9, item = 'Orb of Clear Water'},
        {first = 1, next = 6, item = 'Orb of Frozen Water'},
    },
    resumeItems = {
        {12, {'Orb of Vapor'}},
        {11, {"Zordak Ragefire's Heart", 'Impure Heart of Zordak Ragefire'}},
        {10, {"Zordak's Box of Bindings"}},
        {9, {'Shimmering Pearl'}},
        {8, {'Sceptre of Ixiblat Fer'}, {'Singed Scroll'}},
        {7, {'Sceptre of Ixiblat Fer'}},
        {6, {'Orb of Frozen Water'}},
        {5, {'Coral Statue of Tarew'}, {"Lord Gimblox's Signet Ring"}},
        {3, {'Ornate Sea Shell'}},
        {2, {"Lord Bergurgle's Crown"}},
    },
    steps = {
        -- 1
        {'Lake Rathetear', "Defeat Lord Bergurgle in the underwater tower (+2777, +159) and loot Lord Bergurgle's Crown.",
            {'Lord Bergurgle'}, {{"Lord Bergurgle's Crown"}},
            placeholders = {'a deepwater goblin', 'a goblin net master', 'a aqua goblin'},
            camp = eqLoc(2777, 159, -95, 35)},
        -- 2
        {'Lake Rathetear', "Give Lord Bergurgle's Crown to Shmendrik Lavawalker, defeat a spirit of flame for Damaged Goblin Crown, and hand it to Natasha Whitewater for Ornate Sea Shell.",
            {'a spirit of flame'}, {{'Ornate Sea Shell'}}, 'Natasha Whitewater',
            turnins = {
                {npc = 'Shmendrik Lavawalker', items = {{"Lord Bergurgle's Crown", 1}}, skipIfHave = 'Damaged Goblin Crown', skipIfPresent = 'a spirit of flame', loc = eqLoc(35, -3615, 52)},
                {npc = 'Natasha Whitewater', items = {{'Damaged Goblin Crown', 1}}, loc = eqLoc(110, -3580, 52)},
            },
            extraLoot = {'Damaged Goblin Crown'},
            camp = eqLoc(35, -3615, 52, 40)},
        -- 3
        {'Timorous Deep', 'Give Ornate Sea Shell to Omat Vastsea (-2224, -11565) for Coral Statue of Tarew.',
            nil, {{'Coral Statue of Tarew'}},
            turnin = {npc = 'Omat Vastsea', items = {{'Ornate Sea Shell', 1}}, loc = eqLoc(-2224, -11565, 18)}},
        -- 4
        {"Solusek's Eye", "Defeat Lord Gimblox (-795, -362) in Solusek's Eye and loot Lord Gimblox's Signet Ring.",
            {'Lord Gimblox'}, {{"Lord Gimblox's Signet Ring"}},
            placeholders = {'a fire goblin', 'a goblinbartender', 'a flame goblin'},
            camp = eqLoc(-795, -362, 18, 35)},
        -- 5
        {'Temple of Solusek Ro', "Give Coral Statue of Tarew and Lord Gimblox's Signet Ring to Ostorm, defeat A Seeker / Plasmatic Priest for Swirlspine Belt / Blood Soaked Plasmatic Priest Robe, and obtain Orb of Frozen Water.",
            {'a seeker', 'A Seeker', 'a plasmatic priest'}, {{'Orb of Frozen Water', 'Ornate Sea Shell'}},
            turnins = {
                {npc = 'Ostorm', platinum = 1000, skipIfHave = 'Coral Statue of Tarew', loc = eqLoc(315, 52, 28)},
                {npc = 'Ostorm', items = {{'Coral Statue of Tarew', 1}}, loc = eqLoc(315, 52, 28)},
                {npc = 'Ostorm', items = {{"Lord Gimblox's Signet Ring", 1}}, loc = eqLoc(315, 52, 28)},
            },
            camp = eqLoc(315, 52, 28, 40)},
        -- 6
        {'Burning Woods', 'Give Ornate Sea Shell to Naxot Deepwater to spawn Ixiblat Fer, then defeat Ixiblat Fer (+1500, -2000) for Sceptre of Ixiblat Fer.',
            {'Ixiblat Fer'}, {{'Sceptre of Ixiblat Fer'}},
            turnin = {npc = 'Naxot Deepwater', items = {{'Ornate Sea Shell', 1}}, skipIfPresent = 'Ixiblat Fer', loc = eqLoc(1500, -2000, -280)},
            camp = eqLoc(1500, -2000, -280, 50)},
        -- 7
        {'Chardok', 'Defeat Overking Bathezid in Chardok and loot Singed Scroll.',
            {'Overking Bathezid'}, {{'Singed Scroll'}},
            camp = eqLoc(-760, -180, -230, 45)},
        -- 8
        {'Timorous Deep', 'Give Sceptre of Ixiblat Fer and Singed Scroll to Omat Vastsea for Orb of Clear Water, then give Orb of Clear Water to Natasha Whitewater for Shimmering Pearl.',
            nil, {{'Shimmering Pearl'}},
            turnins = {
                {npc = 'Omat Vastsea', items = {{'Sceptre of Ixiblat Fer', 1}, {'Singed Scroll', 1}}, skipIfHave = 'Orb of Clear Water', loc = eqLoc(-2224, -11565, 18)},
                {npc = 'Natasha Whitewater', items = {{'Orb of Clear Water', 1}}, loc = eqLoc(-2209, -11602, 18)},
            }},
        -- 9
        {"Nagafen's Lair", "Give Shimmering Pearl to human Zordak Ragefire (-312, -1381, -41) in Solusek B for Zordak's Box of Bindings.",
            nil, {{"Zordak's Box of Bindings"}},
            turnin = {npc = 'Zordak Ragefire', items = {{'Shimmering Pearl', 1}}, loc = eqLoc(-312, -1381, -41)}},
        -- 10
        {'Skyfire Mountains', "Loot four Pearlescent Fragments from Skyfire mobs, combine them in Zordak's Box of Bindings for Assembled Pearlescent Shard, give it to Warder Cecilia (-3200, +3000), and defeat dragon Zordak Ragefire for Impure Heart of Zordak Ragefire.",
            {'Zordak Ragefire', 'a mature wurm', 'a skyfire drake', 'a chromodrac', 'a lava walker'},
            {{'Impure Heart of Zordak Ragefire', "Zordak's Heart of Fire"}},
            placeholders = {'*'},
            combine = {
                container = "Zordak's Box of Bindings",
                items = {'Pearlescent Fragment', 'Pearlescent Fragment', 'Pearlescent Fragment', 'Pearlescent Fragment'},
                skipIfHave = {'Assembled Pearlescent Shard', 'An Assembled Pearlescent Shard'},
            },
            turnin = {
                npc = 'Warder Cecilia',
                items = {{{'Assembled Pearlescent Shard', 'An Assembled Pearlescent Shard'}, 1}},
                skipIfPresent = 'Zordak Ragefire',
                loc = eqLoc(-3200, 3000, -150),
            },
            extraLoot = {'Pearlescent Fragment'}},
        -- 11
        {'Timorous Deep', 'Combine Pearlescent Seal and Swirling Pearl in the Impure Heart, then give the finished heart to Omat Vastsea.',
            nil, {{'Orb of Vapor', 'Orb of the Triumvirate', 'Triumvirate of Water'}},
            combine = {
                container = 'Impure Heart of Zordak Ragefire',
                items = {'Pearlescent Seal', 'Swirling Pearl'},
                skipIfHave = {"Zordak Ragefire's Heart", "Zordak's Heart of Fire"},
            },
            turnin = {
                npc = 'Omat Vastsea',
                items = {{{"Zordak Ragefire's Heart", "Zordak's Heart of Fire"}, 1}},
                loc = eqLoc(-2224, -11565, 18),
            }},
        -- 12
        {'Timorous Deep', 'Hand the completed Orb / Triumvirate of Water to Jhassad Oceanson -> Avatar of Water in Timorous Deep for Water Sprinkler of Nem Ankh!',
            nil, {{'Water Sprinkler of Nem Ankh'}},
            turnins = {
                {npc = 'Jhassad Oceanson', items = {{'Orb of Vapor', 1}, {'Orb of Clear Water', 1}, {'Orb of Frozen Water', 1}}, skipIfHave = {'Orb of the Triumvirate', 'Triumvirate of Water'}, skipIfPresent = 'Avatar of Water', loc = eqLoc(-1860, -11850, 2)},
                {npc = 'Avatar of Water', items = {{{'Orb of the Triumvirate', 'Triumvirate of Water'}, 1}}, loc = eqLoc(-1860, -11850, 2)},
            }},
    },
}
