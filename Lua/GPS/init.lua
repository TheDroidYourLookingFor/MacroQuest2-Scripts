local mq = require('mq')
local ImGui = require('ImGui')

GPS_VERSION = '1.0.0'

local function loadModule(file)
    local chunk = assert(loadfile(mq.luaDir .. '/GPS/' .. file .. '.lua'))
    return chunk()
end

local planner = loadModule('route')
local data = loadModule('zones')
local updaterChunk = loadfile(mq.luaDir .. '/GPS/update.lua')
local updater = updaterChunk and updaterChunk()
local names, exits = planner.index(data, mq.luaDir .. '/../resources/ZoneGuide.yaml')
local running, query, selected, trip, request = true, '', nil, nil, nil
local pauseRequested = false
local echoName = 'Echo of the Past'
local bazaarMap = {label = 'Magic Map'}
local bazaarNpcNames = {'Lady Lachesis', 'A Mischievous Halfling', 'The Polymorphist', 'Purveyor of Glamour', 'Magus Alaria'}
local localNpcZone, localNpcScanAt, localNpcs = nil, 0, {}
local localWaypoint
local routeWindowOpen = false
local routeNotes = {memory = {}}
local status = 'Choose a destination.'
local preferMap = false
local shortestWalk = false
local settingsOpen = false
local settingsNotice
local zoneExpansion, enabledExpansions = {}, {}
local settingsPath = mq.configDir and (mq.configDir .. '/RatQuestGPS-expansions.txt')
for _, row in ipairs(data.zones) do zoneExpansion[row[1]] = row[3] end
for index, label in ipairs(data.expansions) do enabledExpansions[index] = label ~= 'Planes of Power' end
if settingsPath then
    local file = io.open(settingsPath, 'r')
    if file then
        local saved = {}
        for line in file:lines() do
            local label, enabled = line:match('^(.-)=(%d)$')
            if label then saved[label] = enabled == '1' end
        end
        file:close()
        for index, label in ipairs(data.expansions) do
            if saved[label] ~= nil then enabledExpansions[index] = saved[label] end
        end
        if saved.PreferMagicMap ~= nil then preferMap = saved.PreferMagicMap end
        if saved.ShortestWalk ~= nil then shortestWalk = saved.ShortestWalk end
    end
end

local function zoneEnabled(short)
    return enabledExpansions[zoneExpansion[short]] ~= false
end

local function saveSettings()
    if not settingsPath then return end
    local file, err = io.open(settingsPath, 'w')
    if not file then settingsNotice = 'Could not save expansions: ' .. tostring(err); return end
    local lines = {}
    for index, label in ipairs(data.expansions) do
        lines[index] = label .. '=' .. (enabledExpansions[index] and '1' or '0')
    end
    lines[#lines + 1] = 'PreferMagicMap=' .. (preferMap and '1' or '0')
    lines[#lines + 1] = 'ShortestWalk=' .. (shortestWalk and '1' or '0')
    local wrote = file:write(table.concat(lines, '\n') .. '\n')
    local closed = file:close()
    settingsNotice = not (wrote and closed) and 'Could not save GPS settings.' or nil
end
local history = {}

local MAX_RECENT = 5
local placesPath = mq.configDir and (mq.configDir .. '/RatQuestGPS-places.txt')
local favorites, recents = {}, {}
if placesPath then
    local file = io.open(placesPath, 'r')
    if file then
        for line in file:lines() do
            local kind, short = line:match('^(%a+)=([%w_]+)%s*$')
            if short and names[short] then
                if kind == 'favorite' then favorites[#favorites + 1] = short
                elseif kind == 'recent' and #recents < MAX_RECENT then recents[#recents + 1] = short end
            end
        end
        file:close()
    end
end

local function savePlaces()
    if not placesPath then return end
    local file = io.open(placesPath, 'w')
    if not file then return end
    for _, short in ipairs(favorites) do file:write('favorite=' .. short .. '\n') end
    for _, short in ipairs(recents) do file:write('recent=' .. short .. '\n') end
    file:close()
end

local function indexOf(list, value)
    for index, entry in ipairs(list) do
        if entry == value then return index end
    end
end

local function toggleFavorite(short)
    local index = indexOf(favorites, short)
    if index then table.remove(favorites, index) else favorites[#favorites + 1] = short end
    savePlaces()
end

local function addRecent(short)
    local index = indexOf(recents, short)
    if index then table.remove(recents, index) end
    table.insert(recents, 1, short)
    recents[MAX_RECENT + 1] = nil
    savePlaces()
end

local function read(fn)
    local ok, value = pcall(fn)
    if ok then return value end
    return nil
end

local function zone()
    if mq.TLO.Me.Zoning() then return end
    local short = read(function() return mq.TLO.Zone.ShortName() end)
    if type(short) == 'string' and short ~= '' and short ~= 'NULL' then return short:lower() end
end

local function localZoneKey(current)
    if not current then return end
    local instance = tonumber(read(function() return mq.TLO.Me.Instance() end)) or 0
    return current .. ':' .. instance
end

local function localNpcSpawn(target)
    local spawn = mq.TLO.Spawn('id ' .. target.id)
    if tonumber(read(function() return spawn.ID() end)) == target.id
        and read(function() return spawn.Type() end) == 'NPC'
        and tostring(read(function() return spawn.CleanName() end)):lower() == target.label:lower() then return spawn end
end

local function waypointGround(query)
    return read(function()
        local item = mq.TLO.Ground.Search(tostring(query))
        local label = tostring(item.DisplayName() or ''):lower():gsub('^the%s+', ''):gsub('[^%w]', '')
        if label == 'waypoint' or label == 'waystone' or label == 'awaystone' then return item end
    end)
end

local function playerPosition()
    local me = mq.TLO.Me
    return tonumber(read(function() return me.X() end)),
        tonumber(read(function() return me.Y() end)),
        tonumber(read(function() return me.Z() end))
end

local function waypointMarker()
    local text = read(function() return mq.TLO.WaystonePoint() end)
    if type(text) ~= 'string' then return end
    local x, y, z = text:match('^%s*(%S+)%s+(%S+)%s+(%S+)%s*$')
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not x or not y or not z then return end
    return {
        X = function() return x end,
        Y = function() return y end,
        Z = function() return z end,
        Distance3D = function()
            local px, py, pz = playerPosition()
            if px and py and pz then
                return math.sqrt((x - px)^2 + (y - py)^2 + (z - pz)^2)
            end
        end,
    }
end

local function localTargetSpawn(target)
    if not target.ground then return localNpcSpawn(target) end
    if target.id == 'map' then
        if localWaypoint and localWaypoint.id == target.id and localWaypoint.zone == target.zone then
            return localWaypoint.marker
        end
        return
    end
    local item = waypointGround(target.id)
    if item and tonumber(read(function() return item.ID() end)) == target.id then return item end
end

local function scanLocalNpcs(current)
    local key = localZoneKey(current)
    local now = mq.gettime()
    if key == localNpcZone and now < localNpcScanAt then return end
    localNpcZone, localNpcScanAt, localNpcs = key, now + 1000, {}
    localWaypoint = nil
    local seen = {}
    local function scanName(label)
        local query = 'npc =' .. label
        local count = tonumber(read(function() return mq.TLO.SpawnCount(query)() end)) or 0
        for index = 1, count do
            local spawn = mq.TLO.NearestSpawn(string.format('%d,%s', index, query))
            local id = tonumber(read(function() return spawn.ID() end)) or 0
            if id > 0 and not seen[id] and tostring(read(function() return spawn.CleanName() end)):lower() == label:lower() then
                localNpcs[#localNpcs + 1] = {id = id, zone = key, label = label}
                seen[id] = true
            end
        end
    end
    if key then
        local item = waypointGround('Waypoint') or waypointGround('Waystone')
        local id = item and tonumber(read(function() return item.ID() end))
        if id and id >= 0 then
            localWaypoint = {id = id, zone = key, label = 'Waypoint', ground = true}
        else
            local marker = waypointMarker()
            if marker then
                localWaypoint = {id = 'map', zone = key, label = 'Waypoint', ground = true, marker = marker}
            end
        end
        scanName(echoName)
        if current == 'bazaar' then
            for _, label in ipairs(bazaarNpcNames) do scanName(label) end
        end
    end
    if selected == bazaarMap then
        if current ~= 'bazaar' then selected = nil end
    elseif type(selected) == 'table' and selected.ground then
        if not localWaypoint or selected.zone ~= key or selected.id ~= localWaypoint.id then selected = nil end
    elseif type(selected) == 'table' and (selected.zone ~= key or not seen[selected.id]) then
        selected = nil
    end
end

local function name(short)
    return names[short] or short or 'Loading zone'
end

local function normalize(value)
    return tostring(value or ''):lower():gsub('^the%s+', ''):gsub('[^%w]', '')
end

-- Accepts a short name, a full name, or a unique part of a full name.
function routeNotes.load()
    local server = normalize(read(function() return mq.TLO.EverQuest.Server() end))
    if server == '' then return end
    if routeNotes.server == server then return end
    routeNotes.server, routeNotes.memory = server, {}
    routeNotes.resume, routeNotes.readiness = nil, nil
    routeNotes.file = mq.configDir and (mq.configDir .. '/RatQuestGPS-crossings-' .. server .. '.txt')
    routeNotes.resumeFile = mq.configDir and (mq.configDir .. '/RatQuestGPS-destination-' .. server .. '.txt')
    local resumeFile = routeNotes.resumeFile and io.open(routeNotes.resumeFile, 'r')
    if resumeFile then
        local goal, overland, walk, map = (resumeFile:read('*l') or ''):match('^([%w_]+) ([01]) ([01]) ([01])$')
        if goal and names[goal] then routeNotes.resume = {goal = goal, stayOverland = overland == '1',
            shortestWalk = walk == '1', preferMap = map == '1'} end
        resumeFile:close()
    end
    local file = routeNotes.file and io.open(routeNotes.file, 'r')
    if file then
        for line in file:lines() do
            local key, success, at = line:match('^(%S+) ([01]) (%d+)$')
            if key then routeNotes.memory[key] = {success = success == '1', at = tonumber(at)} end
        end
        file:close()
    end
end

function routeNotes.saveDestination(route)
    routeNotes.load()
    if route then
        routeNotes.resume = {goal = route.goal, stayOverland = route.stayOverland,
            shortestWalk = route.shortestWalk, preferMap = route.preferMap}
    else
        routeNotes.resume = nil
    end
    if not routeNotes.resumeFile then return end
    local file = io.open(routeNotes.resumeFile, 'w')
    if not file then return end
    if route then
        file:write(route.goal, ' ', route.stayOverland and '1' or '0', ' ',
            route.shortestWalk and '1' or '0', ' ', route.preferMap and '1' or '0', '\n')
    end
    file:close()
end

function routeNotes.save()
    if not routeNotes.file then return end
    local entries = {}
    for key, row in pairs(routeNotes.memory) do entries[#entries + 1] = {key = key, row = row} end
    table.sort(entries, function(a, b) return a.row.at > b.row.at end)
    local file = io.open(routeNotes.file, 'w')
    if not file then return end
    for index, entry in ipairs(entries) do
        if index <= 128 and os.time() - entry.row.at <= 30 * 86400 then
            file:write(entry.key, ' ', entry.row.success and '1' or '0', ' ', tostring(entry.row.at), '\n')
        else
            routeNotes.memory[entry.key] = nil
        end
    end
    file:close()
end

function routeNotes.key(edge)
    return string.format('%s>%s@%.2f,%.2f,%.2f/%s', edge[1], edge[2], edge[3], edge[4], edge[5],
        tostring(edge.door or edge.switchId or edge.switch or 'walk'))
end

function routeNotes.orderedExits()
    routeNotes.load()
    if not next(routeNotes.memory) then return exits end
    local ordered, preferred = {}, {}
    for origin, edges in pairs(exits) do
        local ranks, changed = {}, false
        for index, edge in ipairs(edges) do
            local known = routeNotes.memory[routeNotes.key(edge)]
            local rank = 0
            if known and os.time() - known.at <= (known.success and 30 or 7) * 86400 then
                rank = known.success and -1 or 1
                if known.success then preferred[edge] = true end
                changed = true
            end
            ranks[index] = {edge = edge, rank = rank, index = index}
        end
        if changed then
            table.sort(ranks, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                return a.index < b.index
            end)
            ordered[origin] = {}
            for _, item in ipairs(ranks) do ordered[origin][#ordered[origin] + 1] = item.edge end
        else
            ordered[origin] = edges
        end
    end
    return ordered, preferred
end

function routeNotes.result(edge, success, result, navResult)
    if not edge then return end
    routeNotes.load()
    routeNotes.memory[routeNotes.key(edge)] = {success = success, at = os.time()}
    routeNotes.save()
    local x, y, z = playerPosition()
    local position = x and y and z and string.format('%.2f, %.2f, %.2f', x, y, z) or 'unavailable'
    routeNotes.report = table.concat({
        'GPS crossing report — ' .. os.date('%Y-%m-%d %H:%M:%S'),
        'Server: ' .. (routeNotes.server or 'unknown'),
        'Origin: ' .. name(edge[1]) .. ' (' .. edge[1] .. ')',
        'Destination: ' .. name(edge[2]) .. ' (' .. edge[2] .. ')',
        'Player XYZ at result: ' .. position,
        'Exit XYZ / interaction: ' .. routeNotes.key(edge),
        'MQ2Nav: ' .. tostring(navResult or 'No path result recorded.'),
        'Result: ' .. tostring(result),
    }, '\n')
end

function routeNotes.path(current, goal, blocked, useShortest)
    local graph, preferred = routeNotes.orderedExits()
    if useShortest == nil then useShortest = shortestWalk end
    if not useShortest then return planner.path(graph, current, goal, blocked, zoneEnabled, preferred) end
    local x, y, z = playerPosition()
    return planner.shortest(graph, current, goal, blocked, zoneEnabled, x and y and z and {x, y, z}, preferred)
end

local function resolveZone(text)
    if names[text] then return text end
    local wanted = normalize(text)
    if wanted == '' then return end
    local exact, partial = {}, {}
    for _, entry in ipairs(data.zones) do
        local full = normalize(entry[2])
        if full == wanted then exact[#exact + 1] = entry[1]
        elseif #wanted >= 3 and full:find(wanted, 1, true) then partial[#partial + 1] = entry[1] end
    end
    local matches = #exact > 0 and exact or partial
    local unlocked = {}
    for _, short in ipairs(matches) do
        if zoneEnabled(short) then unlocked[#unlocked + 1] = short end
    end
    if #unlocked > 0 then matches = unlocked end
    if #matches == 1 then return matches[1] end
    if #matches > 1 then
        local listed = {}
        for index = 1, math.min(#matches, 6) do
            listed[index] = name(matches[index]) .. ' (' .. matches[index] .. ')'
        end
        return nil, 'Several zones match: ' .. table.concat(listed, ', ') .. (#matches > 6 and ', ...' or '.')
    end
end

local function busy()
    return read(function() return mq.TLO.Navigation.Active() end) == true
        or read(function() return mq.TLO.Navigation.Paused() end) == true
end

local function transportBlocked()
    if mq.TLO.Me.Combat() or (tonumber(read(function() return mq.TLO.Me.Casting.ID() end)) or 0) > 0 then
        return true
    end
    local count = tonumber(read(function() return mq.TLO.Me.XTargetSlots() end)) or 0
    for i = 1, count do
        local entry = mq.TLO.Me.XTarget(i)
        if (tonumber(entry.ID()) or 0) > 0 and tostring(entry.TargetType()):lower() == 'auto hater' then return true end
    end
    return false
end

local function cleanMotion()
    if not trip then return end
    if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
    if trip.ownsNav and busy() then mq.cmd('/nav stop') end
    trip.ownsNav, trip.pausedAt = nil, nil
    pauseRequested = false
end

local function finish(message, arrived)
    cleanMotion()
    if arrived and trip and trip.goal and not trip.crossingTest and routeNotes.resume
        and routeNotes.resume.goal == trip.goal then routeNotes.saveDestination(nil) end
    if trip and trip.crossingTest then
        local stage = trip.testApproached and 'Approach reached' or 'Approach not confirmed'
        routeNotes.preview = 'Crossing test: ' .. name(trip.goal) .. '\n' .. stage .. '\n' .. message
    end
    trip = nil
    status = message
end

local STALL_MS, PROGRESS_DISTANCE = 45000, 12

local function phase(state, message, timeout)
    trip.phase, trip.deadline = state, mq.gettime() + timeout
    trip.anchor, trip.legStarted = nil, mq.gettime()
    trip.nextPoll = mq.gettime() + 350
    status = message
end

local function mapWindow()
    return mq.TLO.Window('WaypointsWnd')
end

local function isOpen(wnd)
    return read(function() return wnd.Open() end) == true
end

local function selectRow(control, index)
    mq.cmdf('/notify WaypointsWnd %s listselect %d', control, index)
end

local function row(list, index)
    return read(function() return list.List(string.format('%d,1', index))() end)
end

local function matchesWaypoint(label, goal)
    if type(label) ~= 'string' then return false end
    local base = label:gsub('%s*%[Current Zone%]$', ''):gsub('%s+%b()$', '')
    return normalize(base) == normalize(name(goal)) or normalize(base) == normalize(goal)
        or (goal == 'gukbottom' and normalize(base) == 'lowerguk')
        or (goal == 'commons' and normalize(base) == 'westcommonlands')
        or (goal == 'ecommons' and normalize(base) == 'eastcommonlands')
end

local function beginMap(current, reason)
    if trip.stayOverland or trip.walkOnly or trip.mapTried or normalize(mq.TLO.EverQuest.Server()) ~= 'ratquest' then return false end
    trip.mapTried = true
    trip.explanation = 'Bazaar detour: ' .. (reason or 'using the Magic Map') .. '.'
    if isOpen(mapWindow()) then
        phase('map', 'Scanning Magic Map destinations', 35000)
    elseif current == 'bazaar' then
        mq.cmd('/doortarget IT20015')
        phase('door', 'Finding the Bazaar Magic Map', 45000)
    elseif transportBlocked() or read(function() return mq.TLO.Me.AltAbilityReady('Bazaar and Back')() end) == false then
        phase('aa', 'Waiting for Bazaar and Back', 150000)
    else
        mq.cmd('/alt act 331')
        phase('hub', 'Traveling to Bazaar', 45000)
    end
    return true
end

local function plan(current)
    local direct = trip.directExit
    for _, edge in ipairs(exits[current] or {}) do
        if edge[2] == trip.goal then
            trip.walkOnly = true
            break
        end
    end
    if trip.retryLeg then
        trip.path = {trip.retryLeg}
        trip.retryLeg = nil
    elseif direct then
        if current ~= direct[1] or trip.blocked[direct] then
            finish('Could not cross the selected exit to ' .. name(trip.goal) .. '.')
            return
        end
        trip.path = {direct}
    else
        trip.path = routeNotes.path(current, trip.goal, trip.blocked, trip.shortestWalk)
        local preferHub = trip.path and #trip.path > 1 and (trip.preferMap or current == 'bazaar') and not transportBlocked()
        if not trip.path then
            local reason = trip.lastCrossingFailure or 'no usable overland connection'
            if not trip.lastCrossingFailure and planner.path(exits, current, trip.goal, trip.blocked) then
                reason = 'the overland route uses a disabled expansion'
            end
            if beginMap(current, reason) then return end
        elseif preferHub and not trip.lastCrossingFailure
            and beginMap(current, current == 'bazaar' and 'the Magic Map is in this zone' or 'Magic Map preference is enabled') then
            return
        end
    end
    if not trip.path then
        if trip.stayOverland then
            finish('Overland route ended in ' .. name(current) .. ': ' .. (trip.lastCrossingFailure or 'no usable mapped crossing') .. '.')
        elseif trip.walkOnly then
            finish('MQ2Nav could not reach the exit to ' .. name(trip.goal) .. '. Use Nearby Exits to retry.')
        else
            finish(trip.mapError or 'No known route from ' .. name(current) .. ' to ' .. name(trip.goal) .. '.')
        end
        return
    end
    local leg = trip.path[1]
    if not leg then finish('Arrived at ' .. name(current) .. '.', true); return end
    if busy() then finish('Stop the current MQ2Nav route before starting GPS.'); return end
    if mq.TLO.Plugin('MQ2Nav').IsLoaded() ~= true or mq.TLO.Navigation.MeshLoaded() ~= true then
        if direct or not beginMap(current, 'MQ2Nav or the zone mesh is unavailable') then finish('MQ2Nav or the mesh for ' .. name(current) .. ' is unavailable.') end
        return
    end
    trip.leg, trip.initialDistance, trip.etaSample, trip.legSpeed, trip.legDistance = leg, nil, nil, nil, nil
    trip.navResult = nil
    trip.explanation = (direct and 'Selected crossing' or trip.shortestWalk and 'Shortest estimated walk' or 'Fewest zone crossings')
        .. ': ' .. name(leg[2]) .. (leg.extra and ' (alternate)' or '')
    if leg.door or leg.switch then
        trip.doorClicks, trip.doorWalks = 0, 0
        mq.cmd('/doortarget ' .. ((leg.door or leg.switchId) and ('id ' .. (leg.door or leg.switchId)) or leg.switch))
        phase('doorLeg', 'Using the door to ' .. name(leg[2]), 180000)
        return
    end
    local function pathExists(command)
        return read(function() return mq.TLO.Navigation.PathExists(command)() end)
    end
    local x, y, z, distance = planner.crossingApproach(leg, pathExists)
    trip.approachX, trip.approachY = nil, nil
    trip.navX, trip.navY, trip.navZ = x, y, z
    local command = string.format('locxyz %.3f %.3f %.3f', x, y, z)
    local exists = pathExists(command)
    trip.navResult = exists == true and ('Path found: ' .. command) or exists == false and ('No path: ' .. command)
        or ('Path availability unknown: ' .. command)
    if exists == false then
        routeNotes.result(leg, false, 'Unreachable', trip.navResult)
        trip.leg = nil
        trip.lastCrossingFailure = 'MQ2Nav has no path to the exit for ' .. name(leg[2])
        trip.blocked[leg] = true
        phase('plan', 'Finding another exit from ' .. name(current), 10000)
        return
    end
    trip.ownsNav = true
    mq.cmd('/nav ' .. command .. ' distance=' .. distance)
    phase('walk', 'Next zone: ' .. name(leg[2]), 180000)
end

local function giveUpLeg(message)
    cleanMotion()
    local leg = trip.leg
    trip.lastCrossingFailure = message
    routeNotes.result(leg, false, message, trip.navResult)
    trip.leg = nil
    trip.retries[leg] = (trip.retries[leg] or 0) + 1
    if trip.retries[leg] == 1 then
        trip.retryLeg = leg
        phase('plan', 'Retrying crossing to ' .. name(leg[2]) .. ': ' .. message, 10000)
    else
        trip.blocked[leg] = true
        phase('plan', 'Trying another crossing: ' .. message, 10000)
    end
end

-- Walk to a zone door and click it. The door must be where the data says, so a
-- server that numbers its doors differently never gets the wrong one clicked.
local function pulseDoorLeg(now)
    local leg = trip.leg
    local door = mq.TLO.DoorTarget
    local id = leg.door or leg.switchId
    local matches = id and tonumber(read(function() return door.ID() end)) == id
        or not id and tostring(read(function() return door.Name() end) or ''):lower() == leg.switch:lower()
    if not matches then
        if now - trip.legStarted >= 5000 then giveUpLeg('Door not found. Recalculating.'); return end
        mq.cmd('/doortarget ' .. ((leg.door or leg.switchId) and ('id ' .. (leg.door or leg.switchId)) or leg.switch))
        trip.nextPoll = now + 750
        return
    end
    local x = tonumber(read(function() return door.X() end))
    local y = tonumber(read(function() return door.Y() end))
    if not x or not y or (x - leg[3])^2 + (y - leg[4])^2 > 60^2 then
        giveUpLeg('That door is not where expected. Recalculating.')
        return
    end
    if leg.stand then
        local me = mq.TLO.Me
        local px, py, pz = tonumber(me.X()), tonumber(me.Y()), tonumber(me.Z())
        if not px or not py or not pz then return end
        if (px - leg.stand[1])^2 + (py - leg.stand[2])^2 + (pz - leg.stand[3])^2 > 36 then
            if busy() then return end
            if trip.doorWalks >= 2 then giveUpLeg('Could not reach the switch approach'); return end
            trip.doorWalks = trip.doorWalks + 1
            trip.ownsNav = true
            trip.navResult = 'MQ2Nav started toward the switch approach.'
            mq.cmd(string.format('/nav locxyz %.3f %.3f %.3f distance=3', unpack(leg.stand)))
            trip.nextPoll = now + 1500
            return
        end
    end
    if leg.stand or (tonumber(read(function() return door.Distance3D() end)) or math.huge) <= 18 then
        if trip.doorClicks >= 3 then giveUpLeg('The door did not zone. Recalculating.'); return end
        cleanMotion()
        trip.testApproached = true
        mq.cmd('/click left door')
        trip.doorClicks = trip.doorClicks + 1
        trip.nextPoll = now + 4000
    elseif not busy() then
        if trip.doorWalks >= 2 then giveUpLeg('MQ2Nav could not reach the door. Recalculating.'); return end
        trip.doorWalks = trip.doorWalks + 1
        trip.ownsNav = true
        trip.navResult = 'MQ2Nav started toward the crossing door.'
        mq.cmd('/nav door distance=12')
        trip.nextPoll = now + 1500
    end
end


-- MQ2Waystones exposes the Magic Map's "RRGGBB enabled" row state.
-- Missing or unreadable data leaves the normal travel-button check in charge.
local function waypointLocked(mq, index)
    local state = read(function() return mq.TLO.WaystoneRow(tostring(index))() end)
    local r, g, b, enabled = tostring(state or ''):match('^(%x%x)(%x%x)(%x%x) ([01])$')
    if not r then return false end
    if enabled == '0' then return true end
    r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
    local high, low = math.max(r, g, b), math.min(r, g, b)
    return high < 200 and high - low <= 24
end
local function scanMap(wnd)
    if not isOpen(wnd) then return end
    if read(function() return wnd.Child('GroupCheckbox').Checked() end) ~= false
        or read(function() return wnd.Child('AutoAcceptCheckbox').Checked() end) ~= true then
        finish('In Attune the Map, turn Port Group off and Auto-Confirm on.')
        return
    end
    local continents, waypoints = wnd.Child('ContinentsList'), wnd.Child('WaypointsList')
    if not trip.waypointCandidates then
        trip.waypointCandidates = {}
        trip.hops = planner.hopsTo(exits, trip.goal, trip.blocked, zoneEnabled)
    end
    local candidates = trip.waypointCandidates
    local ci = trip.continent or 1
    if not trip.waypointsScanned then
        local total = tonumber(continents.Items()) or 0
        if total == 0 then return end
        if ci <= total then
            if tonumber(continents.SelectedIndex()) ~= ci then
                selectRow('ContinentsList', ci)
                return
            end
            for wi = 1, tonumber(waypoints.Items()) or 0 do
                local label = row(waypoints, wi)
                local best, hops
                for short, cost in pairs(trip.hops) do
                    if short ~= trip.lastZone and matchesWaypoint(label, short)
                        and (not hops or cost < hops or (cost == hops and short < best)) then
                        best, hops = short, cost
                    end
                end
                if best and not waypointLocked(mq, wi) then
                    candidates[#candidates + 1] = {zone = best, hops = hops, continent = ci, row = wi, label = label}
                end
            end
            trip.continent = ci + 1
            return
        end
        table.sort(candidates, function(a, b)
            if a.hops ~= b.hops then return a.hops < b.hops end
            if a.continent ~= b.continent then return a.continent < b.continent end
            return a.row < b.row
        end)
        trip.waypointsScanned = true
        trip.waypointIndex = 1
        phase('map', 'Checking reachable Magic Map waypoints', 45000)
        return
    end

    local candidate = candidates[trip.waypointIndex]
    if not candidate then
        trip.mapError = 'No unlocked Magic Map waypoint has a known route to ' .. name(trip.goal) .. '.'
        phase('plan', trip.mapError, 10000)
        return
    end
    if tonumber(continents.SelectedIndex()) ~= candidate.continent then
        selectRow('ContinentsList', candidate.continent)
        return
    end
    if row(waypoints, candidate.row) ~= candidate.label then
        trip.waypointIndex = trip.waypointIndex + 1
        return
    end
    if waypointLocked(mq, candidate.row) then
        trip.waypointIndex = trip.waypointIndex + 1
        return
    end
    if tonumber(waypoints.SelectedIndex()) ~= candidate.row then
        selectRow('WaypointsList', candidate.row)
        return
    end
    if read(function() return wnd.Child('SelectedWaypointButton').Enabled() end) ~= true then
        trip.waypointIndex = trip.waypointIndex + 1
        return
    end
    if transportBlocked() then status = 'Waiting for combat or casting to clear before waypoint travel.'; return end
    mq.cmd('/notify WaypointsWnd SelectedWaypointButton leftmouseup')
    phase('mapArrival', 'Waypoint travel to ' .. name(candidate.zone), 90000)
    trip.mapDepartureCheck = mq.gettime() + 12000
end

-- While walking, the deadline follows movement: it expires after STALL_MS
-- without progress. Without a position the fixed
-- phase timeout still applies.
local function watchProgress(now)
    if trip.phase ~= 'walk' and trip.phase ~= 'doorLeg' and not trip.localNpc then return end
    local x = tonumber(read(function() return mq.TLO.Me.X() end))
    local y = tonumber(read(function() return mq.TLO.Me.Y() end))
    local z = tonumber(read(function() return mq.TLO.Me.Z() end))
    if not x or not y or not z then return end
    local anchor = trip.anchor
    if not anchor or (x - anchor[1])^2 + (y - anchor[2])^2 + (z - anchor[3])^2 >= PROGRESS_DISTANCE^2 then
        trip.anchor = {x, y, z}
        -- Hard cap: a leg that keeps moving but never arrives still ends after 20 minutes.
        trip.deadline = math.min(now + STALL_MS, (trip.legStarted or now) + 1200000)
    end
end

local function pulse()
    local current = zone()
    if not trip then return end
    if not current then
        if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
        if mq.gettime() >= trip.deadline then finish('Timed out waiting for the zone to load.') end
        return
    end
    if trip.localNpc and localZoneKey(current) ~= trip.localNpc.zone then
        finish('Local navigation stopped after changing zone or instance.')
        return
    end
    if trip.localMap and current ~= 'bazaar' then
        finish('Magic Map navigation stopped after leaving the Bazaar.')
        return
    end
    if current ~= trip.lastZone then
        if trip.leg then
            local arrived = current == trip.leg[2]
            routeNotes.result(trip.leg, arrived, 'Zoned into ' .. name(current), trip.navResult)
            trip.leg = nil
        end
        cleanMotion()
        history[#history + 1] = name(current)
        trip.lastZone = current
        if trip.crossingTest and current ~= trip.goal then
            finish('Unexpected arrival in ' .. name(current) .. '.')
            return
        end
        if current == trip.goal then finish('Arrived at ' .. name(current) .. '.', true); return end
        if trip.phase == 'hub' and current == 'bazaar' then
            mq.cmd('/doortarget IT20015')
            phase('door', 'Finding the Bazaar Magic Map', 45000)
        else
            phase('plan', 'Recalculating from ' .. name(current), 10000)
        end
    end
    if current == trip.goal then finish('Arrived at ' .. name(current) .. '.', true); return end
    if routeNotes.excludeRequested then
        local excluded = routeNotes.excludeRequested
        routeNotes.excludeRequested = nil
        if trip.leg == excluded and excluded[1] == current then
            cleanMotion()
            trip.excluded = trip.excluded or {}
            trip.excluded[excluded] = true
            trip.blocked[excluded], trip.leg, trip.retryLeg, trip.directExit = true, nil, nil, nil
            trip.lastCrossingFailure = 'Excluded crossing to ' .. name(excluded[2]) .. ' for this trip'
            phase('plan', 'Recalculating with the selected crossing excluded.', 10000)
            return
        end
    end
    if mq.TLO.Me.Feigning() or mq.TLO.Me.Hovering() then
        finish('Route stopped because the character is feigned or awaiting respawn.')
        return
    end
    local now = mq.gettime()
    if pauseRequested then
        pauseRequested = false
        if trip.ownsNav and (trip.phase == 'walk' or trip.phase == 'doorLeg' or trip.localNpc or trip.localMap) and busy() then
            mq.cmd('/nav pause')
            if trip.pausedAt then
                trip.deadline = trip.deadline + now - trip.pausedAt
                trip.legStarted = trip.legStarted + now - trip.pausedAt
                trip.pausedAt = nil
            else
                trip.pausedAt = now
            end
        end
    end
    if trip.pausedAt then return end
    if now < trip.nextPoll then return end
    trip.nextPoll = now + 350
    watchProgress(now)
    if trip.localNpc then
        local label = trip.localNpc.label
        local spawn = localTargetSpawn(trip.localNpc)
        local distance = spawn and tonumber(read(function() return spawn.Distance3D() end))
        if not spawn then
            local point = trip.groundPoint
            local reached
            if point then
                local me = mq.TLO.Me
                local x, y, z = tonumber(read(function() return me.X() end)),
                    tonumber(read(function() return me.Y() end)), tonumber(read(function() return me.Z() end))
                reached = x and y and z and (x - point[1])^2 + (y - point[2])^2 + (z - point[3])^2 <= 25
            end
            finish(reached and ('Arrived at ' .. label .. '.') or (label .. ' is no longer in this zone.'))
        elseif distance and distance <= (trip.localNpc.ground and 3 or 15) then
            finish('Arrived at ' .. label .. '.')
        elseif now >= trip.deadline or not busy() then
            finish('MQ2Nav stopped before reaching ' .. label .. '.')
        end
        return
    end
    if trip.phase == 'mapArrival' and now >= trip.mapDepartureCheck then
        trip.waypointIndex = trip.waypointIndex + 1
        if not trip.waypointCandidates[trip.waypointIndex] then
            trip.mapError = 'No unlocked Magic Map waypoint has a known route to ' .. name(trip.goal) .. '.'
            phase('plan', trip.mapError, 10000)
        elseif isOpen(mapWindow()) then
            phase('map', 'Waypoint did not depart. Trying the next one.', 45000)
        elseif current == 'bazaar' then
            mq.cmd('/doortarget IT20015')
            phase('door', 'Reopening the Magic Map to try the next waypoint.', 45000)
        else
            phase('aa', 'Returning to the Bazaar Map to try the next waypoint.', 150000)
        end
        return
    end
    if now >= trip.deadline then
        if trip.phase == 'walk' or trip.phase == 'cross' or trip.phase == 'doorLeg' then
            giveUpLeg('Crossing timed out without progress')
        elseif trip.phase ~= 'plan' and trip.phase ~= 'mapArrival' and planner.path(exits, current, trip.goal, trip.blocked, zoneEnabled) then
            cleanMotion()
            trip.mapError = 'Magic Map timed out: ' .. status
            phase('plan', 'Trying an overland route', 10000)
        else
            finish('Timed out: ' .. status)
        end
        return
    end
    if trip.phase == 'plan' then
        plan(current)
    elseif trip.phase == 'doorLeg' then
        pulseDoorLeg(now)
    elseif trip.phase == 'aa' then
        if not transportBlocked() and read(function() return mq.TLO.Me.AltAbilityReady('Bazaar and Back')() end) ~= false then
            mq.cmd('/alt act 331')
            phase('hub', 'Traveling to Bazaar', 45000)
        end
    elseif trip.phase == 'door' then
        if trip.localMap and isOpen(mapWindow()) then
            finish('Arrived at the Magic Map.')
        elseif isOpen(mapWindow()) then
            cleanMotion()
            phase('map', 'Scanning Magic Map destinations', 35000)
        elseif tostring(mq.TLO.DoorTarget.Name()):upper() ~= 'IT20015' then
            mq.cmd('/doortarget IT20015')
        elseif (tonumber(mq.TLO.DoorTarget.Distance3D()) or math.huge) <= 18 then
            if trip.localMap then finish('Arrived at the Magic Map.'); return end
            cleanMotion()
            mq.cmd('/click left door')
            trip.nextPoll = now + 1250
        elseif not busy() then
            if trip.localMap and trip.ownsNav then
                finish('MQ2Nav could not reach the Magic Map.')
                return
            end
            trip.ownsNav = true
            mq.cmd('/nav door distance=12')
            trip.nextPoll = now + 1500
        end
    elseif trip.phase == 'map' then
        scanMap(mapWindow())
    elseif trip.phase == 'walk' and busy() then
        local edge = trip.leg
        local rx, ry = read(function() return mq.TLO.Me.X() end), read(function() return mq.TLO.Me.Y() end)
        local x, y = rx and tonumber(rx), ry and tonumber(ry)
        if x and y then
            local gx, gy = edge.zx or edge[3], edge.zy or edge[4]
            local d2 = (gx - x) ^ 2 + (gy - y) ^ 2
            if d2 >= 324 and d2 <= 8100 then trip.approachX, trip.approachY = x, y end
        end
    elseif trip.phase == 'walk' and not busy() then
        local edge = trip.leg
        local rx = read(function() return mq.TLO.Me.X() end)
        local ry = read(function() return mq.TLO.Me.Y() end)
        local rz = read(function() return mq.TLO.Me.Z() end)
        local x, y, z = rx and tonumber(rx), ry and tonumber(ry), rz and tonumber(rz)
        local dx = (x or math.huge) - trip.navX
        local dy = (y or math.huge) - trip.navY
        local dz = (z or math.huge) - trip.navZ
        if dx * dx + dy * dy > 2025 or math.abs(dz) > 95 then
            giveUpLeg('MQ2Nav stopped before reaching this exit')
        else
            local zx, zy = edge.zx or edge[3], edge.zy or edge[4]
            if x and y then
                if (zx - x) ^ 2 + (zy - y) ^ 2 >= 25 then
                    mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', zy, zx))
                elseif trip.approachX and trip.approachY and ((zx - trip.approachX) ^ 2 + (zy - trip.approachY) ^ 2 >= 9) then
                    local vx, vy = zx - trip.approachX, zy - trip.approachY
                    local len = math.sqrt(vx * vx + vy * vy)
                    mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', zy + (vy / len) * 80, zx + (vx / len) * 80))
                end
            end
            mq.cmd('/keypress forward hold')
            trip.forward = true
            trip.testApproached = true
            phase('cross', 'Crossing into ' .. name(edge[2]), 10000)
        end
    end
end

local function activate(goal, directExit, resume, test)
    if trip then finish('Previous route stopped.') end
    local current = zone()
    if not current then status = 'Wait for the zone to load.'; return end
    if directExit and directExit[1] ~= current then status = 'The selected exit is in a different zone.'; return end
    if not names[goal] then status = 'Unknown destination. Pick a zone from the results.'; return end
    if not zoneEnabled(goal) then status = 'Enable ' .. data.expansions[zoneExpansion[goal]] .. ' to travel to ' .. name(goal) .. '.'; return end
    if current == goal then
        if resume then routeNotes.saveDestination(nil) end
        status = 'Already in ' .. name(goal) .. '.'
        return
    end
    if busy() then status = 'Stop the current MQ2Nav route before starting GPS.'; return end
    routeNotes.preview = nil
    history = {name(current)}
    trip = {goal = goal, blocked = {}, retries = {}, lastZone = current, directExit = directExit,
        stayOverland = routeNotes.overland == true, shortestWalk = shortestWalk, preferMap = preferMap, crossingTest = test}
    if resume then
        trip.stayOverland, trip.shortestWalk, trip.preferMap = resume.stayOverland, resume.shortestWalk, resume.preferMap
    end
    routeNotes.overland = nil
    if not test then routeNotes.saveDestination(trip) end
    addRecent(goal)
    routeWindowOpen = true
    phase('plan', 'Calculating route to ' .. name(goal), 10000)
end

local function activateLocalNpc(target)
    local label = target.label
    local current = zone()
    local spawn = target.zone == localZoneKey(current) and localTargetSpawn(target)
    if not spawn then status = label .. ' is no longer in this zone.'; return end
    if trip then finish('Previous route stopped.') end
    if busy() then status = 'Stop the current MQ2Nav route before starting GPS.'; return end
    if (tonumber(read(function() return spawn.Distance3D() end)) or math.huge) <= (target.ground and 3 or 15) then
        status = 'Already at ' .. label .. '.'
        return
    end
    if read(function() return mq.TLO.Plugin('MQ2Nav').IsLoaded() end) ~= true
        or read(function() return mq.TLO.Navigation.MeshLoaded() end) ~= true then
        status = 'MQ2Nav or the mesh for ' .. name(current) .. ' is unavailable.'
        return
    end
    local command = 'id ' .. target.id
    local point
    if target.ground then
        local x, y, z = tonumber(read(function() return spawn.X() end)),
            tonumber(read(function() return spawn.Y() end)), tonumber(read(function() return spawn.Z() end))
        if not x or not y or not z then status = 'Waypoint coordinates are unavailable.'; return end
        point = {x, y, z}
        command = string.format('locxyz %.2f %.2f %.2f', x, y, z)
    end
    if read(function() return mq.TLO.Navigation.PathExists(command)() end) == false then
        status = 'No MQ2Nav path to ' .. label .. '.'
        return
    end
    routeNotes.preview = nil
    history = {name(current)}
    trip = {localNpc = target, groundPoint = point, lastZone = current, ownsNav = true}
    routeWindowOpen = true
    mq.cmd('/nav ' .. command .. (target.ground and ' distance=1' or ' distance=12'))
    phase('localNpc', 'Navigating to ' .. label .. '.', 180000)
end

local function activateBazaarMap()
    if zone() ~= 'bazaar' then status = 'The Magic Map is in the Bazaar.'; return end
    if trip then finish('Previous route stopped.') end
    if busy() then status = 'Stop the current MQ2Nav route before starting GPS.'; return end
    trip = {localMap = true, lastZone = 'bazaar'}
    routeWindowOpen = true
    mq.cmd('/doortarget IT20015')
    phase('door', 'Navigating to the Magic Map.', 45000)
end

local palette = {
    canvas = {0.067, 0.086, 0.106, 1},
    surface = {0.086, 0.11, 0.145, 1},
    ink = {0.82, 0.87, 0.92, 1},
    muted = {0.57, 0.64, 0.72, 1},
    border = {0.21, 0.27, 0.34, 1},
    selection = {0.18, 0.26, 0.36, 1},
    accent = {0.22, 0.84, 0.58, 1},
    action = {0.15, 0.34, 0.29, 1},
}
local browseZones = false

local function textColor(color, text, wrap)
    ImGui.PushStyleColor(ImGuiCol.Text, color[1], color[2], color[3], color[4])
    if wrap then ImGui.TextWrapped(text) else ImGui.TextUnformatted(text) end
    ImGui.PopStyleColor()
end

local function navButton(label, active)
    local color = active and palette.action or palette.surface
    ImGui.PushStyleColor(ImGuiCol.Button, color[1], color[2], color[3], color[4])
    local clicked = ImGui.Button(label)
    ImGui.PopStyleColor()
    return clicked
end

local function drawCompass(dx, dy, radius)
    local x, y = ImGui.GetCursorScreenPos()
    local draw = ImGui.GetWindowDrawList()
    local cx, cy = x + radius + 5, y + radius + 5
    local center = ImVec2(cx, cy)
    local ring = ImGui.GetColorU32(ImVec4(0.26, 0.34, 0.40, 1))
    local guide = ImGui.GetColorU32(ImVec4(0.16, 0.22, 0.28, 1))
    local panel = ImGui.GetColorU32(ImVec4(0.10, 0.14, 0.18, 1))
    local accent = ImGui.GetColorU32(ImVec4(0.36, 0.78, 0.63, 1))
    draw:AddCircleFilled(center, radius, panel, 48)
    draw:AddCircle(center, radius, ring, 48, 2)
    draw:AddCircle(center, radius - 13, guide, 40, 1)
    for index = 0, 3 do
        local angle = index * math.pi / 2
        local sx, sy = math.cos(angle), math.sin(angle)
        draw:AddLine(ImVec2(cx + sx * (radius - 8), cy + sy * (radius - 8)),
            ImVec2(cx + sx * (radius - 3), cy + sy * (radius - 3)), ring, 2)
    end
    draw:AddText(ImVec2(cx - 4, cy - radius + 9), ring, 'N')
    local length = dx and dy and math.sqrt(dx * dx + dy * dy) or 0
    if length > 0.1 then
        -- In EverQuest world coordinates, positive X points west and positive Y points north.
        local ux, uy = -dx / length, -dy / length
        draw:AddTriangleFilled(ImVec2(cx + ux * (radius - 12), cy + uy * (radius - 12)),
            ImVec2(cx - ux * 12 - uy * 10, cy - uy * 12 + ux * 10),
            ImVec2(cx - ux * 12 + uy * 10, cy - uy * 12 - ux * 10), accent)
    end
    draw:AddCircleFilled(center, 3, accent, 12)
    ImGui.Dummy(ImVec2(radius * 2 + 10, radius * 2 + 10))
end

local function color32(r, g, b, a)
    return ImGui.GetColorU32(ImVec4(r, g, b, a or 1))
end

local function drawHeader(current, x, y, z, heading)
    local left, top = ImGui.GetCursorScreenPos()
    local right = left + ImGui.GetContentRegionAvail()
    local draw = ImGui.GetWindowDrawList()
    draw:AddRectFilled(ImVec2(left, top), ImVec2(right, top + 49), color32(0.086, 0.11, 0.145), 9)
    if x and y and z then
        local location = string.format('%.0f, %.0f, %.0f', x, y, z)
        if heading then location = location .. string.format('   ·   HDG %03.0f', heading) end
        draw:AddText(ImVec2(left + 12, top + 27), color32(0.56, 0.65, 0.74), location)
    end
    local label = trip and (trip.pausedAt and 'Paused' or 'Navigating') or 'Ready'
    local width = ImGui.CalcTextSize(label) + 24
    draw:PushClipRect(ImVec2(left, top), ImVec2(right - width - 56, top + 32), true)
    draw:AddText(ImVec2(left + 12, top + 8), color32(0.91, 0.94, 0.97), name(current))
    draw:PopClipRect()
    local badge = trip and color32(0.22, 0.84, 0.58) or color32(0.56, 0.65, 0.74)
    draw:AddRectFilled(ImVec2(right - width - 48, top + 3), ImVec2(right - 48, top + 27),
        color32(0.10, 0.17, 0.19), 12)
    draw:AddText(ImVec2(right - width - 36, top + 8), badge, label)

    local gearX, gearY = right - 25, top + 16
    ImGui.SetCursorScreenPos(ImVec2(gearX - 15, gearY - 15))
    if ImGui.InvisibleButton('##gpsSettings', ImVec2(30, 30)) then settingsOpen = not settingsOpen end
    local hovered = ImGui.IsItemHovered()
    local gear = (hovered or settingsOpen) and color32(0.22, 0.84, 0.58) or color32(0.56, 0.65, 0.74)
    draw:AddCircle(ImVec2(gearX, gearY), 6, gear, 20, 2)
    draw:AddCircle(ImVec2(gearX, gearY), 2, gear, 12, 1)
    for index = 0, 7 do
        local angle = index * math.pi / 4
        local sx, sy = math.cos(angle), math.sin(angle)
        draw:AddLine(ImVec2(gearX + sx * 6, gearY + sy * 6),
            ImVec2(gearX + sx * 9, gearY + sy * 9), gear, 2)
    end
    if hovered then ImGui.SetTooltip('GPS settings') end
    ImGui.SetCursorScreenPos(ImVec2(left, top))
    ImGui.Dummy(ImVec2(0, 51))
end

local function drawOverview(current)
    local destination = trip and (trip.localMap and bazaarMap or trip.localNpc or trip.goal) or selected
    local echo = type(destination) == 'table' and destination.zone == localZoneKey(current) and localTargetSpawn(destination)
    local firstLeg = trip and trip.path and trip.path[1]
    local x, y, z = playerPosition()
    local dx, dy, distance
    if echo and x and y then
        local tx, ty = tonumber(read(function() return echo.X() end)), tonumber(read(function() return echo.Y() end))
        if tx and ty then dx, dy = tx - x, ty - y end
        distance = tonumber(read(function() return echo.Distance3D() end))
    elseif firstLeg and firstLeg[1] == current and x and y and z then
        dx, dy = firstLeg[3] - x, firstLeg[4] - y
        distance = math.sqrt(dx * dx + dy * dy + (firstLeg[5] - z) ^ 2)
    end
    if trip then
        trip.legDistance = distance
        if trip.pausedAt or (trip.phase ~= 'walk' and not trip.localNpc) then
            trip.etaSample, trip.legSpeed = nil, nil
        elseif distance then
            local now = mq.gettime()
            local sample = trip.etaSample
            if not sample or now - sample.time >= 1000 then
                if sample then
                    local speed = (sample.distance - distance) * 1000 / (now - sample.time)
                    if speed > 0.25 then
                        trip.legSpeed = trip.legSpeed and (trip.legSpeed * 0.6 + speed * 0.4) or speed
                    else
                        trip.legSpeed = nil
                    end
                end
                trip.etaSample = {distance = distance, time = now}
            end
        end
    end
    local heading = tonumber(read(function() return mq.TLO.Me.Heading.Degrees() end))
    drawHeader(current, x, y, z, heading)
    -- A vertical scrollbar changes content width. Basing height on that width
    -- can make the scrollbar appear and disappear on alternating frames.
    local radius = 38
    if ImGui.BeginChild('##overview', 0, radius * 2 + 33, false) then
        drawCompass(dx, dy, radius)
        ImGui.SameLine()
        ImGui.BeginGroup()
        ImGui.TextDisabled(firstLeg and 'Next crossing' or 'Destination')
        ImGui.SetWindowFontScale(1.18)
        ImGui.TextWrapped(type(destination) == 'table' and destination.label
            or name(firstLeg and firstLeg[2] or destination or 'Choose a zone'))
        ImGui.SetWindowFontScale(1)
        if distance then
            ImGui.Spacing()
            ImGui.SetWindowFontScale(1.55)
            textColor(palette.accent, string.format('%.0f', distance))
            ImGui.SetWindowFontScale(1)
            ImGui.SameLine()
            ImGui.TextDisabled('units')
        end
        if destination and firstLeg and firstLeg[2] ~= destination then
            ImGui.TextWrapped('Final stop: ' .. name(destination))
        end
        ImGui.EndGroup()
        if distance and trip and (trip.localNpc or firstLeg == trip.leg) then
            trip.initialDistance = trip.initialDistance or math.max(1, distance)
            local progress = math.max(0, math.min(1, 1 - distance / trip.initialDistance))
            ImGui.PushStyleColor(ImGuiCol.PlotHistogram, 0.41, 0.78, 0.65, 1)
            ImGui.ProgressBar(progress, ImVec2(-1, 6), '')
            ImGui.PopStyleColor()
        else
            ImGui.ProgressBar(0, ImVec2(-1, 6), '')
        end
    end
    ImGui.EndChild()
end

local function etaText(seconds)
    if not seconds then return 'Pending' end
    seconds = math.max(0, math.floor(seconds + 0.5))
    return string.format('~%d:%02d', math.floor(seconds / 60), seconds % 60)
end

local function estimateLeg(leg, index)
    local speed = trip.legSpeed
    if not speed then return end
    if index == 1 then return trip.legDistance and trip.legDistance / speed end
    local previous = trip.path[index - 1]
    for _, entry in ipairs(exits[leg[1]] or {}) do
        if entry[2] == previous[1] then
            local dx, dy, dz = leg[3] - entry[3], leg[4] - entry[4], leg[5] - entry[5]
            return math.sqrt(dx * dx + dy * dy + dz * dz) / speed
        end
    end
end

local function drawRouteWindow()
    if not routeWindowOpen or (not trip and not routeNotes.preview and not routeNotes.report) then return end
    ImGui.SetNextWindowSize(245, 155, ImGuiCond.Appearing)
    ImGui.SetNextWindowSizeConstraints(165, 90, 10000, 10000)
    local visible
    routeWindowOpen, visible = ImGui.Begin('GPS Route v' .. GPS_VERSION .. '###RatQuestGPSRoute', routeWindowOpen)
    if visible then
        if routeNotes.preview then
            ImGui.TextWrapped(routeNotes.preview)
            ImGui.Separator()
        end
        if routeNotes.report and ImGui.Button('Copy crossing report') then ImGui.SetClipboardText(routeNotes.report) end
    end
    if visible and trip then
        if trip.goal and not trip.mapTried then
            local overland = ImGui.Checkbox('Stay overland for this trip', trip.stayOverland == true)
            if overland ~= trip.stayOverland then
                trip.stayOverland = overland
                if not trip.crossingTest then routeNotes.saveDestination(trip) end
            end
        end
        if trip.leg and not trip.crossingTest and ImGui.Button('Exclude current crossing') then routeNotes.excludeRequested = trip.leg end
        if trip.crossingTest then ImGui.TextUnformatted(trip.testApproached and 'Approach reached · checking zone' or 'Crossing test · checking approach') end
        textColor(palette.accent, trip.localMap and bazaarMap.label or trip.localNpc and trip.localNpc.label or name(trip.goal), true)
        ImGui.TextWrapped(status)
        if trip.explanation then ImGui.TextWrapped(trip.explanation) end
        if trip.lastCrossingFailure then ImGui.TextWrapped(trip.lastCrossingFailure) end
        ImGui.Separator()
        if trip.phase == 'mapArrival' then
            local candidate = trip.waypointCandidates and trip.waypointCandidates[trip.waypointIndex]
            if candidate then ImGui.TextWrapped('Magic Map  /  ' .. name(candidate.zone)) end
        end
        if trip.path and #trip.path > 0 and (trip.phase == 'walk' or trip.phase == 'cross' or trip.phase == 'doorLeg') then
            if ImGui.BeginTable('##route_steps', 2) then
                ImGui.TableSetupColumn('Crossing', ImGuiTableColumnFlags.WidthStretch)
                ImGui.TableSetupColumn('ETA', ImGuiTableColumnFlags.WidthFixed, (ImGui.CalcTextSize('Pending')))
                ImGui.TableNextColumn()
                ImGui.TextDisabled('Crossing')
                ImGui.TableNextColumn()
                ImGui.TextDisabled('ETA')
                if ImGui.IsItemHovered() then
                    ImGui.SetTooltip('Estimates use recent movement and straight-line distance.')
                end
                for index, leg in ipairs(trip.path) do
                    ImGui.TableNextColumn()
                    textColor(index == 1 and palette.accent or palette.ink, name(leg[2]), true)
                    ImGui.TableNextColumn()
                    ImGui.TextDisabled(etaText(estimateLeg(leg, index)))
                end
                ImGui.EndTable()
            end
        end
    end
    ImGui.End()
end

local function drawSearch()
    local browseText = browseZones and 'Hide zone list' or 'Browse zones'
    local browseLabel = browseText .. '###gpsBrowse'
    local available = ImGui.GetContentRegionAvail()
    local inline = available >= 270
    local buttonSpace = math.max(ImGui.CalcTextSize('Browse zones'), ImGui.CalcTextSize('Hide zone list')) + 24
    ImGui.SetNextItemWidth(inline and (available - buttonSpace) or available)
    query = ImGui.InputTextWithHint('##destination', 'Search waypoints', query)
    if inline then ImGui.SameLine() end
    if navButton(browseLabel, browseZones) then browseZones = not browseZones end
    local filter = query:lower()
    if filter == '' and not browseZones then return end
    if ImGui.BeginChild('##results', 0, 126, true) then
        local matches = {}
        for _, entry in ipairs(data.zones) do
            if zoneEnabled(entry[1]) and (entry[1]:find(filter, 1, true) or entry[2]:lower():find(filter, 1, true)) then
                matches[#matches + 1] = entry
            end
        end
        local function drawRows(first, last)
            for index = first, last do
                local entry = matches[index]
                local _, pressed = ImGui.Selectable(entry[2] .. '  (' .. entry[1] .. ')###gps_zone_' .. entry[1], selected == entry[1])
                if pressed then
                    selected, query, browseZones = entry[1], '', false
                    return true
                end
            end
        end
        if #matches == 0 then
            ImGui.TextDisabled('No matching zones')
        elseif ImGuiListClipper then
            local clipper = ImGuiListClipper.new()
            clipper:Begin(#matches, ImGui.GetTextLineHeightWithSpacing())
            while clipper:Step() do
                if drawRows(clipper.DisplayStart + 1, clipper.DisplayEnd) then break end
            end
            clipper:End()
        else
            drawRows(1, #matches)
        end
    end
    ImGui.EndChild()
end

function routeNotes.previewSelected()
    local current = zone()
    if not current or type(selected) ~= 'string' then return end
    local path = routeNotes.path(current, selected, {})
    local map = not routeNotes.overland and normalize(read(function() return mq.TLO.EverQuest.Server() end)) == 'ratquest'
        and (not path or (#path > 1 and (preferMap or current == 'bazaar') and not transportBlocked()))
    local lines = {'Preview: ' .. name(current) .. ' → ' .. name(selected)}
    if map then
        lines[#lines + 1] = current == 'bazaar' and 'Magic Map: already in Bazaar'
            or 'Bazaar and Back: planned'
        lines[#lines + 1] = 'The final route depends on unlocked Magic Map destinations.'
    elseif not path then
        lines[#lines + 1] = 'No overland route with the current expansion settings.'
    elseif routeNotes.overland then
        lines[#lines + 1] = 'Overland only for this trip.'
    else
        lines[#lines + 1] = 'Overland. Bazaar and Back is a fallback if the crossings fail.'
    end
    local nav = mq.TLO.Navigation
    local mesh = read(function() return nav.MeshLoaded() end) == true
    local plugin = read(function() return mq.TLO.Plugin('MQ2Nav').IsLoaded() end) == true
    lines[#lines + 1] = plugin and (mesh and 'Current zone mesh: loaded' or 'Current zone mesh: unavailable')
        or 'MQ2Nav: unavailable'
    if map then
        lines[#lines + 1] = 'First action: ' .. (current == 'bazaar' and 'approach Magic Map' or 'Bazaar and Back')
    elseif path and path[1] and mesh and plugin then
        local edge = path[1]
        local function pathExists(command) return read(function() return nav.PathExists(command)() end) end
        if edge.stand or not (edge.door or edge.switch) then
            local x, y, z = planner.crossingApproach(edge, pathExists)
            if edge.stand then x, y, z = unpack(edge.stand) end
            local found = pathExists(string.format('locxyz %.3f %.3f %.3f', x, y, z))
            lines[#lines + 1] = found == true and 'First crossing: approach path found'
                or found == false and 'First crossing: no approach path' or 'First crossing: path unverified'
        else
            lines[#lines + 1] = 'First crossing: door approach verified when targeted'
        end
    end
    if path and #path > 1 then
        lines[#lines + 1] = 'Later crossings: MQ2Nav checks them after zoning.'
    end
    if path then
        for _, edge in ipairs(path) do
            lines[#lines + 1] = name(edge[2]) .. ((edge.door or edge.switch) and ' (door)' or '')
                .. ((edge.extra or edge.stand or edge.zx) and ' (alternate approach)' or '')
        end
    end
    routeNotes.preview = table.concat(lines, '\n')
    routeWindowOpen = true
end

local function drawControls()
    local width = ImGui.GetContentRegionAvail()
    local secondary = math.max(52, math.floor(width * 0.245))
    local primary = math.max(44, width - secondary * 2 - 18)
    local canGo = selected ~= nil
    if not canGo then ImGui.BeginDisabled() end
    ImGui.PushStyleColor(ImGuiCol.Button, 0.22, 0.84, 0.58, 1)
    ImGui.PushStyleColor(ImGuiCol.Text, 0.04, 0.11, 0.09, 1)
    if ImGui.Button('Go', primary, 26) and canGo then request = selected end
    ImGui.PopStyleColor(2)
    if not canGo then ImGui.EndDisabled() end

    ImGui.SameLine()
    local canPause = trip and trip.ownsNav and (trip.phase == 'walk' or trip.phase == 'doorLeg' or trip.localNpc or trip.localMap)
    if not canPause then ImGui.BeginDisabled() end
    if ImGui.Button(trip and trip.pausedAt and 'Resume' or 'Pause', secondary, 26) and canPause then
        pauseRequested = true
    end
    if not canPause then ImGui.EndDisabled() end

    ImGui.SameLine()
    if not trip then ImGui.BeginDisabled() end
    ImGui.PushStyleColor(ImGuiCol.Text, 0.90, 0.57, 0.54, 1)
    if ImGui.Button('Stop', secondary, 26) and trip then request = false end
    ImGui.PopStyleColor()
    if not trip then ImGui.EndDisabled() end
end

local destinationRowHeight = 25

local function drawDestinationRow(id, nameText, distance, active, enabled)
    local draw = ImGui.GetWindowDrawList()
    local width = math.max(1, ImGui.GetContentRegionAvail())
    local left, top = ImGui.GetCursorScreenPos()
    local clicked = ImGui.InvisibleButton(id, ImVec2(width, destinationRowHeight))
    local hover = enabled and ImGui.IsItemHovered()
    local fill = active and color32(0.10, 0.20, 0.18) or (hover and color32(0.13, 0.18, 0.22)
        or color32(0.086, 0.11, 0.145))
    local border = active and color32(0.18, 0.41, 0.32) or color32(0.17, 0.22, 0.27)
    draw:AddRectFilled(ImVec2(left, top), ImVec2(left + width, top + destinationRowHeight), border, 8)
    draw:AddRectFilled(ImVec2(left + 1, top + 1), ImVec2(left + width - 1, top + destinationRowHeight - 1), fill, 7)
    draw:AddText(ImVec2(left + 12, top + 5),
        enabled and color32(0.90, 0.93, 0.96) or color32(0.56, 0.65, 0.74), nameText)
    if distance then
        local label = string.format('%.0f u', distance)
        local right = left + width - ImGui.CalcTextSize(label) - 12
        draw:AddText(ImVec2(right, top + 5),
            active and color32(0.22, 0.84, 0.58) or color32(0.56, 0.65, 0.74), label)
    end
    return clicked
end

local function drawSavedRow(prefix, short, current)
    local enabled = zoneEnabled(short)
    local label = name(short) .. (short == current and ' (here)' or not enabled and ' (disabled)' or '')
    if drawDestinationRow(prefix .. short, label, nil, selected == short, enabled) and enabled then
        selected = short
    end
end

local function drawSavedPlaces(current)
    if #favorites > 0 and ImGui.CollapsingHeader('Favorites') then
        for _, short in ipairs(favorites) do drawSavedRow('##favorite_', short, current) end
    end
end

local function drawLocalTargets(current)
    local hasLocalNpcs = #localNpcs > 0 and localNpcZone == localZoneKey(current)
    local waypoint = localWaypoint and localWaypoint.zone == localZoneKey(current) and localWaypoint
    if current == 'bazaar' then
        local door = mq.TLO.DoorTarget
        local distance
        if tostring(read(function() return door.Name() end)):upper() == 'IT20015' then
            distance = tonumber(read(function() return door.Distance3D() end))
        end
        if drawDestinationRow('##bazaarMap', bazaarMap.label, distance, selected == bazaarMap, true) then
            selected = bazaarMap
            if not (trip and trip.localMap) then request = bazaarMap end
        end
    end
    if waypoint then
        local item = localTargetSpawn(waypoint)
        if item then
            local distance = tonumber(read(function() return item.Distance3D() end))
            local active = type(selected) == 'table' and selected.ground and selected.id == waypoint.id
            if drawDestinationRow('##localWaypoint', waypoint.label, distance, active, true) then
                selected = waypoint
                if not (trip and trip.localNpc and trip.localNpc.ground and trip.localNpc.id == waypoint.id) then
                    request = waypoint
                end
            end
        end
    end
    for _, target in ipairs(hasLocalNpcs and localNpcs or {}) do
        local spawn = localNpcSpawn(target)
        if spawn then
            local distance = tonumber(read(function() return spawn.Distance3D() end))
            local active = type(selected) == 'table' and selected.id == target.id and selected.zone == target.zone
            local pressed = drawDestinationRow('##localNpc_' .. target.id, target.label, distance, active, true)
            if pressed then selected = target end
        end
    end
end

function routeNotes.checkLocalApproaches(current)
    if not current or trip or busy() then return end
    local now = mq.gettime()
    local x, y, z = playerPosition()
    if not x or not y or not z then return end
    local scan = routeNotes.readiness
    if not scan or scan.zone ~= current or (x - scan.x)^2 + (y - scan.y)^2 + (z - scan.z)^2 > 80^2 then
        scan = {zone = current, x = x, y = y, z = z, index = 0, rows = {}, nextAt = now}
        routeNotes.readiness = scan
    end
    if now < scan.nextAt then return end
    scan.nextAt = now + 750
    local outgoing = exits[current]
    if not outgoing or #outgoing == 0 then return end
    scan.index = scan.index % #outgoing + 1
    local edge = outgoing[scan.index]
    if not zoneEnabled(edge[2]) or ((edge.door or edge.switch) and not edge.stand) then return end
    local nav = mq.TLO.Navigation
    if read(function() return mq.TLO.Plugin('MQ2Nav').IsLoaded() end) ~= true
        or read(function() return nav.MeshLoaded() end) ~= true then
        scan.rows[edge] = 'Mesh unavailable'
        return
    end
    local function pathExists(command) return read(function() return nav.PathExists(command)() end) end
    local ax, ay, az
    if edge.stand then ax, ay, az = unpack(edge.stand)
    else ax, ay, az = planner.crossingApproach(edge, pathExists) end
    local available = pathExists(string.format('locxyz %.3f %.3f %.3f', ax, ay, az))
    scan.rows[edge] = available == false and 'Unreachable' or nil
end

function routeNotes.localExitStatus(edge, current)
    if not zoneEnabled(edge[2]) then return 'Expansion disabled' end
    if trip and trip.excluded and trip.excluded[edge] then return 'Excluded this trip' end
    local scan = routeNotes.readiness
    local unavailable = scan and scan.zone == current and scan.rows[edge]
    if unavailable then return unavailable end
    local learned = routeNotes.memory[routeNotes.key(edge)]
    if learned and not learned.success and os.time() - learned.at <= 7 * 86400 then return 'Recent failure' end
end

function routeNotes.drawCrossingTest(current)
    if trip or not current or not exits[current] or #exits[current] == 0 then return end
    if ImGui.BeginCombo('##crossing_test', 'Test one crossing') then
        for index, edge in ipairs(exits[current]) do
            if zoneEnabled(edge[2]) then
                local label = string.format('%s (%.0f, %.0f, %.0f)%s##crossing_test_%d', name(edge[2]), edge[3], edge[4],
                    edge[5], (edge.door or edge.switch) and ' · Door' or '', index)
                local _, clicked = ImGui.Selectable(label, false)
                if clicked then request = {test = edge} end
            end
        end
        ImGui.EndCombo()
    end
end

local function drawConnections(current)
    local connections = exits[current] or {}
    if #connections == 0 then
        ImGui.TextDisabled(current and 'No mapped walk exits' or 'Loading zone')
        return
    end
    local x, y, z = playerPosition()
    for index, edge in ipairs(connections) do
        local enabled = zoneEnabled(edge[2])
        local active = (trip and trip.directExit == edge) or selected == edge[2]
        local distance = x and y and z and math.sqrt((edge[3] - x)^2 + (edge[4] - y)^2 + (edge[5] - z)^2)
        local reason = routeNotes.localExitStatus(edge, current)
        local clicked = drawDestinationRow('##exit_' .. edge[2] .. '_' .. index,
            name(edge[2]) .. (edge.door and ' (door)' or edge.extra and ' (backup)' or '')
                .. (reason and ' (' .. reason .. ')' or ''), not reason and distance or nil, active, enabled)
        if reason and ImGui.IsItemHovered() then ImGui.SetTooltip(reason) end
        if clicked and enabled and not (trip and (trip.directExit == edge or (trip.excluded and trip.excluded[edge]))) then
            selected = edge[2]
            request = edge
        end
    end
end

local function drawLocalDestinations(current)
    ImGui.TextDisabled('Local destinations')
    local _, availableHeight = ImGui.GetContentRegionAvail()
    local minHeight = 3 * (destinationRowHeight + ImGui.GetTextLineHeightWithSpacing() - ImGui.GetTextLineHeight())
    if ImGui.BeginChild('##localDestinations', 0, math.max(minHeight, math.floor(availableHeight)), true) then
        drawLocalTargets(current)
        drawConnections(current)
    end
    ImGui.EndChild()
end

local function drawFooter(current)
    ImGui.Separator()
    local mesh = read(function() return mq.TLO.Navigation.MeshLoaded() end)
    ImGui.TextDisabled(mesh == true and 'MQ2Nav ready' or 'MQ2Nav mesh unavailable')
    ImGui.SameLine()
    local count = #(exits[current] or {})
    ImGui.TextDisabled(string.format('%d mapped %s', count, count == 1 and 'exit' or 'exits'))
end

local function draw()
    ImGui.SetNextWindowSize(320, 450, ImGuiCond.FirstUseEver)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, 9)
    ImGui.PushStyleVar(ImGuiStyleVar.ChildRounding, 7)
    ImGui.PushStyleVar(ImGuiStyleVar.FrameRounding, 5)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 12, 10)
    local styles = {
        {ImGuiCol.WindowBg, palette.canvas}, {ImGuiCol.ChildBg, palette.surface},
        {ImGuiCol.Text, palette.ink}, {ImGuiCol.TextDisabled, palette.muted},
        {ImGuiCol.Border, palette.border}, {ImGuiCol.Separator, palette.border},
        {ImGuiCol.TitleBg, palette.surface}, {ImGuiCol.TitleBgActive, palette.surface},
        {ImGuiCol.TitleBgCollapsed, palette.surface}, {ImGuiCol.FrameBg, palette.surface},
        {ImGuiCol.FrameBgHovered, palette.selection}, {ImGuiCol.FrameBgActive, palette.selection},
        {ImGuiCol.Button, palette.surface}, {ImGuiCol.ButtonHovered, palette.selection},
        {ImGuiCol.ButtonActive, palette.action}, {ImGuiCol.Header, palette.selection},
        {ImGuiCol.HeaderHovered, palette.selection}, {ImGuiCol.HeaderActive, palette.action},
        {ImGuiCol.CheckMark, palette.accent},
    }
    for _, style in ipairs(styles) do
        local color = style[2]
        ImGui.PushStyleColor(style[1], color[1], color[2], color[3], color[4])
    end
    local visible
    ImGui.SetNextWindowSizeConstraints(300, 0, 10000, 10000)
    running, visible = ImGui.Begin('RatQuest GPS v1.4###RatQuestGPSDashboard', running)
    if visible then
        local current = zone()
        local statusText = status ~= 'Choose a destination.' and status or nil
        local footerHeight = ImGui.GetTextLineHeightWithSpacing() + 10
        if statusText then
            local width = ImGui.GetContentRegionAvail()
            local _, height = ImGui.CalcTextSize(statusText, false, math.max(1, width))
            footerHeight = footerHeight + height + ImGui.GetTextLineHeightWithSpacing() - ImGui.GetTextLineHeight()
        end
        -- Keep the body width stable. The destination list owns its own scrollbar.
        if ImGui.BeginChild('##gpsBody', 0, -math.ceil(footerHeight), false, ImGuiWindowFlags.NoScrollbar) then
            drawOverview(current)
            ImGui.Spacing()
            drawControls()
            ImGui.Spacing()
            drawSearch()
            drawSavedPlaces(current)
            ImGui.Spacing()
            routeNotes.load()
            if not trip and routeNotes.resume and current ~= routeNotes.resume.goal and ImGui.Button('Resume destination') then
                selected, request = routeNotes.resume.goal, {resume = routeNotes.resume}
            end
            if type(selected) == 'string' then
                if not trip then routeNotes.overland = ImGui.Checkbox('Stay overland for next trip', routeNotes.overland == true) end
                if ImGui.Button('Preview route') then routeNotes.previewSelected() end
            end
            if (trip or routeNotes.report) and not routeWindowOpen then
                if type(selected) == 'string' then ImGui.SameLine() end
                if ImGui.Button('Show route') then routeWindowOpen = true end
            end
            routeNotes.drawCrossingTest(current)
            drawLocalDestinations(current)
        end
        ImGui.EndChild()
        if statusText then ImGui.TextWrapped(statusText) end
        drawFooter(current)
    end
    ImGui.End()
    if running then drawRouteWindow() end
    if running and settingsOpen then
        ImGui.SetNextWindowSize(340, 440, ImGuiCond.FirstUseEver)
        local showSettings
        settingsOpen, showSettings = ImGui.Begin('GPS Settings###RatQuestGPSSettings', settingsOpen)
        if showSettings then
            if updater then updater.draw(mq, ImGui, 'GPS') end
            local mapChoice = ImGui.Checkbox('Prefer Bazaar Magic Map for multi-zone routes', preferMap)
            if mapChoice ~= preferMap then preferMap = mapChoice; saveSettings() end
            local walkChoice = ImGui.Checkbox('Prefer shortest estimated walk (experimental)', shortestWalk)
            if walkChoice ~= shortestWalk then shortestWalk = walkChoice; saveSettings() end
            if ImGui.Button('Clear learned crossings for this server') then
                routeNotes.load()
                routeNotes.memory = {}
                routeNotes.save()
                settingsNotice = 'Learned crossings cleared.'
            end
            if #history > 1 and ImGui.CollapsingHeader('Visited zones') then
                if ImGui.BeginChild('##gpsHistory', 0, 100, true) then
                    for _, stop in ipairs(history) do ImGui.TextUnformatted(stop) end
                end
                ImGui.EndChild()
            end
            ImGui.Separator()
            textColor(palette.accent, 'Unlocked expansions')
            if ImGui.BeginChild('##gpsExpansions', 0, 0, true) then
                for index, label in ipairs(data.expansions) do
                    local value = ImGui.Checkbox(label, enabledExpansions[index])
                    if value ~= enabledExpansions[index] then
                        enabledExpansions[index] = value
                        if type(selected) == 'string' and not zoneEnabled(selected) then selected = nil end
                        if trip then request = false end
                        saveSettings()
                    end
                end
                if settingsNotice then ImGui.TextWrapped(settingsNotice) end
            end
            ImGui.EndChild()
        end
        ImGui.End()
    end
    ImGui.PopStyleColor(#styles)
    ImGui.PopStyleVar(4)
end

mq.bind('/gps', function(args)
    args = tostring(args or ''):lower():match('^%s*(.-)%s*$')
    if args == 'stop' then request = false
    elseif args == 'update' and updater and updater.trigger then
        updater.trigger(false)
        status = 'Updating GPS from GitHub...'
    elseif (args == 'check' or args == 'update check') and updater and updater.trigger then
        updater.trigger(true)
        status = 'Checking GitHub for GPS updates...'
    else
        local short, problem = resolveZone(args)
        if short then selected, request = short, short
        else
            status = problem or 'Choose a destination or use /gps <zone name|update|stop>.'
            if args ~= '' then mq.cmd('/echo [GPS] ' .. status) end
        end
    end
end)
mq.imgui.init('RatQuestGPS', draw)
while running do
    if updater then updater.pulse(mq, 'GPS') end
    if request ~= nil then
        local nextRequest = request
        request = nil
        if type(nextRequest) == 'table' and nextRequest.resume then
            activate(nextRequest.resume.goal, nil, nextRequest.resume)
        elseif type(nextRequest) == 'table' and nextRequest.test then
            activate(nextRequest.test[2], nextRequest.test, nil, true)
        elseif nextRequest == bazaarMap then
            activateBazaarMap()
        elseif type(nextRequest) == 'table' then
            if nextRequest.id then activateLocalNpc(nextRequest) else activate(nextRequest[2], nextRequest) end
        elseif nextRequest then
            activate(nextRequest)
        else
            finish('Route stopped.')
        end
    end
    local current = zone()
    scanLocalNpcs(current)
    routeNotes.checkLocalApproaches(current)
    pulse()
    mq.delay(100)
end
finish('GPS closed.')
mq.unbind('/gps')
mq.imgui.destroy('RatQuestGPS')
