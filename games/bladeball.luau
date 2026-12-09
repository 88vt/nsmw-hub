--[[
    NSMW  ·  Blade Ball  ·  v65
    ------------------------------------------------------------------
    Autoparry on genuine input. Every press is a real F key event through
    VirtualInputManager -> UserInputService, so SwordsController handles it
    exactly like a keyboard press. Remotes.ParryAttempt is never touched:
    that is the hotbar-button path and it is kick 267 (hsh-p3). The F key
    path runs through the PRY module instead, which is why it is not the
    same code path the anti-cheat rejects.

    DWYOR - do with your own risk. Automating a Roblox game can get the
    account banned and that decision is yours alone.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local UIS = game:GetService("UserInputService")
local Stats = game:GetService("Stats")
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

    -- timing model (verified against live data)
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
    -- Ceiling for a fast ball that has been observed travelling STRAIGHT for
    -- long enough to trust the projection. 55 studs is only ~0.12 s of travel
    -- at 380 sps on the client, which is already past impact on the server, so
    -- a ball that fast must be committed to from further out. The earlier
    -- attempt at this (v65 r12) whiffed at 85 studs because it trusted a single
    -- instantaneous velocity sample on a ball that then curved away; this one
    -- additionally requires slope-vs-instant agreement over time.
    fastPressDist    = 55,
    -- The rendered ball lags the server by a fixed amount that has nothing to
    -- do with ping: the client interpolates the replicated position, so at
    -- 330-400 sps the ball shown 40-55 studs out is already ~20-40 studs out
    -- on the server. Measured from the log: every press that died did so
    -- 30-80 ms after the press, while every successful deflect reached its
    -- minimum 130-275 ms after the press - the window's late edge was simply
    -- past the server-side impact. This is applied scaled by ball speed
    -- (fast balls cover more ground per unit of lag).
    renderLag        = 0.07,
    latPad           = 0.0,
    -- Close-range commit press (historical). The idea was that a curving ball
    -- which orbits at 20-33 studs has one moment where its instantaneous
    -- velocity points at us. Measured live over several runs, committing on
    -- that instant was a whiff factory: every such press ended with the ball
    -- 14-17 studs away (a miss), and the 2.1 s lock that followed is what got
    -- us killed by the NEXT ball. The commit path is therefore gone; only
    -- commitLead survives, used as the "does it really arrive" bound by the
    -- clash path.
    commitDist       = 40,
    commitLead       = 0.32,
    fastLead         = 0.10,

    -- tier 1
    parryDistance    = 0,    -- 0 -> read workspace PARRY_RANGE
    cooldownMs       = 550,
    minReactionMs    = 0,
    pingOverride     = 0,    -- 0 -> auto
    jitter           = 0.0,  -- seconds, +/- on the press time
    skipChance       = 0.0,  -- 0..1 deliberate whiff rate
    cooldownJitterPct = 0,   -- % applied to the gap between presses

    -- modes
    pressMode        = "Predictive",  -- Predictive | Reactive
    triggerTime      = 0.10,          -- Reactive: press when ball is this close (s)

    -- clash / close range
    clashSpam        = true,
    clashDist        = 22,
    clashEnemyDist   = 16,

    -- spam
    manualSpamKey    = Enum.KeyCode.X,
    autoSpam         = false,
    autoSpamDist     = 26,
    spamIntervalMs   = 560,

    -- ability
    autoAbility      = false,
    abilityMode      = "Defensive",   -- Off | Defensive | Any
    abilityDist      = 48,
    abilityMinSpeed  = 110,

    -- visuals (local only)
    espPlayers       = false,
    espAbility       = true,
    espBalls         = false,
    espMaxDist       = 320,

    -- cosmetics (local only)
    korblox          = false,
    headless         = false,
    fakeStreak       = false,
    fakeStreakValue  = 999,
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
-- state
-- =====================================================================

local ST = {
    press = 0, deflect = 0, whiff = 0, death = 0, abort = 0,
    spam = 0, clash = 0, ability = 0, rejected = 0, panic = 0,
    ping = 0, lock = 0, range = C.parryDistance, last = "-", alive = false,
    mode = "Predictive",
    byReason = {},
}

local function bump(reason, field, n)
    local t = ST.byReason[reason]
    if not t then t = {}; ST.byReason[reason] = t end
    t[field] = (t[field] or 0) + (n or 1)
end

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

-- Clearing must happen in place. Replacing getgenv().BBLOG with a new table
-- leaves this build writing into the old one, which is what made a cleared log
-- look empty while the engine was still logging.
local function clearLog()
    table.clear(LOG)
    ST.last = "-"
end

-- =====================================================================
-- teardown the previous build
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
local lastPressInfo = nil
local deathHits = 0      -- incremented by Humanoid.Died, drained by the engine

-- connections owned by this build; all dropped by unload()
local CONNS = {}
local function track(conn)
    if conn then CONNS[#CONNS + 1] = conn end
    return conn
end

-- =====================================================================
-- latency (smoothed)
-- =====================================================================

-- BASE_LAT is the one-way latency at which TTR_LO/TTR_HI were tuned (49 ms
-- ping). Only the EXCESS latency is compensated, so a healthy connection keeps
-- the measured window and a laggy one presses earlier by exactly the extra
-- delay.
local BASE_LAT = 0.025
local latency = BASE_LAT
local pingMs = 0
local pingSamples = {}

local function refreshPing()
    if C.pingOverride > 0 then
        pingMs = C.pingOverride
        latency = math.clamp(pingMs / 2000, 0.015, 0.15)
        ST.ping = pingMs
        return
    end
    local ok, p = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(p) == "number" and p > 0 then
        pingSamples[#pingSamples + 1] = p
        if #pingSamples > 8 then table.remove(pingSamples, 1) end
        -- median keeps a single spike from moving the press window
        local s = table.clone(pingSamples)
        table.sort(s)
        local med = s[math.floor(#s / 2) + 1] or p
        pingMs = med
        latency = math.clamp(pingMs / 2000, 0.015, 0.15)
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

local function charAttr(name)
    local ch = lp.Character
    if not ch then return nil end
    local ok, v = pcall(function() return ch:GetAttribute(name) end)
    return ok and v or nil
end

-- Humanoid.Died is the one signal the client always sees when it is killed.
-- The heartbeat samples every few ms, which can miss a character that is
-- reparented in the same frame, so the hook is the primary death counter.
-- CharacterAdded can fire before the Humanoid exists, so this waits for it.
local hookedHum = nil
local function hookDeath(ch)
    if not ch then return end
    task.spawn(function()
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if not hum then
            hum = ch:WaitForChild("Humanoid", 5)
        end
        if not hum or hum == hookedHum then return end
        hookedHum = hum
        hum.Died:Connect(function()
            deathHits = deathHits + 1
        end)
    end)
end

track(lp.CharacterAdded:Connect(function(ch)
    hookDeath(ch)
end))
if lp.Character then hookDeath(lp.Character) end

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

-- ability hotkey is read from the hotbar label, because the player may have
-- rebound it. Default in game is Q.
local function abilityKey()
    local ok, key = pcall(function()
        local hb = lp.PlayerGui and lp.PlayerGui:FindFirstChild("Hotbar")
        local ab = hb and hb:FindFirstChild("Ability")
        local hk = ab and ab:FindFirstChild("HotkeyFrame")
        local t = hk and hk:FindFirstChildOfClass("TextLabel")
        if t and t.Text and #t.Text > 0 then
            local k = Enum.KeyCode[t.Text]
            if k then return k end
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

local function equippedAbility()
    local ok, v = pcall(function() return lp:GetAttribute("CurrentlyEquippedAbility") end)
    return ok and v or nil
end

local DEFENSIVE = {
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
}

local P2W = {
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

-- How long the ball's horizontal direction has stayed constant, in seconds.
-- `hist` only stores ball-to-player DISTANCE, so direction is tracked in the
-- per-ball state instead: each frame the horizontal direction of the relative
-- velocity is compared against the direction held so far, and the timestamp is
-- reset whenever it turns by more than ~5 degrees. This is what distinguishes
-- a genuinely straight fast ball (safe to commit to from far out) from one that
-- happens to be pointing at us this frame and then curves away - the failure
-- mode behind the 83-89 stud whiffs in r12 and r18.
local COS_STRAIGHT = 0.996  -- cos(5 deg)
local function straightFor(st, relV, now)
    local sp = relV.Magnitude
    if sp < 1 then return 0 end
    local u = relV / sp
    if not st.dir then
        st.dir = u
        st.dirSince = now
        return 0
    end
    if st.dir:Dot(u) >= COS_STRAIGHT then
        return now - st.dirSince
    end
    st.dir = u
    st.dirSince = now
    return 0
end

-- How far away a ball may be and still be pressed. Kept as a hard cap: measured
-- live, raising it to 84-97 studs for fast balls produced whiffs where the
-- pressed ball never got closer than 16-20 studs - a ball that looks like it is
-- inbound at that range can still curve away, and the 2.1 s lock that follows
-- is what actually gets us killed. A 600 sps ball at 55 studs is still 0.08 s
-- out, so the cap needs no speed scaling.
local function pressCap(speed, fastOk)
    if fastOk then return C.fastPressDist end
    return C.maxPressDist
end

-- =====================================================================
-- result tracking
-- =====================================================================
local function resolve(now, r, h)
    if not pending then return end
    local b = pending.ball
    if not b then pending = nil return end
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
    if not rebound and not gone and now - pending.t < (pending.life or 1.2) then return end
    local range = pending.range

    -- A dead character has no Humanoid, so h.Health cannot be read. Any health
    -- loss is recorded by the independent DEATH detector as the single source
    -- of truth; here we just abandon the press.
    local lost = h and h.Health < pending.hp - 0.5
    local inRange = pending.minD <= range + C.contactMargin
    -- Reaching parry range only counts if the shield was still active at that
    -- moment. Measured: pressing 800 ms early still ends with the ball passing
    -- through the 12-stud band (and killing us), which was being logged as a
    -- "deflect" while the death happened. The shield is 0.5 s, so a ball that
    -- only reaches range after that is a miss, not a parry.
    local inWindow = inRange and (pending.tMin - pending.t) <= C.shield + 0.05
    if lost or (not h) then
        ST.abort = ST.abort + 1
        bump(pending.reason, "abort")
        L(string.format("RESULT ABORT d0=%.0f min=%.0f (character gone)", pending.d0, pending.minD))
        local st = bstate[b]
        if st then st.handled = false end
    elseif inWindow then
        -- The ball entered parry range while our shield was up. That IS the
        -- result; waiting for a rebound mislabels a slow ball as a whiff when
        -- the sampling window is short.
        ST.deflect = ST.deflect + 1
        bump(pending.reason, "deflect")
        -- The distance history describes the ball's INBOUND leg. After the
        -- bounce that history is a lie: the slope still says "closing" while
        -- the ball is flying away. Measured in r15 - a ball deflected at min=9
        -- was pressed again 0.4 s later and ended at min=14 (a whiff plus a
        -- 2.1 s lock) purely from the pre-bounce slope. Drop it so the next
        -- estimate is built from post-bounce samples only. The direction
        -- history is stale for the same reason: pre-bounce straightness says
        -- nothing about the return leg.
        hist[b] = nil
        local dst = bstate[b]
        if dst then
            dst.dir = nil
            -- The ball can stay "targeted at us" across the bounce (it is still
            -- our ball, returning). `tgtSince` therefore survived the deflect and
            -- let the far-press gate believe we had owned this target for 0.35 s
            -- when in fact the return leg was one frame old. Reset it so the
            -- extended cap cannot be used on a fresh inbound leg.
            dst.tgtSince = now
        end
        -- Re-arm at the shield edge, exactly like v64 (which measured 0 deaths
        -- in 80 s). An earlier version of this re-armed immediately (+0.10 s)
        -- on the theory that a rally ball returns in ~300 ms. Live, that made
        -- the script press a ball that was still flying AWAY after the bounce:
        -- every death in that run was a press 60-600 ms after a DEFLECT.
        readyAt = pending.t + 0.12
        L(string.format("RESULT DEFLECT d0=%.0f min=%.0f dt=%.0fms%s", pending.d0, pending.minD, (pending.tMin - pending.t) * 1000, rebound and " rebound" or (gone and " gone" or "")))
    elseif not pending.strict then
        -- spam / clash / panic presses are made on purpose without a timing
        -- prediction, so "did it reach range" is not a verdict on the model.
        -- Do not invent a whiff (and its 2.1 s lock) out of them.
        bump(pending.reason, "spam")
        L(string.format("RESULT SPAM min=%.0f d0=%.0f", pending.minD, pending.d0))
    else
        ST.whiff = ST.whiff + 1
        bump(pending.reason, "whiff")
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
    Clash = {
        ttrLo = 0.06, ttrHi = 0.20, maxPressDist = 40, cooldownMs = 550,
        minReactionMs = 0, jitter = 0.010, skipChance = 0.0, cooldownJitterPct = 8,
    },
}

local function applyPreset(name)
    local p = PRESETS[name]
    if not p then return false end
    for k, v in pairs(p) do C[k] = v end
    if name == "Clash" then C.clashSpam = true; C.clashDist = 22 end
    ST.last = "preset " .. name
    return true
end

-- =====================================================================
-- manual spam key (hold)
-- =====================================================================

local spamHeld = false
track(UIS.InputBegan:Connect(function(input, gp)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == C.manualSpamKey then
        spamHeld = true
    end
end))
track(UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == C.manualSpamKey then
        spamHeld = false
    end
end))

-- =====================================================================
-- engine
-- =====================================================================

-- Judge an unresolved press before a new one is allowed. A press that never
-- reached range is a whiff and the server lock is real, so mashing again would
-- only pile rejected input on top of a lock we already owe.
local function settlePending(now, nextBall)
    if not pending then return true end
    -- A press on the SAME ball cannot be replaced while its shield is still
    -- running, but once the shield has expired the press is over: holding the
    -- slot on a ball that is still in flight made the second attempt (after a
    -- curve) impossible, which is the failure this whole block exists for.
    if pending.ball == nextBall and now - pending.t <= C.shield then return false end
    local reached = pending.minD <= pending.range + C.contactMargin
    if reached then
        bump(pending.reason, "ok")
        L(string.format("SUPERSEDED ok min=%.0f after %.0fms", pending.minD, (now - pending.t) * 1000))
    else
        lockUntil = pending.t + C.whiffLock
        ST.whiff = ST.whiff + 1
        bump(pending.reason, "whiff")
        L(string.format("SUPERSEDED whiff min=%.0f after %.0fms -> lock", pending.minD, (now - pending.t) * 1000))
        local ost = bstate[pending.ball]
        if ost then ost.handled = false end
    end
    pending = nil
    return true
end

-- One press gate for every mode. Returns true when the press was accepted.
local function tryPress(now, b, r, h, reason, d0, st, interval, ttr)
    if not C.enabled then return false end
    -- Spam is a probe, so it is allowed to fire while a Predictive press is
    -- still in flight, but it never claims or replaces that press's slot.
    if reason ~= "manual" and reason ~= "autospam" then
        if pressing or now <= lockUntil or now <= readyAt or now <= nextPressAt then return false end
    end
    if pressing then return false end
    if not settlePending(now, b) then return false end
    if not press() then return false end
    ST.press = ST.press + 1
    pressAt = now
    readyAt = now + C.shield
    local cd = math.max(C.shield, interval or (C.cooldownMs / 1000))
    if C.cooldownJitterPct > 0 then
        cd = cd * (1 + (math.random() * 2 - 1) * C.cooldownJitterPct / 100)
    end
    nextPressAt = now + math.max(C.shield, cd)
    -- Spam presses are cheap probes, not commitments: they must not own the
    -- pending slot or the 0.55 s cooldown. Measured: an auto-spam press at d=10
    -- occupied `pending`, the real Predictive press for the same ball was then
    -- refused ("pressed already"), and the death followed 50 ms later. Spam now
    -- presses and returns, leaving the parry engine free to do its job.
    if reason == "manual" or reason == "autospam" then
        bump(reason, "spam")
        ST.spam = ST.spam + 1
        lastPressInfo = string.format("%s d0=%.0f", reason, d0 or 0)
        L(string.format("PRESS[%s] d=%.0f (probe, no slot)", reason, d0 or 0))
        return true
    end
    bump(reason, "press")
    if b and r and h then
        pending = { ball = b, t = now, d0 = d0, minD = d0, tMin = now, hp0 = h.Health, hp = h.Health, range = C.parryDistance,
            reason = reason,
            strict = (reason == "Predictive" or reason == "Reactive"),
            -- How long to watch this press before judging it. Long enough for a
            -- slow ball to actually arrive, capped so a stalled ball cannot
            -- hold the slot.
            life = math.clamp(d0 / math.max(40, b.AssemblyLinearVelocity.Magnitude) + 0.30, 0.45, 1.5) }
        if st then st.handled = true; st.handledAt = now end
        lastPressInfo = string.format("%s d0=%.0f v=%.0f", reason, d0, b.AssemblyLinearVelocity.Magnitude)
        L(string.format("PRESS[%s] d=%.0f ttr=%.2f |v|=%.0f from=%s", reason, d0, ttr or 0, b.AssemblyLinearVelocity.Magnitude, tostring(b:GetAttribute("from"))))
    else
        L(string.format("PRESS[%s] blind", reason))
    end
    return true
end

local lastAbilityAt = 0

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
    ST.mode = C.pressMode

    -- Round bookkeeping. A health drop is NOT counted as a death here: the
    -- authoritative signal is the death animation / zero health below. This
    -- block only records round resets so the log is readable.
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

    -- Character death. Humanoid.Died is the authoritative signal and the only
    -- one used for the counter: a round ending also removes the character, and
    -- the workspace.Dead entry appears for both, so neither of those is a death.
    -- Died fires once per life, so it needs no debounce of its own.
    if deathHits > 0 then
        ST.death = ST.death + 1
        L(string.format("DEATH pending=%s press=%s", pending and "yes" or "no", tostring(lastPressInfo)))
        for i = 1, math.min(#prevNear, 3) do
            local e = prevNear[i]
            L(string.format("  near d=%.0f tgt=%s v=%.0f", e[1], tostring(e[2]), e[3]))
        end
    end
    deathHits = 0

    -- blocked by the game itself: the client refuses to start a parry while
    -- Stunned / DoNotParry / charging adrenaline. Pressing there is a wasted
    -- input, so wait it out.
    local blocked = charAttr("Stunned") == true or charAttr("DoNotParry") == true

    table.clear(lastNear)
    local cand, candT, candNet, candSt = nil, math.huge, nil, nil
    local nFast, nTgt, nLate, nBlocked = 0, 0, 0, 0
    local clashBall, clashSt, clashD = nil, nil, math.huge
    local spamBall, spamSt, spamD = nil, nil, math.huge
    local panicBall, panicSt, panicD = nil, nil, math.huge
    -- how many balls are inbound on us at all. Pressing early is only safe when
    -- nothing else can steal the shield in the meantime.
    local inbound = 0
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

                if isTgt then
                    if not st.wasTgt then
                        st.wasTgt = true
                        st.tgtSince = now
                        -- The distance history is collected for EVERY ball, target
                        -- or not. When a ball switches its target to us, the last
                        -- ~250 ms of samples belong to its previous trajectory
                        -- (usually outbound from someone else), and the least
                        -- squares slope built from them describes the OLD motion.
                        -- targetStable only waits 80 ms but fitWindow is 250 ms, so
                        -- the first estimate after acquisition was polluted. Clear
                        -- it so the first fit is made only of post-acquisition
                        -- samples.
                        hist[b] = nil
                        -- Direction history is also stale: the ball was flying
                        -- on its old course, so any "straight for X s" claim
                        -- built before this moment is about the wrong
                        -- trajectory.
                        st.dir = nil
                        st.dirSince = now
                    end
                else
                    st.wasTgt = false
                    st.handled = false
                end

                if st.handled and d > C.rearmDist then
                    st.handled = false
                end
                -- Time-based re-arm. This is the bug behind every unexplained
                -- death: one press was spent while a curving ball was still
                -- far out, the shield expired, the ball turned back in - and
                -- `handled` was still true, so the only ball that mattered
                -- could never be pressed again until it went past rearmDist
                -- (which it never does once it is diving at us).
                if st.handled and st.handledAt and now - st.handledAt > C.shield
                    and not (pending and pending.ball == b) then
                    st.handled = false
                end

                if d < 60 then
                    lastNear[#lastNear + 1] = { d, isTgt, v.Magnitude }
                end

                -- clash candidate: a ball that is ours, close, and still coming.
                -- A ball parked in front of us at 9 studs is not a threat and
                -- pressing at it only burns the cooldown.
                -- Relative velocity, computed once and used by every consumer in
                -- this iteration: the candidate pickers below, the closing speed
                -- and the closest-approach projection. Using raw ball velocity for
                -- some of them and relative velocity for others made them disagree
                -- whenever the character moved - a ball that was closing because WE
                -- ran into it looked like an inbound threat to one estimator and
                -- not to the other.
                local pv = Vector3.new(0, 0, 0)
                if r then
                    local a = r.AssemblyLinearVelocity
                    pv = Vector3.new(a.X, 0, a.Z)
                end
                local relV = Vector3.new(v.X - pv.X, 0, v.Z - pv.Z)
                local toUs = d > 0.5 and (flat - me).Unit or Vector3.new()
                local approachV = -toUs:Dot(relV)
                -- Direction tracking runs every frame for every ball, from the
                -- moment we see it, so that by the time a fast ball becomes
                -- pressable we already know whether it has been flying straight.
                local straightDur = straightFor(st, relV, now)
                if isTgt and d <= C.clashDist and approachV > C.minClosing * 0.5 and d < clashD then
                    clashBall, clashSt, clashD = b, st, d
                end
                -- panic candidate: ours, inside contact range, inbound, never pressed
                if isTgt and not st.handled and approachV > 0 and d <= range + C.contactMargin and d < panicD then
                    panicBall, panicSt, panicD = b, st, d
                end
                -- auto spam candidate: ours, inbound, and still FAR ENOUGH that the
                -- shield would be up when it arrives. Pressing at contact range is
                -- already too late (server ball leads the client) - measured, every
                -- auto-spam press at d=10 ended in a death 50 ms later. Spam exists
                -- to cover the gap between cooldowns, not to replace the parry.
                if isTgt and approachV > 0 and d < spamD
                    and d <= C.autoSpamDist and d > range + C.contactMargin then
                    spamBall, spamSt, spamD = b, st, d
                end
                -- count everything heading at us, not just the chosen candidate
                if isTgt and approachV > C.minClosing * 0.4 and d < 120 then
                    inbound = inbound + 1
                end

                if d < 120 and v.Magnitude > C.minClosing then
                    local closing, decreasing, net = sample(b, d, now)
                    local inst = approachV

                    -- Projected closest approach in the flat plane, using relative
                    -- velocity. A ball whose line passes well outside parry range is
                    -- not going to hit us even if the distance is shrinking.
                    -- Measured: pressing such a ball at 84 studs ended at min=16-20
                    -- studs - a whiff and a 2.1 s lock.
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
                    -- Confidence in the projection, not a boolean. 1.0 = the ball
                    -- line passes through the centre of parry range, 0 = it passes
                    -- contactMargin outside it. Gates far presses: a ball whose
                    -- line misses parry range entirely is the measured WHIFF
                    -- (d=52, 241 sps, min=20 studs), while a ball that merely
                    -- grazes the edge is still parryable.
                    local missConf = math.clamp(
                        (range + C.contactMargin - missD) / (range * 0.5), 0, 1)
                    local willHit = missD <= range - 3.0

                    if (closing and closing > C.minClosing) or inst > C.minClosing then
                        nFast = nFast + 1
                        if isTgt then nTgt = nTgt + 1 end

                        local stable = isTgt
                            and (now - st.tgtSince >= math.min(C.targetStable, C.stableNear + d / 400))
                        if stable then
                            if st.handled then
                                nBlocked = nBlocked + 1
                            elseif C.pressMode == "Reactive" then
                                -- Triggerbot. Same quantity as Predictive - time
                                -- until the ball reaches parry range - but with a
                                -- single late threshold instead of a window. A
                                -- pure distance trigger is not usable: at 106 sps
                                -- the replicated position is already ~3 studs
                                -- stale, so "13 studs" is really 10 and the press
                                -- lands after the ball. Leading by time fixes it.
                                -- Reactive now requires BOTH estimators to agree
                                -- the ball is inbound: the slope-based `closing`
                                -- AND the instantaneous `inst` must be positive
                                -- and above minClosing. Before, `decreasing` (a
                                -- two-sample comparison) could be true while `inst`
                                -- was already negative (ball had started curving
                                -- away), and the press would fire on stale history.
                                local est0 = math.max(closing or 0, inst)
                                if inst > C.minClosing and (closing or 0) > C.minClosing and decreasing ~= false then
                                    local t0 = (d - range) / est0
                                    -- A rally ball accelerates hard: 113 -> 251 sps
                                    -- inside two seconds. A fixed lead is therefore
                                    -- late on the later hits, so the lead grows with
                                    -- speed and is capped just under the shield.
                                    local lead = math.clamp(C.triggerTime + (est0 - 100) / 1200, C.triggerTime, C.shield - 0.30)
                                    local thr = lead + (latency - BASE_LAT) * math.clamp(est0 / 250, 0, 1) + C.latPad
                                    if t0 <= thr and t0 >= 0.02
                                        and d <= pressCap(est0) and not blocked then
                                        if t0 < candT then
                                            cand, candT, candNet, candSt = b, t0, net, st
                                        end
                                    end
                                end
                            else
                                local approaching = decreasing ~= false
                                local netFloor = math.min(C.minNet, math.max(4, inst * 0.35))
                                if net and net < netFloor then approaching = false end
                                local curvOk = true
                                if inst > 0 then
                                    -- Curvature check must use the HORIZONTAL
                                    -- relative velocity only. The old code used
                                    -- full 3D `v`, so a ball with a strong Y
                                    -- component (a lob) looked like it was
                                    -- curving laterally when it was going
                                    -- straight in the X/Z plane.
                                    local lateral = (relV + toUs * inst).Magnitude
                                    curvOk = lateral <= inst * C.curveMax
                                end
                                if approaching and curvOk then
                                    -- Smoothed estimator: blend the slope-based
                                    -- closing speed with the instantaneous relative
                                    -- closing speed. `math.max` always picks the
                                    -- optimistic (faster) value, which makes TTR
                                    -- too small and presses early. A blend is
                                    -- stabler - BUT when the history was just
                                    -- cleared (new target acquisition), `closing`
                                    -- is nil and the blend must fall back to
                                    -- `inst` ALONE, not to inst/2: halving a
                                    -- 392 sps ball's closing speed doubles its
                                    -- TTR and the press arrives after impact
                                    -- (measured: 2 deaths at v=317/392 in r15).
                                    local est
                                    if closing then
                                        -- A rally ball accelerates hard (measured
                                        -- 113 -> 251 sps in two seconds), and a
                                        -- blend of slope and instantaneous speed
                                        -- UNDERSTATES an accelerating ball: the
                                        -- slope is averaged over older, slower
                                        -- samples. That produced the r21 deaths -
                                        -- pressed at ttr 0.11-0.13 and dead 40-50 ms
                                        -- later, i.e. the ball arrived at roughly
                                        -- twice the predicted rate. When the
                                        -- instantaneous speed clearly exceeds the
                                        -- slope, the ball is speeding up, so trust
                                        -- the instantaneous value.
                                        if inst > closing * 1.15 then
                                            est = inst
                                        else
                                            est = closing * 0.5 + inst * 0.5
                                        end
                                    else
                                        est = inst
                                    end
                                    if est > C.minClosing then
                                        local t = (d - range) / est
                                        -- Latency shift. The client's ball position
                                        -- lags the server by roughly one-way ping,
                                        -- but that only matters for a fast ball: a
                                        -- 45 sps ball moves 4 studs in 100 ms while
                                        -- a 400 sps ball moves 40. Applying the full
                                        -- ping shift to every ball was measured to
                                        -- break slow shots badly - with a 233 ms
                                        -- ping spike the window slid to 0.29-0.39 s
                                        -- and pressed a 28-stud, 45 sps ball that
                                        -- never arrived (whiff + 2.1 s lock).
                                        local speedK = math.clamp(est / 250, 0, 1)
                                        -- renderLag compensates the fact that the
                                        -- client shows the ball behind the server.
                                        -- It must only apply to genuinely FAST balls:
                                        -- applied to a 115-170 sps ball it pushed the
                                        -- window to ttr 0.15-0.23 and produced 5
                                        -- whiffs in one run (balls that curved and
                                        -- passed 12-16 studs wide). The measured
                                        -- deaths it fixes were all 290-400 sps, and
                                        -- the timing evidence says the shift must be
                                        -- FULL by 300 sps: a 311 sps ball pressed at
                                        -- the old window (d=44) reached the server
                                        -- only ~12 studs out and killed 40 ms later,
                                        -- while every successful deflect reached its
                                        -- closest point 157-212 ms after the press.
                                        local lagK = math.clamp((est - 200) / 100, 0, 1)
                                        local shift = (latency - BASE_LAT) * speedK + C.renderLag * lagK
                                        local lo = math.max(0.03, C.ttrLo + shift)
                                        local hi = math.min(0.40, C.ttrHi + shift)
                                        -- Fast straight balls are lost at the LATE edge:
                                        -- measured deaths ~100 ms after a press made at
                                        -- d=53 ttr=0.13 v=280-350, i.e. the client's
                                        -- rendered position lags the server enough that
                                        -- the normal window presses after arrival. The
                                        -- shield is 0.5 s, so pressing earlier is free
                                        -- UNLESS the ball curves away and never arrives -
                                        -- which is exactly what `willHit` rules out. A
                                        -- projected miss inside parry range is the only
                                        -- condition for the wider window; everything else
                                        -- keeps the normal one.
                                        local straightFast = willHit and est > 330
                                            and v.Magnitude > 330 and curvOk
                                            and (not net or net > est * 0.5)
                                        -- Closest approach as a confidence score,
                                        -- not just a boolean for fast balls. A ball
                                        -- whose projected line runs through the
                                        -- MIDDLE of parry range is safe to press
                                        -- earlier than one that only grazes the
                                        -- edge, because the shield stays up while
                                        -- it travels. That lead is graded by
                                        -- missConf and only starts above 250 sps,
                                        -- where the client/server gap is large
                                        -- enough to matter. dCap is untouched, so
                                        -- this cannot recreate the far-press
                                        -- whiffs that were measured at 75+ studs.
                                        local hiEff = hi
                                        if est > 330 and missConf > 0.55 then
                                            local lead = (missConf - 0.55) * 0.55
                                                * math.clamp((est - 330) / 120, 0, 1)
                                            hiEff = math.min(C.shield - 0.10, hi + lead)
                                        end
                                        -- A very slow ball that stalls (measured: 65 sps
                                        -- pressed at 21 studs reached range only after
                                        -- 632 ms, i.e. after the 0.5 s shield) must not
                                        -- be pressed from range. Only press it up close.
                                        local slowOk = est > 80 or d <= range * 2.0
                                        if C.minReactionMs > 0 then
                                            local wait = (C.minReactionMs / 1000) - (now - st.tgtSince)
                                            if wait > 0 and wait <= (t - lo) then
                                                lo = math.max(lo, t + 0.001)
                                            end
                                        end
                                        -- The extended cap is only for a ball that
                                        -- has PROVEN it is straight, not one that
                                        -- merely looks straight right now. It needs
                                        -- willHit (projection through parry
                                        -- range), curvOk (horizontal lateral speed
                                        -- small vs closing), slope-vs-instant
                                        -- agreement, AND a direction history that
                                        -- has stayed within a few degrees for
                                        -- >= 0.12 s. r12 (85 studs, one sample)
                                        -- and r18 (83-89 studs, one frame of
                                        -- agreement) both whiffed at exactly this
                                        -- distance: the ball was straight until it
                                        -- was pressed, then turned.
                                        local fastOk = straightFast and missConf >= 0.5
                                            and straightDur >= 0.12
                                            -- ...and only for a target that has been
                                            -- ours long enough to be trusted. Every
                                            -- measured whiff at 83-94 studs was a
                                            -- ball that had just been deflected off
                                            -- us and then re-acquired as a target
                                            -- from far out: the projection was
                                            -- right, but the ball's target changed
                                            -- again before arrival and it sailed
                                            -- past at min=16-18 studs. Requiring
                                            -- 0.35 s of uninterrupted ownership
                                            -- means a far, fast commitment is only
                                            -- made on a ball that has genuinely been
                                            -- coming at us, not one that just
                                            -- bounced off and pointed our way.
                                            and (now - st.tgtSince) >= 0.35
                                        local dCap = pressCap(est, fastOk)
                                        if not blocked and slowOk and d <= dCap and t >= 0.02 then
                                            local take = false
                                            if t >= lo and t <= hiEff then
                                                take = true
                                            elseif straightFast and t < lo and t >= 0.05 then
                                                -- already inside the window on the client:
                                                -- the true ball is even closer than shown
                                                -- and the shield covers the rest. BUT only
                                                -- if there is still time for the press to
                                                -- reach the server before the ball does:
                                                -- the press travels one-way latency, the
                                                -- rendered ball is renderLag behind the
                                                -- server one, so t must cover both plus a
                                                -- margin. Measured r21 deaths: pressed at
                                                -- ttr 0.11-0.13, dead 40-50 ms later -
                                                -- the attempt had not arrived yet.
                                                take = true
                                            end
                                            if take then
                                                -- Smooth version of the old binary
                                                -- missOk gate. Close balls bypass it
                                                -- (a late curve can still hit at
                                                -- that range); far presses must be
                                                -- on a line that passes through
                                                -- parry range.
                                                if d <= range * 1.8 or missConf >= 0.20 then
                                                    if t < candT then
                                                        cand, candT, candNet, candSt = b, t, net, st
                                                    end
                                                else
                                                    nLate = nLate + 1
                                                end
                                            else
                                                nLate = nLate + 1
                                            end
                                        end
                                    end
                                end
                                -- Commit press removed on purpose. Measured over
                                -- several runs: every press it added ended at
                                -- min=14-17 studs, i.e. the ball never actually
                                -- arrived, which the server scores as a WHIFF.
                                -- The 2.1 s lock that follows is then what lets
                                -- the next real ball kill us. A curving ball that
                                -- orbits and turns in is not predictable enough
                                -- to press early; the slope model's silence is
                                -- the correct behaviour.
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

    -- 1. predictive / reactive autoparry
    local fired = false
    if cand and not blocked then
        local t = candT
        if C.jitter > 0 then t = t + (math.random() * 2 - 1) * C.jitter end
        local skip = C.skipChance > 0 and math.random() < C.skipChance
        if not skip then
            local d0 = (Vector3.new(cand.Position.X, r.Position.Y, cand.Position.Z) - r.Position).Magnitude
            if tryPress(now, cand, r, h, ST.mode, d0, candSt, C.cooldownMs / 1000, t) then
                fired = true
            end
        end
    end

    -- 1b. late press: removed. lateBall was never assigned anywhere in the
    -- loop, so this block was dead code. The straightFast early-press path
    -- already covers the "already inside window" case.

    -- 2. panic press: deliberately removed. Measured repeatedly: a ball that
    -- reaches contact range unpressed is already lost - the server ball runs
    -- ~0.1 s ahead of the rendered one, so pressing at d=11 lands after impact.
    -- It also spends the shield and cooldown that the NEXT ball needs. 3 of the
    -- 5 deaths in one measured run were exactly this: DEFLECT, then a panic
    -- press 0.5 s later, then death 30 ms after the panic press.

    -- 3. clash: close-range re-press. A ball already at 10-11 studs is NOT
    -- winnable: measured, every clash press made that close ended in a death
    -- 30-50 ms later (the server ball is already at the target). So a clash
    -- press is only allowed while the ball still has 0.16 s of travel left -
    -- enough for the input round-trip plus the shield - which also keeps it
    -- from duplicating the panic failure.
    if C.clashSpam and clashBall and not blocked and not pending then
        local hv = clashBall.AssemblyLinearVelocity
        local toMe = (Vector3.new(clashBall.Position.X, r.Position.Y, clashBall.Position.Z) - r.Position)
        local closingV = toMe.Magnitude > 0.5 and -(toMe.Unit):Dot(hv) or 0
        local tc = closingV > C.minClosing and (clashD - range) / closingV or math.huge
        if closingV > C.minClosing and tc >= 0.16 and tc <= C.commitLead and clashD <= C.clashDist then
            if tryPress(now, clashBall, r, h, "clash", clashD, clashSt, C.cooldownMs / 1000) then
                ST.clash = ST.clash + 1
            end
        end
    end

    -- 4. manual spam: the player is holding the key
    if spamHeld and not blocked then
        tryPress(now, spamBall, r, h, "manual", spamD, spamSt, C.spamIntervalMs / 1000)
    end

    -- 5. auto spam: blind press rate while a ball is on us
    if C.autoSpam and spamBall and not blocked then
        tryPress(now, spamBall, r, h, "autospam", spamD, spamSt, C.spamIntervalMs / 1000)
    end

    -- 6. auto ability: cast our own defensive ability when a fast ball is on us
    if C.autoAbility and C.abilityMode ~= "Off" and spamBall and not blocked then
        local speed = spamBall.AssemblyLinearVelocity.Magnitude
        local allowed = C.abilityMode == "Any" or DEFENSIVE[equippedAbility() or ""] == true
        if allowed and spamD <= C.abilityDist and speed >= C.abilityMinSpeed
            and now - lastAbilityAt > 1.0 and abilityReady() then
            lastAbilityAt = now
            local key = abilityKey()
            task.defer(function()
                pcall(function() VIM:SendKeyEvent(true, key, false, game) end)
                task.delay(0.05, function()
                    pcall(function() VIM:SendKeyEvent(false, key, false, game) end)
                end)
            end)
            ST.ability = ST.ability + 1
            L(string.format("ABILITY %s d=%.0f v=%.0f", tostring(equippedAbility()), spamD, speed))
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
        L(string.format("diag %s mode=%s fast=%d tgt=%d late=%d blk=%d ping=%.0f lock=%.1f",
            r and "Alive" or "Dead", C.pressMode, nFast, nTgt, nLate, nBlocked, pingMs, math.max(0, lockUntil - now)))
    end
end)

L("autoparry v65 mode=" .. C.pressMode .. " ttr=" .. C.ttrLo .. "-" .. C.ttrHi .. " dist=" .. string.format("%.1f", C.parryDistance) .. " cd=" .. C.cooldownMs .. " clash=" .. tostring(C.clashSpam))

-- =====================================================================
-- visuals (local only)
-- =====================================================================

local ESP = { conn = nil, items = {}, active = false }

local function newDrawing(class, props)
    local ok, d = pcall(function() return Drawing.new(class) end)
    if not ok or not d then return nil end
    if props then
        for k, v in pairs(props) do pcall(function() d[k] = v end) end
    end
    return d
end

local function espItem(plr)
    local it = ESP.items[plr]
    if it then return it end
    it = {
        name = newDrawing("Text", { Size = 15, Center = true, Outline = true, Color = Color3.fromRGB(240, 240, 240) }),
        abil = newDrawing("Text", { Size = 13, Center = true, Outline = true, Color = Color3.fromRGB(120, 200, 255) }),
    }
    ESP.items[plr] = it
    return it
end

local function espRemove(plr)
    local it = ESP.items[plr]
    if not it then return end
    for _, d in pairs(it) do pcall(function() d:Remove() end) end
    ESP.items[plr] = nil
end

local function espClear()
    for plr in pairs(ESP.items) do espRemove(plr) end
    ESP.items = {}
end

local ballDraw = nil

local function espTick()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local myRoot = root()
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
                    if hum then hp = string.format("%.0f", hum.Health) end
                    nameText.Text = string.format("%s  [%s]  %dm", plr.Name, hp, math.floor((head.Position - myPos).Magnitude))
                    nameText.Position = Vector2.new(sp.X, sp.Y - 20)
                    nameText.Visible = onScreen
                    nameText.Color = plr.TeamColor and plr.TeamColor.Color or Color3.fromRGB(240, 240, 240)
                elseif nameText then
                    nameText.Visible = false
                end
                if C.espAbility and abilText then
                    local a = plr:GetAttribute("CurrentlyEquippedAbility")
                    if a and #a > 0 then
                        abilText.Text = tostring(a)
                        abilText.Color = P2W[a] and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(140, 220, 255)
                        abilText.Position = Vector2.new(sp.X, sp.Y - 4)
                        abilText.Visible = onScreen
                    else
                        abilText.Visible = false
                    end
                elseif abilText then
                    abilText.Visible = false
                end
            else
                if it.name then it.name.Visible = false end
                if it.abil then it.abil.Visible = false end
            end
        end
    else
        for plr, it in pairs(ESP.items) do
            if it.name then it.name.Visible = false end
            if it.abil then it.abil.Visible = false end
        end
    end

    if C.espBalls then
        if not ballDraw then
            ballDraw = {
                line = newDrawing("Line", { Thickness = 1.5, Color = Color3.fromRGB(255, 70, 70) }),
                text = newDrawing("Text", { Size = 14, Center = true, Outline = true, Color = Color3.fromRGB(255, 120, 120) }),
            }
        end
        local target = nil
        local balls = workspace:FindFirstChild("Balls")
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
            if ballDraw.line then ballDraw.line.Visible = false end
            if ballDraw.text then ballDraw.text.Visible = false end
        end
    elseif ballDraw then
        if ballDraw.line then ballDraw.line.Visible = false end
        if ballDraw.text then ballDraw.text.Visible = false end
    end
end

local function espStart()
    if ESP.active then return end
    ESP.active = true
    ESP.conn = RunService.RenderStepped:Connect(function()
        pcall(espTick)
    end)
end

local function espStop()
    ESP.active = false
    if ESP.conn then ESP.conn:Disconnect() ESP.conn = nil end
    espClear()
end

track(Players.PlayerRemoving:Connect(function(plr) espRemove(plr) end))

-- =====================================================================
-- cosmetics (local only: only this client sees them)
-- =====================================================================

local KORBLOX_MESH = "rbxassetid://101851696"
local KORBLOX_TEX = "rbxassetid://115727863"

local COSM = { conn = nil, streakConn = nil, streakLabel = nil }

local function applyKorblox(ch)
    local leg = ch and (ch:FindFirstChild("Right Leg") or ch:FindFirstChild("RightLeg"))
    if not leg then return end
    for _, c in ipairs(leg:GetChildren()) do
        if c:IsA("SpecialMesh") or c:IsA("Mesh") then c:Destroy() end
    end
    local m = Instance.new("SpecialMesh")
    m.MeshId = KORBLOX_MESH
    m.TextureId = KORBLOX_TEX
    m.Scale = Vector3.new(1, 1, 1)
    m.Parent = leg
end

local function removeKorblox(ch)
    local leg = ch and (ch:FindFirstChild("Right Leg") or ch:FindFirstChild("RightLeg"))
    if not leg then return end
    for _, c in ipairs(leg:GetChildren()) do
        if c:IsA("SpecialMesh") and c.MeshId == KORBLOX_MESH then c:Destroy() end
    end
end

local function applyHeadless(ch)
    local head = ch and ch:FindFirstChild("Head")
    if not head then return end
    head.Transparency = 1
    local dec = head:FindFirstChildOfClass("Decal")
    if dec then dec:Destroy() end
end

local function removeHeadless(ch)
    local head = ch and ch:FindFirstChild("Head")
    if not head then return end
    head.Transparency = 0
end

local function streakText(n)
    return string.format("<b><stroke color='rgb(0, 0, 0)' thickness='2'>%d</stroke></b>", n)
end

local function hookStreak(ch)
    if COSM.streakConn then COSM.streakConn:Disconnect() COSM.streakConn = nil end
    if not ch then return end
    task.spawn(function()
        local w = ch:FindFirstChild("WinStreakDisplay") or ch:WaitForChild("WinStreakDisplay", 5)
        local m = w and w:FindFirstChild("Main")
        local v = m and m:FindFirstChild("Value")
        if not v or not v:IsA("TextLabel") then return end
        COSM.streakLabel = v
        local function enforce()
            if C.fakeStreak and COSM.streakLabel and COSM.streakLabel.Parent then
                local want = streakText(C.fakeStreakValue)
                if COSM.streakLabel.Text ~= want then
                    pcall(function() COSM.streakLabel.Text = want end)
                end
            end
        end
        COSM.streakConn = v:GetPropertyChangedSignal("Text"):Connect(enforce)
        enforce()
    end)
end

local function unhookStreak()
    if COSM.streakConn then COSM.streakConn:Disconnect() COSM.streakConn = nil end
    COSM.streakLabel = nil
end

local function applyCosmetics(ch)
    if not ch then return end
    if C.korblox then applyKorblox(ch) end
    if C.headless then applyHeadless(ch) end
    if C.fakeStreak then hookStreak(ch) end
end

local function refreshCosmetics()
    local ch = lp.Character
    if C.korblox then applyKorblox(ch) else removeKorblox(ch) end
    if C.headless then applyHeadless(ch) else removeHeadless(ch) end
    if C.fakeStreak then hookStreak(ch) else unhookStreak() end
end

track(lp.CharacterAdded:Connect(function(ch)
    task.wait(0.35)
    applyCosmetics(ch)
end))
if lp.Character then task.spawn(function() task.wait(0.2) applyCosmetics(lp.Character) end) end

-- =====================================================================
-- API
-- =====================================================================

local api = {
    version = "v65",
    build = "r23",
    cfg = C,
    st = ST,
    presets = PRESETS,
    applyPreset = applyPreset,
    log = LOG,
    clearLog = clearLog,
    reset = function()
        ST.press, ST.deflect, ST.whiff, ST.death, ST.abort = 0, 0, 0, 0, 0
        ST.spam, ST.clash, ST.ability, ST.panic = 0, 0, 0, 0
        for k in pairs(ST.byReason) do ST.byReason[k] = nil end
        clearLog()
    end,
    refreshCosmetics = refreshCosmetics,
    esp = ESP,
    debug = {
        abilityKey = function() return abilityKey() end,
        abilityReady = function() return abilityReady() end,
        equippedAbility = function() return equippedAbility() end,
        abilityClass = function()
            local ok, c = pcall(function() return game:GetService("ReplicatedStorage").Remotes.AbilityButtonPress.ClassName end)
            return ok and c or nil
        end,
    },
}

function api.unload()
    if G.BBAP_CONN then
        pcall(function() G.BBAP_CONN:Disconnect() end)
        G.BBAP_CONN = nil
    end
    pcall(espStop)
    pcall(unhookStreak)
    for _, c in ipairs(CONNS) do pcall(function() c:Disconnect() end) end
    table.clear(CONNS)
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

if G.BBAP_WINDOW then pcall(function() G.BBAP_WINDOW:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end

pcall(function()
    local pg = lp:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
end)

local Window, Layout = UI.window(ImGui, {
    game = "Blade Ball",
    width = 660,
    height = 560,
})
G.BBAP_WINDOW = Window
api.window = Window
api.removeUI = function() pcall(function() Window:Remove() end) end

local T = {
    Parry    = Window:CreateTab({ Name = "Parry" }),
    Clash    = Window:CreateTab({ Name = "Clash & Spam" }),
    Ability  = Window:CreateTab({ Name = "Ability" }),
    Visuals  = Window:CreateTab({ Name = "Visuals" }),
    Cosmetics = Window:CreateTab({ Name = "Cosmetics" }),
    Human    = Window:CreateTab({ Name = "Humanize" }),
    Live     = Window:CreateTab({ Name = "Live" }),
    About    = Window:CreateTab({ Name = "About" }),
}

local S = { ui = {}, controls = {} }

UI.tabs(Window, {
    { name = "Parry",     tab = T.Parry },
    { name = "Clash & Spam", tab = T.Clash },
    { name = "Ability",   tab = T.Ability },
    { name = "Visuals",   tab = T.Visuals },
    { name = "Cosmetics", tab = T.Cosmetics },
    { name = "Humanize",  tab = T.Human },
    { name = "Live",      tab = T.Live },
    { name = "About",     tab = T.About },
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
        if BUILDING then return end
        return cb(...)
    end
    local w = parent:Button(cfg)
    S.controls[key] = function() return cb() end
    return w
end

local function keybind(parent, key, cfg)
    local cb = cfg.Callback
    cfg.Callback = function(_, k)
        if BUILDING then return end
        return cb(_, k)
    end
    local w = parent:Keybind(cfg)
    S.ui[key] = w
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
        clashDist = C.clashDist,
        autoSpamDist = C.autoSpamDist,
        abilityDist = C.abilityDist,
        maxPressDist = C.maxPressDist,
        ttrHi = C.ttrHi,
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

cmb(p1, "pressMode", {
    Label = "Press Mode",
    Items = { "Predictive", "Reactive" },
    Selected = C.pressMode,
    NoAnimation = true,
    Callback = function(_, v)
        if v == "Predictive" or v == "Reactive" then C.pressMode = v end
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

textLabel(p1, "Predictive presses when the ball will reach parry range in\n80-180 ms, using the least-squares slope of distance.\nReactive (triggerbot) presses when the time-to-contact enters\nthe shield window, so fast balls are pressed by TIME, not by a\nfixed distance. Both modes use the same real F key path.")

sld(p1, "triggerTime", {
    Label = "Triggerbot Lead (ms)",
    Value = C.triggerTime * 1000,
    MinValue = 0,
    MaxValue = 200,
    Format = "%.0f ms",
    Callback = function(_, v) C.triggerTime = v / 1000 end,
})

local p2 = section(T.Parry, "Preset", true)

local PRESET_ITEMS = { "Safe", "Balanced", "Human", "Clash" }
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

textLabel(p2, "Safe     tighter window, no humanisation, 45 stud cap\nBalanced small timing jitter, 10% cooldown jitter\nHuman    bigger jitter + 2% whiff + 90 ms reaction floor\nClash    earlier window for close-range duels")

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
-- TAB: CLASH & SPAM
----------------------------------------------------------------------
local c1 = section(T.Clash, "Clash", true)
textLabel(T.Clash, "Clash is not a special mechanic. The wiki defines it as two\nplayers very close spamming parry, and the live client confirms\nit: Standoff is only a SHOWDOWN banner, there is no clash mode.\nSo the counter is honest close-range spam.")

chk(c1, "clashSpam", {
    Label = "Close-range Clash Spam",
    Value = C.clashSpam,
    Callback = function(_, v) C.clashSpam = v end,
})

sld(c1, "clashDist", {
    Label = "Clash Distance (studs)",
    Value = C.clashDist,
    MinValue = 10,
    MaxValue = 45,
    Format = "%.0f",
    Callback = function(_, v) C.clashDist = v end,
})

local c2 = section(T.Clash, "Spam", true)

keybind(c2, "manualSpamKey", {
    Label = "Manual Spam Key (hold)",
    Value = C.manualSpamKey,
    NullKey = Enum.KeyCode.Backspace,
    Callback = function(_, key)
        if key then C.manualSpamKey = key end
    end,
})

chk(c2, "autoSpam", {
    Label = "Auto Spam (while ball on us)",
    Value = C.autoSpam,
    Callback = function(_, v) C.autoSpam = v end,
})

sld(c2, "autoSpamDist", {
    Label = "Auto Spam Distance (studs)",
    Value = C.autoSpamDist,
    MinValue = 10,
    MaxValue = 60,
    Format = "%.0f",
    Callback = function(_, v) C.autoSpamDist = v end,
})

sld(c2, "spamIntervalMs", {
    Label = "Spam Interval (ms)",
    Value = C.spamIntervalMs,
    MinValue = 560,
    MaxValue = 1500,
    Format = "%.0f ms",
    Callback = function(_, v) C.spamIntervalMs = math.max(560, v) end,
})

textLabel(c2, "Hold the spam key to send F repeatedly at the interval.\nThe floor is 560 ms because the game ignores a parry while\nthe previous 0.5 s shield or its 1.3 s lock is still running.\nSpam is a real F key, so it lands in the same place as any\nother press.")

----------------------------------------------------------------------
-- TAB: ABILITY
----------------------------------------------------------------------
local a1 = section(T.Ability, "Auto Ability", true)

chk(a1, "autoAbility", {
    Label = "Auto Ability",
    Value = C.autoAbility,
    Callback = function(_, v) C.autoAbility = v end,
})

cmb(a1, "abilityMode", {
    Label = "Cast",
    Items = { "Off", "Defensive", "Any" },
    Selected = C.abilityMode,
    NoAnimation = true,
    Callback = function(_, v)
        if v == "Off" or v == "Defensive" or v == "Any" then C.abilityMode = v end
    end,
})

sld(a1, "abilityDist", {
    Label = "Cast Distance (studs)",
    Value = C.abilityDist,
    MinValue = 15,
    MaxValue = 90,
    Format = "%.0f",
    Callback = function(_, v) C.abilityDist = v end,
})

sld(a1, "abilitySpeed", {
    Label = "Min Ball Speed",
    Value = C.abilityMinSpeed,
    MinValue = 40,
    MaxValue = 300,
    Format = "%.0f",
    Callback = function(_, v) C.abilityMinSpeed = v end,
})textLabel(a1, "Defensive only casts when your equipped ability is one that\nsaves you: Raging / Calming Deflection, Flash Counter, Absolute\nConfidence, Infinity, Guardian Angel, Freeze, Time Hole, Fracture.\nIt sends the ability hotkey (read from the hotbar, default Q)\nthrough VirtualInputManager, exactly like pressing the button.\nReadiness is the hotbar cooldown gradient, so it will not spam.")

local a2 = section(T.Ability, "P2W Detection", true)
local _, setThreat = textLabel(a2, "scanning...")
task.spawn(function()
    while Window.Window and Window.Window.Parent do
        task.wait(1.0)
        pcall(function()
            local lines = {}
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= lp then
                    local ab = plr:GetAttribute("CurrentlyEquippedAbility")
                    if ab and P2W[ab] then
                        lines[#lines + 1] = "  " .. plr.Name .. " : " .. ab
                    end
                end
            end
            local mine = equippedAbility() or "?"
            setThreat(string.format(
                "Equipped: %s\n\nP2W abilities in this server:\n%s",
                mine,
                #lines > 0 and table.concat(lines, "\n") or "  none detected"
            ))
        end)
    end
end)

textLabel(a2, "Detection reads each player's CurrentlyEquippedAbility\nattribute, which the server replicates. There is no counter\nthat erases an opponent's ability: the honest options are to\nknow who has one (Visuals -> Ability ESP) and to cast your own\ndefensive ability at the right moment (Auto Ability above).")

----------------------------------------------------------------------
-- TAB: VISUALS
----------------------------------------------------------------------
local v1 = section(T.Visuals, "ESP", true)
textLabel(T.Visuals, "All drawing happens on this client only. Nothing is sent\nanywhere and other players see no change.")

local function espSync()
    if C.espPlayers or C.espAbility or C.espBalls then
        espStart()
    else
        espStop()
    end
end
api.espSync = espSync

chk(v1, "espPlayers", {
    Label = "Player Name + Health",
    Value = C.espPlayers,
    Callback = function(_, v)
        C.espPlayers = v
        espSync()
    end,
})

chk(v1, "espAbility", {
    Label = "Equipped Ability (red = P2W)",
    Value = C.espAbility,
    Callback = function(_, v)
        C.espAbility = v
        espSync()
    end,
})

chk(v1, "espBalls", {
    Label = "Ball Tracer (ball targeting you)",
    Value = C.espBalls,
    Callback = function(_, v)
        C.espBalls = v
        espSync()
    end,
})

sld(v1, "espMaxDist", {
    Label = "Max Distance (studs)",
    Value = C.espMaxDist,
    MinValue = 60,
    MaxValue = 600,
    Format = "%.0f",
    Callback = function(_, v) C.espMaxDist = v end,
})

btn(v1, "espOff", {
    Text = "Turn all drawing off",
    Callback = function()
        C.espPlayers, C.espAbility, C.espBalls = false, false, false
        espStop()
        for _, key in ipairs({ "espPlayers", "espAbility", "espBalls" }) do
            local w = S.ui[key]
            if w and w.SetTicked then pcall(function() w:SetTicked(false) end) end
        end
    end,
})

----------------------------------------------------------------------
-- TAB: COSMETICS
----------------------------------------------------------------------
local k1 = section(T.Cosmetics, "Avatar", true)
textLabel(T.Cosmetics, "These are local visuals. They change what you see on your\nown character; other players still see the normal avatar.")

chk(k1, "korblox", {
    Label = "Korblox Right Leg",
    Value = C.korblox,
    Callback = function(_, v) C.korblox = v refreshCosmetics() end,
})

chk(k1, "headless", {
    Label = "Headless Head",
    Value = C.headless,
    Callback = function(_, v) C.headless = v refreshCosmetics() end,
})

local k2 = section(T.Cosmetics, "Winstreak", true)

chk(k2, "fakeStreak", {
    Label = "Fake Winstreak Display",
    Value = C.fakeStreak,
    Callback = function(_, v) C.fakeStreak = v refreshCosmetics() end,
})

sld(k2, "fakeStreakValue", {
    Label = "Shown Streak",
    Value = C.fakeStreakValue,
    MinValue = 1,
    MaxValue = 9999,
    Format = "%.0f",
    Callback = function(_, v) C.fakeStreakValue = math.floor(v) end,
})

textLabel(k2, "The winstreak counter is a TextLabel on your own character,\nso it is purely client-side. Other players do not see it.\nSwords are not included: the sword model is inventory data and\ncannot be changed without inventory-side calls, and faking it\nwas not worth the risk.")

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
                "state   %s\nmode    %s\npress   %d\ndeflect %d  (%.1f%%)\nwhiff   %d\ndeath   %d\nabort   %d\n\nspam %d   clash %d   panic %d   ability %d\nrange %.1f   ping %.0f   lock %.2f s\nlast    %s",
                ST.alive and "Alive" or "Dead",
                ST.mode,
                total, ST.deflect, acc, ST.whiff, ST.death, ST.abort,
                ST.spam, ST.clash, ST.panic, ST.ability,
                ST.range, ST.ping, ST.lock, tostring(ST.last)
            ))
        end)
    end
end)

btn(l1, "resetStats", {
    Text = "Reset Stats",
    Callback = function()
        if api.reset then api.reset() end
    end,
})

local l2 = section(T.Live, "Tuning", false)
textLabel(l2, "FPS is pushed to 240 on load; at 60 fps the reaction\ngranularity is 16.7 ms, at 240 it is 4.2 ms.")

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
    build = "v65  ·  placeId 15234596844",
    what = {
        "Presses F through VirtualInputManager, the same path a keyboard uses.",
        "Predicts contact from the least-squares slope of ball DISTANCE, so curving balls need no separate curve model.",
        "One press per ball pass, target must hold before it counts, and a deflected ball re-arms only after it leaves.",
        "Reactive mode presses on a time-to-contact lead instead, for a triggerbot feel.",
        "Clash spam, manual spam keybind, auto-ability on the real hotkey, local ESP and local cosmetics.",
        "DEATH is counted from Humanoid.Died. In FFA the round-end elimination fires it too, so a DEATH with no press pending is not a parry miss - the log prints the pending ball for exactly that reason.",
    },
    notes = {
        "Never fires Remotes.ParryAttempt directly - that is kick 267 (hsh-p3).",
        "Clash is only close-range spam; the client has no clash mechanic (Standoff is a banner).",
        "Auto Ability sends the ability hotkey, read from the hotbar, through VirtualInputManager.",
        "ESP, Korblox, Headless and the fake winstreak are local only - other players see nothing.",
        "Unlock-all-swords is not included: it needs inventory-side calls that cannot be verified safely.",
        "DWYOR - do with your own risk. Automating can get the account banned; that account is your responsibility.",
    },
    controls = "Ctrl+U  show / hide window",
})

BUILDING = false

-- restore visuals/cosmetics that were already enabled in the saved config
espSync()
refreshCosmetics()

api.ui = S.ui
api.controls = S.controls

return api
