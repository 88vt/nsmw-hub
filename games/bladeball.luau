--[[
    BLADE BALL — NSMW HUB
    placeId 15234596844

    GENUINE INPUT ONLY:
      VirtualInputManager:SendKeyEvent(down, Enum.KeyCode.F, false, game)
      -> UserInputService -> the game's own parry handler.

    Never fire Remotes.ParryAttempt directly. The server answers that with
    kick 267 (hsh-p3). Every press below goes through real input.

    --------------------------------------------------------------------
    WHY THIS SHAPE (all measured live, not guessed)
    --------------------------------------------------------------------
    Three prediction strategies were tried on the live client:
      A. straight-line velocity projection -> whiffs on curving balls
      B. quadratic 3D fit, extrapolated     -> predicted 0-3 studs, actual
                                               13-19, 36% whiff. REJECTED
      C. least-squares slope of DISTANCE    -> 24/25 deflect. USED
    C wins because distance bends by itself when the ball curves, so no
    curve model is ever needed.

    Verified in game:
      PARRY_RANGE        = 9.5      workspace attribute, real contact radius
      shield duration    = 0.500 s  measured
      whiff lock         = ~2.1 s   measured; this lock is what kills, not the
                                    failed parry itself
      ball close dy      = ~ -0.5   balls always arrive vertically aligned
      ball.target        = player name or "BOT <uuid>"; only a ball whose
                           target equals our name can hit us
      non-target balls inside 9.5 never killed us in 101 measured frames
      hit accounting     = distance reaches a minimum then increases (rebound),
                           plus no health loss. ParrySuccess / Parrying
                           attributes are unreliable (Both lag or lie).

    --------------------------------------------------------------------
    TIER 1 SETTINGS (all live, no reload)
    --------------------------------------------------------------------
      Parry Distance   contact radius used by the timing model
      Cooldown (ms)    minimum gap between presses (never below the shield)
      Min Reaction ms  a ball must have been ours this long before we may press
      Ping Range       auto-read from Stats, or a manual override (ms)
      Presets          Safe / Balanced / Human
      Humanize         timing jitter (ms), cooldown jitter (%), whiff rate (%)

    A note on Whiff Rate: a deliberate whiff costs a 2.1 s lock, and the lock
    is the only thing in this whole script that has ever caused a death. Keep
    it at 0 unless you specifically want to look imperfect. Default is 0.

    DWYOR - do with your own risk. This is an automation tool. Using it can get
    the account banned. The account you run it on is your responsibility.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local lp = Players.LocalPlayer
local G = getgenv()

local HEADLESS = G.BBAP_HEADLESS == true

-- =====================================================================
-- config
-- =====================================================================

local DEFAULTS = {
    -- master
    enabled          = true,
    fpsCap           = 240,
    fflags           = true,

    -- timing model
    ttrLo            = 0.08,
    ttrHi            = 0.18,
    minClosing       = 12,
    minNet           = 25,
    curveMax         = 0.8,
    contactMargin    = 2.5,
    shield           = 0.55,
    whiffLock        = 2.10,
    holdMs           = 60,
    fitWindow        = 0.25,
    fitMin           = 3,
    sampleDt         = 0.012,
    targetStable     = 0.08,
    stableNear       = 0.04,
    rearmDist        = 12,
    maxPressDist     = 55,
    latPad           = 0.0,

    -- tier 1
    parryDistance    = 0,    -- 0 -> read workspace PARRY_RANGE
    cooldownMs       = 550,
    minReactionMs    = 0,
    pingOverride     = 0,    -- 0 -> auto
    jitter           = 0.0,  -- seconds, +/- on the press time
    skipChance       = 0.0,  -- 0..1 deliberate whiff rate
    cooldownJitterPct = 0,   -- % applied to the gap between presses
}

local C = G.BBAP_CFG
if type(C) ~= "table" then
    C = {}
    G.BBAP_CFG = C
end
for k, v in pairs(DEFAULTS) do
    if C[k] == nil then C[k] = v end
end
if C.parryDistance <= 0 then
    C.parryDistance = workspace:GetAttribute("PARRY_RANGE") or 9.5
end

-- =====================================================================
-- state (exposed for the HUD / console)
-- =====================================================================

local ST = {
    press = 0, deflect = 0, whiff = 0, death = 0, abort = 0,
    ping = 0, lock = 0, range = C.parryDistance, last = "-", alive = false,
}

-- =====================================================================
-- fps
-- =====================================================================

if C.fflags then
    pcall(function()
        if type(setfpscap) == "function" then setfpscap(C.fpsCap) end
    end)
    pcall(function()
        if type(setfflag) == "function" then
            setfflag("DFIntTaskSchedulerTargetFps", tostring(C.fpsCap))
        end
    end)
end

-- =====================================================================
-- log
-- =====================================================================

local LOG = G.BBLOG or {}
G.BBLOG = LOG
local function L(s)
    LOG[#LOG + 1] = string.format("%.2f %s", os.clock() % 10000, s)
    if #LOG > 500 then table.remove(LOG, 1) end
    ST.last = s
end

-- =====================================================================
-- teardown the previous build (standalone or hub)
-- =====================================================================

local OLD = G.BBAP
if OLD and type(OLD.unload) == "function" then pcall(OLD.unload) end
if G.BBAP_CONN then
    pcall(function() G.BBAP_CONN:Disconnect() end)
    G.BBAP_CONN = nil
end
pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game) end)

local pressing, pressAt, lockUntil, readyAt, nextPressAt = false, 0, 0, 0, 0
local pending = nil
local hist = {}
local bstate = {}
local lastNear, prevNear, prevNearT = {}, {}, 0
local lastDiag = 0
local lastPing = 0
local lastHp, lastAlive = nil, false

-- =====================================================================
-- latency
-- =====================================================================

-- BASE_LAT is the one-way latency at which TTR_LO/TTR_HI were tuned (49 ms
-- ping). Only the EXCESS latency is compensated, so a healthy connection keeps
-- the measured window and a laggy one presses earlier by exactly the extra
-- delay.
local BASE_LAT = 0.025
local latency = BASE_LAT
local pingMs = 0

local function refreshPing()
    if C.pingOverride > 0 then
        pingMs = C.pingOverride
        latency = math.clamp(pingMs / 2000, 0.015, 0.15)
        return
    end
    local ok, p = pcall(function()
        return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(p) == "number" and p > 0 then
        pingMs = p
        latency = math.clamp(p / 2000, 0.015, 0.15)
    end
    ST.ping = pingMs
end

-- =====================================================================
-- helpers
-- =====================================================================

local function root()
    local ch = lp.Character
    if not ch or not ch.Parent or ch.Parent.Name ~= "Alive" then return nil end
    local h = ch:FindFirstChildOfClass("Humanoid")
    if not h or h.Health <= 0 then return nil end
    return ch:FindFirstChild("HumanoidRootPart"), h
end

local function press()
    if pressing then return false end
    pressing = true
    task.defer(function()
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game) end)
        pcall(function() VIM:SendKeyEvent(true, Enum.KeyCode.F, false, game) end)
        task.delay(C.holdMs / 1000, function()
            pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game) end)
            pressing = false
        end)
    end)
    return true
end

-- Per-ball state: target stability and one-press-per-pass bookkeeping.
local function stateOf(b, now)
    local st = bstate[b]
    if not st then
        st = { tgtSince = now, wasTgt = false, handled = false, handledAt = 0 }
        bstate[b] = st
    end
    return st
end

-- Least-squares slope of distance over time, plus the NET approach rate across
-- the whole window. Returns: closing (studs/s), decreasing (last frame),
-- net (studs/s).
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
    while #h > 32 do table.remove(h, 1) end
    while #h > 3 and now - h[1][1] > C.fitWindow do table.remove(h, 1) end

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
    if n < C.fitMin then return nil end
    local den = n * stt - st * st
    if math.abs(den) < 1e-9 then return nil end
    local closing = -(n * std - st * sd) / den

    local decreasing = true
    if #h >= 2 then
        decreasing = h[#h][2] <= h[#h - 1][2] + 0.4
    end
    local span = now - h[1][1]
    local net = nil
    if span >= 0.06 then net = (h[1][2] - d) / span end
    return closing, decreasing, net
end

-- =====================================================================
-- result tracking
-- =====================================================================

local function resolve(now, r, h)
    if not pending then return end
    local b = pending.ball
    local rebound = false
    if r and b and b.Parent then
        local d = (Vector3.new(b.Position.X, r.Position.Y, b.Position.Z) - r.Position).Magnitude
        if d < pending.minD then
            pending.minD = d
            pending.tMin = now
        elseif d > pending.minD + 2.0 and now - pending.t > 0.12 then
            rebound = true
        end
    end
    local gone = not (b and b.Parent)
    if not rebound and not gone and now - pending.t < 1.2 then return end
    local range = pending.range

    -- A dead character has no Humanoid, so h.Health cannot be read. Any health
    -- loss is recorded by the independent DEATH detector as the single source
    -- of truth; here we just abandon the press.
    local lost = h and h.Health < pending.hp - 0.5
    if lost or (not h) then
        ST.abort = ST.abort + 1
        L(string.format("RESULT ABORT d0=%.0f min=%.0f (health gone)", pending.d0, pending.minD))
        local st = bstate[b]
        if st then st.handled = false end
    elseif pending.minD <= range + C.contactMargin and (rebound or gone) then
        ST.deflect = ST.deflect + 1
        -- successful parry carries no penalty, so re-arm almost immediately
        readyAt = pending.t + 0.12
        L(string.format("RESULT DEFLECT d0=%.0f min=%.0f dt=%.0fms%s", pending.d0, pending.minD, (pending.tMin - pending.t) * 1000, rebound and " rebound" or " gone"))
    else
        ST.whiff = ST.whiff + 1
        lockUntil = pending.t + C.whiffLock
        L(string.format("RESULT WHIFF d0=%.0f min=%.0f dt=%.0fms -> lock", pending.d0, pending.minD, (pending.tMin - pending.t) * 1000))
        -- a whiff must not permanently disable the ball
        local st = bstate[b]
        if st then st.handled = false end
    end
    pending = nil
end

-- =====================================================================
-- presets
-- =====================================================================

local PRESETS = {
    Safe = {
        ttrLo = 0.08, ttrHi = 0.16, maxPressDist = 45, cooldownMs = 550,
        minReactionMs = 0, jitter = 0.0, skipChance = 0.0, cooldownJitterPct = 0,
    },
    Balanced = {
        ttrLo = 0.08, ttrHi = 0.18, maxPressDist = 55, cooldownMs = 550,
        minReactionMs = 0, jitter = 0.008, skipChance = 0.0, cooldownJitterPct = 10,
    },
    Human = {
        ttrLo = 0.08, ttrHi = 0.18, maxPressDist = 55, cooldownMs = 600,
        minReactionMs = 90, jitter = 0.015, skipChance = 0.02, cooldownJitterPct = 20,
    },
}

local function applyPreset(name)
    local p = PRESETS[name]
    if not p then return false end
    for k, v in pairs(p) do C[k] = v end
    ST.last = "preset " .. name
    return true
end

-- =====================================================================
-- engine
-- =====================================================================

G.BBAP_CONN = RunService.Heartbeat:Connect(function()
    local now = os.clock()
    if now - lastPing > 1 then
        lastPing = now
        refreshPing()
    end
    if pressing and now - pressAt > 0.5 then
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game) end)
        pressing = false
    end

    local r, h = root()
    local balls = workspace:FindFirstChild("Balls")
    local range = C.parryDistance
    if range <= 0 then range = workspace:GetAttribute("PARRY_RANGE") or 9.5 end
    ST.range = range
    ST.alive = r ~= nil
    ST.lock = math.max(0, lockUntil - now)

    -- Independent death detector. A DEATH is only counted when health actually
    -- drops. The character also vanishes at the end of every round, and an
    -- earlier build counted that as a death too - the reset path is logged as
    -- ROUND instead so the numbers stay honest.
    if h then
        if lastAlive and lastHp and h.Health < lastHp - 0.5 then
            ST.death = ST.death + 1
            L(string.format("DEATH hp %.0f->%.0f lock=%.2f pending=%s", lastHp, h.Health, math.max(0, lockUntil - now), pending and "yes" or "no"))
            for i = 1, math.min(#prevNear, 3) do
                local e = prevNear[i]
                L(string.format("  near d=%.0f tgt=%s v=%.0f", e[1], tostring(e[2]), e[3]))
            end
        end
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

    table.clear(lastNear)
    local cand, candT, candNet, candSt = nil, math.huge, nil, nil
    local nFast, nTgt, nLate, nBlocked = 0, 0, 0, 0

    if balls and r then
        local me = r.Position
        for _, b in ipairs(balls:GetChildren()) do
            if b:IsA("BasePart") and b:GetAttribute("realBall") == true then
                local pos = b.Position
                local flat = Vector3.new(pos.X, me.Y, pos.Z)
                local d = (flat - me).Magnitude
                local v = b.AssemblyLinearVelocity
                local tgtName = b:GetAttribute("target")
                local isTgt = tgtName == lp.Name
                local st = stateOf(b, now)

                -- target must hold before we trust it
                if isTgt then
                    if not st.wasTgt then
                        st.wasTgt = true
                        st.tgtSince = now
                    end
                else
                    st.wasTgt = false
                    -- the ball was deflected to somebody else; safe to engage
                    st.handled = false
                end

                -- A deflected ball that bounces off us and comes back is still
                -- ours, so target never changes and handled would stay set
                -- forever - measured: it returned to d=4.6 and killed us while
                -- the script refused to press. Re-arm once it has actually left.
                if st.handled and d > C.rearmDist then
                    st.handled = false
                end

                if d < 60 then
                    lastNear[#lastNear + 1] = { d, isTgt, v.Magnitude }
                end

                if d < 120 and v.Magnitude > C.minClosing then
                    local closing, decreasing, net = sample(b, d, now)
                    local toUs = d > 0.5 and (flat - me).Unit or Vector3.new()
                    local inst = d > 0.5 and -toUs:Dot(v) or 0
                    local lateral = 0
                    if inst > 0 then lateral = (v + toUs * inst).Magnitude end

                    if (closing and closing > C.minClosing) or inst > C.minClosing then
                        nFast = nFast + 1
                        if isTgt then nTgt = nTgt + 1 end

                        local stable = isTgt
                            and (now - st.tgtSince >= math.min(C.targetStable, C.stableNear + d / 400))
                        if stable then
                            if st.handled then
                                nBlocked = nBlocked + 1
                            else
                                local approaching = decreasing ~= false
                                -- Slow balls (v ~20-40) gain only ~10-20 studs
                                -- over a 0.25s window, so a flat minNet rejected
                                -- every one of them - visible in the log as
                                -- `net=- |v|=20`. Scale the floor with speed.
                                local netFloor = math.min(C.minNet, math.max(4, inst * 0.35))
                                if net and net < netFloor then approaching = false end
                                local curvOk = inst <= 0 or lateral <= inst * C.curveMax
                                if approaching and curvOk then
                                    local est = math.max(closing or 0, inst)
                                    if est > C.minClosing then
                                        local t = (d - range) / est
                                        -- The press window slides with latency: the
                                        -- shield only exists on the server ~one-way
                                        -- ping after the key event.
                                        local shift = (latency - BASE_LAT) + C.latPad
                                        local lo = math.max(0.03, C.ttrLo + shift)
                                        local hi = math.min(0.40, C.ttrHi + shift)
                                        -- Min Reaction: how long the ball must have
                                        -- been ours before we are allowed to answer
                                        -- it. This is the anti-spam floor - a ball
                                        -- that only just retargeted to us is not
                                        -- pressed, so a flicker or a ball being
                                        -- contested by the player next to us does
                                        -- not eat a press. It can only ever delay
                                        -- within the window, never past it: a press
                                        -- that would land late is dropped instead,
                                        -- because a late press is a coin flip and a
                                        -- whiff costs a 2.1 s lock.
                                        if C.minReactionMs > 0 then
                                            local wait = (C.minReactionMs / 1000) - (now - st.tgtSince)
                                            -- t is the time left before the ball reaches
                                            -- range and it falls at ~1 s per second. So
                                            -- (t - lo) is how long we can still afford
                                            -- to wait and stay inside the window. Only
                                            -- delay when the reaction floor fits in
                                            -- that budget; otherwise press now, because
                                            -- missing the window costs a whiff and a
                                            -- 2.1 s lock, which is worse than looking
                                            -- slightly fast.
                                            if wait > 0 and wait <= (t - lo) then
                                                lo = math.max(lo, t + 0.001)
                                            end
                                        end
                                        -- A fast ball (v 400+) enters the window
                                        -- while still 80+ studs away, and another
                                        -- player can intercept it in that gap.
                                        -- Measured: pressing at d0=86 whiffed at
                                        -- min=13 and the 2.1s lock that followed
                                        -- is what actually killed us.
                                        if t < lo then
                                            nLate = nLate + 1
                                        elseif t <= hi and t < candT and d <= C.maxPressDist then
                                            cand, candT, candNet, candSt = b, t, net, st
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
        table.sort(lastNear, function(a, b) return a[1] < b[1] end)
        prevNear = table.clone(lastNear)
        prevNearT = now
    end

    local canPress = C.enabled and (not pressing) and now > lockUntil
        and now > readyAt and now > nextPressAt
    if canPress and cand then
        if C.jitter > 0 then candT = candT + (math.random() * 2 - 1) * C.jitter end
        local skip = C.skipChance > 0 and math.random() < C.skipChance
        if not skip then
            local b = cand
            -- A press for a DIFFERENT ball may take over, but judge the old one
            -- first: if it never reached range it was a whiff and the server
            -- lock applies, so mashing again would only pile up rejected input.
            if pending and pending.ball ~= b then
                if pending.minD <= pending.range + C.contactMargin then
                    L(string.format("SUPERSEDED ok min=%.0f after %.0fms", pending.minD, (now - pending.t) * 1000))
                else
                    lockUntil = pending.t + C.whiffLock
                    ST.whiff = ST.whiff + 1
                    L(string.format("SUPERSEDED whiff min=%.0f after %.0fms -> lock", pending.minD, (now - pending.t) * 1000))
                    local ost = bstate[pending.ball]
                    if ost then ost.handled = false end
                    pending = nil
                    cand = nil
                end
            elseif pending then
                cand = nil
            end

            if cand and press() then
                ST.press = ST.press + 1
                pressAt = now
                readyAt = now + C.shield
                local cd = math.max(C.shield, C.cooldownMs / 1000)
                if C.cooldownJitterPct > 0 then
                    cd = cd * (1 + (math.random() * 2 - 1) * C.cooldownJitterPct / 100)
                end
                nextPressAt = now + math.max(C.shield, cd)
                local d0 = (Vector3.new(b.Position.X, r.Position.Y, b.Position.Z) - r.Position).Magnitude
                pending = { ball = b, t = now, d0 = d0, minD = d0, tMin = now, hp0 = h.Health, hp = h.Health, range = range }
                candSt.handled = true
                candSt.handledAt = now
                L(string.format("PRESS d=%.0f ttr=%.2f net=%s |v|=%.0f from=%s", d0, candT, candNet and string.format("%.0f", candNet) or "-", b.AssemblyLinearVelocity.Magnitude, tostring(b:GetAttribute("from"))))
            end
        end
    end

    for b in pairs(hist) do
        if not b.Parent then hist[b] = nil end
    end
    for b in pairs(bstate) do
        if not b.Parent then bstate[b] = nil end
    end

    if now - lastDiag > 4 then
        lastDiag = now
        L(string.format("diag %s fast=%d tgt=%d late=%d blk=%d ping=%.0f lock=%.1f", r and "Alive" or "Dead", nFast, nTgt, nLate, nBlocked, pingMs, math.max(0, lockUntil - now)))
    end
end)

L("autoparry v64 hub ttr=" .. C.ttrLo .. "-" .. C.ttrHi .. " dist=" .. string.format("%.1f", C.parryDistance) .. " cd=" .. C.cooldownMs .. " minReact=" .. C.minReactionMs)

-- =====================================================================
-- API (the loader keeps this so a reload can tear the build down)
-- =====================================================================

local api = {
    version = "v64",
    cfg = C,
    st = ST,
    presets = PRESETS,
    applyPreset = applyPreset,
    log = LOG,
}

function api.unload()
    if G.BBAP_CONN then
        pcall(function() G.BBAP_CONN:Disconnect() end)
        G.BBAP_CONN = nil
    end
    pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game) end)
    if api.removeUI then pcall(api.removeUI) end
    if G.BBAP == api then G.BBAP = nil end
end

G.BBAP = api

-- =====================================================================
-- UI
-- =====================================================================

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

-- One window per session. ImGui keeps a registry, so clear the tracked window
-- and any leftover ScreenGui before building the new one.
if G.BBAP_WINDOW then pcall(function() G.BBAP_WINDOW:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end
pcall(function()
    local pg = lp:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
end)

local Window, Layout = UI.window(ImGui, {
    game = "Blade Ball",
    width = 640,
    height = 540,
})
G.BBAP_WINDOW = Window
api.window = Window
api.removeUI = function() pcall(function() Window:Remove() end) end

local T = {
    Parry = Window:CreateTab({ Name = "Parry" }),
    Human = Window:CreateTab({ Name = "Humanize" }),
    Live  = Window:CreateTab({ Name = "Live" }),
    About = Window:CreateTab({ Name = "About" }),
}

-- Widget handles, kept so a preset can repaint the sliders and so the console
-- can drive anything (S.controls.resetStats()).
local S = { ui = {}, controls = {} }

UI.tabs(Window, {
    { name = "Parry",    tab = T.Parry },
    { name = "Humanize", tab = T.Human },
    { name = "Live",     tab = T.Live },
    { name = "About",    tab = T.About },
}, Layout)

local BUILDING = true

local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

local function textLabel(parent, initial)
    local lbl = parent:Label({})
    local set = function(text)
        pcall(function() lbl.Text = tostring(text) end)
    end
    set(initial or "")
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
        if BUILDING then return
        end
        return cb(...)
    end
    local w = parent:Button(cfg)
    S.controls[key] = function() return cb() end
    return w
end

-- keep the sliders honest when a preset changes things under them
local function repaint()
    local map = {
        parryDistance = C.parryDistance,
        cooldownMs = C.cooldownMs,
        minReactionMs = C.minReactionMs,
        jitterMs = C.jitter * 1000,
        cooldownJitterPct = C.cooldownJitterPct,
        whiffPct = C.skipChance * 100,
    }
    for k, v in pairs(map) do
        local w = S.ui[k]
        if w and w.SetValue then pcall(function() w:SetValue(v) end) end
    end
    local combo = S.ui.preset
    if combo and combo.SetValue then pcall(function() combo:SetValue("Custom") end) end
end
api.repaint = repaint

----------------------------------------------------------------------
-- TAB: PARRY
----------------------------------------------------------------------
T.Parry:Separator({ Text = "NSMW  ·  Blade Ball" })
textLabel(T.Parry, "Genuine input via VirtualInputManager. No remote calls, ever.")

local p1 = section(T.Parry, "Auto Parry", true)

chk(p1, "enabled", {
    Label = "Enable Auto Parry",
    Value = C.enabled,
    Callback = function(_, v)
        C.enabled = v
        ST.last = "autoparry " .. (v and "on" or "off")
    end,
})

sld(p1, "parryDistance", {
    Label = "Parry Distance (studs)",
    Value = C.parryDistance,
    MinValue = 5,
    MaxValue = 20,
    Format = "%.1f",
    Callback = function(_, v) C.parryDistance = v end,
})

sld(p1, "cooldownMs", {
    Label = "Cooldown (ms)",
    Value = C.cooldownMs,
    MinValue = 100,
    MaxValue = 2000,
    Format = "%.0f ms",
    Callback = function(_, v) C.cooldownMs = v end,
})

sld(p1, "minReactionMs", {
    Label = "Min Reaction (ms)",
    Value = C.minReactionMs,
    MinValue = 0,
    MaxValue = 400,
    Format = "%.0f ms",
    Callback = function(_, v) C.minReactionMs = v end,
})

textLabel(p1, "Cooldown never drops below the shield (550 ms), so a short\nsetting cannot press into a locked window. Min Reaction is the\nshortest time a ball may have been ours before we press.")

local p2 = section(T.Parry, "Preset", true)

local PRESET_ITEMS = { "Safe", "Balanced", "Human" }
cmb(p2, "preset", {
    Label = "Apply Preset",
    Items = PRESET_ITEMS,
    Selected = "Balanced",
    NoAnimation = true,
    Callback = function(_, v)
        if type(v) ~= "string" then return end
        if v == "Custom" then return end
        if applyPreset(v) then repaint() end
    end,
})

textLabel(p2, "Safe     tighter window, no humanisation, 45 stud cap\nBalanced small timing jitter, 10% cooldown jitter\nHuman    bigger jitter + 2% whiff + 90 ms reaction floor")

local p3 = section(T.Parry, "Network", false)

sld(p3, "pingOverride", {
    Label = "Ping Override (ms, 0 = auto)",
    Value = C.pingOverride,
    MinValue = 0,
    MaxValue = 300,
    Format = "%.0f ms",
    Callback = function(_, v) C.pingOverride = v end,
})

local _, setPing = textLabel(p3, "ping -")
task.spawn(function()
    while Window.Window and Window.Window.Parent do
        task.wait(0.5)
        pcall(function()
            setPing(string.format(
                "measured %s   using %s\nwindow %.3f - %.3f s",
                string.format("%.0f ms", ST.ping),
                string.format("%.0f ms", C.pingOverride > 0 and C.pingOverride or ST.ping),
                math.max(0.03, C.ttrLo + (latency - BASE_LAT) + C.latPad),
                math.min(0.40, C.ttrHi + (latency - BASE_LAT) + C.latPad)
            ))
        end)
    end
end)

----------------------------------------------------------------------
-- TAB: HUMANIZE
----------------------------------------------------------------------
local h1 = section(T.Human, "Humanize Parry", true)

chk(h1, "humanize", {
    Label = "Humanize Parry",
    Value = C.jitter > 0 or C.skipChance > 0,
    Callback = function(_, v)
        if v then
            if C.jitter <= 0 then C.jitter = 0.012 end
            if C.cooldownJitterPct <= 0 then C.cooldownJitterPct = 10 end
        else
            C.jitter = 0
            C.skipChance = 0
            C.cooldownJitterPct = 0
        end
        repaint()
    end,
})

sld(h1, "jitterMs", {
    Label = "Timing Jitter (ms, +/-)",
    Value = C.jitter * 1000,
    MinValue = 0,
    MaxValue = 60,
    Format = "%.0f ms",
    Callback = function(_, v) C.jitter = v / 1000 end,
})

sld(h1, "cooldownJitterPct", {
    Label = "Cooldown Jitter %",
    Value = C.cooldownJitterPct,
    MinValue = 0,
    MaxValue = 50,
    Format = "%.0f %%",
    Callback = function(_, v) C.cooldownJitterPct = v end,
})

sld(h1, "whiffPct", {
    Label = "Whiff Rate %",
    Value = C.skipChance * 100,
    MinValue = 0,
    MaxValue = 10,
    Format = "%.1f %%",
    Callback = function(_, v) C.skipChance = v / 100 end,
})

local h2 = section(T.Human, "Input path", true)
textLabel(h2, "Native Parry Input: ON (always)\n\nEvery press is a real F key event through\nVirtualInputManager -> UserInputService. The game's own\nhandler decides what happens, so the server sees normal\ninput. There is no switch for the remote path because\nthat path is instant kick 267.")

textLabel(h2, "Whiff Rate costs a 2.1 s lock and the lock is the only\nthing measured to cause deaths here. 0% is safest.")

----------------------------------------------------------------------
-- TAB: LIVE
----------------------------------------------------------------------
local l1 = section(T.Live, "Session", true)
local _, setLive = textLabel(l1, "starting...")

task.spawn(function()
    while Window.Window and Window.Window.Parent do
        task.wait(0.4)
        pcall(function()
            local total = ST.press
            local acc = total > 0 and (ST.deflect / total * 100) or 0
            setLive(string.format(
                "state   %s\npress   %d\ndeflect %d  (%.1f%%)\nwhiff   %d\ndeath   %d\nabort   %d\n\nrange %.1f   ping %.0f   lock %.2f s\nlast    %s",
                ST.alive and "Alive" or "Dead",
                total, ST.deflect, acc, ST.whiff, ST.death, ST.abort,
                ST.range, ST.ping, ST.lock, tostring(ST.last)
            ))
        end)
    end
end)

btn(l1, "resetStats", {
    Text = "Reset Stats",
    Callback = function()
        ST.press, ST.deflect, ST.whiff, ST.death, ST.abort = 0, 0, 0, 0, 0
    end,
})

local l2 = section(T.Live, "Tuning", false)
textLabel(l2, "The settings that matter most are fps cap and the press\nwindow. FPS is already pushed to 240 on load; at 60 fps the\nreaction granularity is 16.7 ms, at 240 it is 4.2 ms.")

chk(l2, "fflags", {
    Label = "Apply FPS cap on reload",
    Value = C.fflags,
    Callback = function(_, v) C.fflags = v end,
})

sld(l2, "maxPressDist", {
    Label = "Max Press Distance (studs)",
    Value = C.maxPressDist,
    MinValue = 30,
    MaxValue = 90,
    Format = "%.0f",
    Callback = function(_, v) C.maxPressDist = v end,
})

sld(l2, "ttrHi", {
    Label = "Press Window Late Edge (s)",
    Value = C.ttrHi,
    MinValue = 0.10,
    MaxValue = 0.30,
    Format = "%.3f",
    Callback = function(_, v) C.ttrHi = v end,
})

----------------------------------------------------------------------
-- TAB: ABOUT
----------------------------------------------------------------------
UI.about(T.About, {
    game = "Blade Ball",
    tagline = "Distance-slope autoparry on genuine input.",
    build = "v64  ·  placeId 15234596844",
    what = {
        "Presses F through VirtualInputManager, the same path a keyboard uses.",
        "Predicts contact from the least-squares slope of ball DISTANCE, so curving balls need no separate curve model.",
        "One press per ball pass, target must hold before it counts, and a deflected ball re-arms only after it leaves.",
        "A DEATH is only counted when health actually drops; end-of-round is logged separately.",
    },
    notes = {
        "Never fires Remotes.ParryAttempt directly - that is kick 267 (hsh-p3).",
        "Whiff Rate adds a deliberate missed parry, which costs a 2.1 s lock. Default 0.",
        "Cooldown can never go below the 550 ms shield.",
        "Controls: Ctrl+U toggles this window (library default).",
        "DWYOR - do with your own risk. Automating can get the account banned; that account is your responsibility.",
    },
    controls = "Ctrl+U  show / hide window",
})

BUILDING = false

-- Expose the widget handles for console inspection / future keybinds.
api.ui = S.ui
api.controls = S.controls

return api
