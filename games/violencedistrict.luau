-- NSMW | Violence District
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local SoundService = game:GetService("SoundService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW VIOLENCE DISTRICT: no LocalPlayer"
end

local G = getgenv()
if type(G) ~= "table" then
    G = _G
end
if G.NSMW_VD and type(G.NSMW_VD.unload) == "function" then
    pcall(G.NSMW_VD.unload)
end

local cfgFile = "nsmw_violencedistrict.json"
local defaults = {
    -- ESP
    espKiller = true,
    espKillerAura = true,
    espAuraOpacity = 0.35,
    espSurvivor = true,
    espGenerator = true,
    espPallet = false,
    espVault = false,
    espExit = true,
    espHook = false,
    espItems = false,
    espTracer = false,
    espMaxDist = 500,
    radarOn = false,
    radarRange = 150,
    -- Survivor
    autoSkill = false,
    autoParry = false,
    parryMode = "Auto",
    parryRange = 18,
    shieldAction = "Charge",
    autoHeal = false,
    healThreshold = 50,
    autoUnhook = false,
    unhookRange = 10,
    selfUnhook = false,
    autoWiggle = false,
    autoExit = false,
    exitRange = 14,
    -- Killer
    killerSurvEsp = false,
    genTracker = false,
    attackAssist = false,
    attackRange = 9,
    attackCooldown = 0.75,
    -- Veil spear aim
    spearAim = false,
    spearMode = "Silent",
    spearFov = 55,
    spearRange = 250,
    spearLead = 1.0,
    spearWallCheck = false,
    spearFovShow = true,
    -- Visuals
    fullbright = false,
    noFog = false,
    noDarkness = false,
    noVignette = false,
    fovOn = false,
    fovVal = 90,
    camUnlock = false,
    noHeartbeat = false,
    noEpilepsy = false,
    -- Utility
    speedOn = false,
    speedVal = 24,
    noCollide = false,
    autoVault = false,
    vaultRange = 10,
    autoMedal = false,
    medalInterval = 5,
    antiAfk = true,
    safeX = 0,
    safeY = 0,
    safeZ = 0,
    -- Emotes
    emotePick = "Wave",
    emoteLoop = true,
}

local function copyDefaults()
    local t = {}
    for k, v in pairs(defaults) do
        t[k] = v
    end
    return t
end

local S = {
    version = "vd-1.0",
    gen = ((G.NSMW_VD and G.NSMW_VD.gen) or 0) + 1,
    dead = false,
    cfg = copyDefaults(),
    conns = {},
    uiChk = {},
    cache = { ready = false },
    espEntries = {},
    highlights = {},
    hlFolder = nil,
    radarGui = nil,
    radarFrame = nil,
    radarDots = {},
    trackerGui = nil,
    trackerRows = {},
    lblLive = nil,
    lblAuto = nil,
    guiOrig = {},
    optOrig = {},
    optApplied = {},
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    fovOrig = nil,
    zoomOrig = nil,
    walkOrig = nil,
    walkHum = nil,
    collideOrig = {},
    collideGroup = "NSMW_VD_NoCollide",
    collideRegistered = false,
    skill = nil,
    healTarget = nil,
    healGuid = nil,
    healStarted = 0,
    exitActive = nil,
    holdKey = nil,
    holdOwner = nil,
    parryCounter = 0,
    lastParry = 0,
    lastHealTry = 0,
    lastUnhook = 0,
    lastUnhookTry = 0,
    lastExitTry = 0,
    lastMedal = 0,
    lastAttack = 0,
    lastVault = 0,
    lastScan = 0,
    lastChestScan = 0,
    lastSlow = 0,
    chests = {},
    skillCount = 0,
    parryCount = 0,
    emoteTrack = nil,
    emoteAnim = nil,
    emoteSound = nil,
    emoteProps = {},
    emoteChar = nil,
    emoteName = nil,
    lblSpear = nil,
    spearStatus = "idle",
    spearLast = nil,
    spearChargeSeq = nil,
    spearChargeAt = nil,
    spearCircle = nil,
    spearTrack = {},
    spearTarget = nil,
    spearHookInstalled = false,
    spearStateRemote = nil,
    spearThrowRemote = nil,
}
G.NSMW_VD = S
local myGen = S.gen
local ui = nil
local syncUiFromCfg = nil

local function alive()
    return not S.dead and S.gen == myGen
end

local function conn(c)
    if c then
        S.conns[#S.conns + 1] = c
    end
    return c
end

local function toast(msg)
    if ui and msg and msg ~= "" then
        ui:notify({ title = "Violence District", text = tostring(msg), duration = 2.2 })
    end
end

local function markDirty()
    if S.dead or (ui and ui._unloaded) then
        return
    end
    if S._saveQueued then
        return
    end
    S._saveQueued = true
    task.delay(0.6, function()
        S._saveQueued = false
        if S.dead or (ui and ui._unloaded) then
            return
        end
        local ok, err = pcall(function()
            if type(writefile) ~= "function" then
                return
            end
            writefile(cfgFile, HttpService:JSONEncode(S.cfg))
        end)
        if not ok then
            warn("[nsmw/vd] save failed: " .. tostring(err))
        end
    end)
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return false, "readfile unavailable"
    end
    if not isfile(cfgFile) then
        return false, "no saved config"
    end
    local okR, raw = pcall(readfile, cfgFile)
    if not okR or type(raw) ~= "string" or raw == "" then
        return false, "read failed"
    end
    local okD, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okD or type(data) ~= "table" then
        return false, "invalid config"
    end
    local loaded = {}
    for k, v in pairs(data) do
        if S.cfg[k] ~= nil and type(v) == type(S.cfg[k]) then
            S.cfg[k] = v
            loaded[k] = true
        end
    end
    if loaded.espAuraOpacity then
        S.cfg.espAuraOpacity = math.clamp(S.cfg.espAuraOpacity, 0.05, 0.9)
    end
    if loaded.fovVal then
        S.cfg.fovVal = math.clamp(S.cfg.fovVal, 60, 120)
    end
    if loaded.speedVal then
        S.cfg.speedVal = math.clamp(S.cfg.speedVal, 8, 80)
    end
    if loaded.espMaxDist then
        S.cfg.espMaxDist = math.clamp(S.cfg.espMaxDist, 40, 1500)
    end
    if loaded.radarRange then
        S.cfg.radarRange = math.clamp(S.cfg.radarRange, 40, 400)
    end
    if loaded.parryRange then
        S.cfg.parryRange = math.clamp(S.cfg.parryRange, 4, 40)
    end
    if loaded.healThreshold then
        S.cfg.healThreshold = math.clamp(S.cfg.healThreshold, 10, 100)
    end
    if loaded.unhookRange then
        S.cfg.unhookRange = math.clamp(S.cfg.unhookRange, 4, 30)
    end
    if loaded.exitRange then
        S.cfg.exitRange = math.clamp(S.cfg.exitRange, 4, 40)
    end
    if loaded.attackRange then
        S.cfg.attackRange = math.clamp(S.cfg.attackRange, 3, 20)
    end
    if loaded.attackCooldown then
        S.cfg.attackCooldown = math.clamp(S.cfg.attackCooldown, 0.3, 3)
    end
    if loaded.spearFov then
        S.cfg.spearFov = math.clamp(S.cfg.spearFov, 5, 180)
    end
    if loaded.spearRange then
        S.cfg.spearRange = math.clamp(S.cfg.spearRange, 20, 400)
    end
    if loaded.spearLead then
        S.cfg.spearLead = math.clamp(S.cfg.spearLead, 0, 2)
    end
    if S.cfg.spearMode ~= "Silent" and S.cfg.spearMode ~= "Camera" then
        S.cfg.spearMode = "Silent"
    end
    if loaded.vaultRange then
        S.cfg.vaultRange = math.clamp(S.cfg.vaultRange, 3, 20)
    end
    if loaded.medalInterval then
        S.cfg.medalInterval = math.clamp(S.cfg.medalInterval, 3, 120)
    end
    if S.cfg.parryMode ~= "Auto" and S.cfg.parryMode ~= "Dagger" and S.cfg.parryMode ~= "Riot Shield" then
        S.cfg.parryMode = "Auto"
    end
    if S.cfg.shieldAction ~= "Charge" and S.cfg.shieldAction ~= "Rush" then
        S.cfg.shieldAction = "Charge"
    end
    return true, "loaded"
end

local function saveConfig()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local ok, err = pcall(function()
        writefile(cfgFile, HttpService:JSONEncode(S.cfg))
    end)
    if not ok then
        return false, tostring(err)
    end
    return true, "saved"
end

-- ── Remotes, entities and input ───────────────────────────────────────────────

local function remotesRoot()
    return ReplicatedStorage:FindFirstChild("Remotes")
end

local function remoteAt(...)
    local node = remotesRoot()
    if not node then
        return nil
    end
    for _, name in ipairs({ ... }) do
        node = node:FindFirstChild(name)
        if not node then
            return nil
        end
    end
    return node
end

local function guiParent()
    local ok, hui = pcall(function()
        return gethui and gethui()
    end)
    if ok and hui then
        return hui
    end
    local ok2, cg = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok2 and cg then
        return cg
    end
    return LP:FindFirstChildOfClass("PlayerGui")
end

local function partOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst
    end
    if inst:IsA("Model") then
        return inst.PrimaryPart
            or inst:FindFirstChild("HumanoidRootPart")
            or inst:FindFirstChild("RootPart")
            or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function humanoidOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("Humanoid") then
        return inst
    end
    return inst:FindFirstChildOfClass("Humanoid") or inst:FindFirstChildWhichIsA("Humanoid", true)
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

local vkCodes = {
    Space = 32,
    Return = 13,
    Enter = 13,
    Tab = 9,
    Escape = 27,
    Backspace = 8,
    LeftShift = 160,
    RightShift = 161,
    LeftControl = 162,
    RightControl = 163,
    LeftAlt = 164,
    RightAlt = 165,
}

local function keyCodeFor(name)
    local ok, code = pcall(function()
        return Enum.KeyCode[tostring(name or "Space")]
    end)
    if ok and code then
        return code
    end
    return Enum.KeyCode.Space
end

local function vkFor(name)
    name = tostring(name or "Space")
    if vkCodes[name] then
        return vkCodes[name]
    end
    local ch = name:match("^[A-Za-z]$")
    if ch then
        return string.byte(ch:upper())
    end
    local digit = name:match("^%d$")
    if digit then
        return 48 + tonumber(digit)
    end
    local f = name:match("^F(%d+)$")
    if f then
        local n = tonumber(f)
        if n and n >= 1 and n <= 12 then
            return 111 + n
        end
    end
    return keyCodeFor(name).Value
end

local function sendKey(name, down)
    name = tostring(name or "Space")
    if name == "MouseButton1" then
        local fn = down and mouse1press or mouse1release
        if type(fn) == "function" then
            return pcall(fn)
        end
        return false
    elseif name == "MouseButton2" then
        local fn = down and mouse2press or mouse2release
        if type(fn) == "function" then
            return pcall(fn)
        end
        return false
    end
    local code = keyCodeFor(name)
    local vk = vkFor(name)
    if down then
        if type(keypress) == "function" then
            local ok = pcall(keypress, vk)
            if ok then
                return true
            end
        end
    else
        if type(keyrelease) == "function" then
            local ok = pcall(keyrelease, vk)
            if ok then
                return true
            end
        end
    end
    local okV, vim = pcall(function()
        return game:GetService("VirtualInputManager")
    end)
    if okV and vim then
        local okS = pcall(function()
            vim:SendKeyEvent(down, code, false, game)
        end)
        if okS then
            return true
        end
    end
    return false
end

local function tapKey(name)
    if not sendKey(name, true) then
        return false
    end
    task.delay(0.05, function()
        sendKey(name, false)
    end)
    return true
end

local function releaseHold()
    if S.holdKey then
        sendKey(S.holdKey, false)
        S.holdKey, S.holdOwner = nil, nil
    end
end

local function setHold(owner, key)
    if S.holdOwner == owner and S.holdKey == key then
        return
    end
    if S.holdKey and S.holdKey ~= key then
        sendKey(S.holdKey, false)
    end
    if S.holdKey ~= key then
        sendKey(key, true)
    end
    S.holdKey, S.holdOwner = key, owner
end

local function makeGuid()
    local ok, guid = pcall(function()
        return HttpService:GenerateGUID(false)
    end)
    if ok and type(guid) == "string" then
        return guid
    end
    return tostring(os.clock()) .. tostring(math.random(100000, 999999))
end

local function isEquippedItem(inst)
    local p = inst
    while p and p ~= workspace do
        if p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then
            return true
        end
        p = p.Parent
    end
    return false
end

local function equippedItemName()
    local ch = LP.Character
    if ch then
        for _, d in ipairs(ch:GetChildren()) do
            if d.Name == "Parrying Dagger" or d.Name == "Riot Shield" then
                return d.Name
            end
        end
    end
    for _, d in ipairs(workspace:GetChildren()) do
        if d:IsA("Model") and d.Name == LP.Name then
            if d:FindFirstChild("Parrying Dagger") then
                return "Parrying Dagger"
            end
            if d:FindFirstChild("Riot Shield") then
                return "Riot Shield"
            end
        end
    end
    local attr = LP:GetAttribute("EquippedItem")
    if type(attr) == "string" and attr ~= "" then
        return attr
    end
    return nil
end

local function isLocalKiller()
    local ch = LP.Character
    if not ch then
        return false
    end
    local ok, tagged = pcall(function()
        return CollectionService:HasTag(ch, "Killer")
    end)
    if ok and tagged then
        return true
    end
    local okA, flagged = pcall(function()
        return ch:GetAttribute("Killer") == true or ch:GetAttribute("MorphedKiller") ~= nil
    end)
    if okA and flagged then
        return true
    end
    local okT, team = pcall(function()
        return LP.Team and LP.Team.Name
    end)
    return okT and team == "Killer"
end

local function pct(v)
    v = tonumber(v)
    if not v then
        return nil
    end
    if v >= 0 and v <= 1 then
        return math.clamp(v * 100, 0, 100)
    end
    return math.clamp(v, 0, 100)
end

local function genProgress(model)
    return pct(model and model:GetAttribute("RepairProgress")) or 0
end

local function modelMetrics(model, root)
    local yOff, height = 0, 5.4
    if model and model:IsA("Model") and root then
        local ok, cf, size = pcall(function()
            return model:GetBoundingBox()
        end)
        if ok and cf and size then
            yOff = cf.Position.Y - root.Position.Y
            height = math.clamp(size.Y, 3, 12)
        end
    end
    return yOff, height
end

-- ── Entity cache ──────────────────────────────────────────────────────────────

local function scanChests(now)
    if not S.cfg.espItems then
        S.chests = {}
        return
    end
    if now - S.lastChestScan < 2.5 then
        return
    end
    S.lastChestScan = now
    local list = {}
    local root = workspace:FindFirstChild("Map") or workspace
    pcall(function()
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("Model") or d:IsA("BasePart") then
                local n = string.lower(d.Name)
                if string.find(n, "chest", 1, true) then
                    list[#list + 1] = d
                    if #list >= 24 then
                        break
                    end
                end
            end
        end
    end)
    S.chests = list
end

local function scanCache(now)
    if now - S.lastScan < 0.2 and S.cache.ready then
        return
    end
    S.lastScan = now
    S.cache.ready = true
    local cache = S.cache
    local ch = LP.Character

    local killers, seenK = {}, {}
    for _, m in ipairs(CollectionService:GetTagged("Killer")) do
        if (m:IsA("Model") or m:IsA("BasePart")) and m ~= ch and not seenK[m] and m.Parent then
            local hum = humanoidOf(m)
            local root = partOf(m)
            if root and (not hum or hum.Health > 0) then
                seenK[m] = true
                local yOff, height = modelMetrics(m, root)
                killers[#killers + 1] = { model = m, root = root, hum = hum, yOff = yOff, height = height }
            end
        end
    end
    cache.killers = killers

    local survivors, seenS = {}, {}
    local function addSurvivor(m)
        if (m:IsA("Model") or m:IsA("BasePart")) and m ~= ch and not seenS[m] and not seenK[m] and m.Parent then
            local hum = humanoidOf(m)
            local root = partOf(m)
            if root and (not hum or hum.Health > 0) then
                seenS[m] = true
                local yOff, height = modelMetrics(m, root)
                survivors[#survivors + 1] = { model = m, root = root, hum = hum, yOff = yOff, height = height }
            end
        end
    end
    for _, m in ipairs(CollectionService:GetTagged("Survivor")) do
        addSurvivor(m)
    end
    local okBots, bots = pcall(function()
        return CollectionService:GetTagged("SurvivorBot")
    end)
    if okBots and type(bots) == "table" then
        for _, m in ipairs(bots) do
            addSurvivor(m)
        end
    end
    cache.survivors = survivors

    local generators = {}
    for _, m in ipairs(CollectionService:GetTagged("Generator")) do
        if (m:IsA("Model") or m:IsA("BasePart")) and m.Parent then
            local root = m:IsA("BasePart") and m or (m:FindFirstChild("GeneratorBody") or partOf(m))
            if root then
                generators[#generators + 1] = { model = m, root = root }
            end
        end
    end
    cache.generators = generators

    local pallets = {}
    for _, m in ipairs(CollectionService:GetTagged("pallet")) do
        if (m:IsA("Model") or m:IsA("BasePart")) and m.Parent then
            local root = m:IsA("BasePart") and m or (m:FindFirstChild("RootPart") or partOf(m))
            if root then
                pallets[#pallets + 1] = { model = m, root = root }
            end
        end
    end
    cache.pallets = pallets

    local vaults = {}
    for _, p in ipairs(CollectionService:GetTagged("VaultPoint")) do
        if p:IsA("BasePart") and p.Parent then
            vaults[#vaults + 1] = { part = p, label = "VAULT" }
        end
    end
    for _, p in ipairs(CollectionService:GetTagged("window")) do
        if p:IsA("BasePart") and p.Parent then
            vaults[#vaults + 1] = { part = p, label = "WINDOW" }
        end
    end
    cache.vaults = vaults

    local exits, seenE = {}, {}
    local function addExit(p)
        if p:IsA("BasePart") and p.Parent and not seenE[p] then
            seenE[p] = true
            exits[#exits + 1] = { part = p, label = "EXIT" }
        end
    end
    for _, p in ipairs(CollectionService:GetTagged("ExitPoint")) do
        addExit(p)
    end
    for _, p in ipairs(CollectionService:GetTagged("Exit")) do
        addExit(p)
    end
    cache.exits = exits

    local hooks = {}
    for _, p in ipairs(CollectionService:GetTagged("HookPoint")) do
        if p:IsA("BasePart") and p.Parent then
            hooks[#hooks + 1] = { part = p }
        end
    end
    cache.hooks = hooks

    local items, seenI = {}, {}
    for _, inst in ipairs(CollectionService:GetTagged("Item")) do
        if inst.Parent and not seenI[inst] and not isEquippedItem(inst) then
            local root = partOf(inst)
            if root then
                seenI[inst] = true
                items[#items + 1] = { inst = inst, root = root, label = "ITEM · " .. tostring(inst.Name) }
            end
        end
    end
    cache.items = items
    scanChests(now)
    cache.chests = S.chests
end

-- ── Visual restoration helpers ────────────────────────────────────────────────

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
                ClockTime = Lighting.ClockTime,
                ExposureCompensation = Lighting.ExposureCompensation,
            }
        end
        pcall(function()
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.Ambient = Color3.fromRGB(185, 185, 185)
            Lighting.OutdoorAmbient = Color3.fromRGB(185, 185, 185)
            Lighting.GlobalShadows = false
            Lighting.ExposureCompensation = 0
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
            Lighting.ExposureCompensation = o.ExposureCompensation
        end)
    end
end

local function applyFog()
    if S.cfg.noFog then
        if not S.fogOrig then
            S.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart }
        end
        pcall(function()
            Lighting.FogEnd = 100000
            Lighting.FogStart = 0
        end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not S.atmOrig[d] then
                    S.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                end
                pcall(function()
                    d.Density = 0
                    d.Haze = 0
                end)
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
            S.atmOrig[a] = nil
        end
    end
end

local function guiProp(inst)
    if inst:IsA("LayerCollector") or inst:IsA("PostEffect") then
        return "Enabled"
    end
    if inst:IsA("GuiObject") then
        return "Visible"
    end
    return nil
end

local function hideGuiInstance(inst)
    if not inst then
        return
    end
    local info = S.guiOrig[inst]
    if not info then
        local prop = guiProp(inst)
        if not prop then
            return
        end
        local ok, value = pcall(function()
            return inst[prop]
        end)
        if not ok then
            return
        end
        info = { prop = prop, value = value }
        S.guiOrig[inst] = info
    end
    pcall(function()
        inst[info.prop] = false
    end)
end

local function applyGuiHide()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    local active = {}
    if S.cfg.noDarkness then
        local d = pg:FindFirstChild("Darkness")
        if d then
            active[d] = true
        end
        local effects = pg:FindFirstChild("effects")
        local pestilence = effects and effects:FindFirstChild("pestilence")
        if pestilence then
            active[pestilence] = true
        end
    end
    if S.cfg.noVignette then
        local effects = pg:FindFirstChild("effects")
        if effects then
            for _, child in ipairs(effects:GetChildren()) do
                local n = string.lower(child.Name)
                if string.find(n, "vignette", 1, true) then
                    active[child] = true
                end
            end
        end
        local survivor = pg:FindFirstChild("Survivor")
        if survivor then
            for _, d in ipairs(survivor:GetDescendants()) do
                local n = string.lower(d.Name)
                if n == "vignette" or n == "defaultvignette" then
                    active[d] = true
                end
            end
        end
    end
    for inst, info in pairs(S.guiOrig) do
        if not inst.Parent then
            S.guiOrig[inst] = nil
        elseif not active[inst] then
            pcall(function()
                inst[info.prop] = info.value
            end)
            S.guiOrig[inst] = nil
        end
    end
    for inst in pairs(active) do
        hideGuiInstance(inst)
    end
end

local function applyComfortOptions()
    local changeoption = remoteAt("Options", "changeoption")
    if not changeoption then
        return
    end
    local function sync(key, wantOff, attrName, fallback)
        if S.optOrig[key] == nil then
            local v = LP:GetAttribute(attrName)
            if type(v) ~= "boolean" then
                v = fallback
            end
            S.optOrig[key] = v
        end
        if wantOff then
            if not S.optApplied[key] then
                S.optApplied[key] = true
                pcall(function()
                    changeoption:FireServer(attrName, false)
                end)
            end
        elseif S.optApplied[key] then
            S.optApplied[key] = false
            pcall(function()
                changeoption:FireServer(attrName, S.optOrig[key] == true)
            end)
        end
    end
    sync("heartbeat", S.cfg.noHeartbeat, "heartbeat", true)
    sync("epilepsy", S.cfg.noEpilepsy, "epilepsymode", true)
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if S.cfg.fovOn then
        if S.fovOrig == nil and cam then
            S.fovOrig = cam.FieldOfView
        end
        if cam and math.abs(cam.FieldOfView - S.cfg.fovVal) > 0.1 then
            pcall(function()
                cam.FieldOfView = S.cfg.fovVal
            end)
        end
    elseif S.fovOrig ~= nil then
        local o = S.fovOrig
        S.fovOrig = nil
        if cam then
            pcall(function()
                cam.FieldOfView = o
            end)
        end
    end
end

local function applyZoom()
    if S.cfg.camUnlock then
        if S.zoomOrig == nil then
            S.zoomOrig = {
                max = LP.CameraMaxZoomDistance,
                min = LP.CameraMinZoomDistance,
            }
        end
        if LP.CameraMaxZoomDistance ~= 1000 then
            pcall(function()
                LP.CameraMaxZoomDistance = 1000
            end)
        end
        if LP.CameraMinZoomDistance ~= 0.5 then
            pcall(function()
                LP.CameraMinZoomDistance = 0.5
            end)
        end
    elseif S.zoomOrig then
        local o = S.zoomOrig
        S.zoomOrig = nil
        pcall(function()
            LP.CameraMaxZoomDistance = o.max
            LP.CameraMinZoomDistance = o.min
        end)
    end
end

local function applySpeed()
    local hum = myHumanoid()
    if hum and S.walkHum and S.walkHum ~= hum then
        if S.walkHum.Parent and S.walkOrig then
            pcall(function()
                S.walkHum.WalkSpeed = S.walkOrig
            end)
        end
        S.walkHum, S.walkOrig = nil, nil
    end
    if S.cfg.speedOn and hum then
        if S.walkOrig == nil then
            S.walkOrig = hum.WalkSpeed
            S.walkHum = hum
        end
        if math.abs(hum.WalkSpeed - S.cfg.speedVal) > 0.2 then
            pcall(function()
                hum.WalkSpeed = S.cfg.speedVal
            end)
        end
    elseif S.walkOrig ~= nil then
        if S.walkHum and S.walkHum.Parent then
            pcall(function()
                S.walkHum.WalkSpeed = S.walkOrig
            end)
        end
        S.walkHum, S.walkOrig = nil, nil
    end
end

local function ensureCollisionGroup()
    if S.collideRegistered then
        return
    end
    pcall(function()
        PhysicsService:RegisterCollisionGroup(S.collideGroup)
    end)
    pcall(function()
        PhysicsService:CollisionGroupSetCollidable(S.collideGroup, "Default", false)
    end)
    pcall(function()
        PhysicsService:CollisionGroupSetCollidable(S.collideGroup, S.collideGroup, false)
    end)
    S.collideRegistered = true
end

local function stepNoCollide()
    local ch = LP.Character
    if S.cfg.noCollide and ch then
        ensureCollisionGroup()
        for part in pairs(S.collideOrig) do
            if not part.Parent then
                S.collideOrig[part] = nil
            end
        end
        for _, d in ipairs(ch:GetDescendants()) do
            if d:IsA("BasePart") and S.collideOrig[d] == nil then
                S.collideOrig[d] = d.CollisionGroup
                pcall(function()
                    d.CollisionGroup = S.collideGroup
                end)
            end
        end
    elseif next(S.collideOrig) ~= nil then
        for part, orig in pairs(S.collideOrig) do
            if part and part.Parent then
                pcall(function()
                    part.CollisionGroup = orig
                end)
            end
        end
        S.collideOrig = {}
    end
end

-- ── ESP + Radar + Generator tracker ───────────────────────────────────────────

local colors = {
    killer = Color3.fromRGB(255, 105, 112),
    survivor = Color3.fromRGB(126, 198, 255),
    generator = Color3.fromRGB(255, 205, 112),
    pallet = Color3.fromRGB(197, 158, 255),
    vault = Color3.fromRGB(134, 230, 198),
    exit = Color3.fromRGB(138, 245, 171),
    hook = Color3.fromRGB(255, 156, 94),
    item = Color3.fromRGB(242, 226, 150),
}

local drawingLib = nil
pcall(function()
    drawingLib = Drawing
end)

local function newDrawing(kind)
    if not drawingLib or type(drawingLib.new) ~= "function" then
        return nil
    end
    local ok, obj = pcall(drawingLib.new, kind)
    return ok and obj or nil
end

local function createEspEntry(key)
    local e = { key = key }
    e.box = newDrawing("Square")
    if e.box then
        pcall(function()
            e.box.Thickness = 1.5
            e.box.Filled = false
            e.box.Transparency = 1
            e.box.Visible = false
        end)
    end
    e.text = newDrawing("Text")
    if e.text then
        pcall(function()
            e.text.Size = 13
            e.text.Outline = true
            e.text.OutlineColor = Color3.fromRGB(10, 10, 12)
            e.text.Transparency = 1
            e.text.Visible = false
        end)
    end
    e.line = newDrawing("Line")
    if e.line then
        pcall(function()
            e.line.Thickness = 1.2
            e.line.Transparency = 0.5
            e.line.Visible = false
        end)
    end
    return e
end

local function removeEspEntry(key)
    local e = S.espEntries[key]
    if not e then
        return
    end
    S.espEntries[key] = nil
    if e.box then
        pcall(function()
            e.box:Remove()
        end)
    end
    if e.text then
        pcall(function()
            e.text:Remove()
        end)
    end
    if e.line then
        pcall(function()
            e.line:Remove()
        end)
    end
end

local function clearHighlights()
    for key, h in pairs(S.highlights) do
        pcall(function()
            h:Destroy()
        end)
        S.highlights[key] = nil
    end
    if S.hlFolder then
        pcall(function()
            S.hlFolder:Destroy()
        end)
        S.hlFolder = nil
    end
end

local function ensureHlFolder()
    if S.hlFolder and S.hlFolder.Parent then
        return S.hlFolder
    end
    local folder = Instance.new("Folder")
    folder.Name = "NSMW_VD_Highlights"
    local parent = workspace
    folder.Parent = parent
    S.hlFolder = folder
    return folder
end

local function syncHighlight(key, adornee, color)
    if not adornee then
        return
    end
    local h = S.highlights[key]
    if not h or not h.Parent then
        local folder = ensureHlFolder()
        if not folder then
            return
        end
        local ok, obj = pcall(function()
            local highlight = Instance.new("Highlight")
            highlight.Name = "NSMW_VD_Aura"
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.FillTransparency = math.clamp(1 - (S.cfg.espAuraOpacity or 0.35), 0.15, 0.95)
            highlight.OutlineTransparency = 0.05
            highlight.Parent = folder
            return highlight
        end)
        if not ok then
            return
        end
        h = obj
        S.highlights[key] = h
    end
    pcall(function()
        h.Adornee = adornee
        h.FillColor = color
        h.OutlineColor = color
        h.FillTransparency = math.clamp(1 - (S.cfg.espAuraOpacity or 0.35), 0.05, 0.95)
        h.Enabled = true
    end)
end

local function clearEspDrawings()
    for key in pairs(S.espEntries) do
        removeEspEntry(key)
    end
    S.espEntries = {}
    clearHighlights()
end

local function drawEntry(key, pos, kind, label, color, adornee, aura, worldH)
    S.espUsed[key] = true
    local e = S.espEntries[key]
    if not e then
        e = createEspEntry(key)
        S.espEntries[key] = e
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    local vp = cam.ViewportSize
    local my = myPos()
    local dist = (pos - my).Magnitude
    local camDist = (pos - cam.CFrame.Position).Magnitude
    local sp, onScreen = cam:WorldToViewportPoint(pos)
    local maxDist = S.cfg.espMaxDist or 500
    local visible = onScreen and sp.Z > 0 and dist <= maxDist
    if adornee and aura and adornee.Parent and dist <= maxDist then
        local hkey = "hl:" .. tostring(adornee)
        S.hlUsed[hkey] = true
        syncHighlight(hkey, adornee, color)
    end
    if not visible then
        if e.box then
            e.box.Visible = false
        end
        if e.text then
            e.text.Visible = false
        end
        if e.line then
            e.line.Visible = false
        end
        return
    end
    local px = vp.Y / (2 * math.max(camDist, 1) * math.tan(math.rad(cam.FieldOfView) * 0.5))
    local h, w
    if kind == "char" then
        h = math.clamp(px * (worldH or 5.4), 22, 280)
        w = h * 0.52
    elseif kind == "gen" then
        h = math.clamp(px * 4.6, 14, 90)
        w = h * 0.8
    else
        h = math.clamp(px * 2.2, 8, 40)
        w = h
    end
    local x, y = sp.X - w * 0.5, sp.Y - h * 0.5
    pcall(function()
        if e.box then
            e.box.Position = Vector2.new(x, y)
            e.box.Size = Vector2.new(w, h)
            e.box.Color = color
            e.box.Transparency = 0
            e.box.Visible = true
        end
        if e.text then
            e.text.Position = Vector2.new(x, y - 15)
            e.text.Text = label
            e.text.Color = color
            e.text.Transparency = 0
            e.text.Visible = true
        end
        if e.line then
            if S.cfg.espTracer then
                e.line.From = Vector2.new(vp.X * 0.5, vp.Y - 8)
                e.line.To = Vector2.new(sp.X, sp.Y + h * 0.5)
                e.line.Color = color
                e.line.Transparency = 0.35
                e.line.Visible = true
            else
                e.line.Visible = false
            end
        end
    end)
end

local function survivorStatus(model, hum)
    if model:GetAttribute("IsCarried") == true then
        return "CARRIED"
    end
    if model:GetAttribute("IsHooked") == true then
        local p = pct(model:GetAttribute("HookedProgress"))
        return p and string.format("HOOKED %d%%", math.floor(p + 0.5)) or "HOOKED"
    end
    if model:GetAttribute("Knocked") == true or (hum and hum.Health <= 0) then
        return "DOWNED"
    end
    if model:GetAttribute("IsBeingHealed") == true then
        return "HEALING"
    end
    return nil
end

local function stepEsp()
    local cfg = S.cfg
    local survivorEsp = cfg.espSurvivor or (isLocalKiller() and cfg.killerSurvEsp)
    local any = cfg.espKiller
        or cfg.espSurvivor
        or survivorEsp
        or cfg.espGenerator
        or cfg.espPallet
        or cfg.espVault
        or cfg.espExit
        or cfg.espHook
        or cfg.espItems
        or cfg.espTracer
    if not any then
        clearEspDrawings()
        return
    end
    S.espUsed = {}
    S.hlUsed = {}
    local cache = S.cache
    if cfg.espKiller then
        for _, k in ipairs(cache.killers or {}) do
            local model = k.model
            local pname = model.Name
            local typeName = tostring(model:GetAttribute("MorphedKiller") or "Killer")
            local hum = k.hum
            local hp = hum and math.floor(hum.Health + 0.5) or 0
            local pos = k.root.Position + Vector3.new(0, k.yOff or 0, 0)
            local d = math.floor((pos - myPos()).Magnitude + 0.5)
            local chase = model:GetAttribute("IsChasing") == true and " · CHASING" or ""
            drawEntry(
                "killer:" .. tostring(model),
                pos,
                "char",
                string.format("KILLER · %s · %s · %d HP · %dm%s", pname, typeName, hp, d, chase),
                colors.killer,
                model,
                cfg.espKillerAura,
                k.height
            )
        end
    end
    if survivorEsp then
        for _, s in ipairs(cache.survivors or {}) do
            local model, hum = s.model, s.hum
            local hp = hum and math.floor(hum.Health + 0.5) or 0
            local maxHp = hum and math.floor(hum.MaxHealth + 0.5) or 100
            local pos = s.root.Position + Vector3.new(0, s.yOff or 0, 0)
            local d = math.floor((pos - myPos()).Magnitude + 0.5)
            local status = survivorStatus(model, hum)
            local label =
                string.format("%s · %d/%d HP%s · %dm", model.Name, hp, maxHp, status and (" · " .. status) or "", d)
            drawEntry("survivor:" .. tostring(model), pos, "char", label, colors.survivor, model, false, s.height)
        end
    end
    if cfg.espGenerator then
        for i, g in ipairs(cache.generators or {}) do
            local model = g.model
            local progress = genProgress(model)
            local repairing = tonumber(model:GetAttribute("PlayersRepairingCount")) or 0
            local regress = model:GetAttribute("Regressing") == true and " · REGRESS" or ""
            local extra = repairing > 0 and string.format(" · x%d", repairing) or ""
            local d = math.floor((g.root.Position - myPos()).Magnitude + 0.5)
            drawEntry(
                "generator:" .. tostring(model),
                g.root.Position,
                "gen",
                string.format("GEN %d · %d%%%s%s · %dm", i, math.floor(progress + 0.5), extra, regress, d),
                colors.generator,
                nil,
                false
            )
        end
    end
    if cfg.espPallet then
        for _, g in ipairs(cache.pallets or {}) do
            local model = g.model
            local p = model:FindFirstChild("Pallet", true)
            local broken = p and p:IsA("BasePart") and p.Transparency > 0.75
            local d = math.floor((g.root.Position - myPos()).Magnitude + 0.5)
            drawEntry(
                "pallet:" .. tostring(model),
                g.root.Position,
                "small",
                string.format(broken and "PALLET · BROKEN · %dm" or "PALLET · %dm", d),
                colors.pallet,
                nil,
                false
            )
        end
    end
    if cfg.espVault then
        for _, v in ipairs(cache.vaults or {}) do
            if v.part and v.part.Parent then
                local d = math.floor((v.part.Position - myPos()).Magnitude + 0.5)
                drawEntry(
                    "vault:" .. tostring(v.part),
                    v.part.Position,
                    "small",
                    string.format("%s · %dm", v.label, d),
                    colors.vault,
                    nil,
                    false
                )
            end
        end
    end
    if cfg.espExit then
        for _, e in ipairs(cache.exits or {}) do
            if e.part and e.part.Parent then
                local d = math.floor((e.part.Position - myPos()).Magnitude + 0.5)
                drawEntry(
                    "exit:" .. tostring(e.part),
                    e.part.Position,
                    "small",
                    string.format("EXIT · %dm", d),
                    colors.exit,
                    nil,
                    false
                )
            end
        end
    end
    if cfg.espHook then
        for _, h in ipairs(cache.hooks or {}) do
            if h.part and h.part.Parent then
                local d = math.floor((h.part.Position - myPos()).Magnitude + 0.5)
                drawEntry(
                    "hook:" .. tostring(h.part),
                    h.part.Position,
                    "small",
                    string.format("HOOK · %dm", d),
                    colors.hook,
                    nil,
                    false
                )
            end
        end
    end
    if cfg.espItems then
        for _, it in ipairs(cache.items or {}) do
            if it.root and it.root.Parent then
                local d = math.floor((it.root.Position - myPos()).Magnitude + 0.5)
                drawEntry(
                    "item:" .. tostring(it.inst),
                    it.root.Position,
                    "small",
                    string.format("%s · %dm", it.label, d),
                    colors.item,
                    nil,
                    false
                )
            end
        end
        for i, inst in ipairs(cache.chests or {}) do
            local root = partOf(inst)
            if root and root.Parent then
                local d = math.floor((root.Position - myPos()).Magnitude + 0.5)
                drawEntry(
                    "chest:" .. tostring(inst),
                    root.Position,
                    "small",
                    string.format("CHEST · %s · %dm", tostring(inst.Name), d),
                    colors.item,
                    nil,
                    false
                )
            end
        end
    end
    for key in pairs(S.espEntries) do
        if not S.espUsed[key] then
            removeEspEntry(key)
        end
    end
    for key, h in pairs(S.highlights) do
        if not S.hlUsed[key] then
            pcall(function()
                h:Destroy()
            end)
            S.highlights[key] = nil
        end
    end
    if S.hlFolder and next(S.highlights) == nil then
        pcall(function()
            S.hlFolder:Destroy()
        end)
        S.hlFolder = nil
    end
end

local function clearRadar()
    for _, dot in ipairs(S.radarDots) do
        if dot and dot.Parent then
            pcall(function()
                dot:Destroy()
            end)
        end
    end
    S.radarDots = {}
    if S.radarGui then
        pcall(function()
            S.radarGui:Destroy()
        end)
        S.radarGui, S.radarFrame = nil, nil
    end
end

local function ensureRadar()
    if S.radarGui and S.radarGui.Parent then
        return S.radarFrame
    end
    local parent = guiParent()
    if not parent then
        return nil
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NSMW_VD_Radar"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 45
    gui.Parent = parent
    local frame = Instance.new("Frame")
    frame.Name = "Radar"
    frame.AnchorPoint = Vector2.new(1, 1)
    frame.Position = UDim2.new(1, -16, 1, -16)
    frame.Size = UDim2.fromOffset(170, 170)
    frame.BackgroundColor3 = Color3.fromRGB(14, 14, 17)
    frame.BackgroundTransparency = 0.18
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(52, 52, 60)
    stroke.Thickness = 1
    stroke.Transparency = 0.3
    stroke.Parent = frame
    local title = Instance.new("TextLabel")
    title.Position = UDim2.fromOffset(10, 7)
    title.Size = UDim2.new(1, -20, 0, 14)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 10
    title.TextColor3 = Color3.fromRGB(170, 170, 182)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "RADAR"
    title.Parent = frame
    local center = Instance.new("Frame")
    center.AnchorPoint = Vector2.new(0.5, 0.5)
    center.Position = UDim2.new(0.5, 0, 0.55, 0)
    center.Size = UDim2.fromOffset(5, 5)
    center.BackgroundColor3 = Color3.fromRGB(240, 240, 245)
    center.BorderSizePixel = 0
    center.Parent = frame
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(1, 0)
    cc.Parent = center
    S.radarGui = gui
    S.radarFrame = frame
    return frame
end

local function radarDot(index)
    local d = S.radarDots[index]
    if d and d.Parent then
        return d
    end
    local frame = ensureRadar()
    if not frame then
        return nil
    end
    d = Instance.new("Frame")
    d.AnchorPoint = Vector2.new(0.5, 0.5)
    d.Size = UDim2.fromOffset(5, 5)
    d.BorderSizePixel = 0
    d.BackgroundColor3 = Color3.new(1, 1, 1)
    d.Parent = frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = d
    S.radarDots[index] = d
    return d
end

local function stepRadar()
    if not S.cfg.radarOn then
        if S.radarGui then
            clearRadar()
        end
        return
    end
    local frame = ensureRadar()
    if not frame then
        return
    end
    local origin = myPos()
    local cam = workspace.CurrentCamera
    local fwd = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
    fwd = Vector3.new(fwd.X, 0, fwd.Z)
    if fwd.Magnitude < 0.01 then
        fwd = Vector3.new(0, 0, -1)
    end
    fwd = fwd.Unit
    local right = Vector3.new(-fwd.Z, 0, fwd.X)
    local maxR = math.max(30, S.cfg.radarRange or 150)
    local cx, cy, radius = 85, 95, 67
    local points = {}
    local function add(pos, color)
        local rel = pos - origin
        local dx, dz = rel:Dot(right), rel:Dot(fwd)
        if (dx * dx + dz * dz) <= maxR * maxR then
            points[#points + 1] = {
                x = cx + (dx / maxR) * radius,
                y = cy - (dz / maxR) * radius,
                color = color,
            }
        end
    end
    for _, k in ipairs(S.cache.killers or {}) do
        if k.root then
            add(k.root.Position, colors.killer)
        end
    end
    for _, s in ipairs(S.cache.survivors or {}) do
        if s.root then
            add(s.root.Position, colors.survivor)
        end
    end
    if S.cfg.espGenerator then
        for _, g in ipairs(S.cache.generators or {}) do
            if g.root then
                add(g.root.Position, colors.generator)
            end
        end
    end
    if S.cfg.espExit then
        for _, e in ipairs(S.cache.exits or {}) do
            if e.part then
                add(e.part.Position, colors.exit)
            end
        end
    end
    if S.cfg.espHook then
        for _, h in ipairs(S.cache.hooks or {}) do
            if h.part then
                add(h.part.Position, colors.hook)
            end
        end
    end
    if S.cfg.espPallet then
        for _, p in ipairs(S.cache.pallets or {}) do
            if p.root then
                add(p.root.Position, colors.pallet)
            end
        end
    end
    if S.cfg.espVault then
        for _, v in ipairs(S.cache.vaults or {}) do
            if v.part then
                add(v.part.Position, colors.vault)
            end
        end
    end
    for i, p in ipairs(points) do
        local dot = radarDot(i)
        if dot then
            dot.Position = UDim2.fromOffset(p.x, p.y)
            dot.BackgroundColor3 = p.color
            dot.Visible = true
        end
    end
    for i = #points + 1, #S.radarDots do
        local dot = S.radarDots[i]
        if dot then
            dot.Visible = false
        end
    end
end

local function clearTracker()
    if S.trackerGui then
        pcall(function()
            S.trackerGui:Destroy()
        end)
        S.trackerGui = nil
    end
    S.trackerRows = {}
end

local function ensureTracker()
    if S.trackerGui and S.trackerGui.Parent then
        return S.trackerGui
    end
    local parent = guiParent()
    if not parent then
        return nil
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NSMW_VD_GeneratorTracker"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 46
    gui.Parent = parent
    local frame = Instance.new("Frame")
    frame.Name = "Trackers"
    frame.Position = UDim2.fromOffset(16, 82)
    frame.Size = UDim2.fromOffset(220, 30 + 8 * 21)
    frame.BackgroundColor3 = Color3.fromRGB(14, 14, 17)
    frame.BackgroundTransparency = 0.2
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(52, 52, 60)
    stroke.Thickness = 1
    stroke.Transparency = 0.3
    stroke.Parent = frame
    local title = Instance.new("TextLabel")
    title.Position = UDim2.fromOffset(10, 6)
    title.Size = UDim2.new(1, -20, 0, 16)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 10
    title.TextColor3 = Color3.fromRGB(170, 170, 182)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "GENERATORS"
    title.Parent = frame
    local rows = {}
    for i = 1, 8 do
        local row = Instance.new("Frame")
        row.Position = UDim2.fromOffset(10, 24 + (i - 1) * 21)
        row.Size = UDim2.new(1, -20, 0, 17)
        row.BackgroundTransparency = 1
        row.Visible = false
        row.Parent = frame
        local label = Instance.new("TextLabel")
        label.Position = UDim2.fromOffset(0, 0)
        label.Size = UDim2.new(1, -84, 1, 0)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.Gotham
        label.TextSize = 11
        label.TextColor3 = Color3.fromRGB(215, 215, 225)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Text = "GEN"
        label.Parent = row
        local bg = Instance.new("Frame")
        bg.AnchorPoint = Vector2.new(1, 0.5)
        bg.Position = UDim2.new(1, 0, 0.5, 0)
        bg.Size = UDim2.fromOffset(76, 4)
        bg.BackgroundColor3 = Color3.fromRGB(42, 42, 50)
        bg.BorderSizePixel = 0
        bg.Parent = row
        local bgc = Instance.new("UICorner")
        bgc.CornerRadius = UDim.new(1, 0)
        bgc.Parent = bg
        local fill = Instance.new("Frame")
        fill.Size = UDim2.fromScale(0, 1)
        fill.BackgroundColor3 = Color3.fromRGB(255, 205, 112)
        fill.BorderSizePixel = 0
        fill.Parent = bg
        local fc = Instance.new("UICorner")
        fc.CornerRadius = UDim.new(1, 0)
        fc.Parent = fill
        rows[i] = { row = row, label = label, fill = fill }
    end
    S.trackerGui = gui
    S.trackerRows = rows
    return gui
end

local function stepTracker()
    if not S.cfg.genTracker then
        if S.trackerGui then
            clearTracker()
        end
        return
    end
    local gui = ensureTracker()
    if not gui then
        return
    end
    local gens = S.cache.generators or {}
    for i, row in ipairs(S.trackerRows) do
        local g = gens[i]
        if g and g.root and g.root.Parent then
            local progress = genProgress(g.model)
            local repairing = tonumber(g.model:GetAttribute("PlayersRepairingCount")) or 0
            row.row.Visible = true
            row.label.Text = string.format(
                "GEN %d  %d%%%s",
                i,
                math.floor(progress + 0.5),
                repairing > 0 and ("  x" .. tostring(repairing)) or ""
            )
            row.fill.Size = UDim2.fromScale(math.clamp(progress / 100, 0, 1), 1)
            row.fill.BackgroundColor3 = progress >= 100 and Color3.fromRGB(138, 245, 171)
                or Color3.fromRGB(255, 205, 112)
        else
            row.row.Visible = false
        end
    end
end

-- ── Survivor automation ───────────────────────────────────────────────────────

local function nearestKiller(maxRange)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, maxRange
    for _, k in ipairs(S.cache.killers or {}) do
        if k.root and k.root.Parent then
            local d = (k.root.Position - root.Position).Magnitude
            if d <= bestD then
                best, bestD = k, d
            end
        end
    end
    return best, bestD
end

local function killerThreatening(k)
    if not k or not k.root then
        return false
    end
    if k.model:GetAttribute("IsStunned") == true then
        return false
    end
    if k.model:GetAttribute("IsChasing") == true then
        return true
    end
    local root = myRoot()
    if not root then
        return false
    end
    local to = root.Position - k.root.Position
    if to.Magnitude < 0.01 then
        return true
    end
    return k.root.CFrame.LookVector:Dot(to.Unit) > 0.15
end

local function tryParry(force)
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root then
        return false, "no character"
    end
    local now = os.clock()
    if not force and now - S.lastParry < 0.85 then
        return false
    end
    local item = equippedItemName()
    local mode = S.cfg.parryMode or "Auto"
    local useDagger = item == "Parrying Dagger" and mode ~= "Riot Shield"
    local useShield = item == "Riot Shield" and mode ~= "Dagger"
    if not useDagger and not useShield then
        return false, "equip Parrying Dagger or Riot Shield"
    end
    local R = remotesRoot()
    local items = R and R:FindFirstChild("Items")
    if not items then
        return false, "Items remotes missing"
    end
    if useDagger then
        local folder = items:FindFirstChild("Parrying Dagger")
        local parry = folder and folder:FindFirstChild("parry")
        if not parry then
            return false, "parry remote missing"
        end
        S.lastParry = now
        S.parryCount = (S.parryCount or 0) + 1
        local ok = pcall(function()
            parry:FireServer(ch)
        end)
        return ok, ok and "Dagger parry" or "parry failed"
    end
    if ch:GetAttribute("ItemStowed") == true then
        return false, "shield is stowed"
    end
    if (ch:GetAttribute("ActionState") or "") ~= "" then
        return false, "busy"
    end
    local folder = items:FindFirstChild("Riot Shield")
    local action = (S.cfg.shieldAction == "Rush") and "Rush" or "Charge"
    local remote = folder and folder:FindFirstChild(action)
    if not remote then
        return false, "shield remote missing"
    end
    S.lastParry = now
    S.parryCount = (S.parryCount or 0) + 1
    local counter = S.parryCounter
    S.parryCounter = counter + 1
    local ok = pcall(function()
        remote:FireServer(ch, counter)
    end)
    return ok, ok and ("Shield " .. action) or "shield failed"
end

local function stepAutoParry(now)
    if not S.cfg.autoParry then
        return
    end
    if now - S.lastParry < 0.85 then
        return
    end
    local k = nearestKiller(S.cfg.parryRange or 18)
    if not k then
        return
    end
    if not killerThreatening(k) then
        return
    end
    tryParry(false)
end

local function stopHeal()
    if not S.healTarget then
        return
    end
    local target, guid = S.healTarget, S.healGuid
    S.healTarget, S.healGuid = nil, nil
    local healing = remoteAt("Healing")
    local ev = healing and healing:FindFirstChild("HealEvent")
    local ch = LP.Character
    if ev and target and target.Parent then
        pcall(function()
            ev:FireServer(target, false, guid, ch)
        end)
    end
end

local function stepAutoHeal(now)
    local ch = LP.Character
    local root, hum = myRoot(), myHumanoid()
    local blocked = not (ch and root and hum)
        or ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or ch:GetAttribute("Knocked") == true
        or ch:GetAttribute("Trapped") == true
    if not S.cfg.autoHeal or blocked or hum.Health <= 0 or hum.Health > (S.cfg.healThreshold or 50) then
        if S.healTarget then
            stopHeal()
        end
        return
    end
    if S.healTarget then
        if S.healTarget ~= root or (now - S.healStarted) > 12 then
            stopHeal()
        end
        return
    end
    if now - S.lastHealTry < 1.5 then
        return
    end
    local ev = remoteAt("Healing", "HealEvent")
    if not ev then
        return
    end
    S.lastHealTry = now
    local guid = makeGuid()
    S.healTarget, S.healGuid, S.healStarted = root, guid, now
    pcall(function()
        ev:FireServer(root, true, guid, ch)
    end)
end

local function tryUnhook(force)
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root then
        return false, "no character"
    end
    if
        ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or ch:GetAttribute("Knocked") == true
    then
        return false, "cannot unhook right now"
    end
    local now = os.clock()
    if not force and now - S.lastUnhook < 2.5 then
        return false
    end
    local best, bestHook, bestD = nil, nil, math.huge
    for _, s in ipairs(S.cache.survivors or {}) do
        if s.model:GetAttribute("IsHooked") == true and s.root and s.root.Parent then
            for _, h in ipairs(S.cache.hooks or {}) do
                if h.part and h.part.Parent then
                    local d = (h.part.Position - s.root.Position).Magnitude
                    local myD = (h.part.Position - root.Position).Magnitude
                    if d <= 10 and myD <= (S.cfg.unhookRange or 10) and myD < bestD then
                        best, bestHook, bestD = s, h.part, myD
                    end
                end
            end
        end
    end
    if not best or not bestHook then
        return false, "no hooked survivor nearby"
    end
    local ev = remoteAt("Carry", "UnHookEvent")
    if not ev then
        return false, "unhook remote missing"
    end
    S.lastUnhook = now
    local ok = pcall(function()
        ev:FireServer(bestHook, ch)
    end)
    return ok, ok and ("unhooking " .. tostring(best.model.Name)) or "unhook failed"
end

local function stepAutoUnhook(now)
    if not S.cfg.autoUnhook then
        return
    end
    if now - S.lastUnhookTry < 0.5 then
        return
    end
    S.lastUnhookTry = now
    tryUnhook(false)
end

local function findNearestExit(range)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, range
    for _, e in ipairs(S.cache.exits or {}) do
        if e.part and e.part.Parent then
            local d = (e.part.Position - root.Position).Magnitude
            if d <= bestD then
                best, bestD = e.part, d
            end
        end
    end
    return best
end

local function stopExit()
    if not S.exitActive then
        return
    end
    local active = S.exitActive
    S.exitActive = nil
    local ev = remoteAt("Exit", "LeverEvent")
    local ch = LP.Character
    if ev and active.part and active.part.Parent then
        pcall(function()
            ev:FireServer(active.part, false, active.guid, ch)
        end)
    end
end

local function stepAutoExit(now)
    local ch = LP.Character
    local root = myRoot()
    local blocked = not (ch and root)
        or ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or ch:GetAttribute("Knocked") == true
        or ch:GetAttribute("Trapped") == true
    if not S.cfg.autoExit or blocked then
        if S.exitActive then
            stopExit()
        end
        return
    end
    local part = findNearestExit(S.cfg.exitRange or 14)
    if S.exitActive then
        if part and S.exitActive.part == part then
            return
        end
        stopExit()
    end
    if not part then
        return
    end
    if now - S.lastExitTry < 1.0 then
        return
    end
    local ev = remoteAt("Exit", "LeverEvent")
    if not ev then
        return
    end
    S.lastExitTry = now
    local guid = makeGuid()
    S.exitActive = { part = part, guid = guid }
    pcall(function()
        ev:FireServer(part, true, guid, ch)
    end)
end

local function stepHolds()
    local ch = LP.Character
    if not ch then
        releaseHold()
        return
    end
    local hooked = ch:GetAttribute("IsHooked") == true
    local carried = ch:GetAttribute("IsCarried") == true
    if carried and S.cfg.autoWiggle then
        local key = (math.floor(os.clock() / 0.11) % 2 == 0) and "A" or "D"
        setHold("wiggle", key)
        return
    end
    if hooked and not carried and S.cfg.selfUnhook then
        setHold("selfUnhook", tostring(LP:GetAttribute("kb_action") or "Space"))
        return
    end
    if S.holdOwner == "wiggle" or S.holdOwner == "selfUnhook" then
        releaseHold()
    end
end

local function fireSkillResult(sk)
    local ch = LP.Character
    if not ch then
        return false
    end
    local res
    if sk.kind == "gen" then
        res = remoteAt("Generator", "SkillCheckResultEvent")
        if not res then
            return false
        end
        return pcall(function()
            res:FireServer("success", 1, sk.a1, sk.a2, sk.a3, ch)
        end)
    end
    res = remoteAt("Healing", "SkillCheckResultEvent")
    if not res then
        return false
    end
    return pcall(function()
        res:FireServer("success", 1, sk.a1, sk.a2, ch)
    end)
end

local function stepSkill(now)
    if not S.cfg.autoSkill then
        S.skill = nil
        return
    end
    local sk = S.skill
    if not sk then
        return
    end
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    local gui = pg and pg:FindFirstChild("SkillCheckPromptGui")
    local check = gui and gui:FindFirstChild("Check")
    if not check or check.Visible ~= true then
        if now - sk.started > 1.2 then
            S.skill = nil
        end
        return
    end
    if sk.fired then
        if now - sk.firedAt > 3 then
            S.skill = nil
        end
        return
    end
    local line, goal = check:FindFirstChild("Line"), check:FindFirstChild("Goal")
    if not line or not goal then
        return
    end
    local diff = line.Rotation - goal.Rotation
    if diff >= 103 and diff <= 115 then
        sk.fired, sk.firedAt = true, now
        local keyName = tostring(LP:GetAttribute("kb_skillcheck") or "Space")
        local ok = tapKey(keyName)
        if not ok then
            fireSkillResult(sk)
        end
        S.skillCount = (S.skillCount or 0) + 1
    end
end

local function stepAttackAssist(now)
    if not S.cfg.attackAssist then
        return
    end
    local ch = LP.Character
    if not ch or not isLocalKiller() then
        return
    end
    local root = myRoot()
    if not root then
        return
    end
    if ch:GetAttribute("IsStunned") == true or ch:GetAttribute("Immobile") == true then
        return
    end
    if (ch:GetAttribute("ActionState") or "") ~= "" then
        return
    end
    if now - S.lastAttack < (S.cfg.attackCooldown or 0.75) then
        return
    end
    local best, bestD = nil, S.cfg.attackRange or 9
    for _, s in ipairs(S.cache.survivors or {}) do
        if
            s.root
            and s.root.Parent
            and s.model ~= ch
            and s.model:GetAttribute("IsHooked") ~= true
            and s.model:GetAttribute("IsCarried") ~= true
            and s.hum
            and s.hum.Health > 0
        then
            local d = (s.root.Position - root.Position).Magnitude
            if d <= bestD then
                best, bestD = s, d
            end
        end
    end
    if not best then
        return
    end
    local to = best.root.Position - root.Position
    if to.Magnitude > 0.01 and root.CFrame.LookVector:Dot(to.Unit) < 0.25 then
        return
    end
    local basic = remoteAt("Attacks", "BasicAttack")
    if not basic then
        return
    end
    S.lastAttack = now
    pcall(function()
        basic:FireServer()
    end)
end

-- ── Veil spear aim ────────────────────────────────────────────────────────────

local SPEAR_SPEED = 165
local SPEAR_GRAVITY = Vector3.new(0, -98.1, 0)
local SPEAR_MIN_CHARGE = 0.7
local SPEAR_MAX_CHARGE = 7
local SPEAR_MAX_LIFE = 4

local function spearServerNow()
    local ok, t = pcall(function()
        return workspace:GetServerTimeNow()
    end)
    if ok and type(t) == "number" then
        return t
    end
    return os.clock()
end

local function getSpearRemotes()
    local st, th = S.spearStateRemote, S.spearThrowRemote
    if st and st.Parent and th and th.Parent then
        return st, th
    end
    local veil = remoteAt("Killers", "Veil")
    if not veil then
        return nil, nil
    end
    st = veil:FindFirstChild("SpearState")
    th = veil:FindFirstChild("Spearthrow")
    if st then
        S.spearStateRemote = st
    end
    if th then
        S.spearThrowRemote = th
    end
    return S.spearStateRemote, S.spearThrowRemote
end

local function spearChargeDuration(now)
    local startAt = S.spearChargeAt
    if type(startAt) ~= "number" then
        return 1.0
    end
    local t = (now or spearServerNow()) - startAt
    return math.clamp(t, SPEAR_MIN_CHARGE, SPEAR_MAX_CHARGE)
end

local function solveSpearStatic(origin, aimPos, speed)
    local delta = aimPos - origin
    local dx, dz = delta.X, delta.Z
    local dy = delta.Y
    local g = -SPEAR_GRAVITY.Y
    local r2 = dx * dx + dz * dz
    local a = 0.25 * g * g
    local b = dy * g - speed * speed
    local c = r2 + dy * dy
    local disc = b * b - 4 * a * c
    if disc < 0 then
        return nil
    end
    local sq = math.sqrt(disc)
    local u1 = (-b - sq) / (2 * a)
    local u2 = (-b + sq) / (2 * a)
    local t
    if u1 > 0 then
        t = math.sqrt(u1)
    elseif u2 > 0 then
        t = math.sqrt(u2)
    else
        return nil
    end
    local need = delta - SPEAR_GRAVITY * (0.5 * t * t)
    if need.Magnitude < 0.01 then
        return nil
    end
    return need.Unit, t
end

local function solveSpearDirection(origin, targetPos, targetVel, speed, lead)
    if not origin or not targetPos then
        return nil
    end
    speed = math.clamp(tonumber(speed) or SPEAR_SPEED, 1, SPEAR_SPEED)
    lead = math.clamp(tonumber(lead) or 1, 0, 2)
    local vel = targetVel or Vector3.new(0, 0, 0)
    local dist = (targetPos - origin).Magnitude
    if dist < 0.5 then
        return nil
    end
    local t = dist / speed
    local dir = nil
    for _ = 1, 5 do
        local aim = targetPos + vel * (t * lead)
        dir, t = solveSpearStatic(origin, aim, speed)
        if not dir then
            return nil
        end
    end
    if t > SPEAR_MAX_LIFE then
        return nil
    end
    return dir, t
end

local function rootVelocity(root)
    if not root then
        return Vector3.new(0, 0, 0)
    end
    local ok, v = pcall(function()
        return root.AssemblyLinearVelocity
    end)
    if ok and typeof(v) == "Vector3" then
        return v
    end
    local ok2, v2 = pcall(function()
        return root.Velocity
    end)
    if ok2 and typeof(v2) == "Vector3" then
        return v2
    end
    return Vector3.new(0, 0, 0)
end

local function spearWallBlocked(origin, targetPos, ch, targetModel)
    local ok, hit = pcall(function()
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local filter = {}
        if ch then
            filter[#filter + 1] = ch
        end
        if targetModel then
            filter[#filter + 1] = targetModel
        end
        params.FilterDescendantsInstances = filter
        params.IgnoreWater = true
        return workspace:Raycast(origin, targetPos - origin, params)
    end)
    return ok and hit ~= nil
end

local function computeSpearAim(origin, lookDir, chargeDur, now)
    local ch = LP.Character
    if not ch or not origin or not lookDir then
        return nil
    end
    if not isLocalKiller() then
        return nil
    end
    local range = tonumber(S.cfg.spearRange) or 250
    local fov = math.clamp(tonumber(S.cfg.spearFov) or 55, 5, 180)
    local cosHalf = math.cos(math.rad(fov * 0.5))
    local speed = math.clamp((chargeDur or 1.0) * SPEAR_SPEED, 1, SPEAR_SPEED)
    local lead = tonumber(S.cfg.spearLead) or 1.0
    local piercing = (chargeDur or 0) >= 2
    local best, bestScore, bestDir, bestTime = nil, math.huge, nil, nil
    for _, s in ipairs(S.cache.survivors or {}) do
        local model, root, hum = s.model, s.root, s.hum
        if
            root
            and root.Parent
            and model
            and model.Parent
            and model ~= ch
            and (not hum or hum.Health > 0)
            and model:GetAttribute("IsHooked") ~= true
            and model:GetAttribute("IsCarried") ~= true
            and model:GetAttribute("Knocked") ~= true
        then
            local aimPos = root.Position + Vector3.new(0, s.yOff or 0, 0)
            local to = aimPos - origin
            local dist = to.Magnitude
            if dist >= 1 and dist <= range then
                local dot = dist > 0.01 and lookDir:Dot(to * (1 / dist)) or 0
                if dot >= cosHalf then
                    local dir, ft = solveSpearDirection(origin, aimPos, rootVelocity(root), speed, lead)
                    if dir and ft then
                        local blocked = S.cfg.spearWallCheck == true
                            and not piercing
                            and spearWallBlocked(origin, aimPos, ch, model)
                        if not blocked then
                            local score = (1 - dot) * 1000 + dist * 0.001
                            if score < bestScore then
                                best, bestScore, bestDir, bestTime = s, score, dir, ft
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then
        return nil
    end
    return {
        target = best,
        model = best.model,
        root = best.root,
        direction = bestDir,
        flightTime = bestTime,
        origin = origin,
        chargeDur = chargeDur,
        speed = speed,
        piercing = piercing,
    }
end

local function removeSpearHook()
    if S.spearHookInstalled and type(hookmetamethod) == "function" and type(S.spearOldHook) == "function" then
        pcall(function()
            hookmetamethod(game, "__namecall", S.spearOldHook)
        end)
    end
    S.spearHookInstalled = false
    S.spearOldHook = nil
end

local function installSpearHook()
    if S.spearHookInstalled then
        return true
    end
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
        S.spearStatus = "hook unavailable"
        return false
    end
    local old
    local hookFn = function(self, ...)
        if not alive() or S.dead or not S.cfg.spearAim or type(old) ~= "function" then
            if type(old) == "function" then
                return old(self, ...)
            end
            return nil
        end
        if type(checkcaller) == "function" then
            local okc, isOurs = pcall(checkcaller)
            if okc and isOurs then
                return old(self, ...)
            end
        end
        if getnamecallmethod() == "FireServer" then
            local st, th = getSpearRemotes()
            if st and self == st then
                local a1, a2, a3 = ...
                if a1 == "charge" then
                    S.spearChargeSeq = a2
                    S.spearChargeAt = type(a3) == "number" and a3 or spearServerNow()
                    S.spearStatus = "charging"
                elseif a1 == "cancel" then
                    if S.spearChargeSeq == nil or S.spearChargeSeq == a2 then
                        S.spearChargeSeq, S.spearChargeAt = nil, nil
                        S.spearStatus = "idle"
                    end
                end
                return old(self, ...)
            elseif th and self == th then
                local args = { ... }
                local packet = args[1]
                if type(packet) == "table" then
                    local now = spearServerNow()
                    local seq = packet.Sequence
                    local chargeDur = spearChargeDuration(now)
                    if S.spearChargeSeq ~= nil and seq ~= nil and S.spearChargeSeq ~= seq then
                        chargeDur = 1.0
                    end
                    local origin, look = packet.Origin, packet.Direction
                    if typeof(origin) == "Vector3" and typeof(look) == "Vector3" then
                        local aim = computeSpearAim(origin, look.Unit, chargeDur, now)
                        if aim then
                            local newPacket = {}
                            for k, v in pairs(packet) do
                                newPacket[k] = v
                            end
                            newPacket.Direction = aim.direction
                            S.spearLast = {
                                seq = seq,
                                at = now,
                                target = aim.model and aim.model.Name or "?",
                                direction = aim.direction,
                                chargeDur = chargeDur,
                                speed = aim.speed,
                                piercing = aim.piercing,
                            }
                            S.spearStatus = "aimed"
                            if S.cfg.spearMode == "Camera" then
                                local cam = workspace.CurrentCamera
                                if cam then
                                    local camPos = cam.CFrame.Position
                                    pcall(function()
                                        cam.CFrame = CFrame.lookAt(camPos, camPos + aim.direction)
                                    end)
                                end
                            end
                            args[1] = newPacket
                            S.spearChargeSeq, S.spearChargeAt = nil, nil
                            if args[2] == nil then
                                return old(self, newPacket)
                            end
                            return old(self, unpack(args))
                        else
                            S.spearStatus = "no target"
                        end
                    end
                end
                S.spearChargeSeq, S.spearChargeAt = nil, nil
                return old(self, ...)
            end
        end
        return old(self, ...)
    end
    local ok, prev = pcall(function()
        return hookmetamethod(game, "__namecall", hookFn)
    end)
    if ok and type(prev) == "function" then
        old = prev
        S.spearOldHook = prev
        S.spearHookInstalled = true
        return true
    end
    S.spearStatus = "hook failed"
    return false
end

local function ensureSpearHook()
    if S.spearHookInstalled then
        return true
    end
    if not S.cfg.spearAim then
        return false
    end
    local now = os.clock()
    if S.spearHookRetry and now - S.spearHookRetry < 1.5 then
        return false
    end
    S.spearHookRetry = now
    return installSpearHook()
end

local function ensureSpearCircle()
    if S.spearCircle then
        return S.spearCircle
    end
    local c = newDrawing("Circle")
    if not c then
        return nil
    end
    pcall(function()
        c.Thickness = 1.5
        c.Filled = false
        c.NumSides = 64
        c.Color = Color3.fromRGB(235, 235, 240)
        c.Transparency = 0.35
        c.Visible = false
    end)
    S.spearCircle = c
    return c
end

local function removeSpearCircle()
    if S.spearCircle then
        pcall(function()
            S.spearCircle.Visible = false
        end)
        pcall(function()
            S.spearCircle:Remove()
        end)
        S.spearCircle = nil
    end
end

local function stopSpearAim()
    removeSpearHook()
    removeSpearCircle()
    S.spearChargeSeq, S.spearChargeAt, S.spearTarget, S.spearLast = nil, nil, nil, nil
    S.spearStatus = "idle"
end

local function stepSpearAim(now)
    if not S.cfg.spearAim then
        if S.spearHookInstalled then
            removeSpearHook()
        end
        removeSpearCircle()
        S.spearChargeSeq, S.spearChargeAt, S.spearTarget = nil, nil, nil
        return
    end
    ensureSpearHook()
    local ch = LP.Character
    local cam = workspace.CurrentCamera
    if not ch then
        S.spearChargeSeq, S.spearChargeAt, S.spearTarget = nil, nil, nil
    end
    local show = S.cfg.spearFovShow ~= false and ch ~= nil and cam ~= nil and isLocalKiller()
    if not isLocalKiller() then
        S.spearChargeSeq, S.spearChargeAt = nil, nil
    end
    local circle = show and ensureSpearCircle() or nil
    if circle and cam then
        local vp = cam.ViewportSize
        local fov = math.clamp(tonumber(S.cfg.spearFov) or 55, 5, 180)
        local camFov = math.clamp(tonumber(cam.FieldOfView) or 70, 1, 179)
        local r = (math.tan(math.rad(fov * 0.5)) / math.max(math.tan(math.rad(camFov * 0.5)), 0.01)) * (vp.Y * 0.5)
        pcall(function()
            circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            circle.Radius = math.clamp(r, 6, math.max(vp.X, vp.Y))
            circle.Visible = true
        end)
    elseif S.spearCircle then
        pcall(function()
            S.spearCircle.Visible = false
        end)
    end
    if ch and cam and S.spearChargeAt ~= nil and isLocalKiller() then
        local sNow = spearServerNow()
        local chargeDur = spearChargeDuration(sNow)
        local origin = cam.CFrame.Position
        local look = cam.CFrame.LookVector
        local aim = computeSpearAim(origin, look, chargeDur, sNow)
        if aim then
            S.spearTarget = aim.model
            if S.cfg.spearMode == "Camera" then
                pcall(function()
                    cam.CFrame = CFrame.lookAt(origin, origin + aim.direction)
                end)
            end
        else
            S.spearTarget = nil
        end
    else
        S.spearTarget = nil
    end
end

-- ── Utility ───────────────────────────────────────────────────────────────────

local function findNearestVault(range)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, range
    for _, v in ipairs(S.cache.vaults or {}) do
        if v.part and v.part.Parent then
            local d = (v.part.Position - root.Position).Magnitude
            if d <= bestD then
                best, bestD = v.part, d
            end
        end
    end
    return best
end

local function tryVault(force)
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root then
        return false, "no character"
    end
    if ch:GetAttribute("Trapped") == true or ch:GetAttribute("Rooted") == true then
        return false, "cannot vault"
    end
    local now = os.clock()
    if not force and now - S.lastVault < 0.8 then
        return false
    end
    local point = findNearestVault(S.cfg.vaultRange or 10)
    if not point then
        return false, "no vault point nearby"
    end
    local vb = remoteAt("Window", "Vaultbindable")
    if not vb then
        return false, "vault remote missing"
    end
    S.lastVault = now
    local sprinting = ch:GetAttribute("Sprinting") == true
    local ok = pcall(function()
        vb:Fire(point, sprinting, makeGuid())
    end)
    return ok, ok and "vaulting" or "vault failed"
end

local function stepAutoVault(now)
    if not S.cfg.autoVault then
        return
    end
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root then
        return
    end
    if ch:GetAttribute("IsHooked") or ch:GetAttribute("IsCarried") or ch:GetAttribute("Knocked") then
        return
    end
    if (ch:GetAttribute("ActionState") or "") ~= "" then
        return
    end
    if now - S.lastVault < 0.8 then
        return
    end
    tryVault(false)
end

local function teleportTo(pos, label)
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root then
        return false, "no character"
    end
    local ok = pcall(function()
        root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
    end)
    return ok, ok and ("teleported: " .. tostring(label)) or "teleport failed"
end

local function nearestOf(list, kind)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, math.huge
    for _, item in ipairs(list or {}) do
        local p = item.root or item.part
        if p and p.Parent then
            local d = (p.Position - root.Position).Magnitude
            if d < bestD then
                best, bestD = p, d
            end
        end
    end
    return best
end

local function tpGenerator()
    local p = nearestOf(S.cache.generators or {}, "generator")
    if not p then
        return false, "no generator found"
    end
    return teleportTo(p.Position, "nearest generator")
end

local function tpExit()
    local p = nearestOf(S.cache.exits or {}, "exit")
    if not p then
        return false, "no exit found"
    end
    return teleportTo(p.Position, "exit gate")
end

local function saveSafeSpot()
    local root = myRoot()
    if not root then
        return false, "no character"
    end
    S.cfg.safeX, S.cfg.safeY, S.cfg.safeZ = root.Position.X, root.Position.Y, root.Position.Z
    markDirty()
    return true, string.format("safe spot saved (%.0f, %.0f, %.0f)", root.Position.X, root.Position.Y, root.Position.Z)
end

local function tpSafeSpot()
    local x, y, z = tonumber(S.cfg.safeX), tonumber(S.cfg.safeY), tonumber(S.cfg.safeZ)
    if not x or not y or not z or (math.abs(x) < 0.1 and math.abs(y) < 0.1 and math.abs(z) < 0.1) then
        return false, "save a safe spot first"
    end
    return teleportTo(Vector3.new(x, y, z), "safe spot")
end

local function claimMedal(force)
    local now = os.clock()
    if not force and now - S.lastMedal < (S.cfg.medalInterval or 5) then
        return false
    end
    S.lastMedal = now
    local claim = remoteAt("Events", "Medal", "MedalQuestClaim")
    if not claim then
        return false, "medal remote missing"
    end
    task.spawn(function()
        if not alive() then
            return
        end
        pcall(function()
            claim:InvokeServer()
        end)
    end)
    return true, "medal quests claimed"
end

local function updateLabels()
    if S.lblSpear then
        local status = S.spearStatus or "idle"
        local target = S.spearTarget and (" · target " .. tostring(S.spearTarget.Name)) or ""
        local last = S.spearLast
        if last then
            target = target
                .. string.format(
                    " · last %s %.2fs%s",
                    tostring(last.target),
                    last.chargeDur or 0,
                    last.piercing and " pierce" or ""
                )
        end
        S.lblSpear:set_text(status .. target)
    end
    if S.lblLive then
        local c = S.cache
        S.lblLive:set_text(
            string.format(
                "killers %d · survivors %d · generators %d · pallets %d · exits %d",
                #(c.killers or {}),
                #(c.survivors or {}),
                #(c.generators or {}),
                #(c.pallets or {}),
                #(c.exits or {})
            )
        )
    end
    if S.lblAuto then
        local ch = LP.Character
        local flags = {}
        if S.cfg.autoSkill then
            flags[#flags + 1] = "skill"
        end
        if S.cfg.autoParry then
            flags[#flags + 1] = "parry"
        end
        if S.cfg.autoHeal then
            flags[#flags + 1] = "heal"
        end
        if S.cfg.autoUnhook then
            flags[#flags + 1] = "unhook"
        end
        if S.cfg.autoExit then
            flags[#flags + 1] = "exit"
        end
        if S.holdOwner then
            flags[#flags + 1] = "holding " .. tostring(S.holdKey)
        end
        local state = ch and tostring(ch:GetAttribute("ActionState") or "idle") or "no character"
        S.lblAuto:set_text(
            string.format(
                "%s · %s · skills %d · parries %d",
                state,
                #flags > 0 and table.concat(flags, ", ") or "idle",
                S.skillCount or 0,
                S.parryCount or 0
            )
        )
    end
end

-- ── Emotes (client-side animation + props) ────────────────────────────────────

local function emoteFolder()
    local em = ReplicatedStorage:FindFirstChild("Emotes")
    return em
end

local function emoteList()
    local em = emoteFolder()
    local list = {}
    if em then
        for _, c in ipairs(em:GetChildren()) do
            if c:GetAttribute("animationid") ~= nil then
                list[#list + 1] = c.Name
            end
        end
    end
    table.sort(list)
    if #list == 0 then
        list = { "Wave", "Point", "The Dab", "Griddy", "Backflip", "Kwik Flip", "Thriller", "24 Hour Cinderella" }
    end
    return list
end

local function stopEmoteLocal(fireRemote)
    if S.emoteTrack then
        pcall(function()
            S.emoteTrack:Stop(0)
        end)
        pcall(function()
            S.emoteTrack:Destroy()
        end)
        S.emoteTrack = nil
    end
    if S.emoteAnim then
        pcall(function()
            S.emoteAnim:Destroy()
        end)
        S.emoteAnim = nil
    end
    if S.emoteSound then
        pcall(function()
            S.emoteSound:Stop()
        end)
        pcall(function()
            S.emoteSound:Destroy()
        end)
        S.emoteSound = nil
    end
    for i = #S.emoteProps, 1, -1 do
        pcall(function()
            S.emoteProps[i]:Destroy()
        end)
        S.emoteProps[i] = nil
    end
    local ch = S.emoteChar or LP.Character
    if ch then
        for _, d in ipairs(ch:GetDescendants()) do
            if d:IsA("Motor6D") and string.sub(d.Name, 1, 16) == "NSMW_EmoteMotor_" then
                pcall(function()
                    d:Destroy()
                end)
            end
        end
    end
    S.emoteChar = nil
    S.emoteName = nil
    if fireRemote then
        local eh = remoteAt("EmoteHandler")
        if eh then
            pcall(function()
                eh:FireServer("StopEmote")
            end)
        end
    end
end

local function weldEmoteProp(model, char)
    local attrPart = model:GetAttribute("Part0")
    local attrPos = model:GetAttribute("position")
    local attrOri = model:GetAttribute("orientation")
    local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
    local body = type(attrPart) == "string" and char:FindFirstChild(attrPart, true) or nil
    if not body or not primary then
        return nil
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = false
            d.CanCollide = false
            d.Massless = true
        end
    end
    local clone = model:Clone()
    clone.Parent = char
    local p1 = clone.PrimaryPart or clone:FindFirstChild(primary.Name, true)
    if not p1 then
        pcall(function()
            clone:Destroy()
        end)
        return nil
    end
    local motor = Instance.new("Motor6D")
    motor.Name = "NSMW_EmoteMotor_" .. model.Name .. "_" .. tostring(#S.emoteProps + 1)
    motor.Part0 = body
    motor.Part1 = p1
    if typeof(attrPos) == "Vector3" and typeof(attrOri) == "Vector3" then
        motor.C0 = CFrame.new(attrPos) * CFrame.Angles(math.rad(attrOri.X), math.rad(attrOri.Y), math.rad(attrOri.Z))
    end
    motor.Parent = clone
    return clone
end

local function playEmoteLocal(name)
    if S.dead then
        return false, "unloaded"
    end
    local em = emoteFolder()
    local folder = em and em:FindFirstChild(tostring(name or ""))
    if not folder then
        return false, "emote not found"
    end
    local animId = folder:GetAttribute("animationid")
    if type(animId) ~= "string" or animId == "" then
        return false, "emote has no animation"
    end
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum)
    if not ch or not hum or not animator or hum.Health <= 0 then
        return false, "no character"
    end

    stopEmoteLocal(true)
    local anim = Instance.new("Animation")
    anim.AnimationId = animId
    local ok, track = pcall(function()
        return animator:LoadAnimation(anim)
    end)
    if not ok or not track then
        anim:Destroy()
        return false, "animation failed to load"
    end
    track.Priority = Enum.AnimationPriority.Action2
    track.Looped = S.cfg.emoteLoop ~= false
    track:Play(0.1)
    S.emoteTrack = track
    S.emoteAnim = anim
    S.emoteChar = ch
    S.emoteName = folder.Name
    local song = folder:GetAttribute("Song")
    if type(song) == "string" and song ~= "" and song ~= "0" and song ~= "rbxassetid://0" then
        local snd = Instance.new("Sound")
        snd.Name = "NSMW_EmoteSound"
        snd.SoundId = song
        snd.Volume = 0.5
        snd.Looped = track.Looped
        local songStart = folder:GetAttribute("SongStart")
        if type(songStart) == "number" and songStart > 0 then
            snd.TimePosition = songStart
        end
        snd.Parent = SoundService
        pcall(function()
            snd:Play()
        end)
        S.emoteSound = snd
    end
    for _, c in ipairs(folder:GetChildren()) do
        if c:IsA("Model") then
            local prop = weldEmoteProp(c, ch)
            if prop then
                S.emoteProps[#S.emoteProps + 1] = prop
            end
        end
    end
    return true, "playing " .. folder.Name
end

local function stepEmoteGuard()
    if not S.emoteTrack then
        return
    end
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local state = ch and (ch:GetAttribute("ActionState") or "") or ""
    local busy = not ch
        or ch ~= S.emoteChar
        or not hum
        or hum.Health <= 0
        or state ~= ""
        or ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or ch:GetAttribute("Knocked") == true
        or ch:GetAttribute("Ragdolled") == true
    if busy or not S.emoteTrack.IsPlaying then
        stopEmoteLocal(false)
    end
end

-- ── Skill check event capture ─────────────────────────────────────────────────

local function setupSkillEvents()
    task.spawn(function()
        local root
        for _ = 1, 60 do
            root = remotesRoot()
            if root and root:FindFirstChild("Generator") and root:FindFirstChild("Healing") then
                break
            end
            if not alive() then
                return
            end
            task.wait(0.25)
        end
        if not root or not alive() then
            return
        end
        local gen = root:FindFirstChild("Generator")
        local heal = root:FindFirstChild("Healing")
        local genEvent = gen and gen:FindFirstChild("SkillCheckEvent")
        if genEvent then
            conn(genEvent.OnClientEvent:Connect(function(a1, a2, a3, a4, a5)
                if not alive() or not S.cfg.autoSkill then
                    return
                end
                local ch = LP.Character
                if not ch or a4 ~= ch then
                    return
                end
                if a5 ~= nil then
                    local ci = ch:FindFirstChild("CheckInterractable")
                    if not ci or ci:GetAttribute("RepairRequestId") ~= a5 then
                        return
                    end
                end
                S.skill = { kind = "gen", a1 = a1, a2 = a2, a3 = a3, started = os.clock(), fired = false }
            end))
        end
        local healEvent = heal and heal:FindFirstChild("SkillCheckEvent")
        if healEvent then
            conn(healEvent.OnClientEvent:Connect(function(a1, a2, a3, a4)
                if not alive() or not S.cfg.autoSkill then
                    return
                end
                local ch = LP.Character
                if not ch or a3 ~= ch then
                    return
                end
                if a4 ~= nil then
                    local ci = ch:FindFirstChild("CheckInterractable")
                    if not ci or ci:GetAttribute("HealRequestId") ~= a4 then
                        return
                    end
                end
                S.skill = { kind = "heal", a1 = a1, a2 = a2, started = os.clock(), fired = false }
            end))
        end
    end)
end

-- ── UI ───────────────────────────────────────────────────────────────────────

local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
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

local function toggle(group, key, title, cb, desc)
    local w = group:create_toggle({
        bind_id = key,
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
            markDirty()
        end,
    })
    if key then
        S.uiChk[key] = w
    end
    return w
end

local function slider(group, key, title, mn, mx, inc, rounding, suffix, cb)
    local w = group:create_slider(nil, {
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
            markDirty()
        end,
    })
    if key then
        S.uiChk[key] = w
    end
    return w
end

local function dropdown(group, key, title, options, cb, desc)
    local w = group:create_dropdown(nil, {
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
            markDirty()
        end,
    })
    if key then
        S.uiChk[key] = w
    end
    return w
end

local function button(group, title, text, fn)
    return group:create_button(nil, {
        title = title,
        button_text = text,
        callback = function()
            if S.dead then
                return false
            end
            local ok, msg = fn()
            if msg then
                toast(msg)
            end
            return ok
        end,
    })
end

pcall(loadConfig)

if type(guiLib) == "table" and guiLib.version == 2 then
    G.NSMW_GUI = guiLib
    ui = guiLib.new({
        title = "NSMW  ·  Violence District",
        config_path = "NSMW_UI/violencedistrict_ui.json",
        on_unload = function()
            if S.unload then
                S.unload()
            end
        end,
    })
    syncUiFromCfg = function()
        for k, w in pairs(S.uiChk) do
            if S.cfg[k] ~= nil and type(w.set_value) == "function" then
                pcall(function()
                    w:set_value(S.cfg[k], true)
                end)
            end
        end
    end

    local espTab = ui:create_tab("ESP & Radar", "file:visual", "Main")
    local survivorTab = ui:create_tab("Survivor", "file:combat", "Combat")
    local killerTab = ui:create_tab("Killer", "file:shield", "Combat")
    local visualsTab = ui:create_tab("Visuals", "file:camera", "Visuals")
    local utilityTab = ui:create_tab("Utility", "file:player", "Utility")
    local emoteTab = ui:create_tab("Emotes", "file:emotes", "Utility")

    -- ESP & Radar
    do
        local gEntities = espTab:create_group("Entity ESP", "left")
        toggle(gEntities, "espKiller", "Killer ESP", function(v)
            if not v then
                for key in pairs(S.espEntries) do
                    if string.sub(key, 1, 7) == "killer:" then
                        removeEspEntry(key)
                    end
                end
                for key, h in pairs(S.highlights) do
                    if string.sub(key, 1, 3) == "hl:" then
                        pcall(function()
                            h:Destroy()
                        end)
                        S.highlights[key] = nil
                    end
                end
            end
        end, "Name, killer type, HP, distance and aura")
        toggle(gEntities, "espKillerAura", "Killer Aura", nil, "Soft Highlight around killer models")
        slider(gEntities, "espAuraOpacity", "Aura Opacity", 0.05, 0.9, 0.05, false, "", nil)
        toggle(gEntities, "espSurvivor", "Survivor ESP", nil, "Name, HP and hooked/downed/carried status")
        toggle(gEntities, "espGenerator", "Generator ESP", nil, "Repair progress and repairing count")
        toggle(gEntities, "espPallet", "Pallet ESP", nil, "Show pallet locations and broken state")
        toggle(gEntities, "espVault", "Window / Vault ESP", nil, "VaultPoint and window tags")
        toggle(gEntities, "espExit", "Exit Lever / Gate ESP", nil, "Exit lever and gate tags")
        toggle(gEntities, "espHook", "Hook ESP", nil, "HookPoint locations")
        toggle(gEntities, "espItems", "Item / Chest ESP", nil, "Item tags and nearby chest models")
        toggle(gEntities, "espTracer", "Tracer Lines", nil, "Line from screen bottom to each entity")
        slider(gEntities, "espMaxDist", "Max ESP Distance", 40, 1500, 10, true, " st", nil)

        local gRadar = espTab:create_group("Radar", "right")
        toggle(gRadar, "radarOn", "Radar", nil, "Top-down radar using camera heading")
        slider(gRadar, "radarRange", "Radar Range", 40, 400, 10, true, " st", nil)
        local gLive = espTab:create_group("Live Session", "right")
        S.lblLive = gLive:create_label(nil, { title = "Detected", text = "scanning..." })
        gLive:create_label(nil, {
            title = "Info",
            text = "ESP refreshes from CollectionService tags. Aura uses Highlight; boxes and text use Drawing.",
        })
    end

    -- Survivor
    do
        local gSkill = survivorTab:create_group("Perfect Skill Check", "left")
        toggle(gSkill, "autoSkill", "Auto Perfect Skill Check", function(v)
            if not v then
                S.skill = nil
            end
        end, "Generator + healing checks; uses native input first")
        gSkill:create_label(nil, {
            title = "How it works",
            text = "Captures SkillCheckEvent, watches Line.Rotation against Goal.Rotation and taps your kb_skillcheck key inside the 103–115° success window. Falls back to SkillCheckResultEvent only when native input is unavailable.",
        })

        local gParry = survivorTab:create_group("Parry / Block", "left")
        toggle(gParry, "autoParry", "Auto Parry / Block", nil, "Only fires while killer is near and threatening")
        dropdown(
            gParry,
            "parryMode",
            "Item Mode",
            { "Auto", "Dagger", "Riot Shield" },
            nil,
            "Auto follows the equipped item"
        )
        dropdown(
            gParry,
            "shieldAction",
            "Shield Action",
            { "Charge", "Rush" },
            nil,
            "Charge is used as the block action by default"
        )
        slider(gParry, "parryRange", "Trigger Range", 4, 40, 1, true, " st", nil)

        local gHeal = survivorTab:create_group("Healing & Rescue", "right")
        toggle(gHeal, "autoHeal", "Auto Heal Self", function(v)
            if not v then
                stopHeal()
            end
        end, "Starts self-heal when HP is at or below threshold")
        slider(gHeal, "healThreshold", "Heal Below HP", 10, 100, 5, true, " HP", nil)
        toggle(gHeal, "autoUnhook", "Auto Unhook Teammate", nil, "Finds a hooked survivor and nearby HookPoint")
        slider(gHeal, "unhookRange", "Unhook Range", 4, 30, 1, true, " st", nil)
        toggle(gHeal, "selfUnhook", "Auto Self Unhook", nil, "Holds your action key while hooked")
        toggle(gHeal, "autoWiggle", "Auto Wiggle", nil, "Alternates A/D while carried")
        toggle(gHeal, "autoExit", "Auto Open Exit Lever", function(v)
            if not v then
                stopExit()
            end
        end, "Starts LeverEvent and stops it when interrupted")
        slider(gHeal, "exitRange", "Exit Lever Range", 4, 40, 1, true, " st", nil)

        local gManual = survivorTab:create_group("Manual Actions", "right")
        button(gManual, "Parry Now", "Parry", function()
            return tryParry(true)
        end)
        button(gManual, "Unhook Nearest", "Unhook", function()
            return tryUnhook(true)
        end)
        S.lblAuto = gManual:create_label(nil, { title = "Live State", text = "idle" })
    end

    -- Killer
    do
        local gEsp = killerTab:create_group("Killer Helper ESP", "left")
        toggle(gEsp, "killerSurvEsp", "Survivor ESP (Killer)", nil, "Survivors with HP and hooked/downed state")
        toggle(gEsp, "genTracker", "Generator Progress Tracker", nil, "Compact HUD with progress bars")
        gEsp:create_label(nil, {
            title = "Tip",
            text = "Survivor ESP also works from the ESP tab. Tracker reads RepairProgress, PlayersRepairingCount and Regressing.",
        })

        local gAssist = killerTab:create_group("Attack Assist", "left")
        toggle(gAssist, "attackAssist", "Auto Basic Attack", nil, "Only when a survivor is in front and in range")
        slider(gAssist, "attackRange", "Attack Range", 3, 20, 1, true, " st", nil)
        slider(gAssist, "attackCooldown", "Attack Cooldown", 0.3, 3, 0.05, false, " s", nil)

        local gSpear = killerTab:create_group("Veil Spear Aim", "left")
        toggle(gSpear, "spearAim", "Veil Spear Aim", function(v)
            if not v then
                stopSpearAim()
            end
        end, "Silent aim for Veil Spearthrow: solves charge speed, gravity and target lead")
        dropdown(
            gSpear,
            "spearMode",
            "Aim Mode",
            { "Silent", "Camera" },
            nil,
            "Silent only bends the sent spear direction; Camera also points your camera at the solved direction"
        )
        slider(gSpear, "spearFov", "Aim FOV", 5, 180, 1, true, "°", nil)
        slider(gSpear, "spearRange", "Max Range", 20, 400, 5, true, " st", nil)
        slider(gSpear, "spearLead", "Target Lead", 0, 2, 0.05, false, "x", nil)
        toggle(gSpear, "spearFovShow", "Show FOV Circle", nil, "Draws the aim FOV circle in the center of the screen")
        toggle(
            gSpear,
            "spearWallCheck",
            "Wall Check (non-piercing)",
            nil,
            "Skips targets blocked by walls unless the spear is charged to piercing"
        )
        S.lblSpear = gSpear:create_label(nil, { title = "Spear State", text = "idle" })
        gSpear:create_label(nil, {
            title = "How it works",
            text = "Hooks SpearState + Spearthrow. Charge time sets speed (165 st/s max); gravity is -98.1. Hold attack at least 2s for piercing. The aim only applies while you are Veil and charging.",
        })

        local gManual = killerTab:create_group("Manual Killer", "right")
        button(gManual, "Basic Attack", "Attack", function()
            local basic = remoteAt("Attacks", "BasicAttack")
            if not basic then
                return false, "BasicAttack missing"
            end
            local ok = pcall(function()
                basic:FireServer()
            end)
            return ok, ok and "basic attack fired" or "basic attack failed"
        end)
        button(gManual, "Lunge", "Lunge", function()
            local lunge = remoteAt("Attacks", "Lunge")
            if not lunge then
                return false, "Lunge missing"
            end
            local ok = pcall(function()
                lunge:FireServer()
            end)
            return ok, ok and "lunge fired" or "lunge failed (arg unverified)"
        end)
        gManual:create_label(nil, {
            title = "Lunge note",
            text = "BasicAttack is verified with no arguments. Lunge arguments are not fully reversed; the manual button fires it with no arguments and may be rejected by the server.",
        })
    end

    -- Visuals
    do
        local gLight = visualsTab:create_group("Lighting", "left")
        toggle(gLight, "fullbright", "Fullbright", function()
            applyLighting()
        end, "Bright ambient, no global shadows")
        toggle(gLight, "noFog", "No Fog", function()
            applyFog()
        end, "Removes fog and atmosphere haze")
        toggle(gLight, "noDarkness", "No Darkness", function()
            applyGuiHide()
        end, "Disables PlayerGui.Darkness")
        toggle(gLight, "noVignette", "No Vignette", function()
            applyGuiHide()
        end, "Disables effects.vignette and Survivor vignette frames")

        local gComfort = visualsTab:create_group("Camera & Comfort", "right")
        toggle(gComfort, "fovOn", "Custom FOV", function()
            applyFov()
        end, "Overrides camera FieldOfView")
        slider(gComfort, "fovVal", "FOV", 60, 120, 1, true, "", function(v)
            if S.cfg.fovOn then
                pcall(function()
                    local cam = workspace.CurrentCamera
                    if cam then
                        cam.FieldOfView = v
                    end
                end)
            end
        end)
        toggle(gComfort, "camUnlock", "Camera Unlocker", function()
            applyZoom()
        end, "Raises max zoom distance")
        toggle(gComfort, "noHeartbeat", "Disable Heartbeat Visuals", function()
            applyComfortOptions()
        end, "Remotes.Options.changeoption heartbeat=false")
        toggle(gComfort, "noEpilepsy", "Disable Epilepsy Visuals", function()
            applyComfortOptions()
        end, "Remotes.Options.changeoption epilepsymode=false")
    end

    -- Utility
    do
        local gMove = utilityTab:create_group("Movement", "left")
        toggle(gMove, "speedOn", "Speed Boost", function(v)
            if not v then
                applySpeed()
            end
        end, "Overrides Humanoid.WalkSpeed")
        slider(gMove, "speedVal", "WalkSpeed", 8, 80, 1, true, "", function(v)
            if S.cfg.speedOn then
                local hum = myHumanoid()
                if hum then
                    pcall(function()
                        hum.WalkSpeed = v
                    end)
                end
            end
        end)
        toggle(gMove, "noCollide", "No Collision", function()
            stepNoCollide()
        end, "Local collision group for your character")
        toggle(gMove, "autoVault", "Auto Vault Helper", nil, "Fires Window.Vaultbindable when near a vault point")
        slider(gMove, "vaultRange", "Vault Range", 3, 20, 1, true, " st", nil)

        local gAuto = utilityTab:create_group("Automation", "left")
        toggle(gAuto, "autoMedal", "Auto Claim Medal Quests", nil, "Calls MedalQuestClaim on an interval")
        slider(gAuto, "medalInterval", "Claim Interval", 3, 120, 1, true, " s", nil)
        toggle(gAuto, "antiAfk", "Anti-AFK", nil, "VirtualUser click on Roblox idle")
        button(gAuto, "Claim Medal Now", "Claim", function()
            return claimMedal(true)
        end)
        button(gAuto, "Vault Nearest", "Vault", function()
            return tryVault(true)
        end)

        local gTp = utilityTab:create_group("Quick Teleports", "right")
        button(gTp, "Nearest Generator", "TP", function()
            return tpGenerator()
        end)
        button(gTp, "Exit Gate", "TP", function()
            return tpExit()
        end)
        button(gTp, "Save Safe Spot", "Save", function()
            return saveSafeSpot()
        end)
        button(gTp, "Go Safe Spot", "TP", function()
            return tpSafeSpot()
        end)
        gTp:create_label(nil, {
            title = "Warning",
            text = "Teleports move your HumanoidRootPart from the client. The game has server anchor/movement checks; use at your own risk.",
        })

        local gCfg = utilityTab:create_group("Config", "right")
        button(gCfg, "Save Config", "Save", function()
            return saveConfig()
        end)
        button(gCfg, "Load Config", "Load", function()
            local ok, msg = loadConfig()
            if ok then
                syncUiFromCfg()
                applyLighting()
                applyFog()
                applyGuiHide()
                applyComfortOptions()
                applyFov()
                applyZoom()
                applySpeed()
                stepNoCollide()
            end
            return ok, msg
        end)
        button(gCfg, "Reset Defaults", "Reset", function()
            local fresh = copyDefaults()
            for k in pairs(S.cfg) do
                if fresh[k] == nil then
                    S.cfg[k] = nil
                end
            end
            for k, v in pairs(fresh) do
                S.cfg[k] = v
            end
            if type(delfile) == "function" then
                pcall(delfile, cfgFile)
            end
            syncUiFromCfg()
            applyLighting()
            applyFog()
            applyGuiHide()
            applyComfortOptions()
            applyFov()
            applyZoom()
            applySpeed()
            stepNoCollide()
            markDirty()
            return true, "defaults restored"
        end)
        gCfg:create_label(
            nil,
            { title = "Place", text = string.format("PlaceId %d · UniverseId %d", game.PlaceId, game.GameId) }
        )
    end

    -- Emotes
    do
        local gEmote = emoteTab:create_group("Emote Unlocker", "left")
        local options = emoteList()
        if table.find(options, S.cfg.emotePick) == nil then
            S.cfg.emotePick = options[1]
        end
        dropdown(
            gEmote,
            "emotePick",
            "Emote",
            options,
            nil,
            "Semua emote dari ReplicatedStorage.Emotes (termasuk yang belum dimiliki)"
        )
        toggle(gEmote, "emoteLoop", "Loop Emote", nil, "Ulangi animasi sampai dihentikan atau aksi lain dimulai")
        button(gEmote, "Play Emote", "Play", function()
            return playEmoteLocal(S.cfg.emotePick)
        end)
        button(gEmote, "Stop Emote", "Stop", function()
            stopEmoteLocal(true)
            return true, "emote stopped"
        end)
        local gNote = emoteTab:create_group("Info", "right")
        gNote:create_label(nil, {
            title = "How it works",
            text = "Animasi diputar langsung di Animator karaktermu memakai attribute animationid, jadi animasi ikut terlihat pemain lain. Suara emote (attribute Song) dan props emote ikut diputar/ditempel secara lokal. Pemilik server tetap memvalidasi EmoteHandler, jadi tombol Play tidak mengirim emote ke server.",
        })
        gNote:create_label(nil, {
            title = "Note",
            text = "Jika karakter bergerak, hooked, carried, knocked, atau masuk aksi lain, emote lokal otomatis berhenti.",
        })
    end

    ui:create_settings({
        version = S.version,
        description = "Violence District hub: tagged ESP, radar, generator tracker, survivor skill-check and rescue helpers, killer attack assist, visual comfort and utility.",
        notes = "Native input helpers are used first for skill checks, self-unhook and wiggle. Remote signatures were reversed from the client; server validation is not guaranteed. DWYOR — automation and client teleports carry account risk.",
    })

    pcall(function()
        applyLighting()
        applyFog()
        applyGuiHide()
        applyComfortOptions()
        applyFov()
        applyZoom()
        applySpeed()
        stepNoCollide()
    end)
    pcall(syncUiFromCfg)
end

-- ── Lifecycle ─────────────────────────────────────────────────────────────────

local function step()
    if not alive() then
        return
    end
    local now = os.clock()
    pcall(scanCache, now)
    pcall(stepEsp)
    pcall(stepRadar)
    pcall(stepTracker)
    pcall(stepSkill, now)
    pcall(stepHolds)
    pcall(stepAutoParry, now)
    pcall(stepAutoHeal, now)
    pcall(stepAutoUnhook, now)
    pcall(stepAutoExit, now)
    pcall(stepAttackAssist, now)
    pcall(stepSpearAim, now)
    pcall(stepAutoVault, now)
    pcall(stepEmoteGuard)
    pcall(stepNoCollide)
    pcall(applySpeed)
    pcall(applyFov)
    if now - S.lastSlow >= 0.4 then
        S.lastSlow = now
        pcall(applyLighting)
        pcall(applyFog)
        pcall(applyGuiHide)
        pcall(applyComfortOptions)
        pcall(applyZoom)
        pcall(updateLabels)
    end
    if S.cfg.autoMedal and now - S.lastMedal >= (S.cfg.medalInterval or 5) then
        claimMedal(false)
    end
end

S.unload = function()
    if S.dead then
        return
    end
    S.dead = true
    pcall(stopSpearAim)
    pcall(releaseHold)
    pcall(stopHeal)
    pcall(stopExit)
    pcall(stopEmoteLocal, false)
    pcall(clearEspDrawings)
    pcall(clearRadar)
    pcall(clearTracker)
    S.cfg.fullbright = false
    S.cfg.noFog = false
    S.cfg.noDarkness = false
    S.cfg.noVignette = false
    S.cfg.fovOn = false
    S.cfg.camUnlock = false
    S.cfg.noHeartbeat = false
    S.cfg.noEpilepsy = false
    S.cfg.speedOn = false
    S.cfg.noCollide = false
    pcall(applyLighting)
    pcall(applyFog)
    pcall(applyGuiHide)
    pcall(applyComfortOptions)
    pcall(applyFov)
    pcall(applyZoom)
    pcall(applySpeed)
    pcall(stepNoCollide)
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    if ui and type(ui.unload) == "function" and not ui._unloaded then
        pcall(function()
            ui:unload()
        end)
    end
    if G.NSMW_VD == S then
        G.NSMW_VD = nil
    end
end

conn(LP.Idled:Connect(function()
    if not alive() or not S.cfg.antiAfk then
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

setupSkillEvents()
conn(RunService.Heartbeat:Connect(function()
    step()
end))

local api = {
    version = S.version,
    cfg = S.cfg,
    state = S,
    unload = S.unload,
    saveConfig = saveConfig,
    loadConfig = loadConfig,
    tryParry = tryParry,
    tryUnhook = tryUnhook,
    tryVault = tryVault,
    claimMedal = claimMedal,
    tpGenerator = tpGenerator,
    tpExit = tpExit,
    tpSafeSpot = tpSafeSpot,
    saveSafeSpot = saveSafeSpot,
    playEmote = playEmoteLocal,
    stopEmote = stopEmoteLocal,
    emoteList = emoteList,
    solveSpearDirection = solveSpearDirection,
    stopSpearAim = stopSpearAim,
}
S.api = api
print("[nsmw/violencedistrict] hub ready " .. S.version .. " (generation " .. tostring(S.gen) .. ")")
return { version = S.version, unload = S.unload }
