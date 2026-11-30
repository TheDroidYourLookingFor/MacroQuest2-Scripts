local Farm = {}

local itemVariants = {'', ' (Enchanted)', ' (Legendary)', ' (Mythic)'}

local zoneAliases = {
    ["Ak'Anon"] = 'akanon',
    ['Arena'] = 'arena',
    ['Befallen'] = 'befallen',
    ['Blackburrow'] = 'blackburrow',
    ['Burning Woods'] = 'burningwood',
    ['Butcherblock Mountains'] = 'butcher',
    ['Castle Mistmoore'] = 'mistmoore',
    ['Cazic-Thule'] = 'cazicthule',
    ['Chardok'] = 'chardok',
    ['City of Mist'] = 'citymist',
    ['Clan Crushbone'] = 'crushbone',
    ['Clan RunnyEye'] = 'runnyeye',
    ["Dagnor's Cauldron"] = 'cauldron',
    ['Dalnir'] = 'dalnir',
    ['Dreadlands'] = 'dreadlands',
    ['East Cabilis'] = 'cabeast',
    ['East Commonlands'] = 'ecommons',
    ['East Freeport'] = 'freporte',
    ['East Karana'] = 'eastkarana',
    ['Eastern Wastes'] = 'eastwastes',
    ['Emerald Jungle'] = 'emeraldjungle',
    ["Erud's Crossing"] = 'erudsxing',
    ['Erudin'] = 'erudnext',
    ['Erudin Palace'] = 'erudnint',
    ['Estate of Unrest'] = 'unrest',
    ['Everfrost Peaks'] = 'everfrost',
    ['Feerrott'] = 'feerrott',
    ['Felwithe'] = 'felwithea',
    ['Field of Bone'] = 'fieldofbone',
    ['Firiona Vie'] = 'firiona',
    ['Frontier Mountains'] = 'frontiermtns',
    ['Fungus Grove'] = 'fungusgrove',
    ['Gorge of King Xorbb'] = 'beholder',
    ['Great Divide'] = 'greatdivide',
    ['Greater Faydark'] = 'gfaydark',
    ['Grimling Forest'] = 'grimling',
    ['Grobb'] = 'grobb',
    ['Halas'] = 'halas',
    ['HighKeep'] = 'highkeep',
    ['Highpass Hold'] = 'highpasshold',
    ['Hollowshade Moor'] = 'hollowshade',
    ['Iceclad Ocean'] = 'iceclad',
    ['Innothule Swamp'] = 'innothule',
    ['Kaesora'] = 'kaesora',
    ["Karnor's Castle"] = 'karnor',
    ['Kedge Keep'] = 'kedge',
    ['Kerra Isle'] = 'kerraridge',
    ['Kithicor Forest'] = 'kithicor',
    ['Lake of Ill Omen'] = 'lakeofillomen',
    ['Lake Rathetear'] = 'lakerathe',
    ['Lavastorm Mountains'] = 'lavastorm',
    ['Lesser Faydark'] = 'lfaydark',
    ['Lower Guk'] = 'gukbottom',
    ["Maiden's Eye"] = 'maiden',
    ['Mines of Nurga'] = 'nurga',
    ['Misty Thicket'] = 'misty',
    ["Nagafen's Lair"] = 'soldungb',
    ['Najena'] = 'najena',
    ['Nektulos Forest'] = 'nektulos',
    ['Neriak Commons'] = 'neriakb',
    ['Neriak Foreign Quarter'] = 'neriaka',
    ['Neriak Third Gate'] = 'neriakc',
    ['North Freeport'] = 'freportn',
    ['North Kaladim'] = 'kaladimb',
    ['North Karana'] = 'northkarana',
    ['North Qeynos'] = 'qeynos2',
    ['North Ro'] = 'nro',
    ['Oasis of Marr'] = 'oasis',
    ['Ocean of Tears'] = 'oot',
    ['Oggok'] = 'oggok',
    ['Old Sebilis'] = 'sebilis',
    ['Paineel'] = 'paineel',
    ['Permafrost Keep'] = 'permafrost',
    ['Plane of Fear'] = 'fearplane',
    ['Plane of Hate'] = 'hateplane',
    ['Plane of Sky'] = 'airplane',
    ['Qeynos Catacombs'] = 'qcat',
    ['Qeynos Hills'] = 'qeytoqrg',
    ['Rathe Mountains'] = 'rathemtn',
    ['Rivervale'] = 'rivervale',
    ["Shadeweaver's Thicket"] = 'shadeweaver',
    ['Shar Vahl'] = 'sharvahl',
    ['Skyfire Mountains'] = 'skyfire',
    ["Solusek's Eye"] = 'soldunga',
    ['South Kaladim'] = 'kaladima',
    ['South Karana'] = 'southkarana',
    ['South Qeynos'] = 'qeynos',
    ['South Ro'] = 'sro',
    ['Southern Felwithe'] = 'felwitheb',
    ['Splitpaw'] = 'paw',
    ['Steamfont Mountains'] = 'steamfont',
    ['Stonebrunt Mountains'] = 'stonebrunt',
    ['Surefall Glade'] = 'qrg',
    ['Swamp of No Hope'] = 'swampofnohope',
    ['Temple of Droga'] = 'droga',
    ['Temple of Solusek Ro'] = 'soltemple',
    ['Tenebrous Mountains'] = 'tenebrous',
    ['The Deep'] = 'thedeep',
    ['The Grey'] = 'thegrey',
    ['The Hole'] = 'hole',
    ['The Overthere'] = 'overthere',
    ['Timorous Deep'] = 'timorous',
    ['Toxxulia Forest'] = 'tox',
    ["Trakanon's Teeth"] = 'trakanon',
    ['Upper Guk'] = 'guktop',
    ['Warsliks Wood'] = 'warslikswood',
    ['West Cabilis'] = 'cabwest',
    ['West Commonlands'] = 'commons',
    ['West Freeport'] = 'freportw',
    ['West Karana'] = 'qey2hh1',
}

local alternateShortNames = {
    ['Arena'] = {'arena', 'arena2'},
    ['Befallen'] = {'befallen', 'befallenb'},
    ['East Freeport'] = {'freporte', 'freeporteast'},
    ['Feerrott'] = {'feerrott', 'feerrott2'},
    ['Felwithe'] = {'felwithea'},
    ['Highpass Hold'] = {'highpass', 'highpasshold'},
    ['Innothule Swamp'] = {'innothule', 'innothuleb'},
    ['Kithicor Forest'] = {'kithicor', 'kithforest'},
    ['Misty Thicket'] = {'misty', 'mistythicket'},
    ['North Freeport'] = {'freportn', 'freeportnorth'},
    ['North Ro'] = {'nro', 'northro'},
    ['Ocean of Tears'] = {'oot', 'oceanoftears'},
    ['Plane of Hate'] = {'hateplane', 'hateplaneb'},
    ['South Ro'] = {'sro', 'southro'},
    ['Steamfont Mountains'] = {'steamfont', 'steamfontmts'},
    ['Toxxulia Forest'] = {'tox', 'toxxulia'},
    ['West Commonlands'] = {'commons', 'commonlands'},
    ['West Freeport'] = {'freportw', 'freeportwest'},
}

local waypoints = {
    ["Ak'Anon"] = {'Faydwer', "Ak'Anon", 'AkAnon'},
    ['Arena'] = {'Antonica', 'The Arena', 'Arena', 'The Arena (A)'},
    ['Befallen'] = {'Antonica', 'Befallen', 'Befallen (A)'},
    ['Blackburrow'] = {'Antonica', 'Blackburrow', 'BlackBurrow'},
    ['Burning Woods'] = {'Kunark', 'Burning Woods', 'The Burning Woods'},
    ['Butcherblock Mountains'] = {'Faydwer', 'Butcherblock Mountains'},
    ['Castle Mistmoore'] = {'Faydwer', 'Castle Mistmoore'},
    ['Cazic-Thule'] = {'Antonica', 'Cazic-Thule', 'Lost Temple of Cazic-Thule'},
    ['Chardok'] = {'Kunark', 'Chardok'},
    ['City of Mist'] = {'Kunark', 'City of Mist'},
    ['Clan Crushbone'] = {'Faydwer', 'Clan Crushbone', 'Crushbone'},
    ['Clan RunnyEye'] = {'Antonica', 'Clan RunnyEye', 'Runnyeye', 'RunnyEye Citadel'},
    ["Dagnor's Cauldron"] = {'Faydwer', "Dagnor's Cauldron", 'Dagnors Cauldron'},
    ['Dalnir'] = {'Kunark', 'Dalnir', 'Crypt of Dalnir'},
    ['Dreadlands'] = {'Kunark', 'Dreadlands', 'The Dreadlands'},
    ['East Cabilis'] = {'Kunark', 'East Cabilis', 'Cabilis (East)'},
    ['East Commonlands'] = {'Antonica', 'East Commonlands'},
    ['East Freeport'] = {'Antonica', 'East Freeport'},
    ['East Karana'] = {'Antonica', 'East Karana', 'Eastern Plains of Karana'},
    ['Eastern Wastes'] = {'Velious', 'Eastern Wastes', 'The Eastern Wastes'},
    ['Emerald Jungle'] = {'Kunark', 'Emerald Jungle', 'The Emerald Jungle'},
    ["Erud's Crossing"] = {'Odus', "Erud's Crossing"},
    ['Erudin'] = {'Odus', 'Erudin', 'City of Erudin'},
    ['Erudin Palace'] = {'Odus', 'Erudin Palace'},
    ['Estate of Unrest'] = {'Faydwer', 'Estate of Unrest', 'Unrest'},
    ['Everfrost Peaks'] = {'Antonica', 'Everfrost', 'Everfrost Peaks'},
    ['Feerrott'] = {'Antonica', 'The Feerrott', 'Feerrott', 'The Feerrott(A)'},
    ['Felwithe'] = {'Faydwer', 'Northern Felwithe', 'Felwithe', 'Felwithe (A)'},
    ['Field of Bone'] = {'Kunark', 'Field of Bone', 'The Field of Bone'},
    ['Firiona Vie'] = {'Kunark', 'Firiona Vie'},
    ['Frontier Mountains'] = {'Kunark', 'Frontier Mountains'},
    ['Fungus Grove'] = {'Luclin', 'Fungus Grove'},
    ['Gorge of King Xorbb'] = {'Antonica', 'Gorge of King Xorbb', 'Beholder'},
    ['Great Divide'] = {'Velious', 'Great Divide', 'The Great Divide'},
    ['Greater Faydark'] = {'Faydwer', 'Greater Faydark', 'The Greater Faydark'},
    ['Grimling Forest'] = {'Luclin', 'Grimling Forest'},
    ['Grobb'] = {'Antonica', 'Grobb'},
    ['Halas'] = {'Antonica', 'Halas'},
    ['HighKeep'] = {'Antonica', 'HighKeep', 'High Keep'},
    ['Highpass Hold'] = {'Antonica', 'Highpass Hold'},
    ['Hollowshade Moor'] = {'Luclin', 'Hollowshade Moor'},
    ['Iceclad Ocean'] = {'Velious', 'Iceclad Ocean'},
    ['Innothule Swamp'] = {'Antonica', 'Innothule Swamp', 'Innothule Swamp (A)'},
    ['Kaesora'] = {'Kunark', 'Kaesora'},
    ["Karnor's Castle"] = {'Kunark', "Karnor's Castle", 'Karnors Castle'},
    ['Kedge Keep'] = {'Faydwer', 'Kedge Keep'},
    ['Kerra Isle'] = {'Odus', 'Kerra Isle', 'Kerra Ridge'},
    ['Kithicor Forest'] = {'Antonica', 'Kithicor Forest', 'Kithicor Woods', 'Kithicor Forest (A)'},
    ['Lake of Ill Omen'] = {'Kunark', 'Lake of Ill Omen'},
    ['Lake Rathetear'] = {'Antonica', 'Lake Rathetear', 'Lake Rathetear (Outside Arena)'},
    ['Lavastorm Mountains'] = {'Antonica', 'Lavastorm Mountains', 'Lavastorm'},
    ['Lesser Faydark'] = {'Faydwer', 'Lesser Faydark', 'The Lesser Faydark'},
    ['Lower Guk'] = {'Antonica', 'Lower Guk (Undead Side)', 'Lower Guk'},
    ["Maiden's Eye"] = {'Luclin', "Maiden's Eye", 'The Maiden\'s Eye'},
    ['Mines of Nurga'] = {'Kunark', 'Mines of Nurga', 'Nurga'},
    ['Misty Thicket'] = {'Antonica', 'Misty Thicket', 'Misty Thicket (A)'},
    ["Nagafen's Lair"] = {'Antonica', "Nagafen's Lair", 'Solusek B'},
    ['Najena'] = {'Antonica', 'Najena'},
    ['Nektulos Forest'] = {'Antonica', 'Nektulos Forest'},
    ['Neriak Commons'] = {'Antonica', 'Neriak Commons', 'Neriak (Commons)'},
    ['Neriak Foreign Quarter'] = {'Antonica', 'Neriak Foreign Quarter', 'Neriak (Foreign Quarter)'},
    ['Neriak Third Gate'] = {'Antonica', 'Neriak Third Gate', 'Neriak (Third Gate)'},
    ['North Freeport'] = {'Antonica', 'North Freeport'},
    ['North Kaladim'] = {'Faydwer', 'North Kaladim', 'Northern Kaladim', 'Kaladim (North)', 'Kaladim (B)'},
    ['North Karana'] = {'Antonica', 'North Karana', 'Northern Plains of Karana'},
    ['North Qeynos'] = {'Antonica', 'North Qeynos'},
    ['North Ro'] = {'Antonica', 'North Ro', 'Northern Desert of Ro', 'North Ro (A)'},
    ['Oasis of Marr'] = {'Antonica', 'Oasis of Marr'},
    ['Ocean of Tears'] = {'Antonica', 'Ocean of Tears', 'Ocean of Tears (Cyclops Island)'},
    ['Oggok'] = {'Antonica', 'Oggok'},
    ['Old Sebilis'] = {'Kunark', 'Old Sebilis', 'Ruins of Sebilis', 'Sebilis'},
    ['Paineel'] = {'Odus', 'Paineel'},
    ['Permafrost Keep'] = {'Antonica', 'Permafrost Keep', 'Permafrost', 'Permafrost Caverns'},
    ['Plane of Fear'] = {'The Planes', 'Plane of Fear'},
    ['Plane of Hate'] = {'The Planes', 'Plane of Hate', 'The Plane of Hate'},
    ['Plane of Sky'] = {'The Planes', 'Plane of Sky', 'The Plane of Sky'},
    ['Qeynos Catacombs'] = {'Antonica', 'Qeynos Catacombs', 'Qeynos Aqueducts'},
    ['Qeynos Hills'] = {'Antonica', 'Qeynos Hills'},
    ['Rathe Mountains'] = {'Antonica', 'Rathe Mountains', 'The Rathe Mountains', 'Mountains of Rathe'},
    ['Rivervale'] = {'Antonica', 'Rivervale'},
    ["Shadeweaver's Thicket"] = {'Luclin', "Shadeweaver's Thicket"},
    ['Shar Vahl'] = {'Luclin', 'Shar Vahl'},
    ['Skyfire Mountains'] = {'Kunark', 'Skyfire Mountains'},
    ["Solusek's Eye"] = {'Antonica', "Solusek's Eye", 'Solusek A'},
    ['South Kaladim'] = {'Faydwer', 'South Kaladim', 'Southern Kaladim', 'Kaladim (South)', 'Kaladim (A)'},
    ['South Karana'] = {'Antonica', 'South Karana', 'Southern Plains of Karana'},
    ['South Qeynos'] = {'Antonica', 'South Qeynos'},
    ['South Ro'] = {'Antonica', 'South Ro', 'Southern Desert of Ro', 'South Ro (A)'},
    ['Southern Felwithe'] = {'Faydwer', 'Southern Felwithe', 'Felwithe (B)'},
    ['Splitpaw'] = {'Antonica', 'Splitpaw', 'Infected Paw', 'Splitpaw Lair'},
    ['Steamfont Mountains'] = {'Faydwer', 'Steamfont Mountains'},
    ['Stonebrunt Mountains'] = {'Odus', 'Stonebrunt Mountains'},
    ['Surefall Glade'] = {'Antonica', 'Surefall Glade'},
    ['Swamp of No Hope'] = {'Kunark', 'Swamp of No Hope'},
    ['Temple of Droga'] = {'Kunark', 'Temple of Droga', 'Droga'},
    ['Temple of Solusek Ro'] = {'Antonica', 'Temple of Solusek Ro'},
    ['Tenebrous Mountains'] = {'Luclin', 'Tenebrous Mountains', 'The Tenebrous Mountains'},
    ['The Deep'] = {'Luclin', 'The Deep'},
    ['The Grey'] = {'Luclin', 'The Grey'},
    ['The Hole'] = {'Odus', 'The Hole', 'Ruins of Old Paineel', 'The Ruins of Old Paineel'},
    ['The Overthere'] = {'Kunark', 'The Overthere', 'Overthere'},
    ['Timorous Deep'] = {'Kunark', 'Timorous Deep'},
    ['Toxxulia Forest'] = {'Odus', 'Toxxulia Forest'},
    ["Trakanon's Teeth"] = {'Kunark', "Trakanon's Teeth", 'Trakanons Teeth'},
    ['Upper Guk'] = {'Antonica', 'Upper Guk', 'Guk'},
    ['Warsliks Wood'] = {'Kunark', 'Warsliks Wood', "Warslik's Woods"},
    ['West Cabilis'] = {'Kunark', 'West Cabilis', 'Cabilis (West)'},
    ['West Commonlands'] = {'Antonica', 'West Commonlands', 'Commonlands'},
    ['West Freeport'] = {'Antonica', 'West Freeport'},
    ['West Karana'] = {'Antonica', 'West Karana', 'Western Plains of Karana'},
}

-- Convert EverQuest /loc (Y, X, Z) coordinates into MacroQuest world (X, Y, Z) coordinates.
function Farm.eqLoc(locY, locX, locZ, radius)
    return {x = tonumber(locX) or 0, y = tonumber(locY) or 0, z = tonumber(locZ) or 0, radius = radius}
end

Farm.itemVariants = itemVariants
Farm.waypoints = waypoints
Farm.zoneAliases = zoneAliases

local function read(fn)
    local ok, value = pcall(fn)
    if ok then return value end
    return nil
end

local function key(value)
    return (tostring(value or ''):lower():gsub('[^%w]', ''))
end

local function stripVariantSuffix(name)
    local text = tostring(name or '')
    text = text:gsub('%s*%(Enchanted%)$', '')
    text = text:gsub('%s*%(Legendary%)$', '')
    text = text:gsub('%s*%(Mythic%)$', '')
    return text
end

function Farm.stripVariantSuffix(name)
    return stripVariantSuffix(name)
end

local function isNightHour(hour)
    if type(hour) ~= 'number' then return true end
    return hour >= 20 or hour < 6
end

function Farm.new(mq, routes, settings, travelNetwork, warn)
    local server = tostring(read(function() return mq.TLO.EverQuest.Server() end) or ''):lower()
    if server:find('ratquest', 1, true) then
        local serverRoutes = {}
        for class, route in pairs(routes) do
            serverRoutes[class] = route
            if type(route) == 'table' and route.ratQuestSteps then
                local resolved = {}
                for key, value in pairs(route) do resolved[key] = value end
                resolved.steps = {}
                for index, step in ipairs(route.steps) do
                    resolved.steps[index] = route.ratQuestSteps[index] or step
                end
                serverRoutes[class] = resolved
            end
        end
        routes = serverRoutes
    end
    local self = {routes = routes, classes = {}, patrolIndex = 1}
    local issues = {}
    for class, route in pairs(routes) do
        if type(route) == 'table' then
            self.classes[#self.classes + 1] = class
            for index, step in ipairs(route.steps or {}) do
                if type(step) ~= 'table' or not waypoints[step[1]] then
                    issues[#issues + 1] = string.format('%s step %d has no waypoint', class, index)
                end
            end
            local previous = #(route.steps or {}) + 1
            for _, milestone in ipairs(route.resumeItems or {}) do
                local index = milestone[1]
                if type(index) ~= 'number' or index < 1 or index > previous or index % 1 ~= 0 then
                    issues[#issues + 1] = class .. ' has an invalid resume milestone'
                    break
                end
                previous = index
            end
        end
    end
    for zone in pairs(zoneAliases) do
        if not waypoints[zone] then issues[#issues + 1] = zone .. ' has an alias but no waypoint' end
    end
    table.sort(self.classes)
    if #issues > 0 then
        table.sort(issues)
        local report = warn or print
        report('Epic Farm route data: ' .. table.concat(issues, '; '))
    end

    function self:routeEnabled(class)
        local route = routes[class]
        return route ~= nil and (not route.ratQuestShortcut or settings().ratQuestEpicShortcuts == true)
    end

    function self:step(class)
        local profile = settings()
        if not profile.ratQuestEpicEnabled then return end
        class = class or profile.ratQuestEpicRoute
        local route = routes[class]
        if not self:routeEnabled(class) then return end
        local index = math.max(1, math.min(#route.steps + 1,
            math.floor(tonumber(profile.ratQuestEpicSteps[class]) or 1)))
        return route.steps[index], route, index
    end

    function self:itemVariants(name)
        local base = stripVariantSuffix(name)
        local list = {}
        for _, suffix in ipairs(itemVariants) do
            list[#list + 1] = base .. suffix
        end
        return list
    end

    function self:itemCount(name, requireAllVariants)
        if type(name) ~= 'string' or name == '' then return 0 end
        local base = stripVariantSuffix(name)
        local total = 0
        local anyNumeric = false
        for _, suffix in ipairs(itemVariants) do
            local count = tonumber(read(function() return mq.TLO.FindItemCount('=' .. base .. suffix)() end))
            if count ~= nil then
                anyNumeric = true
                total = total + count
            elseif requireAllVariants then
                return nil
            end
        end
        if not anyNumeric then return nil end
        return total
    end

    function self:itemCountById(baseId)
        baseId = tonumber(baseId)
        if not baseId or baseId <= 0 then return nil end
        local findItem = mq.TLO and mq.TLO.FindItem
        if findItem == nil then return nil end
        local total = 0
        for _, offset in ipairs({0, 1000000, 2000000, 3000000}) do
            local checkId = baseId + offset
            local foundId = tonumber(read(function() return findItem(checkId).ID() end))
            if foundId == checkId then
                local stack = tonumber(read(function() return findItem(checkId).Stack() end)) or 1
                total = total + math.max(1, stack)
            end
        end
        return total
    end

    function self:rewardCount(route)
        if not route then return nil end
        if route.rewardId then
            local byId = self:itemCountById(route.rewardId)
            if byId ~= nil then return byId end
        end
        if type(route.rewardAliases) == 'table' and #route.rewardAliases > 0 then
            local first = self:itemCount(route.rewardAliases[1])
            if first == nil then return nil end
            return self:aliasGroupCount(route.rewardAliases)
        end
        return self:itemCount(route.reward)
    end

    function self:aliasGroupCount(aliases)
        if type(aliases) == 'string' then return self:itemCount(aliases) or 0 end
        if type(aliases) ~= 'table' then return 0 end
        if aliases.id then return self:itemCountById(aliases.id) or 0 end
        local total = 0
        local seen = {}
        for _, name in ipairs(aliases) do
            local k = key(stripVariantSuffix(name))
            if k ~= '' and not seen[k] then
                seen[k] = true
                total = total + (self:itemCount(name) or 0)
            end
        end
        return total
    end

    function self:requirementMet(aliases)
        if type(aliases) ~= 'table' then
            return (self:itemCount(tostring(aliases or '')) or 0) >= 1
        end
        local required = math.max(1, math.floor(tonumber(aliases.count) or 1))

        return self:aliasGroupCount(aliases) >= required
    end

    function self:resumePoint(class)
        local _, route, saved = self:step(class)
        if not route then return end
        for _, milestone in ipairs(route.resumeItems or {}) do
            if milestone[1] <= saved then break end
            local matched = {}
            for index = 2, #milestone do
                local group = milestone[index]
                local required = type(group) == 'table' and math.max(1, tonumber(group.count) or 1) or 1
                if self:requirementMet(group) then
                    local label = type(group) == 'table' and tostring(group[1] or '') or tostring(group)
                    if required > 1 then label = string.format('%s x%d', label, required) end
                    matched[#matched + 1] = label
                end
            end
            if #matched == #milestone - 1 then return milestone[1], table.concat(matched, ', ') end
        end
        return saved
    end

    function self:enqueue(class)
        local profile = settings()
        if not self:routeEnabled(class) then return false end
        for _, entry in ipairs(profile.ratQuestEpicQueue) do
            if entry == class then return false end
        end
        table.insert(profile.ratQuestEpicQueue, class)
        return true
    end

    function self:selectQueueHead()
        local profile = settings()
        local class = profile.ratQuestEpicQueue[1]
        local route = routes[class]
        if not self:routeEnabled(class) then return false end
        local count = self:rewardCount(route)
        if count == nil then return false end
        profile.ratQuestEpicRoute = class
        profile.ratQuestEpicRewardBaseline = count
        return true
    end

    function self:spawnPresent(npcName)
        if type(npcName) == 'table' then
            for _, candidate in ipairs(npcName) do
                if self:spawnPresent(candidate) then return true, candidate end
            end
            return false
        end
        if type(npcName) ~= 'string' or npcName == '' then return false end
        local count = tonumber(read(function() return mq.TLO.SpawnCount('npc =' .. npcName)() end)) or 0
        return count > 0, npcName
    end

    function self:findLiveNpc(npcField, location, radius)
        local list = type(npcField) == 'table' and npcField or {npcField}
        for _, name in ipairs(list) do
            if type(name) == 'string' and name ~= '' then
                local query = 'npc =' .. name
                local spawn
                if location and radius then
                    local count = tonumber(read(function() return mq.TLO.SpawnCount(query)() end)) or 0
                    for index = 1, count do
                        local candidate = read(function() return mq.TLO.NearestSpawn(string.format('%d,%s', index, query)) end)
                        local x = tonumber(read(function() return candidate.X() end))
                        local y = tonumber(read(function() return candidate.Y() end))
                        if x and y and (x - location.x)^2 + (y - location.y)^2 <= radius^2 then
                            spawn = candidate
                            break
                        end
                    end
                else
                    spawn = read(function() return mq.TLO.Spawn(query) end)
                end
                local id = spawn and (tonumber(read(function() return spawn.ID() end)) or 0) or 0
                local clean = spawn and read(function() return spawn.CleanName() end)
                if id > 0 and key(clean) == key(name) then
                    return {
                        id = id,
                        name = name,
                        cleanName = clean,
                        distance = tonumber(read(function() return spawn.Distance3D() end)) or math.huge,
                        los = read(function() return spawn.LineOfSight() end) == true,
                        moving = read(function() return spawn.Moving() end) == true,
                        x = tonumber(read(function() return spawn.X() end)),
                        y = tonumber(read(function() return spawn.Y() end)),
                        z = tonumber(read(function() return spawn.Z() end)),
                    }
                end
            end
        end
        return nil
    end

    local function actionKey(spec)
        if not spec then return '' end
        local parts = {}
        for _, field in ipairs({spec.npc or spec.container or '', spec.items or {}, spec.platinum or 0}) do
            if type(field) == 'table' then
                local function flatten(values)
                    for _, value in ipairs(values) do
                        if type(value) == 'table' then flatten(value)
                        else parts[#parts + 1] = tostring(value) end
                    end
                end
                flatten(field)
            else
                parts[#parts + 1] = tostring(field)
            end
        end
        if spec.checkpoint then parts[#parts + 1] = tostring(spec.checkpoint) end
        return table.concat(parts, '|')
    end

    function self:history(class)
        local profile = settings()
        profile.ratQuestEpicJournal = profile.ratQuestEpicJournal or {}
        class = class or profile.ratQuestEpicRoute
        profile.ratQuestEpicJournal[class] = profile.ratQuestEpicJournal[class] or {}
        return profile.ratQuestEpicJournal[class]
    end

    function self:recordAction(kind, label, status, spec)
        local _, route, index = self:step()
        if not route then return end
        local history = self:history()
        local row = {kind = kind, label = label, status = status, step = index, key = actionKey(spec)}
        if kind == 'turnin' and spec then
            row.items = {}
            for _, req in ipairs(spec.items or {}) do
                local names = type(req) == 'table' and req[1] or req
                for _, name in ipairs(type(names) == 'table' and names or {names}) do
                    row.items[key(stripVariantSuffix(name))] = true
                end
            end
        end
        history[#history + 1] = row
        if #history > 60 then table.remove(history, 1) end
        return row
    end

    function self:removeReceipt(receipt)
        local history = self:history()
        for index, row in ipairs(history) do
            if row == receipt then table.remove(history, index); return end
        end
    end

    function self:unresolved(kind, spec)
        local _, _, index = self:step()
        local key = actionKey(spec)
        for _, row in ipairs(self:history()) do
            if (row.step == index or row.legacyStep) and row.kind == kind and row.key == key
                and (row.status == 'pending' or row.status == 'submitted') then return row end
        end
    end

    function self:pulse()
        local step, route, index = self:step()
        if not route then return end
        local profile = settings()
        local class = profile.ratQuestEpicRoute
        if profile.ratQuestEpicRewardBaseline >= 0 then
            local count = self:rewardCount(route)
            if count and count > profile.ratQuestEpicRewardBaseline then
                profile.ratQuestEpicSteps[class] = #route.steps + 1
                if profile.ratQuestEpicQueue[1] == class then
                    table.remove(profile.ratQuestEpicQueue, 1)
                end
                profile.ratQuestEpicRewardBaseline = -1
                local nextClass = profile.ratQuestEpicQueue[1]
                if nextClass and self:selectQueueHead() then return 'advanced' end
                return 'finished'
            end
        end
        for _, skip in ipairs(route.skipWithItems or {}) do
            if index >= skip.first and index < skip.next then
                local ok = false
                if skip.items then
                    ok = true
                    for _, req in ipairs(skip.items) do
                        if not self:requirementMet(type(req) == 'table' and req or {req}) then
                            ok = false
                            break
                        end
                    end
                elseif skip.item then
                    ok = (self:itemCount(skip.item) or 0) > 0
                end
                if ok then
                    profile.ratQuestEpicSteps[class] = skip.next
                    return 'step'
                end
            end
        end
        if step and step[4] and (index < #route.steps or profile.ratQuestEpicRewardBaseline < 0)
            and self:inventoryComplete(step, mq.gettime()) and self:exchangeComplete(step) then
            profile.ratQuestEpicSteps[class] = index + 1
            return 'step'
        end
        if step and step.advanceWhenPresent and self:inZone(step[1]) and self:spawnPresent(step.advanceWhenPresent) then
            profile.ratQuestEpicSteps[class] = index + 1
            return 'step'
        end
        if step and step.advanceWhenMissing and self:inZone(step[1]) then
            local allGone = true
            for _, itemName in ipairs(step.advanceWhenMissing) do
                if self:itemCount(itemName, true) ~= 0 then
                    allGone = false
                    break
                end
            end
            local receipt
            for _, row in ipairs(self:history()) do
                if row.step == index and row.kind == 'turnin' and (row.status == 'submitted' or row.status == 'consumed') and row.items then
                    for _, itemName in ipairs(step.advanceWhenMissing) do
                        if row.items[key(stripVariantSuffix(itemName))] then receipt = row; break end
                    end
                end
            end
            if allGone and receipt then
                receipt.status = 'consumed'
                profile.ratQuestEpicSteps[class] = index + 1
                return 'step'
            end
        end
        if step and (step.dialogue or step.preDialogue) then self:tryDialogue(step) end
    end

    function self:stepDialogue(step)
        local pre = step.preDialogue
        if pre and not self:spawnPresent(pre.skipIfPresent) then
            local receipt = pre.afterTurnin and self:unresolved('turnin', step.turnin)
            if not pre.afterTurnin or (receipt and receipt.status == 'submitted') then return pre end
            return nil
        end
        return step.dialogue
    end

    function self:exchangeComplete(step)
        if not step.advanceAfterTurnin then return true end
        local receipt = self:unresolved('turnin', step.turnin)
        local count = tonumber(read(function() return mq.TLO.SpawnCount('npc =' .. step.advanceAfterTurnin)() end))
        return receipt and receipt.status == 'submitted' and count == 0
    end

    function self:tryDialogue(step)
        local dialogue = self:stepDialogue(step)
        if not dialogue then return false end
        local zone = read(function() return mq.TLO.Zone.Name() end)
        if key(zone) ~= key(step[1]) and not self:inZone(step[1]) then return false end
        if dialogue.skipIfPresent and self:spawnPresent(dialogue.skipIfPresent) then return false end
        if dialogue.skipIfHave and (self:itemCount(dialogue.skipIfHave) or 0) > 0 then return false end
        local npc = self:findLiveNpc(dialogue.npc, dialogue.loc, dialogue.npcRadius)
        if not npc or npc.distance > 25 or not npc.los or (dialogue.whenStationary and npc.moving) then return false end
        local now = mq.gettime()
        if self.dialogueId == npc.id and now < (self.dialogueRetryAt or 0) then return false end
        if tonumber(read(function() return mq.TLO.Target.ID() end)) ~= npc.id then
            mq.cmdf('/target id %d', npc.id)
            return true
        end
        local phrases = dialogue.phrases or (dialogue.phrase and {dialogue.phrase}) or {}
        if dialogue.hail then
            mq.cmd('/keypress HAIL')
        end
        if #phrases > 0 then
            local seqIndex = 1
            if #phrases > 1 and self.dialogueSeqId == npc.id then
                seqIndex = ((self.dialogueSeqStep or 0) % #phrases) + 1
            end
            self.dialogueSeqId = npc.id
            self.dialogueSeqStep = seqIndex
            local phrase = phrases[seqIndex]
            if phrase == 'HAIL' or phrase == '/hail' then
                mq.cmd('/keypress HAIL')
            elseif phrase and phrase ~= '' then
                mq.cmd('/say ' .. phrase)
            end
            self.dialogueId = npc.id
            self.dialogueRetryAt = now + (seqIndex < #phrases and 2000 or (tonumber(dialogue.cooldownMs) or 10000))
        else
            self.dialogueId, self.dialogueRetryAt = npc.id, now + (tonumber(dialogue.cooldownMs) or 10000)
        end
        return true
    end

    function self:inventoryComplete(step, now)
        if self.checkedStep == step and now < (self.checkedUntil or 0) then return self.complete end
        self.checkedStep, self.checkedUntil, self.complete = step, now + 1000, false
        for _, aliases in ipairs(step[4]) do
            if not self:requirementMet(aliases) then return false end
        end
        self.complete = true
        return true
    end

    function self:inZone(name)
        local zone = key(read(function() return mq.TLO.Zone.Name() end))
        local short = tostring(read(function() return mq.TLO.Zone.ShortName() end) or ''):lower()
        local alias = zoneAliases[name]
        local location = waypoints[name]
        if zone == key(name) or zone == key('The ' .. name) then return true end
        if alias and short == alias then return true end
        local alternates = alternateShortNames[name]
        if alternates then
            for _, alt in ipairs(alternates) do
                if short == alt then return true end
            end
        end
        for index = 2, #(location or {}) do
            if zone == key(location[index]) then return true end
        end
        return false
    end

    function self:destination(class)
        local step = self:step(class)
        if not step or self:inZone(step[1]) then return end
        local location = waypoints[step[1]]
        if not location then return end
        local names = {}
        for index = 2, #location do names[#names + 1] = location[index] end
        local destination = {continent = location[1], names = names, arrived = function() return self:inZone(step[1]) end}
        -- The map graph is only needed when planning travel to another zone.
        local network = travelNetwork
        if type(network) == 'function' then network = network() end
        local goal = network and (zoneAliases[step[1]] or network.lookup(step[1]))
        if goal then
            local hops = network.planner.hopsTo(network.exits, goal, {}, network.enabled)
            destination.rank = function(label)
                local raw = type(label) == 'string' and label:gsub('%s*%[Current Zone%]$', '') or ''
                for _, candidate in ipairs(names) do
                    if key(candidate) == key(raw) then return goal, 0 end
                end
                local short = network.lookup(label)
                return short, hops[short]
            end
            destination.walkPath = function()
                local short = read(function() return mq.TLO.Zone.ShortName() end)
                if not short then return end
                return network.planner.path(network.exits, short, goal, {}, network.enabled)
            end
            destination.route = function()
                local path = destination.walkPath()
                return path and path[1]
            end
        end
        return destination
    end

    function self:hold()
        local step, route, stepIndex = self:step()
        if not route then
            if settings().ratQuestEpicEnabled and settings().ratQuestEpicRoute ~= '' then return 'Selected Epic Farm module is unavailable.' end
            return
        end
        if not step then return route.title .. ' checklist complete.' end
        if not step[3] then return 'Epic Farm is waiting for a quest interaction in ' .. step[1] .. '.' end
        if not self:inZone(step[1]) then return 'Epic Farm is waiting for ' .. step[1] .. '.' end
        if step[4] and (stepIndex < #route.steps or settings().ratQuestEpicRewardBaseline < 0)
            and self:inventoryComplete(step, mq.gettime()) then
            return 'Epic drops collected. Waiting to advance.'
        end
        if step[5] and self:spawnPresent(step[5]) then
            return 'Quest NPC is up. Complete the dialogue before farming again.'
        end
    end

    function self:isProtectedTarget(name)
        local step = self:step()
        if not step or not step.protectUntilTurnin or not step.turnin or key(name) ~= key(step.turnin.npc) then
            return false
        end
        local receipt = self:unresolved('turnin', step.turnin)
        return not (receipt and receipt.status == 'submitted' and self:itemCount(step.protectUntilTurnin, true) == 0)
    end

    function self:isPrimaryTarget(name)
        local step, route = self:step()
        if not route or not step or not step[3] then return false end
        local candidate = key(name)
        if candidate == '' or self:isProtectedTarget(name) then return false end
        for _, target in ipairs(step[3]) do
            if key(target) == candidate then return true end
        end
        return false
    end

    function self:primaryTargetSpawned(step)
        step = step or self:step()
        if not step or not step[3] then return false end
        for _, target in ipairs(step[3]) do
            if self:spawnPresent(target) then return true end
        end
        return false
    end

    function self:allows(name)
        local step, route = self:step()
        if not route then
            local profile = settings()
            return not profile.ratQuestEpicEnabled or profile.ratQuestEpicRoute == ''
        end
        if self:hold() or self:isProtectedTarget(name) then return false end
        local candidate = key(name)
        for _, target in ipairs(step[3]) do
            if key(target) == candidate then return true end
        end
        if step.placeholders and not self:primaryTargetSpawned(step) then
            for _, ph in ipairs(step.placeholders) do
                if ph == '*' or key(ph) == candidate then return true end
            end
        end
        return false
    end

    function self:matchesNeededLoot(itemName, itemId)
        local step, route = self:step()
        if not route then return false end
        local clean = stripVariantSuffix(itemName)
        local candidate = key(clean)
        if candidate == '' then return false end
        itemId = tonumber(itemId)
        if route.rewardId and itemId then
            for _, offset in ipairs({0, 1000000, 2000000, 3000000}) do
                if itemId == route.rewardId + offset then return true end
            end
        elseif not route.rewardId then
            if key(route.reward) == candidate then return true end
            for _, alias in ipairs(route.rewardAliases or {}) do
                if key(alias) == candidate then return true end
            end
        end
        if step and step[4] then
            for _, aliases in ipairs(step[4]) do
                if not self:requirementMet(aliases) then
                    if type(aliases) == 'table' and aliases.id and itemId then
                        for _, offset in ipairs({0, 1000000, 2000000, 3000000}) do
                            if itemId == aliases.id + offset then return true end
                        end
                    end
                    local list = type(aliases) == 'table' and aliases or {aliases}
                    for _, expected in ipairs(list) do
                        if key(stripVariantSuffix(expected)) == candidate then return true end
                    end
                end
            end
        end
        if step and step.extraLoot then
            for _, extra in ipairs(step.extraLoot) do
                if key(stripVariantSuffix(extra)) == candidate and (self:itemCount(extra) or 0) == 0 then
                    return true
                end
            end
        end
        return false
    end

    local function turninReady(turnin)
        if not turnin then return false end
        if turnin.skipIfPresent and self:spawnPresent(turnin.skipIfPresent) then return false end
        if turnin.skipIfHave and self:requirementMet(type(turnin.skipIfHave) == 'table' and turnin.skipIfHave or {turnin.skipIfHave}) then
            return false
        end
        if turnin.nightOnly then
            local hour = tonumber(read(function() return mq.TLO.GameTime.Hour() end))
            if not isNightHour(hour) then return false, 'Waiting for nightfall (8 PM - 6 AM) in ' .. tostring(read(function() return mq.TLO.Zone.Name() end) or 'zone') .. '.' end
        end
        for _, req in ipairs(turnin.items or {}) do
            local itemSpec = type(req) == 'table' and req[1] or req
            local qty = type(req) == 'table' and (tonumber(req[2]) or 1) or 1
            local aliases = type(itemSpec) == 'table' and itemSpec or {itemSpec}
            if self:aliasGroupCount(aliases) < qty then
                return false, string.format('Need %d × %s for %s.', qty, table.concat(aliases, ' / '),
                    type(turnin.npc) == 'table' and turnin.npc[1] or turnin.npc)
            end
        end
        local needPlat = tonumber(turnin.platinum) or 0
        if needPlat > 0 then
            local havePlat = tonumber(read(function() return mq.TLO.Me.Platinum() end))
            if havePlat ~= nil and havePlat < needPlat then
                return false, string.format('Need %d platinum on character (have %d).', needPlat, havePlat)
            end
        end
        return true
    end

    function self:pendingAction()
        local step, route, stepIndex = self:step()
        if not route or not step or not self:inZone(step[1]) then return nil end
        if step[4] and (stepIndex < #route.steps or settings().ratQuestEpicRewardBaseline < 0)
            and self:inventoryComplete(step, mq.gettime()) and self:exchangeComplete(step) then return nil end

        if step.manual then return nil, step.manual end
        if step.forage then return {kind = 'forage', forage = step.forage, stepIndex = stepIndex, zone = step[1]} end

        -- 1. Container combine when all components and container are present.
        if step.combine then
            local combines = step.combine[1] and step.combine or {step.combine}
            for _, combine in ipairs(combines) do
                local skip = combine.skipIfHave and self:requirementMet(type(combine.skipIfHave) == 'table' and combine.skipIfHave or {combine.skipIfHave})
                if not skip then
                    local haveContainer = self:aliasGroupCount(type(combine.container) == 'table' and combine.container or {combine.container}) > 0
                    local haveAll = haveContainer
                    if haveAll then
                        local needed = {}
                        for _, itemSpec in ipairs(combine.items or {}) do
                            local aliases = type(itemSpec) == 'table' and itemSpec or {itemSpec}
                            local keyName = aliases.id and tostring(aliases.id) or table.concat(aliases, '|'):lower()
                            needed[keyName] = (needed[keyName] or 0) + 1
                            if self:aliasGroupCount(aliases) < needed[keyName] then
                                haveAll = false
                                break
                            end
                        end
                    end
                    if haveAll then
                        if self:unresolved('combine', combine) then return nil, 'Previous combine outcome needs review.' end
                        return {kind = 'combine', combine = combine, stepIndex = stepIndex, zone = step[1]}
                    end
                end
            end
        end

        -- 2. Merchant purchase if required vendor items are missing.
        if step.buy and not (step.buy.beforeTurnins and self:unresolved('turnin', step.turnins[1])) then
            local missing = {}
            for _, entry in ipairs(step.buy.items or {}) do
                local itemName = type(entry) == 'table' and entry[1] or entry
                local qty = type(entry) == 'table' and (tonumber(entry[2]) or 1) or 1
                local have = self:itemCount(itemName) or 0
                if have < qty then
                    missing[#missing + 1] = {name = itemName, count = qty - have}
                end
            end
            if #missing > 0 then
                return {kind = 'buy', buy = step.buy, missing = missing, stepIndex = stepIndex, zone = step[1]}
            end
        end

        -- 3. Ground spawn pickup.
        if step.ground then
            local needGround = true
            if step.ground.skipIfHave and self:requirementMet(type(step.ground.skipIfHave) == 'table' and step.ground.skipIfHave or {step.ground.skipIfHave}) then
                needGround = false
            end
            if needGround then
                return {kind = 'ground', ground = step.ground, stepIndex = stepIndex, zone = step[1]}
            end
        end

        -- 4. Rogue pickpocket step.
        if step.pickpocket then
            return {kind = 'pickpocket', pickpocket = step.pickpocket, stepIndex = stepIndex, zone = step[1]}
        end

        -- 5. NPC item/coin turn-in(s) (yields to a spawn-triggering dialogue first if the turn-in NPC is not yet spawned).
        local dialogue = self:stepDialogue(step)
        local dialogueActive = false
        if dialogue then
            local skipped = (dialogue.skipIfPresent and self:spawnPresent(dialogue.skipIfPresent))
                or (dialogue.skipIfHave and (self:itemCount(dialogue.skipIfHave) or 0) > 0)
            dialogueActive = not skipped
        end
        local turnins = step.turnins or (step.turnin and {step.turnin})
        if turnins then
            if dialogueActive and dialogue.skipIfPresent then
                local anyTurninSpawned = false
                for _, turnin in ipairs(turnins) do
                    if self:findLiveNpc(turnin.npc, turnin.loc, turnin.npcRadius) then
                        anyTurninSpawned = true
                        break
                    end
                end
                if not anyTurninSpawned then
                    local npc = self:findLiveNpc(dialogue.npc, dialogue.loc, dialogue.npcRadius)
                    if npc then
                        return {kind = 'dialogue', dialogue = dialogue, npc = npc, stepIndex = stepIndex, zone = step[1]}
                    elseif dialogue.loc then
                        return {kind = 'camp', point = dialogue.loc, label = 'Searching for ' .. tostring(type(dialogue.npc) == 'table' and dialogue.npc[1] or dialogue.npc), stepIndex = stepIndex, zone = step[1]}
                    end
                end
            end
            local waitMessage
            for _, turnin in ipairs(turnins) do
                local ready, notice = turninReady(turnin)
                if step.orderedTurnins then
                    local receipt = self:unresolved('turnin', turnin)
                    if not receipt then
                        if ready then return {kind = 'turnin', turnin = turnin, stepIndex = stepIndex, zone = step[1]} end
                        return nil, notice or ('Missing required hand-in for ' .. turnin.npc .. '.')
                    elseif receipt.status ~= 'submitted' or (ready and turnin.items and not turnin.acceptReceipt) then
                        return nil, 'Previous hand-in outcome needs review.'
                    end
                elseif ready and not turnin.reusable and self:unresolved('turnin', turnin) then
                    waitMessage = 'Previous hand-in outcome needs review.'
                elseif ready then
                    return {kind = 'turnin', turnin = turnin, stepIndex = stepIndex, zone = step[1]}
                elseif notice and not waitMessage then
                    waitMessage = notice
                end
            end
            if waitMessage then return nil, waitMessage end
        end

        -- 6. Approach & run quest dialogue when the dialogue NPC is out of range or needs interaction.
        if dialogueActive then
            local npc = self:findLiveNpc(dialogue.npc, dialogue.loc, dialogue.npcRadius)
            if npc and (npc.distance > 20 or not npc.los) then
                return {kind = 'dialogue', dialogue = dialogue, npc = npc, stepIndex = stepIndex, zone = step[1]}
            elseif not npc and dialogue.loc then
                return {kind = 'camp', point = dialogue.loc, label = 'Searching for ' .. tostring(type(dialogue.npc) == 'table' and dialogue.npc[1] or dialogue.npc), stepIndex = stepIndex, zone = step[1]}
            end
        end

        -- 7. Camp / patrol positioning for kill steps when not yet at camp and no primary target is adjacent.
        if step[3] and not self:hold() then
            local primaryNpc = self:findLiveNpc(step[3])
            if not primaryNpc then
                if step.patrol and #step.patrol > 0 then
                    if self.patrolStepRef ~= step then
                        self.patrolStepRef = step
                        self.patrolIndex = 1
                    end
                    local point = step.patrol[self.patrolIndex] or step.patrol[1]
                    return {kind = 'patrol', point = point, patrol = step.patrol, stepIndex = stepIndex, zone = step[1]}
                elseif step.camp then
                    return {kind = 'camp', point = step.camp, stepIndex = stepIndex, zone = step[1]}
                end
            end
        end

        return nil
    end

    function self:advancePatrol(step)
        if not step or not step.patrol or #step.patrol == 0 then return end
        self.patrolStepRef = step
        self.patrolIndex = ((self.patrolIndex or 1) % #step.patrol) + 1
    end

    return self
end

return Farm
