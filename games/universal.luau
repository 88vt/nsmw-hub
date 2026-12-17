-- NSMW · Universal (LARP & Cosmetics Suite)
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local HttpService      = game:GetService("HttpService")
local TeleportService  = game:GetService("TeleportService")
local TextChatService  = game:GetService("TextChatService")
local StarterGui       = game:GetService("StarterGui")
local ChatService      = game:GetService("Chat")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then return "NSMW UNIVERSAL: no LocalPlayer" end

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
local MYGEN = S.gen

local function say(msg, kind)
    print((kind == "warn" and "[universal:warn] " or "[universal] ") .. tostring(msg))
end

local function alive()
    return not S.dead and S.gen == MYGEN
end

local function conn(c)
    S.conns[#S.conns + 1] = c
    return c
end

local function char() return LP.Character end
local function humOf(c) return c and c:FindFirstChildOfClass("Humanoid") or nil end
local function rootOf(c) return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil end

-- ── Presets ───────────────────────────────────────────────────────────────────

local COLORS = {
    { name = "Gold",    c = Color3.fromRGB(255, 210, 70) },
    { name = "Crimson", c = Color3.fromRGB(255, 75, 85) },
    { name = "Cyan",    c = Color3.fromRGB(80, 225, 255) },
    { name = "Purple",  c = Color3.fromRGB(190, 115, 255) },
    { name = "Emerald", c = Color3.fromRGB(90, 240, 145) },
    { name = "White",   c = Color3.fromRGB(245, 245, 250) },
    { name = "Rainbow", c = nil },
}

local function currentColor(idx)
    local item = COLORS[idx] or COLORS[1]
    if item.c then return item.c end
    return Color3.fromHSV((os.clock() * 0.25) % 1, 0.85, 1)
end

local ACC_PRESETS = {
    { name = "Dominus Empyreus",  id = 21070012 },
    { name = "Dominus Frigidus",  id = 48545806 },
    { name = "Dominus Aureus",    id = 138932314 },
    { name = "Domino Crown",      id = 1031429 },
    { name = "Valkyrie Helm",     id = 1365767 },
    { name = "Violet Valkyrie",   id = 1402432199 },
    { name = "Ice Valkyrie",      id = 4390891467 },
    { name = "Blackvalk",         id = 124730194 },
    { name = "Sparkle Fedora",    id = 1285307 },
    { name = "Bluesteel Fedora",  id = 98346834 },
    { name = "Clockwork Shades",  id = 11748356 },
    { name = "Fiery Horns",       id = 215718515 },
}

local FACE_PRESETS = {
    { name = "Super Happy",    id = "494290547" },
    { name = "Playful Vamp",   id = "2409281591" },
    { name = "Stitchface",     id = "8329438" },
    { name = "Prankster",      id = "20052028" },
    { name = "Beast Mode",     id = "127959433" },
    { name = "Yum!",           id = "26018945" },
}

local SKIN_PRESETS = {
    { name = "Light",      c = Color3.fromRGB(245, 205, 175) },
    { name = "Warm",       c = Color3.fromRGB(224, 172, 130) },
    { name = "Tan",        c = Color3.fromRGB(185, 130, 90) },
    { name = "Dark",       c = Color3.fromRGB(110, 72, 48) },
    { name = "Pale",       c = Color3.fromRGB(240, 238, 245) },
    { name = "Obsidian",   c = Color3.fromRGB(32, 34, 42) },
}

local ANIM_PACKS = {
    { name = "Default",    idle = nil },
    { name = "Toy",        idle = "782841498",  walk = "782843345",  run = "782842708",  jump = "782847020",  fall = "782846423" },
    { name = "Ninja",      idle = "656117400",  walk = "656121766",  run = "656118852",  jump = "656117878",  fall = "656115606" },
    { name = "Robot",      idle = "616088211",  walk = "616095330",  run = "616091570",  jump = "616090535",  fall = "616087089" },
    { name = "Zombie",     idle = "616158929",  walk = "616168032",  run = "616163682",  jump = "616161997",  fall = "616157476" },
    { name = "Vampire",    idle = "1083445855", walk = "1083473930", run = "1083462077", jump = "1083455352", fall = "1083443587" },
    { name = "Levitation", idle = "616006778",  walk = "616013216",  run = "616010382",  jump = "616008936",  fall = "616005863" },
    { name = "Mage",       idle = "707742142",  walk = "707897309",  run = "707861613",  jump = "707853694",  fall = "707829716" },
    { name = "Stylish",    idle = "616136790",  walk = "616146177",  run = "616140816",  jump = "616139451",  fall = "616134815" },
    { name = "Superhero",  idle = "616111295",  walk = "616122287",  run = "616117076",  jump = "616115533",  fall = "616108001" },
    { name = "Cartoon",    idle = "742637544",  walk = "742640026",  run = "742638842",  jump = "742637942",  fall = "742637151" },
    { name = "Bubbly",     idle = "910004836",  walk = "910034870",  run = "910025107",  jump = "910016857",  fall = "910001910" },
}

local SHADERS = {
    Default = nil,
    Warm = {
        tint = Color3.fromRGB(255, 236, 212), sat = 0.18, contrast = 0.12, bright = 0.03,
        bloom = 0.35, bloomSize = 22, sun = 0.12,
    },
    Cyber = {
        tint = Color3.fromRGB(215, 228, 255), sat = 0.35, contrast = 0.22, bright = -0.02,
        bloom = 0.65, bloomSize = 28, sun = 0.0,
    },
    Moody = {
        tint = Color3.fromRGB(195, 205, 225), sat = -0.22, contrast = 0.28, bright = -0.08,
        bloom = 0.25, bloomSize = 18, sun = 0.05,
    },
    Vibrant = {
        tint = Color3.fromRGB(255, 250, 245), sat = 0.42, contrast = 0.16, bright = 0.04,
        bloom = 0.45, bloomSize = 24, sun = 0.16,
    },
    Vintage = {
        tint = Color3.fromRGB(248, 232, 198), sat = -0.35, contrast = 0.10, bright = 0.0,
        bloom = 0.20, bloomSize = 16, sun = 0.08,
    },
}

-- ── Avatar Cosmetics ──────────────────────────────────────────────────────────

local function applyKorblox(on)
    local c = char()
    if not c then return end
    if on then
        local rUpper = c:FindFirstChild("RightUpperLeg")
        local rLower = c:FindFirstChild("RightLowerLeg")
        local rFoot  = c:FindFirstChild("RightFoot")
        local rLeg   = c:FindFirstChild("Right Leg")
        if rUpper and rUpper:IsA("MeshPart") then
            if not S.korbloxOrig then
                S.korbloxOrig = {
                    r15 = true, meshId = rUpper.MeshId, texId = rUpper.TextureID,
                    lowerT = rLower and rLower.Transparency or 0,
                    footT = rFoot and rFoot.Transparency or 0,
                }
            end
            pcall(function()
                rUpper.MeshId = "rbxassetid://101851696"
                rUpper.TextureID = "rbxassetid://101851254"
                if rLower then rLower.Transparency = 1 end
                if rFoot then rFoot.Transparency = 1 end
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
            local rFoot  = c:FindFirstChild("RightFoot")
            pcall(function()
                if rUpper and rUpper:IsA("MeshPart") then
                    rUpper.MeshId = o.meshId
                    rUpper.TextureID = o.texId
                end
                if rLower then rLower.Transparency = o.lowerT end
                if rFoot then rFoot.Transparency = o.footT end
            end)
        else
            local rLeg = c:FindFirstChild("Right Leg")
            if rLeg then
                local sm = rLeg:FindFirstChild("NSMW_Korblox")
                if sm then pcall(function() sm:Destroy() end) end
                pcall(function() rLeg.Transparency = o.transp end)
            end
        end
    end
end

local function applyHeadless(on)
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not (head and head:IsA("BasePart")) then return end
    if on then
        if not S.headlessOrig then
            local faces = {}
            for _, d in ipairs(head:GetChildren()) do
                if d:IsA("Decal") then faces[d] = d.Transparency end
            end
            S.headlessOrig = { transp = head.Transparency, faces = faces }
        end
        pcall(function()
            head.Transparency = 1
            for _, d in ipairs(head:GetChildren()) do
                if d:IsA("Decal") then d.Transparency = 1 end
            end
        end)
    elseif S.headlessOrig then
        local o = S.headlessOrig
        S.headlessOrig = nil
        pcall(function()
            head.Transparency = o.transp
            for d, t in pairs(o.faces) do
                if d and d.Parent then d.Transparency = t end
            end
        end)
    end
end

local function applyFace(idText)
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not head then return false, "no head" end
    local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
    local digits = tostring(idText or ""):match("%d+")
    if not digits then
        if S.faceOrig ~= nil and face then
            pcall(function() face.Texture = S.faceOrig end)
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
    if S.faceOrig == nil then S.faceOrig = face.Texture end
    S.cfg.faceId = digits
    pcall(function()
        face.Texture = "rbxthumb://type=Asset&id=" .. digits .. "&w=420&h=420"
    end)
    return true, "face set: " .. digits
end

local function applyClothing(kind, idText)
    local c = char()
    if not c then return false, "no character" end
    local isShirt = (kind == "Shirt")
    local digits = tostring(idText or ""):match("%d+")
    local obj = c:FindFirstChildOfClass(kind)
    local origKey = isShirt and "shirtOrig" or "pantsOrig"
    local cfgKey = isShirt and "shirtId" or "pantsId"
    local prop = isShirt and "ShirtTemplate" or "PantsTemplate"

    if not digits then
        if S[origKey] ~= nil and obj then
            pcall(function() obj[prop] = S[origKey] end)
            S[origKey] = nil
        end
        S.cfg[cfgKey] = ""
        return true, kind .. " restored"
    end
    if not obj then
        obj = Instance.new(kind)
        obj.Parent = c
    end
    if S[origKey] == nil then S[origKey] = obj[prop] end
    S.cfg[cfgKey] = digits
    pcall(function() obj[prop] = "rbxassetid://" .. digits end)
    return true, kind .. " set: " .. digits
end

local function applySkinTone(col)
    local c = char()
    if not c then return false, "no character" end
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
                if part and part.Parent then pcall(function() part.Color = oldCol end) end
            end
            S.skinOrig = nil
        end
        return true, "skin tone restored"
    end
    if not S.skinOrig then
        local parts = {}
        for _, p in ipairs(c:GetChildren()) do
            if p:IsA("BasePart") then parts[p] = p.Color end
        end
        S.skinOrig = {
            parts = parts,
            bc = bc and {
                h = bc.HeadColor3, t = bc.TorsoColor3,
                la = bc.LeftArmColor3, ra = bc.RightArmColor3,
                ll = bc.LeftLegColor3, rl = bc.RightLegColor3,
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
        if p:IsA("BasePart") then pcall(function() p.Color = col end) end
    end
    return true, "skin tone applied"
end

local function applyScale()
    local h = humOf(char())
    if not h then return end
    local function setNum(name, val)
        local obj = h:FindFirstChild(name)
        if obj and obj:IsA("NumberValue") then pcall(function() obj.Value = val end) end
    end
    setNum("BodyHeightScale", S.cfg.scaleH)
    setNum("BodyWidthScale", S.cfg.scaleW)
    setNum("BodyDepthScale", S.cfg.scaleW)
    setNum("HeadScale", S.cfg.scaleHead)
end

local function weldAccessory(c, obj)
    local handle = obj:FindFirstChild("Handle")
    if not (handle and handle:IsA("BasePart")) then return false end
    for _, d in ipairs(obj:GetDescendants()) do
        if d:IsA("BasePart") then
            d.CanCollide = false; d.CanTouch = false; d.CanQuery = false
            d.Massless = true; d.Anchored = false
        elseif d:IsA("Camera") then
            pcall(function() d:Destroy() end)
        end
    end
    obj.Parent = c

    local accAtt = handle:FindFirstChildOfClass("Attachment")
    local charAtt = accAtt and c:FindFirstChild(accAtt.Name, true)
    local targetPart = (charAtt and charAtt:IsA("Attachment") and charAtt.Parent and charAtt.Parent:IsA("BasePart"))
        and charAtt.Parent or c:FindFirstChild("Head")
    if not targetPart then return false end

    local oldW = handle:FindFirstChild("AccessoryWeld")
    if oldW then pcall(function() oldW:Destroy() end) end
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
    if not (obj and obj.Parent) then return end
    local base = S.accBase[obj]
    local handle = obj:FindFirstChild("Handle")
    local w = handle and handle:FindFirstChild("AccessoryWeld")
    if not (base and handle and w) then return end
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
    if not id then return false, "invalid asset id" end
    local c = char()
    if not c then return false, "no character" end
    local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(id)) end)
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
                pcall(function() obj:Destroy() end)
            end
        else
            pcall(function() obj:Destroy() end)
        end
    end
    if added == 0 then return false, "asset is not an Accessory/Hat" end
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
            pcall(function() obj:Destroy() end)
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
    if S.cfg.korblox then S.korbloxOrig = nil; applyKorblox(true) end
    if S.cfg.headless then S.headlessOrig = nil; applyHeadless(true) end
    if S.cfg.faceId ~= "" then S.faceOrig = nil; applyFace(S.cfg.faceId) end
    if S.cfg.shirtId ~= "" then S.shirtOrig = nil; applyClothing("Shirt", S.cfg.shirtId) end
    if S.cfg.pantsId ~= "" then S.pantsOrig = nil; applyClothing("Pants", S.cfg.pantsId) end
    if #S.addedAccIds > 0 then
        local keep = table.clone(S.addedAccIds)
        for _, obj in ipairs(S.addedAccs) do pcall(function() obj:Destroy() end) end
        S.addedAccs = {}
        S.accBase = {}
        for _, id in ipairs(keep) do pcall(equipAssetId, id, true) end
    end
    applyScale()
    if syncTag then syncTag() end
    if applyDisplayName and (S.cfg.dispName ~= "" or S.cfg.verified) then applyDisplayName(S.cfg.dispName) end
    if syncAura then syncAura() end
    if syncTrail then syncTrail() end
end

local function morphToUser(query)
    local c = char()
    if not c then return false, "no character" end
    local raw = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if raw == "" then return false, "enter username or userid" end
    local uid = tonumber(raw)
    if not uid then
        local okId, res = pcall(function() return Players:GetUserIdFromNameAsync(raw) end)
        if not okId or not res then return false, "user not found" end
        uid = res
    end

    local okA, app = pcall(function() return Players:GetCharacterAppearanceAsync(uid) end)
    if not okA or not app then return false, "failed to load appearance" end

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
        if fc then saved.face = fc.Texture end
        S.origMorph = saved
    end

    for _, ch in ipairs(c:GetChildren()) do
        if ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
            pcall(function() ch:Destroy() end)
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
            pcall(function() cur.ShirtTemplate = item.ShirtTemplate end)
        elseif item:IsA("Pants") then
            local cur = c:FindFirstChildOfClass("Pants") or Instance.new("Pants", c)
            pcall(function() cur.PantsTemplate = item.PantsTemplate end)
        elseif item:IsA("BodyColors") then
            local cur = c:FindFirstChildOfClass("BodyColors")
            if cur then pcall(function() cur:Destroy() end) end
            item.Parent = c
        elseif item:IsA("Decal") and item.Name:lower() == "face" then
            local hd = c:FindFirstChild("Head")
            local fc = hd and (hd:FindFirstChild("face") or hd:FindFirstChildOfClass("Decal"))
            if fc then pcall(function() fc.Texture = item.Texture end) end
        end
    end
    pcall(function() app:Destroy() end)
    task.delay(0.15, function() if alive() then reapplyLocalCosmetics() end end)
    return true, "morphed to " .. tostring(raw)
end

local function restoreAvatar()
    local c = char()
    if not c or not S.origMorph then return false, "nothing to restore" end
    local saved = S.origMorph
    S.origMorph = nil
    for _, ch in ipairs(c:GetChildren()) do
        if ch:IsA("Accessory") or ch:IsA("Hat") or ch:IsA("Accoutrement") then
            pcall(function() ch:Destroy() end)
        end
    end
    S.addedAccs = {}
    S.accBase = {}
    for _, acc in ipairs(saved.accs) do
        weldAccessory(c, acc:Clone())
    end
    if saved.shirt then
        local cur = c:FindFirstChildOfClass("Shirt") or Instance.new("Shirt", c)
        pcall(function() cur.ShirtTemplate = saved.shirt end)
    end
    if saved.pants then
        local cur = c:FindFirstChildOfClass("Pants") or Instance.new("Pants", c)
        pcall(function() cur.PantsTemplate = saved.pants end)
    end
    if saved.bc then
        local cur = c:FindFirstChildOfClass("BodyColors")
        if cur then pcall(function() cur:Destroy() end) end
        saved.bc:Clone().Parent = c
    end
    if saved.face then
        local hd = c:FindFirstChild("Head")
        local fc = hd and (hd:FindFirstChild("face") or hd:FindFirstChildOfClass("Decal"))
        if fc then pcall(function() fc.Texture = saved.face end) end
    end
    return true, "avatar restored"
end

-- ── Persona: Overhead Tag, Verified Badge, Fake Chat, Leaderstats, Aura ──────

local function clearTag()
    if S.tagGui then
        pcall(function() S.tagGui:Destroy() end)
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
    if not head then return end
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
        if S.cfg.verified then txt = txt .. " \u{E000}" end
        lbl.Text = txt
        lbl.TextColor3 = currentColor(S.cfg.tagColorIdx)
    end
end

applyDisplayName = function(name)
    local h = humOf(char())
    if not h then return end
    if name == "" and not S.cfg.verified then
        if S.origDispName ~= nil then
            pcall(function() h.DisplayName = S.origDispName end)
            S.origDispName = nil
        end
        return
    end
    if S.origDispName == nil then S.origDispName = h.DisplayName end
    local base = (name ~= "" and name) or S.origDispName or LP.DisplayName
    local final = S.cfg.verified and (base .. " \u{E000}") or base
    pcall(function() h.DisplayName = final end)
end

local function sendFakeSystemChat(msg)
    local text = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false, "enter message first" end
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
    if text == "" then return false, "enter message first" end
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if not head then return false, "no character head" end
    local ok = pcall(function() TextChatService:DisplayBubble(head, text) end)
    if not ok then
        ok = pcall(function() ChatService:Chat(head, text, Enum.ChatColor.White) end)
    end
    return ok, ok and "bubble shown" or "bubble unavailable"
end

local function clearAura()
    for _, o in ipairs(S.auraObjs) do pcall(function() o:Destroy() end) end
    S.auraObjs = {}
end

syncAura = function()
    if not S.cfg.auraOn then clearAura(); return end
    local c = char()
    local root = rootOf(c)
    if not (c and root) then return end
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
        if hl and hl:IsA("Highlight") then hl.FillColor = col; hl.OutlineColor = col end
        if pe and pe:IsA("ParticleEmitter") then pe.Color = ColorSequence.new(col) end
    end
end

local function clearTrail()
    for _, o in ipairs(S.trailObjs) do pcall(function() o:Destroy() end) end
    S.trailObjs = {}
end

syncTrail = function()
    if not S.cfg.trailOn then clearTrail(); return end
    local root = rootOf(char())
    if not root then return end
    local col = currentColor(S.cfg.auraColorIdx)
    if #S.trailObjs == 0 or not S.trailObjs[1].Parent then
        clearTrail()
        local a0 = Instance.new("Attachment")
        a0.Position = Vector3.new(0, 1.2, 0); a0.Parent = root
        local a1 = Instance.new("Attachment")
        a1.Position = Vector3.new(0, -1.2, 0); a1.Parent = root
        local tr = Instance.new("Trail")
        tr.Attachment0 = a0; tr.Attachment1 = a1
        tr.Lifetime = 0.45; tr.LightEmission = 0.85
        tr.Color = ColorSequence.new(col)
        tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
        tr.Parent = root
        S.trailObjs = { a0, a1, tr }
    else
        local tr = S.trailObjs[3]
        if tr and tr:IsA("Trail") then tr.Color = ColorSequence.new(col) end
    end
end

local function spoofLeaderstat(statName, valText)
    local ls = LP:FindFirstChild("leaderstats")
    if not ls then return false, "no leaderstats in this game" end
    local obj = ls:FindFirstChild(statName)
    if not obj then return false, "stat not found: " .. tostring(statName) end
    if S.origStats[obj] == nil then S.origStats[obj] = obj.Value end
    if obj:IsA("IntValue") or obj:IsA("NumberValue") then
        local n = tonumber(valText)
        if not n then return false, "enter a number" end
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
            pcall(function() obj.Value = orig end)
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
                    if tr.Length > 0 then tr.TimePosition = tr.Length * S.cfg.poseFrac end
                end)
            end
        end
    else
        for tr, origSpd in pairs(S.frozenTracks) do
            pcall(function() tr:AdjustSpeed(origSpd or 1) end)
        end
        S.frozenTracks = {}
    end
end

local function updatePoseFrame(frac)
    S.cfg.poseFrac = frac
    if not S.cfg.poseFreeze then return end
    for tr in pairs(S.frozenTracks) do
        pcall(function()
            if tr.Length > 0 then tr.TimePosition = tr.Length * frac end
        end)
    end
end

local function stopCustomAnim()
    if S.cfg.poseFreeze then setPoseFreeze(false) end
    if S.animTrack then
        pcall(function() S.animTrack:Stop(0.15) end)
        pcall(function() S.animTrack:Destroy() end)
        S.animTrack = nil
    end
end

local function playCustomAnim(idText)
    local id = tostring(idText or ""):match("%d+")
    if not id then return false, "enter an animation id" end
    local h = humOf(char())
    local an = h and h:FindFirstChildOfClass("Animator")
    if not an then return false, "no animator" end
    stopCustomAnim()
    local anim = Instance.new("Animation")
    anim.AnimationId = "rbxassetid://" .. id
    local ok, tr = pcall(function() return an:LoadAnimation(anim) end)
    pcall(function() anim:Destroy() end)
    if not ok or not tr then return false, "failed to load animation" end
    tr.Looped = true
    tr.Priority = Enum.AnimationPriority.Action
    tr:Play(0.15)
    pcall(function() tr:AdjustSpeed(S.cfg.animSpeed) end)
    S.animTrack = tr
    return true, "playing " .. id
end

local function applyAnimPack(packName)
    local c = char()
    local animate = c and c:FindFirstChild("Animate")
    if not animate then return false, "no Animate script" end

    local function readAnim(folderName, childName)
        local f = animate:FindFirstChild(folderName)
        return f and (f:FindFirstChild(childName) or f:FindFirstChildOfClass("Animation"))
    end

    if not S.origAnimIds then
        S.origAnimIds = {}
        for _, pair in ipairs({
            { "idle", "Animation1" }, { "idle", "Animation2" },
            { "walk", "WalkAnim" }, { "run", "RunAnim" },
            { "jump", "JumpAnim" }, { "fall", "FallAnim" },
        }) do
            local a = readAnim(pair[1], pair[2])
            if a then S.origAnimIds[pair[1] .. "." .. pair[2]] = a.AnimationId end
        end
    end

    if packName == "Default" then
        for key, oldId in pairs(S.origAnimIds) do
            local fName, cName = key:match("^([^%.]+)%.(.+)$")
            local a = readAnim(fName, cName)
            if a then pcall(function() a.AnimationId = oldId end) end
        end
        S.cfg.animPack = "Default"
        return true, "animations restored"
    end

    local pack = nil
    for _, p in ipairs(ANIM_PACKS) do
        if p.name == packName then pack = p; break end
    end
    if not pack or not pack.idle then return false, "unknown pack" end

    for _, m in ipairs({
        { "idle", "Animation1", pack.idle }, { "idle", "Animation2", pack.idle },
        { "walk", "WalkAnim", pack.walk }, { "run", "RunAnim", pack.run },
        { "jump", "JumpAnim", pack.jump }, { "fall", "FallAnim", pack.fall },
    }) do
        local a = readAnim(m[1], m[2])
        if a and m[3] then pcall(function() a.AnimationId = "rbxassetid://" .. m[3] end) end
    end
    S.cfg.animPack = packName
    return true, "pack: " .. packName
end

-- ── Camera & Scene (Freecam, Orbit Cam, Shaders, Lighting, FOV, Clean Shot) ──

local function stopOrbitCam()
    if S.orbitConn then
        pcall(function() S.orbitConn:Disconnect() end)
        S.orbitConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam and S.orbitOrigType then
        pcall(function() cam.CameraType = S.orbitOrigType end)
        S.orbitOrigType = nil
    end
    S.cfg.orbitCam = false
end

local function stopFreecam()
    if S.fcConn then
        pcall(function() S.fcConn:Disconnect() end)
        S.fcConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam and S.fcOrigType then
        pcall(function() cam.CameraType = S.fcOrigType end)
        S.fcOrigType = nil
    end
    local r = rootOf(char())
    if r then pcall(function() r.Anchored = false end) end
    S.cfg.freecam = false
end

local function setOrbitCam(on)
    if not on then stopOrbitCam(); return end
    if S.cfg.freecam then stopFreecam() end
    local cam = workspace.CurrentCamera
    if not cam then return end
    S.cfg.orbitCam = true
    S.orbitOrigType = cam.CameraType
    S.orbitAngle = 0
    cam.CameraType = Enum.CameraType.Scriptable

    if S.orbitConn then pcall(function() S.orbitConn:Disconnect() end) end
    S.orbitConn = RunService.RenderStepped:Connect(function(dt)
        if S.dead or not S.cfg.orbitCam then stopOrbitCam(); return end
        local cCam = workspace.CurrentCamera
        local r = rootOf(char())
        if not (cCam and r) then return end
        S.orbitAngle = S.orbitAngle + dt * S.cfg.orbitSpeed
        local focus = r.Position + Vector3.new(0, 1.5, 0)
        local d = S.cfg.orbitDist
        local offset = Vector3.new(math.cos(S.orbitAngle) * d, d * 0.28, math.sin(S.orbitAngle) * d)
        cCam.CFrame = CFrame.lookAt(focus + offset, focus)
    end)
end

local function setFreecam(on)
    if not on then stopFreecam(); return end
    if S.cfg.orbitCam then stopOrbitCam() end
    local cam = workspace.CurrentCamera
    if not cam then return end
    S.cfg.freecam = true
    S.fcOrigType = cam.CameraType
    S.fcPos = cam.CFrame.Position
    local _, yaw, _ = cam.CFrame:ToEulerAnglesYXZ()
    local pitch = math.asin(math.clamp(cam.CFrame.LookVector.Y, -0.99, 0.99))
    S.fcYaw, S.fcPitch = yaw, pitch
    cam.CameraType = Enum.CameraType.Scriptable
    local r = rootOf(char())
    if r then pcall(function() r.Anchored = true end) end

    if S.fcConn then pcall(function() S.fcConn:Disconnect() end) end
    S.fcConn = RunService.RenderStepped:Connect(function(dt)
        if S.dead or not S.cfg.freecam then stopFreecam(); return end
        local cCam = workspace.CurrentCamera
        if not cCam then return end
        if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            local delta = UserInputService:GetMouseDelta()
            S.fcYaw = S.fcYaw - delta.X * 0.004
            S.fcPitch = math.clamp(S.fcPitch - delta.Y * 0.004, -1.45, 1.45)
        end
        local rot = CFrame.fromEulerAnglesYXZ(S.fcPitch, S.fcYaw, 0)
        local move = Vector3.zero
        if not UserInputService:GetFocusedTextBox() then
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then move = move + rot.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then move = move - rot.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then move = move + rot.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then move = move - rot.RightVector end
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
    for _, o in ipairs(S.shaderObjs) do pcall(function() o:Destroy() end) end
    S.shaderObjs = {}
end

local function applyShader(name)
    clearShader()
    S.cfg.shader = name or "Default"
    local p = SHADERS[S.cfg.shader]
    if not p then return true, "shader: Default" end
    local cc = Instance.new("ColorCorrectionEffect")
    cc.Name = "NSMW_CC"
    cc.TintColor = p.tint; cc.Saturation = p.sat; cc.Contrast = p.contrast; cc.Brightness = p.bright
    cc.Parent = Lighting
    local bl = Instance.new("BloomEffect")
    bl.Name = "NSMW_Bloom"
    bl.Intensity = p.bloom; bl.Size = p.bloomSize; bl.Threshold = 1.1
    bl.Parent = Lighting
    S.shaderObjs = { cc, bl }
    if p.sun > 0 then
        local sr = Instance.new("SunRaysEffect")
        sr.Name = "NSMW_SunRays"
        sr.Intensity = p.sun; sr.Spread = 0.7
        sr.Parent = Lighting
        S.shaderObjs[3] = sr
    end
    return true, "shader: " .. S.cfg.shader
end

local function applyLighting()
    if S.cfg.fullbright then
        if not S.fbOrig then
            S.fbOrig = {
                Brightness = Lighting.Brightness, Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient, GlobalShadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.2
            Lighting.Ambient = Color3.fromRGB(175, 175, 175)
            Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
            Lighting.GlobalShadows = false
        end)
    elseif S.fbOrig then
        local o = S.fbOrig; S.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness; Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient; Lighting.GlobalShadows = o.GlobalShadows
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

    if S.cfg.clockOn then
        if S.clockOrig == nil then S.clockOrig = Lighting.ClockTime end
        pcall(function() Lighting.ClockTime = S.cfg.clockVal end)
    elseif S.clockOrig ~= nil then
        local o = S.clockOrig; S.clockOrig = nil
        pcall(function() Lighting.ClockTime = o end)
    end
end

local function applyFov()
    local cam = workspace.CurrentCamera
    if not cam then return end
    if S.cfg.fovOn then
        if S.fovOrig == nil then S.fovOrig = cam.FieldOfView end
        pcall(function() cam.FieldOfView = S.cfg.fovVal end)
    elseif S.fovOrig ~= nil then
        local o = S.fovOrig; S.fovOrig = nil
        pcall(function() cam.FieldOfView = o end)
    end
end

local function applyCleanShot(on)
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    if on then
        for _, g in ipairs(pg:GetChildren()) do
            if g:IsA("ScreenGui") and g.Name ~= "DepsoImGui" and g.Name ~= "NSMW_Splash" and g.Enabled then
                S.hiddenGuis[g] = true
                pcall(function() g.Enabled = false end)
            end
        end
    else
        for g in pairs(S.hiddenGuis) do
            if g and g.Parent then pcall(function() g.Enabled = true end) end
        end
        S.hiddenGuis = {}
    end
end

-- ── 1-Click LARP Outfit Presets ───────────────────────────────────────────────

local syncUiFromCfg

local function applyOutfitPreset(kind)
    clearAddedAccessories()
    if kind == "RichOG" then
        S.cfg.korblox = true; S.cfg.headless = true
        S.cfg.auraOn = true; S.cfg.auraColorIdx = 1; S.cfg.trailOn = true
        applyKorblox(true); applyHeadless(true)
        equipAssetId(21070012) -- Dominus Empyreus
        syncAura(); syncTrail()
    elseif kind == "VioletValk" then
        S.cfg.korblox = true; S.cfg.headless = false
        S.cfg.auraOn = true; S.cfg.auraColorIdx = 4; S.cfg.trailOn = true
        applyKorblox(true); applyHeadless(false)
        applyFace("494290547")
        equipAssetId(1402432199) -- Violet Valkyrie
        syncAura(); syncTrail()
    elseif kind == "Classic2012" then
        S.cfg.korblox = false; S.cfg.headless = false
        applyKorblox(false); applyHeadless(false)
        applyFace("20052028")
        equipAssetId(1285307)  -- Sparkle Fedora
        equipAssetId(11748356) -- Clockwork Shades
    elseif kind == "DevAdmin" then
        S.cfg.tagOn = true; S.cfg.tagText = "[DEV]"; S.cfg.tagColorIdx = 1; S.cfg.verified = true
        S.cfg.auraOn = true; S.cfg.auraColorIdx = 3; S.cfg.trailOn = true
        syncTag(); applyDisplayName(S.cfg.dispName); syncAura(); syncTrail()
    end
    if syncUiFromCfg then syncUiFromCfg() end
    return true, "outfit applied: " .. kind
end

-- ── Config Persistence ────────────────────────────────────────────────────────

local CFG_FILE = "nsmw_universal.json"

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
    S.cfg.freecam, S.cfg.orbitCam, S.cfg.cleanShot, S.cfg.poseFreeze = false, false, false, false
    applyKorblox(S.cfg.korblox)
    applyHeadless(S.cfg.headless)
    if S.cfg.faceId ~= "" then applyFace(S.cfg.faceId) end
    if S.cfg.shirtId ~= "" then applyClothing("Shirt", S.cfg.shirtId) end
    if S.cfg.pantsId ~= "" then applyClothing("Pants", S.cfg.pantsId) end
    applyScale()
    syncTag()
    applyDisplayName(S.cfg.dispName)
    syncAura()
    syncTrail()
    if S.cfg.animPack ~= "Default" then pcall(applyAnimPack, S.cfg.animPack) end
    applyShader(S.cfg.shader)
    applyLighting()
    applyFov()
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
        game = "Universal · LARP",
        width = 650,
        height = 550,
    })
    S.window = Window

    local T = {
        Avatar  = Window:CreateTab({ Name = "Avatar" }),
        Persona = Window:CreateTab({ Name = "Persona" }),
        Anim    = Window:CreateTab({ Name = "Anims" }),
        Scene   = Window:CreateTab({ Name = "Scene" }),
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
                pcall(function()
                    if type(w.SetValue) == "function" then w:SetValue(S.cfg[k]) end
                end)
            end
        end
        BUILDING = false
    end

    -- Tab 1: Avatar
    local function buildAvatarTab()
        local tab = T.Avatar
        tab:Separator({ Text = "NSMW  |  Universal Avatar & LARP Cosmetics" })
        local _, setAvStatus = lbl(tab, "client-side visual cosmetics")

        local s0 = sec(tab, "1-Click LARP Outfits", true)
        local oRow = s0:Row()
        for _, p in ipairs({
            { label = "Rich OG", key = "RichOG" },
            { label = "Violet Valk", key = "VioletValk" },
            { label = "Classic 2012", key = "Classic2012" },
            { label = "Dev / Admin", key = "DevAdmin" },
        }) do
            btn(oRow, { Text = p.label, Callback = function()
                local _, msg = applyOutfitPreset(p.key); setAvStatus(msg)
            end })
        end

        local s1 = sec(tab, "Body Cosmetics (Auto-reapply on respawn)", true)
        chk(s1, "korblox", { Label = "Korblox Right Leg", Value = S.cfg.korblox, Callback = function(v)
            S.cfg.korblox = v; applyKorblox(v); setAvStatus("Korblox " .. (v and "ON" or "off"))
        end })
        chk(s1, "headless", { Label = "Headless Head", Value = S.cfg.headless, Callback = function(v)
            S.cfg.headless = v; applyHeadless(v); setAvStatus("Headless " .. (v and "ON" or "off"))
        end })

        local s2 = sec(tab, "Avatar Morph / Copy Outfit", true)
        local morphInput = ""
        s2:InputText({ Label = "Username / UserId", PlaceHolder = "e.g. Builderman or 156", Value = "", Callback = function(_, v)
            morphInput = tostring(v or "")
        end })
        local mRow = s2:Row()
        btn(mRow, { Text = "Morph Avatar", Callback = function()
            local ok, msg = morphToUser(morphInput)
            setAvStatus(msg); say(msg, ok and "info" or "warn")
        end })
        btn(mRow, { Text = "Copy Nearest Player", Callback = function()
            local myRoot = rootOf(char())
            if not myRoot then setAvStatus("no character"); return end
            local best, bestD = nil, math.huge
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= LP and rootOf(p.Character) then
                    local d = (rootOf(p.Character).Position - myRoot.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
            if not best then setAvStatus("no other player nearby"); return end
            local ok, msg = morphToUser(tostring(best.UserId))
            setAvStatus(ok and ("copied " .. best.Name) or msg)
        end })
        btn(mRow, { Text = "Restore Avatar", Callback = function()
            local _, msg = restoreAvatar(); setAvStatus(msg)
        end })

        local s3 = sec(tab, "Limited / Classic Accessory Equipper", true)
        local accInput = ""
        s3:InputText({ Label = "Asset ID", PlaceHolder = "e.g. 21070012", Value = "", Callback = function(_, v)
            accInput = tostring(v or "")
        end })
        local aRow = s3:Row()
        btn(aRow, { Text = "Equip ID", Callback = function()
            local ok, msg = equipAssetId(accInput)
            setAvStatus(msg); say(msg, ok and "info" or "warn")
        end })
        btn(aRow, { Text = "Remove Added", Callback = function()
            local n = clearAddedAccessories()
            setAvStatus("removed " .. tostring(n) .. " accessories")
        end })
        local pRow1, pRow2, pRow3 = s3:Row(), s3:Row(), s3:Row()
        for i, p in ipairs(ACC_PRESETS) do
            local r = i <= 4 and pRow1 or (i <= 8 and pRow2 or pRow3)
            btn(r, { Text = p.name, Callback = function()
                local _, msg = equipAssetId(p.id); setAvStatus(p.name .. ": " .. msg)
            end })
        end
        sld(s3, { Label = "Last Acc Offset Y", Value = S.cfg.accOffY, MinValue = -2.0, MaxValue = 2.0, Format = "%.2f", Callback = function(v)
            S.cfg.accOffY = v; applyLastAccOffset()
        end })
        sld(s3, { Label = "Last Acc Offset Z", Value = S.cfg.accOffZ, MinValue = -2.0, MaxValue = 2.0, Format = "%.2f", Callback = function(v)
            S.cfg.accOffZ = v; applyLastAccOffset()
        end })
        sld(s3, { Label = "Last Acc Scale", Value = S.cfg.accScale, MinValue = 0.5, MaxValue = 2.0, Format = "%.2fx", Callback = function(v)
            S.cfg.accScale = v; applyLastAccOffset()
        end })

        local s4 = sec(tab, "Face, Clothing & Skin Tone", false)
        local faceIn, shirtIn, pantsIn = "", "", ""
        local fRow1, fRow2 = s4:Row(), s4:Row()
        for i, f in ipairs(FACE_PRESETS) do
            btn(i <= 3 and fRow1 or fRow2, { Text = f.name, Callback = function()
                local _, msg = applyFace(f.id); setAvStatus(f.name .. " (" .. msg .. ")")
            end })
        end
        s4:InputText({ Label = "Custom Face ID", PlaceHolder = "blank = restore", Value = "", Callback = function(_, v) faceIn = tostring(v or "") end })
        local fcRow = s4:Row()
        btn(fcRow, { Text = "Apply Face", Callback = function() local _, m = applyFace(faceIn); setAvStatus(m) end })
        btn(fcRow, { Text = "Restore Face", Callback = function() local _, m = applyFace(""); setAvStatus(m) end })
        s4:InputText({ Label = "Shirt Template ID", PlaceHolder = "blank = restore", Value = "", Callback = function(_, v) shirtIn = tostring(v or "") end })
        s4:InputText({ Label = "Pants Template ID", PlaceHolder = "blank = restore", Value = "", Callback = function(_, v) pantsIn = tostring(v or "") end })
        local clRow = s4:Row()
        btn(clRow, { Text = "Apply Shirt", Callback = function() local _, m = applyClothing("Shirt", shirtIn); setAvStatus(m) end })
        btn(clRow, { Text = "Apply Pants", Callback = function() local _, m = applyClothing("Pants", pantsIn); setAvStatus(m) end })
        btn(clRow, { Text = "Restore Clothes", Callback = function() applyClothing("Shirt", ""); applyClothing("Pants", ""); setAvStatus("clothes restored") end })
        local skRow = s4:Row()
        for _, sk in ipairs(SKIN_PRESETS) do
            btn(skRow, { Text = sk.name, Callback = function() applySkinTone(sk.c); setAvStatus("skin: " .. sk.name) end })
        end
        btn(s4, { Text = "Restore Skin Tone", Callback = function() local _, m = applySkinTone(nil); setAvStatus(m) end })

        local s5 = sec(tab, "R15 Proportions", false)
        sld(s5, { Label = "Height", Value = S.cfg.scaleH, MinValue = 0.5, MaxValue = 2.0, Format = "%.2f", Callback = function(v)
            S.cfg.scaleH = v; applyScale()
        end })
        sld(s5, { Label = "Width / Depth", Value = S.cfg.scaleW, MinValue = 0.5, MaxValue = 2.0, Format = "%.2f", Callback = function(v)
            S.cfg.scaleW = v; applyScale()
        end })
        sld(s5, { Label = "Head Scale", Value = S.cfg.scaleHead, MinValue = 0.5, MaxValue = 2.5, Format = "%.2f", Callback = function(v)
            S.cfg.scaleHead = v; applyScale()
        end })
        btn(s5, { Text = "Reset Scale", Callback = function()
            S.cfg.scaleH, S.cfg.scaleW, S.cfg.scaleHead = 1.0, 1.0, 1.0
            applyScale(); setAvStatus("scale reset")
        end })
    end

    -- Tab 2: Persona
    local function buildPersonaTab()
        local tab = T.Persona
        tab:Separator({ Text = "NSMW  |  Overhead Titles, Fake Chat, Glow Aura & Stats" })
        local _, setPStatus = lbl(tab, "client-side persona & screenshot tools")

        local s1 = sec(tab, "Overhead Badge, Verified & DisplayName", true)
        chk(s1, "tagOn", { Label = "Show Custom Overhead Title", Value = S.cfg.tagOn, Callback = function(v)
            S.cfg.tagOn = v; syncTag()
        end })
        chk(s1, "verified", { Label = "Verified Badge (\u{E000}) on Title & DisplayName", Value = S.cfg.verified, Callback = function(v)
            S.cfg.verified = v; syncTag(); applyDisplayName(S.cfg.dispName)
        end })
        s1:InputText({ Label = "Title Text", PlaceHolder = "[OWNER]", Value = S.cfg.tagText, Callback = function(_, v)
            S.cfg.tagText = tostring(v or ""); syncTag()
        end })
        local tRow = s1:Row()
        for _, preset in ipairs({ "[OWNER]", "[DEV]", "[ADMIN]", "[VIP]", "[MOD]" }) do
            btn(tRow, { Text = preset, Callback = function()
                S.cfg.tagText = preset; S.cfg.tagOn = true; syncTag(); syncUiFromCfg(); setPStatus("tag: " .. preset)
            end })
        end
        btn(s1, { Text = "Cycle Title Color", Callback = function()
            S.cfg.tagColorIdx = (S.cfg.tagColorIdx % #COLORS) + 1
            syncTag(); setPStatus("title color: " .. COLORS[S.cfg.tagColorIdx].name)
        end })
        s1:InputText({ Label = "Local DisplayName", PlaceHolder = "blank = restore", Value = "", Callback = function(_, v)
            S.cfg.dispName = tostring(v or ""); applyDisplayName(S.cfg.dispName)
        end })

        local sChat = sec(tab, "Fake System Chat & Bubble Chat (Client-Side)", true)
        local chatMsg = ""
        sChat:InputText({ Label = "Message", PlaceHolder = "[SYSTEM] message...", Value = "", Callback = function(_, v)
            chatMsg = tostring(v or "")
        end })
        local chRow1 = sChat:Row()
        btn(chRow1, { Text = "Send System Chat", Callback = function()
            local _, m = sendFakeSystemChat(chatMsg); setPStatus(m)
        end })
        btn(chRow1, { Text = "Show Bubble", Callback = function()
            local _, m = sendFakeBubble(chatMsg); setPStatus(m)
        end })
        local chRow2 = sChat:Row()
        btn(chRow2, { Text = "Unbox Dominus", Callback = function()
            local _, m = sendFakeSystemChat("[SYSTEM] " .. LP.DisplayName .. " unboxed Dominus Empyreus (0.001%)!")
            setPStatus(m)
        end })
        btn(chRow2, { Text = "Admin Joined", Callback = function()
            local _, m = sendFakeSystemChat("[SERVER] Developer " .. LP.DisplayName .. " has joined the server.")
            setPStatus(m)
        end })

        local s2 = sec(tab, "Character Aura & Trail", true)
        chk(s2, "auraOn", { Label = "Glow Highlight + Particle Aura", Value = S.cfg.auraOn, Callback = function(v)
            S.cfg.auraOn = v; syncAura()
        end })
        chk(s2, "trailOn", { Label = "Neon Movement Trail", Value = S.cfg.trailOn, Callback = function(v)
            S.cfg.trailOn = v; syncTrail()
        end })
        btn(s2, { Text = "Cycle Aura Color", Callback = function()
            S.cfg.auraColorIdx = (S.cfg.auraColorIdx % #COLORS) + 1
            syncAura(); syncTrail(); setPStatus("aura color: " .. COLORS[S.cfg.auraColorIdx].name)
        end })

        local s3 = sec(tab, "Local Leaderstats Editor (Screenshots)", true)
        local ls = LP:FindFirstChild("leaderstats")
        local avail = {}
        if ls then
            for _, ch in ipairs(ls:GetChildren()) do avail[#avail + 1] = ch.Name end
        end
        local statName = avail[1] or ""
        local statVal = ""
        local _, setSelStat = lbl(s3, #avail > 0 and ("Selected: " .. statName) or "No leaderstats in this game")
        if #avail > 0 then
            local pillRow = s3:Row()
            for i = 1, math.min(6, #avail) do
                local nm = avail[i]
                btn(pillRow, { Text = nm, Callback = function()
                    statName = nm; setSelStat("Selected: " .. nm)
                end })
            end
        end
        s3:InputText({ Label = "Fake Value", PlaceHolder = "99999", Value = "", Callback = function(_, v)
            statVal = tostring(v or "")
        end })
        local lRow = s3:Row()
        btn(lRow, { Text = "Apply Value", Callback = function()
            local _, msg = spoofLeaderstat(statName, statVal); setPStatus(msg)
        end })
        btn(lRow, { Text = "Restore Real Stats", Callback = function()
            local n = restoreLeaderstats(); setPStatus("restored " .. tostring(n) .. " stats")
        end })
    end

    -- Tab 3: Animations
    local function buildAnimTab()
        local tab = T.Anim
        tab:Separator({ Text = "NSMW  |  Animation Packs, Emote Player & Pose Freeze" })
        local _, setAnStatus = lbl(tab, "pack: Default")

        local s1 = sec(tab, "R15 Animation Packs", true)
        local r1, r2, r3 = s1:Row(), s1:Row(), s1:Row()
        for i, p in ipairs(ANIM_PACKS) do
            local row = i <= 4 and r1 or (i <= 8 and r2 or r3)
            btn(row, { Text = p.name, Callback = function()
                local _, msg = applyAnimPack(p.name); setAnStatus(msg)
            end })
        end

        local s2 = sec(tab, "Custom Animation Player & Pose Freeze", true)
        local animId = ""
        s2:InputText({ Label = "Animation ID", PlaceHolder = "e.g. 507771019", Value = "", Callback = function(_, v)
            animId = tostring(v or "")
        end })
        sld(s2, { Label = "Playback Speed", Value = S.cfg.animSpeed, MinValue = 0.2, MaxValue = 3.0, Format = "%.2fx", Callback = function(v)
            S.cfg.animSpeed = v
            if S.animTrack and not S.cfg.poseFreeze then pcall(function() S.animTrack:AdjustSpeed(v) end) end
        end })
        local cRow = s2:Row()
        btn(cRow, { Text = "Play Animation", Callback = function()
            local _, msg = playCustomAnim(animId); setAnStatus(msg)
        end })
        btn(cRow, { Text = "Stop Animation", Callback = function()
            stopCustomAnim(); syncUiFromCfg(); setAnStatus("stopped")
        end })
        chk(s2, "poseFreeze", { Label = "Freeze Pose (pause animation for screenshots)", Value = S.cfg.poseFreeze, Callback = function(v)
            setPoseFreeze(v); setAnStatus("pose freeze " .. (v and "ON" or "off"))
        end })
        sld(s2, { Label = "Frozen Pose Frame", Value = S.cfg.poseFrac, MinValue = 0.0, MaxValue = 1.0, Format = "%.2f", Callback = function(v)
            updatePoseFrame(v)
        end })
    end

    -- Tab 4: Camera & Scene
    local function buildSceneTab()
        local tab = T.Scene
        tab:Separator({ Text = "NSMW  |  Freecam, Orbit Showcase, Shaders & Lighting" })
        local _, setScStatus = lbl(tab, "shader: Default")

        local s1 = sec(tab, "Cinematic Freecam (Shift+P) & Orbit Showcase", true)
        chk(s1, "freecam", { Label = "Enable Freecam (WASD + Q/E + Right-Click look)", Value = S.cfg.freecam, Callback = function(v)
            setFreecam(v); syncUiFromCfg()
        end })
        sld(s1, { Label = "Freecam Speed", Value = S.cfg.freecamSpeed, MinValue = 10, MaxValue = 160, Format = "%.0f", Callback = function(v)
            S.cfg.freecamSpeed = v
        end })
        chk(s1, "orbitCam", { Label = "Auto Orbit Showcase Camera (360° around avatar)", Value = S.cfg.orbitCam, Callback = function(v)
            setOrbitCam(v); syncUiFromCfg()
        end })
        sld(s1, { Label = "Orbit Speed", Value = S.cfg.orbitSpeed, MinValue = 0.1, MaxValue = 2.5, Format = "%.2f", Callback = function(v)
            S.cfg.orbitSpeed = v
        end })
        sld(s1, { Label = "Orbit Distance", Value = S.cfg.orbitDist, MinValue = 5, MaxValue = 24, Format = "%.0f studs", Callback = function(v)
            S.cfg.orbitDist = v
        end })

        local sSh = sec(tab, "Shader / Color Grading Presets", true)
        local shRow1, shRow2 = sSh:Row(), sSh:Row()
        for i, nm in ipairs({ "Default", "Warm", "Cyber", "Moody", "Vibrant", "Vintage" }) do
            btn(i <= 3 and shRow1 or shRow2, { Text = nm, Callback = function()
                local _, m = applyShader(nm); setScStatus(m)
            end })
        end

        local s2 = sec(tab, "Camera & Lighting", true)
        chk(s2, "fovOn", { Label = "Override FOV", Value = S.cfg.fovOn, Callback = function(v)
            S.cfg.fovOn = v; applyFov()
        end })
        sld(s2, { Label = "FOV", Value = S.cfg.fovVal, MinValue = 40, MaxValue = 120, Format = "%.0f", Callback = function(v)
            S.cfg.fovVal = math.floor(v + 0.5); if S.cfg.fovOn then applyFov() end
        end })
        chk(s2, "fullbright", { Label = "Fullbright", Value = S.cfg.fullbright, Callback = function(v)
            S.cfg.fullbright = v; applyLighting()
        end })
        chk(s2, "noFog", { Label = "No Fog", Value = S.cfg.noFog, Callback = function(v)
            S.cfg.noFog = v; applyLighting()
        end })
        chk(s2, "clockOn", { Label = "Override Time of Day", Value = S.cfg.clockOn, Callback = function(v)
            S.cfg.clockOn = v; applyLighting()
        end })
        sld(s2, { Label = "Time of Day (hours)", Value = S.cfg.clockVal, MinValue = 0, MaxValue = 24, Format = "%.1f", Callback = function(v)
            S.cfg.clockVal = v; if S.cfg.clockOn then applyLighting() end
        end })
        chk(s2, "cleanShot", { Label = "Clean Screenshot Mode (hide game HUDs)", Value = S.cfg.cleanShot, Callback = function(v)
            S.cfg.cleanShot = v; applyCleanShot(v)
        end })
    end

    -- Tab 5: Utility
    local function buildUtilTab()
        local tab = T.Util
        tab:Separator({ Text = "NSMW  |  Utility & Config" })
        local _, setUStatus = lbl(tab, string.format("PlaceId: %d", game.PlaceId))

        local s1 = sec(tab, "Session & Performance", true)
        chk(s1, "antiAfk", { Label = "Anti-AFK (prevent 20m idle kick)", Value = S.cfg.antiAfk, Callback = function(v)
            S.cfg.antiAfk = v
        end })
        local fRow = s1:Row()
        for _, cap in ipairs({ 60, 120, 240, 0 }) do
            btn(fRow, { Text = cap == 0 and "FPS: Uncap" or ("FPS: " .. tostring(cap)), Callback = function()
                if type(setfpscap) == "function" then
                    pcall(setfpscap, cap)
                    setUStatus("FPS cap set to " .. (cap == 0 and "unlimited" or tostring(cap)))
                else
                    setUStatus("setfpscap unavailable")
                end
            end })
        end
        local sRow = s1:Row()
        btn(sRow, { Text = "Copy JobId", Callback = function()
            if type(setclipboard) == "function" then
                pcall(setclipboard, tostring(game.JobId))
                setUStatus("copied JobId")
            else
                setUStatus("JobId: " .. tostring(game.JobId))
            end
        end })
        btn(sRow, { Text = "Rejoin Server", Callback = function()
            pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP) end)
        end })

        local s2 = sec(tab, "Config (nsmw_universal.json)", true)
        local cRow = s2:Row()
        btn(cRow, { Text = "Save Config", Callback = function()
            local _, msg = saveConfig(); setUStatus("config: " .. msg)
        end })
        btn(cRow, { Text = "Load Config", Callback = function()
            local _, msg = loadConfig(); setUStatus("config: " .. msg)
        end })
        btn(cRow, { Text = "Unload Hub", Callback = function()
            if S.unload then S.unload() end
        end })
    end

    buildAvatarTab()
    buildPersonaTab()
    buildAnimTab()
    buildSceneTab()
    buildUtilTab()

    UI.about(T.About, {
        game = "Universal (LARP)",
        tagline = "Client-side avatar, cosmetics, persona, animations, and cinematic showcase tools for any Roblox game.",
        build = "NSMW hub · universal v2.0",
        what = {
            "Avatar: 1-Click LARP Outfits, Korblox, Headless, Morph, 12 Limited Accessories + Offset/Scale, Face/Clothes/Skin, R15 Scale.",
            "Persona: Overhead Badges + Verified, Fake System/Bubble Chat, Glow Aura & Trail, Clickable Leaderstats Editor.",
            "Anims: 11 R15 Animation Packs, Custom Animation ID Player, and Pose Freeze.",
            "Scene: Freecam (Shift+P), 360° Orbit Showcase Camera, 5 Shader Presets, FOV, Lighting, Clean Screenshot Mode.",
        },
        notes = {
            "All cosmetics, titles, auras, chat, and stat edits are 100% client-side visual only.",
            "Loaded automatically by loader.luau when a game has no dedicated NSMW hub.",
        },
        controls = "Ctrl+U  window   |   Shift+P  freecam",
    })

    UI.tabs(Window, {
        { name = "Avatar",  tab = T.Avatar },
        { name = "Persona", tab = T.Persona },
        { name = "Anims",   tab = T.Anim },
        { name = "Scene",   tab = T.Scene },
        { name = "Utility", tab = T.Util },
        { name = "About",   tab = T.About },
    }, Layout)

    BUILDING = false
    pcall(function()
        Window:SetOpen(true, true)
        Window:SetVisible(true)
    end)
end

-- ── Lifecycle Connections ─────────────────────────────────────────────────────

conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed or UserInputService:GetFocusedTextBox() then return end
    local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
    if ctrl and input.KeyCode == Enum.KeyCode.U and Window then
        S.windowVisible = not S.windowVisible
        pcall(function()
            if S.windowVisible and not Window.Open then Window:SetOpen(true) end
            Window:SetVisible(S.windowVisible)
        end)
    elseif shift and input.KeyCode == Enum.KeyCode.P then
        setFreecam(not S.cfg.freecam)
        if syncUiFromCfg then syncUiFromCfg() end
    end
end))

conn(LP.CharacterAdded:Connect(function()
    S.korbloxOrig = nil; S.headlessOrig = nil; S.faceOrig = nil
    S.shirtOrig = nil; S.pantsOrig = nil; S.skinOrig = nil
    S.origDispName = nil; S.origAnimIds = nil
    task.wait(0.6)
    if not alive() then return end
    reapplyLocalCosmetics()
    if S.cfg.animPack ~= "Default" then pcall(applyAnimPack, S.cfg.animPack) end
end))

conn(LP.Idled:Connect(function()
    if not S.cfg.antiAfk then return end
    local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
    if ok and vu then
        pcall(function() vu:CaptureController(); vu:ClickButton2(Vector2.new()) end)
    end
end))

conn(RunService.Heartbeat:Connect(function()
    if not alive() then return end
    if S.cfg.tagOn and COLORS[S.cfg.tagColorIdx] and not COLORS[S.cfg.tagColorIdx].c then
        syncTag()
    end
    if (S.cfg.auraOn or S.cfg.trailOn) and COLORS[S.cfg.auraColorIdx] and not COLORS[S.cfg.auraColorIdx].c then
        if S.cfg.auraOn then syncAura() end
        if S.cfg.trailOn then syncTrail() end
    end
end))

S.unload = function()
    if S.dead then return end
    S.dead = true
    pcall(stopFreecam)
    pcall(stopOrbitCam)
    pcall(stopCustomAnim)
    pcall(function() applyKorblox(false) end)
    pcall(function() applyHeadless(false) end)
    pcall(function() applyFace("") end)
    pcall(function() applyClothing("Shirt", ""); applyClothing("Pants", "") end)
    pcall(function() applySkinTone(nil) end)
    pcall(clearAddedAccessories)
    pcall(clearTag)
    pcall(function() S.cfg.verified = false; applyDisplayName("") end)
    pcall(clearAura)
    pcall(clearTrail)
    pcall(clearShader)
    pcall(restoreLeaderstats)
    pcall(function()
        S.cfg.fullbright, S.cfg.noFog, S.cfg.clockOn = false, false, false
        applyLighting()
    end)
    pcall(function() S.cfg.fovOn = false; applyFov() end)
    pcall(function() applyCleanShot(false) end)
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    if Window and Window.Remove then pcall(function() Window:Remove() end) end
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
say("hub ready v2.0 (generation " .. tostring(MYGEN) .. ")")
return { version = S.version, unload = S.unload }
