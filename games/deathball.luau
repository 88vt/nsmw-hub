-- NSMW · Death Ball
-- Pure OS-level input (Keypress / Mouse / External SendInput) + passive HUD/workspace observation.
-- Zero remote calls, zero game module requires, zero signal firing.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")

local lp = Players.LocalPlayer
while not lp do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    lp = Players.LocalPlayer
end

local env = getgenv()
local headless = env.DBAP_HEADLESS == true
local cfgFile = "nsmw_deathball.json"
local version, build = "v2", "r5"

local parryInputs = { "Auto", "Keypress", "Mouse", "External Keypress", "External Mouse" }
local pressModes = { "Predictive", "Reactive" }
local spamKeyNames = { "X", "C", "V", "E", "R", "T", "LeftShift", "LeftControl" }

-- Death Ball client ball rendering lags server physics by BALL_INTERP_DELAY (0.048s) + ping.
local ballInterpDelay = 0.048
local baseLat = 0.036
local acSafeMinInterval = 0.095 -- sustained cadence above lSword.AC_Detector 100/200-click thresholds
local kissMinInterval = 0.068 -- kiss-clash burst cadence: matches lSword's 60ms deflect reset (>50ms 15-click floor)

local defaults = {
    enabled = true,
    pressMode = "Predictive",
    parryInput = "Auto",
    targetOnly = true,
    cooldownGuard = true,
    parryDistance = 10,
    ttrLo = 0.03,
    ttrHi = 0.09,
    triggerTime = 0.02,
    renderLag = 0.04,
    minClosing = 8,
    emergencyDist = 7,
    maxDistance = 120,
    holdMs = 35,
    cooldownOverrideMs = 0,
    pingOverride = 0,
    clashSpam = false,
    clashDist = 22,
    clashEnemyDist = 14,
    manualSpamKey = Enum.KeyCode.X,
    spamIntervalMs = 95,
    minReactionMs = 0,
    jitter = 0.006,
    skipChance = 0.0,
    espBalls = false,
    espRangeRing = false,
    logSize = 200,
}

local function safeDisconnect(c)
    if c then
        pcall(c.Disconnect, c)
    end
end

local function loadConfigFile()
    if type(readfile) ~= "function" then
        return nil
    end
    local ok, src = pcall(readfile, cfgFile)
    if not ok or type(src) ~= "string" or src == "" then
        return nil
    end
    local ok2, tbl = pcall(HttpService.JSONDecode, HttpService, src)
    return (ok2 and type(tbl) == "table") and tbl or nil
end

local cfg = env.DBAP_CFG
if type(cfg) ~= "table" then
    cfg = {}
    env.DBAP_CFG = cfg
    local saved = loadConfigFile()
    if saved then
        for k, v in pairs(saved) do
            if defaults[k] ~= nil then
                if k == "manualSpamKey" and table.find(spamKeyNames, v) then
                    cfg[k] = Enum.KeyCode[v]
                elseif k == "parryInput" and table.find(parryInputs, v) then
                    cfg[k] = v
                elseif k == "pressMode" and table.find(pressModes, v) then
                    cfg[k] = v
                elseif type(v) == "number" and type(defaults[k]) == "number" and v >= 0 and v < math.huge then
                    cfg[k] = v
                elseif type(v) == type(defaults[k]) then
                    cfg[k] = v
                end
            end
        end
    end
end
for k, v in pairs(defaults) do
    if cfg[k] == nil then
        cfg[k] = v
    end
end
if not table.find(parryInputs, cfg.parryInput) then
    cfg.parryInput = "Auto"
end
if not table.find(pressModes, cfg.pressMode) then
    cfg.pressMode = "Predictive"
end
if typeof(cfg.manualSpamKey) ~= "EnumItem" then
    cfg.manualSpamKey = Enum.KeyCode.X
end
cfg.spamIntervalMs = math.max(70, cfg.spamIntervalMs)

local function saveConfigFile()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local data = {}
    for k in pairs(defaults) do
        data[k] = k == "manualSpamKey" and cfg.manualSpamKey.Name or cfg[k]
    end
    local ok, err = pcall(writefile, cfgFile, HttpService:JSONEncode(data))
    return ok, ok and "config saved" or tostring(err)
end

local function resetConfigDefaults()
    for k, v in pairs(defaults) do
        cfg[k] = v
    end
    if type(delfile) == "function" then
        pcall(function()
            if type(isfile) ~= "function" or isfile(cfgFile) then
                delfile(cfgFile)
            end
        end)
    end
    return true, "defaults restored"
end

local st = {
    press = 0,
    deflect = 0,
    fail = 0,
    rejected = 0,
    clash = 0,
    spam = 0,
    ping = 0,
    pingSpike = 0,
    cooldown = 0,
    balls = 0,
    dist = 0,
    enemyDist = 0,
    closing = 0,
    ttr = 0,
    targeted = false,
    slotReady = true,
    slotKnown = false,
    inputMode = "-",
    deflectKey = "F",
    extConnected = false,
    state = "idle",
    last = "-",
}

local log = env.DBAP_LOG or {}
env.DBAP_LOG = log
local function logLine(s)
    log[#log + 1] = string.format("%.2f %s", os.clock() % 10000, s)
    local cap = math.clamp(math.floor(cfg.logSize or 200), 20, 500)
    while #log > cap do
        table.remove(log, 1)
    end
    st.last = s
end
local function clearLog()
    table.clear(log)
    st.last = "-"
end

local conns = {}
local function track(c)
    if c then
        conns[#conns + 1] = c
    end
    return c
end

local old = env.DBAP
if old and type(old.unload) == "function" then
    pcall(old.unload)
end
safeDisconnect(env.DBAP_CONN)
env.DBAP_CONN = nil

local stopped = false
local pressing, pressSeq, pressAt = false, 0, 0
local pendingPress, lockUntil, acceptedAt = nil, 0, 0
local lastFrame, lastPingAt, lastHudScanAt, lastWarnAt, lastEnemyScanAt = 0, 0, 0, 0, 0
local nearEnemyDist, kissProximityUntil, lastDeflectAt, clashFlips, clashActiveUntil = math.huge, 0, 0, 0, 0

-- Adaptive latency + jitter + spike + frame hitch state
local pingMs, pingJitterSec, latency = 0, 0, baseLat
local pingSamples = {}
local pingState = { spikeSec = 0, spikeUntil = 0, spikePeak = 0, ewma = 0 }
local frameState = { ewma = 1 / 60, hitchSec = 0, hitchUntil = 0, pad = 0 }

local function updateFramePad(dt, now)
    local clamped = math.clamp(dt or (1 / 60), 0.002, 0.25)
    frameState.ewma = frameState.ewma * 0.88 + clamped * 0.12
    if clamped > math.max(0.028, frameState.ewma * 1.85) then
        frameState.hitchSec = math.max(frameState.hitchSec, math.clamp(clamped, 0.02, 0.09))
        frameState.hitchUntil = now + 1.5
    elseif now <= frameState.hitchUntil then
        frameState.hitchSec *= math.clamp((frameState.hitchUntil - now) / 1.5, 0, 1)
    else
        frameState.hitchSec = 0
    end
    frameState.pad = math.clamp(math.max(0, frameState.ewma - 0.008) * 1.25 + frameState.hitchSec, 0, 0.09)
end

local function recomputeLatency()
    latency = math.clamp(math.clamp(pingMs * 0.00080, 0.012, 0.45) + pingJitterSec + pingState.spikeSec, 0.012, 0.45)
end

local function updatePing(now)
    if now - lastPingAt < 0.5 then
        return
    end
    lastPingAt = now
    if cfg.pingOverride > 0 then
        pingMs, pingJitterSec = cfg.pingOverride, 0
        pingState.spikeSec, pingState.spikePeak, pingState.spikeUntil, pingState.ewma = 0, 0, 0, 0
        recomputeLatency()
        st.ping, st.pingSpike = pingMs, 0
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
        pingState.ewma = n == 1 and p or (pingState.ewma * 0.7 + p * 0.3)
        pingJitterSec = math.clamp((p90 - p50) * 0.0005, 0, 0.08)
        if n >= 2 and (p > p50 * 1.25 + 25 or pingState.ewma > p50 * 1.20 + 25) then
            pingState.spikePeak = math.max(pingState.spikePeak, p, pingState.ewma)
            pingState.spikeUntil = now + 2.5
        end
        if now <= pingState.spikeUntil and pingState.spikePeak > 0 then
            local decay = math.clamp((pingState.spikeUntil - now) / 2.5, 0, 1)
            pingState.spikeSec = math.clamp(math.max(0, pingState.spikePeak - pingMs) * 0.0011 * decay, 0, 0.20)
        else
            pingState.spikePeak, pingState.spikeSec = 0, 0
        end
        recomputeLatency()
    end
    st.ping, st.pingSpike = pingMs, pingState.spikeSec
end

-- Passive RoundSettings attribute reader (zero require)
local roundCfgInst
local function readRoundAttr(name, fallback)
    if not roundCfgInst or not roundCfgInst.Parent then
        local rs = ReplicatedStorage:FindFirstChild("RoundSettings")
        roundCfgInst = rs and rs:FindFirstChild("Configuration") or nil
    end
    local v = roundCfgInst and roundCfgInst:GetAttribute(name)
    return (type(v) == "number" and v > 0) and v or fallback
end
local function gameCooldown()
    return (cfg.cooldownOverrideMs > 0) and (cfg.cooldownOverrideMs / 1000) or readRoundAttr("BallDeflectCooldown", 1.3)
end
local function gameBlockTime()
    return readRoundAttr("BallDeflectBlockTime", 0.7)
end

-- OS-level input layer (Keypress / Mouse / External WebSocket SendInput helper)
local specialVk = {
    ["0"] = 0x30, ["1"] = 0x31, ["2"] = 0x32, ["3"] = 0x33, ["4"] = 0x34,
    ["5"] = 0x35, ["6"] = 0x36, ["7"] = 0x37, ["8"] = 0x38, ["9"] = 0x39,
    ZERO = 0x30, ONE = 0x31, TWO = 0x32, THREE = 0x33, FOUR = 0x34,
    FIVE = 0x35, SIX = 0x36, SEVEN = 0x37, EIGHT = 0x38, NINE = 0x39,
    SPACE = 0x20, TAB = 0x09, RETURN = 0x0D, ENTER = 0x0D,
    LEFTSHIFT = 0xA0, RIGHTSHIFT = 0xA1, SHIFT = 0x10,
    LEFTCONTROL = 0xA2, RIGHTCONTROL = 0xA3, CTRL = 0x11,
    LEFTALT = 0xA4, RIGHTALT = 0xA5, ALT = 0x12,
    ["␣"] = 0x20, ["⇥"] = 0x09, ["↵"] = 0x0D, ["`"] = 0xC0, ["↑"] = 0xA0,
}

local deflectVk, deflectBindIsMouse = 0x46, false

local function parseDeflectBind(text)
    if type(text) ~= "string" then
        return
    end
    local clean = text:gsub("^%s+", ""):gsub("%s+$", "")
    if clean == "" then
        return
    end
    local upper = clean:upper()
    if upper == "M1" or upper == "LMB" or upper == "MOUSEBUTTON1" then
        deflectBindIsMouse, st.deflectKey = true, "M1"
        return
    end
    if #upper == 1 then
        local b = string.byte(upper)
        if (b >= 65 and b <= 90) or (b >= 48 and b <= 57) then
            deflectBindIsMouse, deflectVk, st.deflectKey = false, b, upper
            return
        end
    end
    local vk = specialVk[upper] or specialVk[clean]
    if vk then
        deflectBindIsMouse, deflectVk, st.deflectKey = false, vk, clean
    end
end

local function hasOsKey()
    return type(keypress) == "function" and type(keyrelease) == "function"
end
local function hasOsMouse()
    return type(mouse1press) == "function" and type(mouse1release) == "function"
end
local function isRbxFocused()
    return type(isrbxactive) ~= "function" or isrbxactive() == true
end

local extWsUrl = "ws://127.0.0.1:28465"
local extWs, extConnecting, extNextTry = nil, false, 0

local function closeExtWs()
    local ws = extWs
    extWs, st.extConnected = nil, false
    if not ws then
        return
    end
    local wsApi = WebSocket or websocket
    if type(wsApi) == "table" and type(wsApi.Close) == "function" then
        pcall(wsApi.Close, ws)
    else
        pcall(ws.Close, ws)
    end
end

local function ensureExtWs()
    if extWs then
        return extWs
    end
    local now = os.clock()
    if extConnecting or now < extNextTry then
        return nil
    end
    local wsApi = WebSocket or websocket
    local connectFn = type(wsApi) == "table" and (wsApi.connect or wsApi.Connect)
    if type(connectFn) ~= "function" then
        return nil
    end
    extConnecting, extNextTry = true, now + 2
    task.spawn(function()
        local ok, sock = pcall(connectFn, extWsUrl)
        extConnecting = false
        if ok and sock then
            extWs, st.extConnected = sock, true
            pcall(function()
                if sock.OnClose then
                    sock.OnClose:Connect(function()
                        if extWs == sock then
                            extWs, st.extConnected = nil, false
                        end
                    end)
                end
            end)
            logLine("External OS helper connected")
        end
    end)
    return nil
end

local function sendExtCmd(cmd)
    local sock = ensureExtWs()
    if not sock then
        return false
    end
    local wsApi = WebSocket or websocket
    local ok = (type(wsApi) == "table" and type(wsApi.Send) == "function") and pcall(wsApi.Send, sock, cmd)
        or pcall(sock.Send, sock, cmd)
    if not ok then
        closeExtWs()
        return false
    end
    return true
end

if cfg.parryInput == "External Keypress" or cfg.parryInput == "External Mouse" then
    ensureExtWs()
end

local function resolveInputMode()
    local mode = cfg.parryInput
    if mode == "Auto" then
        if deflectBindIsMouse then
            return hasOsMouse() and "Mouse" or (st.extConnected and "External Mouse" or "Mouse")
        end
        return hasOsKey() and "Keypress" or (hasOsMouse() and "Mouse" or (st.extConnected and "External Keypress" or "Keypress"))
    end
    if mode == "Keypress" and deflectBindIsMouse and hasOsMouse() then
        return "Mouse"
    end
    return mode
end

local activeHeldMode, activeHeldVk = nil, nil
local function releaseBlockKey()
    local mode, vk = activeHeldMode, activeHeldVk
    activeHeldMode, activeHeldVk = nil, nil
    if not mode then
        return false
    end
    if mode == "External Mouse" then
        return sendExtCmd("m1u")
    elseif mode == "External Keypress" then
        return sendExtCmd(string.format("ku:%X", vk or deflectVk))
    elseif mode == "Mouse" then
        return hasOsMouse() and pcall(mouse1release) or false
    end
    return hasOsKey() and pcall(keyrelease, vk or deflectVk) or false
end

local function warnOs(msg)
    local now = os.clock()
    if now - lastWarnAt > 2 then
        lastWarnAt = now
        logLine(msg)
    end
end

local function fireOsPress(fastHold)
    if pressing then
        return false, "holding"
    end
    local mode, focused = resolveInputMode(), isRbxFocused()
    local hold = fastHold and 0.015 or math.clamp((cfg.holdMs or 35) / 1000, 0.015, 0.15)
    local vk, okDown = deflectVk, false
    local isExt = (mode == "External Keypress" or mode == "External Mouse")

    if not focused then
        warnOs("OS input skipped: Roblox unfocused")
        return false, "unfocused"
    end
    if isExt then
        local ms = math.max(1, math.round(hold * 1000))
        okDown = sendExtCmd(mode == "External Mouse" and ("m1tap:" .. ms) or string.format("tap:%X:%d", vk, ms))
        if not okDown then
            warnOs("External OS helper offline (tools\\os_input_helper.ps1)")
        end
    elseif mode == "Mouse" then
        okDown = hasOsMouse() and pcall(mouse1press) or false
        if not okDown then
            warnOs("mouse1press unavailable")
        end
    else
        mode = "Keypress"
        okDown = hasOsKey() and pcall(keypress, vk) or false
        if not okDown then
            warnOs("keypress unavailable")
        end
    end
    if not okDown then
        return false, mode .. " unavailable"
    end

    pressing, pressAt, st.inputMode = true, os.clock(), mode
    if not isExt then
        activeHeldMode, activeHeldVk = mode, vk
    end
    pressSeq += 1
    local mySeq = pressSeq
    task.delay(hold, function()
        if pressSeq ~= mySeq then
            return
        end
        if not isExt then
            releaseBlockKey()
        end
        pressing = false
    end)
    return true, mode
end

-- Passive HUD & Character deflect state observer (zero Actions / Inputs require)
local balls = {}
local hud = { btn = nil, cooldown = nil, success = nil, keyLbl = nil, conns = {} }
local bb = { label = nil, conn = nil }

local function clearHudConns()
    for _, c in ipairs(hud.conns) do
        safeDisconnect(c)
    end
    table.clear(hud.conns)
end

local function onDeflectSuccess(now)
    -- Cooldown.Visible->false and SuccessFrame.Visible->true fire on the same deflect; dedup within 30ms.
    if now - lastDeflectAt < 0.03 then
        return
    end
    st.deflect += 1
    -- lSword:Swing(false) cancels the 1.3s cooldown and clears self.Cooldown after task.delay(0.06)
    lockUntil = now + 0.065
    clashFlips = (now - lastDeflectAt <= 0.65) and (clashFlips + 1) or 1
    lastDeflectAt = now
    if clashFlips >= 2 then
        clashActiveUntil = math.max(clashActiveUntil, now + 0.70)
    end
    local dt, isKiss = 0, false
    if pendingPress then
        dt = now - pendingPress.at
        local b = pendingPress.ball and balls[pendingPress.ball]
        if b then
            local closeContact = (pendingPress.d0 or math.huge) <= math.max(14, cfg.clashEnemyDist + 2)
            isKiss = cfg.clashSpam and now <= kissProximityUntil and closeContact
            if isKiss then
                -- Point-blank opponent: arm one bounded re-tap right after lSword's 60ms reset
                -- instead of waiting for Highlight/velocity reversal (which lags by ~1 RTT).
                b.handled, b.handledAt, b.away, b.scheduledAt = false, now, false, nil
                b.kissRearmUntil = now + 0.18
            else
                -- Keep ball handled until it untargets or recedes so stale interpolated frames never re-trigger
                b.handled, b.handledAt, b.scheduledAt, b.kissRearmUntil = true, now, nil, nil
            end
        end
        pendingPress = nil
    end
    logLine(string.format("DEFLECT ok dt=%.0fms%s", dt * 1000, isKiss and " kiss" or ""))
end

local function onSwingAccepted(now)
    acceptedAt = now
    lockUntil = math.max(lockUntil, now + gameCooldown())
    if pendingPress and not pendingPress.accepted then
        pendingPress.accepted, pendingPress.acceptedAt = true, now
        st.last = "swing accepted"
    end
end

local function onSwingEnded(now)
    if pendingPress and pendingPress.accepted and hud.cooldown and hud.cooldown.Parent and hud.cooldown.Visible then
        st.fail += 1
        lockUntil = math.max(lockUntil, (acceptedAt > 0 and acceptedAt or now) + gameCooldown() + 0.02)
        local b = pendingPress.ball and balls[pendingPress.ball]
        if b then
            b.handled = false
        end
        pendingPress = nil
        logLine(string.format("WHIFF lock=%.2fs", math.max(0, lockUntil - now)))
    end
end

local function refreshHudBindings(now)
    if hud.btn and hud.btn.Parent and hud.cooldown and hud.cooldown.Parent then
        if hud.keyLbl and hud.keyLbl.Parent then
            parseDeflectBind(hud.keyLbl.Text)
        end
        return
    end
    if now - lastHudScanAt < 1.0 then
        return
    end
    lastHudScanAt = now
    clearHudConns()
    hud.btn, hud.cooldown, hud.success, hud.keyLbl = nil, nil, nil, nil

    local pg = lp:FindFirstChildOfClass("PlayerGui")
    local hudGui = pg and pg:FindFirstChild("HUD")
    local btn = hudGui and hudGui:FindFirstChild("Deflect_Button", true)
    if not btn then
        return
    end
    local vis = btn:FindFirstChild("Object") and btn.Object:FindFirstChild("Visual")
    local cdFrame = vis and vis:FindFirstChild("Cooldown")
    local okFrame = vis and vis:FindFirstChild("SuccessFrame")
    local kf = btn:FindFirstChild("KeybindFrame")
    local keyLbl = kf and kf:FindFirstChildWhichIsA("TextLabel", true)

    hud.btn, hud.cooldown, hud.success, hud.keyLbl = btn, cdFrame, okFrame, keyLbl
    if keyLbl then
        parseDeflectBind(keyLbl.Text)
        hud.conns[#hud.conns + 1] = keyLbl:GetPropertyChangedSignal("Text"):Connect(function()
            parseDeflectBind(keyLbl.Text)
        end)
    end
    if cdFrame then
        hud.conns[#hud.conns + 1] = cdFrame:GetPropertyChangedSignal("Visible"):Connect(function()
            local t = os.clock()
            if cdFrame.Visible then
                onSwingAccepted(t)
            elseif pendingPress and acceptedAt > 0 and (t - acceptedAt) < math.max(0.85, gameCooldown() - 0.15) then
                -- Cooldown cleared early (< full cooldown) = confirmed DEFLECT_RESULT(false),
                -- works even when SuccessFrame.Visible is still true from a clash deflect <350ms ago.
                onDeflectSuccess(t)
            elseif t >= lockUntil - 0.15 or not pendingPress then
                lockUntil = math.min(lockUntil, t)
            end
        end)
    end
    if okFrame then
        hud.conns[#hud.conns + 1] = okFrame:GetPropertyChangedSignal("Visible"):Connect(function()
            if okFrame.Visible then
                onDeflectSuccess(os.clock())
            end
        end)
    end
end

local function refreshBillboard(hrp)
    local gui = hrp and hrp:FindFirstChild("DeflectBillboardGui")
    local lbl = gui and gui:FindFirstChild("DeflectLabel")
    if lbl == bb.label then
        return
    end
    safeDisconnect(bb.conn)
    bb.conn, bb.label = nil, lbl
    if lbl then
        bb.conn = lbl:GetPropertyChangedSignal("Visible"):Connect(function()
            if lbl.Visible then
                onSwingAccepted(os.clock())
            else
                onSwingEnded(os.clock())
            end
        end)
    end
end

local function slotState()
    if hud.cooldown and hud.cooldown.Parent then
        return not hud.cooldown.Visible, true
    end
    return true, false
end

-- Ball tracking & kinematics
local function isBallPart(inst)
    return inst:IsA("BasePart")
        and inst.Name == "Part"
        and inst:FindFirstChildOfClass("Highlight") ~= nil
        and (inst:FindFirstChild("DeflectParticles") ~= nil or inst:FindFirstChild("Trail") ~= nil)
end

local function addBall(inst)
    if balls[inst] then
        return
    end
    balls[inst] = {
        pos = nil,
        vel = Vector3.zero,
        hist = {},
        frames = 0,
        highlight = inst:FindFirstChildOfClass("Highlight"),
        wasTargeted = false,
        tgtSince = 0,
        approaching = false,
        handled = false,
        handledAt = 0,
        away = false,
        kissRearmUntil = nil,
        skipped = false,
        scheduledAt = nil,
        stallPos = nil,
        stillSince = os.clock(),
        stalled = false,
    }
end

for _, inst in ipairs(workspace:GetChildren()) do
    if isBallPart(inst) then
        addBall(inst)
    end
end
track(workspace.ChildAdded:Connect(function(inst)
    if isBallPart(inst) then
        addBall(inst)
    end
end))
track(workspace.ChildRemoved:Connect(function(inst)
    balls[inst] = nil
end))

local function root()
    local ch = lp.Character
    local hrp = ch and ch.Parent and ch:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    return (not hum or hum.Health > 0) and hrp or nil
end

local function updateEnemyProximity(me, now)
    if not me then
        nearEnemyDist, st.enemyDist = math.huge, 0
        return
    end
    if now - lastEnemyScanAt < 0.05 then
        return
    end
    lastEnemyScanAt = now
    local best = math.huge
    local function checkModel(m)
        if not m or m == lp.Character then
            return
        end
        local r = m:FindFirstChild("HumanoidRootPart")
        if not r then
            return
        end
        local h = m:FindFirstChildOfClass("Humanoid")
        if h and h.Health <= 0 then
            return
        end
        local d = (r.Position - me).Magnitude
        if d < best then
            best = d
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= lp then
            checkModel(plr.Character)
        end
    end
    local bots = workspace:FindFirstChild("Bots")
    if bots then
        for _, m in ipairs(bots:GetChildren()) do
            if m:IsA("Model") then
                checkModel(m)
            end
        end
    end
    nearEnemyDist = best
    st.enemyDist = best == math.huge and 0 or best
    if best <= cfg.clashEnemyDist then
        kissProximityUntil = now + 0.35
    end
end

-- Earliest t >= 0 where rel + relVel * t enters radius; 0 if inside, nil if miss.
local function contactTime(rel, relVel, radius)
    local c = rel:Dot(rel) - radius * radius
    if c <= 0 then
        return 0
    end
    local a = relVel:Dot(relVel)
    local bDot = rel:Dot(relVel)
    if a < 1e-6 or bDot >= 0 then
        return nil
    end
    local disc = bDot * bDot - a * c
    if disc < 0 then
        return nil
    end
    local t = (-bDot - math.sqrt(disc)) / a
    return t >= 0 and t or nil
end

local function updateBallKinematics(b, pos, now, dt)
    if not b.pos then
        b.pos, b.stallPos, b.stillSince, b.frames = pos, pos, now, 1
        b.hist[1] = { now, pos }
        return
    end
    b.frames += 1
    if dt > 0 and dt < 0.5 then
        local step = pos - b.pos
        if step.Magnitude / dt > 650 then
            table.clear(b.hist)
            b.vel, b.frames = Vector3.zero, 1
            b.approaching, b.handled, b.skipped, b.scheduledAt = false, false, false, nil
        else
            local h = b.hist
            h[#h + 1] = { now, pos }
            while #h > 10 do
                table.remove(h, 1)
            end
            while #h > 2 and now - h[1][1] > 0.08 do
                table.remove(h, 1)
            end
            local span = #h >= 2 and (h[#h][1] - h[1][1]) or 0
            if span > 0.005 then
                b.vel = ((h[#h][2] - h[1][2]) / span) * 0.55 + (step / dt) * 0.45
            else
                b.vel = step / dt
            end
            if b.vel.Magnitude < 0.5 then
                b.vel = Vector3.zero
            end
        end
    end
    b.pos = pos
    if not b.stallPos or b.vel.Magnitude >= 6 or (pos - b.stallPos).Magnitude >= 0.5 then
        b.stallPos, b.stillSince, b.stalled = pos, now, false
    elseif not b.stalled and now - b.stillSince >= 0.08 then
        b.stalled = true
    end
end

local function computeTimingWindow(speed)
    local extraLat = math.max(0, latency - baseLat)
    local lagK = math.clamp((speed - 90) / 150, 0, 1)
    local shift = extraLat + ballInterpDelay + cfg.renderLag * lagK + frameState.pad * 0.5 + cfg.triggerTime
    local lo = math.max(0.015, cfg.ttrLo + extraLat)
    return lo, math.clamp(cfg.ttrHi + shift, lo + 0.04, 0.55)
end

-- Manual spam hold key
local spamHeld = false
track(UIS.InputBegan:Connect(function(input, gp)
    if not gp and not UIS:GetFocusedTextBox() and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == cfg.manualSpamKey then
        spamHeld = true
    end
end))
track(UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == cfg.manualSpamKey then
        spamHeld = false
    end
end))

-- Lightweight optional Drawing ESP (allocated only when enabled)
local esp = { active = false, tracer = nil, label = nil, ring = {} }
local function removeDrawing(obj)
    if obj then
        pcall(obj.Remove, obj)
    end
end
local function espHide()
    if esp.tracer then
        esp.tracer.Visible = false
    end
    if esp.label then
        esp.label.Visible = false
    end
    for i = 1, #esp.ring do
        esp.ring[i].Visible = false
    end
end
local function espClear()
    removeDrawing(esp.tracer)
    removeDrawing(esp.label)
    esp.tracer, esp.label = nil, nil
    for i = 1, #esp.ring do
        removeDrawing(esp.ring[i])
    end
    table.clear(esp.ring)
    esp.active = false
end

local function espUpdate(hrp, focusPos, focusDist, focusTtr, focusTargeted)
    if not (cfg.espBalls or cfg.espRangeRing) or type(Drawing) ~= "table" then
        if esp.active then
            espClear()
        end
        return
    end
    local cam = workspace.CurrentCamera
    if not cam or not hrp then
        espHide()
        return
    end
    esp.active = true
    if cfg.espBalls then
        if not esp.tracer then
            local ok, ln = pcall(Drawing.new, "Line")
            if ok then
                ln.Thickness, ln.Transparency, esp.tracer = 1.6, 0.9, ln
            end
        end
        if not esp.label then
            local ok, tx = pcall(Drawing.new, "Text")
            if ok then
                tx.Size, tx.Center, tx.Outline, esp.label = 14, true, true, tx
            end
        end
        if esp.tracer and esp.label then
            local vp, onScreen = focusPos and cam:WorldToViewportPoint(focusPos)
            if focusPos and onScreen and vp.Z > 0 then
                local col = focusTargeted and Color3.fromRGB(255, 75, 75) or Color3.fromRGB(210, 220, 255)
                esp.tracer.From = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.85)
                esp.tracer.To, esp.tracer.Color, esp.tracer.Visible = Vector2.new(vp.X, vp.Y), col, true
                esp.label.Position, esp.label.Color, esp.label.Visible = Vector2.new(vp.X, vp.Y - 20), col, true
                esp.label.Text = focusTtr < 9 and string.format("%.0fst | %.0fms", focusDist, focusTtr * 1000)
                    or string.format("%.0fst", focusDist)
            else
                esp.tracer.Visible, esp.label.Visible = false, false
            end
        end
    else
        if esp.tracer then
            esp.tracer.Visible = false
        end
        if esp.label then
            esp.label.Visible = false
        end
    end

    if cfg.espRangeRing then
        local segs = 24
        if #esp.ring == 0 then
            for i = 1, segs do
                local ok, ln = pcall(Drawing.new, "Line")
                if ok then
                    ln.Thickness, ln.Transparency, ln.Color, esp.ring[i] = 1.4, 0.75, Color3.fromRGB(115, 220, 255), ln
                end
            end
        end
        local base, rad = hrp.Position - Vector3.new(0, 2.5, 0), cfg.parryDistance
        local prevPt, prevOn
        for i = 1, #esp.ring do
            local a1, a2 = ((i - 1) / segs) * math.pi * 2, (i / segs) * math.pi * 2
            local p1, on1 = prevPt, prevOn
            if not p1 then
                p1, on1 = cam:WorldToViewportPoint(base + Vector3.new(math.cos(a1) * rad, 0, math.sin(a1) * rad))
            end
            local p2, on2 = cam:WorldToViewportPoint(base + Vector3.new(math.cos(a2) * rad, 0, math.sin(a2) * rad))
            prevPt, prevOn = p2, on2
            local ln = esp.ring[i]
            if (on1 or on2) and p1.Z > 0 and p2.Z > 0 then
                ln.From, ln.To, ln.Visible = Vector2.new(p1.X, p1.Y), Vector2.new(p2.X, p2.Y), true
            else
                ln.Visible = false
            end
        end
    else
        for i = 1, #esp.ring do
            esp.ring[i].Visible = false
        end
    end
end

local function manualPress()
    local now = os.clock()
    if pressing or now - pressAt < acSafeMinInterval then
        return false, "busy"
    end
    local ok, how = fireOsPress(false)
    if not ok then
        st.last = "press failed: " .. tostring(how)
        return false, how
    end
    pendingPress = { at = now, accepted = false, ball = nil, d0 = nil }
    st.press += 1
    logLine("manual press " .. how)
    return true, how
end

local function onFrame()
    if stopped then
        return
    end
    local now = os.clock()
    local dt = lastFrame > 0 and (now - lastFrame) or (1 / 60)
    lastFrame = now
    updateFramePad(dt, now)
    updatePing(now)
    refreshHudBindings(now)

    local hrp = root()
    refreshBillboard(hrp)

    local slotReady, slotKnown = slotState()
    st.slotReady, st.slotKnown = slotReady, slotKnown
    if slotKnown and slotReady and now > lockUntil then
        lockUntil = 0
    end

    if pendingPress and not pendingPress.accepted and now - pendingPress.at > 0.22 then
        pendingPress = nil
        st.rejected += 1
        local cd = gameCooldown()
        lockUntil = (acceptedAt > 0 and now < acceptedAt + cd) and math.max(lockUntil, acceptedAt + cd + 0.02)
            or math.max(lockUntil, now + 0.10)
        logLine("REJECTED (busy/unfocused)")
    elseif pendingPress and pendingPress.accepted and now - pendingPress.acceptedAt > gameBlockTime() + 0.25 then
        pendingPress = nil
    end

    if spamHeld and hrp and not pressing then
        local iv = math.max(kissMinInterval, (cfg.spamIntervalMs or 95) / 1000)
        if now - pressAt >= iv then
            local ok, how = fireOsPress(true)
            if ok then
                st.press += 1
                st.spam += 1
                logLine(string.format("SPAM[%s] %.0fms", how, iv * 1000))
            end
        end
    end

    local me = hrp and hrp.Position or nil
    local myVel = hrp and hrp.AssemblyLinearVelocity or Vector3.zero
    updateEnemyProximity(me, now)
    st.cooldown = math.max(0, lockUntil - now)

    local count = 0
    local bestDist, bestClosing, bestTtr, bestTargeted, bestPos = math.huge, 0, math.huge, false, nil
    local trigInst, trigBall, trigDist, trigClosing, trigTtr, trigTargeted, trigReason =
        nil, nil, math.huge, 0, math.huge, false, nil

    for inst, b in pairs(balls) do
        if not inst.Parent then
            balls[inst] = nil
        else
            count += 1
            local pos = inst.Position
            updateBallKinematics(b, pos, now, dt)

            if me then
                local rel = pos - me
                local d, relV = rel.Magnitude, b.vel - myVel
                local closing = d > 0.01 and -rel.Unit:Dot(relV) or 0
                local ballRad = math.min(inst.Size.X, inst.Size.Z) * 0.5
                local tContact = closing > 0.5 and contactTime(rel, relV, cfg.parryDistance + ballRad) or nil
                local ttr = tContact
                    or ((closing > 0.5 and d > 0) and math.max(0, (d - cfg.parryDistance) / closing) or math.huge)

                local hl = b.highlight
                if not hl or hl.Parent ~= inst then
                    hl = inst:FindFirstChildOfClass("Highlight")
                    b.highlight = hl
                end
                -- lBall sets FillTransparency=0.2 when targeting us (0.3 cyan = phasing through, 1.0 = other target)
                local targeted = hl ~= nil and hl.FillTransparency <= 0.25

                if b.kissRearmUntil and now > b.kissRearmUntil then
                    b.kissRearmUntil = nil
                end

                if targeted and not b.wasTargeted then
                    b.wasTargeted, b.tgtSince = true, now
                    if not (pendingPress and pendingPress.ball == inst) then
                        b.handled, b.away, b.scheduledAt = false, false, nil
                    end
                elseif not targeted and b.wasTargeted then
                    b.wasTargeted, b.away = false, true
                    b.handled, b.approaching, b.skipped, b.scheduledAt, b.kissRearmUntil = false, false, false, nil, nil
                end

                if b.handled then
                    if closing < -5 then
                        b.away = true
                    elseif (b.away and closing >= cfg.minClosing * 0.5 and now - b.handledAt > 0.12) or now - b.handledAt > 0.9 then
                        b.handled, b.away, b.scheduledAt = false, false, nil
                    end
                end

                if d < bestDist then
                    bestDist, bestClosing, bestTtr, bestTargeted, bestPos = d, closing, ttr, targeted, pos
                end

                local kissActive = cfg.clashSpam
                    and b.kissRearmUntil ~= nil
                    and now <= b.kissRearmUntil
                    and nearEnemyDist <= cfg.clashEnemyDist + 2
                    and d <= math.max(14, cfg.clashEnemyDist + 2)
                local validApproach = b.frames >= 2
                    and not b.stalled
                    and (kissActive or closing >= cfg.minClosing or (targeted and closing > 2))
                if not validApproach then
                    b.approaching, b.skipped, b.scheduledAt = false, false, nil
                elseif not b.handled then
                    if not b.approaching then
                        b.approaching = true
                        b.skipped = not kissActive and cfg.skipChance > 0 and math.random() < cfg.skipChance
                        b.scheduledAt = nil
                    end
                    if not b.skipped and (kissActive or not cfg.targetOnly or targeted) then
                        local speed = math.max(b.vel.Magnitude, closing)
                        local _, hiWin = computeTimingWindow(speed)
                        local dynMaxDist = speed > 150
                            and math.clamp(math.max(cfg.maxDistance, cfg.parryDistance + speed * (hiWin + 0.05)), cfg.maxDistance, 320)
                            or cfg.maxDistance
                        local reason = nil

                        if kissActive and (targeted or closing > -12) then
                            reason = "kiss"
                        elseif d <= cfg.emergencyDist and closing > 0 then
                            reason = "panic"
                        elseif
                            cfg.clashSpam
                            and targeted
                            and d <= cfg.clashDist
                            and (ttr <= hiWin + 0.02 or (d <= 14 and now <= clashActiveUntil))
                        then
                            reason = "clash"
                        elseif d <= dynMaxDist then
                            if cfg.pressMode == "Reactive" then
                                if d <= cfg.parryDistance then
                                    reason = "Reactive"
                                end
                            else
                                local lead = latency + ballInterpDelay + cfg.triggerTime + frameState.pad * 0.5
                                if ttr <= hiWin or (pos + relV * lead - me).Magnitude <= cfg.parryDistance then
                                    reason = "Predictive"
                                end
                            end
                        end

                        local isFast = reason == "kiss" or reason == "panic" or reason == "clash"
                        if reason and not isFast and cfg.minReactionMs > 0 and targeted and now - b.tgtSince < cfg.minReactionMs / 1000 then
                            reason = nil
                        end

                        if reason then
                            if not b.scheduledAt then
                                local jit = (not isFast and cfg.jitter > 0) and ((math.random() * 2 - 1) * cfg.jitter) or 0
                                b.scheduledAt = now + math.max(0, jit)
                            end
                            if now >= b.scheduledAt and d < trigDist then
                                trigInst, trigBall, trigDist, trigClosing, trigTtr, trigTargeted, trigReason =
                                    inst, b, d, closing, ttr, targeted, reason
                            end
                        else
                            b.scheduledAt = nil
                        end
                    end
                end
            end
        end
    end

    st.balls = count
    if me then
        st.dist, st.closing, st.ttr, st.targeted =
            bestDist == math.huge and 0 or bestDist, bestClosing, bestTtr == math.huge and 0 or bestTtr, bestTargeted
    else
        st.dist, st.closing, st.ttr, st.targeted = 0, 0, 0, false
    end

    espUpdate(hrp, bestPos, st.dist, bestTtr, bestTargeted)

    local slotBlocked = cfg.cooldownGuard and slotKnown and not slotReady
    st.state = (not cfg.enabled and "off")
        or (not hrp and "no character")
        or (count == 0 and "no ball")
        or (pendingPress and (pendingPress.accepted and "swinging" or "sending"))
        or ((slotBlocked or now < lockUntil) and "cooldown")
        or "armed"

    local minGap = (trigReason == "kiss" or (trigReason == "clash" and now <= kissProximityUntil))
            and kissMinInterval
        or acSafeMinInterval
    if
        cfg.enabled
        and hrp
        and trigBall
        and not pressing
        and not pendingPress
        and not slotBlocked
        and now >= lockUntil
        and now - pressAt >= minGap
    then
        local fast = trigReason == "kiss" or trigReason == "panic" or trigReason == "clash"
        local ok, how = fireOsPress(fast)
        if ok then
            pendingPress = { at = now, accepted = false, ball = trigInst, d0 = trigDist }
            trigBall.handled, trigBall.handledAt, trigBall.away, trigBall.scheduledAt, trigBall.kissRearmUntil =
                true, now, false, nil, nil
            st.press += 1
            if trigReason == "clash" or trigReason == "kiss" then
                st.clash += 1
            end
            logLine(
                string.format(
                    "PRESS[%s/%s] d=%.0f v=%.0f ttr=%.2f tgt=%s",
                    trigReason,
                    how,
                    trigDist,
                    trigClosing,
                    trigTtr == math.huge and 0 or trigTtr,
                    tostring(trigTargeted)
                )
            )
        else
            lockUntil = math.max(lockUntil, now + 0.15)
            st.last = "press failed: " .. tostring(how)
        end
    end
end

-- Death Ball scrambles Part.CFrame before RenderStepped and restores the real CFrame at the end of RenderStepped;
-- deferring runs immediately after all RenderStepped callbacks finish, reading the true unspoofed position every frame.
env.DBAP_CONN = RunService.RenderStepped:Connect(function()
    task.defer(onFrame)
end)

local presets = {
    OP = { parryDistance = 10.5, ttrLo = 0.03, ttrHi = 0.10, triggerTime = 0.02, minClosing = 6, emergencyDist = 8, clashSpam = true, clashDist = 24, clashEnemyDist = 14, jitter = 0, minReactionMs = 0, skipChance = 0 },
    Safe = { parryDistance = 9.5, ttrLo = 0.04, ttrHi = 0.07, triggerTime = 0.015, minClosing = 10, emergencyDist = 6, clashSpam = false, jitter = 0, minReactionMs = 0, skipChance = 0 },
    Balanced = { parryDistance = 10, ttrLo = 0.03, ttrHi = 0.09, triggerTime = 0.02, minClosing = 8, emergencyDist = 7, clashSpam = false, jitter = 0.006, minReactionMs = 0, skipChance = 0 },
    Human = { parryDistance = 9.5, ttrLo = 0.04, ttrHi = 0.08, triggerTime = 0.02, minClosing = 8, emergencyDist = 6, clashSpam = false, jitter = 0.018, minReactionMs = 100, skipChance = 0.03 },
    Clash = { parryDistance = 10.5, ttrLo = 0.03, ttrHi = 0.10, triggerTime = 0.02, minClosing = 6, emergencyDist = 8, clashSpam = true, clashDist = 26, clashEnemyDist = 16, jitter = 0, minReactionMs = 0, skipChance = 0 },
    ["High Ping"] = { parryDistance = 12, ttrLo = 0.04, ttrHi = 0.15, triggerTime = 0.04, renderLag = 0.08, minClosing = 6, emergencyDist = 9, jitter = 0, minReactionMs = 0, skipChance = 0 },
}

local function applyPreset(name)
    local p = presets[name]
    if not p then
        return false
    end
    for k, v in pairs(p) do
        cfg[k] = v
    end
    st.last = "preset " .. name
    return true
end

local api = {
    version = version,
    build = build,
    cfg = cfg,
    st = st,
    log = log,
    clearLog = clearLog,
    saveConfig = saveConfigFile,
    resetConfig = resetConfigDefaults,
    press = manualPress,
    logLine = logLine,
    presets = presets,
    applyPreset = applyPreset,
    debug = {
        gameCooldown = gameCooldown,
        gameBlockTime = gameBlockTime,
        latency = function()
            return latency
        end,
        inputMode = resolveInputMode,
        deflectVk = function()
            return deflectVk, deflectBindIsMouse
        end,
        slotState = slotState,
        balls = function()
            return balls
        end,
    },
}

function api.unload(fromUi)
    if stopped then
        return
    end
    stopped = true
    if pressing then
        releaseBlockKey()
        pressing = false
    end
    closeExtWs()
    espClear()
    clearHudConns()
    safeDisconnect(bb.conn)
    bb.conn = nil
    safeDisconnect(env.DBAP_CONN)
    env.DBAP_CONN = nil
    for _, c in ipairs(conns) do
        safeDisconnect(c)
    end
    table.clear(conns)
    table.clear(balls)
    if not fromUi and api.removeUI then
        pcall(api.removeUI)
    end
    if env.DBAP == api then
        env.DBAP = nil
    end
end

env.DBAP = api
if headless then
    return api
end

local guiLib = env.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local okB, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
    end)
    if okB and type(body) == "string" then
        local chunk = loadstring(body, "=nsmw-gui")
        local okU, mod = chunk and pcall(chunk)
        if okU and type(mod) == "table" then
            guiLib = mod
        end
    end
end
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    warn("[nsmw/deathball] ui/lib.luau unavailable - autoparry keeps running headless.")
    return api
end
env.NSMW_GUI = guiLib

if env.DBAP_WINDOW then
    pcall(env.DBAP_WINDOW.unload, env.DBAP_WINDOW)
end

local ui = guiLib.new({
    title = "NSMW  ·  Death Ball",
    config_path = "NSMW_UI/deathball_ui.json",
    on_unload = function()
        api.unload(true)
    end,
})
-- Snapshot cfg before ui:unload flips toggle callbacks off so reloads preserve settings.
do
    local origUnload = ui.unload
    if type(origUnload) == "function" then
        ui.unload = function(self, ...)
            local snap = table.clone(cfg)
            local ok, err = pcall(origUnload, self, ...)
            for k in pairs(cfg) do
                cfg[k] = nil
            end
            for k, v in pairs(snap) do
                cfg[k] = v
            end
            pcall(saveConfigFile)
            if not ok then
                error(err)
            end
        end
    end
end
env.DBAP_WINDOW = ui
api.window = ui
api.removeUI = function()
    if ui and ui.unload then
        pcall(ui.unload, ui)
    end
    ui = nil
end

local uiMap, controls, refreshers = {}, {}, {}
local function toast(msg)
    if msg and msg ~= "" and ui then
        ui:notify({ title = "Death Ball", text = tostring(msg), duration = 2.2 })
    end
end

local function addToggle(g, key, title, onChange)
    uiMap[key] = g:create_toggle({
        title = title,
        default = cfg[key],
        callback = function(v)
            cfg[key] = v
            if onChange then
                onChange(v)
            end
        end,
    })
end

local function addSlider(g, uiKey, cfgKey, title, min, max, opts)
    local scale = opts and opts.scale or 1
    local spec = {
        title = title,
        minimum = min,
        maximum = max,
        default = cfg[cfgKey] * scale,
        increment = opts and opts.inc or nil,
        rounding = not (opts and opts.inc),
        suffix = opts and opts.suffix or nil,
        callback = function(v)
            cfg[cfgKey] = opts and opts.clampMin and math.max(opts.clampMin, v / scale) or (v / scale)
        end,
    }
    uiMap[uiKey] = g:create_slider(spec)
end

local function repaint(presetName)
    local map = {
        preset = presetName or "Custom",
        triggerTimeMs = cfg.triggerTime * 1000,
        jitterMs = cfg.jitter * 1000,
        skipPct = cfg.skipChance * 100,
        manualSpamKey = cfg.manualSpamKey.Name,
    }
    for k, w in pairs(uiMap) do
        local v = map[k]
        if v == nil then
            v = cfg[k]
        end
        if v ~= nil and w.set_value then
            pcall(w.set_value, w, v, true)
        end
    end
end
api.repaint = repaint

local function buildParryTab()
    local tab = ui:create_tab("Parry", "file:combat", "COMBAT")
    local gParry = tab:create_group("Auto Parry", "left")
    addToggle(gParry, "enabled", "Enable Auto Parry", function(v)
        st.last = "autoparry " .. (v and "on" or "off")
    end)
    uiMap.pressMode = gParry:create_dropdown({
        title = "Press Mode",
        options = pressModes,
        default = cfg.pressMode,
        callback = function(v)
            if table.find(pressModes, v) then
                cfg.pressMode = v
            end
        end,
    })
    uiMap.parryInput = gParry:create_dropdown({
        title = "Parry Input (OS)",
        options = parryInputs,
        default = cfg.parryInput,
        callback = function(v)
            if table.find(parryInputs, v) then
                cfg.parryInput = v
                if v == "External Keypress" or v == "External Mouse" then
                    ensureExtWs()
                end
            end
        end,
    })
    addToggle(gParry, "targetOnly", "Target Highlight Only")
    addToggle(gParry, "cooldownGuard", "HUD Cooldown Guard")
    addSlider(gParry, "parryDistance", "parryDistance", "Parry Distance", 4, 30, { inc = 0.5, suffix = " st" })
    addSlider(gParry, "triggerTimeMs", "triggerTime", "Lead Time", 0, 250, { scale = 1000, suffix = " ms" })
    addSlider(gParry, "minClosing", "minClosing", "Min Closing Speed", 0, 80)
    addSlider(gParry, "emergencyDist", "emergencyDist", "Point-blank Distance", 2, 15, { inc = 0.5, suffix = " st" })
    addSlider(gParry, "maxDistance", "maxDistance", "Max Trigger Distance", 40, 200, { suffix = " st" })
    addSlider(gParry, "cooldownOverrideMs", "cooldownOverrideMs", "Cooldown Override (0 = game)", 0, 3000, { suffix = " ms" })

    local gPreset = tab:create_group("Preset", "right")
    uiMap.preset = gPreset:create_dropdown({
        title = "Apply Preset",
        options = { "Custom", "OP", "Safe", "Balanced", "Human", "Clash", "High Ping" },
        default = "Custom",
        callback = function(v)
            if v ~= "Custom" and applyPreset(v) then
                repaint(v)
                toast("Preset: " .. v)
            end
        end,
    })
    gPreset:create_label({
        title = "Profiles",
        text = "OP: widest window + clash\nSafe: tighter range, no clash\nBalanced: default with light jitter\nHuman: 100ms floor + 3% skip\nClash: aggressive close duels\nHigh Ping: extra lead for 150ms+",
    })

    local gNet = tab:create_group("Network", "right")
    addSlider(gNet, "pingOverride", "pingOverride", "Ping Override (0 = auto)", 0, 300, { suffix = " ms" })
    local lblNet = gNet:create_label({ title = "Latency", text = "ping -" })
    refreshers[#refreshers + 1] = function()
        local lo, hi = computeTimingWindow(math.max(60, st.closing))
        lblNet:set_text(
            string.format(
                "ping %.0fms  jit +%.0fms  spike +%.0fms  fps %.0f\neff %.0fms  win %.3f-%.3fs  key %s (%s)",
                st.ping,
                pingJitterSec * 1000,
                pingState.spikeSec * 1000,
                1 / math.max(0.001, frameState.ewma),
                latency * 1000,
                lo,
                hi,
                st.deflectKey,
                resolveInputMode()
            )
        )
    end

    local gHuman = tab:create_group("Humanize", "right")
    addSlider(gHuman, "minReactionMs", "minReactionMs", "Min Reaction", 0, 400, { suffix = " ms" })
    addSlider(gHuman, "jitterMs", "jitter", "Timing Jitter", 0, 50, { scale = 1000, suffix = " ms" })
    addSlider(gHuman, "skipPct", "skipChance", "Skip Chance", 0, 20, { scale = 100, suffix = "%" })
end

local function buildClashVisualTab()
    local tab = ui:create_tab("Clash & Visuals", "file:flame", "COMBAT")
    local gClash = tab:create_group("Clash & Manual Spam", "left")
    addToggle(gClash, "clashSpam", "Close-Range & Kiss Clash")
    addSlider(gClash, "clashDist", "clashDist", "Clash Distance", 10, 40, { suffix = " st" })
    addSlider(gClash, "clashEnemyDist", "clashEnemyDist", "Kiss Enemy Distance", 6, 24, { suffix = " st" })
    uiMap.manualSpamKey = gClash:create_dropdown({
        title = "Manual Spam Key (Hold)",
        options = spamKeyNames,
        default = cfg.manualSpamKey.Name,
        callback = function(v)
            cfg.manualSpamKey = Enum.KeyCode[v] or Enum.KeyCode.X
        end,
    })
    addSlider(gClash, "spamIntervalMs", "spamIntervalMs", "Spam Interval (>=70ms)", 70, 300, { clampMin = 70, suffix = " ms" })

    local gVis = tab:create_group("Visuals (Client-Side)", "right")
    addToggle(gVis, "espBalls", "Ball Tracer + TTR")
    addToggle(gVis, "espRangeRing", "Parry Range Ring")

    local gCfg = tab:create_group("Config", "right")
    local function bindBtn(key, title, btnText, fn)
        controls[key] = fn
        gCfg:create_button({ title = title, button_text = btnText, callback = fn })
    end
    bindBtn("testPress", "Test OS Press (swing now)", "Swing", function()
        local ok, how = manualPress()
        if not ok then
            logLine("manual press failed: " .. tostring(how))
            toast("Press failed: " .. tostring(how))
        end
    end)
    bindBtn("saveConfig", "Save Config", "Save", function()
        local _, msg = saveConfigFile()
        logLine(msg)
        toast(msg)
    end)
    bindBtn("resetConfig", "Reset to Defaults", "Reset", function()
        local _, msg = resetConfigDefaults()
        repaint("Balanced")
        logLine(msg)
        toast(msg)
    end)
end

local function buildLiveTab()
    local tab = ui:create_tab("Live", "file:chart", "SYSTEM")
    local gLive = tab:create_group("Live Readout", "left")
    local lblStatus = gLive:create_label({ title = "State", text = "state idle" })
    local lblBall = gLive:create_label({ title = "Ball", text = "nearest -" })
    local lblStats = gLive:create_label({ title = "Stats", text = "press 0 | deflect 0 | fail 0" })
    controls.resetStats = function()
        st.press, st.deflect, st.fail, st.rejected, st.clash, st.spam = 0, 0, 0, 0, 0, 0
        clearLog()
        toast("Stats & log reset")
    end
    gLive:create_button({ title = "Reset Stats & Log", button_text = "Reset", callback = controls.resetStats })

    local gLog = tab:create_group("Event Log", "right")
    local lblLog = gLog:create_label({ title = "Recent Events", text = "-" })

    refreshers[#refreshers + 1] = function()
        lblStatus:set_text(
            string.format(
                "%s | balls %d | cd %.2fs | slot %s\ninput %s (%s) | ext %s",
                st.state,
                st.balls,
                st.cooldown,
                st.slotKnown and (st.slotReady and "ready" or "cd") or "?",
                resolveInputMode(),
                st.deflectKey,
                st.extConnected and "online" or "off"
            )
        )
        lblBall:set_text(
            string.format(
                "%.1f st | enemy %.0f st | v %.0f | ttr %.2fs | tgt %s",
                st.dist,
                st.enemyDist,
                st.closing,
                st.ttr,
                st.targeted and "yes" or "no"
            )
        )
        lblStats:set_text(
            string.format(
                "press %d | deflect %d | fail %d | rej %d | clash %d",
                st.press,
                st.deflect,
                st.fail,
                st.rejected,
                st.clash
            )
        )
        local tail, first = {}, math.max(1, #log - 9)
        for i = first, #log do
            tail[#tail + 1] = log[i]
        end
        lblLog:set_text(#tail > 0 and table.concat(tail, "\n") or "-")
    end
end

buildParryTab()
buildClashVisualTab()
buildLiveTab()

ui:create_settings({
    version = version .. " " .. build,
    description = "Pure OS-input auto parry (Keypress / Mouse / External SendInput) with passive HUD cooldown & deflect detection.",
    notes = "Zero remote calls, zero Actions/Inputs requires. Run tools\\os_input_helper.ps1 for External OS mode. DWYOR.",
})

task.spawn(function()
    while not stopped and ui and not ui._unloaded do
        task.wait(0.25)
        for i = 1, #refreshers do
            pcall(refreshers[i])
        end
    end
end)

api.ui = uiMap
api.controls = controls

print("[nsmw/deathball] hub ready " .. version .. " " .. build)
return api
