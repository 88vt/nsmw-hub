-- NSMW · Snipe For Animals (Legit Pure-Input Macro — Zero Remotes, PC & Mobile)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local PathfindingService = game:GetService("PathfindingService")
local TeleportService = game:GetService("TeleportService")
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
local prevGen = (env.NSMW_SNIPE and env.NSMW_SNIPE.gen) or 0
if env.NSMW_SNIPE and type(env.NSMW_SNIPE.unload) == "function" then
    pcall(env.NSMW_SNIPE.unload)
end

local VIM = nil
pcall(function()
    VIM = game:GetService("VirtualInputManager")
end)

local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local Shared = ReplicatedStorage:FindFirstChild("Shared")

local function remote(name)
    return Remotes and Remotes:FindFirstChild(name) or nil
end

local function safeReq(parent, name)
    local m = parent and parent:FindFirstChild(name)
    if not m then
        return nil
    end
    local ok, mod = pcall(require, m)
    return ok and mod or nil
end

local scopeReach = safeReq(Shared, "ScopeReach")
local gunVisuals = safeReq(Shared, "GunVisuals")
local gunShop = safeReq(Shared, "GunShop")
local farmMod = safeReq(Shared, "Farm")
local afkMod = safeReq(Shared, "AfkStation")
local eggsMod = safeReq(Shared, "Eggs")
local herdMod = safeReq(Shared, "Herd")
local formatMod = safeReq(Shared, "Format")

local scopeSens = (gunVisuals and gunVisuals.Scope and tonumber(gunVisuals.Scope.Sensitivity)) or 0.22
local touchSens = (gunVisuals and gunVisuals.Scope and tonumber(gunVisuals.Scope.TouchSensitivity)) or 0.30

local state = {
    version = "snipeanimals-3.0",
    gen = prevGen + 1,
    dead = false,
    conns = {},
    uiChk = {},
    kills = 0,
    shotsClicked = 0,
    boostClicks = 0,
    flyersShot = 0,
    rareInterrupted = 0,
    refused = 0,
    sessionStart = os.clock(),
    clickedTaps = setmetatable({}, { __mode = "k" }),
    shotLock = {},
    nextShotAt = 0,
    nextTapAt = 0,
    nextScopeTryAt = 0,
    nextSkipClickAt = 0,
    nextEquipAt = 0,
    equipBusy = false,
    rareReadyAt = 0,
    aimTarget = nil,
    aimOffset = Vector3.zero,
    aimLockedSince = 0,
    aimRemX = 0,
    aimRemY = 0,
    lastFlyerTarget = nil,
    lastFlyerPos = nil,
    flyerVel = Vector3.zero,
    lastAimPos = nil,
    aimVel = Vector3.zero,
    riftTargets = {},
    lastRiftScanAt = 0,
    discHeld = false,
    discX = 0,
    discY = 0,
    discUsedTouch = false,
    flameHeld = false,
    flamePressedAt = 0,
    flameX = 0,
    flameY = 0,
    camTurnKey = nil,
    riftCollecting = false,
    riftSpikeTarget = nil,
    activeSpike = nil,
    spikeSkipUntil = {},
    spikeMeltSince = 0,
    spikeMeltName = nil,
    spikeMeltPress = 0,
    lockHighlight = nil,
    render3dOff = false,
    startMoney = tonumber(lp:GetAttribute("Money")) or 0,
    inRangeCount = 0,
    totalHerdCount = 0,
    lastTargetName = "-",
    targetLog = {},
    lastUpgradeAlert = "",
    nextPopupBuyAt = 0,
    pathFolder = nil,
    cyclePhase = "Snipe",
    cycleSwitchAt = 0,
    rareActive = false,
    walking = false,
    walkStatus = "Idle",
    hud = nil,
    scopeMod = nil,
    shotCutsceneMod = nil,
    espGui = nil,
    espEntries = {},
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    fovOrig = nil,
    window = nil,
    unload = nil,
    cfg = {
        hudOn = true,
        autoCycle = false,
        schedulePaused = false,
        preferAdminAfk = true,
        showWalkPath = true,
        rareInterrupt = true,
        rareMinRank = 6,
        snipeDur = 45,
        snipeUnit = "Seconds", -- "Seconds" | "Minutes" | "Hours"
        trainDur = 35,
        trainUnit = "Seconds", -- "Seconds" | "Minutes" | "Hours"
        autoAfkBoost = false,
        boostDelay = 0.28,
        autoEquipBest = false,
        equipEvery = 30,
        autoBuyPopup = false,
        autoTreasure = true,
        chestMeleeRange = 9,
        chestClickDelay = 0.20,
        espChest = true,
        autoRift = true,
        autoRiftMine = true,
        autoRiftCollect = true,
        riftCollectPct = 98,
        autoRiftDisc = true,
        espRift = true,
        riftAlert = true,
        snipeMacro = false,
        includeFlyers = true,
        autoSkipCutscene = true,
        macroMode = "Smooth Aim + Fire", -- "Smooth Aim + Fire" | "Triggerbot Only"
        autoScope = true,
        snipeMode = "Best", -- "Best" | "Rarest" | "Farthest"
        minRarity = "Any", -- "Any" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"
        mutatedOnly = false,
        minStage = 1,
        aimSmooth = 0.24,
        aimLead = 0.08,
        shotInterval = 0.50,
        humanize = true,
        inputPlatform = "Auto", -- "Auto" | "PC (Mouse)" | "Mobile (Touch)"
        upgradeAlerts = true,
        rareSpawnAlert = true,
        espAnimals = false,
        espInRangeOnly = true,
        espRareOnly = false,
        espWorldEvents = true,
        autoFreeChest = true,
        targetHighlight = true,
        afkLowPower = false,
        noFog = false,
        fullbright = false,
        fovOn = false,
        fovVal = 85,
        antiAfk = true,
    },
}
env.NSMW_SNIPE = state
local myGen = state.gen
local syncUiFromCfg

local function alive()
    return not state.dead and state.gen == myGen
end

local function say(msg, kind)
    local out = "[nsmw/snipeanimals] " .. tostring(msg)
    if kind == "warn" then
        warn(out)
    else
        print(out)
    end
end

local function conn(c)
    if c then
        state.conns[#state.conns + 1] = c
    end
    return c
end

local function fmtNum(n)
    n = tonumber(n) or 0
    if formatMod and type(formatMod.short) == "function" then
        local ok, s = pcall(formatMod.short, n)
        if ok and type(s) == "string" then
            return s
        end
    end
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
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

local function isMobilePlatform()
    local pref = state.cfg.inputPlatform
    if pref == "Mobile (Touch)" then
        return true
    elseif pref == "PC (Mouse)" then
        return false
    end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function isUserPressingMove()
    if UserInputService:GetFocusedTextBox() ~= nil then return false end
    return UserInputService:IsKeyDown(Enum.KeyCode.W)
        or UserInputService:IsKeyDown(Enum.KeyCode.A)
        or UserInputService:IsKeyDown(Enum.KeyCode.S)
        or UserInputService:IsKeyDown(Enum.KeyCode.D)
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

local unitMult = { Seconds = 1, Minutes = 60, Hours = 3600 }
local function durationSeconds(val, unit)
    return math.max(10, (tonumber(val) or 30) * (unitMult[unit] or 1))
end

local rarityFallback = { Any = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 8 }
local function minRarityRank()
    local key = state.cfg.minRarity or "Any"
    if key == "Any" then return 0 end
    if eggsMod and type(eggsMod.TierRank) == "table" and eggsMod.TierRank[key] then
        return tonumber(eggsMod.TierRank[key]) or 0
    end
    return rarityFallback[key] or 0
end

local function pushTargetLog(entry)
    table.insert(state.targetLog, 1, tostring(entry))
    while #state.targetLog > 4 do
        table.remove(state.targetLog)
    end
end

local function clearWalkPath()
    if state.pathFolder then
        pcall(function() state.pathFolder:Destroy() end)
        state.pathFolder = nil
    end
end

local function drawWalkPath(waypoints)
    clearWalkPath()
    if not state.cfg.showWalkPath or type(waypoints) ~= "table" or #waypoints == 0 then
        return
    end
    local f = Instance.new("Folder")
    f.Name = "NSMW_WalkPath"
    f.Parent = workspace
    state.pathFolder = f
    local prev = nil
    for i, wp in ipairs(waypoints) do
        local pos = wp.Position
        if typeof(pos) == "Vector3" then
            local dot = Instance.new("Part")
            dot.Anchored = true
            dot.CanCollide = false
            dot.CanQuery = false
            dot.CanTouch = false
            dot.CastShadow = false
            dot.Shape = Enum.PartType.Ball
            dot.Material = Enum.Material.Neon
            dot.Color = i == #waypoints and Color3.fromRGB(255, 225, 80) or Color3.fromRGB(90, 235, 255)
            dot.Size = Vector3.new(0.65, 0.65, 0.65)
            dot.Position = pos + Vector3.new(0, 0.5, 0)
            dot.Parent = f
            if prev then
                local dist = (pos - prev).Magnitude
                if dist > 0.2 then
                    local seg = Instance.new("Part")
                    seg.Anchored = true
                    seg.CanCollide = false
                    seg.CanQuery = false
                    seg.CanTouch = false
                    seg.CastShadow = false
                    seg.Material = Enum.Material.Neon
                    seg.Color = Color3.fromRGB(90, 235, 255)
                    seg.Transparency = 0.35
                    seg.Size = Vector3.new(0.18, 0.12, dist)
                    seg.CFrame = CFrame.lookAt((prev + pos) * 0.5 + Vector3.new(0, 0.45, 0), pos + Vector3.new(0, 0.45, 0))
                    seg.Parent = f
                end
            end
            prev = pos
        end
    end
end

local function animalMeta(name)
    local stage, tier, rank = 1, "Common", 1
    if eggsMod then
        if type(eggsMod.stageOf) == "function" then
            local ok, v = pcall(eggsMod.stageOf, name)
            if ok and type(v) == "number" then stage = v end
        end
        if type(eggsMod.tierOf) == "function" then
            local ok, v = pcall(eggsMod.tierOf, name)
            if ok and v ~= nil then tier = tostring(v) end
        end
        if type(eggsMod.TierRank) == "table" and eggsMod.TierRank[tier] then
            rank = tonumber(eggsMod.TierRank[tier]) or 1
        end
    end
    return stage, tier, rank
end

local function isScopeReadyToFire()
    local mod = state.scopeMod
    if mod and type(mod.zoomState) == "function" then
        local ok, z, target = pcall(mod.zoomState)
        if ok and type(z) == "number" and type(target) == "number" and target > 1.05 then
            return z >= (1 + (target - 1) * 0.72)
        end
    end
    return true
end

local function updateLockHighlight(targetModel)
    if not state.cfg.targetHighlight or not targetModel or not targetModel.Parent then
        if state.lockHighlight then
            pcall(function() state.lockHighlight:Destroy() end)
            state.lockHighlight = nil
        end
        return
    end
    if not (state.lockHighlight and state.lockHighlight.Parent) then
        local hl = Instance.new("Highlight")
        hl.Name = "NSMW_TargetLock"
        hl.FillColor = Color3.fromRGB(255, 210, 60)
        hl.FillTransparency = 0.65
        hl.OutlineColor = Color3.fromRGB(255, 245, 140)
        hl.OutlineTransparency = 0.05
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = workspace
        state.lockHighlight = hl
    end
    if state.lockHighlight.Adornee ~= targetModel then
        state.lockHighlight.Adornee = targetModel
    end
end

local function set3dRender(off)
    local want = off == true
    if state.render3dOff == want then return end
    state.render3dOff = want
    pcall(RunService.Set3dRenderingEnabled, RunService, not want)
end
local function isShotCutscenePlaying()
    if state.shotCutsceneMod == nil then
        local ps = lp:FindFirstChild("PlayerScripts")
        local cl = ps and ps:FindFirstChild("Client")
        state.shotCutsceneMod = (cl and safeReq(cl, "ShotCutscene")) or false
    end
    local mod = state.shotCutsceneMod
    if mod and type(mod.isPlaying) == "function" then
        local ok, res = pcall(mod.isPlaying)
        return ok and res == true
    end
    return false
end

local function isScopeInScene()
    local mod = state.scopeMod
    if mod and type(mod.inScene) == "function" then
        local ok, res = pcall(mod.inScene)
        return ok and res == true
    end
    return false
end

local function isScopeActive()
    if state.scopeMod == nil then
        local ps = lp:FindFirstChild("PlayerScripts")
        local cl = ps and ps:FindFirstChild("Client")
        state.scopeMod = (cl and safeReq(cl, "Scope")) or false
    end
    local mod = state.scopeMod
    if mod and type(mod.isActive) == "function" then
        local ok, on = pcall(mod.isActive)
        if ok then
            return on == true
        end
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local sg = pg and pg:FindFirstChild("Scope")
    return sg ~= nil and sg:IsA("ScreenGui") and sg.Enabled == true
end

-- =========================================================================
-- Pure Input Helpers (VirtualInputManager — Zero Remotes, Zero firesignal)
-- =========================================================================

local function buttonPointWithJitter(guiObj)
    local pos = guiObj.AbsolutePosition
    local sz = guiObj.AbsoluteSize
    local inset = GuiService:GetGuiInset()
    local jx, jy = 0, 0
    if state.cfg.humanize then
        jx = (math.random() * 2 - 1) * math.min(12, sz.X * 0.22)
        jy = (math.random() * 2 - 1) * math.min(12, sz.Y * 0.22)
    end
    return math.floor(pos.X + sz.X * 0.5 + inset.X + jx), math.floor(pos.Y + sz.Y * 0.5 + inset.Y + jy)
end

local function screenCenterPoint()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local inset = GuiService:GetGuiInset()
    return math.floor(vp.X * 0.5 + inset.X), math.floor(vp.Y * 0.5 + inset.Y)
end

local function findMobileShootButton()
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local scopeGui = pg and pg:FindFirstChild("Scope")
    if not (scopeGui and scopeGui:IsA("ScreenGui") and scopeGui.Enabled) then
        return nil
    end
    for _, d in ipairs(scopeGui:GetDescendants()) do
        if d:IsA("GuiButton") and d.Visible then
            local n = d.Name:lower()
            if n:find("shoot") or n:find("fire") then
                return d
            end
        end
    end
    return nil
end

local function sendScreenTap(x, y, buttonIdx, touchId)
    if not VIM then
        return false
    end
    local holdDur = state.cfg.humanize and (0.025 + math.random() * 0.025) or 0.025
    if isMobilePlatform() then
        local tid = touchId or 91
        local ok = pcall(VIM.SendTouchEvent, VIM, tid, 0, x, y)
        if ok then
            task.delay(holdDur, function()
                if VIM then
                    pcall(VIM.SendTouchEvent, VIM, tid, 2, x, y)
                end
            end)
        end
        return ok
    end
    local btn = buttonIdx or 0
    pcall(VIM.SendMouseMoveEvent, VIM, x, y, game)
    local ok = pcall(VIM.SendMouseButtonEvent, VIM, x, y, btn, true, game, 1)
    if ok then
        task.delay(holdDur, function()
            if VIM then
                pcall(VIM.SendMouseButtonEvent, VIM, x, y, btn, false, game, 1)
            end
        end)
    end
    return ok
end

local function sendShootInput()
    local holdDur = state.cfg.humanize and (0.028 + math.random() * 0.025) or 0.03
    if isMobilePlatform() then
        local btn = findMobileShootButton()
        if btn then
            local x, y = buttonPointWithJitter(btn)
            return sendScreenTap(x, y, 0, 92)
        end
        local cx, cy = screenCenterPoint()
        return sendScreenTap(cx, cy, 0, 92)
    end
    -- PC: use native mouse1press/release (works reliably when Scope locks cursor to center)
    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        local ok = pcall(mouse1press)
        if ok then
            task.delay(holdDur, function()
                pcall(mouse1release)
            end)
        end
        return ok
    end
    local cx, cy = screenCenterPoint()
    return sendScreenTap(cx, cy, 0, 92)
end

local function leaveScopeMacro()
    if not isScopeActive() then
        return true
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local huntGui = pg and pg:FindFirstChild("Hunt")
    local leaveBtn = huntGui and huntGui:FindFirstChild("Leave", true)
    if leaveBtn and leaveBtn:IsA("GuiButton") and leaveBtn.Visible then
        local x, y = buttonPointWithJitter(leaveBtn)
        sendScreenTap(x, y, 0, 93)
        task.wait(0.35)
        return not isScopeActive()
    end
    return false
end

local function nudgeScopeAim(dxPx, dyPx)
    if isMobilePlatform() or type(mousemoverel) ~= "function" then
        if not VIM then return end
        local cx, cy = screenCenterPoint()
        local tx = math.floor(cx + math.clamp(dxPx, -60, 60))
        local ty = math.floor(cy + math.clamp(dyPx, -60, 60))
        pcall(VIM.SendTouchEvent, VIM, 94, 0, cx, cy)
        pcall(VIM.SendTouchEvent, VIM, 94, 1, tx, ty)
        pcall(VIM.SendTouchEvent, VIM, 94, 2, tx, ty)
        return
    end
    -- Accumulate fractional pixels so tiny smooth deltas never stall
    state.aimRemX += dxPx
    state.aimRemY += dyPx
    local ix = math.modf(state.aimRemX)
    local iy = math.modf(state.aimRemY)
    if ix ~= 0 or iy ~= 0 then
        state.aimRemX -= ix
        state.aimRemY -= iy
        pcall(mousemoverel, ix, iy)
    end
end

local skipGuiNames = { "ScopeShotScene", "HatchSummary", "SleighIntroHud", "SleighEndingHud", "BoostIntro" }

local function trySkipCutsceneMacro()
    if not state.cfg.autoSkipCutscene or UserInputService:GetFocusedTextBox() ~= nil then
        return false
    end
    local now = os.clock()
    if now < state.nextSkipClickAt then
        return false
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, gName in ipairs(skipGuiNames) do
            local g = pg:FindFirstChild(gName)
            if g and g:IsA("ScreenGui") and g.Enabled then
                for _, d in ipairs(g:GetDescendants()) do
                    if d:IsA("GuiButton") and d.Visible then
                        local lbl = d:FindFirstChildWhichIsA("TextLabel", true)
                        local txt = ((d:IsA("TextButton") and d.Text or "") .. " " .. (lbl and lbl.Text or "") .. " " .. d.Name):lower()
                        if gName == "ScopeShotScene" or txt:find("skip") or txt:find("close") or txt:find("ok") or txt:find("continue") or txt:find("done") then
                            state.nextSkipClickAt = now + (state.cfg.humanize and (0.38 + math.random() * 0.22) or 0.35)
                            local sx, sy = buttonPointWithJitter(d)
                            sendScreenTap(sx, sy, 0, 96)
                            return true
                        end
                    end
                end
            end
        end
    end
    if isShotCutscenePlaying() or isScopeInScene() then
        state.nextSkipClickAt = now + (state.cfg.humanize and (0.28 + math.random() * 0.16) or 0.25)
        -- ShotCutscene.ContinueKeys accepts Space / Return natively on PC & Mobile
        if VIM then
            pcall(VIM.SendKeyEvent, VIM, true, Enum.KeyCode.Space, false, game)
            task.delay(0.03, function()
                if VIM then pcall(VIM.SendKeyEvent, VIM, false, Enum.KeyCode.Space, false, game) end
            end)
        end
        sendShootInput()
        return true
    end
    return false
end

-- =========================================================================
-- Read-Only Telemetry Listeners (HerdKill / HerdRefused / SpawnAnnounce)
-- =========================================================================

do
    local hk = remote("HerdKill")
    if hk and hk:IsA("RemoteEvent") then
        conn(hk.OnClientEvent:Connect(function(hid, shooterId, _, scale, mut, mystery, _, _, _, seen)
            if not alive() or shooterId ~= lp.UserId then
                return
            end
            state.kills += 1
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
            local pad = state.cfg.humanize and (0.18 + math.random() * 0.25) or 0.15
            state.nextShotAt = math.max(state.nextShotAt, os.clock() + kl + pad)
        end))
    end

    local hr = remote("HerdRefused")
    if hr and hr:IsA("RemoteEvent") then
        conn(hr.OnClientEvent:Connect(function(hid)
            if not alive() then
                return
            end
            state.refused += 1
            if hid ~= nil then
                state.shotLock[hid] = nil
            end
            state.nextShotAt = math.max(state.nextShotAt, os.clock() + 2.5 + math.random() * 0.8)
        end))
    end
end

-- =========================================================================
-- Auto Click x2 AFK Boost (Pure Input Macro — PC & Mobile)
-- =========================================================================

local function clickAfkTapMacro(tap)
    if not alive() or not state.cfg.autoAfkBoost or not tap or tap.Name ~= "Tap" or state.clickedTaps[tap] then
        return
    end
    state.clickedTaps[tap] = true
    task.spawn(function()
        local baseDelay = math.max(0.15, tonumber(state.cfg.boostDelay) or 0.28)
        local jitter = state.cfg.humanize and (math.random(-40, 140) * 0.001) or 0
        task.wait(math.max(0.12, baseDelay + jitter))
        if not alive() or not state.cfg.autoAfkBoost or not tap.Parent then
            return
        end
        if UserInputService:GetFocusedTextBox() ~= nil then
            state.clickedTaps[tap] = nil
            return
        end
        local btn = tap:IsA("GuiButton") and tap or tap:FindFirstChildWhichIsA("GuiButton", true)
        if not (btn and btn.Parent and btn.Visible) then
            return
        end
        local waitRem = (state.nextTapAt or 0) - os.clock()
        if waitRem > 0 then
            task.wait(waitRem)
            if not alive() or not state.cfg.autoAfkBoost or not tap.Parent or not btn.Parent then
                return
            end
        end
        local cx, cy = buttonPointWithJitter(btn)
        if sendScreenTap(cx, cy, 0, 91) then
            local cd = state.cfg.humanize and (0.50 + math.random() * 0.35) or 0.45
            state.nextTapAt = os.clock() + cd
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
            clickAfkTapMacro(ch)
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
                clickAfkTapMacro(ch)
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

-- =========================================================================
-- Snipe Macro (Smooth Aim + Pure Input Click / Triggerbot — Zero Remotes)
-- =========================================================================

local function hasClearShot(targetModel, targetPos)
    local cam = workspace.CurrentCamera
    if not cam then return true end
    local origin = cam.CFrame.Position
    local delta = targetPos - origin
    local dist = delta.Magnitude
    if dist < 2 then return true end

    -- Skip targets outside the forward scope cone (prevents twisting into side walls)
    local flatDir = Vector3.new(delta.X, 0, delta.Z)
    if flatDir.Magnitude > 1 then
        local fwd = cam.CFrame.LookVector
        local flatFwd = Vector3.new(fwd.X, 0, fwd.Z)
        if flatFwd.Magnitude > 0.1 then
            local dot = math.clamp(flatDir.Unit:Dot(flatFwd.Unit), -1, 1)
            if math.deg(math.acos(dot)) > 62 then
                return false
            end
        end
    end

    -- Raycast Line-of-Sight check (ignore character, HerdView, ReachWall, non-collidable parts)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {}
    if lp.Character then ignore[#ignore + 1] = lp.Character end
    local hv = workspace:FindFirstChild("HerdView")
    if hv then ignore[#ignore + 1] = hv end
    local rw = workspace:FindFirstChild("ReachWall")
    if rw then ignore[#ignore + 1] = rw end
    if targetModel then ignore[#ignore + 1] = targetModel end
    params.FilterDescendantsInstances = ignore
    params.IgnoreWater = true

    local hit = workspace:Raycast(origin, delta.Unit * math.max(1, dist - 2), params)
    if hit and hit.Instance and hit.Instance.CanCollide and hit.Instance.Transparency < 0.85 then
        return false
    end
    return true
end

local function pickHerdTarget()
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then
        state.inRangeCount, state.totalHerdCount = 0, 0
        return nil
    end
    local now = os.clock()
    local lockDur = (herdMod and tonumber(herdMod.KillLock)) or 4.0
    local best, bestScore, bestPart, bestInfo = nil, -1, nil, nil
    local total, inRange = 0, 0

    for _, m in ipairs(hv:GetChildren()) do
        total += 1
        local hid, p = m:GetAttribute("HerdId"), partOf(m)
        if hid ~= nil and p and canShootZ(p.Position.Z) then
            inRange += 1
            local lockedAt = state.shotLock[hid]
            if (not lockedAt or (now - lockedAt) >= lockDur) and hasClearShot(m, p.Position) then
                local stage, tier, rank = animalMeta(m.Name)
                local mut = m:GetAttribute("Mutation")
                local passMut = (not state.cfg.mutatedOnly) or (type(mut) == "string" and mut ~= "")
                if stage >= state.cfg.minStage and rank >= minRarityRank() and passMut then
                    local dist = math.abs(p.Position.Z)
                    local stud = tonumber(m:GetAttribute("Stud")) or 1
                    local mode = state.cfg.snipeMode
                    local score = mode == "Rarest" and (rank * 10000 + stage * 500 + dist)
                        or mode == "Farthest" and (dist * 10 + stage * 100 + rank * 50)
                        or (stage * 5000 + rank * 1200 + dist + stud * 50)
                    if score > bestScore then
                        best, bestScore, bestPart, bestInfo = m, score, p, { stage = stage, tier = tier, rank = rank }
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
    return best, bestPart, bestInfo
end

local function findCrosshairAnimal()
    local cam = workspace.CurrentCamera
    local hv = workspace:FindFirstChild("HerdView")
    if not cam or not hv then
        return nil
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { hv }
    local res = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 2000, params)
    if not (res and res.Instance) then
        return nil
    end
    local cur = res.Instance
    while cur and cur.Parent ~= hv do
        cur = cur.Parent
    end
    if not cur then
        return nil
    end
    local hid = cur:GetAttribute("HerdId")
    local p = partOf(cur)
    if hid == nil or not p or not canShootZ(p.Position.Z) then
        return nil
    end
    local stage, tier, rank = animalMeta(cur.Name)
    if stage < state.cfg.minStage then
        return nil
    end
    local lockDur = (herdMod and tonumber(herdMod.KillLock)) or 4.0
    local lockedAt = state.shotLock[hid]
    if lockedAt and (os.clock() - lockedAt) < lockDur then
        return nil
    end
    return cur, p, { stage = stage, tier = tier, rank = rank }
end

local function pickFlyerTarget()
    if not state.cfg.includeFlyers then
        return nil
    end
    local r = myRoot()
    local origin = r and r.Position or Vector3.zero
    local bestPart, bestDist = nil, math.huge
    for _, part in ipairs(CollectionService:GetTagged("ShotTarget")) do
        if part and part.Parent and part:IsA("BasePart") and canShootZ(part.Position.Z) and hasClearShot(part, part.Position) then
            local d = (part.Position - origin).Magnitude
            if d < bestDist then
                bestPart, bestDist = part, d
            end
        end
    end
    return bestPart
end

local function findRareInRange()
    local hv = workspace:FindFirstChild("HerdView")
    if not hv then return nil end
    local now = os.clock()
    local lockDur = (herdMod and tonumber(herdMod.KillLock)) or 4.0
    local bestM, bestRank = nil, -1
    for _, m in ipairs(hv:GetChildren()) do
        local hid, p = m:GetAttribute("HerdId"), partOf(m)
        if hid ~= nil and p and canShootZ(p.Position.Z) then
            local lockAt = state.shotLock[hid]
            if not lockAt or (now - lockAt) >= lockDur then
                local _, _, rank = animalMeta(m.Name)
                if rank >= state.cfg.rareMinRank and rank > bestRank then
                    bestM, bestRank = m, rank
                end
            end
        end
    end
    return bestM, bestRank
end

local function nextReadyUpgrade()
    local money = tonumber(lp:GetAttribute("Money")) or 0
    if gunShop and type(gunShop.Guns) == "table" then
        local okO, owned = pcall(gunShop.owned, lp)
        owned = (okO and type(owned) == "table") and owned or {}
        for _, g in ipairs(gunShop.Guns) do
            if type(g) == "table" and type(g.Id) == "number" and not owned[g.Id] then
                local okP, price = pcall(gunShop.price, lp, g)
                if okP and type(price) == "number" and price > 0 and money >= price then
                    return "Gun #" .. tostring(g.Id)
                end
            end
        end
    end
    if farmMod and type(farmMod.Prices) == "table" then
        local cost = farmMod.Prices[(tonumber(lp:GetAttribute("FarmLevel")) or 1) + 1]
        if type(cost) == "number" and money >= cost then
            return "Farm Lv" .. tostring((tonumber(lp:GetAttribute("FarmLevel")) or 1) + 1)
        end
    end
    if afkMod then
        local lvl = tonumber(lp:GetAttribute("AfkTargetLevel")) or 1
        local nxt = nil
        if type(afkMod.after) == "function" then
            local ok, v = pcall(afkMod.after, lvl)
            if ok and type(v) == "table" then nxt = v end
        elseif type(afkMod.Levels) == "table" then
            nxt = afkMod.Levels[lvl + 1]
        end
        local cost = nxt and tonumber(nxt.Price)
        if type(cost) == "number" and money >= cost then
            return "AFK Lv" .. tostring(lvl + 1)
        end
    end
    return nil
end

local function recordShot(target, info, isFlyer)
    local now = os.clock()
    if isFlyer then
        state.flyersShot += 1
        state.lastTargetName = "Flyer (" .. tostring(target.Name) .. ")"
    else
        local hid = target:GetAttribute("HerdId")
        if hid ~= nil then
            state.shotLock[hid] = now
        end
        state.lastTargetName = string.format("%s [%s · S%d]", target.Name, info and info.tier or "?", info and info.stage or 1)
    end
    state.shotsClicked += 1
    pushTargetLog(state.lastTargetName)
    local base = math.max(0.40, tonumber(state.cfg.shotInterval) or 0.55)
    local jitter = state.cfg.humanize and (math.random(50, 240) * 0.001) or 0
    state.nextShotAt = math.max(state.nextShotAt, now + base + jitter)
end

local function isInGoldMineRift()
    if lp:GetAttribute("GoldMineShooting") == true then
        return true
    end
    local char = lp.Character
    if char then
        for _, t in ipairs(char:GetChildren()) do
            if t:IsA("Tool") and (t:HasTag("GoldMineFlamer") or t:HasTag("GoldMineTorch")) then
                return true
            end
        end
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local g = pg and pg:FindFirstChild("GoldMineHud")
    return g ~= nil and g:IsA("ScreenGui") and g.Enabled == true
end

local function getFlamethrowerTool()
    local char = lp.Character
    if not char then return nil end
    for _, t in ipairs(char:GetChildren()) do
        if t:IsA("Tool") and (t:HasTag("GoldMineFlamer") or t:HasTag("GoldMineTorch") or t.Name:lower():find("flame")) then
            return t
        end
    end
    return nil
end

local function hasFlamethrowerInHand()
    return getFlamethrowerTool() ~= nil
end

local function isFlamethrowerFuelled()
    local t = getFlamethrowerTool()
    if not t then return false end
    local f = t:GetAttribute("Fuelled")
    return f == nil or f == true
end

local function isFlameActuallyFiring()
    local t = getFlamethrowerTool()
    return t ~= nil and t:GetAttribute("Firing") == true
end

local function isSpikeIntact(index)
    local bits = lp:GetAttribute("GMSpikes")
    if type(bits) == "string" and index >= 1 and index <= #bits then
        return bits:sub(index, index) ~= "0"
    end
    return true
end

local function setCamTurnKey(key)
    if state.camTurnKey == key then return end
    if state.camTurnKey and VIM then
        pcall(VIM.SendKeyEvent, VIM, false, state.camTurnKey, false, game)
    end
    state.camTurnKey = key
    if key and VIM then
        pcall(VIM.SendKeyEvent, VIM, true, key, false, game)
    end
end

local function findRiftDiscButton()
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local g = pg and pg:FindFirstChild("GoldMineHud")
    if not (g and g:IsA("ScreenGui") and g.Enabled) then
        return nil
    end
    local disc = g:FindFirstChild("Disc", true)
    if disc and disc:IsA("GuiButton") and disc.Visible then
        return disc
    end
    return nil
end

local function setRiftDiscHold(hold)
    if not VIM then
        state.discHeld = false
        return
    end
    if hold then
        if state.discHeld then return end
        local disc = findRiftDiscButton()
        if not disc then return end
        local x, y = buttonPointWithJitter(disc)
        local useTouch = isMobilePlatform()
        state.discX, state.discY, state.discUsedTouch, state.discHeld = x, y, useTouch, true
        if useTouch then
            pcall(VIM.SendTouchEvent, VIM, 99, 0, x, y)
        else
            pcall(VIM.SendMouseMoveEvent, VIM, x, y, game)
            pcall(VIM.SendMouseButtonEvent, VIM, x, y, 0, true, game, 1)
        end
    else
        if not state.discHeld then return end
        local x, y, useTouch = state.discX, state.discY, state.discUsedTouch
        state.discHeld = false
        if useTouch then
            pcall(VIM.SendTouchEvent, VIM, 99, 2, x, y)
        else
            pcall(VIM.SendMouseButtonEvent, VIM, x, y, 0, false, game, 1)
        end
    end
end

local function setRiftFlameHold(hold, aimX, aimY)
    if hold then
        if isMobilePlatform() then
            if state.flameHeld then return end
            state.flameHeld = true
            local disc = findRiftDiscButton()
            if disc then
                setRiftDiscHold(true)
            elseif VIM then
                local cx, cy = screenCenterPoint()
                pcall(VIM.SendTouchEvent, VIM, 98, 0, cx, cy)
            end
        else
            local x, y = aimX, aimY
            if not (x and y) then
                x, y = screenCenterPoint()
            end
            state.flameX, state.flameY = x, y
            if VIM then
                pcall(VIM.SendMouseMoveEvent, VIM, x, y, game)
            end
            if state.flameHeld then return end
            state.flameHeld = true
            state.flamePressedAt = os.clock()
            if type(mouse1press) == "function" then
                pcall(mouse1press)
            elseif VIM then
                pcall(VIM.SendMouseButtonEvent, VIM, x, y, 0, true, game, 1)
            end
        end
    else
        if not state.flameHeld then return end
        state.flameHeld = false
        if isMobilePlatform() then
            setRiftDiscHold(false)
            if VIM then
                local cx, cy = screenCenterPoint()
                pcall(VIM.SendTouchEvent, VIM, 98, 2, cx, cy)
            end
        elseif type(mouse1release) == "function" then
            pcall(mouse1release)
        elseif VIM then
            pcall(VIM.SendMouseButtonEvent, VIM, state.flameX, state.flameY, 0, false, game, 1)
        end
    end
end

local function releaseAllInputs()
    setRiftFlameHold(false)
    setRiftDiscHold(false)
    setCamTurnKey(nil)
    if type(mouse1release) == "function" then pcall(mouse1release) end
    if type(mouse2release) == "function" then pcall(mouse2release) end
    state.aimTarget = nil
    state.aimLockedSince = 0
    state.riftSpikeTarget = nil
    state.activeSpike = nil
    updateLockHighlight(nil)
    clearWalkPath()
end

local function findBestIceSpike()
    local r = myRoot()
    if not r then return nil end
    local gm = workspace:FindFirstChild("GoldMine")
    local mk = gm and gm:FindFirstChild("Markers")
    local sh = workspace:FindFirstChild("GoldMineShardArt")
    if not (mk or sh) then return nil end

    local myP = r.Position
    local now = os.clock()

    local function scan(ignoreSkip)
        local best, bestScore = nil, math.huge
        local curName = state.activeSpike and state.activeSpike.name or nil
        if mk then
            for _, m in ipairs(mk:GetChildren()) do
                local idxStr = m.Name:match("^Spike_(%d+)$")
                local idx = idxStr and tonumber(idxStr)
                if idx and isSpikeIntact(idx) then
                    local skipUntil = state.spikeSkipUntil[m.Name]
                    if ignoreSkip or not skipUntil or now >= skipUntil then
                        local stand = m:FindFirstChild("Stand")
                        local ice = m:FindFirstChild("Ice")
                        local art = sh and sh:FindFirstChild(m.Name)
                        local artP = art and (art.PrimaryPart or art:FindFirstChildWhichIsA("BasePart", true))
                        local aimP = artP or (ice and ice:IsA("BasePart") and ice) or partOf(m)
                        if aimP then
                            local aimPos = aimP.Position
                            if art and art:IsA("Model") then
                                local okB, bbCF = pcall(art.GetBoundingBox, art)
                                if okB and typeof(bbCF) == "CFrame" then
                                    aimPos = bbCF.Position
                                end
                            end
                            local standPos
                            if stand and stand:IsA("BasePart") then
                                local fy = tonumber(stand:GetAttribute("FloorY"))
                                standPos = Vector3.new(stand.Position.X, fy and math.max(stand.Position.Y, fy) or stand.Position.Y, stand.Position.Z)
                            else
                                standPos = aimPos
                            end
                            local dx = standPos.X - myP.X
                            local dz = standPos.Z - myP.Z
                            local horiz = math.sqrt(dx * dx + dz * dz)
                            local dy = math.abs(standPos.Y - myP.Y)
                            local aimDist = (aimPos - myP).Magnitude
                            -- Prefer same-level spikes first; keep hysteresis on current spike in melt range
                            local score = horiz + dy * 2.8
                            if curName == m.Name and aimDist <= 18 then
                                score -= 35
                            end
                            if score < bestScore then
                                bestScore = score
                                best = {
                                    name = m.Name,
                                    index = idx,
                                    level = tonumber(m:GetAttribute("Level")) or 0,
                                    standPos = standPos,
                                    aimPos = aimPos,
                                    aimPart = aimP,
                                    marker = m,
                                    highlight = art or m,
                                    dist = aimDist,
                                    dy = aimPos.Y - myP.Y,
                                }
                            end
                        end
                    end
                end
            end
        elseif sh then
            for _, c in ipairs(sh:GetChildren()) do
                local idxStr = c.Name:match("^Spike_(%d+)$")
                local idx = idxStr and tonumber(idxStr)
                if c:IsA("Model") and idx and isSpikeIntact(idx) then
                    local p = c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart", true)
                    if p and p.Transparency < 0.92 then
                        local d = (p.Position - myP).Magnitude
                        if d < bestScore then
                            bestScore = d
                            best = {
                                name = c.Name,
                                index = idx,
                                level = 0,
                                standPos = p.Position,
                                aimPos = p.Position,
                                aimPart = p,
                                highlight = c,
                                dist = d,
                                dy = p.Position.Y - myP.Y,
                            }
                        end
                    end
                end
            end
        end
        return best
    end

    local picked = scan(false)
    if not picked then
        table.clear(state.spikeSkipUntil)
        picked = scan(true)
    end
    return picked
end

local function hasClearFlameLOS(sp)
    local r = myRoot()
    if not (r and sp) then return false end
    local origin = r.Position + Vector3.new(0, 1.4, 0)
    local delta = sp.aimPos - origin
    local dist = delta.Magnitude
    if dist < 2 then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {}
    if lp.Character then ignore[#ignore + 1] = lp.Character end
    for _, fname in ipairs({ "GoldMineShardArt", "GoldMineMeltFx", "GoldMineMineFx", "NSMW_WalkPath" }) do
        local f = workspace:FindFirstChild(fname)
        if f then ignore[#ignore + 1] = f end
    end
    if sp.marker then ignore[#ignore + 1] = sp.marker end
    params.FilterDescendantsInstances = ignore
    params.IgnoreWater = true
    local hit = workspace:Raycast(origin, delta.Unit * math.max(1, dist - 2.5), params)
    if hit and hit.Instance and hit.Instance.CanCollide and hit.Instance.Transparency < 0.85 then
        return false
    end
    return true
end

local function isInFlameMeltRange(sp)
    local r = myRoot()
    if not (r and sp) then return false end
    local delta = sp.aimPos - r.Position
    local horiz = Vector3.new(delta.X, 0, delta.Z).Magnitude
    local atStand = Vector3.new(sp.standPos.X - r.Position.X, 0, sp.standPos.Z - r.Position.Z).Magnitude <= 5.5
        and math.abs(sp.standPos.Y - r.Position.Y) <= 4.5
    -- Avoid standing directly underneath a high overhead spike where pitch exceeds Flamer.MaxUp (60 deg)
    if delta.Y > 6 and horiz < 3.0 then
        return false
    end
    local closeEnough = (delta.Magnitude <= 16.0 and horiz <= 15.0 and math.abs(delta.Y) <= 13.0)
        or (atStand and delta.Magnitude <= 20.0 and math.abs(delta.Y) <= 15.0)
    if not closeEnough then
        return false
    end
    return hasClearFlameLOS(sp)
end

local function findCoinPressPrompt()
    local gm = workspace:FindFirstChild("GoldMine")
    local press = gm and gm:FindFirstChild("CandyPress")
    if not press then return nil, nil end
    local prompt = press:FindFirstChildWhichIsA("ProximityPrompt", true)
    local p = (prompt and prompt.Parent and prompt.Parent:IsA("BasePart") and prompt.Parent) or partOf(press)
    return prompt, p
end

local riftScanRoots = { "GoldMine", "GoldMineCave", "GoldMineCamp", "GoldMineRift", "GoldMineMineFx", "GoldMineShardArt", "GoldMineMeltFx", "GoblinKingShots" }

local function pickRiftTarget()
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local now = os.clock()
    if (now - state.lastRiftScanAt) >= 0.30 then
        state.lastRiftScanAt = now
        local found = {}
        for _, rootName in ipairs(riftScanRoots) do
            local root = workspace:FindFirstChild(rootName)
            if root then
                for _, d in ipairs(root:GetDescendants()) do
                    if d:IsA("BasePart") and d:GetAttribute("Target") ~= nil then
                        found[#found + 1] = d
                    end
                end
            end
        end
        state.riftTargets = found
    end
    local origin = cam.CFrame.Position
    local best, bestD = nil, 295
    for _, part in ipairs(state.riftTargets) do
        if part and part.Parent and part:GetAttribute("Target") ~= nil then
            local d = (part.Position - origin).Magnitude
            if d < bestD and d > 2 then
                best, bestD = part, d
            end
        end
    end
    return best
end

local function aimRiftAt(aimPos, dt)
    local cam = workspace.CurrentCamera
    if not cam then return 999 end
    local curPitch, curYaw = cam.CFrame:ToOrientation()
    local desCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
    local desPitch, desYaw = desCF:ToOrientation()
    local dYawDeg = math.deg(math.atan2(math.sin(desYaw - curYaw), math.cos(desYaw - curYaw)))
    local dPitchDeg = math.deg(desPitch - curPitch)

    local sens = isMobilePlatform() and touchSens or 0.28
    local smooth = math.clamp(tonumber(state.cfg.aimSmooth) or 0.24, 0.08, 0.45)
    local stepFrac = 1 - math.exp(-smooth * 40 * math.clamp(dt, 1 / 240, 0.06))
    local dxPx = math.clamp((-dYawDeg / sens) * stepFrac, -42, 42)
    local dyPx = math.clamp((-dPitchDeg / sens) * stepFrac, -42, 42)
    if math.abs(dxPx) > 0.05 or math.abs(dyPx) > 0.05 then
        nudgeScopeAim(dxPx, dyPx)
    end
    return math.sqrt(dYawDeg * dYawDeg + dPitchDeg * dPitchDeg)
end

local function stepRiftMacro(dt)
    if UserInputService:GetFocusedTextBox() ~= nil or state.riftCollecting or state.walking or isUserPressingMove() then
        setRiftFlameHold(false)
        setRiftDiscHold(false)
        setCamTurnKey(nil)
        return
    end

    -- Phase 2: Flamethrower Ice Spike Mining (when inside Mine holding fuelled Flamethrower)
    if state.cfg.autoRiftMine and lp:GetAttribute("GMStep") == "Mine" and hasFlamethrowerInHand() then
        local pressPct = (tonumber(lp:GetAttribute("GMPress")) or 0) * 100
        local collectAt = math.clamp(tonumber(state.cfg.riftCollectPct) or 98, 25, 100)
        if (state.cfg.autoRiftCollect and pressPct >= collectAt) or not isFlamethrowerFuelled() then
            setRiftFlameHold(false)
            setCamTurnKey(nil)
            updateLockHighlight(nil)
            return
        end
        local sp = findBestIceSpike()
        state.activeSpike = sp
        state.riftSpikeTarget = sp and sp.highlight or nil
        if sp and sp.aimPart and sp.aimPart.Parent then
            updateLockHighlight(sp.highlight)
            if isInFlameMeltRange(sp) then
                local cam = workspace.CurrentCamera
                if not cam then
                    setRiftFlameHold(false)
                    setCamTurnKey(nil)
                    return
                end
                local now = os.clock()
                local curPress = tonumber(lp:GetAttribute("GMPress")) or 0
                if state.spikeMeltName ~= sp.name then
                    state.spikeMeltName = sp.name
                    state.spikeMeltSince = now
                    state.spikeMeltPress = curPress
                elseif (now - state.spikeMeltSince) >= 8.5 and math.abs(curPress - state.spikeMeltPress) < 0.005 then
                    -- No progress melting this spike after 8.5s -> temporarily skip so we never stall
                    state.spikeSkipUntil[sp.name] = now + 15
                    state.activeSpike = nil
                    state.spikeMeltName = nil
                    setRiftFlameHold(false)
                    setCamTurnKey(nil)
                    return
                end

                local vpSize = cam.ViewportSize
                -- WorldToViewportPoint already returns exact GetMouseLocation() / ViewportPointToRay coordinates (NO GuiInset!)
                local vp = cam:WorldToViewportPoint(sp.aimPos)
                local marginX = math.min(200, vpSize.X * 0.14)
                local horizInView = vp.Z > 0 and vp.X >= marginX and vp.X <= (vpSize.X - marginX)

                if isMobilePlatform() then
                    setCamTurnKey(nil)
                    local errDeg = aimRiftAt(sp.aimPos, dt)
                    setRiftFlameHold(errDeg <= 16)
                elseif not horizInView then
                    -- Turn third-person camera smoothly via Left/Right arrow keys until spike is centered in view
                    setRiftFlameHold(false)
                    local _, curYaw = cam.CFrame:ToOrientation()
                    local _, desYaw = CFrame.lookAt(cam.CFrame.Position, sp.aimPos):ToOrientation()
                    local dYaw = math.atan2(math.sin(desYaw - curYaw), math.cos(desYaw - curYaw))
                    setCamTurnKey(dYaw >= 0 and Enum.KeyCode.Left or Enum.KeyCode.Right)
                else
                    -- PC: GoldMine.Flame reads GetMouseLocation() -> move cursor directly to exact vp.X, vp.Y & hold LMB
                    setCamTurnKey(nil)
                    local sx = math.clamp(math.floor(vp.X + 0.5), 16, math.floor(vpSize.X) - 16)
                    local sy = math.clamp(math.floor(vp.Y + 0.5), 64, math.floor(vpSize.Y) - 16)
                    -- If LMB is marked held for >0.35s but tool Firing attribute stayed false (e.g. click hit GUI), pulse re-press
                    if state.flameHeld and (now - state.flamePressedAt) >= 0.35 and not isFlameActuallyFiring() then
                        setRiftFlameHold(false)
                    else
                        setRiftFlameHold(true, sx, sy)
                    end
                end
            else
                state.spikeMeltName = nil
                setRiftFlameHold(false)
                setCamTurnKey(nil)
            end
        else
            setRiftFlameHold(false)
            setCamTurnKey(nil)
            updateLockHighlight(nil)
        end
        return
    end
    setRiftFlameHold(false)
    setCamTurnKey(nil)

    -- Optional Hold Disc button when not mining with flamethrower
    if state.cfg.autoRiftDisc then
        local disc = findRiftDiscButton()
        setRiftDiscHold(disc ~= nil)
        if disc ~= nil then
            return
        end
    elseif state.discHeld then
        setRiftDiscHold(false)
    end

    -- Phase 1: Shoot Goblins (when GoldMineShooting == true)
    if not state.cfg.autoRift or lp:GetAttribute("GoldMineShooting") ~= true then
        return
    end
    local targetPart = pickRiftTarget()
    if not (targetPart and targetPart.Parent) then
        updateLockHighlight(nil)
        return
    end
    updateLockHighlight(targetPart)
    local errDeg = aimRiftAt(targetPart.Position, dt)
    local now = os.clock()
    if errDeg <= 5.0 and now >= state.nextShotAt then
        state.nextShotAt = now + (state.cfg.humanize and (0.14 + math.random() * 0.08) or 0.14)
        sendShootInput()
    end
end

conn(RunService.RenderStepped:Connect(function(dt)
    if not alive() then
        return
    end
    if isInGoldMineRift() and (state.cfg.autoRift or state.cfg.autoRiftMine or state.cfg.autoRiftDisc) then
        stepRiftMacro(dt)
        return
    else
        if state.flameHeld then setRiftFlameHold(false) end
        if state.discHeld then setRiftDiscHold(false) end
        if state.camTurnKey then setCamTurnKey(nil) end
    end
    if not state.cfg.snipeMacro then
        state.aimTarget = nil
        state.aimLockedSince = 0
        updateLockHighlight(nil)
        return
    end
    if UserInputService:GetFocusedTextBox() ~= nil then
        return
    end
    if lp:GetAttribute("OnScopeLine") ~= true then
        state.aimTarget = nil
        state.aimLockedSince = 0
        updateLockHighlight(nil)
        return
    end

    local now = os.clock()
    if not isScopeActive() then
        state.aimTarget = nil
        state.aimLockedSince = 0
        updateLockHighlight(nil)
        if state.cfg.autoScope and not state.walking and now >= state.nextScopeTryAt then
            state.nextScopeTryAt = now + 3.5
            -- ScopeZone triggers on stepping onto the line; step slightly off then back on naturally
            task.spawn(function()
                local r = myRoot()
                local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
                if not (r and hum and hum.Health > 0) or r.Anchored then return end
                local lineP = r.Position
                local stepBack = lineP + Vector3.new(0, 0, -9)
                hum:MoveTo(stepBack)
                task.wait(0.65)
                if alive() and state.cfg.snipeMacro and not isScopeActive() then
                    hum:MoveTo(lineP)
                end
            end)
        end
        return
    end

    if state.cfg.macroMode == "Triggerbot Only" then
        state.aimTarget = nil
        if now < state.nextShotAt then
            return
        end
        local target, _, info = findCrosshairAnimal()
        if target then
            if sendShootInput() then
                recordShot(target, info)
            end
        end
        return
    end

    -- Smooth Aim + Fire mode (native mousemoverel / Touch drag into Scope's own yaw/pitch — zero jitter)
    if isShotCutscenePlaying() or isScopeInScene() then
        state.aimLockedSince = 0
        trySkipCutsceneMacro()
        return
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end

    local flyerPart = pickFlyerTarget()
    local target, targetPart, info, isFlyer = nil, nil, nil, false
    if flyerPart then
        target, targetPart, isFlyer = flyerPart, flyerPart, true
    else
        target, targetPart, info = pickHerdTarget()
    end
    if not (target and targetPart and targetPart.Parent) then
        state.aimTarget = nil
        state.aimLockedSince = 0
        state.aimRemX, state.aimRemY = 0, 0
        state.lastFlyerTarget, state.lastFlyerPos = nil, nil
        state.lastAimPos = nil
        state.aimVel = Vector3.zero
        updateLockHighlight(nil)
        return
    end

    updateLockHighlight(target)

    local safeDt = math.clamp(dt, 1 / 240, 0.1)
    local leadVec = Vector3.zero
    if isFlyer then
        if state.lastFlyerTarget == targetPart and state.lastFlyerPos then
            local rawV = (targetPart.Position - state.lastFlyerPos) / safeDt
            state.flyerVel = state.flyerVel * 0.55 + rawV * 0.45
        else
            state.flyerVel = Vector3.zero
        end
        state.lastFlyerTarget = targetPart
        state.lastFlyerPos = targetPart.Position
        leadVec = state.flyerVel * math.max(0.10, (tonumber(state.cfg.aimLead) or 0.08) * 1.5)
    else
        state.lastFlyerTarget, state.lastFlyerPos = nil, nil
        if state.aimTarget == target and state.lastAimPos then
            local rawV = (targetPart.Position - state.lastAimPos) / safeDt
            if rawV.Magnitude < 200 then
                state.aimVel = state.aimVel * 0.65 + rawV * 0.35
            end
        else
            state.aimVel = Vector3.zero
        end
        state.lastAimPos = targetPart.Position
        leadVec = state.aimVel * (tonumber(state.cfg.aimLead) or 0.08)
    end

    if state.aimTarget ~= target then
        state.aimTarget = target
        state.aimLockedSince = 0
        state.aimRemX, state.aimRemY = 0, 0
        state.aimVel = Vector3.zero
        state.lastAimPos = targetPart.Position
        if state.cfg.humanize and not isFlyer then
            local sz = targetPart.Size
            state.aimOffset = Vector3.new(
                (math.random() * 2 - 1) * math.min(0.40, sz.X * 0.14),
                (math.random() * 2 - 1) * math.min(0.30, sz.Y * 0.14),
                (math.random() * 2 - 1) * math.min(0.40, sz.Z * 0.14)
            )
        else
            state.aimOffset = Vector3.zero
        end
    end

    local aimPos = targetPart.Position + state.aimOffset + leadVec
    local curPitch, curYaw = cam.CFrame:ToOrientation()
    local desCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
    local desPitch, desYaw = desCF:ToOrientation()

    -- Shortest signed angle difference in degrees
    local dYawRad = math.atan2(math.sin(desYaw - curYaw), math.cos(desYaw - curYaw))
    local dPitchRad = desPitch - curPitch
    local dYawDeg = math.deg(dYawRad)
    local dPitchDeg = math.deg(dPitchRad)

    local sens = isMobilePlatform() and touchSens or scopeSens
    local smooth = math.clamp(tonumber(state.cfg.aimSmooth) or 0.24, 0.05, 0.45)
    local stepFrac = 1 - math.exp(-smooth * 42 * math.clamp(dt, 1 / 240, 0.06))
    local dxPx = math.clamp((-dYawDeg / sens) * stepFrac, -52, 52)
    local dyPx = math.clamp((-dPitchDeg / sens) * stepFrac, -52, 52)
    if math.abs(dxPx) > 0.05 or math.abs(dyPx) > 0.05 then
        nudgeScopeAim(dxPx, dyPx)
    end

    if now < state.nextShotAt or not isScopeReadyToFire() then
        return
    end

    local errDeg = math.sqrt(dYawDeg * dYawDeg + dPitchDeg * dPitchDeg)
    local crosshairHit = not isFlyer and findCrosshairAnimal() or nil
    if errDeg <= (isFlyer and 3.4 or 2.8) or (not isFlyer and crosshairHit == target) then
        if state.aimLockedSince == 0 then
            state.aimLockedSince = now
        end
        local settle = isFlyer and 0.05 or (state.cfg.humanize and 0.12 or 0.06)
        if (now - state.aimLockedSince) >= settle then
            state.aimLockedSince = 0
            if sendShootInput() then
                recordShot(target, info, isFlyer)
            end
        end
    else
        state.aimLockedSince = 0
    end
end))

-- =========================================================================
-- Legit Auto-Walk Cycle (PathfindingService + Humanoid:MoveTo — Zero TP)
-- =========================================================================

local function findMyFarmPos()
    local farms = workspace:FindFirstChild("Farms")
    if farms then
        for _, ch in ipairs(farms:GetChildren()) do
            if ch:GetAttribute("Owner") == lp.UserId then
                local area = ch:GetAttribute("Area")
                if typeof(area) == "CFrame" then return area.Position end
                local p = partOf(ch)
                if p then return p.Position end
            end
        end
    end
    local drop = lp:GetAttribute("PetDrop")
    return typeof(drop) == "Vector3" and drop or nil
end

local function findMyAfkPos()
    -- Prefer Admin AFK Station if enabled and active
    if state.cfg.preferAdminAfk then
        for _, name in ipairs({ "AdminAfkStation", "AdminAfk", "AdminStation" }) do
            local adm = workspace:FindFirstChild(name)
            local p = partOf(adm)
            if p then return p.Position end
        end
        local st0 = workspace:FindFirstChild("AfkStations")
        if st0 then
            for _, ch in ipairs(st0:GetChildren()) do
                if ch:GetAttribute("Admin") == true or ch.Name:lower():find("admin") then
                    local orig = ch:GetAttribute("Origin")
                    if typeof(orig) == "CFrame" then return orig.Position end
                    local p = partOf(ch)
                    if p then return p.Position end
                end
            end
        end
    end
    local st = workspace:FindFirstChild("AfkStations")
    if not st then return nil end
    local mine = st:FindFirstChild(tostring(lp.UserId))
    if not mine then
        for _, ch in ipairs(st:GetChildren()) do
            if ch:GetAttribute("Owner") == lp.UserId then
                mine = ch
                break
            end
        end
    end
    if not mine then return nil end
    local orig = mine:GetAttribute("Origin")
    if typeof(orig) == "CFrame" then return orig.Position end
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
                if okL and typeof(pos) == "Vector3" then basePos = pos end
            end
            if not basePos then basePos = basePart.Position end
        end
    end
    if not basePos then
        basePart = partOf(workspace:FindFirstChild("ReachWall"))
        basePos = basePart and basePart.Position or Vector3.new(0, 4, 0)
    end
    local farmPos = findMyFarmPos()
    if farmPos and basePart and basePart:IsA("BasePart") and basePart.Size.X > 40 then
        local half = basePart.Size.X * 0.45
        return Vector3.new(math.clamp(farmPos.X, basePart.Position.X - half, basePart.Position.X + half), basePos.Y, basePos.Z)
    end
    return basePos
end

local function equipBestMacro()
    if state.equipBusy or not alive() then
        return false, "busy"
    end
    if isScopeActive() or state.walking or lp:GetAttribute("AfkTraining") == true or UserInputService:GetFocusedTextBox() ~= nil then
        return false, "waiting for idle"
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local sm = pg and pg:FindFirstChild("SideMenus")
    if not (sm and sm:IsA("ScreenGui")) then
        return false, "SideMenus not found"
    end
    local rail = sm:FindFirstChild("RailSlot") and sm.RailSlot:FindFirstChild("Rail")
    local animalsWrap = rail and rail:FindFirstChild("Animals")
    local openBtn = animalsWrap and (animalsWrap:IsA("GuiButton") and animalsWrap or animalsWrap:FindFirstChildWhichIsA("GuiButton", true))
    local petsSlot = sm:FindFirstChild("PetsSlot")
    local pets = petsSlot and petsSlot:FindFirstChild("Pets")
    local panel = pets and pets:FindFirstChild("Panel")
    local cont = panel and panel:FindFirstChild("Container")
    local content = cont and cont:FindFirstChild("Content")
    local equipBtn = content and content:FindFirstChild("Action")
    local closeBtn = pets and pets:FindFirstChild("Close")
    if not (openBtn and equipBtn and equipBtn:IsA("GuiButton")) then
        return false, "Equip Best button not found"
    end

    state.equipBusy = true
    local function done(ok, msg)
        state.equipBusy = false
        return ok, msg
    end

    -- Open Animals menu via real click/touch if not already open
    if not pets.Visible then
        local ox, oy = buttonPointWithJitter(openBtn)
        sendScreenTap(ox, oy, 0, 97)
        task.wait(0.38)
        if not alive() or isScopeActive() then
            return done(false, "cancelled")
        end
    end

    -- Click EQUIP BEST via real click/touch
    local ex, ey = buttonPointWithJitter(equipBtn)
    sendScreenTap(ex, ey, 0, 97)
    task.wait(0.28)
    if not alive() then
        return done(false, "unloaded")
    end

    -- Close Animals menu via real click/touch
    if closeBtn and closeBtn:IsA("GuiButton") and closeBtn.Visible then
        local cx, cy = buttonPointWithJitter(closeBtn)
        sendScreenTap(cx, cy, 0, 97)
    end
    return done(true, "clicked Equip Best (UI Macro)")
end

local function leaveAfkStationMacro()
    if lp:GetAttribute("AfkTraining") ~= true then
        return true
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local gui = pg and pg:FindFirstChild("AfkStation")
    if gui and gui.Enabled then
        for _, d in ipairs(gui:GetDescendants()) do
            if d:IsA("GuiButton") and d.Visible and d.Name:lower():find("leave") then
                local x, y = buttonPointWithJitter(d)
                sendScreenTap(x, y, 0, 95)
                break
            end
        end
    end
    local deadline = os.clock() + 1.8
    while alive() and os.clock() < deadline do
        local r = myRoot()
        if lp:GetAttribute("AfkTraining") ~= true and (not r or not r.Anchored) then
            return true
        end
        task.wait(0.08)
    end
    return lp:GetAttribute("AfkTraining") ~= true
end

local function walkNaturallyTo(dest, stopCheck, label, ignoreCycleFlag, strictPath)
    if typeof(dest) ~= "Vector3" then return false end
    if lp:GetAttribute("AfkTraining") == true then
        leaveAfkStationMacro()
    end
    local r = myRoot()
    local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    if not (r and hum and hum.Health > 0) or r.Anchored then return false end
    if (r.Position - dest).Magnitude <= 4.5 then return true end

    state.walking = true
    state.walkStatus = "Walking -> " .. tostring(label)

    local path = PathfindingService:CreatePath({
        AgentRadius = 2.0,
        AgentHeight = 5,
        AgentCanJump = true,
        AgentCanClimb = true,
        WaypointSpacing = 4,
    })
    local okCompute = pcall(path.ComputeAsync, path, r.Position, dest)
    local hasPath = okCompute and path.Status == Enum.PathStatus.Success
    if strictPath and not hasPath then
        state.walking = false
        state.walkStatus = "Idle"
        return false
    end
    local waypoints = hasPath and path:GetWaypoints() or { { Position = dest, Action = Enum.PathWaypointAction.Walk } }
    drawWalkPath(waypoints)

    local arrived = false
    local stuckOut = false
    local totalDeadline = os.clock() + 24
    for idx, wp in ipairs(waypoints) do
        if idx == 1 and #waypoints > 1 then continue end
        if not alive() or (not ignoreCycleFlag and (not state.cfg.autoCycle or state.cfg.schedulePaused)) or isUserPressingMove() or os.clock() >= totalDeadline then break end
        if stopCheck and stopCheck() then
            arrived = true
            break
        end
        local cr = myRoot()
        local ch = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
        if not (cr and ch and ch.Health > 0) or cr.Anchored then break end
        local dH0 = Vector3.new(wp.Position.X - cr.Position.X, 0, wp.Position.Z - cr.Position.Z).Magnitude
        if wp.Action == Enum.PathWaypointAction.Jump or (wp.Position.Y > cr.Position.Y + 1.35 and dH0 < 8.5) then
            ch.Jump = true
        end
        ch:MoveTo(wp.Position)
        local deadline = math.min(totalDeadline, os.clock() + 4.0)
        local lastProgPos = cr.Position
        local lastProgAt = os.clock()
        local stuckJumps = 0
        while alive() and (ignoreCycleFlag or (state.cfg.autoCycle and not state.cfg.schedulePaused)) and os.clock() < deadline do
            if isUserPressingMove() then break end
            if stopCheck and stopCheck() then
                arrived = true
                break
            end
            local nr = myRoot()
            local nh = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
            if not (nr and nh and nh.Health > 0) or nr.Anchored then break end
            local horizD = Vector3.new(nr.Position.X - wp.Position.X, 0, nr.Position.Z - wp.Position.Z).Magnitude
            local vertD = math.abs(nr.Position.Y - wp.Position.Y)
            if (horizD <= 3.2 and vertD <= 4.5) or (nr.Position - wp.Position).Magnitude <= 3.6 then
                break
            end
            if wp.Position.Y > nr.Position.Y + 1.35 and horizD < 6.5 then
                nh.Jump = true
            end
            local now = os.clock()
            if (now - lastProgAt) >= 0.45 then
                local movedH = Vector3.new(nr.Position.X - lastProgPos.X, 0, nr.Position.Z - lastProgPos.Z).Magnitude
                if movedH < 0.75 then
                    stuckJumps += 1
                    nh.Jump = true
                    nh:MoveTo(wp.Position)
                    if stuckJumps >= 3 then
                        stuckOut = true
                        break
                    end
                else
                    stuckJumps = 0
                end
                lastProgPos = nr.Position
                lastProgAt = now
            end
            task.wait(0.08)
        end
        if arrived or stuckOut then break end
    end

    clearWalkPath()
    state.walking = false
    state.walkStatus = "Idle"
    local fr = myRoot()
    return arrived or (stopCheck and stopCheck()) or (not stuckOut and fr ~= nil and (fr.Position - dest).Magnitude <= 6.5)
end

local function walkAndCollectCoinPress()
    if state.riftCollecting or not alive() then
        return false, "already collecting"
    end
    local prompt, pressPart = findCoinPressPrompt()
    if not (prompt and pressPart) then
        return false, "Coin Press not found"
    end
    state.riftCollecting = true
    setRiftFlameHold(false)
    setRiftDiscHold(false)
    local arrived = walkNaturallyTo(pressPart.Position, function()
        local r = myRoot()
        return r ~= nil and (r.Position - pressPart.Position).Magnitude <= 10
    end, "Coin Press", true)
    local okCollect = false
    if arrived and alive() and prompt.Parent and prompt.Enabled then
        if type(fireproximityprompt) == "function" then
            okCollect = pcall(fireproximityprompt, prompt)
        elseif VIM then
            pcall(VIM.SendKeyEvent, VIM, true, Enum.KeyCode.E, false, game)
            task.delay(0.2, function()
                if VIM then pcall(VIM.SendKeyEvent, VIM, false, Enum.KeyCode.E, false, game) end
            end)
            okCollect = true
        end
        task.wait(1.0)
    end
    state.riftCollecting = false
    return okCollect, okCollect and "Collected Coin Press!" or "Could not reach Coin Press"
end

local function isInTreasureChest()
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local g = pg and pg:FindFirstChild("TreasureChestMelee")
    return g ~= nil and g:IsA("ScreenGui") and g.Enabled == true
end

local function findNearestTreasureAim()
    local tt = workspace:FindFirstChild("TreasureTargets")
    local r = myRoot()
    if not (tt and r) then return nil end
    local myP = r.Position
    local best, bestD = nil, 450
    for _, c in ipairs(tt:GetChildren()) do
        if c:IsA("BasePart") and c.Name == "Aim" and c.Parent then
            local d = (c.Position - myP).Magnitude
            if d < bestD then
                best, bestD = c, d
            end
        end
    end
    return best, bestD
end

local function stepTreasureChestMacro()
    if not state.cfg.autoTreasure or not isInTreasureChest() or isUserPressingMove() or UserInputService:GetFocusedTextBox() ~= nil then
        return false
    end
    local aimPart, dist = findNearestTreasureAim()
    if not (aimPart and aimPart.Parent) then
        updateLockHighlight(nil)
        return false
    end
    updateLockHighlight(aimPart)
    local r = myRoot()
    local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    if not (r and hum and hum.Health > 0) or r.Anchored then
        return false
    end
    local meleeRange = math.clamp(tonumber(state.cfg.chestMeleeRange) or 9, 6, 16)
    if dist > meleeRange then
        hum:MoveTo(aimPart.Position)
    else
        sendShootInput()
    end
    return true
end

local function tryBuyUpgradePopupMacro()
    if not state.cfg.autoBuyPopup or isScopeActive() or state.walking or UserInputService:GetFocusedTextBox() ~= nil then
        return false
    end
    local now = os.clock()
    if now < state.nextPopupBuyAt then return false end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local pop = pg and pg:FindFirstChild("UpgradePopup")
    if not (pop and pop:IsA("ScreenGui") and pop.Enabled) then return false end
    local buyBtn = pop:FindFirstChild("Buy", true)
    if buyBtn and buyBtn:IsA("GuiButton") and buyBtn.Visible then
        state.nextPopupBuyAt = now + 2.5
        local bx, by = buttonPointWithJitter(buyBtn)
        sendScreenTap(bx, by, 0, 98)
        return true
    end
    return false
end

local function serverHop()
    local ok, body = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if not ok or type(body) ~= "string" then return false, "server list failed" end
    local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
    if not okJ or type(data) ~= "table" or type(data.data) ~= "table" then return false, "invalid server list" end
    for _, srv in ipairs(data.data) do
        if type(srv) == "table" and srv.id ~= game.JobId and (tonumber(srv.playing) or 0) < (tonumber(srv.maxPlayers) or 0) then
            pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, srv.id, lp)
            return true, "hopping to " .. tostring(srv.id):sub(1, 8)
        end
    end
    return false, "no open server found"
end

-- =========================================================================
-- Animal ESP (Read-Only)
-- =========================================================================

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
        if e.bb then e.bb:Destroy() end
    end)
end

local function espClearAll()
    for k in pairs(state.espEntries) do
        espDrop(k)
    end
    if state.espGui then
        pcall(function() state.espGui:Destroy() end)
        state.espGui = nil
    end
end

local function tryClaimFreeChestWalk()
    if not state.cfg.autoFreeChest or lp:GetAttribute("FreeChestClaimed") == true then
        return false
    end
    local sp = workspace:FindFirstChild("Spawn")
    local chest = sp and sp:FindFirstChild("FreeChest")
    local core = chest and chest:FindFirstChild("Core")
    local prompt = core and core:FindFirstChildWhichIsA("ProximityPrompt", true)
    local p = (core and core:IsA("BasePart") and core) or partOf(chest)
    if not (p and prompt and prompt.Enabled) then
        return false
    end
    if isScopeActive() then
        leaveScopeMacro()
    end
    local arrived = walkNaturallyTo(p.Position, function()
        local r = myRoot()
        return r ~= nil and (r.Position - p.Position).Magnitude <= 9
    end, "Free Chest")
    if arrived and alive() and prompt.Parent and prompt.Enabled then
        if type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, prompt)
        elseif VIM then
            pcall(VIM.SendKeyEvent, VIM, true, Enum.KeyCode.E, false, game)
            task.delay(0.15, function()
                if VIM then pcall(VIM.SendKeyEvent, VIM, false, Enum.KeyCode.E, false, game) end
            end)
        end
        task.wait(0.4)
        return true
    end
    return false
end

local function stepEsp()
    if not state.cfg.espAnimals and not state.cfg.espWorldEvents and not state.cfg.espRift and not state.cfg.espChest then
        if state.espGui or next(state.espEntries) ~= nil then
            espClearAll()
        end
        return
    end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    if not (state.espGui and state.espGui.Parent == pg) then
        if state.espGui then pcall(function() state.espGui:Destroy() end) end
        local sg = Instance.new("ScreenGui")
        sg.Name, sg.ResetOnSpawn, sg.IgnoreGuiInset, sg.Parent = "NSMW_SnipeESP", false, true, pg
        state.espGui = sg
    end

    local function syncTag(key, adornee, labelTxt, col)
        local e = state.espEntries[key]
        if not e or not e.bb or not e.bb.Parent then
            espDrop(key)
            local bb = Instance.new("BillboardGui")
            bb.Name, bb.AlwaysOnTop, bb.Size, bb.StudsOffsetWorldSpace, bb.Adornee, bb.Parent =
                "NSMW_AnimalTag", true, UDim2.fromOffset(220, 26), Vector3.new(0, 3.2, 0), adornee, state.espGui
            local lb = Instance.new("TextLabel")
            lb.Size, lb.BackgroundTransparency, lb.Font, lb.TextSize, lb.TextStrokeColor3, lb.TextStrokeTransparency, lb.Parent =
                UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, 12, Color3.new(), 0.25, bb
            e = { bb = bb, lbl = lb, txt = "", col = nil }
            state.espEntries[key] = e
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

    local hv, r = workspace:FindFirstChild("HerdView"), myRoot()
    local myP, keep = r and r.Position or Vector3.zero, {}
    if state.cfg.espAnimals and hv then
        for _, m in ipairs(hv:GetChildren()) do
            local p = partOf(m)
            if p then
                local stage, tier, rank = animalMeta(m.Name)
                if (not state.cfg.espInRangeOnly or canShootZ(p.Position.Z)) and (not state.cfg.espRareOnly or rank >= 3) then
                    keep[m] = true
                    local isLocked = state.aimTarget == m
                    local labelTxt = string.format("%s%s [%s · S%d] %dm", isLocked and "[LOCK] " or "", m.Name, tier, stage, math.floor((p.Position - myP).Magnitude + 0.5))
                    local col = isLocked and Color3.fromRGB(255, 240, 90) or (tierCols[math.clamp(rank, 1, 5)] or tierCols[1])
                    syncTag(m, p, labelTxt, col)
                end
            end
        end
    end

    -- World Events, Rifts & Free Chest Waypoints
    if state.cfg.espWorldEvents then
        local eventCol = Color3.fromRGB(110, 245, 255)
        local chestCol = Color3.fromRGB(255, 215, 70)
        for _, name in ipairs({ "GoldMineRift", "TreasureChestEntrance", "FrostWeatherMachine" }) do
            local obj = workspace:FindFirstChild(name)
            local p = partOf(obj)
            if p then
                keep[obj] = true
                syncTag(obj, p, string.format("[EVENT] %s · %dm", name, math.floor((p.Position - myP).Magnitude + 0.5)), eventCol)
            end
        end
        if lp:GetAttribute("FreeChestClaimed") ~= true then
            local sp = workspace:FindFirstChild("Spawn")
            local fc = sp and sp:FindFirstChild("FreeChest")
            local p = partOf(fc)
            if p then
                keep[fc] = true
                syncTag(fc, p, string.format("[CHEST] Free Chest · %dm", math.floor((p.Position - myP).Magnitude + 0.5)), chestCol)
            end
        end
    end

    -- Rift Target & Spike ESP (active inside Gold Mine Rift)
    if state.cfg.espRift and isInGoldMineRift() then
        local riftCol = Color3.fromRGB(255, 195, 70)
        local spikeCol = Color3.fromRGB(115, 225, 255)
        for _, part in ipairs(state.riftTargets) do
            if part and part.Parent and part:GetAttribute("Target") ~= nil then
                local d = (part.Position - myP).Magnitude
                if d <= 295 then
                    keep[part] = true
                    syncTag(part, part, string.format("[GOBLIN] %s · %dm", tostring(part:GetAttribute("Target")), math.floor(d + 0.5)), riftCol)
                end
            end
        end
        local gm = workspace:FindFirstChild("GoldMine")
        local mk = gm and gm:FindFirstChild("Markers")
        local sh = workspace:FindFirstChild("GoldMineShardArt")
        if mk and lp:GetAttribute("GMStep") == "Mine" then
            local list = {}
            for _, c in ipairs(mk:GetChildren()) do
                local idxStr = c.Name:match("^Spike_(%d+)$")
                local idx = idxStr and tonumber(idxStr)
                if idx and isSpikeIntact(idx) then
                    local art = sh and sh:FindFirstChild(c.Name)
                    local p = (art and (art.PrimaryPart or art:FindFirstChildWhichIsA("BasePart", true))) or c:FindFirstChild("Ice")
                    if p and p:IsA("BasePart") then
                        local d = (p.Position - myP).Magnitude
                        if d <= 140 then
                            list[#list + 1] = { m = c, p = p, d = d, lv = tonumber(c:GetAttribute("Level")) or 0 }
                        end
                    end
                end
            end
            table.sort(list, function(a, b) return a.d < b.d end)
            for i = 1, math.min(10, #list) do
                local it = list[i]
                keep[it.m] = true
                local tagTxt = string.format("[ICE L%d] %s · %dm", it.lv, it.m.Name, math.floor(it.d + 0.5))
                syncTag(it.m, it.p, tagTxt, it.lv > 0 and Color3.fromRGB(165, 195, 255) or spikeCol)
            end
        end
        local _, pressP = findCoinPressPrompt()
        if pressP then
            keep[pressP] = true
            local pct = math.floor((tonumber(lp:GetAttribute("GMPress")) or 0) * 100 + 0.5)
            local pay = fmtNum(lp:GetAttribute("GMPressPayout"))
            syncTag(pressP, pressP, string.format("[COIN PRESS] %d%% (%s) · %dm", pct, pay, math.floor((pressP.Position - myP).Magnitude + 0.5)), Color3.fromRGB(120, 255, 140))
        end
    end

    -- Treasure Chest Target ESP (active inside Chest portal)
    if state.cfg.espChest and isInTreasureChest() then
        local tt = workspace:FindFirstChild("TreasureTargets")
        local cCol = Color3.fromRGB(255, 235, 95)
        if tt then
            for _, c in ipairs(tt:GetChildren()) do
                if c:IsA("BasePart") and c.Name == "Aim" then
                    local d = (c.Position - myP).Magnitude
                    if d <= 260 then
                        keep[c] = true
                        syncTag(c, c, string.format("[GOLD] Pile · %dm", math.floor(d + 0.5)), cCol)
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

-- =========================================================================
-- Visual QoL & Config
-- =========================================================================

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
        pcall(function() cam.FieldOfView = state.cfg.fovVal end)
    elseif state.fovOrig ~= nil then
        local o = state.fovOrig
        state.fovOrig = nil
        pcall(function() cam.FieldOfView = o end)
    end
end

local cfgFile = "nsmw_snipeanimals_legit.json"

local function saveConfig()
    if type(writefile) ~= "function" then return false, "writefile unavailable" end
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, state.cfg)
    if not ok then return false, "encode failed" end
    local okW, err = pcall(writefile, cfgFile, encoded)
    return okW, okW and "saved" or tostring(err)
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false, "readfile unavailable" end
    if not isfile(cfgFile) then return false, "no saved config" end
    local okR, raw = pcall(readfile, cfgFile)
    if not okR or type(raw) ~= "string" then return false, "read failed" end
    local okD, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not okD or type(data) ~= "table" then return false, "invalid json" end
    for k, v in pairs(data) do
        if state.cfg[k] ~= nil and type(state.cfg[k]) == type(v) then
            state.cfg[k] = v
        end
    end
    applyLighting()
    applyFov()
    if syncUiFromCfg then syncUiFromCfg() end
    return true, "loaded"
end

-- =========================================================================
-- UI Bootstrap
-- =========================================================================

local guiLib = env.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.syncControls) ~= "function" then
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

local ui, lblLive, lblStats, lblRiftLive, lblChestLive = nil, nil, nil, nil, nil
if type(guiLib) == "table" and guiLib.version == 2 and type(guiLib.syncControls) == "function" then
    env.NSMW_GUI = guiLib
    ui = guiLib.new({
        title = "NSMW  ·  Snipe For Animals",
        config_path = "NSMW_UI/snipeanimals_ui.json",
        on_unload = function()
            if state.unload then state.unload() end
        end,
    })
    state.window = ui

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
        if key then state.uiChk[key] = w end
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
        if key then state.uiChk[key] = w end
        return w
    end

    syncUiFromCfg = function()
        guiLib.syncControls(state.uiChk, state.cfg)
    end

    local snipeTab = ui:create_tab("Snipe", "file:target", "Main")
    local trainTab = ui:create_tab("Train", "file:bolt", "Main")
    local riftTab = ui:create_tab("Rift", "file:flame", "Events")
    local chestTab = ui:create_tab("Chest", "file:flame", "Events")
    local visualsTab = ui:create_tab("Visuals", "file:visual", "Visuals")
    local utilTab = ui:create_tab("Utility", "file:panels", "Misc")

    -- Floating Mini-HUD
    if type(ui.create_hud) == "function" then
        local hud = ui:create_hud({
            name = "SnipeAnimalsHUD",
            width = 258,
            height = 44,
            detail_height = 152,
            position_key = "SnipeAnimalsHUD",
        })
        local head, detail = hud.head, hud.detail
        local right = Enum.TextXAlignment.Right
        ui:inline_icon(head, "target", 18).Position = UDim2.fromOffset(11, 22)
        hud:label(head, "Snipe Macro", 35, 12, 110, 15, nil, true)
        hud.phase = hud:label(head, "Idle", 145, 12, 65, 13, right, true)
        hud.rangeLbl = hud:label(detail, "Range -", 14, 10, 120, 14, nil, true)
        hud.stageLbl = hud:label(detail, "S1", 138, 10, 106, 13, right, true)
        hud.rangeBar = hud:meter(detail, 14, 34, 230)
        hud:label(detail, "Kills", 14, 44, 70, 12)
        hud.killsLbl = hud:label(detail, "0", 14, 62, 74, 14, nil, true)
        hud:label(detail, "x2 Boost", 90, 44, 70, 12)
        hud.boostLbl = hud:label(detail, "0", 90, 62, 74, 14, nil, true)
        hud:label(detail, "Money/s", 166, 44, 78, 12)
        hud.incLbl = hud:label(detail, "-", 166, 62, 78, 14, nil, true)
        hud:label(detail, "InRange", 14, 88, 60, 12)
        hud.inRangeLbl = hud:label(detail, "-", 76, 88, 168, 13, right, true)
        hud:label(detail, "Target", 14, 108, 60, 12)
        hud.targetLbl = hud:label(detail, "-", 76, 108, 168, 13, right, true)
        hud:label(detail, "Upgrade", 14, 128, 60, 12)
        hud.upgLbl = hud:label(detail, "-", 76, 128, 168, 13, right, true)
        state.hud = hud
        hud:set_visible(state.cfg.hudOn)
    end

    -- 1. Snipe Tab
    local function buildSnipeTab()
        local gSnipe = snipeTab:create_group("Auto Snipe Macro (Pure Input)", "left")
        toggle(gSnipe, "snipeMacro", "Enable Snipe Macro", function(v)
            state.cfg.snipeMacro = v
            if not v then
                state.aimTarget = nil
                state.aimLockedSince = 0
                updateLockHighlight(nil)
            end
        end, "Stand on Shooting Line; aims & clicks via real input (zero remotes)")
        state.uiChk.macroMode = gSnipe:create_dropdown(nil, {
            title = "Macro Mode",
            options = { "Smooth Aim + Fire", "Triggerbot Only" },
            default = state.cfg.macroMode,
            callback = function(v) state.cfg.macroMode = v end,
        })
        toggle(gSnipe, "autoScope", "Auto Open Scope (Walk Step)", function(v)
            state.cfg.autoScope = v
        end, "Steps slightly off & back onto Shooting Line if Scope is closed")
        toggle(gSnipe, "includeFlyers", "Include Flyers (Lead Aim)", function(v)
            state.cfg.includeFlyers = v
        end, "Smoothly leads & clicks flying ShotTarget bonuses via pure input")
        toggle(gSnipe, "autoSkipCutscene", "Auto Skip Cutscenes (Space)", function(v)
            state.cfg.autoSkipCutscene = v
        end, "Sends Space / click to skip Shot, Hatch, Boost & Sleigh cutscenes")
        slider(gSnipe, "aimSmooth", "Aim Smoothness", 0.05, 0.45, 0.01, false, "", function(v)
            state.cfg.aimSmooth = v
        end)
        slider(gSnipe, "aimLead", "Velocity Lead", 0.00, 0.25, 0.01, false, "s", function(v)
            state.cfg.aimLead = v
        end)
        slider(gSnipe, "shotInterval", "Shot Interval", 0.40, 1.50, 0.05, false, "s", function(v)
            state.cfg.shotInterval = v
        end)

        local gFilt = snipeTab:create_group("Target Filters & Telemetry", "right")
        lblLive = gFilt:create_label(nil, { title = "Telemetry", text = "loading..." })
        lblStats = gFilt:create_label(nil, { title = "Stats & Log", text = "loading..." })
        state.uiChk.snipeMode = gFilt:create_dropdown(nil, {
            title = "Target Priority",
            options = { "Best", "Rarest", "Farthest" },
            default = state.cfg.snipeMode,
            callback = function(v) state.cfg.snipeMode = v end,
        })
        state.uiChk.minRarity = gFilt:create_dropdown(nil, {
            title = "Min Rarity Filter",
            options = { "Any", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" },
            default = state.cfg.minRarity,
            callback = function(v) state.cfg.minRarity = v end,
        })
        toggle(gFilt, "mutatedOnly", "Mutated Animals Only", function(v)
            state.cfg.mutatedOnly = v
        end, "Only targets animals carrying a mutation attribute")
        slider(gFilt, "minStage", "Min Stage Filter", 1, 18, 1, true, "+", function(v)
            state.cfg.minStage = math.floor(v + 0.5)
        end)
    end

    -- 2. Train & Cycle Tab
    local function buildTrainTab()
        local gCycle = trainTab:create_group("Auto Cycle (Legit Walk)", "left")
        gCycle:create_button(nil, {
            title = "Apply OP Legit Preset (1-Click)",
            button_text = "Activate OP",
            callback = function()
                local c = state.cfg
                c.hudOn = true
                c.autoCycle = true
                c.schedulePaused = false
                c.preferAdminAfk = true
                c.showWalkPath = true
                c.rareInterrupt = true
                c.rareMinRank = 6
                c.snipeDur = 45
                c.snipeUnit = "Seconds"
                c.trainDur = 35
                c.trainUnit = "Seconds"
                c.autoAfkBoost = true
                c.boostDelay = 0.22
                c.autoEquipBest = true
                c.equipEvery = 30
                c.autoTreasure = true
                c.autoRift = true
                c.autoRiftDisc = true
                c.includeFlyers = true
                c.autoSkipCutscene = true
                c.autoScope = true
                c.macroMode = "Smooth Aim + Fire"
                c.snipeMode = "Best"
                c.minRarity = "Any"
                c.mutatedOnly = false
                c.aimSmooth = 0.26
                c.aimLead = 0.08
                c.shotInterval = 0.45
                c.targetHighlight = true
                c.espAnimals = true
                c.espInRangeOnly = true
                c.espWorldEvents = true
                c.espRift = true
                c.espChest = true
                c.autoFreeChest = true
                c.rareSpawnAlert = true
                c.upgradeAlerts = true
                c.humanize = true
                c.antiAfk = true
                state.cyclePhase = lp:GetAttribute("OnScopeLine") == true and "Snipe" or "Train"
                state.cycleSwitchAt = 0
                if state.hud then state.hud:set_visible(true) end
                if syncUiFromCfg then syncUiFromCfg() end
                scanExistingAfkTaps()
                toast("OP Legit Preset Activated!")
            end,
        })
        toggle(gCycle, "hudOn", "Show Mini HUD", function(v)
            state.cfg.hudOn = v
            if state.hud then state.hud:set_visible(v) end
        end, "Floating session analytics card")
        toggle(gCycle, "autoCycle", "Auto Cycle (Legit Walk)", function(v)
            state.cfg.autoCycle = v
            if v then
                state.cfg.autoAfkBoost = true
                state.cyclePhase = lp:GetAttribute("OnScopeLine") == true and "Snipe" or "Train"
                state.cycleSwitchAt = 0
                if syncUiFromCfg then syncUiFromCfg() end
                scanExistingAfkTaps()
                toast("Legit Auto Cycle ON")
            else
                state.cfg.snipeMacro = false
                state.rareActive = false
                clearWalkPath()
                if syncUiFromCfg then syncUiFromCfg() end
            end
        end, "Walks naturally between Shooting Line & AFK Station")
        toggle(gCycle, "schedulePaused", "Pause Schedule", function(v)
            state.cfg.schedulePaused = v
            if v then
                state.cfg.snipeMacro = false
                clearWalkPath()
                if syncUiFromCfg then syncUiFromCfg() end
            end
        end, "Temporarily pauses Auto Cycle without resetting settings")
        toggle(gCycle, "preferAdminAfk", "Prefer Admin Station", function(v)
            state.cfg.preferAdminAfk = v
        end, "Walks to Admin AFK Station first when available")
        toggle(gCycle, "showWalkPath", "Path Visualisation", function(v)
            state.cfg.showWalkPath = v
            if not v then clearWalkPath() end
        end, "Draws glowing waypoints along the walking path")
        toggle(gCycle, "rareInterrupt", "Rare Interrupt (Legit Walk)", function(v)
            state.cfg.rareInterrupt = v
        end, "Walks from AFK Station to Shooting Line when a rare animal is in range")
        slider(gCycle, "rareMinRank", "Rare Min Tier", 4, 12, 1, true, "+", function(v)
            state.cfg.rareMinRank = math.floor(v + 0.5)
        end)
        slider(gCycle, "snipeDur", "Shoot Duration", 1, 60, 1, true, "", function(v)
            state.cfg.snipeDur = math.floor(v + 0.5)
        end)
        state.uiChk.snipeUnit = gCycle:create_dropdown(nil, {
            title = "Shoot Duration Unit",
            options = { "Seconds", "Minutes", "Hours" },
            default = state.cfg.snipeUnit,
            callback = function(v) state.cfg.snipeUnit = v end,
        })
        slider(gCycle, "trainDur", "Train Duration", 1, 60, 1, true, "", function(v)
            state.cfg.trainDur = math.floor(v + 0.5)
        end)
        state.uiChk.trainUnit = gCycle:create_dropdown(nil, {
            title = "Train Duration Unit",
            options = { "Seconds", "Minutes", "Hours" },
            default = state.cfg.trainUnit,
            callback = function(v) state.cfg.trainUnit = v end,
        })

        local gAfk = trainTab:create_group("AFK Boost, Pets & Upgrades", "right")
        toggle(gAfk, "autoAfkBoost", "Auto Click x2 Boost", function(v)
            state.cfg.autoAfkBoost = v
            if v then scanExistingAfkTaps() end
        end, "Pure mouse/touch tap on AfkStation Tap button (zero remotes)")
        slider(gAfk, "boostDelay", "Boost Reaction Delay", 0.15, 0.80, 0.02, false, "s", function(v)
            state.cfg.boostDelay = v
        end)
        toggle(gAfk, "autoEquipBest", "Auto Equip Best (UI Macro)", function(v)
            state.cfg.autoEquipBest = v
            if v then state.nextEquipAt = 0 end
        end, "Opens Animals menu & clicks EQUIP BEST via real input")
        slider(gAfk, "equipEvery", "Equip Best Interval", 15, 120, 5, true, "s", function(v)
            state.cfg.equipEvery = math.floor(v + 0.5)
        end)
        gAfk:create_button(nil, {
            title = "Equip Best Now (UI Macro)",
            button_text = "Equip",
            callback = function()
                task.spawn(function()
                    local _, m = equipBestMacro()
                    toast(m)
                end)
            end,
        })
        toggle(gAfk, "autoBuyPopup", "Auto Buy Upgrade Popup (UI)", function(v)
            state.cfg.autoBuyPopup = v
        end, "Clicks BUY when UpgradePopup appears (pure input)")
        toggle(gAfk, "autoFreeChest", "Auto Claim Free Chest (Walk)", function(v)
            state.cfg.autoFreeChest = v
        end, "Walks naturally to Free Chest when unclaimed during Auto Cycle")
    end

    -- 3. Rift Tab (Dedicated Gold Mine Rift menu — all 3 phases!)
    local function buildRiftTab()
        local gRift = riftTab:create_group("Gold Mine Rift (3-Phase Macro)", "left")
        lblRiftLive = gRift:create_label(nil, { title = "Rift Status", text = "loading..." })
        toggle(gRift, "autoRift", "Phase 1: Auto Shoot Goblins", function(v)
            state.cfg.autoRift = v
            if not v then updateLockHighlight(nil) end
        end, "Smoothly aims & shoots Goblins while GoldMineShooting is active")
        toggle(gRift, "autoRiftMine", "Phase 2: Auto Mine Ice (Flamethrower)", function(v)
            state.cfg.autoRiftMine = v
            if not v then
                setRiftFlameHold(false)
                setCamTurnKey(nil)
                state.activeSpike = nil
                updateLockHighlight(nil)
            end
        end, "Pathfinds & jumps across terrain to intact Ice Spikes, aims cursor & melts")
        toggle(gRift, "autoRiftCollect", "Phase 3: Auto Collect Coin Press", function(v)
            state.cfg.autoRiftCollect = v
        end, "Walks to Coin Press & triggers COLLECT when Tank reaches threshold")
        slider(gRift, "riftCollectPct", "Collect Tank Threshold", 25, 100, 5, true, "%", function(v)
            state.cfg.riftCollectPct = math.floor(v + 0.5)
        end)
        toggle(gRift, "autoRiftDisc", "Auto Hold Disc Button", function(v)
            state.cfg.autoRiftDisc = v
            if not v then setRiftDiscHold(false) end
        end, "Holds GoldMineHud Disc [HOLD] button automatically when shown")
        gRift:create_button(nil, {
            title = "Walk & Collect Coin Press Now",
            button_text = "Collect",
            callback = function()
                task.spawn(function()
                    local _, m = walkAndCollectCoinPress()
                    toast(m)
                end)
            end,
        })

        local gRiftVis = riftTab:create_group("Rift ESP & Alerts", "right")
        toggle(gRiftVis, "espRift", "Rift Targets, Ice & Coin Press ESP", function(v)
            state.cfg.espRift = v
        end, "Highlights Goblins, nearest Ice Spikes & Coin Press Tank %")
        toggle(gRiftVis, "riftAlert", "Rift Portal Open Alert", function(v)
            state.cfg.riftAlert = v
        end, "Toast notification when GoldMineRift portal opens")
    end

    -- 4. Chest Tab (Dedicated Treasure Chest Portal menu!)
    local function buildChestTab()
        local gChest = chestTab:create_group("Treasure Chest Portal (Pure Input)", "left")
        lblChestLive = gChest:create_label(nil, { title = "Chest Status", text = "loading..." })
        toggle(gChest, "autoTreasure", "Auto Treasure Chest (Walk + Melee)", function(v)
            state.cfg.autoTreasure = v
            if not v then updateLockHighlight(nil) end
        end, "Walks naturally to nearest TreasureTargets Aim & swings melee")
        slider(gChest, "chestMeleeRange", "Melee Reach", 6, 16, 1, true, "m", function(v)
            state.cfg.chestMeleeRange = math.floor(v + 0.5)
        end)
        slider(gChest, "chestClickDelay", "Melee Click Interval", 0.12, 0.40, 0.02, false, "s", function(v)
            state.cfg.chestClickDelay = v
        end)

        local gChestVis = chestTab:create_group("Chest ESP", "right")
        toggle(gChestVis, "espChest", "Treasure Pile ESP", function(v)
            state.cfg.espChest = v
        end, "Shows gold pile waypoints inside the Treasure Chest arena")
    end

    -- 5. Visuals Tab
    local function buildVisualsTab()
        local gEsp = visualsTab:create_group("Animal & World ESP", "left")
        toggle(gEsp, "espAnimals", "Animal ESP", function(v)
            state.cfg.espAnimals = v
        end, "Name, tier, stage, distance (read-only)")
        toggle(gEsp, "espInRangeOnly", "In-Range Only", function(v)
            state.cfg.espInRangeOnly = v
        end)
        toggle(gEsp, "espRareOnly", "Rare+ Tiers Only", function(v)
            state.cfg.espRareOnly = v
        end)
        toggle(gEsp, "espWorldEvents", "World Event & Free Chest ESP", function(v)
            state.cfg.espWorldEvents = v
        end, "Waypoints for GoldMineRift, TreasureChest, Frost Machine & Free Chest")
        toggle(gEsp, "targetHighlight", "Locked Target Highlight", function(v)
            state.cfg.targetHighlight = v
            if not v then updateLockHighlight(nil) end
        end, "Glowing highlight on the target currently locked by macro")
        toggle(gEsp, "rareSpawnAlert", "Rare Spawn Alerts", function(v)
            state.cfg.rareSpawnAlert = v
        end, "Toast notification when a rare animal spawns")
        toggle(gEsp, "upgradeAlerts", "Upgrade Ready Alerts", function(v)
            state.cfg.upgradeAlerts = v
        end, "Notifies when you can afford the next Gun, Farm, or AFK upgrade")

        local gVis = visualsTab:create_group("Lighting & Performance", "right")
        toggle(gVis, "afkLowPower", "AFK Low-Power (3D Off in Train)", function(v)
            state.cfg.afkLowPower = v
            if not v then set3dRender(false) end
        end, "Disables 3D rendering only while sitting in AFK Station")
        if state.cfg.afkLowPower then
            state.cfg.afkLowPower = false
            if state.uiChk.afkLowPower then state.uiChk.afkLowPower:set_value(false, true) end
        end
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
            if state.cfg.fovOn then applyFov() end
        end)
    end

    -- 6. Utility Tab
    local function buildUtilityTab()
        local gPlat = utilTab:create_group("Platform & Safety", "left")
        state.uiChk.inputPlatform = gPlat:create_dropdown(nil, {
            title = "Input Platform",
            options = { "Auto", "PC (Mouse)", "Mobile (Touch)" },
            default = state.cfg.inputPlatform,
            callback = function(v) state.cfg.inputPlatform = v end,
        })
        toggle(gPlat, "humanize", "Humanize Timing & Aim", function(v)
            state.cfg.humanize = v
        end, "Adds natural click jitter, reaction variance & aim offset")
        toggle(gPlat, "antiAfk", "Anti-AFK", function(v)
            state.cfg.antiAfk = v
        end, "Prevents 20m idle kick")
        gPlat:create_button(nil, {
            title = "Emergency Release Inputs",
            button_text = "Release",
            callback = function()
                releaseAllInputs()
                toast("Released all macro inputs")
            end,
        })

        local gCfg = utilTab:create_group("Config & Server", "right")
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
        gCfg:create_button(nil, {
            title = "Rejoin Server",
            button_text = "Rejoin",
            callback = function()
                pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, game.JobId, lp)
                toast("Rejoining server...")
            end,
        })
        gCfg:create_button(nil, {
            title = "Server Hop (Low Pop)",
            button_text = "Hop",
            callback = function()
                task.spawn(function()
                    local _, m = serverHop()
                    toast(m)
                end)
            end,
        })
    end

    buildSnipeTab()
    buildTrainTab()
    buildRiftTab()
    buildChestTab()
    buildVisualsTab()
    buildUtilityTab()

    ui:create_settings({
        version = "v" .. state.version:match("[%d.]+$"),
        description = "Legit Pure-Input Macro for Snipe For Animals (AFK x2 Boost, Smooth Aim / Triggerbot, Animal ESP, Zero Remotes).",
    })
end

-- =========================================================================
-- Background Loops & Events
-- =========================================================================

conn(lp.Idled:Connect(function()
    if not state.cfg.antiAfk then
        return
    end
    local ok, vu = pcall(game.GetService, game, "VirtualUser")
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end))

task.spawn(function()
    while alive() do
        if isInGoldMineRift() and (state.cfg.autoRift or state.cfg.autoRiftMine or state.cfg.autoRiftCollect) then
            -- Phase 3: Tank Full -> Walk (with Pathfinding & Jump) to Coin Press & COLLECT
            local pressPct = (tonumber(lp:GetAttribute("GMPress")) or 0) * 100
            local collectAt = math.clamp(tonumber(state.cfg.riftCollectPct) or 98, 25, 100)
            if state.cfg.autoRiftCollect and lp:GetAttribute("GMStep") == "Mine" and not state.riftCollecting and not isUserPressingMove() and pressPct >= collectAt then
                pcall(walkAndCollectCoinPress)
            elseif state.cfg.autoRiftMine and lp:GetAttribute("GMStep") == "Mine" and hasFlamethrowerInHand() and isFlamethrowerFuelled() and not state.riftCollecting and not state.walking and not isUserPressingMove() then
                -- Phase 2: Multi-level Pathfinding + Jump to best intact Ice Spike
                local sp = findBestIceSpike()
                state.activeSpike = sp
                if sp and not isInFlameMeltRange(sp) then
                    setRiftFlameHold(false)
                    setCamTurnKey(nil)
                    local reached = walkNaturallyTo(sp.standPos, function()
                        if not state.cfg.autoRiftMine or lp:GetAttribute("GMStep") ~= "Mine" then return true end
                        if not isSpikeIntact(sp.index) then return true end
                        local curPct = (tonumber(lp:GetAttribute("GMPress")) or 0) * 100
                        if state.cfg.autoRiftCollect and curPct >= collectAt then return true end
                        return isInFlameMeltRange(sp)
                    end, string.format("%s (L%d)", sp.name, sp.level), true, true)
                    if not reached and alive() and isSpikeIntact(sp.index) and not isUserPressingMove() then
                        state.spikeSkipUntil[sp.name] = os.clock() + 14
                        state.activeSpike = nil
                    end
                end
            end
            task.wait(0.20)
        elseif state.cfg.autoTreasure and isInTreasureChest() then
            pcall(stepTreasureChestMacro)
            local base = math.clamp(tonumber(state.cfg.chestClickDelay) or 0.20, 0.12, 0.40)
            local cd = state.cfg.humanize and (base + math.random(-20, 50) * 0.001) or base
            task.wait(math.max(0.10, cd))
        elseif state.cfg.autoCycle and not state.cfg.schedulePaused and not state.walking and not isUserPressingMove() then
            local now = os.clock()
            local snipeLen = durationSeconds(state.cfg.snipeDur, state.cfg.snipeUnit)
            local trainLen = durationSeconds(state.cfg.trainDur, state.cfg.trainUnit)
            if state.cycleSwitchAt == 0 then
                state.cycleSwitchAt = now + (state.cyclePhase == "Snipe" and snipeLen or trainLen)
            end
            if state.cyclePhase == "Snipe" then
                if lp:GetAttribute("OnScopeLine") ~= true then
                    state.cfg.snipeMacro = false
                    walkNaturallyTo(getScopeLinePos(), function()
                        return lp:GetAttribute("OnScopeLine") == true
                    end, "Shooting Line")
                end
                if alive() and state.cfg.autoCycle and not state.cfg.schedulePaused and lp:GetAttribute("OnScopeLine") == true then
                    if not state.cfg.snipeMacro then
                        state.cfg.snipeMacro = true
                        if syncUiFromCfg then syncUiFromCfg() end
                    end
                    if now >= state.cycleSwitchAt then
                        state.cfg.snipeMacro = false
                        if syncUiFromCfg then syncUiFromCfg() end
                        if isScopeActive() then
                            leaveScopeMacro()
                        end
                        if state.cfg.autoEquipBest then
                            equipBestMacro()
                            state.nextEquipAt = os.clock() + state.cfg.equipEvery
                        end
                        if state.cfg.autoFreeChest and lp:GetAttribute("FreeChestClaimed") ~= true then
                            tryClaimFreeChestWalk()
                        end
                        state.cyclePhase = "Train"
                        local j = state.cfg.humanize and math.random(-5, 8) or 0
                        state.cycleSwitchAt = os.clock() + math.max(10, trainLen + j)
                    end
                end
            else
                if state.cfg.snipeMacro then
                    state.cfg.snipeMacro = false
                    if syncUiFromCfg then syncUiFromCfg() end
                end
                if isScopeActive() then
                    leaveScopeMacro()
                end
                if lp:GetAttribute("AfkTraining") ~= true then
                    local afkPos = findMyAfkPos()
                    if afkPos then
                        walkNaturallyTo(afkPos, function()
                            return lp:GetAttribute("AfkTraining") == true
                        end, "AFK Station")
                    end
                end
                -- Rare Interrupt (Legit Walk): if a rare animal is in range during AFK Train, walk to line & snipe it
                if alive() and state.cfg.autoCycle and not state.cfg.schedulePaused and state.cfg.rareInterrupt and now >= state.rareReadyAt then
                    local rareM = findRareInRange()
                    if rareM then
                        state.rareActive = true
                        state.rareReadyAt = now + 22
                        local arrived = walkNaturallyTo(getScopeLinePos(), function()
                            return lp:GetAttribute("OnScopeLine") == true
                        end, "Rare Snipe")
                        if alive() and arrived and state.cfg.autoCycle and not state.cfg.schedulePaused then
                            state.rareInterrupted += 1
                            state.cfg.snipeMacro = true
                            if syncUiFromCfg then syncUiFromCfg() end
                            local deadline = os.clock() + 8
                            local killsBefore = state.kills
                            while alive() and state.cfg.autoCycle and not state.cfg.schedulePaused and os.clock() < deadline and state.kills == killsBefore and rareM.Parent do
                                task.wait(0.25)
                            end
                            state.cfg.snipeMacro = false
                            if syncUiFromCfg then syncUiFromCfg() end
                            if isScopeActive() then
                                leaveScopeMacro()
                            end
                        end
                        state.rareActive = false
                    end
                end
                if alive() and state.cfg.autoCycle and not state.cfg.schedulePaused and now >= state.cycleSwitchAt then
                    state.cyclePhase = "Snipe"
                    local j = state.cfg.humanize and math.random(-5, 8) or 0
                    state.cycleSwitchAt = os.clock() + math.max(10, snipeLen + j)
                end
            end
        end
        task.wait(0.35)
    end
end)

task.spawn(function()
    while alive() do
        pcall(stepEsp)
        if state.cfg.autoSkipCutscene then
            pcall(trySkipCutsceneMacro)
        end
        if state.cfg.autoBuyPopup then
            pcall(tryBuyUpgradePopupMacro)
        end
        task.wait(0.25)
    end
end)

task.spawn(function()
    while alive() do
        local scopeUse = tonumber(lp:GetAttribute("ScopeUse")) or 0
        local stage = tonumber(lp:GetAttribute("ReachStage")) or 1
        local inc = tonumber(lp:GetAttribute("PetIncome")) or 0
        local upgReady = nextReadyUpgrade()
        if upgReady and state.cfg.upgradeAlerts and upgReady ~= state.lastUpgradeAlert then
            state.lastUpgradeAlert = upgReady
            if ui then
                pcall(function()
                    ui:notify({ title = "Upgrade Ready", text = "Can afford: " .. upgReady, duration = 3.5 })
                end)
            end
        elseif not upgReady then
            state.lastUpgradeAlert = ""
        end

        if state.hud then
            pcall(function()
                local h = state.hud
                local ph = isInGoldMineRift() and "Rift" or (isInTreasureChest() and "Chest" or (state.rareActive and "Rare!" or (state.walking and "Walk" or (state.cfg.snipeMacro and "Snipe" or (state.cfg.autoAfkBoost and "Train" or "Idle")))))
                local phStyle = (ph == "Snipe" or ph == "Train" or ph == "Rare!" or ph == "Chest" or ph == "Rift") and "success" or nil
                h:status(h.phase, ph, phStyle)
                h.rangeLbl.Text = string.format("Range %d%%", math.floor(scopeUse * 100 + 0.5))
                h.stageLbl.Text = "Stage " .. tostring(stage)
                h.rangeBar(math.clamp(scopeUse, 0, 1))
                local elapsedHr = math.max((os.clock() - state.sessionStart) / 3600, 1 / 60)
                h.killsLbl.Text = string.format("%d (%.0f/h)", state.kills, state.kills / elapsedHr)
                h.boostLbl.Text = tostring(state.boostClicks)
                h.incLbl.Text = "+$" .. fmtNum(inc)
                h.inRangeLbl.Text = string.format("%d / %d", state.inRangeCount, state.totalHerdCount)
                h.targetLbl.Text = tostring(state.lastTargetName)
                h.upgLbl.Text = upgReady and ("READY: " .. upgReady) or "None"
            end)
        end

        if lblLive then
            pcall(function()
                lblLive:set_text(string.format(
                    "Range: %d%% (%d pts · S%d) | Line: %s | Scope: %s | InRange: %d/%d | Kills: %d | x2: %d",
                    math.floor(scopeUse * 100 + 0.5),
                    tonumber(lp:GetAttribute("ScopePoints")) or 0,
                    stage,
                    lp:GetAttribute("OnScopeLine") == true and "YES" or "NO",
                    isScopeActive() and "ON" or "OFF",
                    state.inRangeCount,
                    state.totalHerdCount,
                    state.kills,
                    state.boostClicks
                ))
            end)
        end
        if lblRiftLive then
            pcall(function()
                local riftObj = workspace:FindFirstChild("GoldMineRift")
                local riftOpen = riftObj and riftObj:GetAttribute("Open") == true
                local pct = math.floor((tonumber(lp:GetAttribute("GMPress")) or 0) * 100 + 0.5)
                local pay = fmtNum(lp:GetAttribute("GMPressPayout"))
                local gmStep = tostring(lp:GetAttribute("GMStep") or "None")
                local bits = tostring(lp:GetAttribute("GMSpikes") or "")
                local intact = 0
                for i = 1, #bits do
                    if bits:sub(i, i) ~= "0" then intact += 1 end
                end
                local flameTxt = state.flameHeld and "ON" or (hasFlamethrowerInHand() and not isFlamethrowerFuelled() and "UNLIT" or "OFF")
                local tgtTxt = state.activeSpike and string.format("%s (L%d)", state.activeSpike.name, state.activeSpike.level) or "-"
                lblRiftLive:set_text(string.format(
                    "In Rift: %s (%s) | Portal: %s | Spikes: %d/%d\nTank: %d%% (+%s) | Gold: %s | Flame: %s | Tgt: %s",
                    isInGoldMineRift() and "YES" or "NO",
                    state.riftCollecting and "Collect" or gmStep,
                    riftOpen and "OPEN" or "CLOSED",
                    intact,
                    math.max(#bits, 40),
                    pct,
                    pay,
                    fmtNum(lp:GetAttribute("GoblinGold")),
                    flameTxt,
                    tgtTxt
                ))
            end)
        end
        if lblChestLive then
            pcall(function()
                local tt = workspace:FindFirstChild("TreasureTargets")
                local count = 0
                if tt then
                    for _, c in ipairs(tt:GetChildren()) do
                        if c:IsA("BasePart") and c.Name == "Aim" then count += 1 end
                    end
                end
                local _, dist = findNearestTreasureAim()
                lblChestLive:set_text(string.format(
                    "In Chest Portal: %s | Piles Left: %d | Nearest: %s",
                    isInTreasureChest() and "YES" or "NO",
                    count,
                    dist and (tostring(math.floor(dist + 0.5)) .. "m") or "-"
                ))
            end)
        end
        if lblStats then
            pcall(function()
                local logTxt = #state.targetLog > 0 and table.concat(state.targetLog, ", ") or "-"
                lblStats:set_text(string.format(
                    "Money: $%s (+$%s/s) | Gun #%d | Farm %d | AFK %d | Flyers: %d\nLog: %s",
                    fmtNum(lp:GetAttribute("Money")),
                    fmtNum(inc),
                    tonumber(lp:GetAttribute("GunId")) or 1,
                    tonumber(lp:GetAttribute("FarmLevel")) or 1,
                    tonumber(lp:GetAttribute("AfkTargetLevel")) or 1,
                    state.flyersShot,
                    logTxt
                ))
            end)
        end
        if state.cfg.afkLowPower then
            set3dRender(lp:GetAttribute("AfkTraining") == true and not state.walking and not state.rareActive)
        elseif state.render3dOff then
            set3dRender(false)
        end
        if state.cfg.autoEquipBest and not state.cfg.autoCycle and not state.equipBusy and os.clock() >= state.nextEquipAt then
            local okEq = equipBestMacro()
            if okEq then
                local j = state.cfg.humanize and math.random(2, 8) or 0
                state.nextEquipAt = os.clock() + state.cfg.equipEvery + j
            end
        end
        task.wait(1.0)
    end
end)

do
    local spawnRem = remote("SpawnAnnounce")
    if spawnRem and spawnRem:IsA("RemoteEvent") then
        conn(spawnRem.OnClientEvent:Connect(function(animalId)
            if not alive() or not state.cfg.rareSpawnAlert then
                return
            end
            local tier, shown = "Rare", tostring(animalId)
            if eggsMod and type(eggsMod.tierOf) == "function" then
                local okT, v = pcall(eggsMod.tierOf, animalId)
                if okT and v ~= nil then tier = tostring(v) end
            end
            if eggsMod and type(eggsMod.shown) == "function" then
                local okS, v = pcall(eggsMod.shown, animalId)
                if okS and v ~= nil then shown = tostring(v) end
            end
            if ui then
                pcall(function()
                    ui:notify({ title = "Rare Spawn", text = tier .. " " .. shown, duration = 4 })
                end)
            end
        end))
    end
    local riftObj = workspace:FindFirstChild("GoldMineRift")
    if riftObj then
        conn(riftObj:GetAttributeChangedSignal("Open"):Connect(function()
            if alive() and state.cfg.riftAlert and riftObj:GetAttribute("Open") == true and ui then
                pcall(function()
                    ui:notify({ title = "Gold Mine Rift", text = "Rift Portal OPEN! (" .. tostring(riftObj:GetAttribute("Stage") or "Event") .. ")", duration = 5 })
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
    pcall(releaseAllInputs)
    pcall(espClearAll)
    pcall(clearWalkPath)
    pcall(updateLockHighlight, nil)
    if state.render3dOff then pcall(set3dRender, false) end
    pcall(function()
        state.cfg.noFog, state.cfg.fullbright = false, false
        applyLighting()
    end)
    pcall(function()
        state.cfg.fovOn = false
        applyFov()
    end)
    for _, c in ipairs(state.conns) do
        pcall(function() c:Disconnect() end)
    end
    state.conns = {}
    state.hud = nil
    if env.NSMW_SNIPE == state then
        env.NSMW_SNIPE = nil
    end
    if ui and ui.unload then
        pcall(function() ui:unload() end)
    end
end

pcall(loadConfig)
pcall(watchAfkBoost)
say("hub ready " .. tostring(state.version) .. " (gen " .. tostring(myGen) .. ")")
return { version = state.version, unload = state.unload }
