-- NSMW · Demonology v2.0
local Players          = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local HttpService      = game:GetService("HttpService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then return "NSMW DEMONOLOGY: no LocalPlayer" end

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
    hudCollapsed = false,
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
local MYGEN = S.gen

local function say(msg, kind)
    print((kind == "warn" and "[demonology:warn] " or "[demonology] ") .. tostring(msg))
end

local function logEvent(text)
    local t = os.date("%H:%M:%S")
    table.insert(S.eventsLog, 1, string.format("[%s] %s", t, tostring(text)))
    while #S.eventsLog > 8 do table.remove(S.eventsLog) end
end

local function alive()
    return not S.dead and S.gen == MYGEN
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

local EV_LABELS = {
    [1] = "EMF 5",
    [2] = "Spirit Box",
    [3] = "Writing",
    [4] = "Freezing",
    [5] = "Ghost Orb",
    [6] = "Handprints",
    [7] = "Laser",
    [8] = "Wither",
}

local GHOST_WIKI = {
    Aswang       = "Permanently gains speed after every kill. TEST: drop Salt -> slows down when stepping in salt.",
    Banshee      = "Breaks glass more often & has a distinct wail during hunts. TEST: listen for unique wail / check Broken Glass.",
    Demon        = "Hunts at high energy & chains hunts back-to-back. TEST: Crosses are much more effective at stopping hunts.",
    Doppelganger = "Mimics other ghosts' abilities & can fake Ghost Orb! TEST: if Orb is present with 0 matches, suspect Doppelganger.",
    Draugr       = "Targets the hunter with the highest energy. TEST: Rock Salt only slows Draugr down (does not block it).",
    Dullahan     = "Gains speed the longer it keeps line-of-sight on its target. TEST: take a photo -> appears headless in photos!",
    Dybbuk       = "Can throw player corpses. TEST: play a Music Box -> gets stunned the first time it is played.",
    Eidolon      = "Shows up in photos even while invisible! TEST: taking its photo immediately triggers a hunt.",
    Entity       = "Can teleport itself & teleport items before throwing them. TEST: watch for sudden room teleports / item teleports.",
    Ghoul        = "May get enraged & hunt if it hears talking/Spirit Box. TEST: cannot disable electronics or static cameras during hunts.",
    Keres        = "Targets the lowest-energy hunter; loses speed after each kill. TEST: keep energy high & watch speed drop post-kill.",
    Leviathan    = "Can flicker electronics & shut off lights OUTSIDE of hunts. TEST: watch for light/gear glitches when not hunting.",
    Nightmare    = "Causes hallucinations & hunts much more often in the dark. TEST: keep lights ON to suppress hunts.",
    Oni          = "Sprints fast during hunts & manifests much more often. TEST: watch for high hunt speed on HUD + frequent manifestations.",
    Phantom      = "Blinks slower during hunts & moves faster while invisible. TEST: watch for slow blink intervals during a chase.",
    Ravager      = "Throws multiple objects at once. TEST: every ability/throw leaves an EMF Level 5 reading.",
    Revenant     = "Very short hunt cooldown, but rests after killing someone. TEST: time the short gap between consecutive hunts.",
    Shadow       = "Barely alters temperature & is less active in lit rooms. TEST: turn lights ON -> activity drops noticeably.",
    Siren        = "Slows players it sees during hunts & always answers in a female voice on Spirit Box with a distinct hum.",
    Specter      = "Throws items frequently & never roams out of its Favorite Room except during hunts. TEST: CurrentRoom stays FavoriteRoom.",
    Spirit       = "No documented strengths. TEST: can change the flame color of lit candles!",
    Umbra        = "Makes ZERO footstep sounds during hunts! TEST: slows down drastically when moving through lit rooms.",
    Vesper       = "Hunts solely by sound & can track through walls. TEST: stay silent to test if it loses track of you.",
    Vex          = "Can walk straight through walls! TEST: completely invisible on LIDAR Scans.",
    Wisp         = "Can walk through fire (Holy Oil) & always starts hunts from its Favorite Room. TEST: cannot blow out candles.",
    Wraith       = "Rapidly drains hunter energy. TEST: refuses to step in lines of Salt (salt stays undisturbed).",
    Wretch       = "Moves faster as average team energy drops. TEST: refuses to start a hunt near a lit flame/candle.",
}

local function loadGhostDatabase()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    if not mods then return end
    local evMod = mods:FindFirstChild("EvidenceTypes")
    if evMod then
        local ok, tbl = pcall(require, evMod)
        if ok and type(tbl) == "table" then
            for name, id in pairs(tbl) do
                if type(id) == "number" then
                    S.evNameById[id] = EV_LABELS[id] or tostring(name)
                end
            end
        end
    end
    for id, label in pairs(EV_LABELS) do
        if not S.evNameById[id] then S.evNameById[id] = label end
    end

    local gtDir = mods:FindFirstChild("GhostTypes")
    if gtDir then
        local list = {}
        for _, m in ipairs(gtDir:GetChildren()) do
            if m:IsA("ModuleScript") then
                local ok, d = pcall(require, m)
                if ok and type(d) == "table" and type(d.Evidence) == "table" then
                    local evSet = {}
                    for _, eid in ipairs(d.Evidence) do evSet[eid] = true end
                    list[#list + 1] = {
                        name = tostring(d.Name or m.Name),
                        evidence = d.Evidence,
                        evSet = evSet,
                    }
                end
            end
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        S.ghostDb = list
    end
end
loadGhostDatabase()

-- ── Live Ghost, Evidence & Movement Helpers ──────────────────────────────────

local function getGhost()
    return workspace:FindFirstChild("Ghost")
end

local function getGhostPart(g)
    if not g then return nil end
    return g:FindFirstChild("HumanoidRootPart") or g.PrimaryPart
        or g:FindFirstChild("Torso") or g:FindFirstChildWhichIsA("BasePart")
end

local function partOf(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart")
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
    if r then return r.Position end
    local cam = workspace.CurrentCamera
    return cam and cam.CFrame.Position or Vector3.new()
end

local function isGhostManifested(g)
    if not g then return false end
    if g:GetAttribute("Hunting") == true or g:GetAttribute("IsHunting") == true then return true end
    if g:GetAttribute("LaserVisible") == true then return false end
    local vp = g:FindFirstChild("VisibleParts")
    if vp then
        for _, d in ipairs(vp:GetDescendants()) do
            if d:IsA("BasePart") and d.Transparency < 0.75 then return true end
        end
    end
    return false
end

local function markAutoEvidence(id, reason)
    if S.autoEv[id] then return end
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
                if alive() then markAutoEvidence(8, "ObjectWithered") end
            end))
        end
        local bubble = evs:FindFirstChild("CreateChatBubble")
        if bubble and bubble:IsA("RemoteEvent") then
            conn(bubble.OnClientEvent:Connect(function(target, msg)
                if not alive() then return end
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
                lowT = t; lowR = r.Name
            end
        end
    end
    if lowT < 999 then
        S.lowestTemp = lowT
        S.lowestRoom = lowR
        if lowT < 0 then markAutoEvidence(4, string.format("%.1f°C in %s", lowT, lowR)) end
    end

    local orb = workspace:FindFirstChild("GhostOrb")
    if orb then
        local active = (orb.Transparency < 0.99)
            or (orb:FindFirstChild("Glow") ~= nil)
            or (orb:FindFirstChildOfClass("Trail") ~= nil)
            or (#orb:GetChildren() > 0)
        if active then markAutoEvidence(5, "GhostOrb present") end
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
            if S.lastGhostRoom ~= "" then logEvent("Ghost moved -> " .. curRm) end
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
            local lvl = tonumber(m:GetAttribute("ReadingLevel") or m:GetAttribute("EMFLevel") or m:GetAttribute("Reading")) or 0
            if lvl >= 5 then markAutoEvidence(1, "EMF 5") end
        elseif nm == "Spirit Book" then
            local wrote = (m:GetAttribute("Written") == true) or (m:GetAttribute("HasWriting") == true) or (prt == "GhostWriting")
            if not wrote then
                for _, d in ipairs(m:GetDescendants()) do
                    if d:IsA("Decal") and d.Texture ~= "" then wrote = true; break end
                end
            end
            if wrote then markAutoEvidence(3, "Spirit Book") end
        elseif nm == "Spirit Box" then
            local gt = m:FindFirstChild("GhostTalk", true)
            if gt and gt:IsA("BasePart") and gt.Material == Enum.Material.Neon then
                markAutoEvidence(2, "Spirit Box GhostTalk")
            end
        end
    end

    local wsItems = workspace:FindFirstChild("Items")
    if wsItems then
        for _, m in ipairs(wsItems:GetChildren()) do checkItemModel(m) end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then
            for _, m in ipairs(plr.Character:GetChildren()) do
                if m:GetAttribute("ItemName") ~= nil then checkItemModel(m) end
            end
        end
    end
end

local function computeMatchingGhosts()
    local active = {}
    for id = 1, 8 do
        if S.autoEv[id] or S.manualEv[id] then active[id] = true end
    end
    local matches = {}
    for _, g in ipairs(S.ghostDb) do
        local ok = true
        for id in pairs(active) do
            if not g.evSet[id] then ok = false; break end
        end
        if ok then matches[#matches + 1] = g.name end
    end
    S.lastMatches = matches
    return matches, active
end

-- ── Quick Teleports ───────────────────────────────────────────────────────────

local function teleportToPos(pos, label)
    local r = myRoot()
    if not r then return false, "no character" end
    pcall(function() r.CFrame = CFrame.new(pos + Vector3.new(0, 3.2, 0)) end)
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
    if not p then return false, "Base Camp not found" end
    return teleportToPos(p.Position, "Base Camp")
end

local function tpGhostRoom()
    local g = getGhost()
    local fav = g and tostring(g:GetAttribute("FavoriteRoom") or "")
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("Rooms")
    local rObj = (rooms and fav ~= "") and rooms:FindFirstChild(fav)
    local p = partOf(rObj)
    if not p then return false, "Ghost Room not found" end
    return teleportToPos(p.Position, fav)
end

local function tpFuseBox()
    local map = workspace:FindFirstChild("Map")
    local fb = map and map:FindFirstChild("FuseBox")
    local p = partOf(fb)
    if not p then return false, "FuseBox not found" end
    return teleportToPos(p.Position, "FuseBox")
end

local function tpCursed()
    local cp = workspace:FindFirstChild("CursedPossessionHolder")
    local first = cp and cp:GetChildren()[1]
    local p = partOf(first)
    if not p then return false, "no cursed possession found" end
    return teleportToPos(p.Position, first.Name)
end

-- ── Top Ghost Detector HUD + ESP + Tracer ────────────────────────────────────

local COL_SAFE   = Color3.fromRGB(75, 225, 145)
local COL_WARN   = Color3.fromRGB(255, 195, 70)
local COL_HUNT   = Color3.fromRGB(255, 65, 75)
local COL_GHOST  = Color3.fromRGB(255, 75, 75)
local COL_ROOM   = Color3.fromRGB(110, 210, 255)
local COL_EVID   = Color3.fromRGB(95, 245, 215)
local COL_FUSE   = Color3.fromRGB(255, 210, 75)
local COL_CURSED = Color3.fromRGB(205, 120, 255)
local COL_ITEM   = Color3.fromRGB(115, 240, 165)
local COL_COIN   = Color3.fromRGB(255, 225, 95)
local COL_PLAYER = Color3.fromRGB(125, 200, 255)

local function clearTracer()
    if S.tracerConn then pcall(function() S.tracerConn:Disconnect() end); S.tracerConn = nil end
    if S.tracerLine then pcall(function() S.tracerLine:Remove() end); S.tracerLine = nil end
end

local function syncTracer()
    if not S.cfg.espTracer then clearTracer(); return end
    if S.tracerConn then return end
    local okD, ln = pcall(function()
        local d = Drawing.new("Line")
        d.Thickness = 1.8
        d.Transparency = 0.85
        d.Visible = false
        return d
    end)
    if not okD or not ln then return end
    S.tracerLine = ln
    S.tracerConn = RunService.RenderStepped:Connect(function()
        if S.dead or not S.cfg.espTracer or not S.tracerLine then clearTracer(); return end
        local cam = workspace.CurrentCamera
        local g = getGhost()
        local gp = getGhostPart(g)
        if not (cam and gp and gp.Parent) then S.tracerLine.Visible = false; return end
        local sp, on = cam:WorldToViewportPoint(gp.Position)
        if on and sp.Z > 0 then
            local vp = cam.ViewportSize
            S.tracerLine.From = Vector2.new(vp.X * 0.5, vp.Y - 14)
            S.tracerLine.To = Vector2.new(sp.X, sp.Y)
            S.tracerLine.Color = S.ghostVisible and COL_HUNT or COL_GHOST
            S.tracerLine.Visible = true
        else
            S.tracerLine.Visible = false
        end
    end)
end

local function espDropEntry(key)
    local e = S.espEntries[key]
    if not e then return end
    S.espEntries[key] = nil
    pcall(function() if e.bb then e.bb:Destroy() end end)
    pcall(function() if e.hl then e.hl:Destroy() end end)
end

local function espClearAll()
    clearTracer()
    for k in pairs(S.espEntries) do espDropEntry(k) end
    if S.espGui then
        pcall(function() S.espGui:Destroy() end)
        S.espGui = nil
        S.hud = nil
    end
    if S.espHlFolder then pcall(function() S.espHlFolder:Destroy() end); S.espHlFolder = nil end
end

local EV_SHORT = { "EMF", "BOX", "BOOK", "FREEZ", "ORB", "PRINT", "LASER", "WITHR" }

local function makeGlassCapsule(parent, name, w, h, radius)
    local wrap = Instance.new("Frame")
    wrap.Name = name
    wrap.Size = UDim2.fromOffset(w, h)
    wrap.BackgroundTransparency = 1
    wrap.Parent = parent

    local shadow = Instance.new("Frame")
    shadow.Size = UDim2.new(1, 4, 1, 5)
    shadow.Position = UDim2.fromOffset(-2, 1)
    shadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    shadow.BackgroundTransparency = 0.72
    shadow.BorderSizePixel = 0
    shadow.ZIndex = 1
    shadow.Parent = wrap
    local shC = Instance.new("UICorner"); shC.CornerRadius = UDim.new(0, radius + 2); shC.Parent = shadow

    local glass = Instance.new("Frame")
    glass.Name = "Glass"
    glass.Size = UDim2.fromScale(1, 1)
    glass.BackgroundColor3 = Color3.fromRGB(24, 31, 46)
    glass.BackgroundTransparency = 0.28
    glass.BorderSizePixel = 0
    glass.ClipsDescendants = true
    glass.ZIndex = 2
    glass.Parent = wrap
    local gC = Instance.new("UICorner"); gC.CornerRadius = UDim.new(0, radius); gC.Parent = glass

    local gGrad = Instance.new("UIGradient")
    gGrad.Rotation = 135
    gGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(58, 72, 102)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(20, 26, 38)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(34, 44, 64)),
    })
    gGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.20),
        NumberSequenceKeypoint.new(0.5, 0.36),
        NumberSequenceKeypoint.new(1, 0.24),
    })
    gGrad.Parent = glass

    local rim = Instance.new("UIStroke")
    rim.Thickness = 1.25
    rim.Color = Color3.fromRGB(255, 255, 255)
    rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    rim.Parent = glass
    local rimGrad = Instance.new("UIGradient")
    rimGrad.Rotation = 35
    rimGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.38),
        NumberSequenceKeypoint.new(0.32, 0.86),
        NumberSequenceKeypoint.new(0.68, 0.88),
        NumberSequenceKeypoint.new(1, 0.48),
    })
    rimGrad.Parent = rim

    -- Top curved specular lens shimmer (signature iOS Liquid Glass highlight)
    local sheen = Instance.new("Frame")
    sheen.Name = "Sheen"
    sheen.Size = UDim2.new(0.76, 0, 0, 1)
    sheen.Position = UDim2.new(0.12, 0, 0, 1)
    sheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    sheen.BorderSizePixel = 0
    sheen.ZIndex = 4
    sheen.Parent = glass
    local sGrad = Instance.new("UIGradient")
    sGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.3, 0.32),
        NumberSequenceKeypoint.new(0.7, 0.42),
        NumberSequenceKeypoint.new(1, 1),
    })
    sGrad.Parent = sheen

    return wrap, glass, rim
end

local function buildTacticalHud(sg)
    local LEFT_W, RIGHT_W, H = 228, 336, 54
    local root = Instance.new("Frame")
    root.Name = "GhostDetectorHUD"
    root.AnchorPoint = Vector2.new(0.5, 0)
    root.Position = UDim2.new(0.5, 0, 0, 10)
    root.Size = UDim2.fromOffset(S.hudCollapsed and LEFT_W or (LEFT_W + 8 + RIGHT_W), H)
    root.BackgroundTransparency = 1
    root.Visible = false
    root.Parent = sg

    local duoLayout = Instance.new("UIListLayout")
    duoLayout.FillDirection = Enum.FillDirection.Horizontal
    duoLayout.Padding = UDim.new(0, 8)
    duoLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    duoLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    duoLayout.Parent = root

    -- ── Left Capsule: Dynamic Ghost Status Island ──
    local leftWrap, leftGlass = makeGlassCapsule(root, "StatusIsland", LEFT_W, H, 22)

    local halo = Instance.new("Frame")
    halo.Size = UDim2.fromOffset(16, 16)
    halo.Position = UDim2.fromOffset(12, 9)
    halo.BackgroundColor3 = COL_SAFE
    halo.BackgroundTransparency = 0.76
    halo.BorderSizePixel = 0
    halo.ZIndex = 3
    halo.Parent = leftGlass
    local hC = Instance.new("UICorner"); hC.CornerRadius = UDim.new(1, 0); hC.Parent = halo

    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(8, 8)
    dot.Position = UDim2.new(0.5, -4, 0.5, -4)
    dot.BackgroundColor3 = COL_SAFE
    dot.BorderSizePixel = 0
    dot.ZIndex = 4
    dot.Parent = halo
    local dC = Instance.new("UICorner"); dC.CornerRadius = UDim.new(1, 0); dC.Parent = dot

    local stateLbl = Instance.new("TextLabel")
    stateLbl.Size = UDim2.fromOffset(72, 18)
    stateLbl.Position = UDim2.fromOffset(33, 8)
    stateLbl.BackgroundTransparency = 1
    stateLbl.Font = Enum.Font.GothamBlack
    stateLbl.TextSize = 11
    stateLbl.TextXAlignment = Enum.TextXAlignment.Left
    stateLbl.TextColor3 = COL_SAFE
    stateLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    stateLbl.TextStrokeTransparency = 0.8
    stateLbl.Text = "SAFE"
    stateLbl.ZIndex = 3
    stateLbl.Parent = leftGlass

    local distLbl = Instance.new("TextLabel")
    distLbl.Size = UDim2.fromOffset(48, 18)
    distLbl.Position = UDim2.new(1, -86, 0, 8)
    distLbl.BackgroundTransparency = 1
    distLbl.Font = Enum.Font.GothamBlack
    distLbl.TextSize = 12
    distLbl.TextXAlignment = Enum.TextXAlignment.Right
    distLbl.TextColor3 = COL_SAFE
    distLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    distLbl.TextStrokeTransparency = 0.8
    distLbl.Text = "--"
    distLbl.ZIndex = 3
    distLbl.Parent = leftGlass

    local miniBtn = Instance.new("TextButton")
    miniBtn.Size = UDim2.fromOffset(22, 18)
    miniBtn.Position = UDim2.new(1, -32, 0, 8)
    miniBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    miniBtn.BackgroundTransparency = 0.88
    miniBtn.BorderSizePixel = 0
    miniBtn.AutoButtonColor = false
    miniBtn.Font = Enum.Font.GothamBold
    miniBtn.TextSize = 11
    miniBtn.TextColor3 = Color3.fromRGB(226, 236, 255)
    miniBtn.Text = S.hudCollapsed and "+" or "—"
    miniBtn.ZIndex = 4
    miniBtn.Parent = leftGlass
    local mC = Instance.new("UICorner"); mC.CornerRadius = UDim.new(1, 0); mC.Parent = miniBtn

    local roomLbl = Instance.new("TextLabel")
    roomLbl.Size = UDim2.new(1, -96, 0, 16)
    roomLbl.Position = UDim2.fromOffset(14, 29)
    roomLbl.BackgroundTransparency = 1
    roomLbl.Font = Enum.Font.GothamSemibold
    roomLbl.TextSize = 11
    roomLbl.TextXAlignment = Enum.TextXAlignment.Left
    roomLbl.TextTruncate = Enum.TextTruncate.AtEnd
    roomLbl.TextColor3 = Color3.fromRGB(232, 240, 255)
    roomLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    roomLbl.TextStrokeTransparency = 0.82
    roomLbl.Text = "Waiting for Job Site..."
    roomLbl.ZIndex = 3
    roomLbl.Parent = leftGlass

    local tempLbl = Instance.new("TextLabel")
    tempLbl.Size = UDim2.fromOffset(52, 16)
    tempLbl.Position = UDim2.new(1, -78, 0, 29)
    tempLbl.BackgroundTransparency = 1
    tempLbl.Font = Enum.Font.GothamBold
    tempLbl.TextSize = 10
    tempLbl.TextXAlignment = Enum.TextXAlignment.Right
    tempLbl.TextColor3 = Color3.fromRGB(186, 204, 232)
    tempLbl.Text = "--"
    tempLbl.ZIndex = 3
    tempLbl.Parent = leftGlass

    local fuseDot = Instance.new("Frame")
    fuseDot.Size = UDim2.fromOffset(7, 7)
    fuseDot.Position = UDim2.new(1, -20, 0, 34)
    fuseDot.BackgroundColor3 = COL_HUNT
    fuseDot.BorderSizePixel = 0
    fuseDot.ZIndex = 3
    fuseDot.Parent = leftGlass
    local fC = Instance.new("UICorner"); fC.CornerRadius = UDim.new(1, 0); fC.Parent = fuseDot

    local proxTrack = Instance.new("Frame")
    proxTrack.Size = UDim2.new(0.78, 0, 0, 2)
    proxTrack.Position = UDim2.new(0.11, 0, 1, -4)
    proxTrack.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    proxTrack.BackgroundTransparency = 0.88
    proxTrack.BorderSizePixel = 0
    proxTrack.ZIndex = 3
    proxTrack.Parent = leftGlass
    local ptC = Instance.new("UICorner"); ptC.CornerRadius = UDim.new(1, 0); ptC.Parent = proxTrack

    local proxFill = Instance.new("Frame")
    proxFill.Size = UDim2.new(0.08, 0, 1, 0)
    proxFill.BackgroundColor3 = COL_SAFE
    proxFill.BorderSizePixel = 0
    proxFill.ZIndex = 4
    proxFill.Parent = proxTrack
    local pfC = Instance.new("UICorner"); pfC.CornerRadius = UDim.new(1, 0); pfC.Parent = proxFill

    -- ── Right Capsule: Evidence Pills & Ghost Verdict Glass ──
    local rightWrap, rightGlass = makeGlassCapsule(root, "EvidenceIsland", RIGHT_W, H, 22)
    rightWrap.Visible = not S.hudCollapsed

    local evRow = Instance.new("Frame")
    evRow.Size = UDim2.new(1, -20, 0, 20)
    evRow.Position = UDim2.fromOffset(10, 7)
    evRow.BackgroundTransparency = 1
    evRow.ZIndex = 3
    evRow.Parent = rightGlass
    local evLayout = Instance.new("UIListLayout")
    evLayout.FillDirection = Enum.FillDirection.Horizontal
    evLayout.Padding = UDim.new(0, 3)
    evLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    evLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    evLayout.Parent = evRow

    local evChips = {}
    for id = 1, 8 do
        local chip = Instance.new("TextButton")
        chip.Size = UDim2.fromOffset(36, 18)
        chip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        chip.BackgroundTransparency = 0.91
        chip.BorderSizePixel = 0
        chip.AutoButtonColor = false
        chip.Font = Enum.Font.GothamBold
        chip.TextSize = 8
        chip.TextColor3 = Color3.fromRGB(162, 178, 206)
        chip.Text = EV_SHORT[id]
        chip.ZIndex = 4
        chip.Parent = evRow
        local chC = Instance.new("UICorner"); chC.CornerRadius = UDim.new(1, 0); chC.Parent = chip
        local chS = Instance.new("UIStroke")
        chS.Thickness = 1
        chS.Color = Color3.fromRGB(255, 255, 255)
        chS.Transparency = 0.86
        chS.Parent = chip
        chip.MouseButton1Click:Connect(function()
            S.manualEv[id] = not S.manualEv[id]
            computeMatchingGhosts()
        end)
        evChips[id] = { btn = chip, stroke = chS }
    end

    local vTag = Instance.new("TextLabel")
    vTag.Size = UDim2.fromOffset(44, 16)
    vTag.Position = UDim2.fromOffset(14, 30)
    vTag.BackgroundTransparency = 1
    vTag.Font = Enum.Font.GothamBlack
    vTag.TextSize = 9
    vTag.TextXAlignment = Enum.TextXAlignment.Left
    vTag.TextColor3 = Color3.fromRGB(148, 168, 204)
    vTag.Text = "GHOST"
    vTag.ZIndex = 3
    vTag.Parent = rightGlass

    local verdictLbl = Instance.new("TextLabel")
    verdictLbl.Size = UDim2.new(1, -152, 0, 16)
    verdictLbl.Position = UDim2.fromOffset(58, 30)
    verdictLbl.BackgroundTransparency = 1
    verdictLbl.Font = Enum.Font.GothamBold
    verdictLbl.TextSize = 11
    verdictLbl.TextXAlignment = Enum.TextXAlignment.Left
    verdictLbl.TextTruncate = Enum.TextTruncate.AtEnd
    verdictLbl.TextColor3 = Color3.fromRGB(234, 242, 255)
    verdictLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    verdictLbl.TextStrokeTransparency = 0.82
    verdictLbl.Text = "Scanning..."
    verdictLbl.ZIndex = 3
    verdictLbl.Parent = rightGlass

    local vitalsLbl = Instance.new("TextLabel")
    vitalsLbl.Size = UDim2.fromOffset(82, 16)
    vitalsLbl.Position = UDim2.new(1, -94, 0, 30)
    vitalsLbl.BackgroundTransparency = 1
    vitalsLbl.Font = Enum.Font.GothamMedium
    vitalsLbl.TextSize = 9
    vitalsLbl.TextXAlignment = Enum.TextXAlignment.Right
    vitalsLbl.TextColor3 = Color3.fromRGB(168, 186, 214)
    vitalsLbl.Text = "E:100 S:100"
    vitalsLbl.ZIndex = 3
    vitalsLbl.Parent = rightGlass

    -- Collapse Duo -> Single Dynamic Island pill
    miniBtn.MouseButton1Click:Connect(function()
        S.hudCollapsed = not S.hudCollapsed
        rightWrap.Visible = not S.hudCollapsed
        root.Size = UDim2.fromOffset(S.hudCollapsed and LEFT_W or (LEFT_W + 8 + RIGHT_W), H)
        miniBtn.Text = S.hudCollapsed and "+" or "—"
    end)

    -- Drag either capsule to reposition the Duo anywhere
    local dragging, dragStart, startPos = false, nil, nil
    local function beginDrag(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = inp.Position
            startPos = root.Position
        end
    end
    leftGlass.InputBegan:Connect(beginDrag)
    rightGlass.InputBegan:Connect(beginDrag)
    conn(UserInputService.InputChanged:Connect(function(inp)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement and dragStart and startPos then
            local delta = inp.Position - dragStart
            root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
    conn(UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end))

    return {
        card = root,
        halo = halo,
        dot = dot,
        stateLbl = stateLbl,
        roomLbl = roomLbl,
        distLbl = distLbl,
        tempLbl = tempLbl,
        fuseDot = fuseDot,
        proxFill = proxFill,
        chips = evChips,
        vTag = vTag,
        verdictLbl = verdictLbl,
        vitalsLbl = vitalsLbl,
    }
end

local function espEnsureGui()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil, nil end
    if not (S.espGui and S.espGui.Parent == pg) then
        if S.espGui then pcall(function() S.espGui:Destroy() end) end
        local sg = Instance.new("ScreenGui")
        sg.Name = "NSMW_DemonologyESP"
        sg.ResetOnSpawn = false
        sg.IgnoreGuiInset = true
        sg.DisplayOrder = 55
        sg.Parent = pg
        S.espGui = sg
        S.hud = buildTacticalHud(sg)
    end
    if not (S.espHlFolder and S.espHlFolder.Parent == workspace) then
        if S.espHlFolder then pcall(function() S.espHlFolder:Destroy() end) end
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
    if e.text ~= text then e.text = text; e.lbl.Text = text end
    if e.color ~= color then e.color = color; e.lbl.TextColor3 = color end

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
            if ok then e.hl = hl end
        end
        if e.hl then
            if e.hl.Adornee ~= hlTarget then e.hl.Adornee = hlTarget end
            if e.hl.FillColor ~= color then e.hl.FillColor = color; e.hl.OutlineColor = color end
            e.hl.Enabled = true
        end
    elseif e.hl then
        e.hl.Enabled = false
    end
end

local function stepEspAndHud()
    local cfg = S.cfg
    local any = cfg.espGhost or cfg.espRoom or cfg.espEvidence or cfg.espFuse
        or cfg.espCursed or cfg.espItems or cfg.espCoins or cfg.espPlayers or cfg.hudOn
    if not any then
        if S.espGui then espClearAll() end
        return
    end
    local pg, hlFolder = espEnsureGui()
    if not pg then return end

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
        local tag = string.format("GHOST [%s] · %s · %dm",
            tostring(g:GetAttribute("VisualModel") or "?"), curRoom, math.floor(gDist + 0.5))
        if gVis then tag = "! HUNT ! " .. tag end
        espSyncEntry(pg, hlFolder, g, gPart, tag, gVis and COL_HUNT or COL_GHOST, g)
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
            espSyncEntry(pg, hlFolder, rObj, rPart,
                string.format("GHOST ROOM: %s (%s · %dm)", favRoom, tStr, rd), COL_ROOM, nil)
        end
    end

    if cfg.espEvidence then
        local orb = workspace:FindFirstChild("GhostOrb")
        if orb and S.autoEv[5] then
            keep[orb] = true
            espSyncEntry(pg, hlFolder, orb, orb, string.format("Ghost Orb · %dm", math.floor((orb.Position - origin).Magnitude + 0.5)), COL_EVID, nil)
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
                        espSyncEntry(pg, hlFolder, obj, p,
                            string.format("%s · %dm", fInfo.tag, math.floor((p.Position - origin).Magnitude + 0.5)), COL_EVID, nil)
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
            espSyncEntry(pg, hlFolder, fb, fp,
                string.format("FuseBox [%s] · %dm", fbOn and "ON" or "OFF", math.floor((fp.Position - origin).Magnitude + 0.5)), COL_FUSE, fb)
        end
    end

    if cfg.espCursed then
        local cp = workspace:FindFirstChild("CursedPossessionHolder")
        if cp then
            for _, obj in ipairs(cp:GetChildren()) do
                local p = partOf(obj)
                if p then
                    keep[obj] = true
                    espSyncEntry(pg, hlFolder, obj, p,
                        string.format("Cursed: %s · %dm", obj.Name, math.floor((p.Position - origin).Magnitude + 0.5)), COL_CURSED, obj)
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
                    espSyncEntry(pg, hlFolder, obj, p,
                        string.format("Coin · %dm", math.floor((p.Position - origin).Magnitude + 0.5)), COL_COIN, nil)
                elseif (not isCoin) and cfg.espItems then
                    keep[obj] = true
                    espSyncEntry(pg, hlFolder, obj, p,
                        string.format("%s · %dm", nm, math.floor((p.Position - origin).Magnitude + 0.5)), COL_ITEM, nil)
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
                    espSyncEntry(pg, hlFolder, plr.Character, p,
                        string.format("%s (%s · %dm)", plr.DisplayName, rm, math.floor((p.Position - origin).Magnitude + 0.5)), COL_PLAYER, plr.Character)
                end
            end
        end
    end

    for k in pairs(S.espEntries) do
        if not keep[k] or not k.Parent then espDropEntry(k) end
    end

    -- Update iOS Liquid Glass Duo HUD
    local H = S.hud
    if H and H.card then
        if cfg.hudOn then
            local stateCol, stateTxt
            if gVis then
                stateCol, stateTxt = COL_HUNT, "HUNTING"
            elseif gDist < 22 then
                stateCol, stateTxt = COL_WARN, "NEARBY"
            else
                stateCol, stateTxt = COL_SAFE, "SAFE"
            end
            H.halo.BackgroundColor3 = stateCol
            H.dot.BackgroundColor3 = stateCol
            H.stateLbl.Text = stateTxt
            H.stateLbl.TextColor3 = stateCol

            if g then
                local rmTxt = (curRoom ~= "-" and curRoom ~= favRoom) and (favRoom .. " -> " .. curRoom) or favRoom
                H.roomLbl.Text = rmTxt
            else
                H.roomLbl.Text = "Waiting for Job Site..."
            end

            H.distLbl.Text = gDist < 9000 and (tostring(math.floor(gDist + 0.5)) .. "m") or "--"
            H.distLbl.TextColor3 = stateCol

            local prox = gDist < 9000 and math.clamp(1 - (gDist / 45), 0.06, 1) or 0.06
            H.proxFill.Size = UDim2.new(prox, 0, 1, 0)
            H.proxFill.BackgroundColor3 = stateCol

            if S.lowestTemp < 90 then
                H.tempLbl.Text = string.format("%.1f°C", S.lowestTemp)
                H.tempLbl.TextColor3 = S.lowestTemp < 0 and Color3.fromRGB(125, 240, 255) or Color3.fromRGB(196, 212, 238)
            else
                H.tempLbl.Text = "--"
                H.tempLbl.TextColor3 = Color3.fromRGB(148, 166, 196)
            end
            H.fuseDot.BackgroundColor3 = fbOn and COL_SAFE or COL_HUNT

            local energy = math.floor(tonumber(LP:GetAttribute("Energy")) or 0)
            local stam = math.floor(tonumber(LP:GetAttribute("Stamina")) or 0)
            H.vitalsLbl.Text = string.format("E:%d%% · S:%d%%", energy, stam)

            for id = 1, 8 do
                local ch = H.chips[id]
                local isAuto = S.autoEv[id] == true
                local isMan = S.manualEv[id] == true
                if isAuto then
                    ch.btn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
                    ch.btn.BackgroundTransparency = 0.66
                    ch.btn.TextColor3 = Color3.fromRGB(224, 247, 255)
                    ch.stroke.Color = Color3.fromRGB(125, 211, 252)
                    ch.stroke.Transparency = 0.35
                elseif isMan then
                    ch.btn.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
                    ch.btn.BackgroundTransparency = 0.66
                    ch.btn.TextColor3 = Color3.fromRGB(254, 243, 199)
                    ch.stroke.Color = Color3.fromRGB(252, 211, 77)
                    ch.stroke.Transparency = 0.35
                else
                    ch.btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                    ch.btn.BackgroundTransparency = 0.91
                    ch.btn.TextColor3 = Color3.fromRGB(162, 178, 206)
                    ch.stroke.Color = Color3.fromRGB(255, 255, 255)
                    ch.stroke.Transparency = 0.86
                end
            end

            local matches = S.lastMatches
            if #matches == 1 then
                H.vTag.Text = "MATCH"
                H.vTag.TextColor3 = Color3.fromRGB(252, 211, 77)
                H.verdictLbl.Text = string.upper(matches[1])
                H.verdictLbl.TextColor3 = Color3.fromRGB(254, 240, 138)
            elseif #matches > 1 and #matches <= 4 then
                H.vTag.Text = string.format("TOP %d", #matches)
                H.vTag.TextColor3 = Color3.fromRGB(148, 168, 204)
                H.verdictLbl.Text = table.concat(matches, " · ")
                H.verdictLbl.TextColor3 = Color3.fromRGB(234, 242, 255)
            elseif #matches > 4 then
                H.vTag.Text = "GHOST"
                H.vTag.TextColor3 = Color3.fromRGB(148, 168, 204)
                H.verdictLbl.Text = string.format("%d possible", #matches)
                H.verdictLbl.TextColor3 = Color3.fromRGB(196, 212, 238)
            else
                H.vTag.Text = "GHOST"
                H.vTag.TextColor3 = COL_HUNT
                H.verdictLbl.Text = "No match"
                H.verdictLbl.TextColor3 = COL_HUNT
            end
            H.card.Visible = true
        else
            H.card.Visible = false
        end
    end
end

-- ── Visuals, Comfort & Movement ───────────────────────────────────────────────

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness, Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient, GlobalShadows = Lighting.GlobalShadows,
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
        local o = S.fbOrig; S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness; Lighting.ClockTime = o.ClockTime
            Lighting.Ambient = o.Ambient; Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
        end)
    end

    if S.cfg.noFog then
        if not S.fogOrig then S.fogOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart } end
        pcall(function() Lighting.FogEnd = 100000; Lighting.FogStart = 0 end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not S.atmOrig[d] then S.atmOrig[d] = { Density = d.Density, Haze = d.Haze } end
                pcall(function() d.Density = 0; d.Haze = 0 end)
            end
        end
    else
        if S.fogOrig then
            local o = S.fogOrig; S.fogOrig = nil
            pcall(function() Lighting.FogEnd = o.FogEnd; Lighting.FogStart = o.FogStart end)
        end
        for a, o in pairs(S.atmOrig) do
            if a and a.Parent then pcall(function() a.Density = o.Density; a.Haze = o.Haze end) end
        end
        S.atmOrig = {}
    end

    if S.cfg.noBlur then
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("BlurEffect") or d:IsA("DepthOfFieldEffect") then
                if S.blurOrig[d] == nil then S.blurOrig[d] = d.Enabled end
                pcall(function() d.Enabled = false end)
            end
        end
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        local bg = pg and pg:FindFirstChild("Blur")
        if bg and bg:IsA("ScreenGui") then
            if S.blurOrig[bg] == nil then S.blurOrig[bg] = bg.Enabled end
            pcall(function() bg.Enabled = false end)
        end
    else
        for obj, orig in pairs(S.blurOrig) do
            if obj and obj.Parent then pcall(function() obj.Enabled = orig end) end
        end
        S.blurOrig = {}
    end
end

local function applyComfort()
    local function setAttr(name, on, val)
        if on then
            if S.attrOrig[name] == nil then S.attrOrig[name] = LP:GetAttribute(name) end
            pcall(function() LP:SetAttribute(name, val) end)
        elseif S.attrOrig[name] ~= nil then
            local orig = S.attrOrig[name]; S.attrOrig[name] = nil
            pcall(function() LP:SetAttribute(name, orig) end)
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
        pcall(function() LP:SetAttribute("TargetFOV", S.cfg.fovVal) end)
        if cam then pcall(function() cam.FieldOfView = S.cfg.fovVal end) end
    elseif S.fovOrig then
        local o = S.fovOrig; S.fovOrig = nil
        if o.attr ~= nil then pcall(function() LP:SetAttribute("TargetFOV", o.attr) end) end
        if cam then pcall(function() cam.FieldOfView = o.cam end) end
    end
end

local function applyMovement()
    if S.cfg.infStamina then
        local mx = tonumber(LP:GetAttribute("MaxStamina")) or 100
        if (tonumber(LP:GetAttribute("Stamina")) or 0) < mx then
            pcall(function() LP:SetAttribute("Stamina", mx) end)
        end
    end
    local c = LP.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if S.cfg.speedOn then
        if S.speedOrig == nil then S.speedOrig = hum.WalkSpeed end
        if math.abs(hum.WalkSpeed - S.cfg.speedVal) > 0.2 then
            pcall(function() hum.WalkSpeed = S.cfg.speedVal end)
        end
    elseif S.speedOrig ~= nil then
        local o = S.speedOrig; S.speedOrig = nil
        pcall(function() hum.WalkSpeed = o end)
    end
end

-- ── Config Persistence ────────────────────────────────────────────────────────

local CFG_FILE = "nsmw_demonology.json"
local syncUiFromCfg

local function saveConfig()
    if type(writefile) ~= "function" then return false, "writefile unavailable" end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(S.cfg) end)
    if not ok then return false, "encode failed" end
    local okW, err = pcall(writefile, CFG_FILE, encoded)
    if not okW then return false, tostring(err) end
    return true, "saved"
end

local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false, "readfile unavailable" end
    if not isfile(CFG_FILE) then return false, "no saved config" end
    local okR, raw = pcall(readfile, CFG_FILE)
    if not okR or type(raw) ~= "string" then return false, "read failed" end
    local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not okD or type(data) ~= "table" then return false, "invalid json" end
    for k, v in pairs(data) do
        if S.cfg[k] ~= nil and type(S.cfg[k]) == type(v) then S.cfg[k] = v end
    end
    syncTracer()
    applyLighting()
    applyComfort()
    applyFov()
    applyMovement()
    if syncUiFromCfg then syncUiFromCfg() end
    return true, "loaded"
end

-- ── UI Bootstrap (NSMW Shell + Depthso ImGui) ─────────────────────────────────

local ImGui = G.ImGui
if type(ImGui) ~= "table" then
    local okI, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua")
    end)
    if okI and type(body) == "string" then
        local fn = loadstring(body, "=imgui")
        if fn then
            local okM, mod = pcall(fn)
            if okM and type(mod) == "table" then ImGui = mod end
        end
    end
end

local UI = G.NSMW_UI
if type(UI) ~= "table" then
    local okU, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okU and type(body) == "string" then
        local fn = loadstring(body, "=nsmw-ui")
        if fn then
            local okM, mod = pcall(fn)
            if okM and type(mod) == "table" then UI = mod end
        end
    end
end

local Window = nil
local setIntel1, setIntel2, setEvAuto, setEvMatches, setLogLbl, setWikiLive

if type(ImGui) == "table" and type(UI) == "table" then
    G.ImGui = ImGui
    G.NSMW_UI = UI
    pcall(function()
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if pg and ImGui.ScreenGui and ImGui.ScreenGui.Parent ~= pg then
            ImGui.ScreenGui.Parent = pg
        end
    end)

    local Layout
    Window, Layout = UI.window(ImGui, {
        game = "Demonology",
        width = 650,
        height = 555,
    })
    S.window = Window

    local T = {
        Intel   = Window:CreateTab({ Name = "Ghost Intel" }),
        Wiki    = Window:CreateTab({ Name = "Wiki" }),
        Esp     = Window:CreateTab({ Name = "ESP & HUD" }),
        Visuals = Window:CreateTab({ Name = "Visuals" }),
        Move    = Window:CreateTab({ Name = "Move & TP" }),
        Util    = Window:CreateTab({ Name = "Utility" }),
        About   = Window:CreateTab({ Name = "About" }),
    }

    local BUILDING = true
    local function sec(tab, title, open)
        return tab:CollapsingHeader({ Title = title, Open = open ~= false })
    end
    local function lbl(parent, text)
        local inst
        local w = parent:Label({ Text = tostring(text or ""), NewInstanceCallback = function(x) inst = x end })
        return w, function(t) pcall(function() (inst or w).Text = tostring(t) end) end
    end
    local function chk(parent, key, cfg)
        local cb = cfg.Callback
        cfg.Callback = function(_, v) if not BUILDING and cb then cb(v and true or false) end end
        local w = parent:Checkbox(cfg)
        if key then S.uiChk[key] = w end
        return w
    end
    local function sld(parent, cfg)
        local cb = cfg.Callback
        cfg.Callback = function(_, v) if not BUILDING and cb then cb(v) end end
        return parent:Slider(cfg)
    end
    local function btn(parent, cfg)
        return parent:Button(cfg)
    end

    syncUiFromCfg = function()
        BUILDING = true
        for k, w in pairs(S.uiChk) do
            if S.cfg[k] ~= nil then
                pcall(function() if type(w.SetValue) == "function" then w:SetValue(S.cfg[k]) end end)
            end
        end
        BUILDING = false
    end

    -- Tab 1: Ghost Intel & Evidence Predictor
    local function buildIntelTab()
        local tab = T.Intel
        tab:Separator({ Text = "NSMW  |  Demonology · Ghost Detector & Evidence" })

        local s1 = sec(tab, "Live Ghost Telemetry", true)
        _, setIntel1 = lbl(s1, "scanning ghost...")
        _, setIntel2 = lbl(s1, "-")

        local s2 = sec(tab, "Auto Evidence + Ghost Predictor (" .. tostring(#S.ghostDb) .. " types)", true)
        _, setEvAuto = lbl(s2, "Auto-detected: none yet")
        _, setEvMatches = lbl(s2, "Possible ghosts: all")

        local evChks = {}
        for id = 1, 8 do
            local nm = S.evNameById[id] or ("Evidence " .. tostring(id))
            evChks[id] = chk(s2, nil, {
                Label = nm, Value = false,
                Callback = function(v) S.manualEv[id] = v and true or nil end,
            })
        end
        btn(s2, {
            Text = "Reset Evidence",
            Callback = function()
                S.manualEv = {}; S.autoEv = {}
                BUILDING = true
                for _, w in pairs(evChks) do
                    pcall(function() if type(w.SetValue) == "function" then w:SetValue(false) end end)
                end
                BUILDING = false
                logEvent("Evidence reset")
            end,
        })

        local s3 = sec(tab, "Activity Feed", true)
        _, setLogLbl = lbl(s3, "no events yet")
    end

    -- Tab 2: ESP & HUD
    local function buildEspTab()
        local tab = T.Esp
        tab:Separator({ Text = "NSMW  |  Top Ghost Detector HUD & ESP" })

        local s0 = sec(tab, "Top Ghost Detector HUD", true)
        chk(s0, "hudOn", { Label = "Show Top Ghost Detector Card (status, room, speed, evidence)", Value = S.cfg.hudOn, Callback = function(v) S.cfg.hudOn = v end })

        local s1 = sec(tab, "ESP Overlays", true)
        chk(s1, "espGhost", { Label = "Ghost ESP (model, room, distance, highlight)", Value = S.cfg.espGhost, Callback = function(v) S.cfg.espGhost = v end })
        chk(s1, "espTracer", { Label = "Ghost Tracer Line (screen line to Ghost)", Value = S.cfg.espTracer, Callback = function(v) S.cfg.espTracer = v; syncTracer() end })
        chk(s1, "espRoom", { Label = "Ghost Favorite Room Marker + Temperature", Value = S.cfg.espRoom, Callback = function(v) S.cfg.espRoom = v end })
        chk(s1, "espEvidence", { Label = "Evidence ESP (Ghost Orb, Handprints, Glass, Scratch)", Value = S.cfg.espEvidence, Callback = function(v) S.cfg.espEvidence = v end })
        chk(s1, "espFuse", { Label = "FuseBox ESP (ON/OFF status)", Value = S.cfg.espFuse, Callback = function(v) S.cfg.espFuse = v end })
        chk(s1, "espCursed", { Label = "Cursed Possessions ESP", Value = S.cfg.espCursed, Callback = function(v) S.cfg.espCursed = v end })
        chk(s1, "espCoins", { Label = "Fortune Coins ESP", Value = S.cfg.espCoins, Callback = function(v) S.cfg.espCoins = v end })
        chk(s1, "espItems", { Label = "Equipment / Items ESP", Value = S.cfg.espItems, Callback = function(v) S.cfg.espItems = v end })
        chk(s1, "espPlayers", { Label = "Teammate ESP (name + room)", Value = S.cfg.espPlayers, Callback = function(v) S.cfg.espPlayers = v end })
    end

    -- Tab 3: Visuals & Comfort
    local function buildVisualsTab()
        local tab = T.Visuals
        tab:Separator({ Text = "NSMW  |  Night Vision, Flashlight & Comfort" })

        local s1 = sec(tab, "Lighting & Night Vision", true)
        chk(s1, "fullbright", { Label = "Fullbright / Night Vision", Value = S.cfg.fullbright, Callback = function(v) S.cfg.fullbright = v; applyLighting() end })
        sld(s1, { Label = "Brightness", Value = S.cfg.fbLevel, MinValue = 1.5, MaxValue = 3.5, Format = "%.1f", Callback = function(v)
            S.cfg.fbLevel = v; if S.cfg.fullbright then applyLighting() end
        end })
        chk(s1, "noFog", { Label = "No Fog (clear Atmosphere & FogEnd)", Value = S.cfg.noFog, Callback = function(v) S.cfg.noFog = v; applyLighting() end })
        chk(s1, "noBlur", { Label = "No Blur (disable screen blur)", Value = S.cfg.noBlur, Callback = function(v) S.cfg.noBlur = v; applyLighting() end })

        local s2 = sec(tab, "Comfort & Camera", true)
        chk(s2, "noShake", { Label = "Disable Camera Shake", Value = S.cfg.noShake, Callback = function(v) S.cfg.noShake = v; applyComfort() end })
        chk(s2, "noBob", { Label = "Disable View Bobbing", Value = S.cfg.noBob, Callback = function(v) S.cfg.noBob = v; applyComfort() end })
        chk(s2, "noJumpscare", { Label = "Disable Jumpscares", Value = S.cfg.noJumpscare, Callback = function(v) S.cfg.noJumpscare = v; applyComfort() end })
        chk(s2, "fovOn", { Label = "Override FOV", Value = S.cfg.fovOn, Callback = function(v) S.cfg.fovOn = v; applyFov() end })
        sld(s2, { Label = "FOV", Value = S.cfg.fovVal, MinValue = 60, MaxValue = 120, Format = "%.0f", Callback = function(v)
            S.cfg.fovVal = math.floor(v + 0.5); if S.cfg.fovOn then applyFov() end
        end })

        local s3 = sec(tab, "Flashlight Color", false)
        local flRow = s3:Row()
        for _, f in ipairs({
            { name = "White",  v = "1, 1, 1" },
            { name = "Warm",   v = "1, 0.85, 0.6" },
            { name = "Cyan",   v = "0.4, 0.9, 1" },
            { name = "Red",    v = "1, 0.25, 0.25" },
            { name = "UV",     v = "0.7, 0.3, 1" },
        }) do
            btn(flRow, { Text = f.name, Callback = function()
                if S.flashOrig == nil then S.flashOrig = LP:GetAttribute("FlashlightColor") end
                pcall(function() LP:SetAttribute("FlashlightColor", f.v) end)
            end })
        end
    end

    -- Tab 4: Movement & Teleports
    local function buildMoveTab()
        local tab = T.Move
        tab:Separator({ Text = "NSMW  |  Stamina, Speed & Quick Teleports" })
        local _, setMStatus = lbl(tab, "ready")

        local s1 = sec(tab, "Movement", true)
        chk(s1, "infStamina", { Label = "Infinite Stamina", Value = S.cfg.infStamina, Callback = function(v) S.cfg.infStamina = v; applyMovement() end })
        chk(s1, "speedOn", { Label = "Custom WalkSpeed", Value = S.cfg.speedOn, Callback = function(v) S.cfg.speedOn = v; applyMovement() end })
        sld(s1, { Label = "WalkSpeed (default 10)", Value = S.cfg.speedVal, MinValue = 10, MaxValue = 30, Format = "%.0f", Callback = function(v)
            S.cfg.speedVal = math.floor(v + 0.5); if S.cfg.speedOn then applyMovement() end
        end })

        local s2 = sec(tab, "Quick Teleports", true)
        local row1 = s2:Row()
        btn(row1, { Text = "Base Camp (Safe)", Callback = function() local _, m = tpBaseCamp(); setMStatus(m) end })
        btn(row1, { Text = "Ghost Room", Callback = function() local _, m = tpGhostRoom(); setMStatus(m) end })
        local row2 = s2:Row()
        btn(row2, { Text = "FuseBox", Callback = function() local _, m = tpFuseBox(); setMStatus(m) end })
        btn(row2, { Text = "Cursed Item", Callback = function() local _, m = tpCursed(); setMStatus(m) end })
    end

    -- Tab 5: Utility
    local function buildUtilTab()
        local tab = T.Util
        tab:Separator({ Text = "NSMW  |  Quick Actions & Config" })
        local _, setUStatus = lbl(tab, "ready")

        local s1 = sec(tab, "Quick Investigation Actions", true)
        chk(s1, "autoSpiritBox", { Label = "Auto Ask Spirit Box (every 2.15s while holding, auto-stops on reply)", Value = S.cfg.autoSpiritBox, Callback = function(v)
            S.cfg.autoSpiritBox = v
            setUStatus(v and "Auto Spirit Box ON (hold Spirit Box)" or "Auto Spirit Box OFF")
        end })
        local row1 = s1:Row()
        btn(row1, { Text = "Toggle FuseBox", Callback = function()
            local ev = ReplicatedStorage:FindFirstChild("Events")
            local rem = ev and ev:FindFirstChild("ToggleFuseBox")
            if rem then pcall(function() rem:FireServer() end); setUStatus("toggled fusebox") else setUStatus("remote missing") end
        end })
        btn(row1, { Text = "Return to Lobby", Callback = function()
            local ev = ReplicatedStorage:FindFirstChild("Events")
            local rem = ev and ev:FindFirstChild("RequestReturnToLobby")
            if rem then pcall(function() rem:FireServer() end); setUStatus("returning to lobby") else setUStatus("remote missing") end
        end })
        chk(s1, "antiAfk", { Label = "Anti-AFK (prevent idle kick)", Value = S.cfg.antiAfk, Callback = function(v) S.cfg.antiAfk = v end })

        local s2 = sec(tab, "Config (nsmw_demonology.json)", true)
        local cRow = s2:Row()
        btn(cRow, { Text = "Save Config", Callback = function() local _, m = saveConfig(); setUStatus("config: " .. m) end })
        btn(cRow, { Text = "Load Config", Callback = function() local _, m = loadConfig(); setUStatus("config: " .. m) end })
        btn(cRow, { Text = "Unload Hub", Callback = function() if S.unload then S.unload() end end })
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
        local evStr = #evs > 0 and table.concat(evs, " · ") or "?"
        local tip = GHOST_WIKI[gName] or "No notes."
        return string.format("[%s] (%s)\n  %s", gName, evStr, tip)
    end

    -- Tab: Wiki (Live Candidates + Searchable 27-Ghost Compendium)
    local function buildWikiTab()
        local tab = T.Wiki
        tab:Separator({ Text = "NSMW  |  Demonology Ghost Wiki (27 Ghosts · Hard/Nightmare Guide)" })

        local s1 = sec(tab, "Active Candidates (Auto-Filtered by Evidence)", true)
        _, setWikiLive = lbl(s1, "Gather 1-2 evidences to narrow down candidate traits...")

        local s2 = sec(tab, "Search Wiki (Name or Trait: salt, light, speed, photo, candle...)", true)
        local _, setSearchRes = lbl(s2, "Type a ghost name or trait keyword (e.g. salt, light, speed, photo)...")
        local function runSearch(q)
            q = tostring(q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            local lines = {}
            for _, g in ipairs(S.ghostDb) do
                local entry = formatGhostEntry(g.name)
                if q == "" or entry:lower():find(q, 1, true) then
                    lines[#lines + 1] = entry
                    if #lines >= 8 then break end
                end
            end
            if #lines == 0 then
                setSearchRes("No ghosts matching: " .. q)
            else
                setSearchRes(table.concat(lines, "\n\n"))
            end
        end
        s2:InputText({ Label = "Search", PlaceHolder = "demon / salt / light / speed / photo...", Value = "", Callback = function(_, v) runSearch(v) end })
        local qRow = s2:Row()
        for _, kw in ipairs({ "salt", "light", "speed", "photo", "candle" }) do
            btn(qRow, { Text = kw, Callback = function() runSearch(kw) end })
        end
        runSearch("")
    end

    buildIntelTab()
    buildWikiTab()
    buildEspTab()
    buildVisualsTab()
    buildMoveTab()
    buildUtilTab()

    UI.about(T.About, {
        game = "Demonology",
        tagline = "Sleek top Ghost Detector HUD, auto evidence predictor, ESP, night vision, movement & teleports.",
        build = "NSMW hub · demonology v2.0",
        what = {
            "Top Ghost Detector HUD: SAFE/NEARBY/HUNTING badge, ghost model/age/speed, favorite & current room, lowest temp, fusebox, energy/stamina, and live ghost match.",
            "Auto Evidence: Freezing, Ghost Orb, Handprints, Laser Projector, Wither (ObjectWithered hook), EMF 5, Spirit Book + 27-ghost filter.",
            "ESP: Ghost + Tracer, Ghost Room, Evidence (Orb/Handprints/Glass/Scratch), FuseBox, Cursed Possessions, Fortune Coins, Items, Teammates.",
            "Move & Visuals: Infinite Stamina, WalkSpeed, Quick Teleports (Base Camp/Ghost Room/FuseBox/Cursed), Night Vision, Anti-Shake/Jumpscare, Flashlight Colors.",
        },
        notes = {
            "Press Ctrl+U anytime to show or hide the menu while keeping the top Ghost Detector HUD visible.",
        },
        controls = "Ctrl+U  show / hide window",
    })

    UI.tabs(Window, {
        { name = "Ghost Intel", tab = T.Intel },
        { name = "Wiki",        tab = T.Wiki },
        { name = "ESP & HUD",   tab = T.Esp },
        { name = "Visuals",     tab = T.Visuals },
        { name = "Move & TP",   tab = T.Move },
        { name = "Utility",     tab = T.Util },
        { name = "About",       tab = T.About },
    }, Layout)

    BUILDING = false
    pcall(function()
        Window:SetOpen(true, true)
        Window:SetVisible(true)
    end)
end

-- ── Loops & Lifecycle ─────────────────────────────────────────────────────────

conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed or UserInputService:GetFocusedTextBox() then return end
    local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    if ctrl and input.KeyCode == Enum.KeyCode.U and Window then
        S.windowVisible = not S.windowVisible
        pcall(function()
            if S.windowVisible and not Window.Open then Window:SetOpen(true) end
            Window:SetVisible(S.windowVisible)
        end)
    end
end))

conn(LP.Idled:Connect(function()
    if not S.cfg.antiAfk then return end
    local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
    if ok and vu then
        pcall(function() vu:CaptureController(); vu:ClickButton2(Vector2.new()) end)
    end
end))

loop(function()
    while alive() do
        pcall(stepEspAndHud)
        if S.cfg.infStamina or S.cfg.speedOn then pcall(applyMovement) end
        task.wait(0.10)
    end
end)

local SPIRIT_CATS = { "Location", "Aggression", "Age" }

local function stepAutoSpiritBox()
    if not S.cfg.autoSpiritBox or S.autoEv[2] then return end
    local now = os.clock()
    if (now - S.lastSpiritAskAt) < 2.15 then return end
    local char = LP.Character
    if not char then return end
    local sb = nil
    for _, m in ipairs(char:GetChildren()) do
        if m:GetAttribute("ItemName") == "Spirit Box" then sb = m; break end
    end
    if not sb then return end
    local evs = ReplicatedStorage:FindFirstChild("Events")
    if not evs then return end
    if sb:GetAttribute("Enabled") ~= true then
        local tog = evs:FindFirstChild("ToggleItemState")
        if tog then pcall(function() tog:FireServer(sb) end) end
    end
    local ask = evs:FindFirstChild("AskSpiritBoxFromUI")
    if ask then
        S.lastSpiritAskAt = now
        S.spiritAskIdx = (S.spiritAskIdx % #SPIRIT_CATS) + 1
        local cat = SPIRIT_CATS[S.spiritAskIdx]
        pcall(function() ask:FireServer(cat, 1) end)
    end
end

loop(function()
    while alive() do
        pcall(scanEvidence)
        if S.cfg.autoSpiritBox then pcall(stepAutoSpiritBox) end
        local matches = computeMatchingGhosts()
        local g = getGhost()
        if setIntel1 then
            if g then
                setIntel1(string.format(
                    "FavoriteRoom: %s   |   CurrentRoom: %s   |   Dist: %s   |   Speed: %.1f",
                    tostring(g:GetAttribute("FavoriteRoom") or "-"),
                    tostring(g:GetAttribute("CurrentRoom") or "-"),
                    S.ghostDist < 9000 and (tostring(math.floor(S.ghostDist + 0.5)) .. "m") or "-",
                    S.ghostSpeed
                ))
                setIntel2(string.format(
                    "Model: %s   ·   %s, Age %s   ·   Photo: %s   ·   LowTemp: %.1f°C (%s)",
                    tostring(g:GetAttribute("VisualModel") or "?"),
                    tostring(g:GetAttribute("Gender") or "?"),
                    tostring(g:GetAttribute("Age") or "?"),
                    g:GetAttribute("PhotoRewardAvailable") and "ready" or "taken",
                    S.lowestTemp < 90 and S.lowestTemp or 0,
                    S.lowestRoom
                ))
            else
                setIntel1("Waiting for Job Site / Ghost model...")
                setIntel2("-")
            end
        end
        if setEvAuto then
            local autoNames = {}
            for id = 1, 8 do
                if S.autoEv[id] then autoNames[#autoNames + 1] = S.evNameById[id] end
            end
            setEvAuto("Auto-detected: " .. (#autoNames > 0 and table.concat(autoNames, ", ") or "none yet"))
        end
        if setEvMatches then
            if #matches == 0 then
                setEvMatches("Possible ghosts (0): check your evidence")
            elseif #matches <= 8 then
                setEvMatches(string.format("Possible ghosts (%d): %s", #matches, table.concat(matches, ", ")))
            else
                setEvMatches(string.format("Possible ghosts (%d): %s, +%d more",
                    #matches, table.concat({ matches[1], matches[2], matches[3], matches[4], matches[5] }, ", "), #matches - 5))
            end
        end
        if setWikiLive then
            if #matches == 0 then
                local hint = (S.autoEv[5] or S.manualEv[5])
                    and "0 matches! NOTE: Doppelganger can fake Ghost Orb — try unchecking Orb!"
                    or "0 matches — double-check your manual evidence."
                setWikiLive(hint)
            elseif #matches <= 6 then
                local blocks = {}
                for _, gName in ipairs(matches) do
                    local evs = {}
                    for _, gObj in ipairs(S.ghostDb) do
                        if gObj.name == gName then
                            for _, eid in ipairs(gObj.evidence) do
                                evs[#evs + 1] = S.evNameById[eid] or tostring(eid)
                            end
                            break
                        end
                    end
                    blocks[#blocks + 1] = string.format("[%s] (%s)\n  %s", gName, table.concat(evs, " · "), GHOST_WIKI[gName] or "-")
                end
                setWikiLive(table.concat(blocks, "\n\n"))
            else
                setWikiLive(string.format("%d candidates remaining — gather 1-2 more evidences (or search below).", #matches))
            end
        end
        if setLogLbl then
            setLogLbl(#S.eventsLog > 0 and table.concat(S.eventsLog, "\n") or "no events yet")
        end
        if S.cfg.fullbright or S.cfg.noFog or S.cfg.noBlur then pcall(applyLighting) end
        if S.cfg.fovOn then pcall(applyFov) end
        task.wait(0.55)
    end
end)

S.unload = function()
    if S.dead then return end
    S.dead = true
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
    pcall(function() S.cfg.fovOn = false; applyFov() end)
    if S.flashOrig ~= nil then
        pcall(function() LP:SetAttribute("FlashlightColor", S.flashOrig) end)
        S.flashOrig = nil
    end
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    if Window and Window.Remove then pcall(function() Window:Remove() end) end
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
say("hub ready v2.2 (" .. tostring(#S.ghostDb) .. " ghosts, generation " .. tostring(MYGEN) .. ")")
return { version = S.version, unload = S.unload }
