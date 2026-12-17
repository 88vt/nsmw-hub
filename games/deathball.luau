-- NSMW · Death Ball
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local lp = Players.LocalPlayer
local G = getgenv()

local HEADLESS = G.DBAP_HEADLESS == true

local DEFAULTS = {
    enabled = true,
    pressMode = "Predictive",
    inputPath = "Input",
    targetOnly = false,
    triggerDistance = 12,
    triggerTime = 0.05,
    minClosing = 8,
    emergencyDist = 6,
    maxDistance = 120,
    cooldownOverrideMs = 0,
    jitter = 0.006,
    minReactionMs = 0,
    skipChance = 0.0,
    logSize = 200,
}

local CFG_FILE = "nsmw_deathball.luau"

local function loadConfigFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then return nil end
    local ok, src = pcall(readfile, CFG_FILE)
    if not ok or type(src) ~= "string" or src == "" then return nil end
    local fn = loadstring(src)
    if not fn then return nil end
    local ok2, t = pcall(fn)
    if ok2 and type(t) == "table" then return t end
    return nil
end

local C = G.DBAP_CFG
if type(C) ~= "table" then
    C = {}
    G.DBAP_CFG = C
    local saved = loadConfigFile()
    if saved then
        for k, v in pairs(saved) do
            if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
                C[k] = v
            end
        end
    end
end
for k, v in pairs(DEFAULTS) do
    if C[k] == nil then C[k] = v end
end

local function saveConfigFile()
    if type(writefile) ~= "function" then return false, "writefile unavailable" end
    local lines = { "return {" }
    local keys = {}
    for k in pairs(DEFAULTS) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = C[k]
        if type(v) == "boolean" then
            lines[#lines + 1] = string.format("  %s = %s,", k, v and "true" or "false")
        elseif type(v) == "number" then
            lines[#lines + 1] = string.format("  %s = %s,", k, tostring(v))
        elseif type(v) == "string" then
            lines[#lines + 1] = string.format("  %s = %q,", k, v)
        end
    end
    lines[#lines + 1] = "}"
    local ok, err = pcall(writefile, CFG_FILE, table.concat(lines, "\n") .. "\n")
    return ok, ok and "config saved" or tostring(err)
end

local function resetConfigDefaults()
    for k, v in pairs(DEFAULTS) do C[k] = v end
    if type(delfile) == "function" then pcall(delfile, CFG_FILE) end
    return true, "defaults restored"
end

local ST = {
    press = 0, deflect = 0, fail = 0, rejected = 0,
    ping = 0, cooldown = 0, balls = 0,
    dist = 0, closing = 0, ttr = 0, targeted = false,
    state = "idle", last = "-",
}

local LOG = G.DBAP_LOG or {}
G.DBAP_LOG = LOG
local function L(s)
    LOG[#LOG + 1] = string.format("%.2f %s", os.clock() % 10000, s)
    local cap = math.clamp(math.floor(C.logSize or 200), 20, 500)
    while #LOG > cap do table.remove(LOG, 1) end
    ST.last = s
end
local function clearLog()
    table.clear(LOG)
    ST.last = "-"
end

local CONNS = {}
local function track(conn)
    if conn then CONNS[#CONNS + 1] = conn end
    return conn
end

local OLD = G.DBAP
if OLD and type(OLD.unload) == "function" then pcall(OLD.unload) end
if G.DBAP_CONN then
    pcall(function() G.DBAP_CONN:Disconnect() end)
    G.DBAP_CONN = nil
end

local Inputs, Actions, RoundSettings
local function getInputSignal()
    if not Inputs then pcall(function() Inputs = require(ReplicatedFirst.Core.Inputs) end) end
    local reg = Inputs and Inputs.Deflect
    local inp = reg and reg.Input
    return inp and inp.Pressed
end
local function getActions()
    if not Actions then pcall(function() Actions = require(ReplicatedStorage.Actions) end) end
    return Actions
end
local function getRoundSettings()
    if not RoundSettings then pcall(function() RoundSettings = require(ReplicatedStorage.RoundSettings) end) end
    return RoundSettings
end
local function gameCooldown()
    if C.cooldownOverrideMs and C.cooldownOverrideMs > 0 then
        return C.cooldownOverrideMs / 1000
    end
    local rs = getRoundSettings()
    local ok, v = pcall(function() return rs.BallDeflectCooldown:Get() end)
    if ok and type(v) == "number" and v > 0 then return v end
    return 1.3
end
local function gameBlockTime()
    local rs = getRoundSettings()
    local ok, v = pcall(function() return rs.BallDeflectBlockTime:Get() end)
    if ok and type(v) == "number" and v > 0 then return v end
    return 0.7
end

local function fireInput()
    local sig = getInputSignal()
    if sig and type(sig.Fire) == "function" then
        local ok = pcall(function() sig:Fire() end)
        if ok then return true, "Input" end
    end
    return false, "no input"
end
local function fireAction()
    local acts = getActions()
    local act = acts and acts.USE_DEFLECT
    if act and type(act.Fire) == "function" then
        local ok = pcall(function() act:Fire(1, 2, 3, 4) end)
        if ok then return true, "Action" end
    end
    return false, "no action"
end
local function firePress()
    if C.inputPath == "Action" then
        local ok, how = fireAction()
        if ok then return ok, how end
        return fireInput()
    end
    local ok, how = fireInput()
    if ok then return ok, how end
    return fireAction()
end

local pendingPress = nil
local localLockedUntil = 0
local lastAttemptAt = 0
local acceptedAt = 0
local lastFrame = 0
local pingMs = 0
local latency = 0.036
local pingSamples = {}

local function onReady(now)
    acceptedAt = now
    localLockedUntil = math.max(localLockedUntil, now + gameCooldown())
    if pendingPress and not pendingPress.accepted then
        pendingPress.accepted = true
        pendingPress.acceptedAt = now
        ST.last = "swing accepted"
        L("READY accepted")
    elseif not pendingPress then
        L("READY external")
    end
end

local function onResult(flag, now)
    local success = not flag
    if success then
        ST.deflect = ST.deflect + 1
        localLockedUntil = now + 0.10
        local dt = pendingPress and (now - pendingPress.at) or 0
        ST.last = string.format("deflect ok %.0fms", dt * 1000)
        L(string.format("RESULT ok dt=%.0fms", dt * 1000))
        for _, b in pairs(G.__DBAP_BALLS or {}) do
            b.approaching = false
            b.skipped = false
            b.scheduledAt = nil
        end
    else
        ST.fail = ST.fail + 1
        local cd = gameCooldown()
        local base = acceptedAt > 0 and acceptedAt or now
        localLockedUntil = math.max(localLockedUntil, base + cd + 0.02)
        ST.last = "deflect fail"
        L(string.format("RESULT fail lock=%.2fs", math.max(0, localLockedUntil - now)))
    end
    pendingPress = nil
end

local function manualPress()
    local now = os.clock()
    if pendingPress then return false, "busy" end
    pendingPress = { at = now, accepted = false }
    lastAttemptAt = now
    local ok, how = firePress()
    if not ok then
        pendingPress = nil
        localLockedUntil = now + 0.1
        ST.last = "press failed: " .. tostring(how)
        return false, how
    end
    ST.press = ST.press + 1
    ST.last = "manual press " .. how
    L(ST.last)
    return true, how
end

do
    local acts = getActions()
    if acts then
        if acts.DEFLECT_READY then
            pcall(function()
                track(acts.DEFLECT_READY:Connect(function() onReady(os.clock()) end))
            end)
        end
        if acts.DEFLECT_RESULT then
            pcall(function()
                track(acts.DEFLECT_RESULT:Connect(function(flag) onResult(flag, os.clock()) end))
            end)
        end
    end
end

local balls = {}
G.__DBAP_BALLS = balls

local function isBallPart(inst)
    return inst:IsA("BasePart")
        and inst.Name == "Part"
        and inst:FindFirstChildOfClass("Highlight") ~= nil
        and (inst:FindFirstChild("DeflectParticles") ~= nil or inst:FindFirstChild("Trail") ~= nil)
end
local function addBall(inst)
    if balls[inst] then return end
    balls[inst] = {
        pos = inst.Position,
        vel = Vector3.zero,
        approaching = false,
        skipped = false,
        scheduledAt = nil,
    }
end
for _, inst in ipairs(workspace:GetChildren()) do
    if isBallPart(inst) then addBall(inst) end
end
track(workspace.ChildAdded:Connect(function(inst)
    if isBallPart(inst) then addBall(inst) end
end))
track(workspace.ChildRemoved:Connect(function(inst)
    balls[inst] = nil
end))

local function root()
    local ch = lp.Character
    if not ch or not ch.Parent then return nil end
    local hrp = ch:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then return nil end
    return hrp
end

local function ballTargeted(inst)
    local hl = inst:FindFirstChildOfClass("Highlight")
    if not hl then return false end
    return hl.FillTransparency <= 0.25
end

local function updatePing(now)
    if now - (ST._pingAt or 0) < 0.5 then return end
    ST._pingAt = now
    local ok, p = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(p) == "number" and p > 0 then
        pingSamples[#pingSamples + 1] = p
        if #pingSamples > 10 then table.remove(pingSamples, 1) end
        local s = table.clone(pingSamples)
        table.sort(s)
        pingMs = s[math.clamp(math.ceil(#s * 0.75), 1, #s)] or p
    end
    ST.ping = pingMs
    latency = math.clamp(pingMs * 0.001, 0.012, 0.40)
end

local function onFrame()
    local now = os.clock()
    local dt = lastFrame > 0 and (now - lastFrame) or 0
    lastFrame = now
    updatePing(now)

    if pendingPress and not pendingPress.accepted and now - pendingPress.at > 0.2 then
        pendingPress = nil
        ST.rejected = ST.rejected + 1
        if acceptedAt > 0 and now < acceptedAt + gameCooldown() then
            localLockedUntil = math.max(localLockedUntil, acceptedAt + gameCooldown() + 0.02)
        else
            localLockedUntil = math.max(localLockedUntil, now + 0.1)
        end
        ST.last = "press rejected"
        L("REJECTED (sword busy)")
    end
    if pendingPress and pendingPress.accepted
        and (now >= localLockedUntil + 0.05
            or now - pendingPress.acceptedAt > gameCooldown() + gameBlockTime() + 0.5) then
        pendingPress = nil
    end

    local hrp = root()
    local me = hrp and hrp.Position or nil
    ST.cooldown = math.max(0, localLockedUntil - now)

    local count = 0
    local bestDist, bestClosing, bestTtr, bestTargeted = math.huge, 0, math.huge, false
    local triggerBall, triggerInfo = nil, nil

    for inst, b in pairs(balls) do
        if not inst.Parent then
            balls[inst] = nil
        else
            count = count + 1
            local pos = inst.Position
            if dt > 0 and dt < 0.5 then
                local rawVel = (pos - b.pos) / dt
                if rawVel.Magnitude > 600 then
                    rawVel = Vector3.zero
                    b.approaching = false
                    b.skipped = false
                    b.scheduledAt = nil
                end
                local alpha = 1 - math.exp(-dt / 0.04)
                b.vel = b.vel:Lerp(rawVel, alpha)
                if b.vel.Magnitude < 0.5 then b.vel = Vector3.zero end
            end
            b.pos = pos

            if me then
                local rel = pos - me
                local d = rel.Magnitude
                local closing = 0
                if d > 0.01 then closing = -rel.Unit:Dot(b.vel) end
                local ttr = (closing > 0.5 and d > 0) and (d / closing) or math.huge
                local targeted = ballTargeted(inst)
                if d < bestDist then
                    bestDist, bestClosing, bestTtr, bestTargeted = d, closing, ttr, targeted
                end

                local approaching = closing >= C.minClosing or (targeted and closing > 1)
                if not approaching then
                    b.approaching = false
                    b.skipped = false
                    b.scheduledAt = nil
                else
                    if not b.approaching then
                        b.approaching = true
                        b.skipped = C.skipChance > 0 and math.random() < C.skipChance
                        b.scheduledAt = nil
                    end
                    if not b.skipped then
                        local lead = latency + C.triggerTime + 0.048
                        local ppos = pos + b.vel * lead
                        local pd = (ppos - me).Magnitude
                        local fireNow
                        if C.pressMode == "Reactive" then
                            fireNow = d <= C.triggerDistance
                        else
                            fireNow = pd <= C.triggerDistance
                                or (d <= C.emergencyDist and closing > 0)
                        end
                        if d > C.maxDistance and d > C.emergencyDist then fireNow = false end
                        if C.targetOnly and not targeted then fireNow = false end
                        if fireNow then
                            if not b.scheduledAt then
                                local jitter = C.jitter > 0 and ((math.random() * 2 - 1) * C.jitter) or 0
                                local delay = math.max(0, C.minReactionMs / 1000 + jitter)
                                b.scheduledAt = now + delay
                            end
                            if now >= b.scheduledAt then
                                if not triggerInfo or d < triggerInfo.d then
                                    triggerBall = b
                                    triggerInfo = { d = d, closing = closing, ttr = ttr, targeted = targeted }
                                end
                            end
                        else
                            b.scheduledAt = nil
                        end
                    end
                end
            end
        end
    end

    ST.balls = count
    if me then
        ST.dist = bestDist == math.huge and 0 or bestDist
        ST.closing = bestClosing
        ST.ttr = bestTtr == math.huge and 0 or bestTtr
        ST.targeted = bestTargeted
    else
        ST.dist, ST.closing, ST.ttr, ST.targeted = 0, 0, 0, false
    end

    if not C.enabled then
        ST.state = "off"
    elseif not hrp then
        ST.state = "no character"
    elseif count == 0 then
        ST.state = "no ball"
    elseif pendingPress then
        ST.state = pendingPress.accepted and "swinging" or "sending"
    elseif now < localLockedUntil then
        ST.state = "cooldown"
    else
        ST.state = "armed"
    end

    if C.enabled and hrp and triggerBall and triggerInfo and not pendingPress
        and now >= localLockedUntil and now - lastAttemptAt >= 0.12 then
        lastAttemptAt = now
        pendingPress = { at = now, accepted = false }
        local ok, how = firePress()
        if ok then
            ST.press = ST.press + 1
            triggerBall.scheduledAt = nil
            ST.last = string.format("press %s d=%.0f ttr=%.2f", how, triggerInfo.d, triggerInfo.ttr)
            L(string.format("PRESS[%s] d=%.0f closing=%.0f ttr=%.2f tgt=%s",
                how, triggerInfo.d, triggerInfo.closing, triggerInfo.ttr, tostring(triggerInfo.targeted)))
        else
            pendingPress = nil
            localLockedUntil = now + 0.15
            ST.last = "press failed: " .. tostring(how)
            L(ST.last)
        end
    end
end

G.DBAP_CONN = RunService.RenderStepped:Connect(onFrame)

local api = {
    version = "v1",
    build = "r1",
    cfg = C,
    st = ST,
    log = LOG,
    clearLog = clearLog,
    saveConfig = saveConfigFile,
    resetConfig = resetConfigDefaults,
    press = manualPress,
    firePress = firePress,
    logLine = L,
    debug = {
        gameCooldown = gameCooldown,
        gameBlockTime = gameBlockTime,
        latency = function() return latency end,
        balls = function() return balls end,
        inputSignal = function() return getInputSignal() end,
    },
}

function api.unload()
    ST._stopped = true
    if G.DBAP_CONN then
        pcall(function() G.DBAP_CONN:Disconnect() end)
        G.DBAP_CONN = nil
    end
    for _, c in ipairs(CONNS) do pcall(function() c:Disconnect() end) end
    table.clear(CONNS)
    if api.removeUI then pcall(api.removeUI) end
    if G.DBAP == api then G.DBAP = nil end
end

G.DBAP = api

if HEADLESS then return api end

local IURL = "https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua"
local IURL2 = "https://github.com/RiseBlox/Depthso-Roblox-ImGui/raw/main/ImGui.lua"

local function fetchImGui()
    for _, url in ipairs({ IURL, IURL2 }) do
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and type(body) == "string" and #body > 2000 then
            local chunk = loadstring(body)
            if chunk then
                local ok2, lib = pcall(chunk)
                if ok2 and type(lib) == "table" then return lib end
            end
        end
    end
    return nil
end

local ImGui = G.ImGui
if type(ImGui) ~= "table" then ImGui = fetchImGui() end
if type(ImGui) ~= "table" then
    warn("[nsmw] could not load the ImGui library - autoparry keeps running headless.")
    return api
end
G.ImGui = ImGui

local UI = G.NSMW_UI
if type(UI) ~= "table" then
    local okB, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okB and type(body) == "string" then
        local chunk = loadstring(body)
        if chunk then
            local okU, u = pcall(chunk)
            if okU and type(u) == "table" then UI = u end
        end
    end
end
if type(UI) ~= "table" then
    warn("[nsmw] ui/init.luau unavailable - autoparry keeps running headless.")
    return api
end
G.NSMW_UI = UI

if G.DBAP_WINDOW then pcall(function() G.DBAP_WINDOW:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end

pcall(function()
    local pg = lp:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
    if pg and ImGui.ScreenGui.Parent ~= pg then ImGui.ScreenGui.Parent = pg end
end)

local Window, Layout = UI.window(ImGui, {
    game = "Death Ball",
    width = 620,
    height = 540,
})
G.DBAP_WINDOW = Window
api.window = Window
api.removeUI = function() pcall(function() Window:Remove() end) end

local T = {
    Parry = Window:CreateTab({ Name = "Parry" }),
    Live = Window:CreateTab({ Name = "Live" }),
    About = Window:CreateTab({ Name = "About" }),
}

local S = { ui = {}, controls = {} }

UI.tabs(Window, {
    { name = "Parry", tab = T.Parry },
    { name = "Live", tab = T.Live },
    { name = "About", tab = T.About },
}, Layout)

local BUILDING = true

local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

local function textLabel(parent, initial)
    local instance
    local lbl = parent:Label({
        Text = tostring(initial or ""),
        NewInstanceCallback = function(label) instance = label end,
    })
    local set = function(text)
        pcall(function() (instance or lbl).Text = tostring(text) end)
    end
    return lbl, set
end

local function chk(parent, key, cfg)
    local cb = cfg.Callback
    if cb then
        cfg.Callback = function(_, v)
            if BUILDING then return end
            return cb(_, v)
        end
    end
    local w = parent:Checkbox(cfg)
    S.ui[key] = w
    return w
end

local function sld(parent, key, cfg)
    cfg.MinValue = cfg.MinValue or 0
    cfg.MaxValue = cfg.MaxValue or 1
    cfg.Format = cfg.Format or "%.2f"
    local cb = cfg.Callback
    cfg.Callback = function(_, v)
        if BUILDING then return end
        return cb(_, v)
    end
    local w = parent:Slider(cfg)
    S.ui[key] = w
    return w
end

local function cmb(parent, key, cfg)
    local cb = cfg.Callback
    cfg.Callback = function(_, v)
        if BUILDING then return end
        return cb(_, v)
    end
    local w = parent:Combo(cfg)
    S.ui[key] = w
    return w
end

local function btn(parent, key, cfg)
    local cb = cfg.Callback
    cfg.Callback = function(...)
        if BUILDING then return end
        return cb(...)
    end
    local w = parent:Button(cfg)
    S.controls[key] = function() return cb() end
    return w
end

local PRESETS = {
    OP = { triggerDistance = 14, triggerTime = 0.04, minClosing = 6, emergencyDist = 8,
        jitter = 0.0, minReactionMs = 0, skipChance = 0.0, cooldownOverrideMs = 0 },
    Safe = { triggerDistance = 10, triggerTime = 0.03, minClosing = 10, emergencyDist = 5,
        jitter = 0.0, minReactionMs = 0, skipChance = 0.0, cooldownOverrideMs = 0 },
    Balanced = { triggerDistance = 12, triggerTime = 0.05, minClosing = 8, emergencyDist = 6,
        jitter = 0.006, minReactionMs = 0, skipChance = 0.0, cooldownOverrideMs = 0 },
    Human = { triggerDistance = 10, triggerTime = 0.04, minClosing = 8, emergencyDist = 5,
        jitter = 0.015, minReactionMs = 90, skipChance = 0.02, cooldownOverrideMs = 0 },
}

local function applyPreset(name)
    local p = PRESETS[name]
    if not p then return false end
    for k, v in pairs(p) do C[k] = v end
    ST.last = "preset " .. name
    return true
end

local function repaint(presetName)
    local map = {
        triggerDistance = C.triggerDistance,
        triggerTimeMs = C.triggerTime * 1000,
        minClosing = C.minClosing,
        emergencyDist = C.emergencyDist,
        maxDistance = C.maxDistance,
        cooldownOverrideMs = C.cooldownOverrideMs,
        minReactionMs = C.minReactionMs,
        jitterMs = C.jitter * 1000,
        skipPct = C.skipChance * 100,
    }
    for k, v in pairs(map) do
        local w = S.ui[k]
        if w and w.SetValue then pcall(function() w:SetValue(v) end) end
    end
    local combo = S.ui.preset
    if combo and combo.SetValue then pcall(function() combo:SetValue(presetName or "Custom") end) end
end
api.repaint = repaint

T.Parry:Separator({ Text = "NSMW  ·  Death Ball" })
textLabel(T.Parry, "Default path fires the game's own Deflect input (Inputs.Deflect.Input.Pressed).\nTiming uses the ball's live position and velocity, plus the game's cooldown and result events.")

local p1 = section(T.Parry, "Auto Parry", true)

chk(p1, "enabled", {
    Label = "Enable Auto Parry",
    Value = C.enabled,
    Callback = function(_, v)
        C.enabled = v
        ST.last = "autoparry " .. (v and "on" or "off")
    end,
})

cmb(p1, "pressMode", {
    Label = "Press Mode",
    Items = { "Predictive", "Reactive" },
    Selected = C.pressMode,
    NoAnimation = true,
    Callback = function(_, v)
        if v == "Predictive" or v == "Reactive" then C.pressMode = v end
    end,
})

cmb(p1, "inputPath", {
    Label = "Input Path",
    Items = { "Input", "Action" },
    Selected = C.inputPath,
    NoAnimation = true,
    Callback = function(_, v)
        if v == "Input" or v == "Action" then C.inputPath = v end
    end,
})

chk(p1, "targetOnly", {
    Label = "Only When Highlight Targets Me",
    Value = C.targetOnly,
    Callback = function(_, v) C.targetOnly = v end,
})

sld(p1, "triggerDistance", {
    Label = "Trigger Distance (studs)",
    Value = C.triggerDistance,
    MinValue = 4,
    MaxValue = 30,
    Format = "%.1f",
    Callback = function(_, v) C.triggerDistance = v end,
})

sld(p1, "triggerTimeMs", {
    Label = "Lead Time (ms)",
    Value = C.triggerTime * 1000,
    MinValue = 0,
    MaxValue = 300,
    Format = "%.0f ms",
    Callback = function(_, v) C.triggerTime = v / 1000 end,
})

sld(p1, "minClosing", {
    Label = "Min Closing Speed (studs/s)",
    Value = C.minClosing,
    MinValue = 0,
    MaxValue = 80,
    Format = "%.0f",
    Callback = function(_, v) C.minClosing = v end,
})

sld(p1, "emergencyDist", {
    Label = "Point-blank Distance (studs)",
    Value = C.emergencyDist,
    MinValue = 2,
    MaxValue = 15,
    Format = "%.1f",
    Callback = function(_, v) C.emergencyDist = v end,
})

sld(p1, "maxDistance", {
    Label = "Max Trigger Distance (studs)",
    Value = C.maxDistance,
    MinValue = 40,
    MaxValue = 200,
    Format = "%.0f",
    Callback = function(_, v) C.maxDistance = v end,
})

sld(p1, "cooldownOverrideMs", {
    Label = "Cooldown Override (ms, 0 = game)",
    Value = C.cooldownOverrideMs,
    MinValue = 0,
    MaxValue = 3000,
    Format = "%.0f ms",
    Callback = function(_, v) C.cooldownOverrideMs = v end,
})

textLabel(p1, "Predictive presses when the ball's predicted position at server arrival\n(lead + interpolation) is inside trigger distance. Reactive presses\nwhen current distance is inside trigger distance.")

local p2 = section(T.Parry, "Humanize", false)

sld(p2, "minReactionMs", {
    Label = "Min Reaction (ms)",
    Value = C.minReactionMs,
    MinValue = 0,
    MaxValue = 400,
    Format = "%.0f ms",
    Callback = function(_, v) C.minReactionMs = v end,
})

sld(p2, "jitterMs", {
    Label = "Timing Jitter (± ms)",
    Value = C.jitter * 1000,
    MinValue = 0,
    MaxValue = 50,
    Format = "%.0f ms",
    Callback = function(_, v) C.jitter = v / 1000 end,
})

sld(p2, "skipPct", {
    Label = "Skip Chance (%)",
    Value = C.skipChance * 100,
    MinValue = 0,
    MaxValue = 20,
    Format = "%.0f%%",
    Callback = function(_, v) C.skipChance = v / 100 end,
})

local p3 = section(T.Parry, "Preset", true)

cmb(p3, "preset", {
    Label = "Apply Preset",
    Items = { "OP", "Safe", "Balanced", "Human" },
    Selected = "Balanced",
    NoAnimation = true,
    Callback = function(_, v)
        if type(v) ~= "string" then return end
        if applyPreset(v) then repaint(v) end
    end,
})

textLabel(p3, "OP        fastest window, zero jitter\nSafe      tighter distance, no humanisation\nBalanced  small timing jitter\nHuman     bigger jitter, 90 ms reaction floor, 2% skip")

local p4 = section(T.Parry, "Config", true)

btn(p4, "testPress", {
    Text = "Test Press (swing now)",
    Callback = function()
        local ok, how = manualPress()
        if not ok then L("manual press failed: " .. tostring(how)) end
    end,
})

btn(p4, "saveConfig", {
    Text = "Save Config (persist across rejoins)",
    Callback = function()
        local _, msg = saveConfigFile()
        L(msg)
    end,
})

btn(p4, "resetConfig", {
    Text = "Reset Config to Defaults",
    Callback = function()
        local _, msg = resetConfigDefaults()
        repaint("Balanced")
        L(msg)
    end,
})

T.Live:Separator({ Text = "Live Readout" })
local _, setStatus = textLabel(T.Live, "state idle")
local _, setBall = textLabel(T.Live, "nearest -")
local _, setStats = textLabel(T.Live, "press 0 | deflect 0 | fail 0 | rejected 0")
local _, setLog = textLabel(T.Live, "-")

btn(T.Live, "resetStats", {
    Text = "Reset Stats & Log",
    Callback = function()
        ST.press, ST.deflect, ST.fail, ST.rejected = 0, 0, 0, 0
        clearLog()
    end,
})

UI.about(T.About, {
    game = "Death Ball",
    tagline = "Deflect autoparry driven by the game's own deflect input.",
    build = "v1 r1  ·  placeId 71000936793663",
    what = {
        "Predicts ball contact from the live ball position and velocity and fires the game's deflect input when the ball enters range.",
        "Reads the game's own deflect cooldown/block timers and confirms results from the native deflect events.",
        "Configurable trigger distance, lead time, closing speed, target-only, jitter, reaction floor, skip chance, and presets.",
        "Live readout for ball distance, closing speed, time-to-contact, target highlight, cooldown, and deflect stats.",
    },
    notes = {
        "Uses the game's deflect input path (Inputs.Deflect.Input.Pressed) by default; Action path fires USE_DEFLECT with its required arguments.",
        "No ball or sword internals are touched and game Actions are never modified.",
        "DWYOR - do with your own risk. Automating can get the account banned; that account is your responsibility.",
    },
    controls = "Ctrl+U  show / hide window",
})

BUILDING = false

task.spawn(function()
    while not ST._stopped and Window.Window and Window.Window.Parent do
        task.wait(0.25)
        pcall(function()
            setStatus(string.format("state %s | balls %d | cooldown %.2fs | ping %.0fms (lat %.0fms)",
                ST.state, ST.balls, ST.cooldown, ST.ping, latency * 1000))
            setBall(string.format("nearest %.1f studs | closing %.0f | ttr %.2fs | targeted %s",
                ST.dist, ST.closing, ST.ttr, ST.targeted and "yes" or "no"))
            setStats(string.format("press %d | deflect %d | fail %d | rejected %d",
                ST.press, ST.deflect, ST.fail, ST.rejected))
            local tail = {}
            local first = math.max(1, #LOG - 9)
            for i = first, #LOG do tail[#tail + 1] = LOG[i] end
            setLog(#tail > 0 and table.concat(tail, "\n") or "-")
        end)
    end
end)

api.ui = S.ui
api.controls = S.controls
api.presets = PRESETS
api.applyPreset = applyPreset

return api
