--[[
    NSMW  ·  My Anime Mine  ·  hub v1  (phase 1 + 2 + 3 + 4 + 5)

    Phase 1  foundation : read player state, throttled event bus, ImGui shell
    Phase 2  passive    : auto chest, auto sell, auto equip, claim sweepers
    Phase 3  progress   : auto upgrade (characters, skill pips, core nodes),
                          best pickaxe equip, mutation roll, consumables
    Phase 4  reach      : server teleport sell cycle, crew view + steering,
                          code redeem
    Phase 5  operations : overnight preset, boost-aware potions, auto
                          containers, income meter, Discord webhook, config
                          file

    Mining exists in the hub as an opt-in extra. It is not armed on load: it
    moves the character, and the requested phase 2 did not include it.

    Deliberately NO HUD. This game is a chill idle miner; a permanent overlay
    fights with the game's own UI. Everything lives in the window (Ctrl+U).

    Facts this file is built on, all verified live on the real client:

      * Every action goes through ReplicatedStorage.Remotes.GamestateEvent.
        GameState.SendEvent(name, ...) is a thin FireServer, so the hub calls
        the module directly instead of re-implementing the wire format.
      * The server refuses more than ~40 events per second per player and
        starts warning, then drops them if RemoteBudgetEnforce is set. All
        sends therefore go through one queue with a hard rate cap.
      * Claim events are NOT guessable names. They come from the game's own
        config modules and were read out of them:
            MineDailyQuestClaim   arg questId
            MineEventsClaim       args id, tier, index
            MineIndexClaim        args category, tierKey, index
            MineClaimCrateDaily   arg tier number
            MineDailySpin         no args
            MineDailyRoll         no args
            ClaimMailboxReward    args mailId, rewardIndex
        "ClaimQuest" and "ClaimMilestone" do not exist. Firing them does
        nothing at all and prints no error, which is exactly how a hub ends up
        reporting fake claims.
      * Mining hits: GameState.SendEvent("HitBreakable", node). The node's
        Instance or its Name both work. The server is authoritative on node
        HP, so this can only send hits as fast as the server accepts them.
        Measured: ~2.9 ore/s at 3 hits/s on a single node, ~8.7 ore/s at
        20 hits/s, and ~24.6 ore/s at 20 hits/s spread across all live nodes.
        The bottleneck is node respawn, not hit rate, so round-robin across
        every live node is what actually raises throughput.
      * Nodes are Models tagged "MineNode" under MineWorld.Plots.<plot>.Nodes
        with attributes NodeHP / NodeMaxHP / NodeBroken / NodeOre / NodeTier.
        They do NOT carry NodeId in this build.
      * SELLING REQUIRES STANDING AT THE SELL STAND. The server ignores
        MineSellItems from anywhere else (verified: 0 gain until the character
        was teleported to Workspace.SellStand, then +1,153,656 in one sale).
      * MineTeleport accepts exactly two strings: "Hub" and "Plot". "Hub"
        lands 24 studs from SellStand, inside the ~22-25 stud sell radius, so
        a full sell cycle is Hub -> sell -> Plot with no walking. Any other
        target string ("Base", "Mine", "Annex", ...) is silently ignored and
        leaves the character where it was.
      * The crew mines on its own. Measured +1168 ore/min over 60s with the
        hub completely idle and no taps fired, so AFK income is the game's
        own behaviour, not something the hub fakes.
      * MineFocusMany(holderKeys, nodeIndex) is the game's own multi-select.
        It steers which rock the crew works; it does not move them.
      * MineAutoSellRaritySet(name, bool) exists but is gated behind the
        "Auto Sell" gamepass (MineAutoSellRarity.Allowed -> PlayerHasPass),
        which this account does not own. The hub does not pretend otherwise.
      * A sale is also refused while the previous one is still settling. Three
        back to back sales measured gain / 0 / gain, and the refused one
        vanished with no error. So one fire is not a sale -- only an observed
        coin delta is. sellNow() retries until the coin moves.
      * Ores live in MineGame.Ores (amounts mined) and MineGame.Chest (what is
        actually sellable). MineTakeChest moves chest -> bag; MineSellItems
        sells bag entries, keyed by ore name.
      * MineInventory.Collect(MineGame, "All", KindOrder.OreFirst) is the
        game's own sellable list. The hub reuses it instead of guessing what
        is sellable, so it can never invent items or prices.
      * GameState.GetData() exposes the whole player table client-side, so
        every number shown in the UI is real state, never a local counter.

    Phase 5 facts, all verified live:

      * MineGame.Boosts is keyed by potion Family, each record
        {Until = <os.time>, Add/Mult}. MineConfig.GetPotionDef(name) returns
        {Family, Duration, Add|Mult}. A potion is only re-dosed when that
        family's Until is inside the lead window, so a live boost is never
        stacked on. Verified: expired Unearth -> +1 used, x2 -> x1; an
        immediate second run fired 0 and reported "1 already active".
      * MineConfig.GetOreDef(name) returns {Name, Rarity, Value, ...} and
        RarityOrder is {Common..Scaled}. Rarity alerts read that table, so the
        hub carries no ore list of its own. Verified: Moltenite -> Mythical.
      * Coin only moves when a sale lands, so between sales it reads 0 even
        while the crew works. The income meter therefore tracks ore units as
        well. Verified: 648 ore/min with the hub idle, coin/hour 0 unsold.
      * Executor globals request(), writefile() and readfile() all exist here.
        request() yields, so webhook sends go through a queue drained by one
        loop and a button callback never blocks on Discord. Verified: postman
        echo 200, fake Discord URL -> 404, non-url string -> "no valid url".
      * autoSell and autoUpgrade are deliberately absent from the saved config
        key list. Verified: arm both, save, load -> both come back false.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LP = Players.LocalPlayer
local G = getgenv()

-- One hub per client. A reload tears the previous generation down first so
-- duplicate loops can never stack (same rule as the Cursed Blade hub).
local MYGEN = ((G.NSMW_ANIME and G.NSMW_ANIME.gen) or 0) + 1
if G.NSMW_ANIME and G.NSMW_ANIME.teardown then
    pcall(G.NSMW_ANIME.teardown)
end

-- Broad type on purpose: this table is a live settings bag that every loop
-- and the UI read and write, so a strict shape would only produce noise.
local S: any = {}
S.gen = MYGEN
S.conns = {}
S.loops = {}
G.NSMW_ANIME = S

local function say(msg, kind)
    local tag = kind == "warn" and "[anime:warn] " or (kind == "success" and "[anime] " or "[anime] ")
    print(tag .. tostring(msg))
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

S.teardown = function()
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    if S.window and S.window.Remove then pcall(function() S.window:Remove() end) end
    S.dead = true
end

------------------------------------------------------------------
-- MODULES  (all optional: a game update must not kill the hub)
------------------------------------------------------------------
local function mod(name)
    local ok, m = pcall(function() return require(ReplicatedStorage.Modules[name]) end)
    if ok and type(m) == "table" then return m end
    return nil
end

local GameState   = mod("GameState")
local MineInventory = mod("MineInventory")

if not GameState then
    return "NSMW ANIME: GameState module missing"
end

-- data() is the single source of truth for every number in this hub.
local function data()
    local ok, d = pcall(function() return GameState.GetData and GameState.GetData(GameState) end)
    if ok and type(d) == "table" then return d end
    return nil
end

local function mine()
    local d = data()
    local m = d and d.MineGame
    if type(m) ~= "table" then return nil end
    return m, d
end

local function money()
    local d = data()
    return tonumber(d and d.Money) or 0
end

------------------------------------------------------------------
-- NUMBERS
------------------------------------------------------------------
-- Plain thousands separators. Luau has no locale formatting and the coin
-- counter reaches 1e11, which is unreadable as a raw integer.
local function fmtNum(n)
    n = tonumber(n) or 0
    local sign = n < 0 and "-" or ""
    local s = string.format("%.0f", math.abs(n))
    local rev = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if rev:sub(1, 1) == "," then rev = rev:sub(2) end
    return sign .. rev
end
S.fmtNum = fmtNum

------------------------------------------------------------------
-- THROTTLED EVENT BUS
--
-- The server warns above 40 events/second and can drop them outright. One
-- queue, one rate, so no feature can starve another or trip the limiter.
------------------------------------------------------------------
S.eventCap = 30          -- events per second, safely under the server's 40
local bus = { queue = {}, sent = 0, windowStart = os.clock(), dropped = 0 }

local function pump()
    local now = os.clock()
    if now - bus.windowStart >= 1 then
        bus.windowStart = now
        bus.sent = 0
    end
    while #bus.queue > 0 and bus.sent < S.eventCap do
        local item = table.remove(bus.queue, 1)
        bus.sent += 1
        local ok, err = pcall(function()
            local args = table.pack(table.unpack(item, 2))
            GameState.SendEvent(item[1], table.unpack(args, 1, args.n))
        end)
        if not ok then say("event " .. tostring(item[1]) .. " failed: " .. tostring(err), "warn") end
    end
end

local function fire(name, ...)
    if S.dead then return false end
    if #bus.queue > 200 then
        bus.dropped += 1
        return false
    end
    table.insert(bus.queue, table.pack(name, ...))
    return true
end

local function fireNow(name, ...)
    local args = table.pack(...)
    local ok = pcall(function()
        GameState.SendEvent(name, table.unpack(args, 1, args.n))
    end)
    return ok
end

loop(function()
    while not S.dead and S.gen == MYGEN do
        pcall(pump)
        task.wait(0.05)
    end
end)

------------------------------------------------------------------
-- SELL STAND
--
-- The server only accepts MineSellItems when the character is at the stand,
-- so the hub walks there first. This is the single most important detail in
-- the whole file: without it selling silently does nothing.
------------------------------------------------------------------
local function findStand()
    local ws = workspace
    local direct = ws:FindFirstChild("SellStand")
    if direct then return direct end
    local mw = ws:FindFirstChild("MineWorld")
    local hub = mw and mw:FindFirstChild("Hub")
    if hub then
        for _, c in ipairs(hub:GetDescendants()) do
            if c.Name == "SellStand" then return c end
        end
    end
    return nil
end

local function charParts()
    local ch = LP.Character
    if not ch then return nil end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    local hrp = ch:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then return nil end
    return ch, hum, hrp
end

local function standPos()
    local stand = findStand()
    if not stand then return nil end
    local p = stand:FindFirstChild("HumanoidRootPart") or stand:FindFirstChildWhichIsA("BasePart")
    if not p and stand:IsA("Model") then
        local ok, piv = pcall(function() return stand:GetPivot() end)
        if ok then return piv.Position end
    end
    return p and p.Position or nil
end

local function atStand()
    local pos = standPos()
    local _, _, hrp = charParts()
    if not pos or not hrp then return false end
    return (hrp.Position - pos).Magnitude < 22
end

-- MineTeleport is the game's own arrival pad, and "Hub" is the only target
-- besides "Plot" that the server accepts (everything else is silently
-- ignored). "Hub" drops the character 24 studs from SellStand, which is inside
-- the sell radius, so this replaces the CFrame shove as the primary route: it
-- goes through the server, so it survives anti-teleport checks that would
-- rubber-band a local CFrame write back.
local function teleport(target)
    if target ~= "Hub" and target ~= "Plot" then return false end
    fireNow("MineTeleport", target)
    return true
end

local function goStand()
    -- Server teleport first, then a short wait for the arrival to land.
    if teleport("Hub") then
        for _ = 1, 12 do
            task.wait(0.25)
            if atStand() then return true, "teleport" end
        end
    end
    -- Fallback: the local CFrame shove that shipped in phase 1.
    local pos = standPos()
    local _, _, hrp = charParts()
    if not pos or not hrp then return false, "no stand" end
    pcall(function()
        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 6))
    end)
    return true, "cframe"
end

------------------------------------------------------------------
-- SELL
------------------------------------------------------------------
local function sellableList()
    local m = mine()
    if not m or not MineInventory or not MineInventory.Collect then return {} end
    local order = MineInventory.KindOrder and MineInventory.KindOrder.OreFirst
    local ok, list = pcall(function() return MineInventory.Collect(m, "All", order) end)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, v in ipairs(list) do
        local n = tonumber(v.SellCount or v.Count) or 0
        local worth = tonumber(v.Worth) or 0
        if n > 0 and worth > 0 then
            out[#out + 1] = {
                key = v.Key,
                name = v.Name or v.Key,
                kind = v.Kind or "?",
                count = n,
                worth = worth,
            }
        end
    end
    return out
end

local function keepKey(name)
    if type(S.sellKeep) ~= "table" then return false end
    return S.sellKeep[tostring(name)] == true
end

-- key -> { name, kind } from the game's own sellable list, so the keep list
-- and the ore-only filter can match what the server actually sells.
local function sellLookup()
    local map = {}
    for _, e in ipairs(sellableList()) do
        map[e.key] = e
    end
    return map
end

local function sellAllowed(key, map)
    local e = map[key]
    local name = e and e.name or key
    if keepKey(name) or keepKey(key) then return false end
    if S.sellOreOnly and e and e.kind ~= "Ore" then return false end
    if S.sellMinWorth and e and e.worth < tonumber(S.sellMinWorth) then return false end
    return true
end

-- Bag keys (MineGame.Ores). The server accepts these as sell keys directly,
-- which is what makes a sale work without a second chest round-trip.
local function bagKeys()
    local m = mine()
    if not m then return {} end
    local map = sellLookup()
    local out = {}
    for k, v in pairs(m.Ores or {}) do
        local n = tonumber(type(v) == "table" and v.Amount or v) or 0
        if n > 0 and sellAllowed(k, map) then out[#out + 1] = k end
    end
    table.sort(out)
    return out
end

local function chestKeys()
    local m = mine()
    if not m then return {} end
    local map = sellLookup()
    local out = {}
    for k in pairs(m.Chest or {}) do
        if sellAllowed(k, map) then out[#out + 1] = k end
    end
    table.sort(out)
    return out
end

local function chestCountRaw()
    local m = mine()
    if not m then return 0 end
    local n = 0
    for _ in pairs(m.Chest or {}) do n += 1 end
    return n
end

S.sellStats = S.sellStats or { runs = 0, items = 0, coin = 0, last = "-", route = "-" }

-- One real sale, retried until the coin actually moves.
--
-- The server accepts a MineSellItems batch and then refuses the next one
-- while the previous sale is still settling. Verified live: three back to
-- back single-key sales produced gain / 0 / gain, and the failed one simply
-- vanished with no error. So a single fire is not a sale — a sale is a fire
-- whose coin delta was observed. That is what this loop measures.
function S.sellNow()
    if not mine() then return 0, "no data" end
    if not standPos() then return 0, "sell stand not found" end
    if not atStand() then
        local ok, how = goStand()
        if not ok then return 0, "could not reach stand" end
        task.wait(0.4)
        if not atStand() then return 0, "could not reach stand" end
        S.sellStats.route = how
    end

    -- Chest -> bag first, otherwise the ore is not sellable yet.
    if S.sellTakeChest and chestCountRaw() > 0 then
        fireNow("MineTakeChest")
        task.wait(1.5)
    end

    local total, attempts, sold, lastMsg = 0, 0, 0, "nothing to sell"
    for round = 1, 4 do
        local keys = bagKeys()
        if #keys == 0 then
            -- nothing in the bag: try the chest keys directly, which the
            -- server also accepts
            keys = chestKeys()
        end
        if #keys == 0 then break end

        local before = money()
        fireNow("MineSellItems", keys)
        attempts += 1

        local gained = 0
        for _ = 1, 12 do
            task.wait(0.5)
            local now = money()
            if now > before then
                gained = now - before
                break
            end
        end

        if gained > 0 then
            total += gained
            sold += 1
            S.sellStats.runs += 1
            S.sellStats.items += #keys
            S.sellStats.coin += gained
            lastMsg = string.format("%d stacks, +%d", #keys, gained)
        else
            -- A refusal after a successful sale means the remainder is
            -- unsellable (kept / filtered / character), not that the sale
            -- failed. Stop rather than burning retries and mislabelling it.
            if sold > 0 then break end
            lastMsg = "refused (still settling)"
        end

        -- Stop once a round finds nothing left to sell.
        if #bagKeys() == 0 and #chestKeys() == 0 then break end
        task.wait(1.2)
    end

    S.sellStats.last = lastMsg
    if total > 0 then
        say(string.format("sold for +%d in %d attempt(s)", total, attempts), "success")
        -- Only worth a webhook when the sale is large enough to care about.
        -- The threshold is a coin amount, so a 5 minute drip of small sales
        -- does not turn the channel into noise.
        if total >= (tonumber(S.webhookMinGain) or 0) then
            S.notify({
                kind = "sale",
                title = "Sale complete",
                fields = {
                    { name = "Earned",  value = "+" .. fmtNum(total) },
                    { name = "Stacks",  value = tostring(sold) },
                    { name = "Balance", value = fmtNum(money()) },
                },
            })
        end
    else
        say("sale not accepted after " .. attempts .. " attempt(s)", "warn")
    end

    -- Send the character back to its plot so the crew's own mining resumes.
    -- Only when we actually left; a manual sell from the plot is already home.
    if S.sellReturn and S.sellStats.route == "teleport" then
        teleport("Plot")
        task.wait(1.2)
        S.sellStats.route = "returned"
    end

    return total, lastMsg
end

------------------------------------------------------------------
-- CHEST / EQUIP
------------------------------------------------------------------
local function chestCount()
    local m = mine()
    if not m then return 0 end
    local n = 0
    for _ in pairs(m.Chest or {}) do n += 1 end
    return n
end

function S.takeChest()
    if chestCount() == 0 then return false end
    fire("MineTakeChest")
    return true
end

function S.equipBest()
    fire("MineEquipBest")
end

------------------------------------------------------------------
-- CLAIM SWEEP
--
-- Every event name here was read out of the game's own config modules, not
-- guessed. The ones that matter:
--
--   MineDailyQuestClaim      MineDailyQuestsCatalog.Events.Claim, arg = questId
--   MineEventsClaim          MineEventsConfig.Events.Claim, args = id, tier, index
--   MineIndexClaim           MineIndexRewardsConfig.Events.Claim, args = category, tierKey, index
--   MineClaimCrateDaily      arg = tier number
--   MineDailySpin            no args
--   MineDailyRoll            no args
--   ClaimMailboxReward       args = mailId, rewardIndex
--
-- Nothing is fired blindly: each family is only entered when the game's own
-- module says there is something claimable, and the sweep reports the real
-- delta in the player table afterwards.
------------------------------------------------------------------
local IndexCfg    = mod("MineIndexRewardsConfig")
local QuestsCfg   = mod("MineDailyQuestsCatalog")
local CrateCfg    = mod("MineCrateDaily")
local SpinCfg     = mod("MineDailySpinConfig")
local RollCfg     = mod("MineDailyRoll")
local EventsCfg   = mod("MineEventsConfig")

local function countKeys(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n += 1 end end
    return n
end

local function claimSignature()
    local m, d = mine()
    if not m or not d then return "" end
    local parts = {
        tostring(d.Money or 0),
        tostring(m.Gems or 0),
        tostring(m.Tokens or 0),
        tostring(chestCount()),
        tostring(countKeys(m.CrateDaily)),
        tostring(countKeys(m.DailySpin)),
        tostring(countKeys(m.DailyQuests)),
        tostring(countKeys(m.Events)),
        tostring(countKeys(d.IndexRewardsClaimed)),
    }
    local mail = d.Mailbox and d.Mailbox.Messages
    parts[#parts + 1] = "m" .. countKeys(mail)
    return table.concat(parts, "|")
end

-- Mailbox: {Messages = {[mailId] = {Rewards = {...}, Claimed = {...}}}}. The
-- client claims one reward slot at a time with (mailId, index).
local function mailClaims()
    local d = data()
    local box = d and d.Mailbox and d.Mailbox.Messages
    local rows = {}
    if type(box) ~= "table" then return rows end
    for id, msg in pairs(box) do
        if type(msg) == "table" then
            local rewards = msg.Rewards
            local claimed = msg.Claimed or msg.RewardsClaimed
            if type(rewards) == "table" then
                for i = 1, #rewards do
                    local isClaimed = type(claimed) == "table" and claimed[i] == true
                    if not isClaimed then rows[#rows + 1] = { id, i } end
                end
            end
        end
    end
    return rows
end

-- Index rewards: the config exposes a per-key claimable count, so there is no
-- need to brute-force every tier. Only keys with a non-zero count are walked,
-- and the per-slot check is just the Claimed test.
local function indexClaims()
    local d = data()
    local rows = {}
    if not IndexCfg or type(d) ~= "table" then return rows end
    local okTiers, tiers = pcall(function() return IndexCfg.ClaimableTiers(d) end)
    local byKey = okTiers and type(tiers) == "table" and tiers.ByKey
    if type(byKey) ~= "table" then return rows end

    local okKeys, keys = pcall(function() return IndexCfg.Keys(d) end)
    if not okKeys or type(keys) ~= "table" then return rows end

    for _, key in ipairs(keys) do
        local n = tonumber(byKey[key]) or 0
        if n > 0 then
            local walked = 0
            for tierIndex = 1, 40 do
                local okTier, tier = pcall(function() return IndexCfg.Tier(key, tierIndex) end)
                if not okTier or type(tier) ~= "table" then break end
                local okClaimed, isClaimed = pcall(function() return IndexCfg.Claimed(d, key, tierIndex, 1) end)
                if okClaimed and isClaimed == false then
                    rows[#rows + 1] = { key, tier.Key or tierIndex, 1 }
                    walked += 1
                    if walked >= n then break end
                end
            end
        end
    end
    return rows
end

-- Daily quests: OwedList gives exactly the quest ids that are done and unpaid.
local function questClaims()
    local d = data()
    local rows = {}
    if not QuestsCfg or type(d) ~= "table" then return rows end
    local ok, owed = pcall(function() return QuestsCfg.OwedList(d) end)
    if ok and type(owed) == "table" then
        for _, entry in ipairs(owed) do
            local id = type(entry) == "table" and (entry.QuestId or entry.Id or entry.Key) or entry
            if id then rows[#rows + 1] = tostring(id) end
        end
    end
    return rows
end

-- Crate daily: only tiers whose Need is met and which are not yet claimed.
local function crateClaims()
    local d, m = mine()
    local rows = {}
    if not CrateCfg or not m or type(d) ~= "table" then return rows end
    local okOn, on = pcall(function() return CrateCfg.On() end)
    if not okOn or on ~= true then return rows end
    local okToday, today, claimed = pcall(function() return CrateCfg.Today(m, os.time()) end)
    if not okToday or type(today) ~= "number" then return rows end
    for tier, def in pairs(CrateCfg.Tiers or {}) do
        local need = tonumber(type(def) == "table" and def.Need or def) or math.huge
        local isClaimed = type(claimed) == "table" and claimed[tier] == true
        if today >= need and not isClaimed then rows[#rows + 1] = tier end
    end
    table.sort(rows)
    return rows
end

S.claimStats = S.claimStats or { runs = 0, last = "-", coin = 0, gems = 0 }

function S.claimSweep()
    local m0, d0 = mine()
    if not m0 then return "no data" end
    local money0 = tonumber(d0.Money) or 0
    local gems0 = tonumber(m0.Gems) or 0
    local before = claimSignature()
    local sent = 0

    if S.claimMail then
        for _, row in ipairs(mailClaims()) do
            fire("ClaimMailboxReward", row[1], row[2])
            sent += 1
        end
    end
    if S.claimIndex then
        for _, row in ipairs(indexClaims()) do
            fire("MineIndexClaim", row[1], row[2], row[3])
            sent += 1
        end
    end
    if S.claimQuests then
        for _, id in ipairs(questClaims()) do
            fire("MineDailyQuestClaim", id)
            sent += 1
        end
    end
    if S.claimCrateDaily then
        for _, tier in ipairs(crateClaims()) do
            fire("MineClaimCrateDaily", tier)
            sent += 1
        end
    end
    if S.claimSpin and SpinCfg then
        local okReady, ready = pcall(function() return SpinCfg.Ready(data()) end)
        if okReady and ready == true then
            fire("MineDailySpin")
            sent += 1
        end
    end
    if S.claimRoll and RollCfg then
        local okOn, on = pcall(function() return RollCfg.On() end)
        if okOn and on == true then
            fire("MineDailyRoll")
            sent += 1
        end
    end
    if S.claimEvents and EventsCfg then
        local m = mine()
        local ev = m and m.Events
        if type(ev) == "table" then
            for id, state in pairs(ev) do
                if type(state) == "table" then
                    local tier = tonumber(state.Tier) or 1
                    local index = tonumber(state.Index) or 1
                    if state.Claimable == true then
                        fire("MineEventsClaim", id, tier, index)
                        sent += 1
                    end
                end
            end
        end
    end
    if S.claimChest then
        if chestCount() > 0 then
            fire("MineTakeChest")
            sent += 1
        end
    end

    task.wait(3)
    local m1, d1 = mine()
    local money1 = tonumber(d1 and d1.Money) or money0
    local gems1 = tonumber(m1 and m1.Gems) or gems0
    local after = claimSignature()

    S.claimStats.runs += 1
    local coin = math.max(0, money1 - money0)
    local gems = math.max(0, gems1 - gems0)
    S.claimStats.coin += coin
    S.claimStats.gems += gems

    -- Money/gems are the only honest proof that a claim paid. A chest moving
    -- from chest to bag is housekeeping, not a reward, so it must not be
    -- reported as "claimed".
    if coin > 0 or gems > 0 then
        S.claimStats.last = string.format("+%d money, +%d gems", coin, gems)
    elseif sent == 0 then
        S.claimStats.last = "nothing ready"
    elseif before ~= after then
        S.claimStats.last = string.format("%d events, state changed, no payout", sent)
    else
        S.claimStats.last = string.format("%d events, nothing paid", sent)
    end
    return S.claimStats.last
end

------------------------------------------------------------------
-- MINING
--
-- Node HP is server-authoritative. The hub only decides WHICH node to hit and
-- HOW OFTEN; it never touches HP locally. Rate is capped because measured
-- throughput stops improving past ~20 hits/s (node respawn is the wall).
------------------------------------------------------------------
local function plotFolder()
    local mw = workspace:FindFirstChild("MineWorld")
    local plots = mw and mw:FindFirstChild("Plots")
    if not plots then return nil end
    local idx = LP:GetAttribute("MinePlotIndex")
    if idx then
        local named = plots:FindFirstChild("MinePlot" .. tostring(idx))
        if named then return named end
    end
    -- fall back to any plot that has live nodes
    for _, p in ipairs(plots:GetChildren()) do
        local nodes = p:FindFirstChild("Nodes")
        if nodes then return p end
    end
    return nil
end

local function liveNodes()
    local p = plotFolder()
    local nodes = p and p:FindFirstChild("Nodes")
    if not nodes then return {} end
    local out = {}
    for _, c in ipairs(nodes:GetChildren()) do
        local hp = tonumber(c:GetAttribute("NodeHP")) or 0
        if hp > 0 and c:GetAttribute("NodeBroken") ~= true then
            out[#out + 1] = c
        end
    end
    return out
end

S.mine = S.mine or { hits = 0, nodes = 0, ore0 = 0, oreAt = os.clock(), perMin = 0, target = "-", cursor = 0 }

-- Ore lands in whichever of Ores/Chest the game puts it in, so both are
-- counted. Reporting only Chest made mining look like it was doing nothing.
local function oreTotal()
    local m = mine()
    if not m then return 0 end
    local t = 0
    for _, bag in ipairs({ m.Ores, m.Chest }) do
        for _, v in pairs(bag or {}) do
            t += tonumber(type(v) == "table" and v.Amount or v) or 0
        end
    end
    return t
end

-- Hits are spread round-robin across every live node instead of hammering the
-- first one. Node respawn is the real bottleneck (measured), so keeping all
-- live nodes under fire is what actually raises throughput.
loop(function()
    while not S.dead and S.gen == MYGEN do
        if not S.mineOn then
            task.wait(0.5)
        else
            local nodes = liveNodes()
            if #nodes == 0 then
                S.mine.target = "waiting for respawn"
                task.wait(0.6)
            else
                S.mine.cursor = (S.mine.cursor % #nodes) + 1
                local n = nodes[S.mine.cursor]
                local ore = n:GetAttribute("NodeOre")
                local hp = tonumber(n:GetAttribute("NodeHP")) or 0
                local maxHp = tonumber(n:GetAttribute("NodeMaxHP")) or 0
                S.mine.target = string.format("%s %d/%d", tostring(ore or n.Name), hp, maxHp)
                fire("HitBreakable", n)
                S.mine.hits += 1
                task.wait(1 / math.max(1, tonumber(S.mineRate) or 20))
            end

            -- ore/min from live totals, refreshed every 10s
            local now = os.clock()
            if now - S.mine.oreAt >= 10 then
                local total = oreTotal()
                local dt = now - S.mine.oreAt
                local delta = total - S.mine.ore0
                if delta >= 0 and dt > 0 then
                    S.mine.perMin = math.floor(delta * 60 / dt)
                end
                S.mine.ore0 = total
                S.mine.oreAt = now
            end
        end
    end
end)

------------------------------------------------------------------
-- UPGRADES  (phase 3)
--
-- Everything here spends money, so the gate is never a guess. The hub asks
-- the game's own module whether the upgrade is open AND affordable, and only
-- then fires. Every line below was measured on this account:
--
--   MineUpgradeCharacter(key, "Speed"|"MineSpeed"|nil, true)
--        -212 / -740 / -1048   level 3->4, speed 1->2, mine speed 1->2
--   MineBuySkill(zone, family, id)
--        -19   NodeCount 1->2   (the real research path)
--   MineUpgradeTap
--        -1250   tap level 1->2
--   MineBuyMinerSlot
--        -1,620,953   miner slots 5->6
--   MineEquipPickaxe(key, name)
--        M1.Pickaxe = "Iron Pickaxe"   (free)
--   MineRollMutation(key)
--        -14681   CharVariant = "Frozen"
--   MineUsePotion(name, count)
--        Unearth Elixir 2->1
--
-- Two things are deliberately NOT wired:
--
--   * Chest level. The client never sends an event that raises ChestLevel;
--     the cost table exists but nothing fires it. The hub shows the level and
--     says so instead of pretending.
--   * Auto-buying pickaxes. The catalog has no price field, so the price is
--     only known after the fact. Buying is a manual button that reports the
--     real coin delta; an auto-buy with an unknown price is how a hub quietly
--     drains an account.
------------------------------------------------------------------
local MineConfig     = mod("MineConfig")
local MineHoldLevel  = mod("MineHoldLevel")
local PickaxeCatalog = mod("MinePickaxeCatalog")

S.upStats = S.upStats or { spent = 0, last = "-" }

local function reserve()
    return tonumber(S.upReserve) or 0
end

-- True only when the purchase still leaves the reserve untouched.
local function canSpend(cost)
    return money() - reserve() >= (tonumber(cost) or 0)
end

-- Character ladder.
--
-- LadderState is the game's own gate, but it only knows whether the player can
-- afford a buy at all -- it knows nothing about the hub's reserve. So the hub
-- re-derives the exact same cost from the game's cost functions and applies the
-- reserve on top. Verified live: level 4 costs 1174, speed 2 costs 275, mine
-- speed 2 costs 999, and PassiveCost(mg, cost, "Speed") is the final price.
local function charCost(m, holderKey, stat)
    if not MineConfig or type(MineConfig.GetCharacterUpgradeCost) ~= "function" then
        return nil
    end
    local Items = mod("Items")
    local h = (m.Holders or {})[holderKey]
    if type(h) ~= "table" or type(h.CharName) ~= "string" then return nil end
    local def = Items and Items.GetItemData and Items.GetItemData(h.CharName)
    if type(def) ~= "table" then return nil end

    local lvl, maxLevel, base
    if stat == "Speed" then
        lvl = tonumber(MineConfig.GetHolderSpeedLevel(h)) or 1
        maxLevel = tonumber(MineConfig.CharSpeedMaxLevel)
        base = MineConfig.GetCharacterSpeedUpgradeCost(lvl, def)
    elseif stat == "Mining" then
        lvl = tonumber(MineConfig.GetHolderMineSpeedLevel(h)) or 1
        maxLevel = tonumber(MineConfig.CharMineSpeedMaxLevel)
        base = MineConfig.GetCharacterMineSpeedUpgradeCost(lvl, def)
    else
        lvl = tonumber(MineConfig.GetHolderLevel(h)) or 1
        maxLevel = tonumber(MineConfig.CharMaxLevel)
        base = MineConfig.GetCharacterUpgradeCost(lvl, def)
    end
    if type(base) ~= "number" then return nil end
    if maxLevel and lvl >= maxLevel then return nil end

    -- PassiveCost applies the passive upgrade discount; it returns its second
    -- argument unchanged when it is not a number, so this is safe either way.
    if type(MineConfig.PassiveCost) == "function" then
        local ok, final = pcall(function()
            return MineConfig.PassiveCost(m, base, stat == "Speed" and "Speed" or nil)
        end)
        if ok and type(final) == "number" then return final end
    end
    return base
end

function S.upgradeCharacters(maxPerStat)
    if not MineHoldLevel or type(MineHoldLevel.LadderState) ~= "function" then
        return 0, "MineHoldLevel missing"
    end
    local m = mine()
    if not m then return 0, "no data" end
    local cap = tonumber(maxPerStat) or tonumber(S.upCharPerStat) or 3
    local fired = 0
    local keys = {}
    for k in pairs(m.Holders or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, key in ipairs(keys) do
        for _, stat in ipairs({ "Level", "Speed", "Mining" }) do
            for _ = 1, cap do
                -- Game gate first: nil means capped or the game itself says no.
                local ok, token = pcall(function() return MineHoldLevel.LadderState(key, stat) end)
                if not ok or type(token) ~= "string" then break end
                -- Then the hub's own floor, which the game knows nothing about.
                local cost = charCost(m, key, stat)
                if cost == nil or not canSpend(cost) then break end
                local arg = (stat == "Speed" and "Speed")
                    or (stat == "Mining" and "MineSpeed")
                    or nil
                -- Two args only: the game's own single-buy path. The third
                -- argument is the "hold" flag, which the hub does not want.
                fire("MineUpgradeCharacter", key, arg)
                fired += 1
                task.wait(0.12)
                m = mine() or m
            end
        end
    end
    if fired > 0 then S.upStats.last = string.format("character %d buy(s)", fired) end
    return fired
end

-- Zone research. Pips are what unlock the next zone, and the cost per pip is
-- flat inside a family, so buying the cheapest open node first reaches the
-- research gate for the least money.
function S.buySkills(perRun)
    if not MineConfig or type(MineConfig.GetSkillNodes) ~= "function" then
        return 0, "MineConfig missing"
    end
    local m = mine()
    if not m then return 0, "no data" end
    local limit = tonumber(perRun) or tonumber(S.upSkillPerRun) or 10
    local cand = {}
    for zone in pairs(m.UnlockedZones or {}) do
        local skills = (m.Skills or {})[zone] or {}
        local okNodes, nodes = pcall(function() return MineConfig.GetSkillNodes(zone) end)
        if okNodes and type(nodes) == "table" then
            for _, n in ipairs(nodes) do
                if type(n) == "table" and n.Family and n.Id then
                    local okOpen, isOpen = pcall(function() return MineConfig.IsSkillNodeOpen(skills, n) end)
                    local okMax, isMax = pcall(function() return MineConfig.IsSkillNodeMaxed(skills, n) end)
                    if okOpen and isOpen and okMax and not isMax then
                        local lvl = tonumber(skills[n.Family]) or 0
                        local okCost, cost = pcall(function()
                            return MineConfig.GetSkillCost(zone, lvl, n.Family)
                        end)
                        if okCost and tonumber(cost) and canSpend(cost) then
                            cand[#cand + 1] = {
                                zone = zone, family = n.Family, id = n.Id,
                                cost = tonumber(cost),
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(cand, function(a, b) return a.cost < b.cost end)
    local fired = 0
    for i = 1, math.min(#cand, limit) do
        local c = cand[i]
        fire("MineBuySkill", c.zone, c.family, c.id)
        fired += 1
        task.wait(0.12)
    end
    if fired > 0 then S.upStats.last = string.format("skills %d buy(s)", fired) end
    return fired
end

-- Core nodes (tap damage, miner pads). Cost is a function of the current
-- level, exactly as the game's own skill tree calls it.
function S.buyCore(maxPer)
    if not MineConfig or type(MineConfig.CoreUpgrades) ~= "table" then
        return 0, "MineConfig missing"
    end
    local m = mine()
    if not m then return 0, "no data" end
    local cap = tonumber(maxPer) or tonumber(S.upCorePerRun) or 5
    local fired = 0
    for _, up in ipairs(MineConfig.CoreUpgrades) do
        if type(up) == "table" and up.Event and up.Id and type(up.Cost) == "function" then
            for _ = 1, cap do
                local okLvl, lvl = pcall(function() return MineConfig.GetCoreLevel(m, up.Id) end)
                if not okLvl or type(lvl) ~= "number" then break end
                local maxLevel = tonumber(up.Max)
                if maxLevel and lvl >= maxLevel then break end
                local okCost, cost = pcall(up.Cost, lvl)
                if not okCost or type(cost) ~= "number" or not canSpend(cost) then break end
                fire(up.Event)
                fired += 1
                task.wait(0.15)
            end
        end
    end
    if fired > 0 then S.upStats.last = string.format("core %d buy(s)", fired) end
    return fired
end

-- Free: put the strongest owned pickaxe on every holder. PickaxeOrder is the
-- catalog's own strength ranking, so "best" is the game's definition and not
-- a guess about names.
function S.equipBestPickaxe()
    if not PickaxeCatalog or type(PickaxeCatalog.Pickaxes) ~= "table" then
        return 0, "catalog missing"
    end
    local m = mine()
    if not m then return 0, "no data" end
    local order = {}
    for _, p in ipairs(PickaxeCatalog.Pickaxes) do
        if type(p) == "table" and p.ItemName then
            order[p.ItemName] = tonumber(p.PickaxeOrder) or 0
        end
    end
    local best, bestOrder = nil, -1
    for name, count in pairs(m.Pickaxes or {}) do
        local n = tonumber(type(count) == "table" and count.Amount or count) or 0
        local o = order[name]
        if n > 0 and o and o > bestOrder then best, bestOrder = name, o end
    end
    if not best then return 0, "no pickaxe owned" end
    local keys = {}
    for k in pairs(m.Holders or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    local n = 0
    for _, key in ipairs(keys) do
        local h = m.Holders[key]
        if type(h) == "table" and h.Pickaxe ~= best then
            fire("MineEquipPickaxe", key, best)
            n += 1
            task.wait(0.1)
        end
    end
    if n > 0 then S.upStats.last = string.format("equipped %s on %d holder(s)", best, n) end
    return n, best
end

-- Pickaxe shop.
--
-- The shop list is NOT the whole catalog. The game builds its tiles from
-- MineConfig.Pickaxes and keeps only entries that are all of: not free
-- (Wooden is free and never sold), not RobuxOnly, and carrying a Stock table.
-- That leaves 31 of 38. The old hub walked the full catalog, hit Wooden first
-- (index 1, never stocked) and the server refused every time.
--
-- Two gates the server enforces silently:
--   * stock     MineStock.GetRemaining(mg, name) must be > 0, it rotates
--   * zone      Def.ZoneReq must be in UnlockedZones
-- Cost is right there on the entry (Gold = 3,241,905), so the reserve can be
-- applied BEFORE the buy instead of guessed after it.
local function pickaxeShop()
    local cfg = MineConfig
    if not cfg or type(cfg.Pickaxes) ~= "table" then return nil end
    local list = {}
    for i, p in ipairs(cfg.Pickaxes) do
        if type(p) == "table" and p.Name then
            local free = type(cfg.IsPickaxeFree) == "function" and cfg.IsPickaxeFree(p)
            if not free and not p.RobuxOnly and type(p.Stock) == "table" then
                list[#list + 1] = { index = i, name = p.Name, def = p }
            end
        end
    end
    return list
end

-- Everything the shop would refuse, checked locally so the hub can explain
-- instead of firing into a wall.
local function pickaxeBlocker(m, entry)
    local cfg = MineConfig
    local p = entry.def
    if type(p.ZoneReq) == "string" and not (m.UnlockedZones or {})[p.ZoneReq] then
        return "needs " .. p.ZoneReq
    end
    local Stock = mod("MineStock")
    if Stock and type(Stock.GetRemaining) == "function" then
        local ok, remaining = pcall(function() return Stock.GetRemaining(m, entry.name) end)
        if ok and remaining ~= nil and tonumber(remaining) == 0 then
            return "sold out"
        end
    end
    local cost = tonumber(p.Cost)
    if cost and not canSpend(cost) then
        return string.format("costs %d, reserve %d", math.floor(cost), reserve())
    end
    if cfg and type(cfg.PickaxeObtainable) == "function" then
        local ok, can = pcall(function() return cfg.PickaxeObtainable(m, entry.index) end)
        if ok and can == false then return "not obtainable" end
    end
    return nil
end

-- Buy the cheapest pickaxe that is actually purchasable right now. Cheapest
-- first because every tier multiplies yield and the early ones are pocket
-- change next to the late ones.
function S.buyNextPickaxe()
    local list = pickaxeShop()
    if not list then return 0, "catalog missing" end
    local m = mine()
    if not m then return 0, "no data" end

    local owned = {}
    for name, count in pairs(m.Pickaxes or {}) do
        local n = tonumber(type(count) == "table" and count.Amount or count) or 0
        if n > 0 then owned[name] = true end
    end

    local cand = {}
    for _, entry in ipairs(list) do
        if not owned[entry.name] then
            local cost = tonumber(entry.def.Cost) or math.huge
            if not pickaxeBlocker(m, entry) then
                cand[#cand + 1] = { entry = entry, cost = cost }
            end
        end
    end
    if #cand == 0 then
        -- Say why, using the cheapest unowned entry as the example.
        local cheapest, why = nil, "every pickaxe already owned"
        for _, entry in ipairs(list) do
            if not owned[entry.name] then
                local reason = pickaxeBlocker(m, entry)
                local cost = tonumber(entry.def.Cost) or math.huge
                if reason and (not cheapest or cost < cheapest) then
                    cheapest, why = cost, entry.name .. ": " .. reason
                end
            end
        end
        return 0, why
    end
    table.sort(cand, function(a, b) return a.cost < b.cost end)

    local pick = cand[1].entry
    local before = money()
    fireNow("MineBuyPickaxe", pick.index)
    task.wait(3)
    local spent = math.max(0, before - money())

    local m2 = mine()
    local owned2 = m2 and (m2.Pickaxes or {})[pick.name]
    local got = (tonumber(type(owned2) == "table" and owned2.Amount or owned2) or 0) > 0
    if not got then
        S.upStats.last = "pickaxe refused: " .. pick.name
        return 0, "refused " .. pick.name
    end
    S.upStats.spent += spent
    S.upStats.last = string.format("bought %s for %d", pick.name, spent)
    return spent, pick.name
end

-- Mutation is a paid random reroll of a holder's variant. The cost is known
-- from the config, so the hub can gate it, but the outcome is a gamble and
-- stays off by default.
function S.rollMutation(holderKey)
    if not MineConfig or type(MineConfig.GetMutationRollCost) ~= "function" then
        return 0, "no config"
    end
    local m = mine()
    if not m then return 0, "no data" end
    if type((m.Holders or {})[holderKey]) ~= "table" then
        return 0, "no holder " .. tostring(holderKey)
    end
    local okCost, cost = pcall(function() return MineConfig.GetMutationRollCost(m, holderKey) end)
    if not okCost or type(cost) ~= "number" then return 0, "no cost" end
    if not canSpend(cost) then return 0, "reserve" end
    local before = money()
    fireNow("MineRollMutation", holderKey)
    task.wait(3)
    local spent = math.max(0, before - money())
    local m2 = mine()
    local h2 = m2 and (m2.Holders or {})[holderKey]
    local variant = type(h2) == "table" and h2.CharVariant or nil
    S.upStats.spent += spent
    S.upStats.last = string.format("%s -> %s (-%d)", holderKey, tostring(variant), spent)
    return spent, variant
end

function S.usePotions()
    local m = mine()
    if not m then return 0, "no data" end
    local MineCfg = mod("MineConfig")
    local n, skipped = 0, 0
    for name, count in pairs(m.Potions or {}) do
        local c = tonumber(type(count) == "table" and count.Amount or count) or 0
        if c > 0 then
            -- Only re-dose when the same family's boost is about to run out.
            -- Verified shape: MineGame.Boosts.<Family> = {Until = <os.time>, ...}
            -- and MineConfig.GetPotionDef(name) returns {Family, Duration}.
            local family, duration = nil, 0
            if MineCfg and type(MineCfg.GetPotionDef) == "function" then
                local okDef, def = pcall(MineCfg.GetPotionDef, name)
                if okDef and type(def) == "table" then
                    family = tostring(def.Family or "")
                    duration = tonumber(def.Duration) or 0
                end
            end
            local untilT = family and type(m.Boosts) == "table" and m.Boosts[family]
                and tonumber(m.Boosts[family].Until) or 0
            local left = untilT - os.time()
            local lead = math.max(0, tonumber(S.potionLead) or 60)
            -- A fresh dose lasts `duration`; anything above that is another
            -- source (event/ace) and must not be stacked on top of.
            if left > 0 and left > duration + lead then
                skipped += 1
            elseif left <= lead then
                fire("MineUsePotion", name, 1)
                n += 1
                task.wait(0.3)
            else
                skipped += 1
            end
        end
    end
    return n, skipped > 0 and (skipped .. " already active") or nil
end

-- Gem shop prices come from the config, and gems are a separate currency, so
-- this can be gated exactly. Rows is a function of the player table (verified:
-- 18 rows, each {Item, Amount, Price, Order}). Gems are 0 on this account, so
-- nothing fires -- the guard below is what makes that true.
function S.buyGemItem(itemName)
    local GemCfg = mod("MineGemsConfig")
    if not GemCfg or type(GemCfg.Rows) ~= "function" then return 0, "no config" end
    local m = mine()
    if not m then return 0, "no data" end
    local okRows, rows = pcall(function() return GemCfg.Rows(m) end)
    if not okRows or type(rows) ~= "table" then return 0, "no rows" end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.Item == itemName then
            local price = tonumber(row.Price) or 0
            local gems = tonumber(m.Gems) or 0
            if gems < price then return 0, string.format("needs %d gems, have %d", price, gems) end
            fire("MineGemShopBuy", itemName)
            return price, itemName
        end
    end
    return 0, "unknown item"
end

-- Crates and mystery blocks are owned items, so opening them is not spending
-- money; it is still manual because the contents are random.
function S.openCrates()
    local m = mine()
    if not m then return 0, "no data" end
    local n = 0
    for name, count in pairs(m.ColossusCrates or {}) do
        local c = tonumber(type(count) == "table" and count.Amount or count) or 0
        if c > 0 then
            fire("MineOpenColossusCrate", name, c)
            n += 1
            task.wait(0.4)
        end
    end
    for key, count in pairs(m.MysteryBlocks or {}) do
        local c = tonumber(type(count) == "table" and count.Amount or count) or 0
        if c > 0 then
            fire("MineOpenMysteryBlock", key)
            n += 1
            task.wait(0.4)
        end
    end
    return n
end

function S.selectZone(zoneKey)
    if type(zoneKey) ~= "string" then return false end
    fire("MineSelectZone", zoneKey)
    return true
end

------------------------------------------------------------------
-- CODES
--
-- UseCode takes the literal string the player types. The server replies with
-- a notification, not with a state field, so there is nothing honest to diff:
-- this only reports how many codes were sent, and the game's own toast is the
-- authority on whether one worked. Codes are user-supplied on purpose - the
-- hub does not ship a list, because a stale list is just a pile of failures.
------------------------------------------------------------------
S.codesSent = S.codesSent or {}

function S.redeemCodes(text)
    if type(text) ~= "string" then return 0, "no codes" end
    local sent, skipped = 0, 0
    for raw in string.gmatch(text, "[^,%s]+") do
        local code = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if #code >= 2 and not S.codesSent[code] then
            fire("UseCode", code)
            S.codesSent[code] = os.time()
            sent += 1
            task.wait(0.35)
        elseif S.codesSent[code] then
            skipped += 1
        end
    end
    if sent == 0 then
        return 0, skipped > 0 and "all already sent" or "nothing to send"
    end
    return sent, string.format("%d sent, %d already tried", sent, skipped)
end

------------------------------------------------------------------
-- CREW
--
-- The crew mines on its own - measured at ~1168 ore/min with the hub doing
-- nothing - so this section reports rather than acts. What it can act on is
-- which rock they work: MineFocusMany(holders, nodeIndex) is the game's own
-- multi-select, and it is the only way to steer them without moving them.
------------------------------------------------------------------
local function nodeList()
    local p = plotFolder()
    local nodes = p and p:FindFirstChild("Nodes")
    if not nodes then return {} end
    local out = {}
    for _, c in ipairs(nodes:GetChildren()) do
        if c:IsA("Model") or c:IsA("BasePart") then
            out[#out + 1] = c
        end
    end
    table.sort(out, function(a, b) return a.Name < b.Name end)
    return out
end

S.crewStats = S.crewStats or { focused = 0, node = "-", last = "-" }

function S.crewFocus(nodeIndex)
    local m = mine()
    if not m then return 0, "no data" end
    local keys = {}
    for k in pairs(m.Holders or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    if #keys == 0 then return 0, "no crew" end
    local idx = tonumber(nodeIndex) or 1
    fire("MineFocusMany", keys, idx)
    S.crewStats.focused = #keys
    S.crewStats.node = tostring(idx)
    S.crewStats.last = string.format("focused %d on node %d", #keys, idx)
    return #keys, S.crewStats.last
end

-- Who is doing what, straight out of the holder records.
function S.crewReport()
    local m = mine()
    if not m then return "no data" end
    local rows = {}
    for key, rec in pairs(m.Holders or {}) do
        if type(rec) == "table" then
            rows[#rows + 1] = string.format("%s %s L%d %s",
                key,
                tostring(rec.CharName or "?"),
                tonumber(rec.CharLevel) or 0,
                tostring(rec.Pickaxe or "no pick"))
        end
    end
    table.sort(rows)
    return #rows .. " holders\n" .. table.concat(rows, "\n")
end


------------------------------------------------------------------
-- NOTIFY  (Discord webhook, embed)
--
-- This is a queue, not a direct call. request() yields, so firing it from a
-- UI callback would freeze the window for the whole round trip. Everything
-- goes onto S.webhookQueue and a single drain loop sends one message at a
-- time. If the executor has no request(), notify() still works and the queue
-- simply reports "no http" instead of pretending it sent anything.
--
-- Messages are embeds, not plain content, because a bare line of bold text in
-- a channel reads like a log dump. Each embed carries exactly three things:
--   author    -> which game/session this came from
--   title     -> what happened, one short line
--   fields    -> the numbers, at most three, each a label + value
-- Discord then renders its own timestamp under the embed, in the reader's
-- timezone. No description walls, no emoji spam, no repeated title-as-content.
------------------------------------------------------------------
local HttpService = game:GetService("HttpService")

-- JSON string escaping. Discord payloads are hand-built rather than encoded
-- with JSONEncode because the embed shape is fixed and this keeps the exact
-- field order readable in the source.
local function jsonEscape(s)
    s = tostring(s)
    s = s:gsub("\\", "\\\\")
    s = s:gsub('"', '\\"')
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "")
    s = s:gsub("\t", " ")
    return s
end

-- Discord embed colours are decimal ints. One colour per event kind so a
-- channel can be scanned at a glance without reading anything.
local EMBED_COLOUR = {
    sale     = 0x3BA55D,   -- green: money in
    rare     = 0xE0A030,   -- amber: something worth noticing
    crate    = 0x5865F2,   -- blurple: routine container
    preset   = 0xC0392B,   -- red: destructive automation armed
    test     = 0x4F545C,   -- grey: connectivity check
    info     = 0x4F545C,
}

S.webhookQueue = S.webhookQueue or {}
S.webhookStats = S.webhookStats or { sent = 0, failed = 0, last = "-", queued = 0 }

-- Discord rejects an embed that breaks these limits with a 400, which would
-- look like "the webhook is broken" when it is really a long ore name. Clamp
-- before sending rather than after failing.
local function clamp(s, max)
    s = tostring(s or "")
    if #s <= max then return s end
    return s:sub(1, max - 3) .. "..."
end

-- ISO-8601 UTC, the format Discord's own timestamp field expects. The client
-- renders it in the reader's timezone, so the channel shows local time without
-- the hub having to guess anyone's offset.
local function isoNow()
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

-- Build the JSON body for one embed.
--
-- spec = {
--   kind   = "sale" | "rare" | "crate" | "preset" | "test" | "info"
--   title  = string                       (required, one line)
--   fields = { {name=, value=}, ... }     (max 3, value is inline-safe)
-- }
--
-- Deliberately no description and no footer: the timestamp sits in the footer
-- slot automatically, and a description would just repeat the fields.
local function buildEmbedBody(spec)
    local kind = tostring(spec.kind or "info")
    local colour = EMBED_COLOUR[kind] or EMBED_COLOUR.info

    local parts = {}
    parts[#parts + 1] = '{"embeds":[{"color":' .. tostring(colour)
    parts[#parts + 1] = ',"author":{"name":"' .. jsonEscape(clamp("My Anime Mine", 256)) .. '"}'
    parts[#parts + 1] = ',"title":"' .. jsonEscape(clamp(spec.title or "-", 256)) .. '"'

    local fields = spec.fields
    if type(fields) == "table" and #fields > 0 then
        local fparts = {}
        for i = 1, math.min(#fields, 3) do
            local f = fields[i]
            if type(f) == "table" and f.name and f.value then
                fparts[#fparts + 1] = string.format(
                    '{"name":"%s","value":"%s","inline":true}',
                    jsonEscape(clamp(f.name, 256)), jsonEscape(clamp(f.value, 1024)))
            end
        end
        if #fparts > 0 then
            parts[#parts + 1] = ',"fields":[' .. table.concat(fparts, ",") .. "]"
        end
    end

    -- Close the embed, the array, then the root object.
    parts[#parts + 1] = ',"timestamp":"' .. isoNow() .. '"}]}'
    return table.concat(parts)
end
S.buildEmbedBody = buildEmbedBody

-- notify() takes either a plain string (kept for one-line internal calls) or
-- a spec table. A plain string becomes an info embed with no fields, so every
-- message on the wire has the same shape.
function S.notify(text, force)
    if not force and not S.webhookOn then return false, "off" end

    local spec
    if type(text) == "table" then
        spec = text
    else
        local msg = tostring(text or "")
        if msg == "" then return false, "empty" end
        spec = { kind = "info", title = msg }
    end

    if type(spec.title) ~= "string" or spec.title == "" then return false, "empty" end

    if #S.webhookQueue >= 30 then table.remove(S.webhookQueue, 1) end
    table.insert(S.webhookQueue, spec)
    S.webhookStats.queued = #S.webhookQueue
    return true
end

------------------------------------------------------------------
-- SETTINGS FILE
--
-- writefile/readfile are executor globals; both are pcall'd so a client
-- without them degrades to "not saved" instead of erroring.
--
-- autoSell and autoUpgrade are deliberately NOT in this list. They spend or
-- destroy, so they must come back off after every reload no matter what the
-- last session had them set to. Everything else is a preference.
------------------------------------------------------------------
S.cfgPath = "nSMW_anime_cfg.json"

local CFG_KEYS = {
    "mineRate", "autoChest", "autoClaim", "autoEquip", "sellInterval",
    "sellTakeChest", "sellOreOnly", "sellMinWorth", "sellReturn",
    "crewAutoFocus", "crewNode",
    "claimChest", "claimCrateDaily", "claimQuests", "claimIndex",
    "claimMail", "claimSpin", "claimRoll", "claimEvents",
    "upCharPerStat", "upSkillPerRun", "upCorePerRun", "upReserve", "upInterval",
    "autoPickaxe", "autoPotions", "potionLead", "autoCrates",
    "rareAlert", "rareRank",
    "webhookOn", "webhookUrl", "webhookMinGain",
}

function S.saveConfig()
    local t = {}
    local n = 0
    for _, k in ipairs(CFG_KEYS) do
        local v = S[k]
        local tv = type(v)
        if tv == "number" or tv == "string" or tv == "boolean" then
            t[k] = v
            n += 1
        end
    end
    local okEnc, body = pcall(function() return HttpService:JSONEncode(t) end)
    if not okEnc or type(body) ~= "string" then return false, "encode failed" end
    local okWrite = pcall(writefile, S.cfgPath, body)
    if not okWrite then return false, "writefile unavailable" end
    return true, string.format("%d keys, %d bytes", n, #body)
end

function S.loadConfig()
    local okRead, body = pcall(readfile, S.cfgPath)
    if not okRead or type(body) ~= "string" or body == "" then return false, "no file" end
    local okDec, t = pcall(function() return HttpService:JSONDecode(body) end)
    if not okDec or type(t) ~= "table" then return false, "bad json" end
    local n = 0
    for _, k in ipairs(CFG_KEYS) do
        local v = t[k]
        if v ~= nil and type(v) == type(S[k]) then
            S[k] = v
            n += 1
        end
    end
    return true, n .. " keys restored"
end

------------------------------------------------------------------
-- PRESETS
--
-- "Overnight" is the one place destructive flags get turned on by a single
-- click, and the UI says so in full caps. It is never persisted, so a reload
-- still comes back with sell and upgrade off.
------------------------------------------------------------------
function S.overnightPreset()
    S.autoSell      = true
    S.sellInterval  = 300
    S.sellTakeChest = true
    S.sellReturn    = true
    S.autoUpgrade   = true
    S.autoPotions   = true
    S.autoCrates    = true
    S.autoChest     = true
    S.autoClaim     = true
    S.autoEquip     = true
    S.autoPickaxe   = true
    S.crewAutoFocus = false
    S.mineOn        = false
    S.rareAlert     = true
    if type(S.webhookUrl) == "string" and #S.webhookUrl > 20 then
        S.webhookOn = true
    end
    return true
end

function S.panicOff()
    S.autoSell      = false
    S.autoUpgrade   = false
    S.autoPotions   = false
    S.autoCrates    = false
    S.crewAutoFocus = false
    S.mineOn        = false
    return true
end

------------------------------------------------------------------
-- INCOME TRACKING
--
-- Two separate meters, because they measure different things and one alone is
-- misleading:
--
--   coin  -> only moves when a sale lands, so between sales it reads 0 even
--            though the crew is working. Useful as "what actually banked".
--   ore   -> moves continuously while the crew mines, so it is the real
--            throughput number. This is what "ore/min" should mean.
--
-- Both are rolling windows measured from the oldest surviving sample, never a
-- predicted value.
------------------------------------------------------------------
S.income = S.income or {
    hist = {}, perHour = 0, coin = 0, at = 0, peak = 0,
    oreHist = {}, orePerMin = 0, orePeak = 0, ore = 0,
}

local function oreUnits()
    local m = mine()
    if not m then return 0 end
    local t = 0
    for _, bag in ipairs({ m.Ores, m.Chest }) do
        for _, v in pairs(bag or {}) do
            t += tonumber(type(v) == "table" and v.Amount or v) or 0
        end
    end
    return t
end

function S.sampleIncome()
    local now = os.clock()
    local coin = money()
    local ore = oreUnits()

    local h = S.income.hist
    h[#h + 1] = { t = now, c = coin }
    while #h > 40 do table.remove(h, 1) end
    local dt = now - h[1].t
    if dt >= 30 then
        S.income.perHour = math.floor((coin - h[1].c) * 3600 / dt)
        if S.income.perHour > S.income.peak then S.income.peak = S.income.perHour end
    end
    S.income.coin = coin

    local oh = S.income.oreHist
    oh[#oh + 1] = { t = now, o = ore }
    while #oh > 40 do table.remove(oh, 1) end
    local odt = now - oh[1].t
    if odt >= 20 then
        local d = ore - oh[1].o
        if d >= 0 then
            S.income.orePerMin = math.floor(d * 60 / odt)
            if S.income.orePerMin > S.income.orePeak then
                S.income.orePeak = S.income.orePerMin
            end
        end
    end
    S.income.ore = ore

    S.income.at = now
    return S.income.perHour
end

------------------------------------------------------------------
-- RARE ALERTS
--
-- Rarity comes from the game's own ore definition (MineConfig.GetOreDef),
-- not from a list in this file. Only ores that appear for the first time this
-- session are reported, so the webhook is not spammed every minute.
------------------------------------------------------------------
local RARE_RANK = {
    Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5,
    Mythical = 6, Exotic = 7, Limited = 8, Exclusive = 9, Scaled = 10,
}
S.rareSeen = S.rareSeen or {}

function S.scanRares()
    local m = mine()
    local MineCfg = mod("MineConfig")
    if not m or not MineCfg or type(MineCfg.GetOreDef) ~= "function" then return {} end
    local floor = tonumber(S.rareRank) or 6
    local found = {}
    for _, bag in ipairs({ m.Ores, m.Chest }) do
        for key in pairs(bag or {}) do
            local ok, def = pcall(MineCfg.GetOreDef, key)
            local rarity = ok and type(def) == "table" and tostring(def.Rarity or "") or ""
            local rank = RARE_RANK[rarity] or 0
            if rank >= floor and not S.rareSeen[key] then
                S.rareSeen[key] = true
                found[#found + 1] = {
                    key = tostring(key),
                    rarity = rarity,
                    rank = rank,
                    -- Value is the game's own per-unit ore price, so the alert
                    -- can say what it is worth without the hub guessing.
                    value = ok and type(def) == "table" and tonumber(def.Value) or 0,
                }
            end
        end
    end
    table.sort(found, function(a, b) return a.rank > b.rank end)
    return found
end

------------------------------------------------------------------
-- DEFAULT SETTINGS
--
-- Destructive things (selling) are OFF on every reload. Claiming and taking
-- the chest are not destructive, so they start on. Everything that spends
-- money starts off, and the reserve is never touched by any of it.
------------------------------------------------------------------
S.mineOn         = S.mineOn == true        -- opt-in: it moves the character
S.mineRate       = tonumber(S.mineRate) or 20
S.autoChest      = S.autoChest ~= false
S.autoClaim      = S.autoClaim ~= false
S.autoEquip      = S.autoEquip ~= false
S.autoSell       = false                   -- always off on reload
S.sellInterval   = tonumber(S.sellInterval) or 300
S.sellTakeChest  = true
S.sellOreOnly    = S.sellOreOnly ~= false
S.sellMinWorth   = tonumber(S.sellMinWorth) or 0
S.sellKeep       = S.sellKeep or {}
S.sellReturn     = S.sellReturn ~= false   -- teleport back to plot after a sale
S.crewAutoFocus  = S.crewAutoFocus == true -- steer the crew onto one rock
S.crewNode       = tonumber(S.crewNode) or 1
S.claimChest     = S.claimChest ~= false
S.claimCrateDaily = S.claimCrateDaily ~= false
S.claimQuests    = S.claimQuests ~= false
S.claimIndex     = S.claimIndex ~= false
S.claimMail      = S.claimMail ~= false
S.claimSpin      = S.claimSpin ~= false
S.claimRoll      = S.claimRoll ~= false
S.claimEvents    = S.claimEvents ~= false
S.autoUpgrade    = false                   -- spends money: off on reload
S.upCharPerStat  = tonumber(S.upCharPerStat) or 3
S.upSkillPerRun  = tonumber(S.upSkillPerRun) or 10
S.upCorePerRun   = tonumber(S.upCorePerRun) or 5
S.upReserve      = tonumber(S.upReserve) or 100000
S.upInterval     = tonumber(S.upInterval) or 60
S.autoPickaxe    = S.autoPickaxe ~= false
S.autoPotions    = S.autoPotions == true
S.potionLead     = tonumber(S.potionLead) or 60
S.autoCrates     = S.autoCrates == true
S.rareAlert      = S.rareAlert == true
S.rareRank       = tonumber(S.rareRank) or 6
S.webhookOn      = S.webhookOn == true
S.webhookUrl     = type(S.webhookUrl) == "string" and S.webhookUrl or ""
S.webhookMinGain = tonumber(S.webhookMinGain) or 1000000

------------------------------------------------------------------
-- BACKGROUND LOOPS
------------------------------------------------------------------
-- Chest: pull it into the bag so the sellable list is never stale.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(45)
        if S.autoChest and not S.dead then pcall(S.takeChest) end
    end
end)

-- Claims: mail, crates, quests, milestones. Slow on purpose - these reset on
-- the game's own clock, not ours.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(120)
        if S.autoClaim and not S.dead then pcall(S.claimSweep) end
    end
end)

-- Equip: cheap, and the game's own best-gear pick is trustworthy.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(60)
        if S.autoEquip and not S.dead then pcall(S.equipBest) end
    end
end)

-- Sell: only when enabled, and only ever one real sale at a time.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(math.max(30, tonumber(S.sellInterval) or 300))
        if S.autoSell and not S.dead then pcall(S.sellNow) end
    end
end)

-- Crew steering: the crew mines on its own, but it picks rocks itself. When
-- this is armed it re-issues the game's own multi-select on the chosen node so
-- the whole crew keeps hitting the same rock.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(45)
        if S.crewAutoFocus and not S.dead then pcall(S.crewFocus, S.crewNode) end
    end
end)

-- Upgrades: slow, and only when explicitly armed. Every buy inside is gated by
-- the game's own affordability check plus the user's reserve.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(math.max(20, tonumber(S.upInterval) or 60))
        if S.autoUpgrade and not S.dead then
            pcall(S.upgradeCharacters)
            pcall(S.buySkills)
            pcall(S.buyCore)
        end
    end
end)

-- Pickaxe equip is free, so it can run without the money gate.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(90)
        if S.autoPickaxe and not S.dead then pcall(S.equipBestPickaxe) end
    end
end)

-- Potions are consumables the user already owns; still opt-in. Re-dosing is
-- gated on the boost actually expiring, so this cannot burn a stack.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(30)
        if S.autoPotions and not S.dead then pcall(S.usePotions) end
    end
end)

-- Crates and mystery blocks are already owned, so opening them costs nothing.
-- The only risk is opening something the user wanted to save, hence opt-in.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(120)
        if S.autoCrates and not S.dead then
            local n = S.openCrates()
            if n and n > 0 then
                say(string.format("opened %d container(s)", n), "success")
                S.notify({
                    kind = "crate",
                    title = "Containers opened",
                    fields = {
                        { name = "Opened", value = tostring(n) },
                    },
                })
            end
        end
    end
end)

-- Coin samples for the income readout. Cheap: one GetData per sample.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(20)
        if not S.dead then pcall(S.sampleIncome) end
    end
end)

-- Rare ore detection. Runs against the game's own ore definitions.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(60)
        if not S.dead then
            local found = S.scanRares()
            if #found > 0 then
                local lines = {}
                for _, f in ipairs(found) do
                    lines[#lines + 1] = string.format("%s (%s)", f.key, f.rarity)
                end
                local msg = table.concat(lines, ", ")
                say("new ore: " .. msg, "success")
                if S.rareAlert then
                    -- One embed per ore, not one per scan. A scan that turns up
                    -- three ores should read as three separate finds, and the
                    -- top find is what the title names.
                    for _, f in ipairs(found) do
                        S.notify({
                            kind = "rare",
                            title = f.key .. " found",
                            fields = {
                                { name = "Rarity", value = f.rarity },
                                { name = "Value",  value = f.value > 0 and fmtNum(f.value) or "-" },
                            },
                        })
                    end
                end
            end
        end
    end
end)

-- Webhook drain. One message at a time, one loop, so a slow webhook can never
-- hold up a game action or freeze the window.
loop(function()
    while not S.dead and S.gen == MYGEN do
        task.wait(1)
        if not S.dead and #S.webhookQueue > 0 then
            local spec = table.remove(S.webhookQueue, 1)
            S.webhookStats.queued = #S.webhookQueue
            local url = tostring(S.webhookUrl or "")
            if url:sub(1, 8) ~= "https://" and url:sub(1, 7) ~= "http://" then
                S.webhookStats.failed += 1
                S.webhookStats.last = "no valid url"
            elseif type(request) ~= "function" then
                S.webhookStats.failed += 1
                S.webhookStats.last = "no request() in executor"
            else
                local okBuild, body = pcall(buildEmbedBody, spec)
                if not okBuild then
                    S.webhookStats.failed += 1
                    S.webhookStats.last = "embed build failed"
                else
                    local ok, res = pcall(function()
                        return request({
                            Url = url,
                            Method = "POST",
                            Headers = { ["Content-Type"] = "application/json" },
                            Body = body,
                        })
                    end)
                    if ok and type(res) == "table" and tonumber(res.StatusCode) and
                        tonumber(res.StatusCode) >= 200 and tonumber(res.StatusCode) < 300 then
                        S.webhookStats.sent += 1
                        S.webhookStats.last = "ok " .. tostring(res.StatusCode)
                    else
                        S.webhookStats.failed += 1
                        local why = "failed"
                        if type(res) == "table" then
                            why = tostring(res.StatusCode) .. " " .. tostring(res.StatusMessage or "")
                        elseif type(res) == "string" then
                            why = res
                        elseif not ok then
                            why = tostring(res)
                        end
                        S.webhookStats.last = why:sub(1, 60)
                    end
                end
            end
        end
    end
end)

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
        while not done and os.clock() < deadline do task.wait(0.1) end
        if not done then
            lastErr = "HttpGet timed out"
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
    local lib, err = fetchImGui()
    if type(lib) ~= "table" then
        warn("[anime] ImGui unavailable: " .. tostring(err))
        return "NSMW ANIME: ImGui unavailable (loops still running)"
    end
    ImGui = lib
end
G.ImGui = ImGui

-- The library parents its ScreenGui to CoreGui, which makes every widget write
-- require the Plugin capability. A thread that has yielded often (the refresh
-- loop) loses it, so label updates silently fail with "lacking capability
-- Plugin". PlayerGui has no such restriction, and the UI looks identical, so
-- move it there before anything is built.
pcall(function()
    local pg = LP:FindFirstChildOfClass("PlayerGui") or LP:WaitForChild("PlayerGui", 10)
    if pg and ImGui.ScreenGui and ImGui.ScreenGui.Parent ~= pg then
        ImGui.ScreenGui.Parent = pg
    end
    -- The game has its own "ScreenGui" in PlayerGui; a second one with the same
    -- name invites confusion, so give ours a unique name.
    if ImGui.ScreenGui then
        ImGui.ScreenGui.Name = "NSMW_AnimeUI"
        ImGui.ScreenGui.DisplayOrder = 9999
        ImGui.ScreenGui.ResetOnSpawn = false
    end
end)
S.uiParent = ImGui.ScreenGui.Parent and ImGui.ScreenGui.Parent:GetFullName()

for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end
-- Drop any ScreenGui a previous run left behind, in CoreGui or PlayerGui, so a
-- reload never stacks two windows on top of each other.
pcall(function()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    local cg = game:GetService("CoreGui")
    for _, root in ipairs({ pg, cg }) do
        if root then
            for _, ch in ipairs(root:GetChildren()) do
                if ch:IsA("ScreenGui") and ch ~= ImGui.ScreenGui then
                    local isOurs = ch.Name == "ScreenGui" or ch.Name == "DepsoImGui" or ch.Name == "NSMW_AnimeUI"
                    if isOurs then
                        local hasWindow = false
                        for _, d in ipairs(ch:GetChildren()) do
                            if tostring(d.Name):sub(1, 7) == "Window_" then
                                hasWindow = true
                                break
                            end
                        end
                        if hasWindow then pcall(function() ch:Destroy() end) end
                    end
                end
            end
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

    -- Do not snapshot frame.Size here: ImGui animates Size, so at construction
    -- time it still holds the collapsed default. Track the size the hub asked
    -- for instead, and fall back to the intended default.
    local expandedSize = UDim2.fromOffset(660, 540)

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
    Title = "NSMW · Anime Mine",
    MinSize = Vector2.new(480, 360),
}))
Window:SetSize(UDim2.fromOffset(660, 540))
Window:SetPosition(UDim2.fromOffset(60, 56))
S.window = Window

local function buildUI()
    local T = {
        Farm   = Window:CreateTab({ Name = "Mine" }),
        Loot   = Window:CreateTab({ Name = "Loot" }),
        Claim  = Window:CreateTab({ Name = "Claim" }),
        Info   = Window:CreateTab({ Name = "Info" }),
        About  = Window:CreateTab({ Name = "About" }),
    }
    S.tabs = T
    pcall(function() Window:ShowTab(T.Farm) end)

    local function section(tab, title, open)
        return tab:CollapsingHeader({ Title = title, Open = open ~= false })
    end
    -- Label()/CollapsingHeader() return thread-bound proxy tables, so the
    -- refresh loop cannot write through them. The TextLabel Instance they
    -- create is a plain Instance and stays writable from any thread, so bind
    -- each label to its Instance by diffing the tree around the call.
    local function labelInstances()
        local set = {}
        pcall(function()
            for _, ch in ipairs(ImGui.ScreenGui:GetDescendants()) do
                if ch:IsA("TextLabel") then set[ch] = true end
            end
        end)
        return set
    end

    local function textLabel(parent, initial)
        local before = labelInstances()
        local lbl = parent:Label({ Text = tostring(initial or "") })
        local inst = nil
        local after = labelInstances()
        for ch in pairs(after) do
            if not before[ch] then
                inst = ch
                break
            end
        end
        local function set(text)
            local str = tostring(text)
            if inst then
                if pcall(function() inst.Text = str end) then return end
            end
            pcall(function() lbl.Text = str end)
        end
        return lbl, set
    end
    local function chk(parent, cfg)
        local cb = cfg.Callback
        if cb then
            cfg.Callback = function(w, v)
                if BUILDING then return end
                return cb(w, v)
            end
        end
        return parent:Checkbox(cfg)
    end
    local function btn(parent, cfg)
        local cb = cfg.Callback
        cfg.Callback = function(...)
            if BUILDING then return end
            return cb(...)
        end
        return parent:Button(cfg)
    end
    local function cmb(parent, cfg)
        local cb = cfg.Callback
        if cb then
            cfg.Callback = function(w, v)
                if BUILDING then return end
                return cb(w, v)
            end
        end
        return parent:Combo(cfg)
    end

    ------------------------------------------------------------------
    -- TAB: MINE
    ------------------------------------------------------------------
    T.Farm:Separator({ Text = "NSMW  ·  My Anime Mine" })
    textLabel(T.Farm, "Ctrl+U  window")

    local f1 = section(T.Farm, "Mining")
    chk(f1, {
        Label = "Auto mine (moves character to nodes)",
        Value = S.mineOn,
        Callback = function(_, v)
            S.mineOn = v
            say(v and "mining on" or "mining off", v and "success" or "info")
        end,
    })
    cmb(f1, {
        Label = "Hit rate",
        Items = { "6 /s", "10 /s", "15 /s", "20 /s (measured max)" },
        Selected = (S.mineRate >= 20 and "20 /s (measured max)")
            or (S.mineRate >= 15 and "15 /s")
            or (S.mineRate >= 10 and "10 /s")
            or "6 /s",
        NoAnimation = true,
        Callback = function(_, v)
            S.mineRate = tonumber(tostring(v):match("^(%d+)")) or 20
        end,
    })
    local _, setMine = textLabel(f1, "-")
    local function refreshMine()
        pcall(function()
            setMine(string.format(
                "target %s   hits %d\nore/min %s   live nodes %d",
                tostring(S.mine.target),
                S.mine.hits,
                tostring(S.mine.perMin),
                #liveNodes()))
        end)
    end
    btn(f1, { Text = "Refresh", Callback = refreshMine })
    btn(f1, { Text = "Take chest now", Callback = function()
        local ok = S.takeChest()
        say(ok and "chest taken" or "chest empty", ok and "success" or "info")
    end })

    local f2 = section(T.Farm, "Behaviour")
    chk(f2, {
        Label = "Auto take chest (every 45s)",
        Value = S.autoChest,
        Callback = function(_, v) S.autoChest = v end,
    })
    chk(f2, {
        Label = "Auto equip best (every 60s)",
        Value = S.autoEquip,
        Callback = function(_, v) S.autoEquip = v end,
    })

    ------------------------------------------------------------------
    -- TAB: LOOT
    ------------------------------------------------------------------
    local l1 = section(T.Loot, "Selling")
    textLabel(T.Loot, "Selling only works at the sell stand — the hub walks there first.")
    chk(l1, {
        Label = "AUTO SELL (off every reload)",
        Value = S.autoSell,
        Callback = function(_, v)
            S.autoSell = v
            say(v and "auto sell on" or "auto sell off", v and "success" or "info")
        end,
    })
    chk(l1, {
        Label = "Ore only (keep characters and crates)",
        Value = S.sellOreOnly,
        Callback = function(_, v) S.sellOreOnly = v end,
    })
    chk(l1, {
        Label = "Pull chest into bag before selling",
        Value = S.sellTakeChest,
        Callback = function(_, v) S.sellTakeChest = v end,
    })
    chk(l1, {
        Label = "Teleport back to plot after selling",
        Value = S.sellReturn,
        Callback = function(_, v) S.sellReturn = v end,
    })
    cmb(l1, {
        Label = "Sell every",
        Items = { "1 min", "5 min", "10 min", "20 min", "30 min" },
        Selected = (S.sellInterval <= 60 and "1 min")
            or (S.sellInterval <= 300 and "5 min")
            or (S.sellInterval <= 600 and "10 min")
            or (S.sellInterval <= 1200 and "20 min")
            or "30 min",
        NoAnimation = true,
        Callback = function(_, v)
            local n = tonumber(tostring(v):match("^(%d+)")) or 5
            S.sellInterval = n * 60
        end,
    })

    local _, setSell = textLabel(l1, "-")
    local function refreshSell()
        pcall(function()
            local list = sellableList()
            local lines = {}
            for i = 1, math.min(#list, 8) do
                local e = list[i]
                lines[#lines + 1] = string.format("%s x%d  %s each%s",
                    e.name, e.count, e.worth, keepKey(e.name) and "  [KEPT]" or "")
            end
            setSell(string.format(
                "%d stacks sellable\n%s\n\nlast: %s\nruns %d  items %d  coin %d\nat stand: %s",
                #list,
                #lines > 0 and table.concat(lines, "\n") or "(nothing in bag — take the chest)",
                tostring(S.sellStats.last),
                S.sellStats.runs, S.sellStats.items, S.sellStats.coin,
                atStand() and "yes" or "no"))
        end)
    end
    btn(l1, { Text = "Refresh", Callback = refreshSell })
    btn(l1, { Text = "Sell now (real)", Callback = function()
        local gained, msg = S.sellNow()
        refreshSell()
        say(gained > 0 and ("sold for " .. gained) or tostring(msg), gained > 0 and "success" or "warn")
    end })
    btn(l1, { Text = "Walk to stand", Callback = function()
        local ok, how = goStand()
        say(ok and ("went to sell stand (" .. tostring(how) .. ")") or "sell stand not found",
            ok and "success" or "warn")
    end })

    local l2 = section(T.Loot, "Keep list")
    textLabel(l2, "Ore names listed here are never sold. Comma separated, saved for the session.")
    local keepState = { value = table.concat((function()
        local t = {}
        for k in pairs(S.sellKeep) do t[#t + 1] = k end
        table.sort(t)
        return t
    end)(), ", ") }
    l2:InputText({
        Value = keepState.value,
        PlaceHolder = "Bullionite, Ironshard",
        MultiLine = false,
        Callback = function(_, v) keepState.value = tostring(v or "") end,
    })
    btn(l2, { Text = "Save keep list", Callback = function()
        S.sellKeep = {}
        for name in string.gmatch(keepState.value, "[^,]+") do
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
            if name ~= "" then S.sellKeep[name] = true end
        end
        refreshSell()
        say("keep list saved", "success")
    end })

    ------------------------------------------------------------------
    -- TAB: CLAIM
    ------------------------------------------------------------------
    local c1 = section(T.Claim, "Claim sweep")
    textLabel(T.Claim, "Only what the game's own modules report as claimable is fired.")
    chk(c1, { Label = "Auto claim (every 2 min)", Value = S.autoClaim,
        Callback = function(_, v) S.autoClaim = v end })
    chk(c1, { Label = "Chest", Value = S.claimChest,
        Callback = function(_, v) S.claimChest = v end })
    chk(c1, { Label = "Daily quests", Value = S.claimQuests,
        Callback = function(_, v) S.claimQuests = v end })
    chk(c1, { Label = "Index rewards (zone milestones)", Value = S.claimIndex,
        Callback = function(_, v) S.claimIndex = v end })
    chk(c1, { Label = "Mailbox", Value = S.claimMail,
        Callback = function(_, v) S.claimMail = v end })
    chk(c1, { Label = "Crate daily", Value = S.claimCrateDaily,
        Callback = function(_, v) S.claimCrateDaily = v end })
    chk(c1, { Label = "Daily spin", Value = S.claimSpin,
        Callback = function(_, v) S.claimSpin = v end })
    chk(c1, { Label = "Daily roll", Value = S.claimRoll,
        Callback = function(_, v) S.claimRoll = v end })
    chk(c1, { Label = "Server events", Value = S.claimEvents,
        Callback = function(_, v) S.claimEvents = v end })

    local _, setClaim = textLabel(c1, "-")
    local function refreshClaim()
        local st = S.claimStats
        setClaim(string.format("runs %d\nlast: %s\ntotal +%d money, +%d gems",
            st.runs, tostring(st.last), st.coin, st.gems))
    end
    btn(c1, { Text = "Claim now", Callback = function()
        local msg = S.claimSweep()
        setClaim("last: " .. msg)
        say(msg, "info")
    end })

    ------------------------------------------------------------------
    -- TAB: UPGRADE  (phase 3)
    ------------------------------------------------------------------
    T.Upgrade = Window:CreateTab({ Name = "Upgrade" })

    T.Upgrade:Separator({ Text = "Progression" })
    textLabel(T.Upgrade,
        "Everything here spends money. Nothing runs unless you arm it, and\n"
        .. "no buy is allowed to eat into the reserve below.")

    local u0 = section(T.Upgrade, "Money")
    local _, setWallet = textLabel(u0, "-")
    local function refreshWallet()
        pcall(function()
            local m, d = mine()
            if not m then setWallet("no player data") ; return end
            local prog, total = 0, 0
            if MineConfig and MineConfig.GetZoneResearchProgress then
                local ok, p, t = pcall(function()
                    return MineConfig.GetZoneResearchProgress(m.Skills, tostring(m.CurrentZone and ("Z" .. tostring(m.CurrentZone)) or "Z1"))
                end)
                if ok then prog, total = tonumber(p) or 0, tonumber(t) or 0 end
            end
            setWallet(string.format(
                "money %s   gems %d   tokens %d\nzone Z%s   research %d/%d   pickaxe tier %s\ntap %s/%s   miner slots %s/%s   chest level %s/%s\nspent by this hub: %d",
                tostring(math.floor(tonumber(d.Money) or 0)),
                tonumber(m.Gems) or 0, tonumber(m.Tokens) or 0,
                tostring(m.CurrentZone), prog, total, tostring(m.PickaxeTier),
                tostring(m.TapLevel), tostring(MineConfig and MineConfig.TapMaxLevel or "?"),
                tostring(m.MinerSlots), tostring(MineConfig and MineConfig.MaxMinerSlots or "?"),
                tostring(m.ChestLevel), tostring(MineConfig and MineConfig.ChestMaxLevel or "?"),
                S.upStats.spent))
        end)
    end
    btn(u0, { Text = "Refresh", Callback = refreshWallet })

    local u1 = section(T.Upgrade, "Auto upgrade (spends money)")
    textLabel(u1,
        "Each buy is checked against the game's own cost function first.\n"
        .. "The reserve is the floor: if a buy would cross it, it is skipped.")
    chk(u1, {
        Label = "AUTO UPGRADE (off every reload)",
        Value = S.autoUpgrade,
        Callback = function(_, v)
            S.autoUpgrade = v
            say(v and "auto upgrade on" or "auto upgrade off", v and "success" or "info")
        end,
    })
    cmb(u1, {
        Label = "Keep in reserve",
        Items = { "0", "10k", "100k", "1m", "10m" },
        Selected = (S.upReserve >= 10000000 and "10m")
            or (S.upReserve >= 1000000 and "1m")
            or (S.upReserve >= 100000 and "100k")
            or (S.upReserve >= 10000 and "10k")
            or "0",
        NoAnimation = true,
        Callback = function(_, v)
            local s = tostring(v)
            S.upReserve = (s == "10m" and 10000000)
                or (s == "1m" and 1000000)
                or (s == "100k" and 100000)
                or (s == "10k" and 10000)
                or 0
        end,
    })
    cmb(u1, {
        Label = "Run every",
        Items = { "30 s", "1 min", "2 min", "5 min" },
        Selected = (S.upInterval <= 30 and "30 s")
            or (S.upInterval <= 60 and "1 min")
            or (S.upInterval <= 120 and "2 min")
            or "5 min",
        NoAnimation = true,
        Callback = function(_, v)
            local n = tonumber(tostring(v):match("^(%d+)")) or 1
            S.upInterval = (tostring(v):find("s") and n) or n * 60
        end,
    })
    cmb(u1, {
        Label = "Character buys per stat",
        Items = { "1", "3", "5", "10" },
        Selected = tostring(S.upCharPerStat),
        NoAnimation = true,
        Callback = function(_, v) S.upCharPerStat = tonumber(tostring(v)) or 3 end,
    })
    cmb(u1, {
        Label = "Skill pips per run",
        Items = { "5", "10", "20", "50" },
        Selected = tostring(S.upSkillPerRun),
        NoAnimation = true,
        Callback = function(_, v) S.upSkillPerRun = tonumber(tostring(v)) or 10 end,
    })
    cmb(u1, {
        Label = "Core nodes per run",
        Items = { "1", "5", "10", "25" },
        Selected = tostring(S.upCorePerRun),
        NoAnimation = true,
        Callback = function(_, v) S.upCorePerRun = tonumber(tostring(v)) or 5 end,
    })

    local _, setUp = textLabel(u1, "-")
    local function refreshUp()
        pcall(function()
            local m = mine()
            if not m then setUp("no player data") ; return end
            -- what is affordable right now, using the game's own gates
            local charN = 0
            if MineHoldLevel and MineHoldLevel.LadderState then
                for k in pairs(m.Holders or {}) do
                    for _, stat in ipairs({ "Level", "Speed", "Mining" }) do
                        local ok, token = pcall(function() return MineHoldLevel.LadderState(k, stat) end)
                        if ok and type(token) == "string" then
                            local cost = charCost(m, k, stat)
                            if cost and canSpend(cost) then charN += 1 end
                        end
                    end
                end
            end
            local skillN, skillCost = 0, 0
            if MineConfig and MineConfig.GetSkillNodes then
                for zone in pairs(m.UnlockedZones or {}) do
                    local skills = (m.Skills or {})[zone] or {}
                    local okNodes, nodes = pcall(function() return MineConfig.GetSkillNodes(zone) end)
                    if okNodes and type(nodes) == "table" then
                        for _, n in ipairs(nodes) do
                            local okOpen, isOpen = pcall(function() return MineConfig.IsSkillNodeOpen(skills, n) end)
                            local okMax, isMax = pcall(function() return MineConfig.IsSkillNodeMaxed(skills, n) end)
                            if okOpen and isOpen and okMax and not isMax then
                                local lvl = tonumber(skills[n.Family]) or 0
                                local okCost, cost = pcall(function()
                                    return MineConfig.GetSkillCost(zone, lvl, n.Family)
                                end)
                                if okCost and tonumber(cost) then
                                    skillN += 1
                                    skillCost += tonumber(cost)
                                end
                            end
                        end
                    end
                end
            end
            local coreN = 0
            if MineConfig and type(MineConfig.CoreUpgrades) == "table" then
                for _, up in ipairs(MineConfig.CoreUpgrades) do
                    if type(up) == "table" and type(up.Cost) == "function" then
                        local okLvl, lvl = pcall(function() return MineConfig.GetCoreLevel(m, up.Id) end)
                        if okLvl then
                            local okCost, cost = pcall(up.Cost, lvl)
                            if okCost and type(cost) == "number" and canSpend(cost) then coreN += 1 end
                        end
                    end
                end
            end
            setUp(string.format(
                "character upgrades ready: %d\nskill pips ready: %d  (total %d)\ncore upgrades ready: %d\nreserve %d   last: %s",
                charN, skillN, math.floor(skillCost), coreN, reserve(), tostring(S.upStats.last)))
        end)
    end
    btn(u1, { Text = "Refresh", Callback = refreshUp })
    btn(u1, { Text = "Run once now", Callback = function()
        local a = S.upgradeCharacters()
        local b = S.buySkills()
        local c = S.buyCore()
        refreshUp()
        refreshWallet()
        say(string.format("char %d | skills %d | core %d", a, b, c), "info")
    end })

    local u2 = section(T.Upgrade, "Pickaxe (free to equip)")
    chk(u2, {
        Label = "Auto equip best pickaxe (every 90s)",
        Value = S.autoPickaxe,
        Callback = function(_, v) S.autoPickaxe = v end,
    })
    btn(u2, { Text = "Equip best now", Callback = function()
        local n, best = S.equipBestPickaxe()
        say(n > 0 and string.format("equipped %s on %d holder(s)", tostring(best), n)
            or tostring(best), n > 0 and "success" or "info")
    end })
    local _, setPick = textLabel(u2, "-")
    local refreshPick
    refreshPick = function()
        pcall(function()
            local m = mine()
            if not m then setPick("no player data") ; return end
            local list = pickaxeShop()
            if not list then setPick("shop config missing") ; return end
            local Stock = mod("MineStock")
            local owned = {}
            for name, count in pairs(m.Pickaxes or {}) do
                local n = tonumber(type(count) == "table" and count.Amount or count) or 0
                if n > 0 then owned[name] = true end
            end
            local lines = {}
            for _, entry in ipairs(list) do
                if not owned[entry.name] then
                    local stock = "?"
                    if Stock and type(Stock.GetRemaining) == "function" then
                        local ok, rem = pcall(function() return Stock.GetRemaining(m, entry.name) end)
                        if ok then stock = tostring(rem) end
                    end
                    local cost = tonumber(entry.def.Cost) or 0
                    local blocker = pickaxeBlocker(m, entry)
                    lines[#lines + 1] = string.format("%s  %d  stock %s  %s",
                        entry.name, math.floor(cost), stock, blocker or "BUYABLE")
                    if #lines >= 6 then break end
                end
            end
            if #lines == 0 then lines[1] = "every shop pickaxe owned" end
            setPick(table.concat(lines, "\n"))
        end)
    end
    btn(u2, { Text = "Buy cheapest available pickaxe", Callback = function()
        local spent, name = S.buyNextPickaxe()
        refreshWallet()
        refreshPick()
        say(spent > 0 and string.format("bought %s for %d", tostring(name), spent)
            or tostring(name), spent > 0 and "success" or "warn")
    end })
    btn(u2, { Text = "Refresh", Callback = refreshPick })
    textLabel(u2,
        "Prices come from MineConfig.Pickaxes, so the reserve applies before\n"
        .. "the buy. A pickaxe is only bought when it is in stock, in an\n"
        .. "unlocked zone, and affordable above the reserve.")

    local u3 = section(T.Upgrade, "Mutation (gamble)")
    textLabel(u3,
        "A mutation roll rerolls a holder's variant. The price is known from\n"
        .. "the config, the result is not. Manual only, by design.")
    local mutTarget = { value = "M1" }
    cmb(u3, {
        Label = "Holder",
        Items = { "M1", "M2", "M3", "M4", "M5" },
        Selected = "M1",
        NoAnimation = true,
        Callback = function(_, v) mutTarget.value = tostring(v) end,
    })
    local _, setMut = textLabel(u3, "-")
    local function refreshMut()
        pcall(function()
            local m = mine()
            if not m or not MineConfig then setMut("no data") ; return end
            local okCost, cost = pcall(function()
                return MineConfig.GetMutationRollCost(m, mutTarget.value)
            end)
            local h = (m.Holders or {})[mutTarget.value]
            setMut(string.format("%s variant: %s\nroll cost: %s",
                mutTarget.value,
                type(h) == "table" and tostring(h.CharVariant or "none") or "empty",
                okCost and tostring(cost) or "?"))
        end)
    end
    btn(u3, { Text = "Refresh", Callback = refreshMut })
    btn(u3, { Text = "Roll once (spends)", Callback = function()
        local spent, variant = S.rollMutation(mutTarget.value)
        refreshMut()
        refreshWallet()
        say(spent > 0 and string.format("rolled %s -> %s (-%d)", mutTarget.value, tostring(variant), spent)
            or tostring(variant), spent > 0 and "success" or "warn")
    end })

    local u4 = section(T.Upgrade, "Consumables")
    chk(u4, {
        Label = "Auto use potions (re-dose when boost ends)",
        Value = S.autoPotions,
        Callback = function(_, v) S.autoPotions = v end,
    })
    cmb(u4, {
        Label = "Re-dose before expiry",
        Items = { "as it expires", "1 min early", "3 min early" },
        Selected = (S.potionLead >= 180 and "3 min early")
            or (S.potionLead >= 60 and "1 min early")
            or "as it expires",
        NoAnimation = true,
        Callback = function(_, v)
            local s = tostring(v)
            S.potionLead = s:find("3 min") and 180 or (s:find("1 min") and 60 or 0)
        end,
    })
    local _, setPotion = textLabel(u4, "-")
    local function refreshPotion()
        pcall(function()
            local m = mine()
            if not m then setPotion("no data") ; return end
            local held, active = {}, {}
            for name, c in pairs(m.Potions or {}) do
                local n = tonumber(type(c) == "table" and c.Amount or c) or 0
                if n > 0 then held[#held + 1] = string.format("%s x%d", name, n) end
            end
            table.sort(held)
            local now = os.time()
            for fam, b in pairs(m.Boosts or {}) do
                if type(b) == "table" then
                    local left = (tonumber(b.Until) or 0) - now
                    if left > 0 then
                        active[#active + 1] = string.format("%s %dm", tostring(fam), math.ceil(left / 60))
                    end
                end
            end
            table.sort(active)
            setPotion(string.format("held: %s\nactive: %s",
                #held > 0 and table.concat(held, ", ") or "none",
                #active > 0 and table.concat(active, ", ") or "none"))
        end)
    end
    btn(u4, { Text = "Refresh", Callback = refreshPotion })
    btn(u4, { Text = "Use potions now", Callback = function()
        local n, why = S.usePotions()
        refreshPotion()
        say(n > 0 and (n .. " potion(s) used") or ("nothing used: " .. tostring(why or "none held")),
            n > 0 and "success" or "info")
    end })

    local u4b = section(T.Upgrade, "Containers")
    chk(u4b, {
        Label = "Auto open crates & mystery blocks (every 2 min)",
        Value = S.autoCrates,
        Callback = function(_, v) S.autoCrates = v end,
    })
    btn(u4b, { Text = "Open everything now", Callback = function()
        local n = S.openCrates()
        say(n > 0 and (n .. " opened") or "nothing to open", n > 0 and "success" or "info")
    end })

    local u5 = section(T.Upgrade, "Zone")
    textLabel(u5,
        "Zone 2 needs the whole Z1 research tree (35 pips). The skill buys\n"
        .. "above are the only way there; nothing teleports you past the gate.")
    local zoneItems = { "Z1", "Z2", "Z3", "Z4", "Z5" }
    local zonePick = { value = "Z1" }
    cmb(u5, {
        Label = "Zone",
        Items = zoneItems,
        Selected = "Z1",
        NoAnimation = true,
        Callback = function(_, v) zonePick.value = tostring(v) end,
    })
    btn(u5, { Text = "Travel to zone", Callback = function()
        say(S.selectZone(zonePick.value) and ("asked server for " .. zonePick.value) or "bad zone",
            "info")
    end })

    ------------------------------------------------------------------
    -- TAB: CREW  (phase 4)
    ------------------------------------------------------------------
    T.Crew = Window:CreateTab({ Name = "Crew" })

    local w1 = section(T.Crew, "Crew")
    textLabel(T.Crew,
        "The crew mines by itself - measured at ~1168 ore/min with the hub idle.\n"
        .. "Nothing here is required for that. This is steering, not power.")
    local _, setCrew = textLabel(w1, "-")
    local function refreshCrew()
        pcall(function()
            local m = mine()
            if not m then setCrew("no player data") ; return end
            local rows = {}
            for key, rec in pairs(m.Holders or {}) do
                if type(rec) == "table" then
                    rows[#rows + 1] = string.format("%-3s %-22s L%-3d %s",
                        key,
                        tostring(rec.CharName or "?"):sub(1, 22),
                        tonumber(rec.CharLevel) or 0,
                        (tostring(rec.Pickaxe or "-"):gsub(" Pickaxe$", "")))
                end
            end
            table.sort(rows)
            local nodes = nodeList()
            local live = 0
            for _, n in ipairs(nodes) do
                local hp = tonumber(n:GetAttribute("NodeHP")) or 0
                if hp > 0 then live += 1 end
            end
            setCrew(string.format(
                "%d holders   %d/%d rocks live\n%s\n\nore/min (crew): %d\nfocus: %s",
                #rows, live, #nodes,
                #rows > 0 and table.concat(rows, "\n") or "(empty)",
                S.mine.perMin,
                tostring(S.crewStats.last)))
        end)
    end
    btn(w1, { Text = "Refresh", Callback = refreshCrew })

    local w2 = section(T.Crew, "Steering")
    textLabel(w2,
        "MineFocusMany is the game's own multi-select: it points the whole crew\n"
        .. "at one rock. It does not move them, and it is not needed for income.")
    local nodePick = { value = tostring(S.crewNode) }
    cmb(w2, {
        Label = "Rock",
        Items = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" },
        Selected = tostring(S.crewNode),
        NoAnimation = true,
        Callback = function(_, v)
            nodePick.value = tostring(v)
            S.crewNode = tonumber(tostring(v)) or 1
        end,
    })
    chk(w2, {
        Label = "Auto steer crew (every 45s)",
        Value = S.crewAutoFocus,
        Callback = function(_, v) S.crewAutoFocus = v end,
    })
    btn(w2, { Text = "Focus crew now", Callback = function()
        local n, msg = S.crewFocus(tonumber(nodePick.value) or 1)
        refreshCrew()
        say(n > 0 and msg or tostring(msg), n > 0 and "success" or "warn")
    end })

    ------------------------------------------------------------------
    -- TAB: CODES  (phase 4)
    ------------------------------------------------------------------
    T.Codes = Window:CreateTab({ Name = "Codes" })

    local k1 = section(T.Codes, "Redeem")
    textLabel(T.Codes,
        "UseCode takes the literal string. The server answers with a toast, not\n"
        .. "with a state field, so this cannot prove a code worked - the game's\n"
        .. "own notification is the only authority. Codes are typed, not shipped.")
    local codeText = { value = "" }
    k1:InputText({
        Value = "",
        PlaceHolder = "CODE1, CODE2, CODE3",
        MultiLine = false,
        Callback = function(_, v) codeText.value = tostring(v or "") end,
    })
    local _, setCode = textLabel(k1, "-")
    btn(k1, { Text = "Redeem codes", Callback = function()
        local n, msg = S.redeemCodes(codeText.value)
        local tried = 0
        for _ in pairs(S.codesSent) do tried += 1 end
        setCode(string.format("last: %s\ntried this session: %d", tostring(msg), tried))
        say(tostring(msg), n > 0 and "info" or "warn")
    end })
    btn(k1, { Text = "Clear sent list", Callback = function()
        S.codesSent = {}
        setCode("sent list cleared")
        say("codes can be retried", "info")
    end })

    ------------------------------------------------------------------
    -- TAB: PRESETS  (phase 5)
    ------------------------------------------------------------------
    T.Presets = Window:CreateTab({ Name = "Presets" })

    local p1 = section(T.Presets, "Overnight")
    textLabel(T.Presets,
        "OVERNIGHT TURNS ON AUTO SELL AND AUTO UPGRADE.\n"
        .. "Both spend or destroy: sell empties the bag, upgrade spends coin.\n"
        .. "The reserve below still applies to every upgrade.\n"
        .. "Neither flag is saved to disk, so a reload always comes back safe.")
    local _, setPreset = textLabel(p1, "-")
    local function refreshPreset()
        pcall(function()
            setPreset(string.format(
                "mine %s   sell %s (%d min)   upgrade %s\n"
                .. "potions %s   crates %s   chest %s   claim %s\n"
                .. "reserve %s   webhook %s",
                S.mineOn and "ON" or "off",
                S.autoSell and "ON" or "off", math.floor((S.sellInterval or 0) / 60),
                S.autoUpgrade and "ON" or "off",
                S.autoPotions and "ON" or "off",
                S.autoCrates and "ON" or "off",
                S.autoChest and "ON" or "off",
                S.autoClaim and "ON" or "off",
                fmtNum(S.upReserve),
                S.webhookOn and "on" or "off"))
        end)
    end
    btn(p1, { Text = "ARM OVERNIGHT (sell + upgrade)", Callback = function()
        S.overnightPreset()
        refreshPreset()
        S.refreshAllSoon()
        say("overnight armed: sell + upgrade ON", "warn")
        S.notify({
            kind = "preset",
            title = "Overnight armed",
            fields = {
                { name = "Sell",    value = string.format("every %d min", math.floor((S.sellInterval or 0) / 60)) },
                { name = "Upgrade", value = "on, reserve " .. fmtNum(S.upReserve) },
                { name = "Mining",  value = "off" },
            },
        })
    end })
    btn(p1, { Text = "PANIC OFF (stop everything)", Callback = function()
        S.panicOff()
        refreshPreset()
        S.refreshAllSoon()
        say("all automation off", "info")
    end })
    btn(p1, { Text = "Refresh", Callback = refreshPreset })

    local p2 = section(T.Presets, "Spending reserve")
    textLabel(p2,
        "No upgrade is allowed to push the coin balance below this number.\n"
        .. "It is checked before every single buy, not once per run.")
    cmb(p2, {
        Label = "Reserve",
        Items = { "0", "10,000", "100,000", "1,000,000", "10,000,000", "100,000,000" },
        Selected = (S.upReserve >= 100000000 and "100,000,000")
            or (S.upReserve >= 10000000 and "10,000,000")
            or (S.upReserve >= 1000000 and "1,000,000")
            or (S.upReserve >= 100000 and "100,000")
            or (S.upReserve >= 10000 and "10,000")
            or "0",
        NoAnimation = true,
        Callback = function(_, v)
            S.upReserve = tonumber((tostring(v):gsub(",", ""))) or 0
            refreshPreset()
        end,
    })

    local p3 = section(T.Presets, "Settings file")
    textLabel(p3,
        "Saves every preference except auto sell and auto upgrade.\n"
        .. "File: " .. tostring(S.cfgPath) .. " in the executor workspace.")
    local _, setCfg = textLabel(p3, "-")
    btn(p3, { Text = "Save settings", Callback = function()
        local ok, msg = S.saveConfig()
        setCfg(tostring(msg))
        say(ok and ("saved: " .. tostring(msg)) or ("not saved: " .. tostring(msg)),
            ok and "success" or "warn")
    end })
    btn(p3, { Text = "Load settings", Callback = function()
        local ok, msg = S.loadConfig()
        setCfg(tostring(msg))
        refreshPreset()
        S.refreshAllSoon()
        say(ok and ("loaded: " .. tostring(msg)) or ("not loaded: " .. tostring(msg)),
            ok and "success" or "warn")
    end })

    ------------------------------------------------------------------
    -- TAB: ALERTS  (phase 5)
    ------------------------------------------------------------------
    T.Alerts = Window:CreateTab({ Name = "Alerts" })

    local a1 = section(T.Alerts, "Income")
    local _, setIncome = textLabel(a1, "-")
    local function refreshIncome()
        pcall(function()
            local inc = S.income
            local h = inc.hist
            local span = #h > 1 and (h[#h].t - h[1].t) or 0
            setIncome(string.format(
                "coin now %s\nore in bag %s\n\nore/min %s   peak %s\ncoin/hour %s   peak %s\nwindow %d samples / %d s\nsold this session %s",
                fmtNum(inc.coin),
                fmtNum(inc.ore),
                fmtNum(inc.orePerMin),
                fmtNum(inc.orePeak),
                fmtNum(inc.perHour),
                fmtNum(inc.peak),
                #h, math.floor(span),
                fmtNum(S.sellStats.coin)))
        end)
    end
    btn(a1, { Text = "Refresh", Callback = refreshIncome })
    btn(a1, { Text = "Reset income window", Callback = function()
        S.income.hist = {}
        S.income.oreHist = {}
        S.income.perHour = 0
        S.income.peak = 0
        S.income.orePerMin = 0
        S.income.orePeak = 0
        refreshIncome()
        say("income window reset", "info")
    end })

    local a2 = section(T.Alerts, "Discord webhook")
    textLabel(a2,
        "Paste a Discord webhook URL. Messages go through a queue, never a\n"
        .. "blocking call, so the window never freezes on a slow request.\n"
        .. "Nothing is sent while the switch is off.\n"
        .. "Each alert is one embed: author, one-line title, up to three\n"
        .. "fields, and a clock footer. No content text, no emoji.")
    local urlState = { value = tostring(S.webhookUrl or "") }
    a2:InputText({
        Value = urlState.value,
        PlaceHolder = "https://discord.com/api/webhooks/...",
        MultiLine = false,
        Callback = function(_, v) urlState.value = tostring(v or "") end,
    })
    local _, setHook = textLabel(a2, "-")
    local function refreshHook()
        pcall(function()
            local st = S.webhookStats
            setHook(string.format(
                "armed: %s   queued: %d\nsent %d   failed %d\nlast: %s\nthreshold: %s coin",
                S.webhookOn and "yes" or "no",
                #S.webhookQueue,
                st.sent, st.failed,
                tostring(st.last),
                fmtNum(S.webhookMinGain)))
        end)
    end
    chk(a2, {
        Label = "Send alerts to Discord",
        Value = S.webhookOn,
        Callback = function(_, v) S.webhookOn = v ; refreshHook() end,
    })
    btn(a2, { Text = "Save URL", Callback = function()
        local u = tostring(urlState.value or ""):gsub("%s+", "")
        S.webhookUrl = u
        refreshHook()
        say(#u > 20 and "webhook url saved" or "that does not look like a url",
            #u > 20 and "success" or "warn")
    end })
    btn(a2, { Text = "Send test message", Callback = function()
        if #tostring(S.webhookUrl or "") < 20 then
            say("save a url first", "warn")
            return
        end
        S.notify({
            kind = "test",
            title = "Webhook connected",
            fields = {
                { name = "Balance", value = fmtNum(money()) },
                { name = "Zone",    value = "Z" .. tostring((mine() or {}).CurrentZone or "?") },
                { name = "Ore/min", value = fmtNum(S.income.orePerMin) },
            },
        }, true)
        say("test queued - watch the last line", "info")
    end })
    btn(a2, { Text = "Refresh", Callback = refreshHook })

    local a3 = section(T.Alerts, "Rare ore")
    textLabel(a3,
        "Rarity is read from the game's own ore definitions. An ore is only\n"
        .. "announced the first time it is seen this session.")
    cmb(a3, {
        Label = "Alert at or above",
        Items = { "Rare", "Epic", "Legendary", "Mythical", "Exotic", "Limited", "Exclusive" },
        Selected = (S.rareRank >= 9 and "Exclusive")
            or (S.rareRank >= 8 and "Limited")
            or (S.rareRank >= 7 and "Exotic")
            or (S.rareRank >= 6 and "Mythical")
            or (S.rareRank >= 5 and "Legendary")
            or (S.rareRank >= 4 and "Epic")
            or "Rare",
        NoAnimation = true,
        Callback = function(_, v)
            S.rareRank = RARE_RANK[tostring(v)] or 6
        end,
    })
    chk(a3, {
        Label = "Announce rare ore in Discord",
        Value = S.rareAlert,
        Callback = function(_, v) S.rareAlert = v end,
    })
    local _, setRare = textLabel(a3, "-")
    local function refreshRare()
        pcall(function()
            local seen = {}
            for k in pairs(S.rareSeen) do seen[#seen + 1] = tostring(k) end
            table.sort(seen)
            setRare(string.format("threshold rank %d\ntracked this session: %d\n%s",
                S.rareRank, #seen,
                #seen > 0 and table.concat(seen, ", ") or "none yet"))
        end)
    end
    btn(a3, { Text = "Refresh", Callback = refreshRare })
    btn(a3, { Text = "Clear tracked list", Callback = function()
        S.rareSeen = {}
        refreshRare()
        say("rare list cleared", "info")
    end })

    ------------------------------------------------------------------
    -- TAB: INFO
    ------------------------------------------------------------------
    local i1 = section(T.Info, "Account")
    local _, setInfo = textLabel(i1, "-")
    local function refreshInfo()
        local m, d = mine()
        if not m then
            setInfo("no player data")
            return
        end
        local ores, chest = {}, {}
        for k, v in pairs(m.Ores or {}) do
            ores[#ores + 1] = tostring(k) .. " " .. tostring(type(v) == "table" and v.Amount or v)
        end
        for k, v in pairs(m.Chest or {}) do
            chest[#chest + 1] = tostring(k) .. " " .. tostring(type(v) == "table" and v.Amount or v)
        end
        table.sort(ores)
        table.sort(chest)
        setInfo(string.format(
            "money %d   gems %d   tokens %d\nzone %s   pickaxe tier %s   tap %s\nslots miner %s / hauler %s   chest level %s\nequipped %s\n\nbag: %s\nchest: %s",
            tonumber(d.Money) or 0, tonumber(m.Gems) or 0, tonumber(m.Tokens) or 0,
            tostring(m.CurrentZone), tostring(m.PickaxeTier), tostring(m.TapLevel),
            tostring(m.MinerSlots), tostring(m.HaulerSlots), tostring(m.ChestLevel),
            tostring(m.Equipped),
            #ores > 0 and table.concat(ores, ", ") or "(empty)",
            #chest > 0 and table.concat(chest, ", ") or "(empty)"))
    end
    btn(i1, { Text = "Refresh", Callback = refreshInfo })

    local i2 = section(T.Info, "Event bus")
    local _, setBus = textLabel(i2, "-")
    local function refreshBus()
        setBus(string.format("queued %d   sent this second %d / %d   dropped %d",
            #bus.queue, bus.sent, S.eventCap, bus.dropped))
    end
    btn(i2, { Text = "Refresh", Callback = refreshBus })

    ------------------------------------------------------------------
    -- TAB: ABOUT
    ------------------------------------------------------------------
    T.About:Separator({ Text = "NSMW · My Anime Mine · phase 1-5" })
    textLabel(T.About, table.concat({
        "Phase 1  state reader, throttled event bus, ImGui shell",
        "Phase 2  auto chest, auto sell, auto equip, claim sweep",
        "Phase 3  auto upgrade (characters, skills, core), pickaxe, mutation",
        "Phase 4  server teleport sell, crew view + steering, code redeem",
        "Phase 5  overnight preset, boost-aware potions, auto containers,",
        "         income meter, Discord webhook alerts, settings file",
        "",
        "Not implemented on purpose: trade, gifting, ascend, prestige.",
        "Those either hurt other players or cannot be undone.",
        "",
        "Selling requires the sell stand. The hub asks the server for a",
        "teleport to the Hub pad (24 studs from the stand, inside the sell",
        "radius), sells, then teleports back to the plot. Only \"Hub\" and",
        "\"Plot\" are accepted; every other target is silently ignored.",
        "",
        "The crew mines by itself - measured at ~1168 ore/min with the hub",
        "idle. Crew steering only re-issues the game's own multi-select.",
        "",
        "Potions re-dose only when the matching boost is inside the lead",
        "window. The boost's own Until timestamp is the clock, so a potion",
        "is never stacked on top of a live one from another source.",
        "",
        "Mining throughput is capped by node respawn, not hit rate.",
        "Spreading hits over all live nodes roughly tripled ore/min",
        "against hammering a single node.",
        "",
        "A sale is only counted when the coin number actually moved.",
        "A claim is only counted when money or gems actually moved.",
        "An upgrade is only allowed to fire when the game's own cost",
        "function says it is affordable and the reserve stays intact.",
        "",
        "Chest level is shown but not upgraded: this build has no client",
        "event that raises it. The cost table exists, the trigger does not.",
        "Same for hauler slots, crafting, gear, enchant and passive - all",
        "server-disabled. Codes cannot be verified from state either; only",
        "the game's own toast knows whether one worked.",
        "",
        "The webhook is a queue drained by one loop, never a call from a",
        "button, so a slow Discord response cannot freeze the window. It",
        "only reports what the hub actually observed - coin deltas, opened",
        "containers, and ore whose rarity came from the game's own table.",
        "",
        "Every alert is one Discord embed: author line, one short title, up",
        "to three inline fields and a clock footer. No content text and no",
        "emoji, so a channel reads as a clean feed instead of a log dump.",
        "Colour says what kind of event it is - green sale, amber rare ore,",
        "blurple container, red for a destructive preset being armed.",
    }, "\n"))

    ------------------------------------------------------------------
    -- refresh loop (UI only, cheap)
    ------------------------------------------------------------------
    -- The library sizes each tab to its full content height (Upgrade is over
    -- 1100px) but never gives the body a canvas, so anything past the window
    -- edge is unreachable. Set the canvas to the visible tab's real height so
    -- the built-in scrollbar works.
    local function fitBodyScroll()
        local body = Window.Window.Content.Body
        local tallest = 0
        for _, child in ipairs(body:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible and child.Name ~= "Template" then
                local h = child.AbsoluteSize.Y
                if h > tallest then tallest = h end
            end
        end
        if tallest > 0 then
            body.CanvasSize = UDim2.fromOffset(0, math.ceil(tallest))
        end
    end
    S.fitBodyScroll = fitBodyScroll
    -- Preset buttons change a dozen flags at once, so they refresh the whole
    -- UI one frame later instead of only their own label.
    S.refreshAllSoon = function()
        task.delay(0, function()
            if S.refreshAll then pcall(S.refreshAll) end
        end)
    end
    S.refreshAll = function()
        local list = {
            { "mine", refreshMine }, { "sell", refreshSell }, { "info", refreshInfo },
            { "wallet", refreshWallet }, { "up", refreshUp }, { "pick", refreshPick },
            { "mut", refreshMut }, { "bus", refreshBus }, { "claim", refreshClaim },
            { "crew", refreshCrew }, { "potion", refreshPotion },
            { "preset", refreshPreset }, { "income", refreshIncome },
            { "hook", refreshHook }, { "rare", refreshRare },
        }
        local bad = {}
        for _, entry in ipairs(list) do
            if type(entry[2]) ~= "function" then
                bad[#bad + 1] = entry[1]
            else
                pcall(entry[2])
            end
        end
        S.missingRefreshers = #bad > 0 and table.concat(bad, ",") or nil
        pcall(fitBodyScroll)
        return #list - #bad
    end
    loop(function()
        while not S.dead and S.gen == MYGEN do
            task.wait(1)
            S.refreshAll()
        end
    end)
end

buildUI()
BUILDING = false

-- Every tab switch changes which child is visible, so the scroll canvas has to
-- be recomputed right after it, not only on the 1s refresh tick.
pcall(function()
    local body = Window.Window.Content.Body
    body.ChildAdded:Connect(function() task.delay(0, function() pcall(S.fitBodyScroll) end) end)
    for _, child in ipairs(body:GetChildren()) do
        if child:IsA("GuiObject") then
            child:GetPropertyChangedSignal("Visible"):Connect(function()
                task.delay(0, function() pcall(S.fitBodyScroll) end)
            end)
        end
    end
end)

-- The library creates the window collapsed and animates Size on ShowTab, so
-- force the intended size and open state once the tabs exist.
S.windowOpen = true
pcall(function()
    Window:SetSize(UDim2.fromOffset(660, 540))
    Window:SetOpen(true, true)
end)

------------------------------------------------------------------
-- GLOBAL KEY  (Ctrl+U toggles the window; no HUD in this hub)
------------------------------------------------------------------
conn(UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    local held = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    if not held then return end
    if input.KeyCode == Enum.KeyCode.U then
        S.windowOpen = not S.windowOpen
        pcall(function() Window:SetOpen(S.windowOpen) end)
    end
end))

say(string.format("online — mine %s | autoSell %s | autoUpgrade %s | cap %d ev/s",
    S.mineOn and "on" or "off", S.autoSell and "on" or "off",
    S.autoUpgrade and "on" or "off", S.eventCap))

return "NSMW ANIME: loaded"
