-- Default DroidBot settings. A saved profile overrides these values.
return {
    petNames                       = { 'Petname1', 'Petname2', 'Petname3' },
    petSummonSpells                = { '', '', '' }, -- per-pet summon spell name
    petFeaturesEnabled             = true,           -- master switch for pet heals, buffs, assist, recall, and hunt pet actions
    selfHealThroughEnemyTarget     = true,
    selfHealFeaturesEnabled        = true,           -- master switch for self heal alerts/auto-heals
    petBuffs                       = {},             -- unlimited list: { { spell = 'Buff Name', enabled = true }, ... }
    autoPetBuff                    = true,
    petBuffCooldownSec             = 30,
    petBuffScanIntervalMs          = 5000, -- pet buff checks are heavier than HP checks
    -- ========================================================
    -- PLAYER BUFFS (self-clicky items)
    -- An editable, enable-able list just like pet buffs, except each entry is a
    -- clickable ITEM (worn or in a bag) rather than a memorized spell. Any worn
    -- item with a right-click effect, or any bag item that can be clicked from
    -- inventory, is auto-discovered and shown in the tab so the player can add it.
    -- Clicks route through MQ2Cast ( /cast "Name" item ), the same plugin used
    -- for every other cast in this script.
    -- ========================================================
    playerBuffs                    = {},                  -- unlimited list: { { item = 'Item Name', enabled = true }, ... }
    autoPlayerBuff                 = true,                -- auto-click enabled buff items whose effect is missing
    playerBuffCooldownSec          = 30,                  -- minimum seconds between re-click attempts of the same item
    playerBuffScanIntervalMs       = 5000,                -- inventory clicky scan + auto-click check cadence
    playerBuffOnlyWhenStanding     = true,                -- skip auto-clicks while moving/sitting to avoid interrupts
    autoPetAssist                  = true,
    petAttackCmd                   = '/pet attack',       -- command used to send pets at the current target
    petAssistCooldownSec           = 5,                   -- refresh /pet attack this often if target status is unknown
    petRecallDistance              = 50,                  -- use Summon Companion AA when any named pet is farther than this
    summonCompanionAAName          = 'Summon Companion',
    summonCompanionCmd             = '/alt activate 121', -- fallback if MQ cannot resolve the AA by name
    summonCompanionCooldownSec     = 15,
    botMode                        = 'Hunt',
    huntEnabled                    = false,
    huntStopOnZoneChange           = true, -- stop hunting if the zone changes from where hunting started
    huntSearchRadius               = 1000,
    huntPullTravelLimit            = 350,
    huntStageTravelLimit           = 1500,
    huntPullVerticalLimit          = 0,
    huntWaitForGroupRecovery       = false,
    huntGroupRecoveryPausePct      = 35,
    huntGroupRecoveryResumePct     = 65,
    huntGroupRecoveryWatchEnd      = false,
    huntAddMezSpell                = '', -- optional memorized single-target mez
    huntRestOnLowEndurance         = false,
    huntRestStartEndurancePct      = 25,
    huntRestResumeEndurancePct     = 60,
    huntSearchCooldownSec          = 1,
    huntMinMobLevel                = 1,
    huntMaxMobLevel                = 999,
    huntAllowRedCons               = false,
    huntDefendAgainstIgnored        = false,
    huntProtectGuards              = true,
    huntValueTargetMinLevelEnabled = false,
    huntValueTargetMinLevel        = 1,
    movementMode                   = 'nav', -- Rwarp is disabled; all movement uses MQ2Nav.
    huntWarpToTarget               = true,    -- legacy name; now means "move to target after targeting"
    huntWarpCmd                    = '', -- legacy field; ignored (Rwarp is disabled)
    rwarpLocCmdTemplate            = '', -- legacy field; ignored (Rwarp is disabled)
    navTargetCmdTemplate           = '/squelch /nav id {id} log=off distance={distance} lineofsight=on',
    navLocCmdTemplate              = '/squelch /nav locxyz {x} {y} {z} log=off distance={distance}',
    navStopCmd                     = '/squelch /nav stop log=off',
    navStopDistance                = 12,
    navTimeoutMs                   = 12000,
    navStallTimeoutMs              = 4000,
    rwarpSettleMs                  = 1000,
    -- ========================================================
    -- DEX MOVEMENT RELAY (drag other characters to the mob you moved to)
    -- After this character moves to a mob, send each enabled follower either an
    -- MQ2Nav /nav locxyz command using the target coords.
    -- recorded BEFORE movement, so the other toon lands on the same mob too.
    -- Works like buffs / command sets: an editable, enable-able list.
    -- ========================================================
    huntDexWarpEnabled             = false,
    huntDexWarpOnlyWithWarp        = true, -- only relay when this character actually moved to engage
    huntDexWarpUseMovementMode     = true, -- movement relay is forced to MQ2Nav
    huntDexWarpSameZoneOnly        = false, -- skip followers who are not currently spawned in this zone
    huntDexWarpCmdTemplate         = '/dex {name} /nav locxyz {x} {y} {z} log=off distance=12',
    huntDexWarpDelayMs             = 250,  -- pause between follower sends
    huntDexWarpFollowers           = {},   -- { { name = 'CharName', enabled = true }, ... }
    huntSummonPetsBeforeAttack     = true,
    huntRecallPetsAfterMove        = true, -- use Summon Companion when the next engage point moved away from the last one
    huntRecallMoveDistance         = 1,
    huntPetAttack                  = true,
    huntPetAutoassistOnStart       = true,  -- when hunting starts, tell server-side pets to autoassist this character
    huntPetAutoassistCmd           = '/say #petcmd autoassist {name} on',
    petCommandsRunOnHuntStart      = false, -- legacy/global; migrated into the active command set
    petCommandDelayMs              = 250,
    petCommandSetIndex             = 1,
    petCommandSets                 = {
        {
            name = 'Mabuman / Pinli',
            runOnHuntStart = false,
            commands = {
                { command = '/say #petcmd follow Mabuman bst',     enabled = true },
                { command = '/say #petcmd follow Mabuman enc',     enabled = true },
                { command = '/say #petcmd autoassist Mabuman bst', enabled = true },
                { command = '/say #petcmd autoassist Mabuman enc', enabled = true },
                { command = '/say #petcmd follow Pinli mag',       enabled = true },
                { command = '/say #petcmd autoassist Pinli mag',   enabled = true },
            },
        },
    },
    petCommands                    = { -- legacy mirror of the active command set for old saved configs
        { command = '/say #petcmd follow Mabuman bst',     enabled = true },
        { command = '/say #petcmd follow Mabuman enc',     enabled = true },
        { command = '/say #petcmd autoassist Mabuman bst', enabled = true },
        { command = '/say #petcmd autoassist Mabuman enc', enabled = true },
        { command = '/say #petcmd follow Pinli mag',       enabled = true },
        { command = '/say #petcmd autoassist Pinli mag',   enabled = true },
    },
    -- ========================================================
    -- GROUP ADVANCED-LOOT (run a loot sequence every few mobs)
    -- ========================================================
    huntUseNmsLoot                 = false,
    huntAdvLootEnabled             = false,            -- while hunting, auto-run the loot sequence every N kills
    huntAdvLootEveryKills          = 3,               -- run the loot sequence once this many mobs have been killed
    huntAdvLootShowWindowCmd       = '',             -- optional server-specific command to open the loot window
    huntAdvLootCommandDelayMs      = 250,             -- pause between loot-sequence rows (in addition to per-row /delay steps)
    huntAdvLootCommands            = {                -- editable, ordered loot sequence; works like damage spells / command sets
        { command = '/notify NativeAutoLootWnd AALW_SharedSetCombo leftmouseup 0', enabled = true, delayMs = 0 },
        { command = '/notify NativeAutoLootWnd Combobox listselect 5',             enabled = true, delayMs = 500 },
    },
    huntMelee                      = true,
    huntMeleeCmd                   = '/attack on',
    huntMeleePulseMs               = 750,     -- while hunting, re-send /attack on this often when a mob is targeted
    huntNavMeleeStick              = true,    -- MQ2MoveUtils tracks the mob once MQ2Nav closes in
    huntPositionEnabled            = true,    -- script-owned positioning after movement and while meleeing
    huntPositionMethod             = 'stick', -- 'stick' uses MQ2MoveUtils briefly; 'backstep' uses keyboard backstep
    huntDesiredDistance            = 12,      -- distance to settle at after landing on a mob
    huntTooCloseDistance           = 4,       -- reposition when closer than this
    huntTooFarDistance             = 25,      -- reposition when farther than this
    huntPositionPulseMs            = 1500,
    huntPositionSettleMs           = 650,
    huntBackstepMs                 = 350,
    huntPositionStickCmd           = '/stick {distance} moveback',
    huntChaseRunners               = true,                -- follow fleeing mobs with /stick instead of standing still
    huntCloseWhenTooFar            = true,                -- actively move toward the mob when beyond melee range
    huntCloseStickCmd              = '/stick {distance}', -- close-in command (moves toward target, no moveback)
    huntTooCloseStepBack           = true,                -- step back when "You are too close" message fires
    disconnectHandlerEnabled       = true,                -- attempt AutoLogin reconnect on disconnect
    huntStandRetries               = 3,                   -- how many times to re-issue /stand if still kneeling
    huntCastDamageSpells           = true,
    huntDamageSpells               = {},                  -- unlimited damage rotation: SPELL, clicky ITEM, AA, or combat ability
    -- { { kind='spell'|'item', spell/item='Name', enabled=true, minTargetHp=10, maxTargetHp=100, cooldownSec=0 }, ... }
    huntDamageCastCooldownSec      = 1,
    huntMinManaPct                 = 10,
    huntNukeStopMobHpPct           = 8, -- do not waste damage entries when target is almost dead
    huntPauseNewTargetsOnLowHP     = true,
    huntSitDuringHPRecovery        = false,
    ratQuestReturn                 = {},
    ratQuestRepeatMythic           = true,
    mythicTrackerOpen              = false,
    ratQuestMythicsEnabled         = true,
    ratQuestTrialSelected          = {},
    ratQuestTrialStartKey          = '',
    ratQuestSiegeSelected          = {},
    ratQuestCrawlSelected          = {},
    ratQuestOvernightHistory       = {},
    ratQuestCrawlStartTitle        = '',
    ratQuestSiegeStartKey           = '',
    ratQuestWaystonesEnabled        = false,
    ratQuestWaystonePositions       = {},
    ratQuestEpicEnabled             = false,
    ratQuestEpicRoute               = '',
    ratQuestEpicSteps               = {},
    ratQuestEpicBazaarCommand       = '',
    ratQuestEpicQueue               = {},
    ratQuestEpicShortcuts           = false,
    ratQuestEpicJournal             = {},
    ratQuestEpicWizardRouteVersion  = 1,
    ratQuestEpicRevisedRoutesVersion = 1,
    ratQuestEpicRewardBaseline      = -1,
    epicAutoLootQuestItems          = true,
    epicAutoClearCursor             = true,
    mythicPostClearLootDelayMs      = 4500,
    ratQuestOvernightRunEpics       = true,
    ratQuestOvernightRunSieges      = true,
    ratQuestOvernightRunTrials      = true,
    ratQuestOvernightRunCrawls      = true,
    ratQuestStuckRecoveryMinutes   = 2,
    ratQuestCrawlRecoveryAttempts  = 3,
    huntUnattendedGuard            = false,
    huntUnattendedNoKillMinutes    = 15,
    huntEmergencyFeign             = true,
    huntEmergencyFeignHpPct        = 25,
    huntPauseHpPct                 = 35,
    huntResumeHpPct                = 60,
    huntPauseNewTargetsOnLowPetHP  = true,
    huntMedWhenIdle                = false, -- legacy alias; normalized to huntRestOnLowMana on load
    huntMedManaPct                 = 60,    -- legacy alias; normalized to huntRestResumeManaPct on load
    huntRestOnLowMana              = false,
    huntRestStartManaPct           = 20,
    huntRestResumeManaPct          = 60,
    huntPostKillDelaySec           = 0,
    huntNoProgressTimeoutSec       = 30,  -- clear/ignore target if HP does not move for this long
    huntCombatTimeoutSec           = 120, -- hard timeout for a single mob
    huntRetargetCooldownSec        = 30,
    huntSkipPets                   = true,
    huntUseCamp                    = false,
    huntCampTagSpell               = '',
    deferRoutineBuffsInCombat      = true,
    huntCampRadius                 = 500,
    huntCampX                      = nil,
    huntCampY                      = nil,
    huntCampZ                      = nil,
    huntCampZone                   = '',
    huntIgnoreNames                = {}, -- unlimited list: { { text = 'guard', enabled = true }, ... }
    huntPriorityEnabled            = true,
    huntPriorityNames              = {
        { text = 'Cash Treasure Goblin',     enabled = true },
        { text = 'Platinum Treasure Goblin', enabled = true },
        { text = 'Augment Treasure Goblin',  enabled = true },
        { text = 'Paper Treasure Goblin',    enabled = true },
        { text = 'Raging Treasure Goblin',   enabled = true },
        { text = 'Treasure Goblin',          enabled = true },
    }, -- prefer matching mobs when present; falls back to normal closest-mob hunting
    huntCorpseCleanupEnabled       = false,
    huntCorpseCleanupLimit         = 200,
    huntCorpseCleanupCommand       = '/hidecorpse all',
    huntCorpseCleanupLootedCommand = '/hidecorpse looted',
    logMaxLines                    = 160,
    logShowInfo                    = true,
    logShowSuccess                 = true,
    logShowWarn                    = true,
    logShowError                   = true,
    logShowDebug                   = true,
    logShowGeneral                 = true,
    logShowSystem                  = true,
    logShowTargeting               = true,
    logShowHPAlerts                = true,
    logShowHealing                 = true,
    logShowBuffs                   = true,
    logShowCombat                  = true,
    logShowLoot                    = true,
    logShowBots                    = true,
    logShowTimestamps              = true,
    logAutoScroll                  = true,
    myHpThreshold                  = 50,
    petHpThreshold                 = 50,
    checkIntervalMs                = 500,
    alertCooldownSec               = 5,
    summonCooldownSec              = 15,
    beepOnMe                       = false,
    beepOnPet                      = false,
    flashOnAlert                   = false,
    sessionLogEnabled              = true,
    beepOnUnexpectedStop           = false,
    uiTheme                        = 'BLACK',
    uiHiddenSidebarTabs            = {},
    uiOpacity                      = 96,
    uiLockWindow                   = false,
    uiStartMinimized               = false,
    xpTrackHorizonSec              = 300,
    xpTrackMinDataSec              = 30,
    xpTrackSampleIntervalSec       = 15,
    xpTrackMaxHistorySec           = 3600,
    selfHealSpell                  = '',
    selfHealActions                = {
        { kind = 'ability', ability = 'Mend', enabled = true, hpPct = 50, cooldownSec = 10, combatOnly = false },
    }, -- Player > Heal actions: SPELL, ITEM, AA, or /doability skill like Mend
    selfHealItems                  = {},    -- EmuHelper-style HP resource clickies: { item='', enabled=true, hpPct=95, combatOnly=false }
    autoSelfHealItems              = true,
    selfHealItemCooldownSec        = 5,
    petHealSpell                   = '',
    autoSelfHeal                   = true,
    autoPetHeal                    = true,
    rgPauseEnabled                 = true,
    rgToggleCmd                    = '/lua pause rgmercs',
    ratQuestCastWhileMoving        = false,
    autoAASpend                    = false,
    aaSpendThreshold               = 175,
    aaSpendOrder                   = {},
    aaSpendTargets                 = {}, -- title -> highest rank to buy; unset means max
    castTimeoutMs                  = 30000, -- summons can be long
    huntUseServerAutoskill          = false,
    huntUseMQ2Melee                = false, -- let MQ2Melee own in-range hunt combat
    mq2MeleeCompatEnabled          = true,
    mq2MeleeSuspendDuringHunt      = true,  -- hunting owns combat, so MQ2Melee should stay off while hunting is enabled
    mq2MeleeSuspendDuringCasts     = true,  -- temporarily stop MQ2Melee before scripted casts/actions
    mq2MeleeOffCmd                 = '/melee off',
    mq2MeleeOnCmd                  = '/melee on',
    mq2MeleeStickOffCmd            = '/stick off',
    mq2MeleeCommandDelayMs         = 150,

    -- ========================================================
    -- VENDOR SELL (return to bazaar, sell, come back)
    -- ========================================================
    bagVendorEnabled               = false,               -- master switch for the vendor sell cycle
    bagVendorSelectedSlots         = {},                  -- map of inventory pack slot (23..) -> true when the bag is in use
    bagVendorFreeSlotThreshold     = 4,                   -- trigger a bazaar trip when free slots across selected bags <= this
    bagVendorFirstPackSlot         = 23,                  -- first main-inventory bag slot (modern MQ numbering)
    bagVendorPackSlotCount         = 12,                  -- how many main-inventory bag slots to scan/show (covers custom large packs)
    bagVendorReturnAA              = '/alt activate 331', -- Bazaar and Back AA
    bagVendorAACooldownSec         = 120,                 -- enforced minimum between /alt activate 331 uses
    bagVendorAACooldownBufferSec   = 8,                   -- extra guard so return does not fire a few seconds early
    bagVendorVendorName            = 'Jeweler Imua',      -- NPC to target/sell to in the bazaar
    bagVendorTargetCmd             = '/target npc "{vendor}"',
    bagVendorWarpToVendorCmd       = '', -- legacy field; ignored (Rwarp is disabled)
    bagVendorMerchantWindow        = 'MerchantWnd',       -- merchant window to wait for / detect
    bagVendorSellWindow            = 'LargeDialogWindow', -- window that performs the sell
    bagVendorSellControl           = 'LDW_YesButton',     -- the button that sells everything
    bagVendorSellNotify            = 'leftmouseup',       -- /notify message
    bagVendorMerchantOpenWaitMs    = 8000,                -- how long to wait for the merchant window after warping in
    bagVendorPostSellWaitMs        = 4000,                -- wait after clicking Sell All so the sell completes
    bagVendorPostWarpWaitMs        = 5000,                -- settle time after each /alt activate 331 zone load
    bagVendorResumeHuntAfterSell   = true,                -- re-enable hunting after returning from the bazaar
    bagVendorPauseHuntWhileSelling = true,                -- pause hunting during the sell trip so it does not fight in the bazaar

    -- ========================================================
    -- EMUHELPER-LITE (bot roster commands + group formations)
    -- ========================================================
    emuBotRoster                   = {}, -- { { name='Botname', enabled=true }, ... }
    emuBotCommandDelayMs           = 500,
    emuBotStanceIndex              = 5, -- EmuHelper default: Aggressive
    emuBotCasterRange              = 150,
    emuBotCasterRangeMode          = 'target',
    emuBotTargetWaitMs             = 3000,
    emuFormationUseBotRoster       = false, -- false = current group members, true = enabled bot roster names
    emuFormationDistance           = 10,
    emuFormationDirection          = 'north',
    emuFormationDelayMs            = 100,
    emuFormationCommandTemplate    = '/dex {name} /nav locxyz {x} {y} {z} distance=0.00',

    -- ========================================================
    -- DROIDASSIST-LITE (follow a master and assist their target)
    -- ========================================================
    droidAssistEnabled             = false,
    droidAssistMaster              = '',
    droidAssistMasterID            = 0,
    droidAssistFollowEnabled       = true,
    droidAssistCombatEnabled       = true,
    droidAssistCastDamage          = false, -- optionally run Player > Damage rotation on assisted target
    droidAssistAssistAtPct         = 98,
    droidAssistPulseMs             = 500,
    droidAssistTargetWaitMs        = 250,
    droidAssistPauseDuringHunt     = true,
    droidAssistStandToFollow       = true,
    droidAssistSitWhenStopped      = false,
    droidAssistUseStick            = true,
    droidAssistStickCmd            = 'snaproll behind 98.5%% moveback uw',
    droidAssistAttackCmd           = '/attack on',
    droidAssistStopAttackCmd       = '/attack off',
    droidAssistFollowCmdTemplate   = '/afollow spawn {id}',
    droidAssistFollowUseWarp       = false,
    droidAssistWarpFollowDistance  = 75,
    droidAssistWarpFollowCmdTemplate = '/squelch /nav locxyz {x} {y} {z} log=off distance=12',
    droidAssistFollowOffCmd        = '/afollow off',
    droidAssistStickOffCmd         = '/squelch /stick off',
}
