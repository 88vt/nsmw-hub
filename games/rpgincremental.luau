-- NSMW · RPG Incremental [ALPHA] v2.0.0
-- Standalone check: luau games/rpgincremental.luau
local function isFinite(n)
    return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function fmtNum(n)
    n = tonumber(n)
    if not isFinite(n) then return "-" end
    local a = math.abs(n)
    if a >= 1e12 then return string.format("%.2fT", n / 1e12) end
    if a >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if a >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if a >= 1e4 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n + 0.5))
end

local function fmtTime(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then return string.format("%dh %dm", h, m) end
    if m > 0 then return string.format("%dm %ds", m, s) end
    return string.format("%ds", s)
end

local function snapshotOf(res)
    if type(res) ~= "table" then return nil end
    if type(res.snapshot) == "table" then return res.snapshot end
    return res
end

local function actionIdOf(state)
    local snap = snapshotOf(state)
    return (snap and tonumber(snap.ackedAction) or 0) + 1
end

local function responseLine(res)
    if type(res) ~= "table" then return tostring(res) end
    if res.ok == true then return "ok" end
    return "rejected: " .. tostring(res.reason or res.code or res.message or "unknown")
end

local function countEntries(map)
    local n = 0
    if type(map) == "table" then
        for _, v in pairs(map) do
            if v ~= nil and v ~= false then n += 1 end
        end
    end
    return n
end

local rarityOrder = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }
local rarityNames = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
local statNames = { "strength", "dexterity", "intelligence", "health" }

local function rarityRank(name)
    return rarityOrder[tostring(name or "")] or 0
end

local function pickBestZone(zones, level, island)
    local best = nil
    local lvl = tonumber(level) or 0
    for _, z in ipairs(type(zones) == "table" and zones or {}) do
        if type(z) == "table" and (not island or z.island == island) and (tonumber(z.requiredLevel) or 0) <= lvl then
            if not best or (tonumber(z.multiplier) or 0) > (tonumber(best.multiplier) or 0) then
                best = z
            end
        end
    end
    return best
end

local function nextMailId(mailState)
    if type(mailState) ~= "table" then return nil end
    local announced = mailState.announced or {}
    local claimed = mailState.claimed or {}
    local best = nil
    for key, v in pairs(announced) do
        if v and not claimed[key] and (best == nil or tostring(key) < tostring(best)) then
            best = key
        end
    end
    return best
end

if not game then
    assert(fmtNum(0) == "0" and fmtNum(155.4) == "155" and fmtNum(15000) == "15.0K" and fmtNum(2.5e6) == "2.50M")
    assert(fmtNum(nil) == "-" and fmtNum(0 / 0) == "-" and fmtNum(1 / 0) == "-")
    assert(fmtTime(59) == "59s" and fmtTime(65) == "1m 5s" and fmtTime(3661) == "1h 1m")
    assert(actionIdOf({ ackedAction = 14 }) == 15 and actionIdOf({ ok = true, snapshot = { ackedAction = 1458 } }) == 1459)
    assert(actionIdOf(nil) == 1 and actionIdOf({}) == 1)
    assert(responseLine({ ok = true }) == "ok" and responseLine({ ok = false, reason = "locked" }) == "rejected: locked")
    assert(countEntries({ a = true, b = false, c = 2 }) == 2 and countEntries(nil) == 0)
    assert(rarityRank("Epic") == 4 and rarityRank("Unknown") == 0)
    assert(nextMailId({ announced = { b = true, a = true, c = true }, claimed = { a = true } }) == "b")
    assert(nextMailId(nil) == nil)
    local z = pickBestZone({
        { key = "a", island = "G", requiredLevel = 1, multiplier = 1 },
        { key = "b", island = "G", requiredLevel = 10, multiplier = 2 },
        { key = "c", island = "G", requiredLevel = 50, multiplier = 10 },
        { key = "d", island = "F", requiredLevel = 5, multiplier = 9 },
    }, 20, "G")
    assert(z and z.key == "b")
    return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then return "NSMW RPG INCREMENTAL: no LocalPlayer" end

local G = getgenv()
local prevGen = (G.NSMW_RPGINCREMENTAL and G.NSMW_RPGINCREMENTAL.gen) or 0
if G.NSMW_RPGINCREMENTAL and type(G.NSMW_RPGINCREMENTAL.unload) == "function" then
    pcall(G.NSMW_RPGINCREMENTAL.unload)
end

local S = {
    version = "2.0.0",
    gen = prevGen + 1,
    dead = false,
    conns = {},
    uiChk = {},
    espEntries = {},
    espGui = nil,
    hud = nil,
    fbOrig = nil,
    origWalkSpeed = nil,
    noclipConn = nil,
    noclipOrig = {},
    render3dOff = false,
    unload = nil,
    profileSig = "",
    balancedIdx = 1,
    claimLog = {},
    nextAt = {},
    cache = {},
    cacheAt = {},
    data = {},
    utils = {},
    autoSent = {},
    cfg = {
        hudOn = true,
        autoTrainOn = false,
        autoFarmOn = false,
        autoBestZone = false,
        autoFarmTp = false,
        farmTpRange = 1500,
        farmTpTarget = "Best Gold Object",
        farmMaxMobLevel = 0,
        autoStats = false,
        statMode = "Single",
        statTarget = "strength",
        statAmount = 5,
        autoUpgrades = false,
        autoRaceRoll = false,
        raceTargetRarity = "Mythic",
        autoRebirth = false,
        rebirthMinLevel = 150,
        autoClaims = false,
        autoMail = false,
        autoTasks = false,
        autoAfk = false,
        autoQuests = false,
        autoEquipBest = false,
        autoLootChests = false,
        autoOpenGifts = false,
        autoSell = false,
        autoSellBelow = "Uncommon",
        antiAfk = true,
        espOn = false,
        espMobs = true,
        espZones = true,
        espGold = false,
        espPortals = true,
        espLyfa = false,
        espMaxDist = 250,
        walkSpeedOn = false,
        walkSpeed = 28,
        infJump = false,
        noclip = false,
        fullbright = false,
        disable3d = false,
        fpsCap = 0,
        dbKind = "Weapons",
        islandTarget = nil,
        profileTarget = nil,
    },
}
G.NSMW_RPGINCREMENTAL = S
local myGen = S.gen

local function alive()
    return not S.dead and S.gen == myGen
end

local function say(msg, kind)
    local out = "[nsmw/rpgincremental] " .. tostring(msg)
    if kind == "warn" then warn(out) else print(out) end
end

local function conn(c)
    if c then S.conns[#S.conns + 1] = c end
    return c
end

local function pushClaimLog(entry)
    table.insert(S.claimLog, 1, tostring(entry))
    while #S.claimLog > 3 do table.remove(S.claimLog) end
    if S.lblClaims then
        S.lblClaims:set_text(#S.claimLog > 0 and table.concat(S.claimLog, " | ") or "-")
    end
end

local function throttled(key, interval)
    local now = os.clock()
    if now < (S.nextAt[key] or 0) then return false end
    S.nextAt[key] = now + interval
    return true
end

-- ════════════════════════ REMOTES & CACHE ════════════════════════

local function getRemote(name)
    local reg = S.reg
    if not reg then
        local sh = ReplicatedStorage:FindFirstChild("Shared")
        local rem = sh and sh:FindFirstChild("Remotes")
        local mod = rem and rem:FindFirstChild("RemoteRegistry")
        if mod then
            local ok, r = pcall(require, mod)
            if ok and type(r) == "table" and type(r.GetRemote) == "function" then
                reg = r
                S.reg = r
            end
        end
    end
    if not reg then return nil end
    local ok, remote = pcall(reg.GetRemote, name)
    return ok and remote or nil
end

local function invoke(name, ...)
    local r = getRemote(name)
    if not r or not r:IsA("RemoteFunction") then
        return nil, "remote missing: " .. tostring(name)
    end
    local packed = table.pack(pcall(r.InvokeServer, r, ...))
    if not packed[1] then
        S.lastError = tostring(name) .. ": " .. tostring(packed[2])
        return nil, tostring(packed[2])
    end
    S.lastError = nil
    if packed[2] == true and packed[3] ~= nil then return packed[3] end
    return packed[2]
end

local function fire(name, ...)
    local r = getRemote(name)
    if not r or not r:IsA("RemoteEvent") then
        return false, "remote missing: " .. tostring(name)
    end
    return pcall(r.FireServer, r, ...)
end

local function invalidate(key)
    S.cache[key] = nil
    S.cacheAt[key] = nil
end

local function cached(key, ttl, fn)
    local now = os.clock()
    if S.cache[key] ~= nil and now - (S.cacheAt[key] or 0) < ttl then
        return S.cache[key]
    end
    local v = fn()
    if v ~= nil then
        S.cache[key] = v
        S.cacheAt[key] = now
    end
    return v
end

local function getState(name, ttl)
    return cached("state:" .. name, ttl or 4, function()
        return invoke(name)
    end)
end

local function runAction(stateName, actionName, argsBuilder, preState)
    local st = type(preState) == "table" and preState or getState(stateName, 0)
    if type(st) ~= "table" then
        return nil, "state unavailable: " .. tostring(stateName)
    end
    local args = argsBuilder and table.clone(argsBuilder) or {}
    args[#args + 1] = actionIdOf(st)
    local res = invoke(actionName, table.unpack(args))
    if type(res) == "table" and res.ok == true then
        if type(res.snapshot) == "table" then
            S.cache["state:" .. stateName] = res.snapshot
            S.cacheAt["state:" .. stateName] = os.clock()
        else
            invalidate("state:" .. stateName)
        end
    else
        invalidate("state:" .. stateName)
    end
    return res
end

-- ════════════════════════ INSTANCE HELPERS ════════════════════════

local function myHrp()
    local ch = LP.Character
    return ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart) or nil
end

local function myHum()
    local ch = LP.Character
    return ch and ch:FindFirstChildOfClass("Humanoid") or nil
end

local function myPos()
    local p = myHrp()
    return p and p.Position or Vector3.new()
end

local function partOf(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function safePart(inst)
    if not inst or not inst.Parent then return nil end
    local ok, p = pcall(partOf, inst)
    return (ok and p and p.Parent) and p or nil
end

local function listChildren(folder)
    if not (folder and folder.Parent) then return {} end
    local ok, kids = pcall(folder.GetChildren, folder)
    return ok and kids or {}
end

local function tpTo(pos, lookAt)
    local hrp = myHrp()
    if not hrp or not pos then return false end
    local cf = lookAt and CFrame.new(pos, lookAt) or CFrame.new(pos)
    hrp.CFrame = cf
    return true
end

-- ════════════════════════ SHARED DATA ════════════════════════

local function sharedMod(folderName, name)
    local sh = ReplicatedStorage:FindFirstChild("Shared")
    local f = sh and sh:FindFirstChild(folderName)
    local m = f and f:FindFirstChild(name)
    if not m then return nil end
    local ok, res = pcall(require, m)
    return ok and res or nil
end

do
    local d = S.data
    for _, n in ipairs({ "IslandData", "PortalData", "RaceData", "AuraData", "UpgradeData", "MobData", "WeaponData", "LevelData", "TrainingZoneData", "GoldObjectData", "RebirthData" }) do
        d[n] = sharedMod("Data", n)
    end
    local u = S.utils
    for _, n in ipairs({ "UpgradeRules", "RebirthRules" }) do
        u[n] = sharedMod("Utils", n)
    end
end

local function islandName(key)
    local info = S.data.IslandData and S.data.IslandData.Islands and S.data.IslandData.Islands[key]
    return (info and info.displayName) or tostring(key or "-")
end

local function islandKeys()
    local pd = S.data.PortalData
    local ids = pd and (pd.Ids or pd.OrderedIds)
    if type(ids) == "table" and #ids > 0 then return ids end
    local out = {}
    for k in pairs(S.data.IslandData and S.data.IslandData.Islands or {}) do
        out[#out + 1] = k
    end
    table.sort(out)
    return out
end

local function activeTrainingZone()
    local tz = S.data.TrainingZoneData
    if tz and type(tz.GetOrdered) == "function" then
        for _, z in ipairs(tz.GetOrdered()) do
            local attr = type(z) == "table" and (z.activeAttribute or z.attribute)
            if attr and LP:GetAttribute(attr) == true then
                return tostring(z.displayName or z.key or "-"), tonumber(z.multiplier) or 1
            end
        end
    end
    local fallbackZone = LP:GetAttribute("XpTrainingZone")
    local fallbackMult = tonumber(LP:GetAttribute("XpTrainingZoneMultiplier")) or 0
    return fallbackZone and tostring(fallbackZone) or "-", fallbackMult
end

local function playerInfo()
    local xpZone, xpMult = activeTrainingZone()
    local liveMult = tonumber(LP:GetAttribute("XpTrainingZoneMultiplier")) or 0
    if liveMult > 0 then xpMult = liveMult end
    return {
        name = LP.Name,
        display = LP.DisplayName,
        userId = LP.UserId,
        level = tonumber(LP:GetAttribute("PlayerLevel")) or 0,
        xp = tonumber(LP:GetAttribute("PlayerLevelXp")) or 0,
        power = tonumber(LP:GetAttribute("PlayerPower")) or 0,
        race = LP:GetAttribute("RaceId") or "-",
        raceLevel = LP:GetAttribute("RaceLevel") or 0,
        rebirths = tonumber(LP:GetAttribute("RebirthCount")) or 0,
        island = LP:GetAttribute("CurrentIsland") or "-",
        xpZone = xpZone,
        xpMult = xpMult,
        autoTrain = LP:GetAttribute("AutoTrainEnabled") == true,
        autoFarm = LP:GetAttribute("AutoFarmEnabled") == true,
        training = LP:GetAttribute("XpTrainingActive") == true,
    }
end

-- ════════════════════════ LOCAL PLAYER MODS ════════════════════════

local function setFullbright(on)
    if on then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
                ClockTime = Lighting.ClockTime,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.4
            Lighting.ClockTime = 14
            Lighting.Ambient = Color3.fromRGB(185, 185, 185)
            Lighting.OutdoorAmbient = Color3.fromRGB(185, 185, 185)
            Lighting.GlobalShadows = false
        end)
    elseif S.fbOrig then
        local o = S.fbOrig
        S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
            Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
            Lighting.ClockTime = o.ClockTime
        end)
    end
end

local function applyWalkSpeed(on)
    local hum = myHum()
    if not hum then return end
    if on then
        if S.origWalkSpeed == nil then S.origWalkSpeed = hum.WalkSpeed end
        hum.WalkSpeed = math.clamp(tonumber(S.cfg.walkSpeed) or 28, 8, 250)
    elseif S.origWalkSpeed ~= nil then
        hum.WalkSpeed = S.origWalkSpeed
        S.origWalkSpeed = nil
    end
end

local function setNoclip(on)
    if on then
        if S.noclipConn then return end
        S.noclipConn = RunService.Stepped:Connect(function()
            if S.dead or not S.cfg.noclip then return end
            local ch = LP.Character
            if not ch then return end
            for _, p in ipairs(ch:GetChildren()) do
                if p:IsA("BasePart") and p.CanCollide then
                    if S.noclipOrig[p] == nil then S.noclipOrig[p] = true end
                    p.CanCollide = false
                end
            end
        end)
    else
        if S.noclipConn then
            pcall(function() S.noclipConn:Disconnect() end)
            S.noclipConn = nil
        end
        for p, orig in pairs(S.noclipOrig) do
            if p and p.Parent then
                pcall(function() p.CanCollide = orig end)
            end
        end
        table.clear(S.noclipOrig)
    end
end

local function set3dRender(off)
    S.render3dOff = off == true
    pcall(RunService.Set3dRenderingEnabled, RunService, not S.render3dOff)
end

local function applyFpsCap(cap)
    if type(setfpscap) ~= "function" then return false, "setfpscap unavailable" end
    cap = math.floor(tonumber(cap) or 0)
    local ok = pcall(setfpscap, cap)
    return ok, ok and (cap > 0 and ("FPS cap set to " .. cap) or "FPS cap unlocked") or "failed to set FPS cap"
end

-- ════════════════════════ ESP ════════════════════════

local espColors = {
    mob = Color3.fromRGB(255, 95, 95),
    zone = Color3.fromRGB(120, 245, 190),
    pvp = Color3.fromRGB(255, 145, 80),
    gold = Color3.fromRGB(255, 215, 70),
    portal = Color3.fromRGB(185, 155, 255),
    lyfa = Color3.fromRGB(120, 200, 255),
}

local function espEnsureGui()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end
    if not (S.espGui and S.espGui.Parent == pg) then
        if S.espGui then pcall(function() S.espGui:Destroy() end) end
        local sg = Instance.new("ScreenGui")
        sg.Name = "NSMW_RPGIncrementalESP"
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
    if not e then return end
    S.espEntries[key] = nil
    pcall(function() if e.bb then e.bb:Destroy() end end)
end

local function espClear()
    for k in pairs(S.espEntries) do espDrop(k) end
    if S.espGui then
        pcall(function() S.espGui:Destroy() end)
        S.espGui = nil
    end
end

local function espSync(pg, key, adornee, text, color)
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
        e = { bb = bb, lbl = lbl, adornee = adornee, text = "", color = nil }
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
end

local function espFolder(pg, keep, origin, maxD, folder, color, prefix)
    for _, item in ipairs(listChildren(folder)) do
        local p = safePart(item)
        if p then
            local d = (p.Position - origin).Magnitude
            if d <= maxD then
                keep[item] = true
                espSync(pg, item, p, string.format("%s%s · %dm", prefix, item.Name, math.floor(d + 0.5)), color)
            end
        end
    end
end

local function espPrune(keep)
    for k in pairs(S.espEntries) do
        if not keep[k] or not k.Parent then espDrop(k) end
    end
end

local function stepEsp()
    local cfg = S.cfg
    if not (cfg.espOn and (cfg.espMobs or cfg.espZones or cfg.espGold or cfg.espPortals or cfg.espLyfa)) then
        if S.espGui then espClear() end
        return
    end
    local pg = espEnsureGui()
    if not pg then return end
    local origin = myPos()
    local maxD = tonumber(cfg.espMaxDist) or 250
    local keep = {}
    local zones = workspace:FindFirstChild("Zones")

    if cfg.espMobs then
        for _, m in ipairs(listChildren(workspace:FindFirstChild("Mobs"))) do
            local p = safePart(m)
            if p then
                local d = (p.Position - origin).Magnitude
                if d <= maxD then
                    keep[m] = true
                    local label = string.format("%s Lv%s [%s] · %dm",
                        tostring(m:GetAttribute("MobDisplayName") or m.Name),
                        tostring(m:GetAttribute("MobLevel") or "?"),
                        tostring(m:GetAttribute("MobState") or "?"),
                        math.floor(d + 0.5))
                    espSync(pg, m, p, label, espColors.mob)
                end
            end
        end
    end
    if cfg.espZones and zones then
        espFolder(pg, keep, origin, maxD, zones:FindFirstChild("RewardZoneCenters"), espColors.zone, "Zone: ")
        espFolder(pg, keep, origin, maxD, zones:FindFirstChild("PvpZones"), espColors.pvp, "PvP: ")
    end
    if cfg.espGold and zones then
        espFolder(pg, keep, origin, maxD, zones:FindFirstChild("GoldObjects"), espColors.gold, "Gold: ")
    end
    if cfg.espPortals then
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("Islands"), espColors.portal, "Island: ")
    end
    if cfg.espLyfa then
        espFolder(pg, keep, origin, maxD, workspace:FindFirstChild("LyfaSpots"), espColors.lyfa, "Lyfa: ")
    end
    espPrune(keep)
end

-- ════════════════════════ GAME ACTIONS ════════════════════════

local function flipAuto(remoteName, enabled)
    local isFarm = remoteName == "AutoFarmToggleRequest"
    local unlockedAttr = isFarm and "AutoFarmUnlocked" or "AutoTrainUnlocked"
    if enabled == true and LP:GetAttribute(unlockedAttr) == false then
        return false, (isFarm and "Auto Farm" or "Auto Train") .. " not unlocked yet"
    end
    local attr = isFarm and "AutoFarmAckedAction" or "AutoTrainAckedAction"
    local acked = tonumber(LP:GetAttribute(attr)) or 0
    local ok, err = fire(remoteName, enabled == true, acked + 1)
    return ok, ok and (enabled and "auto ON sent" or "auto OFF sent") or tostring(err)
end

local function claimDaily(preState)
    local res, err = runAction("GetRewardState", "ClaimDailyReward", nil, preState)
    return res, res and responseLine(res) or (err or "no data")
end

local function claimPlaytimeAll(preState)
    local res, err = runAction("GetRewardState", "ClaimAllPlaytimeRewards", nil, preState)
    return res, res and responseLine(res) or (err or "no data")
end

local function claimMail()
    local st = getState("GetMailState", 0)
    local id = nextMailId(st)
    if id == nil then return nil, "no mail" end
    local res, err = runAction("GetMailState", "ClaimMail", { id }, st)
    return res, res and responseLine(res) or (err or "no data")
end

local function claimTasks()
    local t = getState("GetTaskState", 0)
    if type(t) ~= "table" then return nil end
    for _, board in ipairs({ t.Daily, t.Weekly }) do
        if type(board) == "table" then
            for _, taskId in ipairs(board.hand or {}) do
                local prog = board.progress and board.progress[taskId]
                local claimed = board.claimed and board.claimed[taskId]
                if not claimed and type(prog) == "table" and tonumber(prog.current) and tonumber(prog.target) and tonumber(prog.current) >= tonumber(prog.target) then
                    local res = runAction("GetTaskState", "ClaimTask", { taskId }, t)
                    if type(res) == "table" and res.ok == true then
                        return res, "task " .. tostring(taskId)
                    end
                end
            end
        end
    end
    return nil
end

local function hasClaimablePlaytime(r)
    if type(r) ~= "table" or type(r.playtimeClaimed) ~= "table" then return false end
    local sec = tonumber(r.playtimeSeconds) or 0
    for key, claimed in pairs(r.playtimeClaimed) do
        if claimed == false then
            local mins = tonumber(tostring(key):match("PLAYTIME_(%d+)_MIN"))
            if mins and sec >= mins * 60 then return true end
        end
    end
    return false
end

local function findZoneTrainPrompt(modelName)
    local zones = workspace:FindFirstChild("Zones")
    local rz = zones and zones:FindFirstChild("RewardZones")
    local model = rz and rz:FindFirstChild(modelName)
    if not model then return nil, nil end
    local fallback = nil
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            if d.Enabled then
                local host = d.Parent and d.Parent:IsA("BasePart") and d.Parent or safePart(model)
                return d, host
            elseif not fallback then
                fallback = d
            end
        end
    end
    if fallback then
        local host = fallback.Parent and fallback.Parent:IsA("BasePart") and fallback.Parent or safePart(model)
        return fallback, host
    end
    return nil, safePart(model)
end

local function goToBestZone()
    local tz = S.data.TrainingZoneData
    if not (tz and type(tz.GetOrdered) == "function") then return false, "TrainingZoneData unavailable" end
    local level = tonumber(LP:GetAttribute("PlayerLevel")) or 0
    local island = LP:GetAttribute("CurrentIsland")
    local best = pickBestZone(tz.GetOrdered(), level, island) or pickBestZone(tz.GetOrdered(), level, nil)
    if not best then return false, "no unlocked zone found" end
    local activeAttr = best.activeAttribute or best.attribute
    if activeAttr and LP:GetAttribute(activeAttr) == true and LP:GetAttribute("XpTrainingActive") == true then
        return true, "training at " .. tostring(best.displayName) .. " (x" .. tostring(best.multiplier) .. ")"
    end
    local prompt, promptPart = findZoneTrainPrompt(best.modelName)
    local p = promptPart
    if not p then
        local zones = workspace:FindFirstChild("Zones")
        local centers = zones and zones:FindFirstChild("RewardZoneCenters")
        p = safePart(centers and centers:FindFirstChild(best.modelName))
    end
    if not p then return false, "zone part not found: " .. tostring(best.modelName) end
    local maxDist = prompt and math.max(6, (tonumber(prompt.MaxActivationDistance) or 12) - 3) or 10
    local moved = false
    if (myPos() - p.Position).Magnitude > maxDist then
        tpTo(p.Position + Vector3.new(0, 3, 4), p.Position)
        moved = true
    end
    if prompt and type(fireproximityprompt) == "function" then
        if moved then task.wait(0.18) end
        pcall(fireproximityprompt, prompt)
    end
    return true, (moved and "moved & entered " or "entered ") .. tostring(best.displayName) .. " (x" .. tostring(best.multiplier) .. ")"
end

local function goToBestGoldObject()
    local god = S.data.GoldObjectData
    if not (god and type(god.GetOrdered) == "function") then return false, "GoldObjectData unavailable" end
    local level = tonumber(LP:GetAttribute("PlayerLevel")) or 0
    local island = LP:GetAttribute("CurrentIsland")
    local best = pickBestZone(god.GetOrdered(), level, island) or pickBestZone(god.GetOrdered(), level, nil)
    if not best then return false, "no unlocked gold object found" end
    local model = type(god.FindModel) == "function" and god.FindModel(workspace, best.key) or nil
    if not model then
        local zones = workspace:FindFirstChild("Zones")
        local gold = zones and zones:FindFirstChild("GoldObjects")
        model = gold and gold:FindFirstChild(best.modelName or best.key)
    end
    local p = model and (best.strikePart and model:FindFirstChild(best.strikePart, true) or safePart(model)) or nil
    if not (p and p:IsA("BasePart")) then p = safePart(model) end
    if not p then return false, "gold object part not found: " .. tostring(best.modelName or best.key) end
    if (myPos() - p.Position).Magnitude <= 12 then
        return true, "already at " .. tostring(best.displayName) .. " (x" .. tostring(best.multiplier) .. ")"
    end
    tpTo(p.Position + Vector3.new(0, 3, 6), p.Position)
    return true, "moved to " .. tostring(best.displayName) .. " (x" .. tostring(best.multiplier) .. ")"
end

local function isMobAlive(mob)
    local st = mob:GetAttribute("MobState")
    if st == "Dead" or st == "Respawning" then return false end
    local hum = mob:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return false end
    return true
end

local function farmTpStep()
    local target = S.cfg.farmTpTarget or "Best Gold Object"
    if target == "Best Gold Object" then
        local ok = goToBestGoldObject()
        return ok
    end
    local maxD = tonumber(S.cfg.farmTpRange) or 1500
    local origin = myPos()
    if target == "Mobs" then
        local folder = workspace:FindFirstChild("Mobs")
        if not folder then return false end
        local myLv = tonumber(LP:GetAttribute("PlayerLevel")) or 0
        local maxLvCfg = tonumber(S.cfg.farmMaxMobLevel) or 0
        local maxLv = maxLvCfg > 0 and maxLvCfg or (myLv + 5)
        local best, bestD = nil, maxD + 1
        for _, mob in ipairs(listChildren(folder)) do
            if isMobAlive(mob) then
                local mobLv = tonumber(mob:GetAttribute("MobLevel")) or 0
                if mobLv <= 0 or mobLv <= maxLv then
                    local p = safePart(mob)
                    if p then
                        local d = (p.Position - origin).Magnitude
                        if d <= maxD and d < bestD then
                            best, bestD = p, d
                        end
                    end
                end
            end
        end
        if not best then return false end
        if bestD > 10 then
            tpTo(best.Position + Vector3.new(0, 3, 6), best.Position)
            return true
        end
        return false
    end
    -- Nearest Gold Object
    local zones = workspace:FindFirstChild("Zones")
    local folder = zones and zones:FindFirstChild("GoldObjects")
    if not folder then return false end
    local best, bestD = nil, maxD + 1
    for _, inst in ipairs(listChildren(folder)) do
        local p = safePart(inst)
        if p then
            local d = (p.Position - origin).Magnitude
            if d <= maxD and d < bestD then
                best, bestD = p, d
            end
        end
    end
    if not best then return false end
    if bestD > 10 then
        tpTo(best.Position + Vector3.new(0, 3, 6), best.Position)
        return true
    end
    return false
end

local function spendStatsStep()
    local st = getState("GetStatComputed", 0)
    if type(st) ~= "table" then return false end
    local pts = tonumber(st.points) or 0
    if pts <= 0 then return false end
    local chunk = math.min(pts, math.max(1, math.floor(tonumber(S.cfg.statAmount) or 1)))
    local target = S.cfg.statTarget or "strength"
    if S.cfg.statMode == "Balanced" then
        target = statNames[((S.balancedIdx - 1) % #statNames) + 1]
        S.balancedIdx += 1
        chunk = 1
    end
    local res = runAction("GetStatComputed", "SpendStatPoint", { target, chunk }, st)
    if type(res) == "table" and res.ok == true then
        pushClaimLog(string.format("stat +%d %s", chunk, target))
        return true
    end
    return false
end

local function autoUpgradeStep()
    local ud, ur = S.data.UpgradeData, S.utils.UpgradeRules
    if not (ud and ur and type(ud.GetOrderedIds) == "function") then return false end
    local ug = getState("GetUpgradeState", 0)
    local snap = snapshotOf(ug)
    if type(snap) ~= "table" then return false end
    local cur = cached("currencies", 2, function() return invoke("RequestCurrencies") end)
    local gold = type(cur) == "table" and tonumber(cur.gold) or nil
    if gold == nil then return false end
    local sections = snap.sectionsUnlocked or {}
    local slots = snap.upgrades or {}
    local playerLv = tonumber(snap.playerLevel) or tonumber(LP:GetAttribute("PlayerLevel")) or 0
    local bestId, bestCost = nil, math.huge

    for _, id in ipairs(ud.GetOrderedIds()) do
        local okD, def = pcall(ud.GetDefinition, id)
        if okD and type(def) == "table" and sections[def.section] == true then
            local slot = slots[id] or { level = 0, unlocked = false }
            if not slot.unlocked then
                local okP, prob = pcall(ur.GetUnlockProblem, ud, id, {
                    sectionUnlocked = true,
                    unlocked = false,
                    playerLevel = playerLv,
                    techniquesLearned = snap.techniquesLearned,
                })
                if okP and prob == nil then
                    local res = runAction("GetUpgradeState", "UnlockUpgrade", { id }, ug)
                    if type(res) == "table" and res.ok == true then
                        pushClaimLog("unlocked " .. id)
                        return true
                    end
                end
            else
                local okP, prob, cost = pcall(ur.GetBuyProblem, ud, id, {
                    sectionUnlocked = true,
                    unlocked = true,
                    level = tonumber(slot.level) or 0,
                    maxLevelBonus = tonumber(slot.maxLevelBonus) or 0,
                    goldDiscount = tonumber(slot.goldDiscount) or 0,
                    balance = gold,
                })
                if okP and prob == nil and type(cost) == "number" and cost < bestCost then
                    bestId, bestCost = id, cost
                end
            end
        end
    end
    if bestId then
        local res = runAction("GetUpgradeState", "BuyUpgrade", { bestId }, ug)
        if type(res) == "table" and res.ok == true then
            invalidate("currencies")
            pushClaimLog("upgrade " .. bestId .. " (-" .. fmtNum(bestCost) .. ")")
            return true
        end
    end
    return false
end

local function weaponScore(inst)
    local wd = S.data.WeaponData
    local def = wd and type(wd.GetWeapon) == "function" and wd.GetWeapon(inst.weaponId) or nil
    if type(def) ~= "table" then return 0, nil end
    local rar = tostring(def.rarity or "")
    if rar == "" then return 0, nil end
    local stats = def.weaponStats or {}
    local statSum = 0
    if type(stats) == "table" then
        for _, v in pairs(stats) do statSum += tonumber(v) or 0 end
    end
    local lv = tonumber(inst.level) or 1
    local qBonus = inst.quality == "Mythic" and 50 or inst.quality == "Legendary" and 30 or inst.quality == "Epic" and 18 or inst.quality == "Rare" and 10 or inst.quality == "Great" and 4 or 0
    return rarityRank(rar) * 1000 + statSum * 10 + lv * 5 + qBonus, rar
end

local function autoEquipBestWeapon()
    local inv = getState("GetInventoryState", 0)
    if type(inv) ~= "table" or type(inv.weapons) ~= "table" then return false end
    local eqId = inv.equippedWeaponInstanceId
    local bestInst, bestScore, eqScore = nil, -1, -1
    for _, w in pairs(inv.weapons) do
        if type(w) == "table" and type(w.instanceId) == "string" then
            local sc = weaponScore(w)
            if w.instanceId == eqId then eqScore = sc end
            if sc > bestScore then bestInst, bestScore = w, sc end
        end
    end
    if bestInst and bestInst.instanceId ~= eqId and bestScore > eqScore then
        local res = runAction("GetInventoryState", "EquipWeapon", { bestInst.instanceId }, inv)
        if type(res) == "table" and res.ok == true then
            pushClaimLog("equipped " .. tostring(bestInst.weaponId))
            return true
        end
    end
    return false
end

local function autoLootChests()
    local inv = getState("GetInventoryState", 0)
    local lc = getState("GetLootChests", 0)
    if type(inv) ~= "table" or type(lc) ~= "table" or type(lc.chests) ~= "table" then return false end
    local ack = (tonumber(inv.chestAckedAction) or 0) + 1
    for chestId, chest in pairs(lc.chests) do
        if type(chest) == "table" and type(chest.items) == "table" and #chest.items > 0 then
            local res = invoke("TakeLootChestItem", chest.chestId or chestId, 1, ack)
            if type(res) == "table" and res.ok == true then
                invalidate("state:GetInventoryState")
                invalidate("state:GetLootChests")
                pushClaimLog("chest item taken")
                return true
            end
        end
    end
    return false
end

local function autoOpenGifts()
    local inv = getState("GetInventoryState", 0)
    if type(inv) ~= "table" or type(inv.gifts) ~= "table" then return false end
    for giftKey, count in pairs(inv.gifts) do
        if (tonumber(count) or 0) > 0 then
            local res = runAction("GetInventoryState", "OpenGift", { giftKey }, inv)
            if type(res) == "table" and res.ok == true then
                pushClaimLog("gift " .. tostring(giftKey))
                return true
            end
        end
    end
    return false
end

local function autoSellStep()
    -- Fail closed: never sell unless inventory state is fresh and readable
    local inv = getState("GetInventoryState", 0)
    if type(inv) ~= "table" or type(inv.weapons) ~= "table" then return false end
    local threshold = rarityRank(S.cfg.autoSellBelow or "Common")
    if threshold <= 0 then return false end
    local eqId = inv.equippedWeaponInstanceId
    local list = {}
    for _, w in pairs(inv.weapons) do
        if type(w) == "table" and type(w.instanceId) == "string" and w.instanceId ~= eqId and not w.equipped and not w.aura and not w.equippedAura and not w.locked then
            local _, rar = weaponScore(w)
            local rank = rarityRank(rar)
            if rank > 0 and rank < threshold then
                list[#list + 1] = w.instanceId
            end
        end
    end
    if #list == 0 then return false end
    local res = runAction("GetInventoryState", "SellInventoryItems", { { weapons = list } }, inv)
    if type(res) == "table" and res.ok == true then
        pushClaimLog("sold " .. #list .. " weapon(s)")
        return true
    end
    return false
end

local function autoRaceRollStep()
    -- Fail closed: stop on missing state, missing tokens, or refusal; never keep worse rarity
    if LP:GetAttribute("RacesFeatureUnlocked") ~= true then return false end
    local rd = S.data.RaceData
    local races = rd and rd.Races
    if type(races) ~= "table" then return false end
    local inv = getState("GetInventoryState", 0)
    if type(inv) ~= "table" then return false end
    local tokens = type(inv.tokens) == "table" and (tonumber(inv.tokens.raceToken) or 0) or 0
    local rs = getState("GetRaceState", 0)
    if type(rs) ~= "table" then return false end
    local curId = rs.effective and rs.effective.raceId or LP:GetAttribute("RaceId")
    local curRar = races[curId] and races[curId].rarity or "Common"
    local curRank = rarityRank(curRar)
    local targetRank = rarityRank(S.cfg.raceTargetRarity or "Mythic")
    if curRank >= targetRank then
        S.cfg.autoRaceRoll = false
        if S.uiChk.autoRaceRoll then S.uiChk.autoRaceRoll:set_value(false, true) end
        pushClaimLog("race target reached: " .. tostring(curId))
        return false
    end
    if tokens <= 0 then
        S.cfg.autoRaceRoll = false
        if S.uiChk.autoRaceRoll then S.uiChk.autoRaceRoll:set_value(false, true) end
        pushClaimLog("race roll stopped: no tokens")
        return false
    end
    local res = runAction("GetRaceState", "RollRace", { 1 }, rs)
    if type(res) ~= "table" or res.ok ~= true then
        S.cfg.autoRaceRoll = false
        if S.uiChk.autoRaceRoll then S.uiChk.autoRaceRoll:set_value(false, true) end
        pushClaimLog("race roll " .. responseLine(res))
        return false
    end
    local choice = res.choice or (res.roll and res.roll.choice)
    local options = choice and choice.options or res.options
    local bestIdx, bestRank, bestId = nil, curRank, nil
    if type(options) == "table" then
        for i, opt in ipairs(options) do
            local rId = type(opt) == "table" and (opt.raceId or opt.id) or opt
            local rDef = races[rId]
            local rank = rDef and rarityRank(rDef.rarity) or 0
            if rank > bestRank then
                bestIdx, bestRank, bestId = i, rank, rId
            end
        end
    end
    if bestIdx and bestRank > curRank then
        local keep = runAction("GetRaceState", "KeepRace", { bestIdx }, res.snapshot)
        if type(keep) == "table" and keep.ok == true then
            pushClaimLog("kept race: " .. tostring(bestId))
            return true
        end
    end
    return true
end

local function autoRebirthStep()
    if LP:GetAttribute("RebirthFeatureUnlocked") ~= true then return false end
    local rb = getState("GetRebirthState", 0)
    local rr, rbd = S.utils.RebirthRules, S.data.RebirthData
    if not (type(rb) == "table" and rr and rbd) then return false end
    local okN, nxt = pcall(rr.GetNext, rr.Read(rb))
    if not okN or nxt == nil then return false end
    local def = rbd.Get(nxt)
    if type(def) ~= "table" then return false end
    local level = tonumber(LP:GetAttribute("PlayerLevel")) or 0
    local minLv = math.max(tonumber(S.cfg.rebirthMinLevel) or 150, tonumber(def.requiredLevel) or 150)
    if level < minLv then return false end
    local cur = cached("currencies", 2, function() return invoke("RequestCurrencies") end)
    local gold = type(cur) == "table" and tonumber(cur.gold) or 0
    if gold < (tonumber(def.goldCost) or math.huge) then return false end
    local res = runAction("GetRebirthState", "RequestRebirth", nil, rb)
    if type(res) == "table" and res.ok == true then
        invalidate("currencies")
        pushClaimLog("rebirth #" .. tostring(nxt))
        return true
    end
    return false
end

local function claimMainQuestChapters()
    local claimed = 0
    for k, v in pairs(LP:GetAttributes()) do
        if v == false and k:match("^MainQuest.*Chapter%d+RewardClaimed$") then
            local chapterId = k:gsub("^MainQuest", ""):gsub("RewardClaimed$", "")
            local res = invoke("ClaimMainQuestChapterReward", chapterId, 1)
            if type(res) == "table" and res.ok == true then
                claimed += 1
                pushClaimLog("quest " .. chapterId)
                break
            end
        end
    end
    return claimed > 0
end

local function serverHop()
    local ok, body = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if not ok or type(body) ~= "string" then return false, "server list request failed" end
    local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
    if not okJ or type(data) ~= "table" or type(data.data) ~= "table" then return false, "invalid server list" end
    for _, srv in ipairs(data.data) do
        if type(srv) == "table" and srv.id ~= game.JobId and (tonumber(srv.playing) or 0) < (tonumber(srv.maxPlayers) or 0) then
            pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, srv.id, LP)
            return true, "hopping to " .. tostring(srv.id):sub(1, 8)
        end
    end
    return false, "no open server found"
end

-- ════════════════════════ UI ════════════════════════

local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.new) ~= "function" then
    local okU, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
    end)
    if okU and type(body) == "string" then
        local fn = loadstring(body, "=nsmw-gui")
        if fn then
            local okM, mod = pcall(fn)
            if okM and type(mod) == "table" then guiLib = mod end
        end
    end
end
if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.new) ~= "function" then
    return "NSMW RPG INCREMENTAL: UI library unavailable"
end

G.NSMW_GUI = guiLib
local ui = guiLib.new({
    title = "NSMW  ·  RPG Incremental",
    config_path = "NSMW_UI/rpgincremental_ui.json",
    on_unload = function() if S.unload then S.unload() end end,
})
S.window = ui

local function toast(msg)
    if ui and msg and msg ~= "" then
        ui:notify({ title = "RPG Incremental", text = tostring(msg), duration = 2.4 })
    end
end

local function addToggle(group, key, title, cb, desc)
    local w = group:create_toggle(key, {
        title = title,
        description = desc,
        default = S.cfg[key] == true,
        callback = function(v)
            if S.dead then return end
            S.cfg[key] = v
            if cb then cb(v) end
        end,
    })
    S.uiChk[key] = w
    S.cfg[key] = w:get_value() == true
    return w
end

local function addSlider(group, key, title, mn, mx, inc, suffix, cb)
    local w = group:create_slider(key, {
        title = title,
        minimum = mn,
        maximum = mx,
        default = S.cfg[key],
        increment = inc,
        rounding = true,
        suffix = suffix,
        callback = function(v)
            if S.dead then return end
            S.cfg[key] = v
            if cb then cb(v) end
        end,
    })
    S.uiChk[key] = w
    S.cfg[key] = tonumber(w:get_value()) or S.cfg[key]
    return w
end

local function addDropdown(group, key, title, options, cb)
    local w = group:create_dropdown(key, {
        title = title,
        options = options,
        default = S.cfg[key] or options[1],
        callback = function(v)
            if S.dead then return end
            S.cfg[key] = v
            if cb then cb(v) end
        end,
    })
    S.uiChk[key] = w
    local v = w:get_value()
    if v ~= nil then S.cfg[key] = v end
    return w
end

local function addButton(group, title, text, fn)
    return group:create_button({
        title = title,
        button_text = text,
        callback = function()
            if S.dead then return end
            local ok, msg = fn()
            if msg then toast(msg) end
            return ok
        end,
    })
end

local function makeHud()
    local hud = ui:create_hud({
        name = "RPGIncrementalHUD",
        width = 262,
        height = 44,
        detail_height = 200,
        position_key = "RPGIncrementalHUD",
    })
    local head, detail = hud.head, hud.detail
    local right = Enum.TextXAlignment.Right
    ui:inline_icon(head, "bolt", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "RPG Inc", 35, 12, 100, 15, nil, true)
    hud.state = hud:label(head, "Idle", 135, 12, 75, 13, right, true)
    hud.level = hud:label(detail, "Lv -", 14, 10, 122, 14, nil, true)
    hud.island = hud:label(detail, "-", 138, 10, 110, 13, right, true)
    hud.xpBar = hud:meter(detail, 14, 34, 234)
    hud:label(detail, "Gold", 14, 44, 70, 12)
    hud.gold = hud:label(detail, "-", 14, 62, 74, 14, nil, true)
    hud:label(detail, "Crystal", 90, 44, 70, 12)
    hud.crystal = hud:label(detail, "-", 90, 62, 74, 14, nil, true)
    hud:label(detail, "Power", 166, 44, 82, 12)
    hud.power = hud:label(detail, "-", 166, 62, 82, 14, nil, true)
    hud:label(detail, "Race", 14, 86, 60, 12)
    hud.race = hud:label(detail, "-", 76, 86, 172, 13, right, true)
    hud:label(detail, "Zone", 14, 106, 60, 12)
    hud.zone = hud:label(detail, "-", 76, 106, 172, 13, right, true)
    hud:label(detail, "Auto", 14, 126, 60, 12)
    hud.auto = hud:label(detail, "-", 76, 126, 172, 13, right, true)
    hud:label(detail, "Rebirth", 14, 146, 60, 12)
    hud.rebirth = hud:label(detail, "-", 76, 146, 172, 13, right, true)
    hud:label(detail, "XP / Pts", 14, 166, 68, 12)
    hud.xpPct = hud:label(detail, "-", 84, 166, 164, 13, right, true)
    S.hud = hud
    return hud
end

local function targetOptions()
    local out = { LP.DisplayName }
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then out[#out + 1] = p.DisplayName end
    end
    return out
end

local function buildHomeTab()
    local tab = ui:create_tab("Home", "file:panels", "Main")
    local gHud = tab:create_group("HUD & Live Stats", "left")
    addToggle(gHud, "hudOn", "Show Mini HUD", function(v)
        if S.hud then S.hud:set_visible(v) end
    end, "Floating status card")
    S.lblStats = gHud:create_label({ title = "Profile", text = "-" })
    S.lblGetters = gHud:create_label({ title = "State", text = "-" })
    addButton(gHud, "Refresh All State", "Refresh", function()
        for k in pairs(S.cache) do invalidate(k) end
        S.lastError = nil
        return true, "state cache cleared"
    end)

    local gPlayers = tab:create_group("Player & Profile", "right")
    S.lblSelf = gPlayers:create_label({ title = "Self", text = "-" })
    S.profileDropdown = addDropdown(gPlayers, "profileTarget", "Target Player", targetOptions())
    addButton(gPlayers, "Read Target Profile", "Read", function()
        local target = LP
        for _, p in ipairs(Players:GetPlayers()) do
            if p.DisplayName == S.cfg.profileTarget or p.Name == S.cfg.profileTarget then
                target = p
                break
            end
        end
        local prof = invoke("GetPlayerProfile", target.UserId)
        if type(prof) ~= "table" then return false, "profile unavailable" end
        local race = type(prof.race) == "table" and (prof.race.id or prof.race.raceId or prof.race.name) or prof.race or "-"
        S.lblSelf:set_text(string.format("%s (@%s) · Lv %s · Race %s · Rebirth %s · stats %d · boards %d",
            tostring(prof.displayName or target.DisplayName), tostring(target.Name),
            tostring(target:GetAttribute("PlayerLevel") or "-"), tostring(race),
            tostring(prof.rebirths or 0), countEntries(prof.stats), countEntries(prof.boards)))
        return true, "loaded profile for " .. target.DisplayName
    end)
    S.lblPlayerList = gPlayers:create_label({ title = "Server", text = "-" })
end

local function buildFarmTab()
    local tab = ui:create_tab("Farm", "file:bolt", "Main")
    local gAuto = tab:create_group("Game Auto Switches", "left")
    S.lblAuto = gAuto:create_label({ title = "Status", text = "-" })
    S.cfg.autoTrainOn = LP:GetAttribute("AutoTrainEnabled") == true
    S.cfg.autoFarmOn = LP:GetAttribute("AutoFarmEnabled") == true
    addToggle(gAuto, "autoTrainOn", "Auto Train", function(v)
        if not v and LP:GetAttribute("XpTrainingActive") == true then
            fire("TrainingCancelInput")
        end
        if v == (LP:GetAttribute("AutoTrainEnabled") == true) then return end
        S.autoSent.autoTrainOn = { value = v, at = os.clock() }
        local ok, msg = flipAuto("AutoTrainToggleRequest", v)
        if not ok then toast(msg) end
    end, "Official AutoTrainToggleRequest switch")
    addToggle(gAuto, "autoFarmOn", "Auto Farm", function(v)
        if v == (LP:GetAttribute("AutoFarmEnabled") == true) then return end
        S.autoSent.autoFarmOn = { value = v, at = os.clock() }
        local ok, msg = flipAuto("AutoFarmToggleRequest", v)
        if not ok then toast(msg) end
    end, "Official AutoFarmToggleRequest switch")
    addButton(gAuto, "Flip Auto Train", "Flip", function()
        local nxt = not (LP:GetAttribute("AutoTrainEnabled") == true)
        S.autoSent.autoTrainOn = { value = nxt, at = os.clock() }
        local ok, msg = flipAuto("AutoTrainToggleRequest", nxt)
        if ok then
            S.cfg.autoTrainOn = nxt
            if S.uiChk.autoTrainOn then S.uiChk.autoTrainOn:set_value(nxt, true) end
        end
        return ok, msg
    end)
    addButton(gAuto, "Flip Auto Farm", "Flip", function()
        local nxt = not (LP:GetAttribute("AutoFarmEnabled") == true)
        S.autoSent.autoFarmOn = { value = nxt, at = os.clock() }
        local ok, msg = flipAuto("AutoFarmToggleRequest", nxt)
        if ok then
            S.cfg.autoFarmOn = nxt
            if S.uiChk.autoFarmOn then S.uiChk.autoFarmOn:set_value(nxt, true) end
        end
        return ok, msg
    end)

    local gMove = tab:create_group("Zone & Target Teleport", "right")
    addButton(gMove, "Go To Best XP Zone", "Go", goToBestZone)
    addButton(gMove, "Go To Best Gold Object", "Go", goToBestGoldObject)
    addToggle(gMove, "autoBestZone", "Auto Best XP Zone", function(v)
        if v and S.cfg.autoFarmTp then
            S.cfg.autoFarmTp = false
            if S.uiChk.autoFarmTp then S.uiChk.autoFarmTp:set_value(false, true) end
        end
    end, "Keep character at highest unlocked XP zone on current island")
    addToggle(gMove, "autoFarmTp", "Gold / Mob Farm TP", function(v)
        if v and S.cfg.autoBestZone then
            S.cfg.autoBestZone = false
            if S.uiChk.autoBestZone then S.uiChk.autoBestZone:set_value(false, true) end
        end
    end, "Teleport to Best Gold Object, Nearest Gold, or Alive Mobs")
    addDropdown(gMove, "farmTpTarget", "Farm Target", { "Best Gold Object", "Nearest Gold", "Mobs" })
    addSlider(gMove, "farmMaxMobLevel", "Max Mob Level (0=Lv+5)", 0, 500, 5, "")
    addSlider(gMove, "farmTpRange", "Farm TP Range", 100, 5000, 100, "m")
end

local function buildProgressionTab()
    local tab = ui:create_tab("Progression", "file:bolt", "Main")
    local gStats = tab:create_group("Stats & Upgrades", "left")
    S.lblProg = gStats:create_label({ title = "Progress", text = "-" })
    addToggle(gStats, "autoStats", "Auto Spend Stat Points", nil, "Spends unspent points automatically")
    addDropdown(gStats, "statMode", "Stat Mode", { "Single", "Balanced" })
    addDropdown(gStats, "statTarget", "Target Stat", statNames)
    addSlider(gStats, "statAmount", "Chunk Size", 1, 50, 1, "")
    addButton(gStats, "Spend Stat Points Now", "Spend", function()
        local res, err = runAction("GetStatComputed", "SpendStatPoint", {
            S.cfg.statTarget or "strength",
            math.max(1, math.floor(tonumber(S.cfg.statAmount) or 1)),
        })
        return type(res) == "table" and res.ok == true, res and ("spend: " .. responseLine(res)) or err
    end)
    addToggle(gStats, "autoUpgrades", "Auto Upgrades", nil, "Unlocks and buys cheapest affordable upgrade in unlocked sections")
    addButton(gStats, "Read Upgrades", "Read", function()
        local snap = snapshotOf(getState("GetUpgradeState", 0))
        if type(snap) ~= "table" then return false, "upgrade state unavailable" end
        local parts = {}
        for id, info in pairs(snap.upgrades or {}) do
            if type(info) == "table" then
                parts[#parts + 1] = string.format("%s=%s", tostring(id), tostring(info.level or info.unlocked or "-"))
            end
        end
        table.sort(parts)
        S.lblProg:set_text(string.format("Lv %s · %s", tostring(snap.playerLevel or "?"), #parts > 0 and table.concat(parts, ", ") or "none"))
        return true, "upgrades loaded"
    end)

    local gRace = tab:create_group("Race & Rebirth", "right")
    S.lblRace = gRace:create_label({ title = "Race", text = "-" })
    S.lblRebirth = gRace:create_label({ title = "Rebirth", text = "-" })
    addToggle(gRace, "autoRaceRoll", "Auto Race Roll", nil, "Spends race tokens until rarity target; never keeps a downgrade")
    addDropdown(gRace, "raceTargetRarity", "Target Rarity", rarityNames)
    addToggle(gRace, "autoRebirth", "Auto Rebirth", nil, "Only runs when unlocked, at min level, and enough gold")
    addSlider(gRace, "rebirthMinLevel", "Min Rebirth Level", 150, 500, 10, "")
    addButton(gRace, "Read Race", "Read", function()
        local res = getState("GetRaceState", 0)
        if type(res) ~= "table" then return false, "race state unavailable" end
        local eff = res.effective or {}
        S.lblRace:set_text(string.format("Race: %s Lv %s · rolls %s · slots %d",
            tostring(eff.raceId or "-"), tostring(eff.level or "-"),
            tostring((res.state and res.state.rolls) or 0), countEntries(res.state and res.state.slots)))
        return true, "race loaded"
    end)
    addButton(gRace, "Read Rebirth", "Read", function()
        local res = getState("GetRebirthState", 0)
        if type(res) ~= "table" then return false, "rebirth state unavailable" end
        S.lblRebirth:set_text(string.format("Rebirths: %s · tree entries: %d", tostring(res.count or 0), countEntries(res.tree)))
        return true, "rebirth loaded"
    end)
end

local function buildClaimsTab()
    local tab = ui:create_tab("Claims", "file:bolt", "Main")
    local gClaims = tab:create_group("Auto Claims (Independent)", "left")
    S.lblClaims = gClaims:create_label({ title = "Recent", text = "-" })
    addToggle(gClaims, "autoClaims", "Auto Daily & Playtime", nil, "Claims daily reward and ready playtime milestones")
    addToggle(gClaims, "autoMail", "Auto Claim Mail", nil, "Claims unclaimed announced mail")
    addToggle(gClaims, "autoTasks", "Auto Claim Tasks", nil, "Claims completed daily and weekly tasks")
    addToggle(gClaims, "autoAfk", "Auto Claim AFK Rewards", nil, "Claims offline training rewards when ready")
    addToggle(gClaims, "autoQuests", "Auto Claim Quest Chapters", nil, "Claims finished main quest chapter rewards")

    local gManual = tab:create_group("Manual Claims & Codes", "right")
    addButton(gManual, "Claim Daily Reward", "Claim", function()
        local res, msg = claimDaily()
        return type(res) == "table" and res.ok == true, msg
    end)
    addButton(gManual, "Claim All Playtime", "Claim", function()
        local res, msg = claimPlaytimeAll()
        return type(res) == "table" and res.ok == true, msg
    end)
    addButton(gManual, "Claim Next Mail", "Claim", function()
        local res, msg = claimMail()
        return type(res) == "table" and res.ok == true, msg
    end)
    addButton(gManual, "Claim Quest Chapter", "Claim", function()
        local ok = claimMainQuestChapters()
        return ok, ok and "claimed quest chapter reward" or "no claimable chapter reward"
    end)
    S.codeBox = gManual:create_textbox({ title = "Redeem Code", placeholder = "CODE" })
    addButton(gManual, "Redeem Code", "Redeem", function()
        local code = S.codeBox and tostring(S.codeBox:get_value() or ""):gsub("%s+", "") or ""
        if code == "" then return false, "enter a code first" end
        local res = invoke("RedeemCode", code)
        return type(res) == "table" and res.ok == true, "redeem: " .. responseLine(res)
    end)
end

local function buildInventoryTab()
    local tab = ui:create_tab("Inventory", "file:panels", "Main")
    local gAuto = tab:create_group("Auto Inventory", "left")
    addToggle(gAuto, "autoEquipBest", "Auto Equip Best Weapon", nil, "Equips highest rarity/stat weapon in inventory")
    addToggle(gAuto, "autoLootChests", "Auto Loot Chests", nil, "Takes items from available loot chests")
    addToggle(gAuto, "autoOpenGifts", "Auto Open Gifts", nil, "Opens any gift boxes in inventory")
    addToggle(gAuto, "autoSell", "Auto Sell Weapons", nil, "OFF by default. Never sells equipped, aura'd, or >= threshold")
    addDropdown(gAuto, "autoSellBelow", "Sell Below Rarity", rarityNames)
    S.lblInv = gAuto:create_label({ title = "Inventory", text = "-" })
    addButton(gAuto, "Read Inventory", "Read", function()
        local res = getState("GetInventoryState", 0)
        if type(res) ~= "table" then return false, "inventory unavailable" end
        S.lblInv:set_text(string.format("Weapons %d · Auras %d · Tomes %d · Keys %d · Orbs %d · Gifts %d · Best Lv %s",
            countEntries(res.weapons), countEntries(res.auras), countEntries(res.tomes),
            countEntries(res.keys), countEntries(res.orbs), countEntries(res.gifts), tostring(res.highestLevel or "-")))
        return true, "inventory loaded"
    end)

    local gStatic = tab:create_group("Database Viewer", "right")
    S.lblDb = gStatic:create_label({ title = "Data", text = "-" })
    addDropdown(gStatic, "dbKind", "Category", { "Weapons", "Auras", "Races", "Islands", "Mobs", "Upgrades" })
    addButton(gStatic, "Show Data", "Read", function()
        local kind = S.cfg.dbKind or "Weapons"
        local lines = {}
        local d = S.data
        if kind == "Weapons" then
            local map = d.WeaponData and type(d.WeaponData.GetWeapons) == "function" and d.WeaponData.GetWeapons() or {}
            for k, w in pairs(map) do
                lines[#lines + 1] = string.format("%s [%s] %s cd=%s", tostring(w.name or k), tostring(w.rarity or "-"), tostring(w.id or "-"), tostring(w.cooldown or "-"))
            end
        elseif kind == "Auras" then
            lines = d.AuraData and type(d.AuraData.GetOrderedKeys) == "function" and table.clone(d.AuraData.GetOrderedKeys()) or {}
        elseif kind == "Races" then
            for k, r in pairs(d.RaceData and d.RaceData.Races or {}) do
                lines[#lines + 1] = string.format("%s [%s]", tostring(r.displayName or k), tostring(r.rarity or "-"))
            end
        elseif kind == "Islands" then
            for k, i in pairs(d.IslandData and d.IslandData.Islands or {}) do
                lines[#lines + 1] = string.format("%s (%s)", tostring(i.displayName or k), tostring(k))
            end
        elseif kind == "Mobs" then
            for k, m in pairs(d.MobData and d.MobData.Mobs or {}) do
                lines[#lines + 1] = string.format("%s [%s] Lv %s", tostring(m.displayName or k), tostring(m.kind or "-"), tostring(m.level or m.Level or "-"))
            end
        elseif kind == "Upgrades" then
            local ud = d.UpgradeData
            for _, id in ipairs(ud and type(ud.GetOrderedIds) == "function" and ud.GetOrderedIds() or {}) do
                local okD, def = pcall(ud.GetDefinition, id)
                lines[#lines + 1] = string.format("%s (%s) max=%s reqLv=%s", tostring(okD and def and def.name or id), tostring(id), tostring(okD and def and def.maxLevel or "-"), tostring(okD and def and def.requiredPlayerLevel or "-"))
            end
        end
        table.sort(lines)
        S.lblDb:set_text(#lines > 0 and table.concat(lines, "\n") or "empty")
        return true, kind .. ": " .. #lines .. " entries"
    end)
end

local function buildWorldTab()
    local tab = ui:create_tab("World & ESP", "file:visual", "Visuals")
    local gEsp = tab:create_group("ESP", "left")
    S.lblEsp = gEsp:create_label({ title = "Status", text = "-" })
    addToggle(gEsp, "espOn", "Enable ESP", nil, "BillboardGui markers above targets")
    addToggle(gEsp, "espMobs", "Mobs")
    addToggle(gEsp, "espZones", "Zones & PvP")
    addToggle(gEsp, "espGold", "Gold Objects")
    addToggle(gEsp, "espPortals", "Islands / Portals")
    addToggle(gEsp, "espLyfa", "Lyfa Spots")
    addSlider(gEsp, "espMaxDist", "Max Distance", 50, 2000, 50, "m")

    local gTravel = tab:create_group("Travel & World", "right")
    addDropdown(gTravel, "islandTarget", "Island", islandKeys())
    addButton(gTravel, "Travel To Portal", "Travel", function()
        local key = S.cfg.islandTarget or islandKeys()[1]
        if not key then return false, "no island data" end
        local res = invoke("TravelToPortal", key)
        return type(res) == "table" and res.ok == true, "travel: " .. responseLine(res)
    end)
    addButton(gTravel, "Set Offline Training Zone", "Set", function()
        local key = S.cfg.islandTarget or islandKeys()[1]
        local res, err = runAction("GetAfkRewardsState", "ChooseOfflineTrainingZone", { key })
        return type(res) == "table" and res.ok == true, res and ("zone: " .. responseLine(res)) or err
    end)
    S.lblWorld = gTravel:create_label({ title = "World", text = "-" })
    addButton(gTravel, "Scan World", "Scan", function()
        local mobs = listChildren(workspace:FindFirstChild("Mobs"))
        local chests = getState("GetLootChests", 0)
        S.lblWorld:set_text(string.format("Mobs: %d · Loot chests: %d · Players: %d",
            #mobs, type(chests) == "table" and countEntries(chests.chests) or 0, #Players:GetPlayers()))
        return true, "world scanned"
    end)
    S.lblRewards = gTravel:create_label({ title = "Rewards", text = "-" })
    addButton(gTravel, "Read Rewards", "Read", function()
        local r = getState("GetRewardState", 0)
        local t = getState("GetTaskState", 0)
        local m = getState("GetMailState", 0)
        local a = getState("GetAfkRewardsState", 0)
        if type(r) ~= "table" then return false, "rewards unavailable" end
        S.lblRewards:set_text(string.format(
            "Daily: %s (streak %s) · Playtime: %s · Mail unclaimed: %d · Tasks: %d/%d · AFK islands: %d",
            r.dailyCanClaim == true and "ready" or "claimed", tostring(r.dailyStreakDay or 0),
            fmtTime(r.playtimeSeconds or 0),
            type(m) == "table" and math.max(0, countEntries(m.announced) - countEntries(m.claimed)) or 0,
            type(t) == "table" and #(t.Daily and t.Daily.hand or {}) or 0,
            type(t) == "table" and #(t.Weekly and t.Weekly.hand or {}) or 0,
            type(a) == "table" and countEntries(a.islands) or 0))
        return true, "rewards loaded"
    end)
end

local function buildPlayerTab()
    local tab = ui:create_tab("Player", "file:panels", "Utility")
    local gMove = tab:create_group("Movement & Safety", "left")
    addToggle(gMove, "walkSpeedOn", "Custom WalkSpeed", function(v) applyWalkSpeed(v) end)
    addSlider(gMove, "walkSpeed", "WalkSpeed", 16, 150, 2, "", function()
        if S.cfg.walkSpeedOn then applyWalkSpeed(true) end
    end)
    addToggle(gMove, "infJump", "Infinite Jump", nil, "Jump again in mid-air")
    addToggle(gMove, "noclip", "Noclip", function(v) setNoclip(v) end, "Walk through parts")
    addToggle(gMove, "antiAfk", "Anti-AFK", nil, "VirtualUser pulse while idle")

    local gPerf = tab:create_group("Visuals & Server", "right")
    addToggle(gPerf, "fullbright", "Fullbright", function(v) setFullbright(v) end)
    addToggle(gPerf, "disable3d", "Disable 3D Rendering", function(v) set3dRender(v) end, "Saves GPU while AFK (resets OFF on reload)")
    if S.cfg.disable3d then
        S.cfg.disable3d = false
        if S.uiChk.disable3d then S.uiChk.disable3d:set_value(false, true) end
    end
    addSlider(gPerf, "fpsCap", "FPS Cap (0=off)", 0, 240, 15, "", function(v) applyFpsCap(v) end)
    addButton(gPerf, "Rejoin Server", "Rejoin", function()
        pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, game.JobId, LP)
        return true, "rejoining..."
    end)
    addButton(gPerf, "Server Hop", "Hop", serverHop)
end

makeHud()
buildHomeTab()
buildFarmTab()
buildProgressionTab()
buildClaimsTab()
buildInventoryTab()
buildWorldTab()
buildPlayerTab()

ui:create_settings({
    version = "v" .. S.version,
    description = "RPG Incremental hub: HUD, smart automation, claims, inventory tools, ESP, and player utilities.",
    reset_hud = function() if S.hud then S.hud:reset() end end,
})

S.hud:set_visible(S.cfg.hudOn)

-- ════════════════════════ LOOPS & HOOKS ════════════════════════

local function stepHud()
    local info = playerInfo()
    local cur = cached("currencies", 5, function() return invoke("RequestCurrencies") end)
    local ld = S.data.LevelData
    local lvl = math.max(1, info.level)
    local xpNeed = ld and type(ld.GetXpNeededForLevel) == "function" and tonumber(ld.GetXpNeededForLevel(lvl)) or nil
    local frac = xpNeed and xpNeed > 0 and math.clamp(info.xp / xpNeed, 0, 1) or 0
    local st = getState("GetStatComputed", 5)
    local pts = type(st) == "table" and tonumber(st.points) or 0
    local hud = S.hud
    if hud then
        local active = info.autoTrain or info.autoFarm
        hud:status(hud.state, active and "Auto" or "Idle", active and "success" or nil)
        hud.level.Text = "Lv " .. fmtNum(lvl)
        hud.island.Text = islandName(info.island)
        hud.xpBar(frac)
        hud.gold.Text = type(cur) == "table" and fmtNum(cur.gold) or "-"
        hud.crystal.Text = type(cur) == "table" and fmtNum(cur.crystal) or "-"
        hud.power.Text = fmtNum(info.power)
        hud.race.Text = string.format("%s Lv %s", tostring(info.race), tostring(info.raceLevel))
        hud.zone.Text = tostring(info.xpZone) .. " x" .. tostring(info.xpMult)
        hud.auto.Text = string.format("Train %s · Farm %s", info.autoTrain and "ON" or "OFF", info.autoFarm and "ON" or "OFF")
        hud.rebirth.Text = fmtNum(info.rebirths)
        hud.xpPct.Text = string.format("%.0f%% · %d pts", frac * 100, pts)
    end
    for _, pair in ipairs({ { "autoTrainOn", info.autoTrain }, { "autoFarmOn", info.autoFarm } }) do
        local sent = S.autoSent[pair[1]]
        if S.cfg[pair[1]] ~= pair[2] and (not sent or os.clock() - sent.at > 3) then
            S.cfg[pair[1]] = pair[2]
            if S.uiChk[pair[1]] then S.uiChk[pair[1]]:set_value(pair[2], true) end
        end
    end
    local prof = string.format("%s (@%s) · Lv %d · Power %s · Race %s Lv%s · Rebirth %s · %s · Gold %s · Crystal %s",
        info.display, info.name, lvl, fmtNum(info.power), tostring(info.race), tostring(info.raceLevel),
        fmtNum(info.rebirths), islandName(info.island),
        type(cur) == "table" and fmtNum(cur.gold) or "-",
        type(cur) == "table" and fmtNum(cur.crystal) or "-")
    if S.lblStats then S.lblStats:set_text(prof) end
    if S.lblSelf and S.lblSelf:get_text() == "-" then S.lblSelf:set_text(prof) end
    if S.lblAuto then
        S.lblAuto:set_text(string.format("Train=%s (eff=%s, unl=%s) · Farm=%s (unl=%s) · Zone=%s x%s",
            tostring(info.autoTrain), tostring(LP:GetAttribute("AutoTrainEffective")),
            tostring(LP:GetAttribute("AutoTrainUnlocked")), tostring(info.autoFarm),
            tostring(LP:GetAttribute("AutoFarmUnlocked")), tostring(info.xpZone), tostring(info.xpMult)))
    end
    if S.lblEsp then
        S.lblEsp:set_text(string.format("ESP %s · max %sm · entries %d",
            S.cfg.espOn and "ON" or "OFF", tostring(S.cfg.espMaxDist), countEntries(S.espEntries)))
    end
    if S.lblGetters then
        S.lblGetters:set_text(S.lastError and ("last error: " .. S.lastError) or "all getters OK")
    end
    local names = {}
    for _, p in ipairs(Players:GetPlayers()) do names[#names + 1] = p.DisplayName end
    if S.lblPlayerList then
        S.lblPlayerList:set_text(string.format("%d player(s): %s", #names, #names > 0 and table.concat(names, ", ") or "-"))
    end
    if S.profileDropdown and throttled("playerDrop", 3) then
        local opts = targetOptions()
        local sig = table.concat(opts, "|")
        if sig ~= S.profileSig then
            S.profileSig = sig
            S.profileDropdown:set_options(opts, S.cfg.profileTarget)
        end
    end
end

local function stepAutoClaims()
    local cfg = S.cfg
    if cfg.autoClaims and throttled("claimRewards", 8) then
        local r = getState("GetRewardState", 0)
        if type(r) == "table" and r.dailyCanClaim == true then
            local res, msg = claimDaily(r)
            if type(res) == "table" and res.ok == true then pushClaimLog("daily: " .. msg) end
        elseif hasClaimablePlaytime(r) or throttled("claimPlaytimeFallback", 30) then
            local res, msg = claimPlaytimeAll(r)
            if type(res) == "table" and res.ok == true then pushClaimLog("playtime: " .. msg) end
        end
    end
    if cfg.autoMail and throttled("claimMail", 10) then
        local res, msg = claimMail()
        if type(res) == "table" and res.ok == true then pushClaimLog("mail: " .. msg) end
    end
    if cfg.autoTasks and throttled("claimTasks", 8) then
        local res, msg = claimTasks()
        if type(res) == "table" and res.ok == true and msg then pushClaimLog(msg) end
    end
    if cfg.autoAfk and throttled("claimAfk", 15) then
        local a = getState("GetAfkRewardsState", 0)
        if type(a) == "table" and a.hasReturned == true then
            local res = runAction("GetAfkRewardsState", "ClaimAfkRewards", nil, a)
            if type(res) == "table" and res.ok == true then pushClaimLog("afk claimed") end
        end
    end
    if cfg.autoQuests and throttled("claimQuests", 12) then
        claimMainQuestChapters()
    end
end

local function stepAutomation()
    local cfg = S.cfg
    if cfg.autoBestZone and (cfg.autoTrainOn or LP:GetAttribute("AutoTrainEnabled") == true) and throttled("bestZone", 3) then goToBestZone() end
    if cfg.autoFarmTp and throttled("farmTp", 1.2) then farmTpStep() end
    if cfg.autoStats and throttled("autoStats", 1.5) then spendStatsStep() end
    if cfg.autoUpgrades and throttled("autoUpgrades", 2.5) then autoUpgradeStep() end
    if cfg.autoRaceRoll and throttled("autoRaceRoll", 1.8) then autoRaceRollStep() end
    if cfg.autoRebirth and throttled("autoRebirth", 5) then autoRebirthStep() end
    if cfg.autoEquipBest and throttled("autoEquipBest", 5) then autoEquipBestWeapon() end
    if cfg.autoLootChests and throttled("autoLootChests", 4) then autoLootChests() end
    if cfg.autoOpenGifts and throttled("autoOpenGifts", 3) then autoOpenGifts() end
    if cfg.autoSell and throttled("autoSell", 8) then autoSellStep() end
    if cfg.walkSpeedOn then
        local hum = myHum()
        local desired = math.clamp(tonumber(cfg.walkSpeed) or 28, 8, 250)
        if hum and math.abs(hum.WalkSpeed - desired) > 0.5 then
            applyWalkSpeed(true)
        end
    end
end

conn(LP.Idled:Connect(function()
    if not S.cfg.antiAfk then return end
    local ok, vu = pcall(game.GetService, game, "VirtualUser")
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end))

conn(UserInputService.JumpRequest:Connect(function()
    if S.dead or not S.cfg.infJump then return end
    local hum = myHum()
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end))

conn(LP.CharacterAdded:Connect(function()
    task.wait(0.6)
    if S.dead then return end
    if S.cfg.walkSpeedOn then applyWalkSpeed(true) end
end))

if S.cfg.fullbright then setFullbright(true) end
if S.cfg.noclip then setNoclip(true) end
if S.cfg.walkSpeedOn then applyWalkSpeed(true) end
if (tonumber(S.cfg.fpsCap) or 0) > 0 then applyFpsCap(S.cfg.fpsCap) end

task.spawn(function()
    while alive() do
        pcall(stepEsp)
        task.wait(0.35)
    end
end)

task.spawn(function()
    while alive() do
        pcall(stepHud)
        pcall(stepAutoClaims)
        pcall(stepAutomation)
        task.wait(1)
    end
end)

S.unload = function()
    if S.dead then return end
    S.dead = true
    pcall(espClear)
    pcall(setFullbright, false)
    pcall(setNoclip, false)
    pcall(applyWalkSpeed, false)
    if S.render3dOff then pcall(set3dRender, false) end
    if (tonumber(S.cfg.fpsCap) or 0) > 0 then pcall(applyFpsCap, 0) end
    for _, c in ipairs(S.conns) do
        pcall(function() c:Disconnect() end)
    end
    S.conns = {}
    S.hud = nil
    if G.NSMW_RPGINCREMENTAL == S then G.NSMW_RPGINCREMENTAL = nil end
    if ui and ui.unload then pcall(function() ui:unload() end) end
end

S.api = {
    invoke = invoke,
    fire = fire,
    flipAuto = flipAuto,
    claimDaily = claimDaily,
    claimMail = claimMail,
    claimPlaytimeAll = claimPlaytimeAll,
    claimTasks = claimTasks,
    goToBestZone = goToBestZone,
    spendStatsStep = spendStatsStep,
    autoUpgradeStep = autoUpgradeStep,
    autoEquipBestWeapon = autoEquipBestWeapon,
    autoOpenGifts = autoOpenGifts,
    autoLootChests = autoLootChests,
    unload = S.unload,
}

say("hub ready v" .. S.version .. " (generation " .. tostring(myGen) .. ")")
return { version = S.version, unload = S.unload }
