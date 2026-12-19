-- NSMW · My Anime Mine
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LP = Players.LocalPlayer
local G = getgenv()

local myGen = ((G.NSMW_ANIME and G.NSMW_ANIME.gen) or 0) + 1
if G.NSMW_ANIME and G.NSMW_ANIME.teardown then
    pcall(G.NSMW_ANIME.teardown)
end

local S: any = {}
S.gen = myGen
S.conns = {}
S.loops = {}
G.NSMW_ANIME = S
local bus = { queue = {}, sent = 0, windowStart = os.clock(), dropped = 0 }

local function say(msg, kind)
    local out = "[nsmw/anime] " .. tostring(msg)
    if kind == "warn" then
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
    table.insert(S.loops, coroutine.create(fn))
end

S.teardown = function()
    if S.dead then
        return
    end
    S.dead = true
    table.clear(bus.queue)
    if S.webhookQueue then
        table.clear(S.webhookQueue)
    end
    if S.webhookStats then
        S.webhookStats.queued = 0
    end
    S.webhookOn = false
    S.webhookUrl = ""
    for _, t in ipairs(S.loops) do
        if coroutine.status(t) == "suspended" then
            pcall(task.cancel, t)
        end
    end
    table.clear(S.loops)
    S.selling = false
    S.claiming = false
    S.upgrading = false
    for _, c in ipairs(S.conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    S.conns = {}
    if S.window and type(S.window.unload) == "function" then
        pcall(function()
            S.window:unload()
        end)
    end
end

local modCache = {}
local function mod(name)
    local cached = modCache[name]
    if cached ~= nil then
        return cached
    end
    local ok, m = pcall(function()
        return require(ReplicatedStorage.Modules[name])
    end)
    if ok and type(m) == "table" then
        modCache[name] = m
        return m
    end
    return nil
end

local GameState = mod("GameState")
local MineInventory = mod("MineInventory")

if not GameState then
    return "NSMW ANIME: GameState module missing"
end

local function data()
    local ok, d = pcall(function()
        return GameState.GetData and GameState.GetData(GameState)
    end)
    if ok and type(d) == "table" then
        return d
    end
    return nil
end

local function mine()
    local d = data()
    local m = d and d.MineGame
    if type(m) ~= "table" then
        return nil
    end
    return m, d
end

local function money()
    local d = data()
    return tonumber(d and d.Money) or 0
end

local function amount(v)
    return tonumber(type(v) == "table" and v.Amount or v) or 0
end

local function fmtNum(n)
    n = tonumber(n) or 0
    local sign = n < 0 and "-" or ""
    local s = string.format("%.0f", math.abs(n))
    local rev = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if rev:sub(1, 1) == "," then
        rev = rev:sub(2)
    end
    return sign .. rev
end
S.fmtNum = fmtNum

S.eventCap = 30

-- One queue and rate cap: the server warns above ~40 events/s and may drop them.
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
            GameState.SendEvent(item[1], table.unpack(item, 2, item.n))
        end)
        if not ok then
            say("event " .. tostring(item[1]) .. " failed: " .. tostring(err), "warn")
        end
    end
end

local function fire(name, ...)
    if S.dead then
        return false
    end
    if #bus.queue > 200 then
        bus.dropped += 1
        return false
    end
    table.insert(bus.queue, table.pack(name, ...))
    return true
end

local function fireNow(name, ...)
    if S.dead then
        return false
    end
    local args = table.pack(...)
    local ok = pcall(function()
        GameState.SendEvent(name, table.unpack(args, 1, args.n))
    end)
    return ok
end

loop(function()
    while not S.dead and S.gen == myGen do
        pcall(pump)
        task.wait(0.05)
    end
end)

local function findStand()
    local cached = S._standCache
    if cached and cached.Parent then
        return cached
    end
    local ws = workspace
    local direct = ws:FindFirstChild("SellStand")
    if direct then
        S._standCache = direct
        return direct
    end
    local mw = ws:FindFirstChild("MineWorld")
    local hub = mw and mw:FindFirstChild("Hub")
    if hub then
        for _, c in ipairs(hub:GetDescendants()) do
            if c.Name == "SellStand" then
                S._standCache = c
                return c
            end
        end
    end
    return nil
end

local function charParts()
    local ch = LP.Character
    if not ch then
        return nil
    end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    local hrp = ch:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then
        return nil
    end
    return ch, hum, hrp
end

local function standPos()
    local stand = findStand()
    if not stand then
        return nil
    end
    local p = stand:FindFirstChild("HumanoidRootPart") or stand:FindFirstChildWhichIsA("BasePart")
    if not p and stand:IsA("Model") then
        local ok, piv = pcall(function()
            return stand:GetPivot()
        end)
        if ok then
            return piv.Position
        end
    end
    return p and p.Position or nil
end

local function standDist()
    local pos = standPos()
    local _, _, hrp = charParts()
    if not pos or not hrp then
        return nil, pos, hrp
    end
    return (hrp.Position - pos).Magnitude, pos, hrp
end

local function atStand()
    local d = standDist()
    return d ~= nil and d <= 27
end

local function teleport(target)
    if target ~= "Hub" and target ~= "Plot" then
        return false
    end
    fireNow("MineTeleport", target)
    return true
end
S.teleport = teleport

local function goStand()
    if S.dead then
        return false, "stopped"
    end
    if teleport("Hub") then
        for _ = 1, 12 do
            task.wait(0.25)
            if S.dead then
                return false, "stopped"
            end
            local d, pos, hrp = standDist()
            if d and d <= 28 then
                if d > 22 and pos and hrp then
                    pcall(function()
                        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 6))
                    end)
                end
                return true, "teleport"
            end
        end
    end

    local pos = standPos()
    local _, _, hrp = charParts()
    if not pos or not hrp then
        return false, "no stand"
    end
    pcall(function()
        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 6))
    end)
    return true, "cframe"
end

local function sellableList()
    local m = mine()
    if not m or not MineInventory or not MineInventory.Collect then
        return {}
    end
    local order = MineInventory.KindOrder and MineInventory.KindOrder.OreFirst
    local ok, list = pcall(function()
        return MineInventory.Collect(m, "All", order)
    end)
    if not ok or type(list) ~= "table" then
        return {}
    end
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
    if type(S.sellKeep) ~= "table" then
        return false
    end
    return S.sellKeep[tostring(name)] == true
end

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
    if keepKey(name) or keepKey(key) then
        return false
    end
    if S.sellOreOnly and e and e.kind ~= "Ore" then
        return false
    end
    if S.sellMinWorth and e and e.worth < tonumber(S.sellMinWorth) then
        return false
    end
    return true
end

local function bagKeys()
    local m = mine()
    if not m then
        return {}
    end
    local map = sellLookup()
    local out = {}
    for k, v in pairs(m.Ores or {}) do
        if amount(v) > 0 and sellAllowed(k, map) then
            out[#out + 1] = k
        end
    end
    table.sort(out)
    return out
end

local function chestKeys()
    local m = mine()
    if not m then
        return {}
    end
    local map = sellLookup()
    local out = {}
    for k in pairs(m.Chest or {}) do
        if sellAllowed(k, map) then
            out[#out + 1] = k
        end
    end
    table.sort(out)
    return out
end

local function chestCount()
    local m = mine()
    if not m then
        return 0
    end
    local n = 0
    for _ in pairs(m.Chest or {}) do
        n += 1
    end
    return n
end

S.sellStats = S.sellStats or { runs = 0, items = 0, coin = 0, last = "-", route = "-" }

-- The server ignores sales away from the stand; "Hub" lands near its outer edge.
function S.sellNow()
    if S.selling then
        return 0, "sale in progress"
    end
    if not mine() then
        return 0, "no data"
    end
    if not standPos() then
        return 0, "sell stand not found"
    end
    S.selling = true
    local okRun, totalOrErr, lastMsg = pcall(function()
        if not atStand() then
            local ok, how = goStand()
            if not ok then
                return 0, "could not reach stand"
            end
            task.wait(0.4)
            if not atStand() then
                return 0, "could not reach stand"
            end
            S.sellStats.route = how
        end

        if S.sellTakeChest and chestCount() > 0 then
            fireNow("MineTakeChest")
            task.wait(1.5)
        end

        local total, attempts, sold, msg = 0, 0, 0, "nothing to sell"
        for round = 1, 4 do
            local keys = bagKeys()
            if #keys == 0 then
                keys = chestKeys()
            end
            if #keys == 0 then
                break
            end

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
                msg = string.format("%d stacks, +%s", #keys, fmtNum(gained))
            else
                if sold > 0 then
                    break
                end
                msg = "refused (still settling)"
            end

            if #bagKeys() == 0 and #chestKeys() == 0 then
                break
            end
            task.wait(1.2)
        end

        S.sellStats.last = msg
        if total > 0 then
            say(string.format("sold for +%s in %d attempt(s)", fmtNum(total), attempts), "success")

            if total >= (tonumber(S.webhookMinGain) or 0) then
                S.notify({
                    kind = "sale",
                    title = "Sale complete",
                    fields = {
                        { name = "Earned", value = "+" .. fmtNum(total) },
                        { name = "Stacks", value = tostring(sold) },
                        { name = "Balance", value = fmtNum(money()) },
                    },
                })
            end
        else
            say("sale not accepted after " .. attempts .. " attempt(s)", "warn")
        end

        if S.sellReturn and S.sellStats.route == "teleport" then
            teleport("Plot")
            task.wait(1.2)
            S.sellStats.route = "returned"
        end

        return total, msg
    end)
    S.selling = false
    if not okRun then
        return 0, "error: " .. tostring(totalOrErr)
    end
    return totalOrErr, lastMsg
end

function S.takeChest()
    if chestCount() == 0 then
        return false
    end
    fire("MineTakeChest")
    return true
end

function S.equipBest()
    fire("MineEquipBest")
end

local IndexCfg = mod("MineIndexRewardsConfig")
local QuestsCfg = mod("MineDailyQuestsCatalog")
local CrateCfg = mod("MineCrateDaily")
local SpinCfg = mod("MineDailySpinConfig")
local RollCfg = mod("MineDailyRoll")
local EventsCfg = mod("MineEventsConfig")

local function countKeys(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do
            n += 1
        end
    end
    return n
end

local function claimSignature()
    local m, d = mine()
    if not m or not d then
        return ""
    end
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

local function mailClaims()
    local d = data()
    local box = d and d.Mailbox and d.Mailbox.Messages
    local rows = {}
    if type(box) ~= "table" then
        return rows
    end
    for id, msg in pairs(box) do
        if type(msg) == "table" then
            local rewards = msg.Rewards
            local claimed = msg.Claimed or msg.RewardsClaimed
            if type(rewards) == "table" then
                for i = 1, #rewards do
                    local isClaimed = type(claimed) == "table" and claimed[i] == true
                    if not isClaimed then
                        rows[#rows + 1] = { id, i }
                    end
                end
            end
        end
    end
    return rows
end

local function indexClaims()
    local d = data()
    local rows = {}
    if not IndexCfg or type(d) ~= "table" then
        return rows
    end
    local okTiers, tiers = pcall(function()
        return IndexCfg.ClaimableTiers(d)
    end)
    local byKey = okTiers and type(tiers) == "table" and tiers.ByKey
    if type(byKey) ~= "table" then
        return rows
    end

    local okKeys, keys = pcall(function()
        return IndexCfg.Keys(d)
    end)
    if not okKeys or type(keys) ~= "table" then
        return rows
    end

    for _, key in ipairs(keys) do
        local n = tonumber(byKey[key]) or 0
        if n > 0 then
            local walked = 0
            for tierIndex = 1, 40 do
                local okTier, tier = pcall(function()
                    return IndexCfg.Tier(key, tierIndex)
                end)
                if not okTier or type(tier) ~= "table" then
                    break
                end
                local okClaimed, isClaimed = pcall(function()
                    return IndexCfg.Claimed(d, key, tierIndex, 1)
                end)
                if okClaimed and isClaimed == false then
                    rows[#rows + 1] = { key, tier.Key or tierIndex, 1 }
                    walked += 1
                    if walked >= n then
                        break
                    end
                end
            end
        end
    end
    return rows
end

local function questClaims()
    local d = data()
    local rows = {}
    if not QuestsCfg or type(d) ~= "table" then
        return rows
    end
    local ok, owed = pcall(function()
        return QuestsCfg.OwedList(d)
    end)
    if ok and type(owed) == "table" then
        for _, entry in ipairs(owed) do
            local id = type(entry) == "table" and (entry.QuestId or entry.Id or entry.Key) or entry
            if id then
                rows[#rows + 1] = tostring(id)
            end
        end
    end
    return rows
end

local function crateClaims()
    local m, d = mine()
    local rows = {}
    if not CrateCfg or not m or type(d) ~= "table" then
        return rows
    end
    local okOn, on = pcall(function()
        return CrateCfg.On()
    end)
    if not okOn or on ~= true then
        return rows
    end
    local okToday, today, claimed = pcall(function()
        return CrateCfg.Today(m, os.time())
    end)
    if not okToday or type(today) ~= "number" then
        return rows
    end
    for tier, def in pairs(CrateCfg.Tiers or {}) do
        local need = tonumber(type(def) == "table" and def.Need or def) or math.huge
        local isClaimed = type(claimed) == "table" and claimed[tier] == true
        if today >= need and not isClaimed then
            rows[#rows + 1] = tier
        end
    end
    table.sort(rows)
    return rows
end

S.claimStats = S.claimStats or { runs = 0, last = "-", coin = 0, gems = 0 }

function S.claimSweep()
    if S.claiming then
        return "claim in progress"
    end
    local m0, d0 = mine()
    if not m0 then
        return "no data"
    end
    S.claiming = true
    local okRun, res = pcall(function()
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
            local okReady, ready = pcall(function()
                return SpinCfg.Ready(data())
            end)
            if okReady and ready == true then
                fire("MineDailySpin")
                sent += 1
            end
        end
        if S.claimRoll and RollCfg then
            local okOn, on = pcall(function()
                return RollCfg.On()
            end)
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

        if coin > 0 or gems > 0 then
            S.claimStats.last = string.format("+%s money, +%s gems", fmtNum(coin), fmtNum(gems))
        elseif sent == 0 then
            S.claimStats.last = "nothing ready"
        elseif before ~= after then
            S.claimStats.last = string.format("%d events, state changed, no payout", sent)
        else
            S.claimStats.last = string.format("%d events, nothing paid", sent)
        end
        return S.claimStats.last
    end)
    S.claiming = false
    if not okRun then
        return "error: " .. tostring(res)
    end
    return res
end

local function plotFolder()
    local mw = workspace:FindFirstChild("MineWorld")
    local plots = mw and mw:FindFirstChild("Plots")
    if not plots then
        return nil
    end
    local idx = LP:GetAttribute("MinePlotIndex")
    if idx then
        local named = plots:FindFirstChild("MinePlot" .. tostring(idx))
        if named then
            return named
        end
    end

    for _, p in ipairs(plots:GetChildren()) do
        local nodes = p:FindFirstChild("Nodes")
        if nodes then
            return p
        end
    end
    return nil
end

local function liveNodes()
    local p = plotFolder()
    local nodes = p and p:FindFirstChild("Nodes")
    if not nodes then
        return {}
    end
    local out = {}
    for _, c in ipairs(nodes:GetChildren()) do
        local hp = tonumber(c:GetAttribute("NodeHP")) or 0
        if hp > 0 and c:GetAttribute("NodeBroken") ~= true then
            out[#out + 1] = c
        end
    end
    return out
end

S.mine = S.mine or { hits = 0, target = "-", cursor = 0 }

loop(function()
    while not S.dead and S.gen == myGen do
        if not S.mineOn or S.selling then
            if S.selling then
                S.mine.target = "paused (selling)"
            end
            task.wait(0.4)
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
        end
    end
end)

local MineConfig = mod("MineConfig")
local MineHoldLevel = mod("MineHoldLevel")
local PickaxeCatalog = mod("MinePickaxeCatalog")
local Items = mod("Items")

S.upStats = S.upStats or { spent = 0, last = "-" }

local function reserve()
    return tonumber(S.upReserve) or 0
end

local function canSpend(cost)
    return money() - reserve() >= (tonumber(cost) or 0)
end

local function charCost(m, holderKey, stat)
    if not MineConfig or type(MineConfig.GetCharacterUpgradeCost) ~= "function" then
        return nil
    end
    local h = (m.Holders or {})[holderKey]
    if type(h) ~= "table" or type(h.CharName) ~= "string" then
        return nil
    end
    local def = Items and Items.GetItemData and Items.GetItemData(h.CharName)
    if type(def) ~= "table" then
        return nil
    end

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
    if type(base) ~= "number" then
        return nil
    end
    if maxLevel and lvl >= maxLevel then
        return nil
    end

    if type(MineConfig.PassiveCost) == "function" then
        local ok, final = pcall(function()
            return MineConfig.PassiveCost(m, base, stat == "Speed" and "Speed" or nil)
        end)
        if ok and type(final) == "number" then
            return final
        end
    end
    return base
end

function S.upgradeCharacters(maxPerStat)
    if not MineHoldLevel or type(MineHoldLevel.LadderState) ~= "function" then
        return 0, "MineHoldLevel missing"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local cap = tonumber(maxPerStat) or tonumber(S.upCharPerStat) or 3
    local fired = 0
    local keys = {}
    for k in pairs(m.Holders or {}) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        for _, stat in ipairs({ "Level", "Speed", "Mining" }) do
            for _ = 1, cap do
                local ok, token = pcall(function()
                    return MineHoldLevel.LadderState(key, stat)
                end)
                if not ok or type(token) ~= "string" then
                    break
                end

                local cost = charCost(m, key, stat)
                if cost == nil or not canSpend(cost) then
                    break
                end
                local arg = (stat == "Speed" and "Speed") or (stat == "Mining" and "MineSpeed") or nil

                fire("MineUpgradeCharacter", key, arg)
                fired += 1
                task.wait(0.12)
                m = mine() or m
            end
        end
    end
    if fired > 0 then
        S.upStats.last = string.format("character %d buy(s)", fired)
    end
    return fired
end

function S.buySkills(perRun)
    if not MineConfig or type(MineConfig.GetSkillNodes) ~= "function" then
        return 0, "MineConfig missing"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local limit = tonumber(perRun) or tonumber(S.upSkillPerRun) or 10
    local cand = {}
    for zone in pairs(m.UnlockedZones or {}) do
        local skills = (m.Skills or {})[zone] or {}
        local okNodes, nodes = pcall(function()
            return MineConfig.GetSkillNodes(zone)
        end)
        if okNodes and type(nodes) == "table" then
            for _, n in ipairs(nodes) do
                if type(n) == "table" and n.Family and n.Id then
                    local okOpen, isOpen = pcall(function()
                        return MineConfig.IsSkillNodeOpen(skills, n)
                    end)
                    local okMax, isMax = pcall(function()
                        return MineConfig.IsSkillNodeMaxed(skills, n)
                    end)
                    if okOpen and isOpen and okMax and not isMax then
                        local lvl = tonumber(skills[n.Family]) or 0
                        local okCost, cost = pcall(function()
                            return MineConfig.GetSkillCost(zone, lvl, n.Family)
                        end)
                        if okCost and tonumber(cost) and canSpend(cost) then
                            cand[#cand + 1] = {
                                zone = zone,
                                family = n.Family,
                                id = n.Id,
                                cost = tonumber(cost),
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(cand, function(a, b)
        return a.cost < b.cost
    end)
    local fired = 0
    for i = 1, math.min(#cand, limit) do
        local c = cand[i]
        fire("MineBuySkill", c.zone, c.family, c.id)
        fired += 1
        task.wait(0.12)
    end
    if fired > 0 then
        S.upStats.last = string.format("skills %d buy(s)", fired)
    end
    return fired
end

function S.buyCore(maxPer)
    if not MineConfig or type(MineConfig.CoreUpgrades) ~= "table" then
        return 0, "MineConfig missing"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local cap = tonumber(maxPer) or tonumber(S.upCorePerRun) or 5
    local fired = 0
    for _, up in ipairs(MineConfig.CoreUpgrades) do
        if type(up) == "table" and up.Event and up.Id and type(up.Cost) == "function" then
            for _ = 1, cap do
                local okLvl, lvl = pcall(function()
                    return MineConfig.GetCoreLevel(m, up.Id)
                end)
                if not okLvl or type(lvl) ~= "number" then
                    break
                end
                local maxLevel = tonumber(up.Max)
                if maxLevel and lvl >= maxLevel then
                    break
                end
                local okCost, cost = pcall(up.Cost, lvl)
                if not okCost or type(cost) ~= "number" or not canSpend(cost) then
                    break
                end
                fire(up.Event)
                fired += 1
                task.wait(0.15)
            end
        end
    end
    if fired > 0 then
        S.upStats.last = string.format("core %d buy(s)", fired)
    end
    return fired
end

function S.equipBestPickaxe()
    if not PickaxeCatalog or type(PickaxeCatalog.Pickaxes) ~= "table" then
        return 0, "catalog missing"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local order = {}
    for _, p in ipairs(PickaxeCatalog.Pickaxes) do
        if type(p) == "table" and p.ItemName then
            order[p.ItemName] = tonumber(p.PickaxeOrder) or 0
        end
    end
    local best, bestOrder = nil, -1
    for name, count in pairs(m.Pickaxes or {}) do
        local n = amount(count)
        local o = order[name]
        if n > 0 and o and o > bestOrder then
            best, bestOrder = name, o
        end
    end
    if not best then
        return 0, "no pickaxe owned"
    end
    local keys = {}
    for k in pairs(m.Holders or {}) do
        keys[#keys + 1] = k
    end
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
    if n > 0 then
        S.upStats.last = string.format("equipped %s on %d holder(s)", best, n)
    end
    return n, best
end

local function pickaxeShop()
    local cfg = MineConfig
    if not cfg or type(cfg.Pickaxes) ~= "table" then
        return nil
    end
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

local function pickaxeBlocker(m, entry)
    local cfg = MineConfig
    local p = entry.def
    if type(p.ZoneReq) == "string" and not (m.UnlockedZones or {})[p.ZoneReq] then
        return "needs " .. p.ZoneReq
    end
    local Stock = mod("MineStock")
    if Stock and type(Stock.GetRemaining) == "function" then
        local ok, remaining = pcall(function()
            return Stock.GetRemaining(m, entry.name)
        end)
        if ok and remaining ~= nil and tonumber(remaining) == 0 then
            return "sold out"
        end
    end
    local cost = tonumber(p.Cost)
    if cost and not canSpend(cost) then
        return string.format("costs %d, reserve %d", math.floor(cost), reserve())
    end
    if cfg and type(cfg.PickaxeObtainable) == "function" then
        local ok, can = pcall(function()
            return cfg.PickaxeObtainable(m, entry.index)
        end)
        if ok and can == false then
            return "not obtainable"
        end
    end
    return nil
end

function S.buyNextPickaxe()
    local list = pickaxeShop()
    if not list then
        return 0, "catalog missing"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end

    local owned = {}
    for name, count in pairs(m.Pickaxes or {}) do
        local n = amount(count)
        if n > 0 then
            owned[name] = true
        end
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
    table.sort(cand, function(a, b)
        return a.cost < b.cost
    end)

    local pick = cand[1].entry
    local before = money()
    fireNow("MineBuyPickaxe", pick.index)
    task.wait(3)
    local spent = math.max(0, before - money())

    local m2 = mine()
    local owned2 = m2 and (m2.Pickaxes or {})[pick.name]
    local got = amount(owned2) > 0
    if not got then
        S.upStats.last = "pickaxe refused: " .. pick.name
        return 0, "refused " .. pick.name
    end
    S.upStats.spent += spent
    S.upStats.last = string.format("bought %s for %d", pick.name, spent)
    return spent, pick.name
end

function S.rollMutation(holderKey)
    if not MineConfig or type(MineConfig.GetMutationRollCost) ~= "function" then
        return 0, "no config"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    if type((m.Holders or {})[holderKey]) ~= "table" then
        return 0, "no holder " .. tostring(holderKey)
    end
    local okCost, cost = pcall(function()
        return MineConfig.GetMutationRollCost(m, holderKey)
    end)
    if not okCost or type(cost) ~= "number" then
        return 0, "no cost"
    end
    if not canSpend(cost) then
        return 0, "reserve"
    end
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
    if not m then
        return 0, "no data"
    end
    local MineCfg = mod("MineConfig")
    local n, skipped = 0, 0
    for name, count in pairs(m.Potions or {}) do
        local c = amount(count)
        if c > 0 then
            local family, duration = nil, 0
            if MineCfg and type(MineCfg.GetPotionDef) == "function" then
                local okDef, def = pcall(MineCfg.GetPotionDef, name)
                if okDef and type(def) == "table" then
                    family = tostring(def.Family or "")
                    duration = tonumber(def.Duration) or 0
                end
            end
            local untilT = family
                    and type(m.Boosts) == "table"
                    and m.Boosts[family]
                    and tonumber(m.Boosts[family].Until)
                or 0
            local left = untilT - os.time()
            local lead = math.max(0, tonumber(S.potionLead) or 60)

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

function S.buyGemItem(itemName)
    local GemCfg = mod("MineGemsConfig")
    if not GemCfg or type(GemCfg.Rows) ~= "function" then
        return 0, "no config"
    end
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local okRows, rows = pcall(function()
        return GemCfg.Rows(m)
    end)
    if not okRows or type(rows) ~= "table" then
        return 0, "no rows"
    end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.Item == itemName then
            local price = tonumber(row.Price) or 0
            local gems = tonumber(m.Gems) or 0
            if gems < price then
                return 0, string.format("needs %d gems, have %d", price, gems)
            end
            fire("MineGemShopBuy", itemName)
            return price, itemName
        end
    end
    return 0, "unknown item"
end

function S.openCrates()
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local n = 0
    for name, count in pairs(m.ColossusCrates or {}) do
        local c = amount(count)
        if c > 0 then
            fire("MineOpenColossusCrate", name, c)
            n += 1
            task.wait(0.4)
        end
    end
    for key, count in pairs(m.MysteryBlocks or {}) do
        local c = amount(count)
        if c > 0 then
            fire("MineOpenMysteryBlock", key)
            n += 1
            task.wait(0.4)
        end
    end
    return n
end

function S.selectZone(zoneKey)
    if type(zoneKey) ~= "string" then
        return false
    end
    fire("MineSelectZone", zoneKey)
    return true
end

S.codesSent = S.codesSent or {}

function S.redeemCodes(text)
    if type(text) ~= "string" then
        return 0, "no codes"
    end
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

local function nodeList()
    local p = plotFolder()
    local nodes = p and p:FindFirstChild("Nodes")
    if not nodes then
        return {}
    end
    local out = {}
    for _, c in ipairs(nodes:GetChildren()) do
        if c:IsA("Model") or c:IsA("BasePart") then
            out[#out + 1] = c
        end
    end
    table.sort(out, function(a, b)
        return a.Name < b.Name
    end)
    return out
end

S.crewStats = S.crewStats or { focused = 0, node = "-", last = "-" }

function S.crewFocus(nodeIndex)
    local m = mine()
    if not m then
        return 0, "no data"
    end
    local keys = {}
    for k in pairs(m.Holders or {}) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    if #keys == 0 then
        return 0, "no crew"
    end
    local idx = tonumber(nodeIndex) or 1
    fire("MineFocusMany", keys, idx)
    S.crewStats.focused = #keys
    S.crewStats.node = tostring(idx)
    S.crewStats.last = string.format("focused %d on node %d", #keys, idx)
    return #keys, S.crewStats.last
end

function S.crewReport()
    local m = mine()
    if not m then
        return "no data"
    end
    local rows = {}
    for key, rec in pairs(m.Holders or {}) do
        if type(rec) == "table" then
            rows[#rows + 1] = string.format(
                "%s %s L%d %s",
                key,
                tostring(rec.CharName or "?"),
                tonumber(rec.CharLevel) or 0,
                tostring(rec.Pickaxe or "no pick")
            )
        end
    end
    table.sort(rows)
    return #rows .. " holders\n" .. table.concat(rows, "\n")
end

local HttpService = game:GetService("HttpService")

local function jsonEscape(s)
    s = tostring(s)
    s = s:gsub("\\", "\\\\")
    s = s:gsub('"', '\\"')
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "")
    s = s:gsub("\t", " ")
    return s
end

local embedColor = {
    sale = 0x3BA55D,
    rare = 0xE0A030,
    crate = 0x5865F2,
    preset = 0xC0392B,
    test = 0x4F545C,
    info = 0x4F545C,
}

S.webhookQueue = S.webhookQueue or {}
S.webhookStats = S.webhookStats or { sent = 0, failed = 0, last = "-", queued = 0 }

local function discordUrl(url)
    return type(url) == "string" and url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end

local function clamp(s, max)
    s = tostring(s or "")
    if #s <= max then
        return s
    end
    return s:sub(1, max - 3) .. "..."
end

local function isoNow()
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

local function buildEmbedBody(spec)
    local kind = tostring(spec.kind or "info")
    local colour = embedColor[kind] or embedColor.info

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
                    jsonEscape(clamp(f.name, 256)),
                    jsonEscape(clamp(f.value, 1024))
                )
            end
        end
        if #fparts > 0 then
            parts[#parts + 1] = ',"fields":[' .. table.concat(fparts, ",") .. "]"
        end
    end

    parts[#parts + 1] = ',"timestamp":"' .. isoNow() .. '"}]}'
    return table.concat(parts)
end
S.buildEmbedBody = buildEmbedBody

-- Queue only: request() yields, so the drain loop below owns all sends.
function S.notify(text)
    if S.dead or not S.webhookOn then
        return false, "off"
    end

    local spec
    if type(text) == "table" then
        spec = text
    else
        local msg = tostring(text or "")
        if msg == "" then
            return false, "empty"
        end
        spec = { kind = "info", title = msg }
    end

    if type(spec.title) ~= "string" or spec.title == "" then
        return false, "empty"
    end

    if #S.webhookQueue >= 30 then
        table.remove(S.webhookQueue, 1)
    end
    table.insert(S.webhookQueue, spec)
    S.webhookStats.queued = #S.webhookQueue
    return true
end

S.cfgPath = "nSMW_anime_cfg.json"

-- Destructive toggles and webhook credentials are session-only on purpose.
local cfgKeys = {
    "mineRate",
    "autoChest",
    "autoClaim",
    "autoEquip",
    "sellInterval",
    "sellTakeChest",
    "sellOreOnly",
    "sellMinWorth",
    "sellReturn",
    "crewAutoFocus",
    "crewNode",
    "claimChest",
    "claimCrateDaily",
    "claimQuests",
    "claimIndex",
    "claimMail",
    "claimSpin",
    "claimRoll",
    "claimEvents",
    "upCharPerStat",
    "upSkillPerRun",
    "upCorePerRun",
    "upReserve",
    "upInterval",
    "autoPickaxe",
    "autoPotions",
    "potionLead",
    "autoCrates",
    "rareAlert",
    "rareRank",
    "webhookMinGain",
}

function S.saveConfig()
    local t = {}
    local n = 0
    for _, k in ipairs(cfgKeys) do
        local v = S[k]
        local tv = type(v)
        if tv == "number" or tv == "string" or tv == "boolean" then
            t[k] = v
            n += 1
        end
    end
    local okEnc, body = pcall(function()
        return HttpService:JSONEncode(t)
    end)
    if not okEnc or type(body) ~= "string" then
        return false, "encode failed"
    end
    local okWrite = pcall(writefile, S.cfgPath, body)
    if not okWrite then
        return false, "writefile unavailable"
    end
    return true, string.format("%d keys, %d bytes", n, #body)
end

function S.loadConfig()
    local okRead, body = pcall(readfile, S.cfgPath)
    if not okRead or type(body) ~= "string" or body == "" then
        return false, "no file"
    end
    local okDec, t = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if not okDec or type(t) ~= "table" then
        return false, "bad json"
    end
    local n = 0
    for _, k in ipairs(cfgKeys) do
        local v = t[k]
        if v ~= nil and type(v) == type(S[k]) then
            S[k] = v
            n += 1
        end
    end
    return true, n .. " keys restored"
end

function S.overnightPreset()
    S.autoSell = true
    S.sellInterval = 300
    S.sellTakeChest = true
    S.sellReturn = true
    S.autoUpgrade = true
    S.autoPotions = true
    S.autoCrates = true
    S.autoChest = true
    S.autoClaim = true
    S.autoEquip = true
    S.autoPickaxe = true
    S.crewAutoFocus = false
    S.mineOn = false
    S.rareAlert = true
    return true
end

function S.panicOff()
    S.autoSell = false
    S.autoUpgrade = false
    S.autoPotions = false
    S.autoCrates = false
    S.autoChest = false
    S.autoClaim = false
    S.autoEquip = false
    S.autoPickaxe = false
    S.rareAlert = false
    S.crewAutoFocus = false
    S.mineOn = false
    S.teardown()
    return true
end

-- Separate coin and ore meters so passive crew income counts even before a sale.
S.income = S.income
    or {
        hist = {},
        perHour = 0,
        coin = 0,
        at = 0,
        peak = 0,
        oreHist = {},
        orePerMin = 0,
        orePeak = 0,
        ore = 0,
    }

local function oreUnits(m)
    if not MineConfig or type(MineConfig.GetOreDef) ~= "function" then
        return nil
    end
    local t = 0
    for _, bag in ipairs({ m.Ores or {}, m.Chest or {} }) do
        for key, v in pairs(bag) do
            if MineConfig.GetOreDef(key) then
                t += amount(v)
            end
        end
    end
    return t
end

function S.sampleIncome()
    local m, d = mine()
    if not m then
        return
    end
    local now = os.clock()
    local coin = tonumber(d.Money) or 0

    local h = S.income.hist
    h[#h + 1] = { t = now, c = coin }
    while #h > 40 do
        table.remove(h, 1)
    end
    local dt = now - h[1].t
    if dt >= 30 then
        S.income.perHour = math.floor((coin - h[1].c) * 3600 / dt)
        if S.income.perHour > S.income.peak then
            S.income.peak = S.income.perHour
        end
    end
    S.income.coin = coin

    local ore = oreUnits(m)
    if ore ~= nil then
        local oh = S.income.oreHist
        -- Stock removal (sale, etc.) invalidates the current ore window.
        if #oh > 0 and ore < oh[#oh].o then
            table.clear(oh)
            S.income.orePerMin = 0
        end
        oh[#oh + 1] = { t = now, o = ore }
        while #oh > 4 do
            table.remove(oh, 1)
        end
        local odt = now - oh[1].t
        if odt >= 20 then
            S.income.orePerMin = math.floor((ore - oh[1].o) * 60 / odt)
            S.income.orePeak = math.max(S.income.orePeak, S.income.orePerMin)
        end
        S.income.ore = ore
    end

    S.income.at = now
    return S.income.perHour
end

local rareRank = {
    Common = 1,
    Uncommon = 2,
    Rare = 3,
    Epic = 4,
    Legendary = 5,
    Mythical = 6,
    Exotic = 7,
    Limited = 8,
    Exclusive = 9,
    Scaled = 10,
}
S.rareSeen = S.rareSeen or {}

function S.scanRares()
    local m = mine()
    local MineCfg = mod("MineConfig")
    if not m or not MineCfg or type(MineCfg.GetOreDef) ~= "function" then
        return {}
    end
    local floor = tonumber(S.rareRank) or 6
    local found = {}
    for _, bag in ipairs({ m.Ores, m.Chest }) do
        for key, val in pairs(bag or {}) do
            local amt = amount(val)
            if amt > 0 then
                local ok, def = pcall(MineCfg.GetOreDef, key)
                local rarity = ok and type(def) == "table" and tostring(def.Rarity or "") or ""
                local rank = rareRank[rarity] or 0
                if rank >= floor and not S.rareSeen[key] then
                    S.rareSeen[key] = true
                    found[#found + 1] = {
                        key = tostring(key),
                        rarity = rarity,
                        rank = rank,

                        value = ok and type(def) == "table" and tonumber(def.Value) or 0,
                    }
                end
            end
        end
    end
    table.sort(found, function(a, b)
        return a.rank > b.rank
    end)
    return found
end

S.mineOn = S.mineOn == true
S.mineRate = tonumber(S.mineRate) or 20
S.autoChest = S.autoChest ~= false
S.autoClaim = S.autoClaim ~= false
S.autoEquip = S.autoEquip ~= false
S.autoSell = false
S.sellInterval = tonumber(S.sellInterval) or 300
S.sellTakeChest = true
S.sellOreOnly = S.sellOreOnly ~= false
S.sellMinWorth = tonumber(S.sellMinWorth) or 0
S.sellKeep = S.sellKeep or {}
S.sellReturn = S.sellReturn ~= false
S.crewAutoFocus = S.crewAutoFocus == true
S.crewNode = tonumber(S.crewNode) or 1
S.claimChest = S.claimChest ~= false
S.claimCrateDaily = S.claimCrateDaily ~= false
S.claimQuests = S.claimQuests ~= false
S.claimIndex = S.claimIndex ~= false
S.claimMail = S.claimMail ~= false
S.claimSpin = S.claimSpin ~= false
S.claimRoll = S.claimRoll ~= false
S.claimEvents = S.claimEvents ~= false
S.autoUpgrade = false
S.upCharPerStat = tonumber(S.upCharPerStat) or 3
S.upSkillPerRun = tonumber(S.upSkillPerRun) or 10
S.upCorePerRun = tonumber(S.upCorePerRun) or 5
S.upReserve = tonumber(S.upReserve) or 100000
S.upInterval = tonumber(S.upInterval) or 60
S.autoPickaxe = S.autoPickaxe ~= false
S.autoPotions = S.autoPotions == true
S.potionLead = tonumber(S.potionLead) or 60
S.autoCrates = S.autoCrates == true
S.rareAlert = S.rareAlert == true
S.rareRank = tonumber(S.rareRank) or 6
S.webhookOn = S.webhookOn == true
S.webhookUrl = type(S.webhookUrl) == "string" and S.webhookUrl or ""
S.webhookMinGain = tonumber(S.webhookMinGain) or 1000000

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(45)
        if S.autoChest and not S.dead then
            pcall(S.takeChest)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(120)
        if S.autoClaim and not S.dead then
            pcall(S.claimSweep)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(60)
        if S.autoEquip and not S.dead then
            pcall(S.equipBest)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(math.max(30, tonumber(S.sellInterval) or 300))
        if S.autoSell and not S.dead then
            pcall(S.sellNow)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(45)
        if S.crewAutoFocus and not S.dead then
            pcall(S.crewFocus, S.crewNode)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(math.max(20, tonumber(S.upInterval) or 60))
        if S.autoUpgrade and not S.dead and not S.upgrading then
            S.upgrading = true
            pcall(S.upgradeCharacters)
            pcall(S.buySkills)
            pcall(S.buyCore)
            S.upgrading = false
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(90)
        if S.autoPickaxe and not S.dead then
            pcall(S.equipBestPickaxe)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(30)
        if S.autoPotions and not S.dead then
            pcall(S.usePotions)
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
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

loop(function()
    while not S.dead and S.gen == myGen do
        pcall(S.sampleIncome)
        task.wait(20)
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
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
                    for _, f in ipairs(found) do
                        S.notify({
                            kind = "rare",
                            title = f.key .. " found",
                            fields = {
                                { name = "Rarity", value = f.rarity },
                                { name = "Value", value = f.value > 0 and fmtNum(f.value) or "-" },
                            },
                        })
                    end
                end
            end
        end
    end
end)

loop(function()
    while not S.dead and S.gen == myGen do
        task.wait(1)
        if not S.dead and S.webhookOn and #S.webhookQueue > 0 then
            local spec = table.remove(S.webhookQueue, 1)
            S.webhookStats.queued = #S.webhookQueue
            local url = tostring(S.webhookUrl or "")
            if not discordUrl(url) then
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
                    if
                        ok
                        and type(res) == "table"
                        and tonumber(res.StatusCode)
                        and tonumber(res.StatusCode) >= 200
                        and tonumber(res.StatusCode) < 300
                    then
                        S.webhookStats.sent += 1
                        S.webhookStats.last = "ok " .. tostring(res.StatusCode)
                    else
                        S.webhookStats.failed += 1

                        local status = type(res) == "table" and tonumber(res.StatusCode)
                        S.webhookStats.last = status and ("HTTP " .. status) or "request failed"
                    end
                end
            end
        end
    end
end)

-- UI bootstrap (NSMW standalone GUI)
local guiLib = G.NSMW_GUI
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    local okB, body = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/lib.luau")
    end)
    if okB and type(body) == "string" then
        local chunk = loadstring(body, "=nsmw-gui")
        if chunk then
            local okM, mod = pcall(chunk)
            if okM and type(mod) == "table" then
                guiLib = mod
            end
        end
    end
end
if type(guiLib) ~= "table" or guiLib.version ~= 2 then
    warn("[nsmw/anime] ui/lib.luau unavailable (stopped)")
    S.teardown()
    return "nsmw/anime: ui unavailable"
end
if S.dead then
    return "nsmw/anime: stopped"
end
G.NSMW_GUI = guiLib

local created, ui = pcall(guiLib.new, {
    title = "NSMW  ·  My Anime Mine",
    on_panel_shortcut = function()
        if S.refreshAllSoon then
            S.refreshAllSoon()
        end
    end,
    config_path = "NSMW_UI/anime_ui.json",
    on_unload = function()
        S.teardown()
    end,
})
if not created or type(ui) ~= "table" then
    S.teardown()
    error(created and "nsmw/anime: missing window" or ui, 0)
end
S.window = ui

local function pickLabel(val, tiers, fallback)
    for _, t in ipairs(tiers) do
        if val >= t[1] then
            return t[2]
        end
    end
    return fallback
end

local function buildUI()
    local mineTab = ui:create_tab("Mine", "file:target", "Farm")
    local lootTab = ui:create_tab("Loot", "file:bag", "Farm")
    local claimTab = ui:create_tab("Claim", "file:mail", "Farm")
    local upgTab = ui:create_tab("Upgrade", "file:flame", "Farm")
    local crewTab = ui:create_tab("Crew", "file:player", "Crew")
    local collTab = ui:create_tab("Collection", "file:collection", "Crew")
    local presetTab = ui:create_tab("Presets", "file:key", "Misc")
    local alertTab = ui:create_tab("Alerts", "file:info", "Misc")
    local codesTab = ui:create_tab("Codes & Info", "file:key", "Misc")

    S.uiSync = {}
    S.syncControls = function()
        for _, fn in ipairs(S.uiSync) do
            pcall(fn)
        end
    end

    local function toast(msg)
        if ui and not ui._unloaded and msg and msg ~= "" and type(ui.notify) == "function" then
            pcall(function()
                ui:notify({ title = "Anime Mine", text = tostring(msg), duration = 2.2 })
            end)
        end
    end
    local function addToggle(group, key, title, cb, desc)
        local w = group:create_toggle(key, {
            title = title,
            description = desc,
            default = S[key] == true,
            restore = key ~= "autoSell" and key ~= "autoUpgrade",
            callback = function(v)
                if S.dead then
                    return
                end
                if cb then
                    cb(v)
                else
                    S[key] = v
                end
            end,
        })
        if key and w and w.set_value then
            S.uiSync[#S.uiSync + 1] = function()
                w:set_value(S[key] == true, true)
            end
        end
        return w
    end
    local function addDrop(group, title, items, fmtCur, cb)
        local w = group:create_dropdown(nil, {
            title = title,
            options = items,
            default = fmtCur(),
            callback = function(v)
                if not S.dead and cb then
                    cb(v)
                end
            end,
        })
        if w and w.set_value then
            S.uiSync[#S.uiSync + 1] = function()
                w:set_value(fmtCur(), true)
            end
        end
        return w
    end
    local function addBtn(group, title, btnText, cb)
        return group:create_button(nil, {
            title = title,
            button_text = btnText,
            callback = function()
                if not S.dead then
                    cb()
                end
            end,
        })
    end
    local function addLbl(group, title, initial)
        local w = group:create_label(nil, { title = title, text = tostring(initial or "-") })
        return w,
            function(t)
                if w and w.set_text then
                    pcall(function()
                        w:set_text(tostring(t))
                    end)
                end
            end
    end

    -- Mine tab
    local gMine = mineTab:create_group("Mining", "left")
    addToggle(gMine, "mineOn", "Auto mine (hits live nodes)", function(v)
        S.mineOn = v
        say(v and "mining on" or "mining off", v and "success" or "info")
    end)
    local rateTiers = { { 20, "20 /s (measured max)" }, { 15, "15 /s" }, { 10, "10 /s" } }
    addDrop(gMine, "Hit rate", { "6 /s", "10 /s", "15 /s", "20 /s (measured max)" }, function()
        return pickLabel(S.mineRate, rateTiers, "6 /s")
    end, function(v)
        S.mineRate = tonumber(tostring(v):match("^(%d+)")) or 20
    end)
    local _, setMine = addLbl(gMine, "Status", "-")
    local function refreshMine()
        pcall(function()
            setMine(
                string.format(
                    "target %s | hits %d\nore/min %s | live nodes %d",
                    S.mineOn and S.mine.target or "idle",
                    S.mine.hits,
                    fmtNum(S.income.orePerMin),
                    #liveNodes()
                )
            )
        end)
    end
    addBtn(gMine, "Refresh", "Refresh", refreshMine)
    addBtn(gMine, "Take chest now", "Take", function()
        local ok = S.takeChest()
        local msg = ok and "chest taken" or "chest empty"
        say(msg, ok and "success" or "info")
        toast(msg)
    end)

    local gBehav = mineTab:create_group("Behaviour", "right")
    addToggle(gBehav, "autoChest", "Auto take chest (every 45s)")
    addToggle(gBehav, "autoEquip", "Auto equip best (every 60s)")

    -- Loot tab
    local gSell = lootTab:create_group("Selling", "left")
    addToggle(gSell, "autoSell", "AUTO SELL (off every reload)", function(v)
        S.autoSell = v
        say(v and "auto sell on" or "auto sell off", v and "success" or "info")
    end, "Walks to sell stand first")
    addToggle(gSell, "sellOreOnly", "Ore only (keep characters/crates)")
    addToggle(gSell, "sellTakeChest", "Pull chest before selling")
    addToggle(gSell, "sellReturn", "Return to plot after selling")
    local function fmtSellEvery()
        return (S.sellInterval <= 60 and "1 min")
            or (S.sellInterval <= 300 and "5 min")
            or (S.sellInterval <= 600 and "10 min")
            or (S.sellInterval <= 1200 and "20 min")
            or "30 min"
    end
    addDrop(gSell, "Sell every", { "1 min", "5 min", "10 min", "20 min", "30 min" }, fmtSellEvery, function(v)
        S.sellInterval = (tonumber(tostring(v):match("^(%d+)")) or 5) * 60
    end)
    local worthTiers = { { 1e6, "1,000,000" }, { 1e5, "100,000" }, { 1e4, "10,000" }, { 100, "100" } }
    addDrop(gSell, "Min ore worth", { "0 (sell all)", "100", "1,000", "10,000", "100,000", "1,000,000" }, function()
        return S.sellMinWorth >= 1000 and S.sellMinWorth < 10000 and "1,000"
            or pickLabel(S.sellMinWorth, worthTiers, "0 (sell all)")
    end, function(v)
        S.sellMinWorth = tonumber((tostring(v):gsub(",", "")):match("^(%d+)")) or 0
    end)
    local _, setSell = addLbl(gSell, "Bag", "-")
    local function refreshSell()
        pcall(function()
            local list, lines = sellableList(), {}
            for i = 1, math.min(#list, 8) do
                local e = list[i]
                lines[#lines + 1] = string.format(
                    "%s x%s  %s each%s",
                    e.name,
                    fmtNum(e.count),
                    fmtNum(e.worth),
                    keepKey(e.name) and " [KEPT]" or ""
                )
            end
            setSell(
                string.format(
                    "%d stacks sellable\n%s\nlast: %s | runs %d | items %s | coin %s | stand: %s",
                    #list,
                    #lines > 0 and table.concat(lines, "\n") or "(nothing in bag)",
                    tostring(S.sellStats.last),
                    S.sellStats.runs,
                    fmtNum(S.sellStats.items),
                    fmtNum(S.sellStats.coin),
                    atStand() and "yes" or "no"
                )
            )
        end)
    end
    addBtn(gSell, "Refresh", "Refresh", refreshSell)
    addBtn(gSell, "Sell now (real)", "Sell", function()
        local gained, msg = S.sellNow()
        refreshSell()
        local out = gained > 0 and ("sold for " .. fmtNum(gained)) or tostring(msg)
        say(out, gained > 0 and "success" or "warn")
        toast(out)
    end)
    addBtn(gSell, "Walk to stand", "Go", function()
        local ok, how = goStand()
        say(
            ok and ("went to sell stand (" .. tostring(how) .. ")") or "sell stand not found",
            ok and "success" or "warn"
        )
    end)
    addBtn(gSell, "Teleport to Plot", "Plot", function()
        teleport("Plot")
        say("teleported to plot", "info")
    end)

    local gKeep = lootTab:create_group("Keep list", "right")
    local keepList = {}
    for k in pairs(S.sellKeep) do
        keepList[#keepList + 1] = k
    end
    table.sort(keepList)
    local keepVal = table.concat(keepList, ", ")
    gKeep:create_textbox(nil, {
        title = "Protected ores",
        default = keepVal,
        placeholder = "Bullionite, Ironshard",
        callback = function(v)
            keepVal = tostring(v or "")
        end,
    })
    addBtn(gKeep, "Save keep list", "Save", function()
        S.sellKeep = {}
        for name in string.gmatch(keepVal, "[^,]+") do
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
            if name ~= "" then
                S.sellKeep[name] = true
            end
        end
        refreshSell()
        say("keep list saved", "success")
        toast("keep list saved")
    end)

    -- Claim tab
    local gClaim = claimTab:create_group("Claim sweep", "left")
    addToggle(gClaim, "autoClaim", "Auto claim (every 2 min)")
    addToggle(gClaim, "claimChest", "Chest")
    addToggle(gClaim, "claimQuests", "Daily quests")
    addToggle(gClaim, "claimIndex", "Index rewards")
    addToggle(gClaim, "claimMail", "Mailbox")
    addToggle(gClaim, "claimCrateDaily", "Crate daily")
    addToggle(gClaim, "claimSpin", "Daily spin")
    addToggle(gClaim, "claimRoll", "Daily roll")
    addToggle(gClaim, "claimEvents", "Server events")

    local gClaimSt = claimTab:create_group("Claim status", "right")
    local _, setClaim = addLbl(gClaimSt, "Summary", "-")
    local function refreshClaim()
        local st = S.claimStats
        setClaim(
            string.format(
                "runs %d\nlast: %s\ntotal +%s money, +%s gems",
                st.runs,
                tostring(st.last),
                fmtNum(st.coin),
                fmtNum(st.gems)
            )
        )
    end
    addBtn(gClaimSt, "Claim now", "Claim", function()
        local msg = S.claimSweep()
        setClaim("last: " .. msg)
        say(msg, "info")
        toast(msg)
    end)

    -- Upgrade tab
    local gWallet = upgTab:create_group("Money & Auto Upgrade", "left")
    local _, setWallet = addLbl(gWallet, "Wallet", "-")
    local function refreshWallet()
        pcall(function()
            local m, d = mine()
            if not m then
                setWallet("no player data")
                return
            end
            local prog, total = 0, 0
            if MineConfig and MineConfig.GetZoneResearchProgress then
                local ok, p, t = pcall(function()
                    return MineConfig.GetZoneResearchProgress(
                        m.Skills,
                        tostring(m.CurrentZone and ("Z" .. tostring(m.CurrentZone)) or "Z1")
                    )
                end)
                if ok then
                    prog, total = tonumber(p) or 0, tonumber(t) or 0
                end
            end
            local zones = {}
            for z, okZ in pairs(m.UnlockedZones or {}) do
                if okZ then
                    zones[#zones + 1] = tostring(z)
                end
            end
            table.sort(zones)
            setWallet(
                string.format(
                    "money %s | gems %s | tokens %s\nzone Z%s [%s] | research %d/%d\npick %s | tap %s/%s | slots %s/%s | chest %s/%s | spent %s",
                    fmtNum(d.Money),
                    fmtNum(m.Gems),
                    fmtNum(m.Tokens),
                    tostring(m.CurrentZone),
                    #zones > 0 and table.concat(zones, ", ") or "none",
                    prog,
                    total,
                    tostring(m.PickaxeTier),
                    tostring(m.TapLevel),
                    tostring(MineConfig and MineConfig.TapMaxLevel or "?"),
                    tostring(m.MinerSlots),
                    tostring(MineConfig and MineConfig.MaxMinerSlots or "?"),
                    tostring(m.ChestLevel),
                    tostring(MineConfig and MineConfig.ChestMaxLevel or "?"),
                    fmtNum(S.upStats.spent)
                )
            )
        end)
    end
    addToggle(gWallet, "autoUpgrade", "AUTO UPGRADE (off every reload)", function(v)
        S.autoUpgrade = v
        say(v and "auto upgrade on" or "auto upgrade off", v and "success" or "info")
    end)
    local resTiers = { { 1e7, "10m" }, { 1e6, "1m" }, { 1e5, "100k" }, { 1e4, "10k" } }
    local resMap = { ["10m"] = 1e7, ["1m"] = 1e6, ["100k"] = 1e5, ["10k"] = 1e4, ["0"] = 0 }
    addDrop(gWallet, "Keep in reserve", { "0", "10k", "100k", "1m", "10m" }, function()
        return pickLabel(S.upReserve, resTiers, "0")
    end, function(v)
        S.upReserve = resMap[tostring(v)] or 0
    end)
    addDrop(gWallet, "Run every", { "30 s", "1 min", "2 min", "5 min" }, function()
        return (S.upInterval <= 30 and "30 s")
            or (S.upInterval <= 60 and "1 min")
            or (S.upInterval <= 120 and "2 min")
            or "5 min"
    end, function(v)
        local n = tonumber(tostring(v):match("^(%d+)")) or 1
        S.upInterval = tostring(v):find("s") and n or n * 60
    end)
    addDrop(gWallet, "Char buys / stat", { "1", "3", "5", "10" }, function()
        return tostring(S.upCharPerStat)
    end, function(v)
        S.upCharPerStat = tonumber(v) or 3
    end)
    addDrop(gWallet, "Skill pips / run", { "5", "10", "20", "50" }, function()
        return tostring(S.upSkillPerRun)
    end, function(v)
        S.upSkillPerRun = tonumber(v) or 10
    end)
    addDrop(gWallet, "Core nodes / run", { "1", "5", "10", "25" }, function()
        return tostring(S.upCorePerRun)
    end, function(v)
        S.upCorePerRun = tonumber(v) or 5
    end)
    local _, setUp = addLbl(gWallet, "Ready", "-")
    local function refreshUp()
        pcall(function()
            local m, d = mine()
            if not m then
                setUp("no player data")
                return
            end
            local budget, charN, skillN, skillCost, coreN = (tonumber(d.Money) or 0) - reserve(), 0, 0, 0, 0
            if MineHoldLevel and MineHoldLevel.LadderState then
                for k in pairs(m.Holders or {}) do
                    for _, stat in ipairs({ "Level", "Speed", "Mining" }) do
                        local ok, token = pcall(function()
                            return MineHoldLevel.LadderState(k, stat)
                        end)
                        if ok and type(token) == "string" then
                            local cost = charCost(m, k, stat)
                            if cost and cost <= budget then
                                charN += 1
                            end
                        end
                    end
                end
            end
            if MineConfig and MineConfig.GetSkillNodes then
                for zone in pairs(m.UnlockedZones or {}) do
                    local skills = (m.Skills or {})[zone] or {}
                    local okNodes, nodes = pcall(function()
                        return MineConfig.GetSkillNodes(zone)
                    end)
                    if okNodes and type(nodes) == "table" then
                        for _, n in ipairs(nodes) do
                            if type(n) == "table" and n.Family and n.Id then
                                local okO, isOpen = pcall(function()
                                    return MineConfig.IsSkillNodeOpen(skills, n)
                                end)
                                local okM, isMax = pcall(function()
                                    return MineConfig.IsSkillNodeMaxed(skills, n)
                                end)
                                if okO and isOpen and okM and not isMax then
                                    local okC, cost = pcall(function()
                                        return MineConfig.GetSkillCost(zone, tonumber(skills[n.Family]) or 0, n.Family)
                                    end)
                                    if okC and tonumber(cost) then
                                        skillN += 1
                                        skillCost += tonumber(cost)
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if MineConfig and type(MineConfig.CoreUpgrades) == "table" then
                for _, up in ipairs(MineConfig.CoreUpgrades) do
                    if type(up) == "table" and type(up.Cost) == "function" then
                        local okL, lvl = pcall(function()
                            return MineConfig.GetCoreLevel(m, up.Id)
                        end)
                        if okL then
                            local okC, cost = pcall(up.Cost, lvl)
                            if okC and type(cost) == "number" and cost <= budget then
                                coreN += 1
                            end
                        end
                    end
                end
            end
            setUp(
                string.format(
                    "char %d | skills %d (%s) | core %d\nreserve %s | last: %s",
                    charN,
                    skillN,
                    fmtNum(skillCost),
                    coreN,
                    fmtNum(reserve()),
                    tostring(S.upStats.last)
                )
            )
        end)
    end
    addBtn(gWallet, "Run upgrades once", "Run", function()
        if S.upgrading then
            say("upgrade already in progress", "warn")
            return
        end
        S.upgrading = true
        local okU, a, b, c = pcall(function()
            return S.upgradeCharacters(), S.buySkills(), S.buyCore()
        end)
        S.upgrading = false
        refreshUp()
        refreshWallet()
        if okU then
            say(string.format("char %d | skills %d | core %d", a, b, c), "info")
        end
    end)

    local gPick = upgTab:create_group("Pickaxe & Mutation", "right")
    addToggle(gPick, "autoPickaxe", "Auto equip best pickaxe (90s)")
    addBtn(gPick, "Equip best pickaxe", "Equip", function()
        local n, best = S.equipBestPickaxe()
        say(
            n > 0 and string.format("equipped %s on %d holder(s)", tostring(best), n) or tostring(best),
            n > 0 and "success" or "info"
        )
    end)
    local _, setPick = addLbl(gPick, "Shop", "-")
    local function refreshPick()
        pcall(function()
            local m, list = mine(), pickaxeShop()
            if not m or not list then
                setPick(m and "shop config missing" or "no player data")
                return
            end
            local Stock, owned, lines = mod("MineStock"), {}, {}
            for name, count in pairs(m.Pickaxes or {}) do
                if amount(count) > 0 then
                    owned[name] = true
                end
            end
            for _, entry in ipairs(list) do
                if not owned[entry.name] then
                    local stock = "?"
                    if Stock and type(Stock.GetRemaining) == "function" then
                        local ok, rem = pcall(function()
                            return Stock.GetRemaining(m, entry.name)
                        end)
                        if ok then
                            stock = tostring(rem)
                        end
                    end
                    lines[#lines + 1] = string.format(
                        "%s %d (stock %s) %s",
                        entry.name,
                        math.floor(tonumber(entry.def.Cost) or 0),
                        stock,
                        pickaxeBlocker(m, entry) or "BUYABLE"
                    )
                    if #lines >= 6 then
                        break
                    end
                end
            end
            setPick(#lines > 0 and table.concat(lines, "\n") or "every shop pickaxe owned")
        end)
    end
    addBtn(gPick, "Buy cheapest pickaxe", "Buy", function()
        local spent, name = S.buyNextPickaxe()
        refreshWallet()
        refreshPick()
        say(
            spent > 0 and string.format("bought %s for %d", tostring(name), spent) or tostring(name),
            spent > 0 and "success" or "warn"
        )
    end)
    local mutTarget = "M1"
    addDrop(gPick, "Mutation holder", { "M1", "M2", "M3", "M4", "M5" }, function()
        return mutTarget
    end, function(v)
        mutTarget = tostring(v)
    end)
    local _, setMut = addLbl(gPick, "Mutation", "-")
    local function refreshMut()
        pcall(function()
            local m = mine()
            if not m or not MineConfig then
                setMut("no data")
                return
            end
            local okC, cost = pcall(function()
                return MineConfig.GetMutationRollCost(m, mutTarget)
            end)
            local h = (m.Holders or {})[mutTarget]
            setMut(
                string.format(
                    "%s variant: %s | cost: %s",
                    mutTarget,
                    type(h) == "table" and tostring(h.CharVariant or "none") or "empty",
                    okC and tostring(cost) or "?"
                )
            )
        end)
    end
    addBtn(gPick, "Roll mutation (spends)", "Roll", function()
        local spent, variant = S.rollMutation(mutTarget)
        refreshMut()
        refreshWallet()
        say(
            spent > 0 and string.format("rolled %s -> %s (-%d)", mutTarget, tostring(variant), spent)
                or tostring(variant),
            spent > 0 and "success" or "warn"
        )
    end)

    local gCons = upgTab:create_group("Consumables & Zone", "right")
    addToggle(gCons, "autoPotions", "Auto use potions")
    addDrop(gCons, "Re-dose lead", { "as it expires", "1 min early", "3 min early" }, function()
        return (S.potionLead >= 180 and "3 min early") or (S.potionLead >= 60 and "1 min early") or "as it expires"
    end, function(v)
        local s = tostring(v)
        S.potionLead = s:find("3 min") and 180 or (s:find("1 min") and 60 or 0)
    end)
    local _, setPotion = addLbl(gCons, "Potions", "-")
    local function refreshPotion()
        pcall(function()
            local m = mine()
            if not m then
                setPotion("no data")
                return
            end
            local held, active, now = {}, {}, os.time()
            for name, c in pairs(m.Potions or {}) do
                local n = amount(c)
                if n > 0 then
                    held[#held + 1] = string.format("%s x%d", name, n)
                end
            end
            for fam, b in pairs(m.Boosts or {}) do
                if type(b) == "table" then
                    local left = (tonumber(b.Until) or 0) - now
                    if left > 0 then
                        active[#active + 1] = string.format("%s %dm", tostring(fam), math.ceil(left / 60))
                    end
                end
            end
            table.sort(held)
            table.sort(active)
            setPotion(
                string.format(
                    "held: %s\nactive: %s",
                    #held > 0 and table.concat(held, ", ") or "none",
                    #active > 0 and table.concat(active, ", ") or "none"
                )
            )
        end)
    end
    addBtn(gCons, "Use potions now", "Use", function()
        local n, why = S.usePotions()
        refreshPotion()
        say(
            n > 0 and (n .. " potion(s) used") or ("nothing used: " .. tostring(why or "none held")),
            n > 0 and "success" or "info"
        )
    end)
    addToggle(gCons, "autoCrates", "Auto open crates (2 min)")
    addBtn(gCons, "Open everything now", "Open", function()
        local n = S.openCrates()
        say(n > 0 and (n .. " opened") or "nothing to open", n > 0 and "success" or "info")
    end)
    local zonePick = "Z1"
    addDrop(gCons, "Zone", { "Z1", "Z2", "Z3", "Z4", "Z5" }, function()
        return zonePick
    end, function(v)
        zonePick = tostring(v)
    end)
    addBtn(gCons, "Travel to zone", "Go", function()
        say(S.selectZone(zonePick) and ("asked server for " .. zonePick) or "bad zone", "info")
    end)

    -- Crew tab
    local gCrew = crewTab:create_group("Crew", "left")
    local _, setCrew = addLbl(gCrew, "Holders", "-")
    local function refreshCrew()
        pcall(function()
            local m = mine()
            if not m then
                setCrew("no player data")
                return
            end
            local rows, nodes, live = {}, nodeList(), 0
            for key, rec in pairs(m.Holders or {}) do
                if type(rec) == "table" then
                    rows[#rows + 1] = string.format(
                        "%-3s %-20s L%-3d %s",
                        key,
                        tostring(rec.CharName or "?"):sub(1, 20),
                        tonumber(rec.CharLevel) or 0,
                        (tostring(rec.Pickaxe or "-"):gsub(" Pickaxe$", ""))
                    )
                end
            end
            table.sort(rows)
            for _, n in ipairs(nodes) do
                if (tonumber(n:GetAttribute("NodeHP")) or 0) > 0 then
                    live += 1
                end
            end
            setCrew(
                string.format(
                    "%d holders | %d/%d rocks | ore/min %s\n%s\nfocus: %s",
                    #rows,
                    live,
                    #nodes,
                    fmtNum(S.income.orePerMin),
                    #rows > 0 and table.concat(rows, "\n") or "(empty)",
                    tostring(S.crewStats.last)
                )
            )
        end)
    end
    addBtn(gCrew, "Refresh", "Refresh", refreshCrew)

    local gSteer = crewTab:create_group("Steering", "right")
    addDrop(gSteer, "Rock", { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }, function()
        return tostring(S.crewNode)
    end, function(v)
        S.crewNode = tonumber(v) or 1
    end)
    addToggle(gSteer, "crewAutoFocus", "Auto steer crew (every 45s)")
    addBtn(gSteer, "Focus crew now", "Focus", function()
        local n, msg = S.crewFocus(S.crewNode)
        refreshCrew()
        say(n > 0 and msg or tostring(msg), n > 0 and "success" or "warn")
    end)

    -- Collection tab
    local gColl = collTab:create_group("Character inventory", "left")
    local collectionSort = "Game rank"
    local setCollection
    local function refreshCollection()
        local m = mine()
        if not m or not MineInventory or type(MineInventory.Collect) ~= "function" then
            setCollection("Character inventory unavailable")
            return
        end
        local ok, entries = pcall(MineInventory.Collect, m, "All")
        if not ok or type(entries) ~= "table" then
            setCollection("Character inventory unavailable")
            return
        end
        local characters, copies, worth = {}, 0, 0
        for _, entry in ipairs(entries) do
            if entry.Kind == "Character" then
                characters[#characters + 1] = entry
                copies += entry.Count or 0
                worth += entry.Worth or 0
            end
        end
        if #characters == 0 then
            setCollection("No characters in inventory")
            return
        end
        if collectionSort == "Stack worth" then
            table.sort(characters, function(a, b)
                if (a.Worth or 0) == (b.Worth or 0) then
                    return a.Key < b.Key
                end
                return (a.Worth or 0) > (b.Worth or 0)
            end)
        end
        local shown = math.min(10, #characters)
        local lines = {
            string.format(
                "%d stacks | %s copies\nTotal sell value: %s\nShowing top %d by %s",
                #characters,
                fmtNum(copies),
                fmtNum(worth),
                shown,
                collectionSort:lower()
            ),
        }
        for i = 1, shown do
            local e = characters[i]
            local name = (e.Display or e.Name or e.Key) .. (e.Variant and (" (" .. e.Variant .. ")") or "")
            lines[#lines + 1] = string.format(
                "%d. %s x%s | %s %s | Lv %s | %s",
                i,
                name,
                fmtNum(e.Count),
                e.Rarity or "?",
                e.Role or "?",
                fmtNum(e.Level),
                fmtNum(e.Worth)
            )
        end
        setCollection(table.concat(lines, "\n"))
    end
    addDrop(gColl, "Sort by", { "Game rank", "Stack worth" }, function()
        return collectionSort
    end, function(v)
        collectionSort = v
        refreshCollection()
    end)
    addBtn(gColl, "Refresh collection", "Refresh", refreshCollection)
    local _, setCollRes = addLbl(gColl, "Top Characters", "Loading inventory...")
    setCollection = setCollRes

    -- Presets tab
    local gOver = presetTab:create_group("Overnight", "left")
    local _, setPreset = addLbl(gOver, "Active flags", "-")
    local function refreshPreset()
        pcall(function()
            setPreset(
                string.format(
                    "mine %s | sell %s (%dm) | upgrade %s\npotions %s | crates %s | chest %s | claim %s\nreserve %s | webhook %s",
                    S.mineOn and "ON" or "off",
                    S.autoSell and "ON" or "off",
                    math.floor((S.sellInterval or 0) / 60),
                    S.autoUpgrade and "ON" or "off",
                    S.autoPotions and "ON" or "off",
                    S.autoCrates and "ON" or "off",
                    S.autoChest and "ON" or "off",
                    S.autoClaim and "ON" or "off",
                    fmtNum(S.upReserve),
                    S.webhookOn and "on" or "off"
                )
            )
        end)
    end
    addBtn(gOver, "ARM OVERNIGHT (sell + upgrade)", "Arm", function()
        S.overnightPreset()
        S.syncControls()
        refreshPreset()
        S.refreshAllSoon()
        say("overnight armed: sell + upgrade ON", "warn")
        S.notify({
            kind = "preset",
            title = "Overnight armed",
            fields = {
                { name = "Sell", value = string.format("every %d min", math.floor((S.sellInterval or 0) / 60)) },
                { name = "Upgrade", value = "on, reserve " .. fmtNum(S.upReserve) },
                { name = "Mining", value = "off" },
            },
        })
    end)
    addBtn(gOver, "PANIC OFF (end session and close window)", "STOP", function()
        S.panicOff()
        say("session stopped", "info")
    end)

    local gRes = presetTab:create_group("Reserve & Settings File", "right")
    local resTiers2 =
        { { 1e8, "100,000,000" }, { 1e7, "10,000,000" }, { 1e6, "1,000,000" }, { 1e5, "100,000" }, { 1e4, "10,000" } }
    addDrop(gRes, "Reserve", { "0", "10,000", "100,000", "1,000,000", "10,000,000", "100,000,000" }, function()
        return pickLabel(S.upReserve, resTiers2, "0")
    end, function(v)
        S.upReserve = tonumber((tostring(v):gsub(",", ""))) or 0
        S.syncControls()
        refreshPreset()
    end)
    local _, setCfg = addLbl(gRes, "Config", "-")
    addBtn(gRes, "Save settings", "Save", function()
        local ok, msg = S.saveConfig()
        setCfg(tostring(msg))
        say(ok and ("saved: " .. tostring(msg)) or ("not saved: " .. tostring(msg)), ok and "success" or "warn")
    end)
    addBtn(gRes, "Load settings", "Load", function()
        local ok, msg = S.loadConfig()
        setCfg(tostring(msg))
        if ok then
            S.syncControls()
        end
        refreshPreset()
        S.refreshAllSoon()
        say(ok and ("loaded: " .. tostring(msg)) or ("not loaded: " .. tostring(msg)), ok and "success" or "warn")
    end)

    -- Alerts tab
    local gInc = alertTab:create_group("Income", "left")
    local _, setIncome = addLbl(gInc, "Rate", "-")
    local function refreshIncome()
        pcall(function()
            local inc, h = S.income, S.income.hist
            local span = #h > 1 and (h[#h].t - h[1].t) or 0
            setIncome(
                string.format(
                    "coin %s | ore %s\nore/min %s (peak %s) | coin/hr %s (peak %s)\nwindow %d / %ds | sold %s",
                    fmtNum(inc.coin),
                    fmtNum(inc.ore),
                    fmtNum(inc.orePerMin),
                    fmtNum(inc.orePeak),
                    fmtNum(inc.perHour),
                    fmtNum(inc.peak),
                    #h,
                    math.floor(span),
                    fmtNum(S.sellStats.coin)
                )
            )
        end)
    end
    addBtn(gInc, "Reset income window", "Reset", function()
        S.income.hist, S.income.oreHist, S.income.perHour, S.income.peak, S.income.orePerMin, S.income.orePeak =
            {}, {}, 0, 0, 0, 0
        refreshIncome()
        say("income window reset", "info")
    end)

    local gRare = alertTab:create_group("Rare ore alerts", "left")
    local rareTiers =
        { { 9, "Exclusive" }, { 8, "Limited" }, { 7, "Exotic" }, { 6, "Mythical" }, { 5, "Legendary" }, { 4, "Epic" } }
    addDrop(
        gRare,
        "Alert at or above",
        { "Rare", "Epic", "Legendary", "Mythical", "Exotic", "Limited", "Exclusive" },
        function()
            return pickLabel(S.rareRank, rareTiers, "Rare")
        end,
        function(v)
            S.rareRank = rareRank[tostring(v)] or 6
        end
    )
    addToggle(gRare, "rareAlert", "Announce rare ore in Discord")
    local _, setRare = addLbl(gRare, "Tracked", "-")
    local function refreshRare()
        pcall(function()
            local seen = {}
            for k in pairs(S.rareSeen) do
                seen[#seen + 1] = tostring(k)
            end
            table.sort(seen)
            setRare(
                string.format(
                    "rank %d | tracked: %d\n%s",
                    S.rareRank,
                    #seen,
                    #seen > 0 and table.concat(seen, ", ") or "none yet"
                )
            )
        end)
    end
    addBtn(gRare, "Clear tracked list", "Clear", function()
        S.rareSeen = {}
        refreshRare()
        say("rare list cleared", "info")
    end)

    local gHook = alertTab:create_group("Discord webhook", "right")
    local urlVal = tostring(S.webhookUrl or "")
    gHook:create_textbox(nil, {
        title = "Webhook URL",
        default = urlVal,
        placeholder = "https://discord.com/api/webhooks/...",
        callback = function(v)
            urlVal = tostring(v or "")
        end,
    })
    local _, setHook = addLbl(gHook, "Status", "-")
    local function refreshHook()
        pcall(function()
            local st = S.webhookStats
            setHook(
                string.format(
                    "armed: %s | queued: %d | sent %d | failed %d\nlast: %s | threshold: %s",
                    S.webhookOn and "yes" or "no",
                    #S.webhookQueue,
                    st.sent,
                    st.failed,
                    tostring(st.last),
                    fmtNum(S.webhookMinGain)
                )
            )
        end)
    end
    addToggle(gHook, "webhookOn", "Send alerts to Discord", function(v)
        S.webhookOn = v
        if not v then
            table.clear(S.webhookQueue)
            S.webhookStats.queued = 0
        end
        refreshHook()
    end)
    addBtn(gHook, "Set URL for this session", "Set", function()
        local u = tostring(urlVal or ""):match("^%s*(.-)%s*$")
        if u ~= S.webhookUrl then
            table.clear(S.webhookQueue)
            S.webhookStats.queued = 0
        end
        if not discordUrl(u) then
            S.webhookUrl = ""
            S.webhookStats.last = u == "" and "URL cleared" or "invalid Discord URL"
            refreshHook()
            return
        end
        S.webhookUrl, S.webhookStats.last = u, "URL set for this session"
        refreshHook()
    end)
    addBtn(gHook, "Send test message", "Test", function()
        if not S.webhookOn then
            say("alerts are off", "warn")
            return
        end
        if not discordUrl(S.webhookUrl) then
            say("set a URL first", "warn")
            return
        end
        S.notify({
            kind = "test",
            title = "Webhook connected",
            fields = {
                { name = "Balance", value = fmtNum(money()) },
                { name = "Zone", value = "Z" .. tostring((mine() or {}).CurrentZone or "?") },
                { name = "Ore/min", value = fmtNum(S.income.orePerMin) },
            },
        })
        say("test queued - watch the last line", "info")
    end)

    local gCodes = codesTab:create_group("Codes & Info", "left")
    local codeVal = ""
    gCodes:create_textbox(nil, {
        title = "Codes",
        placeholder = "CODE1, CODE2, CODE3",
        callback = function(v)
            codeVal = tostring(v or "")
        end,
    })
    local _, setCode = addLbl(gCodes, "Redeem", "-")
    addBtn(gCodes, "Redeem codes", "Redeem", function()
        local n, msg = S.redeemCodes(codeVal)
        local tried = 0
        for _ in pairs(S.codesSent) do
            tried += 1
        end
        setCode(string.format("last: %s | tried: %d", tostring(msg), tried))
        say(tostring(msg), n > 0 and "info" or "warn")
    end)
    addBtn(gCodes, "Clear sent list", "Clear", function()
        S.codesSent = {}
        setCode("sent list cleared")
        say("codes can be retried", "info")
    end)
    local _, setInfo = addLbl(gCodes, "Account", "-")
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
        setInfo(
            string.format(
                "money %s | gems %s | zone %s | pick %s\nbag: %s\nchest: %s",
                fmtNum(d.Money),
                fmtNum(m.Gems),
                tostring(m.CurrentZone),
                tostring(m.PickaxeTier),
                #ores > 0 and table.concat(ores, ", ") or "(empty)",
                #chest > 0 and table.concat(chest, ", ") or "(empty)"
            )
        )
    end
    local _, setBus = addLbl(gCodes, "Event bus", "-")
    local function refreshBus()
        setBus(string.format("queued %d | sent %d/%d | dropped %d", #bus.queue, bus.sent, S.eventCap, bus.dropped))
    end

    ui:create_settings({
        version = "v1",
        description = "Mining, loot, upgrades, crew management and alerts.",
        notes = "No trade, gifting, ascend or prestige.",
    })

    S.refreshAllSoon = function()
        task.delay(0, function()
            if S.refreshAll then
                pcall(S.refreshAll, true)
            end
        end)
    end
    local refreshers = {
        { "mine", refreshMine },
        { "sell", refreshSell, 5 },
        { "claim", refreshClaim, 5 },
        { "info", refreshInfo, 3 },
        { "bus", refreshBus },
        { "wallet", refreshWallet, 2 },
        { "up", refreshUp, 5 },
        { "pick", refreshPick, 5 },
        { "mut", refreshMut, 5 },
        { "potion", refreshPotion, 3 },
        { "crew", refreshCrew, 2 },
        { "collection", refreshCollection, 5 },
        { "preset", refreshPreset, 2 },
        { "income", refreshIncome, 2 },
        { "hook", refreshHook, 2 },
        { "rare", refreshRare, 5 },
    }
    local refreshedAt = {}
    S.refreshAll = function(force)
        if S.dead then
            return 0
        end
        local now = os.clock()
        for _, entry in ipairs(refreshers) do
            local name, fnRef, interval = entry[1], entry[2], entry[3]
            if force or not interval or not refreshedAt[name] or now - refreshedAt[name] >= interval then
                refreshedAt[name] = now
                pcall(fnRef)
            end
        end
        return #refreshers
    end
    loop(function()
        while not S.dead and S.gen == myGen do
            task.wait(1)
            S.refreshAll(false)
        end
    end)
end

local built, buildError = pcall(buildUI)
if not built then
    S.teardown()
    error(buildError, 0)
end
if S.dead then
    return "nsmw/anime: stopped"
end

local opened = pcall(function()
    ui:set_open(true)
end)
if not opened or S.dead then
    S.teardown()
    return "nsmw/anime: window unavailable (stopped)"
end

for _, t in ipairs(S.loops) do
    task.defer(t)
end

say(
    string.format(
        "online — mine %s | autoSell %s | autoUpgrade %s | cap %d ev/s",
        S.mineOn and "on" or "off",
        S.autoSell and "on" or "off",
        S.autoUpgrade and "on" or "off",
        S.eventCap
    )
)

return { version = "anime-v1", unload = S.teardown }
