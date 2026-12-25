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

local function gymPumped(pumpedUntil, now)
    return (tonumber(pumpedUntil) or 0) > now
end

local function greenReleaseAt(shooting, target, lead)
    return (tonumber(shooting) or 0) + (tonumber(target) or 0) - (tonumber(lead) or 0)
end

local function clampSpeed(speed, cap)
    local s, c = tonumber(speed) or 0, tonumber(cap) or 0
    if c <= 0 then
        return s
    end
    return math.min(s, c)
end

local function shootDue(inMode, holding, shooting)
    return inMode == true and holding == true and shooting == nil
end

local function stealDue(inMode, holdingSelf, oppHolding, dist, debounce)
    return inMode == true
        and holdingSelf ~= true
        and oppHolding == true
        and (tonumber(dist) or 999) <= 5
        and debounce ~= true
end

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

local function espLabel(category, name, dist, tag, hp, maxHp)
    local text = string.format("[%s] %s | %dm", tostring(category), tostring(name), math.floor((tonumber(dist) or 0) + 0.5))
    local max = tonumber(maxHp)
    if type(hp) == "number" and max and max > 0 then
        text = text .. string.format(" · %dhp", math.max(math.floor(hp), 0))
    end
    if type(tag) == "string" and tag ~= "" then
        text = text .. " · " .. tag
    end
    return text
end

local function isWindowPrompt(action, objectText)
    local a = string.lower(tostring(action or ""))
    local o = string.lower(tostring(objectText or ""))
    return a:find("window", 1, true) ~= nil or o:find("window", 1, true) ~= nil
end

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
    assert(espLabel("NPC", "Daiki", 12.4, "fight", 85.7, 100) == "[NPC] Daiki | 12m · 85hp · fight")
    assert(espLabel("Pets", "koro", 2, "", nil, 100) == "[Pets] koro | 2m")
    assert(clampSpeed(200, 150) == 150 and clampSpeed(50, 150) == 50 and clampSpeed(90, 0) == 90)
    assert(shootDue(true, true, nil) and not shootDue(true, true, 1.5) and not shootDue(false, true, nil))
    assert(stealDue(true, false, true, 4, false))
    assert(not stealDue(true, true, true, 4, false))
    assert(not stealDue(true, false, false, 4, false))
    assert(not stealDue(true, false, true, 9, false))
    assert(not stealDue(true, false, true, 4, true))
    assert(not stealDue(false, false, true, 4, false))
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

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")
local HttpService = game:GetService("HttpService")

local S = {
    grindBusy = false, grindRetry = 0, gymNext = 0, watcherAt = 0, pityNote = 0,
    vendNext = 0, bChecked = 0, bInst = nil, songNext = 0, songBusy = false, quizNext = 0,
    fmBlockUntil = 0, fmEquip = 0, fmFace = 0, fmHeavy = 0, fmEvasive = 0, fmTp = 0,
    awkAt = 0, reviveNext = 0, reviveBusy = false, bNext = { mode = 0, shoot = 0, steal = 0 },
    codesDone = {}, clientInst = nil, clientCheckedAt = 0, renderConn = nil,
    espTargets = { npcs = {}, pets = {}, players = {} },
}
local library = assert(getgenv().NSMW_GUI, "Load Gakuran through loader.luau")
local player = Players.LocalPlayer
local version = "0.10.0"
local running = true
local clearEsp
local cleanupMovement
local startSongNow
local ui = library.new({
    title = "natsumiworld. · Gakuran",
    config_path = "NSMW_UI/gakuran.json",
    intro_duration = 0,
    on_unload = function()
        running = false
        if S.renderConn then
            S.renderConn:Disconnect()
            S.renderConn = nil
        end
        if clearEsp then
            clearEsp()
        end
        if cleanupMovement then
            cleanupMovement()
        end
    end,
})
local rhythmTab = ui:create_tab("Rhythm", "file:bolt", "Main")
local grindTab = ui:create_tab("Grind", "file:settings", "Main")
local statsTab = ui:create_tab("Progression", "file:panels", "Main")
local function label(group, title)
    return group:create_label({ title = title, text = "—" })
end
local rowText = setmetatable({}, { __mode = "k" })
local function put(row, text)
    if rowText[row] == text then
        return
    end
    rowText[row] = text
    -- labels die on unload; a dead row must never kill a tick mid-flight
    pcall(function()
        if row:get_text() ~= text then
            row:set_text(text)
        end
    end)
end
local function firePrompt(prompt)
    if type(fireproximityprompt) ~= "function" or not prompt then
        return false
    end
    return pcall(fireproximityprompt, prompt, 1)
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

local W = {}
W.rg = rhythmTab:create_group("Auto Play", "left")
W.autoPerfect = toggle(W.rg, "AutoPerfectRhythm", "Auto perfect rhythm", false)
W.lead = slider(W.rg, "RhythmLeadMs", "Timing lead", -80, 80, 0, "ms")
W.presetByInst = {}
W.preset = W.rg:create_dropdown("RhythmPreset", {
    title = "Preset",
    options = { "Perfect", "Human", "Chill" },
    default = "Perfect",
    callback = function(value)
        local char = player.Character
        local mode = char and normalizeMode(char:GetAttribute("PlayingInstrument"))
        if mode and PRESETS[value] then
            W.presetByInst[mode] = value
        end
    end,
})
W.playAnywhere = toggle(W.rg, "AutoPlayAnywhere", "Play anywhere (auto-start song)", false)
W.songId = input(W.rg, "SongId", "Song id (empty = first playable)", "115")
W.rg:create_button({
    title = "Start song now",
    button_text = "Play",
    callback = function()
        if startSongNow then
            startSongNow()
        end
    end,
})
W.rhythmInfo = rhythmTab:create_group("Status & Info", "right")
W.rhythmStatus = label(W.rhythmInfo, "Rhythm status")
put(W.rhythmStatus, "Off")
W.rhythmInfo:create_label({
    title = "How it works",
    text = "Presses lanes directly from the rhythm session chart (_laneNotes). Play anywhere auto-picks the nearest world instrument, then starts the song. Preset saves per instrument.",
})

W.cg = grindTab:create_group("Class & Gym", "left")
W.autoClass = toggle(W.cg, "AutoClass", "Auto class (Go + sit)", false)
W.classStatus = label(W.cg, "Class status")
put(W.classStatus, "Off")
W.autoGym = toggle(W.cg, "AutoGym", "Auto gym (rep until pumped)", false)
W.gymStatus = label(W.cg, "Gym status")
put(W.gymStatus, "Off")
W.autoQuiz = toggle(W.cg, "AutoQuiz", "Auto quiz (accept + answer)", false)
W.quizStatus = label(W.cg, "Quiz status")
put(W.quizStatus, "Off")
W.cg:create_label({
    title = "Notes",
    text = "Class: press Go, sit on a free seat. Gym: sit at a station and repeat reps until 20 (10 min buff). Quiz: accepts offers, solves Maths/Science, learns Sheet answers.",
})
W.wg = grindTab:create_group("Pets & Vending", "left")
W.autoPet = toggle(W.wg, "AutoPet", "Auto pet (nearest cat/dog)", false)
W.petStatusRow = label(W.wg, "Pet action")
put(W.petStatusRow, "Off")
W.autoVending = toggle(W.wg, "AutoVending", "Auto vending (browse + buy first)", false)
W.vendingStatus = label(W.wg, "Vending status")
put(W.vendingStatus, "Off")
W.wg:create_label({
    title = "Notes",
    text = "Pet: fire nearest PetPrompt. Vending: browse machine, buy first item.",
})
W.combatGroup = grindTab:create_group("Combat & Job", "right")
W.autoFight = toggle(W.combatGroup, "AutoFight", "Auto combat (stance + M1 + skills)", false)
W.fightStatus = label(W.combatGroup, "Fight status")
put(W.fightStatus, "Off")
W.awakeningStatus = label(W.combatGroup, "Awakening tracker")
W.autoJob = toggle(W.combatGroup, "AutoJob", "Auto job (Indeed + prompts)", false)
W.jobStatus = label(W.combatGroup, "Job status")
put(W.jobStatus, "Off")
W.autoGreen = toggle(W.combatGroup, "AutoGreenBasket", "Auto green basketball release", false)
W.greenStatus = label(W.combatGroup, "Basket status")
put(W.greenStatus, "Off")
W.equip = toggle(W.combatGroup, "AutoEquip", "Auto equip stance", false)
W.m1 = toggle(W.combatGroup, "AutoM1", "Auto M1 (hold)", false)
W.m2 = toggle(W.combatGroup, "AutoM2", "Auto M2 (heavy)", false)
W.m2Int = slider(W.combatGroup, "M2Interval", "M2 interval", 1, 10, 3, "s")
W.parry = toggle(W.combatGroup, "AutoParry", "Auto parry (block on swing)", false)
W.dodge = toggle(W.combatGroup, "AutoDodge", "Auto dodge (evasive on hit)", false)
W.camLock = toggle(W.combatGroup, "CameraLock", "Camera aim lock", false)
W.revive = toggle(W.combatGroup, "AutoRevive", "Auto revive (Downed players)", false)
W.reviveStatus = label(W.combatGroup, "Revive status")
put(W.reviveStatus, "Off")
W.basketMode = toggle(W.combatGroup, "AutoBasketMode", "Auto basketball mode (enter on court)", false)
W.shoot = toggle(W.combatGroup, "AutoShoot", "Auto shoot (start + green release)", false)
W.steal = toggle(W.combatGroup, "AutoSteal", "Auto steal (ball handler nearby)", false)
W.combatGroup:create_label({
    title = "Notes",
    text = "Fight: nearest living CanFight NPC outside greenzone. Uses direct combat modules (desktop + mobile): stance, M1 hold, heavy, block/parry, evasive. Job: phone → INDEED → apply → prompts. Basket: release at ShootTarget.",
})
W.espGroup = grindTab:create_group("ESP", "right")
W.esp = toggle(W.espGroup, "ESP", "ESP (client-side)", false)
W.espDist = slider(W.espGroup, "ESPDistance", "ESP distance", 30, 500, 120, " studs")
W.espNpc = toggle(W.espGroup, "ESPNPC", "ESP NPCs", true)
W.espPets = toggle(W.espGroup, "ESPPets", "ESP Pets", true)
W.espPlayers = toggle(W.espGroup, "ESPPlayers", "ESP Players", true)
W.espPromptsT = toggle(W.espGroup, "ESPPrompts", "ESP Prompts", true)
W.espTracer = toggle(W.espGroup, "ESPTracer", "ESP tracer lines", true)
W.espHealth = toggle(W.espGroup, "ESPHealth", "ESP health bars", true)
W.espSkipWindow = toggle(W.espGroup, "ESPSkipWindow", "Skip window prompts", true)
W.espStatus = label(W.espGroup, "ESP status")
put(W.espStatus, "Off")
W.espGroup:create_label({
    title = "Notes",
    text = "Client-side boxes + labels: [NPC], [Pets], [Player], [Prompt] with name and distance. Toggle categories, distance, tracers, health bars, and window-prompt filter.",
})
W.moveGroup = grindTab:create_group("Movement", "right")
W.antiFling = toggle(W.moveGroup, "AntiFling", "Anti-fling (velocity cap)", false)
W.wsOn = toggle(W.moveGroup, "WalkSpeedOn", "WalkSpeed", false)
W.ws = slider(W.moveGroup, "WalkSpeed", "Walk speed", 16, 250, 50, "")
W.fly = toggle(W.moveGroup, "Fly", "Fly (Space up / Shift down)", false)
W.flySpeed = slider(W.moveGroup, "FlySpeed", "Fly speed", 10, 200, 60, "")
W.moveStatus = label(W.moveGroup, "Movement status")
put(W.moveStatus, "Off")
W.moveGroup:create_button({
    title = "Server hop",
    button_text = "Hop",
    callback = function()
        task.spawn(function()
            local ts = game:GetService("TeleportService")
            local from = game.JobId
            for attempt = 1, 5 do
                put(W.moveStatus, "Hop attempt " .. attempt .. "…")
                local ok = pcall(function()
                    ts:Teleport(game.PlaceId, player)
                end)
                if not ok then
                    put(W.moveStatus, "Hop failed (attempt " .. attempt .. ")")
                    return
                end
                task.wait(2)
                if game.JobId ~= from then
                    return
                end
            end
            put(W.moveStatus, "Hop: same server after 5 tries")
        end)
    end,
})

W.prog = statsTab:create_group("Reroll", "left")
W.autoReroll = toggle(W.prog, "AutoReroll", "Auto reroll (uses reroll balance)", false)
W.rerollTrack = W.prog:create_dropdown("RerollTrack", {
    title = "Reroll track",
    options = { "FightStyle", "Uniform", "Face", "Deck", "LastName" },
    default = "FightStyle",
})
W.rerollStop = slider(W.prog, "RerollStop", "Stop at pity", 1, 100, 100, "%")
W.pityWatch = toggle(W.prog, "PityWatch", "Pity watcher", true)
W.pityStatus = label(W.prog, "Pity status")
W.progExtra = statsTab:create_group("Codes & Dorm", "right")
W.autoCodes = toggle(W.progExtra, "AutoCodes", "Auto redeem codes", false)
W.codesInput = input(W.progExtra, "CodesList", "Codes (comma separated)", "CODE1,CODE2")
W.codesStatus = label(W.progExtra, "Codes status")
put(W.codesStatus, "Off")
W.autoDorm = toggle(W.progExtra, "AutoDorm", "Auto dorm apply", false)
W.dormRoom = W.progExtra:create_dropdown("DormRoom", {
    title = "Dorm room",
    options = { "Default", "Delinquent", "Otaku", "Luxury" },
    default = "Default",
})
W.dormStatus = label(W.progExtra, "Dorm status")
put(W.dormStatus, "Off")
W.trackers = statsTab:create_group("Trackers", "left")
W.clubStatus = label(W.trackers, "Club status")
W.petStatus = label(W.trackers, "Pet bonds")

local function resolveClientModule()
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

local function getClient()
    -- re-validate periodically: after a rejoin Get() hands back a fresh instance
    -- and the cached one would point at a dead session forever
    local now = time()
    if S.clientInst and now - S.clientCheckedAt < 5 then
        return S.clientInst
    end
    S.clientCheckedAt = now
    S.cm = resolveClientModule() or S.cm
    if S.cm and type(S.cm.Get) == "function" then
        local ok, inst = pcall(function()
            return S.cm:Get()
        end)
        if ok and type(inst) == "table" then
            S.clientInst = inst
            return inst
        end
    end
    return S.clientInst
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
local statusAt = 0

local function setStatus(text)
    put(W.rhythmStatus, text)
end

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

local function tryPickupInstrument()
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    local items = workspace:FindFirstChild("Items")
    if not items then
        return false
    end
    local bestPrompt, bestPos, bestDist
    for _, model in ipairs(items:GetChildren()) do
        if model:IsA("Model") and normalizeMode(model.Name) then
            local part = model:FindFirstChild("body") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
            for _, desc in ipairs(model:GetDescendants()) do
                if desc:IsA("ProximityPrompt") and desc.Enabled and desc.ActionText == "Pick up" then
                    local pos = (part and part.Position) or promptWorldPos(desc)
                    if pos then
                        local dist = (pos - root.Position).Magnitude
                        if not bestDist or dist < bestDist then
                            bestPrompt, bestPos, bestDist = desc, pos, dist
                        end
                    end
                    break
                end
            end
        end
    end
    if not bestPrompt then
        return false
    end
    if bestDist > 3.5 then
        root.CFrame = CFrame.new(bestPos + Vector3.new(0, 3, 0))
        task.wait(0.35)
        if (bestPos - root.Position).Magnitude > 4 then
            root.CFrame = CFrame.new(bestPos + Vector3.new(0, 3, 0))
            task.wait(0.35)
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum.Sit = true
        end)
    end
    task.wait(0.3)
    local fired = firePrompt(bestPrompt)
    task.wait(1)
    local mode = normalizeMode(char:GetAttribute("PlayingInstrument"))
    local equipped = char:GetAttribute("ItemEquipped") ~= nil
    return fired and (mode ~= nil or equipped)
end

startSongNow = function()
    local inst = getClient()
    local target = (inst and type(inst.StartPlay) == "function" and inst) or S.cm
    if not target or type(target.StartPlay) ~= "function" then
        setStatus("Play anywhere: rhythm client not ready")
        return false
    end
    local okBusy, busy = pcall(function()
        return target:Busy()
    end)
    if okBusy and busy == true then
        setStatus("Play anywhere: busy (song ending?)")
        return false
    end
    local okPlaying, playing = pcall(function()
        return target:IsPlaying()
    end)
    if okPlaying and playing == true then
        setStatus("Play anywhere: already playing")
        return false
    end
    local charNow = player.Character
    if not (charNow and normalizeMode(charNow:GetAttribute("PlayingInstrument"))) then
        local okHeld, heldInfos = pcall(function()
            return target:ListPlayableSongInfosForHeld()
        end)
        if okHeld and type(heldInfos) == "table" and #heldInfos == 0 then
            local okPickup = pcall(tryPickupInstrument)
            if not okPickup then
                setStatus("Play anywhere: hold an instrument first")
                return false
            end
            task.wait(0.6)
        end
    end
    local songId = W.songId:get_value()
    if type(songId) ~= "string" or songId:gsub("%s+", "") == "" then
        songId = nil
        local okInfos, infos = pcall(function()
            return target:ListPlayableSongInfosForHeld()
        end)
        if okInfos and type(infos) == "table" and type(infos[1]) == "table" then
            songId = infos[1].id
        end
        if not songId then
            local okIds, ids = pcall(function()
                return target:ListSongIds()
            end)
            if okIds and type(ids) == "table" then
                songId = ids[1]
            end
        end
    end
    if type(songId) ~= "string" and type(songId) ~= "number" then
        setStatus("Play anywhere: no song id available")
        return false
    end
    local modeNow = charNow and normalizeMode(charNow:GetAttribute("PlayingInstrument"))
    local okStart = pcall(function()
        if modeNow then
            return target:StartPlay(songId, modeNow)
        end
        return target:StartPlay(songId)
    end)
    setStatus("Play anywhere: start " .. tostring(songId) .. (okStart and " sent" or " failed"))
    return okStart
end

local function autoplayTick(now)
    if not W.playAnywhere:get_value() then
        return
    end
    if S.songBusy then
        return
    end
    now = now or time()
    if S.songNext and now < S.songNext then
        return
    end
    S.songNext = now + 1.5
    S.songBusy = true
    task.spawn(function()
        local ok, err = pcall(startSongNow)
        if not ok then
            setStatus("Play anywhere: " .. tostring(err):sub(1, 60))
        end
        S.songBusy = false
    end)
end

local function cachedScan(slot, ttl, fn)
    if slot.cache and time() - slot.at > ttl then
        slot.cache, slot.started = nil, false
    end
    if slot.cache or slot.started then
        return slot.cache
    end
    slot.started = true
    task.spawn(function()
        slot.cache = fn()
        slot.at = time()
    end)
    return nil
end

local seatCache = {}
local function scanClassSeats()
    return cachedScan(seatCache, 30, function()
        local seats = {}
        for _, desc in ipairs(workspace:GetDescendants()) do
            if desc:IsA("Seat") and desc:GetFullName():lower():find("class") then
                seats[#seats + 1] = desc
                if #seats >= 40 then
                    break
                end
            end
        end
        return seats
    end)
end

local pc = {}
local function scanPrompts()
    return cachedScan(pc, 30, function()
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
        return found
    end)
end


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

local qb = { bank = {}, loaded = false }
local QUIZ_BANK_PATH = "NSMW_UI/gakuran_quizbank.json"
local function loadQuizBank()
    if qb.loaded then
        return
    end
    qb.loaded = true
    if type(readfile) ~= "function" then
        return
    end
    local ok, raw = pcall(readfile, QUIZ_BANK_PATH)
    if not ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local okDec, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if okDec and type(data) == "table" then
        qb.bank = data
    end
end
local function saveQuizBank()
    if type(writefile) ~= "function" then
        return
    end
    local ok, raw = pcall(function()
        return HttpService:JSONEncode(qb.bank)
    end)
    if not ok then
        return
    end
    if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("NSMW_UI") then
        pcall(makefolder, "NSMW_UI")
    end
    pcall(writefile, QUIZ_BANK_PATH, raw)
end

local function setQuizStatus(text)
    put(W.quizStatus, text)
end
local function getQuizService()
    if not S.quizMod then
        S.quizMod = hotUnitModule("MinigameServiceClient")
    end
    return S.quizMod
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
                S.quizRecipe = table.clone(payload.Recipe)
                S.quizRecipeRound = tonumber(payload.Round) or self.Round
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
                    if qb.bank[q.Text] ~= answer then
                        qb.bank[q.Text] = answer
                        saveQuizBank()
                    end
                end
            end
            return origChecked(self, payload)
        end
    end
end

local function quizTick(now)
    if not W.autoQuiz:get_value() then
        setQuizStatus("Off")
        return
    end
    now = now or time()
    if now < S.quizNext then
        return
    end
    S.quizNext = now + 0.15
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
    if S.quizActive ~= active then
        S.quizActive = active
        S.quizPicked, S.quizRound, S.quizRecipe, S.quizRecipeRound = nil, nil, nil, nil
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
            if S.quizRecipe and S.quizRecipeRound and S.quizRound ~= S.quizRecipeRound then
                local round = S.quizRecipeRound
                local ok = pcall(function()
                    for _, id in ipairs(S.quizRecipe) do
                        active:PickBottle(id)
                    end
                    active:SubmitRound()
                end)
                S.quizRound = round
                setQuizStatus("Science: round " .. tostring(round) .. (ok and " submitted" or " failed"))
            elseif not S.quizRecipe then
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
    if index <= 0 or S.quizPicked == index then
        return
    end
    local q = active.Questions and active.Questions[index]
    if type(q) ~= "table" or type(q.Choices) ~= "table" or #q.Choices == 0 then
        return
    end
    local pick
    if subject == "Maths" then
        pick = solveMaths(q.Text, q.Choices) or sheetChoice(q.Text, q.Choices, qb.bank)
    else
        pick = sheetChoice(q.Text, q.Choices, qb.bank)
    end
    local known = pick ~= nil
    if not pick then
        pick = math.random(1, #q.Choices)
    end
    local ok = pcall(function()
        active:Pick(pick)
    end)
    if ok then
        S.quizPicked = index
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
            put(W.jobStatus, "Indeed: APPLY clicked · " .. tostring(titleLabel.Text))
        elseif statusLabel and statusLabel.Text ~= "" then
            put(W.jobStatus, "Indeed: " .. tostring(statusLabel.Text):sub(1, 60))
        end
        return
    end
    if listVisible then
        local listFrame = listPage:FindFirstChild("ListFrame", true)
        local row = listFrame and listFrame:FindFirstChild("ShiftRow_1")
        if row then
            pressButton(row)
            put(W.jobStatus, "Indeed: opening first posting…")
        end
        return
    end
    local indeedBtn = phone:FindFirstChild("INDEED", true)
    if indeedBtn and indeedBtn:IsA("GuiObject") and indeedBtn.Visible then
        pressButton(indeedBtn)
        put(W.jobStatus, "Indeed: opened app")
        return
    end
    local menuBtn = phone:FindFirstChild("HomeMenuButton", true)
    if menuBtn and menuBtn:IsA("GuiObject") and menuBtn.Visible then
        pressButton(menuBtn)
        put(W.jobStatus, "Indeed: opening menu…")
    end
end
local function watcherTick(now)
    if now - S.watcherAt < 2 then
        return
    end
    S.watcherAt = now
    local wantPity = W.pityWatch:get_value()
    local wantReroll = W.autoReroll:get_value()
    if (wantPity or wantReroll) and not S.pityTracks then
        local ok, mod = pcall(function()
            return require(RS.Shared.Config.RerollPityConfig)
        end)
        if ok and type(mod) == "table" and type(mod.GetTracks) == "function" then
            local okTracks, tracks = pcall(mod.GetTracks)
            if okTracks and type(tracks) == "table" then
                S.pityTracks = tracks
            end
        end
    end
    if wantPity and S.pityTracks then
        local bestId, bestCount, bestThreshold, bestRatio = nil, 0, 1, -1
        for _, track in ipairs(S.pityTracks) do
            local threshold = tonumber(track.Threshold) or 0
            local count = tonumber(player:GetAttribute("PityCount_" .. tostring(track.Id))) or 0
            if threshold > 0 and count / threshold > bestRatio then
                bestId, bestCount, bestThreshold, bestRatio = track.Id, count, threshold, count / threshold
            end
        end
        if bestId then
            put(W.pityStatus, string.format("%s %d/%d (%.0f%%)", tostring(bestId), bestCount, bestThreshold, bestRatio * 100))
            if bestRatio >= 0.9 and now - S.pityNote > 300 then
                S.pityNote = now
                ui:notify({ type = "info", text = "Pity near guaranteed: " .. tostring(bestId) .. " " .. bestCount .. "/" .. bestThreshold })
            end
        else
            put(W.pityStatus, "No pity track")
        end
    end
    local pgNow = player:FindFirstChildOfClass("PlayerGui")
    if wantReroll then
        local stats = pgNow and pgNow:FindFirstChild("StatsScreenGui")
        local balanceLabel = stats and stats:FindFirstChild("RerollBalance", true)
        local balance = balanceLabel and tonumber(balanceLabel.Text:match("(%d+)")) or 0
        local trackId = tostring(W.rerollTrack:get_value())
        local trackDef
        if S.pityTracks then
            for _, track in ipairs(S.pityTracks) do
                if track.Id == trackId then
                    trackDef = track
                    break
                end
            end
        end
        local count = tonumber(player:GetAttribute("PityCount_" .. trackId)) or 0
        local threshold = trackDef and (tonumber(trackDef.Threshold) or 0) or 0
        local stopAt = threshold * (tonumber(W.rerollStop:get_value()) or 100) / 100
        if balance > 0 and threshold > 0 and count < stopAt then
            local chip = stats and stats:FindFirstChild("PityChip_" .. trackId, true)
            if chip and chip:IsA("TextButton") and pressButton(chip) then
                put(W.pityStatus, string.format("Rolled %s · left %d · pity %d/%d", trackId, balance, count, threshold))
            end
        end
    end
    if W.autoJob:get_value() then
        indeedFlow()
    end
    if W.autoCodes:get_value() and pgNow then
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
            local listText = W.codesInput:get_value()
            if box and type(listText) == "string" and listText ~= "" then
                S.codesDone = S.codesDone or {}
                for code in listText:gmatch("[^,]+") do
                    local trimmed = code:gsub("^%s+", ""):gsub("%s+$", "")
                    if trimmed ~= "" and not S.codesDone[trimmed] then
                        S.codesDone[trimmed] = true
                        box.Text = trimmed
                        if hitbox then
                            pressButton(hitbox)
                        end
                        pcall(function()
                            firesignal(box.FocusLost, true)
                        end)
                        put(W.codesStatus, "Redeemed attempt: " .. trimmed)
                        break
                    end
                end
            end
        end
    end
    if W.autoDorm:get_value() and pgNow then
        local dormGui = pgNow:FindFirstChild("DormPanel")
        if dormGui and dormGui.Enabled then
            local want = tostring(W.dormRoom:get_value())
            for _, desc in ipairs(dormGui:GetDescendants()) do
                if desc:IsA("TextLabel") and desc.Text == want then
                    local node = desc.Parent
                    while node and not (node:IsA("TextButton") and node.Name == "Body") and node ~= dormGui do
                        node = node.Parent
                    end
                    if node and node:IsA("TextButton") and pressButton(node) then
                        put(W.dormStatus, "Dorm: applied " .. want)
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
                        put(W.jobStatus, guiName .. ": " .. tostring(desc.Text):sub(1, 60))
                        break
                    end
                end
            end
        end
    end
    put(W.clubStatus, "XP " .. tostring(player:GetAttribute("ClubXp") or 0) .. " · Points " .. tostring(player:GetAttribute("ClubPoints") or 0))
    local bonds = player:GetAttribute("PetBonds")
    put(W.petStatus, "Bonds: " .. (type(bonds) == "string" and bonds ~= "" and bonds or "—"))
end

local vendCache = {}
local function scanVending()
    return cachedScan(vendCache, 30, function()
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
        return found
    end)
end

local function grindTick(now)
    if S.grindBusy or now < S.grindRetry then
        return
    end
    watcherTick(now)
    local wantClass = W.autoClass:get_value()
    local wantPrompts = W.autoJob:get_value()
    local wantGym = W.autoGym:get_value()
    local wantPet = W.autoPet:get_value()
    local wantVending = W.autoVending:get_value()
    if not wantClass and not wantPrompts and not wantGym and not wantPet and not wantVending then
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not humanoid then
        return
    end
    S.grindBusy = true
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
                put(W.classStatus, "Class: Go pressed · " .. how)
            elseif humanoid.Sit then
                put(W.classStatus, "Class: seated, waiting for lesson")
            else
                local seats = scanClassSeats()
                if not seats then
                    put(W.classStatus, "Class: scanning seats…")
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
                        put(W.classStatus, "Class: sit " .. tostring(okSit) .. " (" .. math.floor(bestDist) .. " studs)")
                    else
                        put(W.classStatus, "Class: no free classroom seat found")
                    end
                end
            end
        end
        if wantGym then
            local serverNow = workspace:GetServerTimeNow()
            local pumpedUntil = player:GetAttribute("GymPumpedUntil")
            if gymPumped(pumpedUntil, serverNow) then
                put(W.gymStatus, string.format("Pumped · %ds left", math.floor(pumpedUntil - serverNow + 0.5)))
                if humanoid.Sit then
                    pcall(function()
                        humanoid.Sit = false
                    end)
                end
                S.gymSeat = nil
            else
                local station = S.gymSeat
                if station and (not station.Parent or not station:FindFirstChild("GymRepPrompt", true)) then
                    station = nil
                    S.gymSeat = nil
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
                        S.gymSeat = best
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
                        put(W.gymStatus, "Gym: no station found")
                    end
                end
                if station then
                    local prompt = station:FindFirstChild("GymRepPrompt", true)
                    local seated = player:GetAttribute("GymSeat_" .. station.Name) == true
                    if prompt and prompt.Enabled and seated then
                        if now >= S.gymNext then
                            local okFire = firePrompt(prompt)
                            S.gymNext = now + 0.85
                            put(
                                W.gymStatus,
                                string.format(
                                    "Rep %d/20 · %s",
                                    tonumber(player:GetAttribute("GymReps")) or 0,
                                    okFire and "fired" or "fail"
                                )
                            )
                        end
                    elseif humanoid.Sit then
                        put(W.gymStatus, "Gym: seated, waiting prompt…")
                    else
                        put(W.gymStatus, "Gym: sitting…")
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
                local okFire = firePrompt(prompt)
                put(
                    W.petStatusRow,
                    string.format(
                        "Pet %s · %s · %d studs",
                        tostring(prompt.ObjectText),
                        okFire and "fired" or "fail",
                        math.floor(bestDist)
                    )
                )
            else
                put(W.petStatusRow, "Pet: all pets capped (24) or none found")
            end
        end
        if wantVending then
            local pgNow = player:FindFirstChildOfClass("PlayerGui")
            local vg = pgNow and pgNow:FindFirstChild("VendingMachineGui")
            if vg and vg.Enabled then
                if now >= S.vendNext then
                    local buy
                    for _, desc in ipairs(vg:GetDescendants()) do
                        if desc:IsA("TextButton") and desc.Visible and desc.Text == "押す" then
                            buy = desc
                            break
                        end
                    end
                    if buy then
                        local okBuy = pressButton(buy)
                        S.vendNext = now + 3
                        put(W.vendingStatus, "Vending: buy " .. (okBuy and "ok" or "fail"))
                    else
                        put(W.vendingStatus, "Vending: open, no item button")
                    end
                end
            else
                local spots = scanVending()
                if not spots then
                    put(W.vendingStatus, "Vending: scanning machines…")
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
                        local okFire = firePrompt(best.prompt)
                        put(W.vendingStatus, "Vending: browse " .. (okFire and "fired" or "fail"))
                    else
                        put(W.vendingStatus, "Vending: no machine found")
                    end
                end
            end
        end
        if wantPrompts then
            local prompts = scanPrompts()
            if not prompts then
                put(W.jobStatus, "Scanning prompts…")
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
                    local okFire = firePrompt(best.prompt)
                    put(W.jobStatus, string.format("%s prompt · %s · %d studs", best.kind, okFire and "fired" or "fire failed", math.floor(bestDist)))
                else
                    put(W.jobStatus, "Job/club/pet: no prompt found")
                end
            end
        end
        S.grindBusy = false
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
        S.grindRetry = time() + retryDelay
    end)
end

local function getBasketClient()
    local now = time()
    if S.bInst and now - S.bChecked < 5 then
        return S.bInst
    end
    S.bChecked = now
    local mod = hotUnitModule("BasketballServiceClient")
    if not mod or type(mod.Get) ~= "function" then
        return S.bInst
    end
    local okGet, client = pcall(function()
        return mod:Get()
    end)
    if okGet and type(client) == "table" then
        S.bInst = client
        return client
    end
    return S.bInst
end

local function greenTick(now)
    now = now or time()
    local anyOn = W.autoGreen:get_value()
        or W.shoot:get_value()
        or W.steal:get_value()
        or W.basketMode:get_value()
    if not anyOn then
        S.gShot, S.gRel, S.gRelAt = nil, nil, nil
        put(W.greenStatus, "Off")
        return
    end
    local client = getBasketClient()
    if not client then
        put(W.greenStatus, "Basket: client not found")
        return
    end
    local props = client._properties
    if not props then
        put(W.greenStatus, "Basket: waiting for court")
        return
    end
    local function call(fn, ...)
        local args = { ... }
        local ok, v = pcall(function()
            return client[fn](client, table.unpack(args))
        end)
        return ok and v or nil
    end
    local inMode = call("IsBasketballMode") == true
    local holding = call("IsHoldingBall") == true
    local canToggle = call("CanToggleMode") == true
    local shooting = props:GetAttribute("Shooting")
    local target = props:GetAttribute("ShootTarget")
    if type(shooting) == "number" and type(target) == "number" and target > 0 then
        local releaseNow = function()
            local t = workspace:GetServerTimeNow()
            local ok = pcall(function()
                if type(client._sendShoot) == "function" then
                    client:_sendShoot(false)
                elseif type(client._releaseShot) == "function" then
                    client:_releaseShot(t)
                end
            end)
            put(W.greenStatus, string.format("Released %.3fs · target %.3fs · %s", t - shooting, target, ok and "ok" or "fail"))
        end
        if S.gShot ~= shooting then
            S.gShot = shooting
            S.gRel = nil
            S.gRelAt = greenReleaseAt(shooting, target, 0.008)
            local delay = S.gRelAt - workspace:GetServerTimeNow()
            put(W.greenStatus, string.format("Shot · target %.3fs · %+.0fms", target, delay * 1000))
            if W.autoGreen:get_value() then
                task.delay(math.max(0, delay), function()
                    if S.gShot ~= shooting or S.gRel == shooting then
                        return
                    end
                    S.gRel = shooting
                    releaseNow()
                end)
            end
        elseif W.autoGreen:get_value() and S.gRel ~= shooting and S.gRelAt and workspace:GetServerTimeNow() >= S.gRelAt then
            S.gRel = shooting
            releaseNow()
        end
        return
    end
    if S.gShot then
        S.gShot, S.gRel, S.gRelAt = nil, nil, nil
    end
    local acted = false
    if W.basketMode:get_value() and not inMode and canToggle and now >= S.bNext.mode then
        S.bNext.mode = now + 2
        call("RequestMode")
        put(W.greenStatus, "Basket: entering mode…")
        acted = true
    end
    if not acted and W.steal:get_value() and inMode and not holding then
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root then
            local stealName, stealDist
            for _, other in ipairs(Players:GetPlayers()) do
                if other ~= player then
                    local ochar = other.Character
                    local oroot = ochar and ochar:FindFirstChild("HumanoidRootPart")
                    if ochar and oroot and ochar:GetAttribute("BasketballHoldingBall") == true then
                        local dist = (oroot.Position - root.Position).Magnitude
                        if not stealDist or dist < stealDist then
                            stealName, stealDist = other.Name, dist
                        end
                    end
                end
            end
            if stealName and stealDue(inMode, holding, true, stealDist, props:GetAttribute("StealDebounce") == true) and now >= S.bNext.steal then
                S.bNext.steal = now + 0.9
                call("RequestSteal")
                put(W.greenStatus, "Steal vs " .. stealName .. " · " .. math.floor(stealDist) .. " studs")
                acted = true
            end
        end
    end
    if not acted and W.shoot:get_value() and shootDue(inMode, holding, shooting) and now >= S.bNext.shoot then
        S.bNext.shoot = now + 1
        local okReq = pcall(function()
            return client:RequestShoot("Press")
        end)
        if not okReq then
            pcall(function()
                client:_sendShoot(true)
            end)
        end
        put(W.greenStatus, "Auto shoot pressed")
        acted = true
    end
    if not acted then
        if inMode and holding then
            put(W.greenStatus, "Basket: holding ball")
        elseif inMode then
            put(W.greenStatus, "Basket: in mode")
        else
            put(W.greenStatus, "Basket: not in mode (on court?)")
        end
    end
end


local function keyDown(keyCode)
    pcall(function()
        VIM:SendKeyEvent(true, keyCode, false, game)
    end)
end

local function keyUp(keyCode)
    pcall(function()
        VIM:SendKeyEvent(false, keyCode, false, game)
    end)
end

local function tapKey(keyCode, hold)
    keyDown(keyCode)
    task.delay(hold or 0.06, function()
        keyUp(keyCode)
    end)
end

local function mouseButton(down)
    local cam = workspace.CurrentCamera
    local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local x, y = math.floor(vs.X / 2), math.floor(vs.Y / 2)
    pcall(function()
        VIM:SendMouseButtonEvent(x, y, 0, down, game, 0)
    end)
end

-- Direct combat modules work on desktop and mobile (no VirtualInputManager).
local function combatModules()
    if S.cMods then
        return S.cMods
    end
    local base = RS
    for _, seg in ipairs({ "CombatSystemClient", "Combat", "Base" }) do
        base = base and base:FindFirstChild(seg)
    end
    local found = {}
    if not base then
        -- do not cache an empty table: the modules may stream in later
        return found
    end
    for _, name in ipairs({ "Equip", "M1", "M2", "Block", "Evasive" }) do
        local node = base:FindFirstChild(name)
        if node then
            local ok, mod = pcall(require, node)
            if ok and type(mod) == "table" then
                found[name] = mod
            end
        end
    end
    S.cMods = found
    return S.cMods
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
    local remotes = RS:FindFirstChild("Remotes")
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
    if S.fmDown then
        S.fmDown = false
        m1Hold(false)
    end
    if S.fmBlock then
        S.fmBlock = false
        blockGuard(false)
    end
end

-- Nearest living CanFight NPC outside a greenzone (greenzone blocks Equip/M1).
-- includePlayers also considers other players (reaction only, never teleported to).
local function findFightTarget(rootPos, includePlayers)
    local npcs = workspace:FindFirstChild("NPCs")
    if not npcs and not includePlayers then
        return nil, "no NPCs folder"
    end
    local best, bestDist, safeZoneName
    for _, npc in ipairs(npcs and npcs:GetChildren() or {}) do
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
    if includePlayers then
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player then
                local char = other.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local oroot = char and char:FindFirstChild("HumanoidRootPart")
                if hum and hum.Health > 0 and oroot then
                    local dist = (oroot.Position - rootPos).Magnitude
                    if char:GetAttribute("Greenzone") == true then
                        safeZoneName = safeZoneName or other.Name
                    elseif not best or dist < bestDist then
                        best = { npc = char, root = oroot, hum = hum }
                        bestDist = dist
                    end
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

local function applyCameraLock(targetRoot, targetModel)
    if not W.camLock:get_value() then
        return
    end
    local cam = workspace.CurrentCamera
    if not cam or not targetRoot or not targetRoot.Parent then
        return
    end
    local head = targetModel and targetModel:FindFirstChild("Head")
    local look = head and head.Position or (targetRoot.Position + Vector3.new(0, 1.5, 0))
    if (look - cam.CFrame.Position).Magnitude > 0.1 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, look)
    end
end

local function ensureStance(char, now, report)
    if char:GetAttribute("Equip") == true then
        return true
    end
    if S.fmDown then
        S.fmDown = false
        m1Hold(false)
    end
    if not W.equip:get_value() then
        if report then
            put(W.fightStatus, "Fight: not equipped (auto-equip off)")
        end
        return false
    end
    if char:GetAttribute("Greenzone") ~= true and now >= S.fmEquip then
        local held = char:GetAttribute("ItemEquipped")
        if held then
            putAwayItem(char)
            S.fmEquip = now + 0.4
            if report then
                put(W.fightStatus, "Fight: putting away " .. tostring(held) .. "…")
            end
        else
            equipStance()
            S.fmEquip = now + 0.7
            if report then
                put(W.fightStatus, "Fight: equipping stance…")
            end
        end
    end
    return false
end

local function handleDefense(char, hum, target, dist, now, tracker, prefix)
    local token = target.npc:GetAttribute("CombatActionToken")
    local hp = hum.Health
    if tracker.token == nil then
        tracker.token, tracker.hp = token, hp
        return false, token
    end
    local swung = token ~= tracker.token
    local hpDropped = tracker.hp ~= nil and hp < tracker.hp
    if swung then
        tracker.token = token
    end
    if hpDropped then
        tracker.hp = hp
    end
    if hpDropped and W.dodge:get_value() and now >= S.fmEvasive and char:GetAttribute("EvasiveCooldownRemaining") == nil then
        S.fmEvasive = now + 2.2
        combatEvasive()
        put(W.fightStatus, string.format("%s: evasive · HP %d", prefix, math.floor(hp)))
        return true, token
    end
    if swung and W.parry:get_value() and dist <= 7 then
        if S.fmDown then
            S.fmDown = false
            m1Hold(false)
        end
        S.fmBlock = true
        S.fmBlockUntil = now + 0.28
        blockGuard(true)
        put(W.fightStatus, string.format("%s: parry %s · HP %d", prefix, tostring(target.npc.Name), math.floor(target.hum.Health)))
        return true, token
    end
    return false, token
end

local function updateOffense(now)
    local wantM1 = W.m1:get_value()
    if not wantM1 and S.fmDown then
        S.fmDown = false
        m1Hold(false)
    elseif wantM1 and not S.fmDown then
        S.fmDown = true
        m1Hold(true)
    end
    if W.m2:get_value() and now >= S.fmHeavy then
        S.fmHeavy = now + (tonumber(W.m2Int:get_value()) or 3)
        combatHeavy()
    end
end

local function fightTick(now)
    if not W.autoFight:get_value() then
        stopFightInputs()
        S.fmToken, S.fmHp = nil, nil
        put(W.fightStatus, "Off")
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not hum or hum.Health <= 0 then
        stopFightInputs()
        put(W.fightStatus, "Fight: waiting for character")
        return
    end
    local target, reason = findFightTarget(root.Position)
    if not target then
        stopFightInputs()
        S.fmToken, S.fmHp = nil, nil
        put(W.fightStatus, "Fight: " .. reason)
        return
    end
    local npcRoot, npcHum = target.root, target.hum
    local dist = (npcRoot.Position - root.Position).Magnitude
    if dist > 5 then
        stopFightInputs()
        if now >= S.fmTp then
            S.fmTp = now + 0.6
            local flatDir = Vector3.new(root.Position.X - npcRoot.Position.X, 0, root.Position.Z - npcRoot.Position.Z)
            local dir = flatDir.Magnitude > 0.1 and flatDir.Unit or Vector3.new(0, 0, 1)
            root.CFrame = CFrame.lookAt(npcRoot.Position + dir * 3, npcRoot.Position)
            put(W.fightStatus, "Fight: approaching " .. target.npc.Name)
        end
        return
    end
    if char:GetAttribute("Greenzone") == true then
        stopFightInputs()
        put(W.fightStatus, "Fight: in greenzone — moving out…")
        return
    end
    if not ensureStance(char, now, true) then
        return
    end
    if now >= S.fmFace then
        S.fmFace = now + 0.12
        local flat = Vector3.new(npcRoot.Position.X, root.Position.Y, npcRoot.Position.Z)
        if (flat - root.Position).Magnitude > 0.1 then
            root.CFrame = CFrame.lookAt(root.Position, flat)
        end
    end
    if dist <= 14 then
        applyCameraLock(npcRoot, target.npc)
    end
    if S.fmBlock then
        if now >= S.fmBlockUntil then
            S.fmBlock = false
            blockGuard(false)
        else
            put(W.fightStatus, string.format("Fight: block/parry %s · HP %d", target.npc.Name, math.floor(npcHum.Health)))
            return
        end
    end
    local fmTracker = { token = S.fmToken, hp = S.fmHp }
    local acted, token = handleDefense(char, hum, target, dist, now, fmTracker, "Fight")
    S.fmToken, S.fmHp = fmTracker.token, fmTracker.hp
    if acted then
        return
    end
    updateOffense(now)
    if W.dodge:get_value() and now >= S.fmEvasive and char:GetAttribute("EvasiveCooldownRemaining") == nil then
        S.fmEvasive = now + 4
        combatEvasive()
    end
    put(
        W.fightStatus,
        string.format(
            "Fight: %s · HP %d/%d · %.1f studs · token %s",
            target.npc.Name,
            math.floor(npcHum.Health),
            math.floor(npcHum.MaxHealth),
            dist,
            tostring(token)
        )
    )
end

local solo = {}
-- standalone M1/M2/parry/dodge/equip/camera-lock, active only while AutoFight is off
local function soloTick(now)
    if W.autoFight:get_value() then
        return
    end
    local anyOn = W.equip:get_value()
        or W.m1:get_value()
        or W.m2:get_value()
        or W.parry:get_value()
        or W.dodge:get_value()
        or W.camLock:get_value()
    if not anyOn then
        stopFightInputs()
        solo.target, solo.token, solo.hp = nil, nil, nil
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not hum or hum.Health <= 0 then
        stopFightInputs()
        return
    end
    if S.fmBlock and now >= S.fmBlockUntil then
        S.fmBlock = false
        blockGuard(false)
    end
    local target = findFightTarget(root.Position, true)
    local dist = target and (target.root.Position - root.Position).Magnitude or 999
    if target and dist <= 14 then
        applyCameraLock(target.root, target.npc)
    end
    if target and solo.target ~= target.npc then
        solo.target, solo.token, solo.hp = target.npc, nil, hum.Health
    end
    if not ensureStance(char, now, false) then
        return
    end
    if target and dist <= 7 and not S.fmBlock then
        if handleDefense(char, hum, target, dist, now, solo, "Solo") then
            return
        end
    end
    if not S.fmBlock then
        updateOffense(now)
    end
end

local function awakeningTick(now)
    if now - S.awkAt < 2 then
        return
    end
    S.awkAt = now
    if not S.awkGoals then
        S.awkGoals = {}
        local ok, cfg = pcall(function()
            return require(RS.Shared.Config.AwakeningConfig)
        end)
        if ok and type(cfg) == "table" and type(cfg.Styles) == "table" then
            for style, data in pairs(cfg.Styles) do
                local goals = {}
                for i, stage in ipairs(data.Stages or {}) do
                    goals[i] = tonumber(stage.Goal) or 0
                end
                S.awkGoals[style] = goals
            end
        end
    end
    local entries = {}
    for key, value in pairs(player:GetAttributes()) do
        if type(key) == "string" then
            local style = key:match("^AwakeningProgress_(.+)$")
            if style then
                local stage = tonumber(player:GetAttribute("AwakeningStage_" .. style)) or 1
                local goals = S.awkGoals[style]
                entries[#entries + 1] = {
                    style = style,
                    progress = tonumber(value) or 0,
                    stage = stage,
                    goal = goals and goals[stage] or 0,
                }
            end
        end
    end
    put(W.awakeningStatus, awakeningLine(entries))
end

local function reviveTick(now)
    now = now or time()
    if S.reviveBusy or now < S.reviveNext then
        return
    end
    S.reviveNext = now + 0.6
    if not W.revive:get_value() then
        put(W.reviveStatus, "Off")
        return
    end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not root then
        put(W.reviveStatus, "Revive: waiting for character")
        return
    end
    local bestModel, bestPos, bestDist, bestName
    local function consider(model, name)
        local mroot = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
        if not mroot then
            return
        end
        local dist = (mroot.Position - root.Position).Magnitude
        if not bestDist or dist < bestDist then
            bestModel, bestPos, bestDist, bestName = model, mroot.Position, dist, name
        end
    end
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player and other.Character and other.Character:GetAttribute("Downed") == true then
            consider(other.Character, other.Name)
        end
    end
    local npcs = workspace:FindFirstChild("NPCs")
    if npcs then
        for _, npc in ipairs(npcs:GetChildren()) do
            if npc:IsA("Model") and npc:GetAttribute("Downed") == true then
                consider(npc, npc.Name)
            end
        end
    end
    if not bestModel then
        put(W.reviveStatus, "Revive: nobody downed")
        return
    end
    local prompt
    for _, desc in ipairs(bestModel:GetDescendants()) do
        if desc:IsA("ProximityPrompt") and desc.Enabled then
            local hay = (desc.ActionText .. " " .. desc.ObjectText):lower()
            if hay:find("revive", 1, true) or hay:find("help", 1, true) then
                prompt = desc
                break
            end
        end
    end
    if not prompt then
        put(W.reviveStatus, "Revive: " .. bestName .. " downed · no prompt yet")
        return
    end
    S.reviveBusy = true
    local away = root.Position - bestPos
    away = Vector3.new(away.X, 0, away.Z)
    local dir = away.Magnitude > 0.1 and away.Unit or Vector3.new(0, 0, 1)
    root.CFrame = CFrame.lookAt(bestPos + dir * 3 + Vector3.new(0, 2, 0), bestPos)
    task.wait(0.25)
    local okFire = firePrompt(prompt)
    S.reviveBusy = false
    put(W.reviveStatus, "Reviving " .. bestName .. " · " .. (okFire and "fired" or "fail"))
end

local mv = {}
local function destroyFly()
    if mv.vel then
        mv.vel:Destroy()
        mv.vel = nil
    end
    if mv.gyro then
        mv.gyro:Destroy()
        mv.gyro = nil
    end
    if mv.hum then
        pcall(function()
            mv.hum.PlatformStand = false
        end)
        mv.hum = nil
    end
end
cleanupMovement = function()
    destroyFly()
    if mv.wsApplied then
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.WalkSpeed = mv.wsOrig
        end
        mv.wsApplied = false
    end
end
local function movementTick()
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not root or not hum then
        destroyFly()
        return
    end
    local anyOn = W.antiFling:get_value() or W.wsOn:get_value() or W.fly:get_value()
    if W.antiFling:get_value() and not W.fly:get_value() then
        local vel = root.AssemblyLinearVelocity
        local mag = vel.Magnitude
        local capped = clampSpeed(mag, 150)
        if capped < mag and mag > 0 then
            root.AssemblyLinearVelocity = vel.Unit * capped
        end
    end
    if W.wsOn:get_value() then
        if not mv.wsApplied then
            mv.wsOrig = hum.WalkSpeed > 0 and hum.WalkSpeed or 16
            mv.wsApplied = true
        end
        local want = tonumber(W.ws:get_value()) or 16
        if hum.WalkSpeed ~= want then
            hum.WalkSpeed = want
        end
    elseif mv.wsApplied then
        hum.WalkSpeed = mv.wsOrig
        mv.wsApplied = false
    end
    if W.fly:get_value() then
        mv.hum = hum
        pcall(function()
            hum.PlatformStand = true
        end)
        if not mv.gyro or not mv.gyro.Parent then
            mv.gyro = Instance.new("BodyGyro")
            mv.gyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
            mv.gyro.P = 1e4
            mv.gyro.Parent = root
        end
        if not mv.vel or not mv.vel.Parent then
            mv.vel = Instance.new("BodyVelocity")
            mv.vel.MaxForce = Vector3.new(1e6, 1e6, 1e6)
            mv.vel.Parent = root
        end
        local cam = workspace.CurrentCamera
        if cam then
            local move = Vector3.zero
            if UIS:IsKeyDown(Enum.KeyCode.W) then
                move += cam.CFrame.LookVector
            end
            if UIS:IsKeyDown(Enum.KeyCode.S) then
                move -= cam.CFrame.LookVector
            end
            if UIS:IsKeyDown(Enum.KeyCode.A) then
                move -= cam.CFrame.RightVector
            end
            if UIS:IsKeyDown(Enum.KeyCode.D) then
                move += cam.CFrame.RightVector
            end
            if UIS:IsKeyDown(Enum.KeyCode.Space) then
                move += Vector3.yAxis
            end
            if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then
                move -= Vector3.yAxis
            end
            local speed = tonumber(W.flySpeed:get_value()) or 60
            mv.vel.Velocity = move.Magnitude > 0 and move.Unit * speed or Vector3.zero
            mv.gyro.CFrame = CFrame.lookAt(root.Position, root.Position + cam.CFrame.LookVector)
        end
    else
        destroyFly()
    end
    if anyOn then
        put(W.moveStatus, "Move on · WS " .. tostring(W.wsOn:get_value() and W.ws:get_value() or "—") .. (W.fly:get_value() and " · fly" or "") .. (W.antiFling:get_value() and " · anti-fling" or ""))
    else
        put(W.moveStatus, "Off")
    end
end

-- ESP: client-side ScreenGui boxes/labels for NPCs, players and ProximityPrompts.
local espPool = {}
local eS = { poolCount = 0, visible = 0, targetsAt = 0, scanAt = 0, statusAt = 0 }

local function espSetStatus(text, now)
    if now and now - eS.statusAt < 0.5 then
        return
    end
    eS.statusAt = now or time()
    put(W.espStatus, text)
end

local function ensureEspGui()
    if eS.gui and eS.gui.Parent then
        return eS.gui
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
    eS.gui = gui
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
    if index > eS.poolCount then
        eS.poolCount = index
    end
    return e
end

local function espHideFrom(first)
    for i = first, eS.poolCount do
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
    if eS.scanning then
        return
    end
    eS.scanning = true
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
        eS.prompts = found
        eS.scanAt = time()
        eS.scanning = false
    end)
end

local function refreshEspTargets(now)
    if now - eS.targetsAt < 0.5 then
        return
    end
    eS.targetsAt = now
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
    for _, plr in ipairs(Players:GetPlayers()) do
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
    S.espTargets = { npcs = npcs, pets = pets, players = players }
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
    if tracer and W.espTracer:get_value() then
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
    if hum and hum.Parent and W.espHealth:get_value() then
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
    if not W.esp:get_value() then
        if eS.visible > 0 then
            espHideFrom(1)
            eS.visible = 0
        end
        if eS.gui and eS.gui.Enabled then
            eS.gui.Enabled = false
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
    if not eS.prompts and not eS.scanning then
        scanEspPrompts()
    end
    if eS.prompts and now - eS.scanAt > 5 and not eS.scanning then
        scanEspPrompts()
    end
    refreshEspTargets(now)
    local maxDist = tonumber(W.espDist:get_value()) or 120
    local vp = cam.ViewportSize
    local pxScale = vp.Y / (2 * math.tan(math.rad(cam.FieldOfView) * 0.5))
    local wantNpc = W.espNpc:get_value()
    local wantPet = W.espPets:get_value()
    local wantPlayer = W.espPlayers:get_value()
    local wantPrompt = W.espPromptsT:get_value()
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
            text = espLabel(target.category, target.name, dist, target.tag, target.hum and target.hum.Health, target.hum and target.hum.MaxHealth),
            color = target.color,
            hum = target.hum,
            tracer = true,
        }
    end
    if wantNpc then
        for _, target in ipairs(S.espTargets.npcs) do
            addWorld(target)
        end
    end
    if wantPet then
        for _, target in ipairs(S.espTargets.pets) do
            addWorld(target)
        end
    end
    if wantPlayer then
        for _, target in ipairs(S.espTargets.players) do
            addWorld(target)
        end
    end
    local shownPrompts = 0
    if wantPrompt and eS.prompts then
        local skipWindow = W.espSkipWindow:get_value()
        local promptCandidates = {}
        for _, entry in ipairs(eS.prompts) do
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
    if eS.visible > used then
        espHideFrom(used + 1)
    end
    eS.visible = used
    if eS.prompts then
        espSetStatus(
            string.format(
                "On · %d NPC · %d pets · %d players · %d prompts",
                wantNpc and #S.espTargets.npcs or 0,
                wantPet and #S.espTargets.pets or 0,
                wantPlayer and #S.espTargets.players or 0,
                shownPrompts
            ),
            now
        )
    else
        espSetStatus("Scanning prompts…", now)
    end
end

clearEsp = function()
    if eS.gui then
        pcall(function()
            eS.gui:Destroy()
        end)
        eS.gui = nil
    end
    espPool, eS.poolCount, eS.visible = {}, 0, 0
    eS.prompts = nil
    S.espTargets = { npcs = {}, pets = {}, players = {} }
end

S.renderConn = RunService.RenderStepped:Connect(function()
    if not running then
        return
    end
    local now = time()
    pcall(espTick, now)
    pcall(greenTick, now)
    pcall(fightTick, now)
    pcall(soloTick, now)
    pcall(awakeningTick, now)
    pcall(quizTick, now)
    pcall(grindTick, now)
    pcall(autoplayTick, now)
    pcall(movementTick, now)
    if W.revive:get_value() and not S.reviveBusy and now >= S.reviveNext then
        task.spawn(pcall, reviveTick, now)
    end
    if not W.autoPerfect:get_value() then
        if now - statusAt > 1 then
            statusAt = now
            local session = activeSession()
            if session then
                local held = {}
                for lane in pairs(botHeld) do
                    held[#held + 1] = lane
                end
                for _, lane in ipairs(held) do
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
        state = {
            pressed = {},
            released = {},
            pressedAt = {},
            offsets = {},
            relAt = {},
            activeHolds = {},
            calCorr = 0,
            calSamples = {},
            calSum = 0,
            calSampled = {},
            rng = Random.new(),
        }
        sessionState[session] = state
    end
    local charNow = player.Character
    local instMode = charNow and normalizeMode(charNow:GetAttribute("PlayingInstrument")) or nil
    local presetName = (instMode and W.presetByInst[instMode]) or W.preset:get_value()
    local preset = PRESETS[presetName] or PRESETS.Perfect
    local rng = state.rng
    local leadSec = (tonumber(W.lead:get_value()) or 0) / 1000 + state.calCorr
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
                    local target = note.t + leadSec + (state.offsets[note] or 0)
                    if not state.pressed[note] and not note.hit and not note.resolved and songTime >= target then
                        local noteLane = tonumber(note.lane) or lane
                        if pressLane(session, noteLane) then
                            state.pressed[note] = true
                            state.pressedAt[note] = songTime
                            local len = tonumber(note.len) or 0
                            if len > 0 then
                                state.activeHolds[note] = noteLane
                                if preset.minRel < 1 then
                                    local factor = preset.minRel + rng:NextNumber() * (1 - preset.minRel)
                                    state.relAt[note] = songTime + len * factor
                                end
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
                    if state.pressed[note] then
                        pressedCount += 1
                        if not state.released[note] then
                            local len = tonumber(note.len) or 0
                            local from = state.pressedAt[note] or (note.t + leadSec + (state.offsets[note] or 0))
                            local releaseAt = state.relAt[note] or (from + (len > 0 and len or 0.06))
                            if songTime >= releaseAt then
                                local noteLane = tonumber(note.lane) or lane
                                local blockedByHold = false
                                for active, activeLane in pairs(state.activeHolds) do
                                    if active ~= note and activeLane == noteLane then
                                        local activeEnd = (state.pressedAt[active] or 0) + (tonumber(active.len) or 0)
                                        if activeEnd > songTime then
                                            blockedByHold = true
                                            break
                                        end
                                    end
                                end
                                if not blockedByHold and releaseLane(session, noteLane) then
                                    state.released[note] = true
                                    state.activeHolds[note] = nil
                                end
                            end
                        end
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
            tostring(presetName),
            math.floor(state.calCorr * 1000 + 0.5)
        ))
    end
end)

return {
    version = version,
    _session = activeSession,
    _preset = function()
        return W.preset:get_value()
    end,
    _solveMaths = solveMaths,
    unload = function()
        if running then
            running = false
            ui:unload()
        end
    end,
}
