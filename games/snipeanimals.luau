-- NSMW | Snipe For Animals
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")

local lp = Players.LocalPlayer
if not lp then
    local deadline = os.clock() + 30
    while not lp and os.clock() < deadline do
        task.wait(0.2)
        lp = Players.LocalPlayer
    end
end
if not lp then
    return "nsmw/snipeanimals: no LocalPlayer"
end

local env = getgenv()
if env.NSMW_SNIPE and type(env.NSMW_SNIPE.unload) == "function" then
    pcall(env.NSMW_SNIPE.unload)
end

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
local Shared = ReplicatedStorage:WaitForChild("Shared", 15)

local function remote(name)
    return Remotes and Remotes:FindFirstChild(name)
end
local function safeReq(parent, name)
    local m = parent and parent:FindFirstChild(name)
    if not m then
        return nil
    end
    local ok, mod = pcall(require, m)
    return ok and mod or nil
end

local gunShop = safeReq(Shared, "GunShop")
local farmMod = safeReq(Shared, "Farm")
local afkMod = safeReq(Shared, "AfkStation")
local scopeReach = safeReq(Shared, "ScopeReach")
local eggsMod = safeReq(Shared, "Eggs")
local herdMod = safeReq(Shared, "Herd")
local formatMod = safeReq(Shared, "Format")
local passMod = safeReq(Shared, "ChristmasPass")
local indexMod = safeReq(Shared, "AnimalIndex")
local sleighFlow =
    safeReq(Shared and Shared:FindFirstChild("Events") and Shared.Events:FindFirstChild("SleighRun"), "Flow")

local kStealth = {
    globalCap = 10,
    globalRefill = 0.9,
    shotCap = 8,
    shotRefill = 1.1,
    utilCap = 4,
    utilRefill = 0.35,
    claimCap = 4,
    claimRefill = 0.22,
    minGap = 0.14,
    jitterMin = 0.02,
    jitterMax = 0.12,
    breakEveryMin = 240,
    breakEveryMax = 480,
    breakMin = 8,
    breakMax = 18,
    idleReset = 180,
    backoffCap = 12,
    tpCooldown = 4.0,
    tpMax = 7.0,
    -- R6 default is 16; 26 stays well short of most server speed check ceilings.
    maxWalkSpeed = 26,
}

local state = {
    version = "snipeanimals-2.3",
    gen = ((env.NSMW_SNIPE and env.NSMW_SNIPE.gen) or 0) + 1,
    dead = false,
    conns = {},
    uiChk = {},
    shotSeq = 0,
    shotsFired = 0,
    kills = 0,
    refused = 0,
    refuseStreak = 0,
    lastRefuse = "-",
    flyersHit = 0,
    boostClicks = 0,
    boostSeq = 0,
    passClaimed = 0,
    trailsClaimed = 0,
    rareSniped = 0,
    eggsHatched = 0,
    gunGameSeq = 0,
    clickedTaps = setmetatable({}, { __mode = "k" }),
    nextShotAt = 0,
    nextTapAt = 0,
    shotLock = {},
    cfg = {
        stealthMode = true,
        fullAutoFarm = false,
        cycleMode = true,
        autoAfkBoost = false,
        rareInterrupt = false,
        rareMinRank = 8,
        snipeSecs = 25,
        trainSecs = 25,
        autoSnipe = false,
        autoMaxScope = false,
        autoGoLine = false,
        snipeInterval = 0.42,
        snipeMode = "Best",
        minStage = 1,
        luckySnipe = false,
        autoFlyers = false,
        rareSpawnAlert = true,
        autoEquipBest = false,
        autoSellAll = false,
        sellEvery = 15,
        autoHatchEggs = false,
        autoBuyGun = false,
        autoUpgFarm = false,
        autoUpgAfk = false,
        autoFrost = false,
        autoChristmasPass = false,
        autoClaimTrails = false,
        autoFreeClaims = false,
        autoSleighRun = false,
        autoGunGame = false,
        espAnimals = false,
        espInRangeOnly = true,
        espRareOnly = false,
        skipCutscene = false,
        hideOtherPets = false,
        hideMyPets = false,
        noFog = false,
        fullbright = false,
        fovOn = false,
        fovVal = 85,
        speedOn = false,
        speedVal = 24,
        antiAfk = false,
    },
    espGui = nil,
    espEntries = {},
    shotCutsceneMod = nil,
    eggHatchMod = nil,
    scopeMod = nil,
    invMod = nil,
    boostIntroOrig = nil,
    origHooks = {},
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    fovOrig = nil,
    speedOrig = nil,
    petVisOrig = nil,
    lastSellAt = 0,
    lastEquipAt = 0,
    lastUpgAt = 0,
    lastFrostAt = 0,
    lastPassAt = 0,
    lastEventAt = 0,
    lastSleighAt = 0,
    lastRareInterruptAt = 0,
    rareReadyAt = 0,
    lastScopeSyncAt = 0,
    lastHatchAt = 0,
    lastFreeClaimAt = 0,
    lastGunGameScanAt = 0,
    gunGameMobs = {},
    lastFlyerAt = 0,
    eventClaimedDone = false,
    cyclePhase = "Snipe",
    cycleSwitchAt = 0,
    lastTargetName = "-",
    inRangeCount = 0,
    totalHerdCount = 0,
    stealth = {
        tokensGlobal = kStealth.globalCap,
        tokensShot = kStealth.shotCap,
        tokensUtil = kStealth.utilCap,
        tokensClaim = kStealth.claimCap,
        refillAt = os.clock(),
        nextBreakAt = os.clock() + math.random(kStealth.breakEveryMin, kStealth.breakEveryMax),
        breakUntil = 0,
        backoffUntil = 0,
        busy = false,
        lastAttemptAt = 0,
        lastTeleportAt = 0,
        breaks = 0,
        blocked = 0,
    },
    lastSpeedSetAt = 0,
}
env.NSMW_SNIPE = state
local myGen = state.gen
local syncUiFromCfg

local function say(msg, kind)
    local out = "[nsmw/snipeanimals] " .. tostring(msg)
    if kind == "warn" then
        warn(out)
    else
        print(out)
    end
end
local function alive()
    return not state.dead and state.gen == myGen
end
local function conn(c)
    state.conns[#state.conns + 1] = c
    return c
end

-- Stealth budget: client-side pacing only. Server-side gameplay checks still apply.
local function stealthEnabled()
    return state.cfg.stealthMode == true
end

local function stealthBackoff(base)
    if not stealthEnabled() then
        return
    end
    local s = state.stealth
    local streak = math.max(1, state.refuseStreak or 0)
    local wait = math.min(kStealth.backoffCap, base * (2 ^ math.min(streak - 1, 4)))
    wait += math.random() * 0.35
    s.backoffUntil = math.max(s.backoffUntil, os.clock() + wait)
end

local function stealthStep(now)
    local s = state.stealth
    local dt = now - s.refillAt
    if dt > 0 then
        s.refillAt = now
        s.tokensGlobal = math.min(kStealth.globalCap, s.tokensGlobal + dt * kStealth.globalRefill)
        s.tokensShot = math.min(kStealth.shotCap, s.tokensShot + dt * kStealth.shotRefill)
        s.tokensUtil = math.min(kStealth.utilCap, s.tokensUtil + dt * kStealth.utilRefill)
        s.tokensClaim = math.min(kStealth.claimCap, s.tokensClaim + dt * kStealth.claimRefill)
    end
    if s.lastAttemptAt > 0 and (now - s.lastAttemptAt) >= kStealth.idleReset then
        -- Idle session resets the rest schedule instead of banking an instant break.
        s.nextBreakAt = now + math.random(kStealth.breakEveryMin, kStealth.breakEveryMax)
    end
    if now >= s.nextBreakAt then
        s.breakUntil = now + math.random(kStealth.breakMin * 1000, kStealth.breakMax * 1000) / 1000
        s.nextBreakAt = s.breakUntil + math.random(kStealth.breakEveryMin * 1000, kStealth.breakEveryMax * 1000) / 1000
        s.breaks += 1
        say(string.format("stealth rest %.0fs", s.breakUntil - now))
    end
end

local function stealthGate(kind, count)
    if not stealthEnabled() then
        return true
    end
    if not alive() then
        return false, "unloaded"
    end
    local s = state.stealth
    local waitStarted = os.clock()
    while s.busy do
        task.wait(0.02)
        if not alive() then
            return false, "unloaded"
        end
        if (os.clock() - waitStarted) > 3 then
            s.blocked += 1
            return false, "stealth busy"
        end
    end
    s.busy = true
    local function release(ok, why)
        s.busy = false
        return ok, why
    end

    local now = os.clock()
    stealthStep(now)
    if now < s.breakUntil then
        s.blocked += 1
        return release(false, string.format("stealth rest %.1fs", s.breakUntil - now))
    end
    if now < s.backoffUntil then
        s.blocked += 1
        return release(false, string.format("refusal backoff %.1fs", s.backoffUntil - now))
    end

    local tokKey = "tokensUtil"
    if kind == "shot" then
        tokKey = "tokensShot"
    elseif kind == "claim" then
        tokKey = "tokensClaim"
    end

    local cost = math.max(1, math.floor(tonumber(count) or 1))
    if s.tokensGlobal < cost or s[tokKey] < cost then
        s.blocked += 1
        return release(false, "stealth budget")
    end

    local gap = 0
    if s.lastAttemptAt > 0 then
        gap = kStealth.minGap - (now - s.lastAttemptAt)
    end
    s.tokensGlobal -= cost
    s[tokKey] -= cost
    s.lastAttemptAt = now
    if gap > 0 then
        task.wait(gap)
        if not alive() then
            return release(false, "unloaded")
        end
    end
    local jitter = kStealth.jitterMin + math.random() * (kStealth.jitterMax - kStealth.jitterMin)
    if jitter > 0 then
        task.wait(jitter)
        if not alive() then
            return release(false, "unloaded")
        end
    end
    -- Keep refill buckets honest after the waits.
    local after = os.clock()
    if after > s.refillAt then
        local dt = after - s.refillAt
        s.refillAt = after
        s.tokensGlobal = math.min(kStealth.globalCap, s.tokensGlobal + dt * kStealth.globalRefill)
        s.tokensShot = math.min(kStealth.shotCap, s.tokensShot + dt * kStealth.shotRefill)
        s.tokensUtil = math.min(kStealth.utilCap, s.tokensUtil + dt * kStealth.utilRefill)
        s.tokensClaim = math.min(kStealth.claimCap, s.tokensClaim + dt * kStealth.claimRefill)
    end
    return release(true)
end

local function fireGuarded(rem, kind, ...)
    if not rem then
        return false, "remote missing"
    end
    local ok, why = stealthGate(kind, 1)
    if not ok then
        return false, why
    end
    local args = table.pack(...)
    local okp, err = pcall(function()
        rem:FireServer(table.unpack(args, 1, args.n))
    end)
    if okp then
        return true
    end
    return false, err
end

local function invokeGuarded(rem, kind, ...)
    if not rem then
        return false, "remote missing"
    end
    local ok, why = stealthGate(kind, 1)
    if not ok then
        return false, why
    end
    local args = table.pack(...)
    local okp, res = pcall(function()
        return rem:InvokeServer(table.unpack(args, 1, args.n))
    end)
    if okp then
        return true, res
    end
    return false, res
end

local function fmtNum(n)
    n = tonumber(n) or 0
    if formatMod and type(formatMod.short) == "function" then
        local ok, s = pcall(formatMod.short, n)
        if ok and type(s) == "string" then
            return s
        end
    end
    if n >= 1e9 then
        return string.format("%.2fB", n / 1e9)
    end
    if n >= 1e6 then
        return string.format("%.2fM", n / 1e6)
    end
    if n >= 1e3 then
        return string.format("%.1fK", n / 1e3)
    end
    return tostring(math.floor(n))
end

local function myRoot()
    local c = lp.Character
    return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil
end
local function partOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst
    end
    return (inst:IsA("Model") and inst.PrimaryPart) or inst:FindFirstChildWhichIsA("BasePart", true)
end

-- Hook HerdKill & HerdRefused for real telemetry and zero-spam KillLock sync.
do
    local hk = remote("HerdKill")
    if hk and hk:IsA("RemoteEvent") then
        conn(hk.OnClientEvent:Connect(function(hid, shooterId, _, scale, mut, mystery, _, _, _, seen)
            if not alive() or shooterId ~= lp.UserId then
                return
            end
            state.kills += 1
            state.refuseStreak = 0
            if hid ~= nil then
                state.shotLock[hid] = nil
            end
            local kl = (herdMod and tonumber(herdMod.KillLock)) or 4.0
            if herdMod and type(herdMod.killLockFor) == "function" then
                local okK, v = pcall(
                    herdMod.killLockFor,
                    false,
                    0,
                    mystery == true,
                    tonumber(scale) or 1,
                    type(mut) == "string" and mut or nil,
                    seen == true
                )
                if okK and type(v) == "number" and v > kl then
                    kl = v
                end
            end
            state.nextShotAt = math.max(state.nextShotAt, os.clock() + kl + 0.15)
        end))
    end
    local hr = remote("HerdRefused")
    if hr and hr:IsA("RemoteEvent") then
        conn(hr.OnClientEvent:Connect(function(hid, reason)
            if not alive() then
                return
            end
            local r = tostring(reason or "refused")
            state.refused += 1
            state.refuseStreak += 1
            state.lastRefuse = r
            if r == "Wait" then
                if hid ~= nil then
                    state.shotLock[hid] = nil
                end
                stealthBackoff(1.0)
                state.nextShotAt = math.max(state.nextShotAt, os.clock() + 2.4)
            elseif r == "Line" and state.cfg.autoGoLine then
                if hid ~= nil then
                    state.shotLock[hid] = nil
                end
                stealthBackoff(0.5)
                state.nextShotAt = math.max(state.nextShotAt, os.clock() + 1.0)
            else
                -- Unknown refusal or line refusal while autoGoLine disabled: stop automation.
                state.cfg.autoSnipe = false
                state.cfg.fullAutoFarm = false
                if syncUiFromCfg then
                    pcall(syncUiFromCfg)
                end
                stealthBackoff(1.25)
                state.nextShotAt = math.max(state.nextShotAt, os.clock() + 3.0)
            end
            if state.refuseStreak >= 3 then
                state.cfg.autoSnipe = false
                state.cfg.fullAutoFarm = false
                if syncUiFromCfg then
                    pcall(syncUiFromCfg)
                end
                stealthBackoff(3.0)
                state.nextShotAt = math.max(state.nextShotAt, os.clock() + 6.0)
            end
        end))
    end
end

local function animalMeta(name)
    local stage, tier, rank = 1, "Common", 1
    if eggsMod then
        if type(eggsMod.stageOf) == "function" then
            local ok, v = pcall(eggsMod.stageOf, name)
            if ok and type(v) == "number" then
                stage = v
            end
        end
        if type(eggsMod.tierOf) == "function" then
            local ok, v = pcall(eggsMod.tierOf, name)
            if ok and v ~= nil then
                tier = tostring(v)
            end
        end
        if type(eggsMod.TierRank) == "table" and eggsMod.TierRank[tier] then
            rank = tonumber(eggsMod.TierRank[tier]) or 1
        end
    end
    return stage, tier, rank
end

local function syncMaxScope()
    local use = tonumber(lp:GetAttribute("ScopeUse")) or 1
    local interval = 0.4
    if stealthEnabled() then
        interval = 0.55 + math.random() * 0.65
    end
    if use < 0.999 and (os.clock() - state.lastScopeSyncAt) >= interval then
        local rem = remote("ScopeUse")
        if rem then
            local ok = fireGuarded(rem, "util", 1)
            if ok then
                state.lastScopeSyncAt = os.clock()
                return true
            end
        end
    end
    return false
end

local function findMyFarmPos()
    local farms = workspace:FindFirstChild("Farms")
    if farms then
        for _, ch in ipairs(farms:GetChildren()) do
            if ch:GetAttribute("Owner") == lp.UserId then
                local area = ch:GetAttribute("Area")
                if typeof(area) == "CFrame" then
                    return area.Position
                end
                local p = partOf(ch)
                if p then
                    return p.Position
                end
            end
        end
    end
    local drop = lp:GetAttribute("PetDrop")
    return typeof(drop) == "Vector3" and drop or nil
end

local function findMyAfkPos()
    local st = workspace:FindFirstChild("AfkStations")
    if not st then
        return nil
    end
    local mine = st:FindFirstChild(tostring(lp.UserId))
    if not mine then
        for _, ch in ipairs(st:GetChildren()) do
            if ch:GetAttribute("Owner") == lp.UserId then
                mine = ch
                break
            end
        end
    end
    if not mine then
        return nil
    end
    local orig = mine:GetAttribute("Origin")
    if typeof(orig) == "CFrame" then
        return orig.Position
    end
    local p = partOf(mine)
    return p and p.Position or nil
end

local function getScopeLinePos()
    local basePos, basePart = nil, nil
    if scopeReach and type(scopeReach.lines) == "function" then
        local ok, lines = pcall(scopeReach.lines)
        if ok and type(lines) == "table" and lines[1] then
            basePart = lines[1]
            if scopeReach.lineOf then
                local okL, pos = pcall(scopeReach.lineOf, basePart)
                if okL and typeof(pos) == "Vector3" then
                    basePos = pos
                end
            end
            if not basePos then
                basePos = basePart.Position
            end
        end
    end
    if not basePos then
        basePart = partOf(workspace:FindFirstChild("ReachWall"))
        basePos = basePart and basePart.Position or Vector3.new(0, 4, 0)
    end
    local farmPos = findMyFarmPos()
    if farmPos and basePart and basePart:IsA("BasePart") and basePart.Size.X > 40 then
        local half = basePart.Size.X * 0.45
        return Vector3.new(
            math.clamp(farmPos.X, basePart.Position.X - half, basePart.Position.X + half),
            basePos.Y,
            basePos.Z
        )
    end
    return basePos
end

local function teleportToPos(pos, label)
    if typeof(pos) ~= "Vector3" then
        return false, "invalid teleport position"
    end
    local r = myRoot()
    if not r then
        return false, "no character"
    end

    local dest = pos + Vector3.new(0, 3.5, 0)
    if not stealthEnabled() then
        pcall(function()
            r.CFrame = CFrame.new(dest)
        end)
        return true, "teleported to " .. label
    end

    local s = state.stealth
    local now = os.clock()
    local since = now - s.lastTeleportAt
    if s.lastTeleportAt > 0 and since < kStealth.tpCooldown then
        s.blocked += 1
        return false, string.format("teleport cooldown %.1fs", kStealth.tpCooldown - since)
    end
    s.lastTeleportAt = now

    local startPos = r.Position
    local distance = (dest - startPos).Magnitude
    if distance <= 0.25 then
        pcall(function()
            local cur = r.CFrame
            r.CFrame = CFrame.new(dest) * (cur - cur.Position)
        end)
        return true, "already at " .. label
    end

    -- Glide at walk speed instead of a single frame delta; server sees continuous motion.
    local travelSpeed = 22
    local deadline = now + math.clamp(distance / travelSpeed + 4, 3, 45)
    local lastPos = startPos
    local lastProgressAt = now
    while alive() do
        local cr = myRoot()
        if not cr then
            return false, "no character"
        end
        local delta = dest - cr.Position
        local d = delta.Magnitude
        if d <= 1.2 then
            pcall(function()
                local cur = cr.CFrame
                cr.CFrame = CFrame.new(dest) * (cur - cur.Position)
            end)
            task.wait(0.06)
            if not alive() then
                return false, "unloaded"
            end
            local nr = myRoot()
            if not nr or (nr.Position - dest).Magnitude > kStealth.tpMax then
                return false, "travel did not stick"
            end
            return true, "walked to " .. label
        end

        local stepDist = math.min(d, travelSpeed * 0.05 * (0.85 + math.random() * 0.3))
        local nextPos = cr.Position + delta.Unit * stepDist
        local okStep = pcall(function()
            local cur = cr.CFrame
            cr.CFrame = CFrame.new(nextPos) * (cur - cur.Position)
        end)
        if not okStep then
            return false, "travel failed"
        end

        local curNow = os.clock()
        if (cr.Position - lastPos).Magnitude >= 0.5 then
            lastPos = cr.Position
            lastProgressAt = curNow
        end
        if curNow >= deadline or (curNow - lastProgressAt) >= 6 then
            return false, "travel timeout"
        end

        task.wait(0.05)
    end
    return false, "unloaded"
end

local function ensureOnShootingLine()
    if lp:GetAttribute("OnScopeLine") == true then
        return true
    end
    local ok = teleportToPos(getScopeLinePos(), "Shooting Line")
    return ok
end

local function canShootZ(z)
    if scopeReach and type(scopeReach.canShoot) == "function" then
        local ok, res = pcall(scopeReach.canShoot, lp, z)
        if ok then
            return res == true
        end
    end
    return false
end

local function getClientMod(cacheKey, name)
    if state[cacheKey] ~= nil then
        return state[cacheKey] or nil
    end
    local ps = lp:FindFirstChild("PlayerScripts")
    local cl = ps and ps:FindFirstChild("Client")
    local mod = cl and safeReq(cl, name) or nil
    state[cacheKey] = mod or false
    return mod
end

local function pickHerdTarget()
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then
        state.inRangeCount, state.totalHerdCount = 0, 0
        return nil
    end
    local now, lockDur = os.clock(), (herdMod and tonumber(herdMod.KillLock)) or 3.5
    local best, bestScore, bestPos, bestInfo = nil, -1, nil, nil
    local total, inRange = 0, 0

    for _, m in ipairs(hv:GetChildren()) do
        total += 1
        local hid, p = m:GetAttribute("HerdId"), partOf(m)
        if hid ~= nil and p and canShootZ(p.Position.Z) then
            inRange += 1
            local lockedAt = state.shotLock[hid]
            if not lockedAt or (now - lockedAt) >= lockDur then
                local stage, tier, rank = animalMeta(m.Name)
                if stage >= state.cfg.minStage then
                    local dist, stud = math.abs(p.Position.Z), tonumber(m:GetAttribute("Stud")) or 1
                    local mode = state.cfg.snipeMode
                    local score = mode == "Rarest" and (rank * 10000 + stage * 500 + dist)
                        or mode == "Farthest" and (dist * 10 + stage * 100 + rank * 50)
                        or (stage * 5000 + rank * 1200 + dist + stud * 50)
                    if score > bestScore then
                        best, bestScore, bestPos, bestInfo =
                            m, score, p.Position, { stage = stage, tier = tier, rank = rank }
                    end
                end
            end
        end
    end

    for hid, t in pairs(state.shotLock) do
        if (now - t) >= lockDur then
            state.shotLock[hid] = nil
        end
    end
    state.inRangeCount, state.totalHerdCount = inRange, total
    return best, bestPos, bestInfo
end

local function shootOneAnimal()
    local rem = remote("HerdShoot")
    if not rem then
        return false, "HerdShoot missing"
    end
    if state.cfg.autoMaxScope then
        syncMaxScope()
    end
    if state.cfg.autoGoLine and lp:GetAttribute("OnScopeLine") ~= true then
        local okTp, tpWhy = ensureOnShootingLine()
        if not okTp then
            return false, tpWhy
        end
        task.wait(0.22 + math.random() * 0.28)
        if not alive() or not state.cfg.autoSnipe then
            return false, "cancelled"
        end
    end
    if lp:GetAttribute("OnScopeLine") ~= true then
        return false, "not on scope line"
    end

    local target, pos, info = pickHerdTarget()
    if not target or not target.Parent then
        return false,
            "no target in range (" .. tostring(state.inRangeCount) .. "/" .. tostring(state.totalHerdCount) .. ")"
    end
    local hid = target:GetAttribute("HerdId")
    if hid == nil then
        return false, "no HerdId"
    end
    if not canShootZ(target:GetPivot().Position.Z) then
        return false, "target out of range"
    end
    local scopeMod = getClientMod("scopeMod", "Scope")
    if scopeMod and type(scopeMod.isActive) == "function" then
        local okScope, scopeOn = pcall(scopeMod.isActive)
        if okScope and not scopeOn then
            return false, "scope not active"
        end
    end

    local okGate = stealthGate("shot", 2)
    if not okGate then
        return false, "stealth hold: shot"
    end
    local now = os.clock()
    if not target.Parent or not canShootZ(target:GetPivot().Position.Z) then
        return false, "target moved"
    end
    local lockDur = (herdMod and tonumber(herdMod.KillLock)) or 4.0
    local lockedAt = state.shotLock[hid]
    if lockedAt and (now - lockedAt) < lockDur then
        return false, "target locked"
    end

    state.shotLock[hid] = now
    state.shotSeq += 1
    local fx = remote("ShotFx")
    if fx and pos then
        pcall(function()
            fx:FireServer(pos)
        end)
    end
    local okShot = pcall(function()
        rem:FireServer(hid, state.cfg.luckySnipe == true, tostring(state.shotSeq))
    end)
    if not okShot then
        state.shotLock[hid] = nil
        return false, "HerdShoot failed"
    end
    state.shotsFired += 1
    state.lastTargetName =
        string.format("%s [%s · S%d]", target.Name, info and info.tier or "?", info and info.stage or 1)
    return true, state.lastTargetName
end

local function shootOneFlyer()
    local rem = remote("ShotTarget")
    if not rem then
        return false
    end
    if state.cfg.autoMaxScope then
        syncMaxScope()
    end
    if stealthEnabled() then
        local now = os.clock()
        if (now - state.lastFlyerAt) < (1.15 + math.random() * 0.65) then
            return false
        end
        state.lastFlyerAt = now
    end
    for _, part in ipairs(CollectionService:GetTagged("ShotTarget")) do
        if part and part.Parent and part:IsA("BasePart") and canShootZ(part.Position.Z) then
            local pos = part.Position
            local fx = remote("ShotFx")
            local okGate = stealthGate("shot", 2)
            if not okGate then
                return false
            end
            if not part.Parent or not canShootZ(part.Position.Z) then
                return false, "flyer moved"
            end
            if fx then
                pcall(function()
                    fx:FireServer(pos)
                end)
            end
            local okShot = pcall(function()
                rem:FireServer(part, pos)
            end)
            if okShot then
                state.flyersHit += 1
                return true
            end
            return false
        end
    end
    return false
end

local function equipBestPets()
    local rem = remote("EggAction")
    if not rem then
        return false, "EggAction missing"
    end
    local ok, why = fireGuarded(rem, "util", "EquipBest")
    if not ok then
        return false, why or "equip failed"
    end
    return true, "equipped best pets"
end

local function sellAllAnimals()
    local rem = remote("EggAction")
    if not rem then
        return false, "EggAction missing"
    end
    local okEq, whyEq = fireGuarded(rem, "util", "EquipBest")
    if not okEq then
        return false, whyEq or "equip failed"
    end
    task.wait(0.15)
    if not alive() then
        return false, "unloaded"
    end
    local okSale, whySale = fireGuarded(rem, "util", "SellAll")
    if not okSale then
        return false, whySale or "sell failed"
    end
    return true, "sold all unequipped animals"
end

local function tryUpgradeGun()
    if not (gunShop and type(gunShop.Guns) == "table" and Remotes) then
        return false, "GunShop unavailable"
    end
    local money, curGun = tonumber(lp:GetAttribute("Money")) or 0, tonumber(lp:GetAttribute("GunId")) or 1
    local okO, owned = pcall(gunShop.owned, lp)
    owned = (okO and type(owned) == "table") and owned or {}

    local bestOwned, bestBuy = curGun, nil
    for _, g in ipairs(gunShop.Guns) do
        if type(g) == "table" and type(g.Id) == "number" then
            if owned[g.Id] then
                if g.Id > bestOwned then
                    bestOwned = g.Id
                end
            else
                local okP, price = pcall(gunShop.price, lp, g)
                if
                    okP
                    and type(price) == "number"
                    and price > 0
                    and money >= price
                    and (not bestBuy or g.Id > bestBuy.Id)
                then
                    bestBuy = g
                end
            end
        end
    end

    if bestBuy then
        local buyRem = remote("GunShopBuy")
        if buyRem then
            local okBuy, whyBuy = fireGuarded(buyRem, "util", bestBuy.Id)
            if not okBuy then
                return false, whyBuy or "buy failed"
            end
            say("bought gun #" .. tostring(bestBuy.Id))
            return true, "bought gun #" .. tostring(bestBuy.Id)
        end
    elseif bestOwned > curGun then
        local eqRem = remote("GunShopEquip")
        if eqRem then
            local okEq, whyEq = fireGuarded(eqRem, "util", bestOwned)
            if not okEq then
                return false, whyEq or "equip failed"
            end
            return true, "equipped gun #" .. tostring(bestOwned)
        end
    end
    return false, "no affordable gun"
end

local function tryUpgradeFarm()
    local rem = remote("FarmUpgrade")
    if not rem then
        return false, "FarmUpgrade missing"
    end
    local prices = farmMod and farmMod.Prices
    if not prices then
        return false, "Farm config missing"
    end
    local cost = prices[(tonumber(lp:GetAttribute("FarmLevel")) or 1) + 1]
    if type(cost) ~= "number" then
        return false, "max farm level"
    end
    if (tonumber(lp:GetAttribute("Money")) or 0) < cost then
        return false, "need $" .. fmtNum(cost)
    end
    local okUp, whyUp = fireGuarded(rem, "util")
    if not okUp then
        return false, whyUp or "farm upgrade failed"
    end
    return true, "farm upgrade sent"
end

local function tryUpgradeAfk()
    local rem = remote("AfkUpgrade")
    if not rem then
        return false, "AfkUpgrade missing"
    end
    if not afkMod then
        return false, "AFK config missing"
    end
    local lvl = tonumber(lp:GetAttribute("AfkTargetLevel")) or 1
    local nextLvl = nil
    if type(afkMod.after) == "function" then
        local ok, v = pcall(afkMod.after, lvl)
        if ok and type(v) == "table" then
            nextLvl = v
        end
    elseif type(afkMod.Levels) == "table" then
        nextLvl = afkMod.Levels[lvl + 1]
    end
    if not nextLvl then
        return false, "max AFK level"
    end
    local cost = tonumber(nextLvl.Price)
    if type(cost) ~= "number" then
        return false, "AFK price unknown"
    end
    if (tonumber(lp:GetAttribute("Money")) or 0) < cost then
        return false, "need $" .. fmtNum(cost)
    end
    local okUp, whyUp = fireGuarded(rem, "util")
    if not okUp then
        return false, whyUp or "AFK upgrade failed"
    end
    return true, "AFK upgrade sent"
end

local function claimFreeChest()
    if lp:GetAttribute("FreeChestClaimed") == true then
        return false, "already claimed"
    end
    local rem = remote("FreeChestClaim")
    if not rem then
        return false, "FreeChestClaim missing"
    end
    local okClaim, whyClaim = fireGuarded(rem, "claim")
    if not okClaim then
        return false, whyClaim or "free chest claim failed"
    end
    return true, "free chest claim sent"
end

local function tryFrostMachine()
    local fr = ReplicatedStorage:FindFirstChild("FrostWeatherRemotes")
    if not fr then
        return false, "FrostWeatherRemotes missing"
    end
    local function trigger(rem)
        if not rem then
            return false
        end
        if rem:IsA("RemoteFunction") then
            local ok = invokeGuarded(rem, "claim")
            return ok
        elseif rem:IsA("RemoteEvent") then
            local ok = fireGuarded(rem, "claim")
            return ok
        end
        return false
    end
    local did = trigger(fr:FindFirstChild("Claim"))
    if (tonumber(lp:GetAttribute("FrostShards")) or 0) > 0 and trigger(fr:FindFirstChild("Try")) then
        did = true
    end
    return did, did and "frost machine triggered" or "nothing to claim/try"
end

local function redeemCode(raw)
    local code = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if code == "" then
        return false, "enter a code"
    end
    local rem = remote("RedeemCode")
    if not rem then
        return false, "RedeemCode missing"
    end
    local ok, res = invokeGuarded(rem, "util", code)
    return ok, ok and tostring(res or ("sent " .. code)) or tostring(res)
end

local function claimChristmasPass()
    local rem = remote("ChristmasPass")
    if not rem then
        return false, "ChristmasPass remote missing"
    end
    local raw = lp:GetAttribute("ChristmasPass")
    if type(raw) ~= "string" or raw == "" then
        return false, "no pass data"
    end
    local okD, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okD or type(data) ~= "table" then
        return false, "invalid pass json"
    end

    local count = 0
    local function claimSlots(slots, mode)
        if type(slots) ~= "table" then
            return
        end
        for i, sl in ipairs(slots) do
            if type(sl) == "table" and not sl.Claimed and (tonumber(sl.Got) or 0) >= (tonumber(sl.Goal) or 1) then
                local okClaim = fireGuarded(rem, "claim", mode, i)
                if okClaim then
                    count += 1
                end
            end
        end
    end
    claimSlots(data.Slots, "Quest")
    if type(data.Daily) == "table" then
        claimSlots(data.Daily.Slots, "Daily")
    end

    if passMod and type(passMod.tier) == "function" then
        local okT, maxTier = pcall(passMod.tier, tonumber(data.XP) or 0)
        maxTier = okT and tonumber(maxTier) or 0
        local freeBits = type(data.Free) == "string" and data.Free or ""
        local premBits = type(data.Premium) == "string" and data.Premium or ""
        local hasPrem = type(passMod.hasPremium) == "function" and select(2, pcall(passMod.hasPremium, lp)) == true
        for t = 1, maxTier do
            if freeBits:sub(t, t) ~= "1" then
                local okClaim = fireGuarded(rem, "claim", "Tier", "Free", t)
                if okClaim then
                    count += 1
                end
            end
            if hasPrem and premBits:sub(t, t) ~= "1" then
                local okClaim = fireGuarded(rem, "claim", "Tier", "Premium", t)
                if okClaim then
                    count += 1
                end
            end
        end
    end

    if count > 0 then
        state.passClaimed += count
    end
    return count > 0, count > 0 and ("claimed " .. tostring(count) .. " pass rewards") or "no pass rewards ready"
end

local function claimTrailsAndEvents()
    local count = 0
    local ctRem = remote("ClaimTrail")
    if ctRem and indexMod and type(indexMod.claimable) == "function" then
        local okC, list = pcall(indexMod.claimable, lp)
        if okC and type(list) == "table" then
            for stageName, canClaim in pairs(list) do
                if canClaim then
                    local okClaim = fireGuarded(ctRem, "claim", stageName)
                    if okClaim then
                        count += 1
                        state.trailsClaimed += 1
                    end
                end
            end
        end
    end
    if not state.eventClaimedDone and lp:GetAttribute("EventRsvpReady") == true then
        local evRem = remote("EventClaim")
        if evRem and evRem:IsA("RemoteFunction") then
            local okE, res = invokeGuarded(evRem, "claim")
            if okE then
                state.eventClaimedDone = true
                if res then
                    count += 1
                end
            end
        end
    end
    return count > 0, count > 0 and ("claimed " .. tostring(count) .. " trail/event rewards") or "nothing to claim"
end

local function claimOfflineEarnings()
    local rem = remote("OfflineEarnings")
    if not rem then
        return false, "OfflineEarnings missing"
    end
    local okClaim, whyClaim = fireGuarded(rem, "claim", "claim")
    if not okClaim then
        return false, whyClaim or "offline earnings claim failed"
    end
    return true, "offline earnings claim sent"
end

local function tryJoinSleighRun()
    local rem = remote("SleighRunJoin")
    if not (rem and rem:IsA("RemoteFunction")) then
        return false, "SleighRunJoin missing"
    end
    if sleighFlow and type(sleighFlow.state) == "function" then
        local okS, st = pcall(sleighFlow.state)
        local now = workspace:GetServerTimeNow()
        if okS and type(st) == "table" and type(st.At) == "number" and type(st.End) == "number" then
            if now >= st.At and now < st.End and state.lastSleighAt ~= st.At then
                local okJ, res = invokeGuarded(rem, "claim")
                if okJ then
                    state.lastSleighAt = st.At
                end
                return okJ and res ~= false, okJ and ("Sleigh Run: " .. tostring(res or "joined")) or tostring(res)
            end
            return false, "Sleigh Run portal closed"
        end
    end
    return false, "Sleigh Run state unavailable"
end

local function getDiceSummary()
    return string.format(
        "G:%d R:%d V:%d X:%d",
        tonumber(lp:GetAttribute("OwnedGoldDice")) or 0,
        tonumber(lp:GetAttribute("OwnedRainbowDice")) or 0,
        tonumber(lp:GetAttribute("OwnedVoidDice")) or 0,
        tonumber(lp:GetAttribute("OwnedGlitchDice")) or 0
    )
end

local function applyPetVisibility()
    local rem = remote("SetPetVisibility")
    if not state.petVisOrig then
        state.petVisOrig = {
            ShowOtherPets = lp:GetAttribute("ShowOtherPets") ~= false,
            ShowMyPets = lp:GetAttribute("ShowMyPets") ~= false,
        }
    end
    for attr, want in pairs({ ShowOtherPets = not state.cfg.hideOtherPets, ShowMyPets = not state.cfg.hideMyPets }) do
        if (lp:GetAttribute(attr) ~= false) ~= want then
            if rem then
                local ok = fireGuarded(rem, "util", attr, want)
                if not ok then
                    return
                end
            end
            pcall(function()
                lp:SetAttribute(attr, want)
            end)
        end
    end
end

local function tpPos(pos, label)
    return teleportToPos(pos, label)
end
local function tpMyFarm()
    local pos = findMyFarmPos()
    if pos then
        return tpPos(pos, "My Farm")
    end
    return false, "My Farm not found"
end
local function tpAfkStation()
    local pos = findMyAfkPos()
    if pos then
        return tpPos(pos, "My AFK Station")
    end
    return false, "My AFK Station not found"
end
local function tpShootingLine()
    return tpPos(getScopeLinePos(), "Shooting Line")
end
local function tpFrostMachine()
    local p = partOf(workspace:FindFirstChild("FrostWeatherMachine"))
    if p then
        return tpPos(p.Position, "Frost Machine")
    end
    return false, "Frost Machine not found"
end

local function tryRareInterrupt()
    if not (state.cfg.rareInterrupt and lp:GetAttribute("AfkTraining") == true) then
        return false
    end
    local now = os.clock()
    if now < state.nextShotAt or now < (state.rareReadyAt or 0) then
        return false
    end
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then
        return false
    end
    local bestM, bestRank, bestHid = nil, -1, nil
    local lockDur = (herdMod and tonumber(herdMod.KillLock)) or 4.0
    for _, m in ipairs(hv:GetChildren()) do
        local hid, p = m:GetAttribute("HerdId"), partOf(m)
        if hid ~= nil and p and canShootZ(p.Position.Z) then
            local lockAt = state.shotLock[hid]
            if not lockAt or (now - lockAt) >= lockDur then
                local _, _, rank = animalMeta(m.Name)
                if rank >= state.cfg.rareMinRank and rank > bestRank then
                    bestRank, bestM, bestHid = rank, m, hid
                end
            end
        end
    end
    local rem = bestM and remote("HerdShoot") or nil
    if not rem then
        return false
    end
    state.lastRareInterruptAt = now
    say("rare interrupt: sniping " .. bestM.Name .. " (rank " .. tostring(bestRank) .. ")")
    local okTp, tpWhy = tpShootingLine()
    if not okTp then
        return false, tpWhy
    end
    if state.cfg.autoMaxScope then
        syncMaxScope()
    end
    task.wait(0.22)
    if not alive() or not bestM.Parent or lp:GetAttribute("OnScopeLine") ~= true then
        return false
    end
    local pAfter = partOf(bestM)
    if not pAfter or not canShootZ(pAfter.Position.Z) then
        return false
    end
    state.rareReadyAt = os.clock() + 12 + math.random() * 8
    local scopeMod = getClientMod("scopeMod", "Scope")
    if scopeMod and type(scopeMod.isActive) == "function" then
        local okScope, scopeOn = pcall(scopeMod.isActive)
        if okScope and not scopeOn then
            return false
        end
    end
    local okGate = stealthGate("shot", 2)
    if not okGate then
        return false
    end
    if not bestM.Parent then
        return false
    end
    local pGate = partOf(bestM)
    if not pGate or not canShootZ(pGate.Position.Z) then
        return false
    end
    local fx = remote("ShotFx")
    if fx then
        pcall(function()
            fx:FireServer(pGate.Position)
        end)
    end
    state.shotSeq += 1
    state.shotLock[bestHid] = os.clock()
    local okShot = pcall(function()
        rem:FireServer(bestHid, state.cfg.luckySnipe == true, tostring(state.shotSeq))
    end)
    if not okShot then
        state.shotLock[bestHid] = nil
        return false
    end
    state.shotsFired += 1
    state.rareSniped += 1
    state.nextShotAt = math.max(state.nextShotAt, os.clock() + 4.5 + math.random() * 1.4)
    task.wait(0.35)
    if alive() and not state.cfg.autoSnipe then
        local backDelay = 0.1
        if stealthEnabled() then
            local s = state.stealth
            backDelay = math.max(0.1, kStealth.tpCooldown - (os.clock() - s.lastTeleportAt) + 0.15)
        end
        task.delay(backDelay, function()
            if alive() and not state.cfg.autoSnipe and state.cfg.rareInterrupt then
                tpAfkStation()
            end
        end)
    end
    return true
end

local tierCols = {
    [1] = Color3.fromRGB(185, 225, 190),
    [2] = Color3.fromRGB(115, 215, 255),
    [3] = Color3.fromRGB(185, 130, 255),
    [4] = Color3.fromRGB(255, 195, 70),
    [5] = Color3.fromRGB(255, 85, 100),
}

local function espDrop(key)
    local e = state.espEntries[key]
    if not e then
        return
    end
    state.espEntries[key] = nil
    pcall(function()
        if e.bb then
            e.bb:Destroy()
        end
    end)
end

local function espClearAll()
    for k in pairs(state.espEntries) do
        espDrop(k)
    end
    if state.espGui then
        pcall(function()
            state.espGui:Destroy()
        end)
        state.espGui = nil
    end
end

local function stepEsp()
    if not state.cfg.espAnimals then
        if state.espGui then
            espClearAll()
        end
        return
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    if not (state.espGui and state.espGui.Parent == pg) then
        if state.espGui then
            pcall(function()
                state.espGui:Destroy()
            end)
        end
        local sg = Instance.new("ScreenGui")
        sg.Name, sg.ResetOnSpawn, sg.IgnoreGuiInset, sg.Parent = "NSMW_SnipeESP", false, true, pg
        state.espGui = sg
    end

    local hv, r = workspace:FindFirstChild("HerdView"), myRoot()
    local myP, keep = r and r.Position or Vector3.zero, {}
    if hv then
        for _, m in ipairs(hv:GetChildren()) do
            local p = partOf(m)
            if p then
                local stage, tier, rank = animalMeta(m.Name)
                if
                    (not state.cfg.espInRangeOnly or canShootZ(p.Position.Z))
                    and (not state.cfg.espRareOnly or rank >= 3)
                then
                    keep[m] = true
                    local labelTxt = string.format(
                        "%s [%s · S%d] %dm",
                        m.Name,
                        tier,
                        stage,
                        math.floor((p.Position - myP).Magnitude + 0.5)
                    )
                    local col = tierCols[math.clamp(rank, 1, 5)] or tierCols[1]
                    local e = state.espEntries[m]
                    if not e or not e.bb or not e.bb.Parent then
                        espDrop(m)
                        local bb = Instance.new("BillboardGui")
                        bb.Name, bb.AlwaysOnTop, bb.Size, bb.StudsOffsetWorldSpace, bb.Adornee, bb.Parent =
                            "NSMW_AnimalTag", true, UDim2.fromOffset(210, 26), Vector3.new(0, 3.2, 0), p, state.espGui
                        local lb = Instance.new("TextLabel")
                        lb.Size, lb.BackgroundTransparency, lb.Font, lb.TextSize, lb.TextStrokeColor3, lb.TextStrokeTransparency, lb.Parent =
                            UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, 12, Color3.new(), 0.25, bb
                        e = { bb = bb, lbl = lb, txt = "", col = nil }
                        state.espEntries[m] = e
                    end
                    if e.txt ~= labelTxt then
                        e.txt = labelTxt
                        e.lbl.Text = labelTxt
                    end
                    if e.col ~= col then
                        e.col = col
                        e.lbl.TextColor3 = col
                    end
                end
            end
        end
    end
    for k in pairs(state.espEntries) do
        if not keep[k] or not k.Parent then
            espDrop(k)
        end
    end
end

local function clickAfkTap(tap)
    if not alive() or not state.cfg.autoAfkBoost or not tap or tap.Name ~= "Tap" or state.clickedTaps[tap] then
        return
    end
    state.clickedTaps[tap] = true
    task.spawn(function()
        task.wait(0.18 + math.random() * 0.28)
        if not alive() or not state.cfg.autoAfkBoost or not tap.Parent then
            return
        end
        local btn = tap:IsA("GuiButton") and tap or tap:FindFirstChildWhichIsA("GuiButton", true)
        if not btn or not btn.Parent then
            return
        end
        -- Go through the game's own button handler so the server gets the real payload.
        if type(firesignal) ~= "function" then
            return
        end
        local wait = (state.nextTapAt or 0) - os.clock()
        if wait > 0 then
            task.wait(wait)
            if not alive() or not state.cfg.autoAfkBoost or not tap.Parent or not btn.Parent then
                return
            end
        end
        if pcall(firesignal, btn.Activated) then
            state.nextTapAt = os.clock() + 0.55 + math.random() * 0.45
            state.boostClicks += 1
        end
    end)
end

local function scanExistingAfkTaps()
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local gui = pg and pg:FindFirstChild("AfkStation")
    if not gui then
        return
    end
    for _, ch in ipairs(gui:GetChildren()) do
        if ch.Name == "Tap" then
            clickAfkTap(ch)
        end
    end
end

local function watchAfkBoost()
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    local hookedGui = nil
    local function hookGui(g)
        if not g or g == hookedGui then
            return
        end
        hookedGui = g
        conn(g.ChildAdded:Connect(function(ch)
            if ch.Name == "Tap" then
                clickAfkTap(ch)
            end
        end))
        scanExistingAfkTaps()
    end
    local existing = pg:FindFirstChild("AfkStation")
    if existing then
        hookGui(existing)
    end
    conn(pg.ChildAdded:Connect(function(ch)
        if ch.Name == "AfkStation" then
            hookGui(ch)
        end
    end))
end

local function hookCutsceneFn(mod, key, replacement)
    if not mod or type(mod[key]) ~= "function" then
        return
    end
    local tag = tostring(mod) .. ":" .. key
    if state.cfg.skipCutscene then
        if not state.origHooks[tag] then
            state.origHooks[tag] = { mod = mod, key = key, fn = mod[key] }
        end
        mod[key] = replacement
    elseif state.origHooks[tag] then
        mod[key] = state.origHooks[tag].fn
        state.origHooks[tag] = nil
    end
end

local function applySkipCutscene()
    local ps = lp:FindFirstChild("PlayerScripts")
    local cl = ps and ps:FindFirstChild("Client")
    if cl and not state.shotCutsceneMod then
        local ok, m = pcall(require, cl:FindFirstChild("ShotCutscene"))
        if ok and type(m) == "table" then
            state.shotCutsceneMod = m
        end
    end
    if cl and not state.eggHatchMod then
        local ok, m = pcall(require, cl:FindFirstChild("EggHatch"))
        if ok and type(m) == "table" then
            state.eggHatchMod = m
        end
    end
    local skipShot = function(c)
        if type(c) == "table" and typeof(c.model) == "Instance" then
            pcall(function()
                c.model:Destroy()
            end)
        end
        return false
    end
    local skipNoop = function()
        return false
    end
    hookCutsceneFn(state.shotCutsceneMod, "play", skipShot)
    hookCutsceneFn(state.shotCutsceneMod, "intro", skipNoop)
    hookCutsceneFn(state.eggHatchMod, "play", skipNoop)
    hookCutsceneFn(state.eggHatchMod, "reveal", skipNoop)
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local bi = pg and pg:FindFirstChild("BoostIntro")
    if bi and bi:IsA("ScreenGui") then
        if state.cfg.skipCutscene then
            if state.boostIntroOrig == nil then
                state.boostIntroOrig = bi.Enabled
            end
            pcall(function()
                bi.Enabled = false
            end)
        elseif state.boostIntroOrig ~= nil then
            local orig = state.boostIntroOrig
            state.boostIntroOrig = nil
            pcall(function()
                bi.Enabled = orig
            end)
        end
    end
end

local function hatchOneEgg()
    local inv = getClientMod("invMod", "Inventory")
    if type(inv) ~= "table" or type(inv.state) ~= "table" then
        return false, "inventory unavailable"
    end
    local eggKey = nil
    for k, n in pairs(inv.state.Eggs or {}) do
        if (tonumber(n) or 0) > 0 then
            eggKey = k
            break
        end
    end
    if not eggKey then
        return false, "no eggs in bag"
    end
    local r = myRoot()
    local pos = r and r.Position or nil
    local inFarm = false
    if pos and farmMod and type(farmMod.inside) == "function" then
        local okIn, res = pcall(farmMod.inside, lp.UserId, pos)
        inFarm = okIn and res == true
    end
    if not inFarm then
        local okTp, tpWhy = tpMyFarm()
        if not okTp then
            return false, tpWhy
        end
        task.wait(0.15)
        if not alive() then
            return false, "unloaded"
        end
        r = myRoot()
        pos = r and r.Position or pos
    end
    if not pos then
        return false, "no position"
    end
    local eggAct = remote("EggAction")
    if not eggAct then
        return false, "EggAction missing"
    end
    local okHold, whyHold = fireGuarded(eggAct, "util", "HoldEgg", eggKey)
    if not okHold then
        return false, whyHold or "hold egg failed"
    end
    task.wait(0.08)
    if not alive() then
        return false, "unloaded"
    end
    local okPlace, whyPlace = fireGuarded(eggAct, "util", "PlaceEgg", pos - Vector3.new(0, 2.5, 0))
    if not okPlace then
        return false, whyPlace or "place egg failed"
    end
    task.wait(0.08)
    if not alive() then
        return false, "unloaded"
    end
    local okClear, whyClear = fireGuarded(eggAct, "util", "Hold", nil)
    if not okClear then
        return false, whyClear or "release egg failed"
    end
    state.eggsHatched += 1
    return true, "hatched " .. tostring(eggKey)
end

local function stepGunGame()
    local hitRem = remote("GunGameHit")
    local r = myRoot()
    local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    if not hitRem or not r or not h or h.Health <= 0 then
        return
    end
    local now = os.clock()
    if (now - state.lastGunGameScanAt) >= 1.0 + math.random() * 1.3 then
        state.lastGunGameScanAt = now
        local found = {}
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("Model") and d:GetAttribute("GunGameMob") ~= nil and d:GetAttribute("Dead") ~= true then
                found[#found + 1] = d
            end
        end
        state.gunGameMobs = found
    end
    local best, bestPos, bestDist = nil, nil, math.huge
    for _, d in ipairs(state.gunGameMobs) do
        if d and d.Parent and d:GetAttribute("Dead") ~= true then
            local p = partOf(d)
            if p then
                local dist = (p.Position - r.Position).Magnitude
                if dist < bestDist and dist < 240 then
                    best, bestPos, bestDist = d, p.Position, dist
                end
            end
        end
    end
    if not best or not bestPos then
        return
    end
    local from = r.Position + Vector3.new(0, 1.5, 0)
    local dir = bestPos - from
    if dir.Magnitude < 0.05 then
        return
    end
    state.gunGameSeq += 1
    local okHit =
        fireGuarded(hitRem, "util", dir.Unit, { best:GetAttribute("GunGameMob") }, bestPos, from, state.gunGameSeq)
    if not okHit then
        state.gunGameSeq -= 1
    end
end

local function applyLighting()
    if state.cfg.fullbright then
        if not state.fbOrig then
            state.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.2
            Lighting.Ambient = Color3.fromRGB(175, 175, 175)
            Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
            Lighting.GlobalShadows = false
        end)
    elseif state.fbOrig then
        local o = state.fbOrig
        state.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
            Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
        end)
    end

    if state.cfg.noFog then
        if not state.fogOrig then
            state.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart }
        end
        pcall(function()
            Lighting.FogEnd = 100000
            Lighting.FogStart = 0
        end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not state.atmOrig[d] then
                    state.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                end
                pcall(function()
                    d.Density = 0
                    d.Haze = 0
                end)
            end
        end
    else
        if state.fogOrig then
            local o = state.fogOrig
            state.fogOrig = nil
            pcall(function()
                Lighting.FogEnd = o.FogEnd
                Lighting.FogStart = o.FogStart
            end)
        end
        for a, o in pairs(state.atmOrig) do
            if a and a.Parent then
                pcall(function()
                    a.Density = o.Density
                    a.Haze = o.Haze
                end)
            end
        end
        state.atmOrig = {}
    end
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    if state.cfg.fovOn then
        if state.fovOrig == nil then
            state.fovOrig = cam.FieldOfView
        end
        pcall(function()
            cam.FieldOfView = state.cfg.fovVal
        end)
    elseif state.fovOrig ~= nil then
        local o = state.fovOrig
        state.fovOrig = nil
        pcall(function()
            cam.FieldOfView = o
        end)
    end
end

local function applySpeed()
    local c = lp.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not h then
        return
    end
    if state.cfg.speedOn then
        if state.speedOrig == nil then
            state.speedOrig = h.WalkSpeed
        end
        local wantSpeed = math.clamp(state.cfg.speedVal, 16, kStealth.maxWalkSpeed)
        local now = os.clock()
        if math.abs(h.WalkSpeed - wantSpeed) > 0.2 and (now - state.lastSpeedSetAt) >= 0.35 then
            state.lastSpeedSetAt = now
            pcall(function()
                h.WalkSpeed = wantSpeed
            end)
        end
    elseif state.speedOrig ~= nil then
        local o = state.speedOrig
        state.speedOrig = nil
        pcall(function()
            h.WalkSpeed = o
        end)
    end
end

local cfgFile = "nsmw_snipeanimals.json"

local function saveConfig()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(state.cfg)
    end)
    if not ok then
        return false, "encode failed"
    end
    local okW, err = pcall(writefile, cfgFile, encoded)
    return okW, okW and "saved" or tostring(err)
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return false, "readfile unavailable"
    end
    if not isfile(cfgFile) then
        return false, "no saved config"
    end
    local okR, raw = pcall(readfile, cfgFile)
    if not okR or type(raw) ~= "string" then
        return false, "read failed"
    end
    local okD, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okD or type(data) ~= "table" then
        return false, "invalid json"
    end
    for k, v in pairs(data) do
        if state.cfg[k] ~= nil and type(state.cfg[k]) == type(v) then
            if k == "speedVal" then
                v = math.clamp(v, 16, kStealth.maxWalkSpeed)
            elseif k == "snipeInterval" then
                v = math.clamp(v, 0.40, 1.5)
            end
            state.cfg[k] = v
        end
    end
    applySkipCutscene()
    applyLighting()
    applyFov()
    applySpeed()
    if syncUiFromCfg then
        syncUiFromCfg()
    end
    return true, "loaded"
end

-- UI bootstrap (NSMW standalone GUI)
local guiLib = env.NSMW_GUI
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

local ui, lblSnipeLive, lblUpLive = nil, nil, nil
if type(guiLib) == "table" and guiLib.version == 2 and type(guiLib.syncControls) == "function" then
    env.NSMW_GUI = guiLib
    ui = guiLib.new({
        title = "NSMW  ·  Snipe For Animals",
        config_path = "NSMW_UI/snipeanimals_ui.json",
        on_unload = function()
            if state.unload then
                state.unload()
            end
        end,
    })
    state.window = ui

    -- Prevent the game's scope/cutscene UI manager from disabling our ScreenGui.
    if ui._gui then
        pcall(function()
            ui._gui:SetAttribute("UiWith", "Scope ShotCutscene GunGame SleighRun SleighEnding SleighIntro")
            conn(ui._gui:GetPropertyChangedSignal("Enabled"):Connect(function()
                if alive() and not ui._unloaded and not ui._gui.Enabled then
                    ui._gui.Enabled = true
                end
            end))
        end)
    end

    local function toast(msg)
        if msg and msg ~= "" then
            ui:notify({ title = "Snipe Animals", text = tostring(msg), duration = 2.2 })
        end
    end
    local function toggle(group, key, title, cb, desc)
        local w = group:create_toggle({
            bind_id = key,
            title = title,
            description = desc,
            default = state.cfg[key] == true,
            callback = cb,
        })
        if key then
            state.uiChk[key] = w
        end
        return w
    end
    local function slider(group, key, title, mn, mx, inc, rounding, suffix, cb)
        local w = group:create_slider(nil, {
            title = title,
            minimum = mn,
            maximum = mx,
            default = state.cfg[key],
            increment = inc,
            rounding = rounding,
            suffix = suffix,
            callback = cb,
        })
        if key then
            state.uiChk[key] = w
        end
        return w
    end

    syncUiFromCfg = function()
        guiLib.syncControls(state.uiChk, state.cfg)
    end

    local snipeTab = ui:create_tab("Auto Snipe", "file:target", "Main")
    local upgradeTab = ui:create_tab("Upgrades", "file:flame", "Main")
    local visualsTab = ui:create_tab("Visuals", "file:visual", "Visuals")
    local utilTab = ui:create_tab("Utility", "file:bolt", "Misc")

    -- Auto Snipe tab
    do
        local gAuto = snipeTab:create_group("Full Auto Farm", "left")
        lblSnipeLive = gAuto:create_label(nil, { title = "Telemetry", text = "loading range telemetry..." })
        toggle(gAuto, "fullAutoFarm", "Full Auto Farm", function(v)
            state.cfg.fullAutoFarm = v
            if v then
                state.refuseStreak = 0
                for _, k in ipairs({
                    "autoMaxScope",
                    "autoGoLine",
                    "autoAfkBoost",
                    "autoFlyers",
                    "autoEquipBest",
                    "autoSellAll",
                    "autoBuyGun",
                    "autoUpgFarm",
                    "autoUpgAfk",
                    "autoFrost",
                    "autoChristmasPass",
                    "autoClaimTrails",
                    "autoSnipe",
                }) do
                    state.cfg[k] = true
                end
                state.cyclePhase, state.cycleSwitchAt = "Snipe", os.clock() + state.cfg.snipeSecs
                syncUiFromCfg()
                toast("Full Auto Farm ON")
            else
                state.cfg.autoSnipe = false
                syncUiFromCfg()
                toast("Full Auto Farm OFF")
            end
        end, "Snipe <-> AFK Train + upgrades + equip/sell")
        toggle(gAuto, "cycleMode", "Cycle AFK Station", function(v)
            state.cfg.cycleMode = v
        end, "Train range automatically")
        toggle(gAuto, "autoAfkBoost", "Auto Click x2 Boost", function(v)
            state.cfg.autoAfkBoost = v
            if v then
                scanExistingAfkTaps()
            end
        end)
        toggle(gAuto, "rareInterrupt", "Rare+ Interrupt", function(v)
            state.cfg.rareInterrupt = v
        end, "12-20s cooldown while AFK training")
        slider(gAuto, "rareMinRank", "Interrupt Min Tier", 5, 15, 1, true, "+", function(v)
            state.cfg.rareMinRank = math.floor(v + 0.5)
        end)
        slider(gAuto, "snipeSecs", "Snipe Phase", 10, 120, 1, true, "s", function(v)
            state.cfg.snipeSecs = math.floor(v + 0.5)
        end)
        slider(gAuto, "trainSecs", "AFK Train Phase", 10, 120, 1, true, "s", function(v)
            state.cfg.trainSecs = math.floor(v + 0.5)
        end)

        local gSnipe = snipeTab:create_group("Auto Snipe", "right")
        toggle(gSnipe, "autoSnipe", "Auto Snipe in Range", function(v)
            state.cfg.autoSnipe = v
            if v then
                state.refuseStreak = 0
            end
        end)
        toggle(gSnipe, "autoMaxScope", "Auto Max Scope Range", function(v)
            state.cfg.autoMaxScope = v
        end)
        toggle(gSnipe, "autoGoLine", "Auto Stand on Line", function(v)
            state.cfg.autoGoLine = v
        end)
        toggle(gSnipe, "luckySnipe", "Use Lucky Snipe", function(v)
            state.cfg.luckySnipe = v
        end)
        toggle(gSnipe, "autoFlyers", "Auto Shoot Flyers", function(v)
            state.cfg.autoFlyers = v
        end)
        toggle(gSnipe, "rareSpawnAlert", "Rare Spawn Alerts", function(v)
            state.cfg.rareSpawnAlert = v
        end, "Toast on rare spawn")
        state.uiChk.snipeMode = gSnipe:create_dropdown(nil, {
            title = "Target Mode",
            options = { "Best", "Rarest", "Farthest" },
            default = state.cfg.snipeMode,
            callback = function(v)
                state.cfg.snipeMode = v
                toast("mode: " .. v)
            end,
        })
        slider(gSnipe, "minStage", "Min Stage Filter", 1, 18, 1, true, "+", function(v)
            state.cfg.minStage = math.floor(v + 0.5)
        end)
        slider(gSnipe, "snipeInterval", "Shot Interval", 0.40, 1.5, 0.02, false, "s", function(v)
            state.cfg.snipeInterval = v
        end)
        gSnipe:create_button(nil, {
            title = "Max Scope Now",
            button_text = "Sync",
            callback = function()
                toast(syncMaxScope() and "synced ScopeUse to max" or "already at max scope")
            end,
        })
        gSnipe:create_button(nil, {
            title = "Snipe 1 Animal",
            button_text = "Shoot",
            callback = function()
                local _, m = shootOneAnimal()
                toast(m)
            end,
        })

        local gPets = snipeTab:create_group("Pets & Selling", "right")
        toggle(gPets, "autoEquipBest", "Auto Equip Best Pets", function(v)
            state.cfg.autoEquipBest = v
        end, "Every 8s")
        toggle(gPets, "autoSellAll", "Auto Sell Unequipped", function(v)
            state.cfg.autoSellAll = v
        end, "Equips best first")
        toggle(gPets, "autoHatchEggs", "Auto Hatch Bag Eggs", function(v)
            state.cfg.autoHatchEggs = v
        end, "Places & hatches eggs in pen")
        slider(gPets, "sellEvery", "Auto Sell Interval", 5, 60, 1, true, "s", function(v)
            state.cfg.sellEvery = math.floor(v + 0.5)
        end)
        gPets:create_button(nil, {
            title = "Equip Best Now",
            button_text = "Equip",
            callback = function()
                local _, m = equipBestPets()
                toast(m)
            end,
        })
        gPets:create_button(nil, {
            title = "Sell All Now",
            button_text = "Sell",
            callback = function()
                local _, m = sellAllAnimals()
                toast(m)
            end,
        })
        gPets:create_button(nil, {
            title = "Hatch Egg Now",
            button_text = "Hatch",
            callback = function()
                local _, m = hatchOneEgg()
                toast(m)
            end,
        })
    end

    -- Upgrades & Events tab
    do
        local gProg = upgradeTab:create_group("Auto Progression", "left")
        lblUpLive = gProg:create_label(nil, { title = "Stats", text = "loading stats..." })
        toggle(gProg, "autoBuyGun", "Auto Buy & Equip Gun", function(v)
            state.cfg.autoBuyGun = v
        end)
        toggle(gProg, "autoUpgFarm", "Auto Upgrade Farm", function(v)
            state.cfg.autoUpgFarm = v
        end)
        toggle(gProg, "autoUpgAfk", "Auto Upgrade AFK", function(v)
            state.cfg.autoUpgAfk = v
        end)
        gProg:create_button(nil, {
            title = "Buy Best Gun",
            button_text = "Buy",
            callback = function()
                local _, m = tryUpgradeGun()
                toast(m)
            end,
        })
        gProg:create_button(nil, {
            title = "Upgrade Farm",
            button_text = "Upgrade",
            callback = function()
                local _, m = tryUpgradeFarm()
                toast(m)
            end,
        })
        gProg:create_button(nil, {
            title = "Upgrade AFK",
            button_text = "Upgrade",
            callback = function()
                local _, m = tryUpgradeAfk()
                toast(m)
            end,
        })

        local gEv = upgradeTab:create_group("Pass, Events & Codes", "right")
        toggle(gEv, "autoChristmasPass", "Auto Claim Pass", function(v)
            state.cfg.autoChristmasPass = v
        end)
        toggle(gEv, "autoClaimTrails", "Auto Claim Trails/Events", function(v)
            state.cfg.autoClaimTrails = v
        end)
        toggle(gEv, "autoFreeClaims", "Auto Free Chest & Offline", function(v)
            state.cfg.autoFreeClaims = v
        end)
        toggle(gEv, "autoFrost", "Auto Frost Machine", function(v)
            state.cfg.autoFrost = v
        end)
        toggle(gEv, "autoSleighRun", "Auto Join Sleigh Run", function(v)
            state.cfg.autoSleighRun = v
        end)
        toggle(gEv, "autoGunGame", "Auto GunGame Hit", function(v)
            state.cfg.autoGunGame = v
        end, "Auto hits mobs in GunGame")
        gEv:create_button(nil, {
            title = "Claim Pass Now",
            button_text = "Claim",
            callback = function()
                local _, m = claimChristmasPass()
                toast(m)
            end,
        })
        gEv:create_button(nil, {
            title = "Claim Trails / Event",
            button_text = "Claim",
            callback = function()
                local _, m = claimTrailsAndEvents()
                toast(m)
            end,
        })
        gEv:create_button(nil, {
            title = "Offline Earnings",
            button_text = "Claim",
            callback = function()
                local _, m = claimOfflineEarnings()
                toast(m)
            end,
        })
        gEv:create_button(nil, {
            title = "Claim Free Chest",
            button_text = "Claim",
            callback = function()
                local _, m = claimFreeChest()
                toast(m)
            end,
        })
        gEv:create_button(nil, {
            title = "Frost Machine Now",
            button_text = "Run",
            callback = function()
                local _, m = tryFrostMachine()
                toast(m)
            end,
        })
        gEv:create_button(nil, {
            title = "Join Sleigh Run",
            button_text = "Join",
            callback = function()
                local _, m = tryJoinSleighRun()
                toast(m)
            end,
        })
        local codeIn = ""
        gEv:create_textbox(nil, {
            title = "Promo Code",
            placeholder = "enter code...",
            callback = function(v)
                codeIn = tostring(v or "")
            end,
        })
        gEv:create_button(nil, {
            title = "Redeem Code",
            button_text = "Redeem",
            callback = function()
                local _, m = redeemCode(codeIn)
                toast(m)
            end,
        })
    end

    -- Visuals tab
    do
        local gEsp = visualsTab:create_group("Animal ESP", "left")
        toggle(gEsp, "espAnimals", "Animal ESP", function(v)
            state.cfg.espAnimals = v
        end, "Name, tier, stage, distance")
        toggle(gEsp, "espInRangeOnly", "In-Range Only", function(v)
            state.cfg.espInRangeOnly = v
        end)
        toggle(gEsp, "espRareOnly", "Rare+ Tiers Only", function(v)
            state.cfg.espRareOnly = v
        end)

        local gVis = visualsTab:create_group("FPS, Lighting & Speed", "right")
        toggle(gVis, "skipCutscene", "Skip All Cutscenes", function(v)
            state.cfg.skipCutscene = v
            applySkipCutscene()
        end, "Shot, Egg Hatch, Sleigh & Boost intro")
        toggle(gVis, "hideOtherPets", "Hide Other Pets", function(v)
            state.cfg.hideOtherPets = v
            applyPetVisibility()
        end)
        toggle(gVis, "hideMyPets", "Hide My Pets", function(v)
            state.cfg.hideMyPets = v
            applyPetVisibility()
        end)
        toggle(gVis, "noFog", "No Stage Fog", function(v)
            state.cfg.noFog = v
            applyLighting()
        end)
        toggle(gVis, "fullbright", "Fullbright", function(v)
            state.cfg.fullbright = v
            applyLighting()
        end)
        toggle(gVis, "fovOn", "Override FOV", function(v)
            state.cfg.fovOn = v
            applyFov()
        end)
        slider(gVis, "fovVal", "FOV", 60, 120, 1, true, "", function(v)
            state.cfg.fovVal = math.floor(v + 0.5)
            if state.cfg.fovOn then
                applyFov()
            end
        end)
        toggle(gVis, "speedOn", "Custom WalkSpeed", function(v)
            state.cfg.speedOn = v
            applySpeed()
        end)
        slider(gVis, "speedVal", "WalkSpeed", 16, 26, 1, true, "", function(v)
            state.cfg.speedVal = math.floor(v + 0.5)
            if state.cfg.speedOn then
                applySpeed()
            end
        end)
    end

    -- Utility tab
    do
        local gTp = utilTab:create_group("Quick Teleports", "left")
        gTp:create_button(nil, {
            title = "Shooting Line",
            button_text = "TP",
            callback = function()
                local _, m = tpShootingLine()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "My Farm",
            button_text = "TP",
            callback = function()
                local _, m = tpMyFarm()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "AFK Station",
            button_text = "TP",
            callback = function()
                local _, m = tpAfkStation()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "Frost Machine",
            button_text = "TP",
            callback = function()
                local _, m = tpFrostMachine()
                toast(m)
            end,
        })

        local gCfg = utilTab:create_group("Session & Config", "right")
        toggle(gCfg, "stealthMode", "Stealth Pacing", function(v)
            state.cfg.stealthMode = v
            if v then
                state.stealth.backoffUntil = 0
            else
                state.stealth.breakUntil = 0
            end
        end, "Token bucket, jitter, breaks, faster refusal backoff")
        toggle(gCfg, "antiAfk", "Anti-AFK", function(v)
            state.cfg.antiAfk = v
        end, "Prevent 20m idle kick")
        gCfg:create_button(nil, {
            title = "Save Config",
            button_text = "Save",
            callback = function()
                local _, m = saveConfig()
                toast("config: " .. m)
            end,
        })
        gCfg:create_button(nil, {
            title = "Load Config",
            button_text = "Load",
            callback = function()
                local _, m = loadConfig()
                toast("config: " .. m)
            end,
        })
    end
    ui:create_settings({
        version = "v" .. state.version:match("[%d.]+$"),
        description = "Max-Range Auto Snipe, Tier/Stage targeting, AFK Train cycle, Auto Upgrades, Pets, ESP & Teleports.",
    })
end

-- Loops & lifecycle
conn(lp.Idled:Connect(function()
    if not state.cfg.antiAfk then
        return
    end
    local ok, vu = pcall(function()
        return game:GetService("VirtualUser")
    end)
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end))

local function cycleWindow(base)
    return math.max(8, base + math.random(-3, 4))
end

local function nextShotGap()
    local base = math.max(0.40, tonumber(state.cfg.snipeInterval) or 0.42)
    local jitter = 0.06 + math.random() * 0.26
    local pause = math.random() < 0.08 and (0.25 + math.random() * 0.55) or 0
    return base + jitter + pause
end

task.spawn(function()
    while alive() do
        if state.cfg.fullAutoFarm and state.cfg.cycleMode then
            local now = os.clock()
            if state.cycleSwitchAt == 0 then
                state.cycleSwitchAt = now + state.cfg.snipeSecs
            end
            if now >= state.cycleSwitchAt then
                if state.cyclePhase == "Snipe" then
                    local okTp, whyTp = tpAfkStation()
                    if okTp then
                        state.cyclePhase, state.cycleSwitchAt, state.cfg.autoSnipe =
                            "Train", now + cycleWindow(state.cfg.trainSecs), false
                        say("auto farm: training range at AFK Station (" .. tostring(state.cfg.trainSecs) .. "s)")
                    else
                        state.cycleSwitchAt = now + math.min(1.5, state.cfg.trainSecs)
                        if whyTp then
                            say("auto farm hold: " .. tostring(whyTp))
                        end
                    end
                else
                    local okTp, whyTp = tpShootingLine()
                    if okTp then
                        state.cyclePhase, state.cycleSwitchAt, state.cfg.autoSnipe =
                            "Snipe", now + cycleWindow(state.cfg.snipeSecs), true
                        say("auto farm: sniping best animals (" .. tostring(state.cfg.snipeSecs) .. "s)")
                    else
                        state.cycleSwitchAt = now + math.min(1.5, state.cfg.snipeSecs)
                        if whyTp then
                            say("auto farm hold: " .. tostring(whyTp))
                        end
                    end
                end
            end
        end

        if state.cfg.autoFlyers then
            pcall(shootOneFlyer)
        end
        if state.cfg.autoSnipe then
            if os.clock() >= state.nextShotAt then
                local ok, shot = pcall(shootOneAnimal)
                if ok and shot then
                    local gap = nextShotGap()
                    state.nextShotAt = math.max(state.nextShotAt, os.clock() + gap)
                end
            end
            task.wait(0.10)
        else
            if state.cfg.rareInterrupt then
                pcall(tryRareInterrupt)
            end
            task.wait(0.25)
        end
    end
end)

task.spawn(function()
    while alive() do
        task.wait(0.75)
        if not alive() then
            break
        end
        local now = os.clock()
        local soldThisTick = false
        if state.cfg.autoSellAll and (now - state.lastSellAt) >= state.cfg.sellEvery + math.random() * 4 then
            state.lastSellAt = now
            soldThisTick = true
            pcall(sellAllAnimals)
        end
        if state.cfg.autoEquipBest and not soldThisTick and (now - state.lastEquipAt) >= 8 + math.random() * 5 then
            state.lastEquipAt = now
            pcall(equipBestPets)
        end
        if
            (state.cfg.autoBuyGun or state.cfg.autoUpgFarm or state.cfg.autoUpgAfk)
            and (now - state.lastUpgAt) >= 2.5 + math.random() * 2.5
        then
            state.lastUpgAt = now
            if state.cfg.autoBuyGun then
                pcall(tryUpgradeGun)
            end
            if state.cfg.autoUpgFarm then
                pcall(tryUpgradeFarm)
            end
            if state.cfg.autoUpgAfk then
                pcall(tryUpgradeAfk)
            end
        end
        if state.cfg.autoChristmasPass and (now - state.lastPassAt) >= 6 + math.random() * 5 then
            state.lastPassAt = now
            pcall(claimChristmasPass)
        end
        if state.cfg.autoClaimTrails and (now - state.lastEventAt) >= 10 + math.random() * 7 then
            state.lastEventAt = now
            pcall(claimTrailsAndEvents)
        end
        if state.cfg.autoFrost and (now - state.lastFrostAt) >= 5 + math.random() * 5 then
            state.lastFrostAt = now
            pcall(tryFrostMachine)
        end
        if state.cfg.autoHatchEggs and (now - state.lastHatchAt) >= 3 + math.random() * 4 then
            state.lastHatchAt = now
            pcall(hatchOneEgg)
        end
        if state.cfg.autoFreeClaims and (now - state.lastFreeClaimAt) >= 12 + math.random() * 8 then
            state.lastFreeClaimAt = now
            if lp:GetAttribute("FreeChestClaimed") ~= true then
                pcall(claimFreeChest)
            end
            local pg = lp:FindFirstChildOfClass("PlayerGui")
            if pg and pg:FindFirstChild("OfflineHud") then
                pcall(claimOfflineEarnings)
            end
        end
        if state.cfg.autoSleighRun then
            pcall(tryJoinSleighRun)
        end
        if state.cfg.noFog or state.cfg.fullbright then
            pcall(applyLighting)
        end
        if state.cfg.fovOn then
            pcall(applyFov)
        end

        local diceTxt = getDiceSummary()
        if lblSnipeLive then
            pcall(function()
                local rest = 0
                local s = state.stealth
                local now = os.clock()
                if now < s.breakUntil then
                    rest = math.ceil(s.breakUntil - now)
                elseif now < s.backoffUntil then
                    rest = math.ceil(s.backoffUntil - now)
                end
                lblSnipeLive:set_text(
                    string.format(
                        "Range: %d%% (%d pts · S%d) | Line: %s | InRange: %d/%d | Kills: %d | x2: %d | Rest: %ds",
                        math.floor((tonumber(lp:GetAttribute("ScopeUse")) or 0) * 100 + 0.5),
                        tonumber(lp:GetAttribute("ScopePoints")) or 0,
                        tonumber(lp:GetAttribute("ReachStage")) or 1,
                        lp:GetAttribute("OnScopeLine") == true and "YES" or "NO",
                        state.inRangeCount,
                        state.totalHerdCount,
                        state.kills,
                        state.boostClicks,
                        rest
                    )
                )
            end)
        end
        if lblUpLive then
            pcall(function()
                lblUpLive:set_text(
                    string.format(
                        "Money: $%s (+$%s/s) | Gun #%d | Farm %d | AFK %d | Pass +%d | Dice %s",
                        fmtNum(lp:GetAttribute("Money")),
                        fmtNum(lp:GetAttribute("PetIncome")),
                        tonumber(lp:GetAttribute("GunId")) or 1,
                        tonumber(lp:GetAttribute("FarmLevel")) or 1,
                        tonumber(lp:GetAttribute("AfkTargetLevel")) or 1,
                        state.passClaimed,
                        diceTxt
                    )
                )
            end)
        end
    end
end)

local lastGunGameStepAt = 0
task.spawn(function()
    while alive() do
        pcall(stepEsp)
        if state.cfg.speedOn then
            pcall(applySpeed)
        end
        if state.cfg.autoGunGame and (os.clock() - lastGunGameStepAt) >= 0.5 + math.random() * 0.6 then
            lastGunGameStepAt = os.clock()
            pcall(stepGunGame)
        end
        task.wait(0.20)
    end
end)

local function watchGameEvents()
    local spawnRem = remote("SpawnAnnounce")
    if spawnRem and spawnRem:IsA("RemoteEvent") then
        conn(spawnRem.OnClientEvent:Connect(function(animalId)
            if not alive() or not state.cfg.rareSpawnAlert then
                return
            end
            local tier, shown = "Rare", tostring(animalId)
            if eggsMod and type(eggsMod.tierOf) == "function" then
                local okT, v = pcall(eggsMod.tierOf, animalId)
                if okT and v ~= nil then
                    tier = tostring(v)
                end
            end
            if eggsMod and type(eggsMod.shown) == "function" then
                local okS, v = pcall(eggsMod.shown, animalId)
                if okS and v ~= nil then
                    shown = tostring(v)
                end
            end
            if ui then
                pcall(function()
                    ui:notify({ title = "Rare Spawn", text = tier .. " " .. shown, duration = 4 })
                end)
            end
            say("rare spawn: " .. tier .. " " .. shown)
        end))
    end
    local sleighIntro = remote("SleighRunIntro")
    if sleighIntro and sleighIntro:IsA("RemoteEvent") then
        conn(sleighIntro.OnClientEvent:Connect(function()
            if alive() and state.cfg.skipCutscene then
                pcall(fireGuarded, sleighIntro, "claim", "Slope")
            end
        end))
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if pg then
        conn(pg.ChildAdded:Connect(function(ch)
            if not alive() then
                return
            end
            if state.cfg.skipCutscene and ch.Name == "BoostIntro" and ch:IsA("ScreenGui") then
                if state.boostIntroOrig == nil then
                    state.boostIntroOrig = ch.Enabled
                end
                pcall(function()
                    ch.Enabled = false
                end)
            elseif state.cfg.autoFreeClaims and ch.Name == "OfflineHud" then
                task.delay(0.3, function()
                    if alive() then
                        pcall(claimOfflineEarnings)
                    end
                end)
            end
        end))
    end
end

state.unload = function()
    if state.dead then
        return
    end
    state.dead = true
    pcall(function()
        state.cfg.skipCutscene = false
        applySkipCutscene()
    end)
    pcall(function()
        if state.petVisOrig then
            local showOthers, showMine = state.petVisOrig.ShowOtherPets, state.petVisOrig.ShowMyPets
            state.cfg.hideOtherPets, state.cfg.hideMyPets = not showOthers, not showMine
            applyPetVisibility()
            -- Restore local attributes if a stealth gate blocked the remote.
            pcall(function()
                lp:SetAttribute("ShowOtherPets", showOthers)
                lp:SetAttribute("ShowMyPets", showMine)
            end)
        end
    end)
    pcall(espClearAll)
    pcall(function()
        state.cfg.noFog, state.cfg.fullbright = false, false
        applyLighting()
    end)
    pcall(function()
        state.cfg.fovOn = false
        applyFov()
    end)
    pcall(function()
        state.cfg.speedOn = false
        applySpeed()
    end)
    for _, c in ipairs(state.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    state.conns = {}
    if ui and ui.unload then
        pcall(function()
            ui:unload()
        end)
    end
end

state.api = {
    syncMaxScope = syncMaxScope,
    shootOneAnimal = shootOneAnimal,
    shootOneFlyer = shootOneFlyer,
    equipBestPets = equipBestPets,
    sellAllAnimals = sellAllAnimals,
    tryUpgradeGun = tryUpgradeGun,
    tryUpgradeFarm = tryUpgradeFarm,
    tryUpgradeAfk = tryUpgradeAfk,
    claimFreeChest = claimFreeChest,
    claimChristmasPass = claimChristmasPass,
    claimTrailsAndEvents = claimTrailsAndEvents,
    claimOfflineEarnings = claimOfflineEarnings,
    tryJoinSleighRun = tryJoinSleighRun,
    tryRareInterrupt = tryRareInterrupt,
    tryFrostMachine = tryFrostMachine,
    redeemCode = redeemCode,
    tpMyFarm = tpMyFarm,
    tpAfkStation = tpAfkStation,
    tpShootingLine = tpShootingLine,
    tpFrostMachine = tpFrostMachine,
    saveConfig = saveConfig,
    loadConfig = loadConfig,
    stealthTelemetry = function()
        local s = state.stealth
        return {
            enabled = stealthEnabled(),
            breaks = s.breaks,
            blocked = s.blocked,
            backoffUntil = s.backoffUntil,
            breakUntil = s.breakUntil,
            tokensGlobal = s.tokensGlobal,
            tokensShot = s.tokensShot,
            tokensUtil = s.tokensUtil,
            tokensClaim = s.tokensClaim,
        }
    end,
    unload = state.unload,
}

pcall(loadConfig)
pcall(applySkipCutscene)
pcall(applyPetVisibility)
pcall(watchAfkBoost)
pcall(watchGameEvents)
say("hub ready " .. tostring(state.version) .. " (gen " .. tostring(myGen) .. ")")
return { version = state.version, unload = state.unload }
