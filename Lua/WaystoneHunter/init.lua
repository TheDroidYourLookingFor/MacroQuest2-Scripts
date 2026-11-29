-- /lua run WaystoneHunter          resumes where it left off
-- /wsh start|pause|skip|rescan|retry|status|stop
local mq = require('mq')
require('ImGui')

local function load(path)
    local chunk, err = loadfile(mq.luaDir .. '/' .. path)
    if not chunk then error('Waystone Hunter needs ' .. path .. ': ' .. tostring(err)) end
    return chunk()
end

local Hunter = load('WaystoneHunter/hunter.lua')
local data = load('GPS/zones.lua')
local server = tostring(mq.TLO.EverQuest.Server() or 'server'):gsub('%W', '')
local character = tostring(mq.TLO.Me.CleanName() or 'character'):gsub('%W', '')
local savePath = string.format('%s/WaystoneHunter_%s_%s.lua', mq.configDir, server, character)

local saved = {}
local chunk = loadfile(savePath)
if chunk then
    local ok, value = pcall(chunk)
    if ok and type(value) == 'table' then saved = value end
end

local function say(text) print('\at[Waystones]\ax ' .. text) end

local hunter = Hunter.new(mq, {
    planner = load('GPS/route.lua'),
    data = data,
    zoneGuide = mq.luaDir .. '/../resources/ZoneGuide.yaml',
    returnModule = load('DroidBot/ratquest_return.lua'),
    saved = saved,
    save = function() mq.pickle(savePath, saved) end,
    log = say,
    dump = function(lines)
        local file = io.open(mq.configDir .. '/WaystoneHunter_scan.txt', 'w')
        if file then file:write(table.concat(lines, '\n'), '\n'); file:close() end
    end,
})

mq.event('WshHint', '#*#a waystone hums with planar energy#*#', function(line) hunter:onHint(line) end, {keepLinks = true})
mq.event('WshCollected', 'This place seems familiar. You are sure to remember it later#*#', function() hunter:onCollected() end)
mq.event('WshKnown', "The hum has fallen silent. You already know this place's waystone#*#", function() hunter:onAlreadyKnown() end)
mq.event('WshClientVerification', '#*#The server could not verify your RatQuest client#*#', function()
    if hunter.running then hunter:pause('Paused: RatQuest could not verify the client.') end
end)

local open, running = true, true
local settingsOpen, queuedExpansion = false, nil
local commands = {
    start = function() hunter:start() end,
    pause = function() hunter:pause() end,
    skip = function() hunter:skip() end,
    rescan = function() hunter:rescan() end,
    retry = function() hunter:retryFailed() end,
    stop = function() hunter:pause('Stopped.'); running = false end,
    status = function()
        local pending, collected, failed = hunter:counts()
        say(string.format('%s  (missing %d, collected %d, failed %d)', hunter.status, pending, collected, failed))
    end,
}
-- UI buttons and the bind only queue; the main loop does the work.
local queued
mq.bind('/wsh', function(arg)
    arg = tostring(arg or ''):lower()
    if arg == '' then open = true elseif commands[arg] then queued = arg
    else say('Use /wsh start|pause|skip|rescan|retry|status|stop') end
end)

local colors = {
    background = {0.055, 0.071, 0.106, 1},
    panel = {0.080, 0.104, 0.150, 1},
    border = {0.18, 0.24, 0.34, 1},
    text = {0.90, 0.94, 0.99, 1},
    muted = {0.55, 0.65, 0.77, 1},
    accent = {0.29, 0.90, 0.83, 1},
    violet = {0.66, 0.63, 0.98, 1},
    warning = {1.00, 0.64, 0.49, 1},
}

local function colored(text, color)
    ImGui.PushStyleColor(ImGuiCol.Text, unpack(color))
    ImGui.TextUnformatted(text)
    ImGui.PopStyleColor()
end

local function drawQueue()
    local keys = {}
    for short, entry in pairs(saved.targets) do
        if hunter:zoneEnabled(short) and entry.status ~= 'collected' then keys[#keys + 1] = short end
    end
    table.sort(keys, function(a, b)
        if (a == saved.current) ~= (b == saved.current) then return a == saved.current end
        return saved.targets[a].label < saved.targets[b].label
    end)

    if ImGui.BeginChild('##waystoneQueue', 0, -ImGui.GetTextLineHeightWithSpacing() - 10, true) then
        if #keys == 0 then colored('No waypoints queued.', colors.muted) end
        for index, short in ipairs(keys) do
            local entry = saved.targets[short]
            if index > 1 then ImGui.Separator() end
            local active = saved.current == short and hunter.running
            local label = active and 'ACTIVE' or entry.status == 'failed' and 'FAILED' or 'QUEUED'
            colored(label, active and colors.accent or entry.status == 'failed' and colors.warning or colors.violet)
            ImGui.SameLine(68)
            ImGui.TextWrapped(entry.label)
            if entry.status == 'failed' and entry.reason then
                ImGui.PushStyleColor(ImGuiCol.Text, unpack(colors.muted))
                ImGui.TextWrapped(tostring(entry.reason))
                ImGui.PopStyleColor()
            end
        end
        if #saved.unmapped > 0 then
            if #keys > 0 then ImGui.Separator() end
            colored('Unmapped waypoints', colors.warning)
            for _, label in ipairs(saved.unmapped) do ImGui.TextWrapped(label) end
        end
    end
    ImGui.EndChild()
end

mq.imgui.init('WaystoneHunter', function()
    if not open then return end
    local styles = {
        {ImGuiCol.WindowBg, colors.background}, {ImGuiCol.ChildBg, colors.panel},
        {ImGuiCol.TitleBg, colors.panel}, {ImGuiCol.TitleBgActive, colors.panel},
        {ImGuiCol.Text, colors.text}, {ImGuiCol.Border, colors.border},
        {ImGuiCol.Separator, colors.border}, {ImGuiCol.Button, colors.panel},
        {ImGuiCol.ButtonHovered, colors.border}, {ImGuiCol.ButtonActive, colors.border},
        {ImGuiCol.CheckMark, colors.accent},
    }
    for _, style in ipairs(styles) do ImGui.PushStyleColor(style[1], unpack(style[2])) end
    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, 11)
    ImGui.PushStyleVar(ImGuiStyleVar.ChildRounding, 8)
    ImGui.PushStyleVar(ImGuiStyleVar.FrameRounding, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 12, 10)
    local show
    ImGui.SetNextWindowSize(410, 430, ImGuiCond.Appearing)
    ImGui.SetNextWindowSizeConstraints(380, 280, 10000, 10000)
    open, show = ImGui.Begin('Waystone Hunter###WaystoneHunter', open)
    if show then
        local x, y = ImGui.GetCursorScreenPos()
        local light = hunter.running and colors.accent or colors.violet
        local draw = ImGui.GetWindowDrawList()
        for radius = 11, 5, -3 do
            draw:AddCircleFilled(ImVec2(x + 11, y + 10), radius,
                ImGui.GetColorU32(ImVec4(light[1], light[2], light[3], 0.11)), 20)
        end
        draw:AddCircleFilled(ImVec2(x + 11, y + 10), 3.5, ImGui.GetColorU32(ImVec4(unpack(light))), 16)
        ImGui.Dummy(ImVec2(18, 20))
        ImGui.SameLine()
        colored(hunter.running and 'Hunting waystones' or 'Idle', light)
        ImGui.TextWrapped(hunter.status)
        ImGui.Spacing()
        ImGui.PushStyleColor(ImGuiCol.Button, 0.13, 0.39, 0.38, 1)
        ImGui.PushStyleColor(ImGuiCol.ButtonHovered, 0.17, 0.49, 0.47, 1)
        if ImGui.Button(hunter.running and 'Pause' or 'Start') then queued = hunter.running and 'pause' or 'start' end
        ImGui.PopStyleColor(2)
        ImGui.SameLine()
        if ImGui.Button('Skip') then queued = 'skip' end
        ImGui.SameLine()
        if ImGui.Button('Rescan map') then queued = 'rescan' end
        ImGui.SameLine()
        if ImGui.Button('Retry failed') then queued = 'retry' end
        ImGui.SameLine()
        if ImGui.Button('Settings') then settingsOpen = not settingsOpen end
        ImGui.Spacing()
        drawQueue()
        local pending, collected, failed = hunter:counts()
        ImGui.Separator()
        colored(string.format('%d missing', pending), colors.violet)
        ImGui.SameLine()
        colored(string.format('%d collected', collected), colors.accent)
        ImGui.SameLine()
        colored(string.format('%d failed', failed), failed > 0 and colors.warning or colors.muted)
    end
    ImGui.End()
    if open and settingsOpen then
        local showSettings
        ImGui.SetNextWindowSize(280, 370, ImGuiCond.FirstUseEver)
        settingsOpen, showSettings = ImGui.Begin('Waystone Hunter Settings###WaystoneHunterSettings', settingsOpen)
        if showSettings then
            ImGui.TextUnformatted('Unlocked expansions')
            if ImGui.BeginChild('##waystoneExpansions', 0, 0, true) then
                for _, expansion in ipairs(data.expansions) do
                    local enabled = hunter:expansionEnabled(expansion)
                    local checked = ImGui.Checkbox(expansion == 'Base EverQuest' and 'Classic' or expansion, enabled)
                    if checked ~= enabled then queuedExpansion = {expansion, checked} end
                end
            end
            ImGui.EndChild()
        end
        ImGui.End()
    end
    ImGui.PopStyleVar(4)
    ImGui.PopStyleColor(#styles)
end)

while running and open do
    if queuedExpansion and not mq.TLO.Me.Zoning() then
        hunter:setExpansionEnabled(queuedExpansion[1], queuedExpansion[2])
        queuedExpansion = nil
    end
    if queued then
        local command = queued
        queued = nil
        commands[command]()
        if not running then break end
    end
    if not mq.TLO.Me.Zoning() then mq.doevents() end
    hunter:pulse()
    mq.delay(100)
end
if running then commands.stop() end
mq.unbind('/wsh')
