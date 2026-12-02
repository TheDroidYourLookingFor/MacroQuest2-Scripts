--[[
    Droid Bot  (init.lua; compatible with the original healwatch folder)
    Monitors your character's HP and up to 3 uniquely-named pets,
    with an ImGui window showing live HP bars, heal buttons,
    per-pet summon spells, unlimited pet buff entries,
    pet assist targeting, Summon Companion AA pet recall, queued pet commands, and hunting controls.
    Hunting includes camp leash, blacklist/priority filtering, low HP pauses,
    optional low-mana rest, corpse cleanup, combat timeout recovery, metrics,
    a live event log, EmuHelper-style resource clickies / bot commands / formations,
    master pet/self toggles, per-spell damage rules, and script-owned hunt positioning.
    Uses MQ2Cast (/casting) for all spell
    activation. Settings persist per-character per-server.

    Requires: MQ2Cast plugin loaded.

    Usage:  /lua run DroidBot
    Toggle: /droidbot       (hide/show without stopping)
    Help:   /droidbot help
    Status: /droidbot status
    Stop:   click the X on the window  -or-  /lua stop healwatch
--]]

local mq     = require('mq')
local ImGui  = require('ImGui')
DROIDBOT_MYTHIC_SIEGE_PROFILES = {}
DROIDBOT_MYTHIC_TRIAL_PROFILES = {}
DROIDBOT_MYTHIC_CRAWLS = {}
DROIDBOT_MYTHIC_CRAWLS_BY_TITLE = {}
function loadDroidBotMythicProfiles()
    if not mq.luaDir then return end
    local crawlChunk = loadfile(mq.luaDir .. '/DroidBot/mythic_crawls.lua')
    if crawlChunk then
        local ok, entries = pcall(crawlChunk)
        if ok and type(entries) == 'table' then
            DROIDBOT_MYTHIC_CRAWLS = entries
            for _, entry in ipairs(entries) do DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[entry.title:lower()] = entry end
        end
    end
    local profileChunk = loadfile(mq.luaDir .. '/DroidBot/mythic_sieges.lua')
    if profileChunk then
        local ok, profiles = pcall(profileChunk)
        if ok and type(profiles) == 'table' then DROIDBOT_MYTHIC_SIEGE_PROFILES = profiles end
    end
    local chunk = loadfile(mq.luaDir .. '/DroidBot/mythic_trials.lua')
    if chunk then
        local ok, profiles = pcall(chunk)
        if ok and type(profiles) == 'table' then DROIDBOT_MYTHIC_TRIAL_PROFILES = profiles end
    end
end

local function safeCall(fn, default)
    local ok, value = pcall(fn)
    if ok then return value end
    return default
end

function isDroidBotFeigning()
    return safeCall(function() return mq.TLO.Me.Feigning() end, false) == true
end

APP_NAME = 'Droid Bot'
APP_VERSION = '0.6.53'
APP_TITLE = APP_NAME .. ' v' .. APP_VERSION
APP_ECHO_PREFIX = '[' .. APP_NAME .. ']'

-- ============================================================
-- DEFAULT CONFIG (overwritten by saved file on load)
-- ============================================================
-- Values live in config_defaults.lua.
local config = (function()
    local chunk = mq.luaDir and loadfile(mq.luaDir .. '/DroidBot/config_defaults.lua')
    if chunk then return chunk() end
    return require('DroidBot.config_defaults')
end)()

local state  = {
    openGUI                = true,
    minimized              = false,
    miniOpen               = true,
    running                = true,
    mq2MeleeSuspended      = false,
    mq2MeleeSuspendReason  = '',
    lastAlert              = {},
    actionQueue            = {},
    actionQueueHead        = 1,
    actionQueueTail        = 0,
    configLoaded           = false,
    dirty                  = false,
    lastDirtyTime          = 0,
    lastPetBuffScan        = 0,
    petBuffStatus          = {},
    lastPlayerBuffScan     = 0,
    playerBuffStatus       = {}, -- map item name -> { checkedAt, present(bool), hasEffect(bool) }
    clickyItems            = {}, -- last inventory/worn clicky scan: array of { name, source, slotDesc, clickySpell }
    clickyItemsScanTime    = 0,
    memorizedSpellScanAt   = 0,
    memorizedSpellList     = {},
    memorizedSpellMap      = {},
    damageAbilityScanAt    = 0,
    damageAAs              = {},
    damageCombatAbilities  = {},
    eventLog               = {},
    lastPetAssistTargetId  = 0,
    huntStatus             = 'Idle',
    lastHuntEnabled        = false,
    huntStartZoneId        = nil,
    huntPetAutoassistSent  = false,
    huntPetCommandsSent    = false,
    huntDamageIndex        = 1,
    huntLastTargetId       = 0,
    huntLastEngageX        = nil,
    huntLastEngageY        = nil,
    huntLastEngageZ        = nil,
    huntLastEngageTargetId = 0,
    huntCombatTargetId     = 0,
    huntCombatStartTime    = 0,
    huntCombatLastHp       = 0,
    huntCombatLastHpTime   = 0,
    huntLastKillTime       = 0,
    huntKillsSinceLoot     = 0,
    huntAdvLootStatus      = 'Idle',
    huntAdvLootLastRun     = 0,
    huntBadTargetCooldowns = {},
    huntSpellLastCast      = {},
    huntSpellFailCooldowns = {},
    huntRestingForMana     = false,
    lastHuntMeleePulse     = 0,
    lastHuntPositionPulse  = 0,
    lastEmergencyHealScan  = 0,
    lastCorpseCleanupCheck = 0,
    lastDisconnectCheck    = 0,
    disconnectRecoveries   = 0,
    tooCloseBackstepUntil  = 0,
    corpseCleanupStatus    = 'Idle',
    droidAssistStatus      = 'Idle',
    droidAssistLastPulse   = 0,
    droidAssistLastTargetId = 0,
    droidAssistFollowing   = false,
    -- Vendor Sell cycle
    bagVendorStatus        = 'Idle',
    bagVendorBusy          = false, -- a sell trip is currently running (guards re-entry)
    bagVendorLastAAUse     = 0,     -- os.time() of the last /alt activate 331
    bagVendorHuntWasOn     = false, -- remember hunt state so we can resume it after selling
    bagVendorLastTripTime  = 0,
    bagVendorTrips         = 0,
    metrics                = {
        startedAt = os.time(),
        targetsFound = 0,
        mobsEngaged = 0,
        killsDetected = 0,
        ignoredTargets = 0,
        meleeCommands = 0,
        positioningCommands = 0,
        petAttacks = 0,
        petAutoassistCommands = 0,
        petCommandListsSent = 0,
        petCommandsSent = 0,
        advLootRuns = 0,
        corpseCleanups = 0,
        dexWarpRelays = 0,
        petCommandPresets = 0, -- legacy counter kept for old saved metrics/reset safety
        damageCasts = 0,
        damageCastFails = 0,
        selfHeals = 0,
        petHeals = 0,
        selfHealItemClicks = 0,
        petBuffCasts = 0,
        playerBuffCasts = 0,
        petSummons = 0,
        companionRecalls = 0,
        manaRests = 0,
        mq2MeleeSuspends = 0,
        mq2MeleeResumes = 0,
        bagVendorTrips = 0,
        emuBotCommands = 0,
        emuFormationCommands = 0,
        droidFollowStarts = 0,
        droidAssistEngages = 0,
        lastTargetName = '',
        lastSpellCast = '',
        lastRestMana = 0,
        xpMetricReady = false,
        expMetricReady = false,
        aaMetricReady = false,
        progressLastSampleMs = 0,
        startLevel = 0,
        lastLevel = 0,
        startExpPct = 0,
        lastExpPct = 0,
        expPctGained = 0,
        levelsGained = 0,
        xpTrackHistory = {},
        xpTrackLastHistorySec = 0,
        startAAPoints = 0,
        lastAAPoints = 0,
        startAAPct = 0,
        lastAAPct = 0,
        aaPctGained = 0,
        aaPointsGained = 0,
        aaTrackHistory = {},
    },
}

-- ============================================================
-- SMALL HELPERS
-- ============================================================
local function hasSpell(s) return s ~= nil and s ~= '' end

local function sanitize(s) return (s or 'unknown'):gsub('[^%w%-_]', '_') end

local function trim(s)
    s = tostring(s or '')
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

function normalizeMovementMode(mode)
    -- RatQuest does not allow Rwarp. Treat old saved values and commands as MQ2Nav.
    return 'nav'
end

function movementModeLabel(mode)
    return 'MQ2Nav (/nav)'
end

function selectedMovementMode()
    config.movementMode = 'nav'
    config.huntMovementMode = config.movementMode -- legacy alias for hand-edited configs
    return config.movementMode
end

function canonicalBotMode(modeName)
    modeName = trim(modeName or ''):lower()
    if modeName == 'hunt' or modeName == 'hunting' then return 'Hunt' end
    if modeName == 'assist' or modeName == 'follow' then return 'Assist' end
    return 'Manual'
end

function normalizeSelfHealKind(kind)
    kind = trim(kind or 'spell'):lower()
    if kind == 'alt' or kind == 'alternate' or kind == 'alternate ability' then return 'aa' end
    if kind == 'skill' or kind == 'ability' or kind == 'doability'
        or kind == 'combat' or kind == 'combatability' or kind == 'combat ability' then
        return 'ability'
    end
    if kind == 'item' or kind == 'aa' or kind == 'ability' then return kind end
    return 'spell'
end

local function defaultHuntPriorityRows()
    return {
        { text = 'Cash Treasure Goblin',     enabled = true },
        { text = 'Platinum Treasure Goblin', enabled = true },
        { text = 'Augment Treasure Goblin',  enabled = true },
        { text = 'Paper Treasure Goblin',    enabled = true },
        { text = 'Raging Treasure Goblin',   enabled = true },
        { text = 'Treasure Goblin',          enabled = true },
    }
end

local EMU_BOT_STANCES = {
    'Passive',
    'Balanced',
    'Efficient',
    'Reactive',
    'Aggressive',
    'Assist',
    'Burn',
    'Efficient2',
    'BurnAE',
}

local EMU_CASTER_RANGE_MODES = {
    'target',
    'byname',
    'ownergroup',
    'ownerraid',
    'targetgroup',
    'namesgroup',
    'healrotationtargets',
    'byclass',
    'byrace',
    'spawned',
}

local function metrics()
    state.metrics = state.metrics or {}
    return state.metrics
end

local function formatDuration(seconds)
    seconds = math.max(0, tonumber(seconds or 0) or 0)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = math.floor(seconds % 60)
    if h > 0 then return string.format('%dh %02dm %02ds', h, m, s) end
    return string.format('%dm %02ds', m, s)
end

local function formatMessage(fmt, ...)
    local text = tostring(fmt or '')
    if select('#', ...) == 0 then return text end

    local ok, formatted = pcall(string.format, text, ...)
    if ok then return formatted end

    local parts = { text }
    for i = 1, select('#', ...) do
        table.insert(parts, tostring(select(i, ...)))
    end
    return table.concat(parts, ' ')
end

function eventFlagForMessage(level, message)
    local lvl = tostring(level or 'info'):lower()
    local text = tostring(message or ''):lower()

    if lvl == 'debug' then return 'debug' end
    if text:find('mode:', 1, true)
        or text:find('started', 1, true)
        or text:find('stopped', 1, true)
        or text:find('closing', 1, true)
        or text:find('config', 1, true)
        or text:find('command', 1, true)
        or text:find('/droidbot', 1, true)
        or lvl == 'error'
    then
        return 'system'
    end
    if text:find('target', 1, true)
        or text:find('mobs found', 1, true)
        or text:find('mob found', 1, true)
        or text:find('no valid mobs', 1, true)
    then
        return 'targeting'
    end
    if text:find(' hp', 1, true)
        or text:find('hp ', 1, true)
        or text:find('low hp', 1, true)
        or text:find('you are at', 1, true)
        or text:find('pet ', 1, true) and text:find(' is at ', 1, true)
        or text:find('self heal', 1, true)
    then
        return 'hp'
    end
    if text:find('heal', 1, true) then return 'healing' end
    if text:find('buff', 1, true)
        or text:find('clicky', 1, true)
        or text:find('effect active', 1, true)
        or text:find('effect missing', 1, true)
    then
        return 'buffs'
    end
    if text:find('damage', 1, true)
        or text:find('combat', 1, true)
        or text:find('attack', 1, true)
        or text:find('melee', 1, true)
        or text:find('ability scan', 1, true)
    then
        return 'combat'
    end
    if text:find('loot', 1, true)
        or text:find('corpse', 1, true)
        or text:find('bag', 1, true)
        or text:find('vendor', 1, true)
    then
        return 'loot'
    end
    if text:find('assist', 1, true)
        or text:find('bot', 1, true)
        or text:find('formation', 1, true)
        or text:find('follow', 1, true)
        or text:find('warp', 1, true)
    then
        return 'bots'
    end
    return 'general'
end

function eventLevelFlag(level)
    level = tostring(level or 'info'):lower()
    if level == 'success' then return 'success' end
    if level == 'warn' then return 'warn' end
    if level == 'error' then return 'error' end
    if level == 'debug' then return 'debug' end
    return 'info'
end

function eventConsoleFlagForCategory(level, category)
    local lvl = eventLevelFlag(level)
    category = tostring(category or 'general'):lower()

    if category == 'debug' then return 'debug' end
    if category == 'general' then return lvl end
    if category == 'system' then
        if lvl == 'info' then return 'system' end
        return lvl
    end
    return category
end

function eventConsoleFlagForMessage(level, message)
    return eventConsoleFlagForCategory(level, eventFlagForMessage(level, message))
end

local function recordEvent(level, message)
    local category = eventFlagForMessage(level, message)
    state.eventLog = state.eventLog or {}
    table.insert(state.eventLog, {
        time = os.date('%H:%M:%S'),
        level = level or 'info',
        category = category,
        flag = eventConsoleFlagForCategory(level, category),
        text = tostring(message or ''),
    })

    local maxLines = tonumber(config.logMaxLines or 160) or 160
    if maxLines < 20 then maxLines = 20 end
    while #state.eventLog > maxLines do
        table.remove(state.eventLog, 1)
    end
end

local function eventColor(level)
    if level == 'error' then return '\ar' end
    if level == 'warn' then return '\ay' end
    if level == 'success' then return '\ag' end
    if level == 'debug' then return '\at' end
    return '\aw'
end

function droidBotSessionLogPath()
    if state.configProfilePath then return (state.configProfilePath:gsub('%.lua$', '')) .. '_session.log' end
    return (mq.configDir or '.') .. '/droidbot_session.log'
end

-- Append-only log for reviewing unattended runs. Logging must never stop the bot.
function droidBotLog(level, text, allowRepeat)
    if config.sessionLogEnabled == false then return end
    pcall(function()
        if not allowRepeat then
            local now = mq.gettime()
            local key = level .. '|' .. text
            if not state.sessionLogSeen or (state.sessionLogSeenCount or 0) > 200 then
                state.sessionLogSeen, state.sessionLogSeenCount = {}, 0
            end
            local last = state.sessionLogSeen[key]
            if last and now - last < 60000 then return end
            if not last then state.sessionLogSeenCount = state.sessionLogSeenCount + 1 end
            state.sessionLogSeen[key] = now
        end
        local path = droidBotSessionLogPath()
        local file = io.open(path, 'a')
        if not file then return end
        file:write(os.date('%Y-%m-%d %H:%M:%S'), ' [', level, '] ', (text:gsub('[\r\n]+', '\n    ')), '\n')
        local size = file:seek('end')
        file:close()
        if size and size > 2 * 1024 * 1024 then
            os.remove(path .. '.old')
            os.rename(path, path .. '.old')
        end
    end)
end

local function echoStatus(level, fmt, ...)
    local text = formatMessage(fmt, ...)
    recordEvent(level, text)
    if level == 'warn' or level == 'error' or level == 'success' then droidBotLog(level, text) end
    mq.cmdf('/echo %s%s\ax %s', eventColor(level), APP_ECHO_PREFIX, text)
end

local function bumpMetric(key, amount)
    local m = metrics()
    m[key] = (tonumber(m[key] or 0) or 0) + (amount or 1)
end

local function setMetric(key, value)
    metrics()[key] = value
end

-- ============================================================
-- PET COMMAND SET HELPERS
-- ============================================================
local function defaultPetCommandRows()
    return {
        { command = '/say #petcmd follow Mabuman bst',     enabled = true },
        { command = '/say #petcmd follow Mabuman enc',     enabled = true },
        { command = '/say #petcmd autoassist Mabuman bst', enabled = true },
        { command = '/say #petcmd autoassist Mabuman enc', enabled = true },
        { command = '/say #petcmd follow Pinli mag',       enabled = true },
        { command = '/say #petcmd autoassist Pinli mag',   enabled = true },
    }
end

local function normalizePetCommandRows(rows)
    local normalized = {}
    if type(rows) ~= 'table' then return normalized end

    for _, row in ipairs(rows) do
        if type(row) == 'string' then
            table.insert(normalized, { command = row, enabled = true })
        elseif type(row) == 'table' then
            table.insert(normalized, {
                command = row.command or row.cmd or row.text or '',
                enabled = (row.enabled ~= false),
            })
        end
    end
    return normalized
end

local function copyPetCommandRows(rows)
    local copy = {}
    for _, row in ipairs(normalizePetCommandRows(rows)) do
        table.insert(copy, { command = row.command or '', enabled = (row.enabled ~= false) })
    end
    return copy
end

local function makePetCommandSet(name, commands, runOnHuntStart)
    return {
        name = hasSpell(name) and name or 'New Set',
        runOnHuntStart = (runOnHuntStart == true),
        commands = copyPetCommandRows(commands),
    }
end

local function ensurePetCommandSets()
    local legacyRows = normalizePetCommandRows(config.petCommands)
    if #legacyRows == 0 then legacyRows = defaultPetCommandRows() end

    if type(config.petCommandSets) ~= 'table' or #config.petCommandSets == 0 then
        config.petCommandSets = {
            makePetCommandSet('Mabuman / Pinli', legacyRows, config.petCommandsRunOnHuntStart == true)
        }
    else
        for i, set in ipairs(config.petCommandSets) do
            if type(set) ~= 'table' then
                config.petCommandSets[i] = makePetCommandSet('Command Set ' .. tostring(i), {}, false)
            else
                set.name = hasSpell(set.name) and set.name or ('Command Set ' .. tostring(i))
                set.runOnHuntStart = (set.runOnHuntStart == true)
                local rows = normalizePetCommandRows(set.commands or set.petCommands or set.rows)
                -- Old configs may have only the flat petCommands list. Use that
                -- to seed the first set instead of giving the user an empty list.
                if #rows == 0 and i == 1 and #legacyRows > 0 then rows = copyPetCommandRows(legacyRows) end
                set.commands = rows
            end
        end
    end

    if #config.petCommandSets == 0 then
        config.petCommandSets = { makePetCommandSet('Mabuman / Pinli', defaultPetCommandRows(), false) }
    end

    local index = tonumber(config.petCommandSetIndex or 1) or 1
    if index < 1 then index = 1 end
    if index > #config.petCommandSets then index = #config.petCommandSets end
    config.petCommandSetIndex = index

    -- Keep the old field mirrored so older manual config edits are less
    -- surprising, but the UI and sending logic use petCommandSets.
    config.petCommands = config.petCommandSets[index].commands
    config.petCommandsRunOnHuntStart = config.petCommandSets[index].runOnHuntStart == true
end

local function getPetCommandSet(index)
    ensurePetCommandSets()
    index = tonumber(index or config.petCommandSetIndex or 1) or 1
    if index < 1 or index > #config.petCommandSets then return nil end
    return config.petCommandSets[index]
end

local function getActivePetCommandSet()
    return getPetCommandSet(config.petCommandSetIndex)
end

local function switchPetCommandSet(index)
    ensurePetCommandSets()

    index = tonumber(index or 1) or 1
    if index < 1 then index = 1 end
    if index > #(config.petCommandSets or {}) then index = #(config.petCommandSets or {}) end
    if index < 1 then return nil end

    config.petCommandSetIndex = index

    local selectedSet = config.petCommandSets[index]
    if selectedSet then
        config.petCommands = selectedSet.commands
        config.petCommandsRunOnHuntStart = selectedSet.runOnHuntStart == true
    end

    return selectedSet
end

local function markConfigDirty()
    state.dirty = true
    state.lastDirtyTime = mq.gettime()
end

-- ============================================================
-- CONFIG PERSISTENCE
-- ============================================================
function droidBotProfilePath()
    local character = safeCall(function() return mq.TLO.Me.Name() end, nil)
    local server = safeCall(function() return mq.TLO.EverQuest.Server() end, nil)
    if not character or character == '' or not server or server == '' then return nil end
    return string.format('%s/healthwatch_%s_%s.lua', mq.configDir or '.', sanitize(server), sanitize(character))
end

local function getConfigPath()
    return state.configProfilePath or droidBotProfilePath()
end

local function serialize(value, indent)
    indent = indent or ''
    local t = type(value)
    if t == 'nil' or t == 'boolean' or t == 'number' then
        return tostring(value)
    elseif t == 'string' then
        return string.format('%q', value)
    elseif t == 'table' then
        local parts      = {}
        local nextIndent = indent .. '    '
        local total      = 0
        for _ in pairs(value) do total = total + 1 end
        local isArray = total > 0
        if isArray then
            for i = 1, total do
                if value[i] == nil then
                    isArray = false
                    break
                end
            end
        end

        if isArray then
            for i = 1, total do
                table.insert(parts, nextIndent .. serialize(value[i], nextIndent))
            end
        else
            local keys = {}
            for k in pairs(value) do table.insert(keys, k) end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            for _, k in ipairs(keys) do
                local keyStr
                if type(k) == 'string' and k:match('^[%a_][%w_]*$') then
                    keyStr = k .. ' = '
                else
                    keyStr = '[' .. serialize(k) .. '] = '
                end
                table.insert(parts, nextIndent .. keyStr .. serialize(value[k], nextIndent))
            end
        end
        if #parts == 0 then return '{}' end
        return '{\n' .. table.concat(parts, ',\n') .. '\n' .. indent .. '}'
    end
    return 'nil'
end

function readSavedConfig(path)
    local fn = loadfile(path)
    if not fn then
        local file = io.open(path, 'r')
        if file then file:close() end
        return nil, file ~= nil
    end
    local ok, result = pcall(fn)
    if ok and type(result) == 'table' then return result, false end
    return nil, true
end

local function saveConfig()
    local path = getConfigPath()
    if not path then return false end
    -- Hunting is intentionally session-only. Saving huntEnabled=true caused the
    -- script to start hunting automatically on the next /lua run when the user
    -- only wanted healing/watch features.
    ensurePetCommandSets()
    local savedConfig = {}
    for k, v in pairs(config) do savedConfig[k] = v end
    savedConfig.huntEnabled = false
    if state.crawlCheckpointReady then savedConfig.ratQuestCrawlCheckpoint = crawlRotationCheckpoint() end
    -- Vendor Sell and Assist are also session-only: only the user explicitly
    -- enabling them in this run should start automation.
    savedConfig.bagVendorEnabled = false
    savedConfig.droidAssistEnabled = false

    local temporary, backup = path .. '.tmp', path .. '.rollback'
    local file, err = io.open(temporary, 'w')
    if file then
        local wrote, writeError = file:write('return ' .. serialize(savedConfig) .. '\n')
        local closed, closeError = file:close()
        if wrote and closed then
            local valid, parseError = loadfile(temporary)
            if valid then
                local replaced, replaceError = os.rename(temporary, path)
                if replaced then return true end

                -- Preserve the only readable recovery copy if a previous save was interrupted.
                if readSavedConfig(backup) and not readSavedConfig(path .. '.bak') then
                    backup = path .. '.bak'
                end
                os.remove(backup)
                local backedUp, backupError = os.rename(path, backup)
                if backedUp then
                    replaced, replaceError = os.rename(temporary, path)
                    if replaced then
                        os.remove(backup)
                        return true
                    end
                    local restored, restoreError = os.rename(backup, path)
                    if not restored then replaceError = restoreError end
                end
                err = backupError or replaceError
            else
                err = parseError
            end
        else
            err = writeError or closeError
        end
    end
    os.remove(temporary)
    echoStatus('error', 'Could not save config: %s', tostring(err))
    return false
end

function droidBotConfigValue(value, default)
    local expected = type(default)
    if expected == 'number' then
        local number = tonumber(value)
        if number and number == number and math.abs(number) < math.huge then return number end
        return default
    end
    if expected == 'boolean' then
        if type(value) == 'boolean' then return value end
        local text = tostring(value):lower()
        if text == 'true' or text == '1' then return true end
        if text == 'false' or text == '0' then return false end
        return default
    end
    if expected == 'nil' or type(value) == expected then return value end
    return default
end

local function loadConfig()
    local path  = getConfigPath()
    local loaded
    local badConfig = false
    for _, candidate in ipairs({path, path .. '.rollback', path .. '.bak'}) do
        local invalid
        loaded, invalid = readSavedConfig(candidate)
        if loaded then
            if candidate ~= path then echoStatus('warn', 'Loaded settings from backup.') end
            break
        end
        badConfig = badConfig or invalid
    end
    if not loaded then
        if badConfig then echoStatus('warn', 'Saved config invalid, using defaults.') end
        return
    end
    applyLoadedConfig(loaded, true)
    echoStatus('success', 'Loaded config from %s', path)
end

function applyLoadedConfig(loaded, isStartup)
    local prevHunt = config.huntEnabled == true
    local prevVendor = config.bagVendorEnabled == true
    local prevAssist = config.droidAssistEnabled == true
    local prevMode = config.botMode
    for k, v in pairs(loaded) do
        config[k] = droidBotConfigValue(v, config[k])
    end
    if loaded.ratQuestEpicWizardRouteVersion == nil then
        local wizardStepMap = {1, 2, 2, 5, 6, 8, 9, 10, 11, 12, 13, 14}
        local wizardStep = tonumber(config.ratQuestEpicSteps.wizard)
        if wizardStep then config.ratQuestEpicSteps.wizard = wizardStepMap[wizardStep] or 1 end
        for _, row in ipairs(config.ratQuestEpicJournal.wizard or {}) do
            row.step = row.step == 2 and 3 or wizardStepMap[row.step]
        end
        config.ratQuestEpicWizardRouteVersion = 1
    end
    if loaded.ratQuestEpicRevisedRoutesVersion == nil then
        for _, class in ipairs({'bard', 'beastlord', 'druid', 'enchanter', 'magician', 'necromancer', 'paladin', 'ranger'}) do
            local saved = tonumber(config.ratQuestEpicSteps[class])
            if saved and (class ~= 'beastlord' or saved > 10) then
                config.ratQuestEpicSteps[class] = class == 'beastlord' and 11 or 1
                for _, row in ipairs(config.ratQuestEpicJournal[class] or {}) do
                    if class ~= 'beastlord' or (tonumber(row.step) or 0) > 10 then
                        if row.status == 'pending' or row.status == 'submitted' then row.legacyStep = row.step end
                    end
                end
            end
        end
        config.ratQuestEpicRevisedRoutesVersion = 1
    end
    if loaded.ratQuestEpicEnabled == nil then
        config.ratQuestEpicEnabled = config.ratQuestEpicRoute ~= ''
    end
    if config.epicAutoLootQuestItems == nil then config.epicAutoLootQuestItems = true end
    if config.epicAutoClearCursor == nil then config.epicAutoClearCursor = true end
    config.mythicPostClearLootDelayMs = math.max(0, math.min(30000, tonumber(config.mythicPostClearLootDelayMs) or 4500))
    if config.ratQuestOvernightRunEpics == nil then config.ratQuestOvernightRunEpics = true end
    if config.ratQuestOvernightRunSieges == nil then config.ratQuestOvernightRunSieges = true end
    if config.ratQuestOvernightRunTrials == nil then config.ratQuestOvernightRunTrials = true end
    if config.ratQuestOvernightRunCrawls == nil then config.ratQuestOvernightRunCrawls = true end
    config.checkIntervalMs = math.max(100, math.min(2000, config.checkIntervalMs))
    config.petBuffScanIntervalMs = math.max(1000, config.petBuffScanIntervalMs)
    config.playerBuffScanIntervalMs = math.max(1000, config.playerBuffScanIntervalMs)
    config.alertCooldownSec = math.max(1, config.alertCooldownSec)
    -- Force every existing profile onto MQ2Nav and clear legacy Rwarp commands.
    config.movementMode, config.huntMovementMode = 'nav', 'nav'
    config.huntWarpCmd, config.rwarpLocCmdTemplate, config.bagVendorWarpToVendorCmd = '', '', ''
    config.huntDexWarpUseMovementMode = true
    config.huntDexWarpCmdTemplate = '/dex {name} /nav locxyz {x} {y} {z} log=off distance=12'
    config.droidAssistWarpFollowCmdTemplate = '/squelch /nav locxyz {x} {y} {z} log=off distance=12'
    -- Make sure per-pet arrays always have 3 slots
    config.petNames        = config.petNames or { '', '', '' }
    config.petSummonSpells = config.petSummonSpells or { '', '', '' }
    for i = 1, 3 do
        config.petNames[i]        = config.petNames[i] or ''
        config.petSummonSpells[i] = config.petSummonSpells[i] or ''
    end

    if config.petFeaturesEnabled == nil then config.petFeaturesEnabled = true end
    if config.selfHealFeaturesEnabled == nil then config.selfHealFeaturesEnabled = true end
    -- Legacy per-action auto-heal toggles were removed from the UI.
    -- The master feature switches now decide whether low-HP healing runs.
    config.autoSelfHeal = true
    config.autoPetHeal = true
    if config.mq2MeleeCompatEnabled == nil then config.mq2MeleeCompatEnabled = true end
    if config.mq2MeleeSuspendDuringHunt == nil then config.mq2MeleeSuspendDuringHunt = true end
    if config.mq2MeleeSuspendDuringCasts == nil then config.mq2MeleeSuspendDuringCasts = true end
    config.mq2MeleeOffCmd = config.mq2MeleeOffCmd or '/melee off'
    config.mq2MeleeOnCmd = config.mq2MeleeOnCmd or '/melee on'
    config.mq2MeleeStickOffCmd = config.mq2MeleeStickOffCmd or '/stick off'
    config.mq2MeleeCommandDelayMs = config.mq2MeleeCommandDelayMs or 150

    -- Normalize pet buff entries. Older/manual configs may use either
    -- plain strings or tables. Internally we keep tables so each row
    -- can be enabled/disabled without deleting it.
    config.petBuffs = config.petBuffs or {}
    for i, buff in ipairs(config.petBuffs) do
        if type(buff) == 'string' then
            config.petBuffs[i] = { kind = 'spell', spell = buff, enabled = true }
        elseif type(buff) == 'table' then
            buff.kind = normalizePetBuffKind(buff.kind)
            if buff.kind == 'item' then
                buff.item = buff.item or buff.name or buff.spell or buff.aa or ''
            elseif buff.kind == 'aa' then
                buff.aa = buff.aa or buff.name or buff.spell or buff.item or ''
            else
                buff.spell = buff.spell or buff.name or buff.item or buff.aa or ''
            end
            buff.enabled = (buff.enabled ~= false)
        else
            config.petBuffs[i] = { kind = 'spell', spell = '', enabled = true }
        end
    end
    if config.autoPetBuff == nil then config.autoPetBuff = true end
    config.petBuffCooldownSec = config.petBuffCooldownSec or 30
    config.petBuffScanIntervalMs = config.petBuffScanIntervalMs or 5000

    -- Normalize player buff entries the same way pet buffs are handled: accept
    -- plain strings or { item / spell / aa / name } tables from older/manual configs
    -- and store them as { kind = 'item'|'spell'|'aa', item/spell/aa = '...', enabled = bool } rows.
    -- Entries without an explicit kind are treated as clicky ITEMS for backward
    -- compatibility with configs saved before spell/AA support was added.
    config.playerBuffs = config.playerBuffs or {}
    for i, entry in ipairs(config.playerBuffs) do
        if type(entry) == 'string' then
            config.playerBuffs[i] = { kind = 'item', item = entry, enabled = true }
        elseif type(entry) == 'table' then
            local rawKind = tostring(entry.kind or 'item'):lower()
            if rawKind == 'spell' then
                entry.kind = 'spell'
                entry.spell = entry.spell or entry.item or entry.name or entry.aa or ''
            elseif rawKind == 'aa' or rawKind == 'alt' or rawKind == 'alternate' then
                entry.kind = 'aa'
                entry.aa = entry.aa or entry.name or entry.spell or entry.item or ''
            else
                entry.kind = 'item'
                entry.item = entry.item or entry.spell or entry.name or entry.aa or ''
            end
            entry.enabled = (entry.enabled ~= false)
        else
            config.playerBuffs[i] = { kind = 'item', item = '', enabled = true }
        end
    end
    if config.autoPlayerBuff == nil then config.autoPlayerBuff = true end
    config.playerBuffCooldownSec = config.playerBuffCooldownSec or 30
    config.playerBuffScanIntervalMs = config.playerBuffScanIntervalMs or 5000
    if config.playerBuffOnlyWhenStanding == nil then config.playerBuffOnlyWhenStanding = true end

    -- EmuHelper-style "Resource Clicks": click configured HP recovery items
    -- when self HP crosses each row's threshold.
    if config.autoSelfHealItems == nil then config.autoSelfHealItems = true end
    config.selfHealItemCooldownSec = tonumber(config.selfHealItemCooldownSec or 5) or 5
    if config.selfHealItemCooldownSec < 1 then config.selfHealItemCooldownSec = 1 end
    if type(config.selfHealItems) ~= 'table' then config.selfHealItems = {} end
    for i, entry in ipairs(config.selfHealItems) do
        if type(entry) == 'string' then
            config.selfHealItems[i] = { item = entry, enabled = true, hpPct = 95, combatOnly = false }
        elseif type(entry) == 'table' then
            entry.item = entry.item or entry.name or entry.spell or ''
            entry.enabled = (entry.enabled ~= false)
            entry.hpPct = tonumber(entry.hpPct or entry.PctHP or entry.pctHP or 95) or 95
            if entry.hpPct < 1 then entry.hpPct = 1 end
            if entry.hpPct > 100 then entry.hpPct = 100 end
            entry.combatOnly = (entry.combatOnly == true or entry.CombatOnly == true)
        else
            config.selfHealItems[i] = { item = '', enabled = true, hpPct = 95, combatOnly = false }
        end
    end

    if type(config.selfHealActions) ~= 'table' then config.selfHealActions = {} end
    local hasLegacySelfHealSpell = false
    for i, entry in ipairs(config.selfHealActions) do
        if type(entry) == 'string' then
            config.selfHealActions[i] = {
                kind = 'spell',
                spell = entry,
                enabled = true,
                hpPct = tonumber(config.myHpThreshold or 50) or 50,
                cooldownSec = 0,
                combatOnly = false,
            }
            entry = config.selfHealActions[i]
        elseif type(entry) ~= 'table' then
            config.selfHealActions[i] = {
                kind = 'ability',
                ability = '',
                enabled = true,
                hpPct = tonumber(config.myHpThreshold or 50) or 50,
                cooldownSec = 0,
                combatOnly = false,
            }
            entry = config.selfHealActions[i]
        end

        entry.kind = normalizeSelfHealKind(entry.kind)
        if entry.kind == 'item' then
            entry.item = entry.item or entry.name or entry.spell or entry.aa or entry.ability or ''
        elseif entry.kind == 'aa' then
            entry.aa = entry.aa or entry.alt or entry.name or entry.spell or entry.item or entry.ability or ''
            entry.command = entry.command or ''
        elseif entry.kind == 'ability' then
            entry.ability = entry.ability or entry.skill or entry.combat or entry.disc or entry.name or entry.spell or entry.item or ''
            entry.command = entry.command or ''
        else
            entry.spell = entry.spell or entry.name or entry.item or entry.aa or entry.ability or ''
        end
        entry.enabled = (entry.enabled ~= false)
        entry.hpPct = tonumber(entry.hpPct or entry.PctHP or entry.pctHP or config.myHpThreshold or 50) or 50
        if entry.hpPct < 1 then entry.hpPct = 1 end
        if entry.hpPct > 100 then entry.hpPct = 100 end
        entry.cooldownSec = tonumber(entry.cooldownSec or entry.cooldown or 0) or 0
        if entry.cooldownSec < 0 then entry.cooldownSec = 0 end
        if entry.cooldownSec > 900 then entry.cooldownSec = 900 end
        entry.combatOnly = (entry.combatOnly == true or entry.CombatOnly == true)

        if entry.kind == 'spell' and trim(entry.spell or '') == trim(config.selfHealSpell or '') and hasSpell(config.selfHealSpell) then
            hasLegacySelfHealSpell = true
        end
    end

    if hasSpell(config.selfHealSpell) and not hasLegacySelfHealSpell then
        table.insert(config.selfHealActions, 1, {
            kind = 'spell',
            spell = config.selfHealSpell,
            enabled = true,
            hpPct = tonumber(config.myHpThreshold or 50) or 50,
            cooldownSec = 0,
            combatOnly = false,
        })
    end
    if config.autoPetAssist == nil then config.autoPetAssist = true end
    if config.petAttackCmd == nil or config.petAttackCmd == '' then config.petAttackCmd = '/pet attack' end
    config.petAssistCooldownSec = config.petAssistCooldownSec or 5
    config.petRecallDistance = config.petRecallDistance or 50
    config.summonCompanionAAName = config.summonCompanionAAName or 'Summon Companion'
    config.summonCompanionCmd = config.summonCompanionCmd or '/alt activate 121'
    config.summonCompanionCooldownSec = config.summonCompanionCooldownSec or 15
    -- Hunting is session-only and must always start OFF, even if an older
    -- saved config contains huntEnabled=true.
    config.huntEnabled = false
    config.botMode = canonicalBotMode(config.botMode or 'Hunt')
    if config.huntStopOnZoneChange == nil then config.huntStopOnZoneChange = true end
    config.huntSearchRadius = config.huntSearchRadius or 1000
    config.huntPullTravelLimit = math.max(0, tonumber(config.huntPullTravelLimit) or 350)
    config.huntStageTravelLimit = math.max(0, math.min(3000, math.floor(tonumber(config.huntStageTravelLimit) or 1500)))
    config.huntSearchCooldownSec = config.huntSearchCooldownSec or 3
    config.huntMinMobLevel = config.huntMinMobLevel or 1
    config.huntMaxMobLevel = config.huntMaxMobLevel or 999
    if config.huntValueTargetMinLevelEnabled == nil then config.huntValueTargetMinLevelEnabled = false end
    config.huntValueTargetMinLevel = tonumber(config.huntValueTargetMinLevel or config.huntMinMobLevel or 1) or 1
    if config.huntValueTargetMinLevel < 1 then config.huntValueTargetMinLevel = 1 end
    if config.huntValueTargetMinLevel > 150 then config.huntValueTargetMinLevel = 150 end
    config.movementMode = normalizeMovementMode(config.movementMode or config.huntMovementMode or 'rwarp')
    config.huntMovementMode = config.movementMode
    if config.huntWarpToTarget == nil then config.huntWarpToTarget = true end
    config.huntWarpCmd = ''
    config.rwarpLocCmdTemplate = ''
    if not config.navTargetCmdTemplate or config.navTargetCmdTemplate == '/squelch /nav id {id} log=off distance={distance}' then
        config.navTargetCmdTemplate = '/squelch /nav id {id} log=off distance={distance} lineofsight=on'
    end
    config.navLocCmdTemplate = config.navLocCmdTemplate or '/squelch /nav locxyz {x} {y} {z} log=off distance={distance}'
    config.navStopCmd = config.navStopCmd or '/squelch /nav stop log=off'
    config.navStopDistance = tonumber(config.navStopDistance or config.huntDesiredDistance or 12) or 12
    if config.navStopDistance < 1 then config.navStopDistance = 1 end
    if config.navStopDistance > 100 then config.navStopDistance = 100 end
    config.navTimeoutMs = tonumber(config.navTimeoutMs or 12000) or 12000
    if config.navTimeoutMs < 1000 then config.navTimeoutMs = 1000 end
    if config.navTimeoutMs > 60000 then config.navTimeoutMs = 60000 end
    config.navStallTimeoutMs = math.max(0, math.min(30000, tonumber(config.navStallTimeoutMs) or 4000))
    config.rwarpSettleMs = tonumber(config.rwarpSettleMs or 1000) or 1000
    if config.rwarpSettleMs < 0 then config.rwarpSettleMs = 0 end
    if config.rwarpSettleMs > 10000 then config.rwarpSettleMs = 10000 end
    if config.huntDexWarpEnabled == nil then config.huntDexWarpEnabled = false end
    if config.huntDexWarpOnlyWithWarp == nil then config.huntDexWarpOnlyWithWarp = true end
    config.huntDexWarpUseMovementMode = true
    config.huntDexWarpCmdTemplate = '/dex {name} /nav locxyz {x} {y} {z} log=off distance=12'
    config.huntDexWarpDelayMs = tonumber(config.huntDexWarpDelayMs or 250) or 250
    if type(config.huntDexWarpFollowers) ~= 'table' then config.huntDexWarpFollowers = {} end
    for i, row in ipairs(config.huntDexWarpFollowers) do
        if type(row) == 'string' then
            config.huntDexWarpFollowers[i] = { name = row, enabled = true }
        elseif type(row) == 'table' then
            row.name    = tostring(row.name or row.text or '')
            row.enabled = (row.enabled ~= false)
        else
            config.huntDexWarpFollowers[i] = { name = '', enabled = true }
        end
    end
    if config.huntSummonPetsBeforeAttack == nil then config.huntSummonPetsBeforeAttack = true end
    if config.huntRecallPetsAfterMove == nil then config.huntRecallPetsAfterMove = true end
    config.huntRecallMoveDistance = config.huntRecallMoveDistance or 1
    if config.huntPetAttack == nil then config.huntPetAttack = true end
    if config.huntPetAutoassistOnStart == nil then config.huntPetAutoassistOnStart = true end
    config.huntPetAutoassistCmd = config.huntPetAutoassistCmd or '/say #petcmd autoassist {name} on'
    if config.petCommandsRunOnHuntStart == nil then config.petCommandsRunOnHuntStart = false end
    config.petCommandDelayMs = tonumber(config.petCommandDelayMs or 250) or 250
    config.petCommandSetIndex = tonumber(config.petCommandSetIndex or 1) or 1
    ensurePetCommandSets()

    if config.huntMelee == nil then config.huntMelee = true end
    config.huntMeleeCmd = config.huntMeleeCmd or '/attack on'
    config.huntMeleePulseMs = config.huntMeleePulseMs or 750
    if config.huntPositionEnabled == nil then config.huntPositionEnabled = true end
    config.huntPositionMethod = config.huntPositionMethod or 'stick'
    config.huntDesiredDistance = tonumber(config.huntDesiredDistance or 12) or 12
    config.huntTooCloseDistance = tonumber(config.huntTooCloseDistance or 4) or 4
    config.huntTooFarDistance = tonumber(config.huntTooFarDistance or 25) or 25
    config.huntPositionPulseMs = tonumber(config.huntPositionPulseMs or 1500) or 1500
    config.huntPositionSettleMs = tonumber(config.huntPositionSettleMs or 650) or 650
    config.huntBackstepMs = tonumber(config.huntBackstepMs or 350) or 350
    config.huntPositionStickCmd = config.huntPositionStickCmd or '/stick {distance} moveback'
    if config.huntChaseRunners == nil then config.huntChaseRunners = true end
    if config.huntCloseWhenTooFar == nil then config.huntCloseWhenTooFar = true end
    config.huntCloseStickCmd = config.huntCloseStickCmd or '/stick {distance}'
    config.huntStandRetries = tonumber(config.huntStandRetries or 3) or 3
    if config.huntCastDamageSpells == nil then config.huntCastDamageSpells = true end
    config.huntDamageCastCooldownSec = config.huntDamageCastCooldownSec or 2
    config.huntMinManaPct = config.huntMinManaPct or 10
    config.huntNukeStopMobHpPct = config.huntNukeStopMobHpPct or 8
    if config.huntPauseNewTargetsOnLowHP == nil then config.huntPauseNewTargetsOnLowHP = true end
    config.ratQuestCrawlRecoveryAttempts = math.max(1, math.min(10,
        math.floor(tonumber(config.ratQuestCrawlRecoveryAttempts) or 3)))
    config.ratQuestStuckRecoveryMinutes = math.max(1, math.min(60,
        math.floor(tonumber(config.ratQuestStuckRecoveryMinutes) or 2)))
    config.huntUnattendedNoKillMinutes = math.max(1, math.min(120,
        math.floor(tonumber(config.huntUnattendedNoKillMinutes) or 15)))
    config.huntEmergencyFeignHpPct = math.max(1, math.min(75, math.floor(tonumber(config.huntEmergencyFeignHpPct) or 25)))
    config.huntPauseHpPct = math.max(1, math.min(99, math.floor(tonumber(config.huntPauseHpPct) or 35)))
    config.huntResumeHpPct = math.max(config.huntPauseHpPct + 1, math.min(100, math.floor(tonumber(config.huntResumeHpPct) or 60)))
    if config.huntPauseNewTargetsOnLowPetHP == nil then config.huntPauseNewTargetsOnLowPetHP = true end
    if loaded.huntRestOnLowMana == nil then config.huntRestOnLowMana = config.huntMedWhenIdle == true end
    config.huntRestStartManaPct = config.huntRestStartManaPct or config.huntMinManaPct or 20
    config.huntRestResumeManaPct = config.huntRestResumeManaPct or config.huntMedManaPct or 60
    -- Keep legacy names mirrored so older saved configs/UI snippets still behave.
    config.huntMedWhenIdle = config.huntRestOnLowMana
    config.huntMedManaPct = config.huntRestResumeManaPct
    config.huntPostKillDelaySec = config.huntPostKillDelaySec or 1
    config.huntNoProgressTimeoutSec = config.huntNoProgressTimeoutSec or 30
    config.huntCombatTimeoutSec = config.huntCombatTimeoutSec or 120
    config.huntRetargetCooldownSec = config.huntRetargetCooldownSec or 30
    if config.huntSkipPets == nil then config.huntSkipPets = true end
    if config.huntUseCamp == nil then config.huntUseCamp = false end
    config.huntCampRadius = config.huntCampRadius or 500
    config.huntCampX = tonumber(config.huntCampX or 0) ~= 0 and tonumber(config.huntCampX) or config.huntCampX
    config.huntCampY = tonumber(config.huntCampY or 0) ~= 0 and tonumber(config.huntCampY) or config.huntCampY
    config.huntCampZ = tonumber(config.huntCampZ or 0) ~= 0 and tonumber(config.huntCampZ) or config.huntCampZ
    config.huntCampZone = config.huntCampZone or ''

    config.huntIgnoreNames = config.huntIgnoreNames or {}
    for i, entry in ipairs(config.huntIgnoreNames) do
        if type(entry) == 'string' then
            config.huntIgnoreNames[i] = { text = entry, enabled = true }
        elseif type(entry) == 'table' then
            entry.text = entry.text or entry.name or entry.term or ''
            entry.enabled = (entry.enabled ~= false)
        else
            config.huntIgnoreNames[i] = { text = '', enabled = true }
        end
    end

    if config.huntPriorityEnabled == nil then config.huntPriorityEnabled = true end
    if type(config.huntPriorityNames) ~= 'table' or #config.huntPriorityNames == 0 then
        config.huntPriorityNames = defaultHuntPriorityRows()
    end
    for i, entry in ipairs(config.huntPriorityNames) do
        if type(entry) == 'string' then
            config.huntPriorityNames[i] = { text = entry, enabled = true }
        elseif type(entry) == 'table' then
            entry.text = entry.text or entry.name or entry.term or ''
            entry.enabled = (entry.enabled ~= false)
        else
            config.huntPriorityNames[i] = { text = '', enabled = true }
        end
    end

    if config.huntCorpseCleanupEnabled == nil then config.huntCorpseCleanupEnabled = false end
    config.huntCorpseCleanupLimit = tonumber(config.huntCorpseCleanupLimit or 200) or 200
    if config.huntCorpseCleanupLimit < 1 then config.huntCorpseCleanupLimit = 1 end
    config.huntCorpseCleanupCommand = config.huntCorpseCleanupCommand or '/hidecorpse all'
    config.huntCorpseCleanupLootedCommand = config.huntCorpseCleanupLootedCommand or '/hidecorpse looted'
    config.logMaxLines = tonumber(config.logMaxLines or 160) or 160
    if config.logMaxLines < 20 then config.logMaxLines = 20 end
    if config.logMaxLines > 1000 then config.logMaxLines = 1000 end
    if config.logShowInfo == nil then config.logShowInfo = true end
    if config.logShowSuccess == nil then config.logShowSuccess = true end
    if config.logShowWarn == nil then config.logShowWarn = true end
    if config.logShowError == nil then config.logShowError = true end
    if config.logShowDebug == nil then config.logShowDebug = true end
    if config.logShowGeneral == nil then config.logShowGeneral = true end
    if config.logShowSystem == nil then config.logShowSystem = true end
    if config.logShowTargeting == nil then config.logShowTargeting = true end
    if config.logShowHPAlerts == nil then config.logShowHPAlerts = true end
    if config.logShowHealing == nil then config.logShowHealing = true end
    if config.logShowBuffs == nil then config.logShowBuffs = true end
    if config.logShowCombat == nil then config.logShowCombat = true end
    if config.logShowLoot == nil then config.logShowLoot = true end
    if config.logShowBots == nil then config.logShowBots = true end
    if config.logShowTimestamps == nil then config.logShowTimestamps = true end
    if config.logAutoScroll == nil then config.logAutoScroll = true end

    config.huntDamageSpells = config.huntDamageSpells or {}
    for i, spell in ipairs(config.huntDamageSpells) do
        if type(spell) == 'string' then
            config.huntDamageSpells[i] = { kind = 'spell', spell = spell, enabled = true, minTargetHp = 10, maxTargetHp = 100, cooldownSec = 0, targetEffect = '' }
        elseif type(spell) == 'table' then
            -- Entries without an explicit kind are memorized spells, for
            -- backward compatibility with configs saved before item damage existed.
            local kind = tostring(spell.kind or 'spell'):lower()
            if kind == 'alt' or kind == 'alternate' or kind == 'alternate ability' then kind = 'aa' end
            if kind == 'disc' or kind == 'discipline' or kind == 'combatability' or kind == 'combat ability' then kind = 'combat' end
            if kind ~= 'item' and kind ~= 'aa' and kind ~= 'combat' then kind = 'spell' end
            spell.kind = kind
            if spell.kind == 'item' then
                spell.item = spell.item or spell.spell or spell.name or ''
            elseif spell.kind == 'aa' then
                spell.aa = spell.aa or spell.alt or spell.spell or spell.name or ''
                spell.command = spell.command or ''
            elseif spell.kind == 'combat' then
                spell.combat = spell.combat or spell.disc or spell.spell or spell.name or ''
                spell.command = spell.command or ''
            else
                spell.spell = spell.spell or spell.item or spell.name or ''
            end
            spell.enabled = (spell.enabled ~= false)
            spell.minTargetHp = tonumber(spell.minTargetHp or 10) or 10
            spell.maxTargetHp = tonumber(spell.maxTargetHp or 100) or 100
            spell.cooldownSec = tonumber(spell.cooldownSec or 0) or 0
            spell.targetEffect = trim(spell.targetEffect or spell.targetDebuff or spell.debuff or spell.effect or '')
        else
            config.huntDamageSpells[i] = { kind = 'spell', spell = '', enabled = true, minTargetHp = 10, maxTargetHp = 100, cooldownSec = 0, targetEffect = '' }
        end
    end

    -- Group advanced-loot normalization. The loot sequence is an ordered, editable
    -- list of command rows (like damage spells / command sets), each with its own
    -- optional post-command delay.
    if config.huntAdvLootEnabled == nil then config.huntAdvLootEnabled = false end
    config.huntAdvLootEveryKills = tonumber(config.huntAdvLootEveryKills or 3) or 3
    if config.huntAdvLootEveryKills < 1 then config.huntAdvLootEveryKills = 1 end
    config.huntAdvLootShowWindowCmd = config.huntAdvLootShowWindowCmd or ''
    config.huntAdvLootCommandDelayMs = tonumber(config.huntAdvLootCommandDelayMs or 250) or 250
    if config.huntAdvLootCommandDelayMs < 0 then config.huntAdvLootCommandDelayMs = 0 end
    config.huntAdvLootCommands = config.huntAdvLootCommands or {}
    for i, row in ipairs(config.huntAdvLootCommands) do
        if type(row) == 'string' then
            config.huntAdvLootCommands[i] = { command = row, enabled = true, delayMs = 0 }
        elseif type(row) == 'table' then
            row.command = row.command or row.cmd or ''
            row.enabled = (row.enabled ~= false)
            row.delayMs = tonumber(row.delayMs or 0) or 0
            if row.delayMs < 0 then row.delayMs = 0 end
        else
            config.huntAdvLootCommands[i] = { command = '', enabled = true, delayMs = 0 }
        end
    end

    -- Vendor Sell normalization. Selected slots are stored as a map
    -- keyed by inventory pack slot number. JSON-ish round trips can turn the keys
    -- into strings, so coerce them back to numbers and drop junk values.
    -- Vendor Sell is session-only and must start OFF every run, even if an
    -- older saved config somehow contains bagVendorEnabled=true.
    config.bagVendorEnabled = false
    do
        local rawSel = config.bagVendorSelectedSlots
        local sel = {}
        if type(rawSel) == 'table' then
            for k, v in pairs(rawSel) do
                local slot = tonumber(k)
                if slot and v then sel[slot] = true end
            end
        end
        config.bagVendorSelectedSlots = sel
    end
    config.bagVendorFreeSlotThreshold = tonumber(config.bagVendorFreeSlotThreshold or 4) or 4
    config.bagVendorFirstPackSlot = tonumber(config.bagVendorFirstPackSlot or 23) or 23
    config.bagVendorPackSlotCount = tonumber(config.bagVendorPackSlotCount or 12) or 12
    if config.bagVendorPackSlotCount < 1 then config.bagVendorPackSlotCount = 1 end
    config.bagVendorReturnAA = config.bagVendorReturnAA or '/alt activate 331'
    config.bagVendorAACooldownSec = tonumber(config.bagVendorAACooldownSec or 120) or 120
    if config.bagVendorAACooldownSec < 120 then config.bagVendorAACooldownSec = 120 end
    config.bagVendorAACooldownBufferSec = tonumber(config.bagVendorAACooldownBufferSec or 8) or 8
    if config.bagVendorAACooldownBufferSec < 0 then config.bagVendorAACooldownBufferSec = 0 end
    if config.bagVendorAACooldownBufferSec > 60 then config.bagVendorAACooldownBufferSec = 60 end
    config.bagVendorVendorName = config.bagVendorVendorName or 'Jeweler Imua'
    config.bagVendorTargetCmd = config.bagVendorTargetCmd or '/target npc "{vendor}"'
    config.bagVendorWarpToVendorCmd = ''
    config.bagVendorMerchantWindow = config.bagVendorMerchantWindow or 'MerchantWnd'
    config.bagVendorSellWindow = config.bagVendorSellWindow or 'LargeDialogWindow'
    config.bagVendorSellControl = config.bagVendorSellControl or 'LDW_YesButton'
    config.bagVendorSellNotify = config.bagVendorSellNotify or 'leftmouseup'
    config.bagVendorMerchantOpenWaitMs = tonumber(config.bagVendorMerchantOpenWaitMs or 8000) or 8000
    config.bagVendorPostSellWaitMs = tonumber(config.bagVendorPostSellWaitMs or 4000) or 4000
    if config.bagVendorPostSellWaitMs < 4000 then config.bagVendorPostSellWaitMs = 4000 end
    config.bagVendorPostWarpWaitMs = tonumber(config.bagVendorPostWarpWaitMs or 5000) or 5000
    if config.bagVendorPostWarpWaitMs < 5000 then config.bagVendorPostWarpWaitMs = 5000 end
    if config.bagVendorResumeHuntAfterSell == nil then config.bagVendorResumeHuntAfterSell = true end
    if config.bagVendorPauseHuntWhileSelling == nil then config.bagVendorPauseHuntWhileSelling = true end

    if type(config.emuBotRoster) ~= 'table' then config.emuBotRoster = {} end
    for i, row in ipairs(config.emuBotRoster) do
        if type(row) == 'string' then
            config.emuBotRoster[i] = { name = row, enabled = true }
        elseif type(row) == 'table' then
            row.name = tostring(row.name or row.Name or row.text or '')
            row.enabled = (row.enabled ~= false and row.UseBot ~= false)
        else
            config.emuBotRoster[i] = { name = '', enabled = true }
        end
    end
    config.emuBotCommandDelayMs = tonumber(config.emuBotCommandDelayMs or 500) or 500
    if config.emuBotCommandDelayMs < 0 then config.emuBotCommandDelayMs = 0 end
    config.emuBotStanceIndex = tonumber(config.emuBotStanceIndex or 5) or 5
    if config.emuBotStanceIndex < 1 then config.emuBotStanceIndex = 1 end
    if config.emuBotStanceIndex > #EMU_BOT_STANCES then config.emuBotStanceIndex = #EMU_BOT_STANCES end
    config.emuBotCasterRange = tonumber(config.emuBotCasterRange or 150) or 150
    if config.emuBotCasterRange < 1 then config.emuBotCasterRange = 1 end
    config.emuBotCasterRangeMode = tostring(config.emuBotCasterRangeMode or 'target')
    local rangeModeValid = false
    for _, mode in ipairs(EMU_CASTER_RANGE_MODES) do
        if config.emuBotCasterRangeMode == mode then rangeModeValid = true; break end
    end
    if not rangeModeValid then config.emuBotCasterRangeMode = 'target' end
    config.emuBotTargetWaitMs = tonumber(config.emuBotTargetWaitMs or 3000) or 3000
    if config.emuBotTargetWaitMs < 500 then config.emuBotTargetWaitMs = 500 end
    if config.emuFormationUseBotRoster == nil then config.emuFormationUseBotRoster = false end
    config.emuFormationDistance = tonumber(config.emuFormationDistance or 10) or 10
    if config.emuFormationDistance < 1 then config.emuFormationDistance = 1 end
    config.emuFormationDirection = tostring(config.emuFormationDirection or 'north'):lower()
    if config.emuFormationDirection ~= 'north'
        and config.emuFormationDirection ~= 'south'
        and config.emuFormationDirection ~= 'west'
        and config.emuFormationDirection ~= 'east'
    then
        config.emuFormationDirection = 'north'
    end
    config.emuFormationDelayMs = tonumber(config.emuFormationDelayMs or 100) or 100
    if config.emuFormationDelayMs < 0 then config.emuFormationDelayMs = 0 end
    config.emuFormationCommandTemplate = config.emuFormationCommandTemplate or '/dex {name} /nav locxyz {x} {y} {z} distance=0.00'

    -- Follow/assist is session-only like hunting. botMode stores the selected
    -- mode; Start is required to actually run it.
    if config.droidAssistEnabled == true then config.botMode = 'Assist' end
    config.droidAssistEnabled = false
    config.droidAssistMaster = trim(config.droidAssistMaster or '')
    config.droidAssistMasterID = tonumber(config.droidAssistMasterID or 0) or 0
    if config.droidAssistFollowEnabled == nil then config.droidAssistFollowEnabled = true end
    config.droidAssistFollowEnabled = (config.droidAssistFollowEnabled == true)
    if config.droidAssistCombatEnabled == nil then config.droidAssistCombatEnabled = true end
    config.droidAssistCombatEnabled = (config.droidAssistCombatEnabled == true)
    config.droidAssistCastDamage = (config.droidAssistCastDamage == true)
    config.huntDexWarpSameZoneOnly = (config.huntDexWarpSameZoneOnly == true)
    config.droidAssistAssistAtPct = tonumber(config.droidAssistAssistAtPct or 98) or 98
    if config.droidAssistAssistAtPct < 1 then config.droidAssistAssistAtPct = 1 end
    if config.droidAssistAssistAtPct > 100 then config.droidAssistAssistAtPct = 100 end
    config.droidAssistPulseMs = tonumber(config.droidAssistPulseMs or 500) or 500
    if config.droidAssistPulseMs < 100 then config.droidAssistPulseMs = 100 end
    config.droidAssistTargetWaitMs = tonumber(config.droidAssistTargetWaitMs or 250) or 250
    if config.droidAssistTargetWaitMs < 0 then config.droidAssistTargetWaitMs = 0 end
    if config.droidAssistPauseDuringHunt == nil then config.droidAssistPauseDuringHunt = true end
    if config.droidAssistStandToFollow == nil then config.droidAssistStandToFollow = true end
    config.droidAssistSitWhenStopped = (config.droidAssistSitWhenStopped == true)
    if config.droidAssistUseStick == nil then config.droidAssistUseStick = true end
    config.droidAssistStickCmd = config.droidAssistStickCmd or 'snaproll behind 98.5%% moveback uw'
    config.droidAssistAttackCmd = config.droidAssistAttackCmd or '/attack on'
    config.droidAssistStopAttackCmd = config.droidAssistStopAttackCmd or '/attack off'
    config.droidAssistFollowCmdTemplate = config.droidAssistFollowCmdTemplate or '/afollow spawn {id}'
    config.droidAssistFollowUseWarp = (config.droidAssistFollowUseWarp == true)
    config.droidAssistWarpFollowDistance = tonumber(config.droidAssistWarpFollowDistance or 75) or 75
    if config.droidAssistWarpFollowDistance < 5 then config.droidAssistWarpFollowDistance = 5 end
    if config.droidAssistWarpFollowDistance > 1000 then config.droidAssistWarpFollowDistance = 1000 end
    config.droidAssistWarpFollowCmdTemplate = '/squelch /nav locxyz {x} {y} {z} log=off distance=12'
    config.droidAssistFollowOffCmd = config.droidAssistFollowOffCmd or '/afollow off'
    config.droidAssistStickOffCmd = config.droidAssistStickOffCmd or '/squelch /stick off'

    config.uiTheme = tostring(config.uiTheme or 'BLACK'):upper()
    if HW_UI_THEMES and not HW_UI_THEMES[config.uiTheme] then config.uiTheme = 'BLACK' end
    config.uiOpacity = tonumber(config.uiOpacity or 96) or 96
    if config.uiOpacity < 35 then config.uiOpacity = 35 end
    if config.uiOpacity > 100 then config.uiOpacity = 100 end
    config.uiLockWindow = (config.uiLockWindow == true)
    config.uiStartMinimized = (config.uiStartMinimized == true)
    config.xpTrackHorizonSec = tonumber(config.xpTrackHorizonSec or 300) or 300
    if config.xpTrackHorizonSec < 60 then config.xpTrackHorizonSec = 60 end
    if config.xpTrackHorizonSec > 3600 then config.xpTrackHorizonSec = 3600 end
    config.xpTrackMinDataSec = tonumber(config.xpTrackMinDataSec or 30) or 30
    if config.xpTrackMinDataSec < 5 then config.xpTrackMinDataSec = 5 end
    if config.xpTrackMinDataSec > 300 then config.xpTrackMinDataSec = 300 end
    config.xpTrackSampleIntervalSec = tonumber(config.xpTrackSampleIntervalSec or 15) or 15
    if config.xpTrackSampleIntervalSec < 1 then config.xpTrackSampleIntervalSec = 1 end
    if config.xpTrackSampleIntervalSec > 60 then config.xpTrackSampleIntervalSec = 60 end
    config.xpTrackMaxHistorySec = tonumber(config.xpTrackMaxHistorySec or 3600) or 3600
    if config.xpTrackMaxHistorySec < config.xpTrackHorizonSec then config.xpTrackMaxHistorySec = config.xpTrackHorizonSec end
    if config.xpTrackMaxHistorySec > 7200 then config.xpTrackMaxHistorySec = 7200 end
    if isStartup and config.uiStartMinimized then
        state.minimized = true
        state.openGUI = false
    end
    if not isStartup then
        config.huntEnabled = prevHunt
        config.bagVendorEnabled = prevVendor
        config.droidAssistEnabled = prevAssist
        if prevHunt or prevAssist then config.botMode = prevMode end
    end
    if config.rgPauseEnabled == nil then config.rgPauseEnabled = true end
    config.rgToggleCmd = config.rgToggleCmd or '/lua pause rgmercs'
end

function droidBotPresetIndexPath()
    return string.format('%s/droidbot_presets_index.lua', mq.configDir or '.')
end

function droidBotPresetPath(name)
    local clean = trim(name or '')
    if clean == '' then return nil end
    return string.format('%s/droidbot_preset_%s.lua', mq.configDir or '.', sanitize(clean):lower())
end

function listConfigPresets()
    local names, seen = {}, {}
    local saved = readSavedConfig(droidBotPresetIndexPath())
    if type(saved) == 'table' then
        for _, entry in ipairs(saved) do
            local clean = trim(entry)
            local key = clean:lower()
            if clean ~= '' and not seen[key] then
                local path = droidBotPresetPath(clean)
                if path and readSavedConfig(path) then
                    seen[key] = true
                    names[#names + 1] = clean
                end
            end
        end
    end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

local function writePresetIndex(names)
    local path = droidBotPresetIndexPath()
    local temporary = path .. '.tmp'
    local file = io.open(temporary, 'w')
    if not file then return false end
    local wrote = file:write('return ' .. serialize(names) .. '\n')
    local closed = file:close()
    if not wrote or not closed then
        os.remove(temporary)
        return false
    end
    os.remove(path)
    local ok = os.rename(temporary, path)
    if not ok then
        os.remove(temporary)
        return false
    end
    return true
end

function saveConfigPreset(name)
    local clean = trim(name or '')
    local path = droidBotPresetPath(clean)
    if not path then
        echoStatus('warn', 'Preset name cannot be empty.')
        return false
    end
    ensurePetCommandSets()
    local presetData = {}
    for k, v in pairs(config) do presetData[k] = v end
    presetData.huntEnabled = false
    presetData.bagVendorEnabled = false
    presetData.droidAssistEnabled = false

    local temporary = path .. '.tmp'
    local file, err = io.open(temporary, 'w')
    if not file then
        echoStatus('error', 'Could not write preset %s: %s', clean, tostring(err))
        return false
    end
    local wrote, writeErr = file:write('return ' .. serialize(presetData) .. '\n')
    local closed, closeErr = file:close()
    if not wrote or not closed or not loadfile(temporary) then
        os.remove(temporary)
        echoStatus('error', 'Could not save preset %s: %s', clean, tostring(writeErr or closeErr or 'invalid lua'))
        return false
    end
    os.remove(path)
    local ok, renameErr = os.rename(temporary, path)
    if not ok then
        os.remove(temporary)
        echoStatus('error', 'Could not finalize preset %s: %s', clean, tostring(renameErr))
        return false
    end

    local names = listConfigPresets()
    local exists = false
    for i, existing in ipairs(names) do
        if existing:lower() == clean:lower() then
            names[i] = clean
            exists = true
            break
        end
    end
    if not exists then names[#names + 1] = clean end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    writePresetIndex(names)
    state.presetListCache = names
    echoStatus('success', 'Saved preset "%s".', clean)
    return true
end

function loadConfigPreset(name)
    local clean = trim(name or '')
    local path = droidBotPresetPath(clean)
    if not path then
        echoStatus('warn', 'Specify a preset name to load.')
        return false
    end
    local loaded = readSavedConfig(path)
    if not loaded then
        echoStatus('warn', 'Preset "%s" not found or unreadable.', clean)
        return false
    end
    applyLoadedConfig(loaded, false)
    markConfigDirty()
    echoStatus('success', 'Loaded preset "%s".', clean)
    return true
end

function deleteConfigPreset(name)
    local clean = trim(name or '')
    local path = droidBotPresetPath(clean)
    if not path then return false end
    os.remove(path)
    local names = listConfigPresets()
    local kept = {}
    for _, existing in ipairs(names) do
        if existing:lower() ~= clean:lower() then kept[#kept + 1] = existing end
    end
    writePresetIndex(kept)
    state.presetListCache = kept
    echoStatus('info', 'Deleted preset "%s".', clean)
    return true
end

function importCharacterProfile(charName, serverOverride)
    local char = trim(charName or '')
    if char == '' then
        echoStatus('warn', 'Enter a character name to copy settings from.')
        return false
    end
    local server = trim(serverOverride or '')
    if server == '' then
        server = safeCall(function() return mq.TLO.EverQuest.Server() end, '') or ''
    end
    if server == '' then
        echoStatus('warn', 'Current server name is unavailable.')
        return false
    end
    local sourcePath = string.format('%s/healthwatch_%s_%s.lua', mq.configDir or '.', sanitize(server), sanitize(char))
    local loaded = readSavedConfig(sourcePath)
    if not loaded then
        echoStatus('warn', 'No saved DroidBot profile found for %s on %s.', char, server)
        return false
    end
    applyLoadedConfig(loaded, false)
    markConfigDirty()
    echoStatus('success', 'Imported DroidBot settings from %s (%s).', char, server)
    return true
end

local function track(newVal, oldVal)
    if newVal ~= oldVal then
        state.dirty         = true
        state.lastDirtyTime = mq.gettime()
    end
    return newVal
end

-- ============================================================
-- ACTION QUEUE
-- ============================================================
function normalizeActionQueueBounds()
    if type(state.actionQueue) ~= 'table' then state.actionQueue = {} end

    local head = tonumber(state.actionQueueHead)
    local tail = tonumber(state.actionQueueTail)
    if not head or not tail then
        head = 1
        tail = #state.actionQueue
    end
    if tail < head - 1 then
        head = 1
        tail = 0
    end

    state.actionQueueHead = head
    state.actionQueueTail = tail
    return state.actionQueue, head, tail
end

function actionQueueCount()
    local _, head, tail = normalizeActionQueueBounds()
    if tail < head then return 0 end
    return tail - head + 1
end

function compactActionQueue(force)
    local queue, head, tail = normalizeActionQueueBounds()
    local count = actionQueueCount()
    if count <= 0 then
        state.actionQueue = {}
        state.actionQueueHead = 1
        state.actionQueueTail = 0
        return
    end

    if not force and head > -64 and head < 64 then return end

    local compacted = {}
    for i = head, tail do
        compacted[#compacted + 1] = queue[i]
    end
    state.actionQueue = compacted
    state.actionQueueHead = 1
    state.actionQueueTail = count
end

function clearActionQueue()
    state.actionQueue = {}
    state.actionQueueHead = 1
    state.actionQueueTail = 0
    state.epicActionQueued = false
    state.epicLootQueued = false
end

function isHealAction(action)
    local kind = action and action.type
    return kind == 'self' or kind == 'pet' or kind == 'selfhealitem' or kind == 'selfhealaction'
end

local function queueAction(action)
    compactActionQueue(false)
    local queue, head, tail = normalizeActionQueueBounds()

    -- Avoid duplicate pending actions of the same logical kind.
    -- Summons are unique by pet name. Pet buffs are unique by spell.
    for i = head, tail do
        local a = queue[i]
        if a and a.type == action.type then
            if a.type == 'summon' then
                if a.name == action.name then
                    if not action.automatic then queue[i] = action end
                    return
                end
            elseif a.type == 'petbuff' then
                if (a.name or a.spell) == (action.name or action.spell)
                    and normalizePetBuffKind(a.kind or 'spell') == normalizePetBuffKind(action.kind or 'spell') then
                    if not action.automatic then queue[i] = action end
                    return
                end
            elseif a.type == 'playerbuff' then
                if a.name == action.name and a.kind == action.kind then
                    if action.force == true or not action.automatic then queue[i] = action end
                    return
                end
            elseif a.type == 'pet' then
                if action.force then queue[i] = action end
                return
            elseif a.type == 'selfhealitem' then
                if a.name == action.name then return end
            elseif a.type == 'selfhealaction' then
                if a.name == action.name and a.kind == action.kind then return end
            elseif a.type == 'petattack' then
                if a.targetId == action.targetId then return end
            elseif a.type == 'summoncompanion' then
                if not action.automatic then queue[i] = action end
                return
            elseif a.type == 'huntengage' then
                if action.defensive then
                    queue[i] = action
                elseif (a.defensive and a.targetId ~= state.huntDefenderId)
                    or (not a.defensive and action.previousTargetId == nil) then
                    queue[i] = action
                end
                return
            elseif a.type == 'huntdamage' then
                if action.manual or a.targetId ~= action.targetId then queue[i] = action end
                return
            elseif a.type == 'huntcontrol' then
                if a.targetId ~= action.targetId then queue[i] = action end
                return
            elseif a.type == 'corpsecleanup' then
                if action.force then queue[i] = action end
                return
            elseif a.type == 'petcommands' then
                if a.reason == action.reason and a.onlyEnabled == action.onlyEnabled and a.setIndex == action.setIndex then return end
            elseif a.type == 'petcommand' then
                if a.command == action.command then return end
            elseif a.type == 'advloot' then
                return
            elseif a.type == 'mq2meleeresume' then
                return
            elseif a.type == 'bagvendorsell' then
                if action.manual then a.manual = true end
                return
            elseif a.type == 'bagvendortest' then
                return
            elseif a.type == 'emubot' then
                if a.command == action.command then return end
            elseif a.type == 'emuformation' then
                if a.shape == action.shape
                    and tonumber(a.distance or config.emuFormationDistance) == tonumber(action.distance or config.emuFormationDistance)
                    and tostring(a.direction or config.emuFormationDirection or '') == tostring(action.direction or config.emuFormationDirection or '')
                then
                    return
                end
            else
                return
            end
        end
    end
    -- Heals must preempt hunting actions. The previous metrics build could
    -- leave heals behind hunt engage/damage actions, which made it look like
    -- healing stopped during hunting.
    if isHealAction(action) then
        head = head - 1
        queue[head] = action
        state.actionQueueHead = head
    else
        tail = tail + 1
        queue[tail] = action
        state.actionQueueTail = tail
    end
end

-- ============================================================
-- ALERT / COOLDOWN LOGIC
-- ============================================================
local function cooldownElapsed(key, cooldownSec)
    cooldownSec = math.max(0, tonumber(cooldownSec) or config.alertCooldownSec)
    local now = mq.gettime()
    if not state.lastAlert[key] or (now - state.lastAlert[key]) >= cooldownSec * 1000 then
        state.lastAlert[key] = now
        return true
    end
    return false
end

local function cooldownReady(key, cooldownSec)
    cooldownSec = math.max(0, tonumber(cooldownSec) or config.alertCooldownSec)
    local now = mq.gettime()
    return (not state.lastAlert[key]) or ((now - state.lastAlert[key]) >= cooldownSec * 1000)
end

local function markCooldown(key)
    state.lastAlert[key] = mq.gettime()
end

local function alertMessage(message, beep)
    echoStatus('warn', '%s', message)
    if beep then mq.cmd('/beep') end
    if config.flashOnAlert then mq.cmd('/flash') end
end

function droidBotSessionSummary()
    local m = metrics()
    local uptime = os.time() - (tonumber(m.startedAt) or os.time())
    return string.format('session %s, %d confirmed kills', formatDuration(uptime), tonumber(m.killsDetected) or 0)
end

-- Call when automation stops or pauses without the user asking for it.
function droidBotNotifyStop(reason)
    echoStatus('warn', 'Unexpected stop: %s (%s)', reason, droidBotSessionSummary())
    if config.beepOnUnexpectedStop then mq.cmd('/beep') end
    if config.flashOnAlert then mq.cmd('/flash') end
end

-- ============================================================
-- XP / AA PROGRESS METRICS
-- ============================================================
local function normalizePct(value)
    value = tonumber(value)
    if not value or value < 0 then return nil end
    -- Some TLOs report 0.0-1.0 while the common MQ percent TLOs report 0-100.
    if value <= 1 then value = value * 100 end
    if value > 100 then return nil end
    return value
end

local function getLevelForMetrics()
    local level = tonumber(safeCall(function() return mq.TLO.Me.Level() end, nil))
    if level and level > 0 then return level end
    return nil
end

local function getExpPctForMetrics()
    return normalizePct(
        safeCall(function() return mq.TLO.Me.PctExp() end, nil)
        or safeCall(function() return mq.TLO.Me.PctEXP() end, nil)
        or safeCall(function() return mq.TLO.Me.Exp() end, nil)
    )
end

local function getAAPctForMetrics()
    return normalizePct(
        safeCall(function() return mq.TLO.Me.PctAAExp() end, nil)
        or safeCall(function() return mq.TLO.Me.PctAAEXP() end, nil)
        or safeCall(function() return mq.TLO.Me.AAExp() end, nil)
        or safeCall(function() return mq.TLO.Me.PctAAXP() end, nil)
    )
end

local function getAAPointsForMetrics()
    local points = tonumber(
        safeCall(function() return mq.TLO.Me.AAPoints() end, nil)
        or safeCall(function() return mq.TLO.Me.CurrentAA() end, nil)
        or safeCall(function() return mq.TLO.Me.UnspentAA() end, nil)
    )
    if points and points >= 0 then return points end
    return nil
end

local function resetMetrics()
    state.metrics = {
        startedAt = os.time(),
        targetsFound = 0,
        mobsEngaged = 0,
        killsDetected = 0,
        ignoredTargets = 0,
        meleeCommands = 0,
        positioningCommands = 0,
        petAttacks = 0,
        petAutoassistCommands = 0,
        petCommandListsSent = 0,
        petCommandsSent = 0,
        advLootRuns = 0,
        corpseCleanups = 0,
        dexWarpRelays = 0,
        petCommandPresets = 0,
        damageCasts = 0,
        damageCastFails = 0,
        selfHeals = 0,
        petHeals = 0,
        selfHealItemClicks = 0,
        petBuffCasts = 0,
        playerBuffCasts = 0,
        petSummons = 0,
        companionRecalls = 0,
        manaRests = 0,
        mq2MeleeSuspends = 0,
        mq2MeleeResumes = 0,
        bagVendorTrips = 0,
        emuBotCommands = 0,
        emuFormationCommands = 0,
        droidFollowStarts = 0,
        droidAssistEngages = 0,
        lastTargetName = '',
        lastSpellCast = '',
        lastRestMana = 0,
        xpMetricReady = false,
        expMetricReady = false,
        aaMetricReady = false,
        progressLastSampleMs = 0,
        startLevel = 0,
        lastLevel = 0,
        startExpPct = 0,
        lastExpPct = 0,
        expPctGained = 0,
        levelsGained = 0,
        xpTrackHistory = {},
        xpTrackLastHistorySec = 0,
        startAAPoints = 0,
        lastAAPoints = 0,
        startAAPct = 0,
        lastAAPct = 0,
        aaPctGained = 0,
        aaPointsGained = 0,
        aaTrackHistory = {},
    }
end

local function ensureProgressMetricFields()
    local m = metrics()
    if m.startedAt == nil then m.startedAt = os.time() end
    if m.expMetricReady == nil then m.expMetricReady = false end
    if m.aaMetricReady == nil then m.aaMetricReady = false end
    if m.xpMetricReady == nil then m.xpMetricReady = (m.expMetricReady == true or m.aaMetricReady == true) end
    if m.corpseCleanups == nil then m.corpseCleanups = 0 end
    if m.selfHealItemClicks == nil then m.selfHealItemClicks = 0 end
    if m.emuBotCommands == nil then m.emuBotCommands = 0 end
    if m.emuFormationCommands == nil then m.emuFormationCommands = 0 end
    if m.droidFollowStarts == nil then m.droidFollowStarts = 0 end
    if m.droidAssistEngages == nil then m.droidAssistEngages = 0 end
    if m.expPctGained == nil then m.expPctGained = 0 end
    if m.levelsGained == nil then m.levelsGained = 0 end
    if m.aaPctGained == nil then m.aaPctGained = 0 end
    if m.aaPointsGained == nil then m.aaPointsGained = 0 end
    if m.progressLastSampleMs == nil then m.progressLastSampleMs = 0 end
    if type(m.xpTrackHistory) ~= 'table' then m.xpTrackHistory = {} end
    if type(m.aaTrackHistory) ~= 'table' then m.aaTrackHistory = {} end
    if m.xpTrackLastHistorySec == nil then m.xpTrackLastHistorySec = 0 end
end

local function pruneProgressHistory(history, nowSec, maxAgeSec)
    if type(history) ~= 'table' then return end
    maxAgeSec = tonumber(maxAgeSec or 3600) or 3600
    while #history > 0 and (nowSec - (tonumber(history[1].t or 0) or 0)) > maxAgeSec do
        table.remove(history, 1)
    end
end

local function recordProgressHistorySample(m, nowSec)
    nowSec = tonumber(nowSec or os.time()) or os.time()
    local interval = tonumber(config.xpTrackSampleIntervalSec or 15) or 15
    if interval < 1 then interval = 1 end

    local hasHistory = (#m.xpTrackHistory > 0 or #m.aaTrackHistory > 0)
    if hasHistory and (nowSec - (tonumber(m.xpTrackLastHistorySec or 0) or 0)) < interval then
        return
    end

    local maxAge = tonumber(config.xpTrackMaxHistorySec or 3600) or 3600
    if m.expMetricReady == true then
        table.insert(m.xpTrackHistory, { t = nowSec, total = tonumber(m.expPctGained or 0) or 0 })
        pruneProgressHistory(m.xpTrackHistory, nowSec, maxAge)
    end
    if m.aaMetricReady == true then
        table.insert(m.aaTrackHistory, { t = nowSec, total = tonumber(m.aaPctGained or 0) or 0 })
        pruneProgressHistory(m.aaTrackHistory, nowSec, maxAge)
    end
    m.xpTrackLastHistorySec = nowSec
end

local function progressHistoryRate(history, currentTotal, horizonSec, minDataSec, nowSec)
    if type(history) ~= 'table' or #history < 2 then return nil, 0, 0 end
    currentTotal = tonumber(currentTotal or 0) or 0
    horizonSec = tonumber(horizonSec or 300) or 300
    minDataSec = tonumber(minDataSec or 30) or 30
    nowSec = tonumber(nowSec or os.time()) or os.time()

    local baseline = history[1]
    for i = #history, 1, -1 do
        local sample = history[i]
        if (nowSec - (tonumber(sample.t or 0) or 0)) >= horizonSec then
            baseline = sample
            break
        end
    end

    local elapsed = nowSec - (tonumber(baseline.t or nowSec) or nowSec)
    if elapsed < minDataSec then return nil, elapsed, 0 end

    local delta = currentTotal - (tonumber(baseline.total or currentTotal) or currentTotal)
    if delta < 0 then return nil, elapsed, delta end
    return delta / math.max(1, elapsed), elapsed, delta
end

local function formatRatePct(rate, multiplier)
    if not rate then return 'waiting' end
    return string.format('%.2f%%', (tonumber(rate or 0) or 0) * (multiplier or 1))
end

local function formatEta(seconds)
    seconds = tonumber(seconds)
    if not seconds or seconds <= 0 or seconds > 31536000 then return 'unknown' end
    if seconds >= 86400 then
        local days = math.floor(seconds / 86400)
        local hours = math.floor((seconds % 86400) / 3600)
        local minutes = math.floor((seconds % 3600) / 60)
        return string.format('%dd %02dh %02dm', days, hours, minutes)
    end
    return formatDuration(seconds)
end

local function progressHorizonSnapshot(m)
    local nowSec = os.time()
    local horizon = tonumber(config.xpTrackHorizonSec or 300) or 300
    local minData = tonumber(config.xpTrackMinDataSec or 30) or 30
    local xpRate, xpElapsed = progressHistoryRate(m.xpTrackHistory, m.expPctGained, horizon, minData, nowSec)
    local aaRate, aaElapsed = progressHistoryRate(m.aaTrackHistory, m.aaPctGained, horizon, minData, nowSec)

    local expPct = tonumber(m.lastExpPct or 0) or 0
    local aaPct = tonumber(m.lastAAPct or 0) or 0
    local ttl = (xpRate and xpRate > 0) and ((100 - expPct) / xpRate) or nil
    local taa = (aaRate and aaRate > 0) and ((100 - aaPct) / aaRate) or nil

    return {
        horizonSec = horizon,
        xpElapsed = xpElapsed or 0,
        aaElapsed = aaElapsed or 0,
        xpRate = xpRate,
        aaRate = aaRate,
        xpDelta = xpRate and (xpRate * math.max(1, xpElapsed or 0)) or nil,
        aaDelta = aaRate and (aaRate * math.max(1, aaElapsed or 0)) or nil,
        timeToLevel = formatEta(ttl),
        timeToAA = formatEta(taa),
    }
end

local function updateProgressMetrics(force)
    local m = metrics()
    local nowMs = mq.gettime()
    if not force and (nowMs - (tonumber(m.progressLastSampleMs or 0) or 0)) < 1000 then return end
    ensureProgressMetricFields()
    m.progressLastSampleMs = nowMs

    local level            = getLevelForMetrics()
    local expPct           = getExpPctForMetrics()
    local aaPts            = getAAPointsForMetrics()
    local aaPct            = getAAPctForMetrics()

    -- XP baseline is separate from AA baseline so one missing TLO does not make
    -- the other one start with a false gain later.
    if m.expMetricReady ~= true then
        if level and expPct then
            m.startLevel = level
            m.lastLevel = level
            m.startExpPct = expPct
            m.lastExpPct = expPct
            m.expMetricReady = true
        end
    elseif level and expPct then
        -- XP is tracked as percent-of-level gained. Level-ups add 100% each.
        local previousTotal = ((tonumber(m.lastLevel or level) or level) * 100) + (tonumber(m.lastExpPct or expPct) or expPct)
        local currentTotal  = (level * 100) + expPct
        local delta         = currentTotal - previousTotal
        if delta > 0 and delta < 1000 then
            m.expPctGained = (tonumber(m.expPctGained or 0) or 0) + delta
            m.levelsGained = math.max(0, level - (tonumber(m.startLevel or level) or level))
        end
        m.lastLevel = level
        m.lastExpPct = expPct
    end

    if m.aaMetricReady ~= true then
        if aaPts then
            m.startAAPoints = aaPts
            m.lastAAPoints = aaPts
        end
        if aaPct then
            m.startAAPct = aaPct
            m.lastAAPct = aaPct
        end
        if aaPts or aaPct then
            m.aaMetricReady = true
        end
    else
        -- AA progress is tracked as a decimal AA count when both unspent AA and
        -- AA% are available. If AA% is not exposed, unspent AA point increases
        -- are still counted.
        local previousAAPoints = tonumber(m.lastAAPoints or aaPts or 0) or 0

        if aaPct then
            if m.lastAAPct ~= nil then
                local curPts = tonumber(aaPts or previousAAPoints) or previousAAPoints
                local previousTotal = (previousAAPoints * 100) + (tonumber(m.lastAAPct or aaPct) or aaPct)
                local currentTotal = (curPts * 100) + aaPct
                local delta = currentTotal - previousTotal
                if delta > 0 and delta < 100000 then
                    m.aaPctGained = (tonumber(m.aaPctGained or 0) or 0) + delta
                elseif delta < -50 then
                    -- Likely AA spending. Do not let spending create negative gain.
                end
            end
            m.lastAAPct = aaPct
        end

        if aaPts then
            local pointDelta = aaPts - previousAAPoints
            if pointDelta > 0 and pointDelta < 1000 then
                m.aaPointsGained = (tonumber(m.aaPointsGained or 0) or 0) + pointDelta
                if not aaPct then
                    m.aaPctGained = (tonumber(m.aaPctGained or 0) or 0) + (pointDelta * 100)
                end
            end
            m.lastAAPoints = aaPts
        end
    end

    m.xpMetricReady = (m.expMetricReady == true or m.aaMetricReady == true)
    recordProgressHistorySample(m, os.time())
end

local function resetProgressMetricsOnly()
    local m = metrics()
    m.xpMetricReady = false
    m.expMetricReady = false
    m.aaMetricReady = false
    m.progressLastSampleMs = 0
    m.startLevel = 0
    m.lastLevel = 0
    m.startExpPct = 0
    m.lastExpPct = 0
    m.expPctGained = 0
    m.levelsGained = 0
    m.xpTrackHistory = {}
    m.xpTrackLastHistorySec = 0
    m.startAAPoints = 0
    m.lastAAPoints = 0
    m.startAAPct = 0
    m.lastAAPct = 0
    m.aaPctGained = 0
    m.aaPointsGained = 0
    m.aaTrackHistory = {}
    updateProgressMetrics(true)
end

-- Some MQ builds may not expose Pet.Combat(); guard the read so a missing
-- member never throws and stalls the main loop.
local function petInCombat()
    return safeCall(function() return mq.TLO.Pet.Combat() end, false) == true
end

function petSpawnIsEligible(spawn)
    if not spawn or not safeCall(function() return spawn() end, false) then return false end
    local spawnType = safeCall(function() return spawn.Type() end, '') or ''
    if spawnType ~= '' and spawnType ~= 'NPC' and spawnType ~= 'Pet' then return false end
    local masterId = tonumber(safeCall(function() return spawn.Master.ID() end, nil)) or 0
    local meId = tonumber(safeCall(function() return mq.TLO.Me.ID() end, nil)) or 0
    return masterId <= 0 or meId <= 0 or masterId == meId
end

-- Never return/cache a Spawn object from this helper. Pet deaths/despawns can
-- invalidate spawn handles between frames, so this returns only plain values.
local function getPetInfo(name, index)
    if not hasSpell(name) then return nil end

    local query = '= ' .. name
    local spawn = safeCall(function() return mq.TLO.Spawn(query) end, nil)
    if not petSpawnIsEligible(spawn) then
        spawn = nil
        -- A nearer same-name pet may belong to somebody else.
        for index = 2, 8 do
            local candidate = safeCall(function() return mq.TLO.NearestSpawn(string.format('%d,%s', index, query)) end, nil)
            if not candidate or not safeCall(function() return candidate() end, false) then break end
            if petSpawnIsEligible(candidate) then
                spawn = candidate
                break
            end
        end
    end
    if not spawn then return nil end
    local hp = huntNpcHealth(spawn)
    if not hp then return nil end

    local id = tonumber(safeCall(function() return spawn.ID() end, 0) or 0) or 0
    if id <= 0 then return nil end

    local distance = tonumber(safeCall(function() return spawn.Distance3D() end, nil)
        or safeCall(function() return spawn.Distance() end, 0)
        or 0) or 0

    -- Some MQ builds expose a spawn's current target through Target, while
    -- others expose enough information through TargetOfTarget. Both are
    -- wrapped because pet target members differ across emu/MQ builds.
    local targetId = tonumber(safeCall(function() return spawn.Target.ID() end, 0) or 0) or 0
    if targetId <= 0 then
        targetId = tonumber(safeCall(function() return spawn.TargetOfTarget.ID() end, 0) or 0) or 0
    end

    return { index = index or 0, name = name, id = id, hp = hp, distance = distance, targetId = targetId }
end

local function getPetInfoById(id, expectedName)
    id = tonumber(id or 0) or 0
    if id <= 0 then return nil end

    local spawn = safeCall(function() return mq.TLO.Spawn(string.format('id %d', id)) end, nil)
    if not petSpawnIsEligible(spawn) or tonumber(spawn.ID()) ~= id then return nil end
    local hp = huntNpcHealth(spawn)
    if not hp then return nil end

    local name = safeCall(function() return spawn.CleanName() end, nil)
        or safeCall(function() return spawn.Name() end, '')
        or ''
    if hasSpell(expectedName) and name ~= '' and name ~= expectedName then
        -- Some servers add suffixes/titles, so only reject obvious non-matches.
        if not name:lower():find(expectedName:lower(), 1, true) then return nil end
    end

    return { name = name, id = id, hp = hp, spawn = spawn }
end

local function getLivePets()
    local pets, seen = {}, {}
    for i = 1, 3 do
        local name = config.petNames[i]
        local pet = getPetInfo(name, i)
        if pet and not seen[pet.id] then
            seen[pet.id] = true
            pets[#pets + 1] = pet
        end
    end
    return pets
end

local function spawnHasBuffById(petInfo, buffName)
    if not petInfo or not hasSpell(buffName) then return false end

    -- Re-fetch the spawn immediately before checking the buff so we do not use
    -- an object captured before the pet died/despawned.
    local current = getPetInfoById(petInfo.id, petInfo.name)
    if not current or not current.spawn then return false end
    local spawn = current.spawn

    -- Most MQ builds support Spawn.Buff("name"). The wrappers protect against
    -- missing members; the re-validation above avoids stale/dead pet handles.
    local value = safeCall(function() return spawn.Buff(buffName)() end, false)
    if value then return true end

    value = safeCall(function() return spawn.Buff(buffName).ID() end, 0)
    if (tonumber(value) or 0) > 0 then return true end

    value = safeCall(function() return spawn.FindBuff(buffName)() end, false)
    if value then return true end

    value = safeCall(function() return spawn.FindBuff(buffName).ID() end, 0)
    if (tonumber(value) or 0) > 0 then return true end

    return false
end

-- ============================================================
-- SPELL HELPERS
-- ============================================================
function memorizedSpellBaseKey(name)
    local lower = trim(name):lower()
    local base = lower:match('^(.-)%s+rk%.?%s+ii?i?$')
    return base or lower
end

function refreshMemorizedSpellCache(force)
    local now = mq.gettime()
    if not force
        and type(state.memorizedSpellList) == 'table'
        and type(state.memorizedSpellMap) == 'table'
        and type(state.memorizedSpellRanks) == 'table'
        and (now - (tonumber(state.memorizedSpellScanAt or 0) or 0)) < 250
    then
        return state.memorizedSpellList, state.memorizedSpellMap
    end

    local spells  = {}
    local spellMap, ranks = {}, {}
    local maxGems = tonumber(safeCall(function() return mq.TLO.Me.NumGems() end, 13) or 13) or 13
    for i = 1, maxGems do
        local gem = safeCall(function() return mq.TLO.Me.Gem(i) end, nil)
        if gem and safeCall(function() return gem() end, false) then
            local name = safeCall(function() return gem.Name() end, '') or ''
            if hasSpell(name) then
                spells[#spells + 1] = { name = name, slot = i }
                spellMap[name] = true
                local key = memorizedSpellBaseKey(name)
                ranks[key] = ranks[key] or name
            end
        end
    end

    state.memorizedSpellScanAt = now
    state.memorizedSpellList = spells
    state.memorizedSpellMap = spellMap
    state.memorizedSpellRanks = ranks
    return spells, spellMap
end

local function getMemorizedSpells(force)
    local spells = refreshMemorizedSpellCache(force)
    return spells
end

function resolveMemorizedSpellName(name)
    if not hasSpell(name) then return nil end
    local _, spellMap = refreshMemorizedSpellCache(false)
    if spellMap[name] then return name end
    return state.memorizedSpellRanks[memorizedSpellBaseKey(name)]
end

local function isMemorized(name)
    return resolveMemorizedSpellName(name) ~= nil
end

-- Are we actively casting a spell right now?
local function isCasting()
    return (mq.TLO.Me.Casting.ID() or 0) > 0
end

function memorizedSpellReady(name)
    local actual = resolveMemorizedSpellName(name)
    if not actual then return false end
    return safeCall(function() return mq.TLO.Me.SpellReady(actual)() end, nil) ~= false
end

local function castClientUnavailable()
    return not state.running or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Zoning() end, false) == true
        or safeCall(function() return mq.TLO.Me.Hovering() end, false) == true
end

local function canCast()
    if castClientUnavailable() or isCasting() then return false end
    if not config.ratQuestCastWhileMoving and mq.TLO.Me.Moving() then return false end
    return true
end

-- Wait for a cast to start, then wait for it to finish.
local function waitForCast(startTimeoutMs, instantUsed)
    startTimeoutMs = tonumber(startTimeoutMs) or 5000
    local observedCast = false
    mq.delay(startTimeoutMs, function()
        if castClientUnavailable() then return true end
        if state.selfHealThroughActive then
            if mq.doevents then mq.doevents('DroidHealCannotAffectNpc') end
            if state.selfHealThroughRejected then return true end
        end
        if state.keepAttackDuringHeal then maintainHealAutoAttack(false) end
        observedCast = isCasting()
        -- mq.delay errors unless this is a real boolean.
        return (observedCast or (instantUsed and instantUsed())) and true or false
    end)
    if castClientUnavailable() then return false end
    if state.selfHealThroughRejected then return false end
    if not isCasting() then
        if observedCast or (instantUsed and instantUsed()) then return true end
        mq.cmdf('/echo \ay[Droid Bot]\ax Cast did not start within %.1fs (out of mana, no target, or interrupted).', startTimeoutMs / 1000)
        return false
    end
    -- Now block here until the cast actually finishes (or hard timeout).
    mq.delay(config.castTimeoutMs, function()
        if castClientUnavailable() then return true end
        if state.keepAttackDuringHeal then maintainHealAutoAttack(false) end
        return not isCasting()
    end)
    if castClientUnavailable() then return false end
    if not isCasting() then return true end
    echoStatus('warn', 'Cast is still active after the configured timeout.')
    return false
end

local resetHuntCombatMonitor

local function mq2MeleeLoaded()
    return safeCall(function() return mq.TLO.Plugin('MQ2Melee').IsLoaded() end, false) == true
end

function huntMQ2MeleeHandoffEnabled()
    return not config.huntUseServerAutoskill and config.huntUseMQ2Melee == true and config.mq2MeleeCompatEnabled == true
        and config.huntMelee and mq2MeleeLoaded()
end

local function shouldKeepMQ2MeleeOffForHunt()
    if config.huntUseServerAutoskill or not config.mq2MeleeCompatEnabled or not config.huntEnabled then return false end
    if huntMQ2MeleeHandoffEnabled() then
        return not state.huntMQ2MeleeTargetId or state.navInProgress or navigationActive()
            or healIsPending() or tonumber(mq.TLO.Target.ID()) ~= state.huntMQ2MeleeTargetId
    end
    return config.mq2MeleeSuspendDuringHunt == true and mq2MeleeLoaded()
end

local function suspendMQ2Melee(reason)
    if config.huntUseServerAutoskill or not config.mq2MeleeCompatEnabled then return false end
    if not mq2MeleeLoaded() then return false end

    if state.mq2MeleeSuspended then return false end
    local offCmd = trim(config.mq2MeleeOffCmd or '')
    local onCmd = trim(config.mq2MeleeOnCmd or '')
    if offCmd == '' or onCmd == '' then return false end

    state.mq2MeleeSuspended = true
    state.mq2MeleeSuspendReason = reason or 'controlled action'
    state.mq2MeleeResumeCmd = onCmd
    if hasSpell(config.mq2MeleeStickOffCmd) then mq.cmd(config.mq2MeleeStickOffCmd) end
    mq.cmd(offCmd)
    bumpMetric('mq2MeleeSuspends')
    mq.delay(tonumber(config.mq2MeleeCommandDelayMs or 150) or 150)
    return true
end

local function resumeMQ2Melee()
    if not state.mq2MeleeSuspended then return end
    local cmd = state.mq2MeleeResumeCmd
    state.mq2MeleeSuspended = false
    state.mq2MeleeSuspendReason = ''
    state.mq2MeleeResumeCmd = nil
    if mq2MeleeLoaded() and hasSpell(cmd) then
        mq.cmd(cmd)
        bumpMetric('mq2MeleeResumes')
        mq.delay(tonumber(config.mq2MeleeCommandDelayMs or 150) or 150)
    end
end

local function syncMQ2MeleeForHunt()
    if state.mq2MeleeSuspended and not mq2MeleeLoaded() then
        resumeMQ2Melee()
    elseif shouldKeepMQ2MeleeOffForHunt() then
        suspendMQ2Melee('hunting')
    elseif state.mq2MeleeSuspended and state.mq2MeleeSuspendReason == 'hunting' then
        resumeMQ2Melee()
    end
end

local function huntIsUsingPets()
    return config.petFeaturesEnabled == true
        and (
            config.huntPetAttack == true
            or config.huntSummonPetsBeforeAttack == true
            or config.huntRecallPetsAfterMove == true
            or config.autoPetAssist == true
        )
end

local function sendHuntPetAutoassist()
    if state.huntPetAutoassistSent then return end
    if not config.huntPetAutoassistOnStart then return end
    if not huntIsUsingPets() then return end

    local characterName = safeCall(function() return mq.TLO.Me.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Me.Name() end, '')
        or ''
    if characterName == '' then return end

    local cmd = config.huntPetAutoassistCmd or '/say #petcmd autoassist {name} on'
    cmd = cmd:gsub('{name}', characterName)
    cmd = cmd:gsub('{character}', characterName)
    cmd = cmd:gsub('{characterName}', characterName)

    if hasSpell(cmd) then
        mq.cmd(cmd)
        state.huntPetAutoassistSent = true
        bumpMetric('petAutoassistCommands')
        mq.cmdf('/echo \ag[Droid Bot]\ax Hunting pet autoassist enabled for \ay%s\ax.', characterName)
        mq.delay(250)
    end
end


local function expandPetCommandPlaceholders(cmd)
    local characterName = safeCall(function() return mq.TLO.Me.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Me.Name() end, '')
        or ''
    cmd = tostring(cmd or '')
    cmd = cmd:gsub('{name}', characterName)
    cmd = cmd:gsub('{character}', characterName)
    cmd = cmd:gsub('{characterName}', characterName)
    return trim(cmd)
end

local function sendSinglePetCommand(cmd, echoIfEmpty, interrupted)
    cmd = expandPetCommandPlaceholders(cmd)
    if cmd == '' then
        if echoIfEmpty then mq.cmd('/echo \ay[Droid Bot]\ax Pet command row is empty.') end
        return false
    end
    mq.cmd(cmd)
    bumpMetric('petCommandsSent')
    local delayMs = tonumber(config.petCommandDelayMs) or 250
    if interrupted then mq.delay(delayMs, interrupted) else mq.delay(delayMs) end
    return true
end

local function sendConfiguredPetCommands(reason, onlyEnabled, setIndex)
    reason = reason or 'manual'
    local set = getPetCommandSet(setIndex or config.petCommandSetIndex)
    if not set then
        if reason ~= 'huntstart' then mq.cmd('/echo \ay[Droid Bot]\ax No pet command set selected.') end
        return
    end

    if reason == 'huntstart' then
        if state.huntPetCommandsSent then return end
        if set.runOnHuntStart ~= true then return end
        if config.petFeaturesEnabled ~= true then return end
    elseif config.petFeaturesEnabled ~= true then
        mq.cmd('/echo \ay[Droid Bot]\ax Pet features are disabled, but sending manual pet commands anyway.')
    end

    local automatic = reason == 'huntstart'
    local zone = currentZoneKey()
    local function interrupted()
        if not state.running or mq.TLO.Me.Zoning() or isDroidBotFeigning() or currentZoneKey() ~= zone then return true end
        if not automatic then return false end
        preemptiveHealScan()
        return not config.huntEnabled or healIsPending() or next(huntAggroIds()) ~= nil
    end
    local sent = 0
    local rows = set.commands or {}
    local progress = automatic and state.huntPetCommandProgress or nil
    local index = progress and progress.set == set and progress.zone == zone and progress.nextRow or 1
    while index <= #rows and not interrupted() do
        local row = rows[index]
        if type(row) == 'table' and ((not onlyEnabled) or row.enabled ~= false) then
            if sendSinglePetCommand(row.command or '', false, interrupted) then sent = sent + 1 end
        elseif type(row) == 'string' and not onlyEnabled then
            if sendSinglePetCommand(row, false, interrupted) then sent = sent + 1 end
        end
        index = index + 1
    end
    if automatic and config.huntEnabled then
        if index > #rows then
            state.huntPetCommandsSent = true
            state.huntPetCommandProgress = nil
        else
            state.huntPetCommandProgress = {set = set, zone = zone, nextRow = index}
        end
    end

    if sent > 0 then
        bumpMetric('petCommandListsSent')
        if reason == 'huntstart' then
            mq.cmdf('/echo \ag[Droid Bot]\ax Sent %d pet command(s) from set \ay%s\ax for hunting start.', sent, set.name or 'Command Set')
        else
            mq.cmdf('/echo \ag[Droid Bot]\ax Sent %d pet command(s) from set \ay%s\ax.', sent, set.name or 'Command Set')
        end
    elseif reason ~= 'huntstart' then
        mq.cmdf('/echo \ay[Droid Bot]\ax No enabled pet commands to send in set \ay%s\ax.', set.name or 'Command Set')
    end
end


-- Run the shared advanced-loot sequence. Used both automatically every N kills
-- while hunting and from the manual "Loot Now" button. The sequence is an
-- ordered list of /notify command rows with per-row delays, mirroring how the
-- damage spells / command sets work. Returns true if any row was sent.
function requestLootWindow()
    if config.huntUseNmsLoot then
        -- Submit through EverQuest's chat window so the NMS client can handle it.
        local input = mq.TLO.Window('ChatWindow').Child('CWChatInput')
        local text = safeCall(function() return input.Text() end, nil)
        if text ~= '' then
            echoStatus('warn', 'NMS Loot needs an empty EverQuest chat input. You can also enter /nmsloot show there.')
            return
        end
        input.SetText('/nmsloot show')
        if input.Text() == '/nmsloot show' then
            mq.cmd('/notify ChatWindow CWChatInput enter')
        else
            echoStatus('warn', 'Could not fill EverQuest chat. Enter /nmsloot show there.')
        end
    else
        queueAction({ type = 'advloot', reason = 'manual', showWindow = true })
    end
end

function autoLootCanRun()
    return state.running and config.huntEnabled and config.huntAdvLootEnabled and not config.huntUseNmsLoot
        and not mq.TLO.Me.Zoning() and not mq.TLO.Me.Combat() and not navigationActive()
        and not healIsPending() and next(huntAggroIds()) == nil
end

local function runAdvLoot(reason, showWindow)
    if config.huntUseNmsLoot then return false end
    reason = reason or 'manual'
    local automatic = reason == 'hunt'
    if automatic and not autoLootCanRun() then return false end
    local function interrupted()
        if not state.running or mq.TLO.Me.Zoning() then return true end
        if not automatic then return false end
        preemptiveHealScan()
        return not autoLootCanRun()
    end
    local rows = config.huntAdvLootCommands or {}

    -- Optionally pop/refresh the shared advloot window first so the controls
    -- the /notify rows target actually exist.
    if showWindow and trim(config.huntAdvLootShowWindowCmd or '') ~= '' then
        mq.cmd(trim(config.huntAdvLootShowWindowCmd))
        mq.delay(250, interrupted)
    end

    local interDelay = tonumber(config.huntAdvLootCommandDelayMs or 250) or 250
    local sent = 0
    for _, row in ipairs(rows) do
        if interrupted() then break end
        if type(row) == 'table' and row.enabled ~= false then
            local cmd = trim(row.command or '')
            if cmd ~= '' then
                mq.cmd(cmd)
                sent = sent + 1
                local rowDelay = tonumber(row.delayMs or 0) or 0
                if rowDelay + interDelay > 0 then mq.delay(rowDelay + interDelay, interrupted) end
            end
        end
    end

    if automatic and (sent > 0 or not interrupted()) then state.huntKillsSinceLoot = 0 end
    if sent > 0 then
        bumpMetric('advLootRuns')
        state.huntAdvLootLastRun = os.time()
        state.huntAdvLootStatus  = string.format('Ran %d loot command(s) (%s).', sent, reason)
        if reason == 'manual' then
            mq.cmdf('/echo \ag[Droid Bot]\ax Ran group loot sequence (%d command(s)).', sent)
        else
            mq.cmdf('/echo \ag[Droid Bot]\ax Group loot: ran %d command(s) after %d mob(s).', sent, tonumber(config.huntAdvLootEveryKills or 0) or 0)
        end
    elseif interrupted() then
        state.huntAdvLootStatus = 'Loot paused before commands were sent.'
    else
        state.huntAdvLootStatus = 'No enabled loot commands to run.'
        if reason == 'manual' then
            mq.cmd('/echo \ay[Droid Bot]\ax Group loot: no enabled loot commands configured.')
        end
    end
    return sent > 0
end

local function checkCorpseCleanup(force)
    if not force and not config.huntCorpseCleanupEnabled then return end

    local now = mq.gettime()
    if not force and (now - (state.lastCorpseCleanupCheck or 0)) < 5000 then return end
    state.lastCorpseCleanupCheck = now

    local corpseCount = tonumber(safeCall(function() return mq.TLO.SpawnCount('npccorpse')() end, 0) or 0) or 0
    local limit = tonumber(config.huntCorpseCleanupLimit or 200) or 200
    if force ~= 'now' and corpseCount <= limit then
        state.corpseCleanupStatus = string.format('%d corpse(s), limit %d.', corpseCount, limit)
        return
    end

    local cleanupCmd = trim(config.huntCorpseCleanupCommand or '')
    local lootedCmd = trim(config.huntCorpseCleanupLootedCommand or '')
    if cleanupCmd ~= '' then
        mq.cmd(cleanupCmd)
        mq.delay(50)
    end
    if lootedCmd ~= '' then
        mq.cmd(lootedCmd)
        mq.delay(50)
    end

    state.corpseCleanupStatus = string.format('Ran cleanup at %d corpse(s).', corpseCount)
    bumpMetric('corpseCleanups')
    echoStatus('warn', 'Corpse cleanup: %d corpses visible, ran cleanup commands.', corpseCount)
end

local function enabledEmuBots()
    local bots = {}
    for _, row in ipairs(config.emuBotRoster or {}) do
        local name = ''
        local enabled = true
        if type(row) == 'table' then
            name = trim(row.name or row.Name or row.text or '')
            enabled = (row.enabled ~= false)
        else
            name = trim(row)
        end
        if enabled and name ~= '' and name:lower() ~= 'none' then
            table.insert(bots, name)
        end
    end
    return bots
end

local function sendEmuBotCommand(command)
    command = tostring(command or ''):lower()
    local bots = enabledEmuBots()
    if command ~= 'summon' and #bots == 0 then
        echoStatus('warn', 'Emu bots: no enabled bot names configured.')
        return
    end

    local delayMs = tonumber(config.emuBotCommandDelayMs or 500) or 500
    if delayMs < 0 then delayMs = 0 end
    local sent = 0

    if command == 'spawn' then
        for _, name in ipairs(bots) do
            mq.cmdf('/say #bot spawn %s', name)
            sent = sent + 1
            if delayMs > 0 then mq.delay(delayMs) end
        end
    elseif command == 'invite' then
        for _, name in ipairs(bots) do
            mq.cmdf('/invite %s', name)
            sent = sent + 1
            if delayMs > 0 then mq.delay(delayMs) end
        end
    elseif command == 'summon' then
        mq.cmd('/say ^summon all')
        sent = 1
    elseif command == 'stance' or command == 'range' then
        local targetWait = tonumber(config.emuBotTargetWaitMs or 3000) or 3000
        local originalTargetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
        for _, name in ipairs(bots) do
            mq.cmdf('/target pc %s', name)
            mq.delay(targetWait, function()
                local targetName = safeCall(function() return mq.TLO.Target.CleanName() end, '') or ''
                return targetName:lower() == name:lower()
            end)

            if command == 'stance' then
                mq.cmdf('/say ^stance %d', tonumber(config.emuBotStanceIndex or 5) or 5)
            else
                mq.cmdf('/say ^casterrange %d %s',
                    tonumber(config.emuBotCasterRange or 150) or 150,
                    tostring(config.emuBotCasterRangeMode or 'target'))
            end
            sent = sent + 1
            if delayMs > 0 then mq.delay(delayMs) end
        end
        if originalTargetId > 0 then mq.cmdf('/target id %d', originalTargetId) end
    else
        echoStatus('warn', 'Unknown Emu bot command: %s', command)
        return
    end

    if sent > 0 then
        bumpMetric('emuBotCommands', sent)
        echoStatus('success', 'Emu bots: sent %s command to %d target(s).', command, sent)
    end
end

local function emuFormationTargets()
    if config.emuFormationUseBotRoster then
        return enabledEmuBots()
    end

    local names = {}
    local memberCount = tonumber(safeCall(function() return mq.TLO.Group.Members() end, 0) or 0) or 0
    for i = 1, memberCount do
        local member = mq.TLO.Group.Member(i)
        local away = safeCall(function() return member.OtherZone() end, false) == true
            or safeCall(function() return member.Offline() end, false) == true
            or safeCall(function() return member.Hovering() end, false) == true
        local name = not away and (safeCall(function() return member.Name() end, '') or '') or ''
        name = trim(name)
        if name ~= '' then table.insert(names, name) end
    end
    return names
end

local function sendFormationCommand(name, x, y, z)
    local template = trim(config.emuFormationCommandTemplate or '')
    if template == '' then template = '/dex {name} /nav locxyz {x} {y} {z} distance=0.00' end

    local cmd = template
    cmd = cmd:gsub('{name}', name)
    cmd = cmd:gsub('{x}', string.format('%.2f', tonumber(x or 0) or 0))
    cmd = cmd:gsub('{y}', string.format('%.2f', tonumber(y or 0) or 0))
    cmd = cmd:gsub('{z}', string.format('%.2f', tonumber(z or 0) or 0))
    mq.cmd(cmd)
end

local function sendEmuFormation(shape, distance, direction)
    shape = tostring(shape or 'circle'):lower()
    distance = tonumber(distance or config.emuFormationDistance or 10) or 10
    if distance < 1 then distance = 1 end
    direction = tostring(direction or config.emuFormationDirection or 'north'):lower()

    local targets = emuFormationTargets()
    if #targets == 0 then
        echoStatus('warn', 'Formation: no group members or enabled bot roster names found.')
        return
    end

    local baseX = tonumber(safeCall(function() return mq.TLO.Me.X() end, 0) or 0) or 0
    local baseY = tonumber(safeCall(function() return mq.TLO.Me.Y() end, 0) or 0) or 0
    local baseZ = tonumber(safeCall(function() return mq.TLO.Me.Z() end, 0) or 0) or 0
    local heading = tonumber(safeCall(function() return mq.TLO.Me.Heading.Degrees() end, 0) or 0) or 0
    local delayMs = tonumber(config.emuFormationDelayMs or 100) or 100
    if delayMs < 0 then delayMs = 0 end

    local sent = 0
    for i, name in ipairs(targets) do
        local x, y, z = baseX, baseY, baseZ
        if shape == 'line' then
            if direction == 'south' then
                y = baseY - (distance * i)
                x = baseX - distance
            elseif direction == 'west' then
                y = baseY + distance
                x = baseX + (distance * i)
            elseif direction == 'east' then
                y = baseY - distance
                x = baseX - (distance * i)
            else
                y = baseY + (distance * i)
                x = baseX + distance
            end
        elseif shape == 'halfmoon' then
            local radians = ((i * 36) + (heading - 198)) / (180 / math.pi)
            y = baseY + (distance * math.sin(radians))
            x = baseX + (distance * math.cos(radians))
        else
            local angle = (2 * math.pi / #targets) * (i - 1)
            x = baseX + distance * math.cos(angle)
            y = baseY + distance * math.sin(angle)
            shape = 'circle'
        end

        sendFormationCommand(name, x, y, z)
        sent = sent + 1
        if delayMs > 0 then mq.delay(delayMs) end
    end

    if sent > 0 then
        bumpMetric('emuFormationCommands', sent)
        echoStatus('success', 'Formation %s sent to %d character(s).', shape, sent)
    end
end


function resetHuntUnattendedGuard(now)
    state.huntUnattendedProgressAt = now or mq.gettime()
    state.huntUnattendedFeigns = nil
    state.huntUnattendedHold = nil
    state.huntNoKillPaused = nil
    state.huntIdleRecovery = nil
end

function pauseUnattendedHunt(reason)
    if state.huntPullsPaused then return end
    state.huntPullsPaused = true
    state.huntRouteProbe = nil
    state.huntUnattendedHold = reason
    echoStatus('warn', '%s', reason)
    if droidBotNotifyStop then droidBotNotifyStop(reason) end
end

function checkHuntUnattendedGuard(now)
    if not config.huntUnattendedGuard or state.huntPullsPaused then return end
    if DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled then
        state.huntUnattendedProgressAt = now
        return
    end
    state.huntUnattendedProgressAt = state.huntUnattendedProgressAt or now
    local minutes = tonumber(config.huntUnattendedNoKillMinutes) or 15
    if now - state.huntUnattendedProgressAt >= minutes * 60000 then
        pauseUnattendedHunt(string.format('New pulls paused: no confirmed kills in %d minutes.', minutes))
        state.huntNoKillPaused = true
    end
end

function noteHuntUnattendedFeign(now)
    if not config.huntUnattendedGuard or state.huntPullsPaused then return end
    local recent = {}
    for _, at in ipairs(state.huntUnattendedFeigns or {}) do
        if now - at <= 300000 then recent[#recent + 1] = at end
    end
    recent[#recent + 1] = now
    state.huntUnattendedFeigns = recent
    if #recent >= 3 then
        pauseUnattendedHunt('New pulls paused: three emergency feigns within five minutes.')
    end
end

local function handleHuntEnabledSideEffects()
    if state.lastHuntEnabled == nil then
        state.lastHuntEnabled = config.huntEnabled == true
        return
    end

    if state.lastHuntEnabled == (config.huntEnabled == true) then return end
    state.lastHuntEnabled = config.huntEnabled == true
    state.huntDefenderId = nil
    resetHuntUnattendedGuard()

    resetHuntCombatMonitor()
    state.huntLastTargetId = 0
    if config.huntEnabled then
        state.huntStartZoneId = tonumber(safeCall(function() return mq.TLO.Zone.ID() end, nil))
        state.huntKillsSinceLoot = 0
        syncMQ2MeleeForHunt()
        sendHuntPetAutoassist()
        sendConfiguredPetCommands('huntstart', true, config.petCommandSetIndex)
    else
        mq.cmd('/attack off')
        state.huntStartZoneId = nil
        state.huntPetAutoassistSent = false
        state.huntPetCommandsSent = false
        state.huntPetCommandProgress = nil
        if state.mq2MeleeSuspended then resumeMQ2Melee() end
    end
end

local function withMQ2MeleeSuspendedForAction(fn, reason)
    local startedHere = false
    if config.mq2MeleeCompatEnabled and not config.ratQuestCastWhileMoving
        and (config.mq2MeleeSuspendDuringCasts or (config.huntEnabled and huntMQ2MeleeHandoffEnabled())) then
        startedHere = suspendMQ2Melee(reason or 'scripted action')
    end

    local ok, err = pcall(fn)

    if startedHere and not shouldKeepMQ2MeleeOffForHunt() then
        resumeMQ2Melee()
    elseif shouldKeepMQ2MeleeOffForHunt() then
        state.mq2MeleeSuspendReason = 'hunting'
    end

    if not ok then error(err) end
end

function releaseHuntStick()
    local ownedId = state.huntStickTargetId
    if not ownedId then return end
    state.huntStickTargetId = nil
    local activeId = tonumber(safeCall(function() return mq.TLO.Stick.StickTarget() end, nil))
    if activeId and activeId > 0 and activeId ~= ownedId then return end
    mq.cmd(trim(config.mq2MeleeStickOffCmd) ~= '' and config.mq2MeleeStickOffCmd or '/stick off')
end

local function withRGPaused(fn)
    if not config.ratQuestCastWhileMoving then releaseHuntStick() end
    -- Hunting mode owns targeting, movement, pet commands, melee, and spell
    -- casting. Do not pause/resume RGMercs while hunting is enabled, because
    -- that can toggle the other script at the wrong time and fight this loop.
    if config.huntEnabled or not config.rgPauseEnabled or trim(config.rgToggleCmd or '') == '' then
        local ok, err = pcall(function()
            withMQ2MeleeSuspendedForAction(fn, config.huntEnabled and 'hunting action' or 'scripted cast')
        end)
        if not ok then
            mq.cmdf('/echo \ar[Droid Bot]\ax cast error: %s', tostring(err))
        end
        return
    end

    mq.cmd(config.rgToggleCmd)
    mq.delay(100)
    local ok, err = pcall(function()
        withMQ2MeleeSuspendedForAction(fn, 'scripted cast')
    end)
    mq.cmd(config.rgToggleCmd)
    if not ok then
        mq.cmdf('/echo \ar[Droid Bot]\ax cast error: %s', tostring(err))
    end
end

-- All casts route through MQ2Cast's /casting command.
local function mq2cast(spellName, skipDelay)
    mq.cmdf('/cast "%s"', resolveMemorizedSpellName(spellName) or spellName)
    if not skipDelay then mq.delay(100) end
end

local mq2castItem
local itemClickySpellName
local carriedItemByName

local function resolveSummonCompanionCommand()
    if hasSpell(config.summonCompanionCmd) then return config.summonCompanionCmd end

    local aaName = config.summonCompanionAAName or 'Summon Companion'
    local aaId = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(aaName).ID() end, 0) or 0) or 0
    if aaId > 0 then return string.format('/alt activate %d', aaId) end

    return '/alt activate 121'
end

local function summonCompanionReady()
    local aaName = config.summonCompanionAAName or ''
    if hasSpell(aaName) then
        local ready = safeCall(function() return mq.TLO.Me.AltAbilityReady(aaName)() end, nil)
        if ready ~= nil then return ready == true end
    end
    -- If this MQ build does not expose AA readiness, let the server/client
    -- reject it instead of blocking the user forever.
    return true
end

function castMemorizedSpellAndWait(name)
    local actual = resolveMemorizedSpellName(name) or name
    local spell = mq.TLO.Spell(actual)
    local castTime = tonumber(safeCall(function() return spell.MyCastTime() end, nil))
        or tonumber(safeCall(function() return spell.CastTime() end, nil))
    local function gemReady()
        return safeCall(function() return mq.TLO.Me.SpellReady(actual)() end, nil)
    end
    local instantUsed
    if castTime == 0 and gemReady() == true then
        instantUsed = function() return gemReady() == false end
    end
    mq2cast(actual, true)
    return waitForCast(1500, instantUsed)
end

local function useSummonCompanionAA()
    if not config.petFeaturesEnabled then return end
    if isCasting() then return end
    if not summonCompanionReady() then
        mq.cmd('/echo \ay[Droid Bot]\ax Summon Companion AA is not ready yet.')
        return
    end

    local cmd = resolveSummonCompanionCommand()
    if not hasSpell(cmd) then return end

    withRGPaused(function()
        mq.cmd(cmd)
        bumpMetric('companionRecalls')
        mq.delay(1000)
    end)
end

function automaticPetAssistTarget()
    local target = mq.TLO.Target
    local id = tonumber(safeCall(function() return target.ID() end, nil)) or 0
    if id <= 0 or target.Type() ~= 'NPC' or not huntNpcHealth(target) or huntSpawnHasMaster(target) then return nil end
    local name = target.CleanName() or target.Name() or ''
    if mobIsBlacklisted(name) or huntGuardProtected(name) then return nil end
    local class = tostring(safeCall(function() return target.Class.Name() end, '') or ''):lower()
    if class:find('merchant', 1, true) or class:find('banker', 1, true)
        or class:find('guildmaster', 1, true) or class:find('tribute master', 1, true) then return nil end
    return {id = id, name = name}
end

local function petAttackTarget(targetId, targetName)
    if not config.petFeaturesEnabled then return end
    targetId = tonumber(targetId or 0) or 0
    if targetId <= 0 then return end

    -- Do not retarget an old queued mob after the player has switched targets.
    local currentTargetId = tonumber(mq.TLO.Target.ID() or 0) or 0
    if currentTargetId ~= targetId then return end
    if not config.huntEnabled then
        if not config.autoPetAssist then return end
        local target = automaticPetAssistTarget()
        if not target or (hasSpell(targetName) and huntIgnoreNameKey(target.name) ~= huntIgnoreNameKey(targetName)) then return end
    end
    if config.huntEnabled and huntAddIsControlled(targetId) then return end
    if config.huntEnabled then
        local name = mq.TLO.Target.CleanName() or mq.TLO.Target.Name()
        if huntTargetIsRunning(targetId, huntNpcHealth(mq.TLO.Target) or 0) then return end
        if mobIsBlacklisted(name) then return end
        local level = tonumber(mq.TLO.Target.Level()) or 0
        if state.huntDefenderId ~= targetId and not huntTargetAllowed(name, level, tonumber(config.huntMinMobLevel) or 1,
            tonumber(config.huntMaxMobLevel) or 999, tonumber(mq.TLO.Me.Level()),
            safeCall(function() return mq.TLO.Target.ConColor() end, '')) then return end
    end

    -- Pet is already engaged; no need to resend the attack command.
    if petInCombat() then
        state.lastPetAssistTargetId = targetId
        return
    end

    mq.cmd(config.petAttackCmd or '/pet attack')
    bumpMetric('petAttacks')
    state.lastPetAssistTargetId = targetId
    if hasSpell(targetName) then
        mq.cmdf('/echo \ag[Droid Bot]\ax Pet assist: attacking \ay%s\ax.', targetName)
    end
end

local ensureStandingForHunt, ensureHuntMeleeOnTarget

function selfHealActionName(entry)
    if type(entry) ~= 'table' then return tostring(entry or '') end
    local kind = normalizeSelfHealKind(entry.kind)
    if kind == 'item' then return entry.item or entry.name or entry.spell or '' end
    if kind == 'aa' then return entry.aa or entry.alt or entry.name or entry.spell or '' end
    if kind == 'ability' then return entry.ability or entry.skill or entry.combat or entry.name or '' end
    return entry.spell or entry.name or entry.item or ''
end

function selfHealActionCommand(entry)
    if type(entry) ~= 'table' then return '' end
    return trim(entry.command or '')
end

function selfHealCooldownKey(kind, name)
    return string.format('selfheal:%s:%s', normalizeSelfHealKind(kind), tostring(name or ''))
end

function selfHealItemPresentAndReady(itemName)
    if not hasSpell(itemName) then return false end

    local item = safeCall(function() return mq.TLO.FindItem('=' .. itemName) end, nil)
    local id = tonumber(safeCall(function() return item.ID() end, 0) or 0) or 0
    local ready = safeCall(function() return item.TimerReady() end, nil)
    if id <= 0 then
        item = safeCall(function() return mq.TLO.FindItem(itemName) end, nil)
        id = tonumber(safeCall(function() return item.ID() end, 0) or 0) or 0
        ready = safeCall(function() return item.TimerReady() end, nil)
    end

    if id <= 0 then return false end
    return ready ~= false
end

function selfHealAAIsUsable(ref)
    if not hasSpell(ref) then return false end
    ref = tonumber(ref) or ref
    local id = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).ID() end, 0) or 0) or 0
    if id <= 0 then return false end
    if safeCall(function() return mq.TLO.Me.AltAbility(ref).Passive() end, true) == true then return false end
    local rank = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).Rank() end, 0) or 0) or 0
    local points = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).PointsSpent() end, 0) or 0) or 0
    return rank > 0 or points > 0
end

function selfHealAAId(name)
    local numeric = tonumber(name)
    if numeric and numeric > 0 then return selfHealAAIsUsable(numeric) and numeric or 0 end
    if not selfHealAAIsUsable(name) then return 0 end
    return tonumber(safeCall(function() return mq.TLO.Me.AltAbility(name).ID() end, 0) or 0) or 0
end

function selfHealAAReady(name, command)
    if not hasSpell(name) then return false end
    if not selfHealAAIsUsable(name) then return hasSpell(command) end
    local ref = tonumber(name) or name
    local ready = safeCall(function() return mq.TLO.Me.AltAbilityReady(ref)() end, nil)
    if ready ~= nil then return ready == true end
    return selfHealAAId(name) > 0 or hasSpell(command)
end

function selfHealAbilityAvailable(name)
    if not hasSpell(name) then return false end
    local numeric = tonumber(name)
    if numeric and numeric > 0 then
        local value = safeCall(function() return mq.TLO.Me.Ability(numeric)() end, '')
        return hasSpell(value) and tostring(value) ~= '0'
    end
    local slot = tonumber(safeCall(function() return mq.TLO.Me.Ability(name)() end, 0) or 0) or 0
    if slot > 0 then return true end
    local skill = tonumber(safeCall(function() return mq.TLO.Me.Skill(name)() end, 0) or 0) or 0
    return skill > 0
end

function selfHealAbilityReady(name, command)
    if selfHealAbilityAvailable(name) then
        local ref = tonumber(name) or name
        local ready = safeCall(function() return mq.TLO.Me.AbilityReady(ref)() end, nil)
        if ready ~= nil then return ready == true end
        return true
    end
    return hasSpell(command)
end

function selfHealInstantCommand(kind, name, command)
    command = trim(command or '')
    if command ~= '' then return command end
    kind = normalizeSelfHealKind(kind)
    if kind == 'aa' then
        local id = selfHealAAId(name)
        if id > 0 then return string.format('/alt activate %d', id) end
    elseif kind == 'ability' then
        if selfHealAbilityAvailable(name) then return string.format('/doability "%s"', name) end
    end
    return ''
end

local function hasEnoughManaForSpell(name, restBuffer)
    local spell = mq.TLO.Spell(resolveMemorizedSpellName(name) or name)
    local cost = tonumber(safeCall(function() return spell.Mana() end, nil))
    if not cost or cost < 0 then cost = tonumber(safeCall(function() return spell.ManaCost() end, nil)) end
    if cost == 0 then return true end

    local mana = tonumber(safeCall(function() return mq.TLO.Me.CurrentMana() end, nil))
    if not mana or mana < 0 then mana = tonumber(safeCall(function() return mq.TLO.Me.Mana() end, nil)) end
    if mana and mana >= 0 then
        if cost and cost > 0 then
            local needed = cost
            if restBuffer then
                local maxMana = tonumber(safeCall(function() return mq.TLO.Me.MaxMana() end, nil))
                local reserve = math.max(5, math.ceil(cost * 0.1))
                needed = cost + reserve
                if maxMana and maxMana >= cost then needed = math.min(needed, maxMana) end
            end
            return mana >= needed
        end
        return mana > 0
    end
    return tonumber(safeCall(function() return mq.TLO.Me.PctMana() end, nil)) ~= 0
end

function manaSpellReady(name)
    return memorizedSpellReady(name)
        and safeCall(function() return mq.TLO.Me.SpellInCooldown() end, nil) ~= true
        and hasEnoughManaForSpell(name)
end

-- Does the player currently have a buff with this name active?
function meHasBuff(buffName)
    if not hasSpell(buffName) then return false end
    local rankedName = resolveMemorizedSpellName(buffName)
    if rankedName and rankedName ~= buffName and meHasBuff(rankedName) then return true end
    local v = safeCall(function() return mq.TLO.Me.Buff(buffName).ID() end, 0)
    if (tonumber(v) or 0) > 0 then return true end
    v = safeCall(function() return mq.TLO.Me.Song(buffName).ID() end, 0)
    if (tonumber(v) or 0) > 0 then return true end
    v = safeCall(function() return mq.TLO.Me.FindBuff('name ' .. buffName).ID() end, 0)
    if (tonumber(v) or 0) > 0 then return true end
    return false
end

function selfHealSpellAvailable(name)
    return cooldownReady(selfHealCooldownKey('spell', name) .. '_retry', 2)
        and manaSpellReady(name) and not meHasBuff(name)
        and (safeCall(function() return mq.TLO.Me.Sitting() end, false) ~= true
            or safeCall(function() return mq.TLO.Me.Combat() end, false) == true
            or (tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, nil)) or 100) <= 20
            or hasEnoughManaForSpell(name, true))
end

function selfHealActionUsable(entry, force, sampledHp)
    if type(entry) ~= 'table' or entry.enabled == false then return false end
    local kind = normalizeSelfHealKind(entry.kind)
    local name = trim(selfHealActionName(entry))
    if name == '' then return false end

    if not force then
        local hp = sampledHp or tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, 0)) or 0
        local threshold = tonumber(entry.hpPct or config.myHpThreshold or 50) or 50
        if hp <= 0 or hp > threshold then return false end
        if hp > 15 and state.selfHealMeleeResumeAt and mq.gettime() < state.selfHealMeleeResumeAt then
            return false
        end
        if entry.combatOnly == true and safeCall(function() return mq.TLO.Me.Combat() end, false) ~= true then return false end
    end

    local cooldown = tonumber(entry.cooldownSec or 0) or 0
    if cooldown > 0 and not cooldownReady(selfHealCooldownKey(kind, name), cooldown) then return false end

    local command = selfHealActionCommand(entry)
    if kind == 'item' then return selfHealItemPresentAndReady(name) end
    if kind == 'aa' then return selfHealAAReady(name, command) end
    if kind == 'ability' then return selfHealAbilityReady(name, command) end
    return selfHealSpellAvailable(name)
end

function nextSelfHealAction(force, hp)
    if not force and hp == nil then hp = tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, nil)) or 0 end
    for _, entry in ipairs(config.selfHealActions or {}) do
        if selfHealActionUsable(entry, force == true, hp) then return entry end
    end
    return nil
end

function selectActionTarget(targetId, timeoutMs)
    targetId = tonumber(targetId) or 0
    if targetId <= 0 then return false end
    if tonumber(mq.TLO.Target.ID()) == targetId then return true end

    mq.cmdf('/target id %d', targetId)
    mq.delay(timeoutMs or 750, function() return tonumber(mq.TLO.Target.ID()) == targetId end)
    return tonumber(mq.TLO.Target.ID()) == targetId
end

function targetSelfForAction()
    local originalTargetId = tonumber(mq.TLO.Target.ID()) or 0
    local meId = tonumber(mq.TLO.Me.ID()) or 0
    return originalTargetId, meId, selectActionTarget(meId)
end

function restoreActionTarget(originalTargetId, actionTargetId)
    if originalTargetId == actionTargetId or tonumber(mq.TLO.Target.ID()) ~= actionTargetId then return end
    if mq.TLO.Me.Zoning() then return end
    if originalTargetId <= 0 then
        mq.cmd('/target clear')
        return
    end

    local original = mq.TLO.Spawn(string.format('id %d', originalTargetId))
    if tonumber(original.ID()) == originalTargetId and not huntSpawnIsDead(original) then
        selectActionTarget(originalTargetId, 200)
    elseif tonumber(mq.TLO.Target.ID()) == actionTargetId then
        mq.cmd('/target clear')
    end
end

function targetForSelfHeal(kind, name, command)
    local original = tonumber(mq.TLO.Target.ID()) or 0
    local meId = tonumber(mq.TLO.Me.ID()) or 0
    if meId <= 0 then return original, meId, false end

    if kind == 'ability' and name:lower() == 'mend' and not hasSpell(command) then
        return original, original, true
    end
    if kind == 'spell' then
        local spellKey = memorizedSpellBaseKey and memorizedSpellBaseKey(name) or tostring(name or ''):lower()
        local blockedThrough = state.selfHealThroughBlocked and state.selfHealThroughBlocked[spellKey]
        local spell = mq.TLO.Spell(resolveMemorizedSpellName and resolveMemorizedSpellName(name) or name)
        local targetType = tostring(safeCall(function() return spell.TargetType() end, '') or ''):lower()
        if targetType == 'self' then return original, original, true end
        local targetOfTargetOnly = targetType == 'target of target'
        local canHealThrough = targetOfTargetOnly or targetType == 'single'
            or targetType:find('single friendly', 1, true) == 1
        if not blockedThrough and config.selfHealThroughEnemyTarget and canHealThrough
            and original > 0 and mq.TLO.Target.Type() == 'NPC' then
            local recipient = tonumber(safeCall(function() return mq.TLO.Target.TargetOfTarget.ID() end, nil)) or 0
            if recipient <= 0 then
                recipient = tonumber(safeCall(function() return mq.TLO.Me.TargetOfTarget.ID() end, nil)) or 0
            end
            if recipient <= 0 then
                local slots = tonumber(safeCall(function() return mq.TLO.Me.XTargetSlots() end, 0)) or 0
                for s = 1, slots do
                    local xt = safeCall(function() return mq.TLO.Me.XTarget(s) end, nil)
                    if xt and tonumber(safeCall(function() return xt.ID() end, 0)) == original
                        and tonumber(safeCall(function() return xt.PctAggro() end, 0)) == 100 then
                        recipient = meId
                        break
                    end
                end
            end
            if recipient == meId then return original, original, true end
        end
        if targetOfTargetOnly then return original, original, false end
    end

    local previous, ownId = targetSelfForAction()
    return previous, ownId, tonumber(mq.TLO.Target.ID()) == ownId
end

function castSelfHealAction(entry, force)
    if not config.selfHealFeaturesEnabled then return false end
    if type(entry) ~= 'table' then return false end
    local kind = normalizeSelfHealKind(entry.kind)
    local name = trim(selfHealActionName(entry))
    local command = selfHealActionCommand(entry)
    if name == '' then return false end
    if not selfHealActionUsable(entry, force == true) then return false end

    if not canCast() then
        return false
    end

    local used = false
    local hpBefore = tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, 100)) or 100
    withRGPaused(function()
        ensureStandingForHunt()
        maintainHealAutoAttack(true)
        if not selfHealActionUsable(entry, force == true) then return end
        local originalTargetId, actionTargetId, targeted = targetForSelfHeal(kind, name, command)
        if not targeted then
            if kind == 'spell' then markCooldown(selfHealCooldownKey(kind, name) .. '_retry') end
            return
        end

        if kind == 'spell' then
            if selfHealSpellAvailable(name) then
                local throughNpc = originalTargetId > 0 and actionTargetId == originalTargetId
                    and safeCall(function() return mq.TLO.Target.Type() end, '') == 'NPC'
                if throughNpc then
                    if mq.flushevents then mq.flushevents('DroidHealCannotAffectNpc') end
                    state.selfHealThroughActive = true
                    state.selfHealThroughRejected = nil
                end
                used = castMemorizedSpellAndWait(name)
                state.selfHealThroughActive = nil
                if not used and throughNpc and state.selfHealThroughRejected then
                    state.selfHealThroughRejected = nil
                    local spellKey = memorizedSpellBaseKey and memorizedSpellBaseKey(name) or tostring(name or ''):lower()
                    state.selfHealThroughBlocked = state.selfHealThroughBlocked or {}
                    state.selfHealThroughBlocked[spellKey] = true
                    echoStatus('info', '%s cannot heal through an NPC target; casting directly on self.', name)
                    local _, ownId, okSelf = targetSelfForAction()
                    if okSelf and selfHealSpellAvailable(name) then
                        actionTargetId = ownId
                        used = castMemorizedSpellAndWait(name)
                    end
                end
                if not used then
                    markCooldown(selfHealCooldownKey(kind, name) .. '_retry')
                end
            end
        elseif kind == 'item' then
            local item = carriedItemByName and carriedItemByName(name) or nil
            local wasReady = item and safeCall(function() return item.TimerReady() end, nil)
            if selfHealItemPresentAndReady(name) then
                local instantUsed
                if wasReady == true then
                    instantUsed = function()
                        return safeCall(function() return item.TimerReady() end, nil) == false
                    end
                end
                mq2castItem(name)
                used = waitForCast(1500, instantUsed) or (wasReady == nil)
                if used then bumpMetric('selfHealItemClicks') end
            end
        else
            local cmd = selfHealInstantCommand(kind, name, command)
            if hasSpell(cmd) then
                mq.cmd(cmd)
                mq.delay(250)
                used = true
            end
        end

        local meIdNow = tonumber(safeCall(function() return mq.TLO.Me.ID() end, 0)) or 0
        restoreActionTarget(originalTargetId, actionTargetId)
        local restoredFromSelf = originalTargetId ~= actionTargetId or actionTargetId == meIdNow
        if maintainHealAutoAttack(true, restoredFromSelf) and restoredFromSelf then
            state.selfHealMeleeResumeAt = mq.gettime() + (hpBefore <= 25 and 600 or 950)
        end
    end)

    if used then
        markCooldown(selfHealCooldownKey(kind, name))
        bumpMetric('selfHeals')
        recordEvent('success', string.format('Used self heal %s: %s.', kind == 'aa' and 'AA' or kind, name))
    end

    return used
end

function castLegacySelfHealSpell()
    return castSelfHealAction({kind = 'spell', spell = config.selfHealSpell, hpPct = config.myHpThreshold}, false)
end

local function castSelfHeal()
    local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
    if hp <= 0 then return end
    local entry = nextSelfHealAction(false, hp)
    if entry then
        castSelfHealAction(entry, false)
    elseif hp <= config.myHpThreshold then
        castLegacySelfHealSpell()
    end
end

function petHealTargeting()
    local name = resolveMemorizedSpellName(config.petHealSpell) or config.petHealSpell
    local spell = mq.TLO.Spell(name)
    local targetType = tostring(safeCall(function() return spell.TargetType() end, '') or ''):lower()
    local range = tonumber(safeCall(function() return spell.MyRange() end, nil))
        or tonumber(safeCall(function() return spell.Range() end, nil))
    return targetType == 'single', range
end

function petHealCanReach(pet, range, threshold)
    if range and range > 0 and pet.distance and pet.distance > range then return false end
    local current = getPetInfoById(pet.id, pet.name)
    if not current or (threshold and current.hp > threshold) then return false end
    local distance = tonumber(safeCall(function() return current.spawn.Distance3D() end, nil))
        or tonumber(safeCall(function() return current.spawn.Distance() end, nil))
    return (not range or range <= 0 or not distance or distance <= range)
        and safeCall(function() return current.spawn.LineOfSight() end, nil) ~= false
end

function findPetHealCandidate(pets, threshold, single, range)
    local lowest
    for _, pet in ipairs(pets) do
        if pet.hp <= threshold and (not lowest or pet.hp < lowest.hp)
            and (not single or petHealCanReach(pet, range)) then
            lowest = pet
        end
    end
    return lowest
end

local function castPetHeal(force)
    if not config.petFeaturesEnabled or not manaSpellReady(config.petHealSpell) or not canCast() then return end
    local huntTargetId = tonumber(mq.TLO.Target.ID()) or 0
    local single, range = petHealTargeting()
    local threshold = force and 99 or config.petHpThreshold
    local lowestPet = findPetHealCandidate(getLivePets(), threshold, single, range)
    if not lowestPet then return end

    withRGPaused(function()
        ensureStandingForHunt()
        local healTargetId
        if single then
            local pet = getPetInfoById(lowestPet.id, lowestPet.name)
            if not pet or pet.hp > threshold or not selectActionTarget(pet.id) then return end
            healTargetId = pet.id
        end
        local castStarted = false
        if canCast() and manaSpellReady(config.petHealSpell) and (not single or petHealCanReach(lowestPet, range, threshold)) then
            castStarted = castMemorizedSpellAndWait(config.petHealSpell)
        end
        if healTargetId then restoreActionTarget(huntTargetId, healTargetId) end
        if castStarted then bumpMetric('petHeals') end
    end)
end

function normalizePetBuffKind(kind)
    kind = tostring(kind or 'spell'):lower()
    if kind == 'item' or kind == 'clicky' then return 'item' end
    if kind == 'aa' or kind == 'alt' or kind == 'alternate' then return 'aa' end
    return 'spell'
end

function petBuffKind(entry)
    if type(entry) ~= 'table' then return 'spell' end
    return normalizePetBuffKind(entry.kind)
end

function petBuffName(entry)
    if type(entry) ~= 'table' then return tostring(entry or '') end
    local kind = petBuffKind(entry)
    if kind == 'item' then return entry.item or entry.name or entry.spell or entry.aa or '' end
    if kind == 'aa' then return entry.aa or entry.name or entry.spell or entry.item or '' end
    return entry.spell or entry.name or entry.item or entry.aa or ''
end

function petBuffStatusKey(name, kind)
    return string.format('%s:%s', normalizePetBuffKind(kind), tostring(name or ''))
end

function petBuffAAId(name)
    if not hasSpell(name) then return 0 end
    local numeric = tonumber(name)
    if numeric and numeric > 0 then return numeric end
    return tonumber(safeCall(function() return mq.TLO.Me.AltAbility(name).ID() end, 0) or 0) or 0
end

function petBuffAAReady(name)
    if not hasSpell(name) then return false end
    local ref = tonumber(name) or name
    local ready = safeCall(function() return mq.TLO.Me.AltAbilityReady(ref)() end, nil)
    if ready ~= nil then return ready == true end
    return petBuffAAId(name) > 0 or tostring(name):find('^/')
end

function petBuffAAEffectName(name)
    if not hasSpell(name) then return nil end
    local ref = tonumber(name) or name
    local spellName = safeCall(function() return mq.TLO.Me.AltAbility(ref).Spell.Name() end, nil)
    if hasSpell(spellName) then return spellName end
    return name
end

function petBuffEffectName(entry)
    local kind = petBuffKind(entry)
    local name = petBuffName(entry)
    if not hasSpell(name) then return nil end
    if kind == 'item' then
        local item = carriedItemByName and carriedItemByName(name) or nil
        local clicky = itemClickySpellName and itemClickySpellName(item) or nil
        return hasSpell(clicky) and clicky or name
    end
    if kind == 'aa' then return petBuffAAEffectName(name) end
    return resolveMemorizedSpellName(name) or name
end

function petBuffPresentAndReady(name, kind)
    kind = normalizePetBuffKind(kind)
    if not hasSpell(name) then return false end
    if kind == 'spell' then return manaSpellReady(name) end
    if kind == 'aa' then return petBuffAAReady(name) end
    local item = carriedItemByName and carriedItemByName(name) or nil
    if not item then return false end
    local ready = safeCall(function() return item.TimerReady() end, nil)
    return ready ~= false
end

function usePetBuffAA(name)
    local cmd = trim(name or '')
    if cmd == '' then return false end
    if cmd:find('^/') then
        mq.cmd(cmd)
        return true
    end
    local id = petBuffAAId(cmd)
    if id <= 0 then return false end
    mq.cmdf('/alt activate %d', id)
    mq.delay(250)
    return true
end

local function castPetBuff(name, kind, automatic)
    if not config.petFeaturesEnabled then return end
    if not canCast() then return end
    kind = normalizePetBuffKind(kind)
    if not petBuffPresentAndReady(name, kind) then return end
    local pets = getLivePets()
    if #pets == 0 then
        mq.cmdf('/echo \ay[Droid Bot]\ax Skipping pet buff \ay%s\ax; no named pets are currently visible.', name)
        return
    end

    if automatic then
        local effect = petBuffEffectName({name = name, kind = kind})
        local missing = false
        if hasSpell(effect) then
            for _, pet in ipairs(pets) do
                if not spawnHasBuffById(pet, effect) then missing = true; break end
            end
        end
        if not missing then return end
    end

    -- These pet buffs act on all pets with no target change.
    withRGPaused(function()
        if automatic and not routineBuffsAllowed() then return end
        if not petBuffPresentAndReady(name, kind) then return end
        if automatic then markCooldown('petbuff_' .. petBuffStatusKey(name, kind)) end
        local used
        if kind == 'item' then
            mq2castItem(name)
            used = not isCasting() or waitForCast(500)
        elseif kind == 'aa' then
            used = usePetBuffAA(name)
        else
            used = castMemorizedSpellAndWait(name)
        end
        if used then bumpMetric('petBuffCasts') end
    end)
end

-- ============================================================
-- PLAYER BUFFS (self-clicky items)
-- ============================================================

-- Click an item through MQ2Cast. The "item" type tells /cast it is an item
-- click (not a spell or AA) and MQ2Cast will equip-from-bag and click as needed.
mq2castItem = function(itemName, skipDelay)
    mq.cmdf('/cast "%s" item', itemName)
    if not skipDelay then mq.delay(100) end
end

-- Read the clicky spell name for an item datatype handle, or nil if the item is
-- not clickable. Worn items expose a right-click effect via Clicky; on modern
-- servers bag items can also be clicked, so both are treated as usable here.
itemClickySpellName = function(item)
    if not item then return nil end
    local ok = safeCall(function() return item.ID() end, nil)
    if not ok then return nil end

    -- Clicky is a spell datatype; .Spell.Name() is the effect name. Some builds
    -- expose the effect directly via Clicky.Name().
    local spellName = safeCall(function() return item.Clicky.Spell.Name() end, nil)
    if not hasSpell(spellName) then
        spellName = safeCall(function() return item.Clicky.Name() end, nil)
    end
    if hasSpell(spellName) then return spellName end
    return nil
end

carriedItemByName = function(itemName)
    if not hasSpell(itemName) then return nil end

    local item = safeCall(function() return mq.TLO.FindItem('=' .. itemName) end, nil)
    local id = tonumber(safeCall(function() return item.ID() end, 0) or 0) or 0
    if id > 0 then return item end

    item = safeCall(function() return mq.TLO.FindItem(itemName) end, nil)
    id = tonumber(safeCall(function() return item.ID() end, 0) or 0) or 0
    if id > 0 then return item end

    return nil
end

-- Scan worn slots and every bag for items that have a click effect. Returns an
-- ordered, de-duplicated array of { name, source, slotDesc, clickySpell }.
-- Worn slots are 0..22; bag pack slots come from the vendor-sell config range and
-- each container's sub-slots are walked one by one.
local function scanClickyItems()
    local found, seen = {}, {}

    local function consider(item, source, slotDesc)
        local name = safeCall(function() return item.Name() end, nil)
        if not hasSpell(name) then return end
        if seen[name] then return end
        local clicky = itemClickySpellName(item)
        if not clicky then return end
        seen[name] = true
        table.insert(found, {
            name        = name,
            source      = source,
            slotDesc    = slotDesc,
            clickySpell = clicky,
        })
    end

    -- Worn equipment: inventory slots 0..22 are the worn slots.
    for slot = 0, 22 do
        local item = safeCall(function() return mq.TLO.Me.Inventory(slot) end, nil)
        if item and safeCall(function() return item.ID() end, nil) then
            consider(item, 'worn', 'worn slot ' .. slot)
        end
    end

    -- Bags: walk the same main-inventory pack range Vendor Sell uses, then
    -- each container's sub-slots.
    local first = tonumber(config.bagVendorFirstPackSlot or 23) or 23
    local count = tonumber(config.bagVendorPackSlotCount or 12) or 12
    if count < 1 then count = 1 end
    for offset = 0, count - 1 do
        local packSlot = first + offset
        local pack = safeCall(function() return mq.TLO.Me.Inventory(packSlot) end, nil)
        if pack and safeCall(function() return pack.ID() end, nil) then
            local capacity = tonumber(safeCall(function() return pack.Container() end, 0) or 0) or 0
            if capacity > 0 then
                for i = 1, capacity do
                    local sub = safeCall(function() return pack.Item(i) end, nil)
                    if sub and safeCall(function() return sub.ID() end, nil) then
                        consider(sub, 'bag', string.format('bag %d slot %d', packSlot, i))
                    end
                end
            else
                -- A non-container clicky sitting directly in a top-level slot.
                consider(pack, 'inventory', 'inventory slot ' .. packSlot)
            end
        end
    end

    return found
end

-- Refresh the cached clicky-item scan no more often than the configured cadence.
local function refreshClickyItems(force)
    local now = mq.gettime()
    if not force and (now - (state.clickyItemsScanTime or 0)) < (config.playerBuffScanIntervalMs or 5000) then
        return state.clickyItems or {}
    end
    state.clickyItems         = scanClickyItems()
    state.clickyItemsScanTime = now
    return state.clickyItems
end

-- A player-buff entry can be a clicky ITEM, memorized SPELL, or AA. The display
-- name lives in entry.item, entry.spell, or entry.aa; these helpers
-- hide that so the rest of the code can treat entries uniformly.
local function playerBuffKind(entry)
    if type(entry) ~= 'table' then return 'item' end
    local kind = tostring(entry.kind or 'item'):lower()
    if kind == 'spell' then return 'spell' end
    if kind == 'aa' or kind == 'alt' or kind == 'alternate' then return 'aa' end
    return 'item'
end

local function playerBuffName(entry)
    if type(entry) ~= 'table' then return tostring(entry or '') end
    local kind = playerBuffKind(entry)
    if kind == 'spell' then
        return entry.spell or entry.item or entry.name or entry.aa or ''
    elseif kind == 'aa' then
        return entry.aa or entry.name or entry.spell or entry.item or ''
    end
    return entry.item or entry.spell or entry.name or entry.aa or ''
end

local function playerBuffStatusKey(name, kind)
    return string.format('%s:%s', tostring(kind or 'item'), tostring(name or ''))
end

-- Is a name already present in the configured player-buff list (of either kind)?
local function playerBuffListed(name, kind)
    for _, entry in ipairs(config.playerBuffs or {}) do
        if type(entry) == 'table' and playerBuffName(entry) == name then
            if not kind or playerBuffKind(entry) == kind then return true end
        end
    end
    return false
end

-- Fire one configured player buff. Items are clicked through MQ2Cast's item
-- mode; memorized spells go through /cast; AAs activate via /alt activate.
-- Used by the action queue and the per-row Cast/Click/Use buttons.
local function castPlayerBuff(name, kind, force, automatic)
    kind = (kind == 'spell' and 'spell') or (kind == 'aa' and 'aa') or 'item'
    force = force == true
    if not hasSpell(name) then return end
    if not canCast() then
        if force then
            echoStatus('warn', 'Player buff %s skipped; stand still and wait for the current cast to finish.', name)
        end
        return
    end

    if kind == 'aa' then
        if not petBuffAAReady(name) then
            if force then mq.cmdf('/echo \ay[Droid Bot]\ax Skipping player buff AA \ay%s\ax; AA is not ready.', name) end
            return
        end
        local effect = petBuffAAEffectName(name)
        if not force and hasSpell(effect) and meHasBuff(effect) then return end

        withRGPaused(function()
            ensureStandingForHunt()
            local originalTargetId, meId, targeted = targetSelfForAction()
            if not targeted then return end
            if automatic and not routineBuffsAllowed() then
                restoreActionTarget(originalTargetId, meId)
                return
            end
            if automatic then markCooldown('playerbuff_' .. playerBuffStatusKey(name, 'aa')) end
            local used = usePetBuffAA(name)
            if used and isCasting() then used = waitForCast(1500) end
            if used then
                bumpMetric('playerBuffCasts')
                if force then recordEvent('success', string.format('Activated player buff AA: %s.', name)) end
            elseif force then
                recordEvent('warn', string.format('Player buff AA did not activate: %s.', name))
            end
            restoreActionTarget(originalTargetId, meId)
        end)
        return
    end

    if kind == 'spell' then
        if not isMemorized(name) then
            mq.cmdf('/echo \ay[Droid Bot]\ax Skipping player buff \ay%s\ax; spell not memorized.', name)
            return
        end
        if not manaSpellReady(name) or (not force and meHasBuff(name)) then return end

        withRGPaused(function()
            ensureStandingForHunt()
            local originalTargetId, meId, targeted = targetSelfForAction()
            if not targeted then return end
            if automatic and not routineBuffsAllowed() then
                restoreActionTarget(originalTargetId, meId)
                return
            end
            if automatic then markCooldown('playerbuff_' .. playerBuffStatusKey(name, 'spell')) end
            if castMemorizedSpellAndWait(name) then
                bumpMetric('playerBuffCasts')
                if force then recordEvent('success', string.format('Cast player buff spell: %s.', name)) end
            elseif force then
                recordEvent('warn', string.format('Player buff spell did not start: %s.', name))
            end
            restoreActionTarget(originalTargetId, meId)
        end)
        return
    end

    -- Item click: make sure the item is actually on the character first.
    local item = carriedItemByName(name)
    if not item then
        mq.cmdf('/echo \ay[Droid Bot]\ax Skipping player buff \ay%s\ax; item not found on character.', name)
        return
    end
    local ready = safeCall(function() return item.TimerReady() end, nil)
    if ready == false then
        mq.cmdf('/echo \ay[Droid Bot]\ax Skipping player buff \ay%s\ax; item is not ready yet.', name)
        return
    end

    local clicky = itemClickySpellName(item)
    if not force and hasSpell(clicky) and meHasBuff(clicky) then return end

    withRGPaused(function()
        ensureStandingForHunt()
        local originalTargetId, meId, targeted = targetSelfForAction()
        if not targeted then return end
        if automatic and not routineBuffsAllowed() then
            restoreActionTarget(originalTargetId, meId)
            return
        end
        if automatic then markCooldown('playerbuff_' .. playerBuffStatusKey(name, 'item')) end
        mq.cmdf('/useitem "%s"', name)
        mq.delay(1000, function() return isCasting() or (hasSpell(clicky) and meHasBuff(clicky)) end)

        local started = false
        local applied = hasSpell(clicky) and meHasBuff(clicky)
        if isCasting() then
            started = waitForCast(1500)
        elseif not applied then
            -- Some MQ2Emu/MQ2Cast builds do not route named items through
            -- /useitem; fall back to the MQ2Cast item path for bag clickies.
            mq2castItem(name)
            started = waitForCast(1500)
            applied = hasSpell(clicky) and meHasBuff(clicky)
        end

        if started or applied then
            bumpMetric('playerBuffCasts')
        end
        if force then
            recordEvent((started or applied) and 'success' or 'warn',
                string.format('Clicked player buff item: %s%s.', name,
                    hasSpell(clicky) and (' -> ' .. clicky) or ''))
        end
        restoreActionTarget(originalTargetId, meId)
    end)
end

local function selfHealItemName(entry)
    if type(entry) ~= 'table' then return tostring(entry or '') end
    return entry.item or entry.name or entry.spell or ''
end

local function itemPresentAndReady(itemName)
    if not hasSpell(itemName) then return false end

    local findExact = safeCall(function() return mq.TLO.FindItem('=' .. itemName) end, nil)
    local id = tonumber(safeCall(function() return findExact.ID() end, 0) or 0) or 0
    local ready = safeCall(function() return findExact.TimerReady() end, nil)

    if id <= 0 then
        local findLoose = safeCall(function() return mq.TLO.FindItem(itemName) end, nil)
        id = tonumber(safeCall(function() return findLoose.ID() end, 0) or 0) or 0
        ready = safeCall(function() return findLoose.TimerReady() end, nil)
    end

    if id <= 0 then return false end
    if ready == false then return false end
    return true
end

function selfHealItemMeetsConditions(entry, hp)
    local threshold = math.max(1, math.min(100, tonumber(entry.hpPct) or 95))
    return entry.enabled ~= false and hp > 0 and hp <= threshold
        and (entry.combatOnly ~= true or mq.TLO.Me.Combat() == true)
end

local function castSelfHealItem(itemName, entry)
    if not config.selfHealFeaturesEnabled then return end
    if not hasSpell(itemName) then return end
    if entry and (not config.autoSelfHealItems
        or not selfHealItemMeetsConditions(entry, tonumber(mq.TLO.Me.PctHPs()) or 0)) then return end
    if not canCast() then return end
    if not itemPresentAndReady(itemName) then
        echoStatus('warn', 'Skipping self heal item %s; item missing or not ready.', itemName)
        return
    end

    withRGPaused(function()
        maintainHealAutoAttack(true)
        local originalTargetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0)) or 0
        mq2castItem(itemName)
        bumpMetric('selfHealItemClicks')
        recordEvent('success', string.format('Clicked self heal item: %s.', itemName))
        if isCasting() then waitForCast(500) end
        local afterTargetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0)) or 0
        if afterTargetId ~= originalTargetId then
            restoreActionTarget(originalTargetId, afterTargetId)
        end
        maintainHealAutoAttack(true)
    end)
end

function petMaintenanceAllowed()
    return config.petFeaturesEnabled and state.running and not state.bagVendorBusy
        and not state.navInProgress and not navigationActive() and not isDroidBotFeigning()
        and not state.huntRestingForMana and not mq.TLO.Me.Combat() and not healIsPending()
        and next(huntAggroIds()) == nil
end

local function castSummon(petName, spellName, automatic)
    if not config.petFeaturesEnabled or (automatic and not petMaintenanceAllowed()) then return end
    if hasSpell(petName) and ((state.pendingPetSummons and state.pendingPetSummons[petName]) or getPetInfo(petName)) then return end
    if not canCast() then return end
    if not manaSpellReady(spellName) then return end

    local cooldownKey = 'summon_' .. tostring(petName or '')
    if automatic and not cooldownReady(cooldownKey, config.summonCooldownSec) then return end
    local castFinished
    withRGPaused(function()
        if not canCast() or not manaSpellReady(spellName) or (automatic and not petMaintenanceAllowed()) then return end
        if automatic then markCooldown(cooldownKey) end
        castFinished = castMemorizedSpellAndWait(spellName)
    end)

    local petAppeared = hasSpell(petName) and getPetInfo(petName)
    if not castFinished and not petAppeared then return end
    bumpMetric('petSummons')

    -- Check for delayed spawns without blocking combat.
    if hasSpell(petName) and not petAppeared then
        state.pendingPetSummons = state.pendingPetSummons or {}
        state.pendingPetSummons[petName] = mq.gettime() + 45000
    end
end

function petMissingLongEnough(name, present)
    local missing = state.petMissingSince or {}
    state.petMissingSince = missing
    if present then
        missing[name] = nil
        return false
    end
    local now = mq.gettime()
    missing[name] = missing[name] or now
    return now - missing[name] >= 750
end

function checkPendingPetSummons(now)
    if not state.pendingPetSummons then return end
    for name, deadline in pairs(state.pendingPetSummons) do
        if getPetInfo(name) then
            petMissingLongEnough(name, true)
            state.pendingPetSummons[name] = nil
            echoStatus('success', 'Pet %s is here.', name)
        elseif now >= deadline then
            state.pendingPetSummons[name] = nil
            echoStatus('warn', 'Pet %s did not appear within 45 seconds.', name)
        end
    end
end

ensureStandingForHunt = function()
    if isDroidBotFeigning() then return end
    local retries = tonumber(config.huntStandRetries or 3) or 3
    if retries < 1 then retries = 1 end
    for _ = 1, retries do
        local sitting = safeCall(function() return mq.TLO.Me.Sitting() end, false)
        if not sitting then return end
        mq.cmd('/stand')
        mq.delay(500, function() return not safeCall(function() return mq.TLO.Me.Sitting() end, false) end)
    end
end

local function getMePosition()
    local x = tonumber(safeCall(function() return mq.TLO.Me.X() end, 0) or 0) or 0
    local y = tonumber(safeCall(function() return mq.TLO.Me.Y() end, 0) or 0) or 0
    local z = tonumber(safeCall(function() return mq.TLO.Me.Z() end, 0) or 0) or 0
    return x, y, z
end

local function setHuntCampHere()
    local x, y, z = getMePosition()
    config.huntCampX = x
    config.huntCampY = y
    config.huntCampZ = z
    config.huntCampZone = safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''
    config.huntUseCamp = true
    state.dirty = true
    state.lastDirtyTime = mq.gettime()
    mq.cmdf('/echo \ag[Droid Bot]\ax Hunt camp set at %.1f, %.1f, %.1f.', x, y, z)
end

local function clearHuntCamp()
    config.huntUseCamp = false
    config.huntCampX = nil
    config.huntCampY = nil
    config.huntCampZ = nil
    config.huntCampZone = ''
    state.dirty = true
    state.lastDirtyTime = mq.gettime()
    mq.cmd('/echo \ag[Droid Bot]\ax Hunt camp cleared.')
end

local function distance3d(x1, y1, z1, x2, y2, z2)
    x1, y1, z1 = tonumber(x1 or 0) or 0, tonumber(y1 or 0) or 0, tonumber(z1 or 0) or 0
    x2, y2, z2 = tonumber(x2 or 0) or 0, tonumber(y2 or 0) or 0, tonumber(z2 or 0) or 0
    local dx, dy, dz = x1 - x2, y1 - y2, z1 - z2
    return math.sqrt((dx * dx) + (dy * dy) + (dz * dz))
end

function activeTextRows(rows)
    local active = {}
    for i, entry in ipairs(rows or {}) do
        local enabled = true
        local text = ''
        if type(entry) == 'table' then
            enabled = (entry.enabled ~= false)
            text = trim(entry.text or entry.name or entry.term or '')
        else
            text = trim(entry)
        end
        if enabled and text ~= '' then
            active[#active + 1] = { index = i, text = text:lower() }
        end
    end
    return active
end

function huntIgnoreNameKey(name)
    return trim(tostring(name or ''):lower():gsub('[%s_]+', ' '):gsub("'", ''))
end

function mobIsBlacklisted(name, ignoreRows)
    name = huntIgnoreNameKey(name)
    if name == '' then return false end
    for _, entry in ipairs(ignoreRows or activeTextRows(config.huntIgnoreNames)) do
        local term = huntIgnoreNameKey(entry.text)
        if term ~= '' and name:find(term, 1, true) then return true end
    end
    return false
end

function addHuntIgnoreFilter(name)
    name = trim(name)
    local key = huntIgnoreNameKey(name)
    for index, row in ipairs(config.huntIgnoreNames) do
        local text = type(row) == 'table' and row.text or row
        if huntIgnoreNameKey(text) == key then
            if type(row) == 'table' then
                row.enabled = true
            else
                config.huntIgnoreNames[index] = {text = text, enabled = true}
            end
            markConfigDirty()
            return
        end
    end
    table.insert(config.huntIgnoreNames, {text = name, enabled = true})
    markConfigDirty()
end

function huntIsGuardName(name)
    local words = ' ' .. tostring(name or ''):lower():gsub('[^%w]+', ' ') .. ' '
    for _, title in ipairs({'guard', 'guardsman', 'sentry', 'watchman', 'sergeant', 'captain', 'lieutenant', 'commander', 'kirak vil'}) do
        if words:find(' ' .. title .. ' ', 1, true) then return true end
    end
    return false
end

-- "Skip guards" is for city guards. Instances such as Mythic content have none.
function huntGuardProtected(name)
    if config.huntProtectGuards == false or not huntIsGuardName(name) then return false end
    local zone = currentZoneKey and currentZoneKey()
    local instance = tonumber(tostring(zone or ''):match(':(%d+)$'))
    return not (instance and instance > 0)
end

function huntCanDefendAgainst(name)
    local epicFarm = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    if epicFarm and DROID_EPIC_FARM.isProtectedTarget and DROID_EPIC_FARM:isProtectedTarget(name) then return false end
    local epicPrimary = epicFarm and DROID_EPIC_FARM.isPrimaryTarget and DROID_EPIC_FARM:isPrimaryTarget(name)
    -- Fight back against generic mobs such as "a Chetari guard"; only named guards stay protected.
    if not epicPrimary and huntGuardProtected(name) and not tostring(name):match('^[Aa]n? ') then return false end
    return epicPrimary or config.huntDefendAgainstIgnored == true or not mobIsBlacklisted(name)
end

function huntTargetAllowed(name, level, minLevel, maxLevel, playerLevel, conColor)
    local epicFarm = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    if epicFarm then
        local epicPrimary = DROID_EPIC_FARM.isPrimaryTarget and DROID_EPIC_FARM:isPrimaryTarget(name)
        if not epicPrimary and huntGuardProtected(name) then return false end
        return DROID_EPIC_FARM:allows(name) == true
    end
    if level > 0 and (level < minLevel or level > maxLevel) then return false end
    if huntGuardProtected(name) then return false end
    conColor = trim(tostring(conColor or '')):upper()
    if conColor == 'GREY' or conColor == 'GRAY' then
        local hunt = state.mythicHunt
        return hunt ~= nil and mythicHuntNeedsMob(hunt.progress, name)
    end
    if conColor == 'RED' then return config.huntAllowRedCons == true end
    if conColor == 'YELLOW' or (conColor == '' and config.huntAllowRedCons == true) then return true end
    return not playerLevel or playerLevel <= 0 or (level > 0 and level <= playerLevel)
end

local function mobPriorityMatch(name, priorityRows)
    if not config.huntPriorityEnabled then return nil, nil end
    name = huntIgnoreNameKey(name)
    if name == '' then return nil, nil end
    for _, entry in ipairs(priorityRows or activeTextRows(config.huntPriorityNames)) do
        local term = huntIgnoreNameKey(entry.text)
        if term ~= '' and name:find(term, 1, true) then
            return entry.index, entry.text
        end
    end
    return nil, nil
end

local function mobPassesValueTargetLevel(level, context)
    if DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled then return true end
    context = context or {}
    if context.valueMinLevelEnabled ~= true then return true end
    level = tonumber(level or 0) or 0
    if level <= 0 then return true end
    local valueMinLevel = tonumber(context.valueMinLevel or config.huntValueTargetMinLevel or 1) or 1
    return level >= valueMinLevel
end

local function mobIsTemporarilyIgnored(id)
    id = tonumber(id or 0) or 0
    if id <= 0 then return false end
    local untilTime = state.huntBadTargetCooldowns[id]
    if not untilTime then return false end
    if mq.gettime() >= untilTime then
        state.huntBadTargetCooldowns[id] = nil
        return false
    end
    return true
end

local function temporarilyIgnoreMob(id, reason, retrySeconds)
    id = tonumber(id or 0) or 0
    if id <= 0 then return end
    local seconds = retrySeconds or tonumber(config.huntRetargetCooldownSec) or 30
    state.huntBadTargetCooldowns[id] = mq.gettime() + seconds * 1000
    state.lastAlert.hunt_find = nil
    bumpMetric('ignoredTargets')
    if reason and reason ~= '' then
        if state.mythicHunt and state.mythicHunt.kind == 'crawl' then
            recordCrawlRecovery('Pull skipped for ' .. seconds .. 's: ' .. reason)
        end
        mq.cmdf('/echo \ay[Droid Bot]\ax Hunting: temporarily ignoring target: %s', reason)
    end
end

local function petNeedsRecoveryPause()
    if not config.petFeaturesEnabled then return false end
    if not config.huntPauseNewTargetsOnLowPetHP then return false end
    for _, pet in ipairs(getLivePets()) do
        local hp = tonumber(pet.hp or 0) or 0
        if hp > 0 and hp <= (tonumber(config.petHpThreshold or 50) or 50) then
            state.huntStatus = string.format('Paused: pet %s low HP (%d%%)', pet.name or 'pet', hp)
            return true
        end
    end
    return false
end

resetHuntCombatMonitor = function()
    state.huntCampFightId = nil
    state.huntRunnerId = nil
    state.huntRunnerUntil = nil
    state.huntMQ2MeleeTargetId = nil
    releaseHuntStick()
    state.huntCombatTargetId = 0
    state.huntCombatStartTime = 0
    state.huntCombatLastHp = 0
    state.huntCombatLastHpTime = 0
    state.huntCombatPausedAt = nil
end

function pauseHuntCombatProgress(now)
    if (state.huntCombatTargetId or 0) > 0 then
        state.huntCombatPausedAt = state.huntCombatPausedAt or now
    end
end

local function updateHuntCombatMonitor(target)
    if not target then
        resetHuntCombatMonitor()
        return true
    end

    local now = mq.gettime()
    local targetId = tonumber(target.id) or 0
    local hp = tonumber(target.hp) or 0
    if state.huntCombatTargetId ~= targetId then
        state.huntCombatTargetId = targetId
        state.huntCombatStartTime = now
        state.huntCombatLastHp = hp
        state.huntCombatLastHpTime = now
        state.huntCombatPausedAt = nil
        return true
    end

    if state.huntCombatPausedAt then
        state.huntCombatLastHpTime = math.min(now, state.huntCombatLastHpTime + now - state.huntCombatPausedAt)
        state.huntCombatPausedAt = nil
    end
    if hp < state.huntCombatLastHp then state.huntCombatLastHpTime = now end
    state.huntCombatLastHp = hp
    if targetId == state.huntDefenderId then return true end

    local noProgress = tonumber(config.huntNoProgressTimeoutSec) or 0
    local combatTimeout = tonumber(config.huntCombatTimeoutSec) or 0
    local reason, status
    if noProgress > 0 and now - state.huntCombatLastHpTime >= noProgress * 1000 then
        reason, status = string.format('no HP progress for %gs', noProgress), 'Cleared stuck/no-progress target.'
    elseif combatTimeout > 0 and now - state.huntCombatStartTime >= combatTimeout * 1000 then
        reason, status = string.format('combat timeout after %gs', combatTimeout), 'Cleared timed-out target.'
    end
    if not reason then return true end

    temporarilyIgnoreMob(targetId, reason)
    if tonumber(mq.TLO.Target.ID()) == targetId then
        mq.cmd('/attack off')
        mq.cmd('/target clear')
    end
    state.huntStatus = status
    state.huntLastTargetId, state.huntLastTargetName = 0, nil
    resetHuntCombatMonitor()
    return false
end

function huntSpawnHasMaster(spawn)
    return (tonumber(safeCall(function() return spawn.Master.ID() end, nil)) or 0) > 0
end

function huntSpawnIsDead(spawn)
    return safeCall(function() return spawn.Type() end, '') == 'Corpse'
        or safeCall(function() return spawn.Dead() end, false) == true
end

function huntNpcHealth(spawn)
    if huntSpawnIsDead(spawn) then return nil end
    local hp = tonumber(safeCall(function() return spawn.PctHPs() end, nil))
    if not hp or hp < 0 then return nil end
    -- Low-health live NPCs may round down to a displayed 0%.
    return math.max(1, hp), hp
end

function huntCampAllowsPosition(x, y, z, zone)
    if DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled then return true end
    if not config.huntUseCamp then return true end
    local cx, cy, cz = tonumber(config.huntCampX), tonumber(config.huntCampY), tonumber(config.huntCampZ)
    if not cx or not cy or not cz then return true end
    if hasSpell(config.huntCampZone) then
        zone = zone or safeCall(function() return mq.TLO.Zone.ShortName() end, '')
        if zone ~= config.huntCampZone then return false end
    end
    if not x or not y or not z then return false end
    return distance3d(x, y, z, cx, cy, cz) <= (tonumber(config.huntCampRadius) or 500)
end

function huntNewTargetWithinLimits(target)
    if not huntCampAllowsPosition(target.x, target.y, target.z) then return false end
    local epicFarm = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    local height = epicFarm and 0 or (tonumber(config.huntPullVerticalLimit) or 0)
    if height > 0 then
        local baseZ = config.huntUseCamp and tonumber(config.huntCampZ) or tonumber(mq.TLO.Me.Z())
        if baseZ and (not target.z or math.abs(target.z - baseZ) > height) then return false end
    end
    local radius = math.max(epicFarm and 8000 or 1, tonumber(config.huntSearchRadius) or 1000)
    if target.distance > radius then return false end
    local travel = selectedMovementMode() == 'nav' and (tonumber(config.huntPullTravelLimit) or 350) or 0
    if epicFarm and travel > 0 then travel = math.max(travel, 8000) end
    if config.huntWarpToTarget and travel > 0 and target.distance > travel then return false end
    local hunt = state.mythicHunt
    return (hunt and mythicHuntNeedsMob(hunt.progress, target.name))
        or mobPassesValueTargetLevel(target.level, {valueMinLevelEnabled = config.huntValueTargetMinLevelEnabled})
end

local function getMobInfoFromSpawn(spawn, context, distance, measuredZ)
    if not spawn then return nil end
    context = context or {}

    local exists = safeCall(function() return spawn() end, false)
    if not exists then return nil end

    local spawnType = safeCall(function() return spawn.Type() end, '') or ''
    if spawnType == 'Corpse' or spawnType == 'PC' then return nil end
    if spawnType ~= '' and spawnType ~= 'NPC' then return nil end

    if config.huntSkipPets and huntSpawnHasMaster(spawn) then return nil, 'safety' end

    local hp = huntNpcHealth(spawn)
    if not hp then return nil end

    local id = tonumber(safeCall(function() return spawn.ID() end, 0) or 0) or 0
    if id <= 0 then return nil end
    if mobIsTemporarilyIgnored(id) or huntAddIsControlled(id) then return nil, 'ignored' end

    local meId = tonumber(context.meId or 0) or 0
    if meId <= 0 then
        meId = tonumber(safeCall(function() return mq.TLO.Me.ID() end, 0) or 0) or 0
    end
    if meId > 0 and id == meId then return nil end

    local name = safeCall(function() return spawn.CleanName() end, nil)
        or safeCall(function() return spawn.Name() end, '')
        or ''
    if mobIsBlacklisted(name, context.ignoreRows) then return nil, 'ignored' end

    local level = tonumber(safeCall(function() return spawn.Level() end, 0) or 0) or 0
    local minLevel = tonumber(context.minLevel or config.huntMinMobLevel or 1) or 1
    local maxLevel = tonumber(context.maxLevel or config.huntMaxMobLevel or 999) or 999
    local playerLevel = context.playerLevel or tonumber(mq.TLO.Me.Level())
    local conColor = safeCall(function() return spawn.ConColor() end, '') or ''
    if not huntTargetAllowed(name, level, minLevel, maxLevel, playerLevel, conColor) then return nil, 'safety' end
    local hunt = state.mythicHunt
    local namedObjective = hunt and not hunt.farmingLockout and mythicHuntNeedsMob(hunt.progress, name)
    if not namedObjective and not mobPassesValueTargetLevel(level, context) then return nil, 'safety' end

    local x = tonumber(safeCall(function() return spawn.X() end, 0) or 0) or 0
    local y = tonumber(safeCall(function() return spawn.Y() end, 0) or 0) or 0
    local z = measuredZ or tonumber(safeCall(function() return spawn.Z() end, nil)) or 0

    if not huntCampAllowsPosition(x, y, z, context.zoneNow) then return nil end

    local priorityRank, priorityText = mobPriorityMatch(name, context.priorityRows)
    if DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
        and DROID_EPIC_FARM.isPrimaryTarget and DROID_EPIC_FARM:isPrimaryTarget(name) then
        priorityRank, priorityText = 0, 'Epic target'
    end
    if hunt then
        if namedObjective then
            priorityRank, priorityText = 0, 'Mythic objective'
        elseif not hunt.farmingLockout and not hunt.progress.quotaPending then
            return nil
        end
    end
    return {
        id = id,
        name = name,
        hp = hp,
        level = level,
        distance = distance,
        type = spawnType,
        x = x,
        y = y,
        z = z,
        priorityRank = priorityRank,
        priorityText = priorityText,
        mythicObjective = namedObjective == true,
        conColor = conColor,
    }
end

function navReadinessError()
    if safeCall(function() return mq.TLO.Plugin('MQ2Nav').IsLoaded() end, nil) == false then
        return 'MQ2Nav is not loaded.'
    end
    if safeCall(function() return mq.TLO.Navigation.MeshLoaded() end, nil) == false then
        return 'MQ2Nav has no mesh loaded for this zone.'
    end
end

function measureHuntRoute(mob, travelLimit)
    local limit = travelLimit or tonumber(config.huntPullTravelLimit) or 350
    if limit > 0 and mob.distance > limit then return false, 'travel' end

    if state and state.huntStandoffPoints then state.huntStandoffPoints[mob.id] = nil end
    local args = string.format('id %d', mob.id)
    local length = tonumber(safeCall(function() return mq.TLO.Navigation.PathLength(args)() end, nil))
    if length and length > 0 then
        if limit > 0 and length > limit then return false, 'travel' end
        mob.travelDistance = math.max(mob.distance, length)
        return true
    end
    if length and length < 0 then return false, 'unreachable' end

    -- Older builds can expose reachability without a usable length.
    local exists = safeCall(function() return mq.TLO.Navigation.PathExists(args)() end, nil)
    if exists == false then return false, 'unreachable' end
    if exists == true then return true end
    return true, 'unverified'
end


function huntDirectNavArrival(mob)
    local stopDistance = math.max(1, tonumber(config.navStopDistance) or 12)
    if mob.distance > stopDistance then return false end
    local spawn = mq.TLO.Spawn(string.format('id %d', mob.id))
    if tonumber(safeCall(function() return spawn.ID() end, nil)) ~= mob.id then return false end
    if config.huntMelee then
        local maxRange = tonumber(safeCall(function() return spawn.MaxRangeTo() end, nil))
        stopDistance = huntMeleeNavDistance({maxRange = maxRange}, stopDistance)
    end
    return mob.distance <= stopDistance
        and safeCall(function() return spawn.LineOfSight() end, false) == true
end

function huntRouteFailureMatches(entry, mob, scan)
    return entry and entry.name == mob.name
        and distance3d(scan.x, scan.y, scan.z, entry.x, entry.y, entry.z) <= 6
        and distance3d(mob.x, mob.y, mob.z, entry.tx, entry.ty, entry.tz) <= 4
end

function huntRouteFailureCached(entry, mob, scan)
    return huntRouteFailureMatches(entry, mob, scan) and scan.now < entry.untilMs
end

function updateHuntRouteFailure(entry, mob, scan)
    local retryMs = 2000
    if huntRouteFailureMatches(entry, mob, scan) and scan.now - entry.untilMs <= 8000 then
        retryMs = math.min(8000, (entry.retryMs or 2000) * 2)
    end
    return {untilMs = scan.now + retryMs, retryMs = retryMs, name = mob.name,
        x = scan.x, y = scan.y, z = scan.z, tx = mob.x, ty = mob.y, tz = mob.z}
end

function huntCandidateWinsTie(a, b)
    local aPriority, bPriority = a.priorityRank or math.huge, b.priorityRank or math.huge
    if aPriority ~= bPriority then return aPriority < bPriority end
    return a.id < b.id
end

function advanceHuntRouteProbe(probe, budget)
    local calls = 0
    while probe.index <= #probe.candidates do
        local mob = probe.candidates[probe.index]
        local best = probe.best
        local bestDistance = best and (best.travelDistance or best.distance) or math.huge
        if best and best.mythicObjective and not mob.mythicObjective then break end
        if best and best.mythicObjective == mob.mythicObjective and mob.distance > bestDistance then break end
        local reachable, reason
        local cached = probe.previous[mob.id]
        if huntDirectNavArrival(mob) then
            reachable = true
        elseif probe.navError then
            reachable, reason = false, 'unreachable'
        elseif not probe.force and huntRouteFailureCached(cached, mob, probe) then
            reachable, reason = false, 'unreachable'
            probe.failures[mob.id] = cached
        else
            if calls >= budget then return false end
            calls = calls + 1
            reachable, reason = measureHuntRoute(mob, probe.travelLimit)
            if reason == 'unreachable' then
                probe.failures[mob.id] = updateHuntRouteFailure(cached, mob, probe)
            end
        end
        probe.index = probe.index + 1
        if probe.namedStatus and mob.crawlNamedKey then
            probe.namedStatus[mob.crawlNamedKey] = reachable and (reason == 'unverified' and 'Alive · path unverified' or 'Reachable')
                or 'Alive · path blocked'
        end
        if reachable and probe.staging and not mob.travelDistance then
            probe.counts.unverified = (probe.counts.unverified or 0) + 1
        elseif reachable and reason == 'unverified' then
            -- Candidates are already sorted by distance and priority.
            mob.routeUnverified = true
            probe.fallback = probe.fallback or mob
        elseif reachable then
            local distance = mob.travelDistance or mob.distance
            if not best or (mob.mythicObjective and not best.mythicObjective) or (mob.mythicObjective == best.mythicObjective
                and (distance < bestDistance or (distance == bestDistance and huntCandidateWinsTie(mob, best)))) then
                probe.best = mob
            end
        else
            probe.counts[reason] = probe.counts[reason] + 1
        end
    end
    return true
end

function finishHuntRouteProbe(probe)
    if not advanceHuntRouteProbe(probe, 16) then
        state.huntScanSummary = string.format('Checking MQ2Nav paths (%d/%d).', probe.index - 1, #probe.candidates)
        return nil, state.huntScanSummary, true
    end
    state.huntRouteProbe = nil
    local selected = probe.best or probe.fallback
    if not probe.namedStatus and probe.fallback and probe.fallback.mythicObjective and selected and not selected.mythicObjective then
        selected = probe.fallback
    end
    if selected then
        state.huntOffMeshCandidate = nil
        state.huntOffMeshAttempts = 0
        state.huntScanSummary = nil
        return selected
    end
    local counts = probe.counts
    if not probe.staging and not probe.navError and #probe.candidates > 0
        and counts.unreachable == #probe.candidates then
        local losCand
        for i = 1, math.min(#probe.candidates, 8) do
            local cand = probe.candidates[i]
            if (cand.distance or math.huge) <= 220 then
                local inLos = safeCall(function()
                    return mq.TLO.Spawn(string.format('id %d', cand.id)).LineOfSight()
                end, false) == true
                if inLos then
                    losCand = losCand or cand
                    if probe.x and probe.y and cand.x and cand.y and cand.z then
                        local dx, dy = probe.x - cand.x, probe.y - cand.y
                        local dist2d = math.sqrt(dx * dx + dy * dy)
                        if dist2d >= 0.5 then
                            local standoffDist = 9.5
                            local sx = cand.x + (dx / dist2d) * standoffDist
                            local sy = cand.y + (dy / dist2d) * standoffDist
                            local sz = (probe.z and math.abs(cand.z - probe.z) <= 14) and probe.z or cand.z
                            local standArgs = string.format('locxyz %.1f %.1f %.1f', sx, sy, sz)
                            local standLen = tonumber(safeCall(function() return mq.TLO.Navigation.PathLength(standArgs)() end, nil))
                            if standLen and standLen > 0 and ((probe.travelLimit or 0) <= 0 or standLen <= probe.travelLimit) then
                                state.huntStandoffPoints = state.huntStandoffPoints or {}
                                state.huntStandoffPoints[cand.id] = {x = sx, y = sy, z = sz}
                                cand.travelDistance = math.max(cand.distance, standLen)
                                if probe.failures then probe.failures[cand.id] = nil end
                                state.huntOffMeshCandidate = nil
                                state.huntOffMeshAttempts = 0
                                state.huntScanSummary = nil
                                return cand
                            end
                        end
                    end
                end
            end
        end
        local lastKillUnreachable = false
        local lastKill = state.huntLastKillPosition
        if not losCand and lastKill and lastKill.zone == probe.zone and lastKill.x and lastKill.y and lastKill.z then
            local lkArgs = string.format('locxyz %.1f %.1f %.1f', lastKill.x, lastKill.y, lastKill.z)
            local lkLen = tonumber(safeCall(function() return mq.TLO.Navigation.PathLength(lkArgs)() end, nil))
            lastKillUnreachable = lkLen ~= nil and lkLen < 0
        end
        if losCand or lastKillUnreachable then
            state.huntOffMeshCandidate = losCand or probe.candidates[1]
        end
    end
    local summary = string.format('No target: %d scanned, %d ignored, %d guard/level, %d travel, %d vertical, %d unreachable, %d other filters.',
        counts.scanned, counts.ignored, counts.safety, counts.travel, counts.vertical, counts.unreachable, counts.other)
    if probe.navError then summary = probe.navError .. ' ' .. summary end
    if counts.unverified then summary = summary .. string.format(' %d lacked a measured route.', counts.unverified) end
    if probe.visibleOnly then summary = summary .. ' Waiting for visible targets near the blocked door.' end
    state.huntScanSummary = summary
    return nil, summary
end

local function findClosestMob(forcePathCheck, staging)
    local epicHold = DROID_EPIC_FARM and state.epicFarmActive and DROID_EPIC_FARM:hold()
    if epicHold then return nil, epicHold end
    local crawlHold = mythicPullHoldReason()
    if crawlHold then return nil, crawlHold end
    local epicFarmActive = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    local campZone = (not epicFarmActive and config.huntUseCamp) and (safeCall(function() return mq.TLO.Zone.ShortName() end, '') or '') or nil
    if campZone and config.huntCampX and config.huntCampY and config.huntCampZ
        and hasSpell(config.huntCampZone) and campZone ~= config.huntCampZone then
        local reason = string.format('Camp is set in %s. Set a camp here to pull in this zone.', config.huntCampZone)
        state.huntScanSummary = reason
        return nil, reason
    end
    local radius = tonumber(config.huntSearchRadius or 1000) or 1000
    if radius < 1 then radius = 1 end
    if epicFarmActive then radius = math.max(radius, 8000) end
    local stagingLimit = staging and (tonumber(config.huntStageTravelLimit) or 1500)
    if stagingLimit then radius = math.max(radius, stagingLimit) end

    local useNav = selectedMovementMode() == 'nav' and config.huntWarpToTarget
    local navError = useNav and navReadinessError()
    local visibleOnly = useNav and lockedDoorBlockActive()
    local zone = useNav and currentZoneKey()
    local px, py, pz
    if useNav then px, py, pz = getMePosition() end
    local now = mq.gettime()
    local probe = state.huntRouteProbe
    if probe and probe.force == forcePathCheck and probe.staging == staging and useNav and probe.zone == zone and probe.navError == navError
        and probe.visibleOnly == visibleOnly and probe.settingsAt == state.lastDirtyTime and now - probe.startedAt < 15000
        and distance3d(px, py, pz, probe.x, probe.y, probe.z) <= 6 then
        probe.now = now
        return finishHuntRouteProbe(probe)
    end
    state.huntRouteProbe = nil

    local context = {
        meId = tonumber(safeCall(function() return mq.TLO.Me.ID() end, 0) or 0) or 0,
        playerLevel = tonumber(mq.TLO.Me.Level()),
        minLevel = tonumber(config.huntMinMobLevel or 1) or 1,
        maxLevel = tonumber(config.huntMaxMobLevel or 999) or 999,
        zoneNow = campZone,
        ignoreRows = activeTextRows(config.huntIgnoreNames),
        priorityRows = activeTextRows(config.huntPriorityNames),
        valueMinLevelEnabled = config.huntValueTargetMinLevelEnabled == true,
        valueMinLevel = tonumber(config.huntValueTargetMinLevel or 1) or 1,
    }

    local counts = {scanned = 0, ignored = 0, safety = 0, other = 0, unreachable = 0, travel = 0}
    local visibleOnly = useNav and lockedDoorBlockActive()
    local verticalLimit = epicFarmActive and 0 or math.max(0, tonumber(config.huntPullVerticalLimit) or 0)
    local originZ = (not epicFarmActive and config.huntUseCamp) and tonumber(config.huntCampZ) or tonumber(mq.TLO.Me.Z())
    counts.vertical = 0
    local candidates = {}
    local crawl = state.mythicHunt
    local namedStatus
    if crawl and crawl.kind == 'crawl' and crawl.progress then
        namedStatus = {}
        for key in pairs(crawl.progress.needed or {}) do namedStatus[key] = 'Not seen in range' end
        crawl.namedCandidates = namedStatus
    end
    local travelLimit = useNav and (stagingLimit or (tonumber(config.huntPullTravelLimit) or 350)) or 0
    if epicFarmActive and travelLimit > 0 then travelLimit = math.max(travelLimit, 8000) end
    local function collect(spawn)
        if spawn.Type() == 'NPC' then
            local distance = tonumber(spawn.Distance3D() or spawn.Distance())
            if distance and distance <= radius then
                counts.scanned = counts.scanned + 1
                local named = namedStatus and mythicMobKey(spawn.CleanName())
                if named and namedStatus[named] then
                    namedStatus[named] = mobIsTemporarilyIgnored(spawn.ID()) and 'Temporarily skipped' or 'Alive · filtered'
                end
                if travelLimit > 0 and distance > travelLimit then
                    counts.travel = counts.travel + 1
                    return false
                end
                if visibleOnly and safeCall(function() return spawn.LineOfSight() end, nil) == false then
                    counts.other = counts.other + 1
                    return false
                end
                local z
                if verticalLimit > 0 and originZ then
                    z = tonumber(spawn.Z())
                    if z and math.abs(z - originZ) > verticalLimit then
                        counts.vertical = counts.vertical + 1
                        return false
                    end
                end
                local info, reason = getMobInfoFromSpawn(spawn, context, distance, z)
                if info then
                    if named and namedStatus[named] then
                        namedStatus[named] = useNav and 'Alive · checking path' or 'Alive · eligible'
                        info.crawlNamedKey = named
                    end
                    candidates[#candidates + 1] = info
                else
                    reason = reason or 'other'
                    counts[reason] = counts[reason] + 1
                end
            end
        end
        return false
    end

    if type(mq.getFilteredSpawns) == 'function' then
        mq.getFilteredSpawns(collect)
    else
        local query = string.format('npc radius %d', radius)
        local index = 1
        while true do
            local spawn = mq.TLO.NearestSpawn(string.format('%d,%s', index, query))
            if not spawn or not safeCall(function() return spawn() end, false) then break end
            collect(spawn)
            index = index + 1
        end
    end

    table.sort(candidates, function(a, b)
        if a.mythicObjective ~= b.mythicObjective then return a.mythicObjective end
        if a.distance ~= b.distance then return a.distance < b.distance end
        return huntCandidateWinsTie(a, b)
    end)
    if not useNav and candidates[1] then
        state.huntScanSummary = nil
        return candidates[1]
    end

    if not useNav then return finishHuntRouteProbe({candidates = {}, index = 1, counts = counts}) end

    local previous = state.huntRouteFailureZone == zone and state.huntRouteFailures or {}
    local failures = {}
    state.huntRouteFailureZone, state.huntRouteFailures = zone, failures
    probe = {candidates = candidates, index = 1, counts = counts, force = forcePathCheck, staging = staging, travelLimit = travelLimit, navError = navError,
        visibleOnly = visibleOnly, previous = previous, failures = failures, zone = zone, namedStatus = namedStatus,
        x = px, y = py, z = pz, now = now, startedAt = now, settingsAt = state.lastDirtyTime}
    state.huntRouteProbe = probe
    return finishHuntRouteProbe(probe)
end

function rememberHuntPullChoice(mob)
    local distance = tonumber(mob.distance) or 0
    local route = mob.travelDistance and string.format(', %.0f path units', mob.travelDistance) or ''
    if mob.routeUnverified then route = ', route unverified' end
    state.huntLastPullChoice = string.format('%s (%s, %.0f units away%s)',
        mob.name or 'mob', mob.conColor and mob.conColor ~= '' and mob.conColor:lower() or 'unknown con', distance, route)
end

function runManualHuntSearch()
    local reason
    if state.huntPullsPaused then
        reason = 'New pulls are paused.'
    elseif isDroidBotFeigning() then
        reason = 'You are feigned.'
    elseif mq.TLO.Me.Combat() or next(huntAggroIds()) then
        reason = 'Combat is active.'
    elseif state.navInProgress or navigationActive() or navigationPaused() then
        reason = 'A navigation route is already active.'
    elseif isCasting() then
        reason = 'A cast is in progress.'
    else
        reason = mythicPullHoldReason()
        if not reason and huntRecoveryHoldsPull() then reason = state.huntStatus end
    end
    if reason then
        if state.huntRouteProbe and state.huntRouteProbe.force then state.huntRouteProbe = nil end
        state.huntManualSearchNotice = { text = reason, expiresAt = mq.gettime() + 6000 }
        return
    end
    state.huntManualSearchNotice = nil
    local mob, reason, pending = findClosestMob(true)
    if pending then
        state.huntStatus = reason
        return
    end
    if not mob then
        if state.huntRouteProbe and state.huntRouteProbe.force then state.huntRouteProbe = nil end
        state.huntStatus = reason or 'No mobs found in radius.'
        echoStatus('warn', '%s', state.huntStatus)
        return
    end
    bumpMetric('targetsFound')
    setMetric('lastTargetName', mob.name or 'mob')
    rememberHuntPullChoice(mob)
    state.huntStatus = string.format('Manual engage queued for %s.', mob.name or 'mob')
    queueAction({type = 'huntengage', targetId = mob.id, targetName = mob.name})
end

function huntTargetIsRunning(targetId, hp)
    if hp <= 0 or hp > 25 or state.huntRunnerId ~= targetId then
        state.huntRunnerId = nil
        state.huntRunnerUntil = nil
    end
    if hp <= 0 or hp > 25 then return false end

    local now = mq.gettime()
    -- Briefly retain a positive reading across heading updates, then let
    -- melee resume if the mob stops fleeing or is rooted.
    if safeCall(function() return mq.TLO.Target.Moving() end, false) == true
        and safeCall(function() return mq.TLO.Target.Fleeing() end, false) == true then
        state.huntRunnerId = targetId
        state.huntRunnerUntil = now + 600
        return true
    end
    return state.huntRunnerId == targetId and now < (state.huntRunnerUntil or 0)
end

local function getCurrentHuntTarget()
    local targetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    if targetId <= 0 then return nil end
    -- Pull filters never apply to a mob that is already attacking us.
    local defending = state.huntDefenderId == targetId or huntIsAttackingMe(targetId)
    if huntAddIsControlled(targetId) or (not defending and mobIsTemporarilyIgnored(targetId)) then return nil end

    local targetType = safeCall(function() return mq.TLO.Target.Type() end, '') or ''
    if targetType == 'Corpse' or targetType == 'PC' then return nil end
    if targetType ~= '' and targetType ~= 'NPC' then return nil end
    if not defending and config.huntSkipPets and huntSpawnHasMaster(mq.TLO.Target) then return nil end

    local hp, displayHp = huntNpcHealth(mq.TLO.Target)
    if not hp then return nil end

    local level = tonumber(safeCall(function() return mq.TLO.Target.Level() end, 0) or 0) or 0
    local distance = tonumber(safeCall(function() return mq.TLO.Target.Distance3D() end, nil)
        or safeCall(function() return mq.TLO.Target.Distance() end, 0)
        or 0) or 0
    local name = safeCall(function() return mq.TLO.Target.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Target.Name() end, '')
        or ''
    local hunt = state.mythicHunt
    if hunt and not defending and targetId ~= state.huntLastTargetId
        and (mythicPullHoldReason() or (not hunt.farmingLockout and not hunt.progress.quotaPending and not mythicHuntNeedsMob(hunt.progress, name))) then return nil end
    if defending then
        if not huntCanDefendAgainst(name) then return nil end
    elseif mobIsBlacklisted(name) then return nil end
    if not defending and (not huntTargetAllowed(name, level, tonumber(config.huntMinMobLevel) or 1,
        tonumber(config.huntMaxMobLevel) or 999, tonumber(mq.TLO.Me.Level()),
        safeCall(function() return mq.TLO.Target.ConColor() end, ''))) then return nil end

    local x = tonumber(safeCall(function() return mq.TLO.Target.X() end, 0) or 0) or 0
    local y = tonumber(safeCall(function() return mq.TLO.Target.Y() end, 0) or 0) or 0
    local z = tonumber(safeCall(function() return mq.TLO.Target.Z() end, 0) or 0) or 0
    local maxRange = tonumber(safeCall(function() return mq.TLO.Target.MaxRangeTo() end, nil))

    local target = {id = targetId, name = name, hp = hp, displayHp = displayHp, level = level, distance = distance,
        type = targetType, x = x, y = y, z = z, maxRange = maxRange}
    if config.huntEnabled and not defending and targetId ~= state.huntLastTargetId
        and not huntNewTargetWithinLimits(target) then return nil end
    target.runner = huntTargetIsRunning(targetId, hp)
    return target
end

local function targetMobById(targetId)
    return selectActionTarget(targetId, 1500)
end

function formatMovementValue(value)
    value = tonumber(value)
    if not value then return '0' end
    return string.format('%.2f', value)
end

function expandMovementTemplate(template, values)
    local cmd = tostring(template or '')
    values = values or {}
    for key, value in pairs(values) do
        cmd = cmd:gsub('{' .. key .. '}', tostring(value or ''))
    end
    return trim(cmd)
end

function navigationActive()
    return safeCall(function() return mq.TLO.Navigation.Active() end, false) == true
end

function stopNavigation()
    local cmd = trim(config.navStopCmd or '/squelch /nav stop log=off')
    if cmd ~= '' and (navigationActive() or (state.navInProgress and navigationPaused())) then mq.cmd(cmd) end
end

-- Dragon Necropolis grates and big doors can stop movement without being opened.
-- When we are trying to move but are not getting anywhere, click the closed one.
function openStuckGrate()
    local now = mq.gettime()
    if now < (state.grateCheckAt or 0) then return end
    state.grateCheckAt = now + 200
    local trying = safeCall(function()
        return not mq.TLO.Me.Zoning() and mq.TLO.Navigation.Paused() ~= true
            and (mq.TLO.Navigation.Active() == true or mq.TLO.Me.Moving() == true)
    end, false)
    if not trying then state.grateStuck = nil return end
    local x, y, z = getMePosition()
    local stuck = state.grateStuck
    if not stuck or distance3d(stuck.x, stuck.y, stuck.z, x, y, z) > 3 then
        state.grateStuck = {x = x, y = y, z = z, since = now, triedAt = {}}
        return
    end
    if now - stuck.since < 1200 then return end
    local closest, closestDistance = nil, math.huge
    local function consider(id, reach)
        if now < (stuck.triedAt[id] or 0) then return end
        safeCall(function()
            local door = mq.TLO.Switch(id)
            local distance = tonumber(door.Distance3D())
            if door.Open() == false and distance and distance <= reach and distance < closestDistance then
                closest, closestDistance = id, distance
            end
        end)
    end
    local zone = safeCall(function() return mq.TLO.Zone.ShortName() end, '')
    if zone == 'necropolis' then
        local zoneKey = currentZoneKey()
        if not state.necropolisDoors or state.necropolisDoorZone ~= zoneKey then
            state.necropolisDoorZone, state.necropolisDoors = zoneKey, {}
            -- MQ2 Switch indexes numbers by the client's one-byte door ID.
            for id = 0, 255 do
                local label = safeCall(function() return mq.TLO.Switch(id).Name() end, '')
                if tostring(label):upper():match('^DNDOOR%d') then
                    state.necropolisDoors[#state.necropolisDoors + 1] = id
                end
            end
        end
        for _, id in ipairs(state.necropolisDoors) do consider(id, 50) end
    end
    local nearest = tonumber(safeCall(function() return mq.TLO.Switch('nearest').ID() end, nil))
    if nearest then
        for _, id in ipairs({nearest, nearest - 1, nearest + 1}) do
            local label = safeCall(function() return mq.TLO.Switch(id).Name() end, '')
            if tostring(label):upper() == 'CRATEG' then consider(id, 25) end
        end
    end
    if not closest then return end
    stuck.triedAt[closest] = now + 10000
    mq.cmd('/doortarget id ' .. closest)
    mq.cmd('/click left door')
    -- Give it time to swing; clicking again would close it.
    state.grateCheckAt = now + 2500
end

function rememberLockedDoorBlock()
    local zoneKey = currentZoneKey()
    if not zoneKey then return end
    local x, y, z = getMePosition()
    local doorId = safeCall(function()
        local door = mq.TLO.Switch('nearest')
        if door.Open() == false and (tonumber(door.Distance3D()) or math.huge) <= 20 then
            return tonumber(door.ID())
        end
    end, nil)
    state.lockedDoorBlock = {x=x, y=y, z=z, zoneKey=zoneKey, untilMs=mq.gettime() + 30000, doorId=doorId}
end

function lockedDoorBlockActive()
    local block = state.lockedDoorBlock
    if not block then return false end
    local x, y, z = getMePosition()
    if mq.gettime() >= block.untilMs or currentZoneKey() ~= block.zoneKey
        or distance3d(x, y, z, block.x, block.y, block.z) > 25
        or (block.doorId and safeCall(function() return mq.TLO.Switch(block.doorId).Open() end, false) == true) then
        state.lockedDoorBlock = nil
        return false
    end
    return true
end

mq.event('DroidLockedDoor', "It's locked and you're not holding the key.#*#", function()
    if state.navInProgress then state.navLockedDoor = true end
end)

function navigationPaused()
    return safeCall(function() return mq.TLO.Navigation.Paused() end, false) == true
end

function navigationStallDetected(route, now)
    local stallTimeout = tonumber(route.stallTimeoutMs) or 0
    local x, y, z = getMePosition()
    if not route.progressX
        or distance3d(route.progressX, route.progressY, route.progressZ, x, y, z) >= 1 then
        route.progressX, route.progressY, route.progressZ = x, y, z
        route.lastProgressAt = now
        return false
    end
    return stallTimeout > 0 and now - route.lastProgressAt >= stallTimeout
end

function pollNavigation(route)
    if route.cancelRequested then return false, 'Navigation cancelled from Positioning.' end
    if not state.running or mq.TLO.Me.Zoning() or isDroidBotFeigning() or currentZoneKey() ~= route.zoneKey
        or selectedMovementMode() ~= route.mode then
        return false, 'Navigation cancelled: mode or zone changed.'
    end
    if route.keepGoing then
        local allowed, reason = route.keepGoing()
        if not allowed then return false, reason or 'Navigation cancelled.' end
    end

    local arrived, valid = route.arrival()
    if arrived then return true end
    if not valid then return false, 'Destination disappeared.' end

    mq.doevents('DroidLockedDoor')
    if state.navLockedDoor then
        rememberLockedDoorBlock()
        return false, 'MQ2Nav stopped at a locked door.'
    end
    local now = mq.gettime()
    if navigationPaused() then
        route.pausedAt = route.pausedAt or now
        return nil
    end
    if route.pausedAt then
        local pauseMs = now - route.pausedAt
        route.startedAt = route.startedAt + pauseMs
        if route.restartedAt then route.restartedAt = route.restartedAt + pauseMs end
        if route.lastProgressAt then route.lastProgressAt = route.lastProgressAt + pauseMs end
        route.pausedAt = nil
    end
    local active = navigationActive()
    -- Chase restarts do not erase time spent standing still.
    if (active or route.progressX ~= nil) and navigationStallDetected(route, now) then
        if safeCall(function()
            local door = mq.TLO.Switch('nearest')
            return mq.TLO.Zone.ShortName() == 'befallen' and door.Open() == false
                and (tonumber(door.Distance3D()) or math.huge) <= 20
        end, false) then rememberLockedDoorBlock() end
        return false, string.format('MQ2Nav stalled: no movement for %.1fs.', route.stallTimeoutMs / 1000)
    end
    if now - (route.lastProgressAt or route.startedAt) >= route.timeoutMs then
        return false, 'MQ2Nav timed out without movement.'
    end
    if active then
        route.started = true
    elseif route.started and route.retryCommand then
        if now - (route.restartedAt or route.startedAt) < 350 then return nil end
        route.started = false
        route.restartedAt = now
        mq.cmd(route.retryCommand)
    elseif route.started then
        return false, 'MQ2Nav stopped before reaching the destination.'
    elseif now - (route.restartedAt or route.startedAt) >= 750 then
        if route.retryCommand and not route.restartedAt then
            route.restartedAt = now
            mq.cmd(route.retryCommand)
            return nil
        end
        return false, 'MQ2Nav could not start. Check the zone mesh and MQ2Nav log.'
    end
    return nil
end

function finishNavigation(route, arrived, reason)
    stopNavigation()
    state.navInProgress = false
    state.pendingNavRoute = nil
    state.lastNavResult = reason or 'Arrived.'
    if route.onResult then route.onResult(arrived, reason, arrived) end
    return arrived, reason, arrived
end

function runNavigation(cmd, arrival, timeoutMs, keepGoing, onResult, chase)
    local function result(arrived, reason)
        if onResult then onResult(arrived, reason, false) end
        return arrived, reason, false
    end

    if type(cmd) == 'string' and cmd:lower():find('/warp', 1, true) then
        return result(false, 'Blocked forbidden Rwarp command; this build only permits MQ2Nav.')
    end
    if state.navInProgress then return result(false, 'Another DroidBot route is active.') end
    if cmd == '' then return result(false, 'Navigation command is empty.') end
    local arrived, valid = arrival()
    if not valid then return result(false, 'Destination is unavailable.') end
    if arrived then return result(true) end

    local reason = navReadinessError()
    if reason then return result(false, reason) end
    if keepGoing then
        local allowed, reason = keepGoing()
        if not allowed then return result(false, reason or 'Navigation cancelled.') end
    end

    local route = {
        arrival = arrival,
        keepGoing = keepGoing,
        retryCommand = chase and cmd or nil,
        onResult = onResult,
        zoneKey = currentZoneKey(),
        mode = selectedMovementMode(),
        startedAt = mq.gettime(),
        timeoutMs = math.max(1000, tonumber(timeoutMs or config.navTimeoutMs) or 12000),
        stallTimeoutMs = math.max(0, tonumber(config.navStallTimeoutMs) or 4000),
    }
    releaseHuntStick()
    state.huntMQ2MeleeTargetId = nil
    if config.huntEnabled then syncMQ2MeleeForHunt() end
    if not state.running or mq.TLO.Me.Zoning() or isDroidBotFeigning() then
        return result(false, 'Navigation cancelled: client unavailable.')
    end
    route.startedAt = mq.gettime()
    mq.doevents('DroidLockedDoor')
    state.navLockedDoor = false
    state.navInProgress = true
    state.lastNavCommand = cmd
    mq.cmd(cmd)
    if onResult then
        state.pendingNavRoute = route
        return nil
    end

    while true do
        openStuckGrate()
        arrived, reason = pollNavigation(route)
        if arrived ~= nil then return finishNavigation(route, arrived, reason) end
        mq.delay(100)
    end
end

function navToTargetId(targetId, stopDist, timeoutMs, keepGoing, onResult, chase)
    targetId = tonumber(targetId or 0) or 0
    if targetId <= 0 then return false, 'Invalid destination spawn.' end

    stopDist = math.max(1, tonumber(stopDist or config.navStopDistance) or 12)
    local query = string.format('id %d', targetId)
    -- Let Lua finish the approach using live 3D distance, before MQ2Nav's own stop range.
    local cmd = expandMovementTemplate(config.navTargetCmdTemplate, {
        id = targetId,
        distance = formatMovementValue(chase and math.max(1, stopDist * 0.5) or stopDist),
    })
    return runNavigation(cmd, function()
        local spawn = mq.TLO.Spawn(query)
        if tonumber(spawn.ID()) ~= targetId or spawn.Type() == 'Corpse' then return false, false end
        local distance = tonumber(spawn.Distance3D() or spawn.Distance())
        local inRange = distance ~= nil and distance <= stopDist + 0.5
        return inRange and safeCall(function() return spawn.LineOfSight() end, nil) ~= false, true
    end, timeoutMs, keepGoing, onResult, chase)
end

function navToXYZ(x, y, z, stopDist, timeoutMs, keepGoing, onResult)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not x or not y or not z then return false, 'Invalid destination coordinates.' end
    stopDist = math.max(1, tonumber(stopDist or config.navStopDistance) or 12)

    local cmd = expandMovementTemplate(config.navLocCmdTemplate, {
        x = formatMovementValue(x),
        y = formatMovementValue(y),
        z = formatMovementValue(z),
        distance = formatMovementValue(stopDist),
    })
    return runNavigation(cmd, function()
        local mx, my, mz = getMePosition()
        return distance3d(mx, my, mz, x, y, z) <= stopDist + 0.5, true
    end, timeoutMs, keepGoing, onResult)
end

function moveToTargetByMode(targetId, targetName, opts)
    opts = opts or {}
    targetId = tonumber(targetId or 0) or 0
    if targetId <= 0 then return false end

    state.huntStatus = opts.status or string.format('Navigating to %s...', targetName or 'target')
    return navToTargetId(targetId, opts.distance, opts.timeoutMs, opts.keepGoing)
end

function moveToXYZByMode(x, y, z, opts)
    opts = opts or {}
    x, y, z = tonumber(x or 0) or 0, tonumber(y or 0) or 0, tonumber(z or 0) or 0

    return navToXYZ(x, y, z, opts.distance or config.navStopDistance, opts.timeoutMs, opts.keepGoing)
end

function movementRelayTemplate()
    config.huntDexWarpUseMovementMode = true
    return '/dex {name} /nav locxyz {x} {y} {z} log=off distance=' .. formatMovementValue(config.navStopDistance)
end

function drawMovementModeCombo(label)
    config.movementMode, config.huntMovementMode = 'nav', 'nav'
    ImGui.Text('MQ2Nav (/nav) — Rwarp is disabled.')
end

local function markHuntSpellFailed(spellName, reason)
    if not hasSpell(spellName) then return end
    state.huntSpellFailCooldowns[spellName] = mq.gettime() + 5000
    if reason and reason ~= '' then
        state.huntStatus = reason
    end
end

local function huntSpellFailureCooldownReady(spellName)
    if not hasSpell(spellName) then return false end
    local untilTime = tonumber(state.huntSpellFailCooldowns[spellName] or 0) or 0
    if untilTime <= 0 then return true end
    if mq.gettime() >= untilTime then
        state.huntSpellFailCooldowns[spellName] = nil
        return true
    end
    return false
end


function huntMeleeNavDistance(target, configuredDistance)
    local reach = tonumber(target.maxRange)
    if not reach or reach <= 0 then reach = configuredDistance end
    return math.max(1, math.min(configuredDistance, reach * 0.65))
end

function maintainHuntMQ2Melee(target)
    local targetId = nil
    if huntMQ2MeleeHandoffEnabled() and config.huntEnabled and not state.navInProgress and not isCasting()
        and target and target.hp > 0 and tonumber(mq.TLO.Target.ID()) == target.id then
        local reach = target.maxRange and target.maxRange > 0 and target.maxRange or config.huntDesiredDistance
        if state.huntMQ2MeleeTargetId == target.id then reach = reach + 3 end
        if target.distance <= reach and safeCall(function() return mq.TLO.Target.LineOfSight() end, nil) ~= false then
            targetId = target.id
        end
    end
    state.huntMQ2MeleeTargetId = targetId
    if targetId then
        releaseHuntStick()
    end
    syncMQ2MeleeForHunt()
    return targetId ~= nil
end

function maintainHuntStick(target)
    if not config.huntEnabled or not config.huntMelee or not config.huntPositionEnabled
        or config.huntNavMeleeStick == false or selectedMovementMode() ~= 'nav'
        or state.navInProgress or (not config.ratQuestCastWhileMoving and isCasting()) or not target or target.hp <= 0
        or tonumber(mq.TLO.Target.ID()) ~= target.id then
        releaseHuntStick()
        return false
    end

    local reach = target.maxRange and target.maxRange > 0 and target.maxRange or config.huntDesiredDistance
    local sameTarget = state.huntStickTargetId == target.id
    if config.ratQuestCastWhileMoving and isCasting() then return sameTarget end
    local limit = sameTarget and (reach + 8) or reach
    if target.distance > limit or safeCall(function() return mq.TLO.Target.LineOfSight() end, nil) == false then
        releaseHuntStick()
        return false
    end

    if safeCall(function() return mq.TLO.Stick.Active() end, false) == true then
        local activeId = tonumber(safeCall(function() return mq.TLO.Stick.StickTarget() end, nil))
        if activeId == target.id or (sameTarget and (not activeId or activeId == 0)) then return true end
        releaseHuntStick()
        return false
    end

    state.huntStickTargetId = nil
    if target.distance > reach then return false end
    local now = mq.gettime()
    if state.lastHuntStickAttemptId == target.id and now - (state.lastHuntStickAttemptAt or 0) < 1000 then
        return false
    end
    if safeCall(function() return mq.TLO.Plugin('MQ2MoveUtils').IsLoaded() end, false) ~= true then return false end

    local distance = huntMeleeNavDistance(target, config.huntDesiredDistance)
    mq.cmdf('/stick %.2f id %d breakontarget', distance, target.id)
    state.huntStickTargetId = target.id
    state.lastHuntStickAttemptId = target.id
    state.lastHuntStickAttemptAt = now
    return true
end

local function positionForHuntTarget(targetId, force)
    if not config.huntEnabled then return false end
    if not config.huntPositionEnabled then return false end
    if isCasting() then return false end

    targetId = tonumber(targetId or 0) or 0
    if targetId <= 0 then return false end
    if state.huntDefenderId == targetId and state.defenseNavRetryId == targetId
        and mq.gettime() < (state.defenseNavRetryAt or 0) then return false end
    if not targetMobById(targetId) then return false end

    local target = getCurrentHuntTarget()
    if not target or target.hp <= 0 then return false end

    local distance = tonumber(target.distance or 0) or 0
    local tooClose = tonumber(config.huntTooCloseDistance or 4) or 4
    local tooFar = tonumber(config.huntTooFarDistance or 25) or 25
    local desired = tonumber(config.huntDesiredDistance or 12) or 12
    if desired < 1 then desired = 1 end

    -- If the server reports the target's actual melee reach, never treat a
    -- distance beyond that reach as "in range" -- otherwise the character can
    -- stand just outside swing range doing nothing. Leave a small buffer.
    local maxRange = tonumber(target.maxRange)
    if maxRange and maxRange > 0 then
        local reach = maxRange - 1
        if reach < tooClose then reach = tooClose end
        if reach < tooFar then tooFar = reach end
        if desired > tooFar then desired = math.max(tooClose, tooFar - 1) end
    end

    local method = tostring(config.huntPositionMethod or 'stick'):lower()
    local useNav = method == 'nav' or selectedMovementMode() == 'nav'
    if useNav then
        desired = huntMeleeNavDistance(target, desired)
        tooFar = math.min(tooFar, desired + 2)
    end
    local blocked = useNav and distance <= tooFar
        and safeCall(function() return mq.TLO.Target.LineOfSight() end, nil) == false
    if not force and distance >= tooClose and distance <= tooFar and not blocked then
        return false
    end

    local now = mq.gettime()
    local pulseMs = useNav and 250 or (tonumber(config.huntPositionPulseMs or 1500) or 1500)
    if not force and state.lastHuntPositionPulse and (now - state.lastHuntPositionPulse) < pulseMs then
        return false
    end
    state.lastHuntPositionPulse = now

    ensureStandingForHunt()
    mq.cmd('/face fast')
    mq.delay(100)

    local tooFarNow = distance > tooFar or blocked
    if tooFarNow and config.huntCloseWhenTooFar == false then return false end
    if useNav then
        if tooFarNow then
            state.huntStatus = string.format('Closing on %s.', target.name)
            navToTargetId(targetId, desired, nil, function()
                return huntTargetNavigationAllowed(targetId, true)
            end, function(arrived, reason)
                if not config.huntEnabled or arrived or huntNavigationWasCancelled(reason) then return end
                if huntAggroIds()[targetId] then
                    state.defenseNavRetryId = targetId
                    state.defenseNavRetryAt = mq.gettime() + 2000
                    state.huntStatus = reason or 'Unable to close on attacker.'
                    if reason and reason:find('MQ2Nav could not start', 1, true) and beginHuntOffMeshUnstick then
                        beginHuntOffMeshUnstick(target)
                    end
                    return
                end
                temporarilyIgnoreMob(targetId, reason)
                if tonumber(mq.TLO.Target.ID()) == targetId then
                    mq.cmd('/attack off')
                    mq.cmd('/target clear')
                end
                state.huntLastTargetId = 0
                resetHuntCombatMonitor()
            end, true)
            return false
        elseif distance < tooClose then
            mq.cmd('/keypress back hold')
            mq.delay(tonumber(config.huntBackstepMs or 350) or 350)
            mq.cmd('/keypress back')
        else
            return false
        end
    elseif method == 'backstep' and not tooFarNow then
        -- Backstep can only move us away, so it only applies when too close.
        mq.cmd('/keypress back hold')
        mq.delay(tonumber(config.huntBackstepMs or 350) or 350)
        mq.cmd('/keypress back')
    else
        -- Uses MQ2MoveUtils /stick without enabling MQ2Melee. When the mob is
        -- beyond melee range we close in with a plain /stick (moves toward the
        -- target); when too close we use the moveback form to back off. Stick is
        -- turned off afterward so scripted heals/damage entries are not interrupted.
        local template
        if tooFarNow and config.huntCloseWhenTooFar ~= false then
            template = tostring(config.huntCloseStickCmd or '/stick {distance}')
        else
            template = tostring(config.huntPositionStickCmd or '/stick {distance} moveback')
        end
        local cmd = template:gsub('{distance}', tostring(math.floor(desired + 0.5)))
        if cmd == '' then
            cmd = string.format('/stick %d', math.floor(desired + 0.5))
        end
        mq.cmd(cmd)
        mq.delay(tonumber(config.huntPositionSettleMs or 650) or 650)
        if hasSpell(config.mq2MeleeStickOffCmd) then mq.cmd(config.mq2MeleeStickOffCmd) else mq.cmd('/stick off') end
    end

    mq.cmd('/face fast')
    bumpMetric('positioningCommands')
    state.huntStatus = string.format('Positioned at melee range for %s', target.name or 'target')
    return true
end

function huntMeleeTargetReady(target, expectedId)
    if not target or target.id ~= expectedId or target.hp <= 0 then return false end
    local reach = target.maxRange and target.maxRange > 0 and target.maxRange or config.huntDesiredDistance
    return target.distance <= reach and safeCall(function() return mq.TLO.Target.LineOfSight() end, nil) ~= false
end

function huntMeleeNeedsFacing(faceIfUnknown)
    local heading = tonumber(safeCall(function() return mq.TLO.Me.Heading.DegreesCCW() end, nil))
    local bearing = tonumber(safeCall(function() return mq.TLO.Target.HeadingTo.DegreesCCW() end, nil))
    if not heading or not bearing then return faceIfUnknown == true end
    local difference = math.abs(heading - bearing) % 360
    return math.min(difference, 360 - difference) > 30
end

function huntActionTargetMatches(targetId)
    return type(targetId) == 'number' and targetId > 0 and tonumber(mq.TLO.Target.ID()) == targetId
end

ensureHuntMeleeOnTarget = function(targetId)
    if not state.running or not config.huntEnabled or not config.huntMelee
        or not hasSpell(config.huntMeleeCmd) or isCasting() or state.navInProgress then return end
    syncMQ2MeleeForHunt()

    targetId = tonumber(targetId) or 0
    if state.huntDefenderId and state.huntDefenderId ~= targetId and not huntAggroIds()[targetId] then return end
    if not huntActionTargetMatches(targetId) or not huntPullsAllowTarget(targetId) or not huntSelectedFightReady(targetId) then return end

    local target = getCurrentHuntTarget()
    if not target or target.id ~= targetId or target.hp <= 0 then
        releaseHuntStick()
        if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
        return
    end

    local engaged = mq.TLO.Me.Combat() == true
    if target.runner then
        if config.huntChaseRunners and config.huntPositionEnabled
            and safeCall(function() return mq.TLO.Plugin('MQ2MoveUtils').IsLoaded() end, false) == true then
            -- Chase the fleeing mob with /stick so the character stays glued to
            -- it instead of standing still while MQ2Nav plans a path. Camp-pull
            -- fights stay put — we do not want to chase a runner out of camp.
            if state.huntCampFightId == targetId then
                releaseHuntStick()
                maintainHuntMQ2Melee(nil)
                if not huntMeleeTargetReady(target, targetId) then return end
            else
                maintainHuntMQ2Melee(nil)
                local distance = huntMeleeNavDistance(target, config.huntDesiredDistance)
                if state.huntStickTargetId ~= targetId
                    or safeCall(function() return mq.TLO.Stick.Active() end, false) ~= true then
                    releaseHuntStick()
                    mq.cmdf('/stick %.2f id %d', distance, targetId)
                    state.huntStickTargetId = targetId
                    state.lastHuntStickAttemptId = targetId
                    state.lastHuntStickAttemptAt = mq.gettime()
                end
                if huntMeleeNeedsFacing() then mq.cmd('/face fast') end
                if not huntMeleeTargetReady(target, targetId) then return end
            end
        else
            -- Original behaviour: release stick and hold position.
            releaseHuntStick()
            maintainHuntMQ2Melee(nil)
            if not huntMeleeTargetReady(target, targetId) then return end
        end
    elseif engaged and (maintainHuntMQ2Melee(target) or maintainHuntStick(target)) then
        -- /stick does not always keep us facing the mob.
        if huntMeleeNeedsFacing() then mq.cmd('/face fast') end
        return
    end
    if not huntMeleeTargetReady(target, targetId) then
        -- Line of sight can read false in tight spots. If this mob is attacking
        -- us from within reach, face it and swing while we reposition.
        local reach = target.maxRange and target.maxRange > 0 and target.maxRange or config.huntDesiredDistance
        if target.distance <= reach and huntAggroIds()[targetId] and not isDroidBotFeigning() then
            ensureStandingForHunt()
            if huntMeleeNeedsFacing() then mq.cmd('/face fast') end
            if not mq.TLO.Me.Combat() then
                mq.cmd(config.huntMeleeCmd)
                bumpMetric('meleeCommands')
            end
        end
        if state.huntCampFightId == targetId then return end
        positionForHuntTarget(targetId, false)
        if not state.running or not config.huntEnabled or state.navInProgress or mq.TLO.Me.Zoning() then return end
        target = getCurrentHuntTarget()
        if not huntMeleeTargetReady(target, targetId) then return end
    end

    ensureStandingForHunt()
    if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning()
        or isDroidBotFeigning() or not huntMeleeTargetReady(getCurrentHuntTarget(), targetId) then return end
    engaged = mq.TLO.Me.Combat() == true
    if not engaged or huntMeleeNeedsFacing() then mq.cmd('/face fast') end
    if not engaged then
        mq.cmd(config.huntMeleeCmd)
        bumpMetric('meleeCommands')
    end
    if not target.runner and not maintainHuntMQ2Melee(target) then maintainHuntStick(target) end
end

-- ============================================================
-- COMBAT SAFETY NET
-- ============================================================
function huntIsAttackingMe(targetId)
    if state.combatNetTargetId == targetId and mq.gettime() < (state.combatNetUntil or 0) then return true end
    return huntAggroIds()[targetId] == true
end

-- Remembers who is hitting us, from chat. This works even when XTarget is empty.
function noteDroidBotHit(line)
    line = tostring(line or '')
    local name = line:match('^(.-) tries to .- YOU, but') or line:match('^(.-) %a+ on YOU for ')
        or line:match('^(.-) %a+ YOU for ')
    if not name then return end
    state.combatHits = state.combatHits or {}
    state.combatHits[name:lower()] = mq.gettime()
end

local function combatNetCandidate(id, spawn, now, onXTarget)
    if not id or id <= 0 or huntAddIsControlled(id) then return nil end
    if safeCall(function() return spawn.Type() end, '') ~= 'NPC' then return nil end
    local name = tostring(safeCall(function() return spawn.CleanName() end, '') or '')
    local hitAt = state.combatHits and state.combatHits[name:lower()]
    if not onXTarget and not (hitAt and now - hitAt < 4000) then return nil end
    local distance = tonumber(safeCall(function() return spawn.Distance3D() end, nil))
    local reach = tonumber(safeCall(function() return spawn.MaxRangeTo() end, nil))
    if not reach or reach <= 0 then reach = tonumber(config.huntDesiredDistance) or 12 end
    if not distance or distance > reach + 3 or not huntCanDefendAgainst(name) then return nil end
    return {id = id, name = name, distance = distance}
end

local function findCombatNetAttacker(now)
    local aggro = huntAggroIds()
    local current = tonumber(mq.TLO.Target.ID()) or 0
    if current > 0 then
        local found = combatNetCandidate(current, mq.TLO.Target, now, aggro[current])
        if found then return found end
    end
    local best
    local function consider(found)
        if found and (not best or found.distance < best.distance) then best = found end
    end
    for id in pairs(aggro) do
        consider(combatNetCandidate(id, mq.TLO.Spawn(string.format('id %d', id)), now, true))
    end
    if not best and mq.TLO.NearestSpawn then
        for index = 1, 8 do
            local spawn = mq.TLO.NearestSpawn(string.format('%d,npc radius 60', index))
            local id = tonumber(safeCall(function() return spawn.ID() end, nil))
            if not id or id <= 0 then break end
            consider(combatNetCandidate(id, spawn, now, false))
        end
    end
    return best
end

-- Kept separate from the session log so it is written even when that is off.
function droidBotCombatLog(text)
    pcall(function()
        local path = droidBotSessionLogPath():gsub('_session%.log$', '_combat.log')
        local handle = io.open(path, 'a')
        if not handle then return end
        handle:write(os.date('%Y-%m-%d %H:%M:%S'), ' v', tostring(APP_VERSION), ' ', text, '\n')
        local size = handle:seek('end')
        handle:close()
        if size and size > 500000 then
            os.remove(path .. '.old')
            os.rename(path, path .. '.old')
        end
    end)
end

-- Last line of defence, independent of the Hunt queue, heals and navigation: if
-- a mob is attacking within reach and we are not swinging at it for 1.5 seconds,
-- target it, face it and attack. Each rescue is logged with what was in the way.
function pulseCombatSafetyNet(now)
    local previous = state.combatNetPulseAt
    state.combatNetPulseAt = now
    if now - (state.combatNetCheckAt or -1000) < 250 then return end
    local stalled = previous and now - previous or 0
    state.combatNetCheckAt = now
    if not state.running or not config.huntEnabled or not config.huntMelee or config.droidAssistEnabled
        or state.huntCampReturning or state.bagVendorBusy or state.huntFeignRecovery or isDroidBotFeigning()
        or mq.TLO.Me.Zoning() or (tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, 0)) or 0) <= 0
        or (not config.ratQuestCastWhileMoving and isCasting()) then
        state.combatNetSince = nil
        return
    end
    local attacker = findCombatNetAttacker(now)
    if not attacker then
        state.combatNetSince = nil
        return
    end
    if stalled > 3000 then droidBotCombatLog(string.format('main loop paused %d ms during combat', stalled)) end
    local current = tonumber(mq.TLO.Target.ID()) or 0
    local swinging = mq.TLO.Me.Combat() == true
    if swinging and current == attacker.id and not huntMeleeNeedsFacing() then
        state.combatNetSince = nil
        return
    end
    state.combatNetSince = state.combatNetSince or now
    if now - state.combatNetSince < 1500 or now - (state.combatNetActedAt or -1000) < 1000 then return end
    -- Do not pull the target away from a spell that is being cast.
    if current ~= attacker.id and isCasting() then return end
    state.combatNetActedAt = now
    droidBotCombatLog(string.format(
        'rescue: %s id %d dist %.0f | target %d attack %s | defender %s engaged %s | heal queued %s nav %s casting %s | status %s',
        attacker.name, attacker.id, attacker.distance, current, tostring(swinging),
        tostring(state.huntDefenderId), tostring(state.huntLastTargetId), tostring(healIsPending()),
        tostring(state.pendingNavRoute ~= nil or navigationActive()), tostring(isCasting()), tostring(state.huntStatus)))
    state.combatNetTargetId, state.combatNetUntil = attacker.id, now + 5000
    if state.pendingNavRoute then
        finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: under attack.')
    end
    if current ~= attacker.id then mq.cmdf('/target id %d', attacker.id) end
    ensureStandingForHunt()
    mq.cmd('/face fast')
    if not swinging then mq.cmd('/attack on') end
end

local checkMe, checkPet, checkSelfHealItems

function maintainHealAutoAttack(allowRetarget, restoredFromSelf)
    if not state.running or config.droidAssistEnabled or config.huntMelee == false or castClientUnavailable() then return end
    local navigating = state.navInProgress or state.pendingNavRoute or (navigationActive and navigationActive())
    local echoBusy = (state.mythicRepeat and (state.mythicRepeat.phase == 'echo' or state.mythicRepeat.phase == 'enter'))
        or (state.mythicLaunch and (state.mythicLaunch.phase == 'echo' or state.mythicLaunch.phase == 'start'))
    if echoBusy then return end
    local autoMode = config.huntEnabled == true
        or state.mythicCrawlQueue ~= nil or state.mythicSiegeQueue ~= nil
        or state.mythicOvernight ~= nil or state.mythicSiegeReturn ~= nil
        or (DROID_RATQUEST_RETURN ~= nil and DROID_RATQUEST_RETURN.trip ~= nil)
        or state.keepAttackDuringHeal == true
    if not autoMode then return end
    local target = mq.TLO.Target
    local id = tonumber(target.ID()) or 0
    local aggro = huntAggroIds()
    local meId = tonumber(mq.TLO.Me.ID()) or 0
    if id > 0 and target.Type() == 'NPC' and not huntAddIsControlled(id) and huntNpcHealth(target)
        and huntCanDefendAgainst(target.CleanName() or (target.Name and target.Name())) then
        local victim = tonumber(safeCall(function() return target.TargetOfTarget and target.TargetOfTarget.ID() end, nil)) or 0
        local closeEnough = config.huntEnabled == true and not navigating
        if not closeEnough then
            local dist = tonumber(safeCall(function() return target.Distance3D and target.Distance3D() end, nil))
            closeEnough = (dist == nil and not navigating) or (dist ~= nil and dist <= 35)
        end
        if closeEnough and (aggro[id] or (meId > 0 and victim == meId)) then
            if (not isCasting() or config.ratQuestCastWhileMoving)
                and (mq.TLO.Me.Combat() ~= true or huntMeleeNeedsFacing(true))
                and (restoredFromSelf or cooldownElapsed('heal_defense_face', 0.25)) then
                mq.cmd('/face fast')
            end
            if mq.TLO.Me.Combat() ~= true and (restoredFromSelf or cooldownElapsed('heal_defense_attack', 0.25)) then
                mq.cmd('/attack on')
            end
            if not isCasting() and config.petFeaturesEnabled
                and (config.huntEnabled and config.huntPetAttack or config.autoPetAssist)
                and petInCombat and not petInCombat() and cooldownElapsed('heal_defense_pet', 2) then
                mq.cmd(config.petAttackCmd or '/pet attack')
            end
            if not navigating and not isCasting() and config.huntEnabled
                and getCurrentHuntTarget and positionForHuntTarget and maintainHuntStick then
                local cur = getCurrentHuntTarget()
                if cur and cur.id == id then
                    if not huntMeleeTargetReady(cur, id) and state.huntCampFightId ~= id then
                        positionForHuntTarget(id, false)
                    elseif not cur.runner and not (maintainHuntMQ2Melee and maintainHuntMQ2Melee(cur)) then
                        maintainHuntStick(cur)
                    end
                end
            end
            return true
        end
    end
    if allowRetarget and not isCasting() and (next(aggro)
        or tostring(safeCall(function() return mq.TLO.Me.CombatState and mq.TLO.Me.CombatState() end, '') or ''):upper() == 'COMBAT') then
        local attacker = findHuntAttacker(id)
        if attacker and attacker ~= id then
            if (navigating or not config.huntEnabled) and mq.TLO.Spawn then
                local sp = mq.TLO.Spawn(string.format('id %d', attacker))
                local dist = tonumber(safeCall(function() return sp and sp.Distance3D and sp.Distance3D() end, nil))
                if (navigating and not dist) or (dist and dist > 35) then return end
            end
            if selectActionTarget(attacker, 200) then return maintainHealAutoAttack(false, true) end
        end
    end
end

local function pulseHuntMelee(reason)
    if not config.huntEnabled or state.pendingNavRoute or state.bagVendorBusy or navigationActive()
        or not config.huntMelee or not hasSpell(config.huntMeleeCmd) then
        releaseHuntStick()
        return
    end

    local targetId = tonumber(mq.TLO.Target.ID()) or 0
    if isCasting() then
        if not config.ratQuestCastWhileMoving then
            releaseHuntStick()
        elseif state.huntStickTargetId and state.huntStickTargetId ~= targetId then
            local stickSpawn = safeCall(function() return mq.TLO.Spawn(string.format('id %d', state.huntStickTargetId)) end, nil)
            if not stickSpawn or safeCall(function() return stickSpawn.Type() end, '') ~= 'NPC'
                or not huntNpcHealth(stickSpawn) then
                releaseHuntStick()
            end
        end
        return
    end
    if targetId <= 0 then
        state.lastHuntMeleePulseTargetId = nil
        releaseHuntStick()
        return
    end
    local now = mq.gettime()
    local pulseMs = selectedMovementMode() == 'nav' and 250 or (tonumber(config.huntMeleePulseMs) or 750)
    if state.lastHuntMeleePulseTargetId == targetId
        and now - (state.lastHuntMeleePulse or 0) < math.max(250, pulseMs) then return end
    state.lastHuntMeleePulse = now
    state.lastHuntMeleePulseTargetId = targetId

    local target = getCurrentHuntTarget()
    if not target or target.id ~= targetId then
        releaseHuntStick()
        return
    end

    ensureHuntMeleeOnTarget(target.id)
    if not healIsPending() and huntSelectedFightReady(target.id) then tryHuntMeleeSkill(target.id) end
    if mq.TLO.Me.Combat() and not state.navInProgress and reason and reason ~= '' then
        state.huntStatus = string.format('%s: melee on %s (%d%%)', reason, target.name or 'target', target.hp or 0)
    end
end

function preemptiveHealScan()
    local now = mq.gettime()
    if state.lastEmergencyHealScan and (now - state.lastEmergencyHealScan) < 250 then return end
    state.lastEmergencyHealScan = now

    -- Queue health-critical casts before hunting actions are processed.
    -- Normal cooldownElapsed still prevents spam, but the queue priority puts
    -- the heal ahead of damage/engage actions once it is queued.
    local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
    checkSelfHealItems(hp)
    checkMe(hp)
    if config.petFeaturesEnabled then
        for i, name in ipairs(config.petNames) do
            if hasSpell(name) then checkPet(name, i, true) end
        end
    end
end


function healIsPending()
    local queue, head, tail = normalizeActionQueueBounds()
    for i = head, tail do
        local action = queue[i]
        if isHealAction(action) then
            return true
        end
    end
    return false
end

function huntActionIsPending(kind)
    local queue, head, tail = normalizeActionQueueBounds()
    for i = head, tail do
        if queue[i] and queue[i].type == kind then return true end
    end
    return false
end

function huntNavigationCanContinue()
    if not config.huntEnabled then return false, 'Navigation cancelled: Hunt stopped.' end
    preemptiveHealScan()
    if not config.ratQuestCastWhileMoving and healIsPending() then return false, 'Navigation cancelled: heal queued.' end
    return true
end

function huntTargetNavigationAllowed(targetId, stopForRunner)
    if tonumber(mq.TLO.Target.ID()) ~= targetId then return false, 'Navigation cancelled: target changed.' end
    if not config.ratQuestCastWhileMoving and isCasting() then return false, 'Navigation cancelled: casting.' end
    local name = mq.TLO.Target.CleanName() or mq.TLO.Target.Name()
    local defending = state.huntDefenderId == targetId
    if (defending and not huntCanDefendAgainst(name)) or (not defending and mobIsBlacklisted(name)) then
        return false, 'Navigation cancelled: target was ignored.'
    end
    if state.huntDefenderId ~= targetId and config.huntSkipPets and huntSpawnHasMaster(mq.TLO.Target) then
        return false, 'Navigation cancelled: target has a master.'
    end
    if stopForRunner and not config.huntChaseRunners
        and huntTargetIsRunning(targetId, huntNpcHealth(mq.TLO.Target) or 0) then
        return false, 'Navigation cancelled: target is fleeing.'
    end
    return huntNavigationCanContinue()
end

function huntNavigationWasCancelled(reason)
    return type(reason) == 'string' and reason:find('Navigation cancelled', 1, true) == 1
end

local function summonMissingPetsForHunt()
    if not config.petFeaturesEnabled then return end
    if not config.huntSummonPetsBeforeAttack or not petMaintenanceAllowed() then return end

    for i = 1, 3 do
        local petName = config.petNames[i]
        if hasSpell(petName) and not (state.pendingPetSummons and state.pendingPetSummons[petName])
            and petMissingLongEnough(petName, getPetInfo(petName, i)) then
            local summon = config.petSummonSpells[i]
            if hasSpell(summon) and manaSpellReady(summon)
                and cooldownReady('summon_' .. petName, config.summonCooldownSec) then
                mq.cmdf('/echo \ay[Droid Bot]\ax Hunting: pet \ay%s\ax missing, summoning with \ay%s\ax...', petName, summon)
                castSummon(petName, summon, true)
            end
        end
    end
end

local function maybeRecallPetsAfterHuntMove(targetId)
    if not config.petFeaturesEnabled then return end
    if not config.huntRecallPetsAfterMove or not petMaintenanceAllowed() then return end

    local threshold = tonumber(config.huntRecallMoveDistance or config.petRecallDistance or 50) or 50
    if threshold <= 0 then return end

    -- Compare where the hunter actually ended up after movement. This is more
    -- reliable on emu servers than comparing target spawn coordinates because
    -- movement can settle you at a preferred melee location.
    local x, y, z = getMePosition()

    if state.huntLastEngageX and state.huntLastEngageY and state.huntLastEngageZ then
        local moved = distance3d(x, y, z, state.huntLastEngageX, state.huntLastEngageY, state.huntLastEngageZ)
        if moved >= threshold then
            if summonCompanionReady() and cooldownElapsed('summoncompanion', config.summonCompanionCooldownSec) then
                state.huntStatus = string.format('Moved %.1f since last mob; recalling pets...', moved)
                mq.cmdf('/echo \ay[Droid Bot]\ax Hunting: moved %.1f from previous mob. Using Summon Companion before pet attack...', moved)
                useSummonCompanionAA()
            else
                state.huntStatus = string.format('Moved %.1f since last mob; Summon Companion not ready.', moved)
            end
        end
    end

    state.huntLastEngageX = x
    state.huntLastEngageY = y
    state.huntLastEngageZ = z
    state.huntLastEngageTargetId = tonumber(targetId or 0) or 0
end

-- Send each enabled follower to the same target coordinates using the selected
-- movement engine, or a custom relay template when movement-mode relay is off.
-- EQ /warp loc wants Y X Z; /nav locxyz wants X Y Z, so templates carry both.
-- Works like buffs / command sets: an editable, enable-able list.
local function sendDexWarpRelay(x, y, z, reason)
    if not config.huntDexWarpEnabled and reason ~= 'manual' then return 0 end

    local followers = config.huntDexWarpFollowers or {}
    if #followers == 0 then return 0 end

    x = tonumber(x or 0) or 0
    y = tonumber(y or 0) or 0
    z = tonumber(z or 0) or 0

    local template = movementRelayTemplate()

    local delayMs = tonumber(config.huntDexWarpDelayMs or 250) or 250
    -- EQ /loc is Y X Z, so format the substitutions to match.
    local xs = string.format('%.2f', x)
    local ys = string.format('%.2f', y)
    local zs = string.format('%.2f', z)

    local zone = currentZoneKey()
    local function interrupted()
        if not state.running or mq.TLO.Me.Zoning() or isDroidBotFeigning() or currentZoneKey() ~= zone then return true end
        if reason == 'manual' then return false end
        preemptiveHealScan()
        return (not config.huntEnabled or healIsPending()) and true or false
    end
    local sent = 0
    for _, row in ipairs(followers) do
        if interrupted() then break end
        local name, enabled
        if type(row) == 'table' then
            name    = trim(tostring(row.name or ''))
            enabled = (row.enabled ~= false)
        elseif type(row) == 'string' then
            name    = trim(row)
            enabled = true
        end

        if name and name ~= '' and enabled then
            local inZone = true
            if config.huntDexWarpSameZoneOnly then
                local sp = safeCall(function() return mq.TLO.Spawn('pc =' .. name) end, nil)
                inZone = (tonumber(safeCall(function() return sp and sp.ID() end, 0) or 0) or 0) > 0
            end
            if inZone then
                local cmd = template
                cmd = cmd:gsub('{name}', name)
                cmd = cmd:gsub('{x}', xs)
                cmd = cmd:gsub('{y}', ys)
                cmd = cmd:gsub('{z}', zs)
                mq.cmd(cmd)
                sent = sent + 1
                if delayMs > 0 then mq.delay(delayMs, interrupted) end
            end
        end
    end

    if sent > 0 then
        bumpMetric('dexWarpRelays')
        state.huntStatus = string.format('Relayed %s movement to %d follower(s).', movementModeLabel(selectedMovementMode()), sent)
        mq.cmdf('/echo \ag[Droid Bot]\ax Dex relay: sent loc %s, %s, %s to %d follower(s) using %s.',
            ys, xs, zs, sent, movementModeLabel(selectedMovementMode()))
    end
    return sent
end

function finishHuntEngage(targetId, targetName)
    if not state.running or not config.huntEnabled or not huntSelectedFightReady(targetId) then return end
    if state.huntDefenderId ~= targetId then
        maybeRecallPetsAfterHuntMove(targetId)
        summonMissingPetsForHunt()
    end

    -- Some summon spells can clear/shift target, so restore the mob before pet/melee commands.
    if not state.running or not config.huntEnabled or not targetMobById(targetId) then return end
    local engageTarget = getCurrentHuntTarget()
    if not engageTarget or engageTarget.id ~= targetId or not huntSelectedFightReady(targetId) then return end

    if config.petFeaturesEnabled and config.huntPetAttack and not petInCombat() then
        mq.cmd(config.petAttackCmd or '/pet attack')
        bumpMetric('petAttacks')
        state.lastPetAssistTargetId = targetId
    end

    if trackHuntEngagement(targetId, engageTarget.name) then bumpMetric('mobsEngaged') end
    ensureHuntMeleeOnTarget(targetId)
    setMetric('lastTargetName', targetName or engageTarget.name or 'target')
    state.huntStatus = string.format('Engaged %s', targetName or engageTarget.name or 'target')
end

function huntPullsAllowTarget(targetId)
    return not state.huntPullsPaused or (targetId and targetId > 0
        and (targetId == state.huntLastTargetId or targetId == state.huntDefenderId))
end

function huntAggroIds()
    local ids = {}
    local slots = tonumber(safeCall(function() return mq.TLO.Me.XTargetSlots() end, 0)) or 0
    for index = 1, slots do
        local entry = mq.TLO.Me.XTarget(index)
        local id = tonumber(safeCall(function() return entry.ID() end, 0)) or 0
        if id > 0 then
            local kind = tostring(safeCall(function() return entry.TargetType() end, '') or ''):lower():gsub('%s+', '')
            if kind == 'autohater' then
                ids[id] = true
            elseif (tonumber(safeCall(function() return entry.PctAggro() end, 0)) or 0) > 0 then
                local spType = safeCall(function() return mq.TLO.Spawn(string.format('id %d', id)).Type() end, '')
                if spType == 'NPC' then ids[id] = true end
            end
        end
    end
    if next(ids) == nil
        and tostring(safeCall(function() return mq.TLO.Me.CombatState() end, '') or ''):upper() == 'COMBAT' then
        local meId = tonumber(safeCall(function() return mq.TLO.Me.ID() end, 0)) or 0
        if meId > 0 and mq.TLO.NearestSpawn then
            for idx = 1, 4 do
                local sp = safeCall(function() return mq.TLO.NearestSpawn(string.format('%d,npc radius 35', idx)) end, nil)
                local spId = tonumber(safeCall(function() return sp and sp.ID() end, 0)) or 0
                if spId <= 0 then break end
                local victim = tonumber(safeCall(function() return sp.TargetOfTarget.ID() end, nil))
                    or tonumber(safeCall(function() return sp.Target.ID() end, nil)) or 0
                if victim == meId and safeCall(function() return sp.Type() end, '') == 'NPC'
                    and (not huntSpawnHasMaster or not huntSpawnHasMaster(sp)) then
                    ids[spId] = true
                end
            end
        end
    end
    return ids
end

function huntHasUncontrolledAdd(targetId, aggro)
    for id in pairs(aggro or huntAggroIds()) do
        if id ~= targetId and not huntAddIsControlled(id) then return true end
    end
    return false
end

function huntApproachAllowed(targetId, origin)
    if DROID_EPIC_FARM and state.epicFarmActive and not DROID_EPIC_FARM:allows(mq.TLO.Target.CleanName() or mq.TLO.Target.Name())
        and not huntAggroIds()[targetId] then
        return false, 'Navigation cancelled: Epic Farm target is no longer eligible.'
    end
    if not huntPullsAllowTarget(targetId) then return false, 'Navigation cancelled: new pulls paused.' end
    local hunt = state.mythicHunt
    local aggro = huntAggroIds()
    if hunt and not aggro[targetId] and (mythicPullHoldReason() or (not hunt.farmingLockout and not hunt.progress.quotaPending
        and not mythicHuntNeedsMob(hunt.progress, mq.TLO.Target.CleanName() or mq.TLO.Target.Name()))) then
        return false, 'Navigation cancelled: pull target is no longer eligible.'
    end
    local epicFarmActive = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    local verticalLimit = epicFarmActive and 0 or (tonumber(config.huntPullVerticalLimit) or 0)
    local targetX, targetY, targetZ = tonumber(mq.TLO.Target.X()), tonumber(mq.TLO.Target.Y()), tonumber(mq.TLO.Target.Z())
    if not huntCampAllowsPosition(targetX, targetY, targetZ) then
        temporarilyIgnoreMob(targetId, 'left the camp pull radius', 2)
        return false, 'Navigation cancelled: target left the camp pull area.'
    end
    local baseZ = (not epicFarmActive and config.huntUseCamp) and tonumber(config.huntCampZ) or origin.z
    if verticalLimit > 0 and targetZ and math.abs(targetZ - baseZ) > verticalLimit then
        temporarilyIgnoreMob(targetId, 'passed the pull height limit', 2)
        return false, 'Navigation cancelled: pull height limit reached.'
    end
    local limit = tonumber(config.huntPullTravelLimit) or 350
    if epicFarmActive and limit > 0 then limit = math.max(limit, 8000) end
    if limit > 0 then
        local x, y, z = getMePosition()
        local step = distance3d(x, y, z, origin.lastX or origin.x, origin.lastY or origin.y, origin.lastZ or origin.z)
        if step >= 1 then
            origin.travelled = (origin.travelled or 0) + step
            origin.lastX, origin.lastY, origin.lastZ = x, y, z
        end
        if (origin.travelled or 0) > limit
            or (targetX and targetY and targetZ
                and distance3d(targetX, targetY, targetZ, origin.x, origin.y, origin.z) > limit) then
            temporarilyIgnoreMob(targetId, 'passed the pull travel limit')
            return false, 'Navigation cancelled: pull travel limit reached.'
        end
    end
    if (not hunt or hunt.kind ~= 'crawl' or not aggro[targetId]) and huntHasUncontrolledAdd(targetId, aggro) then
        return false, 'Navigation cancelled: another mob gained aggro.'
    end
    if not aggro[targetId] and (huntHealthRecoveryPending() or checkHuntResourceRecovery(false)) then
        return false, 'Navigation cancelled: need to recover resources before pulling.'
    end
    return true
end

function huntCampPullSpell()
    local name = trim(config.huntCampTagSpell)
    if not config.huntUseCamp or not hasSpell(name) or selectedMovementMode() ~= 'nav'
        or not tonumber(config.huntCampX) or not tonumber(config.huntCampY) or not tonumber(config.huntCampZ)
        or not hasSpell(config.huntCampZone) or mq.TLO.Zone.ShortName() ~= config.huntCampZone then return nil end
    return name
end

function returnHuntPullToCamp(targetId, targetName, spellName)
    if not config.huntEnabled or tonumber(mq.TLO.Target.ID()) ~= targetId then return end
    if not huntAggroIds()[targetId] then
        if not huntDamageSpellReady(spellName) or not hasEnoughManaForSpell(spellName) then
            state.huntStatus = 'Waiting for the camp tag spell.'
            mq.cmd('/target clear')
            return
        end
        local tagged, result
        withRGPaused(function()
            local distance = tonumber(mq.TLO.Target.Distance3D() or mq.TLO.Target.Distance()) or math.huge
            if huntSpellInRange(spellName, {distance = distance}) then
                tagged, result = waitForHuntDamageSpell(spellName, targetId)
            end
        end)
        if tagged or result == 'resisted' then
            mq.delay(600, function() return not state.running or huntAggroIds()[targetId] == true end)
        end
    end
    if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning() then return end
    if not huntAggroIds()[targetId] then
        temporarilyIgnoreMob(targetId, 'camp tag did not establish aggro')
        if tonumber(mq.TLO.Target.ID()) == targetId then mq.cmd('/target clear') end
        return
    end

    releaseHuntStick()
    state.huntCampReturning = true
    state.huntStatus = string.format('Returning to camp with %s.', targetName or 'target')
    navToXYZ(config.huntCampX, config.huntCampY, config.huntCampZ, 8, nil, function()
        local allowed, reason = huntNavigationCanContinue()
        if not allowed then return false, reason end
        if not config.ratQuestCastWhileMoving and isCasting() then return false, 'Navigation cancelled: casting.' end
        local aggro = huntAggroIds()
        if huntHasUncontrolledAdd(targetId, aggro) then
            return false, 'Navigation cancelled: another mob gained aggro on the way to camp.'
        end
        return aggro[targetId] == true, 'Navigation cancelled: the camp pull lost aggro.'
    end, function(arrived, reason)
        state.huntCampReturning = false
        if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning() then return end
        if arrived then
            state.huntCampFightId = targetId
        else
            state.huntStatus = reason or 'Camp return interrupted.'
        end
        local aggro = huntAggroIds()
        if huntHasUncontrolledAdd(targetId, aggro) then
            state.lastScan = 0
        elseif not healIsPending() and aggro[targetId] then
            finishHuntEngage(targetId, targetName)
        end
    end)
end

function staleAutomaticHuntPull(previousTargetId)
    if previousTargetId == nil then return false end
    return (tonumber(mq.TLO.Target.ID()) or 0) ~= previousTargetId or next(huntAggroIds()) ~= nil
end

function huntQueuedPullIsStale(previousTargetId, expiresAt)
    if previousTargetId == nil then return false end
    if (expiresAt and mq.gettime() >= expiresAt) or staleAutomaticHuntPull(previousTargetId) then
        state.lastAlert.hunt_find = nil
        return true
    end
    return false
end

local function huntEngageTarget(targetId, targetName, previousTargetId, defensive, expiresAt)
    targetId = tonumber(targetId or 0) or 0
    if targetId <= 0 or not config.huntEnabled then return end
    if defensive or state.huntDefenderId then
        if targetId == state.huntDefenderId and huntAggroIds()[targetId] then
            finishHuntEngage(targetId, targetName)
        end
        return
    end
    if state.huntPullsPaused or mythicPullHoldReason() or huntQueuedPullIsStale(previousTargetId, expiresAt) then return end
    if navigationActive() or not huntSelectedFightReady(targetId) then return end

    sendHuntPetAutoassist()
    sendConfiguredPetCommands('huntstart', true, config.petCommandSetIndex)
    syncMQ2MeleeForHunt()

    if not state.running or not config.huntEnabled or state.huntPullsPaused or isDroidBotFeigning()
        or healIsPending() or huntQueuedPullIsStale(previousTargetId, expiresAt)
        or not huntSelectedFightReady(targetId) then return end
    ensureStandingForHunt()
    if not state.running or not config.huntEnabled or state.huntPullsPaused or isDroidBotFeigning()
        or healIsPending() or huntQueuedPullIsStale(previousTargetId, expiresAt)
        or not huntSelectedFightReady(targetId) then return end
    state.huntStatus = 'Targeting mob...'
    if not targetMobById(targetId) then
        state.huntStatus = 'Could not target mob.'
        temporarilyIgnoreMob(targetId, 'could not select the spawn', 2)
        return
    end

    local target = getCurrentHuntTarget()
    if not target or target.id ~= targetId or (hasSpell(targetName)
        and huntIgnoreNameKey(target.name) ~= huntIgnoreNameKey(targetName)) then
        state.huntStatus = 'Target is no longer valid.'
        temporarilyIgnoreMob(targetId, 'target changed or became ineligible', 2)
        if tonumber(mq.TLO.Target.ID()) == targetId then mq.cmd('/target clear') end
        return
    end

    if config.huntWarpToTarget and selectedMovementMode() == 'nav' then
        local distance = config.navStopDistance or config.huntDesiredDistance
        local tagSpell = huntCampPullSpell()
        if tagSpell then
            if not huntDamageSpellReady(tagSpell) or not hasEnoughManaForSpell(tagSpell) then
                state.huntStatus = 'Waiting for the camp tag spell.'
                if tonumber(mq.TLO.Target.ID()) == targetId then mq.cmd('/target clear') end
                return
            end
            local spell = mq.TLO.Spell(resolveMemorizedSpellName(tagSpell) or tagSpell)
            local range = tonumber(safeCall(function() return spell.MyRange() end, nil))
                or tonumber(safeCall(function() return spell.Range() end, nil))
            if range and range > 15 then distance = math.max(distance, range * 0.8) end
        elseif config.huntMelee then
            distance = huntMeleeNavDistance(target, distance)
        end
        state.huntStatus = string.format('Navigating to %s.', target.name)
        local x, y, z = getMePosition()
        local origin = {x = x, y = y, z = z}
        local standoff = state.huntStandoffPoints and state.huntStandoffPoints[targetId]
        local function keepApproaching()
            local allowed, reason = huntTargetNavigationAllowed(targetId, false)
            if not allowed then return false, reason end
            return huntApproachAllowed(targetId, origin)
        end
        local function onEngageArrive(arrived, reason, travelled)
            if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning() then return end
            if not arrived then
                local keepAggroTarget = huntNavigationWasCancelled(reason) and huntAggroIds()[targetId] == true
                if not huntNavigationWasCancelled(reason) then temporarilyIgnoreMob(targetId, reason) end
                if not keepAggroTarget and tonumber(mq.TLO.Target.ID()) == targetId then mq.cmd('/target clear') end
                state.huntStatus = reason or 'Navigation failed.'
                return
            end
            local current = getCurrentHuntTarget()
            if not current or current.id ~= targetId or current.hp <= 0 then return end
            if tagSpell then
                returnHuntPullToCamp(targetId, targetName, tagSpell)
                return
            end
            finishHuntEngage(targetId, targetName)
            if travelled or not config.huntDexWarpOnlyWithWarp then
                sendDexWarpRelay(current.x, current.y, current.z, 'move')
            end
        end
        if standoff and standoff.x and standoff.y and standoff.z and not tagSpell then
            navToXYZ(standoff.x, standoff.y, standoff.z, 4, nil, keepApproaching, onEngageArrive)
        else
            navToTargetId(targetId, distance, nil, keepApproaching, onEngageArrive, config.huntMelee)
        end
        return
    elseif config.huntWarpToTarget then
        local moved = moveToTargetByMode(targetId, target.name)
        if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning() then return end
        local current = getCurrentHuntTarget()
        if not current or current.id ~= targetId or current.hp <= 0 then return end
        if moved then sendDexWarpRelay(current.x, current.y, current.z, 'move') end
        positionForHuntTarget(targetId, true)
    elseif config.huntPositionEnabled then
        -- No engage move. Optionally still relay to the target's coords so
        -- followers come to the mob even when this character walked/positioned.
        if not config.huntDexWarpOnlyWithWarp then
            sendDexWarpRelay(target.x, target.y, target.z, 'position')
        end
        positionForHuntTarget(targetId, true)
    end

    finishHuntEngage(targetId, targetName)
end

-- A damage entry can be a memorized SPELL, clicky ITEM, AA, or combat ability.
-- These accessors hide which field holds the name.
local function normalizeDamageKind(kind)
    kind = tostring(kind or 'spell'):lower()
    if kind == 'alt' or kind == 'alternate' or kind == 'alternate ability' then return 'aa' end
    if kind == 'disc' or kind == 'discipline' or kind == 'combatability' or kind == 'combat ability' then return 'combat' end
    if kind == 'item' or kind == 'aa' or kind == 'combat' then return kind end
    return 'spell'
end

local function damageEntryKind(entry)
    if type(entry) ~= 'table' then return 'spell' end
    return normalizeDamageKind(entry.kind)
end

local function damageEntryName(entry)
    if type(entry) ~= 'table' then return tostring(entry or '') end
    local kind = damageEntryKind(entry)
    if kind == 'item' then
        return entry.item or entry.spell or entry.name or ''
    elseif kind == 'aa' then
        return entry.aa or entry.alt or entry.spell or entry.name or ''
    elseif kind == 'combat' then
        return entry.combat or entry.disc or entry.spell or entry.name or ''
    end
    return entry.spell or entry.item or entry.name or ''
end

local function damageEntryCommand(entry)
    if type(entry) ~= 'table' then return '' end
    return trim(entry.command or '')
end

local function damageEntryTargetEffect(entry)
    if type(entry) ~= 'table' then return '' end
    return trim(entry.targetEffect or entry.targetDebuff or entry.debuff or entry.effect or '')
end

function damageSpellSkipEffect(name, oldName, effect)
    -- Keep a custom effect when switching spells.
    if effect ~= '' and effect ~= oldName then return effect end
    if not hasSpell(name) then return '' end
    local spell = mq.TLO.Spell(resolveMemorizedSpellName(name) or name)
    if safeCall(function() return spell.SpellType() end, '') ~= 'Detrimental'
        or (tonumber(safeCall(function() return spell.Duration.TotalSeconds() end, 0)) or 0) <= 0 then return '' end
    local effects = tonumber(safeCall(function() return spell.NumEffects() end, 0)) or 0
    for i = 1, effects do
        -- SPA 0 is current HP. Negative base values on a duration spell tick for damage.
        if safeCall(function() return spell.Attrib(i)() end, nil) == 0
            and (tonumber(safeCall(function() return spell.Base(i)() end, 0)) or 0) < 0 then
            return name
        end
    end
    return ''
end

local function damageCooldownKey(kind, name)
    return string.format('%s:%s', normalizeDamageKind(kind), tostring(name or ''))
end

local function targetHasEffect(effectName, targetId)
    effectName = trim(effectName or '')
    if effectName == '' then return false end

    targetId = tonumber(targetId or 0) or 0
    if targetId > 0 then
        local currentId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
        if currentId ~= targetId then return false end
    end

    -- Buff takes a spell name. FindBuff takes a predicate expression.
    local function hasTargetBuff(name)
        local id = safeCall(function() return mq.TLO.Target.Buff('=' .. name).ID() end, 0)
        return (tonumber(id) or 0) > 0
    end
    if hasTargetBuff(effectName) then return true end
    local ranked = resolveMemorizedSpellName(effectName)
    return ranked ~= nil and ranked ~= effectName and hasTargetBuff(ranked)
end

local function damageItemReady(itemName)
    local item = carriedItemByName(itemName)
    if not item then return false end
    return safeCall(function() return item.TimerReady() end, nil) ~= false
end

local function damageAAIsUsable(ref)
    if not hasSpell(ref) then return false end
    ref = tonumber(ref) or ref
    local id = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).ID() end, 0) or 0) or 0
    if id <= 0 then return false end
    if safeCall(function() return mq.TLO.Me.AltAbility(ref).Passive() end, true) == true then return false end

    local rank = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).Rank() end, 0) or 0) or 0
    local points = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).PointsSpent() end, 0) or 0) or 0
    if rank <= 0 and points <= 0 then return false end

    local spellId = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(ref).Spell.ID() end, 0) or 0) or 0
    if spellId > 0 then return true end
    return hasSpell(safeCall(function() return mq.TLO.Me.AltAbility(ref).Spell.Name() end, ''))
end

local function damageAAId(name)
    local numeric = tonumber(name)
    if numeric and numeric > 0 then
        if damageAAIsUsable(numeric) then return numeric end
        return 0
    end
    if not damageAAIsUsable(name) then return 0 end
    local id = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(name).ID() end, 0) or 0) or 0
    return id > 0 and id or 0
end

local function damageAAReady(name, command)
    if not hasSpell(name) then return false end
    if not damageAAIsUsable(name) then return hasSpell(command) end
    local ref = tonumber(name) or name
    local ready = safeCall(function() return mq.TLO.Me.AltAbilityReady(ref)() end, nil)
    if ready ~= nil then return ready == true end
    return damageAAId(name) > 0 or hasSpell(command)
end

local function damageCombatId(name)
    local numeric = tonumber(name)
    if numeric and numeric > 0 then return numeric end
    return tonumber(safeCall(function() return mq.TLO.Me.CombatAbility(name)() end, 0) or 0) or 0
end

local function cleanDamageAbilityName(value)
    if type(value) ~= 'string' and type(value) ~= 'number' then return '' end
    value = trim(value)
    local lowered = value:lower()
    if value == '' or value == '0' or lowered == 'true' or lowered == 'false' or lowered == 'null' or lowered == 'nil' then return '' end
    return value
end

local function damageCombatName(ref)
    local name = cleanDamageAbilityName(safeCall(function() return mq.TLO.Me.CombatAbility(ref).Name() end, ''))
    if hasSpell(name) then return name end
    name = cleanDamageAbilityName(safeCall(function() return mq.TLO.Me.CombatAbility(ref).RankName.Name() end, ''))
    if hasSpell(name) then return name end
    local id = tonumber(safeCall(function() return mq.TLO.Me.CombatAbility(ref).ID() end, 0) or 0) or 0
    if id > 0 then
        name = cleanDamageAbilityName(safeCall(function() return mq.TLO.Spell(id).Name() end, ''))
        if hasSpell(name) then return name end
    end
    name = cleanDamageAbilityName(safeCall(function() return mq.TLO.Me.CombatAbility(ref)() end, ''))
    if hasSpell(name) and not tonumber(name) then return name end
    return ''
end

local HW_COMBAT_SKILL_NAMES = {
    'Backstab',
    'Bash',
    'Disarm',
    'Dragon Punch',
    'Eagle Strike',
    'Flying Kick',
    'Frenzy',
    'Intimidation',
    'Kick',
    'Round Kick',
    'Slam',
    'Taunt',
    'Tiger Claw',
}

local function damageSkillName(ref)
    local name = cleanDamageAbilityName(safeCall(function() return mq.TLO.Me.Ability(ref)() end, ''))
    if hasSpell(name) and not tonumber(name) then return name end
    return ''
end

local function damageSkillAvailable(name)
    if not hasSpell(name) then return false end
    local numeric = tonumber(name)
    if numeric and numeric > 0 then return hasSpell(damageSkillName(numeric)) end
    local slot = tonumber(safeCall(function() return mq.TLO.Me.Ability(name)() end, 0) or 0) or 0
    if slot > 0 then return true end
    local skill = tonumber(safeCall(function() return mq.TLO.Me.Skill(name)() end, 0) or 0) or 0
    return skill > 0
end

local function damageSkillReady(name)
    if not damageSkillAvailable(name) then return false end
    local ref = tonumber(name) or name
    local ready = safeCall(function() return mq.TLO.Me.AbilityReady(ref)() end, nil)
    if ready ~= nil then return ready == true end
    return true
end

local function damageCombatReady(name, command)
    if not hasSpell(name) then return false end
    local combatId = damageCombatId(name)
    if combatId > 0 then
        local ref = tonumber(name) or name
        local ready = safeCall(function() return mq.TLO.Me.CombatAbilityReady(ref)() end, nil)
        if ready ~= nil then return ready == true end
        return true
    end
    if damageSkillAvailable(name) then return damageSkillReady(name) end
    return hasSpell(command)
end

local function damageAbilityCommand(kind, name, command)
    command = trim(command or '')
    if command ~= '' then return command end
    kind = normalizeDamageKind(kind)
    if kind == 'aa' then
        local id = damageAAId(name)
        if id > 0 then return string.format('/alt activate %d', id) end
    elseif kind == 'combat' then
        local id = damageCombatId(name)
        if id > 0 then return string.format('/disc %d', id) end
        if damageSkillAvailable(name) then return string.format('/doability "%s"', name) end
        if hasSpell(name) and not tonumber(name) then return string.format('/disc "%s"', name) end
    end
    return ''
end

local function damageKindLabel(kind)
    kind = normalizeDamageKind(kind)
    if kind == 'item' then return 'Item' end
    if kind == 'aa' then return 'AA' end
    if kind == 'combat' then return 'Combat' end
    return 'Spell'
end

local function addDamageAbilityName(list, seen, name)
    name = cleanDamageAbilityName(name)
    local lowered = name:lower()
    if name == '' then return end
    if seen[lowered] then return end
    seen[lowered] = true
    table.insert(list, name)
end

local function refreshDamageAbilityLists(force)
    local now = mq.gettime()
    if not force and (state.damageAbilityScanAt or 0) > 0 and (now - (state.damageAbilityScanAt or 0)) < 10000 then return end
    state.damageAbilityScanAt = now

    local aas, aaSeen, combats, combatSeen = {}, {}, {}, {}
    for _, name in ipairs(state.damageAAs or {}) do
        if damageAAIsUsable(name) then addDamageAbilityName(aas, aaSeen, name) end
    end
    for _, name in ipairs(state.damageCombatAbilities or {}) do addDamageAbilityName(combats, combatSeen, name) end

    for _, entry in ipairs(config.huntDamageSpells or {}) do
        if type(entry) == 'table' then
            local kind = damageEntryKind(entry)
            local name = damageEntryName(entry)
            if kind == 'aa' then
                if damageAAIsUsable(name) then addDamageAbilityName(aas, aaSeen, name) end
            elseif kind == 'combat' then
                addDamageAbilityName(combats, combatSeen, name)
            end
        end
    end

    for slot = 0, 500 do
        addDamageAbilityName(combats, combatSeen, damageCombatName(slot))
    end

    for slot = 1, 12 do
        addDamageAbilityName(combats, combatSeen, damageSkillName(slot))
    end

    for _, skill in ipairs(HW_COMBAT_SKILL_NAMES) do
        if damageSkillAvailable(skill) then addDamageAbilityName(combats, combatSeen, skill) end
    end

    if force or #combats == 0 then
        for slot = 1, 1120 do
            local name = safeCall(function() return mq.TLO.Me.Book(slot).Name() end, '')
            if not hasSpell(name) then
                name = safeCall(function() return mq.TLO.Me.Book(slot)() end, '')
            end
            if hasSpell(name) and (tonumber(safeCall(function() return mq.TLO.Me.CombatAbility(name)() end, 0) or 0) or 0) > 0 then
                addDamageAbilityName(combats, combatSeen, name)
            end
        end
    end

    if force then
        local aaRanges = { { 1, 5000 }, { 30000, 35000 } }
        for _, range in ipairs(aaRanges) do
            for id = range[1], range[2] do
                if damageAAIsUsable(id) then
                    addDamageAbilityName(aas, aaSeen, safeCall(function() return mq.TLO.Me.AltAbility(id).Name() end, ''))
                end
            end
        end
        echoStatus('info', 'Damage ability scan found %d AA entries and %d combat/skill entries.', #aas, #combats)
    end

    table.sort(aas, function(a, b) return a:lower() < b:lower() end)
    table.sort(combats, function(a, b) return a:lower() < b:lower() end)
    state.damageAAs = aas
    state.damageCombatAbilities = combats
end

-- Pick the next usable damage entry for the target. Returns name, kind, command (or nil).
function huntDamageSpellReady(name)
    return safeCall(function() return mq.TLO.Me.SpellInCooldown() end, nil) ~= true
        and memorizedSpellReady(name)
end

DROID_CAST_EVENTS = {
    {'DroidCastFizzle', 'Your spell fizzles#*#', 'fizzled'},
    {'DroidCastInterrupt', 'Your spell is interrupted#*#', 'interrupted'},
    {'DroidCastNamedInterrupt', 'Your #*# spell is interrupted#*#', 'interrupted'},
    {'DroidCastResist', '#*# resisted your #*#!', 'resisted'},
    {'DroidCastTargetResist', 'Your target resisted the #*# spell#*#', 'resisted'},
    {'DroidCastImmune', 'Your target is immune#*#', 'immune'},
    {'DroidCastNoHold', 'Your spell did not take hold#*#', 'did not take hold'},
}

for _, event in ipairs(DROID_CAST_EVENTS) do
    local result = event[3]
    mq.event(event[1], event[2], function()
        if state.huntDamageCastActive then state.huntDamageCastResult = result end
    end)
end

function pumpHuntCastEvents()
    for _, event in ipairs(DROID_CAST_EVENTS) do mq.doevents(event[1]) end
    return state.huntDamageCastResult
end

function huntCastAbortReason(targetId, range)
    if not state.running or (not config.huntEnabled and not state.offensiveCastAllowNonHunt)
        or mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Hovering() end, false) then return 'cancelled' end
    local spawn = mq.TLO.Spawn(string.format('id %d', targetId))
    if tonumber(spawn.ID()) ~= targetId or huntSpawnIsDead(spawn) then return 'target lost' end
    if not huntActionTargetMatches(targetId) then return 'target changed' end
    if range and range > 0 then
        local distance = tonumber(spawn.Distance3D() or spawn.Distance())
        if distance and distance > range * 1.1 then return 'out of range' end
    end
end

function readyHuntFeignCommand()
    local me = mq.TLO.Me
    if damageSkillAvailable('Feign Death')
        and safeCall(function() return me.AbilityReady('Feign Death')() end, false) == true then
        return '/doability "Feign Death"', 'Feign Death', 1000
    end
    for _, name in ipairs({'Death Peace', 'Death Effigy', 'Imitate Death', 'Playing Possum'}) do
        if safeCall(function() return me.AltAbilityReady(name)() end, false) == true then
            local id = damageAAId(name)
            if id > 0 then return string.format('/alt activate %d', id), name, 1500 end
        end
    end
    for _, gem in ipairs(getMemorizedSpells(false)) do
        local spell = mq.TLO.Spell(gem.name)
        if safeCall(function() return spell.HasSPA(74)() end, false) == true
            and huntDamageSpellReady(gem.name) and hasEnoughManaForSpell(gem.name) then
            local castTime = tonumber(safeCall(function() return spell.MyCastTime() end, nil))
                or tonumber(safeCall(function() return spell.CastTime() end, nil)) or 0
            return string.format('/cast %d', gem.slot), gem.name, math.max(0, castTime) + 1500
        end
    end
end

function tryHuntEmergencyFeign()
    if not state.running or not config.huntEnabled or not config.huntEmergencyFeign
        or mq.TLO.Me.Zoning() or isDroidBotFeigning() then return false end
    local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
    if hp <= 0 or hp > (config.huntEmergencyFeignHpPct or 25) then return false end
    local now = mq.gettime()
    if now < (state.huntNextFeignCheckAt or 0) then return false end
    state.huntNextFeignCheckAt = now + 250
    if not next(huntAggroIds()) then return false end
    local command, name, timeout = readyHuntFeignCommand()
    if not command then return false end

    local route = state.pendingNavRoute
    if route then
        finishNavigation(route, false, 'Navigation cancelled: emergency feign.')
    elseif navigationActive() then
        stopNavigation()
    end
    releaseHuntStick()
    mq.cmd('/attack off')
    if isCasting() then mq.TLO.Me.StopCast() end
    if mq.TLO.Me.Sitting() then mq.cmd('/stand') end
    state.huntStatus = string.format('Emergency feign with %s at %d%% HP.', name, hp)
    echoStatus('warn', '%s', state.huntStatus)
    mq.cmd(command)
    mq.delay(timeout, function()
        return isDroidBotFeigning() or mq.TLO.Me.Zoning() or not state.running or not config.huntEnabled
            or (tonumber(mq.TLO.Me.PctHPs()) or 0) <= 0
    end)
    state.huntNextFeignCheckAt = mq.gettime() + 1500
    if isDroidBotFeigning() and state.running and config.huntEnabled then
        local feignedAt = mq.gettime()
        state.huntFeignRecovery = {zone = currentZoneKey(), resumeAfter = feignedAt + 30000}
        noteHuntUnattendedFeign(feignedAt)
        clearActionQueue()
        resetHuntCombatMonitor()
        state.huntLastTargetId, state.huntLastTargetName, state.huntDefenderId = 0, nil, nil
        state.huntRouteProbe = nil
        mq.cmd('/target clear')
    end
    return true
end

function pollHuntFeignRecovery()
    local recovery = state.huntFeignRecovery
    if not recovery or not config.huntEnabled or not recovery.zone or currentZoneKey() ~= recovery.zone then
        return false
    end
    local now = mq.gettime()
    if next(huntAggroIds()) then
        recovery.clearSince = nil
        state.huntStatus = 'Feigned: waiting for aggro to clear.'
        return true
    end
    recovery.clearSince = recovery.clearSince or now
    local readyAt = math.max(recovery.resumeAfter, recovery.clearSince + 5000)
    if now >= readyAt then
        mq.cmd('/stand')
        recovery.resumeAfter = now + 1000
        state.huntStatus = 'Standing after emergency feign.'
    else
        state.huntStatus = string.format('Feigned: standing in %ds if clear.', math.ceil((readyAt - now) / 1000))
    end
    return true
end

function checkOffensiveCastEmergencyHeal(hp)
    if not config.selfHealFeaturesEnabled then return false end
    hp = hp or tonumber(mq.TLO.Me.PctHPs()) or 0
    checkSelfHealItems(hp)
    checkMe(hp)
    local queue, head, tail = normalizeActionQueueBounds()
    for i = head, tail do
        local action = queue[i]
        if isHealAction(action) and action.type ~= 'pet' then return true end
    end
    return false
end

function huntOffenseYieldsToHealing()
    if not config.selfHealFeaturesEnabled then return false end
    local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
    if checkOffensiveCastEmergencyHeal(hp) then return true end
    -- Keep melee available while healing is on cooldown or short of mana.
    return config.huntEnabled and hp > 0 and hp <= (tonumber(config.myHpThreshold) or 50)
end

function waitForOffensiveCast(targetId, range, castTime, issue, instantReady)
    pumpHuntCastEvents()
    state.huntDamageCastResult = nil
    state.huntDamageCastActive = true
    local ok, outcome = pcall(function()
        local knownAggro = huntAggroIds()
        local nextSafetyCheck = mq.gettime() + 250
        issue()
        local startedAt = mq.gettime()
        local started, finishedAt = false, nil
        local timeout = math.min(config.castTimeoutMs or 30000, castTime and (castTime + 3000) or 30000)
        while true do
            local result = pumpHuntCastEvents()
            if result then return result end
            local active = isCasting()
            local now = mq.gettime()
            if not active and (started or finishedAt or (instantReady and instantReady() == false)) then
                finishedAt = finishedAt or now
                -- Give delayed resist and immunity chat a short window to arrive.
                if now - finishedAt >= 120 then return 'completed' end
            else
                local abort = huntCastAbortReason(targetId, range)
                if abort then
                    if active then mq.TLO.Me.StopCast() end
                    return abort
                end
                if active then
                    if now >= nextSafetyCheck then
                        nextSafetyCheck = now + 250
                        if tryHuntEmergencyFeign() then return 'emergency feign' end
                        if huntOffenseYieldsToHealing() then
                            mq.TLO.Me.StopCast()
                            return 'emergency heal'
                        end
                        for id in pairs(huntAggroIds()) do
                            if id ~= targetId and not knownAggro[id] then
                                mq.TLO.Me.StopCast()
                                return 'new attacker'
                            end
                        end
                    end
                    started = true
                elseif now - startedAt >= 1500 then
                    return 'did not start'
                end
            end
            if now - startedAt >= timeout then
                if active then mq.TLO.Me.StopCast() end
                return 'timed out'
            end
            mq.delay(25)
        end
    end)
    state.huntDamageCastActive = false
    state.huntDamageCastResult = nil
    if not ok then error(outcome) end
    return outcome == 'completed', outcome
end

function recordDroidBotOffense(kind, name, targetId)
    local recent = state.recentOffensiveActions or {}
    state.recentOffensiveActions = recent
    recent[#recent + 1] = {kind = kind, name = name, targetId = targetId, at = mq.gettime()}
    if #recent > 6 then table.remove(recent, 1) end
end

function waitForHuntDamageSpell(name, targetId)
    name = resolveMemorizedSpellName(name) or name
    local spell = mq.TLO.Spell(name)
    local castTime = tonumber(safeCall(function() return spell.MyCastTime() end, nil))
        or tonumber(safeCall(function() return spell.CastTime() end, nil))
    local range = tonumber(safeCall(function() return spell.MyRange() end, nil))
        or tonumber(safeCall(function() return spell.Range() end, nil))
    local function gemReady()
        return safeCall(function() return mq.TLO.Me.SpellReady(name)() end, nil)
    end
    return waitForOffensiveCast(targetId, range, castTime, function()
        mq2cast(name, true)
        recordDroidBotOffense('spell', name, targetId)
    end, castTime == 0 and gemReady() == true and gemReady or nil)
end

function huntSpellInRange(name, target)
    if safeCall(function() return mq.TLO.Target.LineOfSight() end, nil) == false then return false end
    local spell = mq.TLO.Spell(resolveMemorizedSpellName(name) or name)
    local range = tonumber(safeCall(function() return spell.MyRange() end, nil))
        or tonumber(safeCall(function() return spell.Range() end, nil))
    return not range or range <= 0 or target.distance <= range
end

function isHuntMeleeSkill(kind, name)
    return kind == 'combat' and damageCombatId(name) <= 0 and damageSkillAvailable(name)
end

function serverAutoskillHandles(kind, name, command)
    return config.huntUseServerAutoskill and kind == 'combat'
        and ((type(command) == 'string' and command:lower():find('/doability', 1, true) ~= nil)
            or isHuntMeleeSkill(kind, name))
end

function huntSkillPositionOkay(name)
    local skill = tonumber(name) and damageSkillName(tonumber(name)) or name
    if skill:lower() ~= 'backstab' then return true end
    local facing = tonumber(safeCall(function() return mq.TLO.Target.Heading.DegreesCCW() end, nil))
    local bearing = tonumber(safeCall(function() return mq.TLO.Target.HeadingTo.DegreesCCW() end, nil))
    if not facing or not bearing then return false end
    local difference = math.abs(facing - bearing) % 360
    return math.min(difference, 360 - difference) <= 45
end

function getOffensiveActionTarget()
    local targetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    if targetId <= 0 then return nil end
    local targetType = safeCall(function() return mq.TLO.Target.Type() end, '') or ''
    if targetType ~= 'NPC' then return nil end
    local hp, displayHp = huntNpcHealth(mq.TLO.Target)
    if not hp then return nil end
    local distance = tonumber(safeCall(function() return mq.TLO.Target.Distance3D() end, nil)
        or safeCall(function() return mq.TLO.Target.Distance() end, 0)
        or 0) or 0
    local name = safeCall(function() return mq.TLO.Target.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Target.Name() end, '')
        or ''
    local maxRange = tonumber(safeCall(function() return mq.TLO.Target.MaxRangeTo() end, nil))
    return {
        id = targetId,
        name = name,
        hp = hp,
        displayHp = displayHp,
        level = tonumber(safeCall(function() return mq.TLO.Target.Level() end, 0) or 0) or 0,
        distance = distance,
        type = targetType,
        x = tonumber(safeCall(function() return mq.TLO.Target.X() end, 0) or 0) or 0,
        y = tonumber(safeCall(function() return mq.TLO.Target.Y() end, 0) or 0) or 0,
        z = tonumber(safeCall(function() return mq.TLO.Target.Z() end, 0) or 0) or 0,
        maxRange = maxRange,
        runner = huntTargetIsRunning(targetId, hp),
    }
end

function tryHuntMeleeSkill(targetId, isAssist)
    local modeAllowed = isAssist
        and (config.droidAssistEnabled and config.droidAssistCombatEnabled and config.droidAssistCastDamage)
        or (config.huntEnabled and config.huntMelee and config.huntCastDamageSpells and huntPullsAllowTarget(targetId))
    if not modeAllowed or config.huntUseServerAutoskill or isCasting() or state.navInProgress then return end
    if not isAssist and state.huntDefenderId and state.huntDefenderId ~= targetId then return end
    local now = mq.gettime()
    if now - (state.huntLastSkillAttemptAt or -1000) < 350 then return end
    local target = isAssist and getOffensiveActionTarget() or getCurrentHuntTarget()
    if not huntMeleeTargetReady(target, targetId) then return end

    for _, entry in ipairs(config.huntDamageSpells or {}) do
        if type(entry) == 'table' and entry.enabled ~= false then
            local kind = damageEntryKind(entry)
            local name = damageEntryName(entry)
            if isHuntMeleeSkill(kind, name) and damageSkillReady(name) and huntSkillPositionOkay(name) then
                local key = damageCooldownKey(kind, name)
                local cooldown = tonumber(entry.cooldownSec) or 0
                local last = state.huntSpellLastCast[key]
                local effect = damageEntryTargetEffect(entry)
                if (target.runner or target.hp >= (tonumber(entry.minTargetHp) or 10))
                    and target.hp <= (tonumber(entry.maxTargetHp) or 100)
                    and (not last or now - last >= cooldown * 1000)
                    and (effect == '' or not targetHasEffect(effect, targetId)) then
                    local command = damageAbilityCommand(kind, name, damageEntryCommand(entry))
                    if hasSpell(command) then
                        state.huntLastSkillAttemptAt = now
                        state.huntSpellLastCast[key] = now
                        mq.cmd(command)
                        recordDroidBotOffense('skill', name, targetId)
                        bumpMetric('damageCasts')
                        setMetric('lastSpellCast', 'Skill: ' .. name)
                        return
                    end
                end
            end
        end
    end
end

function huntImmunityTargetKey(target)
    local zone = tonumber(safeCall(function() return mq.TLO.Zone.ID() end, 0)) or 0
    local instance = tonumber(safeCall(function() return mq.TLO.Me.Instance() end, 0)) or 0
    return string.format('%d:%d:%d:%s', zone, instance, target.id, tostring(target.name or ''))
end

function huntSpellIsImmune(target, spellKey)
    local allTargets = state.huntSpellImmunities
    if not allTargets then return false end
    local key = huntImmunityTargetKey(target)
    local record = allTargets[key]
    if not record then return false end
    if record.expires <= os.time() then
        allTargets[key] = nil
        return false
    end
    return record.spells[spellKey] == true
end

function rememberHuntSpellImmunity(target, spellKey)
    local allTargets = state.huntSpellImmunities or {}
    state.huntSpellImmunities = allTargets
    local now = os.time()
    for key, record in pairs(allTargets) do
        if record.expires <= now then allTargets[key] = nil end
    end
    local key = huntImmunityTargetKey(target)
    local record = allTargets[key] or {spells = {}}
    record.spells[spellKey] = true
    record.expires = now + 120
    allTargets[key] = record
end

function huntDamageEntryMatchesHP(entry, target)
    local hp = tonumber(target.hp) or 0
    if hp <= 0 then return false end
    if not target.runner and hp <= (tonumber(config.huntNukeStopMobHpPct) or 0) then return false end
    if not entry then return true end
    if entry.enabled == false then return false end
    return hp <= (tonumber(entry.maxTargetHp) or 100)
        and (target.runner or hp >= (tonumber(entry.minTargetHp) or 10))
end

function huntDamageManaAllowed(entry, mana)
    local minimum = math.max(tonumber(config.huntMinManaPct) or 0, tonumber(entry and entry.minManaPct) or 0)
    if mana == nil then mana = tonumber(safeCall(function() return mq.TLO.Me.PctMana() end, nil)) end
    return minimum <= 0 or (mana ~= nil and mana >= minimum)
end

local function nextHuntDamageSpell(target, forceEnabled)
    if not forceEnabled and not config.huntCastDamageSpells then return nil end
    if not config.huntDamageSpells or #config.huntDamageSpells == 0 then return nil end

    target = target or getCurrentHuntTarget()
    if not target then return nil end

    if not huntDamageEntryMatchesHP(nil, target) or huntOffenseYieldsToHealing() then return nil end

    local mana = tonumber(safeCall(function() return mq.TLO.Me.PctMana() end, nil)) or -1

    local count = #config.huntDamageSpells
    local start = tonumber(state.huntDamageIndex or 1) or 1
    if start < 1 or start > count then start = 1 end

    for offset = 0, count - 1 do
        local idx = ((start + offset - 1) % count) + 1
        local entry = config.huntDamageSpells[idx]
        if type(entry) == 'table' and entry.enabled ~= false then
            local kind = damageEntryKind(entry)
            local name = damageEntryName(entry)
            if hasSpell(name) then
                local cooldown = tonumber(entry.cooldownSec or 0) or 0
                local cooldownKey = damageCooldownKey(kind, name)
                local lastCast = state.huntSpellLastCast[cooldownKey]
                local command = damageEntryCommand(entry)
                local targetEffect = damageEntryTargetEffect(entry)

                local hpOk     = huntDamageEntryMatchesHP(entry, target)
                local cdOk     = (not lastCast or mq.gettime() - lastCast >= cooldown * 1000)
                local failOk   = huntSpellFailureCooldownReady(cooldownKey) and not huntSpellIsImmune(target, cooldownKey)
                local effectOk = targetEffect == '' or not targetHasEffect(targetEffect, target.id)

                local usable
                local meleeHandlesSkill = (config.huntEnabled and config.huntMelee)
                    or (config.droidAssistEnabled and config.droidAssistCombatEnabled and config.droidAssistCastDamage)
                if kind == 'item' then
                    -- Item clickies do not consume mana; just require the item to
                    -- be available and any exposed reuse timer must be ready.
                    usable = hpOk and cdOk and failOk and effectOk and damageItemReady(name)
                elseif kind == 'aa' then
                    usable = hpOk and cdOk and failOk and effectOk and damageAAReady(name, command)
                elseif kind == 'combat' then
                    usable = hpOk and cdOk and failOk and effectOk and not serverAutoskillHandles(kind, name, command)
                        and damageCombatReady(name, command) and (not meleeHandlesSkill or not isHuntMeleeSkill(kind, name))
                        and (not target.runner or huntMeleeTargetReady(target, target.id))
                else
                    usable = hpOk and cdOk and failOk and effectOk
                        and huntDamageSpellReady(name)
                        and huntDamageManaAllowed(entry, mana)
                        and hasEnoughManaForSpell(name)
                        and huntSpellInRange(name, target)
                end

                if usable then
                    state.huntDamageIndex = (idx % count) + 1
                    return name, kind, command, targetEffect, entry
                end
            end
        end
    end

    return nil
end

local function castHuntDamageSpell(name, kind, targetId, command, targetEffect, entry, modeOpts)
    local isManual = type(modeOpts) == 'table' and modeOpts.manual == true
    local isAssist = type(modeOpts) == 'table' and modeOpts.assist == true
    local useHuntTarget = config.huntEnabled and not isManual and not isAssist
    local function readTarget()
        return useHuntTarget and getCurrentHuntTarget() or getOffensiveActionTarget()
    end
    local function resumeMelee(id)
        if config.huntEnabled then ensureHuntMeleeOnTarget(id) end
    end

    kind     = normalizeDamageKind(kind)
    if (not isManual and serverAutoskillHandles(kind, name, command)) or huntOffenseYieldsToHealing() then return end
    if kind == 'spell' and not huntDamageManaAllowed(entry) then return end
    targetId = tonumber(targetId or 0) or 0
    if not huntActionTargetMatches(targetId) then return end
    if useHuntTarget and (not huntPullsAllowTarget(targetId)
        or (state.huntDefenderId and state.huntDefenderId ~= targetId)) then return end
    targetEffect = trim(targetEffect or '')
    local cooldownKey = damageCooldownKey(kind, name)

    if not config.ratQuestCastWhileMoving and config.huntEnabled and tonumber(mq.TLO.Target.ID()) == targetId
        and huntTargetIsRunning(targetId, huntNpcHealth(mq.TLO.Target) or 0) then
        releaseHuntStick()
        maintainHuntMQ2Melee(nil)
    end
    local stoppedStick = false
    if not config.ratQuestCastWhileMoving and kind == 'spell' and not canCast() and not isCasting()
        and (state.huntStickTargetId == targetId or state.droidAssistStickTargetId == targetId)
        and huntDamageSpellReady(name) and hasEnoughManaForSpell(name) then
        local target = readTarget()
        if target and (isManual or huntDamageEntryMatchesHP(entry, target)) and huntSpellInRange(name, target) then
            if state.huntStickTargetId == targetId then releaseHuntStick() end
            if state.droidAssistStickTargetId == targetId then releaseDroidAssistStick() end
            stoppedStick = true
            mq.delay(150, canCast)
        end
    end
    if not canCast() then
        resumeMelee(targetId)
        return
    end

    if kind == 'spell' then
        if not huntDamageSpellReady(name) then
            resumeMelee(targetId)
            return
        end
        if not hasEnoughManaForSpell(name) then
            bumpMetric('damageCastFails')
            markHuntSpellFailed(cooldownKey, string.format('Melee only: not enough mana for %s', name))
            resumeMelee(targetId)
            return
        end
    elseif kind == 'item' then
        if not damageItemReady(name) then
            resumeMelee(targetId)
            return
        end
    elseif kind == 'aa' then
        if not damageAAReady(name, command) then
            bumpMetric('damageCastFails')
            markHuntSpellFailed(cooldownKey, string.format('Melee only: AA %s not ready', name))
            resumeMelee(targetId)
            return
        end
    elseif kind == 'combat' then
        if not damageCombatReady(name, command) then
            bumpMetric('damageCastFails')
            markHuntSpellFailed(cooldownKey, string.format('Melee only: combat ability %s not ready', name))
            resumeMelee(targetId)
            return
        end
    end

    ensureStandingForHunt()

    if not huntActionTargetMatches(targetId) then return end

    local target = readTarget()
    if not target then
        resumeMelee(targetId)
        return
    end
    if not isManual and not huntDamageEntryMatchesHP(entry, target) then return end
    if not isManual and huntSpellIsImmune(target, cooldownKey) then return end

    if not isManual and targetEffect ~= '' and targetHasEffect(targetEffect, target.id) then
        if config.huntEnabled then
            state.huntStatus = string.format('Skipping %s; %s already on %s', name, targetEffect, target.name or 'target')
        end
        resumeMelee(target.id)
        return
    end

    if state.pendingNavRoute or (kind == 'spell' and not huntSpellInRange(name, target)) then return end

    -- Make sure melee is on before the cast attempt. If the cast fails to start
    -- because of mana or target problems, we immediately resume melee below.
    if target.runner then
        if kind == 'combat' and not huntMeleeTargetReady(target, targetId) then return end
    elseif not stoppedStick then
        resumeMelee(target.id)
    end
    local stillAllowed = config.huntEnabled or isManual or (isAssist and config.droidAssistEnabled)
    if not state.running or not stillAllowed or state.navInProgress
        or tonumber(mq.TLO.Target.ID()) ~= target.id then return end

    local verb = 'Casting'
    if kind == 'item' then verb = 'Clicking'
    elseif kind == 'aa' then verb = 'Using AA'
    elseif kind == 'combat' then verb = 'Using combat'
    end
    if config.huntEnabled then
        state.huntStatus = string.format('%s %s on %s', verb, name, target.name or 'target')
    elseif isAssist then
        state.droidAssistStatus = string.format('%s %s on %s.', verb, name, target.name or 'target')
    end
    local castStarted = false
    local castResult
    local instantUsed = false
    local attempted = false
    state.offensiveCastAllowNonHunt = isManual or isAssist
    withRGPaused(function()
        if tonumber(mq.TLO.Target.ID()) ~= target.id or huntOffenseYieldsToHealing() then return end
        if kind == 'spell' then
            local current = readTarget()
            if not canCast() or not current or current.id ~= target.id
                or (not isManual and not huntDamageEntryMatchesHP(entry, current))
                or not huntDamageManaAllowed(entry) or not huntDamageSpellReady(name)
                or not hasEnoughManaForSpell(name) or not huntSpellInRange(name, current) then return end
        end
        attempted = true
        markCooldown('hunt_damage_global')
        if kind == 'item' then
            local item = carriedItemByName(name)
            if not item then return end
            local function timerReady()
                return safeCall(function() return item.TimerReady() end, nil)
            end
            local ready = timerReady()
            if ready == false then return end
            castStarted, castResult = waitForOffensiveCast(target.id, nil, nil, function()
                mq2castItem(name, true)
                recordDroidBotOffense('item', name, target.id)
            end, ready == true and timerReady or nil)
        elseif kind == 'spell' then
            castStarted, castResult = waitForHuntDamageSpell(name, target.id)
        else
            local cmd = damageAbilityCommand(kind, name, command)
            if hasSpell(cmd) then
                mq.cmd(cmd)
                recordDroidBotOffense(kind, name, target.id)
                mq.delay(250)
                instantUsed = true
            end
        end
    end)
    state.offensiveCastAllowNonHunt = nil

    if not attempted then return end

    if not castStarted and not instantUsed then
        bumpMetric('damageCastFails')
        if castResult == 'fizzled' or castResult == 'interrupted' then
            state.lastAlert.hunt_damage_global = nil
        elseif castResult == 'immune' then
            rememberHuntSpellImmunity(target, cooldownKey)
            state.lastAlert.hunt_damage_global = nil
        elseif castResult == 'resisted' then
            state.huntSpellLastCast[cooldownKey] = mq.gettime()
        elseif castResult == 'did not start' or castResult == 'timed out' or castResult == nil then
            markHuntSpellFailed(cooldownKey)
        end
        echoStatus('info', 'Offensive cast %s: %s.', name, castResult or 'did not start')
        if castResult == 'new attacker' or castResult == 'emergency heal' or castResult == 'emergency feign' then
            state.lastScan = 0
        else
            resumeMelee(target.id)
        end
        return
    end

    state.huntSpellLastCast[cooldownKey] = mq.gettime()
    bumpMetric('damageCasts')
    setMetric('lastSpellCast', string.format('%s: %s', damageKindLabel(kind), name))
    resumeMelee(target.id)
end

-- ============================================================
-- VENDOR SELL
-- Reads the main-inventory bag slots, mirrors them in the UI, watches the
-- free-slot count across the bags you selected, and when they get full it uses
-- the "Bazaar and Back" AA (/alt activate 331) to go sell at a vendor, clicks
-- the server's custom Sell All button, then uses the AA again to return.
-- ============================================================

-- Read one main-inventory bag slot (e.g. 23..34). Returns a table describing
-- the bag, or nil if that slot holds no container.
local function readBagSlot(slot)
    slot = tonumber(slot or 0) or 0
    if slot <= 0 then return nil end

    local inv = safeCall(function() return mq.TLO.Me.Inventory(slot) end, nil)
    if not inv then return nil end
    if not safeCall(function() return inv.ID() end, nil) then return nil end

    -- Container() is the number of slots the bag has. 0/nil means it is a normal
    -- item (not a container), so it is not a usable bag for selling overflow.
    local capacity = tonumber(safeCall(function() return inv.Container() end, 0) or 0) or 0
    if capacity <= 0 then return nil end

    local name = safeCall(function() return inv.Name() end, nil)
        or safeCall(function() return inv.ItemName() end, '')
        or ('Bag ' .. tostring(slot))

    -- Items() is how many items are currently inside the container.
    local used = tonumber(safeCall(function() return inv.Items() end, nil) or -1) or -1
    if used < 0 then
        -- Fallback: count occupied sub-slots one by one for builds without Items().
        used = 0
        for i = 1, capacity do
            local occupied = safeCall(function() return inv.Item(i)() end, false)
            if occupied then used = used + 1 end
        end
    end
    if used > capacity then used = capacity end

    return {
        slot     = slot,
        name     = name,
        capacity = capacity,
        used     = used,
        free     = math.max(0, capacity - used),
    }
end

-- Scan all configured main-inventory bag slots. Returns an ordered array of bag
-- info tables (one per slot that actually holds a container).
local function scanBags()
    local first = tonumber(config.bagVendorFirstPackSlot or 23) or 23
    local count = tonumber(config.bagVendorPackSlotCount or 12) or 12
    if count < 1 then count = 1 end

    local bags = {}
    for offset = 0, count - 1 do
        local bag = readBagSlot(first + offset)
        if bag then table.insert(bags, bag) end
    end
    return bags
end

local function bagIsSelected(slot)
    slot = tonumber(slot or 0) or 0
    if slot <= 0 then return false end
    return config.bagVendorSelectedSlots[slot] == true
end

local function setBagSelected(slot, selected)
    slot = tonumber(slot or 0) or 0
    if slot <= 0 then return end
    if selected then
        config.bagVendorSelectedSlots[slot] = true
    else
        config.bagVendorSelectedSlots[slot] = nil
    end
    markConfigDirty()
end

-- Free/total slot counts across only the bags the user selected for selling.
local function selectedBagSlotTotals(bags)
    bags = bags or scanBags()
    local free, total, selectedCount = 0, 0, 0
    for _, bag in ipairs(bags) do
        if bagIsSelected(bag.slot) then
            free = free + (tonumber(bag.free or 0) or 0)
            total = total + (tonumber(bag.capacity or 0) or 0)
            selectedCount = selectedCount + 1
        end
    end
    return free, total, selectedCount
end

function currentZoneId()
    return tonumber(safeCall(function() return mq.TLO.Zone.ID() end, 0) or 0) or 0
end

-- RatQuest has no wait on Bazaar and Back, and the client's ready flag can say otherwise.
function bazaarAABlocked()
    return not DROID_RATQUEST_RETURN
        and safeCall(function() return mq.TLO.Me.AltAbilityReady('Bazaar and Back')() end, nil) == false
end

-- Seconds remaining before /alt activate 331 may be used again, per the local
-- cooldown we enforce (the server has a real 2-minute timer on it).
local function bagVendorAACooldownRemaining()
    if DROID_RATQUEST_RETURN then return 0 end
    local cd = tonumber(config.bagVendorAACooldownSec or 120) or 120
    cd = cd + (tonumber(config.bagVendorAACooldownBufferSec or 0) or 0)
    local elapsed = os.time() - (tonumber(state.bagVendorLastAAUse or 0) or 0)
    local remaining = cd - elapsed
    if remaining < 0 then remaining = 0 end
    return remaining
end

-- Resolve the "Bazaar and Back" AA command. Prefers the configured /alt activate
-- string; you can leave it as-is for ID 331.
local function resolveBagVendorAACmd()
    local cmd = trim(config.bagVendorReturnAA or '')
    if cmd ~= '' then return cmd end
    return '/alt activate 331'
end

local function bagVendorAAReady()
    if bagVendorAACooldownRemaining() > 0 then return false end
    local cmd = resolveBagVendorAACmd():lower()
    if cmd:match('^/alt%s+act%s+331$') or cmd:match('^/alt%s+activate%s+331$') then
        if bazaarAABlocked() then
            return false
        end
    end
    return true
end

-- Fire the Bazaar-and-Back AA and wait for the zone load to settle. Honors the
-- 2-minute cooldown; returns true if we actually activated it.
function currentZoneKey()
    local zone = currentZoneId()
    if zone <= 0 then return nil end
    local instance = tonumber(safeCall(function() return mq.TLO.Me.Instance() end, 0)) or 0
    return string.format('%d:%d', zone, instance)
end

local function useBagVendorAA(reason, onResult)
    if not bagVendorAAReady() then
        state.bagVendorStatus = string.format('Waiting on AA cooldown (%ds)...', bagVendorAACooldownRemaining())
        return false
    end

    local cmd = resolveBagVendorAACmd()
    local zoneKey = currentZoneKey()
    if not hasSpell(cmd) or not zoneKey then return false end
    state.bagVendorStatus = reason
    state.bagVendorTravel = {
        from = zoneKey,
        activatedAt = os.time(),
        deadline = mq.gettime() + 8000,
        onResult = onResult,
    }
    mq.cmd(cmd)
    return true
end

function pollBagVendorTravel(zoning, ready)
    local travel = state.bagVendorTravel
    if not travel then return end
    local now = mq.gettime()
    local zoneKey = ready and currentZoneKey() or nil

    if not travel.started and (zoning or (zoneKey and zoneKey ~= travel.from)) then
        travel.started = true
        state.bagVendorLastAAUse = travel.activatedAt
        travel.deadline = now + 45000
    end

    local arrived = travel.started and zoneKey and zoneKey ~= travel.from
    if arrived then
        if travel.destination ~= zoneKey then
            travel.destination = zoneKey
            travel.settleUntil = now + (tonumber(config.bagVendorPostWarpWaitMs) or 5000)
        end
        if now < travel.settleUntil then return end
    elseif now < travel.deadline then
        return
    end

    -- Wait for the client to be ready before any completion handler touches the game.
    if not ready then return end
    state.bagVendorTravel = nil
    if arrived then
        travel.onResult(true)
    else
        local reason = travel.started and 'Zone transition could not be confirmed.' or 'Bazaar-and-Back did not start zoning.'
        travel.onResult(false, reason)
    end
end

local function merchantWindowOpen()
    local win = config.bagVendorMerchantWindow or 'MerchantWnd'
    return safeCall(function() return mq.TLO.Window(win).Open() end, false) == true
end

function bagVendorSaleCanContinue(trip, vendorId)
    if not state.running or not trip or (not trip.manual and not config.bagVendorEnabled)
        or mq.TLO.Me.Zoning() or isDroidBotFeigning() or currentZoneKey() ~= trip.vendorZone then return false end
    if vendorId and tonumber(mq.TLO.Target.ID()) ~= vendorId then return false end
    preemptiveHealScan()
    return not mq.TLO.Me.Combat() and not healIsPending() and next(huntAggroIds()) == nil
end

local function targetAndApproachVendor(trip)
    local vendor = trim(config.bagVendorVendorName or '')
    if vendor == '' then
        state.bagVendorStatus = 'No vendor name configured.'
        return false
    end

    local targetCmd = (config.bagVendorTargetCmd or '/target npc "{vendor}"'):gsub('{vendor}', vendor)
    state.bagVendorStatus = string.format('Targeting vendor %s...', vendor)
    mq.cmd(targetCmd)
    mq.delay(1500, function()
        if not bagVendorSaleCanContinue(trip) then return true end
        local tn = safeCall(function() return mq.TLO.Target.CleanName() end, '') or ''
        return tn ~= '' and tn:lower():find(vendor:lower(), 1, true) ~= nil
    end)
    if not bagVendorSaleCanContinue(trip) then return false end

    local tn = safeCall(function() return mq.TLO.Target.CleanName() end, '') or ''
    if tn == '' or not tn:lower():find(vendor:lower(), 1, true) then
        state.bagVendorStatus = string.format('Could not target %s in this zone.', vendor)
        mq.cmdf('/echo \ay[Droid Bot]\ax Vendor Sell: could not target %s.', vendor)
        return false
    end

    local targetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    local warpCmd = trim(config.bagVendorWarpToVendorCmd or '')
    if targetId > 0 and (selectedMovementMode() == 'nav' or warpCmd ~= '') then
        state.bagVendorStatus = string.format('Moving to %s with %s...', vendor, movementModeLabel(selectedMovementMode()))
        if not moveToTargetByMode(targetId, vendor, {
            rwarpCmd = warpCmd,
            distance = config.navStopDistance or 12,
            settleMs = 1500,
            keepGoing = function()
                return bagVendorSaleCanContinue(trip, targetId), 'Navigation cancelled: vendor approach interrupted.'
            end,
            status = string.format('Moving to %s with %s...', vendor, movementModeLabel(selectedMovementMode())),
        }) then
            state.bagVendorStatus = string.format('Could not move to %s.', vendor)
            return false
        end
    end
    if targetId <= 0 or not bagVendorSaleCanContinue(trip, targetId) then return false end
    return targetId
end

local function openVendorMerchant(trip, vendorId)
    local waitMs = tonumber(config.bagVendorMerchantOpenWaitMs) or 8000
    for attempt = 1, 2 do
        if not bagVendorSaleCanContinue(trip, vendorId) then return false end
        if merchantWindowOpen() then return vendorId end
        state.bagVendorStatus = 'Opening merchant...'
        trip.openingMerchant = true
        mq.cmd('/click right target')
        mq.delay(waitMs, function()
            return merchantWindowOpen() or not bagVendorSaleCanContinue(trip, vendorId)
        end)
        if not bagVendorSaleCanContinue(trip, vendorId) then return false end
        if merchantWindowOpen() then return vendorId end
        if attempt == 1 then
            vendorId = targetAndApproachVendor(trip)
            if not vendorId then return false end
        end
    end
    return false
end

local function sellWindowOpen()
    local win = config.bagVendorSellWindow or 'LargeDialogWindow'
    return safeCall(function() return mq.TLO.Window(win).Open() end, false) == true
end

-- Fire the server's "sell everything" action. On this server, opening the
-- merchant pops a LargeDialogWindow whose Yes button (LDW_YesButton) sells all
-- bag contents to the vendor, so we just /notify that button.
local function clickSellAll(canConfirm)
    local sellWin = trim(config.bagVendorSellWindow or '')
    local control = trim(config.bagVendorSellControl or '')
    local notifyMsg = trim(config.bagVendorSellNotify or 'leftmouseup')
    if sellWin == '' or control == '' then
        state.bagVendorStatus = 'No sell window/button configured.'
        mq.cmd('/echo \ay[Droid Bot]\ax Vendor Sell: set the sell window and button in the Vendor Sell tab.')
        return false
    end

    -- Give the sell/confirm window a moment to appear after the merchant opens.
    if not sellWindowOpen() then
        mq.delay(2000, function() return sellWindowOpen() or (canConfirm ~= nil and not canConfirm()) end)
    end
    if not sellWindowOpen() then
        state.bagVendorStatus = 'Sale skipped: confirm window did not open.'
        return false
    end

    if canConfirm and not canConfirm() then
        state.bagVendorStatus = 'Sale cancelled before confirmation.'
        return false
    end
    state.bagVendorStatus = 'Selling bags to vendor...'
    mq.cmdf('/notify %s %s %s', sellWin, control, notifyMsg)
    -- The sell takes a few seconds to process every item in the bags.
    mq.delay(tonumber(config.bagVendorPostSellWaitMs or 4000) or 4000)
    return true
end

local function closeVendorMerchant()
    if not merchantWindowOpen() then return end
    local win = config.bagVendorMerchantWindow or 'MerchantWnd'
    -- Most merchant windows close with a DoClose notify; fall back to /keypress.
    mq.cmdf('/notify %s DoneButton leftmouseup', win)
    mq.delay(500)
    if merchantWindowOpen() then
        safeCall(function() mq.TLO.Window(win).DoClose() end, nil)
        mq.delay(500)
    end
end

-- Manual test helper: fire the sell (Yes) notify right now so you can confirm
-- the window/button names work. Open the vendor first so the dialog is up.
local function bagVendorTestSellClick()
    local sellWin = trim(config.bagVendorSellWindow or '')
    local control = trim(config.bagVendorSellControl or '')
    if sellWin == '' or control == '' then
        mq.cmd('/echo \ay[Droid Bot]\ax Vendor Sell test: configure the sell window and button first.')
        return
    end
    if not sellWindowOpen() and not merchantWindowOpen() then
        mq.cmd('/echo \ay[Droid Bot]\ax Vendor Sell test: no merchant/sell window open. Open the vendor first.')
        return
    end
    if clickSellAll() then
        mq.cmd('/echo \ag[Droid Bot]\ax Vendor Sell test: sent sell command.')
    end
end

function finishBagVendorTrip(returnedHome)
    local trip = state.bagVendorTrip
    if not trip then return end
    if trip.huntWasOn and returnedHome and state.running and (trip.manual or config.bagVendorEnabled)
        and config.bagVendorResumeHuntAfterSell and config.botMode == 'Hunt' then
        state.huntStartZoneId = currentZoneId()
        config.huntEnabled = true
        resetHuntCombatMonitor()
        state.huntStatus = 'Resumed after vendor trip.'
    elseif trip.huntWasOn and not returnedHome then
        config.huntEnabled = false
        state.huntStatus = 'Paused after Vendor Sell; original zone was not confirmed.'
    end
    state.bagVendorTrip = nil
    state.bagVendorBusy = false
end

function advanceBagVendorReturn()
    local trip = state.bagVendorTrip
    if not trip or not trip.returnPending then return end
    if state.bagVendorTravel then return end
    local zoneKey = currentZoneKey()
    if zoneKey and zoneKey == trip.origin then
        state.bagVendorStatus = trip.result .. ' Back in original zone.'
        finishBagVendorTrip(true)
        return
    end
    if not zoneKey then return end
    if zoneKey ~= trip.vendorZone then
        state.bagVendorStatus = trip.result .. ' Return cancelled after leaving the vendor zone.'
        finishBagVendorTrip(false)
        return
    end

    local remaining = bagVendorAACooldownRemaining()
    if remaining > 0 then
        state.bagVendorStatus = string.format('%s Return in %ds.', trip.result, remaining)
        return
    end
    if isCasting() then return end

    local function recordReturn(arrived, reason)
        local returned = arrived and currentZoneKey() == trip.origin
        local status = returned and 'Back in original zone.' or (reason or 'Original zone or instance could not be confirmed.')
        state.bagVendorStatus = trip.result .. ' ' .. status
        finishBagVendorTrip(returned)
    end
    if not useBagVendorAA('Returning to original zone...', recordReturn) then
        recordReturn(false, state.bagVendorStatus)
    end
end

function recordBagVendorSale(trip, status)
    state.bagVendorTrips = (tonumber(state.bagVendorTrips or 0) or 0) + 1
    state.bagVendorLastTripTime = os.time()
    bumpMetric('bagVendorTrips')
    trip.sold = true
    state.bagVendorStatus = status
end

function sellArmariumBagItems(trip)
    local function canSell()
        return merchantWindowOpen() and bagVendorSaleCanContinue(trip)
            and epicCursorId() <= 0 and not epicWindowOpen('ConfirmationDialogBox')
            and not epicWindowOpen('QuantityWnd') and not sellWindowOpen()
    end
    local packBase = tonumber(safeCall(function() return mq.TLO.InvSlot('pack1').ID() end, nil))
    if not packBase then
        state.bagVendorStatus = 'Cannot identify the inventory pack slots.'
        return
    end

    local sold, skipped = 0, 0
    for _, bag in ipairs(scanBags()) do
        if bagIsSelected(bag.slot) and bag.used > 0 and canSell() then
            local pack = 'pack' .. (bag.slot - packBase + 1)
            local wasOpen = epicWindowOpen(pack)
            if not wasOpen then
                mq.cmdf('/nomodkey /itemnotify %s rightmouseup', pack)
                mq.delay(1200, function() return epicWindowOpen(pack) or not canSell() end)
            end
            if epicWindowOpen(pack) then
                for sub = 1, bag.capacity do
                    if not canSell() or not bagIsSelected(bag.slot) then break end
                    local function item()
                        return mq.TLO.Me.Inventory(bag.slot).Item(sub)
                    end
                    local stack = safeCall(function()
                        local entry = item()
                        local entryId = tonumber(entry.ID())
                        if entryId and entryId > 0 and entry.NoDrop() == false
                            and (tonumber(entry.Container()) or 0) == 0 then
                            return {id = entryId, quantity = math.max(1, tonumber(entry.Stack()) or 1)}
                        end
                    end, nil)
                    if stack then
                        local id, qty = stack.id, stack.quantity
                        local function selected()
                            return safeCall(function()
                                local entry = mq.TLO.Merchant.SelectedItem
                                return tonumber(entry.ID()) == id and tonumber(entry.ItemSlot()) == bag.slot
                                    and tonumber(entry.ItemSlot2()) == sub - 1
                            end, false) == true
                        end
                        if not selected() then
                            mq.cmdf('/nomodkey /itemnotify in %s %d leftmouseup', pack, sub)
                            mq.delay(700, function() return selected() or not canSell() end)
                        end
                        local enabled = safeCall(function()
                            return mq.TLO.Window(config.bagVendorMerchantWindow or 'MerchantWnd').Child('MW_Sell_Button').Enabled()
                        end, false)
                        if canSell() and selected() and enabled == true
                            and tonumber(safeCall(function() return item().ID() end, nil)) == id then
                            local function saleChanged()
                                return safeCall(function()
                                    local entry = item()
                                    return tonumber(entry.ID()) ~= id or (tonumber(entry.Stack()) or 1) < qty
                                end, false) == true
                            end
                            state.bagVendorStatus = 'Selling items from selected bags.'
                            mq.TLO.Merchant.Sell(tostring(qty))()
                            mq.delay(1500, function() return saleChanged() or not canSell() end)
                            if saleChanged() then sold = sold + 1 else skipped = skipped + 1 end
                        else
                            skipped = skipped + 1
                        end
                    end
                end
            end
            if not wasOpen and epicWindowOpen(pack) and epicCursorId() <= 0 and not mq.TLO.Me.Zoning() then
                mq.cmdf('/nomodkey /itemnotify %s rightmouseup', pack)
            end
        end
    end
    if sold > 0 then
        recordBagVendorSale(trip, string.format('Sold from %d bag slot%s%s.', sold, sold == 1 and '' or 's',
            skipped > 0 and string.format(' (%d unconfirmed)', skipped) or ''))
    elseif epicCursorId() > 0 then
        state.bagVendorStatus = 'Sale interrupted by an item on the cursor.'
    elseif not canSell() then
        state.bagVendorStatus = 'Sale interrupted before an item was sold.'
    else
        state.bagVendorStatus = 'No items could be sold from the selected bags.'
    end
end

function sellWatchedBags(trip, vendorId)
    local function canConfirm()
        return merchantWindowOpen() and bagVendorSaleCanContinue(trip, vendorId)
    end
    local freeBefore = selectedBagSlotTotals(scanBags())
    if not clickSellAll(canConfirm) then return end
    local freeAfter = selectedBagSlotTotals(scanBags())
    if freeAfter <= freeBefore then
        state.bagVendorStatus = 'Sale unconfirmed: no watched slots were freed.'
        return
    end
    recordBagVendorSale(trip, 'Sold.')
end

function runArmariumVendorSale(origin, manual)
    if (tonumber(safeCall(function() return mq.TLO.FindItemCount('=Armarium')() end, 0)) or 0) <= 0 then
        state.bagVendorStatus = 'Vendor Sell needs an Armarium in your inventory.'
        state.bagVendorRetryAt = mq.gettime() + 60000
        return
    end
    if merchantWindowOpen() or sellWindowOpen() then
        state.bagVendorStatus = 'Sale waiting for the existing merchant or confirmation window to close.'
        state.bagVendorRetryAt = mq.gettime() + 5000
        return
    end

    state.bagVendorBusy = true
    local sale = {vendorZone = origin, manual = manual}
    local requested = false
    local ok, err = pcall(function()
        if not bagVendorSaleCanContinue(sale) then
            state.bagVendorStatus = 'Armarium sale interrupted before opening the merchant.'
            return
        end
        state.bagVendorStatus = 'Opening the Armarium merchant.'
        requested = true
        -- This is the RatQuest chat command sent by the Dimensional Vault Merchant button.
        mq.cmd('/say #vault_merchant')
        mq.delay(tonumber(config.bagVendorMerchantOpenWaitMs) or 8000, function()
            return merchantWindowOpen() or not bagVendorSaleCanContinue(sale)
        end)
        if not bagVendorSaleCanContinue(sale) then
            state.bagVendorStatus = 'Armarium sale interrupted.'
        elseif not merchantWindowOpen() then
            state.bagVendorStatus = 'The Armarium merchant did not open.'
        else
            sellArmariumBagItems(sale)
        end
    end)
    if requested and currentZoneKey() == origin then
        local closed, closeError = pcall(closeVendorMerchant)
        if ok and not closed then ok, err = false, closeError end
    end
    state.bagVendorBusy = false
    if not ok then
        state.bagVendorStatus = 'Armarium sale error.'
        echoStatus('error', 'Vendor Sell: %s', tostring(err))
    end
    if not sale.sold then state.bagVendorRetryAt = mq.gettime() + 60000 end
end

function completeBagVendorDeparture(arrived, reason)
    local trip = state.bagVendorTrip
    if not trip then return end
    if not arrived then
        state.bagVendorRetryAt = mq.gettime() + 30000
        state.bagVendorStatus = reason or 'Could not start vendor travel.'
        finishBagVendorTrip(currentZoneKey() == trip.origin)
        return
    end

    trip.vendorZone = currentZoneKey()
    trip.returnPending = true
    local ok, err = pcall(function()
        if not trip.manual and not config.bagVendorEnabled then
            state.bagVendorStatus = 'Sale skipped: Vendor Sell was disabled.'
            return
        end
        if merchantWindowOpen() or sellWindowOpen() then
            state.bagVendorStatus = 'Sale skipped: close the existing merchant or confirmation window.'
            return
        end
        local vendorId = targetAndApproachVendor(trip)
        if not vendorId then return end
        if merchantWindowOpen() or sellWindowOpen() then
            state.bagVendorStatus = 'Sale skipped: another merchant or confirmation window opened.'
            return
        end
        vendorId = openVendorMerchant(trip, vendorId)
        if not vendorId then
            state.bagVendorStatus = 'Sale skipped: merchant did not open or approach was interrupted.'
            return
        end
        sellWatchedBags(trip, vendorId)
    end)

    if trip.openingMerchant then closeVendorMerchant() end
    if not ok then
        state.bagVendorStatus = 'Sell trip error.'
        echoStatus('error', 'Vendor Sell: %s', tostring(err))
    end
    if not trip.sold then state.bagVendorRetryAt = mq.gettime() + 60000 end
    trip.result = state.bagVendorStatus
end

function bagVendorCanDepart()
    if state.mythicHunt and not state.ratQuestModules then
        state.bagVendorStatus = 'Sell trip waiting for Mythic Hunt to finish.'
        return false
    end
    if navigationActive() then
        state.bagVendorStatus = 'Sell trip waiting for navigation to finish.'
        return false
    end
    if mq.TLO.Me.Combat() or next(huntAggroIds()) ~= nil or healIsPending() then
        state.bagVendorStatus = 'Sell trip waiting for combat and healing to finish.'
        return false
    end
    return true
end

local function runBagVendorSellCycle(manual)
    if state.bagVendorBusy then
        state.bagVendorStatus = 'A vendor sale is already running.'
        return
    end
    if (not manual and not config.bagVendorEnabled) or not bagVendorCanDepart() then return end
    if not state.ratQuestModules and not bagVendorAAReady() then return end
    local free, _, selectedCount = selectedBagSlotTotals(scanBags())
    local threshold = tonumber(config.bagVendorFreeSlotThreshold) or 4
    if selectedCount == 0 or (not manual and free > threshold) then return end
    local origin = currentZoneKey()
    if not origin then
        state.bagVendorStatus = 'Sale waiting for the current zone to load.'
        return
    end
    if state.ratQuestModules then
        runArmariumVendorSale(origin, manual)
        return
    end
    state.bagVendorTrip = {origin = origin, huntWasOn = config.huntEnabled == true, manual = manual}
    state.bagVendorBusy = true

    if config.bagVendorPauseHuntWhileSelling and config.huntEnabled then
        config.huntEnabled = false
        mq.cmd('/attack off')
        resetHuntCombatMonitor()
    end

    if not useBagVendorAA('Returning to Bazaar to sell...', completeBagVendorDeparture) then
        completeBagVendorDeparture(false, state.bagVendorStatus)
    end
end

-- Periodic check: if Vendor Sell is enabled and the selected bags are almost
-- full, queue a sell trip. Skipped while one is already running or zoning.
local function checkBagVendor()
    advanceBagVendorReturn()
    if not config.bagVendorEnabled then return end
    if mq.gettime() < (state.bagVendorRetryAt or 0) then return end
    if state.bagVendorBusy then return end
    if mq.TLO.Me.Zoning() then return end
    local now = mq.gettime()
    if now < (state.bagVendorNextScanAt or 0) then return end
    state.bagVendorNextScanAt = now + 1500

    local bags = scanBags()
    local free, _, selectedCount = selectedBagSlotTotals(bags)
    if selectedCount == 0 then
        state.bagVendorStatus = 'No bags selected to watch.'
        return
    end

    local threshold = tonumber(config.bagVendorFreeSlotThreshold or 4) or 4
    if free <= threshold then
        if not bagVendorCanDepart() then return end
        if not state.ratQuestModules and not bagVendorAAReady() then
            state.bagVendorStatus = string.format('Bags full (%d free) - AA in %ds.', free, bagVendorAACooldownRemaining())
            return
        end
        state.bagVendorStatus = string.format('Bags full (%d free). Starting sell trip.', free)
        queueAction({ type = 'bagvendorsell' })
    else
        state.bagVendorStatus = string.format('Watching bags: %d free (trip at <= %d).', free, threshold)
    end
end

function actionBelongsToHunt(action)
    return action.reason == 'hunt' or action.type == 'huntengage'
        or (action.type == 'huntdamage' and not action.manual and not action.assist)
        or action.type == 'huntcontrol' or action.type == 'huntfind'
        or action.type == 'epicaction' or action.type == 'epiccorpseloot'
end

function dispatchAction(action)
    if not action.force and (action.type == 'self' or action.type == 'selfhealitem' or action.type == 'selfhealaction')
        and huntPrefersSeatedRecovery() then return end
    if actionBelongsToHunt(action) and not config.huntEnabled then return end
    if action.type == 'huntdamage' and action.assist and not config.droidAssistEnabled then return end
    if action.type == 'self' then
        castSelfHeal()
    elseif action.type == 'selfhealaction' then
        castSelfHealAction(action.entry or {
            kind = action.kind,
            spell = action.name,
            item = action.name,
            aa = action.name,
            ability = action.name,
            command = action.command,
            cooldownSec = action.cooldownSec,
        }, action.force == true)
    elseif action.type == 'selfhealitem' then
        castSelfHealItem(action.name, action.entry)
    elseif action.type == 'pet' then
        castPetHeal(action.force == true)
    elseif action.type == 'petbuff' then
        if not action.automatic or (config.autoPetBuff and routineBuffsAllowed()) then
            castPetBuff(action.name or action.spell, action.kind or 'spell', action.automatic)
        elseif config.autoPetBuff then
            state.lastPetBuffScan = 0
        end
    elseif action.type == 'playerbuff' then
        if not action.automatic or (config.autoPlayerBuff and routineBuffsAllowed()) then
            castPlayerBuff(action.name, action.kind, action.force, action.automatic)
        elseif config.autoPlayerBuff then
            state.lastPlayerBuffScan = 0
        end
    elseif action.type == 'summon' then
        castSummon(action.name, action.spell, action.automatic)
    elseif action.type == 'petattack' then
        petAttackTarget(action.targetId, action.targetName)
    elseif action.type == 'summoncompanion' then
        if not action.automatic or (petMaintenanceAllowed() and summonCompanionReady()
            and cooldownElapsed('summoncompanion', config.summonCompanionCooldownSec)) then
            useSummonCompanionAA()
        end
    elseif action.type == 'huntfind' then
        runManualHuntSearch()
    elseif action.type == 'huntengage' then
        huntEngageTarget(action.targetId, action.targetName, action.previousTargetId, action.defensive, action.expiresAt)
    elseif action.type == 'huntcontrol' then
        castHuntAddControl(action)
    elseif action.type == 'huntdamage' then
        castHuntDamageSpell(action.name, action.kind, action.targetId, action.command, action.targetEffect, action.entry,
            { manual = action.manual == true, assist = action.assist == true })
    elseif action.type == 'corpsecleanup' then
        checkCorpseCleanup(action.force or true)
    elseif action.type == 'petcommands' then
        sendConfiguredPetCommands(action.reason or 'manual', action.onlyEnabled ~= false, action.setIndex)
    elseif action.type == 'petcommand' then
        sendSinglePetCommand(action.command or '', action.echoIfEmpty ~= false)
    elseif action.type == 'advloot' then
        runAdvLoot(action.reason or 'manual', action.showWindow ~= false)
    elseif action.type == 'dexrelay' then
        if currentZoneKey() == action.zone then sendDexWarpRelay(action.x, action.y, action.z, 'manual') end
    elseif action.type == 'mq2meleeresume' then
        if not shouldKeepMQ2MeleeOffForHunt() then resumeMQ2Melee() end
    elseif action.type == 'bagvendorsell' then
        runBagVendorSellCycle(action.manual)
    elseif action.type == 'bagvendortest' then
        bagVendorTestSellClick()
    elseif action.type == 'emubot' then
        sendEmuBotCommand(action.command)
    elseif action.type == 'emuformation' then
        sendEmuFormation(action.shape, action.distance, action.direction)
    elseif action.type == 'epicaction' then
        runEpicAction(action.spec)
    elseif action.type == 'epiccorpseloot' then
        runEpicQuestLoot(action.corpseId)
    end
end

function promoteUrgentHeal(queue, head, tail)
    local selected, bestScore
    local selfHp, petHp
    local inCombat = config.huntEnabled or mq.TLO.Me.Combat() == true
    for index = head, tail do
        local action = queue[index]
        local kind = action and action.type
        if not isHealAction(action) then break end
        local score
        if kind == 'pet' then
            if petHp == nil then
                petHp = 100
                for _, pet in ipairs(getLivePets()) do petHp = math.min(petHp, pet.hp) end
            end
            score = petHp
        else
            if selfHp == nil then
                selfHp = tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, nil)) or 100
            end
            -- Reserve priority for critical player health, even if a pet is lower.
            score = (inCombat or selfHp <= (tonumber(config.huntPauseHpPct) or 35)) and selfHp - 100 or selfHp
        end
        if bestScore == nil or score < bestScore then selected, bestScore = index, score end
    end
    if selected and selected > head then
        local action = queue[selected]
        for index = selected, head + 1, -1 do queue[index] = queue[index - 1] end
        queue[head] = action
    end
end

function promoteCombatAction(queue, head, tail)
    if isHealAction(queue[head]) then return end
    local best, bestPriority = nil, 0
    for index = head, tail do
        local action = queue[index]
        if action then
            local priority = 0
            if action.type == 'huntengage' and action.defensive then priority = 3
            elseif action.type == 'huntcontrol' then priority = 2
            elseif action.type == 'huntfind' then priority = 1 end
            if priority > bestPriority then
                best, bestPriority = index, priority
                if priority == 3 then break end
            end
        end
    end
    if not best or best == head then return end
    local action = queue[best]
    for index = best, head + 1, -1 do queue[index] = queue[index - 1] end
    queue[head] = action
end

local function processActions()
    if not state.running or mq.TLO.Me.Zoning() or actionQueueCount() == 0 or isCasting() then return end
    if state.pendingNavRoute and not (config.ratQuestCastWhileMoving and healIsPending()) then return end
    local queue, head, tail = normalizeActionQueueBounds()
    promoteUrgentHeal(queue, head, tail)
    promoteCombatAction(queue, head, tail)
    local action = queue[head]
    -- Keep the heal queued while the client settles after stopping Hunt movement.
    if not config.ratQuestCastWhileMoving and isHealAction(action) and mq.TLO.Me.Moving() then
        local now = mq.gettime()
        action.waitForStopAt = action.waitForStopAt or now
        if (config.huntEnabled or config.droidAssistEnabled) and now - action.waitForStopAt < 750 then return end
    end
    queue[head] = nil
    if head >= tail then
        state.actionQueueHead = 1
        state.actionQueueTail = 0
    else
        state.actionQueueHead = head + 1
    end
    compactActionQueue(not action)
    if not action then return end

    state.keepAttackDuringHeal = isHealAction(action)
    if state.keepAttackDuringHeal then maintainHealAutoAttack(true) end
    local ok, err = pcall(dispatchAction, action)
    if state.keepAttackDuringHeal then maintainHealAutoAttack(true) end
    state.keepAttackDuringHeal = nil
    if not ok then
        echoStatus('error', 'Action %s failed: %s', tostring(action.type), tostring(err))
    end
end

-- ============================================================
-- CHECKS (run periodically by the main loop)
-- ============================================================
checkSelfHealItems = function(sampledHp)
    if not config.selfHealFeaturesEnabled then return end
    if not config.autoSelfHealItems or huntPrefersSeatedRecovery(sampledHp) then return end
    if type(config.selfHealItems) ~= 'table' or #config.selfHealItems == 0 then return end

    local hp = sampledHp or tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, 0) or 0) or 0
    if hp <= 0 then return end

    for _, entry in ipairs(config.selfHealItems) do
        if type(entry) ~= 'table' then entry = {item = tostring(entry or '')} end
        local itemName = trim(selfHealItemName(entry))
        if itemName ~= '' and selfHealItemMeetsConditions(entry, hp)
            and cooldownReady('selfhealitem_' .. itemName, config.selfHealItemCooldownSec)
            and itemPresentAndReady(itemName)
        then
            markCooldown('selfhealitem_' .. itemName)
            recordEvent('info', string.format('Queued self heal item %s at %d%% HP.', itemName, hp))
            queueAction({ type = 'selfhealitem', name = itemName, entry = entry })
            return
        end
    end
end

checkMe = function(sampledHp)
    if not config.selfHealFeaturesEnabled then return end
    local hp = sampledHp or tonumber(mq.TLO.Me.PctHPs()) or 0
    if hp <= 0 then return end
    local belowAlert = hp <= config.myHpThreshold
    if belowAlert and cooldownElapsed('me') then
        alertMessage(string.format('YOU are at %d%% HP!', hp), config.beepOnMe)
    end
    if not huntPrefersSeatedRecovery(hp) and cooldownReady('heal_attempt_self', 0.25)
        and (nextSelfHealAction(false, hp) or (belowAlert and hasSpell(config.selfHealSpell) and selfHealSpellAvailable(config.selfHealSpell))) then
        markCooldown('heal_attempt_self')
        queueAction({ type = 'self' })
    end
end

checkPet = function(name, index, healOnly)
    if not config.petFeaturesEnabled then return end
    -- Missing pet -> try to summon if we have a spell for it.
    -- getPetInfo returns plain values, not a cached Spawn handle.
    local pet = getPetInfo(name, index)
    local missing = not healOnly and petMissingLongEnough(name, pet)
    if not pet then
        if not missing or not hasSpell(name) or (state.pendingPetSummons and state.pendingPetSummons[name])
            or not petMaintenanceAllowed() then return end
        local summon = config.petSummonSpells[index]
        if not hasSpell(summon) then return end
        if not manaSpellReady(summon) then return end
        if not cooldownReady('summon_' .. name, config.summonCooldownSec) then return end

        mq.cmdf('/echo \ay[Droid Bot]\ax Pet \ay%s\ax not in zone, summoning with \ay%s\ax...',
            name, summon)
        queueAction({type = 'summon', name = name, spell = summon, automatic = true})
        return
    end

    -- Pet present: HP check using the plain HP value captured safely above.
    local hp = pet.hp
    if not (hp and hp > 0 and hp <= config.petHpThreshold) then return end
    if cooldownElapsed(name) then alertMessage(string.format('Pet %s is at %d%% HP!', name, hp), config.beepOnPet) end
    if cooldownReady('heal_attempt_pet', 1) and manaSpellReady(config.petHealSpell) then
        local single, range = petHealTargeting()
        if single and not petHealCanReach(pet, range) then return end
        markCooldown('heal_attempt_pet')
        queueAction({ type = 'pet' })
    end
end

local function checkPetDistances()
    if not petMaintenanceAllowed() then return end
    local pets = getLivePets()
    if #pets == 0 then return end

    for _, pet in ipairs(pets) do
        local distance = tonumber(pet.distance or 0) or 0
        if distance > (tonumber(config.petRecallDistance or 50) or 50) then
            if summonCompanionReady() and cooldownReady('summoncompanion', config.summonCompanionCooldownSec) then
                mq.cmdf('/echo \ay[Droid Bot]\ax Pet \ay%s\ax is %.1f away. Using Summon Companion AA...',
                    pet.name, distance)
                queueAction({ type = 'summoncompanion', automatic = true })
            end
            return
        end
    end
end

local function checkPetAssist()
    -- Hunt starts pet combat only after its approach or camp pull is complete.
    if config.huntEnabled or not config.petFeaturesEnabled or not config.autoPetAssist then return end
    local target = automaticPetAssistTarget()
    if not target then return end

    -- Pet is already engaged; leave it alone rather than resending attack.
    if petInCombat() then
        state.lastPetAssistTargetId = target.id
        return
    end

    local pets = getLivePets()
    if #pets == 0 then return end

    local needsAttack = false
    local targetUnknown = false

    for _, pet in ipairs(pets) do
        local petTargetId = tonumber(pet.targetId or 0) or 0
        if petTargetId <= 0 then
            targetUnknown = true
        elseif petTargetId ~= target.id then
            needsAttack = true
        end
    end

    -- If this MQ build cannot read pet targets, refresh /pet attack on a
    -- cooldown and whenever your target changes. This keeps pets synced without
    -- spamming every scan tick.
    if targetUnknown and state.lastPetAssistTargetId ~= target.id then
        needsAttack = true
    elseif targetUnknown and cooldownElapsed('petassist_' .. target.id, config.petAssistCooldownSec) then
        needsAttack = true
    end

    if needsAttack then
        queueAction({ type = 'petattack', targetId = target.id, targetName = target.name })
    end
end


function huntResourceNeedsRest(value, wasResting, start, resume)
    if not value or value < 0 then return false end
    if wasResting then return value < resume end
    return value <= start and value < resume
end

function sitForHuntRecovery()
    local me = mq.TLO.Me
    if state.navInProgress or state.pendingNavRoute or navigationActive() or navigationPaused()
        or me.Combat() or me.Moving() or me.Sitting() or me.Zoning() or isCasting()
        or isDroidBotFeigning() or safeCall(function() return me.Hovering() end, false)
        or next(huntAggroIds()) then return end
    if cooldownElapsed('hunt_sit', 0.75) then mq.cmd('/sit') end
end

function huntResourceRecoveryThresholds()
    local manaStart = tonumber(config.huntRestStartManaPct or config.huntMinManaPct) or 20
    local manaResume = math.max(manaStart, tonumber(config.huntRestResumeManaPct or config.huntMedManaPct) or 60)
    local endStart = tonumber(config.huntRestStartEndurancePct) or 25
    local endResume = math.max(endStart, tonumber(config.huntRestResumeEndurancePct) or 60)
    return manaStart, manaResume, endStart, endResume
end

function checkHuntResourceRecovery(allowSit, quiet)
    local wasRestingMana = state.huntRestingForMana
    local mana, endurance
    if config.huntRestOnLowMana then
        local maxMana = tonumber(safeCall(function() return mq.TLO.Me.MaxMana() end, nil))
        if maxMana ~= 0 then mana = tonumber(safeCall(function() return mq.TLO.Me.PctMana() end, nil)) end
    end
    if config.huntRestOnLowEndurance then
        endurance = tonumber(safeCall(function() return mq.TLO.Me.PctEndurance() end, nil))
    end
    local manaStart, manaResume, endStart, endResume = huntResourceRecoveryThresholds()
    state.huntRestingForMana = huntResourceNeedsRest(mana, wasRestingMana, manaStart, manaResume)
    state.huntRestingForEndurance = huntResourceNeedsRest(endurance, state.huntRestingForEndurance, endStart, endResume)
    if not state.huntRestingForMana and not state.huntRestingForEndurance then
        return false
    end
    if allowSit ~= false then sitForHuntRecovery() end
    local status = {}
    if state.huntRestingForMana then
        if not wasRestingMana then bumpMetric('manaRests') end
        setMetric('lastRestMana', mana)
        status[#status + 1] = string.format('mana (%d%% / %d%%)', mana, manaResume)
    end
    if state.huntRestingForEndurance then
        status[#status + 1] = string.format('endurance (%d%% / %d%%)', endurance, endResume)
    end
    local message = 'Recovering ' .. table.concat(status, ' and ') .. '.'
    if not quiet then state.huntStatus = message end
    return true, message
end

function checkHuntGroupRecovery()
    if not config.huntWaitForGroupRecovery then
        state.huntGroupRecoveryHolds = nil
        return false
    end
    local start = tonumber(config.huntGroupRecoveryPausePct) or 35
    local resume = math.max(start, tonumber(config.huntGroupRecoveryResumePct) or 65)
    local previous = state.huntGroupRecoveryHolds or {}
    local pending = {}
    local firstReason
    local function hold(name, reason)
        firstReason = firstReason or string.format('Holding pulls: %s %s.', name, reason)
    end
    local function checkResource(name, label, value)
        local key = name .. label
        if huntResourceNeedsRest(value, previous[key], start, resume) then
            pending[key] = true
            hold(name, string.format('has %d%% %s', value, label))
        end
    end
    local count = tonumber(safeCall(function() return mq.TLO.Group.Members() end, nil)) or 0
    for index = 1, count do
        local member = mq.TLO.Group.Member(index)
        local name = safeCall(function() return member.Name() end, nil)
        if hasSpell(name) then
            if safeCall(function() return member.OtherZone() end, false) == true then
                hold(name, 'is out of zone')
            elseif safeCall(function() return member.Hovering() end, false) == true then
                hold(name, 'is dead')
            else
                checkResource(name, 'HP', tonumber(safeCall(function() return member.PctHPs() end, nil)))
                if safeCall(function() return member.Class.CanCast() end, false) == true
                    and safeCall(function() return member.Class.ShortName() end, '') ~= 'BRD' then
                    checkResource(name, 'mana', tonumber(safeCall(function() return member.PctMana() end, nil)))
                end
                if config.huntGroupRecoveryWatchEnd then
                    checkResource(name, 'endurance', tonumber(safeCall(function() return member.PctEndurance() end, nil)))
                end
            end
        end
    end
    state.huntGroupRecoveryHolds = pending
    if firstReason then state.huntStatus = firstReason end
    return firstReason ~= nil
end

function huntControlZoneKey()
    local zone = tonumber(mq.TLO.Zone.ID()) or 0
    local instance = tonumber(safeCall(function() return mq.TLO.Me.Instance() end, nil)) or 0
    return string.format('%d:%d', zone, instance)
end

function huntAddIsControlled(id)
    local record = state.huntControlledAdds and state.huntControlledAdds[id]
    if not record then return false end
    if not hasSpell(trim(config.huntAddMezSpell)) or record.untilMs <= mq.gettime()
        or record.zoneKey ~= huntControlZoneKey() then
        state.huntControlledAdds[id] = nil
        return false
    end
    return true
end

mq.event('DroidMezBroken', '#1# has been awakened by #2#.', function(_, mobName)
    for id, record in pairs(state.huntControlledAdds or {}) do
        if record.name == huntIgnoreNameKey(mobName) then
            state.huntControlledAdds[id] = nil
            state.lastScan = 0
        end
    end
end)

function queueHuntAddControl(primaryId)
    local name = trim(config.huntAddMezSpell)
    if not hasSpell(name) or not primaryId or primaryId <= 0 or state.huntLastTargetId ~= primaryId
        or state.pendingNavRoute or isCasting() or healIsPending() or mq.gettime() < (state.huntControlRetryAt or 0)
        or not huntDamageSpellReady(name) or not hasEnoughManaForSpell(name) then return false end
    local targetType = safeCall(function() return mq.TLO.Spell(resolveMemorizedSpellName(name) or name).TargetType() end, '')
    if tostring(targetType):lower() ~= 'single' then return false end
    local spell = mq.TLO.Spell(resolveMemorizedSpellName(name) or name)
    local range = tonumber(safeCall(function() return spell.MyRange() end, nil)) or 0
    local cap
    local foundMez = false
    local effects = tonumber(safeCall(function() return spell.NumEffects() end, nil)) or 0
    for index = 1, effects do
        if safeCall(function() return spell.Attrib(index)() end, nil) == 31 then
            foundMez = true
            cap = tonumber(safeCall(function() return spell.Max(index)() end, nil))
            break
        end
    end
    if effects > 0 and not foundMez then return false end

    local petTargets = {}
    if config.petFeaturesEnabled then
        for _, pet in ipairs(getLivePets()) do
            if pet.targetId and pet.targetId > 0 then petTargets[pet.targetId] = true end
        end
    end
    local nearest, nearestDist
    for id in pairs(huntAggroIds()) do
        if id ~= primaryId and not petTargets[id] and not huntAddIsControlled(id) then
            local spawn = mq.TLO.Spawn(string.format('id %d', id))
            local distance = tonumber(spawn.Distance3D() or spawn.Distance())
            if spawn.Type() == 'NPC' and distance and (not nearestDist or distance < nearestDist)
                and (range <= 0 or distance <= range)
                and (not cap or cap <= 0 or (tonumber(spawn.Level()) or math.huge) <= cap)
                and huntNpcHealth(spawn) and not mobIsBlacklisted(spawn.CleanName() or spawn.Name())
                and safeCall(function() return spawn.LineOfSight() end, false) == true then
                nearest, nearestDist = id, distance
            end
        end
    end
    if not nearest then return false end
    queueAction({type = 'huntcontrol', targetId = nearest, primaryId = primaryId, name = name})
    return true
end

function castHuntAddControl(action)
    if huntOffenseYieldsToHealing() then return end
    if not config.huntEnabled or trim(config.huntAddMezSpell) ~= action.name or isCasting()
        or not huntDamageSpellReady(action.name) or not hasEnoughManaForSpell(action.name)
        or tonumber(mq.TLO.Target.ID()) ~= action.primaryId or huntAddIsControlled(action.targetId)
        or not huntAggroIds()[action.targetId] then return end

    pauseHuntCombatProgress(mq.gettime())
    state.huntControlRetryAt = mq.gettime() + 3000
    releaseHuntStick()
    if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
    withRGPaused(function()
        if not targetMobById(action.targetId) then return end
        local distance = tonumber(mq.TLO.Target.Distance3D() or mq.TLO.Target.Distance()) or math.huge
        local ok, reason
        if huntSpellInRange(action.name, {distance = distance}) then
            ok, reason = waitForHuntDamageSpell(action.name, action.targetId)
        end
        if ok and tonumber(mq.TLO.Target.ID()) == action.targetId then
            local remaining
            mq.delay(500, function()
                if tonumber(mq.TLO.Target.ID()) ~= action.targetId or not state.running then return true end
                remaining = tonumber(safeCall(function() return mq.TLO.Target.Mezzed.Duration.TotalSeconds() end, nil))
                return remaining ~= nil and remaining > 1
            end)
            if remaining and remaining > 1 and tonumber(mq.TLO.Target.ID()) == action.targetId then
                state.huntControlledAdds = state.huntControlledAdds or {}
                state.huntControlledAdds[action.targetId] = {
                    untilMs = mq.gettime() + (remaining - 1) * 1000,
                    zoneKey = huntControlZoneKey(),
                    name = huntIgnoreNameKey(mq.TLO.Target.CleanName() or mq.TLO.Target.Name()),
                }
                echoStatus('info', 'Mezzed add with %s.', action.name)
            end
        elseif reason then
            echoStatus('info', 'Add mez %s: %s.', action.name, reason)
        end
        if state.running and config.huntEnabled and not mq.TLO.Me.Zoning()
            and tonumber(mq.TLO.Target.ID()) == action.targetId then
            local primary = mq.TLO.Spawn(string.format('id %d', action.primaryId))
            if tonumber(primary.ID()) == action.primaryId and huntNpcHealth(primary) then
                targetMobById(action.primaryId)
            else
                mq.cmd('/target clear')
            end
        end
    end)
    if tonumber(mq.TLO.Target.ID()) == action.primaryId then ensureHuntMeleeOnTarget(action.primaryId) end
end

function findHuntAttacker(preferredId)
    local slots = tonumber(safeCall(function() return mq.TLO.Me.XTargetSlots() end, nil)) or 0
    local best, blockedName
    local seen = {}
    local function considerSpawn(id, spawn, direct)
        if not id or id <= 0 or seen[id] or huntAddIsControlled(id) then return end
        seen[id] = true
        if safeCall(function() return spawn.Type() end, '') ~= 'NPC' or not huntNpcHealth(spawn) then return end
        local name = safeCall(function() return spawn.CleanName() end, nil) or safeCall(function() return spawn.Name() end, nil)
        if not huntCanDefendAgainst(name) then
            blockedName = blockedName or name or 'an NPC'
            return
        end
        local distance = tonumber(safeCall(function() return spawn.Distance3D() end, nil)
            or safeCall(function() return spawn.Distance() end, nil)) or math.huge
        local reach = tonumber(safeCall(function() return spawn.MaxRangeTo() end, nil))
        if not reach or reach <= 0 then reach = tonumber(config.huntDesiredDistance) or 12 end
        local inReach = distance <= reach
            and safeCall(function() return spawn.LineOfSight() end, nil) ~= false
        local priority = (direct and 4 or 0) + (inReach and 2 or 0) + (id == preferredId and 1 or 0)
        if not best or priority > best.priority or (priority == best.priority and distance < best.distance) then
            best = { id = id, spawn = spawn, priority = priority, distance = distance, name = name }
        end
    end
    for slot = 1, slots do
        local entry = mq.TLO.Me.XTarget(slot)
        local id = tonumber(safeCall(function() return entry.ID() end, nil))
        local kind = tostring(safeCall(function() return entry.TargetType() end, '') or ''):lower():gsub('%s+', '')
        local pctAggro = tonumber(safeCall(function() return entry.PctAggro() end, nil)) or 0
        if id and id > 0 and (kind == 'autohater' or pctAggro > 0) then
            local spawn = mq.TLO.Spawn(string.format('id %d', id))
            considerSpawn(id, spawn, pctAggro == 100)
        end
    end
    if (not best or best.priority < 6)
        and tostring(safeCall(function() return mq.TLO.Me.CombatState() end, '') or ''):upper() == 'COMBAT' then
        local meId = tonumber(safeCall(function() return mq.TLO.Me.ID() end, 0)) or 0
        if meId > 0 and mq.TLO.NearestSpawn then
            for idx = 1, 4 do
                local sp = safeCall(function() return mq.TLO.NearestSpawn(string.format('%d,npc radius 35', idx)) end, nil)
                local spId = tonumber(safeCall(function() return sp and sp.ID() end, 0)) or 0
                if spId <= 0 then break end
                local victim = tonumber(safeCall(function() return sp.TargetOfTarget.ID() end, nil))
                    or tonumber(safeCall(function() return sp.Target.ID() end, nil)) or 0
                if victim == meId and (not config.huntSkipPets or not huntSpawnHasMaster or not huntSpawnHasMaster(sp)) then
                    considerSpawn(spId, sp, true)
                end
            end
        end
    end
    if best then return best.id, best.name end
    return nil, nil, blockedName
end

function recordConfirmedHuntKill(targetId)
    local current = state.huntLastTargetId == targetId
    local pending = state.pendingHuntKills and state.pendingHuntKills[targetId]
    if not current and not pending then return false end
    state.huntKillLogName = current and state.huntLastTargetName or nil
    if pending then state.pendingHuntKills[targetId] = nil end
    if current then
        state.huntLastTargetId = 0
        state.huntLastTargetName = nil
        resetHuntCombatMonitor()
        local selectedId = tonumber(mq.TLO.Target.ID()) or 0
        if selectedId == targetId or selectedId == 0 then mq.cmd('/attack off') end
        if selectedId == targetId then mq.cmd('/target clear') end
    end

    if state.mythicHunt and state.mythicHunt.kind == 'crawl' and state.crawlStuckAttempts
        and state.crawlStuckAttempts.zone == state.mythicHunt.zoneKey
        and state.crawlStuckAttempts.title == state.mythicHunt.title then state.crawlStuckAttempts = nil end
    state.huntLastKillTime = mq.gettime()
    local x, y, z = getMePosition()
    state.huntLastKillPosition = {x = x, y = y, z = z, zone = state.activeZoneKey}
    state.huntReturnCheckpoint = nil
    state.huntUnattendedProgressAt = state.huntLastKillTime
    state.lastAlert.hunt_find = nil
    bumpMetric('killsDetected')
    if droidBotLog then
        local killed = current and state.huntKillLogName or pending and pending.name
        droidBotLog('kill', string.format('%s (spawn %s)', tostring(killed or 'target'), tostring(targetId)), true)
    end
    if config.huntAdvLootEnabled and not config.huntUseNmsLoot then
        state.huntKillsSinceLoot = (state.huntKillsSinceLoot or 0) + 1
    end
    return true
end

function trackHuntEngagement(targetId, name)
    local previousId = state.huntLastTargetId or 0
    if previousId == targetId then return false end
    if previousId > 0 then
        local previous = mq.TLO.Spawn(string.format('id %d', previousId))
        local previousExists = tonumber(previous.ID()) == previousId
        local evidence = state.huntSlainEvidence
        if (previousExists and huntSpawnIsDead(previous))
            or (not previousExists and evidence and evidence.id == previousId and evidence.untilMs > mq.gettime()) then
            recordConfirmedHuntKill(previousId)
        else
            rememberPendingHuntKill(previousId, state.huntLastTargetName)
        end
    end
    state.huntLastTargetId = targetId
    state.huntLastTargetName = name
    if state.pendingHuntKills then state.pendingHuntKills[targetId] = nil end
    return true
end

function rememberPendingHuntKill(targetId, name)
    if not hasSpell(name) then return end
    state.pendingHuntKills = state.pendingHuntKills or {}
    state.pendingHuntKills[targetId] = {name = huntIgnoreNameKey(name), untilMs = mq.gettime() + 1500}
end

function handleHuntSlainMessage(name)
    if not config.huntEnabled or mq.TLO.Me.Zoning() then return end
    local key = huntIgnoreNameKey(name)
    if key == '' then return end
    local now = mq.gettime()
    local currentId = state.huntLastTargetId or 0
    local currentMatches = currentId > 0 and huntIgnoreNameKey(state.huntLastTargetName) == key
    if currentMatches then
        local spawn = mq.TLO.Spawn(string.format('id %d', currentId))
        local spawnId = tonumber(safeCall(function() return spawn.ID() end, nil))
        if spawnId == currentId and huntSpawnIsDead(spawn) then
            recordConfirmedHuntKill(currentId)
            return
        end
    end

    local oldestId, oldestExpiry
    for id, pending in pairs(state.pendingHuntKills or {}) do
        if pending.untilMs <= now then
            state.pendingHuntKills[id] = nil
        elseif pending.name == key and (not oldestExpiry or pending.untilMs < oldestExpiry
            or (pending.untilMs == oldestExpiry and id < oldestId)) then
            oldestId, oldestExpiry = id, pending.untilMs
        end
    end
    if oldestId then
        recordConfirmedHuntKill(oldestId)
    elseif currentMatches then
        state.huntSlainEvidence = {id = currentId, untilMs = now + 1000}
    end
end

mq.event('DroidHuntSlain', 'You have slain #1#!', function(_, name) handleHuntSlainMessage(name) end)

function huntHealthRecoveryThresholds()
    local pause = math.max(1, math.min(99, tonumber(config.huntPauseHpPct) or 35))
    return pause, math.max(pause + 1, math.min(100, tonumber(config.huntResumeHpPct) or 60))
end

function huntHealthRecoveryPending(hp)
    if not config.huntEnabled or not config.huntPauseNewTargetsOnLowHP then
        state.huntRestingForHP = false
        return false
    end
    if hp == nil then hp = tonumber(safeCall(function() return mq.TLO.Me.PctHPs() end, nil)) end
    local pause, resume = huntHealthRecoveryThresholds()
    if hp ~= nil then
        state.huntRestingForHP = huntResourceNeedsRest(hp, state.huntRestingForHP, pause, resume)
    end
    return state.huntRestingForHP == true, hp, resume
end

function huntPrefersSeatedRecovery(hp)
    if not config.huntEnabled then return false end
    local me = mq.TLO.Me
    if me.Combat() or me.Moving() or me.Zoning() or state.navInProgress or state.pendingNavRoute
        or navigationActive() or navigationPaused() or next(huntAggroIds()) then return false end
    return checkHuntResourceRecovery(false, true)
        or (config.huntSitDuringHPRecovery and huntHealthRecoveryPending(hp))
end

function huntRecoveryHoldsPull()
    local recovering, hp, resume = huntHealthRecoveryPending()
    local resourcesLow, resourceStatus = checkHuntResourceRecovery(false, true)
    if healIsPending() then
        state.huntStatus = 'Waiting for queued healing.'
        return true
    end
    if recovering then
        if config.huntSitDuringHPRecovery or resourcesLow then sitForHuntRecovery() end
        state.huntStatus = hp and string.format('Recovering HP (%d%% / %d%% before the next pull).', hp, resume)
            or 'Waiting for HP recovery.'
        return true
    end
    if petNeedsRecoveryPause() then
        if resourcesLow then sitForHuntRecovery() end
        return true
    end
    if resourcesLow then
        sitForHuntRecovery()
        state.huntStatus = resourceStatus
        return true
    end
    if checkHuntGroupRecovery() then return true end
    local delayMs = (tonumber(config.huntPostKillDelaySec) or 0) * 1000
    local lastKill = state.huntLastKillTime or 0
    if delayMs > 0 and lastKill > 0 and mq.gettime() - lastKill < delayMs then
        state.huntStatus = 'Waiting after kill...'
        return true
    end
    return false
end

function huntSelectedFightReady(targetId)
    if targetId == state.huntLastTargetId or targetId == state.huntDefenderId then return true end
    local aggro = huntAggroIds()
    if aggro[targetId] then return true end
    if next(aggro) then return false end
    return not huntRecoveryHoldsPull()
end

function stopHuntOffMeshUnstick()
    local unstick = state.huntOffMeshUnstick
    if not unstick then return end
    if unstick.holdingForward then mq.cmd('/keypress forward') end
    state.huntOffMeshUnstick = nil
end

function beginHuntOffMeshUnstick(candidate)
    if state.huntOffMeshUnstick or not candidate then return false end
    local now = mq.gettime()
    if now < (state.huntOffMeshCooldownUntil or 0) then return false end
    local attempts = (tonumber(state.huntOffMeshAttempts) or 0) + 1
    if attempts > 6 then
        state.huntOffMeshAttempts = 0
        state.huntOffMeshCooldownUntil = now + 8000
        return false
    end
    state.huntOffMeshAttempts = attempts
    local mx, my = getMePosition()
    if not mx or not my then return false end

    local baseX, baseY = tonumber(candidate.x), tonumber(candidate.y)
    local lastKill = state.huntLastKillPosition
    if attempts == 1 and lastKill and lastKill.zone == currentZoneKey() and lastKill.x and lastKill.y then
        local kd2 = (lastKill.x - mx) ^ 2 + (lastKill.y - my) ^ 2
        if kd2 >= 16 and kd2 <= 7225 then
            baseX, baseY = lastKill.x, lastKill.y
        end
    end
    local dx = (baseX or (mx + 20)) - mx
    local dy = (baseY or my) - my
    local len = math.sqrt(dx * dx + dy * dy)
    local ux, uy = 1, 0
    if len > 0.5 then ux, uy = dx / len, dy / len end

    local offsets = {0, 1.92, -1.92, 3.14, 1.05, -1.05}
    local angle = offsets[((attempts - 1) % #offsets) + 1]
    local ca, sa = math.cos(angle), math.sin(angle)
    local rx = ux * ca - uy * sa
    local ry = ux * sa + uy * ca
    local aimX, aimY = mx + rx * 40, my + ry * 40

    releaseHuntStick()
    if navigationActive() then stopNavigation() end
    ensureStandingForHunt()
    mq.cmd(string.format('/face fast nolook loc %.2f,%.2f', aimY, aimX))
    mq.cmd('/keypress forward hold')
    mq.cmd('/keypress jump')
    state.huntOffMeshUnstick = {
        startedAt = now,
        secondJumpAt = now + 420,
        untilMs = now + 950,
        holdingForward = true,
    }
    state.huntOffMeshCandidate = nil
    state.huntStatus = string.format('Stepping off obstacle to regain navmesh (attempt %d)...', attempts)
    return true
end

function pollHuntOffMeshUnstick()
    local unstick = state.huntOffMeshUnstick
    if not unstick then return false end
    if not state.running or not config.huntEnabled or mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true then
        stopHuntOffMeshUnstick()
        return false
    end
    local now = mq.gettime()
    if unstick.secondJumpAt and now >= unstick.secondJumpAt then
        unstick.secondJumpAt = nil
        mq.cmd('/keypress jump')
    end
    if now >= unstick.untilMs then
        stopHuntOffMeshUnstick()
        state.huntRouteFailures = nil
        state.huntRouteProbe = nil
        if state.lastAlert then state.lastAlert.hunt_find = nil end
        state.huntOffMeshCooldownUntil = now + 400
        return false
    end
    return true
end

function tryHuntReturnCheckpoint()
    local point = state.huntReturnCheckpoint
    if not point or mythicPullHoldReason() then return false end
    state.huntReturnCheckpoint = nil
    if point.zone ~= currentZoneKey() or selectedMovementMode() ~= 'nav' then return false end
    local x, y, z = getMePosition()
    if distance3d(x, y, z, point.x, point.y, point.z) <= 20 then return false end
    state.huntStatus = 'No mobs near zone-in. Returning to the last confirmed kill.'
    echoStatus('info', '%s', state.huntStatus)
    navToXYZ(point.x, point.y, point.z, 18, 60000, function()
        if state.huntPullsPaused or next(huntAggroIds()) then
            return false, 'Navigation cancelled: return pull paused or aggro detected.'
        end
        return huntNavigationCanContinue()
    end, function(arrived, reason)
        if not config.huntEnabled then return end
        state.lastAlert.hunt_find = nil
        if arrived then
            state.huntStatus = 'Back in the hunting area. Looking for mobs.'
        else
            if reason == 'Navigation cancelled: heal queued.' and (point.healRetries or 0) < 2
                and currentZoneKey() == point.zone and not state.huntPullsPaused then
                point.healRetries = (point.healRetries or 0) + 1
                state.huntReturnCheckpoint = point
                state.huntStatus = 'Healing before continuing to the previous hunting area.'
            else
                echoStatus('warn', 'Could not reach the previous hunting area: %s', reason or 'route failed')
            end
        end
    end)
    return true
end

function huntCanStageBeyondPullRange()
    if (tonumber(config.huntStageTravelLimit) or 1500) <= 0
        or config.huntUseCamp or not config.huntWarpToTarget
        or selectedMovementMode() ~= 'nav' or lockedDoorBlockActive() or mythicPullHoldReason() then return false end
    return true
end

function stageHuntNearMob(mob)
    if mob.routeUnverified or not mob.travelDistance then return false end
    local stop = math.max(20, math.min(100, (tonumber(config.huntPullTravelLimit) or 350) * 0.4))
    if mob.distance <= stop then return false end
    state.huntStatus = string.format('No nearby pulls. Navigating toward %s to resume the search.', mob.name)
    echoStatus('info', '%s', state.huntStatus)
    navToTargetId(mob.id, stop, 60000, function()
        if state.huntPullsPaused or next(huntAggroIds()) then
            return false, 'Navigation cancelled: repositioning interrupted by aggro or pause.'
        end
        return huntNavigationCanContinue()
    end, function(arrived, reason)
        if not config.huntEnabled then return end
        state.lastAlert.hunt_find = nil
        if not arrived then
            if not huntNavigationWasCancelled(reason) then temporarilyIgnoreMob(mob.id, reason, 90) end
            echoStatus('warn', 'Hunt repositioning stopped: %s', reason or 'route failed')
        end
    end, true)
    return true
end

local function checkHunting()
    if not config.huntEnabled or state.bagVendorBusy then return end
    if mq.TLO.Me.Zoning() or not refreshMythicHunt() then return end
    if state.huntControlledAdds then mq.doevents('DroidMezBroken') end
    mq.doevents('DroidHuntSlain')
    if state.pendingHuntKills then
        local now = mq.gettime()
        for id, pending in pairs(state.pendingHuntKills) do
            if pending.untilMs <= now then state.pendingHuntKills[id] = nil end
        end
    end

    local epicTrip = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    epicTrip = epicTrip and epicTrip.travel
    if config.huntStopOnZoneChange and state.huntStartZoneId and not epicTrip then
        local currentZoneId = tonumber(safeCall(function() return mq.TLO.Zone.ID() end, nil))
        if currentZoneId and currentZoneId ~= state.huntStartZoneId then
            config.huntEnabled = false
            state.huntStatus = 'Stopped: zone changed.'
            mq.cmd('/echo \ay[Droid Bot]\ax Zone changed from hunt start; stopping hunt mode.')
            mq.cmd('/attack off')
            return
        end
    end

    local currentId = tonumber(mq.TLO.Target.ID())
    if state.huntCampReturning then return end
    if not state.pendingNavRoute and queueHuntAddControl(currentId) then return end
    local attackerId, attackerName, blockedAttacker = findHuntAttacker(currentId)
    if attackerId then state.huntRouteProbe = nil end
    local previousDefender = state.huntDefenderId
    state.huntDefenderId = attackerId
    if blockedAttacker then
        state.huntRouteProbe = nil
        if state.pendingNavRoute then
            finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: protected attacker.')
        end
        releaseHuntStick()
        if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
        state.huntStatus = string.format('Holding Hunt: %s is attacking and is filtered.', blockedAttacker)
        if state.huntBlockedAttacker ~= blockedAttacker then echoStatus('warn', '%s', state.huntStatus) end
        state.huntBlockedAttacker = blockedAttacker
        return
    end
    state.huntBlockedAttacker = nil
    if attackerId and currentId ~= attackerId then
        stopHuntOffMeshUnstick()
        local route = state.pendingNavRoute
        if route then finishNavigation(route, false, 'Navigation cancelled: switching to an attacker.') end
        releaseHuntStick()
        if not isCasting() then
            if currentId and currentId > 0 and safeCall(function() return mq.TLO.Target.Type() end, '') == 'NPC' then
                mq.cmd('/attack off')
            end
            state.huntStatus = string.format('Defending against %s.', attackerName or 'attacker')
            if selectActionTarget(attackerId, 100) then maintainHealAutoAttack(false) end
            queueAction({type = 'huntengage', defensive = true, targetId = attackerId, targetName = attackerName})
        end
        return
    end
    if attackerId and attackerId ~= previousDefender and state.pendingNavRoute then
        finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: target already has aggro.')
        queueAction({type = 'huntengage', defensive = true, targetId = attackerId, targetName = attackerName})
        return
    end
    if pollHuntOffMeshUnstick() then return end
    if state.pendingNavRoute or navigationActive() or isCasting() or (epicTrip and not attackerId) then return end

    if state.huntRouteProbe and state.huntRouteProbe.force then
        runManualHuntSearch()
        return
    end
    local target = getCurrentHuntTarget()
    if attackerId and not previousDefender and state.huntLastTargetId ~= attackerId then
        queueAction({type = 'huntengage', defensive = true, targetId = attackerId, targetName = attackerName})
        return
    end
    if not target and mq.TLO.Target.Type() == 'NPC' and mq.TLO.Me.Combat() then mq.cmd('/attack off') end

    local engagedId = state.huntLastTargetId or 0
    if engagedId > 0 then
        local spawnId, confirmedDead = engagedId, false
        if not target or target.id ~= engagedId or target.hp <= 0 then
            local spawn = mq.TLO.Spawn(string.format('id %d', engagedId))
            spawnId = tonumber(safeCall(function() return spawn.ID() end, nil))
            confirmedDead = spawnId == engagedId and huntSpawnIsDead(spawn)
            local evidence = state.huntSlainEvidence
            if spawnId ~= engagedId and evidence and evidence.id == engagedId and evidence.untilMs > mq.gettime() then
                confirmedDead = true
            end
        end
        if confirmedDead then
            recordConfirmedHuntKill(engagedId)
            if target and target.id == engagedId then target = nil end
        elseif spawnId == engagedId and not target and (not currentId or currentId == 0)
            and not mobIsTemporarilyIgnored(engagedId)
            and not huntAddIsControlled(engagedId) then
            if not cooldownElapsed('hunt_reacquire', 1) then return end
            if targetMobById(engagedId) and getCurrentHuntTarget() then
                state.huntStatus = 'Resumed the previous fight.'
                return
            end
            if tonumber(mq.TLO.Target.ID()) == engagedId then mq.cmd('/target clear') end
            state.huntLastTargetId = 0
            state.huntLastTargetName = nil
            resetHuntCombatMonitor()
        elseif spawnId ~= engagedId or not target or target.id ~= engagedId then
            if spawnId ~= engagedId then rememberPendingHuntKill(engagedId, state.huntLastTargetName) end
            state.huntLastTargetId = 0
            state.huntLastTargetName = nil
            resetHuntCombatMonitor()
            if not target or target.id == engagedId then mq.cmd('/attack off') end
        end
    end

    checkHuntUnattendedGuard(mq.gettime())
    if target and not huntPullsAllowTarget(target.id) then target = nil end
    if target then state.huntRouteProbe = nil end
    if not target then
        if (state.huntKillsSinceLoot or 0) >= math.max(1, tonumber(config.huntAdvLootEveryKills) or 3)
            and autoLootCanRun() then
            queueAction({type = 'advloot', reason = 'hunt', showWindow = true})
        end
        if state.huntControlledAdds then
            for id in pairs(huntAggroIds()) do
                if huntAddIsControlled(id) then
                    state.huntStatus = 'Waiting for the controlled add before pulling.'
                    return
                end
            end
        end
        if next(huntAggroIds()) ~= nil then
            state.huntStatus = 'Holding new pulls while an attacker is present.'
            return
        end
        if huntRecoveryHoldsPull() then return end
        if state.huntPullsPaused then
            state.huntStatus = state.huntUnattendedHold or 'New pulls paused.'
            return
        end

        if not huntActionIsPending('huntengage') and not huntActionIsPending('huntfind')
            and (state.huntRouteProbe or cooldownElapsed('hunt_find', config.huntSearchCooldownSec)) then
            local probingStaging = state.huntRouteProbe and state.huntRouteProbe.staging
            local mob, searchStatus, pending
            if not probingStaging then
                mob, searchStatus, pending = findClosestMob()
            end
            if not mob and not pending and state.huntOffMeshCandidate
                and beginHuntOffMeshUnstick(state.huntOffMeshCandidate) then return end
            if not mob and not pending and tryHuntReturnCheckpoint() then return end
            if not mob and not pending and huntCanStageBeyondPullRange()
                and (probingStaging or cooldownElapsed('hunt_stage', 30)) then
                local stagingMob, stageStatus = findClosestMob(nil, true)
                if stagingMob and stageHuntNearMob(stagingMob) then return end
                searchStatus = stageStatus or searchStatus
            elseif probingStaging then
                state.huntRouteProbe = nil
            end
            if mob then
                rememberHuntPullChoice(mob)
                if mob.priorityRank then
                    state.huntStatus = string.format('Found priority target %s at %.1f', mob.name or 'mob', mob.distance or 0)
                    recordEvent('success', string.format('Priority target selected: %s (%s) at %.1f.',
                        mob.name or 'mob', mob.priorityText or 'priority', mob.distance or 0))
                else
                    state.huntStatus = string.format('Found %s at %.1f', mob.name or 'mob', mob.distance or 0)
                    recordEvent('info', string.format('Target selected: %s at %.1f.',
                        mob.name or 'mob', mob.distance or 0))
                end
                bumpMetric('targetsFound')
                setMetric('lastTargetName', mob.name or 'mob')
                queueAction({type = 'huntengage', targetId = mob.id, targetName = mob.name,
                    previousTargetId = tonumber(mq.TLO.Target.ID()) or 0, expiresAt = mq.gettime() + 2000})
            else
                local mythicWaiting = state.mythicHunt and not state.mythicHunt.farmingLockout
                    and not state.mythicHunt.progress.quotaPending
                state.huntStatus = mythicPullHoldReason() or (mythicWaiting and 'Foe quota complete. Waiting for a reachable named objective.')
                    or searchStatus or 'No valid mobs found in radius.'
            end
        end
        return
    end

    if not huntSelectedFightReady(target.id) or not updateHuntCombatMonitor(target) then return end

    if not target.runner and config.petFeaturesEnabled and config.huntPetAttack and not petInCombat()
        and cooldownElapsed('hunt_petattack_' .. target.id, config.petAssistCooldownSec) then
        queueAction({ type = 'petattack', reason = 'hunt', targetId = target.id, targetName = target.name })
    end

    if (tonumber(target.hp or 0) or 0) <= 0 then
        state.huntStatus = string.format('Finishing %s (0%%)', target.name or 'target')
        return
    end

    if config.huntCastDamageSpells and not huntActionIsPending('huntdamage')
        and cooldownReady('hunt_damage_global', config.huntDamageCastCooldownSec) then
        local name, kind, command, targetEffect, entry = nextHuntDamageSpell(target)
        if hasSpell(name) then
            queueAction({ type = 'huntdamage', name = name, kind = kind, command = command, targetEffect = targetEffect, entry = entry, targetId = target.id })
        end
    end

    state.huntLastTargetId = target.id
    state.huntLastTargetName = target.name
    local action = target.runner and (config.huntChaseRunners and 'Chasing' or 'Holding position against') or 'Fighting'
    state.huntStatus = string.format('%s %s (%d%%)', action, target.name or 'target', target.displayHp or target.hp or 0)
end

function routineBuffsAllowed()
    if huntPrefersSeatedRecovery() then return false end
    if state.navInProgress or state.bagVendorBusy or (not config.ratQuestCastWhileMoving and mq.TLO.Me.Moving()) then return false end
    if navigationActive() or safeCall(function() return mq.TLO.Me.Invis() end, false) == true then return false end
    return not config.deferRoutineBuffsInCombat or (not mq.TLO.Me.Combat() and next(huntAggroIds()) == nil)
end

local function checkPetBuffs()
    if not config.petFeaturesEnabled then return end
    if not config.autoPetBuff then return end
    if #config.petBuffs == 0 then return end

    local pets = getLivePets()
    state.petBuffStatus = {}
    if #pets == 0 then return end

    for _, buff in ipairs(config.petBuffs) do
        if type(buff) == 'table' and buff.enabled ~= false then
            local kind = petBuffKind(buff)
            local name = petBuffName(buff)
            local effectName = petBuffEffectName(buff)
            local ready = petBuffPresentAndReady(name, kind)
            if hasSpell(name) and ready and hasSpell(effectName) then
            local missingNames = {}
            for _, pet in ipairs(pets) do
                if not spawnHasBuffById(pet, effectName) then
                    table.insert(missingNames, pet.name)
                end
            end

            state.petBuffStatus[petBuffStatusKey(name, kind)] = {
                checkedAt   = os.time(),
                kind        = kind,
                name        = name,
                effectName  = effectName,
                ready       = ready,
                liveCount   = #pets,
                missing     = missingNames,
            }

            if #missingNames > 0 and cooldownReady('petbuff_' .. petBuffStatusKey(name, kind), config.petBuffCooldownSec) then
                mq.cmdf('/echo \ay[Droid Bot]\ax Pet buff \ay%s\ax missing on: %s. Activating once for all pets...',
                    name, table.concat(missingNames, ', '))
                queueAction({ type = 'petbuff', automatic = true, name = name, kind = kind })
            end
            end
        end
    end
end

-- Refresh the clicky-item list and auto-click any enabled buff item whose effect
-- is currently missing from the player. Mirrors checkPetBuffs, but operates on
-- self clickies rather than memorized pet spells.
local function checkPlayerBuffs()
    if #config.playerBuffs == 0 then
        state.playerBuffStatus = {}
        return
    end

    if config.playerBuffOnlyWhenStanding then
        if not config.ratQuestCastWhileMoving and safeCall(function() return mq.TLO.Me.Moving() end, false) then return end
        if safeCall(function() return mq.TLO.Me.Sitting() end, false) then return end
    end
    state.playerBuffStatus = {}

    for _, entry in ipairs(config.playerBuffs) do
        if type(entry) == 'table' and entry.enabled ~= false then
            local kind = playerBuffKind(entry)
            local name = playerBuffName(entry)
            if hasSpell(name) then
                local statusKey = playerBuffStatusKey(name, kind)
                if kind == 'spell' then
                    local present = isMemorized(name)
                    local ranked = resolveMemorizedSpellName(name) or name
                    local hasEffect = meHasBuff(name)

                    state.playerBuffStatus[statusKey] = {
                        checkedAt   = os.time(),
                        kind        = 'spell',
                        present     = present,
                        clickySpell = ranked,
                        hasEffect   = hasEffect,
                    }

                    if present and not hasEffect and manaSpellReady(name)
                        and cooldownReady('playerbuff_' .. statusKey, config.playerBuffCooldownSec) then
                        mq.cmdf('/echo \ay[Droid Bot]\ax Player buff \ay%s\ax missing; casting spell...', name)
                        queueAction({ type = 'playerbuff', automatic = true, name = name, kind = 'spell' })
                    end
                elseif kind == 'aa' then
                    local present = selfHealAAIsUsable(name) or tostring(name):find('^/') ~= nil
                    local effect = petBuffAAEffectName(name)
                    local hasEffect = hasSpell(effect) and meHasBuff(effect)
                    local ready = present and petBuffAAReady(name)

                    state.playerBuffStatus[statusKey] = {
                        checkedAt   = os.time(),
                        kind        = 'aa',
                        present     = present,
                        clickySpell = effect,
                        hasEffect   = hasEffect,
                    }

                    if ready and not hasEffect
                        and cooldownReady('playerbuff_' .. statusKey, config.playerBuffCooldownSec) then
                        mq.cmdf('/echo \ay[Droid Bot]\ax Player buff AA \ay%s\ax missing; activating AA...', name)
                        queueAction({ type = 'playerbuff', automatic = true, name = name, kind = 'aa' })
                    end
                else
                    local item = carriedItemByName(name)
                    local present = item ~= nil
                    local clicky = itemClickySpellName(item)
                    local hasEffect = hasSpell(clicky) and meHasBuff(clicky)
                    local ready = present and safeCall(function() return item.TimerReady() end, nil) ~= false

                    state.playerBuffStatus[statusKey] = {
                        checkedAt   = os.time(),
                        kind        = 'item',
                        present     = present,
                        clickySpell = clicky,
                        hasEffect   = hasEffect,
                    }

                    if ready and not hasEffect
                        and cooldownReady('playerbuff_' .. statusKey, config.playerBuffCooldownSec) then
                        mq.cmdf('/echo \ay[Droid Bot]\ax Player buff \ay%s\ax missing; clicking item...', name)
                        queueAction({ type = 'playerbuff', automatic = true, name = name, kind = 'item' })
                    end
                end
            end
        end
    end
end

-- ============================================================
-- GUI
-- ============================================================
function hpBar(hp, threshold)
    hp = hp or 0
    local r, g, b
    if hp <= threshold then
        r, g, b = 0.80, 0.15, 0.15
    elseif hp <= threshold * 1.5 then
        r, g, b = 0.85, 0.75, 0.15
    else
        r, g, b = 0.20, 0.70, 0.20
    end
    ImGui.PushStyleColor(ImGuiCol.PlotHistogram, r, g, b, 1.0)
    ImGui.PushStyleColor(ImGuiCol.FrameBg, 0.22, 0.23, 0.28, 1.0)
    ImGui.ProgressBar(hp / 100, ImVec2(-1, 18), string.format('%d%%', hp))
    ImGui.PopStyleColor(2)
end

function spellCombo(label, current, spells)
    local preview = hasSpell(current) and current or '(none)'
    if ImGui.BeginCombo(label, preview) then
        if ImGui.Selectable('(none)', not hasSpell(current)) then
            current = ''
        end
        for _, s in ipairs(spells) do
            local selected = (current == s.name)
            if ImGui.Selectable(string.format('[%d] %s', s.slot, s.name), selected) then
                current = s.name
            end
            if selected then ImGui.SetItemDefaultFocus() end
        end
        ImGui.EndCombo()
    end
    return current
end

function damageAbilityCombo(label, current, choices, emptyPreview)
    current = current or ''
    local preview = hasSpell(current) and current or (emptyPreview or '(pick ability)')
    local currentShown = false

    if ImGui.BeginCombo(label, preview) then
        if ImGui.Selectable('(none)', not hasSpell(current)) then
            current = ''
        end

        for _, name in ipairs(choices or {}) do
            local selected = (current == name)
            if selected then currentShown = true end
            if ImGui.Selectable(name, selected) then
                current = name
            end
            if selected then ImGui.SetItemDefaultFocus() end
        end

        if hasSpell(current) and not currentShown then
            if ImGui.Selectable(current, true) then
                -- Keep the typed/current value selectable even when MQ cannot enumerate it.
            end
            ImGui.SetItemDefaultFocus()
        end

        ImGui.EndCombo()
    end

    return current
end

function swapListRows(rows, firstIndex, secondIndex)
    if type(rows) ~= 'table' then return false end
    if firstIndex < 1 or secondIndex < 1 or firstIndex > #rows or secondIndex > #rows or firstIndex == secondIndex then
        return false
    end
    rows[firstIndex], rows[secondIndex] = rows[secondIndex], rows[firstIndex]
    markConfigDirty()
    return true
end

function cloneTableRow(row)
    if type(row) ~= 'table' then return row end
    local copy = {}
    for k, v in pairs(row) do copy[k] = v end
    return copy
end

function drawExpandedRowOrderControls(rows, index, allowDuplicate)
    local swapWith, duplicateIndex
    local canUp = index > 1
    local canDown = index < #rows
    if not canUp then ImGui.BeginDisabled() end
    if ImGui.Button('Move Up', 72, 0) and canUp then swapWith = index - 1 end
    if not canUp then ImGui.EndDisabled() end
    ImGui.SameLine()
    if not canDown then ImGui.BeginDisabled() end
    if ImGui.Button('Move Down', 84, 0) and canDown then swapWith = index + 1 end
    if not canDown then ImGui.EndDisabled() end
    if allowDuplicate then
        ImGui.SameLine()
        if ImGui.Button('Duplicate', 78, 0) then duplicateIndex = index end
    end
    ImGui.Spacing()
    return swapWith, duplicateIndex
end

function addGroupMembersToNamedRoster(roster)
    if type(roster) ~= 'table' then return 0 end
    local seen = {}
    local selfName = (safeCall(function() return mq.TLO.Me.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Me.Name() end, '') or ''):lower()
    if selfName ~= '' then seen[selfName] = true end
    for _, row in ipairs(roster) do
        local name = type(row) == 'table' and trim(row.name or row.text or '') or trim(row)
        if name ~= '' then seen[name:lower()] = true end
    end
    local added = 0
    local count = tonumber(safeCall(function() return mq.TLO.Group.Members() end, 0) or 0) or 0
    for i = 1, count do
        local name = trim(safeCall(function() return mq.TLO.Group.Member(i).Name() end, '') or '')
        if name ~= '' and not seen[name:lower()] then
            seen[name:lower()] = true
            table.insert(roster, { name = name, enabled = true })
            added = added + 1
        end
    end
    if added > 0 then markConfigDirty() end
    return added
end

function getCachedLivePets()
    local now = mq.gettime()
    if state.uiCachedPets and (now - (state.uiCachedPetsAt or 0)) < 250 then
        return state.uiCachedPets
    end
    state.uiCachedPets = config.petFeaturesEnabled and getLivePets() or {}
    state.uiCachedPetsAt = now
    return state.uiCachedPets
end

function getCachedBags(force)
    local now = mq.gettime()
    if not force and state.uiCachedBags and (now - (state.uiCachedBagsAt or 0)) < 400 then
        return state.uiCachedBags
    end
    state.uiCachedBags = scanBags()
    state.uiCachedBagsAt = now
    return state.uiCachedBags
end

-- The summary draws every frame; target checks are too costly to repeat that often.
function getCachedDashboardTarget()
    local now = mq.gettime()
    if not state.dashboardTargetAt or now - state.dashboardTargetAt >= 200 then
        state.dashboardTarget, state.dashboardTargetAt = getDashboardTarget(), now
    end
    return state.dashboardTarget
end

function getDashboardTarget()
    if config.huntEnabled then
        local huntTarget = getCurrentHuntTarget()
        if huntTarget then return huntTarget end
    end
    local target = mq.TLO.Target
    local id = tonumber(safeCall(function() return target.ID() end, 0) or 0) or 0
    if id <= 0 then return nil end
    local name = safeCall(function() return target.CleanName() end, nil)
        or safeCall(function() return target.Name() end, 'Target')
        or 'Target'
    local pct = tonumber(safeCall(function() return target.PctHPs() end, nil)) or 0
    local distance = tonumber(safeCall(function() return target.Distance3D() end, nil)
        or safeCall(function() return target.Distance() end, 0) or 0) or 0
    return {
        id = id,
        name = name,
        hp = pct,
        displayHp = pct,
        distance = distance,
    }
end

function drawPetCommandsTab(spells, busy)
    ensurePetCommandSets()
    local activeIndex = tonumber(config.petCommandSetIndex or 1) or 1
    local activeSet = getActivePetCommandSet()

    ImGui.Text('Pet Commands')
    wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Create reusable command sets so you can switch pet setups without retyping rows.')

    if collapsible('Pet Attack Command') then
        config.petAttackCmd = track(settingsInputText('Command to send pets at target', 'petattackcmd', config.petAttackCmd, 64), config.petAttackCmd)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Used whenever pets are told to attack (assist + hunting). Default: /pet attack. Example for multi-pet servers: #petcmd attack')
    end

    if collapsible('Pet Assist / Recall') then
        config.autoPetAssist = track(ImGui.Checkbox('Auto /pet attack my current target##petassistauto', config.autoPetAssist), config.autoPetAssist)
        config.petAssistCooldownSec = track(ImGui.SliderInt('Pet assist refresh (sec)##petassistrefresh', config.petAssistCooldownSec, 1, 30), config.petAssistCooldownSec)
        config.petRecallDistance = track(ImGui.SliderInt('Summon Companion distance##petrecalldist', config.petRecallDistance, 10, 250), config.petRecallDistance)
        config.summonCompanionCooldownSec = track(ImGui.SliderInt('Summon Companion cooldown##petrecallcooldown', config.summonCompanionCooldownSec, 5, 120), config.summonCompanionCooldownSec)
        config.summonCompanionAAName = track(ImGui.InputText('Summon Companion AA name##petrecallaa', config.summonCompanionAAName, 64), config.summonCompanionAAName)
        config.summonCompanionCmd = track(settingsInputText('Summon Companion fallback cmd', 'petrecallcmd', config.summonCompanionCmd, 64), config.summonCompanionCmd)
    end

    if collapsible('Hunting Start Autoassist') then
        config.huntPetAutoassistOnStart = track(ImGui.Checkbox('Send character autoassist command when hunting starts##petcmdautoassist', config.huntPetAutoassistOnStart), config.huntPetAutoassistOnStart)
        config.huntPetAutoassistCmd = track(settingsInputText('Character autoassist command', 'petcmdautoassistcmd', config.huntPetAutoassistCmd, 128), config.huntPetAutoassistCmd)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Placeholders: {name}, {character}, {characterName}')
    end

    if collapsible('Command Sets') then
        local preview = string.format('%d. %s', activeIndex, activeSet and activeSet.name or 'No Set')
        ImGui.SetNextItemWidth(280)
        if ImGui.BeginCombo('Active command set##petcmdsetcombo', preview) then
            for i, set in ipairs(config.petCommandSets or {}) do
                local label = string.format('%d. %s##petcmdsetitem%d', i, set.name or ('Command Set ' .. tostring(i)), i)
                local selected = (i == activeIndex)
                if ImGui.Selectable(label, selected) then
                    switchPetCommandSet(i)
                    activeIndex = i
                    activeSet = config.petCommandSets[i]
                    markConfigDirty()
                end
                if selected then ImGui.SetItemDefaultFocus() end
            end
            ImGui.EndCombo()
        end

        activeIndex = tonumber(config.petCommandSetIndex or 1) or 1
        activeSet = getActivePetCommandSet()
        if activeSet then
            ImGui.SetNextItemWidth(280)
            local newName, nameChanged = ImGui.InputText('Set name##petcmdsetname', activeSet.name or '', 64)
            if nameChanged then
                activeSet.name = newName
                markConfigDirty()
            end

            activeSet.runOnHuntStart = track(ImGui.Checkbox('Run this command set when hunting first starts##petcmdsetrunhunt', activeSet.runOnHuntStart == true), activeSet.runOnHuntStart == true)
            config.petCommandsRunOnHuntStart = activeSet.runOnHuntStart == true
            ImGui.SetNextItemWidth(280)
            config.petCommandDelayMs = track(ImGui.SliderInt('Delay between pet commands (ms)', config.petCommandDelayMs, 0, 2000), config.petCommandDelayMs)
            if not config.petFeaturesEnabled then
                wrappedTextColored(0.85, 0.65, 0.25, 1.0, 'Pet features are globally disabled. Manual sends still work, but hunt-start sends are skipped.')
            end

            if ImGui.Button('Add Set') then
                table.insert(config.petCommandSets, makePetCommandSet('New Set ' .. tostring(#config.petCommandSets + 1), {}, false))
                switchPetCommandSet(#config.petCommandSets)
                markConfigDirty()
            end
            ImGui.SameLine()
            if ImGui.Button('Duplicate Set') then
                table.insert(config.petCommandSets, makePetCommandSet((activeSet.name or 'Command Set') .. ' Copy', activeSet.commands or {}, activeSet.runOnHuntStart == true))
                switchPetCommandSet(#config.petCommandSets)
                markConfigDirty()
            end
            ImGui.SameLine()
            if ImGui.Button('Delete Set') then
                if #(config.petCommandSets or {}) > 1 then
                    table.remove(config.petCommandSets, activeIndex)
                    switchPetCommandSet(math.min(activeIndex, #config.petCommandSets))
                    markConfigDirty()
                else
                    mq.cmd('/echo \ay[Droid Bot]\ax Keep at least one pet command set.')
                end
            end
        end -- activeSet guard
    end     -- Command Sets collapsible

    activeIndex = tonumber(config.petCommandSetIndex or 1) or 1
    activeSet = getActivePetCommandSet()
    if not activeSet then return end

    if collapsible('Commands in Active Set') then
        if ImGui.Button('Add Command') then
            table.insert(activeSet.commands, { command = '', enabled = true })
            ensurePetCommandSets()
            markConfigDirty()
        end
        sameLineIfRoom(150)
        if ImGui.Button('Send Active Set Now') then
            queueAction({ type = 'petcommands', reason = 'manual', onlyEnabled = true, setIndex = activeIndex })
        end

        local removeCommandIndex, moveCommandFrom, moveCommandTo = nil, nil, nil
        local cmdCount = #(activeSet.commands or {})
        for i, row in ipairs(activeSet.commands or {}) do
            if type(row) ~= 'table' then
                row = { command = tostring(row or ''), enabled = true }
                activeSet.commands[i] = row
            end

            ImGui.PushID('petcmd_' .. tostring(activeIndex) .. '_' .. i)
            row.enabled = track(ImGui.Checkbox('##enabled', row.enabled ~= false), row.enabled ~= false)
            ImGui.SameLine()

            ImGui.SetNextItemWidth(-198)
            local oldCommand = row.command or ''
            local newCommand, changed = ImGui.InputText('##command', oldCommand, 256)
            if changed then
                row.command = newCommand
                markConfigDirty()
            end

            ImGui.SameLine()
            if i <= 1 then ImGui.BeginDisabled() end
            if ImGui.Button('^', 22, 0) and i > 1 then moveCommandFrom, moveCommandTo = i, i - 1 end
            if i <= 1 then ImGui.EndDisabled() end
            ImGui.SameLine()
            if i >= cmdCount then ImGui.BeginDisabled() end
            if ImGui.Button('v', 22, 0) and i < cmdCount then moveCommandFrom, moveCommandTo = i, i + 1 end
            if i >= cmdCount then ImGui.EndDisabled() end

            ImGui.SameLine()
            if ImGui.Button('Send', 50, 0) then
                queueAction({ type = 'petcommand', command = row.command or '', echoIfEmpty = true })
            end

            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then
                removeCommandIndex = i
            end

            ImGui.PopID()
        end

        if moveCommandFrom and moveCommandTo then
            swapListRows(activeSet.commands, moveCommandFrom, moveCommandTo)
            ensurePetCommandSets()
        elseif removeCommandIndex then
            table.remove(activeSet.commands, removeCommandIndex)
            ensurePetCommandSets()
            markConfigDirty()
        end
    end -- Commands collapsible

    ImGui.Spacing()
    if ImGui.Button('Save now##petcommands') then
        ensurePetCommandSets()
        state.dirty = not saveConfig()
    end
    ImGui.SameLine()
    if state.dirty then
        ImGui.TextColored(0.85, 0.75, 0.15, 1.0, 'unsaved changes...')
    else
        ImGui.TextColored(0.4, 0.7, 0.4, 1.0, 'saved')
    end
end

function damageRotationMatches(entry, query, enabledOnly)
    if enabledOnly and type(entry) == 'table' and entry.enabled == false then return false end
    if query == '' then return true end
    local text = tostring(damageEntryName(entry)):lower() .. ' ' .. damageKindLabel(damageEntryKind(entry)):lower()
    return text:find(query, 1, true) ~= nil
end

function damageManualBusy(busy, targetId)
    if not busy then return false end
    if not targetId or isCasting() or actionQueueCount() ~= 1 then return true end
    local queue, head = normalizeActionQueueBounds()
    local nextAction = queue[head]
    return not nextAction or nextAction.type ~= 'huntdamage' or nextAction.targetId ~= targetId
end

function drawDamageSpellsTab(spells, busy)
    refreshClickyItems(false)
    local target = config.huntEnabled and getCurrentHuntTarget() or getOffensiveActionTarget()
    local castBusy = damageManualBusy(busy, target and target.id)

    config.huntCastDamageSpells = track(
        ImGui.Checkbox('Use damage rotation while hunting##damagetab_enable', config.huntCastDamageSpells),
        config.huntCastDamageSpells)
    config.droidAssistCastDamage = track(
        ImGui.Checkbox('Use damage rotation while assisting##damagetab_assist_enable', config.droidAssistCastDamage),
        config.droidAssistCastDamage)

    if collapsible('Global Damage Settings') then
        config.huntDamageCastCooldownSec = track(
            ImGui.SliderInt('Global damage cooldown (sec)', config.huntDamageCastCooldownSec, 1, 30),
            config.huntDamageCastCooldownSec)
        config.huntMinManaPct = track(
            ImGui.SliderInt('Minimum mana % to cast spells', config.huntMinManaPct, 0, 100),
            config.huntMinManaPct)
        config.huntNukeStopMobHpPct = track(
            ImGui.SliderInt('Stop damage below target HP %', config.huntNukeStopMobHpPct, 0, 50),
            config.huntNukeStopMobHpPct)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0,
            'Mana minimum applies to spells only. Items, AAs, and combat abilities use readiness/cooldowns instead.')
    end

    if collapsible('Damage Rotation', true) then
        ImGui.SetNextItemWidth(130)
        if ImGui.BeginCombo('##rotation_add', 'Add action') then
            for _, kind in ipairs({'spell', 'item', 'aa', 'combat'}) do
                if ImGui.Selectable(damageKindLabel(kind), false) then
                    local entry = {kind = kind, enabled = true, minTargetHp = 10, maxTargetHp = 100,
                        cooldownSec = 0, targetEffect = ''}
                    entry[kind] = ''
                    if kind == 'aa' or kind == 'combat' then entry.command = '' end
                    table.insert(config.huntDamageSpells, entry)
                    state.damageRotationSearch = ''
                    markConfigDirty()
                end
            end
            ImGui.EndCombo()
        end
        local toolbarWidth = ImGui.GetContentRegionAvail()
        if toolbarWidth >= 290 then ImGui.SameLine() end
        if ImGui.Button('Rescan') then
            refreshClickyItems(true)
            refreshDamageAbilityLists(true)
        end
        ImGui.SameLine()
        local nukeNowDisabled = castBusy or not target or (#config.huntDamageSpells == 0)
        if nukeNowDisabled then ImGui.BeginDisabled() end
        if ImGui.Button('Use Next') and not nukeNowDisabled then
            local name, kind, command, targetEffect, entry = nextHuntDamageSpell(target, true)
            if hasSpell(name) and target then
                queueAction({ type = 'huntdamage', manual = true, name = name, kind = kind, command = command, targetEffect = targetEffect, entry = entry, targetId = target.id })
            end
        end
        if nukeNowDisabled then ImGui.EndDisabled() end

        if not target then
            wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'No target right now; Cast/Use buttons activate once you have one.')
        end

        ImGui.SetNextItemWidth(-1)
        state.damageRotationSearch = ImGui.InputTextWithHint('##damage_rotation_search', 'Search actions by name or type',
            state.damageRotationSearch or '')
        state.damageRotationEnabledOnly = ImGui.Checkbox('Only enabled actions##damage_rotation_enabled_only',
            state.damageRotationEnabledOnly == true)
        local query = trim(state.damageRotationSearch):lower()
        local visible = {}
        for i, entry in ipairs(config.huntDamageSpells) do
            if damageRotationMatches(entry, query, state.damageRotationEnabledOnly) then visible[#visible + 1] = i end
        end
        if #visible == 0 then
            ImGui.TextDisabled(#config.huntDamageSpells == 0 and 'No actions added.' or 'No actions match the filters.')
        elseif #visible < #config.huntDamageSpells then
            ImGui.TextDisabled(string.format('%d of %d actions', #visible, #config.huntDamageSpells))
        end
        ImGui.Separator()

        local clickies = state.clickyItems or {}
        local removeDamageIndex, moveDamageFrom, moveDamageTo, duplicateDamageIndex
        refreshDamageAbilityLists(false)

        for _, i in ipairs(visible) do
            local entry = config.huntDamageSpells[i]
            if type(entry) ~= 'table' then
                entry = {kind = 'spell', spell = tostring(entry or ''), enabled = true, minTargetHp = 10,
                    maxTargetHp = 100, cooldownSec = 0, targetEffect = ''}
                config.huntDamageSpells[i] = entry
            end
            entry.kind = normalizeDamageKind(entry.kind)
            entry.minTargetHp = tonumber(entry.minTargetHp or 10) or 10
            entry.maxTargetHp = tonumber(entry.maxTargetHp or 100) or 100
            entry.cooldownSec = tonumber(entry.cooldownSec or 0) or 0
            entry.targetEffect = damageEntryTargetEffect(entry)
            local kind = damageEntryKind(entry)
            local name = damageEntryName(entry)
            local command = damageEntryCommand(entry)

            ImGui.PushID('huntdamage_' .. i)
            entry.enabled = track(ImGui.Checkbox('##enabled', entry.enabled ~= false), entry.enabled ~= false)
            ImGui.SameLine()

            local kindText = 'SPELL'
            if kind == 'item' then kindText = 'ITEM'
            elseif kind == 'aa' then kindText = 'AA'
            elseif kind == 'combat' and damageSkillAvailable(name) and damageCombatId(name) <= 0 then kindText = 'SKILL'
            elseif kind == 'combat' then kindText = 'COMBAT' end

            local rowWidth = ImGui.GetContentRegionAvail()
            local summaryName = hasSpell(name) and name or '(not set)'
            local summaryLimit = math.max(7, math.floor((rowWidth - (rowWidth >= 410 and 260 or 142)) / 7))
            if #summaryName > summaryLimit then summaryName = summaryName:sub(1, summaryLimit - 3) .. '...' end
            local headerLabel
            if rowWidth >= 410 then
                headerLabel = string.format('%02d  %s  %s  HP %d-%d  CD %ds###entry_%d',
                    i, kindText, summaryName, entry.minTargetHp, entry.maxTargetHp, entry.cooldownSec, i)
            else
                headerLabel = string.format('%02d  %s  %s###entry_%d', i, kindText, summaryName, i)
            end

            local openEntry = ImGui.TreeNodeEx(headerLabel, ImGuiTreeNodeFlags.FramePadding)

            local buttonX = math.max(ImGui.GetCursorPosX() + 8, ImGui.GetWindowWidth() - 122)
            ImGui.SameLine(buttonX)
            local castDisabled = castBusy or not target or not hasSpell(name)
                or (kind == 'spell' and not huntDamageManaAllowed(entry))
            if castDisabled then ImGui.BeginDisabled() end
            local actionLabel = kind == 'item' and 'Click' or (kind == 'aa' and 'Use' or (kind == 'combat' and 'Use' or 'Cast'))
            if ImGui.Button(actionLabel, 55, 0) then
                queueAction({ type = 'huntdamage', manual = true, name = name, kind = kind, command = command, targetEffect = damageEntryTargetEffect(entry), entry = entry, targetId = target and target.id or 0 })
            end
            if castDisabled then ImGui.EndDisabled() end

            ImGui.SameLine()
            if ImGui.Button('X', 28, 0) then
                removeDamageIndex = i
            end

            if openEntry then
                ImGui.Indent(16)
                local swapTarget, dupTarget = drawExpandedRowOrderControls(config.huntDamageSpells, i, true)
                if swapTarget then moveDamageFrom, moveDamageTo = i, swapTarget end
                if dupTarget then duplicateDamageIndex = dupTarget end
                local oldName = name

                local fieldLabel = kindText == 'SKILL' and 'Ability' or damageKindLabel(kind)
                drawDroidBotField(fieldLabel)
                if kind == 'item' then
                    local preview = hasSpell(name) and name or '(pick item)'
                    if ImGui.BeginCombo('##itemcombo', preview) then
                        if ImGui.Selectable('(none)', not hasSpell(name)) then
                            name = ''
                        end
                        for _, ci in ipairs(clickies) do
                            local selected = (name == ci.name)
                            local label = string.format('%s  [%s]##dci_%s', ci.name, ci.source, ci.name)
                            if ImGui.Selectable(label, selected) then
                                name = ci.name
                            end
                            if selected then ImGui.SetItemDefaultFocus() end
                        end
                        ImGui.EndCombo()
                    end
                elseif kind == 'aa' then
                    name = damageAbilityCombo('##aacombo', name, state.damageAAs, '(pick AA)')
                elseif kind == 'combat' then
                    name = damageAbilityCombo('##combatcombo', name, state.damageCombatAbilities, '(pick combat/skill)')
                else
                    name = spellCombo('##spell', name, spells)
                    if name ~= oldName then
                        entry.targetEffect = damageSpellSkipEffect(name, oldName, entry.targetEffect)
                    end
                end

                if kind == 'aa' or kind == 'combat' then
                    drawDroidBotField('Name / ID')
                    local typed = track(ImGui.InputText('##abilityname', name or '', 128), name or '')
                    if typed ~= (name or '') then name = typed end

                    drawDroidBotField('Command')
                    entry.command = track(ImGui.InputText('##abilitycmd', command or '', 128), command or '')
                end

                drawDroidBotField('Skip target effect')
                entry.targetEffect = track(ImGui.InputText('##targeteffect', entry.targetEffect or '', 128), entry.targetEffect or '')
                wrappedTextColored(0.60, 0.60, 0.60, 1.0,
                    'Optional: skip this entry while the target already has this buff/debuff.')

                -- Persist back into whichever field this kind uses.
                if name ~= oldName then
                    if kind == 'item' then entry.item = name
                    elseif kind == 'aa' then entry.aa = name
                    elseif kind == 'combat' then entry.combat = name
                    else entry.spell = name end
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end

                drawDroidBotField('Min target HP %')
                entry.minTargetHp = track(ImGui.SliderInt('##minhp', entry.minTargetHp, 0, 100), entry.minTargetHp)
                drawDroidBotField('Max target HP %')
                entry.maxTargetHp = track(ImGui.SliderInt('##maxhp', entry.maxTargetHp, 0, 100), entry.maxTargetHp)
                if entry.maxTargetHp < entry.minTargetHp then entry.maxTargetHp = entry.minTargetHp end
                if kind == 'spell' then
                    local minMana = math.max(0, math.min(100, math.floor(tonumber(entry.minManaPct) or 0)))
                    drawDroidBotField('Min mana %')
                    entry.minManaPct = track(ImGui.SliderInt('##minmana', minMana, 0, 100), minMana)
                end
                drawDroidBotField('Per-entry cooldown sec')
                entry.cooldownSec = track(ImGui.SliderInt('##cooldown', entry.cooldownSec, 0, 900), entry.cooldownSec)
                ImGui.Unindent(16)
                ImGui.TreePop()
            end

            ImGui.Separator()
            ImGui.PopID()
        end

        if moveDamageFrom and moveDamageTo then
            swapListRows(config.huntDamageSpells, moveDamageFrom, moveDamageTo)
        elseif duplicateDamageIndex then
            local copy = cloneTableRow(config.huntDamageSpells[duplicateDamageIndex])
            copy.lastUsedAt = nil
            table.insert(config.huntDamageSpells, duplicateDamageIndex + 1, copy)
            markConfigDirty()
        elseif removeDamageIndex then
            table.remove(config.huntDamageSpells, removeDamageIndex)
            if state.huntDamageIndex > #config.huntDamageSpells then
                state.huntDamageIndex = math.max(1, #config.huntDamageSpells)
            end
            markConfigDirty()
        end
    end -- Damage Rotation

    -- Detected clicky items, for quick adding as item damage.
    if collapsible('Detected Clicky Items', false) then
        local clickies = state.clickyItems or {}
        if #clickies == 0 then
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                'No click-effect items detected on the last scan. Use Rescan after equipping or looting clickies.')
        else
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                string.format('%d click-effect item(s) found. "Add" puts one into the rotation above as item damage.', #clickies))
            for _, ci in ipairs(clickies) do
                ImGui.PushID('dmgclicky_' .. ci.name)
                local already = false
                for _, e in ipairs(config.huntDamageSpells) do
                    if type(e) == 'table' and damageEntryKind(e) == 'item' and damageEntryName(e) == ci.name then
                        already = true; break
                    end
                end
                if already then ImGui.BeginDisabled() end
                if ImGui.Button(already and 'Added' or 'Add', 70, 0) then
                    table.insert(config.huntDamageSpells,
                        { kind = 'item', item = ci.name, enabled = true, minTargetHp = 10, maxTargetHp = 100, cooldownSec = 0 })
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end
                if already then ImGui.EndDisabled() end

                ImGui.SameLine()
                local ciDetail = string.format('%s  [%s]', ci.name, ci.source)
                if hasSpell(ci.clickySpell) then
                    ciDetail = ciDetail .. ' -> ' .. ci.clickySpell
                end
                wrappedTextColored(0.55, 0.65, 0.85, 1.0, ciDetail)
                ImGui.PopID()
            end
        end
    end -- Detected Clicky Items
end

function droidAssistMasterLabel()
    local name = trim(config.droidAssistMaster or '')
    local id = tonumber(config.droidAssistMasterID or 0) or 0
    if name == '' then return 'none' end
    if id > 0 then return string.format('%s [%d]', name, id) end
    return name
end

function droidAssistMasterSpawn(masterId)
    masterId = tonumber(masterId or 0) or 0
    if masterId <= 0 then return nil end

    local spawn = safeCall(function() return mq.TLO.Spawn(string.format('id %d', masterId)) end, nil)
    if not spawn then return nil end
    if not safeCall(function() return spawn() end, false) then return nil end
    return spawn
end

function droidAssistResolveMaster(targetIfMissing)
    local name = trim(config.droidAssistMaster or '')
    local id = tonumber(config.droidAssistMasterID) or 0
    local selfId = tonumber(mq.TLO.Me.ID()) or 0
    local function validMaster(spawn)
        if not spawn then return nil end
        local spawnId = tonumber(safeCall(function() return spawn.ID() end, nil)) or 0
        if spawnId <= 0 or spawnId == selfId or safeCall(function() return spawn.Type() end, '') ~= 'PC' then return nil end
        local actual = safeCall(function() return spawn.CleanName() end, nil)
            or safeCall(function() return spawn.Name() end, '')
        if actual == '' or (name ~= '' and actual:lower() ~= name:lower()) then return nil end
        return spawnId, actual
    end

    local masterId, actual = validMaster(droidAssistMasterSpawn(id))
    if not masterId and targetIfMissing and name ~= '' then
        masterId, actual = validMaster(safeCall(function() return mq.TLO.Spawn('pc =' .. name) end, nil))
    end
    if not masterId then return false, 0, name end
    config.droidAssistMasterID = masterId
    if config.droidAssistMaster ~= actual then
        config.droidAssistMaster = actual
        markConfigDirty()
    end
    return true, masterId, actual
end

function droidAssistFormatLocationValue(value)
    value = tonumber(value)
    if not value then return '0' end
    return string.format('%.2f', value)
end

function releaseDroidAssistFollow()
    if not state.droidAssistFollowMasterId then return end
    state.droidAssistFollowMasterId = nil
    state.droidAssistFollowing = false
    local cmd = trim(config.droidAssistFollowOffCmd or '/afollow off')
    if cmd ~= '' then mq.cmd(cmd) end
end

function releaseDroidAssistStick()
    local ownedId = state.droidAssistStickTargetId
    if not ownedId then return end
    state.droidAssistStickTargetId = nil
    local activeId = tonumber(safeCall(function() return mq.TLO.Stick.StickTarget() end, nil)) or 0
    if activeId > 0 and activeId ~= ownedId then return end
    local cmd = trim(config.droidAssistStickOffCmd or '/squelch /stick off')
    if cmd ~= '' then mq.cmd(cmd) end
end

function droidAssistWarpFollowPulse(masterId, masterName)
    if isCasting() or healIsPending() or actionQueueCount() > 0 then return true end
    local spawn = droidAssistMasterSpawn(masterId)
    if not spawn then
        state.droidAssistStatus = 'Master spawn unavailable.'
        return true
    end

    local distance = tonumber(safeCall(function() return spawn.Distance3D() end, nil)
        or safeCall(function() return spawn.Distance() end, 0)
        or 0) or 0
    local threshold = tonumber(config.droidAssistWarpFollowDistance or 75) or 75
    if distance <= threshold then
        state.droidAssistFollowing = false
        state.droidAssistStatus = string.format('Near %s (%.1f).', masterName or 'master', distance)
        return true
    end

    releaseDroidAssistFollow()

    if selectedMovementMode() == 'nav' then
        if mq.gettime() < (state.assistNavRetryAt or 0) then return true end
        state.droidAssistStatus = string.format('Navigating to %s.', masterName or 'master')
        navToTargetId(masterId, math.min(threshold, config.navStopDistance), nil, function()
            return config.droidAssistEnabled and config.droidAssistFollowEnabled and config.droidAssistFollowUseWarp
                and tonumber(config.droidAssistMasterID) == masterId and not state.bagVendorBusy and not isCasting() and not healIsPending()
                and not mq.TLO.Me.Combat()
        end, function(arrived, reason, travelled)
            state.droidAssistFollowing = false
            state.droidAssistStatus = arrived and string.format('Near %s.', masterName or 'master') or reason
            if travelled then bumpMetric('droidFollowStarts') end
            if not arrived then state.assistNavRetryAt = mq.gettime() + 2000 end
        end)
        return true
    end

    local x = safeCall(function() return spawn.X() end, nil)
    local y = safeCall(function() return spawn.Y() end, nil)
    local z = safeCall(function() return spawn.Z() end, nil)
    if not x or not y or not z then
        state.droidAssistStatus = 'Master location unavailable.'
        return true
    end

    local moved = moveToXYZByMode(x, y, z, {
        rwarpLocTemplate = config.droidAssistWarpFollowCmdTemplate
            :gsub('{id}', tostring(masterId or 0))
            :gsub('{name}', masterName or ''),
        distance = math.min(threshold, tonumber(config.navStopDistance or 12) or 12),
        settleMs = tonumber(config.rwarpSettleMs or 1000) or 1000,
    })
    state.droidAssistFollowing = false
    state.droidAssistStatus = string.format('%s to %s (%.1f).',
        moved and movementModeLabel(selectedMovementMode()) or 'Movement failed',
        masterName or 'master',
        distance)
    bumpMetric('droidFollowStarts')
    return true
end

function droidAssistSetMasterFromTarget()
    local targetType = safeCall(function() return mq.TLO.Target.Type() end, '') or ''
    local targetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    local targetName = safeCall(function() return mq.TLO.Target.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Target.Name() end, '')
        or ''
    if targetType ~= 'PC' or targetId <= 0 or targetId == tonumber(mq.TLO.Me.ID())
        or trim(targetName or '') == '' then
        echoStatus('warn', 'Assist: target another player character first.')
        return false
    end

    config.droidAssistMaster = targetName
    config.droidAssistMasterID = targetId
    selectHealthWatchMode('assist')
    markConfigDirty()
    state.droidAssistStatus = string.format('Master set to %s.', targetName)
    echoStatus('success', 'Assist master set to %s [%d].', targetName, targetId)
    return true
end

function droidAssistStopMovement(sit, suppressAutoSit)
    local attackOff = trim(config.droidAssistStopAttackCmd or '/attack off')
    if attackOff ~= '' then mq.cmd(attackOff) end
    releaseDroidAssistStick()
    releaseDroidAssistFollow()
    state.droidAssistFollowing = false
    state.droidAssistLastTargetId = 0
    state.droidAssistLastMasterId = nil
    if sit or (not suppressAutoSit and config.droidAssistSitWhenStopped) then mq.cmd('/sit on') end
end

function droidAssistFollowPulse(masterId, masterName)
    if not config.droidAssistFollowEnabled then
        releaseDroidAssistFollow()
        return
    end
    if state.droidAssistFollowMasterId and state.droidAssistFollowMasterId ~= masterId then
        releaseDroidAssistFollow()
    end
    if isCasting() or healIsPending() or actionQueueCount() > 0 then return end
    if safeCall(function() return mq.TLO.Me.Combat() end, false) == true then return end
    if config.droidAssistFollowUseWarp then
        releaseDroidAssistFollow()
        droidAssistWarpFollowPulse(masterId, masterName)
        return
    end
    if safeCall(function() return mq.TLO.AdvPath.Following() end, false) == true then return end

    if config.droidAssistStandToFollow and not safeCall(function() return mq.TLO.Me.Standing() end, true) then
        mq.cmd('/stand on')
    end
    releaseDroidAssistStick()

    local cmd = trim(config.droidAssistFollowCmdTemplate or '/afollow spawn {id}')
    if cmd == '' then return end
    cmd = cmd:gsub('{id}', tostring(masterId or 0)):gsub('{name}', masterName or '')
    mq.cmd(cmd)
    state.droidAssistFollowMasterId = masterId
    state.droidAssistFollowing = true
    state.droidAssistStatus = string.format('Following %s.', masterName or 'master')
    bumpMetric('droidFollowStarts')
end

function droidAssistTargetAllowed(target, targetName)
    if not target then return false end
    if config.huntSkipPets ~= false and huntSpawnHasMaster(target) then return false end
    local name = tostring(targetName or '')
    if huntGuardProtected(name) then return false end
    if not config.huntDefendAgainstIgnored and mobIsBlacklisted(name) then return false end
    local class = tostring(safeCall(function() return target.Class.Name() end, '') or ''):lower()
    if class:find('merchant', 1, true) or class:find('banker', 1, true)
        or class:find('guildmaster', 1, true) or class:find('tribute master', 1, true) then
        return false
    end
    return true
end

function droidAssistCombatPulse(masterId, masterName)
    if not config.droidAssistCombatEnabled then
        if (state.droidAssistLastTargetId or 0) > 0 then droidAssistStopMovement(false, true) end
        return false
    end
    if actionQueueCount() > 0 or isCasting() then
        state.droidAssistStatus = 'Waiting for Droid Bot action/cast.'
        return true
    end

    local function canAssist()
        return state.running and config.droidAssistEnabled and not mq.TLO.Me.Zoning() and not isDroidBotFeigning()
    end
    if not canAssist() then return end
    local assistId
    if tonumber(safeCall(function() return mq.TLO.Group.MainAssist.ID() end, nil)) == masterId then
        assistId = tonumber(safeCall(function() return mq.TLO.Me.GroupAssistTarget.ID() end, nil))
    end
    if assistId and assistId > 0 then
        if not selectActionTarget(assistId, config.droidAssistTargetWaitMs or 250) then assistId = 0 end
    elseif assistId == nil then
        local previousId = tonumber(mq.TLO.Target.ID()) or 0
        local confirmed = previousId > 0 and previousId == state.droidAssistLastTargetId
            and masterId == state.droidAssistLastMasterId
        local waitMs = config.droidAssistTargetWaitMs or 250
        if previousId > 0 and not confirmed then
            mq.cmd('/target clear')
            mq.delay(waitMs, function() return (tonumber(mq.TLO.Target.ID()) or 0) == 0 end)
            if (tonumber(mq.TLO.Target.ID()) or 0) > 0 then return end
            previousId = 0
        end
        if not canAssist() then return end
        mq.cmdf('/assist %s', masterName)
        mq.delay(waitMs, function()
            return (tonumber(mq.TLO.Target.ID()) or 0) ~= previousId
        end)
    end
    if not canAssist() then return end

    local targetType = safeCall(function() return mq.TLO.Target.Type() end, '') or ''
    local _, targetHp = huntNpcHealth(mq.TLO.Target)
    local targetId = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    local targetName = safeCall(function() return mq.TLO.Target.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Target.Name() end, 'target')
        or 'target'
    local threshold = tonumber(config.droidAssistAssistAtPct or 98) or 98

    if targetType == 'NPC' and targetId > 0 and (not assistId or assistId == targetId)
        and targetHp and targetHp <= threshold
        and droidAssistTargetAllowed(mq.TLO.Target, targetName) then
        releaseDroidAssistFollow()
        if not config.droidAssistUseStick or state.droidAssistStickTargetId ~= targetId then releaseDroidAssistStick() end

        if config.droidAssistUseStick then
            local stickStatus = tostring(safeCall(function() return mq.TLO.Stick.Status() end, 'OFF') or 'OFF')
            if stickStatus == 'OFF' and trim(config.droidAssistStickCmd or '') ~= '' then
                mq.cmdf('/stick %s', config.droidAssistStickCmd)
                state.droidAssistStickTargetId = targetId
            end
        end
        if not safeCall(function() return mq.TLO.Me.Combat() end, false) and trim(config.droidAssistAttackCmd or '') ~= '' then
            mq.cmd(config.droidAssistAttackCmd)
            bumpMetric('meleeCommands')
        end
        if state.droidAssistLastTargetId ~= targetId then
            bumpMetric('droidAssistEngages')
            recordEvent('info', string.format('Assist engaged %s at %d%% HP.', targetName, targetHp))
        end
        state.droidAssistLastTargetId = targetId
        state.droidAssistLastMasterId = masterId
        state.droidAssistStatus = string.format('Assisting %s at %d%%.', targetName, targetHp)
        return true
    end

    if state.droidAssistLastTargetId > 0 or safeCall(function() return mq.TLO.Me.Combat() end, false) then
        local attackOff = trim(config.droidAssistStopAttackCmd or '/attack off')
        if attackOff ~= '' then mq.cmd(attackOff) end
    end
    releaseDroidAssistStick()
    state.droidAssistLastTargetId = 0
    state.droidAssistStatus = string.format('Waiting for %s target <= %d%%.', masterName or 'master', threshold)
end

function pulseDroidAssistDamage()
    if not config.droidAssistEnabled or not config.droidAssistCombatEnabled or not config.droidAssistCastDamage then return end
    local targetId = tonumber(state.droidAssistLastTargetId or 0) or 0
    if targetId <= 0 or tonumber(mq.TLO.Target.ID()) ~= targetId or isCasting() or healIsPending() then return end
    tryHuntMeleeSkill(targetId, true)
    if not huntActionIsPending('huntdamage') and cooldownReady('hunt_damage_global', config.huntDamageCastCooldownSec) then
        local target = getOffensiveActionTarget()
        if target and target.id == targetId then
            local name, kind, command, targetEffect, entry = nextHuntDamageSpell(target, true)
            if hasSpell(name) then
                queueAction({
                    type = 'huntdamage',
                    assist = true,
                    name = name,
                    kind = kind,
                    command = command,
                    targetEffect = targetEffect,
                    entry = entry,
                    targetId = target.id,
                })
            end
        end
    end
end

function checkDroidAssist()
    if not config.droidAssistEnabled or state.pendingNavRoute or state.bagVendorBusy then return end
    if config.droidAssistPauseDuringHunt and config.huntEnabled then
        state.droidAssistStatus = 'Paused while hunting.'
        return
    end
    local now = mq.gettime()
    if (now - (state.droidAssistLastPulse or 0)) < (config.droidAssistPulseMs or 500) then return end
    state.droidAssistLastPulse = now

    local ok, masterId, masterName = droidAssistResolveMaster(true)
    if not ok then
        if state.droidAssistFollowing or (state.droidAssistLastTargetId or 0) > 0 then
            droidAssistStopMovement(false, true)
        end
        state.droidAssistStatus = 'No valid assist master.'
        return
    end

    if not config.droidAssistFollowEnabled then releaseDroidAssistFollow() end
    if navigationActive() then return end
    if droidAssistCombatPulse(masterId, masterName) then
        pulseDroidAssistDamage()
    else
        droidAssistFollowPulse(masterId, masterName)
    end
end

function droidAssistCommand(args)
    local sub = trim(args[2] or 'help'):lower()
    local value = trim(args[3] or ''):lower()
    if sub == 'set' or sub == 'master' then
        droidAssistSetMasterFromTarget()
    elseif sub == 'on' or sub == 'start' then
        config.droidAssistFollowEnabled = true
        config.droidAssistCombatEnabled = true
        setHealthWatchMode('assist')
        markConfigDirty()
        echoStatus('success', 'Assist enabled.')
    elseif sub == 'off' or sub == 'stop' then
        setHealthWatchMode('manual')
        echoStatus('warn', 'Assist disabled.')
    elseif sub == 'follow' then
        config.droidAssistFollowEnabled = (value == 'on') or (value == '' and not config.droidAssistFollowEnabled)
        setHealthWatchMode('assist')
        markConfigDirty()
        echoStatus('info', 'Assist follow %s.', config.droidAssistFollowEnabled and 'on' or 'off')
    elseif sub == 'warp' or sub == 'warpfollow' then
        config.droidAssistFollowUseWarp = (value == 'on') or (value == '' and not config.droidAssistFollowUseWarp)
        config.droidAssistFollowEnabled = true
        setHealthWatchMode('assist')
        markConfigDirty()
        echoStatus('info', 'Assist movement catch-up %s.', config.droidAssistFollowUseWarp and 'on' or 'off')
    elseif sub == 'combat' or sub == 'melee' then
        config.droidAssistCombatEnabled = (value == 'on') or (value == '' and not config.droidAssistCombatEnabled)
        setHealthWatchMode('assist')
        markConfigDirty()
        echoStatus('info', 'Assist combat %s.', config.droidAssistCombatEnabled and 'on' or 'off')
    elseif sub == 'damage' or sub == 'nuke' or sub == 'cast' then
        config.droidAssistCastDamage = (value == 'on') or (value == '' and not config.droidAssistCastDamage)
        markConfigDirty()
        echoStatus('info', 'Assist damage rotation %s.', config.droidAssistCastDamage and 'on' or 'off')
    elseif sub == 'sit' then
        droidAssistStopMovement(true)
    elseif sub == 'stand' then
        mq.cmd('/stand on')
    elseif sub == 'invite' then
        if trim(config.droidAssistMaster or '') ~= '' then mq.cmdf('/invite %s', config.droidAssistMaster) end
    elseif sub == 'disband' then
        mq.cmd('/disband')
    elseif sub == 'report' or sub == 'status' then
        echoStatus('info', 'Assist: enabled=%s follow=%s combat=%s damage=%s master=%s status=%s',
            config.droidAssistEnabled and 'on' or 'off',
            config.droidAssistFollowEnabled and 'on' or 'off',
            config.droidAssistCombatEnabled and 'on' or 'off',
            config.droidAssistCastDamage and 'on' or 'off',
            droidAssistMasterLabel(),
            tostring(state.droidAssistStatus or 'Idle'))
    else
        echoStatus('info', 'Assist commands: /droidbot assist [set|on|off|follow [on|off]|warp [on|off]|combat [on|off]|damage [on|off]|sit|stand|invite|disband|report]')
    end
end


function drawHuntingTab(spells, busy, section)
    section = tostring(section or 'run'):lower()
    if section == 'run' then drawDroidBotHuntRun() end

    if section == 'run' and collapsible('Hunt Behavior') then
        config.huntUseServerAutoskill = track(ImGui.Checkbox('Use server /autoskill for native combat skills', config.huntUseServerAutoskill), config.huntUseServerAutoskill)
        if config.huntUseServerAutoskill then ImGui.BeginDisabled() end
        config.huntUseMQ2Melee = track(ImGui.Checkbox('Hand off in-range combat to MQ2Melee', config.huntUseMQ2Melee), config.huntUseMQ2Melee)
        if config.huntUseServerAutoskill then ImGui.EndDisabled() end
        local pluginHandoff = config.huntUseMQ2Melee and not config.huntUseServerAutoskill
        if pluginHandoff then ImGui.BeginDisabled() end
        config.huntNavMeleeStick = track(ImGui.Checkbox('Use /stick for in-range melee with MQ2Nav', config.huntNavMeleeStick), config.huntNavMeleeStick)
        if pluginHandoff then ImGui.EndDisabled() end
        if config.mq2MeleeSuspendDuringHunt and not pluginHandoff and not config.huntUseServerAutoskill then
            wrappedTextColored(0.65, 0.65, 0.65, 1.0, "Recommended: Hunting uses this script\'s melee pulse, casts, /pet attack, and movement flow.")
        end
        config.huntWarpToTarget = track(ImGui.Checkbox('Move to target after targeting##huntmove', config.huntWarpToTarget), config.huntWarpToTarget)
        config.huntStopOnZoneChange = track(ImGui.Checkbox('Stop hunting if the zone changes##huntstopzonechange', config.huntStopOnZoneChange), config.huntStopOnZoneChange)
        if config.huntStopOnZoneChange then
            if config.huntEnabled and state.huntStartZoneId then
                wrappedTextColored(0.60, 0.60, 0.60, 1.0, string.format('Hunt started in zone ID %d; changing zone or instance stops hunting.', state.huntStartZoneId))
            else
                wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Records the zone when hunting starts and stops if you change zones.')
            end
        end
        config.huntSummonPetsBeforeAttack = track(ImGui.Checkbox('Summon missing pets before attacking##huntsummonpets', config.huntSummonPetsBeforeAttack), config.huntSummonPetsBeforeAttack)
        config.huntRecallPetsAfterMove = track(ImGui.Checkbox('Use Summon Companion after moving between mobs##huntrecallmove', config.huntRecallPetsAfterMove), config.huntRecallPetsAfterMove)
        config.huntRecallMoveDistance = track(ImGui.SliderInt('Recall pets if moved this far', config.huntRecallMoveDistance, 1, 500), config.huntRecallMoveDistance)
        config.huntPetAttack = track(ImGui.Checkbox('/pet attack after engage##huntpetattack', config.huntPetAttack), config.huntPetAttack)

        config.huntMelee = track(ImGui.Checkbox('Start melee attack##huntmelee', config.huntMelee), config.huntMelee)
        config.huntCastDamageSpells = track(ImGui.Checkbox('Use Player > Damage rotation##huntdamageenabled', config.huntCastDamageSpells), config.huntCastDamageSpells)
        if not config.petFeaturesEnabled then
            wrappedTextColored(0.85, 0.65, 0.25, 1.0, 'Pet features are globally disabled; hunting will melee/cast without pet summon, recall, or /pet attack.')
        end

        config.huntMeleeCmd = track(settingsInputText('Melee command', 'hunt_melee_cmd', config.huntMeleeCmd, 64), config.huntMeleeCmd)
        config.huntMeleePulseMs = track(ImGui.SliderInt('Melee reassert rate (ms)', config.huntMeleePulseMs, 250, 3000), config.huntMeleePulseMs)
    end -- Hunt Behavior collapsible

    if section == 'movement' then drawDroidBotNavigationStatus() end

    if section == 'movement' and collapsible('Dex Movement Relay') then
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'After moving to a mob, drag other characters to the same location.')
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Manual command: /dexwarp (target a mob, move, and relay to followers).')

        config.huntDexWarpEnabled = track(ImGui.Checkbox('Relay movement to followers while hunting##dexwarpenabled', config.huntDexWarpEnabled), config.huntDexWarpEnabled)
        config.huntDexWarpOnlyWithWarp = track(ImGui.Checkbox('Only relay when this character moves to engage##dexwarponlywarp', config.huntDexWarpOnlyWithWarp), config.huntDexWarpOnlyWithWarp)
        if not config.huntDexWarpOnlyWithWarp then
            wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Followers will be sent to the mob even on engages where you did not use the movement engine.')
        end
        config.huntDexWarpSameZoneOnly = track(ImGui.Checkbox('Only relay to followers in the same zone##dexwarpsamezone', config.huntDexWarpSameZoneOnly ~= false), config.huntDexWarpSameZoneOnly ~= false)
        config.huntDexWarpUseMovementMode = true
        ImGui.TextDisabled('Follower movement is fixed to MQ2Nav; Rwarp relay templates are disabled.')
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Active relay template: ' .. movementRelayTemplate())
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Placeholders: {name} = follower name, {x} {y} {z} = mob coords.')
        config.huntDexWarpDelayMs = track(ImGui.SliderInt('Delay between follower sends (ms)##dexwarpdelay', config.huntDexWarpDelayMs, 0, 2000), config.huntDexWarpDelayMs)

        ImGui.Spacing()
        ImGui.Text('Followers:')
        if ImGui.Button('Add Follower##dexwarpadd') then
            table.insert(config.huntDexWarpFollowers, { name = '', enabled = true })
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
        ImGui.SameLine()
        if ImGui.Button('Add Group Members##dexwarpaddgroup') then
            local added = addGroupMembersToNamedRoster(config.huntDexWarpFollowers)
            echoStatus(added > 0 and 'success' or 'info',
                added > 0 and ('Added %d group member(s) to followers.') or 'All current group members are already listed.',
                added)
        end
        sameLineIfRoom(95)
        local target = config.huntEnabled and getCurrentHuntTarget() or getOffensiveActionTarget()
        local relayNowDisabled = (#(config.huntDexWarpFollowers or {}) == 0) or not target
        if relayNowDisabled then ImGui.BeginDisabled() end
        if ImGui.Button('Relay Now##dexwarprelaynow') and not relayNowDisabled then
            queueAction({type = 'dexrelay', x = target.x, y = target.y, z = target.z, zone = currentZoneKey()})
        end
        if relayNowDisabled then ImGui.EndDisabled() end

        local removeFollowerIndex = nil
        for i, row in ipairs(config.huntDexWarpFollowers or {}) do
            if type(row) ~= 'table' then
                row = { name = tostring(row or ''), enabled = true }
                config.huntDexWarpFollowers[i] = row
            end

            ImGui.PushID('dexwarpfollower_' .. i)
            row.enabled = track(ImGui.Checkbox('##enabled', row.enabled ~= false), row.enabled ~= false)
            ImGui.SameLine()
            ImGui.SetNextItemWidth(-40)
            local oldName = row.name or ''
            row.name = ImGui.InputText('##name', oldName, 64)
            if row.name ~= oldName then
                state.dirty = true
                state.lastDirtyTime = mq.gettime()
            end
            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then
                removeFollowerIndex = i
            end
            ImGui.PopID()
        end

        if removeFollowerIndex then
            table.remove(config.huntDexWarpFollowers, removeFollowerIndex)
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end

        if #(config.huntDexWarpFollowers or {}) == 0 then
            wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Add the characters that should move to the target.')
        end
    end -- Dex Movement Relay collapsible

    if section == 'movement' and collapsible('Script-Owned Positioning') then
        config.huntPositionEnabled = track(ImGui.Checkbox('Reposition after moving / while meleeing##huntposition', config.huntPositionEnabled), config.huntPositionEnabled)
        config.huntNavMeleeStick = track(ImGui.Checkbox('Use /stick after MQ2Nav closes to melee range', config.huntNavMeleeStick), config.huntNavMeleeStick)
        if ImGui.BeginCombo('Position method##huntpositionmethod', tostring(config.huntPositionMethod or 'stick')) then
            if ImGui.Selectable('stick', config.huntPositionMethod == 'stick') then
                config.huntPositionMethod = 'stick'; state.dirty = true; state.lastDirtyTime = mq.gettime()
            end
            if ImGui.Selectable('nav', config.huntPositionMethod == 'nav') then
                config.huntPositionMethod = 'nav'; state.dirty = true; state.lastDirtyTime = mq.gettime()
            end
            if ImGui.Selectable('backstep', config.huntPositionMethod == 'backstep') then
                config.huntPositionMethod = 'backstep'; state.dirty = true; state.lastDirtyTime = mq.gettime()
            end
            ImGui.EndCombo()
        end
        config.huntDesiredDistance = track(ImGui.SliderInt('Desired melee distance', config.huntDesiredDistance, 1, 30), config.huntDesiredDistance)
        config.huntTooCloseDistance = track(ImGui.SliderInt('Too close distance', config.huntTooCloseDistance, 0, 15), config.huntTooCloseDistance)
        config.huntTooFarDistance = track(ImGui.SliderInt('Too far distance', config.huntTooFarDistance, 5, 60), config.huntTooFarDistance)
        if config.huntTooFarDistance < config.huntTooCloseDistance then config.huntTooFarDistance = config.huntTooCloseDistance + 1 end
        config.huntPositionPulseMs = track(ImGui.SliderInt('Position check rate (ms)', config.huntPositionPulseMs, 500, 5000), config.huntPositionPulseMs)
        config.huntPositionSettleMs = track(ImGui.SliderInt('Stick settle time (ms)', config.huntPositionSettleMs, 100, 2500), config.huntPositionSettleMs)
        config.huntBackstepMs = track(ImGui.SliderInt('Backstep time (ms)', config.huntBackstepMs, 50, 1500), config.huntBackstepMs)
        config.huntPositionStickCmd = track(settingsInputText('Position stick command', 'hunt_position_stick_cmd', config.huntPositionStickCmd, 96), config.huntPositionStickCmd)
        config.huntChaseRunners = track(ImGui.Checkbox('Chase fleeing mobs with /stick##huntchaserunners', config.huntChaseRunners), config.huntChaseRunners)
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Follows low-HP mobs that run instead of standing still. Camp-pull fights still hold position.')
        config.huntCloseWhenTooFar = track(ImGui.Checkbox('Move toward target when out of melee range##huntclose', config.huntCloseWhenTooFar), config.huntCloseWhenTooFar)
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Fixes standing just out of swing range. Uses the target\'s reported melee reach when available.')
        config.huntCloseStickCmd = track(settingsInputText('Close-in stick command', 'hunt_close_stick_cmd', config.huntCloseStickCmd, 96), config.huntCloseStickCmd)
        config.huntStandRetries = track(ImGui.SliderInt('Stand retries if kneeling', config.huntStandRetries, 1, 6), config.huntStandRetries)
    end -- Positioning collapsible

    if section == 'safety' then drawDroidBotRecoveryStatus() end

    if section == 'safety' and collapsible('Safety / Recovery', false) then
        local guard = track(ImGui.Checkbox('Unattended Hunt safeguards', config.huntUnattendedGuard), config.huntUnattendedGuard)
        if guard ~= config.huntUnattendedGuard then
            config.huntUnattendedGuard = guard
            if not state.huntPullsPaused then resetHuntUnattendedGuard() end
        end
        if config.huntUnattendedGuard then
            config.huntUnattendedNoKillMinutes = track(ImGui.SliderInt('Pause after minutes without a kill',
                config.huntUnattendedNoKillMinutes, 1, 120), config.huntUnattendedNoKillMinutes)
            wrappedText('Also pauses new pulls after three emergency feigns in five minutes.')
        end
        config.huntEmergencyFeign = track(ImGui.Checkbox('Emergency feign death', config.huntEmergencyFeign), config.huntEmergencyFeign)
        if config.huntEmergencyFeign then
            config.huntEmergencyFeignHpPct = track(ImGui.SliderInt('Feign at HP %', config.huntEmergencyFeignHpPct, 1, 75), config.huntEmergencyFeignHpPct)
        end
        config.huntPauseNewTargetsOnLowHP = track(ImGui.Checkbox('Pause new targets when my HP is low##huntlowhp', config.huntPauseNewTargetsOnLowHP), config.huntPauseNewTargetsOnLowHP)
        if config.huntPauseNewTargetsOnLowHP then
            config.huntPauseHpPct = track(settingsSliderInt('Pause pulls at HP %', 'hunt_pause_hp', config.huntPauseHpPct,
                1, 99), config.huntPauseHpPct)
            local pause, resume = huntHealthRecoveryThresholds()
            config.huntResumeHpPct = track(settingsSliderInt('Resume pulls at HP %', 'hunt_resume_hp', resume,
                pause + 1, 100), resume)
            config.huntSitDuringHPRecovery = track(ImGui.Checkbox('Sit while recovering HP', config.huntSitDuringHPRecovery),
                config.huntSitDuringHPRecovery)
        end
        config.huntPauseNewTargetsOnLowPetHP = track(ImGui.Checkbox('Pause new targets when a pet is low HP##huntlowpethp', config.huntPauseNewTargetsOnLowPetHP), config.huntPauseNewTargetsOnLowPetHP)
        config.huntWaitForGroupRecovery = track(ImGui.Checkbox('Wait for group recovery before pulling', config.huntWaitForGroupRecovery), config.huntWaitForGroupRecovery)
        if config.huntWaitForGroupRecovery then
            config.huntGroupRecoveryPausePct = track(ImGui.SliderInt('Hold pulls below group resource %', config.huntGroupRecoveryPausePct, 1, 95), config.huntGroupRecoveryPausePct)
            config.huntGroupRecoveryResumePct = track(ImGui.SliderInt('Resume at group resource %', config.huntGroupRecoveryResumePct, config.huntGroupRecoveryPausePct, 100), config.huntGroupRecoveryResumePct)
            config.huntGroupRecoveryWatchEnd = track(ImGui.Checkbox('Check group endurance', config.huntGroupRecoveryWatchEnd), config.huntGroupRecoveryWatchEnd)
        end
        config.huntRestOnLowEndurance = track(ImGui.Checkbox('Rest on low endurance before next target', config.huntRestOnLowEndurance), config.huntRestOnLowEndurance)
        if config.huntRestOnLowEndurance then
            config.huntRestStartEndurancePct = track(ImGui.SliderInt('Rest at endurance %', config.huntRestStartEndurancePct, 1, 95), config.huntRestStartEndurancePct)
            config.huntRestResumeEndurancePct = track(ImGui.SliderInt('Resume at endurance %', config.huntRestResumeEndurancePct, config.huntRestStartEndurancePct, 100), config.huntRestResumeEndurancePct)
        end
        config.huntRestOnLowMana = track(ImGui.Checkbox('Rest on low mana before next target##huntrestmana', config.huntRestOnLowMana), config.huntRestOnLowMana)
        config.huntRestStartManaPct = track(ImGui.SliderInt('Start resting below mana %', config.huntRestStartManaPct, 0, 100), config.huntRestStartManaPct)
        config.huntRestResumeManaPct = track(ImGui.SliderInt('Resume hunting at mana %', config.huntRestResumeManaPct, 1, 100), config.huntRestResumeManaPct)
        if config.huntRestResumeManaPct < config.huntRestStartManaPct then config.huntRestResumeManaPct = config.huntRestStartManaPct end
        config.huntMedWhenIdle = config.huntRestOnLowMana
        config.huntMedManaPct = config.huntRestResumeManaPct
        config.huntPostKillDelaySec = track(ImGui.SliderInt('Delay after kill (sec)', config.huntPostKillDelaySec, 0, 10), config.huntPostKillDelaySec)
        config.deferRoutineBuffsInCombat = track(ImGui.Checkbox('Defer routine buffs during combat', config.deferRoutineBuffsInCombat), config.deferRoutineBuffsInCombat)
        drawDroidBotField('Add mez spell (optional)')
        config.huntAddMezSpell = track(spellCombo('##huntaddmezcombo', config.huntAddMezSpell, spells), config.huntAddMezSpell)
        config.huntAddMezSpell = track(settingsInputText('Manual mez spell name', 'hunt_add_mez_manual', config.huntAddMezSpell, 128), config.huntAddMezSpell)
        config.huntNoProgressTimeoutSec = track(ImGui.SliderInt('No HP progress timeout (sec)', config.huntNoProgressTimeoutSec, 0, 120), config.huntNoProgressTimeoutSec)
        config.huntCombatTimeoutSec = track(ImGui.SliderInt('Max time on one mob (sec)', config.huntCombatTimeoutSec, 0, 300), config.huntCombatTimeoutSec)
        config.huntRetargetCooldownSec = track(ImGui.SliderInt('Bad target ignore time (sec)', config.huntRetargetCooldownSec, 5, 300), config.huntRetargetCooldownSec)
        config.huntSkipPets = track(ImGui.Checkbox('Skip NPC pets/owned NPCs##huntskippets', config.huntSkipPets), config.huntSkipPets)
        ImGui.Separator()
        config.disconnectHandlerEnabled = track(ImGui.Checkbox('Auto-reconnect on disconnect##disconnecthandler', config.disconnectHandlerEnabled), config.disconnectHandlerEnabled)
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Uses AutoLogin to reconnect when the server kicks you or you go link-dead.')
        if state.disconnectRecoveries > 0 then
            wrappedTextColored(0.9, 0.7, 0.3, 1.0, string.format('Disconnect recoveries this session: %d', state.disconnectRecoveries))
        end
        config.huntTooCloseStepBack = track(ImGui.Checkbox('Step back on "too close" message##tooclose', config.huntTooCloseStepBack), config.huntTooCloseStepBack)
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Briefly steps backward when the game says you are too close to use an ability.')
    end

    if section == 'safety' and collapsible('Camp / Leash', false) then
        config.huntUseCamp = track(ImGui.Checkbox('Only hunt around camp##huntcamp', config.huntUseCamp), config.huntUseCamp)
        if config.huntUseCamp then
            drawDroidBotField('Pull-to-camp spell (MQ2Nav)')
            config.huntCampTagSpell = track(spellCombo('##camptagspellcombo', config.huntCampTagSpell, spells), config.huntCampTagSpell)
            config.huntCampTagSpell = track(settingsInputText('Manual pull spell name', 'camp_tag_spell_manual', config.huntCampTagSpell, 128), config.huntCampTagSpell)
        end
        config.huntCampRadius = track(ImGui.SliderInt('Camp radius', config.huntCampRadius, 25, 5000), config.huntCampRadius)
        if ImGui.Button('Set Camp Here') then setHuntCampHere() end
        ImGui.SameLine()
        if ImGui.Button('Clear Camp') then clearHuntCamp() end
        if config.huntCampX and config.huntCampY and config.huntCampZ then
            wrappedTextColored(0.65, 0.65, 0.65, 1.0,
                string.format('Camp: %.1f, %.1f, %.1f  Zone: %s', config.huntCampX, config.huntCampY, config.huntCampZ, tostring(config.huntCampZone or '')))
        else
            wrappedTextColored(0.6, 0.6, 0.6, 1.0, 'Camp: not set')
        end
    end

    if section == 'targets' then drawHuntTargetSummary() end
    if section == 'targets' and collapsible('Search and travel', true) then
        config.huntSearchRadius = track(settingsSliderInt('Search radius', 'hunt_search_radius', config.huntSearchRadius, 25, 5000), config.huntSearchRadius)
        config.huntPullTravelLimit = track(settingsSliderInt('Max MQ2Nav pull travel (0 = unlimited)', 'hunt_pull_travel_limit', config.huntPullTravelLimit, 0, 5000), config.huntPullTravelLimit)
        if DROID_RATQUEST_RETURN then
            config.huntStageTravelLimit = track(settingsSliderInt('Reposition distance (0 = off)',
                'hunt_stage_travel_limit', config.huntStageTravelLimit, 0, 3000), config.huntStageTravelLimit)
        end
        config.huntPullVerticalLimit = track(settingsSliderInt('Max vertical pull distance (0 = unlimited)', 'hunt_vertical_limit', config.huntPullVerticalLimit, 0, 500), config.huntPullVerticalLimit)
        config.huntSearchCooldownSec = track(settingsSliderInt('Find target cooldown (sec)', 'hunt_search_cooldown', config.huntSearchCooldownSec, 1, 30), config.huntSearchCooldownSec)
    end

    if section == 'targets' and collapsible('Target eligibility') then
        config.huntMinMobLevel = track(settingsSliderInt('Hard minimum mob level', 'hunt_min_level', config.huntMinMobLevel, 1, 999), config.huntMinMobLevel)
        config.huntMaxMobLevel = track(settingsSliderInt('Hard maximum mob level', 'hunt_max_level', config.huntMaxMobLevel, 1, 999), config.huntMaxMobLevel)
        config.huntDefendAgainstIgnored = track(ImGui.Checkbox('Defend against ignored mobs', config.huntDefendAgainstIgnored), config.huntDefendAgainstIgnored)
        config.huntProtectGuards = track(ImGui.Checkbox('Skip guards', config.huntProtectGuards), config.huntProtectGuards)
        config.huntAllowRedCons = track(ImGui.Checkbox('Allow red cons for difficult hunts', config.huntAllowRedCons), config.huntAllowRedCons)
        if config.huntMaxMobLevel < config.huntMinMobLevel then config.huntMaxMobLevel = config.huntMinMobLevel end

        config.huntValueTargetMinLevelEnabled = track(
            ImGui.Checkbox('Only choose new value targets at/above level##huntvalueminenabled', config.huntValueTargetMinLevelEnabled == true),
            config.huntValueTargetMinLevelEnabled == true)
        if config.huntValueTargetMinLevelEnabled ~= true then ImGui.BeginDisabled() end
        config.huntValueTargetMinLevel = track(settingsSliderInt('Value target minimum level', 'hunt_value_min_level', config.huntValueTargetMinLevel, 1, 150), config.huntValueTargetMinLevel)
        if config.huntValueTargetMinLevelEnabled ~= true then ImGui.EndDisabled() end
    end

    if section == 'targets' and collapsible('Ignored names') then
        local currentName
        if mq.TLO.Target.Type() == 'NPC' then currentName = mq.TLO.Target.CleanName() or mq.TLO.Target.Name() end
        local canIgnoreTarget = hasSpell(currentName)
        if not canIgnoreTarget then ImGui.BeginDisabled() end
        if ImGui.Button('Ignore current target') and canIgnoreTarget then addHuntIgnoreFilter(currentName) end
        if not canIgnoreTarget then ImGui.EndDisabled() end
        sameLineIfRoom(90)
        if ImGui.Button('Add filter##ignore_add') then addHuntIgnoreFilter('') end
        drawHuntNameFilters(config.huntIgnoreNames, 'huntignore', 'Name contains...')
    end

    if section == 'targets' and collapsible('Priority names') then
        config.huntPriorityEnabled = track(ImGui.Checkbox('Use priority names for equal-distance targets##huntpriorityenabled',
            config.huntPriorityEnabled), config.huntPriorityEnabled)
        if ImGui.Button('Add filter##priority_add') then
            table.insert(config.huntPriorityNames, {text = '', enabled = true})
            markConfigDirty()
        end
        sameLineIfRoom(165)
        if ImGui.Button('Restore CampFarmer priorities') then
            config.huntPriorityNames = defaultHuntPriorityRows()
            markConfigDirty()
        end
        drawHuntNameFilters(config.huntPriorityNames, 'huntpriority', 'Name contains...', true)
    end

    if section == 'loot' and collapsible('Corpse Cleanup', false) then
        config.huntCorpseCleanupEnabled = track(ImGui.Checkbox('Run corpse cleanup when corpse count is high##corpsecleanupenabled', config.huntCorpseCleanupEnabled), config.huntCorpseCleanupEnabled)
        config.huntCorpseCleanupLimit = track(ImGui.SliderInt('Cleanup corpse limit', config.huntCorpseCleanupLimit, 25, 500), config.huntCorpseCleanupLimit)
        config.huntCorpseCleanupCommand = track(settingsInputText('Cleanup command', 'corpse_cleanup_cmd', config.huntCorpseCleanupCommand, 96), config.huntCorpseCleanupCommand)
        config.huntCorpseCleanupLootedCommand = track(settingsInputText('Looted cleanup command', 'corpse_looted_cleanup_cmd', config.huntCorpseCleanupLootedCommand, 96), config.huntCorpseCleanupLootedCommand)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Status: ' .. tostring(state.corpseCleanupStatus or 'Idle'))
        if ImGui.Button('Check Count Now') then
            queueAction({ type = 'corpsecleanup', force = true })
            state.corpseCleanupStatus = 'Cleanup check queued.'
        end
        ImGui.SameLine()
        if ImGui.Button('Clean Up Now') then
            queueAction({ type = 'corpsecleanup', force = 'now' })
            state.corpseCleanupStatus = 'Cleanup queued.'
        end
    end

    if section == 'loot' and collapsible('Group Loot') then
        config.huntUseNmsLoot = track(ImGui.Checkbox('Use NMS loot', config.huntUseNmsLoot), config.huntUseNmsLoot)
        if config.huntUseNmsLoot then
            if ImGui.Button('Open NMS Loot') then requestLootWindow() end
            return
        end
        wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Runs the shared advloot sequence every few mobs so loot gets pulled in a group. Works like damage spells / command sets: an ordered list of commands you can enable, edit, and delay.')

        config.huntAdvLootEnabled = track(ImGui.Checkbox('Auto-run loot sequence while hunting##advlootenabled', config.huntAdvLootEnabled), config.huntAdvLootEnabled)
        config.huntAdvLootEveryKills = track(ImGui.SliderInt('Run every N mobs killed', config.huntAdvLootEveryKills, 1, 20), config.huntAdvLootEveryKills)
        if config.huntAdvLootEnabled then
            wrappedTextColored(0.60, 0.60, 0.60, 1.0,
                string.format('%d / %d kills since last loot run.', tonumber(state.huntKillsSinceLoot or 0) or 0, tonumber(config.huntAdvLootEveryKills or 1) or 1))
        end
        config.huntAdvLootShowWindowCmd = track(settingsInputText('Show advloot window command', 'advloot_show_window_cmd', config.huntAdvLootShowWindowCmd, 96), config.huntAdvLootShowWindowCmd)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Optional command to open the loot window before running the sequence.')
        config.huntAdvLootCommandDelayMs = track(ImGui.SliderInt('Delay between loot commands (ms)', config.huntAdvLootCommandDelayMs, 0, 3000), config.huntAdvLootCommandDelayMs)

        -- Manual trigger. Routes through the action queue so it is serialized
        -- with hunting/heals instead of blocking the UI frame.
        if ImGui.Button('Loot Now') then
            requestLootWindow()
        end
        ImGui.SameLine()
        if ImGui.Button('Add Loot Command') then
            table.insert(config.huntAdvLootCommands, { command = '', enabled = true, delayMs = 0 })
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end

        if trim(state.huntAdvLootStatus or '') ~= '' and state.huntAdvLootStatus ~= 'Idle' then
            wrappedTextColored(0.45, 0.75, 0.45, 1.0, tostring(state.huntAdvLootStatus))
        end

        local removeLootIndex, moveLootFrom, moveLootTo
        local lootCount = #config.huntAdvLootCommands
        for i, row in ipairs(config.huntAdvLootCommands) do
            if type(row) ~= 'table' then
                row = { command = tostring(row or ''), enabled = true, delayMs = 0 }
                config.huntAdvLootCommands[i] = row
            end
            row.delayMs = tonumber(row.delayMs or 0) or 0

            ImGui.PushID('advloot_' .. i)
            row.enabled = track(ImGui.Checkbox('##enabled', row.enabled ~= false), row.enabled ~= false)
            ImGui.SameLine()

            ImGui.SetNextItemWidth(-196)
            local oldCmd = row.command or ''
            local newCmd, changed = ImGui.InputText('##command', oldCmd, 256)
            if changed then
                row.command = newCmd
                state.dirty = true
                state.lastDirtyTime = mq.gettime()
            end

            ImGui.SameLine()
            if i <= 1 then ImGui.BeginDisabled() end
            if ImGui.Button('^', 22, 0) and i > 1 then moveLootFrom, moveLootTo = i, i - 1 end
            if i <= 1 then ImGui.EndDisabled() end
            ImGui.SameLine()
            if i >= lootCount then ImGui.BeginDisabled() end
            if ImGui.Button('v', 22, 0) and i < lootCount then moveLootFrom, moveLootTo = i, i + 1 end
            if i >= lootCount then ImGui.EndDisabled() end

            ImGui.SameLine()
            local rowDisabled = busy or trim(row.command or '') == ''
            if rowDisabled then ImGui.BeginDisabled() end
            if ImGui.Button('Run', 55, 0) then
                mq.cmd(trim(row.command))
            end
            if rowDisabled then ImGui.EndDisabled() end

            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then
                removeLootIndex = i
            end

            row.delayMs = track(settingsSliderInt('Post-command delay (ms)', 'advlootdelay', row.delayMs, 0, 5000), row.delayMs)
            ImGui.Spacing()
            ImGui.PopID()
        end

        if moveLootFrom and moveLootTo then
            swapListRows(config.huntAdvLootCommands, moveLootFrom, moveLootTo)
        elseif removeLootIndex then
            table.remove(config.huntAdvLootCommands, removeLootIndex)
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
    end -- Group Loot collapsible
end

function restoreFullGui()
    state.minimized = false
    state.openGUI = true
    state.miniOpen = true
end

function minimizeGui()
    state.minimized = true
    state.openGUI = false
    state.miniOpen = true
end

-- Fully stop the script. Used by the window X and the explicit Close button.
-- Let the main loop finish so movement and settings can be cleaned up.
function stopScript()
    if DROID_RATQUEST_RETURN then DROID_RATQUEST_RETURN:cancel() end
    echoStatus('success', 'Closing.')
    state.running = false
    releaseHuntStick()
    if state.navInProgress then stopNavigation() end
    state.openGUI = false
    state.minimized = false
    state.miniOpen = false
end

function healthWatchModeName()
    config.botMode = canonicalBotMode(config.botMode or 'Hunt')
    return config.botMode
end

function healthWatchActiveModeName()
    if config.huntEnabled then return 'Hunt' end
    if config.droidAssistEnabled then return 'Assist' end
    return 'Manual'
end

function healthWatchModeStatus()
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
        return 'RatQuest return: ' .. DROID_RATQUEST_RETURN.status
    end
    local active = healthWatchActiveModeName()
    local crawl = state.mythicHunt
    if crawl and crawl.kind == 'crawl' and crawl.pullHoldReason then return crawl.pullHoldReason end
    if state.mythicRepeat then return state.mythicRepeat.status end
    if active == 'Hunt' then return tostring(state.huntStatus or 'Hunting') end
    if state.mythicCrawlQueue then return state.mythicCrawlQueue.status end
    if active == 'Assist' then return tostring(state.droidAssistStatus or 'Assist') end
    return string.format('Idle. Selected: %s.', healthWatchModeName())
end

function discardQueuedHuntActions()
    local queue, head, tail = normalizeActionQueueBounds()
    local nextIndex = head
    for index = head, tail do
        local action = queue[index]
        if action and not actionBelongsToHunt(action) then
            queue[nextIndex] = action
            nextIndex = nextIndex + 1
        end
    end
    for index = nextIndex, tail do queue[index] = nil end
    state.actionQueueTail = nextIndex - 1
    state.epicActionQueued = false
    state.epicLootQueued = false
    compactActionQueue(true)
end

-- Bazaar and Back cannot be used under attack. When combat is off, turn Hunt on
-- with new pulls paused until everything on XTarget is dead.
function beginBazaarFeignEscape()
    if not DROID_RATQUEST_RETURN or state.bazaarEscape then return false end
    local count = 0
    for _ in pairs(huntAggroIds()) do count = count + 1 end
    if count < 4 then return false end
    local command, _, timeout = readyHuntFeignCommand()
    if not command then return false end
    local now = mq.gettime()
    local started = state.bazaarDefense and state.bazaarDefense.started or now
    if state.bazaarDefense then
        state.bazaarDefense = nil
        config.huntEnabled, state.huntPullsPaused = false, false
    end
    state.bazaarEscape = {started = started, nextAction = now + (timeout or 1500), phase = 'feign'}
    if state.pendingNavRoute then
        finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: feigning for Bazaar travel.')
    elseif navigationActive() then
        stopNavigation()
    end
    releaseHuntStick()
    clearActionQueue()
    mq.cmd('/attack off')
    if isCasting() then mq.TLO.Me.StopCast() end
    mq.cmd(command)
    state.huntStatus = 'Feigning to escape the train.'
    return true
end

function pulseBazaarFeignEscape()
    local escape = state.bazaarEscape
    if not escape then
        return state.bazaarDefense and beginBazaarFeignEscape() or false
    end
    local now = mq.gettime()
    if safeCall(function() return mq.TLO.Zone.ShortName() end, '') == 'bazaar' then
        state.bazaarEscape = nil
        local trip = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
        if trip and trip.deadline then trip.deadline = trip.deadline + now - escape.started end
        for _, key in ipairs({'mythicRepeat', 'mythicSiegeReturn', 'mythicLaunch'}) do
            local step = state[key]
            if step and step.deadline then step.deadline = step.deadline + now - escape.started end
        end
        return false
    end

    local feigned = isDroidBotFeigning()
    local aggro = next(huntAggroIds()) ~= nil
    if feigned then
        if escape.attempted and aggro then
            escape.clearSince = nil
            state.huntStatus = 'Feigned: waiting for the train to lose aggro.'
            return true
        end
        if escape.attempted then
            escape.clearSince = escape.clearSince or now
            if now - escape.clearSince < 3000 then return true end
        end
    elseif now < escape.nextAction then
        return true
    elseif aggro then
        local command, _, timeout = readyHuntFeignCommand()
        if command then
            if isCasting() then mq.TLO.Me.StopCast() end
            escape.phase, escape.nextAction = 'feign', now + (timeout or 1500)
            mq.cmd(command)
            return true
        end
        if escape.phase == 'feign' then
            state.bazaarEscape = nil
            return false
        end
        state.huntStatus = 'Bazaar escape interrupted. Waiting to feign again.'
        escape.nextAction = now + 500
        return true
    elseif isCasting() then
        return true
    end

    if bagVendorAACooldownRemaining() > 0 or bazaarAABlocked() then
        state.huntStatus = 'Waiting for Bazaar and Back to be ready.'
        return true
    end
    if feigned then mq.cmd('/stand') end
    escape.attempted, escape.phase, escape.nextAction = true, 'bazaar', now + 2500
    escape.clearSince = nil
    state.bagVendorLastAAUse = os.time()
    state.huntStatus = 'Escaping to the Bazaar.'
    mq.cmd('/alt activate 331')
    return true
end

function bazaarNeedsCombatClear()
    if safeCall(function() return mq.TLO.Zone.ShortName() end, '') == 'bazaar' then return false end
    if state.bazaarDefense then return true end
    if next(huntAggroIds()) == nil then return false end
    if state.bazaarEscape or beginBazaarFeignEscape() then return true end
    if config.huntEnabled or isDroidBotFeigning() then return true end
    if config.droidAssistEnabled then
        config.droidAssistEnabled = false
        droidAssistStopMovement(false)
    end
    state.bazaarDefense = {started = mq.gettime()}
    state.huntPullsPaused = true
    config.huntEnabled = true
    state.huntStartZoneId = tonumber(safeCall(function() return mq.TLO.Zone.ID() end, nil))
    state.huntStatus = 'Killing attackers before Bazaar and Back.'
    resetHuntCombatMonitor()
    echoStatus('info', '%s', state.huntStatus)
    return true
end

function pulseBazaarDefense()
    local defense = state.bazaarDefense
    if not defense then return false end
    if not config.huntEnabled then state.bazaarDefense = nil return false end
    local now = mq.gettime()
    if next(huntAggroIds()) then defense.clearSince = nil return true end
    defense.clearSince = defense.clearSince or now
    if now - defense.clearSince < 1500 then return true end
    state.bazaarDefense = nil
    config.huntEnabled, state.huntPullsPaused = false, false
    mq.cmd('/attack off')
    releaseHuntStick()
    discardQueuedHuntActions()
    if state.pendingNavRoute then finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: attackers cleared.') end
    resetHuntCombatMonitor()
    state.huntLastTargetId, state.huntDefenderId = 0, nil
    state.huntStatus = 'Stopped.'
    -- Time spent fighting does not count against the waiting Mythic step.
    for _, key in ipairs({'mythicRepeat', 'mythicSiegeReturn', 'mythicLaunch'}) do
        local step = state[key]
        if step and step.deadline then step.deadline = step.deadline + now - defense.started end
    end
    return false
end

function stopHealthWatchMode(message, suppressAutoSit)
    if state.mythicCrawlQueue then state.mythicCrawlQueue.interrupted = nil end
    state.bazaarDefense, state.bazaarEscape = nil, nil
    if state.huntOffMeshUnstick then stopHuntOffMeshUnstick() end
    state.huntOffMeshCandidate, state.huntOffMeshAttempts = nil, 0
    state.huntStandoffPoints = nil
    state.huntStuckRecovery = nil
    state.mythicRepeat = nil
    state.epicFarmActive = nil
    state.huntManualSearchNotice = nil
    state.huntRouteProbe, state.huntBlockedAttacker = nil, nil
    state.huntFeignRecovery = nil
    state.huntReturnCheckpoint, state.huntLastKillPosition = nil, nil
    state.pendingHuntKills = nil
    state.huntSlainEvidence = nil
    state.huntLastTargetId = 0
    state.huntLastTargetName = nil
    state.huntPullsPaused = false
    resetHuntUnattendedGuard()
    state.huntRestingForEndurance = false
    state.huntRestingForHP = false
    state.huntGroupRecoveryHolds = nil
    state.mythicHunt = nil
    local wasActive = healthWatchActiveModeName() ~= 'Manual'
    state.huntDefenderId = nil
    state.huntControlledAdds = nil
    state.huntControlRetryAt = nil
    state.huntRestingForMana = false
    if config.huntEnabled then
        config.huntEnabled = false
        mq.cmd('/attack off')
        resetHuntCombatMonitor()
        state.huntPetAutoassistSent = false
        state.huntPetCommandsSent = false
        state.huntPetCommandProgress = nil
        state.huntStatus = 'Stopped.'
    end
    if config.droidAssistEnabled then
        config.droidAssistEnabled = false
        droidAssistStopMovement(false, suppressAutoSit)
        state.droidAssistStatus = 'Disabled.'
        markConfigDirty()
    end
    if wasActive then
        discardQueuedHuntActions()
        if state.pendingNavRoute then
            finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled: mode stopped.')
        end
        -- ImGui callbacks must not yield. The main loop handles MQ2Melee sync.
    end
    if wasActive and message then echoStatus('warn', message) end
end

function selectHealthWatchMode(modeName)
    local selected = canonicalBotMode(modeName)
    local active = healthWatchActiveModeName()
    config.botMode = selected
    markConfigDirty()
    if selected == 'Manual' then
        stopHealthWatchMode('Mode: Manual.')
    elseif active ~= 'Manual' and active ~= selected then
        stopHealthWatchMode(string.format('Selected %s. Click Start when ready.', selected))
    end
end

function startSelectedHealthWatchMode()
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
        echoStatus('warn', 'Wait for RatQuest return or cancel it before starting Hunt.')
        return
    end
    if isDroidBotFeigning() then
        echoStatus('warn', 'Stand up before starting DroidBot.')
        return
    end
    if checkDroidBotDeathHold() then return end
    state.deathHold = false
    local selected = healthWatchModeName()

    if selected == 'Hunt' then
        if config.droidAssistEnabled then
            config.droidAssistEnabled = false
            droidAssistStopMovement(false)
            state.droidAssistStatus = 'Disabled while hunting.'
            markConfigDirty()
        end
        if not config.huntEnabled then
            state.epicFarmActive = nil
            if config.ratQuestMythicsEnabled ~= false and not state.mythicHunt and readMythicCrawl and currentZoneKey then
                local zKey = currentZoneKey()
                if zKey and not tostring(zKey):match(':0$') then
                    for _, kind in ipairs({'crawl', 'siege', 'trial'}) do
                        local task = readMythicCrawl(nil, kind)
                        if task and #task.objectives > 0 and not task.incompleteRead and not task.unsupported and not task.complete then
                            local matchedZone = false
                            if kind == 'crawl' then
                                local cEntry = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[task.title:lower()]
                                matchedZone = cEntry ~= nil and mythicProfileInZone(cEntry)
                            else
                                for _, prof in pairs(mythicBossProfiles(kind) or {}) do
                                    if mythicProfileInZone(prof) then matchedZone = true; break end
                                end
                            end
                            if matchedZone then
                                state.mythicHunt = {title = task.title, kind = task.kind or kind, zoneKey = zKey,
                                    nextRead = mq.gettime(), progress = task}
                                if (task.kind or kind) == 'siege' then
                                    state.mythicSiegeTask = {title = task.title, zone = zKey}
                                end
                                break
                            end
                        end
                    end
                end
            end
            config.huntEnabled = true
            state.huntStatus = state.mythicHunt and ('Mythic Hunt active: ' .. state.mythicHunt.title) or 'Hunting enabled.'
            resetHuntCombatMonitor()
            echoStatus('success', state.mythicHunt and ('Mode: Mythic Hunt resumed (%s).'):format(state.mythicHunt.title) or 'Mode: Hunt started.')
        end
        return
    end

    if selected == 'Assist' then
        if config.huntEnabled then
            config.huntEnabled = false
            mq.cmd('/attack off')
            resetHuntCombatMonitor()
            state.huntPetAutoassistSent = false
            state.huntPetCommandsSent = false
            state.huntPetCommandProgress = nil
            state.huntStatus = 'Stopped.'
        end
        if not config.droidAssistEnabled then
            config.droidAssistEnabled = true
            state.droidAssistStatus = 'Enabled.'
            markConfigDirty()
            echoStatus('success', 'Mode: Assist started.')
        end
        return
    end

    stopHealthWatchMode(nil)
end

function setHealthWatchMode(modeName)
    selectHealthWatchMode(modeName)
    if healthWatchModeName() ~= 'Manual' then startSelectedHealthWatchMode() end
end

function toggleCurrentMode()
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
        DROID_RATQUEST_RETURN:cancel()
    elseif healthWatchActiveModeName() ~= 'Manual' then
        stopHealthWatchMode('Mode stopped.')
    else
        startSelectedHealthWatchMode()
    end
end

function toggleHuntEnabled()
    if config.huntEnabled then
        stopHealthWatchMode('Hunting paused.')
    else
        config.botMode = 'Hunt'
        startSelectedHealthWatchMode()
    end
end

function toggleAssistEnabled()
    if config.droidAssistEnabled then
        stopHealthWatchMode('Assist disabled.')
    else
        config.botMode = 'Assist'
        startSelectedHealthWatchMode()
    end
end

function drawHealthWatchModeCombo(width)
    local current = healthWatchModeName()
    local hidden = config.uiHiddenSidebarTabs or {}
    if hidden.Hunt and hidden.Assist then
        ImGui.TextUnformatted(current)
        return
    end
    ImGui.SetNextItemWidth(width or 120)
    if ImGui.BeginCombo('##hwmodecombo', current) then
        for _, mode in ipairs({'Hunt', 'Assist'}) do
            if not hidden[mode] then
                if ImGui.Selectable(mode, current == mode) then selectHealthWatchMode(mode:lower()) end
                if current == mode then ImGui.SetItemDefaultFocus() end
            end
        end
        ImGui.EndCombo()
    end
end

-- ============================================================
-- VENDOR SELL TAB
-- Mirrors your main-inventory bags. Click a bag to toggle whether it is "in
-- use" for the auto-sell watcher. Selected (in-use) bags get a green overlay;
-- unselected bags get a red overlay. When free slots across selected bags drop
-- to/under the threshold, the script runs the bazaar sell trip.
-- ============================================================
function drawBagVendorTab(spells, busy)
    ImGui.Text('Vendor Sell')
    wrappedTextColored(0.65, 0.65, 0.65, 1.0,
        'Click bags below to toggle them in/out of the auto-sell watch. Green = in use, Red = ignored.')

    local enabled = ImGui.Checkbox('Enable vendor sell cycle##bagvendor', config.bagVendorEnabled)
    if enabled ~= config.bagVendorEnabled then
        config.bagVendorEnabled = enabled
        if enabled then
            state.bagVendorStatus = 'Enabled. Watching selected bags.'
        else
            state.bagVendorStatus = 'Disabled.'
        end
    end
    wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'On/off is session-only and is never saved. Bag selections ARE saved.')

    -- Live status line.
    wrappedTextColored(0.85, 0.75, 0.15, 1.0, 'Status: ' .. tostring(state.bagVendorStatus or 'Idle'))
    local cdRemain = bagVendorAACooldownRemaining()
    if state.ratQuestModules then
        ImGui.TextDisabled('Merchant  Armarium')
    elseif cdRemain > 0 then
        wrappedTextColored(0.85, 0.55, 0.25, 1.0, string.format('Bazaar-and-Back AA cooldown: %ds remaining', cdRemain))
    else
        wrappedTextColored(0.35, 0.78, 0.42, 1.0, 'Bazaar-and-Back AA: ready')
    end

    local bags = getCachedBags(false)
    local free, total, selectedCount = selectedBagSlotTotals(bags)
    if selectedCount > 0 then
        wrappedText(string.format('Selected bags: %d   Free slots: %d / %d', selectedCount, free, total))
        local threshold = tonumber(config.bagVendorFreeSlotThreshold or 4) or 4
        local pctFull = (total > 0) and (1 - (free / total)) or 0
        ImGui.PushStyleColor(ImGuiCol.PlotHistogram,
            (free <= threshold) and 0.80 or 0.30,
            (free <= threshold) and 0.20 or 0.70,
            0.20, 1.0)
        ImGui.PushStyleColor(ImGuiCol.FrameBg, 0.22, 0.23, 0.28, 1.0)
        ImGui.ProgressBar(pctFull, ImVec2(-1, 16), string.format('%d%% full', math.floor(pctFull * 100 + 0.5)))
        ImGui.PopStyleColor(2)
    else
        wrappedTextColored(0.85, 0.65, 0.25, 1.0, 'No bags selected. Click bags below to start watching them.')
    end

    ImGui.Separator()

    -- ---- Inventory bag grid (mirror of your main-inventory bag slots) ----
    if collapsible('Bags (click to toggle in-use)', true) then
        if #bags == 0 then
            wrappedTextColored(0.85, 0.65, 0.25, 1.0,
                'No containers detected in the main inventory bag slots. Check the first slot / slot count in Settings below.')
            if ImGui.Button('Refresh Bags##bagsemptyrefresh') then bags = getCachedBags(true) end
        else
            -- Bulk selection helpers.
            if ImGui.Button('Select All##bagsall') then
                for _, bag in ipairs(bags) do setBagSelected(bag.slot, true) end
            end
            ImGui.SameLine()
            if ImGui.Button('Select None##bagsnone') then
                for _, bag in ipairs(bags) do setBagSelected(bag.slot, false) end
            end
            ImGui.SameLine()
            if ImGui.Button('Refresh Bags##bagsrefresh') then
                bags = getCachedBags(true)
            end

            ImGui.Spacing()

            local availX = select(1, ImGui.GetContentRegionAvail()) or 560
            local minBagW = 120
            local perRow = math.max(1, math.min(4, math.floor(availX / minBagW)))
            local bagW = math.max(96, math.floor((availX - ((perRow - 1) * 8)) / perRow))
            for i, bag in ipairs(bags) do
                local selected = bagIsSelected(bag.slot)
                -- Green overlay when in use, red when ignored.
                local r, g, b = 0.80, 0.20, 0.20
                if selected then r, g, b = 0.20, 0.62, 0.28 end

                ImGui.PushStyleColor(ImGuiCol.Button, r, g, b, 0.85)
                ImGui.PushStyleColor(ImGuiCol.ButtonHovered, r + 0.08, g + 0.10, b + 0.08, 1.0)
                ImGui.PushStyleColor(ImGuiCol.ButtonActive, r - 0.04, g - 0.04, b - 0.04, 1.0)

                local label = string.format('%s\n[slot %d]\n%d/%d used##bag%d',
                    bag.name or ('Bag ' .. bag.slot), bag.slot, bag.used or 0, bag.capacity or 0, bag.slot)

                if ImGui.Button(label, ImVec2(bagW, 60)) then
                    setBagSelected(bag.slot, not selected)
                end

                ImGui.PopStyleColor(3)

                if (i % perRow) ~= 0 and i < #bags then
                    ImGui.SameLine()
                end
            end
        end
    end

    -- ---- Manual controls ----
    if collapsible('Manual Controls') then
        local canTrip = (selectedCount > 0)
        if not canTrip then ImGui.BeginDisabled() end
        if ImGui.Button(state.ratQuestModules and 'Sell Now (Armarium)' or 'Sell Now (full bazaar trip)', -1, 0) then
            if state.ratQuestModules or bagVendorAAReady() then
                queueAction({ type = 'bagvendorsell', manual = true })
                state.bagVendorStatus = 'Manual sell trip queued.'
            else
                state.bagVendorStatus = string.format('AA on cooldown (%ds). Try again soon.', bagVendorAACooldownRemaining())
            end
        end
        if not canTrip then ImGui.EndDisabled() end

        if ImGui.Button('Test Sell-All Click', -1, 0) then
            queueAction({ type = 'bagvendortest' })
            state.bagVendorStatus = 'Test Sell-All click queued (open a vendor first).'
        end
        wrappedTextColored(0.65, 0.65, 0.65, 1.0,
            'Test Sell-All clicks the configured button on a merchant that is already open, so you can confirm the control name.')
    end

    -- ---- Trigger / threshold settings ----
    if collapsible('Trigger Settings') then
        config.bagVendorFreeSlotThreshold = track(
            ImGui.SliderInt('Sell when free slots <=', config.bagVendorFreeSlotThreshold, 0, 60),
            config.bagVendorFreeSlotThreshold)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0,
            'Counts free slots across only the bags you selected (green). Trip starts when at or below this number.')

        if not state.ratQuestModules then
            config.bagVendorAACooldownSec = track(
                ImGui.SliderInt('Bazaar-and-Back AA cooldown (sec)', config.bagVendorAACooldownSec, 120, 300),
                config.bagVendorAACooldownSec)
            config.bagVendorAACooldownBufferSec = track(
                ImGui.SliderInt('Return safety buffer (sec)', config.bagVendorAACooldownBufferSec, 0, 60),
                config.bagVendorAACooldownBufferSec)
            wrappedTextColored(0.60, 0.60, 0.60, 1.0,
                'Server enforces 2 minutes (120s) on /alt activate 331. The buffer prevents the return trip from firing a few seconds early.')

            config.bagVendorPauseHuntWhileSelling = track(
                ImGui.Checkbox('Pause hunting during the sell trip##bvpause', config.bagVendorPauseHuntWhileSelling),
                config.bagVendorPauseHuntWhileSelling)
            config.bagVendorResumeHuntAfterSell = track(
                ImGui.Checkbox('Resume hunting after returning##bvresume', config.bagVendorResumeHuntAfterSell),
                config.bagVendorResumeHuntAfterSell)
        end
    end

    -- ---- Vendor / merchant settings ----
    if not state.ratQuestModules and collapsible('Vendor Route') then
        config.bagVendorVendorName = track(
            ImGui.InputText('Vendor NPC name', config.bagVendorVendorName, 64),
            config.bagVendorVendorName)
        config.bagVendorReturnAA = track(
            settingsInputText('Bazaar-and-Back AA command', 'bag_vendor_return_aa', config.bagVendorReturnAA, 64),
            config.bagVendorReturnAA)
        config.bagVendorTargetCmd = track(
            settingsInputText('Target vendor command', 'bag_vendor_target_cmd', config.bagVendorTargetCmd, 96),
            config.bagVendorTargetCmd)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Use {vendor} as a placeholder for the vendor name.')
        ImGui.TextDisabled('Vendor travel uses MQ2Nav; Rwarp vendor commands are disabled.')
    end

    if collapsible('Sell Window Controls (advanced)', false) then
        config.bagVendorMerchantWindow = track(
            ImGui.InputText('Merchant window name', config.bagVendorMerchantWindow, 64),
            config.bagVendorMerchantWindow)
        config.bagVendorSellWindow = track(
            ImGui.InputText('Sell window name', config.bagVendorSellWindow, 64),
            config.bagVendorSellWindow)
        config.bagVendorSellControl = track(
            ImGui.InputText('Sell button control name', config.bagVendorSellControl, 64),
            config.bagVendorSellControl)
        config.bagVendorSellNotify = track(
            ImGui.InputText('Notify message', config.bagVendorSellNotify, 32),
            config.bagVendorSellNotify)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0,
            'Sell fires: /notify <sell window> <control> <message>. Default sells via the LargeDialogWindow Yes button. Use the Test Sell-All button to confirm.')
    end

    -- ---- Bag slot scan range ----
    if collapsible('Bag Slot Scan Range (advanced)') then
        config.bagVendorFirstPackSlot = track(
            ImGui.SliderInt('First inventory bag slot', config.bagVendorFirstPackSlot, 22, 35),
            config.bagVendorFirstPackSlot)
        config.bagVendorPackSlotCount = track(
            ImGui.SliderInt('Number of bag slots to scan', config.bagVendorPackSlotCount, 1, 16),
            config.bagVendorPackSlotCount)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0,
            'Main-inventory bag slots usually start at 23. Increase the count if you have more than 10 bag slots.')
        config.bagVendorMerchantOpenWaitMs = track(
            ImGui.SliderInt('Merchant open wait (ms)', config.bagVendorMerchantOpenWaitMs, 1000, 20000),
            config.bagVendorMerchantOpenWaitMs)
        config.bagVendorPostSellWaitMs = track(
            ImGui.SliderInt('Post-sell wait (ms)', config.bagVendorPostSellWaitMs, 4000, 20000),
            config.bagVendorPostSellWaitMs)
        config.bagVendorPostWarpWaitMs = track(
            ImGui.SliderInt('Post-zone settle wait (ms)', config.bagVendorPostWarpWaitMs, 5000, 30000),
            config.bagVendorPostWarpWaitMs)
    end

    if state.bagVendorTrips and state.bagVendorTrips > 0 then
        ImGui.Separator()
        wrappedTextColored(0.62, 0.62, 0.66, 1.0,
            string.format('Sell trips this session: %d', state.bagVendorTrips))
    end
end

-- ============================================================
-- UI THEME / REUSABLE WIDGETS  (cosmetic helpers only)
-- ============================================================
local UI = {
    accent   = { 0.36, 0.62, 0.96, 1.0 }, -- blue
    good     = { 0.35, 0.78, 0.42, 1.0 }, -- green
    warn     = { 0.92, 0.74, 0.20, 1.0 }, -- amber
    bad      = { 0.86, 0.28, 0.28, 1.0 }, -- red
    vitalHp  = { 0.86, 0.28, 0.28, 1.0 }, -- HP: red
    vitalMana = { 0.25, 0.48, 0.95, 1.0 }, -- mana: blue
    vitalEnd = { 0.92, 0.74, 0.20, 1.0 }, -- endurance/stamina: yellow
    muted    = { 0.62, 0.62, 0.66, 1.0 }, -- grey label
    faint    = { 0.45, 0.45, 0.50, 1.0 },
    cardBg   = { 0.16, 0.17, 0.21, 1.0 },
    cardBgHi = { 0.13, 0.20, 0.30, 1.0 },
    barTrack = { 0.22, 0.23, 0.28, 1.0 },
}

function drawDroidBotRecoveryStatus()
    local _, hpResume = huntHealthRecoveryThresholds()
    local _, manaResume, _, endResume = huntResourceRecoveryThresholds()
    local me = mq.TLO.Me
    local holds = {}
    local function addHold(label, active, read, resume)
        if not active then return end
        local current = tonumber(safeCall(read, nil))
        local progress = current and current >= 0 and string.format('%0.f%%', current) or 'unknown'
        holds[#holds + 1] = string.format('%s %s / %0.f%%', label, progress, resume)
    end
    addHold('HP', config.huntPauseNewTargetsOnLowHP and state.huntRestingForHP,
        function() return me.PctHPs() end, hpResume)
    addHold('Mana', config.huntRestOnLowMana and state.huntRestingForMana,
        function() return me.PctMana() end, manaResume)
    addHold('Endurance', config.huntRestOnLowEndurance and state.huntRestingForEndurance,
        function() return me.PctEndurance() end, endResume)
    if config.huntWaitForGroupRecovery and state.huntGroupRecoveryHolds and next(state.huntGroupRecoveryHolds) then
        holds[#holds + 1] = 'Group recovery'
    end
    if #holds == 0 then return end
    wrappedTextColor(UI.warn, 'Waiting to pull')
    for _, hold in ipairs(holds) do wrappedText(hold) end
    ImGui.Spacing()
end

function drawDroidBotNavigationStatus()
    local route = state.pendingNavRoute
    if route then
        local now = route.pausedAt or mq.gettime()
        local elapsed = math.max(0, now - route.startedAt) / 1000
        local paused = route.pausedAt ~= nil
        wrappedTextColor(paused and UI.warn or UI.accent,
            string.format('%s   /   %.1f sec', paused and 'MQ2Nav paused' or 'MQ2Nav route active', elapsed))
        if ImGui.Button('Cancel this route') then route.cancelRequested = true end
    elseif selectedMovementMode() == 'nav' then
        local reason = navReadinessError()
        wrappedTextColor(reason and UI.warn or UI.muted, reason or 'MQ2Nav ready')
    end
    if state.lastNavResult and not route then
        ImGui.TextDisabled('Last route')
        wrappedText(state.lastNavResult)
    end
    if lockedDoorBlockActive() then
        wrappedTextColor(UI.warn, 'Locked door nearby. Hunt is limited to visible targets.')
    end
    ImGui.Spacing()
end

function drawHuntTargetSummary()
    local scan, choice = state.huntScanSummary, state.huntLastPullChoice
    local now = mq.gettime()
    local ignoredCount = 0
    for _, untilTime in pairs(state.huntBadTargetCooldowns or {}) do
        if (tonumber(untilTime) or 0) > now then ignoredCount = ignoredCount + 1 end
    end
    if not scan and not choice and ignoredCount == 0 then return end
    if choice then
        ImGui.TextDisabled('Last pull')
        wrappedText(choice)
    end
    if scan then
        ImGui.TextDisabled('Latest scan')
        wrappedTextColor(UI.muted, scan)
    end
    if ignoredCount > 0 then
        wrappedTextColor(UI.warn, string.format('Temporarily ignored spawns: %d', ignoredCount))
        if ImGui.Button('Clear ignored spawns') then
            state.huntBadTargetCooldowns = {}
            state.lastAlert.hunt_find = nil
        end
    end
    ImGui.Spacing()
end

function drawHuntNameFilters(rows, id, hint, allowReorder)
    if #rows == 0 then ImGui.TextDisabled('No filters'); return end
    local removeIndex, moveFrom, moveTo
    local count = #rows
    for i, entry in ipairs(rows) do
        if type(entry) ~= 'table' then
            entry = {text = tostring(entry or ''), enabled = true}
            rows[i] = entry
        end
        ImGui.PushID(id .. '_' .. i)
        entry.enabled = track(ImGui.Checkbox('##enabled', entry.enabled ~= false), entry.enabled ~= false)
        ImGui.SameLine()
        ImGui.SetNextItemWidth(allowReorder and -135 or -79)
        local value, changed = ImGui.InputTextWithHint('##text', hint, entry.text or '')
        if changed then entry.text = value; markConfigDirty() end
        if allowReorder then
            ImGui.SameLine()
            if i <= 1 then ImGui.BeginDisabled() end
            if ImGui.Button('^', 22, 0) and i > 1 then moveFrom, moveTo = i, i - 1 end
            if i <= 1 then ImGui.EndDisabled() end
            ImGui.SameLine()
            if i >= count then ImGui.BeginDisabled() end
            if ImGui.Button('v', 22, 0) and i < count then moveFrom, moveTo = i, i + 1 end
            if i >= count then ImGui.EndDisabled() end
        end
        ImGui.SameLine()
        if ImGui.Button('Remove', 66, 0) then removeIndex = i end
        ImGui.PopID()
    end
    if moveFrom and moveTo then
        swapListRows(rows, moveFrom, moveTo)
    elseif removeIndex then
        table.remove(rows, removeIndex)
        markConfigDirty()
    end
end

function drawDroidBotHuntRun()
    local returning = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    local paused = state.huntPullsPaused == true
    local running = config.huntEnabled
    local farming = DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled
    local status = returning and 'Returning' or (paused and 'Pulls paused'
        or (running and (farming and 'Epic Farm' or 'Hunting') or 'Stopped'))
    local tone = (returning or paused) and UI.warn or (running and UI.good or UI.muted)
    local summary = returning and DROID_RATQUEST_RETURN.status
        or (paused and state.huntUnattendedHold) or state.huntStatus or 'Idle'
    local width = ImGui.GetContentRegionAvail()
    local _, textHeight = ImGui.CalcTextSize(summary, false, math.max(1, width - 28))
    local panelHeight = ImGui.GetTextLineHeightWithSpacing() + textHeight + 18
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 10, 7)
    ImGui.PushStyleColor(ImGuiCol.ChildBg, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1)
    if ImGui.BeginChild('##hunt_run_status', 0, panelHeight, true, ImGuiWindowFlags.NoScrollbar) then
        ImGui.TextColored(tone[1], tone[2], tone[3], 1, status)
        ImGui.SameLine()
        ImGui.TextDisabled(returning and 'RatQuest' or movementModeLabel(selectedMovementMode()))
        wrappedText(summary)
    end
    ImGui.EndChild()
    ImGui.PopStyleColor()
    ImGui.PopStyleVar()

    if returning then
        if ImGui.Button('Cancel return') then DROID_RATQUEST_RETURN:cancel() end
        ImGui.Spacing()
        return
    end

    if state.crawlRecoveryHistory and ImGui.CollapsingHeader('Crawl recovery history') then
        for i = #state.crawlRecoveryHistory, 1, -1 do wrappedText(state.crawlRecoveryHistory[i]) end
    end
    if not running and DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN:retryAvailable(currentZoneKey()) then
        if ImGui.Button('Retry expedition return') then DROID_RATQUEST_RETURN:retry(currentZoneKey()) end
        sameLineIfRoom(110)
    end
    if drawDroidBotToneButton(running and 'Stop Hunt' or 'Start Hunt', running and UI.bad or UI.good,
        ImGui.CalcTextSize('Start Hunt') + 24) then
        if running then
            setHealthWatchMode('manual')
            state.huntLastEngageX, state.huntLastEngageY, state.huntLastEngageZ = nil, nil, nil
            state.huntLastEngageTargetId = 0
        else
            setHealthWatchMode('hunt')
        end
    end
    sameLineIfRoom(115)
    if not running then ImGui.BeginDisabled() end
    if ImGui.Button(paused and 'Resume pulls' or 'Pause pulls') and running then
        if paused then resetHuntUnattendedGuard() end
        state.huntPullsPaused = not paused
    end
    if not running then ImGui.EndDisabled() end

    sameLineIfRoom(140)
    local searching = huntActionIsPending('huntfind') or (state.huntRouteProbe and state.huntRouteProbe.force)
    local searchDisabled = paused or not running or searching
    if searchDisabled then ImGui.BeginDisabled() end
    if ImGui.Button(searching and 'Finding target...' or 'Find + Engage Now') and not searchDisabled then
        queueAction({type = 'huntfind'})
    end
    if searchDisabled then ImGui.EndDisabled() end
    local notice = state.huntManualSearchNotice
    if running and notice and notice.expiresAt > mq.gettime() and notice.text ~= summary then
        wrappedTextColor(UI.warn, 'Search skipped. ' .. notice.text)
    end
    ImGui.Spacing()
end

function healthWatchModeColor(modeName)
    modeName = modeName or healthWatchModeName()
    if healthWatchActiveModeName() ~= modeName then return UI.faint end
    if modeName == 'Hunt' then return UI.good end
    if modeName == 'Assist' then return UI.accent end
    return UI.faint
end

HW_UI_THEME_ORDER = { 'BLACK', 'TEAL', 'GOLD', 'STEEL' }
HW_UI_THEMES = {
    BLACK = {
        windowbg = { 0.065, 0.073, 0.086, 1.0 },
        bg       = { 0.089, 0.102, 0.122, 1.0 },
        hovered  = { 0.19, 0.22, 0.27, 1.0 },
        active   = { 0.22, 0.25, 0.30, 1.0 },
        button   = { 0.13, 0.15, 0.18, 1.0 },
        accent   = { 0.92, 0.74, 0.48, 1.0 },
        card     = { 0.10, 0.12, 0.15, 1.0 },
        cardHi   = { 0.18, 0.16, 0.13, 1.0 },
    },
    TEAL = {
        windowbg = { 0.10, 0.14, 0.15, 1.0 },
        bg       = { 0.03, 0.19, 0.20, 1.0 },
        hovered  = { 0.04, 0.31, 0.32, 1.0 },
        active   = { 0.05, 0.40, 0.42, 1.0 },
        button   = { 0.05, 0.25, 0.27, 1.0 },
        accent   = { 0.34, 0.82, 0.82, 1.0 },
        card     = { 0.12, 0.18, 0.19, 1.0 },
        cardHi   = { 0.10, 0.26, 0.28, 1.0 },
    },
    GOLD = {
        windowbg = { 0.15, 0.13, 0.10, 1.0 },
        bg       = { 0.28, 0.17, 0.04, 1.0 },
        hovered  = { 0.48, 0.32, 0.07, 1.0 },
        active   = { 0.58, 0.41, 0.10, 1.0 },
        button   = { 0.38, 0.24, 0.06, 1.0 },
        accent   = { 0.95, 0.70, 0.24, 1.0 },
        card     = { 0.18, 0.15, 0.11, 1.0 },
        cardHi   = { 0.27, 0.20, 0.10, 1.0 },
    },
    STEEL = {
        windowbg = { 0.12, 0.13, 0.16, 1.0 },
        bg       = { 0.15, 0.20, 0.28, 1.0 },
        hovered  = { 0.24, 0.34, 0.48, 1.0 },
        active   = { 0.22, 0.39, 0.62, 1.0 },
        button   = { 0.20, 0.28, 0.40, 1.0 },
        accent   = { 0.42, 0.66, 0.98, 1.0 },
        card     = { 0.16, 0.17, 0.21, 1.0 },
        cardHi   = { 0.13, 0.20, 0.30, 1.0 },
    },
}

function applyHealthWatchTheme()
    local theme = HW_UI_THEMES[tostring(config.uiTheme or 'BLACK'):upper()] or HW_UI_THEMES.BLACK
    local alpha = (tonumber(config.uiOpacity or 96) or 96) / 100
    if alpha < 0.35 then alpha = 0.35 end
    if alpha > 1 then alpha = 1 end

    UI.accent = theme.accent or UI.accent
    UI.cardBg = theme.card or UI.cardBg
    UI.cardBgHi = theme.cardHi or UI.cardBgHi

    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, 8)
    ImGui.PushStyleVar(ImGuiStyleVar.FrameRounding, 4)
    ImGui.PushStyleVar(ImGuiStyleVar.ChildRounding, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.TabRounding, 4)
    ImGui.PushStyleVar(ImGuiStyleVar.FramePadding, 6, 4)
    ImGui.PushStyleVar(ImGuiStyleVar.ItemSpacing, 8, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.GrabRounding, 4)
    ImGui.PushStyleVar(ImGuiStyleVar.PopupRounding, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.ScrollbarRounding, 6)

    ImGui.PushStyleColor(ImGuiCol.WindowBg, theme.windowbg[1], theme.windowbg[2], theme.windowbg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.TitleBg, theme.bg[1], theme.bg[2], theme.bg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.TitleBgActive, theme.active[1], theme.active[2], theme.active[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.FrameBg, theme.bg[1], theme.bg[2], theme.bg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.FrameBgHovered, theme.hovered[1], theme.hovered[2], theme.hovered[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.FrameBgActive, theme.active[1], theme.active[2], theme.active[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.Button, theme.button[1], theme.button[2], theme.button[3], theme.button[4])
    ImGui.PushStyleColor(ImGuiCol.ButtonHovered, theme.hovered[1], theme.hovered[2], theme.hovered[3], theme.hovered[4])
    ImGui.PushStyleColor(ImGuiCol.ButtonActive, theme.active[1], theme.active[2], theme.active[3], theme.active[4])
    ImGui.PushStyleColor(ImGuiCol.Tab, theme.bg[1], theme.bg[2], theme.bg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.Border, theme.hovered[1], theme.hovered[2], theme.hovered[3], 0.6)
    ImGui.PushStyleColor(ImGuiCol.Header, theme.cardHi[1], theme.cardHi[2], theme.cardHi[3], 1.0)
    ImGui.PushStyleColor(ImGuiCol.HeaderHovered, theme.hovered[1], theme.hovered[2], theme.hovered[3], 1.0)
    ImGui.PushStyleColor(ImGuiCol.HeaderActive, theme.active[1], theme.active[2], theme.active[3], 1.0)
    ImGui.PushStyleColor(ImGuiCol.SliderGrab, theme.accent[1], theme.accent[2], theme.accent[3], 0.8)
    ImGui.PushStyleColor(ImGuiCol.TabActive, theme.active[1], theme.active[2], theme.active[3], theme.active[4])
    ImGui.PushStyleColor(ImGuiCol.TabHovered, theme.hovered[1], theme.hovered[2], theme.hovered[3], theme.hovered[4])
    ImGui.PushStyleColor(ImGuiCol.TabUnfocused, theme.bg[1], theme.bg[2], theme.bg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.TabUnfocusedActive, theme.hovered[1], theme.hovered[2], theme.hovered[3], theme.hovered[4])
    ImGui.PushStyleColor(ImGuiCol.PopupBg, theme.bg[1], theme.bg[2], theme.bg[3], alpha)
    ImGui.PushStyleColor(ImGuiCol.CheckMark, UI.accent[1], UI.accent[2], UI.accent[3], UI.accent[4])
    ImGui.PushStyleColor(ImGuiCol.Separator, theme.hovered[1], theme.hovered[2], theme.hovered[3], theme.hovered[4])

    -- Cover the parts that would otherwise keep ImGui's default colours.
    local function themed(id, rgb, a) ImGui.PushStyleColor(id, rgb[1], rgb[2], rgb[3], a) end
    themed(ImGuiCol.TitleBgCollapsed, theme.bg, alpha)
    themed(ImGuiCol.ScrollbarBg, theme.windowbg, 0)
    themed(ImGuiCol.ScrollbarGrab, theme.button, 1)
    themed(ImGuiCol.ScrollbarGrabHovered, theme.hovered, 1)
    themed(ImGuiCol.ScrollbarGrabActive, theme.active, 1)
    themed(ImGuiCol.SliderGrabActive, UI.accent, 1)
    themed(ImGuiCol.ResizeGrip, UI.accent, 0.20)
    themed(ImGuiCol.ResizeGripHovered, UI.accent, 0.60)
    themed(ImGuiCol.ResizeGripActive, UI.accent, 0.90)
    themed(ImGuiCol.TextSelectedBg, UI.accent, 0.35)

    return 9, 32
end

function drawDroidBotThemePicker(current)
    local width = ImGui.GetContentRegionAvail()
    local gap = 8
    local perRow = width >= 420 and 4 or (width >= 190 and 2 or 1)
    local buttonWidth = math.floor((width - (perRow - 1) * gap) / perRow)
    local buttonHeight = ImGui.GetFontSize() + 35
    ImGui.PushStyleVar(ImGuiStyleVar.ButtonTextAlign, 0.5, 0.18)

    for i, key in ipairs(HW_UI_THEME_ORDER) do
        local theme = HW_UI_THEMES[key]
        local label = key:sub(1, 1) .. key:sub(2):lower()
        ImGui.PushStyleColor(ImGuiCol.Button, theme.card[1], theme.card[2], theme.card[3], 1)
        ImGui.PushStyleColor(ImGuiCol.ButtonHovered, theme.hovered[1], theme.hovered[2], theme.hovered[3], 1)
        ImGui.PushStyleColor(ImGuiCol.ButtonActive, theme.active[1], theme.active[2], theme.active[3], 1)
        if ImGui.Button(label .. '##theme_' .. key, buttonWidth, buttonHeight) then current = key end
        ImGui.PopStyleColor(3)

        if buttonWidth >= 34 then
            local left, _ = ImGui.GetItemRectMin()
            local right, bottom = ImGui.GetItemRectMax()
            local draw = ImGui.GetWindowDrawList()
            local inset = 8
            local swatchWidth = (right - left - inset * 2 - 6) / 3
            local function tint(rgb)
                return ImGui.GetColorU32(ImVec4(rgb[1], rgb[2], rgb[3], 1))
            end
            for n, rgb in ipairs({theme.windowbg, theme.button, theme.accent}) do
                local x = left + inset + (n - 1) * (swatchWidth + 3)
                draw:AddRectFilled(ImVec2(x, bottom - 18), ImVec2(x + swatchWidth, bottom - 9), tint(rgb), 2)
            end
            if current == key then
                draw:AddRectFilled(ImVec2(left + inset, bottom - 4), ImVec2(right - inset, bottom - 2), tint(theme.accent), 1)
            end
        end

        if i % perRow ~= 0 and i < #HW_UI_THEME_ORDER then ImGui.SameLine(0, gap) end
    end
    ImGui.PopStyleVar()
    return current
end

-- Tinted button for primary start/stop actions.
function drawDroidBotToneButton(label, tone, width)
    ImGui.PushStyleColor(ImGuiCol.Button, tone[1] * 0.38, tone[2] * 0.38, tone[3] * 0.38, 1)
    ImGui.PushStyleColor(ImGuiCol.ButtonHovered, tone[1] * 0.55, tone[2] * 0.55, tone[3] * 0.55, 1)
    ImGui.PushStyleColor(ImGuiCol.ButtonActive, tone[1] * 0.30, tone[2] * 0.30, tone[3] * 0.30, 1)
    local pressed = ImGui.Button(label, width or 0, 0)
    ImGui.PopStyleColor(3)
    return pressed
end

-- Bold-ish section header with an accent underline.
function sectionHeader(text, col)
    col = col or UI.accent
    ImGui.Spacing()
    ImGui.PushStyleColor(ImGuiCol.Text, col[1], col[2], col[3], col[4])
    ImGui.Text(text)
    ImGui.PopStyleColor()
    ImGui.Separator()
    ImGui.Spacing()
end

function drawDroidBotField(label)
    local width = ImGui.GetContentRegionAvail()
    local labelWidth = math.min(200, math.floor(width * 0.46))
    local inline = width >= 315 and ImGui.CalcTextSize(label) + 12 <= labelWidth
    if inline then ImGui.AlignTextToFramePadding() end
    ImGui.TextColored(UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4], label)
    if inline then
        ImGui.SameLine(0, labelWidth - ImGui.CalcTextSize(label))
    end
    ImGui.SetNextItemWidth(-1)
end

function settingsInputText(label, id, value, maxLen)
    drawDroidBotField(label)
    return ImGui.InputText('##' .. tostring(id or label), value or '', maxLen or 128)
end

function settingsSliderInt(label, id, value, minValue, maxValue)
    drawDroidBotField(label)
    return ImGui.SliderInt('##' .. tostring(id or label), value, minValue, maxValue)
end

function sameLineIfRoom(minNextWidth)
    local availX = select(1, ImGui.GetContentRegionAvail()) or 0
    if availX >= (tonumber(minNextWidth or 120) or 120) then
        ImGui.SameLine()
    end
end

function wrappedText(text)
    if ImGui.TextWrapped then
        ImGui.TextWrapped(tostring(text or ''))
    else
        ImGui.Text(tostring(text or ''))
    end
end

function wrappedTextColored(r, g, b, a, text)
    ImGui.PushStyleColor(ImGuiCol.Text, r or 1.0, g or 1.0, b or 1.0, a or 1.0)
    wrappedText(text)
    ImGui.PopStyleColor()
end

function wrappedTextColor(col, text)
    col = col or UI.muted
    wrappedTextColored(col[1], col[2], col[3], col[4], text)
end

-- Collapsible section header that defaults closed. Returns true when the
-- section body should be drawn. Replaces the old Separator()+Text() pattern so
-- each tab reads as a set of tidy, foldable groups. (Forward-declared above.)
collapsible = function(label, defaultOpen)
    if defaultOpen == true then
        ImGui.SetNextItemOpen(true, ImGuiCond.FirstUseEver)
    end
    ImGui.PushStyleVar(ImGuiStyleVar.FramePadding, 8, 6)
    ImGui.PushStyleColor(ImGuiCol.Header, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1)
    local open = ImGui.CollapsingHeader(label)
    ImGui.PopStyleColor()
    ImGui.PopStyleVar()
    if open then ImGui.Spacing() end
    return open
end

-- A small labelled "stat card" drawn inside a child frame.
-- value is the big number/text; col tints the value.
function statCard(id, label, value, col, width, height)
    col                 = col or { 0.92, 0.92, 0.95, 1.0 }
    width               = width or 120
    height              = height or 52
    local noScrollFlags = ImGuiWindowFlags.NoScrollbar + ImGuiWindowFlags.NoScrollWithMouse
    ImGui.PushStyleColor(ImGuiCol.ChildBg, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], UI.cardBg[4])
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 8, 5)
    ImGui.BeginChild('card_' .. id, width, height, true, noScrollFlags)
    ImGui.PushStyleColor(ImGuiCol.Text, UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4])
    ImGui.Text(tostring(label))
    ImGui.PopStyleColor()
    ImGui.PushStyleColor(ImGuiCol.Text, col[1], col[2], col[3], col[4])
    ImGui.Text(tostring(value))
    ImGui.PopStyleColor()
    ImGui.EndChild()
    ImGui.PopStyleVar()
    ImGui.PopStyleColor()
end

-- Lay out metric cards without overflowing narrow workspaces.
function statCardGrid(cards, idPrefix)
    local width = ImGui.GetContentRegionAvail()
    local perRow = math.max(1, math.min(#cards, math.floor((width + 8) / 112)))
    local cardWidth = math.floor((width - (perRow - 1) * 8) / perRow)
    local cardHeight = ImGui.GetTextLineHeightWithSpacing() * 2 + 12
    for i, card in ipairs(cards) do
        statCard(idPrefix .. i, card[1], card[2], card[3], cardWidth, cardHeight)
        if i % perRow ~= 0 and i < #cards then ImGui.SameLine() end
    end
end

-- Coloured progress bar with an inline label, for HP/Mana/Endurance.
-- barWidth: optional fixed bar width (default -1 = fill remaining space).
function statBar(label, pct, col, barWidth)
    pct = math.max(0, math.min(100, tonumber(pct or 0) or 0))
    col = col or UI.accent
    ImGui.PushStyleColor(ImGuiCol.Text, UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4])
    ImGui.Text(label)
    ImGui.PopStyleColor()
    ImGui.SameLine(90)
    ImGui.PushStyleColor(ImGuiCol.PlotHistogram, col[1], col[2], col[3], col[4])
    ImGui.PushStyleColor(ImGuiCol.FrameBg, UI.barTrack[1], UI.barTrack[2], UI.barTrack[3], UI.barTrack[4])
    ImGui.ProgressBar(pct / 100, ImVec2(barWidth or -1, 16), string.format('%d%%', pct))
    ImGui.PopStyleColor(2)
end

-- Like statBar but with a caller-supplied overlay string (e.g. to append a
-- distance) and an optional label-column width.
function statBarOverlay(label, pct, col, overlay, labelWidth)
    pct = math.max(0, math.min(100, tonumber(pct or 0) or 0))
    col = col or UI.accent
    ImGui.PushStyleColor(ImGuiCol.Text, UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4])
    ImGui.Text(label)
    ImGui.PopStyleColor()
    ImGui.SameLine(labelWidth or 90)
    ImGui.PushStyleColor(ImGuiCol.PlotHistogram, col[1], col[2], col[3], col[4])
    ImGui.PushStyleColor(ImGuiCol.FrameBg, UI.barTrack[1], UI.barTrack[2], UI.barTrack[3], UI.barTrack[4])
    ImGui.ProgressBar(pct / 100, ImVec2(-1, 16), tostring(overlay or string.format('%d%%', pct)))
    ImGui.PopStyleColor(2)
end

-- A clean two-column "key / value" row using columns, with a tinted value.
function kvRow(label, value, valueCol)
    ImGui.PushStyleColor(ImGuiCol.Text, UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4])
    ImGui.Text(tostring(label))
    ImGui.PopStyleColor()
    ImGui.NextColumn()
    if valueCol then
        wrappedTextColor(valueCol, tostring(value))
    else
        wrappedText(tostring(value))
    end
    ImGui.NextColumn()
end

-- Pick a status colour for an on/off-ish state.

function eventTextColor(level)
    if level == 'error' then return UI.bad end
    if level == 'warn' then return UI.warn end
    if level == 'success' then return UI.good end
    if level == 'debug' then return UI.accent end
    return { 0.86, 0.86, 0.88, 1.0 }
end

function eventLevelLabel(level)
    local lvl = eventLevelFlag(level)
    if lvl == 'success' then return 'INFO' end
    if lvl == 'warn' then return 'WARN' end
    if lvl == 'error' then return 'ERROR' end
    if lvl == 'debug' then return 'DEBUG' end
    return 'INFO'
end

function eventLevelVisible(level)
    local lvl = eventLevelFlag(level)
    if lvl == 'info' then return config.logShowInfo ~= false end
    if lvl == 'success' then return config.logShowSuccess ~= false end
    if lvl == 'warn' then return config.logShowWarn ~= false end
    if lvl == 'error' then return config.logShowError ~= false end
    if lvl == 'debug' then return config.logShowDebug ~= false end
    return config.logShowInfo ~= false
end

function eventCategoryVisible(flag)
    flag = tostring(flag or 'general'):lower()
    if flag == 'targeting' then return config.logShowTargeting ~= false end
    if flag == 'hp' then return config.logShowHPAlerts ~= false end
    if flag == 'healing' then return config.logShowHealing ~= false end
    if flag == 'buffs' then return config.logShowBuffs ~= false end
    if flag == 'combat' then return config.logShowCombat ~= false end
    if flag == 'loot' then return config.logShowLoot ~= false end
    if flag == 'bots' then return config.logShowBots ~= false end
    if flag == 'system' then return config.logShowSystem ~= false end
    if flag == 'debug' then return config.logShowDebug ~= false end
    return config.logShowGeneral ~= false
end

function eventVisible(entry)
    if type(entry) == 'table' then
        entry.category = entry.category or eventFlagForMessage(entry.level, entry.text)
        entry.flag = eventConsoleFlagForCategory(entry.level, entry.category)
        return eventLevelVisible(entry.level) and eventCategoryVisible(entry.category)
    end

    return eventLevelVisible(entry)
end

DROIDBOT_QUEUE_LABELS = {
    self = 'Self heal', selfhealaction = 'Self heal', selfhealitem = 'Heal item',
    pet = 'Pet heal', playerbuff = 'Player buff', petbuff = 'Pet buff',
    summon = 'Summon pet', summoncompanion = 'Recall pet', petattack = 'Pet attack',
    huntfind = 'Find a target', huntengage = 'Engage', huntcontrol = 'Control add', huntdamage = 'Damage action',
    petcommands = 'Pet command set', petcommand = 'Pet command', advloot = 'Loot', corpsecleanup = 'Corpse cleanup',
    dexrelay = 'Relay movement', mq2meleeresume = 'Restore MQ2Melee',
    bagvendorsell = 'Vendor trip', bagvendortest = 'Vendor test', emubot = 'Bot command', emuformation = 'Formation',
    epicaction = 'Epic quest action', epiccorpseloot = 'Epic corpse loot',
}

function describeDroidBotQueuedAction(action)
    local title = DROIDBOT_QUEUE_LABELS[action.type] or tostring(action.type or 'Action')
    if action.type == 'huntengage' and action.defensive then title = 'Defend' end
    local name = action.name or action.targetName or action.spell
    if name and name ~= '' then return title .. ' / ' .. tostring(name) end
    return title
end

function droidBotQueueStatus()
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then return 'Waiting for RatQuest return' end
    if mq.TLO.Me.Zoning() then return 'Waiting for zone load' end
    if isDroidBotFeigning() then return 'Waiting while feigned' end
    if state.pendingNavRoute and not (config.ratQuestCastWhileMoving and healIsPending()) then
        return state.pendingNavRoute.pausedAt and 'Waiting for paused navigation' or 'Waiting for navigation'
    end
    if isCasting() then return 'Waiting for current cast' end
    local queue, head = normalizeActionQueueBounds()
    if not config.ratQuestCastWhileMoving and isHealAction(queue[head]) and mq.TLO.Me.Moving() then return 'Waiting to stop moving for a heal' end
    return 'Ready to process'
end

function drawDroidBotActionQueue()
    local count = actionQueueCount()
    if count == 0 then
        ImGui.TextDisabled('No actions queued')
        return
    end
    ImGui.Text(string.format('%d pending', count))
    sameLineIfRoom(95)
    if ImGui.Button('Clear Queue') then
        clearActionQueue()
        return
    end
    wrappedTextColor(UI.muted, droidBotQueueStatus())
    ImGui.Separator()
    local queue, head, tail = normalizeActionQueueBounds()
    for i = head, tail do
        local action = queue[i]
        if action then
            local label = describeDroidBotQueuedAction(action)
            if isHealAction(action) then wrappedTextColor(UI.good, label) else wrappedText(label) end
        end
    end
end

function drawEventLogTab()
    state.eventLogSearch = settingsInputText('Search events', 'console_search', state.eventLogSearch or '', 128)
    local search = trim(state.eventLogSearch):lower()

    ImGui.SetNextItemWidth(170)
    if ImGui.BeginCombo('##consoleflags', 'Filters') then
        ImGui.TextColored(UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4], 'Severity')
        config.logShowInfo = track(ImGui.Checkbox('Info##loginfo', config.logShowInfo ~= false), config.logShowInfo ~= false)
        config.logShowSuccess = track(ImGui.Checkbox('Green status##logsuccess', config.logShowSuccess ~= false), config.logShowSuccess ~= false)
        config.logShowWarn = track(ImGui.Checkbox('Warnings##logwarn', config.logShowWarn ~= false), config.logShowWarn ~= false)
        config.logShowError = track(ImGui.Checkbox('Errors##logerror', config.logShowError ~= false), config.logShowError ~= false)
        config.logShowDebug = track(ImGui.Checkbox('Debug##logdebug', config.logShowDebug ~= false), config.logShowDebug ~= false)
        ImGui.Separator()
        ImGui.TextColored(UI.muted[1], UI.muted[2], UI.muted[3], UI.muted[4], 'Categories')
        config.logShowSystem = track(ImGui.Checkbox('System##logsystem', config.logShowSystem ~= false), config.logShowSystem ~= false)
        config.logShowTargeting = track(ImGui.Checkbox('Targeting##logtargeting', config.logShowTargeting ~= false), config.logShowTargeting ~= false)
        config.logShowHPAlerts = track(ImGui.Checkbox('HP Alerts##loghp', config.logShowHPAlerts ~= false), config.logShowHPAlerts ~= false)
        config.logShowHealing = track(ImGui.Checkbox('Healing##loghealing', config.logShowHealing ~= false), config.logShowHealing ~= false)
        config.logShowBuffs = track(ImGui.Checkbox('Buffs##logbuffs', config.logShowBuffs ~= false), config.logShowBuffs ~= false)
        config.logShowCombat = track(ImGui.Checkbox('Combat##logcombat', config.logShowCombat ~= false), config.logShowCombat ~= false)
        config.logShowLoot = track(ImGui.Checkbox('Loot / Bags##logloot', config.logShowLoot ~= false), config.logShowLoot ~= false)
        config.logShowBots = track(ImGui.Checkbox('Bots / Assist##logbots', config.logShowBots ~= false), config.logShowBots ~= false)
        ImGui.Separator()
        config.logMaxLines = track(ImGui.SliderInt('Max lines##eventlogmax', config.logMaxLines, 20, 1000), config.logMaxLines)
        ImGui.EndCombo()
    end
    sameLineIfRoom(105)
    config.logShowTimestamps = track(ImGui.Checkbox('Timestamps##logtimestamps', config.logShowTimestamps ~= false), config.logShowTimestamps ~= false)
    sameLineIfRoom(105)
    config.logAutoScroll = track(ImGui.Checkbox('Auto-scroll##logautoscroll', config.logAutoScroll ~= false), config.logAutoScroll ~= false)
    sameLineIfRoom(95)
    if ImGui.SetClipboardText and ImGui.Button('Copy Visible') then
        local lines = {}
        for _, entry in ipairs(state.eventLog or {}) do
            local level = tostring(entry.level or 'info')
            entry.category = entry.category or eventFlagForMessage(level, entry.text)
            entry.flag = eventConsoleFlagForCategory(level, entry.category)
            if eventVisible(entry) and (search == '' or tostring(entry.text or ''):lower():find(search, 1, true)) then
                local flag = eventLevelLabel(level)
                local prefix = config.logShowTimestamps ~= false and (tostring(entry.time or '') .. '  ' .. flag) or flag
                lines[#lines + 1] = prefix .. '  ' .. tostring(entry.text or '')
            end
        end
        safeCall(function() ImGui.SetClipboardText(table.concat(lines, '\n')) end)
    end
    sameLineIfRoom(65)
    if ImGui.Button('Clear') then
        state.eventLog = {}
        state.eventLogLastDrawEntry = nil
    end

    local log = state.eventLog or {}
    if #log == 0 then
        wrappedTextColor(UI.faint, 'No events recorded yet.')
        return
    end

    local _, contentY = ImGui.GetContentRegionAvail()
    if contentY < 120 then contentY = 120 end
    local flags = ImGuiWindowFlags.AlwaysVerticalScrollbar
    if ImGui.BeginChild('##healthwatch_eventlog', 0, contentY, true, flags) then
        local visible = 0
        for _, entry in ipairs(log) do
            local level = tostring(entry.level or 'info')
            entry.category = entry.category or eventFlagForMessage(level, entry.text)
            entry.flag = eventConsoleFlagForCategory(level, entry.category)
            if eventVisible(entry) and (search == '' or tostring(entry.text or ''):lower():find(search, 1, true)) then
                visible = visible + 1
                local flag = eventLevelLabel(level)
                local col = eventTextColor(level)
                local prefix = config.logShowTimestamps ~= false and (tostring(entry.time or '') .. '  ' .. flag) or flag
                ImGui.TextColored(col[1], col[2], col[3], 1, prefix)
                sameLineIfRoom(135)
                wrappedText(tostring(entry.text or ''))
            end
        end
        if visible == 0 then
            wrappedTextColor(UI.faint, 'No events match the search and filters.')
        end
        if config.logAutoScroll ~= false and search == '' and log[#log] ~= state.eventLogLastDrawEntry then
            ImGui.SetScrollHereY(1.0)
        end
        if search == '' then state.eventLogLastDrawEntry = log[#log] end
    end
    ImGui.EndChild()
end

function stancePreview()
    local index = tonumber(config.emuBotStanceIndex or 5) or 5
    if index < 1 then index = 1 end
    if index > #EMU_BOT_STANCES then index = #EMU_BOT_STANCES end
    return string.format('%d. %s', index, EMU_BOT_STANCES[index] or 'Aggressive')
end

function drawEmuHelperTab(busy)
    sectionHeader('EmuHelper Lite', UI.accent)
    wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Bot roster commands and group formations borrowed from EmuHelper.')

    if collapsible('Bot Commands') then
        if ImGui.Button('Spawn Bots') then queueAction({ type = 'emubot', command = 'spawn' }) end
        ImGui.SameLine()
        if ImGui.Button('Invite Bots') then queueAction({ type = 'emubot', command = 'invite' }) end
        ImGui.SameLine()
        if ImGui.Button('Summon Bots') then queueAction({ type = 'emubot', command = 'summon' }) end
        ImGui.SameLine()
        if ImGui.Button('Set Stance') then queueAction({ type = 'emubot', command = 'stance' }) end
        ImGui.SameLine()
        if ImGui.Button('Set Range') then queueAction({ type = 'emubot', command = 'range' }) end

        ImGui.SetNextItemWidth(210)
        if ImGui.BeginCombo('Bot stance##emustance', stancePreview()) then
            for i, stance in ipairs(EMU_BOT_STANCES) do
                local selected = (tonumber(config.emuBotStanceIndex or 5) == i)
                if ImGui.Selectable(string.format('%d. %s##stance%d', i, stance, i), selected) then
                    config.emuBotStanceIndex = i
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end
                if selected then ImGui.SetItemDefaultFocus() end
            end
            ImGui.EndCombo()
        end

        config.emuBotCasterRange = track(ImGui.SliderInt('Caster range##emucasterrange', config.emuBotCasterRange, 1, 300), config.emuBotCasterRange)
        ImGui.SetNextItemWidth(210)
        if ImGui.BeginCombo('Range mode##emurangemode', tostring(config.emuBotCasterRangeMode or 'target')) then
            for _, mode in ipairs(EMU_CASTER_RANGE_MODES) do
                local selected = (config.emuBotCasterRangeMode == mode)
                if ImGui.Selectable(mode, selected) then
                    config.emuBotCasterRangeMode = mode
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end
                if selected then ImGui.SetItemDefaultFocus() end
            end
            ImGui.EndCombo()
        end
        config.emuBotCommandDelayMs = track(ImGui.SliderInt('Delay between bot commands (ms)##emubotdelay', config.emuBotCommandDelayMs, 0, 3000), config.emuBotCommandDelayMs)
        config.emuBotTargetWaitMs = track(ImGui.SliderInt('Target wait for stance/range (ms)##emubotwait', config.emuBotTargetWaitMs, 500, 10000), config.emuBotTargetWaitMs)
    end

    if collapsible('Bot Roster') then
        if ImGui.Button('Add Bot##emubotadd') then
            table.insert(config.emuBotRoster, { name = '', enabled = true })
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
        ImGui.SameLine()
        if ImGui.Button('Add Group Members##emubotaddgroup') then
            local added = addGroupMembersToNamedRoster(config.emuBotRoster)
            echoStatus(added > 0 and 'success' or 'info',
                added > 0 and ('Added %d group member(s) to bot roster.') or 'All current group members are already listed.',
                added)
        end
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Only enabled bot names receive bot commands.')

        local removeBotIndex = nil
        for i, row in ipairs(config.emuBotRoster or {}) do
            if type(row) ~= 'table' then
                row = { name = tostring(row or ''), enabled = true }
                config.emuBotRoster[i] = row
            end
            ImGui.PushID('emubot_' .. i)
            row.enabled = track(ImGui.Checkbox('##enabled', row.enabled ~= false), row.enabled ~= false)
            ImGui.SameLine()
            ImGui.SetNextItemWidth(-40)
            local oldName = row.name or ''
            local newName, changed = ImGui.InputText('##name', oldName, 64)
            if changed then
                row.name = newName
                state.dirty = true
                state.lastDirtyTime = mq.gettime()
            end
            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then removeBotIndex = i end
            ImGui.PopID()
        end
        if removeBotIndex then
            table.remove(config.emuBotRoster, removeBotIndex)
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
    end

    if collapsible('Group Formations') then
        config.emuFormationUseBotRoster = track(ImGui.Checkbox('Use bot roster instead of current group##emuformationroster', config.emuFormationUseBotRoster), config.emuFormationUseBotRoster)
        config.emuFormationDistance = track(ImGui.SliderInt('Formation distance##emuformationdist', config.emuFormationDistance, 1, 100), config.emuFormationDistance)
        config.emuFormationDelayMs = track(ImGui.SliderInt('Delay between formation commands (ms)##emuformationdelay', config.emuFormationDelayMs, 0, 2000), config.emuFormationDelayMs)

        ImGui.SetNextItemWidth(160)
        if ImGui.BeginCombo('Line direction##emulinedir', tostring(config.emuFormationDirection or 'north')) then
            for _, dir in ipairs({ 'north', 'south', 'west', 'east' }) do
                local selected = (config.emuFormationDirection == dir)
                if ImGui.Selectable(dir, selected) then
                    config.emuFormationDirection = dir
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end
                if selected then ImGui.SetItemDefaultFocus() end
            end
            ImGui.EndCombo()
        end

        config.emuFormationCommandTemplate = track(
            settingsInputText('Formation command template', 'emuformationtemplate', config.emuFormationCommandTemplate, 160),
            config.emuFormationCommandTemplate)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Placeholders: {name}, {x}, {y}, {z}. Default uses /dex ... /nav locxyz.')

        if ImGui.Button('Circle') then queueAction({ type = 'emuformation', shape = 'circle' }) end
        ImGui.SameLine()
        if ImGui.Button('Line') then queueAction({ type = 'emuformation', shape = 'line' }) end
        ImGui.SameLine()
        if ImGui.Button('Halfmoon') then queueAction({ type = 'emuformation', shape = 'halfmoon' }) end
    end
end

function drawDroidAssistTab(busy)
    sectionHeader('Follow / Assist', UI.accent)

    local newAssistEnabled = ImGui.Checkbox('Enable follow / assist##daenabled', config.droidAssistEnabled)
    if newAssistEnabled ~= config.droidAssistEnabled then
        setHealthWatchMode(newAssistEnabled and 'assist' or 'manual')
    end
    ImGui.SameLine()
    wrappedTextColor(UI.muted,
        string.format('Status: %s', tostring(state.droidAssistStatus or 'Idle')))

    if collapsible('Master') then
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Current: ' .. droidAssistMasterLabel())
        if ImGui.Button('Set From Target##damaster') then droidAssistSetMasterFromTarget() end
        ImGui.SameLine()
        if ImGui.Button('Report##dareport') then droidAssistCommand({ 'assist', 'report' }) end

        local oldMaster = config.droidAssistMaster or ''
        local newMaster, changed = settingsInputText('Master name', 'damastername', oldMaster, 64)
        if changed then
            config.droidAssistMaster = newMaster
            config.droidAssistMasterID = 0
            markConfigDirty()
        end
    end

    if collapsible('Follow') then
        config.droidAssistFollowEnabled = track(ImGui.Checkbox('Follow master##dafollow', config.droidAssistFollowEnabled), config.droidAssistFollowEnabled)
        config.droidAssistFollowUseWarp = track(ImGui.Checkbox('Use MQ2Nav to catch up##dawarpfollow', config.droidAssistFollowUseWarp), config.droidAssistFollowUseWarp)
        config.droidAssistStandToFollow = track(ImGui.Checkbox('Stand before following##dastandfollow', config.droidAssistStandToFollow), config.droidAssistStandToFollow)
        config.droidAssistSitWhenStopped = track(ImGui.Checkbox('Sit when stopped##dasitstopped', config.droidAssistSitWhenStopped), config.droidAssistSitWhenStopped)
        config.droidAssistPulseMs = track(ImGui.SliderInt('Follow / assist pulse (ms)##dapulse', config.droidAssistPulseMs, 100, 3000), config.droidAssistPulseMs)
        if config.droidAssistFollowUseWarp then
            config.droidAssistWarpFollowDistance = track(ImGui.SliderInt('Catch up when farther than##dawarpdist', config.droidAssistWarpFollowDistance, 5, 500), config.droidAssistWarpFollowDistance)
            wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'MQ2Nav handles follow movement. Rwarp commands are disabled.')
        else
            config.droidAssistFollowCmdTemplate = track(settingsInputText('Follow command template', 'dafollowcmd', config.droidAssistFollowCmdTemplate, 96), config.droidAssistFollowCmdTemplate)
            config.droidAssistFollowOffCmd = track(settingsInputText('Follow off command', 'dafollowoff', config.droidAssistFollowOffCmd, 64), config.droidAssistFollowOffCmd)
        end
    end

    if collapsible('Assist Combat') then
        config.droidAssistCombatEnabled = track(ImGui.Checkbox('Assist master target##dacombat', config.droidAssistCombatEnabled), config.droidAssistCombatEnabled)
        config.droidAssistCastDamage = track(ImGui.Checkbox('Use Player > Damage rotation while assisting##dacastdamage', config.droidAssistCastDamage), config.droidAssistCastDamage)
        config.droidAssistPauseDuringHunt = track(ImGui.Checkbox('Pause follow / assist while Hunting is enabled##dapausehunt', config.droidAssistPauseDuringHunt), config.droidAssistPauseDuringHunt)
        config.droidAssistAssistAtPct = track(ImGui.SliderInt('Assist when target HP <= ##daassistpct', config.droidAssistAssistAtPct, 1, 100), config.droidAssistAssistAtPct)
        config.droidAssistTargetWaitMs = track(ImGui.SliderInt('Assist target wait (ms)##datargetwait', config.droidAssistTargetWaitMs, 0, 3000), config.droidAssistTargetWaitMs)
        config.droidAssistUseStick = track(ImGui.Checkbox('Use stick while assisting##dastickenabled', config.droidAssistUseStick), config.droidAssistUseStick)
        if not config.droidAssistUseStick then ImGui.BeginDisabled() end
        config.droidAssistStickCmd = track(settingsInputText('Stick command', 'dastickcmd', config.droidAssistStickCmd, 128), config.droidAssistStickCmd)
        if not config.droidAssistUseStick then ImGui.EndDisabled() end
        config.droidAssistAttackCmd = track(settingsInputText('Attack command', 'daattackcmd', config.droidAssistAttackCmd, 64), config.droidAssistAttackCmd)
        config.droidAssistStopAttackCmd = track(settingsInputText('Stop attack command', 'dastopattack', config.droidAssistStopAttackCmd, 64), config.droidAssistStopAttackCmd)
        config.droidAssistStickOffCmd = track(settingsInputText('Stick off command', 'dastickoff', config.droidAssistStickOffCmd, 64), config.droidAssistStickOffCmd)
    end

    if collapsible('Manual Commands') then
        if ImGui.Button('Stop##dastop') then
            droidAssistStopMovement(false)
            state.droidAssistStatus = 'Stopped manually.'
        end
        ImGui.SameLine()
        if ImGui.Button('Sit##dasit') then droidAssistStopMovement(true) end
        ImGui.SameLine()
        if ImGui.Button('Stand##dastand') then mq.cmd('/stand on') end
        ImGui.SameLine()
        if ImGui.Button('Invite Master##dainvite') and trim(config.droidAssistMaster or '') ~= '' then
            mq.cmdf('/invite %s', config.droidAssistMaster)
        end
        ImGui.SameLine()
        if ImGui.Button('Disband##dadisband') then mq.cmd('/disband') end
    end
end

function showDroidBotActionQueue()
    state.uiPages = state.uiPages or {}
    state.uiPages.workspace = 'Console'
    state.uiPages.console_section = 'Action queue'
    restoreFullGui()
end

function droidBotDisplayMode()
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then return 'Returning', UI.warn end
    if state.deathHold then return 'Down', UI.bad end
    if state.feignHold or state.huntFeignRecovery then return 'Feigned', UI.warn end
    local active = healthWatchActiveModeName()
    if active == 'Hunt' then
        if state.huntPullsPaused then return 'Paused', UI.warn end
        if state.huntRestingForHP or state.huntRestingForMana or state.huntRestingForEndurance then return 'Resting', UI.warn end
    end
    if active == 'Manual' then return 'Idle', UI.muted end
    return active, healthWatchModeColor(active)
end

function drawMiniGui()
    local font = ImGui.GetFontSize()
    local gap = 5
    local healthHeight = font + 6
    local stripHeight = math.max(3, math.floor(font / 3))
    local vitalsHeight = healthHeight + 2 * (stripHeight + 1) + 4
    local target = mq.TLO.Target
    local targetId = tonumber(target.ID()) or 0
    local panelHeight = font + gap + vitalsHeight + font + gap + 4
    local lootLabel = config.huntUseNmsLoot and 'NMS Loot' or 'Loot'
    local buttonTextWidth = math.max(ImGui.CalcTextSize('Start'), ImGui.CalcTextSize('Stop'))
        + ImGui.CalcTextSize('Expand') + ImGui.CalcTextSize(lootLabel)
    local headerWidth = ImGui.CalcTextSize('Queue: 999') + ImGui.CalcTextSize('RESTING') + 38
    local width = math.max(170, headerWidth, ImGui.CalcTextSize(APP_TITLE) + 42, buttonTextWidth + 48)
    local height = font * 2 + panelHeight + gap + 22
    ImGui.SetNextWindowSize(width, height, ImGuiCond.Always)
    local vars, colors = applyHealthWatchTheme()
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 7, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.FramePadding, 5, 2)
    ImGui.PushStyleVar(ImGuiStyleVar.ItemSpacing, gap, gap)

    ImGui.PushStyleColor(ImGuiCol.Button, 0.13, 0.14, 0.17, 1.0)
    ImGui.PushStyleColor(ImGuiCol.ButtonHovered, 0.23, 0.25, 0.31, 1.0)
    ImGui.PushStyleColor(ImGuiCol.ButtonActive, 0.29, 0.32, 0.40, 1.0)

    local flags = ImGuiWindowFlags.NoResize + ImGuiWindowFlags.NoCollapse + ImGuiWindowFlags.NoScrollbar
    if config.uiLockWindow then flags = flags + ImGuiWindowFlags.NoMove end
    local miniOpen, show = ImGui.Begin(APP_TITLE .. '###DroidBotMini', state.miniOpen ~= false, flags)
    state.miniOpen = miniOpen
    if show then
        local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
        local mana = tonumber(mq.TLO.Me.PctMana())
        local endurance = tonumber(safeCall(function() return mq.TLO.Me.PctEndurance() end, nil))
        local modeName = healthWatchModeName()
        local returning = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
        local active = returning or healthWatchActiveModeName() ~= 'Manual'
        local displayMode, statusColor = droidBotDisplayMode()
        local status = displayMode == 'Returning' and 'RETURN' or displayMode:upper()

        local avail = ImGui.GetContentRegionAvail()
        local x, y = ImGui.GetCursorScreenPos()
        local draw = ImGui.GetWindowDrawList()
        local function color(c) return ImGui.GetColorU32(ImVec4(c[1], c[2], c[3], c[4])) end
        local textColor = ImGui.GetColorU32(ImVec4(0.98, 0.98, 0.98, 1))
        local mutedColor = color(UI.muted)
        local trackColor = ImGui.GetColorU32(ImVec4(0.09, 0.09, 0.11, 1))
        local bezelColor = ImGui.GetColorU32(ImVec4(0.24, 0.20, 0.16, 1))
        local targetFill = ImGui.GetColorU32(ImVec4(0.29, 0.15, 0.17, 1))
        local function fit(text, maxWidth)
            if ImGui.CalcTextSize(text) <= maxWidth then return text end
            while text ~= '' and ImGui.CalcTextSize(text .. '...') > maxWidth do
                text = text:sub(1, -2)
            end
            return text .. '...'
        end
        local function meter(top, width, height, pct, tint)
            draw:AddRectFilled(ImVec2(x + 2, top), ImVec2(x + 2 + width, top + height), trackColor)
            if not pct or pct <= 0 then return end
            local bright = color(tint)
            local dark = ImGui.GetColorU32(ImVec4(tint[1] * 0.38, tint[2] * 0.38, tint[3] * 0.38, 1))
            draw:AddRectFilledMultiColor(ImVec2(x + 2, top), ImVec2(x + 2 + width * math.min(pct, 100) / 100, top + height),
                bright, bright, dark, dark)
        end

        local statusWidth = ImGui.CalcTextSize(status)
        local waiting = actionQueueCount()
        local queueText = string.format('Queue: %d', waiting)
        local badgeX = x + avail - statusWidth - 12
        local queueWidth = math.max(1, math.min(badgeX - x - 4, ImGui.CalcTextSize(queueText) + 8))
        if ImGui.InvisibleButton('##mini_queue', queueWidth, font + 3) then showDroidBotActionQueue() end
        local hover = ImGui.IsItemHovered()
        if hover then ImGui.SetTooltip('Open the action queue') end
        ImGui.SetCursorScreenPos(x, y)
        draw:AddText(ImVec2(x, y), color(hover and UI.accent or (waiting > 0 and UI.warn or UI.muted)), fit(queueText, queueWidth))
        local badgeColor = ImGui.GetColorU32(ImVec4(statusColor[1] * 0.2, statusColor[2] * 0.2, statusColor[3] * 0.2, 1))
        draw:AddRectFilled(ImVec2(badgeX, y - 1), ImVec2(x + avail, y + font + 2), badgeColor, 4)
        draw:AddText(ImVec2(badgeX + 6, y), color(statusColor), status)
        local top = y + font + gap
        draw:AddRectFilled(ImVec2(x, top), ImVec2(x + avail, top + vitalsHeight), bezelColor, 3)
        local insetWidth = avail - 4
        local barTop = top + 2
        meter(barTop, insetWidth, healthHeight, hp, UI.vitalHp)
        local health = string.format('%d%%', math.floor(math.max(0, math.min(hp, 100)) + 0.5))
        draw:AddText(ImVec2(x + avail - ImGui.CalcTextSize(health) - 6, barTop + 3), textColor, health)
        meter(barTop + healthHeight + 1, insetWidth, stripHeight, endurance, UI.vitalEnd)
        meter(barTop + healthHeight + stripHeight + 2, insetWidth, stripHeight, mana, UI.vitalMana)
        top = top + vitalsHeight + gap

        draw:AddRectFilled(ImVec2(x, top), ImVec2(x + avail, top + font + 4), trackColor, 3)
        if targetId > 0 then
            local _, pct = huntNpcHealth(target)
            local name = target.CleanName() or target.Name() or 'Target'
            local value = pct and string.format('%d%%', math.floor(pct + 0.5)) or '-'
            local valueWidth = ImGui.CalcTextSize(value)
            if pct and pct > 0 then
                draw:AddRectFilled(ImVec2(x, top), ImVec2(x + avail * math.min(pct, 100) / 100, top + font + 4),
                    targetFill, 3)
            end
            draw:AddText(ImVec2(x + 5, top + 2), textColor, fit(name, avail - valueWidth - 16))
            draw:AddText(ImVec2(x + avail - valueWidth - 5, top + 2), textColor, value)
        else
            draw:AddText(ImVec2(x + 5, top + 2), mutedColor, 'No target')
        end
        ImGui.Dummy(ImVec2(avail, panelHeight))

        local startLabel = active and 'Stop' or 'Start'
        local extra = (avail - gap * 2 - buttonTextWidth - 24) / 3
        local startDisabled = not active and modeName == 'Manual'
        if startDisabled then ImGui.BeginDisabled() end
        if ImGui.Button(startLabel, math.max(ImGui.CalcTextSize('Start'), ImGui.CalcTextSize('Stop')) + 8 + extra, 0) then toggleCurrentMode() end
        if startDisabled then ImGui.EndDisabled() end
        ImGui.SameLine()
        if ImGui.Button('Expand', ImGui.CalcTextSize('Expand') + 8 + extra, 0) then restoreFullGui() end
        ImGui.SameLine()
        if ImGui.Button(lootLabel, ImGui.CalcTextSize(lootLabel) + 8 + extra, 0) then requestLootWindow() end
    end
    ImGui.End()
    ImGui.PopStyleColor(colors + 3)
    ImGui.PopStyleVar(vars + 3)
    if state.miniOpen == false then restoreFullGui() end
end

function drawDroidBotDashboard(name, mode, modeColor, vitals, target, detail)
    local width = ImGui.GetContentRegionAvail()
    if width < 170 then
        ImGui.Text(name)
        return
    end
    local font = ImGui.GetFontSize()
    local x, y = ImGui.GetCursorScreenPos()
    local draw = ImGui.GetWindowDrawList()
    local padding, gap = 10, 7
    local innerWidth = width - 2 * padding
    local stripWidth = math.min(innerWidth, 396)
    local meterWidth = (stripWidth - 2 * gap) / 3
    local meterY = y + padding + font + 7
    local targetY = meterY + font + 12
    local bottom = targetY + font + 12

    local function color(tint, factor, alpha)
        factor = factor or 1
        return ImGui.GetColorU32(ImVec4(tint[1] * factor, tint[2] * factor, tint[3] * factor, alpha or 1))
    end
    local function rect(left, top, right, base, tint, rounding)
        draw:AddRectFilled(ImVec2(left, top), ImVec2(right, base), tint, rounding or 0)
    end
    local function text(left, top, value, tint, maxWidth)
        if maxWidth and ImGui.CalcTextSize(value) > maxWidth then
            local suffix = '...'
            repeat value = value:sub(1, -2)
            until value == '' or ImGui.CalcTextSize(value .. suffix) <= maxWidth
            value = ImGui.CalcTextSize(suffix) <= maxWidth and value .. suffix or ''
        end
        draw:AddText(ImVec2(left, top), tint, value)
    end
    local function meter(left, top, size, height, pct, tint)
        rect(left, top, left + size, top + height, color(UI.barTrack), 2)
        if pct > 0 then
            rect(left, top, left + size * pct / 100, top + height, color(tint), 2)
        end
    end
    local ink = color({0.96, 0.96, 0.97})
    local muted = color(UI.muted)
    rect(x, y, x + width, bottom, color(UI.cardBg), 7)
    rect(x + padding, y + padding + 1, x + padding + 3, y + padding + font - 1, color(UI.accent), 2)
    local modeWidth = ImGui.CalcTextSize(mode) + 16
    local modeX = x + width - padding - modeWidth
    local nameX = x + padding + 9
    local nameWidth = ImGui.CalcTextSize(name)
    local metadataX = nameX + nameWidth + 14
    local metadataWidth = modeX - metadataX - 10
    text(nameX, y + padding, name, ink, modeX - nameX - 8)
    if metadataWidth >= 60 then text(metadataX, y + padding, detail, muted, metadataWidth) end
    rect(modeX, y + padding - 3, modeX + modeWidth, y + padding + font + 3, color(modeColor, 0.22), 4)
    text(modeX + 8, y + padding, mode, color(modeColor))

    for i, vital in ipairs(vitals) do
        local left = x + padding + (i - 1) * (meterWidth + gap)
        local pct = math.max(0, math.min(100, vital[2]))
        local value = string.format('%.0f%%', pct)
        local valueWidth = ImGui.CalcTextSize(value)
        text(left, meterY, vital[1], muted, meterWidth - valueWidth - 4)
        text(left + meterWidth - valueWidth, meterY, value, ink)
        meter(left, meterY + font + 3, meterWidth, 3, pct, vital[3])
    end

    rect(x + padding, targetY, x + width - padding, targetY + 1, color(UI.barTrack))
    local targetText = target and (target.name or 'Target') or 'No target'
    local pct = target and math.max(0, math.min(100, tonumber(target.displayHp or target.hp) or 0)) or 0
    local targetDetail = target and string.format('%.0f%%   |   %.0f units', pct, tonumber(target.distance) or 0) or ''
    local detailWidth = ImGui.CalcTextSize(targetDetail)
    text(x + padding, targetY + 4, targetText, target and ink or muted, innerWidth - detailWidth - 12)
    if target then
        text(x + width - padding - detailWidth, targetY + 4, targetDetail, muted)
    end
    if target then meter(x + padding, bottom - 4, innerWidth, 2, pct, UI.vitalHp) end
    ImGui.Dummy(ImVec2(width, bottom - y))
end

function drawTopSummary()
    local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
    local mana = tonumber(mq.TLO.Me.PctMana()) or 0
    local endurance = tonumber(safeCall(function() return mq.TLO.Me.PctEndurance() end, 0)) or 0
    local mode = healthWatchModeName()
    local active = healthWatchActiveModeName() ~= 'Manual'
    local returning = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    local m = metrics()
    local uptime = os.time() - (tonumber(m.startedAt) or os.time())
    local displayMode, displayColor = droidBotDisplayMode()
    drawDroidBotDashboard(mq.TLO.Me.CleanName() or mq.TLO.Me.Name() or 'You',
        displayMode, displayColor,
        {{'HP', hp, UI.vitalHp}, {'End', endurance, UI.vitalEnd}, {'Mana', mana, UI.vitalMana}},
        getCachedDashboardTarget(),
        string.format('%s uptime   |   %d pets   |   %d queued', formatDuration(uptime), #getCachedLivePets(), actionQueueCount()))

    local width = ImGui.GetContentRegionAvail()
    local mainWidth = math.max(105, math.floor(width * 0.24))
    local disableStart = not returning and not active and mode == 'Manual'
    drawHealthWatchModeCombo(100)
    ImGui.SameLine()
    if disableStart then ImGui.BeginDisabled() end
    local tone = returning and UI.warn or (active and UI.bad or UI.good)
    if drawDroidBotToneButton(returning and 'Cancel Return' or (active and 'Stop' or 'Start'), tone, mainWidth) then
        toggleCurrentMode()
    end
    if disableStart then ImGui.EndDisabled() end
    if width >= 430 then ImGui.SameLine() end
    if ImGui.Button('Save', 54, 0) then state.dirty = not saveConfig() end
    ImGui.SameLine()
    if ImGui.Button('Mini', 54, 0) then minimizeGui() end
    ImGui.SameLine()
    if ImGui.Button('Close', 54, 0) then stopScript() end
    if state.dirty then
        ImGui.SameLine()
        ImGui.TextColored(UI.warn[1], UI.warn[2], UI.warn[3], UI.warn[4], 'Unsaved')
    end
    wrappedTextColor(UI.muted, healthWatchModeStatus())
    ImGui.Separator()
end

function newDroidBotHealEntry(kind)
    local entry = {kind = kind, enabled = true, hpPct = config.myHpThreshold or 50, cooldownSec = 0, combatOnly = false}
    entry[kind] = ''
    if kind == 'item' then
        entry.hpPct = 95
        entry.cooldownSec = config.selfHealItemCooldownSec or 5
    elseif kind == 'ability' then
        entry.ability, entry.command, entry.cooldownSec = 'Mend', '', 10
    elseif kind == 'aa' then
        entry.command = ''
    end
    return entry
end

function drawSelfHealTab(spells, busy)
    config.selfHealFeaturesEnabled = track(ImGui.Checkbox('Enable self healing features##selfmaster', config.selfHealFeaturesEnabled), config.selfHealFeaturesEnabled)
    if not config.selfHealFeaturesEnabled then ImGui.BeginDisabled() end

    if collapsible('Self Alert Settings') then
        config.myHpThreshold = track(ImGui.SliderInt('My HP alert %##selfhpthreshold', config.myHpThreshold, 1, 100), config.myHpThreshold)
        config.alertCooldownSec = track(ImGui.SliderInt('Alert cooldown (sec)##selfalertcooldown', config.alertCooldownSec, 1, 60), config.alertCooldownSec)
        config.selfHealThroughEnemyTarget = track(ImGui.Checkbox('Heal through an NPC targeting me', config.selfHealThroughEnemyTarget), config.selfHealThroughEnemyTarget)
        config.beepOnMe = track(ImGui.Checkbox('Beep on my low HP##selfbeep', config.beepOnMe), config.beepOnMe)
        config.flashOnAlert = track(ImGui.Checkbox('Flash window on alert##selfflash', config.flashOnAlert), config.flashOnAlert)
    end

    if collapsible('Heal actions', true) then
        refreshClickyItems(false)
        refreshDamageAbilityLists(false)
        ImGui.SetNextItemWidth(125)
        if ImGui.BeginCombo('##heal_add', 'Add action') then
            for _, option in ipairs({{'spell', 'Spell'}, {'item', 'Item'}, {'aa', 'AA'}, {'ability', 'Ability'}}) do
                if ImGui.Selectable(option[2], false) then
                    table.insert(config.selfHealActions, newDroidBotHealEntry(option[1]))
                    markConfigDirty()
                end
            end
            ImGui.EndCombo()
        end
        if ImGui.GetContentRegionAvail() >= 315 then ImGui.SameLine() end
        if ImGui.Button('Rescan##heal_rescan') then
            refreshClickyItems(true)
            refreshDamageAbilityLists(true)
        end
        ImGui.SameLine()
        local readyHealAction = nextSelfHealAction(true)
        local healNowDisabled = busy or not readyHealAction
        if healNowDisabled then ImGui.BeginDisabled() end
        if ImGui.Button('Use ready heal##selfhealactionsusenow') and not healNowDisabled then
            local kind = normalizeSelfHealKind(readyHealAction.kind)
            queueAction({
                type = 'selfhealaction',
                entry = readyHealAction,
                kind = kind,
                name = selfHealActionName(readyHealAction),
                command = selfHealActionCommand(readyHealAction),
                cooldownSec = readyHealAction.cooldownSec,
                force = true,
            })
        end
        if healNowDisabled then ImGui.EndDisabled() end
        if readyHealAction then
            wrappedTextColor(UI.muted, 'Ready to use: ' .. selfHealActionName(readyHealAction))
        elseif #config.selfHealActions == 0 then
            ImGui.TextDisabled('No heal actions added')
        else
            ImGui.TextDisabled('No ready heal')
        end
        ImGui.Separator()

        local clickies = state.clickyItems or {}
        local removeIndex, moveHealFrom, moveHealTo, duplicateHealIndex
        for i, entry in ipairs(config.selfHealActions or {}) do
            if type(entry) ~= 'table' then
                entry = { kind = 'spell', spell = tostring(entry or ''), enabled = true, hpPct = config.myHpThreshold or 50, cooldownSec = 0, combatOnly = false }
                config.selfHealActions[i] = entry
            end

            entry.kind = normalizeSelfHealKind(entry.kind)
            entry.hpPct = tonumber(entry.hpPct or config.myHpThreshold or 50) or 50
            entry.cooldownSec = tonumber(entry.cooldownSec or 0) or 0
            if entry.hpPct < 1 then entry.hpPct = 1 end
            if entry.hpPct > 100 then entry.hpPct = 100 end
            if entry.cooldownSec < 0 then entry.cooldownSec = 0 end
            if entry.cooldownSec > 900 then entry.cooldownSec = 900 end

            local kind = entry.kind
            local name = selfHealActionName(entry)
            local command = selfHealActionCommand(entry)
            local kindText = kind == 'item' and 'ITEM' or (kind == 'aa' and 'AA' or (kind == 'ability' and 'ABILITY' or 'SPELL'))
            local rowWidth = ImGui.GetContentRegionAvail()
            local summaryName = hasSpell(name) and name or '(not set)'
            local summaryLimit = math.max(7, math.floor((rowWidth - (rowWidth >= 405 and 254 or 158)) / 7))
            if #summaryName > summaryLimit then summaryName = summaryName:sub(1, summaryLimit - 3) .. '...' end
            local headerLabel
            if rowWidth >= 405 then
                headerLabel = string.format('%02d  %s  %s  HP <= %d%%  CD %ds###selfhealentry_%d',
                    i, kindText, summaryName, entry.hpPct, entry.cooldownSec, i)
            else
                headerLabel = string.format('%02d  %s  %s###selfhealentry_%d', i, kindText, summaryName, i)
            end

            ImGui.PushID('selfhealaction_' .. i)
            entry.enabled = track(ImGui.Checkbox('##enabled', entry.enabled ~= false), entry.enabled ~= false)
            ImGui.SameLine()
            local openEntry = ImGui.TreeNodeEx(headerLabel, ImGuiTreeNodeFlags.FramePadding)

            local buttonX = math.max(ImGui.GetCursorPosX() + 8, ImGui.GetWindowWidth() - 122)
            ImGui.SameLine(buttonX)
            local useDisabled = busy or not selfHealActionUsable(entry, true)
            if useDisabled then ImGui.BeginDisabled() end
            local actionLabel = kind == 'item' and 'Click' or (kind == 'spell' and 'Cast' or 'Use')
            if ImGui.Button(actionLabel, 55, 0) then
                queueAction({
                    type = 'selfhealaction',
                    entry = entry,
                    kind = kind,
                    name = name,
                    command = command,
                    cooldownSec = entry.cooldownSec,
                    force = true,
                })
            end
            if useDisabled then ImGui.EndDisabled() end
            ImGui.SameLine()
            if ImGui.Button('X', 28, 0) then
                removeIndex = i
            end

            if openEntry then
                ImGui.Indent(16)
                local swapTarget, dupTarget = drawExpandedRowOrderControls(config.selfHealActions, i, true)
                if swapTarget then moveHealFrom, moveHealTo = i, swapTarget end
                if dupTarget then duplicateHealIndex = dupTarget end
                local oldName = name
                local fieldLabel = kind == 'item' and 'Item' or (kind == 'aa' and 'AA' or (kind == 'ability' and 'Ability' or 'Spell'))

                drawDroidBotField(fieldLabel)
                if kind == 'item' then
                    local preview = hasSpell(name) and name or '(pick item)'
                    if ImGui.BeginCombo('##selfhealitemcombo', preview) then
                        if ImGui.Selectable('(none)', not hasSpell(name)) then name = '' end
                        for _, ci in ipairs(clickies) do
                            local selected = (name == ci.name)
                            local label = string.format('%s  [%s]##shaci_%s', ci.name, ci.source, ci.name)
                            if ImGui.Selectable(label, selected) then name = ci.name end
                            if selected then ImGui.SetItemDefaultFocus() end
                        end
                        ImGui.EndCombo()
                    end
                elseif kind == 'aa' then
                    name = damageAbilityCombo('##selfhealaa', name, state.damageAAs, '(pick AA)')
                elseif kind == 'ability' then
                    name = damageAbilityCombo('##selfhealability', name, state.damageCombatAbilities, '(pick ability)')
                else
                    name = spellCombo('##selfhealspell', name, spells)
                end

                if kind == 'aa' or kind == 'ability' then
                    drawDroidBotField('Name / ID')
                    local typed = track(ImGui.InputText('##selfhealabilityname', name or '', 128), name or '')
                    if typed ~= (name or '') then name = typed end

                    drawDroidBotField('Command')
                    entry.command = track(ImGui.InputText('##selfhealabilitycmd', command or '', 128), command or '')
                    wrappedTextColored(0.60, 0.60, 0.60, 1.0,
                        'Optional. AAs default to /alt activate <id>; abilities default to /doability "Name".')
                end

                if name ~= oldName then
                    if kind == 'item' then entry.item = name
                    elseif kind == 'aa' then entry.aa = name
                    elseif kind == 'ability' then entry.ability = name
                    else
                        entry.spell = name
                        config.selfHealSpell = name
                    end
                    state.dirty = true
                    state.lastDirtyTime = mq.gettime()
                end

                drawDroidBotField('Use at HP <= %')
                entry.hpPct = track(ImGui.SliderInt('##selfhealhp', entry.hpPct, 1, 100), entry.hpPct)

                drawDroidBotField('Per-entry cooldown sec')
                entry.cooldownSec = track(ImGui.SliderInt('##selfhealcooldown', entry.cooldownSec, 0, 900), entry.cooldownSec)

                entry.combatOnly = track(ImGui.Checkbox('Combat only##selfhealcombatonly', entry.combatOnly == true), entry.combatOnly == true)

                ImGui.Unindent(16)
                ImGui.TreePop()
            end

            ImGui.Separator()
            ImGui.PopID()
        end

        if moveHealFrom and moveHealTo then
            swapListRows(config.selfHealActions, moveHealFrom, moveHealTo)
        elseif duplicateHealIndex then
            local copy = cloneTableRow(config.selfHealActions[duplicateHealIndex])
            copy.lastUsedAt = nil
            table.insert(config.selfHealActions, duplicateHealIndex + 1, copy)
            markConfigDirty()
        elseif removeIndex then
            local removed = config.selfHealActions[removeIndex]
            if type(removed) == 'table'
                and normalizeSelfHealKind(removed.kind) == 'spell'
                and trim(removed.spell or '') == trim(config.selfHealSpell or '') then
                config.selfHealSpell = ''
            end
            table.remove(config.selfHealActions, removeIndex)
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
    end

    if collapsible('Resource Click Items', false) then
        config.autoSelfHealItems = track(ImGui.Checkbox('Auto-click heal/resource items##selfhealitemsauto', config.autoSelfHealItems), config.autoSelfHealItems)
        config.selfHealItemCooldownSec = track(ImGui.SliderInt('Item cooldown guard (sec)##selfhealitemcooldown', config.selfHealItemCooldownSec, 1, 120), config.selfHealItemCooldownSec)
        wrappedTextColored(0.60, 0.60, 0.60, 1.0, 'Legacy resource-click list. New item heals can also be added to Heal Actions above.')

        if ImGui.Button('Add Item##selfhealitemadd') then
            table.insert(config.selfHealItems, { item = '', enabled = true, hpPct = 95, combatOnly = false })
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
        ImGui.SameLine()
        if ImGui.Button('Rescan Items##selfhealitemscan') then
            refreshClickyItems(true)
        end

        local removeIndex = nil
        local clickies = state.clickyItems or {}
        for i, entry in ipairs(config.selfHealItems or {}) do
            if type(entry) ~= 'table' then
                entry = { item = tostring(entry or ''), enabled = true, hpPct = 95, combatOnly = false }
                config.selfHealItems[i] = entry
            end

            ImGui.PushID('selfhealitem_' .. i)
            entry.enabled = track(ImGui.Checkbox('##enabled', entry.enabled ~= false), entry.enabled ~= false)
            ImGui.SameLine()
            entry.combatOnly = track(ImGui.Checkbox('Combat only##combat', entry.combatOnly == true), entry.combatOnly == true)
            ImGui.SameLine()
            local clickDisabled = busy or not hasSpell(entry.item or '')
            if clickDisabled then ImGui.BeginDisabled() end
            if ImGui.Button('Click Now##click', 75, 0) then
                queueAction({ type = 'selfhealitem', name = entry.item or '', force = true })
            end
            if clickDisabled then ImGui.EndDisabled() end
            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then removeIndex = i end

            local oldItem = entry.item or ''
            ImGui.Text('Item')
            ImGui.SetNextItemWidth(-1)
            local preview = hasSpell(oldItem) and oldItem or '(pick item)'
            if ImGui.BeginCombo('##combo', preview) then
                if ImGui.Selectable('(none)', not hasSpell(oldItem)) then entry.item = '' end
                for _, ci in ipairs(clickies) do
                    local selected = (oldItem == ci.name)
                    local label = string.format('%s  [%s]##shi_%s', ci.name, ci.source, ci.name)
                    if ImGui.Selectable(label, selected) then entry.item = ci.name end
                    if selected then ImGui.SetItemDefaultFocus() end
                end
                ImGui.EndCombo()
            end
            if (entry.item or '') ~= oldItem then
                state.dirty = true
                state.lastDirtyTime = mq.gettime()
            end

            local typed, changed = settingsInputText('Manual item name', 'manual', entry.item or '', 128)
            if changed then
                entry.item = typed
                state.dirty = true
                state.lastDirtyTime = mq.gettime()
            end
            entry.hpPct = track(ImGui.SliderInt('Click at HP <= ##hppct', tonumber(entry.hpPct or 95) or 95, 1, 100), entry.hpPct)
            ImGui.Spacing()
            ImGui.PopID()
        end

        if removeIndex then
            table.remove(config.selfHealItems, removeIndex)
            state.dirty = true
            state.lastDirtyTime = mq.gettime()
        end
    end

    if not config.selfHealFeaturesEnabled then ImGui.EndDisabled() end
    ImGui.Spacing()
end

function petSlotHeading(index, name, pet)
    if not hasSpell(name) then return string.format('Pet %d   /   Unconfigured###pet_slot_%d', index, index) end
    if not pet then return string.format('%s   /   Out of zone###pet_slot_%d', name, index) end
    local hp = math.max(0, math.min(100, tonumber(pet.hp) or 0))
    local distance = tonumber(pet.distance)
    local status = distance and string.format('%.0f%% HP  /  %.0f units', hp, distance) or string.format('%.0f%% HP', hp)
    return string.format('%s   /   %s###pet_slot_%d', name, status, index)
end

function drawPetHealingTab(spells, busy)
    config.petFeaturesEnabled = track(ImGui.Checkbox('Enable pet features##petmaster', config.petFeaturesEnabled),
        config.petFeaturesEnabled)
    if not config.petFeaturesEnabled then ImGui.BeginDisabled() end

    if collapsible('Healing', true) then
        drawDroidBotField('Heal spell')
        config.petHealSpell = track(spellCombo('##petheal', config.petHealSpell, spells), config.petHealSpell)
        config.petHpThreshold = track(settingsSliderInt('Heal at HP %', 'pethpthreshold', config.petHpThreshold, 1, 100),
            config.petHpThreshold)
        local petDisabled = not config.petFeaturesEnabled or not hasSpell(config.petHealSpell) or busy
        if petDisabled then ImGui.BeginDisabled() end
        if ImGui.Button('Heal Pets') and not petDisabled then queueAction({type = 'pet', force = true}) end
        if petDisabled then ImGui.EndDisabled() end
    end

    for i, name in ipairs(config.petNames) do
        ImGui.PushID('petrow_' .. i)
        local pet = hasSpell(name) and getPetInfo(name, i)
        if collapsible(petSlotHeading(i, name, pet), i == 1 or hasSpell(name)) then
            if pet then hpBar(pet.hp or 0, config.petHpThreshold) end
            config.petNames[i] = track(settingsInputText('Pet name', 'name', name, 64), name)
            drawDroidBotField('Summon spell')
            config.petSummonSpells[i] = track(spellCombo('##summon', config.petSummonSpells[i], spells),
                config.petSummonSpells[i])
            local summonDisabled = not config.petFeaturesEnabled or not hasSpell(config.petSummonSpells[i]) or busy
            if summonDisabled then ImGui.BeginDisabled() end
            if ImGui.Button('Summon') and not summonDisabled then
                queueAction({type = 'summon', name = config.petNames[i], spell = config.petSummonSpells[i]})
            end
            if summonDisabled then ImGui.EndDisabled() end
            ImGui.Spacing()
        end
        ImGui.PopID()
    end

    if collapsible('Timing and alerts') then
        config.summonCooldownSec = track(settingsSliderInt('Summon cooldown (sec)', 'petsummoncooldown',
            config.summonCooldownSec, 5, 120), config.summonCooldownSec)
        config.beepOnPet = track(ImGui.Checkbox('Beep on pet low HP##petbeep', config.beepOnPet), config.beepOnPet)
    end
    if not config.petFeaturesEnabled then ImGui.EndDisabled() end
end

function drawDroidBotBuffAdd(entries, id, allowAA)
    ImGui.SetNextItemWidth(120)
    if not ImGui.BeginCombo('##' .. id, 'Add buff') then return end
    for _, option in ipairs({{'spell', 'Spell'}, {'item', 'Item'}, {'aa', 'AA'}}) do
        local kind, label = option[1], option[2]
        if (kind ~= 'aa' or allowAA) and ImGui.Selectable(label, false) then
            local entry = {kind = kind, enabled = true}
            entry[kind] = ''
            table.insert(entries, entry)
            markConfigDirty()
        end
    end
    ImGui.EndCombo()
end

function drawPetBuffsTab(spells, busy)
    if not config.petFeaturesEnabled then
        wrappedTextColored(0.85, 0.65, 0.25, 1.0,
            'Pet features are disabled on Heal / Pets; buff scans and pet casts are paused.')
        ImGui.BeginDisabled()
    end
    refreshClickyItems(false)
    refreshDamageAbilityLists(false)

    config.autoPetBuff = track(ImGui.Checkbox('Auto-activate missing pet buffs##petbuffs', config.autoPetBuff),
        config.autoPetBuff)

    if collapsible('Pet Buff Timing') then
        config.petBuffCooldownSec = track(settingsSliderInt('Buff cooldown (sec)', 'petbuffcooldown', config.petBuffCooldownSec, 5, 300), config.petBuffCooldownSec)
        config.petBuffScanIntervalMs = track(settingsSliderInt('Scan interval (ms)', 'petbuffscan', config.petBuffScanIntervalMs, 1000, 30000), config.petBuffScanIntervalMs)
    end

    drawDroidBotBuffAdd(config.petBuffs, 'pet_buff_add', true)
    if ImGui.GetContentRegionAvail() >= 300 then ImGui.SameLine() end
    if ImGui.Button('Rescan') then
        refreshClickyItems(true)
        refreshDamageAbilityLists(true)
    end
    ImGui.SameLine()
    local buffNowDisabled = (#config.petBuffs == 0) or busy
    if buffNowDisabled then ImGui.BeginDisabled() end
    if ImGui.Button('Buff Now') and not buffNowDisabled then
        for _, buff in ipairs(config.petBuffs) do
            if type(buff) == 'table' and buff.enabled ~= false then
                local name = petBuffName(buff)
                if hasSpell(name) then
                    queueAction({ type = 'petbuff', name = name, kind = petBuffKind(buff) })
                end
            end
        end
    end
    if buffNowDisabled then ImGui.EndDisabled() end

    if collapsible('Configured buffs', true) then
        if #config.petBuffs == 0 then
            ImGui.TextDisabled('No buffs added')
        end

        local removeBuffIndex, movePetBuffFrom, movePetBuffTo
        local clickies = state.clickyItems or {}

        for i, buff in ipairs(config.petBuffs) do
            if type(buff) ~= 'table' then
                buff = { kind = 'spell', spell = tostring(buff or ''), enabled = true }
                config.petBuffs[i] = buff
            end
            buff.kind = petBuffKind(buff)
            local kind = buff.kind
            local name = petBuffName(buff)

            ImGui.PushID('petbuff_' .. i)
            buff.enabled = track(ImGui.Checkbox('##enabled', buff.enabled ~= false), buff.enabled ~= false)
            ImGui.SameLine()

            local kindText = kind == 'item' and 'ITEM' or (kind == 'aa' and 'AA' or 'SPELL')
            local summaryName = hasSpell(name) and name or '(not set)'
            local summaryLimit = math.min(42, math.max(12, math.floor((ImGui.GetContentRegionAvail() - 230) / 7)))
            if #summaryName > summaryLimit then summaryName = summaryName:sub(1, math.max(9, summaryLimit - 3)) .. '...' end
            local headerLabel = string.format('%02d  %s  %s###petbuffentry_%d', i, kindText, summaryName, i)

            local openEntry = ImGui.TreeNodeEx(headerLabel, ImGuiTreeNodeFlags.FramePadding)

            local buttonX = math.max(ImGui.GetCursorPosX() + 8, ImGui.GetWindowWidth() - 122)
            ImGui.SameLine(buttonX)
            local castDisabled = not hasSpell(name) or busy
            if castDisabled then ImGui.BeginDisabled() end
            local buttonLabel = (kind == 'item') and 'Click' or ((kind == 'aa') and 'Use' or 'Cast')
            if ImGui.Button(buttonLabel, 55, 0) then
                queueAction({ type = 'petbuff', name = name, kind = kind })
            end
            if castDisabled then ImGui.EndDisabled() end

            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then
                removeBuffIndex = i
            end

            if openEntry then
                ImGui.Indent(16)
                local swapTarget = drawExpandedRowOrderControls(config.petBuffs, i, false)
                if swapTarget then movePetBuffFrom, movePetBuffTo = i, swapTarget end

                local oldName = name
                local fieldLabel = kind == 'item' and 'Item' or (kind == 'aa' and 'AA' or 'Spell')
                drawDroidBotField(fieldLabel)
                if kind == 'spell' then
                    name = spellCombo('##spell', name, spells)
                elseif kind == 'item' then
                    local preview = hasSpell(name) and name or '(pick item)'
                    if ImGui.BeginCombo('##petbuffitem', preview) then
                        if ImGui.Selectable('(none)', not hasSpell(name)) then name = '' end
                        for _, ci in ipairs(clickies) do
                            local selected = (name == ci.name)
                            if ImGui.Selectable(string.format('%s  [%s]##pbi_%s', ci.name, ci.source, ci.name), selected) then
                                name = ci.name
                            end
                            if selected then ImGui.SetItemDefaultFocus() end
                        end
                        ImGui.EndCombo()
                    end
                else
                    name = damageAbilityCombo('##petbuffaa', name, state.damageAAs, '(pick AA)')
                end

                if name ~= oldName then
                    if kind == 'spell' then buff.spell = name
                    elseif kind == 'item' then buff.item = name
                    else buff.aa = name end
                    state.dirty         = true
                    state.lastDirtyTime = mq.gettime()
                end

                if hasSpell(name) then
                    local status = state.petBuffStatus[petBuffStatusKey(name, kind)]
                    if status and (status.liveCount or 0) > 0 then
                        local missing = status.missing or {}
                        if #missing == 0 then
                            wrappedTextColored(0.4, 0.8, 0.4, 1.0,
                                'last scan: all visible pets have effect' .. (status.effectName and (' (' .. status.effectName .. ')') or ''))
                        else
                            wrappedTextColored(0.85, 0.75, 0.15, 1.0,
                                'last scan missing: ' .. table.concat(missing, ', ') .. (status.effectName and (' (' .. status.effectName .. ')') or ''))
                        end
                    else
                        ImGui.TextColored(0.6, 0.6, 0.6, 1.0, 'no recent pet-buff scan data')
                    end
                else
                    ImGui.TextColored(0.6, 0.6, 0.6, 1.0, 'Select a pet buff to activate.')
                end

                ImGui.Unindent(16)
                ImGui.TreePop()
            end

            ImGui.Separator()
            ImGui.PopID()
        end

        if movePetBuffFrom and movePetBuffTo then
            swapListRows(config.petBuffs, movePetBuffFrom, movePetBuffTo)
        elseif removeBuffIndex then
            table.remove(config.petBuffs, removeBuffIndex)
            state.dirty         = true
            state.lastDirtyTime = mq.gettime()
        end
    end -- Configured Buffs collapsible

    if not config.petFeaturesEnabled then ImGui.EndDisabled() end
end


function drawPlayerBuffsTab(spells, busy)
    refreshClickyItems(false)
    refreshDamageAbilityLists(false)

    config.autoPlayerBuff = track(
        ImGui.Checkbox('Auto-buff when missing##playerbuffs', config.autoPlayerBuff),
        config.autoPlayerBuff)
    config.playerBuffOnlyWhenStanding = track(
        ImGui.Checkbox('Only auto-buff while standing still##playerbuffstand', config.playerBuffOnlyWhenStanding),
        config.playerBuffOnlyWhenStanding)

    drawDroidBotBuffAdd(config.playerBuffs, 'player_buff_add', true)
    if ImGui.GetContentRegionAvail() >= 300 then ImGui.SameLine() end
    if ImGui.Button('Rescan') then
        refreshClickyItems(true)
        refreshDamageAbilityLists(true)
    end
    ImGui.SameLine()
    local buffNowDisabled = (#config.playerBuffs == 0) or busy
    if buffNowDisabled then ImGui.BeginDisabled() end
    if ImGui.Button('Buff All Now') and not buffNowDisabled then
        for _, entry in ipairs(config.playerBuffs) do
            if type(entry) == 'table' and entry.enabled ~= false then
                local nm = playerBuffName(entry)
                if hasSpell(nm) then
                    queueAction({ type = 'playerbuff', name = nm, kind = playerBuffKind(entry), force = true })
                end
            end
        end
    end
    if buffNowDisabled then ImGui.EndDisabled() end

    -- ----- Configured buffs (items + spells + AAs) --------------------------
    if collapsible('Configured buffs', true) then
        if #config.playerBuffs == 0 then
            ImGui.TextDisabled('No buffs added')
        end

        local removeIndex, movePlayerBuffFrom, movePlayerBuffTo
        local clickies    = state.clickyItems or {}

        for i, entry in ipairs(config.playerBuffs) do
            if type(entry) ~= 'table' then
                entry = { kind = 'item', item = tostring(entry or ''), enabled = true }
                config.playerBuffs[i] = entry
            end
            entry.kind = playerBuffKind(entry)
            local kind = entry.kind
            local name = playerBuffName(entry)

            ImGui.PushID('playerbuff_' .. i)
            entry.enabled = track(ImGui.Checkbox('##enabled', entry.enabled ~= false), entry.enabled ~= false)
            ImGui.SameLine()

            local kindText = kind == 'spell' and 'SPELL' or (kind == 'aa' and 'AA' or 'ITEM')
            local summaryName = hasSpell(name) and name or '(not set)'
            local summaryLimit = math.min(42, math.max(12, math.floor((ImGui.GetContentRegionAvail() - 230) / 7)))
            if #summaryName > summaryLimit then summaryName = summaryName:sub(1, math.max(9, summaryLimit - 3)) .. '...' end
            local headerLabel = string.format('%02d  %s  %s###playerbuffentry_%d', i, kindText, summaryName, i)

            local openEntry = ImGui.TreeNodeEx(headerLabel, ImGuiTreeNodeFlags.FramePadding)

            local buttonX = math.max(ImGui.GetCursorPosX() + 8, ImGui.GetWindowWidth() - 122)
            ImGui.SameLine(buttonX)
            local castDisabled = not hasSpell(name) or busy
            if castDisabled then ImGui.BeginDisabled() end
            local actionLabel = kind == 'spell' and 'Cast' or (kind == 'aa' and 'Use' or 'Click')
            if ImGui.Button(actionLabel, 55, 0) then
                queueAction({ type = 'playerbuff', name = name, kind = kind, force = true })
            end
            if castDisabled then ImGui.EndDisabled() end

            ImGui.SameLine()
            if ImGui.Button('X', 25, 0) then
                removeIndex = i
            end

            if openEntry then
                ImGui.Indent(16)
                local swapTarget = drawExpandedRowOrderControls(config.playerBuffs, i, false)
                if swapTarget then movePlayerBuffFrom, movePlayerBuffTo = i, swapTarget end

                local oldName = name
                drawDroidBotField(kind == 'spell' and 'Spell' or (kind == 'aa' and 'AA' or 'Item'))
                if kind == 'spell' then
                    name = spellCombo('##spell', name, spells)
                elseif kind == 'aa' then
                    name = damageAbilityCombo('##playerbuffaa', name, state.damageAAs, '(pick AA)')
                else
                    local preview = hasSpell(name) and name or '(pick item)'
                    if ImGui.BeginCombo('##itemcombo', preview) then
                        if ImGui.Selectable('(none)', not hasSpell(name)) then
                            name = ''
                        end
                        for _, ci in ipairs(clickies) do
                            local selected = (name == ci.name)
                            local label = string.format('%s  [%s]##cbi_%s', ci.name, ci.source, ci.name)
                            if ImGui.Selectable(label, selected) then
                                name = ci.name
                            end
                            if selected then ImGui.SetItemDefaultFocus() end
                        end
                        ImGui.EndCombo()
                    end
                end

                if kind == 'aa' then
                    drawDroidBotField('Name / ID')
                    local typed = track(ImGui.InputText('##playerbuffaaname', name or '', 128), name or '')
                    if typed ~= (name or '') then name = typed end
                end

                -- Persist whichever field this kind uses.
                if name ~= oldName then
                    if kind == 'spell' then entry.spell = name
                    elseif kind == 'aa' then entry.aa = name
                    else entry.item = name end
                    state.dirty         = true
                    state.lastDirtyTime = mq.gettime()
                end

                if hasSpell(name) then
                    local status = state.playerBuffStatus[playerBuffStatusKey(name, kind)] or state.playerBuffStatus[name]
                    if status then
                        if not status.present then
                            local missingMsg = kind == 'spell' and 'last scan: spell not memorized'
                                or (kind == 'aa' and 'last scan: AA unavailable' or 'last scan: item not found on character')
                            wrappedTextColored(0.85, 0.55, 0.25, 1.0, missingMsg)
                        elseif status.hasEffect then
                            wrappedTextColored(0.4, 0.8, 0.4, 1.0,
                                'last scan: effect active' .. (status.clickySpell and (' (' .. status.clickySpell .. ')') or ''))
                        else
                            wrappedTextColored(0.85, 0.75, 0.15, 1.0,
                                'last scan: effect missing' .. (status.clickySpell and (' (' .. status.clickySpell .. ')') or ''))
                        end
                    else
                        ImGui.TextColored(0.6, 0.6, 0.6, 1.0, 'no recent scan data')
                    end
                else
                    ImGui.TextColored(0.6, 0.6, 0.6, 1.0, 'Select a player buff to activate.')
                end

                ImGui.Unindent(16)
                ImGui.TreePop()
            end

            ImGui.Separator()
            ImGui.PopID()
        end

        if movePlayerBuffFrom and movePlayerBuffTo then
            swapListRows(config.playerBuffs, movePlayerBuffFrom, movePlayerBuffTo)
        elseif removeIndex then
            table.remove(config.playerBuffs, removeIndex)
            state.dirty         = true
            state.lastDirtyTime = mq.gettime()
        end
    end -- Configured Buffs

    -- ----- Auto-detected clickies ------------------------------------------
    if collapsible('Detected Clicky Items') then
        local clickies = state.clickyItems or {}
        if #clickies == 0 then
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                'No click-effect items detected on the last scan. Use Rescan after equipping or looting clickies.')
        else
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                string.format('%d click-effect item(s) found. "Add" puts one into your buff list above.', #clickies))
            for _, ci in ipairs(clickies) do
                ImGui.PushID('clicky_' .. ci.name)
                local already = playerBuffListed(ci.name, 'item')
                if already then ImGui.BeginDisabled() end
                if ImGui.Button(already and 'Added' or 'Add', 70, 0) then
                    table.insert(config.playerBuffs, { kind = 'item', item = ci.name, enabled = true })
                    state.dirty         = true
                    state.lastDirtyTime = mq.gettime()
                end
                if already then ImGui.EndDisabled() end

                ImGui.SameLine()
                local castDisabled = busy
                if castDisabled then ImGui.BeginDisabled() end
                if ImGui.Button('Click##now', 55, 0) then
                    queueAction({ type = 'playerbuff', name = ci.name, kind = 'item', force = true })
                end
                if castDisabled then ImGui.EndDisabled() end

                ImGui.SameLine()
                local ciDetail = string.format('%s  [%s]', ci.name, ci.source)
                if hasSpell(ci.clickySpell) then
                    ciDetail = ciDetail .. ' -> ' .. ci.clickySpell
                end
                wrappedTextColored(0.55, 0.65, 0.85, 1.0, ciDetail)
                ImGui.PopID()
            end
        end
    end -- Detected Clicky Items

    -- ----- Memorized spells -------------------------------------------------
    if collapsible('Memorized Spells') then
        if #spells == 0 then
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                'No spells are memorized right now. Mem some buff spells and they will appear here.')
        else
            wrappedTextColored(0.6, 0.6, 0.6, 1.0,
                string.format('%d memorized spell(s). "Add" puts one into your buff list above as a self-cast.', #spells))
            for _, sp in ipairs(spells) do
                ImGui.PushID('memspell_' .. sp.slot)
                local already = playerBuffListed(sp.name, 'spell')
                if already then ImGui.BeginDisabled() end
                if ImGui.Button(already and 'Added' or 'Add', 70, 0) then
                    table.insert(config.playerBuffs, { kind = 'spell', spell = sp.name, enabled = true })
                    state.dirty         = true
                    state.lastDirtyTime = mq.gettime()
                end
                if already then ImGui.EndDisabled() end

                ImGui.SameLine()
                local castDisabled = busy
                if castDisabled then ImGui.BeginDisabled() end
                if ImGui.Button('Cast##now', 55, 0) then
                    queueAction({ type = 'playerbuff', name = sp.name, kind = 'spell', force = true })
                end
                if castDisabled then ImGui.EndDisabled() end

                ImGui.SameLine()
                wrappedTextColored(0.55, 0.75, 0.95, 1.0, string.format('[%d] %s', sp.slot, sp.name))
                ImGui.PopID()
            end
        end
    end -- Memorized Spells

    if collapsible('Player Buff Timing') then
        config.playerBuffCooldownSec = track(
            ImGui.SliderInt('Re-buff cooldown (sec)', config.playerBuffCooldownSec, 5, 600),
            config.playerBuffCooldownSec)
        config.playerBuffScanIntervalMs = track(
            ImGui.SliderInt('Scan rate (ms)', config.playerBuffScanIntervalMs, 1000, 30000),
            config.playerBuffScanIntervalMs)
        wrappedTextColored(0.6, 0.6, 0.6, 1.0,
            'Scanning bags every few seconds is heavier than HP checks; raise the scan rate if you notice stutter.')
    end
end


function drawMetricRow(label, value)
    wrappedText(string.format('%s: %s', tostring(label or ''), tostring(value or '')))
end

-- Helper: per-hour and per-minute rates from a counter and uptime seconds.
function perHour(count, uptimeSec)
    count = tonumber(count or 0) or 0
    uptimeSec = math.max(1, tonumber(uptimeSec or 0) or 0)
    return count * 3600 / uptimeSec
end

function perMinute(count, uptimeSec)
    count = tonumber(count or 0) or 0
    uptimeSec = math.max(1, tonumber(uptimeSec or 0) or 0)
    return count * 60 / uptimeSec
end

function formatPct(value)
    value = tonumber(value or 0) or 0
    return string.format('%.2f%%', value)
end

function formatExpGain(value)
    value = tonumber(value or 0) or 0
    if value >= 100 then
        return string.format('%.2f lvls', value / 100)
    end
    return formatPct(value)
end

function formatAAGain(aaPctGained)
    aaPctGained = tonumber(aaPctGained or 0) or 0
    return string.format('%.2f AA', aaPctGained / 100)
end

function safeDivide(n, d)
    n = tonumber(n or 0) or 0
    d = tonumber(d or 0) or 0
    if d <= 0 then return nil end
    return n / d
end

function drawProgressTrend(label, history, seconds, tint)
    ImGui.Text(label)
    local width = ImGui.GetContentRegionAvail()
    local height = 40
    local x, y = ImGui.GetCursorScreenPos()
    local draw = ImGui.GetWindowDrawList()
    local background = ImGui.GetColorU32(ImVec4(UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1))
    draw:AddRectFilled(ImVec2(x, y), ImVec2(x + width, y + height), background, 5)
    history = history or {}
    local latest = history[#history]
    local cutoff = latest and latest.t - seconds
    local first
    for i = #history, 1, -1 do
        first = i
        if history[i].t <= cutoff then break end
    end
    if first and first < #history and width > 22 then
        local startTime = history[first].t
        local timeSpan = math.max(1, latest.t - startTime)
        local low, high = history[first].total, history[first].total
        for i = first + 1, #history do
            low = math.min(low, history[i].total)
            high = math.max(high, history[i].total)
        end
        local scale = high - low
        local line = ImGui.GetColorU32(ImVec4(tint[1], tint[2], tint[3], 1))
        local lastX, lastY
        for i = first, #history do
            local sample = history[i]
            local px = x + 8 + (sample.t - startTime) / timeSpan * (width - 16)
            local py = y + height - 7 - (scale > 0 and (sample.total - low) / scale * (height - 14) or (height - 14) / 2)
            if lastX then draw:AddLine(ImVec2(lastX, lastY), ImVec2(px, py), line, 1.5) end
            lastX, lastY = px, py
        end
    else
        local muted = ImGui.GetColorU32(ImVec4(UI.muted[1], UI.muted[2], UI.muted[3], 1))
        draw:AddText(ImVec2(x + 8, y + 11), muted, 'Waiting for samples')
    end
    ImGui.Dummy(ImVec2(width, height))
end

function drawMetricsTab()
    updateProgressMetrics(false)

    local m = metrics()
    local uptime = os.time() - (tonumber(m.startedAt or os.time()) or os.time())
    local kills = tonumber(m.killsDetected or 0) or 0
    local expGained = tonumber(m.expPctGained or 0) or 0
    local aaPctGained = tonumber(m.aaPctGained or 0) or 0
    local aaGained = aaPctGained / 100
    local horizon = progressHorizonSnapshot(m)

    local xpHr = horizon.xpRate and formatRatePct(horizon.xpRate, 3600) or 'waiting'
    local aaHr = horizon.aaRate and string.format('%.2f', horizon.aaRate * 36) or 'waiting'
    local xpCardColor = horizon.xpRate and UI.good or UI.faint
    local aaCardColor = horizon.aaRate and UI.warn or UI.faint
    statCardGrid({
        {'XP gained', formatExpGain(expGained), UI.good},
        {'XP / hour', xpHr, xpCardColor},
        {'AA / hour', aaHr, aaCardColor},
        {'Kills / hour', string.format('%.1f', perHour(kills, uptime)), UI.accent},
    }, 'progress_cards')
    wrappedTextColor(UI.muted, string.format('%s uptime   /   %d confirmed kills', formatDuration(uptime), kills))

    wrappedTextColor(UI.muted, 'Recent progress over ' .. formatDuration(horizon.horizonSec))
    drawProgressTrend('XP gained', m.xpTrackHistory, horizon.horizonSec, UI.good)
    drawProgressTrend('AA gained', m.aaTrackHistory, horizon.horizonSec, UI.warn)

    if collapsible('Session details') then
        statCardGrid({
            {'Hunt', config.huntEnabled and (state.huntPullsPaused and 'Paused' or 'Running') or 'Stopped',
                config.huntEnabled and UI.good or UI.muted},
            {'Mana rest', state.huntRestingForMana and 'Resting' or (config.huntRestOnLowMana and 'Ready' or 'Off'), UI.muted},
            {'MQ2Melee', state.mq2MeleeSuspended and 'Suspended' or 'Normal', UI.muted},
            {'Queue', tostring(actionQueueCount()), UI.accent},
        }, 'session_state')
        wrappedTextColor(UI.muted, healthWatchModeStatus())
    end

    if collapsible('Experience and AA details') then
        ImGui.Columns(2, '##progressmetrics', false)
        kvRow('Horizon', formatDuration(horizon.horizonSec), UI.accent)
        kvRow('Horizon data', formatDuration(math.max(horizon.xpElapsed or 0, horizon.aaElapsed or 0)), UI.muted)
        kvRow('XP / minute', horizon.xpRate and formatRatePct(horizon.xpRate, 60) or 'waiting', xpCardColor)
        kvRow('XP / hour', xpHr, xpCardColor)
        local expPerKill = safeDivide(expGained, kills)
        kvRow('XP / kill', expPerKill and formatPct(expPerKill) or '—', UI.good)
        kvRow('Session XP / hour', formatPct(perHour(expGained, uptime)), UI.good)
        kvRow('Levels gained', tonumber(m.levelsGained or 0) or 0)
        local currentLevelForMetrics = tonumber(m.lastLevel or 0) or 0
        if currentLevelForMetrics > 0 then
            kvRow('Current XP', string.format('L%d %.2f%%', currentLevelForMetrics, tonumber(m.lastExpPct or 0) or 0))
        else
            kvRow('Current XP', 'unavailable')
        end
        kvRow('Time to level', horizon.timeToLevel, xpCardColor)
        kvRow('AA gained', formatAAGain(aaPctGained), UI.warn)
        kvRow('AA / minute', horizon.aaRate and string.format('%.3f', horizon.aaRate * 0.6) or 'waiting', aaCardColor)
        kvRow('AA / hour', aaHr, aaCardColor)
        local aaPerKill = safeDivide(aaGained, kills)
        kvRow('AA / kill', aaPerKill and string.format('%.3f', aaPerKill) or '—', UI.warn)
        kvRow('Session AA / hour', string.format('%.2f', perHour(aaGained, uptime)), UI.warn)
        kvRow('AA points gained', tonumber(m.aaPointsGained or 0) or 0)
        if m.aaMetricReady == true then
            kvRow('Current AA', string.format('%d pts / %.2f%%', tonumber(m.lastAAPoints or 0) or 0, tonumber(m.lastAAPct or 0) or 0))
        else
            kvRow('Current AA', 'unavailable')
        end
        kvRow('Time to AA', horizon.timeToAA, aaCardColor)
        ImGui.Columns(1)

        local oldHorizonMin = math.floor((tonumber(config.xpTrackHorizonSec or 300) or 300) / 60 + 0.5)
        local newHorizonMin = ImGui.SliderInt('XP horizon (minutes)##xptrackhorizon', oldHorizonMin, 1, 60)
        if newHorizonMin ~= oldHorizonMin then
            config.xpTrackHorizonSec = newHorizonMin * 60
            markConfigDirty()
        end
        config.xpTrackSampleIntervalSec = track(
            ImGui.SliderInt('XP sample interval (sec)##xptracksample', config.xpTrackSampleIntervalSec, 1, 60),
            config.xpTrackSampleIntervalSec)
        if ImGui.Button('Reset XP / AA##resetxptrack', 120, 0) then
            resetProgressMetricsOnly()
        end
    end

    if collapsible('Hunt counters') then
        ImGui.Columns(2, '##huntcounts', false)
        kvRow('Targets found', m.targetsFound or 0)
        kvRow('Targets engaged', m.mobsEngaged or 0)
        kvRow('Targets ignored', m.ignoredTargets or 0)
        ImGui.Columns(1)
        ImGui.Columns(2, '##huntextra', false)
        kvRow('Kills / hour', string.format('%.1f', perHour(m.killsDetected, uptime)), UI.good)
        kvRow('Kills / minute', string.format('%.3f', perMinute(m.killsDetected, uptime)), UI.good)
        kvRow('Mana rests started', m.manaRests or 0)
        kvRow('Last rest mana', string.format('%d%%', tonumber(m.lastRestMana or 0) or 0),
            (tonumber(m.lastRestMana or 0) or 0) <= 25 and UI.warn or nil)
        kvRow('Last target', (m.lastTargetName ~= '' and m.lastTargetName) or '—')
        ImGui.Columns(1)
    end

    if collapsible('Action counters') then
        ImGui.Columns(2, '##actioncounters', false)
        kvRow('Self heals', m.selfHeals or 0, UI.good)
        kvRow('Self heal item clicks', m.selfHealItemClicks or 0, UI.good)
        kvRow('Pet heals', m.petHeals or 0, UI.good)
        kvRow('Pet buff casts', m.petBuffCasts or 0)
        kvRow('Player buff clicks', m.playerBuffCasts or 0)
        kvRow('Pet summons', m.petSummons or 0)
        kvRow('Companion recalls', m.companionRecalls or 0)
        kvRow('Vendor sell trips', m.bagVendorTrips or 0)
        kvRow('Damage casts', m.damageCasts or 0, UI.accent)
        kvRow('Damage fails / skips', m.damageCastFails or 0,
            (tonumber(m.damageCastFails or 0) or 0) > 0 and UI.warn or nil)
        kvRow('Melee commands', m.meleeCommands or 0)
        kvRow('Positioning commands', m.positioningCommands or 0)
        kvRow('Pet attacks', m.petAttacks or 0)
        kvRow('Pet autoassist cmds', m.petAutoassistCommands or 0)
        kvRow('Pet command lists', m.petCommandListsSent or 0)
        kvRow('Pet commands sent', m.petCommandsSent or 0)
        kvRow('Group loot runs', m.advLootRuns or 0)
        kvRow('Corpse cleanups', m.corpseCleanups or 0)
        kvRow('Disconnect recoveries', state.disconnectRecoveries or 0)
        kvRow('Emu bot commands', m.emuBotCommands or 0)
        kvRow('Formation commands', m.emuFormationCommands or 0)
        kvRow('Dex movement relays', m.dexWarpRelays or 0)
        kvRow('Assist follow starts', m.droidFollowStarts or 0)
        kvRow('Assist engages', m.droidAssistEngages or 0)
        kvRow('MQ2Melee susp / res',
            string.format('%d / %d', tonumber(m.mq2MeleeSuspends or 0) or 0, tonumber(m.mq2MeleeResumes or 0) or 0))
        kvRow('Last damage spell', (m.lastSpellCast ~= '' and m.lastSpellCast) or '—')
        ImGui.Columns(1)
    end

    ImGui.Spacing()
    ImGui.Separator()
    ImGui.Spacing()
    if ImGui.Button('Reset Metrics', 120, 0) then
        resetMetrics()
        updateProgressMetrics(true)
    end
end

function drawDroidBotRatQuestModules()
    if state.ratQuestModules or DROID_WAYSTONES then
        config.ratQuestWaystonesEnabled = track(ImGui.Checkbox('Waystones', config.ratQuestWaystonesEnabled),
            config.ratQuestWaystonesEnabled)
    end
    if state.ratQuestModules or DROID_RATQUEST_RETURN then
        local mythics = config.ratQuestMythicsEnabled ~= false
        config.ratQuestMythicsEnabled = track(ImGui.Checkbox('Mythics', mythics), mythics)
        local settings = config.ratQuestReturn
        settings.enabled = track(ImGui.Checkbox('Expedition return after death', settings.enabled == true), settings.enabled == true)
    end
    if state.ratQuestModules or DROID_EPIC_FARM then
        local locked = config.huntEnabled or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
        if locked then ImGui.BeginDisabled() end
        local enabled = ImGui.Checkbox('Epic Farm 1.0', config.ratQuestEpicEnabled)
        if locked then
            ImGui.EndDisabled()
        else
            config.ratQuestEpicEnabled = track(enabled, config.ratQuestEpicEnabled)
        end
        if locked then ImGui.BeginDisabled() end
        local shortcuts = ImGui.Checkbox('RatQuest Epic shortcuts (Rogue and Shaman)', config.ratQuestEpicShortcuts)
        if locked then ImGui.EndDisabled() else config.ratQuestEpicShortcuts = track(shortcuts, config.ratQuestEpicShortcuts) end
    end
end

do
local EPIC_CLASS_LABELS = {
    bard = 'Bard',
    beastlord = 'Beastlord',
    cleric = 'Cleric',
    druid = 'Druid',
    enchanter = 'Enchanter',
    magician = 'Magician',
    monk = 'Monk',
    necromancer = 'Necromancer',
    paladin = 'Paladin',
    ranger = 'Ranger',
    rogue = 'Rogue',
    rogue_ratquest = 'Rogue (RatQuest)',
    shadowknight = 'Shadow Knight',
    shaman = 'Shaman',
    shaman_ratquest = 'Shaman (RatQuest)',
    warrior = 'Warrior',
    wizard = 'Wizard',
}

function epicFormatClassLabel(class)
    local raw = tostring(class or '')
    return EPIC_CLASS_LABELS[raw:lower()] or raw:gsub('^%l', string.upper)
end

function epicWindowOpen(name)
    return safeCall(function() return mq.TLO.Window(name).Open() end, false) == true
end

function epicCursorId()
    return tonumber(safeCall(function() return mq.TLO.Cursor.ID() end, 0) or 0) or 0
end

function epicClearCursorToInventory(maxTries)
    for _ = 1, (maxTries or 6) do
        if epicCursorId() <= 0 then return true end
        if epicWindowOpen('ConfirmationDialogBox') then return false end
        mq.cmd('/autoinventory')
        mq.delay(250, function() return epicCursorId() <= 0 end)
    end
    return epicCursorId() <= 0
end

function epicAutoClearCursor()
    if config.epicAutoClearCursor == false or epicCursorId() <= 0 then return false end
    for _, wnd in ipairs({'GiveWnd', 'TradeWnd', 'BigBankWnd', 'MerchantWnd', 'LootWnd', 'TradeskillWnd', 'QuantityWnd'}) do
        if epicWindowOpen(wnd) then return false end
    end
    return epicClearCursorToInventory(4)
end

function epicActionCanContinue(expectedZone)
    if not state.running or not config.huntEnabled or not state.epicFarmActive or not config.ratQuestEpicEnabled
        or state.huntPullsPaused or mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or safeCall(function() return mq.TLO.Me.Hovering() end, false) == true then
        return false, 'Epic action interrupted.'
    end
    if expectedZone and DROID_EPIC_FARM and not DROID_EPIC_FARM:inZone(expectedZone) then
        return false, 'Zone changed during Epic action.'
    end
    preemptiveHealScan()
    if healIsPending() then return false, 'Paused Epic action for healing.' end
    if next(huntAggroIds()) ~= nil then return false, 'Paused Epic action due to aggro.' end
    return true
end

local function epicItemMatchesExactName(actualName, targetName)
    if type(actualName) ~= 'string' or type(targetName) ~= 'string' then return false end
    return trim(actualName):lower() == trim(targetName):lower()
end

function findEpicInventoryItem(aliases, usedCounts, opts)
    opts = opts or {}
    usedCounts = usedCounts or {}
    local baseList = type(aliases) == 'table' and aliases or {tostring(aliases or '')}
    local suffixes = (DROID_EPIC_FARM and DROID_EPIC_FARM.itemVariants and DROID_EPIC_FARM:itemVariants(''))
        or {'', ' (Enchanted)', ' (Legendary)', ' (Mythic)'}
    -- Build ordered exact candidate names: all base aliases with '' first, then upgraded suffixes.
    local candidates = {}
    local requiredId = tonumber(baseList.id)
    for _, suffix in ipairs(suffixes) do
        for _, base in ipairs(baseList) do
            if type(base) == 'string' and base ~= '' then
                local stripped = base:gsub('%s*%(Enchanted%)$', ''):gsub('%s*%(Legendary%)$', ''):gsub('%s*%(Mythic%)$', '')
                candidates[#candidates + 1] = stripped .. suffix
            end
        end
    end

    local firstPack = tonumber(config.bagVendorFirstPackSlot or 23) or 23
    local packCount = tonumber(config.bagVendorPackSlotCount or 12) or 12

    for _, exactName in ipairs(candidates) do
        -- 1. Check inside bags first (pack1..packN sub-slots).
        if not opts.topLevelOnly then
            for idx = 1, packCount do
                local invSlot = firstPack + idx - 1
                if not (opts.excludeBagIndex and opts.excludeBagIndex == idx) then
                    local pack = safeCall(function() return mq.TLO.Me.Inventory(invSlot) end, nil)
                    local cSlots = tonumber(safeCall(function() return pack and pack.Container() end, 0) or 0) or 0
                    if cSlots > 0 then
                        for sub = 1, cSlots do
                            local item = safeCall(function() return pack.Item(sub) end, nil)
                            local id = tonumber(safeCall(function() return item and item.ID() end, 0) or 0) or 0
                            local name = id > 0 and safeCall(function() return item.Name() end, '') or ''
                            if id > 0 and (not requiredId or id % 1000000 == requiredId) and epicItemMatchesExactName(name, exactName) then
                                local stack = math.max(1, tonumber(safeCall(function() return item.Stack() end, 1) or 1) or 1)
                                local slotKey = string.format('bag:%d:%d', idx, sub)
                                if (usedCounts[slotKey] or 0) < stack then
                                    return {
                                        name = name, id = id, bagIndex = idx, subSlot = sub,
                                        invSlot = invSlot, stack = stack, slotKey = slotKey,
                                        containerSlots = tonumber(safeCall(function() return item.Container() end, 0) or 0) or 0,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
        -- 2. Check top-level pack slots (pack1..packN).
        for idx = 1, packCount do
            local invSlot = firstPack + idx - 1
            local item = safeCall(function() return mq.TLO.Me.Inventory(invSlot) end, nil)
            local id = tonumber(safeCall(function() return item and item.ID() end, 0) or 0) or 0
            local name = id > 0 and safeCall(function() return item.Name() end, '') or ''
            if id > 0 and (not requiredId or id % 1000000 == requiredId) and epicItemMatchesExactName(name, exactName) then
                local stack = math.max(1, tonumber(safeCall(function() return item.Stack() end, 1) or 1) or 1)
                local slotKey = string.format('top:%d', idx)
                if (usedCounts[slotKey] or 0) < stack then
                    return {
                        name = name, id = id, topPackIndex = idx, invSlot = invSlot,
                        stack = stack, slotKey = slotKey,
                        containerSlots = tonumber(safeCall(function() return item.Container() end, 0) or 0) or 0,
                    }
                end
            end
        end
        -- 3. Last resort: worn equipment slots (0..22) if a quest robe/weapon was equipped.
        if opts.allowWorn ~= false and not opts.topLevelOnly then
            for worn = 0, 22 do
                local item = safeCall(function() return mq.TLO.Me.Inventory(worn) end, nil)
                local id = tonumber(safeCall(function() return item and item.ID() end, 0) or 0) or 0
                local name = id > 0 and safeCall(function() return item.Name() end, '') or ''
                if id > 0 and (not requiredId or id % 1000000 == requiredId) and epicItemMatchesExactName(name, exactName) then
                    local slotKey = string.format('worn:%d', worn)
                    if (usedCounts[slotKey] or 0) < 1 then
                        return {
                            name = name, id = id, wornSlot = worn, stack = 1, slotKey = slotKey,
                            containerSlots = 0,
                        }
                    end
                end
            end
        end
    end
    return nil
end

local function ensurePackOpen(packIndex, canContinue)
    local wndName = 'pack' .. tostring(packIndex)
    if epicWindowOpen(wndName) then return true end
    mq.cmdf('/nomodkey /itemnotify %s rightmouseup', wndName)
    mq.delay(1500, function() return epicWindowOpen(wndName) or (canContinue ~= nil and not canContinue()) end)
    return epicWindowOpen(wndName)
end

local function acceptQuantityWnd(qty)
    if not epicWindowOpen('QuantityWnd') then return end
    if qty then
        mq.cmdf('/notify QuantityWnd QTYW_SliderInput newvalue %d', qty)
        mq.delay(100)
    end
    mq.cmd('/notify QuantityWnd QTYW_Accept_Button leftmouseup')
    mq.delay(300, function() return not epicWindowOpen('QuantityWnd') end)
end

local function pickupSingleEpicItem(loc, canContinue)
    if not loc then return false end
    if epicCursorId() > 0 and not epicClearCursorToInventory(3) then return false end
    if loc.bagIndex and loc.subSlot then
        if not ensurePackOpen(loc.bagIndex, canContinue) then return false end
        mq.cmdf('/nomodkey /ctrl /itemnotify in pack%d %d leftmouseup', loc.bagIndex, loc.subSlot)
    elseif loc.topPackIndex then
        mq.cmdf('/nomodkey /ctrl /itemnotify pack%d leftmouseup', loc.topPackIndex)
    elseif loc.wornSlot ~= nil then
        mq.cmdf('/nomodkey /itemnotify %d leftmouseup', loc.wornSlot)
    else
        return false
    end
    mq.delay(400, function() return epicCursorId() > 0 or epicWindowOpen('QuantityWnd') end)
    if epicWindowOpen('QuantityWnd') then acceptQuantityWnd(1) end
    mq.delay(1200, function() return epicCursorId() > 0 or (canContinue ~= nil and not canContinue()) end)
    return epicCursorId() > 0
end

local function epicApproachNpcOrLoc(npcField, fallbackLoc, stopDist, canContinue, npcRadius)
    stopDist = tonumber(stopDist) or 12
    local farm = DROID_EPIC_FARM
    local npc = farm and npcField and farm:findLiveNpc(npcField, fallbackLoc, npcRadius) or nil
    if not npc and fallbackLoc and fallbackLoc.x and fallbackLoc.y then
        local mx, my, mz = getMePosition()
        if distance3d(mx, my, mz, fallbackLoc.x, fallbackLoc.y, fallbackLoc.z or mz) > math.max(stopDist, 18) then
            state.epicActionStatus = string.format('Moving to quest location (%.0f, %.0f)...', fallbackLoc.y, fallbackLoc.x)
            moveToXYZByMode(fallbackLoc.x, fallbackLoc.y, fallbackLoc.z or mz, {
                distance = math.min(stopDist, 14),
                timeoutMs = 90000,
                keepGoing = canContinue,
            })
        end
        if not canContinue() then return nil end
        npc = farm and npcField and farm:findLiveNpc(npcField, fallbackLoc, npcRadius) or nil
    end
    if not npc then return nil end
    if npc.distance > stopDist or not npc.los then
        state.epicActionStatus = string.format('Approaching %s...', npc.cleanName or npc.name)
        if selectedMovementMode() == 'nav' then
            navToTargetId(npc.id, math.max(6, stopDist - 2), 90000, canContinue, nil, true)
        else
            moveToTargetByMode(npc.id, npc.cleanName or npc.name, {
                distance = math.max(6, stopDist - 2),
                timeoutMs = 60000,
                keepGoing = canContinue,
            })
        end
        if not canContinue() then return nil end
        npc = farm:findLiveNpc(npcField, fallbackLoc, npcRadius)
    end
    return npc
end

function epicTurninManifest(turnin)
    local planned, reserved = {}, {}
    local plat = math.floor(tonumber(turnin.platinum) or 0)
    if plat > 0 and (tonumber(safeCall(function() return mq.TLO.Me.Platinum() end, nil)) or 0) < plat then
        return nil, 'Need ' .. plat .. ' platinum.'
    end
    for _, req in ipairs(turnin.items or {}) do
        local spec = type(req) == 'table' and req[1] or req
        local qty = type(req) == 'table' and math.floor(tonumber(req[2]) or 1) or 1
        local aliases = type(spec) == 'table' and spec or {spec}
        if qty < 1 or #planned + qty > 4 then return nil, 'Invalid Give window item count.' end
        for _ = 1, qty do
            local loc = findEpicInventoryItem(aliases, reserved)
            if not loc then return nil, 'Missing turn-in item: ' .. tostring(aliases[1]) end
            reserved[loc.slotKey] = (reserved[loc.slotKey] or 0) + 1
            planned[#planned + 1] = {name = loc.name, id = loc.id}
        end
    end
    if #planned == 0 and plat <= 0 then return nil, 'Empty turn-in.' end
    return planned, plat
end

function beginEpicReceipt(kind, label, spec)
    local farm = DROID_EPIC_FARM
    local receipt = farm and farm:recordAction(kind, label, 'pending', spec)
    if not receipt then return end
    if not saveConfig() then farm:removeReceipt(receipt); return end
    return receipt
end

function finishEpicReceipt(receipt, status)
    receipt.status = status
    markConfigDirty()
end

local function runEpicCombine(combine, zone)
    local canContinue = function() return epicActionCanContinue(zone) end
    if not canContinue() then return false end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off'); mq.delay(150) end
    ensureStandingForHunt()

    local containerAliases = type(combine.container) == 'table' and combine.container or {combine.container}
    state.epicActionStatus = 'Preparing combine in ' .. tostring(containerAliases[1] or 'container') .. '...'

    -- Prefer a container already sitting in a top-level pack1..pack12 slot.
    local containerLoc = findEpicInventoryItem(containerAliases, nil, {topLevelOnly = true})
    local selected = containerLoc or findEpicInventoryItem(containerAliases, nil, {allowWorn = false})
    local recipe = {}
    local reserved = {}
    for _, spec in ipairs(combine.items or {}) do
        local aliases = type(spec) == 'table' and spec or {spec}
        local item = findEpicInventoryItem(aliases, reserved, {excludeBagIndex = containerLoc and containerLoc.topPackIndex})
        if not item then
            state.epicActionStatus = 'Missing combine component: ' .. tostring(aliases[1] or '?')
            return false
        end
        reserved[item.slotKey] = (reserved[item.slotKey] or 0) + 1
        recipe[#recipe + 1] = {item.name, id = item.id % 1000000}
    end
    if not selected or #recipe == 0 or #recipe > selected.containerSlots then
        state.epicActionStatus = 'Quest container is missing or has too few slots for the recipe.'
        return false
    end
    if not containerLoc then
        local nested = selected
        if not nested or not nested.bagIndex then
            state.epicActionStatus = 'Combine container not found in inventory.'
            return false
        end
        -- Move a nested quest container into a free pack slot.
        local firstPack = tonumber(config.bagVendorFirstPackSlot or 23) or 23
        local packCount = tonumber(config.bagVendorPackSlotCount or 12) or 12
        local targetPackIdx
        for idx = 1, packCount do
            local invSlot = firstPack + idx - 1
            local id = tonumber(safeCall(function() return mq.TLO.Me.Inventory(invSlot).ID() end, 0) or 0) or 0
            if id <= 0 then targetPackIdx = idx; break end
        end
        if not targetPackIdx then
            state.epicActionStatus = 'Free a top-level pack slot for the quest container.'
            return false
        end
        if not ensurePackOpen(nested.bagIndex, canContinue) then return false end
        mq.cmdf('/nomodkey /itemnotify in pack%d %d leftmouseup', nested.bagIndex, nested.subSlot)
        mq.delay(1000, function() return epicCursorId() > 0 end)
        if epicCursorId() ~= nested.id or not canContinue() then return false end
        mq.cmdf('/nomodkey /itemnotify pack%d leftmouseup', targetPackIdx)
        mq.delay(800, function() return epicCursorId() <= 0 end)
        if epicCursorId() > 0 then return false end
        containerLoc = {topPackIndex = targetPackIdx, invSlot = firstPack + targetPackIdx - 1}
    end

    local packIdx = containerLoc.topPackIndex
    if not packIdx or not ensurePackOpen(packIdx, canContinue) then return false end

    local firstPack = tonumber(config.bagVendorFirstPackSlot or 23) or 23
    local packItem = safeCall(function() return mq.TLO.Me.Inventory(firstPack + packIdx - 1) end, nil)
    local cSlots = tonumber(safeCall(function() return packItem and packItem.Container() end, 0) or 0) or 0
    if tonumber(safeCall(function() return packItem.ID() end, nil)) ~= selected.id or cSlots < #recipe then return false end

    -- Preserve existing contents and any components left by an interrupted attempt.
    for sub = 1, cSlots do
        local subId = tonumber(safeCall(function() return packItem.Item(sub).ID() end, 0) or 0) or 0
        if subId > 0 then
            state.epicActionStatus = 'Empty the quest container before retrying this combine.'
            return false
        end
    end

    for slotIdx, aliases in ipairs(recipe) do
        if not canContinue() then return false end
        local itemLoc = findEpicInventoryItem(aliases, nil, {excludeBagIndex = packIdx})
        if not itemLoc then
            state.epicActionStatus = 'Missing combine component: ' .. tostring(aliases[1] or '?')
            return false
        end
        if not pickupSingleEpicItem(itemLoc, canContinue) or epicCursorId() ~= itemLoc.id or not canContinue() then
            return false
        end
        mq.cmdf('/nomodkey /itemnotify in pack%d %d leftmouseup', packIdx, slotIdx)
        mq.delay(800, function() return epicCursorId() <= 0 end)
        if epicCursorId() > 0 or tonumber(safeCall(function() return packItem.Item(slotIdx).ID() end, nil)) ~= itemLoc.id then
            return false
        end
    end

    state.epicActionStatus = 'Combining items in pack' .. tostring(packIdx) .. '...'
    if not canContinue() or epicCursorId() > 0 or epicWindowOpen('ConfirmationDialogBox') then return false end
    local receipt = beginEpicReceipt('combine', tostring(containerAliases[1]), combine)
    if not receipt then return false end
    mq.cmdf('/combine pack%d', packIdx)
    mq.delay(1500, function() return epicCursorId() > 0 end)
    epicClearCursorToInventory(6)

    if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
    local expected = combine.skipIfHave
    if expected and DROID_EPIC_FARM:requirementMet(type(expected) == 'table' and expected or {expected}) then
        finishEpicReceipt(receipt, 'verified')
        echoStatus('success', 'Epic Farm verified the combine result.')
        return true
    end
    state.epicActionStatus = 'Combine submitted. Waiting for inventory evidence.'
    return false
end

local function runEpicMerchantBuy(buy, missing, zone)
    local canContinue = function() return epicActionCanContinue(zone) end
    local npc = epicApproachNpcOrLoc(buy.npc, buy.loc, 13, canContinue)
    if not npc or not canContinue() then
        state.epicActionRetryAt = mq.gettime() + 10000
        return false
    end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off'); mq.delay(150) end
    ensureStandingForHunt()
    if tonumber(mq.TLO.Target.ID()) ~= npc.id then
        mq.cmdf('/target id %d', npc.id)
        mq.delay(600, function() return tonumber(mq.TLO.Target.ID()) == npc.id end)
    end
    if not epicWindowOpen('MerchantWnd') then
        state.epicActionStatus = 'Opening merchant ' .. tostring(npc.cleanName or npc.name) .. '...'
        mq.cmd('/nomodkey /click right target')
        mq.delay(5000, function() return epicWindowOpen('MerchantWnd') or not canContinue() end)
    end
    if not epicWindowOpen('MerchantWnd') then
        state.epicActionRetryAt = mq.gettime() + 8000
        return false
    end
    local itemList = mq.TLO.Window('MerchantWnd').Child('ItemList')
    mq.delay(3000, function()
        return (tonumber(safeCall(function() return itemList.Items() end, 0) or 0) or 0) > 0 or not canContinue()
    end)

    for _, req in ipairs(missing or {}) do
        if not canContinue() then break end
        local row = tonumber(safeCall(function() return itemList.List('=' .. req.name .. ',2')() end, 0) or 0) or 0
        if row <= 0 then
            local totalRows = tonumber(safeCall(function() return itemList.Items() end, 0) or 0) or 0
            for r = 1, totalRows do
                local cell = tostring(safeCall(function() return itemList.List(string.format('%d,2', r))() end, '') or '')
                if trim(cell):lower() == trim(req.name):lower() then row = r; break end
            end
        end
        if row > 0 then
            state.epicActionStatus = string.format('Buying %s x%d...', req.name, req.count)
            mq.cmdf('/notify MerchantWnd ItemList listselect %d', row)
            mq.delay(300)
            for _ = 1, req.count do
                if not canContinue() then break end
                local before = DROID_EPIC_FARM:itemCount(req.name) or 0
                mq.cmd('/buyitem 1')
                mq.delay(1200, function()
                    return (DROID_EPIC_FARM:itemCount(req.name) or 0) > before or epicCursorId() > 0
                end)
                if epicCursorId() > 0 then epicClearCursorToInventory(3) end
            end
        else
            echoStatus('warn', 'Merchant %s did not list %s.', tostring(npc.cleanName or npc.name), tostring(req.name))
        end
    end

    if epicWindowOpen('MerchantWnd') then
        mq.cmd('/nomodkey /notify MerchantWnd MW_Done_Button leftmouseup')
        mq.delay(600, function() return not epicWindowOpen('MerchantWnd') end)
    end
    if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
    return true
end

local function runEpicGroundPickup(ground, zone)
    local canContinue = function() return epicActionCanContinue(zone) end
    if not canContinue() then return false end
    ensureStandingForHunt()
    if epicCursorId() > 0 then epicClearCursorToInventory(3) end

    local loc = ground.loc or (ground.x and {x = ground.x, y = ground.y, z = ground.z or 0})
    if loc and loc.x and loc.y then
        local mx, my, mz = getMePosition()
        if distance3d(mx, my, mz, loc.x, loc.y, loc.z or mz) > 12 then
            state.epicActionStatus = string.format('Moving to ground spawn at (%.0f, %.0f)...', loc.y, loc.x)
            moveToXYZByMode(loc.x, loc.y, loc.z or mz, {
                distance = 6,
                timeoutMs = 90000,
                keepGoing = canContinue,
            })
        end
    end
    if not canContinue() then return false end

    local searchTerms = ground.actors or ground.items or {''}
    local picked = false
    for _, term in ipairs(searchTerms) do
        if term ~= '' then
            mq.cmdf('/itemtarget %s', term)
        else
            mq.cmd('/itemtarget')
        end
        mq.delay(250)
        local gId = tonumber(safeCall(function() return mq.TLO.Ground.ID() end, 0) or 0) or 0
        local gDist = tonumber(safeCall(function() return mq.TLO.Ground.Distance3D() end, nil)) or math.huge
        if gId > 0 and gDist <= 55 then
            if gDist > 14 then
                local gx = tonumber(safeCall(function() return mq.TLO.Ground.X() end, nil))
                local gy = tonumber(safeCall(function() return mq.TLO.Ground.Y() end, nil))
                local gz = tonumber(safeCall(function() return mq.TLO.Ground.Z() end, nil))
                if gx and gy and gz then
                    moveToXYZByMode(gx, gy, gz, {distance = 6, timeoutMs = 30000, keepGoing = canContinue})
                end
            end
            state.epicActionStatus = 'Picking up ground spawn...'
            mq.cmd('/click left item')
            mq.delay(1500, function() return epicCursorId() > 0 end)
            if epicCursorId() > 0 then
                local pickedName = safeCall(function() return mq.TLO.Cursor.Name() end, 'ground item')
                epicClearCursorToInventory(4)
                echoStatus('success', 'Epic Farm picked up ground spawn: %s', tostring(pickedName))
                picked = true
                break
            end
        end
    end
    if not picked then
        mq.cmd('/itemtarget')
        mq.delay(200)
        local gId = tonumber(safeCall(function() return mq.TLO.Ground.ID() end, 0) or 0) or 0
        local gDist = tonumber(safeCall(function() return mq.TLO.Ground.Distance3D() end, nil)) or math.huge
        if gId > 0 and gDist <= 18 then
            mq.cmd('/click left item')
            mq.delay(1500, function() return epicCursorId() > 0 end)
            if epicCursorId() > 0 then
                local pickedName = safeCall(function() return mq.TLO.Cursor.Name() end, 'ground item')
                epicClearCursorToInventory(4)
                echoStatus('success', 'Epic Farm picked up ground spawn: %s', tostring(pickedName))
                picked = true
            end
        end
    end
    if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
    if not picked then
        state.epicActionStatus = 'Waiting for ground spawn respawn...'
        state.epicActionRetryAt = mq.gettime() + 12000
    end
    return picked
end

local function runEpicPickpocket(pickpocket, zone)
    local canContinue = function() return epicActionCanContinue(zone) end
    local npc = epicApproachNpcOrLoc(pickpocket.npc, pickpocket.loc, 8, canContinue)
    if not npc or not canContinue() then
        state.epicActionStatus = 'Waiting for pickpocket target ' .. tostring(pickpocket.npc) .. '...'
        state.epicActionRetryAt = mq.gettime() + 8000
        return false
    end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off'); mq.delay(150) end
    ensureStandingForHunt()
    if epicCursorId() > 0 then epicClearCursorToInventory(3) end

    if damageSkillAvailable('Sneak') and safeCall(function() return mq.TLO.Me.Sneaking() end, false) ~= true
        and damageSkillReady('Sneak') then
        mq.cmd('/doability "Sneak"')
        mq.delay(250)
    end
    if damageSkillAvailable('Hide') and safeCall(function() return mq.TLO.Me.Invis() end, false) ~= true
        and damageSkillReady('Hide') then
        mq.cmd('/doability "Hide"')
        mq.delay(250)
    end
    if tonumber(mq.TLO.Target.ID()) ~= npc.id then
        mq.cmdf('/target id %d', npc.id)
        mq.delay(500, function() return tonumber(mq.TLO.Target.ID()) == npc.id end)
    end
    mq.cmd('/face fast')
    mq.delay(150)
    if damageSkillReady('Pick Pockets') then
        state.epicActionStatus = 'Pickpocketing ' .. tostring(npc.cleanName or npc.name) .. '...'
        mq.cmd('/doability "Pick Pockets"')
        mq.delay(800, function() return epicCursorId() > 0 end)
        if epicCursorId() > 0 then epicClearCursorToInventory(4) end
        if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
    end
    state.epicActionRetryAt = mq.gettime() + 2500
    return true
end

local function pickupPlatinumToCursor(platinum, canContinue)
    platinum = math.floor(tonumber(platinum) or 0)
    if platinum <= 0 then return true end
    if epicCursorId() > 0 and not epicClearCursorToInventory(3) then return false end
    local openedInv = false
    if not epicWindowOpen('InventoryWindow') then
        mq.cmd('/windowstate InventoryWindow open')
        openedInv = true
        mq.delay(600, function() return epicWindowOpen('InventoryWindow') end)
    end
    mq.cmd('/notify InventoryWindow IW_Money0 leftmouseup')
    mq.delay(800, function() return epicWindowOpen('QuantityWnd') or not canContinue() end)
    if epicWindowOpen('QuantityWnd') then
        mq.cmdf('/notify QuantityWnd QTYW_SliderInput newvalue %d', platinum)
        mq.delay(150)
        mq.cmd('/notify QuantityWnd QTYW_Accept_Button leftmouseup')
        mq.delay(600, function() return not epicWindowOpen('QuantityWnd') end)
    end
    if openedInv and epicWindowOpen('InventoryWindow') then
        mq.cmd('/windowstate InventoryWindow close')
    end
    return true
end

function epicCharmForTurnin(npc, turnin, canContinue)
    local function petId()
        return tonumber(safeCall(function() return mq.TLO.Me.Pet.ID() end, 0) or 0) or 0
    end
    if petId() == npc.id then return true end
    if petId() > 0 then
        mq.cmd('/pet get lost')
        mq.delay(1000, function() return petId() == 0 or not canContinue() end)
        if petId() > 0 and petId() ~= npc.id then
            state.epicActionStatus = 'Free your pet slot before charming ' .. tostring(npc.cleanName or npc.name) .. '.'
            return false
        end
    end
    local spell
    for _, name in ipairs(turnin.charmSpells) do
        if manaSpellReady(name) then spell = name; break end
    end
    if not spell then
        state.epicActionStatus = 'Memorize a charm spell for ' .. tostring(npc.cleanName or npc.name) .. ', or complete the hand-in manually.'
        return false
    end
    if not canContinue() or not canCast() or tonumber(mq.TLO.Target.ID()) ~= npc.id then return false end
    releaseHuntStick()
    withRGPaused(function() castMemorizedSpellAndWait(spell) end)
    mq.delay(1000, function() return petId() == npc.id or not canContinue() end)
    return petId() == npc.id
end

local function runEpicTurnin(turnin, zone)
    local canContinue = function() return epicActionCanContinue(zone) end
    if epicWindowOpen('GiveWnd') or epicCursorId() > 0 or epicWindowOpen('ConfirmationDialogBox') then return false end
    local planned, plat = epicTurninManifest(turnin)
    if not planned then state.epicActionStatus = plat; return false end
    local repeatItem = turnin.repeatWhenConsumed
    local initialCount = repeatItem and DROID_EPIC_FARM:itemCount(repeatItem, true)
    local npc = epicApproachNpcOrLoc(turnin.npc, turnin.loc, turnin.sneak and 9 or 13, canContinue, turnin.npcRadius)
    if not npc or not canContinue() then
        local npcLabel = type(turnin.npc) == 'table' and turnin.npc[1] or turnin.npc
        state.epicActionStatus = 'Waiting for quest NPC ' .. tostring(npcLabel) .. '...'
        state.epicActionRetryAt = mq.gettime() + 8000
        return false
    end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off'); mq.delay(150) end
    ensureStandingForHunt()
    if epicCursorId() > 0 or epicWindowOpen('GiveWnd') or epicWindowOpen('ConfirmationDialogBox') then return false end

    if tonumber(mq.TLO.Target.ID()) ~= npc.id then
        mq.cmdf('/target id %d', npc.id)
        mq.delay(600, function() return tonumber(mq.TLO.Target.ID()) == npc.id end)
    end
    if tonumber(mq.TLO.Target.ID()) ~= npc.id then return false end
    if turnin.charmSpells and not epicCharmForTurnin(npc, turnin, canContinue) then
        state.epicActionRetryAt = mq.gettime() + 5000
        return false
    end

    if turnin.sneak then
        if safeCall(function() return mq.TLO.Plugin('MQ2MoveUtils').IsLoaded() end, false) == true then
            mq.cmdf('/stick behind 7 id %d', npc.id)
            mq.delay(900)
            mq.cmd('/stick off')
        end
        if damageSkillAvailable('Sneak') and safeCall(function() return mq.TLO.Me.Sneaking() end, false) ~= true
            and damageSkillReady('Sneak') then
            mq.cmd('/doability "Sneak"')
            mq.delay(400)
        end
    end

    for _, phrase in ipairs(turnin.phrasesBefore or {}) do
        if not canContinue() then return false end
        if phrase == 'HAIL' or phrase == '/hail' then
            mq.cmd('/keypress HAIL')
        else
            mq.cmd('/say ' .. phrase)
        end
        mq.delay(1200)
    end

    local function abort(message)
        if epicWindowOpen('GiveWnd') then mq.cmd('/notify GiveWnd GVW_Cancel_Button leftmouseup') end
        state.epicActionStatus = message
        state.epicActionRetryAt = mq.gettime() + 3000
        return false
    end
    local function stillTargeted()
        return tonumber(mq.TLO.Target.ID()) == npc.id and (not turnin.charmSpells
            or tonumber(safeCall(function() return mq.TLO.Me.Pet.ID() end, nil)) == npc.id)
    end
    local note = {}
    for _, item in ipairs(planned) do
        if not canContinue() or not stillTargeted() then return abort('Turn-in interrupted before submission.') end
        local loc = findEpicInventoryItem({item.name, id = item.id % 1000000})
        if not loc or loc.id ~= item.id or not pickupSingleEpicItem(loc, canContinue)
            or epicCursorId() ~= item.id or not canContinue() or not stillTargeted()
            or (tonumber(safeCall(function() return mq.TLO.Cursor.Stack() end, 1)) or 1) > 1 then
            return abort('Could not verify the turn-in item on the cursor.')
        end
        mq.cmd('/nomodkey /click left target')
        mq.delay(1500, function() return epicWindowOpen('GiveWnd') and epicCursorId() <= 0 end)
        if not epicWindowOpen('GiveWnd') or epicCursorId() > 0 then
            return abort('Item placement failed. Turn-in cancelled.')
        end
        note[#note + 1] = item.name
    end
    if plat > 0 then
        local before = tonumber(safeCall(function() return mq.TLO.Me.Platinum() end, nil))
        if not canContinue() or not stillTargeted() or not pickupPlatinumToCursor(plat, canContinue)
            or not before or before - (tonumber(safeCall(function() return mq.TLO.Me.Platinum() end, nil)) or before) ~= plat
            or not canContinue() or not stillTargeted() then return abort('Platinum pickup could not be verified.') end
        mq.cmd('/nomodkey /click left target')
        local function placedPlatinum()
            return tonumber(safeCall(function() return mq.TLO.Window('GiveWnd').Child('GVW_MyMoney0').Text() end, nil))
        end
        mq.delay(1500, function() return placedPlatinum() == plat end)
        if placedPlatinum() ~= plat then return abort('Platinum placement could not be verified.') end
        note[#note + 1] = tostring(plat) .. ' platinum'
    end
    if not canContinue() or not stillTargeted() or not epicWindowOpen('GiveWnd')
        or epicCursorId() > 0 or epicWindowOpen('ConfirmationDialogBox') then
        return abort('Turn-in interrupted before submission.')
    end

    local usedFeign = false
    if turnin.feign then
        local feignCmd, _, feignTimeout = readyHuntFeignCommand()
        if feignCmd then
            mq.cmd(feignCmd)
            mq.delay(feignTimeout or 1200, function() return isDroidBotFeigning() end)
            usedFeign = isDroidBotFeigning()
        end
    end

    if not stillTargeted() or not epicWindowOpen('GiveWnd') or epicWindowOpen('ConfirmationDialogBox')
        or (not usedFeign and not canContinue()) then return abort('Turn-in interrupted before submission.') end
    local receipt = beginEpicReceipt('turnin', tostring(npc.cleanName or npc.name) .. ': ' .. table.concat(note, ', '), turnin)
    if not receipt then return abort('Could not save the turn-in checkpoint.') end
    mq.cmd('/notify GiveWnd GVW_Give_Button leftmouseup')
    mq.delay(2000, function() return not epicWindowOpen('GiveWnd') or epicCursorId() > 0 end)
    mq.delay(600)
    epicClearCursorToInventory(8)

    if usedFeign and isDroidBotFeigning() then
        mq.cmd('/stand')
        mq.delay(800, function() return not isDroidBotFeigning() end)
    end

    if epicWindowOpen('GiveWnd') then
        state.epicActionStatus = 'Turn-in outcome unverified. Check the Give window and quest history.'
        return false
    end
    local remaining = repeatItem and DROID_EPIC_FARM:itemCount(repeatItem, true)
    local consumed = initialCount and remaining and remaining == initialCount - 1
    finishEpicReceipt(receipt, consumed and 'consumed' or 'submitted')

    for _, phrase in ipairs(turnin.phrasesAfter or {}) do
        if not state.running or mq.TLO.Me.Zoning() then break end
        local afterTarget = turnin.afterNpc and DROID_EPIC_FARM:findLiveNpc(turnin.afterNpc)
            or DROID_EPIC_FARM:findLiveNpc(turnin.npc, turnin.loc, turnin.npcRadius)
        if afterTarget and tonumber(mq.TLO.Target.ID()) ~= afterTarget.id then
            mq.cmdf('/target id %d', afterTarget.id)
            mq.delay(400)
        end
        if phrase == 'HAIL' or phrase == '/hail' then
            mq.cmd('/keypress HAIL')
        else
            mq.cmd('/say ' .. phrase)
        end
        mq.delay(1200)
        epicClearCursorToInventory(4)
    end

    if turnin.charmSpells and (tonumber(safeCall(function() return mq.TLO.Me.Pet.ID() end, 0) or 0) or 0) == npc.id then
        local invisId = tonumber(safeCall(function()
            return mq.TLO.Me.AltAbilityReady('Perfected Invisibility')() == true
                and mq.TLO.Me.AltAbility('Perfected Invisibility').ID() or 0
        end, 0) or 0) or 0
        if invisId > 0 then
            mq.cmdf('/alt activate %d', invisId)
            mq.delay(500)
        end
    end

    if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
    state.epicActionRetryAt = mq.gettime() + (tonumber(turnin.cooldownMs) or 6000)
    echoStatus('success', 'Epic Farm submitted turn-in to %s.', tostring(npc.cleanName or npc.name))
    return true
end

function runEpicAction(spec)
    state.epicActionQueued = false
    if not spec or not DROID_EPIC_FARM or not state.epicFarmActive or not config.ratQuestEpicEnabled then return false end
    local step, _, stepIndex = DROID_EPIC_FARM:step()
    if not step or stepIndex ~= spec.stepIndex or not DROID_EPIC_FARM:inZone(spec.zone) then return false end
    local canContinue = function() return epicActionCanContinue(spec.zone) end
    if not canContinue() then return false end

    if ((spec.kind == 'turnin' and not (spec.turnin and spec.turnin.reusable)) or spec.kind == 'combine')
        and DROID_EPIC_FARM:unresolved(spec.kind, spec[spec.kind]) then
        state.epicActionStatus = 'Previous action outcome needs review.'
        return false
    end

    if spec.kind == 'combine' then
        return runEpicCombine(spec.combine, spec.zone)
    elseif spec.kind == 'buy' then
        return runEpicMerchantBuy(spec.buy, spec.missing, spec.zone)
    elseif spec.kind == 'ground' then
        return runEpicGroundPickup(spec.ground, spec.zone)
    elseif spec.kind == 'forage' then
        state.epicActionRetryAt = mq.gettime() + 2500
        if not damageSkillAvailable('Forage') then
            state.epicActionStatus = 'Forage skill unavailable. Supply ' .. table.concat(spec.forage, ' / ') .. ' to continue.'
            return false
        end
        if epicCursorId() > 0 or epicWindowOpen('ConfirmationDialogBox') or not damageSkillReady('Forage') then return false end
        ensureStandingForHunt()
        if not canContinue() then return false end
        state.epicActionStatus = 'Foraging for ' .. table.concat(spec.forage, ' / ') .. '.'
        mq.cmd('/doability "Forage"')
        mq.delay(1000, function() return epicCursorId() > 0 or not canContinue() end)
        if epicCursorId() > 0 then epicClearCursorToInventory(3) end
        return true
    elseif spec.kind == 'pickpocket' then
        return runEpicPickpocket(spec.pickpocket, spec.zone)
    elseif spec.kind == 'turnin' then
        return runEpicTurnin(spec.turnin, spec.zone)
    elseif spec.kind == 'dialogue' then
        local npc = epicApproachNpcOrLoc(spec.dialogue.npc, spec.dialogue.loc, 15, canContinue, spec.dialogue.npcRadius)
        if npc and canContinue() then
            DROID_EPIC_FARM:tryDialogue(step)
            if DROID_EPIC_FARM then DROID_EPIC_FARM.checkedUntil = 0 end
            return true
        end
        state.epicActionRetryAt = mq.gettime() + 6000
        return false
    elseif spec.kind == 'camp' or spec.kind == 'patrol' then
        local pt = spec.point
        if not pt or not pt.x or not pt.y then return false end
        local mx, my, mz = getMePosition()
        local radius = tonumber(pt.radius) or 25
        if distance3d(mx, my, mz, pt.x, pt.y, pt.z or mz) > radius then
            state.epicActionStatus = spec.label or (spec.kind == 'patrol' and 'Patrolling quest area...' or 'Moving to quest camp...')
            moveToXYZByMode(pt.x, pt.y, pt.z or mz, {
                distance = math.min(12, radius),
                timeoutMs = 90000,
                keepGoing = function()
                    local ok, reason = canContinue()
                    if not ok then return false, reason end
                    if step[3] and DROID_EPIC_FARM:primaryTargetSpawned(step) then
                        return false, 'Primary Epic target spotted.'
                    end
                    return true
                end,
            })
        end
        if spec.kind == 'patrol' then
            DROID_EPIC_FARM:advancePatrol(step)
            state.epicActionRetryAt = mq.gettime() + 3000
        else
            state.epicActionRetryAt = mq.gettime() + 8000
        end
        return true
    end
    return false
end

function runEpicQuestLoot(corpseId)
    state.epicLootQueued = false
    corpseId = tonumber(corpseId or 0) or 0
    if corpseId <= 0 or not DROID_EPIC_FARM or not state.epicFarmActive or not config.ratQuestEpicEnabled then return false end
    local step = DROID_EPIC_FARM:step()
    local zone = step and step[1]
    local canContinue = function() return epicActionCanContinue(zone) end
    if not canContinue() or epicWindowOpen('LootWnd') or epicWindowOpen('ConfirmationDialogBox') then return false end

    local spawn = safeCall(function() return mq.TLO.Spawn(string.format('id %d', corpseId)) end, nil)
    local sId = tonumber(safeCall(function() return spawn and spawn.ID() end, 0) or 0) or 0
    if sId ~= corpseId or tostring(safeCall(function() return spawn.Type() end, '')) ~= 'Corpse' then
        state.epicLootedCorpses = state.epicLootedCorpses or {}
        state.epicLootedCorpses[corpseId] = mq.gettime()
        return false
    end

    local dist = tonumber(safeCall(function() return spawn.Distance3D() end, nil)) or math.huge
    if dist > 13 then
        local cx = tonumber(safeCall(function() return spawn.X() end, nil))
        local cy = tonumber(safeCall(function() return spawn.Y() end, nil))
        local cz = tonumber(safeCall(function() return spawn.Z() end, nil))
        if cx and cy and cz then
            moveToXYZByMode(cx, cy, cz, {distance = 9, timeoutMs = 25000, keepGoing = canContinue})
        end
    end
    if not canContinue() then return false end

    if epicCursorId() > 0 then epicClearCursorToInventory(3) end
    mq.cmdf('/target id %d', corpseId)
    mq.delay(400, function() return tonumber(mq.TLO.Target.ID()) == corpseId end)
    if tonumber(mq.TLO.Target.ID()) ~= corpseId then return false end

    mq.cmd('/loot')
    mq.delay(2500, function() return epicWindowOpen('LootWnd') or not canContinue() end)
    state.epicLootedCorpses = state.epicLootedCorpses or {}
    state.epicLootedCorpses[corpseId] = mq.gettime() + 5000
    if not epicWindowOpen('LootWnd') then return false end

    mq.delay(350)
    local count = tonumber(safeCall(function() return mq.TLO.Corpse.Items() end, nil))
    local complete = count ~= nil
    for slot = 1, count or 0 do
        if not canContinue() then complete = false; break end
        local item = safeCall(function() return mq.TLO.Corpse.Item(slot) end, nil)
        local itemId = tonumber(safeCall(function() return item and item.ID() end, 0) or 0) or 0
        local itemName = itemId > 0 and safeCall(function() return item.Name() end, '') or ''
        if itemId > 0 and itemName ~= '' and DROID_EPIC_FARM:matchesNeededLoot(itemName, itemId) then
            local isLore = safeCall(function() return item.Lore() end, false) == true
            local alreadyHaveExact = (tonumber(safeCall(function() return mq.TLO.FindItemCount('=' .. itemName)() end, 0) or 0) or 0) > 0
            if not (isLore and alreadyHaveExact) then
                local before = DROID_EPIC_FARM:itemCount(itemName) or 0
                state.epicActionStatus = 'Looting Epic item: ' .. itemName
                mq.cmdf('/nomodkey /shift /itemnotify loot%d rightmouseup', slot)
                mq.delay(600, function() return epicWindowOpen('ConfirmationDialogBox') or epicCursorId() > 0 end)
                if epicWindowOpen('ConfirmationDialogBox') then
                    local text = tostring(safeCall(function()
                        return mq.TLO.Window('ConfirmationDialogBox').Child('CD_TextOutput').Text()
                    end, '') or ''):lower()
                    if not text:find('loot', 1, true) or not text:find(itemName:lower(), 1, true) then
                        state.epicActionStatus = 'Review the open confirmation before continuing.'
                        return false
                    end
                    mq.cmd('/notify ConfirmationDialogBox CD_Yes_Button leftmouseup')
                    mq.delay(500)
                end
                mq.delay(400)
                if epicCursorId() > 0 then epicClearCursorToInventory(4) end
                DROID_EPIC_FARM.checkedUntil = 0
                if (DROID_EPIC_FARM:itemCount(itemName) or 0) > before then
                    DROID_EPIC_FARM:recordAction('loot', itemName, 'verified')
                    markConfigDirty()
                    echoStatus('success', 'Epic Farm looted quest drop: %s', itemName)
                else
                    complete = false
                end
            end
        end
    end

    if epicWindowOpen('LootWnd') then
        mq.cmd('/nomodkey /notify LootWnd LW_DoneButton leftmouseup')
        mq.delay(500, function() return not epicWindowOpen('LootWnd') end)
    end
    if complete then state.epicLootedCorpses[corpseId] = math.huge end
    return complete
end
end

function checkEpicQuestLoot()
    if not state.epicFarmActive or not DROID_EPIC_FARM or not config.ratQuestEpicEnabled
        or config.epicAutoLootQuestItems == false or state.epicLootQueued or state.epicActionQueued
        or state.bagVendorBusy or state.pendingNavRoute or navigationActive()
        or mq.TLO.Me.Zoning() or mq.TLO.Me.Combat() or isCasting() or healIsPending()
        or next(huntAggroIds()) ~= nil then return false end
    local now = mq.gettime()
    if now < (state.epicNextCorpseScanAt or 0) then return false end
    state.epicNextCorpseScanAt = now + 1500

    local step, route = DROID_EPIC_FARM:step()
    if not route or not step or not DROID_EPIC_FARM:inZone(step[1]) then return false end
    if step[4] and DROID_EPIC_FARM:inventoryComplete(step, now) then return false end
    if not step[4] and not step[3] then return false end

    state.epicLootedCorpses = state.epicLootedCorpses or {}
    local count = tonumber(safeCall(function() return mq.TLO.SpawnCount('npccorpse radius 160')() end, 0) or 0) or 0
    for idx = 1, math.min(count, 15) do
        local corpse = safeCall(function() return mq.TLO.NearestSpawn(string.format('%d,npccorpse radius 160', idx)) end, nil)
        local cId = tonumber(safeCall(function() return corpse and corpse.ID() end, 0) or 0) or 0
        if cId > 0 and (state.epicLootedCorpses[cId] or 0) <= now then
            state.epicLootQueued = true
            queueAction({type = 'epiccorpseloot', corpseId = cId, name = safeCall(function() return corpse.CleanName() end, 'corpse')})
            return true
        end
    end
    return false
end

function applyEpicResumeForClass(class)
    local farm = DROID_EPIC_FARM
    if not farm or not farm.routes[class] then return nil end
    local _, route, index = farm:step(class)
    if not route then return index end
    local resume, evidence = farm:resumePoint(class)
    if resume and resume ~= index then
        config.ratQuestEpicSteps[class] = resume
        markConfigDirty()
    end
    state.epicResumeNotice = state.epicResumeNotice or {}
    state.epicResumeNotice[class] = evidence and ('Inventory matched: ' .. evidence) or 'Using the saved checkpoint.'
    return resume or index
end

function startDroidBotEpicFarm()
    if DROID_EPIC_FARM and config.ratQuestEpicRoute ~= '' and (tonumber(config.ratQuestEpicRewardBaseline) or -1) < 0 then
        local route = DROID_EPIC_FARM.routes and DROID_EPIC_FARM.routes[config.ratQuestEpicRoute]
        if route then
            config.ratQuestEpicRewardBaseline = (DROID_EPIC_FARM.rewardCount and DROID_EPIC_FARM:rewardCount(route)
                or DROID_EPIC_FARM:itemCount(route.reward)) or -1
        end
    end
    setHealthWatchMode('hunt')
    if config.huntEnabled then
        state.epicFarmActive = true
        state.epicActionStatus = nil
        state.epicActionRetryAt = 0
        state.huntStatus = 'Epic Farm started.'
    end
end

function drawEpicPreflight(step, farm, class)
    wrappedText('Destination: ' .. step[1])
    local destination = farm:destination(class)
    if destination then
        local route = destination.walkPath and destination.walkPath()
        if route and #route > 0 then
            local labels = {route[1][1]}
            for _, edge in ipairs(route) do labels[#labels + 1] = edge[2] end
            wrappedText('Mapped walking route: ' .. table.concat(labels, ' > '))
        end
        wrappedText('Magic Map: ' .. table.concat(destination.names, ' / ') .. '. Unlocks are checked when travel starts.')
    end
    if step[3] then wrappedText('Targets: ' .. table.concat(step[3], ', ')) end
    for _, turnin in ipairs(step.turnins or (step.turnin and {step.turnin}) or {}) do
        local npc = type(turnin.npc) == 'table' and table.concat(turnin.npc, ' / ') or tostring(turnin.npc)
        local planned, coins = epicTurninManifest(turnin)
        if planned then
            local items = {}
            for _, entry in ipairs(planned) do items[#items + 1] = entry.name end
            if coins > 0 then items[#items + 1] = tostring(coins) .. ' platinum' end
            wrappedText(npc .. ': ' .. table.concat(items, ', '))
        else
            wrappedTextColor(UI.warn, npc .. ': ' .. tostring(coins))
        end
    end
    if step.combine then
        for _, combine in ipairs(step.combine[1] and step.combine or {step.combine}) do
            local items = {}
            for _, item in ipairs(combine.items or {}) do
                items[#items + 1] = type(item) == 'table' and table.concat(item, ' / ') or tostring(item)
            end
            local container = type(combine.container) == 'table' and table.concat(combine.container, ' / ') or tostring(combine.container)
            wrappedText('Combine in ' .. container .. ': ' .. table.concat(items, ', '))
        end
    end

    local _, fullRoute, curIndex = farm:step(class)
    if fullRoute and fullRoute.steps then
        local totalPlat, needsCombine, needsForage, needsPickpocket, needsSneak = 0, false, false, false, false
        local charmPool
        for sIdx = math.max(1, curIndex or 1), #fullRoute.steps do
            local s = fullRoute.steps[sIdx]
            if s.combine then needsCombine = true end
            if s.forage then needsForage = true end
            if s.pickpocket then needsPickpocket = true end
            for _, t in ipairs(s.turnins or (s.turnin and {s.turnin}) or {}) do
                totalPlat = totalPlat + (math.floor(tonumber(t.platinum) or 0))
                if t.sneak then needsSneak = true end
                if t.charmSpells and not charmPool then charmPool = t.charmSpells end
            end
        end
        local warnings = {}
        local havePlat = tonumber(safeCall(function() return mq.TLO.Me.Platinum() end, 0) or 0) or 0
        if totalPlat > 0 and havePlat < totalPlat then
            warnings[#warnings + 1] = string.format('Platinum: have %d / need up to %dpp across remaining steps.', havePlat, totalPlat)
        end
        if needsCombine then
            local firstPack = tonumber(config.bagVendorFirstPackSlot or 23) or 23
            local packCount = tonumber(config.bagVendorPackSlotCount or 12) or 12
            local hasFreeTop = false
            for idx = 1, packCount do
                local id = tonumber(safeCall(function() return mq.TLO.Me.Inventory(firstPack + idx - 1).ID() end, 0) or 0) or 0
                if id <= 0 then hasFreeTop = true; break end
            end
            if not hasFreeTop then
                warnings[#warnings + 1] = 'Inventory: leave 1 top-level pack slot free if quest combine containers are stored inside bags.'
            end
        end
        if charmPool then
            local hasCharm = false
            for _, sp in ipairs(charmPool) do
                if isMemorized(sp) then hasCharm = true; break end
            end
            if not hasCharm then
                warnings[#warnings + 1] = 'Spells: memorize a charm spell (' .. tostring(charmPool[1]) .. ') before charm turn-ins.'
            end
        end
        if needsForage and not damageSkillAvailable('Forage') then
            warnings[#warnings + 1] = 'Skill: Forage is unavailable on this character; pre-farm or trade foraged items.'
        end
        if needsPickpocket and not damageSkillAvailable('Pick Pockets') then
            warnings[#warnings + 1] = 'Skill: Pick Pockets is unavailable on this character.'
        end
        if needsSneak and not damageSkillAvailable('Sneak') then
            warnings[#warnings + 1] = 'Skill: Sneak is unavailable on this character for stealth turn-ins.'
        end
        ImGui.Spacing()
        if #warnings == 0 then
            wrappedTextColor(UI.good, 'Route readiness: all remaining platinum, bag-slot, spell, and skill checks passed.')
        else
            for _, w in ipairs(warnings) do wrappedTextColor(UI.warn, w) end
        end
    end
end

function drawEpicJournal(farm, class, locked)
    local history = farm:history(class)
    if #history == 0 then ImGui.TextDisabled('No recorded actions.'); return end
    for index = #history, math.max(1, #history - 19), -1 do
        local row = history[index]
        ImGui.PushID(index)
        wrappedText(string.format('Step %d  /  %s  /  %s', row.step, row.kind, row.status))
        wrappedTextColor(UI.muted, row.label)
        if not locked and (row.status == 'pending' or row.status == 'submitted') then
            if ImGui.Button('Clear retry hold') then
                row.status = 'reviewed'
                state.epicActionRetryAt = 0
                markConfigDirty()
            end
        end
        ImGui.PopID()
    end
end

function drawDroidBotEpicClass(class)
    local farm = DROID_EPIC_FARM
    local step, route, index = farm:step(class)
    if not route then return end
    local returning = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    local locked = config.huntEnabled or returning
    local active = config.ratQuestEpicRoute == class
    local count = #route.steps
    local progress = math.min(index - 1, count)
    wrappedTextColor(active and UI.accent or UI.muted, route.title or route.reward)
    ImGui.ProgressBar(progress / math.max(1, count), ImVec2(-1, 7), '')
    if step then
        ImGui.TextDisabled(string.format('Saved step %d of %d', index, count))
        wrappedTextColor(UI.accent, step[1])
        wrappedText(step[2])
        if step[3] then wrappedText('Targets: ' .. table.concat(step[3], ', ')) end
        if step.placeholders then wrappedTextColor(UI.muted, 'Placeholders: ' .. table.concat(step.placeholders, ', ')) end
    else
        wrappedTextColor(UI.good, 'Quest complete')
    end
    if active and locked then
        local reason = (returning and DROID_RATQUEST_RETURN.status)
            or state.epicActionStatus
            or farm:hold()
            or state.huntStatus
        if reason then wrappedTextColor(UI.warn, reason) end
    end
    if step and ImGui.CollapsingHeader('Preflight / dry run') then drawEpicPreflight(step, farm, class) end
    if ImGui.CollapsingHeader('Action history') then drawEpicJournal(farm, class, locked) end
    local notice = state.epicResumeNotice and state.epicResumeNotice[class]
    if notice then wrappedTextColor(UI.muted, notice) end

    ImGui.Spacing()
    if locked then ImGui.BeginDisabled() end
    if ImGui.Button('Resume quest') and not locked then
        local resume = applyEpicResumeForClass(class) or index
        local continuing = config.ratQuestEpicRoute == class and config.ratQuestEpicRewardBaseline >= 0
        config.ratQuestEpicRoute = track(class, config.ratQuestEpicRoute)
        if not continuing then
            config.ratQuestEpicRewardBaseline = (farm.rewardCount and farm:rewardCount(route) or farm:itemCount(route.reward)) or -1
        end
        state.huntRouteProbe, state.epicTravelError = nil, nil
        if resume <= count then startDroidBotEpicFarm() end
    end
    sameLineIfRoom(110)
    if ImGui.Button('Add to queue') and not locked and farm:enqueue(class) then markConfigDirty() end
    ImGui.Spacing()
    if ImGui.BeginCombo('Set checkpoint', step and string.format('%02d  %s', index, step[1]) or 'Complete') then
        for i, entry in ipairs(route.steps) do
            local _, clicked = ImGui.Selectable(string.format('%02d  %s##epic_step_%d', i, entry[1], i), i == index)
            if clicked and not locked then
                config.ratQuestEpicSteps[class] = track(i, index)
                state.huntRouteProbe, state.epicTravelError = nil, nil
                if state.epicResumeNotice then state.epicResumeNotice[class] = nil end
                break
            end
        end
        ImGui.EndCombo()
    end
    if step and ImGui.Button(index < count and 'Mark step done' or 'Mark quest complete') and not locked then
        config.ratQuestEpicSteps[class] = track(index + 1, index)
        state.huntRouteProbe, state.epicTravelError = nil, nil
        if state.epicResumeNotice then state.epicResumeNotice[class] = nil end
    end
    if locked then ImGui.EndDisabled() end
end

local EPIC_CLASS_SHORT_NAMES = {
    WAR = 'warrior', CLR = 'cleric', PAL = 'paladin', RNG = 'ranger',
    SHD = 'shadowknight', DRU = 'druid', MNK = 'monk', BRD = 'bard',
    ROG = 'rogue', SHM = 'shaman', NEC = 'necromancer', WIZ = 'wizard',
    MAG = 'magician', ENC = 'enchanter', BST = 'beastlord', BER = 'berserker',
}

function currentDroidBotEpicClasses()
    local server = tostring(safeCall(function() return mq.TLO.EverQuest.Server() end, '')):lower()
    if server ~= 'ratquest' then
        local class = trim(safeCall(function() return mq.TLO.Me.Class.Name() end, '') or ''):lower():gsub('%s+', '')
        return class ~= '' and {class} or {}
    end

    local function parse(label)
        if type(label) ~= 'string' then return end
        local classes, seen = {}, {}
        for token in label:gmatch('[^/]+') do
            local class = EPIC_CLASS_SHORT_NAMES[trim(token):upper()]
            if not class or seen[class] then return end
            classes[#classes + 1] = class
            seen[class] = true
        end
        if #classes > 0 and #classes <= 4 then return classes end
    end

    -- RatQuest puts its real class list in the client title. The standard class
    -- field may report a compatibility class such as Bard.
    local title = safeCall(function() return mq.TLO.EverQuest.WinTitle() end, '')
    local classes = parse(tostring(title):match('%[([^%[%]]+)%]%s*$'))
    if classes then return classes end
    return parse(safeCall(function()
        local inventory = mq.TLO.Window('InventoryWindow')
        if inventory.Open() then return inventory.Child('IW_ClassAbbr').Text() end
    end, nil)) or {}
end

function drawDroidBotEpicQueue()
    local farm = DROID_EPIC_FARM
    local queue = config.ratQuestEpicQueue
    local locked = config.huntEnabled or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
    config.epicAutoLootQuestItems = track(ImGui.Checkbox('Auto-loot Epic quest drops from corpses##epicautoloot',
        config.epicAutoLootQuestItems ~= false), config.epicAutoLootQuestItems ~= false)
    config.epicAutoClearCursor = track(ImGui.Checkbox('Auto-pocket stray cursor items while farming##epicclearcursor',
        config.epicAutoClearCursor ~= false), config.epicAutoClearCursor ~= false)
    ImGui.Spacing()

    if locked then ImGui.BeginDisabled() end
    local currentClasses = currentDroidBotEpicClasses()
    if #currentClasses == 0 then ImGui.TextDisabled('Current classes unavailable.') end
    for _, class in ipairs(currentClasses) do
        if farm.routes[class] then
            local label = 'Add ' .. epicFormatClassLabel(class)
            if ImGui.Button(label) and not locked then
                if farm:enqueue(class) then markConfigDirty() end
            end
            sameLineIfRoom(130)
        end
    end
    if #queue > 0 and ImGui.Button('Clear Queue') and not locked then
        config.ratQuestEpicQueue = {}
        config.ratQuestEpicRewardBaseline = -1
        markConfigDirty()
        queue = config.ratQuestEpicQueue
    end

    if #queue == 0 then
        ImGui.Spacing()
        wrappedText('Queue any combination of class Epic 1.0 quests from their class tabs, then click Start epic queue for unattended overnight completion.')
        if locked then ImGui.EndDisabled() end
        return
    end

    ImGui.Spacing()
    local remove, moveFrom, moveTo
    local count = #queue
    for index, class in ipairs(queue) do
        local route = farm.routes[class]
        ImGui.PushID(index)
        ImGui.Text(string.format('%d. %s', index, route and route.title or epicFormatClassLabel(class)))
        ImGui.SameLine()
        if index <= 1 then ImGui.BeginDisabled() end
        if ImGui.Button('^', 22, 0) and not locked and index > 1 then moveFrom, moveTo = index, index - 1 end
        if index <= 1 then ImGui.EndDisabled() end
        ImGui.SameLine()
        if index >= count then ImGui.BeginDisabled() end
        if ImGui.Button('v', 22, 0) and not locked and index < count then moveFrom, moveTo = index, index + 1 end
        if index >= count then ImGui.EndDisabled() end
        ImGui.SameLine()
        if ImGui.Button('Remove') and not locked then remove = index end
        ImGui.PopID()
    end
    if moveFrom and moveTo then
        swapListRows(queue, moveFrom, moveTo)
        if moveFrom == 1 or moveTo == 1 then config.ratQuestEpicRewardBaseline = -1 end
    elseif remove then
        table.remove(queue, remove)
        if remove == 1 then config.ratQuestEpicRewardBaseline = -1 end
        markConfigDirty()
    end
    ImGui.Spacing()
    if #queue > 0 and ImGui.Button('Start epic queue') and not locked then
        local resuming = queue[1] == config.ratQuestEpicRoute and config.ratQuestEpicRewardBaseline >= 0
        if resuming or farm:selectQueueHead() then
            applyEpicResumeForClass(config.ratQuestEpicRoute)
            markConfigDirty()
            state.huntRouteProbe, state.epicTravelError = nil, nil
            startDroidBotEpicFarm()
        end
    end
    if locked then ImGui.EndDisabled() end
end

function drawDroidBotEpicTravel()
    local status = state.epicTravelError
    local returning = DROID_RATQUEST_RETURN
    if returning and returning.trip and returning.trip.travel then
        wrappedText(returning.status)
        if ImGui.Button('Cancel travel') then returning:cancel('Epic travel cancelled.') end
    elseif status then
        wrappedTextColor(UI.warn, status)
        if ImGui.Button('Clear travel error') then state.epicTravelError = nil end
    end
    local old = config.ratQuestEpicBazaarCommand
    local command = settingsInputText('Bazaar travel command', 'epic_bazaar_command', old, 128)
    if command ~= old then
        config.ratQuestEpicBazaarCommand = track(command, old)
        state.epicTravelError = nil
    end
    wrappedText('Uses Bazaar and Back (/alt act 331) when the command field is blank.')
    if state.epicBazaarWait and not status then wrappedText(state.epicBazaarWait) end
end

function drawDroidBotEpicFarm()
    local pages = {}
    local farm = DROID_EPIC_FARM
    pages[#pages + 1] = {label = string.format('Queue (%d)', #(config.ratQuestEpicQueue or {})), draw = drawDroidBotEpicQueue}
    pages[#pages + 1] = {label = 'Travel', draw = drawDroidBotEpicTravel}
    for _, class in ipairs(farm.classes) do
        if farm:routeEnabled(class) then
            pages[#pages + 1] = {label = epicFormatClassLabel(class), draw = function() drawDroidBotEpicClass(class) end}
        end
    end
    drawDroidBotSection('epic_farm_section', pages)
end

function pulseDroidBotEpicFarm()
    if not state.epicFarmActive or not DROID_EPIC_FARM or not config.ratQuestEpicEnabled or config.ratQuestEpicRoute == ''
        or not config.huntEnabled or state.huntPullsPaused or state.bagVendorBusy or state.pendingNavRoute or navigationActive()
        or mq.TLO.Me.Zoning() or mq.TLO.Me.Combat() or isCasting() or healIsPending()
        or not cooldownElapsed('epic_progress', 1) or next(huntAggroIds()) then return end

    epicAutoClearCursor()
    if checkEpicQuestLoot() then return end

    local previousClass = config.ratQuestEpicRoute
    local previousStep = config.ratQuestEpicSteps[previousClass]
    local result = DROID_EPIC_FARM:pulse()
    if result then
        local history = DROID_EPIC_FARM:history(previousClass)
        for _, row in ipairs(history) do
            if row.step == (previousStep or 1) and (row.status == 'pending' or row.status == 'submitted') then
                row.status = 'progress observed'
            end
        end
        state.huntRouteProbe = nil
        state.epicTravelError = nil
        state.epicActionStatus = nil
        state.epicActionRetryAt = 0
        if result == 'advanced' then
            applyEpicResumeForClass(config.ratQuestEpicRoute)
            echoStatus('success', 'Epic reward received! Advancing queue to %s.', epicFormatClassLabel(config.ratQuestEpicRoute))
        end
        markConfigDirty()
        if result == 'finished' then stopHealthWatchMode('Epic reward received. Queue stopped.') end
        return
    end

    local controller = DROID_RATQUEST_RETURN
    if controller and not controller.trip and not state.epicTravelError and not navigationPaused() then
        local destination = DROID_EPIC_FARM:destination()
        if destination then
            state.epicActionStatus = nil
            local command = trim(config.ratQuestEpicBazaarCommand)
            if command == '' then command = '/alt act 331' end
            if command:sub(1, 1) ~= '/' or command:find('[%c]') then command = '' end
            local usesBazaarAA = command:lower():match('^/alt%s+act%s+331$')
                or command:lower():match('^/alt%s+activate%s+331$')
            local started, reason, waiting = controller:beginTravel(destination, function(arrived, message)
                if arrived then
                    state.epicArrivalZone = currentZoneKey()
                    state.huntStartZoneId = tonumber(mq.TLO.Zone.ID())
                else
                    state.epicTravelError = message
                    state.epicActionStatus = message
                end
            end, command, usesBazaarAA and function()
                local remaining = bagVendorAACooldownRemaining()
                if remaining > 0 then return string.format('Bazaar and Back ready in %ds.', remaining) end
                if bazaarAABlocked() then
                    return 'Waiting for Bazaar and Back to become ready.'
                end
                state.bagVendorLastAAUse = os.time()
            end or nil)
            state.epicBazaarWait = waiting and reason or nil
            if started then
                discardQueuedHuntActions()
                state.huntRouteProbe = nil
                return
            elseif reason then
                if not waiting then state.epicTravelError = reason end
                state.huntStatus = reason
                return
            end
        end
    end

    -- When inside the active step's zone, run automated Epic interactions (combines, purchases, ground spawns, pickpocketing, turn-ins, dialogues, camps).
    if DROID_EPIC_FARM.pendingAction and not state.epicActionQueued and not state.epicLootQueued
        and mq.gettime() >= (state.epicActionRetryAt or 0) then
        local actionSpec, waitNotice = DROID_EPIC_FARM:pendingAction()
        if actionSpec then
            state.epicActionQueued = true
            queueAction({type = 'epicaction', spec = actionSpec, name = actionSpec.kind})
        elseif waitNotice then
            state.epicActionStatus = waitNotice
        end
    end
end

local AA_CATEGORIES = {'General', 'Archetype', 'Class', 'Special'}
local AA_FALLBACK_ORDER = {3, 2, 1, 4}

function readAASpendingCatalog(window)
    local catalog, hasRows = {}, false
    for index in ipairs(AA_CATEGORIES) do
        local list = window.Child('List' .. index)
        local count = tonumber(safeCall(function() return list.Items() end, nil)) or 0
        local rows = {}
        for row = 1, count do
            local function cell(column)
                return safeCall(function() return list.List(row .. ',' .. column)() end, nil)
            end
            local title = cell(1)
            if type(title) == 'string' and title ~= '' and title ~= 'NULL' then
                rows[#rows + 1] = {title = title, rank = cell(2), cost = tonumber(cell(3)), category = cell(4), tab = index, row = row}
                hasRows = true
            end
        end
        catalog[index] = rows
    end
    return catalog, hasRows
end

-- Current and max rank. The AA window list can lag behind purchases, so the
-- higher of its rank and the character's own rank wins.
function aaRank(row)
    local rank, maxRank = tostring(row.rank):match('^%s*(%d+)%s*/%s*(%d+)')
    rank, maxRank = tonumber(rank), tonumber(maxRank)
    local owned = tonumber(safeCall(function() return mq.TLO.Me.AltAbility(row.title).Rank() end, nil))
    if owned and (not rank or owned > rank) then rank = owned end
    return rank, maxRank
end

local function aaReached(row, target)
    local rank, maxRank = aaRank(row)
    if not rank then return false end
    if target and rank >= target then return true end
    return maxRank ~= nil and rank >= maxRank
end

local function aaRowsByTitle(catalog)
    local byTitle = {}
    for _, index in ipairs(AA_FALLBACK_ORDER) do
        for _, row in ipairs(catalog[index] or {}) do
            byTitle[row.title] = byTitle[row.title] or row
        end
    end
    return byTitle
end

-- Drops queued abilities that reached their limit. The limit itself is kept so
-- fallback spending does not go past it.
function pruneAASpendOrder(catalog, order, targets)
    local byTitle, removed = aaRowsByTitle(catalog), {}
    for index = #order, 1, -1 do
        local row = byTitle[order[index]]
        if row and aaReached(row, targets[row.title]) then
            removed[#removed + 1] = table.remove(order, index)
        end
    end
    return removed
end

-- The queue is strict: nothing else is bought while its first open entry has to
-- wait. Only an ability the game will not train at all is passed over.
function findTrainableAA(catalog, banked, rejected, order, allowFallback, targets)
    targets = targets or {}
    local byTitle = aaRowsByTitle(catalog)

    local function reachedLimit(row)
        return aaReached(row, targets[row.title])
    end

    local function affordable(row)
        return row.cost and row.cost > 0 and row.cost <= banked and not reachedLimit(row) and not rejected[row.title]
    end

    local checked = {}
    for _, title in ipairs(order) do
        local row = byTitle[title]
        if not row then return nil, 'Waiting for ' .. title .. ' to appear in the AA list.' end
        if not reachedLimit(row) then
            if affordable(row) then return row end
            if rejected[title] then return nil, 'Could not train ' .. title .. '. Retrying it in 60 seconds.' end
            if row.cost and row.cost > banked then
                return nil, string.format('Waiting for %d AA to train %s.', row.cost, title)
            end
            return nil, 'Waiting for ' .. title .. ' to become trainable.'
        end
        checked[title] = true
    end
    if not allowFallback then return end
    for _, index in ipairs(AA_FALLBACK_ORDER) do
        for _, row in ipairs(catalog[index]) do
            if not checked[row.title] and affordable(row) then return row end
        end
    end
end

function pulseAASpendingCatalog(now)
    local request = state.aaCatalogRequest
    if not request or now < (request.readAt or 0) then return end
    local window = mq.TLO.Window('AAWindow')
    local catalog, hasRows = readAASpendingCatalog(window)
    if not hasRows and request.open and not request.opened
        and safeCall(function() return window.Open() end, false) ~= true then
        request.opened, request.readAt = true, now + 750
        mq.cmd('/windowstate AAWindow open')
        return
    end
    if request.opened then mq.cmd('/windowstate AAWindow close') end
    state.aaCatalogRequest = nil
    if hasRows then state.aaCatalog = catalog end
    state.aaCatalogStatus = not hasRows and 'AA list unavailable. Open the in-game AA window and refresh.' or nil
end

function pulseAutoAASpend(now)
    if state.configLoaded then pulseAASpendingCatalog(now) end
    if state.aaCatalogRequest then return end
    if not state.configLoaded or not config.autoAASpend then
        if state.aaSpending and state.aaSpending.openedWindow then mq.cmd('/windowstate AAWindow close') end
        state.aaSpending = nil
        return
    end
    local spend = state.aaSpending
    if not spend then
        spend = {nextCheck = 0, status = 'Watching your banked AA points.', rejected = {}}
        state.aaSpending = spend
    end
    if now < spend.nextCheck then return end
    spend.nextCheck = now + 1000

    local me = mq.TLO.Me
    local banked = tonumber(safeCall(function() return me.AAPoints() end, nil))
    if not banked then return end
    local threshold = math.max(1, math.min(199, tonumber(config.aaSpendThreshold) or 175))
    local spent = tonumber(safeCall(function() return me.AAPointsSpent() end, nil))
    if spend.pending then
        local previous = spend.pending
        spend.pending = nil
        if (spent and previous.spent and spent > previous.spent) or banked < previous.banked then
            spend.status = 'AA purchase confirmed.'
            if state.aaCatalog then state.aaCatalogRequest = {} end
            spend.rejected = {}
        else
            spend.rejected[previous.title] = true
        end
    end
    config.aaSpendOrder, config.aaSpendTargets = config.aaSpendOrder or {}, config.aaSpendTargets or {}
    local order = config.aaSpendOrder
    local function prune(catalog)
        for _, title in ipairs(pruneAASpendOrder(catalog, order, config.aaSpendTargets)) do
            echoStatus('success', '%s reached its spend limit. Removed from the queue.', title)
            markConfigDirty()
        end
    end
    if state.aaCatalog then prune(state.aaCatalog) end
    local allowFallback = banked >= threshold
    if not allowFallback and (#order == 0 or banked <= 0) then
        if spend.openedWindow then mq.cmd('/windowstate AAWindow close'); spend.openedWindow = nil end
        spend.rejected = {}
        spend.status = string.format('%d AA banked. Fallback spending starts at %d.', banked, threshold)
        return
    end
    local window = mq.TLO.Window('AAWindow')
    local catalog, foundRows = readAASpendingCatalog(window)
    if foundRows then state.aaCatalog = catalog; prune(catalog) end
    local candidate, queueWait = findTrainableAA(catalog, banked, spend.rejected, order, allowFallback,
        config.aaSpendTargets)
    local windowOpen = safeCall(function() return window.Open() end, false) == true
    if (candidate or not foundRows) and not windowOpen and not spend.openedWindow then
        spend.openedWindow = true
        spend.status = 'Opening the in-game AA window.'
        mq.cmd('/windowstate AAWindow open')
        return
    end
    if not candidate or not windowOpen then
        if spend.openedWindow then mq.cmd('/windowstate AAWindow close'); spend.openedWindow = nil end
        if foundRows and queueWait then
            spend.status = queueWait
            if next(spend.rejected) then
                spend.nextCheck = now + 60000
                spend.rejected = {}
            end
            return
        end
        if foundRows and not candidate and not allowFallback and next(spend.rejected) == nil then
            spend.status = 'Waiting for an affordable queued AA.'
            return
        end
        spend.status = candidate and 'Could not open the in-game AA window. Retrying in 60 seconds.'
            or foundRows and 'No eligible AA purchase found. Retrying in 60 seconds.'
            or 'Could not read the AA list. Retrying in 60 seconds.'
        spend.nextCheck = now + 60000
        spend.rejected = {}
        echoStatus('warn', '%s', spend.status)
        return
    end

    local tabs = window.Child('Subwindows')
    if tonumber(safeCall(function() return tabs.CurrentTabIndex() end, nil)) ~= candidate.tab then
        if spend.requestedTab == candidate.tab then
            spend.requestedTab = nil
            spend.rejected[candidate.title] = true
        else
            spend.requestedTab = candidate.tab
            mq.cmdf('/notify AAWindow Subwindows tabselect %d', candidate.tab)
        end
        return
    end
    spend.requestedTab = nil
    local list = window.Child('List' .. candidate.tab)
    if tonumber(safeCall(function() return list.SelectedIndex() end, nil)) ~= candidate.row then
        local selection = candidate.tab .. ':' .. candidate.row .. ':' .. candidate.title
        if spend.requestedSelection == selection then
            spend.rejected[candidate.title] = true
            spend.requestedSelection = nil
        else
            spend.requestedSelection = selection
            mq.cmdf('/notify AAWindow List%d listselect %d', candidate.tab, candidate.row)
        end
        return
    end
    spend.requestedSelection = nil
    if safeCall(function() return list.List(candidate.row .. ',1')() end, nil) ~= candidate.title then return end
    if safeCall(function() return window.Child('TrainButton').Enabled() end, false) ~= true then
        spend.rejected[candidate.title] = 'unavailable'
        spend.status = candidate.title .. ' is unavailable to train.'
        return
    end
    local trainAll = window.Child('TrainAllButton')
    if safeCall(function() return trainAll.Checked() end, false) == true then
        mq.cmd('/notify AAWindow TrainAllButton leftmouseup')
        return
    end
    if safeCall(function() return mq.TLO.Window('ConfirmationDialogBox').Open() end, false) == true then
        spend.status = 'Waiting for the open confirmation dialog.'
        return
    end

    spend.pending = {banked = banked, spent = spent, title = candidate.title}
    spend.nextCheck = now + 3000
    spend.status = 'Confirming purchase of ' .. candidate.title .. '.'
    mq.cmd('/notify AAWindow TrainButton leftmouseup')
end

function pulseAASpendingSafely(now)
    if now < (state.aaErrorRetryAt or 0) then return end
    local ok, err = xpcall(function() pulseAutoAASpend(now) end, debug.traceback)
    if ok then return end

    local spend, request = state.aaSpending, state.aaCatalogRequest
    if (spend and spend.openedWindow) or (request and request.opened) then
        pcall(mq.cmd, '/windowstate AAWindow close')
    end
    state.aaCatalogRequest = nil
    state.aaErrorRetryAt = now + 60000
    state.aaSpending = {nextCheck = state.aaErrorRetryAt, rejected = {},
        status = 'AA spending failed. Retrying in 60 seconds.'}
    echoStatus('warn', 'AA spending failed. Hunt can continue. %s', tostring(err))
end

function drawAASpendingTable(rows)
    if not rows or #rows == 0 then
        ImGui.TextDisabled('No abilities listed.')
        return
    end
    local flags = ImGuiTableFlags.RowBg + ImGuiTableFlags.ScrollY + ImGuiTableFlags.BordersInnerH
    if not ImGui.BeginTable('##aaAbilities', 4, flags, 0, 205) then return end
    ImGui.TableSetupColumn('Ability', ImGuiTableColumnFlags.WidthStretch)
    ImGui.TableSetupColumn('Rank', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 3)
    ImGui.TableSetupColumn('Cost', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 2.5)
    ImGui.TableSetupColumn('Category', ImGuiTableColumnFlags.WidthStretch)
    ImGui.TableSetupScrollFreeze(0, 1)
    ImGui.TableHeadersRow()
    for index, row in ipairs(rows) do
        ImGui.TableNextRow()
        ImGui.TableSetColumnIndex(0)
        ImGui.PushID(index)
        if ImGui.Selectable(row.title, state.selectedSpendAA == row.title) then
            state.selectedSpendAA = row.title
        end
        ImGui.PopID()
        ImGui.TableSetColumnIndex(1)
        ImGui.TextUnformatted(tostring(row.rank or ''))
        ImGui.TableSetColumnIndex(2)
        ImGui.TextUnformatted(tostring(row.cost or ''))
        ImGui.TableSetColumnIndex(3)
        ImGui.TextUnformatted(tostring(row.category or ''))
    end
    ImGui.EndTable()
end

local function aaSpendOrderContains(order, title)
    for _, entry in ipairs(order) do
        if entry == title then return true end
    end
    return false
end

function drawAASpendingOrder()
    local order = config.aaSpendOrder
    ImGui.TextUnformatted('Spend order')
    local selected = state.selectedSpendAA
    if selected and not aaSpendOrderContains(order, selected) and ImGui.Button('Add ' .. selected) then
        order[#order + 1] = selected
        config.aaSpendTargets[selected] = nil
        markConfigDirty()
        if state.aaSpending and not state.aaSpending.pending then state.aaSpending.nextCheck = 0 end
    end
    if #order == 0 then ImGui.TextDisabled('Select an ability above to put it first.'); return end
    local targets = config.aaSpendTargets
    local byTitle = aaRowsByTitle(state.aaCatalog or {})
    local height = math.min(5, #order) * (ImGui.GetFrameHeightWithSpacing() + 4) + 6
        + ImGui.GetFrameHeightWithSpacing()
    local flags = ImGuiTableFlags.RowBg + ImGuiTableFlags.ScrollY
    if not ImGui.BeginTable('##aaSpendOrder', 4, flags, 0, height) then return end
    local buttonWidth = ImGui.GetFrameHeight()
    ImGui.TableSetupColumn('Ability', ImGuiTableColumnFlags.WidthStretch)
    ImGui.TableSetupColumn('Buy up to rank', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 8)
    ImGui.TableSetupColumn('Order', ImGuiTableColumnFlags.WidthFixed, buttonWidth * 2 + 8)
    ImGui.TableSetupColumn('##remove', ImGuiTableColumnFlags.WidthFixed, buttonWidth)
    ImGui.TableHeadersRow()
    for index, title in ipairs(order) do
        ImGui.PushID(index)
        ImGui.TableNextRow()
        ImGui.TableSetColumnIndex(0)
        ImGui.AlignTextToFramePadding()
        ImGui.TextWrapped(title)
        ImGui.TableSetColumnIndex(1)
        local rank, maxRank
        if byTitle[title] then rank, maxRank = aaRank(byTitle[title]) end
        if maxRank then
            local current = math.min(targets[title] or maxRank, maxRank)
            ImGui.SetNextItemWidth(ImGui.GetFontSize() * 8)
            local value = tonumber((ImGui.InputInt('##target', current, 1, 5))) or current
            value = math.max(math.min((rank or 0) + 1, maxRank), math.min(maxRank, math.floor(value)))
            if value ~= current then
                targets[title] = value < maxRank and value or nil
                markConfigDirty()
                if state.aaSpending and not state.aaSpending.pending then state.aaSpending.nextCheck = 0 end
            end
        else
            ImGui.TextDisabled('Max')
        end
        ImGui.TableSetColumnIndex(2)
        local move
        ImGui.BeginDisabled(index == 1)
        if ImGui.ArrowButton('##up', ImGuiDir.Up) then move = index - 1 end
        ImGui.EndDisabled()
        ImGui.SameLine(0, 4)
        ImGui.BeginDisabled(index == #order)
        if ImGui.ArrowButton('##down', ImGuiDir.Down) then move = index + 1 end
        ImGui.EndDisabled()
        ImGui.TableSetColumnIndex(3)
        ImGui.PushStyleColor(ImGuiCol.Text, 1, 0.36, 0.36, 1)
        local remove = ImGui.Button('X##remove', ImVec2(buttonWidth, 0))
        ImGui.PopStyleColor()
        ImGui.PopID()
        if move or remove then
            if remove then targets[table.remove(order, index)] = nil else order[index], order[move] = order[move], order[index] end
            markConfigDirty()
            if state.aaSpending and not state.aaSpending.pending then state.aaSpending.nextCheck = 0 end
            break
        end
    end
    ImGui.EndTable()
end

function drawAASpendingTab()
    if not state.aaCatalog and not state.aaCatalogStatus and not state.aaCatalogRequest then
        state.aaCatalogRequest = {open = true}
    end
    config.aaSpendOrder, config.aaSpendTargets = config.aaSpendOrder or {}, config.aaSpendTargets or {}
    local banked = getAAPointsForMetrics()
    ImGui.TextUnformatted(string.format('Banked AA  %s', tostring(banked or '--')))
    ImGui.SameLine()
    if ImGui.Button('Refresh abilities') and not state.aaCatalogRequest then
        state.aaCatalogRequest = {open = true}
    end
    config.autoAASpend = track(ImGui.Checkbox('Automatically spend AA points', config.autoAASpend), config.autoAASpend)
    config.aaSpendThreshold = track(settingsSliderInt('Fallback threshold', 'aaspendingthreshold',
        config.aaSpendThreshold, 1, 199), config.aaSpendThreshold)
    if state.aaCatalogRequest then
        ImGui.TextDisabled('Reading abilities...')
    elseif state.aaCatalogStatus then
        wrappedText(state.aaCatalogStatus)
    end
    if state.aaSpending then wrappedText(state.aaSpending.status) end

    local pages = {}
    for index, label in ipairs(AA_CATEGORIES) do
        pages[index] = {label = label, draw = function()
            drawAASpendingTable(state.aaCatalog and state.aaCatalog[index])
        end}
    end
    drawDroidBotSection('aa_spending', pages)
    drawAASpendingOrder()
    wrappedText('Queued AAs buy strictly in order: DroidBot saves for the first one, and removes it at its rank limit. With nothing left to buy in the queue, it spends at the fallback threshold in Class, Archetype, General, then Special.')
end

function drawAboutTab()
    ImGui.TextUnformatted(APP_TITLE)
    wrappedText('A MacroQuest Lua script for hunting, group assist, pet management, and AA spending.')
    wrappedText('On RatQuest, optional modules add Mythic expeditions, Epic 1.0 quests, and waystone tracking.')
    ImGui.TextDisabled('In-game commands  /droidbot help')
    ImGui.Spacing()
    ImGui.Separator()
    ImGui.Spacing()
    if collapsible('Appearance', true) then
        ImGui.TextDisabled('Theme')
        config.uiTheme = track(drawDroidBotThemePicker(config.uiTheme), config.uiTheme)
        ImGui.Spacing()
        config.uiOpacity = track(settingsSliderInt('Window opacity %', 'hwopacity', config.uiOpacity, 35, 100), config.uiOpacity)
    end

    ImGui.TextUnformatted('Software Updates')
    if state.scriptUpdater then
        wrappedText('Automatic checks notify you when an update is available. Restart DroidBot after installing an update.')
        state.scriptUpdater.draw(mq, ImGui, 'DroidBot')
    else
        ImGui.TextDisabled('The updater is unavailable.')
    end
end

function drawPresetsTab()
    wrappedTextColored(0.65, 0.65, 0.65, 1.0,
        'Save reusable named presets or copy settings from another character on this server. Active modes pause before loading.')
    state.presetSaveName = settingsInputText('Save preset as', 'preset_save_name', state.presetSaveName or '', 48)
    local canSavePreset = trim(state.presetSaveName or '') ~= ''
    if not canSavePreset then ImGui.BeginDisabled() end
    if ImGui.Button('Save Preset') and canSavePreset then
        local ok, msg = saveConfigPreset(state.presetSaveName)
        echoStatus(ok and 'success' or 'warn', '%s', msg)
        if ok then state.selectedPresetName = trim(state.presetSaveName) end
    end
    if not canSavePreset then ImGui.EndDisabled() end

    local presets = listConfigPresets()
    if #presets > 0 then
        local selectedPreset = state.selectedPresetName
        local hasSelected = false
        for _, p in ipairs(presets) do
            if p == selectedPreset then hasSelected = true; break end
        end
        if not hasSelected then
            selectedPreset = presets[1]
            state.selectedPresetName = selectedPreset
        end
        ImGui.Spacing()
        drawDroidBotField('Saved presets')
        if ImGui.BeginCombo('##preset_select', selectedPreset) then
            for _, p in ipairs(presets) do
                local isSel = (p == selectedPreset)
                if ImGui.Selectable(p, isSel) then
                    selectedPreset = p
                    state.selectedPresetName = p
                end
                if isSel then ImGui.SetItemDefaultFocus() end
            end
            ImGui.EndCombo()
        end
        if ImGui.Button('Load Preset') then
            local ok, msg = loadConfigPreset(selectedPreset)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
        end
        ImGui.SameLine()
        if ImGui.Button('Delete Preset') then
            local ok, msg = deleteConfigPreset(selectedPreset)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
            if ok then state.selectedPresetName = nil end
        end
    else
        ImGui.TextDisabled('No named presets saved yet.')
    end

    ImGui.Separator()
    state.importCharacterName = settingsInputText('Copy from character name', 'import_char_name', state.importCharacterName or '', 48)
    local canImportChar = trim(state.importCharacterName or '') ~= ''
    if not canImportChar then ImGui.BeginDisabled() end
    if ImGui.Button('Copy Character Profile') and canImportChar then
        local ok, msg = importCharacterProfile(state.importCharacterName)
        echoStatus(ok and 'success' or 'warn', '%s', msg)
    end
    if not canImportChar then ImGui.EndDisabled() end
end

function drawSettingsTab(pages)
    drawDroidBotSection('settings_section', {
        {label = 'Modules & Sidebar', draw = function()
            if state.ratQuestModules or DROID_RATQUEST_RETURN or DROID_EPIC_FARM or DROID_WAYSTONES then
                ImGui.TextDisabled('RatQuest modules')
                drawDroidBotRatQuestModules()
                ImGui.Spacing()
            end
            ImGui.TextDisabled('Visible tabs')
            config.uiHiddenSidebarTabs = config.uiHiddenSidebarTabs or {}
            local hidden = config.uiHiddenSidebarTabs
            for _, page in ipairs(pages or {}) do
                local shown = not hidden[page.label]
                if ImGui.Checkbox(page.label .. '##sidebar_visible_' .. page.label, shown) ~= shown then
                    hidden[page.label] = shown and true or nil
                    markConfigDirty()
                end
            end
            wrappedText('Use /droidbot menu reset to show all tabs again.')
        end},
        {label = 'Window', draw = function()
            config.uiLockWindow = track(ImGui.Checkbox('Lock window position and size##hwlock', config.uiLockWindow), config.uiLockWindow)
            config.uiStartMinimized = track(ImGui.Checkbox('Start in Mini mode##hwstartmini', config.uiStartMinimized), config.uiStartMinimized)
        end},
        {label = 'Casting', draw = function()
            config.ratQuestCastWhileMoving = track(ImGui.Checkbox('Allow casting while moving (RatQuest)', config.ratQuestCastWhileMoving), config.ratQuestCastWhileMoving)
            config.checkIntervalMs = track(ImGui.SliderInt('Scan rate (ms)', config.checkIntervalMs, 100, 2000), config.checkIntervalMs)
            config.castTimeoutMs   = track(ImGui.SliderInt('Cast timeout (ms)', config.castTimeoutMs, 5000, 60000), config.castTimeoutMs)
        end},
        {label = 'Logs & Alerts', draw = function()
            config.sessionLogEnabled = track(ImGui.Checkbox('Write session log##sessionlog', config.sessionLogEnabled), config.sessionLogEnabled)
            config.beepOnUnexpectedStop = track(ImGui.Checkbox('Beep when automation stops unexpectedly##stopbeep', config.beepOnUnexpectedStop), config.beepOnUnexpectedStop)
            wrappedText(droidBotSessionLogPath())
        end},
        {label = 'Movement', draw = function()
            drawMovementModeCombo('Movement engine##settingsmovementengine')
            if DROID_RATQUEST_RETURN then
                config.ratQuestCrawlRecoveryAttempts = track(ImGui.SliderInt('Crawl recovery attempts without a kill',
                    config.ratQuestCrawlRecoveryAttempts, 1, 10), config.ratQuestCrawlRecoveryAttempts)
                config.ratQuestStuckRecoveryMinutes = track(ImGui.SliderInt('Bazaar and Back after stuck (minutes)',
                    config.ratQuestStuckRecoveryMinutes, 1, 60), config.ratQuestStuckRecoveryMinutes)
            end
            wrappedTextColored(0.65, 0.65, 0.65, 1.0,
                'Global movement engine for hunting, assist catch-up, vendor travel, and follower relay. Rwarp is disabled.')

            config.navStopDistance = track(settingsSliderInt('MQ2Nav stop distance', 'settings_navstopdist', config.navStopDistance, 1, 100), config.navStopDistance)
            config.navTimeoutMs = track(settingsSliderInt('MQ2Nav no-progress timeout (ms)', 'settings_navtimeout', config.navTimeoutMs, 1000, 60000), config.navTimeoutMs)
            config.navStallTimeoutMs = track(settingsSliderInt('MQ2Nav no-movement timeout (0 = off)', 'settings_navstall', config.navStallTimeoutMs, 0, 30000), config.navStallTimeoutMs)
            if state.pendingNavRoute then
                local elapsed = (mq.gettime() - state.pendingNavRoute.startedAt) / 1000
                ImGui.Text(string.format('Navigation active for %.1fs', elapsed))
            elseif state.lastNavResult then
                wrappedText(state.lastNavResult)
            end
            if state.lastNavCommand then wrappedText(state.lastNavCommand) end
            config.navTargetCmdTemplate = track(settingsInputText('MQ2Nav target template', 'settings_navtargettemplate', config.navTargetCmdTemplate, 160), config.navTargetCmdTemplate)
            config.navLocCmdTemplate = track(settingsInputText('MQ2Nav loc template', 'settings_navloctemplate', config.navLocCmdTemplate, 160), config.navLocCmdTemplate)
            config.navStopCmd = track(settingsInputText('MQ2Nav stop command', 'settings_navstopcmd', config.navStopCmd, 96), config.navStopCmd)
            wrappedTextColored(0.60, 0.60, 0.60, 1.0,
                'Placeholders: {id}, {distance}, {x}, {y}, {z}. Commands containing /warp are blocked.')
        end},
        {label = 'MQ2Melee', draw = function()
            config.mq2MeleeCompatEnabled = track(ImGui.Checkbox('Enable MQ2Melee compatibility##mq2meleecompat', config.mq2MeleeCompatEnabled), config.mq2MeleeCompatEnabled)
            config.mq2MeleeSuspendDuringHunt = track(ImGui.Checkbox('Keep MQ2Melee off while hunting##mq2meleehuntsettings', config.mq2MeleeSuspendDuringHunt), config.mq2MeleeSuspendDuringHunt)
            config.mq2MeleeSuspendDuringCasts = track(ImGui.Checkbox('Suspend MQ2Melee during scripted casts/actions##mq2meleecasts', config.mq2MeleeSuspendDuringCasts), config.mq2MeleeSuspendDuringCasts)
            config.mq2MeleeOffCmd = track(settingsInputText('MQ2Melee off command', 'mq2melee_off_cmd', config.mq2MeleeOffCmd, 64), config.mq2MeleeOffCmd)
            config.mq2MeleeOnCmd = track(settingsInputText('MQ2Melee on command', 'mq2melee_on_cmd', config.mq2MeleeOnCmd, 64), config.mq2MeleeOnCmd)
            config.mq2MeleeStickOffCmd = track(settingsInputText('Stick off command', 'mq2melee_stick_off_cmd', config.mq2MeleeStickOffCmd, 64), config.mq2MeleeStickOffCmd)
            config.mq2MeleeCommandDelayMs = track(ImGui.SliderInt('MQ2Melee command delay (ms)', config.mq2MeleeCommandDelayMs, 0, 1000), config.mq2MeleeCommandDelayMs)
            if state.mq2MeleeSuspended then
                wrappedTextColored(0.85, 0.75, 0.15, 1.0, 'MQ2Melee is currently OFF by this script: ' .. tostring(state.mq2MeleeSuspendReason or ''))
                local hold = shouldKeepMQ2MeleeOffForHunt()
                if hold then ImGui.BeginDisabled() end
                if ImGui.Button('Restore MQ2Melee Now') then queueAction({type = 'mq2meleeresume'}) end
                if hold then ImGui.EndDisabled() end
            else
                wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'MQ2Melee is not suspended by this script.')
            end
        end},
        {label = 'RGMercs', draw = function()
            config.rgPauseEnabled = track(ImGui.Checkbox('Pause RGMercs during scripted casts/actions##rgenabled', config.rgPauseEnabled), config.rgPauseEnabled)
            if not config.rgPauseEnabled then ImGui.BeginDisabled() end
            config.rgToggleCmd = track(settingsInputText('RGMercs toggle cmd', 'rg_toggle_cmd', config.rgToggleCmd, 64), config.rgToggleCmd)
            if not config.rgPauseEnabled then ImGui.EndDisabled() end
            wrappedTextColored(0.65, 0.65, 0.65, 1.0, 'Ignored while Hunting is enabled; hunting mode does not pause/resume RGMercs.')
        end},
    })

    ImGui.Spacing()
    if ImGui.Button('Save now') then
        state.dirty = not saveConfig()
    end
    ImGui.SameLine()
    if state.dirty then
        ImGui.TextColored(0.85, 0.75, 0.15, 1.0, 'unsaved changes...')
    else
        ImGui.TextColored(0.4, 0.7, 0.4, 1.0, 'saved')
    end
end

function mythicObjectiveDisplay(status)
    local value = trim(tostring(status or ''))
    local current, required = value:match('^(%d+)%s*/%s*(%d+)$')
    if current and tonumber(required) > 0 then
        local ratio = math.min(1, tonumber(current) / tonumber(required))
        return string.format('%s / %s', current, required), ratio
    end
    if value:lower() == 'done' then return 'Complete', 1 end
    return value ~= '' and value or 'Progress unavailable', nil
end

function mythicCrawlSummary(crawl)
    local named, foes
    local killed, goal = 0, 0
    for _, objective in ipairs(crawl.objectives) do
        if objective.quotaKind == 'named' then
            named = objective.status
        elseif droidBotIsMythicFoeQuota(objective.instruction) then
            foes = objective.status
        elseif objective.names then
            local required = objective.required
            if not required then
                required = 0
                for _ in objective.names:gmatch('[^,]+') do required = required + 1 end
            end
            goal = goal + required
            killed = killed + (objective.done and required or math.min(objective.count or 0, required))
        end
    end
    if named == nil and goal > 0 then named = string.format('%d/%d', killed, goal) end
    local summary = {}
    if named ~= nil then summary[#summary + 1] = {instruction = 'Named kills', status = named} end
    summary[#summary + 1] = {instruction = 'Foes slain', status = foes}
    return summary
end


function drawMythicCrawlCard(crawl, hunting)
    local violet = {0.77, 0.66, 1.0, 1.0}
    local width = ImGui.GetContentRegionAvail()
    local title = crawl.title:match('^[^:]+:%s*(.+)$') or crawl.title
    local completed = 0
    for _, objective in ipairs(crawl.objectives) do
        local _, pct = mythicObjectiveDisplay(objective.status)
        if pct == 1 then completed = completed + 1 end
    end
    local activity = crawl.kind or 'crawl'
    local mode = hunting and ('Tracking ' .. activity) or (activity:gsub('^%l', string.upper) .. ' preview')
    if activity ~= 'crawl' and #crawl.objectives > 0 then
        mode = string.format('%s   /   %d of %d objectives complete', mode, completed, #crawl.objectives)
    end
    local wrapWidth = math.max(1, width - 30)
    local _, titleHeight = ImGui.CalcTextSize(title, false, wrapWidth)
    local _, modeHeight = ImGui.CalcTextSize(mode, false, wrapWidth)
    local height = titleHeight + modeHeight + 27
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 12, 8)
    ImGui.PushStyleColor(ImGuiCol.ChildBg, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1)
    if ImGui.BeginChild('##mythic_crawl_card', 0, height, true, ImGuiWindowFlags.NoScrollbar) then
        wrappedTextColor(violet, title)
        wrappedTextColor(UI.muted, mode)
    end
    ImGui.EndChild()
    ImGui.PopStyleColor()
    ImGui.PopStyleVar()

    local active = state.mythicHunt
    if activity == 'crawl' and active and active.title == crawl.title and active.namedCandidates
        and ImGui.CollapsingHeader('Named objective availability') then
        local keys = {}
        for key in pairs(crawl.needed or {}) do keys[#keys + 1] = key end
        local labels = {}
        local directory = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[crawl.title:lower()]
        for _, row in ipairs(directory and directory.named or {}) do labels[mythicMobKey(row.name)] = row.name end
        for _, objective in ipairs(crawl.objectives) do
            for entry in tostring(objective.names or ''):gmatch('[^,]+') do
                local label = trim(entry)
                labels[mythicMobKey(label)] = label
            end
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local status = active.namedCandidates[key] or 'Awaiting target scan'
            wrappedTextColor(status == 'Reachable' and UI.good or UI.muted, (labels[key] or key) .. ' · ' .. status)
        end
    end
    local objectives = activity == 'crawl' and mythicCrawlSummary(crawl) or crawl.objectives
    for _, objective in ipairs(objectives) do
        local label, pct = mythicObjectiveDisplay(objective.status)
        wrappedTextColor(pct == 1 and UI.muted or {0.94, 0.94, 0.97, 1}, objective.instruction)
        if pct then
            ImGui.PushStyleColor(ImGuiCol.FrameBg, UI.barTrack[1], UI.barTrack[2], UI.barTrack[3], 1)
            local fill = pct == 1 and UI.good or violet
            ImGui.PushStyleColor(ImGuiCol.PlotHistogram, fill[1], fill[2], fill[3], 1)
            ImGui.ProgressBar(pct, ImVec2(-1, ImGui.GetFontSize() + 3), label)
            ImGui.PopStyleColor(2)
        else
            wrappedTextColor(UI.muted, label)
        end
        ImGui.Spacing()
    end
end

function setMythicTrackerOpen(open)
    config.mythicTrackerOpen = open == true
    markConfigDirty()
end

-- The running hunt's progress, or else the first Mythic task, re-read at a slow pace.
function mythicTrackerCrawl()
    local hunt = state.mythicHunt
    if hunt then return mythicHuntDisplayProgress(hunt), hunt end
    local now = mq.gettime()
    if not state.mythicTrackerReadAt or now - state.mythicTrackerReadAt >= 1500 then
        state.mythicTrackerReadAt, state.mythicTrackerPreview = now, nil
        local title = listMythicCrawlTitles()[1]
        if title then state.mythicTrackerPreview = readMythicCrawl(title, mythicTaskKind(title)) end
    end
    return state.mythicTrackerPreview
end

-- One slim bar per objective: name on the left and count on the right, like the mini target bar.
function drawMythicTrackerBar(name, value, pct, done)
    local height = ImGui.GetFontSize() + 4
    local avail = ImGui.GetContentRegionAvail()
    local x, y = ImGui.GetCursorScreenPos()
    local draw = ImGui.GetWindowDrawList()
    local function color(c, shade)
        return ImGui.GetColorU32(ImVec4(c[1] * shade, c[2] * shade, c[3] * shade, 1))
    end
    local function fit(text, maxWidth)
        if ImGui.CalcTextSize(text) <= maxWidth then return text end
        while text ~= '' and ImGui.CalcTextSize(text .. '...') > maxWidth do text = text:sub(1, -2) end
        return text .. '...'
    end
    draw:AddRectFilled(ImVec2(x, y), ImVec2(x + avail, y + height), color(UI.barTrack, 1), 3)
    if pct and pct > 0 then
        draw:AddRectFilled(ImVec2(x, y), ImVec2(x + avail * math.min(pct, 1), y + height),
            color(done and UI.good or {0.77, 0.66, 1.0}, 0.42), 3)
    end
    local shown = fit(value, avail * 0.5)
    local valueWidth = ImGui.CalcTextSize(shown)
    local textColor = color(done and UI.muted or {0.98, 0.98, 0.98}, 1)
    draw:AddText(ImVec2(x + 5, y + 2), textColor, fit(name, math.max(1, avail - valueWidth - 16)))
    draw:AddText(ImVec2(x + avail - valueWidth - 5, y + 2), textColor, shown)
    ImGui.Dummy(avail, height)
    if ImGui.IsItemHovered() then ImGui.SetTooltip(name .. ': ' .. value) end
end

-- A stand-alone quest window that works beside either the full or the mini window.
function drawMythicTracker()
    if not config.mythicTrackerOpen then return end
    local font = ImGui.GetFontSize()
    -- Starts at mini-window size; drag an edge or the corner to resize.
    ImGui.SetNextWindowSize(math.max(180, font * 14), font * 11, ImGuiCond.FirstUseEver)
    local vars, colors = applyHealthWatchTheme()
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 7, 6)
    ImGui.PushStyleVar(ImGuiStyleVar.ItemSpacing, 5, 4)
    -- No scrollbar: one appearing and disappearing rewraps the countdown every frame.
    local flags = ImGuiWindowFlags.NoCollapse + ImGuiWindowFlags.NoScrollbar
    if config.uiLockWindow then flags = flags + ImGuiWindowFlags.NoMove + ImGuiWindowFlags.NoResize end
    local open, show = ImGui.Begin('Mythic Quest###DroidBotMythicMini', true, flags)
    if show then
        local crawl, hunt = mythicTrackerCrawl()
        local queue = state.mythicCrawlQueue
        local waiting
        if hunt then waiting = hunt.farmingLockout
        else waiting = state.mythicRepeat or (queue and not queue.paused) or (crawl and crawl.complete) end
        if waiting then
            wrappedTextColor({0.77, 0.66, 1.0, 1.0}, 'Waiting for the next Crawl')
        elseif not crawl then
            wrappedTextColor(UI.muted, 'No active Mythic quest.')
        else
            local activity = crawl.kind or 'crawl'
            wrappedTextColor({0.77, 0.66, 1.0, 1.0}, crawl.title:match('^[^:]+:%s*(.+)$') or crawl.title)
            local objectives = activity == 'crawl' and mythicCrawlSummary(crawl) or crawl.objectives
            for _, objective in ipairs(objectives) do
                local label, pct = mythicObjectiveDisplay(objective.status)
                drawMythicTrackerBar(objective.instruction, pct == 1 and 'Done' or label, pct, pct == 1)
            end
            if crawl.complete then wrappedTextColor(UI.good, activity:gsub('^%l', string.upper) .. ' complete.') end
        end
        local returning, cycle = state.mythicSiegeReturn, state.mythicRepeat
        local note = (returning and returning.status) or (cycle and cycle.status)
        if not note and hunt then
            note = hunt.repeatStatus or (not waiting and hunt.pullHoldReason or nil)
        elseif not note and waiting and queue then
            note = queue.status
        end
        if note then wrappedTextColor(UI.accent, note) end
    end
    ImGui.End()
    ImGui.PopStyleVar(vars + 2)
    ImGui.PopStyleColor(colors)
    if open == false then setMythicTrackerOpen(false) end
end

function beginMythicSiegeReturn(zoneKey, kind)
    if state.mythicSiegeReturn then return false end
    zoneKey = tostring(zoneKey or currentZoneKey() or '')
    local _, instance = zoneKey:match('^(%d+):(%d+)$')
    if not instance or tonumber(instance) <= 0 then
        echoStatus('warn', 'Automatic return requires a completed Siege instance.')
        return false
    end
    state.mythicSiegeReturn = {
        phase = 'leave', instanceZone = zoneKey, deadline = mq.gettime() + 600000,
        kind = kind, status = 'Mythic activity complete. Leaving the expedition.',
    }
    stopHealthWatchMode('Siege complete. Returning to the Bazaar hub.')
    return true
end

function drawMythicActivityPanel(busy, kind)
    local siege = kind ~= 'crawl'
    local label = kind:gsub('^%l', string.upper)
    if siege then
        if state.mythicSiegeReturn then
            wrappedTextColor(UI.accent, state.mythicSiegeReturn.status or 'Returning to the Bazaar hub.')
            if ImGui.Button('Cancel return to hub') then
                state.mythicSiegeReturn = nil
                echoStatus('warn', 'Automatic Siege return cancelled.')
            end
        end
    else
        if state.mythicRepeat then
            wrappedText(state.mythicRepeat.status)
            if ImGui.Button('Cancel repeat') then stopHealthWatchMode('Mythic repeat cancelled.') end
            return
        end
    end

    local active = state.mythicHunt
    local hunt = active and (active.kind or mythicTaskKind(active.title)) == kind and active
    local zone = currentZoneKey()
    state.mythicTaskViews = state.mythicTaskViews or {}
    local view = state.mythicTaskViews[kind]
    local fresh = not view or view.zone ~= zone
    if fresh then
        view = {zone = zone}
        state.mythicTaskViews[kind] = view
    end
    if not hunt then
        local refresh = ImGui.Button('Refresh ' .. label .. 's')
        if fresh or refresh then
            view.choices = listMythicCrawlTitles(kind)
            local title
            for _, choice in ipairs(view.choices) do
                if view.preview and choice == view.preview.title then title = choice; break end
            end
            if not title then title = view.choices[1] end
            view.preview, view.error = nil, nil
            if title then view.preview, view.error = readMythicCrawl(title, kind) end
        end
    end
    if hunt and not siege and ImGui.Button('Refresh Crawl progress') then hunt.nextRead = 0 end
    if not hunt and not siege and view.preview and mq.gettime() >= (view.nextRead or 0) then
        view.nextRead = mq.gettime() + 1500
        view.preview, view.error = readMythicCrawl(view.preview.title, kind)
    end
    local crawl = view.preview
    if hunt then crawl = mythicHuntDisplayProgress(hunt) end
    if not crawl then
        local empty = view.choices and #view.choices > 0 and ('Choose a ' .. label .. ' to view its objectives.')
            or ('No active Mythic ' .. label .. ' is visible.')
        wrappedTextColor(UI.muted, view.error or empty)
        return
    end

    drawMythicCrawlCard(crawl, hunt ~= nil)
    if hunt and hunt.repeatStatus then wrappedTextColor(UI.accent, hunt.repeatStatus) end
    local reason = hunt and hunt.pullHoldReason
    if not reason and crawl.unsupported then reason = 'Unsupported objective: ' .. crawl.unsupported end
    if not reason and (#crawl.objectives == 0 or crawl.incompleteRead) then reason = 'Waiting for readable objectives.' end
    if not reason and crawl.complete then reason = label .. ' complete.' end
    if reason then wrappedTextColor(crawl.complete and UI.good or UI.warn, reason) end

    if hunt then
        if ImGui.Button('Stop ' .. label .. ' Hunt') then stopHealthWatchMode('Mythic ' .. label .. ' stopped.') end
    elseif siege and crawl.complete and not state.mythicSiegeReturn then
        if ImGui.Button('Leave completed ' .. label .. ' and return to Bazaar') then beginMythicSiegeReturn(zone, kind) end
    elseif siege then
        local blocked = active and 'Another Mythic hunt is active.' or mythicHuntStartBlock()
        if blocked and not reason then wrappedTextColor(UI.muted, blocked) end
        local disabled = busy or reason ~= nil or blocked ~= nil or state.mythicLaunch ~= nil or state.mythicRepeat ~= nil
        if disabled then ImGui.BeginDisabled() end
        if ImGui.Button('Start ' .. label .. ' Hunt') and not disabled then startMythicHunt(crawl.title, crawl) end
        if disabled then ImGui.EndDisabled() end
    end
end

function drawMythicHuntPanel(busy)
    drawDroidBotSection('mythic_section', {
        {label = 'Status', draw = function()
            if ImGui.Button(config.mythicTrackerOpen and 'Close mini tracker' or 'Open mini tracker') then
                setMythicTrackerOpen(not config.mythicTrackerOpen)
            end
            local active = state.mythicHunt
            local launch, returning = state.mythicLaunch, state.mythicSiegeReturn
            local kind = active and active.kind or (launch and launch.kind) or (returning and (returning.kind or 'siege'))
                or (state.mythicSiegeQueue and state.mythicSiegeQueue.kind)
            if not kind then
                local now = mq.gettime()
                if now >= (state.mythicIdleTrialScanAt or 0) then
                    state.mythicIdleTrialScanAt = now + 1500
                    state.mythicIdleHasTrial = #listMythicCrawlTitles('trial') > 0
                end
                if state.mythicIdleHasTrial then kind = 'trial' end
            end
            if not kind then
                state.mythicStatusSiege = ImGui.Checkbox('Show Siege status', state.mythicStatusSiege == true)
                kind = state.mythicStatusSiege and 'siege' or 'crawl'
            end
            drawMythicActivityPanel(busy, kind)
        end},
        {label = 'Crawls', draw = function() drawMythicCrawlQueue(busy) end},
        {label = 'Sieges', draw = function() drawMythicSiegeLauncher('siege') end},
        {label = 'Trials', draw = function() drawMythicSiegeLauncher('trial') end},
        {label = 'Overnight', draw = function() drawMythicOvernightPanel(busy) end},
    })
end


function droidBotPageChoice(key, pages)
    state.uiPages = state.uiPages or {}
    local selected = pages[1]
    for _, page in ipairs(pages) do
        if page.label == state.uiPages[key] then selected = page; break end
    end
    return selected
end

function droidBotPageCombo(key, pages, selected)
    if ImGui.BeginCombo('##' .. key, selected.label) then
        for _, page in ipairs(pages) do
            if ImGui.Selectable(page.label, page == selected) then
                selected = page
                state.uiPages[key] = page.label
            end
            if page == selected then ImGui.SetItemDefaultFocus() end
        end
        ImGui.EndCombo()
    end
    return selected
end

function drawDroidBotNavButton(label, active, width, height, vertical)
    local accent = UI.accent
    local surface = UI.cardBgHi
    ImGui.PushStyleColor(ImGuiCol.Button, surface[1], surface[2], surface[3], active and 1 or 0)
    if active then ImGui.PushStyleColor(ImGuiCol.Text, accent[1], accent[2], accent[3], 1) end
    local pressed = ImGui.Button(label, width, height)
    if active then
        local left, top = ImGui.GetItemRectMin()
        local right, bottom = ImGui.GetItemRectMax()
        local tint = ImGui.GetColorU32(ImVec4(accent[1], accent[2], accent[3], 1))
        local markStart = vertical and ImVec2(left + 1, top + 5) or ImVec2(left + 6, bottom - 2)
        local markEnd = vertical and ImVec2(left + 3, bottom - 5) or ImVec2(right - 6, bottom)
        ImGui.GetWindowDrawList():AddRectFilled(markStart, markEnd, tint, 1)
        ImGui.PopStyleColor()
    end
    ImGui.PopStyleColor()
    return pressed
end

function drawDroidBotSection(key, pages)
    local selected = droidBotPageChoice(key, pages)
    local width = ImGui.GetContentRegionAvail()
    if width >= 235 then
        local rowUsed = 0
        for _, page in ipairs(pages) do
            local buttonWidth = ImGui.CalcTextSize(page.label) + 18
            if rowUsed > 0 and rowUsed + buttonWidth + 8 <= width then
                ImGui.SameLine()
                rowUsed = rowUsed + 8
            else
                rowUsed = 0
            end
            if drawDroidBotNavButton(page.label, page == selected, buttonWidth, ImGui.GetFontSize() + 9, false) then
                selected = page
                state.uiPages[key] = page.label
            end
            rowUsed = rowUsed + buttonWidth
        end
        ImGui.Separator()
    else
        ImGui.SetNextItemWidth(math.min(210, width))
        selected = droidBotPageCombo(key, pages, selected)
    end
    ImGui.Spacing()
    ImGui.PushID(selected.label)
    selected.draw()
    ImGui.PopID()
end

function drawDroidBotWaystones()
    local rings = DROID_WAYSTONES
    wrappedText(rings.status)
    local savedZones = {}
    for z in pairs(config.ratQuestWaystonePositions or {}) do
        savedZones[#savedZones + 1] = z
    end
    table.sort(savedZones)

    if ImGui.Button('Save current position as ring') then rings:savePosition() end
    local here = trim(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
    if here ~= '' and config.ratQuestWaystonePositions and config.ratQuestWaystonePositions[here] and rings.goToSavedRing then
        sameLineIfRoom(170)
        if ImGui.Button('Go to saved ring here') then rings:goToSavedRing() end
    end
    if rings.tour then
        wrappedText('Tour: ' .. table.concat(rings.tour, ', '))
        if ImGui.Button('Stop tour') then state.stopWaystoneTour = true end
    else
        state.waystoneTourText = settingsInputText('Zone short names', 'waystone_tour', state.waystoneTourText or '', 512)
        if ImGui.Button('Start tour') then rings:startTour(state.waystoneTourText) end
        if #savedZones > 0 then
            sameLineIfRoom(155)
            if ImGui.Button('Fill tour from saved') then
                state.waystoneTourText = table.concat(savedZones, ', ')
            end
        end
    end

    ImGui.Spacing()
    if #savedZones == 0 then
        ImGui.TextDisabled('No saved ring locations yet.')
    elseif collapsible(string.format('Saved ring locations (%d)###waystone_saved_rings', #savedZones), false) then
        local removeZone
        for _, z in ipairs(savedZones) do
            local pos = config.ratQuestWaystonePositions[z]
            ImGui.PushID('ws_' .. z)
            if type(pos) == 'table' and pos.x and pos.y and pos.z then
                ImGui.Text(string.format('%s  (%.0f, %.0f, %.0f)', z, pos.x, pos.y, pos.z))
            else
                ImGui.Text(z)
            end
            ImGui.SameLine()
            if ImGui.Button('Remove') then removeZone = z end
            ImGui.PopID()
        end
        if removeZone and rings.removePosition then
            rings:removePosition(removeZone)
        end
    end
end

function drawHealthWatchTabs(spells, busy)
    local pages
    pages = {
        {
            label = 'Player',
            draw = function()
                drawDroidBotSection('player_section', {
                    { label = 'Heal',   draw = function() drawSelfHealTab(spells, busy) end },
                    { label = 'Buffs', draw = function() drawPlayerBuffsTab(spells, busy) end },
                    { label = 'Damage',   draw = function() drawDamageSpellsTab(spells, busy) end },
                })
            end,
        },
        {
            label = 'Pet',
            draw = function()
                drawDroidBotSection('pet_section', {
                    { label = 'Healing',   draw = function() drawPetHealingTab(spells, busy) end },
                    { label = 'Buffs', draw = function() drawPetBuffsTab(spells, busy) end },
                    { label = 'Commands',   draw = function() drawPetCommandsTab(spells, busy) end },
                })
            end,
        },
        { label = 'Assist', draw = function() drawDroidAssistTab(busy) end },
        {
            label = 'Hunt',
            draw = function()
                local tabs = {
                    { label = 'Run',   draw = function() drawHuntingTab(spells, busy, 'run') end },
                    { label = 'Positioning', draw = function() drawHuntingTab(spells, busy, 'movement') end },
                    { label = 'Targets',   draw = function() drawHuntingTab(spells, busy, 'targets') end },
                    { label = 'Safety',    draw = function() drawHuntingTab(spells, busy, 'safety') end },
                    { label = 'Loot', draw = function() drawHuntingTab(spells, busy, 'loot') end },
                    { label = 'Vendor Sell',  draw = function() drawBagVendorTab(spells, busy) end },
                }
                drawDroidBotSection('hunt_section', tabs)
            end,
        },
        { label = 'Bots', draw = function() drawEmuHelperTab(busy) end },
        { label = 'AA', draw = drawAASpendingTab },
        { label = 'Metrics', draw = drawMetricsTab },
        { label = 'Console', draw = function()
            drawDroidBotSection('console_section', {
                {label = 'Events', draw = drawEventLogTab},
                {label = 'Action queue', draw = drawDroidBotActionQueue},
            })
        end },
        { label = 'Presets', draw = drawPresetsTab },
        { label = 'Settings', draw = function() drawSettingsTab(pages) end },
        { label = 'About', draw = drawAboutTab },
    }
    local defaultCount = #pages
    if config.ratQuestMythicsEnabled ~= false and (DROID_RATQUEST_RETURN or state.mythicHunt) then
        pages[#pages + 1] = { label = 'Mythics', draw = function() drawMythicHuntPanel(busy) end }
    end
    if DROID_EPIC_FARM and config.ratQuestEpicEnabled then
        pages[#pages + 1] = { label = 'Epics', draw = drawDroidBotEpicFarm }
    end
    if DROID_WAYSTONES and config.ratQuestWaystonesEnabled then
        pages[#pages + 1] = { label = 'Waystones', draw = drawDroidBotWaystones }
    end
    local visible = {}
    local firstModule
    local hidden = config.uiHiddenSidebarTabs or {}
    for index, page in ipairs(pages) do
        if not hidden[page.label] then
            visible[#visible + 1] = page
            if index > defaultCount and not firstModule then firstModule = #visible end
        end
    end
    if #visible == 0 then
        ImGui.TextDisabled('All tabs are hidden.')
        if ImGui.Button('Show Settings') then
            hidden.Settings = nil
            state.uiPages = state.uiPages or {}
            state.uiPages.workspace = 'Settings'
            markConfigDirty()
        end
        return
    end
    if state.uiPages and state.uiPages.workspace == 'AA Spending' then state.uiPages.workspace = 'AA' end
    if state.uiPages and state.uiPages.workspace == 'Epic Farm' then state.uiPages.workspace = 'Epics' end
    local selected = droidBotPageChoice('workspace', visible)
    local width = ImGui.GetContentRegionAvail()
    if width >= 540 then
        local navWidth = math.floor(width * 0.17)
        for _, page in ipairs(visible) do
            navWidth = math.max(navWidth, ImGui.CalcTextSize(page.label) + 32)
        end
        ImGui.PushStyleColor(ImGuiCol.ChildBg, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1)
        if ImGui.BeginChild('##workspace_nav', navWidth, 0, true) then
            ImGui.PushStyleVar(ImGuiStyleVar.ButtonTextAlign, 0.15, 0.5)
            local itemHeight = ImGui.GetFontSize() + 12
            for index, page in ipairs(visible) do
                if index == firstModule then
                    ImGui.Spacing()
                    ImGui.Separator()
                    ImGui.Spacing()
                end
                if drawDroidBotNavButton(page.label, page == selected, -1, itemHeight, true) then
                    selected = page
                    state.uiPages.workspace = page.label
                end
            end
            ImGui.PopStyleVar()
        end
        ImGui.EndChild()
        ImGui.PopStyleColor()
        ImGui.SameLine()
    else
        ImGui.SetNextItemWidth(math.min(210, width))
        selected = droidBotPageCombo('workspace', visible, selected)
    end
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 12, 6)
    if ImGui.BeginChild('##workspace_' .. selected.label, 0, 0, false, ImGuiWindowFlags.AlwaysUseWindowPadding) then
        ImGui.SetWindowFontScale(1.20)
        ImGui.Text(selected.label)
        ImGui.SetWindowFontScale(1)
        ImGui.Spacing()
        selected.draw()
    end
    ImGui.EndChild()
    ImGui.PopStyleVar()
end

function drawGui()
    if state.mythicsRequested then drawMythicTracker() end
    if state.minimized or not state.openGUI then
        drawMiniGui()
        return
    end

    ImGui.SetNextWindowSize(740, 720, ImGuiCond.FirstUseEver)
    local styleVarCount, styleColorCount = applyHealthWatchTheme()

    local wasOpen = state.openGUI
    local show, openAfterBegin
    local flags = 0
    if config.uiLockWindow then
        flags = ImGuiWindowFlags.NoMove + ImGuiWindowFlags.NoResize
    end
    openAfterBegin, show = ImGui.Begin(APP_TITLE .. '###DroidBotFull', state.openGUI, flags)
    state.openGUI = openAfterBegin
    -- Whether the user clicked the window X is decided right here by Begin's
    -- return value. Capture it now, before any button (Minimize/Close) can also
    -- change state.openGUI this frame — otherwise Minimize looks like an X click.
    local closedByX = wasOpen and not openAfterBegin
    if show then
        local spells = getMemorizedSpells()
        local busy   = (actionQueueCount() > 0) or isCasting()

        drawTopSummary()

        drawHealthWatchTabs(spells, busy)
    end
    ImGui.End()
    ImGui.PopStyleColor(styleColorCount)
    ImGui.PopStyleVar(styleVarCount)

    -- The X on the full window closes the script. Minimizing (which also sets
    -- openGUI=false via the button) is excluded because closedByX was captured
    -- from Begin's return value before the button could run.
    if closedByX then
        stopScript()
    end
end

-- ============================================================
-- COMMANDS
-- ============================================================
function toggleGUI()
    if state.minimized or not state.openGUI then
        restoreFullGui()
    else
        minimizeGui()
    end
end
-- /droidbot is the branded command; /healthwatch remains as a compatibility alias.
mq.bind('/healthwatchmini', minimizeGui)
mq.bind('/droidbotmini', minimizeGui)

function toggleHunt()
    toggleHuntEnabled()
end
mq.bind('/healthhunt', toggleHunt)
mq.bind('/healthhuntcamp', setHuntCampHere)
mq.bind('/healthhuntclearcamp', clearHuntCamp)

function toggleBagVendor()
    config.bagVendorEnabled = not config.bagVendorEnabled
    if config.bagVendorEnabled then
        state.bagVendorStatus = 'Enabled. Watching selected bags.'
        echoStatus('success', 'Vendor Sell enabled.')
    else
        state.bagVendorStatus = 'Disabled.'
        echoStatus('warn', 'Vendor Sell disabled.')
    end
end
mq.bind('/healthbags', toggleBagVendor)

function printStatusReport()
    local m = metrics()
    local uptime = os.time() - (tonumber(m.startedAt or os.time()) or os.time())
    local target = getCurrentHuntTarget()
    local targetName = target and target.name or (m.lastTargetName ~= '' and m.lastTargetName) or 'none'
    echoStatus('info',
        'Status: selected=%s, active=%s, movement=%s, hunt=%s, assist=%s, queue=%d, target=%s, kills=%d, uptime=%s, vendorSell=%s.',
        healthWatchModeName(),
        healthWatchActiveModeName(),
        movementModeLabel(selectedMovementMode()),
        config.huntEnabled and 'on' or 'off',
        config.droidAssistEnabled and 'on' or 'off',
        actionQueueCount(),
        targetName,
        tonumber(m.killsDetected or 0) or 0,
        formatDuration(uptime),
        config.bagVendorEnabled and 'on' or 'off')
end

function printCombatReport()
    local source = 'DroidBot rotation'
    if config.huntUseServerAutoskill then source = 'server /autoskill'
    elseif state.huntMQ2MeleeTargetId and not state.mq2MeleeSuspended then source = 'MQ2Melee handoff' end
    echoStatus('info', 'Native skill mode: %s. MQ2Melee loaded: %s. Suspended by DroidBot: %s.', source,
        mq2MeleeLoaded() and 'yes' or 'no', state.mq2MeleeSuspended and 'yes' or 'no')
    local recent = state.recentOffensiveActions or {}
    if #recent == 0 then echoStatus('info', 'DroidBot has issued no offensive abilities this session.'); return end
    local now = mq.gettime()
    for i = #recent, 1, -1 do
        local action = recent[i]
        echoStatus('info', 'DroidBot issued %s %s on spawn %d (%.1fs ago).',
            action.kind, action.name, action.targetId, (now - action.at) / 1000)
    end
end

function mythicMobKey(name)
    return tostring(name or ''):lower():gsub('^an?%s+', ''):gsub('^the%s+', ''):gsub('[^%w]', '')
end

function mythicSiegeProfileForTitle(title)
    local titleText = tostring(title or '')
    local zone = titleText:match('^[^:]+:%s*(.+)$') or titleText
    local wanted = mythicMobKey(zone)
    for key, profile in pairs(DROIDBOT_MYTHIC_SIEGE_PROFILES) do
        local profileKey = mythicMobKey(profile.name or key)
        if mythicMobKey(key) == wanted or profileKey == wanted or wanted:find(profileKey, 1, true) then return profile end
    end
end

function mythicHuntNeedsMob(progress, name)
    local key = mythicMobKey(name)
    return progress.needed[key] == true
        or (progress.trialPrepTarget ~= nil and key:find(progress.trialPrepTarget, 1, true) ~= nil)
end

function mythicTrialProfileForTitle(title)
    local boss = tostring(title or ''):lower():match('^mythic trial:%s*(.+)$')
    if boss then
        for _, profile in pairs(DROIDBOT_MYTHIC_TRIAL_PROFILES) do
            if profile.name:lower() == boss then return profile end
        end
    end
end

function mythicTaskKind(title, launchedSiegeProfile)
    local lower = tostring(title or ''):lower()
    if lower:match('^mythic trial:') then return 'trial' end
    if lower:match('^mythic siege:') then return 'siege' end
    if lower:match('^mythic crawl:') then
        local known = state.mythicSiegeTask
        if known and known.title == title and known.zone == currentZoneKey() then return 'siege' end
        if launchedSiegeProfile and mythicSiegeProfileForTitle(title) == launchedSiegeProfile then return 'siege' end
        return 'crawl'
    end
    -- Some server builds omit the activity prefix from the task title. The
    -- captured Plane of Hate profile is specific enough to identify safely.
    if mythicSiegeProfileForTitle(title) then return 'siege' end
end

function droidBotMythicTitleFilterMatches(title, filter)
    if filter == '' then return true end
    local lowerTitle = tostring(title or ''):lower()
    if lowerTitle == filter then return true end
    local body = lowerTitle:match('^mythic [^:]+:%s*(.+)$')
    if body then
        if body == filter then return true end
        return body:find(filter, 1, true) ~= nil
    end
    return lowerTitle:find(filter, 1, true) ~= nil
end

function droidBotIsMythicNamedQuota(text)
    text = tostring(text or ''):lower()
    for _, verb in ipairs({'defeat', 'kill', 'slay'}) do
        if text:match('^' .. verb .. ' any %d+ of .-named') then return true end
    end
    return false
end

function droidBotMythicQuotaKind(text)
    text = tostring(text or ''):lower()
    local hasVerb = false
    for _, verb in ipairs({'defeat', 'kill', 'slay'}) do
        if text:match('^' .. verb .. ' ') then hasVerb = true; break end
    end
    if not hasVerb then return nil end
    if not text:match('any%s+%d+%s+of%s+%d+') and not text:match('any%s+%d+%s+of%s+the%s+%d+') then return nil end
    if text:find('raid boss', 1, true) then return 'raid bosses' end
    if text:find('named', 1, true) then return 'named' end
end

function droidBotIsMythicFoeQuota(text)
    text = tostring(text or ''):lower()
    if text:find('foes slain', 1, true) or text:find('foes killed', 1, true)
        or text:find('foes defeated', 1, true) or text:find('enemies slain', 1, true)
        or text:find('enemies killed', 1, true) then return true end
    local verb = text:match('^(%a+)%s+')
    if verb == 'clear' then return true end
    if verb ~= 'kill' and verb ~= 'defeat' and verb ~= 'slay' then return false end
    return text:find('mob', 1, true) ~= nil or text:find('foe', 1, true) ~= nil
        or text:find('enemy', 1, true) ~= nil or text:find('creature', 1, true) ~= nil
end

function listMythicCrawlTitles(kindFilter)
    local titles = {}
    for slot = 1, 30 do
        local task = mq.TLO.Task(slot)
        local title = safeCall(function() return task.Title() end, '') or ''
        local kind = mythicTaskKind(title)
        if kind and (not kindFilter or kind == kindFilter) then titles[#titles + 1] = title end
    end
    return titles
end

function captureRatQuestCrawlStatus(line)
    local lower = tostring(line or ''):lower()
    local title = lower:match('^%s*%[mythic%]%s*(mythic crawl:.-)%s*%(level')
    if not title then return end
    local foes, foeGoal = lower:match('kills%s*:?%s*(%d+)%s*/%s*(%d+)')
    local named, namedGoal = lower:match('named%s*:?%s*(%d+)%s*/%s*(%d+)')
    local zone = currentZoneKey()
    if not zone or not foes or tonumber(foeGoal) <= 0 then return end
    if (tonumber(namedGoal) or 0) <= 0 then named, namedGoal = nil, nil end
    local old = state.mythicCrawlStatus
    if not old or old.title ~= title or old.zone ~= zone then state.huntRouteProbe = nil end
    state.mythicCrawlStatus = {title = title, zone = zone, foes = tonumber(foes), foeGoal = tonumber(foeGoal),
        named = tonumber(named), namedGoal = tonumber(namedGoal)}
    if state.mythicHunt and state.mythicHunt.title:lower() == title then state.mythicHunt.nextRead = 0 end
end

-- Counts shown in the UI come straight from the task. The hunt's own copy only
-- refreshes when the hunt loop gets a turn, so it can be several kills old.
function mythicHuntDisplayProgress(hunt)
    local now = mq.gettime()
    if now >= (hunt.displayAt or 0) then
        hunt.displayAt = now + 500
        local crawl = readMythicCrawl(hunt.title)
        if crawl and #crawl.objectives > 0 and not crawl.incompleteRead then hunt.display = crawl end
    end
    return hunt.display or hunt.progress
end

function readMythicCrawl(titleFilter, kindFilter, launchedSiegeProfile)
    titleFilter = trim(titleFilter or ''):lower()
    local result
    for slot = 1, 30 do
        local task = mq.TLO.Task(slot)
        local title = safeCall(function() return task.Title() end, '') or ''
        local kind = mythicTaskKind(title, launchedSiegeProfile)
        if kind and (not kindFilter or kind == kindFilter) and droidBotMythicTitleFilterMatches(title, titleFilter) then
            if result then return nil, 'Multiple Mythic activities are active. Include the crawl or siege name in /droidbot mythic hunt.' end
            result = {title = title, kind = kind, profile = (kind == 'siege' and mythicSiegeProfileForTitle(title)) or (kind == 'trial' and mythicTrialProfileForTitle(title)) or nil,
                objectives = {}, needed = {}, namedStatus = {}, quotaPending = false, complete = true}
            local quotaStatus, quotaIndex = {}, {}
            local live = kind == 'crawl' and state.mythicCrawlStatus
            if live and (live.zone ~= currentZoneKey() or live.title ~= title:lower()) then live = nil end
            result.liveCounts = live or nil
            local seenFoes = false
            local listed = kind == 'crawl' and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[title:lower()]
            local foeGoal = (live and live.foeGoal) or (listed and listed.foes)
            local raw = {}
            for index = 1, 64 do
                local instruction = trim(safeCall(function() return task.Objective(index).Instruction() end, '') or '')
                if instruction ~= '' then
                    local status = safeCall(function() return task.Objective(index).Status() end, nil)
                    local progress = trim(tostring(status or '')):lower()
                    local current, required = progress:match('^(%d+)%s*/%s*(%d+)')
                    if not current then current, required = progress:match('^(%d+)%s+of%s+(%d+)') end
                    raw[#raw + 1] = string.format('%d "%s" = %s', index, instruction, progress)
                    local finished = progress == 'done' or progress == 'complete' or progress == 'completed'
                        or progress == 'finished'
                    local lower = instruction:lower()
                    local quotaKind = droidBotMythicQuotaKind(lower)
                    -- The task updates after every kill (chat totals lag). Recognize its kill
                    -- counter by size when the server words it some other way.
                    if foeGoal and not quotaKind and not droidBotIsMythicFoeQuota(lower)
                        and tonumber(required or safeCall(function() return task.Objective(index).RequiredCount() end, nil)) == foeGoal then
                        instruction, lower = 'Foes slain', 'foes slain'
                    end
                    local killLabel = kind == 'trial' and result.profile and (result.profile.killLabel or ''):lower()
                    local prep = killLabel and killLabel ~= '' and lower:find(killLabel:gsub('s$', ''), 1, true)
                        and tonumber(required) == result.profile.foesRequired
                    if droidBotIsMythicFoeQuota(lower) then seenFoes = true end
                    if live and not finished and droidBotIsMythicFoeQuota(lower) then
                        current, required = math.max(tonumber(current) or 0, live.foes), live.foeGoal
                        status = string.format('%d/%d', current, required)
                    elseif live and not finished and live.namedGoal and quotaKind == 'named' then
                        current, required = math.max(tonumber(current) or 0, live.named), live.namedGoal
                        status = string.format('%d/%d', current, required)
                    end
                    local done = finished or (current ~= nil and tonumber(current) >= tonumber(required))
                    local names
                    if quotaKind then
                        quotaStatus[quotaKind], quotaIndex[quotaKind] = done, index
                    elseif prep then
                        if not done then result.trialPrepTarget = mythicMobKey((killLabel:gsub('s$', ''))) end
                    elseif lower == 'kobold royals' and title:lower() == "mythic crawl: nagafen's lair" then
                        names = 'kobold king,kobold champion,kobold noble,kobold priest'
                    else
                        local verb = lower:match('^(defeat)%s+') or lower:match('^(kill)%s+') or lower:match('^(slay)%s+')
                        if verb and not droidBotIsMythicNamedQuota(lower) and not droidBotIsMythicFoeQuota(lower) then
                            names = instruction:sub(#verb + 2)
                        end
                    end
                    result.objectives[#result.objectives + 1] = {
                        index = index, instruction = instruction, status = status, names = names,
                        done = done, count = tonumber(current), required = tonumber(required),
                        missing = not current and progress == '', quotaKind = quotaKind,
                    }
                end
            end
            local rawKey = kind == 'crawl' and title:lower()
            if rawKey and #raw > 0 then
                local text = table.concat(raw, '; ')
                state.mythicObjectivesLogged = state.mythicObjectivesLogged or {}
                if state.mythicObjectivesLogged[rawKey] ~= text then
                    state.mythicObjectivesLogged[rawKey] = text
                    if droidBotLog then droidBotLog('info', title .. ' task objectives: ' .. text) end
                end
            end
            if live and not seenFoes then
                result.objectives[#result.objectives + 1] = {index = 65, instruction = 'Foes slain',
                    status = string.format('%d/%d', live.foes, live.foeGoal), done = live.foes >= live.foeGoal, count = live.foes}
            end
            if live and live.namedGoal and not quotaIndex.named then
                quotaStatus.named, quotaIndex.named = live.named >= live.namedGoal, 66
                result.objectives[#result.objectives + 1] = {index = 66, instruction = 'Named quota', quotaKind = 'named',
                    status = string.format('%d/%d', live.named, live.namedGoal), done = quotaStatus.named, count = live.named}
            end
            for _, objective in ipairs(result.objectives) do
                local optional = objective.names and quotaStatus.named == true
                    and objective.index < (quotaIndex.named or 0)
                if objective.names then
                    for name in objective.names:gmatch('[^,]+') do
                        local key = mythicMobKey(trim(name))
                        if key ~= '' then result.namedStatus[key] = objective.done end
                    end
                end
                if not objective.done and not optional then
                    result.complete = false
                    if objective.missing then
                        result.incompleteRead = true
                    elseif droidBotIsMythicFoeQuota(objective.instruction) then
                        result.quotaPending = true
                    elseif objective.quotaKind then
                        -- The matching profile quota below supplies its candidate NPCs.
                    elseif objective.count and objective.names then
                        for name in objective.names:gmatch('[^,]+') do
                            local key = mythicMobKey(trim(name))
                            if key ~= '' then
                                result.namedStatus[key] = objective.done
                                if not objective.done then result.needed[key] = true end
                            end
                        end
                    elseif objective.count and result.kind ~= 'crawl' and result.profile and not result.trialPrepTarget then
                        -- Siege task builds label their general kill counter differently
                        -- ("Foes Slain", "Foes", etc.). A numeric non-named Siege
                        -- objective is the kill quota; named targets come from the profile.
                        result.quotaPending = true
                    elseif not objective.count then
                        result.unsupported = objective.instruction
                    end
                end
            end
            result.quotaStatus = quotaStatus
            result.quotaIndex = quotaIndex
            result.namedQuotaDone = quotaStatus.named == true
            local directory = kind == 'crawl' and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[title:lower()]
            if directory and quotaStatus.named == false then
                for _, npc in ipairs(directory.named) do
                    local key = mythicMobKey(npc.name)
                    if result.namedStatus[key] ~= true then result.needed[key] = true end
                end
            end
            if result.profile then
                for _, row in ipairs(result.profile.mandatory or {}) do
                    local key = mythicMobKey(row.name)
                    if result.namedStatus[key] ~= true and not result.trialPrepTarget then result.needed[key] = true end
                end
                if result.profile.quotas and #result.profile.quotas > 0 then
                    for _, quota in ipairs(result.profile.quotas) do
                        if quotaStatus[quota.kind] ~= true then
                            for _, row in ipairs(quota.names or {}) do
                                local key = mythicMobKey(row.name)
                                if result.namedStatus[key] ~= true then result.needed[key] = true end
                            end
                        end
                    end
                elseif not result.namedQuotaDone then
                    for _, row in ipairs(result.profile.otherNamed or {}) do
                        local key = mythicMobKey(row.name)
                        if result.namedStatus[key] ~= true then result.needed[key] = true end
                    end
                end
            end
            if result.trialPrepTarget then result.needed, result.quotaPending = {}, false end
        end
    end
    return result, not result and 'No active Mythic Crawl or Siege task is visible to MacroQuest.' or nil
end

function mythicProfileInZone(profile)
    local short = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
    if short == tostring(profile.zone or ''):lower() then return true end
    for _, alias in ipairs(profile.zoneAliases or {}) do
        if short == tostring(alias):lower() then return true end
    end
    return false
end

function mythicSiegeTravelDestination(profile, network)
    network = network or loadEpicTravelNetwork(true)
    if not network then return nil, 'RatQuest GPS route data is unavailable.' end
    local goal = tostring(profile.zone or ''):lower()
    if goal == '' then return nil, 'This Siege profile has no destination zone.' end
    local hops = network.planner.hopsTo(network.exits, goal, {}, network.enabled) or {}
    local function normMap(label)
        return tostring(label or ''):gsub('%s*%[Current Zone%]$', ''):lower():gsub('^the%s+', ''):gsub('[^%w]', '')
    end
    local directNames = {}
    for _, name in ipairs(profile.mapNames or {profile.name, 'The ' .. tostring(profile.name or '')}) do
        local key = normMap(name)
        if key ~= '' then directNames[key] = true end
    end
    if profile.zoneName then
        local zKey = normMap(profile.zoneName)
        if zKey ~= '' then directNames[zKey] = true end
    end
    local destination = {
        stableWaypoints = true,
        continent = goal == 'sebilis' and 'Kunark' or 'Planes of Power',
        startOnFoot = (goal == 'sebilis' and 'trakanon') or (goal == 'necropolis' and 'westwastes') or nil,
        names = profile.mapNames or {profile.name, 'The ' .. profile.name},
        arrived = function() return mythicProfileInZone(profile) end,
        rank = function(label)
            local norm = normMap(label)
            if directNames[norm] then return goal, 0 end
            local stripped = tostring(label or ''):gsub('%s*%[Current Zone%]$', ''):gsub('%s+%b()$', '')
            if directNames[normMap(stripped)] then return goal, 0 end
            local short = network.lookup(label)
            if short == goal then return short, 0 end
            return short, hops[short]
        end,
        crossingApproach = network.planner.crossingApproach,
        walkPath = function()
            local start = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
            return network.planner.path(network.exits, start, goal, {}, network.enabled)
        end,
        route = function(blocked)
            local start = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
            if start == goal then return nil end
            local path = network.planner.path(network.exits, start, goal, blocked or {}, network.enabled)
            return path and path[1]
        end,
    }
    return destination
end

function mythicBossProfiles(kind)
    return kind == 'trial' and DROIDBOT_MYTHIC_TRIAL_PROFILES or DROIDBOT_MYTHIC_SIEGE_PROFILES
end

function mythicSiegeLaunchBlock(kind)
    local queue = state.mythicSiegeQueue
    if queue and (queue.kind or 'siege') ~= (kind or 'siege') then return 'Stop the other Mythic queue first.' end
    if not DROID_RATQUEST_RETURN then return 'RatQuest travel is not available on this server.' end
    local label = kind == 'trial' and 'Trial' or 'Siege'
    if state.mythicLaunch then return 'A Mythic launch is already in progress.' end
    if state.mythicCrawlQueue or state.mythicRepeat then return 'Stop the Crawl rotation before launching a ' .. label .. '.' end
    if DROID_RATQUEST_RETURN.trip then return 'Wait for the current RatQuest travel to finish.' end
    if state.mythicHunt or config.huntEnabled then return 'Stop the current Hunt before launching a ' .. label .. '.' end
    if DROID_EPIC_FARM and state.epicFarmActive then return 'Stop Epic Farm before launching a ' .. label .. '.' end
    if isDroidBotFeigning() then return 'Stand up before launching a ' .. label .. '.' end
    if mq.TLO.Me.Zoning() or not currentZoneKey() then return 'Wait for the zone to finish loading.' end
    if safeCall(function() return mq.TLO.Me.Hovering() end, false) == true
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true then return 'Respawn before launching a ' .. label .. '.' end
    if isCasting() or mq.TLO.Me.Combat() or next(huntAggroIds()) then return 'Wait until casting and combat have ended.' end
end

function beginMythicSiegeLaunch(profileKey, kind)
    kind = kind or 'siege'
    local profile = mythicBossProfiles(kind)[profileKey]
    if not profile then echoStatus('warn', 'That Mythic profile is not loaded.'); return false end
    local blocked = mythicSiegeLaunchBlock(kind)
    if blocked then echoStatus('warn', '%s', blocked); return false, blocked, true end

    local launch = {kind = kind, profileKey = profileKey, profile = profile, phase = 'echo',
        status = 'Finding Echo of the Past.', nextHail = 0, deadline = mq.gettime() + 1800000}
    if mq.flushevents then mq.flushevents('DroidMythicSiegeOffer') end
    state.mythicLaunch = launch
    if mythicProfileInZone(profile) then
        local _, instance = tostring(currentZoneKey()):match('^(%d+):(%d+)$')
        if instance and tonumber(instance) > 0 then
            if kind == 'trial' and not readMythicCrawl(profile.name, kind) then
                state.mythicLaunch = nil
                echoStatus('warn', 'Leave the current expedition before launching this Trial.')
                return false
            end
            launch.phase, launch.inInstance, launch.selectedAt = 'start', true, mq.gettime()
            launch.status = 'Already in the instance. Reading objectives and starting Hunt.'
            return true
        end
        return true
    end

    local destination, reason = mythicSiegeTravelDestination(profile)
    if not destination then
        launch.phase, launch.status = 'error', reason
        return false
    end
    local command = trim(config.ratQuestEpicBazaarCommand or '')
    if command == '' then command = '/alt activate 331' end
    if command:sub(1, 1) ~= '/' or command:find('[%c]') then command = '/alt activate 331' end
    local usesBazaarAA = command:lower():match('^/alt%s+act%s+331$')
        or command:lower():match('^/alt%s+activate%s+331$')
    local started, travelReason, waiting = DROID_RATQUEST_RETURN:beginTravel(destination, function(arrived, message)
        if state.mythicLaunch ~= launch then return end
        if arrived then
            if mq.flushevents then mq.flushevents('DroidMythicSiegeOffer') end
            launch.phase, launch.status = 'echo', 'Travel complete. Finding Echo of the Past.'
        else
            launch.retryable = true
            launch.phase, launch.status = 'error', message or ('Could not reach ' .. (profile.zoneName or profile.name) .. '.')
        end
    end, command, usesBazaarAA and function()
        local remaining = bagVendorAACooldownRemaining()
        if remaining > 0 then return string.format('Bazaar and Back ready in %ds.', remaining) end
        if bazaarAABlocked() then
            return 'Waiting for Bazaar and Back to become ready.'
        end
        state.bagVendorLastAAUse = os.time()
    end or nil)
    if not started then
        if waiting then
            state.mythicLaunch = nil
            return false, travelReason, true
        end
        launch.retryable = true
        launch.phase, launch.status = 'error', travelReason or 'Could not begin travel.'
        return false
    end
    launch.phase, launch.status = 'travel', DROID_RATQUEST_RETURN.status or ('Traveling to ' .. (profile.zoneName or profile.name) .. '.')
    return true
end

function cancelMythicSiegeLaunch()
    local launch = state.mythicLaunch
    if not launch then return end
    if launch.moving and state.pendingNavRoute then stopNavigation() end
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then DROID_RATQUEST_RETURN:cancel('Siege launch cancelled.') end
    state.mythicLaunch = nil
    echoStatus('info', 'Siege launch cancelled.')
end

function sayMythicSiegeChoice(text)
    text = trim(tostring(text or ''):gsub('[%c\127]', ''):gsub('%$', ''))
    text = trim(text:gsub('^%[', ''):gsub('%]$', ''):gsub('^/+', ''))
    if text == '' then return false end
    local ok = pcall(mq.cmdf, '/say %s', text)
    return ok
end

function pulseMythicSiegeLaunch()
    local launch = state.mythicLaunch
    if not launch then return end
    local label = launch.kind == 'trial' and 'Trial' or 'Siege'
    if launch.phase == 'error' then return end
    if mq.gettime() >= (launch.deadline or 0) then
        launch.retryable = true
        launch.phase, launch.status = 'error', ('' .. label .. ' launch timed out. You can cancel and try again.')
        return
    end
    if launch.phase == 'travel' then
        if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
            launch.status = DROID_RATQUEST_RETURN.status or launch.status
        elseif mythicProfileInZone(launch.profile) then
            if mq.flushevents then mq.flushevents('DroidMythicSiegeOffer') end
            launch.phase, launch.status = 'echo', 'Travel complete. Finding Echo of the Past.'
        else
            launch.retryable = true
            launch.phase, launch.status = 'error', 'Travel ended before reaching ' .. launch.profile.name .. '.'
        end
        return
    end
    if launch.phase == 'start' then
        local _, instance = tostring(currentZoneKey()):match('^(%d+):(%d+)$')
        if instance and tonumber(instance) > 0 then launch.inInstance = true end
        if launch.startText then
            local text = launch.startText
            launch.startText = nil
            if sayMythicSiegeChoice(text) then
                launch.selectedAt = mq.gettime()
                if text:lower() == 'ready' then
                    launch.readySent = true
                    launch.status = ('Accepted the ' .. label .. '. Following the compass to the instance entrance.')
                else
                    launch.status = ('Sent the ' .. label .. ' start choice. Waiting for the instance zone-in.')
                end
            end
        end
        if launch.startLink and mq.ExecuteTextLink and tonumber(mq.TLO.Target.ID()) == launch.echoId then
            local ok, clicked = pcall(mq.ExecuteTextLink, launch.startLink)
            launch.startLink = nil
            if ok and clicked ~= false then
                launch.selectedAt = mq.gettime()
                launch.status = ('Starting Mythic ' .. label .. ': ') .. launch.profile.name .. '.'
            end
        end
        local crawl = readMythicCrawl(launch.profile.name, launch.kind or 'siege', launch.inInstance and launch.kind ~= 'trial' and launch.profile or nil)
        if (launch.kind ~= 'trial' or launch.inInstance) and crawl and #crawl.objectives > 0 and not crawl.incompleteRead then
            if not mythicProfileInZone(launch.profile) then
                launch.status = ('' .. label .. ' selected. Waiting for the instance zone-in.')
            elseif crawl.unsupported then
                launch.phase, launch.status = 'error', 'Unsupported objective: ' .. crawl.unsupported
            elseif crawl.complete then
                launch.phase, launch.status = 'error', ('This ' .. label .. ' is already complete.')
            else
                local blocked = mythicHuntStartBlock(true)
                if blocked then
                    launch.status = ('' .. label .. ' objectives loaded. Waiting to start Hunt: ') .. blocked
                elseif startMythicHunt(crawl.title, crawl, true) then
                    state.mythicLaunch = nil
                else
                    launch.status = ('' .. label .. ' objectives loaded. Retrying Hunt start.')
                end
            end
        elseif mythicProfileInZone(launch.profile) then
            local now = mq.gettime()
            local dzLoaded = safeCall(function() return mq.TLO.DynamicZone.LeaderFlagged() end, false) == true
                or trim(tostring(safeCall(function() return mq.TLO.DynamicZone.Name() end, '') or '')) ~= ''
            if launch.inInstance then
                launch.status = ('In the ' .. label .. ' instance. Waiting for its objectives to load.')
            elseif launch.readySent or dzLoaded then
                local readyRetries = tonumber(launch.readyRetries) or 0
                if (not launch.readySent or now - (launch.lastReadyAt or launch.selectedAt or now) >= 8000) and readyRetries < 4 then
                    local echo = mq.TLO.Spawn('npc =Echo of the Past')
                    local echoId = tonumber(safeCall(function() return echo.ID() end, nil)) or 0
                    local echoDist = tonumber(safeCall(function() return echo.Distance3D() end, nil)) or math.huge
                    if echoId > 0 and echoDist <= 20 then
                        if tonumber(mq.TLO.Target.ID()) ~= echoId then
                            mq.cmdf('/target id %d', echoId)
                        else
                            launch.readySent = true
                            launch.readyRetries = readyRetries + 1
                            launch.lastReadyAt = now
                            launch.status = string.format('Requesting instance entry from Echo (attempt %d)...', launch.readyRetries)
                            mq.cmd('/say ready')
                        end
                        return
                    end
                end
                launch.status = 'Ready accepted. Waiting for instance transfer or follow the compass marker to enter.'
            else
                launch.status = now - (launch.selectedAt or now) > 12000
                    and 'Click Start in the Echo window. I will begin hunting after you zone in.'
                    or ('Waiting for the ' .. label .. ' start option.')
            end
        end
        return
    end
    if not mythicProfileInZone(launch.profile) then
        launch.phase, launch.status = 'error', ('You left the destination zone before the ' .. label .. ' started.')
        return
    end

    local echo = mq.TLO.Spawn('npc =Echo of the Past')
    local id = tonumber(safeCall(function() return echo.ID() end, nil)) or 0
    if id <= 0 or safeCall(function() return echo.CleanName() end, '') ~= 'Echo of the Past' then
        launch.status = 'Waiting for Echo of the Past to appear.'
        return
    end
    if (tonumber(safeCall(function() return echo.Distance3D() end, nil)) or math.huge) > 20 then
        if launch.moving or navigationActive() or navigationPaused() then return end
        launch.moving = true
        launch.status = 'Navigating to Echo of the Past.'
        navToXYZ(echo.X(), echo.Y(), echo.Z(), 12, 90000, function()
            return state.mythicLaunch == launch and not isDroidBotFeigning()
                and safeCall(function() return mq.TLO.Me.Dead() end, false) ~= true
        end, function(arrived, reason)
            if state.mythicLaunch ~= launch then return end
            launch.moving = nil
            launch.status = arrived and ('At Echo of the Past. Requesting the ' .. label .. '.') or (reason or 'Could not reach Echo of the Past.')
        end)
        return
    end
    launch.echoId = id
    if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
    if tonumber(mq.TLO.Target.ID()) ~= id then mq.cmdf('/target id %d', id); return end
    if launch.startText then
        local text = launch.startText
        launch.startText = nil
        if sayMythicSiegeChoice(text) then
            launch.phase, launch.selectedAt, launch.status = 'start', mq.gettime(), ('Sent the ' .. label .. ' start choice. Waiting for the instance zone-in.')
            return
        end
    end
    if launch.startLink and mq.ExecuteTextLink then
        local ok, clicked = pcall(mq.ExecuteTextLink, launch.startLink)
        launch.startLink = nil
        if ok and clicked ~= false then
            launch.phase, launch.selectedAt, launch.status = 'start', mq.gettime(), ('Starting Mythic ' .. label .. ': ') .. launch.profile.name .. '.'
            return
        end
    end
    if launch.offerText then
        local text = launch.offerText
        launch.offerText = nil
        if sayMythicSiegeChoice(text) then
            launch.phase, launch.selectedAt, launch.status = 'start', mq.gettime(), ('Selected Mythic ' .. label .. '. Waiting for its start option.')
            return
        end
    end
    if launch.offerLink and mq.ExecuteTextLink then
        local ok, clicked = pcall(mq.ExecuteTextLink, launch.offerLink)
        launch.offerLink = nil
        if ok and clicked ~= false then
            launch.phase, launch.selectedAt, launch.status = 'start', mq.gettime(), ('Selected Mythic ' .. label .. '. Waiting for its start option.')
            return
        end
    end
    if launch.menuText then
        local text = launch.menuText
        launch.menuText = nil
        if sayMythicSiegeChoice(text) then
            launch.menuOpened = true
            launch.status = ('Opened Echo choices. Selecting Mythic ' .. label .. '.')
            return
        end
    end
    if launch.menuLink and mq.ExecuteTextLink then
        local ok, clicked = pcall(mq.ExecuteTextLink, launch.menuLink)
        launch.menuLink = nil
        if ok and clicked ~= false then
            launch.menuOpened = true
            launch.status = ('Opened Echo choices. Selecting Mythic ' .. label .. '.')
            return
        end
    end
    if not launch.hailed then
        launch.hailed = true
        launch.status = 'Hailing Echo of the Past.'
        mq.cmd('/keypress HAIL')
    end
end

local function mythicSiegeLockoutSeconds(profile)
    local maxTimers = tonumber(safeCall(function() return mq.TLO.DynamicZone.MaxTimers() end, 0)) or 0
    local wanted = tostring(profile and profile.name or ''):lower()
    if wanted == '' then return 0 end
    for i = 1, maxTimers do
        local timerInfo = safeCall(function()
            local timer = mq.TLO.DynamicZone.Timer(i)
            if not timer() then return nil end
            return {
                expedition = tostring(timer.ExpeditionName() or ''):lower(),
                name = tostring(timer.ExpeditionName() or '') .. ' ' .. tostring(timer.EventName() or ''),
                seconds = tonumber(timer.Timer.TotalSeconds()) or 0,
            }
        end, nil)
        local expedition = tostring(timerInfo and timerInfo.name or ''):lower()
        local remaining = tonumber(timerInfo and timerInfo.seconds) or 0
        local matches = expedition:find(wanted, 1, true)
        if profile.kind == 'trial' and timerInfo then
            local name = timerInfo.expedition
            matches = name == profile.zoneName:lower() .. ' (mythic trial)' or name == wanted .. ' (mythic trial)'
                or name == 'mythic trial: ' .. wanted
        end
        if matches and remaining > 0 then
            return remaining
        end
    end
    return 0
end

function pulseMythicIdleBazaarWait()
    local zone = currentZoneKey and currentZoneKey() or nil
    if not zone then return nil end
    local short = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
    if short == 'bazaar' then
        if not safeCall(function() return mq.TLO.Me.Sitting() end, false)
            and not safeCall(function() return mq.TLO.Me.Moving() end, false)
            and not isCasting() and not (navigationActive and navigationActive()) and not state.pendingNavRoute
            and next(huntAggroIds()) == nil then
            if not cooldownElapsed or cooldownElapsed('mythic_bazaar_sit', 2) then
                mq.cmd('/sit')
            end
        end
        return 'bazaar'
    end
    if state.mythicSiegeReturn or state.mythicLaunch or state.mythicRepeat or state.bagVendorBusy
        or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip) then
        return 'busy'
    end
    if mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or safeCall(function() return mq.TLO.Me.Hovering() end, false) == true then
        return 'busy'
    end
    if safeCall(function() return mq.TLO.Me.Combat() end, false) == true
        or next(huntAggroIds()) ~= nil or isCasting() or healIsPending()
        or (navigationActive and navigationActive()) or (navigationPaused and navigationPaused())
        or state.pendingNavRoute then
        if next(huntAggroIds()) ~= nil and bazaarNeedsCombatClear then bazaarNeedsCombatClear() end
        return 'combat'
    end
    if (epicWindowOpen and epicWindowOpen('LootWnd')) or (epicCursorId and epicCursorId() > 0) then
        return 'loot'
    end
    local onBaseZone = tostring(zone):match(':0$') ~= nil
    if onBaseZone then
        local remaining = bagVendorAACooldownRemaining and bagVendorAACooldownRemaining() or 0
        if remaining > 0 then
            return 'cooldown', string.format('Bazaar and Back ready in %ds to wait safely in the Bazaar.', remaining)
        end
        if bazaarAABlocked() then
            return 'cooldown', 'Waiting for Bazaar and Back AA to return to the Bazaar.'
        end
    end
    state.mythicSiegeReturn = {
        phase = onBaseZone and 'hub' or 'leave',
        instanceZone = zone,
        deadline = mq.gettime() + 300000,
        kind = 'wait',
        status = onBaseZone
            and 'Using Bazaar and Back to wait safely in the Bazaar.'
            or 'Leaving instance to wait safely in the Bazaar.',
    }
    if pulseMythicSiegeReturn then pulseMythicSiegeReturn() end
    return 'returning', state.mythicSiegeReturn and state.mythicSiegeReturn.status or nil
end

local function mythicSiegeQueueOrder(selected, startKey, profiles)
    local keys = {}
    for key in pairs(profiles) do
        if selected[key] then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b)
        return tostring(profiles[a].name):lower()
            < tostring(profiles[b].name):lower()
    end)
    if #keys < 2 then return keys end
    local startAt = 1
    for i, key in ipairs(keys) do if key == startKey then startAt = i; break end end
    local ordered = {}
    for offset = 0, #keys - 1 do ordered[#ordered + 1] = keys[((startAt + offset - 1) % #keys) + 1] end
    return ordered
end

function startMythicSiegeQueue(kind)
    local profiles = mythicBossProfiles(kind)
    local selectedConfig = kind == 'trial' and config.ratQuestTrialSelected or config.ratQuestSiegeSelected
    local startKey = kind == 'trial' and config.ratQuestTrialStartKey or config.ratQuestSiegeStartKey
    if state.mythicSiegeQueue then echoStatus('warn', 'A Mythic queue is already running.'); return false end
    local selected = {}
    for key in pairs(profiles) do
        if selectedConfig[key] then selected[key] = true end
    end
    local order = mythicSiegeQueueOrder(selected, startKey, profiles)
    if #order == 0 then echoStatus('warn', 'Select at least one activity for the run list.'); return false end
    local blocked = mythicSiegeLaunchBlock(kind)
    if blocked then echoStatus('warn', '%s', blocked); return false end
    state.mythicSiegeQueue = {
        kind = kind, selected = selected, startKey = startKey,
        order = order, completed = {}, seenLockout = {}, currentKey = nil,
        nextCheck = 0, status = 'Mythic queue started.',
    }
    echoStatus('info', 'Mythic queue started with %d selected zone(s).', #order)
    return true
end

function pulseMythicSiegeQueue()
    local queue = state.mythicSiegeQueue
    if not queue or queue.paused or state.mythicLaunch or state.mythicHunt
        or state.mythicSiegeReturn or config.huntEnabled
        or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip) then return end
    local profiles = mythicBossProfiles(queue.kind)
    local selectedConfig = queue.kind == 'trial' and config.ratQuestTrialSelected or config.ratQuestSiegeSelected
    local now = mq.gettime()
    if now < (queue.nextCheck or 0) then return end
    queue.nextCheck = now + 10000

    -- Include new selections made while the queue is waiting in the hub.
    for key in pairs(profiles) do
        if selectedConfig[key] and not queue.selected[key] then
            queue.selected[key] = true
            queue.status = 'Added ' .. profiles[key].name .. ' to the run list.'
        elseif not selectedConfig[key] then
            queue.selected[key] = nil
            queue.completed[key], queue.seenLockout[key] = nil, nil
        end
    end
    queue.order = mythicSiegeQueueOrder(queue.selected, queue.startKey, profiles)
    if #queue.order == 0 then
        queue.status = 'No activities selected. Queue is waiting in the Bazaar.'
        return
    end

    local waiting = {}
    for _, key in ipairs(queue.order) do
        local profile = profiles[key]
        local remaining = mythicSiegeLockoutSeconds(profile)
        if remaining > 0 then
            queue.seenLockout[key] = true
            waiting[#waiting + 1] = {name = profile.name, seconds = remaining}
        elseif queue.seenLockout[key] then
            -- A timer disappearing after a positive value means its lockout expired.
            queue.completed[key] = nil
        end
    end

    queue.retryAfter = queue.retryAfter or {}
    local function tryLaunch(key, profile, adopting)
        queue.currentKey = key
        queue.status = (adopting and 'Adopting active instance: ' or 'Starting ') .. profile.name .. '.'
        local started, reason, waiting = beginMythicSiegeLaunch(key, queue.kind)
        if started then return end
        local launch = state.mythicLaunch
        if launch and launch.profileKey == key and launch.phase == 'error' then
            reason = reason or launch.status
            state.mythicLaunch = nil
        end
        queue.currentKey = nil
        queue.retryAfter[key] = now + (waiting and 10000 or 60000)
        queue.status = reason or ('Could not ' .. (adopting and 'adopt ' or 'start ') .. profile.name .. '.')
        if not waiting then echoStatus('warn', 'Deferred %s for 60 seconds. %s', profile.name, queue.status) end
    end

    local zKey = currentZoneKey and currentZoneKey() or nil
    if zKey and not tostring(zKey):match(':0$') then
        for _, key in ipairs(queue.order) do
            local profile = profiles[key]
            if profile and mythicProfileInZone(profile) and not queue.completed[key] then
                if now >= (queue.retryAfter[key] or 0) then tryLaunch(key, profile, true) end
                return
            end
        end
    end

    for _, key in ipairs(queue.order) do
        local profile = profiles[key]
        local remaining = mythicSiegeLockoutSeconds(profile)
        if not queue.completed[key] and remaining <= 0 and now >= (queue.retryAfter[key] or 0) then
            tryLaunch(key, profile, false)
            return
        end
    end

    local waitState, waitNote
    if pulseMythicIdleBazaarWait then waitState, waitNote = pulseMythicIdleBazaarWait() end
    if waitState ~= 'bazaar' then queue.nextCheck = now + 2000 end
    if waitState == 'returning' then
        queue.status = waitNote or 'Returning safely to the Bazaar while waiting for lockouts.'
        return
    end
    local allComplete = true
    for _, key in ipairs(queue.order) do if not queue.completed[key] then allComplete = false end end
    if #waiting > 0 then
        table.sort(waiting, function(a, b) return a.seconds < b.seconds end)
        local first = waiting[1]
        queue.status = string.format('Waiting in the Bazaar: %s is ready in %d:%02d. Completed activities will be retried when their lockouts expire.',
            first.name, math.floor(first.seconds / 60), first.seconds % 60)
    elseif allComplete then
        queue.status = 'Selected activities are complete. Waiting in the Bazaar for a new selection or a visible lockout timer.'
    else
        queue.status = 'Waiting in the Bazaar for a selected Siege lockout timer to clear.'
    end
    if waitNote then queue.status = queue.status .. ' (' .. waitNote .. ')' end
end

function formatMythicLockout(seconds)
    if seconds == nil then return '—' end
    if seconds <= 0 then return 'Ready' end
    if seconds >= 3600 then
        return string.format('%dh %02dm', math.floor(seconds / 3600), math.floor((seconds % 3600) / 60))
    end
    return string.format('%dm %02ds', math.floor(seconds / 60), math.floor(seconds % 60))
end

function getMythicLockoutSnapshot()
    local now = mq.gettime()
    local snap = state.mythicLockoutSnapshot
    if snap and now - (snap.at or 0) < 2000 then return snap end
    snap = {
        at = now,
        sieges = {}, trials = {}, crawls = {},
        siegeReady = 0, siegeTotal = 0,
        trialReady = 0, trialTotal = 0,
        crawlReady = 0, crawlTotal = 0,
    }
    for key, profile in pairs(DROIDBOT_MYTHIC_SIEGE_PROFILES or {}) do
        local rem = mythicSiegeLockoutSeconds(profile)
        snap.sieges[key] = rem
        snap.siegeTotal = snap.siegeTotal + 1
        if rem <= 0 then snap.siegeReady = snap.siegeReady + 1 end
    end
    for key, profile in pairs(DROIDBOT_MYTHIC_TRIAL_PROFILES or {}) do
        local rem = mythicSiegeLockoutSeconds(profile)
        snap.trials[key] = rem
        snap.trialTotal = snap.trialTotal + 1
        if rem <= 0 then snap.trialReady = snap.trialReady + 1 end
    end
    for _, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS or {}) do
        local rem = mythicCrawlReplaySeconds(entry.title, true)
        snap.crawls[entry.title] = rem
        snap.crawlTotal = snap.crawlTotal + 1
        if (rem or 0) <= 0 then snap.crawlReady = snap.crawlReady + 1 end
    end
    state.mythicLockoutSnapshot = snap
    return snap
end

function drawMythicRotationList(kind, entries, selected, startKey, detailsFor, lockoutFor)
    state.mythicRotationFilters = state.mythicRotationFilters or {}
    state.mythicRotationSort = state.mythicRotationSort or {}
    local filter = ImGui.InputTextWithHint('##rotation_filter_' .. kind, 'Filter ' .. kind .. 's',
        state.mythicRotationFilters[kind] or '')
    state.mythicRotationFilters[kind] = filter
    filter = filter:lower()

    local sort = state.mythicRotationSort[kind] or 'name'
    if ImGui.Button('A-Z##rotation_sort_' .. kind) then sort = 'name' end
    ImGui.SameLine()
    local levelLabel = sort == 'high' and 'Level (high to low)' or 'Level (low to high)'
    if ImGui.Button(levelLabel .. '##rotation_level_' .. kind) then
        sort = sort == 'low' and 'high' or 'low'
    end
    state.mythicRotationSort[kind] = sort

    local rows = {}
    for _, key in ipairs(entries) do
        local name, level, aa = detailsFor(key)
        if name:lower():find(filter, 1, true) then
            local rem = lockoutFor and lockoutFor(key) or nil
            rows[#rows + 1] = {key = key, name = name, level = level, aa = aa, remaining = rem}
        end
    end

    ImGui.SameLine()
    if ImGui.Button('All##rotation_all_' .. kind) then
        for _, row in ipairs(rows) do selected[row.key] = true end
        markConfigDirty()
    end
    if lockoutFor then
        ImGui.SameLine()
        if ImGui.Button('Ready##rotation_ready_' .. kind) then
            for _, row in ipairs(rows) do
                selected[row.key] = ((row.remaining or 0) <= 0) and true or nil
            end
            markConfigDirty()
        end
    end
    ImGui.SameLine()
    if ImGui.Button('Clear##rotation_clear_' .. kind) then
        for _, row in ipairs(rows) do selected[row.key] = nil end
        markConfigDirty()
    end

    table.sort(rows, function(left, right)
        local leftSelected = selected[left.key] == true
        local rightSelected = selected[right.key] == true
        if leftSelected ~= rightSelected then return leftSelected end
        if sort ~= 'name' and left.level ~= right.level then
            if not left.level then return false end
            if not right.level then return true end
            if sort == 'high' then return left.level > right.level end
            return left.level < right.level
        end
        return left.name:lower() < right.name:lower()
    end)

    local cols = lockoutFor and 4 or 3
    local flags = ImGuiTableFlags.RowBg + ImGuiTableFlags.BordersInnerH + ImGuiTableFlags.ScrollY
    if ImGui.BeginTable('##rotation_list_' .. kind, cols, flags, 0, 220) then
        ImGui.TableSetupColumn(kind, ImGuiTableColumnFlags.WidthStretch)
        ImGui.TableSetupColumn('Level', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 3.5)
        ImGui.TableSetupColumn('AA', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 3)
        if lockoutFor then
            ImGui.TableSetupColumn('Status', ImGuiTableColumnFlags.WidthFixed, ImGui.GetFontSize() * 5.2)
        end
        ImGui.TableSetupScrollFreeze(0, 1)
        ImGui.TableHeadersRow()
        for _, row in ipairs(rows) do
            local key = row.key
            ImGui.TableNextRow()
            ImGui.TableSetColumnIndex(0)
            local checked = selected[key] == true
            local changed = ImGui.Checkbox(row.name .. '##rotation_' .. key, checked)
            if changed ~= checked then
                selected[key] = changed and true or nil
                markConfigDirty()
            end
            if ImGui.IsItemHovered() then
                ImGui.SetTooltip(row.name .. (key == startKey and ' (starting choice)' or ''))
            end
            ImGui.TableSetColumnIndex(1)
            ImGui.Text(row.level and tostring(row.level) or '—')
            ImGui.TableSetColumnIndex(2)
            ImGui.Text(row.aa and tostring(row.aa) or '—')
            if lockoutFor then
                ImGui.TableSetColumnIndex(3)
                local category, reason
                if kind == 'Crawl' then category, reason = crawlSkipReason(state.mythicCrawlQueue, key, row.remaining) end
                local ready = row.remaining ~= nil and row.remaining <= 0 and not category
                local tint = ready and UI.good or UI.muted
                local label = category == 'Replay' and formatMythicLockout(row.remaining) or category or formatMythicLockout(row.remaining)
                ImGui.TextColored(tint[1], tint[2], tint[3], 1, label)
                if reason and ImGui.IsItemHovered() then ImGui.SetTooltip(reason) end
            end
        end
        ImGui.EndTable()
    end
end


function drawMythicSiegeLauncher(kind)
    local trial = kind == 'trial'
    local label = trial and 'Trial' or 'Siege'
    local profiles = mythicBossProfiles(kind)
    local selected = trial and config.ratQuestTrialSelected or config.ratQuestSiegeSelected
    local setting = trial and 'ratQuestTrialStartKey' or 'ratQuestSiegeStartKey'
    local active = state.mythicLaunch or state.mythicSiegeQueue
    if active and (active.kind or 'siege') ~= kind then
        wrappedTextColor(UI.muted, 'Another Mythic run is active.')
        return
    end
    local function nameFor(key)
        local p = profiles[key]
        if not trial then return p.name end
        return string.format('%s - %s - Lv%d - %dAA', p.name, p.zoneName, p.levelCap, p.aa)
    end
    local function detailsFor(key)
        local profile = profiles[key]
        local name = trial and (profile.name .. ' - ' .. profile.zoneName) or profile.name
        return name, profile.levelCap, profile.aa
    end
    ImGui.Separator()
    ImGui.Text(('Start a ' .. label .. ''))
    local keys = {}
    for key in pairs(profiles) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        return tostring(profiles[a].name):lower()
            < tostring(profiles[b].name):lower()
    end)
    if #keys == 0 then
        wrappedTextColor(UI.muted, ('No ' .. label .. ' profiles are loaded.'))
        return
    end
    if not config[setting] or not profiles[config[setting]] then
        config[setting] = keys[1]
    end
    local launch = state.mythicLaunch
    if not selected[config[setting]] and next(selected) == nil then
        selected[config[setting]] = true
        state.dirty, state.lastDirtyTime = true, mq.gettime()
    end
    local queue = state.mythicSiegeQueue
    local locked = launch or (queue and (not queue.paused or queue.currentKey ~= nil))
    if locked then ImGui.BeginDisabled() end
    if ImGui.BeginCombo('Starting ' .. label .. '##mythic_launch_zone', nameFor(config[setting])) then
        for _, key in ipairs(keys) do
            local starting = key == config[setting]
            local _, pressed = ImGui.Selectable(nameFor(key) .. '##mythic_launch_' .. key, starting)
            if pressed then
                config[setting] = key
                if queue then queue.startKey, queue.nextCheck = key, 0 end
                state.dirty, state.lastDirtyTime = true, mq.gettime()
            end
        end
        ImGui.EndCombo()
    end
    if locked then ImGui.EndDisabled() end
    if not launch and not state.mythicSiegeQueue then
        local snap = getMythicLockoutSnapshot()
        local lockMap = trial and snap.trials or snap.sieges
        drawMythicRotationList(label, keys, selected, config[setting], detailsFor, function(k) return lockMap[k] end)
        local blocked = mythicSiegeLaunchBlock(kind)
        if blocked then wrappedTextColor(UI.muted, blocked) end
        local disabled = blocked ~= nil or #keys == 0
        if disabled then ImGui.BeginDisabled() end
        if ImGui.Button(('Run Selected ' .. label .. 's')) and not disabled then startMythicSiegeQueue(kind) end
        ImGui.SameLine()
        if ImGui.Button(('Run One ' .. label .. '')) and not disabled then beginMythicSiegeLaunch(config[setting], kind) end
        if disabled then ImGui.EndDisabled() end
    elseif state.mythicSiegeQueue and not launch then
        local queue = state.mythicSiegeQueue
        wrappedTextColor(queue.paused and UI.warn or UI.accent, queue.status or ('' .. label .. ' queue active.'))
        if queue.currentKey and profiles[queue.currentKey] then
            wrappedTextColor(UI.muted, ('Current ' .. label .. ': ') .. profiles[queue.currentKey].name)
        end
        local snap = getMythicLockoutSnapshot()
        local lockMap = trial and snap.trials or snap.sieges
        drawMythicRotationList(label, keys, selected, config[setting], detailsFor, function(k) return lockMap[k] end)
        if queue.paused then
            if ImGui.Button(('Resume ' .. label .. ' queue')) then queue.paused = false; queue.nextCheck = 0 end
            ImGui.SameLine()
        end
        if ImGui.Button(('Stop ' .. label .. ' queue')) then
            state.mythicSiegeQueue = nil
            echoStatus('info', ('' .. label .. ' queue stopped.'))
        end
    else
        local status = launch.status or ('Starting ' .. label .. '.')
        if launch.phase == 'travel' and DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
            status = DROID_RATQUEST_RETURN.status or status
        end
        wrappedTextColor(launch.phase == 'error' and UI.warn or UI.accent,
            launch.profile.name .. ': ' .. status)
        if state.mythicSiegeQueue then
            wrappedTextColor(UI.muted, state.mythicSiegeQueue.status or ('Selected ' .. label .. ' queue active.'))
        end
        if ImGui.Button(launch.phase == 'error' and 'Dismiss' or 'Cancel launch') then
            if launch.phase == 'error' then
                state.mythicLaunch = nil
                if state.mythicSiegeQueue then
                    state.mythicSiegeQueue.currentKey = nil
                    state.mythicSiegeQueue.paused = true
                    state.mythicSiegeQueue.status = 'Queue paused after launch error.'
                end
            else
                cancelMythicSiegeLaunch()
                if state.mythicSiegeQueue then
                    state.mythicSiegeQueue.currentKey = nil
                    state.mythicSiegeQueue.paused = true
                    state.mythicSiegeQueue.status = 'Queue paused after launch cancellation.'
                end
            end
        end
    end
end

function mythicFindUnlockedSelected(kind)
    local profiles = mythicBossProfiles(kind)
    local selected = kind == 'trial' and config.ratQuestTrialSelected or config.ratQuestSiegeSelected
    local startKey = kind == 'trial' and config.ratQuestTrialStartKey or config.ratQuestSiegeStartKey
    local order = mythicSiegeQueueOrder(selected, startKey, profiles)
    for _, key in ipairs(order) do
        local profile = profiles[key]
        if profile and mythicSiegeLockoutSeconds(profile) <= 0 then
            return key, profile
        end
    end
    return nil
end

function startMythicOvernightPipeline()
    if state.mythicOvernight then
        state.mythicOvernight.paused = false
        state.mythicOvernight.nextCheck = 0
        echoStatus('info', 'Overnight Master Pipeline resumed.')
        return true
    end
    state.mythicOvernight = {
        paused = false,
        nextCheck = 0,
        stage = 'init',
        status = 'Starting Overnight Master Pipeline...',
    }
    echoStatus('success', 'Overnight Master Pipeline started (Epics -> Sieges -> Trials -> Crawls).')
    return true
end

function stopMythicOvernightPipeline(stopActiveSubmodes)
    state.mythicOvernight = nil
    if stopActiveSubmodes then
        state.mythicSiegeQueue = nil
        state.mythicCrawlQueue = nil
        if state.mythicLaunch then cancelMythicSiegeLaunch() end
        if state.mythicHunt or config.huntEnabled then stopHealthWatchMode('Overnight Master Pipeline stopped.') end
    else
        echoStatus('info', 'Overnight Master Pipeline stopped.')
    end
end

function pulseMythicOvernightPipeline()
    local pipe = state.mythicOvernight
    if not pipe or pipe.paused then return end
    if mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or safeCall(function() return mq.TLO.Me.Hovering() end, false) == true then return end
    if (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
        or state.mythicLaunch or state.mythicSiegeReturn or state.mythicRepeat or state.bagVendorBusy then
        return
    end
    local now = mq.gettime()
    if now < (pipe.nextCheck or 0) then return end
    pipe.nextCheck = now + 2500

    local wantEpics = config.ratQuestOvernightRunEpics ~= false and DROID_EPIC_FARM ~= nil
        and config.ratQuestEpicEnabled and #(config.ratQuestEpicQueue or {}) > 0
    if wantEpics then
        if state.epicFarmActive and config.huntEnabled then
            pipe.stage = 'epic'
            pipe.status = 'Stage 1 (Epics): Running ' .. epicFormatClassLabel(config.ratQuestEpicRoute) .. '.'
            return
        end
        if state.mythicHunt then return end
        local zone = tostring(currentZoneKey() or '')
        if not zone:match(':0$') then return end
        state.mythicSiegeQueue, state.mythicCrawlQueue = nil, nil
        local resuming = config.ratQuestEpicQueue[1] == config.ratQuestEpicRoute and config.ratQuestEpicRewardBaseline >= 0
        if resuming or DROID_EPIC_FARM:selectQueueHead() then
            applyEpicResumeForClass(config.ratQuestEpicRoute)
            markConfigDirty()
            state.huntRouteProbe, state.epicTravelError = nil, nil
            startDroidBotEpicFarm()
            pipe.stage = 'epic'
            pipe.status = 'Stage 1 (Epics): Started ' .. epicFormatClassLabel(config.ratQuestEpicRoute) .. '.'
        end
        return
    end

    if state.mythicHunt and state.mythicHunt.kind == 'siege' then
        pipe.stage = 'siege'
        pipe.status = 'Stage 2 (Sieges): Clearing ' .. state.mythicHunt.title .. '.'
        return
    end
    if state.mythicHunt and state.mythicHunt.kind == 'trial' then
        pipe.stage = 'trial'
        pipe.status = 'Stage 3 (Trials): Clearing ' .. state.mythicHunt.title .. '.'
        return
    end

    local siegeKey, siegeProfile
    if config.ratQuestOvernightRunSieges ~= false and DROID_RATQUEST_RETURN then
        siegeKey, siegeProfile = mythicFindUnlockedSelected('siege')
    end
    local trialKey, trialProfile
    if not siegeKey and config.ratQuestOvernightRunTrials ~= false and DROID_RATQUEST_RETURN then
        trialKey, trialProfile = mythicFindUnlockedSelected('trial')
    end

    local nextKind = siegeKey and 'siege' or (trialKey and 'trial' or nil)
    local nextProfile = siegeProfile or trialProfile
    if nextKind and nextProfile then
        if state.mythicHunt and state.mythicHunt.kind == 'crawl' then
            if not state.mythicHunt.confirmedComplete then
                pipe.status = 'Finishing active Crawl before launching unlocked ' .. nextProfile.name .. '.'
                return
            end
            if next(huntAggroIds()) == nil and not isCasting() and not mq.TLO.Me.Combat() then
                state.mythicCrawlQueue = nil
                state.mythicHunt.suppressRepeat = true
                if not beginMythicSiegeReturn(currentZoneKey(), 'crawl') then
                    stopHealthWatchMode('Crawl cleared. Switching to unlocked ' .. nextProfile.name .. '.')
                end
                pipe.status = 'Leaving cleared Crawl to launch unlocked ' .. nextProfile.name .. '.'
            end
            return
        end
        local zone = tostring(currentZoneKey() or '')
        if not zone:match(':0$') or config.huntEnabled then return end
        state.mythicCrawlQueue = nil
        if state.mythicSiegeQueue and state.mythicSiegeQueue.paused then
            pipe.paused = true
            pipe.status = 'Pipeline paused: ' .. tostring(state.mythicSiegeQueue.status or 'Mythic queue paused.')
            return
        end
        if state.mythicSiegeQueue and state.mythicSiegeQueue.kind ~= nextKind then
            state.mythicSiegeQueue = nil
        end
        if not state.mythicSiegeQueue then
            if startMythicSiegeQueue(nextKind) then
                pipe.stage = nextKind
                pipe.status = string.format('Stage %d (%ss): Queued %s.',
                    nextKind == 'siege' and 2 or 3, nextKind == 'siege' and 'Siege' or 'Trial', nextProfile.name)
            else
                pipe.nextCheck = now + 10000
                pipe.status = 'Waiting to start the queue for ' .. nextProfile.name .. '.'
            end
        else
            pipe.stage = nextKind
            pipe.status = state.mythicSiegeQueue.status or ('Running ' .. nextKind .. ' queue.')
        end
        return
    end

    if state.mythicSiegeQueue and not state.mythicSiegeQueue.currentKey
        and config.ratQuestOvernightRunCrawls ~= false and next(config.ratQuestCrawlSelected or {}) ~= nil then
        state.mythicSiegeQueue = nil
    end

    if config.ratQuestOvernightRunCrawls ~= false and DROID_RATQUEST_RETURN and next(config.ratQuestCrawlSelected or {}) ~= nil then
        if state.mythicCrawlQueue then
            if state.mythicCrawlQueue.paused then
                pipe.paused = true
                pipe.status = 'Pipeline paused: ' .. tostring(state.mythicCrawlQueue.status or 'Crawl rotation paused.')
            else
                pipe.stage = 'crawl'
                pipe.status = 'Stage 4 (Crawls): ' .. tostring(state.mythicCrawlQueue.status or 'Farming Crawls while bosses are on lockout.')
            end
            return
        end
        local zone = tostring(currentZoneKey() or '')
        if zone:match(':0$') and not config.huntEnabled then
            local lastIndex = 0
            for idx, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                if entry.title == config.ratQuestCrawlStartTitle and config.ratQuestCrawlSelected[entry.title] then
                    lastIndex = idx - 1
                    break
                end
            end
            state.mythicCrawlQueue = {status = 'Looking for an unlocked Crawl.', lastIndex = lastIndex}
            pipe.stage = 'crawl'
            pipe.status = 'Stage 4 (Crawls): Started Crawl rotation while Sieges and Trials are on lockout.'
            return
        end
    end

    pipe.stage = 'wait'
    local waitState, waitNote
    if pulseMythicIdleBazaarWait then waitState, waitNote = pulseMythicIdleBazaarWait() end
    pipe.status = waitState == 'bazaar'
        and 'Waiting safely in the Bazaar: all selected stages complete or on lockout.'
        or (waitNote or 'All selected stages complete or on lockout. Monitoring timers...')
end

function archiveCrawlRun(force)
    if not state.configLoaded then return end
    local stats = state.crawlRunSummary or {}
    local active = state.mythicOvernight or state.mythicCrawlQueue or state.mythicRepeat
        or (state.mythicHunt and state.mythicHunt.kind == 'crawl')
        or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip and DROID_RATQUEST_RETURN.trip.recoverStuck)
    local row = state.crawlArchiveRow
    if not active and not row then return end
    local now = mq.gettime()
    if active and row and not force and now < (state.nextCrawlArchiveAt or 0) then return end
    state.nextCrawlArchiveAt = now + 30000
    local history = config.ratQuestOvernightHistory
    local gain = tonumber(metrics().aaPctGained) or 0
    if not row then
        row = {started = os.time()}
        state.crawlArchiveRow = row
        state.crawlArchiveBaseline = {cleared = stats.cleared or 0, recoveries = stats.recoveries or 0,
            aaPct = gain, blocker = stats.blocker}
        table.insert(history, 1, row)
        while #history > 12 do table.remove(history) end
    end
    local baseline = state.crawlArchiveBaseline
    row.updated = os.time()
    row.cleared = math.max(0, (stats.cleared or 0) - baseline.cleared)
    row.recoveries = math.max(0, (stats.recoveries or 0) - baseline.recoveries)
    row.aaPct = math.max(0, gain - baseline.aaPct)
    row.blocker = stats.blocker ~= baseline.blocker and (stats.blocker or '') or ''
    if force or not active then
        state.crawlArchiveRow, state.crawlArchiveBaseline = nil, nil
    end
    markConfigDirty()
end

function drawCrawlRunArchive()
    local history = config.ratQuestOvernightHistory
    if #history == 0 or not ImGui.CollapsingHeader('Overnight run history') then return end
    local lines = {'DroidBot overnight run history'}
    for _, row in ipairs(history) do
        if type(row) == 'table' and tonumber(row.started) then
            local item = string.format('%s · %d clears · %s · %d recoveries',
                os.date('%Y-%m-%d %H:%M', row.started), tonumber(row.cleared) or 0,
                formatAAGain(row.aaPct), tonumber(row.recoveries) or 0)
            lines[#lines + 1] = item
            wrappedText(item)
            if type(row.blocker) == 'string' and row.blocker ~= '' then
                lines[#lines + 1] = 'Last blocker: ' .. row.blocker
                wrappedTextColor(UI.muted, lines[#lines])
            end
        end
    end
    if ImGui.Button('Copy run history') then ImGui.SetClipboardText(table.concat(lines, '\n')) end
end

function drawCrawlRunSummary()
    local stats = state.crawlRunSummary or {}
    local gain = tonumber(metrics().aaPctGained) or 0
    local queue, cycle, hunt = state.mythicCrawlQueue, state.mythicRepeat, state.mythicHunt
    local travel = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    local lines = {
        'DroidBot overnight summary (this session)',
        'Crawls cleared: ' .. (stats.cleared or 0),
        'AA earned: ' .. formatAAGain(gain),
        'Crawl recovery attempts: ' .. (stats.recoveries or 0),
        'Current status: ' .. (travel and DROID_RATQUEST_RETURN.status or cycle and cycle.status or hunt and hunt.pullHoldReason
            or queue and queue.status or 'Idle'),
        'Last blocker: ' .. (stats.blocker or 'None recorded'),
    }
    if ImGui.CollapsingHeader('Overnight run summary') then
        for i = 2, #lines do wrappedText(lines[i]) end
        if ImGui.Button('Copy overnight summary') then ImGui.SetClipboardText(table.concat(lines, '\n')) end
    end
end

function noteCrawlRunResult(hunt)
    if hunt.kind ~= 'crawl' then return end
    local stats = state.crawlRunSummary or {}
    state.crawlRunSummary = stats
    stats.seen = stats.seen or {}
    local key = hunt.zoneKey .. '|' .. hunt.title
    if not stats.seen[key] then
        stats.seen[key] = true
        stats.cleared = (stats.cleared or 0) + 1
    end
end

function noteCrawlBlocker(reason)
    local stats = state.crawlRunSummary or {}
    state.crawlRunSummary = stats
    stats.blocker = reason
end

function drawMythicOvernightPanel(busy)
    drawCrawlRunSummary()
    drawCrawlRunArchive()
    local snap = getMythicLockoutSnapshot()
    local epicCount = #(config.ratQuestEpicQueue or {})
    ImGui.PushStyleColor(ImGuiCol.ChildBg, UI.cardBg[1], UI.cardBg[2], UI.cardBg[3], 1)
    if ImGui.BeginChild('##mythic_lockout_dash', 0, ImGui.GetFontSize() * 4.4, true, ImGuiWindowFlags.NoScrollbar) then
        ImGui.Columns(4, '##mythic_dash_cols', false)
        kvRow('Sieges Ready', string.format('%d / %d', snap.siegeReady, snap.siegeTotal), snap.siegeReady > 0 and UI.good or UI.muted)
        ImGui.NextColumn()
        kvRow('Trials Ready', string.format('%d / %d', snap.trialReady, snap.trialTotal), snap.trialReady > 0 and UI.good or UI.muted)
        ImGui.NextColumn()
        kvRow('Crawls Ready', string.format('%d / %d', snap.crawlReady, snap.crawlTotal), snap.crawlReady > 0 and UI.good or UI.muted)
        ImGui.NextColumn()
        kvRow('Epic Queue', tostring(epicCount), epicCount > 0 and UI.accent or UI.muted)
        ImGui.Columns(1)
    end
    ImGui.EndChild()
    ImGui.PopStyleColor()

    ImGui.Spacing()
    wrappedTextColor(UI.muted, 'Chains selected activities automatically overnight: Epics -> Unlocked Sieges -> Unlocked Trials -> Crawl Rotation, returning to Sieges/Trials whenever lockouts expire.')
    ImGui.Spacing()

    config.ratQuestOvernightRunEpics = track(ImGui.Checkbox('1. Complete Epic 1.0 queue first (when Epic Farm is enabled)', config.ratQuestOvernightRunEpics ~= false), config.ratQuestOvernightRunEpics ~= false)
    config.ratQuestOvernightRunSieges = track(ImGui.Checkbox('2. Run selected Mythic Sieges whenever unlocked', config.ratQuestOvernightRunSieges ~= false), config.ratQuestOvernightRunSieges ~= false)
    config.ratQuestOvernightRunTrials = track(ImGui.Checkbox('3. Run selected Mythic Trials whenever unlocked', config.ratQuestOvernightRunTrials ~= false), config.ratQuestOvernightRunTrials ~= false)
    config.ratQuestOvernightRunCrawls = track(ImGui.Checkbox('4. Farm selected Mythic Crawls while bosses are locked', config.ratQuestOvernightRunCrawls ~= false), config.ratQuestOvernightRunCrawls ~= false)

    local oldSec = math.floor((tonumber(config.mythicPostClearLootDelayMs) or 4500) / 1000 + 0.5)
    local newSec = settingsSliderInt('Boss post-clear loot wait (sec)', 'mythic_loot_wait_sec', oldSec, 0, 30)
    if newSec ~= oldSec then
        config.mythicPostClearLootDelayMs = newSec * 1000
        markConfigDirty()
    end

    ImGui.Spacing()
    local pipe = state.mythicOvernight
    if pipe then
        wrappedTextColor(pipe.paused and UI.warn or UI.accent, pipe.status or 'Overnight Pipeline active.')
        if ImGui.Button(pipe.paused and 'Resume Overnight Pipeline' or 'Pause Overnight Pipeline') then
            pipe.paused = not pipe.paused
            if not pipe.paused then pipe.nextCheck = 0 end
        end
        ImGui.SameLine()
        if ImGui.Button('Stop Pipeline (keep current run)') then
            stopMythicOvernightPipeline(false)
        end
        ImGui.SameLine()
        if ImGui.Button('Stop All') then
            stopMythicOvernightPipeline(true)
        end
    else
        if ImGui.Button('Start Overnight Pipeline') then
            startMythicOvernightPipeline()
        end
    end
end

function isDroidMythicChatSpoof(lowerLine)
    if lowerLine:find('says out of character,', 1, true)
        or lowerLine:find('shouts,', 1, true)
        or lowerLine:find('auctions,', 1, true)
        or lowerLine:find('tells the group,', 1, true)
        or lowerLine:find('tells the guild,', 1, true)
        or lowerLine:find('tells the raid,', 1, true)
        or lowerLine:find('tells fellowship,', 1, true)
        or lowerLine:find('you say,', 1, true)
        or lowerLine:find('you told ', 1, true) then
        return true
    end
    local speaker = lowerLine:match('^([%a%s`\'%-]-)%s+tells you,') or lowerLine:match('^([%a%s`\'%-]-)%s+says,')
    if speaker and trim(speaker) ~= 'echo of the past' then
        return true
    end
    return false
end

function captureDroidMythicSiegeLinks(line)
    local launch = state.mythicLaunch
    if not launch or not launch.echoId or (launch.phase ~= 'echo' and launch.phase ~= 'start')
        or tonumber(mq.TLO.Target.ID()) ~= launch.echoId then return end
    local lowerLine = tostring(line or ''):lower()
    if isDroidMythicChatSpoof(lowerLine) then return end
    local kind = launch.kind or 'siege'
    local label = kind == 'trial' and 'Trial' or 'Siege'
    local profileKey = mythicMobKey(launch.profile.name)
    local lineKey = mythicMobKey(lowerLine)
    local extracted = {}
    local linkSep = string.char(18)
    for payload in tostring(line or ''):gmatch(linkSep .. '(.-)' .. linkSep) do
        -- RatQuest uses 77-byte link payloads; the readable saylink text follows them.
        if #payload > 77 and tonumber(payload:sub(2, 9), 16) == 999999 then
            local label = trim(payload:sub(78):gsub('[%c\127]', ''))
            if label ~= '' then extracted[#extracted + 1] = {text = label, raw = true} end
        end
    end
    -- Keep standard MQ links as a fallback for stock-length link formats.
    local ok, mqLinks = false, nil
    if mq.ExtractLinks then ok, mqLinks = pcall(mq.ExtractLinks, line) end
    if ok and type(mqLinks) == 'table' then
        for _, link in ipairs(mqLinks) do
            local label = tostring(link.text or ''):gsub('^%[', ''):gsub('%]$', '')
            if label ~= '' then extracted[#extracted + 1] = {text = label, link = link} end
        end
    end
    local menuChoice
    local siegeCandidates = {}
    local linkLabels = {}
    for _, link in ipairs(extracted) do
        local linkText = tostring(link.text or ''):gsub('^%[', ''):gsub('%]$', '')
        local lowerText = linkText:lower()
        local linkKey = mythicMobKey(linkText)
        if linkText ~= '' then linkLabels[#linkLabels + 1] = linkText end
        if launch.phase == 'echo' and lowerLine:find('mythic ' .. kind, 1, true)
            and (linkKey:find(profileKey, 1, true)
                or (lineKey:find(profileKey, 1, true) and linkKey:find(kind, 1, true))) then
            siegeCandidates[#siegeCandidates + 1] = link
        elseif launch.phase == 'echo' and lowerLine:find('choose in the window', 1, true)
            and lowerText == 'menu' then
            menuChoice = link
        elseif launch.phase == 'start' and lowerLine:find(launch.profile.name:lower(), 1, true)
            and lowerText:find('start', 1, true) and lowerText:find(kind, 1, true) then
            if link.raw then launch.startText = linkText else launch.startLink = link.link end
            return
        elseif launch.phase == 'start' and lineKey:find(profileKey, 1, true)
            and lowerLine:find('is ready', 1, true) and lowerText == 'ready' then
            if link.raw then launch.startText = linkText else launch.startLink = link.link end
            launch.status = ('' .. label .. ' is ready. Accepting the ready option.')
            return
        end
    end
    if launch.phase == 'echo' and #siegeCandidates > 0 then
        local choice = siegeCandidates[1]
        if choice.raw then launch.offerText = choice.text else launch.offerLink = choice.link end
        launch.status = ('Found the Mythic ' .. label .. ' option. Selecting it.')
        return
    end
    if menuChoice then
        if menuChoice.raw then launch.menuText = menuChoice.text else launch.menuLink = menuChoice.link end
    elseif launch.phase == 'echo' and not launch.menuOpened
        and lowerLine:find('choose in the window', 1, true)
        and lowerLine:find('menu', 1, true) then
        -- Some RatQuest chat callbacks strip the 77-byte saylink payload.
        -- Saying its visible label is equivalent to clicking the EQEmu saylink.
        launch.menuText = 'menu'
    elseif launch.phase == 'echo' and lowerLine:find('mythic ' .. kind, 1, true)
        and lineKey:find(profileKey, 1, true) then
        -- Saylink labels are also the text the server expects from a click.
        launch.offerText = 'Mythic ' .. label .. ': ' .. launch.profile.name
        launch.status = ('Echo offered the ' .. label .. '. Sending its choice to the NPC.')
    elseif launch.phase == 'start' and lineKey:find(profileKey, 1, true)
        and lowerLine:find('is ready', 1, true) then
        launch.startText = 'ready'
        launch.status = ('' .. label .. ' is ready. Accepting the ready option.')
    end
end

function reportMythicCrawl()
    local crawl, reason = readMythicCrawl(state.mythicHunt and state.mythicHunt.title)
    if not crawl then echoStatus('warn', '%s', reason); return end
    echoStatus('info', '%s', crawl.title)
    for _, objective in ipairs(crawl.objectives) do
        echoStatus('info', '%d. %s (%s)', objective.index, objective.instruction, objective.status or 'Progress unavailable')
    end
    if #crawl.objectives == 0 then echoStatus('warn', 'No readable objectives for this crawl.') end
end

function mythicPullHoldReason()
    local hunt = state.mythicHunt
    return hunt and hunt.pullHoldReason or nil
end

function recordCrawlRecovery(message)
    if not message or message == '' or state.lastCrawlRecovery == message then return end
    state.lastCrawlRecovery = message
    local entries = state.crawlRecoveryHistory or {}
    state.crawlRecoveryHistory = entries
    entries[#entries + 1] = os.date('%H:%M:%S') .. '  ' .. message
    if #entries > 16 then table.remove(entries, 1) end
    if droidBotLog then droidBotLog('crawl', message) end
end

function crawlRotationCheckpoint()
    local queue = state.mythicCrawlQueue
    if not queue then return nil end
    local hunt, cycle = state.mythicHunt, state.mythicRepeat
    local cleared = (hunt and hunt.title == queue.current and hunt.confirmedComplete)
        or (cycle and cycle.title == queue.current and cycle.phase == 'leave')
    return {lastIndex = queue.lastIndex or 0, current = queue.current or queue.resumeTitle or '',
        cleared = cleared == true or queue.resumeCleared == true, paused = queue.paused == true,
        singleTitle = queue.singleTitle or '',
        travelTitle = cycle and cycle.rotation and (cycle.phase == 'travel' or cycle.phase == 'echo' or cycle.phase == 'enter')
            and cycle.title or queue.resumeTravelTitle or '',
        phase = cycle and cycle.phase or ''}
end

function pulseCrawlCheckpoint()
    if not state.activeZoneKey or mq.TLO.Me.Zoning() then return end
    if not state.crawlCheckpointReady then
        state.crawlCheckpointReady = true
        local saved = config.ratQuestCrawlCheckpoint
        if type(saved) == 'table' and not state.mythicCrawlQueue and not config.huntEnabled then
            local single = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[tostring(saved.singleTitle or ''):lower()]
            if single or next(config.ratQuestCrawlSelected or {}) then
                local count = #DROIDBOT_MYTHIC_CRAWLS
                local index = math.max(0, math.min(count, math.floor(tonumber(saved.lastIndex) or 0)))
                local zone = currentZoneKey()
                local retryTitle = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[tostring(saved.current or ''):lower()]
                if retryTitle and zone and zone:match(':0$') and mythicCrawlReplaySeconds(retryTitle.title, true) == 0 then
                    for i, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                        if entry == retryTitle then index = i - 1; break end
                    end
                end
                state.mythicCrawlQueue = {lastIndex = index, singleTitle = single and single.title,
                    resumeTitle = retryTitle and retryTitle.title,
                    resumeTravelTitle = type(saved.travelTitle) == 'string' and saved.travelTitle ~= '' and saved.travelTitle or nil,
                    resumeCleared = saved.cleared == true,
                    paused = saved.paused == true, status = 'Restored Crawl rotation. Checking expedition and replay timers.'}
                recordCrawlRecovery(state.mythicCrawlQueue.status)
            end
        end
    end
    local saved = crawlRotationCheckpoint()
    local signature = saved and table.concat({saved.lastIndex, saved.current, tostring(saved.paused), tostring(saved.cleared), saved.singleTitle, saved.travelTitle, saved.phase}, '|') or ''
    if state.crawlCheckpointSignature ~= signature then
        state.crawlCheckpointSignature = signature
        config.ratQuestCrawlCheckpoint = saved
        markConfigDirty()
    end
end

function pulseCrawlRecoveryHistory()
    local queue, cycle, hunt = state.mythicCrawlQueue, state.mythicRepeat, state.mythicHunt
    local trip = DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
    local message = trip and (cycle or queue or trip.recoverStuck) and DROID_RATQUEST_RETURN.status
        or cycle and cycle.status
        or hunt and hunt.kind == 'crawl' and hunt.pullHoldReason
        or queue and queue.status
    if message then
        recordCrawlRecovery((message:gsub('%d+:%d%d', 'timer'):gsub('%d+m %d+%s*s', 'timer')))
    end
end

function noteMythicCrawlInterruption(title, reason)
    local queue = state.mythicCrawlQueue
    if queue and not queue.paused and title and queue.current == title then
        queue.interrupted = reason
    end
end

function deferMythicCrawl(queue, title, reason)
    queue.retryAfter = queue.retryAfter or {}
    queue.retryAfter[title] = mq.gettime() + 60000
    queue.retryReasons = queue.retryReasons or {}
    queue.retryReasons[title] = tostring(reason or 'The crawl could not start.')
    if queue.resumeTravelTitle == title then queue.resumeTravelTitle = nil end
    noteCrawlBlocker(queue.retryReasons[title])
    queue.current, queue.interrupted = nil, nil
    queue.status = 'Deferred ' .. title .. ' for 60 seconds. ' .. tostring(reason)
    echoStatus('warn', '%s', queue.status)
end

function crawlSkipReason(queue, title, remaining)
    local now = mq.gettime()
    local retryAt = queue and queue.retryAfter and queue.retryAfter[title]
    local reason = queue and queue.retryReasons and queue.retryReasons[title]
    if retryAt and retryAt > now then
        local lower = tostring(reason or ''):lower()
        local label = (lower:find('unlearned', 1, true) or lower:find('not learned', 1, true)
            or lower:find('locked', 1, true) or lower:find('disabled expansion', 1, true)) and 'Access' or
            (lower:find('route', 1, true) or lower:find('mq2nav', 1, true) or lower:find('mapped', 1, true)) and 'Route' or 'Deferred'
        local retry = math.max(tonumber(remaining) or 0, math.ceil((retryAt - now) / 1000))
        return label, (reason or 'Temporarily deferred.') .. ' Next eligible check in ' .. formatMythicLockout(retry) .. '.'
    end
    if remaining == nil then return 'Checking', 'Waiting for the server replay timer to become readable.' end
    if remaining > 0 then return 'Replay', 'Replay lockout. Next eligible in ' .. formatMythicLockout(remaining) .. '.' end
    return nil, reason and ('Ready to retry. Last issue: ' .. reason) or nil
end

function findNextMythicCrawl(queue, excludeTitle)
    local soonest, soonestSeconds
    local count = #DROIDBOT_MYTHIC_CRAWLS
    local now = queue.retryAfter and mq.gettime() or 0
    for offset = 1, count do
        local index = ((queue.lastIndex or 0) + offset - 1) % count + 1
        local entry = DROIDBOT_MYTHIC_CRAWLS[index]
        local selected = queue.singleTitle == entry.title
            or (not queue.singleTitle and config.ratQuestCrawlSelected[entry.title])
        if selected and entry.title ~= excludeTitle then
            local remaining = mythicCrawlReplaySeconds(entry.title, true)
            local retryAt = queue.retryAfter and queue.retryAfter[entry.title]
            if retryAt and retryAt > now then
                remaining = math.max(remaining or 0, math.ceil((retryAt - now) / 1000))
            end
            if remaining == 0 then return entry, index end
            if remaining and remaining > 0 and (not soonestSeconds or remaining < soonestSeconds) then
                soonest, soonestSeconds = entry, remaining
            end
        end
    end
    return nil, nil, soonest, soonestSeconds
end

function pulseMythicCrawlQueue()
    local queue = state.mythicCrawlQueue
    if not queue or queue.paused or state.mythicRepeat or not DROID_RATQUEST_RETURN then return end
    if DROID_RATQUEST_RETURN.trip then
        queue.status = DROID_RATQUEST_RETURN.status or 'Returning to expedition...'
        return
    end
    if state.mythicHunt then
        queue.interrupted = nil
        queue.status = state.mythicHunt.repeatStatus or ('In progress: ' .. state.mythicHunt.title)
        return
    end
    if queue.current and queue.interrupted then
        deferMythicCrawl(queue, queue.current, queue.interrupted)
        return
    end
    if queue.current then
        queue.current, queue.paused = nil, true
        queue.status = 'Crawl stopped. Resume the rotation when ready.'
        return
    end
    if state.epicFarmActive or state.mythicLaunch or state.mythicSiegeReturn or state.mythicSiegeQueue then return end
    local now = mq.gettime()
    if now < (queue.nextCheck or 0) then return end
    queue.nextCheck = now + 2000
    local zone = currentZoneKey()
    if not zone then return end
    local resumeTitle = queue.resumeTitle
    if resumeTitle and hasRatQuestCrawlExpedition(resumeTitle) and queue.resumeCleared then
        local base = zone:match('^(%d+):')
        if not base then return end
        queue.current, queue.resumeTitle, queue.resumeCleared = resumeTitle, nil, nil
        state.mythicRepeat = {title = resumeTitle, origin = zone, base = base .. ':0', rotation = true,
            phase = 'leave', nextExitAt = now, status = 'Resuming exit from the cleared expedition.'}
        return
    end
    if not resumeTitle or not hasRatQuestCrawlExpedition(resumeTitle) then
        queue.resumeTitle, queue.resumeCleared = nil, nil
    end
    local assigned, assignedIndex
    for i, candidate in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
        if mythicProfileInZone(candidate) and hasRatQuestCrawlExpedition(candidate.title) then
            assigned, assignedIndex = candidate, i
            break
        end
    end
    if not zone:match(':0$') or (assigned and inRatQuestCrawlExpedition(assigned.title)) then
        if readMythicCrawl then
            local activeCrawl = readMythicCrawl(nil, 'crawl')
            local crawlEntry = activeCrawl and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE
                and DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[tostring(activeCrawl.title or ''):lower()]
            if not crawlEntry and activeCrawl and DROIDBOT_MYTHIC_CRAWLS then
                for _, cand in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                    if cand.title:lower() == tostring(activeCrawl.title or ''):lower() then
                        crawlEntry = cand
                        break
                    end
                end
            end
            if activeCrawl and crawlEntry and mythicProfileInZone(crawlEntry)
                and #activeCrawl.objectives > 0 and not activeCrawl.incompleteRead and not activeCrawl.unsupported then
                for idx, cand in ipairs(DROIDBOT_MYTHIC_CRAWLS or {}) do
                    if cand.title == crawlEntry.title then queue.lastIndex = idx; break end
                end
                if state.activeZoneKey and state.activeZoneKey ~= zone then return end
                queue.resumeTitle, queue.resumeCleared = nil, nil
                if activeCrawl.complete then
                    state.mythicHunt = {
                        title = crawlEntry.title, kind = 'crawl', zoneKey = zone,
                        nextRead = now, progress = activeCrawl,
                        confirmedComplete = true, finishReason = crawlEntry.title .. ' complete.',
                    }
                    if not config.huntEnabled then
                        selectHealthWatchMode('Hunt')
                        startSelectedHealthWatchMode()
                    end
                    if config.huntEnabled then
                        queue.current = crawlEntry.title
                        queue.status = 'Crawl cleared. Checking replay timer.'
                    else
                        state.mythicHunt = nil
                        queue.status = 'Crawl cleared. Waiting to resume Hunt.'
                    end
                elseif config.huntEnabled then
                    state.mythicHunt = {
                        title = crawlEntry.title, kind = 'crawl', zoneKey = zone,
                        nextRead = now, progress = activeCrawl,
                    }
                    queue.current = crawlEntry.title
                    queue.status = 'In progress: ' .. crawlEntry.title
                    echoStatus('info', 'Adopted active Mythic Crawl: %s', crawlEntry.title)
                elseif startMythicHunt(crawlEntry.title, activeCrawl, true) then
                    queue.current = crawlEntry.title
                    queue.status = 'In progress: ' .. crawlEntry.title
                else
                    queue.status = 'Crawl active. Waiting to start Hunt.'
                end
                return
            end
        end
        if queue.resumeTitle or assigned or ratQuestActiveExpedition() then
            queue.status = 'Restoring active Crawl. Waiting for its objectives to load.'
            return
        end
        if not config.huntEnabled and pulseMythicIdleBazaarWait then
            local _, waitNote = pulseMythicIdleBazaarWait()
            queue.status = waitNote or 'Leaving instance to wait safely in the Bazaar.'
            return
        end
        queue.status = 'Waiting outside the current instance before starting the next Crawl.'
        return
    end
    local activeExpedition = ratQuestActiveExpedition()
    if activeExpedition and not assigned then
        local activeKey = ratQuestCrawlExpeditionKey(activeExpedition)
        local entry
        for _, candidate in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
            if ratQuestCrawlExpeditionKey(candidate.title) == activeKey
                and hasRatQuestCrawlExpedition(candidate.title) then entry = candidate; break end
        end
        if entry and not config.huntEnabled and now >= (queue.nextAssignedReturnAt or 0)
            and not navigationActive() and not navigationPaused() and not state.pendingNavRoute
            and not isDroidBotFeigning() and not isCasting() and not healIsPending()
            and not mq.TLO.Me.Combat() and not next(huntAggroIds()) then
            queue.nextAssignedReturnAt = now + 60000
            if DROID_RATQUEST_RETURN:beginAssignedCrawl(entry.title, function()
                return hasRatQuestCrawlExpedition(entry.title)
            end, function(arrivalZone)
                return mythicProfileInZone(entry) and hasRatQuestCrawlExpedition(entry.title)
                    and (not arrivalZone:match(':0$') or inRatQuestCrawlExpedition(entry.title))
            end) then
                queue.status = DROID_RATQUEST_RETURN.status
                recordCrawlRecovery(queue.status)
                return
            end
        end
        queue.status = 'Waiting to resume the active expedition: ' .. activeExpedition .. '.'
        noteCrawlBlocker(queue.status)
        return
    end
    if config.huntEnabled then return end
    if isDroidBotFeigning() or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or isCasting() or healIsPending()
        or navigationActive() or navigationPaused() or state.pendingNavRoute then return end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
    local entry, index, soonest, seconds
    local resume = queue.resumeTravelTitle
    if resume then
        local candidate = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[resume:lower()]
        local selected = candidate and (queue.singleTitle == candidate.title or
            (not queue.singleTitle and config.ratQuestCrawlSelected[candidate.title]))
        if selected then
            local remaining = mythicCrawlReplaySeconds(candidate.title, true)
            if remaining == nil then
                queue.status = 'Restoring travel to ' .. candidate.title .. '. Waiting for readable replay timers.'
                return
            end
            if remaining == 0 or (mythicProfileInZone(candidate) and hasRatQuestCrawlExpedition(candidate.title)) then
                for i, item in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                    if item == candidate then entry, index = item, i; break end
                end
            else
                noteCrawlBlocker(candidate.title .. ' is on replay lockout after restart.')
            end
        end
        queue.resumeTravelTitle = nil
    end
    if assigned then entry, index = assigned, assignedIndex end
    if not entry then entry, index, soonest, seconds = findNextMythicCrawl(queue) end
    if not entry then
        local baseMsg = soonest and string.format('%s unlocks in %d:%02d.', soonest.title, math.floor(seconds / 60), seconds % 60)
            or 'Waiting for a selected Crawl with a readable replay timer.'
        local waitState, waitNote
        if pulseMythicIdleBazaarWait then waitState, waitNote = pulseMythicIdleBazaarWait() end
        if waitState == 'bazaar' then
            queue.status = 'Waiting in the Bazaar: ' .. baseMsg
        elseif waitNote then
            queue.status = baseMsg .. ' (' .. waitNote .. ')'
        else
            queue.status = baseMsg
        end
        return
    end

    local function failed(reason)
        if state.mythicCrawlQueue ~= queue then return end
        state.mythicRepeat = nil
        deferMythicCrawl(queue, entry.title, reason or 'Could not reach the Crawl zone.')
    end
    local cycle = {title = entry.title, rotation = true, phase = 'travel', deadline = now + 1800000,
        status = 'Traveling to ' .. entry.title}
    queue.current, queue.lastIndex, queue.status = entry.title, index, cycle.status
    state.mythicRepeat = cycle
    local profile = {name = entry.title:gsub('^Mythic Crawl: ', ''), zone = entry.zone}
    local function arrived()
        if state.mythicRepeat ~= cycle then return end
        if mq.flushevents then mq.flushevents('DroidMythicOffer') end
        cycle.base, cycle.phase, cycle.deadline = currentZoneKey(), 'echo', mq.gettime() + 150000
        cycle.status = 'Finding Echo of the Past for ' .. entry.title .. '.'
    end
    -- Commit the intent before a command can zone the character out.
    state.crawlCheckpointReady = true
    state.dirty = not saveConfig()
    if state.dirty then
        failed('Could not save the travel checkpoint.')
        return
    end
    local remaining = mythicCrawlReplaySeconds(entry.title)
    local alreadyAssignedHere = mythicProfileInZone(profile) and hasRatQuestCrawlExpedition(entry.title)
    if not alreadyAssignedHere and remaining ~= 0 then
        failed(remaining and ('Replay lockout: ' .. formatMythicLockout(remaining)) or 'Replay timer unreadable.')
        return
    end
    if mythicProfileInZone(profile) then arrived(); return end

    local destination, reason = mythicSiegeTravelDestination(profile)
    if not destination then failed(reason); return end
    local started, travelReason, waiting = DROID_RATQUEST_RETURN:beginTravel(destination, function(ok, message)
        if state.mythicRepeat ~= cycle then return end
        if ok then arrived() else failed(message) end
    end, '/alt act 331', function()
        local remaining = bagVendorAACooldownRemaining()
        if remaining > 0 then return string.format('Bazaar and Back ready in %ds.', remaining) end
        if bazaarAABlocked() then
            return 'Waiting for Bazaar and Back.'
        end
        state.bagVendorLastAAUse = os.time()
    end)
    if not started then
        if waiting then
            state.mythicRepeat, queue.current, queue.lastIndex = nil, nil, index - 1
            queue.status = travelReason
        else
            failed(travelReason)
        end
    end
end

function buildCrawlPreflight()
    local rows, ready = {}, 0
    local network = loadEpicTravelNetwork(true)
    local current = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
    local navIssue = navReadinessError()
    for _, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
        local title = entry.title
        if config.ratQuestCrawlSelected[title] then
            local remaining = mythicCrawlReplaySeconds(title, true)
            local readyNow, note = false, ''
            if remaining == nil then
                note = 'Replay timer unreadable'
            elseif remaining > 0 then
                note = 'Replay lockout: ' .. formatMythicLockout(remaining)
            elseif current == entry.zone then
                readyNow, note = not navIssue, navIssue or 'In destination zone; mesh ready'
            elseif not network then
                note = 'GPS route data unavailable'
            elseif not network.enabled(entry.zone) then
                note = 'Destination expansion disabled in GPS'
            else
                local path = current ~= '' and network.planner.path(network.exits, current, entry.zone, {}, network.enabled)
                local destination = mythicSiegeTravelDestination({name = title:gsub('^Mythic Crawl: ', ''), zone = entry.zone}, network)
                local mapReady, mapNote
                if destination and DROID_RATQUEST_RETURN.preflightWaypoint then
                    mapReady, mapNote = DROID_RATQUEST_RETURN:preflightWaypoint(destination)
                end
                if path and #path == 1 then
                    local leg = path[1]
                    if navIssue then note = navIssue .. '. ' .. (mapNote or '')
                    elseif leg.switch or leg.door then note = 'Mapped door; approach needs an in-game check. ' .. (mapNote or '')
                    else
                        local function hasPath(cmd)
                            return safeCall(function() return mq.TLO.Navigation.PathExists(cmd)() end, nil)
                        end
                        local x, y, z = leg[3], leg[4], leg[5]
                        if network.planner.crossingApproach then x, y, z = network.planner.crossingApproach(leg, hasPath) end
                        local valid = hasPath(string.format('locxyz %.3f %.3f %.3f', x, y, z))
                        readyNow = valid == true
                        note = valid == true and 'Direct crossing path verified' or 'Direct crossing path unavailable or unverified. ' .. (mapNote or '')
                    end
                else
                    readyNow = mapReady == true
                    note = mapNote or (path and 'Mapped overland route; later zone meshes unverified' or 'No mapped overland route')
                end
            end
            if readyNow then ready = ready + 1 end
            rows[#rows + 1] = {title = title:gsub('^Mythic Crawl: ', ''), note = note, ready = readyNow}
        end
    end
    return {rows = rows, ready = ready, checked = os.date('%H:%M:%S')}
end

function drawCrawlPreflight()
    if ImGui.Button('Check selected crawls') then state.crawlPreflightRequested = true end
    local result = state.crawlPreflight
    if not result then return end
    wrappedText(string.format('%d/%d ready at %s', result.ready, #result.rows, result.checked))
    if ImGui.BeginChild('##crawl-preflight', 0, 120, true) then
        for _, row in ipairs(result.rows) do
            wrappedTextColor(row.ready and UI.good or UI.warn, row.title .. ' · ' .. row.note)
        end
    end
    ImGui.EndChild()
end

function drawMythicCrawlQueue(busy)
    if not DROID_RATQUEST_RETURN or #DROIDBOT_MYTHIC_CRAWLS == 0 then
        wrappedTextColor(UI.muted, 'Crawl rotation is unavailable.')
        return
    end
    ImGui.Separator()
    ImGui.Text('Start a Crawl')
    if ImGui.CollapsingHeader('Rotation preflight') then drawCrawlPreflight() end
    config.ratQuestRepeatMythic = track(ImGui.Checkbox('Keep hunting and repeat crawls after lockout', config.ratQuestRepeatMythic),
        config.ratQuestRepeatMythic)
    local keys = {}
    for _, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do keys[#keys + 1] = entry.title end
    local function detailsFor(key)
        local name = key:gsub('^Mythic Crawl: ', '')
        local entry = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[key:lower()]
        return name, entry and entry.cap, entry and entry.aa
    end
    local function nameFor(key)
        local name, level, aa = detailsFor(key)
        if not level or not aa then return name end
        return string.format('%s - Lv%d - %dAA', name, level, aa)
    end
    table.sort(keys, function(a, b) return a:lower() < b:lower() end)
    local selected = config.ratQuestCrawlSelected
    local queue = state.mythicCrawlQueue
    local locked = queue and (not queue.paused or queue.current ~= nil or queue.singleTitle ~= nil)
    local previousStart = config.ratQuestCrawlStartTitle
    if locked then ImGui.BeginDisabled() end
    if ImGui.BeginCombo('Starting Crawl##mythic_launch_zone', config.ratQuestCrawlStartTitle ~= '' and nameFor(config.ratQuestCrawlStartTitle) or 'First selected') then
        local _, first = ImGui.Selectable('First selected', config.ratQuestCrawlStartTitle == '')
        if first then config.ratQuestCrawlStartTitle = ''; markConfigDirty() end
        for _, key in ipairs(keys) do
            local _, clicked = ImGui.Selectable(nameFor(key), config.ratQuestCrawlStartTitle == key)
            if clicked then config.ratQuestCrawlStartTitle = key; markConfigDirty() end
        end
        ImGui.EndCombo()
    end
    if locked then ImGui.EndDisabled() end
    if queue and not locked and config.ratQuestCrawlStartTitle ~= previousStart then
        queue.lastIndex, queue.nextCheck = 0, 0
        for index, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
            if entry.title == config.ratQuestCrawlStartTitle and selected[entry.title] then
                queue.lastIndex = index - 1
                break
            end
        end
    end
    if queue then
        wrappedTextColor(UI.accent, state.mythicRepeat and state.mythicRepeat.status or queue.status)
        if not queue.singleTitle then
            local snap = getMythicLockoutSnapshot()
            drawMythicRotationList('Crawl', keys, selected, config.ratQuestCrawlStartTitle, detailsFor,
                function(k) return snap.crawls[k] end)
        end
        if ImGui.Button(queue.paused and 'Resume Crawl queue' or 'Pause Crawl queue') then
            queue.paused = not queue.paused
            if not queue.paused then
                state.crawlStuckAttempts = nil
                if state.crawlRecoveryPaused then
                    state.crawlRecoveryPaused, state.huntPullsPaused = nil, false
                    resetHuntUnattendedGuard()
                end
            end
        end
        ImGui.SameLine()
        if ImGui.Button('Stop Crawl queue') then
            local cycle = state.mythicRepeat
            state.mythicCrawlQueue = nil
            if state.mythicHunt and state.mythicHunt.kind == 'crawl' then state.mythicHunt.suppressRepeat = true end
            if cycle and cycle.rotation then
                state.mythicRepeat = nil
                if cycle.phase == 'travel' and DROID_RATQUEST_RETURN.trip then DROID_RATQUEST_RETURN:cancel('Crawl rotation stopped.') end
            end
        end
    else
        local inInstance = tostring(currentZoneKey() or ''):find(':0$') == nil and currentZoneKey() ~= nil
        local plainHuntInInstance = config.huntEnabled and not state.epicFarmActive and not state.mythicHunt and inInstance
        local available = #DROIDBOT_MYTHIC_CRAWLS > 0 and next(selected) ~= nil and not state.mythicLaunch
            and not state.mythicSiegeReturn and not state.mythicSiegeQueue and not state.mythicRepeat
            and (not config.huntEnabled or plainHuntInInstance or (state.mythicHunt and state.mythicHunt.kind == 'crawl'
                and selected[state.mythicHunt.title]))
        local snap = getMythicLockoutSnapshot()
        drawMythicRotationList('Crawl', keys, selected, config.ratQuestCrawlStartTitle, detailsFor,
            function(k) return snap.crawls[k] end)
        if not available then ImGui.BeginDisabled() end
        if ImGui.Button('Run Selected Crawls') and available then
            local current = state.mythicHunt and state.mythicHunt.title
            local lastIndex = 0
            for index, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                if entry.title == current then lastIndex = index; break end
                if not current and entry.title == config.ratQuestCrawlStartTitle and selected[entry.title] then lastIndex = index - 1; break end
            end
            state.mythicCrawlQueue = {status = 'Looking for an unlocked Crawl.', current = current, lastIndex = lastIndex, nextCheck = 0}
        end
        if not available then ImGui.EndDisabled() end
        ImGui.SameLine()
        local blocked = busy or state.mythicHunt or state.mythicLaunch or state.mythicRepeat
            or state.mythicSiegeQueue or state.mythicSiegeReturn or mythicHuntStartBlock(inInstance)
        if blocked then ImGui.BeginDisabled() end
        if ImGui.Button('Run One Crawl') and not blocked then
            local zone = currentZoneKey()
            local crawl = zone and readMythicCrawl(nil, 'crawl')
            if crawl and zone:match(':0$') and not inRatQuestCrawlExpedition(crawl.title) then crawl = nil end
            if crawl then
                state.mythicCrawlQueue = {singleTitle = crawl.title, current = crawl.title, status = 'Starting current Crawl.'}
                if config.huntEnabled and not state.epicFarmActive then
                    state.mythicHunt = {title = crawl.title, kind = 'crawl', zoneKey = zone, nextRead = mq.gettime(), progress = crawl}
                elseif not startMythicHunt(crawl.title, crawl, true) then
                    state.mythicCrawlQueue = nil
                end
            elseif zone and zone:match(':0$') then
                local title = config.ratQuestCrawlStartTitle
                if not DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[title:lower()] then
                    title = keys[1]
                    for _, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                        if selected[entry.title] then title = entry.title; break end
                    end
                end
                state.mythicCrawlQueue = {singleTitle = title, status = 'Checking the Crawl replay timer.'}
            else
                echoStatus('warn', 'Leave the current instance before launching a Crawl.')
            end
        end
        if blocked then ImGui.EndDisabled() end
    end

end


function ratQuestCrawlExpeditionKey(value)
    local name = trim(tostring(value or '')):lower()
    local tagged = name:match('^mythic%s+crawl%s*:') ~= nil
    name = name:gsub('^mythic%s+crawl%s*:%s*', '')
    for _ = 1, 2 do
        local stripped = name:gsub('%s*%(%s*mythic%s+crawl%s*%)%s*$', '')
            :gsub('%s*%(%s*mythic%s+crawl%s+expedition%s*%)%s*$', '')
            :gsub('%s*%(%s*expedition%s*%)%s*$', '')
        if stripped ~= name then tagged = true end
        name = stripped
    end
    return (name:gsub('^the%s+', ''):gsub('[^%w]', '')), tagged
end

function ratQuestActiveExpedition()
    local dz = mq.TLO.DynamicZone
    local name = trim(tostring(safeCall(function() return dz.Name() end, '') or ''))
    local lower = name:lower()
    if name ~= '' and lower ~= 'null' and lower ~= 'nil' then return name end
    local members = tonumber(safeCall(function() return dz.Members() end, nil))
    if members and members > 0 then return 'unnamed expedition' end
end

function ratQuestExpeditionBlocksCrawl(title)
    local active = ratQuestActiveExpedition()
    if active and (not title or not hasRatQuestCrawlExpedition(title)) then return active end
end

function checkCrawlTravelExpedition()
    local cycle = state.mythicRepeat
    local returning = DROID_RATQUEST_RETURN
    if not cycle or cycle.phase ~= 'travel' or not returning or not returning.trip then return end
    if mq.TLO.Me.Zoning() then return end
    local active = ratQuestExpeditionBlocksCrawl(cycle.title)
    if active then
        returning:cancel('Crawl travel stopped: still assigned to ' .. active .. '.')
    end
end

function hasRatQuestCrawlExpedition(title)
    local wanted = ratQuestCrawlExpeditionKey(title)
    local name, tagged = ratQuestCrawlExpeditionKey(safeCall(function() return mq.TLO.DynamicZone.Name() end, ''))
    return tagged and wanted ~= '' and name == wanted
end

function inRatQuestCrawlExpedition(title)
    if not hasRatQuestCrawlExpedition(title) then return false end
    local status = safeCall(function() return mq.TLO.DynamicZone.Member(mq.TLO.Me.Name()).Status() end, '')
    return tostring(status):lower() == 'in dynamic zone'
end


function holdClearedCrawlExitForCursor(owner, now)
    if epicCursorId() <= 0 then return false end
    for _, name in ipairs({'GiveWnd', 'TradeWnd', 'BigBankWnd', 'MerchantWnd', 'LootWnd',
        'TradeskillWnd', 'QuantityWnd', 'ConfirmationDialogBox'}) do
        if epicWindowOpen(name) then return true end
    end
    if (owner.cursorAttempts or 0) >= 3 then return false end
    if now >= (owner.nextCursorAttempt or 0) then
        owner.cursorAttempts = (owner.cursorAttempts or 0) + 1
        owner.nextCursorAttempt = now + 750
        mq.cmd('/autoinventory')
    end
    return true
end

function pulseRatQuestMythicRepeat()
    local cycle = state.mythicRepeat
    if not cycle then return end
    if cycle.phase ~= 'leave' and ((not cycle.rotation and not config.ratQuestRepeatMythic) or config.huntEnabled) then
        state.mythicRepeat = nil; return
    end
    local now = mq.gettime()
    if cycle.deadline and now >= cycle.deadline then
        state.mythicRepeat = nil
        if cycle.rotation and state.mythicCrawlQueue then
            deferMythicCrawl(state.mythicCrawlQueue, cycle.title, 'Instance entry timed out. ' .. cycle.status)
        end
        echoStatus('warn', 'Mythic repeat timed out: %s', cycle.status)
        return
    end
    if mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or isCasting() or healIsPending() then return end
    local zone = currentZoneKey()
    if not zone then return end
    if cycle.phase == 'travel' then return end
    if cycle.phase == 'leave' then
        if (zone == cycle.origin and zone ~= cycle.base) or hasRatQuestCrawlExpedition(cycle.title) then
            local confirm = mq.TLO.Window('ConfirmationDialogBox')
            if mq.TLO.Me.Combat() or next(huntAggroIds())
                or (epicWindowOpen and epicWindowOpen('LootWnd'))
                then
                cycle.status = 'Waiting for combat and loot to clear before /dzq.'
                return
            end
            if safeCall(function() return confirm.Open() end, false) then
                cycle.status = 'Exit confirmation visible. Waiting for expedition membership to clear.'
                local prompt = tostring(safeCall(function() return confirm.Child('CD_TextOutput').Text() end, '') or ''):lower()
                if now >= (cycle.nextConfirmAt or 0) and prompt:find('expedition', 1, true)
                    and (prompt:find('quit', 1, true) or prompt:find('leave', 1, true)) then
                    cycle.nextConfirmAt = now + 30000
                    recordCrawlRecovery('Confirmed the expedition exit prompt.')
                    mq.cmd('/notify ConfirmationDialogBox CD_Yes_Button leftmouseup')
                end
            elseif holdClearedCrawlExitForCursor(cycle, now) then
                cycle.status = 'Waiting for the cursor to clear before /dzq.'
            elseif now >= (cycle.nextExitAt or 0) then
                cycle.nextExitAt = now + 30000
                cycle.status = 'Sent /dzq. Checking expedition membership before advancing.'
                mq.cmd('/dzq')
            end
            return
        end
        recordCrawlRecovery('Expedition membership cleared; in zone ' .. zone .. '.')
        if cycle.exitOnly or (not cycle.rotation and not config.ratQuestRepeatMythic) then
            state.mythicRepeat = nil
            return
        end
        if zone ~= cycle.base and not (cycle.rotation and zone:match(':0$')) then
            state.mythicRepeat = nil
            echoStatus('warn', 'Mythic repeat stopped outside the original crawl zone.')
            return
        end
        if cycle.rotation then
            state.mythicRepeat = nil
            if state.mythicCrawlQueue then
                if state.mythicCrawlQueue.singleTitle then
                    state.mythicCrawlQueue = nil
                    if pulseMythicIdleBazaarWait then pulseMythicIdleBazaarWait() end
                else
                    state.mythicCrawlQueue.current = nil
                end
            end
            return
        end
        cycle.phase, cycle.status = 'cooldown', 'Waiting outside the cleared expedition for its replay timer.'
        cycle.nextReplayCheck = now + 4000
    end
    if cycle.phase == 'cooldown' then
        if now < cycle.nextReplayCheck then return end
        cycle.nextReplayCheck = now + 2000
        if mythicCrawlReplaySeconds(cycle.title) ~= 0 then return end
        if mq.flushevents then mq.flushevents('DroidMythicOffer') end
        cycle.phase, cycle.status, cycle.deadline = 'echo', 'Looking for Echo of the Past.', now + 150000
    end
    if cycle.phase == 'enter' or cycle.phase == 'echo' then
        local sameZone = zone:match('^%d+:') == cycle.base:match('^%d+:')
        -- Expedition membership can update while the client still reports the base zone.
        local instance = tonumber(zone:match(':(%d+)$')) or 0
        local entered = sameZone and instance > 0 and (zone ~= cycle.origin
            or inRatQuestCrawlExpedition(cycle.title))
        if entered then
            if now < (cycle.nextTaskRead or 0) then return end
            cycle.nextTaskRead = now + 750
            local crawl, reason = readMythicCrawl(cycle.title, 'crawl')
            if crawl and #crawl.objectives > 0 and not crawl.incompleteRead and not crawl.unsupported and not crawl.complete then
                if startMythicHunt(cycle.title, crawl, true) then
                    recordCrawlRecovery('Entry verified: inside ' .. cycle.title .. '; objectives loaded.')
                    return
                end
                cycle.status = 'Crawl active. Waiting to start Hunt.'
            else
                cycle.status = (crawl and crawl.unsupported and ('Unsupported objective: ' .. crawl.unsupported))
                    or reason or 'Inside the Crawl. Waiting for its objectives to load.'
            end
            return
        end
    end
    if cycle.phase == 'echo' or cycle.phase == 'enter' then
        local active = ratQuestExpeditionBlocksCrawl(cycle.title)
        if active then
            cycle.status = 'Waiting for active expedition to clear: ' .. active .. '.'
            cycle.deadline = now + 150000
            noteCrawlBlocker(cycle.status)
            return
        end
    end
    if (cycle.phase == 'echo' or cycle.phase == 'enter') and zone == cycle.base
        and not hasRatQuestCrawlExpedition(cycle.title) then
        local remaining = mythicCrawlReplaySeconds(cycle.title)
        if remaining == nil then
            cycle.status = 'Waiting for the crawl replay timer to become readable.'
            return
        elseif remaining > 0 then
            local queue = state.mythicCrawlQueue
            state.mythicRepeat = nil
            if cycle.rotation and queue then
                deferMythicCrawl(queue, cycle.title, 'Replay lockout: ' .. formatMythicLockout(remaining))
            else
                cycle.phase, cycle.status, cycle.deadline = 'cooldown', 'Waiting for the replay lockout.', nil
                cycle.nextReplayCheck = now + 2000
                state.mythicRepeat = cycle
            end
            return
        end
    end
    if cycle.phase == 'enter' then
        if zone == cycle.base then
            local dzOpen = hasRatQuestCrawlExpedition(cycle.title)
            if dzOpen and not cycle.membershipSeen then
                cycle.membershipSeen = true
                recordCrawlRecovery('Entry verified: expedition membership appeared. Waiting for zoning.')
            end
            local readyRetries = tonumber(cycle.readyRetries) or 0
            local shouldSayReady = (not cycle.readySent and (cycle.ready or dzOpen))
                or (cycle.readySent and dzOpen and readyRetries < 4 and now - (cycle.requestAt or now) >= 8000)
            if shouldSayReady then
                local echo = mq.TLO.Spawn(string.format('id %d', cycle.echoId or 0))
                if safeCall(function() return echo.CleanName() end, '') ~= 'Echo of the Past' then
                    echo = mq.TLO.Spawn('npc =Echo of the Past')
                    local newId = tonumber(safeCall(function() return echo.ID() end, nil)) or 0
                    if newId > 0 then cycle.echoId = newId end
                end
                if safeCall(function() return echo.CleanName() end, '') ~= 'Echo of the Past'
                    or (tonumber(safeCall(function() return echo.Distance3D() end, nil)) or math.huge) > 20 then return end
                if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
                if tonumber(mq.TLO.Target.ID()) ~= cycle.echoId then
                    mq.cmdf('/target id %d', cycle.echoId)
                    return
                end
                cycle.ready, cycle.readySent, cycle.requestAt = nil, true, now
                cycle.readyRetries = readyRetries + 1
                cycle.status = string.format('/say ready sent (%d/4). Waiting to zone into the expedition.', cycle.readyRetries)
                recordCrawlRecovery(cycle.status)
                mq.cmd('/say ready')
            elseif not dzOpen and now - (cycle.requestAt or now) >= 15000 then
                if mq.flushevents then mq.flushevents('DroidMythicOffer') end
                cycle.phase, cycle.menuRequested, cycle.ready, cycle.readySent, cycle.readyRetries = 'echo', nil, nil, nil, nil
                cycle.status = 'No new instance yet. Asking Echo again.'
            end
        end
        return
    end
    if cycle.phase ~= 'echo' or zone ~= cycle.base or state.pendingNavRoute or navigationActive() or navigationPaused()
        or now < (cycle.nextHail or 0) then return end
    local echo = mq.TLO.Spawn('npc =Echo of the Past')
    local id = tonumber(safeCall(function() return echo.ID() end, nil)) or 0
    if id <= 0 or safeCall(function() return echo.CleanName() end, '') ~= 'Echo of the Past' then return end
    if (tonumber(safeCall(function() return echo.Distance3D() end, nil)) or math.huge) > 20 then
        cycle.nextHail = now + 3000
        navToXYZ(echo.X(), echo.Y(), echo.Z(), 12, 45000, function()
            return state.mythicRepeat == cycle and not isDroidBotFeigning()
                and safeCall(function() return mq.TLO.Me.Dead() end, false) ~= true
        end, function(arrived, reason)
            if not arrived and state.mythicRepeat == cycle then
                cycle.nextHail = mq.gettime() + 2000
                cycle.status = reason or 'Retrying navigation to Echo of the Past.'
            end
        end)
        return
    end
    if mq.TLO.Me.Combat() then mq.cmd('/attack off') end
    if tonumber(mq.TLO.Target.ID()) ~= id then mq.cmdf('/target id %d', id); return end
    if hasRatQuestCrawlExpedition(cycle.title) then
        cycle.echoId = id
        cycle.phase, cycle.status, cycle.requestAt = 'enter', 'Expedition already assigned. Preparing to say ready.', now
        return
    end
    if cycle.offerReady then
        cycle.offerReady, cycle.echoId = nil, id
        cycle.phase, cycle.status, cycle.requestAt = 'enter', 'Waiting for Echo to confirm the Crawl.', now
        mq.cmdf('/say %s', cycle.title)
        return
    end
    if cycle.menuRequested == false then
        cycle.menuRequested = true
        cycle.nextHail = now + 1500
        mq.cmd('/say menu')
        return
    end
    cycle.echoId = id
    cycle.nextHail = now + 5000
    cycle.status = 'Waiting for Echo of the Past to offer the crawl.'
    mq.cmd('/keypress HAIL')
end

function mythicCrawlReplaySeconds(title)
    local wanted = ratQuestCrawlExpeditionKey(title)
    if wanted == '' then return nil end
    local dz = mq.TLO.DynamicZone
    local count = tonumber(safeCall(function() return dz.MaxTimers() end, nil))
    local now = mq.gettime()
    state.crawlReplayObservedUntil = state.crawlReplayObservedUntil or {}
    local seenUntil = state.crawlReplayObservedUntil[wanted]
    local seconds = seenUntil and math.max(0, math.ceil((seenUntil - now) / 1000)) or 0
    local unreadable = count == nil or count < 0
    local observed = 0
    for index = 1, count or 0 do
        local row = safeCall(function()
            local timer = dz.Timer(index)
            return {timer.ExpeditionName(), timer.EventName(), timer.Timer.TotalSeconds()}
        end, nil)
        if not row or type(row[1]) ~= 'string' or trim(row[1]) == '' then
            unreadable = true
        elseif ratQuestCrawlExpeditionKey(row[1]) == wanted then
            local event = trim(tostring(row[2] or '')):lower()
            if event:find('^replay%s+') or event == 'replay' then
                local remaining = tonumber(row[3])
                if remaining then observed = math.max(observed, remaining)
                else unreadable = true end
            elseif event == '' then unreadable = true end
        end
    end
    if observed > 0 then
        state.crawlReplayObservedUntil[wanted] = math.max(seenUntil or now, now + observed * 1000)
        return math.max(seconds, observed)
    end
    if seconds > 0 then return seconds end
    state.crawlReplayObservedUntil[wanted] = nil
    if unreadable then return nil end
    return 0
end

function refreshMythicHunt()
    local hunt = state.mythicHunt
    if not hunt then return true end
    local zoneKey = currentZoneKey()
    if zoneKey and zoneKey ~= hunt.zoneKey then
        stopHealthWatchMode('Mythic Hunt stopped after leaving the crawl zone.')
        if hunt.kind == 'crawl' then noteMythicCrawlInterruption(hunt.title, 'Left the Crawl instance unexpectedly.') end
        if droidBotNotifyStop then droidBotNotifyStop('left the Mythic Crawl zone') end
        return false
    end

    local now = mq.gettime()
    if hunt.kind == 'crawl' and not hunt.finishReason and not hunt.serverCleared
        and not hunt.entryWindowsClosed and hunt.progress and #hunt.progress.objectives > 0 then
        hunt.closeEntryWindowsAt = hunt.closeEntryWindowsAt or (now + 1000)
        if now >= hunt.closeEntryWindowsAt then
            hunt.entryWindowsClosed = true
            for _, name in ipairs({'DynamicZoneWnd', 'TaskWnd'}) do
                if epicWindowOpen(name) then
                    safeCall(function() mq.TLO.Window(name).DoClose() end)
                end
            end
        end
    end
    if hunt.serverCleared then
        hunt.finishReason = hunt.title .. ' complete.'
        hunt.confirmedComplete = true
    end
    if not hunt.finishReason and now >= hunt.nextRead then
        hunt.nextRead = now + 750
        local crawl, reason = readMythicCrawl(hunt.title)
        if not crawl or #crawl.objectives == 0 or crawl.incompleteRead then
            hunt.readFailedAt = hunt.readFailedAt or now
            hunt.pullHoldReason = 'Waiting for Mythic Crawl objectives to reload.'
            if hunt.kind == 'crawl' then
                hunt.nextRead = now + 2000
                if now - hunt.readFailedAt >= 30000 and now >= (hunt.nextReadWarning or 0) then
                    hunt.nextReadWarning = now + 60000
                    echoStatus('warn', 'Crawl objectives are unavailable. Keeping the Crawl active and retrying.')
                end
            elseif now - hunt.readFailedAt >= 5000 then
                hunt.finishReason = reason or 'Mythic Hunt stopped: objectives could not be read.'
            end
        elseif crawl.unsupported then
            hunt.finishReason = 'Unsupported crawl objective: ' .. crawl.unsupported
        elseif crawl.complete then
            hunt.progress = crawl
            hunt.confirmedComplete = true
            hunt.finishReason = crawl.title .. ' complete.'
        else
            if hunt.kind == 'crawl' and hunt.progress and state.huntRouteProbe then
                local previous = hunt.progress
                local changed = previous.quotaPending ~= crawl.quotaPending
                for key in pairs(previous.needed) do
                    if not crawl.needed[key] then changed = true; break end
                end
                if not changed then
                    for key in pairs(crawl.needed) do
                        if not previous.needed[key] then changed = true; break end
                    end
                end
                if changed then state.huntRouteProbe = nil end
            end
            hunt.progress = crawl
            hunt.readFailedAt, hunt.nextReadWarning, hunt.pullHoldReason = nil, nil, nil
        end
    end
    if hunt.finishReason then
        if hunt.confirmedComplete then noteCrawlRunResult(hunt) end
        hunt.pullHoldReason = hunt.finishReason
        if not hunt.farmingLockout then hunt.repeatStatus = nil end
        local base, instance = tostring(hunt.zoneKey):match('^(%d+):(%d+)$')
        local rotation = state.mythicCrawlQueue and state.mythicCrawlQueue.current == hunt.title and state.mythicCrawlQueue
        if hunt.kind == 'crawl' and hunt.confirmedComplete and DROID_RATQUEST_RETURN and base
            and (tonumber(instance) > 0 or hasRatQuestCrawlExpedition(hunt.title)) then
            hunt.farmingLockout = nil
            hunt.repeatStatus = 'Crawl cleared. Leaving the expedition after combat and loot.'
            hunt.pullHoldReason = hunt.repeatStatus
            if next(huntAggroIds()) or isCasting() or healIsPending() or mq.TLO.Me.Combat()
                or (epicWindowOpen and epicWindowOpen('LootWnd')) then return true end
            if holdClearedCrawlExitForCursor(hunt, now) then
                hunt.pullHoldReason = string.format('Cleared crawl: inventorying cursor (%d/3).', hunt.cursorAttempts or 0)
                return true
            end
            stopHealthWatchMode(nil)
            state.mythicRepeat = {
                title = hunt.title, origin = hunt.zoneKey, base = base .. ':0',
                rotation = rotation and true or false,
                exitOnly = not rotation and (not config.ratQuestRepeatMythic or hunt.suppressRepeat),
                cursorAttempts = hunt.cursorAttempts, phase = 'leave', nextExitAt = now, status = 'Leaving the cleared expedition.',
            }
            return false
        end
        hunt.farmingLockout = nil
        if next(huntAggroIds()) == nil then
            if (hunt.kind == 'siege' or hunt.kind == 'trial') and hunt.confirmedComplete then
                hunt.completedAt = hunt.completedAt or now
                if not hunt.lootQueued and config.huntAdvLootEnabled and not config.huntUseNmsLoot and queueAction then
                    hunt.lootQueued = true
                    queueAction({type = 'advloot', reason = 'Mythic boss loot', showWindow = true})
                end
                local lootDelay = tonumber(config.mythicPostClearLootDelayMs) or 0
                if (actionQueueCount and actionQueueCount() > 0)
                    or isCasting()
                    or (epicWindowOpen and epicWindowOpen('LootWnd'))
                    or (epicCursorId and epicCursorId() > 0)
                    or now - hunt.completedAt < lootDelay then
                    hunt.pullHoldReason = 'Activity cleared. Waiting for boss loot before leaving.'
                    return true
                end
            end
            if hunt.kind == 'trial' and not hunt.confirmedComplete and state.mythicSiegeQueue
                and state.mythicSiegeQueue.kind == 'trial' then
                state.mythicSiegeQueue.paused = true
                state.mythicSiegeQueue.status = hunt.finishReason
            end
            if (hunt.kind == 'siege' or hunt.kind == 'trial') and hunt.confirmedComplete and not state.mythicSiegeReturn then
                state.mythicSiegeReturn = {
                    phase = 'leave', instanceZone = hunt.zoneKey, deadline = now + 600000,
                    kind = hunt.kind, status = 'Mythic activity complete. Leaving the expedition.',
                    queueKey = state.mythicSiegeQueue and state.mythicSiegeQueue.currentKey or nil,
                }
            end
            stopHealthWatchMode(hunt.finishReason)
            return false
        end
    end
    return true
end

function pulseMythicSiegeReturn()
    local trip = state.mythicSiegeReturn
    if not trip then return end
    local now = mq.gettime()

    if mq.TLO.Me.Zoning() or isDroidBotFeigning()
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true then return end
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
        trip.status = DROID_RATQUEST_RETURN.status or 'Waiting for the current RatQuest travel to finish.'
        return
    end
    if mq.TLO.Me.Combat() or next(huntAggroIds()) then
        if next(huntAggroIds()) then bazaarNeedsCombatClear() end
        trip.status = 'Waiting for combat to end before leaving the expedition.'
        return
    end
    if isCasting() or (epicWindowOpen and epicWindowOpen('LootWnd')) or (epicCursorId and epicCursorId() > 0) then
        trip.status = 'Waiting for open loot or cursor item before leaving the expedition.'
        return
    end

    local zone = tostring(currentZoneKey() or '')
    local short = tostring(safeCall(function() return mq.TLO.Zone.ShortName() end, '') or ''):lower()
    if short == 'bazaar' then
        state.mythicSiegeReturn = nil
        local queue = state.mythicSiegeQueue
        if queue and trip.queueKey then
            local profiles = mythicBossProfiles(queue.kind)
            queue.completed[trip.queueKey] = true
            queue.currentKey = nil
            queue.status = profiles[trip.queueKey]
                and (profiles[trip.queueKey].name .. ' cleared. Returned to the Bazaar; checking the next selected activity.')
                or 'Siege cleared. Returned to the Bazaar; checking the queue.'
            queue.nextCheck = 0
        end
        if not safeCall(function() return mq.TLO.Me.Sitting() end, false)
            and not safeCall(function() return mq.TLO.Me.Moving() end, false)
            and not isCasting() then
            mq.cmd('/sit')
        end
        echoStatus('success', trip.kind == 'wait'
            and 'Returned to the Bazaar to wait safely for the next Mythic.'
            or 'Mythic activity complete. Returned to the Bazaar hub.')
        return
    end

    if trip.deadline and now >= trip.deadline then
        trip.deadline = now + 600000
        echoStatus('warn', 'Mythic return is taking longer than expected. DroidBot will keep checking.')
    end
    if trip.phase == 'leave' then
        local _, instance = zone:match('^(%d+):(%d+)$')
        if zone == trip.instanceZone and instance and tonumber(instance) > 0 then
            trip.phase, trip.exitAt = 'exit', now
            trip.status = 'Leaving the completed Siege instance.'
            mq.cmd('/dzquit')
            return
        end
        trip.phase = 'hub'
    elseif trip.phase == 'exit' then
        if zone == trip.instanceZone then
            if now - (trip.exitAt or now) >= 30000 then
                trip.exitAt = now
                trip.status = 'Still in the expedition. Retrying the exit.'
                mq.cmd('/dzquit')
            end
            return
        end
        trip.phase = 'hub'
        trip.status = 'Expedition left. Returning to the Bazaar hub.'
    elseif trip.phase == 'hubwait' then
        if now < (trip.arrivalDeadline or now) then
            trip.status = 'Waiting to arrive in the Bazaar hub.'
            return
        end
        trip.phase = 'hub'
        trip.status = 'Bazaar travel did not arrive. Retrying when the AA is ready.'
    end

    local remaining = bagVendorAACooldownRemaining()
    if remaining > 0 then
        trip.status = string.format('Waiting %d seconds for Bazaar and Back to be ready.', remaining)
        return
    end
    if bazaarAABlocked() then
        trip.status = 'Waiting for Bazaar and Back to be ready.'
        return
    end
    local command = trim(config.ratQuestEpicBazaarCommand or '')
    if command == '' then command = '/alt activate 331' end
    if command:sub(1, 1) ~= '/' or command:find('[%c]') then command = '/alt activate 331' end
    trip.phase, trip.status = 'hubwait', 'Using Bazaar and Back.'
    trip.arrivalDeadline = now + 90000
    state.bagVendorLastAAUse = os.time()
    mq.cmd(command)
end

function mythicHuntStartBlock(allowAggro)
    if DROID_EPIC_FARM and state.epicFarmActive and config.ratQuestEpicEnabled then
        return 'Turn off Epic Farm in Settings before starting Mythic Hunt.'
    end
    if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then return 'Wait for RatQuest return to finish.' end
    if isDroidBotFeigning() then return 'Stand up before starting Mythic Hunt.' end
    if mq.TLO.Me.Zoning() or not currentZoneKey() then return 'Wait for the zone to finish loading.' end
    if safeCall(function() return mq.TLO.Me.Hovering() end, false) == true
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true then return 'Respawn before starting Mythic Hunt.' end
    if isCasting() or (not allowAggro and next(huntAggroIds())) then return 'Wait until casting and combat have ended.' end
end

function startMythicHunt(titleFilter, preparedCrawl, allowAggro)
    local blocked = mythicHuntStartBlock(allowAggro)
    if blocked then echoStatus('warn', '%s', blocked); return false end
    local crawl, reason = preparedCrawl
    if not crawl then crawl, reason = readMythicCrawl(titleFilter) end
    if not crawl or #crawl.objectives == 0 or crawl.incompleteRead or crawl.unsupported or crawl.complete then
        echoStatus('warn', '%s', reason or (crawl and crawl.unsupported and ('Unsupported crawl objective: ' .. crawl.unsupported))
            or 'No unfinished readable crawl objectives.')
        return
    end

    local zoneKey = currentZoneKey()
    if not zoneKey or mq.TLO.Me.Zoning() then return end
    if state.activeZoneKey and state.activeZoneKey ~= zoneKey then return false end
    stopHealthWatchMode(nil)
    selectHealthWatchMode('Hunt')
    state.mythicHunt = {title = crawl.title, kind = crawl.kind, zoneKey = zoneKey,
        nextRead = mq.gettime(), progress = crawl}
    startSelectedHealthWatchMode()
    if config.huntEnabled then
        if crawl.kind == 'siege' then state.mythicSiegeTask = {title = crawl.title, zone = zoneKey} end
        echoStatus('info', 'Mythic Hunt active: %s', crawl.title)
        return true
    end
    state.mythicHunt = nil
    return false
end

function healthwatchCommand(...)
    local args = { ... }
    local cmd = trim(args[1] or ''):lower()

    if cmd == '' or cmd == 'gui' or cmd == 'toggle' then
        toggleGUI()
    elseif cmd == 'mini' then
        minimizeGui()
    elseif cmd == 'full' then
        restoreFullGui()
    elseif cmd == 'menu' and trim(args[2] or ''):lower() == 'reset' then
        config.uiHiddenSidebarTabs = {}
        state.uiPages = state.uiPages or {}
        state.uiPages.workspace = 'Settings'
        markConfigDirty()
        restoreFullGui()
        echoStatus('success', 'Sidebar reset.')
    elseif cmd == 'mode' then
        local modeName = trim(args[2] or '')
        if modeName == '' then
            echoStatus('info', 'Current mode: %s. Valid modes: manual, hunt, assist.', healthWatchModeName())
        else
            selectHealthWatchMode(modeName)
            echoStatus('info', 'Selected mode: %s. Click Start when ready.', healthWatchModeName())
        end
    elseif cmd == 'movement' or cmd == 'moveengine' or cmd == 'move' then
        local requested = trim(args[2] or '')
        if requested == '' then
            echoStatus('info', 'Movement engine: %s. Rwarp is disabled; all movement uses MQ2Nav.', movementModeLabel(selectedMovementMode()))
        else
            config.movementMode = normalizeMovementMode(requested)
            config.huntMovementMode = config.movementMode
            markConfigDirty()
            echoStatus('info', 'Rwarp is disabled. Movement is fixed to %s.', movementModeLabel(config.movementMode))
        end
    elseif cmd == 'mythic' then
        if config.ratQuestMythicsEnabled == false then
            echoStatus('info', 'Mythics is disabled in Settings.')
            return
        end
        local sub = trim(args[2] or ''):lower()
        if sub == 'tracker' then
            setMythicTrackerOpen(not config.mythicTrackerOpen)
        elseif sub == 'hunt' then
            startMythicHunt(table.concat(args, ' ', 3))
        elseif sub == 'overnight' then
            local action = trim(args[3] or ''):lower()
            if action == 'stop' or (action == '' and state.mythicOvernight) then
                stopMythicOvernightPipeline(action == 'stopall')
            else
                startMythicOvernightPipeline()
            end
        elseif sub == 'stop' and (state.mythicHunt or state.mythicOvernight) then
            if state.mythicOvernight then stopMythicOvernightPipeline(true)
            else stopHealthWatchMode('Mythic Hunt stopped.') end
        else
            reportMythicCrawl()
        end
    elseif cmd == 'hunt' then
        local sub = trim(args[2] or ''):lower()
        if sub == 'pause' or sub == 'resume' then
            state.huntPullsPaused = sub == 'pause'
            state.huntNoKillPaused = nil
            if sub == 'resume' then resetHuntUnattendedGuard() end
            echoStatus('info', state.huntPullsPaused and 'New pulls paused.' or 'New pulls resumed.')
        else
            toggleHuntEnabled()
        end
    elseif cmd == 'bags' or cmd == 'bagvendor' then
        toggleBagVendor()
    elseif cmd == 'assist' or cmd == 'da' then
        droidAssistCommand(args)
    elseif cmd == 'bots' or cmd == 'bot' then
        local botCmd = trim(args[2] or ''):lower()
        if botCmd == '' or botCmd == 'help' then
            echoStatus('info', 'Bot commands: /droidbot bots [spawn|invite|summon|stance|range]')
        else
            queueAction({ type = 'emubot', command = botCmd })
        end
    elseif cmd == 'formation' or cmd == 'form' then
        local shape = trim(args[2] or 'circle'):lower()
        local distance = tonumber(args[3] or config.emuFormationDistance)
        local direction = trim(args[4] or config.emuFormationDirection or 'north'):lower()
        queueAction({ type = 'emuformation', shape = shape, distance = distance, direction = direction })
    elseif cmd == 'camp' or cmd == 'setcamp' then
        setHuntCampHere()
    elseif cmd == 'clearcamp' then
        clearHuntCamp()
    elseif cmd == 'combat' then
        printCombatReport()
    elseif cmd == 'preset' or cmd == 'presets' then
        local sub = trim(args[2] or 'list'):lower()
        local name = trim(table.concat(args, ' ', 3))
        if sub == 'list' or sub == '' then
            local presets = listConfigPresets()
            if #presets == 0 then
                echoStatus('info', 'No saved presets. Use /droidbot preset save <name>.')
            else
                echoStatus('info', 'Saved presets: %s', table.concat(presets, ', '))
            end
        elseif sub == 'save' then
            local ok, msg = saveConfigPreset(name)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
        elseif sub == 'load' then
            local ok, msg = loadConfigPreset(name)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
        elseif sub == 'delete' or sub == 'rm' then
            local ok, msg = deleteConfigPreset(name)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
        elseif sub == 'import' or sub == 'copy' then
            local ok, msg = importCharacterProfile(name)
            echoStatus(ok and 'success' or 'warn', '%s', msg)
        else
            echoStatus('info', 'Preset commands: /droidbot preset [list|save <name>|load <name>|delete <name>|import <char>]')
        end
    elseif cmd == 'status' or cmd == 'report' then
        printStatusReport()
    elseif cmd == 'update' then
        local sub = trim(args[2] or ''):lower()
        if not state.scriptUpdater or not state.scriptUpdater.trigger then
            echoStatus('warn', 'Updater module is not loaded.')
        elseif sub == 'check' then
            if state.scriptUpdater.trigger(true) then echoStatus('info', 'Checking GitHub for DroidBot updates...')
            else echoStatus('warn', 'An update check is already running.') end
        else
            if state.scriptUpdater.trigger(false) then echoStatus('info', 'Updating DroidBot from GitHub...')
            else echoStatus('warn', 'An update is already running.') end
        end
    elseif cmd == 'logclear' or cmd == 'clearlog' or cmd == 'consoleclear' or cmd == 'clearconsole' then
        state.eventLog = {}
        state.eventLogLastDrawEntry = nil
        echoStatus('success', 'Console cleared.')
    elseif cmd == 'help' then
        echoStatus('info', 'Commands: /droidbot [gui|mini|full|mode|movement|hunt|mythic|bags|assist|bots|form|camp|clearcamp|combat|preset|status|update|consoleclear|menu reset] (/healthwatch also works).')
    else
        echoStatus('warn', 'Unknown /droidbot option: %s. Use /droidbot help.', cmd)
    end
end
mq.bind('/healthwatch', healthwatchCommand)
mq.bind('/droidbot', healthwatchCommand)

-- Manual dex movement: record the current target's X/Y/Z, move to it with the
-- selected engine, then send configured followers to the same mob location.
-- Toggling huntDexWarpEnabled is not required for the manual command.
function dexWarpNow()
    local tid = tonumber(safeCall(function() return mq.TLO.Target.ID() end, 0) or 0) or 0
    if tid <= 0 then
        echoStatus('warn', 'Dex move: no target. Target a mob first.')
        return
    end

    local tx = tonumber(safeCall(function() return mq.TLO.Target.X() end, 0) or 0) or 0
    local ty = tonumber(safeCall(function() return mq.TLO.Target.Y() end, 0) or 0) or 0
    local tz = tonumber(safeCall(function() return mq.TLO.Target.Z() end, 0) or 0) or 0
    local targetName = safeCall(function() return mq.TLO.Target.CleanName() end, nil)
        or safeCall(function() return mq.TLO.Target.Name() end, 'target')
        or 'target'

    local moved, reason = moveToTargetByMode(tid, targetName, {
        rwarpCmd = config.huntWarpCmd,
        distance = config.navStopDistance or config.huntDesiredDistance,
        status = string.format('Manual move to %s with %s...', targetName, movementModeLabel(selectedMovementMode())),
    })
    if not moved then
        echoStatus('warn', 'Dex move to %s failed. %s', targetName, reason or 'Check the movement command.')
        return
    end

    local sent = sendDexWarpRelay(tx, ty, tz, 'manual')

    if sent == 0 then
        echoStatus('warn', 'Dex move: no enabled followers configured. Add them in Hunting > Dex Movement Relay.')
    end
end
mq.bind('/dexwarp', dexWarpNow)

-- MacroQuest ends the script when a UI callback errors, so the cleanup after the
-- main loop may never run. Release controls here, using only calls that do not yield.
function droidBotEmergencyRelease(reason)
    local function try(fn) pcall(fn) end
    try(function() droidBotLog('error', 'UI crashed: ' .. tostring(reason), true) end)
    try(function() if state.huntOffMeshUnstick then stopHuntOffMeshUnstick() end end)
    try(releaseHuntStick)
    try(function() if state.navInProgress then stopNavigation() end end)
    try(function()
        if config.droidAssistEnabled then
            droidAssistStopMovement(false, true)
        elseif config.huntEnabled then
            mq.cmd('/attack off')
        end
    end)
    try(function()
        if state.mq2MeleeSuspended and state.mq2MeleeResumeCmd and state.mq2MeleeResumeCmd ~= ''
            and not isDroidBotFeigning() then mq.cmd(state.mq2MeleeResumeCmd) end
    end)
    try(function() droidBotNotifyStop('UI error') end)
end

function drawDroidBotGuarded()
    local ok, err = xpcall(drawGui, debug.traceback)
    if ok then return end
    pcall(droidBotEmergencyRelease, err)
    error(err, 0)
end

mq.imgui.init(APP_NAME, drawDroidBotGuarded)
droidBotCombatLog('started')

-- ============================================================
-- MAIN LOOP
-- ============================================================
echoStatus('success', '%s started. Use /droidbot help for commands; bare /droidbot toggles full/mini.', APP_TITLE)

if mq.TLO.Plugin('MQ2Cast').IsLoaded() ~= true then
    echoStatus('warn', 'Warning: MQ2Cast plugin not detected. Load it with /plugin mq2cast.')
end
if mq2MeleeLoaded() then
    echoStatus('info', 'MQ2Melee detected. Compatibility mode will suspend it during hunting/casts when enabled.')
end

function resetZoneLocalState(zoneKey, reloaded)
    local previous = state.activeZoneKey
    if not zoneKey or (zoneKey == previous and not reloaded) then return false end
    local changed = zoneKey ~= previous
    state.activeZoneKey = zoneKey
    if not previous then return false end
    mq.flushevents('DroidHuntSlain')
    mq.flushevents('DroidMezBroken')
    mq.flushevents('DroidLockedDoor')
    state.pendingHuntKills = nil
    state.huntSlainEvidence = nil
    state.huntLastTargetName = nil

    if state.huntOffMeshUnstick then stopHuntOffMeshUnstick() end
    state.huntOffMeshCandidate, state.huntOffMeshAttempts = nil, 0
    state.huntStandoffPoints = nil
    if state.pendingNavRoute then
        finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled by zone or instance change.')
    end
    clearActionQueue()
    resetHuntCombatMonitor()
    state.huntLastTargetId = 0
    state.huntDefenderId = nil
    state.huntBadTargetCooldowns = {}
    state.huntControlledAdds = nil
    state.huntControlRetryAt = nil
    state.huntRestingForMana = false
    state.huntRestingForEndurance = false
    state.huntRestingForHP = false
    state.huntLastKillTime = 0
    state.huntReturnCheckpoint, state.huntLastKillPosition = nil, nil
    state.huntUnattendedProgressAt = mq.gettime()
    state.huntGroupRecoveryHolds = nil
    state.huntLastEngageX, state.huntLastEngageY, state.huntLastEngageZ = nil, nil, nil
    state.huntLastEngageTargetId = 0
    state.lockedDoorBlock = nil
    state.grateStuck, state.necropolisDoors = nil, nil
    state.huntRouteFailures, state.huntRouteFailureZone, state.huntRouteProbe = nil, nil, nil
    state.huntManualSearchNotice = nil
    state.huntLastPullChoice, state.huntBlockedAttacker = nil, nil
    state.defenseNavRetryId = nil
    state.defenseNavRetryAt = nil
    state.lastHuntStickAttemptId = nil
    state.lastHuntMeleePulse = nil
    state.lastHuntPositionPulse = nil
    state.lastPetAssistTargetId = 0
    state.pendingPetSummons = nil
    state.petMissingSince = nil
    state.petBuffStatus = {}
    state.droidAssistLastPulse = nil
    state.assistNavRetryAt = nil
    state.bagVendorNextScanAt = nil
    state.epicLootedCorpses = {}
    state.epicNextCorpseScanAt = 0
    state.epicActionRetryAt = 0
    state.epicActionStatus = nil

    for key in pairs(state.lastAlert) do
        if key:match('^hunt_petattack_%d+$') or key:match('^petassist_%d+$') then
            state.lastAlert[key] = nil
        end
    end
    state.lastAlert.hunt_find = nil
    state.lastAlert.hunt_reacquire = nil
    state.lastAlert.hunt_sit = nil

    local epicArrival = state.epicArrivalZone == zoneKey
    state.epicArrivalZone = nil
    if changed and not epicArrival and config.huntEnabled and (config.huntStopOnZoneChange or state.mythicHunt) then
        local hunt = state.mythicHunt
        stopHealthWatchMode('Hunt stopped after changing zone or instance.')
        if hunt and hunt.kind == 'crawl' then noteMythicCrawlInterruption(hunt.title, 'Left the Crawl instance unexpectedly.') end
        if droidBotNotifyStop then droidBotNotifyStop('zone or instance changed') end
    elseif config.huntEnabled then
        mq.cmd('/attack off')
        state.huntStatus = changed and 'Reacquiring targets after zone or instance change.' or 'Reacquiring targets after zoning.'
    elseif config.droidAssistEnabled then
        droidAssistStopMovement(false, true)
        state.droidAssistStatus = 'Reacquiring master after zone or instance change.'
    end
    return true
end

function pulseDroidBotIdleRecovery(now)
    local hunt, launch = state.mythicHunt, state.mythicLaunch
    local queue = state.mythicSiegeQueue
    local pipe = state.mythicOvernight
    local retryLaunch = not config.huntEnabled and launch and launch.phase == 'error'
        and launch.retryable and queue and not queue.paused and queue.kind == launch.kind
        and queue.currentKey == launch.profileKey
    local recoveringHunt = config.huntEnabled and not launch and not state.epicFarmActive
        and (not state.huntPullsPaused or state.huntNoKillPaused)
        and not (hunt and (hunt.confirmedComplete or hunt.serverCleared or hunt.finishReason or hunt.pullHoldReason))
    local recovery = hunt and state.crawlStuckAttempts
    if hunt and (not recovery or recovery.zone ~= hunt.zoneKey or recovery.title ~= hunt.title) then
        recovery = {zone = hunt.zoneKey, title = hunt.title, attempts = 0}
        state.crawlStuckAttempts = recovery
    end
    local returning = DROID_RATQUEST_RETURN
    local zone = currentZoneKey()
    local eligible = returning and recoveringHunt and zone and zone == state.activeZoneKey
        and (not hunt or (hunt.zoneKey == zone and hunt.kind == 'crawl'))
        and (zone:match(':0$') or (hunt and inRatQuestCrawlExpedition(hunt.title)))
        and safeCall(function() return mq.TLO.Zone.ShortName() end, '') ~= 'bazaar'
        and not returning.trip and not state.deathHold and not state.mythicRepeat and not state.mythicSiegeReturn
        and not state.bagVendorBusy and not (pipe and pipe.paused)
        and not (state.mythicCrawlQueue and state.mythicCrawlQueue.paused)
        and not mq.TLO.Me.Zoning() and not isDroidBotFeigning() and not navigationPaused()
    if eligible then
        local x, y, z = tonumber(mq.TLO.Me.X()), tonumber(mq.TLO.Me.Y()), tonumber(mq.TLO.Me.Z())
        if x and y and z then
            local sample = state.huntStuckRecovery
            if not sample or sample.zone ~= zone or sample.hunt ~= hunt or sample.kill ~= state.huntLastKillTime
                or distance3d(x, y, z, sample.x, sample.y, sample.z) > 20 then
                state.huntStuckRecovery = {x = x, y = y, z = z, zone = zone, hunt = hunt, kill = state.huntLastKillTime, since = now}
            elseif now - sample.since >= config.ratQuestStuckRecoveryMinutes * 60000
                and not mq.TLO.Me.Combat() and not next(huntAggroIds()) and not isCasting() and not healIsPending()
                and not epicWindowOpen('LootWnd') and not holdClearedCrawlExitForCursor(sample, now) then
                if recovery and recovery.attempts >= config.ratQuestCrawlRecoveryAttempts then
                    local reason = string.format('Crawl paused after %d recoveries without a kill. Last failure: no movement or kills.',
                        recovery.attempts)
                    local rotation = state.mythicCrawlQueue
                    if rotation then rotation.paused, rotation.status = true, reason end
                    state.crawlRecoveryPaused = true
                    pauseUnattendedHunt(reason)
                    state.huntUnattendedHold = reason
                    noteCrawlBlocker(reason)
                    recordCrawlRecovery(reason)
                    return
                end
                if not returning:begin(zone, hunt and hunt.title, nil, nil, true) then return end
                if recovery then
                    recovery.attempts = recovery.attempts + 1
                    noteCrawlBlocker('No movement or kills in ' .. hunt.title .. '.')
                    state.crawlRunSummary.recoveries = (state.crawlRunSummary.recoveries or 0) + 1
                    recordCrawlRecovery(string.format('Recovery %d/%d: no movement or kills. Returning via Bazaar.',
                        recovery.attempts, config.ratQuestCrawlRecoveryAttempts))
                end
                stopHealthWatchMode('Hunt stuck. Recovering through Bazaar and Back.', true)
                if navigationActive() then mq.cmd('/nav stop') end
                return
            end
        end
    else
        state.huntStuckRecovery = nil
    end
    local owner = retryLaunch and launch or recoveringHunt and (hunt or 'hunt')
    if not owner or (pipe and pipe.paused) or state.deathHold
        or (state.mythicCrawlQueue and state.mythicCrawlQueue.paused)
        or state.mythicRepeat or state.mythicSiegeReturn or state.bagVendorBusy
        or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
        or state.pendingNavRoute or navigationActive() or navigationPaused()
        or mq.TLO.Me.Zoning() or mq.TLO.Me.Moving() or mq.TLO.Me.Combat()
        or isDroidBotFeigning() or isCasting() or healIsPending() then
        state.huntIdleRecovery = nil
        return
    end

    local zone = currentZoneKey()
    if not zone or state.activeZoneKey ~= zone or (hunt and hunt.zoneKey ~= zone) then
        state.huntIdleRecovery = nil
        return
    end
    local idle = state.huntIdleRecovery
    local progress = state.huntLastKillTime or 0
    if not idle or idle.owner ~= owner or idle.zone ~= zone or idle.progress ~= progress then
        state.huntIdleRecovery = {owner = owner, zone = zone, progress = progress, since = now}
        return
    end
    if now - idle.since < 15 * 60000 then return end
    idle.since = now
    if next(huntAggroIds()) or actionQueueCount() > 0 then return end

    if retryLaunch then
        if mythicSiegeLockoutSeconds(launch.profile) ~= 0 then return end
        state.mythicLaunch = nil
        queue.currentKey, queue.nextCheck = nil, 0
        queue.status = 'Retrying launch after 15 minutes idle.'
        echoStatus('warn', '%s', queue.status)
        return
    end

    if huntRecoveryHoldsPull() then return end
    if state.huntNoKillPaused then
        state.huntPullsPaused = false
        resetHuntUnattendedGuard(now)
    end
    resetZoneLocalState(zone, true)
    state.huntStatus = 'Reacquiring targets after 15 minutes idle.'
    echoStatus('warn', '%s', state.huntStatus)
end

function loadDroidBotModule(name)
    local ok, module = pcall(require, 'DroidBot.' .. name)
    if not ok and mq.luaDir then
        local chunk, err = loadfile(mq.luaDir .. '/DroidBot/' .. name .. '.lua')
        if chunk then ok, module = pcall(chunk)
        else module = err end
    end
    return ok, module
end

function loadEpicTravelNetwork(allowPoP)
    if not mq.luaDir then return end
    local function normalize(label)
        return tostring(label or ''):lower():gsub('^the%s+', ''):gsub('[^%w]', '')
    end
    local cache = state and state.epicTravelGraphCache
    if not cache or cache.luaDir ~= mq.luaDir then
        local plannerChunk = loadfile(mq.luaDir .. '/GPS/route.lua')
        local dataChunk = loadfile(mq.luaDir .. '/GPS/zones.lua')
        if not plannerChunk or not dataChunk then return end
        local planner, data = plannerChunk(), dataChunk()
        if type(planner.hopsTo) ~= 'function' then return end
        local _, exits = planner.index(data, mq.luaDir .. '/../resources/ZoneGuide.yaml')
        local aliases, aliasRank, groups = {}, {}, {}
        local function register(label, short, rank)
            local key = normalize(label)
            rank = tonumber(rank) or 999
            if aliases[key] == nil or rank < (aliasRank[key] or 999) then
                aliases[key] = short
                aliasRank[key] = rank
            elseif aliases[key] ~= short and rank == aliasRank[key] then
                aliases[key] = false
            end
        end
        for _, entry in ipairs(data.zones) do
            local expRank = tonumber(entry[3]) or 99
            local fullName = tostring(entry[2] or '')
            register(entry[1], entry[1], 0)
            register(fullName, entry[1], expRank)
            local noParen = fullName:gsub('%s+%b()$', '')
            if noParen ~= fullName then register(noParen, entry[1], expRank + 0.05) end
            local noSub = noParen:gsub('[,:].*$', '')
            if noSub ~= noParen and #noSub >= 4 then register(noSub, entry[1], expRank + 0.1) end
            local noPoss = noSub:gsub("['`]s(%W)", '%1'):gsub("['`]s$", '')
            if noPoss ~= noSub then register(noPoss, entry[1], expRank + 0.15) end
            local noPossFull = noParen:gsub("['`]s(%W)", '%1'):gsub("['`]s$", '')
            if noPossFull ~= noParen then register(noPossFull, entry[1], expRank + 0.15) end
            local noOf = noSub:gsub('%s+of%s+the%s+', ' '):gsub('%s+of%s+', ' ')
            if noOf ~= noSub then register(noOf, entry[1], expRank + 0.2) end
            groups[entry[1]] = data.expansions and data.expansions[entry[3]]
        end
        aliases.lowerguk, aliases.highpasshold = 'gukbottom', 'highpasshold'
        aliases.westfreeport, aliases.eastfreeport, aliases.northfreeport = 'freportw', 'freporte', 'freportn'
        aliases.westkarana, aliases.westcommonlands, aliases.hole = 'qey2hh1', 'commons', 'hole'
        aliases.ruinsofsebilis, aliases.oldsebilis, aliases.sebilis = 'sebilis', 'sebilis', 'sebilis'
        aliases.northkaladim, aliases.southkaladim = 'kaladimb', 'kaladima'
        aliases.northernkaladim, aliases.southernkaladim = 'kaladimb', 'kaladima'
        aliases.felwithe, aliases.northernfelwithe, aliases.southernfelwithe = 'felwithea', 'felwithea', 'felwitheb'
        aliases.northro, aliases.southro, aliases.oceanoftears = 'nro', 'sro', 'oot'
        aliases.planeofhate, aliases.splitpaw, aliases.rathemountains = 'hateplane', 'paw', 'rathemtn'
        aliases.lairofthesplitpaw, aliases.splitpawlair = 'paw', 'paw'
        aliases.feerrott, aliases.kithicorforest, aliases.innothuleswamp = 'feerrott', 'kithicor', 'innothule'
        aliases.mistythicket, aliases.befallen, aliases.arena = 'misty', 'befallen', 'arena'
        aliases.steamfontmountains, aliases.toxxuliaforest = 'steamfont', 'tox'
        aliases.kaeldrakkel, aliases.cobaltscar, aliases.tacvithebrokentemple = 'kael', 'cobaltscar', 'tacvi'
        aliases.dulakharbor, aliases.dulaksharbor, aliases.harborofdulak = 'dulak', 'dulak', 'dulak'
        aliases.torgiranmines, aliases.cryptofnadox, aliases.hatesfury = 'torgiran', 'nadox', 'hatesfury'
        aliases.castleofmistmoore, aliases.estateofunrest, aliases.unrest = 'mistmoore', 'unrest', 'unrest'
        aliases.permafrostcaverns, aliases.permafrostkeep = 'permafrost', 'permafrost'
        aliases.cityofguk, aliases.upperguk, aliases.oldguk = 'guktop', 'guktop', 'gukbottom'
        aliases.liberatedcitadelofrunnyeye, aliases.runnyeye = 'runnyeye', 'runnyeye'
        aliases.accursedtempleofcazicthule = 'cazicthule'
        cache = {luaDir = mq.luaDir, planner = planner, exits = exits, aliases = aliases, groups = groups}
        if state then state.epicTravelGraphCache = cache end
    end
    local enabled = {}
    local file = mq.configDir and io.open(mq.configDir .. '/RatQuestGPS-expansions.txt', 'r')
    if file then
        for line in file:lines() do
            local label, value = line:match('^(.-)=(%d)$')
            if label then enabled[label] = value == '1' end
        end
        file:close()
    end
    local aliases, groups = cache.aliases, cache.groups
    return {
        planner = cache.planner,
        exits = cache.exits,
        enabled = function(short)
            local group = groups[short]
            if enabled[group] ~= nil then return enabled[group] end
            if allowPoP then return true end
            return group ~= 'Planes of Power'
        end,
        lookup = function(label)
            if type(label) ~= 'string' then return nil end
            local base = label:gsub('%s*%[Current Zone%]$', ''):gsub('%s+%b()$', '')
            local noSub = base:gsub('%s+%-%s+.*$', ''):gsub('[,:].*$', '')
            local noPoss = noSub:gsub("['`]s(%W)", '%1'):gsub("['`]s$", '')
            return aliases[normalize(label)]
                or aliases[normalize(base)]
                or aliases[normalize(noSub)]
                or aliases[normalize(noPoss)]
                or nil
        end,
    }
end

DROID_EPIC_CLASSES = {
    'bard', 'beastlord', 'cleric', 'druid', 'enchanter',
    'magician', 'monk', 'necromancer', 'paladin', 'ranger',
    'rogue', 'shadowknight', 'shaman', 'warrior', 'wizard',
}

function loadDroidBotWaystones()
    local ringsOK, rings = loadDroidBotModule('ratquest_waystones')
    if ringsOK and type(rings) == 'table' and type(rings.new) == 'function' then
        DROID_WAYSTONES = rings.new(mq, {
            enabled = function() return config.ratQuestWaystonesEnabled end,
            zone = function()
                if not mq.TLO.Me.Zoning() then return mq.TLO.Zone.ShortName() end
            end,
            position = getMePosition,
            positions = function() return config.ratQuestWaystonePositions end,
            dirty = markConfigDirty,
            hasTravel = function() return mq.TLO.Plugin('MQ2EasyFind').IsLoaded() == true end,
            canMove = function()
                return healthWatchActiveModeName() == 'Manual' and not navReadinessError()
                    and not navigationActive() and not navigationPaused() and not state.pendingNavRoute
                    and not state.bagVendorBusy and not isCasting() and not healIsPending()
                    and not (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
                    and not mq.TLO.Me.Combat() and next(huntAggroIds()) == nil
            end,
            canContinue = function()
                return healthWatchActiveModeName() == 'Manual' and not isCasting() and not healIsPending()
                    and not (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip)
                    and not mq.TLO.Me.Combat() and next(huntAggroIds()) == nil
            end,
            navigate = function(point, keepGoing, finished)
                return navToXYZ(point.x, point.y, point.z, 1, 120000, keepGoing, finished)
            end,
        })
        mq.event('DroidWaystoneHint', '#*#a waystone hums with planar energy#*#', function(line)
            DROID_WAYSTONES:hint(line)
        end, {keepLinks = true})
    end
end

function loadDroidBotEpics()
    local epicOK, epic = loadDroidBotModule('epic_farm')
    if epicOK and type(epic) == 'table' and type(epic.new) == 'function' then
        local routes = {}
        for _, class in ipairs(DROID_EPIC_CLASSES) do
            local ok, route = loadDroidBotModule('epic_' .. class)
            if ok and type(route) == 'table' then routes[class] = route end
        end
        if routes.rogue and routes.shaman then
            local chunk, err = loadfile(mq.luaDir .. '/DroidBot/epic_ratquest_shortcuts.lua')
            local ok, shortcuts = false, err
            if chunk then ok, shortcuts = pcall(chunk, routes.rogue, routes.shaman) end
            if ok then
                for class, route in pairs(shortcuts) do routes[class] = route end
            else
                echoStatus('warn', 'RatQuest Epic shortcuts unavailable: %s', tostring(shortcuts))
            end
        end
        DROID_EPIC_FARM = epic.new(mq, routes, function() return config end, loadEpicTravelNetwork,
            function(message) echoStatus('warn', '%s', message) end)
    else
        echoStatus('warn', 'Epic Farm could not load: %s', tostring(epic))
    end
end

function syncDroidBotRatQuestModules()
    if not state.ratQuestModules then return end
    local needsTravel = config.ratQuestMythicsEnabled ~= false or config.ratQuestEpicEnabled == true
        or (config.ratQuestReturn and config.ratQuestReturn.enabled == true)
    if state.ratQuestTravelRequested ~= needsTravel then
        state.ratQuestTravelRequested = needsTravel
        if needsTravel and not DROID_RATQUEST_RETURN then loadRatQuestReturn() end
    end
    local mythics = config.ratQuestMythicsEnabled ~= false and DROID_RATQUEST_RETURN ~= nil
    if state.mythicsRequested ~= mythics then
        local wasEnabled = state.mythicsRequested
        state.mythicsRequested = mythics
        if mythics then
            loadDroidBotMythicProfiles()
            registerDroidBotMythicEvents()
        elseif wasEnabled then
            for _, event in ipairs({'DroidCrawlStatus', 'DroidCrawlTaskUpdated', 'DroidMythicCleared',
                'DroidMythicTrialCleared', 'DroidMythicSiegeCleared', 'DroidMythicSiegeOffer', 'DroidMythicOffer'}) do
                mq.unevent(event)
            end
            local traveling = state.mythicLaunch or state.mythicRepeat or state.mythicSiegeReturn
            state.mythicCrawlQueue, state.mythicSiegeQueue, state.mythicOvernight = nil, nil, nil
            state.mythicLaunch, state.mythicRepeat, state.mythicSiegeReturn = nil, nil, nil
            if traveling and not state.epicFarmActive and DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
                DROID_RATQUEST_RETURN:cancel('Mythics disabled.')
            end
            config.ratQuestCrawlCheckpoint = nil
            markConfigDirty()
            if state.mythicHunt then stopHealthWatchMode('Mythics disabled.') end
            DROIDBOT_MYTHIC_CRAWLS, DROIDBOT_MYTHIC_CRAWLS_BY_TITLE = {}, {}
            DROIDBOT_MYTHIC_SIEGE_PROFILES, DROIDBOT_MYTHIC_TRIAL_PROFILES = {}, {}
        end
    end
    local waystones = config.ratQuestWaystonesEnabled == true
    if state.waystonesRequested ~= waystones then
        state.waystonesRequested = waystones
        if waystones then
            loadDroidBotWaystones()
        elseif DROID_WAYSTONES then
            local ownsRoute = DROID_WAYSTONES.ringRoute
            DROID_WAYSTONES:stopTour('Waystones disabled.')
            if ownsRoute and state.pendingNavRoute then state.pendingNavRoute.cancelRequested = true end
            mq.unevent('DroidWaystoneHint')
            DROID_WAYSTONES = nil
            state.stopWaystoneTour = nil
        end
    end
    local epics = config.ratQuestEpicEnabled == true
    if state.epicsRequested ~= epics then
        state.epicsRequested = epics
        if epics then
            loadDroidBotEpics()
        elseif DROID_EPIC_FARM then
            if state.epicFarmActive then
                if DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip then
                    DROID_RATQUEST_RETURN:cancel('Epics disabled.')
                end
                stopHealthWatchMode('Epics disabled.')
            end
            DROID_EPIC_FARM = nil
        end
    end
    if not needsTravel and DROID_RATQUEST_RETURN and not DROID_RATQUEST_RETURN.trip then
        DROID_RATQUEST_RETURN = nil
    end
end

function loadRatQuestReturn()
    local expeditionOK, expedition = loadDroidBotModule('ratquest_expedition')
    if not expeditionOK then echoStatus('warn', 'Expedition travel could not load: %s', tostring(expedition)) end
    local ok, module = loadDroidBotModule('ratquest_return')
    if not ok or type(module) ~= 'table' or type(module.new) ~= 'function' then
        echoStatus('warn', 'RatQuest Return could not load: %s', ok and 'invalid module' or tostring(module))
        return
    end
    DROID_RATQUEST_RETURN = module.new(mq, {
        settings = function() return config.ratQuestReturn end,
        expedition = expeditionOK and expedition,
        dirty = markConfigDirty,
        onBazaarAA = function() state.bagVendorLastAAUse = os.time() end,
        message = function(level, text)
            if state.mythicCrawlQueue or state.mythicRepeat or (DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip
                and DROID_RATQUEST_RETURN.trip.recoverStuck) then recordCrawlRecovery(text) end
            echoStatus(level, '%s', text)
        end,
        navActive = navigationActive,
        navPaused = navigationPaused,
        canRetry = function()
            return healthWatchActiveModeName() == 'Manual' and not mq.TLO.Me.Zoning()
                and safeCall(function() return mq.TLO.Me.Hovering() end, false) ~= true
                and safeCall(function() return mq.TLO.Me.Dead() end, false) ~= true
                and not isDroidBotFeigning() and not isCasting()
                and not navigationActive() and next(huntAggroIds()) == nil
        end,
        clearAttackers = bazaarNeedsCombatClear,
        inDanger = function()
            return isDroidBotFeigning() or isCasting() or next(huntAggroIds()) ~= nil
        end,
        readyToResume = function(mythicTitle)
            if not mythicTitle then return true end
            local crawl = readMythicCrawl(mythicTitle)
            if not crawl or #crawl.objectives == 0 or crawl.incompleteRead then
                return false, 'Waiting for the Mythic Crawl objectives to load.'
            end
            if crawl.unsupported then return false, 'Unsupported Mythic objective: ' .. crawl.unsupported, true end
            if crawl.complete then return false, crawl.title .. ' is already complete.', true end
            return true, nil, false, crawl
        end,
        resume = function(zone, mythicTitle, checkpoint, crawl, epicFarm)
            resetZoneLocalState(zone, true)
            state.zoneReloadPending = false
            if mythicTitle then
                if startMythicHunt(mythicTitle, crawl, true) and state.mythicCrawlQueue then
                    state.mythicCrawlQueue.current = mythicTitle
                    state.mythicCrawlQueue.resumeTitle, state.mythicCrawlQueue.resumeTravelTitle = nil, nil
                    for i, entry in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                        if entry.title == mythicTitle then state.mythicCrawlQueue.lastIndex = i; break end
                    end
                end
            else
                config.botMode = 'Hunt'
                startSelectedHealthWatchMode()
                if config.huntEnabled and epicFarm and config.ratQuestEpicEnabled then state.epicFarmActive = true end
            end
            if config.huntEnabled and checkpoint and checkpoint.zone == zone then
                state.huntReturnCheckpoint = checkpoint
            end
            return config.huntEnabled == true
        end,
    })
end

function markDroidBotDeathNotice()
    if config.huntEnabled then state.deathNotice = true end
end

mq.event('DroidDeathNotice', 'You have been slain by #*#!', markDroidBotDeathNotice)
mq.event('DroidHitMe', '#*# YOU for #*# of damage#*#', noteDroidBotHit)
mq.event('DroidMissedMe', '#*# tries to #*# YOU, but #*#', noteDroidBotHit)
function markDroidMythicCleared(_, zone, kind)
    local hunt = state.mythicHunt
    local prefix = 'Mythic ' .. kind:gsub('^%l', string.upper) .. ': '
    local title = prefix .. zone
    local zoneKey = currentZoneKey()
    if kind == 'crawl' and config.huntEnabled and config.ratQuestRepeatMythic and DROID_RATQUEST_RETURN
        and not state.epicFarmActive and not state.mythicCrawlQueue and not state.mythicLaunch
        and not state.mythicSiegeQueue and not (hunt and hunt.suppressRepeat)
        and zoneKey and (not hunt or (hunt.kind == 'crawl' and hunt.title:lower() == title:lower())) then
        local entry = DROIDBOT_MYTHIC_CRAWLS_BY_TITLE[title:lower()]
        if entry and config.ratQuestCrawlSelected[entry.title]
            and mythicProfileInZone(entry) and (not zoneKey:match(':0$') or inRatQuestCrawlExpedition(entry.title)) then
            local index
            for i, candidate in ipairs(DROIDBOT_MYTHIC_CRAWLS) do
                if candidate == entry then index = i; break end
            end
            hunt = hunt or {
                title = entry.title, kind = 'crawl', zoneKey = zoneKey,
                progress = {title = entry.title, kind = 'crawl', objectives = {}, needed = {}, complete = true},
            }
            state.mythicHunt = hunt
            state.mythicCrawlQueue = {current = hunt.title, lastIndex = index, status = 'Crawl cleared. Checking the rotation.'}
        end
    end
    if hunt and hunt.kind == kind and hunt.title:lower() == title:lower() and zoneKey == hunt.zoneKey then
        hunt.serverCleared = true
        if kind == 'crawl' and state.pendingNavRoute and not next(huntAggroIds()) then
            local route = state.pendingNavRoute
            finishNavigation(route, false, 'Navigation cancelled: Crawl cleared.')
        end
    end
end
function registerDroidBotMythicEvents()
    mq.event('DroidCrawlStatus', '[mythic] Mythic Crawl: #*#', captureRatQuestCrawlStatus)
    mq.event('DroidCrawlTaskUpdated', "Your task 'Mythic Crawl: #*#' has been updated.", function()
        if state.mythicHunt and state.mythicHunt.kind == 'crawl' then state.mythicHunt.nextRead = 0 end
    end)
    mq.event('DroidMythicCleared', 'Mythic Crawl: #1# is cleared!', function(line, zone)
        markDroidMythicCleared(line, zone, 'crawl')
    end)
    mq.event('DroidMythicTrialCleared', 'Mythic Trial: #1# is cleared!', function(line, boss)
        markDroidMythicCleared(line, boss, 'trial')
    end)
    mq.event('DroidMythicSiegeCleared', 'Mythic Siege: #1# is cleared!', function(line, zone)
        markDroidMythicCleared(line, zone, 'siege')
    end)
    mq.event('DroidMythicSiegeOffer', '#*#', captureDroidMythicSiegeLinks, {keepLinks = true})
    mq.event('DroidMythicOffer', '#*#', function(line)
        local cycle = state.mythicRepeat
        if not cycle or not cycle.echoId or tonumber(mq.TLO.Target.ID()) ~= cycle.echoId
            or currentZoneKey() ~= cycle.base then return end
        local lower = tostring(line or ''):lower()
        if isDroidMythicChatSpoof(lower) then return end
        if cycle.phase == 'enter' then
            local title = cycle.title:sub(#'Mythic Crawl: ' + 1):lower()
            local echoPrompt = lower:find('echo of the past tells you', 1, true)
                and lower:find('when you are', 1, true) and lower:find('ready', 1, true)
                and lower:find('proceed into the portal', 1, true)
            if not cycle.readySent and (echoPrompt or (lower:find(title, 1, true) and lower:find('is ready', 1, true))) then
                cycle.ready = true
            end
            return
        end
        if cycle.phase ~= 'echo' then return end
        if cycle.menuRequested == nil and lower:find('choose in the window', 1, true) and lower:find('menu', 1, true) then
            cycle.menuRequested, cycle.nextHail = false, 0
        end
        if not lower:find(cycle.title:lower(), 1, true) then return end
        if lower:find('[' .. cycle.title:lower() .. ']', 1, true)
            or lower:find('is ready', 1, true) then
            cycle.offerReady, cycle.nextHail = true, 0
            return
        end
        local separator = string.char(18)
        for payload in tostring(line):gmatch(separator .. '(.-)' .. separator) do
            if #payload > 77 and tonumber(payload:sub(2, 9), 16) == 999999
                and trim(payload:sub(78):gsub('[%c\127]', '')):lower() == cycle.title:lower() then
                cycle.offerReady, cycle.nextHail = true, 0
                return
            end
        end
    end, {keepLinks = true})
end
mq.event('DroidDeathNoticeShort', 'You died.', markDroidBotDeathNotice)
mq.event('DroidHealCannotAffectNpc', 'That spell can not affect this target NPC.#*#', function()
    if state.selfHealThroughActive then state.selfHealThroughRejected = true end
end)

-- ============================================================
-- DISCONNECT HANDLER
-- ============================================================
-- When the game state drops out of INGAME (server kick, link-dead, crash to
-- character select), use AutoLogin's ReRun to reconnect automatically.
-- Checked once per second from the main loop.
function checkDroidBotDisconnect()
    if not config.disconnectHandlerEnabled then return false end
    local now = mq.gettime()
    if now - (state.lastDisconnectCheck or 0) < 1000 then return false end
    state.lastDisconnectCheck = now
    local gameState = safeCall(function() return mq.TLO.EverQuest.GameState() end, 'INGAME')
    if gameState == 'INGAME' then return false end
    -- Not in game — attempt recovery via AutoLogin
    if droidBotLog then droidBotLog('warn', 'Disconnect detected (GameState=' .. tostring(gameState) .. '). Attempting AutoLogin recovery.', true) end
    state.disconnectRecoveries = (state.disconnectRecoveries or 0) + 1
    local hasAutoLogin = safeCall(function() return mq.TLO.AutoLogin ~= nil end, false)
    if hasAutoLogin and not safeCall(function() return mq.TLO.AutoLogin.Active() end, false) then
        safeCall(function() mq.TLO.AutoLogin.Profile.ReRun() end)
    end
    -- Wait up to 30 seconds for the game to come back
    mq.delay(2000)
    mq.delay(30000, function()
        return safeCall(function() return mq.TLO.EverQuest.GameState() end, '') == 'INGAME'
    end)
    mq.delay(2000)
    local recovered = safeCall(function() return mq.TLO.EverQuest.GameState() end, '') == 'INGAME'
    if recovered then
        if droidBotLog then droidBotLog('success', 'Reconnected after disconnect. Total recoveries: ' .. state.disconnectRecoveries, true) end
        -- Allow config and zone state to re-initialize
        state.configLoaded = false
        state.zoneReloadPending = true
    else
        if droidBotLog then droidBotLog('error', 'AutoLogin recovery failed. GameState: ' .. tostring(safeCall(function() return mq.TLO.EverQuest.GameState() end, '?')), true) end
        state.running = false
    end
    return true
end

-- ============================================================
-- "TOO CLOSE" EVENT HANDLER
-- ============================================================
-- When the game says "You are too close to your target", briefly step back so
-- the character can swing or cast again. Uses the existing backstep
-- infrastructure (/keypress back) instead of re-issuing stick.
mq.event('DroidTooClose', '#*#You are too close#*#', function()
    if not config.huntTooCloseStepBack then return end
    if not config.huntEnabled and not config.droidAssistEnabled then return end
    if mq.TLO.Me.Zoning() or isDroidBotFeigning() then return end
    local now = mq.gettime()
    if now < (state.tooCloseBackstepUntil or 0) then return end
    state.tooCloseBackstepUntil = now + 1500 -- debounce: at most once per 1.5s
    if droidBotLog then droidBotLog('info', 'Stepping back: too close to target.') end
    mq.cmd('/keypress back hold')
    mq.delay(config.huntBackstepMs or 350)
    mq.cmd('/keypress back')
end)

function checkDroidBotDeathHold()
    local dead = safeCall(function() return mq.TLO.Me.Hovering() end, false) == true
        or safeCall(function() return mq.TLO.Me.Dead() end, false) == true
        or (DROID_RATQUEST_RETURN and safeCall(function() return mq.TLO.Window('RespawnWnd').Open() end, false) == true)
    if not dead and not state.deathNotice then
        state.deathHold = false
        return false
    end
    state.deathNotice = nil
    if not state.deathHold then
        state.deathHold = true
        local returning = DROID_RATQUEST_RETURN
        if returning and returning.trip then
            returning:cancel('RatQuest return stopped after another death.')
            returning = nil
        end
        if returning and (not config.huntEnabled or state.huntPullsPaused
            or (config.ratQuestReturn and config.ratQuestReturn.enabled ~= true)) then returning = nil end
        local hunt = state.mythicHunt
        local mythicTitle = hunt and hunt.title
        local checkpoint = state.huntLastKillPosition
        local epicFarm = state.epicFarmActive
        local wasAutomating = config.huntEnabled or config.droidAssistEnabled or config.bagVendorEnabled
        if droidBotLog then droidBotLog('death', 'Character died.', true) end
        stopHealthWatchMode(returning and 'DroidBot paused after death. Checking RatQuest return.'
            or 'DroidBot paused after death. Start a mode again after recovering.')
        if returning and hunt and hunt.kind == 'crawl' then
            noteMythicCrawlInterruption(mythicTitle, 'Could not resume the original Crawl after death.')
        end
        local returnStarted = returning and returning:begin(state.activeZoneKey or currentZoneKey(), mythicTitle, checkpoint, epicFarm)
        if returnStarted and state.dirty then
            state.dirty = not saveConfig()
        end
        if not returnStarted and state.mythicSiegeQueue and state.mythicSiegeQueue.currentKey then
            state.mythicSiegeQueue.paused = true
            state.mythicSiegeQueue.currentKey = nil
            state.mythicSiegeQueue.status = 'Queue paused after death (Expedition return unavailable).'
        end
        if wasAutomating and droidBotNotifyStop then
            droidBotNotifyStop(returnStarted and 'death; attempting RatQuest return' or 'death')
        end
        clearActionQueue()
        resetHuntCombatMonitor()
        state.huntLastTargetId = 0
        state.huntDefenderId = nil
        state.pendingPetSummons = nil
        if state.pendingNavRoute then finishNavigation(state.pendingNavRoute, false, 'Navigation cancelled by death.') end
        state.bagVendorTravel = nil
        state.bagVendorTrip = nil
        state.bagVendorBusy = false
        config.bagVendorEnabled = false
    end
    return dead
end

state.lastScan = state.lastScan or 0
state.saveDebounceMs = state.saveDebounceMs or 500
if mq.luaDir then
    local chunk = loadfile(mq.luaDir .. '/DroidBot/update.lua')
    state.scriptUpdater = chunk and chunk()
end
-- A runtime error must still reach the cleanup below.
local loopOk, loopError = xpcall(function()
    while state.running do
        if state.scriptUpdater then state.scriptUpdater.pulse(mq, 'DroidBot') end
        if checkDroidBotDisconnect() then goto continueMainLoop end
        local profilePath = droidBotProfilePath()
        if profilePath and not state.configLoaded and not mq.TLO.Me.Zoning() then
            state.configProfilePath = profilePath
            loadConfig()
            local server = safeCall(function() return mq.TLO.EverQuest.Server() end, '')
            state.ratQuestModules = trim(tostring(server)):lower() == 'ratquest'
            state.configLoaded = true
            state.dirty = false
        end
        if state.ratQuestModules and profilePath == state.configProfilePath then syncDroidBotRatQuestModules() end
        -- Cast messages are otherwise read only during attack casts and would queue up.
        pumpHuntCastEvents()
        checkCrawlTravelExpedition()
        openStuckGrate()
        mq.doevents('DroidDeathNotice')
        mq.doevents('DroidDeathNoticeShort')
        if state.mythicsRequested then
            mq.doevents('DroidCrawlStatus')
            mq.doevents('DroidCrawlTaskUpdated')
            mq.doevents('DroidMythicCleared')
            mq.doevents('DroidMythicTrialCleared')
            mq.doevents('DroidMythicSiegeCleared')
            -- These two events match every chat line. Discard them when idle so the
            -- pending queue cannot grow for the whole session.
            if state.mythicRepeat and (state.mythicRepeat.phase == 'echo' or state.mythicRepeat.phase == 'enter') then
                mq.doevents('DroidMythicOffer')
            elseif mq.flushevents then
                mq.flushevents('DroidMythicOffer')
            end
            if state.mythicLaunch and (state.mythicLaunch.phase == 'echo' or state.mythicLaunch.phase == 'start') then
                mq.doevents('DroidMythicSiegeOffer')
            elseif mq.flushevents then
                mq.flushevents('DroidMythicSiegeOffer')
            end
        end
        local holdingDeath = checkDroidBotDeathHold()
        if mq.TLO.Me.Zoning() then
            if DROID_RATQUEST_RETURN then DROID_RATQUEST_RETURN:zoning() end
            state.zoneReloadPending = true
            pollBagVendorTravel(true, false)
            state.pendingPetSummons = nil
            releaseHuntStick()
            local route = state.pendingNavRoute
            if route then finishNavigation(route, false, 'Navigation cancelled by zoning.') end
            mq.delay(DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN.trip and 100 or 1000)
        elseif holdingDeath then
            if DROID_RATQUEST_RETURN then DROID_RATQUEST_RETURN:pulse(true) end
            mq.delay(250)
        elseif profilePath and profilePath == state.configProfilePath and pulseBazaarFeignEscape() then
            mq.delay(100)
        elseif isDroidBotFeigning() then
            if not pollHuntFeignRecovery() and not state.feignHold then
                state.feignHold = true
                local wasAutomating = config.huntEnabled or config.droidAssistEnabled or config.bagVendorEnabled
                stopHealthWatchMode('DroidBot paused after feign death. Stand up and start a mode when ready.', true)
                if wasAutomating then droidBotNotifyStop('paused after feign death') end
                clearActionQueue()
                config.bagVendorEnabled = false
            end
            mq.delay(100)
        elseif not profilePath then
            state.zoneReloadPending = true
            pollBagVendorTravel(false, false)
            mq.delay(500)
        elseif state.configProfilePath and profilePath:lower() ~= state.configProfilePath:lower() then
            state.profileChanged = true
            state.running = false
            echoStatus('warn', 'Character or server changed. Restart DroidBot to load the new profile.')
            if config.huntEnabled or config.droidAssistEnabled then droidBotNotifyStop('character or server changed') end
        elseif DROID_RATQUEST_RETURN and DROID_RATQUEST_RETURN:pulse(false, currentZoneKey()) then
            -- Nothing else runs while travelling: no fighting or heals, just get zoned.
            mq.delay(100)
        elseif state.configLoaded and tryHuntEmergencyFeign() then
            -- The next loop observes feign and runs the normal Hunt pause.
        else
            local now = mq.gettime()
            local zoneKey = currentZoneKey()
            if zoneKey then
                if resetZoneLocalState(zoneKey, state.zoneReloadPending) then
                    state.lastScan = now - config.checkIntervalMs
                end
                state.zoneReloadPending = false
            end
            state.feignHold = false
            if state.huntFeignRecovery then
                state.huntFeignRecovery = nil
                state.lastAlert.hunt_find = nil
                state.lastScan = now - config.checkIntervalMs
            end
            handleHuntEnabledSideEffects()
            syncMQ2MeleeForHunt()
            updateProgressMetrics(false)
            if config.autoAASpend or state.aaCatalogRequest or state.aaSpending then pulseAASpendingSafely(now) end
            if now - (state.lastSelfHealScan or 0) >= 100 then
                state.lastSelfHealScan = now
                local hp = tonumber(mq.TLO.Me.PctHPs()) or 0
                huntHealthRecoveryPending(hp)
                checkSelfHealItems(hp)
                checkMe(hp)
            end
            local petBuffDue = config.petFeaturesEnabled and config.autoPetBuff and (now - state.lastPetBuffScan) >= config.petBuffScanIntervalMs
            local playerBuffDue = config.autoPlayerBuff and (now - state.lastPlayerBuffScan) >= config.playerBuffScanIntervalMs
            if (petBuffDue or playerBuffDue) and not healIsPending() and not isCasting() and routineBuffsAllowed() then
                if petBuffDue then
                    state.lastPetBuffScan = now
                    checkPetBuffs()
                end
                if playerBuffDue then
                    state.lastPlayerBuffScan = now
                    checkPlayerBuffs()
                end
            end
            if (now - state.lastScan) >= config.checkIntervalMs then
                state.lastScan = now
                if config.petFeaturesEnabled then
                    checkPendingPetSummons(now)
                    for i, name in ipairs(config.petNames) do
                        if hasSpell(name) then checkPet(name, i) end
                    end
                    checkPetDistances()
                    checkPetAssist()
                end
                if not healIsPending() then
                    checkHunting()
                    checkDroidAssist()
                    checkBagVendor()
                    checkCorpseCleanup()
                end
            end

            -- Independent melee heartbeat: if hunting has a live target and the
            -- client is not casting, keep /attack on asserted even when no damage entry is
            -- usable or the action queue is busy.
            local route = state.pendingNavRoute
            if config.huntEnabled and (route or healIsPending()) then pauseHuntCombatProgress(now) end
            if route then
                if not config.ratQuestCastWhileMoving and healIsPending() then
                    finishNavigation(route, false, 'Navigation cancelled: heal queued.')
                else
                    local arrived, reason = pollNavigation(route)
                    if arrived ~= nil then finishNavigation(route, arrived, reason) end
                end
            end
            mq.doevents('DroidHitMe')
            mq.doevents('DroidMissedMe')
            pulseCombatSafetyNet(mq.gettime())
            -- Keep health-critical actions ahead of optional positioning and casts.
            local healing = healIsPending()
            if healing then
                maintainHealAutoAttack(true)
                if not config.ratQuestCastWhileMoving then
                    releaseHuntStick()
                    releaseDroidAssistFollow()
                    releaseDroidAssistStick()
                end
            else
                pulseHuntMelee('Combat pulse')
                if isCasting() or (not config.huntEnabled and not config.droidAssistEnabled) then
                    maintainHealAutoAttack(true)
                end
            end
            processActions()
            -- While clearing attackers, Hunt is on only to fight; Mythic steps must wait.
            if not pulseBazaarDefense() then
                if DROID_EPIC_FARM then pulseDroidBotEpicFarm() end
                if state.mythicsRequested then
                    if state.crawlPreflightRequested then
                        state.crawlPreflightRequested = nil
                        state.crawlPreflight = buildCrawlPreflight()
                    end
                    pulseCrawlCheckpoint()
                    pulseRatQuestMythicRepeat()
                    pulseMythicCrawlQueue()
                    pulseCrawlRecoveryHistory()
                    archiveCrawlRun(false)
                    pulseMythicSiegeLaunch()
                    pulseMythicSiegeReturn()
                    pulseMythicSiegeQueue()
                    pulseMythicOvernightPipeline()
                end
                pulseDroidBotIdleRecovery(mq.gettime())
            end
            if DROID_WAYSTONES then
                mq.doevents('DroidWaystoneHint')
                if state.stopWaystoneTour then
                    state.stopWaystoneTour = nil
                    local ownsRoute = DROID_WAYSTONES.ringRoute
                    DROID_WAYSTONES:stopTour('Tour stopped.')
                    if ownsRoute and state.pendingNavRoute then state.pendingNavRoute.cancelRequested = true end
                else
                    DROID_WAYSTONES:pulse()
                end
            end
            if state.running and not mq.TLO.Me.Zoning() then
                pollBagVendorTravel(false, not isCasting() and not healIsPending())
            end
            now = mq.gettime()

            if state.dirty and (now - state.lastDirtyTime) >= state.saveDebounceMs then
                state.dirty = not saveConfig()
                if state.dirty then state.lastDirtyTime = now + 4500 end
            end

            mq.doevents('DroidTooClose')
            mq.delay(50)
        end
        ::continueMainLoop::
    end
end, debug.traceback)

-- Release controls owned by the active mode before restoring plugin state.
-- Each step is isolated so one failure cannot skip the others.
local function cleanupStep(label, fn)
    local ok, err = pcall(fn)
    if not ok then droidBotLog('error', 'Cleanup failed (' .. label .. '): ' .. tostring(err), true) end
end
if not loopOk then
    droidBotLog('error', 'Main loop crashed: ' .. tostring(loopError), true)
    mq.cmdf('/echo \ar%s\ax Crashed. Releasing controls. Details: %s', APP_ECHO_PREFIX, droidBotSessionLogPath())
    print(tostring(loopError))
end
cleanupStep('action queue', clearActionQueue)
cleanupStep('off-mesh movement', function() if state.huntOffMeshUnstick then stopHuntOffMeshUnstick() end end)
if not state.profileChanged then
    cleanupStep('stick', releaseHuntStick)
    cleanupStep('navigation', function() if state.navInProgress then stopNavigation() end end)
    cleanupStep('attack', function()
        if config.droidAssistEnabled then
            droidAssistStopMovement(false)
        elseif config.huntEnabled then
            mq.cmd('/attack off')
        end
    end)
    cleanupStep('MQ2Melee', function()
        if state.mq2MeleeSuspended and not isDroidBotFeigning() then resumeMQ2Melee() end
    end)
end
cleanupStep('config', function() archiveCrawlRun(true); if state.dirty then saveConfig() end end)
if not loopOk then cleanupStep('alert', function() droidBotNotifyStop('script error') end) end
droidBotLog('stop', 'DroidBot ended: ' .. droidBotSessionSummary(), true)
echoStatus('success', 'Stopped.')
if not loopOk then error(loopError, 0) end -- let MacroQuest report the crash too
