-- NSMW · Evade
local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting         = game:GetService("Lighting")

local LP = Players.LocalPlayer
if not LP then
    local deadline = os.clock() + 30
    while not LP and os.clock() < deadline do
        task.wait(0.2)
        LP = Players.LocalPlayer
    end
end
if not LP then return "NSMW EVADE: no LocalPlayer" end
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
local MYGEN = S.gen

local function say(msg, kind)
    local prefix = kind == "warn" and "[evade:warn] " or "[evade] "
    print(prefix .. tostring(msg))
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
    return not S.dead and S.gen == MYGEN
end

local function need(path)
    local ok, m = pcall(function() return require(path) end)
    if ok and m ~= nil then return m end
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
        if n >= 1000 then break end
        if n == last then
            same = same + 1
            if same >= 8 and n > 0 then break end
        else
            last, same = n, 0
        end
        task.wait(0.5)
    end
end

local CharacterService = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Asset"):WaitForChild("CharacterService"))
local EmoteService     = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("EmoteService"))
local ClientItemService = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("ClientItemService"))

local CarryService     = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Items"):WaitForChild("CarryService"))
local Registry         = need(ReplicatedStorage:WaitForChild("Items"):WaitForChild("Registry"))
local Inventory        = need(ReplicatedStorage:WaitForChild("Client"):WaitForChild("Services"):WaitForChild("UserData"):WaitForChild("Inventory"))
local EquipRemote      = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("Equip")
local SetSkinRemote    = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("SetSkin")
local CharacterTaskRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Character"):WaitForChild("CharacterTask")

local AddCosmetics     = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Asset"):WaitForChild("RigService"):WaitForChild("AddCosmetics"))
local RootAuras        = (function()
    local it = ReplicatedStorage:FindFirstChild("Items")
    local ra = it and it:FindFirstChild("RootAuras")
    return ra and need(ra) or nil
end)()
local ItemContent      = (function()
    local it = ReplicatedStorage:FindFirstChild("Items")
    local ct = it and it:FindFirstChild("Content")
    return ct and need(ct) or nil
end)()
local CameraService    = (function()
    local sv = ReplicatedStorage:FindFirstChild("Services")
    local cl = sv and sv:FindFirstChild("Client")
    local cm = cl and cl:FindFirstChild("CameraService")
    return cm and need(cm) or nil
end)()

S.search      = ""
S.ownedOnly   = false
S.page        = 1
S.pageSize    = 48
S.assignSlot  = 0
S.autoIdle    = false
S.autoEvery   = 25
S.autoFixRag  = true
S.current     = nil
S.currentId   = 0
S.currentName = "-"
S.lastPlay    = "-"
S.lastError   = ""
S.playCount   = 0
S.slotCount   = 0
S.pendingRender = true
S.lastAutoAt  = 0

S.refreshAll = nil
S.refreshSoon = nil
S.resetLayout = nil
S.macroChk = nil
S.muting = false
S.equipHook = nil
S.skinOrig = {}
S.skinWant = {}

S.emoteList   = nil
S.emoteById   = nil
S.ownedSet    = nil
S.regCount    = 0
S.itemCache   = nil
S.itemCount   = 0

S.unlockOn    = false
S.unlockBase  = nil
S.unlockBuf   = nil
S.unlockCount = 0
S.unlockRegCount = 0

S.equipBase   = nil
S.equipTouched = false
S.equipWant   = {}
S.equipOrig   = {}
S.cosSetSlot  = true
S.cosWant     = {}

S.cosPage     = 1
S.cosPageSize = 48
S.cosSearch   = ""
S.cosOwnedOnly = false
S.tagText     = ""
S.rowTag      = nil
S.nameLast    = ""
S.nameHooks   = {}
S.cosKind     = "Cosmetics"
S.cosList     = nil
S.cosById     = nil
S.cosWorn     = {}
S.cosWornOrder = {}
S.cosLast     = "-"
S.cosError    = ""
S.cosPendingRender = true

S.carryPage       = 1
S.carryPageSize   = 48
S.carrySearch     = ""
S.carryPendingRender = true
S.carryList       = nil
S.carryById       = nil
S.carryCurrent    = nil
S.carryCurrentId  = 0
S.carryCurrentName = "-"
S.carryMode       = "carry"
S.carryPartner    = false
S.carryLast       = "-"
S.carryError      = ""
S.carrySlotWrote  = nil
S.carryRegOn      = true
S.carryRegOrig    = nil
S.carryRegId      = nil
S.stopEmoteOnState = true

local function localChar()
    if not CharacterService then return nil end
    local ok, lc = pcall(function() return CharacterService:GetLocalCharacter() end)
    if ok and type(lc) == "table" and lc.DataRegistry then return lc end
    return nil
end

local function rigModel()
    local rigs = workspace:FindFirstChild("Rigs")
    if not rigs then return nil end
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
            if d:GetAttribute("Tag") ~= nil then return d end
            if not fallback then fallback = d end
        end
    end
    return fallback
end

local function humanoid()
    local rig = rigModel()
    if not rig then return nil end
    return rig:FindFirstChildOfClass("Humanoid")
end

local function animator()
    local h = humanoid()
    if not h then return nil end
    return h:FindFirstChildOfClass("Animator")
end

local function isRagdolled()
    local rig = rigModel()
    if not rig then return false end
    return rig:GetAttribute("RagdollJointed") == true
end

local StateInfo = need(ReplicatedStorage:WaitForChild("Objects"):WaitForChild("Game"):WaitForChild("Character"):WaitForChild("Shared"):WaitForChild("StateInfo"))

local NO_EMOTE_STATES = {
    Downed = true,
    Ragdolling = true,
    Carried = true,
    Stunned = true,
}

local function stateCanEmote(lc)
    if not StateInfo or not lc or type(lc.DataRegistry) ~= "table" then return nil end
    local ok, state = pcall(function() return lc.DataRegistry:Get("State") end)
    if not ok or type(state) ~= "string" then return nil end
    local okInfo, info = pcall(function() return StateInfo:GetState(state) end)
    if not okInfo or type(info) ~= "table" then return nil end
    if info.CanEmote == false or NO_EMOTE_STATES[state] then
        return false, state
    end
    return true, state
end

local function clearRagdoll()
    local rig = rigModel()
    local h = humanoid()
    if not rig or not h then return false, "no rig" end
    if rig:GetAttribute("RagdollJointed") ~= true then return true, "already free" end
    pcall(function() rig:SetAttribute("RagdollJointed", false) end)
    pcall(function() h:ChangeState(Enum.HumanoidStateType.Running) end)
    return true, "cleared"
end

local function itemTable()
    if S.itemCache then return S.itemCache, S.itemCount end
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
                        if p:IsA("Folder") then table.insert(cats, 1, p.Name) end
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
        local ok, all = pcall(function() return Registry:GetAll() end)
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
            if got then itemDirty() end
        end)
    end
    if items then
        conn(items.DescendantAdded:Connect(function(d)
            if d:IsA("ModuleScript") and d:GetAttribute("ID") then itemDirty() end
        end))
        conn(items.DescendantRemoving:Connect(function(d)
            if d:IsA("ModuleScript") and d:GetAttribute("ID") then itemDirty() end
        end))
    end
end

local function hasCategory(entry, name)
    local cats = type(entry) == "table" and entry.Categories or nil
    if type(cats) ~= "table" then return false end
    for _, c in pairs(cats) do
        if tostring(c) == name then return true end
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
        if an == bn then return a.id < b.id end
        return an < bn
    end)
    return list, byId
end

local function ensureIndex()
    if S.emoteList and S.emoteById then return S.emoteList, S.emoteById end
    local list, byId = buildIndex()
    S.emoteList = list
    S.emoteById = byId
    return list, byId
end

local function refreshOwned()
    local set = {}
    if Inventory then
        local ok, ids = pcall(function() return Inventory:OwnedIds() end)
        if ok and type(ids) == "table" then
            for _, id in ipairs(ids) do
                local n = tonumber(id)
                if n then set[n] = true end
            end
        end
    end
    S.ownedSet = set
    return set
end

local function isOwned(id)
    if not S.ownedSet then refreshOwned() end
    return S.ownedSet[id] == true
end

local function invStore()
    if not Inventory or type(Inventory.Owns) ~= "function" then return nil end
    local ok, up = pcall(function() return debug.getupvalue(Inventory.Owns, 2) end)
    if not ok or type(up) ~= "table" then return nil end
    local fs = up._fieldStore
    if type(fs) ~= "table" then return nil end
    return fs
end

local function invBits(buf)
    local ids = {}
    if typeof(buf) ~= "buffer" then return ids end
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
    if not fs then return false, "inventory store not ready" end
    local old = fs._cache["OwnedBits"]
    local n = math.max(size or 0, typeof(old) == "buffer" and buffer.len(old) or 0)
    for _, id in ipairs(ids) do
        local b = math.floor(id / 8) + 1
        if b > n then n = b end
    end
    if n == 0 then return false, "owned list not loaded" end
    local buf = buffer.create(n)
    for _, id in ipairs(ids) do
        local b = math.floor(id / 8)
        buffer.writeu8(buf, b, bit32.bor(buffer.readu8(buf, b), bit32.lshift(1, id % 8)))
    end
    fs._cache["OwnedBits"] = buf
    fs._received["OwnedBits"] = true
    pcall(function() fs:_FireListeners("OwnedBits", buf, old, nil) end)
    S.unlockBuf = buf
    refreshOwned()
    return true, buf
end

local function invSnapshot()
    local fs = invStore()
    if not fs then return nil end
    local cur = fs._cache["OwnedBits"]
    if typeof(cur) ~= "buffer" then return nil end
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
    if not id or id < 0 then return false end
    local base = S.unlockBase
    if S.unlockOn and base and typeof(base) == "buffer" then
        local b = math.floor(id / 8)
        if b >= buffer.len(base) then return false end
        local byte = buffer.readu8(base, b)
        return bit32.band(byte, bit32.lshift(1, id % 8)) ~= 0
    end
    return isOwned(id)
end

local function invFullList()
    local ids = invBits(S.unlockBase)
    local seen = {}
    for _, id in ipairs(ids) do seen[id] = true end
    for _, id in ipairs(invRegistryIds()) do
        if not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    return ids
end

local function invUnlockAll()
    if S.unlockOn then return true, "already unlocked", S.unlockCount end
    local base = invSnapshot()
    if not base then return false, "owned list not loaded - join a round first" end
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
    if not S.unlockBase then return false, "nothing to restore" end
    local ids = invBits(S.unlockBase)
    local ok, why = invWrite(ids, buffer.len(S.unlockBase))
    if not ok then return false, why end
    S.unlockOn = false
    S.unlockBuf = nil
    S.unlockBase = nil
    S.unlockCount = 0
    return true, string.format("restored %d real ids", #ids), #ids
end

local function invWatch()
    if not S.unlockOn then return end
    local fs = invStore()
    if not fs then return end
    local regIds = invRegistryIds()
    local cur = fs._cache["OwnedBits"]
    if cur == S.unlockBuf and #regIds <= (S.unlockRegCount or 0) then return end
    if not S.unlockBase then return end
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
    if e then EquippedCodec = need(e) end
end

local LoadoutCfg = need(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Player"):WaitForChild("Loadout"))

local function equipBuf()
    local fs = invStore()
    if not fs then return nil end
    local buf = fs._cache["Equipped"]
    if typeof(buf) ~= "buffer" then return nil end
    if buffer.len(buf) % 3 ~= 0 then return nil end
    return buf
end

local function slotNum(slotKey)
    local ids = LoadoutCfg and LoadoutCfg.Ids
    return ids and tonumber(ids[slotKey]) or nil
end

local function slotValue(slotKey)
    local buf = equipBuf()
    local n = slotNum(slotKey)
    if not buf or not n or not EquippedCodec then return nil end
    local ok, v = pcall(function() return EquippedCodec.Get(buf, n) end)
    if ok then return tonumber(v) end
    return nil
end

local function equipSnapshot()
    if S.equipBase then return S.equipBase end
    if next(S.equipWant) ~= nil then return nil end
    local buf = equipBuf()
    if not buf then return nil end
    local copy = buffer.create(buffer.len(buf))
    buffer.copy(copy, 0, buf, 0, buffer.len(buf))
    S.equipBase = copy
    return copy
end

local function writeSlotRaw(slotKey, id)
    local fs = invStore()
    local n = slotNum(slotKey)
    if not fs or not n or not EquippedCodec then return false, "loadout not ready" end
    local old = equipBuf()
    if not old then return false, "loadout not loaded" end
    if not S.equipBase then equipSnapshot() end
    local ok, new = pcall(function() return EquippedCodec.With(old, n, id) end)
    if not ok then return false, "write failed" end

    if new == nil then new = buffer.create(0) end
    if typeof(new) ~= "buffer" then return false, "write failed" end
    fs._cache["Equipped"] = new
    fs._received["Equipped"] = true
    S.equipTouched = true
    pcall(function() fs:_FireListeners("Equipped", new, old, nil) end)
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
        if EmoteService and slotKey:find("EmoteSlot_", 1, true) == 1 and emoteRegSync then
            emoteRegSync()
        end
    end
    return ok, why
end

local function restoreSlot(slotKey)
    local orig = S.equipOrig[slotKey]
    if orig == nil then return false end
    return writeSlot(slotKey, (orig ~= false) and orig or nil)
end

local function equipWatch()
    if next(S.equipWant) == nil then return end
    for key, id in pairs(S.equipWant) do
        if slotValue(key) ~= id then writeSlotRaw(key, id) end
    end
end

local function equipRestore()
    local fs = invStore()
    if not fs then return false, "loadout not ready" end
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
    if not copy then return false, "restore failed" end
    fs._cache["Equipped"] = copy
    fs._received["Equipped"] = true
    pcall(function() fs:_FireListeners("Equipped", copy, old, nil) end)
    S.equipBase = nil
    S.equipTouched = false
    S.equipWant = {}
    S.equipOrig = {}
    if emoteRegSync then pcall(emoteRegSync) end
    return true, "slots restored to the server copy"
end

function emoteRegSync()
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then return end
    local okCur, cur = pcall(function() return lc.DataRegistry:Get("Emotes") end)
    if not okCur or type(cur) ~= "table" then return end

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
    if same then return end
    pcall(function() lc.DataRegistry:Set("Emotes", new) end)
end

function carryRegSync()
    if not S.carryRegOn then return false end
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then return false end

    local id = slotValue("CarryAnimationSlot")
    if not id or id == 0 then return false end

    local okEntry, entry = pcall(function() return itemTable()[id] end)
    if not okEntry or type(entry) ~= "table" or not hasCategory(entry, "CarryAnimations") then
        return false
    end

    local okCur, cur = pcall(function() return lc.DataRegistry:Get("CarryItem") end)
    if not okCur then return false end
    if S.carryRegOrig == nil then S.carryRegOrig = tonumber(cur) or false end
    if tonumber(cur) == id then
        S.carryRegId = id
        return false
    end

    pcall(function() lc.DataRegistry:Set("CarryItem", id) end)
    S.carryRegId = id
    return true
end

function carryRegRestore()
    local orig = S.carryRegOrig
    S.carryRegOrig = nil
    S.carryRegId = nil
    if orig == nil or orig == false then return false, "nothing to restore" end
    local lc = localChar()
    if not lc or type(lc.DataRegistry) ~= "table" then return false, "no character" end
    pcall(function() lc.DataRegistry:Set("CarryItem", orig) end)
    return true, "character carry restored"
end

local SKIN_ATTR = 3

local function attrsTable()
    local fs = invStore()
    if not fs then return nil end
    local ok, t = pcall(function() return fs:Get("Attributes") end)
    if ok and type(t) == "table" then return t end
    return nil
end

local function skinValue(itemId)
    local t = attrsTable()
    local a = t and t[tonumber(itemId) or itemId]
    local v = type(a) == "table" and a[SKIN_ATTR] or nil
    return type(v) == "number" and v or nil
end

local function skinWrite(itemId, skinId)
    local fs = invStore()
    local t = attrsTable()
    itemId = tonumber(itemId)
    if not fs or not t or not itemId then return false, "attributes not ready" end
    skinId = skinId and tonumber(skinId) or nil
    if S.skinOrig[itemId] == nil then S.skinOrig[itemId] = skinValue(itemId) or false end

    local new = {}
    for k, v in pairs(t) do new[k] = v end
    local attr = {}
    local cur = t[itemId]
    if type(cur) == "table" then
        for k, v in pairs(cur) do attr[k] = v end
    end
    attr[SKIN_ATTR] = skinId
    new[itemId] = (next(attr) ~= nil) and attr or nil

    fs._cache["Attributes"] = new
    fs._received["Attributes"] = true
    pcall(function() fs:_FireListeners("Attributes", new, t, { [itemId] = true }) end)

    local orig = S.skinOrig[itemId]
    if (orig == false and skinId == nil) or (orig ~= false and orig == skinId) then
        S.skinWant[itemId] = nil
    else
        S.skinWant[itemId] = skinId
    end
    return true
end

local function skinWatch()
    if next(S.skinWant) == nil then return end
    for itemId, skinId in pairs(S.skinWant) do
        if skinValue(itemId) ~= skinId then skinWrite(itemId, skinId) end
    end
end

local function skinRestore()
    local n = 0
    for itemId, orig in pairs(S.skinOrig) do
        if skinWrite(itemId, (orig ~= false) and orig or nil) then n = n + 1 end
    end
    S.skinOrig, S.skinWant = {}, {}
    return n
end

local function loadout()
    local buf = equipBuf()
    if not buf or not EquippedCodec then return nil end
    local ok, dec = pcall(function() return EquippedCodec.Decode(buf) end)
    if not ok or type(dec) ~= "table" then return nil end
    local out = {}
    local keys = LoadoutCfg and LoadoutCfg.Keys
    for num, id in pairs(dec) do
        local key = keys and keys[num]
        if key then out[key] = id end
    end
    return out
end

local function slotId(slotIndex)
    return slotValue("EmoteSlot_" .. tostring(slotIndex))
end

local function equippedSlots()
    local out = {}
    local lo = loadout()
    if not lo then return out end
    for i = 1, 12 do
        local id = tonumber(lo["EmoteSlot_" .. tostring(i)])
        if id then out[id] = i end
    end
    return out
end

local function vacateOtherSlot(id, keepSlot)
    local where = equippedSlots()[id]
    if not where or where == keepSlot then return nil end
    if realOwned(id) then
        pcall(function() EquipRemote:FireServer("EmoteSlot_" .. tostring(where), nil) end)
        for _ = 1, 12 do
            task.wait(0.25)
            if slotId(where) ~= id then break end
        end
    else
        writeSlot("EmoteSlot_" .. tostring(where), nil)
    end
    return where
end

local function setSlot(slotIndex, id)
    if not Inventory then return false, "inventory module missing" end
    if slotIndex < 1 or slotIndex > 12 then return false, "slot out of range" end
    local key = "EmoteSlot_" .. tostring(slotIndex)
    if id == nil then
        local before = slotId(slotIndex)
        if not before then return true, "already empty" end
        if realOwned(before) and EquipRemote then
            pcall(function() EquipRemote:FireServer(key, nil) end)
            for _ = 1, 16 do
                task.wait(0.25)
                if slotId(slotIndex) == nil then return true, "cleared" end
            end
        end
        if writeSlot(key, nil) then return true, "cleared (local)" end
        return false, "could not clear slot " .. tostring(slotIndex)
    end
    id = tonumber(id)
    if not id then return false, "bad id" end
    local before = slotId(slotIndex)
    if before == id then return true, "already there" end
    local vacated = vacateOtherSlot(id, slotIndex)
    if realOwned(id) and EquipRemote then
        pcall(function() EquipRemote:FireServer(key, id) end)
        for _ = 1, 20 do
            task.wait(0.25)
            if slotId(slotIndex) == id then
                local note = "slot " .. tostring(slotIndex) .. " set"
                if vacated then note = note .. " (slot " .. tostring(vacated) .. " cleared)" end
                return true, note
            end
        end

    end
    if writeSlot(key, id) then
        local note = "slot " .. tostring(slotIndex) .. " set (local)"
        if vacated then note = note .. ", slot " .. tostring(vacated) .. " cleared" end
        return true, note
    end
    return false, "server rejected the equip"
end

local playEmote, stopEmote

local function installEquipIntercept()
    if S.equipHook or not EquipRemote then return end
    if type(getrawmetatable) ~= "function" or type(newcclosure) ~= "function"
        or type(getnamecallmethod) ~= "function" then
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
                            if S.current or S.currentAuraCleanup then pcall(stopEmote) end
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

installEquipIntercept()

local COS_KINDS = {
    { key = "Cosmetics",   label = "Cosmetics"   },
    { key = "Unusual",     label = "Unusual"     },
    { key = "UnusualNew",  label = "Unusual New" },
    { key = "UnusualNew2", label = "Unusual New 2" },
    { key = "Boomboxes",   label = "Boombox"     },
    { key = "Nametags",    label = "Nametags"    },
}

local COS_KIND_ORDER = {
    "UnusualNew2", "UnusualNew", "Unusual", "Nametags", "Boomboxes", "Cosmetics",
}

local cosKindOf, cosTagApply, rowTagPatch, nameTagApply, nameTextPatch

function cosKindOf(id)
    local entry = itemTable()[tonumber(id) or id]
    if entry then
        for _, key in ipairs(COS_KIND_ORDER) do
            if hasCategory(entry, key) then return key end
        end
    end
    return S.cosKind
end

local function cosIndex(kind)
    if S.cosList and S.cosKind == kind then return S.cosList end
    local list, byId = {}, {}
    for id, entry in pairs(itemTable()) do
        if hasCategory(entry, kind) then
            local name = tostring(entry.Name or id)
            if ClientItemService then
                local ok2, item = pcall(function() return ClientItemService:GetItemFromID(id) end)
                if ok2 and item then
                    local ok3, nm = pcall(function() return item.Name end)
                    if ok3 and type(nm) == "string" and nm ~= "" then name = nm end
                end
            end
            list[#list + 1] = { id = id, name = name }
            byId[id] = list[#list]
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    S.cosList = list
    S.cosById = byId
    S.cosKind = kind
    return list
end

local function cosPrune()
    for id, list in pairs(S.cosWorn) do
        local alive = 0
        for _, d in ipairs(list) do
            if d and d.Parent then alive = alive + 1 end
        end
        if alive == 0 then
            S.cosWorn[id] = nil
            for i = #S.cosWornOrder, 1, -1 do
                if S.cosWornOrder[i] == id then table.remove(S.cosWornOrder, i) end
            end
        end
    end
end

local function cosWornCount()
    cosPrune()
    local n = 0
    for _ in pairs(S.cosWorn) do n = n + 1 end
    return n
end

local function cosWornNames()
    cosPrune()
    local out = {}
    local byId = S.cosById or {}
    local all = itemTable()
    for _, id in ipairs(S.cosWornOrder) do
        local entry = byId[id]
        local fall = all and all[id]
        out[#out + 1] = (type(entry) == "table" and entry.name)
            or (type(fall) == "table" and fall.Name)
            or tostring(id)
    end
    return out
end

local function cosRemove(id)
    S.cosWant[id] = nil
    local list = S.cosWorn[id]
    if not list then return 0 end
    local n = 0
    for _, d in ipairs(list) do
        if d and d.Parent then
            pcall(function() d:Destroy() end)
            n = n + 1
        end
    end
    S.cosWorn[id] = nil
    for i = #S.cosWornOrder, 1, -1 do
        if S.cosWornOrder[i] == id then table.remove(S.cosWornOrder, i) end
    end
    if S.rowTag == id then
        S.rowTag = nil
        if rowTagPatch then pcall(rowTagPatch) end
    end
    return n
end

local function cosClearAll()
    local n = 0
    local ids = {}
    for _, id in ipairs(S.cosWornOrder) do ids[#ids + 1] = id end
    for id in pairs(S.cosWorn) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        n = n + cosRemove(id)
    end
    S.cosWorn = {}
    S.cosWornOrder = {}
    S.cosWant = {}
    S.rowTag = nil
    if rowTagPatch then pcall(rowTagPatch) end
    return n
end

local realWarn = nil
local realEnv = nil
do
    local ok, env = pcall(getrenv)
    if ok and type(env) == "table" then
        realEnv = env
        local ok2, w = pcall(function() return env.warn end)
        if ok2 and type(w) == "function" then realWarn = w end
    end
end

local function addCosmeticQuiet(rig, ids)
    if not realWarn or not realEnv then
        return pcall(function() AddCosmetics(rig, ids) end)
    end
    local swapped = pcall(function() realEnv.warn = function() end end)
    local ok, err = pcall(function() AddCosmetics(rig, ids) end)
    if swapped then
        pcall(function() realEnv.warn = realWarn end)
    end
    return ok, err
end

local function cosRig()
    local rig = rigModel()
    if rig then return rig end
    local cache = workspace:FindFirstChild("PlayerCache")
    local mine = cache and cache:FindFirstChild(LP.Name)
    local r6 = mine and mine:FindFirstChild("R6")
    if r6 and r6:IsA("Model") then return r6 end
    local ch = LP.Character
    if ch and ch:IsA("Model") then return ch end
    return nil
end

local function cosApply(id)
    local rig = cosRig()
    if not rig then return nil, "no rig (join a round first)" end
    if cosKindOf(id) == "Nametags" then return cosTagApply(rig, id) end

    local before = {}
    for _, d in ipairs(rig:GetDescendants()) do before[d] = true end

    local ok, err = addCosmeticQuiet(rig, { id })
    if not ok then return nil, tostring(err) end

    local created = {}
    for _, d in ipairs(rig:GetDescendants()) do
        if not before[d] then created[#created + 1] = d end
    end
    if #created == 0 then return nil, "no model for this rig type" end

    table.sort(created, function(a, b)
        return #a:GetFullName() > #b:GetFullName()
    end)
    return created
end

local COS_SLOT = {
    Cosmetics    = "CosmeticSlot_1",
    Unusual      = "UnusualSlot",
    UnusualNew   = "UnusualSlot",
    UnusualNew2  = "UnusualSlot",
    Boomboxes    = "BoomboxSlot",
    Nametags     = "NametagSlot",
}

function cosTagApply(rig, id)
    local head = rig:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return nil, "rig has no head" end
    local okR, entry = pcall(function() return Registry.TryGetById(id) end)
    local mod = okR and type(entry) == "table" and entry.Module or nil
    if typeof(mod) ~= "Instance" then return nil, "no module for this nametag" end
    local src = mod:FindFirstChild("Nametag")
    if not src or not src:IsA("TextLabel") then return nil, "no nametag label" end

    local bb = Instance.new("BillboardGui")
    bb.Name = "NSMW_Nametag"
    bb.Adornee = head
    bb.Size = UDim2.fromOffset(220, 60)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = 300

    local label = src:Clone()
    label.Name = "Nametag"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Text = (S.tagText ~= "" and S.tagText or LP.DisplayName)
    label.Parent = bb
    bb.Parent = head
    S.rowTag = id
    if rowTagPatch then pcall(rowTagPatch) end
    return { bb }
end

function nameTagApply()
    local rig = cosRig()
    if not rig then return end
    local head = rig:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return end

    local existing = head:FindFirstChild("NSMW_Nametag")
    if S.tagText == "" then

        if existing and not S.rowTag then pcall(function() existing:Destroy() end) end
        return
    end
    if existing then
        local l = existing:FindFirstChild("Nametag")
        if l and l:IsA("TextLabel") and l.Text ~= S.tagText then l.Text = S.tagText end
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
                local l = d:FindFirstChild("Nametag")
                if l and l:IsA("TextLabel") then l.Text = text end
            end
        end
    end
    nameTextPatch()
    if nameTagApply then pcall(nameTagApply) end
    if rowTagPatch then pcall(rowTagPatch) end
end

function nameTextPatch()
    local real = LP.DisplayName
    local want = (S.tagText ~= "" and S.tagText or real)
    local prev = S.nameLast or ""

    local function swap(lbl, force)
        if want == real then
            if lbl.Text ~= real then lbl.Text = real end
            return
        end
        if force or lbl.Text == real or lbl.Text == prev then
            if lbl.Text ~= want then lbl.Text = want end
        end
    end

    local function watch(lbl, force)
        swap(lbl, force)
        if want == real or S.nameHooks[lbl] then return end
        S.nameHooks[lbl] = true
        local busy = false
        local conn = lbl:GetPropertyChangedSignal("Text"):Connect(function()
            if busy or S.dead then return end

            local target = (S.tagText ~= "" and S.tagText or LP.DisplayName)
            if lbl.Text == target then return end
            busy = true
            lbl.Text = target
            busy = false
        end)
        table.insert(S.conns, conn)
    end

    local pg = LP.PlayerGui
    local shared = pg and pg:FindFirstChild("Shared")
    local popups = shared and shared:FindFirstChild("Popups")
    local lb = popups and popups:FindFirstChild("Leaderboard")
    if lb then
        for _, d in ipairs(lb:GetDescendants()) do

            if d:IsA("TextLabel") and d.Name == "PlayerName" then
                local row = d.Parent
                if row and row.Name == LP.Name then watch(d, true) end
            end
        end
    end

    local inv = pg and pg:FindFirstChild("InventoryPage")
    local board = inv and inv:FindFirstChild("Board")
    local slot = board and board:FindFirstChild("NametagSlot")
    local view = slot and slot:FindFirstChild("Viewport")
    if view then
        for _, d in ipairs(view:GetDescendants()) do
            if d:IsA("TextLabel") then watch(d) end
        end
    end

    local rig = cosRig()
    if rig then
        for _, d in ipairs(rig:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name == "Nametag" then watch(d) end
        end
    end

    for lbl in pairs(S.nameHooks) do
        if typeof(lbl) ~= "Instance" or not lbl.Parent then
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
    if not lb then return end

    local row
    for _, d in ipairs(lb:GetDescendants()) do
        if d:IsA("Frame") and d.Name == LP.Name then row = d; break end
    end
    if not row then return end

    local playerName = row:FindFirstChild("PlayerName")
    local host = row:FindFirstChild("Frame")

    local want = S.rowTag
    if host then
        for _, d in ipairs(host:GetChildren()) do
            if d:IsA("GuiObject") and d.Name ~= "NSMW_RowTag" then
                local show = (want == nil)
                if d.Visible ~= show then d.Visible = show end
            end
        end
    end

    local mine = row:FindFirstChild("NSMW_RowTag")
    if not want then
        if mine then pcall(function() mine:Destroy() end) end
        if playerName and not playerName.Visible then playerName.Visible = true end
        return
    end

    local txt = (S.tagText ~= "" and S.tagText or LP.DisplayName)
    if mine and mine:GetAttribute("ItemId") ~= want then
        pcall(function() mine:Destroy() end)
        mine = nil
    end
    if not mine then
        local okR, entry = pcall(function() return Registry.TryGetById(want) end)
        local mod = okR and type(entry) == "table" and entry.Module or nil
        local src = typeof(mod) == "Instance" and mod:FindFirstChild("Nametag") or nil
        if not (src and src:IsA("TextLabel")) then return end
        mine = src:Clone()
        mine.Name = "NSMW_RowTag"
        mine:SetAttribute("ItemId", want)
        mine.ZIndex = 5
        mine.Parent = row
    end

    local h = playerName and playerName.AbsoluteSize.Y or 0
    if h <= 0 then h = 14 end
    local w = h * 4
    local okT, size = pcall(function()
        local svc = game:GetService("TextService") :: any
        return svc:GetTextSize(txt, math.floor(h), mine.Font, Vector2.new(1000, 100))
    end)
    if okT and typeof(size) == "Vector2" then w = math.max(size.X + 4, h) end
    mine.AnchorPoint = Vector2.new(0, 0.5)
    mine.Position = playerName and playerName.Position or UDim2.new(0.02, 0, 0.5, 0)
    mine.Size = UDim2.fromOffset(math.ceil(w), math.ceil(h))
    if mine.Text ~= txt then mine.Text = txt end
    if playerName and playerName.Visible then playerName.Visible = false end
end

local function cosToggle(id)
    id = tonumber(id)
    if not id then return false, "bad id" end
    if not AddCosmetics then return false, "AddCosmetics module missing" end

    local slotKey = COS_SLOT[cosKindOf(id)]

    if S.cosWorn[id] then
        cosRemove(id)
        if slotKey and slotValue(slotKey) == id then restoreSlot(slotKey) end
        return true, "removed"
    end

    local created, err = cosApply(id)
    if not created then return false, tostring(err) end

    S.cosWorn[id] = created
    S.cosWornOrder[#S.cosWornOrder + 1] = id
    S.cosWant[id] = true

    local note = "worn (" .. tostring(#created) .. " parts)"
    if slotKey and S.cosSetSlot then
        local okW = writeSlot(slotKey, id)
        if okW then note = note .. ", " .. slotKey .. " set" end
    end
    return true, note
end

local function cosWatch()
    if next(S.cosWant) == nil then return end
    local rig = cosRig()
    if not rig then return end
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
    if not auraId or not RootAuras or type(RootAuras.Attach) ~= "function" then return nil end
    local okHas, has = pcall(function() return RootAuras.Has(auraId) end)
    if not okHas or not has then return nil end
    local lc = localChar()
    local root = (lc and (lc.PrimaryPart or (lc.Model and lc.Model:FindFirstChild("HumanoidRootPart"))))
        or (rig and (rig:FindFirstChild("HumanoidRootPart") or rig.PrimaryPart
            or rig:FindFirstChild("Torso") or rig:FindFirstChild("UpperTorso")
            or rig:FindFirstChildWhichIsA("BasePart", true)))
    if not root then return nil end
    local okA, cleanup = pcall(function() return RootAuras.Attach(root, { auraId }) end)
    if okA and type(cleanup) == "function" then return cleanup end
    return nil
end

local function attachEmoteAura(auraId)
    clearEmoteAura()
    S.currentAuraCleanup = attachRootAura(auraId, rigModel())
end
S.attachEmoteAura = attachEmoteAura

local pruneStalePose, poseStateWatch, stopCarry, playCarry, setCarrySlot, restoreCarrySlot

function stopEmote()
    if S.emoteUpdConn then
        pcall(function() S.emoteUpdConn:Disconnect() end)
        S.emoteUpdConn = nil
    end
    clearEmoteAura()
    if S.current then
        pcall(function() S.current:Deactivate() end)
    end
    if S.emoteSetNum then
        S.emoteSetNum = false
        local lc = localChar()
        if lc and type(lc.DataRegistry) == "table" then
            pcall(function() lc.DataRegistry:Set("EmoteNum", 0) end)
        end
    end
    S.current = nil
    S.currentId = 0
    S.currentName = "-"
    return true
end

function pruneStalePose()
    local lc = localChar()
    if not lc then return false end
    local did = false
    if S.current and S.current.Character and S.current.Character ~= lc.Model then
        stopEmote()
        did = true
    end
    if S.carryCurrent and S.carryCurrent.Character and S.carryCurrent.Character ~= lc.Model then
        stopCarry()
        did = true
    end
    if did then say("pose dropped (character rebuilt)", "info") end
    return did
end

function poseStateWatch()
    if not S.stopEmoteOnState then return false end
    if not S.current and not S.carryCurrent then return false end
    local lc = localChar()
    if not lc then return false end
    local can, state = stateCanEmote(lc)
    if can ~= false then return false end
    local did = false
    if S.carryCurrent then
        stopCarry()
        did = true
    end
    if S.current then
        stopEmote()
        did = true
    end
    if did then say("pose stopped (" .. tostring(state) .. ")", "info") end
    return did, state
end

local function pickSelectionNum(item)
    local sel = nil
    if ItemContent and type(ItemContent.Peek) == "function" then
        local okP, v = pcall(function() return ItemContent.Peek(item, "Selection") end)
        if okP and v then sel = v end
    end
    if not sel then sel = item:FindFirstChild("Selection") end
    if not sel then return nil end
    local nums = {}
    for _, ch in ipairs(sel:GetChildren()) do
        local n = tonumber(ch.Name)
        if n then nums[#nums + 1] = n end
    end
    if #nums == 0 then return 1 end
    return nums[math.random(1, #nums)]
end

function playEmote(id, quiet)
    id = tonumber(id)
    if not id then return false, "bad id" end
    local lc = localChar()
    local rig = rigModel()
    local an = animator()
    if not lc then return false, "no character (join a round)" end
    if not rig then return false, "no rig" end
    if not an then return false, "no animator" end
    if not EmoteService then return false, "emote service missing" end
    if not ClientItemService then return false, "item service missing" end

    local item = nil
    local okItem, got = pcall(function() return ClientItemService:GetItemFromID(id) end)
    if okItem then item = got end
    if not item then return false, "no emote module for " .. tostring(id) end

    if isRagdolled() then
        if S.autoFixRag then
            clearRagdoll()
            task.wait(0.35)
        end
        if isRagdolled() then return false, "rig is ragdolled" end
    end

    local canEmote, state = stateCanEmote(lc)
    if canEmote == false then
        return false, "cannot emote while " .. tostring(state)
    end

    stopEmote()

    if S.carryCurrent and stopCarry then pcall(stopCarry) end
    task.wait(0.05)

    local selNum = pickSelectionNum(item)
    if selNum and type(lc.DataRegistry) == "table" then
        pcall(function() lc.DataRegistry:Set("EmoteNum", selNum) end)
        S.emoteSetNum = true
    end

    local before = trackSet(an)
    local okCall, handle = pcall(function()
        return EmoteService:SetEmote(lc.Model, item, false, lc, nil, rig)
    end)
    if not okCall then
        S.lastError = tostring(handle)
        return false, "SetEmote failed: " .. tostring(handle)
    end

    local appeared = false
    for _ = 1, 30 do
        task.wait(0.1)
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
        if appeared then break end
    end

    if not appeared then
        pcall(function() if handle then handle:Deactivate() end end)
        if S.emoteSetNum then
            S.emoteSetNum = false
            pcall(function() lc.DataRegistry:Set("EmoteNum", 0) end)
        end
        S.lastError = "no animation track appeared"
        return false, "no animation track appeared"
    end

    S.current = handle
    S.currentId = id
    local entry = S.emoteById and S.emoteById[id]
    S.currentName = entry and entry.name or tostring(id)
    S.lastPlay = S.currentName
    S.playCount = S.playCount + 1
    S.lastError = ""

    local auraId = skinValue(id) or id
    attachEmoteAura(auraId)

    if type(handle.Update) == "function" then
        local RSvc = game:GetService("RunService")
        S.emoteUpdConn = RSvc.Heartbeat:Connect(function(dt)
            if S.dead or S.current ~= handle or not handle.Active then
                if S.emoteUpdConn then
                    pcall(function() S.emoteUpdConn:Disconnect() end)
                    S.emoteUpdConn = nil
                end
                return
            end
            pcall(function() handle:Update(dt) end)
        end)
    end

    if not quiet then say("playing " .. S.currentName) end
    return true, S.currentName
end

local function carryItems()
    if S.carryList then return S.carryList, S.carryById end
    local list, byId = {}, {}
    for id, entry in pairs(itemTable()) do
        if hasCategory(entry, "CarryAnimations") then
            local name = tostring(entry.Name or id)
            if ClientItemService then
                local ok, item = pcall(function() return ClientItemService:GetItemFromID(id) end)
                if ok and item then
                    local ok2, nm = pcall(function() return item.Name end)
                    if ok2 and type(nm) == "string" and nm ~= "" then name = nm end
                end
            end
            list[#list + 1] = { id = id, name = name }
            byId[id] = list[#list]
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    S.carryList, S.carryById = list, byId
    return list, byId
end

local function carryRig()
    return rigModel()
end

local function carryTargetTag()
    if not S.carryPartner then return 0 end
    local lc = localChar()
    local players = workspace:FindFirstChild("Players")
    if not lc or not players or not lc.Model then return 0 end
    local myTag = lc.Tag
    local okPivot, myPos = pcall(function() return lc.Model:GetPivot().Position end)
    if not okPivot then return 0 end
    local bestTag, bestDist = 0, nil
    for _, d in ipairs(players:GetChildren()) do
        local tag = d:GetAttribute("Tag")
        if tag ~= nil and tag ~= myTag and tag ~= 0 then
            local ok, pos = pcall(function() return d:GetPivot().Position end)
            if ok then
                local dist = (pos - myPos).Magnitude
                if not bestDist or dist < bestDist then bestTag, bestDist = tag, dist end
            end
        end
    end
    return bestTag
end

function stopCarry()
    if S.carryUpdConn then
        pcall(function() S.carryUpdConn:Disconnect() end)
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
    if h then pcall(function() h:Deactivate() end) end
    return true
end

function playCarry(id, quiet)
    id = tonumber(id)
    if not id then return false, "bad id" end
    local lc = localChar()
    if not lc then return false, "no character (join a round)" end
    local rig = carryRig()
    if not rig then return false, "no rig" end
    if not CarryService then return false, "carry service missing" end
    if not ClientItemService then return false, "item service missing" end

    local okItem, item = pcall(function() return ClientItemService:GetItemFromID(id) end)
    if not okItem or not item then return false, "no carry module for " .. tostring(id) end

    if isRagdolled() then
        if S.autoFixRag then
            clearRagdoll()
            task.wait(0.35)
        end
        if isRagdolled() then return false, "rig is ragdolled" end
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
            if track and (track.WeightCurrent or 0) > 0.5 then appeared = true break end
            if want == "Carry" and handle.CarryModel then appeared = true break end
        end
    end

    if not appeared then
        pcall(function() if type(handle) == "table" then handle:Deactivate() end end)
        S.carryError = "no carry animation appeared"
        return false, "no carry animation appeared"
    end

    S.carryCurrent = handle
    S.carryCurrentId = id
    local _, byId = carryItems()
    local entry = byId and byId[id]
    S.carryCurrentName = (type(entry) == "table" and entry.name) or tostring(id)
    S.carryLast = S.carryCurrentName
    S.carryError = ""

    local auraId = skinValue(id) or id
    S.carryAuraCleanup = attachRootAura(auraId, rig)
    if type(handle) == "table" and type(handle.Update) == "function" then
        local RSvc = game:GetService("RunService")
        S.carryUpdConn = RSvc.Heartbeat:Connect(function(dt)
            if S.dead or S.carryCurrent ~= handle or handle.Active == false then
                if S.carryUpdConn then
                    pcall(function() S.carryUpdConn:Disconnect() end)
                    S.carryUpdConn = nil
                end
                return
            end
            pcall(function() handle:Update(dt) end)
        end)
    end

    if not quiet then say("carry " .. S.carryCurrentName) end
    return true, S.carryCurrentName
end

function setCarrySlot(id)
    id = tonumber(id)
    if not id then return false, "bad id" end
    if not writeSlot("CarryAnimationSlot", id) then return false, "slot write failed" end
    S.carrySlotWrote = id
    local mirrored = carryRegSync()
    return true, "CarryAnimationSlot set" .. (mirrored and " + carry mirrored" or "")
end

function restoreCarrySlot()

    local ok = restoreSlot("CarryAnimationSlot")
    if not ok then return false, "nothing to restore" end
    S.carrySlotWrote = nil

    local back = select(1, carryRegRestore())
    return true, "slot restored" .. (back and " + carry restored" or "")
end

local ImGuiURL = "https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua"
local ImGuiURLFallback = "https://github.com/RiseBlox/Depthso-Roblox-ImGui/raw/main/ImGui.lua"
local FETCH_TIMEOUT = 12

local function loadImGuiSource(body)
    if type(body) ~= "string" or #body < 2000 then return nil, "short body" end
    local chunk, err = loadstring(body)
    if not chunk then return nil, "loadstring: " .. tostring(err) end
    local ok, lib = pcall(chunk)
    if ok and type(lib) == "table" then return lib end
    return nil, "chunk failed: " .. tostring(lib)
end

local function fetchImGui()
    local lastErr = "no attempt"
    for _, url in ipairs({ ImGuiURL, ImGuiURLFallback }) do
        local done, body = false, nil
        task.spawn(function()
            local ok, res = pcall(function() return game:HttpGet(url) end)
            body = ok and res or nil
            done = true
        end)
        local deadline = os.clock() + FETCH_TIMEOUT
        while not done and os.clock() < deadline do
            task.wait(0.1)
        end
        if not done then
            lastErr = "HttpGet timed out after " .. FETCH_TIMEOUT .. "s"
        else
            local lib, err = loadImGuiSource(body)
            if lib then return lib end
            lastErr = tostring(err)
        end
    end
    return nil, lastErr
end

local ImGui = G.ImGui
if type(ImGui) ~= "table" then
    ImGui = fetchImGui()
end
if type(ImGui) ~= "table" then
    return "NSMW EVADE: ImGui unavailable (see console)"
end
G.ImGui = ImGui

local Shell = G.NSMW_UI
if type(Shell) ~= "table" then
    local okBody, uiBody = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okBody and type(uiBody) == "string" then
        local uiChunk = loadstring(uiBody)
        if uiChunk then
            local okUI, ui = pcall(uiChunk)
            if okUI and type(ui) == "table" then Shell = ui end
        end
    end
end
if type(Shell) ~= "table" then
    return "NSMW EVADE: ui/init.luau unavailable (load through loader.luau)"
end
G.NSMW_UI = Shell

local function parkUI()
    if not LP then return end
    local pg = LP:FindFirstChildOfClass("PlayerGui") or LP:WaitForChild("PlayerGui", 10)
    local sg = ImGui.ScreenGui
    if not pg or not sg then return end
    if sg.Parent ~= pg then pcall(function() sg.Parent = pg end) end
    pcall(function() sg.Name = "NSMW_EvadeUI" end)
    pcall(function() sg.DisplayOrder = 9999 end)
    pcall(function() sg.ResetOnSpawn = false end)
end
parkUI()

for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end

pcall(function()
    local sg = ImGui.ScreenGui
    if sg then
        for _, ch in ipairs(sg:GetChildren()) do
            pcall(function() ch:Destroy() end)
        end
    end
end)
pcall(function()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    for _, ch in ipairs(pg:GetChildren()) do
        if ch:IsA("ScreenGui") and ch ~= ImGui.ScreenGui then
            local ours = ch.Name == "NSMW_EvadeUI" or ch.Name == "NSMW_EvadeESP"
                or ch.Name == "NSMW_ESP_Tag" or ch.Name == "DepsoImGui"
            if ours then pcall(function() ch:Destroy() end) end
        end
    end
end)
pcall(function()
    local oldHl = workspace:FindFirstChild("NSMW_EvadeHL")
    if oldHl then oldHl:Destroy() end
end)

local BUILDING = true

local Window, Layout = Shell.window(ImGui, {
    game = "Evade",
    width = 680,
    height = 560,
})
S.window = Window

local T = {}
local UI = {}

local filtered = nil

local function buildUI()

T.Emotes = Window:CreateTab({ Name = "Emotes" })
T.Carry  = Window:CreateTab({ Name = "Carry" })
T.Cos    = Window:CreateTab({ Name = "Cosmetics" })
T.Inv    = Window:CreateTab({ Name = "Inventory" })
T.Vis    = Window:CreateTab({ Name = "Visuals" })
T.Auto   = Window:CreateTab({ Name = "Automation" })
T.Move   = Window:CreateTab({ Name = "Movement" })
T.About  = Window:CreateTab({ Name = "About" })

local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

local function containerOf(x)
    local ok, c = pcall(function() return x.ChildContainer end)
    if ok and typeof(c) == "Instance" then return c end
    local ok2, c2 = pcall(function() return x.Content end)
    if ok2 and typeof(c2) == "Instance" then return c2 end
    return x
end

local function rawContainer(x)
    return containerOf(x)
end

local widgetOrder = {}

local function mkWidget(container, frame, method, cfg)
    local cb = cfg.Callback
    if cb then
        cfg.Callback = function(...)
            if BUILDING then return end
            return cb(...)
        end
    end

    -- When placing compact widgets inside a custom HBox frame (slots, search bars, action rows),
    -- build Starlight-matched native GuiObjects directly in `frame` so layout stays crisp.
    if typeof(frame) == "Instance" then
        widgetOrder[frame] = (widgetOrder[frame] or 0) + 1
        local ord = cfg.LayoutOrder or widgetOrder[frame]
        if method == "Button" then
            local b = Instance.new("TextButton")
            b.Name = "Btn"
            b.Size = cfg.Size or UDim2.fromOffset(96, 26)
            b.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
            b.BorderSizePixel = 0
            b.AutoButtonColor = false
            b.Font = Enum.Font.GothamSemibold
            b.TextSize = 12
            b.TextColor3 = Color3.fromRGB(236, 242, 252)
            b.TextTruncate = Enum.TextTruncate.AtEnd
            b.Text = tostring(cfg.Text or "Button")
            b.LayoutOrder = ord
            b.Parent = frame
            local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = b
            local s = Instance.new("UIStroke"); s.Color = Color3.fromRGB(46, 56, 78); s.Thickness = 1; s.Parent = b
            b.Activated:Connect(function()
                if cfg.Callback then pcall(cfg.Callback) end
            end)
            return b, b
        elseif method == "InputText" then
            local tb = Instance.new("TextBox")
            tb.Name = "Input"
            tb.Size = cfg.Size or UDim2.new(1, 0, 0, 26)
            tb.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
            tb.BorderSizePixel = 0
            tb.ClearTextOnFocus = false
            tb.Font = Enum.Font.GothamMedium
            tb.TextSize = 12
            tb.TextXAlignment = Enum.TextXAlignment.Left
            tb.TextColor3 = Color3.fromRGB(236, 242, 252)
            tb.PlaceholderColor3 = Color3.fromRGB(110, 124, 150)
            tb.PlaceholderText = tostring(cfg.PlaceHolder or cfg.Placeholder or "")
            tb.Text = tostring(cfg.Value or "")
            tb.LayoutOrder = ord
            tb.Parent = frame
            local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = tb
            local p = Instance.new("UIPadding"); p.PaddingLeft = UDim.new(0, 8); p.PaddingRight = UDim.new(0, 8); p.Parent = tb
            local s = Instance.new("UIStroke"); s.Color = Color3.fromRGB(46, 56, 78); s.Thickness = 1; s.Parent = tb
            tb:GetPropertyChangedSignal("Text"):Connect(function()
                if cfg.Callback then pcall(cfg.Callback, tb, tb.Text) end
            end)
            return tb, tb
        elseif method == "Label" then
            local l = Instance.new("TextLabel")
            l.Name = "Lbl"
            l.Size = cfg.Size or UDim2.new(1, 0, 0, 22)
            l.BackgroundTransparency = 1
            l.Font = Enum.Font.GothamMedium
            l.TextSize = 12
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.TextColor3 = Color3.fromRGB(190, 204, 224)
            l.Text = tostring(cfg.Text or "")
            l.LayoutOrder = ord
            l.Parent = frame
            return l, l
        end
    end

    local ok, proxy = pcall(function() return container[method](container, cfg) end)
    if not ok then
        say("widget " .. tostring(method) .. " failed: " .. tostring(proxy), "warn")
        return nil, nil
    end
    return proxy, proxy
end

local function textLabel(parent, initial)
    local inst = mkWidget(parent, nil, "Label", { Text = tostring(initial or "") })
    local function set(text)
        if inst then pcall(function() inst.Text = tostring(text) end) end
    end
    return inst, set
end

local function textLabelIn(frame, container, initial)
    local inst = mkWidget(container, frame, "Label", { Text = tostring(initial or "") })
    local function set(text)
        if inst then pcall(function() inst.Text = tostring(text) end) end
    end
    return inst, set
end

local function btnIn(frame, container, cfg)
    return mkWidget(container, frame, "Button", cfg)
end

local function btn(parent, cfg)
    return mkWidget(parent, nil, "Button", cfg)
end

local function inputIn(frame, container, cfg)
    return mkWidget(container, frame, "InputText", cfg)
end

local function chk(parent, cfg)
    return mkWidget(parent, nil, "Checkbox", cfg)
end

local function sld(parent, cfg)
    cfg.MinValue = cfg.MinValue or 0
    cfg.MaxValue = cfg.MaxValue or 100
    cfg.Format = cfg.Format or "%.0f"
    return mkWidget(parent, nil, "Slider", cfg)
end

local function setTicked(proxy, v)
    if not (proxy and proxy.SetTicked) then return end
    local prev = S.muting
    S.muting = true
    pcall(function() proxy:SetTicked(v and true or false, true) end)
    S.muting = prev
end

local function hbox(parent, height, gap, ord)
    local box = rawContainer(parent)
    widgetOrder[box] = (widgetOrder[box] or 0) + 1
    local f = Instance.new("Frame")
    f.Name = "HBox"
    f.BackgroundTransparency = 1
    f.Size = UDim2.new(1, 0, 0, height or 28)
    f.LayoutOrder = ord or widgetOrder[box]
    f.Parent = box
    local l = Instance.new("UIListLayout")
    l.FillDirection = Enum.FillDirection.Horizontal
    l.SortOrder = Enum.SortOrder.LayoutOrder
    l.VerticalAlignment = Enum.VerticalAlignment.Center
    l.Padding = UDim.new(0, gap or 6)
    l.Parent = f
    return f
end

local function order(inst, n)
    if inst then pcall(function() inst.LayoutOrder = n end) end
    return inst
end

T.Emotes:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Emotes" })

local _, setStatus = textLabel(T.Emotes, "waiting for a round")
local _, setStatus2 = textLabel(T.Emotes, "-")
local _, setHint = textLabel(T.Emotes, "Ctrl+U  window")

local slotBox = section(T.Emotes, "Loadout slots  (click a slot, then an emote)")
UI.slotBtns = {}
local slotRows = { hbox(slotBox, 26, 6), hbox(slotBox, 26, 6) }
for i = 1, 6 do
    local row = slotRows[i <= 3 and 1 or 2]
    local b = btnIn(row, T.Emotes, {
        Text = tostring(i),
        Size = UDim2.fromOffset(200, 26),
        LayoutOrder = i,
        Callback = function()
            if S.assignSlot == i then
                S.assignSlot = 0
            else
                S.assignSlot = i
            end
            S.pendingRender = true
            S.refreshSoon()
        end,
    })
    UI.slotBtns[i] = b
end
local _, setSlotHint = textLabel(slotBox, "no slot selected - clicking an emote plays it")

local ctl = hbox(section(T.Emotes, "Controls"), 26, 6)
local playModeBtn = btnIn(ctl, T.Emotes, {
    Text = "Play only",
    Size = UDim2.fromOffset(96, 26),
    LayoutOrder = 1,
    Callback = function()
        S.assignSlot = 0
        S.pendingRender = true
        S.refreshSoon()
    end,
})
UI.playModeBtn = playModeBtn
btnIn(ctl, T.Emotes, {
    Text = "Stop",
    Size = UDim2.fromOffset(80, 26),
    LayoutOrder = 2,
    Callback = function()
        stopEmote()
        S.refreshSoon()
    end,
})
btnIn(ctl, T.Emotes, {
    Text = "Re-apply",
    Size = UDim2.fromOffset(90, 26),
    LayoutOrder = 3,
    Callback = function()
        if S.currentId == 0 then return end
        playEmote(S.currentId)
        S.refreshSoon()
    end,
})
btnIn(ctl, T.Emotes, {
    Text = "Fix ragdoll",
    Size = UDim2.fromOffset(105, 26),
    LayoutOrder = 4,
    Callback = function()
        local ok, why = clearRagdoll()
        say("ragdoll: " .. tostring(why), ok and "info" or "warn")
        S.refreshSoon()
    end,
})
btnIn(ctl, T.Emotes, {
    Text = "Refresh items",
    Size = UDim2.fromOffset(118, 26),
    LayoutOrder = 5,
    Callback = function()
        S.emoteList, S.emoteById = nil, nil
        ensureIndex()
        refreshOwned()
        S.pendingRender = true
        S.refreshSoon()
    end,
})

local filterBox = section(T.Emotes, "Filter")
UI.searchBox = mkWidget(filterBox, nil, "InputText", {
    Label = "",
    PlaceHolder = "search an emote",
    Value = S.search,
    Size = UDim2.new(1, 0, 0, 30),
    Callback = function(_, v)
        if BUILDING then return end
        S.search = tostring(v or "")
        S.page = 1
        S.pendingRender = true
    end,
})

pcall(function()
    local lbl = UI.searchBox and UI.searchBox:FindFirstChild("Label")
    if lbl then
        lbl.Visible = false
        lbl.Size = UDim2.new(0, 0, 0, 0)
    end
end)
local ownedCb = chk(filterBox, {
    Label = "Owned only",
    Value = S.ownedOnly,
    Callback = function(_, v)
        S.ownedOnly = v
        S.page = 1
        S.pendingRender = true
    end,
})
UI.ownedCb = ownedCb

chk(filterBox, {
    Label = "Stop the local emote/carry when the game state forbids it (knock, ragdoll, carried)",
    Value = true,
    Callback = function(_, v)
        S.stopEmoteOnState = v
    end,
})

local gridSection = section(T.Emotes, "Emotes", true)
local pagerRow = hbox(gridSection, 26, 6)
btnIn(pagerRow, T.Emotes, {
    Text = "< Prev",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 1,
    Callback = function()
        if S.page > 1 then S.page = S.page - 1 end
        S.pendingRender = true
        S.refreshSoon()
    end,
})
btnIn(pagerRow, T.Emotes, {
    Text = "Next >",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 2,
    Callback = function()
        S.page = S.page + 1
        S.pendingRender = true
        S.refreshSoon()
    end,
})
local pageLbl, setPage = textLabelIn(pagerRow, T.Emotes, "page 1")
order(pageLbl, 3)

local host = Instance.new("Frame")
host.Name = "EmoteGrid"
host.BackgroundTransparency = 1
host.Size = UDim2.new(1, 0, 0, 0)
host.AutomaticSize = Enum.AutomaticSize.Y
host.Parent = rawContainer(gridSection)

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(150, 26)
grid.CellPadding = UDim2.fromOffset(6, 6)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = host

S.gridHost = host
S.gridLayout = grid

local rendered = {}
local function clearGrid()
    for _, b in ipairs(rendered) do
        pcall(function() b:Destroy() end)
    end
    rendered = {}
end

local function filteredList()
    local list = ensureIndex()
    local q = S.search:lower()
    local out = {}
    for _, e in ipairs(list) do
        local keep = true
        if q ~= "" and not e.name:lower():find(q, 1, true) then keep = false end
        if keep and S.ownedOnly and not isOwned(e.id) then keep = false end
        if keep then out[#out + 1] = e end
    end
    return out
end
filtered = filteredList

local function renderGrid()
    clearGrid()
    local list = filtered()
    local total = #list
    local pages = math.max(1, math.ceil(total / S.pageSize))
    if S.page > pages then S.page = pages end
    if S.page < 1 then S.page = 1 end
    local first = (S.page - 1) * S.pageSize + 1
    local last = math.min(total, first + S.pageSize - 1)
    for i = first, last do
        local e = list[i]
        local b = btnIn(host, T.Emotes, {
            Text = e.name,
            Size = UDim2.fromOffset(150, 26),
            LayoutOrder = i,
            Callback = function()
                if S.assignSlot > 0 then
                    local slot = S.assignSlot
                    local ok, why = setSlot(slot, e.id)
                    say(string.format("%s -> slot %d: %s",
                        e.name, slot, tostring(why)), ok and "info" or "warn")
                    S.pendingRender = true
                    S.refreshSoon()
                else
                    local ok, why = playEmote(e.id)
                    if not ok then say(why, "warn") end
                    S.refreshSoon()
                end
            end,
        })
        if b then
            b.Parent = host
            rendered[#rendered + 1] = b
        end
    end
    setPage(string.format("page %d / %d   %d emotes", S.page, pages, total))
    S.pendingRender = false
end

T.Carry:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Carry" })
local _, setCarryStatus = textLabel(T.Carry, "waiting for a round")
local _, setCarryHint = textLabel(T.Carry, "-")

local carryCtl = hbox(section(T.Carry, "Controls"), 26, 6)
local carryCarrierBtn = btnIn(carryCtl, T.Carry, {
    Text = "Carry pose",
    Size = UDim2.fromOffset(88, 26),
    LayoutOrder = 1,
    Callback = function()
        S.carryMode = "carry"
        S.refreshSoon()
    end,
})
local carryCarriedBtn = btnIn(carryCtl, T.Carry, {
    Text = "Carried pose",
    Size = UDim2.fromOffset(96, 26),
    LayoutOrder = 2,
    Callback = function()
        S.carryMode = "carried"
        S.refreshSoon()
    end,
})
btnIn(carryCtl, T.Carry, {
    Text = "Stop",
    Size = UDim2.fromOffset(64, 26),
    LayoutOrder = 3,
    Callback = function()
        stopCarry()
        S.refreshSoon()
    end,
})
btnIn(carryCtl, T.Carry, {
    Text = "Re-apply",
    Size = UDim2.fromOffset(84, 26),
    LayoutOrder = 4,
    Callback = function()
        if S.carryCurrentId == 0 then return end
        playCarry(S.carryCurrentId)
        S.refreshSoon()
    end,
})
btnIn(carryCtl, T.Carry, {
    Text = "Set slot",
    Size = UDim2.fromOffset(78, 26),
    LayoutOrder = 5,
    Callback = function()
        if S.carryCurrentId == 0 then return end
        local ok, why = setCarrySlot(S.carryCurrentId)
        say("carry slot: " .. tostring(why), ok and "info" or "warn")
        S.refreshSoon()
    end,
})
btnIn(carryCtl, T.Carry, {
    Text = "Restore slot",
    Size = UDim2.fromOffset(96, 26),
    LayoutOrder = 6,
    Callback = function()
        local ok, why = restoreCarrySlot()
        say("carry slot: " .. tostring(why), ok and "info" or "warn")
        S.refreshSoon()
    end,
})

local carryOpt = section(T.Carry, "Options", true)
chk(carryOpt, {
    Label = "Hang the nearest player on the carrier model (their rig snaps back on Stop)",
    Value = false,
    Callback = function(_, v)
        S.carryPartner = v
    end,
})

chk(carryOpt, {
    Label = "Apply the carry picked in the game's own menu (mirrors it onto your character)",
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

local carryFilter = section(T.Carry, "Filter")
local carryFilterRow = hbox(carryFilter, 30, 6)
local carryBox = inputIn(carryFilterRow, T.Carry, {
    PlaceHolder = "search a carry animation",
    Value = "",
    Size = UDim2.fromOffset(300, 28),
    Callback = function(_, v)
        if BUILDING then return end
        S.carrySearch = tostring(v or "")
        S.carryPage = 1
        S.carryPendingRender = true
    end,
})
pcall(function()
    local lbl = carryBox and carryBox:FindFirstChild("Label")
    if lbl then
        lbl.Visible = false
        lbl.Size = UDim2.new(0, 0, 0, 0)
    end
end)
btnIn(carryFilterRow, T.Carry, {
    Text = "Refresh list",
    Size = UDim2.fromOffset(110, 26),
    LayoutOrder = 2,
    Callback = function()
        S.carryList, S.carryById = nil, nil
        S.carryPendingRender = true
        S.refreshSoon()
    end,
})

local carryGridSection = section(T.Carry, "Carry animations", true)
local carryPager = hbox(carryGridSection, 26, 6)
btnIn(carryPager, T.Carry, {
    Text = "< Prev",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 1,
    Callback = function()
        if S.carryPage > 1 then S.carryPage = S.carryPage - 1 end
        S.carryPendingRender = true
        S.refreshSoon()
    end,
})
btnIn(carryPager, T.Carry, {
    Text = "Next >",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 2,
    Callback = function()
        S.carryPage = S.carryPage + 1
        S.carryPendingRender = true
        S.refreshSoon()
    end,
})
local carryPageLbl, setCarryPage = textLabelIn(carryPager, T.Carry, "page 1")
order(carryPageLbl, 3)

local carryHost = Instance.new("Frame")
carryHost.Name = "CarryGrid"
carryHost.BackgroundTransparency = 1
carryHost.Size = UDim2.new(1, 0, 0, 0)
carryHost.AutomaticSize = Enum.AutomaticSize.Y
carryHost.Parent = rawContainer(carryGridSection)

local carryGrid = Instance.new("UIGridLayout")
carryGrid.CellSize = UDim2.fromOffset(150, 26)
carryGrid.CellPadding = UDim2.fromOffset(6, 6)
carryGrid.SortOrder = Enum.SortOrder.LayoutOrder
carryGrid.Parent = carryHost

S.carryHost = carryHost

local carryRendered = {}
local function clearCarryGrid()
    for _, b in ipairs(carryRendered) do
        pcall(function() b:Destroy() end)
    end
    carryRendered = {}
end

local function carryFiltered()
    local list = carryItems()
    local q = S.carrySearch:lower()
    local out = {}
    for _, e in ipairs(list) do
        if q == "" or e.name:lower():find(q, 1, true) then out[#out + 1] = e end
    end
    return out
end

local function renderCarryGrid()
    clearCarryGrid()
    local list = carryFiltered()
    local total = #list
    local pages = math.max(1, math.ceil(total / S.carryPageSize))
    if S.carryPage > pages then S.carryPage = pages end
    if S.carryPage < 1 then S.carryPage = 1 end
    local first = (S.carryPage - 1) * S.carryPageSize + 1
    local last = math.min(total, first + S.carryPageSize - 1)
    for i = first, last do
        local e = list[i]
        local b = btnIn(carryHost, T.Carry, {
            Text = e.name,
            Size = UDim2.fromOffset(150, 26),
            LayoutOrder = i,
            Callback = function()
                local ok, why = playCarry(e.id)
                if not ok then
                    S.carryError = why
                    say("carry " .. e.name .. ": " .. tostring(why), "warn")
                end
                S.refreshSoon()
            end,
        })
        if b then
            b.Parent = carryHost
            carryRendered[#carryRendered + 1] = b
        end
    end
    setCarryPage(string.format("page %d / %d   %d carries", S.carryPage, pages, total))
    S.carryPendingRender = false
end

T.Cos:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Cosmetics" })
local _, setCosStatus = textLabel(T.Cos, "waiting for a round")
local _, setCosStatus2 = textLabel(T.Cos, "-")

local cosCtl = hbox(section(T.Cos, "Worn"), 26, 6)
btnIn(cosCtl, T.Cos, {
    Text = "Clear all",
    Size = UDim2.fromOffset(90, 26),
    LayoutOrder = 1,
    Callback = function()
        local n = cosClearAll()
        say("cosmetics cleared (" .. tostring(n) .. " parts)")
        S.refreshSoon()
    end,
})
btnIn(cosCtl, T.Cos, {
    Text = "Re-apply",
    Size = UDim2.fromOffset(90, 26),
    LayoutOrder = 2,
    Callback = function()
        local ids = {}
        for _, id in ipairs(S.cosWornOrder) do ids[#ids + 1] = id end
        local n = cosClearAll()
        local okCount, failCount = 0, 0
        for _, id in ipairs(ids) do
            local ok = cosToggle(id)
            if ok then okCount = okCount + 1 else failCount = failCount + 1 end
            task.wait(0.05)
        end
        say(string.format("re-applied %d, failed %d (cleared %d parts)",
            okCount, failCount, n))
        S.refreshSoon()
    end,
})
local cosWornLbl, setCosWorn = textLabelIn(cosCtl, T.Cos, "nothing worn")
order(cosWornLbl, 3)

local wornSection = section(T.Cos, "Worn items (click to remove)", true)
local wornHost = Instance.new("Frame")
wornHost.Name = "WornList"
wornHost.BackgroundTransparency = 1
wornHost.Size = UDim2.new(1, 0, 0, 0)
wornHost.AutomaticSize = Enum.AutomaticSize.Y
wornHost.Parent = rawContainer(wornSection)
local wornLayout = Instance.new("UIListLayout")
wornLayout.Padding = UDim.new(0, 4)
wornLayout.SortOrder = Enum.SortOrder.LayoutOrder
wornLayout.Parent = wornHost

local wornRows = {}
local wornSig = ""

local function wornName(id)
    local t = itemTable()
    local e = t and t[id]
    return (e and e.Name) or tostring(id)
end

local function renderWorn()
    local ids, seen = {}, {}
    for _, id in ipairs(S.cosWornOrder) do
        if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    for id in pairs(S.cosWorn) do
        if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    local sig = table.concat(ids, ",")
    if sig == wornSig then return end
    wornSig = sig
    for _, b in ipairs(wornRows) do pcall(function() b:Destroy() end) end
    wornRows = {}
    for i, id in ipairs(ids) do
        local b = btnIn(wornHost, T.Cos, {
            Text = "x  " .. wornName(id),
            Size = UDim2.fromOffset(320, 24),
            LayoutOrder = i,
            Callback = function()
                local ok, why = cosToggle(id)
                say((ok and "removed " or "cannot remove ") .. wornName(id) .. " " .. tostring(why),
                    ok and "info" or "warn")
                S.refreshSoon()
            end,
        })
        if b then
            b.Parent = wornHost
            wornRows[#wornRows + 1] = b
        end
    end
end

local tagSection = section(T.Cos, "Your name (local)")
local tagBox = inputIn(tagSection, T.Cos, {
    PlaceHolder = "empty = real display name",
    Value = S.tagText,
    Size = UDim2.fromOffset(280, 28),
    Callback = function(_, v)
        if BUILDING then return end
        S.tagText = tostring(v or "")
        tagTextUpdate()
        S.refreshSoon()
    end,
})
pcall(function()
    local lbl = tagBox and tagBox:FindFirstChild("Label")
    if lbl then
        lbl.Visible = false
        lbl.Size = UDim2.new(0, 0, 0, 0)
    end
end)

local kindRow = hbox(section(T.Cos, "Category"), 26, 6)
local kindBtns = {}
for i, k in ipairs(COS_KINDS) do
    kindBtns[i] = btnIn(kindRow, T.Cos, {
        Text = k.label,
        Size = UDim2.fromOffset(100, 26),
        LayoutOrder = i,
        Callback = function()
            S.cosKind = k.key
            S.cosList = nil
            S.cosPage = 1
            S.cosPendingRender = true
            S.refreshSoon()
        end,
    })
end

local cosFilter = section(T.Cos, "Filter")
local cosBox = inputIn(cosFilter, T.Cos, {
    PlaceHolder = "search cosmetics",
    Value = "",
    Size = UDim2.fromOffset(260, 28),
    Callback = function(_, v)
        if BUILDING then return end
        S.cosSearch = tostring(v or "")
        S.cosPage = 1
        S.cosPendingRender = true
    end,
})
pcall(function()
    local lbl = cosBox and cosBox:FindFirstChild("Label")
    if lbl then
        lbl.Visible = false
        lbl.Size = UDim2.new(0, 0, 0, 0)
    end
end)
chk(cosFilter, {
    Label = "Owned only",
    Value = false,
    Callback = function(_, v)
        S.cosOwnedOnly = v
        S.cosPage = 1
        S.cosPendingRender = true
    end,
})

local cosGridSection = section(T.Cos, "Cosmetics", true)
local cosPager = hbox(cosGridSection, 26, 6)
btnIn(cosPager, T.Cos, {
    Text = "< Prev",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 1,
    Callback = function()
        if S.cosPage > 1 then S.cosPage = S.cosPage - 1 end
        S.cosPendingRender = true
        S.refreshSoon()
    end,
})
btnIn(cosPager, T.Cos, {
    Text = "Next >",
    Size = UDim2.fromOffset(70, 26),
    LayoutOrder = 2,
    Callback = function()
        S.cosPage = S.cosPage + 1
        S.cosPendingRender = true
        S.refreshSoon()
    end,
})
local cosPageLbl, setCosPage = textLabelIn(cosPager, T.Cos, "page 1")
order(cosPageLbl, 3)

local cosHost = Instance.new("Frame")
cosHost.Name = "CosmeticGrid"
cosHost.BackgroundTransparency = 1
cosHost.Size = UDim2.new(1, 0, 0, 0)
cosHost.AutomaticSize = Enum.AutomaticSize.Y
cosHost.Parent = rawContainer(cosGridSection)

local cosGrid = Instance.new("UIGridLayout")
cosGrid.CellSize = UDim2.fromOffset(150, 26)
cosGrid.CellPadding = UDim2.fromOffset(6, 6)
cosGrid.SortOrder = Enum.SortOrder.LayoutOrder
cosGrid.Parent = cosHost

S.cosHost = cosHost

local cosRendered = {}
local function clearCosGrid()
    for _, b in ipairs(cosRendered) do
        pcall(function() b:Destroy() end)
    end
    cosRendered = {}
end

local function cosFiltered()
    local list = cosIndex(S.cosKind)
    local q = S.cosSearch:lower()
    local out = {}
    for _, e in ipairs(list) do
        local keep = true
        if q ~= "" and not e.name:lower():find(q, 1, true) then keep = false end
        if keep and S.cosOwnedOnly and not isOwned(e.id) then keep = false end
        if keep then out[#out + 1] = e end
    end
    return out
end

local function renderCosGrid()
    clearCosGrid()
    local list = cosFiltered()
    local total = #list
    local pages = math.max(1, math.ceil(total / S.cosPageSize))
    if S.cosPage > pages then S.cosPage = pages end
    if S.cosPage < 1 then S.cosPage = 1 end
    local first = (S.cosPage - 1) * S.cosPageSize + 1
    local last = math.min(total, first + S.cosPageSize - 1)
    for i = first, last do
        local e = list[i]
        local b = btnIn(cosHost, T.Cos, {
            Text = e.name,
            Size = UDim2.fromOffset(150, 26),
            LayoutOrder = i,
            Callback = function()
                local ok, why = cosToggle(e.id)
                if not ok then
                    S.cosError = why
                    say("cosmetic " .. e.name .. ": " .. tostring(why), "warn")
                else
                    S.cosLast = e.name .. " " .. tostring(why)
                end
                S.refreshSoon()
            end,
        })
        if b then
            b.Parent = cosHost
            cosRendered[#cosRendered + 1] = b
        end
    end
    setCosPage(string.format("page %d / %d   %d items", S.cosPage, pages, total))
    S.cosPendingRender = false
end

T.Inv:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Inventory (local)" })
local _, setInvStatus = textLabel(T.Inv, "reading inventory...")
local _, setInvStatus2 = textLabel(T.Inv, "-")

local invCtl = hbox(section(T.Inv, "Owned list"), 26, 6)
local invUnlockBtn = btnIn(invCtl, T.Inv, {
    Text = "Unlock all",
    Size = UDim2.fromOffset(110, 26),
    LayoutOrder = 1,
    Callback = function()
        local ok, why = invUnlockAll()
        if ok then say(why) else say(why, "warn") end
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
        if ok then say(why) else say(why, "warn") end
        if ok then
            S.cosList = nil
            S.cosPendingRender = true
        end
        S.refreshSoon()
    end,
})
local invCountLbl, setInvCount = textLabelIn(invCtl, T.Inv, "0 ids")
order(invCountLbl, 3)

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
local eqStatusLbl, setEqStatus = textLabelIn(eqCtl, T.Inv, "-")
order(eqStatusLbl, 2)
chk(invHint, {
    Label = "Wearing a cosmetic also sets its game slot",
    Value = S.cosSetSlot,
    Callback = function(_, v) S.cosSetSlot = v end,
})

local invHint2 = section(T.Inv, "How it works", true)
textLabel(invHint2, table.concat({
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
}, "\n"))

do
    local function initVisuals(tab, H)
        local section, textLabel, chk, sld, btn, rawContainer, setTicked =
            H.section, H.textLabel, H.chk, H.sld, H.btn, H.rawContainer, H.setTicked

        local VIS = {
    espNextbots = false,
    espDowned = false,
    espPlayers = false,
    espCollectables = false,
    espHighlight = true,
    espDistance = true,
    espTracers = false,
    dangerAlert = false,
    dangerRange = 45,
    fullbright = false,
    noFog = false,
    fovEnabled = false,
    fovTouched = false,
    fovValue = 90,
    noShake = false,
    shakeConn = nil,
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
S.vis = VIS

local VIS_MAX_HIGHLIGHTS = 24
local VIS_COL_BOT        = Color3.fromRGB(255, 75, 75)
local VIS_COL_DANGER     = Color3.fromRGB(255, 130, 50)
local VIS_COL_DOWNED     = Color3.fromRGB(255, 205, 55)
local VIS_COL_CARRIED    = Color3.fromRGB(115, 235, 195)
local VIS_COL_PLAYER     = Color3.fromRGB(110, 205, 255)
local VIS_COL_TICKET     = Color3.fromRGB(255, 215, 90)
local VIS_COL_COLLECT    = Color3.fromRGB(190, 140, 255)

local function getCameraService()
    if CameraService then return CameraService end
    local sv = ReplicatedStorage:FindFirstChild("Services")
    local cl = sv and sv:FindFirstChild("Client")
    local cm = cl and cl:FindFirstChild("CameraService")
    if cm then CameraService = need(cm) end
    return CameraService
end

local function visAnyEsp()
    return VIS.espNextbots or VIS.espDowned or VIS.espPlayers
        or VIS.espCollectables or VIS.dangerAlert or VIS.espTracers
        or VIS.speedHud
end

local function visClearShake()
    if VIS.shakeConn then
        pcall(function() VIS.shakeConn:Disconnect() end)
        VIS.shakeConn = nil
    end
end

local function visSyncShake()
    if not VIS.noShake then
        visClearShake()
        return
    end
    if VIS.shakeConn then return end
    local RSvc = game:GetService("RunService")
    VIS.shakeConn = RSvc.RenderStepped:Connect(function()
        if S.dead or not VIS.noShake then
            visClearShake()
            return
        end
        local cs = getCameraService()
        if cs and type(cs.SetCameraOffset) == "function" then
            pcall(function() cs:SetCameraOffset("Shake", nil) end)
        end
    end)
end

local function visClearTracers()
    if VIS.tracerConn then
        pcall(function() VIS.tracerConn:Disconnect() end)
        VIS.tracerConn = nil
    end
    for _, ln in ipairs(VIS.tracerLines) do
        pcall(function() ln:Remove() end)
    end
    VIS.tracerLines = {}
end

local function visSyncTracers()
    if not VIS.espTracers then
        visClearTracers()
        return
    end
    if VIS.tracerConn then return end
    local RSvc = game:GetService("RunService")
    VIS.tracerConn = RSvc.RenderStepped:Connect(function()
        if S.dead or not VIS.espTracers then
            visClearTracers()
            return
        end
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        local fromPt = Vector2.new(vp.X * 0.5, vp.Y - 12)
        local bots = VIS.botParts or {}
        local n = #bots
        while #VIS.tracerLines < n do
            local ok, ln = pcall(function()
                local d = Drawing.new("Line")
                d.Thickness = 1.6
                d.Transparency = 0.85
                d.Visible = false
                return d
            end)
            if ok and ln then
                VIS.tracerLines[#VIS.tracerLines + 1] = ln
            else
                break
            end
        end
        for i = 1, #VIS.tracerLines do
            local ln = VIS.tracerLines[i]
            local info = bots[i]
            if info and info.part and info.part.Parent then
                local sp, on = cam:WorldToViewportPoint(info.part.Position)
                if on and sp.Z > 0 then
                    ln.From = fromPt
                    ln.To = Vector2.new(sp.X, sp.Y)
                    ln.Color = info.danger and VIS_COL_DANGER or VIS_COL_BOT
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
    if lc and lc.PrimaryPart then return lc.PrimaryPart.Position end
    local cam = workspace.CurrentCamera
    return cam and cam.CFrame.Position or Vector3.new()
end

local function visModelPart(m)
    if not m then return nil end
    if m:IsA("BasePart") then return m end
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
                if d:IsA("Model") and d:GetAttribute("Tag") == tag
                    and d:FindFirstChildWhichIsA("BasePart", true) then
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
    local e = VIS.entries[key]
    if not e then return end
    VIS.entries[key] = nil
    pcall(function() if e.bb then e.bb:Destroy() end end)
    pcall(function() if e.hl then e.hl:Destroy() end end)
    pcall(function() if e.box then e.box:Destroy() end end)
end

local function visDropGui()
    visClearTracers()
    VIS.botParts = {}
    for k in pairs(VIS.entries) do
        visDropEntry(k)
    end
    if VIS.gui then
        pcall(function() VIS.gui:Destroy() end)
        VIS.gui = nil
        VIS.banner = nil
        VIS.hudLbl = nil
    end
    if VIS.hlFolder then
        pcall(function() VIS.hlFolder:Destroy() end)
        VIS.hlFolder = nil
    end
    pcall(function()
        local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
        if pg then
            for _, ch in ipairs(pg:GetChildren()) do
                if ch.Name == "NSMW_ESP_Tag" then ch:Destroy() end
            end
        end
    end)
    pcall(function()
        local old = workspace:FindFirstChild("NSMW_EvadeHL")
        if old then old:Destroy() end
    end)
end

local function visEnsureGui()
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil, nil, nil end
    if not (VIS.gui and VIS.gui.Parent == pg) then
        if VIS.gui then pcall(function() VIS.gui:Destroy() end) end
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

        VIS.gui = sg
        VIS.banner = banner
        VIS.hudLbl = hud
    end
    if not (VIS.hlFolder and VIS.hlFolder.Parent == workspace) then
        if VIS.hlFolder then pcall(function() VIS.hlFolder:Destroy() end) end
        local f = Instance.new("Folder")
        f.Name = "NSMW_EvadeHL"
        f.Parent = workspace
        VIS.hlFolder = f
    end
    return pg, VIS.hlFolder, VIS.gui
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

    local e = { bb = bb, lbl = lbl, dot = dot, hl = nil, box = nil, adornee = adornee, text = "", color = nil }
    VIS.entries[key] = e
    return e
end

local function visSyncEntry(pg, hlFolder, item, allowHl)
    local e = VIS.entries[item.key]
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
        if e.dot then e.dot.BackgroundColor3 = item.color end
    end

    if allowHl and VIS.espHighlight and item.hlTarget and hlFolder then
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
            if okHl then e.hl = hl end
        end
        if e.hl then
            if e.hl.Adornee ~= item.hlTarget then e.hl.Adornee = item.hlTarget end
            if e.hl.FillColor ~= item.color then
                e.hl.FillColor = item.color
                e.hl.OutlineColor = item.color
            end
            e.hl.Enabled = true
        end
    elseif e.hl then
        e.hl.Enabled = false
    end

    if item.useBox and VIS.espHighlight and item.adornee and hlFolder then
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
            if okBox then e.box = box end
        end
        if e.box then
            if e.box.Adornee ~= item.adornee then e.box.Adornee = item.adornee end
            local sz = item.adornee.Size
            local boxSz = Vector3.new(
                math.max(sz.X, 3.5),
                math.max(sz.Y, 5.5),
                math.max(sz.Z, 3.5)
            )
            if e.box.Size ~= boxSz then e.box.Size = boxSz end
            if e.box.Color3 ~= item.color then e.box.Color3 = item.color end
            e.box.Visible = true
        end
    elseif e.box then
        e.box.Visible = false
    end
end

local function visFormatTag(name, tag, dist)
    local base = tag and (name .. " " .. tag) or name
    if VIS.espDistance then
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
                pcall(function() state = dr:Get("State") end)
                pcall(function() downed = dr:Get("Downed") == true end)
                pcall(function() carried = dr:Get("Carried") end)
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
        VIS.nearestBot = "-"
        VIS.nearestDist = math.huge
        VIS.counts = { bots = 0, downed = 0, players = 0, cols = 0 }
        if VIS.gui then visDropGui() end
        return
    end
    local pg, hlFolder = visEnsureGui()
    if not pg then return end

    local origin = visOrigin()
    local wanted = {}
    local keep = {}
    local botParts = {}
    local counts = { bots = 0, downed = 0, players = 0, cols = 0 }
    local nearName, nearDist = "-", math.huge

    local playersFolder = workspace:FindFirstChild("Players")
    local recMap = (VIS.espDowned or VIS.espPlayers) and visPlayerRecords() or {}
    if playersFolder then
        for _, m in ipairs(playersFolder:GetChildren()) do
            if m:IsA("Model") then
                local team = m:GetAttribute("Team")
                local isBot = team == "Nextbot"
                    or m:GetAttribute("AI") == true
                    or (team ~= "PlayerTeam" and not Players:FindFirstChild(m.Name))
                local part = visModelPart(m)
                if part then
                    local dist = (part.Position - origin).Magnitude
                    if isBot then
                        counts.bots = counts.bots + 1
                        if dist < nearDist then
                            nearDist = dist
                            nearName = m.Name
                        end
                        if VIS.espTracers then
                            botParts[#botParts + 1] = { part = part, danger = dist <= VIS.dangerRange }
                        end
                        if VIS.espNextbots then
                            local col = dist <= VIS.dangerRange and VIS_COL_DANGER or VIS_COL_BOT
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
                            if VIS.espDowned then
                                local carried = rec and rec.carried
                                local tag = carried and "[CARRIED]" or "[DOWNED]"
                                keep[m] = true
                                wanted[#wanted + 1] = {
                                    key = m,
                                    adornee = part,
                                    hlTarget = visHighlightTarget(m, m.Name),
                                    text = visFormatTag(m.Name, tag, dist),
                                    color = carried and VIS_COL_CARRIED or VIS_COL_DOWNED,
                                    dist = dist,
                                    prio = 2,
                                }
                            end
                        else
                            counts.players = counts.players + 1
                            if VIS.espPlayers then
                                keep[m] = true
                                wanted[#wanted + 1] = {
                                    key = m,
                                    adornee = part,
                                    hlTarget = visHighlightTarget(m, m.Name),
                                    text = visFormatTag(m.Name, nil, dist),
                                    color = VIS_COL_PLAYER,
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

    if VIS.espCollectables then
        local effects = workspace:FindFirstChild("Effects")
        local function addCollectable(obj, isTicket)
            if not (obj:IsA("Model") or obj:IsA("BasePart")) then return end
            local part = visModelPart(obj)
            if not part then return end
            counts.cols = counts.cols + 1
            local dist = (part.Position - origin).Magnitude
            keep[obj] = true
            wanted[#wanted + 1] = {
                key = obj,
                adornee = part,
                hlTarget = obj,
                text = visFormatTag(obj.Name, nil, dist),
                color = (isTicket or obj.Name == "Token") and VIS_COL_TICKET or VIS_COL_COLLECT,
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

    for k in pairs(VIS.entries) do
        if not keep[k] or not k.Parent then
            visDropEntry(k)
        end
    end

    table.sort(wanted, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        return a.dist < b.dist
    end)

    local hlUsed = 0
    for _, item in ipairs(wanted) do
        local allowHl = false
        if item.hlTarget and hlUsed < VIS_MAX_HIGHLIGHTS then
            hlUsed = hlUsed + 1
            allowHl = true
        end
        visSyncEntry(pg, hlFolder, item, allowHl)
    end

    VIS.botParts = botParts
    VIS.nearestBot = nearName
    VIS.nearestDist = nearDist
    VIS.counts = counts

    if VIS.banner then
        if VIS.dangerAlert and nearName ~= "-" and nearDist <= VIS.dangerRange then
            VIS.banner.Text = string.format("! %s  ·  %d studs !", nearName, math.floor(nearDist + 0.5))
            VIS.banner.Visible = true
        else
            VIS.banner.Visible = false
        end
    end

    if VIS.hudLbl then
        if VIS.speedHud then
            local lc = localChar()
            local spd, st = 0, "Lobby"
            if lc and lc.PrimaryPart then
                local v = lc.PrimaryPart.AssemblyLinearVelocity
                spd = math.sqrt(v.X * v.X + v.Z * v.Z)
                local okS, sVal = pcall(function() return lc.DataRegistry:Get("State") end)
                if okS and sVal ~= nil then st = tostring(sVal) end
            end
            local botTxt = (nearName ~= "-" and nearDist <= 500)
                and string.format("%s (%dm)", nearName, math.floor(nearDist + 0.5))
                or "clear"
            VIS.hudLbl.Text = string.format("%.0f studs/s  ·  %s  ·  bot: %s", spd, st, botTxt)
            VIS.hudLbl.Visible = true
        else
            VIS.hudLbl.Visible = false
        end
    end
end

local function visApplyLighting()
    if VIS.fullbright then
        if not VIS.fbOrig then
            VIS.fbOrig = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                GlobalShadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2.2
            Lighting.ClockTime = 14
            Lighting.Ambient = Color3.fromRGB(175, 175, 175)
            Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 175)
            Lighting.GlobalShadows = false
        end)
    elseif VIS.fbOrig then
        local o = VIS.fbOrig
        VIS.fbOrig = nil
        pcall(function()
            Lighting.Brightness = o.Brightness
            Lighting.ClockTime = o.ClockTime
            Lighting.Ambient = o.Ambient
            Lighting.OutdoorAmbient = o.OutdoorAmbient
            Lighting.GlobalShadows = o.GlobalShadows
        end)
    end

    if VIS.noFog then
        if not VIS.fogOrig then
            VIS.fogOrig = {
                FogEnd = Lighting.FogEnd,
                FogStart = Lighting.FogStart,
            }
        end
        pcall(function()
            Lighting.FogEnd = 100000
            Lighting.FogStart = 0
        end)
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("Atmosphere") then
                if not VIS.atmOrig[d] then
                    VIS.atmOrig[d] = { Density = d.Density, Haze = d.Haze }
                end
                pcall(function()
                    d.Density = 0
                    d.Haze = 0
                end)
            elseif d:IsA("DepthOfFieldEffect") then
                if VIS.fxOrig[d] == nil then VIS.fxOrig[d] = d.Enabled end
                pcall(function() d.Enabled = false end)
            end
        end
    else
        if VIS.fogOrig then
            local o = VIS.fogOrig
            VIS.fogOrig = nil
            pcall(function()
                Lighting.FogEnd = o.FogEnd
                Lighting.FogStart = o.FogStart
            end)
        end
        for atm, orig in pairs(VIS.atmOrig) do
            if atm and atm.Parent then
                pcall(function()
                    atm.Density = orig.Density
                    atm.Haze = orig.Haze
                end)
            end
            VIS.atmOrig[atm] = nil
        end
        for fx, en in pairs(VIS.fxOrig) do
            if fx and fx.Parent and fx:IsA("DepthOfFieldEffect") then
                pcall(function() fx.Enabled = en end)
            end
            if fx:IsA("DepthOfFieldEffect") then VIS.fxOrig[fx] = nil end
        end
    end

    if VIS.fullbright then
        for _, d in ipairs(Lighting:GetChildren()) do
            if d:IsA("ColorCorrectionEffect") then
                if VIS.fxOrig[d] == nil then VIS.fxOrig[d] = d.Enabled end
                pcall(function() d.Enabled = false end)
            end
        end
    else
        for fx, en in pairs(VIS.fxOrig) do
            if fx and fx.Parent and fx:IsA("ColorCorrectionEffect") then
                pcall(function() fx.Enabled = en end)
            end
            if fx:IsA("ColorCorrectionEffect") then VIS.fxOrig[fx] = nil end
        end
    end
end

local function visApplyFov()
    local cs = getCameraService()
    if VIS.fovEnabled then
        VIS.fovTouched = true
        if cs and type(cs.SetBaseFOV) == "function" then
            if cs.BaseFOV ~= VIS.fovValue or not cs.Overridden then
                pcall(function()
                    cs:SetBaseFOV(VIS.fovValue)
                    if type(cs.Update) == "function" then cs:Update(0) end
                end)
            end
        else
            local cam = workspace.CurrentCamera
            if cam then
                if not VIS.fovOrig then VIS.fovOrig = cam.FieldOfView end
                cam.FieldOfView = VIS.fovValue
            end
        end
    elseif VIS.fovTouched then
        VIS.fovTouched = false
        if cs and type(cs.SetBaseFOV) == "function" and cs.Overridden then
            pcall(function()
                cs:SetBaseFOV(nil)
                if type(cs.Update) == "function" then cs:Update(0) end
            end)
        elseif VIS.fovOrig then
            local cam = workspace.CurrentCamera
            if cam then cam.FieldOfView = VIS.fovOrig end
            VIS.fovOrig = nil
        end
    end
end

local VIS_CHK = {}

local function visReset()
    VIS.espNextbots = false
    VIS.espDowned = false
    VIS.espPlayers = false
    VIS.espCollectables = false
    VIS.espTracers = false
    VIS.dangerAlert = false
    VIS.fullbright = false
    VIS.noFog = false
    VIS.fovEnabled = false
    VIS.noShake = false
    VIS.speedHud = false
    for _, w in pairs(VIS_CHK) do
        setTicked(w, false)
    end
    visClearShake()
    visDropGui()
    visApplyLighting()
    visApplyFov()
end

tab:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Visuals & ESP" })
local _, setVisStatus = textLabel(tab, "all visuals off")
local _, setVisStatus2 = textLabel(tab, "fullbright off   no fog off   fov default")

local vEsp = section(tab, "ESP", true)
local _, chkBot = chk(vEsp, {
    Label = "Nextbot ESP (name + distance)",
    Value = VIS.espNextbots,
    Callback = function(_, v)
        if S.muting then return end
        VIS.espNextbots = v and true or false
        say("nextbot esp " .. (VIS.espNextbots and "on" or "off"))
        S.refreshSoon()
    end,
})
local _, chkDown = chk(vEsp, {
    Label = "Downed player ESP (revive / carried)",
    Value = VIS.espDowned,
    Callback = function(_, v)
        if S.muting then return end
        VIS.espDowned = v and true or false
        say("downed esp " .. (VIS.espDowned and "on" or "off"))
        S.refreshSoon()
    end,
})
local _, chkPlr = chk(vEsp, {
    Label = "Alive player ESP",
    Value = VIS.espPlayers,
    Callback = function(_, v)
        if S.muting then return end
        VIS.espPlayers = v and true or false
        say("player esp " .. (VIS.espPlayers and "on" or "off"))
        S.refreshSoon()
    end,
})
local _, chkCol = chk(vEsp, {
    Label = "Collectables ESP (Token, EXP, Tickets)",
    Value = VIS.espCollectables,
    Callback = function(_, v)
        if S.muting then return end
        VIS.espCollectables = v and true or false
        say("collectables esp " .. (VIS.espCollectables and "on" or "off"))
        S.refreshSoon()
    end,
})
local _, chkTracer = chk(vEsp, {
    Label = "Nextbot Tracers (screen lines to nearest bots)",
    Value = VIS.espTracers,
    Callback = function(_, v)
        if S.muting then return end
        VIS.espTracers = v and true or false
        visSyncTracers()
        say("nextbot tracers " .. (VIS.espTracers and "on" or "off"))
        S.refreshSoon()
    end,
})
chk(vEsp, {
    Label = "Highlight outline (up to 24 nearest targets)",
    Value = VIS.espHighlight,
    Callback = function(_, v) VIS.espHighlight = v and true or false end,
})
chk(vEsp, {
    Label = "Show distance in studs",
    Value = VIS.espDistance,
    Callback = function(_, v) VIS.espDistance = v and true or false end,
})

local vAlert = section(tab, "Danger alert", true)
local _, chkDanger = chk(vAlert, {
    Label = "Nearest Nextbot warning banner",
    Value = VIS.dangerAlert,
    Callback = function(_, v)
        if S.muting then return end
        VIS.dangerAlert = v and true or false
        S.refreshSoon()
    end,
})
sld(vAlert, {
    Label = "Warning distance (studs)",
    Value = VIS.dangerRange,
    MinValue = 15,
    MaxValue = 120,
    Format = "%.0f studs",
    Callback = function(_, v) VIS.dangerRange = math.floor(v + 0.5) end,
})

local vLight = section(tab, "Lighting & Camera", true)
local _, chkFb = chk(vLight, {
    Label = "Fullbright",
    Value = VIS.fullbright,
    Callback = function(_, v)
        if S.muting then return end
        VIS.fullbright = v and true or false
        visApplyLighting()
        S.refreshSoon()
    end,
})
local _, chkFog = chk(vLight, {
    Label = "No Fog (clear Atmosphere & FogEnd)",
    Value = VIS.noFog,
    Callback = function(_, v)
        if S.muting then return end
        VIS.noFog = v and true or false
        visApplyLighting()
        S.refreshSoon()
    end,
})
local _, chkFov = chk(vLight, {
    Label = "Override Base FOV",
    Value = VIS.fovEnabled,
    Callback = function(_, v)
        if S.muting then return end
        VIS.fovEnabled = v and true or false
        visApplyFov()
        S.refreshSoon()
    end,
})
local _, chkShake = chk(vLight, {
    Label = "No Camera Shake (remove Nextbot fear shake)",
    Value = VIS.noShake,
    Callback = function(_, v)
        if S.muting then return end
        VIS.noShake = v and true or false
        visSyncShake()
        S.refreshSoon()
    end,
})
local _, chkHud = chk(vLight, {
    Label = "On-Screen Speed & State HUD",
    Value = VIS.speedHud,
    Callback = function(_, v)
        if S.muting then return end
        VIS.speedHud = v and true or false
        S.refreshSoon()
    end,
})
sld(vLight, {
    Label = "Base FOV",
    Value = VIS.fovValue,
    MinValue = 70,
    MaxValue = 120,
    Format = "%.0f",
    Callback = function(_, v)
        VIS.fovValue = math.floor(v + 0.5)
        if VIS.fovEnabled then visApplyFov() end
        S.refreshSoon()
    end,
})
btn(vLight, {
    Text = "Reset visuals",
    Size = UDim2.fromOffset(130, 26),
    Callback = function()
        visReset()
        say("visuals reset")
        S.refreshSoon()
    end,
})

VIS_CHK.bot = chkBot
VIS_CHK.down = chkDown
VIS_CHK.plr = chkPlr
VIS_CHK.col = chkCol
VIS_CHK.tracer = chkTracer
VIS_CHK.danger = chkDanger
VIS_CHK.fb = chkFb
VIS_CHK.fog = chkFog
VIS_CHK.fov = chkFov
VIS_CHK.shake = chkShake
VIS_CHK.hud = chkHud
S.visChk = VIS_CHK
S.visSyncTracers = visSyncTracers
S.visSyncShake = visSyncShake

local visFrame = rawContainer(tab)
local visSeen = {}
local function refreshVis(force)
    if not force and visFrame and not visFrame.Visible then return end
    local l1
    if not visAnyEsp() then
        l1 = "esp off   enable a toggle below"
    else
        local nearStr = VIS.nearestBot ~= "-"
            and string.format("%s (%d studs)", VIS.nearestBot, math.floor(VIS.nearestDist + 0.5))
            or "none"
        l1 = string.format(
            "bots %d   downed %d   collectables %d   nearest %s",
            VIS.counts.bots, VIS.counts.downed, VIS.counts.cols, nearStr
        )
    end
    local l2 = string.format(
        "fullbright %s   no fog %s   fov %s",
        VIS.fullbright and "on" or "off",
        VIS.noFog and "on" or "off",
        VIS.fovEnabled and tostring(VIS.fovValue) or "default"
    )
    if visSeen[1] ~= l1 then visSeen[1] = l1 setVisStatus(l1) end
    if visSeen[2] ~= l2 then visSeen[2] = l2 setVisStatus2(l2) end
end
S.visRefresh = refreshVis
S.visReset = visReset
S.visAnyEsp = visAnyEsp
S.visStepEsp = visStepEsp
S.visDropGui = visDropGui
S.visApplyLighting = visApplyLighting
S.visApplyFov = visApplyFov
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

T.Auto:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Automation" })
local _, setAutoStatus = textLabel(T.Auto, "-")

local a1 = section(T.Auto, "Idle emote")
chk(a1, {
    Label = "Play a random emote while standing still",
    Value = S.autoIdle,
    Callback = function(_, v)
        S.autoIdle = v
        S.lastAutoAt = os.clock()
        say("idle emote " .. (v and "on" or "off"))
    end,
})
local erow = hbox(a1, 28, 6)
local everyBox = inputIn(erow, T.Auto, {
    PlaceHolder = "seconds",
    Value = tostring(S.autoEvery),
    Size = UDim2.fromOffset(90, 28),
    Callback = function(_, v)
        if BUILDING then return end
        local n = tonumber(v)
        if n and n >= 5 and n <= 600 then S.autoEvery = math.floor(n) end
    end,
})

pcall(function()
    local lbl = everyBox and everyBox:FindFirstChild("Label")
    if lbl then
        lbl.Visible = false
        lbl.Size = UDim2.new(0, 0, 0, 0)
    end
end)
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
        if not ok then say(why, "warn") end
        S.refreshSoon()
    end,
})
local _, setAutoCount = textLabel(a1, "-")

local a2 = section(T.Auto, "Ragdoll")
chk(a2, {
    Label = "Clear the ragdoll flag before playing",
    Value = S.autoFixRag,
    Callback = function(_, v) S.autoFixRag = v end,
})
local _, setRagStatus = textLabel(a2, "-")
btn(a2, {
    Text = "Clear now",
    Size = UDim2.fromOffset(110, 26),
    Callback = function()
        local ok, why = clearRagdoll()
        say("ragdoll: " .. tostring(why), ok and "info" or "warn")
        S.refreshSoon()
    end,
})

local a3 = section(T.Auto, "Window")
local _, setKey = textLabel(a3, "Ctrl+U  show / hide")
btn(a3, {
    Text = "Reset layout",
    Size = UDim2.fromOffset(120, 26),
    Callback = function() S.resetLayout() end,
})

do
    local function initExtras(tab, ui)
        local section, textLabel, chk, btn = ui.section, ui.textLabel, ui.chk, ui.btn
        local hbox, btnIn, inputIn, setTicked = ui.hbox, ui.btnIn, ui.inputIn, ui.setTicked

        local HttpService = game:GetService("HttpService")
        local CFG_FILE = "nsmw_evade.json"

        S.autoRevive = false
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
            if not (lc and lc.PrimaryPart and lc.DataRegistry) then return nil, "not in round" end
            if lc.DataRegistry:Get("Downed") or lc.DataRegistry:Get("Ragdolling") then
                return nil, "you are downed"
            end
            local plrs = workspace:FindFirstChild("Players")
            if not plrs then return nil, "no players folder" end
            local myPos = lc.PrimaryPart.Position
            local best, bestTag, bestDist = nil, nil, maxDist or 12
            for _, m in ipairs(plrs:GetChildren()) do
                if m:IsA("Model") and m.Name ~= LP.Name and m.PrimaryPart
                    and m:GetAttribute("Team") ~= "Nextbot" then
                    local downed = m:GetAttribute("Downed") == true
                    local carried = m:GetAttribute("Carried")
                    local beingRev = m:GetAttribute("BeingRevived") == true
                    local tag = m:GetAttribute("Tag")
                    if downed and tag ~= nil and (not carried or carried == 0 or carried == false) and not beingRev then
                        local d = (m.PrimaryPart.Position - myPos).Magnitude
                        if d <= bestDist then
                            best, bestTag, bestDist = m, tag, d
                        end
                    end
                end
            end
            if not best then return nil, "no downed player nearby" end
            return bestTag, best.Name, bestDist
        end

        local function reviveNearest(maxDist)
            local rem = getInteractRemote()
            if not rem then return false, "Interact remote missing" end
            local tag, name = findNearestDowned(maxDist or 12)
            if not tag then return false, name end
            pcall(function() rem:FireServer("Revive", tag, true) end)
            pcall(function() rem:FireServer("Revive", tag) end)
            return true, "reviving " .. tostring(name)
        end

        local function carryNearest(maxDist)
            local rem = getInteractRemote()
            if not rem then return false, "Interact remote missing" end
            local tag, name = findNearestDowned(maxDist or 12)
            if not tag then return false, name end
            pcall(function() rem:FireServer("Carry", tag) end)
            return true, "carrying " .. tostring(name)
        end

        local function claimDaily()
            local rem = ReplicatedStorage:FindFirstChild("Shared")
                and ReplicatedStorage.Shared:FindFirstChild("UserData")
                and ReplicatedStorage.Shared.UserData:FindFirstChild("Remotes")
                and ReplicatedStorage.Shared.UserData.Remotes:FindFirstChild("ClaimDailyLogin")
            if not rem then return false, "ClaimDailyLogin remote missing" end
            local can = nil
            local dlMod = ReplicatedStorage:FindFirstChild("Client")
                and ReplicatedStorage.Client:FindFirstChild("Services")
                and ReplicatedStorage.Client.Services:FindFirstChild("UserData")
                and ReplicatedStorage.Client.Services.UserData:FindFirstChild("DailyLogin")
            if dlMod then
                local dl = need(dlMod)
                if dl and type(dl.CanClaim) == "function" then
                    local okC, res = pcall(function() return dl.CanClaim() end)
                    if okC then can = res end
                end
            end
            if can == false then return false, "already claimed today" end
            pcall(function() rem:FireServer() end)
            return true, "daily login claim sent"
        end

        local function redeemCode(raw)
            local trimmed = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if trimmed == "" then return false, "enter a code first" end
            local rem = ReplicatedStorage:FindFirstChild("Shared")
                and ReplicatedStorage.Shared:FindFirstChild("UserData")
                and ReplicatedStorage.Shared.UserData:FindFirstChild("Remotes")
                and ReplicatedStorage.Shared.UserData.Remotes:FindFirstChild("RedeemCode")
            if not rem then return false, "RedeemCode remote missing" end
            pcall(function() rem:FireServer(trimmed) end)
            return true, "redeemed: " .. trimmed
        end

        local aGame = section(tab, "Gameplay & Survival", true)
        local _, setGameStatus = textLabel(aGame, "revive off   auto vote off")
        local _, chkRevive = chk(aGame, {
            Label = "Auto Revive nearby downed teammates (within 10 studs)",
            Value = S.autoRevive,
            Callback = function(_, v)
                if S.muting then return end
                S.autoRevive = v and true or false
                say("auto revive " .. (S.autoRevive and "on" or "off"))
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
                if S.muting then return end
                S.autoVote = v and true or false
                say("auto vote " .. (S.autoVote and "on" or "off"))
            end,
        })
        local vRow = hbox(aGame, 26, 6)
        local voteSlotBtn = btnIn(vRow, tab, {
            Text = "Vote slot: 1",
            Size = UDim2.fromOffset(115, 26),
            LayoutOrder = 1,
            Callback = function()
                S.autoVoteSlot = (S.autoVoteSlot % 4) + 1
                pcall(function() voteSlotBtn.Text = "Vote slot: " .. tostring(S.autoVoteSlot) end)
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
                    pcall(function() rem:FireServer(S.autoVoteSlot) end)
                    say("voted map slot " .. tostring(S.autoVoteSlot))
                end
            end,
        })

        local aRew = section(tab, "Rewards & Codes", true)
        local _, setRewStatus = textLabel(aRew, "daily login & promo codes")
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
        local codeBox = inputIn(cRow, tab, {
            PlaceHolder = "promo code...",
            Value = "",
            Size = UDim2.fromOffset(180, 28),
            Callback = function(_, v) codeText = tostring(v or "") end,
        })
        pcall(function()
            local lbl = codeBox and codeBox:FindFirstChild("Label")
            if lbl then lbl.Visible = false; lbl.Size = UDim2.new(0, 0, 0, 0) end
        end)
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

        local aCfg = section(tab, "Config (nsmw_evade.json)", true)
        local _, setCfgStatus = textLabel(aCfg, (type(writefile) == "function") and "ready" or "file api unavailable")

        local function saveConfig()
            if type(writefile) ~= "function" then return false, "writefile unavailable" end
            local vis, mc, ms = S.vis, S.macro, S.moveStats
            local data = {
                vis = vis and {
                    espNextbots = vis.espNextbots, espDowned = vis.espDowned,
                    espPlayers = vis.espPlayers, espCollectables = vis.espCollectables,
                    espTracers = vis.espTracers, espHighlight = vis.espHighlight,
                    espDistance = vis.espDistance, dangerAlert = vis.dangerAlert,
                    dangerRange = vis.dangerRange, fullbright = vis.fullbright,
                    noFog = vis.noFog, fovEnabled = vis.fovEnabled, fovValue = vis.fovValue,
                    noShake = vis.noShake, speedHud = vis.speedHud,
                } or nil,
                macro = mc and {
                    edash = mc.edash, edashKeyIdx = mc.edashKeyIdx,
                    edashPower = mc.edashPower, edashHop = mc.edashHop,
                    edashSlot = mc.edashSlot, holdBhop = mc.holdBhop,
                    slideAutoSteer = mc.slideAutoSteer, slidePower = mc.slidePower,
                } or nil,
                ms = ms and {
                    bhopNative = ms.bhopNative, noEmoteSlow = ms.noEmoteSlow,
                    speedMult = ms.speedMult, jumpHeight = ms.jumpHeight,
                    jumpCap = ms.jumpCap, airStrafe = ms.airStrafe,
                } or nil,
                auto = {
                    autoIdle = S.autoIdle, autoEvery = S.autoEvery, autoFixRag = S.autoFixRag,
                    autoRevive = S.autoRevive, autoVote = S.autoVote, autoVoteSlot = S.autoVoteSlot,
                },
            }
            local ok, encoded = pcall(function() return HttpService:JSONEncode(data) end)
            if not ok then return false, "encode failed" end
            local okW, err = pcall(writefile, CFG_FILE, encoded)
            if not okW then return false, tostring(err) end
            setCfgStatus("saved to " .. CFG_FILE)
            return true, "saved"
        end

        local function loadConfig(silent)
            if type(readfile) ~= "function" or type(isfile) ~= "function" then
                return false, "readfile unavailable"
            end
            if not isfile(CFG_FILE) then return false, "no saved config" end
            local okR, raw = pcall(readfile, CFG_FILE)
            if not okR or type(raw) ~= "string" then return false, "read failed" end
            local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
            if not okD or type(data) ~= "table" then return false, "invalid json" end

            S.muting = true
            if type(data.vis) == "table" and S.vis then
                local v, vc = S.vis, S.visChk or {}
                for k, val in pairs(data.vis) do
                    if v[k] ~= nil and type(v[k]) == type(val) then v[k] = val end
                end
                if vc.bot then setTicked(vc.bot, v.espNextbots) end
                if vc.down then setTicked(vc.down, v.espDowned) end
                if vc.plr then setTicked(vc.plr, v.espPlayers) end
                if vc.col then setTicked(vc.col, v.espCollectables) end
                if vc.tracer then setTicked(vc.tracer, v.espTracers) end
                if vc.danger then setTicked(vc.danger, v.dangerAlert) end
                if vc.fb then setTicked(vc.fb, v.fullbright) end
                if vc.fog then setTicked(vc.fog, v.noFog) end
                if vc.fov then setTicked(vc.fov, v.fovEnabled) end
                if vc.shake then setTicked(vc.shake, v.noShake) end
                if vc.hud then setTicked(vc.hud, v.speedHud) end
                if S.visApplyLighting then pcall(S.visApplyLighting) end
                if S.visApplyFov then pcall(S.visApplyFov) end
                if S.visSyncTracers then pcall(S.visSyncTracers) end
                if S.visSyncShake then pcall(S.visSyncShake) end
            end
            if type(data.macro) == "table" and S.macro then
                local mc, mchk = S.macro, S.macroChk or {}
                for k, val in pairs(data.macro) do
                    if mc[k] ~= nil and type(mc[k]) == type(val) then mc[k] = val end
                end
                if mchk.edash then setTicked(mchk.edash, mc.edash) end
                if mchk.holdBhop then setTicked(mchk.holdBhop, mc.holdBhop) end
                if S.edashSyncBtns then pcall(S.edashSyncBtns) end
            end
            if type(data.ms) == "table" and S.moveStats then
                local ms, mschk = S.moveStats, S.moveStatsChk or {}
                for k, val in pairs(data.ms) do
                    if ms[k] ~= nil and type(ms[k]) == type(val) then ms[k] = val end
                end
                if mschk.bhopNative then setTicked(mschk.bhopNative, ms.bhopNative) end
                if mschk.noEmoteSlow then setTicked(mschk.noEmoteSlow, ms.noEmoteSlow) end
                if S.moveStatsApply then pcall(S.moveStatsApply, false) end
            end
            if type(data.auto) == "table" then
                local a = data.auto
                if type(a.autoIdle) == "boolean" then S.autoIdle = a.autoIdle end
                if type(a.autoEvery) == "number" then S.autoEvery = a.autoEvery end
                if type(a.autoFixRag) == "boolean" then S.autoFixRag = a.autoFixRag end
                if type(a.autoRevive) == "boolean" then S.autoRevive = a.autoRevive; setTicked(chkRevive, S.autoRevive) end
                if type(a.autoVote) == "boolean" then S.autoVote = a.autoVote; setTicked(chkVote, S.autoVote) end
                if type(a.autoVoteSlot) == "number" then
                    S.autoVoteSlot = math.clamp(math.floor(a.autoVoteSlot), 1, 4)
                    pcall(function() voteSlotBtn.Text = "Vote slot: " .. tostring(S.autoVoteSlot) end)
                end
            end
            S.muting = false
            setCfgStatus("loaded " .. CFG_FILE)
            if not silent then S.refreshSoon() end
            return true, "loaded"
        end

        local cfgRow = hbox(aCfg, 26, 6)
        btnIn(cfgRow, tab, {
            Text = "Save config",
            Size = UDim2.fromOffset(105, 26),
            LayoutOrder = 1,
            Callback = function()
                local ok, why = saveConfig()
                say("config: " .. tostring(why), ok and "info" or "warn")
            end,
        })
        btnIn(cfgRow, tab, {
            Text = "Load config",
            Size = UDim2.fromOffset(105, 26),
            LayoutOrder = 2,
            Callback = function()
                local ok, why = loadConfig(false)
                say("config: " .. tostring(why), ok and "info" or "warn")
            end,
        })
        btnIn(cfgRow, tab, {
            Text = "Delete config",
            Size = UDim2.fromOffset(110, 26),
            LayoutOrder = 3,
            Callback = function()
                if type(delfile) == "function" and type(isfile) == "function" and isfile(CFG_FILE) then
                    pcall(delfile, CFG_FILE)
                    setCfgStatus("deleted " .. CFG_FILE)
                    say("config deleted")
                else
                    setCfgStatus("no config file")
                end
            end,
        })

        loop(function()
            local ssr = nil
            while alive() do
                task.wait(0.35)
                if not alive() then break end
                if S.autoRevive and (os.clock() - lastReviveAt) >= 0.6 then
                    local ok = reviveNearest(10)
                    if ok then lastReviveAt = os.clock() end
                end
                if S.autoVote then
                    if not ssr then
                        local sv = ReplicatedStorage:FindFirstChild("Services")
                        local dt = sv and sv:FindFirstChild("Data")
                        local sr = dt and dt:FindFirstChild("ServerStateRegistryService")
                        if sr then ssr = need(sr) end
                    end
                    if ssr and type(ssr.Get) == "function" then
                        local okV, voting = pcall(function() return ssr:Get("Voting") end)
                        local isVoting = okV and (voting == true)
                        if isVoting and not lastVotedRound then
                            lastVotedRound = true
                            local rem = getVoteRemote()
                            if rem then
                                pcall(function() rem:FireServer(S.autoVoteSlot) end)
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
            setGameStatus(string.format(
                "revive %s   auto vote %s (slot %d)",
                S.autoRevive and "on" or "off",
                S.autoVote and "on" or "off",
                S.autoVoteSlot
            ))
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
        local section, textLabel, chk, sld, btn = ui.section, ui.textLabel, ui.chk, ui.sld, ui.btn
        local hbox, btnIn, textLabelIn, order = ui.hbox, ui.btnIn, ui.textLabelIn, ui.order
        local rawContainer, setTicked = ui.rawContainer, ui.setTicked

        tab:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Movement & Macros" })

        local MV = { base = nil, triedAt = 0, cs = nil, cm = nil }

        local function at(root, ...)
            local node = root
            for _, name in ipairs({ ... }) do
                node = node and node:FindFirstChild(name)
            end
            return node
        end

        local function mvModules()
            if MV.base then return end
            if os.clock() - MV.triedAt < 2 then return end
            MV.triedAt = os.clock()
            MV.base = need(at(ReplicatedStorage, "Objects", "Game", "Character",
                "Client", "Movement", "MoveStats", "BaseStats"))
        end

        local mvLive = section(tab, "Live", true)
        local _, setMvLive = textLabel(mvLive, "waiting for a round")
        local _, setMvBase = textLabel(mvLive, "-")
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
        local mvSpeedLbl, setMvSpeed = textLabelIn(mvCtl, tab, "0 studs/s")
        order(mvSpeedLbl, 2)

        local EDASH_KEYS = {
            { name = "V", code = Enum.KeyCode.V },
            { name = "F", code = Enum.KeyCode.F },
            { name = "LeftShift", code = Enum.KeyCode.LeftShift },
            { name = "X", code = Enum.KeyCode.X },
            { name = "Q", code = Enum.KeyCode.Q },
        }

        local MC = {
            edash = false,
            edashKeyIdx = 1,
            edashPower = 3800,
            edashHop = true,
            edashSlot = 0,
            edashLast = 0,
            edashCount = 0,
            holdBhop = false,
            bhop = false,
            slide = false,
            slideAutoSteer = false,
            slidePower = 4500,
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
                if pm then MV.cm = need(pm.ControlModule) end
            end
            if not MV.cs then return nil end
            local ok, lc = pcall(function() return MV.cs:GetLocalCharacter() end)
            if not ok or not lc then return nil end
            local mv = lc.Movement
            local dr = lc.DataRegistry
            local hrp = lc.PrimaryPart
            if not (mv and dr and hrp) then return nil end
            local ac = nil
            if MV.cm then
                local ok2, v = pcall(function() return MV.cm.activeController end)
                if ok2 then ac = v end
            end
            return lc, mv, dr, hrp, ac
        end

        local function crouchKey(mv, down)
            pcall(function() mv:KeyUsed({ Key = "Crouching", Down = down }) end)
        end

        local function setDir(ac, f, b, l, r)
            if not ac then return end
            if ac.forwardValue == f and ac.backwardValue == b
                and ac.leftValue == l and ac.rightValue == r then
                return
            end
            ac.forwardValue, ac.backwardValue, ac.leftValue, ac.rightValue = f, b, l, r
            pcall(function() ac:UpdateMovement(Enum.UserInputState.Begin) end)
        end

        local function clearDir(ac)
            if not ac then return end
            pcall(function() ac:UpdateMovement(Enum.UserInputState.Cancel) end)
            ac.forwardValue, ac.backwardValue, ac.leftValue, ac.rightValue = 0, 0, 0, 0
        end

        local function pickDir(lc, hrp)
            local cam = workspace.CurrentCamera
            if not cam then return -1, 0, 0, 0 end
            local f = cam.CFrame.LookVector
            f = Vector3.new(f.X, 0, f.Z)
            if f.Magnitude < 0.01 then f = Vector3.new(0, 0, -1) end
            f = f.Unit
            local r = Vector3.new(f.Z, 0, -f.X)
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            local filter = {}
            if lc and lc.Model then filter[#filter + 1] = lc.Model end
            filter[#filter + 1] = cam
            local rig = rigModel()
            if rig then filter[#filter + 1] = rig end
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
            return MS.bhopNative or MS.noEmoteSlow
                or math.abs(MS.speedMult - 1.0) > 0.01
                or math.abs(MS.jumpHeight - 3.0) > 0.05
                or MS.jumpCap ~= 1
                or math.abs(MS.airStrafe - 182) > 1
        end

        local function applyMoveStats(forceRestore)
            local _, mv = mvRig()
            if not (mv and mv.MoveStats and mv.MoveStats.MoveStats) then return end
            local msc = mv.MoveStats
            local st = msc.MoveStats
            local custom = (not forceRestore) and msIsCustom()
            if not custom and not MS.touched then return end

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
                pcall(function() msc:SpeedChange("NSMW", mult) end)
                if MS.noEmoteSlow and msc.SpeedChanges and msc.SpeedChanges.Emote ~= nil and msc.SpeedChanges.Emote < 1 then
                    pcall(function() msc:SpeedChange("Emote", 1) end)
                end
            else
                MS.touched = false
                st.BhopEnabled = MS.orig.BhopEnabled
                st.JumpHeight = MS.orig.JumpHeight
                st.JumpCap = MS.orig.JumpCap
                st.AirStrafeAcceleration = MS.orig.AirStrafeAcceleration
                pcall(function() msc:SpeedChange("NSMW", nil) end)
            end
        end

        local MS_CHK = {}
        local function resetMoveStats()
            MS.bhopNative = false
            MS.noEmoteSlow = false
            MS.speedMult = 1.0
            MS.jumpHeight = 3.0
            MS.jumpCap = 1
            MS.airStrafe = 182
            for _, w in pairs(MS_CHK) do setTicked(w, false) end
            applyMoveStats(true)
            say("movement stats reset")
        end

        local function triggerEDash()
            local now = os.clock()
            if (now - MC.edashLast) < 0.25 then return false, "cooldown" end
            local lc, mv, dr, hrp = mvRig()
            if not (lc and mv and dr and hrp) then return false, "not in round" end
            local okAlive, isAlive = pcall(function() return mv:IsAlive() end)
            if not okAlive or not isAlive then return false, "not alive" end
            if dr:Get("Downed") or dr:Get("Ragdolling") then return false, "downed/ragdolled" end

            MC.edashLast = now
            local cam = workspace.CurrentCamera
            local look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
            look = Vector3.new(look.X, 0, look.Z)
            if look.Magnitude < 0.01 then
                look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
            end
            if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
            look = look.Unit

            if MC.edashSlot > 0 then
                local lo = loadout()
                local eid = lo and tonumber(lo["EmoteSlot_" .. tostring(MC.edashSlot)])
                if eid and eid > 0 then
                    pcall(function() CharacterTaskRemote:FireServer("Emote", eid) end)
                    task.delay(0.09, function()
                        if alive() then
                            pcall(function() CharacterTaskRemote:FireServer("Emote", 0) end)
                        end
                    end)
                end
            end

            if MC.edashHop then
                crouchKey(mv, false)
                pcall(function()
                    mv:JumpReact(true)
                    mv.JumpHeldDown = false
                end)
            end

            local cur = dr:Get("Velocity")
            local curMag = (typeof(cur) == "Vector3") and Vector3.new(cur.X, 0, cur.Z).Magnitude or 0
            local targetMag = math.max(curMag, MC.edashPower)
            pcall(function()
                dr:Set("Velocity", look * targetMag)
                dr:Set("ShiftMoveDirection", look)
            end)
            MC.edashCount = MC.edashCount + 1
            MC.note = "e-dash"
            return true, "ok"
        end
        S.triggerEDash = triggerEDash

        local function anyMacroLoop()
            return MC.bhop or MC.holdBhop or MC.slide or MC.slideHop or MC.wallhop or MC.spam
        end

        local function macroStop(reason)
            MC.bhop, MC.holdBhop, MC.slide, MC.slideHop, MC.wallhop, MC.spam = false, false, false, false, false, false
            MC.edash = false
            MC.slideArmed = false
            MC.crouchHeld = false
            MC.airJumped = false
            MC.slidePin, MC.slideSpeed = 0, 0
            local _, mv, _, _, ac = mvRig()
            if mv then crouchKey(mv, false) end
            if ac then clearDir(ac) end

            if S.macroChk then
                for _, w in pairs(S.macroChk) do setTicked(w, false) end
            end
            MC.note = reason or "off"
        end

        local function macroTick()
            local lc, mv, dr, hrp, ac = mvRig()
            if not lc or not mv or not dr or not hrp then
                MC.note = "waiting for character"
                return
            end
            local okAlive, isAlive = pcall(function() return mv:IsAlive() end)
            local hum = lc.Humanoid
            if not okAlive or not isAlive or not hum or hum.Health <= 0 then
                if anyMacroLoop() then macroStop("character died") end
                return
            end

            local now = os.clock()
            local grounded = dr:Get("Grounded") and true or false
            local state = tostring(mv.State)
            local v = hrp.AssemblyLinearVelocity
            local hs = math.sqrt(v.X * v.X + v.Z * v.Z)
            if hs > MC.bhopPeak then MC.bhopPeak = hs end

            local wantBhop = MC.bhop or (MC.holdBhop
                and UserInputService:IsKeyDown(Enum.KeyCode.Space)
                and not UserInputService:GetFocusedTextBox())
            if wantBhop and grounded and state ~= "Slide" and state ~= "SlideAir"
                and (now - MC.lastJump) > 0.10 then
                MC.lastJump = now
                local ok = pcall(function() mv:JumpReact(true) end)
                if ok then
                    MC.bhopCount = MC.bhopCount + 1
                    pcall(function() mv.JumpHeldDown = false end)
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
                    elseif state ~= "Slide" and state ~= "SlideAir"
                        and (now - (MC.dirAt or 0)) > 0.5 then
                        MC.dirF, MC.dirB, MC.dirL, MC.dirR = pickDir(lc, hrp)
                        MC.dirAt = now
                        setDir(ac, MC.dirF, MC.dirB, MC.dirL, MC.dirR)
                    end
                elseif MC.slideArmed then
                    MC.slideArmed = false
                    clearDir(ac)
                end

                if hs >= 18 then
                    crouchKey(mv, true)
                    MC.crouchHeld = true
                elseif MC.crouchHeld and hs < 10 then
                    crouchKey(mv, false)
                    MC.crouchHeld = false
                end

                if state == "Slide" or state == "SlideAir" then
                    local vel = dr:Get("Velocity")
                    if typeof(vel) == "Vector3" and vel.Magnitude > 1 then
                        local pin = math.max(vel.Magnitude, MC.slidePower)
                        dr:Set("Velocity", vel.Unit * math.min(pin, 5000))
                        MC.slidePin = MC.slidePin + 1
                    end
                    MC.slideSpeed = hs

                    if MC.slideHop and grounded and hs >= 26 and (now - MC.lastSlideHop) > 0.22 then
                        MC.lastSlideHop = now
                        crouchKey(mv, false)
                        MC.crouchHeld = false
                        local ok = pcall(function() mv:JumpReact(true) end)
                        if ok then
                            MC.bhopCount = MC.bhopCount + 1
                            pcall(function() mv.JumpHeldDown = false end)
                        end
                    end
                end
            elseif MC.slideArmed or MC.crouchHeld then
                MC.slideArmed = false
                MC.crouchHeld = false
                crouchKey(mv, false)
                clearDir(ac)
            end

            if MC.wallhop then
                if grounded then
                    MC.airJumped = false
                    if not wantBhop and (now - MC.lastJump) > 0.15 then
                        MC.lastJump = now
                        pcall(function() mv:JumpReact(true) end)
                        pcall(function() mv.JumpHeldDown = false end)
                    end
                elseif not MC.airJumped and v.Y < 8 then
                    local ok = pcall(function() mv:JumpReact(true) end)
                    if ok then
                        MC.airJumped = true
                        MC.djCount = MC.djCount + 1
                        local vy = hrp.AssemblyLinearVelocity.Y
                        if vy > MC.djVy then MC.djVy = vy end
                        pcall(function() mv.JumpHeldDown = false end)
                    end
                end
            end

            if MC.spam then
                if (now - MC.spamLast) >= 0.075 then
                    MC.spamLast = now
                    local ok = pcall(function() mv:JumpReact(true) end)
                    if ok then MC.spamCount = MC.spamCount + 1 end
                    pcall(function() mv.JumpHeldDown = false end)
                end
            end

            if anyMacroLoop() or MC.edash then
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

        local edashBox = section(tab, "E-Dash Macro (Momentum + Emote Cancel)", true)
        local MC_CHK = {} :: { [string]: any }
        local _, edashW = chk(edashBox, {
            Label = "Enable E-Dash hotkey (redirects momentum to camera)",
            Value = MC.edash,
            Callback = function(_, v)
                if S.muting then return end
                MC.edash = v and true or false
                say("e-dash hotkey " .. (MC.edash and "on" or "off"))
            end,
        })
        local edRow = hbox(edashBox, 26, 6)
        local edKeyBtn = btnIn(edRow, tab, {
            Text = "Key: " .. EDASH_KEYS[MC.edashKeyIdx].name,
            Size = UDim2.fromOffset(115, 26),
            LayoutOrder = 1,
            Callback = function()
                MC.edashKeyIdx = (MC.edashKeyIdx % #EDASH_KEYS) + 1
                local k = EDASH_KEYS[MC.edashKeyIdx]
                pcall(function() edKeyBtn.Text = "Key: " .. k.name end)
                say("e-dash key: " .. k.name)
            end,
        })
        local edSlotBtn = btnIn(edRow, tab, {
            Text = "Emote: Off",
            Size = UDim2.fromOffset(115, 26),
            LayoutOrder = 2,
            Callback = function()
                MC.edashSlot = (MC.edashSlot + 1) % 7
                local txt = MC.edashSlot == 0 and "Emote: Off" or ("Emote: Slot " .. tostring(MC.edashSlot))
                pcall(function() edSlotBtn.Text = txt end)
                say("e-dash emote flash: " .. txt)
            end,
        })
        btnIn(edRow, tab, {
            Text = "Dash now",
            Size = UDim2.fromOffset(95, 26),
            LayoutOrder = 3,
            Callback = function()
                local ok, why = triggerEDash()
                say("e-dash: " .. tostring(why), ok and "info" or "warn")
            end,
        })
        chk(edashBox, {
            Label = "Auto-hop on E-Dash (jump burst into air)",
            Value = MC.edashHop,
            Callback = function(_, v) MC.edashHop = v and true or false end,
        })
        sld(edashBox, {
            Label = "E-Dash power (velocity floor)",
            Value = MC.edashPower,
            MinValue = 2400,
            MaxValue = 5500,
            Format = "%.0f",
            Callback = function(_, v) MC.edashPower = math.floor(v + 0.5) end,
        })

        local macroBox = section(tab, "Traversal macros (off by default)", true)
        local _, setMacroStatus = textLabel(macroBox, "-")
        local _, setMacroStat = textLabel(macroBox, "-")

        local _, holdBhopW = chk(macroBox, {
            Label = "Hold-Space Bhop - hold Space to bhop cleanly",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.holdBhop = v and true or false
                if v then MC.bhopCount, MC.bhopPeak = 0, 0 end
                say("hold-space bhop " .. (MC.holdBhop and "on" or "off"))
            end,
        })
        local _, bhopW = chk(macroBox, {
            Label = "Auto Bhop - jump on every landing (always on)",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.bhop = v and true or false
                if v then MC.bhopCount, MC.bhopPeak = 0, 0 end
                say("macro bhop " .. (MC.bhop and "on" or "off"))
            end,
        })
        local _, slideW = chk(macroBox, {
            Label = "Infinite Slide - keep slide speed (hotkey: X)",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.slide = v and true or false
                if v then
                    MC.slidePin, MC.slideSpeed = 0, 0
                else
                    MC.slideArmed = false
                    MC.crouchHeld = false
                    MC.slidePin, MC.slideSpeed = 0, 0
                    local _, mv, _, _, ac = mvRig()
                    if mv then crouchKey(mv, false) end
                    clearDir(ac)
                end
                say("macro slide " .. (MC.slide and "on" or "off"))
            end,
        })
        local _, slideHopW = chk(macroBox, {
            Label = "Auto Slide-Hop / Bounce - chain slide + jump",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.slideHop = v and true or false
                if not v and not MC.slide then
                    MC.slideArmed = false
                    MC.crouchHeld = false
                    local _, mv, _, _, ac = mvRig()
                    if mv then crouchKey(mv, false) end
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
            Label = "Slide boost speed",
            Value = MC.slidePower,
            MinValue = 3000,
            MaxValue = 5000,
            Format = "%.0f",
            Callback = function(_, v) MC.slidePower = math.floor(v + 0.5) end,
        })
        local _, wallhopW = chk(macroBox, {
            Label = "Auto Jump 2 (wallhop) - second jump in mid-air",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.wallhop = v and true or false
                if not v then MC.airJumped = false end
                say("macro jump2 " .. (MC.wallhop and "on" or "off"))
            end,
        })
        local _, spamW = chk(macroBox, {
            Label = "Spam Jump - jump every 75ms",
            Value = false,
            Callback = function(_, v)
                if S.muting then return end
                MC.spam = v and true or false
                if v then MC.spamCount, MC.spamLast = 0, 0 end
                say("macro spam jump " .. (MC.spam and "on" or "off"))
            end,
        })
        MC_CHK.edash = edashW
        MC_CHK.holdBhop = holdBhopW
        MC_CHK.bhop = bhopW
        MC_CHK.slide = slideW
        MC_CHK.slideHop = slideHopW
        MC_CHK.wallhop = wallhopW
        MC_CHK.spam = spamW
        S.macroChk = MC_CHK

        btn(macroBox, {
            Text = "Stop all macros (B)",
            Size = UDim2.fromOffset(165, 26),
            Callback = function()
                macroStop("stopped manually")
                say("macro: all off")
            end,
        })

        local msBox = section(tab, "Movement stats tuning (MoveStats)", true)
        local _, chkNativeBhop = chk(msBox, {
            Label = "Native Frictionless Bhop (BhopEnabled)",
            Value = MS.bhopNative,
            Callback = function(_, v)
                if S.muting then return end
                MS.bhopNative = v and true or false
                applyMoveStats(false)
            end,
        })
        local _, chkNoEmoteSlow = chk(msBox, {
            Label = "No Emote Slowdown (keep 100% speed while emoting)",
            Value = MS.noEmoteSlow,
            Callback = function(_, v)
                if S.muting then return end
                MS.noEmoteSlow = v and true or false
                applyMoveStats(false)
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
        MS_CHK.bhopNative = chkNativeBhop
        MS_CHK.noEmoteSlow = chkNoEmoteSlow
        S.moveStatsChk = MS_CHK
        S.moveStatsApply = applyMoveStats
        S.moveStatsReset = resetMoveStats

        conn(UserInputService.InputBegan:Connect(function(input, processed)
            if processed or UserInputService:GetFocusedTextBox() then return end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
                or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
                return
            end
            local kc = input.KeyCode
            local edKey = EDASH_KEYS[MC.edashKeyIdx]
            if MC.edash and edKey and kc == edKey.code then
                triggerEDash()
                return
            end
            if kc == Enum.KeyCode.X and (not edKey or edKey.code ~= Enum.KeyCode.X) then
                MC.slide = not MC.slide
                setTicked(slideW, MC.slide)
                if not MC.slide and not MC.slideHop then
                    MC.slideArmed = false
                    MC.crouchHeld = false
                    local _, mv, _, _, ac = mvRig()
                    if mv then crouchKey(mv, false) end
                    clearDir(ac)
                end
                say("macro slide " .. (MC.slide and "on" or "off"))
                return
            end
            if kc == Enum.KeyCode.B and (anyMacroLoop() or MC.edash) then
                macroStop("hotkey B")
                say("macro: all off")
            end
        end))

        local macroSeen = {}
        local function macroSet(setter, key, text)
            if macroSeen[key] == text then return end
            macroSeen[key] = text
            if setter then setter(text) end
        end

        local mvFrame = rawContainer(tab)
        local mvSeen = {}
        local function setOnce(setter, key, text)
            if mvSeen[key] == text then return end
            mvSeen[key] = text
            if setter then setter(text) end
        end

        local function refreshMove(force)
            if not force and mvFrame and not mvFrame.Visible then return end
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
                local ok, v = pcall(function() return lc.DataRegistry:Get("State") end)
                if ok then state = tostring(v) end
            end
            local speedText = string.format("%.0f studs/s", speed)
            setOnce(setMvSpeed, "speed", speedText)
            setOnce(setMvLive, "live", string.format(
                "state %s   %s   rig %s   %s",
                state,
                speedText,
                rig and "yes" or "no",
                base and string.format("jump %s x%s", tostring(base.JumpHeight), tostring(base.JumpSpeedMultiplier)) or ""
            ))
            setOnce(setMvBase, "base", base and string.format(
                "BaseStats: Speed %s  AirStrafe %s  Friction %s  RunDeaccel %s  JumpCap %s  BhopEnabled %s",
                tostring(base.Speed), tostring(base.AirStrafeAcceleration), tostring(base.Friction),
                tostring(base.RunDeaccel), tostring(base.JumpCap), tostring(base.BhopEnabled)
            ) or "BaseStats not in the tree yet")
        end

        local function refreshMacro()
            local lc, mv, _, hrp = mvRig()
            local state, hs = "-", 0
            if lc and mv and hrp then
                state = tostring(mv.State)
                local v = hrp.AssemblyLinearVelocity
                hs = math.sqrt(v.X * v.X + v.Z * v.Z)
            end
            local function flag(on)
                return on and "ON" or "off"
            end
            macroSet(setMacroStatus, "status", string.format(
                "edash %s   bhop %s   slide %s   hop %s   %s   %.0f studs/s",
                flag(MC.edash), flag(MC.bhop or MC.holdBhop), flag(MC.slide), flag(MC.slideHop),
                state, hs
            ))
            macroSet(setMacroStat, "stat", string.format(
                "edash %dx   bhop %d peak %.0f   slide pin %d @%.0f   jump2 %dx   spam %d",
                MC.edashCount, MC.bhopCount, MC.bhopPeak, MC.slidePin, MC.slideSpeed,
                MC.djCount, MC.spamCount
            ))
        end

        S.macroStop = macroStop
        S.macroRefresh = refreshMacro
        S.moveRefresh = refreshMove
        S.edashSyncBtns = function()
            local k = EDASH_KEYS[MC.edashKeyIdx] or EDASH_KEYS[1]
            pcall(function() edKeyBtn.Text = "Key: " .. k.name end)
            local txt = MC.edashSlot == 0 and "Emote: Off" or ("Emote: Slot " .. tostring(MC.edashSlot))
            pcall(function() edSlotBtn.Text = txt end)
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
        textLabelIn = textLabelIn,
        order = order,
        rawContainer = rawContainer,
        setTicked = setTicked,
    })
end

Shell.about(T.About, {
    game = "Evade",
    tagline = "Emote, loadout and cosmetic changer for Evade.",
    build = "NSMW hub v1  |  loader build",
    what = {
        "Emotes play through the game's local path, including ids you do not own.",
        "Carry previews drive the game's own carry class: carrier or carried pose, with an optional player hung on the carrier model.",
        "Loadout writes slots 1-6 through the game's own Equip remote and verifies the result.",
        "Cosmetics clone onto the rig with RigService.AddCosmetics.",
        "Inventory unlock-all rewrites the local owned bitfield; Restore puts the snapshot back.",
        "Visuals adds client-side ESP (Nextbots, Downed, Players, Collectables), Fullbright, No Fog and FOV override.",
        "Automation re-applies an emote on a timer, and Movement has the traversal macros.",
    },
    notes = {
        "The visible body is workspace.Rigs[yourName], not Player.Character.",
        "Local plays are client-side only: other players see your normal animation.",
        "Server emotes only accept equipped slots 1-6 while the rig is not ragdolled.",
        "Slots 7-12 are locked behind a purchase, so only 1-6 are offered.",
        "Cosmetics and unlock-all never change server state.",
        "Carry is local too: a hung player's rig is bound on your screen and snaps back on Stop.",
        "A carry picked in the game's own menu only shows up once the hub mirrors it onto your character; the slot alone is not what the game plays.",
        "A local emote ends on the game's own states (knock, ragdoll, carried); the game itself never stops a handle it did not create.",
    },
    controls = "Ctrl+U  window",
})

local function refreshStatus()
    local lc = localChar()
    local rig = rigModel()
    local lo = loadout()
    local slots = 0
    if lo then
        for i = 1, 6 do
            if tonumber(lo["EmoteSlot_" .. tostring(i)]) then slots = slots + 1 end
        end
    end
    S.slotCount = slots
    local state = "-"
    if lc then
        local ok, v = pcall(function() return lc.DataRegistry:Get("State") end)
        if ok then state = tostring(v) end
    end
    local rag = "-"
    if rig then rag = isRagdolled() and "yes" or "no" end
    setStatus(string.format(
        "in round %s   rig %s   ragdoll %s   state %s",
        lc and "yes" or "no",
        rig and "yes" or "no",
        rag,
        state
    ))
    setStatus2(string.format(
        "playing %s   plays %d   slots %d/6   owned %d",
        S.currentName,
        S.playCount,
        slots,
        (function()
            local n = 0
            for _ in pairs(S.ownedSet or {}) do n = n + 1 end
            return n
        end)()
    ))
    if S.lastError ~= "" then
        setHint("last error: " .. S.lastError)
    else
        setHint("Ctrl+U  window      " .. (#(S.emoteList or {}) .. " emotes in registry"))
    end
end

local function refreshSlots()
    local lo = loadout()
    local byId = S.emoteById or {}
    for i = 1, 6 do
        local b = UI.slotBtns[i]
        if b then
            local id = lo and tonumber(lo["EmoteSlot_" .. tostring(i)])
            local name = id and (byId[id] and byId[id].name or tostring(id)) or "empty"
            local text = tostring(i) .. " · " .. name
            pcall(function() b.Text = text end)
            local active = S.assignSlot == i
            pcall(function()
                b.TextColor3 = active and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
            end)
        end
    end
    if UI.playModeBtn then
        local active = S.assignSlot == 0
        pcall(function()
            UI.playModeBtn.TextColor3 = active and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
        end)
    end
    if S.assignSlot > 0 then
        setSlotHint("click an emote to write slot " .. tostring(S.assignSlot))
    else
        setSlotHint("no slot selected - clicking an emote plays it")
    end
end

local function refreshAuto()
    setAutoStatus(string.format(
        "idle emote %s   every %ds   last %s",
        S.autoIdle and "on" or "off",
        S.autoEvery,
        S.lastPlay
    ))
    setAutoCount(string.format("plays %d   errors %d", S.playCount, S.lastError ~= "" and 1 or 0))
    setRagStatus(string.format(
        "ragdoll now %s   auto clear %s",
        isRagdolled() and "yes" or "no",
        S.autoFixRag and "on" or "off"
    ))
    setKey("Ctrl+U  show / hide")
end

local function refreshCos()
    local rig = rigModel()
    local worn = cosWornCount()
    local names = cosWornNames()
    local shown = #names > 3 and (table.concat({ names[1], names[2], names[3] }, ", ") .. ", +" .. tostring(#names - 3))
        or table.concat(names, ", ")
    if shown == "" then shown = "nothing worn" end
    setCosWorn(shown)
    setCosStatus(string.format(
        "in round %s   rig %s   worn %d   last %s",
        localChar() and "yes" or "no",
        rig and "yes" or "no",
        worn,
        S.cosLast
    ))
    local ownedCount = 0
    local list = S.cosList or {}
    for _, e in ipairs(list) do
        if isOwned(e.id) then ownedCount = ownedCount + 1 end
    end
    setCosStatus2(string.format(
        "%s   owned %d of %d   %s",
        S.cosKind,
        ownedCount,
        #list,
        S.cosError ~= "" and ("last error: " .. S.cosError) or "click an item to wear it"
    ))
    for i, k in ipairs(COS_KINDS) do
        local b = kindBtns[i]
        if b then
            pcall(function()
                b.TextColor3 = (S.cosKind == k.key)
                    and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
            end)
        end
    end
    renderWorn()
end

local function refreshCarry()
    local list = S.carryList or carryItems()
    local rig = carryRig()
    setCarryStatus(string.format(
        "in round %s   rig %s   %s   playing %s",
        localChar() and "yes" or "no",
        rig and "yes" or "no",
        (S.carryMode == "carried") and "carried pose" or "carry pose",
        S.carryCurrentName
    ))
    local lc = localChar()
    local charId = "-"
    if lc and type(lc.DataRegistry) == "table" then
        local okC, v = pcall(function() return lc.DataRegistry:Get("CarryItem") end)
        if okC and v ~= nil then charId = tostring(v) end
    end
    setCarryHint(string.format(
        "%d carries   %s   char %s   %s",
        #list,
        S.carrySlotWrote and ("slot " .. tostring(S.carrySlotWrote)) or "slot untouched",
        charId,
        S.carryError ~= "" and ("last error: " .. S.carryError) or "click a carry to play it"
    ))
    if carryCarrierBtn then
        pcall(function()
            carryCarrierBtn.TextColor3 = (S.carryMode == "carry")
                and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
        end)
    end
    if carryCarriedBtn then
        pcall(function()
            carryCarriedBtn.TextColor3 = (S.carryMode == "carried")
                and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
        end)
    end
end

local function refreshInv()
    local live = 0
    if Inventory then
        local ok, ids = pcall(function() return Inventory:OwnedIds() end)
        if ok and type(ids) == "table" then live = #ids end
    end
    local real = 0
    if S.unlockBase then real = #invBits(S.unlockBase) end
    setInvStatus(string.format(
        "spoof %s   shown owned %d   real owned %s",
        S.unlockOn and "on" or "off",
        live,
        S.unlockOn and tostring(real) or tostring(live)
    ))
    setInvStatus2(S.unlockOn
        and "registry shown as owned - local only; Equip is still the server's call"
        or "real inventory - nothing spoofed")
    setInvCount(S.unlockOn and (tostring(S.unlockCount) .. " ids") or (tostring(live) .. " ids"))
    local touched = 0
    local lo = loadout()
    if lo then
        for _, v in pairs(lo) do
            if v then touched = touched + 1 end
        end
    end
    setEqStatus(string.format(
        "slots %d filled   %s",
        touched,
        S.equipTouched and "hub has written the buffer (local)" or "untouched"
    ))
    pcall(function()
        if invUnlockBtn then
            invUnlockBtn.TextColor3 = S.unlockOn and Color3.fromRGB(140, 240, 170) or Color3.fromRGB(235, 235, 235)
        end
    end)
end

local function fitBodyScroll()
    Shell.fit(Window)
end
S.fitBodyScroll = fitBodyScroll

local function refreshAll()
    pcall(refreshStatus)
    pcall(refreshSlots)
    pcall(refreshAuto)
    if S.extrasRefresh then pcall(S.extrasRefresh) end
    pcall(carryRegSync)
    pcall(refreshCarry)
    pcall(refreshCos)
    pcall(refreshInv)
    if S.visRefresh then pcall(S.visRefresh) end
    if S.moveRefresh then pcall(S.moveRefresh) end
    if S.macroRefresh then pcall(S.macroRefresh) end
    if S.pendingRender then pcall(renderGrid) end
    if S.carryPendingRender then pcall(renderCarryGrid) end
    if S.cosPendingRender then pcall(renderCosGrid) end
    pcall(fitBodyScroll)
end

S.refreshAll = refreshAll
S.refreshSoon = function()
    task.delay(0, function()
        if alive() then pcall(refreshAll) end
    end)
end

S.resetLayout = function()
    local win = S.window
    if not win then return end
    pcall(function()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
        local w = math.min(680, vp.X - 40)
        local h = math.min(585, vp.Y - 40)
        win:SetSize(UDim2.fromOffset(w, h))
        win:SetPosition(UDim2.fromOffset(math.max(20, math.floor((vp.X - w) / 2)),
            math.max(20, math.floor((vp.Y - h) / 2))))
        win:SetOpen(true)
        win:SetVisible(true)
    end)
end

S.setWindowVisible = function(v)
    S.windowVisible = v and true or false
    local win = S.window
    if win then
        pcall(function()
            if S.windowVisible and not win.Open then win:SetOpen(true) end
            win:SetVisible(S.windowVisible)
        end)
    end
    return S.windowVisible
end
S.toggleWindow = function() return S.setWindowVisible(not S.windowVisible) end

do
    local seen = {}
    for _, tab in pairs(T) do
        local box = containerOf(tab)
        if box and not seen[box] then
            seen[box] = true
            local i = 0
            for _, ch in ipairs(box:GetChildren()) do
                if ch:IsA("GuiObject") then
                    i = i + 1
                    pcall(function() ch.LayoutOrder = i end)
                end
            end
        end
    end
end

Shell.tabs(Window, {
    { name = "Emotes",     tab = T.Emotes },
    { name = "Carry",      tab = T.Carry },
    { name = "Cosmetics",  tab = T.Cos },
    { name = "Inventory",  tab = T.Inv },
    { name = "Visuals",    tab = T.Vis },
    { name = "Automation", tab = T.Auto },
    { name = "Movement",   tab = T.Move },
    { name = "About",      tab = T.About },
}, Layout)
end

buildUI()
BUILDING = false

S.windowVisible = true
pcall(function()
    Window:SetOpen(true, true)
    Window:SetVisible(true)
end)

ensureIndex()
refreshOwned()
pcall(cosIndex, S.cosKind)
if S.loadConfig then pcall(S.loadConfig, true) end
pcall(function() S.refreshAll() end)

pcall(function()
    local body = Window.Window.Content.Body
    conn(body.ChildAdded:Connect(function()
        task.delay(0, function() pcall(S.fitBodyScroll) end)
    end))
    for _, child in ipairs(body:GetChildren()) do
        if child:IsA("GuiObject") then
            conn(child:GetPropertyChangedSignal("Visible"):Connect(function()
                task.delay(0, function() pcall(S.fitBodyScroll) end)
            end))
        end
    end
end)

S.teardown = function()
    S.dead = true
    pcall(function() if S.macroStop then S.macroStop("reload") end end)
    pcall(function() if S.moveStatsReset then S.moveStatsReset() end end)
    pcall(function() if S.visReset then S.visReset() end end)
    pcall(stopEmote)
    pcall(stopCarry)
    pcall(restoreCarrySlot)
    pcall(carryRegRestore)
    pcall(cosClearAll)

    pcall(equipRestore)
    pcall(skinRestore)
    pcall(function()
        S.tagText, S.nameHooks, S.nameLast = "", {}, ""
        nameTextPatch()
    end)
    pcall(function()
        S.rowTag = nil
        rowTagPatch()
        nameTagApply()
    end)
    if S.unlockOn then pcall(invRestore) end
    if S.equipHook then
        pcall(function()
            local mt = getrawmetatable(game)
            setreadonly(mt, false)
            mt.__namecall = S.equipHook
            setreadonly(mt, true)
        end)
        S.equipHook = nil
    end
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    if S.window and S.window.Remove then pcall(function() S.window:Remove() end) end
end

conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    local held = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    if not held then return end
    if input.KeyCode == Enum.KeyCode.U then
        S.toggleWindow()
    end
end))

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
            if S.visStepEsp then pcall(S.visStepEsp) end
            task.wait(0.08)
        else
            if S.vis and S.vis.gui and S.visDropGui then pcall(S.visDropGui) end
            task.wait(0.25)
        end
    end
end)

conn(LP.Idled:Connect(function()
    local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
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
            if S.unlockOn then pcall(invWatch) end
            pcall(equipWatch)
            pcall(emoteRegSync)
            pcall(skinWatch)
            pcall(cosWatch)
            pcall(nameTextPatch)
            pcall(nameTagApply)
            pcall(rowTagPatch)
            if S.vis and (S.vis.fullbright or S.vis.noFog) and S.visApplyLighting then
                pcall(S.visApplyLighting)
            end
            if S.vis and S.vis.fovEnabled and S.visApplyFov then
                pcall(S.visApplyFov)
            end
        end
    end
end)

loop(function()
    while alive() do
        task.wait(2)
        if alive() then
            pcall(parkUI)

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
                local okState, state = pcall(function() return lc.DataRegistry:Get("State") end)
                local still = h.MoveDirection.Magnitude < 0.1
                local free = rig:GetAttribute("RagdollJointed") ~= true
                if okState and tostring(state) == "Idle" and still and free
                    and (os.clock() - S.lastAutoAt) >= S.autoEvery then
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
    carryList = function() return carryItems() end,
    moveRefresh = function() return S.moveRefresh(true) end,
    visRefresh = function() return S.visRefresh(true) end,
    visReset = function() return S.visReset() end,
    visState = S.vis,
    triggerEDash = function() if S.triggerEDash then return S.triggerEDash() end return false, "unavailable" end,
    moveStatsReset = function() if S.moveStatsReset then return S.moveStatsReset() end end,
    saveConfig = function() if S.saveConfig then return S.saveConfig() end return false, "unavailable" end,
    loadConfig = function() if S.loadConfig then return S.loadConfig(false) end return false, "unavailable" end,
    claimDaily = function() if S.claimDaily then return S.claimDaily() end return false, "unavailable" end,
    redeemCode = function(c) if S.redeemCode then return S.redeemCode(c) end return false, "unavailable" end,
    reviveNearest = function(d) if S.reviveNearest then return S.reviveNearest(d) end return false, "unavailable" end,
    carryNearest = function(d) if S.carryNearest then return S.carryNearest(d) end return false, "unavailable" end,
}

say("hub ready (" .. tostring(#(S.emoteList or {})) .. " emotes, generation " .. tostring(MYGEN) .. ")")
return "NSMW EVADE: ready"
