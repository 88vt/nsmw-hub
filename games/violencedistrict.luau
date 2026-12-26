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
    espStyle = "3D Aura",
    espKiller = true,
    espKillerAura = true,
    espAuraOpacity = 0.35,
    espSurvivor = true,
    espGenerator = true,
    espPallet = false,
    espVault = false,
    espExit = true,
    espHook = false,
    espTraps = false,
    espItems = false,
    espGifts = true,
    espTracer = false,
    espMaxDist = 500,
    radarOn = false,
    radarRange = 150,
    radarZoom = 100,
    radarOpacity = 95,
    radarLock = false,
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
    autoExit = false,
    exitRange = 14,
    -- Killer
    killerSurvEsp = false,
    genTracker = false,
    hudMode = "Detailed",
    hudShowDist = true,
    hudZoom = 100,
    hudOpacity = 95,
    hudAccent = "Theme",
    hudLock = false,
    attackAssist = false,
    attackRange = 9,
    attackCooldown = 0.75,
    -- Veil spear aim
    spearAim = false,
    spearMode = "Silent",
    spearPart = "Head",
    spearFov = 55,
    spearRange = 250,
    spearLead = 1.0,
    spearSmooth = 14,
    spearWallCheck = false,
    spearFovShow = true,
    spearSnapline = true,
    -- Hidden mark aim
    hiddenAim = false,
    hiddenMode = "Windup",
    hiddenFov = 65,
    hiddenRange = 45,
    hiddenLead = 1.0,
    hiddenSmooth = 18,
    hiddenWallCheck = true,
    hiddenFovShow = true,
    hiddenSnapline = true,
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

local parryModeList = { "Auto", "Dagger", "Riot Shield", "Twist of Fate", "Holy Water", "Shadow Clone" }
local parryModeItem = {
    Dagger = "Parrying Dagger",
    ["Riot Shield"] = "Riot Shield",
    ["Twist of Fate"] = "Twist of Fate",
    ["Holy Water"] = "Holy Water",
    ["Shadow Clone"] = "Shadow Clone",
}
local parryItemNames = { "Parrying Dagger", "Riot Shield", "Twist of Fate", "Holy Water", "Shadow Clone" }

local function isValidParryMode(m)
    return m == "Auto" or parryModeItem[m] ~= nil
end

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
    boxAdornments = {},
    hlFolder = nil,
    radarHud = nil,
    radarLayoutKey = nil,
    radarDots = {},
    genHud = nil,
    hudLayoutKey = nil,
    renderBind = "NSMW_VD_Render_" .. tostring(((G.NSMW_VD and G.NSMW_VD.gen) or 0) + 1),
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
    collideGroup = "PlayerNo",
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
    lastSlow = 0,
    skillCount = 0,
    skillLastGoal = nil,
    skillLastFiredAt = 0,
    scourge = nil,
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
    spearLine = nil,
    spearDot = nil,
    spearTarget = nil,
    spearVel = setmetatable({}, { __mode = "k" }),
    aimVelUpdatedAt = 0,
    spearLastStep = 0,
    spearStateRemote = nil,
    spearThrowRemote = nil,
    lblHidden = nil,
    hiddenStatus = "idle",
    hiddenPhase = "idle",
    hiddenPhaseUntil = 0,
    hiddenLast = nil,
    hiddenCircle = nil,
    hiddenLine = nil,
    hiddenDot = nil,
    hiddenTarget = nil,
    hiddenAim = nil,
    hiddenLastStep = 0,
    hiddenLastRender = 0,
    hiddenBindConn = nil,
    hiddenHitConn = nil,
    hiddenRemotesBound = nil,
    hiddenPrepRemote = nil,
    hiddenStartAcRemote = nil,
    hiddenM2Remote = nil,
    hiddenHitRemote = nil,
    namecallHookInstalled = false,
    namecallOldHook = nil,
    namecallHookRetry = 0,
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
    if
        S.cfg.espStyle ~= "3D Aura"
        and S.cfg.espStyle ~= "2D Box"
        and S.cfg.espStyle ~= "Both"
        and S.cfg.espStyle ~= "Label Only"
    then
        S.cfg.espStyle = "3D Aura"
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
    if loaded.radarZoom then
        S.cfg.radarZoom = math.clamp(S.cfg.radarZoom, 65, 150)
    end
    if loaded.radarOpacity then
        S.cfg.radarOpacity = math.clamp(S.cfg.radarOpacity, 20, 100)
    end
    if loaded.parryRange then
        S.cfg.parryRange = math.clamp(S.cfg.parryRange, 4, 40)
    end
    if loaded.healThreshold then
        S.cfg.healThreshold = math.clamp(S.cfg.healThreshold, 10, 50)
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
    if loaded.spearSmooth then
        S.cfg.spearSmooth = math.clamp(S.cfg.spearSmooth, 2, 30)
    end
    if S.cfg.spearMode ~= "Silent" and S.cfg.spearMode ~= "Camera" then
        S.cfg.spearMode = "Silent"
    end
    if S.cfg.spearPart ~= "Head" and S.cfg.spearPart ~= "Body" then
        S.cfg.spearPart = "Head"
    end
    if loaded.hiddenFov then
        S.cfg.hiddenFov = math.clamp(S.cfg.hiddenFov, 5, 180)
    end
    if loaded.hiddenRange then
        S.cfg.hiddenRange = math.clamp(S.cfg.hiddenRange, 15, 80)
    end
    if loaded.hiddenLead then
        S.cfg.hiddenLead = math.clamp(S.cfg.hiddenLead, 0, 2)
    end
    if loaded.hiddenSmooth then
        S.cfg.hiddenSmooth = math.clamp(S.cfg.hiddenSmooth, 2, 30)
    end
    if S.cfg.hiddenMode ~= "Windup" and S.cfg.hiddenMode ~= "Snap" then
        S.cfg.hiddenMode = "Windup"
    end
    if loaded.vaultRange then
        S.cfg.vaultRange = math.clamp(S.cfg.vaultRange, 3, 20)
    end
    if loaded.medalInterval then
        S.cfg.medalInterval = math.clamp(S.cfg.medalInterval, 3, 120)
    end
    if loaded.hudZoom then
        S.cfg.hudZoom = math.clamp(S.cfg.hudZoom, 65, 150)
    end
    if loaded.hudOpacity then
        S.cfg.hudOpacity = math.clamp(S.cfg.hudOpacity, 20, 100)
    end
    if S.cfg.hudMode ~= "Minimal" and S.cfg.hudMode ~= "Compact" and S.cfg.hudMode ~= "Detailed" then
        S.cfg.hudMode = "Detailed"
    end
    if type(S.cfg.hudAccent) ~= "string" or S.cfg.hudAccent == "" then
        S.cfg.hudAccent = "Theme"
    end
    if not isValidParryMode(S.cfg.parryMode) then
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
    if r then
        return r.Position
    end
    local cam = workspace.CurrentCamera
    return cam and cam.CFrame.Position or Vector3.new()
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

local function findEquippedItem()
    local ch = LP.Character
    if not ch then
        local wch = workspace:FindFirstChild(LP.Name)
        if wch and wch:IsA("Model") then
            ch = wch
        end
    end
    if ch then
        for _, name in ipairs(parryItemNames) do
            local inst = ch:FindFirstChild(name)
            if inst then
                return name, inst
            end
        end
    end
    local attr = LP:GetAttribute("EquippedItem")
    if type(attr) == "string" and attr ~= "" then
        return attr, ch and ch:FindFirstChild(attr) or nil
    end
    return nil, nil
end

local function equippedItemName()
    local name = findEquippedItem()
    return name
end

local function isActionBusy(ch, allowKnocked)
    if not ch then
        return true
    end
    if
        ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or (not allowKnocked and ch:GetAttribute("Knocked") == true)
        or ch:GetAttribute("Trapped") == true
        or ch:GetAttribute("Rooted") == true
        or ch:GetAttribute("Immobile") == true
        or ch:GetAttribute("Chained") == true
        or ch:GetAttribute("Locked") == true
    then
        return true
    end
    if (ch:GetAttribute("ActionState") or "") ~= "" then
        return true
    end
    local root = ch:FindFirstChild("HumanoidRootPart")
    if root and CollectionService:HasTag(root, "doing action") then
        return true
    end
    local ci = ch:FindFirstChild("CheckInterractable")
    if ci then
        for _, attr in ipairs({
            "isVaulting",
            "isSliding",
            "isDroppingPallet",
            "isRepairing",
            "isHealing",
            "isUnhooking",
            "isExiting",
        }) do
            if ci:GetAttribute(attr) == true then
                return true
            end
        end
    end
    return false
end

local function setCheckAttr(attr, val)
    local ch = LP.Character
    local ci = ch and ch:FindFirstChild("CheckInterractable")
    if ci then
        pcall(function()
            ci:SetAttribute(attr, val)
        end)
    end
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

local function isLocalHidden()
    local ch = LP.Character
    if not ch or not isLocalKiller() then
        return false
    end
    local ok, isH = pcall(function()
        return ch:GetAttribute("MorphedKiller") == "Hidden" or ch:GetAttribute("Hidden") == true
    end)
    return ok and isH == true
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

-- ── Entity cache ──────────────────────────────────────────────────────────────

local function espAdorneeOf(inst)
    if not inst or not inst.Parent then
        return nil
    end
    if inst:IsA("Model") then
        return inst
    end
    if inst:IsA("BasePart") then
        if inst.Transparency < 0.95 then
            return inst
        end
        local p = inst.Parent
        if p and p:IsA("Model") then
            for _, d in ipairs(p:GetDescendants()) do
                if d:IsA("BasePart") and d.Transparency < 0.95 then
                    return p
                end
            end
        end
    end
    return nil
end

local function isWorldEntity(inst, ch)
    if not inst or not inst:IsDescendantOf(workspace) or inst == ch then
        return false
    end
    for _, ignoreName in ipairs({ "FakeCharacters", "KillerPreviewModels", "Clones", "Lobby" }) do
        local f = workspace:FindFirstChild(ignoreName)
        if f and inst:IsDescendantOf(f) then
            return false
        end
    end
    return true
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
    local function addKiller(m)
        if
            (m:IsA("Model") or m:IsA("BasePart"))
            and isWorldEntity(m, ch)
            and not CollectionService:HasTag(m, "ShadowClone")
            and not seenK[m]
        then
            local p = Players:GetPlayerFromCharacter(m)
            if p and ((p.Team and p.Team.Name == "Spectator") or p:GetAttribute("IsDead") == true) then
                return
            end
            local hum = humanoidOf(m)
            local root = partOf(m)
            if root and (not hum or hum.Health > 0) then
                seenK[m] = true
                killers[#killers + 1] = { model = m, root = root, hum = hum }
            end
        end
    end
    for _, m in ipairs(CollectionService:GetTagged("Killer")) do
        addKiller(m)
    end

    local survivors, seenS = {}, {}
    local function addSurvivor(m)
        if
            (m:IsA("Model") or m:IsA("BasePart"))
            and isWorldEntity(m, ch)
            and not CollectionService:HasTag(m, "ShadowClone")
            and not seenS[m]
            and not seenK[m]
        then
            local p = Players:GetPlayerFromCharacter(m)
            if p and ((p.Team and p.Team.Name == "Spectator") or p:GetAttribute("IsDead") == true) then
                return
            end
            local hum = humanoidOf(m)
            local root = partOf(m)
            if root and (not hum or hum.Health > 0) then
                seenS[m] = true
                survivors[#survivors + 1] = { model = m, root = root, hum = hum }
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
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character and p:GetAttribute("IsDead") ~= true then
            local tname = p.Team and p.Team.Name
            if tname == "Killer" then
                addKiller(p.Character)
            elseif tname == "Survivors" then
                addSurvivor(p.Character)
            end
        end
    end
    cache.killers = killers
    cache.survivors = survivors

    local clones, seenC = {}, {}
    for _, m in ipairs(CollectionService:GetTagged("ShadowClone")) do
        if m:IsA("Model") and m:IsDescendantOf(workspace) and m ~= ch and not seenC[m] then
            local root = partOf(m)
            if root then
                seenC[m] = true
                clones[#clones + 1] = { model = m, root = root }
            end
        end
    end
    cache.clones = clones

    local generators, seenG = {}, {}
    local function addGen(m)
        if (m:IsA("Model") or m:IsA("BasePart")) and isWorldEntity(m, ch) and not seenG[m] then
            local root = m:IsA("BasePart") and m or (m:FindFirstChild("GeneratorBody") or m:FindFirstChild("RootPart") or partOf(m))
            if root then
                seenG[m] = true
                generators[#generators + 1] = { model = m, root = root, adornee = espAdorneeOf(m) }
            end
        end
    end
    for _, m in ipairs(CollectionService:GetTagged("Generator")) do
        addGen(m)
    end
    local mapFolder = workspace:FindFirstChild("Map")
    local genFolder = mapFolder and mapFolder:FindFirstChild("Generators")
    if genFolder then
        for _, m in ipairs(genFolder:GetChildren()) do
            addGen(m)
        end
    elseif mapFolder then
        for _, d in ipairs(mapFolder:GetDescendants()) do
            if d:IsA("Model") and d.Name == "Generator" and (d:GetAttribute("RepairProgress") ~= nil or d:FindFirstChild("GeneratorBody")) then
                addGen(d)
            end
        end
    end
    cache.generators = generators

    local pallets, seenP = {}, {}
    local function addPallet(m)
        if (m:IsA("Model") or m:IsA("BasePart")) and isWorldEntity(m, ch) and not seenP[m] then
            local intact = m:FindFirstChild("Intact")
            local pMesh = (intact and intact:FindFirstChild("Pallet", true)) or m:FindFirstChild("Pallet", true)
            local brokenM = m:FindFirstChild("Broken")
            local bMesh = brokenM and brokenM:FindFirstChild("Pallet_Broken", true)
            local broken = (bMesh and bMesh:IsA("BasePart") and bMesh.Transparency < 0.75)
                or (pMesh and pMesh:IsA("BasePart") and pMesh.Transparency > 0.75)
                or CollectionService:HasTag(m, "Blocked")
            local dropped = not broken and m:FindFirstChild("PalletPointSlide", true) ~= nil
            if not broken and not dropped then
                for _, d in ipairs(m:GetDescendants()) do
                    if CollectionService:HasTag(d, "PalletPointSlide") then
                        dropped = true
                        break
                    end
                end
            end
            local root = m:IsA("BasePart") and m
                or (bMesh and bMesh.Transparency < 0.75 and bMesh)
                or pMesh
                or m:FindFirstChild("hitbox")
                or m:FindFirstChild("RootPart")
                or partOf(m)
            if root then
                seenP[m] = true
                pallets[#pallets + 1] = {
                    model = m,
                    root = root,
                    broken = broken,
                    dropped = dropped,
                    adornee = not broken and espAdorneeOf(m) or nil,
                }
            end
        end
    end
    for _, m in ipairs(CollectionService:GetTagged("pallet")) do
        addPallet(m)
    end
    local palFolder = mapFolder and mapFolder:FindFirstChild("Pallets")
    if palFolder then
        for _, m in ipairs(palFolder:GetChildren()) do
            addPallet(m)
        end
    end
    cache.pallets = pallets

    local rawVaults, vaults, winSeen = {}, {}, {}
    for _, p in ipairs(CollectionService:GetTagged("window")) do
        if p:IsA("BasePart") and isWorldEntity(p, ch) then
            local owner = p.Parent or p
            winSeen[owner] = true
            vaults[#vaults + 1] = { part = p, label = "WINDOW" }
        end
    end
    for _, p in ipairs(CollectionService:GetTagged("VaultPoint")) do
        if p:IsA("BasePart") and isWorldEntity(p, ch) then
            rawVaults[#rawVaults + 1] = { part = p, label = "VAULT" }
            local owner = p.Parent or p
            if not winSeen[owner] then
                winSeen[owner] = true
                vaults[#vaults + 1] = { part = p, label = "VAULT" }
            end
        end
    end
    cache.rawVaults = rawVaults
    cache.vaults = vaults

    local exits, seenE = {}, {}
    local function addExit(p)
        if p:IsA("BasePart") and p:IsDescendantOf(workspace) and not seenE[p] then
            seenE[p] = true
            local adornee = (p.Parent and p.Parent:IsA("Model") and p.Parent) or espAdorneeOf(p)
            exits[#exits + 1] = { part = p, label = "EXIT", adornee = adornee }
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
        if p:IsA("BasePart") and p:IsDescendantOf(workspace) then
            local scourge = false
            if p.Parent then
                for k, v in pairs(p.Parent:GetAttributes()) do
                    if v == true and string.sub(k, 1, 11) == "ScourgeHook" then
                        scourge = true
                        break
                    end
                end
            end
            hooks[#hooks + 1] = { part = p, scourge = scourge, adornee = espAdorneeOf(p) }
        end
    end
    cache.hooks = hooks

    local traps, seenT = {}, {}
    for _, m in ipairs(CollectionService:GetTagged("BearTrap")) do
        if (m:IsA("Model") or m:IsA("BasePart")) and m:IsDescendantOf(workspace) and not seenT[m] then
            local root = m:IsA("BasePart") and m or (m:FindFirstChild("hitbox") or partOf(m))
            if root then
                seenT[m] = true
                traps[#traps + 1] = { model = m, root = root, adornee = espAdorneeOf(m) }
            end
        end
    end
    cache.traps = traps

    local items, seenI = {}, {}
    for _, inst in ipairs(CollectionService:GetTagged("Item")) do
        if inst:IsDescendantOf(workspace) and not seenI[inst] and not isEquippedItem(inst) then
            local root = partOf(inst)
            if root then
                seenI[inst] = true
                items[#items + 1] = { inst = inst, root = root, label = "ITEM · " .. tostring(inst.Name), adornee = espAdorneeOf(inst) }
            end
        end
    end
    for _, inst in ipairs(CollectionService:GetTagged("pumpkin")) do
        if inst:IsDescendantOf(workspace) and not seenI[inst] then
            local root = partOf(inst)
            if root then
                seenI[inst] = true
                items[#items + 1] = { inst = inst, root = root, label = "PUMPKIN", adornee = espAdorneeOf(inst) }
            end
        end
    end
    cache.items = items

    local gifts, seenGf = {}, {}
    for _, inst in ipairs(CollectionService:GetTagged("gift")) do
        if isWorldEntity(inst, ch) and not seenGf[inst] then
            local root = partOf(inst)
            local adornee = espAdorneeOf(inst)
            if root and adornee then
                seenGf[inst] = true
                gifts[#gifts + 1] = { inst = inst, root = root, label = "GIFT", kind = "gift", adornee = adornee }
            end
        end
    end
    for _, inst in ipairs(CollectionService:GetTagged("christmastree")) do
        if isWorldEntity(inst, ch) and not seenGf[inst] then
            local root = partOf(inst)
            local adornee = espAdorneeOf(inst)
            if root and adornee then
                seenGf[inst] = true
                gifts[#gifts + 1] = { inst = inst, root = root, label = "XMAS TREE", kind = "xmasTree", adornee = adornee }
            end
        end
    end
    cache.gifts = gifts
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
                if n == "vignette" or n == "defaultvignette" or n == "blood" then
                    active[d] = true
                end
            end
        end
        local kb = pg:FindFirstChild("Killerblood")
        if kb then
            active[kb] = true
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
    local function sync(key, wantOn, attrName, activeVal, fallback)
        if S.optOrig[key] == nil then
            local v = LP:GetAttribute(attrName)
            if type(v) ~= "boolean" then
                v = fallback
            end
            S.optOrig[key] = v
        end
        if wantOn then
            if not S.optApplied[key] then
                S.optApplied[key] = true
                pcall(function()
                    changeoption:FireServer(attrName, activeVal)
                end)
            end
        elseif S.optApplied[key] then
            S.optApplied[key] = false
            pcall(function()
                changeoption:FireServer(attrName, S.optOrig[key] == true)
            end)
        end
    end
    sync("heartbeat", S.cfg.noHeartbeat, "heartbeat", false, true)
    sync("epilepsy", S.cfg.noEpilepsy, "epilepsymode", true, false)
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
    local ch = LP.Character
    local root = myRoot()
    local blocked = not (ch and root and hum)
        or (root and root.Anchored == true)
        or isActionBusy(ch)
    if S.cfg.speedOn and hum and not blocked and hum.Health > 0 then
        if S.walkOrig == nil then
            S.walkOrig = hum.WalkSpeed
            S.walkHum = hum
        end
        if math.abs(hum.WalkSpeed - S.cfg.speedVal) > 0.2 then
            pcall(function()
                hum.WalkSpeed = S.cfg.speedVal
            end)
        end
    elseif S.walkOrig ~= nil and not S.cfg.speedOn then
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
        return true
    end
    local ok, groups = pcall(function()
        return PhysicsService:GetRegisteredCollisionGroups()
    end)
    if ok and type(groups) == "table" then
        for _, g in ipairs(groups) do
            if g.name == "PlayerNo" then
                S.collideGroup = "PlayerNo"
                S.collideRegistered = true
                return true
            end
        end
    end
    return false
end

local function stepNoCollide()
    local ch = LP.Character
    if S.cfg.noCollide and ch and ensureCollisionGroup() then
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
    trap = Color3.fromRGB(255, 92, 138),
    item = Color3.fromRGB(242, 226, 150),
    gift = Color3.fromRGB(255, 92, 128),
    xmasTree = Color3.fromRGB(92, 235, 145),
    clone = Color3.fromRGB(165, 160, 185),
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
            e.text.Center = true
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
    for key, b in pairs(S.boxAdornments) do
        pcall(function()
            b:Destroy()
        end)
        S.boxAdornments[key] = nil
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

local function syncBoxAdornment(part, color)
    if not part or not part.Parent or not part:IsA("BasePart") then
        return
    end
    local b = S.boxAdornments[part]
    if not b or not b.Parent then
        local folder = ensureHlFolder()
        if not folder then
            return
        end
        local ok, obj = pcall(function()
            local box = Instance.new("BoxHandleAdornment")
            box.Name = "NSMW_VD_Box3D"
            box.AlwaysOnTop = true
            box.ZIndex = 4
            box.Parent = folder
            return box
        end)
        if not ok then
            return
        end
        b = obj
        S.boxAdornments[part] = b
    end
    pcall(function()
        b.Adornee = part
        b.Size = part.Size
        b.Color3 = color
        b.Transparency = math.clamp(1 - (S.cfg.espAuraOpacity or 0.35) * 0.85, 0.35, 0.88)
        b.Visible = true
    end)
end

local function clearEspDrawings()
    for key in pairs(S.espEntries) do
        removeEspEntry(key)
    end
    S.espEntries = {}
    clearHighlights()
end

local limbNames = {
    "Head",
    "Torso",
    "UpperTorso",
    "LowerTorso",
    "Left Arm",
    "Right Arm",
    "Left Leg",
    "Right Leg",
    "HumanoidRootPart",
}

local function charScreenBounds(model, root, cam)
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local anyInFront = false
    local function addPoint(worldPos)
        local sp, on = cam:WorldToViewportPoint(worldPos)
        if sp.Z > 0.1 then
            anyInFront = anyInFront or on or (sp.Z > 0)
            if sp.X < minX then
                minX = sp.X
            end
            if sp.X > maxX then
                maxX = sp.X
            end
            if sp.Y < minY then
                minY = sp.Y
            end
            if sp.Y > maxY then
                maxY = sp.Y
            end
        end
    end
    local usedLimb = false
    if model and model:IsA("Model") then
        for _, lname in ipairs(limbNames) do
            local p = model:FindFirstChild(lname)
            if p and p:IsA("BasePart") then
                usedLimb = true
                local hy = lname == "Head" and p.Size.Y * 0.65 or p.Size.Y * 0.5
                local hx = p.Size.X * 0.5
                addPoint(p.Position + Vector3.new(0, hy, 0))
                addPoint(p.Position - Vector3.new(0, hy, 0))
                addPoint(p.Position + cam.CFrame.RightVector * hx)
                addPoint(p.Position - cam.CFrame.RightVector * hx)
            end
        end
    end
    if not usedLimb and root then
        addPoint(root.Position + Vector3.new(0, 2.7, 0))
        addPoint(root.Position - Vector3.new(0, 3.0, 0))
    end
    if not anyInFront or minX == math.huge then
        return nil
    end
    local pad = 4
    minX -= pad
    maxX += pad
    minY -= pad
    maxY += pad
    local w, h = math.max(maxX - minX, 14), math.max(maxY - minY, 20)
    local cx = (minX + maxX) * 0.5
    return cx - w * 0.5, minY, w, h, cx
end

local function drawEntry(key, pos, kind, label, color, adornee, auraPrio, model, tag, boxPart)
    if not key then
        return
    end
    S.espUsed[key] = true
    local e = S.espEntries[key]
    if not e then
        e = createEspEntry(key)
        S.espEntries[key] = e
    end
    e.tag = tag or kind
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    local vp = cam.ViewportSize
    local my = myPos()
    local dist = (pos - my).Magnitude
    local camDist = (pos - cam.CFrame.Position).Magnitude
    local maxDist = S.cfg.espMaxDist or 500
    local style = S.cfg.espStyle or "3D Aura"
    local want2D = style == "2D Box" or style == "Both"
    local want3D = style == "3D Aura" or style == "Both"
    if dist <= maxDist then
        if adornee and adornee.Parent and auraPrio and (want3D or (tag == "killer" and S.cfg.espKillerAura)) then
            S.hlQueue[#S.hlQueue + 1] = { adornee = adornee, color = color, prio = auraPrio, dist = dist }
        elseif want3D and boxPart and boxPart.Parent then
            S.boxUsed[boxPart] = true
            syncBoxAdornment(boxPart, color)
        end
    end
    local x, y, w, h, cx
    if kind == "char" and dist <= maxDist then
        x, y, w, h, cx = charScreenBounds(model, adornee or model, cam)
    else
        local sp, onScreen = cam:WorldToViewportPoint(pos)
        if onScreen and sp.Z > 0 and dist <= maxDist then
            local px = vp.Y / (2 * math.max(camDist, 1) * math.tan(math.rad(cam.FieldOfView) * 0.5))
            if kind == "gen" then
                h = math.clamp(px * 4.4, 14, 88)
                w = h * 0.85
            else
                h = math.clamp(px * 2.2, 8, 40)
                w = h
            end
            cx = sp.X
            x, y = sp.X - w * 0.5, sp.Y - h * 0.5
        end
    end
    if not x or cx < -120 or cx > vp.X + 120 or y < -120 or y > vp.Y + 120 then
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
    pcall(function()
        if e.box then
            if want2D then
                e.box.Position = Vector2.new(x, y)
                e.box.Size = Vector2.new(w, h)
                e.box.Color = color
                e.box.Transparency = 1
                e.box.Visible = true
            else
                e.box.Visible = false
            end
        end
        if e.text then
            e.text.Position = Vector2.new(cx, want2D and (y - 16) or (y - 10))
            e.text.Text = label
            e.text.Color = color
            e.text.Transparency = 1
            e.text.Visible = true
        end
        if e.line then
            if S.cfg.espTracer then
                e.line.From = Vector2.new(vp.X * 0.5, vp.Y - 8)
                e.line.To = Vector2.new(cx, y + h)
                e.line.Color = color
                e.line.Transparency = 0.6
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
    if CollectionService:HasTag(model, "EventDisguised") then
        return "DISGUISED"
    end
    if CollectionService:HasTag(model, "TrueInvis") or CollectionService:HasTag(model, "hidden") then
        return "INVIS"
    end
    return nil
end

local function stepEsp()
    local cfg = S.cfg
    local survivorEsp = cfg.espSurvivor or (isLocalKiller() and cfg.killerSurvEsp)
    local any = cfg.espKiller
        or survivorEsp
        or cfg.espGenerator
        or cfg.espPallet
        or cfg.espVault
        or cfg.espExit
        or cfg.espHook
        or cfg.espTraps
        or cfg.espItems
        or cfg.espGifts
        or cfg.espTracer
    if not any then
        clearEspDrawings()
        return
    end
    local originPos = myPos()
    S.espUsed = {}
    S.hlUsed = {}
    S.boxUsed = {}
    S.hlQueue = {}
    local cache = S.cache
    if cfg.espKiller then
        for _, k in ipairs(cache.killers or {}) do
            local model = k.model
            if k.root and k.root.Parent then
                local pname = model.Name
                local typeName = tostring(model:GetAttribute("MorphedKiller") or "Killer")
                local hum = k.hum
                local hp = hum and math.floor(hum.Health + 0.5) or 0
                local pos = k.root.Position
                local d = math.floor((pos - originPos).Magnitude + 0.5)
                local chase = model:GetAttribute("IsChasing") == true and " · CHASING" or ""
                local stealth = (CollectionService:HasTag(model, "KillerInvis") or CollectionService:HasTag(model, "TrueInvis") or CollectionService:HasTag(model, "hidden"))
                    and " · INVIS"
                    or (CollectionService:HasTag(model, "Undetectable") and " · UNDETECTABLE" or "")
                drawEntry(
                    model,
                    pos,
                    "char",
                    string.format("KILLER · %s · %s · %d HP · %dm%s%s", pname, typeName, hp, d, chase, stealth),
                    colors.killer,
                    model,
                    1,
                    model,
                    "killer"
                )
            end
        end
    end
    if survivorEsp then
        for _, s in ipairs(cache.survivors or {}) do
            if s.root and s.root.Parent then
                local model, hum = s.model, s.hum
                local hp = hum and math.floor(hum.Health + 0.5) or 0
                local maxHp = hum and math.floor(hum.MaxHealth + 0.5) or 100
                local pos = s.root.Position
                local d = math.floor((pos - originPos).Magnitude + 0.5)
                local status = survivorStatus(model, hum)
                local label =
                    string.format("%s · %d/%d HP%s · %dm", model.Name, hp, maxHp, status and (" · " .. status) or "", d)
                drawEntry(model, pos, "char", label, colors.survivor, model, 2, model, "survivor")
            end
        end
        for _, c in ipairs(cache.clones or {}) do
            if c.root and c.root.Parent then
                local pos = c.root.Position
                local d = math.floor((pos - originPos).Magnitude + 0.5)
                drawEntry(
                    c.model,
                    pos,
                    "small",
                    string.format("FAKE CLONE · %s · %dm", c.model.Name, d),
                    colors.clone,
                    c.model,
                    6,
                    nil,
                    "clone"
                )
            end
        end
    end
    if cfg.espGenerator then
        for i, g in ipairs(cache.generators or {}) do
            local model = g.model
            if g.root and g.root.Parent then
                local progress = genProgress(model)
                if not CollectionService:HasTag(model, "Generator") and progress < 100 then
                    progress = 100
                end
                local done = progress >= 100
                local repairing = tonumber(model:GetAttribute("PlayersRepairingCount")) or 0
                local regress = model:GetAttribute("Regressing") == true and " · REGRESS" or ""
                local extra = repairing > 0 and string.format(" · x%d", repairing) or ""
                local d = math.floor((g.root.Position - originPos).Magnitude + 0.5)
                local text = done
                    and string.format("GEN %d · DONE · %dm", i, d)
                    or string.format("GEN %d · %d%%%s%s · %dm", i, math.floor(progress + 0.5), extra, regress, d)
                drawEntry(
                    model,
                    g.root.Position,
                    "gen",
                    text,
                    done and colors.exit or colors.generator,
                    g.adornee,
                    3,
                    nil,
                    "generator"
                )
            end
        end
    end
    if cfg.espPallet then
        for _, g in ipairs(cache.pallets or {}) do
            local model = g.model
            if g.root and g.root.Parent then
                local tagText = g.broken and "PALLET · BROKEN" or (g.dropped and "PALLET · DROPPED" or "PALLET")
                local d = math.floor((g.root.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    model,
                    g.root.Position,
                    "small",
                    string.format("%s · %dm", tagText, d),
                    colors.pallet,
                    g.adornee,
                    5,
                    nil,
                    "pallet"
                )
            end
        end
    end
    if cfg.espVault then
        for _, v in ipairs(cache.vaults or {}) do
            if v.part and v.part.Parent then
                local d = math.floor((v.part.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    v.part,
                    v.part.Position,
                    "small",
                    string.format("%s · %dm", v.label, d),
                    colors.vault,
                    nil,
                    nil,
                    nil,
                    "vault",
                    v.part
                )
            end
        end
    end
    if cfg.espExit then
        for _, e in ipairs(cache.exits or {}) do
            if e.part and e.part.Parent then
                local d = math.floor((e.part.Position - originPos).Magnitude + 0.5)
                local ready = CollectionService:HasTag(e.part, "ExitPoint")
                drawEntry(
                    e.part,
                    e.part.Position,
                    "small",
                    string.format(ready and "EXIT · READY · %dm" or "EXIT · %dm", d),
                    colors.exit,
                    e.adornee,
                    3,
                    nil,
                    "exit"
                )
            end
        end
    end
    if cfg.espHook then
        for _, h in ipairs(cache.hooks or {}) do
            if h.part and h.part.Parent then
                local d = math.floor((h.part.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    h.part,
                    h.part.Position,
                    "small",
                    string.format(h.scourge and "HOOK · SCOURGE · %dm" or "HOOK · %dm", d),
                    colors.hook,
                    h.adornee,
                    5,
                    nil,
                    "hook"
                )
            end
        end
    end
    if cfg.espTraps then
        for _, t in ipairs(cache.traps or {}) do
            if t.root and t.root.Parent then
                local d = math.floor((t.root.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    t.model,
                    t.root.Position,
                    "small",
                    string.format("TRAP · %dm", d),
                    colors.trap,
                    t.adornee,
                    4,
                    nil,
                    "trap"
                )
            end
        end
    end
    if cfg.espItems then
        for _, it in ipairs(cache.items or {}) do
            if it.root and it.root.Parent then
                local d = math.floor((it.root.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    it.inst,
                    it.root.Position,
                    "small",
                    string.format("%s · %dm", it.label, d),
                    colors.item,
                    it.adornee,
                    4,
                    nil,
                    "item"
                )
            end
        end
    end
    if cfg.espGifts then
        for _, g in ipairs(cache.gifts or {}) do
            if g.root and g.root.Parent then
                local d = math.floor((g.root.Position - originPos).Magnitude + 0.5)
                drawEntry(
                    g.inst,
                    g.root.Position,
                    "small",
                    string.format("%s · %dm", g.label, d),
                    colors[g.kind] or colors.gift,
                    g.adornee,
                    4,
                    nil,
                    "gift"
                )
            end
        end
    end
    if #S.hlQueue > 1 then
        table.sort(S.hlQueue, function(a, b)
            if a.prio ~= b.prio then
                return a.prio < b.prio
            end
            return a.dist < b.dist
        end)
    end
    local maxHl = 30
    for i = 1, math.min(#S.hlQueue, maxHl) do
        local q = S.hlQueue[i]
        if q.adornee and q.adornee.Parent and not S.hlUsed[q.adornee] then
            S.hlUsed[q.adornee] = true
            syncHighlight(q.adornee, q.adornee, q.color)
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
    for key, b in pairs(S.boxAdornments) do
        if not S.boxUsed[key] then
            pcall(function()
                b:Destroy()
            end)
            S.boxAdornments[key] = nil
        end
    end
    if S.hlFolder and next(S.highlights) == nil and next(S.boxAdornments) == nil then
        pcall(function()
            S.hlFolder:Destroy()
        end)
        S.hlFolder = nil
    end
end

local function clearRadar()
    S.radarLayoutKey = nil
    if S.radarHud then
        S.radarHud:set_visible(false)
    end
end

local function makeRadarLine(parent, pos, size, rot, trans)
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.Position = pos
    f.Size = size
    f.Rotation = rot
    f.BackgroundColor3 = Color3.new(1, 1, 1)
    f.BackgroundTransparency = trans
    f.BorderSizePixel = 0
    f.ZIndex = 1
    f.Parent = parent
    return f
end

local function buildRadarHud(uiInst)
    if not uiInst then
        return nil
    end
    local right = Enum.TextXAlignment.Right
    local hud = uiInst:create_hud({
        name = "VDRadarHUD",
        dock = "right",
        width = 216,
        height = 40,
        detail_height = 226,
        position_key = "VDRadarHudV2",
    })
    local head, detail = hud.head, hud.detail
    uiInst:inline_icon(head, "crosshair", 16).Position = UDim2.new(0, 10, 0.5, 0)
    hud.title = hud:label(head, "Radar", 32, 10, 52, 14, nil, true)
    hud.threat = hud:label(head, "Clear", 86, 10, 94, 13, right, true)

    local scope = Instance.new("Frame")
    scope.Name = "Scope"
    scope.Position = UDim2.fromOffset(14, 8)
    scope.Size = UDim2.fromOffset(188, 188)
    scope.BackgroundColor3 = Color3.new(0, 0, 0)
    scope.BackgroundTransparency = 0.76
    scope.BorderSizePixel = 0
    scope.ClipsDescendants = true
    scope.Parent = detail
    local sc = Instance.new("UICorner")
    sc.CornerRadius = UDim.new(1, 0)
    sc.Parent = scope
    local ss = Instance.new("UIStroke")
    ss.Color = Color3.new(1, 1, 1)
    ss.Thickness = 1
    ss.Transparency = 0.86
    ss.Parent = scope

    local midRing = Instance.new("Frame")
    midRing.AnchorPoint = Vector2.new(0.5, 0.5)
    midRing.Position = UDim2.fromScale(0.5, 0.5)
    midRing.Size = UDim2.fromScale(0.5, 0.5)
    midRing.BackgroundTransparency = 1
    midRing.ZIndex = 1
    midRing.Parent = scope
    local mc = Instance.new("UICorner")
    mc.CornerRadius = UDim.new(1, 0)
    mc.Parent = midRing
    local ms = Instance.new("UIStroke")
    ms.Color = Color3.new(1, 1, 1)
    ms.Thickness = 1
    ms.Transparency = 0.91
    ms.Parent = midRing

    makeRadarLine(scope, UDim2.fromScale(0.5, 0.5), UDim2.new(1, 0, 0, 1), 0, 0.93)
    makeRadarLine(scope, UDim2.fromScale(0.5, 0.5), UDim2.new(0, 1, 1, 0), 0, 0.93)
    makeRadarLine(scope, UDim2.fromOffset(69, 57), UDim2.fromOffset(1, 90), -34, 0.86)
    makeRadarLine(scope, UDim2.fromOffset(119, 57), UDim2.fromOffset(1, 90), 34, 0.86)

    local center = Instance.new("Frame")
    center.AnchorPoint = Vector2.new(0.5, 0.5)
    center.Position = UDim2.fromScale(0.5, 0.5)
    center.Size = UDim2.fromOffset(7, 7)
    center.BackgroundColor3 = Color3.fromRGB(245, 245, 250)
    center.BorderSizePixel = 0
    center.ZIndex = 7
    center.Parent = scope
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(1, 0)
    cc.Parent = center
    local cs = Instance.new("UIStroke")
    cs.Color = Color3.new(0, 0, 0)
    cs.Thickness = 1
    cs.Transparency = 0.35
    cs.Parent = center

    local kHalo = Instance.new("Frame")
    kHalo.AnchorPoint = Vector2.new(0.5, 0.5)
    kHalo.Size = UDim2.fromOffset(16, 16)
    kHalo.BackgroundColor3 = colors.killer
    kHalo.BackgroundTransparency = 0.82
    kHalo.BorderSizePixel = 0
    kHalo.ZIndex = 4
    kHalo.Visible = false
    kHalo.Parent = scope
    local khc = Instance.new("UICorner")
    khc.CornerRadius = UDim.new(1, 0)
    khc.Parent = kHalo
    local khs = Instance.new("UIStroke")
    khs.Color = colors.killer
    khs.Thickness = 1
    khs.Transparency = 0.35
    khs.Parent = kHalo

    local north = hud:label(scope, "N", 0, 0, 14, 10, Enum.TextXAlignment.Center, true)
    north.AnchorPoint = Vector2.new(0.5, 0.5)
    north.Size = UDim2.fromOffset(14, 14)
    north.TextColor3 = Color3.fromRGB(210, 210, 222)
    north.ZIndex = 6

    hud.scope = scope
    hud.north = north
    hud.killerHalo = kHalo
    hud.footLeft = hud:label(detail, "Tracked 0", 14, 200, 104, 11)
    hud.rangeLbl = hud:label(detail, "150m", 122, 200, 80, 11, right)
    hud:set_visible(S.cfg.radarOn == true)
    return hud
end

local function applyRadarLayout()
    local hud = S.radarHud
    if not hud or not ui then
        return
    end
    local cfg = S.cfg
    local zoom = math.clamp(tonumber(cfg.radarZoom) or 100, 65, 150)
    local opacity = math.clamp(tonumber(cfg.radarOpacity) or 95, 20, 100)
    local lock = cfg.radarLock == true
    local key = string.format("%d|%d|%s", zoom, opacity, tostring(lock))
    if S.radarLayoutKey == key then
        return
    end
    S.radarLayoutKey = key
    hud:configure({
        width = 216,
        height = 40,
        detail_height = 226,
        zoom = zoom / 100,
        opacity = opacity / 100,
        locked = lock,
    })
end

local function radarDot(index)
    local entry = S.radarDots[index]
    if entry and entry.dot and entry.dot.Parent then
        return entry
    end
    local scope = S.radarHud and S.radarHud.scope
    if not scope then
        return nil
    end
    local d = Instance.new("Frame")
    d.AnchorPoint = Vector2.new(0.5, 0.5)
    d.Size = UDim2.fromOffset(6, 6)
    d.BorderSizePixel = 0
    d.BackgroundColor3 = Color3.new(1, 1, 1)
    d.Parent = scope
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = d
    local st = Instance.new("UIStroke")
    st.Color = Color3.new(0, 0, 0)
    st.Thickness = 1
    st.Transparency = 0.45
    st.Parent = d
    entry = { dot = d, corner = c }
    S.radarDots[index] = entry
    return entry
end

local function stepRadar()
    local hud = S.radarHud
    if not hud then
        return
    end
    local on = S.cfg.radarOn == true
    hud:set_visible(on)
    if not on then
        return
    end
    applyRadarLayout()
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
    hud.rangeLbl.Text = string.format("Range %dm", math.floor(maxR + 0.5))

    local nx, nz = Vector3.new(0, 0, -1):Dot(right), Vector3.new(0, 0, -1):Dot(fwd)
    hud.north.Position = UDim2.fromOffset(94 + nx * 82, 94 - nz * 82)

    local points, minKillerD, killerPx, killerPy = {}, math.huge, nil, nil
    local function add(pos, color, size, z, clampRim, square)
        local rel = pos - origin
        local dist = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
        local dx, dz = rel:Dot(right), rel:Dot(fwd)
        local frac = dist / maxR
        if frac > 1 then
            if not clampRim then
                return nil
            end
            local s = 0.94 / frac
            dx, dz = dx * s, dz * s
        end
        local px, py = 94 + (dx / maxR) * 86, 94 - (dz / maxR) * 86
        points[#points + 1] = {
            x = px,
            y = py,
            color = color,
            size = size,
            z = z,
            square = square == true,
        }
        return px, py
    end
    for _, k in ipairs(S.cache.killers or {}) do
        if k.root then
            local d = (k.root.Position - origin).Magnitude
            local px, py = add(k.root.Position, colors.killer, 9, 6, true, false)
            if d < minKillerD then
                minKillerD = d
                killerPx, killerPy = px, py
            end
        end
    end
    if killerPx and killerPy then
        hud.killerHalo.Position = UDim2.fromOffset(killerPx, killerPy)
        hud.killerHalo.Visible = true
    else
        hud.killerHalo.Visible = false
    end
    if minKillerD < 9000 then
        local kd = math.floor(minKillerD + 0.5)
        hud:status(hud.threat, string.format("Killer %dm", kd), kd < 22 and "error" or (kd < 45 and "warning" or nil))
    else
        hud:status(hud.threat, "Clear", "success")
    end
    local survs = S.cache.survivors or {}
    for _, s in ipairs(survs) do
        if s.root then
            add(s.root.Position, colors.survivor, 6, 4, false, false)
        end
    end
    if S.cfg.espGenerator then
        for _, g in ipairs(S.cache.generators or {}) do
            if g.root then
                local done = genProgress(g.model) >= 100
                add(g.root.Position, done and colors.exit or colors.generator, 6, 3, false, true)
            end
        end
    end
    if S.cfg.espExit then
        for _, e in ipairs(S.cache.exits or {}) do
            if e.part then
                local ready = CollectionService:HasTag(e.part, "ExitPoint")
                add(e.part.Position, colors.exit, ready and 7 or 5, 3, ready, true)
            end
        end
    end
    if S.cfg.espHook then
        for _, h in ipairs(S.cache.hooks or {}) do
            if h.part then
                add(h.part.Position, colors.hook, 4, 2, false, true)
            end
        end
    end
    if S.cfg.espPallet then
        for _, p in ipairs(S.cache.pallets or {}) do
            if p.root then
                add(p.root.Position, colors.pallet, 4, 2, false, true)
            end
        end
    end
    if S.cfg.espVault then
        for _, v in ipairs(S.cache.vaults or {}) do
            if v.part then
                add(v.part.Position, colors.vault, 4, 2, false, true)
            end
        end
    end
    if S.cfg.espTraps then
        for _, t in ipairs(S.cache.traps or {}) do
            if t.root then
                add(t.root.Position, colors.trap, 5, 3, false, true)
            end
        end
    end
    hud.footLeft.Text = string.format("Survs %d · Blips %d", #survs, #points)
    for i, p in ipairs(points) do
        local entry = radarDot(i)
        if entry then
            local d = entry.dot
            d.Position = UDim2.fromOffset(p.x, p.y)
            d.Size = UDim2.fromOffset(p.size, p.size)
            d.BackgroundColor3 = p.color
            d.ZIndex = p.z
            entry.corner.CornerRadius = p.square and UDim.new(0, 2) or UDim.new(1, 0)
            d.Visible = true
        end
    end
    for i = #points + 1, #S.radarDots do
        local entry = S.radarDots[i]
        if entry and entry.dot then
            entry.dot.Visible = false
        end
    end
end

local function buildGenHud(uiInst)
    if not uiInst then
        return nil
    end
    local right = Enum.TextXAlignment.Right
    local hud = uiInst:create_hud({
        name = "VDGeneratorHUD",
        dock = "left",
        width = 250,
        height = 42,
        detail_height = 190,
        position_key = "VDGenHudV2",
    })
    local head, detail = hud.head, hud.detail
    uiInst:inline_icon(head, "bolt", 16).Position = UDim2.new(0, 11, 0.5, 0)
    hud.title = hud:label(head, "Generators", 33, 11, 92, 14, nil, true)
    hud.summary = hud:label(head, "0 / 0 Done", 126, 11, 86, 13, right, true)

    hud.totalLbl = hud:label(detail, "Total 0%", 14, 8, 108, 12)
    hud.activeLbl = hud:label(detail, "Idle", 124, 8, 112, 12, right, true)
    hud.totalMeter = hud:meter(detail, 14, 28, 222)
    hud.emptyLbl = hud:label(detail, "Waiting for match...", 14, 10, 222, 13)

    hud.rows = {}
    for i = 1, 12 do
        local nameLbl = hud:label(detail, "GEN " .. i, 14, 0, 116, 12, nil, true)
        local statusLbl = hud:label(detail, "0%", 132, 0, 104, 12, right, true)
        local mFn = hud:meter(detail, 14, 0, 222)
        nameLbl.Visible = false
        statusLbl.Visible = false
        mFn(0, nil, false)
        hud.rows[i] = { name = nameLbl, status = statusLbl, meter = mFn, val = 0 }
    end
    hud:set_visible(S.cfg.genTracker == true)
    return hud
end

local function applyHudLayout(forceCount)
    local hud = S.genHud
    if not hud or not ui then
        return
    end
    local cfg = S.cfg
    local count = math.clamp(forceCount or #(S.cache.generators or {}), 0, 12)
    local mode = cfg.hudMode or "Detailed"
    local zoom = math.clamp(tonumber(cfg.hudZoom) or 100, 65, 150)
    local opacity = math.clamp(tonumber(cfg.hudOpacity) or 95, 20, 100)
    local accentName = tostring(cfg.hudAccent or "Theme")
    local lock = cfg.hudLock == true
    local key = string.format("%s|%d|%d|%d|%s|%s", mode, count, zoom, opacity, accentName, tostring(lock))
    if S.hudLayoutKey == key then
        return
    end
    S.hudLayoutKey = key

    local minimal = mode == "Minimal"
    local detailed = mode == "Detailed"
    local showTop = not minimal and detailed and count > 0
    hud.totalLbl.Visible = showTop
    hud.activeLbl.Visible = showTop
    hud.totalMeter(hud.totalVal or 0, 28, showTop)
    local showEmpty = not minimal and count == 0
    hud.emptyLbl.Visible = showEmpty

    local y = 10
    if showTop then
        y = 40
    elseif showEmpty then
        y = 34
    end
    for i, row in ipairs(hud.rows) do
        local on = not minimal and i <= count
        row.name.Visible = on
        row.status.Visible = on
        if on then
            row.name.Position = UDim2.fromOffset(14, y)
            row.status.Position = UDim2.fromOffset(132, y)
            row.meter(row.val or 0, y + 18, true)
            y += 28
        else
            row.meter(row.val or 0, nil, false)
        end
    end

    hud:configure({
        width = 250,
        height = 42,
        detail_height = minimal and 0 or (y + 4),
        zoom = zoom / 100,
        opacity = opacity / 100,
        locked = lock,
        accent = ui:accent_color(accentName),
    })
end

local function clearTracker()
    S.hudLayoutKey = nil
    if S.genHud then
        S.genHud:set_visible(false)
    end
end

local function stepTracker()
    local hud = S.genHud
    if not hud then
        return
    end
    local on = S.cfg.genTracker == true
    hud:set_visible(on)
    if not on then
        return
    end
    local gens = S.cache.generators or {}
    local count = math.min(#gens, 12)
    applyHudLayout(count)

    local myP = myPos()
    local doneCount, activeCount, regCount, totalPct = 0, 0, 0, 0
    for i = 1, count do
        local g = gens[i]
        local row = hud.rows[i]
        if g and g.root and g.root.Parent then
            local progress = genProgress(g.model)
            if not CollectionService:HasTag(g.model, "Generator") and progress < 100 then
                progress = 100
            end
            local repairing = tonumber(g.model:GetAttribute("PlayersRepairingCount")) or 0
            local regressing = g.model:GetAttribute("Regressing") == true
            local paused = g.model:GetAttribute("ProgressPaused") == true
            local pInt = math.floor(progress + 0.5)
            local dist = (g.root.Position - myP).Magnitude
            totalPct += math.clamp(progress, 0, 100)
            if pInt >= 100 then
                doneCount += 1
            elseif repairing > 0 then
                activeCount += repairing
            elseif regressing then
                regCount += 1
            end

            row.name.Text = S.cfg.hudShowDist
                and string.format("GEN %d · %dm", i, math.floor(dist + 0.5))
                or ("GEN " .. i)
            local stText, stKind
            if pInt >= 100 then
                stText, stKind = "DONE", "success"
            elseif repairing > 0 then
                stText, stKind = string.format("x%d · %d%%", repairing, pInt), "warning"
            elseif regressing then
                stText, stKind = string.format("REG · %d%%", pInt), "error"
            elseif paused then
                stText, stKind = string.format("HOLD · %d%%", pInt), nil
            else
                stText, stKind = string.format("%d%%", pInt), nil
            end
            hud:status(row.status, stText, stKind)
            row.val = progress / 100
            row.meter(row.val)
        end
    end

    local exits = S.cache.exits or {}
    local readyExits, nearestExitD = 0, math.huge
    for _, e in ipairs(exits) do
        if e.part and e.part.Parent and CollectionService:HasTag(e.part, "ExitPoint") then
            readyExits += 1
            local d = (e.part.Position - myP).Magnitude
            if d < nearestExitD then
                nearestExitD = d
            end
        end
    end

    local goalGens = math.min(count, 5)
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    local survGui = pg and pg:FindFirstChild("Survivor")
    local gencountLbl = survGui and survGui:FindFirstChild("Gencount", true)
    local remGens = gencountLbl and gencountLbl:IsA("TextLabel") and tonumber(gencountLbl.Text) or nil
    local avgPct = count > 0 and (totalPct / count) or 0
    local allDone = (remGens ~= nil and remGens <= 0) or (count > 0 and doneCount >= goalGens)
    local sumKind = allDone and "success"
        or (activeCount > 0 and "warning")
        or (regCount > 0 and "error")
        or nil
    local sumText = remGens ~= nil and string.format("%d Left · %d/%d", math.max(0, remGens), doneCount, count)
        or string.format("%d / %d Done", doneCount, count)
    hud:status(hud.summary, sumText, sumKind)
    hud.totalLbl.Text = string.format("Total %d%%", math.floor(avgPct + 0.5))
    local noteText = count == 0 and "Lobby"
        or readyExits > 0 and string.format("Exit %dm", math.floor(nearestExitD + 0.5))
        or (doneCount >= goalGens and goalGens > 0) and "Gates Open"
        or activeCount > 0 and string.format("Repair x%d", activeCount)
        or regCount > 0 and string.format("Regress %d", regCount)
        or "Idle"
    local noteKind = (readyExits > 0 or (doneCount >= goalGens and goalGens > 0)) and "success"
        or activeCount > 0 and "warning"
        or regCount > 0 and "error"
        or nil
    hud:status(hud.activeLbl, noteText, noteKind)
    hud.totalVal = avgPct / 100
    if hud.totalLbl.Visible then
        hud.totalMeter(hud.totalVal)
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

local function parryAimDir(root, k, yAdjust)
    local origin = root.Position + Vector3.new(0, 1.4, 0)
    if k and k.root and k.root.Parent then
        local delta = (k.root.Position + Vector3.new(0, yAdjust or 0, 0)) - origin
        if delta.Magnitude > 0.01 then
            return delta.Unit
        end
    end
    local cam = workspace.CurrentCamera
    if cam then
        return cam.CFrame.LookVector
    end
    return root.CFrame.LookVector
end

local function tryParry(force, targetKiller)
    if isLocalKiller() then
        return false, "killer role"
    end
    local ch = LP.Character
    local root = myRoot()
    local hum = myHumanoid()
    if not ch or not root or not hum then
        return false, "no character"
    end
    if hum.Health < hum.MaxHealth * 0.5 then
        return false, "health too low (<50%)"
    end
    if CollectionService:HasTag(ch, "Silenced") or CollectionService:HasTag(ch, "ItemLocked") then
        return false, "silenced"
    end
    if isActionBusy(ch) then
        return false, "busy"
    end
    local now = os.clock()
    if not force and now - S.lastParry < 0.85 then
        return false
    end
    local item, itemInst = findEquippedItem()
    local mode = S.cfg.parryMode or "Auto"
    local wanted = parryModeItem[mode]
    if wanted and item ~= wanted then
        return false, "equip " .. wanted
    end
    local R = remotesRoot()
    local items = R and R:FindFirstChild("Items")
    if not items then
        return false, "Items remotes missing"
    end

    if item == "Parrying Dagger" then
        local folder = items:FindFirstChild("Parrying Dagger")
        local parry = folder and folder:FindFirstChild("parry")
        if not parry then
            return false, "parry remote missing"
        end
        S.lastParry = now
        S.parryCount = (S.parryCount or 0) + 1
        local ok = pcall(function() parry:FireServer(ch) end)
        return ok, ok and "Dagger parry" or "parry failed"
    elseif item == "Riot Shield" then
        if ch:GetAttribute("ItemStowed") == true then
            return false, "shield is stowed"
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
        local ok = pcall(function() remote:FireServer(ch, counter) end)
        return ok, ok and ("Shield " .. action) or "shield failed"
    elseif item == "Twist of Fate" then
        if not itemInst then
            return false, "Twist of Fate not in character"
        end
        if itemInst:GetAttribute("tofState") == "cooldown" then
            return false, "pistol on cooldown"
        end
        local shots = itemInst:GetAttribute("shots")
        if shots ~= nil and shots <= 0 then
            return false, "no ammo"
        end
        local folder = items:FindFirstChild("Twist of Fate")
        local fire = folder and folder:FindFirstChild("Fire")
        if not fire then
            return false, "pistol remote missing"
        end
        local k = targetKiller or nearestKiller(math.max(S.cfg.parryRange or 18, 60))
        local dir = parryAimDir(root, k, 0.3)
        S.lastParry = now
        S.parryCount = (S.parryCount or 0) + 1
        local ok = pcall(function() fire:FireServer(itemInst, dir, 3) end)
        return ok, ok and "Twist of Fate shot" or "pistol failed"
    elseif item == "Holy Water" then
        if not itemInst then
            return false, "Holy Water not in character"
        end
        local folder = items:FindFirstChild("Holy Water")
        local throw = folder and folder:FindFirstChild("Throw")
        if not throw then
            return false, "Holy Water remote missing"
        end
        local k = targetKiller or nearestKiller(math.max(S.cfg.parryRange or 18, 50))
        local dir = parryAimDir(root, k, -0.8)
        local vizname = itemInst:GetAttribute("vizname")
        S.lastParry = now
        S.parryCount = (S.parryCount or 0) + 1
        local ok = pcall(function() throw:FireServer(itemInst, dir, vizname) end)
        return ok, ok and "Holy Water thrown" or "throw failed"
    elseif item == "Shadow Clone" then
        local folder = items:FindFirstChild("Shadow Clone")
        local spawn = folder and folder:FindFirstChild("clonespawn")
        if not spawn then
            return false, "Shadow Clone remote missing"
        end
        local dir = parryAimDir(root, nil, 0)
        S.lastParry = now
        S.parryCount = (S.parryCount or 0) + 1
        local ok = pcall(function() spawn:FireServer(dir, ch) end)
        return ok, ok and "Shadow Clone spawned" or "clone failed"
    end

    return false, "equip Dagger, Shield, Twist of Fate, Holy Water, or Shadow Clone"
end

local function stepAutoParry(now)
    if not S.cfg.autoParry or isLocalKiller() then
        return
    end
    if now - S.lastParry < 0.85 then
        return
    end
    local k = nearestKiller(S.cfg.parryRange or 18)
    if not k or not killerThreatening(k) then
        return
    end
    tryParry(false, k)
end

local function stopHeal()
    if not S.healTarget then
        return
    end
    local target, guid = S.healTarget, S.healGuid
    S.healTarget, S.healGuid = nil, nil
    setCheckAttr("isHealing", false)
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
        or ch:GetAttribute("Trapped") == true
        or ch:GetAttribute("lock_heal") == true
    local threshold = math.clamp(tonumber(S.cfg.healThreshold) or 50, 10, 50)
    if not S.cfg.autoHeal or blocked or hum.Health <= 0 or hum.Health > threshold then
        if S.healTarget then
            stopHeal()
        end
        return
    end
    if S.healTarget then
        if S.healTarget ~= root or (now - S.healStarted) > 12 or hum.MoveDirection.Magnitude > 0.1 then
            stopHeal()
        end
        return
    end
    if isActionBusy(ch, true) or hum.MoveDirection.Magnitude > 0.1 then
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
    setCheckAttr("HealRequestId", guid)
    setCheckAttr("isHealing", true)
    pcall(function()
        ev:FireServer(root, true, guid, ch)
    end)
end

local function tryUnhook(force)
    local ch = LP.Character
    local root, hum = myRoot(), myHumanoid()
    if not ch or not root or not hum then
        return false, "no character"
    end
    if hum.Health <= 50 or isActionBusy(ch) or ch:GetAttribute("lock_unhook") == true then
        return false, "cannot unhook right now"
    end
    local now = os.clock()
    if not force and now - S.lastUnhook < 2.5 then
        return false
    end
    local range = S.cfg.unhookRange or 10
    local best, bestPoint, bestD = nil, nil, math.huge
    for _, pt in ipairs(CollectionService:GetTagged("UnhookPoint")) do
        if pt:IsA("BasePart") and pt:IsDescendantOf(workspace) then
            local myD = (pt.Position - root.Position).Magnitude
            if myD <= range and myD < bestD then
                bestPoint, bestD = pt, myD
                best = { model = pt.Parent }
            end
        end
    end
    if not bestPoint then
        for _, s in ipairs(S.cache.survivors or {}) do
            if s.model:GetAttribute("IsHooked") == true and s.root and s.root.Parent then
                for _, h in ipairs(S.cache.hooks or {}) do
                    if h.part and h.part.Parent then
                        local d = (h.part.Position - s.root.Position).Magnitude
                        local myD = (h.part.Position - root.Position).Magnitude
                        if d <= 10 and myD <= range and myD < bestD then
                            best, bestPoint, bestD = s, h.part, myD
                        end
                    end
                end
            end
        end
    end
    if not bestPoint then
        return false, "no hooked survivor nearby"
    end
    local ev = remoteAt("Carry", "UnHookEvent")
    if not ev then
        return false, "unhook remote missing"
    end
    S.lastUnhook = now
    setCheckAttr("isUnhooking", true)
    local ok = pcall(function()
        ev:FireServer(bestPoint, ch)
    end)
    task.delay(1.6, function()
        if alive() then
            setCheckAttr("isUnhooking", false)
        end
    end)
    return ok, ok and ("unhooking " .. tostring(best and best.model and best.model.Name or "survivor")) or "unhook failed"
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

local function findNearestExit(range, requireExitPoint)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, range
    for _, e in ipairs(S.cache.exits or {}) do
        if e.part and e.part.Parent and (not requireExitPoint or CollectionService:HasTag(e.part, "ExitPoint")) then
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
    setCheckAttr("isExiting", false)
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
    local root, hum = myRoot(), myHumanoid()
    local blocked = not (ch and root and hum)
        or hum.Health <= 50
        or ch:GetAttribute("IsHooked") == true
        or ch:GetAttribute("IsCarried") == true
        or ch:GetAttribute("Knocked") == true
        or ch:GetAttribute("Trapped") == true
        or ch:GetAttribute("lock_exit") == true
    if not S.cfg.autoExit or blocked then
        if S.exitActive then
            stopExit()
        end
        return
    end
    local part = findNearestExit(S.cfg.exitRange or 14, true)
    if S.exitActive then
        if part and S.exitActive.part == part then
            return
        end
        stopExit()
    end
    if not part or isActionBusy(ch) then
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
    setCheckAttr("ExitRequestId", guid)
    setCheckAttr("isExiting", true)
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
    local hookCount = tonumber(ch:GetAttribute("HookCount")) or 0
    if hooked and not carried and hookCount < 3 and S.cfg.selfUnhook then
        local phase = os.clock() % 1.0
        if phase < 0.65 then
            setHold("selfUnhook", tostring(LP:GetAttribute("kb_action") or "Space"))
        elseif S.holdOwner == "selfUnhook" then
            releaseHold()
        end
        return
    end
    if S.holdOwner == "selfUnhook" then
        releaseHold()
    end
end

local function fireSkillResult(sk)
    local ch = LP.Character
    if not ch then
        return false
    end
    if S.scourge then
        local ks = remoteAt("KillerPerks", "kingscourge", "KingScourgeHit")
        if ks then
            return pcall(function()
                ks:FireServer(S.scourge.a2, "success", S.scourge.a4, ch)
            end)
        end
    end
    if not sk then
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

local function activeSkillCheckFrame()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return nil
    end
    for _, guiName in ipairs({ "SkillCheckPromptGui", "SkillCheckPromptGui-con" }) do
        local gui = pg:FindFirstChild(guiName)
        local check = gui and gui:FindFirstChild("Check")
        if check and check.Visible == true then
            return check
        end
    end
    return nil
end

local function stepSkill(now)
    if not S.cfg.autoSkill then
        S.skill = nil
        S.skillLastGoal = nil
        return
    end
    local check = activeSkillCheckFrame()
    if not check then
        if S.skill and now - S.skill.started > 1.2 then
            S.skill = nil
        end
        S.skillLastGoal = nil
        return
    end
    local line, goal = check:FindFirstChild("Line"), check:FindFirstChild("Goal")
    if not line or not goal then
        return
    end
    local goalRot = goal.Rotation
    if S.skillLastGoal ~= nil and math.abs(goalRot - S.skillLastGoal) < 0.05 and (now - (S.skillLastFiredAt or 0)) < 0.65 then
        return
    end
    local diff = line.Rotation - goalRot
    if diff >= 102 and diff <= 115 then
        S.skillLastGoal = goalRot
        S.skillLastFiredAt = now
        if S.skill then
            S.skill.fired, S.skill.firedAt = true, now
        end
        local keyName = tostring(LP:GetAttribute("kb_skillcheck") or "Space")
        local ok = tapKey(keyName)
        if not ok then
            fireSkillResult(S.skill)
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

local spearCfg = {
    speed = 165,
    gravity = Vector3.new(0, -98.1, 0),
    spawnOffset = 3,
    minCharge = 0.7,
    maxCharge = 7,
    maxLife = 4,
}

local function spearPingHalf()
    local ok, p = pcall(function()
        return LP:GetNetworkPing()
    end)
    if ok and type(p) == "number" and p == p then
        return math.clamp(p * 0.5, 0, 0.25)
    end
    return 0.04
end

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
    return math.clamp(t, spearCfg.minCharge, spearCfg.maxCharge)
end

local function solveSpearStatic(origin, aimPos, speed)
    local delta = aimPos - origin
    local dx, dz = delta.X, delta.Z
    local dy = delta.Y
    local g = -spearCfg.gravity.Y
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
    local need = delta - spearCfg.gravity * (0.5 * t * t)
    if need.Magnitude < 0.01 then
        return nil
    end
    return need.Unit, t
end

local function solveSpearDirection(origin, targetPos, targetVel, speed, lead, airborne, pingHalf)
    if not origin or not targetPos then
        return nil
    end
    speed = math.clamp(tonumber(speed) or spearCfg.speed, 1, spearCfg.speed)
    lead = math.clamp(tonumber(lead) or 1, 0, 2)
    local vel = targetVel or Vector3.new(0, 0, 0)
    if not airborne and math.abs(vel.Y) < 2 then
        vel = Vector3.new(vel.X, 0, vel.Z)
    end
    local delta0 = targetPos - origin
    local dist = delta0.Magnitude
    if dist < 0.5 then
        return nil
    end
    local dir = delta0 * (1 / dist)
    local t = math.max(0, dist - spearCfg.spawnOffset) / speed
    local ping = tonumber(pingHalf) or 0
    local aim = targetPos
    local worldG = workspace.Gravity or 196.2
    for _ = 1, 6 do
        local tLead = (t + ping) * lead
        local dropY = 0
        if airborne then
            dropY = math.max(-4, -0.5 * worldG * tLead * tLead)
        end
        aim = targetPos + vel * tLead + Vector3.new(0, dropY, 0)
        local effOrigin = dist > spearCfg.spawnOffset + 1 and (origin + dir * spearCfg.spawnOffset) or origin
        local solvedDir, solvedT = solveSpearStatic(effOrigin, aim, speed)
        if not solvedDir then
            return nil
        end
        dir, t = solvedDir, solvedT
    end
    if t > spearCfg.maxLife then
        return nil
    end
    return dir, t, aim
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

local wallRayParams = RaycastParams.new()
wallRayParams.FilterType = Enum.RaycastFilterType.Exclude
wallRayParams.IgnoreWater = true
local wallRayFilter = {}

local function spearWallBlocked(origin, targetPos, ch, targetModel)
    table.clear(wallRayFilter)
    if ch then
        wallRayFilter[1] = ch
    end
    if targetModel then
        wallRayFilter[#wallRayFilter + 1] = targetModel
    end
    wallRayParams.FilterDescendantsInstances = wallRayFilter
    local ok, hit = pcall(workspace.Raycast, workspace, origin, targetPos - origin, wallRayParams)
    return ok and hit ~= nil
end

local function isValidAimSurvivor(s, ch)
    local model, root, hum = s.model, s.root, s.hum
    return root
        and root.Parent
        and model
        and model.Parent
        and model ~= ch
        and (not hum or hum.Health > 0)
        and model:GetAttribute("IsHooked") ~= true
        and model:GetAttribute("IsCarried") ~= true
        and model:GetAttribute("Knocked") ~= true
end

local function isAirborne(hum)
    if not hum then
        return false
    end
    local ok, st = pcall(function()
        return hum:GetState()
    end)
    return ok and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping)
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
    local speed = math.clamp((chargeDur or 1.0) * spearCfg.speed, 1, spearCfg.speed)
    local lead = tonumber(S.cfg.spearLead) or 1.0
    local piercing = (chargeDur or 0) >= 2
    local ping = spearPingHalf()
    local wallCheck = S.cfg.spearWallCheck == true and not piercing
    local best, bestScore, bestDir, bestTime, bestAimPos = nil, math.huge, nil, nil, nil
    for _, s in ipairs(S.cache.survivors or {}) do
        if isValidAimSurvivor(s, ch) then
            local model, root, hum = s.model, s.root, s.hum
            local head = model:FindFirstChild("Head")
            local headPos = (head and head:IsA("BasePart")) and head.Position or (root.Position + Vector3.new(0, 1.5, 0))
            local bodyPos = root.Position + Vector3.new(0, 0.35, 0)
            local wantHead = (S.cfg.spearPart or "Head") == "Head"
            local primaryPos = wantHead and headPos or bodyPos
            local fallbackPos = wantHead and bodyPos or headPos
            local aimPos = primaryPos
            local to = aimPos - origin
            local dist = to.Magnitude
            if dist >= 1 and dist <= range then
                local dot = dist > 0.01 and lookDir:Dot(to * (1 / dist)) or 0
                if dot >= cosHalf then
                    if wallCheck and spearWallBlocked(origin, aimPos, ch, model) then
                        if not spearWallBlocked(origin, fallbackPos, ch, model) then
                            aimPos = fallbackPos
                        else
                            aimPos = nil
                        end
                    end
                    if aimPos then
                        local vel = S.spearVel[model] or rootVelocity(root)
                        local dir, ft, predPos = solveSpearDirection(origin, aimPos, vel, speed, lead, isAirborne(hum), ping)
                        if dir and ft then
                            local score = (1 - dot) * 1000 + dist * 0.001
                            if score < bestScore then
                                best, bestScore, bestDir, bestTime, bestAimPos = s, score, dir, ft, predPos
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
        aimPos = bestAimPos,
        origin = origin,
        chargeDur = chargeDur,
        speed = speed,
        piercing = piercing,
    }
end

local function getHiddenRemotes()
    local p, ac, m2, hit = S.hiddenPrepRemote, S.hiddenStartAcRemote, S.hiddenM2Remote, S.hiddenHitRemote
    if p and p.Parent and ac and ac.Parent and m2 and m2.Parent and hit and hit.Parent then
        return p, ac, m2, hit
    end
    local hidden = remoteAt("Killers", "Hidden")
    if not hidden then
        return nil, nil, nil, nil
    end
    p = hidden:FindFirstChild("preparem2")
    ac = hidden:FindFirstChild("M2StartAC")
    m2 = hidden:FindFirstChild("M2")
    hit = hidden:FindFirstChild("m2HitVM")
    if p then
        S.hiddenPrepRemote = p
    end
    if ac then
        S.hiddenStartAcRemote = ac
    end
    if m2 then
        S.hiddenM2Remote = m2
    end
    if hit then
        S.hiddenHitRemote = hit
    end
    return S.hiddenPrepRemote, S.hiddenStartAcRemote, S.hiddenM2Remote, S.hiddenHitRemote
end

local hiddenCfg = {
    dashDist = 41,
    dashDuration = 0.4,
}

local function hiddenDashTime(dist)
    local u = 1 - math.sqrt(math.max(0, 1 - math.clamp(dist / hiddenCfg.dashDist, 0, 1)))
    return hiddenCfg.dashDuration * u
end

local function computeHiddenAim(origin, lookDir, preferredModel)
    local ch = LP.Character
    local root = myRoot()
    if not ch or not root or not origin or not lookDir or not isLocalHidden() then
        return nil
    end
    local range = math.clamp(tonumber(S.cfg.hiddenRange) or 45, 15, 80)
    local fov = math.clamp(tonumber(S.cfg.hiddenFov) or 65, 5, 180)
    local cosHalf = math.cos(math.rad(fov * 0.5))
    local prefCos = math.cos(math.rad(math.min(180, math.max(fov, 120)) * 0.5))
    local lead = math.clamp(tonumber(S.cfg.hiddenLead) or 1.0, 0, 2)
    local ping = spearPingHalf()
    local wallCheck = S.cfg.hiddenWallCheck ~= false
    local myPosXZ = Vector3.new(root.Position.X, 0, root.Position.Z)
    local rayOrigin = root.Position + Vector3.new(0, 0.5, 0)
    local best, bestScore, bestAimPos, bestFlatDir, bestDist, bestTime = nil, math.huge, nil, nil, nil, nil
    for _, s in ipairs(S.cache.survivors or {}) do
        if isValidAimSurvivor(s, ch) then
            local model, sRoot = s.model, s.root
            local isPref = preferredModel ~= nil and model == preferredModel
            local maxDist = isPref and (range * 1.15) or range
            local targetPos = sRoot.Position + Vector3.new(0, 0.5, 0)
            local flat0 = Vector3.new(targetPos.X - myPosXZ.X, 0, targetPos.Z - myPosXZ.Z)
            local dist0 = flat0.Magnitude
            if dist0 >= 1 and dist0 <= maxDist then
                local toCam = targetPos - origin
                local camDist = toCam.Magnitude
                local dot = camDist > 0.01 and lookDir:Dot(toCam * (1 / camDist)) or 1
                local minCos = isPref and prefCos or cosHalf
                if dot >= minCos then
                    local vel = S.spearVel[model] or rootVelocity(sRoot)
                    local flatVel = Vector3.new(vel.X, 0, vel.Z)
                    local predPos = targetPos
                    local predFlat = flat0
                    local dashT = hiddenDashTime(dist0)
                    for _ = 1, 3 do
                        local tLead = (dashT + ping) * lead
                        predPos = targetPos + flatVel * tLead
                        predFlat = Vector3.new(predPos.X - myPosXZ.X, 0, predPos.Z - myPosXZ.Z)
                        dashT = hiddenDashTime(predFlat.Magnitude)
                    end
                    local predDist = predFlat.Magnitude
                    if predDist <= maxDist * 1.15 then
                        local flatDir = predDist > 0.25 and (predFlat * (1 / predDist)) or (flat0 * (1 / dist0))
                        if not wallCheck or not spearWallBlocked(rayOrigin, predPos, ch, model) then
                            local score = (1 - dot) * 1000 + dist0 * 0.01 - (isPref and 250 or 0)
                            if score < bestScore then
                                best, bestScore, bestAimPos, bestFlatDir, bestDist, bestTime =
                                    s, score, predPos, flatDir, predDist, dashT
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
        aimPos = bestAimPos,
        flatDir = bestFlatDir,
        dist = bestDist,
        dashTime = bestTime,
    }
end

local function snapHiddenMarkAim(forceSnap)
    if not S.cfg.hiddenAim or not isLocalHidden() then
        return nil
    end
    local cam = workspace.CurrentCamera
    local root = myRoot()
    if not cam or not root then
        return nil
    end
    local origin = cam.CFrame.Position
    local look = cam.CFrame.LookVector
    local aim = computeHiddenAim(origin, look, S.hiddenTarget)
    if not aim then
        S.hiddenStatus = "no target"
        return nil
    end
    S.hiddenTarget = aim.model
    S.hiddenAim = aim
    S.hiddenStatus = "dashed"
    S.hiddenLast = {
        at = os.clock(),
        target = aim.model and aim.model.Name or "?",
        dist = aim.dist,
        dashTime = aim.dashTime,
    }
    if forceSnap or S.cfg.hiddenMode == "Snap" or S.cfg.hiddenMode == "Windup" then
        pcall(function()
            cam.CFrame = CFrame.lookAt(origin, aim.aimPos)
        end)
        local rPos = root.CFrame.Position
        pcall(function()
            root.CFrame = CFrame.lookAt(rPos, rPos + aim.flatDir)
        end)
    end
    return aim
end

local function removeNamecallHook()
    if S.namecallHookInstalled and type(hookmetamethod) == "function" and type(S.namecallOldHook) == "function" then
        pcall(function()
            hookmetamethod(game, "__namecall", S.namecallOldHook)
        end)
    end
    S.namecallHookInstalled = false
    S.namecallOldHook = nil
end

local function installNamecallHook()
    if S.namecallHookInstalled then
        return true
    end
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
        S.spearStatus = "hook unavailable"
        S.hiddenStatus = "hook unavailable"
        return false
    end
    local old
    local hasSetMethod = type(setnamecallmethod) == "function"
    local hookFn = function(self, ...)
        if not alive() or S.dead or (not S.cfg.spearAim and not S.cfg.hiddenAim) or type(old) ~= "function" then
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
        local method = getnamecallmethod()
        if method == "FireServer" then
            if S.cfg.spearAim then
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
                    if hasSetMethod then
                        setnamecallmethod(method)
                    end
                    return old(self, ...)
                elseif th and self == th then
                    local args = { ... }
                    local packet = args[1]
                    if type(packet) == "table" then
                        local now = spearServerNow()
                        local seq = packet.Sequence
                        local relAt = type(packet.ReleasedAt) == "number" and packet.ReleasedAt or now
                        local chargeDur = spearChargeDuration(relAt)
                        if S.spearChargeSeq ~= nil and seq ~= nil and S.spearChargeSeq ~= seq then
                            chargeDur = 1.0
                        end
                        local origin, look = packet.Origin, packet.Direction
                        if typeof(origin) == "Vector3" and typeof(look) == "Vector3" then
                            local okAim, aim = pcall(computeSpearAim, origin, look.Unit, chargeDur, now)
                            if okAim and aim then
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
                                if hasSetMethod then
                                    setnamecallmethod(method)
                                end
                                if args[2] == nil then
                                    return old(self, newPacket)
                                end
                                return old(self, unpack(args))
                            else
                                S.spearStatus = okAim and "no target" or "aim error"
                            end
                        end
                    end
                    S.spearChargeSeq, S.spearChargeAt = nil, nil
                    if hasSetMethod then
                        setnamecallmethod(method)
                    end
                    return old(self, ...)
                end
            end
            if S.cfg.hiddenAim then
                local _, ac, m2 = getHiddenRemotes()
                if ac and self == ac then
                    if isLocalHidden() then
                        S.hiddenPhase = "windup"
                        S.hiddenPhaseUntil = os.clock() + 0.35
                        S.hiddenStatus = "launching"
                    end
                elseif m2 and self == m2 then
                    if isLocalHidden() then
                        pcall(snapHiddenMarkAim, true)
                        if S.cfg.hiddenMode == "Windup" then
                            S.hiddenPhase = "dashing"
                            S.hiddenPhaseUntil = os.clock() + 0.42
                        else
                            S.hiddenPhase = "idle"
                            S.hiddenPhaseUntil = 0
                            S.hiddenTarget = nil
                        end
                    end
                end
            end
            if hasSetMethod then
                setnamecallmethod(method)
            end
        end
        return old(self, ...)
    end
    if type(newcclosure) == "function" then
        hookFn = newcclosure(hookFn)
    end
    local ok, prev = pcall(function()
        return hookmetamethod(game, "__namecall", hookFn)
    end)
    if ok and type(prev) == "function" then
        old = prev
        S.namecallOldHook = prev
        S.namecallHookInstalled = true
        return true
    end
    S.spearStatus = "hook failed"
    S.hiddenStatus = "hook failed"
    return false
end

local function refreshNamecallHook()
    if S.dead or (not S.cfg.spearAim and not S.cfg.hiddenAim) then
        if S.namecallHookInstalled then
            removeNamecallHook()
        end
        return false
    end
    if S.namecallHookInstalled then
        return true
    end
    local now = os.clock()
    if S.namecallHookRetry and now - S.namecallHookRetry < 1.5 then
        return false
    end
    S.namecallHookRetry = now
    return installNamecallHook()
end

local function ensureAimDrawing(key, kind, props)
    if S[key] then
        return S[key]
    end
    local obj = newDrawing(kind)
    if not obj then
        return nil
    end
    pcall(function()
        for prop, val in pairs(props) do
            obj[prop] = val
        end
        obj.Visible = false
    end)
    S[key] = obj
    return obj
end

local aimCircleProps = { Thickness = 1.5, Filled = false, NumSides = 64, Color = Color3.fromRGB(235, 235, 240), Transparency = 0.35 }
local aimLineProps = { Thickness = 1.4, Color = Color3.fromRGB(255, 78, 106), Transparency = 0.75 }
local aimDotProps = { Thickness = 1, Filled = true, Radius = 4, NumSides = 24, Color = Color3.fromRGB(255, 78, 106), Transparency = 0.9 }

local function clearAimDrawings(circleKey, lineKey, dotKey)
    for _, key in ipairs({ circleKey, lineKey, dotKey }) do
        local obj = S[key]
        if obj then
            pcall(function() obj.Visible = false end)
            pcall(function() obj:Remove() end)
            S[key] = nil
        end
    end
end

local function hideAimSnap(lineKey, dotKey)
    if S[lineKey] then
        pcall(function() S[lineKey].Visible = false end)
    end
    if S[dotKey] then
        pcall(function() S[dotKey].Visible = false end)
    end
end

local function renderAimOverlay(cam, fovDeg, showCircle, showSnap, aim, lockColor, circleKey, lineKey, dotKey)
    local circle = (showCircle and cam ~= nil) and ensureAimDrawing(circleKey, "Circle", aimCircleProps) or nil
    if circle and cam then
        local vp = cam.ViewportSize
        local fov = math.clamp(tonumber(fovDeg) or 55, 5, 180)
        local camFov = math.clamp(tonumber(cam.FieldOfView) or 70, 1, 179)
        local r = (math.tan(math.rad(fov * 0.5)) / math.max(math.tan(math.rad(camFov * 0.5)), 0.01)) * (vp.Y * 0.5)
        pcall(function()
            circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            circle.Radius = math.clamp(r, 6, math.max(vp.X, vp.Y))
            circle.Color = lockColor
            circle.Transparency = aim and 0.65 or 0.35
            circle.Visible = true
        end)
    elseif S[circleKey] then
        pcall(function() S[circleKey].Visible = false end)
    end
    if showSnap and aim and aim.aimPos and cam then
        local pt, onScreen = cam:WorldToViewportPoint(aim.aimPos)
        if onScreen and pt.Z > 0 then
            local vp = cam.ViewportSize
            local fromPos = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            local toPos = Vector2.new(pt.X, pt.Y)
            local line = ensureAimDrawing(lineKey, "Line", aimLineProps)
            local dot = ensureAimDrawing(dotKey, "Circle", aimDotProps)
            if line then
                pcall(function()
                    line.From = fromPos
                    line.To = toPos
                    line.Color = lockColor
                    line.Visible = true
                end)
            end
            if dot then
                pcall(function()
                    dot.Position = toPos
                    dot.Color = lockColor
                    dot.Visible = true
                end)
            end
        else
            hideAimSnap(lineKey, dotKey)
        end
    else
        hideAimSnap(lineKey, dotKey)
    end
end

local function updateAimVelocities(now, dt)
    if now - (S.aimVelUpdatedAt or 0) < 0.001 then
        return
    end
    S.aimVelUpdatedAt = now
    local velAlpha = 1 - math.exp(-18 * dt)
    for _, s in ipairs(S.cache.survivors or {}) do
        if s.model and s.root and s.root.Parent then
            local raw = rootVelocity(s.root)
            local prev = S.spearVel[s.model]
            S.spearVel[s.model] = prev and prev:Lerp(raw, velAlpha) or raw
        end
    end
end

local function stopSpearAim()
    clearAimDrawings("spearCircle", "spearLine", "spearDot")
    S.spearChargeSeq, S.spearChargeAt, S.spearTarget, S.spearLast = nil, nil, nil, nil
    S.spearStatus = "idle"
    refreshNamecallHook()
end

local function stepSpearAim(now)
    if not S.cfg.spearAim then
        if S.spearCircle or S.spearLine or S.spearDot then
            clearAimDrawings("spearCircle", "spearLine", "spearDot")
        end
        S.spearChargeSeq, S.spearChargeAt, S.spearTarget = nil, nil, nil
        refreshNamecallHook()
        return
    end
    refreshNamecallHook()
    local dt = S.spearLastStep > 0 and math.clamp(now - S.spearLastStep, 0.001, 0.1) or 0.016
    S.spearLastStep = now
    local ch = LP.Character
    local cam = workspace.CurrentCamera
    local killer = ch ~= nil and isLocalKiller()
    if not killer then
        S.spearChargeSeq, S.spearChargeAt, S.spearTarget = nil, nil, nil
        if S.spearCircle then
            pcall(function() S.spearCircle.Visible = false end)
        end
        hideAimSnap("spearLine", "spearDot")
        return
    end
    updateAimVelocities(now, dt)
    local aim = nil
    if cam then
        local sNow = spearServerNow()
        local chargeDur = S.spearChargeAt ~= nil and spearChargeDuration(sNow) or 1.0
        local origin = cam.CFrame.Position
        local look = cam.CFrame.LookVector
        aim = computeSpearAim(origin, look, chargeDur, sNow)
        if aim then
            S.spearTarget = aim.model
            if S.spearChargeAt ~= nil and S.cfg.spearMode == "Camera" then
                local smooth = math.clamp(tonumber(S.cfg.spearSmooth) or 14, 2, 30)
                local alpha = 1 - math.exp(-smooth * dt)
                pcall(function()
                    cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, origin + aim.direction), alpha)
                end)
            end
        else
            S.spearTarget = nil
        end
    else
        S.spearTarget = nil
    end
    local lockColor = aim
        and (aim.piercing and Color3.fromRGB(255, 210, 96) or Color3.fromRGB(255, 78, 106))
        or Color3.fromRGB(235, 235, 240)
    renderAimOverlay(
        cam,
        S.cfg.spearFov or 55,
        S.cfg.spearFovShow ~= false,
        S.cfg.spearSnapline ~= false,
        aim,
        lockColor,
        "spearCircle",
        "spearLine",
        "spearDot"
    )
end

-- ── Hidden mark aim ───────────────────────────────────────────────────────────

local function disconnectHiddenEvents()
    for _, key in ipairs({ "hiddenBindConn", "hiddenHitConn" }) do
        if S[key] then
            pcall(function()
                S[key]:Disconnect()
            end)
            S[key] = nil
        end
    end
    S.hiddenRemotesBound = nil
end

local function ensureHiddenEvents()
    local prep, _, _, hit = getHiddenRemotes()
    if not prep or not hit then
        return
    end
    if S.hiddenRemotesBound == prep and S.hiddenBindConn and S.hiddenHitConn then
        return
    end
    disconnectHiddenEvents()
    S.hiddenRemotesBound = prep
    S.hiddenBindConn = prep.Event:Connect(function()
        if not alive() or S.dead or not S.cfg.hiddenAim or not isLocalHidden() then
            return
        end
        S.hiddenPhase = "windup"
        S.hiddenPhaseUntil = os.clock() + 1.25
        S.hiddenStatus = "windup"
        local cam = workspace.CurrentCamera
        if cam then
            local aim = computeHiddenAim(cam.CFrame.Position, cam.CFrame.LookVector, nil)
            S.hiddenTarget = aim and aim.model or nil
            S.hiddenAim = aim
        end
    end)
    S.hiddenHitConn = hit.OnClientEvent:Connect(function(kind)
        if not alive() or S.dead then
            return
        end
        if S.hiddenPhase == "dashing" or S.hiddenPhase == "windup" then
            S.hiddenPhase = "idle"
            S.hiddenPhaseUntil = 0
            S.hiddenTarget = nil
            if kind == "hit" or kind == "wall" then
                S.hiddenStatus = tostring(kind)
            end
        end
    end)
end

local function stopHiddenAim()
    disconnectHiddenEvents()
    clearAimDrawings("hiddenCircle", "hiddenLine", "hiddenDot")
    S.hiddenPhase, S.hiddenPhaseUntil = "idle", 0
    S.hiddenTarget, S.hiddenAim, S.hiddenLast = nil, nil, nil
    S.hiddenStatus = "idle"
    refreshNamecallHook()
end

local function stepHiddenAim(now)
    if not S.cfg.hiddenAim then
        if S.hiddenBindConn or S.hiddenHitConn or S.hiddenCircle or S.hiddenLine or S.hiddenDot then
            stopHiddenAim()
        else
            refreshNamecallHook()
        end
        return
    end
    refreshNamecallHook()
    ensureHiddenEvents()
    local dt = S.hiddenLastStep > 0 and math.clamp(now - S.hiddenLastStep, 0.001, 0.1) or 0.016
    S.hiddenLastStep = now
    local ch = LP.Character
    local root = myRoot()
    local hum = myHumanoid()
    local cam = workspace.CurrentCamera
    if not ch or not root or not isLocalHidden() then
        S.hiddenPhase, S.hiddenPhaseUntil = "idle", 0
        S.hiddenTarget, S.hiddenAim = nil, nil
        S.hiddenStatus = isLocalKiller() and "not Hidden" or "idle"
        if S.hiddenCircle then
            pcall(function() S.hiddenCircle.Visible = false end)
        end
        hideAimSnap("hiddenLine", "hiddenDot")
        return
    end
    updateAimVelocities(now, dt)
    local hasDashMover = root:FindFirstChild("HiddenMarkVelocity") ~= nil
    if hasDashMover and S.hiddenPhase == "windup" then
        S.hiddenPhase = "dashing"
        S.hiddenPhaseUntil = now + 0.42
    elseif not hasDashMover and S.hiddenPhase == "dashing" and now > S.hiddenPhaseUntil - 0.3 then
        S.hiddenPhase = "idle"
        S.hiddenPhaseUntil = 0
        S.hiddenTarget = nil
    end
    if S.hiddenPhase ~= "idle" then
        if
            now > S.hiddenPhaseUntil
            or (hum and hum.Health <= 0)
            or ch:GetAttribute("IsStunned") == true
            or ch:GetAttribute("IsCarrying") == true
        then
            S.hiddenPhase = "idle"
            S.hiddenPhaseUntil = 0
            S.hiddenTarget = nil
        end
    end
    local aim = cam and computeHiddenAim(cam.CFrame.Position, cam.CFrame.LookVector, S.hiddenTarget) or nil
    S.hiddenAim = aim
    if S.hiddenPhase == "idle" then
        S.hiddenTarget = aim and aim.model or nil
        S.hiddenStatus = aim and "ready" or "idle"
    else
        S.hiddenStatus = S.hiddenPhase
        if not S.hiddenTarget and aim then
            S.hiddenTarget = aim.model
        end
    end
    local lockColor = S.hiddenPhase ~= "idle"
        and Color3.fromRGB(255, 210, 96)
        or (aim and Color3.fromRGB(255, 78, 106) or Color3.fromRGB(235, 235, 240))
    renderAimOverlay(
        cam,
        S.cfg.hiddenFov or 65,
        S.cfg.hiddenFovShow ~= false,
        S.cfg.hiddenSnapline ~= false,
        aim,
        lockColor,
        "hiddenCircle",
        "hiddenLine",
        "hiddenDot"
    )
end

local function stepHiddenCamera()
    if not S.cfg.hiddenAim or S.cfg.hiddenMode ~= "Windup" then
        return
    end
    if S.hiddenPhase ~= "windup" and S.hiddenPhase ~= "dashing" then
        return
    end
    if not isLocalHidden() then
        return
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    local now = os.clock()
    local dt = S.hiddenLastRender > 0 and math.clamp(now - S.hiddenLastRender, 0.001, 0.1) or 0.016
    S.hiddenLastRender = now
    local origin = cam.CFrame.Position
    local look = cam.CFrame.LookVector
    local aim = computeHiddenAim(origin, look, S.hiddenTarget)
    if not aim then
        return
    end
    S.hiddenTarget = aim.model
    S.hiddenAim = aim
    local smooth = math.clamp(tonumber(S.cfg.hiddenSmooth) or 18, 2, 30)
    local alpha = smooth >= 30 and 1 or (1 - math.exp(-smooth * dt))
    pcall(function()
        cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, aim.aimPos), alpha)
    end)
    if S.hiddenPhase == "windup" then
        local root = myRoot()
        if root and aim.flatDir then
            local rPos = root.CFrame.Position
            pcall(function()
                root.CFrame = root.CFrame:Lerp(CFrame.lookAt(rPos, rPos + aim.flatDir), alpha)
            end)
        end
    end
end

-- ── Utility ───────────────────────────────────────────────────────────────────

local function findNearestVault(range)
    local root = myRoot()
    if not root then
        return nil
    end
    local best, bestD = nil, range
    for _, v in ipairs(S.cache.rawVaults or S.cache.vaults or {}) do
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
    local root, hum = myRoot(), myHumanoid()
    if not ch or not root or not hum then
        return false, "no character"
    end
    if
        hum.Health <= 50
        or isActionBusy(ch)
        or ch:GetAttribute("Trapped") == true
        or ch:GetAttribute("Rooted") == true
        or ch:GetAttribute("lock_vault") == true
    then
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
    local guid = makeGuid()
    setCheckAttr("isVaulting", true)
    setCheckAttr("VaultRequestId", guid)
    local sprinting = ch:GetAttribute("Sprinting") == true
    local ok = pcall(function()
        vb:Fire(point, sprinting, guid)
    end)
    task.delay(1.5, function()
        if alive() then
            local ci = ch and ch.Parent and ch:FindFirstChild("CheckInterractable")
            if ci and ci:GetAttribute("VaultRequestId") == guid and ci:GetAttribute("isVaulting") == true then
                pcall(function()
                    ci:SetAttribute("isVaulting", false)
                end)
            end
        end
    end)
    return ok, ok and "vaulting" or "vault failed"
end

local function stepAutoVault(now)
    if not S.cfg.autoVault then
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

local function nearestOf(list)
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
    local p = nearestOf(S.cache.generators or {})
    if not p then
        return false, "no generator found"
    end
    return teleportTo(p.Position, "nearest generator")
end

local function tpExit()
    local p = nearestOf(S.cache.exits or {})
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
    if S.lblHidden then
        local status = S.hiddenStatus or "idle"
        local target = S.hiddenTarget and (" · target " .. tostring(S.hiddenTarget.Name)) or ""
        local last = S.hiddenLast
        if last then
            target = target .. string.format(" · last %s %.1fst", tostring(last.target), last.dist or 0)
        end
        S.lblHidden:set_text(status .. target)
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
    local clone = model:Clone()
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = false
            d.CanCollide = false
            d.Massless = true
        end
    end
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

local function normalizeAssetId(v)
    if type(v) ~= "string" then
        return nil
    end
    if string.match(v, "^%d+$") then
        return "rbxassetid://" .. v
    end
    return v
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
    local animId = normalizeAssetId(folder:GetAttribute("animationid"))
    if not animId or animId == "" then
        return false, "emote has no animation"
    end
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum)
    if not ch or not hum or not animator or hum.Health <= 0 then
        return false, "no character"
    end

    stopEmoteLocal(false)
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
    local song = normalizeAssetId(folder:GetAttribute("Song"))
    if song and song ~= "" and song ~= "rbxassetid://0" then
        local snd = Instance.new("Sound")
        snd.Name = "NSMW_EmoteSound"
        snd.SoundId = song
        snd.Volume = math.clamp((tonumber(LP:GetAttribute("emotevolume")) or 50) / 100, 0.05, 1)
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
        local ksFolder = remoteAt("KillerPerks", "kingscourge")
        local ksStart = ksFolder and ksFolder:FindFirstChild("KingScourgeStart")
        if ksStart then
            conn(ksStart.OnClientEvent:Connect(function(a1, a2, _a3, a4, a5, a6)
                if not alive() or not S.cfg.autoSkill then
                    return
                end
                local ch = LP.Character
                if not ch or a5 ~= ch then
                    return
                end
                if a6 ~= nil then
                    local ci = ch:FindFirstChild("CheckInterractable")
                    if not ci or ci:GetAttribute("RepairRequestId") ~= a6 then
                        return
                    end
                end
                S.scourge = { a1 = a1, a2 = a2, a4 = a4 }
                S.skillLastGoal = nil
            end))
        end
        local ksEnd = ksFolder and ksFolder:FindFirstChild("KingScourgeEnd")
        if ksEnd then
            conn(ksEnd.OnClientEvent:Connect(function(_a1, a2, a3)
                if S.scourge and a3 == LP.Character and S.scourge.a4 == a2 then
                    S.scourge = nil
                end
            end))
        end
    end)
end

-- ── UI ───────────────────────────────────────────────────────────────────────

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

if type(guiLib) == "table" and guiLib.version == 2 and type(guiLib.syncControls) == "function" then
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
        guiLib.syncControls(S.uiChk, S.cfg)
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
        dropdown(
            gEntities,
            "espStyle",
            "ESP Style",
            { "3D Aura", "2D Box", "Both", "Label Only" },
            function()
                clearHighlights()
            end,
            "3D Aura uses Highlight chams (top 30 priority slots) + 3D vault frames without 2D boxes"
        )
        toggle(gEntities, "espKiller", "Killer ESP", function(v)
            if not v then
                for key, e in pairs(S.espEntries) do
                    if e.tag == "killer" then
                        removeEspEntry(key)
                    end
                end
                for key, h in pairs(S.highlights) do
                    pcall(function()
                        h:Destroy()
                    end)
                    S.highlights[key] = nil
                end
            end
        end, "Name, killer type, HP, distance and aura")
        toggle(gEntities, "espKillerAura", "Killer Aura", nil, "Soft Highlight around killer models")
        slider(gEntities, "espAuraOpacity", "Aura Opacity", 0.05, 0.9, 0.05, false, "", nil)
        toggle(gEntities, "espSurvivor", "Survivor ESP", nil, "Name, HP and hooked/downed/carried status")
        toggle(gEntities, "espGenerator", "Generator ESP", nil, "Repair progress and repairing count")
        toggle(gEntities, "espPallet", "Pallet ESP", nil, "Show pallet locations and broken state")
        toggle(gEntities, "espVault", "Window / Vault ESP", nil, "VaultPoint and window tags")
        toggle(gEntities, "espExit", "Exit Lever / Gate ESP", nil, "Exit and ExitPoint lever tags")
        toggle(gEntities, "espHook", "Hook ESP", nil, "HookPoint and Scourge Hook status")
        toggle(gEntities, "espTraps", "BearTrap ESP", nil, "Active Butcher BearTrap models")
        toggle(gEntities, "espItems", "Item / Pumpkin ESP", nil, "World Item and pumpkin tags")
        toggle(gEntities, "espGifts", "Christmas Gift ESP", nil, "Christmas gifts and delivery trees on the map")
        toggle(gEntities, "espTracer", "Tracer Lines", nil, "Line from screen bottom to each entity")
        slider(gEntities, "espMaxDist", "Max ESP Distance", 40, 1500, 10, true, " st", nil)

        local gRadar = espTab:create_group("Radar", "right")
        S.radarHud = buildRadarHud(ui)
        toggle(gRadar, "radarOn", "Show Radar", function()
            stepRadar()
        end, "Circular tactical radar using camera heading")
        slider(gRadar, "radarRange", "Range", 40, 400, 10, true, " st", nil)
        slider(gRadar, "radarZoom", "Scale", 65, 150, 5, true, "%", function()
            applyRadarLayout()
        end)
        slider(gRadar, "radarOpacity", "Opacity", 20, 100, 5, true, "%", function()
            applyRadarLayout()
        end)
        toggle(gRadar, "radarLock", "Lock Position", function()
            applyRadarLayout()
        end, "Drag the radar header to reposition")
        button(gRadar, "Radar Position", "Reset", function()
            if S.radarHud then
                S.radarHud:reset()
                S.radarLayoutKey = nil
                applyRadarLayout()
            end
            return true, "radar position reset"
        end)

        local gGenHud = espTab:create_group("Generator HUD", "right")
        S.genHud = buildGenHud(ui)
        local hudAccents = ui:accent_names()
        table.insert(hudAccents, 1, "Theme")
        if table.find(hudAccents, S.cfg.hudAccent) == nil then
            S.cfg.hudAccent = "Theme"
        end
        toggle(gGenHud, "genTracker", "Show Generator HUD", function()
            stepTracker()
        end, "Draggable tactical HUD reading RepairProgress, PlayersRepairingCount and Regressing")
        dropdown(gGenHud, "hudMode", "Layout", { "Minimal", "Compact", "Detailed" }, function()
            applyHudLayout()
        end, "Header only, compact bars, or full tactical readout")
        toggle(gGenHud, "hudShowDist", "Show Distances", nil, "Display distance next to each generator")
        slider(gGenHud, "hudZoom", "Scale", 65, 150, 5, true, "%", function()
            applyHudLayout()
        end)
        slider(gGenHud, "hudOpacity", "Opacity", 20, 100, 5, true, "%", function()
            applyHudLayout()
        end)
        dropdown(gGenHud, "hudAccent", "Accent", hudAccents, function()
            applyHudLayout()
        end)
        toggle(gGenHud, "hudLock", "Lock Position", function()
            applyHudLayout()
        end, "Drag the HUD header to reposition")
        button(gGenHud, "HUD Position", "Reset", function()
            if S.genHud then
                S.genHud:reset()
                S.hudLayoutKey = nil
                applyHudLayout()
            end
            return true, "HUD position reset"
        end)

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
            text = "Watches SkillCheckPromptGui (Gen, Heal, and King Scourge multi-checks) and taps your kb_skillcheck key inside the 102–116° success window. Falls back to remote only when native input is unavailable.",
        })

        local gParry = survivorTab:create_group("Parry / Block", "left")
        toggle(gParry, "autoParry", "Auto Parry / Block", nil, "Only fires while killer is near and threatening")
        dropdown(
            gParry,
            "parryMode",
            "Item Mode",
            parryModeList,
            nil,
            "Auto follows your equipped item (Dagger, Shield, Twist of Fate, Holy Water, Shadow Clone)"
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
        end, "Starts self-recover when downed at or below HP threshold")
        slider(gHeal, "healThreshold", "Heal Below HP", 10, 50, 5, true, " HP", nil)
        toggle(gHeal, "autoUnhook", "Auto Unhook Teammate", nil, "Finds a hooked survivor and nearby HookPoint")
        slider(gHeal, "unhookRange", "Unhook Range", 4, 30, 1, true, " st", nil)
        toggle(gHeal, "selfUnhook", "Auto Self Unhook", nil, "Pulse-holds your action key during Hook Phase 1")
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
        gEsp:create_label(nil, {
            title = "Tip",
            text = "Generator HUD and ESP toggles live under ESP & Radar > Generator HUD.",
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
        dropdown(
            gSpear,
            "spearPart",
            "Aim Part",
            { "Head", "Body" },
            nil,
            "Head aims at the survivor's Head; Body aims at upper torso (falls back if wall-blocked)"
        )
        slider(gSpear, "spearFov", "Aim FOV", 5, 180, 1, true, "°", nil)
        slider(gSpear, "spearRange", "Max Range", 20, 400, 5, true, " st", nil)
        slider(gSpear, "spearLead", "Target Lead", 0, 2, 0.05, false, "x", nil)
        slider(gSpear, "spearSmooth", "Camera Smooth", 2, 30, 1, true, "", nil)
        toggle(gSpear, "spearFovShow", "Show FOV Circle", nil, "Draws the aim FOV circle in the center of the screen")
        toggle(gSpear, "spearSnapline", "Lock Snapline & Dot", nil, "Shows predicted hit point and snapline on the locked survivor")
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

        local gHidden = killerTab:create_group("Hidden Mark Aim", "right")
        toggle(gHidden, "hiddenAim", "Hidden Mark Aim", function(v)
            if not v then
                stopHiddenAim()
            end
        end, "Locks camera and dash yaw onto the target survivor when Hidden uses Mark (M2)")
        dropdown(
            gHidden,
            "hiddenMode",
            "Lock Timing",
            { "Windup", "Snap" },
            nil,
            "Windup tracks smoothly from preparem2 through dash; Snap leaves camera free until dash launches"
        )
        slider(gHidden, "hiddenFov", "Aim FOV", 5, 180, 1, true, "°", nil)
        slider(gHidden, "hiddenRange", "Max Range", 15, 80, 1, true, " st", nil)
        slider(gHidden, "hiddenLead", "Target Lead", 0, 2, 0.05, false, "x", nil)
        slider(gHidden, "hiddenSmooth", "Camera Smooth", 2, 30, 1, true, "", nil)
        toggle(gHidden, "hiddenWallCheck", "Wall Check", nil, "Skips targets blocked by solid obstacles along the dash path")
        toggle(gHidden, "hiddenFovShow", "Show FOV Circle", nil, "Draws the Mark aim FOV circle in the center of the screen")
        toggle(gHidden, "hiddenSnapline", "Lock Snapline & Dot", nil, "Shows predicted dash target point and snapline")
        S.lblHidden = gHidden:create_label(nil, { title = "Mark State", text = "idle" })
        gHidden:create_label(nil, {
            title = "How it works",
            text = "Watches preparem2 + M2StartAC + M2 + m2HitVM. Hidden Mark dashes 41 st over 0.4s in HumanoidRootPart LookVector. Only active while you are Hidden.",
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
        toggle(gLight, "noVignette", "No Vignette / Blood", function()
            applyGuiHide()
        end, "Disables effects.vignette, Killerblood, and Survivor vignette/blood frames")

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
        toggle(gComfort, "noEpilepsy", "Enable Epilepsy Protection", function()
            applyComfortOptions()
        end, "Remotes.Options.changeoption epilepsymode=true")
    end

    -- Utility
    do
        local gMove = utilityTab:create_group("Movement", "left")
        toggle(gMove, "speedOn", "Speed Boost", function(v)
            if not v then
                applySpeed()
            end
        end, "Overrides Humanoid.WalkSpeed")
        slider(gMove, "speedVal", "WalkSpeed", 8, 80, 1, true, "", function()
            applySpeed()
        end)
        toggle(gMove, "noCollide", "No Collision", function()
            stepNoCollide()
        end, "Passes through players & killer without falling through map floors")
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
                applyHudLayout()
                applyRadarLayout()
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
            applyHudLayout()
            applyRadarLayout()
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
            "All emotes from ReplicatedStorage.Emotes (including unowned)"
        )
        toggle(gEmote, "emoteLoop", "Loop Emote", nil, "Repeat animation until stopped or another action starts")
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
            text = "Plays animations directly on your character's Animator using animationid (visible to nearby players). Song audio and props attach locally; EmoteHandler is server-validated so Play does not fire the server remote.",
        })
        gNote:create_label(nil, {
            title = "Note",
            text = "Local emotes automatically stop when hooked, carried, knocked, ragdolled, or starting an action.",
        })
    end

    ui:create_settings({
        version = S.version,
        description = "Violence District hub: tagged ESP, radar, generator tracker, survivor skill-check and rescue helpers, killer attack assist, visual comfort and utility.",
        notes = "Native input helpers are used first for skill checks and self-unhook. Remote signatures were reversed from the client; server validation is not guaranteed. DWYOR — automation and client teleports carry account risk.",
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
        applyHudLayout()
        applyRadarLayout()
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
    pcall(stepTracker)
    pcall(stepSkill, now)
    pcall(stepHolds)
    pcall(stepAutoParry, now)
    pcall(stepAutoHeal, now)
    pcall(stepAutoUnhook, now)
    pcall(stepAutoExit, now)
    pcall(stepAttackAssist, now)
    pcall(stepSpearAim, now)
    pcall(stepHiddenAim, now)
    pcall(stepAutoVault, now)
    pcall(stepEmoteGuard)
    pcall(applySpeed)
    pcall(applyFov)
    if now - S.lastSlow >= 0.4 then
        S.lastSlow = now
        pcall(stepNoCollide)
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
    pcall(function()
        RunService:UnbindFromRenderStep(S.renderBind)
    end)
    pcall(stopSpearAim)
    pcall(stopHiddenAim)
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
    S.cfg.genTracker = false
    S.cfg.radarOn = false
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
RunService:BindToRenderStep(S.renderBind, Enum.RenderPriority.Camera.Value + 2, function()
    if not alive() then
        return
    end
    pcall(stepHiddenCamera)
    pcall(stepEsp)
    pcall(stepRadar)
end)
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
    stopHiddenAim = stopHiddenAim,
}
S.api = api
print("[nsmw/violencedistrict] hub ready " .. S.version .. " (generation " .. tostring(S.gen) .. ")")
return { version = S.version, unload = S.unload }
