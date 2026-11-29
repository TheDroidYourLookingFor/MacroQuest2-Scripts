local GPS = {}

function GPS.path(exits, start, goal, blocked, enabled)
    local queue, seen, previous = {start}, {[start] = true}, {}
    local head = 1
    while head <= #queue and not seen[goal] do
        local zone = queue[head]
        head = head + 1
        for _, edge in ipairs(exits[zone] or {}) do
            if not seen[edge[2]] and not blocked[edge] and (not enabled or enabled(edge[2])) then
                seen[edge[2]], previous[edge[2]] = true, edge
                queue[#queue + 1] = edge[2]
            end
        end
    end
    if not seen[goal] then return end
    local route = {}
    while goal ~= start do
        local edge = previous[goal]
        table.insert(route, 1, edge)
        goal = edge[1]
    end
    return route
end

local CROSSING_COST, UNKNOWN_WALK = 3000, 4000

local function span(x, y, z, edge)
    return math.sqrt((edge[3] - x)^2 + (edge[4] - y)^2 + (edge[5] - z)^2)
end

-- Least estimated walking distance. A leg is measured in a straight line from
-- the arrival point (the exit leading back) to the next exit. origin is the
-- player position {x, y, z} in the start zone, when known.
function GPS.shortest(exits, start, goal, blocked, enabled, origin)
    if start == goal then return {} end
    local cost, previous, done, open = {}, {}, {}, {}
    local function usable(edge)
        return not blocked[edge] and (not enabled or enabled(edge[2]))
    end
    local function offer(edge, total, parent)
        if cost[edge] and cost[edge] <= total then return end
        if not cost[edge] then open[#open + 1] = edge end
        cost[edge], previous[edge] = total, parent
    end
    for _, edge in ipairs(exits[start] or {}) do
        if edge[2] ~= start and usable(edge) then
            local walk = origin and span(origin[1], origin[2], origin[3], edge) or UNKNOWN_WALK
            offer(edge, walk + CROSSING_COST)
        end
    end
    while #open > 0 do
        local best = 1
        for index = 2, #open do
            if cost[open[index]] < cost[open[best]] then best = index end
        end
        local edge = table.remove(open, best)
        done[edge] = true
        if edge[2] == goal then
            local route = {}
            while edge do
                table.insert(route, 1, edge)
                edge = previous[edge]
            end
            return route
        end
        -- Never pass through the same zone twice.
        local visited, walked = {[start] = true}, edge
        while walked do
            visited[walked[2]] = true
            walked = previous[walked]
        end
        local arrival
        for _, back in ipairs(exits[edge[2]] or {}) do
            if back[2] == edge[1] then arrival = back; break end
        end
        for _, following in ipairs(exits[edge[2]] or {}) do
            if not done[following] and not visited[following[2]] and usable(following) then
                local walk = arrival and span(arrival[3], arrival[4], arrival[5], following) or UNKNOWN_WALK
                offer(following, cost[edge] + walk + CROSSING_COST, edge)
            end
        end
    end
end

function GPS.hopsTo(exits, goal, blocked, enabled)
    local incoming = {}
    for _, outgoing in pairs(exits) do
        for _, edge in ipairs(outgoing) do
            if not blocked[edge] and (not enabled or enabled(edge[1])) then
                local destination = edge[2]
                incoming[destination] = incoming[destination] or {}
                table.insert(incoming[destination], edge[1])
            end
        end
    end
    local queue, hops = {goal}, {[goal] = 0}
    local head = 1
    while head <= #queue do
        local zone = queue[head]
        head = head + 1
        for _, origin in ipairs(incoming[zone] or {}) do
            if hops[origin] == nil then
                hops[origin] = hops[zone] + 1
                queue[#queue + 1] = origin
            end
        end
    end
    return hops
end

local function addZoneGuideExits(path, names, exits)
    local file = path and io.open(path, 'r')
    if not file then return end

    -- MQ2EasyFind stores locations in /loc order (Y, X, Z).
    -- Read only plain crossing records from FindLocations.
    local inLocations, origin, entry
    local function addEntry()
        if not entry or entry.special or not entry.x or not names[origin] then return end
        local goal = entry.goal
        if not goal or origin == goal or not names[goal] then return end
        local outgoing = exits[origin] or {}
        for _, edge in ipairs(outgoing) do
            if edge[2] == goal then return end
        end
        outgoing[#outgoing + 1] = {origin, goal, entry.x, entry.y, entry.z}
        exits[origin] = outgoing
    end

    for line in file:lines() do
        local section = line:match('^([%w_]+):')
        local zone = line:match('^    ([%w_]+):%s*$')
        local kind = line:match('^        %-%s+type:%s*(%w+)')
        if section or zone or kind then
            addEntry()
            entry = nil
            if section then inLocations, origin = section == 'FindLocations', nil
            elseif inLocations and zone then origin = zone
            elseif inLocations and kind == 'ZoneConnection' then entry = {} end
        elseif entry then
            local field, value = line:match('^            ([%w_]+):%s*(.-)%s*$')
            if field == 'targetZone' then
                entry.goal = value:match('^([%w_]+)%s*$')
            elseif field == 'location' then
                local y, x, z = value:match('^%[([^,]+),([^,]+),([^%]]+)%]')
                entry.x, entry.y, entry.z = tonumber(x), tonumber(y), tonumber(z)
                if not entry.z or not entry.y then entry.x = nil end
            elseif field == 'switch' or field == 'script' then
                entry.special = true
            end
        end
    end
    addEntry()
    file:close()
end

function GPS.index(data, zoneGuidePath)
    local names, exits = {}, {}
    for _, row in ipairs(data.zones) do names[row[1]] = row[2] end
    for _, edge in ipairs(data.exits) do
        exits[edge[1]] = exits[edge[1]] or {}
        table.insert(exits[edge[1]], edge)
    end
    addZoneGuideExits(zoneGuidePath, names, exits)
    return names, exits
end

return GPS
