-- NSMW · Universal (LARP & Cosmetics Suite)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")
local ChatService = game:GetService("Chat")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW UNIVERSAL: no LocalPlayer"
end

local G = getgenv()
if G.NSMW_UNIVERSAL and type(G.NSMW_UNIVERSAL.unload) == "function" then
    pcall(G.NSMW_UNIVERSAL.unload)
end

local S = {
    version = "universal-2.0",
    gen = ((G.NSMW_UNIVERSAL and G.NSMW_UNIVERSAL.gen) or 0) + 1,
    dead = false,
    conns = {},
    windowVisible = true,
    uiChk = {},
    cfg = {
        korblox = false,
        headless = false,
        faceId = "",
        shirtId = "",
        pantsId = "",
        scaleH = 1.0,
        scaleW = 1.0,
        scaleHead = 1.0,
        accOffY = 0.0,
        accOffZ = 0.0,
        accScale = 1.0,
        tagOn = false,
        tagText = "[VIP]",
        tagColorIdx = 1,
        verified = false,
        dispName = "",
        auraOn = false,
        auraColorIdx = 1,
        trailOn = false,
        animPack = "Default",
        animSpeed = 1.0,
        poseFreeze = false,
        poseFrac = 0.5,
        freecam = false,
        freecamSpeed = 48,
        orbitCam = false,
        orbitSpeed = 0.65,
        orbitDist = 11,
        shader = "Default",
        fovOn = false,
        fovVal = 70,
        fullbright = false,
        noFog = false,
        clockOn = false,
        clockVal = 14,
        cleanShot = false,
        antiAfk = true,
    },
    origDesc = nil,
    addedAccs = {},
    addedAccIds = {},
    accBase = {},
    korbloxOrig = nil,
    headlessOrig = nil,
    faceOrig = nil,
    shirtOrig = nil,
    pantsOrig = nil,
    skinOrig = nil,
    origDispName = nil,
    origStats = {},
    origAnimIds = nil,
    animTrack = nil,
    frozenTracks = {},
    tagGui = nil,
    auraObjs = {},
    trailObjs = {},
    shaderObjs = {},
    fbOrig = nil,
    fogOrig = nil,
    atmOrig = {},
    clockOrig = nil,
    fovOrig = nil,
    hiddenGuis = {},
    fcConn = nil,
    fcYaw = 0,
    fcPitch = 0,
    fcPos = Vector3.new(),
    fcOrigType = nil,
    orbitConn = nil,
    orbitAngle = 0,
    orbitOrigType = nil,
}
G.NSMW_UNIVERSAL = S
local myGen = S.gen

local function say(msg, kind)
    local out = "[nsmw/universal] " .. tostring(msg)
    if kind == "warn" then
        warn(out)
    else
        print(out)
    end
end

local function alive()
    return not S.dead and S.gen == myGen
end

local function conn(c)
    S.conns[#S.conns + 1] = c
    return c
end

local function char()
    return LP.Character
end
local function humOf(c)
    return c and c:FindFirstChildOfClass("Humanoid") or nil
end
local function rootOf(c)
    return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil
end

-- ── Presets ───────────────────────────────────────────────────────────────────

local colorPalette = {
    { name = "Gold", c = Color3.fromRGB(255, 210, 70) },
    { name = "Crimson", c = Color3.fromRGB(255, 75, 85) },
    { name = "Cyan", c = Color3.fromRGB(80, 225, 255) },
    { name = "Purple", c = Color3.fromRGB(190, 115, 255) },
    { name = "Emerald", c = Color3.fromRGB(90, 240, 145) },
    { name = "White", c = Color3.fromRGB(245, 245, 250) },
    { name = "Rainbow", c = nil },
}

local function currentColor(idx)
    local item = colorPalette[idx] or colorPalette[1]
    if item.c then
        return item.c
    end
    return Color3.fromHSV((os.clock() * 0.25) % 1, 0.85, 1)
end

local accPresets = {
    { name = "Dominus Empyreus", id = 21070012 },
    { name = "Dominus Frigidus", id = 48545806 },
    { name = "Dominus Aureus", id = 138932314 },
    { name = "Domino Crown", id = 1031429 },
    { name = "Valkyrie Helm", id = 1365767 },
    { name = "Violet Valkyrie", id = 1402432199 },
    { name = "Ice Valkyrie", id = 4390891467 },
    { name = "Blackvalk", id = 124730194 },
    { name = "Sparkle Fedora", id = 1285307 },
    { name = "Bluesteel Fedora", id = 98346834 },
    { name = "Clockwork Shades", id = 11748356 },
    { name = "Fiery Horns", id = 215718515 },
}

local facePresets = {
    { name = "Super Happy", id = "494290547" },
    { name = "Playful Vamp", id = "2409281591" },
    { name = "Stitchface", id = "8329438" },
    { name = "Prankster", id = "20052028" },
    { name = "Beast Mode", id = "127959433" },
    { name = "Yum!", id = "26018945" },
}

local skinPresets = {
    { name = "Light", c = Color3.fromRGB(245, 205, 175) },
    { name = "Warm", c = Color3.fromRGB(224, 172, 130) },
    { name = "Tan", c = Color3.fromRGB(185, 130, 90) },
    { name = "Dark", c = Color3.fromRGB(110, 72, 48) },
    { name = "Pale", c = Color3.fromRGB(240, 238, 245) },
    { name = "Obsidian", c = Color3.fromRGB(32, 34, 42) },
}

local animPacks = {
    { name = "Default", idle = nil },
    {
        name = "Toy",
        idle = "782841498",
        walk = "782843345",
        run = "782842708",
        jump = "782847020",
        fall = "782846423",
    },
    {
        name = "Ninja",
        idle = "656117400",
        walk = "656121766",
        run = "656118852",
        jump = "656117878",
        fall = "656115606",
    },
    {
        name = "Robot",
        idle = "616088211",
        walk = "616095330",
        run = "616091570",
        jump = "616090535",
        fall = "616087089",
    },
    {
        name = "Zombie",
        idle = "616158929",
        walk = "616168032",
        run = "616163682",
        jump = "616161997",
        fall = "616157476",
    },
    {
        name = "Vampire",
        idle = "1083445855",
        walk = "1083473930",
        run = "1083462077",
        jump = "1083455352",
        fall = "1083443587",
    },
    {
        name = "Levitation",
        idle = "616006778",
        walk = "616013216",
        run = "616010382",
        jump = "616008936",
        fall = "616005863",
    },
    {
        name = "Mage",
        idle = "707742142",
        walk = "707897309",
        run = "707861613",
        jump = "707853694",
        fall = "707829716",
    },
    {
        name = "Stylish",
        idle = "616136790",
        walk = "616146177",
        run = "616140816",
        jump = "616139451",
        fall = "616134815",
    },
    {
        name = "Superhero",
        idle = "616111295",
        walk = "616122287",
        run = "616117076",
        jump = "616115533",
        fall = "616108001",
    },
    {
        name = "Cartoon",
        idle = "742637544",
        walk = "742640026",
        run = "742638842",
        jump = "742637942",
        fall = "742637151",
    },
    {
        name = "Bubbly",
        idle = "910004836",
        walk = "910034870",
        run = "910025107",
        jump = "910016857",
        fall = "910001910",
    },
}

local shaderPresets = {
    Default = nil,
    Warm = {
        tint = Color3.fromRGB(255, 236, 212),
        sat = 0.18,
        contrast = 0.12,
        bright = 0.03,
        bloom = 0.35,
        bloomSize = 22,
        sun = 0.12,
    },
    Cyber = {
        tint = Color3.fromRGB(215, 228, 255),
        sat = 0.35,
        contrast = 0.22,
        bright = -0.02,
        bloom = 0.65,
        bloomSize = 28,
        sun = 0.0,
    },
    Moody = {
        tint = Color3.fromRGB(195, 205, 225),
        sat = -0.22,
        contrast = 0.28,
        bright = -0.08,
        bloom = 0.25,
        bloomSize = 18,
        sun = 0.05,
    },
    Vibrant = {
        tint = Color3.fromRGB(255, 250, 245),
        sat = 0.42,
        contrast = 0.16,
        bright = 0.04,
        bloom = 0.45,
        bloomSize = 24,
        sun = 0.16,
    },
    Vintage = {
        tint = Color3.fromRGB(248, 232, 198),
        sat = -0.35,
        contrast = 0.10,
        bright = 0.0,
        bloom = 0.20,
        bloomSize = 16,
        sun = 0.08,
    },
}

-- ── Avatar Cosmetics ──────────────────────────────────────────────────────────

local function applyKorblox(on)
    local c = char()
    if not c then
        return
    end
    if on then
        local rUpper = c:FindFirstChild("RightUpperLeg")
        local rLower = c:FindFirstChild("RightLowerLeg")
        local rFoot = c:FindFirstChild("RightFoot")
        local rLeg = c:FindFirstChild("Right Leg")
        if rUpper and rUpper:IsA("MeshPart") then
            if not S.korbloxOrig then
                S.korbloxOrig = {
                    r15 = true,
                    meshId = rUpper.MeshId,
                    texId = rUpper.TextureID,
                    lowerT = rLower and rLower.Transparency or 0,
                    footT = rFoot and rFoot.Transparency or 0,
                }
            end
            pcall(function()
                rUpper.MeshId = "rbxassetid://101851696"
                rUpper.TextureID = "rbxassetid://101851254"
                if rLower then
                    rLower.Transparency = 1
                end
                if rFoot then
                    rFoot.Transparency = 1
                end
            end)
        elseif rLeg and rLeg:IsA("BasePart") then
            if not S.korbloxOrig then
                S.korbloxOrig = { r15 = false, transp = rLeg.Transparency }
            end
            if not rLeg:FindFirstChild("NSMW_Korblox") then
                local sm = Instance.new("SpecialMesh")
                sm.Name = "NSMW_Korblox"
                sm.MeshId = "rbxassetid://101851696"
                sm.TextureId = "rbxassetid://101851254"
                sm.Parent = rLeg
            end
        end
    elseif S.korbloxOrig then
        local o = S.korbloxOrig
        S.korbloxOrig = nil
        if o.r15 then
            local rUpper = c:FindFirstChild("RightUpperLeg")
            local rLower = c:FindFirstChild("RightLowerLeg")
            local rFoot = c:FindFirstChild("RightFoot")
            pcall(function()
                if rUpper and rUpper:IsA("MeshPart") then
                    rUpper.MeshId = o.meshId
                    rUpper.TextureID = o.texId
                end
                if rLower then
                    rLower.Transparency = o.lowerT
                end
                if rFoot then
                    rFoot.Transparency = o.footT
                end
            end)
        else
            local rLeg = c:FindFirstChild("Right Leg")
            if rLeg then
                local sm = rLeg:FindFirstChild("NSMW_Korblox")
                if sm then
                    pcall(function()
                        sm:Destroy()
                    end)
                end
                pcall(function()
                    rLeg.Transparency = o.transp
                end)
            end
        end
    end
end

local function applyHeadless(on)
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not (head and head:IsA("BasePart")) then
        return
    end
    if on then
        if not S.headlessOrig then
            local faces = {}
            for _, d in ipairs(head:GetChildren()) do
                if d:IsA("Decal") then
                    faces[d] = d.Transparency
                end
            end
            S.headlessOrig = { transp = head.Transparency, faces = faces }
        end
        pcall(function()
            head.Transparency = 1
            for _, d in ipairs(head:GetChildren()) do
                if d:IsA("Decal") then
                    d.Transparency = 1
                end
            end
        end)
    elseif S.headlessOrig then
        local o = S.headlessOrig
        S.headlessOrig = nil
        pcall(function()
            head.Transparency = o.transp
            for d, t in pairs(o.faces) do
                if d and d.Parent then
                    d.Transparency = t
                end
            end
        end)
    end
end

local function applyFace(idText)
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not head then
        return false, "no head"
    end
    local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
    local digits = tostring(idText or ""):match("%d+")
    if not digits then
        if S.faceOrig ~= nil and face then
            pcall(function()
                face.Texture = S.faceOrig
            end)
            S.faceOrig = nil
        end
        S.cfg.faceId = ""
        return true, "face restored"
    end
    if not face then
        face = Instance.new("Decal")
        face.Name = "face"
        face.Face = Enum.NormalId.Front
        face.Parent = head
    end
    if S.faceOrig == nil then
        S.faceOrig = face.Texture
    end
    S.cfg.faceId = digits
    pcall(function()
        face.Texture = "rbxthumb://type=Asset&id=" .. digits .. "&w=420&h=420"
    end)
    return true, "face set: " .. digits
end

local function applyClothing(kind, idText)
    local c = char()
    if not c then
        return false, "no character"
    end
    local isShirt = (kind == "Shirt")
    local digits = tostring(idText or ""):match("%d+")
    local obj = c:FindFirstChildOfClass(kind)
    local origKey = isShirt and "shirtOrig" or "pantsOrig"
    local cfgKey = isShirt and "shirtId" or "pantsId"
    local prop = isShirt and "ShirtTemplate" or "PantsTemplate"

    if not digits then
        if S[origKey] ~= nil and obj then
            pcall(function()
                obj[prop] = S[origKey]
            end)
            S[origKey] = nil
        end
        S.cfg[cfgKey] = ""
        return true, kind .. " restored"
    end
    if not obj then
        obj = Instance.new(kind)
        obj.Parent = c
    end
    if S[origKey] == nil then
        S[origKey] = obj[prop]
    end
    S.cfg[cfgKey] = digits
    pcall(function()
        obj[prop] = "rbxassetid://" .. digits
    end)
    return true, kind .. " set: " .. digits
end

local function applySkinTone(col)
    local c = char()
    if not c then
        return false, "no character"
    end
    local bc = c:FindFirstChildOfClass("BodyColors")
    if not col then
        if S.skinOrig then
            if bc and S.skinOrig.bc then
                pcall(function()
                    bc.HeadColor3 = S.skinOrig.bc.h
                    bc.TorsoColor3 = S.skinOrig.bc.t
                    bc.LeftArmColor3 = S.skinOrig.bc.la
                    bc.RightArmColor3 = S.skinOrig.bc.ra
                    bc.LeftLegColor3 = S.skinOrig.bc.ll
                    bc.RightLegColor3 = S.skinOrig.bc.rl
                end)
            end
            for part, oldCol in pairs(S.skinOrig.parts or {}) do
                if part and part.Parent then
                    pcall(function()
                        part.Color = oldCol
                    end)
                end
            end
            S.skinOrig = nil
        end
        return true, "skin tone restored"
    end
    if not S.skinOrig then
        local parts = {}
        for _, p in ipairs(c:GetChildren()) do
            if p:IsA("BasePart") then
                parts[p] = p.Color
            end
        end
        S.skinOrig = {
            parts = parts,
            bc = bc and {
                h = bc.HeadColor3,
                t = bc.TorsoColor3,
                la = bc.LeftArmColor3,
                ra = bc.RightArmColor3,
                ll = bc.LeftLegColor3,
                rl = bc.RightLegColor3,
            } or nil,
        }
    end
    if bc then
        pcall(function()
            bc.HeadColor3, bc.TorsoColor3 = col, col
            bc.LeftArmColor3, bc.RightArmColor3 = col, col
            bc.LeftLegColor3, bc.RightLegColor3 = col, col
        end)
    end
    for _, p in ipairs(c:GetChildren()) do
        if p:IsA("BasePart") then
            pcall(function()
                p.Color = col
            end)
        end
    end
    return true, "skin tone applied"
end

local function applyScale()
    local h = humOf(char())
    if not h then
        return
    end
    local function setNum(name, val)
        local obj = h:FindFirstChild(name)
        if obj and obj:IsA("NumberValue") then
            pcall(function()
                obj.Value = val
            end)
        end
    end
    setNum("BodyHeightScale", S.cfg.scaleH)
    setNum("BodyWidthScale", S.cfg.scaleW)
    setNum("BodyDepthScale", S.cfg.scaleW)
    setNum("HeadScale", S.cfg.scaleHead)
end

local function weldAccessory(c, obj)
    local handle = obj:FindFirstChild("Handle")
    if not (handle and handle:IsA("BasePart")) then
        return false
    end
    for _, d in ipairs(obj:GetDescendants()) do
        if d:IsA("BasePart") then
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
            d.Anchored = false
        elseif d:IsA("Camera") then
            pcall(function()
                d:Destroy()
            end)
        end
    end
    obj.Parent = c

    local accAtt = handle:FindFirstChildOfClass("Attachment")
    local charAtt = accAtt and c:FindFirstChild(accAtt.Name, true)
    local targetPart = (charAtt and charAtt:IsA("Attachment") and charAtt.Parent and charAtt.Parent:IsA("BasePart"))
            and charAtt.Parent
        or c:FindFirstChild("Head")
    if not targetPart then
        return false
    end

    local oldW = handle:FindFirstChild("AccessoryWeld")
    if oldW then
        pcall(function()
            oldW:Destroy()
        end)
    end
    local w = Instance.new("Weld")
    w.Name = "AccessoryWeld"
    w.Part0 = handle
    w.Part1 = targetPart
    if accAtt and charAtt and charAtt:IsA("Attachment") then
        w.C0 = accAtt.CFrame
        w.C1 = charAtt.CFrame
    else
        w.C0 = (obj:IsA("Accoutrement") and obj.AttachmentPoint) or CFrame.new()
        w.C1 = CFrame.new(0, 0.5, 0)
    end
    w.Parent = handle

    local mesh = handle:FindFirstChildOfClass("SpecialMesh")
    S.accBase[obj] = {
        c1 = w.C1,
        meshScale = mesh and mesh.Scale or nil,
        partSize = handle.Size,
    }
    return true
end

local function applyLastAccOffset()
    local obj = S.addedAccs[#S.addedAccs]
    if not (obj and obj.Parent) then
        return
    end
    local base = S.accBase[obj]
    local handle = obj:FindFirstChild("Handle")
    local w = handle and handle:FindFirstChild("AccessoryWeld")
    if not (base and handle and w) then
        return
    end
    pcall(function()
        w.C1 = base.c1 * CFrame.new(0, S.cfg.accOffY, S.cfg.accOffZ)
        local mesh = handle:FindFirstChildOfClass("SpecialMesh")
        if mesh and base.meshScale then
            mesh.Scale = base.meshScale * S.cfg.accScale
        else
            handle.Size = base.partSize * S.cfg.accScale
        end
    end)
end

local function equipAssetId(assetId, skipTrack)
    local id = tonumber(tostring(assetId or ""):match("%d+"))
    if not id then
        return false, "invalid asset id"
    end
    local c = char()
    if not c then
        return false, "no character"
    end
    local ok, objs = pcall(function()
        return game:GetObjects("rbxassetid://" .. tostring(id))
    end)
    if not ok or type(objs) ~= "table" or #objs == 0 then
        return false, "could not load asset " .. tostring(id)
    end
    local added = 0
    for _, obj in ipairs(objs) do
        if obj:IsA("Accessory") or obj:IsA("Hat") or obj:IsA("Accoutrement") then
            if weldAccessory(c, obj) then
                S.addedAccs[#S.addedAccs + 1] = obj
                added = added + 1
            else
                pcall(function()
                    obj:Destroy()
                end)
            end
        else
            pcall(function()
                obj:Destroy()
            end)
        end
    end
    if added == 0 then
        return false, "asset is not an Accessory/Hat"
    end
    if not skipTrack then
        if not table.find(S.addedAccIds, id) then
            S.addedAccIds[#S.addedAccIds + 1] = id
        end
    end
    return true, "equipped " .. tostring(id)
end

local function clearAddedAccessories()
    local n = 0
    for _, obj in ipairs(S.addedAccs) do
        if obj and obj.Parent then
            pcall(function()
                obj:Destroy()
            end)
            n = n + 1
        end
    end
    S.addedAccs = {}
    S.addedAccIds = {}
    S.accBase = {}
    return n
end

-- Forward declarations for reapply after morph
local syncTag, syncAura, syncTrail, applyDisplayName

local function reapplyLocalCosmetics()
    if S.cfg.korblox then
        S.korbloxOrig = nil
        applyKorblox(true)
    end
    if S.cfg.headless then
        S.headlessOrig = nil
        applyHeadless(true)
    end
    if S.cfg.faceId ~= "" then
        S.faceOrig = nil
        applyFace(S.cfg.faceId)
    end
    if S.cfg.shirtId ~= "" then
        S.shirtOrig = nil
        applyClothing("Shirt", S.cfg.shirtId)
    end
    if S.cfg.pantsId ~= "" then
        S.pantsOrig = nil
        applyClothing("Pants", S.cfg.pantsId)
    end
    if #S.addedAccIds > 0 then
        local keep = table.clone(S.addedAccIds)
        for _, obj in ipairs(S.addedAccs) do
            pcall(function()
                obj:Destroy()
            end)
        end
        S.addedAccs = {}
        S.accBase = {}
        for _, id in ipairs(keep) do
            pcall(equipAssetId, id, true)
        end
    end
    applyScale()
    if syncTag then
        syncTag()
    end
    if applyDisplayName and (S.cfg.dispName ~= "" or S.cfg.verified) then
        applyDisplayName(S.cfg.dispName)
    end
    if syncAura then
        syncAura()
    end
    if syncTrail then
        syncTrail()
    end
end

local function morphToUser(query)
    local c = char()
    if not c then
        return false, "no character"
    end
    local raw = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if raw == "" then
        return false, "enter username or userid"
    end
    local uid = tonumber(raw)
    if not uid then
        local okId, res = pcall(function()
            return Players:GetUserIdFromNameAsync(raw)
        end)
        if not okId or not res then
            return false, "user not found"
        end
        uid = res
    end

    local okA, app = pcall(function()
        return Players:GetCharacterAppearanceAsync(uid)
    end)
    if not okA or not app then
        return false, "failed to load appearance"
    end

    if not S.origMorph then
        local saved = { accs = {}, shirt = nil, pants = nil, face = nil, bc = nil }
        for _, ch in ipairs(c:GetChildren()) do
            if ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
                saved.accs[#saved.accs + 1] = ch:Clone()
            elseif ch:IsA("Shirt") then
                saved.shirt = ch.ShirtTemplate
            elseif ch:IsA("Pants") then
                saved.pants = ch.PantsTemplate
            elseif ch:IsA("BodyColors") then
                saved.bc = ch:Clone()
            end
        end
        local hd = c:FindFirstChild("Head")
        local fc = hd and (hd:FindFirstChild("face") or hd:FindFirstChildOfClass("Decal"))
        if fc then
            saved.face = fc.Texture
        end
        S.origMorph = saved
    end

    for _, ch in ipairs(c:GetChildren()) do
        if ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
            pcall(function()
                ch:Destroy()
            end)
        end
    end
    S.addedAccs = {}
    S.accBase = {}

    for _, item in ipairs(app:GetChildren()) do
        if item:IsA("Accessory") or item:IsA("Hat") or item:IsA("Accoutrement") then
            if weldAccessory(c, item) then
                S.addedAccs[#S.addedAccs + 1] = item
            end
        elseif item:IsA("Shirt") then
            local cur = c:FindFirstChildOfClass("Shirt") or Instance.new("Shirt", c)
            pcall(function()
                cur.ShirtTemplate = item.ShirtTemplate
            end)
        elseif item:IsA("Pants") then
            local cur = c:FindFirstChildOfClass("Pants") or Instance.new("Pants", c)
            pcall(function()
                cur.PantsTemplate = item.PantsTemplate
            end)
        elseif item:IsA("BodyColors") then
            local cur = c:FindFirstChildOfClass("BodyColors")
            if cur then
                pcall(function()
                    cur:Destroy()
                end)
            end
            item.Parent = c
        elseif item:IsA("Decal") and item.Name:lower() == "face" then
            local hd = c:FindFirstChild("Head")
            local fc = hd and (hd:FindFirstChild("face") or hd:FindFirstChildOfClass("Decal"))
            if fc then
                pcall(function()
                    fc.Texture = item.Texture
                end)
            end
        end
    end
    pcall(function()
        app:Destroy()
    end)
    task.delay(0.15, function()
        if alive() then
            reapplyLocalCosmetics()
        end
    end)
    return true, "morphed to " .. tostring(raw)
end

local function restoreAvatar()
    local c = char()
    if not c or not S.origMorph then
        return false, "nothing to restore"
    end
    local saved = S.origMorph
    S.origMorph = nil
    for _, ch in ipairs(c:GetChildren()) do
        if ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
            pcall(function()
                ch:Destroy()
            end)
        end
    end
    S.addedAccs = {}
    S.accBase = {}
    for _, acc in ipairs(saved.accs) do
        weldAccessory(c, acc:Clone())
    end
    if saved.shirt then
        local cur = c:FindFirstChildOfClass("Shirt") or Instance.new("Shirt", c)
        pcall(function()
            cur.ShirtTemplate = saved.shirt
        end)
    end
    if saved.pants then
        local cur = c:FindFirstChildOfClass("Pants") or Instance.new("Pants", c)
        pcall(function()
            cur.PantsTemplate = saved.pants
        end)
    end
    if saved.bc then
        local cur = c:FindFirstChildOfClass("BodyColors")
        if cur then
            pcall(function()
                cur:Destroy()
            end)
        end
        saved.bc:Clone().Parent = c
    end
    if saved.face then
        local hd = c:FindFirstChild("Head")
        local fc = hd and (hd:FindFirstChild("face") or hd:FindFirstChildOfClass("Decal"))
        if fc then
            pcall(function()
                fc.Texture = saved.face
            end)
        end
    end
    return true, "avatar restored"
end

-- ── Persona: Overhead Tag, Verified Badge, Fake Chat, Leaderstats, Aura ──────

local function clearTag()
    if S.tagGui then
        pcall(function()
            S.tagGui:Destroy()
        end)
        S.tagGui = nil
    end
end

syncTag = function()
    if not S.cfg.tagOn then
        clearTag()
        return
    end
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not head then
        return
    end
    if not (S.tagGui and S.tagGui.Parent == head) then
        clearTag()
        local bb = Instance.new("BillboardGui")
        bb.Name = "NSMW_Tag"
        bb.Adornee = head
        bb.Size = UDim2.fromOffset(260, 34)
        bb.StudsOffset = Vector3.new(0, 2.7, 0)
        bb.AlwaysOnTop = true
        bb.Parent = head

        local lbl = Instance.new("TextLabel")
        lbl.Name = "Title"
        lbl.Size = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBlack
        lbl.TextSize = 16
        lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
        lbl.TextStrokeTransparency = 0.2
        lbl.Parent = bb
        S.tagGui = bb
    end
    local lbl = S.tagGui:FindFirstChild("Title")
    if lbl then
        local txt = S.cfg.tagText
        if S.cfg.verified then
            txt = txt .. " \u{E000}"
        end
        lbl.Text = txt
        lbl.TextColor3 = currentColor(S.cfg.tagColorIdx)
    end
end

applyDisplayName = function(name)
    local h = humOf(char())
    if not h then
        return
    end
    if name == "" and not S.cfg.verified then
        if S.origDispName ~= nil then
            pcall(function()
                h.DisplayName = S.origDispName
            end)
            S.origDispName = nil
        end
        return
    end
    if S.origDispName == nil then
        S.origDispName = h.DisplayName
    end
    local base = (name ~= "" and name) or S.origDispName or LP.DisplayName
    local final = S.cfg.verified and (base .. " \u{E000}") or base
    pcall(function()
        h.DisplayName = final
    end)
end

local function sendFakeSystemChat(msg)
    local text = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return false, "enter message first"
    end
    local sent = false
    pcall(function()
        local chans = TextChatService:FindFirstChild("TextChannels")
        local gen = chans and (chans:FindFirstChild("RBXGeneral") or chans:FindFirstChildOfClass("TextChannel"))
        if gen and type(gen.DisplaySystemMessage) == "function" then
            gen:DisplaySystemMessage(text)
            sent = true
        end
    end)
    if not sent then
        pcall(function()
            StarterGui:SetCore("ChatMakeSystemMessage", {
                Text = text,
                Color = Color3.fromRGB(255, 215, 90),
                Font = Enum.Font.GothamBold,
            })
            sent = true
        end)
    end
    return sent, sent and "system message shown" or "chat unavailable"
end

local function sendFakeBubble(msg)
    local text = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return false, "enter message first"
    end
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not head then
        return false, "no character head"
    end
    local ok = pcall(function()
        TextChatService:DisplayBubble(head, text)
    end)
    if not ok then
        ok = pcall(function()
            ChatService:Chat(head, text, Enum.ChatColor.White)
        end)
    end
    return ok, ok and "bubble shown" or "bubble unavailable"
end

local function clearAura()
    for _, o in ipairs(S.auraObjs) do
        pcall(function()
            o:Destroy()
        end)
    end
    S.auraObjs = {}
end

syncAura = function()
    if not S.cfg.auraOn then
        clearAura()
        return
    end
    local c = char()
    local root = rootOf(c)
    if not (c and root) then
        return
    end
    local col = currentColor(S.cfg.auraColorIdx)
    if #S.auraObjs == 0 or not S.auraObjs[1].Parent then
        clearAura()
        local hl = Instance.new("Highlight")
        hl.Name = "NSMW_AuraHL"
        hl.FillTransparency = 0.78
        hl.OutlineTransparency = 0.1
        hl.FillColor = col
        hl.OutlineColor = col
        hl.Adornee = c
        hl.Parent = c

        local att = Instance.new("Attachment")
        att.Name = "NSMW_AuraAtt"
        att.Parent = root

        local pe = Instance.new("ParticleEmitter")
        pe.Name = "NSMW_AuraPE"
        pe.Rate = 24
        pe.Lifetime = NumberRange.new(0.7, 1.3)
        pe.Speed = NumberRange.new(1.5, 3.5)
        pe.SpreadAngle = Vector2.new(180, 180)
        pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
        pe.LightEmission = 0.9
        pe.Color = ColorSequence.new(col)
        pe.Parent = att

        S.auraObjs = { hl, att, pe }
    else
        local hl, pe = S.auraObjs[1], S.auraObjs[3]
        if hl and hl:IsA("Highlight") then
            hl.FillColor = col
            hl.OutlineColor = col
        end
        if pe and pe:IsA("ParticleEmitter") then
            pe.Color = ColorSequence.new(col)
        end
    end
end

local function clearTrail()
    for _, o in ipairs(S.trailObjs) do
        pcall(function()
            o:Destroy()
        end)
    end
    S.trailObjs = {}
end

syncTrail = function()
    if not S.cfg.trailOn then
        clearTrail()
        return
    end
    local root = rootOf(char())
    if not root then
        return
    end
    local col = currentColor(S.cfg.auraColorIdx)
    if #S.trailObjs == 0 or not S.trailObjs[1].Parent then
        clearTrail()
        local a0 = Instance.new("Attachment")
        a0.Position = Vector3.new(0, 1.2, 0)
        a0.Parent = root
        local a1 = Instance.new("Attachment")
        a1.Position = Vector3.new(0, -1.2, 0)
        a1.Parent = root
        local tr = Instance.new("Trail")
        tr.Attachment0 = a0
        tr.Attachment1 = a1
        tr.Lifetime = 0.45
        tr.LightEmission = 0.85
        tr.Color = ColorSequence.new(col)
        tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
        tr.Parent = root
        S.trailObjs = { a0, a1, tr }
    else
        local tr = S.trailObjs[3]
        if tr and tr:IsA("Trail") then
            tr.Color = ColorSequence.new(col)
        end
    end
end

local function spoofLeaderstat(statName, valText)
    local ls = LP:FindFirstChild("leaderstats")
    if not ls then
        return false, "no leaderstats in this game"
    end
    local obj = ls:FindFirstChild(statName)
    if not obj then
        return false, "stat not found: " .. tostring(statName)
    end
    if S.origStats[obj] == nil then
        S.origStats[obj] = obj.Value
    end
    if obj:IsA("IntValue") or obj:IsA("NumberValue") then
        local n = tonumber(valText)
        if not n then
            return false, "enter a number"
        end
        obj.Value = obj:IsA("IntValue") and math.floor(n) or n
    elseif obj:IsA("StringValue") then
        obj.Value = tostring(valText)
    else
        return false, "unsupported stat type"
    end
    return true, statName .. " = " .. tostring(obj.Value)
end

local function restoreLeaderstats()
    local n = 0
    for obj, orig in pairs(S.origStats) do
        if obj and obj.Parent then
            pcall(function()
                obj.Value = orig
            end)
            n = n + 1
        end
    end
    S.origStats = {}
    return n
end

-- ── Animations & Pose Freeze ──────────────────────────────────────────────────

local function setPoseFreeze(on)
    S.cfg.poseFreeze = on and true or false
    local h = humOf(char())
    local an = h and h:FindFirstChildOfClass("Animator")
    if on then
        S.frozenTracks = {}
        if S.animTrack then
            pcall(function()
                S.animTrack:AdjustSpeed(0)
                if S.animTrack.Length > 0 then
                    S.animTrack.TimePosition = S.animTrack.Length * S.cfg.poseFrac
                end
            end)
            S.frozenTracks[S.animTrack] = S.cfg.animSpeed
        elseif an then
            for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
                S.frozenTracks[tr] = tr.Speed
                pcall(function()
                    tr:AdjustSpeed(0)
                    if tr.Length > 0 then
                        tr.TimePosition = tr.Length * S.cfg.poseFrac
                    end
                end)
            end
        end
    else
        for tr, origSpd in pairs(S.frozenTracks) do
            pcall(function()
                tr:AdjustSpeed(origSpd or 1)
            end)
        end
        S.frozenTracks = {}
    end
end

local function updatePoseFrame(frac)
    S.cfg.poseFrac = frac
    if not S.cfg.poseFreeze then
        return
    end
    for tr in pairs(S.frozenTracks) do
        pcall(function()
            if tr.Length > 0 then
                tr.TimePosition = tr.Length * frac
            end
        end)
    end
end

local function stopCustomAnim()
    if S.cfg.poseFreeze then
        setPoseFreeze(false)
    end
    if S.animTrack then
        pcall(function()
            S.animTrack:Stop(0.15)
        end)
        pcall(function()
            S.animTrack:Destroy()
        end)
        S.animTrack = nil
    end
end

local function playCustomAnim(idText)
    local id = tostring(idText or ""):match("%d+")
    if not id then
        return false, "enter an animation id"
    end
    local h = humOf(char())
    local an = h and h:FindFirstChildOfClass("Animator")
    if not an then
        return false, "no animator"
    end
    stopCustomAnim()
    local anim = Instance.new("Animation")
    anim.AnimationId = "rbxassetid://" .. id
    local ok, tr = pcall(function()
        return an:LoadAnimation(anim)
    end)
    pcall(function()
        anim:Destroy()
    end)
    if not ok or not tr then
        return false, "failed to load animation"
    end
    tr.Looped = true
    tr.Priority = Enum.AnimationPriority.Action
    tr:Play(0.15)
    pcall(function()
        tr:AdjustSpeed(S.cfg.animSpeed)
    end)
    S.animTrack = tr
    return true, "playing " .. id
end

local function applyAnimPack(packName)
    local c = char()
    local animate = c and c:FindFirstChild("Animate")
    if not animate then
        return false, "no Animate script"
    end

    local function readAnim(folderName, childName)
        local f = animate:FindFirstChild(folderName)
        return f and (f:FindFirstChild(childName) or f:FindFirstChildOfClass("Animation"))
    end

    if not S.origAnimIds then
        S.origAnimIds = {}
        for _, pair in ipairs({
            { "idle", "Animation1" },
            { "idle", "Animation2" },
            { "walk", "WalkAnim" },
            { "run", "RunAnim" },
            { "jump", "JumpAnim" },
            { "fall", "FallAnim" },
        }) do
            local a = readAnim(pair[1], pair[2])
            if a then
                S.origAnimIds[pair[1] .. "." .. pair[2]] = a.AnimationId
            end
        end
    end

    if packName == "Default" then
        for key, oldId in pairs(S.origAnimIds) do
            local fName, cName = key:match("^([^%.]+)%.(.+)$")
            local a = readAnim(fName, cName)
            if a then
                pcall(function()
                    a.AnimationId = oldId
                end)
            end
        end
        S.cfg.animPack = "Default"
        return true, "animations restored"
    end

    local pack = nil
    for _, p in ipairs(animPacks) do
        if p.name == packName then
            pack = p
            break
        end
    end
    if not pack or not pack.idle then
        return false, "unknown pack"
    end

    for _, m in ipairs({
        { "idle", "Animation1", pack.idle },
        { "idle", "Animation2", pack.idle },
        { "walk", "WalkAnim", pack.walk },
        { "run", "RunAnim", pack.run },
        { "jump", "JumpAnim", pack.jump },
        { "fall", "FallAnim", pack.fall },
    }) do
        local a = readAnim(m[1], m[2])
        if a and m[3] then
            pcall(function()
                a.AnimationId = "rbxassetid://" .. m[3]
            end)
        end
    end
    S.cfg.animPack = packName
    return true, "pack: " .. packName
end

-- ── Camera & Scene (Freecam, Orbit Cam, Shaders, Lighting, FOV, Clean Shot) ──

local function stopOrbitCam()
    if S.orbitConn then
        pcall(function()
            S.orbitConn:Disconnect()
        end)
        S.orbitConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam and S.orbitOrigType then
        pcall(function()
            cam.CameraType = S.orbitOrigType
        end)
        S.orbitOrigType = nil
    end
    S.cfg.orbitCam = false
end

local function stopFreecam()
    if S.fcConn then
        pcall(function()
            S.fcConn:Disconnect()
        end)
        S.fcConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam and S.fcOrigType then
        pcall(function()
            cam.CameraType = S.fcOrigType
        end)
        S.fcOrigType = nil
    end
    local r = rootOf(char())
    if r then
        pcall(function()
            r.Anchored = false
        end)
    end
    S.cfg.freecam = false
end

local function setOrbitCam(on)
    if not on then
        stopOrbitCam()
        return
    end
    if S.cfg.freecam then
        stopFreecam()
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    S.cfg.orbitCam = true
    S.orbitOrigType = cam.CameraType
    S.orbitAngle = 0
    cam.CameraType = Enum.CameraType.Scriptable

    if S.orbitConn then
        pcall(function()
            S.orbitConn:Disconnect()
        end)
    end
    S.orbitConn = RunService.RenderStepped:Connect(function(dt)
        if S.dead or not S.cfg.orbitCam then
            stopOrbitCam()
            return
        end
        local cCam = workspace.CurrentCamera
        local r = rootOf(char())
        if not (cCam and r) then
            return
        end
        S.orbitAngle = S.orbitAngle + dt * S.cfg.orbitSpeed
        local focus = r.Position + Vector3.new(0, 1.5, 0)
        local d = S.cfg.orbitDist
        local offset = Vector3.new(math.cos(S.orbitAngle) * d, d * 0.28, math.sin(S.orbitAngle) * d)
        cCam.CFrame = CFrame.lookAt(focus + offset, focus)
    end)
end

local function setFreecam(on)
    if not on then
        stopFreecam()
        return
    end
    if S.cfg.orbitCam then
        stopOrbitCam()
    end
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    S.cfg.freecam = true
    S.fcOrigType = cam.CameraType
    S.fcPos = cam.CFrame.Position
    local _, yaw, _ = cam.CFrame:ToEulerAnglesYXZ()
    local pitch = math.asin(math.clamp(cam.CFrame.LookVector.Y, -0.99, 0.99))
    S.fcYaw, S.fcPitch = yaw, pitch
    cam.CameraType = Enum.CameraType.Scriptable
    local r = rootOf(char())
    if r then
        pcall(function()
            r.Anchored = true
        end)
    end

    if S.fcConn then
        pcall(function()
            S.fcConn:Disconnect()
        end)
    end
    S.fcConn = RunService.RenderStepped:Connect(function(dt)
        if S.dead or not S.cfg.freecam then
            stopFreecam()
            return
        end
        local cCam = workspace.CurrentCamera
        if not cCam then
            return
        end
        if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            local delta = UserInputService:GetMouseDelta()
            S.fcYaw = S.fcYaw - delta.X * 0.004
            S.fcPitch = math.clamp(S.fcPitch - delta.Y * 0.004, -1.45, 1.45)
        end
        local rot = CFrame.fromEulerAnglesYXZ(S.fcPitch, S.fcYaw, 0)
        local move = Vector3.zero
        if not UserInputService:GetFocusedTextBox() then
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                move = move + rot.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                move = move - rot.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                move = move + rot.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                move = move - rot.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.E) or UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                move = move + Vector3.yAxis
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Q) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                move = move - Vector3.yAxis
            end
        end
        local mult = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 2.2 or 1.0
        if move.Magnitude > 0 then
            S.fcPos = S.fcPos + move.Unit * S.cfg.freecamSpeed * mult * dt
        end
        cCam.CFrame = CFrame.new(S.fcPos) * rot
    end)
end

local function clearShader()
    for _, o in ipairs(S.shaderObjs) do
        pcall(function()
            o:Destroy()
        end)
    end
    S.shaderObjs = {}
end

local function applyShader(name)
    clearShader()
    S.cfg.shader = name or "Default"
    local p = shaderPresets[S.cfg.shader]
    if not p then
        return true, "shader: Default"
    end
    local cc = Instance.new("ColorCorrectionEffect")
    cc.Name = "NSMW_CC"
    cc.TintColor = p.tint
    cc.Saturation = p.sat
    cc.Contrast = p.contrast
    cc.Brightness = p.bright
    cc.Parent = Lighting
    local bl = Instance.new("BloomEffect")
    bl.Name = "NSMW_Bloom"
    bl.Intensity = p.bloom
    bl.Size = p.bloomSize
    bl.Threshold = 1.1
    bl.Parent = Lighting
    S.shaderObjs = { cc, bl }
    if p.sun > 0 then
        local sr = Instance.new("SunRaysEffect")
        sr.Name = "NSMW_SunRays"
        sr.Intensity = p.sun
        sr.Spread = 0.7
        sr.Parent = Lighting
        S.shaderObjs[3] = sr
    end
    return true, "shader: " .. S.cfg.shader
end

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.2
            Lighting.Ambient = Color3.fromRGB(175, 175, 175)
            Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
            Lighting.GlobalShadows = false
        end)
    elseif S.fbOrig then
        local o = S.fbOrig
        S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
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

    if S.cfg.clockOn then
        if S.clockOrig == nil then
            S.clockOrig = Lighting.ClockTime
        end
        pcall(function()
            Lighting.ClockTime = S.cfg.clockVal
        end)
    elseif S.clockOrig ~= nil then
        local o = S.clockOrig
        S.clockOrig = nil
        pcall(function()
            Lighting.ClockTime = o
        end)
    end
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    if S.cfg.fovOn then
        if S.fovOrig == nil then
            S.fovOrig = cam.FieldOfView
        end
        pcall(function()
            cam.FieldOfView = S.cfg.fovVal
        end)
    elseif S.fovOrig ~= nil then
        local o = S.fovOrig
        S.fovOrig = nil
        pcall(function()
            cam.FieldOfView = o
        end)
    end
end

local function applyCleanShot(on)
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    if on then
        for _, g in ipairs(pg:GetChildren()) do
            if g:IsA("ScreenGui") and g.Name ~= "NSMW_Panel" and g.Enabled then
                S.hiddenGuis[g] = true
                pcall(function()
                    g.Enabled = false
                end)
            end
        end
    else
        for g in pairs(S.hiddenGuis) do
            if g and g.Parent then
                pcall(function()
                    g.Enabled = true
                end)
            end
        end
        S.hiddenGuis = {}
    end
end

-- ── 1-Click LARP Outfit Presets ───────────────────────────────────────────────

local syncUiFromCfg

local function applyOutfitPreset(kind)
    clearAddedAccessories()
    if kind == "RichOG" then
        S.cfg.korblox = true
        S.cfg.headless = true
        S.cfg.auraOn = true
        S.cfg.auraColorIdx = 1
        S.cfg.trailOn = true
        applyKorblox(true)
        applyHeadless(true)
        equipAssetId(21070012) -- Dominus Empyreus
        syncAura()
        syncTrail()
    elseif kind == "VioletValk" then
        S.cfg.korblox = true
        S.cfg.headless = false
        S.cfg.auraOn = true
        S.cfg.auraColorIdx = 4
        S.cfg.trailOn = true
        applyKorblox(true)
        applyHeadless(false)
        applyFace("494290547")
        equipAssetId(1402432199) -- Violet Valkyrie
        syncAura()
        syncTrail()
    elseif kind == "Classic2012" then
        S.cfg.korblox = false
        S.cfg.headless = false
        applyKorblox(false)
        applyHeadless(false)
        applyFace("20052028")
        equipAssetId(1285307) -- Sparkle Fedora
        equipAssetId(11748356) -- Clockwork Shades
    elseif kind == "DevAdmin" then
        S.cfg.tagOn = true
        S.cfg.tagText = "[DEV]"
        S.cfg.tagColorIdx = 1
        S.cfg.verified = true
        S.cfg.auraOn = true
        S.cfg.auraColorIdx = 3
        S.cfg.trailOn = true
        syncTag()
        applyDisplayName(S.cfg.dispName)
        syncAura()
        syncTrail()
    end
    if syncUiFromCfg then
        syncUiFromCfg()
    end
    return true, "outfit applied: " .. kind
end

-- ── Config Persistence ────────────────────────────────────────────────────────

local cfgFile = "nsmw_universal.json"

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
    S.cfg.freecam, S.cfg.orbitCam, S.cfg.cleanShot, S.cfg.poseFreeze = false, false, false, false
    applyKorblox(S.cfg.korblox)
    applyHeadless(S.cfg.headless)
    if S.cfg.faceId ~= "" then
        applyFace(S.cfg.faceId)
    end
    if S.cfg.shirtId ~= "" then
        applyClothing("Shirt", S.cfg.shirtId)
    end
    if S.cfg.pantsId ~= "" then
        applyClothing("Pants", S.cfg.pantsId)
    end
    applyScale()
    syncTag()
    applyDisplayName(S.cfg.dispName)
    syncAura()
    syncTrail()
    if S.cfg.animPack ~= "Default" then
        pcall(applyAnimPack, S.cfg.animPack)
    end
    applyShader(S.cfg.shader)
    applyLighting()
    applyFov()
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

local ui = nil
if type(guiLib) == "table" and guiLib.version == 2 then
    G.NSMW_GUI = guiLib
    ui = guiLib.new({
        title = "NSMW  ·  Universal",
        config_path = "NSMW_UI/universal_ui.json",
        on_unload = function()
            if S.unload then
                S.unload()
            end
        end,
    })
    S.window = ui

    local function toast(msg)
        if ui and msg and msg ~= "" then
            ui:notify({ title = "Universal", text = tostring(msg), duration = 2.2 })
        end
    end
    local function toggle(group, key, title, cb, desc)
        local w = group:create_toggle({
            bind_id = key,
            title = title,
            description = desc,
            default = S.cfg[key] == true,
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

    local avatarTab = ui:create_tab("Avatar", "file:cosmetics", "Main")
    local personaTab = ui:create_tab("Persona", "file:player", "Main")
    local animTab = ui:create_tab("Anims", "file:songs", "Main")
    local sceneTab = ui:create_tab("Scene", "file:visual", "Visuals")
    local utilTab = ui:create_tab("Utility", "file:bolt", "Misc")

    -- Avatar tab
    do
        local gOutfits = avatarTab:create_group("1-Click Outfits", "left")
        local outfitMap = {
            ["Rich OG"] = "RichOG",
            ["Violet Valk"] = "VioletValk",
            ["Classic 2012"] = "Classic2012",
            ["Dev / Admin"] = "DevAdmin",
        }
        local selOutfit = "Rich OG"
        gOutfits:create_dropdown(nil, {
            title = "Outfit Preset",
            options = { "Rich OG", "Violet Valk", "Classic 2012", "Dev / Admin" },
            default = selOutfit,
            callback = function(v)
                selOutfit = v
            end,
        })
        gOutfits:create_button(nil, {
            title = "Apply Outfit",
            button_text = "Apply",
            callback = function()
                local _, m = applyOutfitPreset(outfitMap[selOutfit])
                toast(m)
            end,
        })

        local gBody = avatarTab:create_group("Body Cosmetics", "left")
        toggle(gBody, "korblox", "Korblox Right Leg", function(v)
            S.cfg.korblox = v
            applyKorblox(v)
            toast("Korblox " .. (v and "ON" or "off"))
        end, "Auto-reapplies on respawn")
        toggle(gBody, "headless", "Headless Head", function(v)
            S.cfg.headless = v
            applyHeadless(v)
            toast("Headless " .. (v and "ON" or "off"))
        end, "Auto-reapplies on respawn")

        local gMorph = avatarTab:create_group("Avatar Morph", "left")
        local morphInput = ""
        gMorph:create_textbox(nil, {
            title = "Username / UserId",
            placeholder = "Builderman or 156",
            callback = function(v)
                morphInput = tostring(v or "")
            end,
        })
        gMorph:create_button(nil, {
            title = "Morph Avatar",
            button_text = "Morph",
            callback = function()
                local ok, m = morphToUser(morphInput)
                toast(m)
                say(m, ok and "info" or "warn")
            end,
        })
        gMorph:create_button(nil, {
            title = "Copy Nearest Player",
            button_text = "Copy",
            callback = function()
                local myRoot = rootOf(char())
                if not myRoot then
                    toast("no character")
                    return
                end
                local best, bestD = nil, math.huge
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LP and rootOf(p.Character) then
                        local d = (rootOf(p.Character).Position - myRoot.Position).Magnitude
                        if d < bestD then
                            best, bestD = p, d
                        end
                    end
                end
                if not best then
                    toast("no other player nearby")
                    return
                end
                local ok, m = morphToUser(tostring(best.UserId))
                toast(ok and ("copied " .. best.Name) or m)
            end,
        })
        gMorph:create_button(nil, {
            title = "Restore Avatar",
            button_text = "Reset",
            callback = function()
                local _, m = restoreAvatar()
                toast(m)
            end,
        })

        local gScale = avatarTab:create_group("R15 Proportions", "left")
        slider(gScale, "scaleH", "Height", 0.5, 2.0, 0.05, false, "", function(v)
            S.cfg.scaleH = v
            applyScale()
        end)
        slider(gScale, "scaleW", "Width / Depth", 0.5, 2.0, 0.05, false, "", function(v)
            S.cfg.scaleW = v
            applyScale()
        end)
        slider(gScale, "scaleHead", "Head Scale", 0.5, 2.5, 0.05, false, "", function(v)
            S.cfg.scaleHead = v
            applyScale()
        end)
        gScale:create_button(nil, {
            title = "Reset Scale",
            button_text = "Reset",
            callback = function()
                S.cfg.scaleH, S.cfg.scaleW, S.cfg.scaleHead = 1.0, 1.0, 1.0
                applyScale()
                syncUiFromCfg()
                toast("scale reset")
            end,
        })

        local gAcc = avatarTab:create_group("Accessories", "right")
        local accInput, accNames, accByName = "", {}, {}
        for _, p in ipairs(accPresets) do
            accNames[#accNames + 1] = p.name
            accByName[p.name] = p.id
        end
        local selAcc = accNames[1]
        gAcc:create_dropdown(nil, {
            title = "Limited Preset",
            options = accNames,
            default = selAcc,
            callback = function(v)
                selAcc = v
            end,
        })
        gAcc:create_button(nil, {
            title = "Equip Preset",
            button_text = "Equip",
            callback = function()
                local _, m = equipAssetId(accByName[selAcc])
                toast(selAcc .. ": " .. m)
            end,
        })
        gAcc:create_textbox(nil, {
            title = "Custom Asset ID",
            placeholder = "21070012",
            callback = function(v)
                accInput = tostring(v or "")
            end,
        })
        gAcc:create_button(nil, {
            title = "Equip Asset ID",
            button_text = "Equip",
            callback = function()
                local ok, m = equipAssetId(accInput)
                toast(m)
                say(m, ok and "info" or "warn")
            end,
        })
        gAcc:create_button(nil, {
            title = "Remove Added",
            button_text = "Clear",
            callback = function()
                toast("removed " .. tostring(clearAddedAccessories()) .. " accessories")
            end,
        })
        slider(gAcc, "accOffY", "Last Acc Offset Y", -2.0, 2.0, 0.05, false, "", function(v)
            S.cfg.accOffY = v
            applyLastAccOffset()
        end)
        slider(gAcc, "accOffZ", "Last Acc Offset Z", -2.0, 2.0, 0.05, false, "", function(v)
            S.cfg.accOffZ = v
            applyLastAccOffset()
        end)
        slider(gAcc, "accScale", "Last Acc Scale", 0.5, 2.0, 0.05, false, "x", function(v)
            S.cfg.accScale = v
            applyLastAccOffset()
        end)

        local gLook = avatarTab:create_group("Face, Clothing & Skin", "right")
        local faceNames, faceByName = {}, {}
        for _, f in ipairs(facePresets) do
            faceNames[#faceNames + 1] = f.name
            faceByName[f.name] = f.id
        end
        local faceIn, shirtIn, pantsIn = "", "", ""
        gLook:create_dropdown(nil, {
            title = "Face Preset",
            options = faceNames,
            default = faceNames[1],
            callback = function(v)
                local _, m = applyFace(faceByName[v])
                toast(v .. " (" .. m .. ")")
            end,
        })
        gLook:create_textbox(nil, {
            title = "Custom Face ID",
            placeholder = "blank = restore",
            callback = function(v)
                faceIn = tostring(v or "")
            end,
        })
        gLook:create_button(nil, {
            title = "Apply Face",
            button_text = "Apply",
            callback = function()
                local _, m = applyFace(faceIn)
                toast(m)
            end,
        })
        gLook:create_button(nil, {
            title = "Restore Face",
            button_text = "Reset",
            callback = function()
                local _, m = applyFace("")
                toast(m)
            end,
        })
        gLook:create_textbox(nil, {
            title = "Shirt Template ID",
            placeholder = "blank = restore",
            callback = function(v)
                shirtIn = tostring(v or "")
            end,
        })
        gLook:create_textbox(nil, {
            title = "Pants Template ID",
            placeholder = "blank = restore",
            callback = function(v)
                pantsIn = tostring(v or "")
            end,
        })
        gLook:create_button(nil, {
            title = "Apply Shirt",
            button_text = "Apply",
            callback = function()
                local _, m = applyClothing("Shirt", shirtIn)
                toast(m)
            end,
        })
        gLook:create_button(nil, {
            title = "Apply Pants",
            button_text = "Apply",
            callback = function()
                local _, m = applyClothing("Pants", pantsIn)
                toast(m)
            end,
        })
        gLook:create_button(nil, {
            title = "Restore Clothes",
            button_text = "Reset",
            callback = function()
                applyClothing("Shirt", "")
                applyClothing("Pants", "")
                toast("clothes restored")
            end,
        })
        local skinNames, skinByName = {}, {}
        for _, sk in ipairs(skinPresets) do
            skinNames[#skinNames + 1] = sk.name
            skinByName[sk.name] = sk.c
        end
        gLook:create_dropdown(nil, {
            title = "Skin Tone",
            options = skinNames,
            default = skinNames[1],
            callback = function(v)
                applySkinTone(skinByName[v])
                toast("skin: " .. v)
            end,
        })
        gLook:create_button(nil, {
            title = "Restore Skin Tone",
            button_text = "Reset",
            callback = function()
                local _, m = applySkinTone(nil)
                toast(m)
            end,
        })
    end

    -- Persona tab
    do
        local colorNames, colorIdxByName = {}, {}
        for i, c in ipairs(colorPalette) do
            colorNames[#colorNames + 1] = c.name
            colorIdxByName[c.name] = i
        end

        local gTag = personaTab:create_group("Overhead & DisplayName", "left")
        toggle(gTag, "tagOn", "Show Overhead Title", function(v)
            S.cfg.tagOn = v
            syncTag()
        end)
        toggle(gTag, "verified", "Verified Badge (\u{E000})", function(v)
            S.cfg.verified = v
            syncTag()
            applyDisplayName(S.cfg.dispName)
        end)
        gTag:create_textbox(nil, {
            title = "Title Text",
            default = S.cfg.tagText,
            placeholder = "[OWNER]",
            callback = function(v)
                S.cfg.tagText = tostring(v or "")
                syncTag()
            end,
        })
        gTag:create_dropdown(nil, {
            title = "Title Preset",
            options = { "[OWNER]", "[DEV]", "[ADMIN]", "[VIP]", "[MOD]" },
            default = "[OWNER]",
            callback = function(v)
                S.cfg.tagText, S.cfg.tagOn = v, true
                syncTag()
                syncUiFromCfg()
                toast("tag: " .. v)
            end,
        })
        gTag:create_dropdown(nil, {
            title = "Title Color",
            options = colorNames,
            default = colorNames[S.cfg.tagColorIdx] or colorNames[1],
            callback = function(v)
                S.cfg.tagColorIdx = colorIdxByName[v] or 1
                syncTag()
                toast("title color: " .. v)
            end,
        })
        gTag:create_textbox(nil, {
            title = "Local DisplayName",
            placeholder = "blank = restore",
            callback = function(v)
                S.cfg.dispName = tostring(v or "")
                applyDisplayName(S.cfg.dispName)
            end,
        })

        local gAura = personaTab:create_group("Aura & Trail", "left")
        toggle(gAura, "auraOn", "Glow Highlight + Aura", function(v)
            S.cfg.auraOn = v
            syncAura()
        end)
        toggle(gAura, "trailOn", "Neon Movement Trail", function(v)
            S.cfg.trailOn = v
            syncTrail()
        end)
        gAura:create_dropdown(nil, {
            title = "Aura Color",
            options = colorNames,
            default = colorNames[S.cfg.auraColorIdx] or colorNames[1],
            callback = function(v)
                S.cfg.auraColorIdx = colorIdxByName[v] or 1
                syncAura()
                syncTrail()
                toast("aura color: " .. v)
            end,
        })

        local gChat = personaTab:create_group("Fake Chat (Client-Side)", "right")
        local chatMsg = ""
        gChat:create_textbox(nil, {
            title = "Message",
            placeholder = "[SYSTEM] message...",
            callback = function(v)
                chatMsg = tostring(v or "")
            end,
        })
        gChat:create_button(nil, {
            title = "Send System Chat",
            button_text = "Send",
            callback = function()
                local _, m = sendFakeSystemChat(chatMsg)
                toast(m)
            end,
        })
        gChat:create_button(nil, {
            title = "Show Bubble Chat",
            button_text = "Show",
            callback = function()
                local _, m = sendFakeBubble(chatMsg)
                toast(m)
            end,
        })
        gChat:create_button(nil, {
            title = "Preset: Unbox Dominus",
            button_text = "Send",
            callback = function()
                local _, m = sendFakeSystemChat("[SYSTEM] " .. LP.DisplayName .. " unboxed Dominus Empyreus (0.001%)!")
                toast(m)
            end,
        })
        gChat:create_button(nil, {
            title = "Preset: Admin Joined",
            button_text = "Send",
            callback = function()
                local _, m = sendFakeSystemChat("[SERVER] Developer " .. LP.DisplayName .. " has joined the server.")
                toast(m)
            end,
        })

        local gStats = personaTab:create_group("Leaderstats Editor", "right")
        local ls = LP:FindFirstChild("leaderstats")
        local avail = {}
        if ls then
            for _, ch in ipairs(ls:GetChildren()) do
                avail[#avail + 1] = ch.Name
            end
        end
        local statName, statVal = avail[1] or "", ""
        if #avail > 0 then
            gStats:create_dropdown(nil, {
                title = "Stat",
                options = avail,
                default = statName,
                callback = function(v)
                    statName = v
                end,
            })
        else
            gStats:create_label(nil, { title = "Leaderstats", text = "No leaderstats found in this game." })
        end
        gStats:create_textbox(nil, {
            title = "Fake Value",
            placeholder = "99999",
            callback = function(v)
                statVal = tostring(v or "")
            end,
        })
        gStats:create_button(nil, {
            title = "Apply Value",
            button_text = "Apply",
            callback = function()
                local _, m = spoofLeaderstat(statName, statVal)
                toast(m)
            end,
        })
        gStats:create_button(nil, {
            title = "Restore Real Stats",
            button_text = "Reset",
            callback = function()
                toast("restored " .. tostring(restoreLeaderstats()) .. " stats")
            end,
        })
    end

    -- Animations tab
    do
        local gPack = animTab:create_group("R15 Animation Packs", "left")
        local packNames = {}
        for _, p in ipairs(animPacks) do
            packNames[#packNames + 1] = p.name
        end
        gPack:create_dropdown(nil, {
            title = "Animation Pack",
            options = packNames,
            default = S.cfg.animPack or "Default",
            callback = function(v)
                local _, m = applyAnimPack(v)
                toast(m)
            end,
        })

        local gAnim = animTab:create_group("Custom Animation & Pose", "right")
        local animId = ""
        gAnim:create_textbox(nil, {
            title = "Animation ID",
            placeholder = "507771019",
            callback = function(v)
                animId = tostring(v or "")
            end,
        })
        slider(gAnim, "animSpeed", "Playback Speed", 0.2, 3.0, 0.05, false, "x", function(v)
            S.cfg.animSpeed = v
            if S.animTrack and not S.cfg.poseFreeze then
                pcall(function()
                    S.animTrack:AdjustSpeed(v)
                end)
            end
        end)
        gAnim:create_button(nil, {
            title = "Play Animation",
            button_text = "Play",
            callback = function()
                local _, m = playCustomAnim(animId)
                toast(m)
            end,
        })
        gAnim:create_button(nil, {
            title = "Stop Animation",
            button_text = "Stop",
            callback = function()
                stopCustomAnim()
                syncUiFromCfg()
                toast("stopped")
            end,
        })
        toggle(gAnim, "poseFreeze", "Freeze Pose", function(v)
            setPoseFreeze(v)
            toast("pose freeze " .. (v and "ON" or "off"))
        end, "Pause animation for screenshots")
        slider(gAnim, "poseFrac", "Frozen Pose Frame", 0.0, 1.0, 0.02, false, "", function(v)
            updatePoseFrame(v)
        end)
    end

    -- Scene tab
    do
        local gCam = sceneTab:create_group("Freecam & Orbit", "left")
        toggle(gCam, "freecam", "Freecam (Shift+P)", function(v)
            setFreecam(v)
            syncUiFromCfg()
        end, "WASD + Q/E + Right-Click look")
        slider(gCam, "freecamSpeed", "Freecam Speed", 10, 160, 1, true, "", function(v)
            S.cfg.freecamSpeed = v
        end)
        toggle(gCam, "orbitCam", "Auto Orbit Showcase", function(v)
            setOrbitCam(v)
            syncUiFromCfg()
        end, "360° camera around avatar")
        slider(gCam, "orbitSpeed", "Orbit Speed", 0.1, 2.5, 0.05, false, "", function(v)
            S.cfg.orbitSpeed = v
        end)
        slider(gCam, "orbitDist", "Orbit Distance", 5, 24, 1, true, " st", function(v)
            S.cfg.orbitDist = v
        end)

        local gSh = sceneTab:create_group("Shaders", "left")
        gSh:create_dropdown(nil, {
            title = "Color Grading",
            options = { "Default", "Warm", "Cyber", "Moody", "Vibrant", "Vintage" },
            default = "Default",
            callback = function(v)
                local _, m = applyShader(v)
                toast(m)
            end,
        })

        local gLight = sceneTab:create_group("Camera & Lighting", "right")
        toggle(gLight, "fovOn", "Override FOV", function(v)
            S.cfg.fovOn = v
            applyFov()
        end)
        slider(gLight, "fovVal", "FOV", 40, 120, 1, true, "", function(v)
            S.cfg.fovVal = math.floor(v + 0.5)
            if S.cfg.fovOn then
                applyFov()
            end
        end)
        toggle(gLight, "fullbright", "Fullbright", function(v)
            S.cfg.fullbright = v
            applyLighting()
        end)
        toggle(gLight, "noFog", "No Fog", function(v)
            S.cfg.noFog = v
            applyLighting()
        end)
        toggle(gLight, "clockOn", "Override Time of Day", function(v)
            S.cfg.clockOn = v
            applyLighting()
        end)
        slider(gLight, "clockVal", "Time of Day", 0, 24, 0.5, false, "h", function(v)
            S.cfg.clockVal = v
            if S.cfg.clockOn then
                applyLighting()
            end
        end)
        toggle(gLight, "cleanShot", "Clean Screenshot Mode", function(v)
            S.cfg.cleanShot = v
            applyCleanShot(v)
        end, "Hide game HUDs")
    end

    -- Utility tab
    do
        local gSess = utilTab:create_group("Session & Performance", "left")
        toggle(gSess, "antiAfk", "Anti-AFK", function(v)
            S.cfg.antiAfk = v
        end, "Prevent 20m idle kick")
        local fpsMap = { ["60"] = 60, ["120"] = 120, ["240"] = 240, ["Uncap"] = 0 }
        gSess:create_dropdown(nil, {
            title = "FPS Cap",
            options = { "60", "120", "240", "Uncap" },
            default = "Uncap",
            callback = function(v)
                if type(setfpscap) == "function" then
                    pcall(setfpscap, fpsMap[v] or 0)
                    toast("FPS cap: " .. v)
                else
                    toast("setfpscap unavailable")
                end
            end,
        })
        gSess:create_button(nil, {
            title = "Copy JobId",
            button_text = "Copy",
            callback = function()
                if type(setclipboard) == "function" then
                    pcall(setclipboard, tostring(game.JobId))
                    toast("copied JobId")
                else
                    toast("JobId: " .. tostring(game.JobId))
                end
            end,
        })
        gSess:create_button(nil, {
            title = "Rejoin Server",
            button_text = "Rejoin",
            callback = function()
                pcall(function()
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
                end)
            end,
        })

        local gCfg = utilTab:create_group("Config", "right")
        gCfg:create_button(nil, {
            title = "Save Config",
            button_text = "Save",
            callback = function()
                local _, m = saveConfig()
                toast("config: " .. m)
            end,
        })
        gCfg:create_button(nil, {
            title = "Load Config",
            button_text = "Load",
            callback = function()
                local _, m = loadConfig()
                toast("config: " .. m)
            end,
        })
        gSess:create_label(nil, { title = "PlaceId", text = tostring(game.PlaceId) })
    end
    ui:create_settings({
        version = "v" .. S.version:match("[%d.]+$"),
        description = "Client-side avatar, cosmetics, persona, animations, and cinematic showcase tools for any Roblox game.",
        notes = "Shift + P toggles freecam. All cosmetics, titles, auras, chat, and stat edits are client-side visuals only.",
    })
end

-- Lifecycle connections
conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed or UserInputService:GetFocusedTextBox() then
        return
    end
    local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
    if shift and input.KeyCode == Enum.KeyCode.P then
        setFreecam(not S.cfg.freecam)
        if syncUiFromCfg then
            syncUiFromCfg()
        end
    end
end))

conn(LP.CharacterAdded:Connect(function()
    S.korbloxOrig = nil
    S.headlessOrig = nil
    S.faceOrig = nil
    S.shirtOrig = nil
    S.pantsOrig = nil
    S.skinOrig = nil
    S.origDispName = nil
    S.origAnimIds = nil
    task.wait(0.6)
    if not alive() then
        return
    end
    reapplyLocalCosmetics()
    if S.cfg.animPack ~= "Default" then
        pcall(applyAnimPack, S.cfg.animPack)
    end
end))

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

conn(RunService.Heartbeat:Connect(function()
    if not alive() then
        return
    end
    if S.cfg.tagOn and colorPalette[S.cfg.tagColorIdx] and not colorPalette[S.cfg.tagColorIdx].c then
        syncTag()
    end
    if
        (S.cfg.auraOn or S.cfg.trailOn)
        and colorPalette[S.cfg.auraColorIdx]
        and not colorPalette[S.cfg.auraColorIdx].c
    then
        if S.cfg.auraOn then
            syncAura()
        end
        if S.cfg.trailOn then
            syncTrail()
        end
    end
end))

S.unload = function()
    if S.dead then
        return
    end
    S.dead = true
    pcall(stopFreecam)
    pcall(stopOrbitCam)
    pcall(stopCustomAnim)
    pcall(function()
        applyKorblox(false)
    end)
    pcall(function()
        applyHeadless(false)
    end)
    pcall(function()
        applyFace("")
    end)
    pcall(function()
        applyClothing("Shirt", "")
        applyClothing("Pants", "")
    end)
    pcall(function()
        applySkinTone(nil)
    end)
    pcall(clearAddedAccessories)
    pcall(clearTag)
    pcall(function()
        S.cfg.verified = false
        applyDisplayName("")
    end)
    pcall(clearAura)
    pcall(clearTrail)
    pcall(clearShader)
    pcall(restoreLeaderstats)
    pcall(function()
        S.cfg.fullbright, S.cfg.noFog, S.cfg.clockOn = false, false, false
        applyLighting()
    end)
    pcall(function()
        S.cfg.fovOn = false
        applyFov()
    end)
    pcall(function()
        applyCleanShot(false)
    end)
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
    applyKorblox = applyKorblox,
    applyHeadless = applyHeadless,
    applyFace = applyFace,
    applyClothing = applyClothing,
    applySkinTone = applySkinTone,
    applyOutfitPreset = applyOutfitPreset,
    morphToUser = morphToUser,
    restoreAvatar = restoreAvatar,
    equipAssetId = equipAssetId,
    clearAddedAccessories = clearAddedAccessories,
    sendFakeSystemChat = sendFakeSystemChat,
    sendFakeBubble = sendFakeBubble,
    spoofLeaderstat = spoofLeaderstat,
    restoreLeaderstats = restoreLeaderstats,
    applyAnimPack = applyAnimPack,
    playCustomAnim = playCustomAnim,
    stopCustomAnim = stopCustomAnim,
    setPoseFreeze = setPoseFreeze,
    setFreecam = setFreecam,
    setOrbitCam = setOrbitCam,
    applyShader = applyShader,
    saveConfig = saveConfig,
    loadConfig = loadConfig,
    unload = S.unload,
}

pcall(loadConfig)
say("hub ready v2.0 (generation " .. tostring(myGen) .. ")")
return { version = S.version, unload = S.unload }
