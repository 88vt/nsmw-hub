-- Standalone check: luau games/gakuran.luau
local function normalizeMode(attr)
    if type(attr) ~= "string" then
        return nil
    end
    local lower = string.lower(attr)
    if lower == "guitar" then
        return "Guitar"
    elseif lower == "bass" then
        return "Bass"
    elseif lower == "drums" then
        return "Drums"
    elseif lower == "keyboard" then
        return "Keyboard"
    end
    return nil
end

-- pure: decide press/release from song time against one lane's notes.
-- Hold release is timed from the actual press moment, not note.t,
-- otherwise an early/late press releases the hold early.
-- offsets[note] (preset humanizer) shifts the press target per note;
-- relAt[note] optionally overrides the exact release moment for holds.
local function duePresses(notes, songTime, leadSec, pressed, released, pressedAt, offsets, relAt)
    local presses, releases = {}, {}
    for _, note in ipairs(notes or {}) do
        if type(note) == "table" and type(note.t) == "number" then
            local target = note.t + leadSec + (offsets and offsets[note] or 0)
            if not pressed[note] and not note.hit and not note.resolved and songTime >= target then
                presses[#presses + 1] = note
            end
            local len = tonumber(note.len) or 0
            local from = pressedAt and pressedAt[note] or target
            local releaseAt = (relAt and relAt[note]) or (from + (len > 0 and len or 0.06))
            if pressed[note] and not released[note] and songTime >= releaseAt then
                releases[#releases + 1] = note
            end
        end
    end
    return presses, releases
end

-- preset humanizer: max press offset (seconds) and hold-release factor range.
-- Offsets stay below the 140ms BAD limit, so notes never miss from this alone.
local PRESETS = {
    Perfect = { maxOffset = 0, minRel = 1.0 },
    Human = { maxOffset = 0.085, minRel = 0.92 },
    Chill = { maxOffset = 0.115, minRel = 0.85 },
}

-- pure: damped auto-calibration step. meanErr is the average initialTiming
-- (note.t - pressTime); adding it to the lead recenters presses on note.t.
local function calStep(corr, meanErr)
    local nextCorr = corr * 0.7 + meanErr * 0.3
    return math.clamp(nextCorr, -0.08, 0.08)
end

-- pure: gym buff active?
local function gymPumped(pumpedUntil, now)
    return (tonumber(pumpedUntil) or 0) > now
end

-- pure: server time at which to release a shot so elapsed == target (minus lead).
local function greenReleaseAt(shooting, target, lead)
    return (tonumber(shooting) or 0) + (tonumber(target) or 0) - (tonumber(lead) or 0)
end

-- pure: bond value for a pet name inside PetBonds ("koro:24,mikan:8").
local function bondOf(bonds, name)
    if type(bonds) ~= "string" or type(name) ~= "string" then
        return 0
    end
    local want = string.lower(name)
    for entry in bonds:gmatch("[^,]+") do
        local key, value = entry:match("^%s*([^:]+):(%d+)")
        if key and string.lower(key) == want then
            return tonumber(value) or 0
        end
    end
    return 0
end

-- pure: format the highest-ratio awakening progress entry (style, stage, progress/goal).
local function awakeningLine(entries)
    local best
    for _, entry in ipairs(entries or {}) do
        local progress = tonumber(entry.progress) or 0
        if progress > 0 then
            local goal = math.max(tonumber(entry.goal) or 0, 1)
            local ratio = math.min(progress / goal, 1)
            if not best or ratio > best.ratio then
                best = {
                    style = tostring(entry.style),
                    progress = progress,
                    goal = goal,
                    stage = tonumber(entry.stage) or 1,
                    ratio = ratio,
                }
            end
        end
    end
    if not best then
        return "no awakening progress yet"
    end
    return string.format("%s s%d %d/%d", best.style, best.stage, best.progress, best.goal)
end

-- pure: safe arithmetic evaluator for ClassQuiz Maths ("12 + 7 * 2", "8 × 3").
local function evalArith(expr)
    if type(expr) ~= "string" then
        return nil
    end
    local s = expr:gsub("×", "*"):gsub("÷", "/"):gsub("−", "-"):gsub("–", "-"):gsub("[=%?]", "")
    s = s:gsub("%s+", "")
    if s == "" then
        return nil
    end
    local pos = 1
    local parseExpr, parseTerm, parseFactor
    local function parseNumber()
        local start = pos
        local digits = false
        while pos <= #s and s:sub(pos, pos):match("%d") do
            pos += 1
            digits = true
        end
        if s:sub(pos, pos) == "." then
            pos += 1
            while pos <= #s and s:sub(pos, pos):match("%d") do
                pos += 1
                digits = true
            end
        end
        if not digits then
            return nil
        end
        return tonumber(s:sub(start, pos - 1))
    end
    parseExpr = function()
        local v = parseTerm()
        if not v then
            return nil
        end
        while true do
            local c = s:sub(pos, pos)
            if c == "+" or c == "-" then
                pos += 1
                local r = parseTerm()
                if not r then
                    return nil
                end
                v = c == "+" and v + r or v - r
            else
                break
            end
        end
        return v
    end
    parseTerm = function()
        local v = parseFactor()
        if not v then
            return nil
        end
        while true do
            local c = s:sub(pos, pos)
            if c == "*" or c == "/" then
                pos += 1
                local r = parseFactor()
                if not r or (c == "/" and r == 0) then
                    return nil
                end
                v = c == "*" and v * r or v / r
            else
                break
            end
        end
        return v
    end
    parseFactor = function()
        local c = s:sub(pos, pos)
        if c == "+" then
            pos += 1
            return parseFactor()
        elseif c == "-" then
            pos += 1
            local v = parseFactor()
            return v and -v or nil
        end
        local v
        if c == "(" then
            pos += 1
            v = parseExpr()
            if not v or s:sub(pos, pos) ~= ")" then
                return nil
            end
            pos += 1
        else
            v = parseNumber()
        end
        if not v then
            return nil
        end
        if s:sub(pos, pos) == "^" then
            pos += 1
            local r = parseFactor()
            if not r then
                return nil
            end
            v = v ^ r
        end
        return v
    end
    local value = parseExpr()
    if value == nil or pos <= #s then
        return nil
    end
    return value
end

-- pure: pick the Maths choice matching the evaluated expression.
local function solveMaths(text, choices)
    if type(text) ~= "string" or type(choices) ~= "table" then
        return nil
    end
    local value = evalArith(text)
    if not value then
        return nil
    end
    local bestIndex, bestDiff
    for i, choice in ipairs(choices) do
        local n = tonumber(choice)
        if not n then
            local raw = tostring(choice)
            local match = raw:match("-?%d+%.?%d*") or raw:match("-?%.%d+")
            n = match and tonumber(match) or nil
        end
        if n then
            local diff = math.abs(n - value)
            if diff <= 1e-6 then
                return i
            end
            if not bestDiff or diff < bestDiff then
                bestIndex, bestDiff = i, diff
            end
        end
    end
    if bestDiff and bestDiff <= 0.01 then
        return bestIndex
    end
    return nil
end

-- pure: ESP label text, e.g. "[NPC] Daiki | 12m · fight/green".
local function espLabel(category, name, dist, tag)
    local text = string.format("[%s] %s | %dm", tostring(category), tostring(name), math.floor((tonumber(dist) or 0) + 0.5))
    if type(tag) == "string" and tag ~= "" then
        text = text .. " · " .. tag
    end
    return text
end

-- pure: whether a ProximityPrompt is an Open/Close window prompt.
local function isWindowPrompt(action, objectText)
    local a = string.lower(tostring(action or ""))
    local o = string.lower(tostring(objectText or ""))
    return a:find("window", 1, true) ~= nil or o:find("window", 1, true) ~= nil
end

-- pure: look up a previously learned Sheet answer by question text.
local function sheetChoice(text, choices, bank)
    if type(text) ~= "string" or type(choices) ~= "table" or type(bank) ~= "table" then
        return nil
    end
    local want = bank[text]
    if want == nil then
        return nil
    end
    local wantText = tostring(want)
    for i, choice in ipairs(choices) do
        if tostring(choice) == wantText then
            return i
        end
    end
    return nil
end

if not game then
    assert(normalizeMode("guitar") == "Guitar" and normalizeMode(nil) == nil)
    assert(evalArith("12 + 7 * 2") == 26)
    assert(evalArith("(12 + 7) * 2") == 38)
    assert(evalArith("8 × 3") == 24 and evalArith("7 ÷ 2") == 3.5)
    assert(evalArith("-4 + 10") == 6 and evalArith("2 ^ 3") == 8)
    assert(evalArith("1 / 0") == nil and evalArith("bad") == nil)
    assert(solveMaths("12 + 7", { "18", "19", "20", "21" }) == 2)
    assert(solveMaths("8 × 3", { 24, 18, 21, 30 }) == 1)
    assert(solveMaths("bad", { 1 }) == nil)
    assert(sheetChoice("What is X?", { "A", "B", "C", "D" }, { ["What is X?"] = "C" }) == 3)
    assert(sheetChoice("new", { "A" }, {}) == nil)
    assert(espLabel("NPC", "Daiki", 12.4, "fight") == "[NPC] Daiki | 12m · fight")
    assert(espLabel("Player", "tot", 3.6, "") == "[Player] tot | 4m")
    assert(isWindowPrompt("Open window", "Window"))
    assert(isWindowPrompt("Browse", "Window"))
    assert(not isWindowPrompt("Open", "Dumpster"))
    assert(awakeningLine({}) == "no awakening progress yet")
    assert(awakeningLine({ { style = "boxing", progress = 0, goal = 100, stage = 1 } }) == "no awakening progress yet")
    assert(awakeningLine({ { style = "boxing", progress = 5, goal = 100, stage = 2 }, { style = "jin", progress = 20, goal = 150, stage = 1 } }) == "jin s1 20/150")
    assert(awakeningLine({ { style = "boxing", progress = 5, goal = 0, stage = 2 } }) == "boxing s2 5/1")
    local notes = {
        { lane = 1, t = 1.0, len = 0 },
        { lane = 2, t = 1.5, len = 0.5 },
        { lane = 1, t = 2.0, len = 0, resolved = true },
    }
    local pressed, released, pressedAt = {}, {}, {}
    local presses, releases = duePresses(notes, 1.02, 0, pressed, released, pressedAt)
    assert(#presses == 1 and presses[1] == notes[1])
    pressed[notes[1]] = true
    pressedAt[notes[1]] = 1.02
    _, releases = duePresses(notes, 1.05, 0, pressed, released, pressedAt)
    assert(#releases == 1 and releases[1] == notes[1]) -- tap releases quickly
    released[notes[1]] = true
    presses = duePresses(notes, 1.55, 0, pressed, released, pressedAt)
    assert(#presses == 1 and presses[1] == notes[2])
    pressed[notes[2]] = true
    pressedAt[notes[2]] = 1.45 -- pressed early vs note.t=1.5
    _, releases = duePresses(notes, 1.90, 0, pressed, released, pressedAt)
    assert(#releases == 0) -- hold active until pressTime+len=1.95
    _, releases = duePresses(notes, 1.99, 0, pressed, released, pressedAt)
    assert(#releases == 1 and releases[1] == notes[2])
    local humOffsets = { [notes[1]] = 0.05 }
    presses = duePresses(notes, 1.02, 0, {}, {}, {}, humOffsets)
    assert(#presses == 0) -- offset pushes target to 1.05, not due at 1.02
    presses = duePresses(notes, 1.06, 0, {}, {}, {}, humOffsets)
    assert(#presses == 1)
    assert(PRESETS.Perfect.maxOffset == 0 and PRESETS.Human.maxOffset == 0.085 and PRESETS.Chill.maxOffset == 0.115)
    assert(PRESETS.Chill.maxOffset < 0.14)
    assert(calStep(0, -0.02) > -0.02 and calStep(0, -0.02) < 0) -- late presses -> negative correction
    assert(calStep(0, 0.5) == 0.08) -- clamped
    assert(calStep(-0.08, -0.5) == -0.08)
    assert(not gymPumped(0, 100))
    assert(gymPumped(200, 100))
    assert(not gymPumped(nil, 100))
    assert(bondOf("koro:24,mikan:8", "Mikan") == 8)
    assert(bondOf("koro:24", "chibi") == 0)
    assert(bondOf(nil, "koro") == 0)
    assert(greenReleaseAt(100, 0.5, 0.008) == 100.492)
    assert(greenReleaseAt(0, 0.42, 0) == 0.42)
    return
end

local library = assert(getgenv().NSMW_GUI, "Load Gakuran through loader.luau")
local player = game:GetService("Players").LocalPlayer
local version = "0.9.13"
local running = true
local clearEsp
local ui = library.new({
    title = "natsumiworld. · Gakuran",
    config_path = "NSMW_UI/gakuran.json",
    intro_duration = 0,
    on_unload = function()
        running = false
        if clearEsp then
            clearEsp()
        end
    end,
})
local rhythmTab = ui:create_tab("Rhythm", "file:bolt", "Main")
local grindTab = ui:create_tab("Grind", "file:settings", "Main")
local statsTab = ui:create_tab("Progression", "file:panels", "Main")
local function label(group, title)
    return group:create_label({ title = title, text = "—" })
end
local function put(row, text)
    if row:get_text() ~= text then
        row:set_text(text)
    end
end
local function toggle(group, flag, title, default, callback)
    return group:create_toggle(flag, { title = title, default = default, keybind = false, callback = callback })
end
local function input(group, flag, title, placeholder)
    return group:create_textbox(flag, { title = title, placeholder = placeholder })
end
local function slider(group, flag, title, low, high, default, suffix)
    return group:create_slider(
        flag,
        { title = title, minimum = low, maximum = high, default = default, increment = 1, suffix = suffix }
    )
end
local function hotUnitModule(unitName)
    local scripts = player:FindFirstChild("PlayerScripts")
    local hot = scripts and scripts:FindFirstChild("HotRunner")
    local client = hot and hot:FindFirstChild("Client")
    local units = client and client:FindFirstChild("Units")
    local unit = units and units:FindFirstChild(unitName)
    local target = unit and unit:FindFirstChild("Target")
    local node = target and target.Value
    if not node then
        return nil
    end
    local ok, mod = pcall(require, node)
    if ok and type(mod) == "table" then
        return mod
    end
    return nil
end

-- Rhythm tab: controls left, status + notes right.
local rhythmGroup = rhythmTab:create_group("Auto Play", "left")
local autoPerfect = toggle(rhythmGroup, "AutoPerfectRhythm", "Auto perfect rhythm", false)
local leadSlider = slider(rhythmGroup, "RhythmLeadMs", "Timing lead", -80, 80, 0, "ms")
local presetByInstrument = {}
local presetDropdown = rhythmGroup:create_dropdown("RhythmPreset", {
    title = "Preset",
    options = { "Perfect", "Human", "Chill" },
    default = "Perfect",
    callback = function(value)
        local char = player.Character
        local mode = char and normalizeMode(char:GetAttribute("PlayingInstrument"))
        if mode and PRESETS[value] then
            presetByInstrument[mode] = value
        end
    end,
})
local rhythmInfo = rhythmTab:create_group("Status & Info", "right")
local rhythmStatus = label(rhythmInfo, "Rhythm status")
put(rhythmStatus, "Off")
rhythmInfo:create_label({
    title = "How it works",
    text = "Presses lanes directly from the rhythm session chart (_laneNotes). Pick the song manually; preset saves per instrument.",
})

-- Grind tab: two columns, grouped by activity.
local classGroup = grindTab:create_group("Class & Gym", "left")
local autoClass = toggle(classGroup, "AutoClass", "Auto class (Go + sit)", false)
local classStatus = label(classGroup, "Class status")
put(classStatus, "Off")
local autoGym = toggle(classGroup, "AutoGym", "Auto gym (rep until pumped)", false)
local gymStatus = label(classGroup, "Gym status")
put(gymStatus, "Off")
local autoQuiz = toggle(classGroup, "AutoQuiz", "Auto quiz (accept + answer)", false)
local quizStatus = label(classGroup, "Quiz status")
put(quizStatus, "Off")
classGroup:create_label({
    title = "Notes",
    text = "Class: press Go, sit on a free seat. Gym: sit at a station and repeat reps until 20 (10 min buff). Quiz: accepts offers, solves Maths/Science, learns Sheet answers.",
})
local worldGroup = grindTab:create_group("Pets & Vending", "left")
local autoPet = toggle(worldGroup, "AutoPet", "Auto pet (nearest cat/dog)", false)
local petActionStatus = label(worldGroup, "Pet action")
put(petActionStatus, "Off")
local autoVending = toggle(worldGroup, "AutoVending", "Auto vending (browse + buy first)", false)
local vendingStatus = label(worldGroup, "Vending status")
put(vendingStatus, "Off")
worldGroup:create_label({
    title = "Notes",
    text = "Pet: fire nearest PetPrompt. Vending: browse machine, buy first item.",
})
local combatGroup = grindTab:create_group("Combat & Job", "right")
local autoFight = toggle(combatGroup, "AutoFight", "Auto combat (stance + M1 + skills)", false)
local fightStatus = label(combatGroup, "Fight status")
put(fightStatus, "Off")
local awakeningStatus = label(combatGroup, "Awakening tracker")
put(awakeningStatus, "—")
local autoJob = toggle(combatGroup, "AutoJob", "Auto job (Indeed + prompts)", false)
local jobStatus = label(combatGroup, "Job status")
put(jobStatus, "Off")
local autoGreen = toggle(combatGroup, "AutoGreenBasket", "Auto green basketball release", false)
local greenStatus = label(combatGroup, "Basket status")
put(greenStatus, "Off")
combatGroup:create_label({
    title = "Notes",
    text = "Fight: nearest living CanFight NPC outside greenzone. Uses direct combat modules (desktop + mobile): stance, M1 hold, heavy, block/parry, evasive. Job: phone → INDEED → apply → prompts. Basket: release at ShootTarget.",
})
local espGroup = grindTab:create_group("ESP", "right")
local espToggle = toggle(espGroup, "ESP", "ESP (client-side)", false)
local espDistSlider = slider(espGroup, "ESPDistance", "ESP distance", 30, 500, 120, " studs")
local espNpcToggle = toggle(espGroup, "ESPNPC", "ESP NPCs", true)
local espPetToggle = toggle(espGroup, "ESPPets", "ESP Pets", true)
local espPlayerToggle = toggle(espGroup, "ESPPlayers", "ESP Players", true)
local espPromptToggle = toggle(espGroup, "ESPPrompts", "ESP Prompts", true)
local espTracerToggle = toggle(espGroup, "ESPTracer", "ESP tracer lines", true)
local espHealthToggle = toggle(espGroup, "ESPHealth", "ESP health bars", true)
local espSkipWindowToggle = toggle(espGroup, "ESPSkipWindow", "Skip window prompts", true)
local espStatus = label(espGroup, "ESP status")
put(espStatus, "Off")
espGroup:create_label({
    title = "Notes",
    text = "Client-side boxes + labels: [NPC], [Pets], [Player], [Prompt] with name and distance. Toggle categories, distance, tracers, health bars, and window-prompt filter.",
})

-- Progression tab: reroll left, codes/dorm/trackers right.
local prog = statsTab:create_group("Reroll", "left")
local autoReroll = toggle(prog, "AutoReroll", "Auto reroll (uses reroll balance)", false)
local rerollTrack = prog:create_dropdown("RerollTrack", {
    title = "Reroll track",
    options = { "FightStyle", "Uniform", "Face", "Deck", "LastName" },
    default = "FightStyle",
})
local rerollStop = slider(prog, "RerollStop", "Stop at pity", 1, 100, 100, "%")
local pityWatch = toggle(prog, "PityWatch", "Pity watcher", true)
local pityStatus = label(prog, "Pity status")
put(pityStatus, "—")
local progExtra = statsTab:create_group("Codes & Dorm", "right")
local autoCodes = toggle(progExtra, "AutoCodes", "Auto redeem codes", false)
local codesInput = input(progExtra, "CodesList", "Codes (comma separated)", "CODE1,CODE2")
local codesStatus = label(progExtra, "Codes status")
put(codesStatus, "Off")
local autoDorm = toggle(progExtra, "AutoDorm", "Auto dorm apply", false)
local dormRoom = progExtra:create_dropdown("DormRoom", {
    title = "Dorm room",
    options = { "Default", "Delinquent", "Otaku", "Luxury" },
    default = "Default",
})
local dormStatus = label(progExtra, "Dorm status")
put(dormStatus, "Off")
local trackers = statsTab:create_group("Trackers", "left")
local clubStatus = label(trackers, "Club status")
put(clubStatus, "—")
local petStatus = label(trackers, "Pet bonds")
put(petStatus, "—")

local function resolveClientModule()
    local RS = game:GetService("ReplicatedStorage")
    local shared = RS:FindFirstChild("Shared")
    local services = shared and shared:FindFirstChild("Services")
    local rhythm = services and services:FindFirstChild("RhythmService")
    local direct = rhythm and rhythm:FindFirstChild("RhythmServiceClient")
    if direct then
        local ok, mod = pcall(require, direct)
        if ok and type(mod) == "table" then
            return mod
        end
    end
    return hotUnitModule("RhythmServiceClient")
end

local clientMod, clientInst
local function getClient()
    if clientInst then
        return clientInst
    end
    clientMod = clientMod or resolveClientModule()
    if clientMod and type(clientMod.Get) == "function" then
        local ok, inst = pcall(clientMod.Get)
        if ok and type(inst) == "table" then
            clientInst = inst
            return inst
        end
    end
    return nil
end

local function activeSession()
    local inst = getClient()
    if inst and type(inst._session) == "table" then
        return inst._session
    end
    if inst then
        local ok, session = pcall(function()
            return inst:GetBandSession()
        end)
        if ok and type(session) == "table" then
            return session
        end
    end
    return nil
end

local botHeld = {}

-- The engine reconciles "stale" keys by checking the physical keyboard.
-- Direct _handleLanePress calls look like a released key to it, so holds
-- get an instant EARLY_RELEASE. Report bot-held lanes as physically down.
local function patchKeyCheck(session)
    if session._botKeyPatch then
        return
    end
    local orig = session._isLaneKeyboardOrGamepadDown
    if type(orig) ~= "function" then
        return
    end
    session._botKeyPatch = true
    session._isLaneKeyboardOrGamepadDown = function(a, b)
        local lane = type(b) == "number" and b or a
        if type(lane) == "number" and botHeld[lane] then
            return true
        end
        return orig(a, b)
    end
end

local function pressLane(session, lane)
    patchKeyCheck(session)
    local ok = false
    if type(session._handleLanePress) == "function" then
        ok = pcall(session._handleLanePress, session, lane)
    end
    if not ok and type(session._onPressLane) == "function" then
        local okTime, songTime = pcall(function()
            return session:GetSongTime()
        end)
        ok = pcall(session._onPressLane, session, lane, okTime and songTime or 0)
    end
    if ok then
        botHeld[lane] = true
    end
    return ok
end

local function releaseLane(session, lane)
    botHeld[lane] = nil
    local ok = false
    if type(session._handleLaneRelease) == "function" then
        ok = pcall(session._handleLaneRelease, session, lane)
    end
    if not ok and type(session._onReleaseLane) == "function" then
        ok = pcall(session._onReleaseLane, session, lane)
    end
    return ok
end

local sessionState = setmetatable({}, { __mode = "k" })
local statusAt, lastStatus = 0, ""

local function setStatus(text)
    if text ~= lastStatus then
        lastStatus = text
        put(rhythmStatus, text)
    end
end

local classSeatsCache, classScanStarted = nil, false
local function scanClassSeats()
    if classSeatsCache or classScanStarted then
        return classSeatsCache
    end
    classScanStarted = true
    task.spawn(function()
        local seats = {}
        for _, desc in ipairs(workspace:GetDescendants()) do
            if desc:IsA("Seat") and desc:GetFullName():lower():find("class") then
                seats[#seats + 1] = desc
                if #seats >= 40 then
                    break
                end
            end
        end
        classSeatsCache = seats
    end)
    return nil
end

local promptCache, promptScanStarted = nil, false
local function promptWorldPos(prompt)
    local node = prompt.Parent
    while node and node ~= workspace do
        if node:IsA("Attachment") then
            return node.WorldPosition
        end
        if node:IsA("BasePart") then
            return node.Position
        end
        node = node.Parent
    end
    return nil
end

local function scanPrompts()
    if promptCache or promptScanStarted then
        return promptCache
    end
    promptScanStarted = true
    task.spawn(function()
        local found = {}
        local keywords = {
            { kind = "job", words = { "konbini", "cafe", "till", "shift", "work" } },
            { kind = "club", words = { "club", "join" } },
            { kind = "pet", words = { "pet", "feed", "cat", "dog" } },
        }
        for _, desc in ipairs(workspace:GetDescendants()) do
            if desc:IsA("ProximityPrompt") and desc.Enabled then
                local haystack = (desc.ObjectText .. " " .. desc.ActionText .. " " .. desc.Parent.Name):lower()
                for _, entry in ipairs(keywords) do
                    local hit = false
                    for _, word in ipairs(entry.words) do
                        if haystack:find(word, 1, true) then
                            hit = true
                            break
                        end
                    end
                    if hit then
                        local pos = promptWorldPos(desc)
                        if pos then
                            found[#found + 1] = { prompt = desc, pos = pos, kind = entry.kind }
                        end
                        break
                    end
                end
                if #found >= 60 then
                    break
                end
            end
        end
        promptCache = found
    end)
    return nil
end

local grindBusy, grindRetryAt = false, 0
local gymSeat, gymNextAt = nil, 0
local pityTracks, pityNotifiedAt, watcherAt = nil, 0, 0
local codesDone = {}
local indeedAppliedAt = 0

local function pressButton(btn)
    if type(firesignal) ~= "function" or not btn then
        return false
    end
    local fired = false
    for _, sigName in ipairs({ "Activated", "MouseButton1Click" }) do
        local sig = btn[sigName]
        if sig then
            local hasListener = sigName == "MouseButton1Click"
            if type(getconnections) == "function" then
                local ok, conns = pcall(getconnections, sig)
                hasListener = ok and conns and #conns > 0 or false
            end
            if hasListener then
                pcall(function()
                    firesignal(sig)
                end)
                fired = true
                break
            end
        end
    end
    return fired
end

local quizBank, quizBankLoaded = {}, false
local QUIZ_BANK_PATH = "NSMW_UI/gakuran_quizbank.json"
local function loadQuizBank()
    if quizBankLoaded then
        return
    end
    quizBankLoaded = true
    if type(readfile) ~= "function" then
        return
    end
    local ok, raw = pcall(readfile, QUIZ_BANK_PATH)
    if not ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local okDec, data = pcall(function()
        return game:GetService("HttpService"):JSONDecode(raw)
    end)
    if okDec and type(data) == "table" then
        quizBank = data
    end
end
local function saveQuizBank()
    if type(writefile) ~= "function" then
        return
    end
    local ok, raw = pcall(function()
        return game:GetService("HttpService"):JSONEncode(quizBank)
    end)
    if not ok then
        return
    end
    if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("NSMW_UI") then
        pcall(makefolder, "NSMW_UI")
    end
    pcall(writefile, QUIZ_BANK_PATH, raw)
end

local quizServiceMod, quizActiveRef, quizPickedIndex, quizPickedRound, quizRecipe, quizRecipeRound
local quizLastStatus = ""
local function setQuizStatus(text)
    if text ~= quizLastStatus then
        quizLastStatus = text
        put(quizStatus, text)
    end
end
local function getQuizService()
    if not quizServiceMod then
        quizServiceMod = hotUnitModule("MinigameServiceClient")
    end
    return quizServiceMod
end
local function patchQuizClient(active)
    if active._nsmwQuizPatched then
        return
    end
    active._nsmwQuizPatched = true
    local origUpdate = active.Update
    if type(origUpdate) == "function" then
        active.Update = function(self, payload)
            if type(payload) == "table" and payload.Kind == "Recipe" and type(payload.Recipe) == "table" then
                quizRecipe = table.clone(payload.Recipe)
                quizRecipeRound = tonumber(payload.Round) or self.Round
            end
            return origUpdate(self, payload)
        end
    end
    local origChecked = active.Checked
    if type(origChecked) == "function" then
        active.Checked = function(self, payload)
            if type(payload) == "table" then
                local q = self.Questions and self.Questions[tonumber(payload.Q) or 0]
                local right = tonumber(payload.Right) or 0
                if q and type(q.Text) == "string" and type(q.Choices) == "table" and q.Choices[right] ~= nil then
                    local answer = tostring(q.Choices[right])
                    if quizBank[q.Text] ~= answer then
                        quizBank[q.Text] = answer
                        saveQuizBank()
                    end
                end
            end
            return origChecked(self, payload)
        end
    end
end

local function quizTick()
    if not autoQuiz:get_value() then
        setQuizStatus("Off")
        return
    end
    loadQuizBank()
    local pgNow = player:FindFirstChildOfClass("PlayerGui")
    local offer = pgNow and pgNow:FindFirstChild("ClassQuizOffer")
    if offer and offer.Enabled ~= false then
        local take = offer:FindFirstChild("Take", true)
        if take and pressButton(take) then
            setQuizStatus("Offer: accepted")
            return
        end
    end
    local service = getQuizService()
    local active = service and service._active
    if type(active) ~= "table" then
        setQuizStatus("Waiting for class quiz…")
        return
    end
    if quizActiveRef ~= active then
        quizActiveRef = active
        quizPickedIndex, quizPickedRound, quizRecipe, quizRecipeRound = nil, nil, nil, nil
    end
    patchQuizClient(active)
    local subject = tostring(active.Subject or "?")
    if active.Closed or active.Ended then
        setQuizStatus("Quiz ended")
        return
    end
    if active.Phase == "Intro" then
        if active.StartButton and pressButton(active.StartButton) then
            setQuizStatus("Quiz: started")
        else
            setQuizStatus("Quiz: starting…")
        end
        return
    end
    if active.Paper == false then
        if active.Phase == "Answer" then
            if quizRecipe and quizRecipeRound and quizPickedRound ~= quizRecipeRound then
                local round = quizRecipeRound
                local ok = pcall(function()
                    for _, id in ipairs(quizRecipe) do
                        active:PickBottle(id)
                    end
                    active:SubmitRound()
                end)
                quizPickedRound = round
                setQuizStatus("Science: round " .. tostring(round) .. (ok and " submitted" or " failed"))
            elseif not quizRecipe then
                setQuizStatus("Science: waiting recipe")
            end
        else
            setQuizStatus("Science: memorising " .. tostring(active.Round or "?"))
        end
        return
    end
    if active.Phase ~= "Begun" or not active.Running or active.Locked or active.Pending then
        setQuizStatus(subject .. ": waiting…")
        return
    end
    local index = tonumber(active.Index) or 0
    if index <= 0 or quizPickedIndex == index then
        return
    end
    local q = active.Questions and active.Questions[index]
    if type(q) ~= "table" or type(q.Choices) ~= "table" or #q.Choices == 0 then
        return
    end
    local pick
    if subject == "Maths" then
        pick = solveMaths(q.Text, q.Choices) or sheetChoice(q.Text, q.Choices, quizBank)
    else
        pick = sheetChoice(q.Text, q.Choices, quizBank)
    end
    local known = pick ~= nil
    if not pick then
        pick = math.random(1, #q.Choices)
    end
    local ok = pcall(function()
        active:Pick(pick)
    end)
    if ok then
        quizPickedIndex = index
    end
    setQuizStatus(
        string.format(
            "%s: %s %d/%d (%s)",
            subject,
            known and "picked" or "guessed",
            index,
            tonumber(active.Total) or #active.Questions,
            ok and "sent" or "failed"
        )
    )
end

local function indeedFlow()
    local pgNow = player:FindFirstChildOfClass("PlayerGui")
    local phone = pgNow and pgNow:FindFirstChild("FlipPhoneGuiClassic")
    if not phone or not phone.Enabled then
        return
    end
    local detailPage = phone:FindFirstChild("IndeedDetailPage", true)
    local listPage = phone:FindFirstChild("IndeedPage", true)
    local detailVisible = detailPage and detailPage:IsA("GuiObject") and detailPage.Visible
    local listVisible = listPage and listPage:IsA("GuiObject") and listPage.Visible
    if detailVisible then
        local titleLabel = detailPage:FindFirstChild("DetailTitle", true)
        local applyBtn = detailPage:FindFirstChild("ApplyBtn", true)
        local statusLabel = detailPage:FindFirstChild("DetailStatusLabel", true)
        if applyBtn and applyBtn:IsA("TextButton") and applyBtn.Visible and applyBtn.Text:upper():find("APPLY") and titleLabel and titleLabel.Text ~= "-" then
            pressButton(applyBtn)
            indeedAppliedAt = time()
            put(jobStatus, "Indeed: APPLY clicked · " .. tostring(titleLabel.Text))
        elseif statusLabel and statusLabel.Text ~= "" then
            put(jobStatus, "Indeed: " .. tostring(statusLabel.Text):sub(1, 60))
        end
        return
    end
    if listVisible then
        local listFrame = listPage:FindFirstChild("ListFrame", true)
        local row = listFrame and listFrame:FindFirstChild("ShiftRow_1")
        if row then
            pressButton(row)
            put(jobStatus, "Indeed: opening first posting…")
        end
        return
    end
    local indeedBtn = phone:FindFirstChild("INDEED", true)
    if indeedBtn and indeedBtn:IsA("GuiObject") and indeedBtn.Visible then
        pressButton(indeedBtn)
        put(jobStatus, "Indeed: opened app")
        return
    end
    local menuBtn = phone:FindFirstChild("HomeMenuButton", true)
    if menuBtn and menuBtn:IsA("GuiObject") and menuBtn.Visible then
        pressButton(menuBtn)
        put(jobStatus, "Indeed: opening menu…")
    end
end
local function watcherTick(now)
    if not pityWatch:get_value() or now - watcherAt < 2 then
        return
    end
    watcherAt = now
    if not pityTracks then
        local ok, mod = pcall(function()
            return require(game:GetService("ReplicatedStorage").Shared.Config.RerollPityConfig)
        end)
        if ok and type(mod) == "table" and type(mod.GetTracks) == "function" then
            local okTracks, tracks = pcall(mod.GetTracks)
            if okTracks and type(tracks) == "table" then
                pityTracks = tracks
            end
        end
    end
    if pityTracks then
        local bestId, bestCount, bestThreshold, bestRatio = nil, 0, 1, -1
        for _, track in ipairs(pityTracks) do
            local threshold = tonumber(track.Threshold) or 0
            local count = tonumber(player:GetAttribute("PityCount_" .. tostring(track.Id))) or 0
            if threshold > 0 and count / threshold > bestRatio then
                bestId, bestCount, bestThreshold, bestRatio = track.Id, count, threshold, count / threshold
            end
        end
        if bestId then
            put(pityStatus, string.format("%s %d/%d (%.0f%%)", tostring(bestId), bestCount, bestThreshold, bestRatio * 100))
            if bestRatio >= 0.9 and now - pityNotifiedAt > 300 then
                pityNotifiedAt = now
                ui:notify({ type = "info", text = "Pity near guaranteed: " .. tostring(bestId) .. " " .. bestCount .. "/" .. bestThreshold })
            end
        else
            put(pityStatus, "No pity track")
        end
    end
    if autoReroll:get_value() then
        local pg = player:FindFirstChildOfClass("PlayerGui")
        local stats = pg and pg:FindFirstChild("StatsScreenGui")
        local balanceLabel = stats and stats:FindFirstChild("RerollBalance", true)
        local balance = balanceLabel and tonumber(balanceLabel.Text:match("(%d+)")) or 0
        local trackId = tostring(rerollTrack:get_value())
        local trackDef
        if pityTracks then
            for _, track in ipairs(pityTracks) do
                if track.Id == trackId then
                    trackDef = track
                    break
                end
            end
        end
        local count = tonumber(player:GetAttribute("PityCount_" .. trackId)) or 0
        local threshold = trackDef and (tonumber(trackDef.Threshold) or 0) or 0
        local stopAt = threshold * (tonumber(rerollStop:get_value()) or 100) / 100
        if balance > 0 and threshold > 0 and count < stopAt then
            local chip = stats and stats:FindFirstChild("PityChip_" .. trackId, true)
            if chip and chip:IsA("TextButton") and pressButton(chip) then
                put(pityStatus, string.format("Rolled %s · left %d · pity %d/%d", trackId, balance, count, threshold))
            end
        end
    end
    if autoJob:get_value() then
        indeedFlow()
    end
    -- codes redeem + dorm apply + job/gym trackers (GUI-driven, best effort)
    do
        local pgNow = player:FindFirstChildOfClass("PlayerGui")
        if autoCodes:get_value() and pgNow then
            local codesGui = pgNow:FindFirstChild("Codes")
            if codesGui and codesGui.Enabled then
                local box, hitbox
                for _, desc in ipairs(codesGui:GetDescendants()) do
                    if desc:IsA("TextBox") and not box then
                        box = desc
                    elseif desc:IsA("TextButton") and desc.Name == "Hitbox" and not hitbox then
                        hitbox = desc
                    end
                end
                local listText = codesInput:get_value()
                if box and type(listText) == "string" and listText ~= "" then
                    codesDone = codesDone or {}
                    for code in listText:gmatch("[^,]+") do
                        local trimmed = code:gsub("^%s+", ""):gsub("%s+$", "")
                        if trimmed ~= "" and not codesDone[trimmed] then
                            codesDone[trimmed] = true
                            box.Text = trimmed
                            if hitbox then
                                pressButton(hitbox)
                            end
                            pcall(function()
                                firesignal(box.FocusLost, true)
                            end)
                            put(codesStatus, "Redeemed attempt: " .. trimmed)
                            break
                        end
                    end
                end
            end
        end
        if autoDorm:get_value() and pgNow then
            local dormGui = pgNow:FindFirstChild("DormPanel")
            if dormGui and dormGui.Enabled then
                local want = tostring(dormRoom:get_value())
                for _, desc in ipairs(dormGui:GetDescendants()) do
                    if desc:IsA("TextLabel") and desc.Text == want then
                        local node = desc.Parent
                        while node and not (node:IsA("TextButton") and node.Name == "Body") and node ~= dormGui do
                            node = node.Parent
                        end
                        if node and node:IsA("TextButton") and pressButton(node) then
                            put(dormStatus, "Dorm: applied " .. want)
                        end
                        break
                    end
                end
            end
        end
        if pgNow then
            for _, guiName in ipairs({ "JobShiftCard", "GymTrainingChip", "JobPaySlip" }) do
                local guiNow = pgNow:FindFirstChild(guiName)
                if guiNow then
                    for _, desc in ipairs(guiNow:GetDescendants()) do
                        if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and desc.Visible and desc.Text ~= "" then
                            put(jobStatus, guiName .. ": " .. tostring(desc.Text):sub(1, 60))
                            break
                        end
                    end
                end
            end
        end
    end
    put(clubStatus, "XP " .. tostring(player:GetAttribute("ClubXp") or 0) .. " · Points " .. tostring(player:GetAttribute("ClubPoints") or 0))
    local bonds = player:GetAttribute("PetBonds")
    put(petStatus, "Bonds: " .. (type(bonds) == "string" and bonds ~= "" and bonds or "—"))
end

local vendingCache, vendingScanStarted, vendingNextAt = nil, false, 0
local function scanVending()
    if vendingCache or vendingScanStarted then
        return vendingCache
    end
    vendingScanStarted = true
    task.spawn(function()
        local found = {}
        local root = workspace:FindFirstChild("VendingMachines")
        if root then
            for _, desc in ipairs(root:GetDescendants()) do
                if desc:IsA("ProximityPrompt") and desc.Enabled and desc.ActionText == "Browse" then
                    local pos = promptWorldPos(desc)
                    if pos then
                        found[#found + 1] = { prompt = desc, pos = pos }
                    end
                end
            end
        end
        vendingCache = found
    end)
    return nil
end

local function grindTick(now)
    if grindBusy or now < grindRetryAt then
        return
    end
    watcherTick(now)
    local wantClass = autoClass:get_value()
    local wantPrompts = autoJob:get_value()
    local wantGym = autoGym:get_value()
    local wantPet = autoPet:get_value()
    local wantVending = autoVending:get_value()
    if not wantClass and not wantPrompts and not wantGym and not wantPet and not wantVending then
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not humanoid then
        return
    end
    grindBusy = true
    task.spawn(function()
        if wantClass then
            local pgNow = player:FindFirstChildOfClass("PlayerGui")
            local lessonGui = pgNow and pgNow:FindFirstChild("ClassLesson")
            local actionBtn = lessonGui and lessonGui:FindFirstChild("Action", true)
            if actionBtn and actionBtn:IsA("GuiObject") and actionBtn.Visible then
                local okBtn = pressButton(actionBtn)
                local how = "button"
                if not okBtn then
                    local svc = hotUnitModule("ClassServiceClient")
                    if svc and type(svc.Go) == "function" and pcall(function()
                        svc:Go()
                    end) then
                        okBtn, how = true, "direct"
                    else
                        how = "failed"
                    end
                end
                put(classStatus, "Class: Go pressed · " .. how)
            elseif humanoid.Sit then
                put(classStatus, "Class: seated, waiting for lesson")
            else
                local seats = scanClassSeats()
                if not seats then
                    put(classStatus, "Class: scanning seats…")
                else
                    local best, bestDist
                    for _, seat in ipairs(seats) do
                        if seat.Parent and not seat.Occupant then
                            local dist = (seat.Position - root.Position).Magnitude
                            if not best or dist < bestDist then
                                best, bestDist = seat, dist
                            end
                        end
                    end
                    if best then
                        root.CFrame = CFrame.new(best.Position + Vector3.new(0, 2, 0))
                        task.wait(0.3)
                        local okSit = pcall(function()
                            best:Sit(humanoid)
                        end)
                        put(classStatus, "Class: sit " .. tostring(okSit) .. " (" .. math.floor(bestDist) .. " studs)")
                    else
                        put(classStatus, "Class: no free classroom seat found")
                    end
                end
            end
        end
        if wantGym then
            local serverNow = workspace:GetServerTimeNow()
            local pumpedUntil = player:GetAttribute("GymPumpedUntil")
            if gymPumped(pumpedUntil, serverNow) then
                put(gymStatus, string.format("Pumped · %ds left", math.floor(pumpedUntil - serverNow + 0.5)))
                if humanoid.Sit then
                    pcall(function()
                        humanoid.Sit = false
                    end)
                end
                gymSeat = nil
            else
                local station = gymSeat
                if station and (not station.Parent or not station:FindFirstChild("GymRepPrompt", true)) then
                    station = nil
                    gymSeat = nil
                end
                if not station or humanoid.SeatPart ~= station then
                    local best, bestDist
                    local folders = workspace:FindFirstChild("SeatFolders")
                    if folders then
                        for _, desc in ipairs(folders:GetChildren()) do
                            if
                                desc:IsA("Seat")
                                and desc:GetAttribute("Kind")
                                and desc:FindFirstChild("GymRepPrompt", true)
                            then
                                local dist = (desc.Position - root.Position).Magnitude
                                if not best or dist < bestDist then
                                    best, bestDist = desc, dist
                                end
                            end
                        end
                    end
                    if best then
                        station = best
                        gymSeat = best
                        if humanoid.Sit then
                            pcall(function()
                                humanoid.Sit = false
                            end)
                            task.wait(0.1)
                        end
                        root.CFrame = CFrame.new(best.Position + Vector3.new(0, 3, 3))
                        task.wait(0.3)
                        pcall(function()
                            best:Sit(humanoid)
                        end)
                        task.wait(0.4)
                    else
                        put(gymStatus, "Gym: no station found")
                    end
                end
                if station then
                    local prompt = station:FindFirstChild("GymRepPrompt", true)
                    local seated = player:GetAttribute("GymSeat_" .. station.Name) == true
                    if prompt and prompt.Enabled and seated then
                        if now >= gymNextAt then
                            local okFire = pcall(function()
                                fireproximityprompt(prompt, 1)
                            end)
                            gymNextAt = now + 0.85
                            put(
                                gymStatus,
                                string.format(
                                    "Rep %d/20 · %s",
                                    tonumber(player:GetAttribute("GymReps")) or 0,
                                    okFire and "fired" or "fail"
                                )
                            )
                        end
                    elseif humanoid.Sit then
                        put(gymStatus, "Gym: seated, waiting prompt…")
                    else
                        put(gymStatus, "Gym: sitting…")
                    end
                end
            end
        end
        if wantPet then
            local target, prompt, targetPos, bestDist
            local bondsNow = player:GetAttribute("PetBonds")
            for _, folderName in ipairs({ "Cats", "Dogs" }) do
                local folder = workspace:FindFirstChild(folderName)
                if folder then
                    for _, model in ipairs(folder:GetChildren()) do
                        local pr = model:FindFirstChild("PetPrompt", true)
                        local mp = pr and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart)
                        if pr and mp and bondOf(bondsNow, pr.ObjectText) < 24 then
                            local dist = (mp.Position - root.Position).Magnitude
                            if not prompt or dist < bestDist then
                                target, prompt, targetPos, bestDist = model, pr, mp.Position, dist
                            end
                        end
                    end
                end
            end
            if prompt then
                if bestDist > 5 then
                    root.CFrame = CFrame.new(targetPos + Vector3.new(0, 2, 2))
                    task.wait(0.4)
                    local mp = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
                    if mp and (mp.Position - root.Position).Magnitude > 6 then
                        root.CFrame = CFrame.new(mp.Position + Vector3.new(0, 2, 2))
                        task.wait(0.3)
                    end
                end
                local okFire = false
                if type(fireproximityprompt) == "function" then
                    okFire = pcall(function()
                        fireproximityprompt(prompt, 1)
                    end)
                end
                put(
                    petActionStatus,
                    string.format(
                        "Pet %s · %s · %d studs",
                        tostring(prompt.ObjectText),
                        okFire and "fired" or "fail",
                        math.floor(bestDist)
                    )
                )
            else
                put(petActionStatus, "Pet: all pets capped (24) or none found")
            end
        end
        if wantVending then
            local pgNow = player:FindFirstChildOfClass("PlayerGui")
            local vg = pgNow and pgNow:FindFirstChild("VendingMachineGui")
            if vg and vg.Enabled then
                if now >= vendingNextAt then
                    local buy
                    for _, desc in ipairs(vg:GetDescendants()) do
                        if desc:IsA("TextButton") and desc.Visible and desc.Text == "押す" then
                            buy = desc
                            break
                        end
                    end
                    if buy then
                        local okBuy = pressButton(buy)
                        vendingNextAt = now + 3
                        put(vendingStatus, "Vending: buy " .. (okBuy and "ok" or "fail"))
                    else
                        put(vendingStatus, "Vending: open, no item button")
                    end
                end
            else
                local spots = scanVending()
                if not spots then
                    put(vendingStatus, "Vending: scanning machines…")
                else
                    local best, bestDist
                    for _, entry in ipairs(spots) do
                        if entry.prompt.Parent then
                            local dist = (entry.pos - root.Position).Magnitude
                            if not best or dist < bestDist then
                                best, bestDist = entry, dist
                            end
                        end
                    end
                    if best then
                        if bestDist > 4 then
                            root.CFrame = CFrame.new(best.pos + Vector3.new(0, 2, 2))
                            task.wait(0.3)
                        end
                        local okFire = pcall(function()
                            fireproximityprompt(best.prompt, 1)
                        end)
                        put(vendingStatus, "Vending: browse " .. (okFire and "fired" or "fail"))
                    else
                        put(vendingStatus, "Vending: no machine found")
                    end
                end
            end
        end
        if wantPrompts then
            local prompts = scanPrompts()
            if not prompts then
                put(jobStatus, "Scanning prompts…")
            else
                local best, bestDist
                for _, entry in ipairs(prompts) do
                    if entry.prompt.Parent then
                        local dist = (entry.pos - root.Position).Magnitude
                        if not best or dist < bestDist then
                            best, bestDist = entry, dist
                        end
                    end
                end
                if best then
                    if bestDist > 4 then
                        root.CFrame = CFrame.new(best.pos + Vector3.new(0, 2, 0))
                        task.wait(0.4)
                    end
                    local okFire = false
                    if type(fireproximityprompt) == "function" then
                        okFire = pcall(function()
                            fireproximityprompt(best.prompt, 1)
                        end)
                    end
                    put(jobStatus, string.format("%s prompt · %s · %d studs", best.kind, okFire and "fired" or "fire failed", math.floor(bestDist)))
                else
                    put(jobStatus, "Job/club/pet: no prompt found")
                end
            end
        end
        grindBusy = false
        local retryDelay = 2
        if wantGym and not gymPumped(player:GetAttribute("GymPumpedUntil"), workspace:GetServerTimeNow()) then
            retryDelay = math.min(retryDelay, 0.9)
        end
        if wantPet then
            retryDelay = math.min(retryDelay, 1.2)
        end
        if wantVending then
            retryDelay = math.min(retryDelay, 0.6)
        end
        grindRetryAt = time() + retryDelay
    end)
end

local basketClientInst, greenShotAt, greenReleased, greenReleaseAtTime, lastGreenStatus = nil, nil, nil, nil, "Off"
local function getBasketClient()
    if basketClientInst then
        return basketClientInst
    end
    local mod = hotUnitModule("BasketballServiceClient")
    if not mod or type(mod.Get) ~= "function" then
        return nil
    end
    local okGet, client = pcall(mod.Get, mod)
    if okGet and type(client) == "table" then
        basketClientInst = client
        return client
    end
    return nil
end

local function greenTick()
    if not autoGreen:get_value() then
        greenShotAt, greenReleased, greenReleaseAtTime = nil, nil, nil
        if lastGreenStatus ~= "Off" then
            lastGreenStatus = "Off"
            put(greenStatus, "Off")
        end
        return
    end
    local client = getBasketClient()
    if not client then
        put(greenStatus, "Basket: client not found")
        return
    end
    local props = client._properties
    if not props then
        put(greenStatus, "Basket: waiting for court")
        return
    end
    local shooting = props:GetAttribute("Shooting")
    local target = props:GetAttribute("ShootTarget")
    if type(shooting) == "number" and type(target) == "number" and target > 0 then
        local nowServer = workspace:GetServerTimeNow()
        if greenShotAt ~= shooting then
            greenShotAt = shooting
            greenReleased = nil
            greenReleaseAtTime = greenReleaseAt(shooting, target, 0.008)
            local delay = greenReleaseAtTime - nowServer
            put(greenStatus, string.format("Shot · target %.3fs · %+.0fms", target, delay * 1000))
            local function releaseShot()
                local t = workspace:GetServerTimeNow()
                local ok = pcall(function()
                    if type(client._sendShoot) == "function" then
                        client:_sendShoot(false)
                    elseif type(client._releaseShot) == "function" then
                        client:_releaseShot(t)
                    end
                end)
                put(greenStatus, string.format("Released %.3fs · target %.3fs · %s", t - shooting, target, ok and "ok" or "fail"))
            end
            task.delay(math.max(0, delay), function()
                if greenShotAt ~= shooting or greenReleased == shooting then
                    return
                end
                greenReleased = shooting
                releaseShot()
            end)
        elseif greenReleased ~= shooting and greenReleaseAtTime and nowServer >= greenReleaseAtTime then
            greenReleased = shooting
            local t = nowServer
            local ok = pcall(function()
                if type(client._sendShoot) == "function" then
                    client:_sendShoot(false)
                elseif type(client._releaseShot) == "function" then
                    client:_releaseShot(t)
                end
            end)
            put(greenStatus, string.format("Released %.3fs · target %.3fs · %s", t - shooting, target, ok and "ok" or "fail"))
        end
    else
        if greenShotAt then
            greenShotAt, greenReleased, greenReleaseAtTime = nil, nil, nil
            put(greenStatus, "Basket: ready (hold shoot)")
        end
    end
end

local fightMouseDown, fightBlocking, fightBlockUntil = false, false, 0
local fightNextEquip, fightNextFace, fightNextHeavy, fightNextEvasive, fightNextTeleport = 0, 0, 0, 0, 0
local fightSeenToken, fightLastHp, fightLastStatus = nil, nil, ""
local awakeningGoals, awakeningAt = nil, 0

local function keyDown(keyCode)
    local vim = game:GetService("VirtualInputManager")
    pcall(function()
        vim:SendKeyEvent(true, keyCode, false, game)
    end)
end

local function keyUp(keyCode)
    local vim = game:GetService("VirtualInputManager")
    pcall(function()
        vim:SendKeyEvent(false, keyCode, false, game)
    end)
end

local function tapKey(keyCode, hold)
    keyDown(keyCode)
    task.delay(hold or 0.06, function()
        keyUp(keyCode)
    end)
end

local function mouseButton(down)
    local vim = game:GetService("VirtualInputManager")
    local cam = workspace.CurrentCamera
    local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local x, y = math.floor(vs.X / 2), math.floor(vs.Y / 2)
    pcall(function()
        vim:SendMouseButtonEvent(x, y, 0, down, game, 0)
    end)
end

-- Direct combat modules work on desktop and mobile (no VirtualInputManager).
local combatMods
local function combatModules()
    if combatMods then
        return combatMods
    end
    combatMods = {}
    local base = game:GetService("ReplicatedStorage")
    for _, seg in ipairs({ "CombatSystemClient", "Combat", "Base" }) do
        base = base and base:FindFirstChild(seg)
    end
    if not base then
        return combatMods
    end
    for _, name in ipairs({ "Equip", "M1", "M2", "Block", "Evasive" }) do
        local node = base:FindFirstChild(name)
        if node then
            local ok, mod = pcall(require, node)
            if ok and type(mod) == "table" then
                combatMods[name] = mod
            end
        end
    end
    return combatMods
end

local function equipStance()
    local eq = combatModules().Equip
    if eq and type(eq.Equip) == "function" and pcall(eq.Equip) then
        return true
    end
    tapKey(Enum.KeyCode.T, 0.06)
    return false
end

local function m1Hold(down)
    local m1 = combatModules().M1
    if m1 and type(m1.Hold) == "function" and pcall(m1.Hold, down and "Start" or "Stop") then
        return true
    end
    mouseButton(down)
    return false
end

local function combatHeavy()
    local m2 = combatModules().M2
    if m2 and type(m2.OnM2Activated) == "function" and pcall(m2.OnM2Activated) then
        return true
    end
    tapKey(Enum.KeyCode.R, 0.06)
    return false
end

local function blockGuard(on)
    local block = combatModules().Block
    if block then
        if on and type(block.Block) == "function" and pcall(block.Block) then
            return true
        elseif not on and type(block.Unblock) == "function" and pcall(block.Unblock) then
            return true
        end
    end
    if on then
        keyDown(Enum.KeyCode.F)
    else
        keyUp(Enum.KeyCode.F)
    end
    return false
end

local function combatEvasive()
    local ev = combatModules().Evasive
    if ev and type(ev.Evasive) == "function" and pcall(ev.Evasive) then
        return true
    end
    tapKey(Enum.KeyCode.Q, 0.05)
    return false
end

local function putAwayItem(char)
    local item = char:GetAttribute("ItemEquipped")
    if not item then
        return true
    end
    if item ~= "FlipPhone" then
        local svc = hotUnitModule("ItemServiceClient")
        if svc and type(svc._unequipEquippedItem) == "function" then
            pcall(function()
                svc:_unequipEquippedItem(char)
            end)
            return true
        end
    end
    local auth = hotUnitModule("AuthServiceClient")
    local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
    local toggle = remotes and remotes:FindFirstChild("ItemToggle")
    if auth and toggle and type(auth.NextForKey) == "function" then
        local ok, v1, v2, v3 = pcall(function()
            return auth:NextForKey("Item.Toggle")
        end)
        if ok and v1 then
            pcall(function()
                toggle:FireServer(item, v1, v2, v3)
            end)
            return true
        end
    end
    tapKey(Enum.KeyCode.LeftAlt, 0.06)
    return false
end

local function stopFightInputs()
    if fightMouseDown then
        fightMouseDown = false
        m1Hold(false)
    end
    if fightBlocking then
        fightBlocking = false
        blockGuard(false)
    end
end

-- Nearest living CanFight NPC outside a greenzone (greenzone blocks Equip/M1).
local function findFightTarget(rootPos)
    local npcs = workspace:FindFirstChild("NPCs")
    if not npcs then
        return nil, "no NPCs folder"
    end
    local best, bestDist, safeZoneName
    for _, npc in ipairs(npcs:GetChildren()) do
        if npc:IsA("Model") and npc:GetAttribute("CanFight") == true then
            local hum = npc:FindFirstChildOfClass("Humanoid")
            local npcRoot = npc:FindFirstChild("HumanoidRootPart") or npc.PrimaryPart
            if hum and hum.Health > 0 and npcRoot then
                local dist = (npcRoot.Position - rootPos).Magnitude
                if npc:GetAttribute("Greenzone") == true then
                    safeZoneName = safeZoneName or npc.Name
                elseif not best or dist < bestDist then
                    best = { npc = npc, root = npcRoot, hum = hum }
                    bestDist = dist
                end
            end
        end
    end
    if best then
        return best, nil
    end
    if safeZoneName then
        return nil, "target in greenzone (" .. safeZoneName .. ")"
    end
    return nil, "no CanFight NPC"
end

local function fightTick(now)
    if not autoFight:get_value() then
        stopFightInputs()
        fightSeenToken, fightLastHp = nil, nil
        if fightLastStatus ~= "Off" then
            fightLastStatus = "Off"
            put(fightStatus, "Off")
        end
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not hum or hum.Health <= 0 then
        stopFightInputs()
        put(fightStatus, "Fight: waiting for character")
        return
    end
    local target, reason = findFightTarget(root.Position)
    if not target then
        stopFightInputs()
        fightSeenToken, fightLastHp = nil, nil
        put(fightStatus, "Fight: " .. reason)
        return
    end
    local npcRoot, npcHum = target.root, target.hum
    local dist = (npcRoot.Position - root.Position).Magnitude
    if dist > 5 then
        stopFightInputs()
        if now >= fightNextTeleport then
            fightNextTeleport = now + 0.6
            local flatDir = Vector3.new(root.Position.X - npcRoot.Position.X, 0, root.Position.Z - npcRoot.Position.Z)
            local dir = flatDir.Magnitude > 0.1 and flatDir.Unit or Vector3.new(0, 0, 1)
            local pos = npcRoot.Position + dir * 3
            root.CFrame = CFrame.lookAt(pos, npcRoot.Position)
            put(fightStatus, "Fight: approaching " .. target.npc.Name)
        end
        return
    end
    if char:GetAttribute("Greenzone") == true then
        stopFightInputs()
        put(fightStatus, "Fight: in greenzone — moving out…")
        return
    end
    if char:GetAttribute("Equip") ~= true then
        stopFightInputs()
        if now >= fightNextEquip then
            local held = char:GetAttribute("ItemEquipped")
            if held then
                putAwayItem(char)
                fightNextEquip = now + 0.4
                put(fightStatus, "Fight: putting away " .. tostring(held) .. "…")
            else
                equipStance()
                fightNextEquip = now + 0.7
                put(fightStatus, "Fight: equipping stance…")
            end
        end
        return
    end
    if now >= fightNextFace then
        fightNextFace = now + 0.12
        local flat = Vector3.new(npcRoot.Position.X, root.Position.Y, npcRoot.Position.Z)
        if (flat - root.Position).Magnitude > 0.1 then
            root.CFrame = CFrame.lookAt(root.Position, flat)
        end
    end
    if fightBlocking then
        if now >= fightBlockUntil then
            fightBlocking = false
            blockGuard(false)
        else
            put(fightStatus, string.format("Fight: block/parry %s · HP %d", target.npc.Name, math.floor(npcHum.Health)))
            return
        end
    end
    local token = target.npc:GetAttribute("CombatActionToken")
    local hp = hum.Health
    if fightSeenToken == nil then
        fightSeenToken = token
        fightLastHp = hp
    else
        local targetSwung = token ~= fightSeenToken
        local hpDropped = fightLastHp and hp < fightLastHp
        if targetSwung then
            fightSeenToken = token
        end
        if hpDropped then
            fightLastHp = hp
        end
        if hpDropped and now >= fightNextEvasive and char:GetAttribute("EvasiveCooldownRemaining") == nil then
            fightNextEvasive = now + 2.2
            combatEvasive()
            put(fightStatus, string.format("Fight: evasive · HP %d", math.floor(hp)))
            return
        end
        if targetSwung and dist <= 7 then
            if fightMouseDown then
                fightMouseDown = false
                m1Hold(false)
            end
            fightBlocking = true
            fightBlockUntil = now + 0.28
            blockGuard(true)
            put(fightStatus, string.format("Fight: block/parry %s · HP %d", target.npc.Name, math.floor(npcHum.Health)))
            return
        end
    end
    if not fightMouseDown then
        fightMouseDown = true
        m1Hold(true)
    end
    if now >= fightNextHeavy then
        fightNextHeavy = now + 3.2
        combatHeavy()
    end
    if now >= fightNextEvasive and char:GetAttribute("EvasiveCooldownRemaining") == nil then
        fightNextEvasive = now + 4
        combatEvasive()
    end
    local line = string.format(
        "Fight: %s · HP %d/%d · %.1f studs · token %s",
        target.npc.Name,
        math.floor(npcHum.Health),
        math.floor(npcHum.MaxHealth),
        dist,
        tostring(token)
    )
    if line ~= fightLastStatus then
        fightLastStatus = line
        put(fightStatus, line)
    end
end

local function awakeningTick(now)
    if now - awakeningAt < 2 then
        return
    end
    awakeningAt = now
    if not awakeningGoals then
        awakeningGoals = {}
        local ok, cfg = pcall(function()
            return require(game:GetService("ReplicatedStorage").Shared.Config.AwakeningConfig)
        end)
        if ok and type(cfg) == "table" and type(cfg.Styles) == "table" then
            for style, data in pairs(cfg.Styles) do
                local goals = {}
                for i, stage in ipairs(data.Stages or {}) do
                    goals[i] = tonumber(stage.Goal) or 0
                end
                awakeningGoals[style] = goals
            end
        end
    end
    local entries = {}
    for key, value in pairs(player:GetAttributes()) do
        if type(key) == "string" then
            local style = key:match("^AwakeningProgress_(.+)$")
            if style then
                local stage = tonumber(player:GetAttribute("AwakeningStage_" .. style)) or 1
                local goals = awakeningGoals[style]
                entries[#entries + 1] = {
                    style = style,
                    progress = tonumber(value) or 0,
                    stage = stage,
                    goal = goals and goals[stage] or 0,
                }
            end
        end
    end
    put(awakeningStatus, awakeningLine(entries))
end

-- ESP: client-side ScreenGui boxes/labels for NPCs, players and ProximityPrompts.
local espGui, espPool, espPoolCount, espVisible = nil, {}, 0, 0
local espTargets = { npcs = {}, pets = {}, players = {} }
local espTargetsAt, espPrompts, espPromptScanning, espPromptScanAt = 0, nil, false, 0
local espLastStatus, espLastStatusAt = "", 0

local function espSetStatus(text, now)
    if text == espLastStatus then
        return
    end
    if now and now - espLastStatusAt < 0.5 then
        return
    end
    espLastStatus = text
    espLastStatusAt = now or time()
    put(espStatus, text)
end

local function ensureEspGui()
    if espGui and espGui.Parent then
        return espGui
    end
    local parent = gethui and gethui() or game:GetService("CoreGui")
    local old = parent:FindFirstChild("NSMW_Gakuran_ESP")
    if old then
        old:Destroy()
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NSMW_Gakuran_ESP"
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999
    gui.ResetOnSpawn = false
    gui.Enabled = false
    gui.Parent = parent
    espGui = gui
    return gui
end

local function espEntry(index)
    local e = espPool[index]
    if e then
        return e
    end
    local gui = ensureEspGui()
    if not gui then
        return nil
    end
    local line = Instance.new("Frame")
    line.Name = "Tracer"
    line.AnchorPoint = Vector2.new(0, 0.5)
    line.BackgroundColor3 = Color3.new(1, 1, 1)
    line.BackgroundTransparency = 0.55
    line.BorderSizePixel = 0
    line.Visible = false
    line.ZIndex = 1
    line.Parent = gui
    local box = Instance.new("Frame")
    box.Name = "Box"
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.ZIndex = 2
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Transparency = 0
    stroke.Parent = box
    box.Parent = gui
    local txt = Instance.new("TextLabel")
    txt.Name = "Label"
    txt.BackgroundTransparency = 1
    txt.Visible = false
    txt.ZIndex = 3
    txt.Font = Enum.Font.Code
    txt.TextSize = 13
    txt.TextColor3 = Color3.new(1, 1, 1)
    txt.TextStrokeTransparency = 0.2
    txt.TextStrokeColor3 = Color3.fromRGB(10, 10, 12)
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.TextYAlignment = Enum.TextYAlignment.Bottom
    txt.Size = UDim2.fromOffset(220, 16)
    txt.Parent = gui
    local hpBack = Instance.new("Frame")
    hpBack.Name = "HPBack"
    hpBack.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
    hpBack.BackgroundTransparency = 0.35
    hpBack.BorderSizePixel = 0
    hpBack.Visible = false
    hpBack.ZIndex = 2
    hpBack.Parent = gui
    local hpFill = Instance.new("Frame")
    hpFill.Name = "HPFill"
    hpFill.BackgroundColor3 = Color3.fromRGB(95, 245, 145)
    hpFill.BorderSizePixel = 0
    hpFill.ZIndex = 3
    hpFill.Parent = hpBack
    e = { line = line, box = box, stroke = stroke, text = txt, hpBack = hpBack, hpFill = hpFill }
    espPool[index] = e
    if index > espPoolCount then
        espPoolCount = index
    end
    return e
end

local function espHideFrom(first)
    for i = first, espPoolCount do
        local e = espPool[i]
        if e then
            e.line.Visible = false
            e.box.Visible = false
            e.text.Visible = false
            e.hpBack.Visible = false
        end
    end
end

local function scanEspPrompts()
    if espPromptScanning then
        return
    end
    espPromptScanning = true
    task.spawn(function()
        local found = {}
        for _, desc in ipairs(workspace:GetDescendants()) do
            if desc:IsA("ProximityPrompt") and desc.Enabled then
                local pos = promptWorldPos(desc)
                if pos then
                    local text = desc.ObjectText
                    if type(text) ~= "string" or text == "" then
                        text = desc.ActionText
                    end
                    if type(text) ~= "string" or text == "" then
                        text = desc.Parent and desc.Parent.Name or "Prompt"
                    end
                    found[#found + 1] = {
                        prompt = desc,
                        pos = pos,
                        label = text,
                        window = isWindowPrompt(desc.ActionText, desc.ObjectText),
                    }
                end
            end
        end
        espPrompts = found
        espPromptScanAt = time()
        espPromptScanning = false
    end)
end

local function refreshEspTargets(now)
    if now - espTargetsAt < 0.5 then
        return
    end
    espTargetsAt = now
    local npcs, pets, players = {}, {}, {}
    local npcFolder = workspace:FindFirstChild("NPCs")
    if npcFolder then
        for _, npc in ipairs(npcFolder:GetChildren()) do
            if npc:IsA("Model") then
                local part = npc:FindFirstChild("Head") or npc:FindFirstChild("HumanoidRootPart")
                local hum = npc:FindFirstChildOfClass("Humanoid")
                if part and part:IsA("BasePart") then
                    local canFight = npc:GetAttribute("CanFight") == true
                    local green = npc:GetAttribute("Greenzone") == true
                    local tag = ""
                    if canFight then
                        tag = "fight"
                    end
                    if green then
                        tag = tag == "" and "green" or (tag .. "/green")
                    end
                    local color = Color3.fromRGB(235, 235, 240)
                    if canFight then
                        color = Color3.fromRGB(255, 105, 112)
                    elseif green then
                        color = Color3.fromRGB(255, 205, 112)
                    end
                    npcs[#npcs + 1] = {
                        part = part,
                        hum = hum,
                        category = "NPC",
                        name = npc.Name,
                        tag = tag,
                        color = color,
                    }
                end
            end
        end
    end
    for _, folderName in ipairs({ "Cats", "Dogs" }) do
        local folder = workspace:FindFirstChild(folderName)
        if folder then
            for _, pet in ipairs(folder:GetChildren()) do
                if pet:IsA("Model") then
                    local part = pet:FindFirstChild("HumanoidRootPart")
                        or pet:FindFirstChild("Head")
                        or pet:FindFirstChildWhichIsA("BasePart", true)
                    if part and part:IsA("BasePart") then
                        local petName = pet:GetAttribute("PetName")
                        if type(petName) ~= "string" or petName == "" then
                            petName = pet.Name
                        end
                        local mood = pet:GetAttribute("Mood")
                        pets[#pets + 1] = {
                            part = part,
                            hum = pet:FindFirstChildOfClass("Humanoid"),
                            category = "Pets",
                            name = tostring(petName),
                            tag = type(mood) == "string" and mood or "",
                            color = Color3.fromRGB(255, 160, 220),
                        }
                    end
                end
            end
        end
    end
    for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
        if plr ~= player then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local part = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
            if hum and hum.Health > 0 and part and part:IsA("BasePart") then
                players[#players + 1] = {
                    part = part,
                    hum = hum,
                    category = "Player",
                    name = plr.Name,
                    tag = "",
                    color = Color3.fromRGB(126, 198, 255),
                }
            end
        end
    end
    espTargets = { npcs = npcs, pets = pets, players = players }
end

local function drawEspEntry(index, sp, h, w, text, color, hum, tracer, vp)
    local e = espEntry(index)
    if not e then
        return
    end
    local x, y = sp.X - w * 0.5, sp.Y - h * 0.5
    local z = math.max(2, 120 - index)
    e.box.ZIndex = z
    e.stroke.Color = color
    e.box.Position = UDim2.fromOffset(x, y)
    e.box.Size = UDim2.fromOffset(w, h)
    e.box.Visible = true
    e.text.ZIndex = z + 1
    e.text.Position = UDim2.fromOffset(x, y - 15)
    e.text.Text = text
    e.text.TextColor3 = color
    e.text.Visible = true
    if tracer and espTracerToggle:get_value() then
        local sx, sy = vp.X * 0.5, vp.Y - 8
        local dx, dy = sp.X - sx, sp.Y + h * 0.5 - sy
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1 then
            e.line.Position = UDim2.fromOffset(sx, sy)
            e.line.Size = UDim2.fromOffset(len, 1)
            e.line.Rotation = math.deg(math.atan2(dy, dx))
            e.line.BackgroundColor3 = color
            e.line.Visible = true
        else
            e.line.Visible = false
        end
    else
        e.line.Visible = false
    end
    if hum and hum.Parent and espHealthToggle:get_value() then
        local maxHp = tonumber(hum.MaxHealth) or 100
        local hp = tonumber(hum.Health) or 0
        local ratio = maxHp > 0 and math.clamp(hp / maxHp, 0, 1) or 0
        e.hpBack.ZIndex = z
        e.hpFill.ZIndex = z + 1
        e.hpBack.Position = UDim2.fromOffset(x + w + 4, y)
        e.hpBack.Size = UDim2.fromOffset(3, h)
        e.hpBack.Visible = true
        e.hpFill.Position = UDim2.fromOffset(0, h * (1 - ratio))
        e.hpFill.Size = UDim2.fromOffset(3, math.max(h * ratio, 1))
        e.hpFill.BackgroundColor3 = ratio > 0.5 and Color3.fromRGB(95, 245, 145)
            or (ratio > 0.25 and Color3.fromRGB(255, 210, 75) or Color3.fromRGB(255, 90, 90))
        e.hpFill.Visible = true
    else
        e.hpBack.Visible = false
    end
end

local function espTick(now)
    if not espToggle:get_value() then
        if espVisible > 0 then
            espHideFrom(1)
            espVisible = 0
        end
        if espGui and espGui.Enabled then
            espGui.Enabled = false
        end
        espSetStatus("Off", now)
        return
    end
    local gui = ensureEspGui()
    if not gui then
        espSetStatus("ESP UI unavailable", now)
        return
    end
    if not gui.Enabled then
        gui.Enabled = true
    end
    local cam = workspace.CurrentCamera
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local myPos = root and root.Position or (cam and cam.CFrame.Position)
    if not cam or not myPos then
        return
    end
    if not espPrompts and not espPromptScanning then
        scanEspPrompts()
    end
    if espPrompts and now - espPromptScanAt > 5 and not espPromptScanning then
        scanEspPrompts()
    end
    refreshEspTargets(now)
    local maxDist = tonumber(espDistSlider:get_value()) or 120
    local vp = cam.ViewportSize
    local pxScale = vp.Y / (2 * math.tan(math.rad(cam.FieldOfView) * 0.5))
    local wantNpc = espNpcToggle:get_value()
    local wantPet = espPetToggle:get_value()
    local wantPlayer = espPlayerToggle:get_value()
    local wantPrompt = espPromptToggle:get_value()
    local candidates = {}
    local function addWorld(target)
        local part = target.part
        if not part or not part.Parent then
            return
        end
        local pos = part.Position
        local dist = (pos - myPos).Magnitude
        if dist > maxDist then
            return
        end
        local sp, onScreen = cam:WorldToViewportPoint(pos)
        if not onScreen or sp.Z <= 0 then
            return
        end
        local camDist = math.max((pos - cam.CFrame.Position).Magnitude, 1)
        local h = math.clamp(pxScale * 5.4 / camDist, 18, 260)
        candidates[#candidates + 1] = {
            sp = sp,
            dist = dist,
            h = h,
            w = h * 0.5,
            text = espLabel(target.category, target.name, dist, target.tag),
            color = target.color,
            hum = target.hum,
            tracer = true,
        }
    end
    if wantNpc then
        for _, target in ipairs(espTargets.npcs) do
            addWorld(target)
        end
    end
    if wantPet then
        for _, target in ipairs(espTargets.pets) do
            addWorld(target)
        end
    end
    if wantPlayer then
        for _, target in ipairs(espTargets.players) do
            addWorld(target)
        end
    end
    local shownPrompts = 0
    if wantPrompt and espPrompts then
        local skipWindow = espSkipWindowToggle:get_value()
        local promptCandidates = {}
        for _, entry in ipairs(espPrompts) do
            local prompt = entry.prompt
            if prompt.Parent and prompt.Enabled and not (skipWindow and entry.window) then
                local dist = (entry.pos - myPos).Magnitude
                if dist <= maxDist then
                    local sp, onScreen = cam:WorldToViewportPoint(entry.pos)
                    if onScreen and sp.Z > 0 then
                        promptCandidates[#promptCandidates + 1] = {
                            sp = sp,
                            dist = dist,
                            label = entry.label,
                        }
                    end
                end
            end
        end
        table.sort(promptCandidates, function(a, b)
            return a.dist < b.dist
        end)
        shownPrompts = math.min(#promptCandidates, 60)
        for i = 1, shownPrompts do
            local c = promptCandidates[i]
            candidates[#candidates + 1] = {
                sp = c.sp,
                dist = c.dist,
                h = 10,
                w = 10,
                text = espLabel("Prompt", c.label, c.dist, ""),
                color = Color3.fromRGB(134, 230, 198),
                hum = nil,
                tracer = false,
            }
        end
    end
    table.sort(candidates, function(a, b)
        return a.dist < b.dist
    end)
    local used = 0
    for _, c in ipairs(candidates) do
        used += 1
        drawEspEntry(used, c.sp, c.h, c.w, c.text, c.color, c.hum, c.tracer, vp)
    end
    if espVisible > used then
        espHideFrom(used + 1)
    end
    espVisible = used
    if espPrompts then
        espSetStatus(
            string.format(
                "On · %d NPC · %d pets · %d players · %d prompts",
                wantNpc and #espTargets.npcs or 0,
                wantPet and #espTargets.pets or 0,
                wantPlayer and #espTargets.players or 0,
                shownPrompts
            ),
            now
        )
    else
        espSetStatus("Scanning prompts…", now)
    end
end

clearEsp = function()
    if espGui then
        pcall(function()
            espGui:Destroy()
        end)
        espGui = nil
    end
    espPool, espPoolCount, espVisible = {}, 0, 0
    espPrompts = nil
    espTargets = { npcs = {}, pets = {}, players = {} }
end

game:GetService("RunService").RenderStepped:Connect(function()
    if not running then
        return
    end
    local now = time()
    espTick(now)
    greenTick()
    fightTick(now)
    awakeningTick(now)
    quizTick()
    grindTick(now)
    if not autoPerfect:get_value() then
        if now - statusAt > 1 then
            statusAt = now
            local session = activeSession()
            if session then
                for lane = 1, 8 do
                    releaseLane(session, lane)
                end
                botHeld = {}
            end
            setStatus("Off")
        end
        return
    end
    local session = activeSession()
    if not session then
        if now - statusAt > 1 then
            statusAt = now
            setStatus("Waiting for song… (pick a song manually)")
        end
        return
    end
    local okTime, songTime = pcall(function()
        return session:GetSongTime()
    end)
    if not okTime or type(songTime) ~= "number" then
        return
    end
    local state = sessionState[session]
    if not state then
        state = { pressed = {}, released = {}, pressedAt = {}, offsets = {}, relAt = {}, cursors = {} }
        sessionState[session] = state
    end
    state.pressedAt = state.pressedAt or {}
    state.offsets = state.offsets or {}
    state.relAt = state.relAt or {}
    state.calCorr = state.calCorr or 0
    state.calSamples = state.calSamples or {}
    state.calSum = state.calSum or 0
    state.calSampled = state.calSampled or {}
    local charNow = player.Character
    local instMode = charNow and normalizeMode(charNow:GetAttribute("PlayingInstrument")) or nil
    local presetName = (instMode and presetByInstrument[instMode]) or presetDropdown:get_value()
    local preset = PRESETS[presetName] or PRESETS.Perfect
    local rng = state.rng
    if not rng then
        rng = Random.new()
        state.rng = rng
    end
    local leadSec = (tonumber(leadSlider:get_value()) or 0) / 1000 + state.calCorr
    local laneNotes = session._laneNotes
    if type(laneNotes) ~= "table" then
        if now - statusAt > 1 then
            statusAt = now
            setStatus("Playing · chart unavailable")
        end
        return
    end
    local pressedCount = 0
    -- pass 1: all presses first, so a pending tap release cannot kill a fresh hold
    for laneKey, notes in pairs(laneNotes) do
        if type(notes) == "table" then
            local lane = tonumber(laneKey) or 1
            for _, note in ipairs(notes) do
                if type(note) == "table" and type(note.t) == "number" and note.t + leadSec <= songTime + 0.25 then
                    if state.offsets[note] == nil and not state.pressed[note] then
                        state.offsets[note] = preset.maxOffset > 0 and (rng:NextNumber() * 2 - 1) * preset.maxOffset or 0
                    end
                    local presses = duePresses({ note }, songTime, leadSec, state.pressed, state.released, state.pressedAt, state.offsets, state.relAt)
                    for _, due in ipairs(presses) do
                        local noteLane = tonumber(due.lane) or lane
                        if pressLane(session, noteLane) then
                            state.pressed[due] = true
                            state.pressedAt[due] = songTime
                            local len = tonumber(due.len) or 0
                            if len > 0 and preset.minRel < 1 then
                                local factor = preset.minRel + rng:NextNumber() * (1 - preset.minRel)
                                state.relAt[due] = songTime + len * factor
                            end
                        end
                    end
                end
            end
        end
    end
    -- pass 2: releases, guarded against active holds on the same lane
    for laneKey, notes in pairs(laneNotes) do
        if type(notes) == "table" then
            local lane = tonumber(laneKey) or 1
            for _, note in ipairs(notes) do
                if type(note) == "table" and type(note.t) == "number" and note.t + leadSec <= songTime + 0.25 then
                    local _, releases = duePresses({ note }, songTime, leadSec, state.pressed, state.released, state.pressedAt, state.offsets, state.relAt)
                    for _, due in ipairs(releases) do
                        local noteLane = tonumber(due.lane) or lane
                        local blockedByHold = false
                        for active in pairs(state.pressed) do
                            if
                                active ~= due
                                and not state.released[active]
                                and type(active) == "table"
                                and (tonumber(active.lane) or lane) == noteLane
                                and (tonumber(active.len) or 0) > 0
                                and state.pressedAt[active]
                            then
                                local activeEnd = state.pressedAt[active] + (tonumber(active.len) or 0)
                                if activeEnd > songTime then
                                    blockedByHold = true
                                    break
                                end
                            end
                        end
                        if not blockedByHold and releaseLane(session, noteLane) then
                            state.released[due] = true
                        end
                    end
                    if state.pressed[note] then
                        pressedCount += 1
                    end
                end
            end
        end
    end
    -- auto-calibration: sample initialTiming of bot-pressed resolved notes
    local newSample = false
    for note in pairs(state.pressed) do
        if
            type(note) == "table"
            and note.resolved
            and type(note.initialTiming) == "number"
            and not state.calSampled[note]
        then
            state.calSampled[note] = true
            local samples = state.calSamples
            samples[#samples + 1] = note.initialTiming
            state.calSum += note.initialTiming
            if #samples > 40 then
                state.calSum -= samples[1]
                table.remove(samples, 1)
            end
            newSample = true
        end
    end
    if newSample and #state.calSamples >= 8 then
        state.calCorr = calStep(state.calCorr, state.calSum / #state.calSamples)
    end
    if now - statusAt > 0.5 then
        statusAt = now
        local counts = session._judgeCounts
        local perfect = type(counts) == "table" and tonumber(counts.PERFECT) or 0
        setStatus(string.format(
            "Playing · t=%.1fs · pressed %d · PERFECT %s · %s · cal %+dms",
            songTime,
            pressedCount,
            tostring(perfect),
            tostring(presetDropdown:get_value()),
            math.floor(state.calCorr * 1000 + 0.5)
        ))
    end
end)

return {
    version = version,
    _session = activeSession,
    _preset = function()
        return presetDropdown:get_value()
    end,
    _solveMaths = solveMaths,
    unload = function()
        if running then
            running = false
            ui:unload()
        end
    end,
}
