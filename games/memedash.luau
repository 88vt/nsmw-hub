-- NSMW · MemeDash
local function elevate()
    if setthreadidentity then
        pcall(setthreadidentity, 8)
    end
end
elevate()
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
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
    return "NSMW MEMEDASH: no LocalPlayer"
end

local G = getgenv()
if G.NSMW_MEMEDASH and type(G.NSMW_MEMEDASH.teardown) == "function" then
    pcall(G.NSMW_MEMEDASH.teardown)
end

local S = {
    conns = {},
    dead = false,
    slots = { Slot1 = "", Slot2 = "", Slot3 = "", Slot4 = "" },
    title = "",
    origCosmetics = {},
    origEmotes = {},
    origTitle = nil,
    emoteSound = nil,
    emoteSoundConn = nil,
    espTags = {},
    espConn = nil,
    bhopConn = nil,
    fovConn = nil,
    farmConn = nil,
    origLighting = nil,
    origEmoteSpeed = nil,
    origFov = nil,
    lastNbAlert = 0,
    lastVoteRound = 0,
    charState = setmetatable({}, { __mode = "k" }),
    avatarDesc = nil,
    avatarLabel = "Original",
    customAccessories = {},
    accCache = {},
    cfg = {
        espNextbots = false,
        espCandy = false,
        espPlayers = false,
        nbAlert = false,
        nbAlertDist = 35,
        autoCandy = false,
        candySafeDist = 35,
        autoVote = false,
        voteMap = "Winter Outpost",
        autoBhop = false,
        bhopMode = "Hold Space",
        emoteSpeedOn = false,
        emoteSpeed = 16,
        fovOn = false,
        fovValue = 90,
        fullbright = false,
        antiAfk = true,
        headless = false,
        korblox = false,
    },
}
G.NSMW_MEMEDASH = S

local function conn(c)
    table.insert(S.conns, c)
    return c
end

local function dropConn(key)
    local c = S[key]
    if c then
        pcall(function()
            c:Disconnect()
        end)
        S[key] = nil
    end
end

local ItemIndex = require(ReplicatedStorage:WaitForChild("ItemIndex", 15))
local limbNames = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "HumanoidRootPart" }

local function getSortedNames(category)
    local out, seen = {}, {}
    local ok, list = pcall(ItemIndex.GetAll, category)
    if not ok or type(list) ~= "table" then
        return out
    end
    for _, item in ipairs(list) do
        if item and item.Name and not seen[item.Name] then
            seen[item.Name] = true
            table.insert(out, item.Name)
        end
    end
    table.sort(out)
    return out
end

local function filterNames(allNames, query, limit)
    local q = string.lower((query or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    local out = {}
    for _, name in ipairs(allNames) do
        if q == "" or string.find(string.lower(name), q, 1, true) then
            table.insert(out, name)
            if limit and #out >= limit then
                break
            end
        end
    end
    if #out == 0 then
        table.insert(out, "(no match)")
    end
    return out
end

local function syncInventoryUnlock(enable)
    local inv = LP:FindFirstChild("Inventory")
    if not inv then
        return 0
    end
    local count = 0
    for _, cat in ipairs({ "Cosmetics", "Emotes", "Titles" }) do
        local folder = inv:FindFirstChild(cat)
        if folder then
            if enable then
                for _, name in ipairs(getSortedNames(cat)) do
                    if not folder:FindFirstChild(name) then
                        local marker = Instance.new("Folder")
                        marker.Name = name
                        marker:SetAttribute("NSMW_Unlocked", true)
                        marker.Parent = folder
                    end
                    count += 1
                end
            else
                for _, child in ipairs(folder:GetChildren()) do
                    if child:GetAttribute("NSMW_Unlocked") == true then
                        child:Destroy()
                    end
                end
            end
        end
    end
    return count
end

local function getConnectionPartName(valObj)
    if not valObj then
        return nil
    end
    if valObj:IsA("ObjectValue") then
        local v = valObj.Value
        return (v and v:IsA("BasePart")) and v.Name or nil
    end
    if not valObj:IsA("ValueBase") then
        return nil
    end
    local raw = valObj.Value
    local idx = tonumber(raw)
    if idx then
        return limbNames[idx]
    end
    return (type(raw) == "string" and raw ~= "") and raw or nil
end

local function getCosmeticConnectors(model)
    local list = {}
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("Attachment") then
            local n = string.lower(d.Name):gsub("%s+", "")
            if n:match("^connector%d*$") or n:match("^connecter%d*$") then
                table.insert(list, d)
            end
        end
    end
    table.sort(list, function(a, b)
        local na = tonumber(a.Name:match("(%d+)$")) or 0
        local nb = tonumber(b.Name:match("(%d+)$")) or 0
        return (na == nb) and (a.Name < b.Name) or (na < nb)
    end)
    return list
end

local function clearCharCosmetics(char)
    if not char then
        return
    end
    for _, c in ipairs(char:GetChildren()) do
        if c:GetAttribute("NSMW_Cosmetic") == true then
            c:Destroy()
        end
    end
end

local function mountCosmetic(char, template, tagName)
    if not char or not template then
        return
    end
    local pivot = template:IsA("Model") and template:GetPivot() or CFrame.identity
    local connectors = getCosmeticConnectors(template)
    local clone = template:Clone()
    clone.Name = tagName
    clone:SetAttribute("NSMW_Cosmetic", true)
    local price = clone:FindFirstChild("Price")
    if price then
        price:Destroy()
    end
    clone.Parent = char

    local welded = 0
    for _, cAtt in ipairs(connectors) do
        local partName = getConnectionPartName(cAtt:FindFirstChild("ConnectionPart", true))
        local charPart = partName and char:FindFirstChild(partName)
        if charPart and charPart:IsA("BasePart") then
            local clonedAtt = clone:FindFirstChild(cAtt.Name, true)
            if clonedAtt and clonedAtt:IsA("Attachment") then
                local refCf = pivot * cAtt.CFrame
                for _, desc in ipairs(clonedAtt:GetDescendants()) do
                    if desc:IsA("BasePart") then
                        local rel = refCf:ToObjectSpace(desc.CFrame)
                        desc.Anchored = false
                        desc.CanCollide = false
                        desc.CanQuery = false
                        desc.CanTouch = false
                        desc.Massless = true
                        desc.CFrame = charPart.CFrame * rel
                        local w = Instance.new("WeldConstraint")
                        w.Name = "NSMW_CosmeticWeld"
                        w.Part0 = charPart
                        w.Part1 = desc
                        w.Parent = desc
                        welded += 1
                    end
                end
            end
        end
    end

    if #connectors == 0 then
        local connObj = clone:FindFirstChild("ConnectionPart")
        local partName = getConnectionPartName(connObj)
        local charPart = partName and char:FindFirstChild(partName)
        if charPart and charPart:IsA("BasePart") then
            local attach = clone:FindFirstChild("Attach", true)
            local firstPart = nil
            for _, desc in ipairs(clone:GetDescendants()) do
                if desc:IsA("BasePart") then
                    desc.Anchored = false
                    desc.CanCollide = false
                    desc.CanQuery = false
                    desc.CanTouch = false
                    desc.Massless = true
                    desc.CFrame = charPart.CFrame
                    firstPart = firstPart or desc
                end
            end
            if connObj then
                connObj:Destroy()
            end
            if attach and firstPart and firstPart:IsA("BasePart") then
                local worldCf = attach.WorldCFrame
                local att1 = Instance.new("Attachment")
                att1.Name = "NSMW_CosmeticAtt"
                att1.Parent = firstPart
                att1.WorldCFrame = worldCf
                attach:Destroy()

                local att0 = charPart:FindFirstChild("NSMW_CharAtt") or Instance.new("Attachment")
                att0.Name = "NSMW_CharAtt"
                att0.Parent = charPart

                local rc = Instance.new("RigidConstraint")
                rc.Name = "NSMW_CosmeticRigid"
                rc.Attachment0 = att0
                rc.Attachment1 = att1
                rc.Parent = clone
            end
        end
    elseif welded == 0 then
        clone:Destroy()
    end
end

local function applyCosmeticsToChar(char)
    if not char or S.dead then
        return
    end
    clearCharCosmetics(char)
    local seen = {}
    for _, slotName in ipairs({ "Slot1", "Slot2", "Slot3", "Slot4" }) do
        local name = S.slots[slotName]
        if name and name ~= "" and not seen[name] then
            seen[name] = true
            local tpl = ItemIndex.Find("Cosmetics", name)
            if tpl then
                mountCosmetic(char, tpl, "NSMW_Cosmetic_" .. slotName)
            end
        end
    end
end

local function setVisualCosmetic(slotName, itemName)
    local eqFolder = LP:FindFirstChild("EquippedCosmetics")
    local slotObj = eqFolder and eqFolder:FindFirstChild(slotName)
    if slotObj and slotObj:IsA("StringValue") then
        if S.origCosmetics[slotName] == nil then
            S.origCosmetics[slotName] = slotObj.Value
        end
        slotObj.Value = itemName or ""
    end
    S.slots[slotName] = itemName or ""
    applyCosmeticsToChar(LP.Character)
end

local function setVisualTitle(titleName)
    local eqTitle = LP:FindFirstChild("EquippedTitle")
    if eqTitle and eqTitle:IsA("StringValue") then
        if S.origTitle == nil then
            S.origTitle = eqTitle.Value
        end
        eqTitle.Value = titleName or ""
    end
    S.title = titleName or ""
end

local function normalizeSector(sector)
    local idx = tonumber(sector)
    return idx and ("Sector" .. idx) or tostring(sector)
end

local function setVisualEmote(sectorName, emoteName)
    local secKey = normalizeSector(sectorName)
    local eqFolder = LP:FindFirstChild("EquippedEmotes")
    local secObj = eqFolder and eqFolder:FindFirstChild(secKey)
    if secObj and secObj:IsA("StringValue") then
        if S.origEmotes[secKey] == nil then
            S.origEmotes[secKey] = secObj.Value
        end
        secObj.Value = emoteName or ""
    end
end

local function isFakeUnlocked(cat, name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local inv = LP:FindFirstChild("Inventory")
    local folder = inv and inv:FindFirstChild(cat)
    local item = folder and folder:FindFirstChild(name)
    return item ~= nil and item:GetAttribute("NSMW_Unlocked") == true
end

local function stopLocalEmoteSound()
    dropConn("emoteSoundConn")
    if S.emoteSound then
        pcall(function()
            S.emoteSound:Stop()
            S.emoteSound:Destroy()
        end)
        S.emoteSound = nil
    end
end

local function playLocalEmoteSound(emoteName, variantIdx)
    stopLocalEmoteSound()
    if S.dead then
        return
    end
    local emoteObj = ItemIndex.Find("Emotes", emoteName)
    if not emoteObj then
        return
    end
    local randomFolder = emoteObj:FindFirstChild("RandomSound")
    local chosen = nil
    if randomFolder then
        local byIdx = variantIdx and randomFolder:FindFirstChild(tostring(variantIdx))
        if byIdx and byIdx:IsA("Sound") then
            chosen = byIdx
        else
            local pool = {}
            for _, c in ipairs(randomFolder:GetChildren()) do
                if c:IsA("Sound") then
                    table.insert(pool, c)
                end
            end
            if #pool > 0 then
                chosen = pool[math.random(1, #pool)]
            end
        end
    else
        local s = emoteObj:FindFirstChild("EmoteSound") or emoteObj:FindFirstChildWhichIsA("Sound")
        if s and s:IsA("Sound") then
            chosen = s
        end
    end
    if not chosen then
        return
    end
    local char = LP.Character
    local parent = (char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char.PrimaryPart)) or game:GetService("SoundService")
    local snd = chosen:Clone()
    snd.Name = "NSMW_EmoteSound"
    snd.Parent = parent
    S.emoteSound = snd
    snd:Play()
    if randomFolder and not snd.Looped then
        S.emoteSoundConn = snd.Ended:Connect(function()
            if S.emoteSound == snd and not S.dead then
                playLocalEmoteSound(emoteName, nil)
            end
        end)
    end
end

local REs = ReplicatedStorage:FindFirstChild("REs")
local EquipEvent = REs and REs:FindFirstChild("EquipEvent")
local EquipCosmeticEvent = REs and REs:FindFirstChild("EquipCosmeticEvent")
local EquipTitleEvent = REs and REs:FindFirstChild("EquipTitleEvent")
local EmoteStateEvent = REs and REs:FindFirstChild("EmoteStateEvent")

if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" and type(newcclosure) == "function" then
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if not S.dead and getnamecallmethod() == "FireServer" and not checkcaller() then
            if self == EmoteStateEvent then
                local playing, emoteName, _, variantIdx = ...
                if playing == true and isFakeUnlocked("Emotes", emoteName) then
                    task.defer(playLocalEmoteSound, emoteName, variantIdx)
                    return
                elseif playing == false then
                    task.defer(stopLocalEmoteSound)
                end
            elseif self == EquipEvent then
                local action, sector, name = ...
                if action == "Equip" and isFakeUnlocked("Emotes", name) then
                    task.defer(setVisualEmote, sector, name)
                    return
                elseif action == "Unequip" then
                    local eqFolder = LP:FindFirstChild("EquippedEmotes")
                    local secObj = eqFolder and eqFolder:FindFirstChild(normalizeSector(sector))
                    if secObj and secObj:IsA("StringValue") and isFakeUnlocked("Emotes", secObj.Value) then
                        task.defer(setVisualEmote, sector, "")
                        return
                    end
                end
            elseif self == EquipCosmeticEvent then
                local action, slot, name = ...
                if action == "Equip" and isFakeUnlocked("Cosmetics", name) then
                    task.defer(setVisualCosmetic, slot, name)
                    return
                elseif action == "Unequip" and (isFakeUnlocked("Cosmetics", name) or (slot and S.slots[slot] ~= "")) then
                    task.defer(setVisualCosmetic, slot, "")
                    return
                end
            elseif self == EquipTitleEvent then
                local action, name = ...
                if action == "Equip" and isFakeUnlocked("Titles", name) then
                    task.defer(setVisualTitle, name)
                    return
                elseif action == "Unequip" and (isFakeUnlocked("Titles", name) or S.title ~= "") then
                    task.defer(setVisualTitle, "")
                    return
                end
            end
        end
        return oldNamecall(self, ...)
    end))
    S.origNamecall = oldNamecall
end

-- Gameplay helpers: ESP, Auto Bhop, Emote Speed, Fullbright, Anti-AFK
local function getRootPos()
    local ch = LP.Character
    local hrp = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso") or ch.PrimaryPart)
    return hrp and hrp.Position or nil
end

local function getAdorneePart(obj)
    if not obj or not obj.Parent then
        return nil
    end
    if obj:IsA("BasePart") then
        return obj
    end
    return obj:FindFirstChild("Head") or obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
end

local function ensureEspTag(key, adornee, text, color)
    local entry = S.espTags[key]
    if entry and entry.bb and entry.bb.Parent then
        if entry.bb.Adornee ~= adornee then
            entry.bb.Adornee = adornee
        end
        entry.lbl.Text = text
        entry.lbl.TextColor3 = color
        return
    end
    local bb = Instance.new("BillboardGui")
    bb.Name = "NSMW_ESP"
    bb.AlwaysOnTop = true
    bb.Size = UDim2.fromOffset(160, 28)
    bb.StudsOffset = Vector3.new(0, 2.5, 0)
    bb.Adornee = adornee
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.TextStrokeTransparency = 0.35
    lbl.TextColor3 = color
    lbl.Text = text
    lbl.Parent = bb
    bb.Parent = adornee
    S.espTags[key] = { bb = bb, lbl = lbl }
end

local function dropEspEntry(k)
    local entry = S.espTags[k]
    if entry then
        if entry.bb then
            pcall(function()
                entry.bb:Destroy()
            end)
        end
        S.espTags[k] = nil
    end
end

local function clearEspTags()
    for k in pairs(S.espTags) do
        dropEspEntry(k)
    end
end

local function stepEsp()
    local myPos = getRootPos()
    local activeKeys = {}

    if S.cfg.espNextbots or S.cfg.nbAlert then
        local nbFolder = workspace:FindFirstChild("Nextbots")
        if nbFolder then
            local closestName, closestDist = nil, math.huge
            for _, nb in ipairs(nbFolder:GetChildren()) do
                local part = getAdorneePart(nb)
                if part then
                    local dist = myPos and math.floor((part.Position - myPos).Magnitude + 0.5) or 0
                    if S.cfg.espNextbots then
                        local key = "nb:" .. nb:GetDebugId()
                        activeKeys[key] = true
                        local col = (dist > 0 and dist < 40) and Color3.fromRGB(255, 65, 65) or Color3.fromRGB(255, 170, 55)
                        ensureEspTag(key, part, string.format("%s [%dm]", nb.Name, dist), col)
                    end
                    if myPos and dist < closestDist then
                        closestDist = dist
                        closestName = nb.Name
                    end
                end
            end
            if S.cfg.nbAlert and closestName and closestDist <= S.cfg.nbAlertDist then
                local now = os.clock()
                if now - S.lastNbAlert >= 2.5 and S.window and S.window.notify then
                    S.lastNbAlert = now
                    pcall(S.window.notify, S.window, {
                        title = "Nextbot Nearby",
                        text = string.format("%s is %dm away!", closestName, closestDist),
                        duration = 2,
                    })
                end
            end
        end
    end

    if S.cfg.espCandy then
        for _, cane in ipairs(CollectionService:GetTagged("CandyCanePickup")) do
            if cane:IsA("BasePart") and cane:IsDescendantOf(workspace) then
                local key = "cc:" .. cane:GetDebugId()
                activeKeys[key] = true
                local dist = myPos and math.floor((cane.Position - myPos).Magnitude + 0.5) or 0
                ensureEspTag(key, cane, string.format("CandyCane [%dm]", dist), Color3.fromRGB(90, 255, 210))
            end
        end
    end

    if S.cfg.espPlayers then
        local gameFolder = workspace:FindFirstChild("Game")
        local living = gameFolder and gameFolder:FindFirstChild("livingPlayers")
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP and plr.Character then
                local part = getAdorneePart(plr.Character)
                if part then
                    local key = "pl:" .. plr.Name
                    activeKeys[key] = true
                    local dist = myPos and math.floor((part.Position - myPos).Magnitude + 0.5) or 0
                    local isAlive = living and living:FindFirstChild(plr.Name) ~= nil
                    local col = isAlive and Color3.fromRGB(110, 255, 130) or Color3.fromRGB(200, 200, 120)
                    ensureEspTag(key, part, string.format("%s [%dm]", plr.DisplayName, dist), col)
                end
            end
        end
    end

    for k in pairs(S.espTags) do
        if not activeKeys[k] then
            dropEspEntry(k)
        end
    end
end

local function syncEspLoop()
    local anyOn = S.cfg.espNextbots or S.cfg.espCandy or S.cfg.espPlayers or S.cfg.nbAlert
    if anyOn and not S.espConn then
        local last = 0
        S.espConn = RunService.Heartbeat:Connect(function()
            if S.dead then
                return
            end
            local now = os.clock()
            if now - last >= 0.1 then
                last = now
                stepEsp()
            end
        end)
    elseif not anyOn and S.espConn then
        dropConn("espConn")
        clearEspTags()
    end
end

local function applyEmoteSpeed(char)
    if not char then
        return
    end
    local vals = char:FindFirstChild("Values")
    local es = vals and vals:FindFirstChild("EmoteSpeed")
    if es and es:IsA("NumberValue") then
        if S.cfg.emoteSpeedOn then
            if S.origEmoteSpeed == nil then
                S.origEmoteSpeed = es.Value
            end
            es.Value = S.cfg.emoteSpeed
        elseif S.origEmoteSpeed ~= nil then
            es.Value = S.origEmoteSpeed
            S.origEmoteSpeed = nil
        end
    end
end

local function syncBhop()
    if S.cfg.autoBhop and not S.bhopConn then
        local lastReq = 0
        S.bhopConn = RunService.Heartbeat:Connect(function()
            if S.dead or not S.cfg.autoBhop then
                return
            end
            if UserInputService:GetFocusedTextBox() then
                return
            end
            local wantJump = (S.cfg.bhopMode == "Always" and not LP:GetAttribute("InMenu")) or UserInputService:IsKeyDown(Enum.KeyCode.Space)
            if wantJump then
                local ch = LP.Character
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local now = os.clock()
                    local grounded = hum.FloorMaterial ~= Enum.Material.Air
                    if grounded or (now - lastReq >= 0.06) then
                        lastReq = now
                        if type(firesignal) == "function" then
                            pcall(firesignal, UserInputService.JumpRequest)
                        end
                        if grounded then
                            hum.Jump = true
                        end
                    end
                end
            end
        end)
    elseif not S.cfg.autoBhop and S.bhopConn then
        dropConn("bhopConn")
    end
end

local function syncFov()
    local cam = workspace.CurrentCamera
    if S.cfg.fovOn then
        if S.origFov == nil and cam then
            S.origFov = cam.FieldOfView
        end
        if cam then
            cam.FieldOfView = S.cfg.fovValue
        end
        if not S.fovConn then
            S.fovConn = RunService.RenderStepped:Connect(function()
                if S.dead or not S.cfg.fovOn then
                    return
                end
                local c = workspace.CurrentCamera
                if c and c.FieldOfView ~= S.cfg.fovValue then
                    c.FieldOfView = S.cfg.fovValue
                end
            end)
        end
    else
        dropConn("fovConn")
        if S.origFov ~= nil and cam then
            cam.FieldOfView = S.origFov
            S.origFov = nil
        end
    end
end

local function isPosSafeFromNextbots(pos, safeDist)
    local nbFolder = workspace:FindFirstChild("Nextbots")
    if not nbFolder then
        return true
    end
    for _, nb in ipairs(nbFolder:GetChildren()) do
        local p = getAdorneePart(nb)
        if p and (p.Position - pos).Magnitude <= safeDist then
            return false
        end
    end
    return true
end

local function stepFarmAndVote()
    if S.cfg.autoCandy and not LP:GetAttribute("InMenu") then
        local ch = LP.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        if hrp and isPosSafeFromNextbots(hrp.Position, S.cfg.candySafeDist) then
            local best, bestDist = nil, math.huge
            for _, cane in ipairs(CollectionService:GetTagged("CandyCanePickup")) do
                if cane:IsA("BasePart") and cane:IsDescendantOf(workspace) and isPosSafeFromNextbots(cane.Position, S.cfg.candySafeDist) then
                    local d = (cane.Position - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist = d
                        best = cane
                    end
                end
            end
            if best then
                if type(firetouchinterest) == "function" then
                    pcall(firetouchinterest, hrp, best, 0)
                    pcall(firetouchinterest, hrp, best, 1)
                else
                    hrp.CFrame = best.CFrame + Vector3.new(0, 2, 0)
                end
            end
        end
    end

    if S.cfg.autoVote and (os.clock() - S.lastVoteRound >= 5) then
        local pg = LP:FindFirstChild("PlayerGui")
        local gs = pg and pg:FindFirstChild("GameStatus")
        local voteRemote = ReplicatedStorage:FindFirstChild("Vote")
        if gs and voteRemote then
            for _, d in ipairs(gs:GetDescendants()) do
                if d:IsA("TextLabel") and d.Visible and string.lower(d.Text) == string.lower(S.cfg.voteMap) then
                    local parent = d.Parent
                    local idx = parent and (parent:GetAttribute("Index") or tonumber(parent.Name:match("%d+")))
                    if idx then
                        S.lastVoteRound = os.clock()
                        pcall(function()
                            voteRemote:FireServer(idx)
                        end)
                        break
                    end
                end
            end
        end
    end
end

local function syncFarmLoop()
    local anyOn = S.cfg.autoCandy or S.cfg.autoVote
    if anyOn and not S.farmConn then
        local last = 0
        S.farmConn = RunService.Heartbeat:Connect(function()
            if S.dead then
                return
            end
            local now = os.clock()
            if now - last >= 0.25 then
                last = now
                stepFarmAndVote()
            end
        end)
    elseif not anyOn and S.farmConn then
        dropConn("farmConn")
    end
end

local larpPresetFile = "nsmw_memedash_larp.json"

local function saveLarpPreset()
    if type(writefile) ~= "function" then
        return false, "writefile unavailable"
    end
    local eqEm = LP:FindFirstChild("EquippedEmotes")
    local sectors = {}
    if eqEm then
        for i = 1, 10 do
            local obj = eqEm:FindFirstChild("Sector" .. i)
            if obj and obj:IsA("StringValue") and obj.Value ~= "" then
                sectors["Sector" .. i] = obj.Value
            end
        end
    end
    local accIds = {}
    for _, e in ipairs(S.customAccessories) do
        table.insert(accIds, { id = e.id, label = e.label })
    end
    local data = {
        avatar = (S.avatarDesc and S.avatarLabel ~= "Original") and S.avatarLabel or "",
        headless = S.cfg.headless,
        korblox = S.cfg.korblox,
        slots = S.slots,
        title = S.title,
        sectors = sectors,
        customAccessories = accIds,
    }
    local ok, err = pcall(writefile, larpPresetFile, HttpService:JSONEncode(data))
    return ok, ok and "Preset saved" or tostring(err)
end

local function loadLarpPreset()
    if type(isfile) ~= "function" or type(readfile) ~= "function" or not isfile(larpPresetFile) then
        return false, "No saved preset"
    end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(larpPresetFile))
    end)
    if not ok or type(data) ~= "table" then
        return false, "Invalid preset"
    end
    if type(data.headless) == "boolean" then
        S.cfg.headless = data.headless
    end
    if type(data.korblox) == "boolean" then
        S.cfg.korblox = data.korblox
    end
    if type(data.avatar) == "string" and data.avatar ~= "" then
        task.spawn(copyAvatarByUsername, data.avatar)
    else
        for _, target in ipairs(getAvatarTargets()) do
            applyHeadlessKorblox(target)
        end
    end
    if type(data.customAccessories) == "table" then
        table.clear(S.customAccessories)
        for _, e in ipairs(data.customAccessories) do
            if type(e) == "table" and e.id then
                table.insert(S.customAccessories, { id = e.id, label = e.label or tostring(e.id) })
            end
        end
        task.spawn(applyAllCustomAccessories)
    end
    if type(data.slots) == "table" then
        for _, slotName in ipairs({ "Slot1", "Slot2", "Slot3", "Slot4" }) do
            if type(data.slots[slotName]) == "string" and data.slots[slotName] ~= "" then
                setVisualCosmetic(slotName, data.slots[slotName])
            end
        end
    end
    if type(data.title) == "string" and data.title ~= "" then
        setVisualTitle(data.title)
    end
    if type(data.sectors) == "table" then
        for sec, em in pairs(data.sectors) do
            if type(em) == "string" and em ~= "" then
                setVisualEmote(sec, em)
            end
        end
    end
    return true, "Preset loaded"
end

local function setFullbright(on)
    if on then
        if not S.origLighting then
            S.origLighting = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd,
                GlobalShadows = Lighting.GlobalShadows,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
            }
        end
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
        Lighting.Ambient = Color3.fromRGB(180, 180, 180)
        Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
    elseif S.origLighting then
        for prop, val in pairs(S.origLighting) do
            pcall(function()
                Lighting[prop] = val
            end)
        end
        S.origLighting = nil
    end
end

conn(LP.Idled:Connect(function()
    if not S.dead and S.cfg.antiAfk then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

-- Avatar Larping (Copy Avatar, Headless, Korblox)
local avatarClasses = {
    Accessory = true,
    Shirt = true,
    Pants = true,
    ShirtGraphic = true,
    BodyColors = true,
    CharacterMesh = true,
}

local function getAvatarTargets()
    local list = {}
    if LP.Character then
        table.insert(list, LP.Character)
    end
    local dummy = workspace:FindFirstChild("ShowcaseWorldDummy")
    if dummy and dummy:IsA("Model") then
        table.insert(list, dummy)
    end
    return list
end

local function getCharState(char)
    local st = S.charState[char]
    if not st then
        st = {}
        S.charState[char] = st
    end
    return st
end

local function applyHeadlessKorblox(char)
    if not char then
        return
    end
    local st = getCharState(char)
    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        local face = head:FindFirstChild("face")
        if S.cfg.headless then
            if st.origHeadTrans == nil then
                st.origHeadTrans = head.Transparency
            end
            head.Transparency = 1
            if face and face:IsA("Decal") then
                if st.origFaceTrans == nil then
                    st.origFaceTrans = face.Transparency
                end
                face.Transparency = 1
            end
        else
            if st.origHeadTrans ~= nil then
                head.Transparency = st.origHeadTrans
                st.origHeadTrans = nil
            end
            if face and face:IsA("Decal") and st.origFaceTrans ~= nil then
                face.Transparency = st.origFaceTrans
                st.origFaceTrans = nil
            end
        end
    end

    for _, c in ipairs(char:GetChildren()) do
        if c:GetAttribute("NSMW_Korblox") == true then
            c:Destroy()
        end
    end
    if S.cfg.korblox then
        for _, c in ipairs(char:GetChildren()) do
            if c:IsA("CharacterMesh") and c.BodyPart == Enum.BodyPart.RightLeg then
                c:SetAttribute("NSMW_HiddenLeg", true)
                c.Parent = nil
                st.hiddenLegMeshes = st.hiddenLegMeshes or {}
                table.insert(st.hiddenLegMeshes, c)
            end
        end
        local cm = Instance.new("CharacterMesh")
        cm.Name = "NSMW_KorbloxLeg"
        cm.BodyPart = Enum.BodyPart.RightLeg
        cm.MeshId = 101851696
        cm.OverlayTextureId = 101851254
        cm:SetAttribute("NSMW_Korblox", true)
        cm.Parent = char
    elseif st.hiddenLegMeshes then
        for _, c in ipairs(st.hiddenLegMeshes) do
            if c and c:GetAttribute("NSMW_HiddenLeg") then
                c:SetAttribute("NSMW_HiddenLeg", nil)
                pcall(function()
                    c.Parent = char
                end)
            end
        end
        st.hiddenLegMeshes = nil
    end
end

local function weldAccessory(acc, char)
    local handle = acc and acc:FindFirstChild("Handle")
    if not handle or not handle:IsA("BasePart") then
        return false
    end
    for _, old in ipairs(handle:GetChildren()) do
        if old:IsA("Weld") or old:IsA("WeldConstraint") then
            old:Destroy()
        end
    end
    local accAtt = handle:FindFirstChildOfClass("Attachment")
    local charAtt = accAtt and char:FindFirstChild(accAtt.Name, true)
    if not charAtt then
        local head = char:FindFirstChild("Head")
        charAtt = head and (head:FindFirstChild("HatAttachment") or head:FindFirstChildOfClass("Attachment"))
    end
    local charPart = (charAtt and charAtt.Parent and charAtt.Parent:IsA("BasePart")) and charAtt.Parent or char:FindFirstChild("Head")
    if not charPart or not charPart:IsA("BasePart") then
        return false
    end
    handle.Anchored = false
    handle.CanCollide = false
    handle.CanQuery = false
    handle.CanTouch = false
    handle.Massless = true
    if accAtt and charAtt then
        handle.CFrame = charPart.CFrame * charAtt.CFrame * accAtt.CFrame:Inverse()
        local w = Instance.new("Weld")
        w.Name = "AccessoryWeld"
        w.Part0 = handle
        w.Part1 = charPart
        w.C0 = accAtt.CFrame
        w.C1 = charAtt.CFrame
        w.Parent = handle
    else
        handle.CFrame = charPart.CFrame
        local w = Instance.new("WeldConstraint")
        w.Name = "AccessoryWeld"
        w.Part0 = charPart
        w.Part1 = handle
        w.Parent = handle
    end
    acc.Parent = char
    return true
end

local function restoreAvatar(char)
    if not char then
        return
    end
    local st = S.charState[char]
    for _, c in ipairs(char:GetChildren()) do
        if c:GetAttribute("NSMW_AvatarCopy") == true then
            c:Destroy()
        end
    end
    local head = char:FindFirstChild("Head")
    local face = head and head:FindFirstChild("face")
    if st and face and face:IsA("Decal") and st.origFaceTex ~= nil then
        face.Texture = st.origFaceTex
        st.origFaceTex = nil
    end
    if st and st.stashedAvatar then
        for _, c in ipairs(st.stashedAvatar) do
            if c then
                pcall(function()
                    if c:IsA("Accessory") then
                        weldAccessory(c, char)
                    else
                        c.Parent = char
                    end
                end)
            end
        end
        st.stashedAvatar = nil
    end
    applyHeadlessKorblox(char)
end

local function applyAvatarDescToChar(char)
    if not char or not S.avatarDesc or S.dead then
        return
    end
    local ok, model = pcall(function()
        return Players:CreateHumanoidModelFromDescriptionAsync(S.avatarDesc, Enum.HumanoidRigType.R6)
    end)
    if not ok or not model then
        return
    end

    local st = getCharState(char)
    if not st.stashedAvatar then
        st.stashedAvatar = {}
        for _, c in ipairs(char:GetChildren()) do
            if avatarClasses[c.ClassName] and c:GetAttribute("NSMW_AvatarCopy") ~= true and c:GetAttribute("NSMW_Korblox") ~= true then
                table.insert(st.stashedAvatar, c)
                c.Parent = nil
            end
        end
    else
        for _, c in ipairs(char:GetChildren()) do
            if c:GetAttribute("NSMW_AvatarCopy") == true then
                c:Destroy()
            end
        end
    end

    for _, c in ipairs(model:GetChildren()) do
        if avatarClasses[c.ClassName] then
            local clone = c:Clone()
            clone:SetAttribute("NSMW_AvatarCopy", true)
            if clone:IsA("Accessory") then
                weldAccessory(clone, char)
            else
                clone.Parent = char
            end
        end
    end

    local myHead = char:FindFirstChild("Head")
    local myFace = myHead and myHead:FindFirstChild("face")
    local tgtHead = model:FindFirstChild("Head")
    local tgtFace = tgtHead and tgtHead:FindFirstChild("face")
    if myFace and myFace:IsA("Decal") then
        if st.origFaceTex == nil then
            st.origFaceTex = myFace.Texture
        end
        myFace.Texture = (tgtFace and tgtFace:IsA("Decal")) and tgtFace.Texture or ""
    end

    model:Destroy()
    applyHeadlessKorblox(char)
end

local function applyAvatarAll()
    for _, target in ipairs(getAvatarTargets()) do
        if S.avatarDesc then
            applyAvatarDescToChar(target)
        else
            applyHeadlessKorblox(target)
        end
    end
end

local function copyAvatarByUsername(username)
    elevate()
    local clean = (username or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if clean == "" then
        return false, "Empty username"
    end
    local okId, uid = pcall(Players.GetUserIdFromNameAsync, Players, clean)
    if not okId or type(uid) ~= "number" then
        return false, "User not found"
    end
    local okDesc, desc = pcall(Players.GetHumanoidDescriptionFromUserIdAsync, Players, uid)
    if not okDesc or not desc then
        return false, "Failed to load avatar"
    end
    S.avatarDesc = desc
    S.avatarLabel = clean
    applyAvatarAll()
    return true, "Copied: " .. clean
end

local accessoryTemplates = {
    ["8-Bit Royal Crown"] = 10159600649,
    ["Frozen Horns"] = 74891470,
    ["Fiery Horns"] = 215718515,
    ["Poisoned Horns (Toxic)"] = 1744060292,
}

local function loadAccessoryTemplate(assetId)
    elevate()
    local id = tonumber(assetId)
    if not id then
        return nil
    end
    if S.accCache[id] then
        return S.accCache[id]
    end
    local ok, objs = pcall(function()
        return game:GetObjects("rbxassetid://" .. tostring(id))
    end)
    if not ok or type(objs) ~= "table" then
        return nil
    end
    local found = nil
    for _, o in ipairs(objs) do
        if not found and o:IsA("Accessory") then
            found = o
        else
            pcall(function()
                o:Destroy()
            end)
        end
    end
    if found then
        S.accCache[id] = found
    end
    return found
end

local function applyCustomAccessories(char)
    if not char then
        return
    end
    for _, c in ipairs(char:GetChildren()) do
        if c:GetAttribute("NSMW_CustomAcc") == true then
            c:Destroy()
        end
    end
    if S.dead then
        return
    end
    for _, entry in ipairs(S.customAccessories) do
        local tpl = loadAccessoryTemplate(entry.id)
        if tpl then
            local clone = tpl:Clone()
            clone:SetAttribute("NSMW_CustomAcc", true)
            weldAccessory(clone, char)
        end
    end
end

local function applyAllCustomAccessories()
    for _, target in ipairs(getAvatarTargets()) do
        applyCustomAccessories(target)
    end
end

local function addCustomAccessory(assetId, label)
    local id = tonumber(tostring(assetId):match("%d+"))
    if not id then
        return false, "Invalid Asset ID"
    end
    for _, entry in ipairs(S.customAccessories) do
        if entry.id == id then
            return false, "Already equipped"
        end
    end
    local tpl = loadAccessoryTemplate(id)
    if not tpl then
        return false, "Asset is not an Accessory"
    end
    table.insert(S.customAccessories, { id = id, label = label or tpl.Name })
    applyAllCustomAccessories()
    return true, string.format("%d active", #S.customAccessories)
end

local function clearCustomAccessories()
    table.clear(S.customAccessories)
    applyAllCustomAccessories()
end

local function syncAvatarOn(char)
    if S.avatarDesc then
        applyAvatarDescToChar(char)
    elseif S.cfg.headless or S.cfg.korblox then
        applyHeadlessKorblox(char)
    end
    applyCustomAccessories(char)
end

conn(workspace.ChildAdded:Connect(function(child)
    if child.Name == "ShowcaseWorldDummy" and child:IsA("Model") and not S.dead then
        task.spawn(function()
            task.wait(0.3)
            if not S.dead and child.Parent then
                syncAvatarOn(child)
            end
        end)
    end
end))

conn(LP.CharacterAdded:Connect(function(char)
    task.spawn(function()
        local hrp = char:WaitForChild("HumanoidRootPart", 10)
        if hrp and not S.dead then
            task.wait(0.25)
            syncAvatarOn(char)
            applyCosmeticsToChar(char)
            applyEmoteSpeed(char)
        end
    end)
end))

-- Load NSMW UI Library
local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local ok, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/e4a5a30ba35da2ce5095ed1b4df79ff75255c87a/ui/lib.luau")
    end)
    if ok and type(body) == "string" then
        local chunk = loadstring(body)
        if chunk then
            local ok2, lib = pcall(chunk)
            if ok2 and type(lib) == "table" then
                guiLib = lib
            end
        end
    end
end

local function teardown()
    if S.dead then
        return
    end
    S.dead = true
    if S.origNamecall and type(hookmetamethod) == "function" then
        pcall(hookmetamethod, game, "__namecall", S.origNamecall)
        S.origNamecall = nil
    end
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(S.conns)
    dropConn("espConn")
    dropConn("bhopConn")
    dropConn("fovConn")
    dropConn("farmConn")
    if S.origFov ~= nil and workspace.CurrentCamera then
        workspace.CurrentCamera.FieldOfView = S.origFov
        S.origFov = nil
    end
    clearEspTags()
    if S.origLighting then
        setFullbright(false)
    end
    if S.origEmoteSpeed ~= nil then
        S.cfg.emoteSpeedOn = false
        applyEmoteSpeed(LP.Character)
    end
    S.cfg.headless = false
    S.cfg.korblox = false
    S.avatarDesc = nil
    clearCustomAccessories()
    for _, o in pairs(S.accCache) do
        pcall(function()
            o:Destroy()
        end)
    end
    table.clear(S.accCache)
    for _, target in ipairs(getAvatarTargets()) do
        restoreAvatar(target)
    end
    table.clear(S.charState)
    stopLocalEmoteSound()
    clearCharCosmetics(LP.Character)
    syncInventoryUnlock(false)

    local eqCos = LP:FindFirstChild("EquippedCosmetics")
    if eqCos then
        for slotName, origVal in pairs(S.origCosmetics) do
            local obj = eqCos:FindFirstChild(slotName)
            if obj and obj:IsA("StringValue") then
                obj.Value = origVal
            end
        end
    end
    local eqEm = LP:FindFirstChild("EquippedEmotes")
    if eqEm then
        for secName, origVal in pairs(S.origEmotes) do
            local obj = eqEm:FindFirstChild(secName)
            if obj and obj:IsA("StringValue") then
                obj.Value = origVal
            end
        end
    end
    if S.origTitle ~= nil then
        local eqTitle = LP:FindFirstChild("EquippedTitle")
        if eqTitle and eqTitle:IsA("StringValue") then
            eqTitle.Value = S.origTitle
        end
    end
    if S.window and S.window.unload then
        local w = S.window
        S.window = nil
        pcall(w.unload, w)
    end
end
S.teardown = teardown

if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    syncInventoryUnlock(true)
    warn("[nsmw/memedash] ui/lib.luau unavailable - unlocked inventory headless.")
    return S
end
elevate()
G.NSMW_GUI = guiLib

local ui = guiLib.new({
    title = "NSMW  ·  MemeDash",
    config_path = "nsmw_memedash_ui",
    on_unload = teardown,
})
S.window = ui

local allCosmetics = getSortedNames("Cosmetics")
local allEmotes = getSortedNames("Emotes")
local allTitles = getSortedNames("Titles")

elevate()
local function buildVisualsTab(window, allCosmetics, allEmotes, allTitles)
    local vTab = window:create_tab("Visuals", "file:visuals", "VISUALS")

local gUnlock = vTab:create_group("Unlock All (Client)", "left")
local statusLbl = gUnlock:create_label({
    title = "Catalog",
    text = string.format("%d cosmetics · %d emotes · %d titles", #allCosmetics, #allEmotes, #allTitles),
})
gUnlock:create_toggle({
    title = "Unlock All Visuals (Inventory & Shop)",
    default = true,
    callback = function(v)
        local n = syncInventoryUnlock(v)
        statusLbl:set_text(v and ("Unlocked " .. n .. " items (client-side)") or "Visual unlock disabled")
    end,
})
gUnlock:create_button({
    title = "Re-sync Inventory Unlock",
    button_text = "Sync",
    callback = function()
        local n = syncInventoryUnlock(true)
        statusLbl:set_text("Synced " .. n .. " items")
    end,
})
gUnlock:create_label("Client-side visual unlock (hanya terlihat di layar kamu). Emotes bisa langsung dipakai dari Emote Wheel setelah di-equip ke Sector.")

local gCos = vTab:create_group("Cosmetics (Visual)", "right")
local targetSlot = "Slot1"
local cosMatches = filterNames(allCosmetics, "", 40)
local pickedCos = cosMatches[1] or ""
local cosDrop

gCos:create_dropdown({
    title = "Target Slot",
    options = { "Slot1", "Slot2", "Slot3", "Slot4" },
    default = "Slot1",
    callback = function(v)
        targetSlot = v
    end,
})
gCos:create_textbox({
    title = "Search Cosmetic",
    placeholder = "Cape, Rift, Halo...",
    default = "",
    callback = function(q)
        cosMatches = filterNames(allCosmetics, q, 40)
        pickedCos = cosMatches[1] or ""
        if cosDrop and cosDrop.set_options then
            cosDrop:set_options(cosMatches, pickedCos)
        end
    end,
})
cosDrop = gCos:create_dropdown({
    title = "Cosmetic",
    options = cosMatches,
    default = pickedCos,
    callback = function(v)
        pickedCos = v
    end,
})
gCos:create_button({
    title = "Equip Cosmetic to Slot",
    button_text = "Equip",
    callback = function()
        if pickedCos ~= "" and pickedCos ~= "(no match)" then
            setVisualCosmetic(targetSlot, pickedCos)
        end
    end,
})
gCos:create_button({
    title = "Clear Selected Slot",
    button_text = "Clear Slot",
    callback = function()
        setVisualCosmetic(targetSlot, "")
    end,
})
gCos:create_button({
    title = "Clear All Cosmetics",
    button_text = "Clear All",
    callback = function()
        for _, s in ipairs({ "Slot1", "Slot2", "Slot3", "Slot4" }) do
            setVisualCosmetic(s, "")
        end
    end,
})

local gTE = vTab:create_group("Titles & Emotes", "left")
local titleMatches = filterNames(allTitles, "", 40)
local pickedTitle = titleMatches[1] or ""
local titleDrop

gTE:create_textbox({
    title = "Search Title",
    placeholder = "Candy, Spooky...",
    default = "",
    callback = function(q)
        titleMatches = filterNames(allTitles, q, 40)
        pickedTitle = titleMatches[1] or ""
        if titleDrop and titleDrop.set_options then
            titleDrop:set_options(titleMatches, pickedTitle)
        end
    end,
})
titleDrop = gTE:create_dropdown({
    title = "Title",
    options = titleMatches,
    default = pickedTitle,
    callback = function(v)
        pickedTitle = v
    end,
})
gTE:create_button({
    title = "Equip Title (Visual)",
    button_text = "Equip Title",
    callback = function()
        if pickedTitle ~= "" and pickedTitle ~= "(no match)" then
            setVisualTitle(pickedTitle)
        end
    end,
})
gTE:create_button({
    title = "Clear Title",
    button_text = "Clear Title",
    callback = function()
        setVisualTitle("")
    end,
})

local targetSector = "Sector1"
local emoteMatches = filterNames(allEmotes, "", 40)
local pickedEmote = emoteMatches[1] or ""
local emoteDrop

gTE:create_dropdown({
    title = "Emote Wheel Sector",
    options = { "Sector1", "Sector2", "Sector3", "Sector4", "Sector5", "Sector6", "Sector7", "Sector8", "Sector9", "Sector10" },
    default = "Sector1",
    callback = function(v)
        targetSector = v
    end,
})
gTE:create_textbox({
    title = "Search Emote",
    placeholder = "TakeTheL, Dance...",
    default = "",
    callback = function(q)
        emoteMatches = filterNames(allEmotes, q, 40)
        pickedEmote = emoteMatches[1] or ""
        if emoteDrop and emoteDrop.set_options then
            emoteDrop:set_options(emoteMatches, pickedEmote)
        end
    end,
})
emoteDrop = gTE:create_dropdown({
    title = "Emote",
    options = emoteMatches,
    default = pickedEmote,
    callback = function(v)
        pickedEmote = v
    end,
})
gTE:create_button({
    title = "Equip Emote to Sector",
    button_text = "Equip Emote",
    callback = function()
        if pickedEmote ~= "" and pickedEmote ~= "(no match)" then
            setVisualEmote(targetSector, pickedEmote)
        end
    end,
})
end

local function buildGameplayTab(window)
    local gTab = window:create_tab("ESP & Utility", "file:visuals", "GAMEPLAY")
    local gEsp = gTab:create_group("ESP", "left")
    gEsp:create_toggle({
        title = "Nextbot ESP",
        default = S.cfg.espNextbots,
        callback = function(v)
            S.cfg.espNextbots = v
            syncEspLoop()
        end,
    })
    gEsp:create_toggle({
        title = "CandyCane ESP",
        default = S.cfg.espCandy,
        callback = function(v)
            S.cfg.espCandy = v
            syncEspLoop()
        end,
    })
    gEsp:create_toggle({
        title = "Player ESP",
        default = S.cfg.espPlayers,
        callback = function(v)
            S.cfg.espPlayers = v
            syncEspLoop()
        end,
    })
    gEsp:create_toggle({
        title = "Nextbot Proximity Alert",
        default = S.cfg.nbAlert,
        callback = function(v)
            S.cfg.nbAlert = v
            syncEspLoop()
        end,
    })
    gEsp:create_slider({
        title = "Alert Distance (m)",
        min = 15,
        max = 80,
        default = S.cfg.nbAlertDist,
        rounding = 0,
        callback = function(v)
            S.cfg.nbAlertDist = v
        end,
    })
    gEsp:create_toggle({
        title = "Auto Collect CandyCane (Safe)",
        default = S.cfg.autoCandy,
        callback = function(v)
            S.cfg.autoCandy = v
            syncFarmLoop()
        end,
    })
    gEsp:create_slider({
        title = "CandyCane Safe Radius (m)",
        min = 15,
        max = 80,
        default = S.cfg.candySafeDist,
        rounding = 0,
        callback = function(v)
            S.cfg.candySafeDist = v
        end,
    })
    gEsp:create_toggle({
        title = "Auto Vote Map",
        default = S.cfg.autoVote,
        callback = function(v)
            S.cfg.autoVote = v
            syncFarmLoop()
        end,
    })
    gEsp:create_dropdown({
        title = "Preferred Map",
        options = { "Winter Outpost", "Baseplate", "Grid", "Madness", "Picnic", "Playground", "Skate Park", "Wreckage" },
        default = S.cfg.voteMap,
        callback = function(v)
            S.cfg.voteMap = v
        end,
    })

    local gMove = gTab:create_group("Movement & Utility", "right")
    gMove:create_toggle({
        title = "Auto Bhop",
        default = S.cfg.autoBhop,
        callback = function(v)
            S.cfg.autoBhop = v
            syncBhop()
        end,
    })
    gMove:create_dropdown({
        title = "Bhop Mode",
        options = { "Hold Space", "Always" },
        default = S.cfg.bhopMode,
        callback = function(v)
            S.cfg.bhopMode = v
        end,
    })
    gMove:create_toggle({
        title = "Emote Speed Override",
        default = S.cfg.emoteSpeedOn,
        callback = function(v)
            S.cfg.emoteSpeedOn = v
            applyEmoteSpeed(LP.Character)
        end,
    })
    gMove:create_slider({
        title = "Emote Speed",
        min = 5,
        max = 60,
        default = S.cfg.emoteSpeed,
        rounding = 0,
        callback = function(v)
            S.cfg.emoteSpeed = v
            if S.cfg.emoteSpeedOn then
                applyEmoteSpeed(LP.Character)
            end
        end,
    })
    gMove:create_toggle({
        title = "Custom Camera FOV",
        default = S.cfg.fovOn,
        callback = function(v)
            S.cfg.fovOn = v
            syncFov()
        end,
    })
    gMove:create_slider({
        title = "Camera FOV",
        min = 70,
        max = 120,
        default = S.cfg.fovValue,
        rounding = 0,
        callback = function(v)
            S.cfg.fovValue = v
            if S.cfg.fovOn and workspace.CurrentCamera then
                workspace.CurrentCamera.FieldOfView = v
            end
        end,
    })
    gMove:create_toggle({
        title = "Fullbright / No Fog",
        default = S.cfg.fullbright,
        callback = function(v)
            S.cfg.fullbright = v
            setFullbright(v)
        end,
    })
    gMove:create_toggle({
        title = "Anti-AFK",
        default = S.cfg.antiAfk,
        callback = function(v)
            S.cfg.antiAfk = v
        end,
    })
end

local function getServerPlayerNames()
    local out = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            table.insert(out, plr.Name)
        end
    end
    table.sort(out)
    if #out == 0 then
        table.insert(out, "(none)")
    end
    return out
end

local function buildAvatarTab(window)
    local aTab = window:create_tab("Avatar", "file:visuals", "LARP")
    local gCopy = aTab:create_group("Copy Avatar (Client)", "left")
    local avLbl = gCopy:create_label({ title = "Status", text = S.avatarLabel })
    local typedUser = ""
    gCopy:create_textbox({
        title = "Username",
        placeholder = "Roblox username...",
        default = "",
        callback = function(v)
            typedUser = v
        end,
    })
    gCopy:create_button({
        title = "Copy by Username",
        button_text = "Copy",
        callback = function()
            avLbl:set_text("Loading...")
            task.spawn(function()
                local _, msg = copyAvatarByUsername(typedUser)
                avLbl:set_text(msg)
            end)
        end,
    })

    local srvList = getServerPlayerNames()
    local pickedSrv = srvList[1] or "(none)"
    local srvDrop = gCopy:create_dropdown({
        title = "Player in Server",
        options = srvList,
        default = pickedSrv,
        callback = function(v)
            pickedSrv = v
        end,
    })
    gCopy:create_button({
        title = "Refresh Player List",
        button_text = "Refresh",
        callback = function()
            srvList = getServerPlayerNames()
            pickedSrv = srvList[1] or "(none)"
            if srvDrop and srvDrop.set_options then
                srvDrop:set_options(srvList, pickedSrv)
            end
        end,
    })
    gCopy:create_button({
        title = "Copy Selected Player",
        button_text = "Copy Player",
        callback = function()
            if pickedSrv ~= "" and pickedSrv ~= "(none)" then
                avLbl:set_text("Loading...")
                task.spawn(function()
                    local _, msg = copyAvatarByUsername(pickedSrv)
                    avLbl:set_text(msg)
                end)
            end
        end,
    })
    gCopy:create_button({
        title = "Restore Original Avatar",
        button_text = "Restore",
        callback = function()
            S.avatarDesc = nil
            S.avatarLabel = "Original"
            for _, target in ipairs(getAvatarTargets()) do
                restoreAvatar(target)
            end
            avLbl:set_text("Original")
        end,
    })

    local gLarp = aTab:create_group("Headless & Korblox", "right")
    gLarp:create_toggle({
        title = "Client Headless",
        default = S.cfg.headless,
        callback = function(v)
            S.cfg.headless = v
            for _, target in ipairs(getAvatarTargets()) do
                applyHeadlessKorblox(target)
            end
        end,
    })
    gLarp:create_toggle({
        title = "Client Korblox (Right Leg)",
        default = S.cfg.korblox,
        callback = function(v)
            S.cfg.korblox = v
            for _, target in ipairs(getAvatarTargets()) do
                applyHeadlessKorblox(target)
            end
        end,
    })

    local gAcc = aTab:create_group("Custom Accessories (Client)", "right")
    local accLbl = gAcc:create_label({ title = "Equipped", text = "0 active" })
    local tplOptions = { "8-Bit Royal Crown", "Frozen Horns", "Fiery Horns", "Poisoned Horns (Toxic)" }
    local pickedTpl = tplOptions[1]
    gAcc:create_dropdown({
        title = "Template",
        options = tplOptions,
        default = pickedTpl,
        callback = function(v)
            pickedTpl = v
        end,
    })
    gAcc:create_button({
        title = "Equip Template",
        button_text = "Add Template",
        callback = function()
            local id = accessoryTemplates[pickedTpl]
            if id then
                accLbl:set_text("Loading...")
                task.spawn(function()
                    local _, msg = addCustomAccessory(id, pickedTpl)
                    accLbl:set_text(msg)
                end)
            end
        end,
    })
    local typedAccId = ""
    gAcc:create_textbox({
        title = "Custom Asset ID",
        placeholder = "e.g. 10159600649",
        default = "",
        callback = function(v)
            typedAccId = v
        end,
    })
    gAcc:create_button({
        title = "Equip by Asset ID",
        button_text = "Add ID",
        callback = function()
            accLbl:set_text("Loading...")
            task.spawn(function()
                local _, msg = addCustomAccessory(typedAccId)
                accLbl:set_text(msg)
            end)
        end,
    })
    gAcc:create_button({
        title = "Clear Custom Accessories",
        button_text = "Clear",
        callback = function()
            clearCustomAccessories()
            accLbl:set_text("0 active")
        end,
    })

    local gPreset = aTab:create_group("Larp Preset", "left")
    local preLbl = gPreset:create_label({ title = "Preset", text = "Not saved" })
    gPreset:create_button({
        title = "Save Current Larp Preset",
        button_text = "Save",
        callback = function()
            local _, msg = saveLarpPreset()
            preLbl:set_text(msg)
        end,
    })
    gPreset:create_button({
        title = "Load Saved Larp Preset",
        button_text = "Load",
        callback = function()
            local _, msg = loadLarpPreset()
            preLbl:set_text(msg)
        end,
    })
end

buildVisualsTab(ui, allCosmetics, allEmotes, allTitles)
buildGameplayTab(ui)
buildAvatarTab(ui)
syncInventoryUnlock(true)
loadLarpPreset()
return "ok"
