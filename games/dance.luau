-- NSMW · Dance Now!
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

local LP = Players.LocalPlayer
local EV = ReplicatedStorage:WaitForChild("DanceGameEvents")
local SYSTEM = ReplicatedStorage:WaitForChild("DanceGameSystem")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Controller = require(SYSTEM.DanceGameController)
local RoomClient = require(SYSTEM.RoomClient)
local DanceUtils = require(Shared.DanceUtils)
local SongUtils = require(Shared.SongUtils)

local G = getgenv()

G.COLD = G.COLD or {}
local S = G.COLD
G.NSMW = S

local sessionT = os.clock()
local SESSION = tostring(sessionT) .. "_" .. tostring(math.random(1, 1e9))
S.session = SESSION
G.__coldSession = SESSION
G.__coldT = sessionT

function S.isOwner()
    if S.session ~= SESSION then
        return false
    end
    if G.COLD ~= S or G.__coldSession ~= SESSION then
        local newer = G.__coldT
        if type(newer) == "number" and newer > sessionT then
            return false
        end
        G.COLD = S
        G.__coldSession = SESSION
        G.__coldT = sessionT
    end
    return true
end

S.enabled = S.enabled ~= false
S.mapEnabled = S.mapEnabled ~= false
S.selective = S.selective == true
S.gradeLock = S.gradeLock == true
S.lockGrade = S.lockGrade or "PERFECT"
S.autoKeys = S.autoKeys == true
S.autoSpace = S.autoSpace ~= false

S.autoMash = S.autoMash ~= false
S.mashOneKey = S.mashOneKey ~= false
S.humanize = S.humanize ~= false
S.gapMs = S.gapMs or 55
S.labels = S.labels or {}
S.targetGrade = S.targetGrade or "INSANE"
S.spaceJitter = S.spaceJitter or 0.0015
S.bias = S.bias or 0

S.songQuery = S.songQuery or "Rolling star"
S.biasSamples = S.biasSamples or {}
S.calibrated = S.calibrated == true
S.stats = S.stats or { forced = 0, bars = 0, keys = 0, locked = 0, peak = 0, notes = 0 }
S.history = S.history or {}

local LABELS = { "INSANE", "PERFECT", "GREAT", "COOL", "BAD", "MISS" }
local RANK = { MISS = 0, BAD = 1, COOL = 2, GREAT = 3, PERFECT = 4, INSANE = 5 }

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
        for _, l in ipairs(LABELS) do
            S.labels[l] = l
        end
        S.mapEnabled = false
        S.selective = false
    end
end

S.randomGrades = S.randomGrades == true
S.humanLook = S.humanLook or "Mostly Perfect"
S.rollCount = S.rollCount or {}

S.GRADE_PRESETS = {
    ["Mostly Perfect"] = { INSANE = 4, PERFECT = 84, GREAT = 10, COOL = 2 },
    ["Perfect + Great"] = { INSANE = 2, PERFECT = 65, GREAT = 28, COOL = 5 },
    ["Casual"] = { PERFECT = 55, GREAT = 30, COOL = 15 },
    ["Clumsy"] = { PERFECT = 35, GREAT = 40, COOL = 25 },
}

S.PRESET_NAMES = { "Mostly Perfect", "Perfect + Great", "Casual", "Clumsy" }

S.gradeWeights = S.GRADE_PRESETS[S.humanLook] or S.GRADE_PRESETS["Mostly Perfect"]

S.GRADE_SPREAD = {
    INSANE = { 0.000, 0.002 },
    PERFECT = { 0.003, 0.011 },
    GREAT = { 0.028, 0.046 },
    COOL = { 0.075, 0.120 },
    BAD = { 0.165, 0.200 },
    MISS = { 0.300, 0.340 },
}

S.GRADE_SPREAD_BUBBLE = {
    PERFECT = { 0.005, 0.030 },
    GREAT = { 0.095, 0.125 },
    COOL = { 0.155, 0.185 },
    BAD = { 0.220, 0.270 },
    MISS = { 0.320, 0.380 },
}
S.GRADE_SPREAD_BUBBLE_HARD = {
    PERFECT = { 0.004, 0.018 },
    GREAT = { 0.043, 0.048 },
    COOL = { 0.050, 0.060 },
    BAD = { 0.090, 0.130 },
    MISS = { 0.210, 0.280 },
}

function S.rollOffset(grade, spread)
    spread = spread or S.GRADE_SPREAD
    local band = spread[grade]
    if not band then
        return 0
    end
    return band[1] + math.random() * (band[2] - band[1])
end

function S.rollGrade()
    local w = S.gradeWeights or S.GRADE_PRESETS["Mostly Perfect"]
    local total = 0
    for _, g in ipairs(LABELS) do
        total = total + (w[g] or 0)
    end
    if total <= 0 then
        return S.targetGrade or "PERFECT"
    end
    local r = math.random() * total
    for _, g in ipairs(LABELS) do
        local v = w[g] or 0
        if v > 0 then
            r = r - v
            if r <= 0 then
                return g
            end
        end
    end
    return S.targetGrade or "PERFECT"
end

function S.aimGrade()
    if S.gradeLock and S.lockGrade then
        return S.lockGrade
    end
    if S.randomGrades then
        local g = S.rollGrade()
        S.lastRoll = g
        S.rollCount[g] = (S.rollCount[g] or 0) + 1
        return g
    end
    return S.targetGrade
end

function S.mapRewrites()
    if S.randomGrades and not S.gradeLock then
        return false
    end
    if not S.mapEnabled then
        return false
    end
    for _, l in ipairs(LABELS) do
        if (S.labels[l] or l) ~= l then
            return true
        end
    end
    return false
end

function S.warnIfMapRewrites()
    if S.gradeLock then
        if S.notify then
            S.notify("grade lock is on — it overrides random grades", "warning")
        end
        return false
    end
    return true
end

local KEYS = {
    Up = Enum.KeyCode.KeypadEight,
    Down = Enum.KeyCode.KeypadTwo,
    Left = Enum.KeyCode.KeypadFour,
    Right = Enum.KeyCode.KeypadSix,
    UpLeft = Enum.KeyCode.KeypadSeven,
    UpRight = Enum.KeyCode.KeypadNine,
    DownLeft = Enum.KeyCode.KeypadOne,
    DownRight = Enum.KeyCode.KeypadThree,
}

local OPP = {
    Up = "Down",
    Down = "Up",
    Left = "Right",
    Right = "Left",
    UpLeft = "DownRight",
    DownRight = "UpLeft",
    UpRight = "DownLeft",
    DownLeft = "UpRight",
}
local gradeName =
    { [0] = "NONE", [1] = "PERFECT", [2] = "COOL", [3] = "BAD", [4] = "MISS", [5] = "GREAT", [6] = "INSANE" }

for _, l in ipairs(LABELS) do
    if S.labels[l] == nil then
        S.labels[l] = l
    end
end

S.offsets = S.offsets
    or {
        INSANE = 0.003,
        PERFECT = 0.013,
        GREAT = 0.038,
        COOL = 0.100,
        BAD = 0.200,
        MISS = 0.400,
    }

if not S.origWeight then
    S.origWeight = DanceUtils.ApplyCoordinationWeight
end

DanceUtils.ApplyCoordinationWeight = function(label, seed, a3, a4)
    local src = tostring(label)
    if not S.enabled then
        return S.origWeight(label, seed, a3, a4)
    end

    local target = src

    if S.mapEnabled and not (S.randomGrades and not S.gradeLock) then
        target = S.labels[src] or src
    end

    if S.selective then
        local rs, rt = RANK[src] or 9, RANK[target] or 9
        if rt <= rs then
            target = src
        end
    end

    S.stats.forced = S.stats.forced + 1
    S.lastIn = src
    S.lastOut = target
    if src ~= target then
        S.history[#S.history + 1] = src .. ">" .. target
        if #S.history > 12 then
            table.remove(S.history, 1)
        end
    end

    return S.origWeight(target, seed, a3, a4)
end

local function disconnectListeners()
    for _, c in ipairs(S.conns or {}) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    if S.mashRelay then
        S.mashRelay:Disconnect()
        S.mashRelay, S.mashRelayIC = nil, nil
    end
end
disconnectListeners()
S.myScore, S.myRating = S.myScore or 0, S.myRating or 0

table.insert(
    S.conns,
    EV.LiveScore.OnClientEvent:Connect(function(buf)
        if typeof(buf) ~= "buffer" or buffer.len(buf) < 12 then
            return
        end
        for i = 0, buffer.len(buf) // 12 - 1 do
            local off = i * 12
            if math.abs(buffer.readf64(buf, off) - LP.UserId) < 1 then
                local sc = buffer.readu32(buf, off + 8)
                S.myScore = sc
                if sc > S.stats.peak then
                    S.stats.peak = sc
                end
            end
        end
    end)
)

table.insert(
    S.conns,
    EV.LiveRating.OnClientEvent:Connect(function(buf)
        if typeof(buf) ~= "buffer" or buffer.len(buf) < 11 then
            return
        end
        for i = 0, buffer.len(buf) // 11 - 1 do
            local off = i * 11
            if math.abs(buffer.readf64(buf, off) - LP.UserId) < 1 then
                local code = buffer.readu8(buf, off + 8) % 64
                S.myRating = code
                S.lastWire = gradeName[code] or tostring(code)
                S.stats.bars = S.stats.bars + 1
            end
        end
    end)
)

function S.getMode()
    local ok, m = pcall(debug.getupvalue, Controller.ProcessBar, 5)
    if ok and type(m) == "table" and m.UI then
        if S.mode ~= m then
            S.mode = m

            S.ratingFn = nil
            S.ratingMode = nil
            S.adapter, S.idmap = nil, nil
        end
        return m
    end
    if S.mode and type(S.mode) == "table" and S.mode.UI then
        return S.mode
    end
    return nil
end

local function getAdapter()
    local mode = S.getMode()
    if not mode then
        return nil, nil, nil
    end
    local hdi = filtergc("function", { Name = "handleDirectionInput" }, true)
    if not hdi then
        return nil, nil, nil
    end
    local ok, ups = pcall(debug.getupvalues, hdi)
    if not ok then
        return nil, nil, nil
    end
    local reg = ups[3]
    if type(reg) ~= "table" then
        return nil, nil, nil
    end
    local ad = reg[mode]
    if type(ad) ~= "table" then
        return nil, nil, nil
    end
    local idmap = nil
    if type(ad.OnInput) == "function" then
        local ok2, ou = pcall(debug.getupvalues, ad.OnInput)
        if ok2 then
            idmap = ou[8]
        end
    end
    S.adapter, S.idmap = ad, idmap
    return ad, idmap, mode
end

function S.getIC()
    if S.ic and S.ic.IsEnabled ~= nil then
        return S.ic
    end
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
    if not ic or not ic.IsEnabled then
        return false
    end
    local ok = pcall(function()
        ic:HandleInputBegan({ KeyCode = kc, UserInputType = Enum.UserInputType.Keyboard })
    end)
    if ok then
        S.stats.keys = S.stats.keys + 1
    end
    return ok
end

function S.findRealRating(mode)
    local fn = mode.ApplyRating
    local seen = {}
    for _ = 1, 64 do
        if type(fn) ~= "function" or seen[fn] then
            return nil
        end
        seen[fn] = true
        if debug.info(fn, "s") ~= "" then
            return fn
        end
        local nextFn
        for u = 1, 16 do
            local ok, v = pcall(debug.getupvalue, fn, u)
            if not ok then
                break
            end
            if type(v) == "function" then
                nextFn = v
                break
            end
        end
        if not nextFn then
            return nil
        end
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
    if type(real) ~= "function" then
        return 0
    end

    local stripped = 0
    local guard = 0
    while mode.ApplyRating ~= real and guard < 64 do
        mode.ApplyRating = real
        stripped = stripped + 1
        guard = guard + 1
    end
    return stripped
end

function S.hookDepth()
    local mode = S.getMode()
    if not mode or type(mode.ApplyRating) ~= "function" then
        return 0
    end
    local real = mode.__coldOriginal or S.findRealRating(mode)
    if type(real) ~= "function" then
        return 0
    end
    local n, fn, seen = 0, mode.ApplyRating, {}
    for _ = 1, 64 do
        if fn == real then
            return n
        end
        if seen[fn] then
            return -1
        end
        seen[fn] = true
        n = n + 1
        local nextFn
        for u = 1, 16 do
            local ok, v = pcall(debug.getupvalue, fn, u)
            if not ok then
                break
            end
            if type(v) == "function" then
                nextFn = v
                break
            end
        end
        if not nextFn then
            return n
        end
        fn = nextFn
    end
    return n
end

function S.installRatingHook()
    local mode = S.getMode()
    if not mode or type(mode.ApplyRating) ~= "function" then
        return false
    end
    if not S.isOwner() then
        return false
    end

    local stripped = S.unwrapRating(mode)
    if stripped > 0 then
        S.lastUnwrap = stripped
    end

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

        local bar = args[1]
        local offset = args[4]

        if type(offset) == "number" then
            S.calibrateFrom(offset)
            S.lastActualOffset = offset
            S.lastActualBar = bar
        end

        S.lastJudged = tostring(rating)
        S.lastJudgedBar = bar

        S.verdicts = S.verdicts or {}
        S.verdicts[bar] = tostring(rating)

        if S.enabled and S.gradeLock and S.lockGrade then
            S.stats.locked = S.stats.locked + 1
            S.lastLockFrom = tostring(rating)
            local pass = {}
            for i = 1, 11 do
                pass[i] = args[i]
            end
            pass[7] = S.lockGrade
            return orig(self, S.lockGrade, table.unpack(pass, 1, 11))
        end

        return orig(self, rating, table.unpack(args, 1, 11))
    end

    S.ratingFn = fn
    mode.ApplyRating = fn
    return true
end

S.applyLock = function()
    if not S.gradeLock or not S.lockGrade then
        return false
    end
    for _, l in ipairs(LABELS) do
        S.labels[l] = S.lockGrade
    end
    S.mapEnabled = true
    S.selective = false
    return true
end

S.releaseLock = function()
    for _, l in ipairs(LABELS) do
        S.labels[l] = l
    end
    S.mapEnabled = false
    S.selective = false
    return true
end

S.CALIBRATION_SAMPLES = 5
S.BIAS_LIMIT = 0.09

S.calibrateFrom = function(actualOffset)
    if type(actualOffset) ~= "number" then
        return
    end
    if actualOffset < -0.5 or actualOffset > 0.5 then
        return
    end
    S.lastJudgeErr = actualOffset
end

S.resetCalibration = function()
    S.bias = 0
    S.biasSamples = {}
    S.biasSeen = 0
    S.calibrated = false
end

S.waitUntil = function(t)
    local dt = t - workspace:GetServerTimeNow()
    while dt > 0.045 do
        task.wait(dt - 0.035)
        dt = t - workspace:GetServerTimeNow()
    end
    while dt > 0.004 do
        task.wait()
        dt = t - workspace:GetServerTimeNow()
        if dt <= 0 then
            return
        end
    end
    while workspace:GetServerTimeNow() < t do
    end
end

S.waitLoose = function(t)
    while true do
        local dt = t - workspace:GetServerTimeNow()
        if dt <= 0 then
            return
        end
        if dt > 0.04 then
            task.wait(dt - 0.03)
        else
            task.wait()
        end
    end
end

S.waitAudible = function(t)
    local c = Controller
    local guard = os.clock() + 3

    while os.clock() < guard do
        local aud = c and c.audibleServerTime
        local now = workspace:GetServerTimeNow()
        if type(aud) ~= "number" or aud <= 0 then
            S.waitUntil(t + 0.06)
            return
        end
        local lag = now - aud
        if lag < -0.3 or lag > 0.6 then
            S.waitUntil(t + 0.06)
            return
        end
        local dt = (t + lag) - now
        if dt <= 0.012 then
            break
        end
        task.wait(dt - 0.006)
    end

    while os.clock() < guard do
        local aud = c and c.audibleServerTime
        if type(aud) ~= "number" or aud <= 0 then
            return
        end
        if aud >= t - 0.008 then
            return
        end
        task.wait()
    end
end

S.jitter = function()
    if not S.humanize then
        return 0
    end
    return (math.random() - 0.5) * 0.004
end

S.planBar = function(arrows, bar)
    local dur = Controller.currentBarDuration or 2
    local gst = Controller.GameStartTime
    if #arrows == 0 then
        return
    end

    local idmap = S.idmap
    if not idmap then
        local _, m = getAdapter()
        idmap = m or S.idmap
    end

    local plan = {}
    for i = 1, #arrows do
        local e = arrows[i]
        local dir = (idmap and idmap[e.id]) or e.dir
        if e.isReverse then
            dir = OPP[dir] or dir
        end
        local kc = KEYS[dir]
        if kc then
            plan[#plan + 1] = kc
        end
    end
    if #plan == 0 then
        return
    end

    local hit
    if gst and dur then
        hit = gst + (bar - 1) * dur + dur * 0.75
    else
        hit = workspace:GetServerTimeNow() + dur * 0.7
    end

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
            if S.session ~= sess then
                return
            end
            S.pressKey(kc)
        end)
    end

    if S.autoSpace then
        local grade = S.aimGrade()

        if grade == "MISS" then
            return
        end

        local offset = S.offsets[grade] or 0.002

        if S.randomGrades then
            offset = S.rollOffset(grade)
        end
        if S.spaceJitter then
            offset = offset + (math.random() - 0.5) * S.spaceJitter
        end
        offset = math.max(0, offset)
        local target = hit
        task.spawn(function()
            while workspace:GetServerTimeNow() < hit - 0.12 do
                local ch = Controller.currentBarHitTime
                if type(ch) == "number" and ch > 0 and math.abs(ch - hit) < 0.25 then
                    target = ch
                    break
                end
                if Controller.liveBarIndex and Controller.liveBarIndex > bar then
                    break
                end
                task.wait()
            end
            S.waitAudible(target + offset)
            if S.session ~= sess then
                return
            end
            S.pressKey(Enum.KeyCode.Space)
        end)
    end
end

local beatupKeys = {
    BeatUpLeftUp = Enum.KeyCode.KeypadSeven,
    BeatUpLeft = Enum.KeyCode.KeypadFour,
    BeatUpDownLeft = Enum.KeyCode.KeypadOne,
    BeatUpRightUp = Enum.KeyCode.KeypadNine,
    BeatUpRight = Enum.KeyCode.KeypadSix,
    BeatUpDownRight = Enum.KeyCode.KeypadThree,
    BeatUpSpace = Enum.KeyCode.Space,
}

local beatupAim = {
    INSANE = 0.001,
    PERFECT = 0.012,
    GREAT = 0.055,
    COOL = 0.090,
    BAD = 0.110,
    MISS = 0.200,
}

S.noteQueue = S.noteQueue or {}

function S.queuePress(at, kc)
    local q = S.noteQueue

    while #q >= 96 do
        table.remove(q, 1)
    end
    local n = #q + 1
    q[n] = { at = at, key = kc }
    return n
end

function S.startNotePump()
    S.pumpToken = (S.pumpToken or 0) + 1
    local token = S.pumpToken
    S.pumpRunning = true
    S.pumpBeat = os.clock()

    task.spawn(function()
        while S.pumpToken == token do
            S.pumpBeat = os.clock()
            local ok, err = pcall(function()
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
                    pcall(S.releaseBubbleSliders)
                end
                if S.enabled and S.autoKeys and S.touchActive then
                    pcall(S.scanTouch)
                end

                if S.enabled and S.autoKeys and tostring(Controller.currentMode or ""):find("Groove", 1, true) then
                    pcall(S.scanGroove)
                end

                local q = S.noteQueue
                if #q == 0 then
                    task.wait(0.01)
                    return
                end
                table.sort(q, function(a, b)
                    return a.at < b.at
                end)

                local item = q[1]
                local wait = item.at - workspace:GetServerTimeNow()
                if wait > 0.08 then
                    task.wait(math.min(wait - 0.05, 0.05))
                elseif wait > -0.17 then
                    table.remove(q, 1)
                    if wait > 0 then
                        S.waitUntil(item.at)
                    end
                    if S.enabled and S.autoKeys then
                        S.pressKey(item.key)
                    end
                else
                    table.remove(q, 1)
                end
            end)
            if not ok then
                S.pumpErr = tostring(err)
            end
        end
    end)
end

function S.ensurePump()
    local age = os.clock() - (S.pumpBeat or 0)
    if not S.pumpRunning or age > 1.5 then
        S.startNotePump()
    end
end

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

                    S.pressKey(S.mashSide == 0 and Enum.KeyCode.LeftControl or Enum.KeyCode.RightControl)
                end
            end)
            if not ok then
                S.mashErr = tostring(err)
            end
            task.wait(S.mashOn and 0.025 or 0.15)
        end
    end)
end

function S.ensureMashPump()
    local age = os.clock() - (S.mashBeat or 0)
    if not S.mashBeat or age > 1.5 then
        S.startMashPump()
    end
end

function S.installMashRelay()
    local ic = S.getIC()
    if not ic then
        return false
    end
    if S.mashRelayIC == ic and S.mashRelay then
        return true
    end
    if S.mashRelay then
        pcall(function()
            S.mashRelay:Disconnect()
        end)
    end
    S.mashRelayIC = ic
    S.mashRelay = ic.DirectionPressed:Connect(function(dir)
        if S.mashRelayBusy then
            return
        end
        if not S.mashOneKey or S.mashOn then
            return
        end
        if not (S.beatRushActive and ic.BeatRushMashActive) then
            return
        end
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
    local kc = beatupKeys[laneId]
    if not kc or type(targetTime) ~= "number" then
        return
    end

    local grade = S.aimGrade()

    if grade == "MISS" then
        return
    end
    local aim = beatupAim[grade] or beatupAim.PERFECT
    if S.humanize then
        aim = aim + (math.random() - 0.5) * math.min(aim, 0.002)
    end
    aim = math.max(0, aim)

    local correction = S.calibrated and S.bias or 0
    S.queuePress(targetTime + aim - correction, kc)
end

function S.installBeatUpHook()
    local ok, BU = pcall(function()
        return require(ReplicatedStorage.DanceGameSystem.UI.BeatUpUI)
    end)
    if not ok or type(BU) ~= "table" or type(BU.SpawnNote) ~= "function" then
        return false
    end
    if not S.isOwner() then
        return false
    end

    local reg = BU.__coldSpawnReg
    if BU.SpawnNote == S.beatUpFn and type(S.beatUpFn) == "function" then
        return true
    end
    if type(reg) == "table" then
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

local onetwoKeys = {
    Yeah = Enum.KeyCode.Z,
    Go = Enum.KeyCode.X,
    Up = Enum.KeyCode.KeypadEight,
    Down = Enum.KeyCode.KeypadTwo,
    Left = Enum.KeyCode.KeypadFour,
    Right = Enum.KeyCode.KeypadSix,
    UpLeft = Enum.KeyCode.KeypadSeven,
    UpRight = Enum.KeyCode.KeypadNine,
    DownLeft = Enum.KeyCode.KeypadOne,
    DownRight = Enum.KeyCode.KeypadThree,
}

local noteAim = {
    INSANE = 0.001,
    PERFECT = 0.008,
    GREAT = 0.062,
    COOL = 0.100,
    BAD = 0.160,
    MISS = 0.280,
}

function S.onetwoQueues()
    local mode = S.getMode()
    if not mode then
        return nil
    end

    local onInput = nil
    local ad = S.adapter
    if type(ad) == "table" and type(ad.OnInput) == "function" then
        onInput = ad.OnInput
    end
    if not onInput and type(mode.OnInput) == "function" then
        onInput = mode.OnInput
    end
    if not onInput then
        return nil
    end

    local ok, ups = pcall(debug.getupvalues, onInput)
    if not ok then
        return nil
    end
    local player, cursor = ups[4], ups[3]
    if type(player) ~= "table" then
        return nil
    end

    local npc = nil
    if type(mode.Update) == "function" then
        local ok2, uups = pcall(debug.getupvalues, mode.Update)
        if ok2 then
            npc = uups[12]
        end
    end

    return player, npc, cursor
end

function S.scanOneTwo()
    local player, _, cursor = S.onetwoQueues()
    if not player then
        return
    end
    cursor = tonumber(cursor) or 1

    local now = workspace:GetServerTimeNow()

    local correction = S.oneTwoBias or 0
    local audible = Controller.audibleServerTime
    if type(audible) == "number" then
        local delta = audible - now

        if delta > -0.5 and delta < 0.5 then
            correction = correction + delta
        end
    end
    local seen = S.oneTwoSeen
    if not seen then
        seen = {}
        S.oneTwoSeen = seen
    end

    for i = cursor, #player do
        local e = player[i]
        if type(e) == "table" and not e.hit and type(e.targetTime) == "number" then
            local kc = onetwoKeys[e.dir]
            local t = e.targetTime
            if kc and t - now < 0.9 and t - now > -0.20 then
                local id = string.format("%d|%s|%.3f", i, tostring(e.dir), t)
                if not seen[id] then
                    seen[id] = true
                    S.stats.notes = (S.stats.notes or 0) + 1
                    local grade = S.aimGrade()

                    if grade ~= "MISS" then
                        local aim = noteAim[grade] or noteAim.PERFECT
                        local jitter = 0
                        if S.humanize then
                            jitter = (math.random() - 0.5) * 0.002
                        end
                        S.queuePress(t + aim + jitter - correction, kc)
                    end
                end
            end
            break
        end
    end
end

local beatrushAim = {
    INSANE = 0.001,
    PERFECT = 0.006,
    GREAT = 0.030,
    COOL = 0.070,
    BAD = 0.180,
}

function S.beatRushBar()
    local mode = S.getMode()
    if not mode then
        return nil
    end

    local function isBar(v)
        return type(v) == "table"
            and type(v.Judge) == "table"
            and type(v.Notes) == "table"
            and type(v.Bar) == "number"
            and type(v.Judge._barStart) == "number"
    end

    local ok, v = pcall(debug.getupvalue, mode.Reset, 9)
    if ok and isBar(v) then
        return v
    end

    for _, name in ipairs({ "ProcessBar", "OnBeat", "OnInput" }) do
        local fn = mode[name]
        if type(fn) == "function" then
            local ok2, ups = pcall(debug.getupvalues, fn)
            if ok2 then
                for i = 1, #ups do
                    if isBar(ups[i]) then
                        return ups[i]
                    end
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
                        if isBar(ups[i]) then
                            return ups[i]
                        end
                    end
                end
            end
        end
    end
    return nil
end

function S.scanBeatRush()
    local rec = S.beatRushBar()
    if not rec then
        return
    end
    local J = rec.Judge
    local now = workspace:GetServerTimeNow()

    local correction = S.oneTwoBias or 0
    local sync = Controller.audioSyncOffset
    if type(sync) == "number" and sync > -0.5 and sync < 0.5 then
        correction = correction + sync
    end

    local seen = S.beatRushSeen
    if not seen then
        seen = {}
        S.beatRushSeen = seen
    end

    local podDirs = {}
    for i = 1, #rec.Notes do
        local n = rec.Notes[i]
        if type(n) == "table" and type(n.Dir) == "string" and n.Pod then
            local list = podDirs[n.Pod]
            if not list then
                list = {}
                podDirs[n.Pod] = list
            end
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

                local aim = beatrushAim[grade] or beatrushAim.PERFECT
                local jitter = 0
                if S.humanize then
                    jitter = (math.random() - 0.5) * 0.002
                end
                local when = at + aim + jitter - correction

                if grade == "MISS" then
                elseif isSpace then
                    S.queuePress(when, Enum.KeyCode.Space)
                else
                    local dirs = podDirs[p] or {}

                    for k = 1, size do
                        local dir = dirs[k] or dirs[1]
                        local kc = beatupKeys[dir] or KEYS[dir]
                        if kc then
                            S.queuePress(when + (k - 1) * 0.022, kc)
                        end
                    end
                end
            end
        end
    end
end

S.TOUCH_AIM = {
    INSANE = 0.005,
    PERFECT = 0.040,
    GREAT = 0.110,
    COOL = 0.170,

    BAD = 0.210,
}

function S.touchCtx()
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnInput) ~= "function" then
        return nil
    end

    local ctx = S.touchC
    if ctx and ctx.fn == ad.OnInput then
        return ctx
    end

    local ok, ups = pcall(debug.getupvalues, ad.OnInput)
    if not ok or type(ups) ~= "table" then
        return nil
    end

    local laneOf, notes, gate = ups[3], ups[4], ups[5]
    if type(laneOf) ~= "table" or type(notes) ~= "table" or type(gate) ~= "table" then
        return nil
    end
    if type(gate.Push) ~= "function" then
        return nil
    end

    if not (tostring(gate.name or ""):find("Touch")) then
        return nil
    end

    ctx = {
        fn = ad.OnInput,
        obj = ad.OnInput,
        laneOf = laneOf,
        notes = notes,
        gate = gate,
        ringIdx = 1,
        downIdx = 2,
    }
    S.touchC = ctx
    return ctx
end

function S.touchHoldFlags()
    local ctx = S.touchCtx()
    if not ctx then
        return false
    end
    if ctx.flagsOn == ctx.fn then
        return true
    end
    local ok = pcall(debug.setupvalue, ctx.obj, ctx.downIdx, true)
    ctx.flagsOn = ok and ctx.fn or nil
    return ok
end

local holdLabels = { "PERFECT", "GREAT", "COOL", "BAD" }

function S.holdGradeFor(note, suffix)
    if S.gradeLock and S.lockGrade then
        local g = S.lockGrade

        if g == "MISS" or g == "INSANE" then
            g = "PERFECT"
        end
        return g
    end

    local t = type(note) == "table" and tonumber(note.targetTime)
    if not t then
        return nil
    end

    local key = string.format("%.3f|%s%s", t, tostring(note.id), suffix or "")
    local rolls = S.touchRoll
    local g = rolls[key]
    if g then
        return g
    end

    local w = S.gradeWeights or S.GRADE_PRESETS["Mostly Perfect"]
    local total = 0
    for _, name in ipairs(holdLabels) do
        total = total + (w[name] or 0)
    end
    if total <= 0 then
        g = "PERFECT"
    else
        local r = math.random() * total
        g = "BAD"
        for _, name in ipairs(holdLabels) do
            r = r - (w[name] or 0)
            if r <= 0 then
                g = name
                break
            end
        end
    end

    rolls[key] = g
    S.lastRoll = g
    S.rollCount[g] = (S.rollCount[g] or 0) + 1
    return g
end

function S.installHoldHook()
    local mode = S.getMode()
    if type(mode) ~= "table" or S.holdHookMode == mode then
        return
    end

    if mode._nsmwHoldOrig then
        if type(mode._nsmwHoldOrig.applyHit) == "function" then
            mode.applyHit = mode._nsmwHoldOrig.applyHit
        end
        if type(mode._nsmwHoldOrig.sendHoldTail) == "function" then
            mode._sendHoldTail = mode._nsmwHoldOrig.sendHoldTail
        end
        mode._nsmwHoldOrig = nil
    end

    if type(S.touchRoll) ~= "table" then
        S.touchRoll = {}
    end

    local origHit = mode.applyHit
    local origTail = mode._sendHoldTail

    if type(origHit) ~= "function" and type(origTail) ~= "function" then
        return
    end

    mode._nsmwHoldOrig = {
        applyHit = type(origHit) == "function" and origHit or nil,
        sendHoldTail = type(origTail) == "function" and origTail or nil,
    }

    if type(origHit) == "function" then
        mode.applyHit = function(self, note, rating, ...)
            if
                rating == "PERFECT"
                and (S.randomGrades or (S.gradeLock and S.lockGrade))
                and type(note) == "table"
                and note.tick
            then
                local g = S.holdGradeFor(note, "#tick")
                if g then
                    rating = g
                end
            end
            return origHit(self, note, rating, ...)
        end
    end

    if type(origTail) == "function" then
        mode._sendHoldTail = function(self, note, rating, ...)
            if
                rating == "PERFECT"
                and (S.randomGrades or (S.gradeLock and S.lockGrade))
                and type(note) == "table"
                and note.holdEnd
            then
                local g = S.holdGradeFor(note, "#tail")
                if g then
                    rating = g
                end
            end
            return origTail(self, note, rating, ...)
        end
    end

    S.holdHookMode = mode
end

function S.scanTouch()
    local stamp = tostring(S.session) .. "|" .. tostring(Controller.GameStartTime)
    if S.touchStamp ~= stamp then
        S.touchStamp = stamp
        S.touchSeen = {}
        S.touchRoll = {}
        S.touchC = nil
    end

    local ctx = S.touchCtx()
    if not ctx then
        return
    end
    local seen = S.touchSeen

    local rolls = S.touchRoll

    if S.autoKeys then
        pcall(S.touchHoldFlags)
    end
    if S.randomGrades or (S.gradeLock and S.lockGrade) then
        pcall(S.installHoldHook)
    end

    local now = workspace:GetServerTimeNow()

    local ready
    for dir, lane in pairs(ctx.laneOf) do
        local list = ctx.notes[lane]
        if type(list) == "table" and #list > 0 then
            local pick, nextT = nil, math.huge
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" and not e.isProcessed and not e.demo and type(e.targetTime) == "number" then
                    local t = e.targetTime
                    local key = string.format("%.3f|%s", t, tostring(e.id))
                    if not seen[key] then
                        local age = now - t
                        if age > 0.24 then
                            seen[key] = true
                        elseif age > -0.02 then
                            if not pick or t < pick.t then
                                pick = { lane = lane, t = t, e = e, key = key, dir = dir }
                            end
                        end
                    end
                end
            end

            if pick then
                for i = 1, #list do
                    local e = list[i]
                    if
                        type(e) == "table"
                        and not e.isProcessed
                        and not e.demo
                        and type(e.targetTime) == "number"
                        and e.targetTime > pick.t
                        and e.targetTime < nextT
                    then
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
                    seen[pick.key] = true
                else
                    local aim = S.TOUCH_AIM[grade] or S.TOUCH_AIM.PERFECT

                    local coolLate = 0.20
                    if aim > coolLate and nextT < math.huge then
                        local gap = nextT - pick.t
                        if gap > 0 and gap <= aim * 2 then
                            aim = math.min(aim, coolLate - 0.005)
                        end
                    end
                    if now - pick.t >= aim then
                        ready = ready or {}
                        ready[#ready + 1] = {
                            lane = pick.lane,
                            t = pick.t,
                            aim = aim,
                            key = pick.key,
                            dir = pick.dir,
                        }
                    end
                end
            end
        end
    end

    if not ready then
        return
    end
    table.sort(ready, function(a, b)
        return a.t < b.t
    end)

    if #ctx.gate.pending > 0 then
        return
    end
    local job = ready[1]
    seen[job.key] = true
    S.stats.notes = (S.stats.notes or 0) + 1
    local ok, err = pcall(function()
        ctx.gate:Push(job.lane, job.t + job.aim, { actionName = job.dir })
    end)
    if not ok then
        S.touchErr = tostring(err):sub(1, 60)
    end
end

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
        local o = math.min(0.20, (cL + bL) * 0.5)
        if gap and gap > 0 then
            o = math.min(o, gap * 0.45)
        end
        if o <= cL + 0.005 then
            return -(gE + (cE - gE) * 0.5)
        end
        return o
    end
    return 0
end

function S.grooveCtx()
    if tostring(Controller.currentMode or ""):find("Groove", 1, true) == nil then
        return nil
    end
    local mode = S.getMode()
    if type(mode) ~= "table" then
        return nil
    end
    if type(mode.BuildChart) ~= "function" or type(mode._now) ~= "function" then
        return nil
    end
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnLanePressed) ~= "function" then
        return nil
    end

    local ok, ups = pcall(debug.getupvalues, mode.BuildChart)
    if not ok or type(ups) ~= "table" then
        return nil
    end
    local chart, win
    for _, u in ipairs(ups) do
        if type(u) == "table" then
            if type(u.PerfectEarly) == "number" then
                win = u
            end
            local first = rawget(u, 1)
            if not chart and type(first) == "table" and first.lane ~= nil then
                chart = u
            end
        end
    end
    if not chart or #chart == 0 or not win then
        return nil
    end

    local ctx = S.grooveC
    if ctx and ctx.chart == chart and ctx.win == win and ctx.ad == ad then
        return ctx
    end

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
    if not ctx then
        return
    end
    if S.randomGrades or (S.gradeLock and S.lockGrade) then
        pcall(S.installHoldHook)
    end
    local ok, now = pcall(ctx.mode._now, ctx.mode)
    if not ok or type(now) ~= "number" then
        return
    end

    local pick, pickT
    for i = 1, #ctx.chart do
        local n = ctx.chart[i]
        local t = tonumber(n.targetTime)
        if t then
            if t - now > 1.5 then
                break
            end
            if not n.isProcessed and not n.demo and not ctx.skip[n] then
                if t + 0.30 >= now and (not pickT or t < pickT) then
                    pick, pickT = n, t
                end
            end
        end
    end
    if not pick then
        return
    end

    local grade = ctx.rolls[pick]
    if not grade then
        grade = S.aimGrade()
        ctx.rolls[pick] = grade
    end
    if grade == "MISS" then
        ctx.skip[pick] = true
        return
    end

    local target = pickT + S.grooveAimOffset(grade, ctx.win, ctx.gap[pick])
    local d = target - now
    if d > 0.02 then
        return
    end
    if d > 0 then
        local giveUp = os.clock() + d + 0.03
        repeat
            local ok2, n2 = pcall(ctx.mode._now, ctx.mode)
            if not ok2 or type(n2) ~= "number" then
                return
            end
            now = n2
        until now >= target or os.clock() > giveUp
    end

    S.stats.notes = (S.stats.notes or 0) + 1
    local okp, err = pcall(ctx.ad.OnLanePressed, ctx.mode, pick.lane)
    if not okp then
        S.grooveErr = tostring(err):sub(1, 60)
    end
end

function S.bubbleJudgeMap(mode)
    local ui = mode and mode.UI
    local mods = ui and ui.Modules
    local general = mods and mods.General
    local BUI = general and general.BubbleUI
    if type(BUI) ~= "table" or type(BUI.TryKeyboardHit) ~= "function" then
        return nil
    end

    local ok, ups = pcall(debug.getupvalues, BUI.TryKeyboardHit)
    if not ok or type(ups) ~= "table" then
        return nil
    end

    local map = ups[8]
    if type(map) == "table" then
        for k, v in pairs(map) do
            if typeof(k) ~= "Instance" or type(v) ~= "function" then
                map = nil
                break
            end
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
                    if typeof(k) ~= "Instance" or type(v) ~= "function" then
                        looksRight = false
                        break
                    end
                    looksRight = true
                end
                if looksRight then
                    map = cand
                    break
                end
            end
        end
    end

    if type(map) ~= "table" then
        return nil
    end
    return map, BUI
end

function S.scanBubble()
    local mode = S.getMode()
    if not mode then
        return
    end

    local map, BUI = S.bubbleJudgeMap(mode)
    if not map then
        return
    end

    S.bubbleHard = tostring(Controller.currentMode or ""):find("Hard", 1, true) ~= nil

    local seen = S.bubbleSeen
    if not seen then
        seen = {}
        S.bubbleSeen = seen
    end

    local now = workspace:GetServerTimeNow() + (Controller.audioSyncOffset or 0)

    local due
    for inst, judge in pairs(map) do
        if inst.Parent then
            local ok, _, target, slider, spent, _, id = pcall(BUI.GetInternalData, inst)
            if ok and type(target) == "number" and id ~= nil and not spent and not seen[id] then
                if now >= target then
                    due = due or {}
                    due[#due + 1] = {
                        inst = inst,
                        judge = judge,
                        at = target,
                        id = id,
                        slider = slider == true,
                    }
                end
            end
        end
    end

    if not due then
        return
    end
    table.sort(due, function(a, b)
        return a.at < b.at
    end)

    local spread
    if S.randomGrades then
        spread = S.bubbleHard and S.GRADE_SPREAD_BUBBLE_HARD or S.GRADE_SPREAD_BUBBLE
    end

    local minGap = 0.004
    local prevAt = -math.huge

    for _, item in ipairs(due) do
        seen[item.id] = true
        S.stats.notes = (S.stats.notes or 0) + 1
        local pos = item.inst.AbsolutePosition + item.inst.AbsoluteSize / 2
        if spread then
            local grade = S.aimGrade()

            if item.slider then
                grade = "PERFECT"
            end
            if spread[grade] == nil then
                grade = "PERFECT"
            end
            if grade ~= "MISS" then
                local at = workspace:GetServerTimeNow() + S.rollOffset(grade, spread)
                if at < prevAt + minGap then
                    at = prevAt + minGap
                end
                prevAt = at
                task.spawn(function()
                    S.waitUntil(at)
                    pcall(item.judge, item.inst, item.inst, pos)
                end)
            end
        else
            pcall(item.judge, item.inst, item.inst, pos)
        end
    end
end

function S.bubbleSliderCtx(mode)
    local RU = mode and mode.RenderUpdate
    if type(RU) ~= "function" then
        return nil
    end

    local ctx = S.bubbleCtx
    if ctx and ctx.mode == mode and ctx.update == RU then
        return ctx
    end

    local ok, ups = pcall(debug.getupvalues, RU)
    if not ok or type(ups) ~= "table" then
        return nil
    end

    local sliders
    for i = 1, #ups do
        local cand = ups[i]
        if type(cand) == "table" then
            local found = false
            for _, e in pairs(cand) do
                if
                    type(e) == "table"
                    and type(rawget(e, "evTimes")) == "table"
                    and type(rawget(e, "duration")) == "number"
                then
                    found = true
                    break
                end
            end
            if found then
                sliders = cand
                break
            end
        end
    end
    if not sliders then
        return nil
    end

    local smooth, hold
    for i = 1, #ups do
        local v = ups[i]
        if type(v) == "function" and not smooth then
            local okl, line = pcall(debug.info, v, "l")
            if okl and line == 302 then
                smooth = v
            end
        elseif type(v) == "table" and rawget(v, "Z") ~= nil and rawget(v, "X") ~= nil then
            hold = v
        end
    end
    if not smooth then
        return nil
    end

    local screenPos
    for i = 1, #ups do
        local v = ups[i]
        if type(v) == "function" then
            local okl, line = pcall(debug.info, v, "l")
            if okl and line == 511 then
                local oku, sub = pcall(debug.getupvalues, v)
                if oku and type(sub[1]) == "function" then
                    screenPos = sub[1]
                end
                break
            end
        end
    end
    if not screenPos then
        return nil
    end

    ctx = {
        mode = mode,
        update = RU,
        sliders = sliders,
        smooth = smooth,
        hold = hold,
        screenPos = screenPos,
        cursorIdx = 13,
        flagIdx = 7,
    }
    S.bubbleCtx = ctx
    return ctx
end

function S.updateBubbleSliders()
    local mode = S.getMode()
    if not mode then
        return
    end
    local ctx = S.bubbleSliderCtx(mode)
    if not ctx then
        return
    end

    local okNow, v24 = pcall(ctx.smooth, 1 / 60)
    if not okNow or type(v24) ~= "number" then
        v24 = workspace:GetServerTimeNow()
    end

    local BUI = mode.UI and mode.UI.Modules and mode.UI.Modules.General and mode.UI.Modules.General.BubbleUI
    if type(BUI) ~= "table" then
        return
    end
    local okLc, layout = pcall(BUI.GetLayoutCache)
    local okCc, canvas = pcall(BUI.GetCachedCanvasPos)
    if not okLc or not okCc then
        return
    end

    local PREARM = 0.08
    local best, bestEnd = nil, math.huge
    for _, e in pairs(ctx.sliders) do
        local note = rawget(e, "note")
        if type(note) == "table" then
            local dur = rawget(e, "duration") or 0
            local target = note.targetTime or 0
            local endsAt = target + dur
            local live = rawget(e, "headHit") or (v24 >= target - PREARM and v24 <= target + 0.15)
            if live and endsAt + 0.3 > v24 and endsAt < bestEnd then
                best, bestEnd = e, endsAt
            end
        end
    end

    if not best then
        if ctx.hold then
            ctx.hold.Z = false
        end
        return
    end

    local note = rawget(best, "note")
    local dur = rawget(best, "duration")
    if type(dur) ~= "number" or dur <= 0 then
        return
    end

    local progress = math.max(0, (v24 - (note.targetTime or 0)) / dur)
    local okPos, px, py = pcall(ctx.screenPos, best, progress, layout, canvas)
    if not okPos or type(px) ~= "number" or type(py) ~= "number" then
        return
    end

    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, true)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, Vector2.new(px, py))
    if ctx.hold then
        ctx.hold.Z = true
    end
    S.bubbleTracked = true
end

function S.releaseBubbleSliders()
    local ctx = S.bubbleCtx
    if not ctx then
        return
    end
    if ctx.hold then
        pcall(function()
            ctx.hold.Z = false
        end)
    end
    pcall(debug.setupvalue, ctx.update, ctx.flagIdx, false)
    pcall(debug.setupvalue, ctx.update, ctx.cursorIdx, nil)
    S.bubbleCtx = nil
    S.bubbleTracked = false
end

S.freestylePick = S.freestylePick or "Shortest"
S.FREESTYLE_PICKS = { "Shortest", "First", "Second", "Third", "Longest", "Random" }
S.fsChosen = S.fsChosen or "-"
S.fsBar = S.fsBar or {}

local fsKey = {
    ["1"] = Enum.KeyCode.KeypadOne,
    ["2"] = Enum.KeyCode.KeypadTwo,
    ["3"] = Enum.KeyCode.KeypadThree,
    ["4"] = Enum.KeyCode.KeypadFour,
    ["6"] = Enum.KeyCode.KeypadSix,
    ["7"] = Enum.KeyCode.KeypadSeven,
    ["8"] = Enum.KeyCode.KeypadEight,
    ["9"] = Enum.KeyCode.KeypadNine,
}

function S.fsVal(i)
    local ad = S.adapter
    if type(ad) ~= "table" or type(ad.OnInput) ~= "function" then
        return nil
    end
    local ok, v = pcall(debug.getupvalue, ad.OnInput, i)
    return ok and v or nil
end

function S.fsPickIdx(rows)
    local n = #rows
    if n <= 0 then
        return 0
    end
    local p = S.freestylePick
    if p == "First" then
        return 1
    end
    if p == "Second" then
        return math.min(2, n)
    end
    if p == "Third" then
        return math.min(3, n)
    end
    if p == "Random" then
        return math.random(n)
    end
    if p == "Longest" then
        local best, bi = -1, 1
        for i = 1, n do
            local len = #tostring(rows[i] and rows[i].Keys or "")
            if len > best then
                best, bi = len, i
            end
        end
        return bi
    end

    local best, bi = math.huge, 1
    for i = 1, n do
        local len = #tostring(rows[i] and rows[i].Keys or "")
        if len < best then
            best, bi = len, i
        end
    end
    return bi
end

function S.freestyleBar(bar, sess)
    local mode = S.getMode()
    if not mode then
        return
    end
    local dbg = S.fsDebug
    local function note(k)
        if dbg then
            dbg[bar] = k
        end
    end
    local dur = Controller.currentBarDuration
    local gst = Controller.GameStartTime
    if type(dur) ~= "number" or dur <= 0 or type(gst) ~= "number" then
        note("noclock")
        return
    end

    local hit = gst + (bar - 1) * dur + dur * 0.75
    local trace = { spawn = (workspace:GetServerTimeNow() - hit) * 1000 }
    if S.fsTrace then
        S.fsTrace[bar] = trace
    end
    local now0 = workspace:GetServerTimeNow()
    if hit - now0 < -0.05 then
        note("late")
        return
    end

    local hitsession = S.session
    local deadline = os.clock() + math.min(6, math.max(0.25, (hit - now0) + 0.45))
    local open = false
    while os.clock() < deadline do
        if S.session ~= sess then
            return
        end
        if S.fsVal(1) == true then
            open = true
            break
        end
        local okc, can = pcall(mode.CanTypeNow, mode)
        if okc and can then
            if S.fsVal(2) == true then
                open = true
                break
            end
            local okp, pre = pcall(mode.PretypesIntoPlay, mode)
            if okp and pre == true then
                open = true
                break
            end
        end

        local live = S.fsVal(4)
        local gate = S.fsVal(12)
        if
            type(live) == "number"
            and type(gate) == "number"
            and gate == live + 1
            and (live == bar or live == bar - 1)
        then
            local gateTime = gst + (live - 1) * dur + dur * 0.75
            S.waitAudible(gateTime - 0.002)
            if S.session ~= hitsession then
                return
            end
            open = true
            break
        end
        task.wait()
    end
    if not open then
        note("gate")
        return
    end
    trace.gate = (workspace:GetServerTimeNow() - hit) * 1000

    if S.fsVal(1) ~= true and tostring(S.fsVal(7) or "") ~= "" then
        pcall(mode.ClearSequence, mode)
        task.wait(0.03)
    end

    local finished = S.fsVal(6) == true
    if not finished and S.fsVal(5) == true and tostring(S.fsVal(7) or "") == "" then
        pcall(mode.ActivateFinish, mode, S.fsVal(4) or bar)
        task.wait()
        finished = S.fsVal(6) == true
    end

    local rows = nil
    if finished then
        local fr = S.fsVal(10)
        if type(fr) == "table" and #fr > 0 then
            rows = fr
        end
    end
    if not rows then
        local okl, lvl = pcall(mode.LevelForNextMove, mode)
        if okl and lvl then
            if not S.fsModules then
                local okd, FD = pcall(function()
                    return require(Shared.FreestyleDataset)
                end)
                local okg, CN = pcall(function()
                    return require(SYSTEM.DanceGameConfig)
                end)
                if okd and okg then
                    S.fsModules = { FD = FD, CN = CN }
                end
            end
            local mods = S.fsModules
            if mods then
                local ds = ((mods.CN.CLASSIC_SETTINGS or {})[Controller.currentMode] or {}).DataSet or "Normal"
                local okc, cand = pcall(mods.FD.FindCandidates, ds, lvl, "", 3, nil, S.fsVal(17))
                if okc and type(cand) == "table" and #cand > 0 then
                    rows = cand
                end
            end
        end
    end
    if not rows then
        note("norows")
        return
    end

    local typed = tostring(S.fsVal(7) or "")
    local target = nil
    local guard = 0

    while S.fsVal(1) ~= true and guard < 80 do
        guard = guard + 1
        local list = S.fsVal(16)
        if type(list) == "table" and #list > 0 then
            local live = list[S.fsPickIdx(list)]
            if live and live.Keys then
                target = tostring(live.Keys)
            end
        end
        if not target then
            local seed = rows[S.fsPickIdx(rows)]
            if seed and seed.Keys then
                target = tostring(seed.Keys)
            end
        end
        if not target or #typed >= #target then
            break
        end

        local kc = fsKey[target:sub(#typed + 1, #typed + 1)]
        if not kc then
            break
        end
        S.pressKey(kc)
        local now = tostring(S.fsVal(7) or "")
        if now == typed then
            S.pressKey(kc)
            now = tostring(S.fsVal(7) or "")
            if now == typed then
                break
            end
        end
        if #now < #typed then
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

    if not S.autoSpace then
        return
    end
    local grade = S.aimGrade()
    if grade == "MISS" then
        return
    end
    local offset = S.offsets[grade] or 0.002
    if S.randomGrades then
        offset = S.rollOffset(grade)
    end
    if S.humanize and S.spaceJitter then
        offset = offset + (math.random() - 0.5) * S.spaceJitter
    end
    offset = math.max(0, offset)
    S.waitAudible(hit + offset)
    if S.session ~= sess then
        return
    end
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

function S.scanFreestyle()
    if not S.freestyleActive then
        return
    end
    local live = S.fsVal(4)
    if type(live) ~= "number" or live <= 0 then
        return
    end

    if S.fsLive and live < S.fsLive then
        S.fsBar = {}
    end
    S.fsLive = live
    if S.fsVal(1) == true then
        return
    end

    local nextBar = live + 1
    if S.fsBar[nextBar] then
        return
    end

    local ph = nil
    local okp, p = pcall(Controller.GetPhaseAtBar, Controller, nextBar)
    if okp then
        ph = p
    end
    if not ph or (ph.Type ~= "Play" and ph.Type ~= "Finish") then
        return
    end

    local GB = S.fsVal(3)
    if type(GB) == "table" and GB.Active and type(GB.IsDemoBar) == "function" then
        local okd, demo = pcall(GB.IsDemoBar, nextBar)
        if okd and demo then
            return
        end
    end

    S.fsBar[nextBar] = true
    local sess = S.session
    task.spawn(function()
        pcall(S.freestyleBar, nextBar, sess)
    end)
end

function S.installRenderHook()
    local mode = S.getMode()
    if not mode or not mode.UI or type(mode.UI.RenderArrows) ~= "function" then
        return false
    end
    if not S.isOwner() then
        return false
    end

    if S.renderMode == mode and S.hookedFn and mode.UI.RenderArrows == S.hookedFn then
        return true
    end
    if mode.UI.RenderArrows == S.hookedFn then
        S.renderMode = mode
        return true
    end
    if S.renderMode and S.origRender and S.hookedFn and S.renderMode.UI.RenderArrows == S.hookedFn then
        pcall(function()
            S.renderMode.UI.RenderArrows = S.origRender
        end)
    end

    local orig = mode.UI.RenderArrows
    if orig == S.hookedFn then
        return true
    end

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
    if not S.isOwner() then
        return false
    end
    pcall(S.installMashRelay)
    for i = 1, attempts do
        S.adapter, S.idmap = nil, nil
        local ad, idmap = getAdapter()
        local any = false

        local modeName = tostring(Controller.currentMode or "")
        local isOneTwo = modeName:find("OneTwo") ~= nil
        local isBeatRush = modeName:find("BeatRush") ~= nil
        local isFreestyle = modeName:find("Freestyle") ~= nil

        local isTouch = modeName:find("Touch") ~= nil and S.touchCtx() ~= nil
        S.touchActive = isTouch

        local isBubble = false
        do
            local m = S.getMode()
            local BUI = m and m.UI and m.UI.Modules and m.UI.Modules.General and m.UI.Modules.General.BubbleUI
            isBubble = modeName:find("Bubble") ~= nil
                and type(BUI) == "table"
                and type(BUI.TryKeyboardHit) == "function"
            if isBubble and S.bubbleModeObj ~= m then
                S.bubbleModeObj = m
                S.bubbleSeen = {}
            end
        end
        S.bubbleActive = isBubble
        S.beatRushActive = isBeatRush

        local isGroove = modeName:find("Groove") ~= nil
        S.grooveActive = isGroove
        if isGroove then
            any = true
        end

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

        if S.installBeatUpHook() then
            any = true
        end
        if S.installRatingHook() then
            any = true
        end
        if any then
            return true
        end
        if i < attempts then
            task.wait(0.7)
        end
    end
    return false
end

local function fmt(n)
    if type(n) ~= "number" then
        return tostring(n)
    end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function say(msg, kind)
    if S.notify then
        pcall(S.notify, msg, kind or "info")
    else
        local out = "[nsmw/dance] " .. tostring(msg)
        if kind == "warning" or kind == "error" then
            warn(out)
        else
            print(out)
        end
    end
end

local function runEnterFn()
    local ok, fn = pcall(debug.getupvalue, RoomClient.Create, 1)
    if ok and type(fn) == "function" then
        return fn
    end
    return nil
end

local function clearRoomWedge()
    local fn = runEnterFn()
    if not fn then
        return false
    end
    pcall(debug.setupvalue, fn, 1, false)
    pcall(debug.setupvalue, fn, 2, false)
    return true
end

local function attachRoom(rid)
    local fn = runEnterFn()
    if not fn then
        return false
    end
    local _, er = pcall(debug.getupvalue, fn, 12)
    if type(er) ~= "function" then
        return false
    end
    local ok, r = pcall(function()
        return er(rid, nil)
    end)
    return ok and r == true
end

local function currentRoomId()
    local info = RoomClient.GetRoomInfo()
    if type(info) == "table" and info.RoomId then
        return info.RoomId
    end
    return nil
end

function S.findSong(query)
    local db = SongUtils and SongUtils.DATABASE
    if not db or not query or query == "" then
        return nil
    end
    local low = tostring(query):lower()
    for _, v in pairs(db) do
        local name = tostring(v.Name or v.Title or ""):lower()
        if name:find(low, 1, true) then
            return v
        end
    end
    return nil
end

local audioProbe, songLengths = {}, {}

function S.songAudioOk(song)
    local id = song and tostring(song.ID or "") or ""
    if id == "" then
        return false
    end

    local cached = audioProbe[id]
    if cached ~= nil then
        return cached
    end

    local snd = Instance.new("Sound")
    snd.SoundId = id
    snd.Volume = 0
    snd.Parent = SoundService
    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({ snd })
        end)
    end)
    local deadline = os.clock() + 2.5
    while not snd.IsLoaded and os.clock() < deadline do
        task.wait(0.05)
    end
    local ok = snd.IsLoaded == true and (snd.TimeLength or 0) > 0
    if ok then
        songLengths[id] = snd.TimeLength
    end
    snd:Destroy()

    audioProbe[id] = ok
    if not ok then
        S.deadSongs = (S.deadSongs or 0) + 1
    end
    return ok
end

function S.selectSong()
    local db = SongUtils and SongUtils.DATABASE
    if not db then
        return nil
    end

    local wanted = S.findSong(S.songQuery)
    if wanted and S.songAudioOk(wanted) then
        S.lastSongId = wanted.ID
        return wanted
    end

    if wanted and not S.songSkipWarned then
        S.songSkipWarned = true
        S.lastSongDead = tostring(wanted.Name or wanted.ID)
        if S.notify then
            S.notify(
                ("%s cannot play on this client (audio asset will not load) — using another song"):format(
                    tostring(wanted.Name or "song")
                ),
                "warning"
            )
        end
    end

    local pool = {}
    for _, v in pairs(db) do
        if v.ID and v.ID ~= S.lastSongId and audioProbe[v.ID] ~= false then
            pool[#pool + 1] = v
        end
    end
    if #pool == 0 then
        for _, v in pairs(db) do
            pool[#pool + 1] = v
        end
    end
    if #pool == 0 then
        return nil
    end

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

function S.enterRoom()
    if RoomClient.InRoom() then
        return true
    end
    clearRoomWedge()

    local created, err = false, nil
    for _ = 1, 4 do
        local ok, a, b = pcall(function()
            return RoomClient.Create((LP.DisplayName or "nsmw") .. "'s Room", nil, "Single")
        end)
        if ok then
            created, err = a, b
        else
            err = a
        end
        if created then
            break
        end
        task.wait(2.5)
    end
    if not created then
        return false, "create refused (" .. tostring(err) .. ")"
    end

    task.wait(1.2)
    local rid = currentRoomId()
    if not rid then
        return false, "no room id"
    end
    if not RoomClient.InRoom() then
        attachRoom(rid)
    end
    for _ = 1, 25 do
        task.wait(0.3)
        if RoomClient.InRoom() then
            break
        end
    end
    if not RoomClient.InRoom() then
        pcall(attachRoom, rid)
        for _ = 1, 10 do
            task.wait(0.3)
            if RoomClient.InRoom() then
                break
            end
        end
    end
    if not RoomClient.InRoom() then
        return false, "room did not attach"
    end
    task.wait(1.5)
    return true
end

function S.startMatch()
    if Controller.State == "Playing" then
        return true
    end

    if not RoomClient.InRoom() then
        local ok, err = S.enterRoom()
        if not ok then
            return false, err
        end
    end

    if Controller.amIHost ~= true then
        return false, "not host"
    end

    local song = S.selectSong()
    if not song then
        return false, "no song"
    end

    pcall(function()
        EV.UpdateSelectedSong:FireServer(song)
    end)
    task.wait(1.2)
    pcall(function()
        EV.StartGame:FireServer(song)
    end)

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

function S.setMode(modeId)
    if Controller.State == "Playing" then
        pcall(function()
            Controller.StopGame()
        end)
        pcall(function()
            RoomClient.LeaveMatch()
        end)
        task.wait(2.5)
    end
    if not RoomClient.InRoom() then
        local ok, err = S.enterRoom()
        if not ok then
            return false, err
        end
    end
    if Controller.currentMode == modeId then
        return true
    end
    pcall(function()
        EV.SetGameMode:FireServer(modeId)
    end)
    for _ = 1, 24 do
        task.wait(0.25)
        if Controller.currentMode == modeId then
            return true
        end
    end
    return false, "mode stayed " .. tostring(Controller.currentMode)
end

-- UI bootstrap (NSMW shared GUI and HUD)
local guiLib = G.NSMW_GUI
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
    warn("[nsmw/dance] ui/lib.luau unavailable; hub logic installed without window.")
    return "nsmw/dance: ui unavailable"
end
G.NSMW_GUI = guiLib

if S.mainWindow then
    pcall(function()
        if S.mainWindow.unload then
            S.mainWindow:unload()
        elseif S.mainWindow.Remove then
            S.mainWindow:Remove()
        end
    end)
end
if S.hudFrame then
    pcall(function()
        S.hudFrame:Destroy()
    end)
    S.hudFrame = nil
end
if S.hudConn then
    pcall(function()
        S.hudConn:Disconnect()
    end)
    S.hudConn = nil
end
if S.hudKeyConn then
    pcall(function()
        S.hudKeyConn:Disconnect()
    end)
    S.hudKeyConn = nil
end

local ui = guiLib.new({
    title = "NSMW  ·  Dance Now!",
    config_path = "NSMW_UI/dance_ui.json",
    on_unload = function()
        if S.session == SESSION and S.unload then
            S.unload()
        end
    end,
})
S.mainWindow = ui
S.ui = {}
S.hudVisible = S.hudVisible == true
local hud = ui:create_hud({ name = "DanceHUD", dock = "right", width = 254, height = 44, detail_height = 148 })
hud:set_visible(S.hudVisible)

S.notify = function(text, kind)
    local out = "[nsmw/dance] " .. tostring(text)
    if kind == "warning" or kind == "error" then
        warn(out)
    else
        print(out)
    end
    if ui and not ui._unloaded then
        ui:notify({ title = "Dance Now!", type = kind, text = tostring(text), duration = 2.2 })
    end
end

local function addToggle(group, key, title, default, cb, desc)
    local w = group:create_toggle({
        bind_id = key,
        title = title,
        description = desc,
        default = default == true,
        callback = cb,
    })
    if key then
        S.ui[key] = w
    end
    return w
end
local function addDrop(group, key, title, opts, default, cb)
    local w = group:create_dropdown(nil, { title = title, options = opts, default = default, callback = cb })
    if key then
        S.ui[key] = w
    end
    return w
end
local function addBtn(group, key, title, btnText, cb)
    S.ui["btn_" .. key] = cb
    return group:create_button(nil, { title = title, button_text = btnText, callback = cb })
end

local engineTab = ui:create_tab("Engine", "file:songs", "Main")
local gradeTab = ui:create_tab("Grade", "file:target", "Main")
local ratingsTab = ui:create_tab("Ratings", "file:flame", "Main")
local inputTab = ui:create_tab("Input", "file:key", "Main")
local scoreTab = ui:create_tab("Score", "file:chart", "Stats")
local infoTab = ui:create_tab("Info", "file:info", "Misc")

-- Engine tab
local gMaster = engineTab:create_group("Master", "left")
addToggle(gMaster, "enabled", "Enable NSMW", S.enabled, function(v)
    S.enabled = v
end)
addToggle(gMaster, "ratingMap", "Rating Map", S.mapEnabled, function(v)
    S.mapEnabled = v
end)
addToggle(gMaster, "selective", "Only Lift (never downgrade)", S.selective, function(v)
    S.selective = v
end)

local gMatch = engineTab:create_group("Match", "left")
addBtn(gMatch, "startMatch", "Create Room + Start", "Start", function()
    local ok, err = S.startMatch()
    say(ok and "match running" or tostring(err), ok and "success" or "warning")
end)
addBtn(gMatch, "rehook", "Re-hook Mode", "Rehook", function()
    local ok = S.rehook(6)
    say(ok and "mode re-hooked" or "adapter not live yet", ok and "success" or "warning")
end)

local gLive = engineTab:create_group("Live", "right")
local lblLive = gLive:create_label(nil, { title = "Status", text = "state -" })
addToggle(gLive, "hud", "Show Mini HUD", S.hudVisible, function(v)
    S.hudVisible = v
    hud:set_visible(v)
end, "Draggable compact overlay")

-- Grade tab
local gLock = gradeTab:create_group("Locked Grade", "left")
gLock:create_label(nil, {
    title = "How Grade Lock Works",
    text = "Rewrites the verdict at mode.ApplyRating so every grade becomes the picked one (Touch applies aim offset).",
})
addToggle(gLock, "gradeLock", "Grade Lock", S.gradeLock, function(v)
    S.gradeLock = v
    if v then
        S.applyLock()
    else
        S.releaseLock()
    end
end)
addDrop(gLock, "lockGrade", "Locked Grade", LABELS, S.lockGrade, function(v)
    S.lockGrade = v
    if S.gradeLock then
        S.applyLock()
    end
    say("every grade now " .. v, "success")
end)

local gJudged = gradeTab:create_group("Judge Telemetry", "right")
local lblLock = gJudged:create_label(nil, { title = "Judged", text = "judged -" })
addBtn(gJudged, "judgeWindows", "Read Judge Windows", "Read", function()
    local okM, CJ = pcall(require, Shared.ClassicJudge)
    if not okM then
        say("ClassicJudge unavailable", "error")
        return
    end
    local ok, win = pcall(CJ.Windows, 120, 0.016)
    if not ok or type(win) ~= "table" then
        say("Windows() failed", "error")
        return
    end
    local ks = {}
    for k, v in pairs(win) do
        ks[#ks + 1] = k .. " " .. string.format("%.3f", v) .. "s"
    end
    table.sort(ks)
    say(table.concat(ks, " | "), "success")
end)

-- Ratings tab
local gMap = ratingsTab:create_group("Per-Grade Redirect", "left")
local mapDrops = {}
for _, lbl in ipairs(LABELS) do
    mapDrops[lbl] = gMap:create_dropdown(nil, {
        title = lbl .. " ->",
        options = LABELS,
        default = S.labels[lbl],
        callback = function(v)
            S.labels[lbl] = v
        end,
    })
end

local gPres = ratingsTab:create_group("Presets", "right")
local function syncMapDrops()
    for _, l in ipairs(LABELS) do
        if mapDrops[l] then
            pcall(function()
                mapDrops[l]:set_value(S.labels[l], true)
            end)
        end
    end
end
local function setAllLabels(fn)
    for _, l in ipairs(LABELS) do
        S.labels[l] = fn(l)
    end
    syncMapDrops()
end
local function runPreset(fn, msg)
    if S.gradeLock then
        say("grade lock is on — turn it off to use presets", "warning")
        return
    end
    fn()
    syncMapDrops()
    say(msg, "success")
end
addBtn(gPres, "allInsane", "All INSANE", "Apply", function()
    setAllLabels(function()
        return "INSANE"
    end)
    S.mapEnabled, S.selective = true, false
    say("every grade now INSANE", "success")
end)
addBtn(gPres, "realPlay", "Real Play", "Apply", function()
    runPreset(function()
        setAllLabels(function(l)
            return l
        end)
        S.mapEnabled = false
    end, "grades untouched")
end)
addBtn(gPres, "looksSkilled", "Looks Skilled", "Apply", function()
    runPreset(function()
        S.mapEnabled, S.selective = true, false
        S.labels.MISS, S.labels.BAD, S.labels.COOL = "PERFECT", "PERFECT", "GREAT"
    end, "misses lifted, naturals kept")
end)
addBtn(gPres, "noInsane", "No Insane", "Apply", function()
    runPreset(function()
        S.mapEnabled, S.selective = true, false
        S.labels.INSANE = "PERFECT"
    end, "INSANE capped to PERFECT")
end)
addBtn(gPres, "capGreat", "Cap at GREAT", "Apply", function()
    runPreset(function()
        setAllLabels(function(l)
            return l == "MISS" and "MISS" or "GREAT"
        end)
        S.mapEnabled, S.selective = true, false
    end, "nothing above GREAT")
end)

-- Input tab
local gArrows = inputTab:create_group("Arrows & Verdicts", "left")
addToggle(gArrows, "autoKeys", "Auto Key", S.autoKeys, function(v)
    S.autoKeys = v
    if v then
        S.installRenderHook()
    end
end)
addToggle(gArrows, "autoSpace", "Auto Space", S.autoSpace, function(v)
    S.autoSpace = v
end)
addToggle(gArrows, "autoMash", "Auto Rush Mash", S.autoMash, function(v)
    S.autoMash = v
    S.mashBeat = nil
    say(v and "Beat Rush finish rush played for you" or "Beat Rush finish rush left to you", v and "success" or "info")
end)
addToggle(gArrows, "mashOneKey", "One-Ctrl Mash", S.mashOneKey, function(v)
    S.mashOneKey = v
    pcall(S.installMashRelay)
    say(v and "one Ctrl counts as both sides" or "mash sides kept separate", v and "success" or "info")
end)
addDrop(gArrows, "aimFor", "Aim For", LABELS, S.targetGrade, function(v)
    S.targetGrade = v
    say("Space now aims for " .. v, "success")
end)
addToggle(gArrows, "humanize", "Humanize", S.humanize, function(v)
    S.humanize = v
end)
addToggle(gArrows, "randomGrades", "Random Grades", S.randomGrades, function(v)
    S.randomGrades, S.rollCount = v, {}
    if v and not S.warnIfMapRewrites() then
        return
    end
    say(
        v and ("grades now random (" .. tostring(S.humanLook) .. ")") or "grades fixed again",
        v and "success" or "info"
    )
end)
addDrop(gArrows, "humanLook", "Human Look", S.PRESET_NAMES, S.humanLook, function(v)
    S.humanLook = v
    S.gradeWeights = S.GRADE_PRESETS[v] or S.GRADE_PRESETS["Mostly Perfect"]
    S.rollCount = {}
    if S.randomGrades then
        say("distribution: " .. v, "success")
    end
end)
gArrows:create_slider(nil, {
    title = "Arrow Gap",
    minimum = 30,
    maximum = 300,
    default = S.gapMs,
    rounding = true,
    suffix = " ms",
    callback = function(v)
        S.gapMs = math.clamp(v, 30, 300)
    end,
})
local lblRolls = gArrows:create_label(nil, { title = "Rolls", text = "rolls -   random grades off" })

local gFs = inputTab:create_group("Freestyle & Song", "right")
addDrop(gFs, "freestylePick", "Candidate Row", S.FREESTYLE_PICKS, S.freestylePick, function(v)
    S.freestylePick = v
    say("freestyle takes the " .. v:lower() .. " row", "success")
end)
local lblFs = gFs:create_label(nil, { title = "Freestyle", text = "chosen -" })
gFs:create_textbox(nil, {
    title = "Song Name",
    default = tostring(S.songQuery or ""),
    placeholder = "empty = random",
    callback = function(v)
        S.songQuery, S.songSkipWarned = tostring(v or ""), nil
    end,
})
addBtn(gFs, "rollingStar", "Rolling Star (YUI)", "Pick", function()
    S.songQuery, S.lastSongId, S.songSkipWarned = "Rolling star", nil, nil
    say("next song: Rolling star", "success")
end)
addBtn(gFs, "randomSong", "Random Song", "Clear", function()
    S.songQuery, S.lastSongId = "", nil
    say("next song: random", "success")
end)
local lblSong = gFs:create_label(nil, { title = "Now Playing", text = "-" })

local gTime = inputTab:create_group("Timing & Hooks", "right")
local lblBias = gTime:create_label(nil, { title = "Calibration", text = "calibrating" })
addBtn(gTime, "resetCal", "Reset Calibration", "Reset", function()
    S.resetCalibration()
    say("calibration reset — presses follow the audio playhead", "info")
end)
addBtn(gTime, "testSpace", "Test Space", "Test", function()
    local ok = S.pressKey(Enum.KeyCode.Space)
    say(ok and "Space accepted" or "dispatcher refused", ok and "success" or "error")
end)
addBtn(gTime, "resolveMode", "Resolve Mode", "Resolve", function()
    S.rehook(4)
    local n = 0
    if type(S.idmap) == "table" then
        for _ in pairs(S.idmap) do
            n += 1
        end
    end
    say(string.format("adapter=%s idmap=%d ratingHook=%s", tostring(S.adapter ~= nil), n, tostring(S.ratingFn ~= nil)))
end)
addBtn(gTime, "purgeHooks", "Purge Stale Hooks", "Purge", function()
    local mode = S.getMode()
    if not mode then
        say("no mode", "error")
        return
    end
    local n = S.unwrapRating(mode)
    S.ratingFn = nil
    S.installRatingHook()
    say("stripped " .. tostring(n) .. " layer(s), now " .. tostring(S.hookDepth()) .. " deep", "success")
end)
addBtn(gTime, "hookDepth", "Report Hook Depth", "Check", function()
    say("ApplyRating chain: " .. tostring(S.hookDepth()) .. " wrapper(s)", "info")
end)

-- Score tab
local gSess = scoreTab:create_group("Session", "left")
local lblSession = gSess:create_label(nil, { title = "Stats", text = "score -" })
local gProf = scoreTab:create_group("Profile & Bonuses", "right")
local lblProfile = gProf:create_label(nil, { title = "Player Data", text = "loading player data" })
addBtn(gProf, "readBonuses", "Read Game Bonuses", "Read", function()
    local okmod, LevelUtils = pcall(require, Shared.LevelUtils)
    if not okmod or type(LevelUtils) ~= "table" then
        say("LevelUtils unavailable", "error")
        return
    end
    local ok, xp, coin, detail = pcall(LevelUtils.GetMultipliers, LP)
    if not ok then
        say("GetMultipliers failed: " .. tostring(xp), "error")
        return
    end
    detail = type(detail) == "table" and detail or {}
    local function pct(v)
        return (type(v) == "number" and v > 1) and string.format("+%d%%", math.floor(v * 100 + 0.5)) or "none"
    end
    say(
        string.format(
            "EXP %s | COIN %s | club %s | VIP %s | party %s",
            pct(xp),
            pct(coin),
            tostring(detail.ClubTier or 0),
            detail.IsVIP and "yes" or "no",
            detail.PartyActive and "active" or "off"
        ),
        "success"
    )
    for _, boost in ipairs(detail.XpBoosts or {}) do
        print(
            string.format("[nsmw/dance] XP  %s +%d%%", tostring(boost.Name), math.floor((boost.Value or 0) * 100 + 0.5))
        )
    end
    for _, boost in ipairs(detail.CoinBoosts or {}) do
        print(
            string.format(
                "[nsmw/dance] COIN %s +%d%%",
                tostring(boost.Name),
                math.floor((boost.Value or 0) * 100 + 0.5)
            )
        )
    end
end)

-- Info tab
local gInfoL = infoTab:create_group("Mode Notes", "left")
gInfoL:create_label(nil, {
    title = "Supported Families",
    text = "Classic (4D/8D), One Two Party, Beat Up, Beat Rush (incl. Finish Rush), Bubble (incl. Medium/Hard sliders), Freestyle, Touch, and Groove.",
})
gInfoL:create_label(nil, {
    title = "Rating Map vs Lock",
    text = "Rating Map overrides DanceUtils.ApplyCoordinationWeight (all 42 modes). Grade Lock rewrites mode.ApplyRating earlier. INSANE (6) broadcasts as PERFECT publicly while paying INSANE score.",
})
local gInfoR = infoTab:create_group("Diagnostics", "right")
gInfoR:create_label(nil, {
    title = "Timing & Codes",
    text = "ClassicJudge: 7ms INSANE, 20ms PERFECT, 60ms GREAT, 160ms COOL, 250ms BAD. Codes: 1 PERFECT, 2 COOL, 3 BAD, 4 MISS, 5 GREAT, 6 INSANE.",
})
addBtn(gInfoR, "snapshot", "Match Snapshot", "Print", function()
    for _, l in ipairs({
        "state=" .. tostring(Controller.State),
        "mode=" .. tostring(Controller.currentMode),
        "bar=" .. tostring(Controller.liveBarIndex),
        "score=" .. tostring(S.myScore),
        "coins=" .. tostring(Controller.PlayerData and Controller.PlayerData.Coins),
        "forced=" .. tostring(S.stats.forced),
        "locked=" .. tostring(S.stats.locked),
        "keys=" .. tostring(S.stats.keys),
        "judgeErr=" .. string.format("%+.1fms", (S.lastJudgeErr or 0) * 1000),
    }) do
        print("[nsmw/dance] " .. l)
    end
    say("snapshot printed to console", "success")
end)

-- Settings & About tab
ui:create_settings({
    version = "v5",
    description = "Auto play, grade control and timing for Classic, One Two, Beat Up, Beat Rush, Bubble, Freestyle, Touch and Groove.",
    notes = "Piano and Karaoke are unsupported. No trade/gifting or account-state changes.",
})

local function buildDanceHud()
    local right = Enum.TextXAlignment.Right
    local head, detail = hud.head, hud.detail
    ui:inline_icon(head, "songs", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "Dance Now!", 35, 12, 96, 15, nil, true)
    local state = hud:label(head, "", 131, 12, 79, 13, right, true)
    local song = hud:label(detail, "", 14, 9, 132, 14, nil, true)
    local bar = hud:label(detail, "", 146, 9, 94, 12, right)
    local progress = hud:meter(detail, 14, 35, 226)
    hud:label(detail, "Score", 14, 46, 120, 12)
    local score = hud:label(detail, "", 14, 65, 120, 19, nil, true)
    local grade = hud:label(detail, "", 134, 46, 106, 14, right, true)
    local timing = hud:label(detail, "", 134, 65, 106, 13, right)
    local map = hud:label(detail, "", 14, 95, 109, 13)
    local lock = hud:label(detail, "", 123, 95, 117, 13, right)
    local arrows = hud:label(detail, "", 14, 117, 109, 13)
    local space = hud:label(detail, "", 123, 117, 117, 13, right)
    local function gradeText(value)
        local text = tostring(value or "--")
        return text:sub(1, 1) .. text:sub(2):lower()
    end
    return function()
        local data = Controller.CurrentSongData
        local index = tonumber(Controller.liveBarIndex) or 0
        local total = data and tonumber(data.TotalBars or data.BarCount)
        local seconds = data and songLengths[tostring(data.ID)]
        local barDuration = tonumber(Controller.currentBarDuration)
        local mode = S.freestyleActive and ("Freestyle · " .. tostring(S.fsChosen or "--"))
            or S.mashOn and "Rush"
            or tostring(Controller.currentMode or "")
        local title = data and (data.Name or data.Title or data.ID)
        song.Text = title and not S.freestyleActive and (tostring(title) .. (mode ~= "" and " · " .. mode or ""))
            or mode
        hud:status(state, tostring(Controller.State or "--"), Controller.State == "Playing" and "success" or nil)
        if total and total > 0 then
            bar.Text = string.format("Bar %d / %d", index, total)
            progress(index / total)
        else
            bar.Text = "Bar " .. index
            progress(seconds and barDuration and barDuration > 0 and index * barDuration / seconds or 0)
        end
        score.Text = fmt(S.myScore)
        local last = S.lastWire
        local good = last == "INSANE" or last == "PERFECT"
        local bad = last == "MISS" or last == "BAD"
        hud:status(grade, gradeText(last), good and "success" or bad and "error" or last and "warning" or nil)
        timing.Text = S.lastJudgeErr and string.format("%+.0f ms", S.lastJudgeErr * 1000) or "--"
        map.Text = "Map  ·  "
            .. (
                not S.mapEnabled and "Off"
                or S.randomGrades and not S.gradeLock and "Pass"
                or S.selective and "Lift"
                or "On"
            )
        lock.Text = "Lock  ·  " .. (S.gradeLock and gradeText(S.lockGrade) or "Off")
        arrows.Text = "Arrows  ·  " .. (S.autoKeys and "On" or "Off")
        space.Text = "Space  ·  "
            .. (
                not S.autoSpace and "Off"
                or S.randomGrades and ("Rand: " .. gradeText(S.lastRoll))
                or gradeText(S.targetGrade)
            )
    end
end
local updateHud = buildDanceHud()

-- Single consolidated UI & HUD refresh loop (replaces 8 separate while-true loops + Heartbeat HUD).
task.spawn(function()
    local tickN = 0
    while S.isOwner() and not ui._unloaded do
        task.wait(0.25)
        tickN += 1
        pcall(function()
            if S.hudVisible then
                updateHud()
            end
            if tickN % 2 == 0 then
                lblLive:set_text(
                    string.format(
                        "state %s | bar %s | mode %s\nscore %s | wire %s",
                        tostring(Controller.State),
                        tostring(Controller.liveBarIndex),
                        tostring(Controller.currentMode),
                        fmt(S.myScore),
                        tostring(S.lastWire or "-")
                    )
                )
                lblLock:set_text(
                    string.format(
                        "judged %s | lock %s | wire %s",
                        tostring(S.lastJudged or "-"),
                        tostring(S.gradeLock and S.lockGrade or "off"),
                        tostring(S.lastWire or "-")
                    )
                )
                local aud = Controller and Controller.audibleServerTime
                local lag = (type(aud) == "number" and aud > 0) and (workspace:GetServerTimeNow() - aud) or nil
                lblBias:set_text(
                    string.format(
                        "audio lag %s | err %s | judged %s",
                        lag and string.format("%+.1fms", lag * 1000) or "-",
                        S.lastJudgeErr and string.format("%+.1fms", S.lastJudgeErr * 1000) or "-",
                        tostring(S.lastJudged or "-")
                    )
                )
                lblSession:set_text(
                    string.format(
                        "score %s | peak %s\nforced %d | locked %d | bars %d | keys %d\nremap %s",
                        fmt(S.myScore),
                        fmt(S.stats.peak),
                        S.stats.forced,
                        S.stats.locked,
                        S.stats.bars,
                        S.stats.keys,
                        #S.history > 0 and (S.lastIn .. " -> " .. S.lastOut) or "-"
                    )
                )
            end
            if tickN % 3 == 0 then
                if S.randomGrades then
                    local parts, total = {}, 0
                    for _, g in ipairs(LABELS) do
                        local n = S.rollCount[g] or 0
                        total += n
                        if n > 0 then
                            parts[#parts + 1] = string.format("%s %d", g:sub(1, 4), n)
                        end
                    end
                    lblRolls:set_text(
                        string.format("rolls %d | %s", total, #parts > 0 and table.concat(parts, " · ") or "waiting")
                    )
                else
                    lblRolls:set_text("rolls -   random grades off")
                end
                lblFs:set_text("chosen " .. tostring(S.fsChosen or "-") .. (S.freestyleActive and " (live)" or ""))
            end
            if tickN % 4 == 0 then
                local d = Controller.CurrentSongData
                lblSong:set_text(d and tostring(d.Name or d.ID) or "-")
                local pd = Controller.PlayerData
                if pd then
                    lblProfile:set_text(
                        string.format(
                            "LV %s | XP %s | COINS %s\nTOTAL SCORE %s",
                            tostring(pd.Level),
                            fmt(pd.TotalXP or 0),
                            fmt(pd.Coins or 0),
                            fmt(pd.TotalScore or 0)
                        )
                    )
                end
            end
        end)
    end
end)

function S.unload()
    if S.session ~= SESSION or S._unloading then
        return
    end
    S._unloading = true
    S.session = nil
    S.pumpToken = (S.pumpToken or 0) + 1
    S.mashToken = (S.mashToken or 0) + 1
    S.pumpRunning, S.mashOn = false, false
    disconnectListeners()
    if S.watchdog then
        pcall(task.cancel, S.watchdog)
        S.watchdog = nil
    end
    if ui and not ui._unloaded then
        pcall(function()
            ui:unload()
        end)
    end
    S.mainWindow, S.ui = nil, {}
    S._unloading = nil
end

if S.watchdog then
    pcall(task.cancel, S.watchdog)
end
S.watchdog = task.spawn(function()
    local lastState = nil
    while S.isOwner() do
        task.wait(0.6)
        if not S.isOwner() then
            return
        end
        S.ensurePump()
        S.ensureMashPump()
        local okBu, bu = pcall(function()
            return require(ReplicatedStorage.DanceGameSystem.UI.BeatUpUI)
        end)
        local notesLost = okBu and bu and type(bu.SpawnNote) == "function" and bu.SpawnNote ~= S.beatUpFn
        local mode = S.getMode()
        local ratingLost = mode and mode.ApplyRating ~= S.ratingFn
        local stateChanged = Controller.State ~= lastState

        if stateChanged then
            lastState = Controller.State
            if lastState == "Playing" then
                S.barsSeen, S.noteSeen, S.oneTwoSeen, S.beatRushSeen, S.bubbleSeen, S.noteQueue, S.verdicts =
                    {}, {}, {}, {}, {}, {}, {}
                S.resetCalibration()
            else
                pcall(S.releaseBubbleSliders)
            end
        end

        if Controller.State == "Playing" and (stateChanged or notesLost or ratingLost) then
            if stateChanged then
                task.wait(0.5)
            end
            S.rehook(6)
        end

        if Controller.State == "Playing" and not S.bubbleActive then
            local modeName = tostring(Controller.currentMode or "")
            local m = S.getMode()
            local bui = m and m.UI and m.UI.Modules and m.UI.Modules.General and m.UI.Modules.General.BubbleUI
            if modeName:find("Bubble") ~= nil and type(bui) == "table" and type(bui.TryKeyboardHit) == "function" then
                S.bubbleActive, S.bubbleModeObj, S.bubbleSeen = true, m, {}
                S.rehook(1)
            end
        end
    end
end)

getAdapter()
S.installRenderHook()
S.installBeatUpHook()
S.installRatingHook()
S.startNotePump()
S.startMashPump()
S.installMashRelay()
S.applyLock()

say(
    string.format(
        "online — map %s | lock %s | arrows %s | notes %s",
        S.mapEnabled and "on" or "off",
        S.gradeLock and S.lockGrade or "off",
        S.autoKeys and "on" or "off",
        S.beatUpFn and "on" or "off"
    )
)

if S.labelsStale then
    say("stale grade lock cleared (was " .. S.labelsStale .. ")", "warning")
    S.labelsStale = nil
end

return { version = "dance-v5", unload = S.unload }
