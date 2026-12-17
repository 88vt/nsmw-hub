-- NSMW · Snipe For Animals v2.0
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService  = game:GetService("UserInputService")
local Lighting          = game:GetService("Lighting")
local HttpService       = game:GetService("HttpService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then return "NSMW SNIPE ANIMALS: no LocalPlayer" end

local G = getgenv()
if G.NSMW_SNIPE and type(G.NSMW_SNIPE.unload) == "function" then
    pcall(G.NSMW_SNIPE.unload)
end

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
local Shared  = ReplicatedStorage:WaitForChild("Shared", 15)

local function safeReq(parent, name)
    local m = parent and parent:FindFirstChild(name)
    if not m then return nil end
    local ok, mod = pcall(require, m)
    return ok and mod or nil
end

local GunShop    = safeReq(Shared, "GunShop")
local FarmMod    = safeReq(Shared, "Farm")
local AfkMod     = safeReq(Shared, "AfkStation")
local ScopeReach = safeReq(Shared, "ScopeReach")
local EggsMod    = safeReq(Shared, "Eggs")
local HerdMod    = safeReq(Shared, "Herd")
local FormatMod  = safeReq(Shared, "Format")
local PassMod    = safeReq(Shared, "ChristmasPass")
local IndexMod   = safeReq(Shared, "AnimalIndex")
local SleighFlow = safeReq(
    Shared and Shared:FindFirstChild("Events") and Shared.Events:FindFirstChild("SleighRun"),
    "Flow"
)

local S = {
    version = "snipeanimals-2.1",
    gen = ((G.NSMW_SNIPE and G.NSMW_SNIPE.gen) or 0) + 1,
    dead = false,
    conns = {},
    loops = {},
    windowVisible = true,
    uiChk = {},
    shotSeq = 0,
    shotsFired = 0,
    kills = 0,
    refused = 0,
    lastRefuse = "-",
    flyersHit = 0,
    boostClicks = 0,
    boostSeq = 0,
    passClaimed = 0,
    trailsClaimed = 0,
    rareSniped = 0,
    clickedTaps = setmetatable({}, { __mode = "k" }),
    nextShotAt = 0,
    shotLock = {},
    cfg = {
        fullAutoFarm = false,
        cycleMode = true,
        autoAfkBoost = true,
        rareInterrupt = false,
        rareMinRank = 8, -- 5=Leg, 6=Mythic, 7=Humanoid, 8=Secret, 9=Ancient, 10=Divine+
        snipeSecs = 25,
        trainSecs = 25,
        autoSnipe = false,
        autoMaxScope = true,
        autoGoLine = true,
        snipeInterval = 0.36,
        snipeMode = "Best", -- "Best" | "Rarest" | "Farthest"
        minStage = 1,
        luckySnipe = false,
        autoFlyers = false,
        autoEquipBest = false,
        autoSellAll = false,
        sellEvery = 15,
        autoBuyGun = false,
        autoUpgFarm = false,
        autoUpgAfk = false,
        autoFrost = false,
        autoChristmasPass = true,
        autoClaimTrails = true,
        autoSleighRun = false,
        espAnimals = false,
        espInRangeOnly = true,
        espRareOnly = false,
        skipCutscene = true,
        hideOtherPets = false,
        hideMyPets = false,
        noFog = false,
        fullbright = false,
        fovOn = false,
        fovVal = 85,
        speedOn = false,
        speedVal = 30,
        antiAfk = true,
    },
    espGui = nil,
    espEntries = {},
    shotCutsceneMod = nil,
    origCutscenePlay = nil,
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    fovOrig = nil,
    speedOrig = nil,
    lastSellAt = 0,
    lastEquipAt = 0,
    lastUpgAt = 0,
    lastFrostAt = 0,
    lastPassAt = 0,
    lastEventAt = 0,
    lastSleighAt = 0,
    lastRareInterruptAt = 0,
    eventClaimedDone = false,
    petVisOrig = nil,
    lastScopeSyncAt = 0,
    cyclePhase = "Snipe",
    cycleSwitchAt = 0,
    lastTargetName = "-",
    inRangeCount = 0,
    totalHerdCount = 0,
}
G.NSMW_SNIPE = S
local MYGEN = S.gen

local function say(msg, kind)
    print((kind == "warn" and "[snipe:warn] " or "[snipe] ") .. tostring(msg))
end

local function alive()
    return not S.dead and S.gen == MYGEN
end

local function conn(c)
    S.conns[#S.conns + 1] = c
    return c
end

local function loop(fn)
    local t = task.spawn(fn)
    S.loops[#S.loops + 1] = t
    return t
end

local function fmtNum(n)
    n = tonumber(n) or 0
    if FormatMod and type(FormatMod.short) == "function" then
        local ok, s = pcall(FormatMod.short, n)
        if ok and type(s) == "string" then return s end
    end
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

local function myRoot()
    local c = LP.Character
    return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil
end

local function partOf(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return inst:FindFirstChildWhichIsA("BasePart", true)
end

-- Hook HerdKill & HerdRefused for real telemetry & zero-spam KillLock sync
if Remotes then
    local hk = Remotes:FindFirstChild("HerdKill")
    if hk and hk:IsA("RemoteEvent") then
        conn(hk.OnClientEvent:Connect(function(hid, shooterId, _animal, scale, mut, mystery, _a7, _a8, _a9, seen)
            if not alive() or shooterId ~= LP.UserId then return end
            S.kills = S.kills + 1
            if hid ~= nil then S.shotLock[hid] = nil end
            local kl = (HerdMod and tonumber(HerdMod.KillLock)) or 4.0
            if HerdMod and type(HerdMod.killLockFor) == "function" then
                local okK, v = pcall(
                    HerdMod.killLockFor,
                    false,
                    0,
                    mystery == true,
                    tonumber(scale) or 1,
                    type(mut) == "string" and mut or nil,
                    seen == true
                )
                if okK and type(v) == "number" and v > kl then kl = v end
            end
            S.nextShotAt = math.max(S.nextShotAt, os.clock() + kl + 0.15)
        end))
    end
    local hr = Remotes:FindFirstChild("HerdRefused")
    if hr and hr:IsA("RemoteEvent") then
        conn(hr.OnClientEvent:Connect(function(hid, reason)
            if not alive() then return end
            local r = tostring(reason or "refused")
            S.refused = S.refused + 1
            S.lastRefuse = r
            if r == "Wait" then
                if hid ~= nil then S.shotLock[hid] = nil end
                S.nextShotAt = math.max(S.nextShotAt, os.clock() + 1.6)
            elseif r == "Line" and S.cfg.autoGoLine then
                if hid ~= nil then S.shotLock[hid] = nil end
                S.nextShotAt = math.max(S.nextShotAt, os.clock() + 0.5)
            end
        end))
    end
end

-- ── Range, ScopeUse, Shooting Line & Smart Target Selection ──────────────────

local function animalMeta(name)
    local stage, tier, rank = 1, "Common", 1
    if EggsMod then
        if type(EggsMod.stageOf) == "function" then
            local ok, v = pcall(EggsMod.stageOf, name)
            if ok and type(v) == "number" then stage = v end
        end
        if type(EggsMod.tierOf) == "function" then
            local ok, v = pcall(EggsMod.tierOf, name)
            if ok and v ~= nil then tier = tostring(v) end
        end
        if type(EggsMod.TierRank) == "table" and EggsMod.TierRank[tier] then
            rank = tonumber(EggsMod.TierRank[tier]) or 1
        end
    end
    return stage, tier, rank
end

local function syncMaxScope()
    local use = tonumber(LP:GetAttribute("ScopeUse")) or 1
    if use < 0.999 and (os.clock() - S.lastScopeSyncAt) >= 0.4 then
        local rem = Remotes and Remotes:FindFirstChild("ScopeUse")
        if rem then
            S.lastScopeSyncAt = os.clock()
            pcall(function() rem:FireServer(1) end)
            return true
        end
    end
    return false
end

local function findMyFarmPos()
    local farms = workspace:FindFirstChild("Farms")
    if farms then
        for _, ch in ipairs(farms:GetChildren()) do
            if ch:GetAttribute("Owner") == LP.UserId then
                local area = ch:GetAttribute("Area")
                if typeof(area) == "CFrame" then return area.Position end
                local p = partOf(ch)
                if p then return p.Position end
            end
        end
    end
    local drop = LP:GetAttribute("PetDrop")
    if typeof(drop) == "Vector3" then return drop end
    return nil
end

local function findMyAfkPos()
    local st = workspace:FindFirstChild("AfkStations")
    if not st then return nil end
    local mine = st:FindFirstChild(tostring(LP.UserId))
    if not mine then
        for _, ch in ipairs(st:GetChildren()) do
            if ch:GetAttribute("Owner") == LP.UserId then mine = ch; break end
        end
    end
    if not mine then return nil end
    local orig = mine:GetAttribute("Origin")
    if typeof(orig) == "CFrame" then return orig.Position end
    local p = partOf(mine)
    return p and p.Position or nil
end

local function getScopeLinePos()
    local basePos = nil
    local basePart = nil
    if ScopeReach and type(ScopeReach.lines) == "function" then
        local ok, lines = pcall(ScopeReach.lines)
        if ok and type(lines) == "table" and lines[1] then
            basePart = lines[1]
            if ScopeReach.lineOf then
                local okL, pos = pcall(ScopeReach.lineOf, basePart)
                if okL and typeof(pos) == "Vector3" then basePos = pos end
            end
            if not basePos and basePart then basePos = basePart.Position end
        end
    end
    if not basePos then
        local rw = workspace:FindFirstChild("ReachWall")
        basePart = partOf(rw)
        basePos = basePart and basePart.Position or Vector3.new(0, 4, 0)
    end
    local farmPos = findMyFarmPos()
    if farmPos and basePart and basePart:IsA("BasePart") and basePart.Size.X > 40 then
        local half = basePart.Size.X * 0.45
        local cx = math.clamp(farmPos.X, basePart.Position.X - half, basePart.Position.X + half)
        return Vector3.new(cx, basePos.Y, basePos.Z)
    end
    return basePos
end

local function ensureOnShootingLine()
    if LP:GetAttribute("OnScopeLine") == true then return true end
    local r = myRoot()
    if not r then return false end
    local pos = getScopeLinePos()
    pcall(function() r.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) end)
    return true
end

local function canShootZ(z)
    if ScopeReach and type(ScopeReach.canShoot) == "function" then
        local ok, res = pcall(ScopeReach.canShoot, LP, z)
        if ok then return res == true end
    end
    return true
end

local function pickHerdTarget()
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then
        S.inRangeCount, S.totalHerdCount = 0, 0
        return nil
    end
    local now = os.clock()
    local lockDur = (HerdMod and tonumber(HerdMod.KillLock)) or 3.5
    local best, bestScore, bestPos, bestInfo = nil, -1, nil, nil
    local total, inRange = 0, 0

    for _, m in ipairs(hv:GetChildren()) do
        total = total + 1
        local hid = m:GetAttribute("HerdId")
        local p = partOf(m)
        if hid ~= nil and p then
            local pos = p.Position
            if canShootZ(pos.Z) then
                inRange = inRange + 1
                local lockedAt = S.shotLock[hid]
                if not lockedAt or (now - lockedAt) >= lockDur then
                    local stage, tier, rank = animalMeta(m.Name)
                    if stage >= S.cfg.minStage then
                        local dist = math.abs(pos.Z)
                        local stud = tonumber(m:GetAttribute("Stud")) or 1
                        local score
                        if S.cfg.snipeMode == "Rarest" then
                            score = rank * 10000 + stage * 500 + dist
                        elseif S.cfg.snipeMode == "Farthest" then
                            score = dist * 10 + stage * 100 + rank * 50
                        else
                            -- Best: highest unlocked stage first, then rarity tier, then size/distance
                            score = stage * 5000 + rank * 1200 + dist + stud * 50
                        end
                        if score > bestScore then
                            best, bestScore, bestPos = m, score, pos
                            bestInfo = { stage = stage, tier = tier, rank = rank }
                        end
                    end
                end
            end
        end
    end

    -- Prune expired shotLock entries
    for hid, t in pairs(S.shotLock) do
        if (now - t) >= lockDur then S.shotLock[hid] = nil end
    end
    S.inRangeCount = inRange
    S.totalHerdCount = total
    return best, bestPos, bestInfo
end

local function shootOneAnimal()
    local rem = Remotes and Remotes:FindFirstChild("HerdShoot")
    if not rem then return false, "HerdShoot missing" end

    if S.cfg.autoMaxScope then syncMaxScope() end
    if S.cfg.autoGoLine and LP:GetAttribute("OnScopeLine") ~= true then
        ensureOnShootingLine()
    end

    local target, pos, info = pickHerdTarget()
    if not target then return false, "no target in range (" .. tostring(S.inRangeCount) .. "/" .. tostring(S.totalHerdCount) .. ")" end
    local hid = target:GetAttribute("HerdId")
    if hid == nil then return false, "no HerdId" end

    S.shotLock[hid] = os.clock()
    S.shotSeq = S.shotSeq + 1
    local fx = Remotes:FindFirstChild("ShotFx")
    if fx and pos then pcall(function() fx:FireServer(pos) end) end
    pcall(function() rem:FireServer(hid, S.cfg.luckySnipe and true or false, S.shotSeq) end)
    S.shotsFired = S.shotsFired + 1
    S.lastTargetName = string.format("%s [%s · S%d]", target.Name, info and info.tier or "?", info and info.stage or 1)
    return true, S.lastTargetName
end

local function shootOneFlyer()
    local rem = Remotes and Remotes:FindFirstChild("ShotTarget")
    if not rem then return false end
    if S.cfg.autoMaxScope then syncMaxScope() end
    local tagged = CollectionService:GetTagged("ShotTarget")
    for _, part in ipairs(tagged) do
        if part and part.Parent and part:IsA("BasePart") then
            local pos = part.Position
            if canShootZ(pos.Z) then
                local fx = Remotes:FindFirstChild("ShotFx")
                if fx then pcall(function() fx:FireServer(pos) end) end
                pcall(function() rem:FireServer(part, pos) end)
                S.flyersHit = S.flyersHit + 1
                return true
            end
        end
    end
    return false
end

-- ── Pets, Upgrades & Rewards ──────────────────────────────────────────────────

local function equipBestPets()
    local rem = Remotes and Remotes:FindFirstChild("EggAction")
    if not rem then return false, "EggAction missing" end
    pcall(function() rem:FireServer("EquipBest") end)
    return true, "equipped best pets"
end

local function sellAllAnimals()
    local rem = Remotes and Remotes:FindFirstChild("EggAction")
    if not rem then return false, "EggAction missing" end
    pcall(function() rem:FireServer("EquipBest") end)
    task.wait(0.15)
    pcall(function() rem:FireServer("SellAll") end)
    return true, "sold all unequipped animals"
end

local function tryUpgradeGun()
    if not (GunShop and type(GunShop.Guns) == "table" and Remotes) then return false, "GunShop unavailable" end
    local money = tonumber(LP:GetAttribute("Money")) or 0
    local curGun = tonumber(LP:GetAttribute("GunId")) or 1
    local okO, owned = pcall(GunShop.owned, LP)
    owned = (okO and type(owned) == "table") and owned or {}

    local bestOwned = curGun
    local bestBuy = nil
    for _, g in ipairs(GunShop.Guns) do
        if type(g) == "table" and type(g.Id) == "number" then
            if owned[g.Id] then
                if g.Id > bestOwned then bestOwned = g.Id end
            else
                local okP, price = pcall(GunShop.price, LP, g)
                if okP and type(price) == "number" and price > 0 and money >= price then
                    if not bestBuy or g.Id > bestBuy.Id then bestBuy = g end
                end
            end
        end
    end

    if bestBuy then
        local buyRem = Remotes:FindFirstChild("GunShopBuy")
        if buyRem then
            pcall(function() buyRem:FireServer(bestBuy.Id) end)
            say("bought gun #" .. tostring(bestBuy.Id))
            return true, "bought gun #" .. tostring(bestBuy.Id)
        end
    elseif bestOwned > curGun then
        local eqRem = Remotes:FindFirstChild("GunShopEquip")
        if eqRem then
            pcall(function() eqRem:FireServer(bestOwned) end)
            return true, "equipped gun #" .. tostring(bestOwned)
        end
    end
    return false, "no affordable gun"
end

local function tryUpgradeFarm()
    local rem = Remotes and Remotes:FindFirstChild("FarmUpgrade")
    if not rem then return false, "FarmUpgrade missing" end
    local lvl = tonumber(LP:GetAttribute("FarmLevel")) or 1
    local money = tonumber(LP:GetAttribute("Money")) or 0
    local prices = FarmMod and FarmMod.Prices
    local cost = prices and prices[lvl + 1]
    if not prices then return false, "Farm config missing" end
    if type(cost) ~= "number" then return false, "max farm level" end
    if money < cost then return false, "need $" .. fmtNum(cost) end
    pcall(function() rem:FireServer() end)
    return true, "farm upgrade sent"
end

local function tryUpgradeAfk()
    local rem = Remotes and Remotes:FindFirstChild("AfkUpgrade")
    if not rem then return false, "AfkUpgrade missing" end
    if not AfkMod then return false, "AFK config missing" end
    local lvl = tonumber(LP:GetAttribute("AfkTargetLevel")) or 1
    local money = tonumber(LP:GetAttribute("Money")) or 0
    local nextLvl = nil
    if type(AfkMod.after) == "function" then
        local ok, v = pcall(AfkMod.after, lvl)
        if ok and type(v) == "table" then nextLvl = v end
    elseif type(AfkMod.Levels) == "table" then
        nextLvl = AfkMod.Levels[lvl + 1]
    end
    if not nextLvl then return false, "max AFK level" end
    local cost = tonumber(nextLvl.Price)
    if type(cost) ~= "number" then return false, "AFK price unknown" end
    if money < cost then return false, "need $" .. fmtNum(cost) end
    pcall(function() rem:FireServer() end)
    return true, "AFK upgrade sent"
end

local function claimFreeChest()
    if LP:GetAttribute("FreeChestClaimed") == true then return false, "already claimed" end
    local rem = Remotes and Remotes:FindFirstChild("FreeChestClaim")
    if not rem then return false, "FreeChestClaim missing" end
    pcall(function() rem:FireServer() end)
    return true, "free chest claim sent"
end

local function tryFrostMachine()
    local fr = ReplicatedStorage:FindFirstChild("FrostWeatherRemotes")
    if not fr then return false, "FrostWeatherRemotes missing" end
    local did = false
    local cl = fr:FindFirstChild("Claim")
    if cl and cl:IsA("RemoteFunction") then
        local ok = pcall(function() return cl:InvokeServer() end)
        if ok then did = true end
    end
    local tr = fr:FindFirstChild("Try")
    if tr and tr:IsA("RemoteFunction") and (tonumber(LP:GetAttribute("FrostShards")) or 0) > 0 then
        local ok = pcall(function() return tr:InvokeServer() end)
        if ok then did = true end
    end
    return did, did and "frost machine invoked" or "nothing to claim/try"
end

local function redeemCode(raw)
    local code = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if code == "" then return false, "enter a code" end
    local rem = Remotes and Remotes:FindFirstChild("RedeemCode")
    if not rem then return false, "RedeemCode missing" end
    local ok, res = pcall(function() return rem:InvokeServer(code) end)
    return ok, ok and tostring(res or ("sent " .. code)) or tostring(res)
end

local function claimChristmasPass()
    local rem = Remotes and Remotes:FindFirstChild("ChristmasPass")
    if not rem then return false, "ChristmasPass remote missing" end
    local raw = LP:GetAttribute("ChristmasPass")
    if type(raw) ~= "string" or raw == "" then return false, "no pass data" end
    local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not okD or type(data) ~= "table" then return false, "invalid pass json" end

    local count = 0
    local function claimSlots(slots, mode)
        if type(slots) ~= "table" then return end
        for i, sl in ipairs(slots) do
            if type(sl) == "table" and not sl.Claimed and (tonumber(sl.Got) or 0) >= (tonumber(sl.Goal) or 1) then
                pcall(function() rem:FireServer(mode, i) end)
                count = count + 1
            end
        end
    end
    claimSlots(data.Slots, "Quest")
    if type(data.Daily) == "table" then claimSlots(data.Daily.Slots, "Daily") end

    if PassMod and type(PassMod.tier) == "function" then
        local okT, maxTier = pcall(PassMod.tier, tonumber(data.XP) or 0)
        maxTier = okT and tonumber(maxTier) or 0
        local freeBits = type(data.Free) == "string" and data.Free or ""
        local premBits = type(data.Premium) == "string" and data.Premium or ""
        local hasPrem = type(PassMod.hasPremium) == "function" and select(2, pcall(PassMod.hasPremium, LP)) == true
        for t = 1, maxTier do
            if string.sub(freeBits, t, t) ~= "1" then
                pcall(function() rem:FireServer("Tier", "Free", t) end)
                count = count + 1
            end
            if hasPrem and string.sub(premBits, t, t) ~= "1" then
                pcall(function() rem:FireServer("Tier", "Premium", t) end)
                count = count + 1
            end
        end
    end

    if count > 0 then S.passClaimed = S.passClaimed + count end
    return count > 0, count > 0 and ("claimed " .. tostring(count) .. " pass rewards") or "no pass rewards ready"
end

local function claimTrailsAndEvents()
    local count = 0
    local ctRem = Remotes and Remotes:FindFirstChild("ClaimTrail")
    if ctRem and IndexMod and type(IndexMod.claimable) == "function" then
        local okC, list = pcall(IndexMod.claimable, LP)
        if okC and type(list) == "table" then
            for stageName, canClaim in pairs(list) do
                if canClaim then
                    pcall(function() ctRem:FireServer(stageName) end)
                    count = count + 1
                    S.trailsClaimed = S.trailsClaimed + 1
                end
            end
        end
    end
    if not S.eventClaimedDone and LP:GetAttribute("EventRsvpReady") == true then
        local evRem = Remotes and Remotes:FindFirstChild("EventClaim")
        if evRem and evRem:IsA("RemoteFunction") then
            S.eventClaimedDone = true
            local okE, res = pcall(function() return evRem:InvokeServer() end)
            if okE and res then count = count + 1 end
        end
    end
    return count > 0, count > 0 and ("claimed " .. tostring(count) .. " trail/event rewards") or "nothing to claim"
end

local function claimOfflineEarnings()
    local rem = Remotes and Remotes:FindFirstChild("OfflineEarnings")
    if not rem then return false, "OfflineEarnings missing" end
    pcall(function() rem:FireServer("claim") end)
    return true, "offline earnings claim sent"
end

local function tryJoinSleighRun()
    local rem = Remotes and Remotes:FindFirstChild("SleighRunJoin")
    if not (rem and rem:IsA("RemoteFunction")) then return false, "SleighRunJoin missing" end
    if SleighFlow and type(SleighFlow.state) == "function" then
        local okS, st = pcall(SleighFlow.state)
        local now = workspace:GetServerTimeNow()
        if okS and type(st) == "table" and type(st.At) == "number" and type(st.End) == "number" then
            if now >= st.At and now < st.End and S.lastSleighAt ~= st.At then
                S.lastSleighAt = st.At
                local okJ, res = pcall(function() return rem:InvokeServer() end)
                return okJ and res ~= false, okJ and ("Sleigh Run: " .. tostring(res or "joined")) or tostring(res)
            end
            return false, "Sleigh Run portal closed"
        end
    end
    return false, "Sleigh Run state unavailable"
end

local function getDiceSummary()
    local g = tonumber(LP:GetAttribute("OwnedGoldDice")) or 0
    local r = tonumber(LP:GetAttribute("OwnedRainbowDice")) or 0
    local v = tonumber(LP:GetAttribute("OwnedVoidDice")) or 0
    local x = tonumber(LP:GetAttribute("OwnedGlitchDice")) or 0
    return string.format("G:%d R:%d V:%d X:%d", g, r, v, x)
end

local function applyPetVisibility()
    local rem = Remotes and Remotes:FindFirstChild("SetPetVisibility")
    if not S.petVisOrig then
        S.petVisOrig = {
            ShowOtherPets = LP:GetAttribute("ShowOtherPets") ~= false,
            ShowMyPets = LP:GetAttribute("ShowMyPets") ~= false,
        }
    end
    local wantOther = not S.cfg.hideOtherPets
    local wantMy = not S.cfg.hideMyPets
    if (LP:GetAttribute("ShowOtherPets") ~= false) ~= wantOther then
        pcall(function() LP:SetAttribute("ShowOtherPets", wantOther) end)
        if rem then pcall(function() rem:FireServer("ShowOtherPets", wantOther) end) end
    end
    if (LP:GetAttribute("ShowMyPets") ~= false) ~= wantMy then
        pcall(function() LP:SetAttribute("ShowMyPets", wantMy) end)
        if rem then pcall(function() rem:FireServer("ShowMyPets", wantMy) end) end
    end
end

-- ── Quick Teleports ───────────────────────────────────────────────────────────

local function tpPos(pos, label)
    local r = myRoot()
    if not r then return false, "no character" end
    pcall(function() r.CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0)) end)
    return true, "teleported to " .. label
end

local function tpMyFarm()
    local pos = findMyFarmPos()
    if pos then return tpPos(pos, "My Farm") end
    return false, "My Farm not found"
end

local function tpAfkStation()
    local pos = findMyAfkPos()
    if pos then return tpPos(pos, "My AFK Station") end
    return false, "My AFK Station not found"
end

local function tpShootingLine()
    return tpPos(getScopeLinePos(), "Shooting Line")
end

local function tpFrostMachine()
    local fm = workspace:FindFirstChild("FrostWeatherMachine")
    local p = partOf(fm)
    return p and tpPos(p.Position, "Frost Machine") or false, "Frost Machine not found"
end

local function tryRareInterrupt()
    if not (S.cfg.rareInterrupt and LP:GetAttribute("AfkTraining") == true) then return false end
    local now = os.clock()
    if now < S.nextShotAt or (now - S.lastRareInterruptAt) < 12 then return false end
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then return false end
    local bestM, bestRank, bestHid = nil, -1, nil
    local lockDur = (HerdMod and tonumber(HerdMod.KillLock)) or 4.0
    for _, m in ipairs(hv:GetChildren()) do
        local hid = m:GetAttribute("HerdId")
        local p = partOf(m)
        if hid ~= nil and p and canShootZ(p.Position.Z) then
            local lockAt = S.shotLock[hid]
            if not lockAt or (now - lockAt) >= lockDur then
                local _, _, rank = animalMeta(m.Name)
                if rank >= S.cfg.rareMinRank and rank > bestRank then
                    bestRank, bestM, bestHid = rank, m, hid
                end
            end
        end
    end
    if not bestM then return false end
    local rem = Remotes and Remotes:FindFirstChild("HerdShoot")
    if not rem then return false end
    S.lastRareInterruptAt = now
    say("rare interrupt: sniping " .. bestM.Name .. " (rank " .. tostring(bestRank) .. ")")
    tpShootingLine()
    if S.cfg.autoMaxScope then syncMaxScope() end
    task.wait(0.20)
    S.shotSeq = S.shotSeq + 1
    S.shotLock[bestHid] = os.clock()
    pcall(function() rem:FireServer(bestHid, S.cfg.luckySnipe == true, S.shotSeq) end)
    S.shotsFired = S.shotsFired + 1
    S.rareSniped = S.rareSniped + 1
    S.nextShotAt = math.max(S.nextShotAt, os.clock() + 4.5)
    task.wait(0.35)
    if not S.cfg.autoSnipe then tpAfkStation() end
    return true
end

-- ── Animal ESP (No extra HUD clutter!) ───────────────────────────────────────

local TIER_COLS = {
    [1] = Color3.fromRGB(185, 225, 190),
    [2] = Color3.fromRGB(115, 215, 255),
    [3] = Color3.fromRGB(185, 130, 255),
    [4] = Color3.fromRGB(255, 195, 70),
    [5] = Color3.fromRGB(255, 85, 100),
}

local function espDrop(key)
    local e = S.espEntries[key]
    if not e then return end
    S.espEntries[key] = nil
    pcall(function() if e.bb then e.bb:Destroy() end end)
end

local function espClearAll()
    for k in pairs(S.espEntries) do espDrop(k) end
    if S.espGui then pcall(function() S.espGui:Destroy() end); S.espGui = nil end
end

local function stepEsp()
    if not S.cfg.espAnimals then
        if S.espGui then espClearAll() end
        return
    end
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    if not (S.espGui and S.espGui.Parent == pg) then
        if S.espGui then pcall(function() S.espGui:Destroy() end) end
        local sg = Instance.new("ScreenGui")
        sg.Name = "NSMW_SnipeESP"
        sg.ResetOnSpawn = false
        sg.IgnoreGuiInset = true
        sg.Parent = pg
        S.espGui = sg
    end

    local hv = workspace:FindFirstChild("HerdView")
    local r = myRoot()
    local myP = r and r.Position or Vector3.new()
    local keep = {}
    if hv then
        for _, m in ipairs(hv:GetChildren()) do
            local p = partOf(m)
            if p then
                local inRng = canShootZ(p.Position.Z)
                local stage, tier, rank = animalMeta(m.Name)
                local show = (not S.cfg.espInRangeOnly or inRng) and (not S.cfg.espRareOnly or rank >= 3)
                if show then
                    keep[m] = true
                    local dist = math.floor((p.Position - myP).Magnitude + 0.5)
                    local txt = string.format("%s [%s · S%d] %dm", m.Name, tier, stage, dist)
                    local col = TIER_COLS[math.clamp(rank, 1, 5)] or TIER_COLS[1]
                    local e = S.espEntries[m]
                    if not e or not e.bb or not e.bb.Parent then
                        espDrop(m)
                        local bb = Instance.new("BillboardGui")
                        bb.Name = "NSMW_AnimalTag"
                        bb.AlwaysOnTop = true
                        bb.Size = UDim2.fromOffset(210, 26)
                        bb.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
                        bb.Adornee = p
                        bb.Parent = pg
                        local lb = Instance.new("TextLabel")
                        lb.Size = UDim2.fromScale(1, 1)
                        lb.BackgroundTransparency = 1
                        lb.Font = Enum.Font.GothamBold
                        lb.TextSize = 12
                        lb.TextStrokeColor3 = Color3.new(0, 0, 0)
                        lb.TextStrokeTransparency = 0.25
                        lb.Parent = bb
                        e = { bb = bb, lbl = lb, txt = "", col = nil }
                        S.espEntries[m] = e
                    end
                    if e.txt ~= txt then e.txt = txt; e.lbl.Text = txt end
                    if e.col ~= col then e.col = col; e.lbl.TextColor3 = col end
                end
            end
        end
    end
    for k in pairs(S.espEntries) do
        if not keep[k] or not k.Parent then espDrop(k) end
    end
end

-- ── Visuals & Movement ────────────────────────────────────────────────────────

local function clickAfkTap(tap)
    if not alive() or not S.cfg.autoAfkBoost then return end
    if not tap or tap.Name ~= "Tap" or S.clickedTaps[tap] then return end
    S.clickedTaps[tap] = true
    task.spawn(function()
        task.wait(0.04)
        if not alive() or not S.cfg.autoAfkBoost or not tap.Parent then return end
        local btn = tap:IsA("GuiButton") and tap or tap:FindFirstChildWhichIsA("GuiButton", true)
        if not btn or not btn.Parent then return end
        if type(firesignal) == "function" then
            local ok = pcall(firesignal, btn.Activated)
            if ok then
                S.boostClicks = S.boostClicks + 1
                return
            end
        end
        local r = Remotes and Remotes:FindFirstChild("AfkBoost")
        if r and r:IsA("RemoteEvent") then
            S.boostSeq = S.boostSeq + 1
            pcall(function() r:FireServer(S.boostSeq) end)
            S.boostClicks = S.boostClicks + 1
        end
    end)
end

local function scanExistingAfkTaps()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    local gui = pg and pg:FindFirstChild("AfkStation")
    if not gui then return end
    for _, ch in ipairs(gui:GetChildren()) do
        if ch.Name == "Tap" then clickAfkTap(ch) end
    end
end

local function watchAfkBoost()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local hookedGui = nil
    local function hookGui(g)
        if not g or g == hookedGui then return end
        hookedGui = g
        conn(g.ChildAdded:Connect(function(ch)
            if ch.Name == "Tap" then clickAfkTap(ch) end
        end))
        scanExistingAfkTaps()
    end
    local existing = pg:FindFirstChild("AfkStation")
    if existing then hookGui(existing) end
    conn(pg.ChildAdded:Connect(function(ch)
        if ch.Name == "AfkStation" then hookGui(ch) end
    end))
end

local function applySkipCutscene()
    if not S.shotCutsceneMod then
        local ps = LP:FindFirstChild("PlayerScripts")
        local cl = ps and ps:FindFirstChild("Client")
        local sc = cl and cl:FindFirstChild("ShotCutscene")
        if sc then
            local ok, mod = pcall(require, sc)
            if ok and type(mod) == "table" then S.shotCutsceneMod = mod end
        end
    end
    local mod = S.shotCutsceneMod
    if not mod or type(mod.play) ~= "function" then return end
    if S.cfg.skipCutscene then
        if not S.origCutscenePlay then S.origCutscenePlay = mod.play end
        mod.play = function(cfg)
            if type(cfg) == "table" and typeof(cfg.model) == "Instance" then
                pcall(function() cfg.model:Destroy() end)
            end
            return false
        end
    elseif S.origCutscenePlay then
        mod.play = S.origCutscenePlay
        S.origCutscenePlay = nil
    end
end

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness, Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient, GlobalShadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.2
            Lighting.Ambient = Color3.fromRGB(175, 175, 175)
            Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
            Lighting.GlobalShadows = false
        end)
    elseif S.fbOrig then
        local o = S.fbOrig; S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness; Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient; Lighting.GlobalShadows = o.GlobalShadows
        end)
    end

    if S.cfg.noFog then
        if not S.fogOrig then S.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart } end
        pcall(function() Lighting.FogEnd = 100000; Lighting.FogStart = 0 end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not S.atmOrig[d] then S.atmOrig[d] = { Density = d.Density, Haze = d.Haze } end
                pcall(function() d.Density = 0; d.Haze = 0 end)
            end
        end
    else
        if S.fogOrig then
            local o = S.fogOrig; S.fogOrig = nil
            pcall(function() Lighting.FogEnd = o.FogEnd; Lighting.FogStart = o.FogStart end)
        end
        for a, o in pairs(S.atmOrig) do
            if a and a.Parent then pcall(function() a.Density = o.Density; a.Haze = o.Haze end) end
        end
        S.atmOrig = {}
    end
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if not cam then return end
    if S.cfg.fovOn then
        if S.fovOrig == nil then S.fovOrig = cam.FieldOfView end
        pcall(function() cam.FieldOfView = S.cfg.fovVal end)
    elseif S.fovOrig ~= nil then
        local o = S.fovOrig; S.fovOrig = nil
        pcall(function() cam.FieldOfView = o end)
    end
end

local function applySpeed()
    local c = LP.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not h then return end
    if S.cfg.speedOn then
        if S.speedOrig == nil then S.speedOrig = h.WalkSpeed end
        if math.abs(h.WalkSpeed - S.cfg.speedVal) > 0.2 then
            pcall(function() h.WalkSpeed = S.cfg.speedVal end)
        end
    elseif S.speedOrig ~= nil then
        local o = S.speedOrig; S.speedOrig = nil
        pcall(function() h.WalkSpeed = o end)
    end
end

-- ── Config Persistence ────────────────────────────────────────────────────────

local CFG_FILE = "nsmw_snipeanimals.json"
local syncUiFromCfg

local function saveConfig()
    if type(writefile) ~= "function" then return false, "writefile unavailable" end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(S.cfg) end)
    if not ok then return false, "encode failed" end
    local okW, err = pcall(writefile, CFG_FILE, encoded)
    if not okW then return false, tostring(err) end
    return true, "saved"
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false, "readfile unavailable" end
    if not isfile(CFG_FILE) then return false, "no saved config" end
    local okR, raw = pcall(readfile, CFG_FILE)
    if not okR or type(raw) ~= "string" then return false, "read failed" end
    local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not okD or type(data) ~= "table" then return false, "invalid json" end
    for k, v in pairs(data) do
        if S.cfg[k] ~= nil and type(S.cfg[k]) == type(v) then S.cfg[k] = v end
    end
    applySkipCutscene(); applyLighting(); applyFov(); applySpeed()
    if syncUiFromCfg then syncUiFromCfg() end
    return true, "loaded"
end

-- ── UI Bootstrap ──────────────────────────────────────────────────────────────

local ImGui = G.ImGui
if type(ImGui) ~= "table" then
    local okI, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua")
    end)
    if okI and type(body) == "string" then
        local fn = loadstring(body, "=imgui")
        if fn then local okM, mod = pcall(fn); if okM and type(mod) == "table" then ImGui = mod end end
    end
end

local UI = G.NSMW_UI
if type(UI) ~= "table" then
    local okU, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okU and type(body) == "string" then
        local fn = loadstring(body, "=nsmw-ui")
        if fn then local okM, mod = pcall(fn); if okM and type(mod) == "table" then UI = mod end end
    end
end

local Window = nil
local setSnipeLive, setUpLive

if type(ImGui) == "table" and type(UI) == "table" then
    G.ImGui = ImGui; G.NSMW_UI = UI
    pcall(function()
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if pg and ImGui.ScreenGui then
            if ImGui.ScreenGui.Parent ~= pg then ImGui.ScreenGui.Parent = pg end
            ImGui.ScreenGui:SetAttribute("UiWith", "Scope ShotCutscene GunGame SleighRun SleighEnding SleighIntro")
            ImGui.ScreenGui.DisplayOrder = 100
            ImGui.ScreenGui.Enabled = true
            conn(ImGui.ScreenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
                if alive() and S.windowVisible and not ImGui.ScreenGui.Enabled then
                    ImGui.ScreenGui.Enabled = true
                end
            end))
        end
    end)

    local Layout
    Window, Layout = UI.window(ImGui, { game = "Snipe For Animals", width = 650, height = 545 })
    S.window = Window

    local T = {
        Snipe   = Window:CreateTab({ Name = "Auto Snipe" }),
        Upgrade = Window:CreateTab({ Name = "Upgrades" }),
        Visuals = Window:CreateTab({ Name = "ESP & Visuals" }),
        Util    = Window:CreateTab({ Name = "Utility" }),
        About   = Window:CreateTab({ Name = "About" }),
    }

    local BUILDING = true
    local function sec(tab, title, open) return tab:CollapsingHeader({ Title = title, Open = open ~= false }) end
    local function lbl(parent, text)
        local inst
        local w = parent:Label({ Text = tostring(text or ""), NewInstanceCallback = function(x) inst = x end })
        return w, function(t) pcall(function() (inst or w).Text = tostring(t) end) end
    end
    local function chk(parent, key, cfg)
        local cb = cfg.Callback
        cfg.Callback = function(_, v) if not BUILDING and cb then cb(v and true or false) end end
        local w = parent:Checkbox(cfg)
        if key then S.uiChk[key] = w end
        return w
    end
    local function sld(parent, cfg)
        local cb = cfg.Callback
        cfg.Callback = function(_, v) if not BUILDING and cb then cb(v) end end
        return parent:Slider(cfg)
    end
    local function btn(parent, cfg) return parent:Button(cfg) end

    syncUiFromCfg = function()
        BUILDING = true
        for k, w in pairs(S.uiChk) do
            if S.cfg[k] ~= nil then pcall(function() if type(w.SetValue) == "function" then w:SetValue(S.cfg[k]) end end) end
        end
        BUILDING = false
    end

    -- Tab 1: Auto Snipe & Pets
    local function buildSnipeTab()
        local tab = T.Snipe
        tab:Separator({ Text = "NSMW  |  Snipe For Animals · Smart Range Auto Farm" })
        _, setSnipeLive = lbl(tab, "loading range telemetry...")
        local _, setSnStatus = lbl(tab, "ready")

        local s0 = sec(tab, "1-Click Full Auto Farm (Snipe <-> AFK Train Cycle)", true)
        chk(s0, "fullAutoFarm", {
            Label = "FULL AUTO FARM (Snipe + Train Range + Best Gun/Farm/AFK + Equip/Sell)",
            Value = S.cfg.fullAutoFarm,
            Callback = function(v)
                S.cfg.fullAutoFarm = v
                if v then
                    S.cfg.autoMaxScope = true
                    S.cfg.autoGoLine = true
                    S.cfg.autoAfkBoost = true
                    S.cfg.autoFlyers = true
                    S.cfg.autoEquipBest = true
                    S.cfg.autoSellAll = true
                    S.cfg.autoBuyGun = true
                    S.cfg.autoUpgFarm = true
                    S.cfg.autoUpgAfk = true
                    S.cfg.autoFrost = true
                    S.cfg.autoChristmasPass = true
                    S.cfg.autoClaimTrails = true
                    S.cyclePhase = "Snipe"
                    S.cycleSwitchAt = os.clock() + S.cfg.snipeSecs
                    S.cfg.autoSnipe = true
                    if syncUiFromCfg then syncUiFromCfg() end
                    setSnStatus("Full Auto Farm ON (Snipe <-> AFK Train)")
                else
                    S.cfg.autoSnipe = false
                    if syncUiFromCfg then syncUiFromCfg() end
                    setSnStatus("Full Auto Farm off")
                end
            end,
        })
        chk(s0, "cycleMode", {
            Label = "Cycle to AFK Station to train Range automatically",
            Value = S.cfg.cycleMode,
            Callback = function(v) S.cfg.cycleMode = v end,
        })
        chk(s0, "autoAfkBoost", {
            Label = "Auto Click x2 Boost while AFK Training",
            Value = S.cfg.autoAfkBoost,
            Callback = function(v)
                S.cfg.autoAfkBoost = v
                if v then scanExistingAfkTaps() end
            end,
        })
        chk(s0, "rareInterrupt", {
            Label = "Rare+ Sniper Interrupt (opt-in, 12s cooldown while AFK Training)",
            Value = S.cfg.rareInterrupt,
            Callback = function(v) S.cfg.rareInterrupt = v end,
        })
        sld(s0, { Label = "Interrupt Min Tier (5=Leg, 6=Mythic, 8=Secret, 10=Divine)", Value = S.cfg.rareMinRank, MinValue = 5, MaxValue = 15, Format = "Rank %.0f+", Callback = function(v)
            S.cfg.rareMinRank = math.floor(v + 0.5)
        end })
        sld(s0, { Label = "Snipe phase (seconds)", Value = S.cfg.snipeSecs, MinValue = 10, MaxValue = 120, Format = "%.0fs", Callback = function(v)
            S.cfg.snipeSecs = math.floor(v + 0.5)
        end })
        sld(s0, { Label = "AFK Train phase (seconds)", Value = S.cfg.trainSecs, MinValue = 10, MaxValue = 120, Format = "%.0fs", Callback = function(v)
            S.cfg.trainSecs = math.floor(v + 0.5)
        end })

        local s1 = sec(tab, "Auto Snipe (ScopeReach + Max Range Sync)", true)
        chk(s1, "autoSnipe", { Label = "Auto Snipe Animals in Range", Value = S.cfg.autoSnipe, Callback = function(v) S.cfg.autoSnipe = v end })
        chk(s1, "autoMaxScope", { Label = "Auto Max Scope Range (sync ScopeUse -> ScopePoints)", Value = S.cfg.autoMaxScope, Callback = function(v) S.cfg.autoMaxScope = v end })
        chk(s1, "autoGoLine", { Label = "Auto Stand on Shooting Line when sniping", Value = S.cfg.autoGoLine, Callback = function(v) S.cfg.autoGoLine = v end })
        chk(s1, "luckySnipe", { Label = "Use Lucky Snipe on shots", Value = S.cfg.luckySnipe, Callback = function(v) S.cfg.luckySnipe = v end })
        chk(s1, "autoFlyers", { Label = "Auto Shoot Frost Flyers / ShotTargets", Value = S.cfg.autoFlyers, Callback = function(v) S.cfg.autoFlyers = v end })
        local mRow = s1:Row()
        for _, mode in ipairs({ "Best", "Rarest", "Farthest" }) do
            btn(mRow, { Text = "Mode: " .. mode, Callback = function() S.cfg.snipeMode = mode; setSnStatus("target mode: " .. mode) end })
        end
        sld(s1, { Label = "Min Stage Filter", Value = S.cfg.minStage, MinValue = 1, MaxValue = 18, Format = "Stage %.0f+", Callback = function(v)
            S.cfg.minStage = math.floor(v + 0.5)
        end })
        sld(s1, { Label = "Shot Interval (seconds)", Value = S.cfg.snipeInterval, MinValue = 0.32, MaxValue = 1.5, Format = "%.2fs", Callback = function(v)
            S.cfg.snipeInterval = v
        end })
        local aRow = s1:Row()
        btn(aRow, { Text = "Max Scope Now", Callback = function()
            local ok = syncMaxScope(); setSnStatus(ok and "synced ScopeUse to max" or "already at max scope")
        end })
        btn(aRow, { Text = "Snipe 1 Animal", Callback = function()
            local _, m = shootOneAnimal(); setSnStatus(m)
        end })

        local s2 = sec(tab, "Pets & Safe Selling", true)
        chk(s2, "autoEquipBest", { Label = "Auto Equip Best Pets (every 8s)", Value = S.cfg.autoEquipBest, Callback = function(v) S.cfg.autoEquipBest = v end })
        chk(s2, "autoSellAll", { Label = "Auto Sell Unequipped Animals (equips best first)", Value = S.cfg.autoSellAll, Callback = function(v) S.cfg.autoSellAll = v end })
        sld(s2, { Label = "Auto Sell Interval (s)", Value = S.cfg.sellEvery, MinValue = 5, MaxValue = 60, Format = "%.0fs", Callback = function(v)
            S.cfg.sellEvery = math.floor(v + 0.5)
        end })
        local pRow = s2:Row()
        btn(pRow, { Text = "Equip Best Now", Callback = function() local _, m = equipBestPets(); setSnStatus(m) end })
        btn(pRow, { Text = "Sell All Now", Callback = function() local _, m = sellAllAnimals(); setSnStatus(m) end })
    end

    -- Tab 2: Upgrades & Events
    local function buildUpgradeTab()
        local tab = T.Upgrade
        tab:Separator({ Text = "NSMW  |  Auto Upgrades, Events & Rewards" })
        _, setUpLive = lbl(tab, "loading stats...")
        local _, setUpStatus = lbl(tab, "ready")

        local s1 = sec(tab, "Auto Progression", true)
        chk(s1, "autoBuyGun", { Label = "Auto Buy & Equip Best Gun", Value = S.cfg.autoBuyGun, Callback = function(v) S.cfg.autoBuyGun = v end })
        chk(s1, "autoUpgFarm", { Label = "Auto Upgrade Farm / Pen", Value = S.cfg.autoUpgFarm, Callback = function(v) S.cfg.autoUpgFarm = v end })
        chk(s1, "autoUpgAfk", { Label = "Auto Upgrade AFK Training Target", Value = S.cfg.autoUpgAfk, Callback = function(v) S.cfg.autoUpgAfk = v end })
        local uRow = s1:Row()
        btn(uRow, { Text = "Buy Best Gun", Callback = function() local _, m = tryUpgradeGun(); setUpStatus(m) end })
        btn(uRow, { Text = "Upgrade Farm", Callback = function() local _, m = tryUpgradeFarm(); setUpStatus(m) end })
        btn(uRow, { Text = "Upgrade AFK", Callback = function() local _, m = tryUpgradeAfk(); setUpStatus(m) end })

        local s2 = sec(tab, "Pass, Events, Trails, Chest & Codes", true)
        chk(s2, "autoChristmasPass", { Label = "Auto Claim Christmas Pass (Quests + Tiers)", Value = S.cfg.autoChristmasPass, Callback = function(v) S.cfg.autoChristmasPass = v end })
        chk(s2, "autoClaimTrails", { Label = "Auto Claim Index Trails & Event Rewards", Value = S.cfg.autoClaimTrails, Callback = function(v) S.cfg.autoClaimTrails = v end })
        chk(s2, "autoFrost", { Label = "Auto Frost Weather Machine (Claim + Try)", Value = S.cfg.autoFrost, Callback = function(v) S.cfg.autoFrost = v end })
        chk(s2, "autoSleighRun", { Label = "Auto Join Sleigh Run Event (when open)", Value = S.cfg.autoSleighRun, Callback = function(v) S.cfg.autoSleighRun = v end })
        local eRow = s2:Row()
        btn(eRow, { Text = "Claim Pass Now", Callback = function() local _, m = claimChristmasPass(); setUpStatus(m) end })
        btn(eRow, { Text = "Claim Trails/Event", Callback = function() local _, m = claimTrailsAndEvents(); setUpStatus(m) end })
        btn(eRow, { Text = "Offline Earnings", Callback = function() local _, m = claimOfflineEarnings(); setUpStatus(m) end })
        local eRow2 = s2:Row()
        btn(eRow2, { Text = "Claim Free Chest", Callback = function() local _, m = claimFreeChest(); setUpStatus(m) end })
        btn(eRow2, { Text = "Frost Machine Now", Callback = function() local _, m = tryFrostMachine(); setUpStatus(m) end })
        btn(eRow2, { Text = "Join Sleigh Run", Callback = function() local _, m = tryJoinSleighRun(); setUpStatus(m) end })
        local codeIn = ""
        s2:InputText({ Label = "Promo Code", PlaceHolder = "enter code...", Value = "", Callback = function(_, v) codeIn = tostring(v or "") end })
        btn(s2, { Text = "Redeem Code", Callback = function() local _, m = redeemCode(codeIn); setUpStatus(m) end })
    end

    -- Tab 3: ESP & Visuals
    local function buildVisualsTab()
        local tab = T.Visuals
        tab:Separator({ Text = "NSMW  |  Animal ESP, Lighting & Movement" })

        local s1 = sec(tab, "Animal ESP (Tier & Stage Colored)", true)
        chk(s1, "espAnimals", { Label = "Animal ESP (Name, Tier, Stage, Distance)", Value = S.cfg.espAnimals, Callback = function(v) S.cfg.espAnimals = v end })
        chk(s1, "espInRangeOnly", { Label = "Show In-Range Animals Only", Value = S.cfg.espInRangeOnly, Callback = function(v) S.cfg.espInRangeOnly = v end })
        chk(s1, "espRareOnly", { Label = "Show Rare+ Tiers Only", Value = S.cfg.espRareOnly, Callback = function(v) S.cfg.espRareOnly = v end })

        local s2 = sec(tab, "Cutscene, FPS Boost, Lighting & Movement", true)
        chk(s2, "skipCutscene", { Label = "Skip Shot Cutscene (disable catch animation)", Value = S.cfg.skipCutscene, Callback = function(v)
            S.cfg.skipCutscene = v; applySkipCutscene()
        end })
        chk(s2, "hideOtherPets", { Label = "Hide Other Players' Pets (FPS Boost)", Value = S.cfg.hideOtherPets, Callback = function(v)
            S.cfg.hideOtherPets = v; applyPetVisibility()
        end })
        chk(s2, "hideMyPets", { Label = "Hide My Pets (Max AFK FPS)", Value = S.cfg.hideMyPets, Callback = function(v)
            S.cfg.hideMyPets = v; applyPetVisibility()
        end })
        chk(s2, "noFog", { Label = "No Fog (clear Stage Fog)", Value = S.cfg.noFog, Callback = function(v) S.cfg.noFog = v; applyLighting() end })
        chk(s2, "fullbright", { Label = "Fullbright", Value = S.cfg.fullbright, Callback = function(v) S.cfg.fullbright = v; applyLighting() end })
        chk(s2, "fovOn", { Label = "Override FOV", Value = S.cfg.fovOn, Callback = function(v) S.cfg.fovOn = v; applyFov() end })
        sld(s2, { Label = "FOV", Value = S.cfg.fovVal, MinValue = 60, MaxValue = 120, Format = "%.0f", Callback = function(v)
            S.cfg.fovVal = math.floor(v + 0.5); if S.cfg.fovOn then applyFov() end
        end })
        chk(s2, "speedOn", { Label = "Custom WalkSpeed", Value = S.cfg.speedOn, Callback = function(v) S.cfg.speedOn = v; applySpeed() end })
        sld(s2, { Label = "WalkSpeed", Value = S.cfg.speedVal, MinValue = 16, MaxValue = 80, Format = "%.0f", Callback = function(v)
            S.cfg.speedVal = math.floor(v + 0.5); if S.cfg.speedOn then applySpeed() end
        end })
    end

    -- Tab 4: Teleports & Utility
    local function buildUtilTab()
        local tab = T.Util
        tab:Separator({ Text = "NSMW  |  Teleports & Config" })
        local _, setTStatus = lbl(tab, "ready")

        local s1 = sec(tab, "Quick Teleports", true)
        local r1 = s1:Row()
        btn(r1, { Text = "Shooting Line", Callback = function() local _, m = tpShootingLine(); setTStatus(m) end })
        btn(r1, { Text = "My Farm", Callback = function() local _, m = tpMyFarm(); setTStatus(m) end })
        local r2 = s1:Row()
        btn(r2, { Text = "AFK Station", Callback = function() local _, m = tpAfkStation(); setTStatus(m) end })
        btn(r2, { Text = "Frost Machine", Callback = function() local _, m = tpFrostMachine(); setTStatus(m) end })

        local s2 = sec(tab, "Session & Config (nsmw_snipeanimals.json)", true)
        chk(s2, "antiAfk", { Label = "Anti-AFK (prevent idle kick)", Value = S.cfg.antiAfk, Callback = function(v) S.cfg.antiAfk = v end })
        local cRow = s2:Row()
        btn(cRow, { Text = "Save Config", Callback = function() local _, m = saveConfig(); setTStatus("config: " .. m) end })
        btn(cRow, { Text = "Load Config", Callback = function() local _, m = loadConfig(); setTStatus("config: " .. m) end })
        btn(cRow, { Text = "Unload Hub", Callback = function() if S.unload then S.unload() end end })
    end

    buildSnipeTab()
    buildUpgradeTab()
    buildVisualsTab()
    buildUtilTab()

    UI.about(T.About, {
        game = "Snipe For Animals",
        tagline = "Max-Range Auto Snipe, Tier/Stage targeting, Auto Upgrades, Pets, ESP & Teleports.",
        build = "NSMW hub · snipeanimals v2.0",
        what = {
            "Smart Auto Snipe: syncs ScopeUse to max ScopePoints, stands on Shooting Line, respects ScopeReach + KillLock, scores by Stage/Tier.",
            "Pets & Selling: Auto Equip Best Pets & safe Auto Sell All (always equips best before selling).",
            "Upgrades & Events: Auto Buy/Equip Best Gun, Farm Upgrade, AFK Target Upgrade, Free Chest, Frost Machine, Promo Codes.",
            "ESP & Utility: In-range & Rare+ Animal ESP, No Stage Fog, WalkSpeed, Quick Teleports, Save/Load Config.",
        },
        controls = "Ctrl+U  show / hide window",
    })

    UI.tabs(Window, {
        { name = "Auto Snipe",    tab = T.Snipe },
        { name = "Upgrades",      tab = T.Upgrade },
        { name = "ESP & Visuals", tab = T.Visuals },
        { name = "Utility",       tab = T.Util },
        { name = "About",         tab = T.About },
    }, Layout)

    BUILDING = false
    pcall(function() Window:SetOpen(true, true); Window:SetVisible(true) end)
end

-- ── Loops & Lifecycle ─────────────────────────────────────────────────────────

conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed or UserInputService:GetFocusedTextBox() then return end
    local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    if ctrl and input.KeyCode == Enum.KeyCode.U and Window then
        S.windowVisible = not S.windowVisible
        pcall(function()
            if S.windowVisible and not Window.Open then Window:SetOpen(true) end
            Window:SetVisible(S.windowVisible)
        end)
    end
end))

conn(LP.Idled:Connect(function()
    if not S.cfg.antiAfk then return end
    local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
    if ok and vu then pcall(function() vu:CaptureController(); vu:ClickButton2(Vector2.new()) end) end
end))

-- Auto Snipe + Flyers + Full Auto Farm Cycle loop
loop(function()
    while alive() do
        if S.cfg.fullAutoFarm and S.cfg.cycleMode then
            local now = os.clock()
            if S.cycleSwitchAt == 0 then S.cycleSwitchAt = now + S.cfg.snipeSecs end
            if now >= S.cycleSwitchAt then
                if S.cyclePhase == "Snipe" then
                    S.cyclePhase = "Train"
                    S.cycleSwitchAt = now + S.cfg.trainSecs
                    S.cfg.autoSnipe = false
                    pcall(tpAfkStation)
                    say("auto farm: training range at AFK Station (" .. tostring(S.cfg.trainSecs) .. "s)")
                else
                    S.cyclePhase = "Snipe"
                    S.cycleSwitchAt = now + S.cfg.snipeSecs
                    S.cfg.autoSnipe = true
                    pcall(tpShootingLine)
                    say("auto farm: sniping best animals (" .. tostring(S.cfg.snipeSecs) .. "s)")
                end
            end
        end

        if S.cfg.autoFlyers then pcall(shootOneFlyer) end
        if S.cfg.autoSnipe then
            local now = os.clock()
            if now >= S.nextShotAt then
                local ok = pcall(shootOneAnimal)
                if ok then
                    S.nextShotAt = math.max(S.nextShotAt, os.clock() + math.max(0.35, S.cfg.snipeInterval))
                end
            end
            task.wait(0.10)
        else
            if S.cfg.rareInterrupt then pcall(tryRareInterrupt) end
            task.wait(0.25)
        end
    end
end)

-- Upgrades, Pets, Selling, Frost & UI Telemetry loop
loop(function()
    while alive() do
        task.wait(0.75)
        if not alive() then break end
        local now = os.clock()
        if S.cfg.autoEquipBest and (now - S.lastEquipAt) >= 8 then
            S.lastEquipAt = now; pcall(equipBestPets)
        end
        if S.cfg.autoSellAll and (now - S.lastSellAt) >= S.cfg.sellEvery then
            S.lastSellAt = now; pcall(sellAllAnimals)
        end
        if (S.cfg.autoBuyGun or S.cfg.autoUpgFarm or S.cfg.autoUpgAfk) and (now - S.lastUpgAt) >= 2.5 then
            S.lastUpgAt = now
            if S.cfg.autoBuyGun then pcall(tryUpgradeGun) end
            if S.cfg.autoUpgFarm then pcall(tryUpgradeFarm) end
            if S.cfg.autoUpgAfk then pcall(tryUpgradeAfk) end
        end
        if S.cfg.autoFrost and (now - S.lastFrostAt) >= 5 then
            S.lastFrostAt = now; pcall(tryFrostMachine)
        end
        if S.cfg.autoChristmasPass and (now - S.lastPassAt) >= 6 then
            S.lastPassAt = now; pcall(claimChristmasPass)
        end
        if S.cfg.autoClaimTrails and (now - S.lastEventAt) >= 10 then
            S.lastEventAt = now; pcall(claimTrailsAndEvents)
        end
        if S.cfg.autoSleighRun then pcall(tryJoinSleighRun) end
        if S.cfg.noFog or S.cfg.fullbright then pcall(applyLighting) end
        if S.cfg.fovOn then pcall(applyFov) end

        if setSnipeLive then
            local pts = tonumber(LP:GetAttribute("ScopePoints")) or 0
            local use = tonumber(LP:GetAttribute("ScopeUse")) or 0
            local stg = tonumber(LP:GetAttribute("ReachStage")) or 1
            local onLine = LP:GetAttribute("OnScopeLine") == true
            setSnipeLive(string.format(
                "Range: %d%% (%d pts · Stage %d)  ·  Line: %s  ·  InRange: %d/%d  ·  Kills: %d  ·  x2: %d",
                math.floor(use * 100 + 0.5), pts, stg, onLine and "YES" or "NO", S.inRangeCount, S.totalHerdCount, S.kills, S.boostClicks
            ))
        end
        if setUpLive then
            local money = tonumber(LP:GetAttribute("Money")) or 0
            local inc = tonumber(LP:GetAttribute("PetIncome")) or 0
            local gun = tonumber(LP:GetAttribute("GunId")) or 1
            local farm = tonumber(LP:GetAttribute("FarmLevel")) or 1
            local afk = tonumber(LP:GetAttribute("AfkTargetLevel")) or 1
            setUpLive(string.format(
                "Money: $%s (+$%s/s) · Gun #%d · Farm %d · AFK %d · Pass +%d · Dice %s",
                fmtNum(money), fmtNum(inc), gun, farm, afk, S.passClaimed, getDiceSummary()
            ))
        end
    end
end)

-- ESP + Speed loop
loop(function()
    while alive() do
        pcall(stepEsp)
        if S.cfg.speedOn then pcall(applySpeed) end
        task.wait(0.20)
    end
end)

S.unload = function()
    if S.dead then return end
    S.dead = true
    pcall(function() S.cfg.skipCutscene = false; applySkipCutscene() end)
    pcall(function()
        if S.petVisOrig then
            S.cfg.hideOtherPets = not S.petVisOrig.ShowOtherPets
            S.cfg.hideMyPets = not S.petVisOrig.ShowMyPets
            applyPetVisibility()
        end
    end)
    pcall(espClearAll)
    pcall(function() S.cfg.noFog, S.cfg.fullbright = false, false; applyLighting() end)
    pcall(function() S.cfg.fovOn = false; applyFov() end)
    pcall(function() S.cfg.speedOn = false; applySpeed() end)
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    if Window and Window.Remove then pcall(function() Window:Remove() end) end
end

S.api = {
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
    unload = S.unload,
}

pcall(loadConfig)
pcall(applySkipCutscene)
pcall(applyPetVisibility)
pcall(watchAfkBoost)
say("hub ready v2.1 (generation " .. tostring(MYGEN) .. ")")
return { version = S.version, unload = S.unload }
