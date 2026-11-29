-- Waystone Hunter: finds the Magic Map waypoints you lack and goes to collect them.
local Hunter = {}

local SKIP_BASE = {bazaar = true}
local ALIASES = {lowerguk = 'gukbottom', upperguk = 'guktop', westcommonlands = 'commons', eastcommonlands = 'ecommons'}
local HINT_WAIT, SETTLE, PATH_WAIT = 20000, 2000, 6000

local function read(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end

local function normalize(label)
    return (tostring(label or ''):lower():gsub('%s*%[current zone%]$', ''):gsub('^the%s+', ''):gsub('[^%w]', ''))
end

local function ignoredWaypoint(label)
    return normalize(label) == 'firepotroomsecret'
end

-- Map labels to zone short names. The earliest expansion wins a shared name.
function Hunter.lookup(data)
    local aliases, ranks = {}, {}
    local function register(label, short, rank)
        local key = normalize(label)
        if key ~= '' and (not ranks[key] or rank < ranks[key]) then aliases[key], ranks[key] = short, rank end
    end
    local shorts = {}
    for _, entry in ipairs(data.zones) do
        local short, full, order = entry[1], entry[2], tonumber(entry[3]) or 99
        shorts[short] = true
        register(short, short, 0)
        register(full, short, order)
        local plain = full:gsub('%s+%b()$', '')
        register(plain, short, order + 0.05)
        register((plain:gsub('[,:].*$', '')), short, order + 0.1)
    end
    return function(label)
        local bare = tostring(label or ''):gsub('%s*%[Current Zone%]$', '')
        local key = normalize(bare)
        if ALIASES[key] and shorts[ALIASES[key]] then return ALIASES[key] end
        return aliases[key] or aliases[normalize((bare:gsub('%s+%b()$', '')))]
    end
end

-- "RRGGBB enabled" from ${WaystoneRow}. The Magic Map draws waypoints you
-- lack in grey and the rest in white. nil when the state cannot be read.
function Hunter.rowMissing(state)
    local r, g, b, enabled = tostring(state or ''):match('^(%x%x)(%x%x)(%x%x) ([01])$')
    if not r then return nil end
    if enabled == '0' then return true end
    r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
    local high, low = math.max(r, g, b), math.min(r, g, b)
    return high - low <= 24 and high < 200
end

-- "x y z" from ${Navigation.FindPoint}; nil when MQ2Nav has no such member or no path.
function Hunter.parsePoint(text)
    local x, y, z = tostring(text or ''):match('^%s*(-?[%d%.]+)%s+(-?[%d%.]+)%s+(-?[%d%.]+)%s*$')
    if x then return {x = tonumber(x), y = tonumber(y), z = tonumber(z)} end
end

-- The pending waypoint that is cheapest to reach, walking from here or leaving from the map.
function Hunter.pick(saved, current, planner, exits, blocked, preferred, enabled)
    local best
    local keys = {}
    for short, entry in pairs(saved.targets) do
        if entry.status == 'pending' and (not enabled or enabled(short)) then keys[#keys + 1] = short end
    end
    table.sort(keys)
    for _, short in ipairs(keys) do
        local avoid = blocked[short] or {}
        local walk
        if current == short then
            walk = 0
        elseif current ~= 'bazaar' then
            local path = planner.path(exits, current, short, avoid, enabled)
            if path and not planner.usesBackup(path) then walk = #path end
        end
        local viaMap
        local hops = planner.hopsTo(exits, short, avoid, enabled)
        for waypoint in pairs(saved.known) do
            local count = hops[waypoint]
            if count and (not viaMap or count + 1 < viaMap) then viaMap = count + 1 end
        end
        local cost, mode = viaMap, 'map'
        if walk and (not cost or walk <= cost) then cost, mode = walk, 'walk' end
        if cost then
            if short == preferred then return short, mode end
            if not best or cost < best.cost then best = {short = short, mode = mode, cost = cost} end
        end
    end
    if best then return best.short, best.mode end
end

function Hunter.new(mq, env)
    local planner, data, saved = env.planner, env.data, env.saved
    saved.targets, saved.known = saved.targets or {}, saved.known or {}
    saved.positions, saved.unmapped = saved.positions or {}, saved.unmapped or {}
    for index = #saved.unmapped, 1, -1 do
        if ignoredWaypoint(saved.unmapped[index]) then table.remove(saved.unmapped, index) end
    end
    saved.expansions = saved.expansions or {}
    local expansionByZone = {}
    for _, entry in ipairs(data.zones) do
        expansionByZone[entry[1]] = (data.expansions or {})[entry[3]]
    end
    local function expansionEnabled(expansion)
        local setting = saved.expansions[expansion]
        if setting ~= nil then return setting end
        return expansion == nil or expansion == 'Base EverQuest'
    end
    local function enabled(short)
        return expansionEnabled(expansionByZone[short])
    end
    -- Earlier scans could not tell missing waypoints apart.
    if saved.version ~= 3 then saved.scanned = false end
    local names, exits = planner.index(data, env.zoneGuide)
    local lookup = Hunter.lookup(data)
    -- Click-through entrances DroidBot also uses.
    local function addEntrance(edge)
        exits[edge[1]] = exits[edge[1]] or {}
        table.insert(exits[edge[1]], edge)
    end
    addEntrance({'trakanon', 'sebilis', -1573.18, -4764.19, -474.248, switch = 'HOWLER'})
    addEntrance({'westwastes', 'necropolis', 465.6, -2861.3, -200.5, switch = 'ELECTMONU200', switchId = 57,
        stand = {428.04, -2872.21, -195.84}})
    local self = {status = 'Click Start to hunt waystones.', running = false, blocked = {}}
    local travelCancelled = false

    local function now() return mq.gettime() end
    local function zone() return read(function() return mq.TLO.Zone.ShortName() end) end
    local function name(short) return names[short] or short end
    local function say(text) self.status = text; env.log(text) end
    local function navActive() return read(function() return mq.TLO.Navigation.Active() end) == true end
    local function navPaused() return read(function() return mq.TLO.Navigation.Paused() end) == true end
    local function position()
        local x = tonumber(read(function() return mq.TLO.Me.X() end))
        local y = tonumber(read(function() return mq.TLO.Me.Y() end))
        local z = tonumber(read(function() return mq.TLO.Me.Z() end))
        if x and y and z then return {x = x, y = y, z = z} end
    end

    local function beforeHubTravel()
        local me = mq.TLO.Me
        if read(function() return me.Feigning() end) == true then
            self.feignUntil = nil
            mq.cmd('/stand')
            return
        end
        local time = now()
        if self.feignUntil and time < self.feignUntil then return 'Waiting for Feign Death.' end
        self.feignUntil = nil
        if time < (self.nextFeign or 0) then return end

        local aggro = tostring(read(function() return me.CombatState() end)):upper() == 'COMBAT'
        for slot = 1, aggro and 0 or (tonumber(read(function() return me.XTargetSlots() end)) or 0) do
            aggro = read(function()
                local target = me.XTarget(slot)
                return (tonumber(target.ID()) or 0) > 0
                    and tostring(target.TargetType()):lower():gsub('%s+', '') == 'autohater'
            end)
            if aggro then break end
        end
        if not aggro then return end

        local command
        if read(function() return me.AbilityReady('Feign Death')() end) == true then
            command = '/doability "Feign Death"'
        else
            for _, name in ipairs({'Death Peace', 'Death Effigy', 'Imitate Death', 'Playing Possum'}) do
                if read(function() return me.AltAbilityReady(name)() end) == true then
                    local id = tonumber(read(function() return me.AltAbility(name).ID() end)) or 0
                    if id > 0 then command = '/alt activate ' .. id; break end
                end
            end
        end
        local waitMs = 2500
        if not command then
            local gems = tonumber(read(function() return me.NumGems() end)) or 13
            for slot = 1, gems do
                local castMs = read(function()
                    local spell = me.Gem(slot)
                    if spell.HasSPA(74)() == true and me.SpellReady(spell.Name())() == true
                        and mq.TLO.Me.CurrentMana() >= spell.Mana() then
                        return tonumber(spell.CastTime()) or 0
                    end
                end)
                if castMs then
                    command, waitMs = '/cast ' .. slot, castMs + 2500
                    break
                end
            end
        end
        if command then
            self.feignUntil, self.nextFeign = time + waitMs, time + waitMs + 12000
            mq.cmd(command)
            return 'Waiting for Feign Death.'
        end
    end

    local travel = env.returnModule.new(mq, {
        settings = function() return {enabled = true} end,
        dirty = function() end,
        message = function(_, text) env.log(text) end,
        navActive = navActive, navPaused = navPaused,
        canRetry = function() return false end,
        inDanger = function() return false end,
    })
    self.travel = travel

    local function dropTravel()
        if travel.trip then
            travelCancelled = true
            travel:cancel('Travel stopped.')
            travelCancelled = false
        end
    end
    local function stopNav()
        if self.ownsNav and navActive() then mq.cmd('/nav stop') end
        self.ownsNav = nil
    end
    local function reset()
        dropTravel(); stopNav()
        self.feignUntil = nil
        self.phase, self.scan, self.collect, self.launched = nil, nil, nil, nil
    end

    function self:pause(reason)
        reset()
        self.running = false
        say(reason or 'Paused.')
    end

    function self:start()
        reset()
        self.running, self.blocked, self.waitUntil = true, {}, nil
        say('Starting.')
    end

    function self:rescan()
        saved.scanned = false
        self:start()
    end

    function self:zoneEnabled(short)
        return enabled(short)
    end

    function self:expansionEnabled(expansion)
        return expansionEnabled(expansion)
    end

    function self:setExpansionEnabled(expansion, value)
        saved.expansions[expansion] = value
        env.save()
        if self.running then self:start() end
    end

    function self:counts()
        local pending, collected, failed = 0, 0, 0
        for short, entry in pairs(saved.targets) do
            if enabled(short) then
                if entry.status == 'pending' then pending = pending + 1
                elseif entry.status == 'collected' then collected = collected + 1
                else failed = failed + 1 end
            end
        end
        return pending, collected, failed
    end

    local function mark(short, status, reason)
        local entry = saved.targets[short]
        if not entry then
            entry = {label = name(short)}
            saved.targets[short] = entry
        end
        entry.status, entry.reason = status, reason
        if status == 'collected' then saved.known[short] = true end
        if saved.current == short and status ~= 'pending' then saved.current = nil end
        env.save()
    end

    function self:skip()
        local short = saved.current
        if not short or not enabled(short) then return end
        reset()
        mark(short, 'failed', 'Skipped.')
        say('Skipped ' .. name(short) .. '.')
    end

    function self:retryFailed()
        for short, entry in pairs(saved.targets) do
            if enabled(short) and entry.status == 'failed' then entry.status, entry.reason, entry.fails = 'pending', nil, nil end
        end
        env.save()
        self:start()
    end

    -- Chat events ---------------------------------------------------------
    function self:onHint(line)
        self.hint = {zone = zone(), line = line, at = now()}
    end

    local function followHum(hint)
        if not mq.ExtractLinks or not mq.ExecuteTextLink then return false end
        local links = read(function() return mq.ExtractLinks(hint.line) end, {})
        for _, link in ipairs(links) do
            if normalize(link.text) == 'followthehum' then
                return read(function() return mq.ExecuteTextLink(link) end) == true
            end
        end
        return false
    end

    local function finishZone(text, collected)
        local short = zone()
        if not short then return end
        local wasTarget = saved.current == short
        if not saved.targets[short] and not self.collect and not collected then
            saved.known[short] = true
            env.save()
            return
        end
        mark(short, 'collected')
        self.hint = nil
        say(text .. ' ' .. name(short) .. '.')
        if wasTarget or (self.collect and self.collect.zone == short) then reset() end
    end

    function self:onCollected()
        local short, point = zone(), position()
        if short and point then saved.positions[short] = point end
        finishZone('Collected the waystone in', true)
    end

    function self:onAlreadyKnown()
        finishZone('Already had the waystone in')
    end

    -- Scanning -------------------------------------------------------------
    local function openMap()
        if travel.trip then
            if travel.trip.phase == 'waypoint' and read(function() return mq.TLO.Window('WaypointsWnd').Open() end) then
                travel.trip = nil
                return true
            end
            travel:pulse(false, zone())
            return false
        end
        if read(function() return mq.TLO.Window('WaypointsWnd').Open() end) then return true end
        if self.openTried and now() < self.openTried then return false end
        self.openTried = now() + 5000
        local ok, reason = travel:beginTravel({continent = '(scan)', names = {'(scan)'}, arrived = function() return false end},
            function(_, why) if not travelCancelled then self:pause('Could not open the Magic Map: ' .. tostring(why)) end end,
            '/alt act 331')
        if not ok and reason then self.status = reason end
        return false
    end

    local function pulseScan()
        local scan = self.scan
        if not scan then
            if not openMap() then
                if self.running then self.status = 'Opening the Magic Map to scan it.' end
                return
            end
            local map = mq.TLO.Window('WaypointsWnd')
            -- Port Group can grey out travel, which would look like missing waypoints.
            if read(function() return map.Child('GroupCheckbox').Checked() end) == true then
                mq.cmd('/notify WaypointsWnd GroupCheckbox leftmouseup')
            end
            self.scan = {continent = 1, row = 1, known = {}, missing = {}, unmapped = {}, dump = {}, wait = now() + 750, total = 0, enabled = 0}
            return
        end
        if now() < scan.wait then return end
        local wnd = mq.TLO.Window('WaypointsWnd')
        if not read(function() return wnd.Open() end) then self:pause('The Magic Map closed during the scan.'); return end
        local continents, waypoints = wnd.Child('ContinentsList'), wnd.Child('WaypointsList')
        local count = tonumber(read(function() return continents.Items() end)) or 0
        if count == 0 then scan.wait = now() + 500; return end
        if scan.continent > count then
            if env.dump then env.dump(scan.dump) end
            if scan.enabled == 0 then
                self:pause('Every waypoint read as missing, so nothing was saved. Send me WaystoneHunter_scan.txt.')
                return
            end
            if scan.enabled == scan.total then
                self:pause(string.format('No grey waypoints detected in %d rows. Previous scan kept.', scan.total))
                return
            end
            for short in pairs(scan.known) do
                scan.missing[short] = nil
                if saved.targets[short] then saved.targets[short].status = 'collected' end
            end
            saved.known = scan.known
            local targets = {}
            for short, label in pairs(scan.missing) do
                local old = saved.targets[short]
                targets[short] = old and old.status ~= 'collected' and old or {label = label, status = 'pending'}
            end
            for short, old in pairs(saved.targets) do
                if old.status == 'collected' then targets[short] = old end
            end
            saved.targets, saved.unmapped, saved.scanned, saved.version = targets, scan.unmapped, true, 3
            env.save()
            read(function() return wnd.DoClose() end)
            self.scan = nil
            local pending = self:counts()
            say(string.format('Scan complete: %d missing of %d listed.', pending, scan.total))
            return
        end
        if tonumber(read(function() return continents.SelectedIndex() end)) ~= scan.continent then
            mq.cmdf('/notify WaypointsWnd ContinentsList listselect %d', scan.continent)
            scan.row, scan.wait = 1, now() + 1000
            return
        end
        local rows = tonumber(read(function() return waypoints.Items() end)) or 0
        if scan.row > rows then
            scan.continent, scan.row, scan.wait = scan.continent + 1, 1, now() + 300
            return
        end
        local label = read(function() return waypoints.List(string.format('%d,1', scan.row))() end)
        if type(label) == 'string' and label ~= '' and not ignoredWaypoint(label) then
            local state = read(function()
                return mq.TLO.WaystoneRow(tostring(scan.row))()
            end)
            local missing = Hunter.rowMissing(state)
            if missing == nil then
                self:pause('Could not read the waypoint row. Load MQ2Waystones with /plugin mq2waystones load, then rescan.')
                return
            end
            local short = lookup(label)
            local here = label:match('%[Current Zone%]$') ~= nil
            scan.total = scan.total + 1
            if not missing then scan.enabled = scan.enabled + 1 end
            scan.dump[#scan.dump + 1] = string.format('%d/%d | %s | %s | %s', scan.continent, scan.row, label,
                tostring(state), missing and 'MISSING' or 'have')
            self.status = 'Scanning: ' .. label
            if not short then
                if missing and not here then scan.unmapped[#scan.unmapped + 1] = label end
            elseif not missing then
                scan.known[short] = true
            elseif not here and not SKIP_BASE[short] then
                scan.missing[short] = label
            end
        end
        scan.row, scan.wait = scan.row + 1, now() + 100
    end

    -- Travel ---------------------------------------------------------------
    local function travelFailed(short, reason, edge)
        local entry = saved.targets[short]
        if edge then
            self.blocked[short] = self.blocked[short] or {}
            self.blocked[short][edge] = true
        end
        entry.fails = (entry.fails or 0) + 1
        if entry.fails >= 3 then mark(short, 'failed', reason) end
        self.phase, self.launched, self.waitUntil = nil, nil, now() + 3000
        say('Travel to ' .. name(short) .. ' failed: ' .. tostring(reason))
    end

    local function launch(short, mode, current)
        local avoid = self.blocked[short] or {}
        self.blocked[short] = avoid
        local function path()
            local here = zone()
            if here then return planner.path(exits, here, short, avoid, enabled) end
        end
        local hops = planner.hopsTo(exits, short, avoid, enabled)
        local destination = {
            names = {name(short)},
            arrived = function() return zone() == short end,
            rank = function(label)
                local found = lookup(label)
                -- Only waypoints you have can be travelled to.
                return found, found and saved.known[found] and hops[found] or nil
            end,
            walkPath = path,
            route = function() local found = path(); return found and found[1] end,
            startOnFoot = mode == 'walk' and current or nil,
        }
        if mode == 'map' then
            -- A one-crossing walk that costs more than the map is not taken.
            destination.walkPath = function()
                if zone() ~= current then return path() end
            end
        end
        local ok, reason, waiting = travel:beginTravel(destination, function(arrived, why)
            if travelCancelled then return end
            if arrived then
                self.phase, self.launched = 'collect', nil
            else
                travelFailed(short, why, self.lastEdge)
            end
        end, '/alt act 331', beforeHubTravel, beforeHubTravel)
        if ok then
            self.phase, self.launched, self.lastEdge = 'travel', short, nil
            say(string.format('Going to %s (%s).', name(short), mode == 'walk' and 'walking from here' or 'via the Magic Map'))
        else
            self.status = reason or 'Waiting for the current MQ2Nav route to end.'
            if not waiting then self.waitUntil = now() + 3000 end
        end
    end

    -- Collecting -------------------------------------------------------------
    local function groundPoint()
        for _, label in ipairs({'Waypoint', 'Waystone'}) do
            local point = read(function()
                local item = mq.TLO.Ground.Search(label)
                local name = normalize(item.DisplayName())
                if name ~= 'waypoint' and name ~= 'waystone' and name ~= 'awaystone' then return end
                local x, y, z = tonumber(item.X()), tonumber(item.Y()), tonumber(item.Z())
                if x and y and z then return {x = x, y = y, z = z} end
            end)
            if point then return point end
        end
    end

    local function mapPoint(allowFindPath)
        return groundPoint()
            or Hunter.parsePoint(read(function() return mq.TLO.WaystonePoint() end))
            or (allowFindPath and Hunter.parsePoint(read(function() return mq.TLO.Navigation.FindPoint() end)))
    end

    local function retryCollection(short, reason)
        if not saved.targets[short].rezoned then
            saved.targets[short].rezoned = true
            env.save()
            reset()
            self.hint, self.forceMap = nil, short
            say(reason .. ' Re-entering the zone to retry.')
        else
            mark(short, 'failed', reason)
            reset()
        end
    end

    local function navTo(point)
        local command = string.format('locxyz %.2f %.2f %.2f', point.x, point.y, point.z)
        if read(function() return mq.TLO.Navigation.PathExists(command)() end) == false then
            command = string.format('locxy %.2f %.2f', point.x, point.y)
            if read(function() return mq.TLO.Navigation.PathExists(command)() end) == false then return false end
        end
        mq.cmd('/nav ' .. command .. ' distance=1')
        self.ownsNav = true
        return true
    end

    local function pulseCollect()
        local short = saved.current
        local c = self.collect
        if not c then
            c = {zone = short, since = now()}
            self.collect = c
        end
        local hint = self.hint and self.hint.zone == short and self.hint or nil
        if c.step == nil then
            if now() - c.since < SETTLE then self.status = 'Arrived. Waiting for the waystone hum.'; return end
            if mapPoint() then
                c.step, c.until_ = 'path', now()
            elseif hint and followHum(hint) then
                c.step, c.until_ = 'path', now() + PATH_WAIT
                self.status = 'Following the hum.'
            elseif now() - c.since >= HINT_WAIT then
                if saved.positions[short] then
                    c.step, c.until_ = 'path', now()
                else
                    retryCollection(short, hint and 'Could not open the waystone chat link.' or 'No waystone hum after arriving.')
                end
            else
                self.status = 'Waiting for the waystone hum.'
            end
        elseif c.step == 'path' then
            local point = mapPoint(true)
            if not point and now() < c.until_ then return end
            point = point or saved.positions[short]
            if navActive() or navPaused() then return end
            if point and navTo(point) then
                c.step, c.point, c.check = 'walk', point, now() + 2000
                self.status = 'Walking to the waystone.'
            else
                retryCollection(short, point and 'MQ2Nav could not reach the waystone.' or 'No waystone map marker appeared.')
            end
        elseif c.step == 'walk' then
            if navActive() or navPaused() then c.check = now() + 5000; return end
            if now() < c.check then return end
            c.tries = (c.tries or 0) + 1
            if c.tries <= 2 and navTo(c.point) then c.check = now() + 3000; return end
            retryCollection(short, 'Reached the map marker without collecting the waystone.')
        end
    end

    function self:pulse()
        if not self.running then return end
        if read(function() return mq.TLO.Me.Zoning() end) then travel:zoning(); return end
        local current = zone()
        if not current then return end
        if read(function() return mq.TLO.Me.Hovering() end) == true or read(function() return mq.TLO.Me.Dead() end) == true then
            self:pause('Paused: your character died.')
            return
        end
        if not saved.scanned then pulseScan(); return end

        -- A hum in a zone on the way means it is missing too: take it now.
        local hint = self.hint
        if hint and hint.zone == current and enabled(current) and current ~= saved.current and current ~= 'bazaar'
            and now() - hint.at < 60000 then
            local entry = saved.targets[current]
            if not entry or entry.status == 'pending' then
                reset()
                mark(current, 'pending')
                saved.current = current
                env.save()
                self.phase = 'collect'
                say('Waystone here in ' .. name(current) .. '. Collecting it on the way.')
            end
        end

        if self.phase == 'travel' then
            if travel.trip then
                self.lastEdge = travel.trip.walkEdge or self.lastEdge
                travel:pulse(false, current)
                if self.phase == 'travel' and travel.trip then self.status = travel.status end
            elseif self.phase == 'travel' then
                self.phase = nil
            end
            return
        end
        if self.phase == 'collect' then
            if current ~= saved.current then self.phase, self.collect = nil, nil; stopNav(); return end
            pulseCollect()
            return
        end
        if self.waitUntil and now() < self.waitUntil then return end

        local short, mode = Hunter.pick(saved, current, planner, exits, self.blocked, saved.current, enabled)
        if not short then
            local pending, collected, failed = self:counts()
            self:pause(pending == 0 and string.format('Done. Collected %d, failed or skipped %d.', collected, failed)
                or string.format('%d waypoints have no known route.', pending))
            return
        end
        if saved.current ~= short then
            saved.current = short
            env.save()
        end
        if self.forceMap == short then
            if current == short then
                -- Leave through Bazaar and Back; travel resumes from the Bazaar.
                if now() >= (self.nextHub or 0) then
                    local wait = beforeHubTravel()
                    if wait then self.status = wait; return end
                    self.nextHub = now() + 15000
                    mq.cmd('/alt act 331')
                end
                self.status = 'Leaving with Bazaar and Back to trigger the hum.'
                return
            end
            self.forceMap, mode = nil, 'map'
        end
        if current == short then
            self.phase = 'collect'
            return
        end
        launch(short, mode, current)
    end

    return self
end

return Hunter
