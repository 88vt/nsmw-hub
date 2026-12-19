-- NSMW · Cursed Blade
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RF = game:GetService("ReplicatedFirst")
local Scripts = RF:WaitForChild("Scripts")
local function getLP()
    return Players.LocalPlayer
end

local G = getgenv()
G.CURSED = G.CURSED or {}
local S = G.CURSED
G.NSMW = S

if type(S.unload) == "function" then
    pcall(S.unload)
end
S.gen = (S.gen or 0) + 1
local myGen = S.gen

for _, k in ipairs({ "farmConn", "dropConn", "taskConn", "autoConn" }) do
    if S[k] then
        pcall(function()
            S[k]:Disconnect()
        end)
        S[k] = nil
    end
end
for _, k in ipairs({ "mainWindow", "hudWindow" }) do
    if S[k] then
        pcall(function()
            S[k]:Remove()
        end)
        S[k] = nil
    end
end

S.farmOn = S.farmOn ~= false
S.targetMode = S.targetMode or "Nearest"
S.minQuality = S.minQuality or "All"
S.castsPerTick = tonumber(S.castsPerTick) or 1
S.burstEvery = tonumber(S.burstEvery) or 0
if S.paceVersion ~= 2 then
    S.castsPerTick, S.burstEvery, S.paceVersion = 1, 0, 2
end
S.immuneMs = tonumber(S.immuneMs) or 2500
S.safeHp = tonumber(S.safeHp) or 30
S.extraSkills = S.extraSkills == true
S.autoRetarget = S.autoRetarget ~= false
S.hudVisible = S.hudVisible == true
S.autoMap = S.autoMap ~= false
S.mapId = tonumber(S.mapId) or 1001

S.autoAttr = S.autoAttr ~= false
S.attrSplit = S.attrSplit or "All Power"
S.attrStat = S.attrStat or {}
S.attrStat.spent = tonumber(S.attrStat.spent) or 0
S.attrStat.last = S.attrStat.last or "-"
S.autoTalent = S.autoTalent ~= false
S.talentStat = S.talentStat or {}
S.talentStat.spent = tonumber(S.talentStat.spent) or 0
S.talentStat.last = S.talentStat.last or "-"
S.autoTaskRepop = S.autoTaskRepop ~= false
S.taskRepopEvery = tonumber(S.taskRepopEvery) or 20
S.taskStat = S.taskStat or {}
S.taskStat.repops = tonumber(S.taskStat.repops) or 0
S.taskStat.last = S.taskStat.last or "-"

S.sleepMode = false
local sleepFile = "nsmw_sleep.luau"
local function readSleepFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then
        return nil
    end
    local ok, src = pcall(readfile, sleepFile)
    if not ok or type(src) ~= "string" or src == "" then
        return nil
    end
    local fn = loadstring(src)
    if not fn then
        return nil
    end
    local ok2, t = pcall(fn)
    return (ok2 and type(t) == "table") and t or nil
end
local sleepSaved = readSleepFile()
if type(sleepSaved) == "table" then
    if sleepSaved.enabled == true then
        S.sleepMode = true
    end
    if tonumber(sleepSaved.mapId) then
        S.mapId = tonumber(sleepSaved.mapId)
    end
end

S.meter = S.meter or {}
S.meter.hits = tonumber(S.meter.hits) or 0
S.meter.dmg = tonumber(S.meter.dmg) or 0
S.meter.taken = tonumber(S.meter.taken) or 0
S.meter.dps = tonumber(S.meter.dps) or 0
S.meter.peak = tonumber(S.meter.peak) or 0

S.rate = S.rate or {}
S.rate.exp0 = tonumber(S.rate.exp0) or 0
S.rate.t0 = tonumber(S.rate.t0) or 0
S.rate.perMin = tonumber(S.rate.perMin) or 0
S.rate.level = tonumber(S.rate.level) or 0
S.rate.levelUpAt = tonumber(S.rate.levelUpAt) or 0

S.autoMail = S.autoMail ~= false
S.autoUse = S.autoUse == true
S.useChest = S.useChest ~= false
S.usePotion = S.usePotion ~= false
S.useMaxPerTick = tonumber(S.useMaxPerTick) or 5
S.mail = S.mail or {}
S.mail.claimed = tonumber(S.mail.claimed) or 0
S.mail.last = S.mail.last or "-"
S.use = S.use or {}
S.use.total = tonumber(S.use.total) or 0
S.use.last = S.use.last or "-"
S.quest = S.quest or {}
S.quest.state = S.quest.state or "-"
S.autoTitle = S.autoTitle == true
S.titleGoal = S.titleGoal or "Damage"
S.titleStat = S.titleStat or { last = "-" }
S.codeInput = S.codeInput or ""

local minQualityMap = { ["All"] = 0, ["1+"] = 1, ["2+"] = 2, ["3+"] = 3, ["4 only"] = 4 }

local function fmt(n)
    n = tonumber(n) or 0
    if n >= 1e9 then
        return string.format("%.2fB", n / 1e9)
    end
    if n >= 1e6 then
        return string.format("%.2fM", n / 1e6)
    end
    if n >= 1e3 then
        return string.format("%.2fk", n / 1e3)
    end
    return string.format("%.0f", n)
end
local function fmt0(n)
    return string.format("%.0f", tonumber(n) or 0)
end

local function say(text, kind)
    local msg = "[nsmw/cursed] " .. tostring(text)
    if kind == "error" or kind == "warning" then
        warn(msg)
    else
        print(msg)
    end
end

local function reqModule(node)
    if not node then
        return nil
    end
    local ok, mod = pcall(require, node)
    if ok then
        return mod
    end
    return nil
end

local CPmod
local function getCP()
    if not CPmod then
        local obj = Scripts:FindFirstChild("Object")
        local node = obj and obj:FindFirstChild("ClientPlayer")
        if node then
            CPmod = reqModule(node)
        end
    end
    return CPmod and CPmod.cPlayer
end

local mgrCache = {}
local function getManager(name)
    if mgrCache[name] ~= nil then
        return mgrCache[name]
    end
    local base = Scripts:FindFirstChild("BaseManager")
    local node = base and base:FindFirstChild(name)
    local mod = node and reqModule(node)
    mgrCache[name] = mod or false
    return mod
end

local DataMgrCached
local function getDataMgr()
    if DataMgrCached ~= nil then
        return DataMgrCached
    end
    local m = getManager("DataMgr")
    DataMgrCached = m or false
    return m
end

local function base(key)
    local DM = getDataMgr()
    if not DM then
        return nil
    end
    local ok, v = pcall(function()
        return DM:GetPlayerBaseData(key)
    end)
    if ok then
        return v
    end
    return nil
end

local cfgCache, cfgPending = {}, {}
local function configAsync(kind, id)
    local key = kind .. ":" .. tostring(id)
    local hit = cfgCache[key]
    if hit ~= nil then
        return hit or nil
    end
    if not cfgPending[key] then
        cfgPending[key] = true
        task.spawn(function()
            local DM = getDataMgr()
            if DM then
                local ok, cfg = pcall(function()
                    return DM:GetConfig(kind, id)
                end)
                cfgCache[key] = (ok and type(cfg) == "table") and cfg or false
            else
                cfgPending[key] = nil
            end
        end)
    end
    return nil
end
local function itemConfig(id)
    if not id then
        return nil
    end
    return configAsync("ItemData", id)
end

local ToolCached
local function getTool()
    if ToolCached ~= nil then
        return ToolCached
    end
    local obj = Scripts:FindFirstChild("Object")
    local util = obj and obj:FindFirstChild("Utility")
    local node = util and util:FindFirstChild("Tool")
    local mod = node and reqModule(node)
    ToolCached = mod or false
    return mod
end

local levelCurve = {
    0,
    525,
    1760,
    3781,
    7184,
    12186,
    19324,
    29377,
    43181,
    61693,
    85990,
    117506,
    157384,
    207736,
    269997,
    346462,
    439268,
    551295,
    685171,
    843709,
    1068452,
    1266791,
    1505886,
    1782121,
    2100271,
    2465627,
    2884037,
    3361958,
    3906516,
    4525555,
    5227707,
    6022453,
    6920204,
    7932368,
    9071444,
    10351102,
    11786287,
    13393314,
    15189984,
    17195698,
    19431585,
    21920633,
    24687838,
    27760352,
    31167650,
    34941702,
    39117163,
    43731569,
    48825548,
    54443049,
    60631577,
    67442453,
    74931085,
    83157255,
    92185426,
    102085074,
    112931028,
    124803843,
    137790190,
    151983272,
    167483262,
    184397773,
    202842353,
    222941007,
    244826756,
    268642228,
    294540275,
    322684640,
    353250655,
    386425977,
    422411373,
    461421545,
    503686007,
    549450006,
    598975501,
    652542189,
    710448601,
    773013244,
    840575820,
    913498502,
    992167287,
    1076993420,
    1168414896,
    1266898039,
    1372939179,
    1487066404,
    1609841412,
    1741861466,
    1883761448,
    2036216018,
    2199941895,
    2375700249,
    2564299226,
    2766596596,
    2983502544,
    3215982602,
    3465060730,
    3731822558,
    4017418792,
    4323068790,
}
local function levelFromExp(exp)
    exp = tonumber(exp) or 0
    local lv = 1
    for i = 2, #levelCurve do
        if exp >= levelCurve[i] then
            lv = i
        else
            break
        end
    end
    return lv
end

local function expToNext(exp)
    exp = tonumber(exp) or 0
    local lv = levelFromExp(exp)
    local nxt = levelCurve[lv + 1]
    if not nxt then
        return 0
    end
    return math.max(0, nxt - exp)
end

local levelFnTried = false
local function playerLevel()
    local exp = tonumber(base("exp")) or 0
    if not levelFnTried then
        levelFnTried = true
        task.spawn(function()
            local T = getTool()
            if not T then
                return
            end
            local ok, lv = pcall(function()
                return T:GetLevelWithExp(exp)
            end)
            if ok and tonumber(lv) then
                S.levelOverride = tonumber(lv)
            end
        end)
    end
    return levelFromExp(exp)
end

local function sampleRate()
    local exp = tonumber(base("exp")) or 0
    local now = os.clock()
    local r = S.rate
    if r.t0 == 0 then
        r.exp0, r.t0 = exp, now
        return 0
    end
    local dt = now - r.t0

    if dt < 10 then
        return r.perMin
    end
    local gained = exp - r.exp0
    if gained < 0 then
        gained = 0
    end
    local inst = gained * 60 / dt
    r.perMin = math.floor(r.perMin > 0 and (r.perMin * 0.4 + inst * 0.6) or inst)
    r.exp0, r.t0 = exp, now
    r.level = playerLevel()
    return r.perMin
end

local function playerPos()
    local p = getLP()
    local c = p and p.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position or nil
end

local function buildTarget(m)
    local hum = m:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        return nil
    end
    local part = m.PrimaryPart or hum.RootPart or m:FindFirstChildWhichIsA("BasePart", true)
    if not part then
        return nil
    end
    return {
        model = m,
        hum = hum,
        part = part,
        quality = tonumber(m:GetAttribute("quality")) or 0,
    }
end

local Meter = { window = {}, lastHit = 0 }

local function meterHit(dmg)
    local v = tonumber(dmg)
    if not v and type(dmg) == "table" then
        local ok, g = pcall(function()
            return dmg:GetValue()
        end)
        if ok then
            v = tonumber(g)
        end
    end
    if not v then
        return
    end
    local m = S.meter
    m.hits += 1
    m.dmg += v
    local t = os.clock()
    Meter.lastHit = t
    Meter.window[#Meter.window + 1] = { t = t, d = v }
    while #Meter.window > 0 and t - Meter.window[1].t > 3 do
        table.remove(Meter.window, 1)
    end
    local sum = 0
    for _, e in ipairs(Meter.window) do
        sum += e.d
    end
    local first = Meter.window[1] and Meter.window[1].t or t
    local span = math.max(1, math.min(3, t - first))
    m.dps = sum / span
    if m.dps > m.peak then
        m.peak = m.dps
    end
end

local function meterTaken(dmg)
    local v = tonumber(dmg)
    if not v and type(dmg) == "table" then
        local ok, g = pcall(function()
            return dmg:GetValue()
        end)
        if ok then
            v = tonumber(g)
        end
    end
    if v then
        S.meter.taken += v
    end
end

local Farm = {
    target = nil,
    lastHp = nil,
    lastChange = 0,
    nextFire = 0,
    blacklist = {},
    hookedMe = nil,
    lastGoodWorld = nil,
    goodAt = 0,
}

local function ensureMeterHooks()
    local me = getCP()
    if not me or me == Farm.hookedMe then
        return
    end
    Farm.hookedMe = me
    pcall(function()
        me:AddEvent("Atk", function(dmg)
            meterHit(dmg)
        end)
    end)
    pcall(function()
        me:AddEvent("Hurt", function(dmg)
            meterTaken(dmg)
        end)
    end)
end

local Boot = { lastTry = 0, lastMap = 0, lobbyTries = 0, bodyAt = 0, bodyTry = 0 }

local function buildClientPlayer()
    local obj = Scripts:FindFirstChild("Object")
    local node = obj and obj:FindFirstChild("ClientPlayer")
    if not node then
        return nil
    end
    local CP = reqModule(node)
    if not CP then
        return nil
    end
    if CP.cPlayer then
        return CP.cPlayer
    end

    local th = node:FindFirstChild("TopHud")
    if th then
        local ok = pcall(require, th)
        if not ok then
            pcall(function()
                th:Destroy()
            end)
        end
    end

    local env = (type(getrenv) == "function") and getrenv() or nil
    local GG = env and env._G
    local data = { blood = 100, atk = 3, speed = 16, getScore = 1, maxEnergy = 100 }
    if GG and type(GG.New) == "function" then
        pcall(function()
            GG.New("ClientPlayer")(data)
        end)
    elseif GG and type(GG.Type) == "function" then
        local okc, cls = pcall(function()
            return GG.Type("ClientPlayer")
        end)
        if okc and type(cls) == "table" then
            pcall(function()
                local inst = setmetatable({}, cls)
                inst:new(data)
            end)
        end
    end
    return CP.cPlayer
end

local lobbyPlace = 112107733863518
local mapFile = "nsmw_map.luau"

local mapList = {
    { 1001, "Desolate Old Village" },
    { 1002, "Bone Necropolis" },
    { 1003, "Desolate Wheat Fields" },
    { 1004, "Fetid Swampland" },
    { 1005, "Bandit Stronghold" },
    { 1006, "Open Mines" },
    { 1007, "Silver Village" },
    { 1008, "Boulder Hills" },
    { 1009, "Goblin Camp" },
    { 1010, "Cursed Temple" },
    { 1011, "Ruined Grove" },
    { 1012, "Cursed Greattree" },
    { 301, "Dungeon - Simple (lv 5)", level = 5, quality = 1 },
    { 302, "Dungeon - Normal (lv 20)", level = 20, quality = 2 },
    { 303, "Dungeon - Hard (lv 50)", level = 50, quality = 3 },
    { 304, "Dungeon - Hell (lv 75)", level = 75, quality = 4 },
    { 401, "Explore - Plague Village (lv 20)", level = 20 },
    { 402, "Explore - Silver Valley (lv 40)", level = 40 },
    { 403, "Explore - Twisted Wilds (lv 60)", level = 60 },
}
local mapById = {}
local mapLabels = {}
for _, row in ipairs(mapList) do
    mapById[row[1]] = row
    mapLabels[#mapLabels + 1] = string.format("%d  %s", row[1], row[2])
end

local function readMapFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then
        return nil
    end
    local ok, src = pcall(readfile, mapFile)
    if not ok or type(src) ~= "string" or src == "" then
        return nil
    end
    local fn = loadstring(src)
    if not fn then
        return nil
    end
    local ok2, t = pcall(fn)
    if ok2 and type(t) == "table" and tonumber(t.id) then
        return tonumber(t.id)
    end
    return nil
end

local function writeMapFile(id)
    if type(writefile) ~= "function" then
        return false
    end
    if id then
        return pcall(writefile, mapFile, string.format("return { id = %d }\n", id))
    end
    if type(delfile) == "function" then
        return pcall(delfile, mapFile)
    end
    return pcall(writefile, mapFile, "return {}\n")
end

local mapSaved = readMapFile()
if mapSaved then
    S.mapId = mapSaved
end

function S.requestMap(id)
    id = tonumber(id) or tonumber(S.mapId)
    if not id then
        return false
    end
    if tonumber(S.mapId) ~= id then
        S.safePos = nil
    end
    S.mapId = id
    writeMapFile(id)
    local w = tonumber(base("world"))
    local GM = getManager("GameMgr")
    if not GM then
        return false
    end
    if w == id then
        local lp = getLP()
        if lp and not lp.Character then
            pcall(function()
                GM:PlayerRespawn({})
            end)
        end
        writeMapFile(nil)
        return true
    end
    if w == 1000 then
        Boot.lastMap = 0
        return true
    end

    local ok = pcall(function()
        game:GetService("TeleportService"):Teleport(lobbyPlace, getLP())
    end)
    if not ok then
        writeMapFile(nil)
    end
    return ok
end

local function autoMapTick()
    if not S.farmOn then
        return
    end
    local w = tonumber(base("world"))
    if w ~= 1000 then
        Boot.lastMap = 0
        Boot.lobbyTries = 0
        return
    end
    if S.autoMap == false and not readMapFile() then
        return
    end
    local now = os.clock()
    if now - Boot.lastMap < 15 then
        return
    end
    Boot.lastMap = now
    local GM = getManager("GameMgr")
    if not GM then
        return
    end
    local lv = math.max(1, playerLevel())
    local meta = mapById[S.mapId]
    local payload = { id = S.mapId, level = (meta and meta.level) or lv }
    if meta and meta.quality then
        payload.quality = meta.quality
    end
    local ok = pcall(function()
        GM:ChallengeMap(payload)
    end)
    if ok then
        writeMapFile(nil)
        say(string.format("entering map %d (level %d)", S.mapId, payload.level), "info")

        task.spawn(function()
            task.wait(4)
            if tonumber(base("world")) ~= 1000 then
                pcall(function()
                    GM:PlayerRespawn({})
                end)
            end
        end)
    end
end

local attrSplits = {
    ["All Power"] = { power = 1.0, agile = 0.0, wisdom = 0.0 },
    ["Power 2/3"] = { power = 2 / 3, agile = 1 / 6, wisdom = 1 / 6 },
    ["Power/Agile"] = { power = 0.5, agile = 0.5, wisdom = 0.0 },
}

local function attrBudget()
    local lv = playerLevel()
    return math.max(0, (lv - 1) * 3)
end

local function attrSpent()
    return (tonumber(base("power")) or 0) + (tonumber(base("agile")) or 0) + (tonumber(base("wisdom")) or 0)
end

function S.spendAttributes()
    local GM = getManager("GameMgr")
    if not GM then
        return 0
    end
    local free = attrBudget() - attrSpent()
    if free <= 0 then
        return 0
    end
    local split = attrSplits[S.attrSplit] or attrSplits["All Power"]
    local power = math.floor(free * split.power)
    local agile = math.floor(free * split.agile)
    local wisdom = free - power - agile
    if wisdom < 0 then
        wisdom = 0
    end
    local sent = 0
    local ok = pcall(function()
        GM:AddAttribute({ power = power, agile = agile, wisdom = wisdom })
    end)
    if ok then
        sent = power + agile + wisdom
    end
    if sent > 0 then
        S.attrStat.spent += sent
        S.attrStat.last = string.format("+%d (p%d a%d w%d)", sent, power, agile, wisdom)
        say(string.format("attributes: +%d power, +%d agile, +%d wisdom", power, agile, wisdom), "success")
    end
    return sent
end

local talentCost = { 5, 10, 20, 30, 50 }
local talentGate = { 0, 10, 30, 80, 130 }

function S.spendTalents()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then
        return 0
    end
    local ok, t = pcall(function()
        return DM:GetTalent()
    end)
    if not ok or type(t) ~= "table" then
        return 0
    end

    local queue = {}
    local sig = {}
    for _, tree in ipairs({ "power", "agile", "wisdom" }) do
        local points = tonumber(t[tree .. "Point"]) or 0
        sig[#sig + 1] = tree .. "=" .. tostring(points)
        local tiers = t[tree]
        if type(tiers) == "table" then
            local spentSoFar = 0
            for lvl = 1, 5 do
                local tier = tiers[lvl]
                local cost = talentCost[lvl]
                local gate = talentGate[lvl]
                if type(tier) == "table" and spentSoFar >= gate then
                    local n, taken, cand = 0, 0, {}
                    for id, entry in pairs(tier) do
                        n += 1
                        local st = type(entry) == "table" and entry[2] or 1
                        if st == 2 then
                            cand[#cand + 1] = id
                        elseif st == 3 then
                            taken += 1
                        end
                    end
                    local affordable = math.floor(math.max(0, points - spentSoFar) / cost)
                    table.sort(cand)
                    for _, id in ipairs(cand) do
                        if taken >= affordable then
                            break
                        end
                        queue[#queue + 1] = { id = id, lvl = lvl }
                        taken += 1
                    end
                    spentSoFar += n * cost
                end
            end
        end
    end
    if #queue == 0 then
        return 0
    end
    table.sort(queue, function(a, b)
        return a.lvl < b.lvl
    end)

    local sigStr = table.concat(sig, ",")
    if S.talentSig ~= sigStr then
        S.talentSig = sigStr
        S.talentTried = {}
    end
    S.talentTried = S.talentTried or {}
    local added = 0
    for _, item in ipairs(queue) do
        local key = tostring(item.id)
        if not S.talentTried[key] then
            S.talentTried[key] = true
            local okAdd = pcall(function()
                GM:AddTalent(item.id)
            end)
            if okAdd then
                added += 1
            end
            task.wait(0.35)
        end
    end
    if added > 0 then
        S.talentStat.spent += added
        S.talentStat.last = "+" .. added .. " talents"
        say(added .. " talent activated", "success")
    end
    return added
end

local titleCfgCache, modCfgCache
local function loadTitleConfigs()
    local NM = getManager("NetMgr")
    if not NM then
        return nil, nil
    end
    if not titleCfgCache then
        local ok, td = pcall(function()
            return NM:InvokeServer("GetConfigData", "TitleData")
        end)
        if ok and type(td) == "table" then
            local map = {}
            for _, v in pairs(td._array or td) do
                if type(v) == "table" and v.id then
                    map[tonumber(v.id)] = v
                end
            end
            titleCfgCache = map
        end
    end
    if not modCfgCache then
        local ok, md = pcall(function()
            return NM:InvokeServer("GetConfigData", "ModifierData")
        end)
        if ok and type(md) == "table" then
            local map = {}
            for _, v in pairs(md._array or md) do
                if type(v) == "table" and v.id then
                    map[tonumber(v.id)] = v
                end
            end
            modCfgCache = map
        end
    end
    return titleCfgCache, modCfgCache
end

local function scoreTitle(cfg, mods, goal)
    local mlist = cfg and cfg.modifier and (cfg.modifier._array or cfg.modifier)
    if type(mlist) ~= "table" then
        return 0, ""
    end
    local score, parts = 0, {}
    for _, mid in pairs(mlist) do
        local m = mods[tonumber(mid)]
        if type(m) == "table" then
            local tags = m.tag and (m.tag._array or m.tag) or {}
            local bases = m.base and (m.base._array or m.base) or {}
            for idx, tag in pairs(tags) do
                local t = tostring(tag):lower()
                local val = tonumber(bases[idx]) or 0
                parts[#parts + 1] = string.format("%s+%s", t, tostring(val))
                if goal == "Luck" then
                    if t:find("luck", 1, true) then
                        score += val
                    end
                elseif goal == "All" then
                    score += val
                else
                    if t:find("atk", 1, true) or t:find("dmg", 1, true) or t:find("crit", 1, true) then
                        score += val
                    end
                end
            end
        end
    end
    return score, table.concat(parts, ", ")
end

function S.bestTitle(apply)
    local GM = getManager("GameMgr")
    local td, md = loadTitleConfigs()
    if not td or not md then
        return nil, 0, "no title config"
    end
    local ownedRaw = base("titleDic")
    local owned = (type(ownedRaw) == "table" and (ownedRaw._array or ownedRaw)) or {}
    local cur = tonumber(base("title"))
    local goal = S.titleGoal or "Damage"
    local best, count, rows = nil, 0, {}
    for id, cfg in pairs(td) do
        if owned[id] == true or owned[tostring(id)] == true then
            count += 1
            local sc, desc = scoreTitle(cfg, md, goal)
            local entry = { id = id, name = tostring(cfg.name or id), score = sc, desc = desc }
            rows[#rows + 1] = entry
            if not best or sc > best.score or (sc == best.score and id > best.id) then
                best = entry
            end
        end
    end
    table.sort(rows, function(a, b)
        return a.score > b.score
    end)
    if not best then
        S.titleStat.last = "no owned titles"
        return nil, count, S.titleStat.last, rows
    end
    if apply and GM and cur ~= best.id then
        local ok = pcall(function()
            GM:ChangeTitle(best.id)
        end)
        S.titleStat.last = ok and string.format("equipped %s (%s)", best.name, best.desc) or "ChangeTitle failed"
        if ok then
            say("title -> " .. best.name .. " (" .. best.desc .. ")", "success")
        end
    else
        S.titleStat.last = string.format("best %s (%s)", best.name, best.desc)
    end
    return best, count, S.titleStat.last, rows
end

function S.repopTask()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then
        return false
    end
    local ok, tl = pcall(function()
        return DM:GetPlayerBaseData("taskList")
    end)
    if not ok or type(tl) ~= "table" then
        return false
    end
    local arr = tl._array or tl
    local guid, id
    for _, v in pairs(arr) do
        if type(v) == "table" and v.track then
            guid, id = v.guid, v.id
            break
        end
    end
    if not guid then
        for _, v in pairs(arr) do
            if type(v) == "table" and v.guid then
                guid, id = v.guid, v.id
                break
            end
        end
    end
    if not guid then
        return false
    end
    local okStart = pcall(function()
        GM:StartWorldTask(guid)
    end)
    if okStart then
        S.taskStat.repops += 1
        S.taskStat.last = tostring(id)
    end
    return okStart
end

local function pickTarget()
    local folder = workspace:FindFirstChild("Entity")
    if not folder then
        return nil
    end
    local pp = playerPos()
    local minQ = minQualityMap[S.minQuality] or 0
    local now = os.clock()
    for mob, exp in pairs(Farm.blacklist) do
        if now >= exp or not mob.Parent then
            Farm.blacklist[mob] = nil
        end
    end
    local best, bestScore = nil, nil

    for _, m in ipairs(folder:GetChildren()) do
        local t = buildTarget(m)
        if t and t.quality >= minQ then
            local bl = Farm.blacklist[m]
            if not (bl and now < bl) then
                local score
                if S.targetMode == "Lowest HP" then
                    score = t.hum.Health
                elseif S.targetMode == "Highest HP" then
                    score = -t.hum.MaxHealth
                elseif S.targetMode == "Boss" then
                    score = -(t.quality * 1e6 + t.hum.MaxHealth)
                else
                    score = pp and (t.part.Position - pp).Magnitude or 0
                end
                if bestScore == nil or score < bestScore then
                    bestScore, best = score, t
                end
            end
        end
    end
    return best
end

local function targetValid(t)
    if not t then
        return false
    end
    if not t.model or not t.model.Parent then
        return false
    end
    if not t.hum or t.hum.Health <= 0 then
        return false
    end
    if not t.part or not t.part.Parent then
        t.part = t.model.PrimaryPart or t.hum.RootPart or t.model:FindFirstChildWhichIsA("BasePart", true)
    end
    return t.part ~= nil
end

local function farmTick()
    if not S.farmOn or S.gen ~= myGen then
        return
    end

    local me = getCP()
    if not me or me.isDie then
        Farm.target = nil
        return
    end

    local p = getLP()
    local char = p and p.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        Farm.target = nil
        return
    end

    if S.safeHp > 0 then
        local pct = hum.Health / math.max(1, hum.MaxHealth) * 100
        if pct < S.safeHp then
            S.panic = true
            return
        end
        S.panic = false
    end

    local t = Farm.target
    if not targetValid(t) then
        t = pickTarget()
        Farm.target = t
        Farm.lastHp = nil
        Farm.lastChange = os.clock()
    end
    if not t then
        return
    end

    local hp = t.hum.Health
    local now = os.clock()
    if Farm.lastHp ~= hp then
        Farm.lastHp = hp
        Farm.lastChange = now
    elseif now - Farm.lastChange > (S.immuneMs / 1000) then
        Farm.blacklist[t.model] = now + 6
        Farm.target = nil
        return
    end

    if now < Farm.nextFire then
        return
    end
    Farm.nextFire = now + math.max(0, S.burstEvery) / 1000

    local slot = me.skillList and me.skillList[101]
    local sk = slot and slot.skill
    if not sk then
        return
    end

    local cf = t.part.CFrame * CFrame.new(0, 0, -3)
    local casts = math.max(1, math.floor(S.castsPerTick))
    pcall(function()
        for _ = 1, casts do
            sk:Fire("Enter", cf, 1)
        end
    end)

    if not Farm.lastGoodWorld or os.clock() - (Farm.goodAt or 0) > 30 then
        Farm.goodAt = os.clock()
        local w = tonumber(base("world"))
        if w and w ~= 1000 then
            Farm.lastGoodWorld = w
            Boot.lastGoodMap = w
        end
    end

    if S.extraSkills and me.skillList then
        for _, id in ipairs({ 1002, 1007, 1009 }) do
            local other = me.skillList[id]
            if other and other.skill then
                pcall(function()
                    other.skill:Fire("Enter", cf, 1)
                end)
            end
        end
    end
end

local function decayMeter()
    local m = S.meter
    local now = os.clock()
    while #Meter.window > 0 and now - Meter.window[1].t > 3 do
        table.remove(Meter.window, 1)
    end
    if now - Meter.lastHit > 1.5 then
        m.dps = 0
    end
end

local rewardKinds = { "DailyReward", "TimeReward", "SkinReward", "PassReward" }

function S.claimReward(kind)
    local GM = getManager("GameMgr")
    if not GM then
        return false, "no GameMgr"
    end
    local ok, err = pcall(function()
        GM:GetReward(kind)
    end)
    return ok, ok and kind or tostring(err)
end

function S.claimAll()
    local sent, failed = {}, {}
    for _, k in ipairs(rewardKinds) do
        local ok = S.claimReward(k)
        if ok then
            sent[#sent + 1] = k
        else
            failed[#failed + 1] = k
        end
    end
    return #sent, table.concat(sent, ","), table.concat(failed, ",")
end

function S.redeemCode(code)
    local GM = getManager("GameMgr")
    if not GM then
        return false, "no GameMgr"
    end
    local s = tostring(code or ""):match("^%s*(.-)%s*$")
    if s == "" then
        return false, "empty code"
    end
    local ok, err = pcall(function()
        GM:SendCode(s)
    end)
    return ok, ok and ("sent code: " .. s) or tostring(err)
end

function S.raidAction(kind)
    local GM = getManager("GameMgr")
    if not GM then
        return false, "no GameMgr"
    end
    local fn = GM[kind]
    if type(fn) ~= "function" then
        return false, "missing " .. tostring(kind)
    end
    local ok, err = pcall(function()
        fn(GM)
    end)
    return ok, ok and kind or tostring(err)
end

function S.startNextTask()
    local GM, NM = getManager("GameMgr"), getManager("NetMgr")
    if not GM or not NM then
        return false, "no manager"
    end

    local ok, list = pcall(function()
        return NM:InvokeServer("GetWorldTask")
    end)
    if not ok or type(list) ~= "table" then
        return false, "GetWorldTask failed"
    end

    local ids = {}
    for k in pairs(list) do
        ids[#ids + 1] = k
    end
    table.sort(ids)

    local active = {}
    local tl = base("taskList")
    if type(tl) == "table" then
        local arr = tl._array or tl
        if type(arr) == "table" then
            for _, v in ipairs(arr) do
                if type(v) == "table" and v.guid then
                    active[v.guid] = true
                end
            end
        end
    end

    for _, id in ipairs(ids) do
        if not active[id] then
            pcall(function()
                GM:StartWorldTask(id)
            end)
            pcall(function()
                GM:TrackTask(id)
            end)
            return true, tostring(id)
        end
    end
    return false, "no new task"
end

function S.mailKeys()
    local m = base("mail")
    local out = {}
    if type(m) ~= "table" then
        return out
    end
    for k, v in pairs(m) do
        if type(v) == "table" and type(k) == "number" then
            out[#out + 1] = k
        end
    end
    table.sort(out)
    return out
end

function S.claimMail()
    local GM = getManager("GameMgr")
    if not GM then
        return 0, 0, 0, "no GameMgr"
    end
    S.mail = S.mail or { claimed = 0, last = "-" }
    local keys = S.mailKeys()
    if #keys == 0 then
        S.mail.last = "no mail"
        return 0, 0, 0, "no mail"
    end
    local b0 = base("bag")
    local before = (type(b0) == "table" and b0.count) or 0
    local sent = 0
    for _, k in ipairs(keys) do
        if pcall(function()
            GM:GetMail(k)
        end) then
            sent += 1
        end
        task.wait(0.12)
    end
    task.wait(1.2)
    local b1 = base("bag")
    local after = (type(b1) == "table" and b1.count) or before
    local left = #S.mailKeys()
    local closed = #keys - left
    S.mail.claimed += closed
    S.mail.last = string.format("sent %d  mail %d -> %d  bag %d -> %d", sent, #keys, left, before, after)
    return sent, closed, after - before, S.mail.last
end

function S.useItemsOnce()
    local GM = getManager("GameMgr")
    if not GM then
        return 0
    end
    S.use = S.use or { total = 0, last = "-" }
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return 0
    end
    local cap = math.max(1, tonumber(S.useMaxPerTick) or 5)
    local used = 0
    for i = b.count, 1, -1 do
        if used >= cap then
            break
        end
        local it = b[i]
        if type(it) == "table" and it.id then
            local cfg = itemConfig(it.id)
            local t = cfg and tostring(cfg.type) or ""
            local want = (t == "Chest" and S.useChest) or (t == "Potion" and S.usePotion)
            if want and cfg.use == true then
                if pcall(function()
                    GM:UseItem(i, 1)
                end) then
                    used += 1
                    task.wait(0.35)
                end
            end
        end
    end
    if used > 0 then
        S.use.total += used
        S.use.last = string.format("used %d  bag %s", used, tostring((base("bag") or {}).count))
    end
    return used
end

local configList = {
    "WorldData",
    "EntityData",
    "ItemData",
    "SkillData",
    "ShopData",
    "WorldDropPool",
    "TalentData",
    "WeaponData",
    "EquipData",
    "BuffData",
    "TaskData",
    "CharacterData",
    "LevelData",
}

local function countConfig(name)
    local obj = Scripts:FindFirstChild("Object")
    local cfg = obj and obj:FindFirstChild("Config")
    local node = cfg and cfg:FindFirstChild(name)
    if not node then
        return nil
    end
    local mod = reqModule(node)
    if type(mod) ~= "table" then
        return nil
    end
    local n = 0
    for _ in pairs(mod) do
        n += 1
    end
    return n
end

local function taskIds()
    local tl = base("taskList")
    if type(tl) ~= "table" then
        return "no taskList"
    end
    local ids, arr = {}, tl._array or tl
    if type(arr) == "table" then
        for _, v in ipairs(arr) do
            if type(v) == "table" then
                ids[#ids + 1] = tostring(v.guid or v.id or "?")
            end
        end
    end
    if #ids > 0 then
        return table.concat(ids, ", ")
    end
    return "count=" .. tostring(tl.count)
end

local EventMgr = getManager("EventMgr")
local NetMgr = getManager("NetMgr")
local GameMgr = getManager("GameMgr")

S.autoPickup = S.autoPickup ~= false
S.pickMinQuality = S.pickMinQuality or "Common +"
S.pickStones = S.pickStones ~= false
S.autoFlee = S.autoFlee == true
S.fleeHp = tonumber(S.fleeHp) or 35
S.fleeRecover = tonumber(S.fleeRecover) or 55
S.fleeUntil = tonumber(S.fleeUntil) or 0
S.autoQuest = S.autoQuest == true
S.maxActiveTasks = tonumber(S.maxActiveTasks) or 1
S.autoSell = false
S.sellMaxQuality = S.sellMaxQuality or "Common"
S.sellSkipType = S.sellSkipType or "Weapon"
S.sellMode = S.sellMode or "Sell"
S.sellKeepStones = S.sellKeepStones ~= false

S.autoEquip = S.autoEquip ~= false
S.equipMinGain = tonumber(S.equipMinGain) or 0

if not S.manualV2 then
    S.equipManualGain = -1
    S.manualV2 = true
end
S.equipManualGain = tonumber(S.equipManualGain) or -1
S.respectManual = S.respectManual ~= false
S.equipSlots = S.equipSlots or "All"
S.equipBasis = S.equipBasis or "Combat stats"

S.reinforce = false
S.reinforceCap = tonumber(S.reinforceCap) or 0
S.reinforcePerTick = tonumber(S.reinforcePerTick) or 3
S.reinforceSlots = S.reinforceSlots or "All"
S.forge = S.forge or { total = 0, gain = 0, last = "-" }

S.discard = false
S.discardReserve = tonumber(S.discardReserve) or 3
S.discardStat = S.discardStat or { total = 0, last = "-" }

S.furnace = false
S.furnaceRecipe = tonumber(S.furnaceRecipe) or 0
S.furnacePerTick = tonumber(S.furnacePerTick) or 1
S.furnaceCoinFloor = tonumber(S.furnaceCoinFloor) or 0
S.furnaceStonesOnly = S.furnaceStonesOnly ~= false
S.furnaceSurplus = tonumber(S.furnaceSurplus) or 10
S.furnaceStat = S.furnaceStat or { attempts = 0, wins = 0, coin = 0, last = "-" }

S.loot = S.loot or {}
S.loot.picked = tonumber(S.loot.picked) or 0
S.loot.skipped = tonumber(S.loot.skipped) or 0
S.loot.stones = tonumber(S.loot.stones) or 0
S.loot.last = S.loot.last or "-"

S.sell = S.sell or {}
S.sell.sold = tonumber(S.sell.sold) or 0
S.sell.last = S.sell.last or "-"
S.sell.coin = tonumber(S.sell.coin) or 0
if S.sellVersion ~= 3 then
    S.sell.sold = 0
    S.sell.coin = 0
    S.sellVersion = 3
end

S.gear = S.gear or {}
S.gear.equipped = tonumber(S.gear.equipped) or 0
S.gear.last = S.gear.last or "-"
S.gear.best = S.gear.best or {}
S.gear.hold = S.gear.hold or {}

local qRank = { common = 1, elite = 2, epic = 3, legend = 4, myth = 5, devil = 6 }
local pickItems = { "All", "Common +", "Elite +", "Epic +", "Legend +", "Myth +" }
local pickMin = { ["All"] = 0, ["Common +"] = 1, ["Elite +"] = 2, ["Epic +"] = 3, ["Legend +"] = 4, ["Myth +"] = 5 }
local sellMax = { ["Common"] = 1, ["Elite"] = 2, ["Epic"] = 3, ["Legend"] = 4, ["Myth"] = 5 }

local function qrank(q)
    return qRank[tostring(q)] or 1
end

local function writeSleepFile()
    if type(writefile) ~= "function" then
        return false
    end
    local lines = {
        "return {",
        string.format("  enabled = %s,", S.sleepMode and "true" or "false"),
        string.format("  mapId = %d,", tonumber(S.mapId) or 1001),
    }
    local p = S.safePos
    if type(p) == "table" and p.x and p.y and p.z then
        lines[#lines + 1] = string.format("  safeX = %.3f,", p.x)
        lines[#lines + 1] = string.format("  safeY = %.3f,", p.y)
        lines[#lines + 1] = string.format("  safeZ = %.3f,", p.z)
        if p.world then
            lines[#lines + 1] = string.format("  safeWorld = %d,", tonumber(p.world) or 0)
        end
    end
    lines[#lines + 1] = "}"
    return pcall(writefile, sleepFile, table.concat(lines, "\n"))
end

local function applySleepPreset()
    S.farmOn = true
    S.autoMap = true

    if (tonumber(S.mapId) or 1001) < 1002 then
        S.mapId = 1002
    end
    S.autoPickup = true
    S.pickStones = true
    S.autoEquip = true
    S.autoMail = true
    S.autoQuest = true
    S.autoFlee = true
    S.autoSell = true

    S.sellMode = "Upgrade Only"
    S.sellMaxQuality = "Common"
    S.sellSkipType = "None"
    S.sellKeepStones = true
    S.safeHp = 40
    S.fleeHp = 40
    S.fleeRecover = 60
    S.reinforce = false
    S.furnace = false
    S.discard = false
    S.autoUse = false

    S.autoAttr = true
    S.autoTalent = true
    S.autoTaskRepop = true
end

local function restoreSafeSpot()
    if type(sleepSaved) ~= "table" then
        return
    end
    local sx = tonumber(sleepSaved.safeX)
    local sy = tonumber(sleepSaved.safeY)
    local sz = tonumber(sleepSaved.safeZ)
    local sw = tonumber(sleepSaved.safeWorld)

    local cur = tonumber(S.mapId)
    if sx and sy and sz and (sw == nil or cur == nil or sw == cur) then
        S.safePos = { x = sx, y = sy, z = sz, world = sw or cur }
    end
end

function S.setSleepMode(on)
    S.sleepMode = on and true or false
    if S.sleepMode then
        applySleepPreset()
        restoreSafeSpot()
    else
        S.autoSell = false
        S.autoQuest = false
        S.autoFlee = false
        S.safeHp = 30
    end
    writeSleepFile()
    pcall(function()
        if S.refreshSleep then
            S.refreshSleep()
        end
    end)
    return S.sleepMode
end

S.saveSleepProfile = function()
    return writeSleepFile()
end

if S.sleepMode then
    applySleepPreset()
    restoreSafeSpot()
end

local function priceOf(cfg)
    if type(cfg) ~= "table" then
        return 0
    end
    return tonumber(cfg.price) or 0
end

local function isStone(cfg, name)
    if type(cfg) == "table" then
        if tostring(cfg.script) == "Metal" then
            return true
        end
        local n = tostring(cfg.name or "")
        if n:lower():find("stone", 1, true) then
            return true
        end
    end
    if name and tostring(name):lower():find("stone", 1, true) then
        return true
    end
    return false
end

local function playerHum()
    local p = getLP()
    local c = p and p.Character
    if not c then
        return nil, nil
    end
    return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end

if S.dropConn then
    pcall(function()
        S.dropConn:Disconnect()
    end)
end
if EventMgr then
    S.dropConn = EventMgr:AddEvent("DropItem", function(drop)
        if S.gen ~= myGen or not S.autoPickup then
            return
        end
        local it = (type(drop) == "table" and drop.item) or nil
        local cfg = (type(drop) == "table" and drop.data) or nil
        local q = (type(it) == "table" and it.quality) or (type(cfg) == "table" and cfg.quality) or "common"
        local name = (type(cfg) == "table" and cfg.name) or tostring(q)
        local stone = S.pickStones and isStone(cfg, name)
        if not stone and qrank(q) < (pickMin[S.pickMinQuality] or 0) then
            S.loot.skipped += 1
            S.loot.last = "skip " .. tostring(name) .. " (" .. tostring(q) .. ")"
            return
        end
        local ok = pcall(function()
            drop:PickUp()
        end)
        if ok then
            S.loot.picked += 1
            if stone then
                S.loot.stones += 1
            end
            S.loot.last = tostring(name) .. " (" .. tostring(q) .. ")"
        else
            S.loot.last = "fail " .. tostring(name)
        end
    end)
end

if S.taskConn then
    pcall(function()
        S.taskConn:Disconnect()
    end)
end
if EventMgr then
    S.taskConn = EventMgr:AddEvent("TaskFinish", function(guid)
        if S.gen ~= myGen or guid == nil then
            return
        end
        if GameMgr then
            pcall(function()
                GameMgr:ReciveTaskReward(guid)
            end)
            S.quest.state = "claimed " .. tostring(guid)
        end
    end)
end

local function taskInfoMap()
    if not GameMgr then
        return nil
    end
    local ok, m = pcall(function()
        return GameMgr:GetTaskInfo()
    end)
    if ok and type(m) == "table" then
        return m
    end
    return nil
end

local function claimFinished()
    local m = taskInfoMap()
    if not m then
        return 0
    end
    local n = 0
    for guid, info in pairs(m) do
        local done = false
        pcall(function()
            done = info:IsFinish() == true
        end)
        if done and info and not info.claim then
            pcall(function()
                GameMgr:ReciveTaskReward(guid)
            end)
            n += 1
        end
    end
    return n
end

local function startNext()
    if not GameMgr or not NetMgr then
        return nil
    end
    local ok, list = pcall(function()
        return NetMgr:InvokeServer("GetWorldTask")
    end)
    if not ok or type(list) ~= "table" then
        return nil
    end
    local active = taskInfoMap() or {}
    local guids = {}
    for guid in pairs(list) do
        guids[#guids + 1] = guid
    end
    table.sort(guids)
    for _, guid in ipairs(guids) do
        if active[guid] == nil then
            local ok1 = pcall(function()
                GameMgr:StartWorldTask(guid)
            end)
            pcall(function()
                GameMgr:TrackTask(guid)
            end)
            if ok1 then
                return guid
            end
        end
    end
    return nil
end

S.questChain = function()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then
        return nil
    end
    local ok, tl = pcall(function()
        return DM:GetPlayerBaseData("taskList")
    end)
    if not ok or type(tl) ~= "table" then
        return nil
    end
    local arr = tl._array or tl
    local guid, id, done, claimed
    for _, v in pairs(arr) do
        if type(v) == "table" and v.track then
            guid, id, done, claimed = v.guid, v.id, v.isFinish, v.claim
            break
        end
    end
    if not guid then
        return nil
    end

    if S.questGuid ~= guid then
        S.questGuid = guid
        S.questReturnAt = nil
        S.questReturnMap = nil
        S.questReturned = nil
        S.questTalked = {}
        S.questMapTried = {}
    end
    if done then
        if not claimed then
            pcall(function()
                GM:ReciveTaskReward(guid)
            end)
        end
        return "claim"
    end
    local cfg = configAsync("TaskData", id)
    if type(cfg) ~= "table" then
        return nil
    end
    local ttype = tonumber(cfg.taskType)
    S.questType = ttype
    S.questId = id

    local prog = cfg.progress
    local entries = (type(prog) == "table" and (prog._array or prog)) or {}

    if ttype == 1002 then
        S.questTalked = S.questTalked or {}
        local mark = S.questTalked[guid]
        local now = os.clock()

        if mark and now - mark < 45 then
            return "talk-wait"
        end
        S.questTalked[guid] = now
        local n = (type(prog) == "table" and tonumber(prog.count)) or #entries
        for i = 1, math.max(1, n) do
            pcall(function()
                GM:AddTaskValue(guid, 1, i)
            end)
            task.wait(0.3)
        end
        say("quest " .. tostring(id) .. ": talked (auto)", "success")
        return "talk"
    end

    if ttype == 1003 then
        local entry = entries[1]
        local target = type(entry) == "table" and tonumber(entry[1]) or nil
        if not target then
            return nil
        end
        S.questMapTried = S.questMapTried or {}
        if tonumber(base("world")) == target then
            if S.questReturned == guid then
                return "map-here"
            end
            if not S.questReturnAt then
                S.questReturnAt = os.clock() + 25
                S.questReturnMap = S.questMapTried[guid] or 1005
            end
            if os.clock() > S.questReturnAt then
                local back = tonumber(S.questReturnMap) or 1005
                S.questReturnAt = nil
                S.questReturnMap = nil
                S.questReturned = guid
                if tonumber(base("world")) ~= back then
                    S.requestMap(back)
                    say("quest map done — back to " .. tostring(back), "info")
                    return "map-return"
                end
            end
            return "map-here"
        end
        if S.questMapTried[guid] then
            return "map-wait"
        end
        S.questMapTried[guid] = tonumber(S.mapId) or 1005
        S.autoMap = true
        S.requestMap(target)
        say(string.format("quest %s: entering map %d", tostring(id), target), "info")
        return "map"
    end

    return "kill"
end

local function autoFleeTick()
    if not S.autoFlee then
        return
    end
    local hum, hrp = playerHum()
    if not hum or not hrp or hum.Health <= 0 then
        return
    end

    local world = tonumber(base("world"))
    if S.safePos and S.safePos.world and world and S.safePos.world ~= world then
        S.safePos = nil
    end
    if S.sleepMode and not S.safePos then
        local p = hrp.Position
        S.safePos = { x = p.X, y = p.Y, z = p.Z, world = world }
        if S.saveSleepProfile then
            pcall(S.saveSleepProfile)
        end
    end
    local pct = hum.Health / math.max(1, hum.MaxHealth) * 100
    local now = os.clock()
    if pct < S.fleeHp then
        S.fleeUntil = now + 1.5
    end
    if now < (S.fleeUntil or 0) and S.safePos then
        local p = S.safePos
        pcall(function()
            hrp.CFrame = CFrame.new(Vector3.new(p.x, p.y, p.z))
        end)
    elseif pct > S.fleeRecover then
        S.fleeUntil = 0
    end
end

S.autoFleeTick = autoFleeTick

local function bagUidSet()
    local set = {}
    local b = base("bag")
    if type(b) == "table" and b.count then
        for i = 1, b.count do
            local it = b[i]
            if type(it) == "table" and it.uid then
                set[it.uid] = true
            end
        end
    end
    return set, b
end

local gearWorth
local equipSlots = { "main", "helmet", "cuirass", "glove", "boots", "accessory1" }
local slotOfType = {
    Weapon = "main",
    Helmet = "helmet",
    Cuirass = "cuirass",
    Glove = "glove",
    Boots = "boots",
    Accessory = "accessory1",
}

local function equippedSlots()
    local eq = base("equipData")
    local m = {}
    if type(eq) == "table" and type(eq._array) == "table" then
        for slot, it in pairs(eq._array) do
            if type(it) == "table" then
                m[tostring(slot)] = it
            end
        end
    end
    return m
end

local function equippedUidSet()
    local eqUid = {}
    for _, it in pairs(equippedSlots()) do
        if it.uid then
            eqUid[it.uid] = true
        end
    end
    return eqUid
end

local function sellJunkOnce()
    if not GameMgr then
        return 0, 0, 0, 0
    end
    local b0 = base("bag")
    if type(b0) ~= "table" or not b0.count then
        return 0, 0, 0, 0
    end
    local maxRank = sellMax[S.sellMaxQuality] or 1
    local skip = (S.sellSkipType ~= "None") and S.sellSkipType or nil
    local eqUid = equippedUidSet()
    local idxs, uids = {}, {}

    local keepWorn = (S.sellMode == "Upgrade Only")
    local wornScore, bestBag = {}, {}
    if keepWorn and type(gearWorth) == "function" then
        for slot, it in pairs(equippedSlots()) do
            wornScore[slot] = gearWorth(it)
        end
        for i = 1, b0.count do
            local it = b0[i]
            if type(it) == "table" and it.uid and it.id and not eqUid[it.uid] then
                local cfg = itemConfig(it.id)
                local slot = cfg and slotOfType[tostring(cfg.type)]
                if slot then
                    local w = gearWorth(it)
                    local cur = bestBag[slot]
                    if not cur or w > cur.w then
                        bestBag[slot] = { i = i, uid = it.uid, w = w }
                    end
                end
            end
        end
    end
    local keepUid = {}
    if keepWorn then
        for slot, entry in pairs(bestBag) do
            if entry.w > (wornScore[slot] or 0) * 1.001 then
                keepUid[entry.uid] = true
            end
        end
    end
    for i = b0.count, 1, -1 do
        local it = b0[i]
        if type(it) == "table" and it.uid and it.id and not eqUid[it.uid] then
            local cfg = itemConfig(it.id)
            if cfg then
                local q = it.quality or cfg.quality or "common"
                local itemType = tostring(cfg.type or "")
                local sellable = cfg.sell ~= false
                local skipIt = skip and itemType:find(skip, 1, true) ~= nil
                local keepStone = S.sellKeepStones and isStone(cfg, cfg.name)
                local keepUse = cfg.use == true or itemType == "Chest"
                local passQuality = qrank(q) <= maxRank
                local passMode = passQuality and not (keepWorn and keepUid[it.uid])
                if sellable and not skipIt and not keepStone and not keepUse and passMode then
                    idxs[#idxs + 1] = i
                    uids[#uids + 1] = it.uid
                end
            end
        end
    end
    if #idxs == 0 then
        S.sell.last = "nothing to sell"
        return 0, b0.count, 0, 0
    end
    local c0 = tonumber(base("coin")) or 0
    local ok = pcall(function()
        GameMgr:SellAllItem(idxs)
    end)
    task.wait(0.6)
    local set1, b1 = bagUidSet()
    local removed = 0
    for _, uid in ipairs(uids) do
        if not set1[uid] then
            removed += 1
        end
    end
    local c1 = tonumber(base("coin")) or 0
    local gain = math.max(0, c1 - c0)
    S.sell.sold += removed
    S.sell.coin += gain
    S.sell.last = string.format(
        "%s %d/%d  +%s coin  bag %d",
        ok and "sold" or "send failed",
        removed,
        #idxs,
        fmt(gain),
        (b1 and b1.count) or -1
    )
    return removed, (b1 and b1.count) or -1, #idxs, gain
end

local equipScoreFn
local function gameScore(it)
    if type(it) ~= "table" or not it.id then
        return 0
    end
    if equipScoreFn == nil then
        local ok, fn = pcall(function()
            local obj = Scripts:FindFirstChild("Object")
            local util = obj and obj:FindFirstChild("Utility")
            local tool = util and util:FindFirstChild("Tool")
            local node = tool and tool:FindFirstChild("GetEquipmentSorce")
            return node and require(node)
        end)
        equipScoreFn = (ok and type(fn) == "function") and fn or false
    end
    if equipScoreFn then
        local ok, v = pcall(equipScoreFn, it)
        if ok and type(v) == "number" then
            return v
        end
    end
    local cfg = itemConfig(it.id)
    if not cfg then
        return 0
    end
    local qm = 1 + (qrank(it.quality or cfg.quality) - 1) * 0.25
    return (tonumber(cfg.price) or 0) * (tonumber(it.level) or 1) * 0.1 * (1 + (tonumber(it.reinforce) or 0) / 100) * qm
end

local function statScore(it, cfg)
    cfg = cfg or itemConfig(it and it.id)
    if not cfg then
        return 0
    end
    local rf = 1 + (tonumber(it.reinforce) or 0) / 100

    local qm = 1 + (qrank(it.quality or cfg.quality) - 1) * 0.35
    if tostring(cfg.type) == "Weapon" then
        local atk = tonumber(cfg.atk) or 0
        local rof = tonumber(cfg.rof) or 1
        local crit = tonumber(cfg.critical) or 0
        local rng = tonumber(cfg.range) or 6

        return atk * rof * (1 + crit) * rf * qm * (1 + math.min(rng, 40) / 400)
    end
    local sum = 0
    local attr = cfg.attribute
    if type(attr) == "table" and type(attr._array) == "table" then
        for _, v in pairs(attr._array) do
            sum += tonumber(v) or 0
        end
    end
    if sum == 0 then
        sum = priceOf(cfg) * 0.1
    end
    return sum * rf * qm
end

local function equipScore(it)
    if S.equipBasis == "Game value" then
        return gameScore(it)
    end
    return statScore(it, itemConfig(it and it.id)) * 10
end

gearWorth = function(it)
    if type(it) ~= "table" or not it.id then
        return 0
    end
    local ok, v = pcall(equipScore, it)
    if ok and type(v) == "number" then
        return v
    end
    return 0
end

local function bagIndexByUid(uid)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return nil
    end
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.uid == uid then
            return i
        end
    end
    return nil
end

local function statLine(it, cfg)
    if not cfg then
        return "-"
    end
    local bits = { tostring(cfg.name) .. " [" .. tostring(cfg.quality) .. "]" }
    if tostring(cfg.type) == "Weapon" then
        bits[#bits + 1] = string.format(
            "atk %s  rof %s  crit %s  rng %s",
            tostring(cfg.atk),
            tostring(cfg.rof),
            tostring(cfg.critical),
            tostring(cfg.range)
        )
    elseif type(cfg.attribute) == "table" and cfg.attribute._array then
        local a = {}
        for k, v in pairs(cfg.attribute._array) do
            a[#a + 1] = tostring(k) .. " " .. tostring(v)
        end
        if #a > 0 then
            bits[#bits + 1] = table.concat(a, "  ")
        end
    end
    bits[#bits + 1] =
        string.format("lv %s  rf %s%%  score %.0f", tostring(it.level), tostring(it.reinforce or 0), equipScore(it))
    local desc = tostring(cfg.introduce or ""):gsub("<[^>]->", "")
    if desc ~= "" then
        bits[#bits + 1] = desc
    end
    return table.concat(bits, "  |  ")
end

local function equipByUid(slot, uid, tries)
    if not GameMgr or not uid then
        return false, "no uid"
    end
    tries = tries or 3
    for attempt = 1, tries do
        local idx = bagIndexByUid(uid)
        if not idx then
            return false, "not in bag"
        end
        pcall(function()
            GameMgr:EquipEquipment(idx)
        end)
        task.wait(0.12)
        local now = equippedSlots()[slot]
        if now and tostring(now.uid) == tostring(uid) then
            return true, "ok"
        end
        if attempt < tries then
            task.wait(0.15)
        end
    end
    return false, "bag shifted"
end

local function equipBestOnce(apply)
    if not GameMgr then
        return 0, "no GameMgr", {}
    end
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return 0, "empty bag", {}
    end
    local eq = equippedSlots()
    local eqUid = {}
    for _, it in pairs(eq) do
        if it.uid then
            eqUid[it.uid] = true
        end
    end

    S.gear.hold = S.gear.hold or {}
    S.gear.ours = S.gear.ours or {}
    if next(S.gear.ours) == nil then
        for slot, it in pairs(eq) do
            if it and it.uid then
                S.gear.ours[slot] = it.uid
            end
        end
    end
    if S.respectManual then
        for slot, it in pairs(eq) do
            local uid = it and it.uid
            if uid then
                if S.gear.ours[slot] ~= uid then
                    S.gear.hold[slot] = uid
                else
                    S.gear.hold[slot] = nil
                end
            end
        end
    else
        S.gear.hold = {}
    end

    local best = {}
    local maxGearLv = playerLevel() + 5
    for i = 1, b.count do
        local it = b[i]
        if
            type(it) == "table"
            and it.uid
            and it.id
            and not eqUid[it.uid]
            and (tonumber(it.level) or 0) <= maxGearLv
        then
            local cfg = itemConfig(it.id)
            local slot = cfg and slotOfType[tostring(cfg.type)]
            if slot then
                local sc = equipScore(it)
                local cur = best[slot]
                if not cur or sc > cur.score then
                    best[slot] = {
                        score = sc,
                        uid = it.uid,
                        id = it.id,
                        name = tostring(cfg.name),
                        q = tostring(it.quality or cfg.quality),
                        cfg = cfg,
                        item = it,
                    }
                end
            end
        end
    end

    S.gear.best = best
    local minMul = 1 + (tonumber(S.equipMinGain) or 0) / 100
    local mgWeapon = tonumber(S.equipManualGain) or -1
    local manualMul = (mgWeapon < 0) and math.huge or (1 + mgWeapon / 100)
    local changed, lines, preview = 0, {}, {}
    for _, slot in ipairs(equipSlots) do
        local cand = best[slot]
        if cand then
            local cur = eq[slot]
            local curScore = cur and equipScore(cur) or 0
            local mul = (S.respectManual and S.gear.hold[slot] and cur and cur.uid == S.gear.hold[slot])
                    and math.max(minMul, manualMul)
                or minMul
            preview[slot] = {
                best = cand,
                cur = cur,
                curScore = curScore,
                better = cand.score > curScore * mul,
            }
            if cand.score > curScore * mul then
                if apply then
                    local ok, why = equipByUid(slot, cand.uid)
                    if ok then
                        changed += 1
                        lines[#lines + 1] =
                            string.format("%s -> %s (%.0f > %.0f)", slot, cand.name, cand.score, curScore)
                        eq[slot] = cand.item
                        S.gear.ours[slot] = cand.uid
                        S.gear.hold[slot] = nil
                    else
                        lines[#lines + 1] = string.format("%s: %s skipped (%s)", slot, cand.name, why)
                    end
                else
                    lines[#lines + 1] = string.format("%s: %s (%.0f -> %.0f)", slot, cand.name, curScore, cand.score)
                end
            end
        end
    end

    if apply then
        S.gear.equipped += changed
        S.gear.last = (#lines > 0) and table.concat(lines, "; ") or "already best"
    end
    return changed, table.concat(lines, "; "), preview
end

function S.releaseHolds()
    local eq = equippedSlots()
    S.gear.hold = {}
    S.gear.ours = S.gear.ours or {}
    for slot, it in pairs(eq) do
        if it and it.uid then
            S.gear.ours[slot] = it.uid
        end
    end
    return true
end

local fortStones = { [1001] = 1, [1002] = 2, [1003] = 3 }

local function equippedUidOf(slot)
    local eq = equippedSlots()
    local it = eq[slot]
    return it and it.uid or nil, it
end

local function findBagByUid(uid)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return nil
    end
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.uid == uid then
            return i, it
        end
    end
end

local function findFortStone()
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return nil
    end
    local bestIdx, bestPri, bestIt
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.id then
            local pri = fortStones[tonumber(it.id)]
            if pri and (not bestPri or pri < bestPri) then
                bestIdx, bestPri, bestIt = i, pri, it
            end
        end
    end
    return bestIdx, bestIt, bestPri
end

local function reinforceLevel(slot)
    local _, it = equippedUidOf(slot)
    return tonumber(it and it.reinforce) or 0
end

local function reinforceSlot(slot)
    if not GameMgr then
        return false, 0, "no GameMgr"
    end
    local uid, cur = equippedUidOf(slot)
    if not uid then
        return false, 0, "nothing equipped"
    end
    local before = tonumber(cur.reinforce) or 0
    local cap = tonumber(S.reinforceCap) or 0
    if cap > 0 and before >= cap then
        return false, before, "at cap"
    end

    local si, sit = findFortStone()
    if not si then
        return false, before, "no fort stone"
    end

    local okUn = pcall(function()
        GameMgr:UnEquipEquipment(slot)
    end)
    if not okUn then
        return false, before, "unequip failed"
    end
    task.wait(0.35)

    local gi = findBagByUid(uid)
    if not gi then
        task.wait(0.35)
        gi = findBagByUid(uid)
    end
    local after = before
    if not gi then
        return false, before, "lost item after unequip"
    end

    si = findFortStone()
    if si then
        pcall(function()
            GameMgr:ReinforceEquipment(gi, si)
        end)
        task.wait(0.35)
        local _, bIt = findBagByUid(uid)
        after = bIt and (tonumber(bIt.reinforce) or before) or before
    end

    local gi2 = findBagByUid(uid)
    if gi2 then
        pcall(function()
            GameMgr:EquipEquipment(gi2)
        end)
    end
    task.wait(0.35)

    return after > before, after, (after > before) and nil or "no gain"
end

function S.reinforceOnce()
    if not GameMgr then
        return 0, "no GameMgr"
    end
    S.forge = S.forge or { total = 0, gain = 0, last = "-" }
    local budget = math.max(1, tonumber(S.reinforcePerTick) or 3)
    local done, lines = 0, {}

    for _, slot in ipairs(equipSlots) do
        if done >= budget then
            break
        end
        if (S.reinforceSlots or "All") == "All" or (S.reinforceSlots or ""):lower():find(slot, 1, true) then
            if equippedUidOf(slot) then
                local ok, lvl, why = reinforceSlot(slot)
                if ok then
                    done += 1
                    lines[#lines + 1] = string.format("%s rf %d", slot, lvl)
                end
            end
        end
    end

    if done > 0 then
        S.forge.total += done
        S.forge.last = table.concat(lines, "; ")
    elseif #lines == 0 then
        S.forge.last = "no stone or nothing to forge"
    end
    return done, S.forge.last
end

function S.discardItem()
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return 0, "empty bag"
    end
    if not GameMgr then
        return 0, "no GameMgr"
    end

    local eqUid = equippedUidSet()
    local n = 0
    local lines = {}

    for i = b.count, 1, -1 do
        local it = b[i]
        if type(it) == "table" and it.uid and it.id then
            local cfg = itemConfig(it.id)
            if cfg then
                local sell = cfg.sell
                local t = tostring(cfg.type or "")
                local name = tostring(cfg.name or "")
                local stone = isStone(cfg, name)
                local useAble = cfg.use == true
                local keep = eqUid[it.uid] or stone or sell ~= false or useAble or t == "Chest"
                if not keep then
                    local ok = pcall(function()
                        GameMgr:DiscardItem(i)
                    end)
                    if ok then
                        n += 1
                        if #lines < 6 then
                            lines[#lines + 1] = name .. "#" .. tostring(it.id)
                        end
                    end
                end
            end
        end
    end

    S.discardStat.total += n
    S.discardStat.last = (n > 0 and table.concat(lines, ", ")) or "nothing to discard"
    return n, S.discardStat.last
end

function S.bagGuard()
    local cap = tonumber(base("bagCapacity")) or 0
    if cap <= 0 then
        return 0, "no cap"
    end
    local b = base("bag")
    local count = (type(b) == "table" and b.count) or 0
    local reserve = tonumber(S.discardReserve) or 3
    if count < cap - reserve then
        return 0, "below cap"
    end
    return S.discardItem()
end

local furnaceCache

function S.furnaceRecipes(force)
    if furnaceCache and not force then
        return furnaceCache
    end
    local NM = getManager("NetMgr")
    if not NM then
        return nil
    end
    local ok, v = pcall(function()
        return NM:InvokeServer("GetConfigData", "FurnaceData")
    end)
    if not ok or type(v) ~= "table" then
        return nil
    end
    local arr = v._array or v
    local list = {}
    for _, e in pairs(arr) do
        if type(e) == "table" and e.id then
            local cost, coin = {}, 0
            local ca = e.cost and e.cost._array
            if type(ca) == "table" then
                for _, r in pairs(ca) do
                    if type(r) == "table" then
                        local kind = tostring(r[1])
                        local id = r[2]
                        local amt = tonumber(r[3]) or 0
                        if kind == "Item" then
                            cost[tostring(id)] = amt
                        elseif tostring(id) == "coin" then
                            coin = coin + amt
                        end
                    end
                end
            end
            local got = {}
            local ga = e.get and e.get._array
            if type(ga) == "table" then
                for _, r in pairs(ga) do
                    if type(r) == "table" then
                        got[#got + 1] = { kind = tostring(r[1]), id = tostring(r[2]), amount = tonumber(r[3]) or 1 }
                    end
                end
            end
            list[#list + 1] = {
                id = tonumber(e.id),
                cost = cost,
                coin = coin,
                get = got,
                p = tonumber(e.probability) or 0,
            }
        end
    end
    table.sort(list, function(a, b)
        return a.id < b.id
    end)
    furnaceCache = list
    return list
end

local function bagCountOfItem(itemId)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then
        return 0
    end
    local n = 0
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and tostring(it.id) == tostring(itemId) then
            n += tonumber(it.amount) or 1
        end
    end
    return n
end

local function isFurnaceStone(id)
    local cfg = itemConfig(tonumber(id))
    if not cfg then
        return false
    end
    if tostring(cfg.type) ~= "Item" then
        return false
    end
    return tostring(cfg.name or ""):lower():find("stone", 1, true) ~= nil
end

local function recipeStoneOnly(r)
    local any = false
    for id in pairs(r.cost) do
        if not isFurnaceStone(id) then
            return false
        end
        any = true
    end
    return any
end
S.recipeStoneOnly = recipeStoneOnly
S.isFurnaceStone = isFurnaceStone

local function surplusOk(r)
    local need = tonumber(S.furnaceSurplus) or 0
    if need <= 0 then
        return true
    end
    for id, amt in pairs(r.cost) do
        if bagCountOfItem(id) < amt + need then
            return false
        end
    end
    return true
end
S.surplusOk = surplusOk

function S.furnaceAffordable(recipe, coinFloor)
    if type(recipe) ~= "table" then
        return false
    end
    for id, amt in pairs(recipe.cost) do
        if bagCountOfItem(id) < amt then
            return false
        end
    end
    if recipe.coin > 0 then
        local coin = tonumber(base("coin")) or 0
        if coin - recipe.coin < (tonumber(coinFloor) or 0) then
            return false
        end
    end
    return true
end

function S.furnaceOnce()
    if not GameMgr then
        return 0, "no GameMgr"
    end
    S.furnaceStat = S.furnaceStat or { attempts = 0, wins = 0, coin = 0, last = "-" }
    local list = S.furnaceRecipes()
    if not list or #list == 0 then
        S.furnaceStat.last = "no furnace data"
        return 0, S.furnaceStat.last
    end
    local want = tonumber(S.furnaceRecipe) or 0
    local floor = tonumber(S.furnaceCoinFloor) or 0
    local budget = math.max(1, tonumber(S.furnacePerTick) or 1)
    local attempts, wins, lines = 0, 0, {}
    local coin0 = tonumber(base("coin")) or 0

    for _, r in ipairs(list) do
        if attempts >= budget then
            break
        end
        local allowed = (want == 0) and (S.furnaceStonesOnly == false or recipeStoneOnly(r))
            or (want ~= 0 and r.id == want)
        local surplusGate = (want ~= 0) or surplusOk(r)
        if allowed and S.furnaceAffordable(r, floor) and surplusGate then
            local before = {}
            for _, g in ipairs(r.get) do
                before[g.id] = bagCountOfItem(g.id)
            end
            local ok = pcall(function()
                GameMgr:FurnaceItem(r.id, 1)
            end)
            if ok then
                attempts += 1
                task.wait(0.5)
                local won = false
                for _, g in ipairs(r.get) do
                    if bagCountOfItem(g.id) > (before[g.id] or 0) then
                        won = true
                    end
                end
                if won then
                    wins += 1
                end
                lines[#lines + 1] = string.format("r%d %s", r.id, won and "ok" or "fail")
            end
        end
    end

    local coin1 = tonumber(base("coin")) or 0
    if attempts > 0 then
        S.furnaceStat.attempts += attempts
        S.furnaceStat.wins += wins
        S.furnaceStat.coin += math.max(0, coin0 - coin1)
        S.furnaceStat.last = string.format("%d merge, %d ok  -%s coin", attempts, wins, fmt(math.max(0, coin0 - coin1)))
    elseif #lines == 0 then
        local reason = "nothing affordable"
        if want == 0 and S.furnaceStonesOnly ~= false then
            local blocked = 0
            for _, r in ipairs(list) do
                if recipeStoneOnly(r) and S.furnaceAffordable(r, floor) then
                    blocked += 1
                end
            end
            if blocked > 0 then
                reason = "stone stock below surplus rule"
            end
        end
        S.furnaceStat.last = reason
    end
    return attempts, S.furnaceStat.last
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
    warn("[nsmw/cursed] ui/lib.luau unavailable (load through loader.luau)")
    return nil
end
G.NSMW_GUI = guiLib

local unloading = false
local ui
local hudToggles = {}

function S.unload(fromUi)
    if unloading then
        return
    end
    unloading = true
    S.gen = (S.gen or 0) + 1
    for _, k in ipairs({ "farmConn", "dropConn", "taskConn", "autoConn" }) do
        if S[k] then
            pcall(function()
                S[k]:Disconnect()
            end)
            S[k] = nil
        end
    end
    if not fromUi and ui and ui.unload then
        pcall(function()
            ui:unload()
        end)
    end
    ui = nil
end

ui = guiLib.new({
    title = "NSMW  ·  Cursed Blade",
    config_path = "nsmw_cursed",
    on_unload = function()
        S.unload(true)
    end,
})

local function buildMiniHud()
    local hud = ui:create_hud({ name = "CursedHUD", width = 254, height = 44, detail_height = 176 })
    local head, detail = hud.head, hud.detail
    local right = Enum.TextXAlignment.Right
    ui:inline_icon(head, "layers", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "Cursed Blade", 35, 12, 100, 15, nil, true)
    hud.state = hud:label(head, "", 135, 12, 75, 13, right, true)
    hud.target = hud:label(detail, "", 14, 10, 116, 14, nil, true)
    hud.health = hud:label(detail, "", 130, 10, 110, 13, right)
    hud.targetBar = hud:meter(detail, 14, 36, 226)
    for i, name in ipairs({ "DPS", "Hits", "HP" }) do
        local x = 14 + (i - 1) * 76
        hud:label(detail, name, x, 48, 74, 12)
        hud[name] = hud:label(detail, "", x, 66, 74, 14, nil, true)
    end
    hud.level = hud:label(detail, "", 14, 96, 142, 13, nil, true)
    hud.points = hud:label(detail, "", 156, 96, 84, 13, right)
    hud.xp = hud:meter(detail, 14, 121, 226)
    hud:label(detail, "Next level", 14, 128, 76, 12)
    hud.remaining = hud:label(detail, "", 90, 128, 150, 13, right, true)
    hud:label(detail, "XP per minute", 14, 148, 120, 12)
    hud.rate = hud:label(detail, "", 134, 148, 106, 13, right, true)
    hud:set_visible(S.hudVisible)
    return hud
end
local hud = buildMiniHud()

local function setHudVisible(v)
    S.hudVisible = v == true
    hud:set_visible(S.hudVisible)
    for _, w in ipairs(hudToggles) do
        pcall(function()
            w:set_value(S.hudVisible, true)
        end)
    end
end

local R = {}

local function currentMapLabel()
    for _, row in ipairs(mapList) do
        if row[1] == S.mapId then
            return string.format("%d  %s", row[1], row[2])
        end
    end
    return mapLabels[1]
end

local function buildFarmTab()
    local tab = ui:create_tab("Farm", "file:target", "MAIN")
    local gMaster = tab:create_group("Master", "left")
    gMaster:create_toggle({
        title = "Enable Farm",
        default = S.farmOn,
        callback = function(v)
            S.farmOn = v
            S.panic = false
            Farm.target = nil
            say(v and "farm on" or "farm off")
        end,
    })
    gMaster:create_toggle({
        title = "Sleep Mode (Overnight)",
        default = S.sleepMode,
        callback = function(v)
            local on = S.setSleepMode(v)
            say(on and "sleep mode ON (farm, map, pickup, equip, mail, quest, flee, sell)" or "sleep mode off")
        end,
    })
    local sleepLbl = gMaster:create_label({ title = "Sleep mode status", text = "-" })
    S.refreshSleep = function()
        sleepLbl:set_text(
            S.sleepMode and "ON · farm+map+pickup+equip+mail+quest+flee · sell Common" or "off — turn on before bed"
        )
    end
    S.refreshSleep()
    gMaster:create_toggle({
        title = "Auto Enter Map",
        default = S.autoMap,
        callback = function(v)
            S.autoMap = v
        end,
    })
    gMaster:create_dropdown({
        title = "Farm Map",
        options = mapLabels,
        default = currentMapLabel(),
        callback = function(v)
            local id = tonumber(tostring(v):match("^(%d+)"))
            if id then
                S.mapId = id
                writeMapFile(id)
            end
        end,
    })
    gMaster:create_button({
        title = "Go to Map (lobby -> load -> respawn)",
        button_text = "Go",
        callback = function()
            local id = tonumber(S.mapId) or 1001
            if S.requestMap(id) then
                say(string.format("map %d requested", id))
            else
                say("map request failed", "error")
            end
        end,
    })
    local mapLbl = gMaster:create_label({ title = "Current map", text = "-" })
    S.refreshMap = function()
        mapLbl:set_text(
            string.format(
                "world %s   target map %d   autoMap %s",
                tostring(base("world")),
                tonumber(S.mapId) or 0,
                S.autoMap and "on" or "off"
            )
        )
    end
    S.refreshMap()
    gMaster:create_dropdown({
        title = "Target Mode",
        options = { "Nearest", "Lowest HP", "Highest HP", "Boss" },
        default = S.targetMode,
        callback = function(v)
            S.targetMode = v
            Farm.target = nil
        end,
    })
    gMaster:create_dropdown({
        title = "Min Quality",
        options = { "All", "1+", "2+", "3+", "4 only" },
        default = S.minQuality,
        callback = function(v)
            S.minQuality = v
            Farm.target = nil
        end,
    })

    local gTime = tab:create_group("Timing", "left")
    gTime:create_dropdown({
        title = "Casts per Tick",
        options = { "1", "2", "3", "4", "6", "8", "12" },
        default = tostring(S.castsPerTick),
        callback = function(v)
            S.castsPerTick = tonumber(v) or S.castsPerTick
        end,
    })
    gTime:create_dropdown({
        title = "Burst Interval (ms)",
        options = { "0", "50", "80", "100", "150", "200", "300", "500" },
        default = tostring(S.burstEvery),
        callback = function(v)
            S.burstEvery = tonumber(v) or S.burstEvery
        end,
    })
    gTime:create_dropdown({
        title = "Blacklist No-HP-Move (ms)",
        options = { "0", "1000", "1500", "2500", "4000" },
        default = tostring(S.immuneMs),
        callback = function(v)
            S.immuneMs = tonumber(v) or S.immuneMs
        end,
    })

    local gSafe = tab:create_group("Safety & Auto Flee", "right")
    gSafe:create_dropdown({
        title = "Stop Casting Below HP %",
        options = { "0", "15", "25", "30", "40", "50" },
        default = tostring(S.safeHp),
        callback = function(v)
            S.safeHp = tonumber(v) or S.safeHp
        end,
    })
    gSafe:create_toggle({
        title = "Also Fire Q/F/R",
        default = S.extraSkills,
        callback = function(v)
            S.extraSkills = v
        end,
    })
    gSafe:create_toggle({
        title = "Auto Retarget on Death / Phase",
        default = S.autoRetarget,
        callback = function(v)
            S.autoRetarget = v
        end,
    })
    gSafe:create_toggle({
        title = "Enable Auto Flee",
        default = S.autoFlee,
        callback = function(v)
            S.autoFlee = v
        end,
    })
    gSafe:create_dropdown({
        title = "Flee Below HP %",
        options = { "0", "20", "30", "35", "40", "50" },
        default = tostring(S.fleeHp),
        callback = function(v)
            S.fleeHp = tonumber(v) or S.fleeHp
        end,
    })
    gSafe:create_button({
        title = "Set Safe Spot Here",
        button_text = "Set",
        callback = function()
            local _, hrp = playerHum()
            if not hrp then
                say("no HRP", "warning")
                return
            end
            local p = hrp.Position
            S.safePos = { x = p.X, y = p.Y, z = p.Z, world = tonumber(base("world")) }
            if S.sleepMode and S.saveSleepProfile then
                pcall(S.saveSleepProfile)
            end
            say(string.format("safe spot %.0f, %.0f, %.0f", p.X, p.Y, p.Z))
        end,
    })
    local fleeLbl = gSafe:create_label({ title = "Health & safe spot", text = "-" })
    R.flee = function()
        local hum = playerHum()
        fleeLbl:set_text(
            string.format(
                "hp %s%%   safe spot %s",
                hum and string.format("%.0f", hum.Health / math.max(1, hum.MaxHealth) * 100) or "-",
                S.safePos and string.format("%.0f, %.0f, %.0f", S.safePos.x, S.safePos.y, S.safePos.z) or "not set"
            )
        )
    end

    local gLive = tab:create_group("Live & Actions", "right")
    hudToggles[#hudToggles + 1] =
        gLive:create_toggle({ title = "Show Mini HUD", default = S.hudVisible, callback = setHudVisible })
    local liveLbl = gLive:create_label({ title = "Farm status", text = "-" })
    R.farmLive = function()
        local t = Farm.target
        liveLbl:set_text(
            string.format(
                "farm %s   target %s\nhp %s   panic %s\n%d casts / %dms   blacklist %dms",
                S.farmOn and "ON" or "off",
                t and t.model.Name or "-",
                t and string.format("%.0f/%.0f", t.hum.Health, t.hum.MaxHealth) or "-",
                tostring(S.panic == true),
                S.castsPerTick,
                S.burstEvery,
                S.immuneMs
            )
        )
    end
    gLive:create_button({
        title = "Pick Target Now",
        button_text = "Pick",
        callback = function()
            Farm.target = pickTarget()
            say(Farm.target and ("target " .. Farm.target.model.Name) or "no mob")
        end,
    })
    gLive:create_button({
        title = "Clear Target",
        button_text = "Clear",
        callback = function()
            Farm.target = nil
            say("target cleared")
        end,
    })
    gLive:create_button({
        title = "Print Entities",
        button_text = "Print",
        callback = function()
            local folder = workspace:FindFirstChild("Entity")
            local n = 0
            for _, m in ipairs(folder and folder:GetChildren() or {}) do
                local t = buildTarget(m)
                if t then
                    n += 1
                    print(
                        string.format(
                            "[nsmw/cursed] %s hp=%.0f/%.0f q=%s",
                            m.Name,
                            t.hum.Health,
                            t.hum.MaxHealth,
                            tostring(t.quality)
                        )
                    )
                end
            end
            say(n .. " entities")
        end,
    })

    local gRaid = tab:create_group("Dungeon & Raid", "right")
    local raidLbl = gRaid:create_label({ title = "Dungeon passes", text = "-" })
    R.raid = function()
        local b, passes = base("bag"), 0
        if type(b) == "table" and b.count then
            for i = 1, b.count do
                local it = b[i]
                if type(it) == "table" and tonumber(it.id) == 1503 then
                    passes += tonumber(it.amount) or 1
                end
            end
        end
        raidLbl:set_text(string.format("world %s   dungeon passes %d", tostring(base("world")), passes))
    end
    for _, row in ipairs({
        { "Enter Raid", "ChallengeRaid" },
        { "Start Raid", "StartRaid" },
        { "Replay Raid", "ReplayRaid" },
    }) do
        gRaid:create_button({
            title = row[1],
            button_text = row[1]:match("^%S+"),
            callback = function()
                local ok, msg = S.raidAction(row[2])
                say(msg, ok and "success" or "warning")
            end,
        })
    end
    gRaid:create_button({
        title = "Back to Lobby",
        button_text = "Return",
        callback = function()
            writeMapFile(nil)
            local ok = pcall(function()
                game:GetService("TeleportService"):Teleport(lobbyPlace, getLP())
            end)
            say(ok and "teleporting to lobby..." or "teleport failed", ok and "info" or "error")
        end,
    })
end

local function buildLootTab()
    local tab = ui:create_tab("Loot", "file:bag", "MAIN")
    local gPick = tab:create_group("Auto Pickup", "left")
    gPick:create_toggle({
        title = "Enable Auto Pickup",
        default = S.autoPickup,
        callback = function(v)
            S.autoPickup = v
        end,
    })
    gPick:create_toggle({
        title = "Always Pick Up Stones",
        default = S.pickStones,
        callback = function(v)
            S.pickStones = v
        end,
    })
    gPick:create_dropdown({
        title = "Pick Up From Quality",
        options = pickItems,
        default = S.pickMinQuality,
        callback = function(v)
            S.pickMinQuality = v
        end,
    })
    local lootLbl = gPick:create_label({ title = "Pickup summary", text = "-" })
    R.loot = function()
        local b = base("bag")
        lootLbl:set_text(
            string.format(
                "picked %d   skipped %d   stones %d\nbag %s   last %s",
                S.loot.picked,
                S.loot.skipped,
                S.loot.stones,
                tostring(b and b.count or "?"),
                tostring(S.loot.last or "-")
            )
        )
    end
    gPick:create_button({
        title = "Apply to In-Game Pickup Filter",
        button_text = "Apply",
        callback = function()
            local DM = getDataMgr()
            if not DM then
                say("no DataMgr", "warning")
                return
            end
            local rank = pickMin[S.pickMinQuality] or 0
            local val = rank < 1 and 1 or math.clamp(rank, 1, 5)
            local ok = pcall(function()
                DM:ChangeSetting("PickFilter", val)
            end)
            say(ok and ("game filter = " .. val) or "set failed", ok and "success" or "warning")
        end,
    })

    local gDisc = tab:create_group("Auto Discard", "left")
    gDisc:create_toggle({
        title = "Enable Auto Discard",
        default = S.discard,
        callback = function(v)
            S.discard = v
        end,
    })
    gDisc:create_dropdown({
        title = "Reserve Bag Space",
        options = { "0", "1", "2", "3", "5" },
        default = tostring(S.discardReserve),
        callback = function(v)
            S.discardReserve = tonumber(v) or S.discardReserve
        end,
    })
    local discLbl = gDisc:create_label({ title = "Discard summary", text = "-" })
    R.discard = function()
        local d = S.discardStat or {}
        discLbl:set_text(string.format("discarded %d   last %s", tonumber(d.total) or 0, tostring(d.last or "-")))
    end
    gDisc:create_button({
        title = "Discard Junk Now",
        button_text = "Discard",
        callback = function()
            local n = S.discardItem()
            R.discard()
            say("discarded " .. n, n > 0 and "success" or "warning")
        end,
    })

    local gSell = tab:create_group("Auto Sell", "right")
    gSell:create_toggle({
        title = "Enable Auto Sell Junk",
        default = S.autoSell,
        callback = function(v)
            S.autoSell = v
        end,
    })
    gSell:create_dropdown({
        title = "Sell Rule",
        options = { "Sell", "Upgrade Only" },
        default = S.sellMode,
        callback = function(v)
            S.sellMode = v
        end,
    })
    gSell:create_dropdown({
        title = "Sell Up to Quality",
        options = { "Common", "Elite", "Epic", "Legend", "Myth" },
        default = S.sellMaxQuality,
        callback = function(v)
            S.sellMaxQuality = v
        end,
    })
    gSell:create_dropdown({
        title = "Never Sell Type",
        options = { "None", "Weapon", "Equip", "Boots", "Helmet", "Glove", "Cuirass" },
        default = S.sellSkipType,
        callback = function(v)
            S.sellSkipType = v
        end,
    })
    gSell:create_toggle({
        title = "Never Sell Stones",
        default = S.sellKeepStones,
        callback = function(v)
            S.sellKeepStones = v
        end,
    })
    local sellLbl = gSell:create_label({ title = "Sales summary", text = "-" })
    R.sell = function()
        local b = base("bag")
        sellLbl:set_text(
            string.format(
                "sold %d (+%s coin)\nbag %s   coin %s\nlast %s",
                S.sell.sold,
                fmt(S.sell.coin),
                tostring(b and b.count or "?"),
                fmt(tonumber(base("coin")) or 0),
                tostring(S.sell.last or "-")
            )
        )
    end
    gSell:create_button({
        title = "Sell Junk Now",
        button_text = "Sell",
        callback = function()
            local removed, left, targets, gain = sellJunkOnce()
            R.sell()
            say(
                string.format(
                    "sold %d/%d (+%s coin), bag %s",
                    removed or 0,
                    targets or 0,
                    fmt(gain or 0),
                    tostring(left)
                ),
                (removed or 0) > 0 and "success" or "warning"
            )
        end,
    })

    local gNote = tab:create_group("Notes", "right")
    gNote:create_label(
        "Auto Pickup calls PickUp() on matching drops; Stones (Metal) always bypass quality filter.\nAuto Sell uses SellAllItem and never sells equipped gear, stones, potions, chests, or sell=false items.\nAuto Discard clears unsellable junk only when bag hits capacity."
    )
end

local function buildGearTab()
    local tab = ui:create_tab("Gear", "file:shield", "MAIN")
    local gEq = tab:create_group("Auto Equip", "left")
    gEq:create_toggle({
        title = "Enable Auto Equip Best Gear",
        default = S.autoEquip,
        callback = function(v)
            S.autoEquip = v
        end,
    })
    gEq:create_dropdown({
        title = "Min Score Gain %",
        options = { "0", "5", "10", "20", "30" },
        default = tostring(S.equipMinGain),
        callback = function(v)
            S.equipMinGain = tonumber(v) or S.equipMinGain
        end,
    })
    gEq:create_toggle({
        title = "Keep Hand-Picked Gear",
        default = S.respectManual,
        callback = function(v)
            S.respectManual = v
            if not v then
                S.releaseHolds()
            end
        end,
    })
    gEq:create_dropdown({
        title = "Replace Hand-Picked At +%",
        options = { "never", "25", "50", "80", "120" },
        default = (S.equipManualGain < 0) and "never" or tostring(S.equipManualGain),
        callback = function(v)
            S.equipManualGain = (v == "never") and -1 or (tonumber(v) or S.equipManualGain)
        end,
    })
    gEq:create_dropdown({
        title = "Score Basis",
        options = { "Combat stats", "Game value" },
        default = S.equipBasis,
        callback = function(v)
            S.equipBasis = v
        end,
    })
    local gearLbl = gEq:create_label({ title = "Equipped gear", text = "-" })
    R.gear = function()
        local eq, lines, ups, held = equippedSlots(), {}, {}, {}
        for _, slot in ipairs(equipSlots) do
            local it = eq[slot]
            local cfg = it and itemConfig(it.id)
            lines[#lines + 1] =
                string.format("%-7s %s", slot, it and (cfg and tostring(cfg.name) or tostring(it.id)) or "-")
        end
        for slot, cand in pairs(S.gear.best or {}) do
            local cur = eq[slot]
            local curScore = cur and equipScore(cur) or 0
            if cand.score > curScore then
                ups[#ups + 1] = string.format("%s -> %s (%.0f>%.0f)", slot, tostring(cand.name), cand.score, curScore)
            end
        end
        for slot, uid in pairs(S.gear.hold or {}) do
            if eq[slot] and eq[slot].uid == uid then
                held[#held + 1] = slot
            end
        end
        gearLbl:set_text(
            string.format(
                "%s\nequipped %d   held %s\n%s\nlast %s",
                table.concat(lines, "\n"),
                S.gear.equipped,
                #held > 0 and table.concat(held, ", ") or "-",
                #ups > 0 and table.concat(ups, "\n") or "no upgrades in bag",
                tostring(S.gear.last or "-")
            )
        )
    end
    gEq:create_button({
        title = "Equip Best Now",
        button_text = "Equip",
        callback = function()
            local n, summary = equipBestOnce(true)
            R.gear()
            say(n > 0 and ("equipped " .. n .. ": " .. summary) or "already best gear")
        end,
    })
    gEq:create_button({
        title = "Preview Best (Console)",
        button_text = "Preview",
        callback = function()
            local _, summary, preview = equipBestOnce(false)
            R.gear()
            local lines = {}
            for _, slot in ipairs(equipSlots) do
                local p = preview[slot]
                if p then
                    lines[#lines + 1] = (p.better and "* " or "  ")
                        .. slot
                        .. " | now: "
                        .. (p.cur and statLine(p.cur, itemConfig(p.cur.id)) or "-")
                        .. " | bag: "
                        .. statLine(p.best.item, p.best.cfg)
                end
            end
            say(
                #lines > 0 and ("gear preview\n" .. table.concat(lines, "\n"))
                    or (summary ~= "" and summary or "no gear in bag")
            )
        end,
    })
    gEq:create_button({
        title = "Release Manual Picks",
        button_text = "Release",
        callback = function()
            S.releaseHolds()
            R.gear()
            say("manual gear picks released")
        end,
    })

    local gForge = tab:create_group("Auto Forge (Fort Stones)", "right")
    gForge:create_toggle({
        title = "Enable Auto Forge",
        default = S.reinforce,
        callback = function(v)
            S.reinforce = v
        end,
    })
    gForge:create_dropdown({
        title = "Stop at Level (0 = none)",
        options = { "0", "5", "10", "15", "20", "30", "50" },
        default = tostring(S.reinforceCap),
        callback = function(v)
            S.reinforceCap = tonumber(v) or S.reinforceCap
        end,
    })
    gForge:create_dropdown({
        title = "Stones per Pass",
        options = { "1", "2", "3", "5", "8" },
        default = tostring(S.reinforcePerTick),
        callback = function(v)
            S.reinforcePerTick = tonumber(v) or S.reinforcePerTick
        end,
    })
    gForge:create_dropdown({
        title = "Which Slots",
        options = { "All", "main", "helmet", "cuirass", "glove", "boots", "accessory1" },
        default = S.reinforceSlots,
        callback = function(v)
            S.reinforceSlots = v
        end,
    })
    local forgeLbl = gForge:create_label({ title = "Forge summary", text = "-" })
    R.forge = function()
        local f, eq, lv = S.forge or {}, equippedSlots(), {}
        for _, slot in ipairs(equipSlots) do
            if eq[slot] then
                lv[#lv + 1] = slot .. " " .. tostring(eq[slot].reinforce or 0)
            end
        end
        forgeLbl:set_text(
            string.format(
                "stones spent %d\nrf  %s\nlast %s",
                tonumber(f.total) or 0,
                #lv > 0 and table.concat(lv, "  ") or "none",
                tostring(f.last or "-")
            )
        )
    end
    gForge:create_button({
        title = "Forge Now",
        button_text = "Forge",
        callback = function()
            local n, last = S.reinforceOnce()
            R.forge()
            R.gear()
            say(
                n > 0 and ("forged " .. n .. ": " .. tostring(last)) or tostring(last),
                n > 0 and "success" or "warning"
            )
        end,
    })

    local gFurn = tab:create_group("Auto Furnace (Merge Stones)", "right")
    gFurn:create_toggle({
        title = "Enable Auto Merge",
        default = S.furnace,
        callback = function(v)
            S.furnace = v
        end,
    })
    gFurn:create_toggle({
        title = "Stone Recipes Only (Safe)",
        default = S.furnaceStonesOnly,
        callback = function(v)
            S.furnaceStonesOnly = v
        end,
    })
    gFurn:create_dropdown({
        title = "Recipe (0 = Auto)",
        options = { "0", "1001", "1002", "1003", "1004", "1005", "1006" },
        default = tostring(S.furnaceRecipe),
        callback = function(v)
            S.furnaceRecipe = tonumber(v) or 0
        end,
    })
    gFurn:create_dropdown({
        title = "Merges per Pass",
        options = { "1", "2", "3", "5", "10" },
        default = tostring(S.furnacePerTick),
        callback = function(v)
            S.furnacePerTick = tonumber(v) or S.furnacePerTick
        end,
    })
    gFurn:create_dropdown({
        title = "Keep Min Coin",
        options = { "0", "100", "1000", "10000", "100000" },
        default = tostring(S.furnaceCoinFloor),
        callback = function(v)
            S.furnaceCoinFloor = tonumber(v) or S.furnaceCoinFloor
        end,
    })
    gFurn:create_dropdown({
        title = "Stone Surplus Threshold",
        options = { "0", "5", "10", "20", "50" },
        default = tostring(S.furnaceSurplus),
        callback = function(v)
            S.furnaceSurplus = tonumber(v) or S.furnaceSurplus
        end,
    })
    local furnLbl = gFurn:create_label({ title = "Merge summary", text = "-" })
    R.furnace = function()
        local f = S.furnaceStat or {}
        furnLbl:set_text(
            string.format(
                "merges %d   ok %d   coin -%s\nlast %s",
                tonumber(f.attempts) or 0,
                tonumber(f.wins) or 0,
                fmt(tonumber(f.coin) or 0),
                tostring(f.last or "-")
            )
        )
    end
    gFurn:create_button({
        title = "Preview Merge (Console)",
        button_text = "Preview",
        callback = function()
            local list = S.furnaceRecipes(true)
            if not list then
                say("no furnace data", "warning")
                return
            end
            local lines = {}
            for _, r in ipairs(list) do
                local stoneOnly = S.recipeStoneOnly and S.recipeStoneOnly(r)
                local ok = S.furnaceAffordable(r, S.furnaceCoinFloor)
                    and ((tonumber(S.furnaceRecipe) or 0) ~= 0 or S.surplusOk(r))
                local cost, got = {}, {}
                for id, amt in pairs(r.cost) do
                    local cfg = itemConfig(tonumber(id))
                    cost[#cost + 1] = string.format("%dx %s", amt, cfg and tostring(cfg.name) or tostring(id))
                end
                if r.coin > 0 then
                    cost[#cost + 1] = fmt(r.coin) .. " coin"
                end
                for _, g in ipairs(r.get) do
                    local cfg = itemConfig(tonumber(g.id))
                    got[#got + 1] = string.format("%dx %s", g.amount, cfg and tostring(cfg.name) or tostring(g.id))
                end
                lines[#lines + 1] = string.format(
                    "%s r%d: %s -> %s (%d%%)%s",
                    (ok and stoneOnly) and "*" or " ",
                    r.id,
                    table.concat(cost, " + "),
                    table.concat(got, " + "),
                    r.p,
                    stoneOnly and "" or " [non-stone]"
                )
            end
            say("furnace " .. fmt(tonumber(base("coin")) or 0) .. " coin\n" .. table.concat(lines, "\n"))
        end,
    })
    gFurn:create_button({
        title = "Merge Now",
        button_text = "Merge",
        callback = function()
            local n, last = S.furnaceOnce()
            R.furnace()
            say(
                n > 0 and ("merged " .. n .. ": " .. tostring(last)) or tostring(last),
                n > 0 and "success" or "warning"
            )
        end,
    })
end

local function buildQuestTab()
    local tab = ui:create_tab("Quest", "file:scroll", "MAIN")
    local gQ = tab:create_group("Auto Quest", "left")
    gQ:create_toggle({
        title = "Enable Auto Quest",
        default = S.autoQuest,
        callback = function(v)
            S.autoQuest = v
        end,
    })
    gQ:create_dropdown({
        title = "Max Active Tasks",
        options = { "1", "2", "3" },
        default = tostring(S.maxActiveTasks),
        callback = function(v)
            S.maxActiveTasks = tonumber(v) or S.maxActiveTasks
        end,
    })
    local qLbl = gQ:create_label({ title = "Active quests", text = "-" })
    R.quest = function()
        local m, n = taskInfoMap(), 0
        if m then
            for _ in pairs(m) do
                n += 1
            end
        end
        qLbl:set_text(
            string.format("active %d   max %d\nstate %s", n, S.maxActiveTasks, tostring(S.quest.state or "-"))
        )
    end
    gQ:create_button({
        title = "Claim Finished",
        button_text = "Claim",
        callback = function()
            local n = claimFinished()
            R.quest()
            say(n .. " task reward claimed")
        end,
    })
    gQ:create_button({
        title = "Start Next Task",
        button_text = "Start",
        callback = function()
            local g = startNext()
            R.quest()
            say(g and ("started " .. tostring(g)) or "no new task", g and "success" or "warning")
        end,
    })

    local gWorld = tab:create_group("World Tasks", "left")
    gWorld:create_button({
        title = "Start & Track Next World Task",
        button_text = "Start",
        callback = function()
            local ok, msg = S.startNextTask()
            say(msg, ok and "success" or "warning")
        end,
    })
    gWorld:create_label("Reads GetWorldTask, picks an inactive guid, then calls StartWorldTask + TrackTask.")

    local gRew = tab:create_group("Rewards & Promo Codes", "right")
    gRew:create_button({
        title = "Claim All Rewards",
        button_text = "Claim",
        callback = function()
            local n, sent, failed = S.claimAll()
            say(
                string.format("rewards %d sent [%s] fail [%s]", n, sent or "", failed or ""),
                n > 0 and "success" or "warning"
            )
        end,
    })
    for _, kind in ipairs(rewardKinds) do
        gRew:create_button({
            title = "Claim " .. kind,
            button_text = "Claim",
            callback = function()
                local ok, msg = S.claimReward(kind)
                say(msg, ok and "success" or "warning")
            end,
        })
    end
    gRew:create_textbox({
        title = "Promo Code",
        placeholder = "enter code...",
        default = S.codeInput,
        callback = function(v)
            if type(v) == "string" then
                S.codeInput = v
            end
        end,
    })
    gRew:create_button({
        title = "Redeem Code",
        button_text = "Redeem",
        callback = function()
            local ok, msg = S.redeemCode(S.codeInput)
            say(msg, ok and "success" or "warning")
        end,
    })
end

local function buildCombatCharTabs()
    local cTab = ui:create_tab("Combat", "file:combat", "PLAYER")
    local gDmg = cTab:create_group("Damage Meter", "left")
    local dmgLbl = gDmg:create_label({ title = "DPS & hits", text = "-" })
    R.dmg = function()
        local m, p = S.meter, getLP()
        local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
        dmgLbl:set_text(
            string.format(
                "dps %s   hits %d   total %s\npeak %s   taken %s\nplayer hp %s / %s",
                fmt0(m.dps),
                m.hits,
                fmt(m.dmg),
                fmt0(m.peak),
                fmt(m.taken),
                hum and string.format("%.0f", hum.Health) or "-",
                hum and string.format("%.0f", hum.MaxHealth) or "-"
            )
        )
    end
    gDmg:create_button({
        title = "Reset Meter",
        button_text = "Reset",
        callback = function()
            S.meter = { hits = 0, dmg = 0, taken = 0, dps = 0, peak = 0 }
            Meter.window, Meter.lastHit = {}, 0
            say("meter reset")
        end,
    })
    local gCNote = cTab:create_group("How Damage Works", "right")
    gCNote:create_label(
        "Per-hit damage is server-side; raising cPlayer.atk or skill.atk locally has no effect.\n1 cast/frame sustains ~13 hits/s; larger per-packet batches are dropped."
    )

    local chTab = ui:create_tab("Character", "file:player", "PLAYER")
    local statRows = {
        { "exp", "exp" },
        { "power", "power" },
        { "agile", "agile" },
        { "wisdom", "wisdom" },
        { "resetPoint", "reset" },
        { "world", "world" },
        { "team", "team" },
    }
    local gData = chTab:create_group("Player Data", "left")
    local charLbl = gData:create_label({ title = "Character stats", text = "-" })
    R.char = function()
        local out = {}
        for _, row in ipairs(statRows) do
            local ok, v = pcall(function()
                return base(row[1])
            end)
            out[#out + 1] = row[2] .. "=" .. (ok and tostring(v) or "?")
        end
        local bag, chars = base("bag"), base("characterDic")
        out[#out + 1] = "bag=" .. tostring(bag and bag.count or "?")
        out[#out + 1] = "chars=" .. tostring(chars and chars.count or "?")
        charLbl:set_text(table.concat(out, "   "))
    end
    gData:create_button({ title = "Refresh Stats", button_text = "Refresh", callback = R.char })

    local gProg = chTab:create_group("Attributes & Talents", "left")
    gProg:create_toggle({
        title = "Auto Attributes",
        default = S.autoAttr,
        callback = function(v)
            S.autoAttr = v
        end,
    })
    gProg:create_dropdown({
        title = "Point Split",
        options = { "All Power", "Power 2/3", "Power/Agile" },
        default = S.attrSplit,
        callback = function(v)
            S.attrSplit = v
        end,
    })
    local attrLbl = gProg:create_label({ title = "Attribute points", text = "-" })
    R.attr = function()
        local lv, budget, spent = playerLevel(), attrBudget(), attrSpent()
        attrLbl:set_text(
            string.format(
                "lv %d   pts %d/%d   free %d\npow %d  agi %d  wis %d\nnext %s   exp/min %s",
                lv,
                spent,
                budget,
                math.max(0, budget - spent),
                tonumber(base("power")) or 0,
                tonumber(base("agile")) or 0,
                tonumber(base("wisdom")) or 0,
                fmt(expToNext(tonumber(base("exp")) or 0)),
                fmt(S.rate.perMin or 0)
            )
        )
    end
    gProg:create_button({
        title = "Spend Attribute Points",
        button_text = "Spend",
        callback = function()
            local n = S.spendAttributes()
            R.attr()
            say(n > 0 and (n .. " attribute points spent") or "nothing to spend")
        end,
    })
    gProg:create_toggle({
        title = "Auto Talent",
        default = S.autoTalent,
        callback = function(v)
            S.autoTalent = v
        end,
    })
    local talLbl = gProg:create_label({ title = "Talent status", text = "-" })
    R.talent = function()
        local DM, active, avail, locked = getDataMgr(), 0, 0, 0
        if DM then
            local ok, t = pcall(function()
                return DM:GetTalent()
            end)
            if ok and type(t) == "table" then
                for _, tree in ipairs({ "power", "agile", "wisdom" }) do
                    local tiers = t[tree]
                    if type(tiers) == "table" then
                        for lvl = 1, 5 do
                            local tier = tiers[lvl]
                            if type(tier) == "table" then
                                for _, e in pairs(tier) do
                                    local st = type(e) == "table" and e[2] or 1
                                    if st == 3 then
                                        active += 1
                                    elseif st == 2 then
                                        avail += 1
                                    else
                                        locked += 1
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        talLbl:set_text(
            string.format(
                "active %d   avail %d   locked %d\nlast %s",
                active,
                avail,
                locked,
                tostring(S.talentStat.last)
            )
        )
    end
    gProg:create_button({
        title = "Activate Talents",
        button_text = "Activate",
        callback = function()
            local n = S.spendTalents()
            R.talent()
            say(n > 0 and (n .. " talents activated") or "no talent available")
        end,
    })

    local gRepop = chTab:create_group("Quest Mob Repop", "right")
    gRepop:create_toggle({
        title = "Keep Quest Mobs Spawning",
        default = S.autoTaskRepop,
        callback = function(v)
            S.autoTaskRepop = v
        end,
    })
    gRepop:create_dropdown({
        title = "Re-arm Interval (s)",
        options = { "10", "15", "20", "25", "30", "45", "60" },
        default = tostring(S.taskRepopEvery),
        callback = function(v)
            local n = tonumber(v)
            if n then
                S.taskRepopEvery = math.floor(n)
            end
        end,
    })
    local repopLbl = gRepop:create_label({ title = "Repop status", text = "-" })
    R.repop = function()
        repopLbl:set_text(
            string.format(
                "repops %d   every %ds\nlast %s",
                S.taskStat.repops,
                S.taskRepopEvery,
                tostring(S.taskStat.last)
            )
        )
    end
    gRepop:create_button({
        title = "Re-arm Task Now",
        button_text = "Re-arm",
        callback = function()
            local ok = S.repopTask()
            R.repop()
            say(ok and "task re-armed" or "no task to re-arm", ok and "success" or "warning")
        end,
    })

    local gTitle = chTab:create_group("Titles", "right")
    gTitle:create_toggle({
        title = "Auto Best Title",
        default = S.autoTitle,
        callback = function(v)
            S.autoTitle = v
        end,
    })
    gTitle:create_dropdown({
        title = "Title Priority",
        options = { "Damage", "Luck", "All" },
        default = S.titleGoal,
        callback = function(v)
            S.titleGoal = v
        end,
    })
    local titleLbl = gTitle:create_label({ title = "Equipped title", text = "-" })
    R.title = function()
        titleLbl:set_text(
            string.format(
                "equipped #%s   goal %s\n%s",
                tostring(base("title") or "-"),
                tostring(S.titleGoal),
                tostring(S.titleStat.last or "-")
            )
        )
    end
    gTitle:create_button({
        title = "Equip Best Title Now",
        button_text = "Equip",
        callback = function()
            local best, n, msg = S.bestTitle(true)
            R.title()
            say(best and (msg .. " (" .. n .. " owned)") or msg, best and "success" or "warning")
        end,
    })
    gTitle:create_button({
        title = "Print Owned Titles",
        button_text = "Print",
        callback = function()
            local _, n, _, rows = S.bestTitle(false)
            for _, r in ipairs(rows or {}) do
                print(
                    string.format("[nsmw/cursed] title #%d %s  score=%s (%s)", r.id, r.name, tostring(r.score), r.desc)
                )
            end
            R.title()
            say(tostring(n) .. " owned titles (see console)")
        end,
    })
end

local function buildBagInfoSettingsTabs()
    local bTab = ui:create_tab("Bag & Mail", "file:mail", "PLAYER")
    local gMail = bTab:create_group("Mailbox", "left")
    gMail:create_toggle({
        title = "Enable Auto-Claim Mail",
        default = S.autoMail,
        callback = function(v)
            S.autoMail = v
        end,
    })
    local mailLbl = gMail:create_label({ title = "Mail summary", text = "-" })
    R.mail = function()
        local m = S.mail or {}
        mailLbl:set_text(string.format("claimed %d   last %s", tonumber(m.claimed) or 0, tostring(m.last or "-")))
    end
    gMail:create_button({
        title = "Claim Mail Now",
        button_text = "Claim",
        callback = function()
            local sent, _, _, last = S.claimMail()
            R.mail()
            say(last, (sent or 0) > 0 and "success" or "info")
        end,
    })

    local gUse = bTab:create_group("Item Use", "right")
    gUse:create_toggle({
        title = "Enable Auto-Use Item",
        default = S.autoUse,
        callback = function(v)
            S.autoUse = v
        end,
    })
    gUse:create_toggle({
        title = "Use Chest",
        default = S.useChest,
        callback = function(v)
            S.useChest = v
        end,
    })
    gUse:create_toggle({
        title = "Use Potion",
        default = S.usePotion,
        callback = function(v)
            S.usePotion = v
        end,
    })
    gUse:create_dropdown({
        title = "Max Use per Tick",
        options = { "1", "2", "3", "5", "8", "10" },
        default = tostring(S.useMaxPerTick),
        callback = function(v)
            S.useMaxPerTick = tonumber(v) or S.useMaxPerTick
        end,
    })
    local useLbl = gUse:create_label({ title = "Items used", text = "-" })
    R.use = function()
        local u = S.use or {}
        useLbl:set_text(string.format("used %d   last %s", tonumber(u.total) or 0, tostring(u.last or "-")))
    end
    gUse:create_button({
        title = "Use Now",
        button_text = "Use",
        callback = function()
            local n = S.useItemsOnce()
            R.use()
            say("used " .. n .. " item(s)")
        end,
    })

    local iTab = ui:create_tab("Info & Data", "file:info", "SYSTEM")
    local gInfo = iTab:create_group("Live Status", "left")
    local infoLbl = gInfo:create_label({ title = "Server & player", text = "-" })
    local chainLbl = gInfo:create_label({ title = "Quest chain", text = "-" })
    R.info = function()
        local me, ent, mobs = getCP(), workspace:FindFirstChild("Entity"), 0
        if ent then
            for _, m in ipairs(ent:GetChildren()) do
                if buildTarget(m) then
                    mobs += 1
                end
            end
        end
        infoLbl:set_text(
            string.format(
                "place %d   players %d   mobs %d\ncPlayer %s   skill101 %s\ntarget %s   minQ %s\nworld %s   team %s   exp %s",
                game.PlaceId,
                #Players:GetPlayers(),
                mobs,
                me and "ok" or "nil",
                (me and me.skillList and me.skillList[101] and me.skillList[101].skill) and "ok" or "nil",
                S.targetMode,
                S.minQuality,
                tostring(base("world")),
                tostring(base("team")),
                tostring(base("exp"))
            )
        )
        local step = S.questType
        local kind = step == 1001 and "kill (farm)"
            or step == 1002 and "talk (auto)"
            or step == 1003 and "enter map"
            or "?"
        chainLbl:set_text(
            string.format(
                "quest %s   type %s (%s)\nchain %s   map %s",
                tostring(S.questId or "-"),
                tostring(step or "-"),
                kind,
                tostring(S.quest.state or "-"),
                tostring(S.mapId)
            )
        )
    end
    gInfo:create_button({
        title = "Re-hook cPlayer & Managers",
        button_text = "Re-hook",
        callback = function()
            CPmod, mgrCache, DataMgrCached, Farm.hookedMe = nil, {}, nil, nil
            say("re-hooked " .. tostring(getCP() and "ok" or "nil"))
        end,
    })

    local gData = iTab:create_group("Config & Managers", "right")
    local selectedCfg = "WorldData"
    gData:create_dropdown({
        title = "Config Module",
        options = configList,
        default = selectedCfg,
        callback = function(v)
            selectedCfg = v
        end,
    })
    local cfgLbl = gData:create_label({ title = "Module summary", text = "Pick a module and press Count." })
    gData:create_button({
        title = "Count Entries",
        button_text = "Count",
        callback = function()
            local n = countConfig(selectedCfg)
            local msg = selectedCfg .. " = " .. tostring(n or "missing")
            cfgLbl:set_text(msg)
            say(msg)
        end,
    })
    local taskLbl = gData:create_label({ title = "Task IDs", text = "-" })
    gData:create_button({
        title = "Dump Task IDs",
        button_text = "Dump",
        callback = function()
            local ids = taskIds()
            taskLbl:set_text(ids)
            say(ids)
        end,
    })
    gData:create_button({
        title = "Check Managers",
        button_text = "Check",
        callback = function()
            local out = {}
            for _, name in ipairs({ "DataMgr", "GameMgr", "NetMgr", "EventMgr", "InputMgr" }) do
                out[#out + 1] = name .. "=" .. (getManager(name) and "ok" or "nil")
            end
            say(table.concat(out, "  "))
        end,
    })

    local controls = ui:create_settings({
        version = "v2",
        description = "Farm, Loot, Gear, Quest, Combat & Progression.",
        notes = "Per-hit damage is server-side; no trade or account-state mutations.",
    })
    hudToggles[#hudToggles + 1] =
        controls:create_toggle({ title = "Show Mini HUD", default = S.hudVisible, callback = setHudVisible })
end

buildFarmTab()
buildLootTab()
buildGearTab()
buildQuestTab()
buildCombatCharTabs()
buildBagInfoSettingsTabs()

for _, fn in pairs(R) do
    pcall(fn)
end

local function updateHudText()
    local t, p = Farm.target, getLP()
    local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
    local lv, expNow = playerLevel(), tonumber(base("exp")) or 0
    local need, perMin = expToNext(expNow), tonumber(S.rate.perMin) or 0
    local eta = "-"
    if need > 0 and perMin > 1000 then
        local mins = need / perMin
        eta = mins < 60 and string.format("%.0fm", mins)
            or mins < 6000 and string.format("%.1fh", mins / 60)
            or string.format("%.1fd", mins / 1440)
    end
    hud:status(
        hud.state,
        S.panic and "Panic" or S.farmOn and "Farm on" or "Farm off",
        S.panic and "error" or S.farmOn and "success" or nil
    )
    local enemy = t and t.hum
    hud.target.Text = t and t.model and t.model.Name or "No target"
    hud.health.Text = enemy and (fmt(enemy.Health) .. " / " .. fmt(enemy.MaxHealth)) or "--"
    hud.targetBar(enemy and enemy.MaxHealth > 0 and enemy.Health / enemy.MaxHealth or 0)
    hud.DPS.Text, hud.Hits.Text = fmt(S.meter.dps), fmt(S.meter.hits)
    hud.HP.Text = hum and (fmt(hum.Health) .. "/" .. fmt(hum.MaxHealth)) or "--"
    hud.level.Text = string.format("Level %d  ·  World %s", lv, tostring(base("world") or "--"))
    hud.points.Text = fmt(math.max(0, attrBudget() - attrSpent())) .. " points"
    local first, nextLevel = levelCurve[lv], levelCurve[lv + 1]
    hud.xp(nextLevel and (expNow - first) / (nextLevel - first) or 1)
    hud.remaining.Text = nextLevel and (fmt(need) .. " XP  ·  " .. eta) or "Max level"
    hud.rate.Text = fmt(perMin)
end

task.spawn(function()
    local lastFast, lastSlow, lastRate = 0, 0, 0
    while S.gen == myGen do
        task.wait(0.25)
        if S.gen ~= myGen then
            break
        end
        local now = os.clock()
        if now - lastRate >= 3 then
            lastRate = now
            pcall(sampleRate)
        end
        if S.hudVisible then
            pcall(updateHudText)
        end
        if now - lastFast >= 0.5 then
            lastFast = now
            pcall(R.farmLive)
            pcall(R.dmg)
            pcall(R.info)
        end
        if now - lastSlow >= 1.2 then
            lastSlow = now
            for _, k in ipairs({
                "flee",
                "raid",
                "loot",
                "sell",
                "discard",
                "gear",
                "forge",
                "furnace",
                "quest",
                "mail",
                "use",
                "attr",
                "talent",
                "repop",
                "title",
            }) do
                pcall(R[k])
            end
            if S.refreshMap then
                pcall(S.refreshMap)
            end
        end
    end
end)

task.spawn(function()
    local clocks = {}
    local function due(key, sec)
        local now = os.clock()
        if now - (clocks[key] or 0) < sec then
            return false
        end
        clocks[key] = now
        return true
    end
    while S.gen == myGen do
        task.wait(1)
        if S.gen ~= myGen then
            break
        end
        if S.autoQuest and due("quest", 2) then
            local claimed, active, started, step = 0, 0, nil, nil
            pcall(function()
                claimed = claimFinished()
            end)
            local m = taskInfoMap()
            if m then
                for _ in pairs(m) do
                    active += 1
                end
            end
            if active < S.maxActiveTasks then
                pcall(function()
                    started = startNext()
                end)
            end
            if S.questChain then
                pcall(function()
                    step = S.questChain()
                end)
            end
            S.quest.state =
                string.format("active %d  claimed %d  %s", active, claimed, tostring(step or started or "-"))
        end
        if S.autoSell and due("sell", 3) then
            pcall(sellJunkOnce)
        end
        if S.discard and due("discard", 4) then
            pcall(S.bagGuard)
        end
        if S.autoUse and due("use", 4) then
            pcall(S.useItemsOnce)
        end
        if S.reinforce and due("forge", 4) then
            pcall(S.reinforceOnce)
        end
        if S.autoEquip and due("equip", 5) then
            pcall(function()
                equipBestOnce(true)
            end)
        end
        if S.furnace and due("furnace", 6) then
            pcall(S.furnaceOnce)
        end
        if S.autoMail and due("mail", 6) and #S.mailKeys() > 0 then
            pcall(S.claimMail)
        end
        if S.autoAttr and due("attr", 8) then
            pcall(S.spendAttributes)
        end
        if S.autoTaskRepop and S.farmOn and due("repop", math.max(10, S.taskRepopEvery)) then
            pcall(S.repopTask)
        end
        if S.autoTalent and due("talent", 20) then
            pcall(S.spendTalents)
        end
        if S.autoTitle and due("title", 30) then
            pcall(function()
                S.bestTitle(true)
            end)
        end
    end
end)

local function bodyWatch()
    local w = tonumber(base("world"))
    if not w or w == 1000 then
        return
    end
    local lp = getLP()
    local ch = lp and lp.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health > 0 then
        Boot.bodyTry = 0
    else
        local now = os.clock()
        if now - (Boot.bodyAt or 0) >= 8 then
            Boot.bodyAt, Boot.bodyTry = now, (Boot.bodyTry or 0) + 1
            local GM = getManager("GameMgr")
            if GM and (ch == nil or Boot.bodyTry >= 2) then
                pcall(function()
                    GM:PlayerRespawn({})
                end)
                say(string.format("body missing on map %d — respawning", w), "warning")
                Boot.bodyTry = 0
            end
        end
    end
    local me = getCP()
    if not me then
        return
    end
    if me.skillList and me.skillList[101] ~= nil then
        Boot.repairAt, Boot.repairFails = 0, 0
        return
    end
    local now2 = os.clock()
    if now2 - (Boot.repairAt or 0) < 10 then
        return
    end
    Boot.repairAt = now2
    local okEv = pcall(function()
        me:TrigerEvent("FinishLoad")
    end)
    local okEq = pcall(function()
        me:EquipItem("main")
    end)
    if okEv or okEq then
        say(string.format("map %d: attack skill unbound — rebuilt bag/equip", w), "warning")
    end
    Boot.repairFails = (Boot.repairFails or 0) + 1
    if Boot.repairFails >= 3 then
        Boot.repairFails = 0
        local back = tonumber(Boot.lastGoodMap) or 1002
        if w ~= back then
            S.mapId = back
            say(string.format("map %d cannot bind attack — falling back to %d", w, back), "warning")
            pcall(function()
                S.requestMap(back)
            end)
        end
    end
end

S.farmConn = RunService.Heartbeat:Connect(function()
    if S.gen ~= myGen then
        return
    end
    pcall(ensureMeterHooks)
    pcall(farmTick)
    pcall(decayMeter)
    if S.autoFleeTick then
        pcall(S.autoFleeTick)
    end
    if S.farmOn then
        local now = os.clock()
        if now - Boot.lastTry > 2 then
            Boot.lastTry = now
            pcall(autoMapTick)
            if not getCP() then
                pcall(buildClientPlayer)
            end
        end
        pcall(bodyWatch)
    end
end)

say(
    string.format(
        "online — farm %s | target %s | %d casts / %dms",
        S.farmOn and "on" or "off",
        S.targetMode,
        S.castsPerTick,
        S.burstEvery
    )
)

return { version = "cursed-v2", unload = S.unload }
