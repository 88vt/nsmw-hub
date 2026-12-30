-- NSMW · Fisch (Visual Rod & Skin Unlocker)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW FISCH: no LocalPlayer"
end

local G = getgenv()
local setThreadIdInit = setthreadidentity or (syn and syn.set_thread_identity)
if setThreadIdInit then
    pcall(setThreadIdInit, 8)
end
if G.NSMW_FISCH and type(G.NSMW_FISCH.unload) == "function" then
    pcall(G.NSMW_FISCH.unload)
end

local S = {
    version = "fisch-1.0",
    gen = ((G.NSMW_FISCH and G.NSMW_FISCH.gen) or 0) + 1,
    dead = false,
    conns = {},
    charConns = {},
    bpConns = {},
    hookedBobberTools = setmetatable({}, { __mode = "k" }),
    hookedBoatFolders = setmetatable({}, { __mode = "k" }),
    cfg = {
        autoReapply = true,
        swapBackModel = true,
        copyAnims = true,
        spoofUiName = true,
        unlockBagRods = false,
    },
    fish = {
        autoCast = false,
        perfectCast = true,
        castInput = "Auto (Trigger)", -- "Auto (Trigger)" | "Mouse" | "Touch"
        castPower = 96,
        castDelay = 0.6,
        autoShake = false,
        shakeMode = "Key (Enter)", -- "Key (Enter)" | "Tap Button"
        shakeDelay = 0.09,
        autoReel = false,
        reelInput = "Auto (Space)", -- "Auto (Space)" | "Mouse" | "Touch"
        reelLead = 0.16,
        fishLead = 0.04,
        reelDeadzone = 0.012,
        humanize = true,
        inputPlatform = "Auto", -- "Auto" | "PC (Mouse)" | "Mobile (Touch)"
    },
    activeKind = nil, -- "rod" | "skin" | nil
    activeName = nil,
    selectedRod = nil,
    selectedSkin = nil,
    targetPlayerName = nil,
    targetRod = nil,
    targetSkin = nil,
    playerOverrides = {}, -- [Player] = { kind = "rod"|"skin", name = string }
    playerWatchConns = {}, -- [Player] = { RBXScriptConnection }
    playerAnimConns = {}, -- [Player] = RBXScriptConnection
    playerAnimTracks = {}, -- [Player] = { AnimationTrack }
    playerAnimGuard = {}, -- [Player] = boolean
    statLockConns = {}, -- [Player] = { RBXScriptConnection }
    crownEmoteConns = {}, -- [Player] = { RBXScriptConnection }
    crownEmoteGen = {}, -- [Player] = number
    titleLockConns = {}, -- [Player] = { RBXScriptConnection }
    origAnims = setmetatable({}, { __mode = "k" }), -- [Tool] = { [animName] = AnimationId }
    spoofedBagRods = {}, -- { [rodName] = true }
    spoofedVariantGroups = {}, -- { [vg] = true }
    spoofedBagSkins = {}, -- { [skinName] = true }
    spoofedBagBobbers = {}, -- { [bobberName] = Instance }
    spoofedBagHalos = {}, -- { [haloName] = true }
    spoofedBagLanterns = {}, -- { [lanternName] = Instance }
    bagConns = {},
    bagHookedBtns = {},
    disabledConns = {}, -- { RealConnection }
    spoofUiConns = {},
    spoofUiBusy = false,
    bagUnlockBusy = false,
    activeBobber = nil,
    playerBobberOverrides = {}, -- [Player] = bobberName
    activeAccessory = nil,
    activeHalo = nil,
    activeLantern = nil,
    activeTitle = nil,
    playerTitleOverrides = {}, -- [Player] = titleName
    selectedGradPreset = "Rainbow",
    playerGradOverrides = {}, -- [Player] = presetName
    activeCardBg = nil,
    playerCardBgOverrides = {}, -- [Player] = bgName
    selectedCardBg = nil,
    activeCompanion = nil,
    selectedCompanion = nil,
    activeVessel = nil,
    selectedVessel = nil,
    statLevelInput = "1000",
    statCoinsInput = "999999999",
    statStreakInput = "9999",
    statCrownCatchesInput = "100000",
    statSpoofedLevel = {}, -- [Player] = number
    statSpoofedCoins = {}, -- [Player] = number
    statSpoofedCrown = {}, -- [Player] = number
    fishShiny = false,
    fishScale = 1.0,
    selectedBobber = nil,
    selectedAccessory = nil,
    selectedHalo = nil,
    selectedLantern = nil,
    selectedFx = nil,
    selectedFish = nil,
    selectedTitle = nil,
    statusLabel = nil,
    playerDropdown = nil,
    window = nil,
}
G.NSMW_FISCH = S
local myGen = S.gen

local function alive()
    return not S.dead and S.gen == myGen
end

local function conn(c)
    S.conns[#S.conns + 1] = c
    return c
end

local function need(path)
    local ok, mod = pcall(require, path)
    if ok then
        return mod
    end
    return nil
end

local shared = ReplicatedStorage:WaitForChild("shared", 15)
local modules = shared and shared:WaitForChild("modules", 15)
local utils = shared and shared:WaitForChild("utils", 15)

local assets = utils and need(utils:WaitForChild("assets", 10))
local rodLib = modules and need(modules:WaitForChild("library", 10) and modules.library:WaitForChild("rods", 10))
local rodSkins = modules and need(modules:WaitForChild("RodSkins", 10))
local bobbersMod = modules and modules:FindFirstChild("fishing") and need(modules.fishing:FindFirstChild("bobbers"))
local halosMod = modules and modules:FindFirstChild("library") and need(modules.library:FindFirstChild("halos"))
local lanternsMod = modules and modules:FindFirstChild("library") and need(modules.library:FindFirstChild("lanterns"))
local fishMod = modules and modules:FindFirstChild("library") and need(modules.library:FindFirstChild("fish"))
local titlesMod = modules and modules:FindFirstChild("character") and need(modules.character:FindFirstChild("titles"))
local cardBgMod = modules and modules:FindFirstChild("library") and need(modules.library:FindFirstChild("cardBackgrounds"))
local companionsMod = modules and modules:FindFirstChild("library") and need(modules.library:FindFirstChild("companions"))
local vesselsMod = modules and need(modules:FindFirstChild("vessels"))

if not assets then
    return "NSMW FISCH: missing shared.utils.assets"
end

local function sortedTableKeys(tbl, filterFn)
    local list = {}
    if type(tbl) == "table" then
        for k, v in pairs(tbl) do
            if not filterFn or filterFn(k, v) then
                list[#list + 1] = k
            end
        end
        table.sort(list)
    end
    return list
end

local rodNames = sortedTableKeys(rodLib, function(_, v)
    return type(v) == "table"
end)
local skinNames = sortedTableKeys(rodSkins and rodSkins.Skins)
local bobberNames = sortedTableKeys(bobbersMod and bobbersMod.Bobbers, function(_, v)
    return type(v) == "table"
end)
local haloNames = sortedTableKeys(halosMod and (halosMod.Halos or halosMod), function(_, v)
    return type(v) == "table"
end)
local lanternNames = sortedTableKeys(lanternsMod and (lanternsMod.Lanterns or lanternsMod), function(_, v)
    return type(v) == "table"
end)
local fishNames = sortedTableKeys(fishMod, function(_, v)
    return type(v) == "table" and v.Rarity ~= nil
end)
local titleNames = sortedTableKeys(titlesMod, function(_, v)
    return type(v) == "table"
end)
local cardBgNames = sortedTableKeys(cardBgMod and (cardBgMod.Backgrounds or cardBgMod), function(_, v)
    return type(v) == "table" and v.Image ~= nil
end)
local companionNames = sortedTableKeys(companionsMod and (companionsMod.Companions or companionsMod), function(_, v)
    return type(v) == "table"
end)
local vesselNames = sortedTableKeys(vesselsMod and (vesselsMod.library or vesselsMod), function(_, v)
    return type(v) == "table"
end)

local weldAccMap = {}
local weldAccNames = {}
do
    local function collectWeldAccessories(tbl)
        if type(tbl) ~= "table" then
            return
        end
        for _, rData in pairs(tbl) do
            if
                type(rData) == "table"
                and type(rData.FishingPassives) == "table"
                and type(rData.FishingPassives.Generic_WeldAccessory) == "table"
            then
                for _, m in ipairs(rData.FishingPassives.Generic_WeldAccessory.Models or {}) do
                    if m.ModelName and not weldAccMap[m.ModelName] then
                        weldAccMap[m.ModelName] = m.WeldToLimb or "Torso"
                        weldAccNames[#weldAccNames + 1] = m.ModelName
                    end
                end
            end
        end
    end
    collectWeldAccessories(rodLib)
    collectWeldAccessories(rodSkins and rodSkins.Skins)
    table.sort(weldAccNames)
end

local fxMap = {}
local fxNames = {}
do
    local repFx = ReplicatedStorage:FindFirstChild("resources")
        and ReplicatedStorage.resources:FindFirstChild("replicated")
        and ReplicatedStorage.resources.replicated:FindFirstChild("fx")
    if repFx then
        for _, child in ipairs(repFx:GetChildren()) do
            if child:IsA("ParticleEmitter") or child:IsA("BasePart") then
                fxMap[child.Name] = child
                fxNames[#fxNames + 1] = child.Name
            end
        end
    end
    local rodVfx = ReplicatedStorage:FindFirstChild("resources")
        and ReplicatedStorage.resources:FindFirstChild("rod_vfx")
    if rodVfx then
        for _, child in ipairs(rodVfx:GetChildren()) do
            local key = "[Aura] " .. child.Name
            fxMap[key] = child
            fxNames[#fxNames + 1] = key
        end
    end
    table.sort(fxNames)
end

S.selectedRod = rodNames[1]
S.selectedSkin = skinNames[1]
S.targetRod = rodNames[1]
S.targetSkin = skinNames[1]
S.selectedBobber = bobberNames[1]
S.selectedAccessory = weldAccNames[1]
S.selectedHalo = haloNames[1]
S.selectedLantern = lanternNames[1]
S.selectedFx = fxNames[1]
S.selectedFish = fishNames[1]
S.selectedTitle = titleNames[1]
S.selectedCardBg = cardBgNames[1]
S.selectedCompanion = companionNames[1]
S.selectedVessel = vesselNames[1]

local animNames = { "idle", "equip", "walk", "throw", "cast", "casthold", "hold", "waiting", "shake", "pull", "bite", "fighting", "fling", "linesnap" }
local animStateAliases = {
    throw = { "throw", "cast" },
    cast = { "cast", "throw" },
    casthold = { "casthold", "hold" },
    hold = { "hold", "casthold" },
}
local defaultFishAnimToState = {}
do
    local fishAnimFolder = ReplicatedStorage:FindFirstChild("resources")
        and ReplicatedStorage.resources:FindFirstChild("animations")
        and ReplicatedStorage.resources.animations:FindFirstChild("fishing")
    if fishAnimFolder then
        for _, c in ipairs(fishAnimFolder:GetChildren()) do
            if c:IsA("Animation") and c.AnimationId ~= "" then
                defaultFishAnimToState[c.AnimationId] = c.Name
            end
        end
    end
end
local visualTag = "__NSMW_VisualRod"

local function isRodTool(v)
    return v and v:IsA("Tool") and (v:FindFirstChild("rodClient") ~= nil or (v:FindFirstChild("handle") ~= nil and v:FindFirstChild("Details") ~= nil))
end

local function findRodTools(player)
    local p = player or LP
    local out = {}
    for _, container in ipairs({ p.Character, p:FindFirstChild("Backpack") }) do
        if container then
            for _, v in ipairs(container:GetChildren()) do
                if isRodTool(v) then
                    out[#out + 1] = v
                end
            end
        end
    end
    return out
end

local function findRodTool(player)
    return findRodTools(player)[1]
end

local function clearTagged(parent, tag)
    if not parent then
        return
    end
    for _, v in ipairs(parent:GetChildren()) do
        if v.Name == tag then
            v:Destroy()
        end
    end
end

local function prepNonColliding(inst)
    for _, d in ipairs(inst:GetDescendants()) do
        if d:IsA("BasePart") then
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
            d.Anchored = false
        end
    end
    if inst:IsA("BasePart") then
        inst.CanCollide = false
        inst.CanTouch = false
        inst.CanQuery = false
        inst.Massless = true
        inst.Anchored = false
    end
end

local setThreadId = setthreadidentity or (syn and syn.set_thread_identity)
local function elevate()
    if setThreadId then
        pcall(setThreadId, 8)
    end
end

local function weldPartTo(targetPart, part1, c0, name, rootInst)
    local offset = c0 or CFrame.new()
    local targetCF = targetPart.CFrame * offset
    local delta = targetCF * part1.CFrame:Inverse()
    local host = rootInst or part1
    if host:IsA("BasePart") then
        host.CFrame = delta * host.CFrame
    end
    for _, d in ipairs(host:GetDescendants()) do
        if d:IsA("BasePart") then
            d.CFrame = delta * d.CFrame
        end
    end
    local w = Instance.new("Weld")
    w.Name = name or "__NSMW_Weld"
    w.Part0 = targetPart
    w.Part1 = part1
    w.C0 = offset
    w.C1 = CFrame.new()
    w.Parent = part1
    return w
end

local function setInstVisibility(inst, visible)
    if inst:IsA("BasePart") or inst:IsA("Decal") or inst:IsA("Texture") then
        if visible then
            local orig = inst:GetAttribute("__NSMW_OrigTrans")
            if orig ~= nil then
                inst.Transparency = orig
                inst:SetAttribute("__NSMW_OrigTrans", nil)
            end
        else
            if inst:GetAttribute("__NSMW_OrigTrans") == nil then
                inst:SetAttribute("__NSMW_OrigTrans", inst.Transparency)
            end
            inst.Transparency = 1
        end
    elseif inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") or inst:IsA("Light") then
        if visible then
            local orig = inst:GetAttribute("__NSMW_OrigEnabled")
            if orig ~= nil then
                inst.Enabled = orig
                inst:SetAttribute("__NSMW_OrigEnabled", nil)
            end
        else
            if inst:GetAttribute("__NSMW_OrigEnabled") == nil then
                inst:SetAttribute("__NSMW_OrigEnabled", inst.Enabled)
            end
            inst.Enabled = false
        end
    end
end

local function setOriginalVisibility(container, visible)
    for _, child in ipairs(container:GetChildren()) do
        if
            child.Name ~= visualTag
            and child.Name ~= "rodClient"
            and child.Name ~= "events"
            and child.Name ~= "values"
            and child.Name ~= "bobber"
            and not child:IsA("LuaSourceContainer")
            and not child:IsA("Sound")
        then
            if child:IsA("BasePart") or child:IsA("Decal") or child:IsA("Texture") or child:IsA("ParticleEmitter") or child:IsA("Beam") or child:IsA("Trail") or child:IsA("Light") then
                setInstVisibility(child, visible)
            end
            for _, d in ipairs(child:GetDescendants()) do
                if not d:IsA("Sound") then
                    setInstVisibility(d, visible)
                end
            end
        end
    end
end

local function refreshFishingRodClientAnims(tool)
    local frcMod = ReplicatedStorage:FindFirstChild("client")
        and ReplicatedStorage.client:FindFirstChild("legacyControllers")
        and ReplicatedStorage.client.legacyControllers:FindFirstChild("FishingRodController")
    local frc = frcMod and need(frcMod)
    local active = frc and type(frc.GetRod) == "function" and frc:GetRod()
    if active and active.Tool == tool and type(active._Animations) == "table" then
        for animName, track in pairs(active._Animations) do
            if typeof(track) == "Instance" or (type(track) == "userdata" and track.Stop) then
                pcall(function()
                    track:Stop(0)
                end)
            end
            active._Animations[animName] = nil
        end
        if active.IsEquipped and type(active.PlayAnimation) == "function" then
            pcall(function()
                active:PlayAnimation("idle", 0.1)
            end)
        end
    end
end

local function restoreAnims(tool)
    local saved = S.origAnims[tool]
    if not saved then
        return
    end
    local handle = tool:FindFirstChild("handle")
    if handle then
        for _, animName in ipairs(animNames) do
            local anim = handle:FindFirstChild(animName)
            if anim and anim:IsA("Animation") then
                if saved[animName] == false then
                    anim:Destroy()
                elseif type(saved[animName]) == "string" then
                    anim.AnimationId = saved[animName]
                end
            end
        end
    end
    S.origAnims[tool] = nil
    refreshFishingRodClientAnims(tool)
end

local function playModelAnimations(inst)
    if not inst then
        return
    end
    local played = {}
    for _, d in ipairs(inst:GetDescendants()) do
        if d:IsA("AnimationController") or d:IsA("Humanoid") then
            local parent = d.Parent
            local animator = d:FindFirstChildOfClass("Animator")
            if not animator then
                animator = Instance.new("Animator")
                animator.Parent = d
            end
            if parent then
                for _, sub in ipairs(parent:GetDescendants()) do
                    if sub:IsA("Animation") and sub.AnimationId ~= "" and not played[sub] then
                        played[sub] = true
                        pcall(function()
                            local tr = animator:LoadAnimation(sub)
                            tr.Looped = true
                            tr:Play()
                        end)
                    end
                end
            end
        end
    end
end

local function stopRodAnimHook(player)
    local p = player or LP
    local c = S.playerAnimConns[p]
    if c then
        pcall(function()
            c:Disconnect()
        end)
        S.playerAnimConns[p] = nil
    end
    local tracks = S.playerAnimTracks[p]
    if tracks then
        for _, tr in ipairs(tracks) do
            pcall(function()
                tr:Stop(0.05)
            end)
        end
        table.clear(tracks)
        S.playerAnimTracks[p] = nil
    end
    S.playerAnimGuard[p] = nil
end

local function findSrcAnimForState(srcHandle, state)
    if not srcHandle or not state then
        return nil
    end
    local candidates = animStateAliases[state] or { state }
    for _, nm in ipairs(candidates) do
        local a = srcHandle:FindFirstChild(nm)
        if a and a:IsA("Animation") and a.AnimationId ~= "" then
            return a
        end
    end
    return nil
end

local function startRodAnimHook(player, srcHandle)
    local p = player or LP
    stopRodAnimHook(p)
    if not S.cfg.copyAnims or not srcHandle then
        return
    end
    local char = p and p.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then
        return
    end

    local animByState = {}
    local hasAny = false
    for _, st in ipairs(animNames) do
        local a = findSrcAnimForState(srcHandle, st)
        if a then
            animByState[st] = a
            hasAny = true
        end
    end
    if not hasAny then
        return
    end

    local trackList = {}
    S.playerAnimTracks[p] = trackList

    local function tryReplace(track)
        if S.playerAnimGuard[p] or not S.cfg.copyAnims then
            return
        end
        local anim = track and track.Animation
        if not anim then
            return
        end
        local state = defaultFishAnimToState[anim.AnimationId] or (animByState[track.Name] and track.Name) or (animByState[anim.Name] and anim.Name)
        if not state then
            return
        end
        local srcAnim = animByState[state]
        if not srcAnim or anim.AnimationId == srcAnim.AnimationId then
            return
        end
        S.playerAnimGuard[p] = true
        pcall(function()
            track:AdjustWeight(0.0001, 0)
            local newTrack = animator:LoadAnimation(srcAnim)
            newTrack.Priority = track.Priority
            newTrack.Looped = (state == "idle" or state == "walk" or state == "waiting" or state == "fighting" or state == "casthold" or state == "hold")
                and true
                or track.Looped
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
        S.playerAnimGuard[p] = false
    end

    for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
        tryReplace(t)
    end
    S.playerAnimConns[p] = animator.AnimationPlayed:Connect(function(t)
        if alive() and S.cfg.copyAnims then
            tryReplace(t)
        end
    end)
end

local function applyAnims(tool, srcHandle)
    local handle = tool:FindFirstChild("handle")
    if not handle or not srcHandle then
        return
    end
    if not S.origAnims[tool] then
        local saved = {}
        for _, animName in ipairs(animNames) do
            local anim = handle:FindFirstChild(animName)
            if anim and anim:IsA("Animation") then
                saved[animName] = anim.AnimationId
            else
                saved[animName] = false
            end
        end
        S.origAnims[tool] = saved
    end
    for _, srcAnim in ipairs(srcHandle:GetChildren()) do
        if srcAnim:IsA("Animation") and srcAnim.AnimationId ~= "" then
            local dstAnim = handle:FindFirstChild(srcAnim.Name)
            if dstAnim and dstAnim:IsA("Animation") then
                dstAnim.AnimationId = srcAnim.AnimationId
            else
                local cloned = srcAnim:Clone()
                cloned.Parent = handle
            end
        end
    end
    refreshFishingRodClientAnims(tool)
end

local function clearContainerVisual(container)
    if not container then
        return
    end
    local old = container:FindFirstChild(visualTag)
    if old then
        old:Destroy()
    end
    setOriginalVisibility(container, true)
    if container:IsA("Tool") then
        restoreAnims(container)
    end
end

local function applyModelToContainer(container, srcModel, isTool, copyAnims)
    if not container or not srcModel then
        return false, "missing container or model"
    end
    local realHandle = container:FindFirstChild("handle")
    if not realHandle or not realHandle:IsA("BasePart") then
        return false, "target has no handle"
    end

    clearContainerVisual(container)
    setOriginalVisibility(container, false)

    local clone = srcModel:Clone()
    clone.Name = visualTag
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BaseScript") then
            d.Enabled = false
        elseif isTool and d:HasTag("BodyModelOnly") then
            d:Destroy()
        end
    end
    if not clone:FindFirstChild("handle") and clone:IsA("Model") and clone.PrimaryPart then
        clone.PrimaryPart.Name = "handle"
    end
    local cloneHandle = clone:FindFirstChild("handle")
    if not cloneHandle or not cloneHandle:IsA("BasePart") then
        clone:Destroy()
        setOriginalVisibility(container, true)
        return false, "source model has no handle"
    end

    prepNonColliding(clone)

    local c0 = CFrame.new()
    if not isTool then
        local realRoot = realHandle:FindFirstChild("root")
        local cloneRoot = cloneHandle:FindFirstChild("root")
        if realRoot and realRoot:IsA("Attachment") and cloneRoot and cloneRoot:IsA("Attachment") then
            c0 = realRoot.CFrame * cloneRoot.CFrame:Inverse()
        end
    end

    weldPartTo(realHandle, cloneHandle, c0, "__NSMW_RodWeld", clone)

    if isTool and copyAnims then
        applyAnims(container, cloneHandle)
    end

    clone.Parent = container
    playModelAnimations(clone)
    return true, cloneHandle
end

local function fetchSourceModel(kind, name)
    local ok, res = pcall(function()
        return assets.getAsync(kind, name, 15)
    end)
    if not ok or not res then
        return nil, "failed to stream " .. tostring(name)
    end
    local model = res:FindFirstChild(name) or res:FindFirstChild("Skin") or res:FindFirstChildWhichIsA("Model")
    if not model then
        return nil, "no 3D model inside " .. tostring(name)
    end
    return model
end

local function updateStatusLabel()
    if S.statusLabel and S.statusLabel.set_text then
        elevate()
        pcall(function()
            if S.activeName then
                S.statusLabel:set_text(string.format("%s (%s)", S.activeName, S.activeKind == "skin" and "Skin" or "Rod"))
            else
                S.statusLabel:set_text("Original (No override)")
            end
        end)
    end
end

local function applyVisualToPlayer(player, kind, name, copyAnims, swapBack)
    if not player or not name or name == "" then
        return false, "invalid player or selection"
    end
    local srcModel, err = fetchSourceModel(kind, name)
    if not srcModel then
        return false, err
    end

    local tool = findRodTool(player)
    local appliedAny = false
    if tool then
        local ok, cloneHandle = applyModelToContainer(tool, srcModel, true, copyAnims)
        if ok then
            appliedAny = true
            if copyAnims and cloneHandle then
                startRodAnimHook(player, cloneHandle)
            end
        end
    end

    if swapBack and player.Character then
        local rbm = player.Character:FindFirstChild("RodBodyModel")
        if rbm then
            applyModelToContainer(rbm, srcModel, false, false)
            appliedAny = true
        end
    end

    return true, appliedAny
end

local function clearSpoofUiConns()
    for _, c in ipairs(S.spoofUiConns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(S.spoofUiConns)
end

local function restoreSpoofedUiName()
    clearSpoofUiConns()
    local bpGui = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("backpack")
    local hotbar = bpGui and bpGui:FindFirstChild("hotbar")
    if not hotbar then
        return
    end
    S.spoofUiBusy = true
    for _, slot in ipairs(hotbar:GetChildren()) do
        if slot:GetAttribute("__NSMW_SpoofedSlot") then
            slot:SetAttribute("__NSMW_SpoofedSlot", nil)
            local nm = slot:FindFirstChild("ItemName")
            if nm and nm:IsA("TextLabel") then
                local origText = nm:GetAttribute("__NSMW_OrigText")
                if origText ~= nil then
                    nm.Text = origText
                    nm:SetAttribute("__NSMW_OrigText", nil)
                end
            end
            local icon = slot:FindFirstChildWhichIsA("ImageLabel")
            if icon then
                local origImg = icon:GetAttribute("__NSMW_OrigImage")
                if origImg ~= nil then
                    icon.Image = origImg
                    icon:SetAttribute("__NSMW_OrigImage", nil)
                end
            end
        end
    end
    S.spoofUiBusy = false
end

local function resolveSpoofDisplayInfo(kind, name)
    local displayRodName = name
    local displayIcon = nil
    if kind == "skin" and type(rodSkins) == "table" and type(rodSkins.Skins) == "table" then
        local skinData = rodSkins.Skins[name]
        if skinData then
            displayIcon = skinData.Icon
            if skinData.TargetRod and skinData.TargetRod ~= "All" then
                displayRodName = skinData.TargetRod
            else
                displayRodName = skinData.DisplayText or name
            end
        end
    end
    if not displayIcon and type(rodLib) == "table" and type(rodLib[displayRodName]) == "table" then
        displayIcon = rodLib[displayRodName].Icon
    end
    return displayRodName, displayIcon
end

local function applySpoofedUiName(tool, kind, name)
    restoreSpoofedUiName()
    if not S.cfg.spoofUiName or not tool or not name or name == "" then
        return
    end
    local displayRodName, displayIcon = resolveSpoofDisplayInfo(kind, name)
    if not displayRodName or displayRodName == "" then
        return
    end

    local bpGui = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("backpack")
    local hotbar = bpGui and bpGui:FindFirstChild("hotbar")
    if not hotbar then
        return
    end

    local realToolName = tool.Name
    local function enforceSlot(slot)
        if not slot or S.spoofUiBusy or not alive() or not S.cfg.spoofUiName or not S.activeName then
            return false
        end
        local nm = slot:FindFirstChild("ItemName")
        if not nm or not nm:IsA("TextLabel") then
            return false
        end
        local isTarget = slot:GetAttribute("__NSMW_SpoofedSlot") or (nm.Text == realToolName)
        if not isTarget then
            return false
        end
        S.spoofUiBusy = true
        slot:SetAttribute("__NSMW_SpoofedSlot", true)
        if nm:GetAttribute("__NSMW_OrigText") == nil then
            nm:SetAttribute("__NSMW_OrigText", nm.Text)
        elseif nm.Text ~= displayRodName then
            nm:SetAttribute("__NSMW_OrigText", nm.Text)
        end
        nm.Text = displayRodName
        local icon = slot:FindFirstChildWhichIsA("ImageLabel")
        if icon and displayIcon then
            if icon:GetAttribute("__NSMW_OrigImage") == nil then
                icon:SetAttribute("__NSMW_OrigImage", icon.Image)
            elseif icon.Image ~= displayIcon then
                icon:SetAttribute("__NSMW_OrigImage", icon.Image)
            end
            icon.Image = displayIcon
        end
        S.spoofUiBusy = false
        return true
    end

    local function watchSlot(slot)
        if not enforceSlot(slot) then
            return false
        end
        local nm = slot:FindFirstChild("ItemName")
        local icon = slot:FindFirstChildWhichIsA("ImageLabel")
        if nm then
            S.spoofUiConns[#S.spoofUiConns + 1] = nm:GetPropertyChangedSignal("Text"):Connect(function()
                if S.spoofUiBusy or not alive() or not S.cfg.spoofUiName or not S.activeName then
                    return
                end
                local dName = resolveSpoofDisplayInfo(S.activeKind, S.activeName)
                if nm.Text ~= dName then
                    task.defer(function()
                        if not S.spoofUiBusy and alive() and S.cfg.spoofUiName and S.activeName then
                            local curTool = findRodTool(LP)
                            if curTool and nm.Text == curTool.Name then
                                enforceSlot(slot)
                            end
                        end
                    end)
                end
            end)
        end
        if icon then
            S.spoofUiConns[#S.spoofUiConns + 1] = icon:GetPropertyChangedSignal("Image"):Connect(function()
                if S.spoofUiBusy or not alive() or not S.cfg.spoofUiName or not S.activeName then
                    return
                end
                local _, dIcon = resolveSpoofDisplayInfo(S.activeKind, S.activeName)
                if dIcon and icon.Image ~= dIcon then
                    task.defer(function()
                        if not S.spoofUiBusy and alive() and S.cfg.spoofUiName and S.activeName then
                            enforceSlot(slot)
                        end
                    end)
                end
            end)
        end
        return true
    end

    for _, slot in ipairs(hotbar:GetChildren()) do
        if watchSlot(slot) then
            break
        end
    end

    S.spoofUiConns[#S.spoofUiConns + 1] = hotbar.ChildAdded:Connect(function(slot)
        task.defer(function()
            if alive() and S.cfg.spoofUiName and S.activeName then
                watchSlot(slot)
            end
        end)
    end)
end

local function applyVisual(kind, name)
    if not name or name == "" then
        return false, "nothing selected"
    end
    local ok, appliedAny = applyVisualToPlayer(LP, kind, name, S.cfg.copyAnims, S.cfg.swapBackModel)
    if not ok then
        return false, appliedAny
    end

    S.activeKind = kind
    S.activeName = name
    updateStatusLabel()

    applySpoofedUiName(findRodTool(LP), kind, name)

    if not appliedAny then
        return true, "Saved (" .. name .. ") - equip a rod to see it"
    end
    return true, "Applied " .. name
end

local function resetPlayerVisual(player)
    if not player then
        return
    end
    stopRodAnimHook(player)
    for _, tool in ipairs(findRodTools(player)) do
        clearContainerVisual(tool)
    end
    if player.Character then
        local rbm = player.Character:FindFirstChild("RodBodyModel")
        if rbm then
            clearContainerVisual(rbm)
        end
    end
end

local function reapplyPlayerOverride(player)
    local ov = S.playerOverrides[player]
    if not alive() or not ov then
        return
    end
    task.spawn(function()
        if not alive() then
            return
        end
        local srcModel = fetchSourceModel(ov.kind, ov.name)
        if not srcModel or not alive() then
            return
        end
        local tool = findRodTool(player)
        if tool and not tool:FindFirstChild(visualTag) then
            local ok, cloneHandle = applyModelToContainer(tool, srcModel, true, S.cfg.copyAnims)
            if ok and S.cfg.copyAnims and cloneHandle then
                startRodAnimHook(player, cloneHandle)
            end
        end
        if player.Character then
            local rbm = player.Character:FindFirstChild("RodBodyModel")
            if rbm and not rbm:FindFirstChild(visualTag) then
                applyModelToContainer(rbm, srcModel, false, false)
            end
        end
    end)
end

local applyTitleToPlayer
local applyPlayerLevelVisual
local hookCrownEmoteModel
local applyBobberToTool
local clearBobberFromTool

local function unwatchTargetPlayer(player)
    local list = S.playerWatchConns[player]
    if list then
        for _, c in ipairs(list) do
            pcall(function()
                c:Disconnect()
            end)
        end
        S.playerWatchConns[player] = nil
    end
end

local function watchTargetPlayer(player)
    if not player or player == LP or S.playerWatchConns[player] then
        return
    end
    local list = {}
    local function hookTargetTool(tool)
        if not tool or not tool:IsA("Tool") then
            return
        end
        list[#list + 1] = tool.ChildAdded:Connect(function(ch)
            if alive() and ch.Name == "bobber" and S.playerBobberOverrides[player] then
                task.defer(applyBobberToTool, tool, S.playerBobberOverrides[player])
            end
        end)
        if S.playerBobberOverrides[player] and tool:FindFirstChild("bobber") then
            task.defer(applyBobberToTool, tool, S.playerBobberOverrides[player])
        end
    end
    local function hookContainer(inst)
        if not inst then
            return
        end
        for _, ch in ipairs(inst:GetChildren()) do
            if ch:IsA("Tool") then
                hookTargetTool(ch)
            elseif ch.Name == "EmoteModel" and S.statSpoofedCrown[player] then
                task.defer(hookCrownEmoteModel, player, ch)
            end
        end
        list[#list + 1] = inst.ChildAdded:Connect(function(child)
            if not alive() then
                return
            end
            if child:IsA("Tool") then
                hookTargetTool(child)
            elseif child.Name == "EmoteModel" and S.statSpoofedCrown[player] then
                task.defer(hookCrownEmoteModel, player, child)
            end
            if S.playerOverrides[player] and (child:IsA("Tool") or child.Name == "RodBodyModel") then
                task.defer(reapplyPlayerOverride, player)
            end
        end)
    end
    if player.Character then
        hookContainer(player.Character)
    end
    list[#list + 1] = player.CharacterAdded:Connect(function(char)
        hookContainer(char)
        if S.playerOverrides[player] then
            task.defer(reapplyPlayerOverride, player)
        end
        if S.playerTitleOverrides[player] then
            task.delay(0.5, function()
                if alive() and S.playerTitleOverrides[player] then
                    applyTitleToPlayer(player, S.playerTitleOverrides[player])
                end
            end)
        end
        if S.statSpoofedLevel[player] then
            task.delay(0.5, function()
                if alive() and S.statSpoofedLevel[player] then
                    applyPlayerLevelVisual(player, S.statSpoofedLevel[player])
                end
            end)
        end
    end)
    local bp = player:FindFirstChild("Backpack")
    if bp then
        hookContainer(bp)
    end
    S.playerWatchConns[player] = list
end

local function reapplyActive()
    if not alive() or not S.cfg.autoReapply or not S.activeName then
        return
    end
    local kind, name = S.activeKind, S.activeName
    task.spawn(function()
        if not alive() then
            return
        end
        local srcModel = fetchSourceModel(kind, name)
        if not srcModel or not alive() then
            return
        end
        local tool = findRodTool(LP)
        if tool and not tool:FindFirstChild(visualTag) then
            local ok, cloneHandle = applyModelToContainer(tool, srcModel, true, S.cfg.copyAnims)
            if ok and S.cfg.copyAnims and cloneHandle then
                startRodAnimHook(LP, cloneHandle)
            end
        end
        if tool then
            applySpoofedUiName(tool, kind, name)
        end
        if S.cfg.swapBackModel and LP.Character then
            local rbm = LP.Character:FindFirstChild("RodBodyModel")
            if rbm and not rbm:FindFirstChild(visualTag) then
                applyModelToContainer(rbm, srcModel, false, false)
            end
        end
    end)
end

local function getStatsFolder()
    local client = ReplicatedStorage:FindFirstChild("client")
    local cMods = client and client:FindFirstChild("modules")
    local legacy = cMods and need(cMods:FindFirstChild("legacyLocalPlayerData"))
    return legacy and legacy.fetch and legacy.fetch():FindFirstChild("Stats") or nil
end

local function disconnectList(list)
    for _, c in ipairs(list) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(list)
end

local applyCharAttachment
local hookBobberTool

local function resetVisual()
    S.activeKind = nil
    S.activeName = nil
    updateStatusLabel()
    restoreSpoofedUiName()
    resetPlayerVisual(LP)
end

local function getBagHelpers()
    local legacyControllers = ReplicatedStorage:FindFirstChild("client")
        and ReplicatedStorage.client:FindFirstChild("legacyControllers")
    local dc = legacyControllers and need(legacyControllers:FindFirstChild("DataController"))
    local re = legacyControllers
        and legacyControllers:FindFirstChild("EquipmentController")
        and legacyControllers.EquipmentController:FindFirstChild("Components")
        and legacyControllers.EquipmentController.Components:FindFirstChild("Rods")
        and need(legacyControllers.EquipmentController.Components.Rods:FindFirstChild("RodsEquipment"))
    local pdr = dc and dc.PlayerDataReplicator
    if not pdr or not re or type(debug) ~= "table" or type(debug.getupvalue) ~= "function" then
        return nil
    end
    local okL, loadRod = pcall(debug.getupvalue, re.Init, 2)
    local okR, removeRod = pcall(debug.getupvalue, re.Init, 3)
    if not okL or type(loadRod) ~= "function" or not okR or type(removeRod) ~= "function" then
        return nil
    end
    return pdr, re, loadRod, removeRod
end

local GREEN_UI = Color3.fromRGB(162, 234, 166)
local GRAY_UI = Color3.fromRGB(81, 81, 81)
local RED_UI = Color3.fromRGB(255, 120, 122)

local function setEquipBtnStyle(btn, labelText, color)
    if not btn then
        return
    end
    local lbl = btn:FindFirstChild("Label")
    if lbl and lbl:IsA("TextLabel") then
        lbl.Text = labelText
        lbl.TextColor3 = color
    end
    local stroke = btn:FindFirstChildOfClass("UIStroke")
    if stroke then
        stroke.Color = color
    end
end

local function disableSignalConns(sig)
    if type(getconnections) ~= "function" or not sig then
        return
    end
    local ok, list = pcall(getconnections, sig)
    if not ok or type(list) ~= "table" then
        return
    end
    for _, c in ipairs(list) do
        if c and c.Function and c.Disable then
            pcall(function()
                c:Disable()
            end)
            S.disabledConns[#S.disabledConns + 1] = c
        end
    end
end

local function updateBagRodEquippedUi(entries, activeRodName)
    if type(entries) ~= "table" then
        return
    end
    for _, entry in pairs(entries) do
        if type(entry) == "table" then
            local isEq = activeRodName ~= nil and entry.rodName == activeRodName
            if entry.Frame and entry.Frame:FindFirstChild("Equip") then
                setEquipBtnStyle(entry.Frame.Equip, isEq and "[Equipped]" or "[Equip]", isEq and GRAY_UI or GREEN_UI)
            end
            if entry.gridFrame and entry.gridFrame:FindFirstChild("Equipped") then
                entry.gridFrame.Equipped.Enabled = isEq
            end
        end
    end
end

local function hookBagEquipmentUi(pdr, re)
    disconnectList(S.bagConns)
    local eq = LP:FindFirstChild("PlayerGui")
        and LP.PlayerGui:FindFirstChild("hud")
        and LP.PlayerGui.hud:FindFirstChild("safezone")
        and LP.PlayerGui.hud.safezone:FindFirstChild("equipment")
    if not eq then
        return
    end

    local okEntries, entries = pcall(debug.getupvalue, re.UpdateSearch, 4)
    if not okEntries or type(entries) ~= "table" then
        entries = nil
    end

    local function toastMsg(txt)
        if S.window and txt and txt ~= "" then
            elevate()
            pcall(function()
                S.window:notify({ title = "Fisch", text = tostring(txt), duration = 2.4 })
            end)
        end
    end

    -- 1. Rods (List Frame + Grid Frame)
    if entries then
        local function hookRodEntry(entry)
            if type(entry) ~= "table" or not entry.rodName then
                return
            end
            local rodName = entry.rodName
            local isSpoofed = S.spoofedBagRods[rodName] == true
            local function onEquipRodClick()
                if not alive() or not S.cfg.unlockBagRods then
                    return
                end
                if S.spoofedBagRods[entry.rodName] then
                    S.selectedRod = entry.rodName
                    toastMsg("Streaming " .. tostring(entry.rodName) .. "...")
                    task.spawn(function()
                        local ok, msg = applyVisual("rod", entry.rodName)
                        updateBagRodEquippedUi(entries, entry.rodName)
                        toastMsg(ok and msg or ("Error: " .. tostring(msg)))
                    end)
                elseif S.activeName then
                    resetVisual()
                    local realRodStat = getStatsFolder() and getStatsFolder():FindFirstChild("rod")
                    updateBagRodEquippedUi(entries, realRodStat and realRodStat.Value or nil)
                    toastMsg("Restored original rod")
                end
            end

            for _, btn in ipairs({ entry.Frame and entry.Frame:FindFirstChild("Equip"), entry.gridFrame }) do
                if btn and btn:IsA("GuiButton") and not btn:GetAttribute("__NSMW_BagHooked") then
                    btn:SetAttribute("__NSMW_BagHooked", true)
                    S.bagHookedBtns[#S.bagHookedBtns + 1] = btn
                    if isSpoofed then
                        disableSignalConns(btn.Activated)
                    end
                    S.bagConns[#S.bagConns + 1] = btn.Activated:Connect(onEquipRodClick)
                end
            end
        end

        for _, entry in pairs(entries) do
            hookRodEntry(entry)
        end
        if S.activeKind == "rod" and S.activeName then
            updateBagRodEquippedUi(entries, S.activeName)
        end
    end

    -- 2. Rod Skins (Container.Rods.Skins.ScrollingFrame)
    local rodsCont = eq:FindFirstChild("Container") and eq.Container:FindFirstChild("Rods")
    local skinsPanel = rodsCont and rodsCont:FindFirstChild("Skins")
    local skinsScroll = skinsPanel and skinsPanel:FindFirstChild("ScrollingFrame")
    if skinsScroll then
        local function refreshSkinButtons(activeSkin)
            for _, ch in ipairs(skinsScroll:GetChildren()) do
                local eqBtn = ch:IsA("Frame") and ch:FindFirstChild("Equip")
                if eqBtn then
                    local isEq = ch.Name == activeSkin
                    setEquipBtnStyle(eqBtn, isEq and "[Equipped]" or "[Equip]", isEq and GRAY_UI or Color3.fromRGB(161, 255, 192))
                end
            end
        end
        local function hookSkinCard(card)
            if not card:IsA("Frame") then
                return
            end
            local eqBtn = card:FindFirstChild("Equip")
            if not eqBtn or not eqBtn:IsA("GuiButton") or eqBtn:GetAttribute("__NSMW_BagHooked") then
                return
            end
            local skinName = card.Name
            if skinName == "Random Skin" then
                return
            end
            local headerLbl = skinsPanel:FindFirstChild("RodName")
            local parentRod = headerLbl and headerLbl:IsA("TextLabel") and headerLbl.Text:gsub(" Skins$", "") or nil
            if S.spoofedBagSkins[skinName] or (parentRod and S.spoofedBagRods[parentRod]) then
                eqBtn:SetAttribute("__NSMW_BagHooked", true)
                S.bagHookedBtns[#S.bagHookedBtns + 1] = eqBtn
                disableSignalConns(eqBtn.Activated)
                S.bagConns[#S.bagConns + 1] = eqBtn.Activated:Connect(function()
                    if not alive() or not S.cfg.unlockBagRods then
                        return
                    end
                    if skinName == "Default" and parentRod then
                        S.selectedRod = parentRod
                        toastMsg("Streaming " .. parentRod .. "...")
                        task.spawn(function()
                            local ok, msg = applyVisual("rod", parentRod)
                            refreshSkinButtons("Default")
                            if entries then
                                updateBagRodEquippedUi(entries, parentRod)
                            end
                            toastMsg(ok and msg or ("Error: " .. tostring(msg)))
                        end)
                    else
                        S.selectedSkin = skinName
                        toastMsg("Streaming " .. skinName .. "...")
                        task.spawn(function()
                            local ok, msg = applyVisual("skin", skinName)
                            refreshSkinButtons(skinName)
                            if entries and parentRod then
                                updateBagRodEquippedUi(entries, parentRod)
                            end
                            toastMsg(ok and msg or ("Error: " .. tostring(msg)))
                        end)
                    end
                end)
            end
        end
        for _, ch in ipairs(skinsScroll:GetChildren()) do
            hookSkinCard(ch)
        end
        S.bagConns[#S.bagConns + 1] = skinsScroll.ChildAdded:Connect(function(ch)
            task.defer(hookSkinCard, ch)
        end)
    end

    -- 3. Right Container Misc Tabs (Bobbers, Halos, Lanterns)
    local rightC = eq:FindFirstChild("Right") and eq.Right:FindFirstChild("Container")
    if rightC then
        -- Bobbers
        local bobbersScroll = rightC:FindFirstChild("Bobbers") and rightC.Bobbers:FindFirstChild("ScrollingFrame")
        if bobbersScroll then
            local function refreshBobberButtons()
                for _, ch in ipairs(bobbersScroll:GetChildren()) do
                    local eqBtn = ch:IsA("Frame") and ch:FindFirstChild("Equip")
                    if eqBtn then
                        local isEq = S.activeBobber == ch.Name
                        setEquipBtnStyle(eqBtn, isEq and "[Equipped]" or "[Equip]", isEq and GRAY_UI or GREEN_UI)
                    end
                end
            end
            local function hookBobberCard(card)
                if not card:IsA("Frame") or not S.spoofedBagBobbers[card.Name] then
                    return
                end
                local eqBtn = card:FindFirstChild("Equip")
                if not eqBtn or not eqBtn:IsA("GuiButton") or eqBtn:GetAttribute("__NSMW_BagHooked") then
                    return
                end
                eqBtn:SetAttribute("__NSMW_BagHooked", true)
                S.bagHookedBtns[#S.bagHookedBtns + 1] = eqBtn
                disableSignalConns(eqBtn.Activated)
                S.bagConns[#S.bagConns + 1] = eqBtn.Activated:Connect(function()
                    if not alive() or not S.cfg.unlockBagRods then
                        return
                    end
                    if S.activeBobber == card.Name then
                        S.activeBobber = nil
                        clearBobberFromTool(findRodTool(LP))
                        refreshBobberButtons()
                        toastMsg("Restored original bobber")
                    else
                        S.activeBobber = card.Name
                        S.selectedBobber = card.Name
                        local t = findRodTool(LP)
                        if t then
                            hookBobberTool(t)
                            if t:FindFirstChild("bobber") then
                                task.spawn(applyBobberToTool, t, S.activeBobber)
                            end
                        end
                        refreshBobberButtons()
                        toastMsg("Bobber set to " .. card.Name .. " (visible on cast)")
                    end
                end)
            end
            for _, ch in ipairs(bobbersScroll:GetChildren()) do
                hookBobberCard(ch)
            end
            S.bagConns[#S.bagConns + 1] = bobbersScroll.ChildAdded:Connect(function(ch)
                task.defer(hookBobberCard, ch)
            end)
        end

        -- Halos
        local halosScroll = rightC:FindFirstChild("Halos") and rightC.Halos:FindFirstChild("ScrollingFrame")
        if halosScroll then
            local function refreshHaloButtons()
                for _, ch in ipairs(halosScroll:GetChildren()) do
                    local eqBtn = ch:IsA("Frame") and ch:FindFirstChild("Equip")
                    if eqBtn then
                        local isEq = S.activeHalo == ch.Name
                        setEquipBtnStyle(eqBtn, isEq and "[Unequip]" or "[Equip]", isEq and RED_UI or GREEN_UI)
                    end
                end
            end
            local function hookHaloCard(card)
                if not card:IsA("Frame") or not S.spoofedBagHalos[card.Name] then
                    return
                end
                local eqBtn = card:FindFirstChild("Equip")
                if not eqBtn or not eqBtn:IsA("GuiButton") or eqBtn:GetAttribute("__NSMW_BagHooked") then
                    return
                end
                eqBtn:SetAttribute("__NSMW_BagHooked", true)
                S.bagHookedBtns[#S.bagHookedBtns + 1] = eqBtn
                disableSignalConns(eqBtn.Activated)
                S.bagConns[#S.bagConns + 1] = eqBtn.Activated:Connect(function()
                    if not alive() or not S.cfg.unlockBagRods then
                        return
                    end
                    if S.activeHalo == card.Name then
                        S.activeHalo = nil
                        if LP.Character then
                            clearTagged(LP.Character, "__NSMW_VisualHalo")
                        end
                        refreshHaloButtons()
                        toastMsg("Removed halo")
                    else
                        S.selectedHalo = card.Name
                        task.spawn(function()
                            local ok, msg = applyCharAttachment("halo", card.Name, "__NSMW_VisualHalo", "Head", CFrame.new(0, 1.4, 0), false)
                            if ok then
                                S.activeHalo = card.Name
                                refreshHaloButtons()
                            end
                            toastMsg(ok and msg or ("Error: " .. tostring(msg)))
                        end)
                    end
                end)
            end
            for _, ch in ipairs(halosScroll:GetChildren()) do
                hookHaloCard(ch)
            end
            S.bagConns[#S.bagConns + 1] = halosScroll.ChildAdded:Connect(function(ch)
                task.defer(hookHaloCard, ch)
            end)
        end

        -- Lanterns
        local lanternsScroll = rightC:FindFirstChild("Lanterns") and rightC.Lanterns:FindFirstChild("ScrollingFrame")
        if lanternsScroll then
            local function refreshLanternButtons()
                for _, ch in ipairs(lanternsScroll:GetChildren()) do
                    local eqBtn = ch:IsA("Frame") and ch:FindFirstChild("Equip")
                    if eqBtn then
                        local isEq = S.activeLantern == ch.Name
                        setEquipBtnStyle(eqBtn, isEq and "[Unequip]" or "[Equip]", isEq and RED_UI or GREEN_UI)
                    end
                end
            end
            local function hookLanternCard(card)
                if not card:IsA("Frame") or not S.spoofedBagLanterns[card.Name] then
                    return
                end
                local eqBtn = card:FindFirstChild("Equip")
                if not eqBtn or not eqBtn:IsA("GuiButton") or eqBtn:GetAttribute("__NSMW_BagHooked") then
                    return
                end
                eqBtn:SetAttribute("__NSMW_BagHooked", true)
                S.bagHookedBtns[#S.bagHookedBtns + 1] = eqBtn
                disableSignalConns(eqBtn.Activated)
                S.bagConns[#S.bagConns + 1] = eqBtn.Activated:Connect(function()
                    if not alive() or not S.cfg.unlockBagRods then
                        return
                    end
                    if S.activeLantern == card.Name then
                        S.activeLantern = nil
                        if LP.Character then
                            clearTagged(LP.Character, "__NSMW_VisualLantern")
                        end
                        refreshLanternButtons()
                        toastMsg("Removed lantern")
                    else
                        S.selectedLantern = card.Name
                        task.spawn(function()
                            local ok, msg = applyCharAttachment("lantern", card.Name, "__NSMW_VisualLantern", "HumanoidRootPart", CFrame.new(1.5, 0.8, 0.6), false)
                            if ok then
                                S.activeLantern = card.Name
                                refreshLanternButtons()
                            end
                            toastMsg(ok and msg or ("Error: " .. tostring(msg)))
                        end)
                    end
                end)
            end
            for _, ch in ipairs(lanternsScroll:GetChildren()) do
                hookLanternCard(ch)
            end
            S.bagConns[#S.bagConns + 1] = lanternsScroll.ChildAdded:Connect(function(ch)
                task.defer(hookLanternCard, ch)
            end)
        end
    end
end

local function setBagRodsUnlocked(enabled)
    if S.bagUnlockBusy then
        return false, "already updating Equipment Bag"
    end
    local pdr, re, loadRod, removeRod = getBagHelpers()
    if not pdr then
        return false, "Equipment Bag controller or debug.getupvalue unavailable"
    end
    if type(pdr.Data) ~= "table" or type(pdr.Data.Rods) ~= "table" then
        return false, "PlayerDataReplicator.Data.Rods not ready"
    end

    S.bagUnlockBusy = true
    local count = 0
    local statsFolder = getStatsFolder()
    local dataFolder = statsFolder and statsFolder.Parent

    if enabled then
        -- Pre-populate RodSkins locally so skin modal lists all skins unlocked
        if type(pdr.Data.RodSkins) == "table" then
            for _, sName in ipairs(skinNames) do
                if pdr.Data.RodSkins[sName] == nil then
                    pdr.Data.RodSkins[sName] = { stack = 1 }
                    S.spoofedBagSkins[sName] = true
                end
            end
        end

        -- Pre-populate missing VariantGroups locally to prevent loadRod from calling ChangeVariant remote
        if type(pdr.Data.VariantGroups) == "table" and type(rodLib) == "table" then
            for _, name in ipairs(rodNames) do
                local rData = rodLib[name]
                if type(rData) == "table" and rData.VariantGroup and pdr.Data.VariantGroups[rData.VariantGroup] == nil then
                    pdr.Data.VariantGroups[rData.VariantGroup] = { ActiveVariant = name }
                    S.spoofedVariantGroups[rData.VariantGroup] = true
                end
            end
        end

        for _, name in ipairs(rodNames) do
            if not alive() or not S.cfg.unlockBagRods then
                break
            end
            if pdr.Data.Rods[name] == nil then
                pdr.Data.Rods[name] = {
                    caught = 0,
                    enchant = "none",
                    favorited = false,
                    secondaryEnchant = "none",
                    skin = "Default",
                }
                S.spoofedBagRods[name] = true
                pcall(loadRod, name)
                count += 1
                if count % 25 == 0 then
                    task.wait()
                end
            end
        end

        -- Unlock Bobbers in Equipment Bag
        local bobberFolder = statsFolder and statsFolder:FindFirstChild("bobber")
        if bobberFolder then
            for _, bName in ipairs(bobberNames) do
                if bName ~= "Random Bobber" and not bobberFolder:FindFirstChild(bName) then
                    local sv = Instance.new("StringValue")
                    sv.Name = bName
                    sv.Parent = bobberFolder
                    S.spoofedBagBobbers[bName] = sv
                end
            end
        end

        -- Unlock Lanterns in Equipment Bag
        local lanternsFolder = dataFolder and dataFolder:FindFirstChild("Lanterns")
        if lanternsFolder then
            for _, lName in ipairs(lanternNames) do
                if lName ~= "Random Lantern" and not lanternsFolder:FindFirstChild(lName) then
                    local bv = Instance.new("BoolValue")
                    bv.Name = lName
                    bv.Parent = lanternsFolder
                    S.spoofedBagLanterns[lName] = bv
                end
            end
        end

        -- Unlock Halos in Equipment Bag
        if type(pdr.Data.Halos) == "table" and type(pdr.Data.Halos.Owned) == "table" then
            for _, hName in ipairs(haloNames) do
                if pdr.Data.Halos.Owned[hName] == nil then
                    pdr.Data.Halos.Owned[hName] = { stack = 1 }
                    S.spoofedBagHalos[hName] = true
                end
            end
            local halosUiMod = ReplicatedStorage:FindFirstChild("client")
                and ReplicatedStorage.client:FindFirstChild("legacyControllers")
                and ReplicatedStorage.client.legacyControllers:FindFirstChild("EquipmentController")
                and ReplicatedStorage.client.legacyControllers.EquipmentController:FindFirstChild("Components")
                and ReplicatedStorage.client.legacyControllers.EquipmentController.Components:FindFirstChild("MiscEquipment")
                and ReplicatedStorage.client.legacyControllers.EquipmentController.Components.MiscEquipment:FindFirstChild("Modules")
                and need(ReplicatedStorage.client.legacyControllers.EquipmentController.Components.MiscEquipment.Modules:FindFirstChild("Halos"))
            if halosUiMod and type(halosUiMod.Init) == "function" then
                local okI, initHalos = pcall(debug.getupvalue, halosUiMod.Init, 4)
                if okI and type(initHalos) == "function" then
                    pcall(initHalos)
                    local okH, onOwned = pcall(debug.getupvalue, initHalos, 8)
                    if okH and type(onOwned) == "function" then
                        pcall(onOwned, pdr.Data.Halos.Owned)
                    end
                end
            end
        end

        task.defer(hookBagEquipmentUi, pdr, re)
    else
        disconnectList(S.bagConns)
        for _, btn in ipairs(S.bagHookedBtns) do
            if btn and btn.Parent then
                pcall(function()
                    btn:SetAttribute("__NSMW_BagHooked", nil)
                end)
            end
        end
        table.clear(S.bagHookedBtns)
        for _, c in ipairs(S.disabledConns) do
            pcall(function()
                c:Enable()
            end)
        end
        table.clear(S.disabledConns)

        for name in pairs(S.spoofedBagRods) do
            pcall(removeRod, name)
            pdr.Data.Rods[name] = nil
            S.spoofedBagRods[name] = nil
            count += 1
            if count % 40 == 0 then
                task.wait()
            end
        end
        if type(pdr.Data.VariantGroups) == "table" then
            for vg in pairs(S.spoofedVariantGroups) do
                pdr.Data.VariantGroups[vg] = nil
            end
        end
        S.spoofedVariantGroups = {}

        if type(pdr.Data.RodSkins) == "table" then
            for sName in pairs(S.spoofedBagSkins) do
                pdr.Data.RodSkins[sName] = nil
            end
        end
        S.spoofedBagSkins = {}

        for bName, inst in pairs(S.spoofedBagBobbers) do
            if inst and inst.Parent then
                inst:Destroy()
            end
            S.spoofedBagBobbers[bName] = nil
        end

        for lName, inst in pairs(S.spoofedBagLanterns) do
            if inst and inst.Parent then
                inst:Destroy()
            end
            S.spoofedBagLanterns[lName] = nil
        end

        if type(pdr.Data.Halos) == "table" and type(pdr.Data.Halos.Owned) == "table" then
            for hName in pairs(S.spoofedBagHalos) do
                pdr.Data.Halos.Owned[hName] = nil
            end
            S.spoofedBagHalos = {}
            local halosUiMod = ReplicatedStorage:FindFirstChild("client")
                and ReplicatedStorage.client:FindFirstChild("legacyControllers")
                and ReplicatedStorage.client.legacyControllers:FindFirstChild("EquipmentController")
                and ReplicatedStorage.client.legacyControllers.EquipmentController:FindFirstChild("Components")
                and ReplicatedStorage.client.legacyControllers.EquipmentController.Components:FindFirstChild("MiscEquipment")
                and ReplicatedStorage.client.legacyControllers.EquipmentController.Components.MiscEquipment:FindFirstChild("Modules")
                and need(ReplicatedStorage.client.legacyControllers.EquipmentController.Components.MiscEquipment.Modules:FindFirstChild("Halos"))
            if halosUiMod and type(halosUiMod.Init) == "function" then
                local okI, initHalos = pcall(debug.getupvalue, halosUiMod.Init, 4)
                if okI and type(initHalos) == "function" then
                    local okH, onOwned = pcall(debug.getupvalue, initHalos, 8)
                    if okH and type(onOwned) == "function" then
                        pcall(onOwned, pdr.Data.Halos.Owned)
                    end
                end
            end
        else
            S.spoofedBagHalos = {}
        end
    end

    pcall(function()
        re:UpdateSearch("")
        if re.UpdateHeader then
            re:UpdateHeader()
        end
    end)
    S.bagUnlockBusy = false
    return true, enabled and ("Unlocked & spoofed Equipment Bag (" .. tostring(count) .. " rods + skins/bobbers/halos/lanterns)") or "Restored Equipment Bag"
end

applyBobberToTool = function(tool, bobberName)
    if not tool or not bobberName then
        return
    end
    local bobber = tool:FindFirstChild("bobber")
    if not bobber or not bobber:IsA("BasePart") then
        return
    end
    clearTagged(bobber, "__NSMW_VisualBobber")
    local bobData = bobbersMod and bobbersMod.Bobbers and bobbersMod.Bobbers[bobberName]
    local assetKey = (type(bobData) == "table" and bobData.OverrideModel) or bobberName
    local ok, src = pcall(assets.getAsync, "bobber", assetKey, 10)
    if not ok or not src then
        return
    end
    setInstVisibility(bobber, false)
    for _, child in ipairs(bobber:GetChildren()) do
        if child:IsA("Model") and child.Name ~= "__NSMW_VisualBobber" then
            for _, p in ipairs(child:GetDescendants()) do
                setInstVisibility(p, false)
            end
        end
    end
    local clone = src:Clone()
    clone.Name = "__NSMW_VisualBobber"
    prepNonColliding(clone)
    local anchor = (clone:IsA("Model") and (clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)))
        or (clone:IsA("BasePart") and clone)
    if anchor then
        weldPartTo(bobber, anchor, CFrame.new(), nil, clone)
    end
    clone.Parent = bobber
    playModelAnimations(clone)
end

clearBobberFromTool = function(tool)
    if not tool then
        return
    end
    local bobber = tool:FindFirstChild("bobber")
    if bobber then
        clearTagged(bobber, "__NSMW_VisualBobber")
        setInstVisibility(bobber, true)
        for _, child in ipairs(bobber:GetChildren()) do
            if child:IsA("Model") then
                for _, p in ipairs(child:GetDescendants()) do
                    setInstVisibility(p, true)
                end
            end
        end
    end
end

applyCharAttachment = function(kind, name, tag, limbName, offsetCFrame, hideFigParts)
    local char = LP.Character
    if not char then
        return false, "no character"
    end
    local limb = char:FindFirstChild(limbName)
        or (limbName == "Torso" and (char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")))
        or (limbName == "Right Arm" and char:FindFirstChild("RightHand"))
        or (limbName == "Left Arm" and char:FindFirstChild("LeftHand"))
        or char:FindFirstChild("HumanoidRootPart")
    if not limb or not limb:IsA("BasePart") then
        return false, "limb not found: " .. tostring(limbName)
    end
    clearTagged(char, tag)
    local ok, src = pcall(assets.getAsync, kind, name, 12)
    if not ok or not src then
        return false, "failed to stream " .. tostring(name)
    end
    local clone = src:Clone()
    clone.Name = tag
    local floatingModel = clone:FindFirstChild("FloatingModel")
    local floatingRoot = floatingModel and floatingModel:FindFirstChild("Root")
    local figTarget = hideFigParts and clone:IsA("Model") and clone:FindFirstChild("Fig" .. limbName:gsub(" ", ""))
    if figTarget and figTarget:IsA("BasePart") and figTarget.Size.Y > 0.01 then
        local ratio = limb.Size.Y / figTarget.Size.Y
        if math.abs(ratio - 1) > 0.15 then
            pcall(function()
                clone:ScaleTo(clone:GetScale() * ratio)
            end)
        end
    end
    prepNonColliding(clone)
    if floatingModel and floatingRoot and floatingRoot:IsA("BasePart") then
        floatingRoot.Anchored = true
    end
    if hideFigParts then
        for _, p in ipairs(clone:GetChildren()) do
            if p:IsA("BasePart") and p.Name:sub(1, 3) == "Fig" then
                p.Transparency = 1
            end
        end
    end
    local anchor = (clone:IsA("Model") and (figTarget or clone.PrimaryPart or clone:FindFirstChild("Main") or clone:FindFirstChild("Center") or clone:FindFirstChild("handle") or clone:FindFirstChildWhichIsA("BasePart", true)))
        or (clone:IsA("BasePart") and clone)
    if not anchor then
        clone:Destroy()
        return false, "no BasePart in " .. tostring(name)
    end
    weldPartTo(limb, anchor, offsetCFrame, nil, clone)
    clone.Parent = char
    playModelAnimations(clone)
    return true, "Applied " .. tostring(name)
end

local function applyFishHold(fishName, shiny, scale)
    local char = LP.Character
    if not char then
        return false, "no character"
    end
    local limb = char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHand") or char:FindFirstChild("HumanoidRootPart")
    if not limb or not limb:IsA("BasePart") then
        return false, "no arm limb"
    end
    clearTagged(char, "__NSMW_VisualFish")
    local key = shiny and ("Shiny_" .. fishName) or fishName
    local ok, src = pcall(assets.getAsync, "fish", key, 12)
    if (not ok or not src) and shiny then
        ok, src = pcall(assets.getAsync, "fish", fishName, 12)
    end
    if not ok or not src then
        return false, "failed to stream fish " .. tostring(fishName)
    end
    local clone = src:Clone()
    clone.Name = "__NSMW_VisualFish"
    if clone:IsA("Model") and scale and math.abs(scale - 1) > 0.01 then
        pcall(function()
            clone:ScaleTo(scale)
        end)
    end
    prepNonColliding(clone)
    local anchor = (clone:IsA("Model") and (clone:FindFirstChild("handle") or clone:FindFirstChild("Center") or clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)))
        or (clone:IsA("BasePart") and clone)
    if not anchor then
        clone:Destroy()
        return false, "no anchor in fish model"
    end
    weldPartTo(limb, anchor, CFrame.new(0, -1, -0.4) * CFrame.Angles(math.rad(-90), 0, 0), nil, clone)
    clone.Parent = char
    return true, "Holding " .. (shiny and "Shiny " or "") .. fishName
end

local function triggerVfxOnce(fxKey)
    local src = fxMap[fxKey]
    if not src then
        return false, "FX not found"
    end
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false, "no HumanoidRootPart"
    end
    local holder = Instance.new("Part")
    holder.Name = "__NSMW_VFXTemp"
    holder.Size = Vector3.new(1, 1, 1)
    holder.Transparency = 1
    holder.CanCollide = false
    holder.Anchored = true
    holder.CFrame = hrp.CFrame
    holder.Parent = workspace

    local clone = src:Clone()
    if clone:IsA("BasePart") then
        clone.Anchored = true
        clone.CanCollide = false
        clone.CFrame = hrp.CFrame
        clone.Parent = holder
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("ParticleEmitter") then
                d:Emit(25)
            end
        end
    elseif clone:IsA("ParticleEmitter") then
        clone.Parent = holder
        clone:Emit(30)
    else
        local refPart = clone:FindFirstChild("handle") or clone:FindFirstChild("VFX") or clone:FindFirstChildWhichIsA("BasePart", true)
        if refPart then
            local delta = hrp.CFrame * refPart.CFrame:Inverse()
            for _, d in ipairs(clone:GetDescendants()) do
                if d:IsA("BasePart") then
                    d.Anchored = true
                    d.CanCollide = false
                    d.CanTouch = false
                    d.CanQuery = false
                    d.CFrame = delta * d.CFrame
                end
            end
        end
        clone.Parent = holder
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("ParticleEmitter") then
                d:Emit(25)
            end
        end
    end
    task.delay(4, function()
        pcall(function()
            holder:Destroy()
        end)
    end)
    return true, "Triggered " .. tostring(fxKey)
end

local function setRodAura(fxKey)
    local tool = findRodTool(LP)
    local handle = tool and tool:FindFirstChild("handle")
    if not handle then
        return false, "equip or hold a rod first"
    end
    clearTagged(handle, "__NSMW_RodAura")
    if not fxKey then
        return true, "Cleared rod aura"
    end
    local src = fxMap[fxKey]
    if not src then
        return false, "FX not found"
    end
    local container = Instance.new("Attachment")
    container.Name = "__NSMW_RodAura"
    local clone = src:Clone()
    if clone:IsA("ParticleEmitter") then
        clone.Enabled = true
        clone.Parent = container
    else
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("ParticleEmitter") then
                local pe = d:Clone()
                pe.Enabled = true
                pe.Parent = container
            end
        end
        clone:Destroy()
    end
    container.Parent = handle
    return true, "Attached aura: " .. tostring(fxKey)
end

local function getOverheadTitleLabel(player)
    local char = player and player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local userGui = hrp and hrp:FindFirstChild("user")
    local lbl = userGui and userGui:FindFirstChild("title", true)
    return (lbl and lbl:IsA("TextLabel")) and lbl or nil
end

local function applyTitleToLabel(lbl, player, titleName)
    if not lbl or not player or not titleName or type(titlesMod) ~= "table" then
        return false, "invalid label, player, or title"
    end
    local data = titlesMod[titleName]
    if type(data) ~= "table" then
        return false, "title not found: " .. tostring(titleName)
    end
    if lbl:GetAttribute("__NSMW_OrigText") == nil then
        lbl:SetAttribute("__NSMW_OrigText", lbl.Text)
        lbl:SetAttribute("__NSMW_OrigVisible", lbl.Visible)
        lbl:SetAttribute("__NSMW_OrigColor", lbl.TextColor3)
        lbl:SetAttribute("__NSMW_OrigStrokeColor", lbl.TextStrokeColor3)
        lbl:SetAttribute("__NSMW_OrigStrokeTrans", lbl.TextStrokeTransparency)
    end
    for _, ch in ipairs(lbl:GetChildren()) do
        if ch:IsA("UIGradient") then
            if ch.Name ~= "__NSMW_TitleGrad" then
                ch.Enabled = false
            else
                ch:Destroy()
            end
        end
    end
    local displayText = (data.Text or titleName):gsub("{name}", player.DisplayName)
    lbl.Text = displayText
    lbl.Visible = true
    local family = data.CustomFont and data.CustomFont.Family or "rbxasset://fonts/families/SourceSansPro.json"
    local weight = data.CustomFont and data.CustomFont.Weight or Enum.FontWeight.Regular
    local style = data.CustomFont and data.CustomFont.Style or Enum.FontStyle.Normal
    local font = Font.new(family, weight, style)
    if data.Bold then
        font.Bold = true
    end
    if data.Italic then
        font.Style = Enum.FontStyle.Italic
    end
    lbl.FontFace = font
    if data.StrokeColor == Color3.new(1, 1, 1) then
        lbl.TextStrokeTransparency = 1
    elseif typeof(data.StrokeColor) == "Color3" then
        lbl.TextStrokeColor3 = data.StrokeColor
        lbl.TextStrokeTransparency = 0
    end
    if typeof(data.TextColor) == "ColorSequence" then
        lbl.TextColor3 = Color3.new(1, 1, 1)
        local grad = Instance.new("UIGradient")
        grad.Name = "__NSMW_TitleGrad"
        grad.Color = data.TextColor
        grad.Rotation = data.GradientRotation or 45
        if data.GradientTileMode then
            grad.TileMode = data.GradientTileMode
        end
        if data.GradientType then
            grad.Type = data.GradientType
        end
        if data.GradientScale then
            grad.Scale = data.GradientScale
        end
        if data.Animated then
            grad:AddTag("AnimatedGradient")
            grad:SetAttribute("AnimationSpeed", data.AnimationSpeed or 1)
        end
        grad.Parent = lbl
    elseif typeof(data.TextColor) == "Color3" then
        lbl.TextColor3 = data.TextColor
    end
    return true, "Applied title: " .. titleName
end

local function restoreTitleLabel(lbl)
    if not lbl or lbl:GetAttribute("__NSMW_OrigText") == nil then
        return
    end
    for _, ch in ipairs(lbl:GetChildren()) do
        if ch:IsA("UIGradient") then
            if ch.Name == "__NSMW_TitleGrad" then
                ch:Destroy()
            else
                ch.Enabled = true
            end
        end
    end
    lbl.Text = lbl:GetAttribute("__NSMW_OrigText")
    lbl.Visible = lbl:GetAttribute("__NSMW_OrigVisible") ~= false
    local oc = lbl:GetAttribute("__NSMW_OrigColor")
    if typeof(oc) == "Color3" then
        lbl.TextColor3 = oc
    end
    local osc = lbl:GetAttribute("__NSMW_OrigStrokeColor")
    if typeof(osc) == "Color3" then
        lbl.TextStrokeColor3 = osc
    end
    local ost = lbl:GetAttribute("__NSMW_OrigStrokeTrans")
    if type(ost) == "number" then
        lbl.TextStrokeTransparency = ost
    end
    lbl:SetAttribute("__NSMW_OrigText", nil)
    lbl:SetAttribute("__NSMW_OrigVisible", nil)
    lbl:SetAttribute("__NSMW_OrigColor", nil)
    lbl:SetAttribute("__NSMW_OrigStrokeColor", nil)
    lbl:SetAttribute("__NSMW_OrigStrokeTrans", nil)
end

local function getTabProfileWidgets()
    local pl = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("PlayerList")
    local dd = pl and pl:FindFirstChild("Dropdown")
    local prof = dd and dd:FindFirstChild("Profile")
    local bg = prof and prof:FindFirstChild("Background")
    local names = bg and bg:FindFirstChild("Names")
    if not names then
        return nil
    end
    return names:FindFirstChild("Title"), names:FindFirstChild("Username"), bg:FindFirstChild("Current")
end

local function syncTabProfileTitle()
    local titleLbl, userLbl, bgImg = getTabProfileWidgets()
    if not userLbl or not userLbl:IsA("TextLabel") then
        return
    end
    local uname = userLbl.Text:gsub("^@", "")
    local target = Players:FindFirstChild(uname)
    if not target then
        return
    end
    if titleLbl and titleLbl:IsA("TextLabel") then
        local override = (target == LP) and S.activeTitle or S.playerTitleOverrides[target]
        if override then
            applyTitleToLabel(titleLbl, target, override)
        else
            restoreTitleLabel(titleLbl)
        end
    end
    if bgImg and bgImg:IsA("ImageLabel") then
        local bgOverride = (target == LP) and S.activeCardBg or S.playerCardBgOverrides[target]
        local bgTable = cardBgMod and (cardBgMod.Backgrounds or cardBgMod)
        local bgData = bgOverride and bgTable and bgTable[bgOverride]
        if bgData and bgData.Image then
            if bgImg:GetAttribute("__NSMW_OrigBgImg") == nil then
                bgImg:SetAttribute("__NSMW_OrigBgImg", bgImg.Image)
            end
            bgImg.Image = bgData.Image
        else
            local orig = bgImg:GetAttribute("__NSMW_OrigBgImg")
            if orig ~= nil then
                bgImg.Image = orig
                bgImg:SetAttribute("__NSMW_OrigBgImg", nil)
            end
        end
    end
end

local function clearTitleLocks(player)
    local list = S.titleLockConns[player]
    if list then
        for _, c in ipairs(list) do
            pcall(function()
                c:Disconnect()
            end)
        end
        S.titleLockConns[player] = nil
    end
end

applyTitleToPlayer = function(player, titleName)
    clearTitleLocks(player)
    local lbl = getOverheadTitleLabel(player)
    if not lbl then
        return false, "overhead title label not found"
    end
    local ok, msg = applyTitleToLabel(lbl, player, titleName)
    if ok then
        local busy = false
        local expectedText = lbl.Text
        local locks = {}
        locks[#locks + 1] = lbl:GetPropertyChangedSignal("Text"):Connect(function()
            if busy or not alive() then
                return
            end
            local wanted = (player == LP) and S.activeTitle or S.playerTitleOverrides[player]
            if wanted == titleName and lbl.Text ~= expectedText then
                busy = true
                applyTitleToLabel(lbl, player, titleName)
                expectedText = lbl.Text
                busy = false
            end
        end)
        locks[#locks + 1] = lbl:GetPropertyChangedSignal("Visible"):Connect(function()
            if busy or not alive() then
                return
            end
            local wanted = (player == LP) and S.activeTitle or S.playerTitleOverrides[player]
            if wanted == titleName and not lbl.Visible then
                busy = true
                lbl.Visible = true
                busy = false
            end
        end)
        S.titleLockConns[player] = locks
        task.defer(syncTabProfileTitle)
    end
    return ok, msg
end

local function restorePlayerTitle(player)
    clearTitleLocks(player)
    restoreTitleLabel(getOverheadTitleLabel(player))
    task.defer(syncTabProfileTitle)
end

local tabGradients = {
    Rainbow = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 85, 85)),
        ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 85)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(85, 255, 145)),
        ColorSequenceKeypoint.new(0.75, Color3.fromRGB(85, 190, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 95, 255)),
    }),
    Crimson = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 95, 105)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(140, 15, 35)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 95, 105)),
    }),
    Gold = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 145)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 165, 30)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 240, 145)),
    }),
    Cyan = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(130, 245, 255)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(30, 120, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 245, 255)),
    }),
    Amethyst = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(230, 165, 255)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(125, 45, 235)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(230, 165, 255)),
    }),
    Emerald = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 255, 180)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(20, 180, 95)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 255, 180)),
    }),
}
local tabGradNames = { "Rainbow", "Crimson", "Gold", "Cyan", "Amethyst", "Emerald" }

local function getPlayerListRow(player)
    local pl = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("PlayerList")
    local list = pl and pl:FindFirstChild("Panel") and pl.Panel:FindFirstChild("List")
    return (list and player) and list:FindFirstChild(player.Name) or nil
end

local function getTabDisplayNameLabel(player)
    local row = getPlayerListRow(player)
    local dn = row and row:FindFirstChild("DisplayName", true)
    return (dn and dn:IsA("TextLabel")) and dn or nil
end

local function applyTabGradient(player, presetName)
    local dn = getTabDisplayNameLabel(player)
    if not dn then
        return false, "PlayerList row not found"
    end
    local seq = tabGradients[presetName]
    if not seq then
        return false, "preset not found"
    end
    if dn:GetAttribute("__NSMW_OrigTextColor") == nil then
        dn:SetAttribute("__NSMW_OrigTextColor", dn.TextColor3)
    end
    for _, ch in ipairs(dn:GetChildren()) do
        if ch:IsA("UIGradient") then
            if ch.Name == "__NSMW_TabGrad" then
                ch:Destroy()
            else
                ch.Enabled = false
            end
        end
    end
    dn.TextColor3 = Color3.new(1, 1, 1)
    local grad = Instance.new("UIGradient")
    grad.Name = "__NSMW_TabGrad"
    grad.Color = seq
    grad.Rotation = 35
    grad:AddTag("AnimatedGradient")
    grad:SetAttribute("AnimationSpeed", Vector2.new(0, -0.35))
    grad.Parent = dn
    return true, "Applied Tab gradient: " .. presetName
end

local function restoreTabGradient(player)
    local dn = getTabDisplayNameLabel(player)
    if not dn then
        return
    end
    for _, ch in ipairs(dn:GetChildren()) do
        if ch:IsA("UIGradient") then
            if ch.Name == "__NSMW_TabGrad" then
                ch:Destroy()
            else
                ch.Enabled = true
            end
        end
    end
    local oc = dn:GetAttribute("__NSMW_OrigTextColor")
    if typeof(oc) == "Color3" then
        dn.TextColor3 = oc
        dn:SetAttribute("__NSMW_OrigTextColor", nil)
    end
end

local function applyCompanionVisual(compName)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false, "no character"
    end
    local compTable = companionsMod and (companionsMod.Companions or companionsMod)
    local data = compTable and compTable[compName]
    if type(data) ~= "table" then
        return false, "companion not found"
    end
    local modelKey = data.Model or compName
    local skinKey = data.Skins and data.Skins[1]
    local ok, src = false, nil
    if skinKey and skinKey ~= "" then
        ok, src = pcall(assets.getAsync, "companion", modelKey .. "/" .. skinKey, 12)
    end
    if not ok or not src then
        ok, src = pcall(assets.getAsync, "companion", modelKey, 12)
    end
    if not ok or not src then
        return false, "failed to stream " .. tostring(compName)
    end
    clearTagged(char, "__NSMW_VisualCompanion")
    local clone = src:Clone()
    clone.Name = "__NSMW_VisualCompanion"
    prepNonColliding(clone)
    local anchor = (clone:IsA("Model") and (clone.PrimaryPart or clone:FindFirstChild("RootPart") or clone:FindFirstChildWhichIsA("BasePart", true)))
        or (clone:IsA("BasePart") and clone)
    if not anchor then
        clone:Destroy()
        return false, "no BasePart in companion"
    end
    local offset = typeof(data.FollowOffset) == "Vector3" and CFrame.new(data.FollowOffset) or CFrame.new(-4, 0, 1.5)
    weldPartTo(hrp, anchor, offset, nil, clone)
    clone.Parent = char
    playModelAnimations(clone)
    return true, "Spawned companion: " .. compName
end

local function findPlayerBoat(player)
    local active = workspace:FindFirstChild("active")
    local boats = active and active:FindFirstChild("boats")
    local folder = boats and player and boats:FindFirstChild(player.Name)
    if not folder then
        return nil
    end
    for _, ch in ipairs(folder:GetChildren()) do
        if ch:IsA("Model") then
            return ch
        end
    end
    return nil
end

local function setBoatOriginalVisibility(boat, visible)
    if not boat then
        return
    end
    local body = boat:FindFirstChild("Body")
    if body then
        for _, d in ipairs(body:GetDescendants()) do
            setInstVisibility(d, visible)
        end
    end
    for _, ch in ipairs(boat:GetChildren()) do
        if ch ~= body and ch.Name ~= "__NSMW_VisualVessel" and ch.Name ~= "Information" then
            if ch:IsA("BasePart") and ch.Name ~= "Base" and ch.Name ~= "HitBox" and ch.Name ~= "PlanePart" and not ch:IsA("Seat") and not ch:IsA("VehicleSeat") then
                setInstVisibility(ch, visible)
            elseif ch:IsA("Model") then
                for _, d in ipairs(ch:GetDescendants()) do
                    setInstVisibility(d, visible)
                end
            end
        end
    end
end

local function resetBoatVisual()
    local boat = findPlayerBoat(LP)
    if boat then
        clearTagged(boat, "__NSMW_VisualVessel")
        setBoatOriginalVisibility(boat, true)
        local ownerSeat = boat:FindFirstChild("owner")
        if ownerSeat then
            for _, d in ipairs(ownerSeat:GetDescendants()) do
                if d:IsA("Animation") then
                    local orig = d:GetAttribute("__NSMW_OrigAnim")
                    if orig ~= nil then
                        d.AnimationId = orig
                        d:SetAttribute("__NSMW_OrigAnim", nil)
                    end
                end
            end
        end
    end
end

local function applyBoatVisual(vesselName)
    local boat = findPlayerBoat(LP)
    if not boat then
        return true, "Saved boat (" .. vesselName .. ") - spawn your boat to see it"
    end
    local base = boat:FindFirstChild("Base") or boat.PrimaryPart or boat:FindFirstChildWhichIsA("BasePart")
    if not base then
        return false, "spawned boat has no Base part"
    end
    local ok, src = pcall(assets.getAsync, "vessel", vesselName, 12)
    if not ok or not src then
        return false, "failed to stream vessel " .. tostring(vesselName)
    end
    resetBoatVisual()
    setBoatOriginalVisibility(boat, false)

    local clone = src:Clone()
    clone.Name = "__NSMW_VisualVessel"

    -- Copy driver sit animation(s) from clone.owner to realBoat.owner before disabling seats
    local realOwner = boat:FindFirstChild("owner")
    local cloneOwner = clone:FindFirstChild("owner")
    if realOwner and cloneOwner then
        local srcAnims = {}
        for _, d in ipairs(cloneOwner:GetDescendants()) do
            if d:IsA("Animation") then
                srcAnims[d.Name] = d.AnimationId
            end
        end
        for _, d in ipairs(realOwner:GetDescendants()) do
            if d:IsA("Animation") and srcAnims[d.Name] then
                if d:GetAttribute("__NSMW_OrigAnim") == nil then
                    d:SetAttribute("__NSMW_OrigAnim", d.AnimationId)
                end
                d.AnimationId = srcAnims[d.Name]
            end
        end
    end

    for _, d in ipairs(clone:GetDescendants()) do
        if
            d:IsA("BodyMover")
            or d:IsA("LinearVelocity")
            or d:IsA("AngularVelocity")
            or d:IsA("AlignOrientation")
            or d:IsA("AlignPosition")
            or d:IsA("PlaneConstraint")
            or d:IsA("VectorForce")
            or d:IsA("Torque")
        then
            d:Destroy()
        elseif d:IsA("BaseScript") or d:IsA("ProximityPrompt") then
            d.Enabled = false
        elseif d:IsA("Seat") or d:IsA("VehicleSeat") then
            d.Disabled = true
            d.Transparency = 1
        elseif d:IsA("BasePart") and (d.Name == "Base" or d.Name == "HitBox" or d.Name == "PlanePart") then
            d.Transparency = 1
        end
    end
    prepNonColliding(clone)
    local cloneBase = (clone:IsA("Model") and (clone:FindFirstChild("Base") or clone.PrimaryPart or clone:FindFirstChildWhichIsA("BasePart", true)))
        or (clone:IsA("BasePart") and clone)
    if not cloneBase then
        clone:Destroy()
        setBoatOriginalVisibility(boat, true)
        return false, "no BasePart in " .. tostring(vesselName)
    end
    local planePart = clone:FindFirstChild("PlanePart")
    if planePart then
        planePart:Destroy()
    end
    weldPartTo(base, cloneBase, CFrame.new(), nil, clone)
    clone.Parent = boat
    playModelAnimations(clone)
    return true, "Replaced boat visual with " .. vesselName
end

local function formatCommas(n)
    local s = tostring(math.floor(n))
    local left, num, right = string.match(s, "^([^%d]*%d)(%d*)(.-)$")
    return left .. (num:reverse():gsub("(%d%d%d)", "%1,"):reverse()) .. right
end

local function setVisualLabel(lbl, newText)
    if not lbl or not lbl:IsA("TextLabel") then
        return
    end
    if lbl:GetAttribute("__NSMW_OrigStatText") == nil then
        lbl:SetAttribute("__NSMW_OrigStatText", lbl.Text)
    end
    lbl.Text = newText
end

local function restoreVisualLabel(lbl)
    if not lbl or not lbl:IsA("TextLabel") then
        return
    end
    local orig = lbl:GetAttribute("__NSMW_OrigStatText")
    if orig ~= nil then
        lbl.Text = orig
        lbl:SetAttribute("__NSMW_OrigStatText", nil)
    end
end

local function clearStatLocks(player)
    local list = S.statLockConns[player]
    if list then
        for _, c in ipairs(list) do
            pcall(function()
                c:Disconnect()
            end)
        end
        S.statLockConns[player] = nil
    end
end

local function lockStatLabel(player, lbl, newText, checkFn)
    if not lbl or not lbl:IsA("TextLabel") then
        return
    end
    setVisualLabel(lbl, newText)
    local list = S.statLockConns[player]
    if not list then
        list = {}
        S.statLockConns[player] = list
    end
    local busy = false
    list[#list + 1] = lbl:GetPropertyChangedSignal("Text"):Connect(function()
        if busy or not alive() or not checkFn() then
            return
        end
        if lbl.Text ~= newText then
            busy = true
            lbl.Text = newText
            busy = false
        end
    end)
end

applyPlayerLevelVisual = function(player, levelNum)
    if not player or not levelNum then
        return false, "invalid player or level"
    end
    S.statSpoofedLevel[player] = levelNum
    local function isActive()
        return S.statSpoofedLevel[player] == levelNum
    end
    local plain = tostring(math.floor(levelNum))
    local formatted = formatCommas(levelNum)
    local row = getPlayerListRow(player)
    if row then
        lockStatLabel(player, row:FindFirstChild("Level"), formatted, isActive)
    end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local userGui = hrp and hrp:FindFirstChild("user")
    if userGui then
        lockStatLabel(player, userGui:FindFirstChild("level", true), "Level: " .. plain, isActive)
    end
    if player == LP then
        local hud = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("hud")
        local sz = hud and hud:FindFirstChild("safezone")
        if sz then
            lockStatLabel(player, sz:FindFirstChild("lvl"), "Level " .. plain, isActive)
        end
    end
    return true, "Set Level to " .. plain .. " (" .. player.Name .. ")"
end

local function applyPlayerCoinsVisual(player, coinsNum)
    if not player or not coinsNum then
        return false, "invalid player or C$"
    end
    S.statSpoofedCoins[player] = coinsNum
    local function isActive()
        return S.statSpoofedCoins[player] == coinsNum
    end
    local formatted = formatCommas(coinsNum)
    local row = getPlayerListRow(player)
    if row then
        lockStatLabel(player, row:FindFirstChild("C$"), formatted, isActive)
    end
    if player == LP then
        local hud = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("hud")
        local sz = hud and hud:FindFirstChild("safezone")
        if sz then
            lockStatLabel(player, sz:FindFirstChild("coins"), formatted .. " C$", isActive)
        end
    end
    return true, "Set C$ to " .. formatted .. " (" .. player.Name .. ")"
end

local function applyStreakVisual(streakNum)
    local stats = getStatsFolder()
    local ts = stats and stats:FindFirstChild("tracker_streak")
    if not ts then
        return false, "tracker_streak not found"
    end
    if ts:GetAttribute("__NSMW_OrigStreak") == nil then
        ts:SetAttribute("__NSMW_OrigStreak", ts.Value)
    end
    ts.Value = streakNum
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local userGui = hrp and hrp:FindFirstChild("user")
    local icons = userGui and userGui:FindFirstChild("icons")
    local streak = icons and icons:FindFirstChild("streak")
    if streak then
        setVisualLabel(streak:FindFirstChild("label"), tostring(math.floor(streakNum)))
    end
    return true, "Set Catch Streak to " .. formatCommas(streakNum)
end

local function clearCrownEmoteLocks(player)
    S.crownEmoteGen[player] = (S.crownEmoteGen[player] or 0) + 1
    local list = S.crownEmoteConns[player]
    if list then
        for _, c in ipairs(list) do
            pcall(function()
                c:Disconnect()
            end)
        end
        S.crownEmoteConns[player] = nil
    end
end

hookCrownEmoteModel = function(player, emoteModel, instant)
    if not player or not emoteModel or not emoteModel.Parent then
        return
    end
    local targetNum = S.statSpoofedCrown[player]
    if not targetNum then
        return
    end
    task.spawn(function()
        if not alive() or not emoteModel.Parent then
            return
        end
        local char = player.Character
        local isCrown = emoteModel:FindFirstChild("Crown") ~= nil
            or (char and char:GetAttribute("ActiveEmoteName") == "crown")
        local poi = emoteModel:FindFirstChild("POIHeader") or emoteModel:WaitForChild("POIHeader", 2)
        if not poi or not emoteModel.Parent or not alive() then
            return
        end
        if not isCrown and emoteModel:FindFirstChild("Crown") == nil then
            return
        end
        local title = poi:FindFirstChild("title") or poi:WaitForChild("title", 2)
        if not title or not title:IsA("TextLabel") or not emoteModel.Parent or not alive() then
            return
        end
        if S.statSpoofedCrown[player] ~= targetNum then
            return
        end

        clearCrownEmoteLocks(player)
        local myCrownGen = S.crownEmoteGen[player]
        if title:GetAttribute("__NSMW_OrigStatText") == nil then
            title:SetAttribute("__NSMW_OrigStatText", title.Text)
        end

        local finalText = tostring(math.floor(targetNum))
        local desiredText = instant and finalText or "0"
        local busy = false
        local function applyText(txt)
            desiredText = txt
            if title.Text ~= txt then
                busy = true
                title.Text = txt
                busy = false
            end
        end

        local list = {}
        S.crownEmoteConns[player] = list
        list[#list + 1] = title:GetPropertyChangedSignal("Text"):Connect(function()
            if busy or not alive() or S.crownEmoteGen[player] ~= myCrownGen or S.statSpoofedCrown[player] ~= targetNum then
                return
            end
            if title.Text ~= desiredText then
                busy = true
                title.Text = desiredText
                busy = false
            end
        end)
        list[#list + 1] = emoteModel.AncestryChanged:Connect(function(_, parent)
            if not parent and S.crownEmoteGen[player] == myCrownGen then
                clearCrownEmoteLocks(player)
            end
        end)

        if instant then
            applyText(finalText)
            return
        end

        local duration = 1.65
        local t0 = os.clock()
        applyText("0")
        while alive() and emoteModel.Parent and S.crownEmoteGen[player] == myCrownGen and S.statSpoofedCrown[player] == targetNum do
            local alpha = math.clamp((os.clock() - t0) / duration, 0, 1)
            local eased = 1 - (1 - alpha) ^ 3
            local val = math.floor(targetNum * eased + 0.5)
            applyText(tostring(val))
            if alpha >= 1 then
                break
            end
            task.wait(0.03)
        end
        if alive() and emoteModel.Parent and S.crownEmoteGen[player] == myCrownGen and S.statSpoofedCrown[player] == targetNum then
            applyText(finalText)
        end
    end)
end

local function applyPlayerCrownVisual(player, catchesNum)
    if not player or not catchesNum then
        return false, "invalid player or catches"
    end
    S.statSpoofedCrown[player] = catchesNum
    if player == LP then
        local stats = getStatsFolder()
        local fc = stats and stats:FindFirstChild("tracker_fishcaught")
        if fc then
            if fc:GetAttribute("__NSMW_OrigFishCaught") == nil then
                fc:SetAttribute("__NSMW_OrigFishCaught", fc.Value)
            end
            fc.Value = catchesNum
        end
    end
    local char = player.Character
    local em = char and char:FindFirstChild("EmoteModel")
    if em then
        hookCrownEmoteModel(player, em, true)
    end
    return true, "Set /e crown to " .. tostring(math.floor(catchesNum)) .. " (" .. player.Name .. ")"
end

local function triggerCrownEmote()
    local ev = ReplicatedStorage:FindFirstChild("events")
    local useEmote = ev and ev:FindFirstChild("UseEmoteWheel")
    if not useEmote then
        return false, "UseEmoteWheel remote not found"
    end
    useEmote:FireServer("crown")
    return true, "Triggered /e crown emote"
end

local function restorePlayerStatsVisual(player)
    clearStatLocks(player)
    clearCrownEmoteLocks(player)
    local row = getPlayerListRow(player)
    if row then
        restoreVisualLabel(row:FindFirstChild("Level"))
        restoreVisualLabel(row:FindFirstChild("C$"))
    end
    local char = player and player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local userGui = hrp and hrp:FindFirstChild("user")
    if userGui then
        restoreVisualLabel(userGui:FindFirstChild("level", true))
    end
    local em = char and char:FindFirstChild("EmoteModel")
    local poi = em and em:FindFirstChild("POIHeader")
    if poi then
        restoreVisualLabel(poi:FindFirstChild("title"))
    end
    if player == LP then
        local hud = LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("hud")
        local sz = hud and hud:FindFirstChild("safezone")
        if sz then
            restoreVisualLabel(sz:FindFirstChild("lvl"))
            restoreVisualLabel(sz:FindFirstChild("coins"))
        end
    end
end

local function restoreAllStatsVisual()
    for p in pairs(S.statSpoofedLevel) do
        restorePlayerStatsVisual(p)
    end
    for p in pairs(S.statSpoofedCoins) do
        restorePlayerStatsVisual(p)
    end
    for p in pairs(S.statSpoofedCrown) do
        restorePlayerStatsVisual(p)
    end
    S.statSpoofedLevel = {}
    S.statSpoofedCoins = {}
    S.statSpoofedCrown = {}
    restorePlayerStatsVisual(LP)
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local userGui = hrp and hrp:FindFirstChild("user")
    local icons = userGui and userGui:FindFirstChild("icons")
    local streak = icons and icons:FindFirstChild("streak")
    if streak then
        restoreVisualLabel(streak:FindFirstChild("label"))
    end
    local stats = getStatsFolder()
    local ts = stats and stats:FindFirstChild("tracker_streak")
    if ts then
        local orig = ts:GetAttribute("__NSMW_OrigStreak")
        if orig ~= nil then
            ts.Value = orig
            ts:SetAttribute("__NSMW_OrigStreak", nil)
        end
    end
    local fc = stats and stats:FindFirstChild("tracker_fishcaught")
    if fc then
        local orig = fc:GetAttribute("__NSMW_OrigFishCaught")
        if orig ~= nil then
            fc.Value = orig
            fc:SetAttribute("__NSMW_OrigFishCaught", nil)
        end
    end
end

hookBobberTool = function(tool)
    if not tool or not isRodTool(tool) then
        return
    end
    if S.activeBobber and tool:FindFirstChild("bobber") then
        task.defer(applyBobberToTool, tool, S.activeBobber)
    end
    if not S.hookedBobberTools[tool] then
        S.hookedBobberTools[tool] = true
        S.charConns[#S.charConns + 1] = tool.ChildAdded:Connect(function(sub)
            if alive() and S.activeBobber and sub.Name == "bobber" then
                task.defer(applyBobberToTool, tool, S.activeBobber)
            end
        end)
    end
end

local function watchCharacter(char)
    disconnectList(S.charConns)
    if not char then
        return
    end
    for _, child in ipairs(char:GetChildren()) do
        if isRodTool(child) then
            hookBobberTool(child)
        elseif child.Name == "EmoteModel" and S.statSpoofedCrown[LP] then
            task.defer(hookCrownEmoteModel, LP, child)
        end
    end
    S.charConns[#S.charConns + 1] = char.ChildAdded:Connect(function(child)
        if not alive() then
            return
        end
        if isRodTool(child) or child.Name == "RodBodyModel" then
            task.defer(reapplyActive)
            if isRodTool(child) then
                hookBobberTool(child)
            end
        elseif child.Name == "EmoteModel" and S.statSpoofedCrown[LP] then
            task.defer(hookCrownEmoteModel, LP, child)
        end
    end)
end

local function watchBackpack(bp)
    disconnectList(S.bpConns)
    if not bp then
        return
    end
    S.bpConns[#S.bpConns + 1] = bp.ChildAdded:Connect(function(child)
        if not alive() then
            return
        end
        if isRodTool(child) then
            task.defer(reapplyActive)
        end
    end)
end

if LP.Character then
    watchCharacter(LP.Character)
end
conn(LP.CharacterAdded:Connect(function(char)
    watchCharacter(char)
    task.delay(0.6, function()
        if not alive() then
            return
        end
        if S.activeHalo then
            applyCharAttachment("halo", S.activeHalo, "__NSMW_VisualHalo", "Head", CFrame.new(0, 1.4, 0), false)
        end
        if S.activeLantern then
            applyCharAttachment("lantern", S.activeLantern, "__NSMW_VisualLantern", "HumanoidRootPart", CFrame.new(1.5, 0.8, 0.6), false)
        end
        if S.activeAccessory then
            local limb = weldAccMap[S.activeAccessory] or "Torso"
            applyCharAttachment("weldAccessory", S.activeAccessory, "__NSMW_VisualAccessory", limb, CFrame.new(), true)
        end
        if S.activeCompanion then
            applyCompanionVisual(S.activeCompanion)
        end
        if S.activeTitle then
            applyTitleToPlayer(LP, S.activeTitle)
        end
        if S.statSpoofedLevel[LP] then
            applyPlayerLevelVisual(LP, S.statSpoofedLevel[LP])
        end
    end)
end))
if LP:FindFirstChild("Backpack") then
    watchBackpack(LP.Backpack)
end
conn(LP.ChildAdded:Connect(function(child)
    if child.Name == "Backpack" then
        watchBackpack(child)
    end
end))

do
    local function hookBoatFolder(folder)
        if not folder or S.hookedBoatFolders[folder] then
            return
        end
        S.hookedBoatFolders[folder] = true
        conn(folder.ChildAdded:Connect(function(child)
            if alive() and S.activeVessel and child:IsA("Model") then
                task.delay(0.25, function()
                    if alive() and S.activeVessel then
                        applyBoatVisual(S.activeVessel)
                    end
                end)
            end
        end))
    end
    local active = workspace:FindFirstChild("active")
    local boats = active and active:FindFirstChild("boats")
    if boats then
        local myFolder = boats:FindFirstChild(LP.Name)
        if myFolder then
            hookBoatFolder(myFolder)
        end
        conn(boats.ChildAdded:Connect(function(ch)
            if alive() and ch.Name == LP.Name then
                hookBoatFolder(ch)
            end
        end))
    end
end

-- =========================================================================
-- Auto Fishing Macro (Pure Input — Zero Remotes, PC & Mobile Compatible)
-- =========================================================================
local MacroRunService = game:GetService("RunService")
local MacroUIS = game:GetService("UserInputService")
local MacroGuiService = game:GetService("GuiService")
local MacroVIM = nil
do
    local okV, vim = pcall(function()
        return game:GetService("VirtualInputManager")
    end)
    if okV then
        MacroVIM = vim
    end
end

local MacroBiteTypes = modules and modules:FindFirstChild("fishing") and need(modules.fishing:FindFirstChild("BiteTypes"))
local MacroRodState = (type(MacroBiteTypes) == "table" and type(MacroBiteTypes.RodState) == "table") and MacroBiteTypes.RodState
    or {
        Destroyed = 0,
        Unequipped = 1,
        Equipping = 2,
        Equipped = 3,
        Casting = 4,
        Searching = 5,
        Luring = 6,
        PreReel = 7,
        Reeling = 8,
        CatchFinished = 9,
    }
local MacroReelController = nil
do
    local cli = ReplicatedStorage:FindFirstChild("client")
    local lc = cli and cli:FindFirstChild("legacyControllers")
    local rc = lc and lc:FindFirstChild("ReelController")
    if rc then
        MacroReelController = need(rc)
    end
end

local M = {
    castHeld = false,
    castMode = nil, -- "Trigger" | "Mouse" | "Touch"
    castX = 0,
    castY = 0,
    castStartAt = 0,
    castPeak = 0,
    nextCastAt = 0,

    nextShakeAt = 0,

    reelHeld = false,
    reelMode = nil, -- "Space" | "Mouse" | "Touch"
    reelX = 0,
    reelY = 0,
    lastFishPos = nil,
    fishVel = 0,
    lastBarPos = nil,
    barVel = 0,
    wasReeling = false,
    wasShaking = false,
    wasBusy = false,

    statusText = "Idle",
    statusLabel = nil,
}

local function macroSetStatus(txt)
    if M.statusText == txt then
        return
    end
    M.statusText = txt
    if M.statusLabel and M.statusLabel.set_text then
        pcall(function()
            M.statusLabel:set_text("Status: " .. txt)
        end)
    end
end

local function isMobileInput()
    local pref = S.fish.inputPlatform
    if pref == "Mobile (Touch)" then
        return true
    elseif pref == "PC (Mouse)" then
        return false
    end
    return MacroUIS.TouchEnabled and not MacroUIS.KeyboardEnabled
end

local function getButtonScreenCenter(guiObj)
    local pos = guiObj.AbsolutePosition
    local sz = guiObj.AbsoluteSize
    local inset = MacroGuiService:GetGuiInset()
    return math.floor(pos.X + sz.X * 0.5 + inset.X), math.floor(pos.Y + sz.Y * 0.5 + inset.Y)
end

local function getSafeEmptyScreenPoint()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local inset = MacroGuiService:GetGuiInset()
    local pg = LP:FindFirstChild("PlayerGui")
    local candidates = {
        { 0.05, 0.30 },
        { 0.95, 0.30 },
        { 0.50, 0.08 },
        { 0.08, 0.70 },
        { 0.92, 0.70 },
        { 0.50, 0.18 },
    }
    for _, c in ipairs(candidates) do
        local gx = math.floor(vp.X * c[1])
        local gy = math.floor(vp.Y * c[2])
        local blocked = false
        if pg then
            local okG, objs = pcall(pg.GetGuiObjectsAtPosition, pg, gx, gy)
            if okG and type(objs) == "table" then
                for _, o in ipairs(objs) do
                    if o:IsA("GuiButton") and o.Visible and o.Active then
                        blocked = true
                        break
                    end
                end
            end
        end
        if not blocked then
            return gx + math.floor(inset.X), gy + math.floor(inset.Y)
        end
    end
    return math.floor(vp.X * 0.5 + inset.X), math.floor(vp.Y * 0.18 + inset.Y)
end

local function setCastHold(hold)
    if not MacroVIM then
        return
    end
    if hold then
        if M.castHeld then
            return
        end
        local pg = LP:FindFirstChild("PlayerGui")
        local fbm = pg and pg:FindFirstChild("FishButtonMobile")
        local fbmBtn = fbm and fbm.Enabled and fbm:FindFirstChild("Frame") and fbm.Frame:FindFirstChild("button")
        local pref = S.fish.castInput
        if fbmBtn and fbmBtn:IsA("GuiObject") and fbmBtn.Visible then
            local x, y = getButtonScreenCenter(fbmBtn)
            local useTouch = (pref == "Touch") or (pref ~= "Mouse" and isMobileInput())
            M.castX = x
            M.castY = y
            M.castMode = useTouch and "Touch" or "Mouse"
            M.castHeld = true
            if useTouch then
                pcall(MacroVIM.SendTouchEvent, MacroVIM, 90, 0, x, y)
            else
                pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, x, y, 0, true, game, 1)
            end
        elseif pref == "Auto (Trigger)" then
            M.castMode = "Trigger"
            M.castHeld = true
            pcall(MacroVIM.SendKeyEvent, MacroVIM, true, Enum.KeyCode.ButtonR2, false, game)
        elseif pref == "Touch" or (pref ~= "Mouse" and isMobileInput()) then
            local x, y = getSafeEmptyScreenPoint()
            M.castX = x
            M.castY = y
            M.castMode = "Touch"
            M.castHeld = true
            pcall(MacroVIM.SendTouchEvent, MacroVIM, 90, 0, x, y)
        else
            local x, y = getSafeEmptyScreenPoint()
            M.castX = x
            M.castY = y
            M.castMode = "Mouse"
            M.castHeld = true
            pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, x, y, 0, true, game, 1)
        end
    else
        if not M.castHeld then
            return
        end
        local mode = M.castMode
        local x, y = M.castX, M.castY
        M.castHeld = false
        M.castMode = nil
        if mode == "Trigger" then
            pcall(MacroVIM.SendKeyEvent, MacroVIM, false, Enum.KeyCode.ButtonR2, false, game)
        elseif mode == "Touch" then
            pcall(MacroVIM.SendTouchEvent, MacroVIM, 90, 2, x, y)
        elseif mode == "Mouse" then
            pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, x, y, 0, false, game, 1)
        end
    end
end

local function setReelHold(hold)
    if not MacroVIM then
        return
    end
    if hold then
        if M.reelHeld then
            return
        end
        local mode = S.fish.reelInput
        if mode == "Auto (Space)" then
            M.reelMode = "Space"
            M.reelHeld = true
            pcall(MacroVIM.SendKeyEvent, MacroVIM, true, Enum.KeyCode.Space, false, game)
        elseif mode == "Touch" or (mode ~= "Mouse" and isMobileInput()) then
            local x, y = getSafeEmptyScreenPoint()
            M.reelMode = "Touch"
            M.reelX = x
            M.reelY = y
            M.reelHeld = true
            pcall(MacroVIM.SendTouchEvent, MacroVIM, 92, 0, x, y)
        else
            local x, y = getSafeEmptyScreenPoint()
            M.reelMode = "Mouse"
            M.reelX = x
            M.reelY = y
            M.reelHeld = true
            pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, x, y, 0, true, game, 1)
        end
    else
        if not M.reelHeld then
            return
        end
        local mode = M.reelMode
        local x, y = M.reelX, M.reelY
        M.reelHeld = false
        M.reelMode = nil
        if mode == "Space" then
            pcall(MacroVIM.SendKeyEvent, MacroVIM, false, Enum.KeyCode.Space, false, game)
        elseif mode == "Touch" then
            pcall(MacroVIM.SendTouchEvent, MacroVIM, 92, 2, x, y)
        elseif mode == "Mouse" then
            pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, x, y, 0, false, game, 1)
        end
    end
end

local function releaseAllMacroInputs()
    setCastHold(false)
    setReelHold(false)
    M.lastFishPos = nil
    M.lastBarPos = nil
    M.fishVel = 0
    M.barVel = 0
    M.castPeak = 0
end

local function findShakeButton(shakeGui)
    local safezone = shakeGui and shakeGui:FindFirstChild("safezone")
    if not safezone then
        return nil
    end
    for _, ch in ipairs(safezone:GetChildren()) do
        if ch:IsA("GuiButton") and ch.Visible and ch.Name ~= "shakeProgress" and ch.Name ~= "ripple" then
            return ch
        end
    end
    for _, desc in ipairs(safezone:GetDescendants()) do
        if desc:IsA("GuiButton") and desc.Visible and desc.Name ~= "shakeProgress" and desc.Name ~= "ripple" then
            return desc
        end
    end
    return nil
end

local function doShakeTap(shakeGui)
    if not MacroVIM or MacroUIS:GetFocusedTextBox() ~= nil then
        return
    end
    if S.fish.shakeMode == "Tap Button" then
        local btn = findShakeButton(shakeGui)
        if btn then
            local cx, cy = getButtonScreenCenter(btn)
            if isMobileInput() then
                pcall(MacroVIM.SendTouchEvent, MacroVIM, 91, 0, cx, cy)
                task.delay(0.025, function()
                    if MacroVIM then
                        pcall(MacroVIM.SendTouchEvent, MacroVIM, 91, 2, cx, cy)
                    end
                end)
            else
                pcall(MacroVIM.SendMouseMoveEvent, MacroVIM, cx, cy, game)
                pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, cx, cy, 0, true, game, 1)
                task.delay(0.025, function()
                    if MacroVIM then
                        pcall(MacroVIM.SendMouseButtonEvent, MacroVIM, cx, cy, 0, false, game, 1)
                    end
                end)
            end
            return
        end
    end
    -- Default & cross-platform fallback: Enter key (bound natively by LureShakeController)
    pcall(MacroVIM.SendKeyEvent, MacroVIM, true, Enum.KeyCode.Return, false, game)
    task.delay(0.025, function()
        if MacroVIM then
            pcall(MacroVIM.SendKeyEvent, MacroVIM, false, Enum.KeyCode.Return, false, game)
        end
    end)
end

local function getEquippedFishingRod()
    local char = LP.Character
    if not char then
        return nil
    end
    for _, ch in ipairs(char:GetChildren()) do
        if ch:IsA("Tool") and ch:FindFirstChild("values") then
            return ch
        end
    end
    return nil
end

local function getActiveReelState()
    local ar = MacroReelController and MacroReelController.ActiveReel
    if type(ar) == "table" and ar.active then
        local rodCore = ar.core and ar.core.rod
        return {
            barPos = ar.barPosition,
            barSize = ar.barSize,
            fishPos = ar.fishPosition,
            barVel = rodCore and rodCore.CurrentVelocity or nil,
        }
    end
    local pg = LP:FindFirstChild("PlayerGui")
    local reelGui = pg and pg:FindFirstChild("reel")
    if reelGui and reelGui:IsA("ScreenGui") and reelGui.Enabled then
        local bar = reelGui:FindFirstChild("bar")
        local playerbar = bar and bar:FindFirstChild("playerbar")
        local fish = bar and bar:FindFirstChild("fish")
        if playerbar and fish then
            return {
                barPos = playerbar.Position.X.Scale,
                barSize = playerbar.Size.X.Scale,
                fishPos = fish.Position.X.Scale,
                barVel = nil,
            }
        end
    end
    return nil
end

conn(MacroRunService.RenderStepped:Connect(function(dt)
    if not alive() then
        return
    end
    local cfg = S.fish
    if not cfg.autoCast and not cfg.autoShake and not cfg.autoReel then
        if M.castHeld or M.reelHeld then
            releaseAllMacroInputs()
        end
        macroSetStatus("Off")
        return
    end

    local now = os.clock()
    local pg = LP:FindFirstChild("PlayerGui")

    -- 1. Auto Reel (Highest priority)
    local reelState = getActiveReelState()
    if reelState then
        if M.castHeld then
            setCastHold(false)
        end
        M.wasReeling = true
        M.wasBusy = true

        if cfg.autoReel then
            local barPos = reelState.barPos or 0.5
            local barSize = math.clamp(reelState.barSize or 0.3, 0.05, 1)
            local fishPos = reelState.fishPos or 0.5
            local safeDt = math.clamp(dt, 1 / 240, 0.1)

            if M.lastFishPos ~= nil then
                local rawFishVel = (fishPos - M.lastFishPos) / safeDt
                M.fishVel = M.fishVel * 0.65 + math.clamp(rawFishVel, -4, 4) * 0.35
            else
                M.fishVel = 0
            end
            M.lastFishPos = fishPos

            local barVel = reelState.barVel
            if barVel == nil then
                if M.lastBarPos ~= nil then
                    local rawBarVel = (barPos - M.lastBarPos) / safeDt
                    M.barVel = M.barVel * 0.55 + math.clamp(rawBarVel, -4, 4) * 0.45
                else
                    M.barVel = 0
                end
                barVel = M.barVel
            else
                M.barVel = barVel
            end
            M.lastBarPos = barPos

            local barHalf = barSize * 0.5
            local wantHold = M.reelHeld
            if barSize >= 0.99 then
                wantHold = false
            elseif fishPos <= barHalf + 0.012 then
                wantHold = false
            elseif fishPos >= 1 - barHalf - 0.012 then
                wantHold = true
            else
                local predFish = math.clamp(fishPos + M.fishVel * cfg.fishLead, 0.03, 0.97)
                local predBar = barPos + barVel * cfg.reelLead
                local dz = cfg.reelDeadzone
                if predBar < predFish - dz then
                    wantHold = true
                elseif predBar > predFish + dz then
                    wantHold = false
                end
            end

            setReelHold(wantHold)
            macroSetStatus(wantHold and "Reeling (Hold)" or "Reeling (Coast)")
        else
            setReelHold(false)
            macroSetStatus("Reel Active (Manual)")
        end
        return
    else
        if M.wasReeling then
            M.wasReeling = false
            setReelHold(false)
            M.lastFishPos = nil
            M.lastBarPos = nil
            M.fishVel = 0
            M.barVel = 0
            local jitter = cfg.humanize and (math.random(50, 220) * 0.001) or 0
            M.nextCastAt = math.max(M.nextCastAt, now + cfg.castDelay + jitter)
        end
    end

    -- 2. Auto Shake (Tap-Tap)
    local shakeGui = pg and pg:FindFirstChild("shakeui")
    if shakeGui and shakeGui:IsA("ScreenGui") and shakeGui.Enabled then
        if M.castHeld then
            setCastHold(false)
        end
        M.wasShaking = true
        M.wasBusy = true

        if cfg.autoShake then
            macroSetStatus("Shaking (" .. tostring(cfg.shakeMode) .. ")")
            if now >= M.nextShakeAt then
                doShakeTap(shakeGui)
                local jitter = cfg.humanize and (math.random(-15, 18) * 0.001) or 0
                M.nextShakeAt = now + math.max(0.05, cfg.shakeDelay + jitter)
            end
        else
            macroSetStatus("Shake Active (Manual)")
        end
        return
    else
        if M.wasShaking then
            M.wasShaking = false
            M.nextCastAt = math.max(M.nextCastAt, now + 0.35)
        end
    end

    -- 3. Auto Cast / Auto Perfect Cast
    if not cfg.autoCast then
        if M.castHeld then
            setCastHold(false)
        end
        macroSetStatus("Waiting for Bite / Minigame")
        return
    end

    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local rod = getEquippedFishingRod()

    if not rod or not hum or not hrp or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Swimming then
        if M.castHeld then
            setCastHold(false)
        end
        macroSetStatus(rod and "Waiting (Swim/Dead)" or "Equip a Fishing Rod")
        return
    end

    if LP:GetAttribute("RodEquipInProgress") or LP:GetAttribute("BlockCast") or rod:GetAttribute("BlockCast") or workspace:GetAttribute("ClientCutsceneRunning") then
        if M.castHeld then
            setCastHold(false)
        end
        macroSetStatus("Waiting (Blocked)")
        return
    end

    local vals = rod:FindFirstChild("values")
    local castedVal = vals and vals:FindFirstChild("casted")
    local stateVal = vals and vals:FindFirstChild("state")
    local stateNum = stateVal and stateVal.Value or 0
    local isCasted = castedVal and castedVal.Value == true
    local hasBobber = rod:FindFirstChild("bobber") ~= nil

    if M.castHeld then
        -- Watch power bar on HumanoidRootPart
        local thunder = hrp:FindFirstChild("thunderpower")
        if thunder then
            setCastHold(false)
            M.nextCastAt = now + 1.2
            macroSetStatus("Cast Released (Thunder)")
            return
        end

        local powerGui = hrp:FindFirstChild("power")
        local powerBar = powerGui and powerGui:FindFirstChild("powerbar")
        local barFill = powerBar and powerBar:FindFirstChild("bar")
        if barFill then
            local scale = barFill.Size.Y.Scale
            if scale > M.castPeak then
                M.castPeak = scale
            end
            local target = cfg.perfectCast and (cfg.castPower / 100) or 0.55
            local peakedEarly = cfg.perfectCast and M.castPeak >= 0.90 and scale < (M.castPeak - 0.005)
            if scale >= target or peakedEarly or (now - M.castStartAt) > 2.6 then
                setCastHold(false)
                M.nextCastAt = now + 1.2
                macroSetStatus(("Cast Released (%.0f%%)"):format(scale * 100))
                return
            end
            macroSetStatus(("Charging Cast (%.0f%%)"):format(scale * 100))
            return
        end

        if isCasted or hasBobber or (now - M.castStartAt) > 1.2 then
            setCastHold(false)
            M.nextCastAt = now + math.max(0.4, cfg.castDelay)
            macroSetStatus("Cast Reset")
            return
        end
        macroSetStatus("Starting Cast...")
        return
    end

    if isCasted or hasBobber or stateNum >= MacroRodState.Casting then
        M.wasBusy = true
        macroSetStatus("Bobber in Water")
        return
    end

    if M.wasBusy then
        M.wasBusy = false
        local jitter = cfg.humanize and (math.random(40, 180) * 0.001) or 0
        M.nextCastAt = math.max(M.nextCastAt, now + cfg.castDelay + jitter)
    end

    if now < M.nextCastAt then
        macroSetStatus(("Recast in %.1fs"):format(math.max(0, M.nextCastAt - now)))
        return
    end

    if MacroUIS:GetFocusedTextBox() ~= nil then
        macroSetStatus("Paused (Typing)")
        return
    end

    M.castStartAt = now
    M.castPeak = 0
    setCastHold(true)
    macroSetStatus("Starting Cast...")
end))

function S.unload()
    if S.dead then
        return
    end
    S.dead = true
    releaseAllMacroInputs()
    disconnectList(S.conns)
    disconnectList(S.charConns)
    disconnectList(S.bpConns)
    resetVisual()
    for p in pairs(S.playerOverrides) do
        resetPlayerVisual(p)
    end
    for p in pairs(S.playerBobberOverrides) do
        clearBobberFromTool(findRodTool(p))
    end
    S.playerBobberOverrides = {}
    for p in pairs(S.playerAnimConns) do
        stopRodAnimHook(p)
    end
    for p in pairs(S.playerWatchConns) do
        unwatchTargetPlayer(p)
    end
    for p in pairs(S.titleLockConns) do
        clearTitleLocks(p)
    end
    for p in pairs(S.statLockConns) do
        clearStatLocks(p)
    end
    for p in pairs(S.crownEmoteConns) do
        clearCrownEmoteLocks(p)
    end
    for p in pairs(S.playerTitleOverrides) do
        restorePlayerTitle(p)
    end
    for p in pairs(S.playerGradOverrides) do
        restoreTabGradient(p)
    end
    S.playerTitleOverrides = {}
    S.playerGradOverrides = {}
    S.playerCardBgOverrides = {}
    S.activeCardBg = nil
    restorePlayerTitle(LP)
    restoreTabGradient(LP)
    restoreTitleLabel((getTabProfileWidgets()))
    task.defer(syncTabProfileTitle)
    restoreAllStatsVisual()
    resetBoatVisual()
    S.activeVessel = nil
    S.playerOverrides = {}
    if LP.Character then
        clearTagged(LP.Character, "__NSMW_VisualAccessory")
        clearTagged(LP.Character, "__NSMW_VisualHalo")
        clearTagged(LP.Character, "__NSMW_VisualLantern")
        clearTagged(LP.Character, "__NSMW_VisualFish")
        clearTagged(LP.Character, "__NSMW_VisualCompanion")
    end
    local tool = findRodTool(LP)
    if tool then
        clearBobberFromTool(tool)
        local h = tool:FindFirstChild("handle")
        if h then
            clearTagged(h, "__NSMW_RodAura")
        end
    end
    if next(S.spoofedBagRods) ~= nil or next(S.spoofedBagSkins) ~= nil or next(S.spoofedBagBobbers) ~= nil or next(S.spoofedBagHalos) ~= nil or next(S.spoofedBagLanterns) ~= nil then
        S.bagUnlockBusy = false
        setBagRodsUnlocked(false)
    else
        disconnectList(S.bagConns)
    end
    if G.NSMW_FISCH == S then
        G.NSMW_FISCH = nil
    end
end

-- UI bootstrap (NSMW standalone GUI)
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

local function resolveTargetPlayer(toast, msg)
    local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
    if not target or target == LP then
        if toast then
            toast(msg or "Select a valid target player in Rods tab")
        end
        return nil
    end
    return target
end

local function buildRodsTab(ui, toast)
    local rodsTab = ui:create_tab("Rods", "file:cosmetics", "Visuals")

    local gSwap = rodsTab:create_group("Visual Rod & Skin Unlocker", "left")
    gSwap:create_dropdown(nil, {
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
            toast("Streaming " .. tostring(S.selectedRod) .. "...")
            task.spawn(function()
                local ok, msg = applyVisual("rod", S.selectedRod)
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })

    gSwap:create_dropdown(nil, {
        title = "Select Rod Skin (" .. tostring(#skinNames) .. ")",
        options = skinNames,
        default = S.selectedSkin,
        callback = function(v)
            S.selectedSkin = v
        end,
    })
    gSwap:create_button(nil, {
        title = "Apply Skin Visual",
        button_text = "Apply Skin",
        callback = function()
            toast("Streaming " .. tostring(S.selectedSkin) .. "...")
            task.spawn(function()
                local ok, msg = applyVisual("skin", S.selectedSkin)
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })

    gSwap:create_button(nil, {
        title = "Reset to Original Rod",
        button_text = "Reset",
        callback = function()
            resetVisual()
            toast("Restored original rod")
        end,
    })

    local gOpts = rodsTab:create_group("Visual Options", "right")
    S.statusLabel = gOpts:create_label({
        title = "Active Visual",
        text = "Original (No override)",
    })
    gOpts:create_toggle({
        bind_id = "autoReapply",
        title = "Auto-Reapply on Switch / Respawn",
        default = S.cfg.autoReapply,
        callback = function(v)
            S.cfg.autoReapply = v
        end,
    })
    gOpts:create_toggle({
        bind_id = "swapBackModel",
        title = "Swap Back Model (RodBodyModel)",
        default = S.cfg.swapBackModel,
        callback = function(v)
            S.cfg.swapBackModel = v
            if not v and LP.Character then
                local rbm = LP.Character:FindFirstChild("RodBodyModel")
                if rbm then
                    clearContainerVisual(rbm)
                end
            elseif v and S.activeName then
                reapplyActive()
            end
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
            end
        end,
    })
    gOpts:create_toggle({
        bind_id = "spoofUiName",
        title = "Spoof Hotbar / UI Rod Name",
        default = S.cfg.spoofUiName,
        callback = function(v)
            S.cfg.spoofUiName = v
            if not v then
                restoreSpoofedUiName()
            elseif S.activeName then
                applySpoofedUiName(findRodTool(LP), S.activeKind, S.activeName)
            end
        end,
    })
    gOpts:create_toggle({
        bind_id = "unlockBagRods",
        title = "Spoof Equipment Bag (Rods & All)",
        description = "Visual unlock & Equip spoof for Rods, Skins, Bobbers, Halos, Lanterns",
        default = S.cfg.unlockBagRods,
        callback = function(v)
            S.cfg.unlockBagRods = v
            task.spawn(function()
                local ok, msg = setBagRodsUnlocked(v)
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })

    local function getOtherPlayerNames()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then
                list[#list + 1] = p.Name
            end
        end
        table.sort(list)
        if #list == 0 then
            list[1] = "(No other players)"
        end
        return list
    end

    local initialPlayers = getOtherPlayerNames()
    S.targetPlayerName = initialPlayers[1]

    local gOther = rodsTab:create_group("Other Player Visual", "left")
    S.playerDropdown = gOther:create_dropdown(nil, {
        title = "Target Player",
        options = initialPlayers,
        default = S.targetPlayerName,
        callback = function(v)
            S.targetPlayerName = v
        end,
    })

    local function refreshPlayerList()
        if S.playerDropdown and S.playerDropdown.set_options then
            local list = getOtherPlayerNames()
            local sel = table.find(list, S.targetPlayerName) and S.targetPlayerName or list[1]
            S.targetPlayerName = sel
            S.playerDropdown:set_options(list, sel)
        end
    end

    conn(Players.PlayerAdded:Connect(refreshPlayerList))
    conn(Players.PlayerRemoving:Connect(function(p)
        S.playerOverrides[p] = nil
        S.playerBobberOverrides[p] = nil
        S.playerTitleOverrides[p] = nil
        S.playerGradOverrides[p] = nil
        S.playerCardBgOverrides[p] = nil
        S.statSpoofedLevel[p] = nil
        S.statSpoofedCoins[p] = nil
        S.statSpoofedCrown[p] = nil
        S.crownEmoteGen[p] = nil
        stopRodAnimHook(p)
        clearTitleLocks(p)
        clearStatLocks(p)
        clearCrownEmoteLocks(p)
        unwatchTargetPlayer(p)
        task.defer(refreshPlayerList)
    end))

    gOther:create_dropdown(nil, {
        title = "Player Rod (" .. tostring(#rodNames) .. ")",
        options = rodNames,
        default = S.targetRod,
        callback = function(v)
            S.targetRod = v
        end,
    })
    gOther:create_button(nil, {
        title = "Apply Rod to Player",
        button_text = "Apply",
        callback = function()
            local target = resolveTargetPlayer(toast, "Select a valid player first")
            if not target then
                return
            end
            toast("Streaming " .. tostring(S.targetRod) .. " for " .. target.Name .. "...")
            task.spawn(function()
                local ok, appliedAny = applyVisualToPlayer(target, "rod", S.targetRod, S.cfg.copyAnims, true)
                if ok then
                    S.playerOverrides[target] = { kind = "rod", name = S.targetRod }
                    watchTargetPlayer(target)
                    toast(
                        appliedAny and ("Applied " .. S.targetRod .. " to " .. target.Name)
                            or ("Saved for " .. target.Name .. " (waiting for rod)")
                    )
                else
                    toast("Error: " .. tostring(appliedAny))
                end
            end)
        end,
    })

    gOther:create_dropdown(nil, {
        title = "Player Skin (" .. tostring(#skinNames) .. ")",
        options = skinNames,
        default = S.targetSkin,
        callback = function(v)
            S.targetSkin = v
        end,
    })
    gOther:create_button(nil, {
        title = "Apply Skin to Player",
        button_text = "Apply",
        callback = function()
            local target = resolveTargetPlayer(toast, "Select a valid player first")
            if not target then
                return
            end
            toast("Streaming " .. tostring(S.targetSkin) .. " for " .. target.Name .. "...")
            task.spawn(function()
                local ok, appliedAny = applyVisualToPlayer(target, "skin", S.targetSkin, S.cfg.copyAnims, true)
                if ok then
                    S.playerOverrides[target] = { kind = "skin", name = S.targetSkin }
                    watchTargetPlayer(target)
                    toast(
                        appliedAny and ("Applied " .. S.targetSkin .. " to " .. target.Name)
                            or ("Saved for " .. target.Name .. " (waiting for rod)")
                    )
                else
                    toast("Error: " .. tostring(appliedAny))
                end
            end)
        end,
    })

    gOther:create_button(nil, {
        title = "Reset Target Player",
        button_text = "Reset",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if target then
                S.playerOverrides[target] = nil
                S.playerBobberOverrides[target] = nil
                clearBobberFromTool(findRodTool(target))
                unwatchTargetPlayer(target)
                resetPlayerVisual(target)
                toast("Restored " .. target.Name)
            else
                toast("No target player selected")
            end
        end,
    })

end

local function buildCosmeticsTab(ui, toast)
    local cosmTab = ui:create_tab("Cosmetics", "file:cosmetics", "Visuals")

    local gBobber = cosmTab:create_group("Bobber & Rod Accessories", "left")
    gBobber:create_dropdown(nil, {
        title = "Select Bobber (" .. tostring(#bobberNames) .. ")",
        options = bobberNames,
        default = S.selectedBobber,
        callback = function(v)
            S.selectedBobber = v
        end,
    })
    gBobber:create_button(nil, {
        title = "Apply Bobber Visual",
        button_text = "Apply",
        callback = function()
            S.activeBobber = S.selectedBobber
            local t = findRodTool(LP)
            if t then
                hookBobberTool(t)
                if t:FindFirstChild("bobber") then
                    task.spawn(applyBobberToTool, t, S.activeBobber)
                end
            end
            toast("Bobber set to " .. tostring(S.activeBobber) .. " (visible on cast)")
        end,
    })
    gBobber:create_button(nil, {
        title = "Reset Bobber",
        button_text = "Reset",
        callback = function()
            S.activeBobber = nil
            clearBobberFromTool(findRodTool(LP))
            toast("Restored original bobber")
        end,
    })
    gBobber:create_button(nil, {
        title = "Apply Bobber (Target Player)",
        button_text = "Apply Target",
        callback = function()
            local target = resolveTargetPlayer(toast)
            if not target then
                return
            end
            S.playerBobberOverrides[target] = S.selectedBobber
            watchTargetPlayer(target)
            local t = findRodTool(target)
            if t and t:FindFirstChild("bobber") then
                task.spawn(applyBobberToTool, t, S.selectedBobber)
            end
            toast("Target bobber set to " .. tostring(S.selectedBobber) .. " -> " .. target.Name)
        end,
    })
    gBobber:create_button(nil, {
        title = "Reset Target Bobber",
        button_text = "Reset Target",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if target then
                S.playerBobberOverrides[target] = nil
                clearBobberFromTool(findRodTool(target))
                toast("Restored bobber for " .. target.Name)
            else
                toast("No target player selected")
            end
        end,
    })

    if #weldAccNames > 0 then
        gBobber:create_dropdown(nil, {
            title = "Rod Accessory (" .. tostring(#weldAccNames) .. ")",
            options = weldAccNames,
            default = S.selectedAccessory,
            callback = function(v)
                S.selectedAccessory = v
            end,
        })
        gBobber:create_button(nil, {
            title = "Equip Accessory (Visual)",
            button_text = "Equip",
            callback = function()
                local acc = S.selectedAccessory
                local limb = weldAccMap[acc] or "Torso"
                task.spawn(function()
                    local ok, msg = applyCharAttachment("weldAccessory", acc, "__NSMW_VisualAccessory", limb, CFrame.new(), true)
                    if ok then
                        S.activeAccessory = acc
                    end
                    toast(ok and msg or ("Error: " .. tostring(msg)))
                end)
            end,
        })
        gBobber:create_button(nil, {
            title = "Remove Accessory",
            button_text = "Remove",
            callback = function()
                S.activeAccessory = nil
                if LP.Character then
                    clearTagged(LP.Character, "__NSMW_VisualAccessory")
                end
                toast("Removed accessory")
            end,
        })
    end

    local gHalo = cosmTab:create_group("Halos & Lanterns", "right")
    gHalo:create_dropdown(nil, {
        title = "Select Halo (" .. tostring(#haloNames) .. ")",
        options = haloNames,
        default = S.selectedHalo,
        callback = function(v)
            S.selectedHalo = v
        end,
    })
    gHalo:create_button(nil, {
        title = "Equip Halo (Visual)",
        button_text = "Equip",
        callback = function()
            task.spawn(function()
                local ok, msg = applyCharAttachment("halo", S.selectedHalo, "__NSMW_VisualHalo", "Head", CFrame.new(0, 1.4, 0), false)
                if ok then
                    S.activeHalo = S.selectedHalo
                end
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gHalo:create_button(nil, {
        title = "Remove Halo",
        button_text = "Remove",
        callback = function()
            S.activeHalo = nil
            if LP.Character then
                clearTagged(LP.Character, "__NSMW_VisualHalo")
            end
            toast("Removed halo")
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
        title = "Equip Lantern (Visual)",
        button_text = "Equip",
        callback = function()
            task.spawn(function()
                local ok, msg = applyCharAttachment("lantern", S.selectedLantern, "__NSMW_VisualLantern", "HumanoidRootPart", CFrame.new(1.5, 0.8, 0.6), false)
                if ok then
                    S.activeLantern = S.selectedLantern
                end
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gHalo:create_button(nil, {
        title = "Remove Lantern",
        button_text = "Remove",
        callback = function()
            S.activeLantern = nil
            if LP.Character then
                clearTagged(LP.Character, "__NSMW_VisualLantern")
            end
            toast("Removed lantern")
        end,
    })

    local gComp = cosmTab:create_group("Companions & Vessels", "left")
    if #companionNames > 0 then
        gComp:create_dropdown(nil, {
            title = "Select Companion (" .. tostring(#companionNames) .. ")",
            options = companionNames,
            default = S.selectedCompanion,
            callback = function(v)
                S.selectedCompanion = v
            end,
        })
        gComp:create_button(nil, {
            title = "Spawn Companion (Visual)",
            button_text = "Spawn",
            callback = function()
                task.spawn(function()
                    local ok, msg = applyCompanionVisual(S.selectedCompanion)
                    if ok then
                        S.activeCompanion = S.selectedCompanion
                    end
                    toast(ok and msg or ("Error: " .. tostring(msg)))
                end)
            end,
        })
        gComp:create_button(nil, {
            title = "Remove Companion",
            button_text = "Remove",
            callback = function()
                S.activeCompanion = nil
                if LP.Character then
                    clearTagged(LP.Character, "__NSMW_VisualCompanion")
                end
                toast("Removed companion")
            end,
        })
    end
    if #vesselNames > 0 then
        gComp:create_dropdown(nil, {
            title = "Select Boat / Vessel (" .. tostring(#vesselNames) .. ")",
            options = vesselNames,
            default = S.selectedVessel,
            callback = function(v)
                S.selectedVessel = v
            end,
        })
        gComp:create_button(nil, {
            title = "Apply Boat Visual (Drivable)",
            button_text = "Apply Boat",
            callback = function()
                S.activeVessel = S.selectedVessel
                toast("Streaming " .. tostring(S.selectedVessel) .. "...")
                task.spawn(function()
                    local ok, msg = applyBoatVisual(S.selectedVessel)
                    toast(ok and msg or ("Error: " .. tostring(msg)))
                end)
            end,
        })
        gComp:create_button(nil, {
            title = "Reset Boat Visual",
            button_text = "Reset",
            callback = function()
                S.activeVessel = nil
                resetBoatVisual()
                toast("Restored original boat")
            end,
        })
    end
end

local function buildTitlesTab(ui, toast)
    if #titleNames == 0 then
        return
    end
    local titlesTab = ui:create_tab("Titles & Profile", "file:visual", "Visuals")

    local gTitle = titlesTab:create_group("Overhead Titles", "left")
    gTitle:create_dropdown(nil, {
        title = "Select Title (" .. tostring(#titleNames) .. ")",
        options = titleNames,
        default = S.selectedTitle,
        callback = function(v)
            S.selectedTitle = v
        end,
    })
    gTitle:create_button(nil, {
        title = "Apply Title (Self)",
        button_text = "Apply",
        callback = function()
            local ok, msg = applyTitleToPlayer(LP, S.selectedTitle)
            if ok then
                S.activeTitle = S.selectedTitle
            end
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gTitle:create_button(nil, {
        title = "Reset Self Title",
        button_text = "Reset",
        callback = function()
            S.activeTitle = nil
            restorePlayerTitle(LP)
            toast("Restored original title")
        end,
    })
    gTitle:create_button(nil, {
        title = "Apply Title to Target Player",
        button_text = "Apply Target",
        callback = function()
            local target = resolveTargetPlayer(toast)
            if not target then
                return
            end
            local ok, msg = applyTitleToPlayer(target, S.selectedTitle)
            if ok then
                S.playerTitleOverrides[target] = S.selectedTitle
                watchTargetPlayer(target)
            end
            toast(ok and (msg .. " -> " .. target.Name) or ("Error: " .. tostring(msg)))
        end,
    })
    gTitle:create_button(nil, {
        title = "Reset Target Title",
        button_text = "Reset Target",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if target then
                S.playerTitleOverrides[target] = nil
                restorePlayerTitle(target)
                toast("Restored title for " .. target.Name)
            else
                toast("No target player selected")
            end
        end,
    })

    local gGrad = titlesTab:create_group("Tab Name Gradient", "left")
    gGrad:create_dropdown(nil, {
        title = "Animated Gradient",
        options = tabGradNames,
        default = S.selectedGradPreset,
        callback = function(v)
            S.selectedGradPreset = v
        end,
    })
    gGrad:create_button(nil, {
        title = "Apply Tab Gradient (Self)",
        button_text = "Apply",
        callback = function()
            local ok, msg = applyTabGradient(LP, S.selectedGradPreset)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gGrad:create_button(nil, {
        title = "Reset Tab Gradient (Self)",
        button_text = "Reset",
        callback = function()
            restoreTabGradient(LP)
            toast("Restored Tab name color")
        end,
    })
    gGrad:create_button(nil, {
        title = "Apply Tab Gradient to Target",
        button_text = "Apply Target",
        callback = function()
            local target = resolveTargetPlayer(toast)
            if not target then
                return
            end
            local ok, msg = applyTabGradient(target, S.selectedGradPreset)
            if ok then
                S.playerGradOverrides[target] = S.selectedGradPreset
            end
            toast(ok and (msg .. " -> " .. target.Name) or ("Error: " .. tostring(msg)))
        end,
    })
    gGrad:create_button(nil, {
        title = "Reset Target Tab Gradient",
        button_text = "Reset Target",
        callback = function()
            local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
            if target then
                S.playerGradOverrides[target] = nil
                restoreTabGradient(target)
                toast("Restored Tab gradient for " .. target.Name)
            else
                toast("No target player selected")
            end
        end,
    })

    local function hookTabUserLbl()
        local _, tabUserLbl = getTabProfileWidgets()
        if tabUserLbl and not tabUserLbl:GetAttribute("__NSMW_HookedProfile") then
            tabUserLbl:SetAttribute("__NSMW_HookedProfile", true)
            conn(tabUserLbl:GetPropertyChangedSignal("Text"):Connect(function()
                if alive() then
                    task.defer(syncTabProfileTitle)
                end
            end))
            return true
        end
        return tabUserLbl ~= nil
    end
    if not hookTabUserLbl() then
        local pg = LP:FindFirstChild("PlayerGui")
        if pg then
            conn(pg.ChildAdded:Connect(function(ch)
                if alive() and ch.Name == "PlayerList" then
                    task.delay(0.5, hookTabUserLbl)
                end
            end))
        end
    end

    if #cardBgNames > 0 then
        local gCard = titlesTab:create_group("Tab Profile Card BG", "right")
        gCard:create_dropdown(nil, {
            title = "Card Background (" .. tostring(#cardBgNames) .. ")",
            options = cardBgNames,
            default = S.selectedCardBg,
            callback = function(v)
                S.selectedCardBg = v
            end,
        })
        gCard:create_button(nil, {
            title = "Apply Card BG (Self)",
            button_text = "Apply",
            callback = function()
                S.activeCardBg = S.selectedCardBg
                syncTabProfileTitle()
                toast("Applied Card BG: " .. tostring(S.activeCardBg))
            end,
        })
        gCard:create_button(nil, {
            title = "Reset Card BG (Self)",
            button_text = "Reset",
            callback = function()
                S.activeCardBg = nil
                syncTabProfileTitle()
                toast("Restored Card BG")
            end,
        })
        gCard:create_button(nil, {
            title = "Apply Card BG (Target)",
            button_text = "Apply Target",
            callback = function()
                local target = resolveTargetPlayer(toast)
                if not target then
                    return
                end
                S.playerCardBgOverrides[target] = S.selectedCardBg
                syncTabProfileTitle()
                toast("Applied Card BG to " .. target.Name)
            end,
        })
        gCard:create_button(nil, {
            title = "Reset Card BG (Target)",
            button_text = "Reset Target",
            callback = function()
                local target = S.targetPlayerName and Players:FindFirstChild(S.targetPlayerName)
                if target then
                    S.playerCardBgOverrides[target] = nil
                    syncTabProfileTitle()
                    toast("Restored Card BG for " .. target.Name)
                end
            end,
        })
    end
end

local function buildVfxTab(ui, toast)
    local fxTab = ui:create_tab("VFX & Fish", "file:visual", "Visuals")

    local gVfx = fxTab:create_group("Catch & Aura VFX", "left")
    gVfx:create_dropdown(nil, {
        title = "Select VFX / Aura (" .. tostring(#fxNames) .. ")",
        options = fxNames,
        default = S.selectedFx,
        callback = function(v)
            S.selectedFx = v
        end,
    })
    gVfx:create_button(nil, {
        title = "Trigger VFX Once",
        button_text = "Trigger",
        callback = function()
            local ok, msg = triggerVfxOnce(S.selectedFx)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gVfx:create_button(nil, {
        title = "Attach Aura to Rod",
        button_text = "Attach",
        callback = function()
            local ok, msg = setRodAura(S.selectedFx)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gVfx:create_button(nil, {
        title = "Clear Rod Aura",
        button_text = "Clear",
        callback = function()
            local ok, msg = setRodAura(nil)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })

    local gFish = fxTab:create_group("Hold Fish", "left")
    gFish:create_dropdown(nil, {
        title = "Select Fish (" .. tostring(#fishNames) .. ")",
        options = fishNames,
        default = S.selectedFish,
        callback = function(v)
            S.selectedFish = v
        end,
    })
    gFish:create_toggle({
        title = "Shiny Variant",
        default = S.fishShiny,
        callback = function(v)
            S.fishShiny = v
        end,
    })
    gFish:create_slider(nil, {
        title = "Fish Scale",
        minimum = 0.3,
        maximum = 4.0,
        default = S.fishScale,
        increment = 0.1,
        rounding = false,
        suffix = "x",
        callback = function(v)
            S.fishScale = v
        end,
    })
    gFish:create_button(nil, {
        title = "Hold Fish in Hand",
        button_text = "Hold",
        callback = function()
            task.spawn(function()
                local ok, msg = applyFishHold(S.selectedFish, S.fishShiny, S.fishScale)
                toast(ok and msg or ("Error: " .. tostring(msg)))
            end)
        end,
    })
    gFish:create_button(nil, {
        title = "Remove Held Fish",
        button_text = "Remove",
        callback = function()
            if LP.Character then
                clearTagged(LP.Character, "__NSMW_VisualFish")
            end
            toast("Removed held fish")
        end,
    })

    local gStats = fxTab:create_group("Visual Stats", "right")
    gStats:create_textbox(nil, {
        title = "Visual Level",
        default = S.statLevelInput,
        placeholder = "e.g. 1000",
        callback = function(v)
            S.statLevelInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply Level (Self)",
        button_text = "Apply",
        callback = function()
            local n = tonumber(S.statLevelInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyPlayerLevelVisual(LP, n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Apply Level (Target Player)",
        button_text = "Apply Target",
        callback = function()
            local n = tonumber(S.statLevelInput)
            local target = resolveTargetPlayer(nil)
            if not n or not target then
                toast("Enter a valid number & select target in Rods tab")
                return
            end
            local ok, msg = applyPlayerLevelVisual(target, n)
            if ok then
                watchTargetPlayer(target)
            end
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_textbox(nil, {
        title = "Visual C$",
        default = S.statCoinsInput,
        placeholder = "e.g. 999999999",
        callback = function(v)
            S.statCoinsInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply C$ (Self)",
        button_text = "Apply",
        callback = function()
            local n = tonumber(S.statCoinsInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyPlayerCoinsVisual(LP, n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Apply C$ (Target Player)",
        button_text = "Apply Target",
        callback = function()
            local n = tonumber(S.statCoinsInput)
            local target = resolveTargetPlayer(nil)
            if not n or not target then
                toast("Enter a valid number & select target in Rods tab")
                return
            end
            local ok, msg = applyPlayerCoinsVisual(target, n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_textbox(nil, {
        title = "Visual Catch Streak",
        default = S.statStreakInput,
        placeholder = "e.g. 9999",
        callback = function(v)
            S.statStreakInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply Catch Streak",
        button_text = "Apply",
        callback = function()
            local n = tonumber(S.statStreakInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyStreakVisual(n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_textbox(nil, {
        title = "Visual /e crown Catches",
        default = S.statCrownCatchesInput,
        placeholder = "e.g. 100000",
        callback = function(v)
            S.statCrownCatchesInput = v
        end,
    })
    gStats:create_button(nil, {
        title = "Apply /e crown (Self)",
        button_text = "Apply",
        callback = function()
            local n = tonumber(S.statCrownCatchesInput)
            if not n then
                toast("Enter a valid number")
                return
            end
            local ok, msg = applyPlayerCrownVisual(LP, n)
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Apply /e crown (Target Player)",
        button_text = "Apply Target",
        callback = function()
            local n = tonumber(S.statCrownCatchesInput)
            local target = resolveTargetPlayer(nil)
            if not n or not target then
                toast("Enter a valid number & select target in Rods tab")
                return
            end
            local ok, msg = applyPlayerCrownVisual(target, n)
            if ok then
                watchTargetPlayer(target)
            end
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Trigger /e crown Emote",
        button_text = "Play /e crown",
        callback = function()
            local ok, msg = triggerCrownEmote()
            toast(ok and msg or ("Error: " .. tostring(msg)))
        end,
    })
    gStats:create_button(nil, {
        title = "Reset All Visual Stats",
        button_text = "Reset",
        callback = function()
            restoreAllStatsVisual()
            toast("Restored Level, C$, Catch Streak, and /e crown")
        end,
    })
end

local function buildFishingTab(ui, toast)
    local fishTab = ui:create_tab("Fishing", "file:fishing", "Macro")

    local gCast = fishTab:create_group("Auto Cast (Pure Input)", "left")
    M.statusLabel = gCast:create_label("Status: Off")
    gCast:create_toggle({
        bind_id = "autoCast",
        title = "Auto Cast",
        description = "Holds & releases cast input automatically (zero remotes)",
        default = S.fish.autoCast,
        callback = function(v)
            S.fish.autoCast = v
            if not v then
                setCastHold(false)
            end
        end,
    })
    gCast:create_toggle({
        bind_id = "perfectCast",
        title = "Auto Perfect Cast",
        description = "Releases right in the Perfect Cast power zone",
        default = S.fish.perfectCast,
        callback = function(v)
            S.fish.perfectCast = v
        end,
    })
    gCast:create_dropdown(nil, {
        title = "Cast Input Mode",
        options = { "Auto (Trigger)", "Mouse", "Touch" },
        default = S.fish.castInput,
        callback = function(v)
            setCastHold(false)
            S.fish.castInput = v
        end,
    })
    gCast:create_slider(nil, {
        title = "Cast Release Power",
        minimum = 85,
        maximum = 100,
        default = S.fish.castPower,
        increment = 1,
        rounding = true,
        suffix = "%",
        callback = function(v)
            S.fish.castPower = v
        end,
    })
    gCast:create_slider(nil, {
        title = "Recast Delay",
        minimum = 0.2,
        maximum = 3.0,
        default = S.fish.castDelay,
        increment = 0.1,
        rounding = false,
        suffix = "s",
        callback = function(v)
            S.fish.castDelay = v
        end,
    })

    local gShake = fishTab:create_group("Auto Shake (Tap-Tap)", "left")
    gShake:create_toggle({
        bind_id = "autoShake",
        title = "Auto Shake",
        description = "Automatically taps Shake UI without touching remotes",
        default = S.fish.autoShake,
        callback = function(v)
            S.fish.autoShake = v
        end,
    })
    gShake:create_dropdown(nil, {
        title = "Shake Input Mode",
        options = { "Key (Enter)", "Tap Button" },
        default = S.fish.shakeMode,
        callback = function(v)
            S.fish.shakeMode = v
        end,
    })
    gShake:create_slider(nil, {
        title = "Shake Interval",
        minimum = 0.05,
        maximum = 0.35,
        default = S.fish.shakeDelay,
        increment = 0.01,
        rounding = false,
        suffix = "s",
        callback = function(v)
            S.fish.shakeDelay = v
        end,
    })

    local gReel = fishTab:create_group("Auto Reel (Slider)", "right")
    gReel:create_toggle({
        bind_id = "autoReel",
        title = "Auto Reel Slider",
        description = "Tracks fish icon using predictive input control",
        default = S.fish.autoReel,
        callback = function(v)
            S.fish.autoReel = v
            if not v then
                setReelHold(false)
            end
        end,
    })
    gReel:create_dropdown(nil, {
        title = "Reel Input Mode",
        options = { "Auto (Space)", "Mouse", "Touch" },
        default = S.fish.reelInput,
        callback = function(v)
            setReelHold(false)
            S.fish.reelInput = v
        end,
    })
    gReel:create_slider(nil, {
        title = "Bar Braking (Lead)",
        minimum = 0.05,
        maximum = 0.30,
        default = S.fish.reelLead,
        increment = 0.01,
        rounding = false,
        suffix = "s",
        callback = function(v)
            S.fish.reelLead = v
        end,
    })
    gReel:create_slider(nil, {
        title = "Fish Prediction",
        minimum = 0.00,
        maximum = 0.15,
        default = S.fish.fishLead,
        increment = 0.01,
        rounding = false,
        suffix = "s",
        callback = function(v)
            S.fish.fishLead = v
        end,
    })
    gReel:create_slider(nil, {
        title = "Reel Deadzone",
        minimum = 0.002,
        maximum = 0.050,
        default = S.fish.reelDeadzone,
        increment = 0.002,
        rounding = false,
        suffix = "",
        callback = function(v)
            S.fish.reelDeadzone = v
        end,
    })

    local gMacro = fishTab:create_group("Platform & Safety", "right")
    gMacro:create_dropdown(nil, {
        title = "Input Platform",
        options = { "Auto", "PC (Mouse)", "Mobile (Touch)" },
        default = S.fish.inputPlatform,
        callback = function(v)
            releaseAllMacroInputs()
            S.fish.inputPlatform = v
        end,
    })
    gMacro:create_toggle({
        bind_id = "macroHumanize",
        title = "Humanize Timing Jitter",
        description = "Adds small natural variance to shake & recast timing",
        default = S.fish.humanize,
        callback = function(v)
            S.fish.humanize = v
        end,
    })
    gMacro:create_button(nil, {
        title = "Emergency Release Inputs",
        button_text = "Release",
        callback = function()
            releaseAllMacroInputs()
            toast("Released all macro inputs")
        end,
    })
end

if type(guiLib) == "table" and guiLib.version == 2 and type(guiLib.syncControls) == "function" then
    elevate()
    G.NSMW_GUI = guiLib
    local ui = guiLib.new({
        title = "NSMW  ·  Fisch",
        config_path = "NSMW_UI/fisch_ui.json",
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
                ui:notify({ title = "Fisch", text = tostring(msg), duration = 2.4 })
            end)
        end
    end

    buildFishingTab(ui, toast)
    buildRodsTab(ui, toast)
    buildCosmeticsTab(ui, toast)
    buildTitlesTab(ui, toast)
    buildVfxTab(ui, toast)

    ui:create_settings({
        version = S.version,
        description = "Visual Rod & Skin Unlocker for Fisch (client-side 3D models, VFX, and animations).",
    })
end

return {
    version = S.version,
    unload = S.unload,
}
