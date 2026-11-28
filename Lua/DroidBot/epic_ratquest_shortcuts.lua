local rogue, shaman = ...

local rogueSteps = {
    {'North Qeynos', 'Defeat Renux Herkanor and loot Translated Parchment and Jagged Diamond Dagger.',
        {'Renux Herkanor'}, {{'Translated Parchment'}, {'Jagged Diamond Dagger'}}},
    rogue.steps[8], rogue.steps[9], rogue.steps[10],
    rogue.steps[11], rogue.steps[12], rogue.steps[13], rogue.steps[14], rogue.steps[15],
    rogue.steps[21],
}

local gemStep, bondlStep = shaman.steps[1], shaman.ratQuestSteps[2]
local tinyGemBatch = 16
local shamanSteps = {
    {gemStep[1], string.format('Collect %d Tiny Gems from the lesser spirit spawned by Peg Leg.', tinyGemBatch),
        gemStep[3], {{'Tiny Gem', count = tinyGemBatch}}, gemStep[5], camp = gemStep.camp, dialogue = gemStep.dialogue},
    {bondlStep[1], 'Give Bondl Felligan the Tiny Gems individually for Truespirit faction.',
        advanceWhenMissing = {'Tiny Gem'},
        turnin = {npc = bondlStep.turnin.npc, items = {{'Tiny Gem', 1}}, repeatWhenConsumed = 'Tiny Gem'}},
    {bondlStep[1], 'Verify Truespirit faction before using the tear.',
        manual = 'Check Truespirit faction. Mark step done when ready, or set the checkpoint back to step 1 for another batch.'},
    shaman.steps[19], shaman.steps[20], shaman.steps[21],
}

return {
    rogue_ratquest = {
        title = 'Rogue 1.0 / RatQuest shortcut',
        reward = rogue.reward,
        ratQuestShortcut = true,
        steps = rogueSteps,
        skipWithItems = {
            {first = 1, next = 10, items = {{"General's Pouch", 'Generals Pouch'}, {'Cazic Quill', "Cazic's Quill"}, {'Jagged Diamond Dagger'}}},
            {first = 1, next = 5, items = {{"General's Pouch", 'Generals Pouch'}, {'Jagged Diamond Dagger'}}},
            {first = 1, next = 3, items = {{'Sealed Box'}, {'Jagged Diamond Dagger'}}},
        },
    },
    shaman_ratquest = {
        title = 'Shaman 1.0 / RatQuest shortcut',
        reward = shaman.reward,
        ratQuestShortcut = true,
        steps = shamanSteps,
        resumeItems = {{6, {'Iksar Scale'}}, {2, {'Tiny Gem', count = tinyGemBatch}}},
        skipWithItems = {{first = 1, next = 6, item = 'Iksar Scale'}},
    },
}
