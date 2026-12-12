--[[
    DANCE NOW! — NSMW HUB v5
    placeId 101348054552567
    owner: natsyn

    Everything here was proven against the live client, not modelled.

    LAYER 1  RATING MAP    DanceUtils.ApplyCoordinationWeight  (all modes)
    LAYER 2  GRADE LOCK    mode.ApplyRating                    (deterministic)
    LAYER 3  AUTO KEY      UI.RenderArrows + adapter id map
    LAYER 4  AUTO SPACE    ClassicJudge window table, adaptive on measured bias
    LAYER 5  AUTO TAP      BubbleUI per-bubble judge closure     (Bubble family)

    BUBBLE
      Bubbles are not keyboard notes. The mode polls the mouse and calls a
      per-bubble closure that the mode itself stores in a table keyed by the
      bubble instance, so the clean way in is to call that same closure at the
      bubble's deadline instead of synthesising a click. Its signature is
      judge(noteId, instance, screenPosition) and it applies the same windows
      the real tap would (0.05/0.10/0.15 s on Normal, OD-derived on Hard).
      Keys map to the unique note id, because the bubbles are pooled and reused
      - keying on the instance skips every note after the first few.

    WHY GRADE LOCK EXISTS
      The grade a player receives is decided by how far the Space press sits
      from the bar's hit time (ClassicJudge.Rate). Measured landings wander by
      15 ms with the client frame rate, which is wider than the 7 ms INSANE
      band. Grade Lock bypasses that entirely: the mode hands its verdict to
      ApplyRating, and that verdict is replaced before it is scored or sent.

    WHY BOTH LAYERS
      Rating Map rewrites the label at the scoring call — it covers every mode
      client, including ones with no arrow list. Grade Lock rewrites the
      verdict one step earlier in the classic family. Either alone works; both
      together means a miss in one path is still caught by the other.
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

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
local G = getgenv()
-- The state key stays `COLD` on purpose. A previous build may still be running
-- its own watchdog, and that watchdog decides ownership by reading G.COLD and
-- comparing session generations. Reusing the key means the new session claims
-- it, the old watchdog sees a newer generation and retires. Renaming it would
-- leave the old one believing it still owns the hooks, and the two would
-- reinstall over each other forever. `NSMW` is the public alias.
G.COLD = G.COLD or {}
local S = G.COLD
G.NSMW = S

-- Every reload creates a new instance over the same live mode table. Without
-- a guard, each stale instance keeps re-installing its own wrapper from its
-- watchdog and the stack multiplies. The newest session owns the hooks.
--
-- getgenv() gets wiped mid-session in this game, which used to be fatal: the
-- ownership test read G.COLD, saw nil, decided it was no longer the owner and
-- killed its own watchdog - after which nothing ever reinstalled a hook again.
-- Ownership is therefore re-claimable. os.clock() is monotonic for the life of
-- the client, so it doubles as a load generation: a session may reclaim the
-- registry unless a strictly newer session has already claimed it.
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
-- Beat Rush's finish rush counts raw presses of two keys (LeftControl and
-- RightControl). autoMash spams them for you while autoplay is on; mashOneKey
-- mirrors a single real Ctrl press to the other side for manual play.
S.autoMash    = S.autoMash ~= false
S.mashOneKey  = S.mashOneKey ~= false
S.humanize    = S.humanize ~= false
S.gapMs       = S.gapMs or 55
S.labels      = S.labels or {}
S.targetGrade = S.targetGrade or "INSANE"
S.spaceJitter = S.spaceJitter or 0.0015
S.bias        = S.bias or 0
-- Rolling star (YUI) is still the intended default, but its audio asset no
-- longer loads, and a song whose track cannot load silently blocks StartGame.
-- selectSong probes every candidate and skips dead ones, so this name simply
-- falls through to a playable song when the asset is unavailable.
S.songQuery   = S.songQuery or "Rolling star"
S.biasSamples = S.biasSamples or {}
S.calibrated  = S.calibrated == true
S.stats       = S.stats or { forced = 0, bars = 0, keys = 0, locked = 0, peak = 0, notes = 0 }
S.history     = S.history or {}

local LABELS = { "INSANE", "PERFECT", "GREAT", "COOL", "BAD", "MISS" }
local RANK   = { MISS = 0, BAD = 1, COOL = 2, GREAT = 3, PERFECT = 4, INSANE = 5 }

-- A Grade Lock writes one grade into every label and leaves the map enabled.
-- If the flag is later cleared without going through releaseLock (a reload
-- after a crash, a manual toggle, or state carried over in getgenv), the labels
-- stay pinned and every future verdict is silently rewritten. That is
-- indistinguishable from "the bot is broken": random grades still roll, the aim
-- still lands in COOL/GREAT windows, and the game reports PERFECT every time.
-- Detect that exact signature - map on, lock off, every label the same - and
-- unpin it instead of leaving the user with a flat run.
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

------------------------------------------------------------------------
-- RANDOM GRADES
--
-- Humanize only shifts the press by ~1 ms, far too little to cross a window,
-- so every note still lands on the same verdict and a full song reads as an
-- obvious perfect run. Random Grades changes the AIM instead, drawn from a
-- weighted pool, so it is the game's own judge that produces the mixture.
-- Nothing is rewritten at the scorer - the label that arrives there is
-- genuinely what the timing produced.
--
-- The pool deliberately has no MISS and, by default, no BAD: a run that is
-- meant to look human should look like a good player, not a bad one, and a
-- stray MISS also breaks the combo and drags the accuracy down far more than
-- it helps the disguise.
------------------------------------------------------------------------
S.randomGrades = S.randomGrades == true
S.humanLook    = S.humanLook or "Mostly Perfect"
S.rollCount    = S.rollCount or {}

S.GRADE_PRESETS = {
    ["Mostly Perfect"]  = { INSANE = 4,  PERFECT = 84, GREAT = 10, COOL = 2 },
    ["Perfect + Great"] = { INSANE = 2,  PERFECT = 65, GREAT = 28, COOL = 5 },
    ["Casual"]          = { PERFECT = 55, GREAT = 30, COOL = 15 },
    ["Clumsy"]          = { PERFECT = 35, GREAT = 40, COOL = 25 },
}
-- Declared on S rather than as a top-level local: the main chunk of this file
-- already carries a lot of locals and Luau caps a scope at 200.
S.PRESET_NAMES = { "Mostly Perfect", "Perfect + Great", "Casual", "Clumsy" }
-- Derived from humanLook on every load. A persisted gradeWeights table would
-- otherwise win over the saved distribution name and the two would disagree:
-- the combo would read "Casual" while the pool still held "Mostly Perfect".
S.gradeWeights = S.GRADE_PRESETS[S.humanLook] or S.GRADE_PRESETS["Mostly Perfect"]

-- The window each grade is spread across when Random Grades is on. Every band
-- stays well clear of its boundary, because the client adds a few ms of
-- scheduling noise on top (measured +3 to +17 ms, mean ~+8). A band that ran to
-- the edge would spill one tier at random and the mixture would stop matching
-- the requested distribution. Targets are also set slightly LATE within each
-- band, because the scheduler lands early far more often than late.
S.GRADE_SPREAD = {
    INSANE  = { 0.000, 0.002 },   -- window 0.007
    PERFECT = { 0.003, 0.011 },   -- window 0.020
    GREAT   = { 0.028, 0.046 },   -- window 0.060
    COOL    = { 0.075, 0.120 },   -- window 0.160
    BAD     = { 0.165, 0.200 },   -- window 0.250
    MISS    = { 0.300, 0.340 },   -- anything past 0.250
}

-- Bubble judges by time-of-call, and its windows are much wider than the
-- classic ones, so the same numbers would all read as PERFECT. Bubble also has
-- no INSANE grade at all. Hard (the osu 300 split) is roughly a quarter as wide
-- as Normal/Medium, hence the second table.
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

-- One late amount for a single judged event. `spread` defaults to the classic
-- table; Bubble passes its own.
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

-- True when the Rating Map would overwrite whatever the judge decided. Random
-- Grades produces its mixture at the judge, so an active remap would flatten it
-- straight back to one label - the two features cancel each other out and it
-- looks like the randomiser is broken.
function S.mapRewrites()
    -- While Random Grades is on the map is bypassed at the send (see the hook
    -- below), so it cannot flatten the mix; reporting true here would raise a
    -- warning for a conflict that no longer exists.
    if S.randomGrades and not S.gradeLock then return false end
    if not S.mapEnabled then return false end
    for _, l in ipairs(LABELS) do
        if (S.labels[l] or l) ~= l then return true end
    end
    return false
end

function S.warnIfMapRewrites()
    -- Only Grade Lock genuinely overrides Random Grades now: the rating map is
    -- bypassed at the send while random grades is on (see the hook above), so it
    -- can no longer flatten the mix and warning about it would be false.
    if S.gradeLock then
        if S.notify then S.notify("grade lock is on — it overrides random grades", "warning") end
        return false
    end
    return true
end
-- DanceGameConfig maps eight directions onto the numpad, not onto WASD:
-- Keypad8 Up, Keypad2 Down, Keypad4 Left, Keypad6 Right,
-- Keypad7 UpLeft, Keypad9 UpRight, Keypad1 DownLeft, Keypad3 DownRight.
-- Modes like Crazy8D put UpLeft/DownLeft/DownRight in a row, so a four-key
-- table silently drops those arrows and the row never completes — every
-- Space press then resolves as MISS / ROW_UNFINISHED.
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
-- Reverse: Up<->Down, Left<->Right, UpLeft<->DownRight, UpRight<->DownLeft.
local OPP = {
    Up = "Down", Down = "Up", Left = "Right", Right = "Left",
    UpLeft = "DownRight", DownRight = "UpLeft",
    UpRight = "DownLeft", DownLeft = "UpRight",
}
local GRADE_NAME = { [0] = "NONE", [1] = "PERFECT", [2] = "COOL", [3] = "BAD", [4] = "MISS", [5] = "GREAT", [6] = "INSANE" }
-- Straight from DanceGameConfig.RESULT_CODE_REVERSE. Do not guess this order:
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

------------------------------------------------------------------------
-- LAYER 1: RATING MAP
------------------------------------------------------------------------
if not S.origWeight then
    S.origWeight = DanceUtils.ApplyCoordinationWeight
end

DanceUtils.ApplyCoordinationWeight = function(label, seed, a3, a4)
    local src = tostring(label)
    if not S.enabled then
        return S.origWeight(label, seed, a3, a4)
    end

    local target = src
    -- Random Grades draws its mixture from the judge itself: the aim lands in
    -- the rolled grade's window, so `label` here is already the verdict that
    -- was asked for. Remapping it would flatten the whole mix back onto one
    -- label, which is what made the randomiser look broken. Grade Lock still
    -- wins, because pinning a verdict is its entire purpose.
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

------------------------------------------------------------------------
-- LAYER 0: LIVE FEED
-- LiveScore  : f64 userId | u32 score            (12 bytes)
-- LiveRating : f64 userId | u8 code | u16 ...    (11 bytes per entry)
-- One packet can carry several entries, so every entry is read.
-- Bit 6 of the code (>= 64) marks a hidden/privacy rating, not a grade.
------------------------------------------------------------------------
for _, c in ipairs(S.conns or {}) do pcall(function() c:Disconnect() end) end
S.conns = {}
S.myScore, S.myRating = S.myScore or 0, S.myRating or 0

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
            S.myRating = code
            S.lastWire = GRADE_NAME[code] or tostring(code)
            S.stats.bars = S.stats.bars + 1
        end
    end
end))

------------------------------------------------------------------------
-- MODE / ADAPTER / INPUT
------------------------------------------------------------------------
function S.getMode()
    -- The live mode object is the one bound as upvalue 5 of the controller's
    -- current ProcessBar. The cached copy cannot be trusted: the game builds a
    -- fresh mode object for every match and tears the old one down, and a torn
    -- down object still has a `.UI` field but no methods, so a cache that only
    -- checked `.UI` kept returning a dead table. Hooks installed onto it never
    -- ran again (ApplyRating was nil), which is why the rating probe and
    -- calibration silently stopped after a round change.
    local ok, m = pcall(debug.getupvalue, Controller.ProcessBar, 5)
    if ok and type(m) == "table" and m.UI then
        if S.mode ~= m then
            S.mode = m
            -- Hooks are attached to the object, not the class, so a new object
            -- means every per-object identity is stale. Forget them and let the
            -- watchdog reinstall against the live one.
            S.ratingFn = nil
            S.ratingMode = nil
            S.adapter, S.idmap = nil, nil
        end
        return m
    end
    if S.mode and type(S.mode) == "table" and S.mode.UI then return S.mode end
    return nil
end

local function getAdapter()
    local mode = S.getMode()
    if not mode then return nil, nil, nil end
    local hdi = filtergc("function", { Name = "handleDirectionInput" }, true)
    if not hdi then return nil, nil, nil end
    local ok, ups = pcall(debug.getupvalues, hdi)
    if not ok then return nil, nil, nil end
    local reg = ups[3]
    if type(reg) ~= "table" then return nil, nil, nil end
    local ad = reg[mode]
    if type(ad) ~= "table" then return nil, nil, nil end
    local idmap = nil
    if type(ad.OnInput) == "function" then
        local ok2, ou = pcall(debug.getupvalues, ad.OnInput)
        if ok2 then idmap = ou[8] end
    end
    S.adapter, S.idmap = ad, idmap
    return ad, idmap, mode
end

function S.getIC()
    if S.ic and S.ic.IsEnabled ~= nil then return S.ic end
    local f = filtergc("function", { Name = "fireManualDirection" }, true)
    if f then
        local ok, ic = pcall(debug.getupvalue, f, 1)
        if ok and type(ic) == "table" then
            S.ic = ic
            return ic
        end
    end
    return nil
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

------------------------------------------------------------------------
-- LAYER 2: CALIBRATION PROBE  +  GRADE LOCK
--
-- ApplyRating resolves the outgoing label as v1 = a9 or a2, and a9 is
-- frequently non-nil, so replacing the verdict alone does not control what
-- gets sent. Both must be forced.
--
-- Wrapper nesting is the real hazard. Every reload installs a fresh wrapper
-- and old ones survive on the same mode table — a mid-session getgenv() wipe
-- lost the previous registry and the stack was observed seven deep, so one
-- judged bar cost seven calls. The discriminator that cannot be lost is the
-- function itself: wrappers created at runtime report an empty source, the
-- game's real ApplyRating reports "Modes.ClassicModeClient". Walking the
-- first-function upvalue chain therefore always finds the real method, and
-- that result is cached on the mode table, which never gets wiped.
------------------------------------------------------------------------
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

function S.installRatingHook()
    local mode = S.getMode()
    if not mode or type(mode.ApplyRating) ~= "function" then return false end
    if not S.isOwner() then return false end

    local stripped = S.unwrapRating(mode)
    if stripped > 0 then S.lastUnwrap = stripped end

    if mode.ApplyRating == S.ratingFn then
        S.ratingMode = mode
        return true
    end

    local orig = mode.ApplyRating
    S.ratingOrig = orig
    S.ratingMode = mode

    local fn
    fn = function(self, rating, ...)
        local args = { ... }
        -- Shifted by one because rating is already bound:
        --   args[1] = bar   args[2] = seed   args[3] = coord id
        --   args[4] = press offset   args[5] = press flag
        --   args[6] = row finished  args[7] = "Active" a9
        local bar    = args[1]
        local offset = args[4]

        if type(offset) == "number" then
            S.calibrateFrom(offset)
            S.lastActualOffset = offset
            S.lastActualBar = bar
        end

        S.lastJudged = tostring(rating)
        S.lastJudgedBar = bar
        -- Per-bar verdict ring, so a lone MISS can be traced to the bar that
        -- produced it instead of only to the cumulative counter.
        S.verdicts = S.verdicts or {}
        S.verdicts[bar] = tostring(rating)

        if S.enabled and S.gradeLock and S.lockGrade then
            S.stats.locked = S.stats.locked + 1
            S.lastLockFrom = tostring(rating)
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

-- Grade Lock = force every label to one grade at the send. Proven path:
-- all six labels mapped, map enabled, no "only lift" filtering.
-- Releasing the lock has to undo that, otherwise the labels stay pinned to
-- the last locked grade and every future match is silently still locked.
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

-- Positional arguments of ApplyRating, read from the decompiled source:
--   a2 = rating   a3 = bar      a4 = seed        a5 = coordination id
--   a6 = press offset          a7 = press flag  a8 = row finished
-- The wrapper only receives a2 forward, so the remainder shifts down by one:
--   args[1] bar  args[2] seed  args[3] coord id
--   args[4] press offset  args[5] press flag  args[6] row finished
--
-- The measured offset is the landing error of the scheduled press. That error
-- is stable in its mean but not in its spread: within one match, uncorrected
-- landings measured +13, +29, +34, +24, -3 ms, i.e. a ~35 ms band, which is
-- wider than every grade boundary. Closing a loop on a signal that noisy is
-- what produced the earlier failures: gain 0.55 overshot to -110 ms, direct
-- estimation then self-locked because each rejected sample kept the loop from
-- ever re-entering its window.
--
-- So it calibrates once and freezes. The median of the first few uncorrected
-- landings is the constant lag of this client, and it does not need to move
-- afterwards. Later samples are only counted, never applied. Resetting is an
-- explicit action, not something the loop does to itself.
S.CALIBRATION_SAMPLES = 5
S.BIAS_LIMIT = 0.09

S.calibrateFrom = function(actualOffset)
    -- a4 is the signed judge error (audibleServerTime - currentBarHitTime) the
    -- game computed for the last bar. It is recorded for the readout only:
    -- nothing is learned from it any more. Presses are scheduled against the
    -- audio playhead itself (S.waitAudible), so a stored bias would double
    -- correct. The old median-of-five froze on whatever the previous match's
    -- latency happened to be; once it clamped to -90 ms every press landed in
    -- COOL and the clamp kept it there.
    if type(actualOffset) ~= "number" then return end
    if actualOffset < -0.5 or actualOffset > 0.5 then return end
    S.lastJudgeErr = actualOffset
end

S.resetCalibration = function()
    S.bias = 0
    S.biasSamples = {}
    S.biasSeen = 0
    S.calibrated = false
end

-- Scheduler. task.wait() is frame bound (~16 ms) which is wider than the
-- whole INSANE band, so the last stretch must spin on the server clock.
--
-- The spin is capped at ~4 ms. The old version spun for up to 45 ms in a row,
-- and with up to eight arrow threads plus the note pump all reaching their
-- deadline inside the same bar, that was three solid frames of the main thread
-- burning on nothing. Measured on a live match: worst frame 50-52 ms with the
-- long spin, 22 ms with it capped — a visible stutter every single bar, which
-- is what "freezes" felt like. 4 ms is still well inside the narrowest grade
-- window, so the presses land exactly where they did.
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

-- Frame-accurate wait with no spin at all, for anything that does not need
-- sub-frame precision. Arrow presses land at hit - 80 ms on purpose (they only
-- have to be in before the verdict, the direction carries no timing), so a
-- spin there buys nothing and costs a frame. Keeping them off S.waitUntil is
-- what stops the multi-thread spin pile-up above.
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

-- The verdict is not computed on the server clock. ClassicModeClient judges
--     math.abs(audibleServerTime - currentBarHitTime)
-- where audibleServerTime is the audio playhead, which tracks server time with
-- a buffer lag of roughly 30-120 ms per frame. Scheduling a space press on
-- workspace:GetServerTimeNow() therefore lands tens of milliseconds off, and
-- that error moves with the audio buffer: measured presses at "hit + 60 ms"
-- were PERFECT while the playhead lag was ~60 ms and GREAT once it settled to
-- ~40 ms. Spin on the playhead itself so the press arrives when the playhead
-- (not the wall clock) reaches the target.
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
            -- fall back to the old server-clock schedule with a fixed lead.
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

    -- Phase 2: hold until the playhead snapshot itself reaches the target.
    -- The judge reads this exact property, and it only moves on frame
    -- boundaries, so this is what actually decides EARLY versus LATE. The
    -- previous version compared against a wall-clock projection that kept
    -- creeping forward inside a frame, so it could fire while the playhead was
    -- still one frame short.
    --
    -- The 8 ms of headroom matters: sampling is frame bound (~16 ms), so
    -- "first sample past the target" is systematically up to a frame late.
    -- Exiting slightly early pulls the mean back toward the target instead.
    -- It is deliberately not smaller than 8 ms - at 0 the press waits for a
    -- full extra frame and the skew returns in the other direction.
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

------------------------------------------------------------------------
-- LAYER 3: AUTO KEY
------------------------------------------------------------------------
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

    -- Direction presses only have to be correct and done before the verdict.
    -- They do not carry timing, so sweep them in and finish early.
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
    -- natural score/feel, not the verdict.
    if S.autoSpace then
        local grade = S.aimGrade()
        -- MISS is deliberately a NON-press. Waiting 300 ms and then pressing
        -- would land after the bar has already been judged, so that press would
        -- be counted against the NEXT bar. Skipping the press instead makes the
        -- game's own window expire, which is a clean MISS and costs nothing.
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
            -- starts, which is exactly the first judged bar. currentBarHitTime
            -- is the controller's own authoritative hit for the live bar, so
            -- once it matches this bar, trust it over the arithmetic.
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

-- BeatUp / BeatRush are not arrow rows: each note is its own judgement with
-- its own target time, so there is no single hit moment to aim at. The game
-- spawns every note through BeatUpUI.SpawnNote(laneId, targetTime), which is
-- the precise contract: press that lane's key at that timestamp.
-- Lane ids are stable and come from BEATUP_SETTINGS.KeyboardDefault:
--   BeatUpLeftUp      Keypad7      BeatUpRightUp      Keypad9
--   BeatUpLeft        Keypad4      BeatUpRight        Keypad6
--   BeatUpDownLeft    Keypad1      BeatUpDownRight    Keypad3
--   BeatUpSpace       Space
local BEATUP_KEYS = {
    BeatUpLeftUp      = Enum.KeyCode.KeypadSeven,
    BeatUpLeft        = Enum.KeyCode.KeypadFour,
    BeatUpDownLeft    = Enum.KeyCode.KeypadOne,
    BeatUpRightUp     = Enum.KeyCode.KeypadNine,
    BeatUpRight       = Enum.KeyCode.KeypadSix,
    BeatUpDownRight   = Enum.KeyCode.KeypadThree,
    BeatUpSpace       = Enum.KeyCode.Space,
}

-- BeatUp grade boundaries. This mode compares |press - targetTime| against
-- three difficulty-scaled thresholds (v3/v7/v8), so unlike the classic family
-- the target grade is reached by choosing how many milliseconds late to press,
-- not by rewriting the verdict. Measured on Easy: a 12-25 ms aim lands PERFECT,
-- ~100 ms lands COOL. The numbers below are empirically chosen to move the
-- grade in the requested direction while staying inside the press window;
-- BeatUp grades are therefore approximate and the game's own window has the
-- final say.
local BEATUP_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.012,
    GREAT   = 0.055,
    COOL    = 0.090,
    BAD     = 0.110,
    MISS    = 0.200,
}

-- One pump, not one coroutine per note. waitUntil() spins on the server clock
-- once it is inside ~35 ms, which burns the scheduler slot it runs in. With
-- four notes per bar landing close together, four spinners fight each other
-- and every press lands late by a different amount. A single worker drains the
-- pending presses in time order, so the clock is only ever spun by one thread.
S.noteQueue = S.noteQueue or {}

function S.queuePress(at, kc)
    local q = S.noteQueue
    -- Bounded: a dropped or stuck match must not leave an ever-growing queue
    -- that the pump then has to churn through on the next song.
    while #q >= 96 do table.remove(q, 1) end
    local n = #q + 1
    q[n] = { at = at, key = kc }
    return n
end

function S.startNotePump()
    -- Heartbeat, not a bare flag: if the pump ever errors out (or a stale
    -- instance left pumpRunning true with no thread behind it) the flag alone
    -- would block every future restart.
    --
    -- A generation token is what actually retires old workers. Reloading does
    -- not cancel task.spawn threads from the previous version, so a pump from
    -- an older build keeps running with its own (possibly buggy) logic and
    -- consumes the queue behind the new one's back. Bumping the token makes
    -- every previous worker notice it is obsolete and return.
    S.pumpToken = (S.pumpToken or 0) + 1
    local token = S.pumpToken
    S.pumpRunning = true
    S.pumpBeat = os.clock()

    task.spawn(function()
        while S.pumpToken == token do
            S.pumpBeat = os.clock()
            local ok, err = pcall(function()
                -- OneTwo has no hook to fire on, so the pump also polls its
                -- live note lists. Cheap (two array walks) and a no-op in
                -- modes whose Update has different upvalues.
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
                -- Groove is matched by the live mode name, not by S.grooveActive:
                -- rehook runs before BuildChart has filled the chart, so the
                -- strict context probe fails on the first pass and would leave
                -- the flag off for the whole match. scanGroove re-probes every
                -- tick and bails cheaply until the chart exists.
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
                -- Peek, never remove on the future branch. Removing first and
                -- then sleeping threw every not-yet-due note away before it
                -- could be pressed: the queue grew forever and no key was ever
                -- sent, which is exactly the failure this replaces.
                local item = q[1]
                local wait = item.at - workspace:GetServerTimeNow()
                if wait > 0.08 then
                    -- Wake up often enough that a note queued for an earlier
                    -- time than the current head still gets sorted in front.
                    task.wait(math.min(wait - 0.05, 0.05))
                elseif wait > -0.17 then
                    -- Anything still inside the BAD window is worth pressing:
                    -- a late hit scores better than the MISS that letting the
                    -- note pass would produce.
                    table.remove(q, 1)
                    if wait > 0 then S.waitUntil(item.at) end
                    if S.enabled and S.autoKeys then S.pressKey(item.key) end
                else
                    -- More than a BAD window late: pressing now would only
                    -- score a MISS and could steal a later note's lane.
                    table.remove(q, 1)
                end
            end)
            if not ok then S.pumpErr = tostring(err) end
        end
    end)
end

-- Called from the watchdog every tick; only restarts when the heartbeat has
-- actually stopped, so it does not churn a new thread 100 times a minute.
function S.ensurePump()
    local age = os.clock() - (S.pumpBeat or 0)
    if not S.pumpRunning or age > 1.5 then S.startNotePump() end
end

-- Beat Rush finish rush ("mash").
--
-- The rush is not a note pattern at all: for 11 beats BeatRushModeClient just
-- counts presses of BeatRushMashL / BeatRushMashR and grades the total
-- (>=61 hits = Perfect). On keyboard those are LeftControl and RightControl, so
-- a keyboard with one Ctrl cannot reach a Perfect rush by hand. Two separate
-- helpers cover the two situations:
--
--   autoplay on  -> alternate both synthetic presses from here, hands free.
--   autoplay off -> S.installMashRelay mirrors any real press to the other
--                   side, so one Ctrl scores two hits per press.
--
-- Nothing on the mode is patched: the rush starts and ends on its own, and the
-- counter is read straight off InputController.BeatRushMashActive.
function S.startMashPump()
    S.mashToken = (S.mashToken or 0) + 1
    local token = S.mashToken
    task.spawn(function()
        while S.mashToken == token do
            S.mashBeat = os.clock()
            local ok, err = pcall(function()
                local ic = S.getIC()
                local on = ic ~= nil and ic.BeatRushMashActive == true
                S.mashOn = on and S.enabled and S.autoKeys and S.autoMash or false
                if S.mashOn then
                    S.mashSide = ((S.mashSide or 0) + 1) % 2
                    -- One press per iteration, alternating sides. ~30 presses a
                    -- second clears the 61-hit Perfect threshold inside a 3.7 s
                    -- window (fastest charts) with room to spare.
                    S.pressKey(S.mashSide == 0 and Enum.KeyCode.LeftControl
                        or Enum.KeyCode.RightControl)
                end
            end)
            if not ok then S.mashErr = tostring(err) end
            task.wait(S.mashOn and 0.025 or 0.15)
        end
    end)
end

function S.ensureMashPump()
    local age = os.clock() - (S.mashBeat or 0)
    if not S.mashBeat or age > 1.5 then S.startMashPump() end
end

-- Manual fallback: with autoplay off, a real mash press still only fires one
-- side. Mirror it so one Ctrl behaves like two. Guarded against recursion -
-- firing the opposite direction re-enters this same connection.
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
    -- MISS = let the lane's window expire instead of pressing late; a late
    -- press here is scored as a hit on the following note in that lane.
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
    S.beatUpOrig = orig

    local hook
    -- The game calls this with a colon (`BeatUpUI:SpawnNote(laneId, targetTime)`),
    -- so the method receives itself first. Declaring the wrapper as
    -- `function(laneId, targetTime)` silently shifts everything by one:
    -- laneId became the module table, targetTime became the lane id string,
    -- and the numeric-time guard rejected every single note while still
    -- forwarding the call correctly. Detect the shape instead of assuming it,
    -- so a dot-style call site would also work.
    hook = function(a, b, c, ...)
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
                S.stats.notes = (S.stats.notes or 0) + 1
                -- A scheduling failure must never take the game's own note
                -- spawn down with it: the note has already been created above.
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

------------------------------------------------------------------
-- ONE TWO PARTY
--
-- OneTwo has no spawn hook and no rows: the mode's own `Update` runs every
-- frame and fills two locals it alone owns, so nothing is reachable by name.
-- Both are upvalues of `Update`, and both are plain note arrays whose entries
-- carry the exact field this needs:
--   u12 = the NPC turn list    {dir, targetTime, beatIndex, played}
--   u17 = the player turn list {dir, targetTime, hit}
-- `dir` is the lane ("Yeah" or "Go"), targetTime is the server-clock deadline,
-- and the boolean is what the mode itself flips once it has dealt with the
-- note. Reading those two tables each tick is therefore equivalent to being
-- told about every note, without hooking anything.
--
-- The order matters: u12 is the one carrying `played`, u17 the one carrying
-- `hit`. They were read the wrong way round once, which made the scanner watch
-- the NPC list for `hit` and the player list for `played` - both always false,
-- so every note looked unhandled forever.
--
-- Keys come from ONETWO_SETTINGS.KeyMaps / KeyboardDefault. Two vocabularies
-- exist depending on the mode: the party modes use the pair Z / X ("Yeah" /
-- "Go"), while the arrow variants put the eight directions on the numpad
-- exactly like the classic family (KEY_MAP: KeypadEight->Up ...). Both are
-- listed so the same scanner drives every OneTwo mode.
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

-- Grade is not selectable here either: one press per note, judged instantly
-- against targetTime, so the only lever is how close the press lands. The
-- boundaries below are ONETWO_SETTINGS (TimingPerfect 0.05 / TimingGreat 0.09 /
-- TimingCool 0.15 / TimingBad 0.22, with tighter HighBpm variants at
-- 0.04 / 0.07 / 0.12 / 0.18), so each aim sits in the middle of the band it
-- wants and stays clear of both edges at either tempo.
local NOTE_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.008,
    GREAT   = 0.062,
    COOL    = 0.100,
    BAD     = 0.160,
    MISS    = 0.280,   -- past the 0.22 / 0.18 BAD window
}

-- Resolve the live note arrays. `Update` is a method on the current mode
-- object, but the array it fills (u12) is a stale mirror: the list `OnInput`
-- actually judges is its own upvalue, with a separate cursor.
--   Update:  u12 = NPC turn list {dir, targetTime, beatIndex, played}
--   OnInput: u4  = player list   {dir, targetTime, hit}, u3 = cursor index
-- `OnInput` advances the cursor as notes resolve, so the first un-hit entry at
-- or past the cursor is the note currently being waited on.
function S.onetwoQueues()
    local mode = S.getMode()
    if not mode then return nil end

    -- OnInput is not a method on the mode object here: OneTwo registers an
    -- adapter table with the direction dispatcher, and that table is where the
    -- judge lives. Fall back to the mode method for builds that do carry it.
    local onInput = nil
    local ad = S.adapter
    if type(ad) == "table" and type(ad.OnInput) == "function" then onInput = ad.OnInput end
    if not onInput and type(mode.OnInput) == "function" then onInput = mode.OnInput end
    if not onInput then return nil end

    local ok, ups = pcall(debug.getupvalues, onInput)
    if not ok then return nil end
    local player, cursor = ups[4], ups[3]
    if type(player) ~= "table" then return nil end

    local npc = nil
    if type(mode.Update) == "function" then
        local ok2, uups = pcall(debug.getupvalues, mode.Update)
        if ok2 then npc = uups[12] end
    end

    return player, npc, cursor
end

-- Called from the pump loop. Collects every note that is due but not yet
-- handled and queues one press each. Notes are keyed by their target time so
-- the same entry is never queued twice across ticks.
function S.scanOneTwo()
    local player, _, cursor = S.onetwoQueues()
    if not player then return end
    cursor = tonumber(cursor) or 1

    local now = workspace:GetServerTimeNow()
    -- Grade rolls happen at the queue site below, not here: this scanner runs
    -- every frame and each note is queued only once.
    --
    -- The judge does not compare against the server clock: it uses
    -- Controller.audibleServerTime, which lags GetServerTimeNow() by roughly
    -- 50 ms (the audio pipeline's buffer). Scheduling on the server clock alone
    -- therefore lands every press ~50 ms EARLY, which read as a wall of GREAT
    -- and COOL. Deriving the offset live keeps this correct when the audio
    -- latency drifts.
    --   press_at = target + aim - (audible - server)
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
                    S.stats.notes = (S.stats.notes or 0) + 1
                    local grade = S.aimGrade()
                    -- A MISS roll is a deliberate non-press: this mode is
                    -- sequential, so pressing late lands on the NEXT note and
                    -- turns one missed note into two. Letting the window expire
                    -- is the honest MISS.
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

-- BeatRush grade boundaries. Same shape as OneTwo: one press per pod, judged
-- instantly, so the aim table is how far off-target to land. RatingFor:
--   |err| <= 0.05 (0.04 above 180 BPM) PERFECT, <= 0.09 COOL, <= 0.14 COOL,
--   <= 0.22 BAD, else MISS. E/N/G/P map to PERFECT/COOL/COOL/BAD, so GREAT
--   does not exist in this mode at all.
local BEATRUSH_AIM = {
    INSANE  = 0.001,
    PERFECT = 0.006,
    GREAT   = 0.030,
    COOL    = 0.070,
    BAD     = 0.180,
}

-- Find the bar record BeatRush is currently judging. The record is not on the
-- mode object: it lives in a ref upvalue that the mode clears between bars, so
-- it must be re-resolved every time. `mode.Reset` holds it while a bar is live
-- (upvalue 9 in every build seen so far), so scan that first and fall back to a
-- full sweep over the mode's methods.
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

-- BeatRush is pod-based rather than note-based:
--   * a bar holds four pods, each a short run of 1-3 notes with the same Dir
--   * pod p is due at _barStart + (p-1) * _beat
--   * the grade of the whole pod comes from the FIRST press only (Judge.Press
--     records _lead on _filled == 0 and degrades by wrong-direction presses),
--     every later note only has to be pressed in the right direction
--   * a pod listed in _space is the Space lane and needs Judge:Beat at its time
-- So the scanner queues one aimed press per pod (graded) and then a burst of
-- correct-direction presses to consume the rest of the run.
function S.scanBeatRush()
    local rec = S.beatRushBar()
    if not rec then return end
    local J = rec.Judge
    local now = workspace:GetServerTimeNow()
    -- BeatRush grades the pod from its FIRST press, and a pod is queued exactly
    -- once, so the roll belongs at the queue site below.
    -- BeatRush scores on GetServerTimeNow() + audioSyncOffset, not on the
    -- server clock alone, so the offset has to be applied here too. To land on
    -- `at` the press must happen at `at - sync`:
    --   press value = now + sync, and now = at - sync, gives exactly `at`.
    -- Getting this sign backwards doubles the error instead of cancelling it
    -- (it measured a flat -93 ms with sync at -0.048).
    local correction = S.oneTwoBias or 0
    local sync = Controller.audioSyncOffset
    if type(sync) == "number" and sync > -0.5 and sync < 0.5 then correction = correction + sync end

    local seen = S.beatRushSeen
    if not seen then seen = {} S.beatRushSeen = seen end

    -- Each pod is a short run of notes and they are NOT all the same direction
    -- (a pod can read Right, Right, Left). That matters more than it looks:
    -- Judge.Press compares the pressed direction against the note it lands on
    -- and counts a mismatch in `_wrong`, then Degrade() drops the pod's grade
    -- two tiers per wrong press (E->G->M). Mashing the pod's first direction
    -- therefore turned every mixed pod into COOL or MISS.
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
                S.stats.notes = (S.stats.notes or 0) + 1
                local grade = S.aimGrade()
                -- MISS = no press at all, same reasoning as the classic family:
                -- a press aimed past the pod window lands on the next pod.
                local aim = BEATRUSH_AIM[grade] or BEATRUSH_AIM.PERFECT
                local jitter = 0
                if S.humanize then jitter = (math.random() - 0.5) * 0.002 end
                local when = at + aim + jitter - correction

                if grade == "MISS" then
                    -- deliberately nothing
                elseif isSpace then
                    S.queuePress(when, Enum.KeyCode.Space)
                else
                    local dirs = podDirs[p] or {}
                    -- The first press is the only one the judge times, so it
                    -- goes exactly on target. The rest follow one frame apart
                    -- (the input gate drops same-key repeats inside a frame)
                    -- and each uses its own note's direction.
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

-- Touch autoplay.
--
-- Touch is the only mode in this game whose press timestamp is a VALUE the
-- caller supplies rather than a reading of the clock. `TouchModeClient.OnInput`
-- does nothing but hand `(lane, workspace:GetServerTimeNow() + audioSyncOffset)`
-- to a FrameInputGate, and the gate judges `pressedTime - note.targetTime`
-- against fixed windows. So the exact grade of every press is decided by the
-- number we pass in, not by how precisely we hit a frame. That makes Touch the
-- most controllable family here: no scheduler, no jitter, no drift.
--
--   ad.OnInput(mode, dir)        -- upvalues:
--     1 u232  "TouchRing held"    2 u231  "Down held"
--     3 lane map {dir -> lane}    4 notes {lane -> array}
--     5 the FrameInputGate (name "FrameInputGate_Touch")
--     6 the gate factory          7 DanceGameConfig
--
--   gate:Push(lane, t, extra)  stores the press and flushes it on the next
--   RenderStep, so `t` is whatever we choose.
--
-- Windows (DanceGameConfig.TOUCH_SETTINGS.Judge, `Seconds` branch, identical for
-- Easy/Normal/Hard/Crazy): Perfect ±0.08, Great ±0.14, Cool ±0.20, Bad ±0.25,
-- i.e. symmetric, and SplitPerfect only shrinks Perfect (0.1 * 0.8 = 0.08) and
-- spreads Great out to 0.14. Touch has no INSANE tier at all.
--
-- Every target below sits on the exact MIDPOINT of its band. Nothing perturbs
-- the value between our call and the judge's subtraction, so half a window of
-- margin is genuinely available - unlike the classic family, where the
-- scheduler's own noise eats into it.
S.TOUCH_AIM = {
    INSANE  = 0.005,   -- no INSANE tier exists; the judge reads this as PERFECT
    PERFECT = 0.040,
    GREAT   = 0.110,
    COOL    = 0.170,   -- 0.20-0.25 is BAD
    -- BAD is the only band whose midpoint is not safe: presses land a frame
    -- late (the gate drains on RenderStep), so 0.225 measured as 0.225+jitter
    -- and the far side of 0.25 turned a share of them into MISS. Sitting lower
    -- in the band keeps the whole spread inside BadLate.
    BAD     = 0.210,
}

function S.touchCtx()
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnInput) ~= "function" then return nil end

    local ctx = S.touchC
    if ctx and ctx.fn == ad.OnInput then return ctx end

    local ok, ups = pcall(debug.getupvalues, ad.OnInput)
    if not ok or type(ups) ~= "table" then return nil end

    local laneOf, notes, gate = ups[3], ups[4], ups[5]
    if type(laneOf) ~= "table" or type(notes) ~= "table" or type(gate) ~= "table" then
        return nil
    end
    if type(gate.Push) ~= "function" then return nil end
    -- The gate carries its own name ("FrameInputGate_Touch"). Requiring it keeps
    -- a different mode that also happens to expose four upvalues from being
    -- mistaken for Touch.
    if not (tostring(gate.name or ""):find("Touch")) then return nil end

    ctx = {
        fn = ad.OnInput, obj = ad.OnInput,
        laneOf = laneOf, notes = notes, gate = gate,
        ringIdx = 1, downIdx = 2,
    }
    S.touchC = ctx
    return ctx
end

-- Holds need the mode to believe a finger is still down. `touchPressJudge` only
-- starts `stepHold` when u231 (Down) or u232 (TouchRing) is set, and nothing in
-- the game clears them except a real release. Setting them once is enough for
-- the whole match: from then on every hold re-engages itself, every tick scores
-- PERFECT, and the tail is sent by the mode's own `stepHold`. Without this the
-- head would score but the body would MISS.
function S.touchHoldFlags()
    local ctx = S.touchCtx()
    if not ctx then return false end
    if ctx.flagsOn == ctx.fn then return true end
    local ok = pcall(debug.setupvalue, ctx.obj, ctx.downIdx, true)
    ctx.flagsOn = ok and ctx.fn or nil
    return ok
end

-- Holds are scored by the mode, not by our presses: stepHold hands every tick a
-- hardcoded "PERFECT" and _sendHoldTail does the same, so a hold-heavy chart
-- produces a stream of PERFECTs nobody aimed for and the realised mix snaps
-- back to near-perfect even with Random Grades on. Re-roll the body too.
-- MISS is deliberately excluded: once a hold has started its body cannot be
-- "not pressed", and a synthetic MISS there only risks a knockout.
local HOLD_LABELS = { "PERFECT", "GREAT", "COOL", "BAD" }

function S.holdGradeFor(note, suffix)
    -- Grade Lock is expressed as an AIM in Touch, not a rewrite: aimGrade()
    -- returns the locked grade and the first press lands in that window, so the
    -- judge itself produces it and the on-screen rating matches the score. The
    -- hold body has no aim step, so it follows the same locked grade directly.
    if S.gradeLock and S.lockGrade then
        local g = S.lockGrade
        -- INSANE has no Touch tier (the closest window reads PERFECT) and a
        -- locked MISS means the head was never pressed, so no hold exists to
        -- grade; PERFECT is the honest fallback in both cases.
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

-- Wraps the live mode object once per match. The originals are kept ON THE MODE
-- so a reload can restore them before wrapping again: a re-executed hub is a
-- fresh table with no memory of the old wrapper, and without this the wrappers
-- would stack and the stale one - holding the old hub's settings - would keep
-- rerolling grades with weights nobody can see or change any more.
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
    -- Groove has no applyHit: its holds are graded only at the tail. Requiring
    -- applyHit made installHoldHook bail out there and the hold bodies kept
    -- sending PERFECT straight past Random Grades and Grade Lock.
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
    -- A new match rebuilds the note tables and the gate, so anything remembered
    -- about the previous song is dead weight - and worse, a repeated key would
    -- suppress the first note of the new run. The resolved upvalues are dropped
    -- too: the gate and the note tables are per-match objects, and a cached ctx
    -- would keep pushing into the previous match's gate, where every press is
    -- silently discarded.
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
    -- The grade roll is pinned per note, not re-rolled every frame: a note that
    -- is still waiting for its aim moment would otherwise spend one roll per
    -- frame and the realised distribution would drift away from the weights.
    local rolls = S.touchRoll

    if S.autoKeys then pcall(S.touchHoldFlags) end
    if S.randomGrades or (S.gradeLock and S.lockGrade) then pcall(S.installHoldHook) end

    local now = workspace:GetServerTimeNow()

    local ready
    for dir, lane in pairs(ctx.laneOf) do
        local list = ctx.notes[lane]
        if type(list) == "table" and #list > 0 then
            -- Scan the whole lane, not just its list head. A hold occupies the
            -- head of its lane for its entire body, so a tap queued behind one
            -- never became a candidate and expired untouched. Due notes are
            -- chosen by time instead of by position.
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
                            -- Outside every window this mode has: the note is
                            -- gone or about to be. Mark it so it is not retried
                            -- every frame for the rest of the song.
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
                    -- touchTarget judges the EARLIEST note still in its window,
                    -- and only falls back to "nearest" once the earliest is past
                    -- CoolLate (0.20 s). So any aim up to CoolLate is safe no
                    -- matter how tightly the lane is packed - the clamp used to
                    -- be gap*0.45, which on dense charts capped every aim below
                    -- the GREAT boundary and flattened a random mix to PERFECT.
                    -- Past CoolLate the press is late enough that the earlier
                    -- note is skipped and the nearest one wins, so from there
                    -- the aim must stay under half the gap or one press eats
                    -- two notes. Clamping to CoolLate then keeps the note on
                    -- its own press instead of losing both.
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

    -- Exactly one press per gate flush.
    --
    -- FrameInputGate:Flush judges the whole pending batch in one pass and asks
    -- allowed() whether the batch's lanes are mutually permitted. A chord note's
    -- allowed-set is only its own lane, so two presses landing in the same batch
    -- make it self-blocking: neither is judged, neither is reported empty, and
    -- both expire as MISS. Pushing once per SCAN is not enough to avoid that -
    -- Push only queues, and the gate drains on its next RenderStep, so a pump
    -- running faster than a frame still stacks several presses into one batch.
    -- Waiting for `pending` to drain guarantees one press per flush, and because
    -- the judged value is the timestamp we pass, a chord still scores both notes
    -- correctly a frame apart.
    if #ctx.gate.pending > 0 then return end
    local job = ready[1]
    seen[job.key] = true
    S.stats.notes = (S.stats.notes or 0) + 1
    local ok, err = pcall(function()
        ctx.gate:Push(job.lane, job.t + job.aim, { actionName = job.dir })
    end)
    if not ok then S.touchErr = tostring(err):sub(1, 60) end
end

-- Groove autoplay.
--
-- Groove is the one family that judges presses itself, in its own clock. No
-- FrameInputGate, no keycode adapter: the mode object keeps the chart in an
-- upvalue of BuildChart and exposes `_now()`, which is os.clock() pinned to
-- GameStartTime plus Controller.audioSyncOffset. Pressing on the raw server
-- clock therefore lands ~20-55 ms off and reads one grade low, which is exactly
-- the trap Bubble had.
--
-- The adapter is the registry entry the controller already uses for the mode,
-- so `ad.OnLanePressed(mode, lane)` is the same call a real arrow makes. The
-- judge derives the rating from the press offset, so the grade is aimed by
-- pressing at the right distance from targetTime instead of rewriting a verdict
-- afterwards. Windows come from the live mode (they scale with tempo), not from
-- constants:
--   early  Perfect 0.08 | Great 0.19 | Cool 0.32 | Bad 0.81
--   late   Perfect 0.04 | Great 0.09 | Cool 0.16 | Bad 0.40
-- A press further than ~0.32 before target is discarded/MISS, so BAD is aimed
-- on the LATE side; MISS is simply not pressed and left to the game.

-- Signed offset added to targetTime. Negative = early press.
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
        -- Late, but clear of autoMiss. A late press is judged against the
        -- nearest note in the lane, so stay under half the gap to the next one;
        -- without a gap to spare BAD is not reachable and COOL is the honest
        -- fallback.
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
    -- New match: note objects and grades from the previous chart are dead.
    -- Precompute the distance to the next note in the same lane: a late press
    -- is attributed to the nearest note, so BAD can only be aimed late when the
    -- lane is empty behind this note.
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
    S.grooveActive = true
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
        -- Spin only the last ~20 ms. The pump wakes every 10 ms, so handing the
        -- remainder to task.wait() would cost a whole frame and land the press
        -- one grade late.
        local giveUp = os.clock() + d + 0.03
        repeat
            local ok2, n2 = pcall(ctx.mode._now, ctx.mode)
            if not ok2 or type(n2) ~= "number" then return end
            now = n2
        until now >= target or os.clock() > giveUp
    end

    S.stats.notes = (S.stats.notes or 0) + 1
    local okp, err = pcall(ctx.ad.OnLanePressed, ctx.mode, pick.lane)
    if not okp then S.grooveErr = tostring(err):sub(1, 60) end
end

-- Bubble autoplay.
--
-- This mode is a completely different input model to everything else here. It
-- does not read lanes or arrow rows: BubbleModeClient polls the mouse each
-- Heartbeat and calls a per-bubble closure through BubbleUI.TryKeyboardHit. The
-- closure is created in ExecuteSpawn and registered in a table keyed by the
-- bubble instance, which means the exact judge the real tap would reach is
-- reachable from outside without synthesising any input at all.
--
-- Three details matter and each one cost a failed run:
--
--   1. TryKeyboardHit's upvalue 8 is the instance -> closure map. Upvalue 7 is
--      the BubbleUI module itself and 2 is the canvas layout cache, both stable.
--   2. The bubbles are POOLED. Instances are reused for later notes, so keying
--      "already hit" on the instance skips every note after the pool runs out.
--      The note's own id (GetInternalData's 6th return) is unique per note and
--      is what has to be remembered.
--   3. Judgement runs on GetServerTimeNow() plus Controller.audioSyncOffset,
--      not on the raw server clock. Using the raw clock fires ~20-55 ms late,
--      which is the difference between PERFECT and GREAT at these windows.
--
-- judge(noteId, instance, screenPosition): the mode passes the bubble's centre
-- as the position, so no mouse movement is involved for a plain tap.
--
-- SLIDERS (Medium/Hard, the osu-style variants)
--   A slider scores its head like a tap, then demands the pointer stay on the
--   ball for the whole body. Head-only tapping measured 30.9% (21 PERFECT,
--   47 MISS); the misses are the untracked bodies.
--
--   Tracking needs no real mouse. RenderUpdate reads a synthetic "touch cursor"
--   from three upvalues of its own:
--
--     idx  7  u157  boolean, "a synthetic cursor exists, use it"
--     idx 13  u160  Vector2, the cursor position in canvas space
--     idx 12  u156  table, u156.Z is the "pointer held down" flag
--
--   With index 7 true, the mouse location is discarded and (X_2, Y_2) come from
--   index 13; the hold test then reads u156.Z instead of
--   UserInputService:IsMouseButtonPressed. So setting all three drives tracking
--   with the window unfocused - mousemoveabs is refused here because
--   isgameactive() is false, which is why the real-mouse route is a dead end.
--
--   The cursor must be the ball's position on the SAME clock the update loop
--   uses. That clock is smoothServerTime, upvalue 15 of RenderUpdate - it reads
--   GetServerTimeNow plus audioSyncOffset but smooths it, so it trailed the raw
--   clock by ~53 ms in testing. Computing progress from the raw clock put the
--   cursor a frame behind a ball moving ~4000 px/s, which is why 94.8% still
--   leaked GREATs. Using smoothServerTime with sliderScreenPos (upvalue 1 of
--   postProcessHeadJudgement, upvalue 20 of RenderUpdate) landed 95.5% Medium
--   and 96.0% Hard, with the residual misses being overlapping sliders that one
--   cursor cannot cover. Index 14 is nil and index 13 is the real cursor slot;
--   the RenderUpdate comment listing indexes 7/13 for u157/u160 is off by one
--   because u161 (a ref) sits between them.
function S.bubbleJudgeMap(mode)
    local ui = mode and mode.UI
    local mods = ui and ui.Modules
    local general = mods and mods.General
    local BUI = general and general.BubbleUI
    if type(BUI) ~= "table" or type(BUI.TryKeyboardHit) ~= "function" then return nil end

    local ok, ups = pcall(debug.getupvalues, BUI.TryKeyboardHit)
    if not ok or type(ups) ~= "table" then return nil end

    -- Prefer the known index, but verify it: the table has to be keyed by live
    -- bubble instances and its values have to be functions, or an update to the
    -- client has moved the map and this must not silently call the wrong thing.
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
    -- the aim bands have to be narrower there. The mode object is rebuilt every
    -- match, but its name is stable.
    S.bubbleHard = tostring(Controller.currentMode or ""):find("Hard", 1, true) ~= nil

    local seen = S.bubbleSeen
    if not seen then seen = {} S.bubbleSeen = seen end

    local now = workspace:GetServerTimeNow() + (Controller.audioSyncOffset or 0)

    -- Collect every due note, then fire them in target order. On the osu-style
    -- variants (Medium/Hard) the mode calls MissEarlierNotes before scoring a
    -- hit: touching a later bubble instantly fails every earlier un-hit one.
    -- pairs() order is arbitrary, so firing as they are found scored a burst of
    -- M MISSes for M earlier notes. Sorting first makes each hit legal.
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

    -- Random Grades works from the other side here: instead of aiming late, the
    -- judge is simply CALLED that much later. A bubble's verdict is a pure
    -- function of (call time - target), so waiting is the same control the
    -- classic family gets from its press offset.
    local spread
    if S.randomGrades then
        spread = S.bubbleHard and S.GRADE_SPREAD_BUBBLE_HARD or S.GRADE_SPREAD_BUBBLE
    end

    -- The firing clock is made monotonic in target order.
    --
    -- Medium/Hard call MissEarlierNotes before scoring a hit, so scoring note N
    -- while note N-1 is still un-hit marks N-1 MISS. Random Grades gives each
    -- note its own delay, and two notes a few ms apart can easily draw delays
    -- that swap their order (N gets 5 ms, N-1 gets 300 ms). Sorting by target
    -- is not enough then, because the DELAYS reorder them.
    --
    -- So the fire times are forced to be monotonic: each note fires at
    -- max(its own drawn time, the previous note's fire time + 4 ms). Notes in a
    -- bubble chart are normally hundreds of ms apart, so the floor almost never
    -- binds and the distribution is preserved; when a long delay on one note
    -- would have reordered a neighbour, the neighbour is nudged instead of
    -- scoring a MISS it does not deserve.
    local MIN_GAP = 0.004
    local prevAt = -math.huge

    for _, item in ipairs(due) do
        seen[item.id] = true
        S.stats.notes = (S.stats.notes or 0) + 1
        local pos = item.inst.AbsolutePosition + item.inst.AbsoluteSize / 2
        if spread then
            -- Each bubble is graded on its own here (unlike a classic bar),
            -- so one roll per bubble is the honest shape.
            local grade = S.aimGrade()
            -- Slider heads are pinned to PERFECT. The body is tracked from the
            -- moment the head is judged, so a head deliberately landed 200 ms
            -- late would drag the whole body out of its window and turn one
            -- cosmetic grade into a lost slider.
            if item.slider then grade = "PERFECT" end
            if spread[grade] == nil then grade = "PERFECT" end
            if grade ~= "MISS" then
                -- `now` is the judge clock (raw + audioSyncOffset) but
                -- S.waitUntil compares against the raw clock, so the sync is
                -- added back out.
                local at = workspace:GetServerTimeNow() + S.rollOffset(grade, spread)
                if at < prevAt + MIN_GAP then at = prevAt + MIN_GAP end
                prevAt = at
                task.spawn(function()
                    -- S.waitUntil sleeps most of the way and only spins for the
                    -- last ~35 ms. Spinning the whole delay would freeze the
                    -- client for up to a third of a second on a MISS roll.
                    S.waitUntil(at)
                    pcall(item.judge, item.inst, item.inst, pos)
                end)
            end
            -- A MISS roll simply does not call the judge: the bubble's own
            -- timeout registers the miss, which is identical to a player never
            -- touching it.
        else
            pcall(item.judge, item.inst, item.inst, pos)
        end
    end
end

-- Slider bodies. Called once per frame right after scanBubble.
--
-- Everything here is lookups that have to be re-derived per match, because the
-- mode object and every one of its closures is rebuilt when a song starts. The
-- values are cached on S and keyed by the mode so a long match does no repeated
-- upvalue walking.
function S.bubbleSliderCtx(mode)
    local RU = mode and mode.RenderUpdate
    if type(RU) ~= "function" then return nil end

    local ctx = S.bubbleCtx
    if ctx and ctx.mode == mode and ctx.update == RU then return ctx end

    local ok, ups = pcall(debug.getupvalues, RU)
    if not ok or type(ups) ~= "table" then return nil end

    -- The slider list is the table whose values carry duration + evTimes; the
    -- plain tap list has neither. Identify it by shape rather than by index so a
    -- client update that renumbers upvalues does not silently track nothing.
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

    -- smoothServerTime and the hold flag (u156, a table with .Z).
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

    -- sliderScreenPos lives at upvalue 1 of postProcessHeadJudgement. Find that
    -- closure by its source line (511) rather than by index.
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

    -- smoothServerTime yields the same clock the update loop acts on. Passing a
    -- dt keeps its internal EMA advancing at the frame rate it expects.
    local okNow, v24 = pcall(ctx.smooth, 1 / 60)
    if not okNow or type(v24) ~= "number" then v24 = workspace:GetServerTimeNow() end

    local BUI = mode.UI and mode.UI.Modules and mode.UI.Modules.General
        and mode.UI.Modules.General.BubbleUI
    if type(BUI) ~= "table" then return end
    local okLc, layout = pcall(BUI.GetLayoutCache)
    local okCc, canvas = pcall(BUI.GetCachedCanvasPos)
    if not okLc or not okCc then return end

    -- Only one cursor exists, so track the slider that ends soonest.
    --
    -- PRE-ARM is the fix for the one miss that survived everything else. The
    -- first slider of a song was always the one lost: its head judged PERFECT
    -- and its body still scored MISS. The cause is ordering, not timing. In the
    -- frame the head is hit, the client sets headHit and starts walking the
    -- nested events, but the tracking test (`v13 <= radius^2`) has not run yet
    -- because that happens further down the same RenderUpdate pass. If the
    -- cursor is not already on the ball at that instant the slider is born
    -- untracked, and a MISS is logged before the next frame can correct it.
    --
    -- So the cursor is claimed BEFORE the head is hit as well: any slider whose
    -- head is due within the next 80 ms is treated as active. Arming early is
    -- harmless (a cursor parked on an unhit ball does nothing) and it means the
    -- hold test already passes on the frame the head lands. With this in place
    -- Medium ran 41/41 PERFECT from the first note of the song.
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

    -- Clamped: while pre-armed the target is still in the future, and a negative
    -- progress makes getPositionOnSlider extrapolate off the head.
    local progress = math.max(0, (v24 - (note.targetTime or 0)) / dur)
    local okPos, px, py = pcall(ctx.screenPos, best, progress, layout, canvas)
    if not okPos or type(px) ~= "number" or type(py) ~= "number" then return end

    -- Held last: the flag has to be true on the same frame the cursor lands, or
    -- the hold test sees a position with no button behind it.
    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, true)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, Vector2.new(px, py))
    if ctx.hold then ctx.hold.Z = true end
    S.bubbleTracked = true
end

-- Put the render loop back the way it was found. Without this, leaving a Bubble
-- match with the synthetic cursor still installed makes every later mode read a
-- frozen pointer.
function S.releaseBubbleSliders()
    local ctx = S.bubbleCtx
    if not ctx then return end
    if ctx.hold then pcall(function() ctx.hold.Z = false end) end
    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, false)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, nil)
    S.bubbleCtx = nil
    S.bubbleTracked = false
end

------------------------------------------------------------------------
-- FREESTYLE
--
-- Freestyle is not a RenderArrows mode. mode.OnInput is nil and the real
-- handler lives on the adapter table (S.adapter.OnInput). The UI still draws
-- three CANDIDATE ROWS per bar — DanceGameConfig.CLASSIC_SETTINGS has
-- CandidateRows = 3 — and ANY one of them completes the bar, so the auto has
-- to choose one on purpose instead of assuming row 1.
--
-- A row is a digit string (`Keys`), one numpad direction per digit. Typing the
-- whole string fills the adapter's typed prefix (upvalue 7), flips row-complete
-- (upvalue 1), and Space then resolves through ClassicJudge.Rate exactly like a
-- classic bar. Space timing is what decides the grade here too — measured:
-- +2 ms INSANE, +55 ms GREAT, +130 ms COOL, +220 ms BAD.
--
-- The game gates input: CanTypeNow() must be true and either the bar is live
-- (upvalue 2) or we are in the last quarter of the previous bar
-- (PretypesIntoPlay). The bar directly after a judged bar is locked, so a few
-- refusals per song are the game declining input, not a dropped key.
--
-- Adapter upvalue map (FreestyleModeClient.OnInput):
--   1 rowComplete | 2 inPlay | 3 GuideBus | 4 liveBar | 5 finishPending
--   6 finished | 7 typed | 8 keycode->dir | 9 DanceGameConfig | 10 finish rows
--   11 level | 12 FreestylePacing | 17 locked keys | 18 FreestyleDataset
------------------------------------------------------------------------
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

-- Fresh read of one adapter upvalue. A snapshot is wrong for the ref
-- upvalues (typed prefix, live bar, row-complete): they change on every press.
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

    -- The gate for bar N opens either when bar N goes live (if it was never
    -- locked) or in the last quarter of bar N itself (`CanTypeNow` requires
    -- phase >= 0.75 when u184 == liveBar + 1). When a break/gap bar sits before
    -- N the planner can spawn this worker almost two bars early, so a fixed
    -- deadline expired before the window ever opened. Tie the deadline to the
    -- hit instead: always stay alive until the hit has passed.
    --
    -- The late-gate case is the one that matters for the grade. Its window opens
    -- at exactly `hit`, so a plain `task.wait()` poll notices it up to a full
    -- frame (16 ms) afterwards, and every one of those milliseconds is added to
    -- the Space press. Long rows showed it clearly: aimed at +13 ms, landed at
    -- +20..+32 ms, graded GREAT. Waiting on the playhead to reach `hit` instead
    -- (S.waitAudible) costs the same as the poll but removes the frame skew.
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
        -- Locked one bar ahead: the only opening left is phase 0.75 of the LIVE
        -- bar (`CanTypeNow` requires that when u184 == u181 + 1). That instant
        -- is a real clock time - the 75 % mark of the live bar - so sleep
        -- straight to it instead of polling frames. When the live bar is the
        -- target itself that mark IS `hit`, which is exactly the case that used
        -- to overshoot by a frame; when the live bar is the previous one the
        -- mark is a full bar earlier and there is plenty of room.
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

    -- A prefix left over from an earlier bar would have the next keys appended
    -- to it, so clear through the mode's own API instead of poking upvalue 7.
    if S.fsVal(1) ~= true and tostring(S.fsVal(7) or "") ~= "" then
        pcall(mode.ClearSequence, mode)
        task.wait(0.03)
    end

    -- The last bar of a session is a "finish" row; its candidates only exist
    -- after the mode builds them, so ask the mode to build them first.
    local finished = S.fsVal(6) == true
    if not finished and S.fsVal(5) == true and tostring(S.fsVal(7) or "") == "" then
        pcall(mode.ActivateFinish, mode, S.fsVal(4) or bar)
        task.wait()
        finished = S.fsVal(6) == true
    end

    local rows = nil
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

    -- Dictation is synchronous. InputController.HandleInputBegan fires
    -- DirectionPressed immediately, so the mode's OnInput has already appended
    -- the key by the time the call returns -- no frame has to pass. That matters
    -- because on the bars whose gate only opens AT the hit (phase 0.75), a
    -- task.wait(0.03) per key turned a 10-key row into a 240 ms late Space and a
    -- guaranteed BAD. Typing the whole row in one frame costs well under 1 ms.
    --
    -- The dataset row is only trustworthy for the FIRST key: the mode builds its
    -- own filtered candidate list on that first press (u161 = upvalue 16) and
    -- only accepts rows from it. So seed from the dataset, then follow the live
    -- list, reading u160 after every synchronous press to confirm it landed.
    local typed = tostring(S.fsVal(7) or "")
    local target = nil
    local guard = 0

    while S.fsVal(1) ~= true and guard < 80 do
        guard = guard + 1
        local list = S.fsVal(16)
        if type(list) == "table" and #list > 0 then
            local live = list[S.fsPickIdx(list)]
            if live and live.Keys then target = tostring(live.Keys) end
        end
        if not target then
            -- No live list yet (finish rows keep theirs in upvalue 10): fall back
            -- to the dataset row, which is right whenever the list is missing.
            local seed = rows[S.fsPickIdx(rows)]
            if seed and seed.Keys then target = tostring(seed.Keys) end
        end
        if not target or #typed >= #target then break end

        local kc = FS_KEY[target:sub(#typed + 1, #typed + 1)]
        if not kc then break end
        S.pressKey(kc)
        local now = tostring(S.fsVal(7) or "")
        if now == typed then
            -- The press did not land even though input is synchronous. One
            -- retry; if that fails the gate changed under us, so stop instead of
            -- spraying extra keys into whatever bar is live now.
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
    -- deliberate non-press: the row is complete but the game's window expires.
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

-- Called from the pump. Plans the NEXT bar while the current one is live: the
-- gate for N+1 opens in the last quarter of bar N, which is exactly where the
-- worker above waits. Planning the current bar at its start misses that window
-- and half the bars stay empty.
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

    local ph = nil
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

    local hook
    hook = function(self, arrows, bar)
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
        -- OneTwo has an adapter with only OnInput and no arrow idmap, so it
        -- cannot be identified by the methods the other families expose. Match
        -- on the mode name instead: every OneTwo mode ends in "OneTwoPartyMode".
        local modeName = tostring(Controller.currentMode or "")
        local isOneTwo = modeName:find("OneTwo") ~= nil
        local isBeatRush = modeName:find("BeatRush") ~= nil
        local isFreestyle = modeName:find("Freestyle") ~= nil
        -- Touch exposes an adapter with OnInput but NO arrow idmap: its upvalue 7
        -- is DanceGameConfig, not a keycode table. Left unguarded it would take
        -- the classic branch on truthiness alone, so it is matched by name AND
        -- by the FrameInputGate the handler actually uses.
        local isTouch = modeName:find("Touch") ~= nil
            and S.touchCtx() ~= nil
        S.touchActive = isTouch
        -- Bubble is identified by NAME plus the presence of BubbleUI.
        -- BubbleUI itself is useless as a discriminator: UI.Modules.General is
        -- a shared module table that every mode carries, so a classic mode
        -- reports type(BubbleUI) == "table" too. Checking the object alone made
        -- S.bubbleActive stay true after a Bubble match, which left the pump
        -- firing bubble judges against a classic mode every frame.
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
        -- Groove carries no OnInput and no ApplyRating: its chart lives in an
        -- upvalue of BuildChart and its press path is the registry adapter's
        -- OnLanePressed. Match on name only - the chart is built a frame or two
        -- after the mode goes live, so a chart probe here would fail on the one
        -- pass that matters.
        local isGroove = modeName:find("Groove") ~= nil
        S.grooveActive = isGroove
        if isGroove then any = true end
        -- Freestyle has no arrow idmap and no mode-level OnInput: the handler is
        -- the adapter's. Requiring the adapter keeps a classic mode from being
        -- mistaken for Freestyle (both expose a .UI table).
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

------------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------------
local function fmt(n)
    if type(n) ~= "number" then return tostring(n) end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function say(msg, kind)
    -- S.notify already prints. Calling print here as well double-logged every
    -- action in the console.
    if S.notify then
        pcall(S.notify, msg, kind or "info")
    else
        print("[nsmw] " .. tostring(msg))
    end
end

------------------------------------------------------------------------
-- MATCH CONTROL
-- RoomClient keeps two internal flags (entering / leaving). Both stay stuck
-- after a match ends, which makes Create return false forever. Clearing them
-- before asking the server again is what makes this reproducible.
------------------------------------------------------------------------
local function runEnterFn()
    local ok, fn = pcall(debug.getupvalue, RoomClient.Create, 1)
    if ok and type(fn) == "function" then return fn end
    return nil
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
    return nil
end

function S.findSong(query)
    local db = SongUtils and SongUtils.DATABASE
    if not db or not query or query == "" then return nil end
    local low = tostring(query):lower()
    for _, v in pairs(db) do
        local name = tostring(v.Name or v.Title or ""):lower()
        if name:find(low, 1, true) then return v end
    end
    return nil
end

-- Song choice: an explicit query wins, otherwise pick at random and never
-- repeat the previous pick. The old version returned the first value from
-- pairs(), which is stable for a given table, so every match was the same song.
-- Some songs ship with audio that no longer loads - moderated, removed from the
-- library, or region-blocked. This does NOT fail loudly: StartGame simply waits
-- for the track to report IsLoaded, never sees it, and leaves the lobby without
-- an error. The symptom is "the match refuses to start", so the cause has to be
-- ruled out before anything else. Every candidate is therefore probed once and
-- a dead one is remembered for the session; a warm cache makes this free.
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
    if not ok then S.deadSongs = (S.deadSongs or 0) + 1 end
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

    -- Only mention this once per song, not once per match: the fallback happens
    -- silently otherwise and "I picked Rolling star, why did another song play"
    -- is a confusing thing to have to debug.
    if wanted and not S.songSkipWarned then
        S.songSkipWarned = true
        S.lastSongDead = tostring(wanted.Name or wanted.ID)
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

    -- Walk the shuffled pool until one's audio actually loads. Probing is capped
    -- so a library full of dead assets cannot stall the caller; the last one is
    -- returned regardless and its failure surfaces as a normal start timeout.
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

-- Create a room and attach to it, without starting a match. Kept separate from
-- startMatch so the mode can be chosen while sitting in the lobby.
function S.enterRoom()
    if RoomClient.InRoom() then return true end
    clearRoomWedge()
    -- RoomClient.Create is the supported entry point; the ad-hoc
    -- RoomAction:InvokeServer("Create", {...}) shape gets RATE_LIMITED and
    -- leaves the client's enter guards stuck.
    local created, err = false, nil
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

-- SetGameMode is only honoured by the server while sitting in the lobby of a
-- room. Two traps: StopGame alone leaves isGameEnding set, which silently
-- swallows the request; and LeaveMatch while already in the lobby drops the
-- room entirely. So tear down only a live match, and re-enter the room if the
-- teardown did drop it.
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

------------------------------------------------------------------------
-- UI
--
-- ImGui (depthso / depso, MIT). Verified against the library source and a
-- live probe, because three of its behaviours are not what the docs imply:
--
--   1. EVERY callback is invoked as Callback(ObjectClass, Value) — the widget
--      comes first. A callback written as function(v) receives the widget
--      table, so `S.enabled = v` would store a table and every toggle would
--      silently stop working.
--   2. Labels have no SetLabel/SetText. The library only defines SetLabel for
--      widgets that own a child named "Label" (checkbox, input, combo). For a
--      plain Label the text is the instance property, so updates assign .Text.
--   3. Callbacks also fire while the widget is being CONSTRUCTED (checkboxes
--      call SetTicked(value, true) and combos call SetValue(Selected)). Without
--      a guard, building the Grade Lock toggle would fire applyLock() and the
--      Grade combo would emit a "now PERFECT" toast on every reload. BUILDING
--      suppresses side effects until the whole window exists; the visual state
--      still comes from each widget's Value/Selected.
--
-- Values continue to live in the same S table, so nothing under the UI layer
-- changed in this port.
------------------------------------------------------------------------
local ImGuiURL = "https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua"
local ImGuiURLFallback = "https://github.com/RiseBlox/Depthso-Roblox-ImGui/raw/main/ImGui.lua"

-- The library is fetched, so it is the one part of this script that can fail
-- for a reason the script itself did not cause. The original repo
-- (depthso/Roblox-ImGUI) has already been deleted once, and a raw URL can still
-- return a 404 HTML page instead of Lua. Without this, that failure surfaces as
-- "loadstring: unable to parse" or as a script that silently does nothing.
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

-- Shared window shape and About layout. The loader normally sets this before
-- running a game file; a direct run fetches it once from the public repo.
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

-- One window per session. ImGui keeps every created ScreenGui and a Windows
-- registry, so a reload would otherwise leave the previous window floating on
-- top of the new one. Removing the tracked window covers the normal case; the
-- PlayerGui sweep also catches one left behind by a build whose state was
-- already wiped.
if S.mainWindow then pcall(function() S.mainWindow:Remove() end) end
if S.hudWindow then pcall(function() S.hudWindow:Remove() end) end
if G.Window and G.Window ~= S.mainWindow then pcall(function() G.Window:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end
pcall(function()
    local pg = LP:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
end)

local BUILDING = true

-- Wrap a callback so it receives the value (not the widget) and does nothing
-- while the window is still being assembled.
local function on(fn)
    return function(_, v)
        if BUILDING then return end
        if v == nil then return end
        fn(v)
    end
end

S.notify = function(text, kind)
    print(string.format("[nsmw] %s", tostring(text)))
    -- ImGui has no toast system, so the HUD header flashes instead of a second
    -- GUI being spawned over the game.
    if S.flashHud then pcall(S.flashHud, kind) end
end

local Window, Layout = UI.window(ImGui, {
    game = "Dance Now!",
    width = 680,
    height = 560,
})
G.Window = Window
-- Handles are mirrored onto S as well. getgenv() is not guaranteed to be the
-- same table later in the session, so anything that runs on a timer must not
-- reach the window through G alone.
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

S.fitBodyScroll = UI.tabs(Window, {
    { name = "Engine",  tab = T.Main },
    { name = "Grade",   tab = T.Lock },
    { name = "Ratings", tab = T.Map },
    { name = "Input",   tab = T.Auto },
    { name = "Score",   tab = T.Score },
    { name = "Info",    tab = T.Info },
    { name = "About",   tab = T.About },
}, Layout)

-- `open` defaults to true so the primary group of each tab is visible on load.
-- Secondary groups pass false and stay collapsed: with seven tabs and a dozen
-- sections, leaving every one expanded turned each tab into a long scroll.
local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

-- A label whose text is replaced periodically.
--
-- ImGui applies Config.Label by looking for a CHILD named "Label", so on a
-- plain Label (which is itself the TextLabel) that lookup misses and the text
-- stays as the prefab placeholder. Assigning .Text is the supported path, and
-- it is what all label updates go through.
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

-- Widget handles are kept so state can be driven and inspected from the console
-- (S.ui.enabled:SetTicked(false)), and so a future settings save can read them.
S.ui = S.ui or {}
local function chk(parent, key, cfg)
    -- The library fires a checkbox callback once during construction; the
    -- BUILDING guard is what stops that from toggling live state on load.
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
-- Activated, which only a real click fires), so the callback itself is kept
-- here. That makes every button testable from the console and lets a future
-- keybind invoke it.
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

------------------------------------------------------------------------
-- TAB: ENGINE
------------------------------------------------------------------------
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

-- Persisted like every other toggle. The HUD is safe to leave hidden across a
-- reload because the main panel is forced visible and still carries this
-- checkbox, so the script never looks dead.
S.hudVisible = S.hudVisible ~= false
-- Defaults are normalised before the widgets are built so a stale value left in
-- a persistent state table (an older build wrote here) cannot desync the
-- checkbox from the key handler.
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
    -- its Config.Value immediately, and a nil value leaves the prefab's built-in
    -- placeholder letter showing instead of the real key.
    S.hudKey = S.hudKey or Enum.KeyCode.H
    S.windowKey = S.windowKey or Enum.KeyCode.U

    local function refresh()
        hudKeyText(string.format(
            "Ctrl+%s hides the HUD   ·   Ctrl+%s hides this window",
            S.hudKey.Name, S.windowKey.Name))
    end

    -- The Keybind widget only records the key; the actual toggle lives in the
    -- global InputBegan handler so it keeps working with the window closed.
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

-- Last-resort escape hatch. If a window ever ends up the wrong size, off
-- screen, collapsed or hidden, this puts it back without reloading the script.
btn(e4, "resetLayout", {
    Text = "Reset Layout",
    Callback = function()
        S.resetLayout()
        say("layout reset", "success")
    end,
})

------------------------------------------------------------------------
-- TAB: GRADE LOCK
------------------------------------------------------------------------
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

------------------------------------------------------------------------
-- TAB: RATINGS
------------------------------------------------------------------------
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

------------------------------------------------------------------------
-- TAB: INPUT
------------------------------------------------------------------------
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

-- Beat Rush's finish rush is a key-mash, not a note row. These two sit under
-- Arrows because they are input automation, not verdict manipulation.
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

-- Random Grades. Sits next to Humanize because it is the same idea done
-- properly: Humanize jitters the press by about a millisecond, which never
-- crosses a window, so it cannot change a verdict. This one draws the target
-- grade from a weighted pool and aims inside that grade's window, so the game
-- itself produces the mixture and nothing is rewritten at the scorer.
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

-- Live distribution, so the mixture can be checked without waiting for the
-- end-of-song screen. Counts come from S.aimGrade, i.e. what was ASKED for;
-- the game may still grade one tier either way at the window edges.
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

-- Freestyle shows three candidate rows per bar and any one of them completes
-- the bar, so the pick is a real choice rather than a detail. Default is
-- Shortest: fewer keys to type means fewer chances for the game's frame gate to
-- swallow one mid-sequence.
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

------------------------------------------------------------------------
-- TAB: SCORE
------------------------------------------------------------------------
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

-- The EXP/COIN bonus numbers are the game's own MultiplierGui, not a hub
-- feature: party membership, club tier, VIP and the active event feed them.
-- LevelUtils.GetMultipliers is the exact call that GUI makes.
--
-- Deliberately a button, not a live label. Reading it from the UI thread works,
-- but the same call from a background task.spawn fails in this executor with
-- "cannot access 'Instance' (lacking capability Plugin)" and the label then
-- sits on its placeholder forever. A one-shot read cannot go stale silently.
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

------------------------------------------------------------------------
-- TAB: INFO
------------------------------------------------------------------------
T.Info:Separator({ Text = "HOW IT WORKS" })
textLabel(T.Info, "Tap a topic to expand.")

-- Each paragraph is its own collapsed section. Nine of them stacked open made
-- this tab a wall of text; as collapsibles the whole guide fits on one screen
-- and the topic you want is one click away.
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

------------------------------------------------------------------------
-- TAB: ABOUT
------------------------------------------------------------------------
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

------------------------------------------------------------------------
-- HUD
--
-- The badge is a real ImGui window, not a hand-built ScreenGui. It is created
-- with no title bar, no tab bar and no resize grip, so it reads as a small
-- panel, and the library handles dragging, theming and its own ScreenGui.
--
-- It has its own toggle for two reasons:
--   * it must be hideable independently of the main window, and
--   * it is a separate window, so hiding the panel with Ctrl+U never hides the
--     badge and vice versa.
--
-- It must stay in ImGui.Windows. ContainerClass reads that registry by frame
-- with no nil check; unregistering the badge makes every later widget creation
-- throw "attempt to index nil with 'NoGradientAll'". SetWindowProps therefore
-- does reach the HUD - that is unavoidable - but nothing in this script calls
-- it, and the badge is driven through S.hudWindow directly.
------------------------------------------------------------------------
if S.hudWindow then pcall(function() S.hudWindow:Remove() end) end
if S.hudGui then pcall(function() S.hudGui:Destroy() end) end

-- Note: CreateWindow ignores Size/Position in the config table entirely. It
-- clones the prefab and only touches the frame through SetSize/SetPosition,
-- so both are applied explicitly below. AutoSize keeps the badge exactly as
-- tall as its text instead of leaving the prefab's default rectangle.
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
-- The HUD cannot be removed from ImGui.Windows: ContainerClass indexes that
-- table by frame with no nil check, so unregistering the badge makes every
-- widget created afterwards throw "attempt to index nil with 'NoGradientAll'".
-- It stays registered; S.hudWindow is the handle used to hide it.

local hudTab = S.hudWindow:CreateTab({ Name = "hud", Visible = true })

local hudTitle = hudTab:Label({})
local hudBody = hudTab:Label({})

S.hudWindow:SetSize(UDim2.fromOffset(340, 118))
S.hudWindow:SetPosition(UDim2.fromOffset(16, 96))

-- The HUD has NoCollapse, so SetOpen is never reachable from the UI - but the
-- library's Toggle button still exists and any saved state could reopen it
-- collapsed. Keeping its size pinned means a collapse can never leave the badge
-- as 21 px of hidden window.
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

-- The panel is always forced visible: it is the recovery anchor, and a
-- persisted false would make a healthy reload look like a dead script. The HUD
-- keeps its own state - leaving it hidden with Ctrl+H now survives a reload,
-- which is what the checkbox claims to do.
S.hudVisible = S.hudVisible ~= false
S.windowVisible = true

function S.setHudVisible(v)
    -- SetTicked always replays the widget callback, and that callback calls
    -- back into here. Without the guard, syncing the checkbox to a hide from
    -- the keybind would recurse until the stack blows.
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

-- The main window is an ImGui window too, so it hides the same way the HUD does.
-- Ctrl+H toggles the HUD only; Ctrl+U toggles the panel, so a hidden panel can
-- always be brought back without re-executing the script.
S.windowVisible = true
function S.setWindowVisible(v)
    S.windowVisible = v and true or false
    local win = S.mainWindow or G.Window
    if win then
        pcall(function()
            -- A window left collapsed by an older build is still "visible" but
            -- only 21 px tall, which reads as an unclickable GUI. Re-opening it
            -- is enough to restore the body, and SetOpen now has the correct
            -- saved size to restore to.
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

-- Puts both windows back to a known-good state: visible, expanded, on screen,
-- at a sane size. Deliberately clamps into the viewport instead of using a
-- fixed position, so it still works after the user resizes the game window.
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

-- ImGui has no notifications, so confirmation feedback is a short colour pulse
-- on the HUD title. Guarded by a token so overlapping calls cannot leave the
-- title stuck on an old colour.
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

-- One updater for the badge body. Heartbeat is used rather than a 0.5 s loop
-- so the bar counter never visibly lags behind the music. The string is only
-- written when it actually changes: every .Text assignment forces the label to
-- re-run AutomaticSize, and at 60 Hz that is pure waste on a 5-line panel.
S.hudConn = S.hudConn or nil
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
    -- Only add the Freestyle row when it is live. An always-present empty line
    -- kept the badge one row taller than its content for the whole session.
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

------------------------------------------------------------------------
-- GLOBAL KEYS
--
-- Ctrl+H hides the HUD from anywhere, including in a match, so it does not
-- require the main window to be open. The keybind is also exposed as an ImGui
-- Keybind widget on the Engine tab, which rebinds this same value.
------------------------------------------------------------------------
S.hudKey = S.hudKey or Enum.KeyCode.H
S.hudNeedsCtrl = S.hudNeedsCtrl ~= false
S.windowKey = S.windowKey or Enum.KeyCode.U
S.layoutKey = S.layoutKey or Enum.KeyCode.J
S.hudKeyConn = S.hudKeyConn or nil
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
------------------------------------------------------------------------
-- WATCHDOG
------------------------------------------------------------------------
if S.watchdog then pcall(task.cancel, S.watchdog) end
S.watchdog = task.spawn(function()
    local lastState = nil
    while true do
        task.wait(0.6)
        if not S.isOwner() then return end

        -- The pump can die from an internal error; the heartbeat restarts it.
        S.ensurePump()
        S.ensureMashPump()

        -- Hooks can be lost without a state change (a getgenv() wipe drops the
        -- registry, an outside script re-requires the UI table). Re-assert them
        -- every tick instead of only on the Playing transition; both install
        -- functions are idempotent and cheap.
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
                S.verdicts = {}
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
        -- and with it a new judge map, so the scanner has to be re-pointed and
        -- the bubble mode flag refreshed. The name check matters: see rehook.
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

------------------------------------------------------------------------
-- BOOT
------------------------------------------------------------------------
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

-- A pinned label set left behind by an earlier session is the one failure that
-- looks like "the bot ignores every setting": random grades roll, the aim is
-- correct, and the scorer still reports the same grade. It has just been
-- cleared above, so tell the user rather than silently changing their config.
if S.labelsStale then
    say("stale grade lock cleared (was " .. S.labelsStale .. ")", "warning")
    S.labelsStale = nil
end

return "NSMW v5 READY"
