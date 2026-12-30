-- NSMW · Evade
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then
    return "NSMW EVADE: no LocalPlayer"
end
local G = getgenv()

local S = {}
S.gen = ((G.NSMW_EVADE and G.NSMW_EVADE.gen) or 0) + 1
S.conns = {}
S.loops = {}
S.dead = false
if G.NSMW_EVADE and G.NSMW_EVADE.teardown then
    pcall(G.NSMW_EVADE.teardown)
end
G.NSMW_EVADE = S
local myGen = S.gen

local function say(msg, kind)
    local out = "[nsmw/evade] " .. tostring(msg)
    if kind == "warn" or kind == "error" then
        warn(out)
    else
        print(out)
    end
end

local function conn(c)
    table.insert(S.conns, c)
    return c
end

local function loop(fn)
    local t = task.spawn(fn)
    table.insert(S.loops, t)
    return t
end

local function alive()
    return not S.dead and S.gen == myGen
end

local function need(path)
    local ok, m = pcall(function()
        return require(path)
    end)
    if ok and m ~= nil then
        return m
    end
    return nil
end

do
    local items = ReplicatedStorage:WaitForChild("Items", 30)
    local deadline = os.clock() + 90
    local last, same = -1, 0
    while os.clock() < deadline do
        local n = 0
        if items then
            for _, d in ipairs(items:GetDescendants()) do
                if d:IsA("ModuleScript") and d:GetAttribute("ID") ~= nil then
                    n = n + 1
                end
            end
        end
        if n >= 1000 then
            break
        end
        if n == last then
            same = same + 1
            if same >= 8 and n > 0 then
                break
            end
        else
            last, same = n, 0
        end
        task.wait(0.5)
    end
end

local CharacterService =
    need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Asset"):WaitForChild("CharacterService"))
local EmoteService = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("EmoteService"))
local ClientItemService =
    need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("ClientItemService"))

local CarryService = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("CarryService"))
local Registry = need(ReplicatedStorage:WaitForChild("Items"):WaitForChild("Registry"))
local Inventory = need(
    ReplicatedStorage:WaitForChild("Client"):WaitForChild("Services"):WaitForChild("UserData"):WaitForChild("Inventory")
)
local EquipRemote =
    ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("Equip")
local SetSkinRemote =
    ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("SetSkin")
local CharacterTaskRemote =
    ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Character"):WaitForChild("CharacterTask")

local AddCosmetics = need(
    ReplicatedStorage:WaitForChild("Services")
        :WaitForChild("Asset")
        :WaitForChild("RigService")
        :WaitForChild("AddCosmetics")
)
local RootAuras = (function()
    local it = ReplicatedStorage:FindFirstChild("Items")
    local ra = it and it:FindFirstChild("RootAuras")
    return ra and need(ra) or nil
end)()
local ItemContent = (function()
    local it = ReplicatedStorage:FindFirstChild("Items")
    local ct = it and it:FindFirstChild("Content")
    return ct and need(ct) or nil
end)()
local CameraService = (function()
    local sv = ReplicatedStorage:FindFirstChild("Services")
    local cl = sv and sv:FindFirstChild("Client")
    local cm = cl and cl:FindFirstChild("CameraService")
    return cm and need(cm) or nil
end)()

S.autoIdle = false
S.autoEvery = 25
S.autoFixRag = true
S.current = nil
S.currentId = 0
S.currentName = "-"
S.lastPlay = "-"
S.lastError = ""
S.playCount = 0
S.pendingRender = true
S.lastAutoAt = 0

S.refreshAll = function() end
S.refreshSoon = function() end
S.macroChk = nil
S.muting = false
S.equipHook = nil
S.skinOrig = {}
S.skinWant = {}

S.emoteList = nil
S.emoteById = nil
S.ownedSet = nil
S.regCount = 0
S.itemCache = nil
S.itemCount = 0

S.unlockOn = false
S.unlockBase = nil
S.unlockBuf = nil
S.unlockCount = 0
S.unlockRegCount = 0

S.eventAutoCollect = false
S.eventCollectBoosts = false
S.autoSelfRevive = false
S.autoSpawnRespawn = false
S.autoWatchAd = false
S.eventMod = nil
S.eventShops = nil
S.eventUnsubs = {}
S.eventSubscribed = false
S.eventBusy = nil
S.eventBuyToken = nil
S.eventDirty = false
S.eventTarget = nil
S.eventTargetLabel = nil
S.eventTargetDist = nil
S.eventTargetKind = nil
S.eventTargetLastTp = 0
S.eventTargetAttempts = 0
S.eventSkip = setmetatable({}, { __mode = "k" })
S.eventElfTouched = setmetatable({}, { __mode = "k" })
S.eventAutoStatus = "-"
S.eventAutoChk = nil
S.eventBoostChk = nil
S.eventRefresh = nil

S.equipBase = nil
S.equipTouched = false
S.equipWant = {}
S.equipOrig = {}
S.cosSetSlot = true
S.cosWant = {}

S.tagText = ""
S.rowTag = nil
S.nameLast = ""
S.nameHooks = {}
S.cosKind = "Cosmetics"
S.cosList = nil
S.cosById = nil
S.cosWorn = {}
S.cosWornOrder = {}
S.cosError = ""
S.cosPendingRender = true

S.carryPendingRender = true
S.carryList = nil
S.carryById = nil
S.carryCurrent = nil
S.carryCurrentId = 0
S.carryCurrentName = "-"
S.carryMode = "carry"
S.carryPartner = false
S.carryError = ""
S.carrySlotWrote = nil
S.carryRegOn = true
S.carryRegOrig = nil
S.carryRegId = nil
S.stopEmoteOnState = true
S.emoteAnimSpeed = 1.0
S.multiUnusual = false
S.multiUnusualIds = {}
S.hideOwnedUnusual = false
S.allBodyMod = {
    headless = false,
    korbloxRight = false,
    korbloxLeft = false,
}
S.allBodyHidden = setmetatable({}, { __mode = "k" })

local function localChar()
    if not CharacterService then
        return nil
    end
    local ok, lc = pcall(function()
        return CharacterService:GetLocalCharacter()
    end)
    if ok and type(lc) == "table" and lc.DataRegistry then
        return lc
    end
    return nil
end

local function rigModel()
    local rigs = workspace:FindFirstChild("Rigs")
    if not rigs then
        return nil
    end
    local lc = localChar()
    local tag = lc and (lc.Tag or (lc.Model and lc.Model:GetAttribute("Tag")))
    if tag ~= nil then
        for _, d in ipairs(rigs:GetChildren()) do
            if d:IsA("Model") and d:GetAttribute("Tag") == tag then
                return d
            end
        end
    end
    local fallback = nil
    for _, d in ipairs(rigs:GetChildren()) do
        if d:IsA("Model") and d.Name == LP.Name then
            if d:GetAttribute("Tag") ~= nil then
                return d
            end
            if not fallback then
                fallback = d
            end
        end
    end
    return fallback
end

local function humanoid()
    local rig = rigModel()
    if not rig then
        return nil
    end
    return rig:FindFirstChildOfClass("Humanoid")
end

local function animator()
    local h = humanoid()
    if not h then
        return nil
    end
    return h:FindFirstChildOfClass("Animator")
end

local function isRagdolled()
    local rig = rigModel()
    if not rig then
        return false
    end
    return rig:GetAttribute("RagdollJointed") == true
end

local function isElfModel(m)
    if not m or not m:IsA("Model") then
        return false
    end
    local team = m:GetAttribute("Team")
    if team == "Fleer" or m:GetAttribute("RoundFleer") == true then
        return true
    end
    local ok, tagged = pcall(function()
        return CollectionService:HasTag(m, "TouchReward")
    end)
    return ok and tagged == true
end

local function isBotModel(m)
    if not m or not m:IsA("Model") or isElfModel(m) then
        return false
    end
    local team = m:GetAttribute("Team")
    return team == "Nextbot"
        or m:GetAttribute("AI") == true
        or (team ~= "PlayerTeam" and not Players:FindFirstChild(m.Name))
end

local function isBoostModel(model)
    if not model or not model:IsA("Model") then
        return false
    end
    local nm = tostring(model.Name or "")
    if nm:find("Speed") or nm:find("Jump") or nm:find("Invinc") then
        return true
    end
    if model:FindFirstChild("Milk", true) or model:FindFirstChild("Milk2", true) then
        return true
    end
    for _, key in ipairs({ "RewardType", "Subtype", "SubType", "Type", "TicketType" }) do
        local ok, v = pcall(function()
            return model:GetAttribute(key)
        end)
        if ok and type(v) == "string" then
            local low = v:lower()
            if low:find("speed") or low:find("jump") or low:find("invinc") then
                return true
            end
        end
    end
    return false
end

local function safeTeleport(lc, targetPos, height)
    if not lc or not lc.PrimaryPart or not lc.Model then
        return false
    end
    local dest = targetPos + Vector3.new(0, height or 2, 0)
    local cur = lc.PrimaryPart.Position
    local dir = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
    local cf = dir.Magnitude > 0.1 and CFrame.lookAt(dest, dest + dir.Unit)
        or CFrame.new(dest) * (lc.Model:GetPivot() - lc.Model:GetPivot().Position)
    if CharacterService and type(CharacterService.RunTask) == "function" then
        if pcall(function()
            CharacterService:RunTask(lc, "Teleport", { cf, true })
        end) then
            return true
        end
    end
    return pcall(function()
        lc.Model:PivotTo(cf)
        if lc.PrimaryPart then
            lc.PrimaryPart.CFrame = cf
            lc.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
        end
    end)
end

local StateInfo = need(
    ReplicatedStorage:WaitForChild("Objects")
        :WaitForChild("Game")
        :WaitForChild("Character")
        :WaitForChild("Shared")
        :WaitForChild("StateInfo")
)

local noEmoteStates = {
    Downed = true,
    Ragdolling = true,
    Carried = true,
    Stunned = true,
}

local function stateCanEmote(lc)
    if not StateInfo or not lc or type(lc.DataRegistry) ~= "table" then
        return nil
    end
    local ok, state = pcall(function()
        return lc.DataRegistry:Get("State")
    end)
    if not ok or type(state) ~= "string" then
        return nil
    end
    local okInfo, info = pcall(function()
        return StateInfo:GetState(state)
    end)
    if not okInfo or type(info) ~= "table" then
        return nil
    end
    if info.CanEmote == false or noEmoteStates[state] then
        return false, state
    end
    return true, state
end

local function clearRagdoll()
    local rig = rigModel()
    local h = humanoid()
    if not rig or not h then
        return false, "no rig"
    end
    if rig:GetAttribute("RagdollJointed") ~= true then
        return true, "already free"
    end
    pcall(function()
        rig:SetAttribute("RagdollJointed", false)
    end)
    pcall(function()
        h:ChangeState(Enum.HumanoidStateType.Running)
    end)
    return true, "cleared"
end

local function itemTable()
    if S.itemCache then
        return S.itemCache, S.itemCount
    end
    local items = ReplicatedStorage:FindFirstChild("Items")
    if items then
        local out = {}
        local n = 0
        for _, d in ipairs(items:GetDescendants()) do
            if d:IsA("ModuleScript") then
                local id = tonumber(d:GetAttribute("ID"))
                if id then
                    local cats = {}
                    local p = d.Parent
                    while p and p ~= items do
                        if p:IsA("Folder") then
                            table.insert(cats, 1, p.Name)
                        end
                        p = p.Parent
                    end
                    out[id] = { Id = id, Name = d.Name, Categories = cats }
                    n = n + 1
                end
            end
        end
        if n > 0 then
            S.itemCache, S.itemCount = out, n
            return out, n
        end
    end
    if Registry then
        local ok, all = pcall(function()
            return Registry:GetAll()
        end)
        if ok and type(all) == "table" then
            local out, n = {}, 0
            for id, e in pairs(all) do
                local num = tonumber(id) or (type(e) == "table" and tonumber(e.Id))
                if num and type(e) == "table" then
                    out[num] = { Id = num, Name = tostring(e.Module), Categories = e.Categories or {} }
                    n = n + 1
                end
            end
            S.itemCache, S.itemCount = out, n
            return out, n
        end
    end
    return {}, 0
end

local function itemDirty()
    S.itemCache, S.itemCount = nil, nil
end
do
    local items = ReplicatedStorage:FindFirstChild("Items")
    if not items then
        task.spawn(function()
            local got = ReplicatedStorage:WaitForChild("Items", 120)
            if got then
                itemDirty()
            end
        end)
    end
    if items then
        conn(items.DescendantAdded:Connect(function(d)
            if d:IsA("ModuleScript") and d:GetAttribute("ID") then
                itemDirty()
            end
        end))
        conn(items.DescendantRemoving:Connect(function(d)
            if d:IsA("ModuleScript") and d:GetAttribute("ID") then
                itemDirty()
            end
        end))
    end
end

local function hasCategory(entry, name)
    local cats = type(entry) == "table" and entry.Categories or nil
    if type(cats) ~= "table" then
        return false
    end
    for _, c in pairs(cats) do
        if tostring(c) == name then
            return true
        end
    end
    return false
end

local function buildIndex()
    local list = {}
    local byId = {}
    local all = itemTable()
    for id, e in pairs(all) do
        if hasCategory(e, "Emotes") then
            local entry = { id = id, name = tostring(e.Name) }
            list[#list + 1] = entry
            byId[entry.id] = entry
        end
    end
    table.sort(list, function(a, b)
        local an, bn = a.name:lower(), b.name:lower()
        if an == bn then
            return a.id < b.id
        end
        return an < bn
    end)
    return list, byId
end

local function ensureIndex()
    if S.emoteList and S.emoteById then
        return S.emoteList, S.emoteById
    end
    local list, byId = buildIndex()
    S.emoteList = list
    S.emoteById = byId
    return list, byId
end

local function refreshOwned()
    local set = {}
    if Inventory then
        local ok, ids = pcall(function()
            return Inventory:OwnedIds()
        end)
        if ok and type(ids) == "table" then
            for _, id in ipairs(ids) do
                local n = tonumber(id)
                if n then
                    set[n] = true
                end
            end
        end
    end
    S.ownedSet = set
    return set
end

local function isOwned(id)
    if not S.ownedSet then
        refreshOwned()
    end
    return S.ownedSet[id] == true
end

local function invStore()
    if not Inventory or type(Inventory.Owns) ~= "function" then
        return nil
    end
    local ok, up = pcall(function()
        return debug.getupvalue(Inventory.Owns, 2)
    end)
    if not ok or type(up) ~= "table" then
        return nil
    end
    local fs = up._fieldStore
    if type(fs) ~= "table" then
        return nil
    end
    return fs
end

local function invBits(buf)
    local ids = {}
    if typeof(buf) ~= "buffer" then
        return ids
    end
    for i = 0, buffer.len(buf) - 1 do
        local byte = buffer.readu8(buf, i)
        if byte ~= 0 then
            for bit = 0, 7 do
                if bit32.band(byte, bit32.lshift(1, bit)) ~= 0 then
                    ids[#ids + 1] = i * 8 + bit
                end
            end
        end
    end
    return ids
end

local function invWrite(ids, size)
    local fs = invStore()
    if not fs then
        return false, "inventory store not ready"
    end
    local old = fs._cache["OwnedBits"]
    local n = math.max(size or 0, typeof(old) == "buffer" and buffer.len(old) or 0)
    for _, id in ipairs(ids) do
        local b = math.floor(id / 8) + 1
        if b > n then
            n = b
        end
    end
    if n == 0 then
        return false, "owned list not loaded"
    end
    local buf = buffer.create(n)
    for _, id in ipairs(ids) do
        local b = math.floor(id / 8)
        buffer.writeu8(buf, b, bit32.bor(buffer.readu8(buf, b), bit32.lshift(1, id % 8)))
    end
    fs._cache["OwnedBits"] = buf
    fs._received["OwnedBits"] = true
    pcall(function()
        fs:_FireListeners("OwnedBits", buf, old, nil)
    end)
    S.unlockBuf = buf
    refreshOwned()
    return true, buf
end

local function invSnapshot()
    local fs = invStore()
    if not fs then
        return nil
    end
    local cur = fs._cache["OwnedBits"]
    if typeof(cur) ~= "buffer" then
        return nil
    end
    local copy = buffer.create(buffer.len(cur))
    buffer.copy(copy, 0, cur, 0, buffer.len(cur))
    return copy
end

local function invRegistryIds()
    local ids = {}
    for id in pairs(itemTable()) do
        ids[#ids + 1] = id
    end
    return ids
end

local function realOwned(id)
    id = tonumber(id)
    if not id or id < 0 then
        return false
    end
    local base = S.unlockBase
    if S.unlockOn and base and typeof(base) == "buffer" then
        local b = math.floor(id / 8)
        if b >= buffer.len(base) then
            return false
        end
        local byte = buffer.readu8(base, b)
        return bit32.band(byte, bit32.lshift(1, id % 8)) ~= 0
    end
    return isOwned(id)
end

local function invFullList()
    local ids = invBits(S.unlockBase)
    local seen = {}
    for _, id in ipairs(ids) do
        seen[id] = true
    end
    for _, id in ipairs(invRegistryIds()) do
        if not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    return ids
end

local function invUnlockAll()
    if S.unlockOn then
        return true, "already unlocked", S.unlockCount
    end
    local base = invSnapshot()
    if not base then
        return false, "owned list not loaded - join a round first"
    end
    S.unlockBase = base
    local ids = invFullList()
    local ok, why = invWrite(ids, buffer.len(base))
    if not ok then
        S.unlockBase = nil
        return false, why
    end
    S.unlockOn = true
    S.unlockCount = #ids
    S.unlockRegCount = #invRegistryIds()
    return true, string.format("%d ids unlocked (visual)", #ids), #ids
end

local function invRestore()
    if not S.unlockBase then
        return false, "nothing to restore"
    end
    local ids = invBits(S.unlockBase)
    local ok, why = invWrite(ids, buffer.len(S.unlockBase))
    if not ok then
        return false, why
    end
    S.unlockOn = false
    S.unlockBuf = nil
    S.unlockBase = nil
    S.unlockCount = 0
    return true, string.format("restored %d real ids", #ids), #ids
end

local function invWatch()
    if not S.unlockOn then
        return
    end
    local fs = invStore()
    if not fs then
        return
    end
    local regIds = invRegistryIds()
    local cur = fs._cache["OwnedBits"]
    if cur == S.unlockBuf and #regIds <= (S.unlockRegCount or 0) then
        return
    end
    if not S.unlockBase then
        return
    end
    S.unlockRegCount = #regIds
    local ids = invFullList()
    invWrite(ids, buffer.len(S.unlockBase))
    S.unlockCount = #ids
end

local EquippedCodec = nil
do
    local m = ReplicatedStorage:FindFirstChild("Shared")
    local ud = m and m:FindFirstChild("UserData")
    local c = ud and ud:FindFirstChild("Codecs")
    local e = c and c:FindFirstChild("Equipped")
    if e then
        EquippedCodec = need(e)
    end
end

local LoadoutCfg = need(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Player"):WaitForChild("Loadout"))

local function equipBuf()
    local fs = invStore()
    if not fs then
        return nil
    end
    local buf = fs._cache["Equipped"]
    if typeof(buf) ~= "buffer" then
        return nil
    end
    if buffer.len(buf) % 3 ~= 0 then
        return nil
    end
    return buf
end

local function slotNum(slotKey)
    local ids = LoadoutCfg and LoadoutCfg.Ids
    return ids and tonumber(ids[slotKey]) or nil
end

local function slotValue(slotKey)
    local buf = equipBuf()
    local n = slotNum(slotKey)
    if not buf or not n or not EquippedCodec then
        return nil
    end
    local ok, v = pcall(function()
        return EquippedCodec.Get(buf, n)
    end)
    if ok then
        return tonumber(v)
    end
    return nil
end

local function equipSnapshot()
    if S.equipBase then
        return S.equipBase
    end
    if next(S.equipWant) ~= nil then
        return nil
    end
    local buf = equipBuf()
    if not buf then
        return nil
    end
    local copy = buffer.create(buffer.len(buf))
    buffer.copy(copy, 0, buf, 0, buffer.len(buf))
    S.equipBase = copy
    return copy
end

local function writeSlotRaw(slotKey, id)
    local fs = invStore()
    local n = slotNum(slotKey)
    if not fs or not n or not EquippedCodec then
        return false, "loadout not ready"
    end
    local old = equipBuf()
    if not old then
        return false, "loadout not loaded"
    end
    if not S.equipBase then
        equipSnapshot()
    end
    local ok, new = pcall(function()
        return EquippedCodec.With(old, n, id)
    end)
    if not ok then
        return false, "write failed"
    end

    if new == nil then
        new = buffer.create(0)
    end
    if typeof(new) ~= "buffer" then
        return false, "write failed"
    end
    fs._cache["Equipped"] = new
    fs._received["Equipped"] = true
    S.equipTouched = true
    pcall(function()
        fs:_FireListeners("Equipped", new, old, nil)
    end)
    return true
end

local emoteRegSync, carryRegSync, carryRegRestore

local function writeSlot(slotKey, id)
    if S.equipOrig[slotKey] == nil then
        S.equipOrig[slotKey] = slotValue(slotKey) or false
    end
    local ok, why = writeSlotRaw(slotKey, id)
    if ok then
        local orig = S.equipOrig[slotKey]
        if (orig == false and id == nil) or (orig ~= false and orig == id) then
            S.equipWant[slotKey] = nil
        else
            S.equipWant[slotKey] = id
        end
        if slotKey == "UnusualSlot" then
            S.unusualId = id or false
            if orig == S.unusualId then
                S.unusualId = nil
            end
            S.equipWant[slotKey] = S.unusualId
            task.defer(S.syncUnusual)
        end
        if EmoteService and slotKey:find("EmoteSlot_", 1, true) == 1 and emoteRegSync then
            emoteRegSync()
        end
    end
    return ok, why
end

local function restoreSlot(slotKey)
    local orig = S.equipOrig[slotKey]
    if orig == nil then
        return false
    end
    return writeSlot(slotKey, (orig ~= false) and orig or nil)
end

local function equipWatch()
    if next(S.equipWant) == nil then
        return
    end
    for key, id in pairs(S.equipWant) do
        local want = id or nil
        if slotValue(key) ~= want then
            writeSlotRaw(key, want)
        end
    end
end

local function equipRestore()
    local fs = invStore()
    if not fs then
        return false, "loadout not ready"
    end
    if not S.equipBase and next(S.equipOrig) == nil then
        return false, "nothing to restore"
    end
    local old = equipBuf()
    local copy
    if S.equipBase then
        copy = buffer.create(buffer.len(S.equipBase))
        buffer.copy(copy, 0, S.equipBase, 0, buffer.len(S.equipBase))
    else
        copy = old
        for key, id in pairs(S.equipOrig) do
            local n = slotNum(key)
            if n then
                copy = EquippedCodec.With(copy, n, (id ~= false) and id or nil)
            end
        end
    end
    if not copy then
        return false, "restore failed"
    end
    fs._cache["Equipped"] = copy
    fs._received["Equipped"] = true
    pcall(function()
        fs:_FireListeners("Equipped", copy, old, nil)
    end)
    S.equipBase = nil
    S.equipTouched = false
    S.equipWant = {}
    S.equipOrig = {}
    S.unusualId = nil
    S.syncUnusual()
    if emoteRegSync then
        pcall(emoteRegSync)
    end
    return true, "slots restored to the server copy"
end

function emoteRegSync()
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then
        return
    end
    local okCur, cur = pcall(function()
        return lc.DataRegistry:Get("Emotes")
    end)
    if not okCur or type(cur) ~= "table" then
        return
    end

    local new, n = {}, 0
    for i = 1, 12 do
        local id = slotValue("EmoteSlot_" .. tostring(i))
        if id then
            n = n + 1
            new[n] = { i, id }
        end
    end

    local same = (#new == #cur)
    if same then
        for i = 1, #new do
            local a, b = cur[i], new[i]
            if type(a) ~= "table" or tonumber(a[1]) ~= b[1] or tonumber(a[2]) ~= b[2] then
                same = false
                break
            end
        end
    end
    if same then
        return
    end
    pcall(function()
        lc.DataRegistry:Set("Emotes", new)
    end)
end

function carryRegSync()
    if not S.carryRegOn then
        return false
    end
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then
        return false
    end

    local id = slotValue("CarryAnimationSlot")
    if not id or id == 0 then
        return false
    end

    local okEntry, entry = pcall(function()
        return itemTable()[id]
    end)
    if not okEntry or type(entry) ~= "table" or not hasCategory(entry, "CarryAnimations") then
        return false
    end

    local okCur, cur = pcall(function()
        return lc.DataRegistry:Get("CarryItem")
    end)
    if not okCur then
        return false
    end
    if S.carryRegOrig == nil then
        S.carryRegOrig = tonumber(cur) or false
    end
    if tonumber(cur) == id then
        S.carryRegId = id
        return false
    end

    pcall(function()
        lc.DataRegistry:Set("CarryItem", id)
    end)
    S.carryRegId = id
    return true
end

function carryRegRestore()
    local orig = S.carryRegOrig
    S.carryRegOrig = nil
    S.carryRegId = nil
    if orig == nil or orig == false then
        return false, "nothing to restore"
    end
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then
        return false, "no character"
    end
    pcall(function()
        lc.DataRegistry:Set("CarryItem", orig)
    end)
    return true, "character carry restored"
end

local skinAttr = 3

local function attrsTable()
    local fs = invStore()
    if not fs then
        return nil
    end
    local ok, t = pcall(function()
        return fs:Get("Attributes")
    end)
    if ok and type(t) == "table" then
        return t
    end
    return nil
end

local function skinValue(itemId)
    local t = attrsTable()
    local a = t and t[tonumber(itemId) or itemId]
    local v = type(a) == "table" and a[skinAttr] or nil
    return type(v) == "number" and v or nil
end

local function skinWrite(itemId, skinId)
    local fs = invStore()
    local t = attrsTable()
    itemId = tonumber(itemId)
    if not fs or not t or not itemId then
        return false, "attributes not ready"
    end
    skinId = skinId and tonumber(skinId) or nil
    if S.skinOrig[itemId] == nil then
        S.skinOrig[itemId] = skinValue(itemId) or false
    end

    local new = {}
    for k, v in pairs(t) do
        new[k] = v
    end
    local attr = {}
    local cur = t[itemId]
    if type(cur) == "table" then
        for k, v in pairs(cur) do
            attr[k] = v
        end
    end
    attr[skinAttr] = skinId
    new[itemId] = (next(attr) ~= nil) and attr or nil

    fs._cache["Attributes"] = new
    fs._received["Attributes"] = true
    pcall(function()
        fs:_FireListeners("Attributes", new, t, { [itemId] = true })
    end)

    local orig = S.skinOrig[itemId]
    if (orig == false and skinId == nil) or (orig ~= false and orig == skinId) then
        S.skinWant[itemId] = nil
    else
        S.skinWant[itemId] = skinId
    end
    return true
end

local function skinWatch()
    if next(S.skinWant) == nil then
        return
    end
    for itemId, skinId in pairs(S.skinWant) do
        if skinValue(itemId) ~= skinId then
            skinWrite(itemId, skinId)
        end
    end
end

local function skinRestore()
    local n = 0
    for itemId, orig in pairs(S.skinOrig) do
        if skinWrite(itemId, (orig ~= false) and orig or nil) then
            n = n + 1
        end
    end
    S.skinOrig, S.skinWant = {}, {}
    return n
end

local function loadout()
    local buf = equipBuf()
    if not buf or not EquippedCodec then
        return nil
    end
    local ok, dec = pcall(function()
        return EquippedCodec.Decode(buf)
    end)
    if not ok or type(dec) ~= "table" then
        return nil
    end
    local out = {}
    local keys = LoadoutCfg and LoadoutCfg.Keys
    for num, id in pairs(dec) do
        local key = keys and keys[num]
        if key then
            out[key] = id
        end
    end
    return out
end

local function slotId(slotIndex)
    return slotValue("EmoteSlot_" .. tostring(slotIndex))
end

local function equippedSlots()
    local out = {}
    local lo = loadout()
    if not lo then
        return out
    end
    for i = 1, 12 do
        local id = tonumber(lo["EmoteSlot_" .. tostring(i)])
        if id then
            out[id] = i
        end
    end
    return out
end

local function vacateOtherSlot(id, keepSlot)
    local where = equippedSlots()[id]
    if not where or where == keepSlot then
        return nil
    end
    if realOwned(id) then
        pcall(function()
            EquipRemote:FireServer("EmoteSlot_" .. tostring(where), nil)
        end)
        for _ = 1, 12 do
            task.wait(0.25)
            if slotId(where) ~= id then
                break
            end
        end
    else
        writeSlot("EmoteSlot_" .. tostring(where), nil)
    end
    return where
end

local function setSlot(slotIndex, id)
    if not Inventory then
        return false, "inventory module missing"
    end
    if slotIndex < 1 or slotIndex > 12 then
        return false, "slot out of range"
    end
    local key = "EmoteSlot_" .. tostring(slotIndex)
    if id == nil then
        local before = slotId(slotIndex)
        if not before then
            return true, "already empty"
        end
        if realOwned(before) and EquipRemote then
            pcall(function()
                EquipRemote:FireServer(key, nil)
            end)
            for _ = 1, 16 do
                task.wait(0.25)
                if slotId(slotIndex) == nil then
                    return true, "cleared"
                end
            end
        end
        if writeSlot(key, nil) then
            return true, "cleared (local)"
        end
        return false, "could not clear slot " .. tostring(slotIndex)
    end
    id = tonumber(id)
    if not id then
        return false, "bad id"
    end
    local before = slotId(slotIndex)
    if before == id then
        return true, "already there"
    end
    local vacated = vacateOtherSlot(id, slotIndex)
    if realOwned(id) and EquipRemote then
        pcall(function()
            EquipRemote:FireServer(key, id)
        end)
        for _ = 1, 20 do
            task.wait(0.25)
            if slotId(slotIndex) == id then
                local note = "slot " .. tostring(slotIndex) .. " set"
                if vacated then
                    note = note .. " (slot " .. tostring(vacated) .. " cleared)"
                end
                return true, note
            end
        end
    end
    if writeSlot(key, id) then
        local note = "slot " .. tostring(slotIndex) .. " set (local)"
        if vacated then
            note = note .. ", slot " .. tostring(vacated) .. " cleared"
        end
        return true, note
    end
    return false, "server rejected the equip"
end

local playEmote, stopEmote

local function installEquipIntercept()
    if S.equipHook or not EquipRemote then
        return
    end
    if
        type(getrawmetatable) ~= "function"
        or type(newcclosure) ~= "function"
        or type(getnamecallmethod) ~= "function"
    then
        return
    end
    local ok, err = pcall(function()
        local mt = getrawmetatable(game)
        local oldIndex = mt.__namecall
        setreadonly(mt, false)
        mt.__namecall = newcclosure(function(self, ...)
            if not S.dead and getnamecallmethod() == "FireServer" then
                if self == SetSkinRemote and S.unlockOn then
                    local itemId, skinId = ...
                    if itemId ~= nil then
                        if skinId ~= nil and not realOwned(skinId) then
                            if skinWrite(itemId, skinId) then
                                say("skin " .. tostring(itemId) .. " -> " .. tostring(skinId) .. " (local)")
                                return
                            end
                        elseif skinId == nil and skinValue(itemId) and not realOwned(skinValue(itemId)) then
                            if skinWrite(itemId, nil) then
                                say("skin " .. tostring(itemId) .. " cleared (local)")
                                return
                            end
                        end
                    end
                elseif self == EquipRemote then
                    local key, id = ...
                    if key == "UnusualSlot" and id and realOwned(id) then
                        S.equipWant[key], S.equipOrig[key], S.unusualId = nil, nil, nil
                        task.defer(S.syncUnusual)
                    end
                    if S.unlockOn and type(key) == "string" and slotNum(key) then
                        if id ~= nil and not realOwned(id) then
                            local n = tonumber(id)
                            if n and writeSlot(key, n) then
                                say("equip " .. key .. " -> " .. tostring(n) .. " (local)")
                                return
                            end
                        elseif id == nil and not realOwned(slotValue(key)) then
                            if writeSlot(key, nil) then
                                say("unequip " .. key .. " (local)")
                                return
                            end
                        end
                    end
                elseif self == CharacterTaskRemote then
                    local kind, id = ...
                    if kind == "Emote" and type(id) == "number" then
                        if id == 0 then
                            if S.current or S.emoteOwner or S.currentAuraCleanup or S.emoteSetReg then
                                pcall(stopEmote)
                            end
                        elseif not realOwned(id) then
                            say("emote " .. tostring(id) .. " (local)")
                            task.spawn(playEmote, id, true)
                            return
                        else
                            local sk = skinValue(id)
                            if sk and not realOwned(sk) and S.attachEmoteAura then
                                task.spawn(S.attachEmoteAura, sk)
                            end
                        end
                    end
                end
            end
            return oldIndex(self, ...)
        end)
        setreadonly(mt, true)
        S.equipHook = oldIndex
    end)
    if not ok then
        S.equipHook = nil
        say("equip intercept unavailable: " .. tostring(err), "warn")
    end
end

local cosKinds = {
    { key = "Cosmetics", label = "Cosmetics" },
    { key = "Unusual", label = "Unusual" },
    { key = "UnusualNew", label = "Unusual New" },
    { key = "UnusualNew2", label = "Unusual New 2" },
    { key = "Boomboxes", label = "Boombox" },
    { key = "Nametags", label = "Nametags" },
}

local cosKindOrder = {
    "UnusualNew2",
    "UnusualNew",
    "Unusual",
    "Nametags",
    "Boomboxes",
    "Cosmetics",
}

local cosKindOf, cosTagApply, rowTagPatch, nameTagApply, nameTextPatch

function cosKindOf(id)
    local entry = itemTable()[tonumber(id) or id]
    if entry then
        for _, key in ipairs(cosKindOrder) do
            if hasCategory(entry, key) then
                return key
            end
        end
    end
    return S.cosKind
end

local function cosIndex(kind)
    if S.cosList and S.cosKind == kind then
        return S.cosList
    end
    local list, byId = {}, {}
    for id, entry in pairs(itemTable()) do
        if hasCategory(entry, kind) then
            local name = tostring(entry.Name or id)
            if ClientItemService then
                local ok2, item = pcall(function()
                    return ClientItemService:GetItemFromID(id)
                end)
                if ok2 and item then
                    local ok3, nm = pcall(function()
                        return item.Name
                    end)
                    if ok3 and type(nm) == "string" and nm ~= "" then
                        name = nm
                    end
                end
            end
            list[#list + 1] = { id = id, name = name }
            byId[id] = list[#list]
        end
    end
    table.sort(list, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    S.cosList = list
    S.cosById = byId
    S.cosKind = kind
    return list
end

local function cosPrune()
    for id, list in pairs(S.cosWorn) do
        local alive = 0
        for _, d in ipairs(list) do
            if d and d.Parent then
                alive = alive + 1
            end
        end
        if alive == 0 then
            S.cosWorn[id] = nil
            for i = #S.cosWornOrder, 1, -1 do
                if S.cosWornOrder[i] == id then
                    table.remove(S.cosWornOrder, i)
                end
            end
        end
    end
end

local function cosRemove(id)
    S.cosWant[id] = nil
    local list = S.cosWorn[id]
    if not list then
        return 0
    end
    local n = 0
    for _, d in ipairs(list) do
        if d and d.Parent then
            pcall(function()
                d:Destroy()
            end)
            n = n + 1
        end
    end
    S.cosWorn[id] = nil
    for i = #S.cosWornOrder, 1, -1 do
        if S.cosWornOrder[i] == id then
            table.remove(S.cosWornOrder, i)
        end
    end
    if S.rowTag == id then
        S.rowTag = nil
        if rowTagPatch then
            pcall(rowTagPatch)
        end
    end
    return n
end

local function cosClearAll()
    if S.unusualId ~= nil then
        if S.equipOrig.UnusualSlot ~= nil then
            restoreSlot("UnusualSlot")
        end
        S.unusualId = nil
        S.syncUnusual()
    end
    local n = 0
    local ids = {}
    for _, id in ipairs(S.cosWornOrder) do
        ids[#ids + 1] = id
    end
    for id in pairs(S.cosWorn) do
        ids[#ids + 1] = id
    end
    for _, id in ipairs(ids) do
        n = n + cosRemove(id)
    end
    S.cosWorn = {}
    S.cosWornOrder = {}
    S.cosWant = {}
    S.rowTag = nil
    if rowTagPatch then
        pcall(rowTagPatch)
    end
    return n
end

local realWarn = nil
local realEnv = nil
do
    local ok, env = pcall(getrenv)
    if ok and type(env) == "table" then
        realEnv = env
        local ok2, w = pcall(function()
            return env.warn
        end)
        if ok2 and type(w) == "function" then
            realWarn = w
        end
    end
end

local function addCosmeticQuiet(rig, ids)
    if not realWarn or not realEnv then
        return pcall(function()
            AddCosmetics(rig, ids)
        end)
    end
    local swapped = pcall(function()
        realEnv.warn = function() end
    end)
    local ok, err = pcall(function()
        AddCosmetics(rig, ids)
    end)
    if swapped then
        pcall(function()
            realEnv.warn = realWarn
        end)
    end
    return ok, err
end

local function cosRig()
    local rig = rigModel()
    if rig then
        return rig
    end
    local cache = workspace:FindFirstChild("PlayerCache")
    local mine = cache and cache:FindFirstChild(LP.Name)
    local r6 = mine and mine:FindFirstChild("R6")
    if r6 and r6:IsA("Model") then
        return r6
    end
    local ch = LP.Character
    if ch and ch:IsA("Model") then
        return ch
    end
    return nil
end

local function loadAvatar()
    local build = G.NSMW_AVATAR
    if not build then
        local source = game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/avatar.luau")
        build = assert(loadstring(source, "=ui/avatar.luau"))()
    end
    return build(S, rigModel)
end

local function cosApply(id, target)
    local rig = target or cosRig()
    if not rig then
        return nil, "no rig (join a round first)"
    end
    if not target and cosKindOf(id) == "Nametags" then
        return cosTagApply(rig, id)
    end

    local before = {}
    for _, d in ipairs(rig:GetDescendants()) do
        before[d] = true
    end

    local ok, err = addCosmeticQuiet(rig, { id })
    if not ok then
        return nil, tostring(err)
    end

    local created = {}
    for _, d in ipairs(rig:GetDescendants()) do
        if not before[d] then
            created[#created + 1] = d
        end
    end
    if #created == 0 then
        return nil, "no model for this rig type"
    end

    table.sort(created, function(a, b)
        return #a:GetFullName() > #b:GetFullName()
    end)
    return created
end

local cosSlot = {
    Cosmetics = "CosmeticSlot_1",
    Unusual = "UnusualSlot",
    UnusualNew = "UnusualSlot",
    UnusualNew2 = "UnusualSlot",
    Boomboxes = "BoomboxSlot",
    Nametags = "NametagSlot",
}

local function tagLabel(root)
    return root:IsA("TextLabel") and root or root:FindFirstChildWhichIsA("TextLabel", true)
end

local function cloneTag(id)
    local okR, entry = pcall(function()
        return Registry.TryGetById(id)
    end)
    local mod = okR and type(entry) == "table" and entry.Module or nil
    if typeof(mod) ~= "Instance" then
        return nil
    end
    local src = mod:FindFirstChild("Nametag")
    if not src or not src:IsA("GuiObject") or not tagLabel(src) then
        return nil
    end
    local tag = src:Clone()
    tag.AnchorPoint = Vector2.zero
    tag.Position = UDim2.fromScale(0, 0)
    tag.Size = UDim2.fromScale(1, 1)
    tag.Visible = true
    tagLabel(tag).Text = S.tagText ~= "" and S.tagText or LP.DisplayName
    return tag
end

function cosTagApply(rig, id)
    local head = rig:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then
        return nil, "rig has no head"
    end
    local label = cloneTag(id)
    if not label then
        return nil, "no nametag label"
    end
    if S.rowTag and S.rowTag ~= id then
        cosRemove(S.rowTag)
    end
    local previous = head:FindFirstChild("NSMW_Nametag")
    if previous then
        previous:Destroy()
    end

    local bb = Instance.new("BillboardGui")
    bb.Name = "NSMW_Nametag"
    bb.Adornee = head
    bb.Size = UDim2.fromOffset(220, 60)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 300

    label.Parent = bb
    bb.Parent = head
    S.rowTag = id
    if rowTagPatch then
        pcall(rowTagPatch)
    end
    return { bb }
end

function nameTagApply()
    local rig = cosRig()
    if not rig then
        return
    end
    local head = rig:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then
        return
    end

    local existing = head:FindFirstChild("NSMW_Nametag")
    if S.tagText == "" then
        if existing and not S.rowTag then
            pcall(function()
                existing:Destroy()
            end)
        end
        return
    end
    if existing then
        local l = tagLabel(existing)
        if l and l.Text ~= S.tagText then
            l.Text = S.tagText
        end
        return
    end

    local bb = Instance.new("BillboardGui")
    bb.Name = "NSMW_Nametag"
    bb.Adornee = head
    bb.Size = UDim2.fromOffset(220, 60)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 300

    local label = Instance.new("TextLabel")
    label.Name = "Nametag"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.5
    label.Text = S.tagText
    label.Parent = bb
    bb.Parent = head
end

local function tagTextUpdate()
    local text = (S.tagText ~= "" and S.tagText or LP.DisplayName)
    for _, list in pairs(S.cosWorn) do
        for _, d in ipairs(list) do
            if d and d.Parent then
                local tag = d:FindFirstChild("Nametag")
                local l = tag and tagLabel(tag)
                if l then
                    l.Text = text
                end
            end
        end
    end
    nameTextPatch()
    if nameTagApply then
        pcall(nameTagApply)
    end
    if rowTagPatch then
        pcall(rowTagPatch)
    end
end

function nameTextPatch()
    local real = LP.DisplayName
    local want = (S.tagText ~= "" and S.tagText or real)
    local prev = S.nameLast or ""

    local function swap(lbl, force)
        if want == real then
            if lbl.Text ~= real then
                lbl.Text = real
            end
            return
        end
        if force or lbl.Text == real or lbl.Text == prev then
            if lbl.Text ~= want then
                lbl.Text = want
            end
        end
    end

    local function watch(lbl, force)
        swap(lbl, force)
        if want == real or S.nameHooks[lbl] then
            return
        end
        local busy = false
        S.nameHooks[lbl] = lbl:GetPropertyChangedSignal("Text"):Connect(function()
            if busy or S.dead then
                return
            end

            local target = (S.tagText ~= "" and S.tagText or LP.DisplayName)
            if lbl.Text == target then
                return
            end
            busy = true
            lbl.Text = target
            busy = false
        end)
    end

    local pg = LP.PlayerGui
    local shared = pg and pg:FindFirstChild("Shared")
    local popups = shared and shared:FindFirstChild("Popups")
    local lb = popups and popups:FindFirstChild("Leaderboard")
    if lb then
        for _, d in ipairs(lb:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name == "PlayerName" then
                local row = d.Parent
                if row and row.Name == LP.Name then
                    watch(d, true)
                end
            end
        end
    end

    local inv = pg and pg:FindFirstChild("InventoryPage")
    local board = inv and inv:FindFirstChild("Board")
    local slot = board and board:FindFirstChild("NametagSlot")
    local view = slot and slot:FindFirstChild("Viewport")
    if view then
        for _, d in ipairs(view:GetDescendants()) do
            if d:IsA("TextLabel") then
                watch(d)
            end
        end
    end

    local rig = cosRig()
    if rig then
        for _, d in ipairs(rig:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name == "Nametag" then
                watch(d)
            end
        end
    end

    for lbl, listener in pairs(S.nameHooks) do
        if not lbl.Parent or want == real then
            listener:Disconnect()
            S.nameHooks[lbl] = nil
        end
    end

    S.nameLast = (want ~= real) and want or ""
end

function rowTagPatch()
    local pg = LP.PlayerGui
    local shared = pg and pg:FindFirstChild("Shared")
    local popups = shared and shared:FindFirstChild("Popups")
    local lb = popups and popups:FindFirstChild("Leaderboard")
    if not lb then
        return
    end

    local row
    for _, d in ipairs(lb:GetDescendants()) do
        if d:IsA("Frame") and d.Name == LP.Name then
            row = d
            break
        end
    end
    if not row then
        return
    end

    local playerName = row:FindFirstChild("PlayerName")
    local host = row:FindFirstChild("Frame")

    local want = not S.dead and (S.rowTag or S.equipWant.NametagSlot) or nil
    local mine = row:FindFirstChild("NSMW_RowTag")
    if mine and mine:GetAttribute("ItemId") ~= want then
        mine:Destroy()
        mine = nil
    end
    if want and not mine then
        mine = cloneTag(want)
        if mine then
            mine.Name = "NSMW_RowTag"
            mine:SetAttribute("ItemId", want)
            mine.ZIndex = 5
            mine.Parent = row
        end
    end
    if host then
        for _, d in ipairs(host:GetChildren()) do
            if d:IsA("GuiObject") and d.Name ~= "NSMW_RowTag" then
                local show = mine == nil
                if d.Visible ~= show then
                    d.Visible = show
                end
            end
        end
    end

    if not mine then
        if playerName and not playerName.Visible then
            playerName.Visible = true
        end
        return
    end

    local txt = (S.tagText ~= "" and S.tagText or LP.DisplayName)
    local label = tagLabel(mine)

    local h = playerName and playerName.AbsoluteSize.Y or 0
    if h <= 0 then
        h = 14
    end
    local w = h * 4
    local okT, size = pcall(function()
        local svc = game:GetService("TextService") :: any
        return svc:GetTextSize(txt, math.floor(h), label.Font, Vector2.new(1000, 100))
    end)
    if okT and typeof(size) == "Vector2" then
        w = math.max(size.X + 4, h)
    end
    mine.AnchorPoint = Vector2.new(0, 0.5)
    mine.Position = playerName and playerName.Position or UDim2.new(0.02, 0, 0.5, 0)
    mine.Size = UDim2.fromOffset(math.ceil(w), math.ceil(h))
    if label.Text ~= txt then
        label.Text = txt
    end
    if playerName and playerName.Visible then
        playerName.Visible = false
    end
end

do
    local active, hidden = nil, {}
    local requestedId, requestedRig

    local function originalEffects(rig, id, preview)
        local entry = id and Registry.TryGetById(id)
        local hum = rig:FindFirstChildOfClass("Humanoid")
        if not entry or not hum then
            return
        end
        local key = hum.RigType == Enum.HumanoidRigType.R6 and "CharacterClassic" or "Character"
        local source = entry.Module:FindFirstChild(key) or ItemContent.Peek(entry.Module, key)
        if not source then
            return
        end
        -- Match limb, attachment path and texture so unrelated cosmetics stay visible.
        local function hide(src, parent)
            for _, obj in ipairs(parent:GetChildren()) do
                if obj.Name ~= src.Name or (preview and preview[obj]) then
                    continue
                end
                if obj:IsA("ParticleEmitter") or obj:IsA("Beam") or obj:IsA("Trail") then
                    if obj.ClassName == src.ClassName and obj.Texture == src.Texture and obj.Enabled then
                        hidden[obj] = true
                        obj.Enabled = false
                    end
                else
                    for _, child in ipairs(src:GetChildren()) do
                        hide(child, obj)
                    end
                end
            end
        end
        for _, limb in ipairs(source:GetChildren()) do
            hide(limb, rig)
        end
    end

    function S.syncUnusual()
        local ids = {}
        local seen = {}
        if S.multiUnusual then
            for _, uid in ipairs(S.multiUnusualIds) do
                if uid and not seen[uid] then
                    seen[uid] = true
                    ids[#ids + 1] = uid
                end
            end
        end
        if S.unusualId and not seen[S.unusualId] then
            seen[S.unusualId] = true
            ids[#ids + 1] = S.unusualId
        end
        local wantAny = #ids > 0 or S.hideOwnedUnusual or S.unusualId == false
        local rig = wantAny and rigModel() or nil
        local sig = table.concat(ids, ",") .. "|" .. (S.hideOwnedUnusual and "H" or "") .. "|" .. tostring(S.unusualId)

        if active and active.rig == rig and active.sig == sig then
            originalEffects(rig, active.original, active.preview)
            local allIntact = true
            for _, uid in ipairs(ids) do
                local parts = S.cosWorn[uid]
                if not (parts and parts[1] and parts[1]:IsDescendantOf(rig)) then
                    allIntact = false
                    break
                end
            end
            if allIntact then
                return
            end
        end
        if active and active.ids then
            for _, oldId in ipairs(active.ids) do
                cosRemove(oldId)
            end
        end
        active = nil
        for fx in pairs(hidden) do
            if fx.Parent then
                fx.Enabled = true
            end
        end
        table.clear(hidden)
        if not rig or not rig:FindFirstChildOfClass("Humanoid") then
            return
        end
        local original = S.equipOrig.UnusualSlot
        if original == nil then
            original = slotValue("UnusualSlot")
        end
        if S.hideOwnedUnusual or #ids > 0 or S.unusualId == false then
            originalEffects(rig, original)
        end
        local preview = {}
        local appliedIds = {}
        for _, uid in ipairs(ids) do
            local created, err = cosApply(uid, rig)
            if not created then
                local entry = Registry.TryGetById(uid)
                if entry and (requestedId ~= uid or requestedRig ~= rig) then
                    requestedId, requestedRig = uid, rig
                    ItemContent.Request(entry.Module, rig:FindFirstChildOfClass("Humanoid").RigType)
                end
                S.cosError = tostring(err)
            else
                S.cosWorn[uid] = created
                for _, part in ipairs(created) do
                    preview[part] = true
                end
                appliedIds[#appliedIds + 1] = uid
                if not table.find(S.cosWornOrder, uid) then
                    table.insert(S.cosWornOrder, uid)
                end
            end
        end
        active = { rig = rig, ids = appliedIds, sig = sig, original = original, preview = preview }
        if #appliedIds == #ids then
            requestedId, requestedRig = nil, nil
            S.cosError = ""
        end
    end
end

installEquipIntercept()

local function cosToggle(id)
    id = tonumber(id)
    if not id then
        return false, "bad id"
    end
    if not AddCosmetics then
        return false, "AddCosmetics module missing"
    end

    local slotKey = cosSlot[cosKindOf(id)]
    if slotKey == "CosmeticSlot_1" and Registry then
        local entry = Registry.TryGetById(id)
        local info = entry and need(entry.Module)
        if info and info.EquipInfo and info.EquipInfo.SlotType == "Unusual" then
            slotKey = "UnusualSlot"
        end
    end
    if slotKey == "UnusualSlot" then
        if S.multiUnusual then
            local idx = table.find(S.multiUnusualIds, id)
            if idx then
                table.remove(S.multiUnusualIds, idx)
                if S.unusualId == id then
                    S.unusualId = S.multiUnusualIds[1]
                end
                S.syncUnusual()
                return true, "removed from stack"
            else
                if S.unusualId and not table.find(S.multiUnusualIds, S.unusualId) then
                    table.insert(S.multiUnusualIds, S.unusualId)
                end
                table.insert(S.multiUnusualIds, id)
                S.syncUnusual()
                return true, "stacked (" .. tostring(#S.multiUnusualIds) .. ")"
            end
        end
        local remove = S.unusualId == id
        if remove and S.equipOrig[slotKey] ~= nil then
            restoreSlot(slotKey)
        elseif not remove and S.cosSetSlot then
            local ok, err = writeSlot(slotKey, id)
            if not ok then
                return false, err
            end
        elseif remove then
            S.unusualId = nil
        else
            S.unusualId = id
        end
        S.syncUnusual()
        return true, remove and "removed" or "selected"
    end

    if S.cosWorn[id] then
        cosRemove(id)
        if slotKey and slotValue(slotKey) == id then
            restoreSlot(slotKey)
        end
        return true, "removed"
    end

    local created, err = cosApply(id)
    if not created then
        return false, tostring(err)
    end

    S.cosWorn[id] = created
    S.cosWornOrder[#S.cosWornOrder + 1] = id
    S.cosWant[id] = true

    local note = "worn (" .. tostring(#created) .. " parts)"
    if slotKey and S.cosSetSlot then
        local okW = writeSlot(slotKey, id)
        if okW then
            note = note .. ", " .. slotKey .. " set"
        end
    end
    return true, note
end

local function cosWatch()
    S.syncUnusual()
    if next(S.cosWant) == nil then
        return
    end
    local rig = cosRig()
    if not rig then
        return
    end
    cosPrune()
    for id in pairs(S.cosWant) do
        if not S.cosWorn[id] then
            local created = cosApply(id)
            if created then
                S.cosWorn[id] = created
                S.cosWornOrder[#S.cosWornOrder + 1] = id
            end
        end
    end
end

local function trackSet(an)
    local set = {}
    for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
        set[tr] = true
    end
    return set
end

local function clearEmoteAura()
    if S.currentAuraCleanup then
        pcall(S.currentAuraCleanup)
        S.currentAuraCleanup = nil
    end
end

local function attachRootAura(auraId, rig)
    if not auraId or not RootAuras or type(RootAuras.Attach) ~= "function" then
        return nil
    end
    local okHas, has = pcall(function()
        return RootAuras.Has(auraId)
    end)
    if not okHas or not has then
        return nil
    end
    local lc = localChar()
    local root = (lc and (lc.PrimaryPart or (lc.Model and lc.Model:FindFirstChild("HumanoidRootPart"))))
        or (
            rig
            and (
                rig:FindFirstChild("HumanoidRootPart")
                or rig.PrimaryPart
                or rig:FindFirstChild("Torso")
                or rig:FindFirstChild("UpperTorso")
                or rig:FindFirstChildWhichIsA("BasePart", true)
            )
        )
    if not root then
        return nil
    end
    local okA, cleanup = pcall(function()
        return RootAuras.Attach(root, { auraId })
    end)
    if okA and type(cleanup) == "function" then
        return cleanup
    end
    return nil
end

local function attachEmoteAura(auraId)
    clearEmoteAura()
    S.currentAuraCleanup = attachRootAura(auraId, rigModel())
end
S.attachEmoteAura = attachEmoteAura

local pruneStalePose, poseStateWatch, stopCarry, playCarry, setCarrySlot, restoreCarrySlot

function S.syncEmoteSpeed()
    local owner = S.emoteOwner
    local stats = owner and owner.Movement and owner.Movement.MoveStats
    local speed = S.emoteSpeed
    if S.moveStats and S.moveStats.noEmoteSlow then
        speed = nil
    end
    if S.speedOwner and (stats ~= S.speedOwner or speed == nil) then
        S.speedOwner:SpeedChange("NSMWEmote", nil)
        S.speedOwner = nil
    end
    if stats and speed ~= nil and (stats ~= S.speedOwner or speed ~= S.appliedSpeed) then
        stats:SpeedChange("NSMWEmote", speed)
        S.speedOwner = stats
    end
    S.appliedSpeed = speed
end

function stopEmote()
    local lc = S.emoteOwner
    S.emoteOwner, S.emoteSpeed, S.emoteToken = nil, nil, nil
    local ok, err = pcall(S.syncEmoteSpeed)
    if not ok then
        say(err, "warn")
    end
    if S.emoteUpdConn then
        pcall(function()
            S.emoteUpdConn:Disconnect()
        end)
        S.emoteUpdConn = nil
    end
    clearEmoteAura()
    if S.emoteSetReg then
        S.emoteSetReg = false
        if lc and type(lc.DataRegistry) == "table" then
            pcall(function()
                if (lc.DataRegistry:Get("Emote") or 0) ~= 0 then
                    lc.DataRegistry:Set("Emote", 0)
                end
            end)
        end
    end
    if S.current then
        pcall(function()
            if S.current.Active ~= false then
                S.current:Deactivate()
            end
        end)
    end
    if S.emoteSetNum then
        S.emoteSetNum = false
        if lc and type(lc.DataRegistry) == "table" then
            pcall(function()
                lc.DataRegistry:Set("EmoteNum", 0)
            end)
        end
    end
    S.current = nil
    S.currentId = 0
    S.currentName = "-"
    return true
end

function pruneStalePose()
    local lc = localChar()
    if S.emoteOwner and (S.emoteOwner ~= lc or (S.currentId ~= 0 and S.current and S.current.Active == false)) then
        stopEmote()
    end
    if not lc then
        return false
    end
    local did = false
    if S.current and S.current.Character and S.current.Character ~= lc.Model then
        stopEmote()
        did = true
    end
    if S.carryCurrent and S.carryCurrent.Character and S.carryCurrent.Character ~= lc.Model then
        stopCarry()
        did = true
    end
    if did then
        say("pose dropped (character rebuilt)", "info")
    end
    return did
end

function poseStateWatch()
    if not S.stopEmoteOnState then
        return false
    end
    if not S.current and not S.carryCurrent then
        return false
    end
    local lc = localChar()
    if not lc then
        return false
    end
    local can, state = stateCanEmote(lc)
    if can ~= false then
        return false
    end
    local did = false
    if S.carryCurrent then
        stopCarry()
        did = true
    end
    if S.current then
        stopEmote()
        did = true
    end
    if did then
        say("pose stopped (" .. tostring(state) .. ")", "info")
    end
    return did, state
end

local function applyEmoteAnimSpeed()
    local mult = math.clamp(tonumber(S.emoteAnimSpeed) or 1.0, 0.25, 3.0)
    local handle = S.current
    if type(handle) == "table" and type(handle.Animations) == "table" then
        for _, tr in pairs(handle.Animations) do
            if typeof(tr) == "Instance" and tr:IsA("AnimationTrack") then
                pcall(function()
                    tr:AdjustSpeed(mult)
                end)
            end
        end
    end
    local an = animator()
    if an and S.currentId ~= 0 then
        for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
            if tr.Priority ~= Enum.AnimationPriority.Core and tr.Priority ~= Enum.AnimationPriority.Idle then
                pcall(function()
                    tr:AdjustSpeed(mult)
                end)
            end
        end
    end
end
S.applyEmoteAnimSpeed = applyEmoteAnimSpeed

local function syncAllBodyMods()
    local m = S.allBodyMod
    local anyOn = m.headless or m.korbloxRight or m.korbloxLeft
    local keep = {}
    if anyOn then
        local rigs = workspace:FindFirstChild("Rigs")
        local myRig = rigModel()
        if rigs then
            for _, r in ipairs(rigs:GetChildren()) do
                if r:IsA("Model") and r ~= myRig and Players:FindFirstChild(r.Name) then
                    local function hideOne(inst)
                        if not inst then
                            return
                        end
                        keep[inst] = true
                        if S.allBodyHidden[inst] == nil then
                            S.allBodyHidden[inst] = inst.Transparency
                        end
                        if inst.Transparency ~= 1 then
                            pcall(function()
                                inst.Transparency = 1
                            end)
                        end
                    end
                    if m.headless then
                        local hd = r:FindFirstChild("Head")
                        if hd and hd:IsA("BasePart") then
                            hideOne(hd)
                            for _, c in ipairs(hd:GetChildren()) do
                                if c:IsA("Decal") then
                                    hideOne(c)
                                end
                            end
                        end
                    end
                    if m.korbloxRight then
                        for _, n in ipairs({ "Right Leg", "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
                            local p = r:FindFirstChild(n)
                            if p and p:IsA("BasePart") then
                                hideOne(p)
                            end
                        end
                    end
                    if m.korbloxLeft then
                        for _, n in ipairs({ "Left Leg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }) do
                            local p = r:FindFirstChild(n)
                            if p and p:IsA("BasePart") then
                                hideOne(p)
                            end
                        end
                    end
                end
            end
        end
    end
    for inst, origT in pairs(S.allBodyHidden) do
        if not keep[inst] then
            if inst and inst.Parent then
                pcall(function()
                    inst.Transparency = origT
                end)
            end
            S.allBodyHidden[inst] = nil
        end
    end
end
S.syncAllBodyMods = syncAllBodyMods

local function pickSelectionNum(item)
    local sel = nil
    if ItemContent and type(ItemContent.Peek) == "function" then
        local okP, v = pcall(function()
            return ItemContent.Peek(item, "Selection")
        end)
        if okP and v then
            sel = v
        end
    end
    if not sel then
        sel = item:FindFirstChild("Selection")
    end
    if not sel then
        return nil
    end
    local nums = {}
    for _, ch in ipairs(sel:GetChildren()) do
        local n = tonumber(ch.Name)
        if n then
            nums[#nums + 1] = n
        end
    end
    if #nums == 0 then
        return 1
    end
    return nums[math.random(1, #nums)]
end

function playEmote(id, quiet)
    id = tonumber(id)
    if not id then
        return false, "bad id"
    end
    local lc = localChar()
    local rig = rigModel()
    local an = animator()
    if not lc then
        return false, "no character (join a round)"
    end
    if not rig then
        return false, "no rig"
    end
    if not an then
        return false, "no animator"
    end
    if not EmoteService then
        return false, "emote service missing"
    end
    if not ClientItemService then
        return false, "item service missing"
    end

    local item = nil
    local okItem, got = pcall(function()
        return ClientItemService:GetItemFromID(id)
    end)
    if okItem then
        item = got
    end
    if not item then
        return false, "no emote module for " .. tostring(id)
    end

    if isRagdolled() then
        if S.autoFixRag then
            clearRagdoll()
            task.wait(0.35)
        end
        if isRagdolled() then
            return false, "rig is ragdolled"
        end
    end

    local canEmote, state = stateCanEmote(lc)
    if canEmote == false then
        return false, "cannot emote while " .. tostring(state)
    end

    stopEmote()

    local token = {}
    S.emoteToken, S.emoteOwner = token, lc
    if S.carryCurrent and stopCarry then
        pcall(stopCarry)
    end
    local data = need(item)
    local speed = type(data) == "table" and data.EmoteInfo and tonumber(data.EmoteInfo.SpeedMult) or nil
    if not alive() or localChar() ~= lc then
        stopEmote()
        return false, "character changed"
    end

    local selNum = pickSelectionNum(item)
    if selNum and type(lc.DataRegistry) == "table" then
        pcall(function()
            lc.DataRegistry:Set("EmoteNum", selNum)
        end)
        S.emoteSetNum = true
    end

    local before = trackSet(an)
    local nativeHandled = false
    local okCall, handle = false, nil
    if type(lc.DataRegistry) == "table" then
        local okReg = pcall(function()
            lc.DataRegistry:Set("Emote", id)
        end)
        if okReg then
            S.emoteSetReg = true
            local animObj = lc.Animations
            if type(animObj) == "table" and type(animObj.Emote) == "table" then
                okCall, handle = true, animObj.Emote
                nativeHandled = true
            end
        end
    end
    if not okCall then
        okCall, handle = pcall(function()
            return EmoteService:SetEmote(lc.Model, item, false, lc, nil, rig)
        end)
    end
    if S.emoteToken ~= token then
        if okCall and handle and not nativeHandled then
            pcall(function()
                handle:Deactivate()
            end)
        end
        return false, "cancelled"
    end
    if not okCall or type(handle) ~= "table" then
        stopEmote()
        S.lastError = tostring(handle)
        return false, "SetEmote failed: " .. tostring(handle)
    end

    S.current = handle
    S.emoteSpeed = speed
    local okSpeed, speedErr = pcall(S.syncEmoteSpeed)
    if not okSpeed then
        stopEmote()
        return false, tostring(speedErr)
    end
    local appeared = false
    for _ = 1, 30 do
        task.wait(0.1)
        if S.emoteToken ~= token then
            return false, "cancelled"
        end
        if handle and type(handle.Animations) == "table" and next(handle.Animations) ~= nil then
            appeared = true
            break
        end
        for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
            if not before[tr] then
                appeared = true
                break
            end
        end
        if appeared then
            break
        end
    end

    if not appeared then
        stopEmote()
        S.lastError = "no animation track appeared"
        return false, "no animation track appeared"
    end

    S.currentId = id
    local entry = S.emoteById and S.emoteById[id]
    S.currentName = entry and entry.name or tostring(id)
    if speed then
        local mode = speed == 0 and "Stationary" or speed < 1 and "Slow" or "Mobile"
        S.currentName ..= string.format(" · %s (%g%%)", mode, speed * 100)
    end
    S.lastPlay = S.currentName
    S.playCount = S.playCount + 1
    S.lastError = ""

    local auraId = skinValue(id) or id
    attachEmoteAura(auraId)
    if (tonumber(S.emoteAnimSpeed) or 1) ~= 1 then
        pcall(applyEmoteAnimSpeed)
    end

    if not nativeHandled and type(handle.Update) == "function" then
        S.emoteUpdConn = RunService.Heartbeat:Connect(function(dt)
            if S.dead or S.current ~= handle or handle.Active == false then
                if S.emoteUpdConn then
                    pcall(function()
                        S.emoteUpdConn:Disconnect()
                    end)
                    S.emoteUpdConn = nil
                end
                return
            end
            pcall(function()
                handle:Update(dt)
            end)
        end)
    end

    if not quiet then
        say("playing " .. S.currentName)
    end
    return true, S.currentName
end

local function carryItems()
    if S.carryList then
        return S.carryList, S.carryById
    end
    local list, byId = {}, {}
    for id, entry in pairs(itemTable()) do
        if hasCategory(entry, "CarryAnimations") then
            local name = tostring(entry.Name or id)
            if ClientItemService then
                local ok, item = pcall(function()
                    return ClientItemService:GetItemFromID(id)
                end)
                if ok and item then
                    local ok2, nm = pcall(function()
                        return item.Name
                    end)
                    if ok2 and type(nm) == "string" and nm ~= "" then
                        name = nm
                    end
                end
            end
            list[#list + 1] = { id = id, name = name }
            byId[id] = list[#list]
        end
    end
    table.sort(list, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    S.carryList, S.carryById = list, byId
    return list, byId
end

local function carryRig()
    return rigModel()
end

local function carryTargetTag()
    if not S.carryPartner then
        return 0
    end
    local lc = localChar()
    local players = workspace:FindFirstChild("Players")
    if not lc or not players or not lc.Model then
        return 0
    end
    local myTag = lc.Tag
    local okPivot, myPos = pcall(function()
        return lc.Model:GetPivot().Position
    end)
    if not okPivot then
        return 0
    end
    local bestTag, bestDist = 0, nil
    for _, d in ipairs(players:GetChildren()) do
        local tag = d:GetAttribute("Tag")
        if tag ~= nil and tag ~= myTag and tag ~= 0 then
            local ok, pos = pcall(function()
                return d:GetPivot().Position
            end)
            if ok then
                local dist = (pos - myPos).Magnitude
                if not bestDist or dist < bestDist then
                    bestTag, bestDist = tag, dist
                end
            end
        end
    end
    return bestTag
end

function stopCarry()
    if S.carryUpdConn then
        pcall(function()
            S.carryUpdConn:Disconnect()
        end)
        S.carryUpdConn = nil
    end
    if S.carryAuraCleanup then
        pcall(S.carryAuraCleanup)
        S.carryAuraCleanup = nil
    end
    local h = S.carryCurrent
    S.carryCurrent = nil
    S.carryCurrentId = 0
    S.carryCurrentName = "-"
    if h then
        pcall(function()
            h:Deactivate()
        end)
    end
    return true
end

function playCarry(id, quiet)
    id = tonumber(id)
    if not id then
        return false, "bad id"
    end
    local lc = localChar()
    if not lc then
        return false, "no character (join a round)"
    end
    local rig = carryRig()
    if not rig then
        return false, "no rig"
    end
    if not CarryService then
        return false, "carry service missing"
    end
    if not ClientItemService then
        return false, "item service missing"
    end

    local okItem, item = pcall(function()
        return ClientItemService:GetItemFromID(id)
    end)
    if not okItem or not item then
        return false, "no carry module for " .. tostring(id)
    end

    if isRagdolled() then
        if S.autoFixRag then
            clearRagdoll()
            task.wait(0.35)
        end
        if isRagdolled() then
            return false, "rig is ragdolled"
        end
    end

    pcall(stopEmote)
    stopCarry()
    task.wait(0.12)

    local mode
    if S.carryMode == "carried" then
        mode = nil
    else
        mode = carryTargetTag()
    end
    local okCall, handle = pcall(function()
        return CarryService:SetCarry(lc.Model, item, false, lc, mode, rig)
    end)
    if not okCall then
        S.carryError = tostring(handle)
        return false, "SetCarry failed: " .. tostring(handle)
    end

    local want = (mode == nil) and "Carried" or "Carry"
    local appeared = false
    for _ = 1, 70 do
        task.wait(0.1)
        if type(handle) == "table" then
            local track = handle.Animations and handle.Animations[want]
            if track and (track.WeightCurrent or 0) > 0.5 then
                appeared = true
                break
            end
            if want == "Carry" and handle.CarryModel then
                appeared = true
                break
            end
        end
    end

    if not appeared then
        pcall(function()
            if type(handle) == "table" then
                handle:Deactivate()
            end
        end)
        S.carryError = "no carry animation appeared"
        return false, "no carry animation appeared"
    end

    S.carryCurrent = handle
    S.carryCurrentId = id
    local _, byId = carryItems()
    local entry = byId and byId[id]
    S.carryCurrentName = (type(entry) == "table" and entry.name) or tostring(id)
    S.carryError = ""

    local auraId = skinValue(id) or id
    S.carryAuraCleanup = attachRootAura(auraId, rig)
    if type(handle) == "table" and type(handle.Update) == "function" then
        S.carryUpdConn = RunService.Heartbeat:Connect(function(dt)
            if S.dead or S.carryCurrent ~= handle or handle.Active == false then
                if S.carryUpdConn then
                    pcall(function()
                        S.carryUpdConn:Disconnect()
                    end)
                    S.carryUpdConn = nil
                end
                return
            end
            pcall(function()
                handle:Update(dt)
            end)
        end)
    end

    if not quiet then
        say("carry " .. S.carryCurrentName)
    end
    return true, S.carryCurrentName
end

function setCarrySlot(id)
    id = tonumber(id)
    if not id then
        return false, "bad id"
    end
    if not writeSlot("CarryAnimationSlot", id) then
        return false, "slot write failed"
    end
    S.carrySlotWrote = id
    local mirrored = carryRegSync()
    return true, "CarryAnimationSlot set" .. (mirrored and " + carry mirrored" or "")
end

function restoreCarrySlot()
    local ok = restoreSlot("CarryAnimationSlot")
    if not ok then
        return false, "nothing to restore"
    end
    S.carrySlotWrote = nil

    local back = select(1, carryRegRestore())
    return true, "slot restored" .. (back and " + carry restored" or "")
end

local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local ok, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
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
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    say("ui/lib.luau unavailable (load through loader.luau)", "error")
    return nil
end
G.NSMW_GUI = guiLib

pcall(function()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return
    end
    for _, ch in ipairs(pg:GetChildren()) do
        if
            ch:IsA("ScreenGui")
            and (
                ch.Name == "NSMW_EvadeUI"
                or ch.Name == "NSMW_EvadeESP"
                or ch.Name == "NSMW_ESP_Tag"
                or ch.Name == "DepsoImGui"
            )
        then
            pcall(function()
                ch:Destroy()
            end)
        end
    end
end)
pcall(function()
    local oldHl = workspace:FindFirstChild("NSMW_EvadeHL")
    if oldHl then
        oldHl:Destroy()
    end
end)

local gui = guiLib.new({
    title = "NSMW  ·  Evade",
    config_path = "nsmw_evade_ui",
    on_unload = function()
        if S.teardown then
            S.teardown(true)
        end
    end,
})
S.window = gui

local T = {}
local filtered = nil

local function buildUI()
    T.Emotes = gui:create_tab("Emotes", "file:emotes", "COSMETICS")
    T.Carry = gui:create_tab("Carry", "file:player", "COSMETICS")
    T.Cos = gui:create_tab("Cosmetics", "file:cosmetics", "COSMETICS")
    T.Avatar = gui:create_tab("Avatar", "file:player", "COSMETICS")
    S.cfg, S.uiChk = {}, {}
    local okAvatar, avatar = pcall(loadAvatar)
    if okAvatar then
        S.avatar = avatar
        avatar.controls(T.Avatar, function(text)
            gui:notify({ title = "Avatar", text = text })
        end)
    else
        T.Avatar:create_group("Avatar"):create_label({ title = "Unavailable", text = tostring(avatar) })
    end
    do
        local gAllBody = T.Avatar:create_group("Body Modifiers (All Players)", "left")
        S.allBodyChk = {}
        S.allBodyChk.headless = gAllBody:create_toggle({
            title = "Headless (All Players)",
            default = S.allBodyMod.headless,
            callback = function(on)
                S.allBodyMod.headless = on and true or false
                if S.syncAllBodyMods then
                    pcall(S.syncAllBodyMods)
                end
            end,
        })
        S.allBodyChk.korbloxRight = gAllBody:create_toggle({
            title = "Right Korblox (All Players)",
            default = S.allBodyMod.korbloxRight,
            callback = function(on)
                S.allBodyMod.korbloxRight = on and true or false
                if S.syncAllBodyMods then
                    pcall(S.syncAllBodyMods)
                end
            end,
        })
        S.allBodyChk.korbloxLeft = gAllBody:create_toggle({
            title = "Left Korblox (All Players)",
            default = S.allBodyMod.korbloxLeft,
            callback = function(on)
                S.allBodyMod.korbloxLeft = on and true or false
                if S.syncAllBodyMods then
                    pcall(S.syncAllBodyMods)
                end
            end,
        })
    end
    T.Inv = gui:create_tab("Inventory", "file:bag", "COSMETICS")
    T.Vis = gui:create_tab("Visuals", "file:visual", "GAMEPLAY")
    T.Auto = gui:create_tab("Automation", "file:bolt", "GAMEPLAY")
    T.Move = gui:create_tab("Movement", "file:flame", "GAMEPLAY")
    T.Event = gui:create_tab("Event", "file:star", "GAMEPLAY")

    local function section(tab, title)
        return tab:create_group(title)
    end

    local function ensureGroup(parent)
        if type(parent) == "table" and parent.create_label then
            return parent
        end
        if type(parent) == "table" and parent.create_group then
            parent._statusGroup = parent._statusGroup or parent:create_group("Status", "left")
            return parent._statusGroup
        end
        return nil
    end

    local function rawContainer(x)
        if type(x) == "table" and x.box then
            return x.box
        end
        if typeof(x) == "Instance" then
            return x
        end
        local g = ensureGroup(x)
        return g and g.box or x
    end

    local inlineGroups = {}
    local function nextOrd(host)
        return #host:GetChildren()
    end

    local function textLabel(parent, initial, title)
        local g = ensureGroup(parent)
        if g then
            local w = g:create_label({ title = title, text = tostring(initial or "") })
            return w,
                function(t)
                    pcall(function()
                        w:set_text(tostring(t))
                    end)
                end
        end
        local host = rawContainer(parent)
        local lbl = Instance.new("TextLabel")
        lbl.BackgroundTransparency = 1
        gui:style_inline(lbl)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Size = UDim2.new(1, 0, 0, 18)
        lbl.AutomaticSize = Enum.AutomaticSize.Y
        lbl.TextWrapped = true
        lbl.Text = tostring(initial or "")
        lbl.LayoutOrder = nextOrd(host)
        lbl.Parent = host
        return lbl,
            function(t)
                pcall(function()
                    lbl.Text = tostring(t)
                end)
            end
    end

    local function btnIn(frame, _, cfg)
        local host = rawContainer(frame)
        local b = Instance.new("TextButton")
        b.TextTruncate = Enum.TextTruncate.AtEnd
        b.Text = tostring(cfg.Text or "Action")
        b.Size = cfg.Size or UDim2.fromOffset(96, 26)
        b.LayoutOrder = cfg.LayoutOrder or nextOrd(host)
        gui:style_inline(b)
        if cfg.Callback then
            b.Activated:Connect(function()
                cfg.Callback(b)
            end)
        end
        b.Parent = host
        if inlineGroups[host] then
            inlineGroups[host]:index_inline(b, cfg.Title or b.Text)
        end
        return b, b
    end

    local function btn(parent, cfg)
        local g = ensureGroup(parent)
        if g then
            local w
            w = g:create_button({
                title = tostring(cfg.Text or "Action"),
                button_text = cfg.Text:match("^%S+"),
                callback = function()
                    if cfg.Callback then
                        cfg.Callback(w)
                    end
                end,
            })
            return w, w
        end
        return btnIn(parent, nil, cfg)
    end

    local function inputIn(frame, _, cfg)
        local host = rawContainer(frame)
        local tb = Instance.new("TextBox")
        tb.PlaceholderText = tostring(cfg.PlaceHolder or cfg.Placeholder or "")
        tb.Text = tostring(cfg.Value or "")
        tb.TextXAlignment = Enum.TextXAlignment.Left
        tb.ClearTextOnFocus = false
        tb.Size = cfg.Size or UDim2.new(1, 0, 0, 28)
        local group = ensureGroup(frame)
        tb.LayoutOrder = cfg.LayoutOrder or (group and group._nextOrder() or nextOrd(host))
        gui:style_inline(tb)
        if cfg.Callback then
            tb:GetPropertyChangedSignal("Text"):Connect(function()
                cfg.Callback(tb, tb.Text)
            end)
        end
        tb.Parent = host
        group = group or inlineGroups[host]
        group:index_inline(tb, tb.PlaceholderText)
        return tb, tb
    end

    local function chk(parent, cfg)
        local g = ensureGroup(parent)
        local w
        w = g:create_toggle({
            title = tostring(cfg.Label or "Toggle"),
            description = cfg.Description,
            default = cfg.Value == true,
            callback = function(v)
                if S.muting then
                    return
                end
                if cfg.Callback then
                    cfg.Callback(w, v)
                end
            end,
        })
        return w, w
    end

    local function sld(parent, cfg)
        local g = ensureGroup(parent)
        local fmtStr = tostring(cfg.Format or "%.0f")
        local rounding = fmtStr:find("%.2f", 1, true) and 2 or fmtStr:find("%.1f", 1, true) and 1 or 0
        local w
        w = g:create_slider({
            title = tostring(cfg.Label or "Slider"),
            min = cfg.MinValue or 0,
            max = cfg.MaxValue or 100,
            default = cfg.Value or cfg.MinValue or 0,
            rounding = rounding,
            callback = function(v)
                if S.muting then
                    return
                end
                if cfg.Callback then
                    cfg.Callback(w, v)
                end
            end,
        })
        return w, w
    end

    local function setTicked(proxy, v)
        if not (proxy and proxy.set_value) then
            return
        end
        local prev = S.muting
        S.muting = true
        pcall(function()
            proxy:set_value(v and true or false, true)
        end)
        S.muting = prev
    end

    local function hbox(parent, height, gap, navigation)
        local box = rawContainer(parent)
        local f = Instance.new("Frame")
        f.Name = "HBox"
        f.BackgroundTransparency = 1
        height = math.max(height or 0, UserInputService.TouchEnabled and 44 or 34)
        gap = gap or 6
        f.Size = UDim2.new(1, 0, 0, height)
        f.LayoutOrder = parent._nextOrder()
        inlineGroups[f] = parent
        f.Parent = box
        local l = Instance.new("UIGridLayout")
        l.SortOrder = Enum.SortOrder.LayoutOrder
        l.CellPadding = UDim2.fromOffset(gap, gap)
        l.Parent = f
        local function resize()
            local n = math.max(1, #f:GetChildren() - 1)
            local cols = parent:inner_width() >= n * (navigation and 104 or 124) + (n - 1) * gap and n
                or navigation and 2
                or 1
            l.CellSize = UDim2.new(1 / cols, -math.ceil((cols - 1) * gap / cols), 0, height)
            f.Size = UDim2.new(1, 0, 0, (height + gap) * math.ceil(n / cols) - gap)
        end
        f.ChildAdded:Connect(resize)
        f:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
        resize()
        return f
    end

    local function dashboard(tab, title, names)
        tab:set_single_column(true)
        local top = tab:create_group({ title = title, icon = "layers" })
        local row = hbox(top, nil, nil, true)
        top._row(10).LayoutOrder = 999
        row.LayoutOrder = 1000
        local buttons, pages = {}, {}
        local current = names[1]
        local function selectPage(name)
            gui:close_all_dropdowns()
            current = name
            for key, button in pairs(buttons) do
                gui:select_inline(button, key == name)
            end
            for group, key in pairs(pages) do
                group.card.Visible = key == name
            end
            if S.refreshSoon then
                S.refreshSoon()
            end
        end
        for i, name in ipairs(names) do
            buttons[name] = btnIn(row, tab, {
                Text = name,
                LayoutOrder = i,
                Callback = function()
                    selectPage(name)
                end,
            })
            gui:select_inline(buttons[name], name == current)
        end
        local function page(name, heading, fold)
            assert(buttons[name], name)
            local group = tab:create_group({ title = heading or name, fold_below = fold })
            pages[group] = name
            group.card.Visible = current == name
            group.reveal = function()
                selectPage(name)
            end
            return group
        end
        return top, page
    end

    local function metrics(group, titles)
        local row = group._row(50)
        row.LayoutOrder = -10
        local values = {}
        for i, title in ipairs(titles) do
            for line = 1, 2 do
                local label = Instance.new("TextLabel")
                label.BackgroundTransparency = 1
                label.Size = UDim2.new(1 / #titles, -4, 0, 21)
                label.Position = UDim2.new((i - 1) / #titles, 2, 0, (line - 1) * 21)
                label.TextTruncate = Enum.TextTruncate.AtEnd
                label.Text = line == 1 and title or "—"
                gui:style_inline(label, line == 2)
                label.Parent = row
                if line == 2 then
                    values[i] = label
                end
            end
        end
        return function(...)
            for i, label in ipairs(values) do
                local value = tostring(select(i, ...) or "—")
                if label.Text ~= value then
                    label.Text = value
                end
            end
        end
    end

    local function progressBar(group, title)
        local row = group._row(title and 37 or 22)
        local percent
        if title then
            local label = Instance.new("TextLabel")
            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, -68, 0, 18)
            label.Text, label.TextXAlignment = title, Enum.TextXAlignment.Left
            gui:style_inline(label)
            label.Parent = row
            percent = label:Clone()
            percent.Size = UDim2.fromOffset(68, 18)
            percent.Position = UDim2.new(1, -68, 0, 0)
            percent.TextXAlignment = Enum.TextXAlignment.Right
            gui:style_inline(percent, true)
            percent.Parent = row
        end
        local track = Instance.new("Frame")
        track.Position = UDim2.fromOffset(0, title and 24 or 6)
        track.Size = UDim2.new(1, 0, 0, 6)
        track.BackgroundTransparency, track.BorderSizePixel, track.ZIndex = 0.8, 0, 4
        track.Parent = row
        local fill = Instance.new("TextLabel")
        fill.Text, fill.BorderSizePixel, fill.ZIndex = "", 0, 5
        fill.Parent = track
        Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)
        Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)
        gui:select_inline(fill, true)
        return function(ratio)
            row.Visible = ratio ~= nil
            local value = math.clamp(ratio or 0, 0, 1)
            fill.Size = UDim2.fromScale(value, 1)
            if percent then
                percent.Text = string.format("%.2f%%", value * 100)
            end
        end
    end

    local saved = { favorites = {}, outfits = {} }
    local saveCollection
    do
        local http = game:GetService("HttpService")
        local path = "nsmw_evade_collection_" .. LP.UserId .. ".json"
        local readable = type(isfile) == "function" and type(readfile) == "function"
        local ok = readable
            and pcall(function()
                if not isfile(path) then
                    return
                end
                local data = http:JSONDecode(readfile(path))
                assert(type(data.favorites) == "table" and type(data.outfits) == "table")
                for _, outfit in pairs(data.outfits) do
                    assert(type(outfit) == "table" and type(outfit.ids) == "table" and type(outfit.tag) == "string")
                    for _, id in ipairs(outfit.ids) do
                        assert(type(id) == "number")
                    end
                end
                saved = data
            end)
        function saveCollection()
            if
                not ok
                or not pcall(function()
                    writefile(path, http:JSONEncode(saved))
                end)
            then
                gui:notify({
                    type = "warning",
                    title = "Collection",
                    text = "Session only: could not safely save " .. path,
                })
            end
        end
    end

    local function toggleFavorite(id)
        local key = tostring(id)
        saved.favorites[key] = not saved.favorites[key] or nil
        saveCollection()
    end

    local function buildCollection(tab, kind)
        local emotes, carry = tab == T.Emotes, tab == T.Carry
        local cosmetics = tab == T.Cos
        tab:set_single_column(true)
        local rackGroup = tab:create_group({ title = cosmetics and "Current outfit" or "Loadout", icon = "layers" })
        local collection = tab:create_group("Collection", "left", "collection")
        local slots = table.create(6, 0)
        local assigning, playing, filter, page = nil, nil, "All", 1
        local slotButtons, filters, cells = {}, {}, {}
        local h = UserInputService.TouchEnabled and 44 or 34
        local function widget(parent, class, name, text, accent)
            local obj = Instance.new(class)
            obj.Name, obj.Text, obj.Size = name, text, UDim2.fromOffset(0, h)
            obj.BackgroundTransparency = 1
            obj.TextTruncate = Enum.TextTruncate.AtEnd
            gui:style_inline(obj, accent)
            obj.Parent = parent
            return obj
        end
        local function button(parent, name, title, action)
            local b = widget(parent, "TextButton", name, title)
            b.Activated:Connect(action)
            return b
        end
        local function headerNote(group)
            local note = widget(group._head, "TextLabel", "Hint", "", true)
            local inset = cosmetics and group == rackGroup and 152 or 120
            note.Position, note.Size = UDim2.fromOffset(inset, 0), UDim2.new(1, -inset - 34, 1, 0)
            note.TextXAlignment, note.TextSize = Enum.TextXAlignment.Right, 12
            return note
        end
        local slotHint, count = headerNote(rackGroup), headerNote(collection)
        local rack = rackGroup._row(h)
        local render
        if cosmetics then
            local options, keys = {}, {}
            for _, k in ipairs(cosKinds) do
                table.insert(options, k.label)
                keys[k.label] = k.key
            end
            collection:create_dropdown({
                title = "Category",
                options = options,
                default = options[1],
                callback = function(label)
                    if not keys[label] or keys[label] == S.cosKind then
                        return
                    end
                    S.cosKind, S.cosList, page = keys[label], nil, 1
                    S.cosPendingRender = true
                end,
            })
        end
        local toolbar = collection._row(h + 10)
        local search = widget(toolbar, "TextBox", kind .. "Search", "")
        search.PlaceholderText, search.ClearTextOnFocus = "Search " .. kind:lower(), false
        search.TextXAlignment = Enum.TextXAlignment.Left
        collection:index_inline(search, search.PlaceholderText)
        local grid = collection._row(0)
        local footer = collection._row(h)
        local status = widget(footer, "TextLabel", "Playback", "", true)
        status.TextXAlignment = Enum.TextXAlignment.Left
        local pager = widget(footer, "TextLabel", "Page", "")
        local busy = false
        local equippedCarry, wornSignature, wornButtons = nil, nil, {}
        local function equipped(id)
            if emotes then
                return table.find(slots, id)
            end
            if carry then
                return equippedCarry == id
            end
            return S.cosWorn[id] ~= nil
        end
        local function matchesFilter()
            local list = emotes and ensureIndex() or carry and carryItems() or cosIndex(S.cosKind)
            local query = search.Text:lower():match("^%s*(.-)%s*$")
            local matches = {}
            for _, entry in ipairs(list) do
                if filter == "Favorites" and not saved.favorites[tostring(entry.id)] then
                    continue
                end
                if filter == "Owned" and not realOwned(entry.id) then
                    continue
                end
                if filter == "Equipped" and not equipped(entry.id) then
                    continue
                end
                if entry.name:lower():find(query, 1, true) then
                    table.insert(matches, entry)
                end
            end
            return matches
        end
        if emotes then
            filtered = matchesFilter
        end
        local function choose(id)
            if busy then
                return
            end
            local slot = assigning
            busy = true
            local ran, ok, why
            if carry then
                ran, ok, why = pcall(playCarry, id)
            elseif cosmetics then
                ran, ok, why = pcall(cosToggle, id)
            elseif slot then
                ran, ok, why = pcall(setSlot, slot, id)
            else
                ran, ok, why = pcall(playEmote, id)
            end
            busy = false
            if not alive() then
                return
            end
            if not ran or not ok then
                local reason = tostring(ran and why or ok)
                say(reason, "warn")
                gui:notify({ type = "warning", title = kind, text = reason })
            elseif slot then
                if assigning == slot then
                    assigning = nil
                end
                gui:notify({ type = "success", title = "Loadout", text = tostring(why) })
            end
            S.refreshSoon()
        end
        local function control(title, action)
            local b = button(rack, "Control", title, function()
                if busy then
                    return
                end
                busy = true
                local ran, ok, why = pcall(action)
                busy = false
                if not ran or ok == false then
                    gui:notify({ type = "warning", title = kind, text = tostring(ran and why or ok) })
                end
                S.refreshSoon()
            end)
            table.insert(slotButtons, b)
        end
        local function currentCarry(fn)
            if S.carryCurrentId == 0 then
                return false, "Play a carry first"
            end
            return fn(S.carryCurrentId)
        end
        if emotes then
            for i = 1, 6 do
                slotButtons[i] = button(rack, "Slot" .. i, "", function()
                    if assigning == i then
                        assigning = nil
                    else
                        assigning = i
                    end
                    render()
                end)
            end
        elseif carry then
            control("Carrier pose", function()
                S.carryMode = "carry"
            end)
            control("Carried pose", function()
                S.carryMode = "carried"
            end)
            control("Set slot", function()
                return currentCarry(setCarrySlot)
            end)
            control("Restore slot", restoreCarrySlot)
            control("Re-apply", function()
                return currentCarry(playCarry)
            end)
            control("Stop", stopCarry)
        else
            control("Clear all", cosClearAll)
            control("Re-apply", function()
                local ids = table.clone(S.cosWornOrder)
                cosClearAll()
                local failed = 0
                for _, id in ipairs(ids) do
                    if not cosToggle(id) then
                        failed += 1
                    end
                    task.wait(0.05)
                end
                if failed > 0 then
                    return false, failed .. " items could not be applied"
                end
            end)
        end
        for i, title in ipairs({ "All", "Owned", "Favorites", "Equipped" }) do
            filters[i] = button(toolbar, title, title, function()
                filter, page = title, 1
                render()
            end)
        end
        for i = 1, 8 do
            local cell = {}
            local b = button(grid, kind .. i, "", function()
                if cell.id then
                    choose(cell.id)
                end
            end)
            cell.button = b
            cell.star = button(grid, "Favorite" .. i, "☆", function()
                if cell.id then
                    toggleFavorite(cell.id)
                    render()
                end
            end)
            cell.title = widget(b, "TextLabel", "ItemName", "")
            cell.title.TextXAlignment, cell.title.TextSize = Enum.TextXAlignment.Left, 14
            cell.badge = widget(b, "TextLabel", "Badge", "", true)
            cell.badge.Position, cell.badge.Size = UDim2.new(1, -70, 0, 0), UDim2.new(0, 64, 1, 0)
            cell.badge.TextXAlignment, cell.badge.TextSize = Enum.TextXAlignment.Right, 12
            cells[i] = cell
        end
        local empty = widget(grid, "TextLabel", "Empty", "No matching " .. kind:lower())
        empty.Size = UDim2.new(1, 0, 0, h)
        local stop = button(footer, "Stop", "Stop", function()
            stopEmote()
            S.refreshSoon()
        end)
        local prev = button(footer, "Previous", "Prev", function()
            page -= 1
            render()
        end)
        local nextPage = button(footer, "Next", "Next", function()
            page += 1
            render()
        end)
        local function place(obj, x, y, w, height)
            obj.Position, obj.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, height or h)
        end
        local function tile(obj, index, columns, width, height)
            local step = (width + 6) / columns
            place(obj, (index - 1) % columns * step, math.floor((index - 1) / columns) * (height + 6), step - 6, height)
        end
        local width = 0
        render = function()
            if width < 208 or gui._unloaded then
                return
            end
            local narrow = width < 440
            local columns = narrow and 1 or 2
            local perPage = columns * 4
            local cellH = math.max(h, 42)
            local stack = width < 530
            local filterCols = width < 340 and 2 or 4
            local filterY = stack and h + 6 or 0
            toolbar.Size = UDim2.new(1, 0, 0, filterY + (h + 6) * (4 / filterCols) + 4)
            local filterWidth = stack and width or 344
            place(search, 0, 0, stack and width or width - filterWidth - 6)
            for i, b in ipairs(filters) do
                local step = (filterWidth + 6) / filterCols
                place(
                    b,
                    width - filterWidth + (i - 1) % filterCols * step,
                    filterY + math.floor((i - 1) / filterCols) * (h + 6),
                    step - 6
                )
                gui:select_inline(b, b.Text == filter)
            end
            local results = matchesFilter()
            if emotes then
                local _, byId = ensureIndex()
                local slotCols = width >= 624 and 6 or width >= 330 and 3 or 2
                slotHint.Text = assigning and "Reselect to cancel" or "Select slot to assign"
                rack.Size = UDim2.new(1, 0, 0, (h + 6) * (6 / slotCols) - 6)
                for i, b in ipairs(slotButtons) do
                    tile(b, i, slotCols, width, h)
                    local id = slots[i]
                    b.Text = i .. " · " .. (byId[id] and byId[id].name or id > 0 and tostring(id) or "Empty")
                    gui:select_inline(b, assigning == i)
                end
            elseif carry then
                local entry = S.carryById and S.carryById[equippedCarry]
                slotHint.Text = entry and ((narrow and "" or "Equipped · ") .. entry.name) or "Empty slot"
                local cols = narrow and 2 or 4
                rack.Size = UDim2.new(1, 0, 0, (h + 6) * (1 + 4 / cols) - 6)
                for i, b in ipairs(slotButtons) do
                    if i <= 2 then
                        tile(b, i, 2, width, h)
                        gui:select_inline(b, S.carryMode == (i == 1 and "carry" or "carried"))
                    else
                        tile(b, i - 2 + cols, cols, width, h)
                        b.Interactable = i == 4 or playing ~= nil
                        b.TextTransparency = b.Interactable and 0 or 0.55
                    end
                end
            else
                local worn = S.cosWornOrder
                slotHint.Text = #worn .. " worn"
                rack.Size = UDim2.new(1, 0, 0, (h + 6) * (1 + math.ceil(#worn / columns)) - 6)
                for i, b in ipairs(slotButtons) do
                    tile(b, i, 2, width, h)
                end
                for i, id in ipairs(worn) do
                    if not wornButtons[i] then
                        wornButtons[i] = button(rack, "Remove" .. i, "", function()
                            local current = S.cosWornOrder[i]
                            if current then
                                choose(current)
                            end
                        end)
                    end
                    local item = itemTable()[id]
                    wornButtons[i].Text = "×  " .. (item and item.Name or tostring(id))
                    tile(wornButtons[i], i + columns, columns, width, h)
                end
                for i, b in ipairs(wornButtons) do
                    b.Visible = i <= #worn
                end
            end
            local pages = math.max(1, math.ceil(#results / perPage))
            page = math.clamp(page, 1, pages)
            count.Text = assigning and ("Assign to slot " .. assigning)
                or (#results .. (#results == 1 and " item" or " items"))
            empty.Visible = #results == 0
            local rows = math.clamp(math.ceil(#results / columns), 1, 4)
            grid.Size = UDim2.new(1, 0, 0, rows * (cellH + 6) + 4)
            for i, cell in ipairs(cells) do
                local entry = i <= perPage and results[(page - 1) * perPage + i] or nil
                local id = entry and entry.id
                cell.id, cell.button.Visible, cell.star.Visible = id, id ~= nil, id ~= nil
                if not id then
                    continue
                end
                local step = (width + 6) / columns
                local x, y = (i - 1) % columns * step, math.floor((i - 1) / columns) * (cellH + 6)
                local starW = UserInputService.TouchEnabled and 44 or 34
                place(cell.star, x, y, starW, cellH)
                place(cell.button, x + starW + 2, y, step - starW - 8, cellH)
                local favorite = saved.favorites[tostring(id)] == true
                cell.star.Text = favorite and "★" or "☆"
                gui:select_inline(cell.star, favorite)
                local slot = equipped(id)
                local active = playing == id
                cell.title.Text = entry.name
                cell.badge.Text = active and "Playing"
                    or slot and (emotes and "Slot " .. slot or "Equipped")
                    or realOwned(id) and "Owned"
                    or "Local"
                cell.title.Position, cell.title.Size = UDim2.fromOffset(6, 0), UDim2.new(1, -76, 1, 0)
                cell.title.TextColor3 = cell.button.TextColor3
                cell.badge.TextTransparency = (active or slot) and 0 or 0.25
            end
            local y = narrow and pages > 1 and h + 6 or 0
            footer.Size = UDim2.new(1, 0, 0, h + y)
            local edge = (narrow or pages == 1) and width or width - 218
            status.Text = cosmetics and (S.cosError ~= "" and S.cosError or "Select to wear or remove")
                or playing and ("Playing · " .. (carry and S.carryCurrentName or S.currentName))
                or "Select to play"
            stop.Visible = emotes and playing ~= nil
            place(status, 0, 0, edge - (stop.Visible and 66 or 0))
            place(stop, edge - 58, 0, 58)
            local x = narrow and (width - 208) / 2 or width - 208
            place(prev, x, y, 58)
            place(pager, x + 58, y, 92)
            place(nextPage, x + 150, y, 58)
            pager.Text = page .. " / " .. pages
            prev.Visible, pager.Visible, nextPage.Visible = pages > 1, pages > 1, pages > 1
            prev.Interactable, nextPage.Interactable = page > 1, page < pages
            prev.TextTransparency, nextPage.TextTransparency = page > 1 and 0 or 0.55, page < pages and 0 or 0.55
        end
        local function resize()
            local w = collection:inner_width()
            if width == w or w < 208 then
                return
            end
            if width >= 440 and w < 440 then
                page = 2 * page - 1
            elseif width < 440 and w >= 440 then
                page = math.ceil(page / 2)
            end
            width = w
            render()
        end
        collection.card:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
        rackGroup.box:GetPropertyChangedSignal("Visible"):Connect(function()
            if rackGroup.folded and assigning then
                assigning = nil
                render()
            end
        end)
        search:GetPropertyChangedSignal("Text"):Connect(function()
            page = 1
            render()
        end)
        resize()

        local lastOwned, lastMode, lastUnlock
        if not emotes then
            return function()
                local active = carry and S.carryCurrentId ~= 0 and S.carryCurrentId or nil
                local slot = carry and slotValue("CarryAnimationSlot") or nil
                if cosmetics then
                    cosPrune()
                end
                local signature = cosmetics and table.concat(S.cosWornOrder, ",") or nil
                if
                    not (carry and S.carryPendingRender or cosmetics and S.cosPendingRender)
                    and lastOwned == S.ownedSet
                    and lastUnlock == S.unlockOn
                    and active == playing
                    and slot == equippedCarry
                    and lastMode == S.carryMode
                    and signature == wornSignature
                then
                    return
                end
                lastOwned, lastUnlock, playing = S.ownedSet, S.unlockOn, active
                lastMode, equippedCarry, wornSignature = S.carryMode, slot, signature
                render()
                if carry then
                    S.carryPendingRender = false
                else
                    S.cosPendingRender = false
                end
            end
        end
        local controls = section(tab, "Controls")
        local function action(title, caption, callback)
            controls:create_button({ title = title, button_text = caption, callback = callback })
        end
        action("Play only", "Cancel slot", function()
            assigning = nil
            render()
        end)
        action("Re-apply emote", "Re-apply", function()
            if S.currentId ~= 0 and not busy then
                local ok, why = playEmote(S.currentId)
                if not ok then
                    say(why, "warn")
                end
                S.refreshSoon()
            end
        end)
        action("Fix ragdoll", "Fix", function()
            local ok, why = clearRagdoll()
            say("ragdoll: " .. tostring(why), ok and "info" or "warn")
            S.refreshSoon()
        end)
        action("Refresh items", "Refresh", function()
            S.emoteList, S.emoteById = nil, nil
            ensureIndex()
            refreshOwned()
            S.pendingRender = true
            S.refreshSoon()
        end)
        chk(controls, {
            Label = "Stop the local emote/carry when the game state forbids it (knock, ragdoll, carried)",
            Value = S.stopEmoteOnState,
            Callback = function(_, v)
                S.stopEmoteOnState = v
            end,
        })
        sld(controls, {
            Label = "Emote animation speed",
            Value = S.emoteAnimSpeed,
            MinValue = 0.25,
            MaxValue = 3.0,
            Format = "%.2fx",
            Callback = function(_, v)
                S.emoteAnimSpeed = v
                if S.applyEmoteAnimSpeed then
                    pcall(S.applyEmoteAnimSpeed)
                end
            end,
        })

        return function(lo)
            local active = S.currentId ~= 0 and S.currentId or nil
            local changed = S.pendingRender or active ~= playing or lastOwned ~= S.ownedSet
            for i = 1, 6 do
                local id = lo and tonumber(lo["EmoteSlot_" .. i]) or 0
                if slots[i] ~= id then
                    slots[i], changed = id, true
                end
            end
            if not changed then
                return
            end
            playing, lastOwned = active, S.ownedSet
            render()
            S.pendingRender = false
        end
    end

    local refreshEmotes = buildCollection(T.Emotes, "Emotes")
    local _, setStatus = textLabel(T.Emotes, "waiting for a round", "Round")
    local _, setStatus2 = textLabel(T.Emotes, "-", "Playback")
    local _, setHint = textLabel(T.Emotes, "-", "Emote list")
    local refreshCarry = buildCollection(T.Carry, "Carry")
    local carryOpt = T.Carry:create_group({ title = "Carry options", fold_below = 600 })
    carryOpt:create_button({
        title = "Refresh carry animations",
        button_text = "Refresh",
        callback = function()
            S.carryList, S.carryById = nil, nil
            S.carryPendingRender = true
            S.refreshSoon()
        end,
    })
    chk(carryOpt, {
        Label = "Preview with nearest player (resets on Stop)",
        Value = false,
        Callback = function(_, v)
            S.carryPartner = v
        end,
    })

    chk(carryOpt, {
        Label = "Use carry selected in game inventory",
        Value = true,
        Callback = function(_, v)
            S.carryRegOn = v
            if not v then
                pcall(carryRegRestore)
            else
                pcall(carryRegSync)
            end
            S.refreshSoon()
        end,
    })

    local refreshCos = buildCollection(T.Cos, "Cosmetics")
    local function wornName(id)
        local t = itemTable()
        local e = t and t[id]
        return (e and e.Name) or tostring(id)
    end

    local tagSection = T.Cos:create_group({ title = "Display name (local)", fold_below = 600 })
    local tagBox = inputIn(tagSection, T.Cos, {
        PlaceHolder = "empty = real display name",
        Value = S.tagText,
        Size = UDim2.new(1, 0, 0, 28),
        Callback = function(_, v)
            S.tagText = tostring(v or "")
            tagTextUpdate()
            S.refreshSoon()
        end,
    })

    do
        local gUn = T.Cos:create_group({ title = "Unusual options", fold_below = 600 })
        S.unusualChk = {}
        S.unusualChk.multi = chk(gUn, {
            Label = "Multi-Unusuals (stack multiple unusuals)",
            Value = S.multiUnusual,
            Callback = function(_, v)
                S.multiUnusual = v and true or false
                if not S.multiUnusual then
                    table.clear(S.multiUnusualIds)
                end
                S.syncUnusual()
                S.refreshSoon()
            end,
        })
        S.unusualChk.hideOwned = chk(gUn, {
            Label = "Hide Owned Unusual (suppress server unusual)",
            Value = S.hideOwnedUnusual,
            Callback = function(_, v)
                S.hideOwnedUnusual = v and true or false
                S.syncUnusual()
                S.refreshSoon()
            end,
        })
        gUn:create_button({
            title = "Clear stacked / preview Unusuals",
            button_text = "Clear",
            callback = function()
                table.clear(S.multiUnusualIds)
                S.unusualId = nil
                S.syncUnusual()
                say("unusuals cleared")
                S.refreshSoon()
            end,
        })
    end

    do
        local group = section(T.Cos, "Outfit presets · local visuals")
        local slot = "1"
        local _, describe = textLabel(group, "", "Saved outfit")
        local function show()
            local outfit = saved.outfits[slot]
            local names = {}
            if outfit then
                for _, id in ipairs(outfit.ids) do
                    table.insert(names, wornName(id))
                end
                if outfit.tag ~= "" then
                    table.insert(names, outfit.tag)
                end
            end
            describe(#names > 0 and table.concat(names, ", ") or "Empty slot")
        end
        group:create_dropdown({
            title = "Preset slot",
            options = { "1", "2", "3", "4", "5" },
            default = slot,
            callback = function(v)
                slot = tostring(v)
                show()
            end,
        })
        show()
        group:create_button({
            title = "Save worn items and display name",
            button_text = "Save",
            callback = function()
                cosPrune()
                if #S.cosWornOrder == 0 and S.tagText == "" then
                    describe("Nothing worn · preset unchanged")
                    return
                end
                saved.outfits[slot] = { ids = table.clone(S.cosWornOrder), tag = S.tagText }
                saveCollection()
                show()
            end,
        })
        group:create_button({
            title = "Replace local outfit",
            button_text = "Apply",
            callback = function()
                local outfit = saved.outfits[slot]
                if not outfit or not cosRig() then
                    describe("Select a saved outfit and join a round")
                    return
                end
                local items = itemTable()
                for _, id in ipairs(outfit.ids) do
                    local e = items[id]
                    local valid = false
                    for kind in pairs(cosSlot) do
                        if hasCategory(e, kind) then
                            valid = true
                            break
                        end
                    end
                    if not valid then
                        describe("Unavailable item " .. id .. " · preset unchanged")
                        return
                    end
                end
                local write = S.cosSetSlot
                S.cosSetSlot = false
                local ok, err = pcall(function()
                    cosClearAll()
                    tagBox.Text = outfit.tag
                    for _, id in ipairs(outfit.ids) do
                        local applied, why = cosToggle(id)
                        if not applied then
                            error(wornName(id) .. ": " .. tostring(why), 0)
                        end
                    end
                end)
                S.cosSetSlot = write
                if ok then
                    show()
                else
                    describe("Partially applied: " .. tostring(err))
                end
                S.refreshSoon()
            end,
        })
        group:create_button({
            title = "Delete selected preset",
            button_text = "Delete",
            callback = function()
                saved.outfits[slot] = nil
                saveCollection()
                show()
            end,
        })
    end

    T.Inv:set_single_column(true)
    local invOverview = section(T.Inv, "Inventory overview")
    local invMetrics = metrics(invOverview, { "Real owned", "Local only", "Equipped" })
    local _, setInvStatus2 = textLabel(invOverview, "-", "Inventory source")

    local invCtl = hbox(section(T.Inv, "Owned list"), 26, 6)
    local invUnlockBtn = btnIn(invCtl, T.Inv, {
        Text = "Unlock all",
        Size = UDim2.fromOffset(110, 26),
        LayoutOrder = 1,
        Callback = function()
            local ok, why = invUnlockAll()
            if ok then
                say(why)
            else
                say(why, "warn")
            end
            if ok then
                S.cosList = nil
                S.cosPendingRender = true
            end
            S.refreshSoon()
        end,
    })
    btnIn(invCtl, T.Inv, {
        Text = "Restore real",
        Size = UDim2.fromOffset(110, 26),
        LayoutOrder = 2,
        Callback = function()
            local ok, why = invRestore()
            if ok then
                say(why)
            else
                say(why, "warn")
            end
            if ok then
                S.cosList = nil
                S.cosPendingRender = true
            end
            S.refreshSoon()
        end,
    })

    local invHint = section(T.Inv, "Equipped slots (local)")
    local eqCtl = hbox(invHint, 26, 6)
    btnIn(eqCtl, T.Inv, {
        Text = "Restore slots",
        Size = UDim2.fromOffset(110, 26),
        LayoutOrder = 1,
        Callback = function()
            local ok, why = equipRestore()
            local n = skinRestore()
            if n and n > 0 then
                why = (ok and why or "no slots to restore") .. "; " .. n .. " skin(s) restored"
                ok = true
            end
            say(why, ok and "info" or "warn")
            S.refreshSoon()
        end,
    })
    local _, setEqStatus = textLabel(invHint, "-", "Loadout")
    chk(invHint, {
        Label = "Wearing a cosmetic also sets its game slot",
        Value = S.cosSetSlot,
        Callback = function(_, v)
            S.cosSetSlot = v
        end,
    })

    local invHint2 = T.Inv:create_group({ title = "How it works", fold_below = 900 })
    textLabel(
        invHint2,
        table.concat({
            "The owned list is one bit per registry id in the Inventory store,",
            "and every menu in the game reads that same bitfield: the picker,",
            "the shop, the board, Owns() and OwnedIds(). Writing it locally",
            "makes all of them believe the whole registry is yours.",
            "",
            "The equipped slots are a second buffer in the same store: three",
            "bytes per slot (slot id, item id). The hub writes that buffer",
            "too, so the board shows the item as worn.",
            "",
            "The G wheel reads neither of those. Each character keeps its own",
            "copy of the six equipped emotes, and the game feeds that copy to",
            "the wheel, so the hub mirrors the buffer into it. Pressing G then",
            "lists the spoofed emotes; picking one is played with the same",
            "local call the hub uses, because the server only animates emotes",
            "the account owns.",
            "",
            "Skins are a third place: an Attributes table keyed by item id, and",
            "attribute 3 is the skin id. SetSkin is intercepted the same way, so",
            "picking a skin for a tool you own works while unlock is on.",
            "",
            "What the server will accept is a different question. An equip for",
            "an id the account really owns is sent to the server and stored.",
            "An id that only the spoof unlocked stays local: the menu shows it",
            "and the hub plays it on your rig, but the server never agreed, so",
            "it is gone after a rejoin. Other players never see either one.",
            "",
            "Restore slots puts the snapshot taken before the first local",
            "write back. Unlock all / Restore real do the same for ownership.",
        }, "\n")
    )

    do
        local function initVisuals(tab, H)
            local textLabel, chk, sld, btn, setTicked = H.textLabel, H.chk, H.sld, H.btn, H.setTicked

            local visState = {
                espNextbots = false,
                espDowned = false,
                espPlayers = false,
                espCollectables = false,
                espStars = false,
                espBoosts = false,
                espElf = false,
                espHighlight = true,
                espDistance = true,
                espTracers = false,
                dangerAlert = false,
                dangerRange = 45,
                fullbright = false,
                noFog = false,
                shader = "Default",
                shaderSky = "Map Default",
                shaderFuture = false,
                shaderDof = false,
                shaderReflect = false,
                shaderReflectMode = "Glass + Glossy",
                shaderReflectAmount = 0.45,
                shaderReflectOrig = setmetatable({}, { __mode = "k" }),
                shaderReflectConn = nil,
                shaderReflectSeq = 0,
                shaderReflectSpecOrig = nil,
                shaderStrength = 1.0,
                shaderBloomScale = 0.75,
                shaderSatOffset = 0.0,
                shaderContrastOffset = 0.0,
                shaderExposure = 0.0,
                shaderShadowSoftness = 0.2,
                shaderTimeLock = true,
                shaderClockTime = 13.5,
                shaderGlossy = true,
                weatherMode = "Off",
                weatherDensity = 1.0,
                weatherSpeed = 1.0,
                weatherSize = 1.0,
                weatherSound = false,
                weatherSoundVol = 0.35,
                weatherPart = nil,
                weatherEmitter = nil,
                weatherConn = nil,
                weatherSndObj = nil,
                worldLightsBoost = false,
                worldLightsScale = 1.6,
                worldLightsRange = 1.35,
                worldLightsOrig = setmetatable({}, { __mode = "k" }),
                worldLightsConn = nil,
                worldLightsSeq = 0,
                neonBoost = false,
                neonIntensity = 0.45,
                neonOrig = setmetatable({}, { __mode = "k" }),
                neonConn = nil,
                neonSeq = 0,
                cloudsEnabled = false,
                cloudsCover = 0.55,
                cloudsDensity = 0.65,
                cloudsOrig = nil,
                cloudsObj = nil,
                skyMotion = false,
                skyMotionSpeed = 0.25,
                skyMotionConn = nil,
                waterOptics = false,
                waterReflect = 0.85,
                waterTrans = 0.45,
                waterWave = 0.22,
                waterOrig = nil,
                charGlow = false,
                charGlowBright = 1.4,
                charGlowRange = 16,
                charGlowTint = "Warm White",
                charGlowObj = nil,
                charCelMode = "Off",
                charCelColor = "Ink Black",
                charCelObjs = setmetatable({}, { __mode = "k" }),
                charReflect = false,
                charReflectAmt = 0.45,
                charReflectOrig = setmetatable({}, { __mode = "k" }),
                camSway = false,
                camSwayAmount = 1.0,
                camSwayRoll = 0,
                camSwayBound = false,
                hideGameGui = false,
                hideGuiOrig = setmetatable({}, { __mode = "k" }),
                hideGuiConn = nil,
                cinematicBars = false,
                cinematicBarHeight = 10,
                cinematicGui = nil,
                fpsPingHud = false,
                fpsPingGui = nil,
                fpsPingLbl = nil,
                fpsPingConn = nil,
                fpsSmooth = 60,
                fpsCap = 0,
                perfBudget = false,
                shaderOrig = nil,
                shaderTechOrig = nil,
                shaderObjs = {},
                shaderMapFxOrig = {},
                shaderMapAtmOrig = {},
                shaderSkyOrig = {},
                fovEnabled = false,
                fovTouched = false,
                fovValue = 90,
                noShake = false,
                shakeConn = nil,
                unlockZoom = false,
                maxZoom = 120,
                zoomOrig = nil,
                freeCam = false,
                freeCamSpeed = 70,
                freeCamConn = nil,
                speedHud = false,
                hudLbl = nil,
                fovOrig = nil,
                fbOrig = nil,
                fogOrig = nil,
                atmOrig = {},
                fxOrig = {},
                gui = nil,
                hlFolder = nil,
                banner = nil,
                entries = {},
                tracerLines = {},
                tracerConn = nil,
                botParts = {},
                nearestBot = "-",
                nearestDist = math.huge,
                counts = { bots = 0, downed = 0, players = 0, cols = 0 },
            }
            S.vis = visState

            local visMaxHighlights = 24
            local visColBot = Color3.fromRGB(255, 75, 75)
            local visColDanger = Color3.fromRGB(255, 130, 50)
            local visColDowned = Color3.fromRGB(255, 205, 55)
            local visColCarried = Color3.fromRGB(115, 235, 195)
            local visColPlayer = Color3.fromRGB(110, 205, 255)
            local visColTicket = Color3.fromRGB(255, 215, 90)
            local visColCollect = Color3.fromRGB(190, 140, 255)
            local visColElf = Color3.fromRGB(95, 255, 130)
            local visColBoost = Color3.fromRGB(115, 235, 255)

            local function getCameraService()
                if CameraService then
                    return CameraService
                end
                local sv = ReplicatedStorage:FindFirstChild("Services")
                local cl = sv and sv:FindFirstChild("Client")
                local cm = cl and cl:FindFirstChild("CameraService")
                if cm then
                    CameraService = need(cm)
                end
                return CameraService
            end

            local function visAnyEsp()
                return visState.espNextbots
                    or visState.espDowned
                    or visState.espPlayers
                    or visState.espCollectables
                    or visState.espStars
                    or visState.espBoosts
                    or visState.espElf
                    or visState.dangerAlert
                    or visState.espTracers
                    or visState.speedHud
            end

            local function visClearShake()
                if visState.shakeConn then
                    pcall(function()
                        visState.shakeConn:Disconnect()
                    end)
                    visState.shakeConn = nil
                end
            end

            local function visSyncShake()
                if not visState.noShake then
                    visClearShake()
                    return
                end
                if visState.shakeConn then
                    return
                end
                visState.shakeConn = RunService.RenderStepped:Connect(function()
                    if S.dead or not visState.noShake then
                        visClearShake()
                        return
                    end
                    local cs = getCameraService()
                    if cs and type(cs.SetCameraOffset) == "function" then
                        pcall(function()
                            cs:SetCameraOffset("Shake", nil)
                        end)
                    end
                end)
            end

            local function visClearTracers()
                if visState.tracerConn then
                    pcall(function()
                        visState.tracerConn:Disconnect()
                    end)
                    visState.tracerConn = nil
                end
                for _, ln in ipairs(visState.tracerLines) do
                    pcall(function()
                        ln:Remove()
                    end)
                end
                visState.tracerLines = {}
            end

            local function visSyncTracers()
                if not visState.espTracers then
                    visClearTracers()
                    return
                end
                if visState.tracerConn then
                    return
                end
                visState.tracerConn = RunService.RenderStepped:Connect(function()
                    if S.dead or not visState.espTracers then
                        visClearTracers()
                        return
                    end
                    local cam = workspace.CurrentCamera
                    if not cam then
                        return
                    end
                    local vp = cam.ViewportSize
                    local fromPt = Vector2.new(vp.X * 0.5, vp.Y - 12)
                    local bots = visState.botParts or {}
                    local n = #bots
                    while #visState.tracerLines < n do
                        local ok, ln = pcall(function()
                            local d = Drawing.new("Line")
                            d.Thickness = 1.6
                            d.Transparency = 0.85
                            d.Visible = false
                            return d
                        end)
                        if ok and ln then
                            visState.tracerLines[#visState.tracerLines + 1] = ln
                        else
                            break
                        end
                    end
                    for i = 1, #visState.tracerLines do
                        local ln = visState.tracerLines[i]
                        local info = bots[i]
                        if info and info.part and info.part.Parent then
                            local sp, on = cam:WorldToViewportPoint(info.part.Position)
                            if on and sp.Z > 0 then
                                ln.From = fromPt
                                ln.To = Vector2.new(sp.X, sp.Y)
                                ln.Color = info.danger and visColDanger or visColBot
                                ln.Visible = true
                            else
                                ln.Visible = false
                            end
                        else
                            ln.Visible = false
                        end
                    end
                end)
            end

            local function visOrigin()
                local lc = localChar()
                if lc and lc.PrimaryPart then
                    return lc.PrimaryPart.Position
                end
                local cam = workspace.CurrentCamera
                return cam and cam.CFrame.Position or Vector3.new()
            end

            local function visModelPart(m)
                if not m then
                    return nil
                end
                if m:IsA("BasePart") then
                    return m
                end
                if m:IsA("Model") then
                    return m.PrimaryPart
                        or m:FindFirstChild("HumanoidRootPart")
                        or m:FindFirstChild("Hitbox")
                        or m:FindFirstChildWhichIsA("BasePart")
                        or m:FindFirstChildWhichIsA("BasePart", true)
                end
                return nil
            end

            local function visHighlightTarget(m, name)
                local rigs = workspace:FindFirstChild("Rigs")
                if rigs then
                    local tag = m and m:GetAttribute("Tag")
                    if tag ~= nil then
                        for _, d in ipairs(rigs:GetChildren()) do
                            if
                                d:IsA("Model")
                                and d:GetAttribute("Tag") == tag
                                and d:FindFirstChildWhichIsA("BasePart", true)
                            then
                                return d
                            end
                        end
                    end
                    local rig = name and rigs:FindFirstChild(name)
                    if rig and rig:IsA("Model") and rig:FindFirstChildWhichIsA("BasePart", true) then
                        return rig
                    end
                end
                return m
            end

            local function visDropEntry(key)
                local e = visState.entries[key]
                if not e then
                    return
                end
                visState.entries[key] = nil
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
                pcall(function()
                    if e.box then
                        e.box:Destroy()
                    end
                end)
            end

            local function visDropGui()
                visClearTracers()
                visState.botParts = {}
                for k in pairs(visState.entries) do
                    visDropEntry(k)
                end
                if visState.gui then
                    pcall(function()
                        visState.gui:Destroy()
                    end)
                    visState.gui = nil
                    visState.banner = nil
                    visState.hudLbl = nil
                end
                if visState.hlFolder then
                    pcall(function()
                        visState.hlFolder:Destroy()
                    end)
                    visState.hlFolder = nil
                end
                pcall(function()
                    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
                    if pg then
                        for _, ch in ipairs(pg:GetChildren()) do
                            if ch.Name == "NSMW_ESP_Tag" then
                                ch:Destroy()
                            end
                        end
                    end
                end)
                pcall(function()
                    local old = workspace:FindFirstChild("NSMW_EvadeHL")
                    if old then
                        old:Destroy()
                    end
                end)
            end

            local function visEnsureGui()
                local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
                if not pg then
                    return nil, nil, nil
                end
                if not (visState.gui and visState.gui.Parent == pg) then
                    if visState.gui then
                        pcall(function()
                            visState.gui:Destroy()
                        end)
                    end
                    local sg = Instance.new("ScreenGui")
                    sg.Name = "NSMW_EvadeESP"
                    sg.ResetOnSpawn = false
                    sg.IgnoreGuiInset = true
                    sg.DisplayOrder = 50
                    sg.Parent = pg

                    local banner = Instance.new("TextLabel")
                    banner.Name = "DangerBanner"
                    banner.AnchorPoint = Vector2.new(0.5, 0)
                    banner.Position = UDim2.new(0.5, 0, 0, 14)
                    banner.Size = UDim2.fromOffset(300, 30)
                    banner.BackgroundColor3 = Color3.fromRGB(35, 10, 10)
                    banner.BackgroundTransparency = 0.25
                    banner.BorderSizePixel = 0
                    banner.Font = Enum.Font.GothamBold
                    banner.TextSize = 15
                    banner.TextColor3 = Color3.fromRGB(255, 95, 95)
                    banner.TextStrokeColor3 = Color3.new(0, 0, 0)
                    banner.TextStrokeTransparency = 0.35
                    banner.Text = ""
                    banner.Visible = false
                    banner.Parent = sg
                    local corner = Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, 6)
                    corner.Parent = banner

                    local hud = Instance.new("TextLabel")
                    hud.Name = "SpeedHUD"
                    hud.AnchorPoint = Vector2.new(0.5, 1)
                    hud.Position = UDim2.new(0.5, 0, 1, -22)
                    hud.Size = UDim2.fromOffset(320, 26)
                    hud.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
                    hud.BackgroundTransparency = 0.25
                    hud.BorderSizePixel = 0
                    hud.Font = Enum.Font.GothamMedium
                    hud.TextSize = 13
                    hud.TextColor3 = Color3.fromRGB(230, 238, 250)
                    hud.TextStrokeColor3 = Color3.new(0, 0, 0)
                    hud.TextStrokeTransparency = 0.4
                    hud.Text = ""
                    hud.Visible = false
                    hud.Parent = sg
                    local hc = Instance.new("UICorner")
                    hc.CornerRadius = UDim.new(0, 6)
                    hc.Parent = hud

                    visState.gui = sg
                    visState.banner = banner
                    visState.hudLbl = hud
                end
                if not (visState.hlFolder and visState.hlFolder.Parent == workspace) then
                    if visState.hlFolder then
                        pcall(function()
                            visState.hlFolder:Destroy()
                        end)
                    end
                    local f = Instance.new("Folder")
                    f.Name = "NSMW_EvadeHL"
                    f.Parent = workspace
                    visState.hlFolder = f
                end
                return pg, visState.hlFolder, visState.gui
            end

            local function visMakeEntry(pg, key, adornee)
                local bb = Instance.new("BillboardGui")
                bb.Name = "NSMW_ESP_Tag"
                bb.AlwaysOnTop = true
                bb.LightInfluence = 0
                bb.ResetOnSpawn = false
                bb.Size = UDim2.fromOffset(200, 38)
                bb.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
                bb.MaxDistance = 0
                bb.ClipsDescendants = false
                bb.Adornee = adornee
                bb.Parent = pg

                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1, 0, 0, 20)
                lbl.Position = UDim2.fromOffset(0, 0)
                lbl.BackgroundTransparency = 1
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 14
                lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
                lbl.TextStrokeTransparency = 0.2
                lbl.Text = ""
                lbl.Parent = bb

                local dot = Instance.new("Frame")
                dot.Name = "Dot"
                dot.AnchorPoint = Vector2.new(0.5, 0)
                dot.Position = UDim2.new(0.5, 0, 0, 22)
                dot.Size = UDim2.fromOffset(8, 8)
                dot.BorderSizePixel = 0
                dot.Parent = bb
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(1, 0)
                corner.Parent = dot
                local stroke = Instance.new("UIStroke")
                stroke.Thickness = 1.5
                stroke.Color = Color3.new(0, 0, 0)
                stroke.Parent = dot

                local e =
                    { bb = bb, lbl = lbl, dot = dot, hl = nil, box = nil, adornee = adornee, text = "", color = nil }
                visState.entries[key] = e
                return e
            end

            local function visSyncEntry(pg, hlFolder, item, allowHl)
                local e = visState.entries[item.key]
                if not e or not e.bb or not e.bb.Parent then
                    visDropEntry(item.key)
                    e = visMakeEntry(pg, item.key, item.adornee)
                elseif e.adornee ~= item.adornee then
                    e.adornee = item.adornee
                    e.bb.Adornee = item.adornee
                end
                if e.text ~= item.text then
                    e.text = item.text
                    e.lbl.Text = item.text
                end
                if e.color ~= item.color then
                    e.color = item.color
                    e.lbl.TextColor3 = item.color
                    if e.dot then
                        e.dot.BackgroundColor3 = item.color
                    end
                end

                if allowHl and visState.espHighlight and item.hlTarget and hlFolder then
                    if not e.hl or not e.hl.Parent then
                        local okHl, hl = pcall(function()
                            local h = Instance.new("Highlight")
                            h.Name = "ESP_HL"
                            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                            h.FillTransparency = 0.72
                            h.OutlineTransparency = 0.15

                            h.Parent = hlFolder
                            return h
                        end)
                        if okHl then
                            e.hl = hl
                        end
                    end
                    if e.hl then
                        if e.hl.Adornee ~= item.hlTarget then
                            e.hl.Adornee = item.hlTarget
                        end
                        if e.hl.FillColor ~= item.color then
                            e.hl.FillColor = item.color
                            e.hl.OutlineColor = item.color
                        end
                        e.hl.Enabled = true
                    end
                elseif e.hl then
                    e.hl.Enabled = false
                end

                if item.useBox and visState.espHighlight and item.adornee and hlFolder then
                    if not e.box or not e.box.Parent then
                        local okBox, box = pcall(function()
                            local b = Instance.new("BoxHandleAdornment")
                            b.Name = "ESP_Box"
                            b.AlwaysOnTop = true
                            b.ZIndex = 5
                            b.Transparency = 0.65
                            b.Parent = hlFolder
                            return b
                        end)
                        if okBox then
                            e.box = box
                        end
                    end
                    if e.box then
                        if e.box.Adornee ~= item.adornee then
                            e.box.Adornee = item.adornee
                        end
                        local sz = item.adornee.Size
                        local boxSz = Vector3.new(math.max(sz.X, 3.5), math.max(sz.Y, 5.5), math.max(sz.Z, 3.5))
                        if e.box.Size ~= boxSz then
                            e.box.Size = boxSz
                        end
                        if e.box.Color3 ~= item.color then
                            e.box.Color3 = item.color
                        end
                        e.box.Visible = true
                    end
                elseif e.box then
                    e.box.Visible = false
                end
            end

            local function visFormatTag(name, tag, dist)
                local base = tag and (name .. " " .. tag) or name
                if visState.espDistance then
                    return string.format("%s [%d]", base, math.floor(dist + 0.5))
                end
                return base
            end

            local function visPlayerRecords()
                local map = {}
                if not CharacterService or type(CharacterService.Characters) ~= "table" then
                    return map
                end
                for _, rec in pairs(CharacterService.Characters) do
                    if type(rec) == "table" and rec.Model then
                        local dr = rec.DataRegistry
                        local state, downed, carried = nil, false, nil
                        if dr and type(dr.Get) == "function" then
                            pcall(function()
                                state = dr:Get("State")
                            end)
                            pcall(function()
                                downed = dr:Get("Downed") == true
                            end)
                            pcall(function()
                                carried = dr:Get("Carried")
                            end)
                        end
                        map[rec.Model] = {
                            state = state,
                            downed = downed or state == "Downed" or state == "Carried",
                            carried = state == "Carried"
                                or (carried ~= nil and carried ~= 0 and carried ~= "0" and carried ~= false),
                        }
                    end
                end
                return map
            end

            local function visStepEsp()
                if not visAnyEsp() then
                    visState.nearestBot = "-"
                    visState.nearestDist = math.huge
                    visState.counts = { bots = 0, downed = 0, players = 0, cols = 0 }
                    if visState.gui then
                        visDropGui()
                    end
                    return
                end
                local pg, hlFolder = visEnsureGui()
                if not pg then
                    return
                end

                local origin = visOrigin()
                local wanted = {}
                local keep = {}
                local botParts = {}
                local counts = { bots = 0, downed = 0, players = 0, cols = 0 }
                local nearName, nearDist = "-", math.huge

                local playersFolder = workspace:FindFirstChild("Players")
                local recMap = (visState.espDowned or visState.espPlayers) and visPlayerRecords() or {}
                if playersFolder then
                    for _, m in ipairs(playersFolder:GetChildren()) do
                        if m:IsA("Model") then
                            local isElf = isElfModel(m)
                            local isBot = not isElf and isBotModel(m)
                            local part = visModelPart(m)
                            if part then
                                local dist = (part.Position - origin).Magnitude
                                if isElf then
                                    if visState.espElf then
                                        keep[m] = true
                                        local elfTag = (not m.Name:lower():find("elf", 1, true)) and "[ELF]" or nil
                                        wanted[#wanted + 1] = {
                                            key = m,
                                            adornee = part,
                                            hlTarget = m,
                                            text = visFormatTag(m.Name, elfTag, dist),
                                            color = visColElf,
                                            dist = dist,
                                            prio = 2,
                                        }
                                    end
                                elseif isBot then
                                    counts.bots = counts.bots + 1
                                    if dist < nearDist then
                                        nearDist = dist
                                        nearName = m.Name
                                    end
                                    if visState.espTracers then
                                        botParts[#botParts + 1] = { part = part, danger = dist <= visState.dangerRange }
                                    end
                                    if visState.espNextbots then
                                        local col = dist <= visState.dangerRange and visColDanger or visColBot
                                        keep[m] = true
                                        wanted[#wanted + 1] = {
                                            key = m,
                                            adornee = part,
                                            hlTarget = nil,
                                            useBox = true,
                                            text = visFormatTag(m.Name, nil, dist),
                                            color = col,
                                            dist = dist,
                                            prio = 1,
                                        }
                                    end
                                elseif m.Name ~= LP.Name then
                                    local rec = recMap[m]
                                    local hum = m:FindFirstChildOfClass("Humanoid")
                                    local downed = (rec and rec.downed) or (hum ~= nil and hum.Health <= 0)
                                    if downed then
                                        counts.downed = counts.downed + 1
                                        if visState.espDowned then
                                            local carried = rec and rec.carried
                                            local tag = carried and "[CARRIED]" or "[DOWNED]"
                                            keep[m] = true
                                            wanted[#wanted + 1] = {
                                                key = m,
                                                adornee = part,
                                                hlTarget = visHighlightTarget(m, m.Name),
                                                text = visFormatTag(m.Name, tag, dist),
                                                color = carried and visColCarried or visColDowned,
                                                dist = dist,
                                                prio = 2,
                                            }
                                        end
                                    else
                                        counts.players = counts.players + 1
                                        if visState.espPlayers then
                                            keep[m] = true
                                            wanted[#wanted + 1] = {
                                                key = m,
                                                adornee = part,
                                                hlTarget = visHighlightTarget(m, m.Name),
                                                text = visFormatTag(m.Name, nil, dist),
                                                color = visColPlayer,
                                                dist = dist,
                                                prio = 4,
                                            }
                                        end
                                    end
                                end
                            end
                        end
                    end
                end

                if visState.espCollectables or visState.espStars or visState.espBoosts then
                    local effects = workspace:FindFirstChild("Effects")
                    local function addCollectable(obj, isTicket)
                        if not (obj:IsA("Model") or obj:IsA("BasePart")) then
                            return
                        end
                        local boost = isTicket and isBoostModel(obj) or false
                        local want = visState.espCollectables
                            or (isTicket and not boost and visState.espStars)
                            or (isTicket and boost and visState.espBoosts)
                        if not want then
                            return
                        end
                        local part = visModelPart(obj)
                        if not part then
                            return
                        end
                        counts.cols = counts.cols + 1
                        local dist = (part.Position - origin).Magnitude
                        keep[obj] = true
                        local label = isTicket and obj.Name == "Visual" and (boost and "Boost" or "Star") or obj.Name
                        local tag = isTicket and obj.Name ~= "Visual" and (boost and "[BOOST]" or "[STAR]") or nil
                        local col = isTicket and (boost and visColBoost or visColTicket) or visColCollect
                        wanted[#wanted + 1] = {
                            key = obj,
                            adornee = part,
                            hlTarget = obj,
                            text = visFormatTag(label, tag, dist),
                            color = col,
                            dist = dist,
                            prio = 3,
                        }
                    end
                    if effects then
                        local cols = effects:FindFirstChild("Collectables")
                        if cols then
                            local inter = cols:FindFirstChild("Interactables")
                            if inter then
                                for _, obj in ipairs(inter:GetChildren()) do
                                    addCollectable(obj, false)
                                end
                            end
                            for _, obj in ipairs(cols:GetChildren()) do
                                if obj.Name ~= "Interactables" then
                                    addCollectable(obj, false)
                                end
                            end
                        end
                        local tickets = effects:FindFirstChild("Tickets")
                        if tickets then
                            for _, obj in ipairs(tickets:GetChildren()) do
                                addCollectable(obj, true)
                            end
                        end
                    end
                end

                for k in pairs(visState.entries) do
                    if not keep[k] or not k.Parent then
                        visDropEntry(k)
                    end
                end

                table.sort(wanted, function(a, b)
                    if a.prio ~= b.prio then
                        return a.prio < b.prio
                    end
                    return a.dist < b.dist
                end)

                local hlUsed = 0
                for _, item in ipairs(wanted) do
                    local allowHl = false
                    if item.hlTarget and hlUsed < visMaxHighlights then
                        hlUsed = hlUsed + 1
                        allowHl = true
                    end
                    visSyncEntry(pg, hlFolder, item, allowHl)
                end

                visState.botParts = botParts
                visState.nearestBot = nearName
                visState.nearestDist = nearDist
                visState.counts = counts

                if visState.banner then
                    if visState.dangerAlert and nearName ~= "-" and nearDist <= visState.dangerRange then
                        visState.banner.Text =
                            string.format("! %s  ·  %d studs !", nearName, math.floor(nearDist + 0.5))
                        visState.banner.Visible = true
                    else
                        visState.banner.Visible = false
                    end
                end

                if visState.hudLbl then
                    if visState.speedHud then
                        local lc = localChar()
                        local spd, st = 0, "Lobby"
                        if lc and lc.PrimaryPart then
                            local v = lc.PrimaryPart.AssemblyLinearVelocity
                            spd = math.sqrt(v.X * v.X + v.Z * v.Z)
                            local okS, sVal = pcall(function()
                                return lc.DataRegistry:Get("State")
                            end)
                            if okS and sVal ~= nil then
                                st = tostring(sVal)
                            end
                        end
                        local botTxt = (nearName ~= "-" and nearDist <= 500)
                                and string.format("%s (%dm)", nearName, math.floor(nearDist + 0.5))
                            or "clear"
                        visState.hudLbl.Text = string.format("%.0f studs/s  ·  %s  ·  bot: %s", spd, st, botTxt)
                        visState.hudLbl.Visible = true
                    else
                        visState.hudLbl.Visible = false
                    end
                end
            end

            local SHADER_PREFIX = "NSMW_Shader_"
            local shaderOrder = {
                "Default",
                "Crystal Clear",
                "RTX Glossy",
                "Glossy Daylight",
                "Anime Crisp",
                "Golden Hour",
                "Sakura Sunset",
                "Glass Pastel",
                "Vibrant HD",
                "Arctic Ice",
                "Cyber Neon",
                "Pro Clear",
            }
            local skyOrder = {
                "Map Default",
                "Clear Blue",
                "Anime Sky",
                "Golden Clouds",
                "Pink Sunset",
                "Winter Crisp",
                "Soft Twilight",
                "Starry Night",
            }
            local reflectOrder = {
                "Glass Only",
                "Glass + Glossy",
                "Wet Floors + All",
                "Mirror Map (SmoothPlastic)",
            }
            local skyPresets = {
                ["Map Default"] = nil,
                ["Clear Blue"] = {
                    bk = "rbxassetid://144933338",
                    dn = "rbxassetid://144931530",
                    ft = "rbxassetid://144933262",
                    lf = "rbxassetid://144933244",
                    rt = "rbxassetid://144933299",
                    up = "rbxassetid://144931564",
                    stars = 1200,
                },
                ["Anime Sky"] = {
                    bk = "rbxassetid://600830446",
                    dn = "rbxassetid://600831635",
                    ft = "rbxassetid://600832720",
                    lf = "rbxassetid://600886090",
                    rt = "rbxassetid://600833862",
                    up = "rbxassetid://600835177",
                    stars = 800,
                },
                ["Golden Clouds"] = {
                    bk = "rbxassetid://1735468027",
                    dn = "rbxassetid://1735500192",
                    ft = "rbxassetid://1735467260",
                    lf = "rbxassetid://1735467682",
                    rt = "rbxassetid://1735466772",
                    up = "rbxassetid://1735500898",
                    stars = 1000,
                },
                ["Pink Sunset"] = {
                    bk = "rbxassetid://271042516",
                    dn = "rbxassetid://271077243",
                    ft = "rbxassetid://271042556",
                    lf = "rbxassetid://271042310",
                    rt = "rbxassetid://271042467",
                    up = "rbxassetid://271077958",
                    stars = 1800,
                },
                ["Winter Crisp"] = {
                    bk = "rbxassetid://9457789056",
                    dn = "rbxassetid://9457792251",
                    ft = "rbxassetid://9457784308",
                    lf = "rbxassetid://9457787935",
                    rt = "rbxassetid://9457789800",
                    up = "rbxassetid://9457790985",
                    stars = 1500,
                },
                ["Soft Twilight"] = {
                    bk = "rbxassetid://13539706123",
                    dn = "rbxassetid://13539708750",
                    ft = "rbxassetid://13539722246",
                    lf = "rbxassetid://13539714924",
                    rt = "rbxassetid://13539716893",
                    up = "rbxassetid://13539719556",
                    stars = 2200,
                },
                ["Starry Night"] = {
                    bk = "rbxassetid://159454299",
                    dn = "rbxassetid://159454296",
                    ft = "rbxassetid://159454293",
                    lf = "rbxassetid://159454286",
                    rt = "rbxassetid://159454300",
                    up = "rbxassetid://159454288",
                    stars = 3500,
                },
            }
            local shaderPresets = {
                Default = nil,
                ["Crystal Clear"] = {
                    tint = Color3.fromRGB(246, 251, 255),
                    sat = 0.22,
                    contrast = 0.14,
                    ccBright = 0.03,
                    bloom = 0.30,
                    bloomSize = 20,
                    bloomThreshold = 1.25,
                    sun = 0.10,
                    sunSpread = 0.65,
                    brightness = 2.6,
                    exposure = 0.15,
                    envDiffuse = 1.0,
                    envSpecular = 1.0,
                    shadowSoftness = 0.2,
                    ambient = Color3.fromRGB(95, 108, 125),
                    outdoorAmbient = Color3.fromRGB(135, 150, 170),
                    colorShiftTop = Color3.fromRGB(215, 235, 255),
                    colorShiftBottom = Color3.fromRGB(165, 185, 205),
                    clockTime = 13.5,
                    globalShadows = true,
                    atmDensity = 0.12,
                    atmHaze = 0,
                    atmGlare = 0.25,
                    atmColor = Color3.fromRGB(205, 228, 255),
                },
                ["RTX Glossy"] = {
                    tint = Color3.fromRGB(252, 253, 255),
                    sat = 0.24,
                    contrast = 0.20,
                    ccBright = 0.02,
                    bloom = 0.36,
                    bloomSize = 22,
                    bloomThreshold = 1.20,
                    sun = 0.16,
                    sunSpread = 0.70,
                    brightness = 3.1,
                    exposure = 0.14,
                    envDiffuse = 1.0,
                    envSpecular = 1.0,
                    shadowSoftness = 0.12,
                    ambient = Color3.fromRGB(82, 92, 108),
                    outdoorAmbient = Color3.fromRGB(128, 140, 158),
                    colorShiftTop = Color3.fromRGB(235, 245, 255),
                    colorShiftBottom = Color3.fromRGB(165, 180, 200),
                    clockTime = 15.8,
                    globalShadows = true,
                    wantFuture = true,
                    atmDensity = 0.10,
                    atmHaze = 0,
                    atmGlare = 0.35,
                    atmColor = Color3.fromRGB(215, 235, 255),
                },
                ["Glossy Daylight"] = {
                    tint = Color3.fromRGB(255, 252, 245),
                    sat = 0.32,
                    contrast = 0.16,
                    ccBright = 0.04,
                    bloom = 0.38,
                    bloomSize = 24,
                    bloomThreshold = 1.15,
                    sun = 0.18,
                    sunSpread = 0.72,
                    brightness = 3.0,
                    exposure = 0.20,
                    envDiffuse = 1.0,
                    envSpecular = 1.0,
                    shadowSoftness = 0.18,
                    ambient = Color3.fromRGB(105, 112, 125),
                    outdoorAmbient = Color3.fromRGB(150, 162, 180),
                    colorShiftTop = Color3.fromRGB(255, 248, 230),
                    colorShiftBottom = Color3.fromRGB(185, 205, 225),
                    clockTime = 14.5,
                    globalShadows = true,
                    atmDensity = 0.14,
                    atmHaze = 0,
                    atmGlare = 0.35,
                    atmColor = Color3.fromRGB(210, 232, 255),
                },
                ["Anime Crisp"] = {
                    tint = Color3.fromRGB(246, 252, 255),
                    sat = 0.40,
                    contrast = 0.16,
                    ccBright = 0.05,
                    bloom = 0.34,
                    bloomSize = 24,
                    bloomThreshold = 1.18,
                    sun = 0.16,
                    sunSpread = 0.75,
                    brightness = 2.9,
                    exposure = 0.18,
                    envDiffuse = 1.0,
                    envSpecular = 0.95,
                    shadowSoftness = 0.15,
                    ambient = Color3.fromRGB(115, 128, 152),
                    outdoorAmbient = Color3.fromRGB(152, 174, 208),
                    colorShiftTop = Color3.fromRGB(205, 235, 255),
                    colorShiftBottom = Color3.fromRGB(185, 215, 245),
                    clockTime = 11.2,
                    globalShadows = true,
                    atmDensity = 0.12,
                    atmHaze = 0,
                    atmGlare = 0.30,
                    atmColor = Color3.fromRGB(185, 225, 255),
                },
                ["Golden Hour"] = {
                    tint = Color3.fromRGB(255, 238, 214),
                    sat = 0.26,
                    contrast = 0.15,
                    ccBright = 0.02,
                    bloom = 0.42,
                    bloomSize = 26,
                    bloomThreshold = 1.05,
                    sun = 0.24,
                    sunSpread = 0.85,
                    brightness = 2.5,
                    exposure = 0.12,
                    envDiffuse = 0.9,
                    envSpecular = 1.0,
                    shadowSoftness = 0.25,
                    ambient = Color3.fromRGB(115, 92, 82),
                    outdoorAmbient = Color3.fromRGB(155, 125, 105),
                    colorShiftTop = Color3.fromRGB(255, 205, 155),
                    colorShiftBottom = Color3.fromRGB(145, 110, 130),
                    clockTime = 17.2,
                    globalShadows = true,
                    atmDensity = 0.18,
                    atmHaze = 0.4,
                    atmGlare = 0.5,
                    atmColor = Color3.fromRGB(255, 210, 165),
                },
                ["Sakura Sunset"] = {
                    tint = Color3.fromRGB(255, 234, 244),
                    sat = 0.28,
                    contrast = 0.12,
                    ccBright = 0.04,
                    bloom = 0.44,
                    bloomSize = 28,
                    bloomThreshold = 1.05,
                    sun = 0.20,
                    sunSpread = 0.82,
                    brightness = 2.5,
                    exposure = 0.16,
                    envDiffuse = 0.95,
                    envSpecular = 1.0,
                    shadowSoftness = 0.28,
                    ambient = Color3.fromRGB(132, 106, 128),
                    outdoorAmbient = Color3.fromRGB(172, 138, 165),
                    colorShiftTop = Color3.fromRGB(255, 198, 224),
                    colorShiftBottom = Color3.fromRGB(185, 148, 205),
                    clockTime = 16.9,
                    globalShadows = true,
                    atmDensity = 0.16,
                    atmHaze = 0.25,
                    atmGlare = 0.45,
                    atmColor = Color3.fromRGB(255, 196, 222),
                },
                ["Glass Pastel"] = {
                    tint = Color3.fromRGB(248, 244, 255),
                    sat = 0.18,
                    contrast = 0.08,
                    ccBright = 0.05,
                    bloom = 0.36,
                    bloomSize = 28,
                    bloomThreshold = 1.1,
                    sun = 0.12,
                    sunSpread = 0.7,
                    brightness = 2.4,
                    exposure = 0.18,
                    envDiffuse = 1.0,
                    envSpecular = 0.95,
                    shadowSoftness = 0.35,
                    ambient = Color3.fromRGB(125, 122, 142),
                    outdoorAmbient = Color3.fromRGB(160, 158, 182),
                    colorShiftTop = Color3.fromRGB(235, 225, 255),
                    colorShiftBottom = Color3.fromRGB(200, 218, 240),
                    clockTime = 10.5,
                    globalShadows = true,
                    atmDensity = 0.15,
                    atmHaze = 0.2,
                    atmGlare = 0.25,
                    atmColor = Color3.fromRGB(225, 220, 255),
                },
                ["Vibrant HD"] = {
                    tint = Color3.fromRGB(255, 250, 246),
                    sat = 0.44,
                    contrast = 0.20,
                    ccBright = 0.03,
                    bloom = 0.40,
                    bloomSize = 22,
                    bloomThreshold = 1.15,
                    sun = 0.16,
                    sunSpread = 0.68,
                    brightness = 2.8,
                    exposure = 0.15,
                    envDiffuse = 1.0,
                    envSpecular = 1.0,
                    shadowSoftness = 0.16,
                    ambient = Color3.fromRGB(92, 102, 118),
                    outdoorAmbient = Color3.fromRGB(138, 148, 168),
                    colorShiftTop = Color3.fromRGB(240, 248, 255),
                    colorShiftBottom = Color3.fromRGB(175, 190, 215),
                    clockTime = 13.0,
                    globalShadows = true,
                    atmDensity = 0.12,
                    atmHaze = 0,
                    atmGlare = 0.3,
                    atmColor = Color3.fromRGB(195, 222, 255),
                },
                ["Arctic Ice"] = {
                    tint = Color3.fromRGB(228, 244, 255),
                    sat = 0.16,
                    contrast = 0.18,
                    ccBright = 0.03,
                    bloom = 0.34,
                    bloomSize = 22,
                    bloomThreshold = 1.2,
                    sun = 0.10,
                    sunSpread = 0.6,
                    brightness = 2.7,
                    exposure = 0.16,
                    envDiffuse = 1.0,
                    envSpecular = 1.0,
                    shadowSoftness = 0.18,
                    ambient = Color3.fromRGB(95, 120, 145),
                    outdoorAmbient = Color3.fromRGB(135, 165, 195),
                    colorShiftTop = Color3.fromRGB(205, 235, 255),
                    colorShiftBottom = Color3.fromRGB(150, 185, 215),
                    clockTime = 11.5,
                    globalShadows = true,
                    atmDensity = 0.14,
                    atmHaze = 0,
                    atmGlare = 0.3,
                    atmColor = Color3.fromRGB(190, 225, 255),
                },
                ["Cyber Neon"] = {
                    tint = Color3.fromRGB(215, 232, 255),
                    sat = 0.38,
                    contrast = 0.22,
                    ccBright = 0.02,
                    bloom = 0.65,
                    bloomSize = 28,
                    bloomThreshold = 0.95,
                    sun = 0.0,
                    sunSpread = 0.5,
                    brightness = 1.8,
                    exposure = 0.22,
                    envDiffuse = 0.85,
                    envSpecular = 1.0,
                    shadowSoftness = 0.22,
                    ambient = Color3.fromRGB(78, 92, 128),
                    outdoorAmbient = Color3.fromRGB(98, 118, 162),
                    colorShiftTop = Color3.fromRGB(135, 175, 255),
                    colorShiftBottom = Color3.fromRGB(175, 115, 225),
                    clockTime = 20.5,
                    globalShadows = true,
                    atmDensity = 0.16,
                    atmHaze = 0.2,
                    atmGlare = 0.15,
                    atmColor = Color3.fromRGB(120, 155, 235),
                },
                ["Pro Clear"] = {
                    tint = Color3.fromRGB(252, 254, 255),
                    sat = 0.16,
                    contrast = 0.12,
                    ccBright = 0.04,
                    bloom = 0.12,
                    bloomSize = 14,
                    bloomThreshold = 1.45,
                    sun = 0.0,
                    sunSpread = 0.5,
                    brightness = 2.4,
                    exposure = 0.16,
                    envDiffuse = 0.9,
                    envSpecular = 0.85,
                    shadowSoftness = 0.3,
                    ambient = Color3.fromRGB(152, 158, 168),
                    outdoorAmbient = Color3.fromRGB(168, 174, 184),
                    colorShiftTop = Color3.fromRGB(235, 242, 250),
                    colorShiftBottom = Color3.fromRGB(195, 205, 215),
                    clockTime = 13.5,
                    globalShadows = false,
                    atmDensity = 0.0,
                    atmHaze = 0,
                    atmGlare = 0,
                    atmColor = Color3.fromRGB(215, 230, 245),
                },
            }

            local function isShaderObj(inst)
                return inst and type(inst.Name) == "string" and inst.Name:sub(1, #SHADER_PREFIX) == SHADER_PREFIX
            end

            local function visApplyFutureTech(wantFuture)
                if type(sethiddenproperty) ~= "function" then
                    return
                end
                if wantFuture then
                    if not visState.shaderTechOrig then
                        local ok, cur = pcall(function()
                            return type(gethiddenproperty) == "function"
                                    and gethiddenproperty(Lighting, "Technology")
                                or Lighting.Technology
                        end)
                        if ok and cur then
                            visState.shaderTechOrig = cur
                        end
                    end
                    pcall(sethiddenproperty, Lighting, "Technology", Enum.Technology.Future)
                elseif visState.shaderTechOrig then
                    local orig = visState.shaderTechOrig
                    visState.shaderTechOrig = nil
                    pcall(sethiddenproperty, Lighting, "Technology", orig)
                end
            end

            local function visClearSky()
                if visState.shaderObjs.sky then
                    pcall(function()
                        if visState.shaderObjs.sky.Parent then
                            visState.shaderObjs.sky:Destroy()
                        end
                    end)
                    visState.shaderObjs.sky = nil
                end
                for sky, orig in pairs(visState.shaderSkyOrig) do
                    if sky and sky.Parent then
                        pcall(function()
                            sky.SkyboxBk = orig.bk
                            sky.SkyboxDn = orig.dn
                            sky.SkyboxFt = orig.ft
                            sky.SkyboxLf = orig.lf
                            sky.SkyboxRt = orig.rt
                            sky.SkyboxUp = orig.up
                            sky.StarCount = orig.stars
                            sky.CelestialBodiesShown = orig.celestial
                        end)
                    end
                    visState.shaderSkyOrig[sky] = nil
                end
            end

            local function visApplySky()
                local sp = skyPresets[visState.shaderSky]
                if not sp then
                    visClearSky()
                    return
                end
                local mapSky = nil
                for _, d in ipairs(Lighting:GetChildren()) do
                    if d:IsA("Sky") and not isShaderObj(d) then
                        mapSky = d
                        break
                    end
                end
                if mapSky then
                    if visState.shaderObjs.sky then
                        pcall(function()
                            visState.shaderObjs.sky:Destroy()
                        end)
                        visState.shaderObjs.sky = nil
                    end
                    if not visState.shaderSkyOrig[mapSky] then
                        visState.shaderSkyOrig[mapSky] = {
                            bk = mapSky.SkyboxBk,
                            dn = mapSky.SkyboxDn,
                            ft = mapSky.SkyboxFt,
                            lf = mapSky.SkyboxLf,
                            rt = mapSky.SkyboxRt,
                            up = mapSky.SkyboxUp,
                            stars = mapSky.StarCount,
                            celestial = mapSky.CelestialBodiesShown,
                        }
                    end
                    pcall(function()
                        mapSky.SkyboxBk = sp.bk
                        mapSky.SkyboxDn = sp.dn
                        mapSky.SkyboxFt = sp.ft
                        mapSky.SkyboxLf = sp.lf
                        mapSky.SkyboxRt = sp.rt
                        mapSky.SkyboxUp = sp.up
                        mapSky.StarCount = sp.stars or 1500
                        mapSky.CelestialBodiesShown = true
                    end)
                else
                    local sky = visState.shaderObjs.sky
                    if not (sky and sky.Parent == Lighting) then
                        sky = Lighting:FindFirstChild(SHADER_PREFIX .. "Sky")
                        if not (sky and sky:IsA("Sky")) then
                            sky = Instance.new("Sky")
                            sky.Name = SHADER_PREFIX .. "Sky"
                            sky.Parent = Lighting
                        end
                        visState.shaderObjs.sky = sky
                    end
                    pcall(function()
                        sky.SkyboxBk = sp.bk
                        sky.SkyboxDn = sp.dn
                        sky.SkyboxFt = sp.ft
                        sky.SkyboxLf = sp.lf
                        sky.SkyboxRt = sp.rt
                        sky.SkyboxUp = sp.up
                        sky.StarCount = sp.stars or 1500
                        sky.CelestialBodiesShown = true
                    end)
                end
            end

            local function visApplyDof()
                if visState.shaderDof then
                    local dof = visState.shaderObjs.dof
                    if not (dof and dof.Parent == Lighting) then
                        dof = Lighting:FindFirstChild(SHADER_PREFIX .. "DoF")
                        if not (dof and dof:IsA("DepthOfFieldEffect")) then
                            dof = Instance.new("DepthOfFieldEffect")
                            dof.Name = SHADER_PREFIX .. "DoF"
                            dof.Parent = Lighting
                        end
                        visState.shaderObjs.dof = dof
                    end
                    dof.Enabled = true
                    dof.FarIntensity = 0.24
                    dof.FocusDistance = 42
                    dof.InFocusRadius = 32
                    dof.NearIntensity = 0.06
                elseif visState.shaderObjs.dof then
                    pcall(function()
                        visState.shaderObjs.dof:Destroy()
                    end)
                    visState.shaderObjs.dof = nil
                end
            end

            local function reflectSpecFor(part, mode)
                if not part or not part:IsA("BasePart") or part.Transparency >= 0.98 then
                    return nil, false
                end
                local rigs = workspace:FindFirstChild("Rigs")
                if rigs and part:IsDescendantOf(rigs) then
                    return nil, false
                end
                local orig = visState.shaderReflectOrig[part]
                local mat = orig and orig.m or part.Material
                if mode == "Mirror Map (SmoothPlastic)" then
                    if mat == Enum.Material.Neon or mat == Enum.Material.ForceField then
                        return nil, false
                    end
                    return 1.0, true
                end
                if mat == Enum.Material.Glass then
                    return 1.0, false
                end
                if mat == Enum.Material.SmoothPlastic and part.Transparency >= 0.2 and part.Transparency <= 0.85 then
                    return 0.85, false
                end
                if mode == "Glass Only" then
                    return nil, false
                end
                if mat == Enum.Material.Ice then
                    return 0.95, false
                elseif mat == Enum.Material.Metal or mat == Enum.Material.Foil or mat == Enum.Material.DiamondPlate then
                    return 0.65, false
                elseif mat == Enum.Material.Marble or mat == Enum.Material.Granite then
                    return 0.45, false
                end
                if mode == "Wet Floors + All" then
                    if
                        mat == Enum.Material.SmoothPlastic
                        or mat == Enum.Material.Plastic
                        or mat == Enum.Material.Concrete
                        or mat == Enum.Material.Pavement
                        or mat == Enum.Material.Slate
                        or mat == Enum.Material.Cobblestone
                        or mat == Enum.Material.WoodPlanks
                        or mat == Enum.Material.Wood
                        or mat == Enum.Material.Brick
                    then
                        local sz = part.Size
                        if sz.X >= 4 and sz.Z >= 4 and sz.Y <= 4 then
                            return 0.50, false
                        end
                        return 0.30, false
                    end
                end
                return nil, false
            end

            local function patchReflectPart(part, mode, amount)
                local mult, makeSmooth = reflectSpecFor(part, mode)
                if not mult then
                    local orig = visState.shaderReflectOrig[part]
                    if orig ~= nil then
                        visState.shaderReflectOrig[part] = nil
                        pcall(function()
                            part.Reflectance = orig.r
                            if part.Material ~= orig.m then
                                part.Material = orig.m
                            end
                        end)
                    end
                    return
                end
                if visState.shaderReflectOrig[part] == nil then
                    visState.shaderReflectOrig[part] = { r = part.Reflectance, m = part.Material }
                end
                local orig = visState.shaderReflectOrig[part]
                local target = math.clamp(math.max(orig.r, amount * mult), 0, 0.92)
                local wantMat = makeSmooth and Enum.Material.SmoothPlastic or orig.m
                if part.Material ~= wantMat then
                    pcall(function()
                        part.Material = wantMat
                    end)
                end
                if math.abs(part.Reflectance - target) > 0.005 then
                    pcall(function()
                        part.Reflectance = target
                    end)
                end
            end

            local function visClearReflect()
                visState.shaderReflectSeq = (visState.shaderReflectSeq or 0) + 1
                if visState.shaderReflectConn then
                    pcall(function()
                        visState.shaderReflectConn:Disconnect()
                    end)
                    visState.shaderReflectConn = nil
                end
                for part, orig in pairs(visState.shaderReflectOrig) do
                    if part and part.Parent then
                        pcall(function()
                            part.Reflectance = orig.r
                            if part.Material ~= orig.m then
                                part.Material = orig.m
                            end
                        end)
                    end
                    visState.shaderReflectOrig[part] = nil
                end
                if visState.shaderReflectSpecOrig ~= nil then
                    local origSpec = visState.shaderReflectSpecOrig
                    visState.shaderReflectSpecOrig = nil
                    if not shaderPresets[visState.shader] then
                        pcall(function()
                            Lighting.EnvironmentSpecularScale = origSpec
                        end)
                    end
                end
            end

            local function visApplyReflect(forceRescan)
                if not visState.shaderReflect then
                    visClearReflect()
                    return
                end
                if not shaderPresets[visState.shader] then
                    if visState.shaderReflectSpecOrig == nil then
                        visState.shaderReflectSpecOrig = Lighting.EnvironmentSpecularScale
                    end
                    pcall(function()
                        Lighting.EnvironmentSpecularScale = 1
                    end)
                end
                local mode = visState.shaderReflectMode or "Glass + Glossy"
                local amount = math.clamp(tonumber(visState.shaderReflectAmount) or 0.45, 0.1, 0.85)
                if not visState.shaderReflectConn then
                    visState.shaderReflectConn = workspace.DescendantAdded:Connect(function(d)
                        if S.dead or not visState.shaderReflect then
                            return
                        end
                        if d:IsA("BasePart") then
                            patchReflectPart(
                                d,
                                visState.shaderReflectMode or "Glass + Glossy",
                                math.clamp(tonumber(visState.shaderReflectAmount) or 0.45, 0.1, 0.85)
                            )
                        end
                    end)
                    forceRescan = true
                end
                if not forceRescan then
                    return
                end
                visState.shaderReflectSeq = (visState.shaderReflectSeq or 0) + 1
                local seq = visState.shaderReflectSeq
                task.spawn(function()
                    local list = workspace:GetDescendants()
                    for i = 1, #list do
                        if S.dead or not visState.shaderReflect or visState.shaderReflectSeq ~= seq then
                            return
                        end
                        local d = list[i]
                        if d:IsA("BasePart") then
                            patchReflectPart(d, mode, amount)
                        end
                        if i % 400 == 0 then
                            task.wait()
                        end
                    end
                end)
            end

            local function visClearShader()
                for k, o in pairs(visState.shaderObjs) do
                    if k ~= "sky" and k ~= "dof" then
                        pcall(function()
                            if o and o.Parent then
                                o:Destroy()
                            end
                        end)
                        visState.shaderObjs[k] = nil
                    end
                end
                for _, d in ipairs(Lighting:GetChildren()) do
                    if isShaderObj(d) and d.Name ~= (SHADER_PREFIX .. "Sky") and d.Name ~= (SHADER_PREFIX .. "DoF") then
                        pcall(function()
                            d:Destroy()
                        end)
                    end
                end
                for fx, en in pairs(visState.shaderMapFxOrig) do
                    if fx and fx.Parent then
                        pcall(function()
                            fx.Enabled = en
                        end)
                    end
                    visState.shaderMapFxOrig[fx] = nil
                end
                for atm, orig in pairs(visState.shaderMapAtmOrig) do
                    if atm and atm.Parent then
                        pcall(function()
                            atm.Density = orig.Density
                            atm.Haze = orig.Haze
                            atm.Glare = orig.Glare
                            atm.Color = orig.Color
                        end)
                    end
                    visState.shaderMapAtmOrig[atm] = nil
                end
                if visState.shaderOrig then
                    local o = visState.shaderOrig
                    visState.shaderOrig = nil
                    pcall(function()
                        Lighting.Brightness = o.Brightness
                        Lighting.ClockTime = o.ClockTime
                        Lighting.Ambient = o.Ambient
                        Lighting.OutdoorAmbient = o.OutdoorAmbient
                        Lighting.GlobalShadows = o.GlobalShadows
                        Lighting.ExposureCompensation = o.ExposureCompensation
                        Lighting.EnvironmentDiffuseScale = o.EnvironmentDiffuseScale
                        Lighting.EnvironmentSpecularScale = o.EnvironmentSpecularScale
                        Lighting.ShadowSoftness = o.ShadowSoftness
                        Lighting.ColorShift_Top = o.ColorShift_Top
                        Lighting.ColorShift_Bottom = o.ColorShift_Bottom
                        Lighting.FogEnd = o.FogEnd
                        Lighting.FogStart = o.FogStart
                    end)
                end
            end

            local function visApplyShader()
                visApplySky()
                visApplyDof()
                visApplyReflect(false)
                local preset = shaderPresets[visState.shader]
                visApplyFutureTech(visState.shaderFuture or (preset and preset.wantFuture == true))
                if not preset then
                    visClearShader()
                    return
                end
                if not visState.shaderOrig then
                    local fbo = visState.fbOrig
                    local fogo = visState.fogOrig
                    visState.shaderOrig = {
                        Brightness = fbo and fbo.Brightness or Lighting.Brightness,
                        ClockTime = fbo and fbo.ClockTime or Lighting.ClockTime,
                        Ambient = fbo and fbo.Ambient or Lighting.Ambient,
                        OutdoorAmbient = fbo and fbo.OutdoorAmbient or Lighting.OutdoorAmbient,
                        GlobalShadows = if fbo then fbo.GlobalShadows else Lighting.GlobalShadows,
                        ExposureCompensation = Lighting.ExposureCompensation,
                        EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
                        EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
                        ShadowSoftness = Lighting.ShadowSoftness,
                        ColorShift_Top = Lighting.ColorShift_Top,
                        ColorShift_Bottom = Lighting.ColorShift_Bottom,
                        FogEnd = fogo and fogo.FogEnd or Lighting.FogEnd,
                        FogStart = fogo and fogo.FogStart or Lighting.FogStart,
                    }
                end

                local str = math.clamp(tonumber(visState.shaderStrength) or 1, 0.2, 1.5)
                local bScale = math.clamp(tonumber(visState.shaderBloomScale) or 0.75, 0, 2)
                local satOff = math.clamp(tonumber(visState.shaderSatOffset) or 0, -0.5, 0.6)
                local conOff = math.clamp(tonumber(visState.shaderContrastOffset) or 0, -0.3, 0.5)
                local expOff = math.clamp(tonumber(visState.shaderExposure) or 0, -0.5, 0.8)
                local shSoft = math.clamp(tonumber(visState.shaderShadowSoftness) or preset.shadowSoftness, 0, 1)

                for _, d in ipairs(Lighting:GetChildren()) do
                    if not isShaderObj(d) then
                        if d:IsA("ColorCorrectionEffect") or d:IsA("BloomEffect") or d:IsA("SunRaysEffect") then
                            if visState.shaderMapFxOrig[d] == nil then
                                visState.shaderMapFxOrig[d] = d.Enabled
                            end
                            pcall(function()
                                d.Enabled = false
                            end)
                        elseif d:IsA("Atmosphere") then
                            if not visState.shaderMapAtmOrig[d] then
                                local ao = visState.atmOrig[d]
                                visState.shaderMapAtmOrig[d] = {
                                    Density = ao and ao.Density or d.Density,
                                    Haze = ao and ao.Haze or d.Haze,
                                    Glare = d.Glare,
                                    Color = d.Color,
                                }
                            end
                            pcall(function()
                                d.Density = visState.noFog and 0 or preset.atmDensity
                                d.Haze = visState.noFog and 0 or preset.atmHaze
                                d.Glare = preset.atmGlare
                                d.Color = preset.atmColor
                            end)
                        end
                    end
                end

                pcall(function()
                    if not visState.fullbright then
                        Lighting.Brightness = preset.brightness
                        Lighting.Ambient = preset.ambient
                        Lighting.OutdoorAmbient = preset.outdoorAmbient
                        Lighting.GlobalShadows = preset.globalShadows
                        if visState.shaderTimeLock then
                            Lighting.ClockTime = tonumber(visState.shaderClockTime) or preset.clockTime
                        end
                    end
                    Lighting.ExposureCompensation = (preset.exposure * str) + expOff
                    Lighting.ShadowSoftness = shSoft
                    Lighting.ColorShift_Top = preset.colorShiftTop
                    Lighting.ColorShift_Bottom = preset.colorShiftBottom
                    if visState.shaderGlossy then
                        Lighting.EnvironmentDiffuseScale = preset.envDiffuse
                        Lighting.EnvironmentSpecularScale = preset.envSpecular
                    else
                        Lighting.EnvironmentDiffuseScale = visState.shaderOrig.EnvironmentDiffuseScale
                        Lighting.EnvironmentSpecularScale = visState.shaderOrig.EnvironmentSpecularScale
                    end
                    Lighting.FogEnd = 100000
                    Lighting.FogStart = 0
                end)

                local function ensureFx(key, className, name)
                    local obj = visState.shaderObjs[key]
                    if obj and obj.Parent == Lighting then
                        return obj
                    end
                    local existing = Lighting:FindFirstChild(name)
                    if existing and existing:IsA(className) then
                        visState.shaderObjs[key] = existing
                        return existing
                    end
                    obj = Instance.new(className)
                    obj.Name = name
                    obj.Parent = Lighting
                    visState.shaderObjs[key] = obj
                    return obj
                end

                local cc = ensureFx("cc", "ColorCorrectionEffect", SHADER_PREFIX .. "CC")
                cc.Enabled = true
                cc.TintColor = Color3.new(1, 1, 1):Lerp(preset.tint, math.clamp(str, 0, 1))
                cc.Saturation = (preset.sat * str) + satOff
                cc.Contrast = (preset.contrast * str) + conOff
                cc.Brightness = preset.ccBright * str

                local bloomVal = preset.bloom * str * bScale
                if bloomVal > 0.005 then
                    local bl = ensureFx("bloom", "BloomEffect", SHADER_PREFIX .. "Bloom")
                    bl.Enabled = true
                    bl.Intensity = bloomVal
                    bl.Size = preset.bloomSize
                    bl.Threshold = preset.bloomThreshold
                elseif visState.shaderObjs.bloom then
                    pcall(function()
                        visState.shaderObjs.bloom:Destroy()
                    end)
                    visState.shaderObjs.bloom = nil
                end

                local sunVal = preset.sun * str
                if sunVal > 0.005 then
                    local sr = ensureFx("sun", "SunRaysEffect", SHADER_PREFIX .. "SunRays")
                    sr.Enabled = true
                    sr.Intensity = sunVal
                    sr.Spread = preset.sunSpread
                elseif visState.shaderObjs.sun then
                    pcall(function()
                        visState.shaderObjs.sun:Destroy()
                    end)
                    visState.shaderObjs.sun = nil
                end

                local hasMapAtm = false
                for _, d in ipairs(Lighting:GetChildren()) do
                    if d:IsA("Atmosphere") and not isShaderObj(d) then
                        hasMapAtm = true
                        break
                    end
                end
                if not hasMapAtm and not visState.noFog then
                    local atm = ensureFx("atm", "Atmosphere", SHADER_PREFIX .. "Atm")
                    atm.Density = preset.atmDensity
                    atm.Haze = preset.atmHaze
                    atm.Glare = preset.atmGlare
                    atm.Color = preset.atmColor
                elseif visState.shaderObjs.atm then
                    pcall(function()
                        visState.shaderObjs.atm:Destroy()
                    end)
                    visState.shaderObjs.atm = nil
                end
            end

            local function visApplyLighting()
                visApplyShader()

                if visState.fullbright then
                    if not visState.fbOrig then
                        local so = visState.shaderOrig
                        visState.fbOrig = {
                            Brightness = so and so.Brightness or Lighting.Brightness,
                            ClockTime = so and so.ClockTime or Lighting.ClockTime,
                            Ambient = so and so.Ambient or Lighting.Ambient,
                            OutdoorAmbient = so and so.OutdoorAmbient or Lighting.OutdoorAmbient,
                            GlobalShadows = if so then so.GlobalShadows else Lighting.GlobalShadows,
                        }
                    end
                    pcall(function()
                        Lighting.Brightness = 2.2
                        Lighting.ClockTime = 14
                        Lighting.Ambient = Color3.fromRGB(175, 175, 175)
                        Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
                        Lighting.GlobalShadows = false
                    end)
                elseif visState.fbOrig then
                    local o = visState.fbOrig
                    visState.fbOrig = nil
                    if not shaderPresets[visState.shader] then
                        pcall(function()
                            Lighting.Brightness = o.Brightness
                            Lighting.ClockTime = o.ClockTime
                            Lighting.Ambient = o.Ambient
                            Lighting.OutdoorAmbient = o.OutdoorAmbient
                            Lighting.GlobalShadows = o.GlobalShadows
                        end)
                    else
                        visApplyShader()
                    end
                end

                if visState.noFog then
                    if not visState.fogOrig then
                        local so = visState.shaderOrig
                        visState.fogOrig = {
                            FogEnd = so and so.FogEnd or Lighting.FogEnd,
                            FogStart = so and so.FogStart or Lighting.FogStart,
                        }
                    end
                    pcall(function()
                        Lighting.FogEnd = 100000
                        Lighting.FogStart = 0
                    end)
                    for _, d in ipairs(Lighting:GetChildren()) do
                        if d:IsA("Atmosphere") and not isShaderObj(d) then
                            if not visState.atmOrig[d] then
                                visState.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                            end
                            pcall(function()
                                d.Density = 0
                                d.Haze = 0
                            end)
                        elseif d:IsA("DepthOfFieldEffect") and not isShaderObj(d) then
                            if visState.fxOrig[d] == nil then
                                visState.fxOrig[d] = d.Enabled
                            end
                            pcall(function()
                                d.Enabled = false
                            end)
                        end
                    end
                else
                    if visState.fogOrig then
                        local o = visState.fogOrig
                        visState.fogOrig = nil
                        if not shaderPresets[visState.shader] then
                            pcall(function()
                                Lighting.FogEnd = o.FogEnd
                                Lighting.FogStart = o.FogStart
                            end)
                        end
                    end
                    for atm, orig in pairs(visState.atmOrig) do
                        if atm and atm.Parent and not shaderPresets[visState.shader] then
                            pcall(function()
                                atm.Density = orig.Density
                                atm.Haze = orig.Haze
                            end)
                        end
                        visState.atmOrig[atm] = nil
                    end
                    for fx, en in pairs(visState.fxOrig) do
                        if fx and fx.Parent and fx:IsA("DepthOfFieldEffect") then
                            pcall(function()
                                fx.Enabled = en
                            end)
                        end
                        if fx:IsA("DepthOfFieldEffect") then
                            visState.fxOrig[fx] = nil
                        end
                    end
                end

                if visState.fullbright then
                    for _, d in ipairs(Lighting:GetChildren()) do
                        if d:IsA("ColorCorrectionEffect") and not isShaderObj(d) then
                            if visState.fxOrig[d] == nil then
                                visState.fxOrig[d] = d.Enabled
                            end
                            pcall(function()
                                d.Enabled = false
                            end)
                        end
                    end
                else
                    for fx, en in pairs(visState.fxOrig) do
                        if fx and fx.Parent and fx:IsA("ColorCorrectionEffect") and not shaderPresets[visState.shader] then
                            pcall(function()
                                fx.Enabled = en
                            end)
                        end
                        if fx:IsA("ColorCorrectionEffect") then
                            visState.fxOrig[fx] = nil
                        end
                    end
                end
            end

            local function visApplyFov()
                local cs = getCameraService()
                if visState.fovEnabled then
                    visState.fovTouched = true
                    if cs and type(cs.SetBaseFOV) == "function" then
                        if cs.BaseFOV ~= visState.fovValue or not cs.Overridden then
                            pcall(function()
                                cs:SetBaseFOV(visState.fovValue)
                                if type(cs.Update) == "function" then
                                    cs:Update(0)
                                end
                            end)
                        end
                    else
                        local cam = workspace.CurrentCamera
                        if cam then
                            if not visState.fovOrig then
                                visState.fovOrig = cam.FieldOfView
                            end
                            cam.FieldOfView = visState.fovValue
                        end
                    end
                elseif visState.fovTouched then
                    visState.fovTouched = false
                    if cs and type(cs.SetBaseFOV) == "function" and cs.Overridden then
                        pcall(function()
                            cs:SetBaseFOV(nil)
                            if type(cs.Update) == "function" then
                                cs:Update(0)
                            end
                        end)
                    elseif visState.fovOrig then
                        local cam = workspace.CurrentCamera
                        if cam then
                            cam.FieldOfView = visState.fovOrig
                        end
                        visState.fovOrig = nil
                    end
                end
            end

            local visChk = {}
            local visCtrl = {}

            local function setWidgetValue(proxy, v)
                if not (proxy and proxy.set_value) then
                    return
                end
                local prev = S.muting
                S.muting = true
                pcall(function()
                    proxy:set_value(v, true)
                end)
                S.muting = prev
            end

            local function visSyncShaderControls()
                setWidgetValue(visCtrl.shader, visState.shader)
                setWidgetValue(visCtrl.shaderSky, visState.shaderSky)
                setTicked(visCtrl.shaderFuture, visState.shaderFuture)
                setTicked(visCtrl.shaderDof, visState.shaderDof)
                setTicked(visCtrl.shaderReflect, visState.shaderReflect)
                setWidgetValue(visCtrl.shaderReflectMode, visState.shaderReflectMode)
                setWidgetValue(visCtrl.shaderReflectAmount, visState.shaderReflectAmount)
                setWidgetValue(visCtrl.shaderStrength, visState.shaderStrength)
                setWidgetValue(visCtrl.shaderBloomScale, visState.shaderBloomScale)
                setWidgetValue(visCtrl.shaderSatOffset, visState.shaderSatOffset)
                setWidgetValue(visCtrl.shaderContrastOffset, visState.shaderContrastOffset)
                setWidgetValue(visCtrl.shaderExposure, visState.shaderExposure)
                setWidgetValue(visCtrl.shaderShadowSoftness, visState.shaderShadowSoftness)
                setWidgetValue(visCtrl.shaderClockTime, visState.shaderClockTime)
                setTicked(visCtrl.shaderTimeLock, visState.shaderTimeLock)
                setTicked(visCtrl.shaderGlossy, visState.shaderGlossy)
                setWidgetValue(visCtrl.weatherMode, visState.weatherMode)
                setWidgetValue(visCtrl.weatherDensity, visState.weatherDensity)
                setWidgetValue(visCtrl.weatherSpeed, visState.weatherSpeed)
                setWidgetValue(visCtrl.weatherSize, visState.weatherSize)
                setTicked(visCtrl.weatherSound, visState.weatherSound)
                setWidgetValue(visCtrl.weatherSoundVol, visState.weatherSoundVol)
                setTicked(visCtrl.worldLightsBoost, visState.worldLightsBoost)
                setWidgetValue(visCtrl.worldLightsScale, visState.worldLightsScale)
                setWidgetValue(visCtrl.worldLightsRange, visState.worldLightsRange)
                setTicked(visCtrl.neonBoost, visState.neonBoost)
                setWidgetValue(visCtrl.neonIntensity, visState.neonIntensity)
                setTicked(visCtrl.cloudsEnabled, visState.cloudsEnabled)
                setWidgetValue(visCtrl.cloudsCover, visState.cloudsCover)
                setWidgetValue(visCtrl.cloudsDensity, visState.cloudsDensity)
                setTicked(visCtrl.skyMotion, visState.skyMotion)
                setWidgetValue(visCtrl.skyMotionSpeed, visState.skyMotionSpeed)
                setTicked(visCtrl.waterOptics, visState.waterOptics)
                setWidgetValue(visCtrl.waterReflect, visState.waterReflect)
                setWidgetValue(visCtrl.waterTrans, visState.waterTrans)
                setTicked(visCtrl.charGlow, visState.charGlow)
                setWidgetValue(visCtrl.charGlowBright, visState.charGlowBright)
                setWidgetValue(visCtrl.charGlowRange, visState.charGlowRange)
                setWidgetValue(visCtrl.charGlowTint, visState.charGlowTint)
                setWidgetValue(visCtrl.charCelMode, visState.charCelMode)
                setWidgetValue(visCtrl.charCelColor, visState.charCelColor)
                setTicked(visCtrl.charReflect, visState.charReflect)
                setWidgetValue(visCtrl.charReflectAmt, visState.charReflectAmt)
                setTicked(visCtrl.camSway, visState.camSway)
                setWidgetValue(visCtrl.camSwayAmount, visState.camSwayAmount)
                setTicked(visCtrl.hideGameGui, visState.hideGameGui)
                setTicked(visCtrl.cinematicBars, visState.cinematicBars)
                setWidgetValue(visCtrl.cinematicBarHeight, visState.cinematicBarHeight)
                setTicked(visCtrl.fpsPingHud, visState.fpsPingHud)
                setWidgetValue(visCtrl.fpsCap, visState.fpsCap)
                setTicked(visCtrl.perfBudget, visState.perfBudget)
            end

            local weatherOrder = {
                "Off",
                "Sakura Petals",
                "Snowflakes",
                "Rain",
                "Fireflies",
                "Embers",
            }
            local weatherPresets = {
                ["Sakura Petals"] = {
                    color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 195, 226)),
                        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 225, 240)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 175, 215)),
                    }),
                    size = 0.42,
                    rate = 65,
                    speed = NumberRange.new(4, 9),
                    life = NumberRange.new(5, 9),
                    accel = Vector3.new(4.5, -2.2, 2.5),
                    rot = NumberRange.new(-110, 110),
                    squash = 0.48,
                    lightEmit = 0.25,
                    trans = 0.08,
                    height = 28,
                    box = Vector3.new(95, 4, 95),
                    dir = Enum.NormalId.Bottom,
                    orient = Enum.ParticleOrientation.FacingCamera,
                    sound = "rbxassetid://9112854440",
                },
                ["Snowflakes"] = {
                    color = ColorSequence.new(Color3.fromRGB(242, 249, 255)),
                    size = 0.34,
                    rate = 95,
                    speed = NumberRange.new(5, 11),
                    life = NumberRange.new(5, 9),
                    accel = Vector3.new(2.2, -1.8, 1.4),
                    rot = NumberRange.new(-45, 45),
                    squash = 0,
                    lightEmit = 0.35,
                    trans = 0.12,
                    height = 30,
                    box = Vector3.new(95, 4, 95),
                    dir = Enum.NormalId.Bottom,
                    orient = Enum.ParticleOrientation.FacingCamera,
                    sound = "rbxassetid://9112854440",
                },
                ["Rain"] = {
                    color = ColorSequence.new(Color3.fromRGB(185, 220, 255)),
                    size = 0.22,
                    rate = 180,
                    speed = NumberRange.new(58, 78),
                    life = NumberRange.new(0.8, 1.5),
                    accel = Vector3.new(3, -30, 1),
                    rot = NumberRange.new(0, 0),
                    squash = 2.4,
                    lightEmit = 0.15,
                    trans = 0.35,
                    height = 38,
                    box = Vector3.new(85, 2, 85),
                    dir = Enum.NormalId.Bottom,
                    orient = Enum.ParticleOrientation.VelocityParallel,
                    sound = "rbxassetid://9112759482",
                },
                ["Fireflies"] = {
                    color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 155)),
                        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(175, 255, 185)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 230, 130)),
                    }),
                    size = 0.28,
                    rate = 40,
                    speed = NumberRange.new(1.5, 4),
                    life = NumberRange.new(4, 8),
                    accel = Vector3.new(0.6, 0.9, -0.6),
                    rot = NumberRange.new(0, 0),
                    squash = 0,
                    lightEmit = 1,
                    trans = 0.1,
                    height = 5,
                    box = Vector3.new(70, 22, 70),
                    dir = Enum.NormalId.Top,
                    orient = Enum.ParticleOrientation.FacingCamera,
                    sound = "rbxassetid://9112854440",
                },
                ["Embers"] = {
                    color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 195, 75)),
                        ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 105, 45)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 45, 20)),
                    }),
                    size = 0.26,
                    rate = 65,
                    speed = NumberRange.new(4, 10),
                    life = NumberRange.new(2.5, 5.5),
                    accel = Vector3.new(4, 8, 2),
                    rot = NumberRange.new(-90, 90),
                    squash = 0.35,
                    lightEmit = 1,
                    trans = 0.05,
                    height = -4,
                    box = Vector3.new(75, 8, 75),
                    dir = Enum.NormalId.Top,
                    orient = Enum.ParticleOrientation.FacingCamera,
                    sound = "rbxassetid://9112854440",
                },
            }

            local charTintMap = {
                ["Warm White"] = Color3.fromRGB(255, 240, 215),
                ["Ice Cyan"] = Color3.fromRGB(145, 235, 255),
                ["Sakura Pink"] = Color3.fromRGB(255, 175, 220),
                ["Golden"] = Color3.fromRGB(255, 215, 120),
                ["Violet"] = Color3.fromRGB(205, 155, 255),
            }
            local charTintOrder = { "Warm White", "Ice Cyan", "Sakura Pink", "Golden", "Violet" }
            local charCelModeOrder = { "Off", "Self", "All Players" }
            local charCelColorMap = {
                ["Ink Black"] = Color3.fromRGB(15, 15, 20),
                ["Pure White"] = Color3.fromRGB(248, 248, 255),
                ["Sakura Pink"] = Color3.fromRGB(255, 160, 215),
                ["Neon Cyan"] = Color3.fromRGB(100, 240, 255),
                ["Gold"] = Color3.fromRGB(255, 215, 95),
            }
            local charCelColorOrder = { "Ink Black", "Pure White", "Sakura Pink", "Neon Cyan", "Gold" }

            local function visClearWeather()
                if visState.weatherConn then
                    pcall(function()
                        visState.weatherConn:Disconnect()
                    end)
                    visState.weatherConn = nil
                end
                if visState.weatherPart then
                    pcall(function()
                        visState.weatherPart:Destroy()
                    end)
                    visState.weatherPart = nil
                    visState.weatherEmitter = nil
                end
                if visState.weatherSndObj then
                    pcall(function()
                        visState.weatherSndObj:Stop()
                        visState.weatherSndObj:Destroy()
                    end)
                    visState.weatherSndObj = nil
                end
            end

            local function visApplyWeather()
                local wp = weatherPresets[visState.weatherMode]
                if not wp then
                    visClearWeather()
                    return
                end
                local part = visState.weatherPart
                if not (part and part.Parent) then
                    part = Instance.new("Part")
                    part.Name = SHADER_PREFIX .. "Weather"
                    part.Anchored = true
                    part.CanCollide = false
                    part.CanTouch = false
                    part.CanQuery = false
                    part.Transparency = 1
                    part.CastShadow = false
                    part.Parent = workspace
                    visState.weatherPart = part
                end
                part.Size = wp.box
                local em = visState.weatherEmitter
                if not (em and em.Parent == part) then
                    em = Instance.new("ParticleEmitter")
                    em.Name = SHADER_PREFIX .. "WeatherEmitter"
                    em.Texture = "rbxasset://textures/particles/sparkles_main.dds"
                    em.Parent = part
                    visState.weatherEmitter = em
                end
                local dens = math.clamp(tonumber(visState.weatherDensity) or 1, 0.2, 2.0)
                local spd = math.clamp(tonumber(visState.weatherSpeed) or 1, 0.3, 2.0)
                local sz = math.clamp(tonumber(visState.weatherSize) or 1, 0.5, 2.0)
                local budgetMult = (visState.perfBudget and (visState.fpsSmooth or 60) < 45) and 0.35 or 1.0
                pcall(function()
                    em.Color = wp.color
                    em.Size = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, wp.size * sz * 0.75),
                        NumberSequenceKeypoint.new(0.25, wp.size * sz),
                        NumberSequenceKeypoint.new(0.85, wp.size * sz * 0.9),
                        NumberSequenceKeypoint.new(1, 0),
                    })
                    em.Rate = math.max(5, math.floor(wp.rate * dens * budgetMult))
                    em.Speed = NumberRange.new(wp.speed.Min * spd, wp.speed.Max * spd)
                    em.Lifetime = wp.life
                    em.Acceleration = wp.accel * spd
                    em.RotSpeed = wp.rot
                    em.Rotation = NumberRange.new(0, 360)
                    em.Squash = NumberSequence.new(wp.squash)
                    em.LightEmission = wp.lightEmit
                    em.LightInfluence = wp.lightEmit >= 0.9 and 0 or 0.65
                    em.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 1),
                        NumberSequenceKeypoint.new(0.12, wp.trans),
                        NumberSequenceKeypoint.new(0.85, wp.trans),
                        NumberSequenceKeypoint.new(1, 1),
                    })
                    em.EmissionDirection = wp.dir
                    em.Orientation = wp.orient
                    em.SpreadAngle = Vector2.new(20, 20)
                    em.Enabled = true
                end)

                if not visState.weatherConn then
                    visState.weatherConn = RunService.Heartbeat:Connect(function()
                        if S.dead or not weatherPresets[visState.weatherMode] then
                            visClearWeather()
                            return
                        end
                        local p = visState.weatherPart
                        local cam = workspace.CurrentCamera
                        local curWp = weatherPresets[visState.weatherMode]
                        if p and p.Parent and cam and curWp then
                            p.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, curWp.height, 0))
                        end
                    end)
                end

                if visState.weatherSound and wp.sound then
                    local snd = visState.weatherSndObj
                    if not (snd and snd.Parent) then
                        snd = Instance.new("Sound")
                        snd.Name = SHADER_PREFIX .. "WeatherSound"
                        snd.Looped = true
                        snd.Parent = SoundService
                        visState.weatherSndObj = snd
                    end
                    pcall(function()
                        if snd.SoundId ~= wp.sound then
                            snd:Stop()
                            snd.SoundId = wp.sound
                        end
                        snd.Volume = math.clamp(tonumber(visState.weatherSoundVol) or 0.35, 0, 1)
                        if not snd.IsPlaying then
                            snd:Play()
                        end
                    end)
                elseif visState.weatherSndObj then
                    pcall(function()
                        visState.weatherSndObj:Stop()
                        visState.weatherSndObj:Destroy()
                    end)
                    visState.weatherSndObj = nil
                end
            end

            local function patchWorldLight(l, scale, rangeScale)
                if not l or not l:IsA("Light") or l.Name == (SHADER_PREFIX .. "CharGlow") then
                    return
                end
                local rigs = workspace:FindFirstChild("Rigs")
                if rigs and l:IsDescendantOf(rigs) then
                    return
                end
                local orig = visState.worldLightsOrig[l]
                if not orig then
                    orig = {
                        b = l.Brightness,
                        r = (l:IsA("PointLight") or l:IsA("SpotLight")) and l.Range or nil,
                    }
                    visState.worldLightsOrig[l] = orig
                end
                pcall(function()
                    l.Brightness = math.clamp(orig.b * scale, 0, 12)
                    if orig.r then
                        l.Range = math.clamp(orig.r * rangeScale, 2, 60)
                    end
                end)
            end

            local function visClearWorldLights()
                visState.worldLightsSeq = (visState.worldLightsSeq or 0) + 1
                if visState.worldLightsConn then
                    pcall(function()
                        visState.worldLightsConn:Disconnect()
                    end)
                    visState.worldLightsConn = nil
                end
                for l, orig in pairs(visState.worldLightsOrig) do
                    if l and l.Parent then
                        pcall(function()
                            l.Brightness = orig.b
                            if orig.r then
                                l.Range = orig.r
                            end
                        end)
                    end
                    visState.worldLightsOrig[l] = nil
                end
            end

            local function visApplyWorldLights(forceRescan)
                if not visState.worldLightsBoost then
                    visClearWorldLights()
                    return
                end
                local scale = math.clamp(tonumber(visState.worldLightsScale) or 1.6, 0.5, 3.0)
                local rScale = math.clamp(tonumber(visState.worldLightsRange) or 1.35, 0.5, 2.5)
                if not visState.worldLightsConn then
                    visState.worldLightsConn = workspace.DescendantAdded:Connect(function(d)
                        if S.dead or not visState.worldLightsBoost then
                            return
                        end
                        if d:IsA("Light") then
                            patchWorldLight(
                                d,
                                math.clamp(tonumber(visState.worldLightsScale) or 1.6, 0.5, 3.0),
                                math.clamp(tonumber(visState.worldLightsRange) or 1.35, 0.5, 2.5)
                            )
                        end
                    end)
                    forceRescan = true
                end
                if not forceRescan then
                    return
                end
                visState.worldLightsSeq = (visState.worldLightsSeq or 0) + 1
                local seq = visState.worldLightsSeq
                task.spawn(function()
                    local list = workspace:GetDescendants()
                    for i = 1, #list do
                        if S.dead or not visState.worldLightsBoost or visState.worldLightsSeq ~= seq then
                            return
                        end
                        local d = list[i]
                        if d:IsA("Light") then
                            patchWorldLight(d, scale, rScale)
                        end
                        if i % 400 == 0 then
                            task.wait()
                        end
                    end
                end)
            end

            local function patchNeonPart(p, amt)
                if not p or not p:IsA("BasePart") or p.Material ~= Enum.Material.Neon then
                    return
                end
                local rigs = workspace:FindFirstChild("Rigs")
                if rigs and p:IsDescendantOf(rigs) then
                    return
                end
                local orig = visState.neonOrig[p]
                if not orig then
                    orig = p.Color
                    visState.neonOrig[p] = orig
                end
                pcall(function()
                    local h, s, v = orig:ToHSV()
                    p.Color = Color3.fromHSV(h, math.clamp(s + amt * 0.25, 0, 1), math.clamp(v + amt * 0.45, 0, 1))
                end)
            end

            local function visClearNeon()
                visState.neonSeq = (visState.neonSeq or 0) + 1
                if visState.neonConn then
                    pcall(function()
                        visState.neonConn:Disconnect()
                    end)
                    visState.neonConn = nil
                end
                for p, orig in pairs(visState.neonOrig) do
                    if p and p.Parent then
                        pcall(function()
                            p.Color = orig
                        end)
                    end
                    visState.neonOrig[p] = nil
                end
            end

            local function visApplyNeon(forceRescan)
                if not visState.neonBoost then
                    visClearNeon()
                    return
                end
                local amt = math.clamp(tonumber(visState.neonIntensity) or 0.45, 0.1, 1.0)
                if not visState.neonConn then
                    visState.neonConn = workspace.DescendantAdded:Connect(function(d)
                        if S.dead or not visState.neonBoost then
                            return
                        end
                        if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
                            patchNeonPart(d, math.clamp(tonumber(visState.neonIntensity) or 0.45, 0.1, 1.0))
                        end
                    end)
                    forceRescan = true
                end
                if not forceRescan then
                    return
                end
                visState.neonSeq = (visState.neonSeq or 0) + 1
                local seq = visState.neonSeq
                task.spawn(function()
                    local list = workspace:GetDescendants()
                    for i = 1, #list do
                        if S.dead or not visState.neonBoost or visState.neonSeq ~= seq then
                            return
                        end
                        local d = list[i]
                        if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
                            patchNeonPart(d, amt)
                        end
                        if i % 400 == 0 then
                            task.wait()
                        end
                    end
                end)
            end

            local function visApplyClouds()
                local ter = workspace:FindFirstChildOfClass("Terrain")
                if not ter then
                    return
                end
                if not visState.cloudsEnabled then
                    if visState.cloudsObj then
                        pcall(function()
                            visState.cloudsObj:Destroy()
                        end)
                        visState.cloudsObj = nil
                    end
                    if visState.cloudsOrig then
                        local o = visState.cloudsOrig
                        visState.cloudsOrig = nil
                        if o.inst and o.inst.Parent then
                            pcall(function()
                                o.inst.Enabled = o.enabled
                                o.inst.Cover = o.cover
                                o.inst.Density = o.density
                                o.inst.Color = o.color
                            end)
                        end
                    end
                    return
                end
                local existing = ter:FindFirstChildOfClass("Clouds")
                local target = visState.cloudsObj
                if existing and existing ~= target then
                    if not visState.cloudsOrig then
                        visState.cloudsOrig = {
                            inst = existing,
                            enabled = existing.Enabled,
                            cover = existing.Cover,
                            density = existing.Density,
                            color = existing.Color,
                        }
                    end
                    target = existing
                elseif not (target and target.Parent == ter) then
                    local okC, c = pcall(function()
                        local cl = Instance.new("Clouds")
                        cl.Name = SHADER_PREFIX .. "Clouds"
                        cl.Parent = ter
                        return cl
                    end)
                    if okC then
                        visState.cloudsObj = c
                        target = c
                    end
                end
                if target then
                    local preset = shaderPresets[visState.shader]
                    pcall(function()
                        target.Enabled = true
                        target.Cover = math.clamp(tonumber(visState.cloudsCover) or 0.55, 0, 1)
                        target.Density = math.clamp(tonumber(visState.cloudsDensity) or 0.65, 0, 1)
                        target.Color = preset and preset.tint or Color3.fromRGB(245, 248, 255)
                    end)
                end
            end

            local function visSyncSkyMotion()
                if not visState.skyMotion then
                    if visState.skyMotionConn then
                        pcall(function()
                            visState.skyMotionConn:Disconnect()
                        end)
                        visState.skyMotionConn = nil
                    end
                    return
                end
                if visState.skyMotionConn then
                    return
                end
                visState.skyMotionConn = RunService.Heartbeat:Connect(function(dt)
                    if S.dead or not visState.skyMotion then
                        visSyncSkyMotion()
                        return
                    end
                    local spd = math.clamp(tonumber(visState.skyMotionSpeed) or 0.25, 0.05, 2.0)
                    local nxt = (Lighting.ClockTime + dt * spd) % 24
                    Lighting.ClockTime = nxt
                    visState.shaderClockTime = nxt
                end)
            end

            local function visApplyWater()
                local ter = workspace:FindFirstChildOfClass("Terrain")
                if not ter then
                    return
                end
                if not visState.waterOptics then
                    if visState.waterOrig then
                        local o = visState.waterOrig
                        visState.waterOrig = nil
                        pcall(function()
                            ter.WaterReflectance = o.r
                            ter.WaterTransparency = o.t
                            ter.WaterWaveSize = o.ws
                            ter.WaterWaveSpeed = o.wsp
                            ter.WaterColor = o.c
                        end)
                    end
                    return
                end
                if not visState.waterOrig then
                    visState.waterOrig = {
                        r = ter.WaterReflectance,
                        t = ter.WaterTransparency,
                        ws = ter.WaterWaveSize,
                        wsp = ter.WaterWaveSpeed,
                        c = ter.WaterColor,
                    }
                end
                pcall(function()
                    ter.WaterReflectance = math.clamp(tonumber(visState.waterReflect) or 0.85, 0, 1)
                    ter.WaterTransparency = math.clamp(tonumber(visState.waterTrans) or 0.45, 0, 1)
                    ter.WaterWaveSize = math.clamp(tonumber(visState.waterWave) or 0.22, 0, 1)
                    ter.WaterWaveSpeed = 14
                    ter.WaterColor = Color3.fromRGB(35, 135, 175)
                end)
            end

            local function visClearCharFx()
                if visState.charGlowObj then
                    pcall(function()
                        visState.charGlowObj:Destroy()
                    end)
                    visState.charGlowObj = nil
                end
                for m, hl in pairs(visState.charCelObjs) do
                    if hl and hl.Parent then
                        pcall(function()
                            hl:Destroy()
                        end)
                    end
                    visState.charCelObjs[m] = nil
                end
                for p, orig in pairs(visState.charReflectOrig) do
                    if p and p.Parent then
                        pcall(function()
                            p.Reflectance = orig
                        end)
                    end
                    visState.charReflectOrig[p] = nil
                end
            end

            local function visApplyCharFx()
                local myRig = rigModel()
                if visState.charGlow and myRig then
                    local host = myRig:FindFirstChild("HumanoidRootPart")
                        or myRig:FindFirstChild("Torso")
                        or myRig:FindFirstChild("UpperTorso")
                        or myRig.PrimaryPart
                    if host then
                        local gl = visState.charGlowObj
                        if not (gl and gl.Parent == host) then
                            if gl then
                                pcall(function()
                                    gl:Destroy()
                                end)
                            end
                            gl = Instance.new("PointLight")
                            gl.Name = SHADER_PREFIX .. "CharGlow"
                            gl.Shadows = false
                            gl.Parent = host
                            visState.charGlowObj = gl
                        end
                        pcall(function()
                            gl.Brightness = math.clamp(tonumber(visState.charGlowBright) or 1.4, 0.2, 4.0)
                            gl.Range = math.clamp(tonumber(visState.charGlowRange) or 16, 6, 30)
                            gl.Color = charTintMap[visState.charGlowTint] or Color3.fromRGB(255, 240, 215)
                            gl.Enabled = true
                        end)
                    end
                elseif visState.charGlowObj then
                    pcall(function()
                        visState.charGlowObj:Destroy()
                    end)
                    visState.charGlowObj = nil
                end

                local celMode = visState.charCelMode or "Off"
                local celCol = charCelColorMap[visState.charCelColor] or Color3.fromRGB(15, 15, 20)
                local keepCel = {}
                if celMode ~= "Off" then
                    local rigs = workspace:FindFirstChild("Rigs")
                    local targets = {}
                    if celMode == "Self" then
                        if myRig then
                            targets[1] = myRig
                        end
                    elseif rigs then
                        for _, r in ipairs(rigs:GetChildren()) do
                            if r:IsA("Model") and Players:FindFirstChild(r.Name) then
                                targets[#targets + 1] = r
                            end
                        end
                    end
                    for _, r in ipairs(targets) do
                        keepCel[r] = true
                        local hl = visState.charCelObjs[r]
                        if not (hl and hl.Parent) then
                            local okH, hObj = pcall(function()
                                local h = Instance.new("Highlight")
                                h.Name = SHADER_PREFIX .. "Cel"
                                h.FillTransparency = 1
                                h.OutlineTransparency = 0.08
                                h.DepthMode = Enum.HighlightDepthMode.Occluded
                                h.Adornee = r
                                h.Parent = r
                                return h
                            end)
                            if okH then
                                visState.charCelObjs[r] = hObj
                                hl = hObj
                            end
                        end
                        if hl then
                            pcall(function()
                                hl.OutlineColor = celCol
                                hl.Enabled = true
                            end)
                        end
                    end
                end
                for r, hl in pairs(visState.charCelObjs) do
                    if not keepCel[r] or not r.Parent then
                        if hl and hl.Parent then
                            pcall(function()
                                hl:Destroy()
                            end)
                        end
                        visState.charCelObjs[r] = nil
                    end
                end

                if visState.charReflect and myRig then
                    local amt = math.clamp(tonumber(visState.charReflectAmt) or 0.45, 0.1, 0.85)
                    local keepP = {}
                    for _, d in ipairs(myRig:GetDescendants()) do
                        if d:IsA("BasePart") and d.Transparency < 0.95 and d.Name ~= "HumanoidRootPart" then
                            keepP[d] = true
                            if visState.charReflectOrig[d] == nil then
                                visState.charReflectOrig[d] = d.Reflectance
                            end
                            pcall(function()
                                d.Reflectance = amt
                            end)
                        end
                    end
                    for p, orig in pairs(visState.charReflectOrig) do
                        if not keepP[p] then
                            if p and p.Parent then
                                pcall(function()
                                    p.Reflectance = orig
                                end)
                            end
                            visState.charReflectOrig[p] = nil
                        end
                    end
                else
                    for p, orig in pairs(visState.charReflectOrig) do
                        if p and p.Parent then
                            pcall(function()
                                p.Reflectance = orig
                            end)
                        end
                        visState.charReflectOrig[p] = nil
                    end
                end
            end

            local function visSyncCamSway()
                if not visState.camSway then
                    if visState.camSwayBound then
                        pcall(function()
                            RunService:UnbindFromRenderStep("NSMW_CamSway")
                        end)
                        visState.camSwayBound = false
                        visState.camSwayRoll = 0
                    end
                    return
                end
                if visState.camSwayBound then
                    return
                end
                visState.camSwayBound = true
                RunService:BindToRenderStep("NSMW_CamSway", Enum.RenderPriority.Camera.Value + 2, function(dt)
                    if S.dead or not visState.camSway or visState.freeCam then
                        visState.camSwayRoll = 0
                        return
                    end
                    local cam = workspace.CurrentCamera
                    if not cam then
                        return
                    end
                    local targetRoll = 0
                    local lc = localChar()
                    if lc and lc.PrimaryPart then
                        local vel = lc.PrimaryPart.AssemblyLinearVelocity
                        local side = vel:Dot(cam.CFrame.RightVector)
                        targetRoll += math.clamp(-side * 0.0018, -0.08, 0.08)
                    end
                    local delta = UserInputService:GetMouseDelta()
                    targetRoll += math.clamp(-delta.X * 0.0016, -0.05, 0.05)
                    local amt = math.clamp(tonumber(visState.camSwayAmount) or 1, 0.2, 2.5)
                    targetRoll = math.clamp(targetRoll * amt, -0.18, 0.18)
                    local alpha = math.clamp(dt * 10, 0, 1)
                    visState.camSwayRoll = visState.camSwayRoll + (targetRoll - visState.camSwayRoll) * alpha
                    if math.abs(visState.camSwayRoll) > 0.0005 then
                        cam.CFrame = cam.CFrame * CFrame.Angles(0, 0, visState.camSwayRoll)
                    end
                end)
            end

            local function visApplyHideGui()
                local pg = LP:FindFirstChildOfClass("PlayerGui")
                if not visState.hideGameGui then
                    if visState.hideGuiConn then
                        pcall(function()
                            visState.hideGuiConn:Disconnect()
                        end)
                        visState.hideGuiConn = nil
                    end
                    for g, wasEnabled in pairs(visState.hideGuiOrig) do
                        if g and g.Parent then
                            pcall(function()
                                g.Enabled = wasEnabled
                            end)
                        end
                        visState.hideGuiOrig[g] = nil
                    end
                    return
                end
                if not pg then
                    return
                end
                local function hideOne(g)
                    if not g or not g:IsA("ScreenGui") then
                        return
                    end
                    if g.Name:sub(1, 4) == "NSMW" then
                        return
                    end
                    if visState.hideGuiOrig[g] == nil then
                        visState.hideGuiOrig[g] = g.Enabled
                    end
                    pcall(function()
                        g.Enabled = false
                    end)
                end
                for _, g in ipairs(pg:GetChildren()) do
                    hideOne(g)
                end
                if not visState.hideGuiConn then
                    visState.hideGuiConn = pg.ChildAdded:Connect(function(c)
                        if not S.dead and visState.hideGameGui then
                            hideOne(c)
                        end
                    end)
                end
            end

            local function visApplyCinematicBars()
                if not visState.cinematicBars then
                    if visState.cinematicGui then
                        pcall(function()
                            visState.cinematicGui:Destroy()
                        end)
                        visState.cinematicGui = nil
                    end
                    return
                end
                local pg = LP:FindFirstChildOfClass("PlayerGui")
                if not pg then
                    return
                end
                local g = visState.cinematicGui
                if not (g and g.Parent) then
                    g = Instance.new("ScreenGui")
                    g.Name = "NSMW_CinematicGui"
                    g.IgnoreGuiInset = true
                    g.ResetOnSpawn = false
                    g.DisplayOrder = 50
                    g.Parent = pg
                    local top = Instance.new("Frame")
                    top.Name = "TopBar"
                    top.BackgroundColor3 = Color3.new(0, 0, 0)
                    top.BorderSizePixel = 0
                    top.Position = UDim2.new(0, 0, 0, 0)
                    top.Parent = g
                    local bot = Instance.new("Frame")
                    bot.Name = "BottomBar"
                    bot.BackgroundColor3 = Color3.new(0, 0, 0)
                    bot.BorderSizePixel = 0
                    bot.AnchorPoint = Vector2.new(0, 1)
                    bot.Position = UDim2.new(0, 0, 1, 0)
                    bot.Parent = g
                    visState.cinematicGui = g
                end
                local pct = math.clamp(tonumber(visState.cinematicBarHeight) or 10, 4, 18) / 100
                local top = g:FindFirstChild("TopBar")
                local bot = g:FindFirstChild("BottomBar")
                if top then
                    top.Size = UDim2.new(1, 0, pct, 0)
                end
                if bot then
                    bot.Size = UDim2.new(1, 0, pct, 0)
                end
            end

            local function visApplyFpsCap()
                local cap = math.floor(tonumber(visState.fpsCap) or 0)
                if type(setfpscap) == "function" then
                    pcall(setfpscap, cap)
                end
            end

            local function visSyncFpsPing()
                if not visState.fpsPingHud and not visState.perfBudget then
                    if visState.fpsPingConn then
                        pcall(function()
                            visState.fpsPingConn:Disconnect()
                        end)
                        visState.fpsPingConn = nil
                    end
                    if visState.fpsPingGui then
                        pcall(function()
                            visState.fpsPingGui:Destroy()
                        end)
                        visState.fpsPingGui = nil
                        visState.fpsPingLbl = nil
                    end
                    return
                end
                if visState.fpsPingHud then
                    local pg = LP:FindFirstChildOfClass("PlayerGui")
                    if pg and not (visState.fpsPingGui and visState.fpsPingGui.Parent) then
                        local g = Instance.new("ScreenGui")
                        g.Name = "NSMW_PerfHud"
                        g.ResetOnSpawn = false
                        g.DisplayOrder = 100
                        g.Parent = pg
                        local lbl = Instance.new("TextLabel")
                        lbl.Name = "Pill"
                        lbl.AnchorPoint = Vector2.new(1, 0)
                        lbl.Position = UDim2.new(1, -14, 0, 12)
                        lbl.Size = UDim2.fromOffset(156, 26)
                        lbl.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
                        lbl.BackgroundTransparency = 0.22
                        lbl.TextColor3 = Color3.fromRGB(235, 240, 250)
                        lbl.Font = Enum.Font.GothamMedium
                        lbl.TextSize = 12
                        lbl.Text = "60 FPS  ·  -- ms"
                        lbl.Parent = g
                        local cor = Instance.new("UICorner")
                        cor.CornerRadius = UDim.new(0, 7)
                        cor.Parent = lbl
                        local stk = Instance.new("UIStroke")
                        stk.Color = Color3.fromRGB(70, 82, 105)
                        stk.Transparency = 0.45
                        stk.Parent = lbl
                        visState.fpsPingGui = g
                        visState.fpsPingLbl = lbl
                    end
                elseif visState.fpsPingGui then
                    pcall(function()
                        visState.fpsPingGui:Destroy()
                    end)
                    visState.fpsPingGui = nil
                    visState.fpsPingLbl = nil
                end

                if not visState.fpsPingConn then
                    local lastUpd = 0
                    visState.fpsPingConn = RunService.RenderStepped:Connect(function(dt)
                        if S.dead or (not visState.fpsPingHud and not visState.perfBudget) then
                            visSyncFpsPing()
                            return
                        end
                        if dt > 0.0005 then
                            local instFps = 1 / dt
                            visState.fpsSmooth = visState.fpsSmooth * 0.9 + instFps * 0.1
                        end
                        local now = os.clock()
                        if now - lastUpd < 0.35 then
                            return
                        end
                        lastUpd = now
                        if visState.fpsPingLbl and visState.fpsPingLbl.Parent then
                            local okP, ping = pcall(function()
                                return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
                            end)
                            local fpsStr = tostring(math.floor(visState.fpsSmooth + 0.5))
                            local pingStr = (okP and type(ping) == "number") and tostring(math.floor(ping + 0.5))
                                or "--"
                            visState.fpsPingLbl.Text = string.format("%s FPS  ·  %s ms", fpsStr, pingStr)
                        end
                        if visState.perfBudget and visState.weatherEmitter and weatherPresets[visState.weatherMode] then
                            visApplyWeather()
                        end
                    end)
                end
            end

            local function visSetShader(name)
                name = shaderPresets[name] and name or "Default"
                visState.shader = name
                local preset = shaderPresets[name]
                if preset then
                    visState.shaderClockTime = preset.clockTime
                    visState.shaderShadowSoftness = preset.shadowSoftness
                    setWidgetValue(visCtrl.shaderClockTime, preset.clockTime)
                    setWidgetValue(visCtrl.shaderShadowSoftness, preset.shadowSoftness)
                end
                setWidgetValue(visCtrl.shader, name)
                visApplyLighting()
                S.refreshSoon()
                return true, "shader: " .. name
            end

            local function visApplyZoom()
                if visState.unlockZoom then
                    if not visState.zoomOrig then
                        visState.zoomOrig = {
                            maxZoom = LP.CameraMaxZoomDistance,
                            mode = LP.CameraMode,
                        }
                    end
                    LP.CameraMode = Enum.CameraMode.Classic
                    LP.CameraMaxZoomDistance = visState.maxZoom
                elseif visState.zoomOrig then
                    local o = visState.zoomOrig
                    visState.zoomOrig = nil
                    pcall(function()
                        LP.CameraMaxZoomDistance = o.maxZoom
                        LP.CameraMode = o.mode
                    end)
                end
            end

            local function visSyncFreeCam()
                if not visState.freeCam then
                    if visState.freeCamConn then
                        pcall(function()
                            visState.freeCamConn:Disconnect()
                        end)
                        visState.freeCamConn = nil
                    end
                    local cam = workspace.CurrentCamera
                    if cam and cam.CameraType == Enum.CameraType.Scriptable then
                        cam.CameraType = Enum.CameraType.Custom
                    end
                    return
                end
                if visState.freeCamConn then
                    return
                end
                local cam = workspace.CurrentCamera
                if not cam then
                    return
                end
                local cf = cam.CFrame
                cam.CameraType = Enum.CameraType.Scriptable
                visState.freeCamConn = RunService.RenderStepped:Connect(function(dt)
                    if S.dead or not visState.freeCam then
                        visSyncFreeCam()
                        return
                    end
                    local c = workspace.CurrentCamera
                    if not c then
                        return
                    end
                    c.CameraType = Enum.CameraType.Scriptable
                    local move = Vector3.zero
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                        move += cf.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                        move -= cf.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        move += cf.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        move -= cf.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.E) then
                        move += Vector3.new(0, 1, 0)
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
                        move -= Vector3.new(0, 1, 0)
                    end
                    local delta = UserInputService:GetMouseDelta()
                    if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
                        local yaw = CFrame.Angles(0, -delta.X * 0.004, 0)
                        local pitch = CFrame.Angles(-delta.Y * 0.004, 0, 0)
                        cf = CFrame.new(cf.Position) * yaw * (cf - cf.Position) * pitch
                    end
                    local spd = visState.freeCamSpeed * (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 2 or 1)
                    if move.Magnitude > 0 then
                        cf = cf + move.Unit * spd * dt
                    end
                    c.CFrame = cf
                end)
            end

            local function visReset()
                visState.espNextbots = false
                visState.espDowned = false
                visState.espPlayers = false
                visState.espCollectables = false
                visState.espStars = false
                visState.espBoosts = false
                visState.espElf = false
                visState.espTracers = false
                visState.dangerAlert = false
                visState.fullbright = false
                visState.noFog = false
                visState.shader = "Default"
                visState.shaderSky = "Map Default"
                visState.shaderFuture = false
                visState.shaderDof = false
                visState.shaderReflect = false
                visState.shaderReflectMode = "Glass + Glossy"
                visState.shaderReflectAmount = 0.45
                visState.shaderStrength = 1.0
                visState.shaderBloomScale = 0.75
                visState.shaderSatOffset = 0.0
                visState.shaderContrastOffset = 0.0
                visState.shaderExposure = 0.0
                visState.shaderShadowSoftness = 0.2
                visState.shaderTimeLock = true
                visState.shaderClockTime = 13.5
                visState.shaderGlossy = true
                visState.weatherMode = "Off"
                visState.weatherSound = false
                visState.worldLightsBoost = false
                visState.neonBoost = false
                visState.cloudsEnabled = false
                visState.skyMotion = false
                visState.waterOptics = false
                visState.charGlow = false
                visState.charCelMode = "Off"
                visState.charReflect = false
                visState.camSway = false
                visState.hideGameGui = false
                visState.cinematicBars = false
                visState.fpsPingHud = false
                visState.perfBudget = false
                visState.fovEnabled = false
                visState.noShake = false
                visState.unlockZoom = false
                visState.freeCam = false
                visState.speedHud = false
                local prevMute = S.muting
                S.muting = true
                for _, w in pairs(visChk) do
                    setTicked(w, false)
                end
                S.muting = prevMute
                visSyncShaderControls()
                visClearShake()
                visClearReflect()
                visClearWeather()
                visClearWorldLights()
                visClearNeon()
                visApplyClouds()
                visSyncSkyMotion()
                visApplyWater()
                visClearCharFx()
                visSyncCamSway()
                visApplyHideGui()
                visApplyCinematicBars()
                visSyncFpsPing()
                visSyncFreeCam()
                visApplyZoom()
                visDropGui()
                visApplyLighting()
                visApplyFov()
            end

            local visTop, visual =
                dashboard(tab, "Visuals", { "ESP", "Appearance", "Environment", "Weather & FX", "Camera", "HUD" })
            local _, setVisStatus = textLabel(visTop, "all visuals off", "Overlays")
            local _, setVisStatus2 = textLabel(visTop, "fullbright off   no fog off   fov default", "Camera & lighting")

            local vEsp = visual("ESP", "Targets")
            local _, chkBot = chk(vEsp, {
                Label = "Nextbot ESP (name + distance)",
                Value = visState.espNextbots,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espNextbots = v and true or false
                    say("nextbot esp " .. (visState.espNextbots and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkDown = chk(vEsp, {
                Label = "Downed player ESP (revive / carried)",
                Value = visState.espDowned,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espDowned = v and true or false
                    say("downed esp " .. (visState.espDowned and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkPlr = chk(vEsp, {
                Label = "Alive player ESP",
                Value = visState.espPlayers,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espPlayers = v and true or false
                    say("player esp " .. (visState.espPlayers and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkCol = chk(vEsp, {
                Label = "Collectables ESP (Token, EXP, Tickets)",
                Value = visState.espCollectables,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espCollectables = v and true or false
                    say("collectables esp " .. (visState.espCollectables and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkStars = chk(vEsp, {
                Label = "Stars ESP (Event Stars)",
                Value = visState.espStars,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espStars = v and true or false
                    say("stars esp " .. (visState.espStars and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkBoosts = chk(vEsp, {
                Label = "Boosts ESP (Speed, Jump, Invincibility)",
                Value = visState.espBoosts,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espBoosts = v and true or false
                    say("boosts esp " .. (visState.espBoosts and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local _, chkElf = chk(vEsp, {
                Label = "Elf ESP (Event Fleer)",
                Value = visState.espElf,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espElf = v and true or false
                    say("elf esp " .. (visState.espElf and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local vStyle = visual("Appearance", "Overlay style")
            local _, chkTracer = chk(vStyle, {
                Label = "Nextbot Tracers (screen lines to nearest bots)",
                Value = visState.espTracers,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.espTracers = v and true or false
                    visSyncTracers()
                    say("nextbot tracers " .. (visState.espTracers and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            chk(vStyle, {
                Label = "Highlight outline (up to 24 nearest targets)",
                Value = visState.espHighlight,
                Callback = function(_, v)
                    visState.espHighlight = v and true or false
                end,
            })
            chk(vStyle, {
                Label = "Show distance in studs",
                Value = visState.espDistance,
                Callback = function(_, v)
                    visState.espDistance = v and true or false
                end,
            })

            local vAlert = visual("HUD", "Danger alert & speed")
            local _, chkDanger = chk(vAlert, {
                Label = "Nearest Nextbot warning banner",
                Value = visState.dangerAlert,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.dangerAlert = v and true or false
                    S.refreshSoon()
                end,
            })
            sld(vAlert, {
                Label = "Warning distance (studs)",
                Value = visState.dangerRange,
                MinValue = 15,
                MaxValue = 120,
                Format = "%.0f studs",
                Callback = function(_, v)
                    visState.dangerRange = math.floor(v + 0.5)
                end,
            })

            local vLight = visual("Environment", "Lighting")
            local _, chkFb = chk(vLight, {
                Label = "Fullbright",
                Value = visState.fullbright,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.fullbright = v and true or false
                    visApplyLighting()
                    S.refreshSoon()
                end,
            })
            local _, chkFog = chk(vLight, {
                Label = "No Fog (clear Atmosphere & FogEnd)",
                Value = visState.noFog,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.noFog = v and true or false
                    visApplyLighting()
                    S.refreshSoon()
                end,
            })

            local vShader = visual("Environment", "Shaders Pack")
            local ddShader = vShader:create_dropdown({
                title = "Shader Preset",
                options = shaderOrder,
                default = visState.shader,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visSetShader(v)
                end,
            })
            local ddSky = vShader:create_dropdown({
                title = "Skybox",
                options = skyOrder,
                default = visState.shaderSky,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.shaderSky = skyPresets[v] and v or "Map Default"
                    visApplyLighting()
                    S.refreshSoon()
                end,
            })
            local _, chkShaderFuture = chk(vShader, {
                Label = "Force Future Lighting (RTX / Ultra)",
                Value = visState.shaderFuture,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.shaderFuture = v and true or false
                    visApplyLighting()
                    S.refreshSoon()
                end,
            })
            local _, chkShaderGlossy = chk(vShader, {
                Label = "Glossy Reflections (Specular HD)",
                Value = visState.shaderGlossy,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.shaderGlossy = v and true or false
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, chkShaderDof = chk(vShader, {
                Label = "Cinematic Depth of Field (Soft Background)",
                Value = visState.shaderDof,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.shaderDof = v and true or false
                    visApplyLighting()
                end,
            })
            local _, chkShaderReflect = chk(vShader, {
                Label = "Mirror Glass & Glossy Surfaces (Fake SSR)",
                Value = visState.shaderReflect,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.shaderReflect = v and true or false
                    visApplyReflect(true)
                    S.refreshSoon()
                end,
            })
            local ddReflectMode = vShader:create_dropdown({
                title = "Reflection Surface Mode",
                options = reflectOrder,
                default = visState.shaderReflectMode,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.shaderReflectMode = v
                    if visState.shaderReflect then
                        visApplyReflect(true)
                    end
                end,
            })
            local _, sldReflectAmt = sld(vShader, {
                Label = "Reflection Boost (Fake SSR)",
                Value = visState.shaderReflectAmount,
                MinValue = 0.1,
                MaxValue = 0.85,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderReflectAmount = v
                    if visState.shaderReflect then
                        visApplyReflect(true)
                    end
                end,
            })
            local _, sldShaderStr = sld(vShader, {
                Label = "Shader Strength",
                Value = visState.shaderStrength,
                MinValue = 0.2,
                MaxValue = 1.5,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderStrength = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderBloom = sld(vShader, {
                Label = "Bloom Scale",
                Value = visState.shaderBloomScale,
                MinValue = 0,
                MaxValue = 2,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderBloomScale = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderSat = sld(vShader, {
                Label = "Saturation Offset",
                Value = visState.shaderSatOffset,
                MinValue = -0.5,
                MaxValue = 0.6,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderSatOffset = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderCon = sld(vShader, {
                Label = "Contrast Offset",
                Value = visState.shaderContrastOffset,
                MinValue = -0.3,
                MaxValue = 0.5,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderContrastOffset = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderExp = sld(vShader, {
                Label = "Exposure Offset",
                Value = visState.shaderExposure,
                MinValue = -0.5,
                MaxValue = 0.8,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderExposure = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderSoft = sld(vShader, {
                Label = "Shadow Softness",
                Value = visState.shaderShadowSoftness,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.shaderShadowSoftness = v
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, chkShaderTime = chk(vShader, {
                Label = "Override Time of Day",
                Value = visState.shaderTimeLock,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.shaderTimeLock = v and true or false
                    if visState.shader ~= "Default" then
                        visApplyLighting()
                    end
                end,
            })
            local _, sldShaderTime = sld(vShader, {
                Label = "Time of Day",
                Value = visState.shaderClockTime,
                MinValue = 0,
                MaxValue = 24,
                Format = "%.1f",
                Callback = function(_, v)
                    visState.shaderClockTime = v
                    if visState.shader ~= "Default" and visState.shaderTimeLock then
                        visApplyLighting()
                    end
                end,
            })
            btn(vShader, {
                Text = "Reset shaders",
                Size = UDim2.fromOffset(130, 26),
                Callback = function()
                    visState.shader = "Default"
                    visState.shaderSky = "Map Default"
                    visState.shaderFuture = false
                    visState.shaderDof = false
                    visState.shaderReflect = false
                    visState.shaderReflectMode = "Glass + Glossy"
                    visState.shaderReflectAmount = 0.45
                    visState.shaderStrength = 1.0
                    visState.shaderBloomScale = 0.75
                    visState.shaderSatOffset = 0.0
                    visState.shaderContrastOffset = 0.0
                    visState.shaderExposure = 0.0
                    visState.shaderShadowSoftness = 0.2
                    visState.shaderTimeLock = true
                    visState.shaderClockTime = 13.5
                    visState.shaderGlossy = true
                    visSyncShaderControls()
                    visApplyLighting()
                    say("shaders reset")
                    S.refreshSoon()
                end,
            })
            visCtrl.shader = ddShader
            visCtrl.shaderSky = ddSky
            visCtrl.shaderFuture = chkShaderFuture
            visCtrl.shaderDof = chkShaderDof
            visCtrl.shaderReflect = chkShaderReflect
            visCtrl.shaderReflectMode = ddReflectMode
            visCtrl.shaderReflectAmount = sldReflectAmt
            visCtrl.shaderStrength = sldShaderStr
            visCtrl.shaderBloomScale = sldShaderBloom
            visCtrl.shaderSatOffset = sldShaderSat
            visCtrl.shaderContrastOffset = sldShaderCon
            visCtrl.shaderExposure = sldShaderExp
            visCtrl.shaderShadowSoftness = sldShaderSoft
            visCtrl.shaderGlossy = chkShaderGlossy
            visCtrl.shaderTimeLock = chkShaderTime
            visCtrl.shaderClockTime = sldShaderTime

            local vWorldFx = visual("Environment", "World Lights, Clouds & Water")
            local _, chkWL = chk(vWorldFx, {
                Label = "World Lights Boost (Lanterns & Lamps)",
                Value = visState.worldLightsBoost,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.worldLightsBoost = v and true or false
                    visApplyWorldLights(true)
                end,
            })
            local _, sldWLScale = sld(vWorldFx, {
                Label = "World Lights Brightness",
                Value = visState.worldLightsScale,
                MinValue = 0.5,
                MaxValue = 3.0,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.worldLightsScale = v
                    if visState.worldLightsBoost then
                        visApplyWorldLights(true)
                    end
                end,
            })
            local _, sldWLRange = sld(vWorldFx, {
                Label = "World Lights Range",
                Value = visState.worldLightsRange,
                MinValue = 0.5,
                MaxValue = 2.5,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.worldLightsRange = v
                    if visState.worldLightsBoost then
                        visApplyWorldLights(true)
                    end
                end,
            })
            local _, chkNeon = chk(vWorldFx, {
                Label = "World Neon Boost (Emissive Lift)",
                Value = visState.neonBoost,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.neonBoost = v and true or false
                    visApplyNeon(true)
                end,
            })
            local _, sldNeonInt = sld(vWorldFx, {
                Label = "Neon Intensity",
                Value = visState.neonIntensity,
                MinValue = 0.1,
                MaxValue = 1.0,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.neonIntensity = v
                    if visState.neonBoost then
                        visApplyNeon(true)
                    end
                end,
            })
            local _, chkClouds = chk(vWorldFx, {
                Label = "Dynamic 3D Clouds",
                Value = visState.cloudsEnabled,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.cloudsEnabled = v and true or false
                    visApplyClouds()
                end,
            })
            local _, sldCloudsCover = sld(vWorldFx, {
                Label = "Clouds Cover",
                Value = visState.cloudsCover,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.cloudsCover = v
                    if visState.cloudsEnabled then
                        visApplyClouds()
                    end
                end,
            })
            local _, sldCloudsDensity = sld(vWorldFx, {
                Label = "Clouds Density",
                Value = visState.cloudsDensity,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.cloudsDensity = v
                    if visState.cloudsEnabled then
                        visApplyClouds()
                    end
                end,
            })
            local _, chkSkyMotion = chk(vWorldFx, {
                Label = "Sky Motion (Auto Day / Night Cycle)",
                Value = visState.skyMotion,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.skyMotion = v and true or false
                    visSyncSkyMotion()
                end,
            })
            local _, sldSkyMotionSpd = sld(vWorldFx, {
                Label = "Sky Motion Speed",
                Value = visState.skyMotionSpeed,
                MinValue = 0.05,
                MaxValue = 2.0,
                Format = "%.2f hr/s",
                Callback = function(_, v)
                    visState.skyMotionSpeed = v
                end,
            })
            local _, chkWater = chk(vWorldFx, {
                Label = "Water Optics (Reflective Clear Water)",
                Value = visState.waterOptics,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.waterOptics = v and true or false
                    visApplyWater()
                end,
            })
            local _, sldWaterRef = sld(vWorldFx, {
                Label = "Water Reflectance",
                Value = visState.waterReflect,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.waterReflect = v
                    if visState.waterOptics then
                        visApplyWater()
                    end
                end,
            })
            local _, sldWaterTrans = sld(vWorldFx, {
                Label = "Water Transparency",
                Value = visState.waterTrans,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.waterTrans = v
                    if visState.waterOptics then
                        visApplyWater()
                    end
                end,
            })

            visCtrl.worldLightsBoost = chkWL
            visCtrl.worldLightsScale = sldWLScale
            visCtrl.worldLightsRange = sldWLRange
            visCtrl.neonBoost = chkNeon
            visCtrl.neonIntensity = sldNeonInt
            visCtrl.cloudsEnabled = chkClouds
            visCtrl.cloudsCover = sldCloudsCover
            visCtrl.cloudsDensity = sldCloudsDensity
            visCtrl.skyMotion = chkSkyMotion
            visCtrl.skyMotionSpeed = sldSkyMotionSpd
            visCtrl.waterOptics = chkWater
            visCtrl.waterReflect = sldWaterRef
            visCtrl.waterTrans = sldWaterTrans

            local vWeather = visual("Weather & FX", "World Weather & Soundscapes")
            local ddWeather = vWeather:create_dropdown({
                title = "Weather Effect",
                options = weatherOrder,
                default = visState.weatherMode,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.weatherMode = weatherPresets[v] and v or "Off"
                    visApplyWeather()
                    S.refreshSoon()
                end,
            })
            local _, sldWDens = sld(vWeather, {
                Label = "Weather Density",
                Value = visState.weatherDensity,
                MinValue = 0.2,
                MaxValue = 2.0,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.weatherDensity = v
                    if visState.weatherMode ~= "Off" then
                        visApplyWeather()
                    end
                end,
            })
            local _, sldWSpd = sld(vWeather, {
                Label = "Weather Speed",
                Value = visState.weatherSpeed,
                MinValue = 0.3,
                MaxValue = 2.0,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.weatherSpeed = v
                    if visState.weatherMode ~= "Off" then
                        visApplyWeather()
                    end
                end,
            })
            local _, sldWSize = sld(vWeather, {
                Label = "Particle Size",
                Value = visState.weatherSize,
                MinValue = 0.5,
                MaxValue = 2.0,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.weatherSize = v
                    if visState.weatherMode ~= "Off" then
                        visApplyWeather()
                    end
                end,
            })
            local _, chkWSnd = chk(vWeather, {
                Label = "Ambient Soundscape",
                Value = visState.weatherSound,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.weatherSound = v and true or false
                    visApplyWeather()
                end,
            })
            local _, sldWSndVol = sld(vWeather, {
                Label = "Soundscape Volume",
                Value = visState.weatherSoundVol,
                MinValue = 0,
                MaxValue = 1,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.weatherSoundVol = v
                    if visState.weatherSound and visState.weatherMode ~= "Off" then
                        visApplyWeather()
                    end
                end,
            })
            visCtrl.weatherMode = ddWeather
            visCtrl.weatherDensity = sldWDens
            visCtrl.weatherSpeed = sldWSpd
            visCtrl.weatherSize = sldWSize
            visCtrl.weatherSound = chkWSnd
            visCtrl.weatherSoundVol = sldWSndVol

            local vCharFx = visual("Weather & FX", "Character Visual FX")
            local _, chkCharGlow = chk(vCharFx, {
                Label = "Character Glow & Rim Light (Self)",
                Value = visState.charGlow,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.charGlow = v and true or false
                    visApplyCharFx()
                end,
            })
            local ddCharTint = vCharFx:create_dropdown({
                title = "Glow Tint",
                options = charTintOrder,
                default = visState.charGlowTint,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.charGlowTint = charTintMap[v] and v or "Warm White"
                    if visState.charGlow then
                        visApplyCharFx()
                    end
                end,
            })
            local _, sldCharBright = sld(vCharFx, {
                Label = "Glow Brightness",
                Value = visState.charGlowBright,
                MinValue = 0.2,
                MaxValue = 4.0,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.charGlowBright = v
                    if visState.charGlow then
                        visApplyCharFx()
                    end
                end,
            })
            local _, sldCharRange = sld(vCharFx, {
                Label = "Glow Range (studs)",
                Value = visState.charGlowRange,
                MinValue = 6,
                MaxValue = 30,
                Format = "%.0f",
                Callback = function(_, v)
                    visState.charGlowRange = math.floor(v + 0.5)
                    if visState.charGlow then
                        visApplyCharFx()
                    end
                end,
            })
            local ddCharCel = vCharFx:create_dropdown({
                title = "Character Cel Shading (Outline)",
                options = charCelModeOrder,
                default = visState.charCelMode,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.charCelMode = v
                    visApplyCharFx()
                end,
            })
            local ddCharCelCol = vCharFx:create_dropdown({
                title = "Cel Outline Color",
                options = charCelColorOrder,
                default = visState.charCelColor,
                callback = function(v)
                    if S.muting then
                        return
                    end
                    visState.charCelColor = charCelColorMap[v] and v or "Ink Black"
                    if visState.charCelMode ~= "Off" then
                        visApplyCharFx()
                    end
                end,
            })
            local _, chkCharRef = chk(vCharFx, {
                Label = "Character Reflection (Glossy Rig)",
                Value = visState.charReflect,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.charReflect = v and true or false
                    visApplyCharFx()
                end,
            })
            local _, sldCharRefAmt = sld(vCharFx, {
                Label = "Character Reflectance",
                Value = visState.charReflectAmt,
                MinValue = 0.1,
                MaxValue = 0.85,
                Format = "%.2f",
                Callback = function(_, v)
                    visState.charReflectAmt = v
                    if visState.charReflect then
                        visApplyCharFx()
                    end
                end,
            })
            visCtrl.charGlow = chkCharGlow
            visCtrl.charGlowTint = ddCharTint
            visCtrl.charGlowBright = sldCharBright
            visCtrl.charGlowRange = sldCharRange
            visCtrl.charCelMode = ddCharCel
            visCtrl.charCelColor = ddCharCelCol
            visCtrl.charReflect = chkCharRef
            visCtrl.charReflectAmt = sldCharRefAmt

            local vCine = visual("HUD", "Cinematic & Performance")
            local _, chkHideGui = chk(vCine, {
                Label = "Hide Game GUI (Clean Screenshot / Record)",
                Value = visState.hideGameGui,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.hideGameGui = v and true or false
                    visApplyHideGui()
                end,
            })
            local _, chkCineBars = chk(vCine, {
                Label = "Cinematic Mode (Letterbox Bars)",
                Value = visState.cinematicBars,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.cinematicBars = v and true or false
                    visApplyCinematicBars()
                end,
            })
            local _, sldCineH = sld(vCine, {
                Label = "Letterbox Bar Height (%)",
                Value = visState.cinematicBarHeight,
                MinValue = 4,
                MaxValue = 18,
                Format = "%.0f%%",
                Callback = function(_, v)
                    visState.cinematicBarHeight = math.floor(v + 0.5)
                    if visState.cinematicBars then
                        visApplyCinematicBars()
                    end
                end,
            })
            local _, chkFpsPing = chk(vCine, {
                Label = "FPS & Ping Counter Pill",
                Value = visState.fpsPingHud,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.fpsPingHud = v and true or false
                    visSyncFpsPing()
                end,
            })
            local _, sldFpsCap = sld(vCine, {
                Label = "FPS Limit (0 = Default / Uncapped)",
                Value = visState.fpsCap,
                MinValue = 0,
                MaxValue = 240,
                Format = "%.0f",
                Callback = function(_, v)
                    visState.fpsCap = math.floor(v + 0.5)
                    visApplyFpsCap()
                end,
            })
            local _, chkPerfBudget = chk(vCine, {
                Label = "Performance Budget (Auto-scale FX < 45 FPS)",
                Value = visState.perfBudget,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.perfBudget = v and true or false
                    visSyncFpsPing()
                end,
            })
            visCtrl.hideGameGui = chkHideGui
            visCtrl.cinematicBars = chkCineBars
            visCtrl.cinematicBarHeight = sldCineH
            visCtrl.fpsPingHud = chkFpsPing
            visCtrl.fpsCap = sldFpsCap
            visCtrl.perfBudget = chkPerfBudget
            local camera = visual("Camera")
            local _, chkFov = chk(camera, {
                Label = "Override Base FOV",
                Value = visState.fovEnabled,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.fovEnabled = v and true or false
                    visApplyFov()
                    S.refreshSoon()
                end,
            })
            local _, chkShake = chk(camera, {
                Label = "No Camera Shake (remove Nextbot fear shake)",
                Value = visState.noShake,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.noShake = v and true or false
                    visSyncShake()
                    S.refreshSoon()
                end,
            })
            local _, chkHud = chk(vAlert, {
                Label = "On-Screen Speed & State HUD",
                Value = visState.speedHud,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.speedHud = v and true or false
                    S.refreshSoon()
                end,
            })
            local _, chkZoom = chk(camera, {
                Label = "Third-Person / Zoom Unlock",
                Value = visState.unlockZoom,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.unlockZoom = v and true or false
                    visApplyZoom()
                    S.refreshSoon()
                end,
            })
            sld(camera, {
                Label = "Max Zoom Distance",
                Value = visState.maxZoom,
                MinValue = 20,
                MaxValue = 300,
                Format = "%.0f",
                Callback = function(_, v)
                    visState.maxZoom = math.floor(v + 0.5)
                    if visState.unlockZoom then
                        visApplyZoom()
                    end
                end,
            })
            local _, chkFreeCam = chk(camera, {
                Label = "FreeCam (Hold RMB to look, WASD/QE, P hotkey)",
                Value = visState.freeCam,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.freeCam = v and true or false
                    visSyncFreeCam()
                    S.refreshSoon()
                end,
            })
            sld(camera, {
                Label = "FreeCam Speed",
                Value = visState.freeCamSpeed,
                MinValue = 20,
                MaxValue = 200,
                Format = "%.0f",
                Callback = function(_, v)
                    visState.freeCamSpeed = math.floor(v + 0.5)
                end,
            })
            sld(camera, {
                Label = "Base FOV",
                Value = visState.fovValue,
                MinValue = 70,
                MaxValue = 120,
                Format = "%.0f",
                Callback = function(_, v)
                    visState.fovValue = math.floor(v + 0.5)
                    if visState.fovEnabled then
                        visApplyFov()
                    end
                    S.refreshSoon()
                end,
            })
            local _, chkCamSway = chk(camera, {
                Label = "Camera Sway & Bank (Cinematic Strafe Tilt)",
                Value = visState.camSway,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    visState.camSway = v and true or false
                    visSyncCamSway()
                end,
            })
            local _, sldCamSway = sld(camera, {
                Label = "Camera Sway Strength",
                Value = visState.camSwayAmount,
                MinValue = 0.2,
                MaxValue = 2.5,
                Format = "%.2fx",
                Callback = function(_, v)
                    visState.camSwayAmount = v
                end,
            })
            visCtrl.camSway = chkCamSway
            visCtrl.camSwayAmount = sldCamSway
            btn(visTop, {
                Text = "Reset visuals",
                Size = UDim2.fromOffset(130, 26),
                Callback = function()
                    visReset()
                    say("visuals reset")
                    S.refreshSoon()
                end,
            })

            visChk.bot = chkBot
            visChk.down = chkDown
            visChk.plr = chkPlr
            visChk.col = chkCol
            visChk.stars = chkStars
            visChk.boosts = chkBoosts
            visChk.elf = chkElf
            visChk.tracer = chkTracer
            visChk.danger = chkDanger
            visChk.fb = chkFb
            visChk.fog = chkFog
            visChk.fov = chkFov
            visChk.shake = chkShake
            visChk.zoom = chkZoom
            visChk.freeCam = chkFreeCam
            visChk.hud = chkHud
            S.visChk = visChk
            S.visSyncTracers = visSyncTracers
            S.visSyncShake = visSyncShake
            S.visApplyZoom = visApplyZoom
            S.visSyncFreeCam = visSyncFreeCam
            S.visApplyWeather = visApplyWeather
            S.visApplyWorldLights = visApplyWorldLights
            S.visApplyNeon = visApplyNeon
            S.visApplyClouds = visApplyClouds
            S.visSyncSkyMotion = visSyncSkyMotion
            S.visApplyWater = visApplyWater
            S.visApplyCharFx = visApplyCharFx
            S.visSyncCamSway = visSyncCamSway
            S.visApplyHideGui = visApplyHideGui
            S.visApplyCinematicBars = visApplyCinematicBars
            S.visSyncFpsPing = visSyncFpsPing
            S.visApplyFpsCap = visApplyFpsCap

            local visFrame = visTop.page.group
            local visSeen = {}
            local function refreshVis(force)
                if not force and visFrame and not visFrame.Visible then
                    return
                end
                local l1
                if not visAnyEsp() then
                    l1 = "esp off   enable a toggle below"
                else
                    local nearStr = visState.nearestBot ~= "-"
                            and string.format(
                                "%s (%d studs)",
                                visState.nearestBot,
                                math.floor(visState.nearestDist + 0.5)
                            )
                        or "none"
                    l1 = string.format(
                        "bots %d   downed %d   collectables %d   nearest %s",
                        visState.counts.bots,
                        visState.counts.downed,
                        visState.counts.cols,
                        nearStr
                    )
                end
                local l2 = string.format(
                    "fullbright %s   no fog %s   shader %s   fov %s",
                    visState.fullbright and "on" or "off",
                    visState.noFog and "on" or "off",
                    tostring(visState.shader or "Default"):lower(),
                    visState.fovEnabled and tostring(visState.fovValue) or "default"
                )
                if visSeen[1] ~= l1 then
                    visSeen[1] = l1
                    setVisStatus(l1)
                end
                if visSeen[2] ~= l2 then
                    visSeen[2] = l2
                    setVisStatus2(l2)
                end
            end
            S.visRefresh = refreshVis
            S.visReset = visReset
            S.visAnyEsp = visAnyEsp
            S.visStepEsp = visStepEsp
            S.visDropGui = visDropGui
            S.visApplyLighting = visApplyLighting
            S.visApplyReflect = visApplyReflect
            S.visApplyFov = visApplyFov
            S.visSetShader = visSetShader
            S.visSyncShaderControls = visSyncShaderControls
        end

        initVisuals(T.Vis, {
            section = section,
            textLabel = textLabel,
            chk = chk,
            sld = sld,
            btn = btn,
            rawContainer = rawContainer,
            setTicked = setTicked,
        })
    end

    local autoTop, automation = dashboard(T.Auto, "Automation", { "Gameplay", "Idle", "Rewards", "Server", "Config" })
    local a1 = automation("Idle", "Idle emote")
    local _, setAutoStatus = textLabel(a1, "-", "Idle emote status")
    S.autoIdleChk = chk(a1, {
        Label = "Play a random emote while standing still",
        Value = S.autoIdle,
        Callback = function(_, v)
            S.autoIdle = v
            S.lastAutoAt = os.clock()
            say("idle emote " .. (v and "on" or "off"))
        end,
    })
    local erow = hbox(a1, 28, 6)
    inputIn(erow, T.Auto, {
        PlaceHolder = "seconds",
        Value = tostring(S.autoEvery),
        Size = UDim2.fromOffset(90, 28),
        Callback = function(_, v)
            local n = tonumber(v)
            if n and n >= 5 and n <= 600 then
                S.autoEvery = math.floor(n)
            end
        end,
    })
    btnIn(erow, T.Auto, {
        Text = "Random now",
        Size = UDim2.fromOffset(110, 28),
        LayoutOrder = 2,
        Callback = function()
            local list = filtered()
            if #list == 0 then
                say("nothing to play", "warn")
                return
            end
            local e = list[math.random(1, #list)]
            local ok, why = playEmote(e.id)
            if not ok then
                say(why, "warn")
            end
            S.refreshSoon()
        end,
    })
    local _, setAutoCount = textLabel(a1, "-", "Plays & errors")

    local a2 = automation("Idle", "Ragdoll", 600)
    chk(a2, {
        Label = "Clear the ragdoll flag before playing",
        Value = S.autoFixRag,
        Callback = function(_, v)
            S.autoFixRag = v
        end,
    })
    local _, setRagStatus = textLabel(a2, "-", "Ragdoll status")
    btn(a2, {
        Text = "Clear now",
        Size = UDim2.fromOffset(110, 26),
        Callback = function()
            local ok, why = clearRagdoll()
            say("ragdoll: " .. tostring(why), ok and "info" or "warn")
            S.refreshSoon()
        end,
    })

    do
        local function initExtras(tab, ui)
            local textLabel, chk, btn = ui.textLabel, ui.chk, ui.btn
            local hbox, btnIn, inputIn, setTicked = ui.hbox, ui.btnIn, ui.inputIn, ui.setTicked

            local HttpService = game:GetService("HttpService")
            local cfgFile = "nsmw_evade.json"

            S.autoRevive = false
            S.autoReviveTp = false
            S.afkSafeSpot = false
            S.autoClaimDaily = false
            S.autoVote = false
            S.autoVoteSlot = 1
            local lastVotedRound = false
            local lastReviveAt = 0
            local codeText = ""

            local function getInteractRemote()
                local r = ReplicatedStorage:FindFirstChild("Remotes")
                local ch = r and r:FindFirstChild("Character")
                return ch and ch:FindFirstChild("Interact")
            end

            local function getVoteRemote()
                local r = ReplicatedStorage:FindFirstChild("Remotes")
                local rd = r and r:FindFirstChild("Round")
                return rd and rd:FindFirstChild("Vote")
            end

            local function findNearestDowned(maxDist)
                local lc = localChar()
                if not (lc and lc.PrimaryPart and lc.DataRegistry) then
                    return nil, "not in round"
                end
                if lc.DataRegistry:Get("Downed") or lc.DataRegistry:Get("Ragdolling") then
                    return nil, "you are downed"
                end
                local plrs = workspace:FindFirstChild("Players")
                if not plrs then
                    return nil, "no players folder"
                end
                local myPos = lc.PrimaryPart.Position
                local best, bestTag, bestDist = nil, nil, maxDist or 12
                for _, m in ipairs(plrs:GetChildren()) do
                    if
                        m:IsA("Model")
                        and m.Name ~= LP.Name
                        and m.PrimaryPart
                        and m:GetAttribute("Team") ~= "Nextbot"
                    then
                        local downed = m:GetAttribute("Downed") == true
                        local carried = m:GetAttribute("Carried")
                        local beingRev = m:GetAttribute("BeingRevived") == true
                        local tag = m:GetAttribute("Tag")
                        if
                            downed
                            and tag ~= nil
                            and (not carried or carried == 0 or carried == false)
                            and not beingRev
                        then
                            local d = (m.PrimaryPart.Position - myPos).Magnitude
                            if d <= bestDist then
                                best, bestTag, bestDist = m, tag, d
                            end
                        end
                    end
                end
                if not best then
                    return nil, "no downed player nearby"
                end
                return bestTag, best.Name, bestDist
            end

            local function reviveNearest(maxDist)
                local rem = getInteractRemote()
                if not rem then
                    return false, "Interact remote missing"
                end
                local tag, name = findNearestDowned(maxDist or 12)
                if not tag then
                    return false, name
                end
                pcall(function()
                    rem:FireServer("Revive", tag, true)
                end)
                pcall(function()
                    rem:FireServer("Revive", tag)
                end)
                return true, "reviving " .. tostring(name)
            end

            local function carryNearest(maxDist)
                local rem = getInteractRemote()
                if not rem then
                    return false, "Interact remote missing"
                end
                local tag, name = findNearestDowned(maxDist or 12)
                if not tag then
                    return false, name
                end
                pcall(function()
                    rem:FireServer("Carry", tag)
                end)
                return true, "carrying " .. tostring(name)
            end

            local function claimDaily()
                local rem = ReplicatedStorage:FindFirstChild("Shared")
                    and ReplicatedStorage.Shared:FindFirstChild("UserData")
                    and ReplicatedStorage.Shared.UserData:FindFirstChild("Remotes")
                    and ReplicatedStorage.Shared.UserData.Remotes:FindFirstChild("ClaimDailyLogin")
                if not rem then
                    return false, "ClaimDailyLogin remote missing"
                end
                local can = nil
                local dlMod = ReplicatedStorage:FindFirstChild("Client")
                    and ReplicatedStorage.Client:FindFirstChild("Services")
                    and ReplicatedStorage.Client.Services:FindFirstChild("UserData")
                    and ReplicatedStorage.Client.Services.UserData:FindFirstChild("DailyLogin")
                if dlMod then
                    local dl = need(dlMod)
                    if dl and type(dl.CanClaim) == "function" then
                        local okC, res = pcall(function()
                            return dl.CanClaim()
                        end)
                        if okC then
                            can = res
                        end
                    end
                end
                if can == false then
                    return false, "already claimed today"
                end
                pcall(function()
                    rem:FireServer()
                end)
                return true, "daily login claim sent"
            end

            local function redeemCode(raw)
                local trimmed = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if trimmed == "" then
                    return false, "enter a code first"
                end
                local rem = ReplicatedStorage:FindFirstChild("Shared")
                    and ReplicatedStorage.Shared:FindFirstChild("UserData")
                    and ReplicatedStorage.Shared.UserData:FindFirstChild("Remotes")
                    and ReplicatedStorage.Shared.UserData.Remotes:FindFirstChild("RedeemCode")
                if not rem then
                    return false, "RedeemCode remote missing"
                end
                pcall(function()
                    rem:FireServer(trimmed)
                end)
                return true, "redeemed: " .. trimmed
            end

            local aGame = automation("Gameplay", "Survival & voting")
            local _, setGameStatus = textLabel(autoTop, "revive off   auto vote off", "Activity")
            local _, chkRevive = chk(aGame, {
                Label = "Auto Revive nearby downed teammates (within 10 studs)",
                Value = S.autoRevive,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    S.autoRevive = v and true or false
                    say("auto revive " .. (S.autoRevive and "on" or "off"))
                end,
            })
            S.autoReviveChk = chkRevive
            local _, chkReviveTp = chk(aGame, {
                Label = "Auto Revive TP (teleport to downed, revive, return)",
                Value = S.autoReviveTp,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    S.autoReviveTp = v and true or false
                    say("auto revive tp " .. (S.autoReviveTp and "on" or "off"))
                end,
            })
            local _, chkAfkSafe = chk(aGame, {
                Label = "AFK Safe Spot (TP up when Nextbot approaches)",
                Value = S.afkSafeSpot,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    S.afkSafeSpot = v and true or false
                    say("afk safe spot " .. (S.afkSafeSpot and "on" or "off"))
                end,
            })
            local gRow = hbox(aGame, 26, 6)
            btnIn(gRow, tab, {
                Text = "Revive nearest",
                Size = UDim2.fromOffset(125, 26),
                LayoutOrder = 1,
                Callback = function()
                    local ok, why = reviveNearest(14)
                    say("revive: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            btnIn(gRow, tab, {
                Text = "Carry nearest",
                Size = UDim2.fromOffset(120, 26),
                LayoutOrder = 2,
                Callback = function()
                    local ok, why = carryNearest(14)
                    say("carry: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            local _, chkVote = chk(aGame, {
                Label = "Auto Vote Map when voting starts",
                Value = S.autoVote,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    S.autoVote = v and true or false
                    say("auto vote " .. (S.autoVote and "on" or "off"))
                end,
            })
            local vRow = hbox(aGame, 26, 6)
            local voteSlotBtn
            voteSlotBtn = btnIn(vRow, tab, {
                Title = "Vote slot",
                Text = "Vote slot: 1",
                Size = UDim2.fromOffset(115, 26),
                LayoutOrder = 1,
                Callback = function()
                    S.autoVoteSlot = (S.autoVoteSlot % 4) + 1
                    pcall(function()
                        voteSlotBtn.Text = "Vote slot: " .. tostring(S.autoVoteSlot)
                    end)
                    say("auto vote slot " .. tostring(S.autoVoteSlot))
                end,
            })
            btnIn(vRow, tab, {
                Text = "Vote now",
                Size = UDim2.fromOffset(95, 26),
                LayoutOrder = 2,
                Callback = function()
                    local rem = getVoteRemote()
                    if rem then
                        pcall(function()
                            rem:FireServer(S.autoVoteSlot)
                        end)
                        say("voted map slot " .. tostring(S.autoVoteSlot))
                    end
                end,
            })

            local aRew = automation("Rewards", "Daily rewards & codes")
            local _, setRewStatus = textLabel(aRew, "daily login & promo codes")
            local _, chkAutoDaily = chk(aRew, {
                Label = "Auto-Claim Daily Login on load",
                Value = S.autoClaimDaily,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    S.autoClaimDaily = v and true or false
                    if S.autoClaimDaily then
                        local ok, why = claimDaily()
                        setRewStatus(why)
                        say("daily: " .. tostring(why), ok and "info" or "warn")
                    end
                end,
            })
            btn(aRew, {
                Text = "Claim Daily Login",
                Size = UDim2.fromOffset(150, 26),
                Callback = function()
                    local ok, why = claimDaily()
                    setRewStatus(why)
                    say("daily: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            local cRow = hbox(aRew, 28, 6)
            inputIn(cRow, tab, {
                PlaceHolder = "promo code...",
                Value = "",
                Size = UDim2.fromOffset(180, 28),
                Callback = function(_, v)
                    codeText = tostring(v or "")
                end,
            })
            btnIn(cRow, tab, {
                Text = "Redeem",
                Size = UDim2.fromOffset(90, 28),
                LayoutOrder = 2,
                Callback = function()
                    local ok, why = redeemCode(codeText)
                    setRewStatus(why)
                    say("code: " .. tostring(why), ok and "info" or "warn")
                end,
            })

            local aSrv = automation("Server", "Rejoin & server hop")
            local _, setSrvStatus = textLabel(aSrv, "current place: " .. tostring(game.PlaceId))
            local srvRow = hbox(aSrv, 26, 6)
            btnIn(srvRow, tab, {
                Text = "Rejoin Server",
                Size = UDim2.fromOffset(125, 26),
                LayoutOrder = 1,
                Callback = function()
                    setSrvStatus("rejoining...")
                    pcall(function()
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
                    end)
                end,
            })
            btnIn(srvRow, tab, {
                Text = "Server Hop (Low Pop)",
                Size = UDim2.fromOffset(155, 26),
                LayoutOrder = 2,
                Callback = function()
                    setSrvStatus("searching servers...")
                    task.spawn(function()
                        local url = string.format(
                            "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=50",
                            game.PlaceId
                        )
                        local ok, res = pcall(function()
                            return HttpService:JSONDecode(game:HttpGet(url))
                        end)
                        if ok and type(res) == "table" and type(res.data) == "table" then
                            for _, srv in ipairs(res.data) do
                                if
                                    type(srv) == "table"
                                    and srv.id ~= game.JobId
                                    and (tonumber(srv.playing) or 999) < (tonumber(srv.maxPlayers) or 0)
                                then
                                    setSrvStatus("hopping to " .. tostring(srv.playing) .. " players")
                                    pcall(function()
                                        TeleportService:TeleportToPlaceInstance(game.PlaceId, srv.id, LP)
                                    end)
                                    return
                                end
                            end
                        end
                        setSrvStatus("no open server found")
                    end)
                end,
            })

            local aCfg = automation("Config", "Configuration · nsmw_evade.json")
            local _, setCfgStatus =
                textLabel(aCfg, (type(writefile) == "function") and "ready" or "file api unavailable")

            local cfgProfilesFile = "nsmw_evade_profiles.json"

            local function buildConfigData()
                local vis, mc, ms = S.vis, S.macro, S.moveStats
                return {
                    vis = vis and {
                        espNextbots = vis.espNextbots,
                        espDowned = vis.espDowned,
                        espPlayers = vis.espPlayers,
                        espCollectables = vis.espCollectables,
                        espStars = vis.espStars,
                        espBoosts = vis.espBoosts,
                        espElf = vis.espElf,
                        espTracers = vis.espTracers,
                        espHighlight = vis.espHighlight,
                        espDistance = vis.espDistance,
                        dangerAlert = vis.dangerAlert,
                        dangerRange = vis.dangerRange,
                        fullbright = vis.fullbright,
                        noFog = vis.noFog,
                        shader = vis.shader,
                        shaderSky = vis.shaderSky,
                        shaderFuture = vis.shaderFuture,
                        shaderDof = vis.shaderDof,
                        shaderReflect = vis.shaderReflect,
                        shaderReflectMode = vis.shaderReflectMode,
                        shaderReflectAmount = vis.shaderReflectAmount,
                        shaderStrength = vis.shaderStrength,
                        shaderBloomScale = vis.shaderBloomScale,
                        shaderSatOffset = vis.shaderSatOffset,
                        shaderContrastOffset = vis.shaderContrastOffset,
                        shaderExposure = vis.shaderExposure,
                        shaderShadowSoftness = vis.shaderShadowSoftness,
                        shaderTimeLock = vis.shaderTimeLock,
                        shaderClockTime = vis.shaderClockTime,
                        shaderGlossy = vis.shaderGlossy,
                        weatherMode = vis.weatherMode,
                        weatherDensity = vis.weatherDensity,
                        weatherSpeed = vis.weatherSpeed,
                        weatherSize = vis.weatherSize,
                        weatherSound = vis.weatherSound,
                        weatherSoundVol = vis.weatherSoundVol,
                        worldLightsBoost = vis.worldLightsBoost,
                        worldLightsScale = vis.worldLightsScale,
                        worldLightsRange = vis.worldLightsRange,
                        neonBoost = vis.neonBoost,
                        neonIntensity = vis.neonIntensity,
                        cloudsEnabled = vis.cloudsEnabled,
                        cloudsCover = vis.cloudsCover,
                        cloudsDensity = vis.cloudsDensity,
                        skyMotion = vis.skyMotion,
                        skyMotionSpeed = vis.skyMotionSpeed,
                        waterOptics = vis.waterOptics,
                        waterReflect = vis.waterReflect,
                        waterTrans = vis.waterTrans,
                        charGlow = vis.charGlow,
                        charGlowBright = vis.charGlowBright,
                        charGlowRange = vis.charGlowRange,
                        charGlowTint = vis.charGlowTint,
                        charCelMode = vis.charCelMode,
                        charCelColor = vis.charCelColor,
                        charReflect = vis.charReflect,
                        charReflectAmt = vis.charReflectAmt,
                        camSway = vis.camSway,
                        camSwayAmount = vis.camSwayAmount,
                        hideGameGui = vis.hideGameGui,
                        cinematicBars = vis.cinematicBars,
                        cinematicBarHeight = vis.cinematicBarHeight,
                        fpsPingHud = vis.fpsPingHud,
                        fpsCap = vis.fpsCap,
                        perfBudget = vis.perfBudget,
                        fovEnabled = vis.fovEnabled,
                        fovValue = vis.fovValue,
                        noShake = vis.noShake,
                        unlockZoom = vis.unlockZoom,
                        maxZoom = vis.maxZoom,
                        freeCamSpeed = vis.freeCamSpeed,
                        speedHud = vis.speedHud,
                    } or nil,
                    macro = mc and {
                        edash = mc.edash,
                        edashAuto = mc.edashAuto,
                        edashKeyIdx = mc.edashKeyIdx,
                        edashPower = mc.edashPower,
                        edashGain = mc.edashGain,
                        edashMaxPower = mc.edashMaxPower,
                        edashHop = mc.edashHop,
                        edashSlot = mc.edashSlot,
                        trimp = mc.trimp,
                        trimpAuto = mc.trimpAuto,
                        trimpKeyIdx = mc.trimpKeyIdx,
                        trimpPower = mc.trimpPower,
                        trimpUp = mc.trimpUp,
                        holdBhop = mc.holdBhop,
                        slideAutoSteer = mc.slideAutoSteer,
                        slidePower = mc.slidePower,
                    } or nil,
                    ms = ms and {
                        bhopNative = ms.bhopNative,
                        noEmoteSlow = ms.noEmoteSlow,
                        noSlowdown = ms.noSlowdown,
                        flySpeed = ms.flySpeed,
                        autoDodge = ms.autoDodge,
                        speedMult = ms.speedMult,
                        jumpHeight = ms.jumpHeight,
                        jumpCap = ms.jumpCap,
                        airStrafe = ms.airStrafe,
                    } or nil,
                    auto = {
                        autoIdle = S.autoIdle,
                        autoEvery = S.autoEvery,
                        autoFixRag = S.autoFixRag,
                        autoRevive = S.autoRevive,
                        autoReviveTp = S.autoReviveTp,
                        afkSafeSpot = S.afkSafeSpot,
                        autoClaimDaily = S.autoClaimDaily,
                        autoVote = S.autoVote,
                        autoVoteSlot = S.autoVoteSlot,
                    },
                    event = {
                        autoCollect = S.eventAutoCollect,
                        collectBoosts = S.eventCollectBoosts,
                    },
                    survival = {
                        autoSelfRevive = S.autoSelfRevive,
                        autoSpawnRespawn = S.autoSpawnRespawn,
                        autoWatchAd = S.autoWatchAd,
                    },
                    drip = {
                        emoteAnimSpeed = S.emoteAnimSpeed,
                        multiUnusual = S.multiUnusual,
                        hideOwnedUnusual = S.hideOwnedUnusual,
                        allHeadless = S.allBodyMod.headless,
                        allKorbloxRight = S.allBodyMod.korbloxRight,
                        allKorbloxLeft = S.allBodyMod.korbloxLeft,
                    },
                }
            end

            local function applyConfigData(data, silent, label)
                if type(data) ~= "table" then
                    return false, "invalid config"
                end
                S.muting = true
                if type(data.vis) == "table" and S.vis then
                    local v, vc = S.vis, S.visChk or {}
                    for k, val in pairs(data.vis) do
                        if v[k] ~= nil and type(v[k]) == type(val) then
                            v[k] = val
                        end
                    end
                    if vc.bot then
                        setTicked(vc.bot, v.espNextbots)
                    end
                    if vc.down then
                        setTicked(vc.down, v.espDowned)
                    end
                    if vc.plr then
                        setTicked(vc.plr, v.espPlayers)
                    end
                    if vc.col then
                        setTicked(vc.col, v.espCollectables)
                    end
                    if vc.stars then
                        setTicked(vc.stars, v.espStars)
                    end
                    if vc.boosts then
                        setTicked(vc.boosts, v.espBoosts)
                    end
                    if vc.elf then
                        setTicked(vc.elf, v.espElf)
                    end
                    if vc.tracer then
                        setTicked(vc.tracer, v.espTracers)
                    end
                    if vc.danger then
                        setTicked(vc.danger, v.dangerAlert)
                    end
                    if vc.fb then
                        setTicked(vc.fb, v.fullbright)
                    end
                    if vc.fog then
                        setTicked(vc.fog, v.noFog)
                    end
                    if vc.fov then
                        setTicked(vc.fov, v.fovEnabled)
                    end
                    if vc.shake then
                        setTicked(vc.shake, v.noShake)
                    end
                    if vc.zoom then
                        setTicked(vc.zoom, v.unlockZoom)
                    end
                    if vc.hud then
                        setTicked(vc.hud, v.speedHud)
                    end
                    if S.visSyncShaderControls then
                        pcall(S.visSyncShaderControls)
                    end
                    if S.visApplyLighting then
                        pcall(S.visApplyLighting)
                    end
                    if S.visApplyReflect then
                        pcall(S.visApplyReflect, true)
                    end
                    if S.visApplyWeather then
                        pcall(S.visApplyWeather)
                    end
                    if S.visApplyWorldLights then
                        pcall(S.visApplyWorldLights, true)
                    end
                    if S.visApplyNeon then
                        pcall(S.visApplyNeon, true)
                    end
                    if S.visApplyClouds then
                        pcall(S.visApplyClouds)
                    end
                    if S.visSyncSkyMotion then
                        pcall(S.visSyncSkyMotion)
                    end
                    if S.visApplyWater then
                        pcall(S.visApplyWater)
                    end
                    if S.visApplyCharFx then
                        pcall(S.visApplyCharFx)
                    end
                    if S.visSyncCamSway then
                        pcall(S.visSyncCamSway)
                    end
                    if S.visApplyHideGui then
                        pcall(S.visApplyHideGui)
                    end
                    if S.visApplyCinematicBars then
                        pcall(S.visApplyCinematicBars)
                    end
                    if S.visSyncFpsPing then
                        pcall(S.visSyncFpsPing)
                    end
                    if S.visApplyFpsCap then
                        pcall(S.visApplyFpsCap)
                    end
                    if S.visApplyFov then
                        pcall(S.visApplyFov)
                    end
                    if S.visApplyZoom then
                        pcall(S.visApplyZoom)
                    end
                    if S.visSyncTracers then
                        pcall(S.visSyncTracers)
                    end
                    if S.visSyncShake then
                        pcall(S.visSyncShake)
                    end
                end
                if type(data.macro) == "table" and S.macro then
                    local mc, mchk = S.macro, S.macroChk or {}
                    for k, val in pairs(data.macro) do
                        if mc[k] ~= nil and type(mc[k]) == type(val) then
                            mc[k] = val
                        end
                    end
                    if mchk.edash then
                        setTicked(mchk.edash, mc.edash)
                    end
                    if mchk.edashAuto then
                        setTicked(mchk.edashAuto, mc.edashAuto)
                    end
                    if mchk.trimp then
                        setTicked(mchk.trimp, mc.trimp)
                    end
                    if mchk.trimpAuto then
                        setTicked(mchk.trimpAuto, mc.trimpAuto)
                    end
                    if mchk.holdBhop then
                        setTicked(mchk.holdBhop, mc.holdBhop)
                    end
                    if S.edashSyncBtns then
                        pcall(S.edashSyncBtns)
                    end
                    if S.trimpSyncBtns then
                        pcall(S.trimpSyncBtns)
                    end
                end
                if type(data.ms) == "table" and S.moveStats then
                    local ms, mschk = S.moveStats, S.moveStatsChk or {}
                    for k, val in pairs(data.ms) do
                        if ms[k] ~= nil and type(ms[k]) == type(val) then
                            ms[k] = val
                        end
                    end
                    if mschk.bhopNative then
                        setTicked(mschk.bhopNative, ms.bhopNative)
                    end
                    if mschk.noEmoteSlow then
                        setTicked(mschk.noEmoteSlow, ms.noEmoteSlow)
                    end
                    if mschk.noSlowdown then
                        setTicked(mschk.noSlowdown, ms.noSlowdown)
                    end
                    if mschk.autoDodge then
                        setTicked(mschk.autoDodge, ms.autoDodge)
                    end
                    if S.moveStatsApply then
                        pcall(S.moveStatsApply, false)
                    end
                end
                if type(data.auto) == "table" then
                    local a = data.auto
                    if type(a.autoIdle) == "boolean" then
                        S.autoIdle = a.autoIdle
                    end
                    if type(a.autoEvery) == "number" then
                        S.autoEvery = a.autoEvery
                    end
                    if type(a.autoFixRag) == "boolean" then
                        S.autoFixRag = a.autoFixRag
                    end
                    if type(a.autoRevive) == "boolean" then
                        S.autoRevive = a.autoRevive
                        setTicked(chkRevive, S.autoRevive)
                    end
                    if type(a.autoReviveTp) == "boolean" then
                        S.autoReviveTp = a.autoReviveTp
                        setTicked(chkReviveTp, S.autoReviveTp)
                    end
                    if type(a.afkSafeSpot) == "boolean" then
                        S.afkSafeSpot = a.afkSafeSpot
                        setTicked(chkAfkSafe, S.afkSafeSpot)
                    end
                    if type(a.autoClaimDaily) == "boolean" then
                        S.autoClaimDaily = a.autoClaimDaily
                        setTicked(chkAutoDaily, S.autoClaimDaily)
                        if S.autoClaimDaily then
                            pcall(claimDaily)
                        end
                    end
                    if type(a.autoVote) == "boolean" then
                        S.autoVote = a.autoVote
                        setTicked(chkVote, S.autoVote)
                    end
                    if type(a.autoVoteSlot) == "number" then
                        S.autoVoteSlot = math.clamp(math.floor(a.autoVoteSlot), 1, 4)
                        pcall(function()
                            voteSlotBtn.Text = "Vote slot: " .. tostring(S.autoVoteSlot)
                        end)
                    end
                end
                if type(data.event) == "table" then
                    local e = data.event
                    if not silent and type(e.autoCollect) == "boolean" then
                        S.eventAutoCollect = e.autoCollect
                        if S.eventAutoChk then
                            setTicked(S.eventAutoChk, S.eventAutoCollect)
                        end
                    end
                    if type(e.collectBoosts) == "boolean" then
                        S.eventCollectBoosts = e.collectBoosts
                        if S.eventBoostChk then
                            setTicked(S.eventBoostChk, S.eventCollectBoosts)
                        end
                    end
                    S.eventTarget = nil
                end
                if type(data.survival) == "table" then
                    local s = data.survival
                    if type(s.autoSelfRevive) == "boolean" then
                        S.autoSelfRevive = s.autoSelfRevive
                    end
                    if type(s.autoSpawnRespawn) == "boolean" then
                        S.autoSpawnRespawn = s.autoSpawnRespawn
                    end
                    if type(s.autoWatchAd) == "boolean" then
                        S.autoWatchAd = s.autoWatchAd
                    end
                    if S.survivalSync then
                        pcall(S.survivalSync)
                    end
                end
                if type(data.drip) == "table" then
                    local dr = data.drip
                    if type(dr.emoteAnimSpeed) == "number" then
                        S.emoteAnimSpeed = math.clamp(dr.emoteAnimSpeed, 0.25, 3.0)
                    end
                    if type(dr.multiUnusual) == "boolean" then
                        S.multiUnusual = dr.multiUnusual
                        if S.unusualChk and S.unusualChk.multi then
                            setTicked(S.unusualChk.multi, S.multiUnusual)
                        end
                    end
                    if type(dr.hideOwnedUnusual) == "boolean" then
                        S.hideOwnedUnusual = dr.hideOwnedUnusual
                        if S.unusualChk and S.unusualChk.hideOwned then
                            setTicked(S.unusualChk.hideOwned, S.hideOwnedUnusual)
                        end
                    end
                    if type(dr.allHeadless) == "boolean" then
                        S.allBodyMod.headless = dr.allHeadless
                        if S.allBodyChk and S.allBodyChk.headless then
                            setTicked(S.allBodyChk.headless, dr.allHeadless)
                        end
                    end
                    if type(dr.allKorbloxRight) == "boolean" then
                        S.allBodyMod.korbloxRight = dr.allKorbloxRight
                        if S.allBodyChk and S.allBodyChk.korbloxRight then
                            setTicked(S.allBodyChk.korbloxRight, dr.allKorbloxRight)
                        end
                    end
                    if type(dr.allKorbloxLeft) == "boolean" then
                        S.allBodyMod.korbloxLeft = dr.allKorbloxLeft
                        if S.allBodyChk and S.allBodyChk.korbloxLeft then
                            setTicked(S.allBodyChk.korbloxLeft, dr.allKorbloxLeft)
                        end
                    end
                    if S.syncAllBodyMods then
                        pcall(S.syncAllBodyMods)
                    end
                    pcall(S.syncUnusual)
                end
                S.muting = false
                setCfgStatus("loaded " .. tostring(label or cfgFile))
                if not silent then
                    S.refreshSoon()
                end
                return true, "loaded"
            end

            local profileStore = { active = "Default", autoLoad = true, profiles = {} }
            local function readProfiles()
                if type(readfile) == "function" and type(isfile) == "function" and isfile(cfgProfilesFile) then
                    local okR, raw = pcall(readfile, cfgProfilesFile)
                    if okR and type(raw) == "string" then
                        local okD, parsed = pcall(function()
                            return HttpService:JSONDecode(raw)
                        end)
                        if okD and type(parsed) == "table" then
                            if type(parsed.profiles) == "table" then
                                profileStore.profiles = parsed.profiles
                            end
                            if type(parsed.active) == "string" and parsed.active ~= "" then
                                profileStore.active = parsed.active
                            end
                            if type(parsed.autoLoad) == "boolean" then
                                profileStore.autoLoad = parsed.autoLoad
                            end
                        end
                    end
                end
            end
            local function writeProfiles()
                if type(writefile) ~= "function" then
                    return false, "writefile unavailable"
                end
                local okE, enc = pcall(function()
                    return HttpService:JSONEncode(profileStore)
                end)
                if not okE then
                    return false, "encode failed"
                end
                local okW, err = pcall(writefile, cfgProfilesFile, enc)
                return okW, okW and "saved" or tostring(err)
            end
            readProfiles()

            local function profileNames()
                local names = {}
                local seen = {}
                for k in pairs(profileStore.profiles) do
                    names[#names + 1] = k
                    seen[k] = true
                end
                if not seen["Default"] then
                    table.insert(names, 1, "Default")
                end
                table.sort(names)
                return names
            end

            local selectedProfile = profileStore.active or "Default"
            local profileNameInput = selectedProfile
            local ddProfile = aCfg:create_dropdown({
                title = "Saved Profile",
                options = profileNames(),
                default = selectedProfile,
                callback = function(v)
                    selectedProfile = tostring(v)
                    profileNameInput = selectedProfile
                end,
            })
            local function refreshProfileDropdown()
                if ddProfile and ddProfile.set_options then
                    pcall(function()
                        ddProfile:set_options(profileNames())
                    end)
                end
            end
            inputIn(aCfg, tab, {
                PlaceHolder = "Profile name (e.g. Sakura Night)",
                Value = profileNameInput,
                Size = UDim2.new(1, 0, 0, 28),
                Callback = function(_, v)
                    profileNameInput = tostring(v or ""):match("^%s*(.-)%s*$") or ""
                end,
            })
            chk(aCfg, {
                Label = "Auto-load active profile on startup",
                Value = profileStore.autoLoad,
                Callback = function(_, v)
                    profileStore.autoLoad = v and true or false
                    writeProfiles()
                end,
            })

            local function saveConfig(name)
                local target = (name and name ~= "" and name) or (profileNameInput ~= "" and profileNameInput) or selectedProfile or "Default"
                local data = buildConfigData()
                profileStore.profiles[target] = data
                profileStore.active = target
                selectedProfile = target
                local okP, errP = writeProfiles()
                local okE, encoded = pcall(function()
                    return HttpService:JSONEncode(data)
                end)
                if okE and type(writefile) == "function" then
                    pcall(writefile, cfgFile, encoded)
                end
                refreshProfileDropdown()
                if not okP then
                    return false, errP
                end
                setCfgStatus("saved profile: " .. target)
                return true, "saved " .. target
            end

            local function loadConfig(silent, name)
                readProfiles()
                if silent and profileStore.autoLoad == false then
                    return false, "auto-load disabled"
                end
                local target = (name and name ~= "" and name) or (silent and profileStore.active) or selectedProfile or "Default"
                local pData = profileStore.profiles[target]
                if type(pData) == "table" then
                    profileStore.active = target
                    selectedProfile = target
                    if not silent then
                        writeProfiles()
                    end
                    return applyConfigData(pData, silent, "profile: " .. target)
                end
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
                return applyConfigData(data, silent, cfgFile)
            end

            local cfgRow = hbox(aCfg, 26, 6)
            btnIn(cfgRow, tab, {
                Text = "Save profile",
                Size = UDim2.fromOffset(96, 26),
                LayoutOrder = 1,
                Callback = function()
                    local ok, why = saveConfig(profileNameInput)
                    say("config: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            btnIn(cfgRow, tab, {
                Text = "Load profile",
                Size = UDim2.fromOffset(96, 26),
                LayoutOrder = 2,
                Callback = function()
                    local ok, why = loadConfig(false, selectedProfile)
                    say("config: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            btnIn(cfgRow, tab, {
                Text = "Rename",
                Size = UDim2.fromOffset(74, 26),
                LayoutOrder = 3,
                Callback = function()
                    local newName = profileNameInput
                    if not newName or newName == "" or newName == selectedProfile then
                        setCfgStatus("enter a new name first")
                        return
                    end
                    if profileStore.profiles[selectedProfile] then
                        profileStore.profiles[newName] = profileStore.profiles[selectedProfile]
                        profileStore.profiles[selectedProfile] = nil
                        if profileStore.active == selectedProfile then
                            profileStore.active = newName
                        end
                        selectedProfile = newName
                        writeProfiles()
                        refreshProfileDropdown()
                        setCfgStatus("renamed to " .. newName)
                    else
                        setCfgStatus("save profile first")
                    end
                end,
            })
            btnIn(cfgRow, tab, {
                Text = "Delete",
                Size = UDim2.fromOffset(70, 26),
                LayoutOrder = 4,
                Callback = function()
                    if profileStore.profiles[selectedProfile] then
                        profileStore.profiles[selectedProfile] = nil
                        if profileStore.active == selectedProfile then
                            profileStore.active = "Default"
                        end
                        writeProfiles()
                        refreshProfileDropdown()
                        setCfgStatus("deleted profile: " .. selectedProfile)
                        say("profile deleted: " .. selectedProfile)
                    elseif type(delfile) == "function" and type(isfile) == "function" and isfile(cfgFile) then
                        pcall(delfile, cfgFile)
                        setCfgStatus("deleted " .. cfgFile)
                        say("config deleted")
                    else
                        setCfgStatus("no saved profile")
                    end
                end,
            })

            local importJsonText = ""
            inputIn(aCfg, tab, {
                PlaceHolder = "Paste config JSON to import (or leave empty to use clipboard)",
                Value = "",
                Size = UDim2.new(1, 0, 0, 28),
                Callback = function(_, v)
                    importJsonText = tostring(v or "")
                end,
            })
            local jsonRow = hbox(aCfg, 26, 6)
            btnIn(jsonRow, tab, {
                Text = "Export JSON (Copy)",
                Size = UDim2.fromOffset(135, 26),
                LayoutOrder = 1,
                Callback = function()
                    local okE, encoded = pcall(function()
                        return HttpService:JSONEncode(buildConfigData())
                    end)
                    if not okE then
                        setCfgStatus("export failed")
                        return
                    end
                    local clip = setclipboard or toclipboard
                    if type(clip) == "function" then
                        pcall(clip, encoded)
                        setCfgStatus("copied JSON (" .. tostring(#encoded) .. " chars)")
                        say("config JSON copied to clipboard")
                    else
                        setCfgStatus("clipboard unavailable")
                    end
                end,
            })
            btnIn(jsonRow, tab, {
                Text = "Import JSON",
                Size = UDim2.fromOffset(100, 26),
                LayoutOrder = 2,
                Callback = function()
                    local raw = importJsonText
                    if raw == "" and type(getclipboard) == "function" then
                        local okC, c = pcall(getclipboard)
                        if okC and type(c) == "string" then
                            raw = c
                        end
                    end
                    if raw == "" then
                        setCfgStatus("paste JSON or copy JSON first")
                        return
                    end
                    local okD, data = pcall(function()
                        return HttpService:JSONDecode(raw)
                    end)
                    if not okD or type(data) ~= "table" then
                        setCfgStatus("invalid JSON")
                        return
                    end
                    local okA, why = applyConfigData(data, false, "imported JSON")
                    say("import: " .. tostring(why), okA and "info" or "warn")
                end,
            })
            btnIn(jsonRow, tab, {
                Text = "Reset defaults",
                Size = UDim2.fromOffset(105, 26),
                LayoutOrder = 3,
                Callback = function()
                    if S.visReset then
                        pcall(S.visReset)
                    end
                    if S.moveStatsReset then
                        pcall(S.moveStatsReset)
                    end
                    S.emoteAnimSpeed = 1.0
                    S.multiUnusual = false
                    table.clear(S.multiUnusualIds)
                    S.hideOwnedUnusual = false
                    S.allBodyMod.headless = false
                    S.allBodyMod.korbloxRight = false
                    S.allBodyMod.korbloxLeft = false
                    if S.syncAllBodyMods then
                        pcall(S.syncAllBodyMods)
                    end
                    pcall(S.syncUnusual)
                    setCfgStatus("reset to defaults")
                    say("all settings reset to defaults")
                    S.refreshSoon()
                end,
            })

            loop(function()
                local ssr = nil
                while alive() do
                    task.wait(0.35)
                    if not alive() then
                        break
                    end
                    if S.autoRevive and (os.clock() - lastReviveAt) >= 0.6 then
                        local ok = reviveNearest(10)
                        if ok then
                            lastReviveAt = os.clock()
                        end
                    end
                    if S.autoReviveTp and (os.clock() - lastReviveAt) >= 2.0 then
                        local tag = findNearestDowned(2500)
                        local lc = localChar()
                        if tag and lc and lc.PrimaryPart then
                            local origPos = lc.PrimaryPart.Position
                            local plrs = workspace:FindFirstChild("Players")
                            local targetM
                            if plrs then
                                for _, m in ipairs(plrs:GetChildren()) do
                                    if m:GetAttribute("Tag") == tag then
                                        targetM = m
                                        break
                                    end
                                end
                            end
                            if targetM and targetM.PrimaryPart then
                                safeTeleport(lc, targetM.PrimaryPart.Position, 2)
                                task.wait(0.15)
                                local ok = reviveNearest(16)
                                if ok then
                                    lastReviveAt = os.clock()
                                end
                                task.wait(0.15)
                                safeTeleport(lc, origPos, 2)
                            end
                        end
                    end
                    if S.afkSafeSpot and not S.eventAutoCollect then
                        local lc = localChar()
                        local plrs = workspace:FindFirstChild("Players")
                        if lc and lc.PrimaryPart and plrs and lc.DataRegistry then
                            local okD, downed = pcall(function()
                                return lc.DataRegistry:Get("Downed")
                            end)
                            if not (okD and downed == true) then
                                local pos = lc.PrimaryPart.Position
                                local dangerRange = (S.vis and S.vis.dangerRange) or 45
                                for _, m in ipairs(plrs:GetChildren()) do
                                    if isBotModel(m) and m.PrimaryPart then
                                        if (m.PrimaryPart.Position - pos).Magnitude <= dangerRange then
                                            safeTeleport(lc, pos + Vector3.new(0, 65, 0), 0)
                                            break
                                        end
                                    end
                                end
                            end
                        end
                    end
                    if S.autoVote then
                        if not ssr then
                            local sv = ReplicatedStorage:FindFirstChild("Services")
                            local dt = sv and sv:FindFirstChild("Data")
                            local sr = dt and dt:FindFirstChild("ServerStateRegistryService")
                            if sr then
                                ssr = need(sr)
                            end
                        end
                        if ssr and type(ssr.Get) == "function" then
                            local okV, voting = pcall(function()
                                return ssr:Get("Voting")
                            end)
                            local isVoting = okV and (voting == true)
                            if isVoting and not lastVotedRound then
                                lastVotedRound = true
                                local rem = getVoteRemote()
                                if rem then
                                    pcall(function()
                                        rem:FireServer(S.autoVoteSlot)
                                    end)
                                    say("auto voted map slot " .. tostring(S.autoVoteSlot))
                                end
                            elseif not isVoting then
                                lastVotedRound = false
                            end
                        end
                    else
                        lastVotedRound = false
                    end
                end
            end)

            S.extrasRefresh = function()
                setGameStatus(
                    string.format(
                        "revive %s   auto vote %s (slot %d)",
                        S.autoRevive and "on" or "off",
                        S.autoVote and "on" or "off",
                        S.autoVoteSlot
                    )
                )
            end
            S.saveConfig = saveConfig
            S.loadConfig = loadConfig
            S.claimDaily = claimDaily
            S.redeemCode = redeemCode
            S.reviveNearest = reviveNearest
            S.carryNearest = carryNearest
        end

        initExtras(T.Auto, {
            section = section,
            textLabel = textLabel,
            chk = chk,
            btn = btn,
            hbox = hbox,
            btnIn = btnIn,
            inputIn = inputIn,
            setTicked = setTicked,
        })
    end

    do
        local function initMovement(tab, ui)
            local textLabel, chk, sld, btn = ui.textLabel, ui.chk, ui.sld, ui.btn
            local hbox, btnIn, setTicked = ui.hbox, ui.btnIn, ui.setTicked

            local MV = { base = nil, triedAt = 0, cs = nil, cm = nil }

            local function at(root, ...)
                local node = root
                for _, name in ipairs({ ... }) do
                    node = node and node:FindFirstChild(name)
                end
                return node
            end

            local function mvModules()
                if MV.base then
                    return
                end
                if os.clock() - MV.triedAt < 2 then
                    return
                end
                MV.triedAt = os.clock()
                MV.base = need(
                    at(
                        ReplicatedStorage,
                        "Objects",
                        "Game",
                        "Character",
                        "Client",
                        "Movement",
                        "MoveStats",
                        "BaseStats"
                    )
                )
            end

            local mvLive, movement = dashboard(tab, "Movement", { "E-Dash", "Trimp", "Traversal", "Stats", "Advanced" })
            local movementMetrics = metrics(mvLive, { "Studs/s", "State", "Macros on" })
            local advanced = movement("Advanced", "Movement diagnostics")
            local _, setMvLive = textLabel(advanced, "waiting for a round", "Character")
            local _, setMvBase = textLabel(advanced, "-", "Base movement")
            local mvCtl = hbox(mvLive, 26, 6)
            btnIn(mvCtl, tab, {
                Text = "Refresh",
                Size = UDim2.fromOffset(90, 26),
                LayoutOrder = 1,
                Callback = function()
                    S.refreshSoon()
                    say("movement: refresh")
                end,
            })
            local edashKeys = {
                { name = "V", code = Enum.KeyCode.V },
                { name = "F", code = Enum.KeyCode.F },
                { name = "LeftShift", code = Enum.KeyCode.LeftShift },
                { name = "X", code = Enum.KeyCode.X },
                { name = "Q", code = Enum.KeyCode.Q },
            }
            local trimpKeys = {
                { name = "G", code = Enum.KeyCode.G },
                { name = "C", code = Enum.KeyCode.C },
                { name = "R", code = Enum.KeyCode.R },
                { name = "T", code = Enum.KeyCode.T },
                { name = "Z", code = Enum.KeyCode.Z },
            }

            local MC = {
                edash = false,
                edashKeyIdx = 1,
                edashPower = 2300,
                edashGain = 120,
                edashMaxPower = 4800,
                edashSpeed = 0,
                edashHop = true,
                edashSlot = 0,
                edashLast = 0,
                edashCount = 0,
                edashAuto = false,
                edashAutoEmoted = false,
                trimp = false,
                trimpAuto = false,
                trimpKeyIdx = 1,
                trimpPower = 3200,
                trimpUp = 68,
                trimpLast = 0,
                trimpCount = 0,
                holdBhop = false,
                bhop = false,
                slide = false,
                slideAutoSteer = false,
                slidePower = 0,
                slideEntryMag = 0,
                slideHop = false,
                wallhop = false,
                spam = false,
                slideArmed = false,
                crouchHeld = false,
                airJumped = false,
                lastJump = 0,
                lastSlideHop = 0,
                bhopCount = 0,
                bhopPeak = 0,
                djCount = 0,
                djVy = 0,
                slidePin = 0,
                slideSpeed = 0,
                dirF = -1,
                dirB = 0,
                dirL = 0,
                dirR = 0,
                dirAt = 0,
                spamLast = 0,
                spamCount = 0,
                note = "off",
            }
            S.macro = MC

            local MS = {
                bhopNative = false,
                noEmoteSlow = false,
                noSlowdown = false,
                fly = false,
                flySpeed = 65,
                noclip = false,
                autoDodge = false,
                speedMult = 1.0,
                jumpHeight = 3.0,
                jumpCap = 1,
                airStrafe = 182,
                touched = false,
                orig = nil,
            }
            S.moveStats = MS

            local function mvRig()
                if not MV.cs then
                    MV.cs = need(at(ReplicatedStorage, "Services", "Asset", "CharacterService"))
                end
                if not MV.cm then
                    local ps = LP:FindFirstChild("PlayerScripts")
                    local pm = ps and ps:FindFirstChild("PlayerModule")
                    if pm then
                        MV.cm = need(pm.ControlModule)
                    end
                end
                if not MV.cs then
                    return nil
                end
                local ok, lc = pcall(function()
                    return MV.cs:GetLocalCharacter()
                end)
                if not ok or not lc then
                    return nil
                end
                local mv = lc.Movement
                local dr = lc.DataRegistry
                local hrp = lc.PrimaryPart
                if not (mv and dr and hrp) then
                    return nil
                end
                local ac = nil
                if MV.cm then
                    local ok2, v = pcall(function()
                        return MV.cm.activeController
                    end)
                    if ok2 then
                        ac = v
                    end
                end
                return lc, mv, dr, hrp, ac
            end

            local function crouchKey(mv, down)
                pcall(function()
                    mv:KeyUsed({ Key = "Crouching", Down = down })
                end)
            end

            local function setDir(ac, f, b, l, r)
                if not ac then
                    return
                end
                if ac.forwardValue == f and ac.backwardValue == b and ac.leftValue == l and ac.rightValue == r then
                    return
                end
                ac.forwardValue, ac.backwardValue, ac.leftValue, ac.rightValue = f, b, l, r
                pcall(function()
                    ac:UpdateMovement(Enum.UserInputState.Begin)
                end)
            end

            local function clearDir(ac)
                if not ac then
                    return
                end
                pcall(function()
                    ac:UpdateMovement(Enum.UserInputState.Cancel)
                end)
                ac.forwardValue, ac.backwardValue, ac.leftValue, ac.rightValue = 0, 0, 0, 0
            end

            local function pickDir(lc, hrp)
                local cam = workspace.CurrentCamera
                if not cam then
                    return -1, 0, 0, 0
                end
                local f = cam.CFrame.LookVector
                f = Vector3.new(f.X, 0, f.Z)
                if f.Magnitude < 0.01 then
                    f = Vector3.new(0, 0, -1)
                end
                f = f.Unit
                local r = Vector3.new(f.Z, 0, -f.X)
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                local filter = {}
                if lc and lc.Model then
                    filter[#filter + 1] = lc.Model
                end
                filter[#filter + 1] = cam
                local rig = rigModel()
                if rig then
                    filter[#filter + 1] = rig
                end
                params.FilterDescendantsInstances = filter
                local origin = hrp.Position + Vector3.new(0, 1.5, 0)
                local cands = {
                    { -1, 0, 0, 0, f },
                    { 1, 0, 0, 0, -f },
                    { 0, 0, 0, -1, r },
                    { 0, 0, -1, 0, -r },
                }
                local best, bestD = cands[1], -1
                for _, c in ipairs(cands) do
                    local hit = workspace:Raycast(origin, c[5] * 140, params)
                    local d = hit and hit.Distance or 140
                    if d > bestD then
                        bestD = d
                        best = c
                    end
                end
                return best[1], best[2], best[3], best[4]
            end

            local function msIsCustom()
                return MS.bhopNative
                    or MS.noEmoteSlow
                    or MS.noSlowdown
                    or math.abs(MS.speedMult - 1.0) > 0.01
                    or math.abs(MS.jumpHeight - 3.0) > 0.05
                    or MS.jumpCap ~= 1
                    or math.abs(MS.airStrafe - 182) > 1
            end

            local function applyMoveStats(forceRestore)
                S.syncEmoteSpeed()
                local _, mv = mvRig()
                if not (mv and mv.MoveStats and mv.MoveStats.MoveStats) then
                    return
                end
                local msc = mv.MoveStats
                local st = msc.MoveStats
                if MS.emoteStats and (forceRestore or not MS.noEmoteSlow or MS.emoteStats ~= msc) then
                    if MS.emoteStats.SpeedChanges.Emote == 1 then
                        MS.emoteStats:SpeedChange("Emote", MS.previousEmoteSpeed)
                    end
                    MS.emoteStats, MS.previousEmoteSpeed = nil, nil
                end
                local custom = (not forceRestore) and msIsCustom()
                if not custom and not MS.touched then
                    return
                end

                if not MS.orig then
                    mvModules()
                    local b = MV.base
                    MS.orig = {
                        BhopEnabled = (b and b.BhopEnabled) or false,
                        JumpHeight = (b and b.JumpHeight) or 3,
                        JumpCap = (b and b.JumpCap) or 1,
                        AirStrafeAcceleration = (b and b.AirStrafeAcceleration) or 182,
                    }
                end

                if custom then
                    MS.touched = true
                    st.BhopEnabled = MS.bhopNative and true or MS.orig.BhopEnabled
                    st.JumpHeight = MS.jumpHeight
                    st.JumpCap = MS.jumpCap
                    st.AirStrafeAcceleration = MS.airStrafe
                    local mult = (math.abs(MS.speedMult - 1.0) > 0.01) and MS.speedMult or nil
                    pcall(function()
                        msc:SpeedChange("NSMW", mult)
                    end)
                    if
                        MS.noEmoteSlow
                        and msc.SpeedChanges
                        and msc.SpeedChanges.Emote ~= nil
                        and msc.SpeedChanges.Emote < 1
                    then
                        MS.emoteStats, MS.previousEmoteSpeed = msc, msc.SpeedChanges.Emote
                        pcall(function()
                            msc:SpeedChange("Emote", 1)
                        end)
                    elseif not msc.SpeedChanges or msc.SpeedChanges.Emote == nil then
                        MS.emoteStats, MS.previousEmoteSpeed = nil, nil
                    end
                    if MS.noSlowdown and type(msc.SpeedChanges) == "table" then
                        for k, val in pairs(msc.SpeedChanges) do
                            if k ~= "NSMW" and k ~= "Emote" and type(val) == "number" and val < 1 then
                                pcall(function()
                                    msc:SpeedChange(k, 1)
                                end)
                            end
                        end
                    end
                else
                    MS.touched = false
                    st.BhopEnabled = MS.orig.BhopEnabled
                    st.JumpHeight = MS.orig.JumpHeight
                    st.JumpCap = MS.orig.JumpCap
                    st.AirStrafeAcceleration = MS.orig.AirStrafeAcceleration
                    pcall(function()
                        msc:SpeedChange("NSMW", nil)
                    end)
                end
            end

            local msChk = {}
            local function resetMoveStats()
                MS.bhopNative = false
                MS.noEmoteSlow = false
                MS.noSlowdown = false
                MS.fly = false
                MS.noclip = false
                MS.autoDodge = false
                MS.speedMult = 1.0
                MS.jumpHeight = 3.0
                MS.jumpCap = 1
                MS.airStrafe = 182
                local prevMute = S.muting
                S.muting = true
                for _, w in pairs(msChk) do
                    setTicked(w, false)
                end
                S.muting = prevMute
                applyMoveStats(true)
                say("movement stats reset")
            end

            local function triggerEDash(isAuto)
                local now = os.clock()
                if (now - MC.edashLast) < 0.25 then
                    return false, "cooldown"
                end
                local lc, mv, dr, hrp = mvRig()
                if not (lc and mv and dr and hrp) then
                    return false, "not in round"
                end
                local okAlive, isAlive = pcall(function()
                    return mv:IsAlive()
                end)
                if not okAlive or not isAlive then
                    return false, "not alive"
                end
                if dr:Get("Downed") or dr:Get("Ragdolling") then
                    return false, "downed/ragdolled"
                end

                local prevLast = MC.edashLast
                MC.edashLast = now
                local cam = workspace.CurrentCamera
                local look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
                look = Vector3.new(look.X, 0, look.Z)
                if look.Magnitude < 0.01 then
                    look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
                end
                if look.Magnitude < 0.01 then
                    look = Vector3.new(0, 0, -1)
                end
                look = look.Unit
                if not UserInputService:GetFocusedTextBox() then
                    local steer = 0
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        steer += 1
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        steer -= 1
                    end
                    if steer ~= 0 then
                        local right = cam and cam.CFrame.RightVector or hrp.CFrame.RightVector
                        right = Vector3.new(right.X, 0, right.Z)
                        if right.Magnitude > 0.01 then
                            look = (look + right.Unit * (steer * 0.55)).Unit
                        end
                    end
                end

                if MC.edashSlot > 0 then
                    local lo = loadout()
                    local eid = lo and tonumber(lo["EmoteSlot_" .. tostring(MC.edashSlot)])
                    if eid and eid > 0 then
                        if isAuto then
                            if (dr:Get("Emote") or 0) == 0 then
                                MC.edashAutoEmoted = true
                                pcall(function()
                                    CharacterTaskRemote:FireServer("Emote", eid)
                                end)
                            end
                        else
                            pcall(function()
                                CharacterTaskRemote:FireServer("Emote", eid)
                            end)
                            task.delay(0.09, function()
                                if alive() then
                                    pcall(function()
                                        CharacterTaskRemote:FireServer("Emote", 0)
                                    end)
                                end
                            end)
                        end
                    end
                end

                local cur = dr:Get("Velocity")
                local curY = (typeof(cur) == "Vector3") and cur.Y or 0
                local curMag = (typeof(cur) == "Vector3") and Vector3.new(cur.X, 0, cur.Z).Magnitude or 0
                local maxCap = math.max(MC.edashPower, MC.edashMaxPower)
                local chaining = prevLast > 0 and (now - prevLast) <= 1.5 and curMag >= (MC.edashPower * 0.5)
                local targetMag
                if chaining then
                    local base = math.max(curMag, MC.edashSpeed, MC.edashPower)
                    targetMag = math.min(base + MC.edashGain, maxCap)
                else
                    targetMag = math.min(math.max(curMag, MC.edashPower), maxCap)
                end
                MC.edashSpeed = targetMag
                pcall(function()
                    dr:Set("Velocity", Vector3.new(look.X * targetMag, curY, look.Z * targetMag))
                end)

                if MC.edashHop then
                    crouchKey(mv, false)
                    pcall(function()
                        mv:JumpReact(true)
                        mv.JumpHeldDown = false
                    end)
                end
                MC.edashCount = MC.edashCount + 1
                MC.note = "e-dash"
                return true, "ok"
            end
            S.triggerEDash = triggerEDash

            local function detectTrimpSurface(lc, hrp, look)
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                local filter = {}
                if lc and lc.Model then
                    filter[#filter + 1] = lc.Model
                end
                local cam = workspace.CurrentCamera
                if cam then
                    filter[#filter + 1] = cam
                end
                local rig = rigModel()
                if rig then
                    filter[#filter + 1] = rig
                end
                params.FilterDescendantsInstances = filter

                local downHit = workspace:Raycast(hrp.Position, Vector3.new(0, -6, 0), params)
                if downHit and downHit.Normal.Y < 0.96 and downHit.Normal.Y > 0.25 then
                    return "slope"
                end

                local footHit = workspace:Raycast(hrp.Position - Vector3.new(0, 1.5, 0), look * 4.5, params)
                if footHit then
                    local headHit = workspace:Raycast(hrp.Position + Vector3.new(0, 0.8, 0), look * 4.5, params)
                    if not headHit then
                        return "edge"
                    end
                end
                return nil
            end

            local function triggerTrimp(reason)
                local now = os.clock()
                if (now - MC.trimpLast) < 0.45 then
                    return false, "cooldown"
                end
                local lc, mv, dr, hrp = mvRig()
                if not (lc and mv and dr and hrp) then
                    return false, "not in round"
                end
                local okAlive, isAlive = pcall(function()
                    return mv:IsAlive()
                end)
                if not okAlive or not isAlive then
                    return false, "not alive"
                end
                if dr:Get("Downed") or dr:Get("Ragdolling") then
                    return false, "downed/ragdolled"
                end

                MC.trimpLast = now
                local cam = workspace.CurrentCamera
                local look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
                look = Vector3.new(look.X, 0, look.Z)
                if look.Magnitude < 0.01 then
                    look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
                end
                if look.Magnitude < 0.01 then
                    look = Vector3.new(0, 0, -1)
                end
                look = look.Unit

                if MC.edashSlot > 0 then
                    local lo = loadout()
                    local eid = lo and tonumber(lo["EmoteSlot_" .. tostring(MC.edashSlot)])
                    if eid and eid > 0 then
                        pcall(function()
                            CharacterTaskRemote:FireServer("Emote", eid)
                        end)
                        task.delay(0.09, function()
                            if alive() then
                                pcall(function()
                                    CharacterTaskRemote:FireServer("Emote", 0)
                                end)
                            end
                        end)
                    end
                end

                crouchKey(mv, false)
                MC.crouchHeld = false
                local cur = dr:Get("Velocity")
                local curMag = (typeof(cur) == "Vector3") and Vector3.new(cur.X, 0, cur.Z).Magnitude or 0
                local targetMag = math.min(math.max(curMag, MC.trimpPower), 5500)
                pcall(function()
                    dr:Set("Velocity", Vector3.new(look.X * targetMag, 0, look.Z * targetMag))
                end)
                pcall(function()
                    mv:JumpReact(true)
                    mv.JumpHeldDown = false
                end)
                pcall(function()
                    local av = hrp.AssemblyLinearVelocity
                    hrp.AssemblyLinearVelocity = Vector3.new(av.X, math.max(av.Y, MC.trimpUp), av.Z)
                end)

                MC.trimpCount = MC.trimpCount + 1
                MC.note = reason and ("trimp (" .. tostring(reason) .. ")") or "trimp"
                return true, "ok"
            end
            S.triggerTrimp = triggerTrimp

            local function anyMacroLoop()
                return MC.bhop or MC.holdBhop or MC.slide or MC.slideHop or MC.wallhop or MC.spam or MC.edashAuto or MC.trimpAuto
            end

            local function macroStop(reason)
                MC.bhop, MC.holdBhop, MC.slide, MC.slideHop, MC.wallhop, MC.spam, MC.edashAuto, MC.trimpAuto =
                    false, false, false, false, false, false, false, false
                MC.edash = false
                MC.trimp = false
                MC.edashSpeed = 0
                if MC.edashAutoEmoted then
                    MC.edashAutoEmoted = false
                    pcall(function()
                        CharacterTaskRemote:FireServer("Emote", 0)
                    end)
                end
                MC.slideArmed = false
                MC.crouchHeld = false
                MC.airJumped = false
                MC.slidePin, MC.slideSpeed, MC.slideEntryMag = 0, 0, 0
                local _, mv, _, _, ac = mvRig()
                if mv then
                    crouchKey(mv, false)
                end
                if ac then
                    clearDir(ac)
                end

                if S.macroChk then
                    for _, w in pairs(S.macroChk) do
                        setTicked(w, false)
                    end
                end
                MC.note = reason or "off"
            end

            local function macroTick()
                local lc, mv, dr, hrp, ac = mvRig()
                if not lc or not mv or not dr or not hrp then
                    MC.note = "waiting for character"
                    return
                end
                local okAlive, isAlive = pcall(function()
                    return mv:IsAlive()
                end)
                local hum = lc.Humanoid
                if not okAlive or not isAlive or not hum or hum.Health <= 0 then
                    if anyMacroLoop() then
                        macroStop("character died")
                    end
                    return
                end

                local now = os.clock()
                local grounded = dr:Get("Grounded") and true or false
                local state = tostring(mv.State)
                local v = hrp.AssemblyLinearVelocity
                local hs = math.sqrt(v.X * v.X + v.Z * v.Z)
                if hs > MC.bhopPeak then
                    MC.bhopPeak = hs
                end

                if MC.edashAuto then
                    if grounded and (now - MC.edashLast) >= 0.26 then
                        triggerEDash(true)
                    elseif not grounded then
                        local cam = workspace.CurrentCamera
                        local dir = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
                        dir = Vector3.new(dir.X, 0, dir.Z)
                        if dir.Magnitude > 0.01 then
                            dir = dir.Unit
                            if not UserInputService:GetFocusedTextBox() then
                                local steer = 0
                                if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                                    steer += 1
                                end
                                if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                                    steer -= 1
                                end
                                if steer ~= 0 then
                                    local right = cam and cam.CFrame.RightVector or hrp.CFrame.RightVector
                                    right = Vector3.new(right.X, 0, right.Z)
                                    if right.Magnitude > 0.01 then
                                        dir = (dir + right.Unit * (steer * 0.55)).Unit
                                    end
                                end
                            end
                            local cur = dr:Get("Velocity")
                            if typeof(cur) == "Vector3" then
                                local horiz = Vector3.new(cur.X, 0, cur.Z)
                                local maxCap = math.max(MC.edashPower, MC.edashMaxPower)
                                local floorMag = math.max(MC.edashPower * 0.9, MC.edashSpeed * 0.96)
                                local mag = math.min(math.max(horiz.Magnitude, floorMag), maxCap)
                                if mag > MC.edashSpeed then
                                    MC.edashSpeed = mag
                                end
                                local blended = (horiz.Magnitude > 1 and horiz.Unit:Lerp(dir, 0.16) or dir).Unit
                                pcall(function()
                                    dr:Set("Velocity", Vector3.new(blended.X * mag, cur.Y, blended.Z * mag))
                                end)
                            end
                        end
                    end
                end

                local wantBhop = MC.bhop
                    or (
                        MC.holdBhop
                        and UserInputService:IsKeyDown(Enum.KeyCode.Space)
                        and not UserInputService:GetFocusedTextBox()
                    )
                if
                    wantBhop
                    and grounded
                    and state ~= "Slide"
                    and state ~= "SlideAir"
                    and (now - MC.lastJump) > 0.10
                then
                    MC.lastJump = now
                    local ok = pcall(function()
                        mv:JumpReact(true)
                    end)
                    if ok then
                        MC.bhopCount = MC.bhopCount + 1
                        pcall(function()
                            mv.JumpHeldDown = false
                        end)
                    end
                end

                if MC.trimpAuto and grounded and (now - MC.trimpLast) >= 0.45 then
                    local cur = dr:Get("Velocity")
                    local curMag = (typeof(cur) == "Vector3") and Vector3.new(cur.X, 0, cur.Z).Magnitude or 0
                    if curMag >= 1400 or hs >= 15 then
                        local cam = workspace.CurrentCamera
                        local look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
                        look = Vector3.new(look.X, 0, look.Z)
                        if look.Magnitude > 0.01 then
                            local surf = detectTrimpSurface(lc, hrp, look.Unit)
                            if surf then
                                triggerTrimp(surf)
                            end
                        end
                    end
                end

                if MC.slide or MC.slideHop then
                    if MC.slideAutoSteer then
                        if not MC.slideArmed then
                            MC.dirF, MC.dirB, MC.dirL, MC.dirR = pickDir(lc, hrp)
                            MC.dirAt = now
                            setDir(ac, MC.dirF, MC.dirB, MC.dirL, MC.dirR)
                            MC.slideArmed = true
                            MC.slidePin = 0
                        elseif state ~= "Slide" and state ~= "SlideAir" and (now - (MC.dirAt or 0)) > 0.5 then
                            MC.dirF, MC.dirB, MC.dirL, MC.dirR = pickDir(lc, hrp)
                            MC.dirAt = now
                            setDir(ac, MC.dirF, MC.dirB, MC.dirL, MC.dirR)
                        end
                    elseif MC.slideArmed then
                        MC.slideArmed = false
                        clearDir(ac)
                    end

                    local relSpeed = tonumber(dr:Get("RelativeSpeed")) or 0
                    local vel = dr:Get("Velocity")
                    local horiz = (typeof(vel) == "Vector3") and Vector3.new(vel.X, 0, vel.Z) or Vector3.zero
                    local inSlide = (state == "Slide" or state == "SlideAir")
                    local hopCooling = (now - MC.lastSlideHop) < 0.16

                    -- Kickstart slide if running fast enough so we cross Evade's RelativeSpeed > 19 gate cleanly
                    if not inSlide and grounded and not hopCooling and relSpeed >= 15 and horiz.Magnitude > 1 then
                        local kick = math.max(horiz.Magnitude, 1850)
                        pcall(function()
                            dr:Set("Velocity", horiz.Unit * kick)
                        end)
                        relSpeed = math.max(relSpeed, kick / 90)
                    end

                    if not hopCooling and (inSlide or relSpeed > 19.5) then
                        if not MC.crouchHeld then
                            crouchKey(mv, true)
                            MC.crouchHeld = true
                        end
                    elseif MC.crouchHeld then
                        -- Release crouch immediately if we dropped below slide threshold (prevents CrouchWalk lock)
                        crouchKey(mv, false)
                        MC.crouchHeld = false
                    end

                    if inSlide then
                        local dir = horiz.Magnitude > 1 and horiz.Unit or nil
                        if not dir then
                            local cam = workspace.CurrentCamera
                            local lk = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
                            lk = Vector3.new(lk.X, 0, lk.Z)
                            dir = lk.Magnitude > 0.01 and lk.Unit or Vector3.new(0, 0, -1)
                        end
                        if MC.slideEntryMag <= 0 then
                            MC.slideEntryMag = math.max(horiz.Magnitude, 1800)
                        elseif horiz.Magnitude > MC.slideEntryMag then
                            MC.slideEntryMag = math.min(horiz.Magnitude, 5000)
                        end
                        local floorMag = MC.slidePower > 0 and math.max(MC.slideEntryMag, MC.slidePower) or MC.slideEntryMag
                        local pin = math.min(math.max(horiz.Magnitude, floorMag), 5000)
                        pcall(function()
                            dr:Set("Velocity", Vector3.new(dir.X * pin, 0, dir.Z * pin))
                        end)
                        MC.slidePin = MC.slidePin + 1
                        MC.slideSpeed = hs

                        if MC.slideHop and grounded and hs >= 26 and (now - MC.lastSlideHop) > 0.22 then
                            MC.lastSlideHop = now
                            crouchKey(mv, false)
                            MC.crouchHeld = false
                            local ok = pcall(function()
                                mv:JumpReact(true)
                            end)
                            if ok then
                                MC.bhopCount = MC.bhopCount + 1
                                pcall(function()
                                    mv.JumpHeldDown = false
                                end)
                            end
                        end
                    else
                        MC.slideEntryMag = 0
                    end
                elseif MC.slideArmed or MC.crouchHeld then
                    MC.slideArmed = false
                    MC.crouchHeld = false
                    MC.slideEntryMag = 0
                    crouchKey(mv, false)
                    clearDir(ac)
                end

                if MC.wallhop then
                    if grounded then
                        MC.airJumped = false
                        if not wantBhop and (now - MC.lastJump) > 0.15 then
                            MC.lastJump = now
                            pcall(function()
                                mv:JumpReact(true)
                            end)
                            pcall(function()
                                mv.JumpHeldDown = false
                            end)
                        end
                    elseif not MC.airJumped and v.Y < 8 then
                        local ok = pcall(function()
                            mv:JumpReact(true)
                        end)
                        if ok then
                            MC.airJumped = true
                            MC.djCount = MC.djCount + 1
                            local vy = hrp.AssemblyLinearVelocity.Y
                            if vy > MC.djVy then
                                MC.djVy = vy
                            end
                            pcall(function()
                                mv.JumpHeldDown = false
                            end)
                        end
                    end
                end

                if MC.spam then
                    if (now - MC.spamLast) >= 0.075 then
                        MC.spamLast = now
                        local ok = pcall(function()
                            mv:JumpReact(true)
                        end)
                        if ok then
                            MC.spamCount = MC.spamCount + 1
                        end
                        pcall(function()
                            mv.JumpHeldDown = false
                        end)
                    end
                end

                if anyMacroLoop() or MC.edash or MC.trimp then
                    MC.note = "running"
                else
                    MC.note = "off"
                end
            end

            loop(function()
                while alive() do
                    if anyMacroLoop() then
                        task.wait(0.02)
                        pcall(macroTick)
                    else
                        task.wait(0.20)
                    end
                end
            end)

            loop(function()
                while alive() do
                    task.wait(0.25)
                    if alive() and (msIsCustom() or MS.touched) then
                        pcall(applyMoveStats, false)
                    end
                end
            end)

            local edashBox = movement("E-Dash", "E-Dash · momentum & emote cancel")
            local mcChk = {} :: { [string]: any }
            local _, edashAutoW = chk(edashBox, {
                Label = "Auto E-Dash (Continuous · steer with A/D or camera)",
                Description = "Chains E-Dash hops automatically on land; press B to stop all macros.",
                Value = MC.edashAuto,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.edashAuto = v and true or false
                    if not MC.edashAuto then
                        MC.edashSpeed = 0
                    end
                    if not MC.edashAuto and MC.edashAutoEmoted then
                        MC.edashAutoEmoted = false
                        pcall(function()
                            CharacterTaskRemote:FireServer("Emote", 0)
                        end)
                    end
                    say("auto e-dash " .. (MC.edashAuto and "on" or "off"))
                end,
            })
            local _, edashW = chk(edashBox, {
                Label = "Enable E-Dash hotkey",
                Description = "Redirects momentum toward the camera.",
                Value = MC.edash,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.edash = v and true or false
                    say("e-dash hotkey " .. (MC.edash and "on" or "off"))
                end,
            })
            local keyNames, slotNames = {}, { "Off" }
            for i, key in ipairs(edashKeys) do
                keyNames[i] = key.name
            end
            for i = 1, 6 do
                slotNames[i + 1] = "Slot " .. i
            end
            local edKey = edashBox:create_dropdown({
                title = "Hotkey",
                options = keyNames,
                default = keyNames[1],
                callback = function(v)
                    MC.edashKeyIdx = table.find(keyNames, v) or 1
                end,
            })
            local edSlot = edashBox:create_dropdown({
                title = "Emote flash",
                options = slotNames,
                default = slotNames[1],
                callback = function(v)
                    MC.edashSlot = (table.find(slotNames, v) or 1) - 1
                end,
            })
            local edRow = hbox(edashBox)
            btnIn(edRow, tab, {
                Text = "Dash now",
                Size = UDim2.fromOffset(95, 26),
                LayoutOrder = 3,
                Callback = function()
                    local ok, why = triggerEDash()
                    say("e-dash: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            local hopToggle = chk(edashBox, {
                Label = "Auto-hop on E-Dash (jump burst into air)",
                Value = MC.edashHop,
                Callback = function(_, v)
                    MC.edashHop = v and true or false
                end,
            })
            local powerSlider = sld(edashBox, {
                Label = "E-Dash start power (velocity floor)",
                Value = MC.edashPower,
                MinValue = 1500,
                MaxValue = 4500,
                Format = "%.0f",
                Callback = function(_, v)
                    MC.edashPower = math.floor(v + 0.5)
                end,
            })
            local gainSlider = sld(edashBox, {
                Label = "E-Dash speed gain per hop",
                Value = MC.edashGain,
                MinValue = 0,
                MaxValue = 500,
                Format = "+%.0f",
                Callback = function(_, v)
                    MC.edashGain = math.floor(v + 0.5)
                end,
            })
            local maxPowerSlider = sld(edashBox, {
                Label = "E-Dash max speed cap",
                Value = MC.edashMaxPower,
                MinValue = 2300,
                MaxValue = 6000,
                Format = "%.0f",
                Callback = function(_, v)
                    MC.edashMaxPower = math.floor(v + 0.5)
                end,
            })

            btnIn(edRow, tab, {
                Text = "Reset E-Dash",
                LayoutOrder = 4,
                Callback = function()
                    MC.edash, MC.edashAuto, MC.edashKeyIdx, MC.edashSlot, MC.edashHop, MC.edashPower, MC.edashGain, MC.edashMaxPower, MC.edashSpeed =
                        false, false, 1, 0, true, 2300, 120, 4800, 0
                    if MC.edashAutoEmoted then
                        MC.edashAutoEmoted = false
                        pcall(function()
                            CharacterTaskRemote:FireServer("Emote", 0)
                        end)
                    end
                    setTicked(edashW, false)
                    setTicked(edashAutoW, false)
                    S.edashSyncBtns()
                end,
            })
            local trimpBox = movement("Trimp", "Trimp · slope & edge E-Trimp launch")
            local _, trimpAutoW = chk(trimpBox, {
                Label = "Auto Trimp (Slope / Edge · auto launch on ramps & edges)",
                Description = "Detects ramps, slopes, and low edges at speed and launches automatically.",
                Value = MC.trimpAuto,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.trimpAuto = v and true or false
                    say("auto trimp " .. (MC.trimpAuto and "on" or "off"))
                end,
            })
            local _, trimpW = chk(trimpBox, {
                Label = "Enable Trimp hotkey",
                Description = "Instant E-Trimp launch (uses E-Dash emote flash slot if set).",
                Value = MC.trimp,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.trimp = v and true or false
                    say("trimp hotkey " .. (MC.trimp and "on" or "off"))
                end,
            })
            local trimpKeyNames = {}
            for i, key in ipairs(trimpKeys) do
                trimpKeyNames[i] = key.name
            end
            local trKey = trimpBox:create_dropdown({
                title = "Trimp hotkey",
                options = trimpKeyNames,
                default = trimpKeyNames[1],
                callback = function(v)
                    MC.trimpKeyIdx = table.find(trimpKeyNames, v) or 1
                end,
            })
            local trPowerSlider = sld(trimpBox, {
                Label = "Trimp horizontal power",
                Value = MC.trimpPower,
                MinValue = 1800,
                MaxValue = 5500,
                Format = "%.0f",
                Callback = function(_, v)
                    MC.trimpPower = math.floor(v + 0.5)
                end,
            })
            local trUpSlider = sld(trimpBox, {
                Label = "Trimp upward boost (studs/s)",
                Value = MC.trimpUp,
                MinValue = 35,
                MaxValue = 120,
                Format = "%.0f",
                Callback = function(_, v)
                    MC.trimpUp = math.floor(v + 0.5)
                end,
            })
            local trRow = hbox(trimpBox)
            btnIn(trRow, tab, {
                Text = "Trimp now",
                Size = UDim2.fromOffset(95, 26),
                LayoutOrder = 1,
                Callback = function()
                    local ok, why = triggerTrimp("manual")
                    say("trimp: " .. tostring(why), ok and "info" or "warn")
                end,
            })
            btnIn(trRow, tab, {
                Text = "Reset Trimp",
                LayoutOrder = 2,
                Callback = function()
                    MC.trimp, MC.trimpAuto, MC.trimpKeyIdx, MC.trimpPower, MC.trimpUp = false, false, 1, 3200, 68
                    setTicked(trimpW, false)
                    setTicked(trimpAutoW, false)
                    S.trimpSyncBtns()
                end,
            })

            local macroBox = movement("Traversal", "Traversal macros")
            local _, setMacroStatus = textLabel(macroBox, "-", "Macro status")
            local _, setMacroStat = textLabel(advanced, "-", "Macro stats")

            local _, holdBhopW = chk(macroBox, {
                Label = "Hold-Space Bhop - hold Space to bhop cleanly",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.holdBhop = v and true or false
                    if v then
                        MC.bhopCount, MC.bhopPeak = 0, 0
                    end
                    say("hold-space bhop " .. (MC.holdBhop and "on" or "off"))
                end,
            })
            local _, bhopW = chk(macroBox, {
                Label = "Auto Bhop - jump on every landing (always on)",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.bhop = v and true or false
                    if v then
                        MC.bhopCount, MC.bhopPeak = 0, 0
                    end
                    say("macro bhop " .. (MC.bhop and "on" or "off"))
                end,
            })
            local _, slideW = chk(macroBox, {
                Label = "Infinite Slide - keep slide speed (hotkey: X)",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.slide = v and true or false
                    if v then
                        MC.slidePin, MC.slideSpeed = 0, 0
                    else
                        MC.slideArmed = false
                        MC.crouchHeld = false
                        MC.slidePin, MC.slideSpeed = 0, 0
                        local _, mv, _, _, ac = mvRig()
                        if mv then
                            crouchKey(mv, false)
                        end
                        clearDir(ac)
                    end
                    say("macro slide " .. (MC.slide and "on" or "off"))
                end,
            })
            local _, slideHopW = chk(macroBox, {
                Label = "Auto Slide-Hop / Bounce - chain slide + jump",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.slideHop = v and true or false
                    if not v and not MC.slide then
                        MC.slideArmed = false
                        MC.crouchHeld = false
                        local _, mv, _, _, ac = mvRig()
                        if mv then
                            crouchKey(mv, false)
                        end
                        clearDir(ac)
                    end
                    say("macro slide-hop " .. (MC.slideHop and "on" or "off"))
                end,
            })
            chk(macroBox, {
                Label = "Slide auto-steer (off = steer manually with WASD)",
                Value = MC.slideAutoSteer,
                Callback = function(_, v)
                    MC.slideAutoSteer = v and true or false
                    if not MC.slideAutoSteer then
                        MC.slideArmed = false
                        local _, _, _, _, ac = mvRig()
                        clearDir(ac)
                    end
                end,
            })
            sld(macroBox, {
                Label = "Slide boost speed (0 = natural / keep speed)",
                Value = MC.slidePower,
                MinValue = 0,
                MaxValue = 5000,
                Format = "%.0f",
                Callback = function(_, v)
                    MC.slidePower = math.floor(v + 0.5)
                end,
            })
            local _, wallhopW = chk(macroBox, {
                Label = "Auto Jump 2 (wallhop) - second jump in mid-air",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.wallhop = v and true or false
                    if not v then
                        MC.airJumped = false
                    end
                    say("macro jump2 " .. (MC.wallhop and "on" or "off"))
                end,
            })
            local _, spamW = chk(macroBox, {
                Label = "Spam Jump - jump every 75ms",
                Value = false,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MC.spam = v and true or false
                    if v then
                        MC.spamCount, MC.spamLast = 0, 0
                    end
                    say("macro spam jump " .. (MC.spam and "on" or "off"))
                end,
            })
            mcChk.edash = edashW
            mcChk.edashAuto = edashAutoW
            mcChk.trimp = trimpW
            mcChk.trimpAuto = trimpAutoW
            mcChk.holdBhop = holdBhopW
            mcChk.bhop = bhopW
            mcChk.slide = slideW
            mcChk.slideHop = slideHopW
            mcChk.wallhop = wallhopW
            mcChk.spam = spamW
            S.macroChk = mcChk

            btnIn(mvCtl, tab, {
                Text = "Stop all macros (B)",
                Size = UDim2.fromOffset(165, 26),
                Callback = function()
                    macroStop("stopped manually")
                    say("macro: all off")
                end,
            })

            local msBox = movement("Stats", "Movement tuning")
            local _, chkNativeBhop = chk(msBox, {
                Label = "Native Frictionless Bhop (BhopEnabled)",
                Value = MS.bhopNative,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.bhopNative = v and true or false
                    applyMoveStats(false)
                end,
            })
            local _, chkNoEmoteSlow = chk(msBox, {
                Label = "No Emote Slowdown (keep 100% speed while emoting)",
                Value = MS.noEmoteSlow,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.noEmoteSlow = v and true or false
                    applyMoveStats(false)
                end,
            })
            local _, chkNoSlow = chk(msBox, {
                Label = "No Slowdown (Carry / Water / Map debuffs)",
                Value = MS.noSlowdown,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.noSlowdown = v and true or false
                    applyMoveStats(false)
                end,
            })
            local _, chkAutoDodge = chk(msBox, {
                Label = "Auto-Dodge Nextbot (E-Dash / TP away in danger range)",
                Value = MS.autoDodge,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.autoDodge = v and true or false
                end,
            })
            local _, chkFly = chk(msBox, {
                Label = "Fly (hotkey: K, Space/Ctrl for up/down)",
                Value = MS.fly,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.fly = v and true or false
                    say("fly " .. (MS.fly and "on" or "off"))
                end,
            })
            sld(msBox, {
                Label = "Fly speed",
                Value = MS.flySpeed,
                MinValue = 20,
                MaxValue = 200,
                Format = "%.0f",
                Callback = function(_, v)
                    MS.flySpeed = math.floor(v + 0.5)
                end,
            })
            local _, chkNoclip = chk(msBox, {
                Label = "Noclip (hotkey: N)",
                Value = MS.noclip,
                Callback = function(_, v)
                    if S.muting then
                        return
                    end
                    MS.noclip = v and true or false
                    say("noclip " .. (MS.noclip and "on" or "off"))
                end,
            })
            sld(msBox, {
                Label = "Speed multiplier",
                Value = MS.speedMult,
                MinValue = 1.0,
                MaxValue = 2.5,
                Format = "%.2fx",
                Callback = function(_, v)
                    MS.speedMult = math.floor(v * 100 + 0.5) / 100
                    applyMoveStats(false)
                end,
            })
            sld(msBox, {
                Label = "Jump height (default 3)",
                Value = MS.jumpHeight,
                MinValue = 3.0,
                MaxValue = 12.0,
                Format = "%.1f",
                Callback = function(_, v)
                    MS.jumpHeight = math.floor(v * 10 + 0.5) / 10
                    applyMoveStats(false)
                end,
            })
            sld(msBox, {
                Label = "Air jumps / JumpCap (default 1)",
                Value = MS.jumpCap,
                MinValue = 1,
                MaxValue = 5,
                Format = "%.0f",
                Callback = function(_, v)
                    MS.jumpCap = math.floor(v + 0.5)
                    applyMoveStats(false)
                end,
            })
            sld(msBox, {
                Label = "Air strafe accel (default 182)",
                Value = MS.airStrafe,
                MinValue = 182,
                MaxValue = 600,
                Format = "%.0f",
                Callback = function(_, v)
                    MS.airStrafe = math.floor(v + 0.5)
                    applyMoveStats(false)
                end,
            })
            btn(msBox, {
                Text = "Reset movement stats",
                Size = UDim2.fromOffset(170, 26),
                Callback = resetMoveStats,
            })
            msChk.bhopNative = chkNativeBhop
            msChk.noEmoteSlow = chkNoEmoteSlow
            msChk.noSlowdown = chkNoSlow
            msChk.autoDodge = chkAutoDodge
            msChk.fly = chkFly
            msChk.noclip = chkNoclip
            S.moveStatsChk = msChk
            S.moveStatsApply = applyMoveStats
            S.moveStatsReset = resetMoveStats

            local lastDodgeAt = 0
            conn(RunService.RenderStepped:Connect(function()
                if S.dead or not MS.fly then
                    return
                end
                local _, _, _, hrp = mvRig()
                local cam = workspace.CurrentCamera
                if not (hrp and cam) then
                    return
                end
                local move = Vector3.zero
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.new(0, 1, 0) end
                if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.new(0, 1, 0) end
                hrp.AssemblyLinearVelocity = move.Magnitude > 0 and (move.Unit * MS.flySpeed) or Vector3.new(0, 0.5, 0)
            end))

            conn(RunService.Stepped:Connect(function()
                if S.dead or not MS.noclip then
                    return
                end
                local lc = localChar()
                if lc and lc.Model then
                    for _, p in ipairs(lc.Model:GetDescendants()) do
                        if p:IsA("BasePart") and p.CanCollide then
                            p.CanCollide = false
                        end
                    end
                end
            end))

            loop(function()
                while alive() do
                    task.wait(0.15)
                    if alive() and MS.autoDodge and (os.clock() - lastDodgeAt) >= 0.8 then
                        local lc = localChar()
                        local plrs = workspace:FindFirstChild("Players")
                        if lc and lc.PrimaryPart and plrs then
                            local pos = lc.PrimaryPart.Position
                            local range = (S.vis and S.vis.dangerRange) or 45
                            for _, m in ipairs(plrs:GetChildren()) do
                                if isBotModel(m) and m.PrimaryPart then
                                    local delta = pos - m.PrimaryPart.Position
                                    if delta.Magnitude <= range then
                                        lastDodgeAt = os.clock()
                                        local ok = triggerEDash()
                                        if not ok then
                                            local dir = Vector3.new(delta.X, 0, delta.Z)
                                            local away = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)
                                            safeTeleport(lc, pos + away * 35, 3)
                                        end
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end)

            conn(UserInputService.InputBegan:Connect(function(input, processed)
                if processed or UserInputService:GetFocusedTextBox() then
                    return
                end
                if
                    UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
                    or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
                then
                    return
                end
                local kc = input.KeyCode
                local edKey = edashKeys[MC.edashKeyIdx]
                if MC.edash and edKey and kc == edKey.code then
                    triggerEDash()
                    return
                end
                local trKeyDef = trimpKeys[MC.trimpKeyIdx]
                if MC.trimp and trKeyDef and kc == trKeyDef.code then
                    triggerTrimp("hotkey")
                    return
                end
                if kc == Enum.KeyCode.X and (not edKey or edKey.code ~= Enum.KeyCode.X) then
                    MC.slide = not MC.slide
                    setTicked(slideW, MC.slide)
                    if not MC.slide and not MC.slideHop then
                        MC.slideArmed = false
                        MC.crouchHeld = false
                        local _, mv, _, _, ac = mvRig()
                        if mv then
                            crouchKey(mv, false)
                        end
                        clearDir(ac)
                    end
                    say("macro slide " .. (MC.slide and "on" or "off"))
                    return
                end
                if kc == Enum.KeyCode.K and (not edKey or edKey.code ~= Enum.KeyCode.K) then
                    MS.fly = not MS.fly
                    setTicked(chkFly, MS.fly)
                    say("fly " .. (MS.fly and "on" or "off"))
                    return
                end
                if kc == Enum.KeyCode.N then
                    MS.noclip = not MS.noclip
                    setTicked(chkNoclip, MS.noclip)
                    say("noclip " .. (MS.noclip and "on" or "off"))
                    return
                end
                if kc == Enum.KeyCode.P and S.vis and S.visSyncFreeCam then
                    S.vis.freeCam = not S.vis.freeCam
                    if S.visChk and S.visChk.freeCam then
                        setTicked(S.visChk.freeCam, S.vis.freeCam)
                    end
                    S.visSyncFreeCam()
                    say("freecam " .. (S.vis.freeCam and "on" or "off"))
                    return
                end
                if kc == Enum.KeyCode.B and (anyMacroLoop() or MC.edash or MC.trimp) then
                    macroStop("hotkey B")
                    say("macro: all off")
                end
            end))

            local macroSeen = {}
            local function macroSet(setter, key, text)
                if macroSeen[key] == text then
                    return
                end
                macroSeen[key] = text
                if setter then
                    setter(text)
                end
            end

            local mvFrame = mvLive.page.group
            local mvSeen = {}
            local function setOnce(setter, key, text)
                if mvSeen[key] == text then
                    return
                end
                mvSeen[key] = text
                if setter then
                    setter(text)
                end
            end

            local function refreshMove(force)
                if not force and mvFrame and not mvFrame.Visible then
                    return
                end
                mvModules()
                local base = MV.base
                local lc = localChar()
                local rig = rigModel()
                local speed = 0
                local hum = humanoid()
                if hum and hum.RootPart then
                    local v = hum.RootPart.AssemblyLinearVelocity
                    speed = math.sqrt(v.X * v.X + v.Z * v.Z)
                end
                local state = "-"
                if lc then
                    local ok, v = pcall(function()
                        return lc.DataRegistry:Get("State")
                    end)
                    if ok then
                        state = tostring(v)
                    end
                end
                local active = 0
                for key in pairs(mcChk) do
                    if MC[key] then
                        active += 1
                    end
                end
                movementMetrics(math.round(speed), state, active)
                if not advanced.card.Visible then
                    return
                end
                setOnce(
                    setMvLive,
                    "live",
                    string.format(
                        "Rig: %s · %s",
                        rig and "yes" or "no",
                        base
                                and string.format(
                                    "jump %s x%s",
                                    tostring(base.JumpHeight),
                                    tostring(base.JumpSpeedMultiplier)
                                )
                            or ""
                    )
                )
                setOnce(
                    setMvBase,
                    "base",
                    base
                            and string.format(
                                "BaseStats: Speed %s  AirStrafe %s  Friction %s  RunDeaccel %s  JumpCap %s  BhopEnabled %s",
                                tostring(base.Speed),
                                tostring(base.AirStrafeAcceleration),
                                tostring(base.Friction),
                                tostring(base.RunDeaccel),
                                tostring(base.JumpCap),
                                tostring(base.BhopEnabled)
                            )
                        or "BaseStats not in the tree yet"
                )
            end

            local macroNames = {
                edash = "E-Dash",
                trimp = "Trimp",
                trimpAuto = "Auto Trimp",
                bhop = "Bhop",
                holdBhop = "Hold bhop",
                slide = "Slide",
                slideHop = "Slide hop",
                wallhop = "Wallhop",
                spam = "Spam jump",
            }
            local function refreshMacro()
                if not mvFrame.Visible then
                    return
                end
                if macroBox.card.Visible then
                    local names = {}
                    for key, label in pairs(macroNames) do
                        if MC[key] then
                            table.insert(names, label)
                        end
                    end
                    table.sort(names)
                    macroSet(setMacroStatus, "status", #names > 0 and table.concat(names, ", ") or "All macros off")
                end
                if not advanced.card.Visible then
                    return
                end
                macroSet(
                    setMacroStat,
                    "stat",
                    string.format(
                        "edash %dx   trimp %dx   bhop %d peak %.0f   slide pin %d @%.0f   jump2 %dx   spam %d",
                        MC.edashCount,
                        MC.trimpCount,
                        MC.bhopCount,
                        MC.bhopPeak,
                        MC.slidePin,
                        MC.slideSpeed,
                        MC.djCount,
                        MC.spamCount
                    )
                )
            end

            S.macroStop = macroStop
            S.macroRefresh = refreshMacro
            S.moveRefresh = refreshMove
            S.edashSyncBtns = function()
                edKey:set_value(keyNames[MC.edashKeyIdx] or keyNames[1], true)
                edSlot:set_value(slotNames[MC.edashSlot + 1] or slotNames[1], true)
                setTicked(hopToggle, MC.edashHop)
                powerSlider:set_value(MC.edashPower, true)
                gainSlider:set_value(MC.edashGain, true)
                maxPowerSlider:set_value(MC.edashMaxPower, true)
            end
            S.trimpSyncBtns = function()
                trKey:set_value(trimpKeyNames[MC.trimpKeyIdx] or trimpKeyNames[1], true)
                trPowerSlider:set_value(MC.trimpPower, true)
                trUpSlider:set_value(MC.trimpUp, true)
            end
        end

        initMovement(T.Move, {
            section = section,
            textLabel = textLabel,
            chk = chk,
            sld = sld,
            btn = btn,
            hbox = hbox,
            btnIn = btnIn,
            setTicked = setTicked,
        })
    end

    do
        local function initEvent(tab, ui)
            local textLabel, chk = ui.textLabel, ui.chk
            local hbox, btnIn, setTicked = ui.hbox, ui.btnIn, ui.setTicked

            tab:set_single_column(true)

            local touch = UserInputService.TouchEnabled
            local h = touch and 44 or 34
            local itemH = touch and 52 or 42
            local headH = touch and 30 or 24
            local btnW = touch and 68 or 60
            local btnH = touch and 44 or 30
            local dangerDist = 24
            local prettyNames = {}
            local lastText = {}

            local function put(key, setter, text)
                if lastText[key] ~= text then
                    lastText[key] = text
                    pcall(setter, text)
                end
            end

            local function prettyName(raw)
                local n = tostring(raw or "")
                n = n:gsub("(%l)(%u)", "%1 %2")
                n = n:gsub("(%a)(%d)", "%1 %2")
                return n
            end

            local function itemLabel(id)
                id = tonumber(id)
                if not id then
                    return "Item"
                end
                local cached = prettyNames[id]
                if cached then
                    return cached
                end
                local list = itemTable()
                local entry = list and list[id]
                if not entry or not entry.Name then
                    return "Item " .. tostring(id)
                end
                local name = prettyName(entry.Name)
                prettyNames[id] = name
                return name
            end

            local function comma(n)
                n = math.floor(tonumber(n) or 0)
                local sign = n < 0 and "-" or ""
                local s = tostring(math.abs(n))
                local r = s:reverse():gsub("(%d%d%d)", "%1,")
                r = r:reverse()
                if r:sub(1, 1) == "," then
                    r = r:sub(2)
                end
                return sign .. r
            end

            local function rateStr(rate)
                rate = tonumber(rate)
                if not rate then
                    return "-"
                end
                if rate == math.floor(rate) then
                    return tostring(math.floor(rate))
                end
                local s = string.format("%.4f", rate)
                s = s:gsub("0+$", ""):gsub("%.$", "")
                return s
            end

            local function fmtDur(sec)
                sec = math.max(0, math.floor(tonumber(sec) or 0))
                local d = math.floor(sec / 86400)
                local hh = math.floor((sec % 86400) / 3600)
                local m = math.floor((sec % 3600) / 60)
                local s = sec % 60
                if d > 0 then
                    return string.format("%dd %dh", d, hh)
                end
                if hh > 0 then
                    return string.format("%dh %dm", hh, m)
                end
                if m > 0 then
                    return string.format("%dm %02ds", m, s)
                end
                return string.format("%ds", s)
            end

            local function serverNow()
                local ok, t = pcall(function()
                    return workspace:GetServerTimeNow()
                end)
                if ok and type(t) == "number" then
                    return t
                end
                return os.time()
            end

            local function rewardLabel(r)
                if type(r) ~= "table" then
                    return tostring(r)
                end
                local rt = tostring(r.Type or "")
                local amount = tonumber(r.Amount) or 1
                if rt == "Currency" then
                    local key = tostring(r.Key or "")
                    local name = key
                    if key == "Tickets" or key == "Stars" then
                        name = amount == 1 and "Star" or "Stars"
                    elseif key == "Vouchers" then
                        name = amount == 1 and "Voucher" or "Vouchers"
                    elseif key == "Experience" then
                        name = "XP"
                    end
                    return comma(amount) .. " " .. name
                elseif rt == "Item" then
                    return itemLabel(r.ItemId)
                elseif rt == "Consumable" then
                    return itemLabel(r.ItemId) .. " x" .. comma(amount)
                end
                if r.ItemId then
                    return itemLabel(r.ItemId) .. (amount > 1 and (" x" .. comma(amount)) or "")
                end
                return rt ~= "" and rt or "Reward"
            end

            local function rewardsLabel(list)
                if type(list) ~= "table" or #list == 0 then
                    return "-"
                end
                local out = {}
                for _, r in ipairs(list) do
                    out[#out + 1] = rewardLabel(r)
                end
                return table.concat(out, " + ")
            end

            local function getEvent()
                if S.eventMod then
                    return S.eventMod
                end
                local cl = ReplicatedStorage:FindFirstChild("Client")
                local sv = cl and cl:FindFirstChild("Services")
                local ud = sv and sv:FindFirstChild("UserData")
                local mod = ud and ud:FindFirstChild("Event")
                if mod then
                    local m = need(mod)
                    if m then
                        S.eventMod = m
                        return m
                    end
                end
                return nil
            end

            local function getShops()
                if S.eventShops then
                    return S.eventShops
                end
                local cl = ReplicatedStorage:FindFirstChild("Client")
                local sv = cl and cl:FindFirstChild("Services")
                local ud = sv and sv:FindFirstChild("UserData")
                local mod = ud and ud:FindFirstChild("Shops")
                if mod then
                    local m = need(mod)
                    if m then
                        S.eventShops = m
                        return m
                    end
                end
                return nil
            end

            local function markRealOwned(id)
                id = tonumber(id)
                if not id or id < 0 then
                    return
                end
                if S.unlockBase and typeof(S.unlockBase) == "buffer" then
                    local byteIdx = math.floor(id / 8)
                    local base = S.unlockBase
                    if byteIdx >= buffer.len(base) then
                        local grown = buffer.create(byteIdx + 1)
                        buffer.copy(grown, 0, base, 0, buffer.len(base))
                        S.unlockBase = grown
                        base = grown
                    end
                    local mask = bit32.lshift(1, id % 8)
                    local old = buffer.readu8(base, byteIdx)
                    if bit32.band(old, mask) == 0 then
                        buffer.writeu8(base, byteIdx, bit32.bor(old, mask))
                    end
                else
                    if not S.ownedSet then
                        refreshOwned()
                    end
                    if S.ownedSet then
                        S.ownedSet[id] = true
                    end
                    task.delay(1.5, function()
                        if not alive() then
                            return
                        end
                        refreshOwned()
                        S.eventDirty = true
                        if S.refreshSoon then
                            S.refreshSoon()
                        end
                    end)
                end
            end

            local function buildTrackers()
                local tracker = gui:create_tab("Trackers", "file:star", "GAMEPLAY")
                local top, track =
                    dashboard(tracker, "Account overview", { "Quests", "Survival", "Boosters", "Event", "Account" })
                local summary = metrics(top, { "Streak", "XP", "Currency" })
                local quests = track("Quests", "Quest progress")
                local medal = track("Quests", "Medal Quest")
                local survival = track("Survival", "Revive & respawn")
                local boosters = track("Boosters", "Active bonuses")
                local account = track("Account", "Login & PlayWave")
                local event = track("Event", "Event progress")
                local readers = {}
                local modules = {}
                local function read(name, method, ...)
                    local mod = modules[name]
                    if not mod then
                        local folder = ReplicatedStorage.Client.Services.UserData
                        mod = need(folder:FindFirstChild(name))
                        modules[name] = mod
                    end
                    return mod[method](...)
                end
                local function row(group, title, fn)
                    local _, set = textLabel(group, "Loading...", title)
                    table.insert(readers, function()
                        if not group.card.Visible then
                            return
                        end
                        local ok, value = pcall(fn)
                        put(title, set, ok and value or "Data unavailable")
                    end)
                end
                local downSince, downCharacter
                local function updateDowned(character, downed, now)
                    if not downed then
                        downSince, downCharacter = nil, nil
                    elseif not downSince or character ~= downCharacter then
                        downSince, downCharacter = now, character
                    end
                end
                local function shown(node)
                    if not node then
                        return false
                    end
                    while node and node ~= LP.PlayerGui do
                        if node:IsA("GuiObject") and not node.Visible then
                            return false
                        end
                        if node:IsA("ScreenGui") and not node.Enabled then
                            return false
                        end
                        node = node.Parent
                    end
                    return node ~= nil
                end
                local function offer(button)
                    if not shown(button) then
                        return "Not shown"
                    end
                    if not button:IsA("GuiButton") then
                        return "Unknown"
                    end
                    return button.Interactable and button.Active and "Offered" or "Disabled"
                end
                local function respawnUI()
                    local gameUI = LP.PlayerGui:FindFirstChild("Game")
                    return gameUI and gameUI:FindFirstChild("Respawn")
                end
                row(survival, "Character", function()
                    local ui = respawnUI()
                    local respawn = ui and ui:FindFirstChild("Respawn")
                    local timer = respawn and respawn:FindFirstChild("Timer", true)
                    if shown(timer) and timer:IsA("TextLabel") then
                        return timer.Text
                    end
                    if downSince then
                        return "Downed · observed for " .. fmtDur(os.clock() - downSince)
                    end
                    if ui and shown(ui:FindFirstChild("Death")) then
                        return "Dead"
                    end
                    return localChar() and "In round" or "Outside round"
                end)
                row(survival, "Vouchers", function()
                    if not read("Revives", "IsReady") then
                        return "Loading..."
                    end
                    return string.format(
                        "Balance: %d · Revive: %d · Respawn: %d",
                        read("Revives", "Balance"),
                        read("Revives", "Cost", "Revive"),
                        read("Revives", "Cost", "Respawn")
                    )
                end)
                local alerts = true
                local lastOffer = {}
                local autoLast = 0
                local autoTried = {}
                local function survivalToggle(label, field)
                    local widget = chk(survival, {
                        Label = label,
                        Value = S[field] == true,
                        Callback = function(_, on)
                            S[field] = on and true or false
                            table.clear(lastOffer)
                            table.clear(autoTried)
                        end,
                    })
                    return widget
                end
                chk(survival, {
                    Label = "Notify when revive or respawn is available",
                    Value = true,
                    Callback = function(_, on)
                        alerts = on
                        table.clear(lastOffer)
                    end,
                })
                local reviveChk = survivalToggle("Auto self revive when downed (official button)", "autoSelfRevive")
                local respawnChk = survivalToggle("Auto respawn at spawn point when dead", "autoSpawnRespawn")
                local adChk = survivalToggle("Use Watch Ad if Voucher is insufficient", "autoWatchAd")
                S.survivalSync = function()
                    setTicked(reviveChk, S.autoSelfRevive)
                    setTicked(respawnChk, S.autoSpawnRespawn)
                    setTicked(adChk, S.autoWatchAd)
                end
                local function pressOffer(button)
                    if not button then
                        return false, "offer unavailable"
                    end
                    if type(firesignal) ~= "function" then
                        return false, "firesignal unavailable"
                    end
                    return pcall(firesignal, button.Activated)
                end
                local function tryAuto(action, voucherButton, adButton)
                    local want = action == "Revive" and S.autoSelfRevive or S.autoSpawnRespawn
                    if not want or autoTried[action] or os.clock() - autoLast < 1 then
                        return false
                    end
                    local cost, balance
                    local okReady, ready = pcall(read, "Revives", "IsReady")
                    if okReady and ready then
                        local okCost, c = pcall(read, "Revives", "Cost", action)
                        local okBal, b = pcall(read, "Revives", "Balance")
                        if okCost then
                            cost = c
                        end
                        if okBal then
                            balance = b
                        end
                    end
                    local canBuy = okReady
                        and ready
                        and type(cost) == "number"
                        and type(balance) == "number"
                        and balance >= cost
                    local voucherReady = offer(voucherButton) == "Offered"
                    local adReady = offer(adButton) == "Offered"
                    if not voucherReady and canBuy then
                        local okAvail, available = pcall(read, "Revives", "IsAvailable", action)
                        voucherReady = okAvail and available and true or false
                    end
                    if voucherReady and canBuy then
                        autoLast = os.clock()
                        autoTried[action] = true
                        local ok, err = pcall(read, "Revives", "Purchase", action)
                        gui:notify({
                            type = ok and "info" or "warning",
                            title = "Auto " .. action,
                            text = ok
                                    and ("Requested via Evade with " .. cost .. (cost == 1 and " Voucher." or " Vouchers."))
                                or ("Request failed: " .. tostring(err)),
                        })
                        return true
                    elseif adReady and S.autoWatchAd then
                        autoLast = os.clock()
                        autoTried[action] = true
                        local ok, err = pressOffer(adButton)
                        gui:notify({
                            type = ok and "info" or "warning",
                            title = "Auto " .. action,
                            text = ok and "Opening Watch Ad." or ("Could not open Watch Ad: " .. tostring(err)),
                        })
                        return true
                    end
                    return false
                end
                local function alertOffer(action, voucher, ad, cost, balance)
                    local choices = {}
                    if
                        voucher
                        and type(cost) == "number"
                        and cost > 0
                        and type(balance) == "number"
                        and balance >= cost
                    then
                        table.insert(choices, cost .. (cost == 1 and " Voucher" or " Vouchers"))
                    end
                    if ad then
                        table.insert(choices, "Watch Ad")
                    end
                    local message = table.concat(choices, " or ")
                    if message == lastOffer[action] then
                        return
                    end
                    lastOffer[action] = message
                    if message ~= "" then
                        gui:notify({
                            type = "info",
                            title = action .. " available",
                            text = message .. ". Confirm in Evade.",
                        })
                    end
                end
                local function offers(root, action)
                    if not root then
                        lastOffer[action] = nil
                        return "Data unavailable"
                    end
                    local ad = root:FindFirstChild(action .. "Ad", true)
                    local button = root:FindFirstChild(action, true)
                    local voucherState, adState = offer(button), offer(ad)
                    if alerts then
                        local cost, balance
                        if voucherState == "Offered" then
                            local ok, price, amount = pcall(function()
                                if read("Revives", "IsReady") then
                                    return read("Revives", "Cost", action), read("Revives", "Balance")
                                end
                            end)
                            if ok then
                                cost, balance = price, amount
                            end
                        end
                        alertOffer(action, voucherState == "Offered", adState == "Offered", cost, balance)
                    end
                    local text = "Voucher: " .. voucherState .. " · Watch Ad: " .. adState
                    for _, source in pairs({ ad, button }) do
                        local cd = source:FindFirstChild("Cooldown", true)
                        if shown(cd) and cd:IsA("TextLabel") and cd.Text ~= "" then
                            return text .. " · Cooldown: " .. cd.Text
                        end
                    end
                    return text .. " · Cooldown: unknown"
                end
                local _, setRevive = textLabel(survival, "Loading...", "Self revive")
                local _, setRespawn = textLabel(survival, "Loading...", "Respawn")
                local slot, nextCheck = nil, 0
                local function checkOffers()
                    local viewing = top.page.group.Visible and survival.card.Visible
                    local auto = S.autoSelfRevive or S.autoSpawnRespawn
                    if not (alerts or auto or viewing) then
                        return
                    end
                    local now = os.clock()
                    if now < nextCheck then
                        return
                    end
                    nextCheck = now + 0.5
                    local ui = respawnUI()
                    local home = LP.PlayerGui:FindFirstChild("HomePage")
                    if not home or not slot or not slot:IsDescendantOf(home) then
                        slot = home and home:FindFirstChild("RespawnSlot", true)
                    end
                    local downedRoot = ui and ui:FindFirstChild("Downed")
                    local respawnRoot = slot and slot.Parent
                    local revive = offers(downedRoot, "Revive")
                    local respawn = offers(respawnRoot, "Respawn")
                    local reviveShown = downedRoot ~= nil and shown(downedRoot)
                    local respawnShown = (ui ~= nil and shown(ui:FindFirstChild("Death")))
                        or (respawnRoot ~= nil and shown(respawnRoot))
                    if not reviveShown then
                        autoTried.Revive = nil
                    end
                    if not respawnShown then
                        autoTried.Respawn = nil
                    end
                    if S.autoSelfRevive and reviveShown then
                        tryAuto(
                            "Revive",
                            downedRoot:FindFirstChild("Revive", true),
                            downedRoot:FindFirstChild("ReviveAd", true)
                        )
                    end
                    if S.autoSpawnRespawn and respawnShown then
                        tryAuto(
                            "Respawn",
                            respawnRoot and respawnRoot:FindFirstChild("Respawn", true),
                            respawnRoot and respawnRoot:FindFirstChild("RespawnAd", true)
                        )
                    end
                    if viewing then
                        put("Self revive", setRevive, revive)
                        put("Respawn", setRespawn, respawn)
                    end
                end
                local questRows = {}
                row(quests, "Quests", function()
                    local ok, view = pcall(read, "Quests", "GetView")
                    local n = 0
                    if ok and view then
                        for _, line in ipairs(view.Lines) do
                            for _, q in ipairs(line.Quests) do
                                n += 1
                                if not questRows[n] then
                                    local label, set = textLabel(quests, "", "Quest " .. n)
                                    questRows[n] = { label = label, set = set, bar = progressBar(quests) }
                                end
                                local r, def = questRows[n], q.Def or {}
                                local ratio = q.Completed and 1 or math.clamp(q.Ratio or 0, 0, 1)
                                r.label:set_visible(true)
                                r.label:set_title(def.Title or def.Name or def.Description or "Quest " .. n)
                                r.set(q.Completed and "Completed" or string.format("Active · %.0f%%", ratio * 100))
                                r.bar(ratio)
                            end
                        end
                    end
                    for i = n + 1, #questRows do
                        questRows[i].label:set_visible(false)
                        questRows[i].bar(nil)
                    end
                    if not ok then
                        return "Data unavailable"
                    end
                    return view and string.format("%d/%d complete", view.Completed, view.Total) or "No active quests"
                end)
                row(medal, "Medal Quest", function()
                    local m = read("MedalQuest", "Get")
                    if not m.Offered and not m.Claimed then
                        return "Not offered on this account"
                    end
                    local lines = {
                        m.Claimed and "Claimed" or m.Completed and "Complete" or m.Linked and "Linked" or "Not linked",
                    }
                    for i, step in ipairs(m.Steps or {}) do
                        if type(step) == "table" then
                            table.insert(
                                lines,
                                (step.Title or step.Name or "Step " .. i)
                                    .. (step.Completed and " · Done" or " · Pending")
                            )
                        end
                    end
                    if m.Reward then
                        table.insert(lines, "Reward: " .. itemLabel(m.Reward))
                    end
                    return table.concat(lines, "\n")
                end)
                row(account, "Daily login", function()
                    return string.format(
                        "Streak: %d days · %s",
                        read("DailyLogin", "Streak"),
                        read("DailyLogin", "CanClaim") and "Ready to claim" or "Not claimable"
                    )
                end)
                row(account, "PlayWave", function()
                    return string.format(
                        "%s · XP ×%g · Currency ×%g",
                        read("PlayWave", "IsVerified") and "Verified" or "Unverified",
                        read("PlayWave", "GetXpMultiplier"),
                        read("PlayWave", "GetCurrencyMultiplier")
                    )
                end)
                row(boosters, "Boosters", function()
                    local lines = {}
                    for id, expiry in pairs(read("Boosters", "Active")) do
                        table.insert(lines, itemLabel(id) .. " · " .. fmtDur(expiry - serverNow()))
                    end
                    table.sort(lines)
                    return #lines > 0 and table.concat(lines, "\n") or "No active boosters"
                end)
                row(boosters, "Multipliers", function()
                    local lines = {}
                    for _, m in ipairs(read("Multipliers", "GetDisplayAll")) do
                        table.insert(lines, string.format("%s ×%g", m.Title or "Bonus", m.Mult))
                    end
                    return #lines > 0 and table.concat(lines, "\n") or "No active multipliers"
                end)
                row(event, "Featured Missions", function()
                    local lines = {}
                    for _, m in ipairs(read("Event", "GetFeaturedMissions")) do
                        local def = m.Def or {}
                        table.insert(
                            lines,
                            string.format(
                                "%s · %d/%d",
                                def.Title or "Mission",
                                m.Progress or 0,
                                m.Requirement or def.Requirement or 0
                            )
                        )
                    end
                    return #lines > 0 and table.concat(lines, "\n") or "No featured missions"
                end)
                row(event, "Tier details", function()
                    local lines = { "Skipped tiers: " .. read("Event", "GetSkippedTiers") }
                    for _, t in ipairs(read("Event", "GetTierProgress")) do
                        local progress = t.required > 0
                                and string.format(" · %d/%d from previous tier", t.ownedFromPrevious, t.required)
                            or ""
                        table.insert(lines, string.format("Tier %d · %s%s", t.index, t.status, progress))
                    end
                    return table.concat(lines, "\n")
                end)
                local nextRefresh = 0
                for _, group in ipairs({ quests, survival, boosters, event, account }) do
                    group.card:GetPropertyChangedSignal("Visible"):Connect(function()
                        nextRefresh = 0
                    end)
                end
                return function()
                    local character = localChar()
                    local dr = character and character.DataRegistry
                    local state = dr and dr:Get("State")
                    local down = dr and (dr:Get("Downed") == true or state == "Carried" or state == "Downed")
                    updateDowned(character, down, os.clock())
                    checkOffers()
                    if not top.page.group.Visible or os.clock() < nextRefresh then
                        return
                    end
                    nextRefresh = os.clock() + (survival.card.Visible and 0.5 or 2)
                    local function value(module, method, format)
                        local ok, v = pcall(read, module, method)
                        return ok and type(v) == "number" and string.format(format, v) or "—"
                    end
                    summary(
                        value("DailyLogin", "Streak", "%d days"),
                        value("PlayWave", "GetXpMultiplier", "×%g"),
                        value("PlayWave", "GetCurrencyMultiplier", "×%g")
                    )
                    for _, refresh in ipairs(readers) do
                        refresh()
                    end
                end
            end
            S.refreshTrackers = buildTrackers()

            local gStatus, eventPage = dashboard(tab, "Event", { "Overview", "Missions", "Shop", "Exchange" })
            local eventMetrics = metrics(gStatus, { "Stars", "Tier", "Time left" })
            local _, setEvStatus = textLabel(gStatus, "Waiting for event data...")
            local eventBar = progressBar(gStatus, "Event progress")
            eventBar(nil)
            local gCollect = eventPage("Overview", "Auto-collect")
            local information = eventPage("Overview", "Event information", 900)
            local _, setEvTimers = textLabel(information, "-", "Countdown")
            local _, setEvProgress = textLabel(gStatus, "-")

            local _, setCollectStatus = textLabel(gCollect, "-", "Pickups")
            S.eventAutoChk = chk(gCollect, {
                Label = "Auto-collect Stars & Elf (teleport)",
                Description = "Teleports to pickups. The game handles collection.",
                Value = S.eventAutoCollect,
                Callback = function(_, v)
                    S.eventAutoCollect = v and true or false
                    if not S.eventAutoCollect then
                        S.eventTarget, S.eventTargetLabel, S.eventTargetDist, S.eventTargetKind = nil, nil, nil, nil
                        table.clear(S.eventSkip)
                        S.eventAutoStatus = "Off"
                    end
                    say("event auto-collect " .. (S.eventAutoCollect and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            S.eventBoostChk = chk(gCollect, {
                Label = "Also teleport to Speed / Jump / Invincibility boosts",
                Value = S.eventCollectBoosts,
                Callback = function(_, v)
                    S.eventCollectBoosts = v and true or false
                    S.eventTarget, S.eventTargetLabel, S.eventTargetDist, S.eventTargetKind = nil, nil, nil, nil
                    say("event boost pickups " .. (S.eventCollectBoosts and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            textLabel(
                information,
                "Pauses near nextbots, when downed or ragdolled, in lobby, or during movement macros.",
                "Auto-collect safety"
            )

            local gMissions = eventPage("Missions", "Weekly missions")
            local _, setMissionStatus = textLabel(gMissions, "-", "Missions")
            local helperRow = hbox(gMissions, h, 6)
            local idleBtn = btnIn(helperRow, tab, {
                Text = "Auto Idle: Off",
                Size = UDim2.fromOffset(132, h),
                LayoutOrder = 1,
                Callback = function()
                    S.autoIdle = not S.autoIdle
                    S.lastAutoAt = os.clock()
                    if S.autoIdleChk then
                        setTicked(S.autoIdleChk, S.autoIdle)
                    end
                    say("idle emote " .. (S.autoIdle and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            local reviveBtn = btnIn(helperRow, tab, {
                Text = "Auto Revive: Off",
                Size = UDim2.fromOffset(132, h),
                LayoutOrder = 2,
                Callback = function()
                    S.autoRevive = not S.autoRevive
                    if S.autoReviveChk then
                        setTicked(S.autoReviveChk, S.autoRevive)
                    end
                    say("auto revive " .. (S.autoRevive and "on" or "off"))
                    S.refreshSoon()
                end,
            })
            textLabel(
                gMissions,
                "Uses the existing Idle Emote and Auto Revive features only. Mission progress is never spoofed; other missions stay manual.",
                "Mission helpers"
            )
            local missionRows = {}

            local gShop = eventPage("Shop", "Event shop")
            local _, setShopNote = textLabel(gShop, "Loading event shop...", "Manual purchase")
            local shopRows, shopKey = nil, nil
            local tierFilter, query = "All tiers", ""
            local function filterShop()
                local header, matched
                for _, r in ipairs(shopRows or {}) do
                    if r.kind == "head" then
                        if header then
                            header.Visible = matched
                        end
                        header, matched = r.row, false
                    else
                        r.row.Visible = (tierFilter == "All tiers" or tierFilter == "Tier " .. r.index)
                            and r.name.Text:lower():find(query, 1, true) ~= nil
                        if r.row.Visible then
                            matched = true
                        end
                    end
                end
                if header then
                    header.Visible = matched
                end
            end
            local tierPicker = gShop:create_dropdown({
                title = "Tier",
                options = { tierFilter },
                default = tierFilter,
                callback = function(v)
                    tierFilter = v
                    filterShop()
                end,
            })
            inputIn(gShop, tab, {
                PlaceHolder = "Search items",
                Callback = function(_, v)
                    query = v:lower()
                    filterShop()
                end,
            })
            local buyItem

            local gMeter = eventPage("Overview", "Gifting meter", 600)
            local _, setMeterText = textLabel(gMeter, "-", "Meter")
            local gExchange = eventPage("Exchange", "Exchange rates")
            local _, setExchangeText = textLabel(gExchange, "-", "Exchange")

            local function ensureMissionRows(n)
                while #missionRows < n do
                    local i = #missionRows + 1
                    local w, setter = textLabel(gMissions, "", "Weekly mission " .. i)
                    missionRows[i] =
                        { bar = progressBar(gMissions), w = w, set = setter, title = "", body = "", vis = false }
                end
                for i, row in ipairs(missionRows) do
                    local vis = i <= n
                    if row.vis ~= vis then
                        row.vis = vis
                        if not vis then
                            row.bar(nil)
                        end
                        pcall(function()
                            row.w:set_visible(vis)
                        end)
                    end
                end
            end

            local function ensureSubscribed(E)
                if S.eventSubscribed or not E then
                    return
                end
                S.eventSubscribed = true
                local function onChange()
                    if not alive() then
                        return
                    end
                    S.eventDirty = true
                    if S.refreshSoon then
                        S.refreshSoon()
                    end
                end
                for _, name in ipairs({ "OnChanged", "OnPhaseChanged" }) do
                    local fn = E[name]
                    if type(fn) == "function" then
                        local ok, unsub = pcall(fn, onChange)
                        if ok and type(unsub) == "function" then
                            table.insert(S.eventUnsubs, unsub)
                        end
                    end
                end
                S.eventDirty = true
            end

            local function readSnapshot(E)
                local okC, curName, cfg = pcall(function()
                    return E.GetCurrent()
                end)
                if not okC or curName == nil or cfg == nil then
                    return nil, "No active event"
                end
                local okP, phase = pcall(function()
                    return E.GetPhase()
                end)
                if not okP then
                    return nil, "Event phase unavailable"
                end
                phase = tostring(phase or "")
                local okB, bal = pcall(function()
                    return E.Balance()
                end)
                local balance = okB and (tonumber(bal) or 0) or 0
                local okTier, tier = pcall(E.GetProgressTier)
                local okE, endsAt = pcall(function()
                    return E.GetEndsAt()
                end)
                endsAt = okE and tonumber(endsAt) or nil
                local okS, secs = pcall(function()
                    return E.SecondsUntilPhaseChange()
                end)
                secs = okS and tonumber(secs) or nil
                local okN, nextWeek = pcall(function()
                    return E.GetNextWeekAt()
                end)
                nextWeek = okN and tonumber(nextWeek) or nil
                local okT, rawTiers = pcall(function()
                    return E.GetTiers()
                end)
                rawTiers = okT and type(rawTiers) == "table" and rawTiers or {}
                local now = serverNow()
                local evName =
                    tostring((type(cfg) == "table" and cfg.Name) or (type(curName) == "string" and curName) or "Event")

                local tiers = {}
                local tierMap = {}
                local prevIds = nil
                local totalItems, ownedItems, completedTiers, openTiers = 0, 0, 0, 0
                for i, raw in ipairs(rawTiers) do
                    if type(raw) == "table" then
                        local index = tonumber(raw.Index) or i
                        local rawItems = type(raw.Items) == "table" and raw.Items or {}
                        local prevOwned = 0
                        if i > 1 and prevIds then
                            for _, pid in ipairs(prevIds) do
                                if realOwned(pid) then
                                    prevOwned = prevOwned + 1
                                end
                            end
                        end
                        local required = tonumber(raw.RequiredFromPrevious) or 0
                        local timeOpen = raw.IsTimeOpen == true
                        local chain = (i == 1) or (prevOwned >= required)
                        local items, ids = {}, {}
                        local owned = 0
                        for _, it in ipairs(rawItems) do
                            if type(it) == "table" then
                                local id = tonumber(it.ItemId)
                                if id then
                                    local price = tonumber(it.Price) or 0
                                    local own = realOwned(id)
                                    if own then
                                        owned = owned + 1
                                    end
                                    items[#items + 1] = { id = id, price = price, owned = own, name = itemLabel(id) }
                                    ids[#ids + 1] = id
                                end
                            end
                        end
                        local allOwned = #items > 0 and owned == #items
                        totalItems = totalItems + #items
                        ownedItems = ownedItems + owned
                        local tier = {
                            Index = index,
                            Items = items,
                            Owned = owned,
                            Total = #items,
                            AllOwned = allOwned,
                            TimeOpen = timeOpen,
                            OpensAt = tonumber(raw.OpensAt),
                            Required = required,
                            PrevOwned = prevOwned,
                            Chain = chain,
                            Status = "Locked",
                            Reason = "",
                        }
                        if allOwned then
                            tier.Status = "Completed"
                            completedTiers = completedTiers + 1
                        elseif phase ~= "Active" then
                            tier.Status = "Locked"
                            tier.Reason = "Event not active"
                        elseif not timeOpen then
                            tier.Status = "Locked"
                            if tier.OpensAt and tier.OpensAt > now then
                                tier.Reason = "Opens in " .. fmtDur(tier.OpensAt - now)
                            else
                                tier.Reason = "Tier closed"
                            end
                        elseif not chain then
                            tier.Status = "Locked"
                            tier.Reason = string.format("Needs %d/%d from previous tier", prevOwned, required)
                        else
                            tier.Status = "Open"
                            tier.Reason = "Open"
                            openTiers = openTiers + 1
                        end
                        tiers[#tiers + 1] = tier
                        tierMap[index] = tier
                        prevIds = ids
                    end
                end

                local okM, missionWeeks = pcall(function()
                    return E.GetMissionWeeks()
                end)
                missionWeeks = okM and type(missionWeeks) == "table" and missionWeeks or {}
                local weeks = {}
                for _, wk in ipairs(missionWeeks) do
                    if type(wk) == "table" then
                        local missions = {}
                        local list = type(wk.Missions) == "table" and wk.Missions or {}
                        local done = 0
                        for _, mm in ipairs(list) do
                            if type(mm) == "table" then
                                local def = type(mm.Def) == "table" and mm.Def or {}
                                local req = tonumber(mm.Requirement) or tonumber(def.Requirement) or 0
                                local prog = tonumber(mm.Progress) or 0
                                local completed = mm.Completed == true or (req > 0 and prog >= req)
                                if completed then
                                    done = done + 1
                                end
                                local mtype = tostring(def.Type or "")
                                local hint = "Manual - not automated"
                                if mtype == "Playtime" or mtype == "EmoteTime" then
                                    hint = "Helper: Auto Idle (toggle above or Automation tab)"
                                elseif mtype == "Revives" then
                                    hint = "Helper: Auto Revive (toggle above or Automation tab)"
                                end
                                missions[#missions + 1] = {
                                    Id = tonumber(mm.Id) or 0,
                                    Title = tostring(def.Title or ("Mission " .. tostring(mm.Id or "?"))),
                                    Desc = tostring(def.Description or ""),
                                    Type = mtype,
                                    Progress = prog,
                                    Requirement = req,
                                    Completed = completed,
                                    Reward = rewardsLabel(def.Rewards),
                                    Hint = hint,
                                }
                            end
                        end
                        weeks[#weeks + 1] = {
                            Week = tonumber(wk.Week) or (#weeks + 1),
                            Missions = missions,
                            Done = done,
                            Total = #missions,
                            Completed = wk.Completed == true or (#missions > 0 and done == #missions),
                        }
                    end
                end

                local okMeter, meter = pcall(function()
                    return E.GetMeter()
                end)
                if not okMeter or type(meter) ~= "table" then
                    meter = nil
                end
                local okEx, exOpen = pcall(function()
                    return E.IsExchangeOpen()
                end)
                local exchangeOpen = okEx and exOpen == true

                return {
                    Name = evName,
                    Phase = phase,
                    Balance = balance,
                    ValidBalance = okB and tonumber(bal) ~= nil,
                    ProgressTier = okTier and tonumber(tier) or nil,
                    EndsAt = endsAt,
                    PhaseSecs = secs,
                    NextWeekAt = nextWeek,
                    Now = now,
                    Tiers = tiers,
                    TierMap = tierMap,
                    CompletedTiers = completedTiers,
                    OpenTiers = openTiers,
                    TotalItems = totalItems,
                    OwnedItems = ownedItems,
                    Weeks = weeks,
                    Meter = meter,
                    ExchangeOpen = exchangeOpen,
                    GetExchangeRate = E.GetExchangeRate,
                    QuoteExchange = E.QuoteExchange,
                }
            end

            local function destroyShopRows()
                if not shopRows then
                    return
                end
                for _, r in ipairs(shopRows) do
                    if r.row then
                        pcall(function()
                            r.row:Destroy()
                        end)
                    end
                end
                shopRows, shopKey = nil, nil
            end

            local function buildShopRows(tiers)
                local keyParts = {}
                for _, t in ipairs(tiers) do
                    keyParts[#keyParts + 1] = tostring(t.Index) .. ":" .. tostring(#t.Items)
                end
                local key = table.concat(keyParts, "|")
                if shopRows and shopKey == key then
                    return
                end
                destroyShopRows()
                shopRows, shopKey = {}, key
                local options = { "All tiers" }
                for _, t in ipairs(tiers) do
                    table.insert(options, "Tier " .. t.Index)
                end
                if not table.find(options, tierFilter) then
                    tierFilter = options[1]
                end
                tierPicker:set_options(options, tierFilter)
                for _, t in ipairs(tiers) do
                    local headRow = gShop._row(headH)
                    local headLbl = Instance.new("TextLabel")
                    headLbl.BackgroundTransparency = 1
                    headLbl.Position = UDim2.fromOffset(0, 0)
                    headLbl.Size = UDim2.new(1, 0, 1, 0)
                    headLbl.TextXAlignment = Enum.TextXAlignment.Left
                    headLbl.TextTruncate = Enum.TextTruncate.AtEnd
                    gui:style_inline(headLbl, true)
                    headLbl.Parent = headRow
                    shopRows[#shopRows + 1] = { kind = "head", row = headRow, lbl = headLbl, index = t.Index }
                    for _, it in ipairs(t.Items) do
                        local row = gShop._row(itemH)
                        local nameLbl = Instance.new("TextLabel")
                        nameLbl.BackgroundTransparency = 1
                        nameLbl.Position = UDim2.fromOffset(2, 0)
                        nameLbl.Size = UDim2.new(1, -(btnW + 12), 0, 18)
                        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
                        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
                        gui:style_inline(nameLbl)
                        nameLbl.Parent = row
                        local statLbl = Instance.new("TextLabel")
                        statLbl.BackgroundTransparency = 1
                        statLbl.Position = UDim2.fromOffset(2, 19)
                        statLbl.Size = UDim2.new(1, -(btnW + 12), 0, 16)
                        statLbl.TextXAlignment = Enum.TextXAlignment.Left
                        statLbl.TextTruncate = Enum.TextTruncate.AtEnd
                        gui:style_inline(statLbl)
                        statLbl.TextSize = 11
                        statLbl.Parent = row
                        local buy = Instance.new("TextButton")
                        buy.Name = "Buy"
                        buy.AutoButtonColor = false
                        buy.TextTruncate = Enum.TextTruncate.AtEnd
                        buy.AnchorPoint = Vector2.new(1, 0.5)
                        buy.Position = UDim2.new(1, 0, 0.5, 0)
                        buy.Size = UDim2.fromOffset(btnW, btnH)
                        gui:style_inline(buy)
                        gui:select_inline(buy, false)
                        local itemId = it.id
                        buy.Activated:Connect(function()
                            buyItem(itemId)
                        end)
                        buy.Parent = row
                        shopRows[#shopRows + 1] = {
                            kind = "item",
                            row = row,
                            name = nameLbl,
                            stat = statLbl,
                            buy = buy,
                            index = t.Index,
                            itemId = itemId,
                        }
                    end
                end
            end

            local function findTierItem(tier, id)
                for _, it in ipairs(tier.Items) do
                    if it.id == id then
                        return it
                    end
                end
                return nil
            end

            local function renderShop(snap)
                if not snap.Tiers or #snap.Tiers == 0 then
                    destroyShopRows()
                    return
                end
                buildShopRows(snap.Tiers)
                local now = snap.Now
                for _, r in ipairs(shopRows) do
                    local tier = snap.TierMap[r.index]
                    if r.kind == "head" then
                        local text = ""
                        if tier then
                            if tier.Status == "Completed" then
                                text = string.format(
                                    "Tier %d · Completed · %d/%d owned",
                                    tier.Index,
                                    tier.Owned,
                                    tier.Total
                                )
                            elseif tier.Status == "Locked" then
                                text = string.format(
                                    "Tier %d · Locked · %s · %d/%d",
                                    tier.Index,
                                    tier.Reason,
                                    tier.Owned,
                                    tier.Total
                                )
                            else
                                text =
                                    string.format("Tier %d · Open · %d/%d owned", tier.Index, tier.Owned, tier.Total)
                            end
                        end
                        if r.lbl.Text ~= text then
                            r.lbl.Text = text
                        end
                    elseif tier then
                        local item = findTierItem(tier, r.itemId)
                        if item then
                            local reason, available = "", false
                            if item.owned then
                                reason = "Owned"
                            elseif snap.Phase ~= "Active" then
                                reason = "Locked · event not active"
                            elseif not tier.TimeOpen then
                                if tier.OpensAt and tier.OpensAt > now then
                                    reason = "Locked · tier opens in " .. fmtDur(tier.OpensAt - now)
                                else
                                    reason = "Locked · tier closed"
                                end
                            elseif not tier.Chain then
                                reason = string.format(
                                    "Locked · needs %d/%d from previous tier",
                                    tier.PrevOwned,
                                    tier.Required
                                )
                            elseif item.price > snap.Balance then
                                reason = string.format(
                                    "%s Stars · need %s more",
                                    comma(item.price),
                                    comma(item.price - snap.Balance)
                                )
                            else
                                reason = comma(item.price) .. " Stars"
                                available = true
                            end
                            if S.eventBusy and not item.owned then
                                if S.eventBusy == item.id then
                                    reason = "Purchase request running..."
                                else
                                    reason = reason .. " · request running"
                                end
                                available = false
                            end
                            if r.name.Text ~= item.name then
                                r.name.Text = item.name
                            end
                            if r.stat.Text ~= reason then
                                r.stat.Text = reason
                            end
                            r.stat.TextTransparency = (available or item.owned) and 0 or 0.35
                            local bt = item.owned and "Owned" or ((S.eventBusy == item.id) and "..." or "Beli")
                            if r.buy.Text ~= bt then
                                r.buy.Text = bt
                            end
                            local can = available and not S.eventBusy
                            r.buy.Interactable = can
                            gui:select_inline(r.buy, can)
                            r.buy.TextTransparency = can and 0 or 0.55
                        end
                    end
                end
                filterShop()
            end

            local function checkBuy(itemId)
                itemId = tonumber(itemId)
                if not itemId then
                    return false, "invalid item"
                end
                if S.eventBusy then
                    return false, "another request is running"
                end
                local E = getEvent()
                if not E then
                    return false, "event module unavailable"
                end
                local okP, phase = pcall(function()
                    return E.GetPhase()
                end)
                if not okP or phase ~= "Active" then
                    return false, "event is not active"
                end
                local okT, tiers = pcall(function()
                    return E.GetTiers()
                end)
                if not okT or type(tiers) ~= "table" then
                    return false, "event shop unavailable"
                end
                local foundTier, foundItem, foundIndex, foundPrev = nil, nil, 0, 0
                local prevIds = nil
                for i, raw in ipairs(tiers) do
                    if type(raw) == "table" then
                        local ids = {}
                        local prevOwned = 0
                        if i > 1 and prevIds then
                            for _, pid in ipairs(prevIds) do
                                if realOwned(pid) then
                                    prevOwned = prevOwned + 1
                                end
                            end
                        end
                        local items = type(raw.Items) == "table" and raw.Items or {}
                        for _, it in ipairs(items) do
                            if type(it) == "table" then
                                local id = tonumber(it.ItemId)
                                if id then
                                    ids[#ids + 1] = id
                                    if id == itemId then
                                        foundTier, foundItem, foundIndex, foundPrev = raw, it, i, prevOwned
                                    end
                                end
                            end
                        end
                        prevIds = ids
                        if foundItem then
                            break
                        end
                    end
                end
                if not foundItem or not foundTier then
                    return false, "item is not in the event shop"
                end
                if realOwned(itemId) then
                    return false, "already owned"
                end
                local required = tonumber(foundTier.RequiredFromPrevious) or 0
                if foundTier.IsTimeOpen ~= true then
                    return false, "tier is not open yet"
                end
                if foundIndex > 1 and foundPrev < required then
                    return false, string.format("tier needs %d/%d items from previous tier", foundPrev, required)
                end
                local price = tonumber(foundItem.Price) or 0
                local okB, bal = pcall(function()
                    return E.Balance()
                end)
                local balance = okB and (tonumber(bal) or 0) or 0
                if price > balance then
                    return false, string.format("not enough Stars (%s/%s)", comma(balance), comma(price))
                end
                local shops = getShops()
                if not shops or type(shops.Purchase) ~= "function" then
                    return false, "official shop path unavailable"
                end
                return true, nil, price
            end

            buyItem = function(itemId)
                if S.eventBusy then
                    say("event shop: request already running", "warn")
                    return
                end
                local ok, why, price = checkBuy(itemId)
                if not ok then
                    say("event buy: " .. tostring(why), "warn")
                    if gui.notify then
                        pcall(function()
                            gui:notify({ type = "warning", title = "Event shop", text = tostring(why) })
                        end)
                    end
                    S.eventDirty = true
                    S.refreshSoon()
                    return
                end
                local shops = getShops()
                if not shops then
                    say("event buy: shop unavailable", "warn")
                    return
                end
                local token = {}
                S.eventBusy = tonumber(itemId)
                S.eventBuyToken = token
                S.eventDirty = true
                S.refreshSoon()
                local labelName = itemLabel(itemId)
                task.spawn(function()
                    local okCall, bought = pcall(function()
                        return shops.Purchase(itemId)
                    end)
                    if S.eventBuyToken ~= token then
                        return
                    end
                    S.eventBusy = nil
                    S.eventBuyToken = nil
                    if not alive() then
                        return
                    end
                    if okCall and bought then
                        markRealOwned(itemId)
                        say(
                            "event shop: purchased " .. labelName .. " for " .. tostring(price or "?") .. " Stars",
                            "info"
                        )
                        if gui.notify then
                            pcall(function()
                                gui:notify({ type = "success", title = "Event shop", text = "Purchased " .. labelName })
                            end)
                        end
                    else
                        local whyFail = okCall and "server declined purchase" or tostring(bought)
                        say("event shop: purchase failed - " .. tostring(whyFail), "warn")
                        if gui.notify then
                            pcall(function()
                                gui:notify({ type = "warning", title = "Event shop", text = tostring(whyFail) })
                            end)
                        end
                    end
                    S.eventDirty = true
                    S.refreshSoon()
                end)
            end

            local CollectablesService = nil
            do
                local sv = ReplicatedStorage:FindFirstChild("Services")
                local as = sv and sv:FindFirstChild("Asset")
                local cs = as and as:FindFirstChild("CollectablesService")
                if cs then
                    CollectablesService = need(cs)
                end
            end

            local boostSubtypes = {
                Speed = true,
                Jump = true,
                Invincibility = true,
            }

            local function collectableInfoMap()
                local map = {}
                if not CollectablesService or type(CollectablesService.Contexts) ~= "table" then
                    return map
                end
                for _, ctx in ipairs(CollectablesService.Contexts) do
                    local ids = type(ctx) == "table" and ctx.CollectableIDs or nil
                    if type(ids) == "table" then
                        for _, c in pairs(ids) do
                            if type(c) == "table" and type(c.GetCollectableModel) == "function" then
                                local okM, m = pcall(function()
                                    return c:GetCollectableModel()
                                end)
                                if okM and m then
                                    local props = c.Properties
                                    local sub = props and props.Subtype and props.Subtype.Value or nil
                                    local colProp = props and props.Collected and props.Collected.Value or nil
                                    map[m] = {
                                        client = c,
                                        subtype = sub,
                                        boost = type(sub) == "string" and boostSubtypes[sub] == true or false,
                                        collected = c.Collected == true or colProp == true,
                                    }
                                end
                            end
                        end
                    end
                end
                return map
            end

            local function partPos(obj)
                if obj:IsA("Model") then
                    local p = obj.PrimaryPart
                        or obj:FindFirstChild("HumanoidRootPart")
                        or obj:FindFirstChild("Hitbox")
                        or obj:FindFirstChildWhichIsA("BasePart")
                        or obj:FindFirstChildWhichIsA("BasePart", true)
                    return p and p.Position or nil
                elseif obj:IsA("BasePart") then
                    return obj.Position
                end
                return nil
            end

            local function isTicketActive(m)
                if not m or not m:IsDescendantOf(workspace) then
                    return false
                end
                if m:IsA("Model") then
                    local kids = m:GetChildren()
                    if #kids == 0 then
                        return false
                    end
                    if #kids == 1 and kids[1].Name == "HumanoidRootPart" then
                        return false
                    end
                end
                return true
            end

            local function fireTouchReward(elf)
                local tag = elf and elf:GetAttribute("Tag")
                if tag == nil then
                    return false
                end
                local rem = ReplicatedStorage:FindFirstChild("Remotes")
                local ch = rem and rem:FindFirstChild("Character")
                local tr = ch and ch:FindFirstChild("TouchReward")
                if not tr or not tr:IsA("RemoteEvent") then
                    return false
                end
                return pcall(function()
                    tr:FireServer(tag)
                end)
            end

            local function findNearBot(origin, maxDist)
                local folder = workspace:FindFirstChild("Players")
                if not folder then
                    return nil, math.huge
                end
                local nearName, nearDist = nil, maxDist or math.huge
                for _, m in ipairs(folder:GetChildren()) do
                    if isBotModel(m) then
                        local pos = partPos(m)
                        if pos then
                            local d = (pos - origin).Magnitude
                            if d < nearDist then
                                nearName, nearDist = m.Name, d
                            end
                        end
                    end
                end
                return nearName, nearDist
            end

            local function findElf(origin)
                local folder = workspace:FindFirstChild("Players")
                if not folder then
                    return nil, nil, nil
                end
                local best, bestPos, bestDist = nil, nil, math.huge
                for _, m in ipairs(folder:GetChildren()) do
                    if
                        m:IsA("Model")
                        and isElfModel(m)
                        and not S.eventSkip[m]
                        and not S.eventElfTouched[m]
                    then
                        local pos = partPos(m)
                        if pos then
                            local d = origin and (pos - origin).Magnitude or 0
                            if d < bestDist then
                                best, bestPos, bestDist = m, pos, d
                            end
                        end
                    end
                end
                return best, bestPos, bestDist
            end

            local function macroActive()
                local mc = S.macro
                if type(mc) ~= "table" then
                    return false
                end
                return (mc.edash and os.clock() - mc.edashLast < 0.5)
                    or mc.bhop == true
                    or (mc.holdBhop and UserInputService:IsKeyDown(Enum.KeyCode.Space))
                    or mc.slide == true
                    or mc.slideHop == true
                    or mc.wallhop == true
                    or mc.spam == true
            end

            local function syncHelpers()
                local idleText = "Auto Idle: " .. (S.autoIdle and "On" or "Off")
                if idleBtn.Text ~= idleText then
                    idleBtn.Text = idleText
                end
                local reviveText = "Auto Revive: " .. (S.autoRevive and "On" or "Off")
                if reviveBtn.Text ~= reviveText then
                    reviveBtn.Text = reviveText
                end
                gui:select_inline(idleBtn, S.autoIdle == true)
                gui:select_inline(reviveBtn, S.autoRevive == true)
            end

            local function syncEvent()
                syncHelpers()
                local E = getEvent()
                if not E then
                    eventMetrics("—", "—", "—")
                    eventBar(nil)
                    ensureMissionRows(0)
                    destroyShopRows()
                    put("evStatus", setEvStatus, "Event service not available yet.")
                    put("evTimers", setEvTimers, "-")
                    put("evProgress", setEvProgress, "-")
                    put("collect", setCollectStatus, S.eventAutoCollect and (S.eventAutoStatus or "Scanning") or "Off")
                    put("missions", setMissionStatus, "-")
                    put("shop", setShopNote, "Event shop unavailable")
                    put("meter", setMeterText, "-")
                    put("exchange", setExchangeText, "-")
                    return
                end
                ensureSubscribed(E)
                local snap, err = readSnapshot(E)
                if not snap then
                    eventMetrics("—", "—", "—")
                    eventBar(nil)
                    ensureMissionRows(0)
                    put("evStatus", setEvStatus, tostring(err or "No active event"))
                    put("evTimers", setEvTimers, "-")
                    put("evProgress", setEvProgress, "-")
                    put("collect", setCollectStatus, S.eventAutoCollect and (S.eventAutoStatus or "Scanning") or "Off")
                    put("missions", setMissionStatus, "No weekly missions")
                    put("shop", setShopNote, "No active event")
                    put("meter", setMeterText, "No active event")
                    put("exchange", setExchangeText, "No active event")
                    if shopRows then
                        destroyShopRows()
                    end
                    return
                end

                local now = snap.Now
                local phase = snap.Phase
                put("evStatus", setEvStatus, snap.Name .. " · " .. phase)
                local left = snap.EndsAt and (snap.EndsAt - now) or snap.PhaseSecs
                local timeLine
                if left and left > 0 then
                    timeLine = "Ends in " .. fmtDur(left)
                elseif snap.EndsAt or snap.PhaseSecs then
                    timeLine = "Ended"
                else
                    timeLine = "No timer"
                end
                local weekLine = ""
                if #snap.Weeks > 0 then
                    local curWeek = snap.Weeks[1].Week
                    if snap.NextWeekAt and snap.NextWeekAt > now then
                        weekLine =
                            string.format(" · Week %d · next week in %s", curWeek, fmtDur(snap.NextWeekAt - now))
                    else
                        weekLine = string.format(" · Week %d (final week)", curWeek)
                    end
                end
                eventMetrics(
                    snap.ValidBalance and comma(snap.Balance) or "—",
                    snap.ProgressTier or "—",
                    (timeLine:gsub("^Ends in ", ""))
                )
                eventBar(snap.TotalItems > 0 and snap.OwnedItems / snap.TotalItems or nil)
                put("evTimers", setEvTimers, timeLine .. weekLine)

                put(
                    "evProgress",
                    setEvProgress,
                    string.format(
                        "Tiers: %d/%d completed · %d open · Items: %s/%s owned",
                        snap.CompletedTiers,
                        #snap.Tiers,
                        snap.OpenTiers,
                        comma(snap.OwnedItems),
                        comma(snap.TotalItems)
                    )
                )

                local collectText = S.eventAutoCollect and S.eventAutoStatus or "Off"
                if S.eventAutoCollect and S.eventTargetLabel and S.eventTargetDist then
                    collectText ..= string.format("\nTarget: %s · %.0f studs", S.eventTargetLabel, S.eventTargetDist)
                end
                if snap.ValidBalance then
                    S.eventStartBalance = S.eventStartBalance or snap.Balance
                    collectText ..= string.format(" · Net Stars this session: %+d", snap.Balance - S.eventStartBalance)
                end
                put("collect", setCollectStatus, collectText)

                local curWeekInfo = snap.Weeks[1]
                local missionHead
                if curWeekInfo then
                    missionHead = string.format(
                        "Week %d · %d/%d complete",
                        curWeekInfo.Week,
                        curWeekInfo.Done,
                        curWeekInfo.Total
                    )
                else
                    missionHead = "No weekly missions available"
                end
                put("missions", setMissionStatus, missionHead)

                if gMissions.card.Visible then
                    local flat = {}
                    for _, wk in ipairs(snap.Weeks) do
                        for _, mm in ipairs(wk.Missions) do
                            flat[#flat + 1] = { Week = wk.Week, Mission = mm }
                        end
                    end
                    ensureMissionRows(#flat)
                    for i, entry in ipairs(flat) do
                        local row = missionRows[i]
                        local mm = entry.Mission
                        local title = string.format(
                            "Week %d · %s%s",
                            entry.Week,
                            mm.Title,
                            mm.Completed and " · Completed" or ""
                        )
                        local req = mm.Requirement
                        local prog = math.min(mm.Progress, req)
                        local pct = req > 0 and math.floor(prog / req * 100) or (mm.Completed and 100 or 0)
                        row.bar(pct / 100)
                        local stateText = mm.Completed and "Completed" or "In progress"
                        local lines = {}
                        if mm.Desc ~= "" then
                            lines[#lines + 1] = mm.Desc
                        end
                        lines[#lines + 1] =
                            string.format("Progress: %s / %s (%d%%) · %s", comma(prog), comma(req), pct, stateText)
                        lines[#lines + 1] = "Reward: " .. mm.Reward
                        lines[#lines + 1] = mm.Hint
                        local body = table.concat(lines, "\n")
                        if row.title ~= title then
                            row.title = title
                            pcall(function()
                                row.w:set_title(title)
                            end)
                        end
                        if row.body ~= body then
                            row.body = body
                            pcall(row.set, body)
                        end
                    end
                end
                if #snap.Tiers > 0 then
                    if gShop.card.Visible then
                        renderShop(snap)
                    end
                else
                    destroyShopRows()
                end
                local shopNote
                if S.eventBusy then
                    shopNote = string.format(
                        "Manual only · request running: %s · balance %s Stars",
                        itemLabel(S.eventBusy),
                        comma(snap.Balance)
                    )
                else
                    shopNote = string.format("Manual only (no auto-buy) · balance %s Stars", comma(snap.Balance))
                end
                put("shop", setShopNote, shopNote)

                local meter = snap.Meter
                if meter then
                    local value = tonumber(meter.Value) or 0
                    local milestones = type(meter.Milestones) == "table" and meter.Milestones or {}
                    local reached, paid = 0, 0
                    local nextMs, nextAt = nil, nil
                    for _, ms in ipairs(milestones) do
                        if type(ms) == "table" then
                            if ms.IsReached == true then
                                reached = reached + 1
                            end
                            if ms.IsPaid == true then
                                paid = paid + 1
                            end
                            local at = tonumber(ms.At)
                            if at and at > value and (not nextAt or at < nextAt) then
                                nextMs, nextAt = ms, at
                            end
                        end
                    end
                    local lines = {}
                    lines[#lines + 1] = string.format(
                        "Value: %s · milestones %d/%d reached · %d paid",
                        comma(value),
                        reached,
                        #milestones,
                        paid
                    )
                    if nextMs and nextAt then
                        lines[#lines + 1] = string.format(
                            "Next: %s (%s to go) · %s",
                            comma(nextAt),
                            comma(nextAt - value),
                            rewardsLabel(nextMs.Rewards)
                        )
                    else
                        lines[#lines + 1] = "All milestones reached"
                    end
                    local unseen = tonumber(meter.Unseen) or 0
                    if unseen > 0 then
                        lines[#lines + 1] = string.format("Unseen rewards: %d (open the event page in-game)", unseen)
                    end
                    lines[#lines + 1] = "Filled by Robux gifting during the event; Star pickups do not add meter."
                    put("meter", setMeterText, table.concat(lines, "\n"))
                else
                    put("meter", setMeterText, "No Gifting Meter data for this event.")
                end

                if snap.ExchangeOpen then
                    local lines = { "Exchange is OPEN" }
                    for _, target in ipairs({ "Tokens", "Points", "Experience" }) do
                        local okR, rate = pcall(function()
                            return snap.GetExchangeRate(target)
                        end)
                        rate = okR and tonumber(rate) or nil
                        local okQ, need, gain = pcall(function()
                            local a, b = snap.QuoteExchange(target, 100)
                            return a, b
                        end)
                        need = okQ and tonumber(need) or 0
                        gain = okQ and tonumber(gain) or 0
                        local labelTxt = target == "Experience" and "XP" or target
                        if rate and rate > 0 then
                            if need > 0 and gain > 0 then
                                lines[#lines + 1] = string.format(
                                    "%s Stars -> %s %s (1 Star = %s)",
                                    comma(need),
                                    comma(gain),
                                    labelTxt,
                                    rateStr(rate)
                                )
                            else
                                lines[#lines + 1] = string.format("1 Star = %s %s", rateStr(rate), labelTxt)
                            end
                        end
                    end
                    if #lines == 1 then
                        lines[2] = "No exchange rates available"
                    end
                    put("exchange", setExchangeText, table.concat(lines, "\n"))
                else
                    put("exchange", setExchangeText, "Closed · exchange opens after the event ends (phase Exchange).")
                end
            end

            local E0 = getEvent()
            if E0 then
                ensureSubscribed(E0)
            end

            local lastSync = 0
            S.eventRefresh = function(force)
                if not force and not gStatus.page.group.Visible and S.eventStartBalance and not S.eventDirty then
                    return
                end
                local now = os.clock()
                if not force and not S.eventDirty and (now - lastSync) < 0.7 then
                    return
                end
                S.eventDirty = false
                lastSync = now
                pcall(syncEvent, force)
            end

            local function clearTarget()
                S.eventTarget, S.eventTargetLabel, S.eventTargetDist, S.eventTargetKind = nil, nil, nil, nil
                S.eventTargetAttempts = 0
                S.eventTargetReachedAt = nil
                S.eventTargetRetried = false
            end

            loop(function()
                while alive() do
                    task.wait(0.25)
                    if not alive() then
                        break
                    end
                    if not S.eventAutoCollect then
                        clearTarget()
                        S.eventAutoStatus = "Off"
                    else
                        local tickNow = os.clock()
                        local lc = localChar()
                        local hh = (lc and lc.Humanoid) or humanoid()
                        local pause = nil
                        if not lc or not lc.PrimaryPart then
                            pause = "Waiting for round"
                            hh = nil
                        elseif not hh then
                            pause = "Character not ready"
                        elseif (tonumber(hh.Health) or 0) <= 0 then
                            pause = "Downed"
                        end
                        if not pause and lc and lc.DataRegistry then
                            local okSt, st = pcall(function()
                                return lc.DataRegistry:Get("State")
                            end)
                            if
                                okSt and (st == "Downed" or st == "Carried" or st == "Ragdolling" or st == "Stunned")
                            then
                                pause = "State: " .. tostring(st)
                            end
                            if not pause then
                                local okRag, rag = pcall(function()
                                    return lc.DataRegistry:Get("Ragdolling")
                                end)
                                if okRag and rag == true then
                                    pause = "Ragdolled"
                                end
                            end
                            if not pause then
                                local okD, downed = pcall(function()
                                    return lc.DataRegistry:Get("Downed")
                                end)
                                if okD and downed == true then
                                    pause = "Downed"
                                end
                            end
                        end
                        if not pause and macroActive() then
                            pause = "Movement macro active"
                        end
                        local origin = (not pause and lc and lc.PrimaryPart) and lc.PrimaryPart.Position or nil

                        if not pause and origin then
                            local now = tickNow
                            local nearName, nearDist = findNearBot(origin, dangerDist)
                            if nearName then
                                pause =
                                    string.format("Nextbot nearby: %s (%d studs)", nearName, math.floor(nearDist + 0.5))
                            else
                                for obj, exp in pairs(S.eventSkip) do
                                    if exp <= now then
                                        S.eventSkip[obj] = nil
                                    end
                                end
                                local colMap = collectableInfoMap()
                                local pick, pickPos, pickDist, pickLabel, pickKind = nil, nil, math.huge, nil, nil
                                local current = S.eventTarget
                                if current and current:IsDescendantOf(workspace) then
                                    local curInfo = colMap[current]
                                    if S.eventTargetKind ~= "Elf" and ((curInfo and curInfo.collected) or not isTicketActive(current)) then
                                        S.eventAutoStatus = "Collected " .. tostring(S.eventTargetLabel or "Star")
                                        S.eventSkip[current] = now + 5
                                        clearTarget()
                                    elseif S.eventTargetKind == "Elf" and S.eventElfTouched[current] then
                                        clearTarget()
                                    else
                                        local pos = partPos(current)
                                        if pos and not findNearBot(pos, dangerDist) then
                                            pick, pickPos, pickDist = current, pos, (pos - origin).Magnitude
                                            pickLabel, pickKind = S.eventTargetLabel, S.eventTargetKind
                                        end
                                    end
                                end
                                if not pick then
                                    local elf, elfPos = findElf(origin)
                                    if elf and elfPos then
                                        if findNearBot(elfPos, dangerDist) then
                                            S.eventSkip[elf] = now + 5
                                        else
                                            pick, pickPos, pickDist, pickLabel, pickKind =
                                                elf, elfPos, (elfPos - origin).Magnitude, "Elf", "Elf"
                                        end
                                    end
                                end
                                if not pause and not pick then
                                    local effects = workspace:FindFirstChild("Effects")
                                    local tickets = effects and effects:FindFirstChild("Tickets")
                                    if not tickets then
                                        pause = "Waiting for pickups"
                                    else
                                        local nearBotBlocked = false
                                        for _, m in ipairs(tickets:GetChildren()) do
                                            local info = colMap[m]
                                            local active = isTicketActive(m) and not (info and info.collected)
                                            local pos = active and partPos(m) or nil
                                            if pos then
                                                local boost = if info and type(info.subtype) == "string"
                                                    then info.boost
                                                    else (m:IsA("Model") and isBoostModel(m) or false)
                                                local allow = (not boost) or S.eventCollectBoosts
                                                local skipUntil = S.eventSkip[m]
                                                if allow and (not skipUntil or skipUntil <= now) then
                                                    local d = (pos - origin).Magnitude
                                                    if d < pickDist then
                                                        local botName = findNearBot(pos, dangerDist)
                                                        if botName then
                                                            S.eventSkip[m] = now + 5
                                                            nearBotBlocked = true
                                                        else
                                                            pick, pickPos, pickDist = m, pos, d
                                                            pickLabel = boost and "Boost" or "Star"
                                                            pickKind = boost and "Boost" or "Star"
                                                        end
                                                    end
                                                end
                                            end
                                        end
                                        if not pick and nearBotBlocked then
                                            pause = "Pickups near nextbot"
                                        end
                                    end
                                end

                                if not pause then
                                    if not pick then
                                        clearTarget()
                                        S.eventAutoStatus = "No eligible pickups nearby"
                                    else
                                        if pick ~= S.eventTarget then
                                            S.eventTarget = pick
                                            S.eventTargetKind = pickKind
                                            S.eventTargetLastTp = -math.huge
                                            S.eventTargetAttempts = 0
                                            S.eventTargetReachedAt = nil
                                            S.eventTargetRetried = false
                                        end
                                        S.eventTargetLabel = pickLabel
                                        S.eventTargetDist = pickDist
                                        local touchRange = tonumber(pick:GetAttribute("TouchRange")) or 6
                                        local reach = pickKind == "Elf" and math.max(2, touchRange - 1) or 10
                                        if pickDist <= reach then
                                            if pickKind == "Elf" then
                                                fireTouchReward(pick)
                                                S.eventElfTouched[pick] = true
                                                S.eventAutoStatus = "Touched Elf"
                                                S.eventSkip[pick] = now + 5
                                                clearTarget()
                                            else
                                                if not S.eventTargetReachedAt then
                                                    S.eventTargetReachedAt = now
                                                end
                                                local info = colMap[pick]
                                                if (info and info.collected) or not isTicketActive(pick) then
                                                    S.eventAutoStatus = "Collected " .. pickLabel
                                                    S.eventSkip[pick] = now + 5
                                                    clearTarget()
                                                elseif now - S.eventTargetReachedAt >= 2.0 then
                                                    S.eventSkip[pick] = now + 8
                                                    S.eventAutoStatus = "Skipping uncollected " .. pickLabel
                                                    clearTarget()
                                                else
                                                    if
                                                        info
                                                        and info.client
                                                        and not S.eventTargetRetried
                                                        and (now - S.eventTargetReachedAt) >= 0.2
                                                    then
                                                        S.eventTargetRetried = true
                                                        info.client.CollectTimeout = nil
                                                    end
                                                    S.eventAutoStatus = "Collecting " .. pickLabel
                                                end
                                            end
                                        elseif now - S.eventTargetLastTp >= 0.75 then
                                            S.eventTargetReachedAt = nil
                                            S.eventTargetRetried = false
                                            if pickDist > 4000 then
                                                S.eventSkip[pick] = now + 10
                                                S.eventAutoStatus = string.format(
                                                    "Skipping out-of-range %s (%d studs)",
                                                    pickLabel,
                                                    math.floor(pickDist + 0.5)
                                                )
                                                clearTarget()
                                            elseif S.eventTargetAttempts >= 4 then
                                                S.eventSkip[pick] = now + 10
                                                S.eventAutoStatus = "Skipping unreachable " .. pickLabel
                                                clearTarget()
                                            else
                                                S.eventTargetLastTp = now
                                                S.eventTargetAttempts += 1
                                                local okTp = safeTeleport(lc, pickPos, pickKind == "Elf" and 1 or 2)
                                                if okTp and pickKind == "Elf" then
                                                    task.wait(0.12)
                                                    if
                                                        alive()
                                                        and S.eventAutoCollect
                                                        and pick:IsDescendantOf(workspace)
                                                        and lc.PrimaryPart
                                                    then
                                                        local curPos = partPos(pick)
                                                        if curPos then
                                                            if (curPos - lc.PrimaryPart.Position).Magnitude > reach then
                                                                safeTeleport(lc, curPos, 1)
                                                                task.wait(0.08)
                                                            end
                                                            local finalPos = partPos(pick)
                                                            if
                                                                finalPos
                                                                and lc.PrimaryPart
                                                                and (finalPos - lc.PrimaryPart.Position).Magnitude
                                                                    <= touchRange
                                                            then
                                                                fireTouchReward(pick)
                                                                S.eventElfTouched[pick] = true
                                                                S.eventSkip[pick] = os.clock() + 5
                                                                S.eventAutoStatus = "Touched Elf"
                                                                clearTarget()
                                                            end
                                                        end
                                                    end
                                                elseif okTp then
                                                    S.eventTargetReachedAt = os.clock()
                                                    S.eventTargetRetried = false
                                                    S.eventAutoStatus = "Collecting " .. pickLabel
                                                end
                                                if S.eventTarget == pick and pickKind == "Elf" then
                                                    S.eventAutoStatus = okTp
                                                            and string.format(
                                                                "Checking %s · attempt %d/4",
                                                                pickLabel,
                                                                S.eventTargetAttempts
                                                            )
                                                        or string.format("Teleport failed for %s", pickLabel)
                                                elseif S.eventTarget == pick and not okTp then
                                                    S.eventAutoStatus = string.format("Teleport failed for %s", pickLabel)
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                        if pause then
                            clearTarget()
                            S.eventAutoStatus = "Paused: " .. pause
                        end
                    end
                end
            end)

            pcall(syncEvent)
        end

        initEvent(T.Event, {
            section = section,
            textLabel = textLabel,
            chk = chk,
            hbox = hbox,
            btnIn = btnIn,
            setTicked = setTicked,
        })
    end

    do
        gui:create_settings({
            version = "v2",
            description = "Emotes, Carry previews, Loadout, Cosmetics, Unlock-All, Visuals/ESP, Automation & Traversal Macros.",
            notes = "Cosmetics, unlock-all and local emotes never mutate server state.",
        })
    end

    local function refreshStatus()
        local lc = localChar()
        local rig = rigModel()
        local lo = loadout()
        local slots = 0
        if lo then
            for i = 1, 6 do
                if tonumber(lo["EmoteSlot_" .. tostring(i)]) then
                    slots = slots + 1
                end
            end
        end
        refreshEmotes(lo)
        local state = "-"
        if lc then
            local ok, v = pcall(function()
                return lc.DataRegistry:Get("State")
            end)
            if ok then
                state = tostring(v)
            end
        end
        local rag = "-"
        if rig then
            rag = isRagdolled() and "yes" or "no"
        end
        setStatus(
            string.format(
                "in round %s   rig %s   ragdoll %s   state %s",
                lc and "yes" or "no",
                rig and "yes" or "no",
                rag,
                state
            )
        )
        setStatus2(
            string.format(
                "playing %s   plays %d   slots %d/6   owned %d",
                S.currentName,
                S.playCount,
                slots,
                (function()
                    local n = 0
                    for _ in pairs(S.ownedSet or {}) do
                        n = n + 1
                    end
                    return n
                end)()
            )
        )
        if S.lastError ~= "" then
            setHint("last error: " .. S.lastError)
        else
            setHint(tostring(#(S.emoteList or {})) .. " emotes in registry")
        end
    end

    local function refreshAuto()
        setAutoStatus(
            string.format("idle emote %s   every %ds   last %s", S.autoIdle and "on" or "off", S.autoEvery, S.lastPlay)
        )
        setAutoCount(string.format("plays %d   errors %d", S.playCount, S.lastError ~= "" and 1 or 0))
        setRagStatus(
            string.format(
                "ragdoll now %s   auto clear %s",
                isRagdolled() and "yes" or "no",
                S.autoFixRag and "on" or "off"
            )
        )
    end

    local function refreshInv()
        local live = 0
        if Inventory then
            local ok, ids = pcall(function()
                return Inventory:OwnedIds()
            end)
            if ok and type(ids) == "table" then
                live = #ids
            end
        end
        local real = 0
        if S.unlockBase then
            real = #invBits(S.unlockBase)
        end
        setInvStatus2(
            S.unlockOn and "registry shown as owned - local only; Equip is still the server's call"
                or "real inventory - nothing spoofed"
        )
        local touched = 0
        local lo = loadout()
        if lo then
            for _, v in pairs(lo) do
                if v and v ~= 0 then
                    touched = touched + 1
                end
            end
        end
        invMetrics(S.unlockOn and real or live, S.unlockOn and math.max(0, live - real) or 0, touched)
        setEqStatus(
            string.format(
                "slots %d filled   %s",
                touched,
                S.equipTouched and "hub has written the buffer (local)" or "untouched"
            )
        )
        pcall(function()
            if invUnlockBtn then
                gui:select_inline(invUnlockBtn, S.unlockOn)
            end
        end)
    end

    local function refreshAll()
        pcall(refreshStatus)
        pcall(refreshAuto)
        if S.extrasRefresh then
            pcall(S.extrasRefresh)
        end
        pcall(carryRegSync)
        pcall(refreshCarry)
        pcall(refreshCos)
        pcall(refreshInv)
        if S.visRefresh then
            pcall(S.visRefresh)
        end
        if S.moveRefresh then
            pcall(S.moveRefresh)
        end
        if S.macroRefresh then
            pcall(S.macroRefresh)
        end
        if S.eventRefresh then
            pcall(S.eventRefresh)
        end
        if S.refreshTrackers then
            pcall(S.refreshTrackers)
        end
    end

    S.refreshAll = refreshAll
    S.refreshSoon = function()
        task.delay(0, function()
            if alive() then
                pcall(refreshAll)
            end
        end)
    end
end

buildUI()

ensureIndex()
refreshOwned()
pcall(cosIndex, S.cosKind)
if S.loadConfig then
    pcall(S.loadConfig, true)
end
pcall(function()
    S.refreshAll()
end)

S.teardown = function(fromUi)
    if S.dead then
        return
    end
    S.dead = true
    if S.avatar then
        pcall(S.avatar.unload)
    end
    pcall(function()
        S.allBodyMod.headless = false
        S.allBodyMod.korbloxRight = false
        S.allBodyMod.korbloxLeft = false
        if S.syncAllBodyMods then
            S.syncAllBodyMods()
        end
    end)
    pcall(function()
        S.multiUnusual = false
        table.clear(S.multiUnusualIds)
        S.hideOwnedUnusual = false
        S.unusualId = nil
        S.syncUnusual()
    end)
    pcall(function()
        if S.macroStop then
            S.macroStop("reload")
        end
    end)
    pcall(function()
        if S.moveStatsReset then
            S.moveStatsReset()
        end
    end)
    pcall(function()
        if S.visReset then
            S.visReset()
        end
    end)
    for _, unsub in ipairs(S.eventUnsubs or {}) do
        pcall(unsub)
    end
    S.eventUnsubs = {}
    S.eventSubscribed = false
    S.eventDirty = false
    S.eventTarget, S.eventTargetLabel, S.eventTargetDist, S.eventTargetKind = nil, nil, nil, nil
    S.eventElfTouched = setmetatable({}, { __mode = "k" })
    S.eventSkip = setmetatable({}, { __mode = "k" })
    S.eventBusy, S.eventBuyToken = nil, nil
    pcall(stopEmote)
    pcall(stopCarry)
    pcall(restoreCarrySlot)
    pcall(carryRegRestore)
    pcall(cosClearAll)

    pcall(equipRestore)
    pcall(skinRestore)
    pcall(function()
        for _, listener in pairs(S.nameHooks) do
            listener:Disconnect()
        end
        table.clear(S.nameHooks)
        S.tagText, S.nameLast = "", ""
        nameTextPatch()
    end)
    pcall(function()
        S.rowTag = nil
        rowTagPatch()
        nameTagApply()
    end)
    if S.unlockOn then
        pcall(invRestore)
    end
    if S.equipHook then
        pcall(function()
            local mt = getrawmetatable(game)
            setreadonly(mt, false)
            mt.__namecall = S.equipHook
            setreadonly(mt, true)
        end)
        S.equipHook = nil
    end
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    for _, t in ipairs(S.loops) do
        pcall(task.cancel, t)
    end
    S.loops = {}
    if not fromUi and gui and gui.unload then
        pcall(function()
            gui:unload()
        end)
    end
end
S.unload = S.teardown

loop(function()
    while alive() do
        task.wait(0.25)
        if alive() then
            pcall(pruneStalePose)
            pcall(poseStateWatch)
            pcall(S.refreshAll)
        end
    end
end)

loop(function()
    while alive() do
        if S.visAnyEsp and S.visAnyEsp() then
            if S.visStepEsp then
                pcall(S.visStepEsp)
            end
            task.wait(0.08)
        else
            if S.vis and S.vis.gui and S.visDropGui then
                pcall(S.visDropGui)
            end
            task.wait(0.25)
        end
    end
end)

conn(LP.Idled:Connect(function()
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
        task.wait(1)
        if alive() then
            if S.unlockOn then
                pcall(invWatch)
            end
            pcall(equipWatch)
            pcall(emoteRegSync)
            pcall(skinWatch)
            if S.avatar then
                pcall(S.avatar.refresh)
            end
            if
                S.allBodyMod
                and (S.allBodyMod.headless or S.allBodyMod.korbloxRight or S.allBodyMod.korbloxLeft)
                and S.syncAllBodyMods
            then
                pcall(S.syncAllBodyMods)
            end
            pcall(cosWatch)
            pcall(nameTextPatch)
            pcall(nameTagApply)
            pcall(rowTagPatch)
            if
                S.vis
                and (
                    S.vis.fullbright
                    or S.vis.noFog
                    or (S.vis.shader and S.vis.shader ~= "Default")
                    or (S.vis.shaderSky and S.vis.shaderSky ~= "Map Default")
                    or S.vis.shaderFuture
                    or S.vis.shaderDof
                )
                and S.visApplyLighting
            then
                pcall(S.visApplyLighting)
            end
            if S.vis and S.vis.fovEnabled and S.visApplyFov then
                pcall(S.visApplyFov)
            end
            if
                S.vis
                and (S.vis.charGlow or (S.vis.charCelMode and S.vis.charCelMode ~= "Off") or S.vis.charReflect)
                and S.visApplyCharFx
            then
                pcall(S.visApplyCharFx)
            end
            if S.vis and S.vis.cloudsEnabled and S.visApplyClouds then
                pcall(S.visApplyClouds)
            end
        end
    end
end)

loop(function()
    while alive() do
        task.wait(2)
        if alive() then
            local _, n = itemTable()
            if n > (S.regCount or 0) then
                S.regCount = n
                if n > 100 then
                    S.emoteList = nil
                    S.emoteById = nil
                    ensureIndex()
                    S.cosList = nil
                    S.pendingRender = true
                    S.cosPendingRender = true
                end
            end
        end
    end
end)

loop(function()
    while alive() do
        task.wait(0.5)
        if alive() and S.autoIdle then
            local lc = localChar()
            local rig = rigModel()
            local h = humanoid()
            if lc and rig and h then
                local okState, state = pcall(function()
                    return lc.DataRegistry:Get("State")
                end)
                local still = h.MoveDirection.Magnitude < 0.1
                local free = rig:GetAttribute("RagdollJointed") ~= true
                if
                    okState
                    and tostring(state) == "Idle"
                    and still
                    and free
                    and (os.clock() - S.lastAutoAt) >= S.autoEvery
                then
                    S.lastAutoAt = os.clock()
                    local list = filtered()
                    if #list > 0 then
                        local e = list[math.random(1, #list)]
                        playEmote(e.id, true)
                    end
                end
            end
        end
    end
end)

S.api = {
    writeSlot = writeSlot,
    equipWatch = equipWatch,
    equipRestore = equipRestore,
    unlockAll = invUnlockAll,
    unlockRestore = invRestore,
    skinSet = skinWrite,
    skinValue = skinValue,
    skinRestore = skinRestore,
    setSlot = setSlot,
    slotValue = slotValue,
    loadout = loadout,
    cosToggle = cosToggle,
    cosApply = cosApply,
    playEmote = playEmote,
    emoteStateWatch = poseStateWatch,
    poseStateWatch = poseStateWatch,
    pruneStalePose = pruneStalePose,
    stateCanEmote = stateCanEmote,
    playCarry = playCarry,
    stopCarry = stopCarry,
    carrySetSlot = setCarrySlot,
    carryRestoreSlot = restoreCarrySlot,
    carryMirror = carryRegSync,
    carryMirrorRestore = carryRegRestore,
    carryList = function()
        return carryItems()
    end,
    moveRefresh = function()
        return S.moveRefresh(true)
    end,
    visRefresh = function()
        return S.visRefresh(true)
    end,
    visReset = function()
        return S.visReset()
    end,
    setShader = function(name)
        if S.visSetShader then
            return S.visSetShader(name)
        end
        return false, "unavailable"
    end,
    visState = S.vis,
    triggerEDash = function()
        if S.triggerEDash then
            return S.triggerEDash()
        end
        return false, "unavailable"
    end,
    moveStatsReset = function()
        if S.moveStatsReset then
            return S.moveStatsReset()
        end
    end,
    saveConfig = function()
        if S.saveConfig then
            return S.saveConfig()
        end
        return false, "unavailable"
    end,
    loadConfig = function()
        if S.loadConfig then
            return S.loadConfig(false)
        end
        return false, "unavailable"
    end,
    claimDaily = function()
        if S.claimDaily then
            return S.claimDaily()
        end
        return false, "unavailable"
    end,
    redeemCode = function(c)
        if S.redeemCode then
            return S.redeemCode(c)
        end
        return false, "unavailable"
    end,
    reviveNearest = function(d)
        if S.reviveNearest then
            return S.reviveNearest(d)
        end
        return false, "unavailable"
    end,
    carryNearest = function(d)
        if S.carryNearest then
            return S.carryNearest(d)
        end
        return false, "unavailable"
    end,
}

say("hub ready (" .. tostring(#(S.emoteList or {})) .. " emotes, generation " .. tostring(myGen) .. ")")
return { version = "evade-v2", unload = S.teardown }
