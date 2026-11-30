local planner = dofile('GPS/route.lua')
local data = dofile('GPS/zones.lua')
local names, exits = planner.index(data)
assert(#data.zones > 500 and #data.exits > 500)
assert(names.ecommons == 'East Commonlands')
local guidePath = os.tmpname()
local guide = assert(io.open(guidePath, 'w'))
guide:write([[
FindLocations:
    ecommons:
        -   type: ZoneConnection
            targetZone: commons
            location: [11, 22, 33]
        -   type: ZoneConnection
            location: [10, 20, -30]
            targetZone: qeynos
        -   type: ZoneConnection
            location: [10, 20, -30]
            targetZone: bazaar
            switch: 12
        -   type: ZoneConnection
            location: [10, 20, -30]
            targetZone: halas
            script: |
                mq.cmd('/test')
        -   type: Translocator
            targetZone: abysmal
]])
guide:close()
local _, guideExits = planner.index(data, guidePath)
os.remove(guidePath)
local localExits = guideExits.ecommons
assert(#localExits == #exits.ecommons + 1 and localExits[1] == exits.ecommons[1])
local added
for _, edge in ipairs(localExits) do
    if edge[2] == 'qeynos' and not edge.extra then added = edge end
end
assert(added[2] == 'qeynos' and added[3] == 20 and added[4] == 10 and added[5] == -30)
-- Backup connections never change a route the confirmed exits can make.
do
    local function sample()
        return {zones = {{'a', 'A'}, {'b', 'B'}, {'c', 'C'}, {'d', 'D'}},
            exits = {{'a', 'b', 0, 0, 0}, {'b', 'c', 0, 0, 0}},
            extra = {{'a', 'c', 5, 5, 0, door = 3}, {'a', 'b', 900, 0, 0}, {'a', 'b', 10, 0, 0},
                {'c', 'd', 0, 0, 0}}}
    end
    local _, ways = planner.index(sample())
    assert(#ways.a == 3, 'a walk backup beside the usual spot is dropped')
    local primary, door, spare = ways.a[1], ways.a[2], ways.a[3]
    for _, search in ipairs({planner.path, planner.shortest}) do
        local normal = assert(search(ways, 'a', 'c', {}))
        assert(#normal == 2 and normal[1] == primary and not planner.usesBackup(normal))
        local retry = assert(search(ways, 'a', 'b', {[primary] = true}))
        assert(retry[1] == spare and not planner.usesBackup(retry), 'another spot for a failed exit')
        local onlyBackup = assert(search(ways, 'a', 'd', {}))
        assert(planner.usesBackup(onlyBackup) and onlyBackup[#onlyBackup][2] == 'd')
        assert(search(ways, 'a', 'c', {[primary] = true, [spare] = true})[1] == door)
    end
    local hops = planner.hopsTo(ways, 'd', {})
    assert(hops.c > 1000 and hops.a > 1000)
    assert(planner.hopsTo(ways, 'c', {}).a == 2)
end
local doors, walks = 0, 0
for _, edge in ipairs(data.extra) do
    assert(names[edge[1]] and names[edge[2]] and edge[1] ~= edge[2])
    if edge.door then doors = doors + 1 else walks = walks + 1 end
end
assert(doors > 200 and walks > 100)
local odusRoute = assert(planner.path(exits, 'erudnext', 'paineel', {}))
assert(#odusRoute == 2 and odusRoute[1][2] == 'tox' and odusRoute[2][2] == 'paineel')
local returnOdus = assert(planner.path(exits, 'paineel', 'erudnext', {}))
assert(#returnOdus == 2 and returnOdus[1][2] == 'tox')
local groups = {}
for _, entry in ipairs(data.zones) do groups[entry[1]] = data.expansions[entry[3]] end
assert(groups.poknowledge == 'Planes of Power' and groups.potranquility == 'Planes of Power')
local function unlocked(zone) return groups[zone] ~= 'Planes of Power' end
assert(not planner.path(exits, 'bazaar', 'poknowledge', {}, unlocked))
assert(planner.hopsTo(exits, 'mistmoore', {}, unlocked).poknowledge == nil)
assert(planner.hopsTo(exits, 'mistmoore', {}, unlocked).gfaydark == 2)
local route = assert(planner.path(exits, 'ecommons', 'befallen', {}))
assert(#route == 2 and route[1][2] == 'commons' and route[2][2] == 'befallen')
for _, edge in ipairs(planner.path(exits, 'ecommons', 'befallen', {[route[2]] = true}) or {}) do assert(edge ~= route[2]) end
local now, current, navActive, delayCount = 0, 'ecommons', false, 0
local bind, draw
local uiOpen, nextStop, depth = true, nil, 0
local routeFrames = 0
local commands = {}
local function flag() return false end
local mq = {
    luaDir = '.',
    TLO = {
        Me = {Zoning = flag, Combat = flag, Feigning = flag, Hovering = flag, XTargetSlots = function() return 0 end},
        Zone = {ShortName = function() return current end},
        EverQuest = {Server = function() return 'ratquest' end},
        Navigation = {Active = function() return navActive end, Paused = flag, MeshLoaded = function() return true end},
        Plugin = function() return {IsLoaded = function() return true end} end,
    },
    gettime = function() return now end,
    cmd = function(cmd)
        commands[#commands + 1] = cmd
        navActive = cmd:find('^/nav locxyz') ~= nil
    end,
    bind = function(_, callback) bind = callback end,
    unbind = function() end,
    imgui = {init = function(_, callback) draw = callback end, destroy = function() end},
    delay = function()
        now = now + 400
        delayCount = delayCount + 1
        if delayCount == 1 then bind('befallen') end
        if delayCount == 3 then draw(); current = 'commons' end
        if delayCount == 5 then current = 'befallen' end
        if delayCount == 6 then uiOpen = false; draw() end
        assert(delayCount < 10)
    end,
}
package.loaded.mq = mq
local function noOp() end
local function push() depth = depth + 1 end
local function pop(count) depth = depth - (count or 1) end
package.loaded.ImGui = setmetatable({
    Begin = function(label)
        if label:find('###RatQuestGPSRoute', 1, true) then routeFrames = routeFrames + 1 end
        return uiOpen, uiOpen
    end,
    BeginChild = function() return true end,
    BeginListBox = function() return true end,
    BeginTabBar = function() return true end,
    BeginTabItem = function() return true end,
    Checkbox = function(_, value) return value end,
    InputTextWithHint = function(_, _, value) return value end,
    GetContentRegionAvail = function() return 400, 160 end,
    GetCursorPosY = function() return 385 end,
    GetWindowWidth = function() return 390 end,
    GetTextLineHeightWithSpacing = function() return 16 end,
    GetTextLineHeight = function() return 12 end,
    GetCursorScreenPos = function() return 0, 0 end,
    GetColorU32 = function() return 1 end,
    CalcTextSize = function(text) return #text * 7, 14 end,
    GetWindowDrawList = function()
        return {AddCircleFilled = noOp, AddCircle = noOp, AddLine = noOp, AddText = noOp, AddTriangleFilled = noOp, AddRectFilled = noOp, PushClipRect = noOp, PopClipRect = noOp}
    end,
    BeginTable = function() return true end,
    TextWrapped = function(text) if text == 'West Commonlands' then nextStop = text end end,
    PushStyleColor = push, PushStyleVar = push, PopStyleColor = pop, PopStyleVar = pop,
}, {__index = function() return noOp end})
ImGuiStyleVar, ImGuiCol, ImGuiWindowFlags = {}, {}, {NoScrollbar = 8}
ImGuiTableColumnFlags = {WidthStretch = 1, WidthFixed = 2}
ImVec2, ImVec4 = function(...) return {...} end, function(...) return {...} end
ImGuiCond = {FirstUseEver = 1, Appearing = 8}
dofile('GPS/init.lua')
assert(nextStop == "West Commonlands" and routeFrames == 1 and depth == 0)
assert(commands[1]:find('locxyz', 1, true) and commands[2] == '/nav stop')
assert(commands[3]:find('locxyz', 1, true) and commands[4] == '/nav stop')
current, now, delayCount, navActive, uiOpen = 'northkarana', 0, 0, false, true
commands = {}
mq.TLO.Me.Combat = function() return delayCount >= 2 end
mq.TLO.Me.XTargetSlots = function() return delayCount >= 2 and 1 or 0 end
mq.TLO.Me.XTarget = function()
    return {ID = function() return 42 end, TargetType = function() return 'Auto Hater' end}
end
local selection
local ui = package.loaded.ImGui
ui.InvisibleButton = function(label)
    if delayCount == 1 and label:find('##exit_eastkarana', 1, true) then
        selection = label
        return true
    end
end
mq.delay = function()
    now = now + 400
    delayCount = delayCount + 1
    if delayCount <= 2 then draw() end
    if delayCount == 4 then current = 'eastkarana'; draw() end
    if delayCount == 5 then uiOpen = false; draw() end
    assert(delayCount < 10)
end
dofile('GPS/init.lua')
assert(selection and depth == 0)
assert(commands[1] == '/nav locxyz -3071.137 11.833 -36.718 distance=2' and commands[2] == '/nav stop')
delayCount, uiOpen = 0, true
local rendered, sizes = {}, {}
local bodyHeights = {}
local selectedRowRendered = false
ui.Selectable = function(_, selected)
    selectedRowRendered = selectedRowRendered or selected
    return selected, false
end
ui.SetNextWindowSize = function(width, height, condition)
    if condition == ImGuiCond.Always then
        sizes[#sizes + 1] = {width, height}
    end
end
ImGuiCond.Always = 2
ui.Button = function(label)
    return (delayCount == 1 and label == 'Browse zones###gpsBrowse')
        or (delayCount == 4 and label == 'Hide zone list###gpsBrowse')
end
local destinationHeights = {}
ui.GetContentRegionAvail = function()
    return delayCount == 2 and 342 or 360, delayCount == 2 and 100 or 180
end
ui.BeginChild = function(label, _, height, _, flags)
    if label == '##gpsBody' then
        assert(flags == ImGuiWindowFlags.NoScrollbar)
        bodyHeights[delayCount] = height
    end
    if label == '##localDestinations' then destinationHeights[delayCount] = height end
    if label == '##results' then rendered[delayCount] = true end
    if label == '##overview' then
        assert(height == 109, 'A scrollbar must not change the overview height')
    end
    return true
end
mq.delay = function()
    delayCount = delayCount + 1
    if delayCount == 1 then bind('eastkarana') end
    if delayCount == 5 then uiOpen = false end
    draw()
    assert(delayCount <= 5)
end
dofile('GPS/init.lua')
assert(selectedRowRendered and rendered[1] and rendered[2] and rendered[3] and not rendered[4] and depth == 0)
assert(#sizes == 0, 'Toggling the zone list must not force the dashboard to resize')
assert(destinationHeights[1] == 180 and destinationHeights[2] == 100 and destinationHeights[3] == 180, table.concat(destinationHeights, ","))
for frame = 1, 4 do
    assert(bodyHeights[frame] == (frame == 1 and -26 or -44), 'Reserve footer space for the status text')
end
delayCount, uiOpen = 0, true
local settingsFrames = 0
ui.InvisibleButton = function(label) return delayCount == 2 and label == '##gpsSettings' end
ui.Begin = function(label)
    if label:find('###RatQuestGPSSettings', 1, true) then
        settingsFrames = settingsFrames + 1
        return delayCount < 4, delayCount < 4
    end
    return uiOpen, uiOpen
end
local checkboxes = 0
ui.Checkbox = function(label, value)
    if label == 'Planes of Power' then assert(value == false) end
    if label == 'Prefer Bazaar Magic Map for multi-zone routes' then checkboxes = checkboxes + 1 end
    return value
end
dofile('GPS/init.lua')
assert(settingsFrames == 3 and checkboxes == 2 and depth == 0)
local mistmoore = assert(planner.path(exits, 'gfaydark', 'mistmoore', {}))
assert(#mistmoore == 2 and mistmoore[1][2] == 'lfaydark' and mistmoore[2][2] == 'mistmoore')
assert(planner.hopsTo(exits, 'mistmoore', {}).gfaydark == 2)
current, now, delayCount, navActive, uiOpen = 'bazaar', 0, 0, false, true
commands = {}
mq.TLO.Me.Combat, mq.TLO.Me.XTargetSlots = flag, function() return 0 end
local rows = {'Castle Mistmoore', 'Greater Faydark'}
local selectedRow, open, triedLocked = 0, true, false
local children = {
    GroupCheckbox = {Checked = flag},
    AutoAcceptCheckbox = {Checked = function() return true end},
    ContinentsList = {Items = function() return 1 end, SelectedIndex = function() return 1 end},
    WaypointsList = {
        Items = function() return #rows end,
        SelectedIndex = function() return selectedRow end,
        List = function(index) return function() return rows[tonumber(index:match('^%d+'))] end end,
    },
    SelectedWaypointButton = {Enabled = function() return selectedRow == 2 end},
}
mq.TLO.Window = function()
    return {Open = function() return open end, Child = function(child) return children[child] end}
end
mq.cmdf = function(fmt, ...)
    local command = string.format(fmt, ...)
    selectedRow = tonumber(command:match('WaypointsList listselect (%d+)')) or selectedRow
    if selectedRow == 1 then triedLocked = true end
end
local normalCmd = mq.cmd
mq.cmd = function(command)
    normalCmd(command)
    if command == '/notify WaypointsWnd SelectedWaypointButton leftmouseup' then
        assert(selectedRow == 2)
        current, open = 'gfaydark', false
    end
end
mq.delay = function()
    now = now + 400
    delayCount = delayCount + 1
    if delayCount == 1 then bind('mistmoore') end
    if commands[#commands] and commands[#commands]:find('locxyz %-1111') then current = 'lfaydark' end
    if commands[#commands] and commands[#commands]:find('locxyz 3359') then current = 'mistmoore' end
    if current == 'mistmoore' and commands[#commands] == '/nav stop' then uiOpen = false; draw() end
    assert(delayCount < 40)
end
dofile('GPS/init.lua')
assert(triedLocked and current == 'mistmoore' and commands[1] == '/notify WaypointsWnd SelectedWaypointButton leftmouseup')
current, now, delayCount, navActive, uiOpen = 'bazaar', 0, 0, false, true
selectedRow, open, triedLocked, commands = 0, true, false, {}
mq.TLO.WaystoneRow = function(index)
    return function() return index == '1' and '808080 1' or 'FFFFFF 1' end
end
dofile('GPS/init.lua')
assert(not triedLocked and current == 'mistmoore', 'Plugin row colors should skip the locked waypoint before selection')
mq.TLO.WaystoneRow = nil
print(string.format('GPS checks passed (%d zones, %d walk exits).', #data.zones, #data.exits))

-- Run the GPS local-route loop against a mock MQ client without invoking ImGui.
do
    local file = assert(io.open('GPS/init.lua', 'r'))
    local source = file:read('*a')
    file:close()
    source = source:sub(1, assert(source:find("mq.bind('/gps'", 1, true)) - 1)
    local tests = [[
scanLocalNpcs(zone())
assert(#localNpcs == 2 and localNpcs[1].id == 42 and localNpcs[2].id == 53)
selected = localNpcs[2]
activateLocalNpc(selected)
assert(commands[#commands] == '/nav id 53 distance=12')
assert(trip and trip.localNpc.id == 53)
clock = 500
pulse()
assert(trip)
distances[53] = 12
clock = 1000
pulse()
assert(not trip and status == 'Arrived at Echo of the Past.')
selected = localNpcs[1]
activateLocalNpc(selected)
instance = 8
scanLocalNpcs(zone())
pulse()
assert(not selected and not trip)
assert(status:find('changing zone or instance', 1, true))

short, mapOpen, clock = 'bazaar', true, 2000
trip = {goal = 'firiona', lastZone = 'bazaar', waypointsScanned = true, waypointIndex = 1,
    waypointCandidates = {
        {zone = 'firiona', continent = 1, row = 1, label = 'Firiona Vie'},
        {zone = 'dreadlands', continent = 1, row = 2, label = 'Dreadlands'},
    }}
phase('map', 'Testing waypoint fallback', 45000)
clock = 2500
pulse()
assert(trip.phase == 'mapArrival' and not mapOpen and #attempts == 1 and attempts[1] == 1)
clock = trip.mapDepartureCheck - 500
pulse()
assert(trip.phase == 'mapArrival' and trip.waypointIndex == 1)
clock = trip.mapDepartureCheck
pulse()
assert(trip.phase == 'door' and trip.waypointIndex == 2 and commands[#commands] == '/doortarget IT20015')
clock = clock + 500
pulse()
assert(mapOpen and commands[#commands] == '/click left door')
clock = clock + 1500
pulse()
clock = clock + 500
pulse()
clock = clock + 500
pulse()
assert(trip.phase == 'mapArrival' and #attempts == 2 and attempts[2] == 2)
finish('Test complete.')
short, preferMap, nav = 'tox', true, false
local start = #commands
activate('paineel')
plan(short)
assert(trip and trip.phase == 'walk' and trip.walkOnly)
assert(commands[start + 1]:find('/nav locxyz', 1, true))
finish('Test complete.')
mq.TLO.Navigation.PathExists = function() return function() return false end end
short, nav = 'toxxulia', false
start = #commands
activate('paineel')
for _ = 1, 30 do if trip then plan(short) end end
assert(not trip and #commands == start and status:find('could not reach the exit to Paineel', 1, true))
short, mapOpen, nav = 'bazaar', false, false
local mapDistance = 100
mq.TLO.DoorTarget.Distance3D = function() return mapDistance end
start = #commands
activateBazaarMap()
assert(trip.localMap and commands[start + 1] == '/doortarget IT20015')
clock = clock + 500
pulse()
assert(commands[start + 2] == '/nav door distance=12')
mapDistance, clock = 12, clock + 1500
pulse()
assert(not trip and commands[start + 3] == '/nav stop' and not mapOpen)
local labels = {'Lady Lachesis', 'A Mischievous Halfling', 'The Polymorphist', 'Purveyor of Glamour', 'Magus Alaria'}
for index, label in ipairs(labels) do
    entries[#entries + 1] = spawn(100 + index, label)
    distances[100 + index] = 100
end
selected = bazaarMap
scanLocalNpcs(zone())
assert(selected == bazaarMap and #localNpcs == 7)
for index, label in ipairs(labels) do assert(localNpcs[2 + index].label == label) end
mq.TLO.Navigation.PathExists = function() return function() return true end end
activateLocalNpc(localNpcs[3])
assert(trip.localNpc.id == 101 and commands[#commands] == '/nav id 101 distance=12')
short = 'ecommons'
scanLocalNpcs(zone())
pulse()
assert(not trip and #localNpcs == 2)
local groundDistance = 80
mq.TLO.Ground = {Search = function(query)
    assert(query == 'Waypoint' or query == '300')
    return {
        ID = function() return 300 end, DisplayName = function() return 'Waypoint' end,
        X = function() return 12 end, Y = function() return 34 end, Z = function() return 5 end,
        Distance3D = function() return groundDistance end,
    }
end}
clock = clock + 1000
scanLocalNpcs(zone())
assert(localWaypoint and localWaypoint.ground)
activateLocalNpc(localWaypoint)
assert(commands[#commands] == '/nav locxyz 12.00 34.00 5.00 distance=1')
groundDistance, clock = 2, clock + 500
pulse()
assert(not trip and status == 'Arrived at Waypoint.')
mq.TLO.Ground = nil
mq.TLO.WaystonePoint = function() return '-3877.11 7406.02 -234.40' end
clock = clock + 1000
scanLocalNpcs(zone())
assert(localWaypoint and localWaypoint.marker)
activateLocalNpc(localWaypoint)
assert(commands[#commands] == '/nav locxyz -3877.11 7406.02 -234.40 distance=1')
short = 'bazaar'
mq.TLO.WaystonePoint = function() return 'NULL' end
scanLocalNpcs(zone())
pulse()
assert(not trip and not localWaypoint)
]]
    local fixture = [[
local clock, instance, nav, commands = 0, 7, false, {}
local distances = {[42] = 150, [53] = 90}
local short, mapOpen, mapRow, attempts = 'ecommons', false, 1, {}
local map = {
    Open = function() return mapOpen end,
    Child = function(control)
        if control == 'GroupCheckbox' or control == 'AutoAcceptCheckbox' then
            return {Checked = function() return control == 'AutoAcceptCheckbox' end}
        elseif control == 'ContinentsList' then
            return {SelectedIndex = function() return 1 end}
        elseif control == 'WaypointsList' then
            return {SelectedIndex = function() return mapRow end, List = function(query)
                return function() return query == '1,1' and 'Firiona Vie' or 'Dreadlands' end
            end}
        end
        return {Enabled = function() return true end}
    end,
}
local function spawn(id, label)
    return {ID = function() return id end, Type = function() return 'NPC' end,
        CleanName = function() return label end, Distance3D = function() return distances[id] end}
end
local entries = {spawn(42, 'Echo of the Past'), spawn(53, 'Echo of the Past'), spawn(61, 'Echo of the Future')}
local mock = {
    luaDir = '.', gettime = function() return clock end,
    cmd = function(command)
        commands[#commands + 1] = command
        if command:match('^/nav ') then nav = command ~= '/nav stop' end
        if command == '/notify WaypointsWnd SelectedWaypointButton leftmouseup' then
            attempts[#attempts + 1], mapOpen = mapRow, false
        elseif command == '/click left door' then
            mapOpen = true
        end
    end,
    cmdf = function(_, _, index) mapRow = index end,
    TLO = {
        Zone = {ShortName = function() return short end},
        Window = function() return map end,
        DoorTarget = {Name = function() return 'IT20015' end, Distance3D = function() return 10 end},
        Me = {Zoning = function() return false end, Instance = function() return instance end,
            Combat = function() return false end, Feigning = function() return false end, Hovering = function() return false end},
        Plugin = function() return {IsLoaded = function() return true end} end,
        Navigation = {Active = function() return nav end, MeshLoaded = function() return true end,
            PathExists = function() return function() return true end end},
        SpawnCount = function() return function() return #entries end end,
        NearestSpawn = function(query) return entries[tonumber(query:match('^%d+'))] end,
        Spawn = function(query)
            local id = tonumber(query:match('%d+$'))
            for _, npc in ipairs(entries) do if npc.ID() == id then return npc end end
        end,
    },
}
local function require(name) return name == 'mq' and mock or {} end
]]
    assert((loadstring or load)(fixture .. source .. tests, '@GPS Echo navigation checks'))()
end
print('GPS Echo navigation and Magic Map fallback checks passed.')

-- Distance routing prefers the shorter walk even with more zone lines.
do
    local graph = {
        a = {{'a', 'big', 0, 0, 0}, {'a', 'b', 10, 0, 0}},
        big = {{'big', 'a', 0, 0, 0}, {'big', 'goal', 9000, 0, 0}},
        b = {{'b', 'a', 0, 0, 0}, {'b', 'c', 50, 0, 0}},
        c = {{'c', 'b', 0, 0, 0}, {'c', 'goal', 50, 0, 0}},
    }
    assert(#planner.path(graph, 'a', 'goal', {}) == 2)
    local walked = planner.shortest(graph, 'a', 'goal', {}, nil, {0, 0, 0})
    assert(#walked == 3 and walked[3][1] == 'c')
    assert(#planner.shortest(graph, 'a', 'goal', {[walked[2]] = true}) == 2)
    assert(not planner.shortest(graph, 'a', 'nowhere', {}))
end

-- Long zone names, stall detection, saved settings, favorites and recents.
do
    local file = assert(io.open('GPS/init.lua', 'r'))
    local source = file:read('*a'):gsub('\r', '')
    file:close()
    source = source:sub(1, assert(source:find("mq.bind('/gps'", 1, true)) - 1)
    local dir = os.tmpname()
    os.remove(dir)
    local fixture = [[
local clock, px = 0, 0
local mock = {
    luaDir = '.', configDir = CONFIG, gettime = function() return clock end, cmd = function() end,
    TLO = {Me = {X = function() return px end, Y = function() return 0 end,
        Combat = function() return false end, XTargetSlots = function() return 0 end,
        Casting = {ID = function() return 0 end}}},
}
local function require(name) return name == 'mq' and mock or {} end
]]
    local tests = [[
assert(resolveZone('ecommons') == 'ecommons')
assert(resolveZone('East Commonlands') == 'ecommons')
assert(resolveZone('greater fay') == 'gfaydark')
local short, problem = resolveZone('karana')
assert(not short and problem:find('Several zones match', 1, true))
assert(not resolveZone('zzzz') and not resolveZone(''))

trip = {}
phase('walk', 'x', 180000)
for step = 1, 20 do
    clock, px = step * 30000, step * 30
    watchProgress(clock)
    assert(trip.deadline > clock, 'moving character must not time out')
end
local stalledAt = clock
clock = clock + 46000
watchProgress(clock)
assert(trip.deadline == stalledAt + 45000 and clock >= trip.deadline)
clock, px = 20 * 60000, px + 100
watchProgress(clock)
assert(trip.deadline == 20 * 60000, 'hard cap applies')

preferMap, shortestWalk = true, false
saveSettings()
toggleFavorite('ecommons')
for _, zoneName in ipairs({'commons', 'befallen', 'gfaydark', 'lfaydark', 'mistmoore', 'befallen'}) do addRecent(zoneName) end
assert(#recents == 5 and recents[1] == 'befallen' and favorites[1] == 'ecommons')
]]
    local reload = "assert(preferMap == true and shortestWalk == false and favorites[1] == 'ecommons' and #recents == 5 and recents[1] == 'befallen')"
    local windows = package.config:sub(1, 1) == '\\'
    os.execute('mkdir "' .. (windows and dir:gsub('/', '\\') or dir) .. '"')
    local header = 'local CONFIG = ' .. string.format('%q', dir) .. '\n'
    assert((loadstring or load)(header .. fixture .. source .. tests, '@GPS new feature checks'))()
    assert((loadstring or load)(header .. fixture .. source .. reload, '@GPS reload checks'))()
    os.remove(dir .. '/RatQuestGPS-expansions.txt')
    os.remove(dir .. '/RatQuestGPS-places.txt')
    os.remove(dir)
    print('GPS routing, stall, settings and favorites checks passed.')
end

-- A door leg targets the door by number, checks where it is, then walks up and clicks it.
do
    local file = assert(io.open('GPS/init.lua', 'r'))
    local source = file:read('*a'):gsub('\r', '')
    file:close()
    local first = assert(source:find('local function giveUpLeg', 1, true))
    local last = assert(source:find('local function scanMap', first, true))
    local commands, state = {}, {id = 0, x = 20, distance = 100, nav = false}
    local env = setmetatable({
        mq = {cmd = function(text) commands[#commands + 1] = text end, TLO = {DoorTarget = {
            ID = function() return state.id end, X = function() return state.x end,
            Y = function() return 10 end, Distance3D = function() return state.distance end}}},
        read = function(fn) local ok, value = pcall(fn); return ok and value or nil end,
        busy = function() return state.nav end, cleanMotion = function() state.nav = false end,
        phase = function(name) env_phase = name end, name = tostring,
    }, {__index = _G})
    local code = source:sub(first, last - 1) .. '\nreturn pulseDoorLeg'
    local chunk
    if setfenv then chunk = assert(loadstring(code)); setfenv(chunk, env)
    else chunk = assert(load(code, 'door', 't', env)) end
    local pulseDoor = chunk()
    local leg = {'a', 'b', 20, 10, 0, door = 7}
    local function reset() env.trip, env_phase, commands = {leg = leg, blocked = {}, legStarted = 0,
        doorClicks = 0, doorWalks = 0}, nil, {} end
    reset()
    pulseDoor(100)
    assert(commands[1] == '/doortarget id 7')
    state.id = 7
    pulseDoor(500)
    assert(commands[#commands] == '/nav door distance=12')
    state.distance = 10
    for click = 1, 3 do
        pulseDoor(1000 * click)
        assert(commands[#commands] == '/click left door' and not env.trip.blocked[leg])
    end
    pulseDoor(5000)
    assert(env.trip.blocked[leg] and env_phase == 'plan', 'gives up after three clicks')
    reset()
    state.x = 500
    pulseDoor(100)
    assert(env.trip.blocked[leg] and #commands == 0, 'never clicks a door in the wrong place')
    reset()
    state.id = 0
    pulseDoor(6000)
    assert(env.trip.blocked[leg], 'a missing door is skipped')
    print('GPS door checks passed')
end
