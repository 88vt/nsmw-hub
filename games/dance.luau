--[[
    DANCE NOW! — NSMW HUB v5
    placeId 101348054552567   owner: natsyn
    LAYER 1  RATING MAP    DanceUtils.ApplyCoordinationWeight  (all modes)
    LAYER 2  GRADE LOCK    mode.ApplyRating                    (classic family)
    LAYER 3  AUTO KEY      UI.RenderArrows + adapter id map
    LAYER 4  AUTO SPACE    ClassicJudge window table, on the audio playhead
    LAYER 5  AUTO TAP      BubbleUI per-bubble judge closure     (Bubble family)
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local ContentProvider   = game:GetService("ContentProvider")
local SoundService      = game:GetService("SoundService")

local LP     = Players.LocalPlayer
local EV     = ReplicatedStorage:WaitForChild("DanceGameEvents")
local SYSTEM = ReplicatedStorage:WaitForChild("DanceGameSystem")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Controller = require(SYSTEM.DanceGameController)
local RoomClient = require(SYSTEM.RoomClient)
local DanceUtils = require(Shared.DanceUtils)
local SongUtils  = require(Shared.SongUtils)

-- STATE
local G = getgenv()
-- The state key stays `COLD`: a previous build's watchdog decides ownership by
-- reading G.COLD, and a renamed key would leave it reinstalling over this build.
G.COLD = G.COLD or {}
local S = G.COLD
G.NSMW = S

-- Only the newest session owns the hooks; stale ones would keep re-installing
-- their wrapper over the live mode table. getgenv() can be wiped mid-session,
-- so ownership is re-claimable unless a newer session (os.clock()) claimed it.
local SESSION_T = os.clock()
local SESSION = tostring(SESSION_T) .. "_" .. tostring(math.random(1, 1e9))
S.session = SESSION
G.__coldSession = SESSION
G.__coldT = SESSION_T

function S.isOwner()
    if G.COLD ~= S or G.__coldSession ~= SESSION then
        local newer = G.__coldT
        if type(newer) == "number" and newer > SESSION_T then
            return false
        end
        G.COLD = S
        G.__coldSession = SESSION
        G.__coldT = SESSION_T
    end
    return true
end

S.enabled     = S.enabled ~= false
S.mapEnabled  = S.mapEnabled ~= false
S.selective   = S.selective == true
S.gradeLock   = S.gradeLock == true
S.lockGrade   = S.lockGrade or "PERFECT"
S.autoKeys    = S.autoKeys == true
S.autoSpace   = S.autoSpace ~= false
-- Beat Rush's finish rush counts raw presses of LeftControl and RightControl:
-- autoMash spams both while autoplay is on, mashOneKey mirrors one real Ctrl
-- press to the other side for manual play.
S.autoMash    = S.autoMash ~= false
S.mashOneKey  = S.mashOneKey ~= false
S.humanize    = S.humanize ~= false
S.gapMs       = S.gapMs or 55
S.labels      = S.labels or {}
S.targetGrade = S.targetGrade or "INSANE"
S.spaceJitter = S.spaceJitter or 0.0015
S.bias        = S.bias or 0
-- Rolling star (YUI) is the intended default, but its audio asset no longer
-- loads and a song whose track cannot load silently blocks StartGame.
-- selectSong probes every candidate, so a dead one falls through to the next.
S.songQuery   = S.songQuery or "Rolling star"
S.calibrated  = S.calibrated == true
S.stats       = S.stats or { forced = 0, bars = 0, keys = 0, locked = 0, peak = 0 }
S.history     = S.history or {}

local LABELS = { "INSANE", "PERFECT", "GREAT", "COOL", "BAD", "MISS" }
local RANK   = { MISS = 0, BAD = 1, COOL = 2, GREAT = 3, PERFECT = 4, INSANE = 5 }

-- Grade Lock pins all six labels and leaves the map on; if it is later cleared
-- without releaseLock they stay pinned. Signature: map on, lock off, every label
-- the same. Unpin it.
do
    local pinned, target = S.mapEnabled, nil
    if pinned then
        for _, l in ipairs(LABELS) do
            local v = S.labels[l]
            if v == nil then
                pinned = false
                break
            end
            if target == nil then
                target = v
            elseif v ~= target then
                pinned = false
                break
            end
        end
    end
    if pinned and target and not S.gradeLock then
        S.labelsStale = target
        for _, l in ipairs(LABELS) do S.labels[l] = l end
        S.mapEnabled = false
        S.selective = false
    end
end

-- RANDOM GRADES: draws the target grade from a weighted pool and aims inside
-- its window, so the game's own judge produces the mixture. No MISS in any pool
-- (a stray MISS breaks the combo); the default has no BAD either.
S.randomGrades = S.randomGrades == true
S.humanLook    = S.humanLook or "Mostly Perfect"
S.rollCount    = S.rollCount or {}

S.GRADE_PRESETS = {
    ["Mostly Perfect"]  = { INSANE = 4,  PERFECT = 84, GREAT = 10, COOL = 2 },
    ["Perfect + Great"] = { INSANE = 2,  PERFECT = 65, GREAT = 28, COOL = 5 },
    ["Casual"]          = { PERFECT = 55, GREAT = 30, COOL = 15 },
    ["Clumsy"]          = { PERFECT = 35, GREAT = 40, COOL = 25 },
}
-- Declared on S rather than as a top-level local: the main chunk already
-- carries a lot of locals and Luau caps a scope at 200.
S.PRESET_NAMES = { "Mostly Perfect", "Perfect + Great", "Casual", "Clumsy" }
-- Derived from humanLook on every load: a persisted gradeWeights table would
-- otherwise win over the saved distribution name and the two would disagree.
S.gradeWeights = S.GRADE_PRESETS[S.humanLook] or S.GRADE_PRESETS["Mostly Perfect"]

-- Late offset, per grade, that Random Grades aims at, biased late because the
-- scheduler lands early more often than late. Bands stay clear of their boundary:
-- the client adds +3 to +17 ms (mean ~+8) of scheduling noise on top.
S.GRADE_SPREAD = {
    INSANE  = { 0.000, 0.002 },   -- window 0.007
    PERFECT = { 0.003, 0.011 },   -- window 0.020
    GREAT   = { 0.028, 0.046 },   -- window 0.060
    COOL    = { 0.075, 0.120 },   -- window 0.160
    BAD     = { 0.165, 0.200 },   -- window 0.250
    MISS    = { 0.300, 0.340 },   -- anything past 0.250
}

-- Bubble judges by time-of-call with much wider windows, so the classic
-- numbers would all read as PERFECT, and it has no INSANE grade. Hard (the
-- osu 300 split) is roughly a quarter as wide as Normal/Medium.
S.GRADE_SPREAD_BUBBLE = {
    PERFECT = { 0.005, 0.030 },
    GREAT   = { 0.095, 0.125 },
    COOL    = { 0.155, 0.185 },
    BAD     = { 0.220, 0.270 },
    MISS    = { 0.320, 0.380 },
}
S.GRADE_SPREAD_BUBBLE_HARD = {
    PERFECT = { 0.004, 0.018 },
    GREAT   = { 0.043, 0.048 },
    COOL    = { 0.050, 0.060 },
    BAD     = { 0.090, 0.130 },
    MISS    = { 0.210, 0.280 },
}

-- Late amount for one judged event. `spread` defaults to the classic table.
function S.rollOffset(grade, spread)
    spread = spread or S.GRADE_SPREAD
    local band = spread[grade]
    if not band then return 0 end
    return band[1] + math.random() * (band[2] - band[1])
end

function S.rollGrade()
    local w = S.gradeWeights or S.GRADE_PRESETS["Mostly Perfect"]
    local total = 0
    for _, g in ipairs(LABELS) do total = total + (w[g] or 0) end
    if total <= 0 then return S.targetGrade or "PERFECT" end
    local r = math.random() * total
    for _, g in ipairs(LABELS) do
        local v = w[g] or 0
        if v > 0 then
            r = r - v
            if r <= 0 then return g end
        end
    end
    return S.targetGrade or "PERFECT"
end

-- The one place every aim asks what grade it is playing for. Grade Lock wins
-- because it rewrites the verdict later anyway; otherwise a roll is taken per
-- judged event (one bar for classic, one note for the note-based modes).
function S.aimGrade()
    if S.gradeLock and S.lockGrade then return S.lockGrade end
    if S.randomGrades then
        local g = S.rollGrade()
        S.lastRoll = g
        S.rollCount[g] = (S.rollCount[g] or 0) + 1
        return g
    end
    return S.targetGrade
end

function S.warnIfMapRewrites()
    -- Only Grade Lock overrides Random Grades: while it is on, the rating map
    -- is bypassed at the send (see ApplyCoordinationWeight below).
    if S.gradeLock then
        if S.notify then S.notify("grade lock is on — it overrides random grades", "warning") end
        return false
    end
    return true
end
-- DanceGameConfig maps the eight directions onto the numpad, not WASD. A four-key
-- table drops the diagonal arrows and every Space press reads MISS / ROW_UNFINISHED.
local KEYS = {
    Up        = Enum.KeyCode.KeypadEight,
    Down      = Enum.KeyCode.KeypadTwo,
    Left      = Enum.KeyCode.KeypadFour,
    Right     = Enum.KeyCode.KeypadSix,
    UpLeft    = Enum.KeyCode.KeypadSeven,
    UpRight   = Enum.KeyCode.KeypadNine,
    DownLeft  = Enum.KeyCode.KeypadOne,
    DownRight = Enum.KeyCode.KeypadThree,
}
local OPP = {
    Up = "Down", Down = "Up", Left = "Right", Right = "Left",
    UpLeft = "DownRight", DownRight = "UpLeft",
    UpRight = "DownLeft", DownLeft = "UpRight",
}
local GRADE_NAME = { [0] = "NONE", [1] = "PERFECT", [2] = "COOL", [3] = "BAD", [4] = "MISS", [5] = "GREAT", [6] = "INSANE" }
-- Order straight from DanceGameConfig.RESULT_CODE_REVERSE. Do not guess it:
-- the numeric order is PERFECT, COOL, BAD, MISS, GREAT, INSANE — not a rank.

for _, l in ipairs(LABELS) do
    if S.labels[l] == nil then S.labels[l] = l end
end

-- ClassicJudge.Rate boundaries, measured by sweeping the judge directly:
--   0.000-0.006 INSANE | 0.007-0.020 PERFECT | 0.021-0.060 GREAT
--   0.061-0.160 COOL   | 0.161-0.250 BAD     | 0.251+      MISS
S.offsets = S.offsets or {
    INSANE  = 0.003,
    PERFECT = 0.013,
    GREAT   = 0.038,
    COOL    = 0.100,
    BAD     = 0.200,
    MISS    = 0.400,
}

-- LAYER 1: RATING MAP
if not S.origWeight then
    S.origWeight = DanceUtils.ApplyCoordinationWeight
end

DanceUtils.ApplyCoordinationWeight = function(label, seed, a3, a4)
    local src = tostring(label)
    if not S.enabled then
        return S.origWeight(label, seed, a3, a4)
    end

    local target = src
    -- Random Grades lands the aim inside the rolled grade's window, so `label`
    -- is already the verdict that was asked for; remapping it would flatten
    -- the mix. Grade Lock still wins: pinning a verdict is its purpose.
    if S.mapEnabled and not (S.randomGrades and not S.gradeLock) then
        target = S.labels[src] or src
    end

    if S.selective then
        local rs, rt = RANK[src] or 9, RANK[target] or 9
        if rt <= rs then target = src end
    end

    S.stats.forced = S.stats.forced + 1
    S.lastIn  = src
    S.lastOut = target
    if src ~= target then
        S.history[#S.history + 1] = src .. ">" .. target
        if #S.history > 12 then table.remove(S.history, 1) end
    end

    return S.origWeight(target, seed, a3, a4)
end

-- LIVE FEED
-- LiveScore  : f64 userId | u32 score         (12 bytes)
-- LiveRating : f64 userId | u8 code | u16 ... (11 bytes per entry; several per
-- packet). Bit 6 of the code (>= 64) marks a hidden/privacy rating, not a grade.
for _, c in ipairs(S.conns or {}) do pcall(function() c:Disconnect() end) end
S.conns = {}
S.myScore = S.myScore or 0

table.insert(S.conns, EV.LiveScore.OnClientEvent:Connect(function(buf)
    if typeof(buf) ~= "buffer" or buffer.len(buf) < 12 then return end
    for i = 0, buffer.len(buf) // 12 - 1 do
        local off = i * 12
        if math.abs(buffer.readf64(buf, off) - LP.UserId) < 1 then
            local sc = buffer.readu32(buf, off + 8)
            S.myScore = sc
            if sc > S.stats.peak then S.stats.peak = sc end
        end
    end
end))

table.insert(S.conns, EV.LiveRating.OnClientEvent:Connect(function(buf)
    if typeof(buf) ~= "buffer" or buffer.len(buf) < 11 then return end
    for i = 0, buffer.len(buf) // 11 - 1 do
        local off = i * 11
        if math.abs(buffer.readf64(buf, off) - LP.UserId) < 1 then
            local code = buffer.readu8(buf, off + 8) % 64
            S.lastWire = GRADE_NAME[code] or tostring(code)
            S.stats.bars = S.stats.bars + 1
        end
    end
end))

-- MODE / ADAPTER / INPUT
function S.getMode()
    -- The live mode object is upvalue 5 of the controller's current ProcessBar.
    -- Never trust a cached copy across matches: a torn-down mode still has a
    -- `.UI` field but no methods, so a hook on it never runs again.
    local ok, m = pcall(debug.getupvalue, Controller.ProcessBar, 5)
    if ok and type(m) == "table" and m.UI then
        if S.mode ~= m then
            S.mode = m
            -- Hooks are attached to the object, not the class, so a new object
            -- makes every per-object identity stale. Let the watchdog reinstall.
            S.ratingFn = nil
            S.ratingMode = nil
            S.adapter, S.idmap = nil, nil
        end
        return m
    end
    if S.mode and type(S.mode) == "table" and S.mode.UI then return S.mode end
end

local function getAdapter()
    local mode = S.getMode()
    if not mode then return nil, nil, nil end
    local hdi = filtergc("function", { Name = "handleDirectionInput" }, true)
    if not hdi then return nil, nil, nil end
    local ok, ups = pcall(debug.getupvalues, hdi)
    if not ok then return nil, nil, nil end
    -- handleDirectionInput upvalue 3 is the mode -> adapter registry.
    local reg = ups[3]
    if type(reg) ~= "table" then return nil, nil, nil end
    local ad = reg[mode]
    if type(ad) ~= "table" then return nil, nil, nil end
    -- adapter.OnInput upvalue 8 is the arrow id -> direction map.
    local idmap
    if type(ad.OnInput) == "function" then
        local ok2, ou = pcall(debug.getupvalues, ad.OnInput)
        if ok2 then idmap = ou[8] end
    end
    S.adapter, S.idmap = ad, idmap
    return ad, idmap, mode
end

function S.getIC()
    if S.ic and S.ic.IsEnabled ~= nil then return S.ic end
    -- The InputController is upvalue 1 of fireManualDirection.
    local f = filtergc("function", { Name = "fireManualDirection" }, true)
    if f then
        local ok, ic = pcall(debug.getupvalue, f, 1)
        if ok and type(ic) == "table" then
            S.ic = ic
            return ic
        end
    end
end

function S.pressKey(kc)
    local ic = S.getIC()
    if not ic or not ic.IsEnabled then return false end
    local ok = pcall(function()
        ic:HandleInputBegan({ KeyCode = kc, UserInputType = Enum.UserInputType.Keyboard })
    end)
    if ok then S.stats.keys = S.stats.keys + 1 end
    return ok
end

-- LAYER 2: RATING HOOK + GRADE LOCK
-- Landings wander ~15 ms with the frame rate, wider than the 7 ms INSANE band
-- (ClassicJudge.Rate), so the verdict is replaced at mode.ApplyRating. Reloads
-- stack wrappers on the mode: a wrapper has an empty source, the real one not.
function S.findRealRating(mode)
    local fn = mode.ApplyRating
    local seen = {}
    for _ = 1, 64 do
        if type(fn) ~= "function" or seen[fn] then return nil end
        seen[fn] = true
        if debug.info(fn, "s") ~= "" then return fn end
        local nextFn
        for u = 1, 16 do
            local ok, v = pcall(debug.getupvalue, fn, u)
            if not ok then break end
            if type(v) == "function" then nextFn = v break end
        end
        if not nextFn then return nil end
        fn = nextFn
    end
    return nil
end

function S.unwrapRating(mode)
    local real = mode.__coldOriginal
    if type(real) ~= "function" then
        real = S.findRealRating(mode)
        mode.__coldOriginal = real
    end
    if type(real) ~= "function" then return 0 end

    local stripped = 0
    local guard = 0
    while mode.ApplyRating ~= real and guard < 64 do
        mode.ApplyRating = real
        stripped = stripped + 1
        guard = guard + 1
    end
    return stripped
end

-- Wrappers to the real method, counting the one on the mode right now.
function S.hookDepth()
    local mode = S.getMode()
    if not mode or type(mode.ApplyRating) ~= "function" then return 0 end
    local real = mode.__coldOriginal or S.findRealRating(mode)
    if type(real) ~= "function" then return 0 end
    local n, fn, seen = 0, mode.ApplyRating, {}
    for _ = 1, 64 do
        if fn == real then return n end
        if seen[fn] then return -1 end  -- cycle: report as broken
        seen[fn] = true
        n = n + 1
        local nextFn
        for u = 1, 16 do
            local ok, v = pcall(debug.getupvalue, fn, u)
            if not ok then break end
            if type(v) == "function" then nextFn = v break end
        end
        if not nextFn then return n end
        fn = nextFn
    end
    return n
end

-- ApplyRating(self, rating, bar, seed, coordId, pressOffset, pressFlag,
-- rowFinished, a9, ...) sends `a9 or rating`, so the lock must force both.
function S.installRatingHook()
    local mode = S.getMode()
    if not mode or type(mode.ApplyRating) ~= "function" then return false end
    if not S.isOwner() then return false end

    S.unwrapRating(mode)

    if mode.ApplyRating == S.ratingFn then
        S.ratingMode = mode
        return true
    end

    local orig = mode.ApplyRating
    S.ratingMode = mode

    local fn = function(self, rating, ...)
        -- Shifted by one (rating already bound): [1] bar, [2] seed, [3] coord id,
        -- [4] press offset, [5] press flag, [6] row finished, [7] the "Active" a9.
        local args = { ... }
        local offset = args[4]

        if type(offset) == "number" then S.calibrateFrom(offset) end

        S.lastJudged = tostring(rating)

        if S.enabled and S.gradeLock and S.lockGrade then
            S.stats.locked = S.stats.locked + 1
            local pass = {}
            for i = 1, 11 do pass[i] = args[i] end
            pass[7] = S.lockGrade
            return orig(self, S.lockGrade, table.unpack(pass, 1, 11))
        end

        return orig(self, rating, table.unpack(args, 1, 11))
    end

    S.ratingFn = fn
    mode.ApplyRating = fn
    return true
end

-- Grade Lock = force every label to one grade at the send: all six labels
-- mapped, map enabled, no "only lift" filtering. releaseLock undoes exactly
-- that, otherwise the labels stay pinned after the lock is cleared.
S.applyLock = function()
    if not S.gradeLock or not S.lockGrade then return false end
    for _, l in ipairs(LABELS) do S.labels[l] = S.lockGrade end
    S.mapEnabled = true
    S.selective = false
    return true
end

S.releaseLock = function()
    for _, l in ipairs(LABELS) do S.labels[l] = l end
    S.mapEnabled = false
    S.selective = false
    return true
end

-- The judge error in a4 is recorded for the readout only: presses are scheduled
-- on the audio playhead itself (S.waitAudible), so a stored bias would double
-- correct. Resetting is an explicit action, never something the loop does.
S.calibrateFrom = function(actualOffset)
    if type(actualOffset) ~= "number" then return end
    if actualOffset < -0.5 or actualOffset > 0.5 then return end
    S.lastJudgeErr = actualOffset
end

S.resetCalibration = function()
    S.bias = 0
    S.calibrated = false
end

-- task.wait() is frame bound (~16 ms), wider than the whole INSANE band, so the
-- last stretch spins on the server clock. Spin capped at 4 ms: with up to eight
-- arrow threads plus the note pump in one bar, a longer spin stalls the frame.
S.waitUntil = function(t)
    local dt = t - workspace:GetServerTimeNow()
    while dt > 0.045 do
        task.wait(dt - 0.035)
        dt = t - workspace:GetServerTimeNow()
    end
    while dt > 0.004 do
        task.wait()
        dt = t - workspace:GetServerTimeNow()
        if dt <= 0 then return end
    end
    while workspace:GetServerTimeNow() < t do end
end

-- Frame-accurate wait with no spin, for anything that needs no sub-frame
-- precision. Arrow presses land at hit - 80 ms on purpose (they only have to
-- be in before the verdict; the direction carries no timing).
S.waitLoose = function(t)
    while true do
        local dt = t - workspace:GetServerTimeNow()
        if dt <= 0 then return end
        if dt > 0.04 then
            task.wait(dt - 0.03)
        else
            task.wait()
        end
    end
end

-- The verdict is not computed on the server clock: ClassicModeClient judges
--     math.abs(audibleServerTime - currentBarHitTime)
-- where the playhead trails server time by ~30-120 ms. Spin on the playhead.
S.waitAudible = function(t)
    local c = Controller
    local guard = os.clock() + 3

    -- Phase 1: sleep off the projected server time until the last few ms.
    -- task.wait() is frame bound, so this only gets close.
    while os.clock() < guard do
        local aud = c and c.audibleServerTime
        local now = workspace:GetServerTimeNow()
        if type(aud) ~= "number" or aud <= 0 then
            -- No live playhead (lobby, pre-roll, a mode that never sets it):
            -- fall back to the server-clock schedule with a fixed lead.
            S.waitUntil(t + 0.06)
            return
        end
        local lag = now - aud
        if lag < -0.3 or lag > 0.6 then
            S.waitUntil(t + 0.06)
            return
        end
        local dt = (t + lag) - now
        if dt <= 0.012 then break end
        task.wait(dt - 0.006)
    end

    -- Phase 2: hold until the playhead snapshot itself reaches the target (it
    -- only moves on frame boundaries). "First sample past the target" is up to
    -- a frame late; 8 ms of headroom pulls the mean back, 0 waits a whole frame.
    while os.clock() < guard do
        local aud = c and c.audibleServerTime
        if type(aud) ~= "number" or aud <= 0 then return end
        if aud >= t - 0.008 then return end
        task.wait()
    end
end

S.jitter = function()
    if not S.humanize then return 0 end
    return (math.random() - 0.5) * 0.004
end

-- LAYER 3: AUTO KEY
S.planBar = function(arrows, bar)
    local dur = Controller.currentBarDuration or 2
    local gst = Controller.GameStartTime
    if #arrows == 0 then return end

    local idmap = S.idmap
    if not idmap then
        local _, m = getAdapter()
        idmap = m or S.idmap
    end

    -- Snapshot: the game reuses its arrow table, so resolve every direction
    -- into a plain keycode list before scheduling anything.
    local plan = {}
    for i = 1, #arrows do
        local e = arrows[i]
        local dir = (idmap and idmap[e.id]) or e.dir
        if e.isReverse then dir = OPP[dir] or dir end
        local kc = KEYS[dir]
        if kc then plan[#plan + 1] = kc end
    end
    if #plan == 0 then return end

    -- Exact hit moment. currentBarHitTime is still 0 when the bar is first
    -- rendered (~1.7 s early), so it cannot be used here.
    local hit
    if gst and dur then
        hit = gst + (bar - 1) * dur + dur * 0.75
    else
        hit = workspace:GetServerTimeNow() + dur * 0.7
    end

    -- Direction presses only have to be correct and done before the verdict;
    -- they carry no timing, so finish early.
    local finish = hit - 0.08
    local span = math.min(dur * 0.55, 0.95)
    local gap = #plan > 1 and math.min(S.gapMs / 1000, span / (#plan - 1)) or 0
    local startAt = finish - gap * (#plan - 1)

    local sess = S.session
    for i = 1, #plan do
        local kc = plan[i]
        local at = startAt + gap * (i - 1) + S.jitter()
        task.spawn(function()
            S.waitLoose(at)
            if S.session ~= sess then return end
            S.pressKey(kc)
        end)
    end

    -- Space carries the grade. With Grade Lock on this only affects the
    -- natural score, not the verdict.
    if S.autoSpace then
        local grade = S.aimGrade()
        -- MISS is a NON-press: a press 300 ms later would land after the bar
        -- was judged and count against the NEXT bar. Skipping it lets the
        -- game's own window expire.
        if grade == "MISS" then return end

        local offset = S.offsets[grade] or 0.002
        -- Random Grades spreads the press across the grade's own window, so
        -- the same verdict does not land on the same millisecond every bar.
        if S.randomGrades then offset = S.rollOffset(grade) end
        if S.spaceJitter then
            offset = offset + (math.random() - 0.5) * S.spaceJitter
        end
        offset = math.max(0, offset)
        local target = hit
        task.spawn(function()
            -- GameStartTime can still move by a few tens of ms while the audio
            -- starts (the first judged bar). currentBarHitTime is the
            -- controller's own hit for the live bar: trust it once it matches.
            while workspace:GetServerTimeNow() < hit - 0.12 do
                local ch = Controller.currentBarHitTime
                if type(ch) == "number" and ch > 0 and math.abs(ch - hit) < 0.25 then
                    target = ch
                    break
                end
                if Controller.liveBarIndex and Controller.liveBarIndex > bar then break end
                task.wait()
            end
            S.waitAudible(target + offset)
            if S.session ~= sess then return end
            S.pressKey(Enum.KeyCode.Space)
        end)
    end
end

-- BeatUp notes are not arrow rows: each is its own judgement with its own target
-- time, spawned through BeatUpUI.SpawnNote(laneId, targetTime). Lane ids come
-- from BEATUP_SETTINGS.KeyboardDefault.
local BEATUP_KEYS = {
    BeatUpLeftUp      = Enum.KeyCode.KeypadSeven,
    BeatUpLeft        = Enum.KeyCode.KeypadFour,
    BeatUpDownLeft    = Enum.KeyCode.KeypadOne,
    BeatUpRightUp     = Enum.KeyCode.KeypadNine,
    BeatUpRight       = Enum.KeyCode.KeypadSix,
    BeatUpDownRight   = Enum.KeyCode.KeypadThree,
    BeatUpSpace       = Enum.KeyCode.Space,
}

-- BeatUp compares |press - targetTime| against three difficulty-scaled
-- thresholds (v3/v7/v8), so the grade is reached by choosing how late to press,
-- approximately. Measured on Easy: 12-25 ms lands PERFECT, ~100 ms COOL.
local BEATUP_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.012,
    GREAT   = 0.055,
    COOL    = 0.090,
    BAD     = 0.110,
    MISS    = 0.200,
}

-- One pump, not one coroutine per note: several waiters spinning on the server
-- clock at once fight each other and every press lands late by a different
-- amount. A single worker drains the queue in time order.
S.noteQueue = S.noteQueue or {}

function S.queuePress(at, kc)
    local q = S.noteQueue
    -- Bounded: a dropped match must not leave a queue the pump churns through
    -- on the next song.
    while #q >= 96 do table.remove(q, 1) end
    local n = #q + 1
    q[n] = { at = at, key = kc }
    return n
end

function S.startNotePump()
    -- The heartbeat restarts a pump that died (a bare flag would block every
    -- restart after an error). The token retires old workers: reload does not
    -- cancel the previous build's task.spawn threads, a bump makes them return.
    S.pumpToken = (S.pumpToken or 0) + 1
    local token = S.pumpToken
    S.pumpRunning = true
    S.pumpBeat = os.clock()

    task.spawn(function()
        while S.pumpToken == token do
            S.pumpBeat = os.clock()
            pcall(function()
                -- OneTwo, BeatRush, Freestyle and Touch are polled, not hooked,
                -- so the pump scans their live note lists. A no-op elsewhere.
                if S.enabled and S.autoKeys and S.onetwoActive then
                    pcall(S.scanOneTwo)
                end
                if S.enabled and S.autoKeys and S.beatRushActive then
                    pcall(S.scanBeatRush)
                end
                if S.enabled and S.autoKeys and S.freestyleActive then
                    pcall(S.scanFreestyle)
                end
                if S.enabled and S.autoKeys and S.bubbleActive then
                    pcall(S.scanBubble)
                    pcall(S.updateBubbleSliders)
                elseif S.bubbleCtx then
                    -- Left a Bubble match: undo the synthetic cursor.
                    pcall(S.releaseBubbleSliders)
                end
                if S.enabled and S.autoKeys and S.touchActive then
                    pcall(S.scanTouch)
                end
                -- Groove is matched by live mode name: rehook runs before
                -- BuildChart fills the chart, so scanGroove re-probes every tick
                -- and bails cheaply until the chart exists.
                if S.enabled and S.autoKeys
                    and tostring(Controller.currentMode or ""):find("Groove", 1, true) then
                    pcall(S.scanGroove)
                end

                local q = S.noteQueue
                if #q == 0 then
                    task.wait(0.01)
                    return
                end
                table.sort(q, function(a, b) return a.at < b.at end)
                -- Peek only on the future branch: a note leaves the queue when
                -- it is actually pressed or dropped, never before.
                local item = q[1]
                local wait = item.at - workspace:GetServerTimeNow()
                if wait > 0.08 then
                    -- Wake up often enough that a note queued for an earlier
                    -- time than the current head still gets sorted in front.
                    task.wait(math.min(wait - 0.05, 0.05))
                elseif wait > -0.17 then
                    -- Still inside the BAD window: a late hit scores better
                    -- than the MISS that letting the note pass would produce.
                    table.remove(q, 1)
                    if wait > 0 then S.waitUntil(item.at) end
                    if S.enabled and S.autoKeys then S.pressKey(item.key) end
                else
                    -- Later than that: pressing now would only score a MISS
                    -- and could steal a later note's lane.
                    table.remove(q, 1)
                end
            end)
        end
    end)
end

-- Called from the watchdog every tick; only restarts when the heartbeat has
-- actually stopped.
function S.ensurePump()
    local age = os.clock() - (S.pumpBeat or 0)
    if not S.pumpRunning or age > 1.5 then S.startNotePump() end
end

-- Beat Rush finish rush: for 11 beats BeatRushModeClient counts presses of
-- BeatRushMashL / BeatRushMashR (LeftControl / RightControl) and grades the
-- total (>= 61 hits = Perfect). Nothing on the mode is patched; the rush flag is
-- read off InputController.BeatRushMashActive.
function S.startMashPump()
    S.mashToken = (S.mashToken or 0) + 1
    local token = S.mashToken
    task.spawn(function()
        while S.mashToken == token do
            S.mashBeat = os.clock()
            pcall(function()
                local ic = S.getIC()
                local on = ic ~= nil and ic.BeatRushMashActive == true
                S.mashOn = on and S.enabled and S.autoKeys and S.autoMash or false
                if S.mashOn then
                    S.mashSide = ((S.mashSide or 0) + 1) % 2
                    -- One press per iteration, alternating sides: ~30 presses a
                    -- second clears the 61-hit threshold inside a 3.7 s window
                    -- (fastest charts) with room to spare.
                    S.pressKey(S.mashSide == 0 and Enum.KeyCode.LeftControl
                        or Enum.KeyCode.RightControl)
                end
            end)
            task.wait(S.mashOn and 0.025 or 0.15)
        end
    end)
end

function S.ensureMashPump()
    local age = os.clock() - (S.mashBeat or 0)
    if not S.mashBeat or age > 1.5 then S.startMashPump() end
end

-- With autoplay off a real mash press still fires one side; mirror it so one
-- Ctrl counts as two. mashRelayBusy guards the recursion: firing the opposite
-- direction re-enters this same connection.
function S.installMashRelay()
    local ic = S.getIC()
    if not ic then return false end
    if S.mashRelayIC == ic and S.mashRelay then return true end
    if S.mashRelay then pcall(function() S.mashRelay:Disconnect() end) end
    S.mashRelayIC = ic
    S.mashRelay = ic.DirectionPressed:Connect(function(dir)
        if S.mashRelayBusy then return end
        if not S.mashOneKey or S.mashOn then return end
        if not (S.beatRushActive and ic.BeatRushMashActive) then return end
        local other
        if dir == "BeatRushMashL" then
            other = "BeatRushMashR"
        elseif dir == "BeatRushMashR" then
            other = "BeatRushMashL"
        else
            return
        end
        S.mashRelayBusy = true
        pcall(function()
            ic.DirectionPressed:Fire(other, Enum.UserInputType.Keyboard)
        end)
        S.mashRelayBusy = false
    end)
    return true
end

function S.planNote(laneId, targetTime)
    local kc = BEATUP_KEYS[laneId]
    if not kc or type(targetTime) ~= "number" then return end

    local grade = S.aimGrade()
    -- MISS = let the lane's window expire; a late press here is scored as a
    -- hit on the following note in that lane.
    if grade == "MISS" then return end
    local aim = BEATUP_AIM[grade] or BEATUP_AIM.PERFECT
    if S.humanize then aim = aim + (math.random() - 0.5) * math.min(aim, 0.002) end
    aim = math.max(0, aim)

    local correction = S.calibrated and S.bias or 0
    S.queuePress(targetTime + aim - correction, kc)
end

function S.installBeatUpHook()
    local ok, BU = pcall(function()
        return require(ReplicatedStorage.DanceGameSystem.UI.BeatUpUI)
    end)
    if not ok or type(BU) ~= "table" or type(BU.SpawnNote) ~= "function" then return false end
    if not S.isOwner() then return false end

    local reg = BU.__coldSpawnReg
    if BU.SpawnNote == S.beatUpFn and type(S.beatUpFn) == "function" then return true end
    if type(reg) == "table" then
        -- Strip any wrapper this or an earlier instance installed.
        local guard = 0
        while reg[BU.SpawnNote] and guard < 32 do
            BU.SpawnNote = reg[BU.SpawnNote]
            guard = guard + 1
        end
    end
    reg = BU.__coldSpawnReg or {}
    BU.__coldSpawnReg = reg

    local orig = BU.SpawnNote

    -- The game calls this with a colon (BeatUpUI:SpawnNote(laneId, targetTime)),
    -- so the method receives itself first. Detect the shape instead of assuming
    -- it, so a dot-style call site also works.
    local hook = function(a, b, c, ...)
        local self, laneId, targetTime
        if type(a) == "table" then
            self, laneId, targetTime = a, b, c
        else
            self, laneId, targetTime = BU, a, b
        end

        local note = orig(self, laneId, targetTime, ...)

        if S.enabled and S.autoKeys and type(laneId) == "string" and type(targetTime) == "number" then
            local key = laneId .. "|" .. string.format("%.3f", targetTime)
            S.noteSeen = S.noteSeen or {}
            if not S.noteSeen[key] then
                S.noteSeen[key] = true
                -- A scheduling failure must never take the game's own note
                -- spawn down with it: the note is already created above.
                pcall(S.planNote, laneId, targetTime)
            end
        end
        return note
    end

    S.beatUpFn = hook
    reg[hook] = orig
    BU.SpawnNote = hook
    return true
end

-- ONE TWO PARTY
-- No spawn hook and no arrow rows: the adapter's OnInput judges its own note
-- array (see onetwoQueues). `dir` is the lane ("Yeah" or "Go"). Keys come from
-- ONETWO_SETTINGS.KeyMaps / KeyboardDefault: Z / X (party modes) or the numpad.
local ONETWO_KEYS = {
    Yeah      = Enum.KeyCode.Z,
    Go        = Enum.KeyCode.X,
    Up        = Enum.KeyCode.KeypadEight,
    Down      = Enum.KeyCode.KeypadTwo,
    Left      = Enum.KeyCode.KeypadFour,
    Right     = Enum.KeyCode.KeypadSix,
    UpLeft    = Enum.KeyCode.KeypadSeven,
    UpRight   = Enum.KeyCode.KeypadNine,
    DownLeft  = Enum.KeyCode.KeypadOne,
    DownRight = Enum.KeyCode.KeypadThree,
}

-- One press per note, judged against targetTime, so the only lever is how close
-- the press lands. ONETWO_SETTINGS boundaries: TimingPerfect 0.05 / TimingGreat
-- 0.09 / TimingCool 0.15 / TimingBad 0.22 (0.04 / 0.07 / 0.12 / 0.18 at HighBpm).
local NOTE_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.008,
    GREAT   = 0.062,
    COOL    = 0.100,
    BAD     = 0.160,
    MISS    = 0.280,   -- past the 0.22 / 0.18 BAD window
}

-- OnInput upvalues: u4 = player turn list {dir, targetTime, hit}, u3 = cursor
-- index. The array Update fills (u12 = NPC turn list) is a stale mirror: the
-- list OnInput judges is its own upvalue and advances as notes resolve.
function S.onetwoQueues()
    local mode = S.getMode()
    if not mode then return nil end

    -- OnInput is not a method on the mode object here: OneTwo registers an
    -- adapter table with the direction dispatcher, and that table is where the
    -- judge lives. Fall back to the mode method for builds that do carry it.
    local onInput
    local ad = S.adapter
    if type(ad) == "table" and type(ad.OnInput) == "function" then onInput = ad.OnInput end
    if not onInput and type(mode.OnInput) == "function" then onInput = mode.OnInput end
    if not onInput then return nil end

    local ok, ups = pcall(debug.getupvalues, onInput)
    if not ok then return nil end
    local player, cursor = ups[4], ups[3]
    if type(player) ~= "table" then return nil end

    -- u12 of mode.Update = NPC turn list; the only caller ignores it.
    local npc
    if type(mode.Update) == "function" then
        local ok2, uups = pcall(debug.getupvalues, mode.Update)
        if ok2 then npc = uups[12] end
    end

    return player, npc, cursor
end

-- Called from the pump: queues one press per due, un-hit note, keyed by target
-- time so the same entry is never queued twice across ticks.
function S.scanOneTwo()
    local player, _, cursor = S.onetwoQueues()
    if not player then return end
    cursor = tonumber(cursor) or 1

    local now = workspace:GetServerTimeNow()
    -- The judge compares against Controller.audibleServerTime, which lags
    -- GetServerTimeNow() by ~50 ms (audio buffer); scheduling on the server
    -- clock alone lands every press ~50 ms EARLY, so the offset is derived live.
    local correction = S.oneTwoBias or 0
    local audible = Controller.audibleServerTime
    if type(audible) == "number" then
        local delta = audible - now
        -- Reject nonsense (a stale value from the previous match).
        if delta > -0.5 and delta < 0.5 then correction = correction + delta end
    end
    local seen = S.oneTwoSeen
    if not seen then seen = {} S.oneTwoSeen = seen end

    -- Only the player's own turn is pressed. The NPC list is the partner's
    -- turn and is played by the game; pressing along with it is a stray input
    -- that the judge scores as MISS.
    for i = cursor, #player do
        local e = player[i]
        if type(e) == "table" and not e.hit and type(e.targetTime) == "number" then
            -- OneTwo is sequential: a press is compared against the single
            -- note at the cursor, and a wrong-direction press is a MISS. So
            -- only the head note is ever queued, never a later one.
            local kc = ONETWO_KEYS[e.dir]
            local t = e.targetTime
            if kc and t - now < 0.9 and t - now > -0.20 then
                local id = string.format("%d|%s|%.3f", i, tostring(e.dir), t)
                if not seen[id] then
                    seen[id] = true
                    local grade = S.aimGrade()
                    -- A MISS roll is a deliberate non-press: this mode is
                    -- sequential, so pressing late lands on the NEXT note and
                    -- turns one missed note into two.
                    if grade ~= "MISS" then
                        local aim = NOTE_AIM[grade] or NOTE_AIM.PERFECT
                        local jitter = 0
                        if S.humanize then jitter = (math.random() - 0.5) * 0.002 end
                        S.queuePress(t + aim + jitter - correction, kc)
                    end
                end
            end
            break
        end
    end
end

-- BeatRush grades each pod on its FIRST press. RatingFor: |err| <= 0.05
-- (0.04 above 180 BPM) PERFECT, <= 0.09 COOL, <= 0.14 COOL, <= 0.22 BAD, else
-- MISS. E/N/G/P map to PERFECT/COOL/COOL/BAD, so GREAT does not exist here.
local BEATRUSH_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.006,
    GREAT   = 0.030,
    COOL    = 0.070,
    BAD     = 0.180,
}

-- The bar record BeatRush is judging lives in a ref upvalue that the mode clears
-- between bars, so it is re-resolved every call. `mode.Reset` holds it while a
-- bar is live (upvalue 9 in every build seen); the sweeps are the fallback.
function S.beatRushBar()
    local mode = S.getMode()
    if not mode then return nil end

    local function isBar(v)
        return type(v) == "table"
            and type(v.Judge) == "table"
            and type(v.Notes) == "table"
            and type(v.Bar) == "number"
            and type(v.Judge._barStart) == "number"
    end

    local ok, v = pcall(debug.getupvalue, mode.Reset, 9)
    if ok and isBar(v) then return v end

    for _, name in ipairs({ "ProcessBar", "OnBeat", "OnInput" }) do
        local fn = mode[name]
        if type(fn) == "function" then
            local ok2, ups = pcall(debug.getupvalues, fn)
            if ok2 then
                for i = 1, #ups do
                    if isBar(ups[i]) then return ups[i] end
                end
            end
        end
    end
    if type(S.adapter) == "table" then
        for _, name in ipairs({ "OnInput", "OnBeat" }) do
            local fn = S.adapter[name]
            if type(fn) == "function" then
                local ok2, ups = pcall(debug.getupvalues, fn)
                if ok2 then
                    for i = 1, #ups do
                        if isBar(ups[i]) then return ups[i] end
                    end
                end
            end
        end
    end
    return nil
end

-- BeatRush is pod-based: a bar holds four pods of 1-3 notes, pod p due at
-- _barStart + (p-1) * _beat, graded by its FIRST press only (Judge.Press records
-- _lead on _filled == 0). A pod in _space is the Space lane.
function S.scanBeatRush()
    local rec = S.beatRushBar()
    if not rec then return end
    local J = rec.Judge
    local now = workspace:GetServerTimeNow()
    -- BeatRush scores on GetServerTimeNow() + audioSyncOffset. To land on `at`
    -- the press must happen at `at - sync`; the other sign doubles the error.
    local correction = S.oneTwoBias or 0
    local sync = Controller.audioSyncOffset
    if type(sync) == "number" and sync > -0.5 and sync < 0.5 then correction = correction + sync end

    local seen = S.beatRushSeen
    if not seen then seen = {} S.beatRushSeen = seen end

    -- A pod's notes are not all the same direction (Right, Right, Left), and
    -- Judge.Press counts a mismatch in `_wrong`, after which Degrade() drops the
    -- pod two tiers per wrong press, so each note is pressed with its own direction.
    local podDirs = {}
    for i = 1, #rec.Notes do
        local n = rec.Notes[i]
        if type(n) == "table" and type(n.Dir) == "string" and n.Pod then
            local list = podDirs[n.Pod]
            if not list then list = {} podDirs[n.Pod] = list end
            list[#list + 1] = n.Dir
        end
    end

    for p = 1, 4 do
        local at = J._barStart + (p - 1) * J._beat
        local size = J._size[p] or 0
        local isSpace = J._space[p]
        if (size > 0 or isSpace) and at - now < 0.8 and at - now > -0.25 then
            local id = string.format("%d|%d", rec.Bar, p)
            if not seen[id] then
                seen[id] = true
                local grade = S.aimGrade()
                local aim = BEATRUSH_AIM[grade] or BEATRUSH_AIM.PERFECT
                local jitter = 0
                if S.humanize then jitter = (math.random() - 0.5) * 0.002 end
                local when = at + aim + jitter - correction

                -- MISS = no press at all: a press aimed past the pod window
                -- lands on the next pod.
                if grade == "MISS" then
                    -- deliberately nothing
                elseif isSpace then
                    S.queuePress(when, Enum.KeyCode.Space)
                else
                    local dirs = podDirs[p] or {}
                    -- Only the first press is timed, so it goes exactly on target.
                    -- The rest follow one frame apart (the gate drops same-key
                    -- repeats inside a frame) and each uses its own direction.
                    for k = 1, size do
                        local dir = dirs[k] or dirs[1]
                        local kc = BEATUP_KEYS[dir] or KEYS[dir]
                        if kc then
                            S.queuePress(when + (k - 1) * 0.022, kc)
                        end
                    end
                end
            end
        end
    end
end

-- TOUCH AUTOPLAY
-- Press time is a caller-supplied value: OnInput hands (lane, GetServerTimeNow()
-- + audioSyncOffset) to a FrameInputGate. No scheduler, no jitter, no drift.
-- Windows (DanceGameConfig.TOUCH_SETTINGS.Judge, `Seconds`, same per difficulty):
-- Perfect ±0.08, Great ±0.14, Cool ±0.20, Bad ±0.25; no INSANE tier. Aims mid-band.
S.TOUCH_AIM = {
    INSANE  = 0.005,   -- no INSANE tier exists; the judge reads this as PERFECT
    PERFECT = 0.040,
    GREAT   = 0.110,
    COOL    = 0.170,   -- 0.20-0.25 is BAD
    -- The one midpoint that is not safe: presses land a frame late (the gate
    -- drains on RenderStep), so 0.225 spilled past 0.25 into MISS.
    BAD     = 0.210,
}

function S.touchCtx()
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnInput) ~= "function" then return nil end

    local ctx = S.touchC
    if ctx and ctx.fn == ad.OnInput then return ctx end

    local ok, ups = pcall(debug.getupvalues, ad.OnInput)
    if not ok or type(ups) ~= "table" then return nil end

    -- ad.OnInput upvalues: 3 lane map {dir -> lane}, 4 notes {lane -> array},
    -- 5 the FrameInputGate (name "FrameInputGate_Touch"); gate:Push(lane, t,
    -- extra) stores the press and flushes it on the next RenderStep.
    local laneOf, notes, gate = ups[3], ups[4], ups[5]
    if type(laneOf) ~= "table" or type(notes) ~= "table" or type(gate) ~= "table" then
        return nil
    end
    if type(gate.Push) ~= "function" then return nil end
    -- The gate carries its own name ("FrameInputGate_Touch"): requiring it
    -- keeps a different mode that also exposes these upvalues from passing.
    if not (tostring(gate.name or ""):find("Touch")) then return nil end

    ctx = {
        fn = ad.OnInput, obj = ad.OnInput,
        laneOf = laneOf, notes = notes, gate = gate,
        downIdx = 2,
    }
    S.touchC = ctx
    return ctx
end

-- Holds need the mode to believe a finger is still down: `touchPressJudge` only
-- starts `stepHold` when the Down (u231) or TouchRing (u232) upvalue is set, and
-- nothing clears them except a real release. Without it the head scores, the body MISSes.
function S.touchHoldFlags()
    local ctx = S.touchCtx()
    if not ctx then return false end
    if ctx.flagsOn == ctx.fn then return true end
    local ok = pcall(debug.setupvalue, ctx.obj, ctx.downIdx, true)
    ctx.flagsOn = ok and ctx.fn or nil
    return ok
end

-- stepHold and _sendHoldTail grade every hold tick a hardcoded "PERFECT", so
-- the body is re-rolled too. No MISS here: a started hold body cannot be "not
-- pressed", and a synthetic MISS only risks a knockout.
local HOLD_LABELS = { "PERFECT", "GREAT", "COOL", "BAD" }

function S.holdGradeFor(note, suffix)
    -- The hold body follows the locked grade directly. INSANE has no Touch tier
    -- and a locked MISS means no hold exists: PERFECT is the fallback for both.
    if S.gradeLock and S.lockGrade then
        local g = S.lockGrade
        if g == "MISS" or g == "INSANE" then g = "PERFECT" end
        return g
    end

    local t = type(note) == "table" and tonumber(note.targetTime)
    if not t then return nil end

    local key = string.format("%.3f|%s%s", t, tostring(note.id), suffix or "")
    local rolls = S.touchRoll
    local g = rolls[key]
    if g then return g end

    local w = S.gradeWeights or S.GRADE_PRESETS["Mostly Perfect"]
    local total = 0
    for _, name in ipairs(HOLD_LABELS) do total = total + (w[name] or 0) end
    if total <= 0 then g = "PERFECT" else
        local r = math.random() * total
        g = "BAD"
        for _, name in ipairs(HOLD_LABELS) do
            r = r - (w[name] or 0)
            if r <= 0 then g = name break end
        end
    end

    rolls[key] = g
    S.lastRoll = g
    S.rollCount[g] = (S.rollCount[g] or 0) + 1
    return g
end

-- Wraps the live mode object once per match; the originals are kept ON THE MODE
-- so a reload restores them first. Otherwise wrappers stack and the stale one
-- keeps rerolling grades with weights nobody can change any more.
function S.installHoldHook()
    local mode = S.getMode()
    if type(mode) ~= "table" or S.holdHookMode == mode then return end

    if mode._nsmwHoldOrig then
        if type(mode._nsmwHoldOrig.applyHit) == "function" then
            mode.applyHit = mode._nsmwHoldOrig.applyHit
        end
        if type(mode._nsmwHoldOrig.sendHoldTail) == "function" then
            mode._sendHoldTail = mode._nsmwHoldOrig.sendHoldTail
        end
        mode._nsmwHoldOrig = nil
    end

    if type(S.touchRoll) ~= "table" then S.touchRoll = {} end

    local origHit = mode.applyHit
    local origTail = mode._sendHoldTail
    -- Groove has no applyHit: its holds are graded only at the tail.
    if type(origHit) ~= "function" and type(origTail) ~= "function" then return end

    mode._nsmwHoldOrig = {
        applyHit = type(origHit) == "function" and origHit or nil,
        sendHoldTail = type(origTail) == "function" and origTail or nil,
    }

    if type(origHit) == "function" then
        mode.applyHit = function(self, note, rating, ...)
            if rating == "PERFECT" and (S.randomGrades or (S.gradeLock and S.lockGrade))
                and type(note) == "table" and note.tick then
                local g = S.holdGradeFor(note, "#tick")
                if g then rating = g end
            end
            return origHit(self, note, rating, ...)
        end
    end

    if type(origTail) == "function" then
        mode._sendHoldTail = function(self, note, rating, ...)
            if rating == "PERFECT" and (S.randomGrades or (S.gradeLock and S.lockGrade))
                and type(note) == "table" and note.holdEnd then
                local g = S.holdGradeFor(note, "#tail")
                if g then rating = g end
            end
            return origTail(self, note, rating, ...)
        end
    end

    S.holdHookMode = mode
end

function S.scanTouch()
    -- A new match rebuilds the note tables and the gate: a cached ctx would push
    -- into the previous match's gate, where every press is silently discarded.
    local stamp = tostring(S.session) .. "|" .. tostring(Controller.GameStartTime)
    if S.touchStamp ~= stamp then
        S.touchStamp = stamp
        S.touchSeen = {}
        S.touchRoll = {}
        S.touchC = nil
    end

    local ctx = S.touchCtx()
    if not ctx then return end
    local seen = S.touchSeen
    -- The grade roll is pinned per note, not re-rolled every frame: a note
    -- still waiting for its aim moment would otherwise spend one roll per
    -- frame and the realised distribution would drift from the weights.
    local rolls = S.touchRoll

    if S.autoKeys then pcall(S.touchHoldFlags) end
    if S.randomGrades or (S.gradeLock and S.lockGrade) then pcall(S.installHoldHook) end

    local now = workspace:GetServerTimeNow()

    local ready
    for dir, lane in pairs(ctx.laneOf) do
        local list = ctx.notes[lane]
        if type(list) == "table" and #list > 0 then
            -- Scan the whole lane, not just its head: a hold occupies the head
            -- of its lane for its entire body. Due notes are picked by time.
            local pick, nextT = nil, math.huge
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" and not e.isProcessed and not e.demo
                    and type(e.targetTime) == "number" then
                    local t = e.targetTime
                    local key = string.format("%.3f|%s", t, tostring(e.id))
                    if not seen[key] then
                        local age = now - t
                        if age > 0.24 then
                            -- Outside every window this mode has: mark it so
                            -- it is not retried every frame for the rest of
                            -- the song.
                            seen[key] = true
                        elseif age > -0.02 then
                            if not pick or t < pick.t then
                                pick = { lane = lane, t = t, e = e, key = key, dir = dir }
                            end
                        end
                    end
                end
            end

            -- The note the press could be mis-attributed to is the nearest one
            -- strictly AFTER the pick, whatever its state: touchTarget runs on
            -- the live list and a seen-but-unjudged note is still a candidate.
            if pick then
                for i = 1, #list do
                    local e = list[i]
                    if type(e) == "table" and not e.isProcessed and not e.demo
                        and type(e.targetTime) == "number"
                        and e.targetTime > pick.t and e.targetTime < nextT then
                        nextT = e.targetTime
                    end
                end
            end

            if pick then
                local grade = rolls[pick.key]
                if not grade then
                    grade = S.aimGrade()
                    rolls[pick.key] = grade
                end

                if grade == "MISS" then
                    -- Deliberate non-press: the game's own expiry loop turns it
                    -- into MISS. Pressing late here would land on the NEXT note
                    -- in the lane instead.
                    seen[pick.key] = true
                else
                    local aim = S.TOUCH_AIM[grade] or S.TOUCH_AIM.PERFECT
                    -- touchTarget judges the EARLIEST note in its window and only
                    -- falls back to "nearest" past CoolLate (0.20 s): any aim up to
                    -- CoolLate is safe; past it the press must stay under half the gap.
                    local COOL_LATE = 0.20
                    if aim > COOL_LATE and nextT < math.huge then
                        local gap = nextT - pick.t
                        if gap > 0 and gap <= aim * 2 then
                            aim = math.min(aim, COOL_LATE - 0.005)
                        end
                    end
                    if now - pick.t >= aim then
                        ready = ready or {}
                        ready[#ready + 1] = {
                            lane = pick.lane, t = pick.t, aim = aim,
                            key = pick.key, dir = pick.dir,
                        }
                    end
                end
            end
        end
    end

    if not ready then return end
    table.sort(ready, function(a, b) return a.t < b.t end)

    -- Exactly one press per gate flush: a chord note's allowed-set is only its
    -- own lane, so two presses in one batch self-block and both expire as MISS.
    -- The judged value is the timestamp, so a chord still scores a frame apart.
    if #ctx.gate.pending > 0 then return end
    local job = ready[1]
    seen[job.key] = true
    pcall(function()
        ctx.gate:Push(job.lane, job.t + job.aim, { actionName = job.dir })
    end)
end

-- GROOVE AUTOPLAY
-- Groove judges presses in its own clock: mode._now() is os.clock() pinned to
-- GameStartTime + Controller.audioSyncOffset, so the raw server clock lands
-- ~20-55 ms off (one grade low). ad.OnLanePressed(mode, lane) = a real arrow press.

-- Signed offset added to targetTime (negative = early). Fallbacks are the measured
-- windows; early and late differ and they scale with tempo, so the live mode's
-- table is read. A press more than ~0.32 early is discarded, so BAD is aimed LATE.
function S.grooveAimOffset(grade, win, gap)
    local pE = tonumber(win.PerfectEarly) or 0.08
    local gE = tonumber(win.GreatEarly) or 0.19
    local cE = tonumber(win.CoolEarly) or 0.32
    local cL = tonumber(win.CoolLate) or 0.16
    local bL = tonumber(win.BadLate) or 0.40
    if grade == "PERFECT" then
        return -math.min(0.03, pE * 0.4)
    elseif grade == "GREAT" then
        return -(pE + (gE - pE) * 0.5)
    elseif grade == "COOL" then
        return -(gE + (cE - gE) * 0.5)
    elseif grade == "BAD" then
        -- Late, but clear of autoMiss and under half the gap to the next note
        -- (a late press is judged against the nearest note in the lane). With
        -- no gap to spare BAD is not reachable and COOL is the fallback.
        local o = math.min(0.20, (cL + bL) * 0.5)
        if gap and gap > 0 then o = math.min(o, gap * 0.45) end
        if o <= cL + 0.005 then return -(gE + (cE - gE) * 0.5) end
        return o
    end
    return 0
end

-- Per-match view of the mode: chart, windows and adapter all die with the mode
-- object, so the ctx is rebuilt whenever any of them changes identity.
function S.grooveCtx()
    if tostring(Controller.currentMode or ""):find("Groove", 1, true) == nil then return nil end
    local mode = S.getMode()
    if type(mode) ~= "table" then return nil end
    if type(mode.BuildChart) ~= "function" or type(mode._now) ~= "function" then return nil end
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnLanePressed) ~= "function" then return nil end

    local ok, ups = pcall(debug.getupvalues, mode.BuildChart)
    if not ok or type(ups) ~= "table" then return nil end
    local chart, win
    for _, u in ipairs(ups) do
        if type(u) == "table" then
            if type(u.PerfectEarly) == "number" then win = u end
            local first = rawget(u, 1)
            if not chart and type(first) == "table" and first.lane ~= nil then chart = u end
        end
    end
    if not chart or #chart == 0 or not win then return nil end

    local ctx = S.grooveC
    if ctx and ctx.chart == chart and ctx.win == win and ctx.ad == ad then return ctx end
    -- New match: grades from the previous chart are dead. Precompute the gap to
    -- the next note in the lane: a late press is attributed to the nearest note.
    local gap, lastT = {}, {}
    for i = #chart, 1, -1 do
        local n = chart[i]
        local t, lane = tonumber(n.targetTime), n.lane
        if t and lane then
            gap[n] = lastT[lane] and (lastT[lane] - t) or nil
            lastT[lane] = t
        end
    end
    ctx = { mode = mode, ad = ad, chart = chart, win = win, rolls = {}, skip = {}, gap = gap }
    S.grooveC = ctx
    return ctx
end

function S.scanGroove()
    local ctx = S.grooveCtx()
    if not ctx then return end
    if S.randomGrades or (S.gradeLock and S.lockGrade) then pcall(S.installHoldHook) end
    local ok, now = pcall(ctx.mode._now, ctx.mode)
    if not ok or type(now) ~= "number" then return end

    -- Earliest note still in play. Chart order is by targetTime, but the loop
    -- does not trust that: a trimmed chart can leave a hole.
    local pick, pickT
    for i = 1, #ctx.chart do
        local n = ctx.chart[i]
        local t = tonumber(n.targetTime)
        if t then
            if t - now > 1.5 then break end
            if not n.isProcessed and not n.demo and not ctx.skip[n] then
                if t + 0.30 >= now and (not pickT or t < pickT) then
                    pick, pickT = n, t
                end
            end
        end
    end
    if not pick then return end

    local grade = ctx.rolls[pick]
    if not grade then
        grade = S.aimGrade()
        ctx.rolls[pick] = grade
    end
    if grade == "MISS" then
        -- Deliberate non-press: the mode's own _autoMiss turns it into MISS.
        ctx.skip[pick] = true
        return
    end

    local target = pickT + S.grooveAimOffset(grade, ctx.win, ctx.gap[pick])
    local d = target - now
    if d > 0.02 then return end
    if d > 0 then
        -- Spin only the last ~20 ms: the pump wakes every 10 ms, so handing
        -- the remainder to task.wait() would cost a whole frame and land the
        -- press one grade late.
        local giveUp = os.clock() + d + 0.03
        repeat
            local ok2, n2 = pcall(ctx.mode._now, ctx.mode)
            if not ok2 or type(n2) ~= "number" then return end
            now = n2
        until now >= target or os.clock() > giveUp
    end

    pcall(ctx.ad.OnLanePressed, ctx.mode, pick.lane)
end

-- BUBBLE AUTOPLAY
-- Each Heartbeat the mode calls a per-bubble judge through BubbleUI.TryKeyboardHit
-- with the bubble's centre: judge(noteId, instance, screenPosition) is the exact
-- judge a real tap reaches, no synthesised input or mouse movement needed.
function S.bubbleJudgeMap(mode)
    local ui = mode and mode.UI
    local mods = ui and ui.Modules
    local general = mods and mods.General
    local BUI = general and general.BubbleUI
    if type(BUI) ~= "table" or type(BUI.TryKeyboardHit) ~= "function" then return nil end

    local ok, ups = pcall(debug.getupvalues, BUI.TryKeyboardHit)
    if not ok or type(ups) ~= "table" then return nil end

    -- TryKeyboardHit upvalue 8 is the instance -> closure map (7 = the BubbleUI
    -- module, 2 = the canvas layout cache). Verify the shape: a client update
    -- can move it, and this must not call the wrong thing.
    local map = ups[8]
    if type(map) == "table" then
        for k, v in pairs(map) do
            if typeof(k) ~= "Instance" or type(v) ~= "function" then map = nil break end
        end
    else
        map = nil
    end

    if not map then
        for i = 1, #ups do
            local cand = ups[i]
            if type(cand) == "table" then
                local looksRight = false
                for k, v in pairs(cand) do
                    if typeof(k) ~= "Instance" or type(v) ~= "function" then looksRight = false break end
                    looksRight = true
                end
                if looksRight then map = cand break end
            end
        end
    end

    if type(map) ~= "table" then return nil end
    return map, BUI
end

function S.scanBubble()
    local mode = S.getMode()
    if not mode then return end

    local map, BUI = S.bubbleJudgeMap(mode)
    if not map then return end

    -- Hard Bubble is the osu-style variant with a much tighter 300 window, so
    -- the aim bands are narrower there. The mode object is rebuilt every
    -- match; its name is stable.
    S.bubbleHard = tostring(Controller.currentMode or ""):find("Hard", 1, true) ~= nil

    local seen = S.bubbleSeen
    if not seen then seen = {} S.bubbleSeen = seen end

    -- Judgement runs on GetServerTimeNow() + Controller.audioSyncOffset; the raw
    -- clock fires ~20-55 ms late, a whole grade at these windows.
    local now = workspace:GetServerTimeNow() + (Controller.audioSyncOffset or 0)

    -- Collect every due note, then fire in target order: on Medium/Hard the mode
    -- calls MissEarlierNotes before scoring a hit, so touching a later bubble
    -- fails every earlier un-hit one, and pairs() order is arbitrary.
    local due
    for inst, judge in pairs(map) do
        -- A pooled bubble that has gone back to the pool has no parent; skip
        -- those rather than calling a closure whose note is already retired.
        if inst.Parent then
            local ok, _, target, slider, spent, _, id = pcall(BUI.GetInternalData, inst)
            if ok and type(target) == "number" and id ~= nil and not spent and not seen[id] then
                if now >= target then
                    due = due or {}
                    due[#due + 1] = {
                        inst = inst, judge = judge, at = target, id = id,
                        slider = slider == true,
                    }
                end
            end
        end
    end

    if not due then return end
    table.sort(due, function(a, b) return a.at < b.at end)

    -- Random Grades works from the other side here: the judge is simply CALLED
    -- later, because a bubble's verdict is a pure function of (call time -
    -- target).
    local spread
    if S.randomGrades then
        spread = S.bubbleHard and S.GRADE_SPREAD_BUBBLE_HARD or S.GRADE_SPREAD_BUBBLE
    end

    -- Firing clock is monotonic in target order: two notes a few ms apart can
    -- draw delays that swap them, which MissEarlierNotes scores as MISS. Each
    -- note fires at max(own time, previous fire + 4 ms); rarely binds.
    local MIN_GAP = 0.004
    local prevAt = -math.huge

    for _, item in ipairs(due) do
        seen[item.id] = true
        local pos = item.inst.AbsolutePosition + item.inst.AbsoluteSize / 2
        if spread then
            -- One roll per bubble. Slider heads are pinned to PERFECT: the body
            -- is tracked from the moment the head is judged.
            local grade = S.aimGrade()
            if item.slider then grade = "PERFECT" end
            if spread[grade] == nil then grade = "PERFECT" end
            if grade ~= "MISS" then
                -- `now` is the judge clock (raw + audioSyncOffset) but
                -- S.waitUntil compares against the raw clock.
                local at = workspace:GetServerTimeNow() + S.rollOffset(grade, spread)
                if at < prevAt + MIN_GAP then at = prevAt + MIN_GAP end
                prevAt = at
                task.spawn(function()
                    -- Spinning the whole delay would freeze the client for up
                    -- to a third of a second on a MISS roll.
                    S.waitUntil(at)
                    pcall(item.judge, item.inst, item.inst, pos)
                end)
            end
            -- A MISS roll simply does not call the judge: the bubble's own
            -- timeout registers the miss.
        else
            pcall(item.judge, item.inst, item.inst, pos)
        end
    end
end

-- Slider bodies (Medium/Hard): the head scores like a tap, then the pointer must
-- stay on the ball for the whole body. Called once per frame after scanBubble.
function S.bubbleSliderCtx(mode)
    -- The mode object and every one of its closures is rebuilt when a song
    -- starts, so the ctx is cached on S and keyed by the mode.
    local RU = mode and mode.RenderUpdate
    if type(RU) ~= "function" then return nil end

    local ctx = S.bubbleCtx
    if ctx and ctx.mode == mode and ctx.update == RU then return ctx end

    local ok, ups = pcall(debug.getupvalues, RU)
    if not ok or type(ups) ~= "table" then return nil end

    -- The slider list is the table whose values carry duration + evTimes; the
    -- plain tap list has neither. Identify it by shape rather than by index so
    -- a client update that renumbers upvalues does not silently track nothing.
    local sliders
    for i = 1, #ups do
        local cand = ups[i]
        if type(cand) == "table" then
            local found = false
            for _, e in pairs(cand) do
                if type(e) == "table"
                    and type(rawget(e, "evTimes")) == "table"
                    and type(rawget(e, "duration")) == "number"
                then found = true break end
            end
            if found then sliders = cand break end
        end
    end
    if not sliders then return nil end

    -- smoothServerTime (GetServerTimeNow + audioSyncOffset, smoothed: the clock
    -- the update loop acts on) is found by its source line (302); the hold flag
    -- is the table with .Z and .X.
    local smooth, hold
    for i = 1, #ups do
        local v = ups[i]
        if type(v) == "function" and not smooth then
            local okl, line = pcall(debug.info, v, "l")
            if okl and line == 302 then smooth = v end
        elseif type(v) == "table" and rawget(v, "Z") ~= nil and rawget(v, "X") ~= nil then
            hold = v
        end
    end
    if not smooth then return nil end

    -- sliderScreenPos is upvalue 1 of postProcessHeadJudgement, which is found
    -- by its source line (511).
    local screenPos
    for i = 1, #ups do
        local v = ups[i]
        if type(v) == "function" then
            local okl, line = pcall(debug.info, v, "l")
            if okl and line == 511 then
                local oku, sub = pcall(debug.getupvalues, v)
                if oku and type(sub[1]) == "function" then screenPos = sub[1] end
                break
            end
        end
    end
    if not screenPos then return nil end

    -- Synthetic cursor (mousemoveabs is refused while isgameactive() is false):
    -- RenderUpdate upvalue idx 7 = "a cursor exists", idx 13 = Vector2 canvas
    -- position, idx 12 = table whose .Z is "pointer held". 14 is nil; game's comment off by one.
    ctx = {
        mode = mode, update = RU, sliders = sliders,
        smooth = smooth, hold = hold, screenPos = screenPos,
        cursorIdx = 13, flagIdx = 7,
    }
    S.bubbleCtx = ctx
    return ctx
end

function S.updateBubbleSliders()
    local mode = S.getMode()
    if not mode then return end
    local ctx = S.bubbleSliderCtx(mode)
    if not ctx then return end

    -- smoothServerTime yields the same clock the update loop acts on. Passing
    -- a dt keeps its internal EMA advancing at the frame rate it expects.
    local okNow, v24 = pcall(ctx.smooth, 1 / 60)
    if not okNow or type(v24) ~= "number" then v24 = workspace:GetServerTimeNow() end

    local BUI = mode.UI and mode.UI.Modules and mode.UI.Modules.General
        and mode.UI.Modules.General.BubbleUI
    if type(BUI) ~= "table" then return end
    local okLc, layout = pcall(BUI.GetLayoutCache)
    local okCc, canvas = pcall(BUI.GetCachedCanvasPos)
    if not okLc or not okCc then return end

    -- Only one cursor exists, so track the slider that ends soonest. PRE-ARM:
    -- the frame a head is hit, the tracking test (`v13 <= radius^2`) runs later
    -- in the same RenderUpdate pass, so the cursor must already be on the ball.
    local PREARM = 0.08
    local best, bestEnd = nil, math.huge
    for _, e in pairs(ctx.sliders) do
        local note = rawget(e, "note")
        if type(note) == "table" then
            local dur = rawget(e, "duration") or 0
            local target = note.targetTime or 0
            local endsAt = target + dur
            local live = rawget(e, "headHit")
                or (v24 >= target - PREARM and v24 <= target + 0.15)
            if live and endsAt + 0.3 > v24 and endsAt < bestEnd then
                best, bestEnd = e, endsAt
            end
        end
    end

    if not best then
        if ctx.hold then ctx.hold.Z = false end
        return
    end

    local note = rawget(best, "note")
    local dur = rawget(best, "duration")
    if type(dur) ~= "number" or dur <= 0 then return end

    -- Clamped: while pre-armed the target is still in the future, and a
    -- negative progress makes getPositionOnSlider extrapolate off the head.
    local progress = math.max(0, (v24 - (note.targetTime or 0)) / dur)
    local okPos, px, py = pcall(ctx.screenPos, best, progress, layout, canvas)
    if not okPos or type(px) ~= "number" or type(py) ~= "number" then return end

    -- Held last: the flag has to be true on the same frame the cursor lands,
    -- or the hold test sees a position with no button behind it.
    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, true)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, Vector2.new(px, py))
    if ctx.hold then ctx.hold.Z = true end
end

-- Puts the render loop back the way it was found: leaving a Bubble match with
-- the synthetic cursor still installed makes every later mode read a frozen
-- pointer.
function S.releaseBubbleSliders()
    local ctx = S.bubbleCtx
    if not ctx then return end
    if ctx.hold then pcall(function() ctx.hold.Z = false end) end
    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, false)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, nil)
    S.bubbleCtx = nil
end

-- FREESTYLE: no RenderArrows and no mode.OnInput; the handler is S.adapter.OnInput.
-- CLASSIC_SETTINGS.CandidateRows = 3 per bar, a row being a digit string (Keys),
-- one numpad direction per digit; any one completes it. The bar after a judged
-- one is locked, so refusals are the game declining input, not a dropped key.
S.freestylePick = S.freestylePick or "Shortest"
S.FREESTYLE_PICKS = { "Shortest", "First", "Second", "Third", "Longest", "Random" }
S.fsChosen = S.fsChosen or "-"
S.fsBar = S.fsBar or {}

local FS_KEY = {
    ["1"] = Enum.KeyCode.KeypadOne,   ["2"] = Enum.KeyCode.KeypadTwo,
    ["3"] = Enum.KeyCode.KeypadThree, ["4"] = Enum.KeyCode.KeypadFour,
    ["6"] = Enum.KeyCode.KeypadSix,   ["7"] = Enum.KeyCode.KeypadSeven,
    ["8"] = Enum.KeyCode.KeypadEight, ["9"] = Enum.KeyCode.KeypadNine,
}

-- Fresh read of one FreestyleModeClient.OnInput adapter upvalue; the ref
-- upvalues change on every press, so no snapshot. 1 rowComplete, 2 inPlay,
-- 3 GuideBus, 4 liveBar, 5 finishPending, 6 finished, 7 typed, 10 finish rows,
-- 12 FreestylePacing, 16 live candidates, 17 locked keys.
function S.fsVal(i)
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnInput) ~= "function" then return nil end
    local ok, v = pcall(debug.getupvalue, ad.OnInput, i)
    return ok and v or nil
end

function S.fsPickIdx(rows)
    local n = #rows
    if n <= 0 then return 0 end
    local p = S.freestylePick
    if p == "First" then return 1 end
    if p == "Second" then return math.min(2, n) end
    if p == "Third" then return math.min(3, n) end
    if p == "Random" then return math.random(n) end
    if p == "Longest" then
        local best, bi = -1, 1
        for i = 1, n do
            local len = #tostring(rows[i] and rows[i].Keys or "")
            if len > best then best, bi = len, i end
        end
        return bi
    end
    -- Shortest (default): fewest keys to type, so the least chance of the
    -- frame gate swallowing one mid-sequence.
    local best, bi = math.huge, 1
    for i = 1, n do
        local len = #tostring(rows[i] and rows[i].Keys or "")
        if len < best then best, bi = len, i end
    end
    return bi
end

function S.freestyleBar(bar, sess)
    local mode = S.getMode()
    if not mode then return end
    local dbg = S.fsDebug
    local function note(k)
        if dbg then dbg[bar] = k end
    end
    local dur = Controller.currentBarDuration
    local gst = Controller.GameStartTime
    if type(dur) ~= "number" or dur <= 0 or type(gst) ~= "number" then note("noclock") return end

    local hit = gst + (bar - 1) * dur + dur * 0.75
    local trace = { spawn = (workspace:GetServerTimeNow() - hit) * 1000 }
    if S.fsTrace then S.fsTrace[bar] = trace end
    local now0 = workspace:GetServerTimeNow()
    if hit - now0 < -0.05 then note("late") return end

    -- The bar N gate opens when N goes live or at phase 0.75 (CanTypeNow), so the
    -- deadline is tied to the hit: a break bar before N can spawn this worker two
    -- bars early. Poll lag lands +20..+32 ms on the Space press (aimed +13): waitAudible.
    local hitsession = S.session
    local deadline = os.clock() + math.min(6, math.max(0.25, (hit - now0) + 0.45))
    local open = false
    while os.clock() < deadline do
        if S.session ~= sess then return end
        if S.fsVal(1) == true then open = true break end
        local okc, can = pcall(mode.CanTypeNow, mode)
        if okc and can then
            if S.fsVal(2) == true then open = true break end
            local okp, pre = pcall(mode.PretypesIntoPlay, mode)
            if okp and pre == true then open = true break end
        end
        -- Locked one bar ahead: the only opening is phase 0.75 of the LIVE bar,
        -- a real clock time, so sleep straight to it instead of polling frames.
        -- When the live bar is the target, that mark IS `hit`.
        local live = S.fsVal(4)
        local gate = S.fsVal(12)
        if type(live) == "number" and type(gate) == "number"
            and gate == live + 1 and (live == bar or live == bar - 1)
        then
            local gateTime = gst + (live - 1) * dur + dur * 0.75
            S.waitAudible(gateTime - 0.002)
            if S.session ~= hitsession then return end
            open = true
            break
        end
        task.wait()
    end
    if not open then note("gate") return end
    trace.gate = (workspace:GetServerTimeNow() - hit) * 1000

    -- A prefix left over from an earlier bar would get the next keys appended to
    -- it, so clear through the mode's own API instead of poking upvalue 7.
    if S.fsVal(1) ~= true and tostring(S.fsVal(7) or "") ~= "" then
        pcall(mode.ClearSequence, mode)
        task.wait(0.03)
    end

    -- The last bar of a session is a "finish" row; its candidates only exist
    -- after the mode builds them, so ask it to build them first.
    local finished = S.fsVal(6) == true
    if not finished and S.fsVal(5) == true and tostring(S.fsVal(7) or "") == "" then
        pcall(mode.ActivateFinish, mode, S.fsVal(4) or bar)
        task.wait()
        finished = S.fsVal(6) == true
    end

    local rows
    if finished then
        local fr = S.fsVal(10)
        if type(fr) == "table" and #fr > 0 then rows = fr end
    end
    if not rows then
        local okl, lvl = pcall(mode.LevelForNextMove, mode)
        if okl and lvl then
            if not S.fsModules then
                local okd, FD = pcall(function() return require(Shared.FreestyleDataset) end)
                local okg, CN = pcall(function() return require(SYSTEM.DanceGameConfig) end)
                if okd and okg then S.fsModules = { FD = FD, CN = CN } end
            end
            local mods = S.fsModules
            if mods then
                local ds = ((mods.CN.CLASSIC_SETTINGS or {})[Controller.currentMode] or {}).DataSet
                    or "Normal"
                local okc, cand = pcall(mods.FD.FindCandidates, ds, lvl, "", 3, nil, S.fsVal(17))
                if okc and type(cand) == "table" and #cand > 0 then rows = cand end
            end
        end
    end
    if not rows then note("norows") return end

    -- Dictation is synchronous (HandleInputBegan fires DirectionPressed before it
    -- returns), so the row is typed in one frame. The dataset row only seeds the
    -- FIRST key; the mode then accepts only rows from its own live list (u16).
    local typed = tostring(S.fsVal(7) or "")
    local target
    local guard = 0

    while S.fsVal(1) ~= true and guard < 80 do
        guard = guard + 1
        local list = S.fsVal(16)
        if type(list) == "table" and #list > 0 then
            local live = list[S.fsPickIdx(list)]
            if live and live.Keys then target = tostring(live.Keys) end
        end
        if not target then
            -- No live list yet (finish rows keep theirs in upvalue 10): fall
            -- back to the dataset row.
            local seed = rows[S.fsPickIdx(rows)]
            if seed and seed.Keys then target = tostring(seed.Keys) end
        end
        if not target or #typed >= #target then break end

        local kc = FS_KEY[target:sub(#typed + 1, #typed + 1)]
        if not kc then break end
        S.pressKey(kc)
        local now = tostring(S.fsVal(7) or "")
        if now == typed then
            -- The press did not land: one retry, then stop instead of spraying
            -- extra keys into whatever bar is live now.
            S.pressKey(kc)
            now = tostring(S.fsVal(7) or "")
            if now == typed then break end
        end
        if #now < #typed then
            -- Sequence was reset: this row is not one the mode accepts.
            note("reset:" .. now)
            return
        end
        typed = now
    end

    if S.fsVal(1) ~= true then
        note("incomplete:" .. tostring(S.fsVal(7) or "") .. "/" .. tostring(target or "?"))
        return
    end

    note("ok")

    trace.typed = (workspace:GetServerTimeNow() - hit) * 1000

    S.fsChosen = tostring(S.fsVal(7) or target or "-")

    -- Space carries the grade, same contract as the arrow modes. MISS is a
    -- deliberate non-press. Measured: +2 ms INSANE, +55 GREAT, +130 COOL,
    -- +220 BAD.
    if not S.autoSpace then return end
    local grade = S.aimGrade()
    if grade == "MISS" then return end
    local offset = S.offsets[grade] or 0.002
    if S.randomGrades then offset = S.rollOffset(grade) end
    if S.humanize and S.spaceJitter then
        offset = offset + (math.random() - 0.5) * S.spaceJitter
    end
    offset = math.max(0, offset)
    S.waitAudible(hit + offset)
    if S.session ~= sess then return end
    local st = workspace:GetServerTimeNow()
    local aud = Controller.audibleServerTime
    local cb = Controller.currentBarHitTime
    S.pressKey(Enum.KeyCode.Space)
    if S.fsTiming then
        S.fsTiming[bar] = {
            st = (st - hit) * 1000,
            aud = (aud - hit) * 1000,
            cb = (type(cb) == "number") and ((cb - hit) * 1000) or -9999,
        }
    end
end

-- Called from the pump: plans the NEXT bar while the current one is live, since
-- the gate for N+1 opens in the last quarter of bar N. Planning the current bar
-- at its start misses that window and half the bars stay empty.
function S.scanFreestyle()
    if not S.freestyleActive then return end
    local live = S.fsVal(4)
    if type(live) ~= "number" or live <= 0 then return end
    -- A new song restarts at bar 1; drop the plan so an old entry cannot block
    -- the same bar number in the next run.
    if S.fsLive and live < S.fsLive then S.fsBar = {} end
    S.fsLive = live
    if S.fsVal(1) == true then return end

    local nextBar = live + 1
    if S.fsBar[nextBar] then return end

    local ph
    local okp, p = pcall(Controller.GetPhaseAtBar, Controller, nextBar)
    if okp then ph = p end
    if not ph or (ph.Type ~= "Play" and ph.Type ~= "Finish") then return end

    -- GuideBus slots demo/gap bars between play bars; typing against one would
    -- target rows the game is not accepting.
    local GB = S.fsVal(3)
    if type(GB) == "table" and GB.Active and type(GB.IsDemoBar) == "function" then
        local okd, demo = pcall(GB.IsDemoBar, nextBar)
        if okd and demo then return end
    end

    S.fsBar[nextBar] = true
    local sess = S.session
    task.spawn(function() pcall(S.freestyleBar, nextBar, sess) end)
end

function S.installRenderHook()
    local mode = S.getMode()
    if not mode or not mode.UI or type(mode.UI.RenderArrows) ~= "function" then return false end
    if not S.isOwner() then return false end

    if S.renderMode == mode and S.hookedFn and mode.UI.RenderArrows == S.hookedFn then
        return true
    end
    if mode.UI.RenderArrows == S.hookedFn then
        S.renderMode = mode
        return true
    end
    if S.renderMode and S.origRender and S.hookedFn and S.renderMode.UI.RenderArrows == S.hookedFn then
        pcall(function() S.renderMode.UI.RenderArrows = S.origRender end)
    end

    local orig = mode.UI.RenderArrows
    if orig == S.hookedFn then return true end

    S.origRender = orig
    S.renderMode = mode
    S.barsSeen = {}

    local hook = function(self, arrows, bar)
        local r = orig(self, arrows, bar)
        if S.enabled and S.autoKeys and type(arrows) == "table" and #arrows > 0 then
            if not S.barsSeen[bar] then
                S.barsSeen[bar] = true
                S.planBar(arrows, bar)
            end
        end
        return r
    end

    S.hookedFn = hook
    mode.UI.RenderArrows = hook
    return true
end

function S.rehook(attempts)
    attempts = attempts or 1
    if not S.isOwner() then return false end
    pcall(S.installMashRelay)
    for i = 1, attempts do
        S.adapter, S.idmap = nil, nil
        local ad, idmap = getAdapter()
        local any = false
        -- OneTwo's adapter has only OnInput and no arrow idmap, so it is matched
        -- by name: every OneTwo mode ends in "OneTwoPartyMode".
        local modeName = tostring(Controller.currentMode or "")
        local isOneTwo = modeName:find("OneTwo") ~= nil
        local isBeatRush = modeName:find("BeatRush") ~= nil
        local isFreestyle = modeName:find("Freestyle") ~= nil
        -- Touch has an adapter with OnInput but no arrow idmap (its upvalue 7 is
        -- DanceGameConfig), so it is matched by name AND by its FrameInputGate.
        local isTouch = modeName:find("Touch") ~= nil
            and S.touchCtx() ~= nil
        S.touchActive = isTouch
        -- Bubble by NAME plus BubbleUI: UI.Modules.General is shared by every
        -- mode, so the object alone left S.bubbleActive stuck on after a match.
        local isBubble = false
        do
            local m = S.getMode()
            local BUI = m and m.UI and m.UI.Modules and m.UI.Modules.General
                and m.UI.Modules.General.BubbleUI
            isBubble = modeName:find("Bubble") ~= nil
                and type(BUI) == "table"
                and type(BUI.TryKeyboardHit) == "function"
            if isBubble and S.bubbleModeObj ~= m then
                -- New match: the judge map is rebuilt with the mode, and the
                -- seen table must not carry ids from the previous song.
                S.bubbleModeObj = m
                S.bubbleSeen = {}
            end
        end
        S.bubbleActive = isBubble
        S.beatRushActive = isBeatRush
        -- Groove has no OnInput and no ApplyRating: matched by name only, since
        -- its chart is built a frame or two after the mode goes live.
        local isGroove = modeName:find("Groove") ~= nil
        if isGroove then any = true end
        -- Freestyle has no arrow idmap and no mode-level OnInput; requiring the
        -- adapter keeps a classic mode (which also has a .UI) from matching.
        if isFreestyle and ad and type(ad.OnInput) == "function" then
            S.freestyleActive = true
            S.onetwoActive = false
            any = true
        else
            S.freestyleActive = false
        end
        if isBeatRush and ad then
            S.onetwoActive = false
            any = true
        elseif isTouch and ad then
            S.onetwoActive = false
            any = true
        elseif isOneTwo and ad then
            S.onetwoActive = true
            any = true
        elseif ad and idmap then
            S.onetwoActive = false
            S.installRenderHook()
            any = true
        else
            S.onetwoActive = false
        end
        -- The BeatUp lane contract exists independently of the arrow adapter,
        -- so it is installed whether or not a classic row adapter resolved.
        if S.installBeatUpHook() then any = true end
        if S.installRatingHook() then any = true end
        if any then return true end
        if i < attempts then task.wait(0.7) end
    end
    return false
end

-- HELPERS
local function fmt(n)
    if type(n) ~= "number" then return tostring(n) end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function say(msg, kind)
    -- S.notify already prints; printing here as well double-logged every action.
    if S.notify then
        pcall(S.notify, msg, kind or "info")
    else
        print("[nsmw] " .. tostring(msg))
    end
end

-- MATCH CONTROL
-- RoomClient keeps two internal flags (entering / leaving) that stay stuck after
-- a match ends and make Create return false forever; clear them before asking.
local function runEnterFn()
    local ok, fn = pcall(debug.getupvalue, RoomClient.Create, 1)
    if ok and type(fn) == "function" then return fn end
end

local function clearRoomWedge()
    local fn = runEnterFn()
    if not fn then return false end
    pcall(debug.setupvalue, fn, 1, false)
    pcall(debug.setupvalue, fn, 2, false)
    return true
end

local function attachRoom(rid)
    local fn = runEnterFn()
    if not fn then return false end
    local _, er = pcall(debug.getupvalue, fn, 12)
    if type(er) ~= "function" then return false end
    local ok, r = pcall(function() return er(rid, nil) end)
    return ok and r == true
end

local function currentRoomId()
    local info = RoomClient.GetRoomInfo()
    if type(info) == "table" and info.RoomId then return info.RoomId end
end

function S.findSong(query)
    local db = SongUtils and SongUtils.DATABASE
    if not db or not query or query == "" then return nil end
    local low = tostring(query):lower()
    for _, v in pairs(db) do
        local name = tostring(v.Name or v.Title or ""):lower()
        if name:find(low, 1, true) then return v end
    end
end

-- Song choice: an explicit query wins, otherwise random, never repeating the
-- previous pick. Some songs ship audio that never loads: StartGame then waits
-- for IsLoaded forever, so every candidate is probed once (audioProbe) and skipped.
local audioProbe = {}

function S.songAudioOk(song)
    local id = song and tostring(song.ID or "") or ""
    if id == "" then return false end

    local cached = audioProbe[id]
    if cached ~= nil then return cached end

    local snd = Instance.new("Sound")
    snd.SoundId = id
    snd.Volume = 0
    snd.Parent = SoundService
    task.spawn(function()
        pcall(function() ContentProvider:PreloadAsync({ snd }) end)
    end)
    local deadline = os.clock() + 2.5
    while not snd.IsLoaded and os.clock() < deadline do task.wait(0.05) end
    local ok = snd.IsLoaded == true and (snd.TimeLength or 0) > 0
    snd:Destroy()

    audioProbe[id] = ok
    return ok
end

function S.selectSong()
    local db = SongUtils and SongUtils.DATABASE
    if not db then return nil end

    local wanted = S.findSong(S.songQuery)
    if wanted and S.songAudioOk(wanted) then
        S.lastSongId = wanted.ID
        return wanted
    end

    -- Warn once per song, not once per match: the fallback is silent otherwise.
    if wanted and not S.songSkipWarned then
        S.songSkipWarned = true
        if S.notify then
            S.notify(("%s cannot play on this client (audio asset will not load) — using another song")
                :format(tostring(wanted.Name or "song")), "warning")
        end
    end

    local pool = {}
    for _, v in pairs(db) do
        if v.ID and v.ID ~= S.lastSongId and audioProbe[v.ID] ~= false then
            pool[#pool + 1] = v
        end
    end
    if #pool == 0 then
        for _, v in pairs(db) do pool[#pool + 1] = v end
    end
    if #pool == 0 then return nil end

    -- Walk the pool from a random start until one's audio loads. Probing is
    -- capped at 10 so a library of dead assets cannot stall the caller; the last
    -- one is returned regardless and its failure surfaces as a start timeout.
    local startAt = math.random(#pool)
    local fallback = pool[startAt]
    for i = 1, math.min(#pool, 10) do
        local cand = pool[((startAt + i - 2) % #pool) + 1]
        if S.songAudioOk(cand) then
            S.lastSongId = cand.ID
            return cand
        end
    end
    S.lastSongId = fallback.ID
    return fallback
end

-- Create a room and attach to it without starting a match, so the mode can be
-- chosen while sitting in the lobby.
function S.enterRoom()
    if RoomClient.InRoom() then return true end
    clearRoomWedge()
    -- RoomClient.Create is the supported entry point; the ad-hoc
    -- RoomAction:InvokeServer("Create", {...}) shape gets RATE_LIMITED and
    -- leaves the client's enter guards stuck.
    local created, err = false
    for _ = 1, 4 do
        local ok, a, b = pcall(function()
            return RoomClient.Create((LP.DisplayName or "nsmw") .. "'s Room", nil, "Single")
        end)
        if ok then created, err = a, b else err = a end
        if created then break end
        task.wait(2.5)
    end
    if not created then return false, "create refused (" .. tostring(err) .. ")" end

    task.wait(1.2)
    local rid = currentRoomId()
    if not rid then return false, "no room id" end
    if not RoomClient.InRoom() then attachRoom(rid) end
    for _ = 1, 25 do
        task.wait(0.3)
        if RoomClient.InRoom() then break end
    end
    if not RoomClient.InRoom() then
        pcall(attachRoom, rid)
        for _ = 1, 10 do
            task.wait(0.3)
            if RoomClient.InRoom() then break end
        end
    end
    if not RoomClient.InRoom() then return false, "room did not attach" end
    task.wait(1.5)
    return true
end

function S.startMatch()
    if Controller.State == "Playing" then return true end

    if not RoomClient.InRoom() then
        local ok, err = S.enterRoom()
        if not ok then return false, err end
    end

    if Controller.amIHost ~= true then return false, "not host" end

    local song = S.selectSong()
    if not song then return false, "no song" end

    pcall(function() EV.UpdateSelectedSong:FireServer(song) end)
    task.wait(1.2)
    pcall(function() EV.StartGame:FireServer(song) end)

    for _ = 1, 70 do
        task.wait(0.25)
        if Controller.State == "Playing" then
            task.wait(1.5)
            S.rehook(16)
            return true
        end
    end
    return false, "start timeout"
end

-- SetGameMode is only honoured in the lobby of a room. StopGame alone leaves
-- isGameEnding set (swallows the request) and LeaveMatch in the lobby drops the
-- room, so tear down only a live match and re-enter the room if it was dropped.
function S.setMode(modeId)
    if Controller.State == "Playing" then
        pcall(function() Controller.StopGame() end)
        pcall(function() RoomClient.LeaveMatch() end)
        task.wait(2.5)
    end
    if not RoomClient.InRoom() then
        local ok, err = S.enterRoom()
        if not ok then return false, err end
    end
    if Controller.currentMode == modeId then return true end
    pcall(function() EV.SetGameMode:FireServer(modeId) end)
    for _ = 1, 24 do
        task.wait(0.25)
        if Controller.currentMode == modeId then return true end
    end
    return false, "mode stayed " .. tostring(Controller.currentMode)
end

-- UI: ImGui (depthso / depso, MIT). Values keep living in S.
local ImGuiURL = "https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua"
local ImGuiURLFallback = "https://github.com/RiseBlox/Depthso-Roblox-ImGui/raw/main/ImGui.lua"

-- The library is fetched, so this is the one part that can fail for a reason
-- outside the script (the repo was deleted once; a raw URL can 404 with HTML).
local function fetchImGui()
    local lastErr = "no attempt"
    for _, url in ipairs({ ImGuiURL, ImGuiURLFallback }) do
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and type(body) == "string" and #body > 2000 then
            local chunk, err = loadstring(body)
            if chunk then
                local ok2, lib = pcall(chunk)
                if ok2 and type(lib) == "table" then return lib end
                lastErr = "chunk failed: " .. tostring(lib)
            else
                lastErr = "loadstring: " .. tostring(err) .. " (got " .. #body .. " bytes)"
            end
        else
            lastErr = "HttpGet failed: " .. tostring(body)
        end
    end
    return nil, lastErr
end

local ImGui, imguiErr = fetchImGui()
if not ImGui then
    warn("[nsmw] could not load the ImGui library — " .. tostring(imguiErr))
    warn("[nsmw] the hub logic is already installed; only the window is missing.")
    return "NSMW: ImGui unavailable (see console)"
end
G.ImGui = ImGui

-- The loader normally sets G.NSMW_UI before running a game file.
local UI = G.NSMW_UI
if type(UI) ~= "table" then
    local okBody, uiBody = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okBody and type(uiBody) == "string" then
        local uiChunk = loadstring(uiBody)
        if uiChunk then
            local okUI, ui = pcall(uiChunk)
            if okUI and type(ui) == "table" then UI = ui end
        end
    end
end
if type(UI) ~= "table" then
    return "NSMW: ui/init.luau unavailable (load through loader.luau)"
end
G.NSMW_UI = UI

-- One window per session: a reload would otherwise leave the previous window
-- floating on top of the new one. The PlayerGui sweep catches one whose state
-- was already wiped.
if S.mainWindow then pcall(function() S.mainWindow:Remove() end) end
if S.hudWindow then pcall(function() S.hudWindow:Remove() end) end
if G.Window and G.Window ~= S.mainWindow then pcall(function() G.Window:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end
pcall(function()
    local pg = LP:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
end)

-- Callbacks also fire while a widget is being CONSTRUCTED (checkbox SetTicked,
-- combo SetValue); BUILDING suppresses side effects until the window exists.
local BUILDING = true

-- Callbacks run as (widget, value): unwrap so fn gets the value.
local function on(fn)
    return function(_, v)
        if BUILDING then return end
        if v == nil then return end
        fn(v)
    end
end

S.notify = function(text, kind)
    print(string.format("[nsmw] %s", tostring(text)))
    -- No toast system in ImGui: the HUD header flashes instead of a second GUI.
    if S.flashHud then pcall(S.flashHud, kind) end
end

local Window, Layout = UI.window(ImGui, {
    game = "Dance Now!",
    width = 680,
    height = 560,
})
G.Window = Window
-- Mirrored onto S: getgenv() is not guaranteed to be the same table later, so
-- anything on a timer must not reach the window through G alone.
S.mainWindow = Window

local T = {
    Main  = Window:CreateTab({ Name = "Engine" }),
    Lock  = Window:CreateTab({ Name = "Grade" }),
    Map   = Window:CreateTab({ Name = "Ratings" }),
    Auto  = Window:CreateTab({ Name = "Input" }),
    Score = Window:CreateTab({ Name = "Score" }),
    Info  = Window:CreateTab({ Name = "Info" }),
    About = Window:CreateTab({ Name = "About" }),
}

UI.tabs(Window, {
    { name = "Engine",  tab = T.Main },
    { name = "Grade",   tab = T.Lock },
    { name = "Ratings", tab = T.Map },
    { name = "Input",   tab = T.Auto },
    { name = "Score",   tab = T.Score },
    { name = "Info",    tab = T.Info },
    { name = "About",   tab = T.About },
}, Layout)

-- `open` defaults to true: the primary group of each tab is visible on load and
-- secondary groups stay collapsed.
local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

-- ImGui applies Config.Label through a CHILD named "Label", which a plain Label
-- (itself the TextLabel) lacks, so its text is assigned through .Text.
local function textLabel(parent, initial)
    local lbl = parent:Label({})
    local set = function(text)
        local ok, err = pcall(function() lbl.Text = tostring(text) end)
        if not ok then print("[nsmw] label update failed: " .. tostring(err)) end
    end
    set(initial or "")
    return lbl, set
end

local function liveLabel(parent, initial)
    return textLabel(parent, initial)
end

-- Widget handles, so state can be driven from the console (S.ui.enabled:SetTicked(false)).
S.ui = S.ui or {}
local function chk(parent, key, cfg)
    -- The library fires the checkbox callback once during construction.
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
local function cmb(parent, key, cfg)
    local w = parent:Combo(cfg)
    S.ui[key] = w
    return w
end
-- Buttons cannot be re-triggered through the instance API (ImGui listens on
-- Activated, which only a real click fires), so the callback is kept here.
local function btn(parent, key, cfg)
    local cb = cfg.Callback
    cfg.Callback = function(...)
        if BUILDING then return end
        return cb(...)
    end
    local w = parent:Button(cfg)
    S.ui["btn_" .. key] = function() return cfg.Callback() end
    return w
end

-- TAB: ENGINE
T.Main:Separator({ Text = "NSMW  ·  natsyn" })
textLabel(T.Main, "Ctrl+H  HUD      Ctrl+U  window      Ctrl+J  reset layout")

local e1 = section(T.Main, "Master")

chk(e1, "enabled", {
    Label = "Enable NSMW",
    Value = S.enabled,
    Callback = on(function(v) S.enabled = v end),
})

chk(e1, "ratingMap", {
    Label = "Rating Map",
    Value = S.mapEnabled,
    Callback = on(function(v) S.mapEnabled = v end),
})

chk(e1, "selective", {
    Label = "Only Lift (never downgrade)",
    Value = S.selective,
    Callback = on(function(v) S.selective = v end),
})

local e2 = section(T.Main, "Match")

btn(e2, "startMatch", {
    Text = "Create Room + Start",
    Callback = function()
        local ok, err = S.startMatch()
        say(ok and "match running" or tostring(err), ok and "success" or "warning")
    end,
})

btn(e2, "rehook", {
    Text = "Re-hook Mode",
    Callback = function()
        local ok = S.rehook(6)
        say(ok and "mode re-hooked" or "adapter not live yet", ok and "success" or "warning")
    end,
})

local e3 = section(T.Main, "Live")
local _, setLive = liveLabel(e3, "state -")

task.spawn(function()
    while true do
        task.wait(0.5)
        pcall(function()
            setLive(string.format(
                "state %s   bar %s\nmode %s\nscore %s\nlast wire %s",
                tostring(Controller.State),
                tostring(Controller.liveBarIndex),
                tostring(Controller.currentMode),
                fmt(S.myScore),
                tostring(S.lastWire or "-")
            ))
        end)
    end
end)

T.Main:Separator({})
local e4 = section(T.Main, "Interface & Keys", false)

-- The HUD is safe to leave hidden across a reload: the main panel is forced
-- visible and still carries this checkbox.
S.hudVisible = S.hudVisible ~= false
-- Normalised before the widgets are built, so a stale value from an older build
-- cannot desync the checkbox from the key handler.
S.hudNeedsCtrl = S.hudNeedsCtrl ~= false

chk(e4, "hud", {
    Label = "Show HUD",
    Value = S.hudVisible,
    Callback = on(function(v)
        if S.setHudVisible then S.setHudVisible(v) end
    end),
})

chk(e4, "hudCtrl", {
    Label = "HUD key needs Ctrl",
    Value = S.hudNeedsCtrl,
    Callback = on(function(v) S.hudNeedsCtrl = v end),
})

local hudKeyText = select(2, textLabel(e4, ""))
do
    -- Defaults must exist before the widget is built: Keybind calls SetValue on
    -- Config.Value at once, and nil leaves the prefab's placeholder showing.
    S.hudKey = S.hudKey or Enum.KeyCode.H
    S.windowKey = S.windowKey or Enum.KeyCode.U

    local function refresh()
        hudKeyText(string.format(
            "Ctrl+%s hides the HUD   ·   Ctrl+%s hides this window",
            S.hudKey.Name, S.windowKey.Name))
    end

    -- The Keybind widget only records the key; the toggle itself lives in the
    -- global InputBegan handler so it works with the window closed.
    local kb = e4:Keybind({
        Label = "Toggle HUD key",
        Value = S.hudKey,
        NoAnimation = true,
        Callback = function(_, key)
            if BUILDING or typeof(key) ~= "EnumItem" then return end
            S.hudKey = key
            refresh()
        end,
    })
    S.ui.hudKey = kb
    refresh()
end

btn(e4, "hudToggle", {
    Text = "Toggle HUD",
    Callback = function()
        local on2 = S.toggleHud()
        say("HUD " .. (on2 and "shown" or "hidden"), "success")
    end,
})

btn(e4, "windowToggle", {
    Text = "Toggle Window",
    Callback = function()
        local on2 = S.toggleWindow()
        say("window " .. (on2 and "shown" or "hidden"), "success")
    end,
})

-- Last resort for a window that ended up the wrong size, off screen, collapsed
-- or hidden: puts it back without reloading the script.
btn(e4, "resetLayout", {
    Text = "Reset Layout",
    Callback = function()
        S.resetLayout()
        say("layout reset", "success")
    end,
})

-- TAB: GRADE LOCK
local g1 = section(T.Lock, "Locked Grade")

textLabel(g1, "The map rewrites the label at the scoring call.\nLock rewrites the verdict one step earlier, at\nmode.ApplyRating, so every grade becomes the one\npicked here.\n\nTouch has no ApplyRating: there the lock is applied\nas an aim offset instead, so the judge itself lands\nin the locked band (hold bodies follow too).")

chk(g1, "gradeLock", {
    Label = "Grade Lock",
    Value = S.gradeLock,
    Callback = function(_, v)
        if BUILDING then return end
        S.gradeLock = v
        if v then
            S.applyLock()
        else
            S.releaseLock()
        end
    end,
})

cmb(g1, "lockGrade", {
    Label = "Locked Grade",
    Placeholder = S.lockGrade,
    Items = LABELS,
    Selected = S.lockGrade,
    NoAnimation = true,
    Callback = function(_, v)
        if BUILDING or type(v) ~= "string" then return end
        S.lockGrade = v
        if S.gradeLock then S.applyLock() end
        say("every grade now " .. v, "success")
    end,
})

local g2 = section(T.Lock, "What the game judged")
local _, setLock = liveLabel(g2, "judged -")

task.spawn(function()
    while true do
        task.wait(0.4)
        pcall(function()
            setLock(string.format(
                "judged %s\nlock %s\nwire %s",
                tostring(S.lastJudged or "-"),
                tostring(S.gradeLock and S.lockGrade or "off"),
                tostring(S.lastWire or "-")
            ))
        end)
    end
end)

btn(g2, "judgeWindows", {
    Text = "Read Judge Windows",
    Callback = function()
        local CJ = require(Shared.ClassicJudge)
        local ok, win = pcall(CJ.Windows, 120, 0.016)
        if not ok or type(win) ~= "table" then say("Windows() failed", "error") return end
        local ks = {}
        for k, v in pairs(win) do ks[#ks + 1] = k .. " " .. string.format("%.3f", v) .. "s" end
        table.sort(ks)
        say(table.concat(ks, " | "), "success")
    end,
})

-- TAB: RATINGS
local r1 = section(T.Map, "Per-Grade Redirect", false)

textLabel(r1, "Left column: what the game judged.\nRight: what gets scored. Matching values keep real play.")

for _, lbl in ipairs(LABELS) do
    r1:Combo({
        Label = lbl .. " becomes",
        Placeholder = S.labels[lbl],
        Items = LABELS,
        Selected = S.labels[lbl],
        NoAnimation = true,
        Callback = function(_, v)
            if BUILDING or type(v) ~= "string" then return end
            S.labels[lbl] = v
        end,
    })
end

local r2 = section(T.Map, "Presets")

local function setAll(fn)
    for _, l in ipairs(LABELS) do S.labels[l] = fn(l) end
end

local function preset(fn, msg)
    if S.gradeLock then
        say("grade lock is on — turn it off to use presets", "warning")
        return
    end
    fn()
    say(msg, "success")
end

btn(r2, "allInsane", { Text = "All INSANE", Callback = function()
    setAll(function() return "INSANE" end)
    S.mapEnabled = true S.selective = false
    say("every grade now INSANE", "success")
end })

btn(r2, "realPlay", { Text = "Real Play", Callback = function() preset(function()
    setAll(function(l) return l end)
    S.mapEnabled = false
end, "grades untouched") end })

btn(r2, "looksSkilled", { Text = "Looks Skilled", Callback = function() preset(function()
    S.mapEnabled = true S.selective = false
    S.labels["MISS"] = "PERFECT"
    S.labels["BAD"] = "PERFECT"
    S.labels["COOL"] = "GREAT"
end, "misses lifted, naturals kept") end })

btn(r2, "noInsane", { Text = "No Insane", Callback = function() preset(function()
    S.mapEnabled = true S.selective = false
    S.labels["INSANE"] = "PERFECT"
end, "INSANE capped to PERFECT") end })

btn(r2, "capGreat", { Text = "Cap at GREAT", Callback = function() preset(function()
    setAll(function(l)
        if l == "MISS" then return "MISS" end
        return "GREAT"
    end)
    S.mapEnabled = true S.selective = false
end, "nothing above GREAT") end })

-- TAB: INPUT
local a1 = section(T.Auto, "Arrows")

chk(a1, "autoKeys", {
    Label = "Auto Key",
    Value = S.autoKeys,
    Callback = function(_, v)
        if BUILDING then return end
        S.autoKeys = v
        if v then S.installRenderHook() end
    end,
})

chk(a1, "autoSpace", {
    Label = "Auto Space",
    Value = S.autoSpace,
    Callback = on(function(v) S.autoSpace = v end),
})

-- Beat Rush's finish rush is a key-mash, not a note row: input automation, not
-- verdict manipulation, so it sits under Arrows.
chk(a1, "autoMash", {
    Label = "Auto Rush Mash",
    Value = S.autoMash,
    Callback = on(function(v)
        S.autoMash = v
        S.mashBeat = nil
        say(v and "Beat Rush finish rush played for you"
            or "Beat Rush finish rush left to you", v and "success" or "info")
    end),
})

chk(a1, "mashOneKey", {
    Label = "One-Ctrl Mash",
    Value = S.mashOneKey,
    Callback = on(function(v)
        S.mashOneKey = v
        pcall(S.installMashRelay)
        say(v and "one Ctrl counts as both sides" or "mash sides kept separate",
            v and "success" or "info")
    end),
})

cmb(a1, "aimFor", {
    Label = "Aim For",
    Placeholder = S.targetGrade,
    Items = LABELS,
    Selected = S.targetGrade,
    NoAnimation = true,
    Callback = function(_, v)
        if BUILDING or type(v) ~= "string" then return end
        S.targetGrade = v
        say("Space now aims for " .. v, "success")
    end,
})

chk(a1, "humanize", {
    Label = "Humanize",
    Value = S.humanize,
    Callback = on(function(v) S.humanize = v end),
})

-- Random Grades: Humanize jitters the press by ~1 ms, which never crosses a
-- window and so cannot change a verdict; this draws the target grade from a
-- weighted pool and aims inside that grade's window instead.
a1:Separator({ Text = "Verdicts" })
chk(a1, "randomGrades", {
    Label = "Random Grades",
    Value = S.randomGrades,
    Callback = on(function(v)
        S.randomGrades = v
        S.rollCount = {}
        if v and not S.warnIfMapRewrites() then return end
        say(v and ("grades now random (" .. tostring(S.humanLook) .. ")")
            or "grades fixed again",
            v and "success" or "info")
    end),
})

cmb(a1, "humanLook", {
    Label = "Human Look",
    Placeholder = S.humanLook,
    Items = S.PRESET_NAMES,
    Selected = S.humanLook,
    NoAnimation = true,
    Callback = function(_, v)
        if BUILDING or type(v) ~= "string" then return end
        S.humanLook = v
        S.gradeWeights = S.GRADE_PRESETS[v] or S.GRADE_PRESETS["Mostly Perfect"]
        S.rollCount = {}
        if S.randomGrades then say("distribution: " .. v, "success") end
    end,
})

-- Live distribution: the counts are what S.aimGrade ASKED for; the game may
-- still grade one tier either way at the window edges.
local _, setRolls = liveLabel(a1, "rolls  -")
task.spawn(function()
    while true do
        task.wait(0.7)
        if S.randomGrades then
            local parts, total = {}, 0
            for _, g in ipairs(LABELS) do
                local n = S.rollCount[g] or 0
                total = total + n
                if n > 0 then parts[#parts + 1] = string.format("%s %d", g:sub(1, 4), n) end
            end
            pcall(setRolls, string.format("rolls  %d   %s",
                total, #parts > 0 and table.concat(parts, " · ") or "waiting"))
        else
            pcall(setRolls, "rolls  -   random grades off")
        end
    end
end)

a1:InputText({
    Label = "Arrow Gap (ms)",
    Value = tostring(S.gapMs),
    PlaceHolder = "30 - 300",
    Callback = function(_, v)
        local n = tonumber(v)
        if n then S.gapMs = math.clamp(n, 30, 300) end
    end,
})

-- Freestyle: default Shortest, since fewer keys to type means fewer chances for
-- the game's frame gate to swallow one mid-sequence.
local fsSec = section(T.Auto, "Freestyle")

cmb(fsSec, "freestylePick", {
    Label = "Candidate Row",
    Placeholder = S.freestylePick,
    Items = S.FREESTYLE_PICKS,
    Selected = S.freestylePick,
    NoAnimation = true,
    Callback = function(_, v)
        if BUILDING or type(v) ~= "string" then return end
        S.freestylePick = v
        say("freestyle takes the " .. v:lower() .. " row", "success")
    end,
})

textLabel(fsSec, "Freestyle draws three moves per bar and any one of\nthem completes it. The hub types one row, then\npresses Space on the beat — the grade is the real\njudge result, so Random Grades and Grade Lock\nboth apply here too.")

local _, setFs = liveLabel(fsSec, "chosen  -")
task.spawn(function()
    while true do
        task.wait(0.7)
        pcall(setFs, "chosen  " .. tostring(S.fsChosen or "-")
            .. (S.freestyleActive and "   (live)" or ""))
    end
end)

local songSec = section(T.Auto, "Song", false)

songSec:InputText({
    Label = "Song Name",
    Value = tostring(S.songQuery or ""),
    PlaceHolder = "empty = random each match",
    Callback = function(_, v)
        S.songQuery = tostring(v)
        S.songSkipWarned = nil
    end,
})

btn(songSec, "rollingStar", {
    Text = "Rolling Star (YUI)",
    Callback = function()
        S.songQuery = "Rolling star"
        S.lastSongId = nil
        S.songSkipWarned = nil
        say("next song: Rolling star", "success")
    end,
})

textLabel(songSec, "A song whose audio will not load makes the match\nstall in the lobby with no error - StartGame just\nwaits for the track forever. Every candidate is\nprobed before it is chosen, so a dead asset is\nskipped and the next playable song is used.")

btn(songSec, "randomSong", {
    Text = "Random Song",
    Callback = function()
        S.songQuery = ""
        S.lastSongId = nil
        say("next song: random", "success")
    end,
})

local _, setSong = liveLabel(songSec, "now playing: -")

task.spawn(function()
    while true do
        task.wait(1)
        pcall(function()
            local d = Controller.CurrentSongData
            setSong("now playing: " .. (d and tostring(d.Name or d.ID) or "-"))
        end)
    end
end)

local a2 = section(T.Auto, "Timing", false)

local _, setBias = liveLabel(a2, "calibrating")

task.spawn(function()
    while true do
        task.wait(0.6)
        pcall(function()
            local aud = Controller and Controller.audibleServerTime
            local lag = (type(aud) == "number" and aud > 0)
                and (workspace:GetServerTimeNow() - aud) or nil
            setBias(string.format(
                "audio lag %s\nlast judge err %s\nlast judged %s",
                lag and string.format("%+.1f ms", lag * 1000) or "-",
                S.lastJudgeErr and string.format("%+.1f ms", S.lastJudgeErr * 1000) or "-",
                tostring(S.lastJudged or "-")
            ))
        end)
    end
end)

btn(a2, "resetCal", {
    Text = "Reset Calibration",
    Callback = function()
        S.resetCalibration()
        say("calibration reset — presses follow the audio playhead", "info")
    end,
})

btn(a2, "testSpace", {
    Text = "Test Space",
    Callback = function()
        local ok = S.pressKey(Enum.KeyCode.Space)
        say(ok and "Space accepted" or "dispatcher refused", ok and "success" or "error")
    end,
})

btn(a2, "resolveMode", {
    Text = "Resolve Mode",
    Callback = function()
        S.rehook(4)
        local n = 0
        if type(S.idmap) == "table" then for _ in pairs(S.idmap) do n = n + 1 end end
        say(string.format("adapter=%s idmap=%d ratingHook=%s",
            tostring(S.adapter ~= nil), n, tostring(S.ratingFn ~= nil)))
    end,
})

btn(a2, "purgeHooks", {
    Text = "Purge Stale Hooks",
    Callback = function()
        local mode = S.getMode()
        if not mode then say("no mode", "error") return end
        local n = S.unwrapRating(mode)
        S.ratingFn = nil
        S.installRatingHook()
        say("stripped " .. tostring(n) .. " layer(s), now " .. tostring(S.hookDepth()) .. " deep", "success")
    end,
})

btn(a2, "hookDepth", {
    Text = "Report Hook Depth",
    Callback = function()
        say("ApplyRating chain: " .. tostring(S.hookDepth()) .. " wrapper(s)", "info")
    end,
})

-- TAB: SCORE
local s1 = section(T.Score, "Session")
local _, setSession = liveLabel(s1, "score -")

task.spawn(function()
    while true do
        task.wait(0.6)
        pcall(function()
            setSession(string.format(
                "score %s   peak %s\nforced %d   locked %d\nbars %d   keys %d\nlast remap %s",
                fmt(S.myScore), fmt(S.stats.peak),
                S.stats.forced, S.stats.locked,
                S.stats.bars, S.stats.keys,
                #S.history > 0 and (S.lastIn .. " -> " .. S.lastOut) or "-"
            ))
        end)
    end
end)

local s2 = section(T.Score, "Profile")
local _, setProfile = liveLabel(s2, "loading player data")

task.spawn(function()
    while true do
        task.wait(1)
        local pd = Controller.PlayerData
        if pd then
            pcall(function()
                setProfile(string.format(
                    "LV %s   XP %s\nCOINS %s\nTOTAL SCORE %s",
                    tostring(pd.Level), fmt(pd.TotalXP or 0),
                    fmt(pd.Coins or 0), fmt(pd.TotalScore or 0)
                ))
            end)
        end
    end
end)

local s3 = section(T.Score, "Bonus (game-side)")

-- The EXP/COIN bonus is the game's own MultiplierGui (party, club tier, VIP,
-- event): LevelUtils.GetMultipliers is the call that GUI makes. A button, not a
-- live label: the same call from a background task.spawn fails in this executor.
textLabel(s3, "EXP / COIN bonus comes from the game (parties, club\ntier, VIP, events), not from NSMW.")

btn(s3, "readBonuses", {
    Text = "Read Bonuses",
    Callback = function()
        local okmod, LevelUtils = pcall(require, Shared.LevelUtils)
        if not okmod or type(LevelUtils) ~= "table" then
            say("LevelUtils unavailable", "error")
            return
        end
        local ok, xp, coin, detail = pcall(LevelUtils.GetMultipliers, LP)
        if not ok then say("GetMultipliers failed: " .. tostring(xp), "error") return end
        detail = type(detail) == "table" and detail or {}

        local function pct(v)
            if type(v) ~= "number" or v <= 1 then return "none" end
            return string.format("+%d%%", math.floor(v * 100 + 0.5))
        end

        say(string.format("EXP %s | COIN %s | club %s | VIP %s | party %s",
            pct(xp), pct(coin),
            tostring(detail.ClubTier or 0),
            detail.IsVIP and "yes" or "no",
            detail.PartyActive and "active" or "off"), "success")

        for _, boost in ipairs(detail.XpBoosts or {}) do
            print(string.format("[nsmw] XP  %s +%d%%", tostring(boost.Name),
                math.floor((boost.Value or 0) * 100 + 0.5)))
        end
        for _, boost in ipairs(detail.CoinBoosts or {}) do
            print(string.format("[nsmw] COIN %s +%d%%", tostring(boost.Name),
                math.floor((boost.Value or 0) * 100 + 0.5)))
        end
    end,
})

-- TAB: INFO
T.Info:Separator({ Text = "HOW IT WORKS" })
textLabel(T.Info, "Tap a topic to expand.")

-- Each paragraph is its own collapsed section, so the guide fits on one screen.
local function topic(title, text)
    textLabel(section(T.Info, title, false), text)
end

topic("Rating Map — all modes", "Every mode client calls DanceUtils.ApplyCoordinationWeight\nbefore it sends a score. Overriding that function rewrites\nthe label on the way out. Covers all 42 mode variants,\nincluding ones with no arrow list.")

topic("Grade Lock — classic family", "ApplyRating resolves its outgoing label as v1 = a9 or a2,\nand a9 is often non-nil, so replacing the verdict alone\ndoes not control it. Lock replaces both. Measured exact for\nBAD, COOL, GREAT, PERFECT and MISS, one call per bar.")

topic("INSANE ceiling", "INSANE is a real code (6) but the public broadcast only\nemits 1-5, so locking INSANE shows PERFECT to everyone else\nwhile the score still pays INSANE. Treat it as a score tier,\nnot a visible label.")

topic("Auto Key", "Each bar renders its expected arrows through UI.RenderArrows.\nArrow ids resolve through the mode's own id table (not\nentry.dir, which is the animation direction) and a real key\nevent goes through the game's input dispatcher.")

topic("One Two", "No spawn hook and no arrow row: each mode keeps its player\nturn list inside the input handler. The head note is pressed\non Z/X (party) or the numpad (arrow variants); a wrong-\ndirection press is scored MISS. Timed against\nController.audibleServerTime, which lags the server clock by\nabout 50 ms and is measured live. Measured: 42 notes, all PERFECT.")

topic("Beat Rush", "Each bar is four pods, each pod a run of 1-3 notes. A pod's\ngrade comes from its FIRST press and drops two tiers per\nwrong-direction press, so every note is pressed with its own\ndirection. First press aimed at the pod's due time, rest one\nframe apart. Scored against GetServerTimeNow() plus\naudioSyncOffset. Measured: 62 hits, all PERFECT, zero MISS.\nGREAT does not exist here.\n\nFinish rush: 11 beats of raw mashing, graded by hit count\n(61+ = Perfect), not by timing. It wants LeftControl and\nRightControl. Auto Rush Mash plays it for you; One-Ctrl Mash\nmakes a single Ctrl count as both sides so one-key keyboards\ntop out at Perfect rush too.")

topic("Beat Up", "Notes spawn through BeatUpUI.SpawnNote(laneId, targetTime),\nso the lane key is pressed at that timestamp. No ApplyRating\nexists, so the grade is chosen by press offset and is\napproximate.")

topic("Groove", "The mode judges presses itself, in its own clock\n(_now = GameStartTime + os.clock offset + audioSyncOffset).\nPressing on the server clock reads one grade low, so every\npress is timed on the mode's clock. The chart sits in an\nupvalue of BuildChart and the press call is the registry\nadapter's OnLanePressed(mode, lane). Windows scale with\ntempo and are read from the live mode. Aimed early for\nPERFECT/GREAT/COOL, late for BAD; a late press is judged\nagainst the nearest note, so BAD falls back to COOL when\nthe lane is packed. Holds are graded at the tail.\nMeasured: 24 notes, all PERFECT; lock GREAT 18/19.")

topic("Random Grades", "Unlike Humanize (a sub-millisecond jitter that never crosses\na window), this draws a target grade from a weighted pool and\naims inside that grade's own window. The scorer is untouched:\nthe label that arrives there is what the timing genuinely\nproduced. Bubble has such wide windows that it uses its own\ntables, and slider heads stay pinned to PERFECT because the\nbody is tracked from the head's timing.")

topic("Timing", "ClassicJudge.Rate grades on distance from the hit time:\n7 ms INSANE, 20 ms PERFECT, 60 ms GREAT, 160 ms COOL,\n250 ms BAD. Client jitter is wider than the top band, so\nlandings are fed back and corrected once, then frozen.")

topic("Rating codes", "PERFECT 1, COOL 2, BAD 3, MISS 4, GREAT 5, INSANE 6.\nThe numeric order is not a ranking. LiveRating packs 11 bytes\nper player; bit 6 of the code marks a hidden rating.")

local diag = section(T.Info, "Diagnostics", true)
btn(diag, "snapshot", { Text = "Match Snapshot", Callback = function()
    local lines = {
        "state=" .. tostring(Controller.State),
        "mode=" .. tostring(Controller.currentMode),
        "bar=" .. tostring(Controller.liveBarIndex),
        "score=" .. tostring(S.myScore),
        "coins=" .. tostring(Controller.PlayerData and Controller.PlayerData.Coins),
        "forced=" .. tostring(S.stats.forced),
        "locked=" .. tostring(S.stats.locked),
        "keys=" .. tostring(S.stats.keys),
        "judgeErr=" .. string.format("%+.1fms", (S.lastJudgeErr or 0) * 1000),
    }
    for _, l in ipairs(lines) do print("[nsmw] " .. l) end
    say("snapshot printed to console", "success")
end })

-- TAB: ABOUT
UI.about(T.About, {
    game = "Dance Now!",
    tagline = "Auto play, grade control and timing for the mode families reversed on the live client.",
    build = "NSMW v5  |  loader build",
    what = {
        "Auto play for Classic (4D/8D), One Two Party, Beat Up, Beat Rush, Bubble, Freestyle, Touch and Groove.",
        "Grade lock, random grades and hold bodies are handled per mode.",
        "Timing is checked against the game's own judge result, not a local guess.",
        "HUD badge can be hidden without hiding the main window.",
    },
    notes = {
        "Verified: Classic, One Two Party, Beat Up, Beat Rush, Bubble (incl. Medium/Hard sliders), Freestyle, Touch and Groove.",
        "Not reversed yet: Piano, Karaoke.",
        "No trade, gifting or other account-state changes.",
        "Auto play still runs on server timing; a lag spike can cost a grade.",
    },
    controls = "Ctrl+U  window    Ctrl+H  HUD    Ctrl+J  reset layout",
})

-- HUD
-- A real ImGui window without title bar, tab bar or resize grip: the library
-- handles dragging and theming. It must stay in ImGui.Windows: ContainerClass
-- indexes that registry by frame with no nil check; unregistering breaks widgets.
if S.hudGui then pcall(function() S.hudGui:Destroy() end) end

-- CreateWindow ignores Size/Position in its config (it clones the prefab), so
-- both are applied explicitly below. AutoSize keeps the badge as tall as its text.
S.hudWindow = ImGui:CreateWindow({
    Title = "NSMW HUD",
    AutoSize = "Y",
    NoTitleBar = true,
    NoClose = true,
    NoCollapse = true,
    NoResize = true,
    TabsBar = false,
})
S.hudWindow.Window.Name = "NsmmHudWindow"

local hudTab = S.hudWindow:CreateTab({ Name = "hud", Visible = true })

local hudTitle = hudTab:Label({})
local hudBody = hudTab:Label({})

S.hudWindow:SetSize(UDim2.fromOffset(340, 118))
S.hudWindow:SetPosition(UDim2.fromOffset(16, 96))

-- The HUD has NoCollapse, so SetOpen is never reachable from the UI, but the
-- library's Toggle button still exists: keeping the size pinned means a
-- collapse can never leave the badge as 21 px of hidden window.
S.hudWindow.SetOpen = function(self, open, noAnimation)
    if open then
        S.hudWindow:SetSize(UDim2.fromOffset(340, 118))
        pcall(function() S.hudWindow.Window.Content.Body.Visible = true end)
    end
    self.Open = true
    return self
end

local function setHudTitle(text) pcall(function() hudTitle.Text = tostring(text) end) end
local function setHudBody(text) pcall(function() hudBody.Text = tostring(text) end) end

local HUD_COLORS = {
    Idle    = Color3.fromRGB(120, 220, 255),
    success = Color3.fromRGB(120, 240, 170),
    warning = Color3.fromRGB(255, 200, 110),
    error   = Color3.fromRGB(255, 120, 120),
}

-- The panel is always forced visible: it is the recovery anchor, and a persisted
-- false would make a healthy reload look like a dead script. The HUD keeps its
-- own state, so leaving it hidden with Ctrl+H survives a reload.
S.hudVisible = S.hudVisible ~= false
S.windowVisible = true

function S.setHudVisible(v)
    -- SetTicked always replays the widget callback, and that callback calls
    -- back into here: without the guard the keybind sync would recurse.
    if S.syncingHud then return S.hudVisible end
    S.hudVisible = v and true or false
    if S.hudWindow then
        pcall(function() S.hudWindow:SetVisible(S.hudVisible) end)
    end
    if S.ui and S.ui.hud then
        S.syncingHud = true
        pcall(function() S.ui.hud:SetTicked(S.hudVisible) end)
        S.syncingHud = false
    end
    return S.hudVisible
end
function S.toggleHud()
    return S.setHudVisible(not S.hudVisible)
end

-- The main window is an ImGui window too. Ctrl+H toggles the HUD only; Ctrl+U
-- the panel, so a hidden panel can always be brought back without a reload.
function S.setWindowVisible(v)
    S.windowVisible = v and true or false
    local win = S.mainWindow or G.Window
    if win then
        pcall(function()
            -- A window left collapsed by an older build is "visible" but only
            -- 21 px tall; re-opening restores the body.
            if S.windowVisible and not win.Open then
                win:SetOpen(true)
            end
            win:SetVisible(S.windowVisible)
        end)
    end
    return S.windowVisible
end
function S.toggleWindow()
    return S.setWindowVisible(not S.windowVisible)
end

-- Both windows back to a known-good state. Clamps into the viewport instead of
-- a fixed position, so it still works after the game window is resized.
function S.resetLayout()
    local win = S.mainWindow or G.Window
    if win then
        pcall(function()
            win:SetSize(UDim2.fromOffset(680, 560))
            local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
            local w = math.min(680, vp.X - 40)
            local h = math.min(585, vp.Y - 40)
            local x = math.max(20, math.floor((vp.X - w) / 2))
            local y = math.max(20, math.floor((vp.Y - h) / 2))
            win:SetPosition(UDim2.fromOffset(x, y))
            win:SetOpen(true)
            win:SetVisible(true)
        end)
    end
    S.windowVisible = true

    if S.hudWindow then
        pcall(function()
            S.hudWindow:SetSize(UDim2.fromOffset(340, 118))
            S.hudWindow:SetPosition(UDim2.fromOffset(16, 96))
            S.hudWindow:SetVisible(true)
        end)
    end
    S.hudVisible = true

    if S.ui and S.ui.hud then pcall(function() S.ui.hud:SetTicked(true) end) end
    return true
end

-- Confirmation feedback is a short colour pulse on the HUD title; the token
-- keeps overlapping calls from leaving the title stuck on an old colour.
S.flashToken = 0
S.flashHud = function(kind)
    local color = HUD_COLORS[kind] or HUD_COLORS.Idle
    S.flashToken = (S.flashToken or 0) + 1
    local token = S.flashToken
    setHudTitle(("NSMW  ·  %s"):format(tostring(kind or "info")))
    pcall(function() hudTitle.TextColor3 = color end)
    task.delay(1.1, function()
        if S.flashToken ~= token then return end
        setHudTitle("NSMW")
        pcall(function() hudTitle.TextColor3 = HUD_COLORS.Idle end)
    end)
end

-- One updater for the badge body, on Heartbeat so the bar counter never visibly
-- lags the music. .Text is only written when it changes: every assignment
-- re-runs AutomaticSize, pure waste at 60 Hz on a 5-line panel.
if S.hudConn then pcall(function() S.hudConn:Disconnect() end) end
S.hudLastBody = nil
S.hudConn = RunService.Heartbeat:Connect(function()
    if not S.hudVisible then return end
    local lines = {
        tostring(Controller.State) .. "  bar " .. tostring(Controller.liveBarIndex),
        "score " .. fmt(S.myScore),
        "map " .. (S.mapEnabled and (S.randomGrades and not S.gradeLock and "pass"
            or (S.selective and "lift" or "on")) or "off") ..
            "   lock " .. (S.gradeLock and tostring(S.lockGrade) or "off"),
        "arrows " .. (S.autoKeys and "on" or "off") ..
            "   space " .. (S.autoSpace
                and (S.randomGrades and ("rand:" .. tostring(S.lastRoll or "-")) or tostring(S.targetGrade))
                or "off") ..
            (S.mashOn and "   RUSH" or ""),
    }
    -- The Freestyle row only while it is live, so the badge is not one row
    -- taller than its content for the whole session.
    if S.freestyleActive then
        lines[#lines + 1] = "fs " .. tostring(S.fsChosen or "-")
    end
    lines[#lines + 1] = tostring(S.lastWire or "-") .. "   err "
        .. string.format("%+.0fms", (S.lastJudgeErr or 0) * 1000)
    local text = table.concat(lines, "\n")
    if text ~= S.hudLastBody then
        S.hudLastBody = text
        setHudBody(text)
    end
end)

S.setHudVisible(S.hudVisible)

-- GLOBAL KEYS
-- Ctrl+H hides the HUD from anywhere, without the main window. The key is also
-- exposed as the Keybind widget on the Engine tab, which rebinds this same value.
S.layoutKey = S.layoutKey or Enum.KeyCode.J
if S.hudKeyConn then pcall(function() S.hudKeyConn:Disconnect() end) end
S.hudKeyConn = UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    local ctrl = S.hudNeedsCtrl ~= false
    local held = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)

    if ctrl and not held then return end

    if input.KeyCode == S.hudKey then
        S.toggleHud()
    elseif input.KeyCode == S.windowKey then
        S.toggleWindow()
    elseif input.KeyCode == S.layoutKey then
        S.resetLayout()
    end
end)

BUILDING = false

-- WATCHDOG
if S.watchdog then pcall(task.cancel, S.watchdog) end
S.watchdog = task.spawn(function()
    local lastState
    while true do
        task.wait(0.6)
        if not S.isOwner() then return end

        S.ensurePump()
        S.ensureMashPump()

        -- Hooks can be lost without a state change (a getgenv() wipe drops the
        -- registry, an outside script re-requires the UI table), so they are
        -- re-asserted every tick; both install functions are idempotent.
        local bu
        do
            local ok, mod = pcall(function()
                return require(ReplicatedStorage.DanceGameSystem.UI.BeatUpUI)
            end)
            if ok then bu = mod end
        end
        local notesLost = bu and type(bu.SpawnNote) == "function" and bu.SpawnNote ~= S.beatUpFn
        local mode = S.getMode()
        local ratingLost = mode and mode.ApplyRating ~= S.ratingFn
        local stateChanged = Controller.State ~= lastState

        if stateChanged then
            lastState = Controller.State
            if lastState == "Playing" then
                S.barsSeen = {}
                S.noteSeen = {}
                S.oneTwoSeen = {}
                S.beatRushSeen = {}
                S.bubbleSeen = {}
                S.noteQueue = {}
                S.resetCalibration()
            else
                -- Any state that is not Playing ends the match: the mode's
                -- closures are about to be torn down, so the synthetic slider
                -- cursor must not outlive them.
                pcall(S.releaseBubbleSliders)
            end
        end

        if Controller.State == "Playing" and (stateChanged or notesLost or ratingLost) then
            if stateChanged then task.wait(0.5) end
            S.rehook(6)
        end

        -- Bubble has no hook to lose, but a new match builds a new mode object
        -- and judge map. The name check matters: see rehook.
        if Controller.State == "Playing" and not S.bubbleActive then
            local modeName = tostring(Controller.currentMode or "")
            local m = S.getMode()
            local BUI = m and m.UI and m.UI.Modules and m.UI.Modules.General
                and m.UI.Modules.General.BubbleUI
            if modeName:find("Bubble") ~= nil
                and type(BUI) == "table" and type(BUI.TryKeyboardHit) == "function"
            then
                S.bubbleActive = true
                S.bubbleModeObj = m
                S.bubbleSeen = {}
                S.rehook(1)
            end
        end
    end
end)

-- BOOT
getAdapter()
S.installRenderHook()
S.installBeatUpHook()
S.installRatingHook()
S.startNotePump()
S.startMashPump()
S.installMashRelay()
S.applyLock()

say(string.format("online — map %s | lock %s | arrows %s | notes %s",
    S.mapEnabled and "on" or "off",
    S.gradeLock and S.lockGrade or "off",
    S.autoKeys and "on" or "off",
    S.beatUpFn and "on" or "off"))

-- A pinned label set left behind by an earlier session looks like "the bot
-- ignores every setting"; it was cleared above, so say so rather than silently
-- changing the config.
if S.labelsStale then
    say("stale grade lock cleared (was " .. S.labelsStale .. ")", "warning")
    S.labelsStale = nil
end

return "NSMW v5 READY"
