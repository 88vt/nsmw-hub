-- NSMW · Tale of Cultivation
-- Standalone check: luau games/taleofcultivation.luau

local function fmtNum(n)
    if type(n) ~= "number" or n ~= n then
        return "0"
    end
    local a = math.abs(n)
    if a >= 1e9 then
        return string.format("%.2fB", n / 1e9)
    elseif a >= 1e6 then
        return string.format("%.2fM", n / 1e6)
    elseif a >= 1e4 then
        return string.format("%.1fK", n / 1000)
    elseif a >= 100 then
        return string.format("%.0f", n)
    elseif a >= 10 then
        return string.format("%.1f", n)
    end
    return string.format("%.2f", n)
end

local function pct(n)
    n = tonumber(n) or 0
    return string.format("%d%%", math.floor(math.clamp(n * 100, 0, 999) + 0.5))
end

local function fmtTime(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%dh %dm", h, m)
    elseif m > 0 then
        return string.format("%dm %ds", m, s)
    end
    return string.format("%ds", s)
end

local function realmLine(label, info)
    if type(info) ~= "table" then
        return label .. ": -"
    end
    local cur = tonumber(info.currentAmount) or 0
    local cost = tonumber(info.cost) or 0
    local prefix = label ~= "" and (label .. " ") or ""
    local parts = {
        string.format("%s%s -> %s", prefix, tostring(info.currentRealm or "?"), tostring(info.nextRealm or "?")),
        string.format("%s / %s (%s)", fmtNum(cur), fmtNum(cost), pct(info.percent)),
        string.format("chance %s%%", tostring(info.successChance or "?")),
    }
    if info.canBreakthrough then
        parts[#parts + 1] = "READY"
    elseif info.requiresTribulation then
        parts[#parts + 1] = info.canAttemptTribulation and "TRIBULATION READY" or "needs tribulation"
    elseif info.reason then
        parts[#parts + 1] = tostring(info.reason)
    end
    if info.blockedMessage then
        parts[#parts + 1] = tostring(info.blockedMessage)
    end
    return table.concat(parts, " · ")
end

local function stationEligible(prompt)
    return prompt ~= nil and prompt:IsA("ProximityPrompt") and prompt.Enabled == true
end

local function stationUnlocked(prompt)
    return prompt ~= nil and prompt:IsA("ProximityPrompt") and prompt:GetAttribute("LockedRigHidden") ~= true
end

local function questSummary(state)
    if type(state) ~= "table" then
        return "no quest data"
    end
    local defs = {}
    for _, q in ipairs(state.quests or {}) do
        if type(q) == "table" and q.id then
            defs[q.id] = q
        end
    end
    local lines = {}
    for id, active in pairs(state.activeQuests or {}) do
        local def = defs[id] or {}
        local objectives = {}
        local states = active.objectiveStates or def.objectiveStates or {}
        for i, obj in ipairs(def.objectives or {}) do
            local st = states[i]
            local text = type(obj) == "table" and (obj.text or obj.type) or tostring(obj)
            if type(st) == "table" then
                objectives[#objectives + 1] = string.format("%s %s/%s", tostring(text), fmtNum(st.current), fmtNum(st.target))
            else
                objectives[#objectives + 1] = tostring(text)
            end
        end
        lines[#lines + 1] = string.format("%s (%s): %s", tostring(def.displayName or id), tostring(def.questType or "?"), table.concat(objectives, "; "))
    end
    return #lines > 0 and table.concat(lines, "\n") or "no active quests"
end

local function questsReadyToClaim(state)
    if type(state) ~= "table" then
        return {}
    end
    local ready = {}
    for _, q in ipairs(state.quests or {}) do
        if type(q) == "table" and q.status == "Ready" and q.id and q.rewards then
            ready[#ready + 1] = q.id
        end
    end
    return ready
end

local function nextPlaytimeRewardKey(state)
    local pt = type(state) == "table" and state.playtime
    if type(pt) ~= "table" or type(pt.claimed) ~= "table" then
        return nil
    end
    local best = nil
    for key, claimed in pairs(pt.claimed) do
        if claimed == false then
            local num = tonumber(key) or 0
            if not best or num < best then
                best = num
            end
        end
    end
    return best
end

local function nextCleanseMeridian(state)
    if type(state) ~= "table" or type(state.meridians) ~= "table" then
        return nil
    end
    local pts = tonumber(state.meridianPoints) or 0
    local maxTier = tonumber(state.meridianTierUnlocked) or 0
    local cleansed = type(state.cleansedMeridians) == "table" and state.cleansedMeridians or {}
    local bestId, bestCost = nil, math.huge
    for id, m in pairs(state.meridians) do
        if type(m) == "table" and type(m.tierCosts) == "table" then
            local nextTier = (tonumber(cleansed[id]) or 0) + 1
            local cost = tonumber(m.tierCosts[nextTier])
            if nextTier <= maxTier and cost and cost <= pts then
                local score = cost + (m.vessel and 1000 or 0)
                if score < bestCost then
                    bestId, bestCost = id, score
                end
            end
        end
    end
    return bestId
end

local function bestOwnedManual(state, prefStat)
    if type(state) ~= "table" or type(state.manuals) ~= "table" or type(state.ownedManuals) ~= "table" then
        return nil
    end
    local bestId, bestScore = nil, -1
    for id, owned in pairs(state.ownedManuals) do
        local m = owned and state.manuals[id]
        if type(m) == "table" then
            local qi = tonumber(m.baseQiMultiplier) or 1
            local phy = tonumber(m.basePhysiqueMultiplier) or 1
            local score = prefStat == "Qi" and qi or prefStat == "Physique" and phy or (qi + phy)
            if score > bestScore then
                bestId, bestScore = id, score
            end
        end
    end
    return bestId
end

local function buildTrialEvents(schedule)
    if type(schedule) ~= "table" or type(schedule.prompts) ~= "table" then
        return {}
    end
    local events = {}
    for _, prompt in ipairs(schedule.prompts) do
        if type(prompt) == "table" and prompt.kind ~= "lure" and type(prompt.t) == "number" then
            local t = prompt.t
            local dur = prompt.kind == "hold" and (tonumber(prompt.len) or 0.3) or 0.05
            events[#events + 1] = { down = true, t = t }
            events[#events + 1] = { down = false, t = t + dur }
        end
    end
    table.sort(events, function(a, b)
        return a.t < b.t
    end)
    return events
end

local fivePhases = { "Wood", "Fire", "Earth", "Metal", "Water" }
local fivePhaseIndex = { Wood = 1, Fire = 2, Earth = 3, Metal = 4, Water = 5 }

local function inkWashAnswer(fromPhase, rel)
    local idx = fivePhaseIndex[fromPhase]
    if not idx then
        return nil
    end
    if rel == "gen" then
        return fivePhases[(idx % 5) + 1]
    elseif rel == "genBy" then
        return fivePhases[((idx - 2) % 5) + 1]
    elseif rel == "over" then
        return fivePhases[((idx + 1) % 5) + 1]
    elseif rel == "overBy" then
        return fivePhases[((idx - 3) % 5) + 1]
    end
    return nil
end

local activeTrialEngines = {
    LesserTribulation = "Survive",
    SoulBirth = "Traverse",
    HeartDemon = "Duel",
    ButterflyDream = "Traverse",
    InkWash = "Insight",
    HeavenlyTribulation = "Survive",
    WoodenMen = "Survive",
    PlumPoles = "Traverse",
    TenThousandSwords = "Survive",
    GravityFormation = "Flight",
    ThunderTempering = "Survive",
    StoneSage = "Mountain",
    HundredDeaths = "Rebirth",
}

local rarityRank = {
    Common = 1,
    Uncommon = 2,
    Rare = 3,
    Epic = 4,
    Legendary = 5,
    Mythic = 6,
    Secret = 7,
    Divine = 8,
}

local function rarityAtLeast(cur, target)
    local a, b = rarityRank[cur], rarityRank[target]
    return a ~= nil and b ~= nil and a >= b
end

local function pickReadySkill(skillIds, cooldowns, cursor, now)
    local n = #skillIds
    if n == 0 then
        return nil, cursor
    end
    for offset = 1, n do
        local idx = ((cursor + offset - 1) % n) + 1
        local id = skillIds[idx]
        if not cooldowns[id] or now >= cooldowns[id] then
            return id, idx
        end
    end
    return nil, cursor
end

local pillPriority = { "MysticPill", "FortunePill", "LightningPill", "FirePill", "IcePill", "JadePill" }

local function preferredTrainStat(wantStat, breakInfo)
    if wantStat ~= "Auto" then
        return wantStat
    end
    if type(breakInfo) ~= "table" then
        return "Auto"
    end
    local qi = type(breakInfo.Qi) == "table" and breakInfo.Qi or nil
    local phy = type(breakInfo.Physique) == "table" and breakInfo.Physique or nil
    local qiPct = tonumber(qi and qi.percent) or 0
    local phyPct = tonumber(phy and phy.percent) or 0
    local qiFull = qiPct >= 1 or (qi and qi.canBreakthrough == true)
    local phyFull = phyPct >= 1 or (phy and phy.canBreakthrough == true)
    local qiNeedsPhy = type(qi and qi.reason) == "string" and qi.reason:lower():find("physique", 1, true) ~= nil
    local phyNeedsQi = type(phy and phy.reason) == "string" and phy.reason:lower():find("qi", 1, true) ~= nil

    if qiFull and not phyFull then
        return "Physique"
    end
    if phyFull and not qiFull then
        return "Qi"
    end
    if not qiFull and not phyFull then
        if qiNeedsPhy and not phyNeedsQi then
            return "Physique"
        end
        if phyNeedsQi and not qiNeedsPhy then
            return "Qi"
        end
        return qiPct >= phyPct and "Qi" or "Physique"
    end
    if qiNeedsPhy and not phyNeedsQi then
        return "Physique"
    end
    if phyNeedsQi and not qiNeedsPhy then
        return "Qi"
    end
    local qiCost = math.max(tonumber(qi and qi.cost) or 1, 1)
    local phyCost = math.max(tonumber(phy and phy.cost) or 1, 1)
    local qiRatio = (tonumber(qi and qi.currentAmount) or 0) / qiCost
    local phyRatio = (tonumber(phy and phy.currentAmount) or 0) / phyCost
    return qiRatio <= phyRatio and "Qi" or "Physique"
end

local function pickOwnedPill(owned, choice)
    if type(owned) ~= "table" then
        return nil
    end
    if choice and choice ~= "Any Best" then
        return (tonumber(owned[choice]) or 0) > 0 and choice or nil
    end
    for _, id in ipairs(pillPriority) do
        if (tonumber(owned[id]) or 0) > 0 then
            return id
        end
    end
    for id, count in pairs(owned) do
        if (tonumber(count) or 0) > 0 then
            return id
        end
    end
    return nil
end

if not game then
    assert(fmtNum(0) == "0.00" and fmtNum(12.34) == "12.3" and fmtNum(155.29) == "155" and fmtNum(1500) == "1500" and fmtNum(15000) == "15.0K" and fmtNum(2500000) == "2.50M" and fmtNum(2500000000) == "2.50B")
    assert(fmtNum(nil) == "0" and fmtNum(0 / 0) == "0")
    assert(pct(0.3814) == "38%" and pct(1) == "100%" and pct(nil) == "0%")
    assert(fmtTime(59) == "59s" and fmtTime(65) == "1m 5s" and fmtTime(3661) == "1h 1m" and fmtTime(nil) == "0s")
    assert(realmLine("Qi", nil) == "Qi: -")
    local line = realmLine("Physique", {
        currentRealm = "Mortal",
        nextRealm = "Body Tempering",
        currentAmount = 75,
        cost = 1000,
        percent = 0.075,
        successChance = 100,
        canBreakthrough = false,
        reason = "Not enough Physique",
    })
    assert(line:find("Physique Mortal -> Body Tempering", 1, true) and line:find("75.0 / 1000 (8%)", 1, true))
    assert(realmLine("Qi", { currentRealm = "A", nextRealm = "B", canAttemptTribulation = true, requiresTribulation = true }):find("TRIBULATION READY", 1, true))

    local qs = {
        activeQuests = { q1 = {} },
        quests = {
            { id = "q1", displayName = "Q One", questType = "Main", objectives = { { text = "Do A" } }, objectiveStates = { { current = 1, target = 2 } } },
            { id = "q3", status = "Ready", rewards = { { type = "SpiritStones", amount = 10 } } },
        },
    }
    assert(questSummary(qs):find("Q One (Main): Do A 1.00/2.00", 1, true))
    assert(#questsReadyToClaim(qs) == 1 and questsReadyToClaim(qs)[1] == "q3")
    assert(nextPlaytimeRewardKey({ playtime = { claimed = { ["3"] = false, ["1"] = true, ["2"] = false } } }) == 2)
    assert(nextCleanseMeridian({
        meridianPoints = 2,
        meridianTierUnlocked = 1,
        cleansedMeridians = { lung = 1 },
        meridians = { lung = { tierCosts = { 1, 2 } }, bladder = { tierCosts = { 1, 2 } } },
    }) == "bladder")
    assert(bestOwnedManual({
        ownedManuals = { basic = true, ironBody = true },
        manuals = { basic = { basePhysiqueMultiplier = 1 }, ironBody = { basePhysiqueMultiplier = 1.8 } },
    }, "Physique") == "ironBody")
    local ev = buildTrialEvents({ prompts = { { kind = "tap", t = 1.0 }, { kind = "lure", t = 1.5 }, { kind = "hold", t = 2.0, len = 0.6 } } })
    assert(#ev == 4 and ev[1].t == 1.0 and ev[4].t == 2.6)
    assert(inkWashAnswer("Wood", "gen") == "Fire" and inkWashAnswer("Wood", "genBy") == "Water")
    assert(inkWashAnswer("Wood", "over") == "Earth" and inkWashAnswer("Wood", "overBy") == "Metal")
    assert(inkWashAnswer("Fire", "overBy") == "Water" and inkWashAnswer("Unknown", "gen") == nil)
    assert(activeTrialEngines.GravityFormation == "Flight" and activeTrialEngines.InkWash == "Insight")
    assert(rarityAtLeast("Secret", "Legendary") and not rarityAtLeast("Epic", "Legendary") and not rarityAtLeast(nil, "Legendary"))
    local sk, cur = pickReadySkill({ "A", "B", "C" }, { A = 100, B = 5 }, 0, 10)
    assert(sk == "B" and cur == 2)
    assert(preferredTrainStat("Qi", { Qi = { percent = 1 }, Physique = { percent = 0.2 } }) == "Qi")
    assert(preferredTrainStat("Auto", { Qi = { percent = 1 }, Physique = { percent = 0.4 } }) == "Physique")
    assert(preferredTrainStat("Auto", { Qi = { percent = 0.4 }, Physique = { percent = 1 } }) == "Qi")
    assert(preferredTrainStat("Auto", { Qi = { percent = 0.5 }, Physique = { percent = 0.6 } }) == "Physique")
    assert(preferredTrainStat("Auto", { Qi = { percent = 0.8, reason = "Physique realm is too low" }, Physique = { percent = 0.2 } }) == "Physique")
    assert(preferredTrainStat("Auto", { Qi = { percent = 1 }, Physique = { percent = 1, reason = "Qi realm is too low" } }) == "Qi")
    assert(preferredTrainStat("Auto", { Qi = { percent = 1, currentAmount = 200, cost = 100 }, Physique = { percent = 1, currentAmount = 110, cost = 100 } }) == "Physique")
    assert(pickOwnedPill({ JadePill = 3, MysticPill = 1 }, "Any Best") == "MysticPill")
    assert(pickOwnedPill({ JadePill = 3, MysticPill = 0 }, "MysticPill") == nil)
    return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW TALE OF CULTIVATION: no LocalPlayer"
end

local G = getgenv()
if G.NSMW_TALE and type(G.NSMW_TALE.unload) == "function" then
    pcall(G.NSMW_TALE.unload)
end

local espColors = {
    mob = Color3.fromRGB(255, 95, 95),
    npc = Color3.fromRGB(255, 200, 80),
    player = Color3.fromRGB(120, 200, 255),
    station = Color3.fromRGB(120, 245, 190),
    herb = Color3.fromRGB(100, 255, 150),
    buried = Color3.fromRGB(245, 190, 85),
    soul = Color3.fromRGB(185, 155, 255),
    chest = Color3.fromRGB(255, 215, 70),
}

local blockedAttrs = {
    "IsBreakingThrough",
    "IsAwakeningRoot",
    "IsTribulating",
    "IsFlightBoosting",
    "IsChargingQiBlast",
    "IsAbsoluteZeroDomainGrowing",
    "IsSoulflameDomainGrowing",
    "IsVoidForm",
    "IsGoldenBell",
    "IsDharmaCharging",
    "IsInCombatTrial",
    "IsBlocking",
    "GuardBroken",
    "ParryStaggered",
    "HitStunned",
    "HitKnocked",
    "PressureKneeling",
    "InPressureClash",
    "IsFloatingMeditation",
    "IsHeavenStele",
    "IsSevenStarsRitual",
    "TrialLighting",
    "ActionLocked",
}

local nonCombatSkills = {
    Sprint = true,
    Block = true,
    AirJump = true,
    AirWalk = true,
    QiDash = true,
    QiSense = true,
    Flight = true,
    SwordFlight = true,
    WaterRunning = true,
    VoidStep = true,
    RiftTear = true,
}

local combatBuffSkills = {
    { id = "QiStrengthening", attr = "Skill_QiStrengthening_Active" },
    { id = "FloatingSword", attr = "Skill_FloatingSword_Active" },
    { id = "SoulflameDomain", attr = "IsSoulflameDomainGrowing" },
    { id = "AbsoluteZeroDomain", attr = "IsAbsoluteZeroDomainGrowing" },
    { id = "SectGateWard", attr = "Skill_SectGateWard_Active" },
}

local idleMobActions = {
    Idle = true,
    Walk = true,
    Run = true,
    Death = true,
    Knockback = true,
    Flinch = true,
    Stun = true,
}

local S = {
    version = "taleofcultivation-1.5",
    gen = ((G.NSMW_TALE and G.NSMW_TALE.gen) or 0) + 1,
    dead = false,
    conns = {},
    cfg = {
        hudOn = true,
        espMobs = false,
        espNpcs = false,
        espPlayers = false,
        espStations = false,
        espHerbs = false,
        espBuried = false,
        espSouls = false,
        espChests = false,
        espMaxDist = 300,
        fullbright = false,
        noFog = false,
        fovOn = false,
        fovVal = 85,
        speedOn = false,
        speedVal = 36,
        noclipOn = false,
        autoTrain = false,
        trainStat = "Auto",
        trainStationChoice = "Auto Best",
        trainToolFallback = false,
        autoBreakQi = false,
        autoBreakPhysique = false,
        allowTribulation = false,
        autoBreakTrial = true,
        autoTribulation = false,
        autoHeartDemon = true,
        autoSevenStars = false,
        autoClaimQuests = false,
        autoQuestRunner = false,
        autoClaimRewards = false,
        autoCleanseMeridian = false,
        autoEquipBestManual = false,
        autoRefineManual = false,
        autoUsePills = false,
        pillChoice = "Any Best",
        autoHerbs = false,
        autoDig = false,
        autoSouls = false,
        autoChests = false,
        autoOpenChests = false,
        autoPerfectMine = true,
        autoMineVeins = false,
        watchGhostMarket = false,
        targetRarity = "Legendary",
        autoRollAptitude = false,
        autoRollRoot = false,
        autoFarm = false,
        autoBossFarm = false,
        bossInterrupt = false,
        farmTarget = "Nearest",
        farmDistance = 6,
        autoM1 = false,
        autoSkill = false,
        skillRotation = true,
        autoBuffs = false,
        autoBlock = false,
        autoPressureClash = true,
        safeRetreat = false,
        retreatHpPct = 30,
        combatSkill = "PineFellingFist",
        combatRange = 25,
        autoEvasive = false,
        autoSprint = false,
        antiAfk = true,
        afkLowVfx = false,
        autoSkipPopups = true,
    },
    breakthrough = nil,
    breakInfoAt = 0,
    breakAttemptAt = 0,
    questState = nil,
    rewardsState = nil,
    questAt = 0,
    rewardAt = 0,
    rewardClaimAt = 0,
    trainingAt = 0,
    trainEntryAt = 0,
    toolTrainAt = 0,
    enteringStation = false,
    currentStationStat = nil,
    stationSwitchAt = 0,
    breakingUntil = 0,
    stationsCache = {},
    stationsAt = 0,
    skillMeta = {
        PineFellingFist = { cooldown = 6, targeting = "CursorRay", action = "Cast" },
    },
    ownedSkills = {},
    skillIds = { "PineFellingFist" },
    skillCooldowns = {},
    skillCursor = 0,
    m1At = 0,
    skillAt = 0,
    buffAt = 0,
    blockUntil = 0,
    combatPivotAt = 0,
    evasiveAt = 0,
    sprintAt = 0,
    meridianAt = 0,
    pillAt = 0,
    gatherAt = 0,
    soulAt = 0,
    mineAt = 0,
    marketAt = 0,
    rollAt = 0,
    bossAt = 0,
    stationUpgradeAt = 0,
    afkPulseAt = 0,
    chestScanAt = 0,
    chestPrompts = {},
    openChestsAt = 0,
    manualAt = 0,
    sevenStarsAt = 0,
    questRunAt = 0,
    questMobTarget = nil,
    bossList = {},
    bossPending = false,
    sevenTrial = nil,
    activeTrial = nil,
    m1Swing = 0,
    retreating = false,
    marketOpen = false,
    espGui = nil,
    espEntries = {},
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    fovOrig = nil,
    speedOrig = nil,
    idleClientOrig = nil,
    vfxOrig = nil,
    noclipParts = {},
    claimedQuestAt = {},
    sessionInit = false,
    sessionAt = os.clock(),
    sessionQi = 0,
    sessionPhys = 0,
    sessionStones = 0,
    sessionLastQi = 0,
    sessionLastPhys = 0,
    sessionLastStones = 0,
    mobNames = { "Nearest" },
    pillNames = { "Any Best", "MysticPill", "FortunePill", "LightningPill", "FirePill", "IcePill", "JadePill" },
    stationNames = { "Auto Best" },
    lastHudVis = nil,
    lastReady = false,
    state = {
        trainStatus = "Idle",
        combatStatus = "-",
        breakResult = "-",
        marketStatus = "Unknown",
        rollStatus = "-",
    },
}
G.NSMW_TALE = S
local myGen = S.gen

local function alive()
    return not S.dead and S.gen == myGen
end

local function conn(c)
    if c then
        S.conns[#S.conns + 1] = c
    end
    return c
end

local function say(msg, kind)
    local out = "[nsmw/taleofcultivation] " .. tostring(msg)
    if kind == "warn" then
        warn(out)
    else
        print(out)
    end
end

local toast = function() end

local function world1()
    return workspace:FindFirstChild("World1")
end

local function remote(name)
    local root = ReplicatedStorage:FindFirstChild("Remotes")
    return root and root:FindFirstChild(name) or nil
end

local function invoke(name, ...)
    local r = remote(name)
    if not r or not r:IsA("RemoteFunction") then
        return nil
    end
    local ok, res = pcall(r.InvokeServer, r, ...)
    return ok and res or nil
end

local function fire(name, ...)
    local r = remote(name)
    if not r or not r:IsA("RemoteEvent") then
        return false
    end
    return (pcall(r.FireServer, r, ...))
end

local function stat(name)
    local stats = LP:FindFirstChild("Stats")
    local v = stats and stats:FindFirstChild(name)
    return v and tonumber(v.Value) or 0
end

local function attr(name, fallback)
    local v = LP:GetAttribute(name)
    return v == nil and fallback or v
end

local function myRoot()
    local ch = LP.Character
    return ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart) or nil
end

local function myHumanoid()
    local ch = LP.Character
    return ch and ch:FindFirstChildOfClass("Humanoid") or nil
end

local function myPos()
    local r = myRoot()
    return r and r.Position or Vector3.new()
end

local function isBlocked(includeStation, allowHeartDemon)
    if S.sevenTrial then
        return "SevenEmotions"
    end
    if LP:GetAttribute("InBreakthroughTrial") ~= nil then
        return "InBreakthroughTrial"
    end
    if not allowHeartDemon and LP:GetAttribute("InHeartDemonArena") ~= nil then
        return "InHeartDemonArena"
    end
    for _, k in ipairs(blockedAttrs) do
        if LP:GetAttribute(k) == true then
            return k
        end
    end
    if includeStation then
        if LP:GetAttribute("CurrentTrainingStation") ~= nil then
            return "CurrentTrainingStation"
        end
        if LP:GetAttribute("TrainingType") ~= nil then
            return "TrainingType"
        end
    end
    return nil
end

local function hasStation()
    return LP:GetAttribute("CurrentTrainingStation") ~= nil
end

local function leaveStation()
    if hasStation() then
        fire("LeaveTrainingStation")
    end
end

local function partOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst
    end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function triggerPrompt(prompt, targetPos)
    local ch = LP.Character
    if not ch or not stationEligible(prompt) then
        return false
    end
    if targetPos then
        pcall(function()
            ch:PivotTo(CFrame.new(targetPos + Vector3.new(0, 3, 0)))
        end)
        task.wait(0.15)
    end
    if type(fireproximityprompt) == "function" then
        local ok = pcall(fireproximityprompt, prompt)
        if ok then
            task.wait(0.2)
            return true
        end
    end
    pcall(function()
        prompt:InputHoldBegin()
    end)
    task.wait(math.max(0.3, tonumber(prompt.HoldDuration) or 0.4) + 0.25)
    pcall(function()
        prompt:InputHoldEnd()
    end)
    task.wait(0.2)
    return true
end

local function listStations(force)
    local now = os.clock()
    if not force and now - S.stationsAt < 2 and #S.stationsCache > 0 then
        return S.stationsCache
    end
    local w1 = world1()
    local ts = w1 and w1:FindFirstChild("TrainingStations")
    local out = {}
    if not ts then
        S.stationsCache = out
        return out
    end
    local seenModel = {}
    for _, inst in ipairs(ts:GetDescendants()) do
        if inst:IsA("ProximityPrompt") then
            local inter = inst.Parent
            local station = inter and inter.Name == "Interaction" and inter.Parent or inter
            if station and not seenModel[station] then
                seenModel[station] = true
                local rel = station:GetFullName():gsub("^.*TrainingStations%.", "")
                local statVal = (inter and inter:GetAttribute("StationStat")) or station:GetAttribute("StationStat")
                if statVal == nil then
                    statVal = rel:find("^QiGrounds%.") and "Qi" or "Physique"
                end
                local mult = tonumber((inter and inter:GetAttribute("StationMultiplier")) or station:GetAttribute("StationMultiplier")) or 1
                out[#out + 1] = {
                    path = rel,
                    model = station,
                    prompt = inst,
                    stat = tostring(statVal),
                    mult = mult,
                    unlocked = stationUnlocked(inst),
                    eligible = stationEligible(inst),
                }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.mult ~= b.mult then
            return a.mult > b.mult
        end
        return a.path < b.path
    end)
    S.stationsCache = out
    S.stationsAt = now
    return out
end

local function findStationPath(path)
    local w1 = world1()
    local ts = w1 and w1:FindFirstChild("TrainingStations")
    if not ts or type(path) ~= "string" or path == "" then
        return nil
    end
    local node = ts
    for part in string.gmatch(path, "[^%.]+") do
        node = node and node:FindFirstChild(part) or nil
    end
    return node
end

local function tryEnterStation(st)
    if not st or not st.model or isBlocked(true) then
        return false
    end
    local posPart = st.model:FindFirstChild("UsePosition") or st.model:FindFirstChild("Interaction") or partOf(st.model)
    if not posPart then
        return false
    end
    triggerPrompt(st.prompt, posPart.Position)
    for _ = 1, 12 do
        if hasStation() then
            return true
        end
        task.wait(0.1)
    end
    return hasStation()
end

local function pickStation()
    local choice = S.cfg.trainStationChoice
    local stations = listStations(true)
    if choice and choice ~= "Auto Best" then
        for _, st in ipairs(stations) do
            if st.eligible and st.path == choice then
                return st
            end
        end
        return nil
    end
    local pref = preferredTrainStat(S.cfg.trainStat, S.breakthrough)
    local best, bestScore, anyBest, anyScore = nil, -1, nil, -1
    for _, st in ipairs(stations) do
        if st.eligible then
            if st.mult > anyScore then
                anyBest, anyScore = st, st.mult
            end
            if (pref == "Auto" or st.stat == pref) and st.mult > bestScore then
                best, bestScore = st, st.mult
            end
        end
    end
    return best or anyBest
end

local function stepToolTraining(now)
    if hasStation() or isBlocked(false) then
        return false
    end
    if LP:GetAttribute("TrainingType") ~= nil then
        S.state.trainStatus = "Tool active"
        return true
    end
    if now - S.toolTrainAt < 0.8 then
        return false
    end
    local ch, hum = LP.Character, myHumanoid()
    local bp = LP:FindFirstChildOfClass("Backpack")
    if not ch or not hum or not bp then
        return false
    end
    local pref = preferredTrainStat(S.cfg.trainStat, S.breakthrough)
    local want = pref == "Qi" and { "Qi Gathering" } or pref == "Physique" and { "Body Tempering" } or { "Body Tempering", "Qi Gathering" }
    for _, name in ipairs(want) do
        local tool = ch:FindFirstChild(name) or bp:FindFirstChild(name)
        if tool and tool:IsA("Tool") then
            S.toolTrainAt = now
            if tool.Parent ~= ch then
                hum:EquipTool(tool)
            end
            pcall(tool.Activate, tool)
            S.state.trainStatus = "Tool: " .. name
            return true
        end
    end
    return false
end

local function refreshBreakthrough()
    local res = invoke("GetBreakthroughInfo")
    if type(res) == "table" then
        S.breakthrough = res
        S.breakInfoAt = os.clock()
    end
    return S.breakthrough
end

local function refreshQuests()
    local res = invoke("GetQuestState")
    if type(res) == "table" then
        S.questState = res
        S.questAt = os.clock()
    end
    return S.questState
end

local function refreshRewards()
    local res = invoke("GetRewardsState")
    if type(res) == "table" then
        S.rewardsState = res
        S.rewardAt = os.clock()
    end
    return S.rewardsState
end

local function refreshBosses()
    local res = invoke("GetBossSummons")
    if type(res) == "table" then
        S.bossList = res
        S.bossAt = os.clock()
    end
    return S.bossList
end

local function getMobs()
    local out = {}
    local w1 = world1()
    local spawns = w1 and w1:FindFirstChild("MobSpawns")
    local active = spawns and spawns:FindFirstChild("ActiveMobs")
    if not active then
        return out
    end
    for _, m in ipairs(active:GetChildren()) do
        if m:IsA("Model") and m:GetAttribute("IsMob") == true then
            local hum = m:FindFirstChildOfClass("Humanoid")
            local hrp = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
            if hum and hrp and hum.Health > 0 then
                out[#out + 1] = { model = m, humanoid = hum, part = hrp }
            end
        end
    end
    return out
end

local function activeBossSet()
    local set = {}
    for _, b in ipairs(S.bossList) do
        if type(b) == "table" and b.here and b.name then
            set[tostring(b.name)] = true
        end
    end
    return set
end

local function hasActiveBoss()
    local bossNames = activeBossSet()
    if next(bossNames) == nil then
        return false
    end
    for _, m in ipairs(getMobs()) do
        if bossNames[m.model.Name] then
            return true
        end
    end
    return false
end

local function pickTargetMob(maxDist, nameFilter, preferBosses, bossOnly)
    local origin = myPos()
    local mobs = getMobs()
    if preferBosses then
        local bossNames = activeBossSet()
        local bestBoss, bestBossD = nil, math.huge
        for _, m in ipairs(mobs) do
            if bossNames[m.model.Name] then
                local d = (m.part.Position - origin).Magnitude
                if d < bestBossD then
                    bestBoss, bestBossD = m, d
                end
            end
        end
        if bestBoss then
            return bestBoss, bestBossD
        end
        if bossOnly then
            return nil, math.huge
        end
    end
    local best, bestD = nil, maxDist or math.huge
    local wantName = nameFilter and nameFilter ~= "Nearest" and nameFilter or nil
    for _, m in ipairs(mobs) do
        if not wantName or m.model.Name == wantName then
            local d = (m.part.Position - origin).Magnitude
            if d <= bestD then
                best, bestD = m, d
            end
        end
    end
    return best, bestD
end

local function sendM1()
    S.m1Swing = S.m1Swing + 1
    fire("BasicCombatAttack", 1, S.m1Swing, nil, nil)
end

local function castSkill(skillId, targetPart)
    if type(skillId) ~= "string" or skillId == "" then
        return false
    end
    local now = os.clock()
    if S.skillCooldowns[skillId] and now < S.skillCooldowns[skillId] then
        return false
    end
    local meta = S.skillMeta[skillId] or { cooldown = 2, targeting = "Self", action = "Cast" }
    S.skillCooldowns[skillId] = now + (tonumber(meta.cooldown) or 2)
    local payload = nil
    if targetPart and (meta.targeting == "CursorRay" or meta.targeting == "CursorPlayer") then
        local cam = workspace.CurrentCamera
        local origin = (cam and cam.CFrame.Position) or (myPos() + Vector3.new(0, 4, 0))
        local delta = targetPart.Position - origin
        payload = {
            aimOrigin = origin,
            aimDirection = delta.Magnitude > 0.01 and delta.Unit or Vector3.new(0, 0, -1),
            targetPosition = targetPart.Position,
            targetInstance = targetPart,
        }
    end
    if meta.action == "Hold" then
        task.spawn(function()
            fire("RequestSkill", skillId, "Start", payload)
            task.wait(0.25)
            if alive() then
                fire("RequestSkill", skillId, "Stop", payload)
            end
        end)
    else
        fire("RequestSkill", skillId, meta.action or "Cast", payload)
    end
    return true
end

local function tpTo(pos, label)
    local ch = LP.Character
    if not ch then
        return false, "no character"
    end
    pcall(function()
        ch:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0)))
    end)
    return true, "teleported to " .. tostring(label)
end

local function safezonePos()
    local w1 = world1()
    local p = partOf(w1 and w1:FindFirstChild("Safezone"))
    return p and p.Position or nil
end

local function stepCombatBuffs(now)
    if not S.cfg.autoBuffs or now - S.buffAt < 2.5 or isBlocked(true) then
        return
    end
    S.buffAt = now
    for _, b in ipairs(combatBuffSkills) do
        if S.ownedSkills[b.id] and LP:GetAttribute(b.attr) ~= true then
            local meta = S.skillMeta[b.id]
            fire("RequestSkill", b.id, (meta and meta.action) or "Toggle")
        end
    end
end

local function stepCombat()
    local cfg = S.cfg
    local inHeartDemon = cfg.autoHeartDemon and LP:GetAttribute("InHeartDemonArena") ~= nil
    local questTarget = cfg.autoQuestRunner and S.questMobTarget or nil
    if not (cfg.autoFarm or cfg.autoBossFarm or cfg.autoM1 or cfg.autoSkill or cfg.autoEvasive or cfg.safeRetreat or inHeartDemon or questTarget) then
        S.retreating = false
        return
    end
    local hum = myHumanoid()
    if cfg.safeRetreat and hum and hum.MaxHealth > 0 then
        local ratio = (hum.Health / hum.MaxHealth) * 100
        if not S.retreating and ratio <= cfg.retreatHpPct then
            S.retreating = true
            local sz = safezonePos()
            if sz then
                tpTo(sz, "Safezone")
            end
            S.state.combatStatus = string.format("retreat (HP %d%%)", math.floor(ratio))
            return
        elseif S.retreating then
            if ratio >= 80 then
                S.retreating = false
            else
                S.state.combatStatus = string.format("healing (%d%%)", math.floor(ratio))
                return
            end
        end
    else
        S.retreating = false
    end

    local now = os.clock()
    if now < S.blockUntil then
        S.state.combatStatus = "blocking"
        return
    end
    local bossBreak = cfg.autoBossFarm and cfg.bossInterrupt and hasActiveBoss()
    S.bossPending = bossBreak
    if (bossBreak or questTarget) and hasStation() then
        leaveStation()
        S.state.combatStatus = bossBreak and "leaving station for boss" or ("leaving station for quest: " .. tostring(questTarget))
        return
    end
    local blocked = isBlocked(true, inHeartDemon)
    if blocked then
        S.state.combatStatus = "blocked: " .. blocked
        return
    end

    local farming = cfg.autoFarm or cfg.autoBossFarm or inHeartDemon or questTarget ~= nil
    local range = farming and math.huge or cfg.combatRange
    local nameFilter = inHeartDemon and "Nearest" or questTarget or (farming and cfg.farmTarget or nil)
    local bossOnly = cfg.autoBossFarm and not cfg.autoFarm and not inHeartDemon and questTarget == nil
    local target, dist = pickTargetMob(range, nameFilter, cfg.autoBossFarm and not inHeartDemon and questTarget == nil, bossOnly)
    if not target then
        S.state.combatStatus = farming and (cfg.autoBossFarm and not cfg.autoFarm and "waiting for boss" or "no matching mob/boss") or ("no mob in " .. tostring(cfg.combatRange) .. "m")
        return
    end

    stepCombatBuffs(now)
    local ch, root = LP.Character, myRoot()
    if ch and root then
        if farming then
            local mobPos = target.part.Position
            local curPos = myPos()
            local flat = Vector3.new(curPos.X - mobPos.X, 0, curPos.Z - mobPos.Z)
            local dir = flat.Magnitude > 0.2 and flat.Unit or Vector3.new(0, 0, 1)
            local goal = mobPos + Vector3.new(dir.X * cfg.farmDistance, 1.5, dir.Z * cfg.farmDistance)
            root.AssemblyLinearVelocity = Vector3.zero
            if (curPos - goal).Magnitude > 1.8 or now - S.combatPivotAt >= 0.25 then
                S.combatPivotAt = now
                pcall(function()
                    ch:PivotTo(CFrame.lookAt(goal, mobPos))
                end)
            end
            dist = (mobPos - goal).Magnitude
        elseif not farming and now - S.combatPivotAt >= 0.2 then
            S.combatPivotAt = now
            local look = CFrame.lookAt(myPos(), target.part.Position)
            pcall(function()
                ch:PivotTo(CFrame.new(myPos()) * look.Rotation)
            end)
        end
    end

    if (cfg.autoM1 or farming) and dist <= math.max(cfg.combatRange, cfg.farmDistance + 6) and now - S.m1At >= 0.35 then
        S.m1At = now
        sendM1()
        S.state.combatStatus = string.format("M1 -> %s (%.0fm)", target.model.Name, dist)
    end

    if (cfg.autoSkill or (farming and cfg.skillRotation)) and dist <= math.max(cfg.combatRange, cfg.farmDistance + 14) and now - S.skillAt >= 0.45 then
        local sid = cfg.combatSkill
        if cfg.skillRotation and #S.skillIds > 0 then
            local nextId, nextCursor = pickReadySkill(S.skillIds, S.skillCooldowns, S.skillCursor, now)
            if nextId then
                sid = nextId
                S.skillCursor = nextCursor
            end
        end
        if sid and castSkill(sid, target.part) then
            S.skillAt = now
            S.state.combatStatus = string.format("%s -> %s (%.0fm)", tostring(sid), target.model.Name, dist)
        end
    end

    if cfg.autoEvasive and dist <= 10 and (tonumber(LP:GetAttribute("EvasiveMeter")) or 0) >= 1 then
        local inDanger = LP:GetAttribute("HitStunned") == true or LP:GetAttribute("HitKnocked") == true or (hum and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth < 0.55)
        if inDanger and now - S.evasiveAt >= 1.5 then
            S.evasiveAt = now
            fire("Evasive", "Use")
            S.state.combatStatus = "Evasive"
        end
    end
end

local function currentStationStat(stationName)
    local attrStat = LP:GetAttribute("StationStat") or LP:GetAttribute("TrainingType")
    if attrStat == "Qi" or attrStat == "Physique" then
        return attrStat
    end
    if type(stationName) == "string" and stationName ~= "" then
        for _, st in ipairs(listStations(false)) do
            if st.path == stationName or (st.model and st.model.Name == stationName) then
                return st.stat
            end
        end
    end
    return S.currentStationStat
end

local function stepAutoTrain()
    if not S.cfg.autoTrain then
        return
    end
    local now = os.clock()
    if S.sevenTrial then
        S.state.trainStatus = "Paused (Seven Emotions)"
        return
    end
    if S.activeTrial then
        S.state.trainStatus = "Paused (ActiveTrial: " .. tostring(S.activeTrial.trialId) .. ")"
        return
    end
    if now < S.breakingUntil then
        S.state.trainStatus = "Paused (Breakthrough)"
        return
    end
    if S.breakthrough == nil and now - S.breakInfoAt >= 1 then
        refreshBreakthrough()
    end
    S.bossPending = S.cfg.autoBossFarm and S.cfg.bossInterrupt and hasActiveBoss()
    if S.bossPending or (S.cfg.autoQuestRunner and S.questMobTarget ~= nil) then
        if hasStation() then
            leaveStation()
        end
        S.state.trainStatus = S.bossPending and "Paused (Boss)" or ("Paused (Quest: " .. tostring(S.questMobTarget) .. ")")
        return
    end
    local stationName = LP:GetAttribute("CurrentTrainingStation")
    if stationName ~= nil then
        local curStat = currentStationStat(stationName)
        if S.cfg.trainStationChoice == "Auto Best" then
            local wantStat = preferredTrainStat(S.cfg.trainStat, S.breakthrough)
            if wantStat ~= "Auto" and curStat ~= nil and curStat ~= wantStat and now - S.stationSwitchAt >= 2 then
                S.stationSwitchAt = now
                local best = pickStation()
                if best and best.stat == wantStat then
                    leaveStation()
                    S.currentStationStat = nil
                    S.state.trainStatus = "Switching " .. tostring(curStat) .. " -> " .. tostring(wantStat) .. " (" .. best.path .. ")"
                    return
                end
            end
            if now - S.stationUpgradeAt >= 10 then
                S.stationUpgradeAt = now
                local best = pickStation()
                local curMult = tonumber(LP:GetAttribute("StationMultiplier")) or 1
                if best and (curStat == nil or best.stat == curStat) and best.mult > curMult then
                    leaveStation()
                    S.currentStationStat = nil
                    S.state.trainStatus = "Upgrading -> " .. best.path
                    return
                end
            end
        end
        local stState = tostring(LP:GetAttribute("TrainingStationState") or "")
        if stState == "Idle" and LP:GetAttribute("IsBreakingThrough") ~= true then
            if now - S.trainingAt >= 0.16 then
                S.trainingAt = now
                fire("TrainingStationAction")
                S.state.trainStatus = curStat and ("Training " .. tostring(stationName) .. " (" .. tostring(curStat) .. ")") or ("Training " .. tostring(stationName))
            end
        else
            S.state.trainStatus = "Waiting state=" .. stState
        end
        return
    end
    if S.enteringStation or isBlocked(true) or now - S.trainEntryAt < 1.5 then
        return
    end
    S.trainEntryAt = now
    local best = pickStation()
    if not best then
        if S.cfg.trainToolFallback and stepToolTraining(now) then
            return
        end
        S.state.trainStatus = S.cfg.trainStationChoice ~= "Auto Best"
            and ("waiting station " .. tostring(S.cfg.trainStationChoice))
            or ("no unlocked station for " .. tostring(S.cfg.trainStat))
        return
    end
    S.enteringStation = true
    S.state.trainStatus = "Entering " .. best.path .. " (" .. best.stat .. ")"
    task.spawn(function()
        local ok = alive() and tryEnterStation(best)
        S.enteringStation = false
        if alive() then
            S.currentStationStat = ok and best.stat or nil
            S.state.trainStatus = ok and ("Entered " .. best.path .. " (" .. best.stat .. ")") or ("Enter failed " .. best.path)
        end
    end)
end

local function requestBreakthrough(key, fromAuto)
    if isBlocked(false) then
        return false
    end
    S.breakingUntil = os.clock() + 2.0
    if hasStation() then
        task.spawn(function()
            leaveStation()
            S.currentStationStat = nil
            task.wait(0.6)
            if alive() and not isBlocked(false) then
                fire("RequestBreakthrough", key)
                if fromAuto then
                    toast(key .. " breakthrough requested")
                end
            end
        end)
    else
        fire("RequestBreakthrough", key)
        if fromAuto then
            toast(key .. " breakthrough requested")
        end
    end
    return true
end

local function stepAutoBreakthrough()
    if not (S.cfg.autoBreakQi or S.cfg.autoBreakPhysique) then
        return
    end
    local now = os.clock()
    if isBlocked(false) or now - S.breakAttemptAt < 2.5 then
        return
    end
    local info = S.breakthrough
    if type(info) ~= "table" then
        return
    end
    for _, pair in ipairs({ { "Qi", S.cfg.autoBreakQi }, { "Physique", S.cfg.autoBreakPhysique } }) do
        local key, enabled = pair[1], pair[2]
        local entry = enabled and info[key]
        if type(entry) == "table" then
            if entry.canBreakthrough == true and entry.requiresTribulation ~= true then
                S.breakAttemptAt = now
                requestBreakthrough(key, true)
                return
            elseif entry.requiresTribulation == true and S.cfg.allowTribulation and entry.canAttemptTribulation == true then
                S.breakAttemptAt = now
                requestBreakthrough(key, true)
                return
            end
        end
    end
end

local function claimNextPlaytime()
    local st = refreshRewards()
    local key = nextPlaytimeRewardKey(st)
    if not key then
        return false, "no unclaimed playtime reward"
    end
    local res = invoke("ClaimReward", "Playtime", key)
    local ok = type(res) == "table" and res.ok == true
    return ok, (type(res) == "table" and tostring(res.message or ("claimed #" .. tostring(key)))) or "no response"
end

local function stepAutoClaims()
    local now = os.clock()
    if S.cfg.autoClaimQuests and type(S.questState) == "table" then
        for _, id in ipairs(questsReadyToClaim(S.questState)) do
            if not S.claimedQuestAt[id] or now - S.claimedQuestAt[id] >= 12 then
                S.claimedQuestAt[id] = now
                fire("QuestRewardsClaim", id)
                toast("claimed quest: " .. tostring(id))
            end
        end
    end
    if S.cfg.autoClaimRewards and type(S.rewardsState) == "table" and now - S.rewardClaimAt >= 8 then
        S.rewardClaimAt = now
        local st = S.rewardsState
        if st.daily and st.daily.claimedToday == false then
            local res = invoke("ClaimReward", "Daily", nil)
            if type(res) == "table" and res.ok then
                toast("daily reward claimed")
            end
        end
        local key = nextPlaytimeRewardKey(st)
        if key then
            local res = invoke("ClaimReward", "Playtime", key)
            if type(res) == "table" and res.ok then
                toast("playtime reward claimed: " .. tostring(key))
            end
        end
    end
    if S.cfg.autoCleanseMeridian and LP:GetAttribute("MartialPath") ~= true and now - S.meridianAt >= 4 then
        S.meridianAt = now
        local id = nextCleanseMeridian(invoke("GetMeridianState"))
        if id then
            fire("RequestCleanseMeridian", id)
            toast("cleansed meridian: " .. tostring(id))
        end
    end
    if S.cfg.autoUsePills and now - S.pillAt >= 6 then
        S.pillAt = now
        local activeBuffs = LP:FindFirstChild("ActiveBuffs")
        local pillActive = false
        if activeBuffs then
            for _, b in ipairs(activeBuffs:GetChildren()) do
                if (tonumber(b:GetAttribute("RemainingTime")) or 0) > 0 and b:GetAttribute("Paused") ~= true and b:GetAttribute("Waiting") ~= true then
                    pillActive = true
                    break
                end
            end
        end
        if not pillActive then
            local pills = invoke("GetPillInventory")
            local id = pickOwnedPill(type(pills) == "table" and pills.owned or nil, S.cfg.pillChoice)
            if id then
                fire("ActivatePill", id)
                toast("used pill: " .. tostring(id))
            end
        end
    end
end

local function findNearestPromptIn(container, skipAttr)
    if not container then
        return nil, nil
    end
    local origin = myPos()
    local bestPrompt, bestPos, bestD = nil, nil, math.huge
    for _, inst in ipairs(container:GetChildren()) do
        if not skipAttr or inst:GetAttribute(skipAttr) ~= true then
            local pp = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
            local p = partOf(inst)
            if stationEligible(pp) and p then
                local d = (p.Position - origin).Magnitude
                if d < bestD then
                    bestPrompt, bestPos, bestD = pp, p.Position, d
                end
            end
        end
    end
    return bestPrompt, bestPos
end

local function scanWorldChests(force)
    local now = os.clock()
    if not force and now - S.chestScanAt < 2.5 then
        return S.chestPrompts
    end
    S.chestScanAt = now
    local out = {}
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst:IsA("ProximityPrompt") and stationEligible(inst) then
            local obj = tostring(inst.ObjectText or ""):lower()
            local act = tostring(inst.ActionText or ""):lower()
            local parName = inst.Parent and inst.Parent.Name:lower() or ""
            if obj:find("chest", 1, true) or act:find("chest", 1, true) or parName:find("chest", 1, true) then
                local p = partOf(inst.Parent)
                if p then
                    out[#out + 1] = { prompt = inst, part = p, label = inst.ObjectText ~= "" and inst.ObjectText or (inst.Parent and inst.Parent.Name or "Chest") }
                end
            end
        end
    end
    S.chestPrompts = out
    return out
end

local function openInventoryChestsNow()
    local misc = remote("MiscRequest")
    if not misc or not misc:IsA("RemoteFunction") then
        return false, "MiscRequest unavailable"
    end
    local ok, res = pcall(misc.InvokeServer, misc, "state")
    local st = ok and type(res) == "table" and type(res.state) == "table" and res.state or nil
    if not st then
        return false, "no chest/misc state"
    end
    local actions = 0
    if type(st.chests) == "table" then
        for tier, count in pairs(st.chests) do
            if (tonumber(count) or 0) > 0 then
                pcall(misc.InvokeServer, misc, "openMany", tier)
                actions += 1
            end
        end
    end
    if (tonumber(st.fragments) or 0) >= (tonumber(st.fragmentsPerMap) or 5) then
        pcall(misc.InvokeServer, misc, "combine")
        actions += 1
    end
    if type(st.scriptures) == "table" then
        for id, count in pairs(st.scriptures) do
            if (tonumber(count) or 0) > 0 then
                pcall(misc.InvokeServer, misc, "craft", id)
                actions += 1
            end
        end
    end
    return actions > 0, actions > 0 and ("processed " .. tostring(actions) .. " chest/map actions") or "no chests or maps ready"
end

local function buyBestManualNow()
    local mr = remote("MerchantRequest")
    if not mr or not mr:IsA("RemoteFunction") then
        return false, "MerchantRequest unavailable"
    end
    local w1 = world1()
    local qian = w1 and w1:FindFirstChild("NPCs") and w1.NPCs:FindFirstChild("Shopkeeper Qian")
    local qPart = partOf(qian)
    local ch = LP.Character
    local oldCf = ch and ch:GetPivot() or nil
    if qPart and ch then
        pcall(function()
            ch:PivotTo(CFrame.new(qPart.Position + Vector3.new(0, 3, 4)))
        end)
        task.wait(0.25)
    end
    local ok, resOk, msg, st = pcall(mr.InvokeServer, mr, "GetState", nil, nil)
    if not (ok and resOk and type(st) == "table") then
        if oldCf and ch then
            pcall(function() ch:PivotTo(oldCf) end)
        end
        return false, tostring(msg or "merchant unavailable")
    end
    local mState = invoke("GetManualState")
    local owned = type(mState) == "table" and mState.ownedManuals or {}
    local stones = stat("SpiritStones")
    local bestId, bestScore, bestName = nil, -1, nil
    for _, item in ipairs(st.manuals or st.items or {}) do
        if type(item) == "table" and item.id and not owned[item.id] then
            local price = tonumber(item.price) or math.huge
            if price <= stones then
                local qi = tonumber(item.baseQiMultiplier or (item.data and item.data.baseQiMultiplier)) or 1
                local phy = tonumber(item.basePhysiqueMultiplier or (item.data and item.data.basePhysiqueMultiplier)) or 1
                local score = S.cfg.trainStat == "Qi" and qi or S.cfg.trainStat == "Physique" and phy or (qi + phy)
                if score > bestScore then
                    bestId, bestScore, bestName = item.id, score, item.displayName or item.name or item.id
                end
            end
        end
    end
    local boughtMsg = "no affordable better manual"
    local bought = false
    if bestId then
        local bOk, bRes, bMsg = pcall(mr.InvokeServer, mr, "BuyManual", bestId, 1)
        if bOk and bRes then
            bought = true
            fire("RequestEquipManual", bestId)
            boughtMsg = "bought & equipped: " .. tostring(bestName)
        else
            boughtMsg = tostring(bMsg or "buy failed")
        end
    end
    if oldCf and ch then
        pcall(function() ch:PivotTo(oldCf) end)
    end
    return bought, boughtMsg
end

local function testHeavenSteleNow()
    for _, inst in ipairs(CollectionService:GetTagged("HeavenStele")) do
        local pp = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
        local p = partOf(inst)
        if pp and p and stationEligible(pp) then
            task.spawn(triggerPrompt, pp, p.Position)
            return true, "testing Heaven Stele"
        end
    end
    return false, "Heaven Stele not available"
end

local function findQuestMobName(questState, mobs)
    if type(questState) ~= "table" or type(questState.quests) ~= "table" or type(questState.activeQuests) ~= "table" then
        return nil
    end
    for _, q in ipairs(questState.quests) do
        if type(q) == "table" and questState.activeQuests[q.id] and q.status ~= "Ready" then
            local states = type(q.objectiveStates) == "table" and q.objectiveStates or {}
            for i, obj in ipairs(type(q.objectives) == "table" and q.objectives or {}) do
                local st = states[i]
                local cur = type(st) == "table" and (tonumber(st.current) or 0) or 0
                local tgt = type(st) == "table" and (tonumber(st.target) or 1) or 1
                if cur < tgt then
                    local txt = (tostring(type(obj) == "table" and (obj.text or obj.mob or obj.target) or "") .. " " .. tostring(q.description or "")):lower()
                    for _, m in ipairs(mobs) do
                        local nm = m.model.Name:lower()
                        if #nm >= 4 and txt:find(nm, 1, true) then
                            return m.model.Name
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function stepAutoWorldFast()
    if isBlocked(true) then
        return
    end
    local now = os.clock()
    if (S.cfg.autoHerbs or S.cfg.autoDig) and now - S.gatherAt >= 2.2 then
        local w1 = world1()
        if S.cfg.autoHerbs and w1 then
            local pp, pos = findNearestPromptIn(w1:FindFirstChild("SpiritHerbs"), "PickedLocally")
            if pp then
                S.gatherAt = now
                task.spawn(triggerPrompt, pp, pos)
                return
            end
        end
        if S.cfg.autoDig then
            local pp, pos = findNearestPromptIn(workspace:FindFirstChild("BuriedQi"))
            if not pp then
                pp, pos = findNearestPromptIn(workspace:FindFirstChild("BuriedQiMounds"))
            end
            if pp then
                S.gatherAt = now
                task.spawn(triggerPrompt, pp, pos)
                return
            end
        end
    end

    if S.cfg.autoSouls and now - S.soulAt >= 2.0 then
        S.soulAt = now
        local pp, pos = findNearestPromptIn(workspace:FindFirstChild("SoulPouches"))
        if not pp then
            pp, pos = findNearestPromptIn(workspace:FindFirstChild("SoulBodies"))
        end
        if pp then
            task.spawn(triggerPrompt, pp, pos)
        elseif S.ownedSkills.SoulReap then
            local target, dist = pickTargetMob(40, nil, false)
            if target and dist <= 40 then
                castSkill("SoulReap", target.part)
            end
        end
    end

    if S.cfg.autoChests and now - S.gatherAt >= 2.2 then
        local chests = scanWorldChests(false)
        if #chests > 0 then
            local origin = myPos()
            local best, bestD = nil, math.huge
            for _, c in ipairs(chests) do
                local d = (c.part.Position - origin).Magnitude
                if d < bestD then
                    best, bestD = c, d
                end
            end
            if best then
                S.gatherAt = now
                task.spawn(triggerPrompt, best.prompt, best.part.Position)
                return
            end
        end
    end

    if S.cfg.autoMineVeins and now - S.mineAt >= 2.5 then
        local veins = workspace:FindFirstChild("StudioOnly_MiningVeins")
        local pp, pos = findNearestPromptIn(veins)
        if pp then
            S.mineAt = now
            task.spawn(triggerPrompt, pp, pos)
        end
    end
end

local function bestRootRarity(st)
    if type(st) ~= "table" or type(st.roots) ~= "table" then
        return nil, nil
    end
    local bestRar, bestName, bestScore = nil, nil, 0
    for _, list in ipairs({ st.equippedRoots or {}, st.ownedRoots or {} }) do
        for _, entry in ipairs(list) do
            local id = type(entry) == "table" and entry.id or entry
            local def = id and st.roots[id] or (type(entry) == "table" and entry or nil)
            local rar = type(def) == "table" and def.rarity or nil
            local score = rar and rarityRank[rar] or 0
            if score > bestScore then
                bestScore, bestRar, bestName = score, rar, (def and def.displayName) or id
            end
        end
    end
    return bestRar, bestName
end

local function syncToggle(key, val)
    S.cfg[key] = val
    local ctl = S.window and S.window._byFlag and S.window._byFlag[key]
    if ctl and type(ctl.set_value) == "function" then
        pcall(ctl.set_value, ctl, val, true)
    end
end

local function stepSlowWorld()
    local now = os.clock()
    if S.cfg.watchGhostMarket and now - S.marketAt >= 15 then
        S.marketAt = now
        local gm = remote("GhostMarketRequest")
        if gm and gm:IsA("RemoteFunction") then
            local ok, res = pcall(gm.InvokeServer, gm, "GetState")
            local openNow = ok and res == true
            S.state.marketStatus = openNow and "OPEN" or "Closed"
            if openNow and not S.marketOpen then
                toast("Ghost Market is OPEN!")
            end
            S.marketOpen = openNow
        end
    end

    if (S.cfg.autoRollAptitude or S.cfg.autoRollRoot) and now - S.rollAt >= 2.2 then
        S.rollAt = now
        if S.cfg.autoRollAptitude then
            local st = invoke("GetTalentState")
            if type(st) ~= "table" then
                return
            end
            local curRarity = type(st.aptitude) == "table" and st.aptitude.rarity or nil
            if rarityAtLeast(curRarity, S.cfg.targetRarity) then
                syncToggle("autoRollAptitude", false)
                S.state.rollStatus = "Hit " .. tostring(st.aptitude.displayName or curRarity)
                toast(S.state.rollStatus)
            elseif (tonumber(st.aptitudeAwakeningTokens) or 0) <= 0 then
                syncToggle("autoRollAptitude", false)
                S.state.rollStatus = "Out of Aptitude tokens"
            elseif LP:GetAttribute("IsRollingAptitude") ~= true and workspace:GetServerTimeNow() >= (tonumber(st.rollReadyAt) or 0) then
                fire("RequestRollAptitude", tonumber(st.activeSlot) or 1, 1)
                S.state.rollStatus = "Rolling Aptitude (" .. tostring(curRarity or "?") .. ")"
            end
        elseif S.cfg.autoRollRoot then
            local st = invoke("GetRootState")
            if type(st) ~= "table" then
                return
            end
            if (tonumber(st.unlockedSlots) or 0) <= 0 then
                syncToggle("autoRollRoot", false)
                S.state.rollStatus = "No root slots unlocked"
                return
            end
            local curRarity, curName = bestRootRarity(st)
            if rarityAtLeast(curRarity, S.cfg.targetRarity) then
                syncToggle("autoRollRoot", false)
                S.state.rollStatus = "Hit root " .. tostring(curName or curRarity)
                toast(S.state.rollStatus)
            elseif (tonumber(st.rootAwakeningTokens) or 0) <= 0 then
                syncToggle("autoRollRoot", false)
                S.state.rollStatus = "Out of Root tokens"
            else
                fire("RootAltarSkip")
                fire("RequestSkipRootAwakening")
                invoke("RootAltarAwaken", 1, 1)
                S.state.rollStatus = "Rolling Root (" .. tostring(curRarity or "?") .. ")"
            end
        end
    end

    if S.cfg.autoOpenChests and now - S.openChestsAt >= 8 then
        S.openChestsAt = now
        local ok, msg = openInventoryChestsNow()
        if ok then
            toast(msg)
        end
    end

    if (S.cfg.autoEquipBestManual or S.cfg.autoRefineManual) and now - S.manualAt >= 8 then
        S.manualAt = now
        local ms = invoke("GetManualState")
        if type(ms) == "table" then
            if S.cfg.autoEquipBestManual then
                local best = bestOwnedManual(ms, S.cfg.trainStat)
                if best and best ~= ms.equippedManual then
                    fire("RequestEquipManual", best)
                    toast("equipped best manual: " .. tostring(best))
                end
            end
            if S.cfg.autoRefineManual and ms.equippedManual then
                local ref = type(ms.refine) == "table" and ms.refine[ms.equippedManual] or nil
                local maxG = type(ms.grades) == "table" and #ms.grades or 3
                if type(ref) == "table" and (tonumber(ref.grade) or 1) < maxG then
                    local cost = tonumber(ref.cost or ref.stoneCost)
                    if ref.canRefine == true or (cost and cost <= stat("SpiritStones")) then
                        fire("RequestRefineManual", ms.equippedManual)
                        toast("refined manual: " .. tostring(ms.equippedManual))
                    end
                end
            end
        end
    end

    if S.cfg.autoSevenStars and now - S.sevenStarsAt >= 15 then
        S.sevenStarsAt = now
        local res = invoke("SevenStarsAltar", "state")
        local st = type(res) == "table" and res.ok and type(res.state) == "table" and res.state or nil
        if st and st.canChoose == true then
            local opts = type(st.options) == "table" and st.options or (type(st.stars) == "table" and st.stars or nil)
            local pick = opts and opts[1]
            local id = type(pick) == "table" and pick.id or pick
            if id ~= nil then
                invoke("SevenStarsAltar", "choose", id, "SpiritStones")
                toast("Seven Stars chosen: " .. tostring(id))
            end
        end
    end

    if S.cfg.autoQuestRunner and now - S.questRunAt >= 3.5 then
        S.questRunAt = now
        local qs = S.questState
        if type(qs) == "table" and type(qs.quests) == "table" and type(qs.activeQuests) == "table" then
            local turnInNpc = nil
            for _, q in ipairs(qs.quests) do
                if type(q) == "table" and qs.activeQuests[q.id] and q.status == "Ready" and type(q.npcName) == "string" then
                    turnInNpc = q.npcName
                    break
                end
            end
            if turnInNpc and not isBlocked(false) then
                local w1 = world1()
                local npc = w1 and w1:FindFirstChild("NPCs") and w1.NPCs:FindFirstChild(turnInNpc)
                local pp = npc and npc:FindFirstChildWhichIsA("ProximityPrompt", true)
                local p = partOf(npc)
                if pp and p and stationEligible(pp) then
                    if hasStation() then
                        leaveStation()
                    end
                    task.spawn(triggerPrompt, pp, p.Position)
                end
            end
            S.questMobTarget = findQuestMobName(qs, getMobs())
        else
            S.questMobTarget = nil
        end
    elseif not S.cfg.autoQuestRunner then
        S.questMobTarget = nil
    end
end

local function espEnsureGui()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return nil
    end
    if not (S.espGui and S.espGui.Parent == pg) then
        if S.espGui then
            pcall(function()
                S.espGui:Destroy()
            end)
        end
        local sg = Instance.new("ScreenGui")
        sg.Name = "NSMW_TaleESP"
        sg.ResetOnSpawn = false
        sg.IgnoreGuiInset = true
        sg.DisplayOrder = 56
        sg.Parent = pg
        S.espGui = sg
    end
    return S.espGui
end

local function espDrop(key)
    local e = S.espEntries[key]
    if not e then
        return
    end
    S.espEntries[key] = nil
    pcall(function()
        if e.bb then
            e.bb:Destroy()
        end
    end)
    pcall(function()
        if e.hl then
            e.hl:Destroy()
        end
    end)
end

local function espClear()
    for k in pairs(S.espEntries) do
        espDrop(k)
    end
    if S.espGui then
        pcall(function()
            S.espGui:Destroy()
        end)
        S.espGui = nil
    end
end

local function espSync(pg, key, adornee, text, color, hlTarget)
    local e = S.espEntries[key]
    if not e or not e.bb or not e.bb.Parent then
        espDrop(key)
        local bb = Instance.new("BillboardGui")
        bb.Name = "NSMW_Tag"
        bb.AlwaysOnTop = true
        bb.LightInfluence = 0
        bb.ResetOnSpawn = false
        bb.Size = UDim2.fromOffset(230, 28)
        bb.StudsOffsetWorldSpace = Vector3.new(0, 2.3, 0)
        bb.Adornee = adornee
        bb.Parent = pg
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 13
        lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
        lbl.TextStrokeTransparency = 0.2
        lbl.Parent = bb
        e = { bb = bb, lbl = lbl, hl = nil, adornee = adornee, text = "", color = nil }
        S.espEntries[key] = e
    elseif e.adornee ~= adornee then
        e.adornee = adornee
        e.bb.Adornee = adornee
    end
    if e.text ~= text then
        e.text = text
        e.lbl.Text = text
    end
    if e.color ~= color then
        e.color = color
        e.lbl.TextColor3 = color
    end
    if hlTarget and not e.hl then
        local ok, h = pcall(function()
            local hl = Instance.new("Highlight")
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.FillTransparency = 0.72
            hl.OutlineTransparency = 0.1
            hl.Parent = pg
            return hl
        end)
        if ok then
            e.hl = h
        end
    end
    if e.hl then
        if hlTarget then
            if e.hl.Adornee ~= hlTarget then
                e.hl.Adornee = hlTarget
            end
            if e.hl.FillColor ~= color then
                e.hl.FillColor = color
                e.hl.OutlineColor = color
            end
            e.hl.Enabled = true
        else
            e.hl.Enabled = false
        end
    end
end

local function espFolder(pg, keep, origin, maxD, folder, color, skipAttr)
    if not folder then
        return
    end
    for _, item in ipairs(folder:GetChildren()) do
        local p = partOf(item)
        if p and (not skipAttr or item:GetAttribute(skipAttr) ~= true) then
            local d = (p.Position - origin).Magnitude
            if d <= maxD then
                keep[item] = true
                espSync(pg, item, p, string.format("%s · %dm", item.Name, math.floor(d + 0.5)), color, nil)
            end
        end
    end
end

local function stepEsp()
    local cfg = S.cfg
    local any = cfg.espMobs or cfg.espNpcs or cfg.espPlayers or cfg.espStations or cfg.espHerbs or cfg.espBuried or cfg.espSouls
    if not any then
        if S.espGui then
            espClear()
        end
        return
    end
    local pg = espEnsureGui()
    if not pg then
        return
    end
    local origin = myPos()
    local maxD = cfg.espMaxDist
    local keep = {}
    local w1 = world1()

    if cfg.espMobs then
        for _, m in ipairs(getMobs()) do
            local d = (m.part.Position - origin).Magnitude
            if d <= maxD then
                keep[m.model] = true
                local realm = m.model:GetAttribute("MobRealm")
                espSync(pg, m.model, m.part, string.format("%s [R%s] %d/%d · %dm", m.model.Name, tostring(realm or "?"), math.floor(m.humanoid.Health + 0.5), math.floor(m.humanoid.MaxHealth + 0.5), math.floor(d + 0.5)), espColors.mob, m.model)
            end
        end
    end
    if cfg.espPlayers then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP and plr.Character then
                local p = partOf(plr.Character)
                if p then
                    local d = (p.Position - origin).Magnitude
                    if d <= maxD then
                        keep[plr.Character] = true
                        espSync(pg, plr.Character, p, string.format("%s [%s] · %dm", plr.DisplayName, tostring(plr:GetAttribute("QiRealmName") or "?"), math.floor(d + 0.5)), espColors.player, plr.Character)
                    end
                end
            end
        end
    end
    if cfg.espNpcs and w1 then
        espFolder(pg, keep, origin, maxD, w1:FindFirstChild("NPCs"), espColors.npc)
    end
    if cfg.espStations then
        for _, st in ipairs(listStations(false)) do
            if st.unlocked then
                local part = st.model:FindFirstChild("UsePosition") or st.model:FindFirstChild("Interaction") or partOf(st.model)
                if part then
                    local d = (part.Position - origin).Magnitude
                    if d <= maxD then
                        keep[st.model] = true
                        espSync(pg, st.model, part, string.format("%s x%s · %dm", st.path, fmtNum(st.mult), math.floor(d + 0.5)), espColors.station, nil)
                    end
                end
            end
        end
    end
    if cfg.espHerbs and w1 then
        espFolder(pg, keep, origin, maxD, w1:FindFirstChild("SpiritHerbs"), espColors.herb, "PickedLocally")
    end
    if cfg.espBuried then
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("BuriedQi"), espColors.buried)
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("BuriedQiMounds"), espColors.buried)
    end
    if cfg.espSouls then
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("SoulPouches"), espColors.soul)
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("SoulBodies"), espColors.soul)
    end
    if cfg.espChests then
        for _, c in ipairs(scanWorldChests(false)) do
            local d = (c.part.Position - origin).Magnitude
            if d <= maxD then
                keep[c.prompt] = true
                espSync(pg, c.prompt, c.part, string.format("%s · %dm", c.label, math.floor(d + 0.5)), espColors.chest, c.part.Parent)
            end
        end
    end

    for k in pairs(S.espEntries) do
        if not keep[k] or not k.Parent then
            espDrop(k)
        end
    end
end

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
                ClockTime = Lighting.ClockTime,
            }
        end
        if Lighting.Brightness ~= 2.4 or Lighting.GlobalShadows ~= false then
            pcall(function()
                Lighting.Brightness = 2.4
                Lighting.ClockTime = 14
                Lighting.Ambient = Color3.fromRGB(185, 185, 185)
                Lighting.OutdoorAmbient = Color3.fromRGB(185, 185, 185)
                Lighting.GlobalShadows = false
            end)
        end
    elseif S.fbOrig then
        local o = S.fbOrig
        S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
            Lighting.ClockTime = o.ClockTime
            Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
        end)
    end
    if S.cfg.noFog then
        if not S.fogOrig then
            S.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart }
        end
        if Lighting.FogEnd ~= 100000 then
            pcall(function()
                Lighting.FogEnd = 100000
                Lighting.FogStart = 0
            end)
        end
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not S.atmOrig[d] then
                    S.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                end
                if d.Density ~= 0 or d.Haze ~= 0 then
                    pcall(function()
                        d.Density = 0
                        d.Haze = 0
                    end)
                end
            end
        end
    else
        if S.fogOrig then
            local o = S.fogOrig
            S.fogOrig = nil
            pcall(function()
                Lighting.FogEnd = o.FogEnd
                Lighting.FogStart = o.FogStart
            end)
        end
        for a, o in pairs(S.atmOrig) do
            if a and a.Parent then
                pcall(function()
                    a.Density = o.Density
                    a.Haze = o.Haze
                end)
            end
        end
        S.atmOrig = {}
    end
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if S.cfg.fovOn then
        if S.fovOrig == nil then
            S.fovOrig = { attr = LP:GetAttribute("TargetFOV"), cam = cam and cam.FieldOfView or 70 }
        end
        if LP:GetAttribute("TargetFOV") ~= S.cfg.fovVal then
            pcall(function()
                LP:SetAttribute("TargetFOV", S.cfg.fovVal)
            end)
        end
        if cam and cam.FieldOfView ~= S.cfg.fovVal then
            pcall(function()
                cam.FieldOfView = S.cfg.fovVal
            end)
        end
    elseif S.fovOrig then
        local o = S.fovOrig
        S.fovOrig = nil
        if o.attr ~= nil then
            pcall(function()
                LP:SetAttribute("TargetFOV", o.attr)
            end)
        end
        if cam then
            pcall(function()
                cam.FieldOfView = o.cam
            end)
        end
    end
end

local function applySpeed()
    local hum = myHumanoid()
    if not hum then
        return
    end
    if S.cfg.speedOn then
        if S.speedOrig == nil then
            S.speedOrig = hum.WalkSpeed
        end
        if hum.WalkSpeed ~= S.cfg.speedVal then
            hum.WalkSpeed = S.cfg.speedVal
        end
    elseif S.speedOrig ~= nil then
        hum.WalkSpeed = S.speedOrig
        S.speedOrig = nil
    end
end

local function restoreNoclip()
    for part, orig in pairs(S.noclipParts) do
        if part and part.Parent then
            part.CanCollide = orig
        end
    end
    table.clear(S.noclipParts)
end

local lowVfxOverrides = {
    UltraPerformance = true,
    DisableAuraVFX = true,
    SnowfallEnabled = false,
    VFXQuality = "Low",
}

local popupGuiNames = { "Dialogue", "QuestReceived", "QuestCompleted" }

local function pulseVirtualUser()
    local ok, vu = pcall(function()
        return game:GetService("VirtualUser")
    end)
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end

local function applyAntiAfk()
    local ps = LP:FindFirstChildOfClass("PlayerScripts")
    local irc = ps and ps:FindFirstChild("IdleRejoinClient")
    if irc and irc:IsA("LocalScript") then
        if S.cfg.antiAfk then
            if S.idleClientOrig == nil then
                S.idleClientOrig = irc.Disabled
            end
            if not irc.Disabled then
                irc.Disabled = true
            end
        elseif S.idleClientOrig ~= nil then
            irc.Disabled = S.idleClientOrig
            S.idleClientOrig = nil
        end
    end
end

local function applyLowVfx()
    if S.cfg.afkLowVfx then
        if not S.vfxOrig then
            S.vfxOrig = {}
            for k in pairs(lowVfxOverrides) do
                S.vfxOrig[k] = LP:GetAttribute(k)
            end
        end
        for k, v in pairs(lowVfxOverrides) do
            if LP:GetAttribute(k) ~= v then
                pcall(function()
                    LP:SetAttribute(k, v)
                end)
            end
        end
    elseif S.vfxOrig then
        local orig = S.vfxOrig
        S.vfxOrig = nil
        for k, v in pairs(orig) do
            pcall(function()
                LP:SetAttribute(k, v)
            end)
        end
    end
end

local function stepAutoPopups()
    if not S.cfg.autoSkipPopups then
        return
    end
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    for _, name in ipairs(popupGuiNames) do
        local gui = pg:FindFirstChild(name)
        if gui and gui:IsA("ScreenGui") and gui.Enabled then
            gui.Enabled = false
        end
    end
end

local function tpToStation(path)
    local st = findStationPath(path)
    if not st then
        return false, "station not found: " .. tostring(path)
    end
    local p = st:FindFirstChild("UsePosition") or st:FindFirstChild("Interaction") or partOf(st)
    if not p then
        return false, "station has no position: " .. tostring(path)
    end
    return tpTo(p.Position, path)
end

local function tpToLandmark(path)
    local obj = workspace
    for part in string.gmatch(path, "[^%.]+") do
        obj = obj and obj:FindFirstChild(part) or nil
    end
    if not obj then
        local w1 = world1()
        obj = w1 and w1:FindFirstChild(path) or nil
    end
    local p = partOf(obj)
    if not p then
        return false, "landmark not found: " .. tostring(path)
    end
    return tpTo(p.Position, path)
end

local function refreshSkillList()
    local res = invoke("GetSkillState")
    if type(res) ~= "table" or type(res.skills) ~= "table" then
        return
    end
    local owned, map = {}, {}
    for _, sk in ipairs(res.skills) do
        if type(sk) == "table" and sk.owned and sk.id then
            local id = tostring(sk.id)
            map[id] = true
            S.skillMeta[id] = {
                cooldown = tonumber(sk.cooldown) or 2,
                targeting = type(sk.targeting) == "table" and sk.targeting.mode or "Self",
                action = type(sk.input) == "table" and sk.input.action or "Cast",
            }
            if not nonCombatSkills[id] and sk.skillType ~= "Passive" and sk.skillType ~= "Toggle" then
                owned[#owned + 1] = id
            end
        end
    end
    S.ownedSkills = map
    if #owned > 0 then
        S.skillIds = owned
    end
end

local function refreshMobNames()
    local seen, names = {}, { "Nearest" }
    for _, m in ipairs(getMobs()) do
        if not seen[m.model.Name] then
            seen[m.model.Name] = true
            names[#names + 1] = m.model.Name
        end
    end
    table.sort(names, function(a, b)
        if a == "Nearest" or b == "Nearest" then
            return a == "Nearest"
        end
        return a < b
    end)
    S.mobNames = names
    return names
end

local function refreshStationNames()
    local seen, names = {}, { "Auto Best" }
    for _, st in ipairs(listStations(true)) do
        if not seen[st.path] then
            seen[st.path] = true
            names[#names + 1] = st.path
        end
    end
    S.stationNames = names
    return names
end

local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.syncControls) ~= "function" then
    local okU, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
    end)
    if okU and type(body) == "string" then
        local fn = loadstring(body, "=nsmw-gui")
        if fn then
            local okM, mod = pcall(fn)
            if okM and type(mod) == "table" then
                guiLib = mod
            end
        end
    end
end

if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.new) ~= "function" then
    return "NSMW TALE OF CULTIVATION: UI library unavailable"
end

G.NSMW_GUI = guiLib
local ui = guiLib.new({
    title = "NSMW  ·  Tale of Cultivation",
    config_path = "NSMW_UI/taleofcultivation_ui.json",
    on_unload = function()
        if S.unload then
            S.unload()
        end
    end,
})
S.window = ui

toast = function(msg)
    if ui and msg and msg ~= "" then
        ui:notify({ title = "Tale of Cultivation", text = tostring(msg), duration = 2.4 })
    end
end

local function makeHud()
    local hud = ui:create_hud({
        name = "TaleHUD",
        width = 254,
        height = 44,
        detail_height = 176,
        position_key = "TaleHUD",
    })
    local head, detail = hud.head, hud.detail
    local right = Enum.TextXAlignment.Right
    ui:inline_icon(head, "bolt", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "Cultivation", 35, 12, 100, 15, nil, true)
    hud.state = hud:label(head, "Idle", 135, 12, 75, 13, right, true)
    hud.qiRealm = hud:label(detail, "-", 14, 10, 122, 14, nil, true)
    hud.qiProg = hud:label(detail, "-", 138, 10, 102, 13, right)
    hud.qiBar = hud:meter(detail, 14, 36, 226)
    for i, name in ipairs({ "Stones", "Jade", "HP" }) do
        local x = 14 + (i - 1) * 76
        hud:label(detail, name, x, 48, 74, 12)
        hud[name] = hud:label(detail, "-", x, 66, 74, 14, nil, true)
    end
    hud.phyRealm = hud:label(detail, "-", 14, 96, 122, 13, nil, true)
    hud.phyProg = hud:label(detail, "-", 138, 96, 102, 13, right)
    hud.phyBar = hud:meter(detail, 14, 121, 226)
    hud:label(detail, "Station", 14, 128, 60, 12)
    hud.station = hud:label(detail, "-", 76, 128, 164, 13, right, true)
    hud:label(detail, "Zone", 14, 148, 46, 12)
    hud.zone = hud:label(detail, "-", 62, 148, 178, 13, right, true)
    S.hud = hud
end

local function addToggle(group, key, title, cb, desc)
    local w = group:create_toggle(key, {
        title = title,
        description = desc,
        default = S.cfg[key] == true,
        callback = function(v)
            if S.dead then
                return
            end
            S.cfg[key] = v
            if cb then
                cb(v)
            end
        end,
    })
    S.cfg[key] = w:get_value() == true
    return w
end

local function addSlider(group, key, title, mn, mx, inc, rounding, suffix, cb)
    local w = group:create_slider(key, {
        title = title,
        minimum = mn,
        maximum = mx,
        default = S.cfg[key],
        increment = inc,
        rounding = rounding,
        suffix = suffix,
        callback = function(v)
            if S.dead then
                return
            end
            S.cfg[key] = v
            if cb then
                cb(v)
            end
        end,
    })
    S.cfg[key] = tonumber(w:get_value()) or S.cfg[key]
    return w
end

local function addDropdown(group, key, title, options, cb, desc)
    local w = group:create_dropdown(key, {
        title = title,
        options = options,
        default = S.cfg[key],
        description = desc,
        callback = function(v)
            if S.dead then
                return
            end
            S.cfg[key] = v
            if cb then
                cb(v)
            end
        end,
    })
    local v = w:get_value()
    if v ~= nil then
        S.cfg[key] = v
    end
    return w
end

local function addButton(group, title, text, fn)
    return group:create_button({
        title = title,
        button_text = text,
        callback = function()
            if S.dead then
                return
            end
            local _, msg = fn()
            if msg then
                toast(msg)
            end
        end,
    })
end

local function buildCultivationTab()
    local tab = ui:create_tab("Cultivation", "file:bolt", "Main")
    local gHud = tab:create_group("HUD & Live Stats", "left")
    addToggle(gHud, "hudOn", "Show Mini HUD", function(v)
        if S.hud then
            S.hud:set_visible(v)
        end
    end, "Compact floating cultivation status card")
    S.lblLiveStats = gHud:create_label({ title = "Livestats", text = "loading..." })
    S.lblLiveTrain = gHud:create_label({ title = "Training", text = "Idle" })
    S.lblAfkSession = gHud:create_label({ title = "AFK Session", text = "0s · +0 Qi · +0 Phys · +0 Stones" })

    local gTrain = tab:create_group("Auto Train", "right")
    addToggle(gTrain, "autoTrain", "Auto Train (station)", function(v)
        if not v then
            leaveStation()
            S.state.trainStatus = "Off"
        else
            S.state.trainStatus = "Starting..."
        end
    end, "Enters best unlocked station and runs TrainingStationAction")
    addToggle(gTrain, "trainToolFallback", "Tool Training Fallback", nil, "Uses Body Tempering / Qi Gathering tool when no station is available")
    addDropdown(gTrain, "trainStat", "Train Stat", { "Auto", "Physique", "Qi" }, function()
        if S.cfg.autoTrain then
            leaveStation()
        end
    end)
    S.stationDropdown = addDropdown(gTrain, "trainStationChoice", "Target Station", S.stationNames, function()
        if S.cfg.autoTrain then
            leaveStation()
        end
    end)
    addButton(gTrain, "Enter Best Station Now", "Enter", function()
        local best = pickStation()
        if not best then
            return false, "no unlocked station"
        end
        task.spawn(function()
            local ok = tryEnterStation(best)
            S.state.trainStatus = ok and ("Entered " .. best.path) or ("Enter failed " .. best.path)
            toast(S.state.trainStatus)
        end)
        return true, "entering " .. best.path
    end)
    addButton(gTrain, "Leave Station", "Leave", function()
        leaveStation()
        S.state.trainStatus = "Left station"
        return true, "leaving station"
    end)
    addButton(gTrain, "Scan Stations", "Scan", function()
        refreshStationNames()
        if S.stationDropdown then
            S.stationDropdown:set_options(S.stationNames, S.cfg.trainStationChoice)
        end
        local unlocked, locked = {}, 0
        for _, st in ipairs(listStations(true)) do
            if st.unlocked then
                unlocked[#unlocked + 1] = string.format("%s (x%s)", st.path, fmtNum(st.mult))
            else
                locked += 1
            end
        end
        local msg = string.format("Unlocked (%d): %s | Locked: %d", #unlocked, #unlocked > 0 and table.concat(unlocked, ", ") or "-", locked)
        if S.lblStationList then
            S.lblStationList:set_text(msg)
        end
        return true, string.format("found %d unlocked, %d locked", #unlocked, locked)
    end)
    S.lblStationList = gTrain:create_label({ title = "Stations", text = "-" })
end

local function buildBreakthroughTab()
    local tab = ui:create_tab("Breakthrough", "file:flame", "Main")
    local gBreak = tab:create_group("Breakthrough Info", "left")
    S.lblBreakQi = gBreak:create_label({ title = "Qi", text = "-" })
    S.lblBreakPhy = gBreak:create_label({ title = "Physique", text = "-" })
    addToggle(gBreak, "autoBreakQi", "Auto Breakthrough Qi", nil, "Fires RequestBreakthrough('Qi') when ready")
    addToggle(gBreak, "autoBreakPhysique", "Auto Breakthrough Physique", nil, "Fires RequestBreakthrough('Physique') when ready")
    addToggle(gBreak, "allowTribulation", "Allow Tribulation Breakthrough", nil, "Allow auto breakthrough when a tribulation is required")
    addToggle(gBreak, "autoBreakTrial", "Auto Complete Breakthrough Trial", nil, "Auto-solves Circuit, Seven Emotions, and all ActiveTrial modes")
    addToggle(gBreak, "autoTribulation", "Auto Confirm Tribulation", nil, "Auto confirms tribulation / Heart Demon prompts")
    addToggle(gBreak, "autoHeartDemon", "Auto Fight Heart Demon Arena", nil, "Automatically fights inside Heart Demon Arena")
    addToggle(gBreak, "autoSevenStars", "Auto Seven Stars Altar", nil, "Automatically chooses Seven Stars Altar when ready (Spirit Stones)")
    addButton(gBreak, "Refresh Breakthrough Info", "Refresh", function()
        S.breakInfoAt = 0
        local info = refreshBreakthrough()
        return info ~= nil, info and "breakthrough info refreshed" or "no info"
    end)

    local gAct = tab:create_group("Manual Breakthrough", "right")
    for _, key in ipairs({ "Qi", "Physique" }) do
        addButton(gAct, "Breakthrough " .. key, key, function()
            requestBreakthrough(key, false)
            return true, key .. " breakthrough requested"
        end)
    end
    S.lblBreakResult = gAct:create_label({ title = "Last Result", text = "-" })
end

local function buildQuestTab()
    local tab = ui:create_tab("Quests & Rewards", "file:target", "Main")
    local gQ = tab:create_group("Quests", "left")
    addToggle(gQ, "autoClaimQuests", "Auto Claim Ready Quests", nil, "Polls GetQuestState and claims Ready quests")
    addToggle(gQ, "autoQuestRunner", "Auto Quest Runner (Mob & Turn-In)", nil, "Farms active quest mobs and talks to NPC to turn in Ready quests")
    addButton(gQ, "Refresh Quests", "Refresh", function()
        local st = refreshQuests()
        return st ~= nil, st and "quests refreshed" or "no quest data"
    end)
    addButton(gQ, "Claim Ready Quests Now", "Claim", function()
        local st = refreshQuests()
        local ready = questsReadyToClaim(st)
        for _, id in ipairs(ready) do
            S.claimedQuestAt[id] = os.clock()
            fire("QuestRewardsClaim", id)
        end
        return #ready > 0, #ready > 0 and ("claimed " .. tostring(#ready)) or "nothing ready to claim"
    end)
    S.lblQuests = gQ:create_label({ title = "Active Quests", text = "-" })

    local gR = tab:create_group("Daily & Playtime Rewards", "right")
    addToggle(gR, "autoClaimRewards", "Auto Claim Daily / Playtime", nil, "Claims daily and unclaimed playtime rewards")
    addButton(gR, "Claim Daily Reward", "Daily", function()
        local res = invoke("ClaimReward", "Daily", nil)
        local ok = type(res) == "table" and res.ok == true
        return ok, type(res) == "table" and tostring(res.message or "done") or "no response"
    end)
    addButton(gR, "Claim Next Playtime Reward", "Playtime", claimNextPlaytime)
    addButton(gR, "Refresh Rewards", "Refresh", function()
        local st = refreshRewards()
        return st ~= nil, st and "rewards refreshed" or "no rewards data"
    end)
    S.lblRewards = gR:create_label({ title = "Reward State", text = "-" })
end

local function buildCombatTab()
    local tab = ui:create_tab("Combat", "file:combat", "Combat")
    local gFarm = tab:create_group("Auto Farm & Safety", "left")
    addToggle(gFarm, "autoFarm", "Auto Farm Mob", nil, "Hovers behind target mob and attacks automatically")
    addToggle(gFarm, "autoBossFarm", "Auto Farm Live Bosses", nil, "Prioritizes active world bosses from GetBossSummons")
    addToggle(gFarm, "bossInterrupt", "Interrupt Train for Boss", nil, "Leaves training station for live bosses, then resumes training")
    S.mobDropdown = addDropdown(gFarm, "farmTarget", "Target Mob", S.mobNames)
    addSlider(gFarm, "farmDistance", "Farm Offset", 3, 16, 1, true, " studs")
    addToggle(gFarm, "safeRetreat", "Safezone Retreat on Low HP", nil, "Retreats to Safezone until HP recovers to 80%")
    addSlider(gFarm, "retreatHpPct", "Retreat HP Threshold", 10, 75, 5, true, "%")
    addButton(gFarm, "Refresh Mob List", "Refresh", function()
        local list = refreshMobNames()
        if S.mobDropdown then
            S.mobDropdown:set_options(list, S.cfg.farmTarget)
        end
        return true, string.format("found %d mob types", #list - 1)
    end)

    local gCombat = tab:create_group("Skills & Defense", "right")
    addToggle(gCombat, "autoM1", "Auto M1", nil, "Swings BasicCombatAttack when a mob is in range")
    addToggle(gCombat, "autoSkill", "Auto Skill", function(v)
        if v then
            task.spawn(refreshSkillList)
        end
    end, "Casts skills on target mob when off cooldown")
    addToggle(gCombat, "skillRotation", "Skill Rotation (All Owned)", nil, "Cycles through all owned offensive skills off cooldown")
    addToggle(gCombat, "autoBuffs", "Auto Combat Buffs", nil, "Keeps Qi Strengthening, Floating Sword & Domains active")
    S.skillDropdown = addDropdown(gCombat, "combatSkill", "Fallback Skill", S.skillIds)
    addSlider(gCombat, "combatRange", "Combat Range", 5, 120, 1, true, " studs")
    addToggle(gCombat, "autoBlock", "Auto Block / Parry", nil, "Briefly holds Block when nearby mobs start an attack")
    addToggle(gCombat, "autoEvasive", "Auto Evasive", nil, "Uses Evasive when hitstunned or low HP near mobs")
    addToggle(gCombat, "autoPressureClash", "Auto Pressure Clash", nil, "Automatically types Pressure Clash key sequences")
    addToggle(gCombat, "autoSprint", "Auto Sprint", function(v)
        fire("SetSprinting", v == true)
    end)
    S.lblCombat = gCombat:create_label({ title = "Combat Status", text = "-" })
    addButton(gCombat, "Refresh Skill List", "Refresh", function()
        refreshSkillList()
        if S.skillDropdown then
            S.skillDropdown:set_options(S.skillIds, S.cfg.combatSkill)
        end
        return true, "skills: " .. table.concat(S.skillIds, ", ")
    end)
end

local function buildVisualTab()
    local tab = ui:create_tab("ESP & Visuals", "file:visual", "Visuals")
    local gEsp = tab:create_group("ESP", "left")
    addToggle(gEsp, "espMobs", "ESP Mobs", nil, "Name, realm, HP, distance")
    addToggle(gEsp, "espNpcs", "ESP NPCs", nil, "World1.NPCs")
    addToggle(gEsp, "espPlayers", "ESP Players", nil, "Name, realm, distance")
    addToggle(gEsp, "espStations", "ESP Training Stations", nil, "Unlocked stations only")
    addToggle(gEsp, "espHerbs", "ESP Spirit Herbs", nil, "World1.SpiritHerbs")
    addToggle(gEsp, "espBuried", "ESP Buried Qi / Chests", nil, "Active BuriedQi & MapChest spots")
    addToggle(gEsp, "espSouls", "ESP Soul Pouches & Bodies", nil, "Active SoulPouches & SoulBodies")
    addToggle(gEsp, "espChests", "ESP World Chests", nil, "Spawned treasure/inheritance chests in workspace")
    addSlider(gEsp, "espMaxDist", "ESP Max Distance", 20, 2000, 10, true, " studs")

    local gVis = tab:create_group("Visuals", "right")
    addToggle(gVis, "fullbright", "Fullbright", applyLighting)
    addToggle(gVis, "noFog", "No Fog", applyLighting)
    addToggle(gVis, "fovOn", "Override FOV", applyFov)
    addSlider(gVis, "fovVal", "FOV", 60, 120, 1, true, "", function(v)
        S.cfg.fovVal = math.floor(v + 0.5)
        if S.cfg.fovOn then
            applyFov()
        end
    end)
end

local function buildWorldTab()
    local tab = ui:create_tab("World & Market", "file:target", "Misc")
    local gGather = tab:create_group("Gathering, Mining & Souls", "left")
    addToggle(gGather, "autoPerfectMine", "Auto Perfect Mine", nil, "Automatically lands Perfect strikes during mining")
    addToggle(gGather, "autoMineVeins", "Auto Mine Nearby Veins", nil, "Prompts available mining veins automatically")
    addToggle(gGather, "autoHerbs", "Auto Gather Spirit Herbs", nil, "Prompts available SpiritHerbs")
    addToggle(gGather, "autoDig", "Auto Dig Buried Qi / Chests", nil, "Prompts active BuriedQi and MapChest spots")
    addToggle(gGather, "autoSouls", "Auto Collect Souls / SoulReap", nil, "Prompts SoulPouches/Bodies and casts SoulReap")
    addToggle(gGather, "autoChests", "Auto Collect World Chests", nil, "Teleports and opens spawned chests in workspace")
    addToggle(gGather, "autoOpenChests", "Auto Open Inventory Chests & Maps", nil, "Opens inventory chests, combines fragments, and crafts scriptures")
    addButton(gGather, "Open Chests & Combine Now", "Open", openInventoryChestsNow)
    addButton(gGather, "Test Talent (Heaven Stele)", "Test", testHeavenSteleNow)

    local gGacha = tab:create_group("Gacha & Ghost Market", "right")
    addDropdown(gGacha, "targetRarity", "Stop Roll Rarity", { "Rare", "Epic", "Legendary", "Mythic", "Secret", "Divine" })
    addToggle(gGacha, "autoRollAptitude", "Auto Roll Aptitude", nil, "Rolls Aptitude until Target Rarity or out of tokens")
    addToggle(gGacha, "autoRollRoot", "Auto Roll Spirit Root", nil, "Awakens Spirit Root until Target Rarity or out of tokens")
    S.lblRollStatus = gGacha:create_label({ title = "Roll Status", text = "-" })
    addToggle(gGacha, "watchGhostMarket", "Watch Ghost Market", nil, "Alerts when Ghost Market opens at night")
    S.lblMarketStatus = gGacha:create_label({ title = "Ghost Market", text = "-" })
    addButton(gGacha, "Check Ghost Market Now", "Check", function()
        local gm = remote("GhostMarketRequest")
        if not gm or not gm:IsA("RemoteFunction") then
            return false, "remote unavailable"
        end
        local ok, openNow, msg = pcall(gm.InvokeServer, gm, "GetState")
        local text = ok and (openNow and "OPEN" or tostring(msg or "Closed")) or "error"
        S.state.marketStatus = text
        return ok and openNow == true, "Ghost Market: " .. text
    end)
end

local function buildTravelTab()
    local tab = ui:create_tab("Travel", "file:player", "Misc")
    local gMove = tab:create_group("Movement & Landmarks", "left")
    addToggle(gMove, "speedOn", "Override WalkSpeed", applySpeed)
    addSlider(gMove, "speedVal", "WalkSpeed", 16, 120, 2, true, "", applySpeed)
    addToggle(gMove, "noclipOn", "No-Clip", function(v)
        if not v then
            restoreNoclip()
        end
    end)
    addButton(gMove, "Toggle Water Running", "Toggle", function()
        fire("RequestSkill", "WaterRunning", "Toggle")
        return true, "toggled Water Running"
    end)
    addButton(gMove, "Toggle Flight", "Toggle", function()
        fire("RequestSkill", "Flight", "Toggle")
        return true, "toggled Flight"
    end)

    local spots = {
        { "Martial Hall (Horse Stance)", true, "MartialHall.DojoHorseStance1" },
        { "Qi Grounds (Talisman Mat)", true, "QiGrounds.Talisman Mat" },
        { "Sect Hall", false, "SectHall" },
        { "Altar", false, "Altar" },
        { "Cauldron Station", false, "CauldronStation" },
        { "Safezone", false, "World1.Safezone" },
        { "Spawn Shrines", false, "World1.SpawnShrines" },
        { "Ghost Market", false, "World1.GhostMarket" },
        { "Fallen Rift", false, "World1.FallenRift" },
        { "Seven Stars Altar", false, "World1.SevenStarsAltar" },
        { "Practice Steles", false, "World1.PracticeSteles" },
        { "Heaven Stele (TitleTest)", false, "TitleTest" },
    }
    for _, spot in ipairs(spots) do
        addButton(gMove, spot[1], "TP", function()
            return spot[2] and tpToStation(spot[3]) or tpToLandmark(spot[3])
        end)
    end

    local gZones = tab:create_group("Zones & NPCs", "right")
    local zones = {
        { "Zone: Mortal Origin Isle", "World1.Zones.Mortal Origin Isle" },
        { "Zone: Bandit Outpost", "World1.Zones.Bandit Outpost" },
        { "Zone: Rogue Disciple Camp", "World1.Zones.Rogue Disciple Camp" },
        { "Zone: Spirit Root Isle", "World1.Zones.Spirit Root Isle" },
        { "Zone: Isle of Ten Thousand Sects", "World1.Zones.Isle of Ten Thousand Sects" },
        { "Zone: Nine Bends Grotto", "World1.Zones.NineBendsGrotto" },
        { "Qi Area: Jade Pool Falls", "World1.QiAreas.Jade Pool Falls" },
        { "Qi Area: Wutong Tree", "World1.QiAreas.Vermilion Bird's Wutong Tree" },
        { "Qi Area: Dao Stele Forest", "World1.QiAreas.Dao Stele Forest" },
        { "Qi Area: Coiling Dragon Peak", "World1.QiAreas.Coiling Dragon Peak" },
        { "NPC: Hall Master Song", "World1.NPCs.Hall Master Song" },
        { "NPC: Shopkeeper Qian", "World1.NPCs.Shopkeeper Qian" },
        { "NPC: Elder Ming", "World1.NPCs.Elder Ming" },
        { "NPC: Elder Xue Lian", "World1.NPCs.Elder Xue Lian" },
    }
    for _, z in ipairs(zones) do
        addButton(gZones, z[1], "TP", function()
            return tpToLandmark(z[2])
        end)
    end
end

local function buildUtilTab()
    local tab = ui:create_tab("Progression & Utility", "file:panels", "Misc")
    local gAuto = tab:create_group("Progression Automation", "left")
    addToggle(gAuto, "autoCleanseMeridian", "Auto Cleanse Meridians", nil, "Cleanses unlocked meridians when points are available")
    addToggle(gAuto, "autoEquipBestManual", "Auto Equip Best Manual", nil, "Automatically equips highest-multiplier owned manual")
    addToggle(gAuto, "autoRefineManual", "Auto Refine Equipped Manual", nil, "Automatically refines equipped manual when affordable")
    addToggle(gAuto, "autoUsePills", "Auto Use Selected Pill", nil, "Activates selected pill from inventory")
    addDropdown(gAuto, "pillChoice", "Pill", S.pillNames)
    addButton(gAuto, "Buy Best Manual (Merchant)", "Buy", buyBestManualNow)
    addButton(gAuto, "Check Seven Stars Altar", "Check", function()
        local res = invoke("SevenStarsAltar", "state")
        local st = type(res) == "table" and res.state or nil
        if type(st) ~= "table" then
            return false, "no Seven Stars data"
        end
        return st.canChoose == true, st.canChoose and "Seven Stars READY!" or tostring(st.reason or "not ready")
    end)
    addButton(gAuto, "Equip Best Owned Manual", "Equip", function()
        local best = bestOwnedManual(invoke("GetManualState"), S.cfg.trainStat)
        if not best then
            return false, "no owned manual found"
        end
        fire("RequestEquipManual", best)
        return true, "equipped manual: " .. tostring(best)
    end)
    addButton(gAuto, "Cleanse Next Meridian", "Cleanse", function()
        local id = nextCleanseMeridian(invoke("GetMeridianState"))
        if not id then
            return false, "no meridian ready to cleanse"
        end
        fire("RequestCleanseMeridian", id)
        return true, "cleansed: " .. tostring(id)
    end)

    local gProg = tab:create_group("Progression Viewer", "right")
    S.lblProg = gProg:create_label({ title = "Progression", text = "-" })
    addButton(gProg, "Talent & Aptitude", "Read", function()
        local res = invoke("GetTalentState")
        if type(res) ~= "table" then
            return false, "no talent data"
        end
        local apt = res.aptitude or {}
        local slots = {}
        for i, sl in ipairs(res.slots or {}) do
            slots[#slots + 1] = tostring(i) .. (sl.unlocked and " on" or " off")
        end
        S.lblProg:set_text(string.format(
            "Aptitude: %s (Qi x%.2f, Phys x%.2f, Exp x%.2f) | slots: %s | pity %s/%s",
            tostring(apt.displayName or res.equippedAptitude or "?"),
            tonumber(apt.qiMultiplier) or 1,
            tonumber(apt.physiqueMultiplier) or 1,
            tonumber(apt.manualExpMultiplier) or 1,
            table.concat(slots, ", "),
            tostring(res.pityCount or 0),
            tostring(res.pityLimit or 0)
        ))
        return true, "talent read"
    end)
    addButton(gProg, "Roots", "Read", function()
        local res = invoke("GetRootState")
        if type(res) ~= "table" then
            return false, "no root data"
        end
        S.lblProg:set_text(string.format(
            "Roots: %d/%d | essence %s | tokens %s | Qi x%.2f, Phys x%.2f, Exp x%.2f",
            #(res.equippedRoots or {}),
            tonumber(res.maxSlots) or 0,
            tostring(res.rootEssence or 0),
            tostring(res.rootAwakeningTokens or 0),
            tonumber(res.rootQiMultiplier) or 1,
            tonumber(res.rootPhysiqueMultiplier) or 1,
            tonumber(res.rootManualExpMultiplier) or 1
        ))
        return true, "roots read"
    end)
    addButton(gProg, "Meridians", "Read", function()
        local res = invoke("GetMeridianState")
        if type(res) ~= "table" then
            return false, "no meridian data"
        end
        local count = 0
        for _, v in pairs(res.cleansedMeridians or {}) do
            if (tonumber(v) or 0) > 0 then
                count += 1
            end
        end
        S.lblProg:set_text(string.format(
            "Meridians: tier %s | pts %s | Qi x%.2f, Phys x%.2f | cleansed %d",
            tostring(res.meridianTierUnlocked or 0),
            tostring(res.meridianPoints or 0),
            tonumber(res.meridianQiMultiplier) or 1,
            tonumber(res.meridianPhysiqueMultiplier) or 1,
            count
        ))
        return true, "meridians read"
    end)
    addButton(gProg, "Manual & Pills", "Read", function()
        local man = invoke("GetManualState")
        local pills = invoke("GetPillInventory")
        local parts = {}
        if type(man) == "table" then
            parts[#parts + 1] = string.format("Manual: %s (Qi x%.2f, Phys x%.2f)", tostring(man.equippedManual or "-"), tonumber(man.manualQiMultiplier) or 1, tonumber(man.manualPhysiqueMultiplier) or 1)
        end
        if type(pills) == "table" and type(pills.owned) == "table" then
            local owned = {}
            for k, v in pairs(pills.owned) do
                if (tonumber(v) or 0) > 0 then
                    owned[#owned + 1] = tostring(k) .. " x" .. tostring(v)
                end
            end
            parts[#parts + 1] = "Pills: " .. (#owned > 0 and table.concat(owned, ", ") or "none")
        end
        S.lblProg:set_text(#parts > 0 and table.concat(parts, " | ") or "no data")
        return true, "manual & pills read"
    end)
    addButton(gProg, "Stats & Bosses", "Read", function()
        local stats = invoke("GetStatistics")
        local bosses = refreshBosses()
        local parts = {}
        if type(stats) == "table" and type(stats.stats) == "table" then
            local st = stats.stats
            local kills = 0
            for _, v in pairs(st.mobKills or {}) do
                kills += tonumber(v) or 0
            end
            parts[#parts + 1] = string.format("Kills %d | deaths %s | time %s", kills, tostring(st.deaths or 0), fmtTime(stats.playtime or 0))
        end
        if type(bosses) == "table" then
            local here = {}
            for _, b in ipairs(bosses) do
                if type(b) == "table" and b.here then
                    here[#here + 1] = tostring(b.name or "?")
                end
            end
            parts[#parts + 1] = "Bosses: " .. (#here > 0 and table.concat(here, ", ") or "none")
        end
        S.lblProg:set_text(#parts > 0 and table.concat(parts, " | ") or "no stats")
        return true, "stats read"
    end)

    local gUtil = tab:create_group("Utility", "right")
    S.codeBox = gUtil:create_textbox({ title = "Redeem Code", placeholder = "CODE" })
    addButton(gUtil, "Redeem Code", "Redeem", function()
        local code = S.codeBox and tostring(S.codeBox:get_value() or ""):gsub("%s+", "") or ""
        if code == "" then
            return false, "type a code first"
        end
        local res = invoke("RedeemCode", code)
        return true, "redeem: " .. tostring(type(res) == "table" and (res.message or res.ok) or res)
    end)
    addToggle(gUtil, "antiAfk", "Anti-AFK", function()
        applyAntiAfk()
    end, "Disables IdleRejoinClient and pulses VirtualUser")
    addToggle(gUtil, "afkLowVfx", "AFK Low-VFX Mode", function()
        applyLowVfx()
    end, "Enables UltraPerformance and disables aura/snow VFX")
    addToggle(gUtil, "autoSkipPopups", "Auto Dismiss Popups", nil, "Auto-hides Quest and Dialogue popups while AFK")
end

makeHud()
buildCultivationTab()
buildBreakthroughTab()
buildQuestTab()
buildCombatTab()
buildVisualTab()
buildWorldTab()
buildTravelTab()
buildUtilTab()
ui:create_settings({
    version = "v1.5",
    description = "Cultivation HUD, auto train, breakthrough & Seven Emotions/Heart Demon, quest runner, chests, merchant/manual refine & AFK suite.",
    reset_hud = function()
        if S.hud then
            S.hud:reset()
        end
    end,
})

S.hud:set_visible(S.cfg.hudOn)
if S.cfg.fullbright or S.cfg.noFog then
    applyLighting()
end
if S.cfg.fovOn then
    applyFov()
end
if S.cfg.speedOn then
    applySpeed()
end
applyAntiAfk()
if S.cfg.afkLowVfx then
    applyLowVfx()
end

conn(LP.CharacterAdded:Connect(function()
    S.retreating = false
    S.enteringStation = false
    S.blockUntil = 0
    S.stationUpgradeAt = 0
    restoreNoclip()
    task.delay(0.4, function()
        if alive() and S.cfg.speedOn then
            applySpeed()
        end
    end)
end))

conn(LP.Idled:Connect(function()
    if S.cfg.antiAfk then
        pulseVirtualUser()
    end
end))

local breakResultRem = remote("BreakthroughResult")
if breakResultRem and breakResultRem:IsA("RemoteEvent") then
    conn(breakResultRem.OnClientEvent:Connect(function(statType, ok, msg)
        local text = string.format("%s %s: %s", tostring(statType or "?"), ok and "Success" or "Result", tostring(msg or "-"))
        S.state.breakResult = text
        S.breakInfoAt = 0
        S.stationsAt = 0
        S.breakingUntil = 0
        if S.lblBreakResult then
            S.lblBreakResult:set_text(text)
        end
        if not ok and type(msg) == "string" then
            local sec = tonumber(msg:match("(%d+)%s+more%s+seconds"))
            if sec and sec > 0 then
                S.breakAttemptAt = os.clock() + sec
            end
        end
        toast(text)
    end))
end

local sevenRem = remote("SevenEmotions")
if sevenRem and sevenRem:IsA("RemoteEvent") then
    conn(sevenRem.OnClientEvent:Connect(function(action, token, payload)
        if action == "Begin" then
            S.sevenTrial = { token = token, origin = typeof(payload) == "Vector3" and payload or myPos(), pos = nil, struck = {} }
        elseif action == "End" then
            local endedToken = token
            task.delay(2.5, function()
                if S.sevenTrial and S.sevenTrial.token == endedToken then
                    S.sevenTrial = nil
                end
            end)
        elseif action == "Struck" and S.sevenTrial and S.sevenTrial.token == token and payload ~= nil then
            S.sevenTrial.struck[payload] = true
        elseif not S.cfg.autoBreakTrial then
            return
        elseif action == "Apparition" and type(payload) == "table" and payload.index ~= nil then
            local cur = S.sevenTrial or { token = token, origin = myPos(), struck = {} }
            cur.token = token
            cur.pos = payload.position
            S.sevenTrial = cur
            local idx = payload.index
            local spawnedAt = os.clock()
            task.spawn(function()
                while alive() and S.cfg.autoBreakTrial and S.sevenTrial and S.sevenTrial.token == token and not S.sevenTrial.struck[idx] do
                    local t = S.sevenTrial
                    local targetPos = typeof(t.pos) == "Vector3" and t.pos or t.origin
                    local hum = myHumanoid()
                    local curPos = myPos()
                    local dist = math.huge
                    if typeof(targetPos) == "Vector3" and typeof(t.origin) == "Vector3" then
                        dist = (Vector3.new(curPos.X, targetPos.Y, curPos.Z) - targetPos).Magnitude
                        if hum then
                            local toOrigin = Vector3.new(t.origin.X - targetPos.X, 0, t.origin.Z - targetPos.Z)
                            local back = toOrigin.Magnitude > 0.1 and toOrigin.Unit or Vector3.new(0, 0, 1)
                            local goal = Vector3.new(targetPos.X + back.X * 5.0, curPos.Y, targetPos.Z + back.Z * 5.0)
                            local flat = Vector3.new(goal.X - t.origin.X, 0, goal.Z - t.origin.Z)
                            if flat.Magnitude > 11 then
                                flat = flat.Unit * 11
                                goal = Vector3.new(t.origin.X + flat.X, curPos.Y, t.origin.Z + flat.Z)
                            end
                            hum:MoveTo(goal)
                        end
                    end
                    if os.clock() - spawnedAt >= 0.9 and dist <= 7.2 then
                        fire("SevenEmotions", "Strike", token, idx)
                        task.wait(0.25)
                    else
                        task.wait(0.1)
                    end
                end
            end)
        elseif action == "ApparitionPosition" and type(payload) == "table" and S.sevenTrial and S.sevenTrial.token == token then
            S.sevenTrial.pos = payload.position
        end
    end))
end

local trialRem = remote("BreakthroughTrial")
if trialRem and trialRem:IsA("RemoteEvent") then
    conn(trialRem.OnClientEvent:Connect(function(action, payload)
        if action ~= "Start" or type(payload) ~= "table" or not S.cfg.autoBreakTrial then
            return
        end
        local schedule, id = payload.schedule, payload.id
        if type(schedule) ~= "table" or id == nil then
            return
        end
        local lead = tonumber(payload.lead) or 1.5
        local dur = (tonumber(schedule.duration) or 4) + 0.15
        local events = buildTrialEvents(schedule)
        task.spawn(function()
            task.wait(lead + dur)
            if alive() and S.cfg.autoBreakTrial then
                fire("BreakthroughTrial", "Submit", id, events, dur)
                toast("submitted breakthrough trial")
            end
        end)
    end))
end

local dodgeHazardKinds = {
    bolt = true,
    black = true,
    blood = true,
    reap = true,
    palm = true,
    sword = true,
    slam = true,
    rock = true,
    splash = true,
    band = true,
}

local blockHazardKinds = {
    seeker = true,
    great = true,
    shot = true,
    strike = true,
}

local function setTrialBlock(t, want, holdUntil)
    if want then
        if holdUntil and holdUntil > (t.blockUntil or 0) then
            t.blockUntil = holdUntil
        end
        if not t.blocking then
            t.blocking = true
            fire("RequestSkill", "Block", "Start")
        end
    elseif t.blocking then
        t.blocking = false
        t.blockUntil = 0
        fire("RequestSkill", "Block", "Stop")
    end
end

local function trialPivot(pos, lookAtPos)
    local ch, root = LP.Character, myRoot()
    if not ch or not root or typeof(pos) ~= "Vector3" then
        return
    end
    root.AssemblyLinearVelocity = Vector3.zero
    pcall(function()
        if typeof(lookAtPos) == "Vector3" and (lookAtPos - pos).Magnitude > 0.2 then
            local flatLook = Vector3.new(lookAtPos.X, pos.Y, lookAtPos.Z)
            if (flatLook - pos).Magnitude > 0.2 then
                ch:PivotTo(CFrame.lookAt(pos, flatLook))
                return
            end
        end
        ch:PivotTo(CFrame.new(pos))
    end)
end

local function hazardDangerousAt(h, pt, now)
    if not dodgeHazardKinds[h.kind] then
        return false
    end
    local at = tonumber(h.at)
    if not at or at < now - 0.35 or at > now + 3.0 then
        return false
    end
    if typeof(h.pos) ~= "Vector3" then
        return false
    end
    if h.kind == "band" then
        local dir = typeof(h.dir) == "Vector3" and Vector3.new(h.dir.X, 0, h.dir.Z) or Vector3.new(1, 0, 0)
        if dir.Magnitude < 0.01 then
            dir = Vector3.new(1, 0, 0)
        else
            dir = dir.Unit
        end
        local rel = Vector3.new(pt.X - h.pos.X, 0, pt.Z - h.pos.Z)
        local along = rel:Dot(dir)
        local halfLen = (tonumber(h.length) or 30) * 0.5 + 3
        if math.abs(along) > halfLen then
            return false
        end
        local gap = tonumber(h.gap) or 0
        if gap > 0 and math.abs(along - (tonumber(h.gapAt) or 0)) <= math.max(0, gap * 0.5 - 1.5) then
            return false
        end
        local perp = math.abs(rel.X * (-dir.Z) + rel.Z * dir.X)
        return perp <= (tonumber(h.width) or 6) * 0.5 + 4.0
    end
    local dx = pt.X - h.pos.X
    local dz = pt.Z - h.pos.Z
    local r = (tonumber(h.radius) or 5) + 4.5
    return (dx * dx + dz * dz) <= (r * r)
end

local function findSafeTrialPos(t, curPos, now)
    local inDanger = false
    for _, h in pairs(t.hazards) do
        if hazardDangerousAt(h, curPos, now) then
            inDanger = true
            break
        end
    end
    if not inDanger then
        return nil
    end
    local anchor = typeof(t.arena) == "Vector3" and t.arena or t.origin or curPos
    local maxR = typeof(t.arena) == "Vector3" and 13.5 or 26
    local bestPos, bestClear = nil, -1
    for _, rad in ipairs({ 8, 13, 18 }) do
        for i = 0, 11 do
            local ang = (i / 12) * math.pi * 2
            local cand = Vector3.new(curPos.X + math.cos(ang) * rad, curPos.Y, curPos.Z + math.sin(ang) * rad)
            local flat = Vector3.new(cand.X - anchor.X, 0, cand.Z - anchor.Z)
            if flat.Magnitude > maxR then
                flat = flat.Unit * maxR
                cand = Vector3.new(anchor.X + flat.X, curPos.Y, anchor.Z + flat.Z)
            end
            local safe = true
            local minClear = math.huge
            for _, h in pairs(t.hazards) do
                if hazardDangerousAt(h, cand, now) then
                    safe = false
                end
                if dodgeHazardKinds[h.kind] and typeof(h.pos) == "Vector3" then
                    local d = Vector3.new(cand.X - h.pos.X, 0, cand.Z - h.pos.Z).Magnitude - (tonumber(h.radius) or 5)
                    if d < minClear then
                        minClear = d
                    end
                end
            end
            if safe then
                return cand
            end
            if minClear > bestClear then
                bestClear = minClear
                bestPos = cand
            end
        end
    end
    return bestPos
end

local function findTrialStandIn()
    local folder = workspace:FindFirstChild("SparStandIns")
    if not folder then
        return nil
    end
    for _, ch in ipairs(folder:GetChildren()) do
        if ch.Name == "TrialStandIn" and ch:GetAttribute("SparStandInFor") == LP.UserId then
            return ch:FindFirstChild("HumanoidRootPart") or partOf(ch)
        end
    end
    return nil
end

local function solveTrialHazards(t, curPos, now)
    for hid, h in pairs(t.hazards) do
        local at = tonumber(h.at) or 0
        local expiry = h.kind == "wave" and (at + (tonumber(h.maxRadius) or 46) / math.max(tonumber(h.speed) or 24, 1) + 0.5) or (at + 1.5)
        if now > expiry then
            t.hazards[hid] = nil
        end
    end

    for _, h in pairs(t.hazards) do
        if h.kind == "press" and h.at and now >= h.at - 1.0 and now <= h.at + 0.25 then
            local root = myRoot()
            if root then
                root.AssemblyLinearVelocity = Vector3.zero
            end
            return true
        end
    end

    local absorbTarget = nil
    for _, h in pairs(t.hazards) do
        if h.kind == "absorb" and typeof(h.pos) == "Vector3" and h.at and h.at >= now - 0.1 and h.at <= now + 2.2 then
            if not absorbTarget or h.at < absorbTarget.at then
                absorbTarget = h
            end
        end
    end
    if absorbTarget then
        local goal = Vector3.new(absorbTarget.pos.X, curPos.Y, absorbTarget.pos.Z)
        local unsafe = false
        for _, h in pairs(t.hazards) do
            if h.kind == "black" and hazardDangerousAt(h, goal, now) then
                unsafe = true
                break
            end
        end
        if not unsafe then
            if (curPos - goal).Magnitude > 2.2 then
                trialPivot(goal)
            end
            if absorbTarget.at - now <= 0.55 then
                setTrialBlock(t, true, absorbTarget.at + 0.2)
            end
            return true
        end
    end

    for _, h in pairs(t.hazards) do
        if blockHazardKinds[h.kind] and h.at and h.at >= now - 0.1 and h.at <= now + 0.52 then
            if h.kind == "strike" and h.dummy and t.dummies[h.dummy] then
                local dPos = t.dummies[h.dummy].pos
                if typeof(dPos) == "Vector3" then
                    trialPivot(curPos, dPos)
                end
            end
            setTrialBlock(t, true, h.at + 0.22)
            return true
        end
    end

    for _, h in pairs(t.hazards) do
        if h.kind == "wave" and typeof(h.pos) == "Vector3" and h.at then
            local spd = math.max(tonumber(h.speed) or 24, 1)
            local waveR = (now - h.at) * spd
            local dist = Vector3.new(curPos.X - h.pos.X, 0, curPos.Z - h.pos.Z).Magnitude
            if waveR >= -4 and math.abs(dist - waveR) <= 6 then
                local hum = myHumanoid()
                if hum then
                    hum.Jump = true
                end
            end
        end
    end

    local safePos = findSafeTrialPos(t, curPos, now)
    if safePos then
        trialPivot(safePos)
        return true
    end
    return false
end

local function stepTrialDuel(t, curPos, now)
    local d = t.duel
    if not d or typeof(d.pos) ~= "Vector3" then
        return
    end
    if d.parryAt and now >= d.parryAt - 0.35 and now <= d.parryAt + 0.15 then
        trialPivot(curPos, d.pos)
        setTrialBlock(t, true, d.parryAt + 0.2)
        return
    end
    if t.blocking and now < t.blockUntil then
        return
    end
    local flat = Vector3.new(curPos.X - d.pos.X, 0, curPos.Z - d.pos.Z)
    local dir = flat.Magnitude > 0.2 and flat.Unit or Vector3.new(0, 0, 1)
    local goal = Vector3.new(d.pos.X + dir.X * 3.8, curPos.Y, d.pos.Z + dir.Z * 3.8)
    if (curPos - goal).Magnitude > 1.8 or now - (t.duelPivotAt or 0) >= 0.22 then
        t.duelPivotAt = now
        trialPivot(goal, d.pos)
    end
    if not d.blocking and now - (t.m1At or 0) >= 0.32 then
        t.m1At = now
        sendM1()
    end
    if not d.blocking and now - (t.skillAt or 0) >= 0.5 and #S.skillIds > 0 then
        local standIn = findTrialStandIn()
        if standIn then
            local sid, nextCursor = pickReadySkill(S.skillIds, S.skillCooldowns, S.skillCursor, os.clock())
            if sid and castSkill(sid, standIn) then
                S.skillCursor = nextCursor
                t.skillAt = now
            end
        end
    end
end

local function stepActiveTrial(t)
    if not t.active or not S.cfg.autoBreakTrial then
        return
    end
    local root = myRoot()
    if not root then
        return
    end
    local curPos = root.Position
    local now = workspace:GetServerTimeNow()

    if t.blocking and now >= (t.blockUntil or 0) then
        setTrialBlock(t, false)
    end

    if t.engine == "Rebirth" and type(t.shatterMotes) == "table" then
        if now - (t.stepAt or 0) >= 0.12 then
            for _, m in ipairs(t.shatterMotes) do
                if not m.taken and typeof(m.pos) == "Vector3" then
                    t.stepAt = now
                    trialPivot(m.pos + Vector3.new(0, 2, 0))
                    return
                end
            end
        end
        return
    end

    if t.engine == "Flight" then
        local rings = t.layout and t.layout.rings
        if type(rings) == "table" and rings[t.ringIdx] and typeof(rings[t.ringIdx].p) == "Vector3" then
            local target = rings[t.ringIdx].p
            local nextRing = rings[t.ringIdx + 1]
            local lookAt = (nextRing and typeof(nextRing.p) == "Vector3") and nextRing.p or target
            local delta = target - curPos
            local dist = delta.Magnitude
            local step = dist <= 18 and target or (curPos + delta.Unit * 18)
            trialPivot(step, lookAt)
        end
        return
    end

    if solveTrialHazards(t, curPos, now) then
        return
    end

    if t.duel then
        stepTrialDuel(t, curPos, now)
        return
    end

    if t.engine == "Survive" then
        if t.trialId == "WoodenMen" and now - (t.m1At or 0) >= 0.25 then
            for _, dm in pairs(t.dummies) do
                if not dm.broken and dm.openUntil and now < dm.openUntil and typeof(dm.pos) == "Vector3" then
                    local anchor = typeof(t.arena) == "Vector3" and t.arena or curPos
                    local towardCenter = Vector3.new(anchor.X - dm.pos.X, 0, anchor.Z - dm.pos.Z)
                    local dir = towardCenter.Magnitude > 0.1 and towardCenter.Unit or Vector3.new(0, 0, 1)
                    local stand = Vector3.new(dm.pos.X + dir.X * 3.5, curPos.Y, dm.pos.Z + dir.Z * 3.5)
                    trialPivot(stand, dm.pos)
                    t.m1At = now
                    sendM1()
                    return
                end
            end
        end
    elseif t.engine == "Traverse" then
        local platforms = t.layout and t.layout.platforms
        if type(platforms) ~= "table" or #platforms == 0 then
            return
        end
        if now - (t.stepAt or 0) < 0.28 then
            return
        end
        if t.trialId == "SoulBirth" and type(t.layout.motes) == "table" then
            for moteIdx, platIdx in ipairs(t.layout.motes) do
                if not t.moteCollected[moteIdx] then
                    local plat = platforms[platIdx]
                    if type(plat) == "table" and typeof(plat.p) == "Vector3" then
                        t.stepAt = now
                        trialPivot(plat.p + Vector3.new(0, 3.5, 0))
                        return
                    end
                end
            end
            local goalPlat = platforms[#platforms]
            if type(goalPlat) == "table" and typeof(goalPlat.p) == "Vector3" then
                t.stepAt = now
                trialPivot(goalPlat.p + Vector3.new(0, 3.5, 0))
            end
            return
        end
        local idx = math.clamp(t.platformIdx or 1, 1, #platforms)
        while idx < #platforms and ((type(platforms[idx]) == "table" and platforms[idx].rotten) or t.sunkPlatforms[idx]) do
            idx = idx + 1
        end
        local plat = platforms[idx]
        if type(plat) == "table" and typeof(plat.p) == "Vector3" then
            t.stepAt = now
            trialPivot(plat.p + Vector3.new(0, 3.5, 0))
            if idx < #platforms then
                t.platformIdx = idx + 1
            end
        end
    elseif t.engine == "Insight" then
        if t.askPhase and type(t.layout.circles) == "table" then
            for _, c in ipairs(t.layout.circles) do
                if type(c) == "table" and c.phase == t.askPhase and typeof(c.pos) == "Vector3" then
                    local goal = Vector3.new(c.pos.X, curPos.Y, c.pos.Z)
                    if (curPos - goal).Magnitude > 1.8 then
                        trialPivot(goal)
                    end
                    return
                end
            end
        end
    elseif t.engine == "Mountain" then
        if not t.summitReached and type(t.waypoints) == "table" and #t.waypoints > 0 and now - (t.stepAt or 0) >= 0.35 then
            local idx = math.clamp(t.waypointIdx or 1, 1, #t.waypoints)
            local wp = t.waypoints[idx]
            if typeof(wp) == "Vector3" then
                t.stepAt = now
                trialPivot(wp)
                if idx < #t.waypoints then
                    t.waypointIdx = idx + 1
                end
            end
        end
    end
end

local function clearActiveTrial(expectedId)
    local t = S.activeTrial
    if not t then
        return
    end
    if expectedId ~= nil and t.id ~= expectedId then
        return
    end
    setTrialBlock(t, false)
    S.activeTrial = nil
end

conn(LP.CharacterAdded:Connect(function()
    clearActiveTrial()
end))

local activeTrialRem = remote("ActiveTrial")
if activeTrialRem and activeTrialRem:IsA("RemoteEvent") then
    conn(activeTrialRem.OnClientEvent:Connect(function(action, id, data)
        data = type(data) == "table" and data or {}
        if action == "Begin" then
            clearActiveTrial()
            local trialId = tostring(data.trialId or "")
            local engine = activeTrialEngines[trialId]
            if not engine then
                local ok, mod = pcall(function()
                    return require(ReplicatedStorage.Modules.BreakthroughTrials)
                end)
                local def = ok and type(mod) == "table" and type(mod.get) == "function" and mod.get(trialId) or nil
                engine = def and def.engine or "Survive"
            end
            local layout = type(data.layout) == "table" and data.layout or {}
            local dummies = {}
            if type(layout.dummies) == "table" then
                for k, pos in pairs(layout.dummies) do
                    if typeof(pos) == "Vector3" then
                        dummies[k] = { pos = pos, openUntil = 0, broken = false }
                    end
                end
            end
            local waypoints = nil
            if engine == "Mountain" and type(layout.route) == "table" and typeof(data.arena) == "Vector3" then
                waypoints = {}
                local base = Vector3.new(data.arena.X, tonumber(layout.floorY) or data.arena.Y, data.arena.Z)
                for _, ledge in ipairs(layout.route.ledges or {}) do
                    if type(ledge) == "table" and typeof(ledge.at) == "Vector3" then
                        waypoints[#waypoints + 1] = base + ledge.at + Vector3.new(0, 3.5, 0)
                    end
                end
                if type(layout.route.peak) == "table" and typeof(layout.route.peak.at) == "Vector3" then
                    waypoints[#waypoints + 1] = base + layout.route.peak.at + Vector3.new(0, 3.5, 0)
                end
            end
            local t = {
                id = id,
                trialId = trialId,
                engine = engine,
                layout = layout,
                arena = data.arena,
                origin = myPos(),
                active = false,
                hazards = {},
                dummies = dummies,
                ringIdx = 1,
                moteCollected = {},
                platformIdx = 1,
                sunkPlatforms = {},
                askPhase = nil,
                duel = nil,
                shatterMotes = nil,
                waypoints = waypoints,
                waypointIdx = 1,
                summitReached = false,
                blocking = false,
                blockUntil = 0,
            }
            S.activeTrial = t
            if S.cfg.autoBreakTrial then
                toast("ActiveTrial: " .. trialId .. " (" .. engine .. ")")
            end
            task.spawn(function()
                while alive() and S.activeTrial == t do
                    if S.cfg.autoBreakTrial and t.active then
                        pcall(stepActiveTrial, t)
                    elseif t.blocking then
                        setTrialBlock(t, false)
                    end
                    task.wait(0.05)
                end
                if t.blocking then
                    setTrialBlock(t, false)
                end
            end)
            return
        end

        local t = S.activeTrial
        if not t or t.id ~= id then
            return
        end

        if action == "Go" then
            t.active = true
        elseif action == "Ending" or action == "Result" then
            clearActiveTrial(id)
        elseif action == "Hazard" and data.id ~= nil then
            t.hazards[data.id] = data
        elseif action == "Resolve" and data.hid ~= nil then
            t.hazards[data.hid] = nil
        elseif action == "Dummy" and data.index ~= nil then
            local dm = t.dummies[data.index]
            if dm then
                if data.openUntil then
                    dm.openUntil = data.openUntil
                end
                if data.broken then
                    dm.broken = true
                end
            end
        elseif action == "Ring" then
            t.ringIdx = (tonumber(data.index) or t.ringIdx) + 1
        elseif action == "Mote" and data.index ~= nil then
            t.moteCollected[data.index] = true
        elseif action == "Sink" or action == "Crumble" then
            if data.index ~= nil then
                t.sunkPlatforms[data.index] = true
            end
        elseif action == "Restore" and data.index ~= nil then
            t.sunkPlatforms[data.index] = nil
        elseif action == "Reached" then
            local f = tonumber(data.furthest) or tonumber(data.index)
            if f then
                t.platformIdx = math.max(t.platformIdx, f + 1)
            end
        elseif action == "Ask" then
            t.askPhase = inkWashAnswer(data.from, data.rel)
        elseif action == "Answer" then
            t.askPhase = nil
        elseif action == "Duel" then
            local d = t.duel or {}
            d.pos = typeof(data.position) == "Vector3" and data.position or d.pos
            d.facing = typeof(data.facing) == "Vector3" and data.facing or d.facing
            d.blocking = data.blocking == true
            t.duel = d
        elseif action == "DuelAction" then
            local d = t.duel or {}
            if tonumber(data.parryCueAt) then
                d.parryAt = tonumber(data.parryCueAt)
            elseif tonumber(data.at) then
                d.parryAt = tonumber(data.at) + 0.35
            end
            t.duel = d
        elseif action == "Checkpoint" then
            local idx = tonumber(data.index)
            if idx and idx >= t.waypointIdx then
                t.waypointIdx = idx + 1
            end
        elseif action == "Summit" then
            t.summitReached = true
        elseif action == "Shatter" and type(data.motes) == "table" then
            local motes = {}
            for k, pos in ipairs(data.motes) do
                motes[k] = { pos = pos, taken = false }
            end
            t.shatterMotes = motes
        elseif action == "Gathered" and t.shatterMotes and data.index ~= nil then
            if t.shatterMotes[data.index] then
                t.shatterMotes[data.index].taken = true
            end
        elseif action == "Reform" then
            t.shatterMotes = nil
        end
    end))
end

local tribRem = remote("ShowTribulationDialogue")
if tribRem and tribRem:IsA("RemoteEvent") then
    conn(tribRem.OnClientEvent:Connect(function(data)
        if not S.cfg.autoTribulation or type(data) ~= "table" then
            return
        end
        task.defer(function()
            if not alive() or not S.cfg.autoTribulation then
                return
            end
            if type(data.groundConfirmation) == "table" then
                fire("AttemptTribulationAtGround", data.groundConfirmation.interaction, data.groundConfirmation.token)
            elseif data.tribulationId ~= nil then
                fire("BeginSeekingTribulation", data.tribulationId)
            elseif data.heartDemon then
                fire("FaceHeartDemon", data.tribulationId)
            end
        end)
    end))
end

local mobFxRem = remote("MobActionFX")
if mobFxRem and mobFxRem:IsA("RemoteEvent") then
    conn(mobFxRem.OnClientEvent:Connect(function(mobModel, actionName)
        if not S.cfg.autoBlock or not S.ownedSkills.Block or S.retreating or isBlocked(true) then
            return
        end
        if typeof(mobModel) ~= "Instance" or idleMobActions[tostring(actionName)] then
            return
        end
        local p = partOf(mobModel)
        if not p or (p.Position - myPos()).Magnitude > 18 then
            return
        end
        local now = os.clock()
        if now < S.blockUntil then
            return
        end
        S.blockUntil = now + 0.48
        task.spawn(function()
            fire("RequestSkill", "Block", "Start")
            task.wait(0.42)
            if alive() then
                fire("RequestSkill", "Block", "Stop")
            end
        end)
    end))
end

local gmOpenRem = remote("OpenGhostMarket")
if gmOpenRem and gmOpenRem:IsA("RemoteEvent") then
    conn(gmOpenRem.OnClientEvent:Connect(function()
        S.marketOpen = true
        S.state.marketStatus = "OPEN"
        if S.cfg.watchGhostMarket then
            toast("Ghost Market opened!")
        end
    end))
end

local miningFolder = ReplicatedStorage:FindFirstChild("Mining")
local miningEvent = miningFolder and miningFolder:FindFirstChild("MiningEvent")
local miningRequest = miningFolder and miningFolder:FindFirstChild("MiningRequest")
if miningEvent and miningEvent:IsA("RemoteEvent") and miningRequest and miningRequest:IsA("RemoteFunction") then
    conn(miningEvent.OnClientEvent:Connect(function(ev)
        if not S.cfg.autoPerfectMine or type(ev) ~= "table" or ev.kind ~= "Start" or not ev.session then
            return
        end
        local session = ev.session
        local closeT = tonumber(ev.close) or 0.6
        local leadT = tonumber(ev.lead) or 0.4
        task.spawn(function()
            local idx = 1
            task.wait(leadT + closeT)
            while alive() and S.cfg.autoPerfectMine and idx <= 20 do
                local ok, struck, info = pcall(miningRequest.InvokeServer, miningRequest, "Strike", session, idx, closeT)
                if not ok or struck ~= true then
                    break
                end
                if type(info) == "table" and info.done then
                    break
                end
                idx = (type(info) == "table" and tonumber(info.index)) or (idx + 1)
                task.wait(0.65 + closeT)
            end
        end)
    end))
end

local clashesFolder = ReplicatedStorage:FindFirstChild("PressureClashes")
if clashesFolder then
    local function handleClash(clash)
        local side = clash:GetAttribute("AUser") == LP.UserId and "A" or (clash:GetAttribute("BUser") == LP.UserId and "B" or nil)
        if not side then
            return
        end
        task.spawn(function()
            local lastSeq, sent = "", 0
            while alive() and clash.Parent and (clash:GetAttribute("Result") or "") == "" do
                if S.cfg.autoPressureClash then
                    local seq = tostring(clash:GetAttribute(side .. "Seq") or "")
                    if seq ~= lastSeq then
                        lastSeq, sent = seq, 0
                    end
                    local srvNow = workspace:GetServerTimeNow()
                    if seq ~= "" and srvNow >= (clash:GetAttribute("Live") or 0) and srvNow >= (clash:GetAttribute(side .. "Lock") or 0) then
                        local idx = math.max(sent, tonumber(clash:GetAttribute(side .. "Index")) or 0) + 1
                        if idx <= #seq then
                            sent = idx
                            fire("PressureClashInput", "Key", seq:sub(idx, idx))
                        end
                    end
                end
                task.wait(0.06)
            end
        end)
    end
    for _, c in ipairs(clashesFolder:GetChildren()) do
        task.spawn(handleClash, c)
    end
    conn(clashesFolder.ChildAdded:Connect(handleClash))
end

conn(RunService.Stepped:Connect(function()
    if not S.cfg.noclipOn or not LP.Character then
        return
    end
    for _, p in ipairs(LP.Character:GetDescendants()) do
        if p:IsA("BasePart") and p.CanCollide then
            if S.noclipParts[p] == nil then
                S.noclipParts[p] = true
            end
            p.CanCollide = false
        end
    end
end))

local function stepHudAndLabels()
    local qi = stat("Qi")
    local qmax = stat("MaxQiEnergy")
    local phys = stat("Physique")
    local stones = stat("SpiritStones")
    local jade = stat("Jade")
    local hp = myHumanoid()
    local qiRealm = tostring(attr("QiRealmName", "?"))
    local physRealm = tostring(attr("PhysiqueRealmName", "?"))
    local zone = tostring(attr("CurrentZoneName", attr("NearestZoneName", "?")))
    local station = tostring(attr("CurrentTrainingStation", "-"))
    local hpStr = string.format("%s/%s", hp and fmtNum(hp.Health) or "-", hp and fmtNum(hp.MaxHealth) or "-")

    local hud = S.hud
    if hud then
        if S.lastHudVis ~= S.cfg.hudOn then
            S.lastHudVis = S.cfg.hudOn
            hud:set_visible(S.cfg.hudOn)
        end
        if S.cfg.hudOn then
            local info = S.breakthrough
            local qiInfo = type(info) == "table" and info.Qi or nil
            local phInfo = type(info) == "table" and info.Physique or nil
            local qiReady = type(qiInfo) == "table" and qiInfo.canBreakthrough == true
            local phReady = type(phInfo) == "table" and phInfo.canBreakthrough == true
            local stateText = S.retreating and "Retreat"
                or (qiReady or phReady) and "Break!"
                or (S.cfg.autoFarm or S.cfg.autoBossFarm) and "Farming"
                or S.cfg.autoTrain and "Training"
                or "Idle"
            local stateKind = S.retreating and "error"
                or (qiReady or phReady) and "warning"
                or (S.cfg.autoFarm or S.cfg.autoBossFarm or S.cfg.autoTrain) and "success"
                or nil
            hud:status(hud.state, stateText, stateKind)
            hud.qiRealm.Text = qiRealm
            hud.qiProg.Text = type(qiInfo) == "table"
                and string.format("%s/%s (%s)", fmtNum(qi), fmtNum(qiInfo.cost), pct(qiInfo.percent))
                or fmtNum(qi)
            hud.qiBar(type(qiInfo) == "table" and math.clamp(tonumber(qiInfo.percent) or 0, 0, 1) or 0)
            hud.Stones.Text = fmtNum(stones)
            hud.Jade.Text = fmtNum(jade)
            hud.HP.Text = hp and fmtNum(hp.Health) or "-"
            hud.phyRealm.Text = physRealm
            hud.phyProg.Text = type(phInfo) == "table"
                and string.format("%s/%s (%s)", fmtNum(phys), fmtNum(phInfo.cost), pct(phInfo.percent))
                or fmtNum(phys)
            hud.phyBar(type(phInfo) == "table" and math.clamp(tonumber(phInfo.percent) or 0, 0, 1) or 0)
            hud.station.Text = station ~= "-" and station or (S.cfg.autoTrain and S.state.trainStatus or "-")
            hud.zone.Text = zone
        end
    end

    if S.lblLiveStats then
        S.lblLiveStats:set_text(string.format("Qi %s/%s · Physique %s · Stones %s · Jade %s · HP %s · Zone %s", fmtNum(qi), fmtNum(qmax), fmtNum(phys), fmtNum(stones), fmtNum(jade), hpStr, zone))
    end
    if not S.sessionInit then
        S.sessionInit = true
        S.sessionAt = os.clock()
        S.sessionLastQi, S.sessionLastPhys, S.sessionLastStones = qi, phys, stones
    else
        if qi > S.sessionLastQi then S.sessionQi += (qi - S.sessionLastQi) end
        if phys > S.sessionLastPhys then S.sessionPhys += (phys - S.sessionLastPhys) end
        if stones > S.sessionLastStones then S.sessionStones += (stones - S.sessionLastStones) end
        S.sessionLastQi, S.sessionLastPhys, S.sessionLastStones = qi, phys, stones
    end
    if S.lblAfkSession then
        S.lblAfkSession:set_text(string.format("%s · +%s Qi · +%s Phys · +%s Stones", fmtTime(os.clock() - S.sessionAt), fmtNum(S.sessionQi), fmtNum(S.sessionPhys), fmtNum(S.sessionStones)))
    end
    if S.lblLiveTrain then
        S.lblLiveTrain:set_text(string.format("%s · station=%s · state=%s", S.state.trainStatus, station, tostring(LP:GetAttribute("TrainingStationState") or "-")))
    end
    if S.lblBreakQi and type(S.breakthrough) == "table" then
        S.lblBreakQi:set_text(realmLine("Qi", S.breakthrough.Qi))
        S.lblBreakPhy:set_text(realmLine("Physique", S.breakthrough.Physique))
    end
    if S.lblQuests then
        S.lblQuests:set_text(questSummary(S.questState))
    end
    if S.lblRewards and type(S.rewardsState) == "table" then
        local st = S.rewardsState
        local claimed = {}
        for k, v in pairs((st.playtime or {}).claimed or {}) do
            if v then
                claimed[#claimed + 1] = tostring(k)
            end
        end
        S.lblRewards:set_text(string.format(
            "Daily: %s (day %s) | Playtime: %s claimed | reset in %s",
            st.daily and st.daily.claimedToday and "claimed" or "ready",
            tostring(st.day or "?"),
            #claimed > 0 and table.concat(claimed, ",") or "none",
            fmtTime(st.secondsToReset or 0)
        ))
    end
    if S.lblCombat then
        S.lblCombat:set_text(S.state.combatStatus)
    end
    if S.lblRollStatus then
        S.lblRollStatus:set_text(S.state.rollStatus)
    end
    if S.lblMarketStatus then
        S.lblMarketStatus:set_text(S.state.marketStatus)
    end
end

local function stepSlowPolls()
    local now = os.clock()
    if now - S.breakInfoAt >= 3 then
        local info = refreshBreakthrough()
        if type(info) == "table" then
            local ready = (type(info.Qi) == "table" and info.Qi.canBreakthrough == true) or (type(info.Physique) == "table" and info.Physique.canBreakthrough == true)
            if ready and not S.lastReady then
                toast("Breakthrough ready!")
            end
            S.lastReady = ready
        end
    end
    if now - S.questAt >= 6 then
        refreshQuests()
    end
    if now - S.rewardAt >= 8 then
        refreshRewards()
    end
    if S.cfg.autoBossFarm and now - S.bossAt >= 8 then
        refreshBosses()
    end
end

task.spawn(refreshSkillList)

task.spawn(function()
    while alive() do
        pcall(stepAutoTrain)
        pcall(stepAutoWorldFast)
        pcall(stepCombat)
        if S.cfg.autoSprint and os.clock() - S.sprintAt >= 0.6 then
            S.sprintAt = os.clock()
            fire("SetSprinting", true)
        end
        task.wait(0.12)
    end
end)

task.spawn(function()
    while alive() do
        pcall(stepSlowPolls)
        pcall(stepAutoBreakthrough)
        pcall(stepAutoClaims)
        pcall(stepSlowWorld)
        pcall(stepAutoPopups)
        pcall(stepEsp)
        pcall(stepHudAndLabels)
        if S.cfg.fullbright or S.cfg.noFog then
            pcall(applyLighting)
        end
        if S.cfg.fovOn then
            pcall(applyFov)
        end
        if S.cfg.speedOn then
            pcall(applySpeed)
        end
        if S.cfg.afkLowVfx then
            pcall(applyLowVfx)
        end
        if S.cfg.antiAfk and os.clock() - S.afkPulseAt >= 45 then
            S.afkPulseAt = os.clock()
            pcall(applyAntiAfk)
            pcall(pulseVirtualUser)
        end
        task.wait(0.25)
    end
end)

S.unload = function()
    if S.dead then
        return
    end
    S.dead = true
    S.hud = nil
    pcall(clearActiveTrial)
    pcall(espClear)
    pcall(leaveStation)
    pcall(restoreNoclip)
    if S.cfg.autoSprint then
        pcall(fire, "SetSprinting", false)
    end
    S.cfg.fullbright, S.cfg.noFog, S.cfg.fovOn, S.cfg.speedOn, S.cfg.antiAfk, S.cfg.afkLowVfx = false, false, false, false, false, false
    pcall(applyLighting)
    pcall(applyFov)
    pcall(applySpeed)
    pcall(applyAntiAfk)
    pcall(applyLowVfx)
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    if ui and ui.unload then
        pcall(function()
            ui:unload()
        end)
    end
end

S.api = {
    refreshBreakthrough = refreshBreakthrough,
    refreshQuests = refreshQuests,
    refreshRewards = refreshRewards,
    listStations = listStations,
    unload = S.unload,
}

say("hub ready v1.5 (generation " .. tostring(myGen) .. ")")

return {
    version = S.version,
    unload = S.unload,
}
