-- NSMW · Fish It (Visual Rod, Cosmetic, Aura, Pet & Inventory Unlocker)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW FISHIT: no LocalPlayer"
end

local G = getgenv()
if G.NSMW_FISHIT and type(G.NSMW_FISHIT.unload) == "function" then
    pcall(G.NSMW_FISHIT.unload)
end

local S = {
    version = "fishit-1.6",
    gen = ((G.NSMW_FISHIT and G.NSMW_FISHIT.gen) or 0) + 1,
    dead = false,
    conns = {},
    charConns = {},
    hotbarConns = {},
    hiddenBoatConn = nil,
    hiddenBoatBase = nil,
    cfg = {
        autoFish = false,
        autoPerfect = false,
        autoClick = false,
        matchFishTrailToRod = true,
        autoReapply = true,
        autoRodAura = true,
        copyAnims = true,
        copySounds = true,
        spoofUiName = true,
        unlockRods = false,
        unlockBaits = false,
        unlockCosmetics = false,
        unlockEmotesBoats = false,
        unlockExtras = false,
        unlockJournal = false,
    },
    lastAutoCast = 0,
    lastAutoClick = 0,
    lastChargePower = 0,
    autoMouseDown = false,
    autoHoldStart = 0,
    autoNextHoldDur = 0.45,
    autoNextCastDelay = 0.8,
    autoNextClickDelay = 0.17,
    wasReeling = false,
    lastCaughtAt = 0,
    activeRod = nil,
    selectedRod = nil,
    rodDropdown = nil,
    visualRods = {}, -- [Player] = { eq = Instance?, vm = Instance?, extras = { Instance } }
    lineBlockConns = {},
    playerLineBlockConns = {}, -- [Player] = { RBXScriptConnection }
    playerAuraInstances = {}, -- [Player] = { Instance }
    playerLastCaughtAt = {}, -- [Player] = number
    playerLastCastPos = {}, -- [Player] = Vector3
    playerAnimConns = {}, -- [Player] = RBXScriptConnection
    playerAnimTracks = {}, -- [Player] = { AnimationTrack }
    playerAnimGuard = {}, -- [Player] = boolean
    targetPlayerName = nil,
    playerOverrides = {}, -- [Player] = rodName
    playerWatchConns = {}, -- [Player] = { RBXScriptConnection }

    activeHalo = nil,
    selectedHalo = nil,
    activeLantern = nil,
    selectedLantern = nil,
    activeBait = nil,
    selectedBait = nil,
    baitDropdown = nil,
    castBaitRef = nil,
    castBaitOverlay = nil,
    activePet = nil,
    selectedPet = nil,
    activeAura = nil,
    selectedAura = nil,
    auraInstances = {},
    activeFish = nil,
    selectedFish = nil,
    activeFishTrack = nil,
    fishVariant = "None",
    fishShiny = false,
    fishScale = 1.0,

    selectedEmote = nil,
    activeEmoteTrack = nil,
    haloWeld = nil,
    petWeld = nil,
    activeBoat = nil,
    selectedBoat = nil,
    boatDropdown = nil,
    boatCache = {}, -- [name] = anchored visual Model
    boatOverlay = nil, -- Model inside CurrentCamera
    hiddenBoatRef = nil, -- real boat Model whose LocalTransparencyModifier was set
    boatMaterial = "Original",
    boatColorPreset = "Original",
    boatScale = 1.0,
    boatAura = "None",
    boatAssetIdInput = "",

    activeOverheadTitle = nil,
    activeOverheadRap = nil,
    activeOverheadGrad = nil,
    overheadTitleInput = "[DEV]",
    overheadRapInput = "999.9M RAP",
    selectedGradPreset = "Rainbow",
    origOverhead = setmetatable({}, { __mode = "k" }), -- [TextLabel] = text

    statLevelInput = "1000",
    statCoinsInput = "999999999",
    origLevel = nil,
    origCoins = nil,
    origHotbar = {}, -- { lbl, origText, img, origImg }
    activeAnimTracks = {}, -- { AnimationTrack }
    animConn = nil,
    animGuard = false,

    spoofedInv = {}, -- [category] = { [uuid] = true }
    spoofedJournal = {}, -- [fishName] = true
    invBusy = {}, -- [category] = boolean

    statusLabel = nil,
    playerDropdown = nil,
    window = nil,
}
G.NSMW_FISHIT = S
local myGen = S.gen

local function alive()
    return not S.dead and S.gen == myGen and G.NSMW_FISHIT == S
end

local function disconnectList(list)
    for _, c in ipairs(list) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(list)
end

local function track(conn)
    if conn then
        table.insert(S.conns, conn)
    end
    return conn
end

local function need(inst)
    if not inst then
        return nil
    end
    local ok, mod = pcall(require, inst)
    return ok and mod or nil
end

-- Safe requires
local packages = ReplicatedStorage:WaitForChild("Packages", 15)
local sharedFolder = ReplicatedStorage:WaitForChild("Shared", 15)
local modulesFolder = ReplicatedStorage:WaitForChild("Modules", 15)
local Replion = packages and need(packages:WaitForChild("Replion", 15))
local ItemUtility = sharedFolder and need(sharedFolder:WaitForChild("ItemUtility", 15))
local Welder = sharedFolder and need(sharedFolder:FindFirstChild("Welder"))
local ModelProvider = need(ReplicatedStorage:WaitForChild("ModelProvider", 15))
local ModelDownloaderMod = modulesFolder and modulesFolder:WaitForChild("ModelDownloader", 15)
local Collection = ModelDownloaderMod and ModelDownloaderMod:WaitForChild("Collection", 15)
local AssetsFolder = ReplicatedStorage:WaitForChild("Assets", 15)
if not Replion or not ItemUtility or not ModelProvider or not Collection or not AssetsFolder then
    return "NSMW FISHIT: missing required game modules"
end
local AurasFolder = AssetsFolder:FindFirstChild("Auras")
local VfxFolder = ReplicatedStorage:FindFirstChild("VFX")
local RodThrowVFXData = sharedFolder and need(sharedFolder:FindFirstChild("RodThrowVFXData"))
local AnimationsMod = modulesFolder and need(modulesFolder:FindFirstChild("Animations"))
local Soundbook = sharedFolder and need(sharedFolder:FindFirstChild("Soundbook"))
--[[ AUTO FISHING DISABLED FOR DETECTION TEST
local VirtualInputManager = nil
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)
]]

local rodAnimStates = {
    "EquipIdle",
    "StartRodCharge",
    "LoopedRodCharge",
    "RodThrow",
    "ReelingIdle",
    "ReelStart",
    "ReelIntermission",
    "FishCaught",
}
local defaultAnimIdToState = {}
if type(AnimationsMod) == "table" then
    for _, state in ipairs(rodAnimStates) do
        local entry = AnimationsMod[state]
        if type(entry) == "table" and entry.AnimationId then
            defaultAnimIdToState[entry.AnimationId] = state
        end
    end
    for key, entry in pairs(AnimationsMod) do
        if type(key) == "string" and type(entry) == "table" and entry.AnimationId and not defaultAnimIdToState[entry.AnimationId] then
            for _, state in ipairs(rodAnimStates) do
                if key:sub(-#state - 3) == (" - " .. state) then
                    defaultAnimIdToState[entry.AnimationId] = state
                    break
                end
            end
        end
    end
end

local clientData = nil
pcall(function()
    clientData = Replion.Client:WaitReplion("Data")
end)

-- Catalog builders
local function buildCatalog(tbl, collectionFolderName)
    local names = {}
    local byName = {}
    local colFolder = collectionFolderName and Collection:FindFirstChild(collectionFolderName)
    if type(tbl) ~= "table" then
        return names, byName
    end
    for _, def in pairs(tbl) do
        if type(def) == "table" and def.Data and def.Data.Name and def.Data.Id ~= nil then
            local name = def.Data.Name
            local modelName = def.Data.OverrideModelName or name
            if not colFolder or colFolder:FindFirstChild(modelName) then
                if not byName[name] then
                    byName[name] = def
                    table.insert(names, name)
                end
            end
        end
    end
    table.sort(names)
    return names, byName
end

local function buildAllCatalog(tbl)
    return buildCatalog(tbl, nil)
end

local rawRods = ItemUtility:GetFishingRods()
local rawBaits = ItemUtility:GetBaits()
local rawHalos = ItemUtility:GetHalos()
local rawLanterns = ItemUtility:GetLanterns()
local rawPets = ItemUtility:GetPets()
local rawFish = ItemUtility:GetFish()

local rodNames, rodsByName = buildCatalog(rawRods, "Fishing Rods")
local allRodNames, allRodsByName = buildAllCatalog(rawRods)
local baitNames, baitsByName = buildCatalog(rawBaits, "Baits")
local allBaitNames, allBaitsByName = buildAllCatalog(rawBaits)
local haloNames, halosByName = buildCatalog(rawHalos, "Halos")
local allHaloNames, allHalosByName = buildAllCatalog(rawHalos)
local lanternNames, lanternsByName = buildCatalog(rawLanterns, "Lanterns")
local allLanternNames, allLanternsByName = buildAllCatalog(rawLanterns)
local petNames, petsByName = buildCatalog(rawPets, "Pets")
local fishNames, fishByName = buildCatalog(rawFish, "Fish")
local allFishNames = buildAllCatalog(rawFish)
local _, allBoatsByName = buildAllCatalog(ItemUtility:GetBoats())
local emoteNames, allEmotesByName = buildAllCatalog(ItemUtility:GetEmotes())
local _, allPetsByName = buildAllCatalog(rawPets)
local _, allCharmsByName = buildAllCatalog(ItemUtility:GetCharms())
local _, allBoothsByName = buildAllCatalog(ItemUtility:GetBooths())
local _, allFinishersByName = buildAllCatalog(ItemUtility:GetFinishers())

local auraNames = {}
local aurasByName = {}
if AurasFolder then
    for _, child in ipairs(AurasFolder:GetChildren()) do
        if not aurasByName[child.Name] then
            aurasByName[child.Name] = child
            table.insert(auraNames, child.Name)
        end
    end
    table.sort(auraNames)
end

local variantNames = { "None" }
do
    local okV, variants = pcall(function()
        return ItemUtility:GetVariants()
    end)
    if okV and type(variants) == "table" then
        local vList = {}
        for _, def in pairs(variants) do
            if type(def) == "table" and def.Data and def.Data.Name then
                table.insert(vList, def.Data.Name)
            end
        end
        table.sort(vList)
        for _, vn in ipairs(vList) do
            table.insert(variantNames, vn)
        end
    end
end

local gradPresets = {
    Rainbow = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 90)),
        ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 60)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(70, 240, 140)),
        ColorSequenceKeypoint.new(0.75, Color3.fromRGB(70, 180, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 90, 255)),
    }),
    Gold = ColorSequence.new(Color3.fromRGB(255, 235, 130), Color3.fromRGB(235, 155, 30)),
    Crimson = ColorSequence.new(Color3.fromRGB(255, 95, 110), Color3.fromRGB(165, 15, 35)),
    Ocean = ColorSequence.new(Color3.fromRGB(110, 235, 255), Color3.fromRGB(30, 110, 235)),
    Sakura = ColorSequence.new(Color3.fromRGB(255, 185, 225), Color3.fromRGB(235, 90, 170)),
    Void = ColorSequence.new(Color3.fromRGB(185, 100, 255), Color3.fromRGB(60, 20, 130)),
    Toxic = ColorSequence.new(Color3.fromRGB(145, 255, 95), Color3.fromRGB(30, 175, 80)),
}
local gradPresetNames = {}
for k in pairs(gradPresets) do
    table.insert(gradPresetNames, k)
end
table.sort(gradPresetNames)

S.selectedRod = rodNames[1]
S.selectedHalo = haloNames[1]
S.selectedLantern = lanternNames[1]
S.selectedBait = baitNames[1]
S.selectedPet = petNames[1]
S.selectedAura = auraNames[1]
S.selectedFish = fishNames[1]
S.selectedEmote = emoteNames[1]

-- Visual helpers
local tagRod = "__NSMW_VisualRod"
local tagHalo = "__NSMW_VisualHalo"
local tagLantern = "__NSMW_VisualLantern"
local tagBait = "__NSMW_VisualBait"
local tagPet = "__NSMW_VisualPet"
local tagAura = "__NSMW_VisualAura"
local tagFish = "__NSMW_VisualFish"
local tagGrad = "__NSMW_VisualGrad"
local tagBoat = "__NSMW_VisualBoat"
local tagCastBait = "__NSMW_CastBait"

local function setInstHidden(d, hide)
    if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
        if hide then
            if d:GetAttribute("__NSMW_OrigTrans") == nil then
                d:SetAttribute("__NSMW_OrigTrans", d.Transparency)
            end
            d.Transparency = 1
        else
            local orig = d:GetAttribute("__NSMW_OrigTrans")
            if orig ~= nil then
                d.Transparency = orig
                d:SetAttribute("__NSMW_OrigTrans", nil)
            end
        end
    elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") or d:IsA("Highlight") then
        if hide then
            if d:GetAttribute("__NSMW_OrigEnabled") == nil then
                d:SetAttribute("__NSMW_OrigEnabled", d.Enabled)
            end
            d.Enabled = false
        else
            local orig = d:GetAttribute("__NSMW_OrigEnabled")
            if orig ~= nil then
                d.Enabled = orig
                d:SetAttribute("__NSMW_OrigEnabled", nil)
            end
        end
    end
end

local function setHiddenState(inst, hide)
    setInstHidden(inst, hide)
    for _, d in ipairs(inst:GetDescendants()) do
        setInstHidden(d, hide)
    end
end

local function clearTagged(parent, tag)
    if not parent then
        return
    end
    for _, c in ipairs(parent:GetChildren()) do
        if c.Name == tag then
            c:Destroy()
        end
    end
end

local function prepPartNonColliding(p)
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.Massless = true
    p.Anchored = false
end

local function prepCloneNonColliding(model)
    if model:IsA("BasePart") then
        prepPartNonColliding(model)
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            prepPartNonColliding(d)
        elseif d:IsA("BaseScript") then
            d:Destroy()
        end
    end
end

local function weldModelToPart(model, targetPart, offsetCFrame, useWeld)
    prepCloneNonColliding(model)
    local root = model:IsA("BasePart") and model
        or model:FindFirstChild("Handle")
        or model.PrimaryPart
        or model:FindFirstChildWhichIsA("BasePart", true)
    if not root then
        return false, nil
    end
    local offset = offsetCFrame or CFrame.new()
    local targetCF = targetPart.CFrame * offset

    local function weldPair(p0, p1)
        local w = Instance.new("WeldConstraint")
        w.Part0 = p0
        w.Part1 = p1
        w.Parent = p1
        return w
    end

    local function attachRoot()
        if useWeld then
            local w = Instance.new("Weld")
            w.Part0 = targetPart
            w.Part1 = root
            w.C0 = offset
            w.Parent = root
            return w
        end
        return weldPair(targetPart, root)
    end

    local rootWeld
    if model:IsA("Model") then
        model.PrimaryPart = root
        model:PivotTo(targetCF)
        rootWeld = attachRoot()
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") and d ~= root and not d:FindFirstChildWhichIsA("WeldConstraint") then
                weldPair(root, d)
            end
        end
    else
        if model:IsA("Folder") then
            for _, d in ipairs(model:GetDescendants()) do
                if d:IsA("WeldConstraint") or d:IsA("Weld") then
                    d:Destroy()
                end
            end
        end
        local delta = targetCF * root.CFrame:Inverse()
        if model:IsA("BasePart") then
            model.CFrame = delta * model.CFrame
        end
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") then
                d.CFrame = delta * d.CFrame
            end
        end
        rootWeld = attachRoot()
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") and d ~= root and not d:FindFirstChildWhichIsA("WeldConstraint") then
                weldPair(root, d)
            end
        end
    end
    return true, rootWeld
end

-- 1. Rod Visual Swap
local clearCastLine
local syncCastLine
local applyAuraVisual
local resetAuraVisual
local startRodAnimHook
local stopRodAnimHook

local function setTargetCharAuraHidden(player, hide)
    local char = player and player.Character
    if not char or player == LP then
        return
    end
    for _, limbName in ipairs({
        "HumanoidRootPart",
        "Head",
        "Torso",
        "UpperTorso",
        "LowerTorso",
        "Left Arm",
        "Right Arm",
        "Left Leg",
        "Right Leg",
    }) do
        local limb = char:FindFirstChild(limbName)
        if limb then
            for _, d in ipairs(limb:GetDescendants()) do
                if
                    (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light"))
                    and not d:FindFirstAncestor(tagAura)
                then
                    setInstHidden(d, hide)
                end
            end
        end
    end
end

local function getVisualRod(player, slot)
    local rec = S.visualRods[player or LP]
    return rec and rec[slot or "eq"] or nil
end

local function clearVisualRodSlot(player, slot)
    local p = player or LP
    local rec = S.visualRods[p]
    if not rec then
        return
    end
    if slot then
        if rec[slot] then
            pcall(function()
                rec[slot]:Destroy()
            end)
            rec[slot] = nil
        end
        if slot == "eq" and rec.extras then
            for _, ex in ipairs(rec.extras) do
                pcall(function()
                    ex:Destroy()
                end)
            end
            table.clear(rec.extras)
        end
    else
        if rec.eq then
            pcall(function()
                rec.eq:Destroy()
            end)
        end
        if rec.vm then
            pcall(function()
                rec.vm:Destroy()
            end)
        end
        if rec.extras then
            for _, ex in ipairs(rec.extras) do
                pcall(function()
                    ex:Destroy()
                end)
            end
        end
        S.visualRods[p] = nil
    end
end

local function clearRodVisual(player)
    local p = player or LP
    if clearCastLine then
        clearCastLine(p)
    end
    if p ~= LP and resetAuraVisual then
        resetAuraVisual(p)
    end
    if p ~= LP then
        setTargetCharAuraHidden(p, false)
    end
    if p ~= LP and stopRodAnimHook then
        stopRodAnimHook(p)
    end
    clearVisualRodSlot(p, nil)
    local char = p and p.Character
    if not char then
        return
    end
    clearTagged(char, tagRod .. "_Left")
    for _, containerName in ipairs({ "!!!EQUIPPED_TOOL!!!", "!!!FISHING_VIEW_MODEL!!!" }) do
        local container = char:FindFirstChild(containerName)
        if container then
            clearTagged(container, tagRod)
            setHiddenState(container, false)
        end
    end
end

local function applyRodToContainer(player, container, rodName)
    local def = rodsByName[rodName]
    if not def or not container then
        return false, "Invalid container or rod"
    end
    local origHandle = container:FindFirstChild("Handle") or container:FindFirstChildWhichIsA("BasePart")
    if not origHandle then
        return false, "Container has no Handle"
    end

    local okM, clone = pcall(function()
        return ModelProvider:GetModel(player, "Fishing Rods", { Id = def.Data.Id })
    end)
    if not okM or not clone then
        return false, "Failed to build rod model: " .. tostring(clone)
    end

    local slot = (container.Name == "!!!FISHING_VIEW_MODEL!!!") and "vm" or "eq"
    clearVisualRodSlot(player, slot)
    clearTagged(container, tagRod)
    local char = player and player.Character
    if slot == "eq" and char then
        clearTagged(char, tagRod .. "_Left")
    end
    setHiddenState(container, true)

    local rec = S.visualRods[player]
    if not rec then
        rec = { extras = {} }
        S.visualRods[player] = rec
    end

    -- Handle DualWield rods that separate Left Arm / Right Arm / Torso sub-models
    if type(def.DualWield) == "table" and slot == "eq" and char then
        for _, entry in ipairs(def.DualWield) do
            if type(entry) == "table" and not entry.RootModel and entry.AttachTo then
                local sub = clone:FindFirstChild(entry.AttachTo)
                local limb = char:FindFirstChild(entry.AttachTo)
                    or (entry.AttachTo == "Left Arm" and char:FindFirstChild("LeftHand"))
                    or (entry.AttachTo == "Right Arm" and char:FindFirstChild("RightHand"))
                if sub and limb and limb:IsA("BasePart") then
                    sub.Name = tagRod .. "_Left"
                    local c0 = (entry.GripC0 or def.GripC0 or CFrame.new(0, -1, 0))
                        * (entry.GripC1 or def.GripC1 or CFrame.identity):Inverse()
                    if weldModelToPart(sub, limb, c0) then
                        for _, d in ipairs(sub:GetDescendants()) do
                            if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") then
                                d.Enabled = true
                            end
                        end
                        sub.Parent = workspace.CurrentCamera
                        table.insert(rec.extras, sub)
                    else
                        sub:Destroy()
                    end
                end
            end
        end
    end

    clone.Name = tagRod .. "_" .. tostring(player.UserId) .. "_" .. slot
    local attachTarget = origHandle
    local attachOffset = CFrame.new()

    if slot == "vm" and char then
        local torso = char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
        if torso then
            local backRot = def.OverrideROT or CFrame.fromOrientation(0, math.pi, -math.pi / 4)
            local backC0 = CFrame.new(def.OverrideC0 or Vector3.new(0.5, 1.3, 1)) * backRot
            attachTarget = torso
            attachOffset = backC0:Inverse()
        end
    elseif slot == "eq" and char then
        local origMotor = nil
        local rightArm = char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHand")
        if rightArm then
            for _, m in ipairs(rightArm:GetChildren()) do
                if m:IsA("Motor6D") and m.Part1 == origHandle then
                    origMotor = m
                    break
                end
            end
        end
        if origMotor then
            local targetC0, targetC1
            if def.UseNewRodGrip then
                targetC0 = def.GripC0 or CFrame.new(0, -1, 0)
                targetC1 = def.GripC1 or CFrame.identity
            else
                local welderScript = sharedFolder and sharedFolder:FindFirstChild("Welder")
                local defaultMotor = welderScript and welderScript:FindFirstChild("Handle")
                targetC0 = (defaultMotor and defaultMotor:IsA("Motor6D")) and defaultMotor.C0 or origMotor.C0
                targetC1 = (defaultMotor and defaultMotor:IsA("Motor6D")) and defaultMotor.C1 or origMotor.C1
                local yRot = clone:GetAttribute("YRotation")
                if type(yRot) == "number" then
                    targetC1 = CFrame.new(targetC1.Position) * CFrame.fromOrientation(0, math.rad(yRot), 0)
                end
            end
            attachOffset = origMotor.C1 * origMotor.C0:Inverse() * targetC0 * targetC1:Inverse()
        end
    end

    local okW = weldModelToPart(clone, attachTarget, attachOffset)
    if not okW then
        clone:Destroy()
        setHiddenState(container, false)
        return false, "Rod model has no BasePart"
    end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("Beam") then
            if d.Attachment1 == nil and d.Name:match("^%d") then
                d:SetAttribute("__NSMW_LineTerminal", true)
                d.Enabled = false
            else
                d.Enabled = true
            end
        elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
            d.Enabled = true
        end
    end
    -- Parent to CurrentCamera so game controllers (AbilityVFXController / PlayerVisibilityController) cannot force Transparency=1!
    clone.Parent = workspace.CurrentCamera
    rec[slot] = clone
    if slot == "eq" and syncCastLine then
        task.defer(syncCastLine, player)
    end
    return true, "Applied rod visual: " .. rodName
end

local function applyRodVisualToPlayer(player, rodName)
    local def = rodsByName[rodName]
    if not def then
        return false, "Rod not found in local collection: " .. tostring(rodName)
    end
    local char = player and player.Character
    if not char then
        return false, "Character not found"
    end
    local eqTool = char:FindFirstChild("!!!EQUIPPED_TOOL!!!")
    local viewModel = char:FindFirstChild("!!!FISHING_VIEW_MODEL!!!")
    if not eqTool and not viewModel then
        return false, "No rod equipped or on back"
    end
    local ok, msg = false, "No rod container"
    if eqTool then
        ok, msg = applyRodToContainer(player, eqTool, rodName)
    end
    if viewModel then
        local okV, msgV = applyRodToContainer(player, viewModel, rodName)
        if not eqTool then
            ok, msg = okV, msgV
        end
    end
    if ok and player ~= LP then
        setTargetCharAuraHidden(player, true)
        if startRodAnimHook then
            startRodAnimHook(rodName, player)
        end
        if S.cfg.autoRodAura then
            if resetAuraVisual then
                resetAuraVisual(player)
            end
            if aurasByName[rodName] and applyAuraVisual then
                applyAuraVisual(rodName, player)
            end
        end
    end
    return ok, msg
end

-- Hotbar UI Spoof (Bottom Backpack Tile)
local function restoreHotbarUiSpoof()
    disconnectList(S.hotbarConns)
    for _, info in ipairs(S.origHotbar) do
        if info.lbl and info.lbl.Parent then
            info.lbl.Text = info.origText
        end
        if info.img and info.img.Parent then
            info.img.Image = info.origImg
        end
    end
    table.clear(S.origHotbar)
end

local function applyHotbarUiSpoof(rodName)
    restoreHotbarUiSpoof()
    if not S.cfg.spoofUiName or not rodName then
        return
    end
    local def = rodsByName[rodName]
    local pg = LP:FindFirstChild("PlayerGui")
    local bp = pg and pg:FindFirstChild("Backpack")
    local display = bp and bp:FindFirstChild("Display")
    local tile = display and display:FindFirstChild("Tile")
    local inner = tile and tile:FindFirstChild("Inner")
    if not inner then
        return
    end
    local tags = inner:FindFirstChild("Tags")
    local nameLbl = tags and tags:FindFirstChild("ItemName")
    local iconImg = inner:FindFirstChild("Vector")
    local rec = {}
    if nameLbl and nameLbl:IsA("TextLabel") then
        rec.lbl = nameLbl
        rec.origText = nameLbl.Text
        nameLbl.Text = rodName
        S.hotbarConns[#S.hotbarConns + 1] = nameLbl:GetPropertyChangedSignal("Text"):Connect(function()
            if alive() and S.cfg.spoofUiName and S.activeRod == rodName and nameLbl.Text ~= rodName then
                nameLbl.Text = rodName
            end
        end)
    end
    if iconImg and iconImg:IsA("ImageLabel") and def and def.Data and def.Data.Icon then
        rec.img = iconImg
        rec.origImg = iconImg.Image
        iconImg.Image = def.Data.Icon
        S.hotbarConns[#S.hotbarConns + 1] = iconImg:GetPropertyChangedSignal("Image"):Connect(function()
            if alive() and S.cfg.spoofUiName and S.activeRod == rodName and iconImg.Image ~= def.Data.Icon then
                iconImg.Image = def.Data.Icon
            end
        end)
    end
    if rec.lbl or rec.img then
        table.insert(S.origHotbar, rec)
    end
end

-- Rod Animations Spoofer (1:1 lockstep with game's own tracks)
local animStatePriority = {
    EquipIdle = Enum.AnimationPriority.Idle,
    ReelingIdle = Enum.AnimationPriority.Action,
    ReelStart = Enum.AnimationPriority.Action,
    ReelIntermission = Enum.AnimationPriority.Action,
    StartRodCharge = Enum.AnimationPriority.Action2,
    LoopedRodCharge = Enum.AnimationPriority.Action2,
    RodThrow = Enum.AnimationPriority.Action2,
    FishCaught = Enum.AnimationPriority.Action4,
}

stopRodAnimHook = function(player)
    local p = player or LP
    if p == LP then
        if S.animConn then
            pcall(function()
                S.animConn:Disconnect()
            end)
            S.animConn = nil
        end
        for _, t in ipairs(S.activeAnimTracks) do
            pcall(function()
                t:Stop(0.05)
            end)
        end
        table.clear(S.activeAnimTracks)
    else
        local c = S.playerAnimConns[p]
        if c then
            pcall(function()
                c:Disconnect()
            end)
            S.playerAnimConns[p] = nil
        end
        local tracks = S.playerAnimTracks[p]
        if tracks then
            for _, t in ipairs(tracks) do
                pcall(function()
                    t:Stop(0.05)
                end)
            end
            table.clear(tracks)
            S.playerAnimTracks[p] = nil
        end
        S.playerAnimGuard[p] = nil
    end
end

local function playRodSound(rodName, candidates)
    if not S.cfg.copySounds or type(Soundbook) ~= "table" or type(Soundbook.Sounds) ~= "table" or not rodName then
        return
    end
    for _, key in ipairs(candidates) do
        if Soundbook.Sounds[key] then
            pcall(function()
                if Soundbook.PlaySound then
                    Soundbook:PlaySound(key)
                end
            end)
            return
        end
    end
end

local function emitVfxPart(template, cframe)
    if not template or not cframe then
        return
    end
    local clone = template:Clone()
    clone.Name = "__NSMW_RodVFX"
    if clone:IsA("BasePart") then
        clone.Anchored = true
        clone.CanCollide = false
        clone.CanTouch = false
        clone.CanQuery = false
        clone.Transparency = 1
        clone.CFrame = cframe
    elseif clone:IsA("Model") then
        clone:PivotTo(cframe)
    end
    clone.Parent = workspace
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("ParticleEmitter") then
            local emitCount = d:GetAttribute("EmitCount") or 18
            pcall(function()
                d:Emit(emitCount)
            end)
        elseif d:IsA("Sound") then
            pcall(function()
                d:Play()
            end)
        end
    end
    task.delay(3.5, function()
        if clone and clone.Parent then
            clone:Destroy()
        end
    end)
end

local function findThrowVfx(rodName)
    if not VfxFolder or not rodName then
        return nil, nil
    end
    local compact = rodName:gsub("[^%w]", "")
    local candidates = {
        compact .. "Throw",
        rodName .. "Throw",
        (rodName:gsub("^1x1x1x1 ", ""):gsub("[^%w]", "")) .. "Throw",
    }
    for _, key in ipairs(candidates) do
        local vfx = VfxFolder:FindFirstChild(key)
        if vfx then
            local data = type(RodThrowVFXData) == "table" and RodThrowVFXData[key]
            return vfx, data and data.Offset or CFrame.new()
        end
    end
    return nil, nil
end

local function findDiveVfx(rodName)
    if not VfxFolder or not rodName then
        return nil
    end
    return VfxFolder:FindFirstChild(rodName .. " Dive")
end

local function findImpactVfx(rodName)
    if not VfxFolder or not rodName then
        return nil
    end
    return VfxFolder:FindFirstChild(rodName .. " Impact")
end

local function tryReplaceAnimTrack(animator, track, rodName, player)
    local p = player or LP
    local isGuard = (p == LP) and S.animGuard or S.playerAnimGuard[p]
    if isGuard or not S.cfg.copyAnims or type(AnimationsMod) ~= "table" or not rodName then
        return
    end
    local anim = track and track.Animation
    if not anim then
        return
    end
    local state = defaultAnimIdToState[anim.AnimationId]
    if not state then
        for _, st in ipairs(rodAnimStates) do
            if anim.Name == st or anim.Name:sub(-#st - 3) == (" - " .. st) then
                state = st
                break
            end
        end
    end
    if not state then
        return
    end

    if state == "StartRodCharge" then
        if p == LP then
            playRodSound(rodName, {
                rodName .. " - Cast",
                rodName .. " Custom Cast",
                rodName .. " Cast",
            })
        end
    elseif state == "RodThrow" then
        if p == LP then
            playRodSound(rodName, {
                rodName .. " - Throw",
                rodName .. " Throw",
            })
        end
        local throwVfx, offset = findThrowVfx(rodName)
        local char = p.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if throwVfx and hrp then
            emitVfxPart(throwVfx, hrp.CFrame * (offset or CFrame.new()))
        end
    end
    local targetEntry = AnimationsMod[rodName .. " - " .. state]
    if type(targetEntry) ~= "table" or not targetEntry.Animation then
        return
    end
    if anim.AnimationId == targetEntry.AnimationId then
        return
    end
    if p == LP then
        S.animGuard = true
    else
        S.playerAnimGuard[p] = true
    end
    local trackList
    if p == LP then
        trackList = S.activeAnimTracks
    else
        S.playerAnimTracks[p] = S.playerAnimTracks[p] or {}
        trackList = S.playerAnimTracks[p]
    end
    pcall(function()
        -- Mute original track without stopping it so game's Ended/Stopped/MarkerReached events still fire!
        track:AdjustWeight(0.0001, 0)
        local newTrack = animator:LoadAnimation(targetEntry.Animation)
        newTrack.Priority = animStatePriority[state] or targetEntry.AnimationPriority or Enum.AnimationPriority.Action
        if targetEntry.Looped ~= nil then
            newTrack.Looped = targetEntry.Looped
        end
        newTrack:Play(0.06, 1, track.Speed ~= 0 and track.Speed or 1)
        table.insert(trackList, newTrack)
        local function stopAndPrune()
            pcall(function()
                newTrack:Stop(0.05)
            end)
            local idx = table.find(trackList, newTrack)
            if idx then
                table.remove(trackList, idx)
            end
        end
        track.Stopped:Once(stopAndPrune)
        track.Ended:Once(stopAndPrune)
    end)
    if p == LP then
        S.animGuard = false
    else
        S.playerAnimGuard[p] = false
    end
end

startRodAnimHook = function(rodName, player)
    local p = player or LP
    stopRodAnimHook(p)
    if not S.cfg.copyAnims or not rodName then
        return
    end
    local char = p and p.Character
    if not char or not char:FindFirstChild("!!!EQUIPPED_TOOL!!!") then
        return
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then
        return
    end
    for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
        tryReplaceAnimTrack(animator, t, rodName, p)
    end
    local c = animator.AnimationPlayed:Connect(function(t)
        local curRod = (p == LP) and S.activeRod or S.playerOverrides[p]
        if alive() and curRod == rodName and char:FindFirstChild("!!!EQUIPPED_TOOL!!!") then
            tryReplaceAnimTrack(animator, t, rodName, p)
        end
    end)
    if p == LP then
        S.animConn = c
    else
        S.playerAnimConns[p] = c
    end
end

local setThreadId = setthreadidentity or (syn and syn.set_thread_identity)
local function elevate()
    if setThreadId then
        pcall(setThreadId, 8)
    end
end

local function updateStatusLabel()
    if S.statusLabel and S.statusLabel.set_text then
        elevate()
        pcall(function()
            S.statusLabel:set_text(S.activeRod and ("Rod: " .. S.activeRod) or "Original (No override)")
        end)
    end
end

local function applyRodVisual(rodName)
    local ok, msg = applyRodVisualToPlayer(LP, rodName)
    if ok then
        S.activeRod = rodName
        updateStatusLabel()
        applyHotbarUiSpoof(rodName)
        startRodAnimHook(rodName)
        playRodSound(rodName, { "Equip - " .. rodName })
        if S.cfg.autoRodAura then
            if resetAuraVisual then
                resetAuraVisual()
            end
            if aurasByName[rodName] and applyAuraVisual then
                applyAuraVisual(rodName)
            end
        end
    end
    return ok, msg
end

local function resetRodVisual()
    S.activeRod = nil
    updateStatusLabel()
    clearRodVisual(LP)
    restoreHotbarUiSpoof()
    stopRodAnimHook()
    if resetAuraVisual then
        resetAuraVisual()
    end
end

-- 2. Halo Visual
local function resetHaloVisual()
    S.activeHalo = nil
    S.haloWeld = nil
    local char = LP.Character
    if char then
        clearTagged(char, tagHalo)
    end
end

local function applyHaloVisual(haloName)
    local def = halosByName[haloName]
    if not def then
        return false, "Halo not found: " .. tostring(haloName)
    end
    local char = LP.Character
    local head = char and char:FindFirstChild("Head")
    if not head then
        return false, "Character Head not found"
    end

    local okM, clone = pcall(function()
        return ModelProvider:GetModel(LP, "Halos", { Id = def.Data.Id })
    end)
    if not okM or not clone then
        return false, "Failed to build halo model"
    end

    resetHaloVisual()
    S.activeHalo = haloName
    clone.Name = tagHalo
    local okW, rootWeld = weldModelToPart(clone, head, CFrame.new(0, 1.45, 0), true)
    if not okW then
        clone:Destroy()
        return false, "Halo model has no BasePart"
    end
    S.haloWeld = rootWeld
    clone.Parent = char
    return true, "Applied halo visual: " .. haloName
end

-- 3. Lantern Visual
local function resetLanternVisual()
    S.activeLantern = nil
    local char = LP.Character
    if not char then
        return
    end
    clearTagged(char, tagLantern)
    local orig = char:FindFirstChild("!!!FISHING_LANTERN!!!")
    if orig then
        setHiddenState(orig, false)
    end
end

local function applyLanternVisual(lanternName)
    local def = lanternsByName[lanternName]
    if not def then
        return false, "Lantern not found: " .. tostring(lanternName)
    end
    local char = LP.Character
    local torso = char and (char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
    if not torso then
        return false, "Character Torso not found"
    end

    local okM, clone = pcall(function()
        return ModelProvider:GetModel(LP, "Lanterns", { Id = def.Data.Id })
    end)
    if not okM or not clone then
        return false, "Failed to build lantern model"
    end

    resetLanternVisual()
    S.activeLantern = lanternName
    local orig = char:FindFirstChild("!!!FISHING_LANTERN!!!")
    if orig then
        setHiddenState(orig, true)
    end

    clone.Name = tagLantern
    local offset = orig and orig:IsA("BasePart") and (torso.CFrame:ToObjectSpace(orig.CFrame))
        or CFrame.new(-0.9, -0.8, 0.5)
    if not weldModelToPart(clone, torso, offset) then
        clone:Destroy()
        if orig then
            setHiddenState(orig, false)
        end
        return false, "Lantern model has no BasePart"
    end
    clone.Parent = char
    return true, "Applied lantern visual: " .. lanternName
end

clearCastLine = function(player)
    local p = player or LP
    if p == LP then
        disconnectList(S.lineBlockConns)
    else
        local list = S.playerLineBlockConns[p]
        if list then
            disconnectList(list)
            S.playerLineBlockConns[p] = nil
        end
    end
    local vis = getVisualRod(p, "eq")
    if vis and vis.Parent then
        for _, d in ipairs(vis:GetDescendants()) do
            if d:IsA("Beam") and d:GetAttribute("__NSMW_LineTerminal") then
                d.Attachment1 = nil
                d.Enabled = false
            end
        end
    end
end

syncCastLine = function(player, castModelOverride)
    local p = player or LP
    clearCastLine(p)
    local activeName = (p == LP) and S.activeRod or S.playerOverrides[p]
    if not activeName then
        return
    end
    local cosmeticFolder = workspace:FindFirstChild("CosmeticFolder")
    local castModel = castModelOverride
        or ((p == LP) and S.castBaitRef or (cosmeticFolder and cosmeticFolder:FindFirstChild(tostring(p.UserId))))
    if not castModel or not castModel.Parent then
        return
    end
    local char = p.Character
    local eq = char and char:FindFirstChild("!!!EQUIPPED_TOOL!!!")
    local vis = getVisualRod(p, "eq")
    if not eq or not vis or not vis.Parent then
        return
    end

    local visLineBeams = {}
    for _, d in ipairs(vis:GetDescendants()) do
        if d:IsA("Beam") and d.Name:match("^%d") then
            table.insert(visLineBeams, d)
        end
    end
    if #visLineBeams == 0 then
        return
    end

    local baitAttach = castModel:FindFirstChildWhichIsA("Attachment", true)
    if not baitAttach then
        local targetInst = castModel:IsA("BasePart") and castModel
            or castModel:FindFirstChildWhichIsA("BasePart", true)
        if not targetInst then
            return
        end
        baitAttach = Instance.new("Attachment")
        baitAttach.Name = "__NSMW_BaitAttach"
        baitAttach.Parent = targetInst
    end

    local blockList
    if p == LP then
        blockList = S.lineBlockConns
    else
        blockList = {}
        S.playerLineBlockConns[p] = blockList
    end

    for _, d in ipairs(eq:GetDescendants()) do
        if d:IsA("Beam") and d.Name:match("^%d") and not d:IsDescendantOf(vis) then
            d.Enabled = false
            blockList[#blockList + 1] = d:GetPropertyChangedSignal("Enabled"):Connect(function()
                local curActive = (p == LP) and S.activeRod or S.playerOverrides[p]
                if alive() and curActive and castModel.Parent and d.Enabled then
                    d.Enabled = false
                end
            end)
        end
    end

    for _, b in ipairs(visLineBeams) do
        if b:GetAttribute("__NSMW_LineTerminal") then
            b.Attachment1 = baitAttach
        end
        b.Enabled = true
    end
end

-- 4. Bait Visual (Equipped + Cast Water Bobber)
local function clearCastBaitOverlay()
    if S.castBaitOverlay then
        pcall(function()
            S.castBaitOverlay:Destroy()
        end)
        S.castBaitOverlay = nil
    end
    if S.castBaitRef and S.castBaitRef.Parent then
        pcall(setHiddenState, S.castBaitRef, false)
    end
end

local function buildCastBaitOverlay(raw)
    local holder = Instance.new("Model")
    holder.Name = tagCastBait
    prepCloneNonColliding(raw)
    local root = raw:IsA("BasePart") and raw
        or (raw:IsA("Model") and raw.PrimaryPart)
        or raw:FindFirstChildWhichIsA("BasePart", true)
    if not root then
        raw:Destroy()
        holder:Destroy()
        return nil
    end
    if raw:IsA("BasePart") then
        raw.Anchored = true
    end
    for _, d in ipairs(raw:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = true
        elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") then
            d.Enabled = true
        end
    end
    raw.Parent = holder
    holder.PrimaryPart = root
    return holder
end

local function syncCastBaitVisual()
    clearCastBaitOverlay()
    if not S.activeBait or not S.castBaitRef or not S.castBaitRef.Parent then
        return
    end
    local def = baitsByName[S.activeBait]
    if not def then
        return
    end
    local okM, raw = pcall(function()
        return ModelProvider:GetModel(LP, "Baits", { Id = def.Data.Id })
    end)
    if not okM or not raw then
        return
    end
    local overlay = buildCastBaitOverlay(raw)
    if not overlay then
        return
    end
    setHiddenState(S.castBaitRef, true)
    overlay:PivotTo(S.castBaitRef:GetPivot())
    overlay.Parent = workspace.CurrentCamera
    S.castBaitOverlay = overlay
end

local function resetBaitVisual()
    S.activeBait = nil
    clearCastBaitOverlay()
    local char = LP.Character
    if not char then
        return
    end
    clearTagged(char, tagBait)
    local orig = char:FindFirstChild("!!!FISHING_BAIT_MODEL!!!")
    if orig then
        setHiddenState(orig, false)
    end
end

local function applyBaitVisual(baitName)
    local def = baitsByName[baitName]
    if not def then
        return false, "Bait not found: " .. tostring(baitName)
    end
    local char = LP.Character
    if not char then
        return false, "Character not found"
    end
    local orig = char:FindFirstChild("!!!FISHING_BAIT_MODEL!!!")
    local anchor = (orig and orig:IsA("BasePart") and orig)
        or char:FindFirstChild("Left Arm")
        or char:FindFirstChild("LeftHand")
    if not anchor then
        return false, "No anchor part found for bait"
    end

    local okM, clone = pcall(function()
        return ModelProvider:GetModel(LP, "Baits", { Id = def.Data.Id })
    end)
    if not okM or not clone then
        return false, "Failed to build bait model"
    end

    resetBaitVisual()
    S.activeBait = baitName
    if orig then
        setHiddenState(orig, true)
    end

    clone.Name = tagBait
    local offset = (orig and anchor == orig) and CFrame.new() or CFrame.new(0, -1, 0)
    if not weldModelToPart(clone, anchor, offset) then
        clone:Destroy()
        if orig then
            setHiddenState(orig, false)
        end
        return false, "Bait model has no BasePart"
    end
    clone.Parent = char
    syncCastBaitVisual()
    return true, "Applied bait visual: " .. baitName
end

-- 5. Pet Companion Visual
local function resetPetVisual()
    S.activePet = nil
    S.petWeld = nil
    local char = LP.Character
    if char then
        clearTagged(char, tagPet)
    end
end

local function applyPetVisual(petName)
    local def = petsByName[petName]
    if not def then
        return false, "Pet not found: " .. tostring(petName)
    end
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false, "HumanoidRootPart not found"
    end

    local okM, clone = pcall(function()
        return ModelProvider:GetModel(LP, "Pets", { Id = def.Data.Id })
    end)
    if not okM or not clone then
        return false, "Failed to build pet model"
    end

    resetPetVisual()
    S.activePet = petName
    clone.Name = tagPet
    local okW, rootWeld = weldModelToPart(clone, hrp, CFrame.new(2.8, 1.4, 1.5), true)
    if not okW then
        clone:Destroy()
        return false, "Pet model has no BasePart"
    end
    S.petWeld = rootWeld
    clone.Parent = char
    return true, "Applied pet companion: " .. petName
end

-- 5b. Emote Player (Client-Side)
local function stopEmoteVisual()
    if S.activeEmoteTrack then
        pcall(function()
            S.activeEmoteTrack:Stop(0.15)
        end)
        S.activeEmoteTrack = nil
    end
end

local function playEmoteVisual(emoteName)
    local def = allEmotesByName[emoteName]
    if not def or not def.AnimationId then
        return false, "Emote not found or missing AnimationId: " .. tostring(emoteName)
    end
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then
        return false, "Animator not found"
    end
    stopEmoteVisual()
    local anim = Instance.new("Animation")
    anim.AnimationId = def.AnimationId
    local ok, tr = pcall(function()
        return animator:LoadAnimation(anim)
    end)
    anim:Destroy()
    if not ok or not tr then
        return false, "Failed to load emote animation"
    end
    tr.Priority = def.AnimationPriority or Enum.AnimationPriority.Action3
    if def.Looped ~= nil then
        tr.Looped = def.Looped
    end
    tr:Play(0.12, 1, def.PlaybackSpeed or 1)
    S.activeEmoteTrack = tr
    return true, "Playing emote: " .. emoteName
end

-- 5c. Zero-Touch Visual Boat Overlay (CurrentCamera + LocalTransparencyModifier, never modifies workspace.Vehicles!)
local function getBoatBasePart(boat)
    if not boat then
        return nil
    end
    return boat:FindFirstChild("Base")
        or (boat:IsA("Model") and boat.PrimaryPart)
        or boat:FindFirstChildWhichIsA("BasePart", true)
end

local function buildCleanBoatVisual(src)
    local holder = Instance.new("Model")
    holder.Name = src.Name
    local clone = src:Clone()
    for _, d in ipairs(clone:GetDescendants()) do
        if
            d:IsA("BaseScript")
            or d:IsA("ProximityPrompt")
            or d:IsA("Seat")
            or d:IsA("VehicleSeat")
            or d:IsA("Constraint")
            or d:IsA("WeldConstraint")
            or d:IsA("JointInstance")
            or d:IsA("BodyMover")
            or d:IsA("Sound")
        then
            d:Destroy()
        elseif d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
        end
    end
    local primary = getBoatBasePart(clone)
    if not primary then
        clone:Destroy()
        holder:Destroy()
        return nil
    end
    clone.Parent = holder
    holder.PrimaryPart = primary
    return holder
end

local function getBoatOptionNames()
    local list = {}
    for name in pairs(S.boatCache) do
        table.insert(list, name)
    end
    table.sort(list)
    return list
end

local function refreshBoatDropdown()
    if S.boatDropdown and S.boatDropdown.set_options then
        S.boatDropdown:set_options(getBoatOptionNames())
    end
end

local function tryCacheBoat(name, src)
    if not name or not src or S.boatCache[name] then
        return false
    end
    if not src:FindFirstChildWhichIsA("BasePart", true) then
        return false
    end
    local ok, tpl = pcall(buildCleanBoatVisual, src)
    if ok and tpl then
        S.boatCache[name] = tpl
        refreshBoatDropdown()
        return true
    end
    return false
end

local function watchVehicleForCache(v)
    if not v or not v:IsA("Instance") or S.boatCache[v.Name] then
        return
    end
    if tryCacheBoat(v.Name, v) then
        return
    end
    -- StreamingEnabled: wait until parts stream in
    local conn
    conn = v.ChildAdded:Connect(function()
        if not alive() or S.boatCache[v.Name] then
            if conn then
                conn:Disconnect()
            end
            return
        end
        task.delay(0.35, function()
            if alive() and v and v.Parent and tryCacheBoat(v.Name, v) and conn then
                conn:Disconnect()
            end
        end)
    end)
    track(conn)
end

do
    local colBoats = Collection:FindFirstChild("Boats")
    if colBoats then
        for _, c in ipairs(colBoats:GetChildren()) do
            tryCacheBoat(c.Name, c)
        end
    end
    for _, assetName in ipairs({ "AirShip", "SubmarineObject", "UFO", "Sky Taxi" }) do
        local a = AssetsFolder:FindFirstChild(assetName)
        if a then
            tryCacheBoat("[Custom] " .. assetName, a)
        end
    end
    local veh = workspace:FindFirstChild("Vehicles")
    if veh then
        for _, v in ipairs(veh:GetChildren()) do
            watchVehicleForCache(v)
        end
        track(veh.ChildAdded:Connect(function(v)
            if alive() then
                watchVehicleForCache(v)
            end
        end))
    end
end
S.selectedBoat = getBoatOptionNames()[1]

local function findMyBoat()
    local veh = workspace:FindFirstChild("Vehicles")
    if not veh then
        return nil
    end
    for _, v in ipairs(veh:GetChildren()) do
        if v:GetAttribute("OwnerId") == LP.UserId or v:GetAttribute("Owner") == LP.Name then
            return v
        end
    end
    return nil
end

local function setBoatLocalHidden(boat, hidden)
    if not boat then
        return
    end
    local mod = hidden and 1 or 0
    for _, d in ipairs(boat:GetDescendants()) do
        if d:IsA("BasePart") then
            d.LocalTransparencyModifier = mod
        end
    end
end

local function detachHiddenBoat()
    if S.hiddenBoatConn then
        pcall(function()
            S.hiddenBoatConn:Disconnect()
        end)
        S.hiddenBoatConn = nil
    end
    if S.hiddenBoatRef then
        pcall(setBoatLocalHidden, S.hiddenBoatRef, false)
        S.hiddenBoatRef = nil
    end
    S.hiddenBoatBase = nil
end

local function bindHiddenBoat(boat, base)
    detachHiddenBoat()
    S.hiddenBoatRef = boat
    S.hiddenBoatBase = base
    setBoatLocalHidden(boat, true)
    S.hiddenBoatConn = boat.DescendantAdded:Connect(function(d)
        if alive() and S.activeBoat and S.hiddenBoatRef == boat and d:IsA("BasePart") then
            d.LocalTransparencyModifier = 1
        end
    end)
end

local function resetBoatVisual()
    S.activeBoat = nil
    if S.boatOverlay then
        pcall(function()
            S.boatOverlay:Destroy()
        end)
        S.boatOverlay = nil
    end
    detachHiddenBoat()
end

local boatMaterials = { "Original", "Neon", "ForceField", "Glass", "Metal", "Foil", "SmoothPlastic" }
local boatColorPresets = {
    Original = nil,
    Gold = Color3.fromRGB(255, 200, 50),
    Crimson = Color3.fromRGB(235, 35, 60),
    Cyan = Color3.fromRGB(50, 230, 255),
    Purple = Color3.fromRGB(165, 65, 255),
    Emerald = Color3.fromRGB(45, 235, 130),
    White = Color3.fromRGB(245, 245, 255),
    Obsidian = Color3.fromRGB(22, 22, 30),
}
local boatColorNames = { "Original", "Gold", "Crimson", "Cyan", "Purple", "Emerald", "White", "Obsidian" }
local boatAuraNames = { "None" }
for _, an in ipairs(auraNames) do
    table.insert(boatAuraNames, an)
end

local function styleBoatOverlay(overlay)
    if not overlay then
        return
    end
    local scale = math.clamp(tonumber(S.boatScale) or 1, 0.4, 4.0)
    if scale ~= 1 and overlay:IsA("Model") then
        pcall(function()
            overlay:ScaleTo(overlay:GetScale() * scale)
        end)
    end
    local matEnum = S.boatMaterial ~= "Original" and Enum.Material[S.boatMaterial] or nil
    local col = boatColorPresets[S.boatColorPreset]
    if matEnum or col then
        for _, d in ipairs(overlay:GetDescendants()) do
            if d:IsA("BasePart") then
                if matEnum then
                    d.Material = matEnum
                end
                if col then
                    d.Color = col
                    if d:IsA("MeshPart") then
                        d.TextureID = ""
                    end
                end
            end
        end
    end
    if S.boatAura and S.boatAura ~= "None" and aurasByName[S.boatAura] and overlay.PrimaryPart then
        local auraClone = aurasByName[S.boatAura]:Clone()
        auraClone.Name = "__NSMW_BoatAura"
        for _, d in ipairs(auraClone:GetDescendants()) do
            if d:IsA("BaseScript") then
                d:Destroy()
            elseif d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide = false
                d.CanTouch = false
                d.CanQuery = false
                d.Transparency = 1
                d.CFrame = overlay.PrimaryPart.CFrame
            elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") then
                d.Enabled = true
            end
        end
        auraClone.Parent = overlay
    end
end

local function applyBoatVisual(boatName)
    local tpl = S.boatCache[boatName]
    if not tpl then
        return false, "Boat model not cached yet: " .. tostring(boatName)
    end
    local myBoat = findMyBoat()
    if not myBoat then
        return false, "Spawn your boat first!"
    end
    local base = getBoatBasePart(myBoat)
    if not base then
        return false, "Your boat parts are not streamed in yet"
    end

    resetBoatVisual()
    S.activeBoat = boatName
    bindHiddenBoat(myBoat, base)

    local overlay = tpl:Clone()
    overlay.Name = tagBoat
    styleBoatOverlay(overlay)
    overlay:PivotTo(base.CFrame)
    overlay.Parent = workspace.CurrentCamera
    S.boatOverlay = overlay
    return true, "Applied visual boat: " .. boatName
end

local function refreshBoatStyle()
    if S.activeBoat and S.boatCache[S.activeBoat] then
        return applyBoatVisual(S.activeBoat)
    end
    local myBoat = findMyBoat()
    if myBoat then
        tryCacheBoat(myBoat.Name, myBoat)
        if S.boatCache[myBoat.Name] then
            return applyBoatVisual(myBoat.Name)
        end
    end
    return false, "Spawn your boat first!"
end

local function loadBoatFromAssetId(idStr)
    local digits = tostring(idStr or ""):match("%d+")
    if not digits then
        return false, "Enter a valid numeric Asset ID"
    end
    local ok, objs = pcall(function()
        return game:GetObjects("rbxassetid://" .. digits)
    end)
    if not ok or type(objs) ~= "table" or not objs[1] then
        return false, "Failed to load Asset ID " .. digits
    end
    local raw = objs[1]
    local tpl = buildCleanBoatVisual(raw)
    for _, o in ipairs(objs) do
        pcall(function()
            o:Destroy()
        end)
    end
    if not tpl then
        return false, "Asset " .. digits .. " has no BasePart"
    end
    local label = "[Asset] " .. digits
    S.boatCache[label] = tpl
    refreshBoatDropdown()
    return applyBoatVisual(label)
end

local function applyCustomModelAsBoat(labelName, itemType, id, scaleMult, meta)
    local myBoat = findMyBoat()
    if not myBoat then
        return false, "Spawn your boat first!"
    end
    local okM, raw = pcall(function()
        return ModelProvider:GetModel(LP, itemType, { Id = id, Metadata = meta })
    end)
    if not okM or not raw then
        return false, "Failed to build model"
    end
    if scaleMult and scaleMult ~= 1 and raw:IsA("Model") then
        pcall(function()
            raw:ScaleTo(raw:GetScale() * scaleMult)
        end)
    end
    local tpl = buildCleanBoatVisual(raw)
    raw:Destroy()
    if not tpl then
        return false, "Model has no BasePart"
    end
    S.boatCache[labelName] = tpl
    refreshBoatDropdown()
    return applyBoatVisual(labelName)
end

track(RunService.RenderStepped:Connect(function()
    if not alive() then
        return
    end
    if S.castBaitOverlay then
        if S.castBaitRef and S.castBaitRef.Parent then
            S.castBaitOverlay:PivotTo(S.castBaitRef:GetPivot())
        else
            clearCastBaitOverlay()
        end
    end
    if not S.activeBoat then
        return
    end
    local myBoat = (S.hiddenBoatRef and S.hiddenBoatRef.Parent) and S.hiddenBoatRef or findMyBoat()
    if not myBoat then
        if S.boatOverlay then
            S.boatOverlay:Destroy()
            S.boatOverlay = nil
        end
        detachHiddenBoat()
        return
    end
    local base = (S.hiddenBoatRef == myBoat and S.hiddenBoatBase and S.hiddenBoatBase.Parent) and S.hiddenBoatBase
        or getBoatBasePart(myBoat)
    if not base then
        return
    end
    if S.hiddenBoatRef ~= myBoat or not S.boatOverlay or not S.boatOverlay.Parent then
        local tpl = S.boatCache[S.activeBoat]
        if tpl then
            if S.boatOverlay then
                S.boatOverlay:Destroy()
            end
            if S.hiddenBoatRef ~= myBoat then
                bindHiddenBoat(myBoat, base)
            else
                S.hiddenBoatBase = base
            end
            local overlay = tpl:Clone()
            overlay.Name = tagBoat
            styleBoatOverlay(overlay)
            overlay.Parent = workspace.CurrentCamera
            S.boatOverlay = overlay
        end
    end
    if S.boatOverlay then
        S.boatOverlay:PivotTo(base.CFrame)
    end
end))

-- Smooth bobbing/floating Heartbeat for Halo & Pet
track(RunService.Heartbeat:Connect(function()
    if not alive() then
        return
    end
    local t = os.clock()
    if S.haloWeld and S.haloWeld.Parent then
        S.haloWeld.C0 = CFrame.new(0, 1.45 + math.sin(t * 2.5) * 0.14, 0)
    else
        S.haloWeld = nil
    end
    if S.petWeld and S.petWeld.Parent then
        S.petWeld.C0 = CFrame.new(2.8, 1.4 + math.sin(t * 2.2) * 0.25, 1.5)
    else
        S.petWeld = nil
    end
end))

-- 6. Aura VFX Visual
resetAuraVisual = function(player)
    local p = player or LP
    local instList = (p == LP) and S.auraInstances or S.playerAuraInstances[p]
    if p == LP then
        S.activeAura = nil
    end
    if instList then
        for _, inst in ipairs(instList) do
            pcall(function()
                inst:Destroy()
            end)
        end
        table.clear(instList)
        if p ~= LP then
            S.playerAuraInstances[p] = nil
        end
    end
    local char = p and p.Character
    if char then
        clearTagged(char, tagAura)
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then
            clearTagged(hrp, tagAura)
        end
    end
end

local function enableAuraEffects(inst)
    local function enableOne(d)
        if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") then
            d.Enabled = true
        end
    end
    enableOne(inst)
    for _, d in ipairs(inst:GetDescendants()) do
        enableOne(d)
    end
end

applyAuraVisual = function(auraName, player)
    local p = player or LP
    local src = aurasByName[auraName]
    if not src then
        return false, "Aura not found: " .. tostring(auraName)
    end
    local char = p and p.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false, "HumanoidRootPart not found"
    end

    resetAuraVisual(p)
    local instList
    if p == LP then
        S.activeAura = auraName
        instList = S.auraInstances
    else
        instList = {}
        S.playerAuraInstances[p] = instList
    end

    local clone = src:Clone()
    clone.Name = tagAura
    prepCloneNonColliding(clone)

    local limbMap = {
        HumanoidRootPart = hrp,
        Head = char:FindFirstChild("Head"),
        Torso = char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"),
        ["Left Arm"] = char:FindFirstChild("Left Arm") or char:FindFirstChild("LeftUpperArm"),
        ["Right Arm"] = char:FindFirstChild("Right Arm") or char:FindFirstChild("RightUpperArm"),
        ["Left Leg"] = char:FindFirstChild("Left Leg") or char:FindFirstChild("LeftUpperLeg"),
        ["Right Leg"] = char:FindFirstChild("Right Leg") or char:FindFirstChild("RightUpperLeg"),
    }

    local attachedAny = false
    local attachedFolders = false
    for _, c in ipairs(clone:GetChildren()) do
        local limb = limbMap[c.Name]
        if c:IsA("BasePart") and limb then
            attachedAny = true
            c.Transparency = 1
            c.CFrame = limb.CFrame
            local w = Instance.new("WeldConstraint")
            w.Part0 = limb
            w.Part1 = c
            w.Parent = c
        elseif c:IsA("Folder") and limb then
            attachedFolders = true
            local anchorPart = Instance.new("Part")
            anchorPart.Name = tagAura .. "_" .. c.Name
            anchorPart.Size = limb.Size
            anchorPart.Transparency = 1
            prepPartNonColliding(anchorPart)
            anchorPart.CFrame = limb.CFrame
            local w = Instance.new("WeldConstraint")
            w.Part0 = limb
            w.Part1 = anchorPart
            w.Parent = anchorPart
            for _, child in ipairs(c:GetChildren()) do
                child.Parent = anchorPart
                enableAuraEffects(child)
            end
            anchorPart.Parent = workspace.CurrentCamera
            table.insert(instList, anchorPart)
        end
    end

    if attachedFolders and not attachedAny then
        clone:Destroy()
        return true, "Applied aura VFX: " .. auraName
    end

    if not attachedAny then
        local hasPart = clone:IsA("BasePart") or clone:FindFirstChildWhichIsA("BasePart", true) ~= nil
        if hasPart then
            weldModelToPart(clone, hrp, CFrame.new())
        else
            local anchorPart = Instance.new("Part")
            anchorPart.Name = tagAura .. "_HRP"
            anchorPart.Size = hrp.Size
            anchorPart.Transparency = 1
            prepPartNonColliding(anchorPart)
            anchorPart.CFrame = hrp.CFrame
            local w = Instance.new("WeldConstraint")
            w.Part0 = hrp
            w.Part1 = anchorPart
            w.Parent = anchorPart
            for _, d in ipairs(clone:GetChildren()) do
                if d:IsA("Attachment") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Trail") then
                    d.Parent = anchorPart
                    enableAuraEffects(d)
                end
            end
            anchorPart.Parent = workspace.CurrentCamera
            table.insert(instList, anchorPart)
            clone:Destroy()
            return true, "Applied aura VFX: " .. auraName
        end
    end

    enableAuraEffects(clone)
    clone.Parent = workspace.CurrentCamera
    table.insert(instList, clone)
    return true, "Applied aura VFX: " .. auraName
end

-- 7. Hold Fish Visual
local function resetFishVisual()
    S.activeFish = nil
    if S.activeFishTrack then
        pcall(function()
            S.activeFishTrack:Stop(0.12)
        end)
        S.activeFishTrack = nil
    end
    local char = LP.Character
    if char then
        clearTagged(char, tagFish)
    end
end

local function applyFishVisual(fishName)
    local def = fishByName[fishName]
    if not def then
        return false, "Fish not found: " .. tostring(fishName)
    end
    local char = LP.Character
    if not char then
        return false, "Character not found"
    end

    local scale = math.clamp(tonumber(S.fishScale) or 1, 0.2, 6)
    local fakeWeight = nil
    if type(def.Weight) == "table" and def.Weight.Default ~= nil then
        local dw = def.Weight.Default
        local minW, maxW
        if typeof(dw) == "NumberRange" then
            minW, maxW = dw.Min, dw.Max
        elseif type(dw) == "table" then
            minW, maxW = dw[1] or 1, dw[2] or dw[1] or 1
        elseif type(dw) == "number" then
            minW, maxW = dw, dw
        end
        if minW and maxW then
            fakeWeight = minW + (maxW - minW) * math.clamp((scale - 0.2) / 2.8, 0, 1)
        end
    end
    if not fakeWeight then
        fakeWeight = scale >= 2.2 and 20 or (scale >= 1.3 and 8 or 2)
    end

    local meta = {
        Shiny = S.fishShiny or nil,
        VariantId = (S.fishVariant and S.fishVariant ~= "None") and S.fishVariant or nil,
        Weight = fakeWeight,
    }

    resetFishVisual()
    S.activeFish = fishName

    local placed = nil
    if Welder and type(Welder.placeModel) == "function" then
        local okW, mod = pcall(function()
            return Welder.placeModel(def, {
                character = char,
                parent = char,
                selectedItem = { Id = def.Data.Id, Metadata = meta },
                weight = fakeWeight,
                shouldWait = false,
            })
        end)
        if okW and mod then
            placed = mod
            placed.Name = tagFish
            if scale ~= 1 and placed:IsA("Model") then
                pcall(function()
                    placed:ScaleTo(placed:GetScale() * scale)
                end)
            end
        end
    end

    if not placed then
        local arm = char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHand")
        if not arm then
            return false, "Character arm not found"
        end
        local okM, clone = pcall(function()
            return ModelProvider:GetModel(LP, "Fish", { Id = def.Data.Id, Metadata = meta })
        end)
        if not okM or not clone then
            return false, "Failed to build fish model"
        end
        clone.Name = tagFish
        if scale ~= 1 and clone:IsA("Model") then
            pcall(function()
                clone:ScaleTo(clone:GetScale() * scale)
            end)
        end
        if not weldModelToPart(clone, arm, CFrame.new(0, -1.0, -0.2)) then
            clone:Destroy()
            return false, "Fish model has no BasePart"
        end
        clone.Parent = char
    end

    local gv = def.GripVersion
    local holdKey
    if gv and gv >= 1 and gv <= 3 then
        holdKey = "HoldFish" .. tostring(gv)
    elseif fakeWeight >= 15 then
        holdKey = "HoldFish3"
    elseif fakeWeight >= 5 then
        holdKey = "HoldFish2"
    else
        holdKey = "HoldFish1"
    end

    if type(AnimationsMod) == "table" then
        local entry = AnimationsMod[holdKey]
        local hum = char:FindFirstChildOfClass("Humanoid")
        local animator = hum and hum:FindFirstChildOfClass("Animator")
        if animator and type(entry) == "table" and entry.Animation then
            pcall(function()
                local tr = animator:LoadAnimation(entry.Animation)
                tr.Priority = entry.AnimationPriority or Enum.AnimationPriority.Action2
                tr.Looped = true
                tr:Play(0.1)
                S.activeFishTrack = tr
            end)
        end
    end
    return true, "Holding fish visual: " .. fishName
end

-- 8. Overhead Nameplate & Title Spoofer
local function getOverheadLabels()
    local char = LP.Character
    local head = char and char:FindFirstChild("Head")
    local overhead = head and head:FindFirstChild("Overhead")
    if not overhead then
        return nil
    end
    local labels = { header = nil, lvl = nil, clan = nil, rap = nil }
    for _, d in ipairs(overhead:GetDescendants()) do
        if d:IsA("TextLabel") then
            local pName = d.Parent and d.Parent.Name
            if d.Name == "Header" then
                labels.header = d
            elseif pName == "LevelContainer" or d.Text:find("^Lvl:") then
                labels.lvl = d
            elseif pName == "RapContainer" or d.Text:find("RAP$") then
                labels.rap = d
            elseif pName == "ClanContainer" or (d.Name == "Label" and not d.Text:find("^Lvl:") and not d.Text:find("RAP$")) then
                labels.clan = d
            end
        end
    end
    return labels
end

local function setOverheadText(lbl, newText)
    if not lbl then
        return
    end
    if S.origOverhead[lbl] == nil then
        S.origOverhead[lbl] = lbl.Text
    end
    lbl.Text = newText
end

local function applyOverheadVisual(titleText, rapText)
    local labels = getOverheadLabels()
    if not labels then
        return false, "Head.Overhead not found"
    end
    if titleText and titleText ~= "" then
        S.activeOverheadTitle = titleText
        setOverheadText(labels.clan, titleText)
    end
    if rapText and rapText ~= "" then
        S.activeOverheadRap = rapText
        setOverheadText(labels.rap, rapText)
    end
    return true, "Updated overhead nameplate"
end

local function applyOverheadGradient(presetName)
    local seq = gradPresets[presetName]
    local labels = getOverheadLabels()
    if not seq or not labels or not labels.header then
        return false, "Overhead Header not found"
    end
    S.activeOverheadGrad = presetName
    local old = labels.header:FindFirstChild(tagGrad)
    if old then
        old:Destroy()
    end
    local grad = Instance.new("UIGradient")
    grad.Name = tagGrad
    grad.Color = seq
    grad.Parent = labels.header
    return true, "Applied " .. presetName .. " nameplate gradient"
end

local function resetOverheadVisual()
    S.activeOverheadTitle = nil
    S.activeOverheadRap = nil
    S.activeOverheadGrad = nil
    for lbl, orig in pairs(S.origOverhead) do
        if lbl and lbl.Parent then
            lbl.Text = orig
        end
    end
    table.clear(S.origOverhead)
    local labels = getOverheadLabels()
    if labels and labels.header then
        local old = labels.header:FindFirstChild(tagGrad)
        if old then
            old:Destroy()
        end
    end
end

-- 9. Inventory Unlock All (Client-side Replion Data)
local function setCategoryUnlocked(category, catalogByName, enabled, makeEntry, cfgKey)
    if not clientData then
        return false, "Replion Data not ready"
    end
    if S.invBusy[category] then
        return false, "Already updating " .. category
    end
    local list = clientData:Get({ "Inventory", category })
    if type(list) ~= "table" then
        return false, "Inventory." .. category .. " unavailable"
    end

    S.invBusy[category] = true
    S.spoofedInv[category] = S.spoofedInv[category] or {}
    local count = 0

    if enabled then
        local ownedIds = {}
        for _, item in ipairs(list) do
            if type(item) == "table" and item.Id ~= nil then
                ownedIds[item.Id] = true
            end
        end
        for _, def in pairs(catalogByName) do
            if not alive() or (cfgKey and not S.cfg[cfgKey]) then
                break
            end
            local id = def.Data and def.Data.Id
            if id ~= nil and not ownedIds[id] then
                ownedIds[id] = true
                local uuid = "__NSMW_" .. category .. "_" .. tostring(id)
                local entry = makeEntry(id, uuid)
                S.spoofedInv[category][uuid] = true
                pcall(function()
                    clientData:_insert({ "Inventory", category }, entry)
                end)
                count += 1
                if count % 30 == 0 then
                    task.wait()
                end
            end
        end
    else
        local current = clientData:Get({ "Inventory", category })
        if type(current) == "table" then
            for i = #current, 1, -1 do
                local item = current[i]
                if type(item) == "table" and item.UUID and S.spoofedInv[category][item.UUID] then
                    S.spoofedInv[category][item.UUID] = nil
                    pcall(function()
                        clientData:_remove({ "Inventory", category }, i)
                    end)
                    count += 1
                    if count % 40 == 0 then
                        task.wait()
                    end
                end
            end
        end
    end

    S.invBusy[category] = false
    return true, enabled and ("Unlocked " .. tostring(count) .. " in " .. category) or ("Restored " .. category)
end

local function setJournalUnlocked(enabled)
    if not clientData then
        return false, "Replion Data not ready"
    end
    if S.invBusy.Journal then
        return false, "Already updating Fish Journal"
    end
    local mastery = clientData:Get("CaughtFishMastery")
    if type(mastery) ~= "table" then
        return false, "CaughtFishMastery unavailable"
    end
    S.invBusy.Journal = true
    local count = 0
    if enabled then
        local now = os.time()
        for _, fishName in ipairs(allFishNames) do
            if not alive() or not S.cfg.unlockJournal then
                break
            end
            if mastery[fishName] == nil then
                S.spoofedJournal[fishName] = true
                pcall(function()
                    clientData:_set({ "CaughtFishMastery", fishName }, {
                        Count = 1,
                        Mutations = {},
                        Obtained = now,
                    })
                end)
                count += 1
                if count % 40 == 0 then
                    task.wait()
                end
            end
        end
    else
        for fishName in pairs(S.spoofedJournal) do
            S.spoofedJournal[fishName] = nil
            pcall(function()
                clientData:_set({ "CaughtFishMastery", fishName }, nil)
            end)
            count += 1
            if count % 50 == 0 then
                task.wait()
            end
        end
    end
    S.invBusy.Journal = false
    return true, enabled and ("Unlocked " .. tostring(count) .. " fish in Journal") or "Restored Fish Journal"
end

-- 10. Stats Spoofer (Client-side Replion Data + Overhead)
local function applyLevelVisual(num)
    if not clientData then
        return false, "Replion Data not ready"
    end
    local lvl = math.floor(num)
    if S.origLevel == nil then
        S.origLevel = clientData:Get("Level")
    end
    pcall(function()
        clientData:_set("Level", lvl)
    end)
    local labels = getOverheadLabels()
    if labels and labels.lvl then
        setOverheadText(labels.lvl, "Lvl: " .. tostring(lvl))
    end
    return true, "Set visual Level to " .. tostring(lvl)
end

local function applyCoinsVisual(num)
    if not clientData then
        return false, "Replion Data not ready"
    end
    if S.origCoins == nil then
        S.origCoins = clientData:Get("Coins")
    end
    pcall(function()
        clientData:_set("Coins", math.floor(num))
    end)
    return true, "Set visual Coins to " .. tostring(math.floor(num))
end

local function resetStatsVisual()
    if clientData then
        if S.origLevel ~= nil then
            pcall(function()
                clientData:_set("Level", S.origLevel)
            end)
            S.origLevel = nil
        end
        if S.origCoins ~= nil then
            pcall(function()
                clientData:_set("Coins", S.origCoins)
            end)
            S.origCoins = nil
        end
    end
end

-- Auto-reapply watchers
local function watchCharacter(player, char, connList)
    if not char then
        return
    end
    local targetList = connList or S.conns
    targetList[#targetList + 1] = char.ChildAdded:Connect(function(child)
        if not alive() then
            return
        end
        if child.Name == "!!!EQUIPPED_TOOL!!!" or child.Name == "!!!FISHING_VIEW_MODEL!!!" then
            task.defer(function()
                if not alive() then
                    return
                end
                if player == LP and S.cfg.autoReapply and S.activeRod then
                    applyRodVisual(S.activeRod)
                elseif player ~= LP and S.playerOverrides[player] then
                    applyRodVisualToPlayer(player, S.playerOverrides[player])
                end
            end)
        elseif player == LP and child.Name == "!!!FISHING_LANTERN!!!" and S.cfg.autoReapply and S.activeLantern then
            task.defer(function()
                if alive() and S.activeLantern then
                    applyLanternVisual(S.activeLantern)
                end
            end)
        elseif player == LP and child.Name == "!!!FISHING_BAIT_MODEL!!!" and S.cfg.autoReapply and S.activeBait then
            task.defer(function()
                if alive() and S.activeBait then
                    applyBaitVisual(S.activeBait)
                end
            end)
        end
    end)
    targetList[#targetList + 1] = char.ChildRemoved:Connect(function(child)
        if not alive() then
            return
        end
        if child.Name == "!!!EQUIPPED_TOOL!!!" then
            clearVisualRodSlot(player, "eq")
            stopRodAnimHook(player)
        elseif child.Name == "!!!FISHING_VIEW_MODEL!!!" then
            clearVisualRodSlot(player, "vm")
        end
    end)
end

local function unwatchTargetPlayer(player)
    local list = S.playerWatchConns[player]
    if list then
        disconnectList(list)
        S.playerWatchConns[player] = nil
    end
end

local function watchTargetPlayer(player)
    if not player or player == LP or S.playerWatchConns[player] then
        return
    end
    local list = {}
    S.playerWatchConns[player] = list
    if player.Character then
        watchCharacter(player, player.Character, list)
    end
    list[#list + 1] = player.CharacterAdded:Connect(function(char)
        if not alive() or not S.playerOverrides[player] then
            return
        end
        watchCharacter(player, char, list)
        task.delay(0.5, function()
            if alive() and S.playerOverrides[player] then
                applyRodVisualToPlayer(player, S.playerOverrides[player])
            end
        end)
    end)
end

if LP.Character then
    watchCharacter(LP, LP.Character, S.charConns)
end
track(LP.CharacterAdded:Connect(function(char)
    if not alive() then
        return
    end
    disconnectList(S.charConns)
    watchCharacter(LP, char, S.charConns)
    if S.cfg.autoReapply then
        task.delay(0.6, function()
            if not alive() then
                return
            end
            if S.activeHalo then
                applyHaloVisual(S.activeHalo)
            end
            if S.activeLantern then
                applyLanternVisual(S.activeLantern)
            end
            if S.activePet then
                applyPetVisual(S.activePet)
            end
            if S.activeAura then
                applyAuraVisual(S.activeAura)
            end
            if S.activeFish then
                applyFishVisual(S.activeFish)
            end
            if S.activeRod and S.cfg.spoofUiName then
                applyHotbarUiSpoof(S.activeRod)
            end
            if S.activeOverheadTitle or S.activeOverheadRap then
                applyOverheadVisual(S.activeOverheadTitle, S.activeOverheadRap)
            end
            if S.activeOverheadGrad then
                applyOverheadGradient(S.activeOverheadGrad)
            end
            if S.origLevel ~= nil then
                local curLvl = clientData and clientData:Get("Level")
                if curLvl then
                    applyLevelVisual(curLvl)
                end
            end
        end)
    end
end))

do
    local myUidStr = tostring(LP.UserId)
    local cosmeticFolder = workspace:FindFirstChild("CosmeticFolder")

    local function getRodTrailColorSequence(player)
        local p = player or LP
        local char = p and p.Character
        local eq = char and char:FindFirstChild("!!!EQUIPPED_TOOL!!!")
        local vis = getVisualRod(p, "eq")
        local root = (vis and vis.Parent) and vis or eq
        if not root then
            return nil
        end
        local bestSeq, bestSat = nil, 0.15
        for _, d in ipairs(root:GetDescendants()) do
            if not vis and d:IsDescendantOf(eq) and d.Name == tagRod then
                continue
            end
            if d:IsA("Beam") or d:IsA("Trail") or d:IsA("ParticleEmitter") then
                for _, kp in ipairs(d.Color.Keypoints) do
                    local _, s, v = kp.Value:ToHSV()
                    if s > bestSat and v >= 0.2 then
                        bestSat = s
                        bestSeq = d.Color
                    end
                end
            end
        end
        if bestSeq then
            return bestSeq
        end
        local bestCol
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("BasePart") then
                local origT = d:GetAttribute("__NSMW_OrigTrans")
                local t = origT ~= nil and origT or d.Transparency
                if t < 0.95 and d.Name ~= "String" and d.Name ~= "Handle" and d.Name ~= "Main" then
                    local _, s, v = d.Color:ToHSV()
                    if s > bestSat and v >= 0.2 then
                        bestSat = s
                        bestCol = d.Color
                    end
                end
            end
        end
        if bestCol then
            return ColorSequence.new(bestCol, bestCol:Lerp(Color3.new(1, 1, 1), 0.25))
        end
        return nil
    end

    local function findCaughtOwner(pos)
        if not pos then
            return nil
        end
        local now = os.clock()
        local bestPlr, bestDist = nil, math.huge
        local function consider(p)
            local t = (p == LP) and math.max(S.lastCaughtAt, S.playerLastCaughtAt[p] or 0) or (S.playerLastCaughtAt[p] or 0)
            local refPos = S.playerLastCastPos[p]
            if not refPos or (now - t > 3.5) then
                return
            end
            local dist = (pos - refPos).Magnitude
            if dist < bestDist and dist <= 25 then
                bestDist = dist
                bestPlr = p
            end
        end
        if S.activeRod or S.cfg.matchFishTrailToRod then
            consider(LP)
        end
        for p in pairs(S.playerOverrides) do
            consider(p)
        end
        return bestPlr
    end

    if cosmeticFolder then
        local existing = cosmeticFolder:FindFirstChild(myUidStr)
        if existing then
            S.castBaitRef = existing
        end
        track(cosmeticFolder.ChildAdded:Connect(function(child)
            if not alive() then
                return
            end
            if child.Name == myUidStr then
                S.castBaitRef = child
                task.defer(function()
                    if alive() and S.castBaitRef == child then
                        syncCastLine(LP, child)
                        syncCastBaitVisual()
                    end
                end)
            else
                local uid = tonumber(child.Name)
                local targetPlr = uid and Players:GetPlayerByUserId(uid)
                if targetPlr and S.playerOverrides[targetPlr] then
                    task.defer(function()
                        if alive() and child.Parent and S.playerOverrides[targetPlr] then
                            syncCastLine(targetPlr, child)
                        end
                    end)
                elseif S.cfg.matchFishTrailToRod and not child.Name:match("^PetBait_") then
                    local okPos, piv = pcall(function()
                        return child:GetPivot().Position
                    end)
                    local owner = findCaughtOwner(okPos and piv or nil)
                    local seq = owner and getRodTrailColorSequence(owner) or nil
                    if seq then
                        for _, d in ipairs(child:GetDescendants()) do
                            if d:IsA("Trail") then
                                d.Color = seq
                            end
                        end
                    end
                end
            end
        end))
        track(cosmeticFolder.ChildRemoved:Connect(function(child)
            if not alive() then
                return
            end
            local okPos, piv = pcall(function()
                return child:GetPivot().Position
            end)
            if child == S.castBaitRef then
                S.castBaitRef = nil
                S.lastCaughtAt = os.clock()
                S.playerLastCaughtAt[LP] = S.lastCaughtAt
                S.playerLastCastPos[LP] = okPos and piv or nil
                clearCastLine(LP)
                clearCastBaitOverlay()
            else
                local uid = tonumber(child.Name)
                local targetPlr = uid and Players:GetPlayerByUserId(uid)
                if targetPlr and S.playerOverrides[targetPlr] then
                    S.playerLastCaughtAt[targetPlr] = os.clock()
                    S.playerLastCastPos[targetPlr] = okPos and piv or nil
                    clearCastLine(targetPlr)
                end
            end
        end))
    end

    local function watchCollection(folderName, rawTbl, getNames, setNames, getMap, setMap, getDropdown)
        local folder = Collection:FindFirstChild(folderName)
        if not folder then
            return
        end
        track(folder.ChildAdded:Connect(function()
            if not alive() then
                return
            end
            task.defer(function()
                if not alive() then
                    return
                end
                local n, m = buildCatalog(rawTbl, folderName)
                setNames(n)
                setMap(m)
                local dd = getDropdown()
                if dd and dd.set_options then
                    elevate()
                    pcall(function()
                        dd:set_options(n)
                    end)
                end
            end)
        end))
    end
    watchCollection("Fishing Rods", rawRods, function() return rodNames end, function(v) rodNames = v end, function() return rodsByName end, function(v) rodsByName = v end, function() return S.rodDropdown end)
    watchCollection("Baits", rawBaits, function() return baitNames end, function(v) baitNames = v end, function() return baitsByName end, function(v) baitsByName = v end, function() return S.baitDropdown end)
end

--[[ AUTO FISHING DISABLED FOR DETECTION TEST
-- Pure Input Simulation (Zero Remote / Zero Coordinator touch)
local function getSafeClickPos()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local x = math.floor(vp.X * 0.5 + math.random(-35, 35))
    local y = math.floor(vp.Y * 0.25 + math.random(-20, 20))
    local gui = S.window and S.window._gui
    if gui and gui.Parent then
        for _, f in ipairs(gui:GetChildren()) do
            if f:IsA("Frame") and f.Visible and f.AbsoluteSize.X > 200 then
                local p, sz = f.AbsolutePosition, f.AbsoluteSize
                if x >= p.X and x <= p.X + sz.X and y >= p.Y and y <= p.Y + sz.Y then
                    x = (p.X > 120) and math.floor(p.X * 0.5) or math.floor(math.min(vp.X - 40, p.X + sz.X + 60))
                end
            end
        end
    end
    return x, y
end

local function sendMouseDown()
    S.autoMouseDown = true
    local x, y = getSafeClickPos()
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        end)
    elseif mouse1press then
        pcall(mouse1press)
    end
end

local function sendMouseUp()
    S.autoMouseDown = false
    local x, y = getSafeClickPos()
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
        end)
    elseif mouse1release then
        pcall(mouse1release)
    end
end

local function sendMouseClick()
    local x, y = getSafeClickPos()
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        end)
        task.delay(0.02 + math.random() * 0.02, function()
            if alive() then
                pcall(function()
                    VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
                end)
            end
        end)
    elseif mouse1click then
        pcall(mouse1click)
    end
end

track(RunService.Heartbeat:Connect(function()
    if not alive() then
        return
    end
    local pg = LP:FindFirstChild("PlayerGui")
    local chargeGui = pg and pg:FindFirstChild("Charge")
    local fishingGui = pg and pg:FindFirstChild("Fishing")
    local isCharging = chargeGui ~= nil and chargeGui.Enabled
    local isReeling = fishingGui ~= nil and fishingGui.Enabled

    -- Track end of reeling for caught-fish trail recoloring (no Net remote needed)
    if S.wasReeling and not isReeling then
        S.lastCaughtAt = os.clock()
    end
    S.wasReeling = isReeling

    if not S.cfg.autoFish and not S.cfg.autoPerfect and not S.cfg.autoClick then
        if S.autoMouseDown then
            sendMouseUp()
        end
        S.lastChargePower = 0
        return
    end
    if LP:GetAttribute("InCutscene") or LP:GetAttribute("IsTrading") or LP:GetAttribute("SellAll") then
        if S.autoMouseDown then
            sendMouseUp()
        end
        return
    end

    local now = os.clock()

    -- 1. Charging phase (Auto Perfect or Auto Fish release)
    if isCharging then
        local main = chargeGui:FindFirstChild("Main")
        local cg = main and main:FindFirstChild("CanvasGroup")
        local bar = cg and cg:FindFirstChild("Bar")
        local power = bar and bar.Size.Y.Scale or 0
        local pastPeak = S.lastChargePower >= 0.88 and power < S.lastChargePower
        S.lastChargePower = power

        if S.cfg.autoPerfect then
            if power >= 0.94 or pastPeak then
                S.lastChargePower = 0
                S.lastAutoCast = now
                sendMouseUp()
            end
        elseif S.cfg.autoFish and S.autoMouseDown and (now - S.autoHoldStart >= S.autoNextHoldDur) then
            S.lastChargePower = 0
            S.lastAutoCast = now
            sendMouseUp()
        end
        return
    end
    S.lastChargePower = 0

    -- Safety release if mouse held too long without Charge UI appearing
    if S.autoMouseDown and (now - S.autoHoldStart >= 2.0) then
        sendMouseUp()
        S.lastAutoCast = now
        S.autoNextCastDelay = 1.2 + math.random() * 0.5
        return
    end

    -- 2. Reeling phase (Auto Click / Auto Fish)
    if isReeling then
        if S.autoMouseDown then
            sendMouseUp()
        end
        if S.cfg.autoClick or S.cfg.autoFish then
            if now - S.lastAutoClick >= S.autoNextClickDelay then
                S.lastAutoClick = now
                S.autoNextClickDelay = 0.155 + math.random() * 0.045
                sendMouseClick()
            end
        end
        return
    end

    -- 3. Idle phase (Auto Fish starts a new cast via pure mouse press)
    if S.cfg.autoFish and not S.autoMouseDown then
        local char = LP.Character
        local hasRod = char and char:FindFirstChild("!!!EQUIPPED_TOOL!!!") ~= nil
        local isCast = S.castBaitRef ~= nil and S.castBaitRef.Parent ~= nil
        if hasRod and not isCast and (now - S.lastAutoCast >= S.autoNextCastDelay) then
            S.autoHoldStart = now
            S.autoNextHoldDur = 0.35 + math.random() * 0.35
            S.autoNextCastDelay = 0.75 + math.random() * 0.45
            sendMouseDown()
        end
    end
end))
]]

local function findSplashOwner(pos)
    local cosmeticFolder = workspace:FindFirstChild("CosmeticFolder")
    local bestPlr, bestRod, bestDist = nil, nil, math.huge
    local now = os.clock()
    local function consider(p, rodName)
        if not rodName then
            return
        end
        local refPos = nil
        local bait = cosmeticFolder and cosmeticFolder:FindFirstChild(tostring(p.UserId))
        if bait then
            local okP, piv = pcall(function()
                return bait:GetPivot().Position
            end)
            if okP then
                refPos = piv
            end
        elseif S.playerLastCastPos[p] and (now - (S.playerLastCaughtAt[p] or 0)) <= 1.0 then
            refPos = S.playerLastCastPos[p]
        end
        if refPos then
            local d = (pos - refPos).Magnitude
            if d <= 25 and d < bestDist then
                bestDist = d
                bestPlr = p
                bestRod = rodName
            end
        end
    end
    if S.activeRod then
        consider(LP, S.activeRod)
    end
    for p, rodName in pairs(S.playerOverrides) do
        consider(p, rodName)
    end
    return bestPlr, bestRod
end

local function silenceVfxEmitters(inst)
    for _, d in ipairs(inst:GetDescendants()) do
        if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Light") then
            d.Enabled = false
            if d:IsA("ParticleEmitter") then
                pcall(function()
                    d:Clear()
                end)
            end
        end
    end
end

track(workspace.DescendantAdded:Connect(function(inst)
    if not alive() or (not S.activeRod and next(S.playerOverrides) == nil) then
        return
    end
    if not inst:IsA("BasePart") or inst.Name == "__NSMW_RodVFX" then
        return
    end
    local isDive = inst.Name == "Bait Dive" or inst.Name:sub(-5) == " Dive"
    local isImpact = inst.Name == "Water Impact" or inst.Name:sub(-7) == " Impact"
    if not isDive and not isImpact then
        return
    end
    local owner, rodName = findSplashOwner(inst.Position)
    if not owner or not rodName then
        return
    end
    if isDive then
        if owner == LP then
            playRodSound(rodName, {
                rodName .. " Splash",
                "Splash",
            })
        end
        local diveVfx = findDiveVfx(rodName)
        if diveVfx then
            silenceVfxEmitters(inst)
            task.defer(function()
                if alive() then
                    emitVfxPart(diveVfx, inst.CFrame)
                end
            end)
        end
    elseif isImpact then
        local impactVfx = findImpactVfx(rodName)
        if impactVfx then
            silenceVfxEmitters(inst)
            task.defer(function()
                if alive() then
                    emitVfxPart(impactVfx, inst.CFrame)
                end
            end)
        end
    end
end))

-- Target player list helpers
local function getOtherPlayerNames()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then
            table.insert(list, p.Name)
        end
    end
    table.sort(list)
    return list
end

local function refreshPlayerDropdown()
    if S.playerDropdown and S.playerDropdown.set_options then
        local list = getOtherPlayerNames()
        local sel = table.find(list, S.targetPlayerName) and S.targetPlayerName or list[1]
        S.targetPlayerName = sel
        elevate()
        pcall(function()
            S.playerDropdown:set_options(list, sel)
        end)
    end
end

track(Players.PlayerAdded:Connect(refreshPlayerDropdown))
track(Players.PlayerRemoving:Connect(function(p)
    S.playerOverrides[p] = nil
    S.playerLastCaughtAt[p] = nil
    S.playerLastCastPos[p] = nil
    unwatchTargetPlayer(p)
    clearCastLine(p)
    resetAuraVisual(p)
    refreshPlayerDropdown()
end))

-- Unload
function S.unload()
    if S.dead then
        return
    end
    S.dead = true

    disconnectList(S.conns)
    disconnectList(S.charConns)
    disconnectList(S.hotbarConns)
    disconnectList(S.lineBlockConns)

    for p in pairs(S.playerWatchConns) do
        unwatchTargetPlayer(p)
        clearRodVisual(p)
    end
    table.clear(S.playerOverrides)

    pcall(resetRodVisual)
    -- if S.autoMouseDown then pcall(sendMouseUp) end
    pcall(resetHaloVisual)
    pcall(resetLanternVisual)
    pcall(resetBaitVisual)
    pcall(resetPetVisual)
    pcall(stopEmoteVisual)
    pcall(resetAuraVisual)
    pcall(resetFishVisual)
    pcall(resetOverheadVisual)
    pcall(resetStatsVisual)
    pcall(resetBoatVisual)
    for _, tpl in pairs(S.boatCache) do
        pcall(function()
            tpl:Destroy()
        end)
    end
    table.clear(S.boatCache)

    table.clear(S.invBusy)
    S.cfg.unlockRods = false
    S.cfg.unlockBaits = false
    S.cfg.unlockCosmetics = false
    S.cfg.unlockEmotesBoats = false
    S.cfg.unlockExtras = false
    S.cfg.unlockJournal = false
    for category, uuids in pairs(S.spoofedInv) do
        if next(uuids) ~= nil then
            pcall(setCategoryUnlocked, category, nil, false)
        end
    end
    if next(S.spoofedJournal) ~= nil then
        pcall(setJournalUnlocked, false)
    end

    if G.NSMW_FISHIT == S then
        G.NSMW_FISHIT = nil
    end
end

-- UI bootstrap
local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 or type(guiLib.syncControls) ~= "function" then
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

local function buildRodsTab(ui, toast)
    local tab = ui:create_tab("Rods", "file:cosmetics", "Visuals")

    local gSwap = tab:create_group("Visual Rod Unlocker", "left")
    S.rodDropdown = gSwap:create_dropdown(nil, {
        title = "Select Rod (" .. tostring(#rodNames) .. ")",
        options = rodNames,
        default = S.selectedRod,
        callback = function(v)
            S.selectedRod = v
        end,
    })
    gSwap:create_button(nil, {
        title = "Apply Rod Visual",
        button_text = "Apply Rod",
        callback = function()
            local ok, msg = applyRodVisual(S.selectedRod)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gSwap:create_button(nil, {
        title = "Reset to Original Rod",
        button_text = "Reset",
        callback = function()
            resetRodVisual()
            toast("Restored original rod")
        end,
    })

    local gTarget = tab:create_group("Other Player Visual", "left")
    local initialOthers = getOtherPlayerNames()
    S.targetPlayerName = S.targetPlayerName or initialOthers[1]
    S.playerDropdown = gTarget:create_dropdown(nil, {
        title = "Target Player",
        options = initialOthers,
        default = S.targetPlayerName,
        callback = function(v)
            S.targetPlayerName = v
        end,
    })
    gTarget:create_button(nil, {
        title = "Apply Selected Rod to Target",
        button_text = "Apply Target",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if not target then
                toast("Select a target player")
                return
            end
            S.playerOverrides[target] = S.selectedRod
            watchTargetPlayer(target)
            local ok, msg = applyRodVisualToPlayer(target, S.selectedRod)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gTarget:create_button(nil, {
        title = "Reset Target Player Visual",
        button_text = "Reset Target",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if target then
                S.playerOverrides[target] = nil
                unwatchTargetPlayer(target)
                clearRodVisual(target)
                toast("Reset " .. target.Name)
            end
        end,
    })

    local gOpts = tab:create_group("Visual Options", "right")
    S.statusLabel = gOpts:create_label({
        title = "Active Visual",
        text = "Original (No override)",
    })
    gOpts:create_toggle({
        bind_id = "autoReapply",
        title = "Auto-Reapply on Equip / Respawn",
        default = S.cfg.autoReapply,
        callback = function(v)
            S.cfg.autoReapply = v
        end,
    })
    gOpts:create_toggle({
        bind_id = "autoRodAura",
        title = "Auto-Apply Matching Rod Aura VFX",
        default = S.cfg.autoRodAura,
        callback = function(v)
            S.cfg.autoRodAura = v
            if not v then
                resetAuraVisual()
            elseif S.activeRod and aurasByName[S.activeRod] then
                applyAuraVisual(S.activeRod)
            end
        end,
    })
    gOpts:create_toggle({
        bind_id = "matchFishTrailToRod",
        title = "Match Caught Fish Trail to Rod Color",
        default = S.cfg.matchFishTrailToRod,
        callback = function(v)
            S.cfg.matchFishTrailToRod = v
        end,
    })
    gOpts:create_toggle({
        bind_id = "copyAnims",
        title = "Copy Rod Animations",
        default = S.cfg.copyAnims,
        callback = function(v)
            S.cfg.copyAnims = v
            if not v then
                stopRodAnimHook(LP)
                for p in pairs(S.playerOverrides) do
                    stopRodAnimHook(p)
                end
            else
                if S.activeRod then
                    startRodAnimHook(S.activeRod, LP)
                end
                for p, rn in pairs(S.playerOverrides) do
                    startRodAnimHook(rn, p)
                end
            end
        end,
    })
    gOpts:create_toggle({
        bind_id = "copySounds",
        title = "Copy Rod Cast / Throw Sounds",
        default = S.cfg.copySounds,
        callback = function(v)
            S.cfg.copySounds = v
        end,
    })
    gOpts:create_toggle({
        bind_id = "spoofUiName",
        title = "Spoof Hotbar Rod Name & Icon",
        default = S.cfg.spoofUiName,
        callback = function(v)
            S.cfg.spoofUiName = v
            if not v then
                restoreHotbarUiSpoof()
            elseif S.activeRod then
                applyHotbarUiSpoof(S.activeRod)
            end
        end,
    })

    local function makeBasicEntry(id, uuid)
        return { Id = id, UUID = uuid }
    end

    local gInv = tab:create_group("Inventory Unlock All (Client)", "right")
    gInv:create_toggle({
        bind_id = "unlockRods",
        title = "Unlock All Rods (" .. tostring(#allRodNames) .. ")",
        default = S.cfg.unlockRods,
        callback = function(v)
            S.cfg.unlockRods = v
            task.spawn(function()
                local ok, msg = setCategoryUnlocked("Fishing Rods", allRodsByName, v, function(id, uuid)
                    return { Id = id, Quantity = 1, Timestamp = os.time(), UUID = uuid }
                end, "unlockRods")
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gInv:create_toggle({
        bind_id = "unlockBaits",
        title = "Unlock All Baits (" .. tostring(#allBaitNames) .. ")",
        default = S.cfg.unlockBaits,
        callback = function(v)
            S.cfg.unlockBaits = v
            task.spawn(function()
                local ok, msg = setCategoryUnlocked("Baits", allBaitsByName, v, makeBasicEntry, "unlockBaits")
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gInv:create_toggle({
        bind_id = "unlockCosmetics",
        title = "Unlock All Halos & Lanterns",
        default = S.cfg.unlockCosmetics,
        callback = function(v)
            S.cfg.unlockCosmetics = v
            task.spawn(function()
                setCategoryUnlocked("Halos", allHalosByName, v, makeBasicEntry, "unlockCosmetics")
                local ok, msg = setCategoryUnlocked("Lanterns", allLanternsByName, v, makeBasicEntry, "unlockCosmetics")
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gInv:create_toggle({
        bind_id = "unlockEmotesBoats",
        title = "Unlock All Emotes & Boats",
        default = S.cfg.unlockEmotesBoats,
        callback = function(v)
            S.cfg.unlockEmotesBoats = v
            task.spawn(function()
                setCategoryUnlocked("Emotes", allEmotesByName, v, makeBasicEntry, "unlockEmotesBoats")
                local ok, msg = setCategoryUnlocked("Boats", allBoatsByName, v, makeBasicEntry, "unlockEmotesBoats")
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gInv:create_toggle({
        bind_id = "unlockExtras",
        title = "Unlock Pets, Charms, Booths & Finishers",
        default = S.cfg.unlockExtras,
        callback = function(v)
            S.cfg.unlockExtras = v
            task.spawn(function()
                setCategoryUnlocked("Pets", allPetsByName, v, makeBasicEntry, "unlockExtras")
                setCategoryUnlocked("Charms", allCharmsByName, v, makeBasicEntry, "unlockExtras")
                setCategoryUnlocked("Booths", allBoothsByName, v, makeBasicEntry, "unlockExtras")
                local ok, msg = setCategoryUnlocked("Finishers", allFinishersByName, v, makeBasicEntry, "unlockExtras")
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gInv:create_toggle({
        bind_id = "unlockJournal",
        title = "Unlock All Fish in Journal (" .. tostring(#allFishNames) .. ")",
        default = S.cfg.unlockJournal,
        callback = function(v)
            S.cfg.unlockJournal = v
            task.spawn(function()
                local ok, msg = setJournalUnlocked(v)
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
end

local function buildCosmeticsTab(ui, toast)
    local tab = ui:create_tab("Cosmetics", "file:cosmetics", "Visuals")

    local gHalo = tab:create_group("Halos & Lanterns", "left")
    gHalo:create_dropdown(nil, {
        title = "Select Halo (" .. tostring(#haloNames) .. ")",
        options = haloNames,
        default = S.selectedHalo,
        callback = function(v)
            S.selectedHalo = v
        end,
    })
    gHalo:create_button(nil, {
        title = "Apply Halo Visual",
        button_text = "Apply Halo",
        callback = function()
            local ok, msg = applyHaloVisual(S.selectedHalo)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gHalo:create_button(nil, {
        title = "Reset Halo",
        button_text = "Reset",
        callback = function()
            resetHaloVisual()
            toast("Restored halo")
        end,
    })

    gHalo:create_dropdown(nil, {
        title = "Select Lantern (" .. tostring(#lanternNames) .. ")",
        options = lanternNames,
        default = S.selectedLantern,
        callback = function(v)
            S.selectedLantern = v
        end,
    })
    gHalo:create_button(nil, {
        title = "Apply Lantern Visual",
        button_text = "Apply Lantern",
        callback = function()
            local ok, msg = applyLanternVisual(S.selectedLantern)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gHalo:create_button(nil, {
        title = "Reset Lantern",
        button_text = "Reset",
        callback = function()
            resetLanternVisual()
            toast("Restored lantern")
        end,
    })

    local gBaitPet = tab:create_group("Baits & Pets", "left")
    S.baitDropdown = gBaitPet:create_dropdown(nil, {
        title = "Select Bait (" .. tostring(#baitNames) .. ")",
        options = baitNames,
        default = S.selectedBait,
        callback = function(v)
            S.selectedBait = v
        end,
    })
    gBaitPet:create_button(nil, {
        title = "Apply Bait Visual",
        button_text = "Apply Bait",
        callback = function()
            local ok, msg = applyBaitVisual(S.selectedBait)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gBaitPet:create_button(nil, {
        title = "Reset Bait",
        button_text = "Reset",
        callback = function()
            resetBaitVisual()
            toast("Restored bait")
        end,
    })
    gBaitPet:create_dropdown(nil, {
        title = "Select Pet Companion (" .. tostring(#petNames) .. ")",
        options = petNames,
        default = S.selectedPet,
        callback = function(v)
            S.selectedPet = v
        end,
    })
    gBaitPet:create_button(nil, {
        title = "Apply Pet Companion",
        button_text = "Spawn Pet",
        callback = function()
            local ok, msg = applyPetVisual(S.selectedPet)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gBaitPet:create_button(nil, {
        title = "Remove Pet Companion",
        button_text = "Remove",
        callback = function()
            resetPetVisual()
            toast("Removed pet companion")
        end,
    })

    local gEmote = tab:create_group("Emotes", "right")
    gEmote:create_dropdown(nil, {
        title = "Emote Player (" .. tostring(#emoteNames) .. ")",
        options = emoteNames,
        default = S.selectedEmote,
        callback = function(v)
            S.selectedEmote = v
        end,
    })
    gEmote:create_button(nil, {
        title = "Play Emote (Client)",
        button_text = "Play Emote",
        callback = function()
            local ok, msg = playEmoteVisual(S.selectedEmote)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gEmote:create_button(nil, {
        title = "Stop Emote",
        button_text = "Stop",
        callback = function()
            stopEmoteVisual()
            toast("Stopped emote")
        end,
    })

    local gOverhead = tab:create_group("Overhead Nameplate", "right")
    gOverhead:create_textbox(nil, {
        title = "Overhead Tag / Title",
        default = S.overheadTitleInput,
        placeholder = "e.g. [DEV]",
        callback = function(v)
            S.overheadTitleInput = v
        end,
    })
    gOverhead:create_textbox(nil, {
        title = "Overhead RAP Text",
        default = S.overheadRapInput,
        placeholder = "e.g. 999.9M RAP",
        callback = function(v)
            S.overheadRapInput = v
        end,
    })
    gOverhead:create_button(nil, {
        title = "Apply Overhead Title & RAP",
        button_text = "Apply",
        callback = function()
            local ok, msg = applyOverheadVisual(S.overheadTitleInput, S.overheadRapInput)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gOverhead:create_dropdown(nil, {
        title = "Nameplate Gradient",
        options = gradPresetNames,
        default = S.selectedGradPreset,
        callback = function(v)
            S.selectedGradPreset = v
        end,
    })
    gOverhead:create_button(nil, {
        title = "Apply Nameplate Gradient",
        button_text = "Apply Gradient",
        callback = function()
            local ok, msg = applyOverheadGradient(S.selectedGradPreset)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gOverhead:create_button(nil, {
        title = "Reset Overhead Nameplate",
        button_text = "Reset",
        callback = function()
            resetOverheadVisual()
            toast("Restored overhead nameplate")
        end,
    })
end

local function buildBoatsTab(ui, toast)
    local tab = ui:create_tab("Boats", "file:cosmetics", "Visuals")

    local gBoat = tab:create_group("Boat Visual Overlay", "left")
    S.boatDropdown = gBoat:create_dropdown(nil, {
        title = "Select Boat",
        options = getBoatOptionNames(),
        default = S.selectedBoat,
        callback = function(v)
            S.selectedBoat = v
        end,
    })
    gBoat:create_button(nil, {
        title = "Apply Boat Visual",
        button_text = "Apply Boat",
        callback = function()
            local ok, msg = applyBoatVisual(S.selectedBoat)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gBoat:create_button(nil, {
        title = "Reset Boat Visual",
        button_text = "Reset Boat",
        callback = function()
            resetBoatVisual()
            toast("Restored original boat")
        end,
    })
    gBoat:create_button(nil, {
        title = "Use Selected Pet as Giant Boat (4x)",
        button_text = "Pet Boat",
        callback = function()
            local def = petsByName[S.selectedPet]
            if not def then
                toast("Select a Pet first")
                return
            end
            local ok, msg = applyCustomModelAsBoat("[Pet] " .. S.selectedPet, "Pets", def.Data.Id, 4.0)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gBoat:create_button(nil, {
        title = "Use Selected Fish as Giant Boat (5x)",
        button_text = "Fish Boat",
        callback = function()
            local def = fishByName[S.selectedFish]
            if not def then
                toast("Select a Fish in VFX & Fish tab first")
                return
            end
            local meta = {
                Shiny = S.fishShiny or nil,
                VariantId = (S.fishVariant and S.fishVariant ~= "None") and S.fishVariant or nil,
            }
            local ok, msg = applyCustomModelAsBoat("[Fish] " .. S.selectedFish, "Fish", def.Data.Id, 5.0, meta)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })

    local gAsset = tab:create_group("Custom Asset ID", "left")
    gAsset:create_textbox(nil, {
        title = "Public Model Asset ID",
        default = S.boatAssetIdInput,
        placeholder = "e.g. 1234567890",
        callback = function(v)
            S.boatAssetIdInput = v
        end,
    })
    gAsset:create_button(nil, {
        title = "Load Boat from Asset ID",
        button_text = "Load Asset",
        callback = function()
            local ok, msg = loadBoatFromAssetId(S.boatAssetIdInput)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })

    local gStyle = tab:create_group("Boat Styling & Aura", "right")
    gStyle:create_dropdown(nil, {
        title = "Boat Material",
        options = boatMaterials,
        default = S.boatMaterial,
        callback = function(v)
            S.boatMaterial = v
            if S.activeBoat then
                refreshBoatStyle()
            end
        end,
    })
    gStyle:create_dropdown(nil, {
        title = "Boat Color",
        options = boatColorNames,
        default = S.boatColorPreset,
        callback = function(v)
            S.boatColorPreset = v
            if S.activeBoat then
                refreshBoatStyle()
            end
        end,
    })
    gStyle:create_slider(nil, {
        title = "Boat Scale",
        min = 0.5,
        max = 3.0,
        increment = 0.1,
        default = S.boatScale,
        callback = function(v)
            S.boatScale = v
            if S.activeBoat then
                refreshBoatStyle()
            end
        end,
    })
    gStyle:create_dropdown(nil, {
        title = "Boat Aura VFX",
        options = boatAuraNames,
        default = S.boatAura,
        callback = function(v)
            S.boatAura = v
            if S.activeBoat then
                refreshBoatStyle()
            end
        end,
    })
    gStyle:create_button(nil, {
        title = "Apply Style / Aura to Current Boat",
        button_text = "Style Boat",
        callback = function()
            local ok, msg = refreshBoatStyle()
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
end

local function buildFishingTab(ui, toast)
    local tab = ui:create_tab("Fishing", "file:bolt", "Main")

    local gAuto = tab:create_group("Auto Fishing (Input-Only)", "left")
    gAuto:create_toggle({
        bind_id = "autoFish",
        title = "Auto Fish",
        description = "Simulates real mouse press/release/click (no remote calls)",
        default = S.cfg.autoFish,
        callback = function(v)
            S.cfg.autoFish = v
            if not v and S.autoMouseDown then
                sendMouseUp()
            end
        end,
    })
    gAuto:create_toggle({
        bind_id = "autoPerfect",
        title = "Auto Perfect Cast",
        description = "Releases mouse when Charge bar hits >=94% (Perfect)",
        default = S.cfg.autoPerfect,
        callback = function(v)
            S.cfg.autoPerfect = v
        end,
    })
    gAuto:create_toggle({
        bind_id = "autoClick",
        title = "Auto Click (Reeling)",
        description = "Humanized auto-clicks while Fishing minigame is open",
        default = S.cfg.autoClick,
        callback = function(v)
            S.cfg.autoClick = v
        end,
    })

    local gCtrl = tab:create_group("Actions", "right")
    gCtrl:create_button(nil, {
        title = "Release Stuck Mouse Input",
        button_text = "Release",
        callback = function()
            sendMouseUp()
            toast("Released mouse input")
        end,
    })
end

local function buildFxTab(ui, toast)
    local tab = ui:create_tab("VFX & Fish", "file:visual", "Visuals")

    local gAura = tab:create_group("Aura VFX", "left")
    gAura:create_dropdown(nil, {
        title = "Select Aura (" .. tostring(#auraNames) .. ")",
        options = auraNames,
        default = S.selectedAura,
        callback = function(v)
            S.selectedAura = v
        end,
    })
    gAura:create_button(nil, {
        title = "Apply Aura VFX",
        button_text = "Apply Aura",
        callback = function()
            local ok, msg = applyAuraVisual(S.selectedAura)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gAura:create_button(nil, {
        title = "Remove Aura VFX",
        button_text = "Remove",
        callback = function()
            resetAuraVisual()
            toast("Removed aura VFX")
        end,
    })

    local gStats = tab:create_group("Visual Stats", "left")
    gStats:create_textbox(nil, {
        title = "Visual Level",
        default = S.statLevelInput,
        placeholder = "e.g. 1000",
        callback = function(v)
            S.statLevelInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply Visual Level",
        button_text = "Apply Level",
        callback = function()
            local n = tonumber(S.statLevelInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyLevelVisual(n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_textbox(nil, {
        title = "Visual Coins",
        default = S.statCoinsInput,
        placeholder = "e.g. 999999999",
        callback = function(v)
            S.statCoinsInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply Visual Coins",
        button_text = "Apply Coins",
        callback = function()
            local n = tonumber(S.statCoinsInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyCoinsVisual(n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Reset Visual Stats",
        button_text = "Reset Stats",
        callback = function()
            resetStatsVisual()
            toast("Restored Level and Coins")
        end,
    })
    gStats:create_button(nil, {
        title = "Reset ALL Visuals",
        button_text = "Reset All",
        callback = function()
            pcall(resetRodVisual)
    -- if S.autoMouseDown then pcall(sendMouseUp) end
            pcall(resetHaloVisual)
            pcall(resetLanternVisual)
            pcall(resetBaitVisual)
            pcall(resetPetVisual)
            pcall(stopEmoteVisual)
            pcall(resetAuraVisual)
            pcall(resetFishVisual)
            pcall(resetOverheadVisual)
            pcall(resetStatsVisual)
            pcall(resetBoatVisual)
            toast("Reset all active visuals")
        end,
    })

    local gFish = tab:create_group("Hold Fish", "right")
    gFish:create_dropdown(nil, {
        title = "Select Fish (" .. tostring(#fishNames) .. ")",
        options = fishNames,
        default = S.selectedFish,
        callback = function(v)
            S.selectedFish = v
        end,
    })
    gFish:create_dropdown(nil, {
        title = "Mutation / Variant",
        options = variantNames,
        default = S.fishVariant,
        callback = function(v)
            S.fishVariant = v
        end,
    })
    gFish:create_toggle({
        bind_id = "fishShiny",
        title = "Shiny Fish",
        default = S.fishShiny,
        callback = function(v)
            S.fishShiny = v
        end,
    })
    gFish:create_slider(nil, {
        title = "Fish Scale",
        min = 0.3,
        max = 5.0,
        increment = 0.1,
        default = S.fishScale,
        callback = function(v)
            S.fishScale = v
        end,
    })
    gFish:create_button(nil, {
        title = "Hold Fish Visual",
        button_text = "Hold Fish",
        callback = function()
            local ok, msg = applyFishVisual(S.selectedFish)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gFish:create_button(nil, {
        title = "Remove Held Fish",
        button_text = "Remove",
        callback = function()
            resetFishVisual()
            toast("Removed held fish")
        end,
    })
end

if type(guiLib) == "table" and guiLib.version == 2 and type(guiLib.syncControls) == "function" then
    G.NSMW_GUI = guiLib
    local ui = guiLib.new({
        title = "NSMW  ·  Fish It",
        config_path = "NSMW_UI/fishit_ui.json",
        on_unload = function()
            if S.unload then
                S.unload()
            end
        end,
    })
    S.window = ui

    local function toast(msg)
        if ui and msg and msg ~= "" then
            elevate()
            pcall(function()
                ui:notify({ title = "Fish It", text = tostring(msg), duration = 2.4 })
            end)
        end
    end

    -- buildFishingTab(ui, toast) -- disabled for detection test
    buildRodsTab(ui, toast)
    buildCosmeticsTab(ui, toast)
    buildBoatsTab(ui, toast)
    buildFxTab(ui, toast)

    ui:create_settings({
        version = S.version,
        description = "Visual Rod, Cosmetic, Aura, Pet & Inventory Unlocker for Fish It (client-side 3D models, VFX & UI).",
    })
end

return {
    version = S.version,
    unload = S.unload,
}
