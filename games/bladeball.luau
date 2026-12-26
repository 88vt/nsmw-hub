-- NSMW · Blade Ball
-- Auto parry: OS-level Keypress / Mouse and External OS input.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
    fflags = false,

    ttrLo = 0.05,
    ttrHi = 0.21,
    minClosing = 12,
    minNet = 25,
    contactMargin = 2.5,
    shield = 0.55,
    whiffLock = 2.10,
    holdMs = 45,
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
    cooldownMs = 550,
    cooldownGuard = true,
    minReactionMs = 0,
    pingOverride = 0,
    jitter = 0,
    skipChance = 0,
    cooldownJitterPct = 0,

    pressMode = "Predictive",
    parryInput = "Auto",
    curveMode = "Off",
    triggerTime = 0.10,

    clashSpam = false,
    clashDist = 24,
    clashEnemyDist = 16,
    clashSpacing = false,
    clashAbility = false,
    unlockClashGuard = true,

    manualSpamKey = Enum.KeyCode.X,
    autoSpam = false,
    autoSpamDist = 26,
    spamIntervalMs = 120,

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
    antiAfk = false,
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
local version, build = "v68", "r44"
local keyNames = { "X", "C", "V", "E", "R", "T", "LeftShift", "LeftControl" }
local parryInputs = { "Auto", "Keypress", "Mouse", "External Keypress", "External Mouse" }
local curveModes = { "Off", "Backwards", "Up", "Left", "Right", "Random" }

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
                elseif k == "parryInput" then
                    if table.find(parryInputs, v) then
                        C[k] = v
                    end
                elseif k == "curveMode" then
                    if table.find(curveModes, v) then
                        C[k] = v
                    end
                elseif type(v) == "number" and type(defaults[k]) == "number" then
                    if
                        v >= 0
                        and v < math.huge
                        and (k ~= "shield" or v >= 0.46)
                        and (k ~= "triggerTime" or v <= 0.20)
                        and (k ~= "maxPressDist" or v <= 420)
                        and (k ~= "spamIntervalMs" or v >= 80)
                        and (k ~= "fastPressDist" or v <= 420)
                    then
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
if not table.find(parryInputs, C.parryInput) then
    C.parryInput = "Auto"
end
if not table.find(curveModes, C.curveMode) then
    C.curveMode = "Off"
end
C.antiAfk = false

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
    dribble = 0,
    rejected = 0,
    panic = 0,
    ping = 0,
    pingSpike = 0,
    lock = 0,
    tune = 0,
    range = C.parryDistance,
    last = "-",
    alive = false,
    mode = "Predictive",
    cloneActive = false,
    cloneOwner = nil,
    byReason = {},
    inputMode = "-",
    inputPress = 0,
    inputRelease = 0,
    inputLastPressAt = 0,
    inputLastReleaseAt = 0,
    inputLastAckAt = 0,
    rewardBusy = false,
    lastRewardAt = 0,
    lastPromoAt = 0,
    lastWheelAt = 0,
}

local function bump(reason, field, n)
    local t = ST.byReason[reason]
    if not t then
        t = {}
        ST.byReason[reason] = t
    end
    t[field] = (t[field] or 0) + (n or 1)
end

-- Point-blank kiss/clash cadence down to ~50 CPS at 0 stud.
function ST.closeClashInterval(d, nearD, speed, cap)
    local prox = math.min(d or math.huge, nearD or math.huge)
    local hi = math.max(0.02, cap or 0.18)
    return math.clamp(prox / math.max(speed or 0, 90), 0.02, hi)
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
    FIntRenderLocalLightUpdatesMax = "8",
    FIntRenderLocalLightUpdatesMin = "4",
    DFIntDebugFRMQualityLevelOverride = "1",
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

local function notify(kind, title, text, duration)
    L(string.format("NOTIFY %s: %s", title, text))
    local win = G.BBAP and G.BBAP.window
    if win and type(win.notify) == "function" then
        pcall(function()
            win:notify({ type = kind, title = title, text = text, duration = duration or 3.5 })
        end)
    end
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

local pressing, pressAt, pressSeq, lockUntil, readyAt, nextPressAt, lastDeflectAt = false, 0, 0, 0, 0, 0, 0
local lastRejectCountAt = 0
local clashState = { flipAt = 0, flips = 0, activeUntil = 0, strafeSign = 1, strafeAt = 0, lastJumpAt = 0 }
-- Point-blank (kiss) clash re-arm: after a confirmed deflect with enemy/clone on top of us
-- the ball can be volleyed straight back inside one RTT, so we must tap again immediately
-- instead of waiting for the target attribute or a recede/re-approach round trip.
local kissProximityUntil, kissBypassUntil = 0, 0
local lastTgtBall = nil
local pending = nil
local earlyMissBall = nil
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
local pingState = { spikeSec = 0, spikeUntil = 0, spikePeak = 0, ewma = 0, empSamples = 0 }
local empLat = nil
local pingSamples = {}
local tuneState = { lo = 0, hi = 0, lateAt = 0, lateCount = 0, at = 0 }
local frameState = { ewma = 1 / 60, hitchSec = 0, hitchUntil = 0, pad = 0 }

local function updateFramePad(dt, now)
    local fs = frameState
    local clamped = math.clamp(tonumber(dt) or (1 / 60), 0.002, 0.25)
    fs.ewma = fs.ewma * 0.88 + clamped * 0.12
    if clamped > math.max(0.028, fs.ewma * 1.85) then
        fs.hitchSec = math.max(fs.hitchSec, math.clamp(clamped, 0.02, 0.09))
        fs.hitchUntil = now + 1.5
    elseif now <= fs.hitchUntil then
        fs.hitchSec = fs.hitchSec * math.clamp((fs.hitchUntil - now) / 1.5, 0, 1)
    else
        fs.hitchSec = 0
    end
    fs.pad = math.clamp(math.max(0, fs.ewma - 0.008) * 1.25 + fs.hitchSec, 0, 0.09)
end

local function nudgeTuneHi(delta)
    tuneState.hi = math.clamp(tuneState.hi + delta, -0.04, 0.05)
    ST.tune = (tuneState.lo + tuneState.hi) * 0.5
end

local function recomputeLatency()
    local base = math.clamp(pingMs * 0.00080, 0.012, 0.50)
    local combined = base + pingJitterSec + pingState.spikeSec
    if empLat and C.pingOverride <= 0 then
        -- Blend empirical deflect RTT gently to auto-calibrate executor/server overhead.
        local empEst = math.clamp(empLat * 0.65, 0.015, 0.50)
        local weight = pingState.empSamples >= 6 and 0.45 or 0.30
        combined = math.max(combined, combined * (1 - weight) + empEst * weight)
    end
    latency = math.clamp(combined, 0.012, 0.50)
end

-- Adaptive timing tuner: feed late-ball counts and learned latency back into the press
-- window. Small bounded shifts keep the bot aggressive when healthy and safer under lag.
local function tuneTiming(now, lateCount, nFast, nTgt)
    if now - tuneState.at < 0.5 then
        return
    end
    tuneState.at = now
    local n = tonumber(lateCount) or 0
    local active = (tonumber(nFast) or 0) > 0 or (tonumber(nTgt) or 0) > 0
    if not active then
        tuneState.lo *= 0.90
        tuneState.hi *= 0.90
        ST.tune = (tuneState.lo + tuneState.hi) * 0.5
        return
    end
    if now - tuneState.lateAt > 1.0 then
        tuneState.lateAt = now
        tuneState.lateCount = 0
    end
    if n > 0 then
        tuneState.lateCount += n
    end
    local lateRate = math.clamp(tuneState.lateCount / 6, 0, 1)
    local targetHi = lateRate * 0.06
    local targetLo = -lateRate * 0.02
    tuneState.hi += math.clamp(targetHi - tuneState.hi, -0.01, 0.015)
    tuneState.lo += math.clamp(targetLo - tuneState.lo, -0.008, 0.008)
    tuneState.hi = math.clamp(tuneState.hi, -0.04, 0.05)
    tuneState.lo = math.clamp(tuneState.lo, -0.025, 0.02)
    ST.tune = (tuneState.lo + tuneState.hi) * 0.5
end

local function refreshPing()
    local now = os.clock()
    local ps = pingState
    if C.pingOverride > 0 then
        pingMs = C.pingOverride
        pingJitterSec, ps.spikeSec = 0, 0
        ps.spikePeak, ps.spikeUntil, ps.ewma = 0, 0, 0
        recomputeLatency()
        ST.ping = pingMs
        ST.pingSpike = 0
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
        ps.ewma = n == 1 and p or (ps.ewma * 0.7 + p * 0.3)
        -- Add half of the (p90 - p50) spread so spiky Wi-Fi gets automatic extra lead.
        pingJitterSec = math.clamp((p90 - p50) * 0.0005, 0, 0.08)
        -- Spike guard: react immediately when the newest sample or EWMA jumps above the
        -- rolling median instead of waiting for the 10-sample window to catch up.
        if n >= 2 and (p > p50 * 1.25 + 25 or ps.ewma > p50 * 1.20 + 25) then
            ps.spikePeak = math.max(ps.spikePeak, p, ps.ewma)
            ps.spikeUntil = now + 2.5
        end
        if now <= ps.spikeUntil and ps.spikePeak > 0 then
            local extraMs = math.max(0, ps.spikePeak - pingMs)
            local decay = math.clamp((ps.spikeUntil - now) / 2.5, 0, 1)
            ps.spikeSec = math.clamp(extraMs * 0.0011 * decay, 0, 0.20)
        else
            ps.spikePeak = 0
            ps.spikeSec = 0
        end
        recomputeLatency()
    end
    ST.ping = pingMs
    ST.pingSpike = ps.spikeSec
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
    if ch.Parent.Name ~= "Dead" then
        return nil
    end
    local balls = workspace:FindFirstChild("TrainingBalls")
    local spawn = balls and workspace:FindFirstChild("Spawn")
    local lobby = spawn and spawn:FindFirstChild("LobbyTraining")
    local area = lobby and lobby:FindFirstChild("TrainingArea")
    if area and area:IsA("BasePart") then
        local p = area.CFrame:PointToObjectSpace(r.Position)
        local half = area.Size / 2
        if math.abs(p.X) <= half.X + 2 and math.abs(p.Y) <= half.Y + 10 and math.abs(p.Z) <= half.Z + 2 then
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

local function samplePressRtt(now, b)
    if not pending then
        return
    end
    local dt = now - pending.t
    if dt < 0.018 or dt > 0.80 or C.pingOverride > 0 then
        return
    end
    local v0 = math.max(60, pending.v0 or 60)
    -- Subtract the portion of the round trip spent flying from press point to contact
    -- so the estimate tracks network/executor overhead instead of press distance.
    local contact = pending.minD or 0
    local flight = math.clamp(math.max(0, (pending.d0 or 0) - contact) / v0, 0.0, 0.25)
    local netRtt = dt - flight
    if netRtt < 0.012 or netRtt > 0.55 then
        return
    end
    empLat = empLat and (empLat * 0.80 + netRtt * 0.20) or netRtt
    pingState.empSamples = math.min(40, pingState.empSamples + 1)
    recomputeLatency()
end

local press, releaseBlockKey, tapAbilityKey, releaseAbilityKey
do
local vkF = 0x46

local specialVk = {
    Zero = 0x30, One = 0x31, Two = 0x32, Three = 0x33, Four = 0x34,
    Five = 0x35, Six = 0x36, Seven = 0x37, Eight = 0x38, Nine = 0x39,
    Space = 0x20, LeftShift = 0xA0, RightShift = 0xA1,
    LeftControl = 0xA2, RightControl = 0xA3, LeftAlt = 0xA4,
}

local function keyCodeToVk(key)
    if typeof(key) ~= "EnumItem" then
        return nil
    end
    local name = key.Name
    if #name == 1 then
        local b = string.byte(name)
        if b >= 65 and b <= 90 then
            return b
        end
    end
    return specialVk[name]
end

local function hasOsKeyInput()
    return type(keypress) == "function" and type(keyrelease) == "function"
end

local function hasOsMouseInput()
    return type(mouse1press) == "function" and type(mouse1release) == "function"
end

local function isRbxFocused()
    return type(isrbxactive) ~= "function" or isrbxactive() == true
end

function ST.parryInputMode()
    local mode = C.parryInput
    if mode == "Auto" then
        if hasOsKeyInput() then
            return "Keypress"
        end
        if hasOsMouseInput() then
            return "Mouse"
        end
        if ST.extConnected then
            return "External Keypress"
        end
        return "Keypress"
    end
    return mode
end

local flickState = nil
local flickBindName = "nsmw_curve_flick"
local curveAngles = {
    Backwards = CFrame.Angles(0, math.pi, 0),
    Up = CFrame.Angles(math.rad(75), 0, 0),
    Left = CFrame.Angles(0, math.rad(75), 0),
    Right = CFrame.Angles(0, math.rad(-75), 0),
}
local randomCurves = { "Backwards", "Up", "Left", "Right" }

local function restoreCurveFlick()
    local fs = flickState
    if not fs then
        return
    end
    flickState = nil
    pcall(RunService.UnbindFromRenderStep, RunService, flickBindName)
    if fs.cam and fs.cam.Parent then
        fs.cam.CFrame = fs.cf
    end
end
ST.restoreCurveFlick = restoreCurveFlick

local function applyCurveFlick(hold)
    local mode = C.curveMode
    if not mode or mode == "Off" then
        return
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    if mode == "Random" then
        mode = randomCurves[math.random(#randomCurves)]
    end
    local rot = curveAngles[mode]
    if not rot then
        return
    end
    local baseCf = (flickState and flickState.cam == cam) and flickState.cf or cam.CFrame
    local token = {}
    flickState = { cam = cam, cf = baseCf, rot = rot, token = token }
    cam.CFrame = baseCf * rot
    pcall(RunService.UnbindFromRenderStep, RunService, flickBindName)
    -- Bind after Roblox CameraModule (priority 200) so InputBegan on the next frame sees the flicked CFrame.
    RunService:BindToRenderStep(flickBindName, Enum.RenderPriority.Camera.Value + 50, function()
        local fs = flickState
        if not fs or fs.token ~= token then
            pcall(RunService.UnbindFromRenderStep, RunService, flickBindName)
            return
        end
        if fs.cam and fs.cam.Parent then
            fs.cam.CFrame = fs.cf * fs.rot
        end
    end)
    task.delay(math.max(hold, 0.05), function()
        if flickState and flickState.token == token then
            restoreCurveFlick()
        end
    end)
end

local function warnOsInput(msg)
    local now = os.clock()
    if now - (ST.osInputWarnAt or 0) > 2 then
        ST.osInputWarnAt = now
        L(msg)
    end
end

local extWsUrl = "ws://127.0.0.1:28465"
local extWs, extWsConnecting, extWsNextTry = nil, false, 0

local function closeExtWs()
    local ws = extWs
    extWs = nil
    ST.extConnected = false
    if ws then
        local wsApi = WebSocket or websocket
        if type(wsApi) == "table" and type(wsApi.Close) == "function" then
            pcall(wsApi.Close, ws)
        else
            pcall(function()
                ws:Close()
            end)
        end
    end
end
ST.closeExtWs = closeExtWs

local function ensureExtWs()
    if extWs then
        return extWs
    end
    local now = os.clock()
    if extWsConnecting or now < extWsNextTry then
        return nil
    end
    local wsApi = WebSocket or websocket
    local connectFn = type(wsApi) == "table" and (wsApi.connect or wsApi.Connect)
    if type(connectFn) ~= "function" then
        return nil
    end
    extWsConnecting = true
    extWsNextTry = now + 2
    task.spawn(function()
        local ok, sock = pcall(connectFn, extWsUrl)
        extWsConnecting = false
        if ok and sock then
            extWs = sock
            ST.extConnected = true
            pcall(function()
                if sock.OnClose then
                    sock.OnClose:Connect(function()
                        if extWs == sock then
                            extWs = nil
                            ST.extConnected = false
                        end
                    end)
                end
            end)
            L("External OS helper connected")
        end
    end)
    return nil
end
ST.ensureExtWs = ensureExtWs
if C.parryInput == "External Keypress" or C.parryInput == "External Mouse" then
    ensureExtWs()
end

local function sendExtCmd(cmd)
    local sock = ensureExtWs()
    if not sock then
        return false
    end
    local wsApi = WebSocket or websocket
    local ok
    if type(wsApi) == "table" and type(wsApi.Send) == "function" then
        ok = pcall(wsApi.Send, sock, cmd)
    else
        ok = pcall(function()
            sock:Send(cmd)
        end)
    end
    if not ok then
        closeExtWs()
        return false
    end
    return true
end

-- SwordsController guards its F bind with two local booleans (u175/u173) that stay true
-- until ParrySuccess returns (~1 RTT). In 0-stud / Encrypted Clone rallies (v > 250), the ball
-- rebounds faster than 1 RTT. Clearing u175/u173 without hooking PRY lets native OS input enter
-- the genuine SwordsController -> ParryFuncTiming -> PRY -> BlockInputReport path at ~45 CPS.
local guardState = { fn = nil, nextTry = 0 }

local function findNativeGuard()
    local now = os.clock()
    local gs = guardState
    if gs.fn or now < gs.nextTry then
        return gs.fn
    end
    gs.nextTry = now + 15
    if
        type(filtergc) ~= "function"
        or type(debug) ~= "table"
        or type(debug.getupvalue) ~= "function"
        or type(debug.setupvalue) ~= "function"
    then
        return nil
    end
    local ok, fn = pcall(filtergc, "function", { Constants = { "Alpha Mode", "alpha sike" }, IgnoreExecutor = true }, true)
    if not ok or type(fn) ~= "function" then
        return nil
    end
    local ok2, b2 = pcall(debug.getupvalue, fn, 2)
    local ok3, b3 = pcall(debug.getupvalue, fn, 3)
    local ok4, v4 = pcall(debug.getupvalue, fn, 4)
    local ok5, v5 = pcall(debug.getupvalue, fn, 5)
    if ok2 and type(b2) == "boolean" and ok3 and type(b3) == "boolean" and ok4 and type(v4) == "string" and ok5 and v5 == lp then
        gs.fn = fn
        return fn
    end
    return nil
end

local function openNativeGuard()
    if not C.unlockClashGuard then
        return false
    end
    local fn = findNativeGuard()
    if not fn then
        return false
    end
    pcall(debug.setupvalue, fn, 2, false)
    pcall(debug.setupvalue, fn, 3, false)
    return true
end
ST.openNativeGuard = openNativeGuard

local function triggerBlockInput(hold, warnUnavailable, allowCurve, unlockGuard)
    local mode = ST.parryInputMode()
    local focused = isRbxFocused()
    local okDown = false
    local isExt = (mode == "External Keypress" or mode == "External Mouse")

    if unlockGuard then
        openNativeGuard()
    end

    if mode == "External Keypress" or mode == "External Mouse" then
        if focused then
            local holdMs = math.max(1, math.round(hold * 1000))
            local cmd = (mode == "External Mouse") and ("m1tap:" .. holdMs) or ("tap:46:" .. holdMs)
            if allowCurve and ensureExtWs() then
                applyCurveFlick(hold)
            end
            okDown = sendExtCmd(cmd)
            if not okDown and warnUnavailable then
                warnOsInput("External OS helper offline (run tools\\os_input_helper.ps1)")
            end
        elseif warnUnavailable then
            warnOsInput("External OS skipped: window unfocused")
        end
    elseif mode == "Mouse" then
        if hasOsMouseInput() and focused then
            if allowCurve then
                applyCurveFlick(hold)
            end
            okDown = pcall(mouse1press)
        elseif warnUnavailable then
            warnOsInput("OS Mouse unavailable or window unfocused")
        end
    else
        mode = "Keypress"
        if hasOsKeyInput() and focused then
            if allowCurve then
                applyCurveFlick(hold)
            end
            okDown = pcall(keypress, vkF)
        elseif warnUnavailable then
            warnOsInput("OS Keypress unavailable or window unfocused")
        end
    end

    if not okDown then
        restoreCurveFlick()
        return false
    end

    ST.inputMode = mode
    ST.inputPress = (ST.inputPress or 0) + 1
    ST.inputLastPressAt = os.clock()
    pressSeq = (pressSeq or 0) + 1
    local mySeq = pressSeq
    task.delay(hold, function()
        if pressSeq ~= mySeq then
            return
        end
        if isExt then
            ST.inputRelease = (ST.inputRelease or 0) + 1
            ST.inputLastReleaseAt = os.clock()
        else
            releaseBlockKey()
        end
        pressing = false
    end)
    return true
end
ST.triggerBlockInput = triggerBlockInput

press = function(fastClash, fastHold)
    if pressing then
        if not (fastClash and os.clock() - pressAt >= 0.014) then
            return false
        end
        pressSeq = (pressSeq or 0) + 1
        releaseBlockKey()
        pressing = false
    end
    pressing = true
    local hold = (fastClash or fastHold) and 0.015 or math.max(0.025, C.holdMs / 1000)
    if triggerBlockInput(hold, true, not fastClash, fastClash == true or ST.training == true) then
        return true
    end
    pressing = false
    return false
end

releaseBlockKey = function()
    local okUp = false
    if ST.inputMode == "External Mouse" then
        okUp = sendExtCmd("m1u")
    elseif ST.inputMode == "External Keypress" then
        okUp = sendExtCmd("ku:46")
    elseif ST.inputMode == "Mouse" then
        if hasOsMouseInput() then
            okUp = pcall(mouse1release)
        end
    elseif hasOsKeyInput() then
        okUp = pcall(keyrelease, vkF)
    end
    if okUp then
        ST.inputRelease = (ST.inputRelease or 0) + 1
        ST.inputLastReleaseAt = os.clock()
    end
    return okUp
end

local heldAbilityVk = nil

releaseAbilityKey = function()
    local vk = heldAbilityVk
    if not vk then
        return false
    end
    heldAbilityVk = nil
    return hasOsKeyInput() and pcall(keyrelease, vk) or false
end

tapAbilityKey = function(key, hold)
    local vk = keyCodeToVk(key)
    if not vk or not hasOsKeyInput() or not isRbxFocused() then
        return false
    end
    if heldAbilityVk then
        releaseAbilityKey()
    end
    local okDown = pcall(function()
        pauseForSingularity()
        keypress(vk)
    end)
    if not okDown then
        return false
    end
    heldAbilityVk = vk
    task.delay(hold or 0.04, function()
        if heldAbilityVk == vk then
            releaseAbilityKey()
        end
    end)
    return true
end
end

-- Clone rally: while a clone is point-blank, keep native F keypresses flowing at a
-- human-ish 4-7 CPS with jitter instead of waiting a full RTT for ParrySuccess.
local rushState = { nextAt = 0, count = 0, lastCount = 0, warned = false }
-- Our own Dribble activation is local for a while before the server replicates
-- DribbleActive onto the ball (it can wait for the ball to come back around).
-- Suppress auto-parry for that gap so we do not press F on the ball we are dribbling.
local dribbleState = {
    ownUntil = 0,
    pendingUntil = 0,
    armAt = 0,
    armFrom = nil,
    confirmed = false,
    lastCounts = nil,
    suspectUntil = 0,
    holdLogAt = 0,
}
function dribbleState.readCounts()
    local ok, n = pcall(function()
        return tonumber(lp.PlayerGui.Hotbar.Ability.ready.counts.Text)
    end)
    return ok and n or nil
end

function dribbleState.arm(now, source)
    local counts = dribbleState.readCounts()
    if counts ~= nil and counts <= 0 then
        return
    end
    -- The game's own Dribble handler may have decremented the counter before our hook runs.
    local prev = dribbleState.lastCounts
    local already = counts ~= nil and prev ~= nil and counts < prev
    local baseline = prev
    if baseline == nil or (counts ~= nil and counts > baseline) then
        baseline = counts
    end
    if counts ~= nil then
        dribbleState.lastCounts = counts
    end
    local window = math.max(1.5, latency * 3 + 0.8)
    dribbleState.pendingUntil = now + window
    dribbleState.ownUntil = math.max(dribbleState.ownUntil, dribbleState.pendingUntil)
    dribbleState.armAt = now
    dribbleState.armFrom = baseline
    dribbleState.confirmed = baseline == nil or already
    kissBypassUntil = 0
    L(string.format("DRIBBLE own arm (%s) window=%.2f", source, window))
end

function dribbleState.cancel(reason)
    if dribbleState.pendingUntil == 0 and dribbleState.ownUntil <= os.clock() then
        return
    end
    dribbleState.pendingUntil = 0
    dribbleState.ownUntil = 0
    dribbleState.confirmed = false
    L("DRIBBLE own cancel (" .. tostring(reason) .. ")")
end

function dribbleState.tick(now)
    local ds = dribbleState
    local counts = ds.readCounts()
    if counts ~= nil then
        if ds.lastCounts ~= nil and counts < ds.lastCounts then
            if ds.pendingUntil > now then
                ds.confirmed = true
                if now - ds.armAt > 0.25 then
                    ds.armFrom = counts
                    ds.pendingUntil = now + 1.2
                    ds.ownUntil = math.max(ds.ownUntil, ds.pendingUntil)
                    L(string.format("DRIBBLE own late confirm cnt=%d", counts))
                end
            elseif ds.suspectUntil and now <= ds.suspectUntil then
                ds.confirmed = true
                ds.armFrom = counts
                ds.pendingUntil = now + 1.2
                ds.ownUntil = math.max(ds.ownUntil, ds.pendingUntil)
                L(string.format("DRIBBLE own late confirm cnt=%d", counts))
            end
        end
        ds.lastCounts = counts
    end
    if ds.pendingUntil == 0 then
        return
    end
    if now > ds.pendingUntil then
        ds.cancel("timeout")
        return
    end
    if ds.pendingUntil > 0 and not ds.confirmed then
        local cur = ds.readCounts()
        if ds.armFrom and cur and cur < ds.armFrom then
            ds.confirmed = true
            ds.pendingUntil = now + 1.2
            ds.ownUntil = math.max(ds.ownUntil, ds.pendingUntil)
            L(string.format("DRIBBLE own confirmed cnt=%d", cur))
        elseif now - ds.armAt > 0.20 then
            ds.suspectUntil = now + 1.2
            ds.cancel("not activated")
        end
    end
end

local function cloneRushPress(now)
    local rs = rushState
    if now < rs.nextAt or now <= dribbleState.ownUntil or pressing then
        return false
    end
    rs.nextAt = now + 0.022
    pressing = true
    if ST.triggerBlockInput(0.012, false, false, true) then
        pressAt = now
        rs.count += 1
        return true
    end
    pressing = false
    return false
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

-- abilityKey and abilityReady follow below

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

-- A ball held in place (Freeze, Time Hole, etc.) has ~0 velocity and does not move.
-- Pressing on it is a wasted/whiffing parry (and the autospam/panic repeat locks the
-- Block slot right before the ability releases the ball at high speed).
local function updateStall(st, pos, now, speed)
    local moved = st.stallPos == nil or speed >= 6 or (pos - st.stallPos).Magnitude >= 0.5
    if moved then
        st.stallPos = pos
        st.stillSince = now
        st.stalled = false
    elseif not st.stalled and now - (st.stillSince or now) >= 0.08 then
        st.stalled = true
    end
    return st.stalled == true
end

local function sample(b, d, now, pos)
    local h = hist[b]
    if not h then
        h = {}
        hist[b] = h
    end
    local last = h[#h]
    if not last or now - last[1] >= C.sampleDt then
        h[#h + 1] = { now, d, pos }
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
    local curvature = 1
    local pathSpeed = nil
    if span >= 0.06 then
        net = (h[1][2] - d) / span
    end
    -- Fit recent position history: path length vs straight-line displacement detects
    -- curving balls without trusting one-frame velocity spikes.
    if span >= 0.04 and #h >= 3 and h[1][3] and pos then
        local straight = (pos - h[1][3]).Magnitude / span
        if straight > 5 then
            local path = 0
            for i = 2, #h do
                local a, b2 = h[i - 1], h[i]
                if a[3] and b2[3] then
                    path = path + (b2[3] - a[3]).Magnitude
                end
            end
            pathSpeed = path / span
            curvature = math.clamp(pathSpeed / straight, 1, 2.5)
        end
    end
    return closing, decreasing, net, curvature, pathSpeed
end

local function solve3(m, r)
    for i = 1, 3 do
        local p = i
        for j = i + 1, 3 do
            if math.abs(m[j][i]) > math.abs(m[p][i]) then
                p = j
            end
        end
        if math.abs(m[p][i]) < 1e-12 then
            return nil
        end
        if p ~= i then
            m[i], m[p] = m[p], m[i]
            r[i], r[p] = r[p], r[i]
        end
        for j = i + 1, 3 do
            local f = m[j][i] / m[i][i]
            for k = i, 3 do
                m[j][k] -= f * m[i][k]
            end
            r[j] -= f * r[i]
        end
    end
    local x = { 0, 0, 0 }
    for i = 3, 1, -1 do
        local s = r[i]
        for k = i + 1, 3 do
            s -= m[i][k] * x[k]
        end
        x[i] = s / m[i][i]
    end
    return x[1], x[2], x[3]
end

local BALL_Y_SCALE = 0.65

local function ballVel(b)
    local v = b.AssemblyLinearVelocity
    local z = b:FindFirstChild("zoomies")
    if z and z:IsA("LinearVelocity") then
        local zv = z.VectorVelocity
        if zv.Magnitude > v.Magnitude * 1.15 and zv.Magnitude >= 20 then
            return zv
        end
    end
    return v
end

local function ballDist(ballPos, mePos)
    local dx = ballPos.X - mePos.X
    local dy = (ballPos.Y - mePos.Y) * BALL_Y_SCALE
    local dz = ballPos.Z - mePos.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Earliest t >= 0 at which rel + relVel*t enters the ballDist-metric sphere.
-- Returns 0 when already inside, nil when the linear track never enters it.
local function contactTime(rel, relVel, radius)
    local c = rel:Dot(rel) - radius * radius
    if c <= 0 then
        return 0
    end
    local a = relVel:Dot(relVel)
    if a < 1e-6 then
        return nil
    end
    local b = rel:Dot(relVel)
    if b >= 0 then
        return nil
    end
    local disc = b * b - a * c
    if disc < 0 then
        return nil
    end
    local t = (-b - math.sqrt(disc)) / a
    if t < 0 then
        return nil
    end
    return t
end

local function ballContactTime(ballPos, ballVel, mePos, meVel, radius)
    local rel = Vector3.new(ballPos.X - mePos.X, (ballPos.Y - mePos.Y) * BALL_Y_SCALE, ballPos.Z - mePos.Z)
    local relVel = Vector3.new(ballVel.X - meVel.X, (ballVel.Y - meVel.Y) * BALL_Y_SCALE, ballVel.Z - meVel.Z)
    return contactTime(rel, relVel, radius)
end

-- Fit a quadratic position model p(t) = c0 + c1*t + c2*t^2 (t relative to now) to
-- recent 3D ball history, then intersect the predicted relative path against the
-- moving player's parry sphere using 3 Newton steps. Handles bending/curving balls.
local function trajectoryIntercept(b, now, me, range, myVel, ballRad)
    local h = hist[b]
    if not h or #h < 4 then
        return nil
    end
    local n, s1, s2, s3, s4 = 0, 0, 0, 0, 0
    local p0, p1, p2 = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
    for i = 1, #h do
        local smp = h[i]
        local pos = smp[3]
        if pos then
            local t = smp[1] - now
            local t2 = t * t
            n += 1
            s1 += t
            s2 += t2
            s3 += t2 * t
            s4 += t2 * t2
            for axis = 1, 3 do
                local v = axis == 1 and pos.X or (axis == 2 and pos.Y or pos.Z)
                p0[axis] += v
                p1[axis] += t * v
                p2[axis] += t2 * v
            end
        end
    end
    if n < 4 then
        return nil
    end
    local m = {
        { n, s1, s2 },
        { s1, s2, s3 },
        { s2, s3, s4 },
    }
    local c0, c1, c2 = {}, {}, {}
    for axis = 1, 3 do
        local mm = { { m[1][1], m[1][2], m[1][3] }, { m[2][1], m[2][2], m[2][3] }, { m[3][1], m[3][2], m[3][3] } }
        local rr = { p0[axis], p1[axis], p2[axis] }
        local a0, a1, a2 = solve3(mm, rr)
        if a0 == nil then
            return nil
        end
        c0[axis], c1[axis], c2[axis] = a0, a1, a2
    end
    local function relAt(t)
        local bx = c0[1] + c1[1] * t + c2[1] * t * t - me.X - myVel.X * t
        local by = c0[2] + c1[2] * t + c2[2] * t * t - me.Y - myVel.Y * t
        local bz = c0[3] + c1[3] * t + c2[3] * t * t - me.Z - myVel.Z * t
        return Vector3.new(bx, by * BALL_Y_SCALE, bz)
    end
    local function relVelAt(t)
        local bx = c1[1] + 2 * c2[1] * t - myVel.X
        local by = c1[2] + 2 * c2[2] * t - myVel.Y
        local bz = c1[3] + 2 * c2[3] * t - myVel.Z
        return Vector3.new(bx, by * BALL_Y_SCALE, bz)
    end
    local function activeWindow()
        local last = h[#h]
        return last and (now - last[1]) or 99
    end
    if activeWindow() > 0.12 then
        return nil
    end
    local radius = range + (ballRad or 0)
    local tau = 0
    if relAt(0).Magnitude <= radius then
        return 0
    end
    for _ = 1, 3 do
        local rel = relAt(tau)
        local dist = rel.Magnitude
        local v = relVelAt(tau)
        local f = dist - radius
        local df = dist > 1e-3 and rel:Dot(v) / dist or -v.Magnitude
        if math.abs(df) < 1e-3 then
            break
        end
        tau = math.clamp(tau - f / df, 0, 1.2)
    end
    if tau < 0 or tau > 1.2 then
        return nil
    end
    local finalDist = relAt(tau).Magnitude
    if math.abs(finalDist - radius) > math.max(2.5, radius * 0.45) then
        return nil
    end
    return tau
end

local cosStraight = 0.996
local function straightFor(st, relV, now, opening)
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
    local dot = st.dir:Dot(u)
    -- During the brief opening of a new pass, a ball that was flying away can
    -- reverse inside two samples. Keep the timer through a sharp reversal rather
    -- than re-seeding it and losing straightFast/anti-curve speed.
    if dot >= cosStraight or (opening and dot <= -0.5) then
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

local function computeTimingWindow(est, curving, missConf, isTraining)
    local extraLat = math.max(0, latency - baseLat)
    local lagK = math.clamp((est - 120) / 130, 0, 1)
    local fPad = frameState.hitchSec + math.max(0, frameState.ewma - 0.018) * 1.1
    local shift = extraLat + C.renderLag * lagK + fPad * 0.45
    local lo = math.max(0.015, C.ttrLo + shift + tuneState.lo)
    local capBoost = math.max(0, tuneState.hi)
    local baseHiCap = est < 140 and 0.20 or 0.22
    local hiCap = math.min(0.36, baseHiCap + extraLat * 0.85 + fPad * 0.5 + capBoost)
    local hi = math.min(hiCap, C.ttrHi + shift + tuneState.hi)
    local hiEff = hi
    if est > 260 and (missConf > 0.50 or curving) then
        local conf = curving and 0.72 or missConf
        local lead = (conf - 0.50) * 0.12 * math.clamp((est - 260) / 180, 0, 1)
        hiEff = math.min(math.min(0.40, 0.26 + extraLat * 1.0 + fPad * 0.5 + capBoost), hi + lead)
    end
    if isTraining then
        local trainHiExtra = math.clamp((est - 220) / 600, 0, 0.045) + (curving and 0.02 or 0)
        hiEff = math.min(0.42, hiEff + trainHiExtra)
    end
    return lo, hiEff
end

local function computeBallTime(rem, est, vMag, tContact, trajT, acc, settled, curving, curvature)
    local t = tContact or (rem / est)
    local minPhysT = (rem / math.max(est, vMag, 1)) * 0.78
    if acc > 35 and rem > 0 and settled then
        local disc = est * est + 2 * acc * rem
        if disc > 0 then
            t = math.max(minPhysT, math.min(t, (-est + math.sqrt(disc)) / acc))
        end
    end
    if trajT and trajT >= 0 then
        local safeTraj = math.max(minPhysT, trajT)
        local wTraj = (curving and (curvature or 1) > 1.08) and 0.80 or (tContact and 0.72 or 0.65)
        t = math.clamp(t * (1 - wTraj) + safeTraj * wTraj, minPhysT, 1.5)
    end
    return t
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
    -- Only re-arm for an instant same-tick re-tap when the ball actually met us point-blank
    -- in PvP (never in Training Lobby, where the replicated ball still travels toward us for
    -- ~1 RTT after ParrySuccess with from=lp.Name).
    local closeContact = (not pending) or pending.minD <= 18
    local dst = bstate[b]
    local ownDribbleHit = dst ~= nil
        and dst.dribbleMine == true
        and not dst.dribbleReturnDone
        and b:GetAttribute("DribbleActive") == true
    local kissRearm = (not ST.training) and now <= kissProximityUntil and closeContact and not ownDribbleHit
    if dst then
        dst.dir = nil
        dst.tgtSince = now
        if ownDribbleHit then
            -- Our own Dribble returned to us and was parried: keep the ball handled through the
            -- DribbleActive clear/target flip so its ghost is never re-pressed into the 1.3s lock.
            dst.dribbleReturnDone = true
            dst.handled = true
            dst.handledAt = now
            dst.handledD = (pending and pending.minD) or dst.handledD
            dst.receded = false
            dst.kissRearmUntil = nil
            dst.dribbleOwnUntil = now + math.max(0.25, latency * 1.2 + 0.12)
        elseif kissRearm then
            -- Enemy/clone is point-blank: arm one immediate re-press (bounded by kissRearmUntil)
            -- so the returning volley is met instead of dying at d=0.
            dst.handled = false
            dst.handledAt = now
            dst.receded = false
            dst.kissRearmUntil = now + 0.12
            kissBypassUntil = now + 0.14
        else
            -- Keep the ball handled through the post-deflect window: the client still sees the
            -- old incoming ball for ~RTT until the server retargets it. Clearing handled here
            -- let panic/clash press again on that stale ball and trigger the 1.3s whiff lock.
            dst.handled = true
            dst.handledAt = now
            dst.handledD = (pending and pending.minD) or dst.handledD
            dst.receded = false
        end
    end
    -- Server resets parry cooldown immediately on deflect; zero artificial wait for clashes
    readyAt = now
    nextPressAt = now
    lockUntil = 0
    lastDeflectAt = now
    if pending then
        samplePressRtt(now, b)
        if pending.strict then
            local pMin = pending.minD or 99
            local pRange = pending.range or C.parryDistance
            local dtMin = (pending.tMin or pending.t) - pending.t
            if pMin <= 7 then
                nudgeTuneHi(0.010)
            elseif pMin >= pRange + 22 or dtMin > (latency + frameState.pad + 0.22) then
                nudgeTuneHi(-0.008)
            else
                tuneState.hi = tuneState.hi * 0.92
                ST.tune = (tuneState.lo + tuneState.hi) * 0.5
            end
        end
        L(
            string.format(
                "RESULT DEFLECT d0=%.0f min=%.0f dt=%.0fms%s",
                pending.d0,
                pending.minD,
                (pending.tMin - pending.t) * 1000,
                (tag or "") .. (ownDribbleHit and " dribbleOwn" or "") .. (kissRearm and " kiss" or "")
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
        elseif d > pending.minD + 6.0 and now - pending.t > (pending.strict and 0.25 or 0.55) then
            rebound = true
        end
    end
    -- A strict press that visibly rebounds is almost always a parry whose ParrySuccess
    -- remote is still in flight (the replicated ball leaves us ~RTT before the remote
    -- lands). Never end a strict pending early on rebound; wait out the life window.
    if pending.strict then
        rebound = false
    end
    local gone = not (b and b.Parent)
    -- ParrySuccess can arrive a few ms after our local life estimate (high-speed / ping
    -- spikes). Keep a short grace window for strict presses so a confirmed parry is not
    -- mislabeled WHIFF right before the remote lands.
    local life = pending.life or 1.2
    if pending.strict then
        life = life + math.max(0.10, latency * 2)
    end
    if not rebound and not gone and now - pending.t < life then
        return
    end
    local lost = h and h.Health < pending.hp - 0.5
    if lost or not h then
        ST.abort = ST.abort + 1
        bump(pending.reason, "abort")
        L(string.format("RESULT ABORT d0=%.0f min=%.0f (character gone)", pending.d0, pending.minD))
        local st = bstate[b]
        if st then
            st.handled = false
            st.kissRearmUntil = nil
        end
    elseif not pending.strict then
        bump(pending.reason, "spam")
        L(string.format("RESULT SPAM min=%.0f d0=%.0f", pending.minD, pending.d0))
        local st = bstate[b]
        if st then
            st.handled = false
            st.kissRearmUntil = nil
        end
    else
        -- Never infer a deflect from geometry: a ball leaving our own position after a
        -- rejected press looks identical. Only the ParrySuccess remote confirms a parry.
        ST.whiff = ST.whiff + 1
        ST.rejected = (ST.rejected or 0) + 1
        bump(pending.reason, "whiff")
        -- A strict press that expired without a ParrySuccess was rejected server-side:
        -- apply the same slot lockout as the game and allow one emergency retry later
        -- only if the ball is still incoming after the lock.
        local minD = pending.minD or pending.d0 or 0
        local dtMin = (pending.tMin or pending.t) - pending.t
        local whiffPenalty = ST.training and 0.08 or C.whiffLock
        lockUntil = math.max(lockUntil, pending.t + whiffPenalty)
        if (pending.range or C.parryDistance) + C.contactMargin + 4 < minD then
            earlyMissBall = b
            nudgeTuneHi(-0.015)
        elseif dtMin > (latency + frameState.pad + 0.24) then
            nudgeTuneHi(-0.020)
        elseif dtMin <= (latency + frameState.pad + 0.08) then
            nudgeTuneHi(0.015)
        end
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
            st.kissRearmUntil = nil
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
        minReactionMs = 180,
        jitter = 0.04,
        skipChance = 0.08,
        cooldownJitterPct = 35,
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
    ["High Ping"] = {
        ttrLo = 0.08,
        ttrHi = 0.30,
        maxPressDist = 110,
        cooldownMs = 450,
        minReactionMs = 0,
        jitter = 0.0,
        skipChance = 0.0,
        cooldownJitterPct = 0,
        renderLag = 0.11,
        latPad = 0.02,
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

-- Singularity consumes the ability slot (abilityReady turns false) while the cape/orbit is active,
-- so the pause must only end on timeout, character change, or unequip.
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
    if now >= singularityUntil or lp.Character ~= singularityOwner or equippedAbility() ~= "Singularity" then
        singularityOwner = nil
        L("AP pause ended: Singularity")
        return false
    end
    return true
end

local spamHeld = false
track(UIS.InputBegan:Connect(function(input, gp)
    if
        not gp
        and not UIS:GetFocusedTextBox()
        and input.UserInputType == Enum.UserInputType.Keyboard
        and input.KeyCode == abilityKey()
    then
        pauseForSingularity()
        if equippedAbility() == "Dribble" then
            dribbleState.arm(os.clock(), "key")
        end
    end
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        local gui = lp:FindFirstChildOfClass("PlayerGui")
        local bar = gui and gui:FindFirstChild("Hotbar")
        local button = bar and bar:FindFirstChild("Ability")
        if button then
            for _, hit in ipairs(gui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y)) do
                if hit == button or hit:IsDescendantOf(button) then
                    if equippedAbility() == "Singularity" then
                        pauseForSingularity()
                    elseif equippedAbility() == "Dribble" then
                        dribbleState.arm(os.clock(), "tap")
                    end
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
if remotesFolder then
    local abButton = remotesFolder:FindFirstChild("AbilityButtonPress")
    if abButton and abButton:IsA("BindableEvent") then
        track(abButton.Event:Connect(function()
            if equippedAbility() == "Dribble" then
                dribbleState.arm(os.clock(), "button")
            end
        end))
    end
end

local function settlePending(now, nextBall, reason)
    if not pending then
        return true
    end

    local isClashMode = (reason == "clash" or reason == "panic" or reason == "autospam")
    if pending.ball == nextBall then
        local fromAttr = nextBall and nextBall:GetAttribute("from")
        local fromClone = type(fromAttr) == "string" and fromAttr:sub(1, 15) == "ENCRYPTED CLONE"
        local fastBounce = isClashMode and (now <= kissBypassUntil or (fromClone and ST.cloneOwner == lp.Name))
        -- Wait for sig-retarget (which clears pending at 0ms on deflect); never double-tap an in-flight parry
        local minGap = fastBounce and 0.025
            or (
                (isClashMode or ST.training) and math.max(0.05, latency * 1.2 + 0.02)
                or C.shield
            )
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
            ost.kissRearmUntil = nil
        end
    end
    pending = nil
    return true
end

local function tryPress(now, b, r, h, reason, d0, st, interval, ttr)
    if not C.enabled or singularityActive(now) then
        return false
    end
    -- DribbleActive normally marks the bounce/bait phase, except when our own Dribble ball is
    -- already closing back into us for its second parry. Pressing the outbound bait whiffs or
    -- wastes our own dribble bounce.
    local bSt = b and bstate[b]
    local ownDribbleReturn = b ~= nil
        and bSt ~= nil
        and bSt.dribbleMine == true
        and bSt.dribbleReturnReady == true
        and not bSt.dribbleReturnDone
        and b:GetAttribute("DribbleActive") == true
        and (bSt.approachV or -math.huge) > C.minClosing * 0.35
        and not (bSt.dribbleOwnUntil and now <= bSt.dribbleOwnUntil)
    if
        b
        and not ownDribbleReturn
        and (
            b:GetAttribute("DribbleActive") == true
            or now <= dribbleState.ownUntil
            or (bSt and bSt.dribbleOwnUntil and now <= bSt.dribbleOwnUntil)
        )
    then
        if reason ~= "manual" and reason ~= "autospam" and now - dribbleState.holdLogAt > 0.25 then
            dribbleState.holdLogAt = now
            L(string.format("DRIBBLE hold press[%s] d=%.0f own=%.2f", reason, d0 or 0, dribbleState.ownUntil - now))
        end
        return false
    end

    if bSt and bSt.skipUntil and now <= bSt.skipUntil and reason ~= "manual" and reason ~= "autospam" then
        return false
    end

    local isFastReason = (reason == "clash" or reason == "panic")
    local isSpamReason = (reason == "manual" or reason == "autospam")
    local spamSec = (reason == "autospam" and interval) and math.max(0.018, interval)
        or math.max(0.08, (C.spamIntervalMs or 120) / 1000)
    local isCloseClash = isFastReason and (((d0 or 999) <= 16) or now <= clashState.activeUntil)
    if
        (reason == "Predictive" or reason == "Reactive")
        and st
        and (C.minReactionMs or 0) > 0
        and now - (st.tgtSince or now) < C.minReactionMs / 1000
    then
        return false
    end

    -- Manual spam (holding X): user explicitly overrides auto cooldowns/settlePending for max CPS clashes
    if reason == "manual" then
        if pressing or (now - pressAt < spamSec) then
            return false
        end
        pending = nil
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

    -- The hotbar Block gradient is the server's own cooldown state: a rejected press locks
    -- the slot for ~1.3s, and pressing again during that window can only extend the lock.
    -- Clash/panic used to bypass this guard, which killed rapid rallies (Encrypted Clone).
    -- Exception: right after a confirmed point-blank deflect the gradient has not repainted
    -- yet, so honor the server success we just received for one immediate re-tap.
    local trainPendingCleared = pending ~= nil
        and (now - pending.t) >= 0.25
        and (pending.minD or 99) <= ((pending.range or C.parryDistance) + C.contactMargin + 4)
    local trainSubRttBypass = ST.training
        and not (now <= lockUntil)
        and b ~= nil
        and b:GetAttribute("from") ~= lp.Name
        and b.AssemblyLinearVelocity.Magnitude >= 220
        and pending ~= nil
        and pending.ball == b
        and (now - pending.t) >= math.max(0.12, latency * 0.95)
        and b:GetAttribute("target") == lp.Name
        and (ttr or 99) <= (latency + (trainPendingCleared and 0.12 or 0.05))
    local kissBypass = (isFastReason and (now <= kissBypassUntil or ownDribbleReturn)) or trainSubRttBypass
    local slotReady, slotKnown = parrySlotReady()
    if C.cooldownGuard and reason ~= "autospam" and slotKnown and not slotReady and not kissBypass then
        ST.blocked = (ST.blocked or 0) + 1
        bump(reason, "blocked")
        if now - lastRejectCountAt >= 0.2 then
            lastRejectCountAt = now
            ST.rejected = (ST.rejected or 0) + 1
            bump(reason, "rejected")
        end
        return false
    end
    if slotKnown and slotReady and lockUntil > 0 and now > lockUntil then
        -- UI proves the server slot is ready again; never let a stale local lock block it.
        lockUntil = 0
    end

    local closeIv = kissBypass and math.clamp(interval or 0.03, 0.02, 0.06)
        or (isCloseClash and math.clamp(interval or 0.08, 0.04, 0.12) or nil)
    local minTap = kissBypass and 0.02
        or (isSpamReason and spamSec)
        or (closeIv or 0.08)
    -- Whenever the UI tells us the slot is genuinely ready, trust it over our own estimate:
    -- server-parried ghosts clear the slot instantly, and our estimate must not delay the next tap.
    local isCloseSpam = (reason == "autospam") and ((d0 or 999) <= 14)
    local trustSlot = slotKnown and slotReady
    local localBlocked = (now <= lockUntil)
        or (not trustSlot and not isCloseClash and (now <= readyAt or now <= nextPressAt))
    if isCloseClash and not trustSlot then
        localBlocked = (now <= readyAt) or (now <= nextPressAt)
    end
    if kissBypass or isCloseSpam then
        localBlocked = false
    end
    local ballSpeed = b and b.AssemblyLinearVelocity.Magnitude or 0
    local urgentPass = ballSpeed >= 200 and ttr ~= nil and ttr <= (latency + frameState.pad + 0.04)
    local canPreempt = (isFastReason or urgentPass) and (now - pressAt >= 0.014)
    if (pressing and not canPreempt) or localBlocked or (now - pressAt < minTap) then
        if localBlocked and now - lastRejectCountAt >= 0.2 then
            lastRejectCountAt = now
            ST.rejected = (ST.rejected or 0) + 1
            bump(reason, "rejected")
        end
        return false
    end
    if not isCloseSpam and not settlePending(now, b, reason) then
        return false
    end
    local fastCd = closeIv or 0.12
    local fastHold = urgentPass or (ST.training and ballSpeed >= 180)
    if not press(isFastReason or isSpamReason or urgentPass, fastHold) then
        return false
    end
    earlyMissBall = nil
    pressAt = now
    local trainBaseCd = ST.training and math.min(C.shield, 0.18) or C.shield
    readyAt = now + (isFastReason and fastCd or (isSpamReason and spamSec or trainBaseCd))
    local cd = isFastReason and fastCd
        or (isSpamReason and spamSec or math.max(0.12, trainBaseCd, ST.training and trainBaseCd or (interval or (C.cooldownMs / 1000))))
    if isFastReason and not kissBypass and (d0 or 999) > 12 then
        cd = cd * (1 + math.random() * 0.10)
    elseif not isFastReason and not isSpamReason and C.cooldownJitterPct > 0 then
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
    ST.press = ST.press + 1
    bump(reason, "press")
    if b and r and h then
        local strict = (reason == "Predictive" or reason == "Reactive")
        local life = math.clamp(d0 / math.max(40, b.AssemblyLinearVelocity.Magnitude) + 0.30, 0.45, 1.5)
        if not strict then
            life = math.max(life, 0.60)
        end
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
            strict = strict,
            life = life,
            ttr = ttr,
            v0 = b.AssemblyLinearVelocity.Magnitude,
        }
        if st then
            st.handled = true
            st.handledAt = now
            st.handledD = d0
            st.receded = false
            st.away = false
            st.kissRearmUntil = nil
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

-- A handled ball only becomes pressable again once it demonstrably starts a new pass:
-- either it retargeted away and is now closing back in on us, or (clone/enemy bounce where
-- the target attribute never leaves us) it receded and turned around again.
local function tryRearmOnReturn(b, st, now, approachV)
    if not st or not st.away or not st.handled then
        return
    end
    -- A fresh press is still inside the server parry window; never discard its pending here.
    if pending and pending.ball == b and (now - pending.t) < 0.5 then
        return
    end
    if approachV > C.minClosing * 0.35 and (now - (st.awayAt or 0)) >= 0.012 then
        st.away = false
        st.handled = false
        st.kissRearmUntil = nil
        st.receded = false
        pending = nil
        readyAt = now
        nextPressAt = now
        lockUntil = 0
        lastDeflectAt = now
    end
end

-- Finds nearby non-player character models (Encrypted Clone / decoy rigs) around a position.
local function scanNearbyBodies(center, myChar, maxDist)
    local bestD, bestPos = math.huge, nil
    local function check(m)
        if not m or m == myChar or not m:IsA("Model") then
            return
        end
        if Players:GetPlayerFromCharacter(m) then
            return
        end
        local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChild("Head")
        if not root or not root:IsA("BasePart") then
            return
        end
        local p = root.Position
        local d = (p - center).Magnitude
        if d <= maxDist and d < bestD then
            bestD, bestPos = d, p
        end
    end
    local function scan(container, depth)
        if not container or depth < 0 then
            return
        end
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("Model") then
                check(c)
            elseif c:IsA("Folder") and depth > 0 then
                scan(c, depth - 1)
            end
        end
    end
    local alive = workspace:FindFirstChild("Alive")
    if alive then
        scan(alive, 0)
    end
    scan(workspace, 1)
    return bestD, bestPos
end

local lastAbilityAt = 0

local hookedBalls = {}
-- Pure DribbleActive edge transition for the ball scan (covered by tests/bladeball-parry.ps1).
-- Returns "start" | "endMine" | "endPass" | "endAway" when the attribute edge fires.
local function dribbleTransition(st, now, dribbleOn, isTgt)
    if dribbleOn == (st.dribbleActive == true) then
        return nil
    end
    if dribbleOn then
        st.dribbleActive = true
        st.dribbleMine = isTgt
        st.dribbleAt = now
        st.dribbleReturnDone = false
        st.dribbleReturnReady = false
        st.dribbleReceded = false
        st.dribbleStartD = nil
        st.dribbleMaxD = nil
        st.kissRearmUntil = nil
        -- The previous shot may still be marked handled; our own Dribble return is a new pass.
        st.handled = false
        st.receded = false
        return "start"
    end
    st.dribbleActive = false
    st.dribbleEndAt = now
    st.dir = nil
    st.dirSince = now
    st.prevInst = nil
    st.accel = 0
    st.kissRearmUntil = nil
    local ev
    if st.dribbleMine then
        -- Server reports DribbleActive=nil a tick before our own final shot retargets.
        st.dribbleOwnUntil = isTgt and math.max(now + 0.20, st.dribbleOwnUntil or 0) or nil
        if not isTgt then
            st.away = true
            st.awayAt = now
        end
        ev = "endMine"
    elseif isTgt then
        st.tgtSince = now
        st.wasTgt = true
        st.receded = false
        st.away = false
        st.freshUntil = now + 0.24
        st.dribblePassUntil = now + 0.60
        ev = "endPass"
    else
        st.away = true
        st.awayAt = now
        ev = "endAway"
    end
    st.dribbleMine = false
    return ev
end

-- Own Dribble return: the ball must first be thrown out and only then close back in.
function ST.ownDribbleReturnReady(st, d, alongOut, approachV, minClosing)
    if not (st.dribbleActive and st.dribbleMine) or st.dribbleReturnDone then
        return false
    end
    local maxD = st.dribbleMaxD
    if maxD == nil or d > maxD then
        maxD = d
        st.dribbleMaxD = maxD
    end
    if not st.dribbleReceded then
        if st.dribbleStartD == nil then
            st.dribbleStartD = d
        elseif
            maxD >= st.dribbleStartD + 4
            or (alongOut > math.max(8, minClosing * 0.5) and d >= maxD - 0.5 and d > 3)
        then
            st.dribbleReceded = true
        end
    end
    if st.dribbleReceded and d <= maxD - 1.5 and approachV > minClosing * 0.35 then
        st.dribbleReturnReady = true
    end
    return st.dribbleReturnReady == true and approachV > minClosing * 0.35
end

local function hookBallTarget(b)
    if hookedBalls[b] or not b:IsA("BasePart") then
        return
    end
    hookedBalls[b] = true
    local function handleBallSignal(fromSignal)
        if not C.enabled or not b.Parent or b:GetAttribute("realBall") ~= true then
            return
        end
        local r, h, balls, training = root()
        if not r or b.Parent ~= balls then
            return
        end
        local now = os.clock()
        local isTgt = b:GetAttribute("target") == lp.Name
        local fromAttr = b:GetAttribute("from")
        local fromMe = fromAttr == lp.Name
        local fromClone = type(fromAttr) == "string" and fromAttr:sub(1, 15) == "ENCRYPTED CLONE"
        local cloneReturn = fromClone and ST.cloneOwner == lp.Name
        if training and fromMe then
            return
        end
        if fromSignal and not (cloneReturn or isTgt) then
            return
        end
        local st = stateOf(b, now)
        if b:GetAttribute("DribbleActive") == true then
            if not isTgt then
                st.wasTgt = false
                st.dribbleOwnUntil = nil
                if not st.away then
                    st.away = true
                    st.awayAt = now
                end
                return
            end
            -- Target flipped to us mid-bounce: let the scan treat it as the final pass once
            -- the flag clears instead of mistaking it for our own Dribble bounce.
            if not st.dribbleMine then
                return
            end
            -- Our own Dribble bounce: never treat the self-target as an incoming pass.
            st.dribbleMine = true
            st.wasTgt = false
            st.dribbleOwnUntil = nil
            if not st.away then
                st.away = true
                st.awayAt = now
            end
            return
        end
        if st.dribbleOwnUntil and isTgt and now <= st.dribbleOwnUntil then
            st.wasTgt = false
            return
        end
        if st.kissRearmUntil and not st.handled and now > st.kissRearmUntil then
            st.handled = true
            st.handledAt = now
            st.kissRearmUntil = nil
        end
        if not isTgt and not cloneReturn then
            if st.wasTgt then
                clashState.flips = (now - clashState.flipAt <= 0.65) and (clashState.flips + 1) or 1
                clashState.flipAt = now
                if clashState.flips >= 2 then
                    clashState.activeUntil = math.max(clashState.activeUntil, now + 0.65)
                end
            end
            st.wasTgt = false
            st.dribbleOwnUntil = nil
            if not st.away then
                st.away = true
                st.awayAt = now
            end
            return
        end
        -- Ball just targeted us (or bounced off our Encrypted Clone back to us)!
        st.wasTgt = true
        st.tgtSince = now
        st.dribbleOwnUntil = nil
        if st.dribbleEndAt and now - st.dribbleEndAt <= 0.6 then
            st.dribblePassUntil = now + 0.6
        end
        -- A target change to us (or Encrypted Clone deflect back to owner) is always a fresh pass.
        local freshPass = false
        if cloneReturn and pending and pending.ball == b and now - pending.t >= 0.02 then
            pending = nil
        end
        if not (pending and pending.ball == b) then
            if st.handled then
                st.handled = false
                st.receded = false
                st.away = false
            end
            st.kissRearmUntil = nil
            freshPass = true
            st.freshUntil = now + 0.16
        end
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
        local v = ballVel(b)
        local stalled = updateStall(st, pos, now, v.Magnitude)
        if stalled or (v.Magnitude < 5 and d > 6) then
            return
        end
        local relV3 = v - myVel
        local vec3 = pos - me
        local approachV = vec3.Magnitude > 0.5 and -(vec3.Unit):Dot(relV3) or 0
        tryRearmOnReturn(b, st, now, approachV)
        local extraLat = math.max(0, latency - baseLat)
        local panicRange = range + C.contactMargin + extraLat * math.min(math.max(0, approachV), 320)
        -- Point-blank kiss clash / clone pass: the replicated velocity can still point away
        -- (the ball just launched off our own parry or the clone) when the server already
        -- handed the ball to us. Press immediately instead of waiting for approachV > 0.
        local cloneD, clonePos = scanNearbyBodies(me, lp.Character, 20)
        local nearClone = clonePos ~= nil and cloneD <= 14 and (pos - clonePos).Magnitude <= 18
        local freshClose = freshPass and (nearClone or cloneReturn or d <= range + C.contactMargin + 4)
        local immediate = false
        if freshClose and not st.handled and not (pending and pending.ball == b) then
            if tryPress(now, b, r, h, "clash", d, st, 0.018, 0) then
                ST.clash = ST.clash + 1
                immediate = true
            end
        end
        if immediate then
            return
        end
        if
            not st.handled
            and (approachV > 0 or (d <= range * 0.95 and approachV > -C.minClosing * 0.5) or freshClose)
            and d <= panicRange
        then
            if tryPress(now, b, r, h, "panic", d, st, 0.018, 0) then
                ST.panic = ST.panic + 1
            end
        elseif not st.handled and C.clashSpam and d <= (C.clashDist + extraLat * 100) then
            local tc = math.huge
            if approachV > C.minClosing then
                tc = ballContactTime(pos, v, me, myVel, range + ballRad) or ((d - range) / approachV)
            end
            if
                (approachV > C.minClosing and tc <= 0.09 + extraLat)
                or (d <= range + C.contactMargin and approachV > -C.minClosing * 0.5)
                or freshClose
            then
                if tryPress(now, b, r, h, "clash", d, st, 0.018, tc) then
                    ST.clash = ST.clash + 1
                end
            end
        elseif
            not st.handled
            and isTgt
            and not fromMe
            and not singularityActive(now)
            and approachV > C.minClosing
            and (approachV >= 140 or (training and d <= range + 16))
            and (training or (approachV >= 160 and (C.minReactionMs or 0) <= 0 and (C.skipChance or 0) <= 0))
        then
            local tSig = ballContactTime(pos, v, me, myVel, range + ballRad) or ((d - range) / approachV)
            local _, hiEff = computeTimingWindow(approachV, false, 0, training)
            if tSig >= 0 and tSig <= hiEff and d <= pressCap(approachV, true, hiEff) then
                tryPress(now, b, r, h, "Predictive", d, st, C.cooldownMs / 1000, tSig)
            end
        end
    end
    local conn = b:GetAttributeChangedSignal("target"):Connect(function()
        handleBallSignal(false)
    end)
    local connFrom = b:GetAttributeChangedSignal("from"):Connect(function()
        handleBallSignal(true)
    end)
    track(conn)
    track(connFrom)
    b.AncestryChanged:Connect(function(_, parent)
        if not parent then
            hookedBalls[b] = nil
            pcall(function()
                conn:Disconnect()
            end)
            pcall(function()
                connFrom:Disconnect()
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

-- Encrypted Clone notifications: alert when a player equips it or anyone (self, other
-- players, bots/clones) activates a clone, then report whether auto-parry responded
-- while that clone was alive.
local cloneWatch = {
    clones = {},
    playerEquip = {},
    enemyEquip = {},
    seeded = false,
    clonesSeeded = false,
    lastEquipScan = -math.huge,
}

local function statsSnapshot()
    return {
        deflect = ST.deflect,
        press = ST.press,
        whiff = ST.whiff,
        death = ST.death,
    }
end

local function cloneOwnerLabel(owner)
    if owner == lp.Name then
        return "You", true, "self"
    end
    local plr = type(owner) == "string" and owner ~= "" and Players:FindFirstChild(owner) or nil
    if plr then
        return "Player " .. plr.Name, false, "player"
    end
    if type(owner) == "string" and owner ~= "" then
        if owner:match("^BOT") then
            return "Enemy BOT", false, "enemy"
        end
        return "Enemy " .. owner, false, "enemy"
    end
    return "Someone", false, "enemy"
end

local function cloneParryStatus(info)
    if not C.enabled then
        return "warning", "Auto-parry OFF"
    end
    local def = ST.deflect - info.stats.deflect
    local press = ST.press - info.stats.press
    local whiff = ST.whiff - info.stats.whiff
    local death = ST.death - info.stats.death
    if def > 0 and whiff == 0 and death == 0 then
        return "success", string.format("Auto-parry worked: %d deflect, 0 whiff", def)
    elseif def > 0 or whiff > 0 or death > 0 then
        return "warning", string.format("Auto-parry: %d deflect, %d whiff, %d death", def, whiff, death)
    elseif press > 0 then
        return "warning", string.format("Auto-parry: %d press, 0 deflect", press)
    end
    return "info", "Auto-parry ready (no rally during clone)"
end

local function activateClone(model, now)
    local owner = model:GetAttribute("EncryptedCloneOwner")
    local who, mine, kind = cloneOwnerLabel(owner)
    local info = {
        model = model,
        owner = owner,
        who = who,
        mine = mine,
        kind = kind,
        startedAt = now,
        stats = statsSnapshot(),
    }
    cloneWatch.clones[model] = info
    ST.cloneActive = true
    ST.cloneOwner = owner
    local state = C.enabled and ("auto-parry ON (" .. tostring(C.pressMode) .. ")") or "auto-parry OFF"
    L(string.format("CLONE start owner=%s kind=%s mine=%s", tostring(owner), kind, tostring(mine)))
    notify(
        kind == "self" and "info" or "warning",
        "Encrypted Clone",
        who .. " activated Encrypted Clone - " .. state,
        3.5
    )
end

local function endClone(model, info, now)
    cloneWatch.clones[model] = nil
    local kind, statusText = cloneParryStatus(info)
    local def = ST.deflect - info.stats.deflect
    local press = ST.press - info.stats.press
    local whiff = ST.whiff - info.stats.whiff
    local death = ST.death - info.stats.death
    L(
        string.format(
            "CLONE end owner=%s kind=%s dur=%.1fs def=%d press=%d whiff=%d death=%d -> %s",
            tostring(info.owner),
            info.kind,
            math.max(0, now - info.startedAt),
            def,
            press,
            whiff,
            death,
            statusText
        )
    )
    notify(kind, "Encrypted Clone ended", info.who .. " - " .. statusText, 4.5)
    local activeOwner = nil
    for _, c in pairs(cloneWatch.clones) do
        if c.mine then
            activeOwner = c.owner
            break
        end
        activeOwner = activeOwner or c.owner
    end
    ST.cloneActive = activeOwner ~= nil
    ST.cloneOwner = activeOwner
end

local function scanClones(now)
    local alive = workspace:FindFirstChild("Alive")
    local present = {}
    local first = not cloneWatch.clonesSeeded
    if alive then
        for _, m in ipairs(alive:GetChildren()) do
            if m:GetAttribute("IsEncryptedClone") == true then
                present[m] = true
                local info = cloneWatch.clones[m]
                if not info then
                    if first then
                        local owner = m:GetAttribute("EncryptedCloneOwner")
                        local who, mine, kind = cloneOwnerLabel(owner)
                        cloneWatch.clones[m] = {
                            model = m,
                            owner = owner,
                            who = who,
                            mine = mine,
                            kind = kind,
                            startedAt = now,
                            stats = statsSnapshot(),
                        }
                        ST.cloneActive = true
                        ST.cloneOwner = owner
                    else
                        activateClone(m, now)
                    end
                elseif info.owner == nil then
                    local owner = m:GetAttribute("EncryptedCloneOwner")
                    if type(owner) == "string" and owner ~= "" then
                        local who, mine, kind = cloneOwnerLabel(owner)
                        info.owner, info.who, info.mine, info.kind = owner, who, mine, kind
                    end
                end
            end
        end
    end
    cloneWatch.clonesSeeded = true
    for m, info in pairs(cloneWatch.clones) do
        if not present[m] then
            endClone(m, info, now)
        end
    end
end

local function scanCloneEquip(now)
    if now - cloneWatch.lastEquipScan < 0.25 then
        return
    end
    cloneWatch.lastEquipScan = now
    local first = not cloneWatch.seeded
    for _, plr in ipairs(Players:GetPlayers()) do
        local ab = plr:GetAttribute("CurrentlyEquippedAbility")
        ab = type(ab) == "string" and ab or ""
        local prev = cloneWatch.playerEquip[plr]
        cloneWatch.playerEquip[plr] = ab
        if not first and (ab == "Encrypted Clone" or ab == "Singularity") and prev ~= ab then
            local mine = plr == lp
            L(
                string.format(
                    "%s equip player=%s mine=%s",
                    ab == "Singularity" and "SINGULARITY" or "CLONE",
                    plr.Name,
                    tostring(mine)
                )
            )
            notify(
                mine and "info" or "warning",
                ab,
                (mine and "You" or ("Player " .. plr.Name)) .. " equipped " .. ab,
                3.0
            )
        end
    end
    for plr in pairs(cloneWatch.playerEquip) do
        if not plr.Parent then
            cloneWatch.playerEquip[plr] = nil
        end
    end
    local alive = workspace:FindFirstChild("Alive")
    if alive then
        local seen = {}
        for _, m in ipairs(alive:GetChildren()) do
            if m:IsA("Model") and m ~= lp.Character and m:GetAttribute("IsEncryptedClone") ~= true then
                local ab = m:GetAttribute("EquippedAbility")
                ab = type(ab) == "string" and ab or ""
                local prev = cloneWatch.enemyEquip[m]
                cloneWatch.enemyEquip[m] = ab
                seen[m] = true
                if not first and (ab == "Encrypted Clone" or ab == "Singularity") and prev ~= ab then
                    local who = m.Name:match("^BOT") and "BOT" or m.Name
                    L(string.format("%s equip enemy=%s", ab == "Singularity" and "SINGULARITY" or "CLONE", m.Name))
                    notify("warning", ab, "Enemy " .. who .. " equipped " .. ab, 3.0)
                end
            end
        end
        for m in pairs(cloneWatch.enemyEquip) do
            if not seen[m] then
                cloneWatch.enemyEquip[m] = nil
            end
        end
    end
    cloneWatch.seeded = true
end

local singularityWatch = {
    active = {},
    seeded = false,
    lastScan = -math.huge,
}

local function singularitySignal(m)
    return m:FindFirstChild("SingularityCape", true) ~= nil
        or m:FindFirstChild("SingularityHumanoidRootPart", true) ~= nil
        or m:GetAttribute("IS_EVENT_SINGULARITY") == true
        or m:GetAttribute("SingularityInOrbit") == true
end

local function scanSingularity(now)
    if now - singularityWatch.lastScan < 0.1 then
        return
    end
    singularityWatch.lastScan = now
    local first = not singularityWatch.seeded
    local closest = {}
    for _, folderName in ipairs({ "Balls", "TrainingBalls" }) do
        local balls = workspace:FindFirstChild(folderName)
        if balls then
            for _, b in ipairs(balls:GetChildren()) do
                if b:IsA("BasePart") and b:GetAttribute("realBall") == true then
                    local owner = b:GetAttribute("ClosestSingularity")
                    if type(owner) == "string" and owner ~= "" then
                        closest[owner] = true
                    end
                end
            end
        end
    end
    local present = {}
    local function check(m)
        if not m or not m:IsA("Model") or present[m] then
            return
        end
        if not (singularitySignal(m) or closest[m.Name]) then
            return
        end
        present[m] = true
        if singularityWatch.active[m] then
            return
        end
        local who, mine, kind = cloneOwnerLabel(m.Name)
        singularityWatch.active[m] = { model = m, who = who, mine = mine, kind = kind, startedAt = now }
        if first then
            return
        end
        L(string.format("SINGULARITY start who=%s kind=%s mine=%s", m.Name, kind, tostring(mine)))
        notify(mine and "info" or "warning", "Singularity", who .. " activated Singularity", 3.0)
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        check(plr.Character)
    end
    local alive = workspace:FindFirstChild("Alive")
    if alive then
        for _, m in ipairs(alive:GetChildren()) do
            check(m)
        end
    end
    for m, info in pairs(singularityWatch.active) do
        if not present[m] or not m.Parent then
            singularityWatch.active[m] = nil
            if not first then
                local dur = now - info.startedAt
                L(string.format("SINGULARITY end who=%s dur=%.1fs", info.who, dur))
                notify(
                    info.mine and "info" or "warning",
                    "Singularity ended",
                    string.format("%s - %.1fs", info.who, dur),
                    3.0
                )
            end
        end
    end
    singularityWatch.seeded = true
end

G.BBAP_CONN = RunService.RenderStepped:Connect(function(dt)
    local now = os.clock()
    updateFramePad(dt, now)
    dribbleState.tick(now)
    if now - lastPing > 0.15 then
        lastPing = now
        refreshPing()
    end
    if pressing and now - pressAt > 0.5 then
        releaseBlockKey()
        pressing = false
    end
    scanCloneEquip(now)
    scanClones(now)
    scanSingularity(now)

    local r, h, balls, training = root()
    if not r then
        dribbleState.cancel("no character")
    end
    if ST.training ~= training then
        ST.training = training
        pending = nil
        lockUntil, readyAt, nextPressAt, lastDeflectAt = 0, 0, 0, 0
        kissProximityUntil, kissBypassUntil = 0, 0
        lastTgtBall = nil
        clashState.flipAt, clashState.flips, clashState.activeUntil = 0, 0, 0
        dribbleState.cancel("training switch")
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
        nudgeTuneHi(0.025)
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
    local kissBall, kissSt, kissD = nil, nil, math.huge
    local kissMacroActive = false
    local spamBall, spamSt, spamD = nil, nil, math.huge
    local panicBall, panicSt, panicD = nil, nil, math.huge
    local abilityBall, abilityD = nil, math.huge
    local followBall, followD = nil, math.huge
    local cloneRushWanted = false
    local enemyNear, enemyNearPos = math.huge, nil
    local equippedNow = equippedAbility() or ""
    local cloneNearD, cloneNearPos = math.huge, nil

    if balls and r then
        local me = r.Position
        local aliveFolder = workspace:FindFirstChild("Alive")
        if aliveFolder then
            for _, other in ipairs(aliveFolder:GetChildren()) do
                if other ~= lp.Character and other:GetAttribute("IsEncryptedClone") ~= true then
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
        -- Scan for clones when we own one or an enemy is close enough to hide one beside us.
        if equippedNow == "Encrypted Clone" or enemyNear <= 16 or ST.cloneActive then
            cloneNearD, cloneNearPos = scanNearbyBodies(me, lp.Character, 20)
        end
        if enemyNear <= math.max(14, C.clashEnemyDist) or cloneNearD <= 14 then
            kissProximityUntil = now + 0.28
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
                local v = ballVel(b)
                local tgtName = b:GetAttribute("target")
                local isTgt = tgtName == lp.Name
                local st = stateOf(b, now)
                local fromAttr = b:GetAttribute("from")
                local fromMe = fromAttr == lp.Name
                local fromClone = type(fromAttr) == "string" and fromAttr:sub(1, 15) == "ENCRYPTED CLONE"
                local cloneReturn = fromClone and ST.cloneOwner == lp.Name
                local dribbleOn = b:GetAttribute("DribbleActive") == true
                local dribbleEv = dribbleTransition(st, now, dribbleOn, isTgt)
                if dribbleEv == "start" then
                    ST.dribble = ST.dribble + 1
                    if st.dribbleMine then
                        dribbleState.pendingUntil = 0
                        dribbleState.confirmed = false
                        dribbleState.ownUntil = now + 0.15
                    end
                    recentDeflects[b] = nil
                    if pending and pending.ball == b then
                        pending = nil
                    end
                    L(
                        string.format(
                            "DRIBBLE start tgt=%s from=%s mine=%s",
                            tostring(tgtName),
                            tostring(b:GetAttribute("from")),
                            tostring(isTgt)
                        )
                    )
                elseif dribbleEv then
                    hist[b] = nil
                    recentDeflects[b] = nil
                    if dribbleEv == "endMine" then
                        dribbleState.pendingUntil = 0
                        dribbleState.confirmed = false
                        if isTgt then
                            dribbleState.ownUntil = math.max(dribbleState.ownUntil, now + 0.20)
                        end
                        L(string.format("DRIBBLE end mine tgt=%s", tostring(tgtName)))
                    elseif dribbleEv == "endPass" then
                        if not (pending and pending.ball == b) then
                            st.handled = false
                        end
                        L("DRIBBLE end -> fresh pass")
                    else
                        L(string.format("DRIBBLE end -> target=%s", tostring(tgtName)))
                    end
                end
                local tgtDribbler = false
                if tgtName ~= lp.Name and type(tgtName) == "string" and tgtName ~= "" then
                    local tp = Players:FindFirstChild(tgtName)
                    if tp then
                        tgtDribbler = tp:GetAttribute("CurrentlyEquippedAbility") == "Dribble"
                    else
                        local tm = aliveFolder and aliveFolder:FindFirstChild(tgtName)
                        tgtDribbler = tm ~= nil and tm:GetAttribute("EquippedAbility") == "Dribble"
                    end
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
                st.approachV = approachV
                local alongOut = vec3.Magnitude > 0.5 and vec3.Unit:Dot(relV) or 0

                -- Our own Dribble bounces back to us for a second parry while DribbleActive is
                -- still true; treat that closing return as a real pass, never the outbound bait.
                local ownDribbleReturn = dribbleOn
                    and ST.ownDribbleReturnReady(st, d, alongOut, approachV, C.minClosing)
                    and not (st.dribbleOwnUntil and now <= st.dribbleOwnUntil)
                if
                    not ownDribbleReturn
                    and (
                        dribbleOn
                        or now <= dribbleState.ownUntil
                        or (st.dribbleOwnUntil and isTgt and now <= st.dribbleOwnUntil)
                    )
                then
                    isTgt = false
                end

                if isTgt then
                    lastTgtBall = b
                    if not st.wasTgt then
                        st.wasTgt = true
                        st.tgtSince = now
                        hist[b] = nil
                        st.dir = nil
                        st.dirSince = now
                    end
                    if not st.handled then
                        st.away = false
                    end
                else
                    st.wasTgt = false
                    if not st.away then
                        st.away = true
                        st.awayAt = now
                    end
                end

                if isTgt then
                    tryRearmOnReturn(b, st, now, approachV)
                end

                -- The post-deflect kiss re-press is only valid for one short window; if nothing
                -- pressed (slot busy / ball gone), relock the ball so it cannot be whiffed later.
                if st.kissRearmUntil and not st.handled and now > st.kissRearmUntil then
                    st.handled = true
                    st.handledAt = now
                    st.kissRearmUntil = nil
                end

                if st.handled and st.handledD and d > st.handledD + C.rearmDist then
                    st.handled = false
                    st.kissRearmUntil = nil
                    st.receded = false
                    st.away = false
                end

                -- Do NOT clear `handled` just because time passed: after a parry the replicated
                -- ball can linger near us for a while while the server ball is already with the
                -- enemy/clone. Pressing that ghost is a server whiff (1.3s Block lock). Rearm
                -- happens on a real target flip back to us or on bounce rearm below.
                -- Point-blank bounce rearm: after a deflect the ball moves away from us, then the
                -- clone/enemy sends it straight back. Once it is closing again, treat it as a new pass
                -- even if the target attribute never left us.
                if
                    st.handled
                    and isTgt
                    and st.handledAt
                    and not (pending and pending.ball == b and now - pending.t < 0.5)
                then
                    local vOut = v - myVel
                    local alongOut = vec3.Magnitude > 0.5 and vec3.Unit:Dot(vOut) or 0
                    if alongOut > math.max(8, C.minClosing * 0.5) then
                        st.receded = true
                    elseif st.receded and approachV > C.minClosing * 0.35 and now - st.handledAt >= 0.01 then
                        st.receded = false
                        st.handled = false
                        st.kissRearmUntil = nil
                        pending = nil
                        readyAt = now
                        nextPressAt = now
                        lockUntil = 0
                        lastDeflectAt = now
                    end
                end
                -- Point-blank return while still marked handled: after a deflect the replicated
                -- ghost lingers nearby for ~RTT. Once enough time has passed and a ball is genuinely
                -- closing back into contact range, treat it as a fresh pass even if the target
                -- attribute never flipped back to us (slow return / own-clone bounce).
                if
                    st.handled
                    and st.handledAt
                    and isTgt
                    and not fromMe
                    -- Replicated post-deflect ghost lingers ~RTT + interpolation (~0.14-0.17s);
                    -- never mistake it for the real return (a ghost press is a server whiff + 1.3s lock).
                    and now - st.handledAt >= (training and 0.12 or 0.24)
                    and d <= (training and math.max(range + C.contactMargin + 8, approachV * (latency + 0.08)) or (range + C.contactMargin))
                    and v.Magnitude >= 10
                    and approachV > math.max(6, C.minClosing * 0.35)
                    and not (pending and pending.ball == b)
                then
                    L(
                        string.format(
                            "REARM close d=%.0f v=%.0f app=%.0f tgt=%s",
                            d,
                            v.Magnitude,
                            approachV,
                            tostring(isTgt)
                        )
                    )
                    st.handled = false
                    st.kissRearmUntil = nil
                    st.receded = false
                    st.away = false
                    readyAt = now
                    nextPressAt = now
                    lockUntil = 0
                    lastDeflectAt = now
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
                    st.kissRearmUntil = nil
                end
                -- Recovery after an early-miss whiff lock: the ball is still incoming and
                -- the server slot is ready again, so treat it as a fresh pass once.
                if
                    earlyMissBall == b
                    and isTgt
                    and not st.handled
                    and now > lockUntil
                    and d <= range + C.contactMargin + 8
                    and approachV > C.minClosing * 0.35
                then
                    earlyMissBall = nil
                    readyAt = now
                    nextPressAt = now
                end
                if earlyMissBall and (not isTgt or now > lockUntil + 2.5) then
                    earlyMissBall = nil
                end

                if d < 60 then
                    lastNear[#lastNear + 1] = { d, isTgt, v.Magnitude }
                end

                -- Frozen/Infinity/Time Hole stationary balls: remember velocity magnitude
                -- before the predictive branch overwrites `v` below.
                local stalled = updateStall(st, pos, now, v.Magnitude)
                local ballMoving = (not stalled) and (v.Magnitude >= 6 or d <= 3.5)
                straightFor(st, relV, now, isTgt and (now - st.tgtSince) <= 0.18)
                local extraLat = math.max(0, latency - baseLat)
                local clashDistEff = C.clashDist + extraLat * 100
                local fromOk = training and (not fromMe) or ((not fromMe) or approachV > 0 or d <= 14)
                local freshPassNow = st.freshUntil ~= nil and now <= st.freshUntil
                local freshOk = freshPassNow and isTgt
                local dribbleFast = isTgt and st.dribblePassUntil ~= nil and now <= st.dribblePassUntil
                if
                    isTgt
                    and not st.handled
                    and fromOk
                    and ballMoving
                    and d <= clashDistEff
                    and (approachV > C.minClosing * 0.35 or (d <= range + 5 and approachV > -C.minClosing * 0.5))
                then
                    if d < clashD then
                        clashBall, clashSt, clashD = b, st, d
                    end
                end

                -- Point-blank ("kiss") clash catch: face-to-face clashes and own Encrypted Clone
                -- returns can bounce inside parry range before the target attribute flips to us.
                local kissEnemyCap = math.min(12, math.max(8, C.clashEnemyDist))
                local kissBallCap = math.min(14, math.max(10, C.clashDist))
                local bToEnemy = enemyNearPos and (pos - enemyNearPos).Magnitude or math.huge
                local nearEnemyKiss = enemyNear <= kissEnemyCap and enemyNearPos ~= nil and bToEnemy <= kissBallCap + 4
                local nearCloneKiss = cloneNearD <= kissEnemyCap
                    and cloneNearPos ~= nil
                    and (pos - cloneNearPos).Magnitude <= kissBallCap + 4
                local freshClose = freshOk
                    and fromOk
                    and (nearCloneKiss or nearEnemyKiss or d <= range + C.contactMargin + 4 or equippedNow == "Encrypted Clone")
                    and d <= kissBallCap + 6
                -- Only catch a non-target ball when it is a genuine point-blank bounce off a
                -- parry we just confirmed (target attribute can lag a tick); a ball merely
                -- flying past us at close range while targeting someone else must not be parried.
                local justDeflected = recentDeflects[b] and (now - recentDeflects[b] <= 0.35)
                -- A Dribble owner's bounced ball must never count as a kiss/bounce return:
                -- it is a bait, and pressing it burns our parry right before the real shot.
                local kissContext = isTgt
                    or cloneReturn
                    or ((not training) and (st.kissRearmUntil ~= nil or justDeflected) and not tgtDribbler and not dribbleOn)
                local kissReach = (freshClose and (kissBallCap + 6) or kissBallCap)
                local kissClosing = approachV > -C.minClosing * 0.5 or d <= range + C.contactMargin or freshClose
                if
                    not st.handled
                    and fromOk
                    and ballMoving
                    and kissContext
                    and (v.Magnitude >= 5 or d <= 6)
                    and d <= kissReach
                    and kissClosing
                    and d < kissD
                then
                    kissBall, kissSt, kissD = b, st, d
                end
                if
                    not training
                    and C.clashSpam
                    and ballMoving
                    and not dribbleOn
                    and not tgtDribbler
                    and (v.Magnitude >= 5 or d <= 6)
                    and d <= math.min(14, C.clashDist)
                    and (isTgt or cloneReturn or (now <= kissBypassUntil and d <= 8))
                    and (d <= 8 or enemyNear <= math.max(14, C.clashEnemyDist) or cloneNearD <= 14)
                then
                    kissMacroActive = true
                end

                local panicRange = range + C.contactMargin + (latency + frameState.pad) * math.min(math.max(0, approachV), 340)
                if freshClose and d <= kissBallCap + 6 then
                    panicRange = math.max(panicRange, kissBallCap + 6)
                end
                if
                    isTgt
                    and (not training or not fromMe)
                    and not st.handled
                    and ballMoving
                    and (approachV > 0 or (d <= range * 0.85 and approachV > -C.minClosing * 0.5) or freshClose)
                    and d <= panicRange
                    and d < panicD
                then
                    panicBall, panicSt, panicD = b, st, d
                end

                local closeSpamCtx = (not dribbleOn and not tgtDribbler)
                    and (isTgt or cloneReturn or (now <= kissBypassUntil and d <= 8))
                    and (d <= math.min(14, C.clashDist))
                    and (d <= 8 or enemyNear <= math.max(14, C.clashEnemyDist) or cloneNearD <= 14)
                    and (now <= kissProximityUntil or now <= clashState.activeUntil)
                if
                    (isTgt or closeSpamCtx)
                    and (not st.handled or now <= clashState.activeUntil or enemyNear <= C.clashEnemyDist or closeSpamCtx)
                    and (not fromMe or now - lastDeflectAt >= 0.04 or closeSpamCtx)
                    and ballMoving
                    and (approachV > 0 or d <= range + C.contactMargin or closeSpamCtx)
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
                if
                    ballMoving
                    and not dribbleOn
                    and not tgtDribbler
                    and (v.Magnitude >= 5 or d <= 6)
                    and d <= 16
                    and (
                        isTgt
                        or cloneReturn
                        or (cloneNearD <= 6 and d <= 10 and now <= kissBypassUntil)
                    )
                then
                    cloneRushWanted = true
                end

                if d < scanDist and v.Magnitude > C.minClosing then
                    local closing, decreasing, net, curvature, pathSpeed = sample(b, d, now, pos)
                    local inst = approachV
                    local hitRadius = range + ballRad
                    local tContact = ballContactTime(pos, v, me, myVel, hitRadius)
                    local trajT = nil
                    if curvature and curvature > 1.03 and pathSpeed and pathSpeed > 20 then
                        trajT = trajectoryIntercept(b, now, me, range, myVel, ballRad)
                    end

                    local missD = math.huge
                    local relS = Vector3.new(pos.X - me.X, (pos.Y - me.Y) * BALL_Y_SCALE, pos.Z - me.Z)
                    local relVS = Vector3.new(
                        v.X - myVel.X,
                        (v.Y - myVel.Y) * BALL_Y_SCALE,
                        v.Z - myVel.Z
                    )
                    local spf = relVS.Magnitude
                    if spf > 5 then
                        local tca = math.max(0, -relS:Dot(relVS) / (spf * spf))
                        missD = (relS + relVS * tca).Magnitude
                    elseif relS.Magnitude <= hitRadius then
                        missD = relS.Magnitude
                    end

                    local missConf = math.clamp((hitRadius + C.contactMargin - missD) / (range * 0.5), 0, 1)
                    local willHit = missD <= hitRadius - 3.0

                    if (closing and closing > C.minClosing) or inst > C.minClosing then
                        nFast = nFast + 1
                        if isTgt then
                            nTgt = nTgt + 1
                        end

                        local estQuick = math.max(closing or 0, inst)
                        local tQuick = tContact or (estQuick > 1 and ((d - range) / estQuick) or math.huge)
                        local stableReq = training and 0
                            or (
                                (d <= range + C.contactMargin + 6 or tQuick <= 0.14) and 0
                                or math.min(C.targetStable, math.max(0, (tQuick - 0.14) * 0.35))
                            )
                        local stable = isTgt and (not training or not fromMe) and (dribbleFast or (now - st.tgtSince >= stableReq))
                        if stable then
                            if st.handled then
                                nBlocked = nBlocked + 1
                            elseif C.pressMode == "Reactive" then
                                local est0 = math.max(closing or 0, inst)
                                if inst > C.minClosing and (closing or 0) > C.minClosing and decreasing ~= false then
                                    local t0 = tContact or ((d - range) / est0)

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
                                -- In training or close range (d <= 28), never let stale pre-curve net/decreasing veto an actively closing ball.
                                if (training or d <= 28) and inst > C.minClosing then
                                    approaching = true
                                elseif net and inst < 80 then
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
                                    local curving = lateral > v.Magnitude * 0.30 or (curvature or 1) > 1.08
                                    if curving and inst >= (training and C.minClosing or math.max(C.minClosing, v.Magnitude * 0.35)) then
                                        est = math.max(est, v.Magnitude * (training and 0.80 or 0.72))
                                    end
                                    -- Track smoothed closing acceleration only across actively approaching frames
                                    if st.prevInst and st.prevInst > C.minClosing and inst > C.minClosing and st.prevInstT then
                                        local dtA = now - st.prevInstT
                                        if dtA >= 0.012 and dtA <= 0.15 then
                                            local rawA = math.clamp((inst - st.prevInst) / dtA, -150, 220)
                                            st.accel = (st.accel or 0) * 0.75 + rawA * 0.25
                                        end
                                    else
                                        st.accel = 0
                                    end
                                    st.prevInst = inst
                                    st.prevInstT = now

                                    if est > C.minClosing then
                                        local t = computeBallTime(
                                            math.max(0, d - range),
                                            est,
                                            v.Magnitude,
                                            tContact,
                                            trajT,
                                            st.accel or 0,
                                            now - st.tgtSince >= 0.06 and decreasing,
                                            curving,
                                            curvature
                                        )

                                        -- Universal ping + renderLag compensation (auto-resolves 15ms..500ms ping)
                                        local lo, hiEff = computeTimingWindow(est, curving, missConf, training)

                                        local straightFast = willHit
                                            and est > 240
                                            and v.Magnitude > 240
                                            and not curving
                                            and (not net or net > est * 0.45)

                                        local slowOk = est > 60 or d <= range + math.max(12, est * (latency + 0.14))
                                        if C.minReactionMs > 0 then
                                            local wait = (C.minReactionMs / 1000) - (now - st.tgtSince)
                                            if wait > 0 and wait <= (t - lo) then
                                                lo = math.max(lo, t + 0.001)
                                            end
                                        end

                                        local fastOk = (straightFast or (curving and est > 200) or dribbleFast)
                                            and (training or dribbleFast or (now - st.tgtSince) >= 0.12)
                                        local dCap = pressCap(est, fastOk, hiEff)
                                        if not blocked and slowOk and d <= dCap and t >= 0.0 then
                                            local take = false
                                            if t >= lo and t <= hiEff then
                                                take = true
                                            elseif
                                                t < lo
                                                and (
                                                    training
                                                    or straightFast
                                                    or curving
                                                    or dribbleFast
                                                    or d <= range + C.contactMargin + 8
                                                )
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

    tuneTiming(now, nLate, nFast, nTgt)

    if #lastNear > 0 then
        table.sort(lastNear, function(a, b)
            return a[1] < b[1]
        end)
        prevNear = table.clone(lastNear)
    end

    local fired = false
    if cand and not blocked then
        local t = candT
        if (C.jitter or 0) > 0 then
            t = t + (math.random() * 2 - 1) * C.jitter
        end
        local d0 = ballDist(cand.Position, r.Position)
        local inClashZone = d0 <= 18 or enemyNear <= C.clashEnemyDist
        local skip = not inClashZone and (C.skipChance or 0) > 0 and (math.random() < C.skipChance)
        if skip then
            candSt.skipUntil = now + 0.45
            L(string.format("WHIFF roll skip d=%.0f", d0))
        else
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
        local maxTc = 0.10 + math.max(0, latency - baseLat)
        local clashIv = (clashD <= 14 or enemyNear <= 12)
                and ST.closeClashInterval(clashD, enemyNear, clashBall.AssemblyLinearVelocity.Magnitude, 0.032)
            or 0.036
        if
            (closingV > C.minClosing and tc <= maxTc)
            or (clashD <= range + C.contactMargin and closingV > -C.minClosing * 0.5)
        then
            if tryPress(now, clashBall, r, h, "clash", clashD, clashSt, clashIv, tc) then
                ST.clash = ST.clash + 1
                fired = true
            end
        end
    end

    if not fired and kissBall and not blocked then
        local kissIv = ST.closeClashInterval(kissD, enemyNear, kissBall.AssemblyLinearVelocity.Magnitude, 0.034)
        if tryPress(now, kissBall, r, h, "clash", kissD, kissSt, kissIv, 0) then
            ST.clash = ST.clash + 1
            fired = true
        end
    end

    -- Point-blank kiss clash / Encrypted Clone returns:
    -- Never spam while the ball is far away or before the clone deflects it; only burst when
    -- an active ball is actually in point-blank range targeting us or rebounding off the clone.
    local slotReady, slotKnown = parrySlotReady()
    local cloneCanRush = C.enabled
        and ST.cloneActive
        and cloneNearD <= 14
        and cloneRushWanted
        and (C.unlockClashGuard or not slotKnown or slotReady or now <= kissBypassUntil)
    if
        not blocked
        and not singularityActive(now)
        and r
        and h
        and ((C.enabled and C.clashSpam and kissMacroActive) or cloneCanRush)
    then
        if cloneRushPress(now) and kissMacroActive then
            ST.clash = ST.clash + 1
            fired = true
        end
    end

    if spamHeld and not blocked then
        tryPress(now, spamBall, r, h, "manual", spamD, spamSt, C.spamIntervalMs / 1000)
    end

    if not training and C.autoSpam and not fired and spamBall and not blocked then
        local spv = (spamBall.AssemblyLinearVelocity - r.AssemblyLinearVelocity).Magnitude
        local spTc = spv > 1 and ((spamD - range) / spv) or math.huge
        if spTc <= (0.22 + math.max(0, latency - baseLat)) or spamD <= range + 4 or enemyNear <= C.clashEnemyDist then
            local prox = math.min(spamD, enemyNear)
            local ratio = math.clamp(prox / math.max(12, C.autoSpamDist), 0, 1)
            local maxIv = math.max(0.04, C.spamIntervalMs / 1000)
            local spamIv = 0.018 + (maxIv - 0.018) * (ratio * ratio)
            tryPress(now, spamBall, r, h, "autospam", spamD, spamSt, spamIv)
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
            if tapAbilityKey(abilityKey(), 0.04) then
                lastAbilityAt = now
                ST.ability = ST.ability + 1
                L(string.format("ABILITY %s d=%.0f v=%.0f", tostring(eq), abilityD, speed))
            end
        end
    end

    -- Lethal-RTT Auto Ability Breaker: when face-to-face clash crosses physical RTT wall (d / v <= ping * 1.35)
    local lethalBall = panicBall or clashBall or abilityBall
    local lethalD = (lethalBall == panicBall and panicD) or (lethalBall == clashBall and clashD) or abilityD
    local lethalEq = equippedAbility() or ""
    if
        not training
        and C.clashAbility
        and not singularityActive(now)
        and defensiveAbilities[lethalEq] == true
        and lethalBall
        and not blocked
        and enemyNear <= 12
        and lethalD <= 14
        and now - lastAbilityAt > 1.0
        and abilityReady()
    then
        local lv = lethalBall.AssemblyLinearVelocity.Magnitude
        if lv >= 90 and (lethalD / lv) <= math.max(0.055, latency * 1.35) then
            if tapAbilityKey(abilityKey(), 0.03) then
                lastAbilityAt = now
                ST.ability = ST.ability + 1
                L(string.format("CLASH-ABILITY d=%.0f v=%.0f rtt=%.0fms", lethalD, lv, latency * 1000))
            end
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
        local deltaRush = rushState.count - rushState.lastCount
        rushState.lastCount = rushState.count
        L(
            string.format(
                "diag %s mode=%s fast=%d tgt=%d late=%d blk=%d ping=%.0f spike=%.0f lock=%.1f tune=%.0f rush=%d",
                training and "Lobby Training" or r and "Alive" or "Dead",
                C.pressMode,
                nFast,
                nTgt,
                nLate,
                nBlocked,
                pingMs,
                pingState.spikeSec * 1000,
                math.max(0, lockUntil - now),
                (tuneState.lo + tuneState.hi) * 500,
                deltaRush
            )
        )
    end
end)

L(
    "autoparry "
        .. version
        .. " "
        .. build
        .. " mode="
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
    swordMod = nil,
    swordNames = nil,
    realSwordName = nil,
    appliedSwordName = nil,
    changedSword = false,
    swordInst = nil,
    swordConns = {},
    swordApplying = false,
    swordPending = false,
    swordDirty = false,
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

local function isSwordLike(inst)
    if inst:GetAttribute("_equippedSword") == true or inst:GetAttribute("_swordAccessory") == true then
        return true
    end
    return inst:IsA("Model") and inst:FindFirstChild("sord", true) ~= nil
end

-- Keep at most one sword model and one accessory matching keepName, and destroy every
-- other sword-like child (wrong name, duplicate, or orphaned model without attribute).
local function cleanForeignSwords(ch, keepName, keepInst)
    if not ch then
        return 0
    end
    local removed = 0
    local keptSword, keptAcc = nil, nil
    if keepInst and keepInst.Parent == ch then
        local same = (not keepName) or keepInst.Name == keepName
        if keepInst:GetAttribute("_equippedSword") == true and same then
            keptSword = keepInst
        elseif keepInst:GetAttribute("_swordAccessory") == true and same then
            keptAcc = keepInst
        end
    end
    for _, inst in ipairs(ch:GetChildren()) do
        if isSwordLike(inst) then
            local same = (not keepName) or inst.Name == keepName
            local eq = inst:GetAttribute("_equippedSword") == true
            local acc = inst:GetAttribute("_swordAccessory") == true
            if eq and same and not keptSword then
                keptSword = inst
            elseif acc and same and not keptAcc then
                keptAcc = inst
            else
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
    local swords, accs = 0, 0
    for _, inst in ipairs(ch:GetChildren()) do
        if isSwordLike(inst) then
            local eq = inst:GetAttribute("_equippedSword") == true
            local acc = inst:GetAttribute("_swordAccessory") == true
            if eq then
                if inst.Name ~= wantName then
                    return false
                end
                swords = swords + 1
            elseif acc then
                if inst.Name ~= wantName then
                    return false
                end
                accs = accs + 1
            else
                return false
            end
        end
    end
    return swords == 1 and accs <= 1 and ch:GetAttribute("CurrentlyEquippedSword") == wantName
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
    COSM.swordDirty = false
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
    local realLp = lp:GetAttribute("CurrentlyEquippedSword")
    local cur = (type(realLp) == "string" and realLp ~= "" and realLp) or ch:GetAttribute("CurrentlyEquippedSword")
    if type(cur) == "string" and cur ~= "" and cur ~= COSM.appliedSwordName then
        COSM.realSwordName = cur
    end
    if hasOnlySword(ch, name) then
        for _, inst in ipairs(ch:GetChildren()) do
            if inst:GetAttribute("_equippedSword") == true and inst.Name == name then
                COSM.swordInst = inst
                break
            end
        end
        COSM.swordApplying = false
        COSM.appliedSwordName = name
        if C.visualSword and hookVisualSword then
            hookVisualSword(ch)
        end
        return true, "equipped " .. name
    end
    cleanForeignSwords(ch, name)
    if hasOnlySword(ch, name) then
        for _, inst in ipairs(ch:GetChildren()) do
            if inst:GetAttribute("_equippedSword") == true and inst.Name == name then
                COSM.swordInst = inst
                break
            end
        end
        COSM.swordApplying = false
        COSM.appliedSwordName = name
        COSM.swordDirty = false
        if C.visualSword and hookVisualSword then
            hookVisualSword(ch)
        end
        return true, "equipped " .. name
    end
    COSM.changedSword = true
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
        local inst = typeof(res) == "Instance" and res or nil
        -- Strip any duplicate/server-replicated sword that raced during ForceEquipSwordTo
        cleanForeignSwords(ch, name, inst)
        if inst and inst.Parent == ch and inst:GetAttribute("_equippedSword") == true then
            COSM.swordInst = inst
        else
            for _, child in ipairs(ch:GetChildren()) do
                if child:GetAttribute("_equippedSword") == true and child.Name == name then
                    COSM.swordInst = child
                    break
                end
            end
        end
        pcall(function()
            ch:SetAttribute("CurrentlyEquippedSword", name)
        end)
        if type(COSM.realSwordName) == "string" and COSM.realSwordName ~= "" then
            pcall(function()
                lp:SetAttribute("CurrentlyEquippedSword", COSM.realSwordName)
            end)
        end
        COSM.appliedSwordName = name
    end
    COSM.swordApplying = false
    if ok and res then
        if C.visualSword and hookVisualSword then
            hookVisualSword(ch)
        end
        if COSM.swordDirty then
            COSM.swordDirty = false
            task.defer(function()
                if COSM.stopped or COSM.swordApplying or not ch.Parent then
                    return
                end
                if not C.visualSword or C.visualSwordName == "" then
                    return
                end
                cleanForeignSwords(ch, C.visualSwordName, COSM.swordInst)
                if not hasOnlySword(ch, C.visualSwordName) then
                    applyVisualSword(ch, C.visualSwordName)
                end
            end)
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
                local want = C.visualSwordName
                local keep = COSM.swordInst
                if not (keep and keep.Parent == ch and keep.Name == want) then
                    keep = nil
                    for _, c in ipairs(ch:GetChildren()) do
                        if c:GetAttribute("_equippedSword") == true and c.Name == want then
                            keep = c
                            break
                        end
                    end
                end
                if keep then
                    cleanForeignSwords(ch, want, keep)
                    COSM.swordInst = keep
                    pcall(function()
                        ch:SetAttribute("CurrentlyEquippedSword", want)
                    end)
                    pcall(function()
                        lp:SetAttribute("CurrentlyEquippedSword", want)
                    end)
                end
                if not hasOnlySword(ch, want) then
                    applyVisualSword(ch, want)
                end
            end
        end)
    end

    COSM.swordConns[#COSM.swordConns + 1] = ch.ChildAdded:Connect(function(child)
        if COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
            return
        end
        -- A server-replicated sword/accessory can land before or after its attributes;
        -- check on the next defer so duplicates are caught too, not only wrong names.
        task.defer(function()
            if COSM.stopped or COSM.swordApplying or not C.visualSword or C.visualSwordName == "" then
                return
            end
            if child.Parent ~= ch or lp.Character ~= ch or not isSwordLike(child) then
                return
            end
            if child.Name ~= C.visualSwordName then
                if
                    child:GetAttribute("_equippedSword") == true
                    and not COSM.realSwordName
                    and child.Name ~= COSM.appliedSwordName
                then
                    COSM.realSwordName = child.Name
                end
            elseif child == COSM.swordInst then
                return
            end
            COSM.swordDirty = true
            scheduleReapply(0.03)
        end)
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
        local lpAttr = lp:GetAttribute("CurrentlyEquippedSword")
        if type(lpAttr) == "string" and lpAttr ~= "" and lpAttr ~= COSM.appliedSwordName then
            realName = lpAttr
        end
    end
    if type(realName) ~= "string" or realName == "" then
        local cur = targetCh:GetAttribute("CurrentlyEquippedSword")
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
        for _, c in ipairs(targetCh:GetChildren()) do
            if c:GetAttribute("_equippedSword") == true and c.Name == realName then
                COSM.swordInst = c
                break
            end
        end
        COSM.realSwordName = nil
        COSM.appliedSwordName = nil
        COSM.changedSword = false
        COSM.swordDirty = false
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
        local inst = typeof(res) == "Instance" and res or nil
        cleanForeignSwords(targetCh, realName, inst)
        if inst and inst.Parent == targetCh and inst:GetAttribute("_equippedSword") == true then
            COSM.swordInst = inst
        else
            for _, c in ipairs(targetCh:GetChildren()) do
                if c:GetAttribute("_equippedSword") == true and c.Name == realName then
                    COSM.swordInst = c
                    break
                end
            end
        end
        pcall(function()
            targetCh:SetAttribute("CurrentlyEquippedSword", realName)
        end)
        COSM.realSwordName = nil
        COSM.appliedSwordName = nil
        COSM.changedSword = false
        COSM.swordDirty = false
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
    COSM.swordInst, COSM.swordDirty = nil, false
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
    if ST.rewardBusy then
        return false, "rewards already running"
    end
    local now = os.clock()
    if now - (ST.lastRewardAt or 0) < 5 then
        return false, "rewards cooling down"
    end
    ST.lastRewardAt = now
    ST.rewardBusy = true
    ST.last = "claiming rewards..."
    task.spawn(function()
        local claimed = {}
        local ok, err = pcall(function()
            local checks = {
                { "RF/RedeemAllQuests", "Quests" },
                { "RF/InfiniteBattlepass/ClaimAll", "Battlepass" },
                { "RF/ClaimPlusReward", "Plus" },
                { "RF/ClaimClanWelfare", "Clan" },
            }
            for _, row in ipairs(checks) do
                local okCall = invokeNet(row[1])
                if okCall then
                    claimed[#claimed + 1] = row[2]
                end
                task.wait(0.25)
            end
            for i = 1, 12 do
                local okCall = invokeNet("RF/ClaimPlaytimeReward", i)
                if okCall then
                    claimed[#claimed + 1] = "Playtime " .. i
                end
                task.wait(0.25)
            end
        end)
        ST.rewardBusy = false
        local msg
        if not ok then
            msg = "reward claim failed: " .. tostring(err)
        elseif #claimed > 0 then
            msg = "claimed: " .. table.concat(claimed, ", ")
        else
            msg = "no rewards available"
        end
        ST.last = msg
        notify(ok and "success" or "error", "Rewards", msg, 4)
    end)
    return true, "claiming rewards..."
end

local function redeemPromoCode(code)
    local s = tostring(code or ""):match("^%s*(.-)%s*$")
    if s == "" then
        return false, "empty code"
    end
    if #s > 64 then
        return false, "code too long"
    end
    local now = os.clock()
    if now - (ST.lastPromoAt or 0) < 2 then
        return false, "promo cooling down"
    end
    ST.lastPromoAt = now
    local ok, res = invokeNet("RF/RedeemCode", s)
    local msg
    if ok then
        msg = "code " .. s .. ": " .. tostring(res or "sent")
    else
        msg = "code " .. s .. " failed: " .. tostring(res)
    end
    ST.last = msg
    return ok, msg
end

local function spinHourlyWheel()
    local now = os.clock()
    if now - (ST.lastWheelAt or 0) < 2 then
        ST.last = "wheel cooling down"
        return false, ST.last
    end
    ST.lastWheelAt = now
    local r = findNetRemote("RE/HourlyWheel/ProcessRoll")
    if not (r and r:IsA("RemoteEvent")) then
        ST.last = "hourly wheel remote missing"
        return false, ST.last
    end
    local ok, err = pcall(function()
        r:FireServer()
    end)
    if ok then
        ST.last = "hourly wheel spin sent"
        return true, ST.last
    end
    ST.last = "hourly wheel spin failed: " .. tostring(err)
    return false, ST.last
end

track(lp.Idled:Connect(function()
    if not C.antiAfk or ST.alive then
        return
    end
    local now = os.clock()
    if now - (ST.lastAntiAfkAt or 0) < 60 then
        return
    end
    ST.lastAntiAfkAt = now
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
            if os.clock() <= dribbleState.ownUntil then
                return
            end
            if lastTgtBall and lastTgtBall:GetAttribute("DribbleActive") == true then
                return
            end
            if C.visualSword and C.visualSwordName ~= "" then
                task.spawn(playVisualSwordAudio, C.visualSwordName)
            end
        end))
    end
    local psRemote = remotesFolder:FindFirstChild("ParrySuccess")
    if psRemote and psRemote:IsA("RemoteEvent") then
        track(psRemote.OnClientEvent:Connect(function()
            local now = os.clock()
            ST.inputLastAckAt = now
            if not (pending and pending.ball) and now <= dribbleState.ownUntil then
                L("RESULT IGNORE own Dribble parry-success")
                return
            end
            if pending and pending.ball then
                local b = pending.ball
                local age = now - pending.t
                local farBall = (pending.minD or pending.d0 or 0) > (pending.range or C.parryDistance) + 12
                if age < math.min(0.035, latency * 0.45) and farBall and (pending.v0 or 0) >= 220 then
                    -- Delayed ParrySuccess from a superseded high-speed press; reset cooldown
                    -- without clearing the active press or re-arming st.handled prematurely.
                    ST.deflect = ST.deflect + 1
                    readyAt = now
                    nextPressAt = now
                    lockUntil = 0
                    lastDeflectAt = now
                    L(string.format("RESULT DEFLECT (stale ack %.0fms min=%.0f)", age * 1000, pending.minD or 0))
                    return
                end
                onDeflectConfirmed(now, b, " parry-success")
                -- Point-blank clash: re-tap in the same signal tick instead of waiting for the
                -- next RenderStepped frame. The opposing bot/clone can volley the ball back in
                -- under one RTT, so every saved millisecond matters. SwordsController resets its
                -- own Block guards inside this same remote handler before us.
                local st = bstate[b]
                if st and st.kissRearmUntil and not st.handled and b.Parent then
                    local r, h = root()
                    if r and h then
                        local d = ballDist(b.Position, r.Position)
                        if tryPress(now, b, r, h, "clash", d, st, 0.018, 0) then
                            ST.clash = ST.clash + 1
                        end
                    end
                end
            else
                ST.deflect = ST.deflect + 1
                bump("clash", "deflect")
                if lastTgtBall then
                    recentDeflects[lastTgtBall] = now
                end
                L(string.format("RESULT DEFLECT (no pending) kiss=%s", tostring(now <= kissProximityUntil)))
                readyAt = now
                nextPressAt = now
                lockUntil = 0
                lastDeflectAt = now
                local lastSt = lastTgtBall and bstate[lastTgtBall]
                local lastOwnDribble = lastSt ~= nil
                    and lastSt.dribbleMine == true
                    and not lastSt.dribbleReturnDone
                    and lastTgtBall:GetAttribute("DribbleActive") == true
                if lastTgtBall and not lastOwnDribble then
                    local b = lastTgtBall
                    local r, h = root()
                    local d = r and ballDist(b.Position, r.Position) or math.huge
                    local st = bstate[b]
                    if r and h and b.Parent then
                        local bVec = b.Position - r.Position
                        local bRelV = b.AssemblyLinearVelocity - r.AssemblyLinearVelocity
                        local app = bVec.Magnitude > 0.5 and -(bVec.Unit):Dot(bRelV) or 0
                        if now <= kissProximityUntil and d <= 18 then
                            if st then
                                st.handled = false
                                st.handledAt = now
                                st.receded = false
                                st.kissRearmUntil = now + 0.12
                            end
                            kissBypassUntil = now + 0.14
                            if st and not st.handled then
                                if tryPress(now, b, r, h, "clash", d, st, 0.018, 0) then
                                    ST.clash = ST.clash + 1
                                end
                            end
                        elseif ST.training and st and b:GetAttribute("target") == lp.Name and b:GetAttribute("from") ~= lp.Name and app > C.minClosing then
                            st.handled = false
                            st.handledAt = now
                            st.receded = false
                            st.tgtSince = now
                        end
                    end
                end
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

local function diagnostics()
    local active = {}
    for _, name in ipairs({
        "fflags",
        "antiAfk",
        "visualSword",
        "autoAbility",
        "autoSpam",
        "clashSpam",
        "clashAbility",
        "autoFollow",
        "clashSpacing",
    }) do
        if C[name] then
            active[#active + 1] = name
        end
    end
    local ack = ST.inputLastAckAt or 0
    local pressN, releaseN = ST.inputPress or 0, ST.inputRelease or 0
    local released = pressN == 0 and "idle" or (releaseN >= pressN and "ok" or "pending")
    return string.format(
        "enabled=%s input=%s last=%s press=%d release=%d releaseState=%s parryAck=%s surfaces=%s",
        tostring(C.enabled == true),
        ST.parryInputMode(),
        tostring(ST.inputMode or "-"),
        pressN,
        releaseN,
        released,
        ack > 0 and string.format("%.2fs", os.clock() - ack) or "none",
        #active > 0 and table.concat(active, ",") or "none"
    )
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
    spinHourlyWheel = spinHourlyWheel,
    diagnostics = diagnostics,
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
    cloneWatch = cloneWatch,
    singularityWatch = singularityWatch,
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
        cloneRushCount = function()
            return rushState.count
        end,
        ownDribble = function()
            return dribbleState.ownUntil - os.clock()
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
    if pressing then
        releaseBlockKey()
        pressing = false
    end
    ST.restoreCurveFlick()
    ST.closeExtWs()
    releaseAbilityKey()
    if
        not COSM.restorePending
        and not (COSM.swordApplying and COSM.swordApplying.restoring)
        and (COSM.appliedSwordName or COSM.changedSword or COSM.swordApplying)
    then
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
    if G.BBAP_CONN then
        pcall(function()
            G.BBAP_CONN:Disconnect()
        end)
        G.BBAP_CONN = nil
    end
    pcall(espStop)
    for _, c in ipairs(conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(conns)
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
        return game:HttpGet(
            "https://raw.githubusercontent.com/88vt/nsmw-hub/e4a5a30ba35da2ce5095ed1b4df79ff75255c87a/ui/lib.luau"
        )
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
-- ui:unload() flips every enabled toggle off through its callback, which would persist
-- C.enabled=false (and all other toggles off) across a script reload. Restore the config
-- snapshot taken before teardown so a reload keeps the user's settings.
do
    local origUnload = ui.unload
    if type(origUnload) == "function" then
        ui.unload = function(self, ...)
            local snap = {}
            for k, v in pairs(C) do
                snap[k] = v
            end
            local ok, err = pcall(origUnload, self, ...)
            for k in pairs(C) do
                C[k] = nil
            end
            for k, v in pairs(snap) do
                C[k] = v
            end
            pcall(saveConfigFile)
            if not ok then
                error(err)
            end
        end
    end
end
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
        parryInput = C.parryInput,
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
    S.ui.parryInput = gParry:create_dropdown({
        title = "Parry input",
        options = parryInputs,
        default = C.parryInput,
        callback = function(v)
            if table.find(parryInputs, v) then
                C.parryInput = v
                if (v == "External Keypress" or v == "External Mouse") and ST.ensureExtWs then
                    ST.ensureExtWs()
                end
            end
        end,
    })
    S.ui.curveMode = gParry:create_dropdown({
        title = "Curve (Camera Flick)",
        options = curveModes,
        default = C.curveMode,
        callback = function(v)
            if table.find(curveModes, v) then
                C.curveMode = v
            end
        end,
    })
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
        options = { "Custom", "OP", "Safe", "Balanced", "Human", "Clash", "High Ping" },
        default = "Custom",
        callback = function(v)
            if v ~= "Custom" and applyPreset(v) then
                repaint(v)
            end
        end,
    })
    gPreset:create_label(
        "OP: fastest window, zero jitter, aggressive clash\nSafe: tighter window, 45 stud cap\nBalanced: small timing + 10% cooldown jitter\nHuman: larger jitter + 8% whiff + 180ms floor\nClash: fast close-range duels\nHigh Ping: wider lead window for 150ms+ connections"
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
                "ping %.0fms  jit +%.0fms  spike +%.0fms  fps %.0f (+%.0fms)\neff %.0fms  tune %+.0fms  win %.3f - %.3f s",
                ST.ping,
                pingJitterSec * 1000,
                pingState.spikeSec * 1000,
                1 / math.max(0.001, frameState.ewma),
                frameState.pad * 1000,
                latency * 1000,
                (tuneState.lo + tuneState.hi) * 500,
                math.max(0.015, C.ttrLo + (latency - baseLat) + C.latPad + tuneState.lo),
                math.min(0.56, C.ttrHi + (latency - baseLat) + frameState.pad + C.latPad + tuneState.hi)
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
    S.ui.unlockClashGuard = gClash:create_toggle({
        title = "Unlock 0-Stud Client Guard",
        default = C.unlockClashGuard,
        callback = function(v)
            C.unlockClashGuard = v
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
        min = 80,
        max = 400,
        default = C.spamIntervalMs,
        rounding = 0,
        callback = function(v)
            C.spamIntervalMs = math.max(80, v)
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
                task.spawn(playVisualSwordAudio, target)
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
            swLbl:set_text(tostring(msg))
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
    local diagLbl = gSess:create_label({ title = "Diagnostics", text = "input -" })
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
                "state %s   mode %s\npress %d   deflect %d (%.1f%%)\nwhiff %d   death %d   abort %d\nspam %d  clash %d  panic %d  abil %d\nblocked %d  rejected %d  range %.1f\nping %.0f  spike +%.0f  tune %+.0fms\nlock %.2fs   last %s",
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
                ST.rejected or 0,
                ST.range,
                ST.ping,
                (ST.pingSpike or 0) * 1000,
                ST.tune or 0,
                ST.lock,
                tostring(ST.last)
            )
        )
        diagLbl:set_text(diagnostics())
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
            if not C.fflags then
                ST.last = "FFlags disabled; enable the toggle first"
                return
            end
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
            spinHourlyWheel()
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
print(string.format("[nsmw/bladeball] online — %s | mode %s", C.parryInput, C.pressMode))
return api
