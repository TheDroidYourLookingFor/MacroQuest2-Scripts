local Return = {}

local function read(fn)
    local ok, value = pcall(fn)
    if ok then return value end
    return nil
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
local function rowText(list, row)
    if not row or row < 1 then return nil end
    return read(function() return list.List(string.format('%d,1', row))() end)
end

local function selected(list)
    return rowText(list, tonumber(read(function() return list.SelectedIndex() end)))
end

local function exactRow(list, name)
    local match
    local count = tonumber(read(function() return list.Items() end)) or 0
    for row = 1, count do
        if rowText(list, row) == name then
            if match then return nil end
            match = row
        end
    end
    return match
end

function Return.new(mq, options)
    local self = {status = 'Ready.'}
    local waypointCatalog
    local function window(name)
        return mq.TLO.Window(name)
    end
    local function open(wnd)
        return read(function() return wnd.Open() end) == true
    end
    local function notify(wnd, child, action)
        mq.cmd(string.format('/notify %s %s %s', wnd, child, action))
    end
    local function stage(trip, name, timeout)
        trip.phase, trip.deadline = name, mq.gettime() + timeout
        trip.phaseTimeout, trip.navProgress, trip.navPausedAt = timeout, nil, nil
        trip.nextPoll = mq.gettime() + 250
    end

    local function releaseHeldKey(trip)
        if trip.heldKey then mq.cmd('/keypress ' .. trip.heldKey); trip.heldKey = nil end
    end

    function self:cancel(reason)
        if not self.trip then return end
        releaseHeldKey(self.trip)
        if self.trip.ownsNav and (options.navActive() or (options.navPaused and options.navPaused())) then
            mq.cmd('/nav stop')
        end
        local travel = self.trip.travel
        if self.trip.forward then mq.cmd('/keypress forward') end
        self.trip = nil
        self.status = reason or 'Return cancelled.'
        if travel then travel.finish(false, self.status) end
        options.message('warn', self.status)
    end

    local function nextMapApproach(trip, door)
        if not trip.triedMapDoor then
            trip.triedMapDoor = true
            if read(function() return mq.TLO.Navigation.PathExists('door')() end) ~= false then
                return 'door distance=12'
            end
        end
        if not trip.mapApproaches then
            local x = tonumber(read(function() return door.X() end))
            local y = tonumber(read(function() return door.Y() end))
            local z = tonumber(read(function() return door.Z() end))
            if not x or not y or not z then return end

            trip.mapApproaches = {}
            for _, height in ipairs({-3, 0, -6}) do
                for index = 0, 7 do
                    local angle = index * math.pi / 4
                    local point = string.format('locxyz %.3f %.3f %.3f',
                        x + 10 * math.cos(angle), y + 10 * math.sin(angle), z + height)
                    trip.mapApproaches[#trip.mapApproaches + 1] = point
                end
            end
            trip.mapApproachIndex = 1
        end
        for index = trip.mapApproachIndex, #trip.mapApproaches do
            trip.mapApproachIndex = index + 1
            local point = trip.mapApproaches[index]
            if read(function() return mq.TLO.Navigation.PathExists(point)() end) == true then
                return point .. ' distance=2'
            end
        end
    end

    -- MQ2Nav can keep running into objects missing from its mesh (Bazaar stall clutter).
    -- Jump first; if still stuck, back off, sidestep (alternating) and route again.
    local function unstickMapWalk(trip, now)
        local function hold(key, duration)
            trip.heldKey, trip.heldUntil = key, now + duration
            mq.cmd('/keypress ' .. key .. ' hold')
        end
        if trip.heldKey then
            if now < trip.heldUntil then return true end
            local released = trip.heldKey
            releaseHeldKey(trip)
            if released == 'back' then
                hold(trip.stuckCount % 2 == 0 and 'strafe_left' or 'strafe_right', 900)
            else
                trip.nextNavRetry = 0
            end
            return true
        end
        local me = mq.TLO.Me
        local x = tonumber(read(function() return me.X() end))
        local y = tonumber(read(function() return me.Y() end))
        if not options.navActive() or (options.navPaused and options.navPaused()) or not x or not y then
            trip.stuckAt = nil
            return false
        end
        if not trip.stuckAt or (x - trip.stuckX) ^ 2 + (y - trip.stuckY) ^ 2 > 9 then
            trip.stuckX, trip.stuckY, trip.stuckAt = x, y, now
            return false
        end
        if now - trip.stuckAt < 2500 or (trip.stuckCount or 0) >= 5 then return false end
        trip.stuckCount, trip.stuckAt = (trip.stuckCount or 0) + 1, nil
        self.status = 'Stuck on the way to the Magic Map. Getting unstuck.'
        if trip.stuckCount == 1 then
            mq.cmd('/keypress jump')
        else
            mq.cmd('/nav stop')
            trip.ownsNav = nil
            hold('back', 600)
        end
        return true
    end

    local startTravelWalk, recoverTravelCrossing

    -- One use of Bazaar and Back can be interrupted or ignored, so try up to three times.
    local function retryHubTravel(trip, now)
        trip.hubRetryAt = trip.hubRetryAt or (now + 15000)
        if now < trip.hubRetryAt or (trip.hubTries or 1) >= 3 then return end
        local command = trip.hubCommand
        if not command or command == '' then command = '/alt act 331' end
        local me = mq.TLO.Me
        if read(function() return me.Moving() end) == true then return end
        if (tonumber(read(function() return me.Casting.ID() end)) or 0) > 0 then return end
        if trip.beforeHubTravel then
            local wait = trip.beforeHubTravel()
            if wait then self.status = wait; return end
        end
        if read(function() return me.Sitting() end) == true then mq.cmd('/stand') end
        trip.hubTries, trip.hubRetryAt = (trip.hubTries or 1) + 1, now + 15000
        stage(trip, 'bazaar', 45000)
        self.status = string.format('Traveling to the Bazaar Magic Map (try %d of 3).', trip.hubTries)
        if options.onBazaarAA then options.onBazaarAA() end
        mq.cmd(command)
    end

    local function bazaarStairPosition()
        local me = mq.TLO.Me
        return tonumber(read(function() return me.X() end)),
            tonumber(read(function() return me.Y() end)),
            tonumber(read(function() return me.Z() end))
    end

    function self:beginTravel(destination, finish, hubCommand, beforeHubTravel, beforeHubRetry)
        if self.trip or options.navActive() or (options.navPaused and options.navPaused()) then return false end
        local wnd = window('WaypointsWnd')
        local short = read(function() return mq.TLO.Zone.ShortName() end)
        local atBazaar = short == 'bazaar'
        local onFoot = short ~= nil and short == destination.startOnFoot
        local mapOpen = open(wnd)
        if not onFoot and short and not atBazaar and not mapOpen and destination.walkPath and destination.route then
            local path = destination.walkPath()
            -- Unconfirmed backup connections never replace the Magic Map.
            onFoot = path ~= nil and #path == 1 and not path[1].extra
        end
        if not onFoot and not mapOpen and not atBazaar and hubCommand == '' then
            return false, 'Set your RatQuest Bazaar travel command in the Epic Farm Travel tab.'
        end
        if not onFoot and not mapOpen and not atBazaar and options.clearAttackers and options.clearAttackers() then
            return false, 'Killing attackers before Bazaar and Back.', true
        end
        if not onFoot and not mapOpen and not atBazaar and beforeHubTravel then
            local wait = beforeHubTravel()
            if wait then return false, wait, true end
        end
        local trip = {
            travel = {arrived = destination.arrived, finish = finish, names = destination.names,
                rank = destination.rank, route = destination.route, stableWaypoints = destination.stableWaypoints,
                crossingApproach = destination.crossingApproach},
            mapStarted = not onFoot,
            continent = destination.continent, waypoint = destination.names[1], hubCommand = hubCommand, beforeHubTravel = beforeHubRetry or beforeHubTravel,
        }
        self.trip = trip
        if onFoot then
            stage(trip, 'walkStart', 30000)
            self.status = 'Preparing to walk to the entrance.'
        elseif mapOpen then
            stage(trip, 'waypoint', destination.rank and 35000 or 12000)
            self.status = 'Selecting ' .. trip.waypoint .. '.'
        elseif atBazaar then
            stage(trip, 'door', 20000)
            mq.cmd('/doortarget IT20015')
            self.status = 'Locating the Bazaar Magic Map.'
        else
            stage(trip, 'bazaar', 45000)
            mq.cmd(hubCommand)
            self.status = 'Traveling to the Bazaar Magic Map.'
        end
        return true
    end

    function self:begin(zone, mythicTitle, checkpoint, epicFarm, recoverStuck)
        local settings = options.settings()
        if self.trip or (not settings.enabled and not recoverStuck) then return false end
        local _, instance = tostring(zone):match('^(%d+):(%d+)$')
        local inInstance = instance and tonumber(instance) > 0
        if not inInstance and not epicFarm and not recoverStuck then
            self.status = 'Expedition return requires an active instance.'
            options.message('warn', self.status)
            return false
        end
        if inInstance then
            self.lastDestination = {zone = zone, mythicTitle = mythicTitle, checkpoint = checkpoint, epicFarm = epicFarm}
            settings.lastReturn = {zone = zone, mythicTitle = mythicTitle, epicFarm = epicFarm}
            options.dirty()
        end
        self.trip = {
            zone = zone,
            needsEcho = inInstance,
            epicOpenWorld = (not inInstance and epicFarm == true) or nil,
            stuckOpenWorld = recoverStuck and not inInstance,
            waypoint = inInstance and 'Expedition' or 'Epic Farm',
            mythicTitle = mythicTitle,
            checkpoint = checkpoint,
            epicFarm = epicFarm,
        }
        self.trip.recoverStuck = recoverStuck
        if recoverStuck then
            stage(self.trip, 'expeditionHub', 150000)
            self.status = 'Recovering the active Crawl through the Bazaar.'
        else
            stage(self.trip, 'respawn', 90000)
            self.status = 'Waiting for the Bind Location respawn option.'
        end
        return true
    end

    function self:beginAssignedCrawl(title, stillAssigned, expectedArrival)
        if self.trip or not options.expedition then return false end
        local trip = {needsEcho = true, mythicTitle = title, waypoint = 'Assigned Expedition',
            stillAssigned = stillAssigned, expectedArrival = expectedArrival}
        self.trip = trip
        if read(function() return mq.TLO.Zone.ShortName() end) == 'bazaar' then
            if open(window('WaypointsWnd')) then
                stage(trip, 'waypoint', 45000)
            else
                stage(trip, 'door', 45000)
                mq.cmd('/doortarget IT20015')
            end
        else
            stage(trip, 'expeditionHub', 150000)
        end
        self.status = 'Returning to the assigned Crawl via Travel to Expedition.'
        return true
    end

    function self:retryDestination()
        local previous = self.lastDestination or options.settings().lastReturn
        local instance = type(previous) == 'table' and tostring(previous.zone):match('^%d+:(%d+)$')
        if instance and tonumber(instance) > 0 then return previous end
    end

    function self:retryAvailable(zone)
        local previous = self:retryDestination()
        return not self.trip and previous ~= nil and zone ~= nil and zone ~= previous.zone
            and options.settings().enabled and options.canRetry()
    end

    function self:retry(zone)
        if not self:retryAvailable(zone) then return false end
        local previous = self:retryDestination()
        if not self:begin(previous.zone, previous.mythicTitle, previous.checkpoint, previous.epicFarm) then return false end
        self.status = 'Retrying expedition return.'
        return true
    end

    function self:zoning()
        local trip = self.trip
        if not trip then return end
        if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
        if trip.phase == 'arrive' or trip.phase == 'expedition' then trip.sawZoning = true end
        if trip.phase == 'respawn' then trip.sawRespawnZoning = true end
    end

    local function ensureSoloAutoAcceptMap(trip, wnd, label)
        local groupChecked = read(function() return wnd.Child('GroupCheckbox').Checked() end) ~= false
        local autoChecked = read(function() return wnd.Child('AutoAcceptCheckbox').Checked() end) == true
        if not groupChecked and autoChecked then return true end
        if not trip.fixedMapFlags then
            trip.fixedMapFlags = true
            if groupChecked then notify('WaypointsWnd', 'GroupCheckbox', 'leftmouseup') end
            if not autoChecked then notify('WaypointsWnd', 'AutoAcceptCheckbox', 'leftmouseup') end
            self.status = 'Configuring Attune the Map (Port Group off, Auto-Confirm on).'
            return false
        end
        self:cancel(label .. ' needs Port Group off and Auto-Confirm on in Attune the Map.')
        return false
    end

    local function waypointSig(waypoints)
        local n = tonumber(read(function() return waypoints.Items() end)) or 0
        return string.format('%d:%s:%s', n, tostring(rowText(waypoints, 1) or ''), tostring(rowText(waypoints, n) or ''))
    end

    function self:preflightWaypoint(destination)
        if not waypointCatalog or not destination.rank then return nil, 'Magic Map availability not yet checked' end
        local current = read(function() return mq.TLO.Zone.ShortName() end)
        local unverified
        for _, entry in ipairs(waypointCatalog) do
            local short, hops = destination.rank(entry.label)
            if hops and short ~= current then
                if entry.locked == false then return true, 'Unlocked Magic Map waypoint: ' .. entry.label end
                if entry.locked == nil then unverified = entry.label end
            end
        end
        if unverified then return nil, 'Waypoint unlock unverified: ' .. unverified end
        return false, 'No unlocked Magic Map waypoint in the cached scan'
    end

    local function rankWaypointCatalog(trip, catalog)
        local travel = trip.travel
        local current = read(function() return mq.TLO.Zone.ShortName() end)
        local candidates = {}
        for _, entry in ipairs(catalog) do
            local short, hops = travel.rank(entry.label)
            if hops and short ~= current and not (travel.stableWaypoints and entry.locked) then
                candidates[#candidates + 1] = {
                    continent = entry.continent, continentLabel = entry.continentLabel,
                    row = entry.row, label = entry.label, hops = hops, entry = entry,
                }
            end
        end
        table.sort(candidates, function(a, b)
            if a.hops ~= b.hops then return a.hops < b.hops end
            if a.continent ~= b.continent then return a.continent < b.continent end
            return a.row < b.row
        end)
        travel.candidates, travel.candidateIndex = candidates, 1
        stage(trip, 'waypoint', 45000)
        self.status = 'Checking waypoints with the fewest crossings.'
    end

    local function refreshWaypointCatalog(trip)
        local travel = trip.travel
        if not travel.usedWaypointCache or travel.stableWaypoints then return false end
        waypointCatalog = nil
        travel.usedWaypointCache = nil
        travel.candidates, travel.candidateIndex, travel.catalogRows = nil, nil, nil
        travel.selectWaitUntil = nil
        stage(trip, 'waypoint', 35000)
        self.status = 'Refreshing the Magic Map waypoint cache.'
        return true
    end

    local function waypointName(label)
        return type(label) == 'string' and label:gsub('%s*%[Current Zone%]$', '') or nil
    end

    local function scanTravelWaypoints(trip, wnd, zone)
        local continents, waypoints = wnd.Child('ContinentsList'), wnd.Child('WaypointsList')
        local travel = trip.travel
        if not travel.candidateIndex and not travel.catalogRows then
            if waypointCatalog then
                travel.usedWaypointCache = true
                rankWaypointCatalog(trip, waypointCatalog)
            else
                travel.catalogRows, travel.continentIndex = {}, 1
            end
        end
        if not travel.candidateIndex then
            local count = tonumber(read(function() return continents.Items() end)) or 0
            if count == 0 then return end
            local ci = travel.continentIndex
            if ci <= count then
                if tonumber(read(function() return continents.SelectedIndex() end)) ~= ci then
                    travel.scanPrevSig = waypointSig(waypoints)
                    travel.scanWaitUntil = mq.gettime() + 750
                    notify('WaypointsWnd', 'ContinentsList', 'listselect ' .. ci)
                    return
                end
                if travel.scanWaitUntil and mq.gettime() < travel.scanWaitUntil then
                    local items = tonumber(read(function() return waypoints.Items() end)) or 0
                    if items == 0 or waypointSig(waypoints) == travel.scanPrevSig then return end
                end
                travel.scanWaitUntil, travel.scanPrevSig = nil, nil
                local continentLabel = rowText(continents, ci)
                for wi = 1, tonumber(read(function() return waypoints.Items() end)) or 0 do
                    local label = waypointName(rowText(waypoints, wi))
                    if label and label ~= '' and label ~= 'NULL' then
                        travel.catalogRows[#travel.catalogRows + 1] = {
                            continent = ci, continentLabel = continentLabel, row = wi, label = label,
                            locked = waypointLocked(mq, wi),
                        }
                    end
                end
                travel.continentIndex = ci + 1
                return
            end
            if #travel.catalogRows > 0 then waypointCatalog = travel.catalogRows end
            rankWaypointCatalog(trip, travel.catalogRows)
            return
        end

        local candidate = travel.candidates[travel.candidateIndex]
        if not candidate then
            if refreshWaypointCatalog(trip) then return end
            self:cancel('No unlocked Magic Map waypoint has a mapped route to the destination.')
            return
        end
        if candidate.continentLabel and rowText(continents, candidate.continent) ~= candidate.continentLabel then
            if not refreshWaypointCatalog(trip) then travel.candidateIndex = travel.candidateIndex + 1 end
            return
        end
        if tonumber(read(function() return continents.SelectedIndex() end)) ~= candidate.continent then
            travel.selectWaitUntil = mq.gettime() + 1500
            notify('WaypointsWnd', 'ContinentsList', 'listselect ' .. candidate.continent)
            return
        end
        if waypointName(rowText(waypoints, candidate.row)) ~= candidate.label then
            if mq.gettime() < (travel.selectWaitUntil or 0) then return end
            if refreshWaypointCatalog(trip) then return end
            local found = exactRow(waypoints, candidate.label)
            if found then
                candidate.row = found
                candidate.entry.row = found
            else
                travel.selectWaitUntil = nil
                travel.candidateIndex = travel.candidateIndex + 1
                return
            end
        end
        travel.selectWaitUntil = nil
        candidate.entry.locked = waypointLocked(mq, candidate.row)
        if candidate.entry.locked then
            travel.candidateIndex = travel.candidateIndex + 1
            return
        end
        if tonumber(read(function() return waypoints.SelectedIndex() end)) ~= candidate.row then
            notify('WaypointsWnd', 'WaypointsList', 'listselect ' .. candidate.row)
            return
        end
        if read(function() return wnd.Child('SelectedWaypointButton').Enabled() end) ~= true then
            travel.candidateIndex = travel.candidateIndex + 1
            return
        end
        trip.departureZone, trip.sawZoning = zone, nil
        trip.departureCheck = mq.gettime() + 12000
        stage(trip, 'arrive', 90000)
        self.status = 'Traveling via ' .. candidate.label .. '.'
        notify('WaypointsWnd', 'SelectedWaypointButton', 'leftmouseup')
    end

    recoverTravelCrossing = function(trip, reason, unreachable)
        if not trip.travel.crossingApproach then self:cancel(reason); return false end
        if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
        if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
        trip.ownsNav = nil
        local edge = trip.walkEdge
        trip.walkRetries = trip.walkRetries or {}
        trip.walkBlocked = trip.walkBlocked or {}
        if edge then
            local attempts = (trip.walkRetries[edge] or 0) + 1
            trip.walkRetries[edge] = attempts
            if unreachable or attempts >= 2 then trip.walkBlocked[edge] = true end
            trip.walkEdge = nil
            stage(trip, 'walkStart', 30000)
            self.status = (trip.walkBlocked[edge] and 'Trying another exit. ' or 'Retrying crossing. ') .. reason
            options.message('warn', self.status)
            return true
        end
        if not trip.mapStarted and trip.hubCommand and trip.hubCommand ~= '' then
            trip.mapStarted = true
            stage(trip, 'expeditionHub', 150000)
            self.status = 'No usable overland crossing. Trying the Bazaar Magic Map.'
            options.message('warn', self.status)
            return true
        end
        self:cancel(reason)
        return false
    end

    startTravelWalk = function(trip, zone)
        local edge = trip.travel.route and trip.travel.route(trip.walkBlocked)
        if not edge then
            recoverTravelCrossing(trip, 'No mapped route from the arrival zone to the destination.')
            return
        end
        if options.navActive() or (options.navPaused and options.navPaused()) then
            self:cancel('Epic travel found another navigation route active.')
            return
        end
        if edge.switch then
            trip.walkEdge, trip.walkOrigin = edge, zone
            self.status = 'Targeting the entrance orb to ' .. edge[2] .. '.'
            stage(trip, 'entrance', 5000)
            mq.cmd('/doortarget ' .. (edge.switchId and ('id ' .. edge.switchId) or edge.switch))
            return
        end
        if edge.door then
            trip.walkEdge, trip.walkOrigin = edge, zone
            self.status = 'Targeting the door to ' .. edge[2] .. '.'
            stage(trip, 'entrance', 5000)
            mq.cmd('/doortarget id ' .. edge.door)
            return
        end
        local navX, navY, navZ, navDist = edge[3], edge[4], edge[5], 2
        if trip.travel.crossingApproach then
            navX, navY, navZ, navDist = trip.travel.crossingApproach(edge, function(command)
                return read(function() return mq.TLO.Navigation.PathExists(command)() end)
            end)
        elseif edge.zx and edge.zy and edge.zz then
            local zCmd = string.format('locxyz %.3f %.3f %.3f', edge.zx, edge.zy, edge.zz)
            if read(function() return mq.TLO.Navigation.MeshLoaded() end) ~= false
                and read(function() return mq.TLO.Navigation.PathExists(zCmd)() end) == true then
                navX, navY, navZ, navDist = edge.zx, edge.zy, edge.zz, 1
            end
        end
        local cmd = string.format('locxyz %.3f %.3f %.3f', navX, navY, navZ)
        if read(function() return mq.TLO.Navigation.MeshLoaded() end) == false
            or read(function() return mq.TLO.Navigation.PathExists(cmd)() end) == false then
            trip.walkEdge = edge
            recoverTravelCrossing(trip, 'MQ2Nav cannot reach the mapped exit to ' .. edge[2] .. '.', true)
            return
        end
        trip.walkEdge, trip.walkOrigin, trip.ownsNav = edge, zone, true
        trip.navGoalX, trip.navGoalY, trip.navGoalZ = navX, navY, navZ
        local startX = read(function() return mq.TLO.Me.X() end)
        local startY = read(function() return mq.TLO.Me.Y() end)
        trip.approachX = startX and tonumber(startX) or nil
        trip.approachY = startY and tonumber(startY) or nil
        stage(trip, 'walk', 180000)
        trip.nextPoll = mq.gettime() + 1000
        self.status = 'Walking to the entrance to ' .. edge[2] .. '.'
        mq.cmd(string.format('/nav %s distance=%d', cmd, navDist))
    end

    function self:pulse(dead, zone)
        local trip = self.trip
        if not trip then return false end
        if trip.phase == 'bazaarStairs' and (dead
            or read(function() return mq.TLO.Zone.ShortName() end) ~= 'bazaar' or options.inDanger()) then
            self:cancel('Stopped walking the Bazaar stairs after an interruption.')
            return false
        end
        if not trip.travel and not trip.recoverStuck and not trip.expectedArrival and not options.settings().enabled then
            self:cancel()
            return false
        end
        local now = mq.gettime()
        -- Bazaar and Back fails under attack: hand control back so they can be killed first.
        if not dead and (trip.phase == 'bazaar' or trip.phase == 'expeditionHub')
            and read(function() return mq.TLO.Zone.ShortName() end) ~= 'bazaar'
            and options.clearAttackers and options.clearAttackers() then
            stage(trip, trip.phase, 45000)
            trip.resendHub = trip.phase == 'bazaar' or nil
            self.status = 'Killing attackers before Bazaar and Back.'
            return false
        end
        if trip.ownsNav then
            local progress = trip.navProgress
            if options.navPaused and options.navPaused() then
                trip.navPausedAt = trip.navPausedAt or now
                return true
            end
            if trip.navPausedAt then
                trip.deadline = trip.deadline + now - trip.navPausedAt
                trip.navPausedAt = nil
            end
            if options.navActive() then
                local x, y, z = bazaarStairPosition()
                if x and y and z and (not progress
                    or (x - progress[1])^2 + (y - progress[2])^2 + (z - progress[3])^2 >= 1) then
                    trip.navProgress = {x, y, z}
                    trip.deadline = now + (trip.phaseTimeout or 45000)
                end
            end
        end
        if now >= trip.deadline then
            if trip.travel and trip.travel.crossingApproach and (trip.phase == 'walk' or trip.phase == 'cross' or trip.phase == 'entrance') then
                return recoverTravelCrossing(trip, 'No progress: ' .. self.status)
            end
            self:cancel('RatQuest return timed out. Last step: ' .. self.status)
            return false
        end
        if now < trip.nextPoll then return true end
        trip.nextPoll = now + 250

        if dead then
            releaseHeldKey(trip)
            trip.observedDead = true
            if trip.phase ~= 'respawn' or trip.respawnClicked then return true end
            local wnd = window('RespawnWnd')
            if not open(wnd) then return true end
            local list = wnd.Child('RW_OptionsList')
            local bind = exactRow(list, 'Bind Location')
            if not bind then return true end
            if selected(list) ~= 'Bind Location' then
                notify('RespawnWnd', 'RW_OptionsList', 'listselect ' .. bind)
            elseif read(function() return wnd.Child('RW_SelectButton').Enabled() end) == true then
                trip.respawnClicked = true
                self.status = 'Respawning at Bind Location.'
                notify('RespawnWnd', 'RW_SelectButton', 'leftmouseup')
            end
            return true
        end
        if not zone then return true end
        if trip.heldKey and trip.phase ~= 'navigate' then releaseHeldKey(trip) end
        -- Complete destination arrival immediately even if a hostile zone-in mob aggros on arrival (e.g. Plane of Fear).
        if trip.travel and trip.phase == 'arrive' and zone ~= trip.departureZone and trip.travel.arrived() then
            self.trip = nil
            self.status = 'Arrived at ' .. tostring(trip.waypoint or 'destination') .. '.'
            trip.travel.finish(true, self.status)
            return false
        elseif trip.travel and (trip.phase == 'walk' or trip.phase == 'cross' or trip.phase == 'entrance')
            and zone ~= trip.walkOrigin and trip.travel.arrived() then
            if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
            if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
            trip.ownsNav = nil
            self.trip = nil
            self.status = 'Reached the epic destination.'
            trip.travel.finish(true, self.status)
            return false
        end

        -- Travel never pauses for combat: zoning is the fastest way out.
        if trip.phase == 'walkStart' then
            startTravelWalk(trip, zone)
            return self.trip ~= nil
        end

        if trip.phase == 'expeditionHub' then
            if trip.travel and trip.beforeHubTravel then
                local waiting = trip.beforeHubTravel()
                if waiting then self.status = waiting; return true end
            end
            stage(trip, 'bazaar', 45000)
            self.status = 'Traveling to the Bazaar Magic Map.'
            if options.onBazaarAA then options.onBazaarAA() end
            mq.cmd(trip.hubCommand or '/alt act 331')
            return true
        end

        if trip.phase == 'stuckBack' then
            if zone == trip.zone then
                stage(trip, 'resume', 30000)
                self.status = 'Back in the original Hunt zone.'
            elseif read(function() return mq.TLO.Zone.ShortName() end) ~= 'bazaar' then
                self:cancel('Bazaar and Back returned outside the original Hunt zone.')
                return false
            elseif now >= (trip.nextBack or 0) then
                trip.nextBack = now + 15000
                if options.onBazaarAA then options.onBazaarAA() end
                mq.cmd('/alt act 331')
            end
            return true
        end

        if trip.phase == 'bazaar' then
            if read(function() return mq.TLO.Zone.ShortName() end) == 'bazaar' then
                if trip.stuckOpenWorld then
                    stage(trip, 'stuckBack', 90000)
                    self.status = 'Using Bazaar and Back to return to the Hunt zone.'
                    return true
                end
                stage(trip, 'door', 20000)
                mq.cmd('/doortarget IT20015')
                self.status = 'Locating the Bazaar Magic Map.'
            else
                if trip.resendHub then
                    -- The interrupted use does not count against the three tries.
                    trip.resendHub, trip.hubRetryAt = nil, now
                    trip.hubTries = (trip.hubTries or 1) - 1
                end
                retryHubTravel(trip, now)
            end
            return true
        end

        if trip.phase == 'respawn' then
            if trip.epicOpenWorld then
                if trip.observedDead or trip.sawRespawnZoning or zone ~= trip.zone then
                    self.trip = nil
                    if options.resume(zone, nil, nil, nil, true) then
                        self.status = 'Respawned at bind. Resuming Epic Farm travel.'
                        options.message('success', self.status)
                    else
                        self.status = 'Respawned at bind, but Epic Farm could not resume.'
                        options.message('warn', self.status)
                    end
                    return false
                end
                return true
            end
            if zone == trip.zone then
                if trip.observedDead or trip.sawRespawnZoning then
                    stage(trip, 'resume', 30000)
                    self.status = 'Back in the original zone. Checking Hunt objectives.'
                end
                return true
            end
            if open(window('WaypointsWnd')) then
                stage(trip, 'waypoint', 20000)
                self.status = 'Checking Travel to Expedition.'
                return true
            end
            if read(function() return mq.TLO.Zone.ShortName() end) ~= 'bazaar' then
                stage(trip, 'expeditionHub', 150000)
                self.status = 'Waiting for Bazaar and Back.'
                return true
            end
            self.status = 'Locating the Magic Map door.'
            stage(trip, 'door', 20000)
            trip.nextDoorTarget = now + 750
            mq.cmd('/doortarget IT20015')
            options.message('info', self.status)
            return true
        end

        local wnd = window('WaypointsWnd')
        if trip.phase == 'bazaarStairs' then
            local x, y, z = bazaarStairPosition()
            if open(wnd) or (y and y <= -216 and z and z > -5) then
                mq.cmd('/keypress forward')
                trip.forward = nil
                trip.triedMapDoor, trip.mapApproaches, trip.nextNavRetry = nil, nil, nil
                stage(trip, 'door', 15000)
            elseif not x or not y or x < -187 or x > -163 or y > -142 then
                self:cancel('Left the Bazaar stair approach before reaching the landing.')
                return false
            end
        elseif trip.phase == 'door' or trip.phase == 'navigate' or trip.phase == 'open' then
            if open(wnd) then
                releaseHeldKey(trip)
                if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
                trip.ownsNav = nil
                stage(trip, 'waypoint', trip.travel and trip.travel.rank and 35000 or 15000)
                self.status = 'Selecting the saved waypoint.'
                return true
            end
            local door = mq.TLO.DoorTarget
            local name = read(function() return door.Name() end)
            if type(name) ~= 'string' or name:upper() ~= 'IT20015' then
                if now >= (trip.nextDoorTarget or 0) then
                    trip.nextDoorTarget = now + 750
                    mq.cmd('/doortarget IT20015')
                end
                return true
            end
            local distance = tonumber(read(function() return door.Distance3D() end))
            if trip.phase == 'open' then
                if distance and distance <= 18 and trip.doorClicks < 3 and now >= trip.nextClick then
                    trip.doorClicks = trip.doorClicks + 1
                    trip.nextClick = now + 1500
                    mq.cmd('/click left door')
                end
                return true
            end
            if distance and distance <= 18 then
                releaseHeldKey(trip)
                if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
                trip.ownsNav = nil
                if read(function() return mq.TLO.Me.Sitting() end) == true then mq.cmd('/stand') end
                stage(trip, 'open', 10000)
                trip.doorClicks, trip.nextClick = 1, now + 1500
                self.status = 'Opening the Magic Map.'
                mq.cmd('/click left door')
            elseif trip.phase == 'navigate' and unstickMapWalk(trip, now) then
                return true
            elseif trip.phase == 'door' or (not options.navActive() and now >= (trip.nextNavRetry or 0)) then
                if trip.phase == 'door' and options.navActive() then
                    self:cancel('RatQuest return found another navigation route active.')
                    return false
                end
                if read(function() return mq.TLO.Me.Sitting() end) == true then mq.cmd('/stand') end
                if trip.phase == 'door' then stage(trip, 'navigate', 45000) end
                if options.navPaused and options.navPaused() then return true end
                local approach = nextMapApproach(trip, door)
                if not approach then
                    local x, y, z = bazaarStairPosition()
                    -- MeshGenerator displays these stair coordinates in Y, X, Z order.
                    if not trip.triedBazaarStairs and read(function() return mq.TLO.Zone.ShortName() end) == 'bazaar'
                        and x and x >= -187 and x <= -163 and y and y >= -216 and y <= -145
                        and z and z >= -25 and z <= 15 then
                        trip.triedBazaarStairs, trip.forward, trip.ownsNav = true, true, nil
                        stage(trip, 'bazaarStairs', 8000)
                        self.status = 'Walking up the Bazaar stairs.'
                        mq.cmd('/face fast nolook loc -222,-173')
                        mq.cmd('/keypress forward hold')
                        return true
                    end
                    self:cancel('MQ2Nav cannot reach the Bazaar Magic Map or nearby click range.')
                    return false
                end
                trip.nextNavRetry = now + 3000
                self.status = 'Approaching the Bazaar Magic Map.'
                trip.ownsNav = true
                mq.cmd('/nav ' .. approach)
            end
        elseif trip.phase == 'waypoint' and open(wnd) then
            if trip.travel and trip.travel.rank then
                if not ensureSoloAutoAcceptMap(trip, wnd, 'Epic travel') then
                    return self.trip ~= nil
                end
                scanTravelWaypoints(trip, wnd, zone)
                return self.trip ~= nil
            end
            if not trip.travel then
                if trip.stillAssigned and not trip.stillAssigned() then
                    self.status = 'Waiting for the assigned expedition to be confirmed.'
                    return true
                end
                if trip.expectedArrival and not ensureSoloAutoAcceptMap(trip, wnd, 'Expedition return') then
                    return self.trip ~= nil
                end
                if options.expedition and options.expedition.tryTravel(mq, wnd, trip) then
                    trip.departureZone = zone
                    stage(trip, 'expedition', 90000)
                    self.status = 'Waiting for expedition arrival.'
                else
                    self.status = 'Travel to Expedition is unavailable. Check the expedition, Port Group and Auto-Confirm.'
                end
                return true
            end
            local continents, waypoints = wnd.Child('ContinentsList'), wnd.Child('WaypointsList')
            local continent = exactRow(continents, trip.continent)
            if not continent then return true end
            if selected(continents) ~= trip.continent then
                notify('WaypointsWnd', 'ContinentsList', 'listselect ' .. continent)
                return true
            end
            local waypoint = exactRow(waypoints, trip.waypoint)
            if trip.travel and not waypoint then
                for _, name in ipairs(trip.travel.names) do
                    waypoint = exactRow(waypoints, name)
                    if waypoint then trip.waypoint = name; break end
                end
            end
            if not waypoint then
                if trip.travel then self.status = 'Waypoint not listed: ' .. trip.waypoint .. '.' end
                return true
            end
            if waypointLocked(mq, waypoint) then
                self.status = 'Waypoint not learned: ' .. trip.waypoint .. '.'
                return true
            end
            if selected(waypoints) ~= trip.waypoint then
                notify('WaypointsWnd', 'WaypointsList', 'listselect ' .. waypoint)
                return true
            end
            if not ensureSoloAutoAcceptMap(trip, wnd, 'RatQuest return') then
                return self.trip ~= nil
            end
            if read(function() return wnd.Child('SelectedWaypointButton').Enabled() end) ~= true then
                if trip.travel then self.status = 'Waypoint unavailable or not learned: ' .. trip.waypoint .. '.' end
                return true
            end
            trip.departureZone = zone
            stage(trip, 'arrive', 90000)
            self.status = 'Waiting for waypoint arrival.'
            notify('WaypointsWnd', 'SelectedWaypointButton', 'leftmouseup')
        elseif trip.phase == 'expedition' then
            local arrived = zone == trip.zone or
                (trip.expectedArrival and zone ~= trip.departureZone and trip.expectedArrival(zone))
            if arrived then
                trip.zone = zone
                stage(trip, 'resume', 30000)
                self.status = 'Expedition reached the original instance.'
            elseif not trip.expectedArrival and zone ~= trip.departureZone then
                self:cancel('Travel to Expedition arrived outside the original Hunt instance.')
                return false
            end
        elseif trip.phase == 'arrive' and trip.travel and trip.travel.rank and not trip.sawZoning
            and zone == trip.departureZone and now >= trip.departureCheck then
            trip.travel.candidateIndex = trip.travel.candidateIndex + 1
            if not trip.travel.candidates[trip.travel.candidateIndex] and (not trip.travel.usedWaypointCache or trip.travel.stableWaypoints) then
                self:cancel('No unlocked Magic Map waypoint has a known walking route to the destination.')
                return false
            elseif open(wnd) then
                stage(trip, 'waypoint', 45000)
                self.status = 'Waypoint did not depart. Trying the next one.'
            elseif read(function() return mq.TLO.Zone.ShortName() end) == 'bazaar' then
                stage(trip, 'door', 45000)
                mq.cmd('/doortarget IT20015')
                trip.triedMapDoor, trip.mapApproaches, trip.mapApproachIndex = nil, nil, nil
                self.status = 'Reopening the Magic Map to try the next waypoint.'
            else
                self:cancel('The Magic Map closed before travel. Restart from the Bazaar to try the remaining waypoints.')
                return false
            end
        elseif trip.travel and (trip.phase == 'walk' or trip.phase == 'cross' or trip.phase == 'entrance') then
            if zone ~= trip.walkOrigin then
                if trip.forward then mq.cmd('/keypress forward'); trip.forward = nil end
                if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
                trip.ownsNav = nil
                if trip.travel.arrived() then
                    self.trip = nil
                    self.status = 'Reached the epic destination.'
                    trip.travel.finish(true, self.status)
                    return false
                end
                startTravelWalk(trip, zone)
                return self.trip ~= nil
            elseif trip.phase == 'entrance' and trip.walkEdge.stand then
                -- Click from a known standing spot instead of walking into the switch.
                local me, edge = mq.TLO.Me, trip.walkEdge
                local x, y = tonumber(read(function() return me.X() end)), tonumber(read(function() return me.Y() end))
                if not x or not y then return true end
                local paused = options.navPaused and options.navPaused()
                if (edge.stand[1] - x) ^ 2 + (edge.stand[2] - y) ^ 2 <= 64 then
                    if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
                    trip.ownsNav = nil
                    if now < (trip.nextClickAt or 0) then return true end
                    local name = tostring(read(function() return mq.TLO.DoorTarget.Name() end) or '')
                    if name:lower() ~= edge.switch:lower() then
                        mq.cmd('/doortarget id ' .. edge.switchId)
                        return true
                    end
                    if not trip.nextClickAt then stage(trip, 'entrance', 30000) end
                    trip.nextClickAt = now + 5000
                    self.status = 'Clicking the entrance to ' .. edge[2] .. '.'
                    mq.cmd('/click left door')
                elseif not trip.ownsNav and not options.navActive() and not paused then
                    trip.ownsNav, trip.nextClickAt = true, nil
                    self.status = 'Walking to the click spot for ' .. edge[2] .. '.'
                    stage(trip, 'entrance', 180000)
                    trip.nextPoll = now + 2000
                    mq.cmd(string.format('/nav locxyz %.3f %.3f %.3f distance=3',
                        edge.stand[1], edge.stand[2], edge.stand[3]))
                elseif trip.ownsNav and not options.navActive() and not paused then
                    -- Combat can interrupt the walk; try it again before giving up.
                    trip.standRetries = (trip.standRetries or 0) + 1
                    if trip.standRetries <= 3 then trip.ownsNav = nil; return true end
                    self:cancel('MQ2Nav stopped short of the click spot for ' .. edge[2] .. '.')
                    return false
                end
            elseif trip.phase == 'entrance' then
                local door = mq.TLO.DoorTarget
                local name = tostring(read(function() return door.Name() end) or '')
                local distance = tonumber(read(function() return door.Distance3D() end))
                local number = trip.walkEdge.door
                if number then
                    if tonumber(read(function() return door.ID() end)) ~= number then
                        mq.cmd('/doortarget id ' .. number)
                        return true
                    end
                    -- Never click a door that is not where the route data puts it.
                    local x = tonumber(read(function() return door.X() end))
                    local y = tonumber(read(function() return door.Y() end))
                    if not x or not y or not distance then return true end
                    if (x - trip.walkEdge[3]) ^ 2 + (y - trip.walkEdge[4]) ^ 2 > 3600 then
                        self:cancel('The door to ' .. trip.walkEdge[2] .. ' is not where expected.')
                        return false
                    end
                elseif name:lower() ~= trip.walkEdge.switch:lower() or not distance then
                    return true
                end
                if distance <= 18 then
                    if trip.ownsNav and options.navActive() then mq.cmd('/nav stop') end
                    trip.ownsNav = nil
                    self.status = 'Clicking the entrance orb to ' .. trip.walkEdge[2] .. '.'
                    stage(trip, 'cross', 30000)
                    mq.cmd('/click left door')
                elseif not trip.ownsNav and not options.navActive() and not (options.navPaused and options.navPaused()) then
                    trip.ownsNav = true
                    self.status = 'Navigating to the entrance orb to ' .. trip.walkEdge[2] .. '.'
                    stage(trip, 'entrance', 180000)
                    trip.nextPoll = now + 2000
                    mq.cmd('/nav door distance=12')
                elseif trip.ownsNav and not options.navActive() and not (options.navPaused and options.navPaused()) then
                    trip.standRetries = (trip.standRetries or 0) + 1
                    if trip.standRetries <= 3 then trip.ownsNav = nil; return true end
                    self:cancel('MQ2Nav stopped outside click range of the entrance orb to ' .. trip.walkEdge[2] .. '.')
                    return false
                end
            elseif trip.phase == 'walk' and options.navActive() then
                local me, edge = mq.TLO.Me, trip.walkEdge
                local x, y = tonumber(read(function() return me.X() end)), tonumber(read(function() return me.Y() end))
                if x and y then
                    local gx, gy = edge.zx or edge[3], edge.zy or edge[4]
                    local d2 = (gx - x) ^ 2 + (gy - y) ^ 2
                    if d2 >= 324 and d2 <= 8100 then
                        trip.approachX, trip.approachY = x, y
                    end
                end
            elseif trip.phase == 'walk' and not options.navActive() and not (options.navPaused and options.navPaused()) then
                local me, edge = mq.TLO.Me, trip.walkEdge
                local x, y, z = tonumber(read(function() return me.X() end)),
                    tonumber(read(function() return me.Y() end)), tonumber(read(function() return me.Z() end))
                if not x or not y or not z then return true end
                local gx = trip.navGoalX or edge[3]
                local gy = trip.navGoalY or edge[4]
                local gz = trip.navGoalZ or edge[5]
                local dx, dy, dz = gx - x, gy - y, gz - z
                if dx * dx + dy * dy > 2025 or math.abs(dz) > 95 then
                    if trip.travel.crossingApproach then
                        return recoverTravelCrossing(trip, 'MQ2Nav stopped before reaching the exit to ' .. edge[2] .. '.')
                    end
                    trip.walkRetries = (trip.walkRetries or 0) + 1
                    if trip.walkRetries <= 3 then
                        startTravelWalk(trip, zone)
                        return self.trip ~= nil
                    end
                    self:cancel('MQ2Nav stopped before reaching the exit to ' .. edge[2] .. '.')
                    return false
                end
                local zx, zy = edge.zx or edge[3], edge.zy or edge[4]
                local ux, uy
                if edge.zx and edge.zy and ((edge.zx - edge[3]) ^ 2 + (edge.zy - edge[4]) ^ 2 >= 9) then
                    local vx, vy = edge.zx - edge[3], edge.zy - edge[4]
                    local len = math.sqrt(vx * vx + vy * vy)
                    ux, uy = vx / len, vy / len
                elseif trip.approachX and trip.approachY and ((zx - trip.approachX) ^ 2 + (zy - trip.approachY) ^ 2 >= 9) then
                    local vx, vy = zx - trip.approachX, zy - trip.approachY
                    local len = math.sqrt(vx * vx + vy * vy)
                    ux, uy = vx / len, vy / len
                end
                local aimX, aimY
                if (zx - x) ^ 2 + (zy - y) ^ 2 >= 25 then
                    aimX = zx + (ux or 0) * 16
                    aimY = zy + (uy or 0) * 16
                elseif ux and uy then
                    aimX = zx + ux * 80
                    aimY = zy + uy * 80
                end
                if aimX and aimY then
                    mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', aimY, aimX))
                end
                trip.crossUX, trip.crossUY = ux, uy
                trip.crossZX, trip.crossZY = zx, zy
                trip.crossLastX, trip.crossLastY = x, y
                trip.crossCheckAt = now + 1500
                trip.crossNudge = 0
                trip.reaimedPastEdge = nil
                trip.forward = true
                self.status = 'Crossing the zone line into ' .. edge[2] .. '.'
                stage(trip, 'cross', 12000)
                mq.cmd('/keypress forward hold')
            elseif trip.phase == 'cross' then
                local me, edge = mq.TLO.Me, trip.walkEdge
                local x, y = tonumber(read(function() return me.X() end)), tonumber(read(function() return me.Y() end))
                local zx, zy = trip.crossZX or edge.zx or edge[3], trip.crossZY or edge.zy or edge[4]
                if x and y and not trip.reaimedPastEdge and trip.crossUX and trip.crossUY
                    and (zx - x) ^ 2 + (zy - y) ^ 2 < 25 then
                    trip.reaimedPastEdge = true
                    mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', zy + trip.crossUY * 80, zx + trip.crossUX * 80))
                end
                local sw = read(function() return mq.TLO.Switch('nearest') end)
                local swDist = sw and tonumber(read(function() return sw.Distance3D() end))
                if swDist and swDist <= 18 and read(function() return sw.Open() end) == false
                    and now >= (trip.nextCrossDoorAt or 0) then
                    trip.nextCrossDoorAt = now + 2500
                    mq.cmd('/doortarget')
                    mq.cmd('/click left door')
                end
                if read(function() return me.Moving() end) == false then
                    mq.cmd('/keypress forward hold')
                end
                if x and y and trip.crossLastX and trip.crossLastY and now >= (trip.crossCheckAt or 0) then
                    if (x - trip.crossLastX) ^ 2 + (y - trip.crossLastY) ^ 2 < 2.25 then
                        trip.crossNudge = (trip.crossNudge or 0) + 1
                        mq.cmd('/keypress jump')
                        if trip.crossUX and trip.crossUY and trip.crossNudge >= 2 then
                            local angle = ((trip.crossNudge % 2 == 0) and 1 or -1) * 0.32
                            local ca, sa = math.cos(angle), math.sin(angle)
                            local rx = trip.crossUX * ca - trip.crossUY * sa
                            local ry = trip.crossUX * sa + trip.crossUY * ca
                            mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', y + ry * 60, x + rx * 60))
                            mq.cmd('/keypress forward hold')
                        end
                    end
                    trip.crossLastX, trip.crossLastY = x, y
                    trip.crossCheckAt = now + 1500
                end
            end
        elseif trip.phase == 'arrive' and (zone ~= trip.departureZone or (not trip.travel and trip.sawZoning)) then
            if trip.travel then
                if trip.travel.arrived() then
                    self.trip = nil
                    self.status = 'Arrived at ' .. trip.waypoint .. '.'
                    trip.travel.finish(true, self.status)
                elseif trip.travel.route then
                    startTravelWalk(trip, zone)
                    return self.trip ~= nil
                else
                    self:cancel('Waypoint reached a different zone than expected: ' .. trip.waypoint .. '.')
                end
                return false
            end
        elseif trip.phase == 'resume' and zone == trip.zone then
            local ready, reason, terminal, crawl = options.readyToResume(trip.mythicTitle)
            if not ready then
                if terminal then
                    self:cancel(reason)
                    return false
                end
                self.status = reason
                trip.nextPoll = now + 750
                return true
            end
            self.trip = nil
            if options.resume(zone, trip.mythicTitle, trip.checkpoint, crawl, trip.epicFarm) then
                self.lastDestination = nil
                options.settings().lastReturn = nil
                options.dirty()
                self.status = 'Returned to ' .. trip.waypoint .. '. Hunt resumed.'
                options.message('success', self.status)
            else
                self.status = 'Returned to ' .. trip.waypoint .. '. Hunt could not resume.'
                options.message('warn', self.status)
            end
            return false
        end
        return true
    end

    return self
end

return Return
