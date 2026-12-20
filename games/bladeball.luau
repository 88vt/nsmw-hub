-- NSMW · Blade Ball
-- Autoparry sends real F keypresses by default; use at your own risk.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local UIS = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
local lp = Players.LocalPlayer
while not lp do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    lp = Players.LocalPlayer
end
local G = getgenv()

local headlessMode = G.BBAP_HEADLESS == true

local defaults = {

    enabled = true,
    fpsCap = 240,
    fflags = true,

    ttrLo = 0.05,
    ttrHi = 0.21,
    minClosing = 12,
    minNet = 25,
    contactMargin = 2.5,
    shield = 0.55,
    whiffLock = 2.10,
    holdMs = 12,
    fitWindow = 0.25,
    fitMin = 3,
    sampleDt = 0.012,
    targetStable = 0.08,
    stableNear = 0.04,
    rearmDist = 12,
    maxPressDist = 80,

    fastPressDist = 80,

    -- Client interpolation lags the replicated ball; timing math scales this by speed.
    renderLag = 0.07,
    latPad = 0.0,

    commitDist = 40,
    commitLead = 0.32,
    fastLead = 0.10,

    parryDistance = 0,
    cooldownMs = 350,
    cooldownGuard = true,
    minReactionMs = 0,
    pingOverride = 0,
    jitter = 0.004,
    skipChance = 0.0,
    cooldownJitterPct = 5,

    pressMode = "Predictive",
    triggerTime = 0.10,
    curveDir = "Camera",

    clashSpam = true,
    clashDist = 24,
    clashEnemyDist = 16,
    clashSpacing = false,
    clashAbility = true,

    manualSpamKey = Enum.KeyCode.X,
    autoSpam = false,
    autoSpamDist = 26,
    spamIntervalMs = 16,

    autoAbility = false,
    abilityMode = "Defensive",
    abilityDist = 48,
    abilityMinSpeed = 110,

    espPlayers = false,
    espAbility = true,
    espBalls = false,
    espRangeRing = false,
    espMaxDist = 320,

    autoFollow = false,
    followDist = 22,
    antiAfk = true,
    codeInput = "",

    korblox = false,
    headless = false,
    darkAngelWings = false,
    fakeStreak = false,
    fakeStreakValue = 999,
    visualSword = false,
    visualSwordName = "",
    visualSwordAudio = true,
    visualExplosion = false,
    visualExplosionName = "",
    customFov = false,
    fovValue = 85,
    potatoMode = false,
}

local cfgFile = "nsmw_bladeball.json"
local json = game:GetService("HttpService")
local version, build = "v68", "r31"
local keyNames = { "X", "C", "V", "E", "R", "T", "LeftShift", "LeftControl" }

local function loadConfigFile()
    if type(readfile) ~= "function" then
        return nil
    end
    local ok, src = pcall(readfile, cfgFile)
    if not ok or type(src) ~= "string" or src == "" then
        return nil
    end
    local ok2, t = pcall(json.JSONDecode, json, src)
    if ok2 and type(t) == "table" then
        return t
    end
    warn("[nsmw] Invalid " .. cfgFile .. "; using defaults")
    return nil
end

local C = G.BBAP_CFG
if type(C) ~= "table" then
    C = {}
    G.BBAP_CFG = C
    local saved = loadConfigFile()
    if saved then
        for k, v in pairs(saved) do
            if defaults[k] ~= nil then
                if k == "manualSpamKey" then
                    if table.find(keyNames, v) then
                        C[k] = Enum.KeyCode[v]
                    end
                elseif type(v) == "number" and type(defaults[k]) == "number" then
                    if v >= 0 and v < math.huge and (k ~= "shield" or v >= 0.46)
                        and (k ~= "triggerTime" or v <= 0.20) and (k ~= "maxPressDist" or v <= 420)
                        and (k ~= "fastPressDist" or v <= 420) then
                        C[k] = v
                    end
                elseif type(v) == type(defaults[k]) then
                    C[k] = v
                end
            end
        end
    end
end
for k, v in pairs(defaults) do
    if C[k] == nil then
        C[k] = v
    end
end

local function saveConfigFile()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local data = {}
    for k in pairs(defaults) do
        data[k] = C[k]
    end
    local ok, err = pcall(function()
        data.manualSpamKey = C.manualSpamKey.Name
        writefile(cfgFile, json:JSONEncode(data))
    end)
    return ok, ok and "config saved" or tostring(err)
end

local function resetConfigDefaults()
    for k, v in pairs(defaults) do
        C[k] = v
    end
    if C.parryDistance <= 0 then
        C.parryDistance = workspace:GetAttribute("PARRY_RANGE") or 9.5
    end
    local ok, err = pcall(function()
        if type(isfile) ~= "function" or isfile(cfgFile) then
            delfile(cfgFile)
        end
    end)
    if not ok then
        return false, "defaults restored in memory; delete failed: " .. tostring(err)
    end
    return true, "defaults restored"
end
if C.parryDistance <= 0 then
    C.parryDistance = workspace:GetAttribute("PARRY_RANGE") or 9.5
end

local ST = {
    press = 0,
    deflect = 0,
    whiff = 0,
    death = 0,
    abort = 0,
    spam = 0,
    clash = 0,
    ability = 0,
    rejected = 0,
    panic = 0,
    ping = 0,
    lock = 0,
    range = C.parryDistance,
    last = "-",
    alive = false,
    mode = "Predictive",
    byReason = {},
}

local function bump(reason, field, n)
    local t = ST.byReason[reason]
    if not t then
        t = {}
        ST.byReason[reason] = t
    end
    t[field] = (t[field] or 0) + (n or 1)
end

local perfFFlags = {
    FFlagTaskSchedulerLimitTargetFpsTo2402 = "False",
    FIntRenderShadowIntensity = "0",
    FFlagDisablePostFx = "True",
    FIntDebugForceMSAASamples = "0",
    FIntFRMMinGrassDistance = "0",
    FIntFRMMaxGrassDistance = "0",
    DFIntCSGLevelOfDetailSwitchingDistance = "0",
    DFIntCSGLevelOfDetailSwitchingDistanceL12 = "0",
    DFIntCSGLevelOfDetailSwitchingDistanceL23 = "0",
    DFIntCSGLevelOfDetailSwitchingDistanceL34 = "0",
}

local function applyPerfFFlags()
    pcall(function()
        if type(setfpscap) == "function" then
            setfpscap(C.fpsCap)
        end
    end)
    if type(setfflag) ~= "function" then
        return 0
    end
    local applied = 0
    if pcall(setfflag, "DFIntTaskSchedulerTargetFps", tostring(C.fpsCap)) then
        applied += 1
    end
    for k, v in pairs(perfFFlags) do
        if pcall(setfflag, k, v) then
            applied += 1
        end
    end
    return applied
end

if C.fflags then
    applyPerfFFlags()
end

local LOG = G.BBLOG or {}
G.BBLOG = LOG
local function L(s)
    LOG[#LOG + 1] = string.format("%.2f %s", os.clock() % 10000, s)
    if #LOG > 500 then
        table.remove(LOG, 1)
    end
    ST.last = s
end

local function clearLog()
    table.clear(LOG)
    ST.last = "-"
end

local OLD = G.BBAP
if OLD and type(OLD.unload) == "function" then
    pcall(OLD.unload)
end
if G.BBAP_CONN then
    pcall(function()
        G.BBAP_CONN:Disconnect()
    end)
    G.BBAP_CONN = nil
end
pcall(function()
    VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
end)

local pressing, pressAt, lockUntil, readyAt, nextPressAt, deflectBypassUntil, lastDeflectAt = false, 0, 0, 0, 0, 0, 0
local clashState = { flipAt = 0, flips = 0, activeUntil = 0, strafeSign = 1, strafeAt = 0, lastJumpAt = 0 }
local pending = nil
local recentDeflects = setmetatable({}, { __mode = "k" })
local hist = {}
local bstate = {}
local lastNear, prevNear = {}, {}
local lastDiag = 0
local lastPing = 0
local lastHp, lastAlive = nil, false
local lastPressInfo = nil
local deathHits = 0

local conns = {}
local function track(conn)
    if conn then
        conns[#conns + 1] = conn
    end
    return conn
end

local baseLat = 0.036
local latency = baseLat
local pingMs = 0
local pingJitterSec = 0
local empLat = nil
local pingSamples = {}

local function recomputeLatency()
    local base = math.clamp(pingMs * 0.00080, 0.012, 0.42)
    local combined = base + pingJitterSec
    if empLat and C.pingOverride <= 0 then
        -- Blend empirical close-range deflect RTT gently (30%) to auto-calibrate executor/server overhead
        local empEst = math.clamp(empLat * 0.65, 0.015, 0.42)
        combined = math.max(combined, combined * 0.70 + empEst * 0.30)
    end
    latency = math.clamp(combined, 0.012, 0.42)
end

local function refreshPing()
    if C.pingOverride > 0 then
        pingMs = C.pingOverride
        pingJitterSec = 0
        recomputeLatency()
        ST.ping = pingMs
        return
    end
    local ok, p = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(p) == "number" and p > 0 then
        pingSamples[#pingSamples + 1] = p
        if #pingSamples > 10 then
            table.remove(pingSamples, 1)
        end

        local s = table.clone(pingSamples)
        table.sort(s)
        local n = #s
        local p50 = s[math.clamp(math.floor(n * 0.5) + 1, 1, n)] or p
        local p75 = s[math.clamp(math.ceil(n * 0.75), 1, n)] or p
        local p90 = s[math.clamp(math.ceil(n * 0.90), 1, n)] or p
        pingMs = p75
        -- Add half of the (p90 - p50) spread so spiky Wi-Fi gets automatic extra lead
        pingJitterSec = math.clamp((p90 - p50) * 0.0005, 0, 0.06)
        recomputeLatency()
    end
    ST.ping = pingMs
end

local function root()
    local ch = lp.Character
    if not ch or not ch.Parent then
        return nil
    end
    local h = ch:FindFirstChildOfClass("Humanoid")
    local r = ch:FindFirstChild("HumanoidRootPart")
    if not r or not h or h.Health <= 0 then
        return nil
    end
    if ch.Parent.Name == "Alive" then
        return r, h, workspace:FindFirstChild("Balls")
    end
    if ch.Parent.Name ~= "Dead" then return nil end
    local balls = workspace:FindFirstChild("TrainingBalls")
    local spawn = balls and workspace:FindFirstChild("Spawn")
    local lobby = spawn and spawn:FindFirstChild("LobbyTraining")
    local area = lobby and lobby:FindFirstChild("TrainingArea")
    if area and area:IsA("BasePart") then
        local p = area.CFrame:PointToObjectSpace(r.Position)
        local half = area.Size / 2
        if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
            return r, h, balls, true
        end
    end
    return nil
end

local function charAttr(name)
    local ch = lp.Character
    if not ch then
        return nil
    end
    local ok, v = pcall(function()
        return ch:GetAttribute(name)
    end)
    return ok and v or nil
end

local hookedHum = nil
local function hookDeath(ch)
    if not ch then
        return
    end
    task.spawn(function()
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if not hum then
            hum = ch:WaitForChild("Humanoid", 5)
        end
        if not hum or hum == hookedHum then
            return
        end
        hookedHum = hum
        track(hum.Died:Connect(function()
            deathHits = deathHits + 1
        end))
    end)
end

track(lp.CharacterAdded:Connect(function(ch)
    hookDeath(ch)
end))
if lp.Character then
    hookDeath(lp.Character)
end

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")

local curveModes = { "Camera", "Up", "Backwards", "Left", "Right", "Nearest", "Farthest", "Random" }
local curveModeSet = {}
for _, mode in ipairs(curveModes) do
    curveModeSet[mode] = true
end

local function curveMode()
    local mode = C.curveDir
    if curveModeSet[mode] then
        return mode
    end
    return "Camera"
end

local function pickCurveCFrame(cam, overrideMode)
    local mode = overrideMode or curveMode()
    if mode == "Random" then
        local dirs = { "Up", "Backwards", "Left", "Right" }
        mode = dirs[math.random(1, #dirs)]
    end
    if mode == "Camera" then
        return cam.CFrame
    end
    local pos = cam.CFrame.Position
    if mode == "Up" then
        return CFrame.lookAt(pos, pos + cam.CFrame.LookVector * 0.20 + Vector3.new(0, 1, 0))
    elseif mode == "Backwards" then
        return CFrame.lookAt(pos, pos - cam.CFrame.LookVector)
    elseif mode == "Left" then
        return CFrame.lookAt(pos, pos - cam.CFrame.RightVector + Vector3.new(0, 0.25, 0))
    elseif mode == "Right" then
        return CFrame.lookAt(pos, pos + cam.CFrame.RightVector + Vector3.new(0, 0.25, 0))
    end
    local alive = workspace:FindFirstChild("Alive")
    local ch = lp.Character
    local myRoot = ch and ch:FindFirstChild("HumanoidRootPart")
    if not alive or not myRoot then
        return cam.CFrame
    end
    local me = myRoot.Position
    local bestRoot, bestD = nil, (mode == "Farthest") and -1 or math.huge
    for _, other in ipairs(alive:GetChildren()) do
        if other ~= ch then
            local hrp = other:FindFirstChild("HumanoidRootPart")
            if hrp then
                local d = (hrp.Position - me).Magnitude
                if (mode == "Farthest" and d > bestD) or (mode ~= "Farthest" and d < bestD) then
                    bestD, bestRoot = d, hrp
                end
            end
        end
    end
    if bestRoot then
        return CFrame.lookAt(pos, bestRoot.Position)
    end
    return cam.CFrame
end

local pressAttempt = nil
local curveHook = nil
local curveHookCalls = 0

local function acceptNativePress()
    local a = pressAttempt
    if not a then
        return
    end
    local now = os.clock()
    pressAttempt = nil
    if now - a.at > 0.20 or not C.enabled then
        return
    end
    ST.press = ST.press + 1
    bump(a.reason, "press")
    pending = {
        ball = a.b,
        t = now,
        d0 = a.d0,
        minD = a.d0,
        tMin = now,
        hp0 = a.hp,
        hp = a.hp,
        range = C.parryDistance,
        reason = a.reason,
        strict = (a.reason == "Predictive" or a.reason == "Reactive"),
        life = math.clamp(a.d0 / math.max(40, a.v) + 0.30, 0.45, 1.5),
    }
    if a.st then
        a.st.handled = true
        a.st.handledAt = now
        a.st.handledD = a.d0
    end
    lastPressInfo = string.format("%s d0=%.0f v=%.0f", a.reason, a.d0, a.v)
    L(string.format("PRESS[%s] d=%.0f ttr=%.2f |v|=%.0f from=%s", a.reason, a.d0, a.ttr or 0, a.v, a.from))
end

local function restoreCurveHook()
    local h = curveHook
    curveHook = nil
    if not h then
        return
    end
    pcall(function()
        if type(restorefunction) == "function" then
            restorefunction(h.fn)
        else
            h.hookFn(h.fn, h.original)
        end
    end)
end

local function installCurveHook()
    if curveHook then
        return true
    end
    local hookFn = hookfunction or detour_function or detourfunction
    if type(hookFn) ~= "function" then
        return false
    end
    local controllers = ReplicatedStorage:FindFirstChild("Controllers")
    if not controllers then
        return false
    end
    local swords = nil
    for _, c in ipairs(controllers:GetChildren()) do
        if c.Name:find("SwordsController", 1, true) then
            swords = c
            break
        end
    end
    if not swords then
        return false
    end
    local pryModule = swords:FindFirstChild("PRY")
    if not pryModule then
        return false
    end
    local ok, fn = pcall(require, pryModule)
    if not ok or type(fn) ~= "function" then
        return false
    end
    local original = nil
    local function aimFor(orig)
        local cam = workspace.CurrentCamera
        if not cam or curveMode() == "Camera" then
            return orig
        end
        local okAim, cf = pcall(pickCurveCFrame, cam)
        if okAim and typeof(cf) == "CFrame" then
            return cf
        end
        return orig
    end
    local function wrapper(...)
        curveHookCalls = curveHookCalls + 1
        acceptNativePress()
        local args = table.pack(...)
        if args.n >= 5 then
            if typeof(args[2]) == "CFrame" then
                args[2] = aimFor(args[2])
            end
        elseif args.n >= 3 then
            if typeof(args[1]) == "CFrame" then
                args[1] = aimFor(args[1])
            end
            if typeof(args[2]) == "CFrame" then
                args[2] = aimFor(args[2])
            end
        end
        if not original then
            return nil
        end
        return original(table.unpack(args, 1, args.n))
    end
    local okHook, orig = pcall(hookFn, fn, wrapper)
    if not okHook or orig == nil then
        return false
    end
    original = orig
    curveHook = { fn = fn, original = orig, hookFn = hookFn }
    return true
end

if not installCurveHook() then
    task.spawn(function()
        for _ = 1, 20 do
            task.wait(0.5)
            if installCurveHook() or not G.BBAP then
                break
            end
        end
    end)
end

local function press(fastClash)
    if pressing then
        return false
    end
    pressing = true
    pcall(function()
        VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
    end)
    pcall(function()
        VIM:SendKeyEvent(true, Enum.KeyCode.F, false, game)
    end)
    if fastClash then
        task.defer(function()
            pcall(function()
                VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
            end)
            pressing = false
        end)
    else
        task.delay(math.max(0.015, C.holdMs / 1000), function()
            pcall(function()
                VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
            end)
            pressing = false
        end)
    end
    return true
end

local function abilityKey()
    local ok, key = pcall(function()
        local hb = lp.PlayerGui and lp.PlayerGui:FindFirstChild("Hotbar")
        local ab = hb and hb:FindFirstChild("Ability")
        local hk = ab and ab:FindFirstChild("HotkeyFrame")
        local t = hk and hk:FindFirstChildOfClass("TextLabel")
        if t and t.Text and #t.Text > 0 then
            local k = Enum.KeyCode[t.Text]
            if k then
                return k
            end
        end
    end)
    return (ok and key) or Enum.KeyCode.Q
end

local function abilityReady()
    local ok, ready = pcall(function()
        local g = lp.PlayerGui.Hotbar.Ability.UIGradient
        return math.abs(g.Offset.Y - 0.5) < 0.01
    end)
    return ok and ready == true
end

-- Block's UIGradient sits at Offset.Y 0.5 when the parry slot is ready.
local function parrySlotReady()
    local ok, ready = pcall(function()
        local playerGui = lp:FindFirstChildOfClass("PlayerGui")
        local hotbar = playerGui and playerGui:FindFirstChild("Hotbar")
        if not hotbar or not hotbar:IsA("ScreenGui") or not hotbar.Enabled then
            return nil
        end
        local block = hotbar:FindFirstChild("Block")
        if not block or not block:IsA("GuiObject") or not block.Visible then
            return nil
        end
        local gradient = block:FindFirstChildOfClass("UIGradient")
        if not gradient then
            return nil
        end
        return gradient.Offset.Y >= 0.49
    end)
    if ok and ready ~= nil then
        return ready, true
    end
    return true, false
end

local function equippedAbility()
    local ok, v = pcall(function()
        return lp:GetAttribute("CurrentlyEquippedAbility")
    end)
    return ok and v or nil
end

local defensiveAbilities = {
    ["Raging Deflection"] = true,
    ["Calming Deflection"] = true,
    ["Absolute Confidence"] = true,
    ["Flash Counter"] = true,
    ["Infinity"] = true,
    ["Guardian Angel"] = true,
    ["Freeze"] = true,
    ["Freeze Trap"] = true,
    ["Time Hole"] = true,
    ["Fracture"] = true,
    ["Aerodynamic Slash"] = true,
    ["Rapture"] = true,
    ["Singularity"] = true,
}

if C.abilityMode == "P2W" then
    C.abilityMode = "Legacy Preset"
end
local presetAbilities = {
    ["Raging Deflection"] = true,
    ["Calming Deflection"] = true,
    ["Absolute Confidence"] = true,
    ["Flash Counter"] = true,
    ["Infinity"] = true,
    ["Guardian Angel"] = true,
    ["Freeze"] = true,
    ["Freeze Trap"] = true,
    ["Time Hole"] = true,
    ["Singularity"] = true,
    ["Phantom"] = true,
    ["Death Slash"] = true,
    ["Titan Blade"] = true,
    ["Fracture"] = true,
    ["Aerodynamic Slash"] = true,
    ["Rapture"] = true,
}

local function stateOf(b, now)
    local st = bstate[b]
    if not st then
        st = { tgtSince = now, wasTgt = false, handled = false, handledAt = 0 }
        bstate[b] = st
    end
    return st
end

local function sample(b, d, now)
    local h = hist[b]
    if not h then
        h = {}
        hist[b] = h
    end
    local last = h[#h]
    if not last or now - last[1] >= C.sampleDt then
        h[#h + 1] = { now, d }
    end
    while #h > 32 do
        table.remove(h, 1)
    end
    while #h > 3 and now - h[1][1] > C.fitWindow do
        table.remove(h, 1)
    end

    local n, st, sd, stt, std = 0, 0, 0, 0, 0
    for i = 1, #h do
        local s = h[i]
        if now - s[1] <= C.fitWindow then
            local t = s[1] - now
            n = n + 1
            st = st + t
            sd = sd + s[2]
            stt = stt + t * t
            std = std + t * s[2]
        end
    end
    if n < C.fitMin then
        return nil
    end
    local den = n * stt - st * st
    if math.abs(den) < 1e-9 then
        return nil
    end
    local closing = -(n * std - st * sd) / den

    local decreasing = true
    if #h >= 2 then
        decreasing = h[#h][2] <= h[#h - 1][2] + 0.4
    end
    local span = now - h[1][1]
    local net = nil
    if span >= 0.06 then
        net = (h[1][2] - d) / span
    end
    return closing, decreasing, net
end

local cosStraight = 0.996
local function straightFor(st, relV, now)
    local sp = relV.Magnitude
    if sp < 1 then
        return 0
    end
    local u = relV / sp
    if not st.dir then
        st.dir = u
        st.dirSince = now
        return 0
    end
    if st.dir:Dot(u) >= cosStraight then
        return now - st.dirSince
    end
    st.dir = u
    st.dirSince = now
    return 0
end

local function pressCap(speed, fastOk, leadSec)
    local baseCap = fastOk and math.max(C.fastPressDist, C.maxPressDist) or C.maxPressDist
    if speed and speed > 150 then
        local dyn = C.parryDistance + speed * ((leadSec or C.ttrHi) + 0.06)
        return math.clamp(math.max(baseCap, dyn), baseCap, 420)
    end
    return baseCap
end

local function ballDist(ballPos, mePos)
    local dx = ballPos.X - mePos.X
    local dy = (ballPos.Y - mePos.Y) * 0.65
    local dz = ballPos.Z - mePos.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function onDeflectConfirmed(now, b, tag)
    ST.deflect = ST.deflect + 1
    if pending then
        bump(pending.reason, "deflect")
    end
    if b then
        recentDeflects[b] = now
    end
    hist[b] = nil
    local dst = bstate[b]
    if dst then
        dst.dir = nil
        dst.tgtSince = now
        dst.handled = false
    end
    -- Server resets parry cooldown immediately on deflect; zero artificial wait for clashes
    readyAt = now
    nextPressAt = now
    lockUntil = 0
    deflectBypassUntil = now + 1.5
    lastDeflectAt = now
    if pending then
        local dt = now - pending.t
        if pending.d0 <= 16 and dt >= 0.02 and dt <= 0.45 then
            empLat = empLat and (empLat * 0.8 + dt * 0.2) or dt
            recomputeLatency()
        end
        L(
            string.format(
                "RESULT DEFLECT d0=%.0f min=%.0f dt=%.0fms%s",
                pending.d0,
                pending.minD,
                (pending.tMin - pending.t) * 1000,
                tag or ""
            )
        )
        pending = nil
    end
    if C.visualSword and C.visualSwordName ~= "" and G.BBAP and G.BBAP.playVisualSwordAudio then
        task.spawn(G.BBAP.playVisualSwordAudio, C.visualSwordName)
    end
end

local function resolve(now, r, h)
    if not pending then
        return
    end
    local b = pending.ball
    if not b then
        pending = nil
        return
    end
    local rebound = false
    if r and b and b.Parent then
        local d = (Vector3.new(b.Position.X, r.Position.Y, b.Position.Z) - r.Position).Magnitude
        if d < pending.minD then
            pending.minD = d
            pending.tMin = now
        elseif d > pending.minD + 6.0 and now - pending.t > 0.25 then
            rebound = true
        end
    end
    local gone = not (b and b.Parent)
    if not rebound and not gone and now - pending.t < (pending.life or 1.2) then
        return
    end
    local range = pending.range

    local lost = h and h.Health < pending.hp - 0.5
    local inRange = pending.minD <= range + C.contactMargin

    local inWindow = inRange and (pending.tMin - pending.t) <= C.shield + 0.05
    if lost or not h then
        ST.abort = ST.abort + 1
        bump(pending.reason, "abort")
        L(string.format("RESULT ABORT d0=%.0f min=%.0f (character gone)", pending.d0, pending.minD))
        local st = bstate[b]
        if st then
            st.handled = false
        end
    elseif inWindow then
        onDeflectConfirmed(now, b, rebound and " rebound" or (gone and " gone" or ""))
        return
    elseif not pending.strict then
        bump(pending.reason, "spam")
        L(string.format("RESULT SPAM min=%.0f d0=%.0f", pending.minD, pending.d0))
    else
        -- If the real hotbar parry slot is already ready, the server accepted the deflect
        -- (a real whiff puts Block on cooldown); never false-lock on a lag-rebounded deflect.
        local slotReady, slotKnown = parrySlotReady()
        if rebound and slotKnown and slotReady then
            onDeflectConfirmed(now, b, " slot-ready")
            return
        end
        ST.whiff = ST.whiff + 1
        bump(pending.reason, "whiff")
        L(
            string.format(
                "RESULT WHIFF d0=%.0f min=%.0f dt=%.0fms",
                pending.d0,
                pending.minD,
                (pending.tMin - pending.t) * 1000
            )
        )

        local st = bstate[b]
        if st then
            st.handled = false
        end
    end
    pending = nil
end

local presets = {
    OP = {
        ttrLo = 0.05,
        ttrHi = 0.22,
        maxPressDist = 90,
        cooldownMs = 350,
        minReactionMs = 0,
        jitter = 0.0,
        skipChance = 0.0,
        cooldownJitterPct = 0,
    },
    Safe = {
        ttrLo = 0.08,
        ttrHi = 0.16,
        maxPressDist = 45,
        cooldownMs = 550,
        minReactionMs = 0,
        jitter = 0.0,
        skipChance = 0.0,
        cooldownJitterPct = 0,
    },
    Balanced = {
        ttrLo = 0.08,
        ttrHi = 0.18,
        maxPressDist = 55,
        cooldownMs = 550,
        minReactionMs = 0,
        jitter = 0.008,
        skipChance = 0.0,
        cooldownJitterPct = 10,
    },
    Human = {
        ttrLo = 0.08,
        ttrHi = 0.18,
        maxPressDist = 55,
        cooldownMs = 600,
        minReactionMs = 90,
        jitter = 0.015,
        skipChance = 0.02,
        cooldownJitterPct = 20,
    },
    Clash = {
        ttrLo = 0.06,
        ttrHi = 0.20,
        maxPressDist = 55,
        cooldownMs = 400,
        minReactionMs = 0,
        jitter = 0.0,
        skipChance = 0.0,
        cooldownJitterPct = 0,
    },
}

local function applyPreset(name)
    local p = presets[name]
    if not p then
        return false
    end
    for k, v in pairs(p) do
        C[k] = v
    end
    if name == "Clash" or name == "OP" then
        C.clashSpam = true
        C.clashDist = (name == "OP") and 26 or 22
    end
    ST.last = "preset " .. name
    return true
end

-- Singularity cooldown starts when the cape expires or the ball launches.
local singularityOwner, singularityUntil
local function pauseForSingularity()
    if not singularityOwner and lp.Character and equippedAbility() == "Singularity" and abilityReady() then
        singularityOwner, singularityUntil = lp.Character, os.clock() + 5.5
        L("AP paused: Singularity")
    end
end

local function singularityActive(now)
    if not singularityOwner then
        return false
    end
    if now >= singularityUntil or lp.Character ~= singularityOwner
        or equippedAbility() ~= "Singularity" or not abilityReady() then
        singularityOwner = nil
        L("AP pause ended: Singularity")
        return false
    end
    return true
end

local spamHeld = false
track(UIS.InputBegan:Connect(function(input, gp)
    if not gp and not UIS:GetFocusedTextBox() and input.UserInputType == Enum.UserInputType.Keyboard
        and input.KeyCode == abilityKey() then
        pauseForSingularity()
    end
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        local gui = lp:FindFirstChildOfClass("PlayerGui")
        local bar = gui and gui:FindFirstChild("Hotbar")
        local button = bar and bar:FindFirstChild("Ability")
        if button and equippedAbility() == "Singularity" then
            for _, hit in ipairs(gui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y)) do
                if hit == button or hit:IsDescendantOf(button) then
                    pauseForSingularity()
                    break
                end
            end
        end
    end
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == C.manualSpamKey then
        spamHeld = true
    end
end))
track(UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == C.manualSpamKey then
        spamHeld = false
    end
end))

local function settlePending(now, nextBall, reason)
    if not pending then
        return true
    end

    local isClashMode = (reason == "clash" or reason == "panic" or reason == "autospam")
    if pending.ball == nextBall then
        -- Wait for sig-retarget (which clears pending at 0ms on deflect); never double-tap an in-flight parry
        local minGap = isClashMode and math.max(0.05, latency * 1.2 + 0.02) or C.shield
        if now - pending.t <= minGap then
            return false
        end
    end
    local reached = pending.minD <= pending.range + C.contactMargin
    if reached or isClashMode or not pending.strict then
        bump(pending.reason, "ok")
        L(string.format("SUPERSEDED ok min=%.0f after %.0fms", pending.minD, (now - pending.t) * 1000))
    else
        lockUntil = pending.t + C.whiffLock
        ST.whiff = ST.whiff + 1
        bump(pending.reason, "whiff")
        L(string.format("SUPERSEDED whiff min=%.0f after %.0fms -> lock", pending.minD, (now - pending.t) * 1000))
        local ost = bstate[pending.ball]
        if ost then
            ost.handled = false
        end
    end
    pending = nil
    return true
end

local function tryPress(now, b, r, h, reason, d0, st, interval, ttr)
    if not C.enabled or singularityActive(now) then
        return false
    end

    local isFastReason = (reason == "clash" or reason == "panic")
    local isSpamReason = (reason == "manual" or reason == "autospam")
    local spamSec = math.max(0.008, (C.spamIntervalMs or 16) / 1000)
    local isCloseClash = isFastReason and (((d0 or 999) <= 16) or now <= clashState.activeUntil)

    -- Manual spam (holding X): user explicitly overrides auto cooldowns/settlePending for max CPS clashes
    if reason == "manual" then
        if pressing or (now - pressAt < spamSec) then
            return false
        end
        pending = nil
        pressAttempt = nil
        if not press(true) then
            return false
        end
        ST.press = ST.press + 1
        pressAt = now
        readyAt = now + spamSec
        nextPressAt = now + spamSec
        bump("manual", "spam")
        ST.spam = ST.spam + 1
        lastPressInfo = string.format("manual d0=%.0f", d0 or 0)
        L(string.format("PRESS[manual] d=%.0f (%.0fms)", d0 or 0, spamSec * 1000))
        return true
    end

    local slotReady, slotKnown = parrySlotReady()
    if
        C.cooldownGuard
        and now > deflectBypassUntil
        and not isCloseClash
        and (reason == "Predictive" or reason == "Reactive" or reason == "clash" or reason == "autospam")
    then
        if slotKnown and not slotReady then
            ST.blocked = (ST.blocked or 0) + 1
            bump(reason, "blocked")
            return false
        end
    end

    if reason ~= "panic" then
        local minTap = isCloseClash and 0.016 or (isFastReason and 0.028 or 0.04)
        local localBlocked = (now <= lockUntil)
            or (not (slotKnown and slotReady) and not isCloseClash and (now <= readyAt or now <= nextPressAt))
        if isCloseClash then
            localBlocked = (now <= readyAt) or (now <= nextPressAt)
        end
        if pressing or localBlocked or (now - pressAt < minTap) then
            return false
        end
    end
    if pressing then
        return false
    end
    if not settlePending(now, b, reason) then
        return false
    end
    local fastCd = isCloseClash and math.clamp(interval or 0.018, 0.016, 0.036) or 0.032
    local confirmWithHook = curveHook ~= nil and reason ~= "autospam" and b ~= nil and r ~= nil and h ~= nil
    pressAttempt = nil
    if confirmWithHook then
        pressAttempt = {
            b = b,
            r = r,
            h = h,
            reason = reason,
            d0 = d0,
            st = st,
            ttr = ttr,
            v = b.AssemblyLinearVelocity.Magnitude,
            from = tostring(b:GetAttribute("from")),
            hp = h.Health,
            at = now,
        }
    end
    if not press(isFastReason or isSpamReason) then
        pressAttempt = nil
        return false
    end
    pressAt = now
    readyAt = now + (isFastReason and fastCd or (isSpamReason and spamSec or C.shield))
    local cd = isFastReason and fastCd
        or (isSpamReason and spamSec or math.max(C.shield, interval or (C.cooldownMs / 1000)))
    if C.cooldownJitterPct > 0 and not isFastReason and not isSpamReason then
        cd = cd * (1 + (math.random() * 2 - 1) * C.cooldownJitterPct / 100)
    end
    nextPressAt = now + cd

    if reason == "autospam" then
        ST.press = ST.press + 1
        bump(reason, "spam")
        ST.spam = ST.spam + 1
        lastPressInfo = string.format("%s d0=%.0f", reason, d0 or 0)
        L(string.format("PRESS[%s] d=%.0f (probe, no slot)", reason, d0 or 0))
        return true
    end
    if confirmWithHook then
        return true
    end
    ST.press = ST.press + 1
    bump(reason, "press")
    if b and r and h then
        pending = {
            ball = b,
            t = now,
            d0 = d0,
            minD = d0,
            tMin = now,
            hp0 = h.Health,
            hp = h.Health,
            range = C.parryDistance,
            reason = reason,
            strict = (reason == "Predictive" or reason == "Reactive"),

            life = math.clamp(d0 / math.max(40, b.AssemblyLinearVelocity.Magnitude) + 0.30, 0.45, 1.5),
        }
        if st then
            st.handled = true
            st.handledAt = now
            st.handledD = d0
        end
        lastPressInfo = string.format("%s d0=%.0f v=%.0f", reason, d0, b.AssemblyLinearVelocity.Magnitude)
        L(
            string.format(
                "PRESS[%s] d=%.0f ttr=%.2f |v|=%.0f from=%s",
                reason,
                d0,
                ttr or 0,
                b.AssemblyLinearVelocity.Magnitude,
                tostring(b:GetAttribute("from"))
            )
        )
    else
        L(string.format("PRESS[%s] blind", reason))
    end
    return true
end

local lastAbilityAt = 0

local hookedBalls = {}
local function hookBallTarget(b)
    if hookedBalls[b] or not b:IsA("BasePart") then
        return
    end
    hookedBalls[b] = true
    local conn = b:GetAttributeChangedSignal("target"):Connect(function()
        if not C.enabled or not b.Parent or b:GetAttribute("realBall") ~= true then
            return
        end
        local r, h, balls = root()
        if not r or b.Parent ~= balls then return end
        local now = os.clock()
        local isTgt = b:GetAttribute("target") == lp.Name
        local st = stateOf(b, now)
        if not isTgt then
            if st.wasTgt then
                if pending and pending.ball == b and now - pending.t <= C.shield + 0.15 then
                    onDeflectConfirmed(now, b, " sig-retarget")
                else
                    readyAt = now
                    nextPressAt = now
                    lockUntil = 0
                    deflectBypassUntil = now + 1.5
                    lastDeflectAt = now
                end
                clashState.flips = (now - clashState.flipAt <= 0.65) and (clashState.flips + 1) or 1
                clashState.flipAt = now
                if clashState.flips >= 2 then
                    clashState.activeUntil = math.max(clashState.activeUntil, now + 0.65)
                end
            end
            st.wasTgt = false
            st.handled = false
            return
        end
        -- Ball just targeted us! React at 0.0ms if already inside lethal range
        st.wasTgt = true
        st.tgtSince = now
        clashState.flips = (now - clashState.flipAt <= 0.65) and (clashState.flips + 1) or 1
        clashState.flipAt = now
        if clashState.flips >= 2 or (now - lastDeflectAt <= 0.65) then
            clashState.activeUntil = math.max(clashState.activeUntil, now + 0.65)
        end
        hist[b] = nil
        st.dir = nil
        st.dirSince = now
        st.prevInst = nil
        st.accel = 0
        if charAttr("Stunned") == true or charAttr("DoNotParry") == true then
            return
        end
        local range = C.parryDistance > 0 and C.parryDistance or (workspace:GetAttribute("PARRY_RANGE") or 9.5)
        local me = r.Position
        local myVel = r.AssemblyLinearVelocity
        local myPred = me + myVel * math.min(latency, 0.10)
        local pos = b.Position
        local ballRad = math.min(b.Size.X, b.Size.Z) * 0.5
        local d = math.min(math.max(0, ballDist(pos, me) - ballRad), math.max(0, ballDist(pos, myPred) - ballRad))
        local v = b.AssemblyLinearVelocity
        if v.Magnitude < 6 and d > 3.5 then
            return
        end
        local relV3 = v - myVel
        local vec3 = pos - me
        local approachV = vec3.Magnitude > 0.5 and -(vec3.Unit):Dot(relV3) or 0
        local extraLat = math.max(0, latency - baseLat)
        local panicRange = range + C.contactMargin + extraLat * math.min(math.max(0, approachV), 320)
        if not st.handled and (approachV > 0 or d <= range * 0.95) and d <= panicRange then
            if tryPress(now, b, r, h, "panic", d, st, 0.018, 0) then
                ST.panic = ST.panic + 1
            end
        elseif not st.handled and C.clashSpam and d <= (C.clashDist + extraLat * 100) then
            local tc = approachV > C.minClosing and (d - range) / approachV or math.huge
            if (approachV > C.minClosing and tc <= 0.22 + extraLat) or d <= range + 5 then
                if tryPress(now, b, r, h, "clash", d, st, 0.018, tc) then
                    ST.clash = ST.clash + 1
                end
            end
        end
    end)
    track(conn)
    b.AncestryChanged:Connect(function(_, parent)
        if not parent then
            hookedBalls[b] = nil
            pcall(function()
                conn:Disconnect()
            end)
        end
    end)
end

local function watchBallsFolder(folder)
    if not folder then
        return
    end
    for _, c in ipairs(folder:GetChildren()) do
        hookBallTarget(c)
    end
    track(folder.ChildAdded:Connect(hookBallTarget))
end
watchBallsFolder(workspace:FindFirstChild("Balls"))
watchBallsFolder(workspace:FindFirstChild("TrainingBalls"))
track(workspace.ChildAdded:Connect(function(c)
    if c.Name == "Balls" or c.Name == "TrainingBalls" then
        watchBallsFolder(c)
    end
end))

G.BBAP_CONN = RunService.RenderStepped:Connect(function()
    local now = os.clock()
    if now - lastPing > 0.5 then
        lastPing = now
        refreshPing()
    end
    if pressing and now - pressAt > 0.5 then
        pcall(function()
            VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
        end)
        pressing = false
    end

    local r, h, balls, training = root()
    if ST.training ~= training then
        ST.training = training
        pending, pressAttempt = nil, nil
        lockUntil, readyAt, nextPressAt, deflectBypassUntil, lastDeflectAt = 0, 0, 0, 0, 0
        clashState.flipAt, clashState.flips, clashState.activeUntil = 0, 0, 0
        table.clear(hist)
        table.clear(bstate)
    end
    local range = C.parryDistance
    if range <= 0 then
        range = workspace:GetAttribute("PARRY_RANGE") or 9.5
    end
    ST.range = range
    ST.alive = r ~= nil
    ST.lock = math.max(0, lockUntil - now)
    ST.mode = C.pressMode

    if h then
        lastHp = h.Health
        lastAlive = true
    else
        if lastAlive and lastHp and lastHp > 0.5 then
            L(string.format("ROUND reset lastHp=%.0f", lastHp))
        end
        lastHp = nil
        lastAlive = false
    end

    resolve(now, r, h)

    if deathHits > 0 then
        ST.death = ST.death + 1
        L(string.format("DEATH pending=%s press=%s", pending and "yes" or "no", tostring(lastPressInfo)))
        for i = 1, math.min(#prevNear, 3) do
            local e = prevNear[i]
            L(string.format("  near d=%.0f tgt=%s v=%.0f", e[1], tostring(e[2]), e[3]))
        end
    end
    deathHits = 0

    local blocked = singularityActive(now) or charAttr("Stunned") == true or charAttr("DoNotParry") == true

    table.clear(lastNear)
    local cand, candT, candSt = nil, math.huge, nil
    local nFast, nTgt, nLate, nBlocked = 0, 0, 0, 0
    local clashBall, clashSt, clashD = nil, nil, math.huge
    local spamBall, spamSt, spamD = nil, nil, math.huge
    local panicBall, panicSt, panicD = nil, nil, math.huge
    local abilityBall, abilityD = nil, math.huge
    local followBall, followD = nil, math.huge
    local enemyNear, enemyNearPos = math.huge, nil

    if balls and r then
        local me = r.Position
        local aliveFolder = workspace:FindFirstChild("Alive")
        if aliveFolder then
            for _, other in ipairs(aliveFolder:GetChildren()) do
                if other ~= lp.Character then
                    local oRoot = other:FindFirstChild("HumanoidRootPart")
                    if oRoot then
                        local dyE = math.abs(oRoot.Position.Y - me.Y)
                        if dyE < 20 then
                            local ed = Vector3.new(oRoot.Position.X - me.X, 0, oRoot.Position.Z - me.Z).Magnitude
                            if ed < enemyNear then
                                enemyNear = ed
                                enemyNearPos = oRoot.Position
                            end
                        end
                    end
                end
            end
        end
        local myVel = r.AssemblyLinearVelocity
        local myPred = me + myVel * math.min(latency, 0.12)
        local scanDist = math.max(350, 240 + latency * 900)
        for _, b in ipairs(balls:GetChildren()) do
            if b:IsA("BasePart") and b:GetAttribute("realBall") == true then
                local pos = b.Position
                local flat = Vector3.new(pos.X, me.Y, pos.Z)
                local ballRad = math.min(b.Size.X, b.Size.Z) * 0.5
                local dNow = math.max(0, ballDist(pos, me) - ballRad)
                local dPred = math.max(0, ballDist(pos, myPred) - ballRad)
                -- Use the closer of current vs latency-predicted player position (handles running/jumping into ball)
                local d = math.min(dNow, dPred)
                local v = b.AssemblyLinearVelocity
                local tgtName = b:GetAttribute("target")
                local isTgt = tgtName == lp.Name
                local st = stateOf(b, now)

                if isTgt then
                    if not st.wasTgt then
                        st.wasTgt = true
                        st.tgtSince = now

                        hist[b] = nil

                        st.dir = nil
                        st.dirSince = now
                    end
                else
                    if st.wasTgt and pending and pending.ball == b and now - pending.t <= C.shield + 0.15 then
                        onDeflectConfirmed(now, b, " retarget")
                    end
                    st.wasTgt = false
                    st.handled = false
                end

                if st.handled and (not isTgt or (st.handledD and d > st.handledD + C.rearmDist)) then
                    st.handled = false
                end

                if
                    st.handled
                    and st.handledAt
                    and now - st.handledAt > C.shield
                    and not (pending and pending.ball == b)
                then
                    st.handled = false
                end
                -- Emergency retry ONLY after >2 RTT if our parry packet was genuinely dropped and ball is still at lethal range
                if
                    isTgt
                    and st.handled
                    and st.handledAt
                    and (now - st.handledAt >= math.max(0.28, latency * 2.2 + 0.12))
                    and d <= range + C.contactMargin
                then
                    st.handled = false
                end

                if d < 60 then
                    lastNear[#lastNear + 1] = { d, isTgt, v.Magnitude }
                end

                local pv = Vector3.new(myVel.X, 0, myVel.Z)
                local relV = Vector3.new(v.X - pv.X, 0, v.Z - pv.Z)
                local relV3 = v - myVel
                local vec3 = pos - me
                local flatD = (flat - me).Magnitude
                local toUs = flatD > 0.5 and (flat - me).Unit or Vector3.new()
                local approach2D = -toUs:Dot(relV)
                local approach3D = vec3.Magnitude > 0.5 and -(vec3.Unit):Dot(relV3) or 0
                -- Pick stronger of horizontal & full 3D relative approach (handles jump arcs & aerials)
                local approachV = math.max(approach2D, approach3D)

                -- Guard against Frozen/Infinity/Time Hole stationary balls outside point-blank
                local ballMoving = v.Magnitude >= 6 or d <= 3.5
                straightFor(st, relV, now)
                local extraLat = math.max(0, latency - baseLat)
                local clashDistEff = C.clashDist + extraLat * 100
                local fromMe = b:GetAttribute("from") == lp.Name
                local fromOk = (not fromMe) or (d <= 14)
                if
                    isTgt
                    and not st.handled
                    and fromOk
                    and ballMoving
                    and d <= clashDistEff
                    and (approachV > C.minClosing * 0.35 or d <= range + 5)
                then
                    if d < clashD then
                        clashBall, clashSt, clashD = b, st, d
                    end
                end

                local panicRange = range + C.contactMargin + extraLat * math.min(math.max(0, approachV), 320)
                if
                    isTgt
                    and not st.handled
                    and ballMoving
                    and (approachV > 0 or d <= range * 0.85)
                    and d <= panicRange
                    and d < panicD
                then
                    panicBall, panicSt, panicD = b, st, d
                end

                if
                    isTgt
                    and not fromMe
                    and ballMoving
                    and approachV > 0
                    and d < spamD
                    and d <= C.autoSpamDist
                    and (enemyNear <= math.max(20, C.clashEnemyDist) or approachV >= 150)
                then
                    spamBall, spamSt, spamD = b, st, d
                end

                if isTgt and approachV > 0 and d <= C.abilityDist and d < abilityD then
                    abilityBall, abilityD = b, d
                end

                if d < followD then
                    followBall, followD = b, d
                end

                if d < scanDist and v.Magnitude > C.minClosing then
                    local closing, decreasing, net = sample(b, d, now)
                    local inst = approachV

                    local missD = math.huge
                    local vf = relV
                    local spf = vf.Magnitude
                    if spf > 5 then
                        local rel = flat - me
                        local tca = -rel:Dot(vf) / (spf * spf)
                        if tca > 0 then
                            missD = (rel + vf * tca).Magnitude
                        end
                    end

                    local missConf = math.clamp((range + C.contactMargin - missD) / (range * 0.5), 0, 1)
                    local willHit = missD <= range - 3.0

                    if (closing and closing > C.minClosing) or inst > C.minClosing then
                        nFast = nFast + 1
                        if isTgt then
                            nTgt = nTgt + 1
                        end

                        local estQuick = math.max(closing or 0, inst)
                        local tQuick = estQuick > 1 and ((d - range) / estQuick) or math.huge
                        local stableReq = (d <= range + C.contactMargin + 6 or tQuick <= 0.14) and 0
                            or math.min(C.targetStable, math.max(0, (tQuick - 0.14) * 0.35))
                        local stable = isTgt and (now - st.tgtSince >= stableReq)
                        if stable then
                            if st.handled then
                                nBlocked = nBlocked + 1
                            elseif C.pressMode == "Reactive" then
                                local est0 = math.max(closing or 0, inst)
                                if inst > C.minClosing and (closing or 0) > C.minClosing and decreasing ~= false then
                                    local t0 = (d - range) / est0

                                    local lead =
                                        math.clamp(C.triggerTime + (est0 - 100) / 1200, C.triggerTime, C.shield - 0.25)
                                    local thr = math.min(C.shield - 0.06, lead + (latency - baseLat) + C.latPad)
                                    if t0 <= thr and t0 >= 0.0 and d <= pressCap(est0, false, thr) and not blocked then
                                        if t0 < candT then
                                            cand, candT, candSt = b, t0, st
                                        end
                                    end
                                end
                            else
                                local approaching = decreasing ~= false
                                -- Do not let old curve history veto a ball currently closing in
                                if net and inst < 80 then
                                    local netFloor = math.min(C.minNet, math.max(4, inst * 0.30))
                                    if net < netFloor then
                                        approaching = false
                                    end
                                end
                                if approaching then
                                    local est
                                    if closing then
                                        if inst > closing * 1.05 then
                                            est = inst
                                        else
                                            est = closing * 0.45 + inst * 0.55
                                        end
                                    else
                                        est = inst
                                    end
                                    -- Anti-Curve: only boost to 0.72x total speed once the ball is actually
                                    -- turning inward (>= 35% radial), never while flying sideways at d=180+
                                    local lateral = inst > 0 and (relV + toUs * inst).Magnitude or 0
                                    local curving = lateral > v.Magnitude * 0.30
                                    if curving and inst >= math.max(C.minClosing, v.Magnitude * 0.35) then
                                        est = math.max(est, v.Magnitude * 0.72)
                                    end
                                    -- Track smoothed closing acceleration (clamp spike after bot hit)
                                    if st.prevInst and st.prevInstT then
                                        local dtA = now - st.prevInstT
                                        if dtA >= 0.012 and dtA <= 0.15 then
                                            local rawA = math.clamp((inst - st.prevInst) / dtA, -300, 600)
                                            st.accel = (st.accel or 0) * 0.75 + rawA * 0.25
                                        end
                                    end
                                    st.prevInst = inst
                                    st.prevInstT = now

                                    if est > C.minClosing then
                                        local rem = math.max(0, d - range)
                                        local t = rem / est
                                        local acc = st.accel or 0
                                        -- Only apply quadratic accel after ball settles (>60ms) to avoid 1-frame post-hit spikes at d=160+
                                        if
                                            acc > 35
                                            and rem > 0
                                            and (d <= 100 or (now - st.tgtSince >= 0.06 and decreasing))
                                        then
                                            local disc = est * est + 2 * acc * rem
                                            if disc > 0 then
                                                t = math.min(t, (-est + math.sqrt(disc)) / acc)
                                            end
                                        end

                                        -- Universal ping + renderLag compensation (auto-resolves 15ms..500ms ping)
                                        local lagK = math.clamp((est - 120) / 130, 0, 1)
                                        local shift = (latency - baseLat) + C.renderLag * lagK
                                        local lo = math.max(0.015, C.ttrLo + shift)
                                        local hiCap = math.min(0.46, 0.28 + extraLat)
                                        local hi = math.min(hiCap, C.ttrHi + shift)

                                        local straightFast = willHit
                                            and est > 240
                                            and v.Magnitude > 240
                                            and not curving
                                            and (not net or net > est * 0.45)

                                        local hiEff = hi
                                        if est > 260 and (missConf > 0.50 or curving) then
                                            local conf = curving and 0.72 or missConf
                                            local lead = (conf - 0.50) * 0.18 * math.clamp((est - 260) / 180, 0, 1)
                                            hiEff = math.min(math.min(0.47, 0.30 + extraLat), hi + lead)
                                        end

                                        local slowOk = est > 80 or d <= range * 2.2
                                        if C.minReactionMs > 0 then
                                            local wait = (C.minReactionMs / 1000) - (now - st.tgtSince)
                                            if wait > 0 and wait <= (t - lo) then
                                                lo = math.max(lo, t + 0.001)
                                            end
                                        end

                                        local fastOk = (straightFast or (curving and est > 200))
                                            and (now - st.tgtSince) >= 0.12
                                        local dCap = pressCap(est, fastOk, hiEff)
                                        if not blocked and slowOk and d <= dCap and t >= 0.0 then
                                            local take = false
                                            if t >= lo and t <= hiEff then
                                                take = true
                                            elseif
                                                t < lo and (straightFast or curving or d <= range + C.contactMargin + 8)
                                            then
                                                take = true
                                            end
                                            if take then
                                                if t < candT then
                                                    cand, candT, candSt = b, t, st
                                                end
                                            else
                                                nLate = nLate + 1
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if #lastNear > 0 then
        table.sort(lastNear, function(a, b)
            return a[1] < b[1]
        end)
        prevNear = table.clone(lastNear)
    end

    local fired = false
    if cand and not blocked then
        local t = candT
        if C.jitter > 0 then
            t = t + (math.random() * 2 - 1) * C.jitter
        end
        local skip = C.skipChance > 0 and math.random() < C.skipChance
        if not skip then
            local d0 = ballDist(cand.Position, r.Position)
            if tryPress(now, cand, r, h, ST.mode, d0, candSt, C.cooldownMs / 1000, t) then
                fired = true
            end
        end
    end

    if not fired and panicBall and not blocked then
        if tryPress(now, panicBall, r, h, "panic", panicD, panicSt, 0.08, 0) then
            ST.panic = ST.panic + 1
            fired = true
        end
    end

    if not fired and C.clashSpam and clashBall and not blocked then
        local hv = clashBall.AssemblyLinearVelocity - r.AssemblyLinearVelocity
        local toMe = clashBall.Position - r.Position
        local closingV = toMe.Magnitude > 0.5 and -(toMe.Unit):Dot(hv) or 0
        local tc = closingV > C.minClosing and (clashD - range) / closingV or math.huge
        local maxTc = 0.22 + math.max(0, latency - baseLat)
        local clashIv = (clashD <= 14 or enemyNear <= 12)
                and math.clamp(
                    math.min(clashD, enemyNear) / math.max(clashBall.AssemblyLinearVelocity.Magnitude, 90),
                    0.016,
                    0.032
                )
            or 0.036
        if (closingV > C.minClosing and tc <= maxTc) or clashD <= range + 5 then
            if tryPress(now, clashBall, r, h, "clash", clashD, clashSt, clashIv, tc) then
                ST.clash = ST.clash + 1
                fired = true
            end
        end
    end

    if spamHeld and not blocked then
        tryPress(now, spamBall, r, h, "manual", spamD, spamSt, C.spamIntervalMs / 1000)
    end

    if C.autoSpam and not fired and not pending and spamBall and not blocked then
        local spv = (spamBall.AssemblyLinearVelocity - r.AssemblyLinearVelocity).Magnitude
        local spTc = spv > 1 and ((spamD - range) / spv) or math.huge
        if spTc <= (0.22 + math.max(0, latency - baseLat)) or spamD <= range + 4 then
            tryPress(now, spamBall, r, h, "autospam", spamD, spamSt, math.max(0.018, C.spamIntervalMs / 1000))
        end
    end

    if not training and C.autoAbility and C.abilityMode ~= "Off" and abilityBall and not blocked then
        local speed = abilityBall.AssemblyLinearVelocity.Magnitude
        local eq = equippedAbility() or ""
        local allowed = C.abilityMode == "Any"
            or (C.abilityMode == "Legacy Preset" and presetAbilities[eq] == true)
            or defensiveAbilities[eq] == true
        if
            allowed
            and abilityD <= C.abilityDist
            and speed >= C.abilityMinSpeed
            and now - lastAbilityAt > 1.0
            and abilityReady()
        then
            lastAbilityAt = now
            local key = abilityKey()
            pcall(function()
                pauseForSingularity()
                VIM:SendKeyEvent(true, key, false, game)
            end)
            task.delay(0.04, function()
                pcall(function()
                    VIM:SendKeyEvent(false, key, false, game)
                end)
            end)
            ST.ability = ST.ability + 1
            L(string.format("ABILITY %s d=%.0f v=%.0f", tostring(eq), abilityD, speed))
        end
    end

    -- Lethal-RTT Auto Ability Breaker: when face-to-face clash crosses physical RTT wall (d / v <= ping * 1.35)
    local lethalBall = panicBall or clashBall or abilityBall
    local lethalD = (lethalBall == panicBall and panicD) or (lethalBall == clashBall and clashD) or abilityD
    if
        not training and C.clashAbility and not singularityActive(now)
        and lethalBall
        and not blocked
        and enemyNear <= 12
        and lethalD <= 14
        and now - lastAbilityAt > 1.0
        and abilityReady()
    then
        local lv = lethalBall.AssemblyLinearVelocity.Magnitude
        if lv >= 90 and (lethalD / lv) <= math.max(0.055, latency * 1.35) then
            lastAbilityAt = now
            local key = abilityKey()
            pcall(function()
                pauseForSingularity()
                VIM:SendKeyEvent(true, key, false, game)
            end)
            task.delay(0.03, function()
                pcall(function()
                    VIM:SendKeyEvent(false, key, false, game)
                end)
            end)
            ST.ability = ST.ability + 1
            L(string.format("CLASH-ABILITY d=%.0f v=%.0f rtt=%.0fms", lethalD, lv, latency * 1000))
        end
    end

    if not training and C.clashSpacing and enemyNear <= 10 and enemyNearPos and r and h then
        local me = r.Position
        local away = Vector3.new(me.X - enemyNearPos.X, 0, me.Z - enemyNearPos.Z)
        if away.Magnitude > 0.2 then
            if now - clashState.strafeAt > 0.45 then
                clashState.strafeAt = now
                clashState.strafeSign = -clashState.strafeSign
            end
            local dir = away.Unit
            local perp = Vector3.new(-dir.Z, 0, dir.X) * clashState.strafeSign
            local moveDir = (dir * 0.85 + perp * 0.52).Unit
            h:MoveTo(me + moveDir * math.max(5, 13 - enemyNear))
            if enemyNear <= 6 and now - clashState.lastJumpAt > 0.75 then
                clashState.lastJumpAt = now
                pcall(function()
                    h.Jump = true
                end)
            end
        end
    elseif not training and C.autoFollow and followBall and r and h then
        local bp = followBall.Position
        local me = r.Position
        local delta = Vector3.new(bp.X - me.X, 0, bp.Z - me.Z)
        local dist = delta.Magnitude
        local want = math.max(10, tonumber(C.followDist) or 22)
        if dist > want + 4 then
            h:MoveTo(me + delta.Unit * math.min(dist - want, 18))
        elseif dist < want - 4 and dist > 0.5 then
            h:MoveTo(me - delta.Unit * math.min(want - dist, 12))
        end
    end

    for b in pairs(hist) do
        if not b.Parent then
            hist[b] = nil
        end
    end
    for b in pairs(bstate) do
        if not b.Parent then
            bstate[b] = nil
        end
    end

    if now - lastDiag > 4 then
        lastDiag = now
        L(
            string.format(
                "diag %s mode=%s fast=%d tgt=%d late=%d blk=%d ping=%.0f lock=%.1f",
                training and "Lobby Training" or r and "Alive" or "Dead",
                C.pressMode,
                nFast,
                nTgt,
                nLate,
                nBlocked,
                pingMs,
                math.max(0, lockUntil - now)
            )
        )
    end
end)

L(
    "autoparry " .. version .. " " .. build .. " mode="
        .. C.pressMode
        .. " ttr="
        .. C.ttrLo
        .. "-"
        .. C.ttrHi
        .. " dist="
        .. string.format("%.1f", C.parryDistance)
        .. " cd="
        .. C.cooldownMs
        .. " clash="
        .. tostring(C.clashSpam)
)

local function abilityLabel(name)
    local label = name:match("^%s*(.-)%s*$"):gsub("%s+", " ")
    if label:lower() == "phase bypass" then
        return "Phase Bypass [P2W]", Color3.fromRGB(255, 90, 90)
    end
    return label, Color3.fromRGB(140, 220, 255)
end

local ESP = { conn = nil, items = {}, active = false }

local function newDrawing(class, props)
    local ok, d = pcall(function()
        return Drawing.new(class)
    end)
    if not ok or not d then
        return nil
    end
    if props then
        for k, v in pairs(props) do
            pcall(function()
                d[k] = v
            end)
        end
    end
    return d
end

local function espItem(plr)
    local it = ESP.items[plr]
    if it then
        return it
    end
    it = {
        name = newDrawing("Text", { Size = 15, Center = true, Outline = true, Color = Color3.fromRGB(240, 240, 240) }),
        abil = newDrawing("Text", { Size = 13, Center = true, Outline = true, Color = Color3.fromRGB(120, 200, 255) }),
    }
    ESP.items[plr] = it
    return it
end

local function espRemove(plr)
    local it = ESP.items[plr]
    if not it then
        return
    end
    for _, d in pairs(it) do
        pcall(function()
            d:Remove()
        end)
    end
    ESP.items[plr] = nil
end

local ballDraw = nil
local ringLines = nil
local ringSegs = 24

local function clearBallAndRing()
    if ballDraw then
        pcall(function()
            if ballDraw.line then
                ballDraw.line:Remove()
            end
        end)
        pcall(function()
            if ballDraw.text then
                ballDraw.text:Remove()
            end
        end)
        ballDraw = nil
    end
    if ringLines then
        for _, ln in ipairs(ringLines) do
            pcall(function()
                ln:Remove()
            end)
        end
        ringLines = nil
    end
end

local function espClear()
    for plr in pairs(ESP.items) do
        espRemove(plr)
    end
    ESP.items = {}
    clearBallAndRing()
end

local function espTick()
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    local myRoot, _, balls = root()
    local myPos = myRoot and myRoot.Position or Vector3.new()

    if C.espPlayers or C.espAbility then
        for _, plr in ipairs(Players:GetPlayers()) do
            local it = espItem(plr)
            local ch = plr.Character
            local head = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart"))
            local show = plr ~= lp and head ~= nil
            if show then
                local pos = head.Position + Vector3.new(0, 1.2, 0)
                local dist = (pos - myPos).Magnitude
                show = dist <= C.espMaxDist
            end
            if show then
                local sp, onScreen = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 2.2, 0))
                local nameText = it.name
                local abilText = it.abil
                if C.espPlayers and nameText then
                    local hp = "?"
                    local hum = ch:FindFirstChildOfClass("Humanoid")
                    if hum then
                        hp = string.format("%.0f", hum.Health)
                    end
                    nameText.Text =
                        string.format("%s  [%s]  %dm", plr.Name, hp, math.floor((head.Position - myPos).Magnitude))
                    nameText.Position = Vector2.new(sp.X, sp.Y - 20)
                    nameText.Visible = onScreen
                    nameText.Color = plr.TeamColor and plr.TeamColor.Color or Color3.fromRGB(240, 240, 240)
                elseif nameText then
                    nameText.Visible = false
                end
                if C.espAbility and abilText then
                    local a = plr:GetAttribute("CurrentlyEquippedAbility")
                    if type(a) == "string" and a ~= "" then
                        if it.abilityName ~= a then
                            abilText.Text, abilText.Color = abilityLabel(a)
                            it.abilityName = a
                        end
                        abilText.Position = Vector2.new(sp.X, sp.Y - 4)
                        abilText.Visible = onScreen
                    else
                        abilText.Visible = false
                    end
                elseif abilText then
                    abilText.Visible = false
                end
            else
                if it.name then
                    it.name.Visible = false
                end
                if it.abil then
                    it.abil.Visible = false
                end
            end
        end
    else
        for plr, it in pairs(ESP.items) do
            if it.name then
                it.name.Visible = false
            end
            if it.abil then
                it.abil.Visible = false
            end
        end
    end

    if C.espBalls then
        if not ballDraw then
            ballDraw = {
                line = newDrawing("Line", { Thickness = 1.5, Color = Color3.fromRGB(255, 70, 70) }),
                text = newDrawing(
                    "Text",
                    { Size = 14, Center = true, Outline = true, Color = Color3.fromRGB(255, 120, 120) }
                ),
            }
        end
        local target = nil
        if balls then
            for _, b in ipairs(balls:GetChildren()) do
                if b:IsA("BasePart") and b:GetAttribute("realBall") == true and b:GetAttribute("target") == lp.Name then
                    target = b
                    break
                end
            end
        end
        if target and ballDraw then
            local sp, on = cam:WorldToViewportPoint(target.Position)
            local d = myRoot and (target.Position - myRoot.Position).Magnitude or 0
            pcall(function()
                ballDraw.line.From = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2 + 60)
                ballDraw.line.To = Vector2.new(sp.X, sp.Y)
                ballDraw.line.Visible = on
            end)
            pcall(function()
                ballDraw.text.Text = string.format("%.0f studs  %.0f sps", d, target.AssemblyLinearVelocity.Magnitude)
                ballDraw.text.Position = Vector2.new(sp.X, sp.Y + 14)
                ballDraw.text.Visible = on
            end)
        elseif ballDraw then
            if ballDraw.line then
                ballDraw.line.Visible = false
            end
            if ballDraw.text then
                ballDraw.text.Visible = false
            end
        end
    elseif ballDraw then
        if ballDraw.line then
            ballDraw.line.Visible = false
        end
        if ballDraw.text then
            ballDraw.text.Visible = false
        end
    end

    if C.espRangeRing and myRoot then
        if not ringLines then
            ringLines = {}
            for i = 1, ringSegs do
                ringLines[i] = newDrawing("Line", { Thickness = 1.6, Color = Color3.fromRGB(90, 210, 255) })
            end
        end
        local targeted = false
        if balls then
            for _, b in ipairs(balls:GetChildren()) do
                if b:IsA("BasePart") and b:GetAttribute("realBall") == true and b:GetAttribute("target") == lp.Name then
                    targeted = true
                    break
                end
            end
        end
        local col = targeted and Color3.fromRGB(255, 75, 75) or Color3.fromRGB(90, 210, 255)
        local rad = ST.range or C.parryDistance
        local baseY = myPos.Y - 2.6
        local step = (math.pi * 2) / ringSegs
        for i = 1, ringSegs do
            local ln = ringLines[i]
            if ln then
                local a1 = (i - 1) * step
                local a2 = i * step
                local p1, on1 = cam:WorldToViewportPoint(
                    Vector3.new(myPos.X + math.cos(a1) * rad, baseY, myPos.Z + math.sin(a1) * rad)
                )
                local p2, on2 = cam:WorldToViewportPoint(
                    Vector3.new(myPos.X + math.cos(a2) * rad, baseY, myPos.Z + math.sin(a2) * rad)
                )
                if on1 and on2 then
                    ln.From = Vector2.new(p1.X, p1.Y)
                    ln.To = Vector2.new(p2.X, p2.Y)
                    ln.Color = col
                    ln.Visible = true
                else
                    ln.Visible = false
                end
            end
        end
    elseif ringLines then
        for _, ln in ipairs(ringLines) do
            if ln then
                ln.Visible = false
            end
        end
    end
end

local function espStart()
    if ESP.active then
        return
    end
    ESP.active = true
    ESP.conn = RunService.RenderStepped:Connect(function()
        pcall(espTick)
    end)
end

local function espStop()
    ESP.active = false
    if ESP.conn then
        ESP.conn:Disconnect()
        ESP.conn = nil
    end
    espClear()
end

track(Players.PlayerRemoving:Connect(function(plr)
    espRemove(plr)
end))

local korbloxMesh = "rbxassetid://101851696"
local korbloxTex = "rbxassetid://115727863"

local COSM = {
    streakConn = nil,
    streakEnConn = nil,
    streakGui = nil,
    streakLabel = nil,
    streakIcon = nil,
    origStreakText = nil,
    origStreakEn = nil,
    origStreakImg = nil,
    origStreakCol = nil,
    stopped = false,
    wings = nil :: Model?,
    fury = nil :: BasePart?,
    swordMod = nil,
    swordNames = nil,
    realSwordName = nil,
    appliedSwordName = nil,
    swordConns = {},
    swordApplying = false,
    swordPending = false,
    swordFxMod = nil,
    expMod = nil,
    expNames = nil,
    emoteList = nil,
    emoteByLabel = nil,
    activeEmoteTrack = nil,
}

local streakFlameRed = "rbxassetid://89658127170771"
local streakFlameBlue = "rbxassetid://75598166115655"

local function getSwordMod()
    if COSM.swordMod ~= nil then
        return COSM.swordMod or nil
    end
    local ok, mod = pcall(function()
        return require(ReplicatedStorage.Shared.ReplicatedInstances.Swords)
    end)
    COSM.swordMod = (ok and type(mod) == "table") and mod or nil
    return COSM.swordMod or nil
end

local function getSwordFxMod()
    if COSM.swordFxMod ~= nil then
        return COSM.swordFxMod or nil
    end
    local ok, mod = pcall(function()
        return require(ReplicatedStorage.Shared.ReplicatedInstances.SwordFX)
    end)
    COSM.swordFxMod = (ok and type(mod) == "table") and mod or nil
    return COSM.swordFxMod or nil
end

local function effectOrigin(root)
    if root:IsA("BasePart") then
        return root.CFrame
    end
    if root:IsA("Model") and root.PrimaryPart then
        return root.PrimaryPart.CFrame
    end
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("BasePart") then
            return d.CFrame
        end
    end
    return nil
end

local function resolveSwordFx(sm, fm, name)
    local info = sm.GetSword and sm:GetSword(name)
    local slashName = type(info) == "table" and info.SlashName or nil
    local candidates = {}
    if type(slashName) == "string" and slashName ~= "" then
        candidates[#candidates + 1] = slashName
    end
    if name ~= slashName then
        candidates[#candidates + 1] = name
    end
    candidates[#candidates + 1] = "SlashEffect"
    local seen = {}
    for _, candidate in ipairs(candidates) do
        if not seen[candidate] then
            seen[candidate] = true
            local ok, fxInst = pcall(function()
                return fm:GetInstance(candidate)
            end)
            if ok and fxInst then
                return fxInst
            end
        end
    end
    return nil
end

local function playSwordSlashFx(fxInst, hrp)
    local fxClone = fxInst:Clone()
    fxClone.Name = "NSMW_SwordSlashFX"
    local slashCF = hrp.CFrame * CFrame.new(0, 0, -4)
    local baseCF = effectOrigin(fxClone)
    local parts = {}
    if fxClone:IsA("BasePart") then
        parts[#parts + 1] = fxClone
    end
    local hasEmitter = false
    local maxLife = 1.2
    for _, d in ipairs(fxClone:GetDescendants()) do
        if d:IsA("Sound") then
            d:Destroy()
        elseif d:IsA("BasePart") then
            parts[#parts + 1] = d
        elseif d:IsA("ParticleEmitter") then
            hasEmitter = true
            maxLife = math.max(maxLife, d.Lifetime.Max)
        end
    end
    if not hasEmitter then
        fxClone:Destroy()
        return false
    end
    for _, part in ipairs(parts) do
        part.Anchored = true
        part.CanCollide = false
        part.CanQuery = false
        part.CanTouch = false
        if part == fxClone then
            part.Transparency = 1
        end
        if baseCF then
            part.CFrame = slashCF * baseCF:ToObjectSpace(part.CFrame)
        else
            part.CFrame = slashCF
        end
    end
    fxClone.Parent = workspace
    for _, d in ipairs(fxClone:GetDescendants()) do
        if d:IsA("ParticleEmitter") then
            local cnt = tonumber(d:GetAttribute("EmitCount")) or 12
            pcall(function()
                d:Emit(math.clamp(math.floor(cnt), 1, 40))
            end)
        end
    end
    task.delay(math.clamp(maxLife + 0.4, 1, 3.5), function()
        pcall(function()
            fxClone:Destroy()
        end)
    end)
    return true
end

local lastSwordSfxAt = -math.huge
local function playVisualSwordAudio(swordName)
    if COSM.stopped then
        return false
    end
    local now = os.clock()
    if now - lastSwordSfxAt < 0.08 then
        return false
    end
    local name = tostring(swordName or C.visualSwordName or "")
    if name == "" then
        return false
    end
    lastSwordSfxAt = now
    local sm = getSwordMod()
    local fm = getSwordFxMod()
    if not sm or not fm then
        return false
    end
    local fxInst = resolveSwordFx(sm, fm, name)
    if not fxInst or COSM.stopped or name ~= COSM.appliedSwordName then
        return false
    end
    local ch = lp.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    local played = false
    if C.visualSwordAudio then
        for _, d in ipairs(fxInst:GetDescendants()) do
            if d:IsA("Sound") and d.SoundId ~= "" then
                local s = d:Clone()
                s.Looped = false
                s.Ended:Once(function()
                    s:Destroy()
                end)
                s.Parent = hrp or game:GetService("SoundService")
                pcall(function()
                    s:Play()
                end)
                game:GetService("Debris"):AddItem(s, math.max(30, s.TimeLength / math.max(s.PlaybackSpeed, 0.01) + 1))
                played = true
            end
        end
    end
    if hrp and playSwordSlashFx(fxInst, hrp) then
        played = true
    end
    return played
end

local function getAllEmotes()
    if COSM.emoteList then
        return COSM.emoteList
    end
    local folder = ReplicatedStorage:FindFirstChild("Misc") and ReplicatedStorage.Misc:FindFirstChild("Emotes")
    local list, byLabel = {}, {}
    if folder then
        for _, c in ipairs(folder:GetChildren()) do
            if c:IsA("Animation") and c.AnimationId ~= "" then
                local disp = c:GetAttribute("EmoteName")
                local label = (type(disp) == "string" and disp ~= "") and (disp .. " [" .. c.Name .. "]") or c.Name
                list[#list + 1] = label
                byLabel[label] = c
            end
        end
    end
    table.sort(list)
    if #list > 0 then
        COSM.emoteList = list
    end
    COSM.emoteByLabel = byLabel
    return list
end

local function searchNames(all, query, limit)
    local q = tostring(query or ""):lower():match("^%s*(.-)%s*$")
    local out = {}
    local cap = limit or 25
    for _, label in ipairs(all) do
        if q == "" or label:lower():find(q, 1, true) then
            out[#out + 1] = label
            if #out >= cap then
                break
            end
        end
    end
    return out
end

local function searchEmotes(query, limit)
    return searchNames(getAllEmotes(), query, limit)
end

local function stopVisualEmote()
    if COSM.activeEmoteTrack then
        pcall(function()
            COSM.activeEmoteTrack:Stop(0.15)
        end)
        COSM.activeEmoteTrack = nil
    end
    return true
end

local function playVisualEmote(label)
    if COSM.stopped then
        return false, "stopped"
    end
    getAllEmotes()
    local anim = COSM.emoteByLabel and COSM.emoteByLabel[tostring(label or "")]
    if not anim then
        return false, "emote not found"
    end
    local ch = lp.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum)
    if not animator then
        return false, "no animator"
    end
    stopVisualEmote()
    local ok, trackObj = pcall(function()
        return animator:LoadAnimation(anim)
    end)
    if not ok or not trackObj then
        return false, tostring(trackObj)
    end
    COSM.activeEmoteTrack = trackObj
    local started, err = pcall(function()
        trackObj.Priority = Enum.AnimationPriority.Action
        trackObj:Play(0.15)
    end)
    if not started then
        stopVisualEmote()
        return false, tostring(err)
    end
    return true, "playing " .. tostring(label)
end

local function getExpMod()
    if COSM.expMod ~= nil then
        return COSM.expMod or nil
    end
    local ok, mod = pcall(function()
        return require(ReplicatedStorage.Shared.ReplicatedInstances.Explosions)
    end)
    COSM.expMod = (ok and type(mod) == "table") and mod or nil
    return COSM.expMod or nil
end

local function getAllExplosionNames()
    if COSM.expNames then
        return COSM.expNames
    end
    local m = getExpMod()
    if not m or type(m.GetCollection) ~= "function" then
        return {}
    end
    local ok, col = pcall(function()
        return m:GetCollection()
    end)
    if not ok or type(col) ~= "table" then
        return {}
    end
    local list = {}
    for k in pairs(col) do
        list[#list + 1] = tostring(k)
    end
    table.sort(list)
    COSM.expNames = list
    return list
end

local function searchExplosions(query, limit)
    return searchNames(getAllExplosionNames(), query, limit)
end

local function playVisualExplosion(expName, atPos)
    if COSM.stopped then
        return false, "stopped"
    end
    local name = tostring(expName or C.visualExplosionName or "")
    if name == "" then
        return false, "no explosion selected"
    end
    local m = getExpMod()
    if not m or type(m.GetInstance) ~= "function" then
        return false, "Explosions module unavailable"
    end
    local ok, template = pcall(function()
        return m:GetInstance(name)
    end)
    if COSM.stopped then
        return false, "stopped"
    end
    if not ok or not template then
        return false, "explosion not found"
    end

    local pos = atPos
    if not pos then
        local ch = lp.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        if not hrp then
            return false, "no character"
        end
        pos = (hrp.CFrame * CFrame.new(0, 0, -6)).Position
    end

    local clone = template:Clone()
    clone.Name = "NSMW_ExplosionPreview"
    local baseCF = effectOrigin(clone)
    local offset = baseCF and pos - baseCF.Position or Vector3.zero
    local parts = {}
    if clone:IsA("BasePart") then
        parts[#parts + 1] = clone
    end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") then
            parts[#parts + 1] = d
        end
    end
    for _, part in ipairs(parts) do
        part.Anchored = true
        part.CanCollide = false
        part.CanQuery = false
        part.CanTouch = false
        part.CFrame = part.CFrame + offset
    end
    clone.Parent = workspace
    local maxLife = 2.5
    local maxSound = 0
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("ParticleEmitter") then
            local cnt = tonumber(d:GetAttribute("EmitCount")) or 20
            local delay = math.clamp(tonumber(d:GetAttribute("EmitDelay")) or 0, 0, 15)
            local duration = math.clamp(tonumber(d:GetAttribute("EnableTime")) or 0, 0, 15)
            d.Enabled = false
            task.delay(delay, function()
                if COSM.stopped or not clone.Parent or not d.Parent then
                    return
                end
                if duration > 0 then
                    d.Enabled = true
                    task.delay(duration, function()
                        if d.Parent then
                            d.Enabled = false
                        end
                    end)
                end
                d:Emit(math.clamp(math.floor(cnt), 0, 80))
            end)
            maxLife = math.max(maxLife, delay + duration + d.Lifetime.Max)
        elseif d:IsA("Sound") and d.SoundId ~= "" then
            pcall(function()
                d:Play()
            end)
            local len = tonumber(d.TimeLength) or 0
            if len > maxSound then
                maxSound = len
            end
        end
    end
    task.delay(math.max(maxLife, maxSound) + 0.6, function()
        pcall(function()
            clone:Destroy()
        end)
    end)
    return true, "played " .. name
end

local function getAllSwordNames()
    if COSM.swordNames then
        return COSM.swordNames
    end
    local m = getSwordMod()
    if not m or type(m.GetCollection) ~= "function" then
        return {}
    end
    local ok, col = pcall(function()
        return m:GetCollection()
    end)
    if not ok or type(col) ~= "table" then
        return {}
    end
    local list = {}
    for k in pairs(col) do
        list[#list + 1] = tostring(k)
    end
    table.sort(list)
    COSM.swordNames = list
    return list
end

local function searchSwords(query, limit)
    return searchNames(getAllSwordNames(), query, limit)
end

local function unhookVisualSword()
    for _, c in ipairs(COSM.swordConns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(COSM.swordConns)
    COSM.swordPending = false
end

local function cleanForeignSwords(ch, keepName)
    if not ch then
        return 0
    end
    local removed = 0
    for _, inst in ipairs(ch:GetChildren()) do
        if inst:GetAttribute("_equippedSword") == true then
            if not keepName or inst.Name ~= keepName then
                pcall(function()
                    inst:Destroy()
                end)
                removed = removed + 1
            end
        elseif inst:GetAttribute("_swordAccessory") == true then
            if not keepName or inst.Name ~= keepName then
                pcall(function()
                    inst:Destroy()
                end)
                removed = removed + 1
            end
        end
    end
    return removed
end

local function hasOnlySword(ch, wantName)
    if not ch or not wantName or wantName == "" then
        return false
    end
    local found = 0
    for _, inst in ipairs(ch:GetChildren()) do
        if inst:GetAttribute("_equippedSword") == true then
            if inst.Name ~= wantName then
                return false
            end
            found = found + 1
        end
    end
    return found == 1 and ch:GetAttribute("CurrentlyEquippedSword") == wantName
end

local hookVisualSword

local function applyVisualSword(ch, swordName)
    if COSM.stopped or not ch or not ch.Parent then
        return false, "no character"
    end
    local name = tostring(swordName or C.visualSwordName or "")
    if name == "" then
        return false, "no sword selected"
    end
    if COSM.swordApplying or COSM.restorePending then
        return false, "sword busy"
    end
    local request = {}
    COSM.swordApplying = request
    local m = getSwordMod()
    if COSM.swordApplying ~= request then
        return false, "equip cancelled"
    end
    if request.cancelled or COSM.stopped or not ch.Parent then
        COSM.swordApplying = false
        return false, "equip cancelled"
    end
    if not m or type(m.ForceEquipSwordTo) ~= "function" then
        COSM.swordApplying = false
        return false, "Swords module unavailable"
    end
    local cur = ch:GetAttribute("CurrentlyEquippedSword") or lp:GetAttribute("CurrentlyEquippedSword")
    if type(cur) == "string" and cur ~= "" then
        if COSM.appliedSwordName == nil or cur ~= COSM.appliedSwordName then
            COSM.realSwordName = cur
        end
    end
    if hasOnlySword(ch, name) then
        COSM.swordApplying = false
        COSM.appliedSwordName = name
        if C.visualSword and hookVisualSword then
            hookVisualSword(ch)
        end
        return true, "equipped " .. name
    end
    local ok, res = pcall(function()
        return m:ForceEquipSwordTo(ch, name)
    end)
    if COSM.swordApplying ~= request then
        return false, "equip cancelled"
    end
    if request.cancelled or COSM.stopped or not ch.Parent then
        COSM.swordApplying = false
        return false, "equip cancelled"
    end
    if ok and res then
        -- Strip any duplicate/server-replicated sword that raced during ForceEquipSwordTo
        cleanForeignSwords(ch, name)
        pcall(function()
            ch:SetAttribute("CurrentlyEquippedSword", name)
        end)
        pcall(function()
            lp:SetAttribute("CurrentlyEquippedSword", name)
        end)
        COSM.appliedSwordName = name
    end
    COSM.swordApplying = false
    if ok and res then
        if C.visualSword and hookVisualSword then
            hookVisualSword(ch)
        end
        return true, "equipped " .. name
    end
    return false, ok and "equip failed" or tostring(res)
end

hookVisualSword = function(ch)
    unhookVisualSword()
    if COSM.stopped or not ch or not ch.Parent or not C.visualSword or C.visualSwordName == "" then
        return
    end

    local function scheduleReapply(delaySec)
        if COSM.stopped or COSM.swordApplying or COSM.swordPending then
            return
        end
        if not C.visualSword or C.visualSwordName == "" then
            return
        end
        if lp.Character ~= ch or not ch.Parent then
            return
        end
        COSM.swordPending = true
        task.delay(delaySec or 0.05, function()
            COSM.swordPending = false
            if COSM.stopped or COSM.swordApplying then
                return
            end
            if not C.visualSword or C.visualSwordName == "" then
                return
            end
            if lp.Character ~= ch or not ch.Parent then
                return
            end
            if not hasOnlySword(ch, C.visualSwordName) then
                applyVisualSword(ch, C.visualSwordName)
            end
        end)
    end

    COSM.swordConns[#COSM.swordConns + 1] = ch.ChildAdded:Connect(function(child)
        if COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
            return
        end
        if child:GetAttribute("_equippedSword") == true and child.Name ~= C.visualSwordName then
            if not COSM.realSwordName and child.Name ~= COSM.appliedSwordName then
                COSM.realSwordName = child.Name
            end
            scheduleReapply(0.03)
        elseif child:IsA("Model") and child.Name ~= C.visualSwordName then
            task.defer(function()
                if child.Parent == ch and child:GetAttribute("_equippedSword") == true then
                    if not COSM.realSwordName and child.Name ~= COSM.appliedSwordName then
                        COSM.realSwordName = child.Name
                    end
                    scheduleReapply(0.03)
                end
            end)
        end
    end)

    COSM.swordConns[#COSM.swordConns + 1] = ch:GetAttributeChangedSignal("CurrentlyEquippedSword"):Connect(function()
        if COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
            return
        end
        local cur = ch:GetAttribute("CurrentlyEquippedSword")
        if type(cur) == "string" and cur ~= "" and cur ~= C.visualSwordName and cur ~= COSM.appliedSwordName then
            COSM.realSwordName = cur
            scheduleReapply(0.05)
        end
    end)

    COSM.swordConns[#COSM.swordConns + 1] = lp:GetAttributeChangedSignal("CurrentlyEquippedSword"):Connect(function()
        if COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
            return
        end
        local cur = lp:GetAttribute("CurrentlyEquippedSword")
        if type(cur) == "string" and cur ~= "" and cur ~= C.visualSwordName and cur ~= COSM.appliedSwordName then
            COSM.realSwordName = cur
            scheduleReapply(0.08)
        end
    end)

    COSM.swordConns[#COSM.swordConns + 1] = ch:GetPropertyChangedSignal("Parent"):Connect(function()
        if COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
            return
        end
        if ch.Parent then
            scheduleReapply(0.18)
        end
    end)
end

local function restoreRealSword(ch)
    unhookVisualSword()
    local targetCh = ch or lp.Character
    if COSM.restorePending then
        return false, "restore already pending"
    end
    local pendingEquip = COSM.swordApplying
    if pendingEquip then
        if pendingEquip.restoring or pendingEquip.cancelled then
            return false, "restore already pending"
        end
        -- Equip can change the model before returning. Restore only after it finishes.
        COSM.restorePending = pendingEquip
        pendingEquip.cancelled = true
        local deadline = os.clock() + 5
        while COSM.swordApplying == pendingEquip do
            if os.clock() >= deadline then
                COSM.restorePending = nil
                return false, "sword restore timed out"
            end
            task.wait()
        end
        if COSM.restorePending ~= pendingEquip then
            return false, "restore superseded"
        end
        COSM.restorePending = nil
        if COSM.swordApplying or targetCh ~= lp.Character then
            return false, "restore superseded"
        end
    end
    if not targetCh or not targetCh.Parent then
        return false, "no character"
    end
    local realName = COSM.realSwordName
    if type(realName) ~= "string" or realName == "" then
        local cur = targetCh:GetAttribute("CurrentlyEquippedSword") or lp:GetAttribute("CurrentlyEquippedSword")
        if type(cur) == "string" and cur ~= "" and cur ~= COSM.appliedSwordName then
            realName = cur
        end
    end
    if type(realName) ~= "string" or realName == "" then
        return false, "no real sword attr"
    end
    local m = getSwordMod()
    if not m or type(m.ForceEquipSwordTo) ~= "function" then
        return false, "Swords module unavailable"
    end
    if hasOnlySword(targetCh, realName) then
        COSM.realSwordName = nil
        COSM.appliedSwordName = nil
        return true, "restored " .. realName
    end
    local request = { restoring = true }
    COSM.swordApplying = request
    local ok, res = pcall(function()
        return m:ForceEquipSwordTo(targetCh, realName)
    end)
    if COSM.swordApplying ~= request then
        return false, "restore cancelled"
    end
    if ok and res then
        cleanForeignSwords(targetCh, realName)
        pcall(function()
            targetCh:SetAttribute("CurrentlyEquippedSword", realName)
        end)
        pcall(function()
            lp:SetAttribute("CurrentlyEquippedSword", realName)
        end)
        COSM.realSwordName = nil
        COSM.appliedSwordName = nil
    end
    COSM.swordApplying = false
    if ok and res then
        return true, "restored " .. realName
    end
    return false, ok and "equip failed" or tostring(res)
end

local function applyFov()
    local cam = workspace.CurrentCamera
    local active = C.customFov and not COSM.stopped
    local old = COSM.camera
    if old and (old ~= cam or not active) then
        if old.FieldOfView == COSM.appliedFov then
            old.FieldOfView = COSM.originalFov
        end
        COSM.camera = nil
    end
    if active and cam then
        if not COSM.camera or cam.FieldOfView ~= COSM.appliedFov then
            COSM.camera, COSM.originalFov = cam, cam.FieldOfView
        end
        cam.FieldOfView = math.clamp(tonumber(C.fovValue) or 85, 70, 120)
        COSM.appliedFov = cam.FieldOfView
    end
end

track(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(applyFov))

local function applyPotatoMode()
    if COSM.graphics then
        for object, changes in pairs(COSM.graphics) do
            for key, change in pairs(changes) do
                if object[key] == change[2] then
                    object[key] = change[1]
                end
            end
        end
        COSM.graphics = nil
    end
    local map = workspace:FindFirstChild("Map")
    if not C.potatoMode or COSM.stopped or not map then
        return 0
    end
    COSM.graphics = {}
    local n = 0
    local function change(object, key, value)
        if object[key] == value then
            return
        end
        local changes = COSM.graphics[object] or {}
        changes[key] = { object[key], value }
        COSM.graphics[object] = changes
        object[key] = value
        n += 1
    end
    for _, d in ipairs(map:GetDescendants()) do
        if d:IsA("Texture") or d:IsA("Decal") then
            change(d, "Transparency", 1)
        elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire") then
            change(d, "Enabled", false)
        elseif d:IsA("BasePart") then
            change(d, "Material", Enum.Material.SmoothPlastic)
            change(d, "CastShadow", false)
        end
    end
    local lighting = game:GetService("Lighting")
    change(lighting, "GlobalShadows", false)
    for _, fx in ipairs(lighting:GetChildren()) do
        if fx:IsA("PostEffect") then
            change(fx, "Enabled", false)
        end
    end
    return n
end

local function mapChanged(child)
    if child.Name == "Map" and C.potatoMode and not COSM.stopped then
        task.defer(applyPotatoMode)
    end
end
track(workspace.ChildAdded:Connect(mapChanged))
track(workspace.ChildRemoved:Connect(mapChanged))
applyPotatoMode()

-- Acquisition routes listed at https://bladeball.fandom.com/wiki/Abilities
local abilitySources = {}
for source, names in pairs({
    Starter = "Dash",
    Coins = "Invisibility|Super Jump|Platform|Quad Jump|Luck|Thunder Dash|Shadow Step|Freeze|Wind Cloak|Blink|Forcefield"
        .. "|Reaper|Raging Deflection|Martyrdom|Scopophobia|Misfortune|Ninja Dash|Swap|Telekinesis|Pull|Virus"
        .. "|Aerodynamic Slash|Golden Ball|Gale's Edge|Hell Hook|Qi-Charge|Pulse|Chieftain's Totem|Blade Trap"
        .. "|Flash Counter|Absolute Confidence|Guardian Angel",
    Wheel = "Rapture",
    ["Cyber Pack (Robux)"] = "Phase Bypass",
    Spins = "Infinity|Phantom|Death Slash|Titan|Dribble|Time Hole|Dragon Spirit|Singularity|Bunny Leap"
        .. "|Slash of Duality|Slashes of Fury|Necromancer|Fracture|Tsunami",
    ["Welcome Back"] = "Force",
    ["Clan Shop"] = "Waypoint|Quantum Arena|Calming Deflection",
    ["Regular Selection Crate"] = "Serpent Shadow Clone|Tact|Quasar|Encrypted Clone|Bounty|Displace",
    ["Premium Selection Crate"] = "Event Horizon|Zeus' Storm",
    Event = "Freeze Trap|Continuity Zero|Doppelgänger|Doppelganger",
}) do
    for name in names:gmatch("[^|]+") do
        abilitySources[name:lower()] = source
    end
end

abilitySources["titan blade"] = abilitySources.titan

local function abilitySource(name)
    local key = name:lower():match("^%s*(.-)%s*$"):gsub("%s+", " "):gsub("’", "'")
    return abilitySources[key] or "Unknown"
end

local watchedAbilities = {
    ["Dragon Spirit"] = true,
    ["Encrypted Clone"] = true,
    ["Dribble"] = true,
}

local function clearWings()
    if COSM.wings then
        COSM.wings:Destroy()
        COSM.wings = nil
    end
end

local function setWings(ch)
    if COSM.stopped or not C.darkAngelWings or not ch then
        clearWings()
        return
    end
    -- Re-enabling keeps the existing model attached to this character.
    if COSM.wings and COSM.wings.Parent == ch then
        return
    end
    clearWings()

    local assets = ReplicatedStorage:FindFirstChild("Assets")
    local folder = assets and assets:FindFirstChild("SwordWings")
    local template = folder and folder:FindFirstChild("Wings_Dark_Angel7")
    local torso = ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
    if
        not template
        or not template:IsA("Model")
        or not template.PrimaryPart
        or not torso
        or not torso:IsA("BasePart")
        or ch:FindFirstChild(template.Name)
    then
        return
    end

    local model = template:Clone()
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = false
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            part.Massless = true
        end
    end
    model.Name = "NSMW_DarkAngelWings"
    model:PivotTo(torso.CFrame)
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = torso
    weld.Part1 = model.PrimaryPart
    weld.Parent = model.PrimaryPart
    model.Parent = ch
    COSM.wings = model
end

local function previewFury()
    local ch = lp.Character
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    local assets = ReplicatedStorage:FindFirstChild("Assets")
    local abilities = assets and assets:FindFirstChild("Abilities")
    local folder = abilities and abilities:FindFirstChild("Slashes of Fury")
    local template = folder and folder:FindFirstChild("BallEmit")
    if COSM.stopped or not root or not root:IsA("BasePart") or not template or not template:IsA("BasePart") then
        return false
    end

    if COSM.fury then
        COSM.fury:Destroy()
    end
    local effect = template:Clone()
    effect.Name = "NSMW_FuryPreview"
    effect.Anchored = true
    effect.CanCollide = false
    effect.CanTouch = false
    effect.CanQuery = false
    effect.CFrame = root.CFrame * CFrame.new(0, 0, -4)
    local emitters = {}
    local lifetime = 0
    for _, emitter in ipairs(effect:GetDescendants()) do
        if emitter:IsA("ParticleEmitter") then
            emitter.Enabled = false
            local count = tonumber(emitter:GetAttribute("EmitCount")) or 0
            if count > 0 then
                emitters[emitter] = math.floor(count)
                lifetime = math.max(lifetime, emitter.Lifetime.Max)
            end
        end
    end
    if not next(emitters) then
        effect:Destroy()
        return false
    end
    COSM.fury = effect
    effect.Parent = workspace
    for emitter, count in pairs(emitters) do
        emitter:Emit(count)
    end
    task.delay(lifetime, function()
        if COSM.fury ~= effect then
            return
        end
        COSM.fury = nil
        effect:Destroy()
    end)
    return true
end

local function removeKorblox()
    if not COSM.legMesh then
        return
    end
    COSM.legMesh:Destroy()
    COSM.legMesh = nil
    for _, mesh in ipairs(COSM.originalMeshes) do
        if not mesh.Parent and COSM.leg.Parent then
            pcall(function()
                mesh.Parent = COSM.leg
            end)
        end
    end
    COSM.leg, COSM.originalMeshes = nil, nil
end

local function applyKorblox(ch)
    local leg = ch and (ch:FindFirstChild("Right Leg") or ch:FindFirstChild("RightLeg"))
    if leg and COSM.legMesh and COSM.legMesh.Parent == leg then
        return
    end
    removeKorblox()
    if not leg then
        return
    end
    COSM.leg, COSM.originalMeshes = leg, {}
    for _, c in ipairs(leg:GetChildren()) do
        if c:IsA("SpecialMesh") or c:IsA("Mesh") then
            table.insert(COSM.originalMeshes, c)
            c.Parent = nil
        end
    end
    local m = Instance.new("SpecialMesh")
    m.MeshId = korbloxMesh
    m.TextureId = korbloxTex
    m.Scale = Vector3.new(1, 1, 1)
    COSM.legMesh = m
    m.Parent = leg
end

local function removeHeadless()
    for part, transparency in pairs(COSM.hidden or {}) do
        if part.Parent and part.Transparency == 1 then
            part.Transparency = transparency
        end
    end
    COSM.hidden = nil
end

local function applyHeadless(ch)
    local head = ch and ch:FindFirstChild("Head")
    if not head then
        return
    end
    COSM.hidden = COSM.hidden or {}
    local function hide(part)
        if part.Transparency ~= 1 then
            COSM.hidden[part] = part.Transparency
            part.Transparency = 1
        end
    end
    hide(head)
    for _, child in ipairs(head:GetChildren()) do
        if child:IsA("Decal") then
            hide(child)
        end
    end
end

local function streakText(n)
    return string.format("<b><stroke color='rgb(0, 0, 0)' thickness='2'>%d</stroke></b>", n)
end

local function unhookStreak()
    COSM.streakToken = nil
    if COSM.streakConn then
        COSM.streakConn:Disconnect()
        COSM.streakConn = nil
    end
    if COSM.streakEnConn then
        COSM.streakEnConn:Disconnect()
        COSM.streakEnConn = nil
    end
    if COSM.streakLabel and COSM.streakLabel.Parent and COSM.origStreakText ~= nil then
        pcall(function()
            COSM.streakLabel.Text = COSM.origStreakText
        end)
    end
    if COSM.streakIcon and COSM.streakIcon.Parent then
        if COSM.origStreakImg ~= nil then
            pcall(function()
                COSM.streakIcon.Image = COSM.origStreakImg
            end)
        end
        if COSM.origStreakCol ~= nil then
            pcall(function()
                COSM.streakIcon.ImageColor3 = COSM.origStreakCol
            end)
        end
    end
    if COSM.streakGui and COSM.streakGui.Parent and COSM.origStreakEn ~= nil then
        pcall(function()
            COSM.streakGui.Enabled = COSM.origStreakEn
        end)
    end
    COSM.streakGui = nil
    COSM.streakLabel = nil
    COSM.streakIcon = nil
    COSM.origStreakText = nil
    COSM.origStreakEn = nil
    COSM.origStreakImg = nil
    COSM.origStreakCol = nil
end

local function hookStreak(ch)
    unhookStreak()
    if not ch or COSM.stopped then
        return
    end
    local token = {}
    COSM.streakToken = token
    task.spawn(function()
        local w = ch:FindFirstChild("WinStreakDisplay") or ch:WaitForChild("WinStreakDisplay", 5)
        if COSM.streakToken ~= token or lp.Character ~= ch or not C.fakeStreak then
            return
        end
        local m = w and w:FindFirstChild("Main")
        local v = m and m:FindFirstChild("Value")
        local ic = m and m:FindFirstChild("Icon")
        if not w or not v or not v:IsA("TextLabel") then
            return
        end
        COSM.streakGui = w
        COSM.streakLabel = v
        COSM.streakIcon = (ic and ic:IsA("ImageLabel")) and ic or nil
        COSM.origStreakText = v.Text
        COSM.origStreakEn = w.Enabled
        if COSM.streakIcon then
            COSM.origStreakImg = COSM.streakIcon.Image
            COSM.origStreakCol = COSM.streakIcon.ImageColor3
        end
        local function enforce()
            if C.fakeStreak and COSM.streakLabel and COSM.streakLabel.Parent then
                local want = streakText(C.fakeStreakValue)
                if COSM.streakLabel.Text ~= want then
                    pcall(function()
                        COSM.streakLabel.Text = want
                    end)
                end
                if COSM.streakGui and COSM.streakGui.Parent and not COSM.streakGui.Enabled then
                    pcall(function()
                        COSM.streakGui.Enabled = true
                    end)
                end
                if COSM.streakIcon and COSM.streakIcon.Parent then
                    local wantImg = ((tonumber(C.fakeStreakValue) or 0) >= 10) and streakFlameBlue or streakFlameRed
                    pcall(function()
                        COSM.streakIcon.Image = wantImg
                        COSM.streakIcon.ImageColor3 = Color3.new(1, 1, 1)
                    end)
                end
            end
        end
        COSM.streakConn = v:GetPropertyChangedSignal("Text"):Connect(enforce)
        COSM.streakEnConn = w:GetPropertyChangedSignal("Enabled"):Connect(enforce)
        enforce()
    end)
end

local function applyCosmetics(ch)
    if COSM.stopped or not ch or lp.Character ~= ch then
        return
    end
    if C.korblox then
        applyKorblox(ch)
    end
    if C.headless then
        applyHeadless(ch)
    end
    if C.fakeStreak then
        hookStreak(ch)
    end
    if C.visualSword and C.visualSwordName ~= "" then
        task.spawn(function()
            applyVisualSword(ch, C.visualSwordName)
        end)
    else
        unhookVisualSword()
    end
    setWings(ch)
    applyFov()
end

local function refreshCosmetics()
    if COSM.stopped then
        return
    end
    local ch = lp.Character
    if C.korblox then
        applyKorblox(ch)
    else
        removeKorblox()
    end
    if C.headless then
        applyHeadless(ch)
    else
        removeHeadless()
    end
    if C.fakeStreak then
        hookStreak(ch)
    else
        unhookStreak()
    end
    if C.visualSword and C.visualSwordName ~= "" then
        task.spawn(function()
            applyVisualSword(ch, C.visualSwordName)
        end)
    else
        unhookVisualSword()
    end
    setWings(ch)
    applyFov()
end

track(lp.CharacterAdded:Connect(function(ch)
    ch:WaitForChild("HumanoidRootPart", 5)
    applyCosmetics(ch)
end))
track(lp.CharacterAppearanceLoaded:Connect(applyCosmetics))
local function clearCharacterCosmetics()
    stopVisualEmote()
    COSM.swordApplying = false
    COSM.restorePending = nil
    COSM.realSwordName, COSM.appliedSwordName = nil, nil
    table.clear(recentDeflects)
    unhookStreak()
    removeHeadless()
    removeKorblox()
    unhookVisualSword()
    clearWings()
end
track(lp.CharacterRemoving:Connect(clearCharacterCosmetics))
if lp.Character then
    task.spawn(function()
        task.wait(0.2)
        applyCosmetics(lp.Character)
    end)
end

local function findNetRemote(name)
    local packages = ReplicatedStorage:FindFirstChild("Packages")
    local index = packages and packages:FindFirstChild("_Index")
    if not index then
        return nil
    end
    for _, pkg in ipairs(index:GetChildren()) do
        if pkg.Name:find("sleitnick_net", 1, true) then
            local netPkg = pkg:FindFirstChild("net")
            local remote = netPkg and netPkg:FindFirstChild(name)
            if remote then
                return remote
            end
        end
    end
    return nil
end

local function invokeNet(name, ...)
    local r = findNetRemote(name)
    if not r or not r:IsA("RemoteFunction") then
        return false, "missing " .. name
    end
    local args = { ... }
    return pcall(function()
        return r:InvokeServer(table.unpack(args))
    end)
end

local function claimAllRewards()
    local claimed = {}
    local checks = {
        { "RF/RedeemAllQuests", "Quests" },
        { "RF/InfiniteBattlepass/ClaimAll", "Battlepass" },
        { "RF/ClaimPlusReward", "Plus" },
        { "RF/ClaimClanWelfare", "Clan" },
    }
    for _, row in ipairs(checks) do
        local ok = invokeNet(row[1])
        if ok then
            claimed[#claimed + 1] = row[2]
        end
    end
    for i = 1, 12 do
        invokeNet("RF/ClaimPlaytimeReward", i)
    end
    local msg = (#claimed > 0) and ("claimed: " .. table.concat(claimed, ", ") .. " + Playtime") or "no reward remotes"
    ST.last = msg
    return #claimed, msg
end

local function redeemPromoCode(code)
    local s = tostring(code or ""):match("^%s*(.-)%s*$")
    if s == "" then
        return false, "empty code"
    end
    local ok, res = invokeNet("RF/RedeemCode", s)
    if ok then
        local msg = "code " .. s .. ": " .. tostring(res or "sent")
        ST.last = msg
        return true, msg
    end
    return false, tostring(res)
end

track(lp.Idled:Connect(function()
    if not C.antiAfk then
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

if remotesFolder then
    local psClient = remotesFolder:FindFirstChild("ParrySuccessClient")
    if psClient and psClient:IsA("BindableEvent") then
        track(psClient.Event:Connect(function()
            if C.visualSword and C.visualSwordName ~= "" then
                task.spawn(playVisualSwordAudio, C.visualSwordName)
            end
        end))
    end
    local psRemote = remotesFolder:FindFirstChild("ParrySuccess")
    if psRemote and psRemote:IsA("RemoteEvent") then
        track(psRemote.OnClientEvent:Connect(function()
            local now = os.clock()
            if pending and pending.ball then
                onDeflectConfirmed(now, pending.ball, " parry-success")
            else
                readyAt = now
                nextPressAt = now
                lockUntil = 0
                deflectBypassUntil = now + 1.5
                lastDeflectAt = now
            end
            if C.visualSword and C.visualSwordName ~= "" then
                task.spawn(playVisualSwordAudio, C.visualSwordName)
            end
        end))
    end
    local ballExp = remotesFolder:FindFirstChild("BallExplode")
    if ballExp and ballExp:IsA("RemoteEvent") then
        track(ballExp.OnClientEvent:Connect(function(ball, victim)
            local last = recentDeflects[ball]
            if not last then
                return
            end
            recentDeflects[ball] = nil
            -- ponytail: recent deflection estimates credit until a confirmed kill event is available.
            if not C.visualExplosion or C.visualExplosionName == "" or os.clock() - last > 2 then
                return
            end
            if typeof(victim) ~= "Instance" or victim == lp or victim == lp.Character then
                return
            end
            local ch = victim:IsA("Player") and victim.Character or victim
            local target = ch and ch:FindFirstChild("BALL_TARGET", true)
            local root = ch and ch:FindFirstChild("HumanoidRootPart")
            local body = ball:IsA("BasePart") and ball or ball:FindFirstChild("Body")
            local p = (target and target:IsA("Attachment") and target.WorldPosition)
                or (root and root:IsA("BasePart") and root.Position)
                or (body and body:IsA("BasePart") and body.Position)
            if p then
                task.spawn(playVisualExplosion, C.visualExplosionName, p)
            end
        end))
    end
end

local api = {
    version = version,
    build = build,
    cfg = C,
    st = ST,
    presets = presets,
    applyPreset = applyPreset,
    saveConfig = saveConfigFile,
    claimAllRewards = claimAllRewards,
    redeemPromoCode = redeemPromoCode,
    searchSwords = searchSwords,
    applyVisualSword = applyVisualSword,
    restoreRealSword = restoreRealSword,
    playVisualSwordAudio = playVisualSwordAudio,
    searchExplosions = searchExplosions,
    playVisualExplosion = playVisualExplosion,
    searchEmotes = searchEmotes,
    playVisualEmote = playVisualEmote,
    stopVisualEmote = stopVisualEmote,
    applyPotatoMode = applyPotatoMode,
    log = LOG,
    clearLog = clearLog,
    reset = function()
        ST.blocked, ST.rejected = 0, 0
        ST.press, ST.deflect, ST.whiff, ST.death, ST.abort = 0, 0, 0, 0, 0
        ST.spam, ST.clash, ST.ability, ST.panic = 0, 0, 0, 0
        for k in pairs(ST.byReason) do
            ST.byReason[k] = nil
        end
        clearLog()
    end,
    refreshCosmetics = refreshCosmetics,
    esp = ESP,
    debug = {
        abilityKey = function()
            return abilityKey()
        end,
        abilityReady = function()
            return abilityReady()
        end,
        equippedAbility = function()
            return equippedAbility()
        end,
        abilityClass = function()
            local ok, c = pcall(function()
                return game:GetService("ReplicatedStorage").Remotes.AbilityButtonPress.ClassName
            end)
            return ok and c or nil
        end,
        curveHook = function()
            return curveHook ~= nil
        end,
        curveHookCalls = function()
            return curveHookCalls
        end,
    },
}

function api.resetConfig()
    local ok, message = resetConfigDefaults()
    if COSM.appliedSwordName or COSM.swordApplying then
        local restored, reason = restoreRealSword(lp.Character)
        if not restored then
            ok, message = false, message .. "; " .. reason
        end
    end
    applyPotatoMode()
    refreshCosmetics()
    if api.espSync then
        api.espSync()
    end
    if api.repaint then
        api.repaint("Custom")
    end
    return ok, message
end

function api.unload(fromUi)
    if COSM.stopped then
        return
    end
    COSM.stopped = true
    if not COSM.restorePending and not (COSM.swordApplying and COSM.swordApplying.restoring)
        and (COSM.appliedSwordName or COSM.swordApplying) then
        task.spawn(restoreRealSword, lp.Character)
    end
    local deadline = os.clock() + 5
    while COSM.restorePending or COSM.swordApplying do
        if os.clock() >= deadline then
            warn("[nsmw] Sword restore timed out during unload")
            break
        end
        task.wait()
    end
    applyPotatoMode()
    applyFov()
    clearCharacterCosmetics()
    if COSM.fury then
        COSM.fury:Destroy()
        COSM.fury = nil
    end
    if G.BBAP_CONN then
        pcall(function()
            G.BBAP_CONN:Disconnect()
        end)
        G.BBAP_CONN = nil
    end
    pcall(espStop)
    restoreCurveHook()
    for _, c in ipairs(conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(conns)
    pcall(function()
        VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
    end)
    if not fromUi and api.removeUI then
        pcall(api.removeUI)
    end
    if G.BBAP == api then
        G.BBAP = nil
    end
end

G.BBAP = api

if headlessMode then
    return api
end

local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local ok, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/e4a5a30ba35da2ce5095ed1b4df79ff75255c87a/ui/lib.luau")
    end)
    if ok and type(body) == "string" then
        local chunk = loadstring(body)
        if chunk then
            local ok2, lib = pcall(chunk)
            if ok2 and type(lib) == "table" then
                guiLib = lib
            end
        end
    end
end
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    warn("[nsmw/bladeball] ui/lib.luau unavailable - autoparry keeps running headless.")
    return api
end
G.NSMW_GUI = guiLib

local ui = guiLib.new({
    title = "NSMW  ·  Blade Ball",
    config_path = "nsmw_bladeball_ui",
    on_unload = function()
        api.unload(true)
    end,
})
api.window = ui
api.removeUI = function()
    if ui and ui.unload then
        pcall(function()
            ui:unload()
        end)
    end
    ui = nil
end

local S = { ui = {}, controls = {} }
local R = {}

local function espSync()
    if C.espPlayers or C.espAbility or C.espBalls or C.espRangeRing then
        espStart()
    else
        espStop()
    end
end
api.espSync = espSync

local function repaint(presetName)
    local map = {
        preset = presetName or "Custom",
        triggerTime = C.triggerTime * 1000,
        manualSpamKey = C.manualSpamKey.Name,
        humanize = C.jitter > 0 or C.skipChance > 0,
        abilitySpeed = C.abilityMinSpeed,
        curveDir = curveMode(),
        jitterMs = C.jitter * 1000,
        whiffPct = C.skipChance * 100,
    }
    for k, w in pairs(S.ui) do
        local v = map[k]
        if v == nil then
            v = C[k]
        end
        if v ~= nil and w.set_value then
            local ok, err = pcall(w.set_value, w, v, true)
            if not ok then
                warn("[nsmw] repaint " .. k .. ": " .. tostring(err))
            end
        end
    end
end
api.repaint = repaint

local function buildParryClashTabs()
    local pTab = ui:create_tab("Parry", "file:combat", "COMBAT")
    local gParry = pTab:create_group("Auto Parry", "left")
    S.ui.enabled = gParry:create_toggle({
        title = "Enable Auto Parry",
        default = C.enabled,
        callback = function(v)
            C.enabled = v
            ST.last = "autoparry " .. (v and "on" or "off")
        end,
    })
    S.ui.pressMode = gParry:create_dropdown({
        title = "Press Mode",
        options = { "Predictive", "Reactive" },
        default = C.pressMode,
        callback = function(v)
            C.pressMode = v
        end,
    })
    S.ui.curveDir = gParry:create_dropdown({
        title = "Curve Type",
        options = curveModes,
        default = curveMode(),
        callback = function(v)
            if curveModeSet[v] then
                C.curveDir = v
            end
        end,
    })
    gParry:create_label({ title = "Parry input", text = "Keypress (F) · Camera stays stable" })
    S.ui.parryDistance = gParry:create_slider({
        title = "Parry Distance (studs)",
        min = 5,
        max = 20,
        default = C.parryDistance,
        rounding = 1,
        callback = function(v)
            C.parryDistance = v
        end,
    })
    S.ui.cooldownMs = gParry:create_slider({
        title = "Cooldown (ms)",
        min = 100,
        max = 2000,
        default = C.cooldownMs,
        rounding = 0,
        callback = function(v)
            C.cooldownMs = v
        end,
    })
    S.ui.cooldownGuard = gParry:create_toggle({
        title = "Cooldown Protection",
        default = C.cooldownGuard,
        callback = function(v)
            C.cooldownGuard = v
        end,
    })
    S.ui.minReactionMs = gParry:create_slider({
        title = "Min Reaction (ms)",
        min = 0,
        max = 400,
        default = C.minReactionMs,
        rounding = 0,
        callback = function(v)
            C.minReactionMs = v
        end,
    })
    S.ui.triggerTime = gParry:create_slider({
        title = "Triggerbot Lead (ms)",
        min = 0,
        max = 200,
        default = C.triggerTime * 1000,
        rounding = 0,
        callback = function(v)
            C.triggerTime = v / 1000
        end,
    })

    local gPreset = pTab:create_group("Preset", "right")
    S.ui.preset = gPreset:create_dropdown({
        title = "Apply Preset",
        options = { "Custom", "OP", "Safe", "Balanced", "Human", "Clash" },
        default = "Custom",
        callback = function(v)
            if v ~= "Custom" and applyPreset(v) then
                repaint(v)
            end
        end,
    })
    gPreset:create_label(
        "OP: fastest window, zero jitter, aggressive clash\nSafe: tighter window, 45 stud cap\nBalanced: small timing + 10% cooldown jitter\nHuman: larger jitter + 2% whiff + 90ms floor\nClash: fast close-range duels"
    )

    local gNet = pTab:create_group("Network", "right")
    S.ui.pingOverride = gNet:create_slider({
        title = "Ping Override (ms, 0 = auto)",
        min = 0,
        max = 300,
        default = C.pingOverride,
        rounding = 0,
        callback = function(v)
            C.pingOverride = v
        end,
    })
    local pingLbl = gNet:create_label({ title = "Latency", text = "ping -" })
    R.ping = function()
        pingLbl:set_text(
            string.format(
                "measured %.0f ms  jitter +%.0fms  eff %.0fms\nwindow %.3f - %.3f s",
                ST.ping,
                pingJitterSec * 1000,
                latency * 1000,
                math.max(0.015, C.ttrLo + (latency - baseLat) + C.latPad),
                math.min(0.46, C.ttrHi + (latency - baseLat) + C.latPad)
            )
        )
    end

    local cTab = ui:create_tab("Clash & Spam", "file:flame", "COMBAT")
    local gClash = cTab:create_group("Clash", "left")
    S.ui.clashSpam = gClash:create_toggle({
        title = "Close-range Clash Spam",
        default = C.clashSpam,
        callback = function(v)
            C.clashSpam = v
        end,
    })
    S.ui.clashSpacing = gClash:create_toggle({
        title = "Smart Micro-Kite & Strafe",
        default = C.clashSpacing,
        callback = function(v)
            C.clashSpacing = v
        end,
    })
    S.ui.clashAbility = gClash:create_toggle({
        title = "Lethal-RTT Auto Ability",
        default = C.clashAbility,
        callback = function(v)
            C.clashAbility = v
        end,
    })
    S.ui.clashDist = gClash:create_slider({
        title = "Clash Distance (studs)",
        min = 10,
        max = 45,
        default = C.clashDist,
        rounding = 0,
        callback = function(v)
            C.clashDist = v
        end,
    })

    local gSpam = cTab:create_group("Spam & Follow", "right")
    local curSpamKey = (typeof(C.manualSpamKey) == "EnumItem" and C.manualSpamKey.Name) or "X"
    S.ui.manualSpamKey = gSpam:create_dropdown({
        title = "Manual Spam Key (Hold)",
        options = keyNames,
        default = curSpamKey,
        callback = function(v)
            C.manualSpamKey = Enum.KeyCode[v] or Enum.KeyCode.X
        end,
    })
    S.ui.autoSpam = gSpam:create_toggle({
        title = "Auto Spam (Ball on Us)",
        default = C.autoSpam,
        callback = function(v)
            C.autoSpam = v
        end,
    })
    S.ui.autoSpamDist = gSpam:create_slider({
        title = "Auto Spam Distance (studs)",
        min = 10,
        max = 60,
        default = C.autoSpamDist,
        rounding = 0,
        callback = function(v)
            C.autoSpamDist = v
        end,
    })
    S.ui.spamIntervalMs = gSpam:create_slider({
        title = "Spam Interval (ms)",
        min = 8,
        max = 300,
        default = C.spamIntervalMs,
        rounding = 0,
        callback = function(v)
            C.spamIntervalMs = math.max(8, v)
        end,
    })
    S.ui.autoFollow = gSpam:create_toggle({
        title = "Auto Follow Ball",
        default = C.autoFollow,
        callback = function(v)
            C.autoFollow = v
        end,
    })
    S.ui.followDist = gSpam:create_slider({
        title = "Follow Distance (studs)",
        min = 12,
        max = 45,
        default = C.followDist,
        rounding = 0,
        callback = function(v)
            C.followDist = v
        end,
    })
end

local function buildAbilityVisualTabs()
    local aTab = ui:create_tab("Ability", "file:shield", "COMBAT")
    local gAb = aTab:create_group("Auto Ability", "left")
    S.ui.autoAbility = gAb:create_toggle({
        title = "Auto Ability",
        default = C.autoAbility,
        callback = function(v)
            C.autoAbility = v
        end,
    })
    S.ui.abilityMode = gAb:create_dropdown({
        title = "Cast Mode",
        options = { "Off", "Defensive", "Legacy Preset", "Any" },
        default = C.abilityMode,
        callback = function(v)
            C.abilityMode = v
        end,
    })
    S.ui.abilityDist = gAb:create_slider({
        title = "Cast Distance (studs)",
        min = 15,
        max = 90,
        default = C.abilityDist,
        rounding = 0,
        callback = function(v)
            C.abilityDist = v
        end,
    })
    S.ui.abilitySpeed = gAb:create_slider({
        title = "Min Ball Speed",
        min = 40,
        max = 300,
        default = C.abilityMinSpeed,
        rounding = 0,
        callback = function(v)
            C.abilityMinSpeed = v
        end,
    })
    gAb:create_label(
        "Defensive casts saving abilities via hotbar key (default Q) only when cooldown gradient is ready."
    )

    local gLoad = aTab:create_group("Server Loadouts", "right")
    local threatLbl = gLoad:create_label({ title = "Loadout status", text = "Reading loadouts..." })
    R.threat = function()
        local watched, robuxOnly = {}, {}
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= lp then
                local ab = plr:GetAttribute("CurrentlyEquippedAbility")
                if type(ab) == "string" then
                    if watchedAbilities[ab] then
                        watched[#watched + 1] = "  " .. plr.Name .. ": " .. ab
                    end
                    if abilitySource(ab) == "Cyber Pack (Robux)" then
                        robuxOnly[#robuxOnly + 1] = "  " .. plr.Name .. ": " .. ab
                    end
                end
            end
        end
        table.sort(watched)
        table.sort(robuxOnly)
        local equipped = tostring(equippedAbility() or "?")
        threatLbl:set_text(
            string.format(
                "Equipped: %s · %s\n\nWatchlist:\n%s\n\nRobux-only abilities:\n%s",
                equipped,
                abilitySource(equipped),
                #watched > 0 and table.concat(watched, "\n") or "  none",
                #robuxOnly > 0 and table.concat(robuxOnly, "\n") or "  none"
            )
        )
    end

    local vTab = ui:create_tab("Visuals", "file:visual", "VISUALS")
    local gEsp = vTab:create_group("ESP (Client-Side)", "left")
    S.ui.espPlayers = gEsp:create_toggle({
        title = "Player Name + Health",
        default = C.espPlayers,
        callback = function(v)
            C.espPlayers = v
            espSync()
        end,
    })
    S.ui.espAbility = gEsp:create_toggle({
        title = "Equipped Ability (Red = legacy preset)",
        default = C.espAbility,
        callback = function(v)
            C.espAbility = v
            espSync()
        end,
    })
    S.ui.espBalls = gEsp:create_toggle({
        title = "Ball Tracer (Targeting You)",
        default = C.espBalls,
        callback = function(v)
            C.espBalls = v
            espSync()
        end,
    })
    S.ui.espRangeRing = gEsp:create_toggle({
        title = "Parry Range Ring",
        default = C.espRangeRing,
        callback = function(v)
            C.espRangeRing = v
            espSync()
        end,
    })
    S.ui.espMaxDist = gEsp:create_slider({
        title = "Max Distance (studs)",
        min = 60,
        max = 600,
        default = C.espMaxDist,
        rounding = 0,
        callback = function(v)
            C.espMaxDist = v
        end,
    })
    gEsp:create_button({
        title = "Turn All Drawing Off",
        button_text = "Disable",
        callback = function()
            C.espPlayers, C.espAbility, C.espBalls, C.espRangeRing = false, false, false, false
            espStop()
            for _, k in ipairs({ "espPlayers", "espAbility", "espBalls", "espRangeRing" }) do
                if S.ui[k] then
                    S.ui[k]:set_value(false, true)
                end
            end
        end,
    })

    local gCam = vTab:create_group("Camera & FPS Boost", "right")
    S.ui.customFov = gCam:create_toggle({
        title = "Custom Camera FOV",
        default = C.customFov,
        callback = function(v)
            C.customFov = v
            applyFov()
        end,
    })
    S.ui.fovValue = gCam:create_slider({
        title = "FOV",
        min = 70,
        max = 120,
        default = C.fovValue,
        rounding = 0,
        callback = function(v)
            C.fovValue = math.floor(v)
            applyFov()
        end,
    })
    S.ui.potatoMode = gCam:create_toggle({
        title = "Potato Mode (Strip Textures & Shadows)",
        default = C.potatoMode,
        callback = function(on)
            C.potatoMode = on
            local count = applyPotatoMode()
            ST.last = on and ("Potato mode: " .. count .. " changes") or "Potato mode off"
        end,
    })
    local furyLbl = gCam:create_label({ title = "Effect preview", text = "Local effect preview." })
    gCam:create_button({
        title = "Preview Slashes of Fury",
        button_text = "Preview",
        callback = function()
            furyLbl:set_text(previewFury() and "Playing local effect." or "Spawn first; asset must be available.")
        end,
    })
end

local function buildCosmeticsTab()
    local kTab = ui:create_tab("Cosmetics", "file:cosmetics", "VISUALS")
    local gAv = kTab:create_group("Avatar & Winstreak", "left")
    S.ui.korblox = gAv:create_toggle({
        title = "Korblox Right Leg",
        default = C.korblox,
        callback = function(v)
            C.korblox = v
            refreshCosmetics()
        end,
    })
    S.ui.headless = gAv:create_toggle({
        title = "Headless Head",
        default = C.headless,
        callback = function(v)
            C.headless = v
            refreshCosmetics()
        end,
    })
    S.ui.darkAngelWings = gAv:create_toggle({
        title = "Dark Angel Wings",
        default = C.darkAngelWings,
        callback = function(v)
            C.darkAngelWings = v
            setWings(lp.Character)
        end,
    })
    S.ui.fakeStreak = gAv:create_toggle({
        title = "Fake Winstreak Display",
        default = C.fakeStreak,
        callback = function(v)
            C.fakeStreak = v
            refreshCosmetics()
        end,
    })
    S.ui.fakeStreakValue = gAv:create_textbox({
        title = "Shown Streak",
        placeholder = "e.g. 10, 999",
        default = tostring(C.fakeStreakValue),
        callback = function(v)
            local n = tonumber(v)
            if n then
                C.fakeStreakValue = math.max(0, math.floor(n))
                if C.fakeStreak then
                    refreshCosmetics()
                end
            end
        end,
    })

    local gEm = kTab:create_group("Visual Emote Player", "left")
    local emMatches = searchEmotes("", 25)
    local pickedEm, emQuery = emMatches[1] or "", ""
    local emLbl =
        gEm:create_label({ title = "Emotes", text = string.format("%d emotes available (local)", #getAllEmotes()) })
    local emDrop
    gEm:create_textbox({
        title = "Search Emote",
        placeholder = "Dance, Sit, Griddy...",
        default = "",
        callback = function(v)
            emQuery = tostring(v or "")
            emMatches = searchEmotes(emQuery, 25)
            pickedEm = emMatches[1] or ""
            if emDrop and emDrop.set_options then
                emDrop:set_options(emMatches, pickedEm)
            end
            emLbl:set_text(string.format("%d matches (top: %s)", #emMatches, pickedEm ~= "" and pickedEm or "-"))
        end,
    })
    emDrop = gEm:create_dropdown({
        title = "Matches (Top 25)",
        options = emMatches,
        default = pickedEm,
        callback = function(v)
            pickedEm = v
        end,
    })
    gEm:create_button({
        title = "Play Emote (Visual)",
        button_text = "Play",
        callback = function()
            local target = pickedEm ~= "" and pickedEm or (emQuery ~= "" and searchEmotes(emQuery, 1)[1]) or ""
            if target == "" then
                emLbl:set_text("no emote matched")
                return
            end
            local _, msg = playVisualEmote(target)
            emLbl:set_text(msg)
        end,
    })
    gEm:create_button({
        title = "Stop Emote",
        button_text = "Stop",
        callback = function()
            stopVisualEmote()
            emLbl:set_text("emote stopped")
        end,
    })

    local gSw = kTab:create_group("Visual Sword Changer", "right")
    local swMatches = searchSwords("", 25)
    local pickedSw = (C.visualSwordName ~= "" and C.visualSwordName) or swMatches[1] or ""
    local swQuery = ""
    local swLbl =
        gSw:create_label({ title = "Swords", text = string.format("%d swords available (local)", #getAllSwordNames()) })
    local swDrop
    gSw:create_textbox({
        title = "Search Sword",
        placeholder = "Abyssal, Dual, Katana...",
        default = "",
        callback = function(v)
            swQuery = tostring(v or "")
            swMatches = searchSwords(swQuery, 25)
            pickedSw = swMatches[1] or ""
            if swDrop and swDrop.set_options then
                swDrop:set_options(swMatches, pickedSw)
            end
            swLbl:set_text(string.format("%d matches (top: %s)", #swMatches, pickedSw ~= "" and pickedSw or "-"))
        end,
    })
    swDrop = gSw:create_dropdown({
        title = "Matches (Top 25)",
        options = swMatches,
        default = pickedSw,
        callback = function(v)
            pickedSw = v
        end,
    })
    S.ui.visualSword = gSw:create_toggle({
        title = "Keep Sword on Respawn",
        default = C.visualSword,
        callback = function(v)
            if not v then
                C.visualSword, C.visualSwordName = false, ""
                local _, msg = restoreRealSword(lp.Character)
                swLbl:set_text(msg)
                return
            end
            local target = pickedSw
            local ok, msg = applyVisualSword(lp.Character, target)
            if COSM.stopped or msg == "equip cancelled" then
                return
            end
            if ok then
                C.visualSword, C.visualSwordName = true, target
                hookVisualSword(lp.Character)
            else
                S.ui.visualSword:set_value(false, true)
            end
            swLbl:set_text(msg)
        end,
    })
    S.ui.visualSwordAudio = gSw:create_toggle({
        title = "Custom Sword Audio",
        default = C.visualSwordAudio,
        callback = function(v)
            C.visualSwordAudio = v
        end,
    })
    gSw:create_button({
        title = "Equip Selected Sword",
        button_text = "Equip",
        callback = function()
            local target = pickedSw ~= "" and pickedSw or (swQuery ~= "" and searchSwords(swQuery, 1)[1]) or ""
            if target == "" then
                swLbl:set_text("no sword matched")
                return
            end
            local ok, msg = applyVisualSword(lp.Character, target)
            if ok then
                C.visualSwordName = target
                task.spawn(playVisualSwordAudio, target)
            end
            swLbl:set_text(ok and ("equipped: " .. target) or ("failed: " .. tostring(msg)))
        end,
    })
    gSw:create_button({
        title = "Restore Real Sword",
        button_text = "Restore",
        callback = function()
            C.visualSword, C.visualSwordName = false, ""
            if S.ui.visualSword then
                S.ui.visualSword:set_value(false, true)
            end
            local ok, msg = restoreRealSword(lp.Character)
            swLbl:set_text(
                ok and ("restored: " .. tostring(COSM.realSwordName or lp:GetAttribute("CurrentlyEquippedSword")))
                    or tostring(msg)
            )
        end,
    })

    local gExp = kTab:create_group("Visual Explosion Changer", "right")
    local expMatches = searchExplosions("", 25)
    local pickedExp = (C.visualExplosionName ~= "" and C.visualExplosionName) or expMatches[1] or ""
    local expQuery = ""
    local expLbl = gExp:create_label({
        title = "Explosions",
        text = string.format("%d explosions available (local)", #getAllExplosionNames()),
    })
    local expDrop
    gExp:create_textbox({
        title = "Search Explosion",
        placeholder = "Ice, Flame, Void...",
        default = "",
        callback = function(v)
            expQuery = tostring(v or "")
            expMatches = searchExplosions(expQuery, 25)
            pickedExp = expMatches[1] or ""
            if expDrop and expDrop.set_options then
                expDrop:set_options(expMatches, pickedExp)
            end
            expLbl:set_text(string.format("%d matches (top: %s)", #expMatches, pickedExp ~= "" and pickedExp or "-"))
        end,
    })
    expDrop = gExp:create_dropdown({
        title = "Matches (Top 25)",
        options = expMatches,
        default = pickedExp,
        callback = function(v)
            pickedExp = v
            C.visualExplosionName = v
        end,
    })
    S.ui.visualExplosion = gExp:create_toggle({
        title = "Explosion After Recent Deflect",
        default = C.visualExplosion,
        callback = function(v)
            C.visualExplosion = v
            if v and pickedExp ~= "" then
                C.visualExplosionName = pickedExp
            end
        end,
    })
    gExp:create_button({
        title = "Preview Explosion Here",
        button_text = "Preview",
        callback = function()
            local target = pickedExp ~= "" and pickedExp or (expQuery ~= "" and searchExplosions(expQuery, 1)[1]) or ""
            if target == "" then
                expLbl:set_text("no explosion matched")
                return
            end
            local _, msg = playVisualExplosion(target)
            expLbl:set_text(msg)
        end,
    })
end

local function buildHumanLiveSettingsTabs()
    local hTab = ui:create_tab("Humanize", "file:player", "VISUALS")
    local gHum = hTab:create_group("Humanize Parry", "left")
    S.ui.humanize = gHum:create_toggle({
        title = "Humanize Parry",
        default = C.jitter > 0 or C.skipChance > 0,
        callback = function(v)
            if v then
                if C.jitter <= 0 then
                    C.jitter = 0.012
                end
                if C.cooldownJitterPct <= 0 then
                    C.cooldownJitterPct = 10
                end
            else
                C.jitter, C.skipChance, C.cooldownJitterPct = 0, 0, 0
            end
            repaint()
        end,
    })
    S.ui.jitterMs = gHum:create_slider({
        title = "Timing Jitter (+/- ms)",
        min = 0,
        max = 60,
        default = C.jitter * 1000,
        rounding = 0,
        callback = function(v)
            C.jitter = v / 1000
        end,
    })
    S.ui.cooldownJitterPct = gHum:create_slider({
        title = "Cooldown Jitter %",
        min = 0,
        max = 50,
        default = C.cooldownJitterPct,
        rounding = 0,
        callback = function(v)
            C.cooldownJitterPct = v
        end,
    })
    S.ui.whiffPct = gHum:create_slider({
        title = "Whiff Rate %",
        min = 0,
        max = 10,
        default = C.skipChance * 100,
        rounding = 1,
        callback = function(v)
            C.skipChance = v / 100
        end,
    })
    gHum:create_label("Whiff causes a 2.1s lock; 0% is safest.")

    local lTab = ui:create_tab("Live", "file:chart", "SYSTEM")
    local gSess = lTab:create_group("Session", "left")
    local performance = gSess:create_label({ title = "Rendering", text = "Sampling frames…" })
    local frames, elapsed, longest = 0, 0, 0
    track(RunService.RenderStepped:Connect(function(dt)
        frames += 1
        elapsed += dt
        longest = math.max(longest, dt)
        if elapsed >= 1 then
            performance:set_text(string.format("%.0f FPS · Longest frame %.1f ms", frames / elapsed, longest * 1000))
            frames, elapsed, longest = 0, 0, 0
        end
    end))
    local hotbarLbl = gSess:create_label({ title = "Hotbar", text = "Parry hotbar: unavailable" })
    local liveLbl = gSess:create_label({ title = "Session stats", text = "starting..." })
    R.session = function()
        local pg = lp:FindFirstChildOfClass("PlayerGui")
        local hb = pg and pg:FindFirstChild("Hotbar")
        local blk = hb and hb:FindFirstChild("Block")
        local grad = blk and blk:FindFirstChildOfClass("UIGradient")
        local status = "unavailable"
        if hb and hb:IsA("ScreenGui") and hb.Enabled and blk and blk:IsA("GuiObject") and blk.Visible and grad then
            status = grad.Offset.Y >= 0.49 and "ready" or "cooldown"
        end
        hotbarLbl:set_text("Parry hotbar: " .. status)
        local total = ST.press
        local acc = total > 0 and (ST.deflect / total * 100) or 0
        liveLbl:set_text(
            string.format(
                "state %s   mode %s\npress %d   deflect %d (%.1f%%)\nwhiff %d   death %d   abort %d\nspam %d  clash %d  panic %d  abil %d\nblocked %d   range %.1f   ping %.0f\nlock %.2fs   last %s",
                ST.training and "Lobby Training" or ST.alive and "Alive" or "Dead",
                ST.mode,
                total,
                ST.deflect,
                acc,
                ST.whiff,
                ST.death,
                ST.abort,
                ST.spam,
                ST.clash,
                ST.panic,
                ST.ability,
                ST.blocked or 0,
                ST.range,
                ST.ping,
                ST.lock,
                tostring(ST.last)
            )
        )
    end
    gSess:create_button({
        title = "Reset Stats",
        button_text = "Reset",
        callback = function()
            if api.reset then
                api.reset()
            end
        end,
    })

    local gTune = lTab:create_group("Tuning", "left")
    S.ui.maxPressDist = gTune:create_slider({
        title = "Max Press Distance (studs)",
        min = 30,
        max = 90,
        default = C.maxPressDist,
        rounding = 0,
        callback = function(v)
            C.maxPressDist = v
        end,
    })
    S.ui.ttrHi = gTune:create_slider({
        title = "Press Window Late Edge (s)",
        min = 0.10,
        max = 0.30,
        default = C.ttrHi,
        rounding = 3,
        callback = function(v)
            C.ttrHi = v
        end,
    })
    S.ui.fflags = gTune:create_toggle({
        title = "Apply Low-Latency FFlags on Reload",
        default = C.fflags,
        callback = function(v)
            C.fflags = v
        end,
    })
    gTune:create_button({
        title = "Apply Low-Latency FFlags Now",
        button_text = "Apply",
        callback = function()
            ST.last = "fflags applied (" .. tostring(applyPerfFFlags()) .. ")"
        end,
    })

    local gUtil = lTab:create_group("Rewards & Config", "right")
    S.ui.antiAfk = gUtil:create_toggle({
        title = "Anti-AFK (Prevent Idle Kick)",
        default = C.antiAfk,
        callback = function(v)
            C.antiAfk = v
        end,
    })
    gUtil:create_button({
        title = "Claim All Rewards",
        button_text = "Claim",
        callback = function()
            claimAllRewards()
        end,
    })
    gUtil:create_button({
        title = "Spin Hourly Wheel",
        button_text = "Spin",
        callback = function()
            local r = findNetRemote("RE/HourlyWheel/ProcessRoll")
            if r and r:IsA("RemoteEvent") then
                pcall(function()
                    r:FireServer()
                end)
                ST.last = "hourly wheel spin sent"
            else
                ST.last = "hourly wheel remote missing"
            end
        end,
    })
    S.ui.codeInput = gUtil:create_textbox({
        title = "Promo Code",
        placeholder = "enter code...",
        default = C.codeInput,
        callback = function(v)
            if type(v) == "string" then
                C.codeInput = v
            end
        end,
    })
    gUtil:create_button({
        title = "Redeem Code",
        button_text = "Redeem",
        callback = function()
            redeemPromoCode(C.codeInput)
        end,
    })
    gUtil:create_button({
        title = "Save Config",
        button_text = "Save",
        callback = function()
            local _, msg = saveConfigFile()
            ST.last = msg
        end,
    })
    gUtil:create_button({
        title = "Reset Config to Defaults",
        button_text = "Reset",
        callback = function()
            local _, msg = api.resetConfig()
            ST.last = msg
        end,
    })

    ui:create_settings({
        version = api.version .. " " .. api.build,
        description = "Adaptive distance-slope autoparry, clash engine, client-side ESP & visual cosmetics.",
        notes = "All cosmetics are 100% client-side.",
    })
end

buildParryClashTabs()
buildAbilityVisualTabs()
buildCosmeticsTab()
buildHumanLiveSettingsTabs()

task.spawn(function()
    local lastSlow = 0
    local nextWarning = {}
    local function update(name)
        local ok, err = pcall(R[name])
        local now = os.clock()
        if not ok and now >= (nextWarning[name] or 0) then
            nextWarning[name] = now + 10
            warn("[nsmw] " .. name .. ": " .. tostring(err))
        end
    end
    while not COSM.stopped do
        task.wait(0.35)
        if COSM.stopped then
            break
        end
        update("ping")
        update("session")
        local now = os.clock()
        if now - lastSlow >= 1.0 then
            lastSlow = now
            update("threat")
        end
    end
end)

espSync()
refreshCosmetics()

api.ui = S.ui
api.controls = S.controls
print(string.format("[nsmw/bladeball] online — Keypress (F) | mode %s", C.pressMode))
return api
