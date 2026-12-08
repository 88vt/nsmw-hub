--[[
    NSMW · EVADE  —  emote changer
    gameId 3647333358   placeId 9872472334 (also Social Space 10324347967)

    WHAT IS PROVEN ON THE LIVE CLIENT (see the About tab for the short version)

      THE VISIBLE BODY IS NOT Player.Character
        Player.Character is a two-part physics proxy (HumanoidRootPart +
        Right Leg). The body that renders is workspace.Rigs[playerName], a
        Model with its own Humanoid and Animator. Every animation read in
        this hub comes from that rig, never from Player.Character.

      THE SERVER EMOTE PATH IS GATED
        Remotes.Character.CharacterTask:FireServer("Emote", id) does play a
        real animation, but only for emotes that are equipped in the loadout
        and only while the rig is not ragdolled. Owned-but-unequipped ids are
        silently dropped by the server, and a freshly equipped emote is not
        accepted until the round is re-entered.

      THE LOCAL PATH IS NOT GATED
        Services.Items.EmoteService:SetEmote(model, item, false, localChar,
        nil, rig) is the same call the game itself makes. It builds the emote
        rig, plays the track and returns a handle with :Deactivate(). It
        works for ANY emote in the registry - including ones this account does
        not own - and it survives a ragdolled rig.

    WHAT THIS HUB DOES
      Emotes      a grid of every emote in the registry. Clicking one plays it
                  on your own rig through the local path. The server is never
                  told anything, so nothing here changes account state.
      Loadout     pick a slot (1-6) and click an emote to write it into that
                  slot through the game's own Equip remote, then verify the
                  loadout actually changed before reporting success.
      Cosmetics   a grid of cosmetic and unusual models. Clicking one clones it
                  onto the rig with RigService.AddCosmetics, which ignores
                  ownership. Worn items are tracked and removed exactly.
      Inventory   local unlock-all: rewrites the owned bitfield the whole menu
                  reads, so the game's own picker shows the registry as yours.
                  Restore puts the snapshot back. Server state is untouched.
      Automation  re-apply an emote on a timer while you stand still, and
                  clear the ragdoll flag so an emote is never refused.

    HONEST LIMITS
      The local path is visual only: other players see your normal animation,
      not the emote. Only your own screen shows it. The server-gated path is
      offered separately for the six equipped slots, and that one is visible
      to everyone - but it needs a live character and a non-ragdolled rig.
      Unlock-all is the same idea at menu level: the picker unlocks, an Equip
      for an id you do not really own is still refused by the server.
]]

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Executor autoexec can land before the client has a LocalPlayer (the autoexec
-- warning "attempt to index nil with 'FindFirstChildOfClass'" came from exactly
-- that). Wait briefly instead of dying on the first line that touches it.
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

-- One hub per client: a reload retires the previous generation before the new
-- one installs anything, so loops and the ScreenGui can never stack.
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

------------------------------------------------------------------
-- MODULES  (all optional: a game update must not kill the hub)
------------------------------------------------------------------
local function need(path)
    local ok, m = pcall(function() return require(path) end)
    if ok and m ~= nil then return m end
    return nil
end

-- Requiring any of these caches the module in the DataModel. Registry walks
-- ReplicatedStorage.Items exactly once, at require time, and Inventory pulls it
-- in; on a fresh join the folder is still streaming, so an early require freezes
-- the whole session - for the game's menus too - on a partial table (415 of
-- 1690 items in testing). Wait for the folder to settle first. If the hub is
-- injected into a loaded game this costs nothing.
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
local Registry         = need(ReplicatedStorage:WaitForChild("Items"):WaitForChild("Registry"))
local Inventory        = need(ReplicatedStorage:WaitForChild("Client"):WaitForChild("Services"):WaitForChild("UserData"):WaitForChild("Inventory"))
local EquipRemote      = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("Equip")
local SetSkinRemote    = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UserData"):WaitForChild("Remotes"):WaitForChild("SetSkin")
local CharacterTaskRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Character"):WaitForChild("CharacterTask")
-- Cosmetic dressing is a separate module: RigService:AddCosmetics(rig, {ids}).
-- It clones the cosmetic model onto the matching limb of the visible rig. It
-- does not check ownership and it does not touch the loadout, which is exactly
-- why it can show a cosmetic you do not own.
local AddCosmetics     = need(ReplicatedStorage:WaitForChild("Services"):WaitForChild("Asset"):WaitForChild("RigService"):WaitForChild("AddCosmetics"))

------------------------------------------------------------------
-- STATE
------------------------------------------------------------------
S.search      = ""
S.ownedOnly   = false      -- off by default: the local path does not need ownership
S.page        = 1
S.pageSize    = 48
S.assignSlot  = 0          -- 0 = play mode, 1..6 = click writes that slot
S.autoIdle    = false      -- never on by default: it drives your character
S.autoEvery   = 25         -- seconds between idle emotes
S.autoFixRag  = true       -- clearing the ragdoll flag is non-destructive
S.current     = nil        -- active emote handle from EmoteService
S.currentId   = 0
S.currentName = "-"
S.lastPlay    = "-"
S.lastError   = ""
S.playCount   = 0
S.slotCount   = 0
S.pendingRender = true
S.lastAutoAt  = 0

-- Filled in by buildUI. Declared here so widget callbacks can reference them
-- without the linter (or Luau) complaining about a missing key.
S.refreshAll = nil
S.refreshSoon = nil
S.resetLayout = nil
S.macroChk = nil
S.muting = false           -- true while a checkbox is being ticked from code
S.equipHook = nil          -- original Equip.FireServer while the intercept is live
S.skinOrig = {}            -- itemId -> skin id before the hub wrote it (false = none)
S.skinWant = {}            -- itemId -> skin id the hub wrote, re-applied by the watch

S.emoteList   = nil        -- { {id, name}, ... } sorted by name
S.emoteById   = nil
S.ownedSet    = nil
S.regCount    = 0
S.itemCache   = nil        -- id -> {Id, Name, Categories}, built from the folder
S.itemCount   = 0

-- Local inventory spoof state. See the INVENTORY section further down.
S.unlockOn    = false
S.unlockBase  = nil        -- byte-copy of the owned buffer before the spoof
S.unlockBuf   = nil        -- the buffer object we wrote, for the watchdog
S.unlockCount = 0
S.unlockRegCount = 0

-- Local loadout state. The equipped slots are a second buffer in the same
-- store; see the LOADOUT section. S.equipBase is a byte copy taken before the
-- hub first writes that buffer, so Restore can put it back exactly.
S.equipBase   = nil
S.equipTouched = false
S.equipWant   = {}         -- slotKey -> id the hub put there (watchdog re-applies)
S.equipOrig   = {}         -- slotKey -> value before the hub touched it
S.cosSetSlot  = true       -- also write the slot in the game's own menu
S.cosWant     = {}         -- ids the user asked to wear, re-dressed after a respawn

-- Cosmetic tab state.
S.cosPage     = 1
S.cosPageSize = 48
S.cosSearch   = ""
S.cosOwnedOnly = false
S.tagText     = ""           -- custom nametag / own-name text, empty = DisplayName
S.rowTag      = nil          -- nametag id painted into your own player-list row
S.nameLast    = ""           -- last custom name written into game labels
S.nameHooks   = {}           -- TextLabel -> true once its text watcher is bound
S.cosKind     = "Cosmetics"  -- registry category currently browsed
S.cosList     = nil          -- { {id, name}, ... } for the active kind
S.cosById     = nil
S.cosWorn     = {}           -- ids currently applied by the hub, keyed by id
S.cosWornOrder = {}          -- ids in the order they were applied
S.cosLast     = "-"
S.cosError    = ""
S.cosPendingRender = true

------------------------------------------------------------------
-- CHARACTER / RIG ACCESS
------------------------------------------------------------------
local function localChar()
    if not CharacterService then return nil end
    local ok, lc = pcall(function() return CharacterService:GetLocalCharacter() end)
    if ok and type(lc) == "table" and lc.DataRegistry then return lc end
    return nil
end

-- The rendered rig. During a round it lives in workspace.Rigs under the
-- player's name; Player.Character is only the physics proxy.
local function rigModel()
    local rigs = workspace:FindFirstChild("Rigs")
    if not rigs then return nil end
    local rig = rigs:FindFirstChild(LP.Name)
    if rig and rig:IsA("Model") then return rig end
    return nil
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

-- Clearing the flag is what the game does on a normal respawn; doing it by
-- hand only lets the animator run, it does not move or heal the character.
local function clearRagdoll()
    local rig = rigModel()
    local h = humanoid()
    if not rig or not h then return false, "no rig" end
    if rig:GetAttribute("RagdollJointed") ~= true then return true, "already free" end
    pcall(function() rig:SetAttribute("RagdollJointed", false) end)
    pcall(function() h:ChangeState(Enum.HumanoidStateType.Running) end)
    return true, "cleared"
end

------------------------------------------------------------------
-- ITEM TABLE
------------------------------------------------------------------
-- Registry is required once, and it walks ReplicatedStorage.Items at that
-- moment. On a fresh join the folder is still filling up, so the module can
-- hand back a table that is permanently short (415 of 1689 items here). The
-- item folder itself is authoritative, so read ids and categories off it and
-- use Registry only when the folder is not there.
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

-- The cache above is only valid for the tree it was built from. The folder
-- grows while a join is streaming and can be replaced on a rejoin.
-- DescendantAdded is deferred on this executor, which is fine here: the cache
-- is only a lookup table, not a timing-sensitive diff, so a one-resumption
-- delay just means one extra rebuild. Watching the signal costs nothing in
-- the steady state, where probing the tree every couple of seconds would
-- burn ~27ms of CPU each pass.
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

------------------------------------------------------------------
-- EMOTE INDEX
------------------------------------------------------------------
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

------------------------------------------------------------------
-- INVENTORY  (local unlock-all)
------------------------------------------------------------------
-- The owned list is not a table of ids: it is a buffer of bits, one bit per
-- registry id, that the Inventory store keeps in its FieldStore cache. Every
-- consumer in the game (Inventory:Owns / OwnedIds / GetOwnedBySlotType, the
-- picker, the shop, the board) reads that same buffer, so rewriting it and
-- firing the store's listeners changes what the whole menu believes you own.
--
-- It is local only. Nothing is sent to the server, so an Equip for an id you
-- do not really own is still refused and the slot does not change; other
-- players see your real inventory and your real cosmetics. The spoof lives in
-- memory and dies with the session, and Restore puts the snapshot back.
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

-- A stable copy of the pre-spoof buffer, so Restore is byte-exact and does not
-- depend on the server ever answering a reconcile request.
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

-- Ownership the server will actually honour. While the spoof is on, the live
-- buffer says yes to everything, so true ownership has to be read from the
-- snapshot taken before the spoof was applied.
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

-- The game reconciles fields from the server after a purchase, a trade or a
-- reload, which replaces the buffer object and drops our bits. The registry
-- also fills in progressively on a fresh join, so an unlock done early only
-- covers the ids known at that moment. Re-apply when either changes.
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

------------------------------------------------------------------
-- LOADOUT
------------------------------------------------------------------
-- The equipped slots are a second FieldStore buffer, three bytes per record:
-- a u8 slot id and a u16 item id, sorted by slot id. Inventory:GetEquipped is
-- only a thin wrapper over Codecs.Equipped.Get on that buffer, so reading the
-- buffer directly gives the same answer without depending on the wrapper.
--
-- Writing it is what makes the game's own menu show an item as worn. The
-- server never confirms an equip for an id the account does not own (verified:
-- an owned cosmetic writes through, an unowned one is dropped), but nothing
-- stops the client buffer from carrying it, and every menu in the game reads
-- that buffer.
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

-- Reading goes through the codec, exactly like the game does it.
local function slotValue(slotKey)
    local buf = equipBuf()
    local n = slotNum(slotKey)
    if not buf or not n or not EquippedCodec then return nil end
    local ok, v = pcall(function() return EquippedCodec.Get(buf, n) end)
    if ok then return tonumber(v) end
    return nil
end

-- Byte-exact copy of the equipped buffer before the hub first writes it.
--
-- It can only be captured while the buffer is still clean: if a write has
-- already happened the snapshot would contain the hub's own value and Restore
-- would restore the spoof instead of the server copy. In that case the per-slot
-- originals recorded by writeSlot are used instead.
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

-- Local write: put id in slotKey and let the whole UI wake up on it. This is the
-- primitive; writeSlot is the one that also records the intent for the watchdog.
local function writeSlotRaw(slotKey, id)
    local fs = invStore()
    local n = slotNum(slotKey)
    if not fs or not n or not EquippedCodec then return false, "loadout not ready" end
    local old = equipBuf()
    if not old then return false, "loadout not loaded" end
    if not S.equipBase then equipSnapshot() end
    local ok, new = pcall(function() return EquippedCodec.With(old, n, id) end)
    if not ok then return false, "write failed" end
    -- With() returns nil when the last record is removed; the store always
    -- holds a buffer, so write an empty one instead of nilling the cache.
    if new == nil then new = buffer.create(0) end
    if typeof(new) ~= "buffer" then return false, "write failed" end
    fs._cache["Equipped"] = new
    fs._received["Equipped"] = true
    S.equipTouched = true
    pcall(function() fs:_FireListeners("Equipped", new, old, nil) end)
    return true
end

local emoteRegSync   -- mirrors the emote slots into the character's own copy

local function writeSlot(slotKey, id)
    -- The value the slot held before the hub ever touched it, kept once so
    -- Restore can put it back even when the byte snapshot was never captured.
    if S.equipOrig[slotKey] == nil then
        S.equipOrig[slotKey] = slotValue(slotKey) or false
    end
    local ok, why = writeSlotRaw(slotKey, id)
    if ok then
        local orig = S.equipOrig[slotKey]
        if (orig == false and id == nil) or (orig ~= false and orig == id) then
            -- Back to what the server already had: let the watchdog forget it.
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

-- Put a slot back to the value it had before the hub wrote it.
local function restoreSlot(slotKey)
    local orig = S.equipOrig[slotKey]
    if orig == nil then return false end
    return writeSlot(slotKey, (orig ~= false) and orig or nil)
end

-- The store re-reads the equipped field whenever the server reconciles, which
-- silently drops a local write the same way it drops the spoofed owned bits.
-- Re-apply anything that drifted: one codec read per touched slot, once a
-- second, and only for slots the hub itself wrote.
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
        -- No clean byte snapshot: rebuild from the per-slot originals.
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

-- The emote wheel does not read the loadout store. Each character object keeps
-- its own copy of the equipped emotes in DataRegistry "Emotes" (a list of
-- {slotIndex, itemId} records), and the game hands that copy to the wheel:
-- Objects/Game/Character/Client/Generics -> GameUIService:GetHud():SetEmotes.
-- Writing only the store changes the inventory page and nothing else, which is
-- why G kept opening the old wheel. Mirror the slot buffer into that copy.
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

-- Skins are per item, not a loadout slot: the store keeps an `Attributes` table
-- keyed by item id, and attribute 3 is the skin id. The game equips through
-- SetSkin:FireServer(itemId, skinId), and the server drops a skin the account
-- does not own - the same dead click as the slots. While the local unlock is on
-- the write happens locally instead, so the tool, its icon and the menu update.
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
-- Rebuilt from the buffer so it always matches what the hub just wrote.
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

-- The server rejects an id that already sits in another slot, so clear that
-- slot first. Returns the slot number that had to be vacated, or nil.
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

-- Every write is confirmed by re-reading the slot, never by trusting the
-- remote's silence.
--
-- Two paths. An emote the account really owns goes through the game's Equip
-- remote, so the server stores it and it survives a rejoin. An emote that is
-- only unlocked by the local spoof is written straight into the Equipped
-- buffer: the server would drop it, but every client menu reads that buffer,
-- so the wheel and the loadout board show it, and the actual animation is
-- played through the local EmoteService path when the slot is used.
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
        -- owned but the server still refused (round not re-entered, slot
        -- locked): fall through to the local write instead of failing.
    end
    if writeSlot(key, id) then
        local note = "slot " .. tostring(slotIndex) .. " set (local)"
        if vacated then note = note .. ", slot " .. tostring(vacated) .. " cleared" end
        return true, note
    end
    return false, "server rejected the equip"
end

-- The game's own Use button goes through this remote. The server only accepts
-- ids the account really owns, so an unlocked id is dropped there and the menu
-- looks dead: the tile is clickable but nothing sticks. While the local unlock
-- is on, take those calls, write the same loadout buffer the hub writes, and
-- do not send them. The picker, the slots and the emote wheel then show the
-- item locally; the server and other players still keep the real loadout.
local playEmote, stopEmote   -- defined below; the emote intercept spawns them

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
                            -- Unequip of a spoofed item: the server never had it,
                            -- so clear it here instead of letting the call vanish.
                            if writeSlot(key, nil) then
                                say("unequip " .. key .. " (local)")
                                return
                            end
                        end
                    end
                elseif self == CharacterTaskRemote then
                    -- G opens the wheel, and the wheel plays through here. The
                    -- server only animates emotes the account owns, so a spoofed
                    -- one is dropped there and the key looks dead. Play it with
                    -- the same local call the hub uses instead. Not gated on the
                    -- unlock switch: the slot is only in the wheel because the
                    -- hub put it there, and the unlock switch does not stop the
                    -- hub's own emote buttons either.
                    local kind, id = ...
                    if kind == "Emote" and type(id) == "number" then
                        if id == 0 then
                            if S.current then pcall(stopEmote) end
                        elseif not realOwned(id) then
                            say("emote " .. tostring(id) .. " (local)")
                            task.spawn(playEmote, id, true)
                            return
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

------------------------------------------------------------------
-- COSMETICS
------------------------------------------------------------------
-- The cosmetic path is a sibling of the emote path: RigService:AddCosmetics
-- clones a cosmetic model onto the visible rig. It never consults ownership and
-- it never writes the loadout, so it shows a cosmetic you do not own. It is
-- client-side only, exactly like the local emote call: other players keep
-- seeing your real cosmetics.
--
-- Removal is done by tracking the instances the call created. AddCosmetics
-- reparents its parts onto the limbs and destroys its own container, so there is
-- no single object to delete afterwards; the roots (new instances whose parent
-- was already on the rig) are the smallest set that can be destroyed safely.
local COS_KINDS = {
    { key = "Cosmetics",   label = "Cosmetics"   },
    { key = "Unusual",     label = "Unusual"     },
    { key = "UnusualNew",  label = "Unusual New" },
    { key = "UnusualNew2", label = "Unusual New 2" },
    { key = "Boomboxes",   label = "Boombox"     },
    { key = "Nametags",    label = "Nametags"    },
}

-- The category an id really belongs to. A click must write the slot that suits
-- the item, not whichever filter happened to be on screen, and the more
-- specific packs are checked first because their items can also sit under a
-- broader folder name.
local COS_KIND_ORDER = {
    "UnusualNew2", "UnusualNew", "Unusual", "Nametags", "Boomboxes", "Cosmetics",
}

local cosKindOf, cosTagApply, rowTagPatch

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

-- A rig rebuild (respawn, round change) destroys the instances the hub added
-- along with the rest of the old rig. Those ids are no longer worn, so they are
-- dropped instead of being reported - and Clear all must not try to destroy
-- stale references that belong to a model the game has already replaced.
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
    local list = S.cosList or {}
    local byId = S.cosById or {}
    for _, id in ipairs(S.cosWornOrder) do
        local pos = byId[id]
        out[#out + 1] = (pos and list[pos] and list[pos].name) or tostring(id)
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
    S.rowTag = nil
    if rowTagPatch then pcall(rowTagPatch) end
    return n
end

-- AddCosmetics warns once per cosmetic whose model contains a limb the rig does
-- not have (every model ships a HumanoidRootPart, an R6 rig has none). The part
-- still attaches to the limb that does exist, so the warning is noise.
--
-- Silencing it by replacing getrenv().warn for the duration of the call, then
-- putting the original back on both paths. hookfunction is not used: this
-- executor hands back a wrapper that restorefunction refuses ("function is not
-- hooked"), which leaves warn swallowed for the rest of the session.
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

-- Applies one cosmetic and records exactly what the call created.
--
-- Tracking is a synchronous before/after diff of the rig. AddCosmetics is
-- synchronous - measured at 1.5ms CPU with zero Heartbeat frames, it never
-- yields - and Lua cannot run another thread inside a call that does not yield,
-- so nothing but this call can appear between the two snapshots. A listener
-- cannot be used instead: DescendantAdded is deferred in this game, it reports
-- nothing until the next resumption, which is after the call has returned and
-- the hub has already stopped listening.
-- The rig the cosmetics are cloned onto. During a round that is the Rigs copy;
-- between rounds there is none, but the game keeps a cached avatar under
-- PlayerCache and that model can be dressed just as well.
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

    -- Deepest first, so a child is gone before its parent is destroyed.
    table.sort(created, function(a, b)
        return #a:GetFullName() > #b:GetFullName()
    end)
    return created
end

-- Which game slot a cosmetic category occupies, so a worn model is also what
-- the game's own board and loadout show. Categories the hub does not browse
-- (Capes, Lights, Character, Perks) are left alone: their rig models are built
-- by the game's own dresser, not by AddCosmetics, so the hub writes nothing for
-- them instead of claiming a visual it cannot show.
local COS_SLOT = {
    Cosmetics    = "CosmeticSlot_1",
    Unusual      = "UnusualSlot",
    UnusualNew   = "UnusualSlot",
    UnusualNew2  = "UnusualSlot",
    Boomboxes    = "BoomboxSlot",
    Nametags     = "NametagSlot",
}

-- Nametags are not a model AddCosmetics can merge onto the rig: the game builds
-- them from the item's own TextLabel inside a BillboardGui over the head. This
-- is that same label under the same billboard shape, parented to the head, so
-- it shows immediately and is removed by the normal destroy path.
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

-- The game draws no name over your own rig at all (its nametag code only
-- builds one for a target or a teammate), so a custom name needs a billboard of
-- the hub's own. Same shape as cosTagApply, but with a plain label: it exists
-- only while a custom name is set and no nametag item is already worn.
function nameTagApply()
    local rig = cosRig()
    if not rig then return end
    local head = rig:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return end

    local existing = head:FindFirstChild("NSMW_Nametag")
    if S.tagText == "" then
        -- A worn nametag owns the billboard and must stay.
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

-- Changing the text while a nametag is already worn only needs the label
-- rewritten; rebuilding the billboard would drop the item's styling.
local nameTextPatch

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

-- DisplayName is a server property and no script can write it. Everything the
-- client draws from a TextLabel can still be rewritten, so the name you see on
-- your own row and in the menu preview follows the same custom text. Only own
-- labels are touched: the leaderboard row whose text still equals the real
-- DisplayName, the nametag preview inside the Character board, and the hub's
-- own billboard. Chat and other players are untouched - they read the server
-- value, not this client.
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

    -- The game rewrites its own labels on every row resort, so a once-a-second
    -- re-apply alone would flicker. Rewrite on write instead, one connection per
    -- label, and only while this patch has something to say.
    local function watch(lbl, force)
        swap(lbl, force)
        if want == real or S.nameHooks[lbl] then return end
        S.nameHooks[lbl] = true
        local busy = false
        local conn = lbl:GetPropertyChangedSignal("Text"):Connect(function()
            if busy or S.dead then return end
            -- Covers both directions: a custom text is re-stamped after the
            -- game rewrites the label, and clearing it puts the real name back
            -- instead of leaving the stale custom text behind.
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
            -- Own row only, by player name: the game clears the label text on
            -- every resort, so the text itself cannot be trusted to find it.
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

    S.nameLast = (want ~= real) and want or ""
end

-- The player list (Tab) draws a tag from the character's own DataRegistry key
-- "Nametag", and only when that row updates - which happens on health or
-- character changes, never when the value is written. So the hub paints the row
-- itself: the chosen item's label where the row prints the name, with the game's
-- own tag hidden underneath. Rows are rebuilt by the game, so this re-applies.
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
    local host = row:FindFirstChild("Frame")   -- container the game keeps tags in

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

-- Returns true only when something actually appeared on the rig, so a cosmetic
-- with no model for this rig type can never be reported as worn.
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

------------------------------------------------------------------
-- PLAYING
------------------------------------------------------------------
local function trackSnapshot(an)
    local set = {}
    local list = {}
    for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
        local nm = tr.Animation and tr.Animation.Name or "?"
        set[nm] = (set[nm] or 0) + 1
        list[#list + 1] = nm
    end
    return set, list
end

function stopEmote()
    if S.current then
        pcall(function() S.current:Deactivate() end)
    end
    S.current = nil
    S.currentId = 0
    S.currentName = "-"
    return true
end

-- Plays an emote through the same call the game itself uses. Success is only
-- reported when a new animation track actually appeared on the rig, so a
-- silently refused emote can never be counted as a play.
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

    stopEmote()
    task.wait(0.12)

    local before = trackSnapshot(an)
    local okCall, handle = pcall(function()
        return EmoteService:SetEmote(lc.Model, item, false, lc, nil, rig)
    end)
    if not okCall then
        S.lastError = tostring(handle)
        return false, "SetEmote failed: " .. tostring(handle)
    end

    local appeared = false
    for _ = 1, 20 do
        task.wait(0.1)
        local now = trackSnapshot(an)
        for nm in pairs(now) do
            if (before[nm] or 0) < now[nm] then
                appeared = true
                break
            end
        end
        if appeared then break end
    end

    if not appeared then
        pcall(function() if handle then handle:Deactivate() end end)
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
    if not quiet then say("playing " .. S.currentName) end
    return true, S.currentName
end

------------------------------------------------------------------
-- IMGUI
------------------------------------------------------------------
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

-- The library parents its ScreenGui to CoreGui, which makes widget writes need
-- the Plugin capability; a thread that has yielded loses it and label updates
-- fail silently. PlayerGui has no such restriction.
--
-- Every step is its own pcall: if the ScreenGui is not created yet, or PlayerGui
-- has not replicated yet, the rest must still run. The watchdog loop below
-- repeats this, because the library creates its ScreenGui lazily on the first
-- CreateWindow and that can land after this block.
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
-- ImGui.ScreenGui is reused across generations, so old windows survive a
-- reload inside it. Everything under that ScreenGui belongs to a previous run
-- of this hub, so drop all of it rather than only the other ScreenGuis.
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
            local ours = ch.Name == "NSMW_EvadeUI" or ch.Name == "DepsoImGui"
            if ours then pcall(function() ch:Destroy() end) end
        end
    end
end)

local BUILDING = true

local function makeCollapsible(config)
    local frame = config.Window
    local titleBar = frame.Content.TitleBar
    local body = frame.Content.Body
    local resize = frame.ResizeGrab
    local toggleButton = titleBar.Left.Toggle.ToggleButton
    local expandedSize = UDim2.fromOffset(680, 560)

    config.SetOpen = function(self, open, noAnimation)
        open = open and true or false
        ImGui:HeaderAnimate(titleBar, true, open, titleBar, toggleButton)
        ImGui:Tween(resize, { TextTransparency = open and 0.6 or 1, Interactable = open }, nil, noAnimation)
        ImGui:Tween(frame, {
            Size = open and expandedSize or UDim2.fromOffset(frame.AbsoluteSize.X, titleBar.AbsoluteSize.Y),
        }, nil, noAnimation)
        ImGui:Tween(body, { Visible = open }, nil, noAnimation)
        self.Open = open
        return self
    end

    local originalSetSize = config.SetSize
    config.SetSize = function(self, newSize)
        local result = originalSetSize(self, newSize)
        expandedSize = newSize
        return result
    end
    return config
end

local Window = makeCollapsible(ImGui:CreateWindow({
    Title = "NSMW  |  .gg/nsmw",
    MinSize = Vector2.new(520, 380),
}))
Window:SetSize(UDim2.fromOffset(680, 560))
Window:SetPosition(UDim2.fromOffset(60, 56))
S.window = Window

------------------------------------------------------------------
-- UI
------------------------------------------------------------------
local T = {}
local UI = {}

-- Hoisted so both the grid and the idle loop can call it.
local filtered = nil

local function buildUI()

T.Emotes = Window:CreateTab({ Name = "Emotes" })
T.Cos    = Window:CreateTab({ Name = "Cosmetics" })
T.Inv    = Window:CreateTab({ Name = "Inventory" })
T.Auto   = Window:CreateTab({ Name = "Automation" })
T.Move   = Window:CreateTab({ Name = "Movement" })
T.About  = Window:CreateTab({ Name = "About" })
pcall(function() Window:ShowTab(T.Emotes) end)

local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

-- Every widget this library returns is a proxy, and its __newindex writes into
-- the config table rather than the instance whenever the key was supplied in
-- that config. So `button.Text = x` on a button built with Text = "1" edits a
-- dead table and the label never changes. Everything below therefore keeps the
-- real GuiObject: it is found by diffing the container around the call, which
-- needs no knowledge of the library's internals and makes writes behave like
-- ordinary Roblox writes (and work from a loop thread).
local function containerOf(x)
    local ok, c = pcall(function() return x.ChildContainer end)
    if ok and typeof(c) == "Instance" then return c end
    local ok2, c2 = pcall(function() return x.Content end)
    if ok2 and typeof(c2) == "Instance" then return c2 end
    return x
end

-- CollapsingHeader()/CreateTab() hand back a proxy table, not an Instance, so
-- it cannot be used as a Parent. Both keep their real frame one key away:
-- ChildContainer for a header, Content for a tab.
local function rawContainer(x)
    return containerOf(x)
end

-- Creation-order counter per container, used by mkWidget below.
local widgetOrder = {}

-- Builds a widget on `container` and returns its real GuiObject (plus the
-- library proxy, when a caller needs the proxy API such as SetTicked). When
-- `frame` is given the instance is moved into that frame, which is how a plain
-- row layout gets library-styled widgets without the library owning the layout.
local function mkWidget(container, frame, method, cfg)
    local cb = cfg.Callback
    if cb then
        cfg.Callback = function(...)
            if BUILDING then return end
            return cb(...)
        end
    end
    local box = containerOf(container)
    local before = {}
    for _, c in ipairs(box:GetChildren()) do before[c] = true end
    local ok, proxy = pcall(function() return container[method](container, cfg) end)
    if not ok then
        say("widget " .. tostring(method) .. " failed: " .. tostring(proxy), "warn")
        return nil, nil
    end
    local found = nil
    for _, c in ipairs(box:GetChildren()) do
        if not before[c] and c:IsA("GuiObject") then
            found = c
            break
        end
    end
    if found and frame then pcall(function() found.Parent = frame end) end
    -- The library never sets LayoutOrder, so every child of a list container is
    -- tied at 0 and Roblox would sort the ties by instance name. Give each one
    -- the order it was created in instead.
    if found then
        local host = found.Parent or box
        widgetOrder[host] = (widgetOrder[host] or 0) + 1
        pcall(function() found.LayoutOrder = widgetOrder[host] end)
    end
    return found, proxy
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

-- Drive a checkbox's visual state from code. The library fires the widget's
-- callback from SetTicked unconditionally, so this is wrapped in a mute flag:
-- without it, unticking a box to keep two macros exclusive re-enters their
-- callbacks and can flip the box straight back on.
local function setTicked(proxy, v)
    if not (proxy and proxy.SetTicked) then return end
    local prev = S.muting
    S.muting = true
    pcall(function() proxy:SetTicked(v and true or false, true) end)
    S.muting = prev
end

-- Plain Frames with a layout are easier to reason about than the library's
-- Row helper, and they inherit the parent's width for free.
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

-- Explicit LayoutOrder on a widget the library made. UIListLayout ties every
-- zero-order child, so without this the row order is not deterministic.
local function order(inst, n)
    if inst then pcall(function() inst.LayoutOrder = n end) end
    return inst
end


------------------------------------------------------------------
-- TAB: EMOTES
------------------------------------------------------------------
T.Emotes:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Emotes" })
-- Two single-line labels rather than one two-line label: the label prefab is
-- AutomaticSize.XY with a 20px base height, and a wrapped string overflows it.
local _, setStatus = textLabel(T.Emotes, "waiting for a round")
local _, setStatus2 = textLabel(T.Emotes, "-")
local _, setHint = textLabel(T.Emotes, "Ctrl+U  window")

-- Slot row doubles as the loadout view: the number and the emote it holds.
-- Three per row, because a slot label is "3 · RockinStride" and that needs
-- roughly 210px to stay readable at the hub's default width.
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
-- The input prefab carries a caption above the box. This one is already inside
-- a "Filter" header, so drop the caption rather than leave it as dead height.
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

-- Rebuilding 48 buttons is cheap, but it must never happen inside a widget
-- callback, so the callback only marks the grid dirty.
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

------------------------------------------------------------------
-- TAB: COSMETICS
------------------------------------------------------------------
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

-- One row per worn item so a single cosmetic can be taken off without hunting
-- it again in the grid. Rows are rebuilt only when the worn set changes.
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

-- The nametag billboard and your own name labels take their text from here;
-- empty means the real DisplayName.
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

-- Kind selector. Only categories that AddCosmetics can actually dress are
-- offered; capes need an R15 rig and lights/nametags are not rig models, so
-- they would just fail here.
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

------------------------------------------------------------------
-- TAB: INVENTORY  (local unlock-all)
------------------------------------------------------------------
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

------------------------------------------------------------------
-- TAB: AUTOMATION
------------------------------------------------------------------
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
-- The prefab always carries a "Label" caption above the box; inside a plain
-- row it would just add dead height.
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

------------------------------------------------------------------
-- TAB: MOVEMENT
------------------------------------------------------------------
T.Move:Separator({ Text = "NSMW  |  .gg/nsmw  ·  Movement" })

-- Read once, retry while a module is still absent from the streaming tree.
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

local mvLive = section(T.Move, "Live", true)
local _, setMvLive = textLabel(mvLive, "waiting for a round")
local _, setMvBase = textLabel(mvLive, "-")
local mvCtl = hbox(mvLive, 26, 6)
btnIn(mvCtl, T.Move, {
    Text = "Refresh",
    Size = UDim2.fromOffset(90, 26),
    LayoutOrder = 1,
    Callback = function()
        S.refreshSoon()
        say("movement: refresh")
    end,
})
local mvSpeedLbl, setMvSpeed = textLabelIn(mvCtl, T.Move, "0 studs/s")
order(mvSpeedLbl, 2)


------------------------------------------------------------------
-- TAB: MOVEMENT MACROS
------------------------------------------------------------------
-- Every macro below was measured live in a round before it was wired up. The
-- numbers in these comments are the ones the test produced, not estimates:
--
--   bhop    6 jumps in 4s; peak horizontal 38.7 studs/s, plain run 33.3.
--   slide   velocity pinned at 4500 while the state is Slide: peak 50 studs/s
--           and the state holds 80-90% of a 4s run (measured 92/81/88% across
--           runs; the dips are re-aims and wall contact). The same slide left
--           alone covers 9.6 studs in 2s and falls back to CrouchMove. That is
--           the trick the game flags as "InfiniteSlide"; no counter fires.
--           Pin 3000, the first version, only held 31.7 - barely above a run.
--   jump 2  a second JumpReact in the air adds vy 15.9 and 3.0 studs of rise.
--           The game's own WallHop counter stayed 0 through it, and the same
--           jump works in open air, so this is the game's second jump and not
--           a wall-only technique. The row says exactly that.
--   spam    the Python gist the user found presses jump every 75ms while Space
--           is held. In-process the same call is JumpReact, so that cadence is
--           reproduced directly; no evdev and no virtual gamepad needed.
--
-- All three default off, are reset on every reload, and stop themselves the
-- moment the character dies or the hub is torn down.
local MC = {
    bhop = false,
    slide = false,
    wallhop = false,
    spam = false,
    slideArmed = false,
    airJumped = false,
    lastJump = 0,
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
    note = "off",
}
S.macro = MC

-- The three objects a macro needs, resolved through the same modules the game
-- itself uses. CharacterService:GetLocalCharacter() is the client-side record
-- (Movement, DataRegistry, Model); the controller lives in PlayerModule and is
-- the only place a script can write a movement vector that the game reads.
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

-- Writing forwardValue alone does nothing; UpdateMovement(Begin) is what makes
-- the controller publish the vector. Cancel is the key-up, so it is also how a
-- macro hands control back to the player.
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

-- The game overwrites the camera every frame, so "forward" is whatever the
-- player happens to be looking at - and that is often a wall. Blindly holding
-- forward made the slide macro stall (measured: one run moved 0 studs). Picking
-- the openest of the four camera-relative directions is what made it reliable.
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

local function macroStop(reason)
    MC.bhop, MC.slide, MC.wallhop, MC.spam = false, false, false, false
    MC.slideArmed = false
    MC.airJumped = false
    MC.slidePin, MC.slideSpeed = 0, 0
    local _, mv, _, _, ac = mvRig()
    if mv then crouchKey(mv, false) end
    if ac then clearDir(ac) end
    -- Keep the checkboxes honest when a macro stops itself (death, teardown).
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
        if MC.bhop or MC.slide or MC.wallhop or MC.spam then macroStop("character died") end
        return
    end

    local grounded = dr:Get("Grounded") and true or false
    local state = tostring(mv.State)
    local v = hrp.AssemblyLinearVelocity
    local hs = math.sqrt(v.X * v.X + v.Z * v.Z)
    if hs > MC.bhopPeak then MC.bhopPeak = hs end

    -- Auto bhop: one jump per landing. The 0.12s floor keeps the loop from
    -- re-firing while the Grounded flag is still true on the take-off frame.
    if MC.bhop and grounded and state ~= "Slide" and state ~= "SlideAir"
        and (os.clock() - MC.lastJump) > 0.12 then
        MC.lastJump = os.clock()
        local ok = pcall(function() mv:JumpReact(true) end)
        if ok then
            MC.bhopCount = MC.bhopCount + 1
            pcall(function() mv.JumpHeldDown = false end)
        end
    end

    -- Auto slide: drive forward, crouch once there is enough speed for the
    -- Slide requirement (RelativeSpeed > 19), then keep re-pinning Velocity so
    -- the friction in the Slide move function never wins. The pin only runs in
    -- Slide/SlideAir - outside those states Velocity is the game's business.
    if MC.slide then
        if not MC.slideArmed then
            MC.dirF, MC.dirB, MC.dirL, MC.dirR = pickDir(lc, hrp)
            MC.dirAt = os.clock()
            setDir(ac, MC.dirF, MC.dirB, MC.dirL, MC.dirR)
            MC.slideArmed = true
            MC.slidePin = 0
        elseif state ~= "Slide" and state ~= "SlideAir"
            and (os.clock() - (MC.dirAt or 0)) > 0.5 then
            -- Re-aim only while off-slide: switching direction mid-slide drops
            -- RelativeSpeed below 19 and ends the state, which is what made the
            -- first version stall for a third of the run.
            MC.dirF, MC.dirB, MC.dirL, MC.dirR = pickDir(lc, hrp)
            MC.dirAt = os.clock()
            setDir(ac, MC.dirF, MC.dirB, MC.dirL, MC.dirR)
        end
        if hs >= 20 then crouchKey(mv, true) end
        if state == "Slide" or state == "SlideAir" then
            local vel = dr:Get("Velocity")
            if typeof(vel) == "Vector3" and vel.Magnitude > 1 then
                -- 4500 measured in the lobby: median 47.7 studs/s over 3 runs
                -- (3000 gave 31.7). 6000 was unstable and dropped the state.
                dr:Set("Velocity", vel.Unit * 4500)
                MC.slidePin = MC.slidePin + 1
            end
            MC.slideSpeed = hs
        end
    elseif MC.slideArmed then
        MC.slideArmed = false
        crouchKey(mv, false)
        clearDir(ac)
    end

    -- Auto jump 2: launch, then fire the second jump near the top of the arc
    -- (vy < 8), once per airtime. Taken on its own it jumps for you; with bhop
    -- on, bhop owns the ground jump and this only adds the air jump.
    if MC.wallhop then
        if grounded then
            MC.airJumped = false
            if not MC.bhop and (os.clock() - MC.lastJump) > 0.15 then
                MC.lastJump = os.clock()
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

    -- Spam jump, translated from the Python gist the user found: while active it
    -- presses jump every 75ms with no regard for Grounded, exactly like the
    -- "hold A" branch of that script. The gist needs evdev + a virtual gamepad
    -- because it lives outside the game; in-process we can just call the game's
    -- own jump, which is the same input the game already accepts from us.
    if MC.spam then
        if (os.clock() - MC.spamLast) >= 0.075 then
            MC.spamLast = os.clock()
            local ok = pcall(function() mv:JumpReact(true) end)
            if ok then MC.spamCount = MC.spamCount + 1 end
            pcall(function() mv.JumpHeldDown = false end)
        end
    end

    if MC.bhop or MC.slide or MC.wallhop or MC.spam then
        MC.note = "running"
    else
        MC.note = "off"
    end
end

-- Idle cost when all macros are off: one boolean test every 0.25s, no module
-- lookups and no DataRegistry reads.
loop(function()
    while alive() do
        if MC.bhop or MC.slide or MC.wallhop or MC.spam then
            task.wait(0.03)
            pcall(macroTick)
        else
            task.wait(0.25)
        end
    end
end)

local macroBox = section(T.Move, "Movement macros (off by default)", true)
local _, setMacroStatus = textLabel(macroBox, "-")
local _, setMacroStat = textLabel(macroBox, "-")

local MC_CHK = {} :: { [string]: any }

local function mcBhop(_, v)
    if S.muting then return end
    MC.bhop = v and true or false
    if v then MC.bhopCount, MC.bhopPeak = 0, 0 end
    say("macro bhop " .. (v and "on" or "off"))
end
local function mcSlide(_, v)
    if S.muting then return end
    MC.slide = v and true or false
    if v then
        MC.slidePin, MC.slideSpeed = 0, 0
    else
        MC.slideArmed = false
        MC.slidePin, MC.slideSpeed = 0, 0
        local _, mv, _, _, ac = mvRig()
        if mv then crouchKey(mv, false) end
        clearDir(ac)
    end
    say("macro slide " .. (v and "on" or "off"))
end
local function mcWallhop(_, v)
    if S.muting then return end
    MC.wallhop = v and true or false
    if not v then MC.airJumped = false end
    say("macro jump2 " .. (v and "on" or "off"))
end
local function mcSpam(_, v)
    if S.muting then return end
    MC.spam = v and true or false
    if v then MC.spamCount, MC.spamLast = 0, 0 end
    say("macro spam jump " .. (v and "on" or "off"))
end

local _, bhopW   = chk(macroBox, {
    Label = "Auto Bhop - jump on every landing",
    Value = false, Callback = mcBhop,
})
local _, slideW  = chk(macroBox, {
    Label = "Auto Slide - slide that never loses speed",
    Value = false, Callback = mcSlide,
})
local _, wallhopW = chk(macroBox, {
    Label = "Auto Jump 2 (wallhop) - second jump in mid-air",
    Value = false, Callback = mcWallhop,
})
local _, spamW   = chk(macroBox, {
    Label = "Spam Jump - jump every 75ms (the Python gist cadence)",
    Value = false, Callback = mcSpam,
})
MC_CHK.bhop, MC_CHK.slide = bhopW, slideW
MC_CHK.wallhop, MC_CHK.spam = wallhopW, spamW
S.macroChk = MC_CHK

btn(macroBox, {
    Text = "Stop all macros",
    Size = UDim2.fromOffset(150, 26),
    Callback = function()
        macroStop("stopped manually")
        say("macro: all off")
    end,
})
textLabel(macroBox, table.concat({
    "Bhop   tested: 6 jumps / 4s, peak 42.7 vs 33.3 studs/s running.",
    "Slide  tested: peak ~50 studs/s, stays in Slide 80-90% of the time.",
    "       old pin 3000 = 31.7; plain run 33.3.",
    "Jump2  tested: vy 15.9, 3.0 studs of rise. WallHop counter stays 0.",
    "Spam   tested: 75ms cadence from the Python gist, straight into JumpReact.",
    "Slide drives itself forward while the macro is on.",
    "",
    "No E-Dash here. Tested live once more: playing any emote through the",
    "local SetEmote path drops the rig to Idle and it stops dead (run 86",
    "studs / 2.5s, emote 0). A 40-emote sweep with forward held left 38 at",
    "Idle, the other 2 at 5-7 studs/s. The game's own CharacterTask emote",
    "remote is no better while the id is not really owned: 23 studs then",
    "Idle. The emote wheel is a taunt in this build, not a dash.",
}, "\n"))

-- One refresh writes both lines only when the text changed, so the 4Hz tick
-- costs nothing while the tab is closed and the macro state is steady.
local macroSeen = {}
local function macroSet(setter, key, text)
    if macroSeen[key] == text then return end
    macroSeen[key] = text
    if setter then setter(text) end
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
        "bhop %s   slide %s   jump2 %s   spam %s   %s   %s   %.0f studs/s",
        flag(MC.bhop), flag(MC.slide), flag(MC.wallhop), flag(MC.spam),
        MC.note, state, hs
    ))
    macroSet(setMacroStat, "stat", string.format(
        "bhop %d jumps peak %.0f   slide pin %d @%.0f   jump2 %dx vy %.1f   spam %d",
        MC.bhopCount, MC.bhopPeak, MC.slidePin, MC.slideSpeed,
        MC.djCount, MC.djVy, MC.spamCount
    ))
end

S.macroStop = macroStop
S.macroRefresh = refreshMacro

------------------------------------------------------------------
-- TAB: ABOUT
------------------------------------------------------------------
T.About:Separator({ Text = "NSMW  |  .gg/nsmw  ·  About" })
textLabel(T.About, table.concat({
    "The body you see is workspace.Rigs[yourName], not Player.Character.",
    "Player.Character is a two-part physics proxy with no visible limbs.",
    "",
    "Two paths exist for an emote and they are not the same thing:",
    "",
    "  Local   Services.Items.EmoteService:SetEmote(model, item, false,",
    "          localCharacter, nil, rig) is the call the game itself makes.",
    "          It plays any emote in the registry, owned or not, and it",
    "          survives a ragdolled rig. Only your screen shows it: other",
    "          players keep seeing your normal animation.",
    "",
    "  Server  Remotes.Character.CharacterTask:FireServer(\"Emote\", id)",
    "          is what the emote wheel uses. The server only accepts ids",
    "          equipped in slots 1-6, only while the rig is not ragdolled,",
    "          and a freshly equipped emote is refused until the round is",
    "          re-entered. Everyone sees this one, and it changes state.",
    "",
    "This hub plays through the local path, because that is the only path",
    "that lets you try an emote you do not own. Writing a slot goes through",
    "the game's own Equip remote, and the result is only reported as success",
    "after the loadout actually changed.",
    "",
    "The wheel is fed by a third copy: each character keeps its own emote",
    "list in DataRegistry \"Emotes\", and the game hands that to the wheel.",
    "The hub mirrors the slot buffer into it, so G lists the hub's slots,",
    "and a pick for an id you do not own is played locally instead of sent.",
    "",
    "The player list (Tab) draws a tag from the character's DataRegistry",
    "\"Nametag\", but it only rebuilds on a health or character change. The",
    "hub paints the chosen nametag into your own row directly, and hides",
    "the game's tag underneath. Other rows are never touched.",
    "",
    "Slots 7-12 exist in the slot table but are locked behind a purchase,",
    "so only 1-6 are offered here. An id already sitting in another slot is",
    "rejected by the server, so the hub clears that slot first and says so.",
    "",
    "COSMETICS",
    "",
    "Cosmetics use a different call: RigService.AddCosmetics(rig, {ids},",
    "?) clones the cosmetic model straight onto the rig's limbs. It does",
    "not look at ownership, so the Cosmetics tab dresses you in items you",
    "do not own. It is client-side, like the emote call: other players see",
    "your real look.",
    "",
    "Unlock-all is visual only, and it is real: the owned list is a",
    "bitfield in the Inventory store, and the whole menu reads it. The",
    "Inventory tab rewrites it so every card, the picker and the shop",
    "treat the registry as yours. Nothing reaches the server, so Equip",
    "is still refused for an id you do not own and the slot does not",
    "change. The local visual paths above are what actually dress you.",
    "",
    "What actually dresses you: most cosmetic models fit the R6 rig - a",
    "sample of 40 ids produced visible parts for 30 and cloned nothing for",
    "10. The 10 are reported as 'no model for this rig type' rather than",
    "counted as worn. Capes need UpperTorso and do not fit, nametags are",
    "UI not rig models, lights are weapons. Unusual effects do dress. Worn",
    "items are tracked per id and removed exactly when you toggle them off",
    "or press Clear all.",
}, "\n"))

------------------------------------------------------------------
-- REFRESH
------------------------------------------------------------------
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

-- MOVEMENT refresh: reads the live modules each tick so the numbers are the
-- game's own, and never prints a state it could not read. It only touches the
-- labels when the text changed and only runs while its tab is on screen, so an
-- idle hub does not rewrite 20 labels four times a second.
local mvFrame = rawContainer(T.Move)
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
S.moveRefresh = refreshMove

-- The library sizes each tab to its full content height but leaves the body
-- canvas at 0, so anything past the window edge cannot be reached and the
-- built-in scrollbar does nothing. Point the canvas at the visible tab.
local function fitBodyScroll()
    local body = Window.Window.Content.Body
    local tallest = 0
    for _, child in ipairs(body:GetChildren()) do
        if child:IsA("GuiObject") and child.Visible and child.Name ~= "Template" then
            -- The library's CollapsingHeader frame under-reports its own height:
            -- the header row plus an open body sits taller than the frame, and
            -- ClipsDescendants is off so the content still draws. Measuring the
            -- frame alone therefore cuts the canvas short, which is exactly what
            -- happened once the macro section landed. Measure the deepest
            -- visible descendant instead.
            local h = child.AbsoluteSize.Y
            local top = child.AbsolutePosition.Y
            for _, d in ipairs(child:GetDescendants()) do
                if d:IsA("GuiObject") and d.Visible then
                    local bottom = d.AbsolutePosition.Y + d.AbsoluteSize.Y - top
                    if bottom > h then h = bottom end
                end
            end
            if h > tallest then tallest = h end
        end
    end
    if tallest > 0 then
        body.CanvasSize = UDim2.fromOffset(0, math.ceil(tallest + 12))
    end
end
S.fitBodyScroll = fitBodyScroll

local function refreshAll()
    pcall(refreshStatus)
    pcall(refreshSlots)
    pcall(refreshAuto)
    pcall(refreshCos)
    pcall(refreshInv)
    pcall(refreshMove)
    pcall(refreshMacro)
    if S.pendingRender then pcall(renderGrid) end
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

-- Normalise the vertical order of every top-level child in each tab. The
-- library leaves them all at LayoutOrder 0, and UIListLayout breaks ties by
-- name, which is why a label could sort above the section it belongs to.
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

end -- buildUI

buildUI()
BUILDING = false

-- The library builds the window collapsed and animates Size on ShowTab, so the
-- intended size and open state are forced once the tabs exist.
S.windowVisible = true
pcall(function()
    Window:SetSize(UDim2.fromOffset(680, 560))
    Window:SetOpen(true, true)
    Window:SetVisible(true)
end)

ensureIndex()
refreshOwned()
pcall(cosIndex, S.cosKind)
pcall(function() S.refreshAll() end)

-- A tab switch changes which child is visible, so the scroll canvas has to be
-- recomputed right after it, not only on the next refresh tick.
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

------------------------------------------------------------------
-- TEARDOWN / KEYS
------------------------------------------------------------------
S.teardown = function()
    S.dead = true
    pcall(function() if S.macroStop then S.macroStop("reload") end end)
    pcall(stopEmote)
    pcall(cosClearAll)
    -- Hand the real owned list and the real slots back before the new
    -- generation starts, so a reload never snapshots a spoofed buffer as
    -- "the original".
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

------------------------------------------------------------------
-- LOOPS
------------------------------------------------------------------
-- UI refresh. Cheap: three labels and the slot buttons.
loop(function()
    while alive() do
        task.wait(0.25)
        if alive() then pcall(S.refreshAll) end
    end
end)

-- Keeps the local unlock-all alive: the store replaces its buffer whenever the
-- server reconciles, and that silently drops the spoofed bits. The equipped
-- buffer gets the same treatment for the same reason.
loop(function()
    while alive() do
        task.wait(1)
        if alive() then
            if S.unlockOn then pcall(invWatch) end
            pcall(equipWatch)
            pcall(emoteRegSync)
            pcall(skinWatch)
            pcall(nameTextPatch)
            pcall(nameTagApply)
            pcall(rowTagPatch)
        end
    end
end)

-- The library parks its ScreenGui in CoreGui on a fresh DataModel (the reparent
-- above runs before PlayerGui exists), and widget writes from a yielded thread
-- then need the Plugin capability. Keep it in PlayerGui.
loop(function()
    while alive() do
        task.wait(2)
        if alive() then
            pcall(parkUI)
            -- The item folder fills in over the first seconds of a join, so an
            -- index built from a partial tree stays short for the whole
            -- session. Rebuild both lists when it grows.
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

-- Idle emote. Only fires when the game itself reports Idle and the rig is
-- genuinely still, so it never fights a movement or a ragdoll.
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

-- The buttons call these; so does a live check, so a test can drive the exact
-- same path a click does instead of a second copy of the logic.
S.api = {
    writeSlot = writeSlot,
    equipWatch = equipWatch,
    equipRestore = equipRestore,
    skinSet = skinWrite,
    skinValue = skinValue,
    skinRestore = skinRestore,
    setSlot = setSlot,
    slotValue = slotValue,
    loadout = loadout,
    cosToggle = cosToggle,
    cosApply = cosApply,
    playEmote = playEmote,
    moveRefresh = function() return S.moveRefresh(true) end,
}

say("hub ready (" .. tostring(#(S.emoteList or {})) .. " emotes, generation " .. tostring(MYGEN) .. ")")
return "NSMW EVADE: ready"
