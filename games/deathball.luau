-- NSMW | Death Ball
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local lp = Players.LocalPlayer
local env = getgenv()
local headless = env.DBAP_HEADLESS == true
local cfgFile = "nsmw_deathball.luau"

local defaults = {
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

local function loadConfigFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then
        return nil
    end
    local ok, src = pcall(readfile, cfgFile)
    if not ok or type(src) ~= "string" or src == "" then
        return nil
    end
    local fn = loadstring(src)
    if not fn then
        return nil
    end
    local ok2, tbl = pcall(fn)
    return (ok2 and type(tbl) == "table") and tbl or nil
end

local cfg = env.DBAP_CFG
if type(cfg) ~= "table" then
    cfg = {}
    env.DBAP_CFG = cfg
    local saved = loadConfigFile()
    if saved then
        for k, v in pairs(saved) do
            if defaults[k] ~= nil and type(v) == type(defaults[k]) then
                cfg[k] = v
            end
        end
    end
end
for k, v in pairs(defaults) do
    if cfg[k] == nil then
        cfg[k] = v
    end
end

local function saveConfigFile()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local lines, keys = { "return {" }, {}
    for k in pairs(defaults) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v, t = cfg[k], type(cfg[k])
        if t == "boolean" then
            lines[#lines + 1] = string.format("  %s = %s,", k, v and "true" or "false")
        elseif t == "number" then
            lines[#lines + 1] = string.format("  %s = %s,", k, tostring(v))
        elseif t == "string" then
            lines[#lines + 1] = string.format("  %s = %q,", k, v)
        end
    end
    lines[#lines + 1] = "}"
    local ok, err = pcall(writefile, cfgFile, table.concat(lines, "\n") .. "\n")
    return ok, ok and "config saved" or tostring(err)
end

local function resetConfigDefaults()
    for k, v in pairs(defaults) do
        cfg[k] = v
    end
    if type(delfile) == "function" then
        pcall(delfile, cfgFile)
    end
    return true, "defaults restored"
end

local st = {
    press = 0,
    deflect = 0,
    fail = 0,
    rejected = 0,
    ping = 0,
    cooldown = 0,
    balls = 0,
    dist = 0,
    closing = 0,
    ttr = 0,
    targeted = false,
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
if env.DBAP_CONN then
    pcall(function()
        env.DBAP_CONN:Disconnect()
    end)
    env.DBAP_CONN = nil
end

local inputsMod, actionsMod, roundSettingsMod
local function getInputSignal()
    if not inputsMod then
        pcall(function()
            inputsMod = require(ReplicatedFirst.Core.Inputs)
        end)
    end
    local reg = inputsMod and inputsMod.Deflect
    local inp = reg and reg.Input
    return inp and inp.Pressed
end
local function getActions()
    if not actionsMod then
        pcall(function()
            actionsMod = require(ReplicatedStorage.Actions)
        end)
    end
    return actionsMod
end
local function readRoundSetting(key, fallback)
    if not roundSettingsMod then
        pcall(function()
            roundSettingsMod = require(ReplicatedStorage.RoundSettings)
        end)
    end
    local ok, v = pcall(function()
        return roundSettingsMod[key]:Get()
    end)
    return (ok and type(v) == "number" and v > 0) and v or fallback
end
local function gameCooldown()
    if cfg.cooldownOverrideMs and cfg.cooldownOverrideMs > 0 then
        return cfg.cooldownOverrideMs / 1000
    end
    return readRoundSetting("BallDeflectCooldown", 1.3)
end
local function gameBlockTime()
    return readRoundSetting("BallDeflectBlockTime", 0.7)
end

local function fireInput()
    local sig = getInputSignal()
    if sig and type(sig.Fire) == "function" and pcall(function()
        sig:Fire()
    end) then
        return true, "Input"
    end
    return false, "no input"
end
local function fireAction()
    local acts = getActions()
    local act = acts and acts.USE_DEFLECT
    if act and type(act.Fire) == "function" and pcall(function()
        act:Fire(1, 2, 3, 4)
    end) then
        return true, "Action"
    end
    return false, "no action"
end
local function firePress()
    local first, second =
        cfg.inputPath == "Action" and fireAction or fireInput, cfg.inputPath == "Action" and fireInput or fireAction
    local ok, how = first()
    if ok then
        return ok, how
    end
    return second()
end

local pendingPress, localLockedUntil, lastAttemptAt, acceptedAt, lastFrame = nil, 0, 0, 0, 0
local pingMs, latency, pingSamples = 0, 0.036, {}
local balls = {}
local function resetBall(b)
    b.approaching, b.skipped, b.scheduledAt = false, false, nil
end

local function onReady(now)
    acceptedAt = now
    localLockedUntil = math.max(localLockedUntil, now + gameCooldown())
    if pendingPress and not pendingPress.accepted then
        pendingPress.accepted, pendingPress.acceptedAt = true, now
        st.last = "swing accepted"
        logLine("READY accepted")
    elseif not pendingPress then
        logLine("READY external")
    end
end

local function onResult(flag, now)
    if not flag then
        st.deflect += 1
        localLockedUntil = now + 0.10
        local dt = pendingPress and (now - pendingPress.at) or 0
        st.last = string.format("deflect ok %.0fms", dt * 1000)
        logLine(string.format("RESULT ok dt=%.0fms", dt * 1000))
        for _, b in pairs(balls) do
            resetBall(b)
        end
    else
        st.fail += 1
        local base = acceptedAt > 0 and acceptedAt or now
        localLockedUntil = math.max(localLockedUntil, base + gameCooldown() + 0.02)
        st.last = "deflect fail"
        logLine(string.format("RESULT fail lock=%.2fs", math.max(0, localLockedUntil - now)))
    end
    pendingPress = nil
end

local function manualPress()
    local now = os.clock()
    if pendingPress then
        return false, "busy"
    end
    pendingPress, lastAttemptAt = { at = now, accepted = false }, now
    local ok, how = firePress()
    if not ok then
        pendingPress, localLockedUntil = nil, now + 0.1
        st.last = "press failed: " .. tostring(how)
        return false, how
    end
    st.press += 1
    st.last = "manual press " .. how
    logLine(st.last)
    return true, how
end

do
    local acts = getActions()
    if acts then
        if acts.DEFLECT_READY then
            pcall(function()
                track(acts.DEFLECT_READY:Connect(function()
                    onReady(os.clock())
                end))
            end)
        end
        if acts.DEFLECT_RESULT then
            pcall(function()
                track(acts.DEFLECT_RESULT:Connect(function(flag)
                    onResult(flag, os.clock())
                end))
            end)
        end
    end
end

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
        pos = inst.Position,
        vel = Vector3.zero,
        highlight = inst:FindFirstChildOfClass("Highlight"),
        approaching = false,
        skipped = false,
        scheduledAt = nil,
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
    if not ch or not ch.Parent then
        return nil
    end
    local hrp = ch:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    return (not hum or hum.Health > 0) and hrp or nil
end

local function updatePing(now)
    if now - (st._pingAt or 0) < 0.5 then
        return
    end
    st._pingAt = now
    local ok, p = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(p) == "number" and p > 0 then
        pingSamples[#pingSamples + 1] = p
        if #pingSamples > 10 then
            table.remove(pingSamples, 1)
        end
        local sorted = table.clone(pingSamples)
        table.sort(sorted)
        pingMs = sorted[math.clamp(math.ceil(#sorted * 0.75), 1, #sorted)] or p
    end
    st.ping = pingMs
    latency = math.clamp(pingMs * 0.001, 0.012, 0.40)
end

local function onFrame()
    local now = os.clock()
    local dt = lastFrame > 0 and (now - lastFrame) or 0
    lastFrame = now
    updatePing(now)

    if pendingPress and not pendingPress.accepted and now - pendingPress.at > 0.2 then
        pendingPress = nil
        st.rejected += 1
        local cd = gameCooldown()
        localLockedUntil = (acceptedAt > 0 and now < acceptedAt + cd)
                and math.max(localLockedUntil, acceptedAt + cd + 0.02)
            or math.max(localLockedUntil, now + 0.1)
        st.last = "press rejected"
        logLine("REJECTED (sword busy)")
    end
    if
        pendingPress
        and pendingPress.accepted
        and (now >= localLockedUntil + 0.05 or now - pendingPress.acceptedAt > gameCooldown() + gameBlockTime() + 0.5)
    then
        pendingPress = nil
    end

    local hrp = root()
    local me = hrp and hrp.Position or nil
    st.cooldown = math.max(0, localLockedUntil - now)

    local count = 0
    local bestDist, bestClosing, bestTtr, bestTargeted = math.huge, 0, math.huge, false
    local trigBall, trigDist, trigClosing, trigTtr, trigTargeted = nil, math.huge, 0, 0, false

    for inst, b in pairs(balls) do
        if not inst.Parent then
            balls[inst] = nil
        else
            count += 1
            local pos = inst.Position
            if dt > 0 and dt < 0.5 then
                local rawVel = (pos - b.pos) / dt
                if rawVel.Magnitude > 600 then
                    rawVel = Vector3.zero
                    resetBall(b)
                end
                b.vel = b.vel:Lerp(rawVel, 1 - math.exp(-dt / 0.04))
                if b.vel.Magnitude < 0.5 then
                    b.vel = Vector3.zero
                end
            end
            b.pos = pos

            if me then
                local rel = pos - me
                local d = rel.Magnitude
                local closing = d > 0.01 and -rel.Unit:Dot(b.vel) or 0
                local ttr = (closing > 0.5 and d > 0) and (d / closing) or math.huge
                local hl = b.highlight
                if not hl or hl.Parent ~= inst then
                    hl = inst:FindFirstChildOfClass("Highlight")
                    b.highlight = hl
                end
                local targeted = hl ~= nil and hl.FillTransparency <= 0.25

                if d < bestDist then
                    bestDist, bestClosing, bestTtr, bestTargeted = d, closing, ttr, targeted
                end

                if not (closing >= cfg.minClosing or (targeted and closing > 1)) then
                    resetBall(b)
                else
                    if not b.approaching then
                        b.approaching = true
                        b.skipped = cfg.skipChance > 0 and math.random() < cfg.skipChance
                        b.scheduledAt = nil
                    end
                    if not b.skipped then
                        local pd = (pos + b.vel * (latency + cfg.triggerTime + 0.048) - me).Magnitude
                        local fireNow = cfg.pressMode == "Reactive" and (d <= cfg.triggerDistance)
                            or (pd <= cfg.triggerDistance or (d <= cfg.emergencyDist and closing > 0))
                        if d > cfg.maxDistance and d > cfg.emergencyDist then
                            fireNow = false
                        end
                        if cfg.targetOnly and not targeted then
                            fireNow = false
                        end
                        if fireNow then
                            if not b.scheduledAt then
                                local jit = cfg.jitter > 0 and ((math.random() * 2 - 1) * cfg.jitter) or 0
                                b.scheduledAt = now + math.max(0, cfg.minReactionMs / 1000 + jit)
                            end
                            if now >= b.scheduledAt and d < trigDist then
                                trigBall, trigDist, trigClosing, trigTtr, trigTargeted = b, d, closing, ttr, targeted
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

    st.state = (not cfg.enabled and "off")
        or (not hrp and "no character")
        or (count == 0 and "no ball")
        or (pendingPress and (pendingPress.accepted and "swinging" or "sending"))
        or (now < localLockedUntil and "cooldown")
        or "armed"

    if
        cfg.enabled
        and hrp
        and trigBall
        and not pendingPress
        and now >= localLockedUntil
        and now - lastAttemptAt >= 0.12
    then
        lastAttemptAt, pendingPress = now, { at = now, accepted = false }
        local ok, how = firePress()
        if ok then
            st.press += 1
            trigBall.scheduledAt = nil
            st.last = string.format("press %s d=%.0f ttr=%.2f", how, trigDist, trigTtr)
            logLine(
                string.format(
                    "PRESS[%s] d=%.0f closing=%.0f ttr=%.2f tgt=%s",
                    how,
                    trigDist,
                    trigClosing,
                    trigTtr,
                    tostring(trigTargeted)
                )
            )
        else
            pendingPress, localLockedUntil = nil, now + 0.15
            st.last = "press failed: " .. tostring(how)
            logLine(st.last)
        end
    end
end

env.DBAP_CONN = RunService.RenderStepped:Connect(onFrame)

local api = {
    version = "v1",
    build = "r1",
    cfg = cfg,
    st = st,
    log = log,
    clearLog = clearLog,
    saveConfig = saveConfigFile,
    resetConfig = resetConfigDefaults,
    press = manualPress,
    firePress = firePress,
    logLine = logLine,
    debug = {
        gameCooldown = gameCooldown,
        gameBlockTime = gameBlockTime,
        latency = function()
            return latency
        end,
        balls = function()
            return balls
        end,
        inputSignal = getInputSignal,
    },
}

function api.unload()
    if st._stopped then
        return
    end
    st._stopped = true
    if env.DBAP_CONN then
        pcall(function()
            env.DBAP_CONN:Disconnect()
        end)
        env.DBAP_CONN = nil
    end
    for _, c in ipairs(conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(conns)
    table.clear(balls)
    if api.removeUI then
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
        if chunk then
            local okU, mod = pcall(chunk)
            if okU and type(mod) == "table" then
                guiLib = mod
            end
        end
    end
end
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    warn("[nsmw/deathball] ui/lib.luau unavailable - autoparry keeps running headless.")
    return api
end
env.NSMW_GUI = guiLib

if env.DBAP_WINDOW then
    pcall(function()
        env.DBAP_WINDOW:unload()
    end)
end

local ui = guiLib.new({
    title = "NSMW  ·  Death Ball",
    config_path = "NSMW_UI/deathball_ui.json",
    on_unload = function()
        api.unload()
    end,
})
env.DBAP_WINDOW = ui
api.window = ui
api.removeUI = function()
    pcall(function()
        ui:unload()
    end)
end

local uiMap, controls = {}, {}
local function toast(msg)
    if msg and msg ~= "" then
        ui:notify({ title = "Death Ball", text = tostring(msg), duration = 2.2 })
    end
end

local presets = {
    OP = {
        triggerDistance = 14,
        triggerTime = 0.04,
        minClosing = 6,
        emergencyDist = 8,
        jitter = 0.0,
        minReactionMs = 0,
        skipChance = 0.0,
        cooldownOverrideMs = 0,
    },
    Safe = {
        triggerDistance = 10,
        triggerTime = 0.03,
        minClosing = 10,
        emergencyDist = 5,
        jitter = 0.0,
        minReactionMs = 0,
        skipChance = 0.0,
        cooldownOverrideMs = 0,
    },
    Balanced = {
        triggerDistance = 12,
        triggerTime = 0.05,
        minClosing = 8,
        emergencyDist = 6,
        jitter = 0.006,
        minReactionMs = 0,
        skipChance = 0.0,
        cooldownOverrideMs = 0,
    },
    Human = {
        triggerDistance = 10,
        triggerTime = 0.04,
        minClosing = 8,
        emergencyDist = 5,
        jitter = 0.015,
        minReactionMs = 90,
        skipChance = 0.02,
        cooldownOverrideMs = 0,
    },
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

local function repaint(presetName)
    local map = {
        triggerDistance = cfg.triggerDistance,
        triggerTimeMs = cfg.triggerTime * 1000,
        minClosing = cfg.minClosing,
        emergencyDist = cfg.emergencyDist,
        maxDistance = cfg.maxDistance,
        cooldownOverrideMs = cfg.cooldownOverrideMs,
        minReactionMs = cfg.minReactionMs,
        jitterMs = cfg.jitter * 1000,
        skipPct = cfg.skipChance * 100,
    }
    for k, v in pairs(map) do
        local w = uiMap[k]
        if w and w.set_value then
            pcall(function()
                w:set_value(v, true)
            end)
        end
    end
    local combo = uiMap.preset
    if combo and combo.set_value then
        pcall(function()
            combo:set_value(presetName or "Custom", true)
        end)
    end
end
api.repaint = repaint

local parryTab = ui:create_tab("Parry", "file:combat", "Main")
local liveTab = ui:create_tab("Live", "file:chart", "Main")

local gParry = parryTab:create_group("Auto Parry", "left")
uiMap.enabled = gParry:create_toggle(nil, {
    title = "Enable Auto Parry",
    default = cfg.enabled,
    callback = function(v)
        cfg.enabled = v
        st.last = "autoparry " .. (v and "on" or "off")
    end,
})
uiMap.pressMode = gParry:create_dropdown(nil, {
    title = "Press Mode",
    options = { "Predictive", "Reactive" },
    default = cfg.pressMode,
    callback = function(v)
        if v == "Predictive" or v == "Reactive" then
            cfg.pressMode = v
        end
    end,
})
uiMap.inputPath = gParry:create_dropdown(nil, {
    title = "Input Path",
    options = { "Input", "Action" },
    default = cfg.inputPath,
    callback = function(v)
        if v == "Input" or v == "Action" then
            cfg.inputPath = v
        end
    end,
})
uiMap.targetOnly = gParry:create_toggle(nil, {
    title = "Target Highlight Only",
    default = cfg.targetOnly,
    callback = function(v)
        cfg.targetOnly = v
    end,
})
uiMap.triggerDistance = gParry:create_slider(nil, {
    title = "Trigger Distance",
    minimum = 4,
    maximum = 30,
    default = cfg.triggerDistance,
    increment = 0.5,
    suffix = " st",
    callback = function(v)
        cfg.triggerDistance = v
    end,
})
uiMap.triggerTimeMs = gParry:create_slider(nil, {
    title = "Lead Time",
    minimum = 0,
    maximum = 300,
    default = cfg.triggerTime * 1000,
    rounding = true,
    suffix = " ms",
    callback = function(v)
        cfg.triggerTime = v / 1000
    end,
})
uiMap.minClosing = gParry:create_slider(nil, {
    title = "Min Closing Speed",
    minimum = 0,
    maximum = 80,
    default = cfg.minClosing,
    rounding = true,
    callback = function(v)
        cfg.minClosing = v
    end,
})
uiMap.emergencyDist = gParry:create_slider(nil, {
    title = "Point-blank Distance",
    minimum = 2,
    maximum = 15,
    default = cfg.emergencyDist,
    increment = 0.5,
    suffix = " st",
    callback = function(v)
        cfg.emergencyDist = v
    end,
})
uiMap.maxDistance = gParry:create_slider(nil, {
    title = "Max Trigger Distance",
    minimum = 40,
    maximum = 200,
    default = cfg.maxDistance,
    rounding = true,
    suffix = " st",
    callback = function(v)
        cfg.maxDistance = v
    end,
})
uiMap.cooldownOverrideMs = gParry:create_slider(nil, {
    title = "Cooldown Override",
    minimum = 0,
    maximum = 3000,
    default = cfg.cooldownOverrideMs,
    rounding = true,
    suffix = " ms",
    description = "0 = use game cooldown",
    callback = function(v)
        cfg.cooldownOverrideMs = v
    end,
})

local gHuman = parryTab:create_group("Humanize", "right")
uiMap.minReactionMs = gHuman:create_slider(nil, {
    title = "Min Reaction",
    minimum = 0,
    maximum = 400,
    default = cfg.minReactionMs,
    rounding = true,
    suffix = " ms",
    callback = function(v)
        cfg.minReactionMs = v
    end,
})
uiMap.jitterMs = gHuman:create_slider(nil, {
    title = "Timing Jitter",
    minimum = 0,
    maximum = 50,
    default = cfg.jitter * 1000,
    rounding = true,
    suffix = " ms",
    callback = function(v)
        cfg.jitter = v / 1000
    end,
})
uiMap.skipPct = gHuman:create_slider(nil, {
    title = "Skip Chance",
    minimum = 0,
    maximum = 20,
    default = cfg.skipChance * 100,
    rounding = true,
    suffix = "%",
    callback = function(v)
        cfg.skipChance = v / 100
    end,
})

local gPreset = parryTab:create_group("Preset", "right")
uiMap.preset = gPreset:create_dropdown(nil, {
    title = "Apply Preset",
    options = { "OP", "Safe", "Balanced", "Human" },
    default = "Balanced",
    callback = function(v)
        if type(v) == "string" and applyPreset(v) then
            repaint(v)
            toast("Preset: " .. v)
        end
    end,
})
gPreset:create_label(nil, {
    title = "Profiles",
    text = "OP: fastest window, zero jitter\nSafe: tighter distance, no humanize\nBalanced: small timing jitter\nHuman: 90ms floor, 2% skip",
})

local gCfg = parryTab:create_group("Config", "right")
local function bindBtn(group, key, title, btnText, fn)
    controls[key] = fn
    group:create_button(nil, { title = title, button_text = btnText, callback = fn })
end
bindBtn(gCfg, "testPress", "Test Press (swing now)", "Swing", function()
    local ok, how = manualPress()
    if not ok then
        logLine("manual press failed: " .. tostring(how))
        toast("Press failed: " .. tostring(how))
    end
end)
bindBtn(gCfg, "saveConfig", "Save Config", "Save", function()
    local _, msg = saveConfigFile()
    logLine(msg)
    toast(msg)
end)
bindBtn(gCfg, "resetConfig", "Reset to Defaults", "Reset", function()
    local _, msg = resetConfigDefaults()
    repaint("Balanced")
    logLine(msg)
    toast(msg)
end)

local gLive = liveTab:create_group("Live Readout", "left")
local lblStatus = gLive:create_label(nil, { title = "State", text = "state idle" })
local lblBall = gLive:create_label(nil, { title = "Ball", text = "nearest -" })
local lblStats = gLive:create_label(nil, { title = "Stats", text = "press 0 | deflect 0 | fail 0 | rejected 0" })
bindBtn(gLive, "resetStats", "Reset Stats & Log", "Reset", function()
    st.press, st.deflect, st.fail, st.rejected = 0, 0, 0, 0
    clearLog()
    toast("Stats & log reset")
end)

local gLog = liveTab:create_group("Event Log", "right")
local lblLog = gLog:create_label(nil, { title = "Recent Events", text = "-" })

ui:create_settings({
    version = api.version .. " " .. api.build,
    description = "Deflect autoparry driven by Inputs.Deflect.Input.Pressed (or USE_DEFLECT action). Reads native cooldown and result events.",
    notes = "No ball or sword internals are touched. DWYOR — automation carries account risk.",
})

task.spawn(function()
    while not st._stopped and not ui._unloaded do
        task.wait(0.25)
        pcall(function()
            lblStatus:set_text(
                string.format(
                    "%s | balls %d | cd %.2fs | ping %.0fms (lat %.0fms)",
                    st.state,
                    st.balls,
                    st.cooldown,
                    st.ping,
                    latency * 1000
                )
            )
            lblBall:set_text(
                string.format(
                    "%.1f st | closing %.0f | ttr %.2fs | target %s",
                    st.dist,
                    st.closing,
                    st.ttr,
                    st.targeted and "yes" or "no"
                )
            )
            lblStats:set_text(
                string.format(
                    "press %d | deflect %d | fail %d | rejected %d",
                    st.press,
                    st.deflect,
                    st.fail,
                    st.rejected
                )
            )
            local tail, first = {}, math.max(1, #log - 9)
            for i = first, #log do
                tail[#tail + 1] = log[i]
            end
            lblLog:set_text(#tail > 0 and table.concat(tail, "\n") or "-")
        end)
    end
end)

api.ui = uiMap
api.controls = controls
api.presets = presets
api.applyPreset = applyPreset

print("[nsmw/deathball] hub ready v1 r1")
return api
