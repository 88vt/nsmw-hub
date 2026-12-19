-- NSMW · Demonology v2.0
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW DEMONOLOGY: no LocalPlayer"
end

local G = getgenv()
if G.NSMW_DEMONOLOGY and type(G.NSMW_DEMONOLOGY.unload) == "function" then
    pcall(G.NSMW_DEMONOLOGY.unload)
end

local S = {
    version = "demonology-2.2",
    gen = ((G.NSMW_DEMONOLOGY and G.NSMW_DEMONOLOGY.gen) or 0) + 1,
    dead = false,
    conns = {},
    loops = {},
    windowVisible = true,
    uiChk = {},
    cfg = {
        espGhost = true,
        espTracer = false,
        espRoom = true,
        espEvidence = true,
        espFuse = true,
        espCursed = true,
        espCoins = true,
        espItems = false,
        espPlayers = false,
        hudOn = true,
        fullbright = false,
        fbLevel = 2.4,
        noFog = false,
        noBlur = false,
        noShake = false,
        noBob = false,
        noJumpscare = false,
        fovOn = false,
        fovVal = 85,
        infStamina = false,
        speedOn = false,
        speedVal = 16,
        autoSpiritBox = false,
        antiAfk = true,
    },
    autoEv = {},
    manualEv = {},
    excludedEv = {},
    ghostDb = {},
    evNameById = {},
    eventsLog = {},
    lastSpiritAskAt = 0,
    spiritAskIdx = 0,
    espGui = nil,
    espHlFolder = nil,
    espEntries = {},
    hud = nil,
    tracerLine = nil,
    tracerConn = nil,
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    blurOrig = {},
    attrOrig = {},
    fovOrig = nil,
    flashOrig = nil,
    speedOrig = nil,
    lowestTemp = 99,
    lowestRoom = "-",
    ghostVisible = false,
    ghostDist = math.huge,
    ghostSpeed = 0,
    lastGhostRoom = "",
    wasHunting = false,
    lastMatches = {},
}
G.NSMW_DEMONOLOGY = S
local myGen = S.gen

local function say(msg, kind)
    local out = "[nsmw/demonology] " .. tostring(msg)
    if kind == "warn" then
        warn(out)
    else
        print(out)
    end
end

local function logEvent(text)
    local t = os.date("%H:%M:%S")
    table.insert(S.eventsLog, 1, string.format("[%s] %s", t, tostring(text)))
    while #S.eventsLog > 8 do
        table.remove(S.eventsLog)
    end
end

local function alive()
    return not S.dead and S.gen == myGen
end

local function conn(c)
    S.conns[#S.conns + 1] = c
    return c
end

local function loop(fn)
    local t = task.spawn(fn)
    S.loops[#S.loops + 1] = t
    return t
end

-- ── Load GhostTypes & EvidenceTypes ──────────────────────────────────────────

local evLabels = {
    [1] = "EMF 5",
    [2] = "Spirit Box",
    [3] = "Writing",
    [4] = "Freezing",
    [5] = "Ghost Orb",
    [6] = "Handprints",
    [7] = "Laser",
    [8] = "Wither",
}

local ghostWiki = {
    Aswang = "Permanently gains speed after every kill. TEST: drop Salt -> slows down when stepping in salt.",
    Banshee = "Breaks glass more often & has a distinct wail during hunts. TEST: listen for unique wail / check Broken Glass.",
    Demon = "Hunts at high energy & chains hunts back-to-back. TEST: Crosses are much more effective at stopping hunts.",
    Doppelganger = "Mimics other ghosts' abilities & can fake Ghost Orb! TEST: if Orb is present with 0 matches, suspect Doppelganger.",
    Draugr = "Targets the hunter with the highest energy. TEST: Rock Salt only slows Draugr down (does not block it).",
    Dullahan = "Gains speed the longer it keeps line-of-sight on its target. TEST: take a photo -> appears headless in photos!",
    Dybbuk = "Can throw player corpses. TEST: play a Music Box -> gets stunned the first time it is played.",
    Eidolon = "Shows up in photos even while invisible! TEST: taking its photo immediately triggers a hunt.",
    Entity = "Can teleport itself & teleport items before throwing them. TEST: watch for sudden room teleports / item teleports.",
    Ghoul = "May get enraged & hunt if it hears talking/Spirit Box. TEST: cannot disable electronics or static cameras during hunts.",
    Keres = "Targets the lowest-energy hunter; loses speed after each kill. TEST: keep energy high & watch speed drop post-kill.",
    Leviathan = "Can flicker electronics & shut off lights OUTSIDE of hunts. TEST: watch for light/gear glitches when not hunting.",
    Nightmare = "Causes hallucinations & hunts much more often in the dark. TEST: keep lights ON to suppress hunts.",
    Oni = "Sprints fast during hunts & manifests much more often. TEST: watch for high hunt speed on HUD + frequent manifestations.",
    Phantom = "Blinks slower during hunts & moves faster while invisible. TEST: watch for slow blink intervals during a chase.",
    Ravager = "Throws multiple objects at once. TEST: every ability/throw leaves an EMF Level 5 reading.",
    Revenant = "Very short hunt cooldown, but rests after killing someone. TEST: time the short gap between consecutive hunts.",
    Shadow = "Barely alters temperature & is less active in lit rooms. TEST: turn lights ON -> activity drops noticeably.",
    Siren = "Slows players it sees during hunts & always answers in a female voice on Spirit Box with a distinct hum.",
    Specter = "Throws items frequently & never roams out of its Favorite Room except during hunts. TEST: CurrentRoom stays FavoriteRoom.",
    Spirit = "No documented strengths. TEST: can change the flame color of lit candles!",
    Umbra = "Makes ZERO footstep sounds during hunts! TEST: slows down drastically when moving through lit rooms.",
    Vesper = "Hunts solely by sound & can track through walls. TEST: stay silent to test if it loses track of you.",
    Vex = "Can walk straight through walls! TEST: completely invisible on LIDAR Scans.",
    Wisp = "Can walk through fire (Holy Oil) & always starts hunts from its Favorite Room. TEST: cannot blow out candles.",
    Wraith = "Rapidly drains hunter energy. TEST: refuses to step in lines of Salt (salt stays undisturbed).",
    Wretch = "Moves faster as average team energy drops. TEST: refuses to start a hunt near a lit flame/candle.",
}

local function loadGhostDatabase()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    if not mods then
        return
    end
    local evMod = mods:FindFirstChild("EvidenceTypes")
    if evMod then
        local ok, tbl = pcall(require, evMod)
        if ok and type(tbl) == "table" then
            for name, id in pairs(tbl) do
                if type(id) == "number" then
                    S.evNameById[id] = evLabels[id] or tostring(name)
                end
            end
        end
    end
    for id, label in pairs(evLabels) do
        if not S.evNameById[id] then
            S.evNameById[id] = label
        end
    end

    local gtDir = mods:FindFirstChild("GhostTypes")
    if gtDir then
        local list = {}
        for _, m in ipairs(gtDir:GetChildren()) do
            if m:IsA("ModuleScript") then
                local ok, d = pcall(require, m)
                if ok and type(d) == "table" and type(d.Evidence) == "table" then
                    local evSet = {}
                    for _, eid in ipairs(d.Evidence) do
                        evSet[eid] = true
                    end
                    list[#list + 1] = {
                        name = tostring(d.Name or m.Name),
                        evidence = d.Evidence,
                        evSet = evSet,
                    }
                end
            end
        end
        table.sort(list, function(a, b)
            return a.name < b.name
        end)
        S.ghostDb = list
    end
end
loadGhostDatabase()

-- ── Live Ghost, Evidence & Movement Helpers ──────────────────────────────────

local function getGhost()
    return workspace:FindFirstChild("Ghost")
end

local function getGhostPart(g)
    if not g then
        return nil
    end
    return g:FindFirstChild("HumanoidRootPart")
        or g.PrimaryPart
        or g:FindFirstChild("Torso")
        or g:FindFirstChildWhichIsA("BasePart")
end

local function partOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst
    end
    if inst:IsA("Model") then
        return inst.PrimaryPart
            or inst:FindFirstChild("HumanoidRootPart")
            or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function myRoot()
    local c = LP.Character
    return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil
end

local function myPos()
    local r = myRoot()
    if r then
        return r.Position
    end
    local cam = workspace.CurrentCamera
    return cam and cam.CFrame.Position or Vector3.new()
end

local function isGhostManifested(g)
    if not g then
        return false
    end
    if g:GetAttribute("Hunting") == true or g:GetAttribute("IsHunting") == true then
        return true
    end
    if g:GetAttribute("LaserVisible") == true then
        return false
    end
    local vp = g:FindFirstChild("VisibleParts")
    if vp then
        for _, d in ipairs(vp:GetDescendants()) do
            if d:IsA("BasePart") and d.Transparency < 0.75 then
                return true
            end
        end
    end
    return false
end

local function markAutoEvidence(id, reason)
    if S.autoEv[id] then
        return
    end
    S.autoEv[id] = true
    logEvent("Evidence detected: " .. (S.evNameById[id] or tostring(id)) .. (reason and (" (" .. reason .. ")") or ""))
    say("evidence detected: " .. (S.evNameById[id] or tostring(id)))
end

-- Hook server events for real-time evidence detection (Wither, Spirit Box)
do
    local evs = ReplicatedStorage:FindFirstChild("Events")
    if evs then
        local wither = evs:FindFirstChild("ObjectWithered")
        if wither and wither:IsA("RemoteEvent") then
            conn(wither.OnClientEvent:Connect(function()
                if alive() then
                    markAutoEvidence(8, "ObjectWithered")
                end
            end))
        end
        local bubble = evs:FindFirstChild("CreateChatBubble")
        if bubble and bubble:IsA("RemoteEvent") then
            conn(bubble.OnClientEvent:Connect(function(target, msg)
                if not alive() then
                    return
                end
                if typeof(target) == "Instance" then
                    local cur = target
                    while cur and cur ~= workspace do
                        if cur:GetAttribute("ItemName") == "Spirit Box" then
                            markAutoEvidence(2, "Spirit Box: " .. tostring(msg or "response"))
                            return
                        end
                        cur = cur.Parent
                    end
                end
            end))
        end
    end
end

local function scanEvidence()
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("Rooms")
    local lowT, lowR = 999, "-"
    if rooms then
        for _, r in ipairs(rooms:GetChildren()) do
            local t = r:GetAttribute("Temperature")
            if type(t) == "number" and t < lowT then
                lowT = t
                lowR = r.Name
            end
        end
    end
    if lowT < 999 then
        S.lowestTemp = lowT
        S.lowestRoom = lowR
        if lowT < 0 then
            markAutoEvidence(4, string.format("%.1f°C in %s", lowT, lowR))
        end
    end

    local orb = workspace:FindFirstChild("GhostOrb")
    if orb then
        local active = (orb.Transparency < 0.99)
            or (orb:FindFirstChild("Glow") ~= nil)
            or (orb:FindFirstChildOfClass("Trail") ~= nil)
            or (#orb:GetChildren() > 0)
        if active then
            markAutoEvidence(5, "GhostOrb present")
        end
    end

    local hp = workspace:FindFirstChild("Handprints")
    if hp and #hp:GetChildren() > 0 then
        markAutoEvidence(6, tostring(#hp:GetChildren()) .. " print(s)")
    end

    local g = getGhost()
    if g then
        if g:GetAttribute("LaserVisible") == true then
            markAutoEvidence(7, "LaserVisible")
        end
        local curRm = tostring(g:GetAttribute("CurrentRoom") or "")
        if curRm ~= "" and curRm ~= S.lastGhostRoom then
            if S.lastGhostRoom ~= "" then
                logEvent("Ghost moved -> " .. curRm)
            end
            S.lastGhostRoom = curRm
        end
        local gPart = getGhostPart(g)
        if gPart then
            local v = gPart.AssemblyLinearVelocity
            S.ghostSpeed = math.sqrt(v.X * v.X + v.Z * v.Z)
        end
    end

    -- Check Flower Pot (Wither), EMF Reader (ReadingLevel), Spirit Book (Decal), Spirit Box (GhostTalk LED)
    -- Scan both placed items in workspace.Items AND held items on any player's Character
    local function checkItemModel(m)
        local nm = tostring(m:GetAttribute("ItemName") or "")
        local prt = tostring(m:GetAttribute("PhotoRewardType") or "")
        if nm == "Flower Pot" or prt == "WitheredFlowers" then
            if prt == "WitheredFlowers" or m:GetAttribute("Disabled") == true then
                markAutoEvidence(8, "Withered Flower Pot")
            end
        elseif nm == "EMF Reader" then
            local lvl = tonumber(
                m:GetAttribute("ReadingLevel") or m:GetAttribute("EMFLevel") or m:GetAttribute("Reading")
            ) or 0
            if lvl >= 5 then
                markAutoEvidence(1, "EMF 5")
            end
        elseif nm == "Spirit Book" then
            local wrote = (m:GetAttribute("Written") == true)
                or (m:GetAttribute("HasWriting") == true)
                or (prt == "GhostWriting")
            if not wrote then
                for _, d in ipairs(m:GetDescendants()) do
                    if d:IsA("Decal") and d.Texture ~= "" then
                        wrote = true
                        break
                    end
                end
            end
            if wrote then
                markAutoEvidence(3, "Spirit Book")
            end
        elseif nm == "Spirit Box" then
            local gt = m:FindFirstChild("GhostTalk", true)
            if gt and gt:IsA("BasePart") and gt.Material == Enum.Material.Neon then
                markAutoEvidence(2, "Spirit Box GhostTalk")
            end
        end
    end

    local wsItems = workspace:FindFirstChild("Items")
    if wsItems then
        for _, m in ipairs(wsItems:GetChildren()) do
            checkItemModel(m)
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then
            for _, m in ipairs(plr.Character:GetChildren()) do
                if m:GetAttribute("ItemName") ~= nil then
                    checkItemModel(m)
                end
            end
        end
    end
end

local function computeMatchingGhosts()
    local active = {}
    for id = 1, 8 do
        if S.autoEv[id] or S.manualEv[id] then
            active[id] = true
        end
    end
    local matches = {}
    for _, g in ipairs(S.ghostDb) do
        local ok = true
        for id in pairs(active) do
            if not g.evSet[id] then
                ok = false
                break
            end
        end
        if ok then
            matches[#matches + 1] = g.name
        end
    end
    S.lastMatches = matches
    return matches, active
end

-- ── Quick Teleports ───────────────────────────────────────────────────────────

local function teleportToPos(pos, label)
    local r = myRoot()
    if not r then
        return false, "no character"
    end
    pcall(function()
        r.CFrame = CFrame.new(pos + Vector3.new(0, 3.2, 0))
    end)
    return true, "teleported to " .. tostring(label)
end

local function tpBaseCamp()
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("Rooms")
    local camp = rooms and rooms:FindFirstChild("Base Camp")
    local p = partOf(camp)
    if not p then
        local spawns = map and map:FindFirstChild("Spawns")
        p = spawns and partOf(spawns:GetChildren()[1])
    end
    if not p then
        return false, "Base Camp not found"
    end
    return teleportToPos(p.Position, "Base Camp")
end

local function tpGhostRoom()
    local g = getGhost()
    local fav = g and tostring(g:GetAttribute("FavoriteRoom") or "")
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("Rooms")
    local rObj = (rooms and fav ~= "") and rooms:FindFirstChild(fav)
    local p = partOf(rObj)
    if not p then
        return false, "Ghost Room not found"
    end
    return teleportToPos(p.Position, fav)
end

local function tpFuseBox()
    local map = workspace:FindFirstChild("Map")
    local fb = map and map:FindFirstChild("FuseBox")
    local p = partOf(fb)
    if not p then
        return false, "FuseBox not found"
    end
    return teleportToPos(p.Position, "FuseBox")
end

local function tpCursed()
    local cp = workspace:FindFirstChild("CursedPossessionHolder")
    local first = cp and cp:GetChildren()[1]
    local p = partOf(first)
    if not p then
        return false, "no cursed possession found"
    end
    return teleportToPos(p.Position, first.Name)
end

-- ── Top Ghost Detector HUD + ESP + Tracer ────────────────────────────────────

local colHunt = Color3.fromRGB(255, 65, 75)
local colGhost = Color3.fromRGB(255, 75, 75)
local colRoom = Color3.fromRGB(110, 210, 255)
local colEvid = Color3.fromRGB(95, 245, 215)
local colFuse = Color3.fromRGB(255, 210, 75)
local colCursed = Color3.fromRGB(205, 120, 255)
local colItem = Color3.fromRGB(115, 240, 165)
local colCoin = Color3.fromRGB(255, 225, 95)
local colPlayer = Color3.fromRGB(125, 200, 255)

local function clearTracer()
    if S.tracerConn then
        pcall(function()
            S.tracerConn:Disconnect()
        end)
        S.tracerConn = nil
    end
    if S.tracerLine then
        pcall(function()
            S.tracerLine:Remove()
        end)
        S.tracerLine = nil
    end
end

local function syncTracer()
    if not S.cfg.espTracer then
        clearTracer()
        return
    end
    if S.tracerConn then
        return
    end
    local okD, ln = pcall(function()
        local d = Drawing.new("Line")
        d.Thickness = 1.8
        d.Transparency = 0.85
        d.Visible = false
        return d
    end)
    if not okD or not ln then
        return
    end
    S.tracerLine = ln
    S.tracerConn = RunService.RenderStepped:Connect(function()
        if S.dead or not S.cfg.espTracer or not S.tracerLine then
            clearTracer()
            return
        end
        local cam = workspace.CurrentCamera
        local g = getGhost()
        local gp = getGhostPart(g)
        if not (cam and gp and gp.Parent) then
            S.tracerLine.Visible = false
            return
        end
        local sp, on = cam:WorldToViewportPoint(gp.Position)
        if on and sp.Z > 0 then
            local vp = cam.ViewportSize
            S.tracerLine.From = Vector2.new(vp.X * 0.5, vp.Y - 14)
            S.tracerLine.To = Vector2.new(sp.X, sp.Y)
            S.tracerLine.Color = S.ghostVisible and colHunt or colGhost
            S.tracerLine.Visible = true
        else
            S.tracerLine.Visible = false
        end
    end)
end

local function espDropEntry(key)
    local e = S.espEntries[key]
    if not e then
        return
    end
    S.espEntries[key] = nil
    pcall(function()
        if e.bb then
            e.bb:Destroy()
        end
    end)
    pcall(function()
        if e.hl then
            e.hl:Destroy()
        end
    end)
end

local function espClearAll()
    clearTracer()
    for k in pairs(S.espEntries) do
        espDropEntry(k)
    end
    if S.espGui then
        pcall(function()
            S.espGui:Destroy()
        end)
        S.espGui = nil
    end
    if S.espHlFolder then
        pcall(function()
            S.espHlFolder:Destroy()
        end)
        S.espHlFolder = nil
    end
end

local evShort = { "EMF", "Box", "Book", "Frz", "Orb", "Prt", "Lsr", "Wth" }

local function buildTacticalHud(ui)
    local touch = UserInputService.TouchEnabled
    local right = Enum.TextXAlignment.Right
    local hud = ui:create_hud({
        name = "DemonologyHUD",
        dock = "top",
        width = 252,
        height = 66,
        detail_width = 332,
        detail_height = touch and 132 or 66,
    })
    local head, detail = hud.head, hud.detail
    ui:inline_icon(head, "crosshair", 18).Position = UDim2.fromOffset(11, 19)
    hud.state = hud:label(head, "Waiting", 35, 9, 78, 15, nil, true)
    hud.distance = hud:label(head, "--", 113, 9, 43, 14, right, true)
    hud.temp = hud:label(head, "--", 158, 9, 50, 13, right)
    hud.room = hud:label(head, "Waiting for site...", 12, 31, 135, 13)
    hud.fuse = hud:label(head, "Fuse --", 150, 31, 58, 13, right)
    hud.proximity = hud:meter(head, 12, 54, 228)
    local y = touch and 106 or 37
    hud.verdict = hud:label(detail, "Scanning...", 12, y, 148, 13, nil, true)
    hud.vitals = hud:label(detail, "", 160, y, 160, 12, right)
    hud.chips, hud.checks = {}, {}
    local cols = touch and 4 or 8
    local step = 312 / cols
    for id, name in ipairs(evShort) do
        local chip = Instance.new("TextButton")
        chip.Name, chip.Text, chip.Parent = "Evidence" .. id, name, detail
        ui:style_inline(chip)
        chip.TextSize = touch and 13 or 11
        chip.Size = UDim2.fromOffset(step - 4, touch and 44 or 24)
        chip.Position = UDim2.fromOffset(12 + (id - 1) % cols * step, 9 + math.floor((id - 1) / cols) * 48)
        chip.Activated:Connect(function()
            local check = hud.checks[id]
            if check then
                check:set_value(not S.manualEv[id])
            end
        end)
        hud.chips[id] = chip
    end
    hud:set_visible(S.cfg.hudOn)
    return hud
end

local function espEnsureGui()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return nil, nil
    end
    if not (S.espGui and S.espGui.Parent == pg) then
        if S.espGui then
            pcall(function()
                S.espGui:Destroy()
            end)
        end
        local sg = Instance.new("ScreenGui")
        sg.Name = "NSMW_DemonologyESP"
        sg.ResetOnSpawn = false
        sg.IgnoreGuiInset = true
        sg.DisplayOrder = 55
        sg.Parent = pg
        S.espGui = sg
    end
    if not (S.espHlFolder and S.espHlFolder.Parent == workspace) then
        if S.espHlFolder then
            pcall(function()
                S.espHlFolder:Destroy()
            end)
        end
        local f = Instance.new("Folder")
        f.Name = "NSMW_DemonHL"
        f.Parent = workspace
        S.espHlFolder = f
    end
    return pg, S.espHlFolder
end

local function espSyncEntry(pg, hlFolder, key, adornee, text, color, hlTarget)
    local e = S.espEntries[key]
    if not e or not e.bb or not e.bb.Parent then
        espDropEntry(key)
        local bb = Instance.new("BillboardGui")
        bb.Name = "NSMW_Tag"
        bb.AlwaysOnTop = true
        bb.LightInfluence = 0
        bb.ResetOnSpawn = false
        bb.Size = UDim2.fromOffset(230, 30)
        bb.StudsOffsetWorldSpace = Vector3.new(0, 2.3, 0)
        bb.Adornee = adornee
        bb.Parent = pg

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 13
        lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
        lbl.TextStrokeTransparency = 0.2
        lbl.Parent = bb

        e = { bb = bb, lbl = lbl, hl = nil, adornee = adornee, text = "", color = nil }
        S.espEntries[key] = e
    elseif e.adornee ~= adornee then
        e.adornee = adornee
        e.bb.Adornee = adornee
    end
    if e.text ~= text then
        e.text = text
        e.lbl.Text = text
    end
    if e.color ~= color then
        e.color = color
        e.lbl.TextColor3 = color
    end

    if hlTarget and hlFolder then
        if not e.hl or not e.hl.Parent then
            local ok, hl = pcall(function()
                local h = Instance.new("Highlight")
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.FillTransparency = 0.72
                h.OutlineTransparency = 0.1
                h.Parent = hlFolder
                return h
            end)
            if ok then
                e.hl = hl
            end
        end
        if e.hl then
            if e.hl.Adornee ~= hlTarget then
                e.hl.Adornee = hlTarget
            end
            if e.hl.FillColor ~= color then
                e.hl.FillColor = color
                e.hl.OutlineColor = color
            end
            e.hl.Enabled = true
        end
    elseif e.hl then
        e.hl.Enabled = false
    end
end

local function stepEspAndHud()
    local cfg = S.cfg
    if S.hud then
        S.hud:set_visible(cfg.hudOn)
    end
    local any = cfg.espGhost
        or cfg.espRoom
        or cfg.espEvidence
        or cfg.espFuse
        or cfg.espCursed
        or cfg.espItems
        or cfg.espCoins
        or cfg.espPlayers
        or cfg.hudOn
    if not any then
        if S.espGui then
            espClearAll()
        end
        return
    end
    local pg, hlFolder = espEnsureGui()
    if not pg then
        return
    end

    local origin = myPos()
    local keep = {}

    local g = getGhost()
    local gPart = getGhostPart(g)
    local gVis = isGhostManifested(g)
    if gVis and not S.wasHunting then
        S.wasHunting = true
        logEvent("! GHOST MANIFESTED / HUNTING !")
    elseif not gVis and S.wasHunting then
        S.wasHunting = false
        logEvent("Ghost hunt / manifestation ended")
    end
    S.ghostVisible = gVis
    local gDist = gPart and (gPart.Position - origin).Magnitude or math.huge
    S.ghostDist = gDist
    local favRoom = g and tostring(g:GetAttribute("FavoriteRoom") or "-") or "-"
    local curRoom = g and tostring(g:GetAttribute("CurrentRoom") or "-") or "-"

    if cfg.espGhost and g and gPart then
        keep[g] = true
        local tag = string.format(
            "GHOST [%s] · %s · %dm",
            tostring(g:GetAttribute("VisualModel") or "?"),
            curRoom,
            math.floor(gDist + 0.5)
        )
        if gVis then
            tag = "! HUNT ! " .. tag
        end
        espSyncEntry(pg, hlFolder, g, gPart, tag, gVis and colHunt or colGhost, g)
    end

    local map = workspace:FindFirstChild("Map")
    if cfg.espRoom and map and favRoom ~= "-" then
        local rooms = map:FindFirstChild("Rooms")
        local rObj = rooms and rooms:FindFirstChild(favRoom)
        local rPart = partOf(rObj)
        if rObj and rPart then
            keep[rObj] = true
            local rt = rObj:GetAttribute("Temperature")
            local tStr = type(rt) == "number" and string.format("%.1f°C", rt) or "?"
            local rd = math.floor((rPart.Position - origin).Magnitude + 0.5)
            espSyncEntry(
                pg,
                hlFolder,
                rObj,
                rPart,
                string.format("GHOST ROOM: %s (%s · %dm)", favRoom, tStr, rd),
                colRoom,
                nil
            )
        end
    end

    if cfg.espEvidence then
        local orb = workspace:FindFirstChild("GhostOrb")
        if orb and S.autoEv[5] then
            keep[orb] = true
            espSyncEntry(
                pg,
                hlFolder,
                orb,
                orb,
                string.format("Ghost Orb · %dm", math.floor((orb.Position - origin).Magnitude + 0.5)),
                colEvid,
                nil
            )
        end
        for _, fInfo in ipairs({
            { name = "Handprints", tag = "Handprint" },
            { name = "BrokenGlass", tag = "Broken Glass" },
            { name = "ScratchText", tag = "Scratch" },
        }) do
            local folder = workspace:FindFirstChild(fInfo.name)
            if folder then
                for _, obj in ipairs(folder:GetChildren()) do
                    local p = partOf(obj)
                    if p then
                        keep[obj] = true
                        espSyncEntry(
                            pg,
                            hlFolder,
                            obj,
                            p,
                            string.format("%s · %dm", fInfo.tag, math.floor((p.Position - origin).Magnitude + 0.5)),
                            colEvid,
                            nil
                        )
                    end
                end
            end
        end
    end

    local fb = map and map:FindFirstChild("FuseBox")
    local fbOn = fb and (fb:GetAttribute("Enabled") == true) or false
    if cfg.espFuse and fb then
        local fp = partOf(fb)
        if fp then
            keep[fb] = true
            espSyncEntry(
                pg,
                hlFolder,
                fb,
                fp,
                string.format(
                    "FuseBox [%s] · %dm",
                    fbOn and "ON" or "OFF",
                    math.floor((fp.Position - origin).Magnitude + 0.5)
                ),
                colFuse,
                fb
            )
        end
    end

    if cfg.espCursed then
        local cp = workspace:FindFirstChild("CursedPossessionHolder")
        if cp then
            for _, obj in ipairs(cp:GetChildren()) do
                local p = partOf(obj)
                if p then
                    keep[obj] = true
                    espSyncEntry(
                        pg,
                        hlFolder,
                        obj,
                        p,
                        string.format("Cursed: %s · %dm", obj.Name, math.floor((p.Position - origin).Magnitude + 0.5)),
                        colCursed,
                        obj
                    )
                end
            end
        end
    end

    local wsItems = workspace:FindFirstChild("Items")
    if wsItems and (cfg.espCoins or cfg.espItems) then
        for _, obj in ipairs(wsItems:GetChildren()) do
            local p = partOf(obj)
            if p then
                local nm = tostring(obj:GetAttribute("ItemName") or obj.Name)
                local isCoin = (nm == "Fortune Coin")
                if isCoin and cfg.espCoins then
                    keep[obj] = true
                    espSyncEntry(
                        pg,
                        hlFolder,
                        obj,
                        p,
                        string.format("Coin · %dm", math.floor((p.Position - origin).Magnitude + 0.5)),
                        colCoin,
                        nil
                    )
                elseif (not isCoin) and cfg.espItems then
                    keep[obj] = true
                    espSyncEntry(
                        pg,
                        hlFolder,
                        obj,
                        p,
                        string.format("%s · %dm", nm, math.floor((p.Position - origin).Magnitude + 0.5)),
                        colItem,
                        nil
                    )
                end
            end
        end
    end

    if cfg.espPlayers then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP and plr.Character then
                local p = partOf(plr.Character)
                if p then
                    keep[plr.Character] = true
                    local rm = tostring(plr:GetAttribute("CurrentRoom") or "?")
                    espSyncEntry(
                        pg,
                        hlFolder,
                        plr.Character,
                        p,
                        string.format(
                            "%s (%s · %dm)",
                            plr.DisplayName,
                            rm,
                            math.floor((p.Position - origin).Magnitude + 0.5)
                        ),
                        colPlayer,
                        plr.Character
                    )
                end
            end
        end
    end

    for k in pairs(S.espEntries) do
        if not keep[k] or not k.Parent then
            espDropEntry(k)
        end
    end

    local hud = S.hud
    if not hud or not cfg.hudOn then
        return
    end
    local near = gDist < 22
    hud:status(
        hud.state,
        gVis and "Hunting" or near and "Nearby" or "Safe",
        gVis and "error" or near and "warning" or "success"
    )
    hud.room.Text = g and ((curRoom ~= "-" and curRoom ~= favRoom) and (favRoom .. " · " .. curRoom) or favRoom)
        or "Waiting for site..."
    hud.distance.Text = gDist < 9000 and string.format("%.0f m", gDist) or "--"
    hud.proximity(1 - gDist / 45)
    hud.temp.Text = S.lowestTemp < 90 and string.format("%.1f°C", S.lowestTemp) or "--"
    hud:status(
        hud.fuse,
        not fb and "Fuse --" or fbOn and "Fuse on" or "Fuse off",
        fb and (fbOn and "success" or "error")
    )
    hud.vitals.Text = string.format(
        "Energy %d  ·  Stamina %d",
        tonumber(LP:GetAttribute("Energy")) or 0,
        tonumber(LP:GetAttribute("Stamina")) or 0
    )
    for id, chip in ipairs(hud.chips) do
        local auto = S.autoEv[id] == true
        S.window:select_inline(chip, auto or S.manualEv[id] == true)
        chip.TextTransparency = not auto and S.manualEv[id] and 0.3 or 0
    end
    local matches = S.lastMatches
    local verdict = #matches == 0 and "No matching ghost"
        or #matches == 1 and ("Match: " .. matches[1])
        or #matches <= 4 and table.concat(matches, " · ")
        or string.format("%d ghosts possible", #matches)
    hud:status(hud.verdict, verdict, #matches == 0 and "error" or #matches == 1 and "warning" or nil)
end

-- ── Visuals, Comfort & Movement ───────────────────────────────────────────────

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
                ClockTime = Lighting.ClockTime,
            }
        end
        pcall(function()
            Lighting.Brightness = S.cfg.fbLevel
            Lighting.ClockTime = 14
            Lighting.Ambient = Color3.fromRGB(185, 185, 185)
            Lighting.OutdoorAmbient = Color3.fromRGB(185, 185, 185)
            Lighting.GlobalShadows = false
        end)
    elseif S.fbOrig then
        local o = S.fbOrig
        S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
            Lighting.ClockTime = o.ClockTime
            Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
        end)
    end

    if S.cfg.noFog then
        if not S.fogOrig then
            S.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart }
        end
        pcall(function()
            Lighting.FogEnd = 100000
            Lighting.FogStart = 0
        end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not S.atmOrig[d] then
                    S.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                end
                pcall(function()
                    d.Density = 0
                    d.Haze = 0
                end)
            end
        end
    else
        if S.fogOrig then
            local o = S.fogOrig
            S.fogOrig = nil
            pcall(function()
                Lighting.FogEnd = o.FogEnd
                Lighting.FogStart = o.FogStart
            end)
        end
        for a, o in pairs(S.atmOrig) do
            if a and a.Parent then
                pcall(function()
                    a.Density = o.Density
                    a.Haze = o.Haze
                end)
            end
        end
        S.atmOrig = {}
    end

    if S.cfg.noBlur then
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("BlurEffect") or d:IsA("DepthOfFieldEffect") then
                if S.blurOrig[d] == nil then
                    S.blurOrig[d] = d.Enabled
                end
                pcall(function()
                    d.Enabled = false
                end)
            end
        end
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        local bg = pg and pg:FindFirstChild("Blur")
        if bg and bg:IsA("ScreenGui") then
            if S.blurOrig[bg] == nil then
                S.blurOrig[bg] = bg.Enabled
            end
            pcall(function()
                bg.Enabled = false
            end)
        end
    else
        for obj, orig in pairs(S.blurOrig) do
            if obj and obj.Parent then
                pcall(function()
                    obj.Enabled = orig
                end)
            end
        end
        S.blurOrig = {}
    end
end

local function applyComfort()
    local function setAttr(name, on, val)
        if on then
            if S.attrOrig[name] == nil then
                S.attrOrig[name] = LP:GetAttribute(name)
            end
            pcall(function()
                LP:SetAttribute(name, val)
            end)
        elseif S.attrOrig[name] ~= nil then
            local orig = S.attrOrig[name]
            S.attrOrig[name] = nil
            pcall(function()
                LP:SetAttribute(name, orig)
            end)
        end
    end
    setAttr("CameraShake", S.cfg.noShake, 0)
    setAttr("ViewBobbing", S.cfg.noBob, false)
    setAttr("Jumpscares", S.cfg.noJumpscare, false)
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if S.cfg.fovOn then
        if S.fovOrig == nil then
            S.fovOrig = { attr = LP:GetAttribute("TargetFOV"), cam = cam and cam.FieldOfView or 70 }
        end
        pcall(function()
            LP:SetAttribute("TargetFOV", S.cfg.fovVal)
        end)
        if cam then
            pcall(function()
                cam.FieldOfView = S.cfg.fovVal
            end)
        end
    elseif S.fovOrig then
        local o = S.fovOrig
        S.fovOrig = nil
        if o.attr ~= nil then
            pcall(function()
                LP:SetAttribute("TargetFOV", o.attr)
            end)
        end
        if cam then
            pcall(function()
                cam.FieldOfView = o.cam
            end)
        end
    end
end

local function applyMovement()
    if S.cfg.infStamina then
        local mx = tonumber(LP:GetAttribute("MaxStamina")) or 100
        if (tonumber(LP:GetAttribute("Stamina")) or 0) < mx then
            pcall(function()
                LP:SetAttribute("Stamina", mx)
            end)
        end
    end
    local c = LP.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hum then
        return
    end
    if S.cfg.speedOn then
        if S.speedOrig == nil then
            S.speedOrig = hum.WalkSpeed
        end
        if math.abs(hum.WalkSpeed - S.cfg.speedVal) > 0.2 then
            pcall(function()
                hum.WalkSpeed = S.cfg.speedVal
            end)
        end
    elseif S.speedOrig ~= nil then
        local o = S.speedOrig
        S.speedOrig = nil
        pcall(function()
            hum.WalkSpeed = o
        end)
    end
end

-- ── Config Persistence ────────────────────────────────────────────────────────

local cfgFile = "nsmw_demonology.json"
local syncUiFromCfg

local function saveConfig()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(S.cfg)
    end)
    if not ok then
        return false, "encode failed"
    end
    local okW, err = pcall(writefile, cfgFile, encoded)
    if not okW then
        return false, tostring(err)
    end
    return true, "saved"
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return false, "readfile unavailable"
    end
    if not isfile(cfgFile) then
        return false, "no saved config"
    end
    local okR, raw = pcall(readfile, cfgFile)
    if not okR or type(raw) ~= "string" then
        return false, "read failed"
    end
    local okD, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okD or type(data) ~= "table" then
        return false, "invalid json"
    end
    for k, v in pairs(data) do
        if S.cfg[k] ~= nil and type(S.cfg[k]) == type(v) then
            S.cfg[k] = v
        end
    end
    syncTracer()
    applyLighting()
    applyComfort()
    applyFov()
    applyMovement()
    if syncUiFromCfg then
        syncUiFromCfg()
    end
    return true, "loaded"
end

-- UI bootstrap (NSMW standalone GUI)
local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local okU, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
    end)
    if okU and type(body) == "string" then
        local fn = loadstring(body, "=nsmw-gui")
        if fn then
            local okM, mod = pcall(fn)
            if okM and type(mod) == "table" then
                guiLib = mod
            end
        end
    end
end

local function formatGhostEntry(gName)
    local evs = {}
    for _, g in ipairs(S.ghostDb) do
        if g.name == gName then
            for _, eid in ipairs(g.evidence) do
                evs[#evs + 1] = S.evNameById[eid] or tostring(eid)
            end
            break
        end
    end
    return string.format(
        "[%s] (%s)\n  %s",
        gName,
        #evs > 0 and table.concat(evs, " · ") or "?",
        ghostWiki[gName] or "No notes."
    )
end

local ui = nil
local lblIntel1, lblIntel2, lblEvAuto, lblEvMatches, lblLog, lblWikiLive

if type(guiLib) == "table" and guiLib.version == 2 then
    G.NSMW_GUI = guiLib
    ui = guiLib.new({
        title = "NSMW  ·  Demonology",
        config_path = "NSMW_UI/demonology_ui.json",
        on_unload = function()
            if S.unload then
                S.unload()
            end
        end,
    })
    S.window = ui
    S.hud = buildTacticalHud(ui)

    local function toast(msg)
        if msg and msg ~= "" then
            ui:notify({ title = "Demonology", text = tostring(msg), duration = 2.2 })
        end
    end
    local function toggle(group, key, title, cb, desc)
        local w = group:create_toggle({
            bind_id = key,
            title = title,
            description = desc,
            default = key and S.cfg[key] == true or false,
            callback = cb,
        })
        if key then
            S.uiChk[key] = w
        end
        return w
    end
    local function slider(group, key, title, mn, mx, inc, rounding, suffix, cb)
        local w = group:create_slider(nil, {
            title = title,
            minimum = mn,
            maximum = mx,
            default = S.cfg[key],
            increment = inc,
            rounding = rounding,
            suffix = suffix,
            callback = cb,
        })
        if key then
            S.uiChk[key] = w
        end
        return w
    end

    syncUiFromCfg = function()
        for k, w in pairs(S.uiChk) do
            if S.cfg[k] ~= nil and type(w.set_value) == "function" then
                pcall(function()
                    w:set_value(S.cfg[k], true)
                end)
            end
        end
    end

    local intelTab = ui:create_tab("Ghost Intel", "file:ghost", "Intel")
    local wikiTab = ui:create_tab("Wiki", "file:scroll", "Intel")
    local espTab = ui:create_tab("ESP & HUD", "file:visual", "Visuals")
    local visualsTab = ui:create_tab("Visuals", "file:cosmetics", "Visuals")
    local moveTab = ui:create_tab("Move & TP", "file:player", "Misc")
    local utilTab = ui:create_tab("Utility", "file:bolt", "Misc")

    -- Ghost Intel tab
    do
        local gTel = intelTab:create_group("Live Ghost Telemetry", "left")
        lblIntel1 = gTel:create_label(nil, { title = "Location", text = "scanning ghost..." })
        lblIntel2 = gTel:create_label(nil, { title = "Details", text = "-" })

        local gFeed = intelTab:create_group("Activity Feed", "left")
        lblLog = gFeed:create_label(nil, { title = "Recent Events", text = "no events yet" })

        local gEv = intelTab:create_group("Evidence (" .. tostring(#S.ghostDb) .. " ghosts)", "right")
        lblEvAuto = gEv:create_label(nil, { title = "Auto-detected", text = "none yet" })
        lblEvMatches = gEv:create_label(nil, { title = "Possible Ghosts", text = "all" })
        local evChks = S.hud.checks
        for id = 1, 8 do
            evChks[id] = gEv:create_toggle({
                bind_id = "evidence:" .. id,
                title = S.evNameById[id] or ("Evidence " .. tostring(id)),
                default = false,
                callback = function(v)
                    S.manualEv[id] = v and true or nil
                    computeMatchingGhosts()
                end,
            })
        end
        gEv:create_button(nil, {
            title = "Reset Evidence",
            button_text = "Reset",
            callback = function()
                S.manualEv, S.autoEv = {}, {}
                for _, w in pairs(evChks) do
                    pcall(function()
                        w:set_value(false, true)
                    end)
                end
                logEvent("Evidence reset")
                toast("Evidence reset")
            end,
        })
    end

    -- Wiki tab
    do
        local gCand = wikiTab:create_group("Active Candidates", "left")
        lblWikiLive = gCand:create_label(
            nil,
            { title = "Auto-Filtered", text = "Gather 1-2 evidences to narrow down candidate traits..." }
        )

        local gSearch = wikiTab:create_group("Search Wiki", "right")
        local lblSearchRes =
            gSearch:create_label(nil, { title = "Matches", text = "Type a ghost name or trait keyword..." })
        local function runSearch(q)
            q = tostring(q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            local lines = {}
            for _, g in ipairs(S.ghostDb) do
                local entry = formatGhostEntry(g.name)
                if q == "" or entry:lower():find(q, 1, true) then
                    lines[#lines + 1] = entry
                    if #lines >= 8 then
                        break
                    end
                end
            end
            lblSearchRes:set_text(#lines > 0 and table.concat(lines, "\n\n") or ("No ghosts matching: " .. q))
        end
        gSearch:create_textbox(
            nil,
            { title = "Keyword", placeholder = "demon / salt / light / speed...", callback = runSearch }
        )
        gSearch:create_dropdown(nil, {
            title = "Quick Filter",
            options = { "All", "salt", "light", "speed", "photo", "candle" },
            default = "All",
            callback = function(v)
                runSearch(v == "All" and "" or v)
            end,
        })
        runSearch("")
    end

    -- ESP & HUD tab
    do
        local gHud = espTab:create_group("Top Ghost Detector HUD", "left")
        toggle(gHud, "hudOn", "Show Top Detector HUD", function(v)
            S.cfg.hudOn = v
        end, "Status, distance, room, temperature and evidence")

        local gEsp = espTab:create_group("ESP Overlays", "right")
        toggle(gEsp, "espGhost", "Ghost ESP", function(v)
            S.cfg.espGhost = v
        end, "Model, room, distance, highlight")
        toggle(gEsp, "espTracer", "Ghost Tracer Line", function(v)
            S.cfg.espTracer = v
            syncTracer()
        end)
        toggle(gEsp, "espRoom", "Ghost Room + Temp", function(v)
            S.cfg.espRoom = v
        end)
        toggle(gEsp, "espEvidence", "Evidence ESP", function(v)
            S.cfg.espEvidence = v
        end, "Orb, handprints, glass, scratch")
        toggle(gEsp, "espFuse", "FuseBox ESP", function(v)
            S.cfg.espFuse = v
        end)
        toggle(gEsp, "espCursed", "Cursed Possessions ESP", function(v)
            S.cfg.espCursed = v
        end)
        toggle(gEsp, "espCoins", "Fortune Coins ESP", function(v)
            S.cfg.espCoins = v
        end)
        toggle(gEsp, "espItems", "Equipment / Items ESP", function(v)
            S.cfg.espItems = v
        end)
        toggle(gEsp, "espPlayers", "Teammate ESP", function(v)
            S.cfg.espPlayers = v
        end)
    end

    -- Visuals tab
    do
        local gLight = visualsTab:create_group("Lighting & Night Vision", "left")
        toggle(gLight, "fullbright", "Fullbright / Night Vision", function(v)
            S.cfg.fullbright = v
            applyLighting()
        end)
        slider(gLight, "fbLevel", "Brightness", 1.5, 3.5, 0.1, false, "", function(v)
            S.cfg.fbLevel = v
            if S.cfg.fullbright then
                applyLighting()
            end
        end)
        toggle(gLight, "noFog", "No Fog", function(v)
            S.cfg.noFog = v
            applyLighting()
        end)
        toggle(gLight, "noBlur", "No Blur", function(v)
            S.cfg.noBlur = v
            applyLighting()
        end)

        local gComf = visualsTab:create_group("Comfort & Flashlight", "right")
        toggle(gComf, "noShake", "Disable Camera Shake", function(v)
            S.cfg.noShake = v
            applyComfort()
        end)
        toggle(gComf, "noBob", "Disable View Bobbing", function(v)
            S.cfg.noBob = v
            applyComfort()
        end)
        toggle(gComf, "noJumpscare", "Disable Jumpscares", function(v)
            S.cfg.noJumpscare = v
            applyComfort()
        end)
        toggle(gComf, "fovOn", "Override FOV", function(v)
            S.cfg.fovOn = v
            applyFov()
        end)
        slider(gComf, "fovVal", "FOV", 60, 120, 1, true, "", function(v)
            S.cfg.fovVal = math.floor(v + 0.5)
            if S.cfg.fovOn then
                applyFov()
            end
        end)
        local flashMap = {
            White = "1, 1, 1",
            Warm = "1, 0.85, 0.6",
            Cyan = "0.4, 0.9, 1",
            Red = "1, 0.25, 0.25",
            UV = "0.7, 0.3, 1",
        }
        gComf:create_dropdown(nil, {
            title = "Flashlight Color",
            options = { "White", "Warm", "Cyan", "Red", "UV" },
            default = "White",
            callback = function(v)
                if S.flashOrig == nil then
                    S.flashOrig = LP:GetAttribute("FlashlightColor")
                end
                pcall(function()
                    LP:SetAttribute("FlashlightColor", flashMap[v] or "1, 1, 1")
                end)
            end,
        })
    end

    -- Move & TP tab
    do
        local gMove = moveTab:create_group("Movement", "left")
        toggle(gMove, "infStamina", "Infinite Stamina", function(v)
            S.cfg.infStamina = v
            applyMovement()
        end)
        toggle(gMove, "speedOn", "Custom WalkSpeed", function(v)
            S.cfg.speedOn = v
            applyMovement()
        end)
        slider(gMove, "speedVal", "WalkSpeed", 10, 30, 1, true, "", function(v)
            S.cfg.speedVal = math.floor(v + 0.5)
            if S.cfg.speedOn then
                applyMovement()
            end
        end)

        local gTp = moveTab:create_group("Quick Teleports", "right")
        gTp:create_button(nil, {
            title = "Base Camp (Safe)",
            button_text = "TP",
            callback = function()
                local _, m = tpBaseCamp()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "Ghost Room",
            button_text = "TP",
            callback = function()
                local _, m = tpGhostRoom()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "FuseBox",
            button_text = "TP",
            callback = function()
                local _, m = tpFuseBox()
                toast(m)
            end,
        })
        gTp:create_button(nil, {
            title = "Cursed Item",
            button_text = "TP",
            callback = function()
                local _, m = tpCursed()
                toast(m)
            end,
        })
    end

    -- Utility tab
    do
        local gAct = utilTab:create_group("Investigation & Config", "left")
        toggle(gAct, "autoSpiritBox", "Auto Ask Spirit Box", function(v)
            S.cfg.autoSpiritBox = v
            toast(v and "Auto Spirit Box ON" or "Auto Spirit Box OFF")
        end, "Every 2.15s while holding")
        gAct:create_button(nil, {
            title = "Toggle FuseBox",
            button_text = "Toggle",
            callback = function()
                local ev = ReplicatedStorage:FindFirstChild("Events")
                local rem = ev and ev:FindFirstChild("ToggleFuseBox")
                if rem then
                    pcall(function()
                        rem:FireServer()
                    end)
                    toast("toggled fusebox")
                else
                    toast("remote missing")
                end
            end,
        })
        gAct:create_button(nil, {
            title = "Return to Lobby",
            button_text = "Lobby",
            callback = function()
                local ev = ReplicatedStorage:FindFirstChild("Events")
                local rem = ev and ev:FindFirstChild("RequestReturnToLobby")
                if rem then
                    pcall(function()
                        rem:FireServer()
                    end)
                    toast("returning to lobby")
                else
                    toast("remote missing")
                end
            end,
        })
        toggle(gAct, "antiAfk", "Anti-AFK", function(v)
            S.cfg.antiAfk = v
        end)
        gAct:create_button(nil, {
            title = "Save Config",
            button_text = "Save",
            callback = function()
                local _, m = saveConfig()
                toast("config: " .. m)
            end,
        })
        gAct:create_button(nil, {
            title = "Load Config",
            button_text = "Load",
            callback = function()
                local _, m = loadConfig()
                toast("config: " .. m)
            end,
        })
    end
    ui:create_settings({
        version = "v" .. S.version:match("[%d.]+$"),
        description = "Ghost telemetry, evidence tracking, activity feed and ghost wiki.",
    })
end

-- Loops & lifecycle
conn(LP.Idled:Connect(function()
    if not S.cfg.antiAfk then
        return
    end
    local ok, vu = pcall(function()
        return game:GetService("VirtualUser")
    end)
    if ok and vu then
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end))

loop(function()
    while alive() do
        pcall(stepEspAndHud)
        if S.cfg.infStamina or S.cfg.speedOn then
            pcall(applyMovement)
        end
        task.wait(0.10)
    end
end)

local spiritCats = { "Location", "Aggression", "Age" }
local function stepAutoSpiritBox()
    if not S.cfg.autoSpiritBox or S.autoEv[2] then
        return
    end
    local now = os.clock()
    if (now - S.lastSpiritAskAt) < 2.15 then
        return
    end
    local char = LP.Character
    if not char then
        return
    end
    local sb = nil
    for _, m in ipairs(char:GetChildren()) do
        if m:GetAttribute("ItemName") == "Spirit Box" then
            sb = m
            break
        end
    end
    local evs = sb and ReplicatedStorage:FindFirstChild("Events") or nil
    if not evs then
        return
    end
    if sb:GetAttribute("Enabled") ~= true then
        local tog = evs:FindFirstChild("ToggleItemState")
        if tog then
            pcall(function()
                tog:FireServer(sb)
            end)
        end
    end
    local ask = evs:FindFirstChild("AskSpiritBoxFromUI")
    if ask then
        S.lastSpiritAskAt = now
        S.spiritAskIdx = (S.spiritAskIdx % #spiritCats) + 1
        pcall(function()
            ask:FireServer(spiritCats[S.spiritAskIdx], 1)
        end)
    end
end

loop(function()
    while alive() do
        pcall(scanEvidence)
        if S.cfg.autoSpiritBox then
            pcall(stepAutoSpiritBox)
        end
        local matches, g = computeMatchingGhosts(), getGhost()
        if lblIntel1 then
            if g then
                lblIntel1:set_text(
                    string.format(
                        "Fav: %s | Cur: %s | Dist: %s | Speed: %.1f",
                        tostring(g:GetAttribute("FavoriteRoom") or "-"),
                        tostring(g:GetAttribute("CurrentRoom") or "-"),
                        S.ghostDist < 9000 and (tostring(math.floor(S.ghostDist + 0.5)) .. "m") or "-",
                        S.ghostSpeed
                    )
                )
                lblIntel2:set_text(
                    string.format(
                        "%s · %s, Age %s | Photo: %s | LowTemp: %.1f°C (%s)",
                        tostring(g:GetAttribute("VisualModel") or "?"),
                        tostring(g:GetAttribute("Gender") or "?"),
                        tostring(g:GetAttribute("Age") or "?"),
                        g:GetAttribute("PhotoRewardAvailable") and "ready" or "taken",
                        S.lowestTemp < 90 and S.lowestTemp or 0,
                        S.lowestRoom
                    )
                )
            else
                lblIntel1:set_text("Waiting for Job Site / Ghost model...")
                lblIntel2:set_text("-")
            end
        end
        if lblEvAuto then
            local autoNames = {}
            for id = 1, 8 do
                if S.autoEv[id] then
                    autoNames[#autoNames + 1] = S.evNameById[id]
                end
            end
            lblEvAuto:set_text(#autoNames > 0 and table.concat(autoNames, ", ") or "none yet")
        end
        if lblEvMatches then
            if #matches == 0 then
                lblEvMatches:set_text("0 matches — check evidence")
            elseif #matches <= 8 then
                lblEvMatches:set_text(string.format("%d: %s", #matches, table.concat(matches, ", ")))
            else
                lblEvMatches:set_text(
                    string.format(
                        "%d: %s, +%d more",
                        #matches,
                        table.concat({ matches[1], matches[2], matches[3], matches[4], matches[5] }, ", "),
                        #matches - 5
                    )
                )
            end
        end
        if lblWikiLive then
            if #matches == 0 then
                lblWikiLive:set_text(
                    (S.autoEv[5] or S.manualEv[5])
                            and "0 matches! Doppelganger can fake Ghost Orb — try unchecking Orb."
                        or "0 matches — double-check manual evidence."
                )
            elseif #matches <= 6 then
                local blocks = {}
                for _, gName in ipairs(matches) do
                    blocks[#blocks + 1] = formatGhostEntry(gName)
                end
                lblWikiLive:set_text(table.concat(blocks, "\n\n"))
            else
                lblWikiLive:set_text(string.format("%d candidates remaining — gather 1-2 more evidences.", #matches))
            end
        end
        if lblLog then
            lblLog:set_text(#S.eventsLog > 0 and table.concat(S.eventsLog, "\n") or "no events yet")
        end
        if S.cfg.fullbright or S.cfg.noFog or S.cfg.noBlur then
            pcall(applyLighting)
        end
        if S.cfg.fovOn then
            pcall(applyFov)
        end
        task.wait(0.55)
    end
end)

S.unload = function()
    if S.dead then
        return
    end
    S.dead = true
    S.hud = nil
    pcall(espClearAll)
    pcall(function()
        S.cfg.infStamina, S.cfg.speedOn = false, false
        applyMovement()
    end)
    pcall(function()
        S.cfg.fullbright, S.cfg.noFog, S.cfg.noBlur = false, false, false
        applyLighting()
    end)
    pcall(function()
        S.cfg.noShake, S.cfg.noBob, S.cfg.noJumpscare = false, false, false
        applyComfort()
    end)
    pcall(function()
        S.cfg.fovOn = false
        applyFov()
    end)
    if S.flashOrig ~= nil then
        pcall(function()
            LP:SetAttribute("FlashlightColor", S.flashOrig)
        end)
        S.flashOrig = nil
    end
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    if ui and ui.unload then
        pcall(function()
            ui:unload()
        end)
    end
end

S.api = {
    scanEvidence = scanEvidence,
    computeMatchingGhosts = computeMatchingGhosts,
    tpBaseCamp = tpBaseCamp,
    tpGhostRoom = tpGhostRoom,
    tpFuseBox = tpFuseBox,
    tpCursed = tpCursed,
    applyLighting = applyLighting,
    applyComfort = applyComfort,
    applyFov = applyFov,
    applyMovement = applyMovement,
    saveConfig = saveConfig,
    loadConfig = loadConfig,
    unload = S.unload,
}

pcall(loadConfig)
say("hub ready v2.2 (" .. tostring(#S.ghostDb) .. " ghosts, generation " .. tostring(myGen) .. ")")
return { version = S.version, unload = S.unload }
